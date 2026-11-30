-- Every fighter on the map: player characters AND bots. respect_report showed character-like models in Workspace with no Player
-- behind them (match entries can have Bot = true), so ESP / aim work on character models, not on the Players list.
-- A unit = a direct child of Workspace that is a Model with a Humanoid, other than your own character.
-- Units.List() -> array of { model, plr (or nil for bots), name }. Kept up to date by ChildAdded / ChildRemoved plus a 1 s sweep
-- (some characters get their Humanoid a moment after they are parented).
local Players = game:GetService("Players")
local lp = Players.LocalPlayer

local Units = {}
local byModel = {}  -- model -> unit
local list = {}     -- array, rebuilt when the set changes
local dirty = true
local conns = {}

local function consider(m)
	if byModel[m] or not m:IsA("Model") or m == lp.Character then return end
	if not m:FindFirstChildOfClass("Humanoid") then return end
	local plr = Players:GetPlayerFromCharacter(m)
	byModel[m] = { model = m, plr = plr, name = plr and plr.DisplayName or m.Name, bot = plr == nil }
	dirty = true
end
local function drop(m)
	if byModel[m] then byModel[m] = nil; dirty = true end
end

function Units.List()
	if dirty then
		table.clear(list)
		for m, u in pairs(byModel) do
			if m.Parent == workspace and m ~= lp.Character then
				if not u.plr then -- a model can be claimed by a player after it was first seen
					local plr = Players:GetPlayerFromCharacter(m)
					if plr then u.plr, u.name, u.bot = plr, plr.DisplayName, false end
				end
				list[#list + 1] = u
			end
		end
		dirty = false
	end
	return list
end

function Units.Of(model) return byModel[model] end

function Units.Start()
	if #conns > 0 then return end
	for _, c in ipairs(workspace:GetChildren()) do consider(c) end
	conns[#conns + 1] = workspace.ChildAdded:Connect(function(c) task.defer(consider, c) end)
	conns[#conns + 1] = workspace.ChildRemoved:Connect(drop)
	task.spawn(function()
		while #conns > 0 do
			task.wait(1)
			for m in pairs(byModel) do if m.Parent ~= workspace or m == lp.Character then drop(m) end end
			for _, c in ipairs(workspace:GetChildren()) do consider(c) end
		end
	end)
end

function Units.Destroy()
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	table.clear(conns)
	table.clear(byModel); table.clear(list)
end

return Units
