--!strict
-- The dark Power Plant, away from the base. A landing pad on the west, a
-- walkway, then the turbine hall under the open night. Y is up and every floor
-- is at y = 0.

local Workspace = game:GetService("Workspace")
local Props = require(script.Parent.Props)

local WALL = Color3.fromRGB(92, 96, 98)
local FLOOR = Color3.fromRGB(92, 95, 98)
local METAL = Color3.fromRGB(104, 110, 116)
local BLACK = Color3.fromRGB(12, 14, 18)
local RUST = Color3.fromRGB(104, 74, 58)
local AMBER = Color3.fromRGB(255, 150, 50)
local RED = Color3.fromRGB(255, 45, 30)
local COLD = Color3.fromRGB(120, 165, 210)

-- The turbine hall.
local HALL_X0, HALL_X1, HALL_Z = 292, 340, 24
local WALL_HEIGHT = 14

local BREAKER_Z = { -15, -5, 5, 15 }
local BOXES: { { name: string, x: number, side: number } } = {
	{ name = "A", x = 304, side = -1 },
	{ name = "B", x = 324, side = -1 },
	{ name = "C", x = 304, side = 1 },
	{ name = "D", x = 324, side = 1 },
}

local breakerPositions: { Vector3 } = {}
for index, z in BREAKER_Z do
	breakerPositions[index] = Vector3.new(HALL_X1 - 4, 3, z)
end
local boxPositions: { [string]: Vector3 } = {}
for _, box in BOXES do
	boxPositions[box.name] = Vector3.new(box.x, 3, box.side * (HALL_Z - 4))
end

local PowerPlant = {
	Center = Vector3.new(300, 0, 0),
	PadPosition = Vector3.new(270, 0, 0),
	-- Where to stand a character who has just arrived.
	ArrivalPosition = Vector3.new(284, 3, 0),
	-- Where a player stands to work each thing, for the server's checks.
	BreakerPositions = breakerPositions,
	BoxPositions = boxPositions,
	UseDistance = 8,
}

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	-- Bare metal goes black under so few lamps.
	p.Material = if color == WALL or color == FLOOR then Enum.Material.Concrete else Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function glow(p: Part): Part
	p.Material = Enum.Material.Neon
	return p
end

local function pointLight(parent: Instance, range: number, brightness: number, color: Color3)
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	light.Parent = parent
end

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- A low rail to see, and a clear barrier too tall to jump.
local function rail(parent: Instance, x0: number, x1: number, z0: number, z1: number)
	local middle = Vector3.new((x0 + x1) / 2, 0, (z0 + z1) / 2)
	local length = Vector3.new(math.max(x1 - x0, 0.4), 0, math.max(z1 - z0, 0.4))
	part(parent, "Rail", length + Vector3.new(0, 0.4, 0), CFrame.new(middle + Vector3.new(0, 3, 0)), METAL)
	local barrier = part(parent, "Barrier", length + Vector3.new(0, 14, 0), CFrame.new(middle + Vector3.new(0, 7, 0)), METAL)
	barrier.Transparency = 1
	barrier.CastShadow = false
end

local function buildPadAndWalk(plant: Model)
	part(plant, "Pad", Vector3.new(20, 1, 20), CFrame.new(270, -0.5, 0), FLOOR)
	-- Marks on the pad, flush enough to walk and land on.
	for _, z in { -8, 8 } do
		local mark = glow(part(plant, "PadMark", Vector3.new(16, 0.1, 0.4), CFrame.new(270, 0, z), AMBER))
		mark.CanCollide = false
	end
	for _, z in { -10, 10 } do
		local lamp = glow(part(plant, "PadLamp", Vector3.new(0.6, 0.6, 0.6), CFrame.new(259.5, 3.4, z), AMBER))
		pointLight(lamp, 22, 1, AMBER)
	end
	-- All outside the pad, so the sky above it stays clear.
	-- The west side is open, because the road comes in there.
	rail(plant, 260, 280, -10.4, -10)
	rail(plant, 260, 280, 10, 10.4)

	part(plant, "Walkway", Vector3.new(12, 1, 8), CFrame.new(286, -0.5, 0), METAL)
	rail(plant, 280, 292, -4.4, -4)
	rail(plant, 280, 292, 4, 4.4)
	-- Closes the gap between the pad's corners and the walkway.
	rail(plant, 280, 280.4, -10.4, -4)
	rail(plant, 280, 280.4, 4, 10.4)
	for _, z in { -4, 4 } do
		local lamp = glow(part(plant, "WalkLamp", Vector3.new(10, 0.2, 0.2), CFrame.new(286, 3.3, z), COLD))
		pointLight(lamp, 12, 0.7, COLD)
	end
end

local function buildHall(plant: Model)
	local length, middle = HALL_X1 - HALL_X0, (HALL_X0 + HALL_X1) / 2
	part(plant, "Floor", Vector3.new(length, 1, HALL_Z * 2), CFrame.new(middle, -0.5, 0), FLOOR)
	for side = -1, 1, 2 do
		part(plant, "SideWall", Vector3.new(length, WALL_HEIGHT, 1), CFrame.new(middle, WALL_HEIGHT / 2, side * (HALL_Z + 0.5)), WALL)
		-- The doorway is as wide as the walkway.
		part(plant, "FrontWall", Vector3.new(1, WALL_HEIGHT, HALL_Z - 4), CFrame.new(HALL_X0 - 0.5, WALL_HEIGHT / 2, side * (HALL_Z + 4) / 2), WALL)
	end
	part(plant, "BackWall", Vector3.new(1, WALL_HEIGHT, HALL_Z * 2 + 2), CFrame.new(HALL_X1 + 0.5, WALL_HEIGHT / 2, 0), WALL)
	part(plant, "Lintel", Vector3.new(1, 4, 8), CFrame.new(HALL_X0 - 0.5, 12, 0), WALL)
	part(plant, "PlantSign", Vector3.new(0.4, 2.6, 12), CFrame.new(HALL_X0 - 1.2, 12, 0), BLACK)

	-- Two dead turbines down the middle.
	for side = -1, 1, 2 do
		local z = side * 11
		local body = part(plant, "Turbine", Vector3.new(16, 7, 7), CFrame.new(314, 4, z), METAL)
		body.Shape = Enum.PartType.Cylinder
		for _, x in { 309, 319 } do
			local band = part(plant, "Band", Vector3.new(1, 7.6, 7.6), CFrame.new(x, 4, z), RUST)
			band.Shape = Enum.PartType.Cylinder
			part(plant, "Saddle", Vector3.new(2, 1.5, 6), CFrame.new(x, 0.75, z), RUST)
		end
		part(plant, "Pipe", Vector3.new(36, 1.2, 1.2), CFrame.new(316, 11, side * 17), RUST)
		part(plant, "Riser", Vector3.new(1.2, 7, 1.2), CFrame.new(314, 10, z), RUST)
		local strip = glow(part(plant, "FloorStrip", Vector3.new(30, 0.1, 0.3), CFrame.new(316, 0, side * 5.5), RED))
		strip.CanCollide = false
	end

	-- Red lamps high on the walls, and a little cold light from above.
	for _, x in { 298, 316, 334 } do
		for side = -1, 1, 2 do
			local at = CFrame.new(x, 8.6, side * HALL_Z) * CFrame.Angles(0, if side < 0 then math.pi else 0, 0)
			local lamp = Props.place("WallLight", plant, at, RED)
			local lens = lamp and lamp:FindFirstChild("Glow")
			if lens then
				pointLight(lens, 20, 0.7, RED)
			end
		end
	end
	local high = part(plant, "SkyLamp", Vector3.new(1, 1, 1), CFrame.new(316, 20, 0), COLD)
	high.Transparency = 1
	high.CanCollide = false
	pointLight(high, 60, 1.1, COLD)
	-- White work lamps over the breakers, so the handles can be seen.
	for _, z in { -10, 10 } do
		local work = part(plant, "WorkLamp", Vector3.new(0.6, 0.3, 8), CFrame.new(HALL_X1 - 5, 13, z), Color3.fromRGB(230, 238, 245))
		work.CanCollide = false
		glow(work)
		pointLight(work, 24, 1, Color3.fromRGB(230, 238, 245))
	end

	-- Cooling stacks behind the hall.
	for _, z in { -16, 16 } do
		local stack = part(plant, "Stack", Vector3.new(44, 10, 10), CFrame.new(348, 16, z) * CFrame.Angles(0, 0, math.rad(90)), WALL)
		stack.Shape = Enum.PartType.Cylinder
		local beacon = glow(part(plant, "Beacon", Vector3.new(1.4, 1.4, 1.4), CFrame.new(348, 38.7, z), RED))
		pointLight(beacon, 30, 2, RED)
	end
end

-- What a player bumps into. The model stands in the same place.
local function unseen(p: Part): Part
	p.Transparency = 1
	p.CastShadow = false
	return p
end

-- Hands some of a prop's meshes to one unseen part, which the client moves.
local function mover(parent: Instance, name: string, at: CFrame, prop: Model?, layers: { string })
	local holder = unseen(part(parent, name, Vector3.one * 0.4, at, BLACK))
	holder.CanCollide = false
	for _, layer in layers do
		local mesh = prop and prop:FindFirstChild(layer)
		if mesh and mesh:IsA("BasePart") then
			Props.tie(mesh, holder)
		end
	end
end

-- The prop's lamp, for the client to colour.
local function lampOf(parent: Instance, prop: Model?, color: Color3, brightness: number)
	local lamp = prop and prop:FindFirstChild("Glow")
	if lamp and lamp:IsA("BasePart") then
		lamp.Name = "Lamp"
		lamp.Color = color
		lamp.Parent = parent
		pointLight(lamp, 12, brightness, color)
	end
end

local ROUND = CFrame.new(0, 0, -1) * CFrame.Angles(0, math.pi, 0)

local function buildBreaker(parent: Instance, index: number, z: number)
	local breaker = model(parent, "Breaker" .. index)
	local base = CFrame.new(HALL_X1 - 1, 0, z) * CFrame.Angles(0, math.rad(-90), 0)
	unseen(part(breaker, "Cabinet", Vector3.new(6.4, 9, 2), base * CFrame.new(0, 4.5, 0), METAL))
	part(breaker, "Screen", Vector3.new(5, 4.2, 0.3), base * CFrame.new(0, 6.5, 1.15), BLACK)
	local prop = Props.place("BreakerUnit", breaker, base * ROUND)
	mover(breaker, "Lever", base * CFrame.new(0, 2.6, 1.05), prop, { "Handle", "HandleMetal" })
	lampOf(breaker, prop, AMBER, 1.2)
end

local function buildBox(parent: Instance, name: string, x: number, side: number)
	local box = model(parent, "Box" .. name)
	-- Faces in from its side wall.
	local turn = if side < 0 then 0 else math.pi
	local base = CFrame.new(x, 0, side * (HALL_Z - 1)) * CFrame.Angles(0, turn, 0)
	unseen(part(box, "Case", Vector3.new(5.6, 4.6, 2), base * CFrame.new(0, 5.6, 0), METAL))
	part(box, "Screen", Vector3.new(4.6, 3.6, 0.3), base * CFrame.new(0, 5.6, 1.15), BLACK)
	local prop = Props.place("JunctionUnit", box, base * ROUND)
	mover(box, "Plug", base * CFrame.new(0, 1.2, 0.2), prop, { "Plug", "PlugDark", "PlugMetal", "PlugRubber" })
	lampOf(box, prop, COLD, 1)
end

-- A hand-read gauge on a post, facing whoever walks in.
local function buildHeatGauge(plant: Model)
	local gauge = model(plant, "HeatGauge")
	local base = CFrame.new(322, 0, 0) * CFrame.Angles(0, math.rad(-90), 0)
	part(gauge, "Post", Vector3.new(1, 4, 1), base * CFrame.new(0, 2, 0), RUST)
	part(gauge, "Screen", Vector3.new(6, 4, 0.5), base * CFrame.new(0, 6, 0), BLACK)
	local lamp = glow(part(gauge, "Lamp", Vector3.new(6, 0.3, 0.3), base * CFrame.new(0, 8.2, 0), AMBER))
	pointLight(lamp, 10, 0.8, AMBER)
end

function PowerPlant.build(): Model
	local plant = Instance.new("Model")
	plant.Name = "PowerPlant"
	buildPadAndWalk(plant)
	buildHall(plant)
	local breakers = folder(plant, "Breakers")
	for index, z in BREAKER_Z do
		buildBreaker(breakers, index, z)
	end
	local boxes = folder(plant, "Boxes")
	for _, box in BOXES do
		buildBox(boxes, box.name, box.x, box.side)
	end
	buildHeatGauge(plant)
	plant.Parent = Workspace
	return plant
end

return PowerPlant
