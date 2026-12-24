--!strict
-- The country around the base (Config.WideMap), from the numbers in
-- shared/MapPlan.luau: roads, the town of Hollis, two bridges, the tunnel, the three
-- hideouts, the solar field and the woods. The hills and the water are in Land.luau,
-- the trenches, ramps and lamps of a strike in SortieSites.luau.
--
-- Everything is Parts and models that are uploaded already. What is not solid cannot
-- be hit by a ray either. Few lamps are real lights: each one costs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Props = require(script.Parent.Props)

local TOP = MapPlan.TOP
local ROAD = Color3.fromRGB(104, 110, 120)
local DIRT = Color3.fromRGB(116, 104, 88)
local EDGE = Color3.fromRGB(160, 168, 174)
local LINE = Color3.fromRGB(190, 145, 70)
local CONCRETE = Color3.fromRGB(112, 116, 118)
local DARK = Color3.fromRGB(52, 56, 62)
local STEEL = Color3.fromRGB(120, 128, 138)
local RUST = Color3.fromRGB(126, 80, 58)
local OLIVE = Color3.fromRGB(88, 102, 80)
local PALE = Color3.fromRGB(196, 202, 208)
local GLASS = Color3.fromRGB(26, 32, 40)
local PANEL = Color3.fromRGB(24, 38, 70)
local TRUNK = Color3.fromRGB(72, 58, 46)
local PINE = Color3.fromRGB(44, 68, 54)
local LAMP = Color3.fromRGB(206, 228, 255)
local WARM = Color3.fromRGB(255, 205, 130)
local AMBER = Color3.fromRGB(255, 165, 70)
local RED = Color3.fromRGB(190, 45, 35)
local M = Enum.Material

local Country = {}

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Standing on the ground, or `low` above it.
local function box(parent: Instance, name: string, x: number, low: number, z: number, wide: number, tall: number, deep: number, color: Color3, material: Enum.Material?): Part
	return part(parent, name, Vector3.new(wide, tall, deep), CFrame.new(x, TOP + low + tall / 2, z), color, material)
end

local function solid(p: Part): Part
	p.CanCollide = true
	p.CanQuery = true
	return p
end

local function shaded(p: Part): Part
	p.CastShadow = true
	return solid(p)
end

local function unseen(p: Part): Part
	p.Transparency = 1
	return solid(p)
end

-- Upright and round.
local function drum(parent: Instance, name: string, x: number, low: number, z: number, wide: number, tall: number, color: Color3, material: Enum.Material?): Part
	local at = CFrame.new(x, TOP + low + tall / 2, z) * CFrame.Angles(0, 0, math.rad(90))
	local p = part(parent, name, Vector3.new(tall, wide, wide), at, color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function rod(parent: Instance, name: string, from: Vector3, to: Vector3, wide: number, color: Color3, material: Enum.Material?): Part
	local size = Vector3.new(wide, wide, (to - from).Magnitude)
	local up = if math.abs((to - from).Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
	return part(parent, name, size, CFrame.lookAt((from + to) / 2, to, up), color, material or M.Metal)
end

local function glow(p: Part, color: Color3, range: number?, brightness: number?): Part
	p.Material = M.Neon
	p.Color = color
	if range then
		local light = Instance.new("PointLight")
		light.Range = range
		light.Brightness = brightness or 1
		light.Color = color
		light.Shadows = false
		light.Parent = p
	end
	return p
end

local function ladder(parent: Instance, x: number, z: number, tall: number)
	local p = Instance.new("TrussPart")
	p.Name = "Ladder"
	p.Anchored = true
	p.CastShadow = false
	p.Size = Vector3.new(2, math.ceil(tall / 2) * 2, 2)
	p.CFrame = CFrame.new(x, TOP + p.Size.Y / 2, z)
	p.Color = STEEL
	p.Material = M.Metal
	p.Parent = parent
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function words(target: Part, face: Enum.NormalId, text: string, color: Color3, isLit: boolean)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = if isLit then 0 else 0.6
	gui.MaxDistance = 700
	gui.Parent = target
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.04, 0.08)
	label.Size = UDim2.fromScale(0.92, 0.84)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
end

-- The base's own street lamp. `toward` is the side its arm reaches out to.
local function streetLamp(parent: Instance, x: number, z: number, toward: Vector3, isLit: boolean)
	local post = solid(box(parent, "LampPost", x, 0, z, 0.6, 14, 0.6, ROAD, M.Metal))
	local head: BasePart = box(parent, "RoadLamp", x, 13.9, z, 2, 0.3, 2, DARK)
	local prop = Props.stand("RoadLamp", parent, CFrame.lookAlong(Vector3.new(x, 0, z), toward), { post, head }, if isLit then LAMP else DARK)
	head = Props.layer(prop, "Glow") or head
	if isLit then
		glow(head :: any, LAMP, 38, 1.4)
	else
		head.Material = M.SmoothPlastic
	end
end

local function floodMast(parent: Instance, x: number, z: number, degrees: number)
	local prop = Props.place("FloodlightMast", parent, CFrame.new(x, TOP, z) * CFrame.Angles(0, math.rad(degrees), 0), LAMP)
	local lamp = Props.layer(prop, "Glow")
	if lamp then
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 100
		light.Range = 50
		light.Brightness = 2.5
		light.Color = LAMP
		light.Shadows = false
		light.Parent = lamp
	end
	unseen(box(parent, "MastFoot", x, 0, z, 1.4, 26, 1.4, STEEL))
end

-- ROADS ---------------------------------------------------------------------------------

-- Everything lies a hair higher than what it crosses, so no two surfaces fight.
local function buildRoads(country: Instance)
	local roads = folder(country, "Roads")
	for index, road in MapPlan.ROADS do
		local points = MapPlan.smooth(road.points, road.bend or 0, 60)
		local color = if road.isDirt then DIRT else ROAD
		local lift = 0.02 + index * 0.008
		local along = 0
		for step = 2, #points do
			local a, b = points[step - 1], points[step]
			local from, to = Vector3.new(a.x, TOP + lift - 0.05, a.z), Vector3.new(b.x, TOP + lift - 0.05, b.z)
			local long = (to - from).Magnitude
			-- Every other piece a hair higher: the ends of two lie over each other.
			local at = CFrame.lookAt((from + to) / 2, to) * CFrame.new(0, if step % 2 == 0 then 0.006 else 0, 0)
			local isBend = long < 14
			-- A little longer in a bend, so the outside has no gaps.
			part(roads, "Road", Vector3.new(road.wide, 0.1, long + (if isBend then road.wide * 0.16 else 0)), at, color, if road.isDirt then M.Ground else M.Asphalt)
			if not road.isDirt then
				for side = -1, 1, 2 do
					part(roads, "EdgeLine", Vector3.new(0.4, 0.1, long + 0.1), at * CFrame.new(side * (road.wide / 2 - 0.8), 0.04, 0), EDGE)
				end
				-- Dashes, 8 long and 14 apart, all the way through the bends.
				local mark = (22 - along % 22) % 22
				while mark < long do
					local size = math.min(8, long - mark)
					part(roads, "RoadLine", Vector3.new(0.4, 0.1, size), at * CFrame.new(0, 0.04, long / 2 - mark - size / 2), LINE)
					mark += 22
				end
			end
			along += long
		end
	end
	-- One lamp where the ways part, and dark ones between.
	for _, info in {
		{ -134, 87, 0, -1, 1 }, { -248, 86, 0, -1, 1 }, { -196, 60, 0, 1, 0 }, { -330, 60, 0, 1, 1 }, { -278, 138, 1, 0, 0 },
		{ -126, 124, -1, 0, 0 }, { -188, 250, -1, 0, 1 }, { -192, 346, -1, 0, 1 }, { 196, 316, 0, -1, 1 }, { 364, 316, 0, -1, 0 },
		{ 524, 212, -1, 0, 1 }, { 262, 59.5, 0, 1, 1 }, { 356, 59.5, 0, 1, 0 }, { -560, 59.5, 0, 1, 1 }, { -560, 316, 0, 1, 1 },
	} do
		streetLamp(roads, info[1], info[2], Vector3.new(info[3], 0, info[4]), info[5] == 1)
	end
end

local function sign(parent: Instance, x: number, z: number, toward: Vector3, lines: { string })
	for side = -1, 1, 2 do
		local across = toward:Cross(Vector3.yAxis) * side * 4
		box(parent, "SignPost", x + across.X, 0, z + across.Z, 0.5, 6 + 1.5 * #lines, 0.5, STEEL, M.Metal)
	end
	local tall = 1.6 * #lines + 0.4
	local middle = Vector3.new(x, TOP + 6 + tall / 2, z)
	local board = part(parent, "RoadSign", Vector3.new(11, tall, 0.4), CFrame.lookAt(middle, middle + toward) * CFrame.new(0, 0, -0.4), OLIVE)
	words(board, Enum.NormalId.Front, table.concat(lines, "\n"), PALE, false)
end

local function buildSigns(country: Instance)
	local signs = folder(country, "Signs")
	sign(signs, -124, 90, Vector3.xAxis, { "< DISH STATION", "^ HOLLIS  DEPOT" })
	sign(signs, -240, 90, Vector3.xAxis, { "< MILL BRIDGE", "^ RAIL DEPOT" })
	sign(signs, -276, 196, -Vector3.zAxis, { "MILL BRIDGE >" })
	sign(signs, 146, 192, -Vector3.xAxis, { "TUNNEL >", "DAM ROAD" })
	sign(signs, -446, 230, Vector3.xAxis, { "> RAIL DEPOT", "< DISH STATION" })
end

-- THE TOWN -----------------------------------------------------------------------------------

local LOOKS: { [string]: { color: Color3, material: Enum.Material } } = {
	Shop = { color = Color3.fromRGB(138, 112, 96), material = M.Brick },
	Flats = { color = Color3.fromRGB(128, 126, 130), material = M.Concrete },
	Hotel = { color = Color3.fromRGB(150, 138, 126), material = M.Brick },
	Hall = { color = Color3.fromRGB(104, 112, 116), material = M.Metal },
	Mill = { color = Color3.fromRGB(128, 88, 72), material = M.Brick },
}
local NAMES = { "DINER", "", "PHARMACY", "HOTEL HOLLIS", "", "SCHOOL HALL", "BUS GARAGE", "", "FIRE HOUSE", "MARKET", "", "LAUNDRY", "PUMP WORKS", "", "HOLLIS MILL" }

local function buildHouse(town: Instance, house: MapPlan.House, name: string, random: Random)
	local look = LOOKS[house.look]
	local wide, deep, tall = house.wide, house.deep, house.tall
	-- Its own space: the front is at -Z, and `wide` runs along x of the map.
	local turn = CFrame.Angles(0, math.rad(-house.face), 0)
	local at = CFrame.new(house.x, TOP, house.z) * turn
	local across, back = wide, deep
	if house.face % 180 ~= 0 then
		across, back = deep, wide
	end
	local model = Instance.new("Model")
	model.Name = "House"
	model.Parent = town
	shaded(part(model, "Walls", Vector3.new(across, tall, back), at * CFrame.new(0, tall / 2, 0), look.color, look.material))
	part(model, "Roof", Vector3.new(across + 1, 1.2, back + 1), at * CFrame.new(0, tall + 0.3, 0), DARK, M.Concrete)
	part(model, "Foot", Vector3.new(across + 0.5, 1.4, back + 0.5), at * CFrame.new(0, 0.7, 0), CONCRETE, M.Concrete)
	part(model, "RoofBox", Vector3.new(5, 3, 4), at * CFrame.new(across * 0.2, tall + 2.2, back * 0.15), STEEL, M.Metal)

	-- Front and back, and the ends of the big ones.
	local floors = math.max(1, math.floor((tall - 2) / 9))
	local faces = { { 0, back / 2, across }, { 180, back / 2, across }, { 90, across / 2, back }, { 270, across / 2, back } }
	for faceIndex, info in faces do
		local side = at * CFrame.Angles(0, math.rad(info[1]), 0)
		local count = math.floor(info[3] / 7)
		for floor = 1, floors do
			for index = 1, count do
				local x = (index - (count + 1) / 2) * 6.4
				local isDoor = faceIndex == 1 and floor == 1 and index == (count + 1) // 2
				if isDoor then
					part(model, "Door", Vector3.new(4, 7.6, 0.5), side * CFrame.new(x, 3.8, -info[2]), DARK, M.Metal)
					continue
				end
				local isShop = faceIndex == 1 and floor == 1 and house.look ~= "Hall"
				local size = if isShop then Vector3.new(5.6, 5.4, 0.4) else Vector3.new(3.2, 4, 0.4)
				local pane = part(model, "HousePane", size, side * CFrame.new(x, (floor - 1) * 9 + (if isShop then 4.2 else 5.6), -info[2] - 0.02), GLASS)
				pane.Reflectance = 0.12
				-- Somebody left the light on.
				if random:NextNumber() < 0.05 then
					glow(pane, WARM)
				end
			end
		end
	end
	-- An awning over the shop front, and the ladder of iron on the flats.
	if house.look == "Shop" then
		part(model, "Awning", Vector3.new(across - 3, 0.3, 4), at * CFrame.new(0, 7.8, -back / 2 - 1.9) * CFrame.Angles(math.rad(-14), 0, 0), if random:NextNumber() < 0.5 then RUST else OLIVE, M.Fabric)
	elseif house.look == "Flats" or house.look == "Hotel" then
		for floor = 1, floors - 1 do
			local side = at * CFrame.new(across / 2 + 1.4, floor * 9 + 1.4, 0)
			part(model, "Landing", Vector3.new(2.8, 0.3, back * 0.6), side, DARK, M.DiamondPlate)
			part(model, "LandingRail", Vector3.new(0.2, 3, back * 0.6), side * CFrame.new(1.3, 1.6, 0), DARK, M.Metal).Transparency = 0.35
			part(model, "LandingStair", Vector3.new(1.6, 0.3, 11), side * CFrame.new(-0.2, -4.4, 0) * CFrame.Angles(math.rad(50), 0, 0), DARK, M.DiamondPlate)
		end
	end
	if name ~= "" then
		local isLit = name == "DINER" or name == "HOTEL HOLLIS"
		local board = part(model, "ShopSign", Vector3.new(math.min(across * 0.7, 16), 2.4, 0.4), at * CFrame.new(0, 9.2, -back / 2 - 0.6), DARK, M.Metal)
		words(board, Enum.NormalId.Front, name, if isLit then AMBER else PALE, isLit)
	end
end

-- Left at the kerb, `degrees` from facing north.
local COATS = { Color3.fromRGB(96, 104, 112), Color3.fromRGB(108, 62, 54), Color3.fromRGB(150, 152, 150), Color3.fromRGB(58, 72, 88), Color3.fromRGB(116, 108, 84) }
local function leftCar(parent: Instance, x: number, z: number, degrees: number, index: number)
	local at = CFrame.new(x, TOP, z) * CFrame.Angles(0, math.rad(-degrees), 0)
	local coat = COATS[(index - 1) % #COATS + 1]
	solid(part(parent, "CarBody", Vector3.new(6, 2.1, 13), at * CFrame.new(0, 1.9, 0), coat, M.Metal))
	solid(part(parent, "CarCabin", Vector3.new(5.2, 1.7, 6.6), at * CFrame.new(0, 3.7, 0.7), GLASS, M.Glass))
	part(parent, "CarRoof", Vector3.new(5, 0.25, 5.4), at * CFrame.new(0, 4.6, 0.8), coat, M.Metal)
	for _, dz in { -4, 4 } do
		local axle = part(parent, "CarWheel", Vector3.new(6.3, 2.2, 2.2), at * CFrame.new(0, 1.1, dz), DARK, M.SmoothPlastic)
		axle.Shape = Enum.PartType.Cylinder
	end
end

local function buildTown(country: Instance)
	local town = folder(country, "Hollis")
	local random = Random.new(12)
	for index, house in MapPlan.HOUSES do
		buildHouse(town, house, NAMES[index] or "", random)
	end
	-- Pavements either side of the main street.
	for _, info in { { -334, -276, 55, 63.4 }, { -334, -276, 82.6, 92 }, { -248, -94, 55, 63.4 }, { -248, -164, 82.6, 92 } } do
		box(town, "Pavement", (info[1] + info[2]) / 2, -0.12, (info[3] + info[4]) / 2, info[2] - info[1], 0.18, info[4] - info[3], CONCRETE, M.Concrete)
	end
	for index, info in { { -128, 58.6, 90 }, { -166, 58.2, 90 }, { -206, 58.6, 270 }, { -288, 58.4, 90 }, { -212, 88, 270 }, { -310, 87.8, 270 }, { -276.6, 120, 0 }, { -246.6, 168, 180 }, { -146, 8, 70 }, { -250, 4, 105 } } do
		leftCar(town, info[1], info[2], info[3], index)
	end
	-- Poles with sagging wires down the street, and over the crossing the one lamp that
	-- still blinks.
	local poles: { Vector3 } = {}
	for index, x in { -100, -130, -178, -222, -282, -326 } do
		solid(drum(town, "Pole", x, 0, 93.5, 0.9, 25, TRUNK, M.Wood))
		box(town, "PoleArm", x, 22.5, 93.5, 0.6, 0.6, 7, TRUNK, M.Wood)
		poles[index] = Vector3.new(x, 23.2, 93.5)
		if index > 1 then
			local before = poles[index - 1]
			local low = (before + poles[index]) / 2 - Vector3.new(0, 2, 0)
			for side = -1, 1, 2 do
				local off = Vector3.new(0, 0, side * 3)
				rod(town, "Wire", before + off, low + off, 0.15, DARK)
				rod(town, "Wire", low + off, poles[index] + off, 0.15, DARK)
			end
		end
	end
	rod(town, "Wire", Vector3.new(-276, 20, 93.5), Vector3.new(-248, 20, 54), 0.2, DARK)
	solid(drum(town, "Pole", -248, 0, 54, 0.7, 21, STEEL, M.Metal))
	local signal = box(town, "Signal", -262, 15.4, 73.7, 1.6, 4.2, 1.6, DARK, M.Metal)
	signal.CFrame *= CFrame.Angles(0, math.rad(35), 0)
	local lens = glow(part(town, "SignalLamp", Vector3.new(1, 1, 1.8), signal.CFrame, AMBER), AMBER, 28, 1.4)
	task.spawn(function()
		while lens.Parent do
			task.wait(0.9)
			local isOn = lens.Material ~= M.Neon
			lens.Material = if isOn then M.Neon else M.SmoothPlastic
			for _, light in lens:GetChildren() do
				(light :: any).Enabled = isOn
			end
		end
	end)
	-- The water tower, which can be seen from the garage.
	local tower = MapPlan.WATER_TOWER
	for _, dx in { -1, 1 } do
		for _, dz in { -1, 1 } do
			local foot = Vector3.new(tower.x + dx * 8, TOP, tower.z + dz * 8)
			solid(rod(town, "TowerLeg", foot, Vector3.new(tower.x + dx * 6, TOP + tower.tall - 14, tower.z + dz * 6), 1.2, STEEL))
		end
	end
	for _, high in { 9, 18 } do
		local reach = 8 - high / (tower.tall - 14) * 2
		for side = -1, 1, 2 do
			rod(town, "TowerBrace", Vector3.new(tower.x - reach, high, tower.z + side * reach), Vector3.new(tower.x + reach, high, tower.z + side * reach), 0.5, STEEL)
			rod(town, "TowerBrace", Vector3.new(tower.x + side * reach, high, tower.z - reach), Vector3.new(tower.x + side * reach, high, tower.z + reach), 0.5, STEEL)
		end
	end
	drum(town, "TowerPipe", tower.x, 0, tower.z, 2, tower.tall - 14, STEEL, M.Metal)
	drum(town, "TowerDeck", tower.x, tower.tall - 14.6, tower.z, tower.wide + 3, 0.6, DARK, M.Metal)
	drum(town, "TowerTank", tower.x, tower.tall - 14, tower.z, tower.wide, 14, PALE, M.Metal)
	drum(town, "TowerCap", tower.x, tower.tall, tower.z, tower.wide * 0.7, 2, STEEL, M.Metal)
	glow(box(town, "TowerLight", tower.x, tower.tall + 2, tower.z, 1, 1, 1, RED), RED, 24, 1.5)
	for _, face in { 1, -1 } do
		local name = part(town, "TowerName", Vector3.new(15, 5, 0.3), CFrame.new(tower.x, TOP + tower.tall - 7, tower.z + face * (tower.wide / 2 + 0.2)) * CFrame.Angles(0, if face > 0 then math.pi else 0, 0), PALE)
		words(name, Enum.NormalId.Front, "HOLLIS", Color3.fromRGB(70, 60, 54), false)
	end
end

-- BRIDGES AND THE TUNNEL ---------------------------------------------------------------------

local function buildMillBridge(country: Instance)
	local bridge = folder(country, "MillBridge")
	local lane = MapPlan.BRIDGES[1].lane
	local x0, x1, z0, z1 = lane.x0 - 3, lane.x1 + 3, lane.z0, lane.z1
	local z = (z0 + z1) / 2
	solid(box(bridge, "Deck", (x0 + x1) / 2, -1.5, z, x1 - x0, 1.5, z1 - z0, ROAD, M.Concrete))
	for _, x in { x0 + 16, x1 - 16 } do
		solid(box(bridge, "Pier", x, -12, z, 4, 10.5, 14, CONCRETE, M.Concrete))
	end
	-- Two steel trusses with a roof of beams: a drone that hangs on goes no higher.
	local bays, high = 6, 15
	local long = (x1 - x0) / bays
	for _, side in { z0 - 0.6, z1 + 0.6 } do
		solid(box(bridge, "Parapet", (x0 + x1) / 2, -1.5, side, x1 - x0, 5, 1, RUST, M.CorrodedMetal))
		rod(bridge, "Chord", Vector3.new(x0, high, side), Vector3.new(x1, high, side), 1.2, RUST, M.CorrodedMetal)
		for bay = 0, bays do
			local x = x0 + bay * long
			solid(rod(bridge, "Post", Vector3.new(x, 0, side), Vector3.new(x, high, side), 1, RUST, M.CorrodedMetal))
			if bay < bays then
				local isUp = bay < bays / 2
				rod(bridge, "Brace", Vector3.new(x, if isUp then 0 else high, side), Vector3.new(x + long, if isUp then high else 0, side), 0.7, RUST, M.CorrodedMetal)
			end
		end
	end
	for bay = 0, bays do
		local x = x0 + bay * long
		rod(bridge, "RoofBeam", Vector3.new(x, high, z0 - 0.6), Vector3.new(x, high, z1 + 0.6), 0.9, RUST, M.CorrodedMetal)
		if bay < bays then
			rod(bridge, "RoofBrace", Vector3.new(x, high, z0 - 0.6), Vector3.new(x + long, high, z1 + 0.6), 0.5, RUST, M.CorrodedMetal)
		end
	end
	glow(box(bridge, "BridgeLamp", (x0 + x1) / 2, high - 1.4, z, 5, 0.4, 0.8, WARM), WARM, 36, 1.2)
end

local function buildDamRoad(country: Instance)
	local dam = folder(country, "DamRoad")
	local lane = MapPlan.BRIDGES[2].lane
	local z0, z1 = lane.z0 - 3, lane.z1 + 3
	local x, z = (lane.x0 + lane.x1) / 2, (z0 + z1) / 2
	solid(box(dam, "Deck", x, -1.5, z, lane.x1 - lane.x0, 1.5, z1 - z0, ROAD, M.Concrete))
	-- The dam itself, with its gates, going down into the water.
	solid(box(dam, "DamWall", x, -12, z, 10, 10.5, z1 - z0, CONCRETE, M.Concrete))
	for _, side in { lane.x0 - 0.7, lane.x1 + 0.7 } do
		solid(box(dam, "Parapet", side, -1.5, z, 1.4, 4.7, z1 - z0, CONCRETE, M.Concrete))
		for index = 0, 4 do
			local at = z0 + 8 + index * (z1 - z0 - 16) / 4
			box(dam, "Pillar", side, -10, at, 2.4, 14, 3, STEEL, M.Concrete)
			if index % 2 == 0 then
				glow(box(dam, "DamLamp", side, 4, at, 1, 0.6, 1, AMBER), AMBER, if side < x then 26 else nil, 1)
			end
		end
	end
end

local function buildTunnel(country: Instance)
	local tunnel = folder(country, "Tunnel")
	local lane, tall = MapPlan.TUNNEL.lane, MapPlan.TUNNEL.tall
	local x, z = (lane.x0 + lane.x1) / 2, (lane.z0 + lane.z1) / 2
	local long, wide = lane.x1 - lane.x0, lane.z1 - lane.z0
	for _, side in { lane.z0 - 1, lane.z1 + 1 } do
		solid(box(tunnel, "TunnelWall", x, -0.5, side, long, tall + 0.5, 2, CONCRETE, M.Concrete))
		box(tunnel, "TunnelRail", x, 2.4, if side < z then lane.z0 + 0.2 else lane.z1 - 0.2, long, 0.8, 0.4, LINE, M.Metal)
	end
	solid(box(tunnel, "TunnelRoof", x, tall, z, long, 2.4, wide + 4, CONCRETE, M.Concrete))
	-- The mouths: wide enough to hide where the hill has been cut.
	for _, info in { { lane.x0, -1 }, { lane.x1, 1 } } do
		local face = info[1] + info[2] * 1
		for side = -1, 1, 2 do
			solid(box(tunnel, "Mouth", face, -0.5, z + side * (wide / 2 + 8), 3, 25.5, 16, CONCRETE, M.Concrete))
		end
		solid(box(tunnel, "Mouth", face, tall, z, 3, 8, wide, CONCRETE, M.Concrete))
		local board = part(tunnel, "MouthSign", Vector3.new(14, 3, 0.4), CFrame.new(face + info[2] * 1.7, TOP + tall + 4, z) * CFrame.Angles(0, math.rad(if info[2] < 0 then 90 else -90), 0), DARK)
		words(board, Enum.NormalId.Front, "RIDGE TUNNEL", PALE, false)
	end
	-- Every other lamp has gone.
	for index = 0, 5 do
		local lamp = box(tunnel, "TunnelLamp", lane.x0 + 6 + index * (long - 12) / 5, tall - 0.5, z, 5, 0.4, 1, DARK)
		if index % 2 == 0 then
			glow(lamp, AMBER, 30, 1.3)
		end
	end
end

-- THE DEPOT ---------------------------------------------------------------------------------------

-- Concrete under a place, in plates with dark seams, so it reads as one from afar.
local function hardstand(parent: Instance, x0: number, x1: number, z0: number, z1: number)
	box(parent, "Hardstand", (x0 + x1) / 2, -0.095, (z0 + z1) / 2, x1 - x0, 0.1, z1 - z0, CONCRETE, M.Concrete)
	for x = x0 + 18, x1 - 6, 18 do
		box(parent, "Seam", x, -0.088, (z0 + z1) / 2, 0.35, 0.1, z1 - z0, DARK, M.Concrete)
	end
	for z = z0 + 18, z1 - 6, 18 do
		box(parent, "Seam", (x0 + x1) / 2, -0.088, z, x1 - x0, 0.1, 0.35, DARK, M.Concrete)
	end
end

local function buildDepot(country: Instance)
	local depot = folder(country, "Depot")
	hardstand(depot, -516, -404, -56, 63)
	for index, tank in MapPlan.TANKS do
		shaded(drum(depot, "Tank", tank.x, 0, tank.z, tank.wide, tank.tall, PALE, M.Metal))
		drum(depot, "TankRim", tank.x, tank.tall - 0.6, tank.z, tank.wide + 0.8, 0.8, STEEL, M.Metal)
		drum(depot, "TankBand", tank.x, tank.tall * 0.45, tank.z, tank.wide + 0.5, 1.6, if index % 2 == 0 then RUST else OLIVE, M.Metal)
		drum(depot, "TankCap", tank.x, tank.tall, tank.z, tank.wide * 0.5, 1.4, STEEL, M.Metal)
	end
	local lines = MapPlan.TANKS
	for index = 1, 2 do
		local a, b = lines[index], lines[index + 1]
		rod(depot, "Pipe", Vector3.new(a.x, 1.4, a.z), Vector3.new(b.x, 1.4, b.z), 1.2, RUST)
	end

	-- The track, and the train that never left. You can walk through the gaps and
	-- along the roofs.
	local train = MapPlan.TRAIN
	local z0, z1 = -58, 206
	box(depot, "Ballast", train.x, -0.08, (z0 + z1) / 2, 12, 0.16, z1 - z0, Color3.fromRGB(88, 86, 84), M.Pebble)
	for side = -1, 1, 2 do
		box(depot, "Rail", train.x + side * 2.6, 0.05, (z0 + z1) / 2, 0.4, 0.5, z1 - z0, STEEL, M.Metal)
	end
	local coats = { RUST, OLIVE, STEEL }
	for index, from in train.starts do
		local z = from + train.long / 2
		local coat = coats[index % 3 + 1]
		box(depot, "Bogie", train.x, 0.4, from + 5, 6.5, 2, 6, DARK, M.Metal)
		box(depot, "Bogie", train.x, 0.4, from + train.long - 5, 6.5, 2, 6, DARK, M.Metal)
		shaded(box(depot, "Wagon", train.x, 2.2, z, train.wide, train.tall - 2.2, train.long, coat, M.Metal))
		box(depot, "WagonRoof", train.x, train.tall - 0.1, z, train.wide + 0.4, 0.3, train.long + 0.4, DARK, M.Metal)
		for rib = 0, 4 do
			box(depot, "WagonRib", train.x, 2.2, from + 1 + rib * (train.long - 2) / 4, train.wide + 0.5, train.tall - 2.4, 0.5, coat, M.Metal)
		end
		box(depot, "WagonDoor", train.x, 2.6, z, train.wide + 0.3, train.tall - 3.4, 9, DARK, M.Metal)
	end
	-- Up from the road behind it, onto the wagon that looks down on the machine.
	ladder(depot, train.x - train.wide / 2 - 1, train.starts[3] + 4, train.tall + 1)
	ladder(depot, train.x + train.wide / 2 + 1, train.starts[2] + train.long - 4, train.tall + 1)
	-- Something to crouch behind up there.
	for _, z in { train.starts[2] + 8, train.starts[2] + 25, train.starts[3] + 11, train.starts[3] + 27 } do
		solid(box(depot, "RoofCrate", train.x + 1.5, train.tall, z, 4.5, 3, 2.4, OLIVE, M.Metal))
	end
	-- The level crossing: planks, and two lamps that no longer blink.
	box(depot, "Planks", train.x, 0.06, 73, 9, 0.3, 24, TRUNK, M.WoodPlanks)
	for side = -1, 1, 2 do
		local x, z = train.x - side * 9, 73 + side * 13.5
		solid(box(depot, "CrossingPost", x, 0, z, 0.6, 9, 0.6, PALE, M.Metal))
		for _, turn in { 40, -40 } do
			part(depot, "CrossingBoard", Vector3.new(0.3, 0.8, 5), CFrame.new(x + side * 0.4, 8, z) * CFrame.Angles(math.rad(turn), 0, 0), PALE)
		end
		glow(box(depot, "CrossingLamp", x + side * 0.4, 5, z, 0.4, 0.9, 0.9, RED), RED)
	end

	-- The crane over the track.
	local crane = MapPlan.CRANE
	for _, x in { crane.x0, crane.x1 } do
		for side = -1, 1, 2 do
			solid(rod(depot, "CraneLeg", Vector3.new(x, TOP, crane.z + side * 6), Vector3.new(x, crane.tall, crane.z + side * 2), 1.4, LINE))
		end
	end
	rod(depot, "CraneBeam", Vector3.new(crane.x0 - 5, crane.tall, crane.z), Vector3.new(crane.x1 + 5, crane.tall, crane.z), 2.6, LINE)
	rod(depot, "CraneCable", Vector3.new(-516, crane.tall, crane.z), Vector3.new(-516, 18, crane.z), 0.3, DARK)
	box(depot, "CraneHook", -516, 16, crane.z, 5, 2, 5, DARK, M.Metal)
	glow(box(depot, "CraneLight", crane.x1 + 4, crane.tall + 1.4, crane.z, 1, 1, 1, RED), RED, 26, 1.5)

	for _, info in { { -416, 100, 78, RUST }, { -414, 52, 90, STEEL }, { -500, 98, 80, OLIVE }, { -478, 100, 95, RUST }, { -446, 102, 88, STEEL } } :: { { any } } do
		local at = CFrame.new(info[1], TOP, info[2]) * CFrame.Angles(0, math.rad(info[3]), 0)
		local prop = Props.place("Container", depot, at)
		local body = Props.layer(prop, "Body")
		if body then
			body.Color = info[4]
		end
		local block = solid(part(depot, "Container", Vector3.new(9, 9, 22), at * CFrame.new(0, 4.5, 0), info[4], M.Metal))
		block.Transparency = if prop then 1 else 0
	end
	floodMast(depot, -448, -10, 180)
	floodMast(depot, -548, 30, 90)
end

-- THE STATION ----------------------------------------------------------------------------------------

local function buildStation(country: Instance)
	local station = folder(country, "Station")
	hardstand(station, -552, -424, 340, 436)
	for index, dish in MapPlan.DISHES do
		local size = dish.wide / 16
		local hinge = dish.tall - dish.wide * 0.32
		local foot = CFrame.new(dish.x, TOP, dish.z)
		local by = Vector3.new(size * 0.8, hinge / 13.4, size * 0.8)
		Props.stretch(Props.place("DishMount", station, foot), foot, by)
		-- All three listen to the same patch of sky.
		local at = CFrame.new(dish.x, TOP + hinge, dish.z) * CFrame.Angles(0, math.rad(-60), 0) * CFrame.Angles(math.rad(38), 0, 0)
		local head = Props.place("DishHead", station, at)
		Props.stretch(head, at, Vector3.one * size)
		if not head then
			part(station, "Dish", Vector3.new(2, dish.wide, dish.wide), at * CFrame.Angles(0, math.rad(90), 0), PALE, M.Metal).Shape = Enum.PartType.Cylinder
		end
		drum(station, "DishPad", dish.x, -0.05, dish.z, dish.wide * 0.7, 0.4, CONCRETE, M.Concrete)
		unseen(box(station, "DishFoot", dish.x, 0, dish.z, size * 5.4, hinge, size * 5.4, STEEL))
		glow(box(station, "DishLight", dish.x + 6, hinge * 0.6, dish.z + 6, 1, 1, 1, RED), RED, if index == 2 then 30 else nil, 1.5)
	end
	local house = MapPlan.STATION_HOUSE
	local at = CFrame.new(house.x, TOP, house.z)
	shaded(part(station, "House", Vector3.new(house.wide, house.tall, house.deep), at * CFrame.new(0, house.tall / 2, 0), CONCRETE, M.Concrete))
	for _, info in { { 0, house.deep / 2, house.wide, 0.8 }, { 0, -house.deep / 2, house.wide, 0.8 }, { house.wide / 2, 0, 0.8, house.deep } } do
		solid(part(station, "HouseRim", Vector3.new(info[3], 2.8, info[4]), at * CFrame.new(info[1], house.tall + 1.4, info[2]), STEEL, M.Concrete))
	end
	for _, dz in { -6, 5 } do
		solid(part(station, "RoofUnit", Vector3.new(3, 3, 5), at * CFrame.new(-house.wide / 2 + 3, house.tall + 1.5, dz), STEEL, M.Metal))
	end
	for index = -1, 1 do
		part(station, "HouseWindow", Vector3.new(6, 3, 0.4), at * CFrame.new(index * 9, 8, -house.deep / 2 - 0.05), if index == 0 then WARM else GLASS, if index == 0 then M.Neon else M.SmoothPlastic)
	end
	part(station, "HouseDoor", Vector3.new(4, 7.6, 0.5), at * CFrame.new(-5, 3.8, -house.deep / 2), DARK, M.Metal)
	-- Up the west wall, on the side of the machine.
	ladder(station, house.x - house.wide / 2 - 1, house.z + 9, house.tall + 1)
	Props.place("AntennaMast", station, CFrame.new(house.x + 9, TOP + house.tall, house.z + 4), RED)

	local hut = CFrame.new(-550, TOP, 404) * CFrame.Angles(0, math.rad(-90), 0)
	if Props.place("RadioHut", station, hut, AMBER) then
		unseen(part(station, "Hut", Vector3.new(9, 9, 12), hut * CFrame.new(0, 4.5, 0), STEEL))
	end
	for _, info in { { -540, 362, 20 }, { -444, 372, 75 }, { -430, 356, -10 } } do
		local block = CFrame.new(info[1], TOP, info[2]) * CFrame.Angles(0, math.rad(info[3]), 0)
		Props.place("SupplyCrateLarge", station, block, AMBER)
		solid(part(station, "Crate", Vector3.new(4.2, 2.1, 2.5), block * CFrame.new(0, 1.05, 0), OLIVE)).Transparency = if Props.has("SupplyCrateLarge") then 1 else 0
	end
	floodMast(station, -524, 420, 0)
	floodMast(station, -430, 396, 90)
end

-- THE PLANT ------------------------------------------------------------------------------------------

-- As round and as narrow in the waist as the real ones, in slices.
local function coolingTower(parent: Instance, x: number, z: number, wide: number, tall: number)
	local slices = 15
	for index = 0, slices - 1 do
		local up = (index + 0.5) / slices
		local waist = 0.62 + 0.38 * ((0.72 - up) / 0.72) ^ 2 + (if up > 0.72 then (up - 0.72) * 0.35 else 0)
		local p = drum(parent, "CoolingTower", x, tall * index / slices, z, wide * waist, tall / slices + 0.02, CONCRETE, M.Concrete)
		if index < 3 then
			shaded(p)
		end
	end
	drum(parent, "TowerMouth", x, tall, z, wide * 0.62, 0.2, Color3.fromRGB(20, 22, 26))
	for index = 0, 2 do
		local turn = index / 3 * math.pi * 2 + 0.6
		glow(box(parent, "TowerLight", x + math.cos(turn) * wide * 0.35, tall - 1, z + math.sin(turn) * wide * 0.35, 1.2, 1.2, 1.2, RED), RED, if index == 0 then 40 else nil, 2)
	end
	local steam = part(parent, "Steam", Vector3.new(wide * 0.4, 1, wide * 0.4), CFrame.new(x, TOP + tall, z), PALE)
	steam.Transparency = 1
	local puff = Instance.new("ParticleEmitter")
	puff.Texture = "rbxasset://textures/particles/smoke_main.dds"
	puff.Rate = 3
	puff.Lifetime = NumberRange.new(9, 13)
	puff.Speed = NumberRange.new(5, 8)
	puff.SpreadAngle = Vector2.new(8, 8)
	puff.Acceleration = Vector3.new(1.4, 0, 0.6)
	puff.Size = NumberSequence.new(wide * 0.35, wide * 0.9)
	puff.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(0.3, 0.72), NumberSequenceKeypoint.new(1, 1) })
	puff.LightInfluence = 1
	puff.Color = ColorSequence.new(PALE)
	puff.Parent = steam
end

local function buildPlant(country: Instance)
	local plant = folder(country, "Switchyard")
	hardstand(plant, 440, 536, -46, 100)
	for _, tower in MapPlan.TOWERS do
		coolingTower(plant, tower.x, tower.z, tower.wide, tower.tall)
	end
	-- Transformers, half as big again as the one behind the base, each in its bay.
	for index, bay in MapPlan.YARDS do
		local at = CFrame.new(bay.x, TOP, bay.z) * CFrame.Angles(0, if index > 3 then math.rad(90) else 0, 0)
		Props.stretch(Props.place("PowerTransformer", plant, at), at, Vector3.one * 1.5)
		local block = solid(part(plant, "Transformer", Vector3.new(7.5, 9, 6), at * CFrame.new(0, 4.5, 0), STEEL, M.Metal))
		block.Transparency = if Props.has("PowerTransformer") then 1 else 0
		box(plant, "BayPad", bay.x, -0.05, bay.z, 11, 0.3, 11, CONCRETE, M.Concrete)
	end
	-- Steel portals with the lines between them, over everybody's heads.
	local xs = { 450, 473, 496, 526 }
	for index, x in xs do
		for _, z in { -46, 98 } do
			solid(box(plant, "Portal", x, 0, z, 1.4, 24, 1.4, STEEL, M.Metal))
		end
		if index > 1 then
			for _, z in { -46, 98 } do
				rod(plant, "PortalBeam", Vector3.new(xs[index - 1], 23.4, z), Vector3.new(x, 23.4, z), 1.2, STEEL)
				rod(plant, "Line", Vector3.new(xs[index - 1], 21.6, z), Vector3.new(x, 21.6, z), 0.25, DARK)
			end
		end
	end
	-- The walkway: up a ladder by the back road, and along to above the walls.
	local gantry = MapPlan.GANTRY
	local long, middle = gantry.x1 - gantry.x0, (gantry.x0 + gantry.x1) / 2
	shaded(box(plant, "Walkway", middle, gantry.tall - 0.5, gantry.z, long, 0.6, 5, DARK, M.DiamondPlate))
	for index = 0, 3 do
		solid(box(plant, "WalkLeg", gantry.x0 + 2 + index * (long - 4) / 3, 0, gantry.z + 1.9, 1, gantry.tall - 0.5, 1, STEEL, M.Metal))
	end
	for _, side in { -2.4, 2.4 } do
		for _, high in { 1.6, 3.2 } do
			rod(plant, "WalkRail", Vector3.new(gantry.x0, gantry.tall + high, gantry.z + side), Vector3.new(gantry.x1, gantry.tall + high, gantry.z + side), 0.25, LINE)
		end
	end
	-- Steel plates on the rail, to duck behind.
	for _, x in { gantry.x0 + 10, gantry.x0 + 28, gantry.x0 + 46 } do
		solid(box(plant, "WalkPlate", x, gantry.tall, gantry.z - 2.4, 6, 3.4, 0.5, STEEL, M.DiamondPlate))
	end
	ladder(plant, gantry.ladder + 1, gantry.z, gantry.tall + 1)
	glow(box(plant, "WalkLamp", gantry.x0 + 1, gantry.tall + 3.6, gantry.z + 2.2, 1, 0.5, 1, AMBER), AMBER, 24, 1.2)

	for _, info in { { 407, 50, 8 }, { 404, 96, 90 }, { 372, 98, 90 }, { 580, 60, 0 } } do
		local at = CFrame.new(info[1], TOP, info[2]) * CFrame.Angles(0, math.rad(info[3]), 0)
		local prop = Props.place("Container", plant, at)
		local body = Props.layer(prop, "Body")
		if body then
			body.Color = STEEL
		end
		solid(part(plant, "Container", Vector3.new(9, 9, 22), at * CFrame.new(0, 4.5, 0), STEEL, M.Metal)).Transparency = if prop then 1 else 0
	end
	floodMast(plant, 508, -4, -90)
	floodMast(plant, 420, 10, 90)
end

-- THE SOLAR FIELD ------------------------------------------------------------------------------------------

local function buildSolar(country: Instance)
	local field = folder(country, "SolarField")
	for _, block in MapPlan.SOLAR do
		local r = block.area
		local gap = (r.z1 - r.z0) / block.rows
		for row = 1, block.rows do
			local z = r.z0 + gap * (row - 0.5)
			-- One long rail and post line for each row, and a panel every 18 studs.
			box(field, "SolarRail", (r.x0 + r.x1) / 2, 3.4, z + 0.6, r.x1 - r.x0 - 3, 0.4, 0.4, STEEL, M.Metal)
			local x = r.x0
			while x + 16 <= r.x1 do
				solid(part(field, "SolarPanel", Vector3.new(16, 0.35, 9), CFrame.new(x + 8, TOP + 4.2, z) * CFrame.Angles(math.rad(-28), 0, 0), PANEL, M.Glass))
				box(field, "SolarPost", x + 8, 0, z + 0.6, 0.7, 3.6, 0.7, STEEL, M.Metal)
				x += 18
			end
		end
	end
end

-- THE WOODS --------------------------------------------------------------------------------------------------

local function wedge(parent: Instance, size: Vector3, at: CFrame)
	local p = Instance.new("WedgePart")
	p.Name = "Pine"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = at
	p.Color = PINE
	p.Material = M.LeafyGrass
	p.Parent = parent
end

-- Two pointed sheets across each other on a trunk. With a model called PineTree
-- uploaded, that one stands here instead (docs/MAP.md).
local function buildWoods(country: Instance)
	local woods = folder(country, "Woods")
	local hasModel = Props.has("PineTree")
	for index, tree in MapPlan.trees() do
		local foot = CFrame.new(tree.x, TOP + tree.foot - 0.5, tree.z) * CFrame.Angles(0, index * 2.4, 0)
		local trunk = solid(part(woods, "Trunk", Vector3.new(tree.tall * 0.42, 1.5, 1.5), foot * CFrame.new(0, tree.tall * 0.21, 0) * CFrame.Angles(0, 0, math.rad(90)), TRUNK, M.Wood))
		trunk.Shape = Enum.PartType.Cylinder
		if hasModel then
			trunk.Transparency = 1
			Props.stretch(Props.place("PineTree", woods, foot), foot, Vector3.one * tree.tall / 26)
			continue
		end
		local half, high = tree.tall * 0.23, tree.tall * 0.84
		for turn = 0, 1 do
			local crown = foot * CFrame.new(0, tree.tall * 0.16 + high / 2, 0) * CFrame.Angles(0, turn * math.pi / 2, 0)
			wedge(woods, Vector3.new(1, high, half), crown * CFrame.new(0, 0, -half / 2))
			wedge(woods, Vector3.new(1, high, half), crown * CFrame.new(0, 0, half / 2) * CFrame.Angles(0, math.pi, 0))
		end
	end
end

-- After Outside's own ground, and before SortieSites cuts the water out of it.
function Country.build(parent: Instance): Folder
	local country = folder(parent, "Country")
	buildRoads(country)
	buildSigns(country)
	buildTown(country)
	buildMillBridge(country)
	buildDamRoad(country)
	buildTunnel(country)
	buildDepot(country)
	buildStation(country)
	buildPlant(country)
	buildSolar(country)
	buildWoods(country)
	return country
end

return Country
