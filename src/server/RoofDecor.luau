--!strict
-- The roof: the big dish, two lattice towers, the low wall's lamps, vents, a
-- painted walkway, the uplink terminal and the dark city behind.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)

local TRIM, DARK, BLACK = Kit.TRIM, Kit.DARK, Kit.BLACK
local RED_GLOW, CABLE = Kit.RED_GLOW, Kit.CABLE
local box, rod, disc, solid, neon = Kit.box, Kit.rod, Kit.disc, Kit.solid, Kit.neon

local BEACON = Color3.fromRGB(255, 70, 55)
local DECK = Color3.fromRGB(128, 138, 154)
local PAINT = Color3.fromRGB(215, 170, 65)
-- Lighter than black, but still a night skyline.
local CITY = Color3.fromRGB(46, 56, 78)

local RoofDecor = {}

-- The server turns the Dish part, which nobody sees, and the model goes with it.
local function dressDish(parent: Instance, room: Model, top: number)
	local panel = Config.RoofPanelPosition
	local mast = Vector3.new(panel.X - 14, top, panel.Z - 8)
	local quarter = CFrame.Angles(0, -math.pi / 2, 0)
	Props.place("DishMount", parent, CFrame.new(mast) * quarter)
	local base = solid(disc(parent, "DishBase", 7.6, 3, mast, TRIM))
	base.Transparency = 1
	base.CastShadow = false

	local roof = room:FindFirstChild("Roof")
	for _, name in { "Mast", "Dish", "PanelPost" } do
		local old = roof and roof:FindFirstChild(name)
		if old and old:IsA("BasePart") then
			old.Transparency = 1
			old.CastShadow = false
			if name == "Dish" then
				local head = Props.fit("DishHead", old, quarter, BEACON)
				local feed = head and head:FindFirstChild("Glow")
				if feed then
					Kit.light(feed :: BasePart, 16, 1.4, BEACON)
				end
			end
		end
	end
end

local function dressTowers(parent: Instance, top: number)
	for _, spot in { Vector2.new(-38.5, -30), Vector2.new(24, -30) } do
		local mast = Props.place("AntennaMast", parent, CFrame.new(spot.X, top, spot.Y) * CFrame.Angles(0, math.pi, 0), BEACON)
		local beacon = mast and mast:FindFirstChild("Glow")
		if beacon then
			Kit.light(beacon :: BasePart, 14, 1.5, BEACON)
		end
	end
end

-- A cabinet around the roof panel's screen. It stays behind the screen's face.
local function dressUplink(parent: Instance, top: number)
	local panel = Config.RoofPanelPosition
	local x, z = panel.X, panel.Z
	local prop = Props.place("UplinkCabinet", parent, CFrame.new(x, top, z) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(255, 190, 120))
	local hood = prop and prop:FindFirstChild("Glow")
	if hood then
		Kit.light(hood :: BasePart, 7, 0.6, Color3.fromRGB(255, 190, 120))
	end
	local body = solid(box(parent, "UplinkBody", x, top + 4, z - 0.7, 7.2, 8, 1.4, TRIM))
	body.Transparency = 1
	body.CastShadow = false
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
		Props.place("RoofVent", parent, CFrame.new(spot.X, top, spot.Y) * CFrame.Angles(0, math.pi, 0))
		local body = solid(box(parent, "Vent", spot.X, top + 1.5, spot.Y, 5, 3, 4, TRIM))
		body.Transparency = 1
		body.CastShadow = false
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
	-- With the wide map there are hills right behind the base (World.luau has the city).
	if not Config.WideMap then
		dressCity(parent)
	end
end

return RoofDecor
