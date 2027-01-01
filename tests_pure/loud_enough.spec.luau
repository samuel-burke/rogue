--!nocheck
-- Samuel, Jan 1, after playing with the real sounds: only the legendary rifle "sounds good",
-- the other guns are "a tiny little click", the hits on robots are gone, and a loud hum is
-- "dominating every other sound anywhere on the map". Nobody can listen here, so this goes by
-- what was measured: the guns from their own files, the rest in Studio (shared/SoundLevels.luau).

local fs = require("@lune/fs")
local Pretend = require("./support/roblox")
local CFrame = require("@lune/roblox").CFrame

local HITS = { "Hit", "Weak", "Down" }
local function db(x)
	return 20 * math.log10(math.max(x, 1e-6))
end

return function(t)
	local function load()
		local world = Pretend.new(".")
		world.services.Players.LocalPlayer = world.addPlayer("A", 1)
		return world
	end
	-- Every gun there is: the three plain ones, and each model of its own.
	local function guns(world)
		local Skins, list = world.load("src/shared/Skins"), {}
		for _, name in Skins.GUNS do
			table.insert(list, name)
		end
		for _, skin in Skins.LIST do
			if skin.model then
				table.insert(list, skin.model)
			end
		end
		return list
	end
	-- How loud a shot of it is, and what rings on after it.
	local function loud(Shots, name)
		local own, level = Shots.LOUD[name], Shots.LEVEL[name]
		return own.shot + db(level), own.ring + db(level * Shots.TAIL[name])
	end

	t.test("every gun has its sound, and none is far quieter or thinner than the one he likes", function()
		local world = load()
		local Shots, Cuts = world.load("src/client/LegendaryShots"), world.load("src/shared/LegendaryCuts")
		local list = guns(world)
		t.ok(#list >= 6, `only {#list} guns`)
		local shot, ring = loud(Shots, "Halberd")
		local seen = {}
		for _, name in list do
			local id = Shots.FILES[name]
			t.ok(id and id ~= 0, `{name} has no recording`)
			t.ok(not seen[id], `{name} has the recording of {seen[id]}`)
			seen[id] = name
			t.ok(Cuts[name] and Cuts[name].Shot1 and Cuts[name].Outside, `{name}: no shot in its file`)
			t.ok(Shots.LOUD[name] and Shots.LEVEL[name] and Shots.TAIL[name], `{name} was never measured`)
			local own, after = loud(Shots, name)
			t.ok(math.abs(own - shot) <= 3, string.format("%s: %.1f, and the Halberd %.1f", name, own, shot))
			t.ok(after >= ring - 3, string.format("%s is a click: %.1f after the shot, and the Halberd %.1f", name, after, ring))
			t.ok(Shots.LEVEL[name] * Shots.TAIL[name] <= 3, `{name}: more than a player takes`)
		end
	end)

	t.test("every paint sounds like its gun, with what it has of its own on top", function()
		local world = load()
		local heard = {}
		world.stubs["src/client/LegendaryShots"] = {
			add = function() end, start = function() end,
			of = function(name) return name end,
			play = function(look, name)
				table.insert(heard, look)
				return true
			end,
		}
		world.stubs["src/client/GunSound"] = { SOUNDS = {}, play = function() end }
		local player = world.services.Players.LocalPlayer
		world.load("src/client/Rewards")
		local Skins = world.load("src/shared/Skins")
		local count = 0
		for _, skin in Skins.LIST do
			if table.find(Skins.GUNS, skin.slot) then
				table.clear(heard)
				player:SetAttribute(Skins.attribute(skin.slot), skin.id)
				world.stubs["src/client/GunSound"].play(skin.slot)
				t.eq(heard[1], skin.model or skin.slot, skin.id)
				player:SetAttribute(Skins.attribute(skin.slot), nil)
				count += 1
			end
		end
		t.ok(count > 50, `only {count} paints`)
	end)

	t.test("a sound that Roblox turned away is asked for again until it is there", function()
		local world = load()
		local Loads = world.load("src/client/Loads")
		local p = world.new("AudioPlayer", "P")
		p.Parent = world.services.SoundService
		p.IsReady = false
		local asks = 0
		p:GetPropertyChangedSignal("Asset"):Connect(function()
			if p.Asset ~= "" then
				asks += 1
				if asks == 3 then
					p.IsReady = true
				end
			end
		end)
		world.spawn(function()
			Loads.set(p, "rbxassetid://7")
		end)
		world.run(60)
		t.eq(asks, 3)
		t.ok(p.IsReady)
	end)

	t.test("the copies of a file wait for the first, so the start is no flood", function()
		local world = load()
		local Loads = world.load("src/client/Loads")
		local list, asked = {}, {}
		for file = 1, 6 do
			for copy = 1, 11 do
				local p = world.new("AudioPlayer", `{file} {copy}`)
				p.Parent = world.services.SoundService
				p.IsReady = false
				p:GetPropertyChangedSignal("Asset"):Connect(function()
					table.insert(asked, { at = world.clock, p = p, copy = copy })
				end)
				table.insert(list, p)
				world.spawn(function()
					Loads.set(p, `rbxassetid://{file}`)
				end)
			end
		end
		world.run(2, 0.05)
		t.eq(#asked, 6, "one for each file")
		for _, ask in asked do
			ask.p.IsReady = true
		end
		world.run(1, 0.05)
		t.eq(#asked, 66, "and then the copies, which are here already")
	end)

	t.test("one that has not come does not silence the gun, or the hit", function()
		local world = load()
		world.stubs["src/client/Mix"] = { bus = function(name) return world.new("AudioFader", name) end, allow = function() return true end, listen = function() end, hold = function() end }
		local camera = world.new("Camera", "Camera")
		camera.CFrame = CFrame.new(0, 5, 0)
		rawget(world.services.Workspace, "_").props.CurrentCamera = camera
		rawset(world.services.Workspace, "Raycast", function() return nil end)
		local GunSound, Shots = world.load("src/client/GunSound"), world.load("src/client/LegendaryShots")
		GunSound.start()
		Shots.start(world.services.Players.LocalPlayer)
		world.run(20)
		local S = world.services.SoundService
		local function playing(folder, asset)
			local count = 0
			for _, p in folder:GetChildren() do
				if p.ClassName == "AudioPlayer" and p.IsPlaying and p.Volume > 0 and p.Asset == asset then
					count += 1
				end
			end
			return count
		end
		for _, name in world.load("src/shared/Skins").GUNS do
			local asset = `rbxassetid://{Shots.FILES[name]}`
			local isFirst = true
			for _, p in S.LegendarySounds:GetChildren() do
				if p.ClassName == "AudioPlayer" and p.Asset == asset and isFirst then
					p.IsReady, isFirst = false, false
				end
			end
			for _ = 1, 6 do
				t.ok(Shots.play(name, name), `{name} stuck`)
				t.ok(playing(S.LegendarySounds, asset) > 0, name)
				world.run(0.1)
			end
		end
		for _, name in HITS do
			local asset = `rbxassetid://{GunSound.SOUNDS[name].ids[1]}`
			for _, p in S.SidearmSounds:GetChildren() do
				if p.Asset == asset then
					p.IsReady = false
					break
				end
			end
			for _ = 1, 4 do
				GunSound.play(name)
				world.run(0.02)
				t.ok(#GunSound.SOUNDS[name].ids * (GunSound.SOUNDS[name].copies or 1) < 2 or playing(S.SidearmSounds, asset) > 0, `{name} is silent`)
				world.run(1.5)
			end
		end
	end)

	t.test("the answer to a hit is heard over everything that plays all the time", function()
		local world = load()
		local sounds, Levels = world.load("src/client/GunSound").SOUNDS, world.load("src/shared/SoundLevels")
		for _, name in HITS do
			local entry = sounds[name]
			t.ok(entry, name)
			for _, id in entry.ids do
				local peak = Levels.LEVELS[id].peak * Levels.volume(entry.volume, entry.ids, id)
				t.ok(peak >= 0.28, string.format("%s at %.2f", name, peak))
			end
		end
	end)

	t.test("nothing hums over the whole map", function()
		local world = load()
		local isOn = false
		world.stubs["src/client/Soundtrack"] = { isOn = function() return isOn end, near = function() return 0 end, Changed = world.new("BindableEvent").Event }
		world.stubs["src/client/EonVoice"] = { stop = function() end, say = function() end }
		local buses = {}
		world.stubs["src/client/Mix"] = {
			listen = function() end, hold = function() end, isBusy = function() return true end,
			bus = function(name)
				buses[name] = buses[name] or world.new("AudioFader", name)
				return buses[name]
			end,
			allow = function() return true end,
		}
		world.stubs["src/client/Loads"] = { set = function(p, asset) p.Asset = asset end, again = function(p, asset) p.Asset = asset end }
		local round, room = world.new("Folder", "Round"), world.new("Folder", "Room")
		round:SetAttribute("State", "Quiet")
		round:SetAttribute("EndsAt", 0)
		round:SetAttribute("Mood", 1)
		round:SetAttribute("TakeoverStage", 4)
		local consoles = world.new("Folder", "Consoles")
		consoles.Parent = room
		for _, name in { "POWER", "WATER", "SILOS", "FOOD", "AVIATION" } do
			world.new("Part", name).Parent = consoles
		end
		world.load("src/client/Pack").start(room, round)
		world.load("src/client/Dread").start(round)
		world.load("src/client/Sounds").start(room, round)
		world.run(30)
		local real, Shots = world.load("src/shared/SoundLevels").STEADY, world.load("src/client/LegendaryShots")
		local MIX = { Room = -7, World = -3, Effect = -4, Small = -9 } -- Mix.LEVEL
		local gun = math.huge
		for _, name in guns(world) do
			gun = math.min(gun, (loud(Shots, name)) + MIX.Effect)
		end
		local music = { Pulse = true, Strings = true, Watch = true, Mission = true, Finale = true, Ascent = true }
		local counted = 0
		for _, state in { "Quiet", "Assault", "Launch", "Switch", "Satellite" } do
			for phase = 1, 4 do
				round:SetAttribute("Phase", phase)
				round:SetAttribute("State", state)
				world.run(12)
				local power, names = 0, {}
				for _, folder in world.services.SoundService:GetChildren() do
					for _, p in folder:GetChildren() do
						if p.ClassName == "AudioPlayer" and p.Looping and p.IsPlaying and p.Volume > 0.001 and not music[p.Name] then
							-- Flat: straight to a bus, with no place in the world.
							for name, bus in buses do
								for _, wire in { bus, p } do
									for _, w in wire:GetChildren() do
										if w.ClassName == "Wire" and w.SourceInstance == p and w.TargetInstance == bus then
											local id = tonumber(string.match(p.Asset, "%d+"))
											t.ok(real[id], `{id} plays everywhere, all the time, and was never measured`)
											power += (real[id] * p.Volume * 10 ^ ((MIX[name] or 0) / 20)) ^ 2
											counted += 1
											table.insert(names, `{p.Name} {id} at {math.round(p.Volume * 100) / 100}`)
										end
									end
								end
							end
						end
					end
				end
				local hum = db(math.sqrt(power))
				t.ok(hum <= gun - 15, string.format("%s %d: %.1f, and the quietest gun %.1f: %s", state, phase, hum, gun, table.concat(names, ", ")))
			end
		end
		t.ok(counted > 0, "nothing was looked at")
	end)

	t.test("a small drone is a small drone", function()
		local wave = fs.readFile("audio/real/drone/drone_small.wav")
		t.ok(#wave > 48000 * 2 * 10, "ten seconds of it at least")
		t.ok(string.find(fs.readFile("docs/REAL_SOUNDS_CREDITS.md"), "drone_small.wav", 1, true), "where it is from")
		local world = load()
		local loop = world.load("src/client/SoundSwap").loopFor("CarWhine")
		t.ok(loop, "no drone")
		-- 1.6 kHz in the file. Played slower than this it is no whine.
		t.ok(loop.speed * 1.1 * 1.6 >= 2, `too low at {loop.speed}`)
	end)
end
