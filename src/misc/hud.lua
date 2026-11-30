-- On-screen extras fed by the game's own events (game/match):
--   Hit log    a small list (left side) of your hits, kills and the damage you take: name, damage, HEAD / ARMOR BROKEN / KILL
--   Hit marker a quick X around the crosshair when one of your shots lands (red + bigger on a kill), optional tick sound
--   Match card top centre: mode, phase, round, score (yours first), time left, alive count per side
-- Everything here only reads WeaponHit / Hurt / MatchUpdate; nothing is sent.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local lp = Players.LocalPlayer
local Hud = __import("core/hud")
local Sfx = __import("core/sfx")
local Match = __import("game/match")

local X = {
	HitLog = false, LogSize = 6, LogHurt = true,
	Markers = false, MarkerSound = true,
	MatchCard = false,
}

local gui, logFrame, card, cardTop, cardSub, marker, conns = nil, nil, nil, nil, nil, nil, {}
local lines = {}
local order = 0

local function guiParent()
	local ok, h = pcall(function() return gethui and gethui() end)
	if ok and h then return h end
	ok, h = pcall(function() return game:GetService("CoreGui") end)
	if ok and h then return h end
	return lp:WaitForChild("PlayerGui")
end
local function tween(o, t, p) TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), p):Play() end
local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1; l.Font = Hud.FONT; l.TextColor3 = Hud.TEXT; l.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in pairs(props) do l[k] = v end
	l.Parent = parent
	return l
end

-- HIT LOG -------------------------------------------------------------------------------------------------------------------------
local function rgb(c) return ("rgb(%d,%d,%d)"):format(c.R * 255, c.G * 255, c.B * 255) end
local RED, GOLD, BLUE, GREEN = Color3.fromRGB(255, 104, 120), Color3.fromRGB(240, 196, 100), Color3.fromRGB(122, 180, 255), Color3.fromRGB(120, 230, 160)

local function push(rich, accent)
	if not (X.HitLog and logFrame) then return end
	local row = Instance.new("Frame")
	order = order - 1
	row.Size = UDim2.new(1, 0, 0, 24); row.BorderSizePixel = 0; row.LayoutOrder = order
	Hud.Glass(row, 5)
	local rail = Instance.new("Frame"); rail.Size = UDim2.new(0, 2, 1, -10); rail.Position = UDim2.fromOffset(4, 5); rail.BorderSizePixel = 0; rail.BackgroundColor3 = accent; rail.Parent = row
	label(row, { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -18, 1, 0), RichText = true, Text = rich, TextSize = 13, Font = Hud.BOLD })
	row.Parent = logFrame
	table.insert(lines, 1, row)
	while #lines > X.LogSize do local old = table.remove(lines); pcall(function() old:Destroy() end) end
	task.delay(8, function()
		if row.Parent then
			for _, d in ipairs(row:GetDescendants()) do if d:IsA("TextLabel") then tween(d, .4, { TextTransparency = 1 }) end end
			tween(row, .4, { BackgroundTransparency = 1 }); tween(rail, .4, { BackgroundTransparency = 1 })
			task.wait(.45)
			for i, r in ipairs(lines) do if r == row then table.remove(lines, i); break end end
			pcall(function() row:Destroy() end)
		end
	end)
end

local function onHit(t)
	local tags = {}
	if t.Headshot then tags[#tags + 1] = ('<font color="%s">HEAD</font>'):format(rgb(GOLD)) end
	if t.ArmorBroken then tags[#tags + 1] = ('<font color="%s">ARMOR BROKEN</font>'):format(rgb(BLUE)) end
	if t.Killed then tags[#tags + 1] = ('<font color="%s">KILL</font>'):format(rgb(RED)) end
	push(('<font color="%s">HIT</font>  %s  <font color="%s">-%s</font>  %s'):format(rgb(GREEN), tostring(t.Name or "?"), rgb(RED),
		tostring(t.Damage or "?"), table.concat(tags, " ")), t.Killed and RED or GREEN)
	if X.Markers then X.Mark(t.Killed == true, t.Headshot == true) end
end

local function nameOf(userId)
	local p = typeof(userId) == "number" and Players:GetPlayerByUserId(userId)
	return p and p.DisplayName or tostring(userId or "?")
end
local function onHurt(t)
	if not X.LogHurt then return end
	local tags = {}
	if t.Head then tags[#tags + 1] = ('<font color="%s">HEAD</font>'):format(rgb(GOLD)) end
	if t.Broken then tags[#tags + 1] = ('<font color="%s">ARMOR BROKEN</font>'):format(rgb(BLUE)) end
	push(('<font color="%s">HURT</font>  by %s  <font color="%s">-%s</font>  %s'):format(rgb(RED), nameOf(t.By), rgb(RED), tostring(t.Damage or "?"),
		table.concat(tags, " ")), RED)
end

-- HIT MARKER ----------------------------------------------------------------------------------------------------------------------
local markLines = {}
function X.Mark(kill, head)
	if not marker then return end
	local cam = workspace.CurrentCamera
	local vs = cam and cam.ViewportSize or Vector2.new(800, 600)
	marker.Position = UDim2.fromOffset(vs.X / 2, vs.Y / 2)
	local c = kill and RED or (head and GOLD or Color3.new(1, 1, 1))
	local r = kill and 12 or 9
	for i, l in ipairs(markLines) do
		local ang = math.rad(45 + (i - 1) * 90)
		l.BackgroundColor3 = c; l.BackgroundTransparency = 0
		l.Position = UDim2.fromOffset(math.cos(ang) * r, math.sin(ang) * r)
		l.Rotation = math.deg(ang)
		tween(l, .35, { BackgroundTransparency = 1, Position = UDim2.fromOffset(math.cos(ang) * (r + 5), math.sin(ang) * (r + 5)) })
	end
	if X.MarkerSound then Sfx.Play(kill and "success" or "tab", kill and .8 or .6) end
end

-- MATCH CARD ----------------------------------------------------------------------------------------------------------------------
local function fmtTime(s)
	s = math.max(0, math.floor(s))
	return ("%d:%02d"):format(s // 60, s % 60)
end
local function refreshCard()
	if not card then return end
	local show = X.MatchCard and Match.State ~= nil
	card.Visible = show
	if not show then return end
	local st = Match.State
	local mine = st.Team
	local sc = type(st.Score) == "table" and st.Score or {}
	local other = mine == 1 and 2 or 1
	local aliveMine, aliveOther = 0, 0
	if type(st.Players) == "table" then
		for _, p in pairs(st.Players) do
			if type(p) == "table" and p.Alive ~= false then
				if p.Team == mine then aliveMine = aliveMine + 1 else aliveOther = aliveOther + 1 end
			end
		end
	end
	local left = ""
	if type(st.Ends) == "number" then
		local now = workspace:GetServerTimeNow()
		if st.Ends > now and st.Ends - now < 3600 then left = "  ·  " .. fmtTime(st.Ends - now) end
	end
	cardTop.Text = st.FreeForAll and ("%s  ·  %s"):format(tostring(st.Mode or "?"), tostring(st.Phase or "?"))
		or ("%s  –  %s"):format(tostring(sc[mine] or 0), tostring(sc[other] or 0))
	cardSub.Text = ("%s %s  ·  %s  ·  R%s/%s%s  ·  alive %d v %d"):format(tostring(st.Mode or "?"), tostring(st.Rules or ""), tostring(st.Phase or "?"),
		tostring(st.Round or "?"), tostring(st.Target or "?"), left, aliveMine, aliveOther):upper()
end

function X.Start()
	if gui then return end
	gui = Instance.new("ScreenGui")
	gui.Name = tostring(math.random(1e6, 9e6)); gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 6
	gui.Parent = guiParent()

	logFrame = Instance.new("Frame")
	logFrame.AnchorPoint = Vector2.new(0, .5); logFrame.Position = UDim2.new(0, 16, .55, 0); logFrame.Size = UDim2.fromOffset(300, 220)
	logFrame.BackgroundTransparency = 1; logFrame.Parent = gui
	local ll = Instance.new("UIListLayout"); ll.Padding = UDim.new(0, 3); ll.SortOrder = Enum.SortOrder.LayoutOrder; ll.Parent = logFrame

	marker = Instance.new("Frame"); marker.Size = UDim2.fromOffset(0, 0); marker.BackgroundTransparency = 1; marker.Parent = gui
	for i = 1, 4 do
		local l = Instance.new("Frame"); l.AnchorPoint = Vector2.new(.5, .5); l.Size = UDim2.fromOffset(7, 2); l.BorderSizePixel = 0
		l.BackgroundTransparency = 1; l.Parent = marker
		markLines[i] = l
	end

	card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(.5, 0); card.Position = UDim2.new(.5, 0, 0, 56); card.Size = UDim2.fromOffset(300, 46); card.Visible = false; card.Parent = gui
	Hud.Glass(card, 8)
	local top = Instance.new("Frame"); top.Size = UDim2.new(1, -16, 0, 2); top.Position = UDim2.fromOffset(8, 0); top.BorderSizePixel = 0; top.BackgroundColor3 = Hud.EDGE; top.Parent = card
	cardTop = label(card, { Position = UDim2.fromOffset(0, 5), Size = UDim2.new(1, 0, 0, 20), Font = Hud.BOLD, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Center, Text = "" })
	cardSub = label(card, { Position = UDim2.fromOffset(0, 25), Size = UDim2.new(1, 0, 0, 14), TextSize = 10, TextColor3 = Hud.SUB, TextXAlignment = Enum.TextXAlignment.Center, Text = "" })

	Match.On("hit", onHit)
	Match.On("hurt", onHurt)
	Match.On("update", function() pcall(refreshCard) end)
	task.spawn(function()
		while gui and gui.Parent do
			pcall(refreshCard)
			task.wait(0.5)
		end
	end)
end

function X.SetHitLog(v)
	X.HitLog = v
	if not v then for _, r in ipairs(lines) do pcall(function() r:Destroy() end) end; table.clear(lines) end
end

function X.Destroy()
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	table.clear(conns)
	if gui then pcall(function() gui:Destroy() end) end
	gui, logFrame, card, marker = nil, nil, nil, nil
end

return X
