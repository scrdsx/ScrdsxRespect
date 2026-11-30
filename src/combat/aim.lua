-- Combat: aimbot, spinbot, spin aimbot (rage) and triggerbot.
--   Aimbot      hold the aim key: the camera (or the mouse) turns to the best enemy inside the FOV circle.
--   Spinbot     your character spins on the spot. Your client owns your character's physics, so other players see it spin.
--               The camera is not turned by it (first and third person), so you still look where you want.
--   Spin aimbot (rage) spins, and whenever an enemy you can see is in range (any direction) the camera snaps to them and it shoots,
--               then keeps spinning. Optionally faces the body to the target for the shot (for guns that shoot from the body).
--   Triggerbot  shoots while the crosshair is on an enemy.
-- Shooting presses the left mouse button for you (VirtualInputManager by default), so it works with any gun that shoots on click.
-- Respect PVP: targets are player characters AND bots (combat/units), filtered by combat/targets (Team attribute, your match).
-- respect_report: WeaponFire sends the camera position + camera direction (args 6 / 7), so the camera aim is what counts.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local ESP = __import("visuals/esp")
local Targets = __import("combat/targets")
local Units = __import("combat/units")
local Silent = __import("combat/silent")
local Match = __import("game/match")

-- shotlog 2026-11-30 (1v1, 135 shots, 65 server hits, 7 kills, all headshots): the misses were (a) a full mag at round start at
-- someone ~95 studs away behind the spawn screens (no damage before the round is Live) and (b) 1-3 shots right after each kill
-- (the body still has health for a moment). So: rage only fires while the match is Live, and a killed target is skipped briefly.
local deadUntil = setmetatable({}, { __mode = "k" })
Match.On("hit", function(t)
	if t.Killed and type(t.Name) == "string" then
		for _, u in ipairs(Units.List()) do
			if u.name == t.Name or u.model.Name == t.Name then deadUntil[u.model] = os.clock() + 2 end
		end
	end
end)
local function liveOk()
	local st = Match.State
	return not st or st.Phase == nil or st.Phase == "Live"
end
local function recentlyKilled(u) local d = deadUntil[u.model]; return d ~= nil and os.clock() < d end

local Aim = {
	Enabled = false, Key = "Right mouse", Part = "Head", FOV = 160, Speed = 18, Method = mousemoverel and "Mouse" or "Camera", WallCheck = true, Sticky = true, MaxDist = 1200,
	ShowFOV = true, FovColor = Color3.fromRGB(122, 162, 255),
	Spin = false, SpinSpeed = 1440,
	Rage = false, RageRange = 400, FaceOnShot = false, RageRedirect = true, RageCamera = false, RageWalls = false,
	Trigger = false, TriggerDelay = 0.03,
	AutoFire = true, FireRate = 12, ClickMethod = "Roblox only", -- clicks per second while shooting
	Target = nil, Info = "off",
}
Aim.Keys = { "Right mouse", "Left mouse", "Left Alt", "Left Ctrl", "E", "Q", "C", "X", "Always" }
Aim.Parts = { "Head", "Torso", "Closest" }
Aim.Methods = { "Camera", "Mouse" }
Aim.ClickMethods = { "Roblox only", "System mouse" }

local gui, circle, circleStroke, renderBound, beatConn
local fc = {}
local trigParams = RaycastParams.new()
trigParams.FilterType = Enum.RaycastFilterType.Exclude
local spinAngle = 0
local savedAutoRotate

local function guiParent()
	local ok, h = pcall(function() return gethui and gethui() end)
	if ok and h then return h end
	ok, h = pcall(function() return game:GetService("CoreGui") end)
	if ok and h then return h end
	return lp:WaitForChild("PlayerGui")
end

local function keyDown()
	local k = Aim.Key
	if k == "Always" then return true end
	if k == "Right mouse" then return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) end
	if k == "Left mouse" then return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) end
	if k == "Left Alt" then return UIS:IsKeyDown(Enum.KeyCode.LeftAlt) end
	if k == "Left Ctrl" then return UIS:IsKeyDown(Enum.KeyCode.LeftControl) end
	local kc = Enum.KeyCode[k]
	return kc and UIS:IsKeyDown(kc) or false
end

-- SHOOTING -------------------------------------------------------------------------------------------------------------------------
-- Two ways to click:
--   "Roblox only"   VirtualInputManager: the click is injected into Roblox's own input queue, so it never reaches Windows,
--                   other apps or the desktop. Default.
--   "System mouse"  mouse1press / mouse1release: a real OS click (SendInput). It lands on whatever window is under / in front,
--                   which is why it used to click outside the game. Only used when picked, and only while Roblox has focus.
-- Either way nothing is clicked while Roblox is not focused, the Scrdsx menu or the Roblox menu is open, or a text box is typing.
local GuiService = game:GetService("GuiService")
local VIM
pcall(function() VIM = game:GetService("VirtualInputManager") end)
local focused = true
local focusConns = {
	UIS.WindowFocused:Connect(function() focused = true end),
	UIS.WindowFocusReleased:Connect(function() focused = false end),
}
local held, heldBy, lastClick = false, nil, 0

local function canShoot()
	if not focused then return false end
	if isrbxactive then local ok, a = pcall(isrbxactive); if ok and a == false then return false end end
	if UIS:GetFocusedTextBox() then return false end
	if GuiService.MenuIsOpen then return false end
	if Aim.MenuOpen and Aim.MenuOpen() then return false end
	return true
end

local function vimClick(down)
	if not VIM then return false end
	local m = UIS:GetMouseLocation()
	return (pcall(function() VIM:SendMouseButtonEvent(m.X, m.Y, 0, down, game, 0) end))
end
local function sysClick(down)
	local f = down and mouse1press or mouse1release
	if not f then return false end
	return (pcall(f))
end

local function press(down)
	if down == held then return end
	if down then
		local ok
		if Aim.ClickMethod == "System mouse" then
			ok = sysClick(true); heldBy = ok and "sys" or nil
			if not ok then ok = vimClick(true); heldBy = ok and "vim" or nil end
		else
			ok = vimClick(true); heldBy = ok and "vim" or nil
		end
		held = ok and true or false
	else
		-- release the same way it was pressed, so nothing stays held
		if heldBy == "sys" then sysClick(false) else vimClick(false) end
		held, heldBy = false, nil
	end
end
-- shoot while `want` is true: taps at FireRate (semi-auto guns need taps; full-auto ones keep firing between taps)
local lastBlock = ""
local function fire(want)
	if want and not canShoot() then
		-- say once (per reason) why a wanted shot was not clicked
		local why = not focused and "Roblox not focused" or (UIS:GetFocusedTextBox() and "typing in a text box")
			or (GuiService.MenuIsOpen and "Roblox menu open") or ((Aim.MenuOpen and Aim.MenuOpen()) and "Scrdsx menu open (RightShift to close)") or "blocked"
		if why ~= lastBlock then lastBlock = why; Silent.Log("not clicking: " .. why); Aim.Blocked = why end
	elseif want then
		lastBlock = ""; Aim.Blocked = nil
	end
	if not (want and canShoot()) then press(false); return end
	local now = os.clock()
	if not held and now - lastClick >= 1 / math.max(Aim.FireRate, 1) then
		lastClick = now
		press(true)
		task.delay(0.035, function() press(false) end)
	end
end

-- TARGETS --------------------------------------------------------------------------------------------------------------------------
local function aimPart(ch, camPos)
	if Aim.Part == "Head" then return ch:FindFirstChild("Head") end
	if Aim.Part == "Torso" then return ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso") or ch:FindFirstChild("HumanoidRootPart") end
	local best, bd
	for _, n in ipairs({ "Head", "UpperTorso", "Torso", "HumanoidRootPart" }) do
		local p = ch:FindFirstChild(n)
		if p then
			local d = (p.Position - camPos).Magnitude
			if not bd or d < bd then best, bd = p, d end
		end
	end
	return best
end

-- the target's part if it is still usable
-- wall checks look from your head: the game's bullets start at your character (WeaponFire arg 1), and while spinning the
-- third-person camera swings around, so a camera-based check flickered
local function seeFrom(cam)
	local h = lp.Character and lp.Character:FindFirstChild("Head")
	return h and h.Position or cam.CFrame.Position
end

-- rage + "through walls" skips the wall check (the redirect claims the hit, the bullet never has to travel)
local function wallCheckOn(rage) return Aim.WallCheck and not (rage and Aim.RageWalls and Aim.RageRedirect) end

local function usable(u, cam, origin, rage)
	if not u or not u.model.Parent or not Targets.Valid(u) or recentlyKilled(u) then return nil end
	local part = aimPart(u.model, cam.CFrame.Position)
	if not part or (part.Position - origin).Magnitude > Aim.MaxDist then return nil end
	if wallCheckOn(rage) and not ESP.CanSee(part, u.model, seeFrom(cam)) then return nil end
	return part
end

-- best enemy: inside the FOV circle (closest to the crosshair), or for rage anyone visible in range (closest first)
local function pick(cam, origin, center, rage)
	local best, bestPart, bestScore
	for _, u in ipairs(Units.List()) do
		if Targets.Valid(u) and not recentlyKilled(u) then
			local part = aimPart(u.model, cam.CFrame.Position)
			if part then
				local dist = (part.Position - origin).Magnitude
				if dist <= (rage and Aim.RageRange or Aim.MaxDist) then
					local score
					if rage then
						score = dist
					else
						local sp, on = cam:WorldToViewportPoint(part.Position)
						if on and sp.Z > 0 then
							local px = (Vector2.new(sp.X, sp.Y) - center).Magnitude
							if px <= Aim.FOV then score = px end
						end
					end
					if score and (not bestScore or score < bestScore) and (not wallCheckOn(rage) or ESP.CanSee(part, u.model, seeFrom(cam))) then
						best, bestPart, bestScore = u, part, score
					end
				end
			end
		end
	end
	return best, bestPart
end
Aim.Pick = pick
Aim.AimPart = aimPart

local function aimAt(cam, pos, dt, snap)
	if Aim.Method == "Mouse" and mousemoverel then
		local sp = cam:WorldToViewportPoint(pos)
		local m = UIS:GetMouseLocation()
		local k = snap and 0.85 or math.clamp(Aim.Speed / 30, 0.05, 1)
		pcall(mousemoverel, (sp.X - m.X) * k, (sp.Y - m.Y) * k)
		return
	end
	local goal = CFrame.lookAt(cam.CFrame.Position, pos)
	if snap or Aim.Speed >= 30 then cam.CFrame = goal; return end
	local a = 1 - math.exp(-dt * Aim.Speed)
	cam.CFrame = cam.CFrame:Lerp(goal, a)
end

-- PER FRAME (camera) ---------------------------------------------------------------------------------------------------------------
local faceTarget -- position the body should face this frame (rage shot), read by the spinbot
local function renderStep(dt)
	local cam = workspace.CurrentCamera
	if not (cam and gui) then return end
	local vs = cam.ViewportSize
	local center = (UIS.MouseBehavior == Enum.MouseBehavior.LockCenter) and Vector2.new(vs.X / 2, vs.Y / 2) or UIS:GetMouseLocation()
	local myHrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local origin = myHrp and myHrp.Position or cam.CFrame.Position

	-- FOV circle (written only when it changes)
	local show = Aim.Enabled and Aim.ShowFOV
	if circle.Visible ~= show then circle.Visible = show end
	if show then
		local cx, cy = math.floor(center.X + .5), math.floor(center.Y + .5)
		local key = Aim.FOV .. ":" .. cx .. ":" .. cy
		if fc.key ~= key then fc.key = key; circle.Size = UDim2.fromOffset(Aim.FOV * 2, Aim.FOV * 2); circle.Position = UDim2.fromOffset(cx, cy) end
		local sc = Aim.Target and Color3.fromRGB(150, 230, 140) or Aim.FovColor
		if fc.sc ~= sc then fc.sc = sc; circleStroke.Color = sc end
	end

	faceTarget = nil
	local shooting = false
	if Aim.Rage then
		-- spin aimbot: anyone visible in range, snap, shoot
		local tp
		if Aim.Sticky and Aim.Target then tp = usable(Aim.Target, cam, origin, true); if not tp then Aim.Target = nil end end
		if not tp then Aim.Target, tp = pick(cam, origin, center, true) end
		if tp then
			-- Respect's own camera controller overwrites camera writes and the game builds each shot from that camera, so
			-- snapping the camera alone missed most shots. The redirect rewrites each WeaponFire to hit the target instead.
			if Aim.RageRedirect then
				if Aim.LoggedTarget ~= Aim.Target.model then Aim.LoggedTarget = Aim.Target.model; Silent.Log("rage target -> " .. Aim.Target.name) end
				Silent.Force = { model = Aim.Target.model, name = Aim.Target.name, part = Aim.Part }
			else
				Silent.Force = nil
			end
			if Aim.RageCamera or not Aim.RageRedirect then aimAt(cam, tp.Position, dt, true) end
			if Aim.FaceOnShot then faceTarget = tp.Position end
			shooting = liveOk()
			if not shooting and Aim.LoggedHold ~= Match.State then Aim.LoggedHold = Match.State; Silent.Log("holding fire: match phase is " .. tostring(Match.State and Match.State.Phase)) end
		else
			Silent.Force = nil
		end
	elseif Aim.Enabled and keyDown() then
		local tp
		if Aim.Sticky and Aim.Target then tp = usable(Aim.Target, cam, origin); if not tp then Aim.Target = nil end end
		if not tp then Aim.Target, tp = pick(cam, origin, center, false) end
		if tp then aimAt(cam, tp.Position, dt, false) end
		shooting = tp ~= nil and Aim.AutoFire and Aim.Key ~= "Left mouse"
	else
		Aim.Target = nil
	end
	if not Aim.Rage then Silent.Force = nil end

	-- triggerbot: crosshair on an enemy
	if not shooting and Aim.Trigger then
		local ray = cam:ViewportPointToRay(center.X, center.Y)
		trigParams.FilterDescendantsInstances = { lp.Character }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * Aim.MaxDist, trigParams)
		local m = hit and hit.Instance:FindFirstAncestorOfClass("Model")
		while m and m.Parent ~= workspace do m = m.Parent:FindFirstAncestorOfClass("Model") end
		local u = m and Units.Of(m)
		if u and Targets.Valid(u) then shooting = true end
	end
	fire(shooting)

	Aim.Info = (Aim.Rage and "rage" or (Aim.Enabled and "aimbot" or "idle")) .. (Aim.Target and (" -> " .. Aim.Target.name) or "")
	if Aim.Rage and Aim.RageRedirect then
		Aim.Info = Aim.Info .. ("  ·  shots %d · redirected %d · hits %d"):format(Silent.Shots, Silent.Redirected, Silent.Hits)
		if Aim.Blocked then Aim.Info = Aim.Info .. "  ·  NOT CLICKING: " .. Aim.Blocked end
	end
end

-- PER PHYSICS STEP (body) ----------------------------------------------------------------------------------------------------------
local function beat(dt)
	local ch = lp.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	local spinning = (Aim.Spin or Aim.Rage) and hum and hrp and hum.Health > 0 and not hum.Sit
	if spinning then
		if savedAutoRotate == nil then savedAutoRotate = hum.AutoRotate end
		hum.AutoRotate = false
		spinAngle = (spinAngle + math.rad(Aim.SpinSpeed) * dt) % (math.pi * 2)
		local pos = hrp.Position
		if faceTarget then
			local look = Vector3.new(faceTarget.X - pos.X, 0, faceTarget.Z - pos.Z)
			if look.Magnitude > 0.1 then hrp.CFrame = CFrame.lookAt(pos, pos + look) end
		else
			hrp.CFrame = CFrame.new(pos) * CFrame.Angles(0, spinAngle, 0)
		end
	elseif savedAutoRotate ~= nil then
		if hum then hum.AutoRotate = savedAutoRotate end
		savedAutoRotate = nil
	end
end

function Aim.SetSpin(v)
	Aim.Spin = v
end
function Aim.SetRage(v)
	Aim.Rage = v
	if not v then Aim.Target = nil; Silent.Force = nil; press(false); return true end
	if Aim.RageRedirect then return Silent.EnsureHook() end
	return true
end

function Aim.Start()
	if gui then return end
	gui = Instance.new("ScreenGui")
	gui.Name = tostring(math.random(1e6, 9e6)); gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 5
	gui.Parent = guiParent()
	circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(.5, .5); circle.BackgroundTransparency = 1; circle.Visible = false; circle.Parent = gui
	Instance.new("UICorner", circle).CornerRadius = UDim.new(1, 0)
	circleStroke = Instance.new("UIStroke"); circleStroke.Thickness = 1.4; circleStroke.Transparency = 0.35; circleStroke.Color = Aim.FovColor; circleStroke.Parent = circle
	renderBound = "SRespectAim" .. math.random(1e5, 9e5)
	RunService:BindToRenderStep(renderBound, Enum.RenderPriority.Camera.Value + 1, function(dt)
		local ok, err = pcall(renderStep, dt)
		if not ok and Aim.Info ~= "error" then Aim.Info = "error"; warn("[aim] " .. tostring(err)) end
	end)
	beatConn = RunService.Heartbeat:Connect(function(dt) pcall(beat, dt) end)
end

function Aim.Destroy()
	press(false)
	for _, c in ipairs(focusConns) do pcall(function() c:Disconnect() end) end
	if renderBound then pcall(function() RunService:UnbindFromRenderStep(renderBound) end) end
	if beatConn then beatConn:Disconnect(); beatConn = nil end
	Aim.Spin, Aim.Rage, Aim.Enabled = false, false, false
	pcall(beat, 0)
	if gui then pcall(function() gui:Destroy() end) end
	gui = nil
end

return Aim
