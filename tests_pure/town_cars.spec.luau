--!nocheck
-- What stands in the town and can be driven (src/server/TownCars.luau, run by Truck.luau).
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local HINGES = {
	InterceptorDoorL = { Vector3.new(-2.75, 2.9, -2.6), 68 }, InterceptorDoorR = { Vector3.new(2.75, 2.9, -2.6), 68 },
	ScoutDoorL = { Vector3.new(-2.9, 3.2, -2.4), -66 }, ScoutDoorR = { Vector3.new(2.9, 3.2, -2.4), 66 },
	CarrierDoorL = { Vector3.new(-3, 3.4, -3.5), -66 }, CarrierDoorR = { Vector3.new(3, 3.4, -3.5), 66 },
	CarrierRearL = { Vector3.new(-2.3, 4, 6.4), -108 }, CarrierRearR = { Vector3.new(2.3, 4, 6.4), 108 },
}
for side, letter in { [-1] = "L", [1] = "R" } do
	HINGES["WardenDoor" .. letter] = { Vector3.new(side * 2.95, 3, -2.35), side * 64 }
	HINGES["WardenRear" .. letter] = { Vector3.new(side * 2.95, 3, 0.74), side * 64 }
end
local function setup()
	local world = Pretend.new(".")
	world.useModels("Props")
	local folder = world.files["src/server/Models/Props"]
	local function mesh(name)
		local old = folder:FindFirstChild(name .. "_Body")
		if old then
			return
		end
		local m = world.new("MeshPart", name .. "_Body")
		m.Size, m.CFrame, m.Color, m.Material = Vector3.new(1, 3, 3), CFrame.identity, roblox.Color3.new(1, 1, 1), roblox.Enum.Material.Metal
		local hinge = HINGES[name]
		if hinge then
			m:SetAttribute("Hinge", hinge[1])
			m:SetAttribute("Axis", Vector3.yAxis)
			m:SetAttribute("Angle", math.rad(hinge[2]))
		end
		m.Parent = folder
	end
	for _, name in { "Interceptor", "Scout", "Carrier", "Warden" } do
		mesh(name .. "Body")
		mesh(name .. "Wheel")
	end
	for name in HINGES do
		mesh(name)
	end
	local cars = {}
	world.services.CollectionService.AddTag = function(_, item, tag)
		if tag == "TownCar" then
			table.insert(cars, item)
		end
	end
	world.services.CollectionService.GetTagged = function(_, tag)
		return if tag == "TownCar" then cars else {}
	end
	world.services.PhysicsService = { IsCollisionGroupRegistered = function() return false end, RegisterCollisionGroup = function() end, CollisionGroupSetCollidable = function() end }
	world.services.Players.LocalPlayer = world.addPlayer("P1", 1)
	world.stubs["src/client/CarCamera"] = { follow = function() end, release = function() end, bump = function() end }
	world.stubs["src/client/Breaking"] = { ahead = function() return 1 end }
	world.stubs["src/client/Foley"] = { at = function() end }
	world.stubs["src/client/Cinema"] = { shake = function() end }
	world.stubs["src/client/SoundSwap"] = { asset = function() return "" end }
	local Town = world.load("src/server/TownCars")
	for index = 1, 4 do
		Town.add(world.services.Workspace, CFrame.new(index * 30, -0.1, 0), index)
	end
	local camera = world.new("Camera", "Camera")
	camera.CFrame = CFrame.new(75, 5, 0)
	world.services.Workspace.CurrentCamera = camera
	world.load("src/client/TruckControls").start()
	return { world = world, cars = cars, Town = Town }
end
local function step(s, seconds)
	for _ = 1, math.ceil(seconds * 60) do
		s.world.services.RunService.RenderStepped:Fire(1 / 60)
	end
end

return function(t)
	t.test("four kinds stand in the town, each with its wheels, doors and seats", function()
		local s = setup()
		t.eq(#s.cars, 4)
		for index, info in { { "Interceptor", 4, 2 }, { "Scout", 4, 2 }, { "Carrier", 6, 6 }, { "Warden", 4, 4 } } do
			local car = s.cars[index]
			t.eq(car:GetAttribute("Kind"), info[1])
			t.eq(car:GetAttribute("Seats"), info[3])
			local wheels = 0
			for _, item in car:GetChildren() do
				wheels += if item:GetAttribute("Radius") then 1 else 0
			end
			t.eq(wheels, info[2], info[1])
			t.eq(car.PrimaryPart.Anchored, true)
			t.eq(car:GetAttribute("PassengerId"), 0, "a driver alone has a hand for the gun")
			t.eq(car.DriverSeat.ClassName, "VehicleSeat")
		end
	end)

	t.test("at the four-door the front seats are offered first, the back ones once those are taken", function()
		local s = setup()
		local car = s.cars[4]
		local function shown(door)
			return car[door .. "Handle"]:FindFirstChildOfClass("ProximityPrompt").Enabled
		end
		step(s, 1)
		t.eq(shown("DoorL"), true)
		t.eq(shown("BackL"), false)
		t.eq(shown("BackR"), false)
		car:SetAttribute("Seat1", 99)
		step(s, 1)
		t.eq(shown("DoorL"), false)
		t.eq(shown("BackL"), true)
		t.eq(shown("BackR"), false)
	end)

	t.test("the wheels roll, the front ones steer, and the doors move", function()
		local s = setup()
		for _, car in s.cars do
			local root = car.PrimaryPart
			root.Anchored = false
			root.AssemblyLinearVelocity = root.CFrame.LookVector * 20
			root.AssemblyAngularVelocity = Vector3.new(0, 0.8, 0)
			local before = {}
			for _, item in car:GetChildren() do
				if item:GetAttribute("Radius") then
					before[item] = item.Joint.C0
				end
			end
			step(s, 0.5)
			local front, back
			for item, was in before do
				t.ok(item.Joint.C0 ~= was, item.Name)
				if item:GetAttribute("Steers") then front = item else back = item end
			end
			t.ok(math.abs(front.Joint.C0.RightVector.Z) > 0.1, "steers")
			t.ok(math.abs(back.Joint.C0.RightVector.Z) < 0.01, "does not")
			for index = 1, car:GetAttribute("Seats") do
				local name = car:GetAttribute(`Door{index}`)
				local rest = car[name].Joint.C0
				car:SetAttribute(name, true)
				step(s, 1)
				t.ok(car[name].Joint.C0 ~= rest, `{car:GetAttribute("Kind")} {name}`)
				car:SetAttribute(name, false)
				step(s, 1)
				t.ok((car[name].Joint.C0.Position - rest.Position).Magnitude < 0.01)
			end
		end
	end)

	t.test("somebody gets in through the door they are at, and home it goes for a new round", function()
		local s = setup()
		local car = s.cars[3]
		local player = s.world.services.Players.LocalPlayer
		local human = player.Character.Humanoid
		local function at(x, z)
			player.Character.HumanoidRootPart.CFrame = car.PrimaryPart.CFrame * CFrame.new(x, 1, z)
			player.Character.HumanoidRootPart.Position = player.Character.HumanoidRootPart.CFrame.Position
		end
		local sat
		for _, name in { "BenchSeat", "DriverSeat" } do
			for _, item in car:GetChildren() do
				if item.Name == name then
					item.Sit = function(self, who)
						sat = sat or self
						self.Occupant = who
						who.SeatPart = self
					end
				end
			end
		end
		at(0, 8)
		car.RearLHandle.ProximityPrompt.Triggered:Fire(player)
		t.eq(car:GetAttribute("RearL"), true)
		t.eq(car:GetAttribute("RearR"), true, "both leaves")
		s.world.run(1)
		t.eq(sat and sat.Name, "BenchSeat")
		t.eq(car:GetAttribute("Seat3"), player.UserId)
		s.Town.reset()
		t.eq(car:GetAttribute("Seat3"), 0)
		t.eq(car:GetAttribute("RearL"), false)
		t.ok(human ~= nil)
	end)

	t.test("they drive as the roadster does: each to its own top, it slides, jumps and lands", function()
		local Track = require("./support/track")
		for kind, handling in Pretend.new(".").load("src/shared/CarRide").HANDLING do
			local car = Track.new(Track.flat, { handling = kind, gas = 0 })
			car.drive(6, { go = true })
			t.ok(math.abs(car.speed() - handling.top) < 2, `{kind} {car.speed()}`)
			t.ok(math.abs(car.cframe.Position.Y - handling.ride) < 0.3, `{kind} stands {car.cframe.Position.Y} up`)
			car.drive(1.2, { go = true, brake = true, steer = 1 })
			t.eq(car.count("Drift"), 1, kind)
			t.ok(car.cframe.UpVector.Y > 0.95, kind)
			-- Braking gets it to a stand, and then back.
			car = Track.new(Track.flat, { handling = kind, gas = 0, speed = handling.top })
			car.drive(4, { brake = true })
			t.ok(math.abs(car.speed() - handling.reverse) < 2, `{kind} back {car.speed()}`)
			-- Off a ramp and down on its wheels.
			car = Track.new(Track.jump(4, 24, 0), { handling = kind, gas = 0, z = 60, speed = handling.top })
			car.drive(3, { go = true })
			t.eq(car.count("Land"), 1, kind)
			t.ok(car.motion.isGrounded and car.cframe.UpVector.Y > 0.98, kind)
			t.eq(car.count("Kick") + car.count("Lift"), 0, "no thrusters")
		end
	end)

	t.test("each goes as fast as its kind, on its own wheels", function()
		local world = Pretend.new(".")
		local Ride = world.load("src/shared/TruckRide")
		local tops = {}
		for name, shape in Ride.SHAPES do
			t.ok(shape.front < 0 and shape.back > 0 and shape.ride > 1.5, name)
			t.ok(math.abs(shape.base - (shape.back - shape.front)) < 1, name)
			tops[name] = shape.top
			local handling = world.load("src/shared/CarRide").HANDLING[name]
			t.ok(handling.top == shape.top and handling.ride == shape.ride, name)
		end
		t.ok(tops.Interceptor > tops.Warden and tops.Warden > tops.Scout and tops.Scout > tops.Carrier)
		t.ok(tops.Interceptor < 120, "the roadster stays the fast one")
	end)
end
