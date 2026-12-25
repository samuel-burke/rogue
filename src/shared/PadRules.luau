--!strict
-- EON's walkers at the rocket, on the last night, in numbers. server/PadWalkers.luau
-- moves them by this.
--
--   THEY COME    out of the dark from both sides, once the crew has been told to go
--   THEY WORK    at the legs the rocket stands on, until somebody comes over the field.
--                Then they leave that and come: whoever flies has to get past them
--   THE LIFT     nobody is hit at the foot of the tower. They stay as far from the button
--                as it can be pressed from, and an arm's length more, so it can never be
--                taken or shut off
--   THE END      in the last seconds they only pry, so nobody who is late misses the ship
--                because of them. Then the engines light, over their heads
--
-- Shot down, one does not come back. They have no guns and do nothing to the rocket or
-- the base. No `game` in here, so tests_pure/pad.spec.luau can check it all.

local PadRules = {}

local V = Vector3.new

PadRules.AT = 8 -- on the night's clock. "Get to the rocket" is said at 5
PadRules.TOLD = 17 -- the crew hears of it once their other orders have had their time
PadRules.STAGGER = 3
PadRules.CALM = 20 -- this long before it leaves they go for nobody any more

-- The field they keep somebody off. In the open, short of the ramps and the other tower.
PadRules.MIDDLE = V(0, 0, 318)
PadRules.RADIUS = 62

-- The button of the lift works from 14 studs, and an arm reaches seven and a half.
PadRules.LIFT = V(15, 0, 330)
PadRules.KEEP_OFF = 22

PadRules.GROUND = -0.1
PadRules.FROM = { V(-120, 0, 300), V(120, 0, 300) } -- the first from the west, and in turn

-- Where each stands to work, what it pries at, and where on the ring it turns in.
export type Spot = { at: Vector3, leg: Vector3, turnIn: number }
PadRules.SPOTS = {
	{ at = V(-13.2, 0, 331.75), leg = V(-8.25, 0, 331.75), turnIn = 3 },
	{ at = V(-8.25, 0, 326.6), leg = V(-8.25, 0, 331.75), turnIn = 1 },
	{ at = V(-13.2, 0, 348.25), leg = V(-8.25, 0, 348.25), turnIn = 3 },
	{ at = V(-8.25, 0, 353.4), leg = V(-8.25, 0, 348.25), turnIn = 5 },
} :: { Spot }

-- Right round the rocket and its tower, clear of the lamps on the ground.
PadRules.RING = { V(0, 0, 296), V(-34, 0, 302), V(-36, 0, 330), V(-38, 0, 376), V(0, 0, 382), V(44, 0, 376), V(52, 0, 335), V(44, 0, 300) }

-- One alone gets one. Never more than there are places to stand.
function PadRules.count(crew: number): number
	return if crew <= 1 then 1 elseif crew == 2 then 2 elseif crew <= 4 then 3 else 4
end

local function flat(way: Vector3): number
	return V(way.X, 0, way.Z).Magnitude
end

function PadRules.isByLift(at: Vector3): boolean
	return flat(at - PadRules.LIFT) < PadRules.KEEP_OFF
end

function PadRules.isOnField(at: Vector3): boolean
	return flat(at - PadRules.MIDDLE) <= PadRules.RADIUS
end

-- Straight there without coming near the button?
local function isOpen(from: Vector3, to: Vector3): boolean
	local way = V(to.X - from.X, 0, to.Z - from.Z)
	local length = way.Magnitude
	if length < 0.1 then
		return true
	end
	local along = math.clamp((V(PadRules.LIFT.X - from.X, 0, PadRules.LIFT.Z - from.Z)):Dot(way.Unit), 0, length)
	-- It may stand right on the edge and walk away from there.
	return along < 0.1 or not PadRules.isByLift(from + way.Unit * along)
end

-- To its place from wherever it is, points on the floor: out to the ring, the shorter way
-- round, and in.
function PadRules.route(at: Vector3, spot: Spot): { Vector3 }
	if flat(at - spot.at) < 6 then
		return { spot.at }
	end
	local first, least = spot.turnIn, math.huge
	for index, point in PadRules.RING do
		local far = flat(at - point)
		if far < least and isOpen(at, point) then
			first, least = index, far
		end
	end
	local count = #PadRules.RING
	local ahead = (spot.turnIn - first) % count
	local step = if ahead <= count / 2 then 1 else -1
	local list = {}
	for turn = 0, if step > 0 then ahead else count - ahead do
		table.insert(list, PadRules.RING[(first - 1 + turn * step) % count + 1])
	end
	table.insert(list, spot.at)
	return list
end

return PadRules
