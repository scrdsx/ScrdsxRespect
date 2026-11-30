-- Misc tab: hit log, hit markers, match card, staff alert.
local Players = game:GetService("Players")
local X = __import("misc/hud")
local Match = __import("game/match")

return function(ctx)
	local win, safe = ctx.win, ctx.safe
	local t = win:Tab("Misc", { Section = "Combat", Icon = 15 })

	local mLog = t:Module({ Name = "Hit log", Desc = "Your hits, kills and damage taken", Default = false, Callback = function(on) X.SetHitLog(on) end })
	mLog:Toggle({ Name = "Also log damage you take", Default = X.LogHurt, Callback = function(v) X.LogHurt = v end })
	mLog:Slider({ Name = "Lines", Min = 3, Max = 12, Step = 1, Default = X.LogSize, Callback = function(v) X.LogSize = v end })

	local mMark = t:Module({ Name = "Hit markers", Desc = "X on the crosshair when a shot lands", Default = false, Callback = function(on) X.Markers = on end })
	mMark:Toggle({ Name = "Tick sound", Default = X.MarkerSound, Callback = function(v) X.MarkerSound = v end })
	mMark:Button({ Name = "Preview", Callback = function() X.Mark(false, false); task.delay(.5, function() X.Mark(true, true) end) end })

	t:Module({ Name = "Match card", Desc = "Score, round, time, alive count", Default = false, Callback = function(on) X.MatchCard = on end })

	local staffAlert = true
	local mStaff = t:Module({ Name = "Staff alert", Desc = "Warns when an admin is in the server", Default = true, Callback = function(on)
		staffAlert = on
		if on then
			local list = Match.Staff()
			if #list > 0 then
				local n = {}
				for _, p in ipairs(list) do n[#n + 1] = p.DisplayName end
				win:Notify("Staff in this server: " .. table.concat(n, ", "), 8, "warn")
			end
		end
	end })
	mStaff:Label({ Name = "Reads", Value = "player attributes Admin / AdminLevel" })

	t:Section("Match")
	local lMatch = t:Label({ Name = "Current match", Value = Match.Info })
	local lStaff = t:Label({ Name = "Staff in server", Value = "0" })

	safe("hud", X.Start)
	Match.On("staff", function(plr)
		if staffAlert then win:Notify(("Staff joined / detected: %s (@%s)"):format(plr.DisplayName, plr.Name), 10, "warn") end
	end)
	task.delay(3, function() -- staff already here when the script started
		local list = Match.Staff()
		if staffAlert and #list > 0 then
			local n = {}
			for _, p in ipairs(list) do n[#n + 1] = p.DisplayName end
			win:Notify("Staff in this server: " .. table.concat(n, ", "), 8, "warn")
		end
	end)
	task.spawn(function()
		while ctx.alive() do
			pcall(function() lMatch:Set(Match.Info) end)
			pcall(function() lStaff:Set(tostring(#Match.Staff())) end)
			task.wait(1)
		end
	end)
end
