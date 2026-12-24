--!strict
-- The shell of the command bunker: poured concrete over armour plate, recessed
-- strip lights, conduit and a duct, floor paint and signs. Called by Decor.
-- Only shapes and paint: nothing here blocks the way, and every part is named
-- "Decor...". No props, those come from Blender.
-- Kept bare: x 6 to 14.5 on the front wall and x 16 to 24 on the back wall, both
-- sides, for the extinguishers, and the garage opening for its shutter.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)

local TRIM, DARK, BLACK, METAL = Kit.TRIM, Kit.DARK, Kit.BLACK, Kit.METAL
local PAINT = Kit.PAINT
local part, box, neon, metal, rod = Kit.part, Kit.box, Kit.neon, Kit.metal, Kit.rod

local ARMOUR = Color3.fromRGB(82, 87, 80)
local FLOOR = Color3.fromRGB(98, 99, 96)
local SEAM = Color3.fromRGB(98, 97, 91)
local STAIN = Color3.fromRGB(80, 78, 70)
local WHITE_PAINT = Color3.fromRGB(192, 191, 182)
local BOARD = Color3.fromRGB(208, 206, 194)
local INK = Color3.fromRGB(42, 43, 42)

local HALF_X, HALF_Z = Config.RoomSize.X / 2, Config.RoomSize.Z / 2
-- How high the armour goes, and how far it stands off the wall.
local BAND, BAND_DEPTH = 6.5, 0.3
local LINE_HEIGHT = 0.3
-- Joints and bolts are finer than a pixel from the plant or the launch site.
local FINE_DISTANCE = 200

local BaseDecor = {}

local function widthOf(target: BasePart, face: Enum.NormalId): number
	local isSide = face == Enum.NormalId.Left or face == Enum.NormalId.Right
	return if isSide then target.Size.Z else target.Size.X
end

-- A strip light sunk between two steel lips. `spot` is on the surface and
-- `toward` points into the room. The light's name decides how the client
-- works it.
function BaseDecor.strip(parent: Instance, lightName: string, spot: Vector3, toward: Vector3)
	local at = CFrame.lookAt(spot, spot + toward)
	for _, x in { -0.34, 0.34 } do
		metal(part(parent, "StripLip", Vector3.new(0.3, 9.4, 0.3), at * CFrame.new(x, 0, -0.15), DARK))
	end
	neon(part(parent, lightName, Vector3.new(0.38, 9, 0.12), at * CFrame.new(0, 0, -0.06), Kit.GLOW))
end

-- Plate joints, bolts and a pressed line, painted on one face of a steel part.
function BaseDecor.armour(target: BasePart, face: Enum.NormalId)
	local scale = 12
	local gui = Kit.face(target, face, scale, 1)
	gui.MaxDistance = FINE_DISTANCE
	local width, height = widthOf(target, face) * scale, target.Size.Y * scale
	local columns = math.max(1, math.round(width / scale / 4.5))
	local step = width / columns
	for column = 0, columns - 1 do
		local left = column * step
		if column > 0 then
			Kit.rect(gui, left - 1, 0, 2, height, BLACK)
			Kit.rect(gui, left + 1, 0, 1, height, TRIM)
		end
		for _, x in { left + 5, left + step - 8 } do
			for _, y in { 5, height - 8 } do
				Kit.rect(gui, x, y, 3, 3, METAL)
			end
		end
		Kit.rect(gui, left + 14, height * 0.62, step - 28, 1, BLACK)
		Kit.rect(gui, left + 14, height * 0.62 + 1, step - 28, 1, TRIM)
	end
end

-- Marks left by the moulds the concrete was poured in: joints, the holes of the
-- ties that held them, and a few water stains. Only above the armour.
local function pourMarks(wall: BasePart, face: Enum.NormalId, random: Random)
	local scale = 12
	local gui = Kit.face(wall, face, scale, 1)
	gui.MaxDistance = FINE_DISTANCE
	local width = widthOf(wall, face) * scale
	-- A wall piece over a doorway starts above the armour.
	local top, bottom = wall.Position.Y + wall.Size.Y / 2, wall.Position.Y - wall.Size.Y / 2
	local bare = (top - math.max(bottom, BAND)) * scale

	local columns = math.max(1, math.round(width / scale / 8))
	local step = width / columns
	for column = 1, columns - 1 do
		Kit.rect(gui, column * step - 1, 0, 2, bare, SEAM)
	end
	for _, y in { 6.5, 13 } do
		if y * scale < bare then
			Kit.rect(gui, 0, y * scale - 1, width, 2, SEAM)
		end
	end
	for column = 0, columns - 1 do
		for _, y in { 1.6, 4.9, 8.1, 11.4, 14.6, 17.9 } do
			if y * scale < bare then
				for _, across in { 0.25, 0.75 } do
					Kit.rect(gui, (column + across) * step - 2, y * scale - 2, 4, 4, STAIN)
				end
			end
		end
		if random:NextNumber() < 0.55 then
			local from = if random:NextNumber() < 0.5 then 0 else 78
			local length = math.min(random:NextNumber(50, 110), bare - from)
			local x, wide = (column + random:NextNumber(0.1, 0.8)) * step, random:NextNumber(5, 14)
			local stain = Kit.rect(gui, x, from, wide, length, STAIN)
			local fade = Instance.new("UIGradient")
			fade.Rotation = 90 -- top to bottom
			fade.Transparency = NumberSequence.new(0.65, 1)
			fade.Parent = stain
		end
	end
end

local function dressWalls(parent: Instance, room: Model)
	local random = Random.new(51)
	local faces: { [string]: Enum.NormalId } = {
		BackWall = Enum.NormalId.Back,
		FrontWall = Enum.NormalId.Front,
		LeftWall = Enum.NormalId.Right,
		RightWall = Enum.NormalId.Left,
	}
	for _, item in room:GetChildren() do
		local face = faces[item.Name]
		if face and item:IsA("BasePart") then
			pourMarks(item, face, random)
		end
	end

	-- Armour plate to head height, with a painted line along its top.
	local function band(face: Enum.NormalId, x0: number, x1: number, z0: number, z1: number)
		local x, z, sx, sz = (x0 + x1) / 2, (z0 + z1) / 2, x1 - x0, z1 - z0
		BaseDecor.armour(box(parent, "Armour", x, BAND / 2, z, sx, BAND, sz, ARMOUR), face)
		box(parent, "ArmourLine", x, BAND + LINE_HEIGHT / 2, z, sx, LINE_HEIGHT, sz, PAINT)
	end
	local inX, inZ = HALF_X - 0.5, HALF_Z - 0.5
	band(Enum.NormalId.Back, -inX, inX, -inZ, -inZ + BAND_DEPTH)
	-- The story hangs a paper on the front wall at x 12.5, just off this face.
	band(Enum.NormalId.Front, -inX, -7.4, inZ - BAND_DEPTH, inZ)
	band(Enum.NormalId.Front, 7.4, inX, inZ - BAND_DEPTH, inZ)
	-- Left. Another paper hangs right on the concrete at z 12, so that bay has
	-- no plate.
	band(Enum.NormalId.Right, -inX, -inX + BAND_DEPTH, -inZ, 10.2)
	band(Enum.NormalId.Right, -inX, -inX + BAND_DEPTH, 14, inZ)
	-- Right, either side of the server room door.
	band(Enum.NormalId.Left, inX - BAND_DEPTH, inX, -inZ, -19.6)
	band(Enum.NormalId.Left, inX - BAND_DEPTH, inX, -8.4, 0.4)
	band(Enum.NormalId.Left, inX - BAND_DEPTH, inX, 9.1, inZ)
end

-- Conduit up from the wall consoles, and one square duct along the ceiling.
local function dressServices(parent: Instance)
	for _, spot in { Vector2.new(-41, -4), Vector2.new(41, -4), Vector2.new(41, 14) } do
		for _, dz in { -2.45, 2.45 } do
			metal(rod(parent, "Conduit", Vector3.new(spot.X, 12.5, spot.Y + dz), Vector3.new(spot.X, 21.4, spot.Y + dz), 0.35, METAL))
		end
	end
	for side = -1, 1, 2 do
		for _, dx in { -2.45, 2.45 } do
			local x = side * 27 + dx
			metal(rod(parent, "Conduit", Vector3.new(x, 12.5, 33), Vector3.new(x, 19.5, 33), 0.35, METAL))
		end
		metal(rod(parent, "Conduit", Vector3.new(side * 7.5, 19.5, 33.2), Vector3.new(side * 41.4, 19.5, 33.2), 0.5, METAL))
	end

	metal(box(parent, "Duct", -35, 22.8, 0, 3, 2.2, HALF_Z * 2 - 2, METAL))
	for _, z in { -25, -10, 10, 25 } do
		metal(box(parent, "DuctJoint", -35, 22.8, z, 3.3, 2.3, 0.35, TRIM))
	end
	for _, z in { -17, 0, 17 } do
		box(parent, "DuctGrille", -35, 21.68, z, 2, 0.1, 3, BLACK)
	end
end

-- Turns each plain light panel into a steel fitting with four narrow strips.
-- The panel itself is left alone, because the light show and the locker's fuse
-- work it.
local function dressCeilingLights(parent: Instance, room: Model)
	local lights = room:FindFirstChild("CeilingLights")
	if not lights then
		return
	end
	for _, panel in lights:GetDescendants() do
		if not panel:IsA("BasePart") then
			continue
		end
		local at = panel.Position
		for _, dz in { -3.12, 3.12 } do
			metal(box(parent, "LightRim", at.X, at.Y - 0.1, at.Z + dz, 10.4, 0.7, 0.25, DARK))
		end
		local gui = Kit.face(panel, Enum.NormalId.Bottom, 20, 1)
		gui.MaxDistance = FINE_DISTANCE
		for _, bar in { { 0, 8 }, { 22, 16 }, { 52, 16 }, { 82, 16 }, { 112, 8 } } do
			Kit.rect(gui, 0, bar[1], 200, bar[2], TRIM)
		end
		for _, x in { 0, 97, 194 } do
			Kit.rect(gui, x, 0, 6, 120, TRIM)
		end
	end
end

local function dressFloor(parent: Instance)
	local floor = Workspace:FindFirstChild("Floor")
	if floor and floor:IsA("BasePart") then
		floor.Color = FLOOR
		floor.Material = Enum.Material.Concrete
		floor.MaterialVariant = "BunkerFloor"
		-- Slab joints, and scuffs from boots and trolleys.
		local gui = Kit.face(floor, Enum.NormalId.Top, 10, 1)
		gui.MaxDistance = FINE_DISTANCE
		local width, depth = floor.Size.X * 10, floor.Size.Z * 10
		for index = -4, 4 do
			Kit.rect(gui, width / 2 + index * 80, 0, 1, depth, STAIN)
		end
		for index = -3, 3 do
			Kit.rect(gui, 0, depth / 2 + index * 80, width, 1, STAIN)
		end
		local random = Random.new(12)
		for _ = 1, 45 do
			local x, y = random:NextNumber(40, width - 100), random:NextNumber(40, depth - 60)
			local scuff = Kit.rect(gui, x, y, random:NextNumber(12, 55), random:NextNumber(1, 4), STAIN)
			scuff.Rotation = random:NextNumber(0, 180)
			scuff.BackgroundTransparency = random:NextNumber(0.55, 0.8)
		end
	end

	-- A lane in from the garage, and a line around the platform.
	for _, x in { -6, 6 } do
		box(parent, "FloorPaint", x, 0.015, 20.5, 0.3, 0.03, 21, PAINT)
	end
	local center = Vector3.new(Config.TablePosition.X, 0.01, Config.TablePosition.Z)
	Kit.ring(parent, "FloorPaint", center, 13.3, 20, 0.02, 0.25, WHITE_PAINT)
	-- Black and yellow across the garage threshold, short of the shutter.
	local sill = box(parent, "Threshold", 0, 0.02, 31.9, 12, 0.04, 1.2, Kit.HAZARD)
	local stripes = Kit.face(sill, Enum.NormalId.Top, 20, 1)
	for x = 0, 239, 36 do
		Kit.rect(stripes, x, 0, math.min(18, 240 - x), 24, BLACK)
	end

	-- An unseen plate that carries paint.
	local function plate(cframe: CFrame, width: number, depth: number): SurfaceGui
		local p = part(parent, "FloorMark", Vector3.new(width, 0.02, depth), cframe, FLOOR)
		p.Transparency = 1
		return Kit.face(p, Enum.NormalId.Top, 20, 1)
	end
	for index, info in Config.Stations do
		local base = CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)
		Kit.lettering(plate(base * CFrame.new(-3.2, 0.02, 5.4), 4, 3), string.format("%02d", index), 0, 1, PAINT)
	end
	-- A box in front of each wall console: x, z and turn, as in Crisis.luau.
	-- In the bigger base only DOORS is still in here.
	for _, spot in if Config.BiggerBase then { { 27, 32.6, 0 } } else { { -40.6, -4, -90 }, { 40.6, 14, 90 }, { 40.6, -4, 90 }, { -27, 32.6, 0 }, { 27, 32.6, 0 } } do
		local base = CFrame.new(spot[1], 0, spot[2]) * CFrame.Angles(0, math.rad(spot[3]), 0)
		-- Turned about, so it reads for someone walking up to the console.
		local gui = plate(base * CFrame.new(0, 0.02, -3.8) * CFrame.Angles(0, math.pi, 0), 6.4, 4.4)
		Kit.rect(gui, 0, 0, 128, 4, PAINT)
		Kit.rect(gui, 0, 84, 128, 4, PAINT)
		Kit.rect(gui, 0, 0, 4, 88, PAINT)
		Kit.rect(gui, 124, 0, 4, 88, PAINT)
		Kit.lettering(gui, "KEEP CLEAR", 0.34, 0.32, PAINT)
	end
end

-- `spot` is on the wall and `toward` points into the room.
local function sign(parent: Instance, spot: Vector3, toward: Vector3, title: string, lines: { string })
	local middle = spot + toward * 0.08
	local board = part(parent, "WarningSign", Vector3.new(4.4, 2.8, 0.14), CFrame.lookAt(middle, middle + toward), BOARD)
	local gui = Kit.face(board, Enum.NormalId.Front, 40, 1)
	Kit.rect(gui, 5, 5, 166, 38, INK)
	Kit.lettering(gui, title, 0.07, 0.29, PAINT)
	local each = 0.56 / #lines
	for index, line in lines do
		Kit.lettering(gui, line, 0.42 + (index - 1) * each, each * 0.94, INK)
	end
end

local function dressSigns(parent: Instance)
	local wallX, wallZ = HALF_X - 0.5, HALF_Z - 0.5
	sign(parent, Vector3.new(-17.4, 9.4, wallZ), -Vector3.zAxis, "WARNING", { "RESTRICTED AREA" })
	sign(parent, Vector3.new(17.4, 9.4, wallZ), -Vector3.zAxis, "NOTICE", { "NO PHOTOGRAPHY" })
	sign(parent, Vector3.new(wallX, 9.4, -24), -Vector3.xAxis, "WARNING", { "RESTRICTED AREA" })

	-- Zone marks sprayed straight on the concrete: where, which way, what.
	local marks: { { spot: Vector3, toward: Vector3, text: string } } = {
		{ spot = Vector3.new(-27, 15.6, wallZ), toward = -Vector3.zAxis, text = "BAY 1" },
		{ spot = Vector3.new(27, 15.6, wallZ), toward = -Vector3.zAxis, text = "BAY 2" },
		{ spot = Vector3.new(-wallX, 15.6, -14.25), toward = Vector3.xAxis, text = "ZONE A" },
		{ spot = Vector3.new(wallX, 15.6, 4.75), toward = -Vector3.xAxis, text = if Config.BiggerBase then "LEVEL B" else "WATER" },
	}
	for _, mark in marks do
		local middle = mark.spot + mark.toward * 0.04
		local p = part(parent, "Stencil", Vector3.new(4.2, 2.6, 0.04), CFrame.lookAt(middle, middle + mark.toward), BOARD)
		p.Transparency = 1
		Kit.lettering(Kit.face(p, Enum.NormalId.Front, 30, 1), mark.text, 0, 1, STAIN)
	end
end

function BaseDecor.build(parent: Instance, room: Model)
	dressWalls(parent, room)
	dressServices(parent)
	dressCeilingLights(parent, room)
	dressFloor(parent)
	dressSigns(parent)
end

return BaseDecor
