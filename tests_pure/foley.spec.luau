--!nocheck
-- Doors, cars, prying and smashing (src/client/Foley.luau): the right recording
-- for what happened, from where it happened, and never a pile of them.

local Pretend = require("./support/roblox")
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function setup()
	local world = Pretend.new(".")
	world.services.Players.LocalPlayer = world.addPlayer("P1", 1)
	local space = world.services.Workspace
	local camera = world.new("Camera", "Camera")
	camera.CFrame = CFrame.new(0, 5, 0)
	space.CurrentCamera = camera
	local s = { world = world, space = space, heard = {} }
	local function part(name, parent, at)
		local p = world.new("Part", name)
		p.CFrame = CFrame.new(at)
		p.Parent = parent
		return p
	end
	s.part = part
	local room = world.new("Model", "CommandRoom")
	part("Door", room, Vector3.new(20, 5, 0))
	part("Dish", room, Vector3.new(0, 30, 0))
	local hazards = world.new("Folder", "Hazards")
	hazards.Parent = room
	room.Parent = space
	s.room, s.hazards = room, hazards
	-- Two doors in one model, as in server/Doors.luau.
	local doors = world.new("Model", "Doors")
	doors.Parent = space
	function s.door(x)
		local d = { reader = part("CardReader", doors, Vector3.new(x, 5, 0)), handle = part("Handle", doors, Vector3.new(x + 3, 4, 0)) }
		d.reader.Position = d.reader.CFrame.Position
		local gui = world.new("SurfaceGui", "SurfaceGui")
		gui.Parent = d.reader
		d.label = world.new("TextLabel", "Status")
		d.label.Text = "LOCKED"
		d.label.Parent = gui
		return d
	end
	s.a, s.b = s.door(-10), s.door(-30)
	local Mix = world.load("src/client/Mix")
	local allow = Mix.allow
	Mix.allow = function(name, ...)
		local ok = allow(name, ...)
		if ok then
			table.insert(s.heard, name)
		end
		return ok
	end
	s.Foley = world.load("src/client/Foley")
	s.Foley.start(room)
	function s.run(seconds)
		world.run(seconds, 1 / 20)
	end
	-- What was heard since the last time, in a row.
	function s.since()
		local list = table.concat(s.heard, " ")
		table.clear(s.heard)
		return list
	end
	s.run(60)
	s.since()
	return s
end

return function(t)
	t.test("every sound has a recording and a place in the loading order", function()
		local s = setup()
		local fs = require("@lune/fs")
		local order = string.match(fs.readFile("src/client/Foley.luau"), "local ORDER = (%b{})")
		for name, entry in s.Foley.SOUNDS do
			t.ok(#entry.ids > 0, name)
			t.ok(string.find(order, `"{name}"`, 1, true), `{name} is never loaded`)
			t.ok(not entry.with or s.Foley.SOUNDS[entry.with], `{name}: with`)
			t.ok(entry.volume <= 1 and (entry.cut or 0) <= 5, `{name}: short and not loud`)
		end
	end)

	t.test("a door opens, is refused, and shuts", function()
		local s = setup()
		s.a.reader:SetAttribute("Buzz", 1)
		t.eq(s.since(), "Denied")
		s.run(1)
		s.a.label.Text = "OPEN"
		t.eq(s.since(), "DoorOpen Air")
		s.run(3)
		s.a.label.Text = "LOCKED"
		t.eq(s.since(), "DoorShut")
	end)

	t.test("prying creaks, then breaks, and only at that door", function()
		local s = setup()
		s.a.handle.Position = s.a.handle.CFrame.Position
		s.b.handle.Position = s.b.handle.CFrame.Position
		s.a.handle:SetAttribute("Pried", 1)
		s.run(2)
		t.eq(s.since(), "Pry")
		s.a.handle:SetAttribute("Pried", 2)
		s.a.label.Text = "OPEN"
		s.b.label.Text = "OPEN"
		s.run(1)
		t.eq(s.since(), "PryBreak ToolDown DoorOpen Air")
	end)

	t.test("car and truck doors", function()
		local s = setup()
		local car = s.world.new("Model", "Car")
		s.part("Root", car, Vector3.new(5, 0, 5))
		car.Parent = s.space
		s.world.tag(car, "ThrusterCar")
		car:SetAttribute("DriverId", 5)
		local truck = s.world.new("Model", "Truck")
		s.part("Root", truck, Vector3.new(9, 0, 5))
		truck.Parent = s.space
		s.world.tag(truck, "ArmyTruck")
		truck:SetAttribute("DoorL", true)
		truck:SetAttribute("Tailgate", true)
		t.eq(s.since(), "CarDoor TruckDoor Tailgate")
	end)

	t.test("a drone is hit, then smashed", function()
		local s = setup()
		local drone = s.world.new("Model", "Drone")
		s.part("Body", drone, Vector3.new(4, 5, 4)).Position = Vector3.new(4, 5, 4)
		drone.Parent = s.hazards
		s.hazards.ChildAdded:Fire(drone)
		drone:SetAttribute("Hits", 1)
		s.run(1)
		drone:SetAttribute("Hits", 2)
		t.eq(s.since(), "DroneHit DroneSmash")
	end)

	t.test("the big door has a motor, and lands", function()
		local s = setup()
		local door = s.room.Door
		for y = 5, 15, 0.25 do
			door.CFrame = CFrame.new(20, y, 0)
			s.run(0.05)
		end
		s.run(1)
		t.eq(s.since(), "MotorDoor Slam")
	end)

	t.test("far away is left out, and a pile stays small", function()
		local s = setup()
		t.ok(s.Foley.at("CarDoor", Vector3.new(500, 0, 0)), "handled")
		t.eq(s.since(), "", "but not heard")
		local names = 0
		for name in s.Foley.SOUNDS do
			names += 1
			s.Foley.at(name, Vector3.new(0, 5, 0))
		end
		t.ok(names > 20 and #s.heard <= 5, `{#s.heard} of {names} at once`)
	end)
end
