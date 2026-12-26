--!nocheck
-- A strike from start to end (src/server/Sortie.luau and Nest.luau) on a hunting
-- day: drive out, shoot, pull, choose, carry, drive home. And the normal run for a
-- rocket part, which must be what it always was.
--
-- Drones fly straight to where they are told and a load goes where its carrier
-- goes. What driving, shooting and dodging feel like is for Studio.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Strike = require("./support/strike")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local setup, HOME, IS_WIDE, BULLET = Strike.setup, Strike.HOME, Strike.IS_WIDE, Strike.BULLET

-- Out there with nobody left to shoot.
local function landed(crew, allowed)
	local s = setup(crew)
	s.allowed = allowed or 2
	s.hunt()
	s.world.run(0.5)
	s.go()
	s.leaveCar(s.players[1])
	s.world.run(0.2)
	s.shootAll()
	return s
end

-- One player's screen, on the data of a run.
local function screen()
	local world = Pretend.new(".")
	local services = world.services
	world.stubs["src/client/Cinema"] = { shake = function() end, flash = function() end }
	world.stubs["src/client/Pack"] = { loop = function() end }
	local heard = {}
	world.stubs["src/client/Sounds"] = { play = function(name) table.insert(heard, name) end }
	world.stubs["src/client/DutyHud"] = { place = function(way, _, view) return view / 2 + way end }
	local player = world.addPlayer("P1", 1)
	services.Players.LocalPlayer = player
	player.Character.HumanoidRootPart.CFrame = CFrame.new(0, 3, 10)
	local workspace = services.Workspace
	workspace.CurrentCamera = {
		ViewportSize = roblox.Vector2.new(800, 380),
		WorldToViewportPoint = function() return Vector3.new(400, 100, 20) end,
	}
	local rocket = world.new("Model", "Rocket")
	world.new("Part", "CabinLamp").Parent = rocket
	world.new("Folder", "TowerRun").Parent = rocket
	rocket.Parent = workspace
	local folder = world.new("Folder", "Sorties")
	local swarm = world.new("Folder", "Swarm")
	swarm.Parent = folder
	folder.Parent = workspace
	local car = world.new("Model", "Car")
	local chassis = world.new("Part", "Chassis")
	chassis.CFrame = HOME
	chassis.Parent = car
	car.Parent = workspace
	car:SetAttribute("DriverId", 0)
	car:SetAttribute("PassengerId", 0)
	local round = world.new("Folder", "Round")
	world.new("RemoteEvent", "SortieAction").Parent = round
	round:SetAttribute("Sortie", "")
	round:SetAttribute("SortieEnd", "")
	world.load("src/client/SortieHud").start(round)
	local gui = player.PlayerGui
	local s = { world = world, player = player, car = car, round = round, heard = heard, swarm = swarm }
	s.data = {
		id = 1, part = "FUEL", title = "STRIKE", stage = "Fetch", condition = 100,
		at = { x = -168, y = 0, z = 20 }, ramp = { x = -80, y = 4, z = 73 }, carrier = 0, place = "Stand", drones = 0,
		hasLeft = false, guards = 0, allowed = 0, pulled = 0,
	}
	function s.show(changes, at)
		for key, value in changes do
			s.data[key] = value
		end
		if at then
			player.Character.HumanoidRootPart.Position = at
		end
		round:SetAttribute("Sortie", serde.encode("json", s.data))
		world.run(0.1)
		local marker = gui.SortieMarker.Frame
		local lines = {}
		for _, item in marker:GetChildren() do
			if item:IsA("TextLabel") and item.Visible then
				table.insert(lines, item.Text)
			end
		end
		return if marker.Visible then table.concat(lines, " | ") else nil, gui.SortieHud.Enabled
	end
	return s
end

return function(t)
	t.test("the screen: quiet in the hall, the way to the car by the door, no strip, no klaxon", function()
		local s = screen()
		local text, hasStrip = s.show({}, Vector3.new(0, 3, -10))
		t.eq(text, nil)
		t.eq(hasStrip, false)
		text, hasStrip = s.show({}, Vector3.new(0, 3, 20))
		t.eq(text, "30")
		t.eq(hasStrip, false)
		t.eq(#s.heard, 0)
		t.eq(s.show({}, Vector3.new(60, 3, 0)), nil, "nor in the water room")
		t.eq(s.show({}, Vector3.new(60, 3, 60)), "61")
	end)

	t.test("the screen: only how far it is out there, and the strip once the core moves", function()
		local s = screen()
		s.car:SetAttribute("DriverId", 1)
		t.eq(s.show({}, Vector3.new(0, 3, 50)), "83")
		s.car:SetAttribute("DriverId", 0)
		s.data.ramp = nil
		local out = Vector3.new(-168, 3, 60)
		t.eq(s.show({ hasLeft = true, allowed = 2, guards = 2 }, out), "40")
		t.eq(s.show({ guards = 0 }, Vector3.new(-168, 3, 70)), "50")
		t.eq(s.show({}, out), nil, "once they are there it is theirs to find")
		t.eq(s.show({ pulled = 1 }), "40")
		local text, hasStrip = s.show({ stage = "Carry", place = "Hand", carrier = 1 })
		t.ok(tonumber(text), text)
		t.eq(hasStrip, true)
		local strip = s.player.PlayerGui.SortieHud.Frame
		local words = {}
		for _, item in strip:GetChildren() do
			if item:IsA("TextLabel") and item.Visible then
				table.insert(words, item.Text)
			end
		end
		t.eq(table.concat(words, " "), "CORE", "no clock on it")
		-- Somebody who stayed at home sees no marker.
		t.eq(s.show({ carrier = 2 }, Vector3.new(0, 3, 40)), nil)
	end)

	t.test("the screen: a line on you is heard", function()
		local s = screen()
		s.show({}, Vector3.new(0, 3, 0))
		local drone = s.world.new("Model", "Drone")
		local body = s.world.new("Part", "Body")
		body.CFrame = CFrame.new(0, 12, 0)
		body.Parent = drone
		s.swarm.ChildAdded:Fire(drone)
		for _, id in { 2, 1 } do
			drone:SetAttribute("Target", id)
			for _, aim in { "Follow", "Lock" } do
				drone:SetAttribute("Aim", aim)
			end
			t.eq(#s.heard, if id == 1 then 2 else 0)
			drone:SetAttribute("Aim", nil)
		end
	end)

	t.test("the machine is there from the start, and nobody has left", function()
		local s = setup()
		s.hunt()
		local data = s.data()
		t.eq(data.part, "FUEL")
		t.eq(data.stage, "Fetch")
		t.eq(data.hasLeft, false)
		t.eq(data.guards, 0)
		t.eq(data.pulled, 0)
		t.eq(data.endsAt, nil, "no clock")
		t.ok(s.nest() and s.nest():HasTag("Nest"))
		t.eq(s.case(), nil, "the core is inside")
		t.eq(s.logged(), "")
		t.ok(data.ramp, "the jump is where to go")
		s.world.run(30)
		t.eq(s.logged(), "")
	end)

	t.test("driving out is the strike, once", function()
		local s = setup()
		s.guards = 3
		s.hunt()
		s.world.run(0.5)
		s.sit(s.players[1])
		s.drive(Vector3.new(-50, 3, 73))
		t.eq(s.logged(), "")
		s.drive(Vector3.new(-75, 3, 73))
		t.eq(s.logged(), "leave")
		s.world.run(1.5)
		local data = s.data()
		t.eq(data.hasLeft, true)
		t.eq(data.guards, 3)
		t.eq(data.allowed, 2)
		t.eq(s.logged(), "leave")
		t.eq(next(s.targets), nil, "nothing to shoot at over the trench")
	end)

	t.test("not a strike: nothing happens out there", function()
		local s = setup()
		s.isStrike = false
		s.hunt()
		s.world.run(0.5)
		s.go()
		s.world.run(5)
		local data = s.data()
		t.eq(data.hasLeft, false)
		t.eq(data.guards, 0)
		t.ok(not s.pull("STRIKE"))
	end)

	t.test("somebody already driving about has not left for it", function()
		local s = setup()
		s.sit(s.players[1])
		s.drive(Vector3.new(80, 3, 73))
		s.hunt()
		s.world.run(3)
		t.eq(s.logged(), "")
		s.drive(Vector3.new(0, 3, 50))
		s.drive(Vector3.new(80, 3, 73))
		t.eq(s.logged(), "leave")
	end)

	t.test("guards aim at people, and at a car while there is somebody in it", function()
		local s = setup()
		s.hunt()
		s.world.run(0.5)
		s.go()
		s.world.run(12)
		t.eq(s.health(s.players[1]), 100, "the car takes it for them")
		t.ok((s.car.model:GetAttribute("Hull") or 100) < 100, "they shoot at it")
		s.leaveCar(s.players[1])
		s.at(s.players[1], s.frame * CFrame.new(0, 3, -28))
		s.walls = {}
		s.world.run(1)
		t.eq(s.health(s.players[1]), 100)
		s.world.run(3)
		t.ok(s.health(s.players[1]) <= 74, "somebody who stands still")
	end)

	t.test("alone there is never a second line, and the lines have room between them", function()
		local s = setup()
		s.guards = 4
		s.hunt()
		s.world.run(0.5)
		s.go()
		s.leaveCar(s.players[1])
		s.at(s.players[1], s.frame * CFrame.new(0, 3, -28))
		s.walls = {}
		s.players[1].Character.Humanoid.TakeDamage = function() end
		local most = 0
		for _ = 1, 600 do
			s.world.run(1 / 30)
			local lines = 0
			for _, drone in s.drones do
				local aim = drone.model:GetAttribute("Aim")
				lines += if aim == "Follow" or aim == "Lock" then 1 else 0
			end
			most = math.max(most, lines)
		end
		t.eq(most, 1)
		-- 20 seconds, less the landing, at 2 seconds for each.
		t.ok(s.shots >= 7 and s.shots <= 9, `{s.shots} shots`)
	end)

	t.test("three people are aimed at by two", function()
		local s = setup(3)
		s.guards = 5
		s.hunt()
		s.world.run(0.5)
		s.sit(s.players[1])
		s.sit(s.players[2])
		s.drive(Vector3.new(-75, 3, 73))
		s.drive(Vector3.new(-160, 3, 73))
		s.walls = {}
		for index, player in s.players do
			s.leaveCar(player)
			s.at(player, s.frame * CFrame.new(index * 8 - 16, 3, -30))
			player.Character.Humanoid.TakeDamage = function() end
		end
		local most, both = 0, {}
		for _ = 1, 300 do
			s.world.run(1 / 30)
			local lines = 0
			for _, drone in s.drones do
				if drone.model:GetAttribute("Aim") == "Follow" or drone.model:GetAttribute("Aim") == "Lock" then
					lines += 1
					both[drone.model:GetAttribute("Target")] = true
				end
			end
			most = math.max(most, lines)
		end
		-- However somebody got there: the third never sat in the car.
		t.eq(most, 2)
		t.ok(both[1] and both[2] and both[3])
	end)

	t.test("behind a wall nobody is hit", function()
		local s = setup()
		s.hunt()
		s.world.run(0.5)
		s.go()
		s.leaveCar(s.players[1])
		local wall = s.place.covers[2]
		s.at(s.players[1], Vector3.new(wall.x, 3, wall.z + 2))
		s.world.run(25)
		t.eq(s.health(s.players[1]), 100)
		s.at(s.players[1], if IS_WIDE then Vector3.new(-471, 3, 50) else Vector3.new(-168, 3, 58))
		s.world.run(15)
		t.ok(s.health(s.players[1]) < 100, "but out in the open they are")
	end)

	t.test("shooting over the wall shows a head, for a moment, and it can be hit", function()
		local s = setup()
		s.hunt()
		s.world.run(0.5)
		s.go()
		s.leaveCar(s.players[1])
		s.at(s.players[1], Vector3.new(-160, 3, 46))
		for _ = 1, 60 do
			s.fired[s.players[1]] = s.world.clock
			s.world.run(0.25)
		end
		t.ok(s.health(s.players[1]) < 100, "firing all the time is no hiding")
		local left = s.health(s.players[1])
		s.world.run(3)
		left = s.health(s.players[1])
		s.world.run(15)
		t.eq(s.health(s.players[1]), left, "down again, and nobody sees them")
	end)

	t.test("a bullet in the eye spoils the aim of the one that has you", function()
		local s = setup()
		s.guards = 1
		s.hunt()
		s.world.run(0.5)
		s.go()
		s.leaveCar(s.players[1])
		s.at(s.players[1], if IS_WIDE then Vector3.new(-471, 3, 50) else Vector3.new(-168, 3, 58))
		local model, onHit = next(s.targets)
		local function untilAim(how)
			for _ = 1, 900 do
				if model:GetAttribute("Aim") == how then
					return true
				end
				s.world.run(1 / 60)
			end
			return false
		end
		t.ok(untilAim("Follow"))
		onHit(s.players[1], BULLET)
		t.eq(model:GetAttribute("Aim"), "Follow", "a body hit only holds it up")
		t.ok(untilAim("Lock"))
		onHit(s.players[1], BULLET)
		t.eq(model:GetAttribute("Aim"), "Lock", "one that has locked stays")
		local health = s.health(s.players[1])
		onHit(s.players[1], { much = 1.5, isWeak = true, kind = "Sidearm", from = Vector3.zero })
		t.eq(model:GetAttribute("Aim"), nil, "but not with a bullet in its eye")
		s.world.run(0.6)
		t.eq(s.health(s.players[1]), health, "and it never fired")
	end)

	t.test("eighteen hits bring one down alone, twenty-four with three or more", function()
		for crew, needed in { [1] = 18, [3] = 24 } do
			local s = setup(crew)
			s.guards = 1
			s.hunt()
			s.world.run(0.5)
			s.go()
			s.world.run(0.2)
			local model, onHit = next(s.targets)
			for _ = 1, needed - 1 do
				onHit(s.players[1], BULLET)
				t.ok(model.Parent, "too soon")
				t.ok(model:GetAttribute("Hits") < 1)
			end
			onHit(s.players[1], BULLET)
			t.eq(model.Parent, nil)
			t.eq(s.data().guards, 0)
		end
	end)

	t.test("no plug comes out while a guard is up", function()
		local s = setup()
		s.hunt()
		s.world.run(0.5)
		s.go()
		s.leaveCar(s.players[1])
		s.world.run(0.5)
		t.ok(not s.pull("STRIKE"))
		s.shootAll()
		t.ok(s.pull("STRIKE"))
		t.eq(s.logged(), "leave, pull STRIKE")
	end)

	t.test("a plug brings more guards, and the last one does not", function()
		local s = landed(1, 2)
		t.ok(not s.take(), "no core before a plug")
		t.ok(s.pull("RADAR"))
		t.ok(not s.pull("STRIKE"), "they are on their way")
		s.world.run(2.2)
		t.eq(s.data().guards, 1)
		t.ok(not s.pull("STRIKE"))
		t.ok(not s.take())
		s.shootAll()
		t.ok(not s.pull("RADAR"), "it is out already")
		t.ok(s.pull("STRIKE"))
		s.world.run(3)
		local data = s.data()
		t.eq(data.guards, 0)
		t.eq(data.pulled, 2)
		t.ok(not s.pull("COMMS"), "two were allowed")
		t.eq(s.logged(), "leave, pull RADAR, pull STRIKE")
	end)

	t.test("in front of the last plug nobody takes the core by mistake", function()
		local s = landed(1, 3)
		t.ok(s.pull("STRIKE"))
		local case = s.case()
		local front = (s.frame * CFrame.new(-4.1, 3, -6.5)).Position
		t.ok((front - case.Position).Magnitude > case.ProximityPrompt.MaxActivationDistance)
	end)

	t.test("one is enough: take the core at once and run", function()
		local s = landed(1, 3)
		t.ok(s.pull("COMMS"))
		t.ok(s.take(), "before the next guards are there")
		t.eq(s.data().stage, "Carry")
		s.world.run(3)
		s.shootAll()
		s.at(s.players[1], s.frame * CFrame.new(0, 3, -5))
		t.ok(not s.pull("STRIKE"), "no more plugs once it has been lifted")
		s.loadCar()
		local data = s.data()
		t.eq(data.stage, "Home")
		t.eq(data.place, "Car")
		s.sit(s.players[1])
		s.drive(Vector3.new(-75, 3, 73))
		t.ok(s.data().drones <= 1)
		s.drive(Vector3.new(0, 3, 50))
		s.world.run(1)
		t.eq(s.logged(), "leave, pull COMMS, home")
		t.eq(s.data(), nil)
		t.eq(s.nest(), nil)
		t.eq(s.case(), nil)
		t.eq(next(s.parts), nil, "never a rocket part")
		t.eq(s.flying(), 0)
		t.eq(s.players[1]:GetAttribute("Burden"), nil)
	end)

	t.test("plugs already gone are dark, and there is no prompt on them", function()
		local s = setup()
		s.plugs = { "COMMS" }
		s.allowed, s.guards = 1, 1
		s.hunt("GUIDANCE")
		s.world.run(0.5)
		s.sit(s.players[1])
		s.drive(Vector3.new(-170, 3, 230))
		s.drive(Vector3.new(-170, 3, 360))
		s.leaveCar(s.players[1])
		s.world.run(0.5)
		s.shootAll()
		t.ok(not s.pull("STRIKE"))
		t.ok(not s.pull("RADAR"))
		t.ok(s.pull("COMMS"))
	end)

	t.test("past home at full speed is home", function()
		local s = landed(1, 1)
		t.ok(s.pull("COMMS"))
		t.ok(s.take())
		s.loadCar()
		s.sit(s.players[1])
		s.drive(Vector3.new(-75, 3, 73))
		t.eq(s.data().stage, "Home")
		s.world.services.Workspace.Car.Chassis.AssemblyLinearVelocity = Vector3.new(200, 0, 0)
		s.drive(Vector3.new(0, 3, 73))
		t.eq(s.logged(), "leave, pull COMMS, home")
	end)

	t.test("one of the town's cars does as well as the roadster: it opens it, and takes the core home", function()
		local root, seated = nil, {}
		local s = setup(1, { town = { {
			root = function() return root end,
			seated = function() return seated end,
			isSunk = function() return false end,
			sink = function() end, placeAt = function() end, reset = function() end,
			cargo = Vector3.new(0, 3, 5),
		} } })
		local model = s.world.new("Model", "Scout")
		root = s.world.new("Part", "Chassis")
		root.CFrame = CFrame.new(40, 3, 120)
		root.Parent = model
		model.Parent = s.world.services.Workspace
		s.allowed = 1
		s.hunt()
		s.world.run(0.5)
		seated[1] = s.players[1]
		s.players[1].Character.Humanoid.SeatPart = root
		s.world.run(0.5)
		t.ok(not s.data().hasLeft, "driving about in the town is only that")
		local by = s.frame * CFrame.new(0, 3, -40)
		root.CFrame = by
		s.players[1].Character:PivotTo(by)
		s.world.run(0.3)
		t.ok(s.data().hasLeft)
		s.players[1].Character.Humanoid.SeatPart = nil
		table.clear(seated)
		s.world.run(0.2)
		s.shootAll()
		s.pull("STRIKE", s.players[1])
		s.take(s.players[1])
		s.players[1].Character:PivotTo(root.CFrame * CFrame.new(0, 0, 8))
		s.world.run(6)
		t.eq(s.data().place, "Truck")
		t.eq(model:GetAttribute("Loaded"), true)
		seated[1] = s.players[1]
		s.players[1].Character.Humanoid.SeatPart = root
		root.CFrame = CFrame.new(0, 3, 50)
		s.players[1].Character:PivotTo(root.CFrame)
		s.world.run(8)
		t.eq(model:GetAttribute("Loaded"), nil)
		t.eq(s.logged(), "leave, pull STRIKE, home")
	end)

	t.test("home on foot counts as well", function()
		local s = landed(1, 1)
		s.pull("STRIKE")
		t.ok(s.take())
		s.at(s.players[1], Vector3.new(0, 3, 60))
		s.world.run(0.1)
		t.eq(s.logged(), "leave, pull STRIKE, home")
	end)

	t.test("back with nothing: the way stays open, and the guards are fresh", function()
		local s = setup()
		s.hunt()
		s.world.run(0.5)
		s.go()
		s.world.run(0.5)
		s.drive(Vector3.new(0, 3, 50))
		s.world.run(3.5)
		t.eq(s.logged(), "leave, home")
		local data = s.data()
		t.eq(data.hasLeft, false)
		t.eq(data.guards, 0)
		t.eq(s.flying(), 0)
		t.ok(s.nest())
		t.eq(s.car.resets, 0, "the car is where they left it")
		s.guards = 3
		s.drive(Vector3.new(-75, 3, 73))
		s.world.run(2)
		t.eq(s.logged(), "leave, home, leave")
		t.eq(s.data().guards, 3)
	end)

	t.test("down with nothing pulled: the car comes back and it goes on", function()
		local s = setup()
		s.hunt()
		s.world.run(0.5)
		s.go()
		s.leaveCar(s.players[1])
		s.die(s.players[1])
		s.world.run(3)
		t.eq(s.logged(), "leave, home")
		t.eq(s.car.resets, 1)
		t.ok(s.nest())
		t.eq(s.data().hasLeft, false)
	end)

	t.test("down with a plug pulled: it is lost", function()
		local s = landed(1, 2)
		s.pull("STRIKE")
		s.take()
		s.die(s.players[1])
		s.world.run(3)
		t.eq(s.logged(), "leave, pull STRIKE, lost")
		t.eq(s.car.resets, 1)
		t.eq(s.nest(), nil)
		t.eq(s.data(), nil)
		t.eq(s.flying(), 0)
	end)

	t.test("the carrier goes down but not the other: the core lies there", function()
		local s = setup(2)
		s.allowed = 1
		s.hunt()
		s.world.run(0.5)
		s.sit(s.players[1])
		s.sit(s.players[2])
		s.drive(Vector3.new(-75, 3, 73))
		s.drive(Vector3.new(-160, 3, 73))
		s.leaveCar(s.players[1])
		s.leaveCar(s.players[2])
		s.world.run(0.2)
		s.shootAll()
		s.pull("STRIKE")
		t.ok(s.take())
		s.at(s.players[1], Vector3.new(-165, 3, 45))
		s.world.run(0.1)
		s.die(s.players[1])
		s.world.run(5)
		t.eq(s.logged(), "leave, pull STRIKE")
		t.eq(s.data().place, "Ground")
		-- And can be picked up with a guard overhead.
		s.Sortie.wake()
		s.world.run(0.5)
		t.eq(s.data().guards, 1)
		s.at(s.players[2], s.case().Position + Vector3.new(2, 2, 0))
		s.world.run(0.1)
		t.ok(s.case().ProximityPrompt.Enabled)
		s.case().ProximityPrompt.Triggered:Fire(s.players[2])
		t.eq(s.data().stage, "Carry")
	end)

	t.test("a core shot to pieces is lost", function()
		local s = landed(1, 1)
		s.chasers = 4
		s.pull("STRIKE")
		s.take()
		s.loadCar()
		s.sit(s.players[1])
		s.drive(Vector3.new(-100, 3, 73))
		-- Driving round and round with everything it has hanging on.
		for _ = 1, 120 do
			if s.log[#s.log] == "lost" then
				break
			end
			s.world.run(1)
		end
		t.eq(s.logged(), "leave, pull STRIKE, lost")
		t.eq(s.nest(), nil)
	end)

	t.test("as many on the car as it says", function()
		local s = landed(1, 1)
		s.chasers = 3
		s.pull("STRIKE")
		s.take()
		s.loadCar()
		s.sit(s.players[1])
		s.drive(Vector3.new(-90, 3, 73))
		s.world.run(3)
		t.eq(s.data().drones, 3)
		s.Sortie.help()
		t.eq(s.data().drones, 2)
		s.Sortie.wake()
		s.Sortie.wake()
		t.eq(s.data().drones, 4)
		for _ = 1, 5 do
			s.Sortie.wake()
		end
		t.eq(s.data().drones, 5, "there is an end to it")
	end)

	t.test("the gun at home takes the one on their tail, and that is the help", function()
		local s = landed(1, 1)
		t.eq(s.Sortie.mark(), nil, "nothing on their tail")
		s.chasers = 3
		s.pull("STRIKE")
		s.take()
		s.loadCar()
		s.sit(s.players[1])
		s.drive(Vector3.new(-90, 3, 73))
		s.world.run(3)
		t.eq(s.data().drones, 3)
		local model = s.Sortie.mark()
		t.ok(model)
		s.Sortie.help()
		t.eq(s.data().drones, 3, "it is on its way")
		s.world.run(0.8)
		t.ok(s.Sortie.fell(model) ~= nil)
		t.eq(model:GetAttribute("Hits"), 2, "everybody sees and hears it")
		t.eq(s.data().drones, 2)
		t.eq(s.Sortie.fell(model), nil, "once")
		s.Sortie.help()
		t.eq(s.data().drones, 1, "the next help is one of its own")
	end)

	-- The core is on the car, and this many of them are after it.
	local function chased(count, crew)
		local s = landed(crew or 2, 1)
		s.chasers = count
		s.pull("STRIKE")
		s.take()
		s.loadCar()
		s.sit(s.players[1])
		s.drive(Vector3.new(-150, 3, 73))
		function s.hull()
			return s.car.model:GetAttribute("Hull")
		end
		function s.turn(angle)
			local chassis = s.car.model.PrimaryPart
			chassis.CFrame = CFrame.new(chassis.Position) * CFrame.Angles(0, 0, angle)
		end
		function s.kinds()
			local list = {}
			for _, drone in s.drones do
				if not drone.isDown then
					table.insert(list, drone.model:GetAttribute("Kind"))
				end
			end
			table.sort(list)
			return table.concat(list, " ")
		end
		return s
	end
	local function without(s, kind)
		for _, drone in s.drones do
			if not drone.isDown and drone.model:GetAttribute("Kind") == kind then
				while not drone.isDown do
					s.targets[drone.model](s.players[1], BULLET)
				end
			end
		end
	end

	t.test("a magnet sticks, blinks, and goes off: the hull takes it and not the core", function()
		local s = chased(1)
		s.world.run(2)
		t.eq(s.data().latched, 1)
		t.ok(s.data().blowsIn > 2, "time to roll")
		t.eq(s.hull(), 100)
		s.chasers = 0
		s.car.model:SetAttribute("Drifting", true)
		s.world.run(1)
		t.eq(s.data().latched, 1, "a drift does nothing to a magnet")
		s.world.run(4)
		t.eq(s.data().latched, 0)
		t.eq(s.hull(), 100 - 32)
		t.eq(s.data().condition, 100)
	end)

	t.test("a barrel roll throws every magnet off, a lean does not", function()
		local s = chased(1)
		s.world.run(2)
		t.eq(s.data().latched, 1)
		s.chasers = 0
		local close = s.car.model:GetAttribute("Close") or 0
		s.turn(math.rad(80))
		s.world.run(0.1)
		t.eq(s.data().latched, 1, "on its side is not over")
		s.turn(math.rad(180))
		s.world.run(0.1)
		s.turn(0)
		s.world.run(0.1)
		t.eq(s.data().latched, 0)
		t.ok(s.car.model:GetAttribute("Close") > close, "and it fills the tank")
		s.world.run(6)
		t.eq(s.hull(), 100)
	end)

	t.test("the one that shoots stays behind, and only hits a car that keeps its course", function()
		local s = chased(2)
		s.world.run(1)
		t.eq(s.kinds(), "Guns Swarm")
		s.chasers = 0
		without(s, "Swarm")
		t.eq(s.kinds(), "Guns")
		s.world.run(8)
		local hull = s.hull()
		t.ok(hull < 100, "standing still")
		-- From here on it is somewhere else each time the line has locked.
		local gun
		for _, drone in s.drones do
			gun = if drone.isDown then gun else drone.model
		end
		local chassis, side, shots, was = s.car.model.PrimaryPart, 1, 0, nil
		for _ = 1, 200 do
			s.world.run(0.1)
			local aim = gun:GetAttribute("Aim")
			if aim ~= was then
				if aim == "Lock" then
					side = -side
					shots += 1
					chassis.CFrame += Vector3.new(0, 0, 12 * side)
				end
				was = aim
			end
		end
		t.ok(shots > 2, `{shots} shots`)
		t.eq(s.hull(), hull, "steered out of every one")
	end)

	t.test("no hull left: it stands, the core takes the rest, and somebody mends it", function()
		local s = chased(1)
		local Damage = s.world.load("src/server/CarDamage")
		t.eq(Damage.hit(90), 0)
		t.eq(s.car.model:GetAttribute("Broken"), nil)
		s.world.run(8)
		t.eq(s.hull(), 0)
		t.eq(s.car.model:GetAttribute("Broken"), true)
		t.ok(s.data().condition < 100, "what the hull did not take")
		s.chasers = 0
		s.Sortie.help()
		local prompt = s.car.model.PrimaryPart.Hood.Mend
		s.world.run(0.3)
		t.ok(prompt.Enabled)
		prompt.Triggered:Fire(s.players[1])
		t.eq(s.hull(), 0, "not from the seat")
		s.leaveCar(s.players[1])
		s.at(s.players[1], CFrame.new(s.car.model.PrimaryPart.Position + Vector3.new(4, 0, -5)))
		prompt.Triggered:Fire(s.players[1])
		t.eq(s.hull(), 50)
		t.eq(s.car.model:GetAttribute("Broken"), nil)
	end)

	t.test("at home it mends by itself", function()
		local s = setup()
		s.hunt()
		local Damage = s.world.load("src/server/CarDamage")
		Damage.hit(60)
		s.world.run(8)
		t.eq(s.car.model:GetAttribute("Hull"), 40, "not right after a hit")
		s.world.run(12)
		local hull = s.car.model:GetAttribute("Hull")
		t.ok(hull > 50 and hull < 60, hull)
		s.world.run(36)
		t.eq(s.car.model:GetAttribute("Hull"), 100)
	end)

	t.test("a near miss counts when it is close, fast, and not a hit", function()
		local s = setup(2)
		s.allowed = 1
		s.hunt("GUIDANCE")
		s.world.run(0.5)
		s.sit(s.players[1])
		s.drive(Vector3.new(-170, 3, 240))
		s.drive(Vector3.new(-170, 3, 345))
		s.leaveCar(s.players[1])
		s.world.run(0.2)
		s.shootAll()
		s.pull("STRIKE")
		s.take()
		s.loadCar()
		s.sit(s.players[1])
		s.drive(Vector3.new(-170, 3, 380))
		local chassis = s.car.model.PrimaryPart
		local function close()
			return s.car.model:GetAttribute("Close") or 0
		end
		-- Waits for the next charge, and is this far from it when it goes off.
		local function meet(gap, speed)
			chassis.AssemblyLinearVelocity = Vector3.new(0, 0, speed)
			chassis.CFrame = CFrame.new(-170, 3, 350)
			local mark
			for _ = 1, 600 do
				s.world.run(1 / 60)
				mark = s.world.services.Workspace.Sorties.Swarm:FindFirstChild("ChargeMark")
				if mark then
					break
				end
			end
			t.ok(mark, "no charge fell")
			for _, item in s.world.services.Workspace.Sorties.Swarm:GetChildren() do
				t.ok(item.Name ~= "ChargeMark" or item == mark, "two at once")
			end
			local at = mark.CFrame.Position
			for _ = 1, 80 do
				chassis.CFrame = CFrame.new(at.X + gap, 3, at.Z)
				s.world.run(1 / 60)
			end
			chassis.AssemblyLinearVelocity = Vector3.zero
		end
		meet(16, 70)
		t.eq(close(), 1)
		t.eq(s.data().condition, 100)
		meet(16, 30)
		t.eq(close(), 1, "crawling past it is nothing")
		meet(4, 70)
		t.eq(close(), 1, "a hit is no miss")
		t.ok(s.car.model:GetAttribute("Hull") < 100)
	end)

	t.test("a locked plug has no prompt until another one is out, then its clamp is gone", function()
		local s = setup()
		s.allowed, s.locked = 2, "STRIKE"
		s.hunt()
		s.world.run(0.5)
		t.ok(s.nest():FindFirstChild("PlugClamp"))
		s.go()
		s.leaveCar(s.players[1])
		s.world.run(0.2)
		s.shootAll()
		t.ok(not s.pull("STRIKE"))
		t.ok(s.pull("COMMS"))
		t.eq(s.nest():FindFirstChild("PlugClamp"), nil)
		s.world.run(3)
		s.shootAll()
		t.ok(s.pull("STRIKE"))
	end)

	if IS_WIDE then
		t.test("the jump is blocked: no ramp, the marker goes to the bridge, and the bridge is free", function()
			local s = setup()
			s.shut, s.more, s.guards = "JUMP", 2, 1
			s.hunt()
			s.world.run(1)
			local sorties = s.world.services.Workspace.Sorties
			t.ok(sorties:FindFirstChild("RoadBlock"))
			local data = s.data()
			t.eq(data.shut, "JUMP")
			t.eq(data.ramp.z, 214, "the bridge")
			-- `placed` moves spots of the old map, and these are the new one's.
			local function go(x, z)
				s.car.model.PrimaryPart.CFrame = CFrame.new(x, 3, z)
				for _, player in s.seated do
					player.Character:PivotTo(CFrame.new(x, 3, z))
				end
				s.world.run(0.3)
			end
			s.sit(s.players[1])
			go(-200, 73)
			for _, item in sorties:GetChildren() do
				if item.Name == "SortieRamp" then
					t.eq(item.CanCollide, false, "no ramp comes up")
				end
			end
			-- Somebody who has read the wall.
			go(-262, 150)
			go(-300, 214)
			go(-370, 214)
			go(-420, 214)
			t.eq(s.logged(true), "leave, road ROUND")
			s.world.run(1)
			t.eq(s.data().guards, 1 + 2, "as many more as it says")
			go(-486, 73)
			for _, item in sorties:GetChildren() do
				if item.Name == "SortieRamp" then
					t.eq(item.CanCollide, false, "nor from the other side: they would land on it")
				end
			end
			s.Sortie.endHunt()
			t.eq(sorties:FindFirstChild("RoadBlock"), nil)
		end)

		t.test("up to the block and it has seen them, once for each time out", function()
			local s = setup()
			s.shut, s.guards = "ROUND", 1
			s.hunt()
			s.world.run(1)
			t.eq(s.data().ramp.x, -348, "the jump")
			local function go(x, z)
				s.car.model.PrimaryPart.CFrame = CFrame.new(x, 3, z)
				s.players[1].Character:PivotTo(CFrame.new(x, 3, z))
				s.world.run(0.3)
			end
			s.sit(s.players[1])
			go(-262, 73)
			go(-296, 214)
			go(-300, 214)
			t.eq(s.logged(true), "leave, road ROUND seen")
			go(0, 50)
			s.world.run(3.5)
			go(-262, 73)
			go(-370, 73)
			go(-420, 73)
			t.eq(s.logged(true), "leave, road ROUND seen, home, leave, road JUMP")
		end)

		t.test("it ran as they left: a car on this side stays where it is", function()
			local s = setup()
			s.hunt()
			s.world.run(1)
			s.sit(s.players[1])
			s.car.model.PrimaryPart.CFrame = CFrame.new(-90, 3, 73)
			s.world.run(0.2)
			s.Sortie.endHunt(true)
			s.world.run(1)
			t.eq(s.car.resets, 0)
			t.eq(s.nest(), nil)
		end)

		t.test("in the tunnel they come in behind the car, and strike again outside", function()
			local s = setup(2)
			s.allowed, s.chasers = 1, 2
			s.hunt("GUIDANCE")
			s.world.run(0.5)
			s.sit(s.players[1])
			s.drive(Vector3.new(-170, 3, 240))
			s.drive(Vector3.new(-170, 3, 345))
			s.leaveCar(s.players[1])
			s.world.run(0.2)
			s.shootAll()
			s.pull("STRIKE")
			s.take()
			s.loadCar()
			s.sit(s.players[1])
			local swarm = s.world.services.Workspace.Sorties.Swarm
			local lane = s.world.load("src/shared/MapPlan").TUNNEL.lane
			s.drive(Vector3.new(230, 3, 301))
			s.world.run(3)
			local before = #s.drones
			t.eq(s.flying(), 2)
			-- The charges that were on their way.
			s.drive(Vector3.new(310, 3, 301))
			s.world.run(1.5)
			for _ = 1, 100 do
				s.world.run(0.1)
				t.ok(not swarm:FindFirstChild("ChargeMark"), "a charge through the roof")
				for _, drone in s.drones do
					local at = drone.align.Position
					if drone.model.Parent then
						t.ok(at.Y <= 8, "through the roof")
						t.ok(at.Z > lane.z0 + 2 and at.Z < lane.z1 - 2, at.Z)
					end
				end
			end
			t.eq(#s.drones, before, "none starts inside the hill")
			s.drive(Vector3.new(380, 3, 301))
			s.world.run(0.5)
			local hasFallen = false
			for _ = 1, 60 do
				s.world.run(0.1)
				hasFallen = hasFallen or swarm:FindFirstChild("ChargeMark") ~= nil
			end
			t.ok(hasFallen, "outside they go on")
		end)
	end

	t.test("the crew at home counts at the machine too", function()
		local s = setup(2)
		s.guards = 3
		s.hunt()
		s.Sortie.help()
		s.Sortie.wake()
		s.world.run(0.5)
		t.eq(s.data().guards, 0, "nobody is out")
		s.go()
		s.world.run(1)
		s.Sortie.help()
		t.eq(s.data().guards, 2)
		s.Sortie.wake()
		s.world.run(0.1)
		t.eq(s.data().guards, 3)
	end)

	t.test("lost and won can open the next one from inside the call", function()
		local s = landed(1, 1)
		s.pull("STRIKE")
		s.take()
		local again = s.hunt
		s.Sortie.endHunt()
		again("KEYS")
		t.eq(s.data().part, "KEYS")
		t.ok(s.nest())
		t.eq(#s.world.services.Workspace.Sorties:GetChildren() > 0, true)
		local nests = 0
		for _, item in s.world.services.Workspace.Sorties:GetChildren() do
			nests += if item.Name == "Nest" then 1 else 0
		end
		t.eq(nests, 1)
	end)

	t.test("called off: nobody is told, and everybody is brought home", function()
		local s = landed(2, 2)
		s.pull("STRIKE")
		s.world.run(3)
		local before = s.logged()
		s.Sortie.endHunt()
		s.world.run(1)
		t.eq(s.logged(), before)
		t.eq(s.data(), nil)
		t.eq(s.nest(), nil)
		t.eq(s.flying(), 0)
		t.eq(next(s.targets), nil)
		t.eq(s.car.resets, 1)
		local at = s.players[1].Character.HumanoidRootPart.Position
		t.ok((at - Vector3.new(0, 3, 46)).Magnitude < 12, `still at {at}`)
		-- And again, with nothing on.
		s.Sortie.endHunt()
		s.Sortie.help()
		s.Sortie.wake()
		t.eq(s.car.resets, 1)
	end)

	t.test("the bridge is down for the strike and up again after it", function()
		local s = setup()
		s.hunt("KEYS")
		local deck = s.world.services.Workspace.Sorties.PlantBridge
		t.eq(deck.CanCollide, false)
		s.Sortie.endHunt()
		t.eq(deck.CanCollide, true)
	end)

	if IS_WIDE then
		t.test("the bridges stand, and EON blows one in front of whoever comes fast", function()
			local s = setup()
			local w = s.world.services.Workspace
			local root = s.car.model.PrimaryPart
			local function come(x, pace)
				root.CFrame = CFrame.new(x, 3, 73)
				root.AssemblyLinearVelocity = Vector3.new(-pace, 0, 0)
				for _, player in s.seated do
					player.Character:PivotTo(CFrame.new(x, 3, 73))
				end
				s.world.run(0.3)
			end
			w:SetAttribute("HuntBlow", false)
			s.hunt("FUEL")
			local deck = w.Sorties.FUELBridge
			s.sit(s.players[1])
			come(-230, 60)
			t.eq(deck.CanCollide, true, "none this time")
			s.Sortie.endHunt()
			w:SetAttribute("HuntBlow", 1)
			for _ = 1, 12 do
				s.hunt("FUEL")
				if #s.seated == 0 then
					s.sit(s.players[1])
				end
				come(-150, 60)
				t.eq(deck.CanCollide, true, "too far off yet")
				come(-280, 10)
				t.eq(deck.CanCollide, true, "too slow for it")
				come(-320, 60)
				t.eq(deck.CanCollide, true, "too close to stop")
				come(-240, 60)
				local isBlown = not deck.CanCollide
				s.Sortie.endHunt()
				t.eq(deck.CanCollide, true, "whole again after it")
				if isBlown then
					return
				end
			end
			t.ok(false, "never on the way out")
		end)
	end

	t.test("alone and out there, the base is left in peace", function()
		local s = setup()
		s.hunt()
		s.world.run(3)
		t.eq(s.stalls, 0)
		s.go()
		s.world.run(3)
		t.ok(s.stalls >= 2)
	end)
end
