-- Silent aim: your shots land on the enemy closest to your crosshair (inside the silent FOV) without the camera moving.
-- respect_report showed the client decides the hit: every shot is
--   BetweenSides.Remotes.Events.WeaponFire:FireServer(origin, direction, hitPart, hitPosition, hitNormal, cameraPosition, cameraDirection, spread, shotIndex)
-- and the server answers WeaponHit with the damage. This rewrites direction / hitPart / hitPosition / hitNormal / cameraDirection
-- of each shot to point at the target part; origin, cameraPosition, spread and shotIndex stay as the game made them.
-- UNTESTED in game: the server may check the hit against line of sight or the camera ray (keep Wall check on), and the game has a
-- ClientSecurityController plus an AdminAimView remote (staff can watch your aim). Needs hookmetamethod.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local Targets = __import("combat/targets")
local Units = __import("combat/units")
local ESP = __import("visuals/esp")
local Match = __import("game/match")

local Silent = {
	Enabled = false, FOV = 140, Part = "Head", HitChance = 100, HeadChance = 100, WallCheck = true, ShowFOV = true,
	FovColor = Color3.fromRGB(255, 120, 140), Info = "off", Shots = 0, Redirected = 0, Hits = 0,
}
Silent.Parts = { "Head", "Torso", "Random" }

local hooked, oldNamecall = false, nil
local current -- { part = BasePart, model = Model } picked every frame, read by the hook
local gui, circle, circleStroke, renderConn

local function guiParent()
	local ok, h = pcall(function() return gethui and gethui() end)
	if ok and h then return h end
	ok, h = pcall(function() return game:GetService("CoreGui") end)
	if ok and h then return h end
	return lp:WaitForChild("PlayerGui")
end

local function partOf(ch, which)
	if which == "Torso" then return ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso") or ch:FindFirstChild("HumanoidRootPart") end
	return ch:FindFirstChild("Head")
end

local function center()
	local cam = workspace.CurrentCamera
	local vs = cam.ViewportSize
	return (UIS.MouseBehavior == Enum.MouseBehavior.LockCenter) and Vector2.new(vs.X / 2, vs.Y / 2) or UIS:GetMouseLocation()
end

local function choose()
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local c = center()
	-- the bullet starts at your character (WeaponFire arg 1), not at the camera, so the wall check looks from your head
	local myHead = lp.Character and lp.Character:FindFirstChild("Head")
	local from = myHead and myHead.Position or cam.CFrame.Position
	local best, bestD
	for _, u in ipairs(Units.List()) do
		if Targets.Valid(u) then
			local head = u.model:FindFirstChild("Head")
			if head then
				local sp, on = cam:WorldToViewportPoint(head.Position)
				if on and sp.Z > 0 then
					local d = (Vector2.new(sp.X, sp.Y) - c).Magnitude
					if d <= Silent.FOV and (not bestD or d < bestD) and (not Silent.WallCheck or ESP.CanSee(head, u.model, from)) then
						best, bestD = u, d
					end
				end
			end
		end
	end
	return best and { model = best.model, name = best.name } or nil
end

local function frame()
	local cam = workspace.CurrentCamera
	if not (cam and gui) then return end
	current = Silent.Enabled and choose() or nil
	local show = Silent.Enabled and Silent.ShowFOV
	if circle.Visible ~= show then circle.Visible = show end
	if show then
		local c = center()
		circle.Size = UDim2.fromOffset(Silent.FOV * 2, Silent.FOV * 2)
		circle.Position = UDim2.fromOffset(math.floor(c.X + .5), math.floor(c.Y + .5))
		circleStroke.Color = current and Color3.fromRGB(120, 230, 160) or Silent.FovColor
	end
	Silent.Info = not hooked and "hook failed (executor has no hookmetamethod)" or
		(Silent.Enabled and (("on%s · shots %d · redirected %d · server hits %d"):format(current and (" -> " .. current.name) or "", Silent.Shots, Silent.Redirected, Silent.Hits)) or "off")
end

-- SHOT LOG: every shot, what it was rewritten to, and the server's answers, written to the executor workspace as
-- ScrdsxRespect/shotlog.txt (about once a second while something new happened). Lets a fight be read back afterwards.
local LOG_FILE = "ScrdsxRespect/shotlog.txt"
local logLines, logDirty, T0 = {}, false, os.clock()
local function v3s(v) return typeof(v) == "Vector3" and ("(%.1f,%.1f,%.1f)"):format(v.X, v.Y, v.Z) or tostring(v) end
function Silent.Log(str)
	logLines[#logLines + 1] = ("[%7.2f] %s"):format(os.clock() - T0, str)
	if #logLines > 600 then table.remove(logLines, 1) end
	logDirty = true
end
local function flushLog()
	if not logDirty or not writefile then return end
	logDirty = false
	pcall(function()
		if makefolder and isfolder and not isfolder("ScrdsxRespect") then makefolder("ScrdsxRespect") end
		writefile(LOG_FILE, table.concat(logLines, string.char(10)))
	end)
end

-- runs inside the namecall hook: must never yield and never error
local function rewrite(args)
	Silent.Shots = Silent.Shots + 1
	local orig = args[3]
	local origName = typeof(orig) == "Instance" and orig:GetFullName() or tostring(orig)
	local function skip(why) Silent.Log(("SHOT #%d not redirected (%s)  game hit: %s"):format(Silent.Shots, why, origName)); return false end
	-- Silent.Force is set by the spin aimbot (rage): its target wins, no FOV / hit chance
	local forced = Silent.Force
	local t = forced or current
	if not t then return skip("no target") end
	if not t.model.Parent then return skip("target gone") end
	if not forced and math.random(1, 100) > Silent.HitChance then return skip("hit chance") end
	local which = forced and (forced.part == "Torso" and "Torso" or "Head") or Silent.Part
	if which == "Random" then which = (math.random(1, 100) <= Silent.HeadChance) and "Head" or "Torso" end
	local part = partOf(t.model, which)
	if not part then return skip("no " .. which .. " part") end
	local origin = args[1]
	if typeof(origin) ~= "Vector3" then return skip("arg1 is " .. typeof(origin) .. ", not Vector3 (shot format changed?)") end
	local pos = part.Position
	local dir = pos - origin
	if dir.Magnitude < 0.01 then return false end
	dir = dir.Unit
	args[2] = dir
	args[3] = part
	args[4] = pos
	args[5] = -dir
	local camPos = args[6]
	if typeof(camPos) == "Vector3" and (pos - camPos).Magnitude > 0.01 then args[7] = (pos - camPos).Unit end
	Silent.Redirected = Silent.Redirected + 1
	Silent.Log(("SHOT #%d -> %s %s  dist %.0f  origin %s  target %s  (game hit: %s)  args %d"):format(Silent.Shots, t.name, which,
		(pos - origin).Magnitude, v3s(origin), v3s(pos), origName, args.n))
	return true
end

local function installHook()
	if hooked or not (hookmetamethod and getnamecallmethod and newcclosure) then return hooked end
	local ok = pcall(function()
		oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
			if (Silent.Enabled or Silent.Force) and not checkcaller() and getnamecallmethod() == "FireServer" and self == Silent._remote then
				local args = table.pack(...)
				local okR, changed = pcall(rewrite, args)
				if okR and changed then return oldNamecall(self, table.unpack(args, 1, args.n)) end
			end
			return oldNamecall(self, ...)
		end))
	end)
	hooked = ok and oldNamecall ~= nil
	Silent.Log("namecall hook " .. (hooked and "installed" or "FAILED"))
	return hooked
end

-- installs the WeaponFire hook without turning silent aim on (used by the spin aimbot's shot redirect)
function Silent.EnsureHook()
	Silent._remote = Silent._remote or Match.Remote("WeaponFire", false)
	if not Silent._remote then return false, "WeaponFire remote not found" end
	if not installHook() then return false, "executor has no hookmetamethod" end
	return true
end

function Silent.SetEnabled(v)
	Silent.Enabled = v
	if v then
		Silent.Shots, Silent.Redirected, Silent.Hits = 0, 0, 0
		Silent._remote = Match.Remote("WeaponFire", false)
		if not Silent._remote then Silent.Info = "WeaponFire remote not found"; Silent.Enabled = false; return false end
		installHook()
	end
	return true
end

function Silent.Start()
	if gui then return end
	-- count the server's WeaponHit answers, so the status line shows whether redirected shots are accepted
	Match.On("hit", function(t)
		Silent.Hits = Silent.Hits + 1
		Silent.Log(("SERVER HIT %s  dmg %s  head %s  killed %s"):format(tostring(t.Name), tostring(t.Damage), tostring(t.Headshot), tostring(t.Killed)))
	end)
	Match.On("hurt", function(t) Silent.Log(("HURT by %s  dmg %s"):format(tostring(t.By), tostring(t.Damage))) end)
	Silent.Log(("script start · WeaponFire remote %s"):format(Match.Remote("WeaponFire", false) and "found" or "MISSING"))
	-- deferred: gui is created further down in this function, and the loop runs as long as it exists
	task.defer(function()
		while gui do flushLog(); task.wait(1) end
		flushLog()
	end)
	gui = Instance.new("ScreenGui")
	gui.Name = tostring(math.random(1e6, 9e6)); gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 5
	gui.Parent = guiParent()
	circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(.5, .5); circle.BackgroundTransparency = 1; circle.Visible = false; circle.Parent = gui
	Instance.new("UICorner", circle).CornerRadius = UDim.new(1, 0)
	circleStroke = Instance.new("UIStroke"); circleStroke.Thickness = 1; circleStroke.Transparency = 0.3; circleStroke.Color = Silent.FovColor; circleStroke.Parent = circle
	renderConn = RunService.RenderStepped:Connect(function() pcall(frame) end)
end

function Silent.Destroy()
	Silent.Enabled = false
	Silent.Force = nil
	current = nil
	if renderConn then renderConn:Disconnect(); renderConn = nil end
	if gui then pcall(function() gui:Destroy() end); gui = nil end
	-- the hook stays installed but does nothing while Enabled is false (un-hooking __namecall is not reliable on every executor)
end

return Silent
