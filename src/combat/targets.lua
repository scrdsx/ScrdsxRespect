-- Target filter shared by the aimbot, silent aim, spin aimbot, triggerbot and ESP colours: who is an enemy, who must NOT be shot.
-- CONFIRMED from respect_report (2026-11-30):
--   * no Roblox Teams. Every character gets a "Team" attribute (1 / 2) when it spawns into a round; MatchUpdate.Team is yours.
--   * MatchUpdate.Players lists everyone in YOUR match with Team and Alive; FreeForAll = true in the no-team modes.
--   * the server runs several arenas at once, so other matches' players / bots are on the map too: "Only my match" skips them.
-- NOT CONFIRMED (the round never showed them): how spawn protection and downed look on a character. SpawnProtectionController and
-- DownedController exist, so the checks below look at the usual signals (ForceField, Downed / Knocked / SpawnProtected attributes)
-- and an optional fixed spawn grace.
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local Match = __import("game/match")

local Targets = {
	OnlyMatch = true,
	SkipShielded = true,
	SkipDowned = true,
	SkipFriends = false,
	SkipBots = false,
	SpawnGrace = 0,
}

local spawnedAt = setmetatable({}, { __mode = "k" })
local seenConn = workspace.ChildAdded:Connect(function(c) if c:IsA("Model") then spawnedAt[c] = os.clock() end end)

local function myTeam()
	local ch = lp.Character
	local t = ch and ch:GetAttribute("Team")
	if t ~= nil then return t end
	return Match.MyTeam()
end

-- IsFriendsWith is a web call that yields, so it runs once per player in the background and is cached
local friendCache = {}
function Targets.IsFriend(plr)
	if not plr then return false end
	local c = friendCache[plr.UserId]
	if c == nil then
		friendCache[plr.UserId] = false
		task.spawn(function()
			local ok, f = pcall(lp.IsFriendsWith, lp, plr.UserId)
			friendCache[plr.UserId] = ok and f or false
		end)
		return false
	end
	return c
end

-- same side as you (never true in free-for-all)
function Targets.IsTeammate(model, plr)
	if plr == lp or model == lp.Character then return true end
	if Match.FreeForAll() then return false end
	local mine, theirs = myTeam(), model:GetAttribute("Team")
	if mine ~= nil and theirs ~= nil then return mine == theirs end
	local e = Match.Entry(plr, model.Name)
	if e and e.Team ~= nil and mine ~= nil then return e.Team == mine end
	return false
end

-- in the same match as you (true when no match info is known yet)
function Targets.InMyMatch(model, plr)
	if not Match.State then return true end
	return Match.Entry(plr, model.Name) ~= nil
end

function Targets.IsShielded(ch)
	if ch:FindFirstChildOfClass("ForceField") then return true end
	if ch:GetAttribute("SpawnProtected") == true or ch:GetAttribute("SpawnShield") == true or ch:GetAttribute("Protected") == true then return true end
	local s = spawnedAt[ch]
	if Targets.SpawnGrace > 0 and s and os.clock() - s < Targets.SpawnGrace then return true end
	return false
end

function Targets.IsDowned(ch)
	return ch:GetAttribute("Downed") == true or ch:GetAttribute("Knocked") == true
end

-- the enemy check ESP uses for colours (no alive / protection filtering)
function Targets.IsEnemy(model, plr)
	return not Targets.IsTeammate(model, plr)
end

-- true if this unit may be shot right now
function Targets.Valid(u)
	local ch = u.model
	local hum = ch and ch.Parent and ch:FindFirstChildOfClass("Humanoid")
	if not (hum and hum.Health > 0) then return false end
	if Targets.IsTeammate(ch, u.plr) then return false end
	if Targets.SkipBots and u.bot then return false end
	if Targets.OnlyMatch and Match.InMatch() and not Targets.InMyMatch(ch, u.plr) then return false end
	local e = Match.Entry(u.plr, ch.Name)
	if e and e.Alive == false then return false end
	if Targets.SkipFriends and Targets.IsFriend(u.plr) then return false end
	if Targets.SkipShielded and Targets.IsShielded(ch) then return false end
	if Targets.SkipDowned and Targets.IsDowned(ch) then return false end
	return true
end

function Targets.Destroy() pcall(function() seenConn:Disconnect() end) end

return Targets
