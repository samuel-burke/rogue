--!strict
-- The small places EON hides in on the wide map, beside its three big ones
-- (docs/EON_MOVES.md): a town hall, a pump house, a data center. Numbers only, no
-- `game` in here. server/HideSites.luau builds them, shared/Search.luau moves EON
-- between them, and tests_pure/hide_places.spec.luau checks that each one fits.
--
-- TO ADD ONE: a line in LIST, and a function with the same `look` in HideSites.luau for
-- what stands around it. Everything else reads this list. The test says what is wrong
-- with the spot if something is in its way.
--
-- x is east, z is south, in studs, as in shared/MapPlan.luau.

export type Bank = "Near" | "West" | "East"
-- As NestRules.Place.
export type Cover = { x: number, z: number, wide: number, tall: number, deep: number, degrees: number }
export type Place = {
	name: string, -- on the wall and on the phone
	look: string, -- which building
	x: number, -- where the machine stands
	z: number,
	degrees: number, -- 0: its front looks north, 90 west, 180 south, 270 east
	hear: string, -- what is on the line while EON is there (Search.SOUNDS)
	mast: { x: number, z: number }, -- its way out
	covers: { Cover },
}

local HidePlaces = {}

-- The ground one takes up, in the machine's own space, whose front is -Z: from the
-- back of the building to the last wall.
HidePlaces.WIDE = 16 -- to each side
HidePlaces.BACK, HidePlaces.FRONT = 14, 38

-- From the machine to the map: `right` as it looks at you is its own x, `ahead` is out
-- of its front.
local function spot(x: number, z: number, degrees: number, right: number, ahead: number): (number, number)
	local turn = math.rad(degrees)
	return x + math.cos(turn) * right - math.sin(turn) * ahead, z - math.sin(turn) * right - math.cos(turn) * ahead
end
HidePlaces.spot = spot

-- Low walls, from the edge of the ground to the plugs, never far apart.
local WALLS = { { -11, 20, 0 }, { 5, 23, 0 }, { -4, 34, 0 }, { 12, 35, 0 } }

local function place(name: string, look: string, hear: string, x: number, z: number, degrees: number, mast: { number }, last: { number }?): Place
	local covers: { Cover } = {}
	-- `last` is the outer wall, where a road leaves less room.
	for _, info in { WALLS[1], WALLS[2], WALLS[3], last or WALLS[4] } do
		local cx, cz = spot(x, z, degrees, info[1], info[2])
		table.insert(covers, { x = cx, z = cz, wide = 8, tall = 5, deep = 1.6, degrees = degrees + info[3] })
	end
	local mx, mz = spot(x, z, degrees, mast[1], mast[2])
	return { name = name, look = look, x = x, z = z, degrees = degrees, hear = hear, mast = { x = mx, z = mz }, covers = covers }
end

HidePlaces.LIST = {
	-- On this side of the water: no jump.
	place("TOWN HALL", "Hall", "BELLS", -256, 21, 180, { -20, 27 }),
	place("PUMPS", "Pumps", "WATER", 136, 122, 90, { -20, 24 }),
	place("LOOKOUT", "Lookout", "WIND", -254, 268, 270, { -20, 26 }, { 12, 29, 0 }),
	place("TUNNEL", "Tunnel", "WIND", 236, 232, 90, { 20, 28 }),
	place("SOLAR", "Solar", "HUM", 582, 252, 90, { -20, 28 }),
	-- Over the river.
	place("CROSSING", "Signals", "BELLS", -492, 158, 180, { -20, 30 }),
	place("FERRY", "Ferry", "WATER", -424, 262, 180, { 20, 30 }),
	-- Over the canal.
	place("DATA CENTER", "Data", "ENGINES", 344, 44, 90, { 0, 46 }),
	place("DAM", "Dam", "WATER", 588, 94, 90, { 0, 44 }),
	-- The open country in the south: a long drive.
	place("RANGER POST", "Hall", "BELLS", -134, 660, 270, { -20, 26 }),
	place("RELAY", "Lookout", "WIND", 80, 790, 270, { -20, 26 }),
	place("FREIGHT", "Data", "ENGINES", -10, 1294, 0, { 0, 46 }),
	place("WATERWORKS", "Pumps", "WATER", -476, 916, 0, { -20, 24 }),
} :: { Place }

-- Which side of the water that is. Nobody has to jump on the way from one place to
-- another on the same side.
function HidePlaces.bank(x: number, z: number): Bank
	if x < -370 then
		return "West"
	elseif x > 176 and z < 134 then
		return "East"
	end
	return "Near"
end

-- Whether that is on the ground of one of them.
function HidePlaces.isOn(x: number, z: number, margin: number): boolean
	for _, one in HidePlaces.LIST do
		local turn = math.rad(one.degrees)
		local dx, dz = x - one.x, z - one.z
		local right = math.cos(turn) * dx - math.sin(turn) * dz
		local ahead = -math.sin(turn) * dx - math.cos(turn) * dz
		if math.abs(right) < HidePlaces.WIDE + margin and ahead > -HidePlaces.BACK - margin and ahead < HidePlaces.FRONT + margin then
			return true
		end
		if (x - one.mast.x) ^ 2 + (z - one.mast.z) ^ 2 < (4 + margin) ^ 2 then
			return true
		end
	end
	return false
end

return HidePlaces
