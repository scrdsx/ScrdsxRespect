# Scrdsx Respect

Script for Respect PVP [BETA] (Roblox, place 103921126484906), with the new v7 "Slate" GUI.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/scrdsx/ScrdsxRespect/main/loader.lua?t=" .. os.time()))()
```

- **Combat:** aimbot (hold key, FOV circle, camera or mouse), silent aim (rewrites the WeaponFire hit, untested), spin aimbot (rage), spinbot, triggerbot, no recoil / no spread / no shake / infinite stamina (WeaponData + ClientState)
- **Targets:** team from the character `Team` attribute, only players in your match (MatchUpdate), skip bots / friends, spawn protection and downed (guessed signals)
- **Visuals:** ESP v7 (corner or full boxes, name plates, health + armor bars, weapon + ammo, RELOAD / ADS / SPRINT / CROUCH / ARMOR+ / HEAL / BOT flags, skeleton, tracers, off-screen arrows), chams, Tung Tung Sahur skin
- **Misc:** hit log, hit markers, match card (score / round / time / alive), staff alert (player `Admin` / `AdminLevel` attributes)
- **Settings / Configs:** theme presets, sounds, saved configs

`tools/probes/respect_probe.lua` is the dump the signals came from. `python build.py` writes the module list into loader.lua and bundles `dist/ScrdsxRespect.lua`.
