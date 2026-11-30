-- Gun + movement mods for Respect PVP: no recoil, no spread, infinite stamina, no camera shake.
-- From respect_report (2026-11-30):
--   * gun stats: ReplicatedStorage.Shared.Config.WeaponData[gun] = { Fire, Recoil, Bloom, Handling, Ammo, Damage, Rig, Sounds, ... }
--     (Recoil / Bloom are sub-tables; the report only went one level deep, so the keys INSIDE them were not seen)
--   * the client's live state: ReplicatedStorage.Client.ClientState = { RecoilPitch, ShotRecoveryUntil, Exhausted, AimFOV, Downed, ... }
--   * stamina: character attribute Stamina (0..100) sent to the server by StaminaState(n, exhausted)
-- How it works: every gun table (found by require AND by walking the heap for tables that have Recoil + Bloom sub-tables, so the
-- live copy the game uses is hit even if require hands back another one) gets the numbers inside Recoil (no recoil) / Bloom (no
-- spread) pinned to 0. Keys that read like a time / speed / rate are left alone (the game divides by them). ClientState.RecoilPitch
-- is pinned to 0 and ClientState.Exhausted to false. Camera shake uses the generic heap scan (shake / punch / sway keys).
-- UNVERIFIED in game: which Recoil / Bloom keys actually drive the kick and the spread; the status line shows what was found.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer

local Mods = { NoRecoil = false, NoSpread = false, NoShake = false, InfStamina = false, Info = "idle" }

local SKIP = { "speed", "time", "recover", "rate", "duration", "damp", "delay", "return", "decay", "smooth", "regen", "cost", "drain", "rpm" }
local function has(s, list) for _, w in ipairs(list) do if s:find(w, 1, true) then return true end end return false end
local function zeroOf(v)
	local tv = typeof(v)
	if tv == "number" then return 0 end
	if tv == "Vector3" then return Vector3.zero end
	if tv == "Vector2" then return Vector2.zero end
	if tv == "NumberRange" then return NumberRange.new(0) end
	return nil
end
local function writable(t)
	if isreadonly and setreadonly then
		local ok, ro = pcall(isreadonly, t)
		if ok and ro then pcall(setreadonly, t, false) end
	end
end

-- pins[mod] = list of { t, k, v (original) }
local pins = { NoRecoil = {}, NoSpread = {}, NoShake = {} }
local clientState
local guns = {}

local function restore(mod)
	for _, h in ipairs(pins[mod]) do writable(h.t); pcall(rawset, h.t, h.k, h.v) end
	table.clear(pins[mod])
end

-- every zeroable number in t (and one level of sub-tables), except time / speed keys
local function collect(list, t, depth)
	for k, v in next, t do
		if type(k) == "string" and not has(k:lower(), SKIP) then
			if zeroOf(v) ~= nil then list[#list + 1] = { t = t, k = k, v = v }
			elseif type(v) == "table" and depth < 1 then collect(list, v, depth + 1) end
		end
	end
end

local function isGun(t) return type(rawget(t, "Recoil")) == "table" and type(rawget(t, "Bloom")) == "table" end

local function findTables()
	table.clear(guns)
	clientState = nil
	local seen = {}
	local function addGun(t) if not seen[t] then seen[t] = true; guns[#guns + 1] = t end end
	pcall(function()
		local shared = RS:FindFirstChild("Shared")
		local m = shared and shared:FindFirstChild("WeaponData", true)
		if m and m:IsA("ModuleScript") then
			local data = require(m)
			if type(data) == "table" then for _, g in pairs(data) do if type(g) == "table" and isGun(g) then addGun(g) end end end
		end
	end)
	pcall(function()
		local cl = RS:FindFirstChild("Client")
		local m = cl and cl:FindFirstChild("ClientState")
		if m and m:IsA("ModuleScript") then
			local st = require(m)
			if type(st) == "table" and rawget(st, "RecoilPitch") ~= nil then clientState = st end
		end
	end)
	if getgc then
		local ok, gc = pcall(getgc, true)
		if ok then
			for _, t in ipairs(gc) do
				if type(t) == "table" then
					if isGun(t) then addGun(t)
					elseif not clientState and rawget(t, "RecoilPitch") ~= nil and rawget(t, "ShotRecoveryUntil") ~= nil then clientState = t end
				end
			end
		end
	end
end

local function shakeScan()
	if not getgc then return end
	local ok, gc = pcall(getgc, true)
	if not ok then return end
	for _, t in ipairs(gc) do
		if type(t) == "table" then
			local n = 0
			for k, v in next, t do
				n = n + 1
				if n > 80 then break end
				if type(k) == "string" then
					local lk = k:lower()
					if (lk:find("shake", 1, true) or lk:find("punch", 1, true) or lk:find("sway", 1, true)) and not has(lk, SKIP) and zeroOf(v) ~= nil then
						pins.NoShake[#pins.NoShake + 1] = { t = t, k = k, v = v }
					end
				end
			end
		end
	end
end

local function scan()
	for mod in pairs(pins) do restore(mod) end
	findTables()
	for _, g in ipairs(guns) do
		if Mods.NoRecoil then collect(pins.NoRecoil, g.Recoil, 0) end
		if Mods.NoSpread then
			collect(pins.NoSpread, g.Bloom, 0)
			-- spread numbers that sit directly in Fire / Handling (e.g. a "Spread" key) count too
			for _, sub in ipairs({ "Fire", "Handling" }) do
				local s = rawget(g, sub)
				if type(s) == "table" then
					for k, v in next, s do
						if type(k) == "string" and k:lower():find("spread", 1, true) and not has(k:lower(), SKIP) and zeroOf(v) ~= nil then
							pins.NoSpread[#pins.NoSpread + 1] = { t = s, k = k, v = v }
						end
					end
				end
			end
		end
	end
	if Mods.NoShake then shakeScan() end
	Mods.Info = ("%d guns · recoil %d · spread %d · shake %d · client state %s"):format(#guns, #pins.NoRecoil, #pins.NoSpread, #pins.NoShake,
		clientState and "found" or "missing")
end

local function pin()
	for mod, list in pairs(pins) do
		if Mods[mod] then
			for _, h in ipairs(list) do
				local z = zeroOf(h.v)
				if rawget(h.t, h.k) ~= z then writable(h.t); rawset(h.t, h.k, z) end
			end
		end
	end
	local cs = clientState
	if cs then
		if Mods.NoRecoil and rawget(cs, "RecoilPitch") ~= 0 then rawset(cs, "RecoilPitch", 0) end
		if Mods.InfStamina then
			if rawget(cs, "Exhausted") == true then rawset(cs, "Exhausted", false) end
			local s = rawget(cs, "Stamina")
			if type(s) == "number" and s < 100 then rawset(cs, "Stamina", 100) end
		end
	end
end

local function anyOn() return Mods.NoRecoil or Mods.NoSpread or Mods.NoShake or Mods.InfStamina end

local pending = false
local function rescan(delay)
	if pending or not anyOn() then return end
	pending = true
	task.delay(delay or 0, function()
		pending = false
		if anyOn() then local ok, err = pcall(scan); if not ok then Mods.Info = "error"; warn("[gunmods] " .. tostring(err)) end end
	end)
end

local bound, conns = nil, {}
local function hookChar(c)
	rescan(1.5)
	conns[#conns + 1] = c.ChildAdded:Connect(function(t) if t:IsA("Tool") then rescan(0.4) end end)
end

function Mods.Set(name, v)
	Mods[name] = v
	if pins[name] and not v then restore(name) end
	if anyOn() then
		if not bound then
			bound = "SRespectMods" .. math.random(1e5, 9e5)
			RunService:BindToRenderStep(bound, Enum.RenderPriority.First.Value, function() pcall(pin) end)
			conns[#conns + 1] = RunService.Heartbeat:Connect(function() pcall(pin) end)
			if lp.Character then hookChar(lp.Character) end
			conns[#conns + 1] = lp.CharacterAdded:Connect(hookChar)
		end
		rescan(0)
	else
		Mods.Info = "idle"
	end
end

function Mods.Rescan() rescan(0) end

function Mods.Destroy()
	Mods.NoRecoil, Mods.NoSpread, Mods.NoShake, Mods.InfStamina = false, false, false, false
	for mod in pairs(pins) do restore(mod) end
	if bound then pcall(function() RunService:UnbindFromRenderStep(bound) end); bound = nil end
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	table.clear(conns)
end

return Mods
