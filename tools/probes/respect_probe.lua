-- respect_probe.lua : Respect PVP [BETA] (place 103921126484906, universe 10772490127, VOLL Games) dump for the script.
-- Same studio as Outside, made a day earlier, so section 0 checks every Outside signal first (RS.Net remotes, CoreWeaponData,
-- Weapon / Downed / SpawnShield / ClanId attributes, HeldGuns, SafeOutline). The rest finds what this game does differently:
-- teams / rounds / modes, spawn protection, how guns fire, recoil/spread/stamina tables, anticheat names.
-- How to run it:
--   1. execute it in a full-ish server (best right before / during a round start if the game has rounds)
--   2. stay near a spawn for a bit so a few players spawn near you
--   3. take out a gun, fire a full mag at a wall, reload; swap to every other weapon/slot you have once; melee a few times
--   4. sprint / slide / jump until stamina drops (if the game has it)
--   5. if you can: die once, kill someone, sit through a round end / map change
--   6. press Right Ctrl  -> clipboard + workspace/respect_report.txt (stops by itself after 5 minutes)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Teams = game:GetService("Teams")
local CS = game:GetService("CollectionService")
local lp = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G
if env.RespectProbe then pcall(env.RespectProbe.Stop) end

local T0 = os.clock()
local out, active, conns = {}, true, {}
local function log(s) out[#out + 1] = ("[+%6.2f] %s"):format(os.clock() - T0, s) end
local function full(i) local ok, r = pcall(game.GetFullName, i); return ok and r or tostring(i) end
local function v3(v) return ("(%.1f,%.1f,%.1f)"):format(v.X, v.Y, v.Z) end
local function col(c) return ("rgb(%d,%d,%d)"):format(c.R * 255, c.G * 255, c.B * 255) end
local function fmt(v, depth)
	depth = depth or 0
	local t = typeof(v)
	if t == "Instance" then return "<" .. v.ClassName .. " " .. full(v) .. ">" end
	if t == "Vector3" then return "V3" .. v3(v) end
	if t == "CFrame" then return "CF" .. v3(v.Position) end
	if t == "Color3" then return col(v) end
	if t == "table" then
		if depth > 1 then return "{...}" end
		local p = {}
		for k, x in pairs(v) do p[#p + 1] = tostring(k) .. "=" .. fmt(x, depth + 1); if #p > 12 then p[#p + 1] = "..."; break end end
		return "{" .. table.concat(p, ", ") .. "}"
	end
	if t == "string" then return ("%q"):format(v:sub(1, 80)) end
	return tostring(v)
end
local function attrs(i)
	local p = {}
	local ok, a = pcall(i.GetAttributes, i)
	if ok then for k, v in pairs(a) do p[#p + 1] = k .. "=" .. fmt(v) end end
	table.sort(p)
	return table.concat(p, "  ")
end
local function tags(i)
	local ok, t = pcall(CS.GetTags, CS, i)
	return ok and #t > 0 and ("  tags: " .. table.concat(t, ",")) or ""
end
local VISUAL = { Highlight = true, ForceField = true, SelectionBox = true, BoxHandleAdornment = true, ParticleEmitter = true,
	Beam = true, PointLight = true, BillboardGui = true }
local function describe(d)
	local s = d.ClassName .. " " .. d.Name
	pcall(function()
		if d:IsA("Highlight") then
			s = s .. (" fill=%s/%.2f outline=%s/%.2f enabled=%s adornee=%s"):format(col(d.FillColor), d.FillTransparency,
				col(d.OutlineColor), d.OutlineTransparency, tostring(d.Enabled), d.Adornee and full(d.Adornee) or "nil")
		elseif d:IsA("ForceField") then s = s .. " visible=" .. tostring(d.Visible)
		elseif d:IsA("BillboardGui") then
			local txt = {}
			for _, l in ipairs(d:GetDescendants()) do if l:IsA("TextLabel") and l.Text ~= "" then txt[#txt + 1] = l.Name .. "=" .. ("%q"):format(l.Text:sub(1, 40)) .. " " .. col(l.TextColor3) end end
			s = s .. " texts: " .. table.concat(txt, " | ")
		end
	end)
	local a = attrs(d)
	return s .. (a ~= "" and ("  attrs: " .. a) or "")
end
local function hint(s, words) s = s:lower(); for _, w in ipairs(words) do if s:find(w, 1, true) then return true end end return false end

-- 0. OUTSIDE SIGNALS: same studio, so check what carried over before anything else ------------------------------------------------
log("place " .. game.PlaceId .. "  job " .. game.JobId .. "  players " .. #Players:GetPlayers() .. "  me " .. lp.Name)
local function has(path)
	local cur = game
	for part in path:gmatch("[^%.]+") do
		local ok, nxt = pcall(function() return cur:FindFirstChild(part) end)
		if not ok or not nxt then return nil end
		cur = nxt
	end
	return cur
end
for _, p in ipairs({ "ReplicatedStorage.Net", "ReplicatedStorage.Shared", "ReplicatedStorage.Shared.CoreWeaponData",
	"ReplicatedStorage.Shared.CoreWeapons", "ReplicatedStorage.Shared.CoreMove", "ReplicatedStorage.Shared.Rules", "Workspace.HeldGuns" }) do
	local i = has(p)
	log(("[outside check] %s : %s"):format(p, i and (i.ClassName .. " (" .. #i:GetChildren() .. " children)") or "MISSING"))
end
local net = has("ReplicatedStorage.Net")
if net then
	local names = {}
	for _, r in ipairs(net:GetDescendants()) do names[#names + 1] = r.Name .. ":" .. r.ClassName end
	log("[outside check] RS.Net: " .. table.concat(names, ", "))
end
local shared = has("ReplicatedStorage.Shared")
if shared then
	local names = {}
	for _, m in ipairs(shared:GetDescendants()) do names[#names + 1] = m.Name .. ":" .. m.ClassName end
	log("[outside check] RS.Shared: " .. table.concat(names, ", "))
end
-- full weapon stats table (every gun, every key) if it carried over
local cwd = has("ReplicatedStorage.Shared.CoreWeaponData")
if cwd and cwd:IsA("ModuleScript") then
	local ok, data = pcall(require, cwd)
	if ok and type(data) == "table" then
		local top = {}
		for k, v in pairs(data) do top[#top + 1] = tostring(k) .. ":" .. type(v) end
		log("[CoreWeaponData] top keys: " .. table.concat(top, ", "))
		local stats = data.Stats or data.stats or data.Weapons
		if type(stats) == "table" then
			for gun, s in pairs(stats) do
				local keys = {}
				if type(s) == "table" then for k, v in pairs(s) do keys[#keys + 1] = tostring(k) .. "=" .. fmt(v, 1) end end
				table.sort(keys)
				log(("[CoreWeaponData] %s : %s"):format(tostring(gun), table.concat(keys, "  "):sub(1, 900)))
			end
		end
	else
		log("[CoreWeaponData] require failed: " .. tostring(data))
	end
end
local OUTSIDE_ATTRS = { "Weapon", "Downed", "Crawl", "DownedUntil", "DownedGraceUntil", "Ragdolled", "SpawnShield", "InCreator" }
local OUTSIDE_PATTRS = { "ClanId", "ClanName", "ClanTag", "ClanColor", "PartyId" }

-- 1. OVERVIEW: teams, leaderstats, player data, global round/match state -----------------------------------------------------------
log("Teams: " .. #Teams:GetTeams())
for _, t in ipairs(Teams:GetTeams()) do log(("   team %s color=%s auto=%s players=%d"):format(t.Name, tostring(t.TeamColor), tostring(t.AutoAssignable), #t:GetPlayers())) end
local function playerInfo(plr)
	local oa = {}
	for _, k in ipairs(OUTSIDE_PATTRS) do local v = plr:GetAttribute(k); if v ~= nil then oa[#oa + 1] = k end end
	log(("== player %s (%s) team=%s neutral=%s  outside-attrs-present: [%s]  attrs: %s%s"):format(plr.Name, plr.DisplayName,
		plr.Team and plr.Team.Name or "nil", tostring(plr.Neutral), table.concat(oa, ","), attrs(plr), tags(plr)))
	for _, c in ipairs(plr:GetChildren()) do
		if not (c:IsA("Backpack") or c:IsA("PlayerGui") or c:IsA("PlayerScripts") or c:IsA("StarterGear")) then
			local vals = {}
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("ValueBase") then vals[#vals + 1] = d.Name .. "=" .. fmt(d.Value); if #vals > 25 then vals[#vals + 1] = "..."; break end end
			end
			log(("      %s:%s  %s  %s"):format(c.Name, c.ClassName, attrs(c), table.concat(vals, "  ")))
		end
	end
	local bp = plr:FindFirstChildOfClass("Backpack")
	if bp then
		local tools = {}
		for _, t in ipairs(bp:GetChildren()) do tools[#tools + 1] = t.Name .. ":" .. t.ClassName end
		log("      backpack: " .. table.concat(tools, ", "))
	end
end
for _, p in ipairs(Players:GetPlayers()) do playerInfo(p) end

-- round / mode / map state usually lives as attributes or values on these
local ROUND = { "round", "match", "mode", "map", "timer", "time", "state", "phase", "intermission", "status", "kills", "score", "winner", "vote" }
local GLOBALS = { workspace, RS, game:GetService("Lighting") }
for _, g in ipairs(GLOBALS) do
	local a = attrs(g)
	if a ~= "" then log(("[global] %s attrs: %s"):format(g.Name, a)) end
	for _, d in ipairs(g:GetChildren()) do
		if d:IsA("ValueBase") or (d:IsA("Folder") and hint(d.Name, ROUND)) then
			local vals = {}
			for _, v in ipairs(d:IsA("Folder") and d:GetDescendants() or { d }) do
				if v:IsA("ValueBase") then vals[#vals + 1] = v.Name .. "=" .. fmt(v.Value) end
			end
			log(("[global] %s.%s : %s  %s"):format(g.Name, d.Name, d.ClassName, table.concat(vals, "  ")))
		end
	end
end
local roundCount = {}
local function watchGlobal(inst, label)
	conns[#conns + 1] = inst.AttributeChanged:Connect(function(k)
		if not active then return end
		roundCount[label .. k] = (roundCount[label .. k] or 0) + 1
		if roundCount[label .. k] <= 25 then log(("   ~ [global] %s attr %s = %s"):format(label, k, fmt(inst:GetAttribute(k)))) end
	end)
end
for _, g in ipairs(GLOBALS) do watchGlobal(g, g.Name) end
for _, g in ipairs(GLOBALS) do
	for _, v in ipairs(g:GetDescendants()) do
		if v:IsA("ValueBase") and hint(v.Name, ROUND) and not Players:GetPlayerFromCharacter(v:FindFirstAncestorOfClass("Model")) then
			conns[#conns + 1] = v.Changed:Connect(function(val)
				if not active then return end
				local key = full(v)
				roundCount[key] = (roundCount[key] or 0) + 1
				if roundCount[key] <= 25 then log(("   ~ [global] %s = %s"):format(key, fmt(val))) end
			end)
		end
	end
end

-- 2. CHARACTERS: health, attributes, odd children, overhead tags, visual protection -----------------------------------------------
local function snapshot(plr, why)
	local ch = plr.Character
	if not ch then return end
	local hum = ch:FindFirstChildOfClass("Humanoid")
	local oa = {}
	for _, k in ipairs(OUTSIDE_ATTRS) do if ch:GetAttribute(k) ~= nil then oa[#oa + 1] = k end end
	log(("-- %s  %s  hp=%s/%s state=%s  outside-attrs-present: [%s]  attrs: %s%s"):format(why, plr.Name, hum and ("%.0f"):format(hum.Health) or "?",
		hum and ("%.0f"):format(hum.MaxHealth) or "?", hum and tostring(hum:GetState()) or "?", table.concat(oa, ","), attrs(ch), tags(ch)))
	if hum then local ha = attrs(hum); if ha ~= "" then log("      humanoid attrs: " .. ha) end end
	for _, d in ipairs(ch:GetDescendants()) do
		if VISUAL[d.ClassName] then log("      " .. d:GetFullName():sub(#ch:GetFullName() + 2) .. " : " .. describe(d)) end
	end
	local odd = {}
	for _, c in ipairs(ch:GetChildren()) do
		if not (c:IsA("BasePart") or c:IsA("Accessory") or c:IsA("Clothing") or c:IsA("BodyColors") or c:IsA("Humanoid") or c:IsA("ShirtGraphic")) then
			local extra = ""
			if c:IsA("ValueBase") then extra = "=" .. fmt(c.Value) elseif c:IsA("Tool") then extra = "{" .. attrs(c) .. "}" end
			odd[#odd + 1] = c.Name .. ":" .. c.ClassName .. extra
		end
	end
	log("      non-body children: " .. table.concat(odd, ", "))
end
for _, p in ipairs(Players:GetPlayers()) do snapshot(p, "now") end

-- highlights outside characters (team / protection outlines often live in the camera or PlayerGui)
local function outsideHighlights(why)
	local roots = { workspace.CurrentCamera, lp:FindFirstChildOfClass("PlayerGui"), workspace }
	local n = 0
	for i, r in ipairs(roots) do
		local list = (i == 3) and r:GetChildren() or r:GetDescendants()
		for _, d in ipairs(list) do
			if d:IsA("Highlight") then n = n + 1; if n <= 40 then log(("   [%s] %s : %s"):format(why, full(d), describe(d))) end end
		end
	end
	log(("   [%s] %d highlights outside characters"):format(why, n))
end
outsideHighlights("start")

-- 3. WATCH: spawns (first 20 s), attribute changes that look like state / protection / team / combat, at any time ----------------
local STATE = { "down", "knock", "dead", "ragdoll", "revive", "safe", "spawn", "shield", "protect", "god", "invinc", "immun", "combat",
	"crew", "clan", "team", "party", "squad", "stun", "weapon", "gun", "slot", "equip", "aim", "ads", "stamina", "sprint", "slide",
	"kill", "streak", "respawn", "alive", "playing", "lobby", "spectat", "afk", "menu" }
local stateCount = {}
local function watchSpawn(plr, ch)
	local born = os.clock()
	local function young() return active and os.clock() - born < 20 end
	task.delay(0.1, function() if young() then snapshot(plr, "spawned") end end)
	conns[#conns + 1] = ch.ChildAdded:Connect(function(d)
		if active and not d:IsA("BasePart") and not d:IsA("Accessory") then
			if young() or hint(d.Name, STATE) or VISUAL[d.ClassName] then log(("   + %.1fs %s  %s"):format(os.clock() - born, plr.Name, describe(d))) end
		end
	end)
	conns[#conns + 1] = ch.ChildRemoved:Connect(function(d)
		if active and (VISUAL[d.ClassName] or hint(d.Name, STATE)) then log(("   - %.1fs %s  %s"):format(os.clock() - born, plr.Name, describe(d))) end
	end)
	conns[#conns + 1] = ch.AttributeChanged:Connect(function(k)
		if not active then return end
		stateCount[k] = (stateCount[k] or 0) + 1
		if (young() or hint(k, STATE)) and stateCount[k] <= 40 then log(("   ~ %.1fs %s  char attr %s = %s"):format(os.clock() - born, plr.Name, k, fmt(ch:GetAttribute(k)))) end
	end)
	local hum = ch:WaitForChild("Humanoid", 5)
	if hum then
		conns[#conns + 1] = hum.StateChanged:Connect(function(_, new)
			if active and (new == Enum.HumanoidStateType.Physics or new == Enum.HumanoidStateType.Dead or new == Enum.HumanoidStateType.Ragdoll or new == Enum.HumanoidStateType.FallingDown) then
				log(("   * %s state -> %s  hp=%.0f  attrs: %s"):format(plr.Name, tostring(new), hum.Health, attrs(ch)))
			end
		end)
		local lastLow = false
		conns[#conns + 1] = hum.HealthChanged:Connect(function(h)
			local low = h <= hum.MaxHealth * 0.15
			if active and low ~= lastLow then lastLow = low; log(("   * %s hp %.0f (%s)  attrs: %s"):format(plr.Name, h, low and "LOW" or "back up", attrs(ch))) end
		end)
	end
	task.delay(3, function() if young() then outsideHighlights(plr.Name .. " +3s") end end)
end
local function watchPlayer(plr)
	if plr.Character then task.spawn(watchSpawn, plr, plr.Character) end
	conns[#conns + 1] = plr.CharacterAdded:Connect(function(ch) watchSpawn(plr, ch) end)
	conns[#conns + 1] = plr.AttributeChanged:Connect(function(k)
		if active and hint(k, STATE) then log(("   ~ player %s attr %s = %s"):format(plr.Name, k, fmt(plr:GetAttribute(k)))) end
	end)
	conns[#conns + 1] = plr:GetPropertyChangedSignal("Team"):Connect(function()
		if active then log(("   ~ player %s team -> %s"):format(plr.Name, plr.Team and plr.Team.Name or "nil")) end
	end)
	local ls = plr:FindFirstChild("leaderstats")
	if ls then
		for _, v in ipairs(ls:GetChildren()) do
			if v:IsA("ValueBase") then
				conns[#conns + 1] = v.Changed:Connect(function(val)
					if active and plr == lp then log(("   ~ my leaderstat %s = %s"):format(v.Name, fmt(val))) end
				end)
			end
		end
	end
end
for _, p in ipairs(Players:GetPlayers()) do watchPlayer(p) end
conns[#conns + 1] = Players.PlayerAdded:Connect(watchPlayer)

-- 4. REMOTES: full list (names say a lot) + server->client events that look relevant -------------------------------------------
local REMOTE_HINT = { "shoot", "fire", "hit", "damage", "bullet", "gun", "weapon", "reload", "knife", "melee", "slash", "aim", "equip",
	"camview", "kill", "death", "round", "match", "spawn", "team", "safe", "anti", "cheat", "kick", "ban", "flag", "detect", "log",
	"report", "check", "verify", "ping", "beat" }
local remotes, scCount = 0, {}
for _, d in ipairs(game:GetDescendants()) do
	local isRE = d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent")
	if isRE or d:IsA("RemoteFunction") or (d:IsA("BindableEvent") and hint(d.Name, REMOTE_HINT)) then
		remotes = remotes + 1
		if remotes <= 250 then log(("remote %s %s%s"):format(d.ClassName, full(d), hint(d.Name, REMOTE_HINT) and "  <-" or "")) end
		if isRE then
			conns[#conns + 1] = d.OnClientEvent:Connect(function(...)
				if not active then return end
				local key = full(d)
				scCount[key] = (scCount[key] or 0) + 1
				if scCount[key] > 10 then return end
				local a = table.pack(...)
				for i = 1, a.n do a[i] = fmt(a[i]) end
				log(("S>C %s (%s)"):format(key, table.concat(a, ", ", 1, a.n)))
			end)
		end
	end
end
log(remotes .. " remotes")

-- 5. CLIENT -> SERVER: shot / melee / everything you send while doing the steps ------------------------------------------------
local queue, csCount = {}, {}
local hooked = false
pcall(function()
	local old
	old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		local m = getnamecallmethod()
		if active and (m == "FireServer" or m == "InvokeServer") and not checkcaller() then
			local src = "?"
			pcall(function() src = debug.info(3, "s") end)
			queue[#queue + 1] = { self, m, table.pack(...), src }
		end
		setnamecallmethod(m)
		return old(self, ...)
	end))
	hooked = true
end)
log("namecall hook " .. (hooked and "on" or "FAILED"))
conns[#conns + 1] = RunService.Heartbeat:Connect(function()
	while #queue > 0 do
		local q = table.remove(queue, 1)
		local key = full(q[1])
		csCount[key] = (csCount[key] or 0) + 1
		if csCount[key] <= 15 then
			local a = {}
			for i = 1, q[3].n do a[i] = fmt(q[3][i]) end
			log(("C>S %s %s (%s)  from %s"):format(q[2], key, table.concat(a, " , "), tostring(q[4])))
		elseif csCount[key] == 16 then
			log("C>S " .. key .. " (muted after 15)")
		end
	end
end)
local actors = 0
for _, d in ipairs(game:GetDescendants()) do if d:IsA("Actor") then actors = actors + 1; if actors <= 15 then log("Actor: " .. full(d)) end end end
log(actors .. " Actors in the game (namecall hooks do not see code running inside Actors)")

-- 6. SCRIPTS / MODULES: names that say anticheat, guns, combat, rounds ------------------------------------------------------------
local SCRIPT_HINT = { "anti", "cheat", "guard", "detect", "secur", "integrity", "gun", "weapon", "combat", "melee", "knife", "core",
	"recoil", "spread", "camera", "team", "round", "match", "spawn", "safe", "shield", "stamina", "sprint", "move", "rules" }
pcall(function()
	local list = (getscripts and getscripts()) or {}
	local n = 0
	for _, s in ipairs(list) do
		local name = full(s)
		if s.Name:lower() == "ac" or hint(name, SCRIPT_HINT) then n = n + 1; if n <= 150 then log(("script %s %s"):format(s.ClassName, name)) end end
	end
	log(("%d scripts total, %d with interesting names"):format(#list, n))
end)

-- config-looking modules in ReplicatedStorage (first 50)
local reqd = 0
for _, m in ipairs(RS:GetDescendants()) do
	if m:IsA("ModuleScript") and reqd < 50 and hint(full(m), { "gun", "weapon", "item", "tool", "config", "setting", "stat", "data",
		"knife", "melee", "core", "rules", "round", "mode", "map" }) then
		local ok, r = pcall(require, m)
		reqd = reqd + 1
		log("module " .. full(m) .. " -> " .. (ok and fmt(r) or ("require failed: " .. tostring(r))))
	end
end

-- 7. WEAPONS: Tools if the game uses them, HeldGuns models if it works like Outside ----------------------------------------------
local function toolDump(t, why)
	log(("== weapon [%s] %s : %s  attrs: %s%s"):format(why, full(t), t.ClassName, attrs(t), tags(t)))
	local n = 0
	for _, d in ipairs(t:GetDescendants()) do
		if not d:IsA("BasePart") or hint(d.Name, { "muzzle", "barrel", "fire", "flash", "aim", "sight" }) then
			n = n + 1
			if n <= 40 then
				local extra = d:IsA("ValueBase") and ("=" .. fmt(d.Value)) or ""
				local a = attrs(d)
				log(("      %s:%s%s%s"):format(d:GetFullName():sub(#t:GetFullName() + 2), d.ClassName, extra, a ~= "" and ("  " .. a) or ""))
			end
		end
	end
end
local bp = lp:FindFirstChildOfClass("Backpack")
if bp then for _, t in ipairs(bp:GetChildren()) do if t:IsA("Tool") then toolDump(t, "backpack") end end end
for _, d in ipairs(RS:GetDescendants()) do if d:IsA("Tool") then toolDump(d, "RS"); break end end
local held = workspace:FindFirstChild("HeldGuns")
if held then
	for i, g in ipairs(held:GetChildren()) do if i <= 3 then toolDump(g, "HeldGuns") end end
end

-- 8. HEAP: recoil / spread / stamina / camera shake tables + which scripts own them ------------------------------------------------
local function heapScan(tag)
	if not getgc then log("no getgc"); return end
	local ok, gc = pcall(getgc, true)
	if not ok then log("getgc failed"); return end
	local WORDS = { "stamina", "sprint", "recoil", "kick", "spread", "bloom", "shake", "sway", "firerate", "rpm", "ammo", "damage",
		"headshot", "team", "spawnshield", "round" }
	local hits, seen = 0, {}
	for _, t in ipairs(gc) do
		if type(t) == "table" then
			local keys, match, n = {}, false, 0
			for k, v in next, t do
				n = n + 1
				if n > 60 then break end
				if type(k) == "string" then
					if not match and hint(k, WORDS) then match = true end
					keys[#keys + 1] = k .. "=" .. fmt(v, 2)
				end
			end
			if match then
				table.sort(keys)
				local line = table.concat(keys, "  ")
				if not seen[line] then
					seen[line] = true
					hits = hits + 1
					if hits <= 90 then log(("   [heap %s] %s"):format(tag, line:sub(1, 500))) end
				end
			end
		end
	end
	log(("   [heap %s] %d distinct matching tables"):format(tag, hits))
	if debug and debug.getconstants and islclosure then
		local owners = {}
		for _, f in ipairs(gc) do
			if type(f) == "function" and islclosure(f) then
				local okc, consts = pcall(debug.getconstants, f)
				if okc then
					for _, c in ipairs(consts) do
						if type(c) == "string" and hint(c, { "stamina", "recoil", "spread", "kick", "spawnshield", "team", "ban", "kick" }) then
							local src = "?"
							pcall(function() src = debug.info(f, "s") end)
							local key = src .. " :: " .. c:sub(1, 60)
							if not owners[key] then owners[key] = true; log(("   [const %s] %s"):format(tag, key)) end
						end
					end
				end
			end
		end
	end
end
heapScan("start")

-- equip detection: Tool added to the character OR the Outside-style "Weapon" char attribute changing
local eqScans = 0
local function equipped(name, inst)
	if not active or eqScans >= 4 then return end
	eqScans = eqScans + 1
	if inst then toolDump(inst, "equipped") end
	if held then for _, g in ipairs(held:GetChildren()) do if g.Name:find(lp.Name, 1, true) or g:GetAttribute("Owner") == lp.Name then toolDump(g, "my HeldGun") end end end
	task.delay(0.6, function() if active then heapScan("equip " .. tostring(name)) end end)
end
local function hookMe(c)
	if not c then return end
	conns[#conns + 1] = c.ChildAdded:Connect(function(t) if t:IsA("Tool") then equipped(t.Name, t) end end)
	conns[#conns + 1] = c:GetAttributeChangedSignal("Weapon"):Connect(function()
		local w = c:GetAttribute("Weapon")
		if w and w ~= "" then equipped(w) end
	end)
end
hookMe(lp.Character)
conns[#conns + 1] = lp.CharacterAdded:Connect(hookMe)

-- 9. WORLD: maps, spawns, safe zones, tagged things -----------------------------------------------------------------------------
local WORLD = { "map", "arena", "lobby", "safe", "spawn", "zone", "shop", "store", "barrier", "border", "kill", "void" }
for _, c in ipairs(workspace:GetChildren()) do
	if not Players:GetPlayerFromCharacter(c) then
		local n = 0
		pcall(function() n = #c:GetChildren() end)
		log(("workspace.%s : %s (%d children)%s%s  %s"):format(c.Name, c.ClassName, n, hint(c.Name, WORLD) and "  <-" or "", tags(c), attrs(c)))
	end
end
local zones, spawns = 0, 0
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("SpawnLocation") then
		spawns = spawns + 1
		if spawns <= 10 then log(("spawn %s pos=%s team=%s neutral=%s ff=%s"):format(full(d), v3(d.Position), tostring(d.TeamColor), tostring(d.Neutral), tostring(d.Duration))) end
	elseif d:IsA("BasePart") and hint(d.Name, { "safe", "spawnzone", "nopvp", "greenzone", "lobby", "killbrick", "barrier" }) then
		zones = zones + 1
		if zones <= 20 then log(("zone part %s size=%s pos=%s  attrs: %s"):format(full(d), v3(d.Size), v3(d.Position), attrs(d))) end
	end
end
log(spawns .. " SpawnLocations, " .. zones .. " zone-named parts")
local allTags = {}
pcall(function() for _, t in ipairs(CS:GetAllTags()) do allTags[#allTags + 1] = t .. "(" .. #CS:GetTagged(t) .. ")" end end)
log("CollectionService tags: " .. table.concat(allTags, ", "))
-- map swaps
conns[#conns + 1] = workspace.ChildAdded:Connect(function(c)
	if active and not Players:GetPlayerFromCharacter(c) and (c:IsA("Model") or c:IsA("Folder")) then
		log(("   + workspace.%s : %s  %s"):format(c.Name, c.ClassName, attrs(c)))
	end
end)
conns[#conns + 1] = workspace.ChildRemoved:Connect(function(c)
	if active and (c:IsA("Model") or c:IsA("Folder")) and not Players:GetPlayerFromCharacter(c) then log("   - workspace." .. c.Name) end
end)

-- 10. FINISH --------------------------------------------------------------------------------------------------------------------------
local function stop()
	if not active then return end
	for _, p in ipairs(Players:GetPlayers()) do snapshot(p, "end") end
	outsideHighlights("end")
	active = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	local txt = table.concat(out, "\n")
	pcall(function() writefile("respect_report.txt", txt) end)
	local ok = pcall(function() setclipboard(txt) end)
	print("[respect probe] done, " .. #out .. " lines" .. (ok and " (copied)" or "") .. " -> workspace/respect_report.txt")
end
env.RespectProbe = { Stop = stop }
conns[#conns + 1] = UIS.InputBegan:Connect(function(i) if i.KeyCode == Enum.KeyCode.RightControl then stop() end end)
task.delay(300, stop)
print("[respect probe] running: spawns, shoot a mag, reload, swap weapons, melee, sprint, die / kill / round end if you can, then Right Ctrl")
