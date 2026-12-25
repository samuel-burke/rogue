--!strict
-- The basement under the hall: power house, cooling hall and food store around
-- the water room (WaterRoom.luau, moved down), the two stairs and the pole.
-- Every size and place comes from Base.luau. Runs after the hall and the ground
-- are there, and cuts its openings into them.
--
-- The machines come from SystemsDecor.luau and the consoles from Crisis.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Base = require(ReplicatedStorage.Shared.Base)
local Cut = require(script.Parent.Cut)
local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)
local WaterRoom = require(script.Parent.WaterRoom)

type Box = Base.Box

local solid, metal, neon = Kit.solid, Kit.metal, Kit.neon

local WALL = Color3.fromRGB(126, 127, 122)
local FLOOR = Color3.fromRGB(94, 95, 92)
local LID_COLOR = Color3.fromRGB(98, 99, 95)
local STEP = Color3.fromRGB(112, 113, 108)
local GROUND = Color3.fromRGB(150, 160, 160) -- as in Outside.luau
local WHITE = Color3.fromRGB(255, 240, 214)
local BRASS = Color3.fromRGB(190, 150, 74)
local PIPE = Color3.fromRGB(62, 104, 108)
local BOARD = Color3.fromRGB(208, 206, 194)
local INK = Color3.fromRGB(42, 43, 42)
local PALLET = Color3.fromRGB(122, 98, 66)
local TINS = Color3.fromRGB(150, 146, 128)

local DOWN, LID = Base.DOWN, Base.LID
local HALF = DOWN / 2 -- the landing on the main stairs

local Basement = {}

local function boxOf(place: string): Box
	for _, room in Base.Rooms do
		if room.place == place then
			return room.box
		end
	end
	error("no room " .. place)
end

local doors: { [string]: Base.Door } = {}
for _, door in Base.Doors do
	doors[door.name] = door
end

local function block(parent: Instance, name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3): Part
	local p = solid(Kit.part(parent, name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color))
	p.Material = Enum.Material.Concrete
	return p
end

local function unseen(p: Part): Part
	p.Transparency = 1
	p.CastShadow = false
	return p
end

-- SHELL --------------------------------------------------------------------------

-- A wall with every doorway of Base.Doors that goes through it.
local function wall(parent: Instance, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number)
	local pieces = { block(parent, "Wall", x0, x1, y0, y1, z0, z1, WALL) }
	for _, door in Base.Doors do
		local left = {}
		for _, piece in pieces do
			for _, rest in Cut.box(piece, door.hole) do
				table.insert(left, rest)
			end
		end
		pieces = left
	end
end

local function floor(parent: Instance, x0: number, x1: number, z0: number, z1: number)
	block(parent, "Floor", x0, x1, DOWN - 1, DOWN, z0, z1, FLOOR).MaterialVariant = "BunkerFloor"
end

local function lid(parent: Instance, x0: number, x1: number, z0: number, z1: number)
	Cut.box(block(parent, "Lid", x0, x1, LID, LID + 1, z0, z1, LID_COLOR), doors.Pole.hole)
end

local function buildRooms(parent: Instance)
	local power, cooling, food, water = boxOf("POWER"), boxOf("COOLING"), boxOf("FOOD"), boxOf("WATER")
	local y0, y1 = DOWN - 1, LID + 1
	-- Between two rooms the wall is one stud, and each floor stops in the middle.
	local east, west = power.x0, food.x1 + 0.5
	floor(parent, food.x0 - 1, west, food.z0 - 1, food.z1 + 1)
	floor(parent, west, east, cooling.z0 - 1, cooling.z1 + 1)
	floor(parent, east, power.x1 + 0.25, power.z0, power.z1 + 1)
	lid(parent, food.x0 - 1, west, food.z0 - 1, food.z1 + 1)
	lid(parent, west, east, cooling.z0 - 1, cooling.z1 + 1)
	lid(parent, east, power.x1 + 0.5, power.z0, power.z1 + 1)

	-- The water room brings three walls of its own, not the one with its doorway.
	wall(parent, cooling.x1, east, y0, y1, cooling.z0 - 1, power.z1 + 1)
	wall(parent, food.x1, cooling.x0, y0, y1, cooling.z0 - 1, cooling.z1 + 1)
	wall(parent, food.x0 - 1, water.x0, y0, y1, food.z0 - 1, food.z0)
	wall(parent, food.x0 - 1, food.x0, y0, y1, food.z0, food.z1 + 1)
	wall(parent, food.x0, food.x1, y0, y1, food.z1, food.z1 + 1)
	wall(parent, cooling.x0, cooling.x1, y0, y1, cooling.z1, cooling.z1 + 1)
	wall(parent, east, power.x1 + 1, y0, y1, power.z1, power.z1 + 1)
	-- Against the stairs, where there are stairs, it is thinner.
	local stairs = boxOf("STAIRS")
	wall(parent, power.x1, stairs.x0, y0, 0, stairs.z0 - 1, stairs.z1 + 1)
	wall(parent, power.x1, power.x1 + 1, y0, y1, stairs.z1 + 1, power.z1)
end

-- STAIRS -------------------------------------------------------------------------

-- Bars to hold on to, and one unseen wall behind them so nobody goes over.
local function rail(parent: Instance, from: Vector3, to: Vector3)
	local up = Vector3.yAxis
	local length = (to - from).Magnitude
	unseen(solid(Kit.part(parent, "RailStop", Vector3.new(0.3, 3.8, length), CFrame.lookAt((from + to) / 2, to) + up * 1.9, Kit.DARK)))
	for _, height in { 1.8, 3.4 } do
		metal(Kit.rod(parent, "Rail", from + up * height, to + up * height, 0.26, Kit.METAL))
	end
	local count = math.max(1, math.round(length / 4))
	for index = 0, count do
		local foot = from:Lerp(to, index / count)
		metal(Kit.rod(parent, "RailPost", foot, foot + up * 3.4, 0.26, Kit.DARK))
	end
end

-- A sloping slab to walk on, with steps on it that are only for the eye, so
-- nobody stumbles. Flights run along x.
local function flight(parent: Instance, info: Base.Flight, width: number, middleZ: number)
	local from = Vector3.new(info.from.X, info.from.Y, middleZ)
	local to = Vector3.new(info.to.X, info.to.Y, middleZ)
	local along = to - from
	local face = CFrame.lookAt((from + to) / 2, to)
	local slab = solid(Kit.part(parent, "Flight", Vector3.new(width, 1, along.Magnitude), face * CFrame.new(0, -0.5, 0), STEP))
	slab.Material = Enum.Material.Concrete
	local run, drop = to.X - from.X, to.Y - from.Y
	local count = math.round(math.abs(run))
	for index = 0, count - 1 do
		local middle = (index + 0.5) / count
		local top = from.Y + drop * middle
		local x = from.X + run * middle
		local depth = math.abs(run) / count
		local step = Kit.box(parent, "Step", x, top - 0.45, middleZ, depth, 0.9, width, STEP)
		step.Material = Enum.Material.Concrete
		Kit.box(parent, "StepEdge", x + math.sign(run) * (depth / 2 - 0.06), top - 0.05, middleZ, 0.16, 0.14, width, Kit.HAZARD)
	end
end

local function buildMainStairs(parent: Instance)
	local box = boxOf("STAIRS")
	local first, second = Base.Flights[1], Base.Flights[2]
	-- What was the water room's shell, now down to the basement.
	block(parent, "Wall", box.x1, box.x1 + 1, DOWN - 1, box.y1, box.z0 - 1, box.z1 + 1, WALL)
	block(parent, "Wall", box.x0, box.x1, DOWN - 1, box.y1, box.z0 - 1, box.z0, WALL)
	block(parent, "Wall", box.x0, box.x1, DOWN - 1, box.y1, box.z1, box.z1 + 1, WALL)
	block(parent, "Lid", box.x0, box.x1 + 1, box.y1, box.y1 + 1, box.z0 - 1, box.z1 + 1, LID_COLOR)
	floor(parent, box.x0 - 0.25, box.x1, box.z0, box.z1)

	-- In from the hall, a landing half way, and rails wherever there is a drop.
	local z0, z1 = first.from.Z - first.width / 2, first.from.Z + first.width / 2
	local z2, z3 = second.from.Z - second.width / 2, second.from.Z + second.width / 2
	local x0, x1 = first.from.X, first.to.X
	block(parent, "Landing", box.x0 - 0.5, x0, -1, 0, z0 - 0.5, z1 + 0.5, FLOOR)
	block(parent, "Landing", x1, box.x1, HALF - 1, HALF, z0 - 0.5, z3 + 0.5, FLOOR)
	flight(parent, first, first.width, first.from.Z)
	flight(parent, second, second.width, second.from.Z)
	for _, z in { z0 - 0.2, z1 + 0.2 } do
		rail(parent, Vector3.new(box.x0, 0, z), Vector3.new(x0, 0, z))
		rail(parent, Vector3.new(x0, 0, z), Vector3.new(x1, HALF, z))
	end
	for _, z in { z2 - 0.2, z3 + 0.2 } do
		rail(parent, Vector3.new(x1, HALF, z), Vector3.new(x0, DOWN, z))
	end
	rail(parent, Vector3.new(x1, HALF, z0 - 0.3), Vector3.new(box.x1, HALF, z0 - 0.3))
	rail(parent, Vector3.new(x1, HALF, z3 + 0.3), Vector3.new(box.x1, HALF, z3 + 0.3))
	rail(parent, Vector3.new(x1, HALF, z1 + 0.2), Vector3.new(x1, HALF, z2 - 0.2))
	-- The landing stands on two posts.
	for _, z in { z0 + 0.6, z3 - 0.6 } do
		metal(solid(Kit.box(parent, "Post", x1 + 1, (DOWN + HALF - 1) / 2, z, 0.8, HALF - 1 - DOWN, 0.8, Kit.DARK)))
	end
	-- Mains that went to the water room run on down the shaft.
	for _, x in { 50, 53.4, 56.8 } do
		WaterRoom.pipe(parent, Vector3.new(x, DOWN, box.z1 - 1.4), Vector3.new(x, box.y1, box.z1 - 1.4))
	end
end

local SHED_END = -20 -- further on, the stairs are deep enough to have the ground above them

local function buildBackStairs(parent: Instance)
	local box = boxOf("BACKSTAIRS")
	local info = Base.Flights[3]
	local middle = (box.z0 + box.z1) / 2
	local y0, top = DOWN - 1, -0.1 -- level with the ground outside
	block(parent, "Landing", box.x0 - 1, info.from.X, -1, 0, box.z0 - 1, box.z1 + 1, FLOOR)
	flight(parent, info, box.z1 - box.z0, middle)
	floor(parent, info.to.X, box.x1, box.z0, box.z1)

	-- Outer wall and ends.
	block(parent, "Wall", box.x0 - 1, box.x0, y0, box.y1, box.z0 - 1, box.z1 + 0.5, WALL)
	block(parent, "Wall", box.x0, SHED_END, y0, box.y1, box.z0 - 1, box.z0, WALL)
	block(parent, "Wall", SHED_END, box.x1 + 1, y0, LID + 0.1, box.z0 - 1, box.z0, WALL)
	block(parent, "Wall", box.x1, box.x1 + 1, y0, LID + 0.1, box.z0, box.z1 + 1, WALL)
	-- Beside the hall: thinner above the floor, where the hall's own wall stands.
	wall(parent, box.x0, SHED_END, 0, box.y1, box.z1, box.z1 + 0.5)
	wall(parent, box.x0, box.x1, y0, -1, box.z1, box.z1 + 1)
	-- A flat roof on the part above the ground, and the yard goes on over the rest.
	block(parent, "Lid", box.x0 - 1, SHED_END + 1, box.y1, box.y1 + 1, box.z0 - 1, box.z1 + 0.5, LID_COLOR)
	block(parent, "Wall", SHED_END, SHED_END + 1, top, box.y1, box.z0 - 1, box.z1 + 0.5, WALL)
	block(parent, "Ground", SHED_END, box.x1 + 1, LID + 0.1, top, box.z0 - 1, box.z1 + 1, GROUND).Material = Enum.Material.Ground

	-- The short way through the foundations to the cooling hall.
	local hole = doors.BackFoot.hole
	local z0, z1 = box.z1 + 1, boxOf("COOLING").z0 - 1
	floor(parent, hole.x0 - 1, hole.x1 + 1, box.z1, z1)
	block(parent, "Wall", hole.x0 - 1, hole.x0, DOWN, hole.y1, z0, z1, WALL)
	block(parent, "Wall", hole.x1, hole.x1 + 1, DOWN, hole.y1, z0, z1, WALL)
	block(parent, "Lid", hole.x0 - 1, hole.x1 + 1, hole.y1, hole.y1 + 1, z0, z1, LID_COLOR)

	-- A handrail along the outer wall.
	local up = Vector3.yAxis * 3.2
	metal(Kit.rod(parent, "Rail", Vector3.new(info.from.X, 0, box.z0 + 0.4) + up, Vector3.new(info.to.X, DOWN, box.z0 + 0.4) + up, 0.3, Kit.METAL))
end

-- OPENINGS IN WHAT WAS THERE --------------------------------------------------------

local function openHall(room: Instance)
	-- The new doorway in the back wall goes through everything that hangs there.
	local back = doors.Back.hole
	Cut.all(room, { x0 = back.x0, x1 = back.x1, y0 = back.y0 - 0.5, y1 = back.y1, z0 = -34.6, z1 = -32.6 })
	-- The pole: the ceiling, which is the roof's floor, and the hall's own floor.
	for _, item in room:GetChildren() do
		if item.Name == "Ceiling" and item:IsA("Part") then
			Cut.box(item, doors.PoleTop.hole)
		end
	end
	local hall = Workspace:FindFirstChild("Floor")
	if hall and hall:IsA("Part") then
		Cut.box(hall, doors.Pole.hole)
	end
end

local function openGround()
	local outside = Workspace:FindFirstChild("Outside")
	if not outside then
		return
	end
	local stairs, back = boxOf("STAIRS"), boxOf("BACKSTAIRS")
	local pits = {
		{ x0 = -42, x1 = 42, y0 = -10, y1 = 0, z0 = -34, z1 = 34 },
		{ x0 = 42, x1 = stairs.x1 + 1, y0 = -10, y1 = 0, z0 = stairs.z0 - 1, z1 = stairs.z1 + 1 },
		{ x0 = back.x0 - 1, x1 = back.x1 + 1, y0 = -10, y1 = 0, z0 = back.z0 - 1, z1 = -34 },
	}
	for _, pit in pits do
		for _, item in outside:GetChildren() do
			if item.Name == "Ground" and item:IsA("Part") then
				Cut.box(item, pit)
			end
		end
	end
end

-- THE POLE --------------------------------------------------------------------------

-- It is only here to be seen and held. client/PoleSlide.luau does the sliding.
local function buildPole(parent: Instance)
	local pole = Base.Pole
	metal(Kit.rod(parent, "Pole", Vector3.new(pole.x, pole.foot, pole.z), Vector3.new(pole.x, pole.top, pole.z), 0.5, BRASS)).Reflectance = 0.1
	local foot = Vector3.new(pole.x, pole.foot, pole.z)
	Props.stand("PoleBase", parent, CFrame.new(foot), { Kit.disc(parent, "PoleFoot", 5, 0.5, foot, Kit.DARK) })
	-- Rails on three sides in the hall. The way in is from the north.
	local hole = doors.Pole.hole
	local x0, x1, z0, z1 = hole.x0 - 0.35, hole.x1 + 0.35, hole.z0, hole.z1 + 0.35
	rail(parent, Vector3.new(x0, 0, z0), Vector3.new(x0, 0, z1))
	rail(parent, Vector3.new(x1, 0, z0), Vector3.new(x1, 0, z1))
	rail(parent, Vector3.new(x0, 0, z1), Vector3.new(x1, 0, z1))
	Kit.box(parent, "PoleEdge", pole.x, 0.02, z0 - 0.4, hole.x1 - hole.x0, 0.04, 0.7, Kit.HAZARD)
	-- The edge of the cut floor.
	for _, x in { hole.x0 + 0.05, hole.x1 - 0.05 } do
		metal(Kit.box(parent, "PoleLip", x, -1, pole.z, 0.1, 2, hole.z1 - hole.z0, Kit.TRIM))
	end
	for _, z in { hole.z0 + 0.05, hole.z1 - 0.05 } do
		metal(Kit.box(parent, "PoleLip", pole.x, -1, z, hole.x1 - hole.x0, 2, 0.1, Kit.TRIM))
	end
end

-- WHAT TELLS YOU WHERE YOU ARE ---------------------------------------------------------

-- `spot` is on the wall and `toward` points at whoever reads it.
local function sign(parent: Instance, spot: Vector3, toward: Vector3, text: string)
	local middle = spot + toward * 0.1
	local board = Kit.part(parent, "DoorSign", Vector3.new(6.4, 1.5, 0.16), CFrame.lookAt(middle, middle + toward), INK)
	local gui = Kit.face(board, Enum.NormalId.Front, 40, 0.5)
	Kit.lettering(gui, text, 0.12, 0.76, BOARD)
end

local SIGNS: { { door: string, near: string?, far: string? } } = {
	-- What it says to someone on the near side, and on the far side.
	{ door = "Back", near = "BACK STAIRS", far = "COMMAND" },
	{ door = "BackFoot", near = "COOLING HALL", far = "BACK STAIRS" },
	{ door = "MainFoot", near = "POWER HOUSE", far = "STAIRS UP" },
	{ door = "Power", near = "POWER HOUSE", far = "COOLING HALL" },
	{ door = "Water", near = "WATER ROOM" },
	{ door = "Food", near = "FOOD STORE", far = "COOLING HALL" },
}

local function buildDoorways(parent: Instance)
	for _, info in SIGNS do
		local door = doors[info.door]
		local hole = door.hole
		local isAlongX = math.abs(door.far.X - door.near.X) > math.abs(door.far.Z - door.near.Z)
		local middle = Vector3.new((hole.x0 + hole.x1) / 2, hole.y0, (hole.z0 + hole.z1) / 2)
		local height = hole.y1 - hole.y0
		local thick = if isAlongX then hole.x1 - hole.x0 else hole.z1 - hole.z0
		-- The water room's doorway has a frame of its own.
		if info.door ~= "Water" then
			local wide = if isAlongX then hole.z1 - hole.z0 else hole.x1 - hole.x0
			local base = CFrame.new(middle) * CFrame.Angles(0, if isAlongX then math.pi / 2 else 0, 0)
			local blocks: { BasePart } = {}
			for side = -1, 1, 2 do
				table.insert(blocks, metal(solid(Kit.part(parent, "Jamb", Vector3.new(0.5, height, thick + 0.6), base * CFrame.new(side * (wide / 2 - 0.05), height / 2, 0), Kit.TRIM))))
			end
			table.insert(blocks, metal(Kit.part(parent, "Lintel", Vector3.new(wide, 0.5, thick + 0.6), base * CFrame.new(0, height - 0.15, 0), Kit.TRIM)))
			-- The model is for a wall one stud thick. A deep doorway has one at each end.
			if thick > 2 then
				Props.place("DoorFrame", parent, base * CFrame.new(0, 0, (thick - 1) / 2))
				Props.stand("DoorFrame", parent, base * CFrame.new(0, 0, (1 - thick) / 2), blocks)
			else
				Props.stretch(Props.stand("DoorFrame", parent, base, blocks), base, Vector3.new(1, 1, (thick + 0.6) / 1.6))
			end
		end
		local toNear = if isAlongX then Vector3.new(math.sign(door.near.X - middle.X), 0, 0) else Vector3.new(0, 0, math.sign(door.near.Z - middle.Z))
		local over = middle + Vector3.new(0, height + 2.2, 0) -- clear of the lugs on the frame
		if info.near then
			sign(parent, over + toNear * thick / 2, toNear, info.near)
		end
		if info.far then
			sign(parent, over - toNear * thick / 2, -toNear, info.far)
		end
	end
	-- In the hall, over the way to the main stairs, where WATER was sprayed.
	sign(parent, Vector3.new(41.5, 11.2, 4.75), -Vector3.xAxis, "BASEMENT")
end

-- A long lamp hung under a ceiling. It shines down, so not into the hall above.
local function lamp(parent: Instance, x: number, ceiling: number, z: number, length: number, isAlongX: boolean, strength: number)
	local function long(name: string, y: number, across: number, tall: number, run: number, color: Color3): Part
		return Kit.box(parent, name, x, y, z, if isAlongX then run else across, tall, if isAlongX then across else run, color)
	end
	local tray = metal(long("LampTray", ceiling - 1.3, 1.4, 0.3, length + 0.4, Kit.DARK))
	local rod = metal(long("LampRod", ceiling - 0.6, 0.2, 1.2, 0.2, Kit.METAL))
	local glow: BasePart = neon(long("Lamp", ceiling - 1.5, 0.7, 0.14, length, WHITE))
	local at = CFrame.new(x, ceiling, z) * CFrame.Angles(0, if isAlongX then 0 else math.pi / 2, 0)
	local prop = Props.stand("BayLamp", parent, at, { tray, rod, glow }, WHITE)
	Props.stretch(prop, at, Vector3.new((length + 0.4) / 9, 1, 1))
	glow = Props.layer(prop, "Glow") or glow
	-- Not a SurfaceLight, as in Room.luau: those take three times as long to draw.
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 150
	light.Range = 34
	light.Brightness = strength * 1.9
	light.Color = WHITE
	light.Shadows = false
	light.Parent = glow
	-- And a little all round, or the ceiling over the lamps is black.
	local around = Instance.new("PointLight")
	around.Range = 17
	around.Brightness = 0.55
	around.Color = WHITE
	around.Shadows = false
	around.Parent = glow
	glow:SetAttribute("RoomLamp", true) -- goes out with the power (client/Lights.luau)
end

local function buildLamps(parent: Instance)
	for _, spot in { { 21, 12, 12 }, { 30, 14, 16 }, { 38, 12, 12 } } do
		lamp(parent, spot[1], LID, spot[2], spot[3], false, 0.9)
	end
	for _, z in { -24, -8, 11 } do
		for _, x in { -3.5, 10.5 } do
			lamp(parent, x, LID, z, 9, false, 0.8)
		end
	end
	for _, z in { -24, -10.5 } do
		for _, x in { -29, -16 } do
			lamp(parent, x, LID, z, 9, true, 0.75)
		end
	end
	lamp(parent, 55, 18, 4.75, 12, true, 1)
	lamp(parent, 55, 18, 15, 12, true, 1)
	lamp(parent, 44.5, -1, 4.75, 5, false, 0.8) -- under the top landing
	lamp(parent, -38, 11, -40, 7, false, 0.9)
	lamp(parent, -27, 11, -40, 7, false, 0.9)
	lamp(parent, -9, LID, -40, 7, false, 0.9)
	lamp(parent, -0.5, LID, -40, 7, false, 0.9)
end

-- THINGS IN THE ROOMS ----------------------------------------------------------------------

-- Something from the models to bump into: the block is unseen while the model is
-- there. `at` is on the floor with its back to the wall and looks along -Z.
local function machine(parent: Instance, name: string, at: CFrame, size: Vector3, back: number)
	local body = solid(Kit.part(parent, name .. "Body", size, at * CFrame.new(0, size.Y / 2, back - size.Z / 2), Kit.DARK))
	if Props.place(name, parent, at) then
		unseen(body)
	end
end

local function dressPower(parent: Instance)
	local box = boxOf("POWER")
	machine(parent, "BreakerUnit", CFrame.new(33.6, DOWN, box.z1), Vector3.new(6.6, 9.6, 2.6), 0)
	machine(parent, "JunctionUnit", CFrame.new(box.x0, DOWN, 19.5) * CFrame.Angles(0, -math.pi / 2, 0), Vector3.new(5.6, 8.4, 2.2), 0)
	for _, z in { 5, 21 } do
		metal(Kit.box(parent, "Beam", (box.x0 + box.x1) / 2, LID - 0.7, z, box.x1 - box.x0, 1.4, 1, Kit.DARK))
	end
	-- Cable from the breakers to the machine, along the ceiling.
	local tray = { metal(Kit.box(parent, "Tray", 34.6, LID - 2, 12.5, 1.8, 0.2, 29, Kit.METAL)) }
	for _, x in { 34.1, 35 } do
		table.insert(tray, Kit.rod(parent, "Cable", Vector3.new(x, LID - 1.7, -2), Vector3.new(x, LID - 1.7, 27), 0.4, if x < 34.5 then Kit.CABLE else Kit.BLACK))
	end
	for index = 0, 4 do
		local at = CFrame.new(34.6, LID - 2.1, -2 + 5.8 * (index + 0.5))
		Props.stretch(Props.stand("CableTray", parent, at, if index == 0 then tray else {}), at, Vector3.new(1, 1, 5.8 / 6))
	end
	Kit.box(parent, "FloorPaint", 29, DOWN + 0.02, 5.6, 16, 0.04, 0.3, Kit.PAINT)
end

local function dressCooling(parent: Instance)
	local box = boxOf("COOLING")
	-- Two coolant tanks down the middle, joined overhead.
	for _, z in { -9.5, 1 } do
		local tank = metal(solid(Kit.disc(parent, "CoolantTank", 6, 11, Vector3.new(3.2, DOWN + 0.6, z), Color3.fromRGB(112, 132, 138))))
		tank.Reflectance = 0.05
		local blocks = { tank, Kit.disc(parent, "TankFoot", 6.8, 0.6, Vector3.new(3.2, DOWN, z), Kit.DARK) }
		for _, y in { 3, 9.6 } do
			table.insert(blocks, Kit.disc(parent, "TankBand", 6.2, 0.4, Vector3.new(3.2, DOWN + y, z), Kit.TRIM))
		end
		-- Its level glass looks at the way in from the back stairs, and the other one's
		-- at the way in from the power house.
		Props.stand("CoolantTank", parent, CFrame.new(3.2, DOWN, z) * CFrame.Angles(0, if z < 0 then 0 else -math.pi * 0.7, 0), blocks)
		metal(Kit.rod(parent, "Pipe", Vector3.new(3.2, DOWN + 11.4, z), Vector3.new(3.2, LID - 2.2, z), 1.3, PIPE))
	end
	WaterRoom.pipe(parent, Vector3.new(3.2, LID - 2.2, box.z0), Vector3.new(3.2, LID - 2.2, box.z1))
	metal(Kit.rod(parent, "Pipe", Vector3.new(3.2, LID - 2.2, -4), Vector3.new(box.x0, LID - 2.2, -4), 1.1, PIPE))
	machine(parent, "PumpUnit", CFrame.new(8.6, DOWN, box.z1 - 2.6), Vector3.new(8.6, 5, 4.4), 2.2)
	for _, z in { -17, 16 } do
		Props.place("FloorGrate", parent, CFrame.new(3.2, DOWN, z))
	end
end

-- Steel shelves with stores on them, along x. `faces` is where they are taken from.
local function shelves(parent: Instance, x0: number, x1: number, z: number, random: Random)
	local depth, tall = 2.6, 9
	unseen(solid(Kit.box(parent, "ShelfBody", (x0 + x1) / 2, DOWN + tall / 2, z, x1 - x0, tall, depth, Kit.DARK)))
	local kinds = { "RackBayA", "RackBayB", "RackBayC" }
	if Props.has(kinds[1]) and Props.has(kinds[2]) and Props.has(kinds[3]) then
		local count = math.round((x1 - x0) / 4.6)
		local wide = (x1 - x0) / count
		local first = random:NextInteger(0, 2)
		for index = 0, count - 1 do
			local at = CFrame.new(x0 + (index + 0.5) * wide, DOWN, z) * CFrame.Angles(0, if index % 2 == 0 then 0 else math.pi, 0)
			local bay = Props.place(kinds[(first + index) % 3 + 1], parent, at)
			Props.stretch(bay, at, Vector3.new(wide / 4.6, 1, 1))
		end
		return
	end
	for index = 0, math.round((x1 - x0) / 5) do
		local x = x0 + index * (x1 - x0) / math.round((x1 - x0) / 5)
		for _, side in { -1, 1 } do
			metal(Kit.box(parent, "ShelfPost", x, DOWN + tall / 2, z + side * (depth / 2 - 0.1), 0.25, tall, 0.2, Kit.PAINT))
		end
	end
	for _, y in { 0.4, 3.4, 6.4 } do
		metal(Kit.box(parent, "Shelf", (x0 + x1) / 2, DOWN + y, z, x1 - x0, 0.2, depth, Kit.METAL))
		local x = x0 + 0.5
		while x < x1 - 2.6 do
			local wide, high = random:NextNumber(1.6, 2.6), random:NextNumber(1.2, 2.3)
			if random:NextNumber() < 0.85 then
				Kit.box(parent, "Stores", x + wide / 2, DOWN + y + 0.1 + high / 2, z, wide, high, depth - 0.7, if random:NextNumber() < 0.5 then PALLET else TINS)
			end
			x += wide + random:NextNumber(0.15, 0.6)
		end
	end
end

local function dressFood(parent: Instance)
	local box = boxOf("FOOD")
	local random = Random.new(7)
	shelves(parent, -34, -11, box.z1 - 1.5, random)
	shelves(parent, -27, -13, -13.5, random)
	-- Walk-in freezers either side of the console.
	for _, x in { -32.4, -13 } do
		local cold = solid(Kit.box(parent, "Freezer", x, DOWN + 4.5, box.z0 + 2, 6, 9, 4, Color3.fromRGB(176, 184, 186)))
		cold.Material = Enum.Material.Metal
		local door = Kit.box(parent, "FreezerDoor", x, DOWN + 4.2, box.z0 + 4.05, 4.4, 7.6, 0.14, Color3.fromRGB(196, 203, 205))
		local handle = metal(Kit.box(parent, "FreezerHandle", x + 1.7, DOWN + 4.4, box.z0 + 4.25, 0.2, 1.6, 0.3, Kit.DARK))
		Props.stand("Freezer", parent, CFrame.new(x, DOWN, box.z0 + 2) * CFrame.Angles(0, math.pi, 0), { cold, door, handle })
	end
	-- The cold air's duct, to the fan's console.
	local duct = metal(Kit.box(parent, "Duct", (box.x0 + box.x1) / 2, LID - 1.4, -17.5, box.x1 - box.x0, 1.8, 2.2, Kit.METAL))
	local count = math.round((box.x1 - box.x0) / 6.75)
	local length = (box.x1 - box.x0) / count
	for index = 0, count - 1 do
		local at = CFrame.new(box.x0 + length * (index + 0.5), LID - 1.4, -17.5)
		Props.stretch(Props.stand("AirDuct", parent, at, if index == 0 then { duct } else {}), at, Vector3.new(length / 6.75, 1, 1))
	end
	for _, spot in { { -34, -18.2 }, { -34, -22.7 } } do
		Props.place("SupplyCrateLarge", parent, CFrame.new(spot[1], DOWN, spot[2]) * CFrame.Angles(0, math.pi / 2, 0))
	end
end

function Basement.build(room: Model)
	openHall(room)
	openGround()
	local model = Instance.new("Model")
	model.Name = "Basement"
	buildRooms(model)
	buildMainStairs(model)
	buildBackStairs(model)
	buildPole(model)
	buildDoorways(model)
	buildLamps(model)
	dressPower(model)
	dressCooling(model)
	dressFood(model)
	model.Parent = room
end

return Basement
