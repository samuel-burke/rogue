--!strict
-- The ground around the base: the fenced yard, the roads to the power plant and
-- the launch site, and what was left behind on them. The drive area stays flat
-- and open. The land and city past the barriers are in World.luau.

local Workspace = game:GetService("Workspace")
local World = require(script.Parent.World)

local GROUND = Color3.fromRGB(150, 160, 160)
local ROAD = Color3.fromRGB(104, 110, 120)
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
	flat(outside, "Road", -9, 9, 35, SOUTH, 0.03, ROAD)
	flat(outside, "Road", 9, 240, 64, 82, 0.03, ROAD)
	flat(outside, "Road", 222, 240, -9, 64, 0.03, ROAD)
	flat(outside, "Road", 240, 260, -9, 9, 0.03, ROAD)
	flat(outside, "Road", -168, -9, 64, 82, 0.03, ROAD)
	flat(outside, "RoadStub", -168, -152, 52, 64, 0.03, ROAD)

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
		flat(outside, "EdgeLine", e[1], e[2], e[3], e[4], 0.06, EDGE)
	end

	for x = 16, 214, 22 do
		flat(outside, "RoadLine", x, x + 8, 72.8, 73.2, 0.06, LINE)
	end
	for x = -156, -36, 24 do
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

	-- A culvert under the east road: a dark ditch and two low parapets.
	flat(outside, "Ditch", 118, 126, 46, 102, 0.015, DARK)
	for _, z in { 62.8, 83.2 } do
		box(outside, "Parapet", 122, 0.6, z, 12, 1.4, 1, CONCRETE)
	end

	for _, x in { -108, -80, -35, 40, 85, 170, 205 } do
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
		label.Font = Enum.Font.GothamBold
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
	roadSign(outside, -92, 88, Vector3.new(1, 0, 0), { "^ HOLLIS RIDGE" })
end

local function streetLamp(outside: Instance, x: number, z: number, working: boolean): (Part, PointLight?)
	local post = box(outside, "LampPost", x, 7, z, 0.6, 14, 0.6, ROAD)
	local head = box(outside, "RoadLamp", x, 14, z, 2, 0.3, 2, if working then LAMP else DARK)
	if not working then
		return head, nil
	end
	solid(post)
	neon(head)
	return head, pointLight(head, 36, 1.4, LAMP)
end

local function buildLamps(outside: Instance)
	-- Few enough lamps that the drive still feels like leaving safety.
	for _, spot in { Vector3.new(-13, 0, 44), Vector3.new(30, 0, 50), Vector3.new(219, 0, 61), Vector3.new(243, 0, 14) } do
		streetLamp(outside, spot.X, spot.Z, true)
	end
	for _, spot in { Vector3.new(140, 0, 85), Vector3.new(-56, 0, 61), Vector3.new(-118, 0, 86) } do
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

-- A see-through panel with a top rail, along x or along z.
local function fence(yard: Instance, x0: number, x1: number, z0: number, z1: number)
	local x, z = (x0 + x1) / 2, (z0 + z1) / 2
	local sx, sz = math.max(x1 - x0, 0.3), math.max(z1 - z0, 0.3)
	local panel = solid(box(yard, "Fence", x, 3.5, z, sx, 7, sz, STEEL))
	panel.Material = Enum.Material.DiamondPlate
	panel.Transparency = 0.65
	box(yard, "FenceRail", x, 7.2, z, sx + 0.2, 0.3, sz + 0.2, STEEL)
end

local function buildFence(yard: Instance)
	-- The south side is left open.
	fence(yard, -72, 104, -54, -54)
	fence(yard, -72, -72, -54, 38)
	fence(yard, 104, 104, -54, 38)
	for x = -72, 104, 22 do
		box(yard, "FencePost", x, 4, -54, 0.7, 8, 0.7, DARK)
	end
	for _, x in { -72, 104 } do
		for _, z in { -32, -10, 12, 38 } do
			box(yard, "FencePost", x, 4, z, 0.7, 8, 0.7, DARK)
		end
	end

	-- The gate over the road to the plant, set well back from both edges.
	for _, z in { 38, 108 } do
		solid(box(yard, "GatePost", 104, 9, z, 1.4, 18, 1.4, STEEL))
	end
	box(yard, "GateBeam", 104, 18, 73.25, 1, 1.4, 71, DARK)
	neon(box(yard, "GateStrip", 103.4, 17.6, 73.25, 0.2, 0.2, 18, AMBER))
	-- The barrier arm, stuck upright.
	part(yard, "GateArm", Vector3.new(0.4, 12, 0.6), CFrame.new(102.6, 8, 38) * CFrame.Angles(math.rad(6), 0, 0), PALE)

	solid(box(yard, "GuardHut", 96, 4.5, 31, 9, 9, 10, CONCRETE))
	box(yard, "HutRoof", 96, 9.3, 31, 10.4, 0.6, 11.4, DARK)
	local window = neon(box(yard, "HutWindow", 96, 5.6, 36.1, 6, 2.6, 0.2, Color3.fromRGB(150, 120, 70)))
	pointLight(window, 16, 0.8, AMBER)
	box(yard, "HutDoor", 91.4, 3.5, 31, 0.2, 7, 3.6, DARK)
end

local function floodMast(yard: Instance, x: number, z: number)
	solid(box(yard, "FloodMast", x, 13, z, 0.9, 26, 0.9, STEEL))
	local head = box(yard, "FloodHead", x, 26.4, z, 4, 0.8, 2, DARK)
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
local function truck(yard: Instance, x: number, z: number, nose: number, color: Color3)
	solid(box(yard, "TruckFrame", x, 2.2, z, 7, 1, 18, DARK))
	solid(box(yard, "TruckCab", x, 5.2, z + nose * 6, 7.6, 5, 5.6, color))
	box(yard, "TruckGlass", x, 6.2, z + nose * 8.85, 6.4, 2, 0.2, Color3.fromRGB(40, 54, 70))
	solid(box(yard, "TruckLoad", x, 5, z - nose * 3, 7.6, 4.6, 11, STEEL))
	for _, dz in { -5.5, 6 } do
		local axle = box(yard, "TruckWheels", x, 1.5, z + nose * dz, 8.4, 3, 3, Color3.fromRGB(30, 32, 36))
		axle.Shape = Enum.PartType.Cylinder
	end
end

local function buildYard(yard: Instance)
	floodMast(yard, -68, -50)
	floodMast(yard, 100, -50)
	floodMast(yard, -68, 36)
	truck(yard, -58, 25, 1, OLIVE)
	truck(yard, 95, -28, -1, CONCRETE)

	solid(box(yard, "Container", -58, 4.5, -30, 9, 9, 22, RUST))
	box(yard, "ContainerDoors", -58, 4.5, -18.9, 8, 8, 0.2, DARK)
	solid(box(yard, "Container", -58, 4.5, -4, 9, 9, 22, OLIVE))
	box(yard, "ContainerDoors", -58, 4.5, 7.1, 8, 8, 0.2, DARK)
	solid(box(yard, "Container", 68, 4.5, -44, 22, 9, 9, STEEL))
	box(yard, "ContainerDoors", 56.9, 4.5, -44, 0.2, 8, 8, DARK)

	-- Pipes and cable runs behind the building.
	for _, info in { { -36.4, 1.6, RUST }, { -38.2, 3, STEEL } } do
		local pipe = box(yard, "Pipe", 0, info[2] :: number, info[1] :: number, 84, 1.1, 1.1, info[3] :: Color3)
		pipe.Shape = Enum.PartType.Cylinder
	end
	for _, x in { -36, -12, 12, 36 } do
		box(yard, "PipeBracket", x, 1.5, -37.3, 0.6, 3, 2.8, DARK)
	end
	box(yard, "CableTray", 20, 0.3, -38.5, 1.6, 0.6, 7.6, DARK)
	local run = box(yard, "Pipe", 63, 2, -26, 40, 1.4, 1.4, RUST)
	run.Shape = Enum.PartType.Cylinder

	-- Where the line from the plant comes down.
	flat(yard, "SubstationPad", 12, 28, -51, -42, 0.2, CONCRETE)
	for _, x in { 16, 24 } do
		solid(box(yard, "Transformer", x, 3, -46, 5, 6, 4, STEEL))
	end
	box(yard, "Insulators", 20, 6.6, -46, 12, 0.4, 0.4, PALE)
end

-- A checkpoint on the west road, shoved onto the shoulder and left there.
local function buildRoadblock(outside: Instance)
	local function sawhorse(cframe: CFrame)
		part(outside, "Roadblock", Vector3.new(9, 1.6, 0.6), cframe, PALE)
		part(outside, "RoadblockStripe", Vector3.new(3, 1.7, 0.7), cframe, RUST)
	end
	sawhorse(CFrame.new(-76, 2.2, 87) * CFrame.Angles(0, math.rad(18), 0))
	sawhorse(CFrame.new(-68, 2.2, 59) * CFrame.Angles(0, math.rad(-32), 0))
	-- Knocked over.
	part(outside, "Roadblock", Vector3.new(9, 1.6, 0.6), CFrame.new(-64, 0.3, 86) * CFrame.Angles(math.rad(90), math.rad(-25), 0), PALE)
	for _, spot in { Vector3.new(-72, 1, 84), Vector3.new(-60, 1, 90), Vector3.new(-73, 1, 62) } do
		box(outside, "Cone", spot.X, spot.Y, spot.Z, 1, 2.2, 1, RUST)
	end
	local beacon = neon(box(outside, "RoadblockLamp", -76, 3.3, 87, 0.7, 0.7, 0.7, AMBER))
	pointLight(beacon, 14, 1, AMBER)
end

function Outside.build(): Model
	local outside = Instance.new("Model")
	outside.Name = "Outside"
	local ground = solid(box(outside, "Ground", (WEST + EAST) / 2, TOP - 2, (NORTH + SOUTH) / 2, EAST - WEST, 4, SOUTH - NORTH, GROUND))
	ground.CanTouch = true
	ground.Material = Enum.Material.Ground

	buildRoads(outside)
	buildSigns(outside)
	buildLamps(outside)
	buildApron(outside)
	local yard = Instance.new("Folder")
	yard.Name = "Yard"
	yard.Parent = outside
	buildFence(yard)
	buildYard(yard)
	buildRoadblock(outside)

	barrier(outside, WEST - 2, WEST, NORTH, SOUTH)
	barrier(outside, EAST, EAST + 2, NORTH, SOUTH)
	barrier(outside, WEST, EAST, NORTH - 2, NORTH)
	barrier(outside, SITE_EAST, EAST, SOUTH, SOUTH + 2)
	World.build(outside)
	outside.Parent = Workspace
	return outside
end

return Outside
