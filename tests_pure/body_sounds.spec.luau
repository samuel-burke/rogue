--!nocheck
-- What a body is heard to do (src/client/BodySounds.luau, WorldSounds.luau), and what a
-- crew does when a day is won (MoveData.RELIEF). What it sounds like needs ears.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Puppet = require("./support/puppet")
local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum

local THEIRS = { "Climbing", "Died", "FreeFalling", "GettingUp", "Jumping", "Landing", "Running", "Splash", "Swimming" }

-- Everything one player does, with the names of what was heard.
local function setup()
	local s = Puppet(function(world, s)
		world.stubs["src/client/Mix"] = {
			bus = function()
				return world.new("AudioFader", "Bus")
			end,
			allow = function()
				return true
			end,
		}
		world.stubs["src/client/Foley"] = { at = function(name)
			table.insert(s.heard, name)
			return true
		end }
	end)
	local ground = s.world.new("Part", "Ground")
	rawget(s.world.services.Workspace, "_").props.Raycast = function(_, from, way)
		if way.Y >= 0 or from.Y < 0 or from.Y + way.Y > 0 then
			return nil
		end
		return { Instance = ground, Position = from + way * (from.Y / -way.Y), Distance = from.Y, Material = Enum.Material.Concrete }
	end
	local rocket = s.world.new("Model", "Rocket")
	for _, name in { "BoosterExhaust", "ShipExhaust", "ShipRoot" } do
		local part = s.world.new("Part", name)
		part.CFrame, part.Position = CFrame.new(0, 0, 900), Vector3.new(0, 0, 900)
		part.Parent = rocket
		local light = s.world.new("PointLight", "PointLight")
		light.Enabled = false
		light.Parent = part
	end
	rocket.Parent = s.world.services.Workspace
	s.world.new("Part", "Flashlight").Parent = s.camera
	s.world.load("src/client/WorldSounds").start(s.room)
	s.world.run(30) -- it loads one at a time
	for _, item in s.world.services.SoundService.RogueWorldSounds:GetChildren() do
		if item.ClassName == "AudioPlayer" then
			local play = item.Play
			item.Play = function(self)
				if not table.find({ "Wind" }, item.Name) then
					table.insert(s.heard, item.Name)
					s.loud = item.Volume
				end
				if play then
					play(self)
				end
			end
			item.Stop = item.Stop or function() end
		end
	end
	-- Up at `up`, and down again under gravity from `from`.
	function s.leap(from, up)
		s.root.CFrame, s.root.Position = CFrame.new(0, from, 0), Vector3.new(0, from, 0)
		while true do
			s.go(1 / 60, Vector3.new(0, up, 0))
			up -= 196.2 / 60
			if s.root.Position.Y <= 3 and up < 0 then
				break
			end
		end
		s.root.CFrame, s.root.Position = CFrame.new(0, 3, 0), Vector3.new(0, 3, 0)
		s.go(0.4)
	end
	function s.since()
		local list = table.concat(s.heard, " ")
		table.clear(s.heard)
		return list
	end
	s.go(0.5)
	s.since()
	return s
end

return function(t)
	t.test("Roblox's own sounds for a body are silent and stay so, on everyone", function()
		local s = setup()
		local other = s.world.addPlayer("Two", 2)
		s.world.services.Players.PlayerAdded:Fire(other)
		for _, player in { s.me, other } do
			for _, name in THEIRS do
				local sound = s.world.new("Sound", name)
				sound.Volume = 0.65
				sound.Parent = player.Character.HumanoidRootPart
				player.Character.DescendantAdded:Fire(sound)
				t.eq(sound.Volume, 0, name)
				sound.Volume = 0.4 -- its script turns the wind of a fall up as it goes
				t.eq(sound.Volume, 0, name)
			end
			local own = s.world.new("Sound", "Radio")
			own.Volume = 0.5
			own.Parent = player.Character.HumanoidRootPart
			player.Character.DescendantAdded:Fire(own)
			t.eq(own.Volume, 0.5, "and nothing else is")
		end
	end)

	t.test("a jump: a push off, and both feet, once each", function()
		local s = setup()
		s.leap(3, 34)
		t.eq(s.since(), "StepConcrete StepConcrete")
	end)

	t.test("a long way down is heard, louder the longer", function()
		local s = setup()
		s.leap(13, 0)
		t.eq(s.since(), "StepConcrete Fall")
		local soft = s.loud
		s.leap(33, 0)
		t.eq(s.since(), "StepConcrete Fall")
		t.ok(s.loud > soft * 1.5, `{soft} {s.loud}`)
	end)

	t.test("hand over hand up a ladder, not down the pole, and never on the spot", function()
		local s = setup()
		s.human.GetState = function()
			return Enum.HumanoidStateType.Climbing
		end
		s.go(0.3)
		s.since()
		s.go(2, Vector3.new(0, 8, 0))
		local rungs = #string.split(s.since(), " ")
		t.ok(rungs >= 7 and rungs <= 12, `{rungs}`)
		s.go(2)
		t.eq(s.since(), "")
		s.go(1, Vector3.new(0, -20, 0))
		t.eq(s.since(), "")
	end)

	t.test("into the water once, and then a stroke now and then", function()
		local s = setup()
		s.human.GetState = function()
			return Enum.HumanoidStateType.Swimming
		end
		s.go(0.1, Vector3.new(0, 0, -8))
		t.eq(s.since(), "Water")
		s.go(3, Vector3.new(0, 0, -8))
		t.eq(s.since(), "Water Water")
		s.go(3)
		t.eq(s.since(), "", "floating")
	end)

	t.test("a body that dies is heard to fall, and nothing else of it", function()
		local s = setup()
		s.die()
		s.go(3)
		t.eq(s.since(), "Fall Lift")
	end)

	t.test("only sounds the game already had", function()
		local known = {}
		-- The library's, as they were before this (docs: no new asset ids).
		for _, name in { "Foley", "SoundSwap", "Soundtrack", "GunSound" } do
			for id in string.gmatch(fs.readFile(`src/client/{name}.luau`), "%d%d%d%d%d%d%d+") do
				known[id] = true
			end
		end
		local water = string.match(fs.readFile("src/client/WorldSounds.luau"), "Water = { ids = { (%d+) }")
		t.ok(known[water], water)
		t.eq(string.find(fs.readFile("src/client/BodySounds.luau"), "%d%d%d%d%d%d"), nil)
	end)

	-- A DAY IS WON

	local function angleOf(s, joint)
		local _, angle = s.motors[joint].Transform:ToAxisAngle()
		return math.deg(math.abs(angle))
	end

	t.test("nobody dances: each lets go in their own way, and stands again", function()
		local fires = fs.readFile("src/client/Cinema.luau")
		t.eq(string.find(fires, "PlayEmote", 1, true), nil)
		local s = Puppet()
		local MoveData = s.world.load("src/shared/MoveData")
		for _, name in MoveData.RELIEF do
			local move = MoveData.moves[name]
			t.ok(move and not move.loop and move.seconds >= 4 and move.seconds <= 5.4, `{name}: for as long as the picture`)
			-- It begins and ends as one stands.
			for joint, track in MoveData.tracks(name) do
				t.ok((track.values[1] - track.values[#track.values]).Magnitude < 0.5, `{name} {joint}`)
			end
		end
		local two = s.world.addPlayer("Two", 2)
		local motors = s.give(two, Vector3.new(4, 3, 0))
		s.go(1)
		s.isScene, s.isShort = true, true
		s.me:SetAttribute("InScene", true)
		local before = s.motors.N.Transform
		s.world.stubs["src/client/Cinema"].onWin()
		s.go(2.4)
		t.ok(not s.isTheirs(), "our own bodies, not Roblox's, in the picture")
		t.ok(not s.motors.N.Transform:FuzzyEq(before, 0.05))
		t.ok(not motors.N.Transform:FuzzyEq(s.motors.N.Transform, 0.02), "not both the same")
		s.go(5)
		t.ok(angleOf(s, "W") < 8)
	end)

	t.test("whoever is in a seat, or dead, is left out of it", function()
		local s = Puppet()
		s.go(0.5)
		s.human.Sit = true
		s.world.stubs["src/client/Cinema"].onWin()
		s.go(1.5)
		t.ok(s.isTheirs())
	end)
end
