--!strict
-- The water of the wide map (MapPlan.PITS), as somebody finds it who is in it. Samuel,
-- Dec 24: "I don't like that falling in the water just puts you back." So nobody is put
-- back any more: you swim, the current takes you along, and you climb out at one of the
-- LADDERS, on whichever bank you like. Numbers and rules only, no `game` in here.
--
--   server/River.luau       the ladders, the cold, and what becomes of a car in there
--   server/Sinking.luau     how a car goes down
--   client/River.luau       the current, the splashes and what drips
--
-- x is east, z is south, in studs, as in MapPlan.luau.

local HidePlaces = require("./HidePlaces")
local MapPlan = require("./MapPlan")

type Rect = MapPlan.Rect
type Bank = HidePlaces.Bank
-- `outX`, `outZ` point from the bank over the water. `reach` is how far a jetty carries
-- it out from there, 0 for one on the wall.
export type Ladder = { x: number, z: number, outX: number, outZ: number, reach: number, bank: Bank }
export type Spot = { x: number, z: number, wayX: number, wayZ: number, bank: Bank, isJump: boolean }

local River = {}

-- HOW HIGH -------------------------------------------------------------------------

River.SURFACE, River.FLOOR = -8, -16 -- on the terrain's own grid of 4
River.IN = River.SURFACE + 1.5 -- somebody whose middle is under this is in it
River.OUT = 1.5 -- and over this has climbed out: standing on the bank it is at 3
-- The car's middle. It would ride on the water as on a road at 1.6 over it.
River.CAR_IN = River.SURFACE + 2.6
River.TRUCK_IN = River.SURFACE + 3.2

-- THE LADDERS ------------------------------------------------------------------------

River.LADDER_TOP = 1 -- over the ground, as the base's other ladders
River.WIDE = 4 -- two next to each other
-- A body that swims lies flat and stops with its middle 5.1 from the bank, seen in Studio.
River.ARMS = 7.5
River.GRIP = 4.6 -- upright, on the rungs
River.INLAND = 7 -- from the edge to where somebody or something stands safely

-- Each bank: which way is out, the line it is on, how far the jetties go, and where the
-- ladders are along it. On both sides of every jump and bridge, just clear of it.
local BANKS: { { alongX: boolean, out: number, line: number, reach: number?, at: { number } } } = {
	-- The river, the base's side and the other one.
	{ alongX = false, out = -1, line = -348, at = { -40, 4, 48, 98 } },
	{ alongX = false, out = -1, line = -340, at = { 138, 166, 194, 234, 264, 305, 355, 393, 431, 462, 508, 560, 614, 668, 722, 778, 834, 886, 940, 994, 1048, 1102, 1156, 1210, 1264, 1310, 1345 } },
	{ alongX = false, out = 1, line = -392, at = { -40, 4, 48, 94 } },
	{ alongX = false, out = 1, line = -400, at = { 138, 166, 194, 234, 270, 305, 355, 393, 431, 462, 508, 560, 614, 668, 722, 778, 834, 886, 940, 994, 1048, 1102, 1156, 1210, 1264, 1310, 1345 } },
	-- The canal, down past the plant's bridge and round the corner.
	{ alongX = false, out = 1, line = 148, at = { -38, 5, 48, 98, 147 } },
	{ alongX = false, out = -1, line = 204, at = { -38, 5, 48, 98 } },
	{ alongX = true, out = -1, line = 156, at = { 178, 216, 262, 308 } },
	{ alongX = true, out = 1, line = 112, at = { 216, 262, 308 } },
	-- The lake is wide: a jetty for each. Then the far side of the dam.
	{ alongX = true, out = 1, line = 112, reach = 17, at = { 352, 396, 440, 484 } },
	{ alongX = true, out = -1, line = 200, reach = 17, at = { 352, 396, 440, 484 } },
	{ alongX = true, out = 1, line = 112, reach = 17, at = { 535 } },
	{ alongX = true, out = 1, line = 112, at = { 578 } },
	{ alongX = true, out = -1, line = 200, reach = 17, at = { 535, 580 } },
}

River.LADDERS = {} :: { Ladder }
for _, side in BANKS do
	for _, along in side.at do
		local x, z = if side.alongX then along else side.line, if side.alongX then side.line else along
		local outX, outZ = if side.alongX then 0 else side.out, if side.alongX then side.out else 0
		-- Which bank that is, asked on the ground behind it.
		local bank = HidePlaces.bank(x - outX * 4, z - outZ * 4)
		table.insert(River.LADDERS, { x = x, z = z, outX = outX, outZ = outZ, reach = side.reach or 0, bank = bank })
	end
end

-- Where it is taken hold of, in the water.
function River.foot(ladder: Ladder): (number, number)
	local far = ladder.reach + 3
	return ladder.x + ladder.outX * far, ladder.z + ladder.outZ * far
end

-- On firm ground behind it.
function River.top(ladder: Ladder): (number, number)
	return ladder.x - ladder.outX * River.INLAND, ladder.z - ladder.outZ * River.INLAND
end

-- The nearest one, on this bank if one is named, and how far a swim it is.
function River.nearest(x: number, z: number, bank: Bank?): (Ladder, number)
	local best, least = River.LADDERS[1], math.huge
	for _, ladder in River.LADDERS do
		local fx, fz = River.foot(ladder)
		local far = math.sqrt((fx - x) ^ 2 + (fz - z) ^ 2)
		-- Nobody swims through the dam.
		if (x < River.DAM) ~= (ladder.x < River.DAM) then
			far += 200
		end
		if far < least and (bank == nil or ladder.bank == bank) then
			best, least = ladder, far
		end
	end
	return best, least
end

-- Whether a rock or a tree of this size here is in the way of one.
function River.isAtLadder(x: number, z: number, margin: number): boolean
	for _, ladder in River.LADDERS do
		local dx, dz = x - ladder.x, z - ladder.z
		local out = dx * ladder.outX + dz * ladder.outZ
		local along = math.abs(dx * ladder.outZ + dz * ladder.outX)
		if along < River.WIDE / 2 + margin and out > -River.INLAND - margin and out < ladder.reach + 4 + margin then
			return true
		end
	end
	return false
end

-- On a bridge that stands: that is over the water and not in it. Not the three
-- that EON may blow: Sortie.luau knows which of them stand.
-- Somebody in the water here, who wants to go that way, has a ladder in reach. A body
-- that swims does not take hold of one by itself: client/River.luau does it for them.
function River.isReaching(x: number, z: number, wayX: number, wayZ: number): boolean
	local ladder = River.nearest(x, z)
	local dx, dz = x - ladder.x, z - ladder.z
	local out = dx * ladder.outX + dz * ladder.outZ
	local along = math.abs(dx * ladder.outZ + dz * ladder.outX)
	return along < River.WIDE / 2 + 4 and out > ladder.reach and out < ladder.reach + River.ARMS and wayX * ladder.outX + wayZ * ladder.outZ < -0.3
end

-- Where the hands take hold of the nearest one: x and z, upright and close enough to climb.
function River.grip(x: number, z: number): (number, number, Ladder)
	local ladder = River.nearest(x, z)
	local along = math.clamp((x - ladder.x) * -ladder.outZ + (z - ladder.z) * ladder.outX, -1.4, 1.4)
	local out = ladder.reach + River.GRIP
	return ladder.x + ladder.outX * out - ladder.outZ * along, ladder.z + ladder.outZ * out + ladder.outX * along, ladder
end

function River.isOnBridge(x: number, z: number): boolean
	for _, bridge in MapPlan.BRIDGES do
		if MapPlan.isIn({ bridge.lane }, x, z, 1) then
			return true
		end
	end
	return false
end

-- THE CURRENT -------------------------------------------------------------------------------

River.SPEED = 4 -- studs a second. People swim about five times as fast
River.CALM = 14 -- this near a ladder it lets go of you, or nobody could take hold

River.DAM = (MapPlan.BRIDGES[2].lane.x0 + MapPlan.BRIDGES[2].lane.x1) / 2

-- Where one can be, in pieces that the dam does not cut through.
River.POOLS = {} :: { Rect }
for _, name in { "FUEL", "GUIDANCE", "KEYS" } do
	for _, r in MapPlan.PITS[name] do
		if r.x0 < River.DAM and r.x1 > River.DAM then
			table.insert(River.POOLS, { x0 = r.x0, x1 = River.DAM - 6, z0 = r.z0, z1 = r.z1 })
			table.insert(River.POOLS, { x0 = River.DAM + 6, x1 = r.x1, z0 = r.z0, z1 = r.z1 })
		else
			table.insert(River.POOLS, r)
		end
	end
end

-- North along the river. South down the canal, east round the corner, and out into the
-- lake, where it dies away. Slower towards an end, so that nobody is held against it.
function River.flow(x: number, z: number): (number, number)
	if not MapPlan.isWater(x, z) then
		return 0, 0
	end
	local fx, fz, share = 0, 0, 1
	if x < 0 then
		fz = -1
		share = math.clamp((z - MapPlan.PITS.FUEL[1].z0 - 12) / 40, 0, 1)
	elseif x < 204 then
		if z < 112 then
			fz = 1
		else
			-- To the middle of the way out, sooner the further down it already is.
			fx, fz = 1, math.clamp((134 - z) / 22, -1, 1)
			local long = math.sqrt(fx * fx + fz * fz)
			fx, fz = fx / long, fz / long
		end
	elseif x < River.DAM then
		fx = 1
		share = math.clamp((470 - x) / 140, 0, 1)
	end
	local _, far = River.nearest(x, z)
	share *= math.clamp((far - 3) / (River.CALM - 3), 0, 1)
	return fx * River.SPEED * share, fz * River.SPEED * share
end

-- THE COLD -------------------------------------------------------------------------------------

River.COLD_AFTER = 12 -- seconds in it before it hurts
River.COLD_HURTS = 5 -- of a hundred, a second. A body mends one of them by itself
River.WARMS = 3 -- how much faster it goes away on land

-- How cold somebody is after this much longer, and what that takes from them.
function River.chill(cold: number, isIn: boolean, dt: number): (number, number)
	if not isIn then
		return math.max(0, cold - River.WARMS * dt), 0
	end
	local after = math.min(cold + dt, River.COLD_AFTER + 30)
	return after, River.COLD_HURTS * math.max(0, after - math.max(cold, River.COLD_AFTER))
end

-- A CAR IN IT ---------------------------------------------------------------------------------------

River.LET_OUT = 2 -- seconds until whoever still sits in it is outside, at the surface
River.WASHES_UP = 5 -- until it is on a bank again. Later, if they are still swimming
River.CORE_LOSES = 20 -- of a hundred
River.CORE_KEEPS = 5 -- and never the last of it: water alone does not end a strike

-- How high its middle is and how far the nose is down, in degrees, from `y` where it came
-- in to `low` on the bottom.
function River.sinks(t: number, y: number, low: number): (number, number)
	local top = River.SURFACE
	local keys = { { 0, y, 4 }, { 0.45, top - 1.4, 10 }, { 0.95, top + 0.5, 13 }, { River.LET_OUT, top - 0.4, 24 }, { 3.1, top - 3.4, 34 }, { 4.5, low, 7 } }
	for index = 2, #keys do
		local a, b = keys[index - 1], keys[index]
		if t < b[1] then
			local share = math.clamp((t - a[1]) / (b[1] - a[1]), 0, 1)
			share = share * share * (3 - 2 * share)
			return a[2] + (b[2] - a[2]) * share, a[3] + (b[3] - a[3]) * share
		end
	end
	return low, keys[#keys][3]
end

-- The nearest place to this one that is water and `room` from every wall.
function River.keepIn(x: number, z: number, room: number): (number, number)
	local bestX, bestZ, least = x, z, math.huge
	for _, r in River.POOLS do
		local inX, inZ = math.min(room, (r.x1 - r.x0) / 2), math.min(room, (r.z1 - r.z0) / 2)
		local nx, nz = math.clamp(x, r.x0 + inX, r.x1 - inX), math.clamp(z, r.z0 + inZ, r.z1 - inZ)
		local far = (nx - x) ^ 2 + (nz - z) ^ 2
		if far < least then
			bestX, bestZ, least = nx, nz, far
		end
	end
	return bestX, bestZ
end

-- Where it is washed up. At the jumps with the whole run-up before it, elsewhere on the
-- road that is nearest. Never on a block of EON's (RoadBlocks.luau) or in its sight.
River.SPOTS = {} :: { Spot }
local function spot(x: number, z: number, wayX: number, wayZ: number, isJump: boolean)
	table.insert(River.SPOTS, { x = x, z = z, wayX = wayX, wayZ = wayZ, bank = HidePlaces.bank(x, z), isJump = isJump })
end
for _, name in { "FUEL", "GUIDANCE", "KEYS" } do
	local jump = MapPlan.JUMPS[name]
	local way = if jump.far.x > jump.near.x then 1 else -1
	spot(jump.near.x - way * MapPlan.RUN, jump.near.z, way, 0, true)
	spot(jump.far.x + way * MapPlan.RUN, jump.far.z, -way, 0, true)
end
spot(-286, 214, -1, 0, false) -- before the mill bridge
spot(170, 215, 0, 1, false) -- on the launch site's loop, by the corner of the canal
spot(400, 301, 1, 0, false) -- between the tunnel and the dam road
spot(509, 256, 0, -1, false) -- before the dam
spot(509, 84, 0, 1, false) -- and past it
-- Down the river in the south there is a flat strip along both banks.
for _, z in { 560, 740, 960, 1140, 1300 } do
	local way = if z < 860 then 1 else -1 -- to the bridge
	spot(-326, z, 0, way, false)
	spot(-414, z, 0, way, false)
end

-- The one for whoever climbs out here, or for a car that went in here. `isFree` leaves
-- out those that something stands on, unless all are taken.
function River.washUp(bank: Bank, x: number, z: number, isFree: ((spot: Spot) -> boolean)?): Spot
	local best: Spot?, least = nil, math.huge
	for _, one in River.SPOTS do
		if one.bank == bank then
			local far = (one.x - x) ^ 2 + (one.z - z) ^ 2
			if isFree and not isFree(one) then
				far += 1e7
			end
			if far < least then
				best, least = one, far
			end
		end
	end
	return best or River.SPOTS[1]
end

export type Rider = { bank: Bank?, isGone: boolean } -- where they climbed out, dead or left

-- Which bank it goes to. The first of its people to climb out decides, so that it is
-- always where somebody can get at it. Nil while they are all still swimming: the cold
-- sees to it that this ends. With nobody left it is the bank it came from.
function River.decide(since: number, riders: { Rider }, first: Bank?, from: Bank): Bank?
	if since < River.WASHES_UP then
		return nil
	elseif first then
		return first
	end
	for _, rider in riders do
		if not rider.isGone then
			return nil
		end
	end
	return from
end

return River
