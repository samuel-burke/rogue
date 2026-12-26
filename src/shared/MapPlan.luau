--!strict
-- The country around the base, as numbers (docs/MAP.md). The server builds it
-- (server/Country.luau, server/SortieSites.luau), tests_pure/map.spec.luau checks
-- it, and tools/preview/map_plan.luau draws it, all from this one file. No `game`
-- in here. It is only used with Config.WideMap on.
--
-- Every hideout has three ways to it:
--   JUMP   the short road and the ramp. It lands right in front of the machine
--   ROUND  a longer road over a bridge that always stands. It ends behind it
--   HIGH   once there: something to climb, to shoot level with the guards
--
-- x is east, z is south, in studs. The base stands at 0, 0 and its door looks
-- south. The ground is flat wherever a car can go.

local HidePlaces = require("./HidePlaces")

export type Rect = { x0: number, x1: number, z0: number, z1: number }
export type Spot = { x: number, z: number }
export type Road = { name: string, wide: number, isDirt: boolean?, bend: number?, points: { Spot } }
export type House = { x: number, z: number, wide: number, deep: number, tall: number, look: string, face: number }
export type Ridge = { from: Spot, to: Spot, reach: number, tall: number }
export type Wood = { area: Rect, count: number }
-- As in NestRules.luau, which needs more of Roblox than this file may.
export type Cover = { x: number, z: number, wide: number, tall: number, deep: number, degrees: number }
export type Place = { x: number, z: number, degrees: number, covers: { Cover } }
export type Block = { x: number, z: number, wide: number, tall: number, deep: number, degrees: number, low: number? }

local MapPlan = {}

local function rect(x0: number, x1: number, z0: number, z1: number): Rect
	return { x0 = x0, x1 = x1, z0 = z0, z1 = z1 }
end
local function at(x: number, z: number): Spot
	return { x = x, z = z }
end

MapPlan.TOP = -0.1
-- As far as anybody can go.
-- South of 472 is the open country (Samuel, Dec 26: "very fun to drive. I may need a
-- larger map with longer roads"): long straights and wide bends, for driving fast.
MapPlan.BOUNDS = rect(-660, 600, -60, 1360)
MapPlan.SOUTH = 472
-- The launch site has a ground of its own (LaunchSite.luau).
MapPlan.SITE = rect(-220, 220, 110, 430)
-- The base and its yard, which stay as they are.
MapPlan.YARD = rect(-74, 106, -60, 112)

-- Where a car or the truck is put back home (Car.luau, TruckRide.luau).
MapPlan.LOW = { x = -675, y = -15, z = -75 }
MapPlan.HIGH = { x = 615, y = 120, z = 1375 }

-- WATER ---------------------------------------------------------------------------

-- The river in the west, and the plant's canal with the lake it runs into.
MapPlan.PITS = {
	FUEL = { rect(-392, -348, -60, 132) },
	GUIDANCE = { rect(-400, -340, 132, 1360) },
	KEYS = { rect(148, 204, -60, 156), rect(204, 332, 112, 156), rect(332, 600, 112, 200) },
} :: { [string]: { Rect } }
-- The ground past the water. The west bank is one piece, half for each place.
MapPlan.ISLANDS = {
	FUEL = { rect(-662, -392, -62, 236) },
	GUIDANCE = { rect(-662, -400, 236, 1362) },
	KEYS = { rect(204, 602, -62, 112) },
} :: { [string]: { Rect } }
-- The bridges that always stand. The one at the plant (SortieSites) is blown.
MapPlan.BRIDGES = {
	{ name = "Mill bridge", lane = rect(-400, -340, 202, 226), isAlongX = true },
	{ name = "Dam road", lane = rect(497, 521, 112, 200), isAlongX = false },
	{ name = "South bridge", lane = rect(-400, -340, 847, 873), isAlongX = true },
}
-- Where the car jumps: the middle of the near edge and of the far one.
MapPlan.JUMPS = {
	FUEL = { near = at(-348, 73), far = at(-392, 73), tall = 4 },
	GUIDANCE = { near = at(-340, 330), far = at(-400, 330), tall = 6 },
	KEYS = { near = at(148, 73), far = at(204, 73), tall = 6 },
} :: { [string]: { near: Spot, far: Spot, tall: number } }
-- From the lip: the ramp, and room to be at full speed.
MapPlan.RUN = 88
-- What has to be free past a lip, for whoever boosts: the flight, and to stop.
MapPlan.FLIGHT, MapPlan.STOP = 190, 60

-- That ground on both sides of every jump, for the trees and the tests.
function MapPlan.runways(): { Rect }
	local list: { Rect } = {}
	for _, jump in MapPlan.JUMPS do
		local long = MapPlan.FLIGHT + MapPlan.STOP
		local low, high = math.min(jump.near.x, jump.far.x), math.max(jump.near.x, jump.far.x)
		table.insert(list, rect(high - long, low + long, jump.near.z - 11, jump.near.z + 11))
	end
	return list
end

-- ROADS -----------------------------------------------------------------------------

-- `bend` is the radius of the corners. By docs/DRIVING.md 65 is taken flat out, 45
-- wants the brake or a drift, and under 25 is a crawl.
MapPlan.ROADS = {
	{ name = "West road", wide = 18, points = { at(-9, 73), at(-348, 73) } },
	-- Over the track by the level crossing, so nobody who boosts lands in a train.
	{ name = "Depot road", wide = 20, points = { at(-392, 73), at(-654, 73) } },
	-- Closes the loop that the convoy drives (CONVOY).
	{ name = "Yard road", wide = 20, isDirt = true, points = { at(-424, 73), at(-424, 214) } },
	{ name = "Mill lane", wide = 22, bend = 48, points = { at(-262, 73), at(-262, 214), at(-446, 214) } },
	{ name = "Rail road", wide = 20, isDirt = true, bend = 48, points = { at(-446, 214), at(-612, 214), at(-612, 0), at(-560, 0) } },
	{ name = "Dish road", wide = 20, isDirt = true, bend = 48, points = { at(-580, 214), at(-634, 214), at(-634, 452), at(-540, 452) } },
	{ name = "Forest road", wide = 24, bend = 66, points = { at(-150, 73), at(-150, 128), at(-206, 208), at(-206, 330), at(-340, 330) } },
	{ name = "Forest link", wide = 22, points = { at(-181, 330), at(-250, 330) } },
	{ name = "Station road", wide = 20, points = { at(-400, 330), at(-634, 330) } },
	{ name = "Plant road", wide = 20, bend = 30, points = { at(239, 73), at(430, 73), at(430, 40) } },
	{ name = "Tunnel road", wide = 22, bend = 66, points = { at(181, 301), at(509, 301), at(509, 84), at(548, 50), at(548, 16) } },
	-- THE OPEN COUNTRY. From the tunnel all the way round to the dishes, every bend of it
	-- taken flat out by whoever holds the line.
	{ name = "South highway", wide = 26, bend = 175, points = { at(509, 228), at(509, 760), at(300, 1230), at(-150, 1230), at(-150, 860), at(-560, 860), at(-634, 690), at(-634, 319) } },
	-- Straight out of the launch site: 800 studs without a bend.
	{ name = "The mile", wide = 26, points = { at(140, 405), at(140, 1230) } },
	-- Through the woods, one bend into the other.
	{ name = "Pine road", wide = 24, bend = 90, points = { at(-206, 262), at(-206, 520), at(-60, 600), at(-60, 720), at(-240, 790), at(-240, 882) } },
	-- Across, from the mile to the highway, between the rocks.
	{ name = "Canyon road", wide = 24, bend = 110, isDirt = true, points = { at(140, 640), at(260, 640), at(330, 880), at(439, 917) } },
} :: { Road }

-- The road goes through the ridge here, with a roof over it.
MapPlan.TUNNEL = { lane = rect(270, 328, 288, 314), tall = 17 }

-- What a crew drives, for the picture and the tests: from the garage to where they
-- get out. The first of each is by the jump.
MapPlan.ROUTES = {
	FUEL = {
		{ at(0, 50), at(0, 73), at(-486, 73) },
		{ at(0, 50), at(0, 73), at(-262, 73), at(-262, 214), at(-612, 214), at(-612, 0), at(-560, 0) },
	},
	GUIDANCE = {
		{ at(0, 50), at(0, 73), at(-150, 73), at(-150, 128), at(-206, 208), at(-206, 330), at(-500, 330) },
		{ at(0, 50), at(0, 73), at(-262, 73), at(-262, 214), at(-634, 214), at(-634, 452), at(-540, 452) },
	},
	KEYS = {
		{ at(0, 50), at(0, 73), at(430, 73), at(430, 40) },
		{ at(0, 50), at(0, 175), at(170, 175), at(170, 301), at(509, 301), at(509, 84), at(548, 50), at(548, 16) },
	},
} :: { [string]: { { Spot } } }

-- Corners cut round: points no further apart than `step`.
function MapPlan.smooth(points: { Spot }, bend: number, step: number): { Spot }
	local list: { Spot } = {}
	local function add(x: number, z: number)
		local last = list[#list]
		if last then
			local far = math.sqrt((x - last.x) ^ 2 + (z - last.z) ^ 2)
			if far < 0.05 then
				return
			end
			local count = math.ceil(far / step - 0.001)
			for index = 1, count do
				table.insert(list, at(last.x + (x - last.x) * index / count, last.z + (z - last.z) * index / count))
			end
		else
			table.insert(list, at(x, z))
		end
	end
	for index, p in points do
		local before, after = points[index - 1], points[index + 1]
		if not before or not after or bend <= 0 then
			add(p.x, p.z)
			continue
		end
		local toBefore = math.sqrt((before.x - p.x) ^ 2 + (before.z - p.z) ^ 2)
		local toAfter = math.sqrt((after.x - p.x) ^ 2 + (after.z - p.z) ^ 2)
		-- A round corner of that radius, or as round as there is room for.
		local ux, uz = (before.x - p.x) / toBefore, (before.z - p.z) / toBefore
		local vx, vz = (after.x - p.x) / toAfter, (after.z - p.z) / toAfter
		local open = math.acos(math.clamp(ux * vx + uz * vz, -1, 1)) -- between the two roads
		if open > math.pi - 0.02 then
			add(p.x, p.z)
			continue
		end
		local tan = math.tan(open / 2)
		local room = math.min(if index == 2 then toBefore else toBefore / 2, if index == #points - 1 then toAfter else toAfter / 2)
		local cut = math.min(bend / tan, room)
		local radius = cut * tan
		local mx, mz = ux + vx, uz + vz
		local long = math.sqrt(mx * mx + mz * mz)
		local away = math.sqrt(radius ^ 2 + cut ^ 2)
		local cx, cz = p.x + mx / long * away, p.z + mz / long * away
		local from = math.atan2(p.z + uz * cut - cz, p.x + ux * cut - cx)
		local turn = math.atan2(p.z + vz * cut - cz, p.x + vx * cut - cx) - from
		turn = (turn + math.pi) % (2 * math.pi) - math.pi
		local parts = math.max(4, math.ceil(math.abs(turn) * radius / (if radius > 80 then 15 else 8)))
		for part = 0, parts do
			local angle = from + turn * part / parts
			add(cx + math.cos(angle) * radius, cz + math.sin(angle) * radius)
		end
	end
	return list
end

function MapPlan.length(points: { Spot }): number
	local total = 0
	for index = 2, #points do
		total += math.sqrt((points[index].x - points[index - 1].x) ^ 2 + (points[index].z - points[index - 1].z) ^ 2)
	end
	return total
end

local function fromLine(x: number, z: number, a: Spot, b: Spot): number
	local wx, wz = b.x - a.x, b.z - a.z
	local long = wx * wx + wz * wz
	local t = if long > 0 then math.clamp(((x - a.x) * wx + (z - a.z) * wz) / long, 0, 1) else 0
	return math.sqrt((x - a.x - wx * t) ^ 2 + (z - a.z - wz * t) ^ 2)
end

-- Under a roof: a drone has no room beside or above a car there.
local COVERED = { MapPlan.TUNNEL.lane, MapPlan.BRIDGES[1].lane, MapPlan.BRIDGES[3].lane }
function MapPlan.isCovered(x: number, z: number): boolean
	return MapPlan.isIn(COVERED, x, z)
end

-- Where a drone after a car flies when a roof is in the way: into the mouth, one behind
-- the other down the middle, and out at the far end. `way` is which way along x the car
-- goes. Nil if there is no roof over either. True with it once the drone is in there.
function MapPlan.through(car: Spot, way: number, drone: Spot, slot: number): (number?, number?, boolean)
	for _, lane in COVERED do
		local isCarIn = MapPlan.isIn({ lane }, car.x, car.z, 6)
		local isIn = MapPlan.isIn({ lane }, drone.x, drone.z, 4)
		if isCarIn or isIn then
			local middle = (lane.z0 + lane.z1) / 2
			if not isIn then
				return (if drone.x < (lane.x0 + lane.x1) / 2 then lane.x0 else lane.x1), middle, false
			end
			local side = if slot % 2 == 0 then 4 else -4
			if not isCarIn then
				return (if car.x < lane.x0 then lane.x0 - 12 elseif car.x > lane.x1 then lane.x1 + 12 elseif way < 0 then lane.x0 - 12 else lane.x1 + 12), middle + side, true
			end
			return car.x - (if way < 0 then -1 else 1) * (14 + slot * 5), middle + side, true
		end
	end
	return nil, nil, false
end

-- How far from the edge of the nearest road, the launch site's loop included. Under
-- 0 is on it.
local LOOP = { at(-170, 175), at(170, 175), at(170, 405), at(-170, 405), at(-170, 175) }
MapPlan.BASE_ROADS = { { points = LOOP, half = 11 }, { points = { at(0, 35), at(0, 175) }, half = 11 }, { points = { at(9, 73), at(231, 73), at(231, 0), at(260, 0) }, half = 9 } } :: { { points: { Spot }, half: number } }
local lines: { { points: { Spot }, half: number } } = table.clone(MapPlan.BASE_ROADS)
for _, road in MapPlan.ROADS do
	table.insert(lines, { points = MapPlan.smooth(road.points, road.bend or 0, 60), half = road.wide / 2 })
end
function MapPlan.toRoad(x: number, z: number): number
	local best = math.huge
	for _, line in lines do
		for index = 2, #line.points do
			best = math.min(best, fromLine(x, z, line.points[index - 1], line.points[index]) - line.half)
		end
	end
	return best
end

-- Whether another paved road of ROADS, from number `first` on, covers this: there road
-- `own` has no line painted.
function MapPlan.isPaved(x: number, z: number, own: number, first: number, inset: number): boolean
	for index = first, #MapPlan.ROADS do
		if index == own or MapPlan.ROADS[index].isDirt then
			continue
		end
		local line = lines[#MapPlan.BASE_ROADS + index]
		for step = 2, #line.points do
			if fromLine(x, z, line.points[step - 1], line.points[step]) < line.half - inset then
				return true
			end
		end
	end
	return false
end

function MapPlan.isIn(rects: { Rect }, x: number, z: number, margin: number?): boolean
	local m = margin or 0
	for _, r in rects do
		if x > r.x0 - m and x < r.x1 + m and z > r.z0 - m and z < r.z1 + m then
			return true
		end
	end
	return false
end

-- The sides of the water: a wall along every edge that no other water joins.
function MapPlan.banks(): { Rect }
	local all: { Rect } = {}
	for _, name in { "FUEL", "GUIDANCE", "KEYS" } do
		for _, r in MapPlan.PITS[name] do
			table.insert(all, r)
		end
	end
	local list: { Rect } = {}
	for index, r in all do
		-- Along z on the two long sides, along x on the other two.
		for side = 1, 4 do
			local isAlongX = side > 2
			local line = if side == 1 then r.x0 elseif side == 2 then r.x1 elseif side == 3 then r.z0 else r.z1
			local out = if side % 2 == 1 then -1 else 1
			local from, to = if isAlongX then r.x0 else r.z0, if isAlongX then r.x1 else r.z1
			local open: { { number } } = { { from, to } }
			for other, o in all do
				local low, high = if isAlongX then o.z0 else o.x0, if isAlongX then o.z1 else o.x1
				local a, b = if isAlongX then o.x0 else o.z0, if isAlongX then o.x1 else o.z1
				if other == index or line + out <= low or line + out >= high then
					continue
				end
				local rest: { { number } } = {}
				for _, piece in open do
					if piece[1] < a then
						table.insert(rest, { piece[1], math.min(piece[2], a) })
					end
					if piece[2] > b then
						table.insert(rest, { math.max(piece[1], b), piece[2] })
					end
				end
				open = rest
			end
			for _, piece in open do
				if piece[2] - piece[1] > 0.1 then
					-- One stud thick, inside the water's edge.
					local x0, x1 = math.min(line, line - out), math.max(line, line - out)
					table.insert(list, if isAlongX then rect(piece[1], piece[2], x0, x1) else rect(x0, x1, piece[1], piece[2]))
				end
			end
		end
	end
	return list
end

-- HILLS -------------------------------------------------------------------------------

-- Long and round ones. Each falls to nothing at `reach` from its line.
MapPlan.RIDGES = {
	-- The ridge the east road goes through.
	{ from = at(298, 226), to = at(298, 470), reach = 44, tall = 46 },
	{ from = at(300, 330), to = at(330, 520), reach = 60, tall = 52 },
	-- Between the town and the forest, and a rise in the forest.
	{ from = at(-300, 262), to = at(-300, 280), reach = 34, tall = 26 },
	{ from = at(-275, 420), to = at(-262, 500), reach = 58, tall = 44 },
	-- Between the depot and the station.
	{ from = at(-560, 262), to = at(-470, 256), reach = 28, tall = 22 },
	-- All around, out of reach.
	{ from = at(-760, -160), to = at(-420, -170), reach = 104, tall = 62 },
	{ from = at(-420, -180), to = at(60, -200), reach = 120, tall = 40 },
	{ from = at(60, -200), to = at(420, -190), reach = 118, tall = 46 },
	{ from = at(420, -180), to = at(760, -140), reach = 112, tall = 66 },
	{ from = at(-770, -140), to = at(-770, 1450), reach = 106, tall = 74 },
	{ from = at(-740, 1478), to = at(-330, 1478), reach = 116, tall = 70 },
	{ from = at(-330, 1488), to = at(200, 1498), reach = 136, tall = 48 },
	{ from = at(200, 1488), to = at(720, 1468), reach = 108, tall = 68 },
	{ from = at(712, -120), to = at(712, 1470), reach = 108, tall = 80 },
	-- The open country: the canyon, the two table hills in the loop, and the rises that
	-- hide what is behind the next bend.
	{ from = at(236, 780), to = at(262, 960), reach = 78, tall = 62 },
	{ from = at(400, 660), to = at(420, 800), reach = 74, tall = 66 },
	{ from = at(20, 900), to = at(-10, 1090), reach = 96, tall = 58 },
	{ from = at(300, 1060), to = at(230, 1110), reach = 58, tall = 34 },
	{ from = at(40, 520), to = at(60, 700), reach = 62, tall = 40 },
	{ from = at(-245, 1040), to = at(-232, 1270), reach = 74, tall = 56 },
	{ from = at(-520, 620), to = at(-470, 730), reach = 84, tall = 52 },
	{ from = at(-540, 1010), to = at(-500, 1240), reach = 104, tall = 64 },
	{ from = at(470, 1130), to = at(520, 1240), reach = 90, tall = 58 },
} :: { Ridge }

local function wave(x: number, z: number): number
	return math.sin(x * 0.031 + 1.7) * math.sin(z * 0.027 + 0.4) * 0.6 + math.sin(x * 0.083 + z * 0.061) * 0.25 + math.sin(x * 0.17 - z * 0.13) * 0.15
end

-- How high the land stands there. 0 is the flat ground.
function MapPlan.height(x: number, z: number): number
	local high = 0
	for _, ridge in MapPlan.RIDGES do
		local far = fromLine(x, z, ridge.from, ridge.to) / ridge.reach
		if far < 1 then
			local rise = 1 - far * far
			high = math.max(high, ridge.tall * rise * rise * (1 + 0.35 * wave(x, z)) + 2.4 * wave(z, x) * rise)
		end
	end
	if high < 0.5 then
		return 0
	end
	-- Never onto a road, into the water or into a place. The tunnel has its own roof.
	if not MapPlan.isIn({ MapPlan.TUNNEL.lane }, x, z, 3) then
		local away = MapPlan.toRoad(x, z)
		if away < 14 then
			high *= math.clamp((away - 3) / 11, 0, 1)
		end
	end
	-- In the south the river keeps a flat bank, to climb out on.
	if z > MapPlan.SOUTH then
		high *= math.clamp((math.abs(x + 370) - 58) / 16, 0, 1)
	end
	return if high < 0.5 or MapPlan.isWater(x, z) then 0 else high
end

function MapPlan.isWater(x: number, z: number): boolean
	for _, pits in MapPlan.PITS do
		if MapPlan.isIn(pits, x, z) then
			return true
		end
	end
	return false
end

-- THE TOWN -----------------------------------------------------------------------------

-- Hollis, empty since the first day. `face` is where the front looks: 0 north, 90
-- east, 180 south, 270 west.
MapPlan.HOUSES = {
	-- The north side of the street.
	{ x = -108, z = 40, wide = 26, deep = 24, tall = 13, look = "Shop", face = 180 },
	{ x = -146, z = 38, wide = 34, deep = 28, tall = 22, look = "Flats", face = 180 },
	{ x = -184, z = 42, wide = 24, deep = 20, tall = 12, look = "Shop", face = 180 },
	{ x = -215, z = 38, wide = 26, deep = 28, tall = 32, look = "Hotel", face = 180 },
	{ x = -298, z = 40, wide = 30, deep = 24, tall = 18, look = "Flats", face = 180 },
	-- The back lane.
	{ x = -120, z = -14, wide = 30, deep = 22, tall = 12, look = "Hall", face = 180 },
	{ x = -170, z = -20, wide = 40, deep = 26, tall = 15, look = "Hall", face = 180 },
	{ x = -228, z = -16, wide = 28, deep = 24, tall = 20, look = "Flats", face = 180 },
	{ x = -292, z = -18, wide = 36, deep = 26, tall = 14, look = "Hall", face = 180 },
	-- The south side, and along the lane to the mill.
	{ x = -190, z = 104, wide = 24, deep = 20, tall = 14, look = "Shop", face = 0 },
	{ x = -224, z = 106, wide = 28, deep = 24, tall = 24, look = "Flats", face = 0 },
	{ x = -296, z = 104, wide = 28, deep = 22, tall = 13, look = "Shop", face = 0 },
	{ x = -231, z = 146, wide = 26, deep = 24, tall = 15, look = "Hall", face = 90 },
	{ x = -298, z = 146, wide = 28, deep = 30, tall = 20, look = "Flats", face = 270 },
	{ x = -314, z = 180, wide = 24, deep = 24, tall = 26, look = "Mill", face = 270 },
} :: { House }

-- PLACES ---------------------------------------------------------------------------------

-- Walls to hide behind, from the machine: `x` to its right as it looks at you, `ahead`
-- in front of it.
local function walls(place: { x: number, z: number, degrees: number }, list: { { number } }): Place
	local covers: { Cover } = {}
	local turn = math.rad(place.degrees)
	for _, info in list do
		local lx, lz = info[1], -info[2]
		table.insert(covers, {
			x = place.x + math.cos(turn) * lx + math.sin(turn) * lz,
			z = place.z - math.sin(turn) * lx + math.cos(turn) * lz,
			wide = info[4] or 9,
			tall = 5,
			deep = 1.6,
			degrees = place.degrees + (info[3] or 0),
		})
	end
	return { x = place.x, z = place.z, degrees = place.degrees, covers = covers }
end

-- From the landing to the plugs there is always a next wall, 10 to 16 studs on.
MapPlan.PLACES = {
	FUEL = walls({ x = -466, z = 6, degrees = 180 }, { { -13, 22, 0 }, { 4, 25, 0 }, { 19, 24, -35 }, { -4, 38, 0 }, { 14, 40, 0 }, { -20, 37, 30 } }),
	GUIDANCE = walls({ x = -500, z = 398, degrees = 0 }, { { -13, 23, 0 }, { 5, 24, 0 }, { 20, 25, -30 }, { -5, 38, 0 }, { 15, 39, 0 }, { -21, 37, 35 } }),
	KEYS = walls({ x = 486, z = 26, degrees = 90 }, { { -14, 22, 0 }, { 3, 25, 0 }, { 19, 23, -35 }, { -6, 39, 0 }, { 13, 40, 0 }, { 24, 38, -20 } }),
} :: { [string]: Place }

-- The convoy (shared/Hideouts.luau, server/Convoy.luau) drives round and round here, the
-- train in the middle, and stops at one of two stands, off the way of the jump. Each
-- looks in over the loop, with walls of its own. It leaves by the west end of the road.
MapPlan.CONVOY = {
	bend = 40,
	points = { at(-470, 73), at(-612, 73), at(-612, 214), at(-424, 214), at(-424, 73), at(-470, 73) },
	starts = at(-612, 122),
	leaves = at(-572, 73),
	out = at(-652, 73),
}
MapPlan.STANDS = {
	WEST = walls({ x = -612, z = 150, degrees = 270 }, { { -13, 23, 0 }, { 4, 26, 0 }, { 19, 24, -35 }, { -4, 39, 0 }, { 14, 41, 0 }, { -20, 38, 30 } }),
	EAST = walls({ x = -424, z = 146, degrees = 90 }, { { -13, 23, 0 }, { 4, 26, 0 }, { 19, 24, -35 }, { -4, 39, 0 }, { 14, 41, 0 }, { -20, 38, 30 } }),
} :: { [string]: Place }

-- The search lamps of the station: where each hangs, and the round its light makes on
-- the ground. The last one looks at the back of the machine.
MapPlan.LAMPS = {
	{ x = -464, y = 21, z = 409, round = { at(-478, 358), at(-486, 382), at(-512, 390), at(-496, 366) } },
	{ x = -553, y = 21, z = 348, round = { at(-528, 342), at(-504, 342), at(-503, 367), at(-526, 384) } },
	{ x = -497, y = 21, z = 446, round = { at(-536, 436), at(-506, 418), at(-474, 414), at(-474, 434) } },
}
-- Where a lamp has a mast of its own to hang on. The first is on the station's roof.
MapPlan.LAMP_MASTS = { at(-553, 348), at(-497, 446) }

-- Big solid things, for cover on the way and to be seen from far away. Country.luau
-- dresses them. `low` is how high the bottom is.
MapPlan.TANKS = {
	{ x = -424, z = -26, wide = 30, tall = 17 },
	{ x = -462, z = -40, wide = 26, tall = 14 },
	{ x = -496, z = -38, wide = 26, tall = 14 },
	{ x = -414, z = 24, wide = 18, tall = 12 },
}
-- The freight train on the depot's track, wagon by wagon, with a gap to walk through.
-- `starts` is where each begins, with room for the level crossing in the middle.
MapPlan.TRAIN = { x = -524, wide = 9, long = 34, tall = 11, starts = { -56, -16, 24, 92, 133 } }
-- The three dishes at the station: wide is across the rim.
MapPlan.DISHES = {
	{ x = -590, z = 290, wide = 46, tall = 34 },
	{ x = -590, z = 368, wide = 46, tall = 34 },
	{ x = -590, z = 418, wide = 34, tall = 26 },
}
MapPlan.STATION_HOUSE = { x = -452, z = 420, wide = 30, deep = 22, tall = 13 }
-- The plant's cooling towers.
MapPlan.TOWERS = {
	{ x = 392, z = -18, wide = 40, tall = 62 },
	{ x = 440, z = -34, wide = 34, tall = 54 },
}
-- To climb: `ladder` is which end it is on. The top is wide enough to walk.
MapPlan.GANTRY = { x0 = 446, x1 = 512, z = 58, tall = 13, ladder = 512 }
MapPlan.CRANE = { x0 = -540, x1 = -500, z = 42, tall = 27 }
MapPlan.WATER_TOWER = { x = -262, z = -34, wide = 22, tall = 40 }
-- Rows of transformers in the switchyard: cover.
MapPlan.YARDS = {
	{ x = 456, z = 84 }, { x = 474, z = 84 }, { x = 492, z = 84 },
	{ x = 524, z = 10 }, { x = 524, z = -12 }, { x = 506, z = -30 }, { x = 486, z = -30 },
}
-- The missile field (server/SiloField.luau), inside the launch site's loop: straight out
-- of the garage and to the left of the rocket, 175 studs away. The doors of each silo
-- slide north and south, so what is wide is z. The desk in the base shows the first one.
MapPlan.SILOS = {
	area = rect(19, 117, 189, 232),
	gate = { x = 52.5, wide = 14 }, -- the gap in the fence, on the side of the base
	list = { { name = "07", x = 36, z = 211 }, { name = "08", x = 69, z = 211 }, { name = "09", x = 102, z = 211 } },
}
-- Solar panels, in rows, on the flat beyond the ridge.
MapPlan.SOLAR = {
	{ area = rect(352, 486, 214, 286), rows = 4 },
	{ area = rect(352, 576, 322, 440), rows = 6 },
	{ area = rect(530, 580, 214, 300), rows = 4 },
}

-- The middle of every panel. None where a road bends.
function MapPlan.panels(): { Spot }
	local list: { Spot } = {}
	for _, block in MapPlan.SOLAR do
		local r = block.area
		local gap = (r.z1 - r.z0) / block.rows
		for row = 1, block.rows do
			local z = r.z0 + gap * (row - 0.5)
			for x = r.x0 + 8, r.x1 - 8, 18 do
				if MapPlan.toRoad(x, z) > 13 and not HidePlaces.isOn(x, z, 9) then
					table.insert(list, at(x, z))
				end
			end
		end
	end
	return list
end

-- WOODS ------------------------------------------------------------------------------------

MapPlan.WOODS = {
	{ area = rect(-336, -186, 158, 468), count = 118 },
	{ area = rect(-656, -404, 232, 292), count = 26 },
	{ area = rect(-656, -624, -56, 200), count = 14 },
	{ area = rect(-560, -406, 100, 200), count = 22 },
	{ area = rect(-216, 216, 434, 468), count = 34 },
	{ area = rect(206, 258, 164, 468), count = 34 },
	{ area = rect(-336, -80, -58, -38), count = 14 },
	{ area = rect(-140, -84, 100, 158), count = 5 },
	{ area = rect(-656, -404, 452, 468), count = 14 },
	{ area = rect(-330, -30, 480, 830), count = 62 },
	{ area = rect(-656, -410, 480, 840), count = 24 },
	{ area = rect(-130, 120, 1000, 1210), count = 10 },
	{ area = rect(-330, -170, 890, 1340), count = 18 },
	{ area = rect(170, 480, 420, 1200), count = 26 },
	{ area = rect(50, 480, 1255, 1345), count = 14 },
} :: { Wood }
-- The films (client/Scenes) look from here. Nothing grows or stands in the way.
MapPlan.CAMERAS = {
	at(-160, 104), at(-176, 112), at(-58, 162), at(-66, 176), at(-90, 106), at(-98, 112), at(-112, 142),
	at(-126, 72), at(-146, 79.6), at(-150, 88), at(-151, 81), at(-168, 196), at(-14, 100), at(15, 82),
}

function MapPlan.isBuilt(x: number, z: number, margin: number): boolean
	for _, h in MapPlan.HOUSES do
		if math.abs(x - h.x) < h.wide / 2 + margin and math.abs(z - h.z) < h.deep / 2 + margin then
			return true
		end
	end
	for _, place in MapPlan.PLACES do
		if math.abs(x - place.x) < 46 and math.abs(z - place.z) < 46 then
			return true
		end
	end
	for _, stand in MapPlan.STANDS do
		if math.abs(x - stand.x) < 46 and math.abs(z - stand.z) < 46 then
			return true
		end
	end
	for _, mast in MapPlan.LAMP_MASTS do
		if math.abs(x - mast.x) < 6 + margin and math.abs(z - mast.z) < 6 + margin then
			return true
		end
	end
	for _, list in { MapPlan.TANKS, MapPlan.DISHES, MapPlan.TOWERS, { MapPlan.WATER_TOWER } } :: { any } do
		for _, it in list do
			if (x - it.x) ^ 2 + (z - it.z) ^ 2 < (it.wide / 2 + margin) ^ 2 then
				return true
			end
		end
	end
	if MapPlan.isIn({ MapPlan.SILOS.area }, x, z, margin) then
		return true
	end
	local train = MapPlan.TRAIN
	return math.abs(x - train.x) < 12 + margin and z < train.starts[#train.starts] + train.long + margin
end

export type Tree = { x: number, z: number, tall: number, foot: number }
-- Always the same trees.
function MapPlan.trees(): { Tree }
	local seed = 41
	local function random(): number
		seed = (seed * 16807) % 2147483647
		return seed / 2147483647
	end
	local list: { Tree } = {}
	for _, wood in MapPlan.WOODS do
		local r = wood.area
		local left, tries = wood.count, wood.count * 14
		while left > 0 and tries > 0 do
			tries -= 1
			local x, z = r.x0 + (r.x1 - r.x0) * random(), r.z0 + (r.z1 - r.z0) * random()
			local tall = 17 + 17 * random()
			local isFree = MapPlan.toRoad(x, z) > 7 and not MapPlan.isBuilt(x, z, 7)
			for _, pits in MapPlan.PITS do
				isFree = isFree and not MapPlan.isIn(pits, x, z, if z > 440 then 26 else 5)
			end
			isFree = isFree and not MapPlan.isIn(MapPlan.runways(), x, z, 5)
			for _, eye in MapPlan.CAMERAS do
				isFree = isFree and (x - eye.x) ^ 2 + (z - eye.z) ^ 2 > 24 ^ 2
			end
			for _, other in list do
				isFree = isFree and (x - other.x) ^ 2 + (z - other.z) ^ 2 > 8.5 ^ 2
			end
			if isFree then
				left -= 1
				table.insert(list, { x = x, z = z, tall = tall, foot = MapPlan.height(x, z) })
			end
		end
	end
	-- And none where EON may hide. Taken out last, so the others stay where they were.
	for index = #list, 1, -1 do
		if HidePlaces.isOn(list[index].x, list[index].z, 5) then
			table.remove(list, index)
		end
	end
	return list
end

return MapPlan
