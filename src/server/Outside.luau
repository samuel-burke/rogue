--!strict
-- The ground around the base: the fenced yard, the roads to the power plant and
-- the launch site, and what was left behind on them. The drive area stays flat
-- and open. The land and city past the barriers are in World.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Config = require(ReplicatedStorage.Shared.Config)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Country = require(script.Parent.Country)
local Land = require(script.Parent.Land)
local Props = require(script.Parent.Props)
local World = require(script.Parent.World)

-- As on the wide map's own signs (Country.luau).
local SIGN = Font.new("rbxasset://fonts/families/HighwayGothic.json")
local GROUND = Color3.fromRGB(150, 160, 160)
local FIELD = Color3.fromRGB(74, 86, 68) -- the wide map's grass
local POST = Color3.fromRGB(104, 110, 120)
local ROAD = Color3.fromRGB(74, 76, 80)
local CONCRETE = Color3.fromRGB(102, 108, 114)
local LINE = Color3.fromRGB(190, 145, 70)
local EDGE = Color3.fromRGB(160, 168, 174)
local DARK = Color3.fromRGB(58, 64, 72)
local STEEL = Color3.fromRGB(120, 128, 138)
local OLIVE = Color3.fromRGB(88, 102, 80)
local RUST = Color3.fromRGB(138, 88, 62)
local PALE = Color3.fromRGB(196, 202, 208)
local LAMP = Color3.fromRGB(206, 228, 255)
local AMBER = Color3.fromRGB(255, 165, 70)
local REFLECT = Color3.fromRGB(190, 130, 50)

-- The ground's top sits just under the floors, so they never fight over a
-- surface.
local TOP = -0.1
local WEST, EAST, NORTH, SOUTH = -220, 380, -60, 110
-- The launch site joins on along the south edge as far as here.
local SITE_EAST = 220

-- Kept clear for later places, with a road stub leading in:
--   second base: x -195 to -125, z -7 to 63

local Outside = {}

-- Scenery: walked and driven through, never hit by rays.
local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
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
	return p
end

local function box(parent: Instance, name: string, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3): Part
	return part(parent, name, Vector3.new(sx, sy, sz), CFrame.new(x, y, z), color)
end

local function solid(p: Part): Part
	p.CanCollide = true
	p.CanQuery = true
	return p
end

local function neon(p: Part): Part
	p.Material = Enum.Material.Neon
	return p
end

-- Flat paint. `lift` is how far its top stands above the ground.
local function flat(parent: Instance, name: string, x0: number, x1: number, z0: number, z1: number, lift: number, color: Color3): Part
	return box(parent, name, (x0 + x1) / 2, TOP + lift - 0.05, (z0 + z1) / 2, x1 - x0, 0.1, z1 - z0, color)
end

local function pointLight(parent: Instance, range: number, brightness: number, color: Color3): PointLight
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	light.Shadows = false
	light.Parent = parent
	return light
end

local function barrier(parent: Instance, x0: number, x1: number, z0: number, z1: number)
	local size = Vector3.new(math.max(x1 - x0, 2), 120, math.max(z1 - z0, 2))
	local p = solid(part(parent, "Barrier", size, CFrame.new((x0 + x1) / 2, 60, (z0 + z1) / 2), GROUND))
	p.Transparency = 1
end

local function buildRoads(outside: Instance)
	-- Out of the garage, then east to the plant, west toward the hills, or on
	-- south to the launch site.
	flat(outside, "Road", -9, 9, 35, SOUTH, 0.03, ROAD).Material = Enum.Material.Asphalt
	flat(outside, "Road", 9, 240, 64, 82, 0.03, ROAD).Material = Enum.Material.Asphalt
	flat(outside, "Road", 222, 240, -9, 64, 0.03, ROAD).Material = Enum.Material.Asphalt
	flat(outside, "Road", 240, 260, -9, 9, 0.03, ROAD).Material = Enum.Material.Asphalt
	-- With the wide map everything west of here is its own (Country.luau).
	local isWide = Config.WideMap
	if not isWide then
		flat(outside, "Road", -168, -9, 64, 82, 0.03, ROAD).Material = Enum.Material.Asphalt
		flat(outside, "RoadStub", -168, -152, 52, 64, 0.03, ROAD).Material = Enum.Material.Asphalt
	end

	local edges = {
		{ -8.4, -8, 35, 64 },
		{ 8, 8.4, 35, 64 },
		{ -8.4, -8, 82, SOUTH },
		{ 8, 8.4, 82, SOUTH },
		{ -168, -9, 64.6, 65 },
		{ -168, -9, 81, 81.4 },
		{ 9, 222.8, 64.6, 65 },
		{ 9, 239.4, 81, 81.4 },
		{ 222.6, 223, -9, 64.6 },
		{ 239, 239.4, 9, 81 },
		{ 239, 260, -8.4, -8 },
		{ 239, 260, 8, 8.4 },
	}
	for _, e in edges do
		if isWide and (e[1] == -168 or e[1] == 239 or e[1] == 9 and e[2] > 230) then
			continue -- the road goes on there
		end
		flat(outside, "EdgeLine", e[1], e[2], e[3], e[4], 0.06, EDGE)
	end

	for x = 16, 214, 22 do
		flat(outside, "RoadLine", x, x + 8, 72.8, 73.2, 0.06, LINE)
	end
	for x = -156, if isWide then -157 else -36, 24 do
		flat(outside, "RoadLine", x, x + 8, 72.8, 73.2, 0.06, LINE)
	end
	for z = 4, 46, 14 do
		flat(outside, "RoadLine", 230.8, 231.2, z, z + 6, 0.06, LINE)
	end
	for _, z in { 40, 52, 88, 100 } do
		flat(outside, "RoadLine", -0.2, 0.2, z, z + 6, 0.06, LINE)
	end
	-- Stop bars where the roads cross.
	flat(outside, "StopBar", -8, 0, 61.5, 63, 0.06, EDGE)
	flat(outside, "StopBar", 0, 8, 83, 84.5, 0.06, EDGE)
	flat(outside, "StopBar", 10.5, 12, 65, 73, 0.06, EDGE)

	if isWide then
		flat(outside, "EdgeLine", 9, 239, 81, 81.4, 0.06, EDGE)
	end
	-- A culvert under the east road: a dark ditch and two low parapets.
	flat(outside, "Ditch", 118, 126, 46, 102, 0.015, DARK)
	for _, z in { 62.8, 83.2 } do
		box(outside, "Parapet", 122, 0.6, z, 12, 1.4, 1, CONCRETE)
	end

	for _, x in { -108, -80, -35, 40, 85, 170, 205 } do
		if isWide and x < -80 then
			continue
		end
		for _, z in { 62, 84 } do
			neon(box(outside, "Reflector", x, 0.8, z, 0.3, 1.8, 0.3, REFLECT))
		end
	end
end

-- `toward` points from the sign to whoever should read it.
local function roadSign(outside: Instance, x: number, z: number, toward: Vector3, lines: { string })
	box(outside, "SignPost", x, 3, z, 0.5, 6, 0.5, STEEL)
	local height = 1.5 * #lines + 0.6
	local middle = Vector3.new(x, 6 + height / 2, z)
	local board = part(outside, "RoadSign", Vector3.new(10, height, 0.4), CFrame.lookAt(middle, middle + toward), OLIVE)

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0.3
	gui.Parent = board
	for index, text in lines do
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.05, (index - 1) / #lines + 0.04)
		label.Size = UDim2.fromScale(0.9, 1 / #lines - 0.08)
		label.FontFace = SIGN
		label.TextScaled = true
		label.TextColor3 = PALE
		label.Text = text
		label.Parent = gui
	end
end

local function buildSigns(outside: Instance)
	roadSign(outside, -16, 92, Vector3.new(0, 0, -1), { "< VARROW PLANT", "^ KESTREL FLATS", "HOLLIS RIDGE >" })
	roadSign(outside, -16, 104, Vector3.new(0, 0, 1), { "< HOLLIS RIDGE", "VARROW PLANT >" })
	roadSign(outside, 62, 88, Vector3.new(-1, 0, 0), { "^ VARROW PLANT" })
	roadSign(outside, 214, 90, Vector3.new(-1, 0, 0), { "< VARROW PLANT" })
	if not Config.WideMap then
		roadSign(outside, -92, 88, Vector3.new(1, 0, 0), { "^ HOLLIS RIDGE" })
	end
end

local function streetLamp(outside: Instance, x: number, z: number, working: boolean): (BasePart, PointLight?)
	local post = box(outside, "LampPost", x, 7, z, 0.6, 14, 0.6, POST)
	local head: BasePart = box(outside, "RoadLamp", x, 14, z, 2, 0.3, 2, if working then LAMP else DARK)
	if working then
		solid(post)
	end
	-- The model reaches out over the road: the east road for the two beside it, and
	-- the long one, which runs along x at 73, for the others.
	local toRoad = if x > 200 then Vector3.new(231 - x, 0, 0) else Vector3.new(0, 0, 73 - z)
	if z < 55 and x < 200 then
		toRoad = Vector3.new(-x, 0, 0) -- the drive
	end
	local glass = Props.layer(Props.stand("RoadLamp", outside, CFrame.lookAlong(Vector3.new(x, 0, z), toRoad), { post, head }, if working then LAMP else DARK), "Glow")
	head = glass or head
	head.Material = if working then Enum.Material.Neon else Enum.Material.SmoothPlastic
	if not working then
		return head, nil
	end
	return head, pointLight(head, 36, 1.4, LAMP)
end

local function buildLamps(outside: Instance)
	-- Few enough lamps that the drive still feels like leaving safety.
	for _, spot in { Vector3.new(-13, 0, 44), Vector3.new(30, 0, 50), Vector3.new(219, 0, 61), Vector3.new(243, 0, 14) } do
		streetLamp(outside, spot.X, spot.Z, true)
	end
	for _, spot in { Vector3.new(140, 0, 85), Vector3.new(-46, 0, 61), Vector3.new(-118, 0, 86) } do
		if Config.WideMap and spot.X < -100 then
			continue
		end
		streetLamp(outside, spot.X, spot.Z, false)
	end

	-- One on its way out.
	local head, light = streetLamp(outside, 60, 61, true)
	task.spawn(function()
		local random = Random.new()
		local function set(on: boolean)
			if light then
				light.Enabled = on
			end
			head.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
			head.Color = if on then LAMP else DARK
		end
		while head.Parent do
			task.wait(random:NextNumber(1.5, 6))
			for _ = 1, random:NextInteger(2, 4) do
				set(false)
				task.wait(random:NextNumber(0.05, 0.2))
				set(true)
				task.wait(random:NextNumber(0.05, 0.25))
			end
		end
	end)
end

-- The concrete outside the garage.
local function buildApron(outside: Instance)
	flat(outside, "Apron", -34, 34, 34.6, 62, 0.015, CONCRETE)
	for _, x in { -30, -22, -14, 14, 22, 30 } do
		flat(outside, "BayLine", x - 0.2, x + 0.2, 36, 47, 0.06, EDGE)
	end
	flat(outside, "DoorLine", -8, 8, 36.5, 37.3, 0.06, LINE)
	for _, x in { -34.4, 34.4 } do
		flat(outside, "Kerb", x - 0.4, x + 0.4, 34.6, 62, 0.14, PALE)
	end
	flat(outside, "Drain", -33, -10, 58, 59, 0.05, DARK)
	flat(outside, "Drain", 10, 33, 58, 59, 0.05, DARK)
	flat(outside, "Drain", -8, 8, 35, 36, 0.05, DARK)
end

local function unseen(p: Part): Part
	p.Transparency = 1
	p.CastShadow = false
	return p
end

-- Rods and razor wire along a line, facing out, with one unseen wall to bump
-- into. `turn` is which way out is.
local function fence(yard: Instance, from: Vector3, to: Vector3, turn: number)
	local length = (to - from).Magnitude
	local facing = CFrame.Angles(0, turn, 0)
	local middle = (from + to) / 2
	unseen(solid(part(yard, "Fence", Vector3.new(length, 9, 0.4), CFrame.new(middle + Vector3.new(0, 4.5, 0)) * facing, STEEL)))
	local count = math.ceil(length / 8)
	for index = 1, count do
		local at = from:Lerp(to, (index - 0.5) / count)
		local prop = Props.place("FenceSection", yard, CFrame.new(at) * facing)
		for _, mesh in if prop then prop:GetChildren() else {} do
			(mesh :: BasePart).CastShadow = false
		end
	end
end

local function roadBlock(yard: Instance, x: number, z: number, degrees: number)
	local at = CFrame.new(x, TOP, z) * CFrame.Angles(0, math.rad(degrees), 0)
	Props.place("Barrier", yard, at)
	unseen(solid(part(yard, "RoadBlock", Vector3.new(7.9, 3.6, 2), at * CFrame.new(0, 1.8, 0), CONCRETE)))
end

local function buildFence(yard: Instance)
	-- The south side is left open. Each length has its posts at one end, so the
	-- open end of the west side needs one more.
	fence(yard, Vector3.new(-72, 0, -54), Vector3.new(104, 0, -54), 0)
	fence(yard, Vector3.new(-72, 0, -54), Vector3.new(-72, 0, 38), math.pi / 2)
	fence(yard, Vector3.new(104, 0, -54), Vector3.new(104, 0, 38), -math.pi / 2)
	Props.place("FencePost", yard, CFrame.new(-72, 0, 38) * CFrame.Angles(0, math.pi / 2, 0))

	-- The gate over the road to the plant, set well back from both edges.
	for _, z in { 38, 108 } do
		solid(box(yard, "GatePost", 104, 9, z, 1.4, 18, 1.4, STEEL)).Material = Enum.Material.Metal
	end
	box(yard, "GateBeam", 104, 18, 73.25, 1, 1.4, 71, DARK)
	neon(box(yard, "GateStrip", 103.4, 17.6, 73.25, 0.2, 0.2, 18, AMBER))
	-- The barrier arm, stuck up.
	local gateAt = CFrame.new(102.6, 0, 40) * CFrame.Angles(0, math.pi / 2, 0)
	local gate = Props.place("GateArm", yard, gateAt, AMBER)
	local hinge = gateAt * CFrame.new(0, 3.4, -0.75)
	local raised = hinge * CFrame.Angles(0, 0, math.rad(-78)) * hinge:Inverse()
	for _, name in { "Arm", "ArmDark", "ArmAccent", "ArmRubber" } do
		local mesh = gate and gate:FindFirstChild(name)
		if mesh and mesh:IsA("BasePart") then
			mesh.CFrame = raised * mesh.CFrame
		end
	end
	for _, z in { 47, 55.2, 91, 99.2 } do
		roadBlock(yard, 101, z, 90)
	end
	roadBlock(yard, -21, 47, 24)
	roadBlock(yard, 21, 47, -24)

	-- Doors.luau puts in the walls, the desk and the door.
	local booth = Props.place("GuardBooth", yard, CFrame.new(96, 0, 31) * CFrame.Angles(0, math.pi, 0), AMBER)
	local window = booth and booth:FindFirstChild("Window")
	if window and window:IsA("BasePart") then
		window.Name = "HutWindow"
		window.Color = Color3.fromRGB(150, 120, 70)
		window.Parent = yard
		pointLight(window, 16, 0.8, AMBER)
	end
end

local function floodMast(yard: Instance, x: number, z: number, turn: number)
	unseen(solid(box(yard, "FloodMast", x, 13, z, 1.2, 26, 1.2, STEEL)))
	-- Doors.luau puts the light in here out, and the lamps with it.
	local head = unseen(box(yard, "FloodHead", x, 25.4, z, 4, 0.8, 2, DARK))
	Props.place("FloodlightMast", head, CFrame.new(x, 0, z) * CFrame.Angles(0, turn, 0), LAMP)
	local lens = Instance.new("SpotLight")
	lens.Face = Enum.NormalId.Bottom
	lens.Angle = 80
	lens.Range = 44
	lens.Brightness = 2.5
	lens.Color = LAMP
	lens.Shadows = false
	lens.Parent = head
end

-- Parked with its length along z. `nose` is 1 or -1.
local function truck(yard: Instance, x: number, z: number, nose: number)
	local at = CFrame.new(x, TOP, z) * CFrame.Angles(0, if nose > 0 then math.pi else 0, 0)
	local prop = Props.place("ArmyTruck", yard, at)
	-- Left with its lights off.
	for _, name in { "Glow", "Tail" } do
		local lamp = prop and prop:FindFirstChild(name)
		if lamp and lamp:IsA("BasePart") then
			lamp.Material = Enum.Material.SmoothPlastic
			lamp.Color = if name == "Glow" then PALE else Color3.fromRGB(92, 22, 18)
		end
	end
	unseen(solid(part(yard, "TruckBody", Vector3.new(7.6, 7.4, 17.6), at * CFrame.new(0, 3.9, 0), OLIVE)))
end

-- `turn` points the doors.
local function container(yard: Instance, x: number, z: number, turn: number, color: Color3)
	local at = CFrame.new(x, TOP, z) * CFrame.Angles(0, turn, 0)
	local prop = Props.place("Container", yard, at)
	local body = prop and prop:FindFirstChild("Body")
	if body and body:IsA("BasePart") then
		body.Color = color
	end
	unseen(solid(part(yard, "ContainerBody", Vector3.new(9, 9, 22), at * CFrame.new(0, 4.5, 0), color)))
end

local function buildYard(yard: Instance)
	floodMast(yard, -68, -50, math.pi)
	floodMast(yard, 100, -50, math.pi)
	floodMast(yard, -68, 36, 0)
	truck(yard, 95, -28, -1)

	container(yard, -58, -30, math.pi, RUST)
	container(yard, -58, -4, math.pi, OLIVE)
	container(yard, 68, -44, math.pi / 2, STEEL)

	-- Pipes and cable runs behind the building. In the bigger base the back
	-- stairs stand behind its left half (Basement.luau).
	local west = if Config.BiggerBase then -17 else -42
	for _, info in { { -36.4, 1.6, RUST }, { -38.2, 3, STEEL } } do
		local pipe = box(yard, "Pipe", (west + 42) / 2, info[2] :: number, info[1] :: number, 42 - west, 1.1, 1.1, info[3] :: Color3)
		pipe.Shape = Enum.PartType.Cylinder
	end
	for _, x in { -36, -12, 12, 36 } do
		if x > west then
			box(yard, "PipeBracket", x, 1.5, -37.3, 0.6, 3, 2.8, DARK)
		end
	end
	box(yard, "CableTray", 20, 0.3, -38.5, 1.6, 0.6, 7.6, DARK)
	local run = box(yard, "Pipe", 63, 2, -26, 40, 1.4, 1.4, RUST)
	run.Shape = Enum.PartType.Cylinder

	-- Where the line from the plant comes down.
	flat(yard, "SubstationPad", 12, 28, -51, -42, 0.2, CONCRETE)
	for _, x in { 16, 24 } do
		Props.place("PowerTransformer", yard, CFrame.new(x, 0.1, -46) * CFrame.Angles(0, math.pi, 0))
		unseen(solid(box(yard, "Transformer", x, 3, -46, 5, 6, 4, STEEL)))
	end
end

-- The outside of the base, either side of the garage: armour plates along the
-- foot of the wall, and lamps that show the way in.
local function dressBase(outside: Instance)
	local face = 34.5
	local out = CFrame.Angles(0, math.pi, 0)
	for side = -1, 1, 2 do
		for index = 0, 2 do
			Props.place("WallPanel", outside, CFrame.new(side * (13 + index * 10), 0, face) * out)
		end
		local lamp = Props.place("WallLight", outside, CFrame.new(side * 7.2, 7.6, face) * out)
		local lens = lamp and lamp:FindFirstChild("Glow")
		if lens then
			pointLight(lens, 24, 1.4, Color3.fromRGB(255, 214, 160))
		end
	end
	-- Stores left by the west wall, clear of the car and the way in.
	for _, info in {
		{ "SupplyCrateLarge", -33, 0, 38.4, 4 },
		{ "SupplyCrateLarge", -28.4, 0, 38.2, -7 },
		{ "SupplyCrateSmall", -33.4, 2.12, 38.4, 12 },
		{ "SupplyCrateLarge", 34, 0, 38.6, 9 },
	} :: { { any } } do
		local at = CFrame.new(info[2], TOP + info[3], info[4]) * out * CFrame.Angles(0, math.rad(info[5]), 0)
		Props.place(info[1], outside, at)
		if info[3] == 0 then
			local size = Vector3.new(4.1, 2.1, 2.4)
			unseen(solid(part(outside, "Crate", size, at * CFrame.new(0, size.Y / 2, 0), OLIVE)))
		end
	end
end

-- A checkpoint on the west road, shoved onto the shoulder and left there.
local function buildRoadblock(outside: Instance)
	local function sawhorse(cframe: CFrame)
		Props.stand("Sawhorse", outside, cframe, {
			part(outside, "Roadblock", Vector3.new(9, 1.6, 0.6), cframe, PALE),
			part(outside, "RoadblockStripe", Vector3.new(3, 1.7, 0.7), cframe, RUST),
		})
	end
	sawhorse(CFrame.new(-76, 2.2, 87) * CFrame.Angles(0, math.rad(18), 0))
	sawhorse(CFrame.new(-68, 2.2, 59) * CFrame.Angles(0, math.rad(-32), 0))
	-- Knocked over.
	local fallen = CFrame.new(-64, 0.3, 86) * CFrame.Angles(math.rad(90), math.rad(-25), 0)
	Props.stand("Sawhorse", outside, fallen, { part(outside, "Roadblock", Vector3.new(9, 1.6, 0.6), fallen, PALE) })
	for _, spot in { Vector3.new(-72, 1, 84), Vector3.new(-60, 1, 90), Vector3.new(-73, 1, 62) } do
		Props.place("TrafficCone", outside, CFrame.new(spot.X, TOP, spot.Z))
	end
	local beacon = neon(box(outside, "RoadblockLamp", -76, 3.3, 87, 0.7, 0.7, 0.7, AMBER))
	pointLight(beacon, 14, 1, AMBER)
end

function Outside.build(): Model
	local outside = Instance.new("Model")
	outside.Name = "Outside"
	-- One sheet, or with the wide map the four around the launch site's own.
	local b, site = MapPlan.BOUNDS, MapPlan.SITE
	local sheets = if Config.WideMap
		then {
			{ b.x0, b.x1, b.z0, site.z0 },
			{ b.x0, site.x0, site.z0, b.z1 },
			{ site.x1, b.x1, site.z0, b.z1 },
			{ site.x0, site.x1, site.z1, b.z1 },
		}
		else { { WEST, EAST, NORTH, SOUTH } }
	for _, s in sheets do
		local ground = solid(box(outside, "Ground", (s[1] + s[2]) / 2, TOP - 2, (s[3] + s[4]) / 2, s[2] - s[1], 4, s[4] - s[3], if Config.WideMap then FIELD else GROUND))
		ground.CanTouch = true
		ground.Material = if Config.WideMap then Enum.Material.Grass else Enum.Material.Ground
	end

	buildRoads(outside)
	buildSigns(outside)
	buildLamps(outside)
	buildApron(outside)
	local yard = Instance.new("Folder")
	yard.Name = "Yard"
	yard.Parent = outside
	buildFence(yard)
	buildYard(yard)
	dressBase(outside)
	buildRoadblock(outside)

	if Config.WideMap then
		barrier(outside, b.x0 - 2, b.x0, b.z0, b.z1)
		barrier(outside, b.x1, b.x1 + 2, b.z0, b.z1)
		barrier(outside, b.x0, b.x1, b.z0 - 2, b.z0)
		barrier(outside, b.x0, b.x1, b.z1, b.z1 + 2)
		Country.build(outside)
		Land.build()
	else
		barrier(outside, WEST - 2, WEST, NORTH, SOUTH)
		barrier(outside, EAST, EAST + 2, NORTH, SOUTH)
		barrier(outside, WEST, EAST, NORTH - 2, NORTH)
		barrier(outside, SITE_EAST, EAST, SOUTH, SOUTH + 2)
	end
	World.build(outside)
	outside.Parent = Workspace
	return outside
end

return Outside
