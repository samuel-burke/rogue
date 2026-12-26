--!strict
-- The country around the base as a survey map for the big wall (client/HuntWall.luau):
-- where things are, and the lines of equal height. Numbers only, no `game`, so that
-- tests_pure/hunt_wall.spec.luau can check it.
--
-- Everything comes from shared/MapPlan.luau, so the map is right as long as the
-- country is. Studs, x east and z south, as there. A line is x, z, x, z and so on.

local MapPlan = require("./MapPlan")
local RoadBlocks = require("./RoadBlocks")

export type Line = { points: { number }, isStrong: boolean }
export type Mark = { name: string, part: string, x: number, z: number, isNameLeft: boolean, lift: number? }
export type Box = { x: number, z: number, wide: number, deep: number }

local HuntMap = {}

-- What the wall shows of it: as wide as the wall, so the words at both ends lie on
-- the empty hills.
HuntMap.SCALE = 0.66
HuntMap.X0, HuntMap.X1 = -1300, 1246
HuntMap.Z0, HuntMap.Z1 = -190, 1426
-- The wall shows this much of it at once, from north to south, and moves along.
HuntMap.SHOWS = 728

-- How far down the wall has to look, in pixels, for that to be in its middle. 0 is the base
-- and everything around it, where it stays as long as it can.
function HuntMap.look(z: number, reach: number): number
	local most = (HuntMap.Z1 - HuntMap.Z0 - HuntMap.SHOWS) * HuntMap.SCALE
	local low = z + math.min(reach, 150) + 60
	if low <= HuntMap.Z0 + HuntMap.SHOWS then
		return 0
	end
	return math.clamp((z - HuntMap.Z0 - HuntMap.SHOWS * 0.56) * HuntMap.SCALE, 0, most)
end

-- A Path2D takes a limited number of points.
HuntMap.MOST = 180
local STEP = 16
local LEVELS = { 3, 8, 13, 18, 24, 32, 42, 54, 68 }

-- The names are HuntDay.SITES'. Next to where the machine stands, on the side that
-- keeps the name clear of the desks in front of the wall. `lift`, in pixels, keeps the
-- red tag off the road beside it, where a block may be marked.
HuntMap.MARKS = {
	{ name = "DEPOT", part = "FUEL", x = -560, z = 30, isNameLeft = false, lift = 14 },
	{ name = "STATION", part = "GUIDANCE", x = -560, z = 366, isNameLeft = true },
	{ name = "PLANT", part = "KEYS", x = 500, z = 10, isNameLeft = true },
} :: { Mark }
HuntMap.BASE = { x = 0, z = 0 }

-- Roofs, besides the houses of the town: the base, the launch pad, the hideouts.
HuntMap.ROOFS = {
	{ x = 0, z = 0, wide = 84, deep = 68 },
	{ x = 63, z = -14, wide = 42, deep = 20 },
	{ x = 0, z = 294, wide = 48, deep = 48 },
	{ x = -575, z = -22, wide = 50, deep = 24 },
	{ x = -510, z = 7, wide = 60, deep = 34 },
	{ x = -514, z = 395, wide = 44, deep = 22 },
	{ x = -487, z = 363, wide = 26, deep = 26 },
	{ x = 468, z = -35, wide = 56, deep = 30 },
	{ x = 543, z = -7, wide = 46, deep = 46 },
} :: { Box }

function HuntMap.toWall(x: number, z: number): (number, number)
	return (x - HuntMap.X0) * HuntMap.SCALE, (z - HuntMap.Z0) * HuntMap.SCALE
end

function HuntMap.markOf(name: string): Mark?
	for _, mark in HuntMap.MARKS do
		if mark.name == name then
			return mark
		end
	end
	return nil
end

-- The flat ground gets a gentle rise and fall, for the eye only.
local function lift(x: number, z: number): number
	return MapPlan.height(x, z)
		+ 9
		+ 7 * math.sin(x * 0.0071 + 1.3) * math.cos(z * 0.0093 - 0.6)
		+ 5 * math.sin(x * 0.0137 - z * 0.0119 + 2.1)
		+ 3 * math.sin(x * 0.026 + z * 0.021)
end

-- No line has more points than one Path2D takes. The pieces share their ends.
function HuntMap.split(points: { number }): { { number } }
	local pieces: { { number } } = {}
	local count = #points // 2
	local from = 1
	while from < count do
		local to = math.min(count, from + HuntMap.MOST - 1)
		pieces[#pieces + 1] = table.move(points, from * 2 - 1, to * 2, 1, {})
		from = to
	end
	return pieces
end

-- Lines of equal height, in studs. Walked through square by square, then joined end
-- to end, so that a whole hill is one line and not hundreds of short ones.
function HuntMap.heights(): { Line }
	local columns = math.ceil((HuntMap.X1 - HuntMap.X0) / STEP)
	local rows = math.ceil((HuntMap.Z1 - HuntMap.Z0) / STEP)
	local high: { { number } } = {}
	for row = 0, rows do
		local line = table.create(columns + 1)
		for column = 0, columns do
			line[column + 1] = lift(HuntMap.X0 + column * STEP, HuntMap.Z0 + row * STEP)
		end
		high[row + 1] = line
	end

	local lines: { Line } = {}
	for number, level in LEVELS do
		-- A crossing belongs to one side of a square, and two squares share that side.
		-- So its key joins the pieces: across sides are even, down sides odd.
		local spots: { [number]: { number } } = {}
		local links: { [number]: { number } } = {}
		local function link(a: number, b: number)
			for _, pair in { { a, b }, { b, a } } do
				local list = links[pair[1]] or {}
				links[pair[1]] = list
				table.insert(list, pair[2])
			end
		end
		local function cross(row: number, column: number, isDown: boolean): number?
			local a = high[row][column]
			local b = if isDown then high[row + 1][column] else high[row][column + 1]
			if (a < level) == (b < level) then
				return nil
			end
			local key = ((row - 1) * (columns + 2) + column) * 2 + (if isDown then 1 else 0)
			if not spots[key] then
				local t = (level - a) / (b - a)
				local x, z = HuntMap.X0 + (column - 1) * STEP, HuntMap.Z0 + (row - 1) * STEP
				spots[key] = if isDown then { x, z + t * STEP } else { x + t * STEP, z }
			end
			return key
		end
		for row = 1, rows do
			for column = 1, columns do
				local hits: { number } = {}
				for _, key in { cross(row, column, false) or 0, cross(row, column + 1, true) or 0, cross(row + 1, column, false) or 0, cross(row, column, true) or 0 } do
					if key ~= 0 then
						table.insert(hits, key)
					end
				end
				for index = 1, #hits - 1, 2 do
					link(hits[index], hits[index + 1])
				end
			end
		end
		local isDone: { [number]: boolean } = {}
		local function follow(first: number)
			if isDone[first] then
				return
			end
			local points: { number } = {}
			local at: number? = first
			local last = first
			while at do
				isDone[at] = true
				last = at
				table.insert(points, spots[at][1])
				table.insert(points, spots[at][2])
				local found: number? = nil
				for _, other in links[at] do
					if not isDone[other] then
						found = other
						break
					end
				end
				at = found
			end
			-- All the way round.
			if #points > 6 and table.find(links[last], first) then
				table.insert(points, spots[first][1])
				table.insert(points, spots[first][2])
			end
			-- A hill smaller than this is only a speck.
			if #points >= 10 then
				for _, piece in HuntMap.split(points) do
					table.insert(lines, { points = piece, isStrong = number % 3 == 0 })
				end
			end
		end
		-- From the ends first, then what is closed.
		local keys: { number } = {}
		for key in links do
			table.insert(keys, key)
		end
		table.sort(keys)
		for _, key in keys do
			if #links[key] == 1 then
				follow(key)
			end
		end
		for _, key in keys do
			follow(key)
		end
	end
	return lines
end

local function flat(points: { MapPlan.Spot }): { number }
	local list: { number } = {}
	for _, p in points do
		table.insert(list, p.x)
		table.insert(list, p.z)
	end
	return list
end

-- Every road, the launch site's loop and the way out of the garage with them.
function HuntMap.roads(): { { number } }
	local list: { { number } } = {}
	for _, road in MapPlan.ROADS do
		table.insert(list, flat(MapPlan.smooth(road.points, road.bend or 0, 60)))
	end
	table.insert(list, flat(MapPlan.smooth({ { x = -170, z = 175 }, { x = 170, z = 175 }, { x = 170, z = 405 }, { x = -170, z = 405 }, { x = -170, z = 175 } }, 30, 60)))
	table.insert(list, { 0, 40, 0, 175 })
	table.insert(list, { -10, 73, 240, 73 })
	return list
end

-- From the garage to the mark: the jump, or the way round.
function HuntMap.route(mark: Mark, isRound: boolean?): { number }
	local points = table.clone(MapPlan.ROUTES[mark.part][if isRound then 2 else 1])
	local last = points[#points]
	if math.abs(last.x - mark.x) > 1 then
		table.insert(points, { x = mark.x, z = last.z })
	end
	table.insert(points, { x = mark.x, z = mark.z })
	return flat(MapPlan.smooth(points, 30, 60))
end

-- Where a road goes over the water, and a cross there, as two lines, for one that is shut.
function HuntMap.crossing(mark: Mark, way: string): MapPlan.Spot
	local spot = RoadBlocks.SPOTS[mark.part][way]
	return { x = spot.x, z = spot.z }
end
function HuntMap.cross(at: MapPlan.Spot, size: number): { { number } }
	return { { at.x - size, at.z - size, at.x + size, at.z + size }, { at.x - size, at.z + size, at.x + size, at.z - size } }
end

-- The water runs on past the edge of the map.
function HuntMap.water(): { Box }
	local list: { Box } = {}
	for _, name in { "FUEL", "GUIDANCE", "KEYS" } do
		for _, r in MapPlan.PITS[name] do
			local z0 = if r.z0 <= MapPlan.BOUNDS.z0 then HuntMap.Z0 - 10 else r.z0
			local z1 = if r.z1 >= MapPlan.BOUNDS.z1 then HuntMap.Z1 + 10 else r.z1
			table.insert(list, { x = (r.x0 + r.x1) / 2, z = (z0 + z1) / 2, wide = r.x1 - r.x0, deep = z1 - z0 })
		end
	end
	return list
end

function HuntMap.houses(): { Box }
	local list = table.clone(HuntMap.ROOFS)
	for _, house in MapPlan.HOUSES do
		local isTurned = math.abs(math.sin(math.rad(house.face))) > 0.7
		table.insert(list, { x = house.x, z = house.z, wide = if isTurned then house.deep else house.wide, deep = if isTurned then house.wide else house.deep })
	end
	return list
end

return HuntMap
