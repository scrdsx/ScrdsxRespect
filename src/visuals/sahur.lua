-- Tung Tung Sahur skin. Three styles:
--   "Rigged" (default) a wooden Tung built on your own skeleton: the log rides your upper torso and every arm / leg / hand / foot
--            gets its own stick that follows that body part each frame. Whatever animates your character (the game's run, walk,
--            crouch, aim, crawl animations) moves the Tung's limbs the same way, so it runs, swings its arms and bends its knees.
--            The pieces are anchored and placed every frame from the body part's CFrame (no welds into the character), so it
--            works however the game animates the rig.
--   "Model"  the free Creator Store model "Tung Tung Tung Sahur" by ArrogantArgon (asset 138151705692565, no scripts in it),
--            loaded with game:GetObjects, scaled to your height and welded to your root part. It is a statue: it moves and
--            turns with you but its limbs do not animate. If the executor has no GetObjects or the load fails, it falls
--            back to "Simple" by itself.
--   "Simple" the old log built from plain parts.
-- Your real body is made invisible on your screen. CLIENT-SIDE ONLY: you see it, other players still see your normal avatar
-- (the game server decides what others see; only the server can change your real character).
local Players = game:GetService("Players")
local lp = Players.LocalPlayer

local RunService = game:GetService("RunService")
local Sahur = { Enabled = false, Bat = true, Size = 1, Style = "Rigged", Turn = 0, Info = "off" }
Sahur.Styles = { "Rigged", "Model", "Simple" }
local ASSET = 138151705692565

local WOOD = Color3.fromRGB(150, 103, 62)
local WOOD_DARK = Color3.fromRGB(112, 74, 42)
local BAT = Color3.fromRGB(196, 150, 96)
local model, charConn
local pieces = {} -- Rigged style: { part, bodyPart, offset } placed every frame
local fpConn, fpHidden = nil, false
local hidden = {} -- part -> original LocalTransparencyModifier / Transparency

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = false; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.Massless = true
	p.Material = Enum.Material.Wood; p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = true
	for k, v in pairs(props) do p[k] = v end
	return p
end
local function weld(a, b)
	local w = Instance.new("WeldConstraint"); w.Part0 = a; w.Part1 = b; w.Parent = b
end

-- the face: a thin invisible plate in front of the log with a SurfaceGui (eyes, pupils, brows, mouth)
local function face(plate)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front; sg.CanvasSize = Vector2.new(200, 200); sg.LightInfluence = 0.6; sg.Parent = plate
	local function blob(x, y, w, h, col, r)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(.5, .5); f.Position = UDim2.fromOffset(x, y); f.Size = UDim2.fromOffset(w, h)
		f.BackgroundColor3 = col; f.BorderSizePixel = 0; f.Parent = sg
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(r or 1, 0); c.Parent = f
		return f
	end
	local white, black = Color3.fromRGB(250, 248, 242), Color3.fromRGB(16, 12, 10)
	blob(62, 78, 58, 66, white); blob(138, 78, 58, 66, white)            -- eyes
	blob(68, 84, 26, 30, black); blob(132, 84, 26, 30, black)            -- pupils (looking a bit inward)
	blob(74, 76, 8, 8, white); blob(138, 76, 8, 8, white)                -- shine
	local b1 = blob(60, 36, 54, 9, WOOD_DARK, .5); b1.Rotation = 10      -- brows
	local b2 = blob(140, 36, 54, 9, WOOD_DARK, .5); b2.Rotation = -10
	blob(100, 150, 46, 22, Color3.fromRGB(70, 30, 24))                   -- mouth
end

local function hideBody(ch)
	for _, d in ipairs(ch:GetDescendants()) do
		if (d:IsA("BasePart") or d:IsA("Decal")) and not (model and d:IsDescendantOf(model)) and not d:FindFirstAncestorOfClass("Tool") then -- keep your gun visible
			if hidden[d] == nil then hidden[d] = d.Transparency end
			d.Transparency = 1
		end
	end
end
local function showBody()
	for d, t in pairs(hidden) do if d.Parent then pcall(function() d.Transparency = t end) end end
	hidden = {}
end

local function buildSimple()
	local ch = lp.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not (hrp and hum) then Sahur.Info = "no character"; return end
	if model then model:Destroy() end
	local s = Sahur.Size
	model = Instance.new("Model")
	model.Name = tostring(math.random(1e6, 9e6))
	local base = hrp.CFrame
	-- standing height: the log's bottom sits about where the hips are
	local hip = (hum.RigType == Enum.HumanoidRigType.R6 and 2 or hum.HipHeight) + hrp.Size.Y / 2
	local legH = 1.6 * s
	local logH, logD = 4.6 * s, 2.3 * s
	local logY = -hip + legH + logH / 2
	-- log: a vertical cylinder (a cylinder's long axis is X, so turn it upright), with darker end rings
	local log = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(logH, logD, logD), Color = WOOD, CFrame = base * CFrame.new(0, logY, 0) * CFrame.Angles(0, 0, math.rad(90)) })
	log.Parent = model; weld(hrp, log)
	for _, y in ipairs({ logH / 2 - 0.08 * s, -logH / 2 + 0.08 * s }) do
		local ring = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.16 * s, logD + 0.08, logD + 0.08), Color = WOOD_DARK, CFrame = base * CFrame.new(0, logY + y, 0) * CFrame.Angles(0, 0, math.rad(90)) })
		ring.Parent = model; weld(hrp, ring)
	end
	-- face plate just in front of the log (front = -Z of the root part)
	local plate = part({ Size = Vector3.new(logD * 0.86, logD * 0.86, 0.05), Transparency = 1, CFrame = base * CFrame.new(0, logY + logH * 0.12, -logD / 2 - 0.03) })
	plate.Parent = model; weld(hrp, plate); face(plate)
	-- legs
	for _, x in ipairs({ -0.5 * s, 0.5 * s }) do
		local leg = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(legH, 0.42 * s, 0.42 * s), Color = WOOD_DARK, CFrame = base * CFrame.new(x, -hip + legH / 2, 0) * CFrame.Angles(0, 0, math.rad(90)) })
		leg.Parent = model; weld(hrp, leg)
	end
	-- arms: angled sticks out of the sides
	local armL = 2 * s
	for _, side in ipairs({ -1, 1 }) do
		local a = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(armL, 0.36 * s, 0.36 * s), Color = WOOD_DARK,
			CFrame = base * CFrame.new(side * (logD / 2 + armL * 0.38), logY + 0.2 * s, 0) * CFrame.Angles(0, 0, side * math.rad(-28)) })
		a.Parent = model; weld(hrp, a)
	end
	-- the bat in the right hand, held up
	if Sahur.Bat then
		local batL = 3.4 * s
		local bat = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(batL, 0.5 * s, 0.5 * s), Color = BAT,
			CFrame = base * CFrame.new(logD / 2 + armL * 0.8, logY + 0.9 * s + batL * 0.3, -0.2 * s) * CFrame.Angles(0, 0, math.rad(70)) })
		bat.Parent = model; weld(hrp, bat)
	end
	model.Parent = ch
	hideBody(ch)
	Sahur.Info = "on, simple (you see it, others see your normal avatar)"
end


-- RIGGED STYLE ------------------------------------------------------------------------------------------------------------------
-- body part name -> kind. R15 first, R6 names as fallback (only the ones present are used).
local LIMBS = {
	{ "LeftUpperArm", "arm" }, { "LeftLowerArm", "arm" }, { "LeftHand", "hand" },
	{ "RightUpperArm", "arm" }, { "RightLowerArm", "arm" }, { "RightHand", "hand" },
	{ "LeftUpperLeg", "leg" }, { "LeftLowerLeg", "leg" }, { "LeftFoot", "foot" },
	{ "RightUpperLeg", "leg" }, { "RightLowerLeg", "leg" }, { "RightFoot", "foot" },
	{ "Left Arm", "arm" }, { "Right Arm", "arm" }, { "Left Leg", "leg" }, { "Right Leg", "leg" },
}
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder's long axis is X; this lays it along the body part's Y

local function addPiece(props, body, offset)
	local p = part(props)
	p.Anchored = true
	p.CFrame = body.CFrame * offset
	p.Parent = model
	pieces[#pieces + 1] = { p, body, offset }
	return p
end

local function buildRigged()
	local ch = lp.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local ut = ch and (ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso"))
	if not (hrp and hum and ut) then Sahur.Info = "no character / torso"; return false end
	local lt = ch:FindFirstChild("LowerTorso") or ut
	local head = ch:FindFirstChild("Head")
	if model then model:Destroy() end
	table.clear(pieces)
	local s = Sahur.Size
	model = Instance.new("Model")
	model.Name = tostring(math.random(1e6, 9e6))

	-- the log runs from the bottom of the hips to the top of the head, measured along the root's up axis
	local up = hrp.CFrame.UpVector
	local function along(v) return (v - hrp.Position):Dot(up) end
	local bottom = along(lt.Position) - lt.Size.Y / 2
	local top = head and (along(head.Position) + head.Size.Y / 2 + 0.15) or (along(ut.Position) + ut.Size.Y * 1.4)
	local logH = math.max(top - bottom, 2) * (0.9 + 0.1 * s)
	local logD = math.max(ut.Size.X, 1.4) * 1.1 * s
	local rot = hrp.CFrame - hrp.Position
	local logCF = CFrame.new(hrp.Position + up * (bottom + logH / 2)) * rot
	local function onTorso(worldCF) return ut.CFrame:ToObjectSpace(worldCF) end

	addPiece({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(logH, logD, logD), Color = WOOD }, ut, onTorso(logCF) * UPRIGHT)
	for _, y in ipairs({ logH / 2 - 0.08 * s, -logH / 2 + 0.08 * s }) do
		addPiece({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.16 * s, logD + 0.08, logD + 0.08), Color = WOOD_DARK },
			ut, onTorso(logCF * CFrame.new(0, y, 0)) * UPRIGHT)
	end
	local plate = addPiece({ Size = Vector3.new(logD * 0.86, logD * 0.86, 0.05), Transparency = 1 }, ut,
		onTorso(logCF * CFrame.new(0, logH * 0.22, -logD / 2 - 0.03)))
	face(plate)

	-- one stick per arm / leg segment, a knob per hand, a block per foot; each follows its own body part
	local limbD, n = 0.4 * s, 0
	local seen = {}
	for _, l in ipairs(LIMBS) do
		local body = ch:FindFirstChild(l[1])
		if body and body:IsA("BasePart") and not seen[body] then
			seen[body] = true
			n = n + 1
			local k, len = l[2], body.Size.Y
			if k == "arm" or k == "leg" then
				local d = (k == "leg") and limbD * 1.15 or limbD
				addPiece({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(len * 1.08, d, d), Color = WOOD_DARK }, body, UPRIGHT)
			elseif k == "hand" then
				addPiece({ Shape = Enum.PartType.Ball, Size = Vector3.new(limbD * 1.35, limbD * 1.35, limbD * 1.35), Color = WOOD_DARK }, body, CFrame.new())
			elseif k == "foot" then
				addPiece({ Size = Vector3.new(limbD * 1.3, math.max(body.Size.Y, 0.25), math.max(body.Size.Z, 0.8)), Color = WOOD_DARK }, body, CFrame.new())
			end
		end
	end
	if n == 0 then model:Destroy(); model = nil; table.clear(pieces); Sahur.Info = "no limbs found on this rig"; return false end

	-- the bat sits in the right hand, pointing forward and a bit up, so it swings with the arm
	local hand = ch:FindFirstChild("RightHand") or ch:FindFirstChild("Right Arm")
	if Sahur.Bat and hand then
		local batL = 3.2 * s
		local grip = hand.Name == "Right Arm" and CFrame.new(0, -hand.Size.Y / 2, 0) or CFrame.new()
		addPiece({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(batL, 0.5 * s, 0.5 * s), Color = BAT }, hand,
			grip * CFrame.Angles(math.rad(30), 0, 0) * CFrame.new(0, 0, -batL * 0.4) * CFrame.Angles(0, math.rad(90), 0))
	end

	-- in the camera, not the character: game scripts that walk the character never see (or move) these parts
	model.Parent = workspace.CurrentCamera
	hideBody(ch)
	Sahur.Info = ("on, rigged: %d limbs follow your animations (you see it, others see your normal avatar)"):format(n)
	return true
end

local renderName
local function placePieces()
	if #pieces == 0 then return end
	for i = 1, #pieces do
		local pc = pieces[i]
		if not pc[2].Parent then -- died / respawned: drop the old rig, CharacterAdded builds a new one
			if model then model:Destroy(); model = nil end
			table.clear(pieces)
			return
		end
		pc[1].CFrame = pc[2].CFrame * pc[3]
	end
end

-- MODEL STYLE ------------------------------------------------------------------------------------------------------------------
local template, loadErr
local function loadTemplate()
	if template or loadErr then return template end
	local ok, objs = pcall(function() return game:GetObjects("rbxassetid://" .. ASSET) end)
	local m = ok and type(objs) == "table" and objs[1]
	if not m then loadErr = ok and "asset came back empty" or ("GetObjects failed: " .. tostring(objs)); return nil end
	if not m:IsA("Model") then local w = Instance.new("Model"); m.Parent = w; m = w end
	for _, d in ipairs(m:GetDescendants()) do
		-- nothing from the asset runs or collides
		if d:IsA("LuaSourceContainer") or d:IsA("Humanoid") or d:IsA("Sound") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then d:Destroy() end
	end
	template = m
	return m
end

local function buildModel()
	local ch = lp.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not (hrp and hum) then Sahur.Info = "no character"; return false end
	local t = loadTemplate()
	if not t then return false end
	if model then model:Destroy() end
	model = t:Clone()
	model.Name = tostring(math.random(1e6, 9e6))
	local parts = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true; d.CanCollide = false; d.CanQuery = false; d.CanTouch = false; d.Massless = true; d.CastShadow = true
			parts[#parts + 1] = d
		end
	end
	if #parts == 0 then model:Destroy(); model = nil; loadErr = "asset has no parts"; return false end
	-- upright, then scale to your standing height (about 5.2 studs) times Size
	model:PivotTo(CFrame.new(model:GetPivot().Position))
	local _, size = model:GetBoundingBox()
	local targetH = 5.4 * Sahur.Size
	if size.Y > 0.01 then pcall(function() model:ScaleTo(model:GetScale() * targetH / size.Y) end) end
	-- feet on the ground under you, facing where you face (+ the Turn setting if the asset points another way)
	local boxCF, box = model:GetBoundingBox()
	local offset = model:GetPivot():ToObjectSpace(boxCF)
	local hip = (hum.RigType == Enum.HumanoidRigType.R6 and 2 or hum.HipHeight) + hrp.Size.Y / 2
	local feetY = hrp.Position.Y - hip
	local rot = (hrp.CFrame - hrp.Position) * CFrame.Angles(0, math.rad(Sahur.Turn), 0)
	local goalBox = CFrame.new(hrp.Position.X, feetY + box.Y / 2, hrp.Position.Z) * rot
	model:PivotTo(goalBox * offset:Inverse())
	for _, p in ipairs(parts) do
		weld(hrp, p)
		p.Anchored = false
	end
	model.Parent = ch
	hideBody(ch)
	Sahur.Info = "on, model (you see it, others see your normal avatar)"
	return true
end

local function build()
	if Sahur.Style == "Rigged" and buildRigged() then return end
	if Sahur.Style == "Model" and buildModel() then return end
	buildSimple()
	if Sahur.Style == "Model" and loadErr then Sahur.Info = "model failed (" .. loadErr .. "), using simple" end
end

local function clear()
	fpHidden = false
	if model then pcall(function() model:Destroy() end); model = nil end
	table.clear(pieces)
	showBody()
end

function Sahur.SetEnabled(v)
	Sahur.Enabled = v
	if v then build() else clear(); Sahur.Info = "off" end
end
function Sahur.Rebuild() if Sahur.Enabled then clear(); build() end end

local function firstPersonCheck()
	if not model then return end
	local cam = workspace.CurrentCamera
	local fp = cam and (cam.Focus.Position - cam.CFrame.Position).Magnitude < 1.2
	if fp == fpHidden then return end
	fpHidden = fp
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then d.LocalTransparencyModifier = fp and 1 or 0 end
	end
end

function Sahur.Start()
	fpConn = RunService.RenderStepped:Connect(function() if Sahur.Enabled then pcall(firstPersonCheck) end end)
	-- rigged pieces: placed after every other render-step binding (the game's own camera / rig code)
	renderName = "SRespectTung" .. math.random(1e5, 9e5)
	RunService:BindToRenderStep(renderName, Enum.RenderPriority.Last.Value + 50, function() if Sahur.Enabled then pcall(placePieces) end end)
	charConn = lp.CharacterAdded:Connect(function(ch)
		if model then pcall(function() model:Destroy() end) end -- the rigged model lives in the camera, so it outlives the old body
		table.clear(pieces)
		hidden, model, fpHidden = {}, nil, false
		if not Sahur.Enabled then return end
		ch:WaitForChild("HumanoidRootPart", 10)
		task.wait(0.6) -- let the avatar finish loading so its parts get hidden too
		if Sahur.Enabled then build() end
	end)
	-- accessories / tools added later get hidden too
	task.spawn(function()
		while charConn do
			task.wait(1)
			if Sahur.Enabled and model and lp.Character then pcall(hideBody, lp.Character) end
		end
	end)
end

function Sahur.Destroy()
	if fpConn then fpConn:Disconnect(); fpConn = nil end
	if renderName then pcall(function() RunService:UnbindFromRenderStep(renderName) end); renderName = nil end
	if charConn then charConn:Disconnect(); charConn = nil end
	clear()
	Sahur.Enabled = false
end

return Sahur
