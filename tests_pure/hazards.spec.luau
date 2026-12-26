--!nocheck
-- The real server/Hazards.luau and server/Drones.luau in a pretend Roblox: what
-- starts a fire, what stops it, and what the drones outside do.

local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local CONSOLES = {
	POWER = Vector3.new(-16, 4.4, 9), WATER = Vector3.new(-25, 4.4, -10), FOOD = Vector3.new(16, 4.4, 9), AVIATION = Vector3.new(25, 4.4, -10),
	SILOS = Vector3.new(0, 4.4, -23.6), FUSES = Vector3.new(41, 5.6, 3), COOLANT = Vector3.new(-40.6, 5.6, -4), AIR = Vector3.new(-40.6, 5.6, -14),
	RELAY = Vector3.new(-27, 5.6, 32.6), DOORS = Vector3.new(27, 5.6, 32.6),
}

local function setup(count)
	local world = Pretend.new(".")
	-- The hall as it was, whatever the switch says. The bigger base has its own checks.
	local config = table.clone(world.load("src/shared/Config"))
	config.BiggerBase = false
	world.stubs["src/shared/Config"] = config
	local function no() end
	local shots = {}
	world.stubs["src/server/Sidearm"] = {
		track = function(model, _, onHit)
			shots[model] = onHit
		end,
		drop = function(model)
			shots[model] = nil
		end,
	}
	world.stubs["src/server/MoreHazards"] = { build = no, begin = function() return false end, clash = function() return false end }
	world.stubs["src/server/Credits"] = { add = no }
	world.stubs["src/server/Moves"] = { hit = no }
	world.stubs["src/server/Hands"] = { take = function() return true end, free = no, load = no }
	world.stubs["src/server/Props"] = { has = function() return false end, place = no, fit = no, wear = no }
	world.stubs["src/server/Upgrades"] = { has = function() return false end }
	world.stubs["src/server/WaterRoom"] = { works = no }
	local space = rawget(world.services.Workspace, "_").props
	space.Raycast = function(_, from, way)
		-- Only a floor, unless a test puts up a wall.
		if space.Wall and from.Z > 34 and (from + way).Z < 34 then
			return { Position = from, Instance = world.new("Part", "Wall") }
		end
		return if way.Y < 0 and from.Y + way.Y < 0 then { Position = Vector3.new(from.X, 0, from.Z), Instance = world.new("Part", "Floor") } else nil
	end
	local crew = {}
	for index = 1, count do
		crew[index] = world.addPlayer("P" .. index, index)
		local torso = world.new("Part", "UpperTorso")
		torso.CFrame = CFrame.new(0, 3, 0)
		torso.Parent = crew[index].Character
	end
	local round = world.new("Folder", "Round")
	local room = world.new("Model", "CommandRoom")
	local consoles = world.new("Folder", "Consoles")
	for name, at in CONSOLES do
		local marker = world.new("Part", name)
		marker.CFrame = CFrame.new(at.X, at.Y, at.Z)
		marker.Position = at
		marker.Parent = consoles
	end
	consoles.Parent = room
	local Hazards = world.load("src/server/Hazards")
	Hazards.build(room, round)
	local s = { world = world, round = round, crew = crew, Hazards = Hazards, shots = shots, hurt = {}, space = space, folder = room.Hazards }
	function s.start()
		Hazards.start({ crew = count, onDamage = function(amount, kind)
			s.hurt[kind] = (s.hurt[kind] or 0) + amount
		end })
	end
	function s.run(seconds, each)
		for _ = 1, math.ceil(seconds * 10) do
			world.run(0.1)
			for _, child in s.folder:GetChildren() do
				local align = child.Name == "Drone" and child.Body:FindFirstChildOfClass("AlignPosition")
				if align then
					child.Body.Position = align.Position
				end
			end
			if each then
				each()
			end
			Hazards.step()
		end
	end
	function s.list()
		return serde.decode("json", round:GetAttribute("Hazards"))
	end
	function s.find(kind)
		for _, item in s.list() do
			if item.kind == kind then
				return item
			end
		end
		return nil
	end
	function s.count(name)
		local n = 0
		for _, child in s.folder:GetChildren() do
			n += if child.Name == name then 1 else 0
		end
		return n
	end
	-- Something at a console has failed.
	function s.lose(cause, site)
		Hazards.burn(cause, CONSOLES[site], site)
	end
	-- The can on the wall, then hold the button.
	function s.spray(player, at)
		player.Character.HumanoidRootPart.Position = at + Vector3.new(1, 3, 0)
		player.Character.HumanoidRootPart.CFrame = CFrame.new(at.X + 1, at.Y + 3, at.Z)
		for _, thing in room:GetDescendants() do
			if thing.ClassName == "ProximityPrompt" and thing.ObjectText == "EXTINGUISHER" then
				thing.Triggered:Fire(player)
				break
			end
		end
		round.HazardAction.OnServerEvent:Fire(player, "Spray", true)
	end
	s.start()
	return s
end

return function(t)
	t.test("nothing burns in a quiet round, however long it is", function()
		local s = setup(2)
		s.run(120)
		t.eq(s.count("Flame"), 0)
		t.eq(#s.list(), 0)
	end)

	t.test("a surge smokes at its own console, then burns there", function()
		local s = setup(1)
		s.lose("Surge", "SILOS")
		s.run(1)
		t.eq(s.count("Failing"), 1)
		t.eq(s.count("Flame"), 0)
		local item = s.find("Fire")
		t.eq(item.what, "POWER SURGE")
		t.ok(item.endsAt > s.world.clock)
		s.run(12)
		t.eq(s.count("Flame") >= 1, true)
		local at = s.find("Fire")
		t.ok((Vector3.new(at.x, 0, at.z) - Vector3.new(0, 0, -20)).Magnitude < 8, `burns at {at.x}, {at.z}`)
		t.ok(s.hurt.Burn > 0)
	end)

	t.test("foam on the smoke ends it before it burns", function()
		local s = setup(1)
		s.lose("Surge", "FOOD")
		s.run(1)
		local item = s.find("Fire")
		s.spray(s.crew[1], Vector3.new(item.x, 0, item.z))
		s.run(2)
		t.eq(#s.list(), 0)
		s.run(20)
		t.eq(s.count("Flame"), 0)
		t.eq(s.hurt.Burn, nil)
	end)

	t.test("two failures are one fire to the crew, at both places", function()
		local s = setup(3)
		s.lose("Surge", "SILOS")
		s.run(1)
		s.lose("Surge", "COOLANT")
		s.run(1)
		t.eq(#s.list(), 1)
		t.eq(s.count("Failing"), 2)
		s.run(12)
		for _, place in { Vector3.new(0, 0, -20), Vector3.new(-37, 0, -4) } do
			local isBurning = false
			for _, child in s.folder:GetChildren() do
				isBurning = isBurning or (child.Name == "Flame" and (child.CFrame.Position - place).Magnitude < 7)
			end
			t.ok(isBurning, tostring(place))
		end
	end)

	t.test("the end of the round clears it all", function()
		local s = setup(2)
		s.lose("Surge", "POWER")
		s.Hazards.force("Bomber")
		s.Hazards.force("Spy")
		s.run(9)
		s.Hazards.stop()
		s.world.run(6)
		t.eq(#s.list(), 0)
		for _, name in { "Flame", "Failing", "Drone", "BombMark" } do
			t.eq(s.count(name), 0, name)
		end
		t.eq(next(s.shots), nil, "nothing left to shoot")
	end)

	t.test("the gun on the roof takes a bomber before a spy, and only what is still up", function()
		local s = setup(1)
		local Drones = s.world.load("src/server/Drones")
		t.eq(Drones.mark(), nil)
		s.Hazards.force("Spy")
		s.run(1)
		t.eq(Drones.mark():GetAttribute("Kind"), "Spy")
		s.Hazards.force("Bomber")
		s.run(6)
		local model = Drones.mark()
		t.eq(model:GetAttribute("Kind"), "Bomber")
		local body = Drones.fell(model)
		t.ok(body and body.Parent == model)
		t.eq(model:GetAttribute("Hits"), 2)
		t.eq(s.shots[model], nil, "nobody can shoot at it any more")
		t.eq(Drones.fell(model), nil, "once")
		s.run(1)
		t.ok(s.find("Bomber"), "one of them is not enough")
		Drones.fell(Drones.mark())
		t.ok(Drones.wasTurned(), "two are, alone")
		s.run(11)
		t.eq(s.find("Bomber"), nil, "it is over")
		t.eq(s.hurt.Bomb, nil, "and nothing was hit")
		model = Drones.mark()
		s.Hazards.stop()
		t.eq(Drones.mark(), nil)
		t.eq(Drones.fell(model), nil, "the round was over first")
	end)

	t.test("a convoy left alone drops all it has, from over the roof, and is gone", function()
		local s = setup(1)
		s.Hazards.force("Bomber")
		local Rules = s.world.load("src/shared/DroneRules")
		local item = s.find("Bomber")
		t.ok(item.what ~= nil and item.endsAt > s.world.clock + 15)
		t.eq(s.count("Drone"), 4)
		s.run(45, function()
			local drone = s.folder:FindFirstChild("Drone")
			t.ok(not drone or drone.Body.Position.Y > 31)
		end)
		t.eq(s.hurt.Bomb, Rules.ALL_DAMAGE)
		t.eq(s.find("Bomber"), nil)
		t.eq(s.count("Drone") + s.count("FallingBomb"), 0)
		t.eq(next(s.shots), nil)
		t.ok(not s.world.load("src/server/Drones").wasTurned())
	end)

	t.test("two of four shot down in time, and the rest turn back", function()
		local s = setup(1)
		s.Hazards.force("Bomber")
		s.run(8)
		for _ = 1, 2 do
			local model, hit = next(s.shots)
			for _ = 1, s.world.load("src/shared/DroneRules").BOMBER_SHOTS do
				hit(s.crew[1], { much = 1, isWeak = false, kind = "Sidearm", from = Vector3.new(0, 3, 50) })
			end
			t.eq(model:GetAttribute("Hits"), 2)
		end
		t.eq(next(s.shots), nil, "nothing left worth a shot")
		s.run(20)
		t.eq(s.hurt.Bomb, nil)
		t.eq(#s.list(), 0)
	end)

	t.test("its bomb counts double, and a hit that is not the last shows", function()
		local s = setup(1)
		s.Hazards.force("Bomber")
		s.run(8)
		local model, hit = next(s.shots)
		local seen = {}
		for _ = 1, 2 do
			hit(s.crew[1], { much = 0.75, isWeak = true, kind = "Sidearm", from = Vector3.new(0, 3, 50) })
			table.insert(seen, model:GetAttribute("Hits"))
		end
		t.ok(seen[1] < seen[2] and seen[2] < 1, "each one is a change")
		hit(s.crew[1], { much = s.world.load("src/shared/DroneRules").BOMBER_SHOTS, isWeak = true, kind = "Sidearm", from = Vector3.new(0, 3, 50) })
		t.eq(model:GetAttribute("Hits"), 2)
	end)

	t.test("a spy that sees somebody hurries EON, and a wall stops it", function()
		local s = setup(1)
		s.crew[1].Character.HumanoidRootPart.Position = Vector3.new(0, 3, 10)
		s.space.Wall = true
		s.Hazards.force("Spy")
		s.run(20)
		t.eq(s.round:GetAttribute("Spied"), false, "behind the wall")
		t.eq(s.Hazards.hurry(), 0)
		s.space.Wall = nil
		s.run(9)
		t.eq(s.round:GetAttribute("Spied"), true, "in the open")
		t.eq(s.crew[1]:GetAttribute("Spied"), true)
		local _, hit = next(s.shots)
		for _ = 1, s.world.load("src/shared/DroneRules").SPY_SHOTS do
			hit(s.crew[1], { much = 1, isWeak = false, kind = "Sidearm", from = Vector3.new(0, 3, 50) })
		end
		s.run(1)
		t.eq(s.round:GetAttribute("Spied"), false)
		t.eq(s.crew[1]:GetAttribute("Spied"), nil)
		t.eq(s.Hazards.hurry(), 0)
	end)

	t.test("no bomber while the garage is shut", function()
		local s = setup(1)
		s.Hazards.force("Siege")
		s.Hazards.force("Bomber")
		t.eq(s.find("Bomber"), nil)
	end)
end
