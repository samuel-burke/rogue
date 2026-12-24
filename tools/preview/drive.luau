--!nocheck
-- Pictures of the driving, for rooms.py to draw. The car is driven by its own rules
-- (shared/CarRide.luau) over the real roads, and the camera is the game's
-- (client/CarCamera.luau), lens and all. So is the truck with its plain wheels and
-- doors (server/Truck.luau, client/TruckControls.luau). Dust and light are not here.
--
--   lune run tools/preview/drive /tmp/drive.json home|boost|jump|stand|truck|doors
--   python tools/preview/rooms.py -- /tmp/drive.json <out folder> <the same name>

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")
local Track = require("../../tests_pure/support/track")

local V, CF = roblox.Vector3.new, roblox.CFrame
local OUT, WHAT = process.args[1], process.args[2]
local TOP = -0.1

local world = Pretend.new(".")
for _, name in { "Props", "Car" } do
	world.useModels(name)
end
local workspace = world.services.Workspace
workspace.Gravity = 196.2
world.services.CollectionService.AddTag = function(_, item, tag)
	world.tag(item, tag)
	world.tagged = item
end
world.services.CollectionService.GetTagged = function(_, tag)
	return if world.tagged and tag == world.tagName then { world.tagged } else {}
end
world.services.PhysicsService = { RegisterCollisionGroup = function() end, CollisionGroupSetCollidable = function() end }
world.services.Players.LocalPlayer = world.addPlayer("P1", 1)
world.load("src/server/Outside").build()
local isTruck = WHAT == "truck" or WHAT == "doors"
local site = nil
if not isTruck then
	-- The trenches are cut out of blocks, and here a part does not say it is one.
	for _, item in workspace.Outside:GetDescendants() do
		if item.ClassName == "Part" and not item.Shape then
			item.Shape = roblox.Enum.PartType.Block
		end
	end
	local _, made = world.load("src/server/SortieSites").build()
	site = made[1]
end

-- What is tied to a part goes where that part goes.
local function follow(root)
	local moved = {}
	for _, item in workspace:GetDescendants() do
		local joint = item:IsA("BasePart") and item:FindFirstChildOfClass("Weld")
		if joint and joint.Part1 == item then
			moved[item] = { item.CFrame, joint.Part0.CFrame * joint.C0 }
		end
	end
	for _, item in workspace:GetDescendants() do
		local tie = item:IsA("BasePart") and item:FindFirstChildOfClass("WeldConstraint")
		local by = tie and moved[tie.Part0]
		if by then
			item.CFrame = by[2] * by[1]:Inverse() * item.CFrame
		end
	end
	for item, places in moved do
		item.CFrame = places[2]
	end
	return root
end

local shot = nil
if isTruck then
	world.tagName = "ArmyTruck"
	world.load("src/server/Truck").start()
	local truck = workspace.Truck
	local root = truck.PrimaryPart
	truck:SetAttribute("Seat1", 0)
	world.stubs["src/client/SoundSwap"] = { asset = function() return "" end }
	local camera = world.new("Camera", "Camera")
	camera.CFrame = root.CFrame
	workspace.CurrentCamera = camera
	world.load("src/client/TruckControls").start()
	if WHAT == "doors" then
		for _, name in { "DoorL", "DoorR", "Tailgate" } do
			truck:SetAttribute(name, true)
		end
		world.services.RunService.RenderStepped:Fire(1)
	else
		root.Anchored = false
		root.AssemblyLinearVelocity = root.CFrame.LookVector * 12
		root.AssemblyAngularVelocity = V(0, 0.5, 0)
		for _ = 1, 40 do
			world.services.RunService.RenderStepped:Fire(1 / 60)
		end
	end
	follow(root)
	local at = root.CFrame
	local eye, to = at * V(-13, 3.4, -15), at * V(0, 0.6, -1.5)
	if WHAT == "doors" then
		eye, to = at * V(-15, 4.4, 14), at * V(0, 1, 1)
	end
	shot = { { eye.X, eye.Y, eye.Z }, { to.X, to.Y, to.Z }, 34, 0.9, 0.9 }
else
	world.tagName = "ThrusterCar"
	local starts = {
		stand = { at = CF.lookAt(V(20, 1.5, 75), V(100, 1.5, 75)), speed = 0 },
		boost = { at = CF.lookAt(V(-30, 1.5, 75), V(100, 1.5, 75)), speed = 90 },
		home = { at = CF.lookAt(V(118, 1.5, 76), V(0, 1.5, 76)), speed = 112 },
		jump = { at = CF.lookAt(V(20, 1.5, 73), V(-100, 1.5, 73)), speed = 60 },
	}
	local from = starts[WHAT]
	local ramp = site.nearRamp
	local edge, foot = -80, -56
	local function road(x, z)
		if WHAT == "jump" and x < foot and x > edge and math.abs(z - 73) < 8 then
			return TOP + ramp.height * (foot - x) / 24, V(ramp.height, 24, 0).Unit
		elseif WHAT == "jump" and x <= edge and x > -124 then
			return nil
		end
		return TOP, V(0, 1, 0)
	end
	world.load("src/server/SortieSites").setRamp(ramp, WHAT == "jump")
	local drive = Track.new(road, { world = world, cframe = from.at, speed = from.speed })
	local car = world.load("src/server/Car").new(workspace, CF.new(0, 0, 0))
	local model = car.model
	local root = model.PrimaryPart
	local Camera = world.load("src/client/CarCamera")
	local camera = world.new("Camera", "Camera")
	camera.CFrame, camera.FieldOfView, camera.CameraType = from.at * CF.new(0, 5, 15), 70, roblox.Enum.CameraType.Custom
	workspace.CurrentCamera = camera
	workspace.Raycast = function(_, start, way)
		if way.Y >= -0.5 then
			return nil
		end
		local y, normal = road(start.X, start.Z)
		return if y then { Instance = root, Position = V(start.X, y, start.Z), Normal = normal } else nil
	end
	root.Anchored = false
	world.load("src/client/CarWheels").start()
	local function sync(dt)
		root.CFrame, root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = drive.cframe, drive.velocity, drive.spin
		world.services.RunService.RenderStepped:Fire(dt)
		Camera.step(dt, 0)
	end
	Camera.follow(model, drive.motion)
	local marks = {}
	local function run(seconds, input)
		for _ = 1, seconds * 60 do
			drive.step(input)
			sync(1 / 60)
			if math.abs(drive.velocity:Dot(drive.cframe.RightVector)) > 16 and drive.motion.isGrounded then
				table.insert(marks, drive.cframe)
			end
		end
	end
	if WHAT == "stand" then
		run(1, {})
	elseif WHAT == "boost" then
		run(0.8, { go = true, boost = true })
	elseif WHAT == "home" then
		run(0.45, { go = true })
		run(0.12, { go = true, steer = 1 })
		run(0.15, { brake = true, steer = 1 })
		run(0.42, { go = true, steer = 1 })
	else
		run(1.12, { go = true })
	end
	print(WHAT, "speed", math.round(drive.speed()), "at", drive.cframe.Position, "lens", math.round(camera.FieldOfView), "slides", math.round(math.deg(drive.motion.slip)))
	for index = 2, #marks do
		for _, x in { -3.4, 3.4 } do
			local a, b = marks[index - 1] * V(x, -1.5, 4.6), marks[index] * V(x, -1.5, 4.6)
			local p = world.new("Part", "TyreMark")
			p.Size, p.CFrame = V(0.84, 0.02, (b - a).Magnitude + 0.3), CF.lookAt((a + b) / 2, b)
			p.Color, p.Material, p.Transparency = roblox.Color3.fromRGB(26, 26, 28), roblox.Enum.Material.SmoothPlastic, 0.35
			p.Parent = workspace
		end
	end
	follow(root)
	local at, to = camera.CFrame.Position, camera.CFrame.Position + camera.CFrame.LookVector * 10
	shot = { { at.X, at.Y, at.Z }, { to.X, to.Y, to.Z }, 10.125 / math.tan(math.rad(camera.FieldOfView / 2)), 0.9, 0.9 }
end

local function rgb(color)
	return { color.R, color.G, color.B }
end
local parts = {}
for _, item in workspace:GetDescendants() do
	if item:IsA("BasePart") and (item.Transparency or 0) < 0.99 and item.Size and item.Name ~= "Barrier" then
		table.insert(parts, {
			name = item.Name,
			class = item.ClassName,
			shape = if item.Shape then item.Shape.Name else nil,
			mesh = item.MeshId,
			size = { item.Size.X, item.Size.Y, item.Size.Z },
			at = { item.CFrame:GetComponents() },
			color = rgb(item.Color or roblox.Color3.new(0.6, 0.6, 0.6)),
			material = if item.Material then item.Material.Name else "SmoothPlastic",
			clear = item.Transparency or 0,
		})
	end
end
fs.writeFile(OUT, serde.encode("json", { parts = parts, lights = {}, shots = { [WHAT] = shot } }))
print(#parts, "parts")
