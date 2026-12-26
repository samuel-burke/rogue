--!strict
-- The land past the barriers: hills, rocks, pines, power pylons and a city on
-- the horizon (mountains round it with the wide map), with a glow behind it. None of it can be reached, so nothing here collides, is hit by
-- rays or casts shadows. Built from Parts with a fixed seed, so it is the same
-- every time.

-- With Config.WideMap the reachable ground is larger (shared/MapPlan.luau), the hills
-- are real terrain (Land.luau), and only the far things are made here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Props = require(script.Parent.Props)

local LAND = Color3.fromRGB(70, 78, 88)
local HILL = Color3.fromRGB(62, 76, 92)
local ROCK = Color3.fromRGB(80, 82, 84)
local PINE = Color3.fromRGB(32, 46, 42)
local CABLE = Color3.fromRGB(48, 54, 66)
local CITY = Color3.fromRGB(42, 50, 72)
local WARM = Color3.fromRGB(255, 205, 130)
local COOL = Color3.fromRGB(170, 205, 240)
local RED = Color3.fromRGB(190, 45, 35)
local HORIZON = Color3.fromRGB(150, 182, 230)

-- The outer land sits a little under the drive area's ground.
local LAND_TOP = -0.6

-- The city rings this point. Lower the radius if the haze hides it.
local CITY_X, CITY_Z = 80, 185
local CITY_RADIUS = 660
-- The band of light behind the city.
local GLOW_RADIUS, GLOW_HEIGHT, GLOW_SIDES = 790, 260, 18
if Config.WideMap then
	CITY_X, CITY_Z = -30, 205
	GLOW_RADIUS, GLOW_HEIGHT = 1560, 560
end

-- With the wide map there are mountains all round instead, and one city far down the
-- valley the main street points at. Each ring is a row of hill caps close enough to
-- have no gaps: how far out, how many, how wide and how high.
local RIDGES = {
	{ radius = 1060, count = 24, wide = { 230, 300 }, high = { 74, 128 }, color = Color3.fromRGB(44, 58, 56) },
	{ radius = 1330, count = 20, wide = { 320, 420 }, high = { 130, 215 }, color = Color3.fromRGB(56, 70, 78) },
}
local CITY_WAY = math.rad(183) -- from the middle, where the city is
local CITY_AWAY = 1000
local MASONRY = {
	Color3.fromRGB(62, 66, 74),
	Color3.fromRGB(74, 72, 70),
	Color3.fromRGB(50, 58, 70),
	Color3.fromRGB(84, 80, 76),
}

-- Each hill is the cap of a buried ball: centre, footprint radius and height.
-- Every footprint stops short of the ground a player can reach.
local HILLS = {
	{ x = -200, z = -230, radius = 130, height = 34 },
	{ x = 40, z = -260, radius = 150, height = 26 },
	{ x = 300, z = -220, radius = 120, height = 30 },
	{ x = 520, z = -170, radius = 130, height = 40 },
	{ x = -390, z = -20, radius = 130, height = 30 },
	{ x = -400, z = 230, radius = 140, height = 44 },
	{ x = -370, z = 450, radius = 120, height = 32 },
	{ x = -160, z = 590, radius = 130, height = 36 },
	{ x = 90, z = 620, radius = 150, height = 28 },
	{ x = 330, z = 540, radius = 120, height = 34 },
	{ x = 520, z = 80, radius = 110, height = 26 },
	{ x = 420, z = 300, radius = 140, height = 42 },
	{ x = 300, z = 200, radius = 60, height = 14 },
	{ x = 560, z = 470, radius = 140, height = 38 },
}

-- Where trees and rocks go: along each edge of the reachable ground, pushed
-- outward by between `near` and `far` studs.
local EDGES = {
	{ from = Vector3.new(-220, 0, -62), to = Vector3.new(380, 0, -62), out = Vector3.new(0, 0, -1), near = 8, far = 20, pines = 10, rocks = 4 },
	{ from = Vector3.new(-222, 0, -60), to = Vector3.new(-222, 0, 430), out = Vector3.new(-1, 0, 0), near = 10, far = 70, pines = 9, rocks = 4 },
	{ from = Vector3.new(-220, 0, 432), to = Vector3.new(220, 0, 432), out = Vector3.new(0, 0, 1), near = 10, far = 80, pines = 8, rocks = 3 },
	{ from = Vector3.new(222, 0, 130), to = Vector3.new(222, 0, 430), out = Vector3.new(1, 0, 0), near = 10, far = 90, pines = 6, rocks = 2 },
	{ from = Vector3.new(382, 0, -50), to = Vector3.new(382, 0, 100), out = Vector3.new(1, 0, 0), near = 8, far = 40, pines = 3, rocks = 1 },
}

if Config.WideMap then
	local b = MapPlan.BOUNDS
	local west, east, north, south = b.x0, b.x1, b.z0, b.z1
	EDGES = {
		{ from = Vector3.new(west, 0, north), to = Vector3.new(east, 0, north), out = Vector3.new(0, 0, -1), near = 6, far = 90, pines = 46, rocks = 8 },
		{ from = Vector3.new(west, 0, south), to = Vector3.new(east, 0, south), out = Vector3.new(0, 0, 1), near = 6, far = 90, pines = 46, rocks = 8 },
		{ from = Vector3.new(west, 0, north), to = Vector3.new(west, 0, south), out = Vector3.new(-1, 0, 0), near = 6, far = 80, pines = 46, rocks = 10 },
		{ from = Vector3.new(east, 0, north), to = Vector3.new(east, 0, south), out = Vector3.new(1, 0, 0), near = 6, far = 80, pines = 46, rocks = 10 },
	}
end

local World = {}

-- What lies far off is drawn round a country that is this much longer to the south, by half.
local LONGER = if Config.WideMap then (MapPlan.BOUNDS.z1 - MapPlan.SOUTH) / 2 else 0

local function setUp(p: BasePart, parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3)
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
end

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	setUp(p, parent, name, size, cframe, color)
	return p
end

-- A thin square bar from one point to another.
local function bar(parent: Instance, name: string, from: Vector3, to: Vector3, width: number, color: Color3)
	local size = Vector3.new(width, width, (to - from).Magnitude)
	part(parent, name, size, CFrame.lookAt((from + to) / 2, to), color)
end

-- Height of the land at a point outside the reachable ground.
local function landHeight(x: number, z: number): number
	if Config.WideMap then
		return math.max(LAND_TOP, MapPlan.height(x, z) - 0.5)
	end
	local top = LAND_TOP
	for _, hill in HILLS do
		local ball = (hill.radius ^ 2 + hill.height ^ 2) / (2 * hill.height)
		local away = (x - hill.x) ^ 2 + (z - hill.z) ^ 2
		if away < hill.radius ^ 2 then
			top = math.max(top, LAND_TOP + hill.height - ball + math.sqrt(ball ^ 2 - away))
		end
	end
	return top
end

local function buildLand(world: Instance)
	-- Four sheets around the drive area and the launch site.
	local sheets = {
		{ -920, 1080, -860, -60 },
		{ -920, 1080, 430, 1230 },
		{ -920, -220, -60, 430 },
		{ 380, 1080, -60, 110 },
		{ 220, 1080, 110, 430 },
	}
	if Config.WideMap then
		local b = MapPlan.BOUNDS
		sheets = {
			{ -1050, 990, -1050, b.z0 },
			{ -1050, 990, b.z1, b.z1 + 900 },
			{ -1050, b.x0, b.z0, b.z1 },
			{ b.x1, 990, b.z0, b.z1 },
		}
	end
	for _, s in sheets do
		local x0, x1, z0, z1 = s[1], s[2], s[3], s[4]
		part(world, "Land", Vector3.new(x1 - x0, 4, z1 - z0), CFrame.new((x0 + x1) / 2, LAND_TOP - 2, (z0 + z1) / 2), LAND)
	end
	for _, hill in if Config.WideMap then {} else HILLS do
		local ball = (hill.radius ^ 2 + hill.height ^ 2) / (2 * hill.height)
		local centre = Vector3.new(hill.x, LAND_TOP + hill.height - ball, hill.z)
		local p = part(world, "Hill", Vector3.one * ball * 2, CFrame.new(centre), HILL)
		p.Shape = Enum.PartType.Ball
	end
end

-- Two or three pyramids, each with its point stood up over the middle (as in
-- Country.luau), so it is a ragged tree and no flat board from wherever you look. Some are bare and dead once the models are there.
local function pine(world: Instance, x: number, z: number, height: number)
	local at = CFrame.new(x, landHeight(x, z) - 1, z) * CFrame.Angles(0, x + z, 0)
	-- From the place, so the trees and rocks after this one stay where they were.
	local pick = math.abs(math.sin(x * 12.9 + z * 78.2))
	local model = if pick < 0.08 then "DeadTree" elseif pick < 0.45 then "PineB" else "PineTree"
	if Config.WideMap and Props.has(model) then
		local prop = Props.place(model, world, at)
		Props.stretch(prop, at, Vector3.one * height / 26)
		for _, mesh in if prop then prop:GetChildren() else {} do
			(mesh :: BasePart).CastShadow = false
		end
		return
	end
	local tiers = if Config.WideMap and pick > 0.4 then 3 else 2
	for tier = 1, tiers do
		local low = (tier - 1) / tiers * 0.86 + 0.04
		local wide = height * (0.36 + pick * 0.08) * (1 - low) ^ 0.8
		local tall = if tier == tiers then height * (1 - low) else height / tiers * 1.7
		local high = math.sqrt(math.max(tall ^ 2 - wide ^ 2 / 2, 1))
		local way = Vector3.new(wide / 2, high, -wide / 2)
		local lean = CFrame.fromAxisAngle(way:Cross(Vector3.yAxis).Unit, math.acos(high / way.Magnitude) * (0.5 + 0.5 * (tier / tiers) ^ 1.5))
		local p = Instance.new("CornerWedgePart")
		setUp(p, world, "Pine", Vector3.new(wide, high, wide), at * CFrame.new(0, height * low, 0) * CFrame.Angles(0, tier * 2.2 + pick * 3, 0) * lean * CFrame.new(0, high / 2, 0), PINE)
		p.Material = Enum.Material.LeafyGrass
	end
end

local function buildPinesAndRocks(world: Instance)
	local random = Random.new(41)
	for _, edge in EDGES do
		local function spot(index: number, count: number): Vector3
			local along = (index - 1 + random:NextNumber(0.15, 0.85)) / count
			return edge.from:Lerp(edge.to, along) + edge.out * random:NextNumber(edge.near, edge.far)
		end
		for index = 1, edge.pines do
			local at = spot(index, edge.pines)
			pine(world, at.X, at.Z, random:NextNumber(16, 32))
		end
		for index = 1, edge.rocks do
			local at = spot(index, edge.rocks)
			local size = Vector3.new(random:NextNumber(6, 14), random:NextNumber(4, 9), random:NextNumber(5, 12))
			local turn = CFrame.Angles(random:NextNumber(-0.4, 0.4), random:NextNumber(0, 6.28), random:NextNumber(-0.4, 0.4))
			local middle = CFrame.new(at.X, landHeight(at.X, at.Z) + size.Y * 0.2, at.Z) * turn
			-- The model is 6 by 4 by 5, on the ground under its middle.
			local foot = middle * CFrame.new(0, -size.Y / 2, 0)
			local prop = Props.place("Boulder", world, foot)
			Props.stretch(prop, foot, size / Vector3.new(6, 4, 5))
			if not prop then
				-- Two broken slabs in each other, so no side is a square.
				local rock = part(world, "Rock", size * Vector3.new(0.9, 0.8, 0.8), middle, ROCK)
				rock.Material = Enum.Material.Slate
				local other = Instance.new("CornerWedgePart")
				setUp(other, world, "Rock", size * Vector3.new(1, 1.15, 1.1), middle * CFrame.Angles(0.35, 0.9, 0.25), ROCK)
				other.Material = Enum.Material.Slate
			end
		end
	end
end

-- A line of pylons north of the fence, from the plant to the base.
local function buildPylons(world: Instance)
	local z, reach = -94, 7
	local xs = { 330, 240, 150, 60, -30 }
	local function hook(x: number): number
		return landHeight(x, z) - 0.5 + 31.5
	end
	for _, x in xs do
		-- Its arms lie across the line.
		local at = CFrame.new(x, landHeight(x, z) - 0.5, z) * CFrame.Angles(0, math.pi / 2, 0)
		local tower = Props.place("Pylon", world, at, RED)
		for _, mesh in if tower then tower:GetChildren() else {} do
			(mesh :: BasePart).CastShadow = false
		end
	end

	for _, side in { -reach, reach } do
		local function arm(x: number): Vector3
			return Vector3.new(x, hook(x), z + side)
		end
		for index = 1, #xs - 1 do
			bar(world, "Cable", arm(xs[index]), arm(xs[index + 1]), 0.3, CABLE)
		end
		-- Down to the turbine hall and to the yard behind the base.
		bar(world, "Cable", arm(xs[1]), Vector3.new(336 + side / 3, 14.5, -24.5), 0.3, CABLE)
		bar(world, "Cable", arm(xs[#xs]), Vector3.new(20 + side / 2, 7.5, -46), 0.3, CABLE)
	end
end

local function buildCity(world: Instance)
	local random = Random.new(7)
	for index = 0, 35 do
		local angle = index / 36 * math.pi * 2
		local radius = CITY_RADIUS + random:NextNumber(-30, 50)
		local width, height = random:NextNumber(80, 125), random:NextNumber(55, 120)
		if index % 5 == 0 then
			height += 60
		end
		local x, z = CITY_X + math.cos(angle) * radius, CITY_Z + LONGER + math.sin(angle) * (radius + LONGER)
		local middle = CFrame.lookAt(Vector3.new(x, height / 2, z), Vector3.new(CITY_X, height / 2, CITY_Z))
		part(world, "Tower", Vector3.new(width, height, 24), middle, CITY)

		-- Lit floors on the face that looks at the base.
		for floor = 1, (if index % 2 == 0 then 2 else 1) do
			local offset = CFrame.new(random:NextNumber(-0.3, 0.3) * width, random:NextNumber(-0.1, 0.4) * height, -12.4)
			local size = Vector3.new(random:NextNumber(10, 26), 2.6, 0.4)
			local color = if (index + floor) % 3 == 0 then COOL else WARM
			local window = part(world, "Window", size, middle * offset, color)
			window.Material = Enum.Material.Neon
		end
	end
end

local function buildRidges(world: Instance)
	local random = Random.new(23)
	for _, ring in RIDGES do
		for index = 1, ring.count do
			local angle = (index + random:NextNumber(-0.25, 0.25)) / ring.count * math.pi * 2
			local radius = random:NextNumber(ring.wide[1], ring.wide[2])
			local height = random:NextNumber(ring.high[1], ring.high[2])
			-- Lower where the city is, so it stands in a gap.
			local x, z = CITY_X + math.cos(angle) * ring.radius, CITY_Z + LONGER + math.sin(angle) * (ring.radius + LONGER)
			local way = math.atan2(z - CITY_Z, x - CITY_X)
			local off = math.abs(math.atan2(math.sin(way - CITY_WAY), math.cos(way - CITY_WAY)))
			height *= math.clamp(off / 0.6, 0.3, 1)
			local ball = (radius ^ 2 + height ^ 2) / (2 * height)
			-- A part can be 2048 long at most.
			ball = math.min(ball, 1000)
			-- Never onto the ground that can be reached: out from the middle until it is clear.
			local b = MapPlan.BOUNDS
			for _ = 1, 40 do
				local dx, dz = math.max(b.x0 - x, x - b.x1, 0), math.max(b.z0 - z, z - b.z1, 0)
				if math.sqrt(dx * dx + dz * dz) > radius + 12 then
					break
				end
				x, z = CITY_X + (x - CITY_X) * 1.01, CITY_Z + LONGER + (z - CITY_Z - LONGER) * 1.01
			end
			local p = part(world, "Ridge", Vector3.one * ball * 2, CFrame.new(x, LAND_TOP + height - ball, z), ring.color)
			p.Shape = Enum.PartType.Ball
			p.Material = Enum.Material.Grass
		end
	end
end

-- A small city a long way off: every building its own width, height and stone, most
-- of them stepped, tallest in the middle. A few windows are lit, on the side we see.
local function buildSkyline(world: Instance)
	local random = Random.new(12)
	local middle = Vector3.new(CITY_X + math.cos(CITY_WAY) * CITY_AWAY, 0, CITY_Z + math.sin(CITY_WAY) * CITY_AWAY)
	local facing = CFrame.lookAt(middle, Vector3.new(CITY_X, 0, CITY_Z))
	for index = 1, 30 do
		local across = (index - 15.5) * 15 + random:NextNumber(-6, 6)
		local near = math.exp(-(across / 95) ^ 2)
		local width = random:NextNumber(15, 30)
		local height = 26 + near * random:NextNumber(30, 118) + random:NextNumber(0, 16)
		local stone = MASONRY[random:NextInteger(1, #MASONRY)]
		local at = facing * CFrame.new(across, 0, random:NextNumber(-40, 40)) * CFrame.Angles(0, random:NextNumber(-0.25, 0.25), 0)
		local low = if height > 70 then height * random:NextNumber(0.55, 0.8) else height
		part(world, "Tower", Vector3.new(width, low, width), at * CFrame.new(0, low / 2, 0), stone)
		if low < height then
			local slim = width * random:NextNumber(0.55, 0.78)
			part(world, "Tower", Vector3.new(slim, height - low, slim), at * CFrame.new(0, (low + height) / 2, 0), stone)
		end
		-- What stands on a roof: a lift house, or a mast with a red lamp on the tall ones.
		part(world, "Tower", Vector3.new(width * 0.3, 5, 5), at * CFrame.new(width * 0.1, height + 2.5, 0), stone)
		if height > 120 then
			part(world, "Mast", Vector3.new(0.8, 26, 0.8), at * CFrame.new(0, height + 13, 0), CABLE)
			local lamp = part(world, "MastLamp", Vector3.one * 2.2, at * CFrame.new(0, height + 26, 0), RED)
			lamp.Material = Enum.Material.Neon
		end
		for _ = 1, 3 + math.floor(near * 6) do
			local floor = random:NextInteger(3, math.floor(low / 6)) * 6 - 2
			local wide = random:NextNumber(1.6, 5)
			local spot = CFrame.new(random:NextNumber(-0.4, 0.4) * (width - wide), floor, -width / 2 - 0.2)
			local window = part(world, "Window", Vector3.new(wide, 1.8, 0.4), at * spot, if random:NextNumber() < 0.7 then WARM else COOL)
			window.Material = Enum.Material.Neon
		end
	end
end

-- A ring of unseen panels, each carrying a gradient that is brightest at the
-- ground and fades out upward.
local function buildHorizon(world: Instance)
	local width = 2 * (GLOW_RADIUS + LONGER) * math.tan(math.pi / GLOW_SIDES)
	local centre = Vector3.new(CITY_X, GLOW_HEIGHT / 2, CITY_Z + LONGER)
	for index = 1, GLOW_SIDES do
		local angle = index / GLOW_SIDES * math.pi * 2
		local position = centre + Vector3.new(math.cos(angle) * GLOW_RADIUS, 0, math.sin(angle) * (GLOW_RADIUS + LONGER))
		local panel = part(world, "Horizon", Vector3.new(width, GLOW_HEIGHT, 1), CFrame.lookAt(position, centre), HORIZON)
		panel.Transparency = 1

		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(64, 256)
		gui.LightInfluence = 0
		gui.MaxDistance = 5000
		gui.Parent = panel

		local fill = Instance.new("Frame")
		fill.BorderSizePixel = 0
		fill.BackgroundColor3 = HORIZON
		fill.Size = UDim2.fromScale(1, 1)
		fill.Parent = gui

		local fade = Instance.new("UIGradient")
		fade.Rotation = 90 -- top to bottom
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.55, 0.85),
			NumberSequenceKeypoint.new(0.85, 0.55),
			NumberSequenceKeypoint.new(1, 0.25),
		})
		fade.Parent = fill
	end
end

-- A low, broken overcast that moves, instead of the picture of a blue sky every
-- Roblox place starts with. It is lit by the sun DaySky.luau moves.
local function buildClouds()
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if not terrain or terrain:FindFirstChildOfClass("Clouds") then
		return
	end
	local clouds = Instance.new("Clouds")
	clouds.Cover = 0.64
	clouds.Density = 0.5
	clouds.Color = Color3.fromRGB(186, 192, 202)
	clouds.Parent = terrain
end

function World.build(parent: Instance)
	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = parent
	buildLand(world)
	buildPinesAndRocks(world)
	buildPylons(world)
	if Config.WideMap then
		buildRidges(world)
		buildSkyline(world)
	else
		buildCity(world)
	end
	buildHorizon(world)
	buildClouds()
end

return World
