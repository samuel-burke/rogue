--!strict
-- The roof: the big dish, two lattice towers, the low wall's lamps, vents, a
-- painted walkway, the uplink terminal and the dark city behind.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)

local TRIM, DARK, BLACK, METAL, PALE = Kit.TRIM, Kit.DARK, Kit.BLACK, Kit.METAL, Kit.PALE
local RED_GLOW, CABLE = Kit.RED_GLOW, Kit.CABLE
local box, rod, disc, solid, neon, metal = Kit.box, Kit.rod, Kit.disc, Kit.solid, Kit.neon, Kit.metal

local BEACON = Color3.fromRGB(255, 70, 55)
local DECK = Color3.fromRGB(128, 138, 154)
local PAINT = Color3.fromRGB(215, 170, 65)
-- Lighter than black, but still a night skyline.
local CITY = Color3.fromRGB(46, 56, 78)

local RoofDecor = {}

-- The shell, struts and feed go wherever the dish goes, so they stay on it
-- when the server turns it.
local function dressDish(parent: Instance, room: Model, top: number)
	local panel = Config.RoofPanelPosition
	local mast = Vector3.new(panel.X - 14, top, panel.Z - 8)
	solid(disc(parent, "DishBase", 8.4, 1.2, mast, TRIM))
	metal(solid(disc(parent, "DishColumn", 3, 8.8, mast + Vector3.new(0, 1.2, 0), METAL)))
	box(parent, "DishYoke", mast.X, top + 10.8, mast.Z, 2.4, 2.2, 2.4, DARK)

	local roof = room:FindFirstChild("Roof")
	local dish = roof and roof:FindFirstChild("Dish") :: BasePart?
	if not dish then
		return
	end

	-- The dish is a cylinder, so its own X axis points out of its face.
	local shell = Kit.part(parent, "DishShell", Vector3.new(0.5, 16, 16), dish.CFrame * CFrame.new(-0.45, 0, 0), PALE)
	shell.Shape = Enum.PartType.Cylinder

	local tip = dish.CFrame:PointToWorldSpace(Vector3.new(6.5, 0, 0))
	local followers: { BasePart } = { shell }
	for index = 0, 2 do
		local angle = index / 3 * math.pi * 2 + 0.5
		local rim = dish.CFrame:PointToWorldSpace(Vector3.new(-0.2, math.cos(angle) * 6.8, math.sin(angle) * 6.8))
		table.insert(followers, metal(rod(parent, "DishStrut", rim, tip, 0.25, METAL)))
	end
	local feed = neon(box(parent, "DishFeed", tip.X, tip.Y, tip.Z, 0.9, 0.9, 0.9, BEACON))
	Kit.light(feed, 16, 1.4, BEACON)
	table.insert(followers, feed)

	local offsets = {}
	for index, follower in followers do
		offsets[index] = dish.CFrame:ToObjectSpace(follower.CFrame)
	end
	dish:GetPropertyChangedSignal("CFrame"):Connect(function()
		for index, follower in followers do
			follower.CFrame = dish.CFrame * offsets[index]
		end
	end)
end

local function dressTowers(parent: Instance, top: number)
	for _, spot in { Vector2.new(-38.5, -30), Vector2.new(24, -30) } do
		local x, z = spot.X, spot.Y
		for dx = -1, 1, 2 do
			for dz = -1, 1, 2 do
				metal(box(parent, "MastLeg", x + dx, top + 10, z + dz, 0.22, 20, 0.22, METAL))
			end
		end
		for level = 1, 4 do
			box(parent, "MastBrace", x, top + level * 4.5, z, 2.2, 0.18, 2.2, DARK)
			-- Zigzag braces on the face towards the roof.
			local side = if level % 2 == 0 then 1 else -1
			local low = Vector3.new(x - side, top + (level - 1) * 4.5, z + 1)
			local high = Vector3.new(x + side, top + level * 4.5, z + 1)
			metal(rod(parent, "MastDiagonal", low, high, 0.14, METAL))
		end
		local beacon = neon(box(parent, "Beacon", x, top + 20.4, z, 0.9, 0.9, 0.9, BEACON))
		Kit.light(beacon, 14, 1.5, BEACON)
	end
end

-- A cabinet around the roof panel's screen. It stays behind the screen's face.
local function dressUplink(parent: Instance, top: number)
	local panel = Config.RoofPanelPosition
	local x, z = panel.X, panel.Z
	solid(box(parent, "UplinkPlinth", x, top + 1.2, z - 0.15, 7.2, 2.4, 1.5, TRIM))
	solid(box(parent, "UplinkCabinet", x, top + 5.05, z - 0.55, 7.2, 5.3, 0.9, TRIM))
	local hood = box(parent, "UplinkHood", x, top + 7.9, z - 0.1, 7.8, 0.4, 2.2, DARK)
	Kit.light(hood, 7, 0.6, Color3.fromRGB(255, 190, 120))
	local green = Color3.fromRGB(110, 205, 150)
	for index, color in { green, green, Kit.HAZARD } do
		neon(box(parent, "UplinkLamp", x + (index - 2) * 1.8, top + 1.5, z + 0.62, 0.5, 0.5, 0.08, color))
	end
end

-- From the ladder to the front of the panel, clear of the roof lamps.
local function dressWalkway(parent: Instance, top: number)
	box(parent, "Walkway", 20.5, top + 0.02, 20, 19, 0.04, 3, DECK)
	for _, z in { 18.5, 21.5 } do
		box(parent, "WalkwayLine", 20.5, top + 0.05, z, 19, 0.04, 0.2, PAINT)
	end
	box(parent, "Walkway", 11, top + 0.03, 11.25, 3, 0.04, 14.5, DECK)
	for _, x in { 9.5, 12.5 } do
		box(parent, "WalkwayLine", x, top + 0.06, 11.25, 0.2, 0.04, 14.5, PAINT)
	end
end

local function dressEdges(parent: Instance, top: number)
	local halfX, halfZ = Config.RoomSize.X / 2, Config.RoomSize.Z / 2
	local function lamp(x: number, z: number)
		neon(box(parent, "EdgeLamp", x, top + 4.15, z, 0.35, 0.3, 0.35, BEACON))
	end
	for index = -4, 4 do
		lamp(index * 8, -halfZ)
	end
	for _, x in { -30, -10, 10, 30 } do
		lamp(x, halfZ)
	end
	for _, z in { -17, 0, 17 } do
		lamp(-halfX, z)
		lamp(halfX, z)
	end
end

-- A mostly dark city behind the base: { x, z, width, top }.
local function dressCity(parent: Instance)
	local towers = {
		{ -95, -120, 22, 52 },
		{ -62, -150, 18, 70 },
		{ -30, -135, 24, 40 },
		{ 4, -165, 20, 78 },
		{ 38, -125, 16, 48 },
		{ 70, -150, 24, 64 },
	}
	local random = Random.new(8)
	local lit = Color3.fromRGB(220, 180, 115)
	for _, tower in towers do
		local x, z, width, peak = tower[1], tower[2], tower[3], tower[4]
		local block = box(parent, "Tower", x, (peak - 20) / 2, z, width, peak + 20, width, CITY)
		-- Lit windows in the top part of the face towards the base.
		local gui = Kit.face(block, Enum.NormalId.Back, 5, 0)
		for _ = 1, 14 do
			local column = random:NextInteger(1, width // 3 - 1)
			local row = random:NextInteger(1, 10)
			Kit.rect(gui, column * 15, row * 18, 7, 7, lit)
		end
	end
end

function RoofDecor.build(parent: Instance, room: Model)
	local top = Config.RoomSize.Y + 1

	for _, spot in { Vector2.new(18, -20), Vector2.new(27, -10), Vector2.new(-28, 16) } do
		solid(box(parent, "Vent", spot.X, top + 1.5, spot.Y, 5, 3, 4, TRIM))
		box(parent, "VentGrille", spot.X, top + 1.6, spot.Y + 2.05, 4, 1.8, 0.1, BLACK)
	end

	-- The uplink cable from the panel to the base of the dish.
	local panel = Config.RoofPanelPosition
	local points = {
		Vector3.new(panel.X, top + 0.2, panel.Z - 0.9),
		Vector3.new(panel.X - 3, top + 0.2, panel.Z - 4),
		Vector3.new(panel.X - 9, top + 0.2, panel.Z - 5),
		Vector3.new(panel.X - 14, top + 0.2, panel.Z - 7.3),
	}
	for index = 1, #points - 1 do
		rod(parent, "Cable", points[index], points[index + 1], 0.4, CABLE)
	end

	dressDish(parent, room, top)
	dressTowers(parent, top)
	dressUplink(parent, top)
	dressWalkway(parent, top)
	dressEdges(parent, top)
	dressCity(parent)
end

return RoofDecor
