-- Respect PVP game layer: the remotes, the live match (MatchUpdate), hits / damage events and staff on the server.
-- CONFIRMED from respect_report (2026-11-30, one 1v1 Glock round):
--   * remotes: ReplicatedStorage.BetweenSides.Remotes.Events.<Name> and ReplicatedStorage.BetweenSides.UnreliabreRemotes.Events.<Name>
--     (the game spells it "Unreliabre")
--   * S>C MatchUpdate(table): Mode "1v1", Rules "Classic", Phase "Vote" / "Countdown" / "Live", Round, Target (rounds to win),
--     Score {[1]=n,[2]=n}, Team (YOUR team), FreeForAll, Map, Loadout, Ends (os.time-style), Players = list of
--     { Name, UserId, Team, Alive, Bot, Kills, Deaths, Damage, Headshots, Score, Assists, Ready }
--   * S>C WeaponHit{ Name, Damage, Headshot, Killed, ArmorBroken, At, Head } when YOUR shot lands
--   * S>C Hurt{ By (UserId), Damage, Armor, Head, Broken, From } when YOU are hit
--   * Player attributes Admin (bool) / AdminLevel (number) on every player
-- Only listens (OnClientEvent); nothing here sends anything to the server.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer

local Match = { State = nil, LastUpdate = 0, Info = "no match yet" }

local listeners = { update = {}, hit = {}, hurt = {}, staff = {} }
function Match.On(kind, fn) table.insert(listeners[kind], fn) end
local function emit(kind, ...)
	for _, fn in ipairs(listeners[kind]) do task.spawn(fn, ...) end
end

-- remote lookup (cached; nil when the game renamed it)
local cache = {}
function Match.Remote(name, unreliable)
	local key = (unreliable and "u:" or "r:") .. name
	local r = cache[key]
	if r and r.Parent then return r end
	local root = RS:FindFirstChild("BetweenSides")
	local grp = root and root:FindFirstChild(unreliable and "UnreliabreRemotes" or "Remotes")
	local ev = grp and grp:FindFirstChild("Events")
	r = ev and ev:FindFirstChild(name)
	cache[key] = r
	return r
end

-- the match players list as UserId -> entry (bots have no UserId, so they are keyed by Name)
local byId, byName = {}, {}
local function index(st)
	table.clear(byId); table.clear(byName)
	if type(st) ~= "table" or type(st.Players) ~= "table" then return end
	for _, p in pairs(st.Players) do
		if type(p) == "table" then
			if p.UserId then byId[p.UserId] = p end
			if p.Name then byName[p.Name] = p end
		end
	end
end

function Match.InMatch()
	local st = Match.State
	return st ~= nil and (st.Phase == "Live" or st.Phase == "Countdown")
end
function Match.FreeForAll() return Match.State ~= nil and Match.State.FreeForAll == true end
function Match.MyTeam() return Match.State and Match.State.Team end
-- match entry for a player or a bot model name (nil when not in the current match)
function Match.Entry(plr, name)
	if plr then return byId[plr.UserId] or byName[plr.Name] end
	return name and byName[name]
end

function Match.Describe()
	local st = Match.State
	if not st then return "no match yet" end
	local sc = type(st.Score) == "table" and st.Score or {}
	local mine = st.Team
	local other = mine == 1 and 2 or 1
	return ("%s %s · %s · round %s · %s-%s"):format(tostring(st.Mode or "?"), tostring(st.Rules or ""), tostring(st.Phase or "?"),
		tostring(st.Round or "?"), tostring(sc[mine] or 0), tostring(sc[other] or 0))
end

local conns = {}
local function hook(name, unreliable, fn)
	local r = Match.Remote(name, unreliable)
	if r and r:IsA("RemoteEvent") or (r and r:IsA("UnreliableRemoteEvent")) then
		conns[#conns + 1] = r.OnClientEvent:Connect(function(...) pcall(fn, ...) end)
		return true
	end
	return false
end

-- STAFF: players whose Admin / AdminLevel attribute says staff
local staffSeen = {}
local function isStaff(plr)
	local a, lvl = plr:GetAttribute("Admin"), plr:GetAttribute("AdminLevel")
	return a == true or (type(lvl) == "number" and lvl > 0)
end
local function checkStaff(plr)
	if plr == lp then return end
	local s = isStaff(plr)
	if s and not staffSeen[plr] then staffSeen[plr] = true; emit("staff", plr, true)
	elseif not s and staffSeen[plr] then staffSeen[plr] = nil end
end
function Match.Staff()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do if p ~= lp and isStaff(p) then list[#list + 1] = p end end
	return list
end

function Match.Start()
	if #conns > 0 then return end
	local ok = hook("MatchUpdate", false, function(st)
		if type(st) ~= "table" then return end
		Match.State, Match.LastUpdate = st, os.clock()
		index(st)
		Match.Info = Match.Describe()
		emit("update", st)
	end)
	hook("WeaponHit", false, function(t) if type(t) == "table" then emit("hit", t) end end)
	hook("Hurt", false, function(t) if type(t) == "table" then emit("hurt", t) end end)
	if not ok then Match.Info = "MatchUpdate remote not found (game updated?)" end
	for _, p in ipairs(Players:GetPlayers()) do
		checkStaff(p)
		conns[#conns + 1] = p.AttributeChanged:Connect(function(k) if k == "Admin" or k == "AdminLevel" then checkStaff(p) end end)
	end
	conns[#conns + 1] = Players.PlayerAdded:Connect(function(p)
		task.delay(2, function() checkStaff(p) end) -- attributes arrive a moment after the player
		conns[#conns + 1] = p.AttributeChanged:Connect(function(k) if k == "Admin" or k == "AdminLevel" then checkStaff(p) end end)
	end)
	conns[#conns + 1] = Players.PlayerRemoving:Connect(function(p) staffSeen[p] = nil end)
end

function Match.Destroy()
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	table.clear(conns)
	for k in pairs(listeners) do table.clear(listeners[k]) end
end

return Match
