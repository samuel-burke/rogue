--!nocheck
-- The army truck's wheels and doors (src/server/Truck.luau and
-- src/client/TruckControls.luau), with the real meshes of the yard truck, and as
-- it will be once its own wheels and doors are uploaded. Samuel, Dec 24: "I don't
-- know if the wheels turn on the truck." They did not.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local WHEELS = { "WheelFL", "WheelFR", "WheelML", "WheelMR", "WheelRL", "WheelRR" }

local function setup(hasOwn)
	local world = Pretend.new(".")
	world.useModels("Props")
	if not hasOwn then
		-- As if its own parts had never been uploaded.
		for _, mesh in world.files["src/server/Models/Props"]:GetChildren() do
			if string.match(mesh.Name, "^Truck%a+_") then
				mesh:Destroy()
			end
		end
	end
	if hasOwn and not world.files["src/server/Models/Props"]:FindFirstChild("TruckBody_Body") then
		local folder = world.files["src/server/Models/Props"]
		for _, name in { "TruckBody_Body", "TruckBody_Glow", "TruckWheel_Rubber", "TruckWheel_Body", "TruckDoorL_Body", "TruckDoorR_Body", "TruckTailgate_Body" } do
			local mesh = world.new("MeshPart", name)
			mesh.Size, mesh.CFrame, mesh.Color = Vector3.new(1, 3, 3), CFrame.identity, roblox.Color3.new(1, 1, 1)
			mesh.Material = roblox.Enum.Material.Metal
			mesh.Parent = folder
		end
	end
	local trucks = {}
	world.services.CollectionService.AddTag = function(_, item)
		table.insert(trucks, item)
	end
	world.services.CollectionService.GetTagged = function(_, tag)
		return if tag == "ArmyTruck" then trucks else {}
	end
	world.services.PhysicsService = { IsCollisionGroupRegistered = function() return false end, RegisterCollisionGroup = function() end, CollisionGroupSetCollidable = function() end }
	world.services.Players.LocalPlayer = world.addPlayer("P1", 1)
	world.stubs["src/client/CarCamera"] = { follow = function() end, release = function() end, bump = function() end }
	world.stubs["src/client/Breaking"] = { ahead = function() return 1 end }
	world.stubs["src/client/Foley"] = { at = function() end }
	world.stubs["src/client/Cinema"] = { shake = function() end }
	world.stubs["src/client/SoundSwap"] = { asset = function() return "" end }
	world.load("src/server/Truck").start()
	local truck = trucks[1]
	local camera = world.new("Camera", "Camera")
	camera.CFrame = truck.PrimaryPart.CFrame
	world.services.Workspace.CurrentCamera = camera
	world.load("src/client/TruckControls").start()
	local s = { world = world, truck = truck, root = truck.PrimaryPart }
	function s.roll(speed, yaw, seconds)
		s.root.Anchored = false
		s.root.AssemblyLinearVelocity = s.root.CFrame.LookVector * speed
		s.root.AssemblyAngularVelocity = Vector3.new(0, yaw, 0)
		for _ = 1, seconds * 60 do
			world.services.RunService.RenderStepped:Fire(1 / 60)
		end
	end
	function s.hub(name)
		return truck[name].Joint.C0
	end
	return s
end

local function angle(a, b)
	return math.acos(math.clamp(a:Dot(b), -1, 1))
end

-- Once the truck of its own is there (ROGUE_MODELS), nothing plain is put on any more.
local function isUploaded()
	local world = Pretend.new(".")
	world.useModels("Props")
	return world.files["src/server/Models/Props"]:FindFirstChild("TruckBody_Body") ~= nil
end

return function(t)
	for _, hasOwn in if isUploaded() then { true } else { false, true } do
		local how = if hasOwn then "its own wheels" else "plain wheels on the yard truck"

		t.test(`{how}: all six roll, and only the front pair steers`, function()
			local s = setup(hasOwn)
			local before = {}
			for _, name in WHEELS do
				before[name] = s.hub(name)
			end
			-- An eighth of a turn, straight on.
			s.roll(1.5 * math.pi / 4, 0, 1)
			for _, name in WHEELS do
				local now = s.hub(name)
				t.ok(math.abs(angle(now.UpVector, before[name].UpVector) - math.pi / 4) < 0.05, `{name} did not roll: {angle(now.UpVector, before[name].UpVector)}`)
				t.ok(now.UpVector.Z < -0.5, `{name} rolls backwards`)
				t.ok(angle(now.RightVector, before[name].RightVector) < 0.02, `{name} steers on a straight road`)
			end
			s.roll(12, 0.5, 1)
			for _, name in WHEELS do
				local steered = angle(s.hub(name).RightVector, before[name].RightVector)
				if string.sub(name, 6, 6) == "F" then
					t.ok(steered > 0.25, `{name} does not steer`)
				else
					t.ok(steered < 0.02, `{name} steers`)
				end
			end
		end)

		t.test(`{how}: the doors open and shut`, function()
			local s = setup(hasOwn)
			local rest = {}
			for _, name in { "DoorL", "DoorR", "Tailgate" } do
				rest[name] = s.hub(name)
				s.truck:SetAttribute(name, true)
			end
			local function shown()
				local count = 0
				for _, item in s.truck:GetDescendants() do
					if item:GetAttribute("Shown") and item.Transparency < 1 then
						count += 1
					end
				end
				return count
			end
			t.eq(shown(), 0, "the drawn doors are all there is while they are shut")
			s.roll(0, 0, 1)
			for name, at in rest do
				t.ok(angle(s.hub(name).LookVector, at.LookVector) > 1, `{name} stays shut`)
			end
			t.eq(shown() > 0, not hasOwn)
			t.ok((s.hub("DoorL") * Vector3.new(0, 0, 3)).X < -4, "outward")
			t.ok((s.hub("DoorR") * Vector3.new(0, 0, 3)).X > 4, "outward")
			t.ok((s.hub("Tailgate") * Vector3.new(0, 1, 0)).Z > 9, "down, behind it")
			for name in rest do
				s.truck:SetAttribute(name, false)
			end
			s.roll(0, 0, 1)
			for name, at in rest do
				t.ok(angle(s.hub(name).LookVector, at.LookVector) < 0.01, `{name} stays open`)
			end
			t.eq(shown(), 0)
		end)
	end

	t.test("the drawn tyres are gone from under the plain ones, and the hubs are covered", function()
		if isUploaded() then
			return
		end
		local s = setup(false)
		for _, item in s.truck:GetDescendants() do
			t.ok(item.Name ~= "Rubber", "the old tyres still stand there")
		end
		local rims = 0
		for _, item in s.truck:GetDescendants() do
			if item.Name == "Rim" then
				rims += 1
				local at = s.root.CFrame:PointToObjectSpace(item.CFrame.Position)
				t.ok(math.abs(at.X) + item.Size.X / 2 > 3.2 + 0.56, "the hub of the body shows")
			end
		end
		t.eq(rims, 6)
		local own = setup(true)
		for _, item in own.truck:GetDescendants() do
			t.ok(item.Name ~= "Lug" and item.Name ~= "Plate", "plain parts on the real one")
		end
	end)

	t.test("in the river: it goes down, lets its driver out at the surface, and stands on the road again", function()
		local world = Pretend.new(".")
		world.useModels("Props")
		local made
		world.services.CollectionService.AddTag = function(_, item)
			made = item
		end
		world.services.PhysicsService = { IsCollisionGroupRegistered = function() return false end, RegisterCollisionGroup = function() end, CollisionGroupSetCollidable = function() end }
		local player = world.addPlayer("P1", 1)
		world.services.Players.GetPlayerFromCharacter = function()
			return player
		end
		local character = player.Character
		character.Parent = world.services.Workspace
		local body, humanoid = character.HumanoidRootPart, character.Humanoid
		humanoid.JumpPower, humanoid.JumpHeight = 50, 5
		humanoid.SetStateEnabled = function() end
		character.PivotTo = function(_, to)
			body.CFrame = to
		end
		local Truck = world.load("src/server/Truck")
		Truck.start()
		local root = made.PrimaryPart
		root.CanSetNetworkOwnership = function()
			return true
		end
		root.GetNetworkOwner = function()
			return root.Owner
		end
		root.SetNetworkOwner = function(_, owner)
			root.Owner = owner
		end
		local seat
		for _, item in made:GetDescendants() do
			if item:IsA("Seat") or item:IsA("VehicleSeat") then
				seat = seat or item
				item.Sit = function(_, who)
					item.Occupant, who.SeatPart, who.Sit = who, item, true
					local weld = world.new("Weld", "SeatWeld")
					weld.Parent = item
					local destroy = weld.Destroy
					weld.Destroy = function(self)
						weld.Destroy = nil
						destroy(self)
						item.Occupant, who.SeatPart = nil, nil
					end
				end
			end
		end
		world.run(0.1)
		seat:Sit(humanoid)
		world.run(0.2)
		t.eq(#Truck.getSeated(), 1)
		root.CanCollide = true -- as Roblox has it by itself
		root.CFrame = CFrame.new(-370, -5, 73)
		Truck.sink()
		t.eq(Truck.isSunk(), true)
		t.eq(made:GetAttribute("Sunk"), true)
		world.run(1.8)
		t.eq(#Truck.getSeated(), 1)
		world.run(0.6)
		t.eq(#Truck.getSeated(), 0)
		local at = body.CFrame.Position
		t.ok(math.abs(at.Y + 8) < 1.5 and at.X > -392 and at.X < -348, `{at}`)
		Truck.placeAt(CFrame.lookAt(Vector3.new(-260, -0.1, 73), Vector3.new(-300, -0.1, 73)))
		t.eq(Truck.isSunk(), false)
		t.eq(made:GetAttribute("Sunk"), nil)
		t.ok((root.CFrame.Position - Vector3.new(-260, 2.3, 73)).Magnitude < 0.1, `{root.CFrame.Position}`)
		t.ok(root.CFrame.LookVector.X < -0.99)
		t.eq(root.CanCollide, true)
		t.eq(root.Anchored, true)
	end)
end
