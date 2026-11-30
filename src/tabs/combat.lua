-- Combat tab: aimbot, silent aim, spin aimbot (rage), spinbot, triggerbot, gun mods, targets, shooting.
local UIS = game:GetService("UserInputService")
local Aim = __import("combat/aim")
local Silent = __import("combat/silent")
local Targets = __import("combat/targets")
local Mods = __import("combat/gunmods")

return function(ctx)
	local win, safe = ctx.win, ctx.safe
	local t = win:Tab("Combat", { Section = "Combat", Icon = 4 })

	local mAim = t:Module({ Name = "Aimbot", Desc = "Hold the key, the camera locks on", Default = false, Callback = function(on) Aim.Enabled = on end })
	mAim:Choice({ Name = "Aim key (hold)", Options = Aim.Keys, Default = Aim.Key, Callback = function(v) Aim.Key = v end })
	mAim:Choice({ Name = "Aim at", Options = Aim.Parts, Default = Aim.Part, Callback = function(v) Aim.Part = v end })
	mAim:Choice({ Name = "Aim method (Mouse works with the game camera)", Options = Aim.Methods, Default = Aim.Method, Callback = function(v) Aim.Method = v end })
	mAim:Slider({ Name = "FOV circle", Min = 30, Max = 500, Step = 5, Default = Aim.FOV, Suffix = " px", Callback = function(v) Aim.FOV = v end })
	mAim:Slider({ Name = "Speed (30 = instant)", Min = 2, Max = 30, Step = 1, Default = Aim.Speed, Callback = function(v) Aim.Speed = v end })
	mAim:Toggle({ Name = "Show FOV circle", Default = Aim.ShowFOV, Callback = function(v) Aim.ShowFOV = v end })
	mAim:Toggle({ Name = "Shoot automatically when locked", Default = Aim.AutoFire, Callback = function(v) Aim.AutoFire = v end })

	local mSilent = t:Module({ Name = "Silent aim", Desc = "Shots hit without moving the camera", Default = false, Callback = function(on)
		if on and not Silent.SetEnabled(true) then win:Notify("Silent aim: " .. Silent.Info, 4, "warn"); return end
		if not on then Silent.SetEnabled(false) end
	end })
	mSilent:Label({ Name = "Note", Value = "untested · rewrites WeaponFire's hit" })
	mSilent:Slider({ Name = "FOV", Min = 20, Max = 600, Step = 5, Default = Silent.FOV, Suffix = " px", Callback = function(v) Silent.FOV = v end })
	mSilent:Choice({ Name = "Hit part", Options = Silent.Parts, Default = Silent.Part, Callback = function(v) Silent.Part = v end })
	mSilent:Slider({ Name = "Head chance (Random part)", Min = 0, Max = 100, Step = 5, Default = Silent.HeadChance, Suffix = "%", Callback = function(v) Silent.HeadChance = v end })
	mSilent:Slider({ Name = "Hit chance", Min = 1, Max = 100, Step = 1, Default = Silent.HitChance, Suffix = "%", Callback = function(v) Silent.HitChance = v end })
	mSilent:Toggle({ Name = "Wall check", Default = Silent.WallCheck, Callback = function(v) Silent.WallCheck = v end })
	mSilent:Toggle({ Name = "Show FOV circle", Default = Silent.ShowFOV, Callback = function(v) Silent.ShowFOV = v end })
	local lSilent = mSilent:Label({ Name = "Status", Value = Silent.Info })

	local mRage = t:Module({ Name = "Spin aimbot", Desc = "Rage: spin, find, shoot", Default = false, Callback = function(on)
		local ok, why = Aim.SetRage(on)
		if on and not ok then win:Notify("Shot redirect unavailable (" .. tostring(why) .. "), falling back to camera snap", 5, "warn")
		elseif on then win:Notify("Spin aimbot on: spinning and shooting anyone visible in range", 3, "success") end
	end })
	mRage:Toggle({ Name = "Redirect shots to the target (needed in this game)", Default = Aim.RageRedirect, Callback = function(v)
		Aim.RageRedirect = v
		if v and Aim.Rage then Silent.EnsureHook() end
	end })
	mRage:Toggle({ Name = "Shoot through walls (redirect claims the hit)", Default = Aim.RageWalls, Callback = function(v) Aim.RageWalls = v end })
	mRage:Toggle({ Name = "Also snap the camera", Default = Aim.RageCamera, Callback = function(v) Aim.RageCamera = v end })
	mRage:Slider({ Name = "Range", Min = 50, Max = 1500, Step = 25, Default = Aim.RageRange, Suffix = " st", Callback = function(v) Aim.RageRange = v end })
	mRage:Toggle({ Name = "Turn the body to the target for the shot", Default = Aim.FaceOnShot, Callback = function(v) Aim.FaceOnShot = v end })

	local mSpin = t:Module({ Name = "Spinbot", Desc = "Others see you spin", Default = false, Callback = function(on) Aim.SetSpin(on) end })
	mSpin:Slider({ Name = "Spin speed", Min = 90, Max = 3600, Step = 30, Default = Aim.SpinSpeed, Suffix = " °/s", Callback = function(v) Aim.SpinSpeed = v end })
	local spinKey = mSpin:Keybind({ Name = "Toggle key", Default = Enum.KeyCode.V })

	t:Module({ Name = "Triggerbot", Desc = "Shoots while the crosshair is on an enemy", Default = false, Callback = function(on) Aim.Trigger = on end })

	t:Section("Gun mods")
	t:Toggle({ Name = "No recoil", Default = false, Callback = function(v) Mods.Set("NoRecoil", v) end })
	t:Toggle({ Name = "No spread", Default = false, Callback = function(v) Mods.Set("NoSpread", v) end })
	t:Toggle({ Name = "No camera shake", Default = false, Callback = function(v) Mods.Set("NoShake", v) end })
	t:Toggle({ Name = "Infinite stamina", Default = false, Callback = function(v) Mods.Set("InfStamina", v) end })
	t:Button({ Name = "Rescan gun values", Callback = function() Mods.Rescan() end })
	local lMods = t:Label({ Name = "Found", Value = Mods.Info })

	t:Section("Targets")
	t:Toggle({ Name = "Only players in my match", Default = Targets.OnlyMatch, Callback = function(v) Targets.OnlyMatch = v end })
	t:Toggle({ Name = "Skip bots", Default = Targets.SkipBots, Callback = function(v) Targets.SkipBots = v end })
	t:Toggle({ Name = "Skip Roblox friends", Default = Targets.SkipFriends, Callback = function(v) Targets.SkipFriends = v end })
	t:Toggle({ Name = "Skip spawn-protected (guessed signal)", Default = Targets.SkipShielded, Callback = function(v) Targets.SkipShielded = v end })
	t:Toggle({ Name = "Skip downed (guessed signal)", Default = Targets.SkipDowned, Callback = function(v) Targets.SkipDowned = v end })
	t:Slider({ Name = "Extra spawn grace (0 = off)", Min = 0, Max = 10, Step = 0.5, Default = Targets.SpawnGrace, Suffix = " s", Callback = function(v) Targets.SpawnGrace = v end })

	t:Section("Shooting")
	t:Choice({ Name = "Click method (Roblox only never clicks outside the game)", Options = Aim.ClickMethods, Default = Aim.ClickMethod, Callback = function(v) Aim.ClickMethod = v end })
	t:Slider({ Name = "Fire rate (clicks per second)", Min = 1, Max = 30, Step = 1, Default = Aim.FireRate, Callback = function(v) Aim.FireRate = v end })
	t:Toggle({ Name = "Wall check (only visible enemies)", Default = Aim.WallCheck, Callback = function(v) Aim.WallCheck = v end })
	t:Toggle({ Name = "Stick to one target", Default = Aim.Sticky, Callback = function(v) Aim.Sticky = v end })
	t:Slider({ Name = "Max distance", Min = 100, Max = 3000, Step = 50, Default = Aim.MaxDist, Suffix = " st", Callback = function(v) Aim.MaxDist = v end })
	local lInfo = t:Label({ Name = "Status", Value = Aim.Info })

	Aim.MenuOpen = function() return win.visible end -- never click while the menu is open
	safe("aim", Aim.Start)
	safe("silent aim", Silent.Start)
	table.insert(win.conns, UIS.InputBegan:Connect(function(i)
		if i.UserInputType ~= Enum.UserInputType.Keyboard or UIS:GetFocusedTextBox() or spinKey:IsListening() then return end
		if spinKey:Get() == i.KeyCode then mSpin:Set(not mSpin:Get()) end
	end))
	task.spawn(function()
		while ctx.alive() do
			task.wait(0.5)
			pcall(function() lInfo:Set(Aim.Info) end)
			pcall(function() lMods:Set(Mods.Info) end)
			pcall(function() lSilent:Set(Silent.Info) end)
		end
	end)
end
