-- Chams: a Highlight on every enemy (and optionally teammates), seen through walls. Client-side only.
-- Roblox draws at most 31 Highlights at once; arenas are 1v1 .. 4v4 (35 players max per server), and only fighters inside the
-- distance limit get one, nearest first.
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local Units = __import("combat/units")
local Targets = __import("combat/targets")

local Chams = {
	Enabled = false, ShowTeam = false, ThroughWalls = true, MaxDist = 600, FillT = 0.6, OutlineT = 0.1,
	EnemyColor = Color3.fromRGB(255, 92, 110), TeamColor = Color3.fromRGB(110, 170, 255), Info = "off",
}
local LIMIT = 28

local folder
local hl = {} -- model -> Highlight
local running = false

local function ensureFolder()
	if folder and folder.Parent then return folder end
	folder = Instance.new("Folder")
	folder.Name = tostring(math.random(1e6, 9e6))
	local ok = pcall(function() folder.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
	if not ok or not folder.Parent then folder.Parent = workspace.CurrentCamera end
	return folder
end

local function clear(m)
	local h = hl[m]
	if h then pcall(function() h:Destroy() end); hl[m] = nil end
end
local function clearAll() for m in pairs(hl) do clear(m) end end

local function tick()
	local me = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local origin = me and me.Position or workspace.CurrentCamera.CFrame.Position
	local want = {}
	for _, u in ipairs(Units.List()) do
		local m = u.model
		local hum, hrp = m:FindFirstChildOfClass("Humanoid"), m:FindFirstChild("HumanoidRootPart")
		if hum and hrp and hum.Health > 0 then
			local enemy = Targets.IsEnemy(m, u.plr)
			local d = (hrp.Position - origin).Magnitude
			if (enemy or Chams.ShowTeam) and d <= Chams.MaxDist then want[#want + 1] = { m = m, d = d, enemy = enemy } end
		end
	end
	table.sort(want, function(a, b) return a.d < b.d end)
	local keep = {}
	for i = 1, math.min(#want, LIMIT) do
		local w = want[i]
		keep[w.m] = true
		local h = hl[w.m]
		if not h or not h.Parent then
			h = Instance.new("Highlight")
			h.Parent = ensureFolder()
			hl[w.m] = h
		end
		if h.Adornee ~= w.m then h.Adornee = w.m end
		local c = w.enemy and Chams.EnemyColor or Chams.TeamColor
		if h.FillColor ~= c then h.FillColor = c end
		if h.OutlineColor ~= c then h.OutlineColor = c end
		if h.FillTransparency ~= Chams.FillT then h.FillTransparency = Chams.FillT end
		if h.OutlineTransparency ~= Chams.OutlineT then h.OutlineTransparency = Chams.OutlineT end
		local dm = Chams.ThroughWalls and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
		if h.DepthMode ~= dm then h.DepthMode = dm end
	end
	for m in pairs(hl) do if not keep[m] then clear(m) end end
	Chams.Info = ("on, %d highlighted"):format(math.min(#want, LIMIT))
end

function Chams.SetEnabled(v)
	Chams.Enabled = v
	if not v then clearAll(); Chams.Info = "off"; return end
	if running then return end
	running = true
	task.spawn(function()
		while Chams.Enabled do
			local ok, err = pcall(tick)
			if not ok then Chams.Info = "error"; warn("[chams] " .. tostring(err)) end
			task.wait(0.2)
		end
		running = false
		clearAll()
	end)
end

function Chams.Destroy()
	Chams.Enabled = false
	clearAll()
	if folder then pcall(function() folder:Destroy() end) end
end

return Chams
