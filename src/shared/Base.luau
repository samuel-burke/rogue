--!strict
-- The base on three levels, in one list: every room, doorway, stair, console and
-- the pole, and how long it takes to run between them. Whatever builds a room,
-- moves a console or picks where EON strikes reads its numbers here, so the
-- walls and the rules cannot drift apart.
--
--   CONTROL   a glass room on the roof, around the ladder's opening
--   COMMAND   the hall, as it always was
--   POWER, COOLING, WATER, FOOD   the basement
--
-- `Config.BiggerBase` says whether it is there. While that is off the game is
-- as before and only the numbers are here.
--
-- Studs, Y up. The hall's floor is 0. A box is the free space inside a room: its
-- walls stand outside it. Points to walk to are 3 above their floor, where a
-- character's root is.
--
-- No `game` in here, so tests_pure/base.spec.luau can check it all.

export type Area = "CONTROL" | "COMMAND" | "POWER" | "COOLING" | "WATER" | "FOOD"
export type Place = Area | "STAIRS" | "BACKSTAIRS" | "SERVER" | "ROOF" | "OUTSIDE"
export type Box = { x0: number, x1: number, y0: number, y1: number, z0: number, z1: number }
export type Room = { place: Place, box: Box }
-- A doorway: a hole in a wall, and where to stand on each side of it.
export type Door = {
	name: string,
	from: Place,
	to: Place,
	hole: Box,
	near: Vector3, -- on the side of `from`
	far: Vector3,
	isOneWay: boolean?,
	studs: number?, -- if it takes longer than its length, as a climb does
}
-- One straight flight. It is `width` wide across its middle line.
export type Flight = { place: Place, from: Vector3, to: Vector3, width: number }
-- "Wall" is a cabinet (Crisis.luau's wallConsole), and looks along its -Z.
-- "Desk" is a station (Room.luau's buildStation), and the player stands at +Z.
export type Console = { area: Area, kind: "Wall" | "Desk", base: CFrame }
export type Step = { door: Door, isBack: boolean, near: Vector3, far: Vector3 }

local RUN_SPEED = 24 -- client/View.luau
local EYE = 3

local DOWN = -20 -- the basement's floor
local LID = -2 -- its ceiling
local UP = 27 -- the roof

local Base = {
	DOWN = DOWN,
	LID = LID,
	UP = UP,
	-- Everything in WaterRoom.luau and its machine moves by this, and nothing in
	-- there changes. Its doorway then looks at the cooling hall.
	WATER_SHIFT = Vector3.new(-27, DOWN, -28),
	-- Where the power machinery stands (SystemsDecor.luau's frame for POWER).
	POWER_MACHINE = CFrame.new(31, DOWN, 3),
	AREAS = { "CONTROL", "COMMAND", "POWER", "COOLING", "WATER", "FOOD" } :: { Area },
}

local function box(x0: number, x1: number, y0: number, y1: number, z0: number, z1: number): Box
	return { x0 = x0, x1 = x1, y0 = y0, y1 = y1, z0 = z0, z1 = z1 }
end

-- ROOMS ------------------------------------------------------------------------

Base.Rooms = {
	{ place = "COMMAND", box = box(-41.5, 41.5, 0, 26, -33.5, 33.5) },
	{ place = "CONTROL", box = box(20.5, 41, UP, UP + 11, 8.5, 33) },
	{ place = "POWER", box = box(15.5, 42, DOWN, LID, -4, 28) },
	{ place = "COOLING", box = box(-8, 14.5, DOWN, LID, -31, 20) },
	{ place = "WATER", box = box(15.5, 41, DOWN, LID, -31, -5) },
	{ place = "FOOD", box = box(-36, -9, DOWN, LID, -31, -4) },
	-- What was the water room, now open down to the basement.
	{ place = "STAIRS", box = box(42.5, 68, DOWN, 18, -3, 23) },
	-- Behind the hall's back wall. Only its top end stands above the ground.
	{ place = "BACKSTAIRS", box = box(-42, 3, DOWN, 11, -45, -35) },
	{ place = "SERVER", box = box(42.5, 84, 0, 14, -23.5, -4.5) },
} :: { Room }

-- STAIRS -------------------------------------------------------------------------

-- Points on the walking surface, at the two ends of each flight. Between the two
-- main ones is a landing: x 60 to 68, z 1.2 to 16.5, at half height.
Base.Flights = {
	{ place = "STAIRS", from = Vector3.new(47, 0, 4.75), to = Vector3.new(60, DOWN / 2, 4.75), width = 7 },
	{ place = "STAIRS", from = Vector3.new(60, DOWN / 2, 13), to = Vector3.new(47, DOWN, 13), width = 7 },
	{ place = "BACKSTAIRS", from = Vector3.new(-34, 0, -40.5), to = Vector3.new(-10, DOWN, -40.5), width = 7 },
} :: { Flight }

-- DOORWAYS -----------------------------------------------------------------------

local function at(x: number, floor: number, z: number): Vector3
	return Vector3.new(x, floor + EYE, z)
end

Base.Doors = {
	{ name = "Main", from = "COMMAND", to = "STAIRS", hole = box(41.5, 42.5, 0, 9, 1.2, 8.3), near = at(39, 0, 4.75), far = at(45, 0, 4.75) },
	{ name = "MainFoot", from = "STAIRS", to = "POWER", hole = box(42, 43, DOWN, DOWN + 9, 9.5, 16.5), near = at(45, DOWN, 13), far = at(40, DOWN, 13) },
	-- In the place of one armour plate beside the map wall.
	{ name = "Back", from = "COMMAND", to = "BACKSTAIRS", hole = box(-39, -32, 0, 9, -35, -33.5), near = at(-35.5, 0, -31.5), far = at(-36.5, 0, -39) },
	{ name = "BackFoot", from = "BACKSTAIRS", to = "COOLING", hole = box(-4, 3, DOWN, DOWN + 9, -35, -31), near = at(-0.5, DOWN, -38), far = at(-0.5, DOWN, -29) },
	{ name = "Power", from = "COOLING", to = "POWER", hole = box(14.5, 15.5, DOWN, DOWN + 9, 6, 13), near = at(12.5, DOWN, 9.5), far = at(17.5, DOWN, 9.5) },
	{ name = "Water", from = "COOLING", to = "WATER", hole = box(14.5, 15.5, DOWN, DOWN + 9, -26.8, -19.7), near = at(12.5, DOWN, -23.25), far = at(17.5, DOWN, -23.25) },
	{ name = "Food", from = "COOLING", to = "FOOD", hole = box(-9, -8, DOWN, DOWN + 9, -26, -19), near = at(-6, DOWN, -22.5), far = at(-11, DOWN, -22.5) },
	-- A climb is slower than a run. A guess, until it is timed in Studio.
	{ name = "Ladder", from = "COMMAND", to = "CONTROL", hole = box(32, 40, 26, UP, 16, 24), near = at(36, 0, 20), far = at(30.5, UP, 20), studs = 56 },
	{ name = "RoofDoor", from = "CONTROL", to = "ROOF", hole = box(20, 20.5, UP, UP + 8, 18.2, 21.8), near = at(22.5, UP, 20), far = at(17.5, UP, 20) },
	{ name = "Server", from = "COMMAND", to = "SERVER", hole = box(41.5, 42.5, 0, 11, -18, -10), near = at(38.5, 0, -14), far = at(45, 0, -14) },
	{ name = "Garage", from = "COMMAND", to = "OUTSIDE", hole = box(-6, 6, 0, 10, 33.5, 34.5), near = at(0, 0, 30), far = at(0, 0, 38) },
	-- The pole, down only: one second from floor to floor, also a guess.
	{ name = "PoleTop", from = "CONTROL", to = "COMMAND", hole = box(21.7, 25.3, 26, UP, 24.1, 27.7), near = at(23.5, UP, 23), far = at(23.5, 0, 23), isOneWay = true, studs = 24 },
	{ name = "Pole", from = "COMMAND", to = "POWER", hole = box(21.7, 25.3, LID, 0, 24.1, 27.7), near = at(23.5, 0, 23), far = at(23.5, DOWN, 23), isOneWay = true, studs = 24 },
} :: { Door }

-- The middle of the pole, through all three levels.
Base.Pole = { x = 23.5, z = 25.9, top = UP + 8, foot = DOWN }

-- CONSOLES -----------------------------------------------------------------------

local function turned(x: number, y: number, z: number, degrees: number): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(degrees), 0)
end

Base.Consoles = {
	SILOS = { area = "COMMAND", kind = "Desk", base = turned(0, 0, -25, 0) }, -- as in Config.Stations
	DOORS = { area = "COMMAND", kind = "Wall", base = turned(27, 0, 32.6, 0) },
	-- Low, under the window that looks out over the yard.
	AVIATION = { area = "CONTROL", kind = "Desk", base = turned(33, UP, 30, 180) },
	RELAY = { area = "CONTROL", kind = "Wall", base = turned(31, UP, 9.4, 180) },
	-- In front of its machine, as the water's stands in front of the pumps.
	POWER = { area = "POWER", kind = "Wall", base = Base.POWER_MACHINE * CFrame.new(0, 0, -0.6) * CFrame.Angles(0, math.pi, 0) },
	FUSES = { area = "POWER", kind = "Wall", base = turned(41.1, DOWN, 22, 90) },
	COOLANT = { area = "COOLING", kind = "Wall", base = turned(-7.1, DOWN, 8, -90) },
	WATER = { area = "WATER", kind = "Wall", base = turned(61.6, 0, 9, 90) + Base.WATER_SHIFT },
	FOOD = { area = "FOOD", kind = "Wall", base = turned(-22, DOWN, -30.1, 180) },
	AIR = { area = "FOOD", kind = "Wall", base = turned(-35.1, DOWN, -13, -90) },
} :: { [string]: Console }

-- Where the alarm hangs, as Crisis.luau puts it.
function Base.markerOf(console: Console): CFrame
	return console.base * (if console.kind == "Desk" then CFrame.new(0, 4.4, 1.4) else CFrame.new(0, 5.6, -0.2))
end

-- Where somebody working at it stands.
function Base.standAt(console: Console): Vector3
	return (console.base * CFrame.new(0, EYE, if console.kind == "Desk" then 4 else -3.5)).Position
end

-- WHAT CAN BURN --------------------------------------------------------------------

-- A fire always has a reason: it starts at the thing that failed, never at an
-- empty spot on the floor. The key is the console whose lost strike sets it off,
-- so `Struck.site` says which. `at` is on the floor, where somebody can get at it
-- with an extinguisher. No fire in the water room.
Base.Burns = {
	POWER = { area = "POWER", what = "the transformer, after a power surge", at = Vector3.new(20.1, DOWN, 5) },
	FUSES = { area = "POWER", what = "the fuse cabinet, overloaded", at = Vector3.new(38.5, DOWN, 22) },
	COOLANT = { area = "COOLING", what = "the coolant pump's motor, run dry", at = Vector3.new(-4.5, DOWN, 8) },
	FOOD = { area = "FOOD", what = "the freezers' compressor, overheated", at = Vector3.new(-22, DOWN, -27.5) },
	AIR = { area = "FOOD", what = "the fan motor, jammed", at = Vector3.new(-32.5, DOWN, -13) },
	RELAY = { area = "CONTROL", what = "the radio rack, shorted", at = Vector3.new(31, UP, 12) },
	SILOS = { area = "COMMAND", what = "a fried server under the desk", at = Vector3.new(0, 0, -20.5) },
	DOORS = { area = "COMMAND", what = "the door motor, burnt out", at = Vector3.new(27, 0, 30) },
} :: { [string]: { area: Area, what: string, at: Vector3 } }

-- WHERE A POINT IS ----------------------------------------------------------------

-- Halfway into a wall still counts, so nobody is nowhere in a doorway.
local SLACK = 0.6

local function isIn(b: Box, p: Vector3): boolean
	return p.X > b.x0 - SLACK
		and p.X < b.x1 + SLACK
		and p.Y > b.y0 - 1
		and p.Y < b.y1 + 0.5
		and p.Z > b.z0 - SLACK
		and p.Z < b.z1 + SLACK
end

function Base.placeOf(p: Vector3): Place
	for _, room in Base.Rooms do
		if isIn(room.box, p) then
			return room.place
		end
	end
	for _, door in Base.Doors do
		if isIn(door.hole, p) then
			return door.from
		end
	end
	if p.Y > UP - 1 and math.abs(p.X) < 42.5 and math.abs(p.Z) < 34.5 then
		return "ROOF"
	end
	return "OUTSIDE"
end

function Base.isArea(place: string): boolean
	return table.find(Base.AREAS, place :: any) ~= nil
end

-- The area whose trouble this is: the stairs belong to nobody.
function Base.areaOf(p: Vector3): Area?
	local place = Base.placeOf(p)
	return if Base.isArea(place) then place :: Area else nil
end

-- THE WAY ---------------------------------------------------------------------------

-- Inside one place. On the stairs it is the slope that counts, and the landing.
local function within(place: Place, a: Vector3, b: Vector3): number
	local straight = (b - a).Magnitude
	if place == "STAIRS" then
		local half = DOWN / 2 + EYE
		local crosses = (a.Y - half) * (b.Y - half) < 0
		return math.max(straight, math.abs(a.Y - b.Y) * 1.64 + (if crosses then 12.5 else 0))
	elseif place == "BACKSTAIRS" then
		return math.max(straight, math.abs(a.Y - b.Y) * 1.56 + 9)
	end
	return straight
end

-- The shortest way from point to point, doorway by doorway, and its length in
-- studs of running. `noPole` for the way back up, or for someone carrying.
function Base.route(from: Vector3, to: Vector3, noPole: boolean?): ({ Step }, number)
	local start, goal = Base.placeOf(from), Base.placeOf(to)
	if start == goal then
		return {}, within(start, from, to)
	end
	type Way = { cost: number, step: Step, before: Way?, isDone: boolean, place: Place }
	local ways: { Way } = {}
	local function open(place: Place, spot: Vector3, cost: number, before: Way?)
		for _, door in Base.Doors do
			if noPole and door.isOneWay then
				continue
			end
			for _, isBack in { false, true } do
				if (if isBack then door.to else door.from) ~= place or (isBack and door.isOneWay) then
					continue
				end
				local near, far = if isBack then door.far else door.near, if isBack then door.near else door.far
				local new = cost + within(place, spot, near) + (door.studs or (far - near).Magnitude)
				local other: Way? = nil
				for _, way in ways do
					if way.step.door == door and way.step.isBack == isBack then
						other = way
					end
				end
				if other then
					if not other.isDone and new < other.cost then
						other.cost, other.before = new, before
					end
				else
					table.insert(ways, {
						cost = new,
						step = { door = door, isBack = isBack, near = near, far = far },
						before = before,
						isDone = false,
						place = if isBack then door.from else door.to,
					})
				end
			end
		end
	end
	open(start, from, 0, nil)
	local best: Way?, bestCost = nil, math.huge
	while true do
		local nearest: Way? = nil
		for _, way in ways do
			if not way.isDone and way.cost < bestCost and (not nearest or way.cost < nearest.cost) then
				nearest = way
			end
		end
		if not nearest then
			break
		end
		nearest.isDone = true
		if nearest.place == goal then
			local whole = nearest.cost + within(goal, nearest.step.far, to)
			if whole < bestCost then
				best, bestCost = nearest, whole
			end
		else
			open(nearest.place, nearest.step.far, nearest.cost, nearest)
		end
	end
	local steps: { Step } = {}
	local way = best
	while way do
		table.insert(steps, 1, way.step)
		way = way.before
	end
	-- Nowhere known: straight there.
	return steps, if best then bestCost else (to - from).Magnitude
end

-- In seconds of running.
function Base.seconds(from: Vector3, to: Vector3, noPole: boolean?): number
	local _, studs = Base.route(from, to, noPole)
	return studs / RUN_SPEED
end

-- WHERE EON GOES -----------------------------------------------------------------------

-- Areas a lone player can be asked to cover together.
Base.NEXT_TO = {
	CONTROL = { "COMMAND" },
	COMMAND = { "CONTROL", "POWER", "COOLING" },
	POWER = { "COMMAND", "COOLING", "WATER" },
	COOLING = { "COMMAND", "POWER", "WATER", "FOOD" },
	WATER = { "POWER", "COOLING" },
	FOOD = { "COOLING" },
} :: { [Area]: { Area } }

-- How many areas EON goes for at once, by the size of the crew.
function Base.areaCount(crew: number): number
	return if crew <= 1 then 2 elseif crew == 2 then 3 elseif crew <= 4 then 4 else #Base.AREAS
end

-- How much can go on in one room at a time, strikes and accidents together.
function Base.mostIn(area: Area, crew: number): number
	return if area == "COMMAND" and crew >= 7 then 3 else 2
end

-- Each one can be reached from another of them without crossing a quiet one.
function Base.isJoined(areas: { Area }): boolean
	if #areas == 0 then
		return false
	end
	local reached: { [Area]: boolean } = { [areas[1]] = true }
	local line = { areas[1] }
	while #line > 0 do
		local area = table.remove(line) :: Area
		for _, other in Base.NEXT_TO[area] do
			if not reached[other] and table.find(areas, other) then
				reached[other] = true
				table.insert(line, other)
			end
		end
	end
	for _, area in areas do
		if not reached[area] then
			return false
		end
	end
	return true
end

-- Every set of this many that is fair. Four of them are always on all three
-- levels, so a crew of that size is spread out.
function Base.setsOf(count: number): { { Area } }
	local sets: { { Area } } = {}
	for mask = 1, 2 ^ #Base.AREAS - 1 do
		local set: { Area } = {}
		for index, area in Base.AREAS do
			if bit32.btest(mask, bit32.lshift(1, index - 1)) then
				table.insert(set, area)
			end
		end
		local isSpread = count ~= 4 or (table.find(set, "CONTROL") ~= nil and table.find(set, "COMMAND") ~= nil)
		if #set == count and isSpread and Base.isJoined(set) then
			table.insert(sets, set)
		end
	end
	return sets
end

-- Where EON goes now. `last` is where it was: one it has just left is a change of
-- scene, and at least one that stays keeps the crew from running all at once.
function Base.pickAreas(crew: number, random: Random, last: { Area }?): { Area }
	local count = Base.areaCount(crew)
	local sets = Base.setsOf(count)
	if last and count < #Base.AREAS then
		local good = {}
		for _, set in sets do
			local kept = 0
			for _, area in set do
				kept += if table.find(last, area) then 1 else 0
			end
			if kept >= 1 and kept < #set then
				table.insert(good, set)
			end
		end
		if #good > 0 then
			sets = good
		end
	end
	return sets[random:NextInteger(1, #sets)]
end

return Base
