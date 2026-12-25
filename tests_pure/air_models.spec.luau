--!nocheck
-- What flies and what shoots, in the models of assets/air: each drone wears its own, as
-- large as before for whoever shoots at it, and what moves on it moves. The models are
-- made up from parts.json here, so this does not need them to be uploaded.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local PATH = "assets/air/parts.json"
local PARTS = serde.decode("json", fs.readFile(PATH))

local function near(a, b, slack)
	return math.abs(a - b) <= (slack or 1e-3)
end

-- A world where assets/air is uploaded (or not), next to what there is already.
local function setup(hasModels)
	local world = Pretend.new(".")
	world.useModels("Props")
	local folder = world.files["src/server/Models/Props"]
	for _, mesh in folder:GetChildren() do
		if PARTS.props[string.split(mesh.Name, "_")[1]] then
			mesh:Destroy()
		end
	end
	for _, prop in if hasModels then PARTS.props else {} do
		for name, info in prop.meshes do
			local mesh = world.new("MeshPart", name)
			mesh.Size = Vector3.new(table.unpack(info.size))
			mesh.CFrame = CFrame.new(table.unpack(info.center))
			mesh.Color = roblox.Color3.fromRGB(table.unpack(info.color))
			mesh.Material = roblox.Enum.Material[info.material]
			mesh.Transparency = 0
			mesh.Parent = folder
		end
	end
	return world
end

local function named(root, name)
	local list = {}
	for _, item in root:GetDescendants() do
		if item.Name == name then
			table.insert(list, item)
		end
	end
	return list
end

return function(t)
	local Look = Pretend.new(".").load("src/shared/DroneLook")

	t.test("the numbers in DroneLook are the ones it was built with", function()
		for look, info in Look.LOOKS do
			local fit = PARTS.fit[info.prop]
			t.eq(#info.rotors, #fit, look)
			for _, rotor in info.rotors do
				local found = false
				for _, other in fit do
					found = found or (other.prop == rotor.prop and other.way == rotor.way and near(other.large, rotor.large) and (Vector3.new(table.unpack(other.at)) - rotor.at).Magnitude < 1e-3)
				end
				t.ok(found, `{look}: a rotor at {rotor.at}`)
			end
			local hinge = PARTS.props[info.prop].hinge
			t.eq(info.gun ~= nil, hinge ~= nil, look)
			if hinge then
				t.ok((Vector3.new(table.unpack(hinge.Gun)) - info.gun).Magnitude < 1e-3)
			end
		end
		local claw = Look.claw(1).Position
		t.ok(near(claw.Y, PARTS.claw.high) and near((claw * Vector3.new(1, 0, 1)).Magnitude, PARTS.claw.at))
	end)

	t.test("no mesh and no set is larger than it may be", function()
		local meshes = 0
		for name, prop in PARTS.props do
			for mesh, info in prop.meshes do
				meshes += 1
				t.ok(info.triangles < 10000, mesh)
			end
			t.ok(prop.triangles <= 5000, `{name}: {prop.triangles}`)
		end
		t.ok(meshes <= 40, `{meshes} meshes`)
	end)

	t.test("each drone is as wide as it was for a shot, and its weak spot is where it was", function()
		local old, new = setup(false), setup(true)
		for look in Look.LOOKS do
			local size = {}
			for index, world in { old, new } do
				local model, body = world.new("Model", "Drone"), world.new("Part", "Body")
				body.Size, body.CFrame, body.Parent = Vector3.new(1.3, 0.5, 1.7), CFrame.new(3, 20, -8), model
				t.ok(world.load("src/server/DroneBody").dress(model, body, look), look)
				local all = model:GetExtentsSize()
				size[index] = math.max(all.X, all.Z)
				if look == "BomberDrone" then
					local bomb = model:FindFirstChild("Bomb", true)
					t.ok(near(bomb.Position.Y - 20, -0.52, 0.01) and near(bomb.Size.Z, 1.55, 0.02) and near(bomb.Size.X, 0.596, 0.01) and near(bomb.Size.Y, 0.596, 0.01), `the bomb: {bomb.Size}`)
				end
			end
			t.ok(near(size[1], size[2], 0.06), `{look}: {size[1]} was, {size[2]} is`)
		end
	end)

	t.test("hit, its lamps are out", function()
		local world = setup(true)
		local Body = world.load("src/server/DroneBody")
		local model, body = world.new("Model", "Drone"), world.new("Part", "Body")
		body.Size, body.CFrame, body.Parent = Vector3.new(1.3, 0.5, 1.7), CFrame.new(), model
		Body.dress(model, body, "Swarm")
		t.eq(#named(model, "Claw"), 4)
		t.eq(#named(model, "Blades"), 4)
		Body.kill(model)
		t.eq(named(model, "Fuse")[1].Material, roblox.Enum.Material.SmoothPlastic)
		t.eq(named(model, "Rotor")[1].Transparency, 1)
	end)

	t.test("on the screen: rotors turn, the gun follows its line, claws close, charges fall", function()
		local world = setup(true)
		local space, store = world.services.Workspace, world.services.ReplicatedStorage
		space.CurrentCamera = { CFrame = CFrame.new(0, 5, 20) }
		local sorties, swarm = world.new("Folder", "Sorties"), world.new("Folder", "Swarm")
		swarm.Parent = sorties
		sorties.Parent = space
		world.load("src/server/Props").share({ "AirCharge" })
		local Body = world.load("src/server/DroneBody")
		local function fly(kind, at)
			local model, body = world.new("Model", "Drone"), world.new("Part", "Body")
			body.Size, body.CFrame, body.Parent = Vector3.new(1.3, 0.5, 1.7), CFrame.new(at), model
			Body.dress(model, body, kind)
			model:SetAttribute("Kind", kind)
			model.Parent = swarm
			return model, body
		end
		local gunner, frame = fly("Guns", Vector3.new(0, 10, 0))
		local magnet = fly("Swarm", Vector3.new(6, 10, 0))
		fly("Bombs", Vector3.new(-6, 17, 0))
		local function c0(model, name)
			return named(model, name)[1]:FindFirstChildOfClass("Weld").C0
		end
		local spun, held = c0(gunner, "Blades"), c0(magnet, "Claw")
		world.load("src/client/DroneFigure").start()
		for _, model in swarm:GetChildren() do
			world.tag(model, Look.TAG)
		end
		world.run(0.5, 1 / 30)
		t.ok((c0(gunner, "Blades").LookVector - spun.LookVector).Magnitude > 1e-3, "a rotor turns")
		local open = c0(magnet, "Claw")
		t.ok((open.Position - held.Position).Magnitude > 0.05, "its claws are open on the way")
		magnet:SetAttribute("Blink", 2)
		world.run(0.8, 1 / 30)
		t.ok((c0(magnet, "Claw").Position - held.Position).Magnitude < 0.02, "and shut on the car")
		-- Its line goes down to the right.
		local far, line = world.new("Attachment", "Far"), world.new("Beam", "Line")
		far.WorldPosition = Vector3.new(12, 0, -20)
		line.Attachment1, line.Enabled, line.Parent = far, true, frame
		world.run(1.2, 1 / 30)
		local look = c0(gunner, "Gun").LookVector
		t.ok(look.X > 0.3 and look.Y < -0.2, `the gun looks along its line: {look}`)

		local mark = world.new("Part", "ChargeMark")
		mark.Size, mark.CFrame, mark.Parent = Vector3.new(0.15, 20, 20), CFrame.new(-6, 0, -10), swarm
		swarm.ChildAdded:Fire(mark)
		world.run(0.3, 1 / 30)
		local falls = space:FindFirstChild("DroneFigures"):GetChildren()[1]
		t.ok(falls ~= nil, "a charge is on its way")
		local high = falls:GetPivot().Position.Y
		world.run(0.6, 1 / 30)
		t.ok(falls:GetPivot().Position.Y < high - 4, "and it falls")
		mark:Destroy()
		world.run(0.1, 1 / 30)
		t.eq(#space.DroneFigures:GetChildren(), 0)
		t.ok(store:FindFirstChild("HandModels") ~= nil)
	end)

	t.test("the guns: what runs back is a piece of its own, and the number stays free", function()
		local Kinds = Pretend.new(".").load("src/shared/ItemKinds").Kinds
		for kind, slides in { Sidearm = { "Slide", "SlideGlow" }, Shotgun = { "Pump" } } do
			local prop = PARTS.props["Air" .. kind]
			for _, name in slides do
				t.ok(prop.meshes[`Air{kind}_{name}`] ~= nil, name)
			end
			local gun = Kinds[kind].gun
			local front, back = math.huge, -math.huge
			for _, info in prop.meshes do
				front = math.min(front, info.center[3] - info.size[3] / 2)
			end
			t.ok(near(front, gun.tip.Z, 0.02), `{kind}: ends at {front}`)
			-- The part with the number is not inside it.
			local counter
			for _, piece in Kinds[kind].pieces do
				counter = if piece.name == "Counter" then piece else counter
			end
			local holder = prop.meshes[if kind == "Sidearm" then "AirSidearm_Slide" else "AirShotgun_Body"]
			back = holder.center[3] + holder.size[3] / 2
			if kind == "Sidearm" then
				t.ok(back <= counter.at.Position.Z + 0.001, `{back}`)
			end
		end
	end)

	t.test("the gun on the roof: a fork that turns, a head that tips, barrels that run back", function()
		for _, hasModels in { true, false } do
			local world = setup(hasModels)
			for _, name in { "Drones", "Sortie", "Hazards", "HuntNews" } do
				world.stubs["src/server/" .. name] = { mark = function() end, isOutAlone = function() return false end, say = function() end }
			end
			world.stubs["src/client/Foley"] = { at = function() end }
			local round, room = world.new("Folder", "Round"), world.new("Model", "CommandRoom")
			room.Parent = world.services.Workspace
			world.services.Workspace.Terrain = world.new("Terrain", "Terrain")
			world.services.Workspace.CurrentCamera = { CFrame = CFrame.new(0, 5, 60) }
			local Air = world.load("src/server/AirDefence")
			Air.setup(round, room)
			local gun = room.RoofGun
			t.eq(gun.DecorGunBase.CanCollide, true, "it can be bumped into either way")
			t.eq(gun.DecorGunBase.Transparency, if hasModels then 1 else 0)
			local barrels = named(gun.Head, if hasModels then "RoofGunBarrelProp" else "DecorGunBarrel")
			t.eq(#barrels, 2)
			world.load("src/client/AirFx").start(room, round)
			local was = gun.Yoke.PrimaryPart.CFrame.LookVector
			Air.won({ stage = "Hold" }, "AVIATION")
			world.run(0.06, 1 / 60)
			t.ok((gun.Yoke.PrimaryPart.CFrame.LookVector - was).Magnitude > 0.1, "the fork turns")
			t.ok(near(gun.Yoke.PrimaryPart.CFrame.LookVector.Y, 0), "and stays level")
			t.ok(gun.Head.PrimaryPart.CFrame.LookVector.Y > 0.2, "the head looks up")
			if hasModels then
				local block = gun.Head.PrimaryPart.CFrame
				local first, second = block:PointToObjectSpace(barrels[1]:GetChildren()[1].Position).Z, block:PointToObjectSpace(barrels[2]:GetChildren()[1].Position).Z
				t.ok(first > second + 0.1, `one barrel at a time: {first} and {second}`)
			end
		end
	end)

	t.test("the gun on a walker's shoulder takes the place of the older one", function()
		local world = setup(true)
		world.useModels("Machine")
		world.load("src/server/Props").shareMachine()
		local count = 0
		for _, folder in world.services.ReplicatedStorage:GetChildren() do
			for _, mesh in if folder.Name == "MachineModel" then folder:GetChildren() else {} do
				count += if string.sub(mesh.Name, 1, 7) == "Turret_" then 1 else 0
			end
		end
		local older = 0
		for _, mesh in world.services.ReplicatedStorage:GetChildren() do
			older += if mesh.Name == "MachineModel" then 1 else 0
		end
		t.ok(count >= 2 and older >= 1)
	end)
end
