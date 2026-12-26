--!strict
-- EON's hold on the road (server/RoadTraps.luau, client/RoadTrapFx.luau, Config.RoadTraps).
-- Where it is, and when it may happen. No `game` in here, so tests_pure/road_traps.spec.luau
-- can drive through it.
--
--   ARM     a barrier at the verge comes down over the side of the road the car is on.
--           Through it costs a little, as through any post
--   HAULER  one of the army's trucks at the verge, nobody in it. Its lamps come on, and it
--           pulls out over most of the road
--   POLE    a transformer that leans on a prop beside the road, sparking. Somebody drives
--           through the prop, or shoots it, and it blows: whatever flies near drops or is
--           blind for a while. That one is theirs, not EON's
--
-- There is always GAP studs of road left, on the side that is open. It is seldom: at most
-- one each way, none on the first trip of a first day, and none while anybody is along who
-- has never been out before. Never for the truck.

local MapPlan = require("./MapPlan")

export type Spot = {
	kind: "Arm" | "Hauler" | "Pole" | "Walkers",
	x: number,
	z: number,
	half: number, -- of the road
	alongX: boolean, -- the road goes along x
	side: number?, -- which verge: 1 is to larger x or z
	degrees: number?,
}

local RoadTrapRules = {}

RoadTrapRules.GAP = 9.5 -- the car is 7.9 wide
RoadTrapRules.SPOTS = {
	{ kind = "Hauler", x = -470, z = 330, half = 10, alongX = true, side = -1 },
	{ kind = "Hauler", x = 432, z = 301, half = 11, alongX = true, side = -1 },
	{ kind = "Arm", x = -112, z = 73, half = 9, alongX = true },
	{ kind = "Arm", x = 391, z = 301, half = 11, alongX = true },
} :: { Spot }
RoadTrapRules.POLES = {
	{ kind = "Pole", x = -262, z = 119, half = 11, alongX = false, side = 1 },
	{ kind = "Pole", x = -206, z = 255, half = 12, alongX = false, side = -1 },
	{ kind = "Pole", x = 372, z = 301, half = 11, alongX = true, side = -1 },
	{ kind = "Pole", x = -634, z = 306, half = 10, alongX = false, side = -1 },
} :: { Spot }

-- THE ARM: seconds of red lamps and motor, then of coming down
RoadTrapRules.ARM_TELL, RoadTrapRules.ARM_FALLS, RoadTrapRules.ARM_STAYS = 0.5, 0.8, 5
-- THE HAULER
RoadTrapRules.HAULER = Vector3.new(17.6, 5.4, 7.4) -- long, tall, wide
RoadTrapRules.HAULER_TELL, RoadTrapRules.HAULER_GOES, RoadTrapRules.HAULER_STAYS = 0.8, 0.9, 7
RoadTrapRules.HAULER_OFF = 3 -- studs from the road, waiting
RoadTrapRules.HAULER_HARM = 14
RoadTrapRules.HARD = 35 -- studs a second into it that count
-- THE POLE
RoadTrapRules.POLE_CREAKS = 0.7
RoadTrapRules.POLE_REACH, RoadTrapRules.POLE_BLINDS = 62, 80 -- drones, and the helicopter
RoadTrapRules.POLE_HITS = 3 -- shots
RoadTrapRules.PROP_OFF = 1.6 -- studs of the prop's foot from the road
RoadTrapRules.PROP_LEAST = 25 -- studs a second through it

RoadTrapRules.CLOSE, RoadTrapRules.CLOSE_SPEED = 5.5, 60 -- past it this near, this fast: a near miss
RoadTrapRules.LEAST_PACE = 90 -- studs a second it reckons with at least: they speed up
RoadTrapRules.SLOWEST = 40 -- under that nothing happens
RoadTrapRules.LEAD_MOST = 2.8
RoadTrapRules.WORDS = { "THIS ROAD IS MINE", "TURN BACK", "I SEE YOU", "GIVE IT BACK", "NO EXIT" }
RoadTrapRules.PLAIN = "ROAD OPEN"

function RoadTrapRules.across(spot: Spot): Vector3
	return if spot.alongX then Vector3.zAxis else Vector3.xAxis
end
function RoadTrapRules.along(spot: Spot): Vector3
	return if spot.alongX then Vector3.xAxis else Vector3.zAxis
end

-- How many each way may have. `trip` is which of the day this is.
function RoadTrapRules.budget(day: number, trip: number, roll: number): { out: number, home: number }
	if day <= 1 and trip <= 1 then
		return { out = 0, home = 0 }
	end
	-- One of the two for certain, and both every third time.
	return { out = if roll < 0.62 then 1 else 0, home = if roll > 0.38 then 1 else 0 }
end

-- Long enough before that it is down when they have seen it, plus time to steer.
function RoadTrapRules.least(spot: Spot): number
	return if spot.kind == "Arm"
		then RoadTrapRules.ARM_TELL + RoadTrapRules.ARM_FALLS + 0.15
		else RoadTrapRules.HAULER_TELL + RoadTrapRules.HAULER_GOES + 0.15
end

-- Never with a jump still to come: they would land in it.
function RoadTrapRules.isPastJumps(spot: Spot, at: Vector3): boolean
	for _, jump in MapPlan.JUMPS do
		local low, high = math.min(at.X, spot.x), math.max(at.X, spot.x)
		local near, far = math.min(jump.near.x, jump.far.x), math.max(jump.near.x, jump.far.x)
		if spot.alongX and math.abs(jump.near.z - spot.z) < 20 and far > low and near < high then
			return false
		end
	end
	return true
end

-- Whether it may go off now, for a car there. False is also "not yet".
function RoadTrapRules.mayFire(spot: Spot, at: Vector3, vel: Vector3): boolean
	local along, across = RoadTrapRules.along(spot), RoadTrapRules.across(spot)
	local way = Vector3.new(spot.x - at.X, 0, spot.z - at.Z)
	local far, speed = way:Dot(along), vel:Dot(along)
	if speed < 0 then
		far, speed = -far, -speed
	end
	if speed < RoadTrapRules.SLOWEST or far <= 0 or at.Y > 5 or math.abs(vel.Y) > 10 then
		return false
	end
	if math.abs(way:Dot(across)) > spot.half or MapPlan.toRoad(at.X, at.Z) > 1 then
		return false
	end
	if not RoadTrapRules.isPastJumps(spot, at) then
		return false
	end
	local lead = far / math.max(speed, RoadTrapRules.LEAST_PACE)
	return lead >= RoadTrapRules.least(spot) and lead <= RoadTrapRules.LEAD_MOST
end

-- The side of the road the car is on: that one is closed.
function RoadTrapRules.sideOf(spot: Spot, at: Vector3): number
	return if (at - Vector3.new(spot.x, 0, spot.z)):Dot(RoadTrapRules.across(spot)) >= 0 then 1 else -1
end

-- How long an arm is, from its post 2 off the road to where the gap begins.
function RoadTrapRules.armLong(spot: Spot): number
	return spot.half * 2 - RoadTrapRules.GAP + 2
end

-- Where the middle of the hauler is, `share` of the way out.
function RoadTrapRules.haulerAt(spot: Spot, share: number): CFrame
	local side = spot.side or 1
	local across = RoadTrapRules.across(spot) * side
	local long = RoadTrapRules.HAULER.X
	local from = spot.half + RoadTrapRules.HAULER_OFF + long / 2
	local to = RoadTrapRules.GAP - spot.half + long / 2
	local eased = share * share * (3 - 2 * share)
	local at = Vector3.new(spot.x, MapPlan.TOP, spot.z) + across * (from + (to - from) * eased)
	-- Its front is +X, as the convoy's: towards the road.
	return CFrame.fromMatrix(at, -across, Vector3.yAxis)
end

-- The car (its middle, its half sizes) against a box, from above.
function RoadTrapRules.touches(box: CFrame, size: Vector3, car: CFrame): boolean
	for _, x in { -3.3, 0, 3.3 } do
		for _, z in { -7, -3.5, 0, 3.5, 7 } do
			local at = box:PointToObjectSpace((car * CFrame.new(x, 0, z)).Position)
			if math.abs(at.X) < size.X / 2 + 0.6 and math.abs(at.Z) < size.Z / 2 + 0.6 and math.abs(at.Y) < size.Y / 2 + 1.5 then
				return true
			end
		end
	end
	return false
end

return RoadTrapRules
