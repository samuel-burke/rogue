--!nocheck
-- Getting in and out of the thruster car, in the pretend Roblox: the server's
-- side (server/Car.luau), which prompt a client shows, GET OUT at speed
-- (client/CarControls.luau), and the simple doors (client/CarDoors.luau). How it
-- drives, looks and answers to a real thumb needs Studio and a phone.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local fs = require("@lune/fs")
local Pretend = require("./support/roblox")

local Vector3, CFrame, Color3 = roblox.Vector3, roblox.CFrame, roblox.Color3
local START = CFrame.new(18, 0, 56)

-- The model's own parts, as Rojo would build them.
local function carModels(world, isBaked)
	local folder = world.new("Folder", "Models")
	local car = world.new("Folder", "Car")
	car.Parent = folder
	for _, item in serde.decode("json", fs.readFile("src/server/Models/Car.model.json")).Children do
		local part = world.new("MeshPart", item.Name)
		local at, size, color = item.Properties.CFrame.CFrame, item.Properties.Size, item.Properties.Color
		part.Size = Vector3.new(table.unpack(size))
		part.Color = Color3.new(table.unpack(color))
		part.CFrame = CFrame.new(table.unpack(at.position))
		part.Clone = function()
			local copy = world.new("MeshPart", item.Name)
			copy.Size, copy.Color, copy.CFrame = part.Size, part.Color, part.CFrame
			return copy
		end
		part.Parent = car
	end
	-- The file has only the wheels since the new shell is there (tools/make_models.py). The
	-- car without a shell is still what Car.luau falls back on.
	for _, name in { "Body", "Glass" } do
		if not car:FindFirstChild(name) then
			local part = world.new("MeshPart", name)
			part.Size, part.Color, part.CFrame = Vector3.new(7, 3, 15), Color3.new(1, 1, 1), CFrame.new()
			part.Clone = function()
				local copy = world.new("MeshPart", name)
				copy.Size, copy.Color, copy.CFrame = part.Size, part.Color, part.CFrame
				return copy
			end
			part.Parent = car
		end
	end
	if isBaked then
		-- One mesh a wheel, and a shell with real doors, each with a baked surface.
		car:ClearAllChildren()
		local shell = world.new("Folder", "CarShell")
		shell.Parent = folder
		local function mesh(name, parent, at)
			local part = world.new("MeshPart", name)
			part.Size, part.CFrame, part.Color = Vector3.new(1, 2.6, 2.6), CFrame.new(at), Color3.new(1, 1, 1)
			world.new("SurfaceAppearance", "SurfaceAppearance").Parent = part
			part.Parent = parent
		end
		for name, at in { WheelFL = Vector3.new(-3, 0, -5), WheelFR = Vector3.new(3, 0, -5), WheelRL = Vector3.new(-3, 0, 5), WheelRR = Vector3.new(3, 0, 5) } do
			mesh(name, car, at)
		end
		for _, name in { "CarShell_Body", "CarShell_Glass", "CarDoorL_Body", "CarDoorR_Body" } do
			mesh(name, shell, Vector3.zero)
		end
	end
	return folder
end

-- What the pretend one lacks, on the instances themselves.
local function setup(options)
	local world = Pretend.new(".")
	local s = { world = world, wobbly = 0 }
	world.places["src/server/Models"] = carModels(world, options and options.isBaked)
	local players = world.services.Players
	players.GetPlayerFromCharacter = function(_, character)
		for _, player in world.players do
			if player.Character == character then
				return player
			end
		end
		return nil
	end
	local tags = {}
	world.services.CollectionService.AddTag = function(_, inst, tag)
		tags[tag] = tags[tag] or {}
		table.insert(tags[tag], inst)
	end
	world.services.CollectionService.GetTagged = function(_, tag)
		return table.clone(tags[tag] or {})
	end

	local function person(name, id, at)
		local player = world.addPlayer(name, id)
		s.dress(player, at)
		return player
	end
	function s.dress(player, at)
		local character = player.Character
		character.Parent = world.services.Workspace
		local root, humanoid = character.HumanoidRootPart, character.Humanoid
		root.Position = nil
		root.CFrame = CFrame.new(at)
		humanoid.JumpPower, humanoid.JumpHeight = 50, 5
		humanoid.SetStateEnabled = function() end
		humanoid.ChangeState = function() end
		character.PivotTo = function(_, goal)
			root.CFrame = goal
			s.moved = (s.moved or 0) + 1
		end
	end
	-- A new body, as after dying.
	function s.respawn(player, at)
		player.Character:Destroy()
		local character = world.new("Model", "Character")
		local humanoid = world.new("Humanoid", "Humanoid")
		humanoid.Health = 100
		humanoid.Parent = character
		world.new("Part", "HumanoidRootPart").Parent = character
		player.Character = character
		s.dress(player, at)
	end

	s.one = person("P1", 1, Vector3.new(12, 3, 56))
	if options and options.two then
		s.two = person("P2", 2, Vector3.new(24, 3, 56))
	end
	players.LocalPlayer = s.one
	world.localPlayer = s.one

	s.car = world.load("src/server/Car").new(world.services.Workspace, START)
	s.model = s.car.model
	s.root = s.model.PrimaryPart
	s.root.CanSetNetworkOwnership = function()
		return true
	end
	s.root.GetNetworkOwner = function()
		return s.root.Owner
	end
	s.root.SetNetworkOwner = function(_, owner)
		s.root.Owner = owner
	end
	s.driver, s.passenger = s.model.DriverSeat, s.model.PassengerSeat
	for _, seat in { s.driver, s.passenger } do
		-- A seat holds whoever its weld holds.
		seat.Sit = function(_, humanoid)
			if s.wobbly > 0 then
				s.wobbly -= 1
				return
			end
			assert(not seat.Occupant, "somebody is in it")
			seat.Occupant, humanoid.SeatPart, humanoid.Sit = humanoid, seat, true
			local weld = world.new("Weld", "SeatWeld")
			weld.Parent = seat
			local destroy = weld.Destroy
			weld.Destroy = function(self)
				weld.Destroy = nil
				destroy(self)
				seat.Occupant, humanoid.SeatPart = nil, nil
			end
		end
	end
	local wayIn = s.root.WayIn
	function s.tap(player, name)
		wayIn[name].Triggered:Fire(player)
	end
	function s.out(player)
		s.model.Remote.OnServerEvent:Fire(player, "Exit")
	end
	function s.isIn(player, seat)
		return seat.Occupant == player.Character.Humanoid and s.model:GetAttribute(if seat == s.driver then "DriverId" else "PassengerId") == player.UserId
	end
	s.world.run(0.1)
	return s
end

local function isEmpty(t, s, message)
	t.eq(s.driver.Occupant, nil, message)
	t.eq(s.model:GetAttribute("DriverId"), 0, message)
end

return function(t)
	t.test("in by the wheel and out again, as often as you like", function()
		local s = setup()
		for turn = 1, 3 do
			s.tap(s.one, "Drive")
			t.eq(s.model:GetAttribute("DoorL"), true, "the door answers at once")
			s.world.run(0.5)
			t.ok(s.isIn(s.one, s.driver), `turn {turn}`)
			t.eq(s.root.Anchored, false, "it can drive")
			t.eq(s.root.Owner, s.one)
			s.out(s.one)
			s.world.run(1)
			isEmpty(t, s, `out, turn {turn}`)
			t.eq(s.one.Character.Humanoid.JumpHeight, 5, "can jump again")
			local way = s.one.Character.HumanoidRootPart.CFrame.Position - s.root.CFrame.Position
			t.ok(math.abs(way.X) >= 5, "beside the car")
			t.eq(s.root.Anchored, true, "parked")
			s.world.run(1)
			t.eq(s.model:GetAttribute("DoorL"), false, "shut again")
		end
	end)

	t.test("the other side: the passenger's seat, and the wheel when that is taken", function()
		local s = setup({ two = true })
		s.tap(s.one, "Ride")
		t.eq(s.model:GetAttribute("DoorR"), true)
		s.world.run(0.5)
		t.ok(s.isIn(s.one, s.passenger))
		s.tap(s.two, "Ride")
		s.world.run(0.5)
		t.ok(s.isIn(s.two, s.driver), "the other seat is free")
		s.out(s.one)
		s.world.run(1)
		t.eq(s.passenger.Occupant, nil)
		t.eq(s.model:GetAttribute("PassengerId"), 0)
		t.ok(s.isIn(s.two, s.driver), "the driver stays")
	end)

	t.test("both at the same moment: one drives, one rides", function()
		local s = setup({ two = true })
		s.tap(s.one, "Drive")
		s.tap(s.two, "Drive")
		s.world.run(1.5)
		t.eq(#s.car:getSeated(), 2)
	end)

	t.test("the seat lets go the first two times: it tries again", function()
		local s = setup()
		s.wobbly = 2
		s.tap(s.one, "Drive")
		s.world.run(0.2)
		isEmpty(t, s)
		s.world.run(1)
		t.ok(s.isIn(s.one, s.driver))
	end)

	t.test("never takes: it gives up, and the next tap works", function()
		local s = setup()
		s.wobbly = 100
		s.tap(s.one, "Drive")
		s.tap(s.one, "Drive")
		s.world.run(3)
		isEmpty(t, s)
		s.wobbly = 0
		s.tap(s.one, "Drive")
		s.world.run(0.5)
		t.ok(s.isIn(s.one, s.driver))
	end)

	t.test("tapping it over and over puts nobody in twice", function()
		local s = setup()
		for _ = 1, 6 do
			s.tap(s.one, "Drive")
			s.world.run(0.05)
		end
		s.world.run(1)
		t.ok(s.isIn(s.one, s.driver))
		t.ok(s.moved <= 2, `moved {s.moved} times`)
	end)

	t.test("dead at the wheel: the seat is free at once, also for the others", function()
		local s = setup({ two = true })
		s.tap(s.one, "Drive")
		s.world.run(0.5)
		s.one.Character.Humanoid.Health = 0
		s.world.run(0.1)
		isEmpty(t, s, "the dead do not drive")
		s.tap(s.two, "Drive")
		s.world.run(0.5)
		t.ok(s.isIn(s.two, s.driver))
		s.out(s.two)
		s.world.run(1)
		s.respawn(s.one, Vector3.new(12, 3, 56))
		s.tap(s.one, "Drive")
		s.world.run(0.5)
		t.ok(s.isIn(s.one, s.driver), "back from the dead")
	end)

	t.test("reset while seated, and while getting in", function()
		local s = setup()
		s.tap(s.one, "Drive")
		s.world.run(0.5)
		s.car:reset()
		s.world.run(1)
		isEmpty(t, s)
		t.eq(s.one.Character.Humanoid.JumpHeight, 5)
		s.tap(s.one, "Drive")
		s.world.run(0.05)
		s.car:reset()
		s.world.run(1)
		isEmpty(t, s, "it left without them")
		s.tap(s.one, "Drive")
		s.world.run(0.5)
		t.ok(s.isIn(s.one, s.driver))
	end)

	t.test("GET OUT: not at speed, but tilted and slow is fine, and so is a little up", function()
		local s = setup()
		s.tap(s.one, "Drive")
		s.world.run(0.5)
		s.root.AssemblyLinearVelocity = Vector3.new(0, 0, -60)
		s.out(s.one)
		s.world.run(0.5)
		t.ok(s.isIn(s.one, s.driver), "at 60")
		s.root.AssemblyLinearVelocity = Vector3.new(0, 0, -3)
		s.root.CFrame = CFrame.new(18, 3.5, 40) * CFrame.Angles(0.6, 0, 0)
		s.out(s.one)
		s.world.run(0.3)
		isEmpty(t, s)
	end)

	t.test("nobody jumps into a car that drives by", function()
		local s = setup({ two = true })
		s.tap(s.one, "Drive")
		s.world.run(0.5)
		s.root.AssemblyLinearVelocity = Vector3.new(0, 0, -40)
		s.tap(s.two, "Ride")
		s.world.run(0.5)
		t.eq(s.passenger.Occupant, nil)
	end)

	t.test("in the river: it goes down, everybody is up at the surface in 2 seconds, and it drives again", function()
		local s = setup({ two = true })
		s.tap(s.one, "Drive")
		s.tap(s.two, "Ride")
		s.world.run(1)
		t.eq(#s.car:getSeated(), 2)
		s.root.CanCollide = true -- as Roblox has it by itself
		s.root.CFrame = CFrame.new(-370, -6, 73) * CFrame.Angles(0, 1.5, 0)
		s.root.AssemblyLinearVelocity = Vector3.new(-50, -20, 0)
		s.car:sink()
		s.car:sink() -- twice is once
		t.eq(s.model:GetAttribute("Sunk"), true)
		t.eq(s.root.CanCollide, false)
		local function hold()
			local found = {}
			for _, item in s.root:GetChildren() do
				if item.ClassName == "AlignPosition" and item.RigidityEnabled and item.Attachment0 and item.Attachment0.Name == "Sinking" then
					table.insert(found, item)
				end
			end
			t.eq(#found, 1)
			return found[1].Position
		end
		-- Out before that, whoever wants to.
		s.world.run(0.8)
		s.out(s.two)
		s.world.run(0.3)
		t.eq(s.passenger.Occupant, nil)
		t.ok(s.isIn(s.one, s.driver))
		t.eq(s.root.Owner, nil, "the server has it")
		s.world.run(1.4)
		isEmpty(t, s, "still in it")
		for _, player in { s.one, s.two } do
			local at = player.Character.HumanoidRootPart.CFrame.Position
			t.ok(math.abs(at.Y + 8) < 1.5, `at the surface: {at}`)
			t.ok(at.X > -392 and at.X < -348 and math.abs(at.Z - 73) < 20, `in the water beside it: {at}`)
		end
		s.tap(s.one, "Drive")
		s.world.run(0.8)
		isEmpty(t, s, "nobody gets in down there")
		s.world.run(2)
		local at = hold()
		t.ok(at.Y < -13 and at.X > -384 and at.X < -356, `{at}`)
		s.car:placeAt(CFrame.new(-260, 0, 73))
		t.eq(s.car:isSunk(), false)
		t.eq(s.model:GetAttribute("Sunk"), nil)
		t.eq(s.root.CanCollide, true)
		t.eq(s.root:FindFirstChild("Sinking"), nil)
		s.world.run(1)
		s.one.Character.HumanoidRootPart.CFrame = s.root.CFrame * CFrame.new(-5, 1, 0)
		s.tap(s.one, "Drive")
		s.world.run(0.6)
		t.ok(s.isIn(s.one, s.driver))
		-- And a new round fetches it out of there.
		s.car:sink()
		s.car:reset()
		t.eq(s.car:isSunk(), false)
		t.eq(s.root.CanCollide, true)
	end)

	-- THE CLIENT ----------------------------------------------------------------------

	local function client(options)
		local s = setup(options)
		s.world.services.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
		s.sent = {}
		s.model.Remote.FireServer = function(_, message, value)
			table.insert(s.sent, message)
			s.model.Remote.OnServerEvent:Fire(s.one, message, value)
		end
		s.jolts = 0
		local function jolt()
			s.jolts += 1
		end
		s.world.stubs["src/client/Cinema"] = { shake = jolt, kick = jolt }
		s.world.stubs["src/client/Foley"] = { at = function() end }
		s.world.load("src/client/CarControls").start()
		s.down = {}
		for _, context in s.world.services.ReplicatedStorage:GetChildren() do
			for _, action in context:GetChildren() do
				action.GetState = function()
					return s.down[action.Name] == true
				end
			end
		end
		function s.push(name)
			s.world.services.ReplicatedStorage.CarDriving[name].Pressed:Fire()
		end
		function s.stand(x, z)
			s.one.Character.HumanoidRootPart.CFrame = s.root.CFrame * CFrame.new(x, 1.4, z)
			s.world.run(0.1)
			local shown = {}
			for _, name in { "Drive", "Ride" } do
				if s.root.WayIn[name].Enabled then
					table.insert(shown, name)
				end
			end
			return table.concat(shown, " ")
		end
		return s
	end

	t.test("one prompt, within reach from every side", function()
		local s = client()
		for _, spot in { { -4.6, 0 }, { 4.6, 0 }, { 0, 8.8 }, { -3, 8.8 }, { 4.6, 5 }, { -4.6, -5 }, { 0, -9.5 } } do
			t.eq(s.stand(spot[1], spot[2]), "Drive", `alone at {spot[1]}, {spot[2]}`)
			local gap = (s.one.Character.HumanoidRootPart.CFrame.Position - (s.root.CFrame * s.root.WayIn.Position)).Magnitude
			t.ok(gap < s.root.WayIn.Drive.MaxActivationDistance, `{gap} away at {spot[1]}, {spot[2]}`)
		end
		s = client({ two = true })
		t.eq(s.stand(-4.6, 0), "Drive")
		t.eq(s.stand(4.6, 0), "Ride")
		t.eq(s.stand(1.2, 8.8), "Ride", "it does not flicker in the middle")
		t.eq(s.stand(-1, 8.8), "Drive")
		s.tap(s.two, "Drive")
		s.world.run(0.5)
		t.eq(s.stand(-4.6, 0), "Ride", "the wheel is taken")
		s.root.AssemblyLinearVelocity = Vector3.new(0, 0, -50)
		t.eq(s.stand(-4.6, 0), "", "it drives by")
	end)

	t.test("the prompt comes back: after getting out, a death, a reset", function()
		local s = client()
		local function rideAnd(leave, message)
			t.eq(s.stand(-4.6, 0), "Drive", message)
			s.tap(s.one, "Drive")
			s.world.run(0.5)
			t.ok(s.isIn(s.one, s.driver), message)
			t.eq(s.one:GetAttribute("InCar"), true)
			t.eq(s.root.WayIn.Drive.Enabled, false, "none while aboard")
			leave()
			s.world.run(1)
			t.eq(s.one:GetAttribute("InCar"), nil, message)
			t.eq(s.world.services.GuiService.TouchControlsEnabled, true, "the thumb stick is back")
		end
		rideAnd(function()
			s.push("Exit")
		end, "got out")
		rideAnd(function()
			s.one.Character.Humanoid.Health = 0
			s.world.run(0.2)
			s.respawn(s.one, Vector3.new(0, 3, 0))
		end, "died")
		rideAnd(function()
			s.car:reset()
		end, "reset")
		t.eq(s.stand(-4.6, 0), "Drive")
	end)

	t.test("GET OUT at full speed brakes, then lets you out", function()
		local s = client()
		s.world.services.Workspace.Gravity = 0
		s.world.services.Workspace.Raycast = function(_, from)
			return { Instance = s.root, Position = Vector3.new(from.X, 0, from.Z), Distance = from.Y }
		end
		s.tap(s.one, "Drive")
		s.world.run(0.5)
		local function speed()
			return s.root.AssemblyLinearVelocity.Magnitude
		end
		-- What the engine would do with it.
		local function drive(seconds)
			for _ = 1, seconds * 60 do
				s.world.services.RunService.PreSimulation:Fire(1 / 60)
				s.world.run(1 / 60, 1 / 60)
			end
		end
		s.down.Gas = true
		s.push("Gas")
		drive(1.5)
		t.ok(speed() > 100, `only {speed()}`)
		s.push("Exit")
		drive(0.3)
		t.ok(speed() < 90, "it does not brake")
		t.ok(s.isIn(s.one, s.driver), "not at speed")
		-- Changed their mind.
		s.push("Gas")
		drive(0.8)
		t.ok(speed() > 100, "it still brakes")
		s.push("Exit")
		s.push("Exit") -- a second tap takes nothing back
		drive(1.2)
		isEmpty(t, s, "still at the wheel")
		t.eq(s.one:GetAttribute("InCar"), nil)
	end)

	-- THE DOORS -----------------------------------------------------------------------

	t.test("the baked car: its wheels turn, each one mesh, and it goes black as it is hurt", function()
		local s = setup({ isBaked = true })
		local camera = s.world.new("Camera", "Camera")
		camera.CFrame = CFrame.new(18, 8, 70)
		s.world.services.Workspace.CurrentCamera = camera
		t.eq(s.model:GetAttribute("DoorPieces"), 1)
		t.eq(s.model:GetAttribute("WheelPieces"), 1)
		s.world.load("src/client/CarWheels").start()
		s.world.load("src/client/CarFx").start()
		local function wait(seconds)
			for _ = 1, seconds * 60 do
				s.world.services.RunService.RenderStepped:Fire(1 / 60)
			end
		end
		local rest = s.model.WheelRR:FindFirstChildOfClass("Weld").C0
		s.root.Anchored = false
		s.root.AssemblyLinearVelocity = s.root.CFrame.LookVector * 20
		s.root.AssemblyAngularVelocity = Vector3.zero
		wait(0.1)
		t.ok((s.model.WheelRR:FindFirstChildOfClass("Weld").C0.UpVector - rest.UpVector).Magnitude > 0.1, "it stands still")
		local skin = s.model.Body:FindFirstChildOfClass("SurfaceAppearance")
		t.eq(skin.Color, nil, "dark already")
		s.model:SetAttribute("Hull", 0)
		wait(0.1)
		local dark = skin.Color
		t.ok(dark.R < 0.5, "as good as new")
		t.ok(s.model.DoorL_Body:FindFirstChildOfClass("SurfaceAppearance").Color.R < 0.5, "a white door on a black car")
		s.model:SetAttribute("Hull", 100)
		wait(0.1)
		t.ok(skin.Color.R > 0.99, "mended")
	end)

	t.test("simple doors: not there when shut, up when open, and shut again", function()
		local s = setup()
		s.world.stubs["src/client/Foley"] = { at = function() end }
		local camera = s.world.new("Camera", "Camera")
		camera.CFrame = CFrame.new(18, 8, 70)
		s.world.services.Workspace.CurrentCamera = camera
		s.world.load("src/client/CarDoors").start()
		local function pieces(prefix)
			local list = {}
			for _, part in s.model:GetChildren() do
				if string.sub(part.Name, 1, #prefix) == prefix and part:IsA("BasePart") or part.Name == prefix then
					table.insert(list, part)
				end
			end
			return list
		end
		s.world.run(0.2)
		t.eq(s.model:GetAttribute("DoorPieces"), 5)
		for _, part in s.model:GetChildren() do
			if part.GetAttribute and part:GetAttribute("Shown") then
				t.eq(part.Transparency, 1, `{part.Name} shows while shut`)
			end
		end
		s.tap(s.one, "Drive")
		s.world.run(0.8)
		local plate = pieces("DoorL_Plate")[1]
		t.eq(plate.Transparency, 0)
		local joint = plate:FindFirstChildOfClass("Weld")
		t.ok(joint.C0.Position.Y > 1.5, `the door did not go up: {joint.C0.Position}`)
		t.eq(pieces("DoorR_Plate")[1].Transparency, 1, "the other side stays shut")
		-- All of it moves together, and nothing else does.
		local turned = 0
		for _, part in s.model:GetChildren() do
			local own = part:FindFirstChildOfClass("Weld")
			if own and (own.C0.Position - s.root.CFrame:ToObjectSpace(part.CFrame).Position).Magnitude > 0.1 then
				turned += 1
				t.eq(string.sub(part.Name, 1, 6), "DoorL_", part.Name)
			end
		end
		t.eq(turned, 5)
		s.world.run(2)
		t.eq(plate.Transparency, 1)
		t.ok((joint.C0.Position - s.root.CFrame:ToObjectSpace(plate.CFrame).Position).Magnitude < 0.01, "back in its place")
	end)
end
