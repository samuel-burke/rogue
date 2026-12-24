--!strict
-- The open ground past the base: a road loop, ramps, the launch mount and
-- tower for the rocket, and the tower that catches the upper ship.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local BrokenRoad = require(script.Parent.BrokenRoad)
local Props = require(script.Parent.Props)

local GROUND_TOP = -0.1
local ROAD_WIDTH = 22

local GROUND = Color3.fromRGB(150, 160, 160)
local ROAD = Color3.fromRGB(74, 76, 80)
local PAINT = Color3.fromRGB(150, 150, 135)
local STEEL = Color3.fromRGB(120, 128, 138)
local DARK = Color3.fromRGB(58, 64, 72)
local LAMP = Color3.fromRGB(206, 228, 255)
local RED = Color3.fromRGB(190, 45, 35)

local LaunchSite = {}

-- Top of the launch mount. The bottom of the rocket's engines sits here.
-- Turned so the steel side of the ship, not the black one, faces the base.
LaunchSite.Pad = CFrame.new(0, 8, 340) * CFrame.Angles(0, math.pi, 0)
-- Foot of the tower. Rocket.luau expects it 25 studs to the pad's left.
LaunchSite.Tower = CFrame.new(25, GROUND_TOP, 340) * CFrame.Angles(0, math.pi, 0)
-- Ground under the spot where the upper ship is caught.
LaunchSite.Landing = CFrame.new(90, GROUND_TOP, 370) * CFrame.Angles(0, math.pi, 0)
-- Foot of the catch tower. Rocket.luau expects it 25 studs to its left.
LaunchSite.CatchTower = CFrame.new(115, GROUND_TOP, 370) * CFrame.Angles(0, math.pi, 0)
-- Facing into the site, away from the base.
LaunchSite.CarStart = CFrame.new(0, 0, 130) * CFrame.Angles(0, math.pi, 0)

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- Flat paint: never bumps a wheel or catches a ray.
local function paint(parent: Instance, name: string, width: number, depth: number, x: number, z: number, lift: number, color: Color3): Part
	local p = part(parent, name, Vector3.new(width, 0.1, depth), CFrame.new(x, GROUND_TOP - 0.05 + lift, z), color)
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	return p
end

local function glow(p: BasePart, range: number, brightness: number, color: Color3)
	p.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	light.Shadows = false
	light.Parent = p
end

local function buildGround(site: Model)
	local ground = part(site, "Ground", Vector3.new(440, 2, 320), CFrame.new(0, GROUND_TOP - 1, 270), GROUND)
	ground.Material = Enum.Material.Ground
	site.PrimaryPart = ground

	-- West, east and far edges. The near edge (z = 110) stays open for the
	-- road from the base.
	local barriers = {
		{ Vector3.new(2, 80, 320), Vector3.new(-221, 40, 270) },
		{ Vector3.new(2, 80, 320), Vector3.new(221, 40, 270) },
		{ Vector3.new(444, 80, 2), Vector3.new(0, 40, 431) },
	}
	if Config.WideMap then
		ground.Color = Color3.fromRGB(74, 86, 68) -- as the ground it joins (Outside.luau)
		ground.Material = Enum.Material.Grass
		barriers = {} -- the land goes on past all three
	end
	for _, info in barriers do
		local wall = part(site, "Barrier", info[1], CFrame.new(info[2]), DARK)
		wall.Transparency = 1
	end
end

local function buildRoad(site: Model)
	-- The loop's centre line runs from x -170 to 170 and z 175 to 405.
	local width = 340 + ROAD_WIDTH
	paint(site, "Road", width, ROAD_WIDTH, 0, 175, 0.02, ROAD).Material = Enum.Material.Asphalt
	paint(site, "Road", width, ROAD_WIDTH, 0, 405, 0.02, ROAD).Material = Enum.Material.Asphalt
	paint(site, "Road", ROAD_WIDTH, 230 - ROAD_WIDTH, -170, 290, 0.02, ROAD).Material = Enum.Material.Asphalt
	paint(site, "Road", ROAD_WIDTH, 230 - ROAD_WIDTH, 170, 290, 0.02, ROAD).Material = Enum.Material.Asphalt
	-- From the near edge to the loop.
	paint(site, "Road", ROAD_WIDTH, 54, 0, 137, 0.02, ROAD).Material = Enum.Material.Asphalt

	for x = -140, 140, 70 do
		paint(site, "Dash", 14, 0.8, x, 175, 0.04, PAINT)
		paint(site, "Dash", 14, 0.8, x, 405, 0.04, PAINT)
	end
	for z = 230, 350, 60 do
		paint(site, "Dash", 0.8, 14, -170, z, 0.04, PAINT)
		paint(site, "Dash", 0.8, 14, 170, z, 0.04, PAINT)
	end
end

-- A wedge that rises toward its local +Z.
local function ramp(site: Model, x: number, z: number, turn: number, width: number, height: number, length: number)
	local w = Instance.new("WedgePart")
	w.Name = "Ramp"
	w.Anchored = true
	w.Size = Vector3.new(width, height, length)
	w.CFrame = CFrame.new(x, GROUND_TOP + height / 2, z) * CFrame.Angles(0, turn, 0)
	w.Color = STEEL
	w.Material = Enum.Material.DiamondPlate
	w.CastShadow = false
	w.Parent = site

	-- What the car drives on. What is seen is the same steel ramp as at the gaps in the
	-- road, with two small lamps to find it by in the dark.
	w.Transparency = 1
	BrokenRoad.ramp(site, w.CFrame, width, height, length)
end

local function buildRamps(site: Model)
	-- A pair facing each other, for a jump either way.
	ramp(site, -115, 245, math.rad(90), 18, 6, 24)
	ramp(site, -45, 245, math.rad(-90), 18, 6, 24)
	-- A bigger one that launches toward the far side.
	ramp(site, 130, 250, 0, 18, 9, 32)
end

local function buildMount(site: Model)
	local x, z = LaunchSite.Pad.X, LaunchSite.Pad.Z
	local top = LaunchSite.Pad.Y

	paint(site, "BlastPlate", 40, 40, x, z, 0.03, DARK)
	-- A square ring on four legs, open in the middle under the engines.
	for _, dx in { -8.25, 8.25 } do
		for _, dz in { -8.25, 8.25 } do
			part(site, "MountLeg", Vector3.new(3.5, top - 1.5 - GROUND_TOP, 3.5), CFrame.new(x + dx, (top - 1.5 + GROUND_TOP) / 2, z + dz), STEEL)
		end
	end
	for _, side in { -8.25, 8.25 } do
		part(site, "MountBeam", Vector3.new(20, 1.5, 3.5), CFrame.new(x, top - 0.75, z + side), DARK)
		part(site, "MountBeam", Vector3.new(3.5, 1.5, 13), CFrame.new(x + side, top - 0.75, z), DARK)
	end

	local circle = part(site, "LandingCircle", Vector3.new(0.1, 34, 34), LaunchSite.Landing * CFrame.Angles(0, 0, math.rad(90)), ROAD)
	circle.Shape = Enum.PartType.Cylinder
	circle.CanCollide = false
	circle.CanQuery = false
	circle.CFrame += Vector3.new(0, 0.01, 0)
	for _, dz in { -18, 18 } do
		local lamp = part(site, "LandingLamp", Vector3.new(1, 0.4, 1), LaunchSite.Landing * CFrame.new(18, 0.2, dz), LAMP)
		lamp.CanCollide = false
		glow(lamp, 24, 0.8, LAMP)
	end
end

-- One lattice mesh, with a plain block at its foot to bump into.
local function buildTower(site: Model, foot: CFrame, lamps: { number })
	local source = script.Parent.Models.Rocket.TowerFrame
	local frame = source:Clone()
	-- The mesh is placed from the pad: 25 studs east of the tower and 8 up.
	frame.CFrame = foot * CFrame.new(25, 8, 0) * source.CFrame
	frame.Parent = site
	local block = part(site, "TowerFoot", Vector3.new(15, 30, 14), foot * CFrame.new(0, 15, 0), DARK)
	block.Transparency = 1

	for _, level in lamps do
		local lamp = part(site, "TowerLamp", Vector3.new(0.6, 0.6, 1.6), foot * CFrame.new(8, level, 6), LAMP)
		glow(lamp, 40, 1.2, LAMP)
	end
	local beacon = part(site, "TowerBeacon", Vector3.new(1.4, 1.4, 1.4), foot * CFrame.new(0, 243, 0), RED)
	beacon.Material = Enum.Material.Neon
end

-- Lights the rocket from the ground up, so it stands out from far away.
local function buildFloodlights(site: Model)
	local target = LaunchSite.Pad.Position + Vector3.new(0, 70, 0)
	for _, offset in { Vector3.new(-26, 0, -30), Vector3.new(14, 0, -34), Vector3.new(-24, 0, 30) } do
		local foot = Vector3.new(LaunchSite.Pad.X, 1, LaunchSite.Pad.Z) + offset
		local lamp = part(site, "Floodlight", Vector3.new(4, 2.4, 1), CFrame.lookAt(foot, target), LAMP)
		lamp.Material = Enum.Material.Neon
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Angle = 60
		light.Range = 60
		light.Brightness = 3
		light.Color = LAMP
		light.Shadows = false
		light.Parent = lamp
	end
	-- The ship is far above the reach of those, so it has its own.
	for _, info in {
		{ Vector3.new(-34, 132, -34), 135 },
		{ Vector3.new(-34, 172, -30), 172 },
		{ Vector3.new(34, 150, -36), 150 },
		{ Vector3.new(-30, 150, 36), 150 },
	} do
		local at = LaunchSite.Pad.Position + info[1] :: Vector3
		local aim = LaunchSite.Pad.Position + Vector3.new(0, info[2] :: number, 0)
		local holder = part(site, "ShipLight", Vector3.new(0.4, 0.4, 0.4), CFrame.lookAt(at, aim), DARK)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Angle = 80
		light.Range = 60
		light.Brightness = 3
		light.Color = LAMP
		light.Shadows = false
		light.Parent = holder
	end
end

local function buildLamps(site: Model)
	local spots = {
		Vector3.new(-192, 0, 160),
		Vector3.new(0, 0, 424),
		Vector3.new(192, 0, 160),
		Vector3.new(-192, 0, 422),
		Vector3.new(192, 0, 422),
		Vector3.new(-48, 0, 312),
	}
	for _, spot in spots do
		local post = part(site, "LampPost", Vector3.new(0.8, 18, 0.8), CFrame.new(spot + Vector3.new(0, 9, 0)), DARK)
		local head: BasePart = part(site, "LampHead", Vector3.new(2.4, 0.6, 2.4), CFrame.new(spot + Vector3.new(0, 18.3, 0)), LAMP)
		-- Over the middle of the ground, and taller than the road's.
		local at = CFrame.lookAlong(spot, Vector3.new(-spot.X, 0, 291 - spot.Z))
		local prop = Props.stand("RoadLamp", site, at, { post, head }, LAMP)
		Props.stretch(prop, at, Vector3.one * 18 / 14)
		head = Props.layer(prop, "Glow") or head
		glow(head, 48, 0.9, LAMP)
	end
end

function LaunchSite.build(): Model
	local site = Instance.new("Model")
	site.Name = "LaunchSite"
	site.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	buildGround(site)
	buildRoad(site)
	buildRamps(site)
	buildMount(site)
	-- The launch walkway is at height 166 and the catch walkway at 62.
	buildTower(site, LaunchSite.Tower, { 40, 110, 172 })
	buildTower(site, LaunchSite.CatchTower, { 68 })
	buildLamps(site)
	buildFloodlights(site)
	site.Parent = Workspace
	return site
end

return LaunchSite
