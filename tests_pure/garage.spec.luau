--!nocheck
-- The garage by the base (src/server/Garage.luau, GarageHall.luau, shared/GarageRules.luau):
-- one vehicle for each player, in a free bay, with the hull it had and their paint. With the
-- real Truck.luau under it. Then the list (src/client/Garage.luau).

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Server = require("./support/server")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

-- What TownCars.addKind makes of shared/NewVehicles.luau, for a place without the two.
local function standIn(world, Town)
	if Town.addKind and world.files["src/server/Models/Props"] then
		return
	end
	local Truck = world.load("src/server/Truck")
	local shape = world.load("src/shared/TruckRide").SHAPES.Scout
	local sizes = { Packer = 8.3, Bandit = 8.35, Bulwark = 12.28, Goliath = 10.83, Longhaul = 11.11 }
	local more = { Bandit = 3, Bulwark = 5 }
	local cars = {}
	Town.all = function()
		return cars
	end
	Town.addKind = function(kind, parent, at)
		if kind == "Anvil" then
			return nil -- its model is not there
		end
		local long = sizes[kind] or 9
		local seats = {
			{ name = "DriverSeat", at = Vector3.new(-1, 2.3, 0), turn = 0, door = "DoorL" },
			{ name = "PassengerSeat", at = Vector3.new(1, 2.3, 0), turn = 0, door = "DoorR" },
		}
		for index = 1, more[kind] or 0 do
			table.insert(seats, { name = "PassengerSeat", at = Vector3.new(0, 2.3, index * 2), turn = 0, door = "DoorR" })
		end
		return Truck.add({
			kind = kind, title = kind, prop = kind, start = at, shape = shape, radius = 1.5,
			doors = { DoorL = { prop = kind .. "DoorL", handle = Vector3.new(-3.2, 3.4, 0) }, DoorR = { prop = kind .. "DoorR", handle = Vector3.new(3.2, 3.4, 0) } },
			seats = seats, half = Vector3.new(4, 5, long), size = Vector3.new(6, 1.6, long * 2 - 1.4),
			cabin = { Vector3.new(5, 3, 4), Vector3.new(0, 4.7, 0) }, walls = { { Vector3.new(5, 3, 4), Vector3.new(0, 4.7, 0) } }, hood = Vector3.new(0, 1.5, -5), wheels = { Vector3.new(-2.5, 1.5, -4), Vector3.new(2.5, 1.5, -4) },
			lamp = Vector3.new(2, 3, -6),
		}, parent)
	end
	Town.join = function(car)
		table.insert(cars, car)
	end
end

local function setup(count, switch)
	local world = Pretend.new(".", true)
	world.services.Workspace:SetAttribute("WideMap", true)
	world.stubs["src/server/Credits"] = { add = function() end }
	world.stubs["src/server/Surfaces"] = {}
	local Config = table.clone(world.load("src/shared/Config"))
	Config.WideMap, Config.TestLot = true, switch == "Lot"
	world.stubs["src/shared/Config"] = Config
	local Town = world.load("src/server/TownCars")
	standIn(world, Town)
	local tags = {}
	world.services.CollectionService.GetTagged = function(_, tag)
		return tags[tag] or {}
	end
	local round = world.new("Folder", "Round")
	round:SetAttribute("State", "Quiet")
	round:SetAttribute("GameEnd", "")
	local Rules = world.load("src/shared/GarageRules")
	local s = { world = world, round = round, crew = {}, Rules = Rules, Town = Town, tags = tags }
	function s.stand(player, x, z)
		local root = player.Character.HumanoidRootPart
		root.CFrame, root.Position = CFrame.new(x, 3, z), nil -- it goes by the first alone
	end
	for index = 1, count do
		local player = world.addPlayer("P" .. index, index)
		player:SetAttribute("DriveTier", 3)
		s.crew[index] = player
		local human = player.Character.Humanoid
		human.JumpPower, human.JumpHeight = 50, 7
		human:GetPropertyChangedSignal("Sit"):Connect(function()
			if human.Sit == false and human.SeatPart then
				human.SeatPart.Occupant = nil
				human.SeatPart = nil
			end
		end)
		s.stand(player, 0, 60 + index)
	end
	world.load("src/server/Garage").build(round)
	s.Garage = world.services.Workspace:FindFirstChild("Garage")
	world.run(0.5)
	function s.enter(player, bay)
		local x = Rules.middle(bay or 1)
		s.stand(player, x, Rules.NORTH + 2)
	end
	-- Into the walkway at the back: not in the way of any bay.
	function s.ask(player, kind)
		world.run(0.5)
		round.GarageAsk.OnServerEvent:Fire(player, "Take", kind)
		world.run(1.5)
	end
	function s.out(kind)
		local found = {}
		for _, item in world.services.Workspace:GetDescendants() do
			if item:IsA("Model") and item:GetAttribute("Kind") == kind and item.PrimaryPart then
				table.insert(found, item)
			end
		end
		return found[1], #found
	end
	function s.own(player)
		return serde.decode("json", player:GetAttribute("Garage"))
	end
	function s.says(player)
		local text = player:GetAttribute("GarageSays")
		return text and serde.decode("json", text).text
	end
	function s.hurt(model, amount)
		world.load("src/server/VehicleHull").hit(model, amount)
	end
	function s.drive(model, x, z)
		local root = model.PrimaryPart
		root.CFrame = CFrame.new(x, 2.4, z)
	end
	function s.sit(player, model, name)
		for _, seat in model:GetChildren() do
			if (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and seat.Name == (name or "DriverSeat") and not seat.Occupant then
				s.stand(player, model.PrimaryPart.Position.X, model.PrimaryPart.Position.Z)
				seat:Sit(player.Character.Humanoid)
				world.run(0.3)
				return seat
			end
		end
	end
	function s.getOut(player, model)
		model:FindFirstChild("Remote").OnServerEvent:Fire(player, "Exit")
	end
	return s
end

local function near(a, b, by)
	return math.abs(a - b) <= (by or 0.5)
end

return function(t)
	t.test("every vehicle fits a bay, with its doors, and the bays fit between gate and road", function()
		local Rules = Pretend.new(".").load("src/shared/GarageRules")
		t.ok(Rules.LONG >= 24.56 + 2, "the Bulwark")
		t.ok(Rules.WIDE >= 10.1 + 5, "the Goliath and somebody beside it")
		t.ok(Rules.TALL >= 9.71 + 2, "the Longhaul")
		t.eq(Rules.bayAt(Rules.EAST - 1, Rules.NORTH + 5), 1)
		t.eq(Rules.bayAt(Rules.WEST + 1, Rules.NORTH + 5), Rules.BAYS)
		t.eq(Rules.bayAt(Rules.EAST + 1, Rules.NORTH + 5), nil)
		t.eq(Rules.nearest(Rules.middle(3))[1], 3)
		t.eq(#Rules.nearest(0), Rules.BAYS)
		t.eq(Rules.blocks(2, Rules.middle(2), 149), true)
		t.eq(Rules.blocks(2, (Rules.middle(1)), 149), false, "the one beside it is another")
		t.ok(near(Rules.mend(Rules.MEND_SECONDS), 100, 1e-6))
	end)

	t.test("with the test lot there is no garage", function()
		local s = setup(1, "Lot")
		t.eq(s.Garage, nil)
		t.eq(s.round:FindFirstChild("GarageAsk"), nil)
	end)

	t.test("nothing stands there until somebody takes it, in the nearest bay, with their paint", function()
		local s = setup(1)
		local me = s.crew[1]
		t.ok(s.Garage, "the hall")
		t.eq(s.out("Packer"), nil)
		me:SetAttribute("SkinVehicle", "VehicleCobalt")
		s.enter(me, 2)
		s.stand(me, s.Rules.EAST - s.Rules.WIDE, s.Rules.NORTH + 3)
		s.ask(me, "Bandit")
		local car, count = s.out("Bandit")
		t.eq(count, 1)
		t.eq(car:GetAttribute("Paint"), "VehicleCobalt")
		t.eq(car:GetAttribute("Hull"), 100)
		local bay = s.Rules.bayAt(car.PrimaryPart.Position.X, car.PrimaryPart.Position.Z)
		t.ok(bay == 1 or bay == 2, tostring(bay))
		t.ok(car.PrimaryPart.CFrame.LookVector.Z > 0.99, "its nose to the road")
		t.eq(s.own(me).out, "Bandit")
		t.eq(s.own(me).isHere, true)
	end)

	t.test("from outside, a locked one, a strange word: nothing", function()
		local s = setup(1)
		local me = s.crew[1]
		s.ask(me, "Packer")
		t.eq(s.out("Packer"), nil, "not in the garage")
		s.enter(me)
		s.ask(me, "Goliath")
		t.eq(s.out("Goliath"), nil, "not earned")
		s.ask(me, "Roadster")
		s.ask(me, "Truck")
		s.ask(me, {})
		s.ask(me, "Anvil")
		t.eq(s.own(me).out, "")
		me:SetAttribute("DriveTier", nil)
		s.ask(me, "Goliath")
		t.ok(s.out("Goliath"), "a save that cannot be read shuts nothing")
	end)

	t.test("one for each, and two people can both have a Bandit", function()
		local s = setup(2)
		local one, two = s.crew[1], s.crew[2]
		s.enter(one, 1)
		s.enter(two, 4)
		s.ask(one, "Bandit")
		s.ask(two, "Bandit")
		local _, count = s.out("Bandit")
		t.eq(count, 2)
		s.ask(one, "Packer")
		t.eq(select(2, s.out("Bandit")), 1, "the first went away")
		t.eq(select(2, s.out("Packer")), 1)
		s.ask(two, "Bandit")
		t.eq(select(2, s.out("Bandit")), 1, "it stands there already")
		t.eq(s.says(two), "IT STANDS HERE")
	end)

	t.test("no two in one bay, and none on a person", function()
		local s = setup(8)
		for index, player in s.crew do
			s.enter(player, (index - 1) % 6 + 1)
			s.stand(player, player.Character.HumanoidRootPart.Position.X, s.Rules.NORTH - 0.5)
		end
		local seen, count = {}, 0
		for _, player in s.crew do
			local x = player.Character.HumanoidRootPart.Position.X
			s.stand(player, x, s.Rules.NORTH + 0.2)
			s.ask(player, "Packer")
			s.stand(player, 0, 60)
		end
		for _, item in s.Garage:GetChildren() do
			if item:IsA("Model") and item:GetAttribute("Kind") == "Packer" then
				local bay = s.Rules.bayAt(item.PrimaryPart.Position.X, item.PrimaryPart.Position.Z)
				t.eq(seen[bay], nil, `bay {bay} twice`)
				seen[bay] = true
				count += 1
			end
		end
		t.eq(count, 6)
		t.eq(s.says(s.crew[7]), "NO BAY IS FREE")
		-- Somebody stands in the nearest one.
		local r = setup(2)
		r.stand(r.crew[2], r.Rules.middle(1))
		r.stand(r.crew[1], r.Rules.EAST - 1, r.Rules.NORTH + 0.3)
		r.stand(r.crew[2], r.Rules.middle(1), 149)
		r.ask(r.crew[1], "Packer")
		t.eq(r.Rules.bayAt(r.out("Packer").PrimaryPart.Position.X, 149), 2)
	end)

	t.test("it comes back with the hull it went away with", function()
		local s = setup(1)
		local me = s.crew[1]
		s.enter(me)
		s.ask(me, "Packer")
		local car = s.out("Packer")
		s.drive(car, 0, 400)
		s.hurt(car, 70)
		s.world.run(1)
		s.ask(me, "Bandit")
		t.eq(s.out("Packer"), nil)
		t.eq(s.own(me).hull.Packer, 30)
		s.world.run(30)
		t.eq(s.own(me).hull.Packer, 30, "put away is not mended")
		s.ask(me, "Packer")
		local again = s.out("Packer")
		t.eq(again, car, "the same one, out of the store")
		t.ok(again:GetAttribute("Hull") >= 30 and again:GetAttribute("Hull") < 60, again:GetAttribute("Hull"))
	end)

	t.test("what stands in a bay is mended in seconds, moving or hit it is not, and half stays half", function()
		local s = setup(1)
		local me = s.crew[1]
		s.enter(me)
		s.ask(me, "Packer")
		local car = s.out("Packer")
		local x, z = car.PrimaryPart.Position.X, car.PrimaryPart.Position.Z
		s.hurt(car, 100)
		t.eq(car:GetAttribute("Broken"), true)
		s.world.run(s.Rules.HIT_PAUSE - 0.6)
		t.eq(car:GetAttribute("Hull"), 0, "just hit")
		s.world.run(0.8 + s.Rules.MEND_SECONDS / 2)
		t.ok(near(car:GetAttribute("Hull"), 50, 8), car:GetAttribute("Hull"))
		t.eq(car:GetAttribute("Broken"), nil)
		s.drive(car, 0, 300)
		local left = car:GetAttribute("Hull")
		s.world.run(5)
		t.eq(car:GetAttribute("Hull"), left, "out of there it keeps what it has")
		s.drive(car, x, z)
		s.world.run(s.Rules.MEND_SECONDS / 2 + 1)
		t.eq(car:GetAttribute("Hull"), 100)
	end)

	t.test("so are the town's cars and the roadster", function()
		local s = setup(1)
		local free = s.Town.addKind("Scout", s.world.services.Workspace, CFrame.new(300, 0, 0))
		s.Town.join(free)
		local model = free.root().Parent
		s.hurt(model, 60)
		s.world.run(8)
		t.eq(model:GetAttribute("Hull"), 40)
		local x, z = s.Rules.middle(3)
		s.drive(model, x, z)
		s.world.run(s.Rules.MEND_SECONDS * 0.6 + 1)
		t.eq(model:GetAttribute("Hull"), 100)

		local Damage = s.world.load("src/server/CarDamage")
		local car = s.world.new("Model", "Car")
		local root = s.world.new("Part", "Root")
		root.Parent = car
		car.PrimaryPart = root
		car.Parent = s.world.services.Workspace
		root.CFrame, root.Position, root.Anchored = CFrame.new(x + 16, 2, z), Vector3.new(x + 16, 2, z), true
		Damage.build(car)
		s.tags.ThrusterCar = { car }
		Damage.drown()
		root.Anchored, root.AssemblyLinearVelocity = false, Vector3.new(0, 0, 30)
		s.world.run(2)
		t.eq(car:GetAttribute("Hull"), 0, "driving through")
		root.AssemblyLinearVelocity = Vector3.zero
		s.world.run(s.Rules.MEND_SECONDS + 1)
		t.eq(car:GetAttribute("Hull"), 100)
		t.eq(car:GetAttribute("ThrustOut"), nil)
	end)

	t.test("at the wheel it is swapped under you, and the crew goes along as far as there are seats", function()
		local s = setup(4)
		s.enter(s.crew[1], 2)
		for index = 2, 4 do
			s.stand(s.crew[index], 0, 60)
		end
		s.ask(s.crew[1], "Bandit")
		local old = s.out("Bandit")
		t.ok(s.sit(s.crew[1], old))
		t.ok(s.sit(s.crew[2], old, "PassengerSeat"))
		t.ok(s.sit(s.crew[3], old, "PassengerSeat"))
		local x = old.PrimaryPart.Position.X
		s.ask(s.crew[2], "Packer")
		t.eq(s.own(s.crew[2]).out, "", "not from the seat beside")
		s.ask(s.crew[1], "Packer")
		s.world.run(1)
		local new = s.out("Packer")
		t.eq(s.out("Bandit"), nil)
		t.ok(near(new.PrimaryPart.Position.X, x, 0.1), "in the same bay")
		t.eq(s.crew[1].Character.Humanoid.SeatPart, new:FindFirstChild("DriverSeat"))
		t.eq(s.crew[2].Character.Humanoid.SeatPart, new:FindFirstChild("PassengerSeat"))
		t.eq(s.crew[3].Character.Humanoid.SeatPart, nil, "it has two seats")
		local root = s.crew[3].Character.HumanoidRootPart
		t.ok((root.Position - new.PrimaryPart.Position).Magnitude < 25, "and they stand beside it")
	end)

	t.test("not from under somebody else, and not with the core on it", function()
		local s = setup(2)
		local me, friend = s.crew[1], s.crew[2]
		s.enter(me)
		s.ask(me, "Bandit")
		local car = s.out("Bandit")
		s.drive(car, 0, 500)
		s.sit(friend, car)
		s.ask(me, "Packer")
		t.eq(s.out("Packer"), nil)
		t.eq(s.says(me), "SOMEBODY IS IN YOUR BANDIT")
		s.getOut(friend, car)
		s.world.run(1)
		car:SetAttribute("Loaded", true)
		s.ask(me, "Packer")
		t.eq(s.says(me), "EON'S CORE IS STILL ON IT")
		car:SetAttribute("Loaded", nil)
		s.ask(me, "Packer")
		t.ok(s.out("Packer"))
	end)

	t.test("a wreck out there is gone until the next day, and then half whole", function()
		local s = setup(1)
		local me = s.crew[1]
		s.round:SetAttribute("State", "Assault")
		s.enter(me)
		s.ask(me, "Packer")
		local car = s.out("Packer")
		s.drive(car, 0, 500)
		s.hurt(car, 100)
		s.ask(me, "Packer")
		t.eq(s.out("Packer"), nil)
		t.eq(s.says(me), "A WRECK. BACK TOMORROW")
		s.ask(me, "Packer")
		t.eq(s.says(me), "GONE UNTIL TOMORROW")
		t.eq(s.own(me).lost.Packer, true)
		s.ask(me, "Bandit")
		t.ok(s.out("Bandit"), "they have others")
		s.round:SetAttribute("State", "Result")
		t.eq(s.out("Bandit"), nil, "all in for the night")
		s.round:SetAttribute("State", "Quiet")
		s.round:SetAttribute("State", "Assault")
		s.world.run(1)
		s.ask(me, "Packer")
		t.ok(s.out("Packer"))
		t.ok(near(s.out("Packer"):GetAttribute("Hull"), s.Rules.TOWED, 25), s.out("Packer"):GetAttribute("Hull"))
	end)

	t.test("mended out there it is no wreck", function()
		local s = setup(1)
		local me = s.crew[1]
		s.enter(me)
		s.ask(me, "Packer")
		local car = s.out("Packer")
		s.drive(car, 0, 500)
		s.hurt(car, 100)
		s.world.load("src/server/VehicleHull").mend(car, 50)
		s.ask(me, "Bandit")
		t.eq(s.own(me).lost.Packer, nil)
		t.eq(s.own(me).hull.Packer, 50)
	end)

	t.test("what the river takes is gone too", function()
		local s = setup(1)
		local me = s.crew[1]
		s.enter(me)
		s.ask(me, "Packer")
		local car = s.out("Packer")
		local handle = s.Town.all()[#s.Town.all()]
		t.eq(handle.root(), car.PrimaryPart)
		s.drive(car, -370, 400)
		handle.sink()
		s.world.run(1.5)
		s.ask(me, "Bandit")
		t.eq(s.says(me), "THE RIVER HAS YOUR PACKER")
		handle.reset() -- River.luau, with nobody by it
		s.world.run(2)
		t.eq(s.out("Packer"), nil)
		t.eq(s.own(me).lost.Packer, true)
	end)

	t.test("left behind: out there it waits for its crew, in a bay it makes room", function()
		local s = setup(1)
		local me = s.crew[1]
		s.enter(me)
		s.ask(me, "Packer")
		local car = s.out("Packer")
		s.drive(car, 0, 600)
		s.stand(me, 200, 600)
		s.world.run(s.Rules.LEFT_OUTSIDE + 30)
		t.ok(s.out("Packer"), "they are at the plugs, 200 off")
		t.ok(near(car.PrimaryPart.Position.Z, 600, 1), "and Truck.luau leaves it there")
		s.stand(me, 0, 0)
		s.world.run(s.Rules.LEFT_OUTSIDE - 10)
		t.ok(s.out("Packer"))
		s.world.run(15)
		t.eq(s.out("Packer"), nil)
		s.enter(me)
		s.ask(me, "Packer")
		s.stand(me, 0, 0)
		s.world.run(s.Rules.LEFT_IN_BAY + 5)
		t.eq(s.out("Packer"), nil)
	end)

	t.test("its player leaves: it goes when nobody is in it", function()
		local s = setup(2)
		local me, friend = s.crew[1], s.crew[2]
		s.enter(me)
		s.ask(me, "Bandit")
		local car = s.out("Bandit")
		s.sit(friend, car)
		table.remove(s.world.players, 1)
		s.world.services.Players.PlayerRemoving:Fire(me)
		s.world.run(5)
		t.ok(s.out("Bandit"), "a friend drives it")
		s.getOut(friend, car)
		s.world.run(3)
		t.eq(s.out("Bandit"), nil)
	end)

	t.test("a new game and everything is as new", function()
		local s = setup(1)
		local me = s.crew[1]
		s.enter(me)
		s.ask(me, "Packer")
		s.hurt(s.out("Packer"), 60)
		s.ask(me, "Bandit")
		t.ok(s.own(me).hull.Packer)
		s.round:SetAttribute("GameEnd", "{}")
		s.round:SetAttribute("GameEnd", "")
		s.world.run(0.5)
		t.eq(s.own(me).hull.Packer, nil)
		t.eq(s.own(me).out, "")
	end)

	t.test("put away it is in nobody's way: out of the world and far from every check", function()
		local s = setup(1)
		local me = s.crew[1]
		s.enter(me)
		s.ask(me, "Packer")
		local car = s.out("Packer")
		s.ask(me, "Bandit")
		t.eq(car.Parent, nil)
		s.world.run(70)
		t.ok(car.PrimaryPart.Position.Y > 500, "and it stays there")
		t.eq(car.PrimaryPart.Anchored, true)
	end)

	t.test("on the whole server: it stands there, mends the army truck, and the days go on", function()
		local s = Server(2)
		local hall = s.services.Workspace:FindFirstChild("Garage")
		if not hall then
			return -- the place has the test lot on
		end
		local Rules = s.world.load("src/shared/GarageRules")
		local Truck = s.world.load("src/server/Truck")
		local x, z = Rules.middle(5)
		local root = Truck.root()
		s.world.load("src/server/VehicleHull").hit(root.Parent, 80)
		Truck.placeAt(CFrame.new(x, 0, z))
		s.run(Rules.MEND_SECONDS + 1)
		t.eq(root.Parent:GetAttribute("Hull"), 100)
		local me = s.crew[1]
		t.ok(me:GetAttribute("Garage"), "each player is told")
		me.Character.HumanoidRootPart.Position = Vector3.new(Rules.middle(1), 3, Rules.NORTH + 2)
		s.round.GarageAsk.OnServerEvent:Fire(me, "Take", "Packer")
		s.run(5)
		t.ok(s.until_(300, function()
			return s.round:GetAttribute("State") == "Assault"
		end))
	end)

	---------------------------------------------------------------- the list

	local function screen(own, garage)
		local world = Pretend.new(".")
		local player = world.addPlayer("P1", 1)
		world.localPlayer = player
		world.services.Players.LocalPlayer = player
		world.services.UserInputService.PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse
		world.services.GuiService.SelectedObject = nil
		local round = world.new("Folder", "Round")
		round:SetAttribute("State", "Assault")
		local s = { world = world, player = player, round = round, asked = {} }
		world.new("RemoteEvent", "GarageAsk").Parent = round
		round.GarageAsk.OnServerEvent:Connect(function(_, ...)
			table.insert(s.asked, table.concat({ ... }, " "))
		end)
		function s.tell(new)
			player:SetAttribute("Garage", serde.encode("json", new))
		end
		if own then
			player:SetAttribute("Rewards", serde.encode("json", own))
		end
		s.tell(garage or { out = "", isHere = false, hull = {}, lost = {}, now = 100 })
		local Rules = world.load("src/shared/GarageRules")
		function s.stand(x, z)
			local root = player.Character.HumanoidRootPart
			root.CFrame, root.Position = CFrame.new(x, 3, z), Vector3.new(x, 3, z)
			world.run(0.4)
		end
		s.x, s.z = Rules.middle(2)
		s.Garage = world.load("src/client/Garage")
		s.Garage.start(round)
		world.run(0.5)
		s.gui = player.PlayerGui:FindFirstChild("GarageList")
		return s
	end
	local OWN = { tier = 2, got = 40, need = 300, next = "DROVER" }

	t.test("the list: what they have, the next one, and no more", function()
		local s = screen(OWN)
		local rows = s.Garage.rows(OWN, { out = "Bandit", isHere = false, now = 45, hull = { Packer = 30 }, lost = {} })
		t.eq(#rows, 3)
		t.eq(rows[1].title, "PACKER")
		t.eq(rows[1].share, 0.3)
		t.eq(rows[2].note, "OUT THERE")
		t.eq(rows[2].share, 0.45)
		t.eq(rows[3].note, "LOCKED  40 / 300")
		t.eq(s.Garage.rows(OWN, { out = "", hull = {}, lost = { Packer = true } })[1].note, "BACK TOMORROW")
		t.eq(#s.Garage.rows({ tier = 11, got = 0, need = 0 }, nil), 10, "the roadster stands by the base")
		t.eq(#s.Garage.rows(nil, nil), 10)
	end)

	t.test("it is there in the garage and nowhere else, once for each time they come in", function()
		local s = screen(OWN)
		t.eq(s.gui.Enabled, false)
		s.stand(s.x, s.z)
		t.eq(s.gui.Enabled, true)
		s.gui:FindFirstChild("Close", true).Activated:Fire()
		t.eq(s.gui.Enabled, false)
		s.world.run(3)
		t.eq(s.gui.Enabled, false, "closed is closed")
		s.stand(0, 60)
		s.stand(s.x, s.z)
		t.eq(s.gui.Enabled, true)
		s.stand(0, 60)
		t.eq(s.gui.Enabled, false)
	end)

	t.test("a press asks for it, a locked one does not, and it closes when the vehicle is there", function()
		local s = screen(OWN)
		s.stand(s.x, s.z)
		s.gui:FindFirstChild("Drover", true).Activated:Fire()
		t.eq(#s.asked, 0)
		s.gui:FindFirstChild("Bandit", true).Activated:Fire()
		t.eq(s.asked[1], "Take Bandit")
		s.player:SetAttribute("GarageSays", serde.encode("json", { number = 1, text = "NO BAY IS FREE" }))
		s.world.run(0.3)
		local words = false
		for _, item in s.gui:GetDescendants() do
			words = words or item.Text == "NO BAY IS FREE"
		end
		t.ok(words)
		t.eq(s.gui.Enabled, true)
		s.tell({ out = "Bandit", isHere = true, hull = {}, lost = {}, now = 100 })
		s.world.run(0.3)
		t.eq(s.gui.Enabled, false)
	end)

	t.test("at the wheel it waits until you stand, and beside the driver there is none", function()
		local s = screen(OWN)
		local human = s.player.Character.Humanoid
		local seat = s.world.new("VehicleSeat", "DriverSeat")
		seat.AssemblyLinearVelocity = Vector3.new(0, 0, 20)
		human.SeatPart = seat
		s.stand(s.x, s.z)
		t.eq(s.gui.Enabled, false)
		seat.AssemblyLinearVelocity = Vector3.zero
		s.world.run(1)
		t.eq(s.gui.Enabled, true)
		seat.AssemblyLinearVelocity = Vector3.new(0, 0, 20)
		s.world.run(0.4)
		t.eq(s.gui.Enabled, false)
		local other = screen(OWN)
		other.player.Character.Humanoid.SeatPart = other.world.new("Seat", "PassengerSeat")
		other.stand(other.x, other.z)
		other.world.run(1)
		t.eq(other.gui.Enabled, false)
	end)

	t.test("a gamepad has the selection in it and lets go of it again", function()
		local s = screen(OWN)
		s.world.services.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
		s.stand(s.x, s.z)
		t.eq(s.world.services.GuiService.SelectedObject.Name, "Packer")
		s.world.services.UserInputService.InputBegan:Fire({ KeyCode = roblox.Enum.KeyCode.ButtonB })
		t.eq(s.gui.Enabled, false)
		t.eq(s.world.services.GuiService.SelectedObject, nil)
	end)
end
