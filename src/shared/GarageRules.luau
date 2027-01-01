--!strict
-- The garage by the base: where it stands, what a bay is, and how fast it mends. Only
-- numbers and sums here. server/Garage.luau runs it, client/Garage.luau shows the list.
--
-- Samuel, Dec 31: "there can just be a garage at base to spawn Cars", "No button needed",
-- "Walk into garage and spawn car", "Garage can fix car if you wait a few seconds",
-- "Or drive into it".

local GarageRules = {}

-- HOW LONG A REPAIR TAKES. Seconds from a wreck to as new. One that is half hurt takes half.
GarageRules.MEND_SECONDS = 10
GarageRules.HIT_PAUSE = 3 -- seconds it stops for, when something hits the vehicle
GarageRules.MEND_SPEED = 4 -- studs a second: slower than this it is standing

GarageRules.TOWED = 50 -- what is left of a wreck when it is back the next day
GarageRules.LEFT_IN_BAY = 60 -- seconds with nobody near, and the bay is free again
GarageRules.LEFT_OUTSIDE = 60 -- the same for one left behind out there
GarageRules.NEAR_BAY, GarageRules.NEAR_OUTSIDE = 25, 350 -- studs that are near

-- WHERE. On the north side of the road round the launch site: out of the gate and to the
-- right, where the test lot has its first row. It is open to the road, in the south.
GarageRules.BAYS = 6
GarageRules.WIDE = 16 -- a bay. The Goliath is 10.1, and its doors open
GarageRules.LONG = 28 -- the Bulwark is 24.6
GarageRules.TALL = 13 -- under the roof. The Longhaul is 9.7
GarageRules.EAST = -22
GarageRules.WEST = GarageRules.EAST - GarageRules.BAYS * GarageRules.WIDE
GarageRules.SOUTH = 163
GarageRules.NORTH = GarageRules.SOUTH - GarageRules.LONG

-- Bay 1 is the one nearest to the gate.
function GarageRules.middle(bay: number): (number, number)
	return GarageRules.EAST - (bay - 0.5) * GarageRules.WIDE, (GarageRules.NORTH + GarageRules.SOUTH) / 2
end

function GarageRules.isIn(x: number, z: number): boolean
	return x > GarageRules.WEST and x < GarageRules.EAST and z > GarageRules.NORTH and z < GarageRules.SOUTH
end

-- The bay that is, and nil outside.
function GarageRules.bayAt(x: number, z: number): number?
	if not GarageRules.isIn(x, z) then
		return nil
	end
	return math.clamp(math.ceil((GarageRules.EAST - x) / GarageRules.WIDE), 1, GarageRules.BAYS)
end

-- Is a vehicle whose middle is there in the way of this bay? One that stands across the way
-- out counts too.
function GarageRules.blocks(bay: number, x: number, z: number): boolean
	local atX, atZ = GarageRules.middle(bay)
	return math.abs(x - atX) < GarageRules.WIDE * 0.62 and math.abs(z - atZ) < 23
end

-- The bays, nearest to there first.
function GarageRules.nearest(x: number): { number }
	local list = {}
	for bay = 1, GarageRules.BAYS do
		table.insert(list, bay)
	end
	table.sort(list, function(a, b)
		local far, other = math.abs(GarageRules.middle(a) - x), math.abs(GarageRules.middle(b) - x)
		return if far == other then a < b else far < other
	end)
	return list
end

-- What a repair gives in so many seconds.
function GarageRules.mend(seconds: number): number
	return 100 / GarageRules.MEND_SECONDS * seconds
end

return GarageRules
