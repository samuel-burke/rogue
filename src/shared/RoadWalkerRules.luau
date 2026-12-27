--!strict
-- EON's walkers on the road (server/RoadWalkers.luau, Config.RoadWalkers). Where they wait,
-- how many, and when they step out. No `game` in here.
--
-- They stand off the verge. When the car comes they walk out into its lane. Fast enough and
-- the car goes through one, which costs a dent; a heavy one costs a good deal more, so that
-- one is for steering round, or for whoever has a gun. A car that stops beside one is hit.
--
-- They stand one behind the other, on turns left and right of the car's lane: a way through
-- is always there. Never for the truck, and never between somebody and a jump.

local RaidRules = require("./RaidRules")
local RoadTrapRules = require("./RoadTrapRules")
local ThrowRules = require("./ThrowRules")

type Spot = RoadTrapRules.Spot

local RoadWalkerRules = {}

RoadWalkerRules.SPOTS = {
	{ kind = "Walkers", x = -88, z = 73, half = 9, alongX = true, side = 1 },
	{ kind = "Walkers", x = -509, z = 214, half = 10, alongX = true, side = -1 },
	{ kind = "Walkers", x = -634, z = 272, half = 10, alongX = false, side = -1 },
	{ kind = "Walkers", x = -520, z = 330, half = 10, alongX = true, side = -1 },
	{ kind = "Walkers", x = 216, z = 301, half = 11, alongX = true, side = -1 },
	{ kind = "Walkers", x = 330, z = 73, half = 10, alongX = true, side = -1 },
	-- The open country in the south.
	{ kind = "Walkers", x = 140, z = 1000, half = 13, alongX = false, side = 1 },
	{ kind = "Walkers", x = 509, z = 560, half = 13, alongX = false, side = -1 },
	{ kind = "Walkers", x = 60, z = 1230, half = 13, alongX = true, side = 1 },
	{ kind = "Walkers", x = -460, z = 860, half = 13, alongX = true, side = 1 },
	{ kind = "Walkers", x = -634, z = 540, half = 13, alongX = false, side = -1 },
} :: { any }

RoadWalkerRules.OFF = 14 -- studs off the road where they come from
RoadWalkerRules.WAIT = 2 -- and where they wait
RoadWalkerRules.APART = 24 -- along the road, one to the next
RoadWalkerRules.SEEN, RoadWalkerRules.NEAREST = 330, 75 -- they are put there with the car this far off
RoadWalkerRules.GONE = 200 -- past them by this much, and they are gone
RoadWalkerRules.LEAD = { 0.6, 2.4 } -- seconds before it is there: they step out
RoadWalkerRules.SET = 0.9 -- and from here on they go where they were going: it can be steered round
RoadWalkerRules.LEAST_PACE = 70
RoadWalkerRules.DENT, RoadWalkerRules.HEAVY_DENT = ThrowRules.DENT, ThrowRules.HEAVY_DENT -- of the hull, for going through one
-- Beside a car that stands or crawls.
RoadWalkerRules.REACH = 10.5
RoadWalkerRules.BLOW, RoadWalkerRules.HEAVY_BLOW = 7, 12
RoadWalkerRules.CLOSE, RoadWalkerRules.CLOSE_SPEED = 14, 60 -- past one like that is a near miss

-- How many times on each way. The way home of the very first trip is the helicopter's.
function RoadWalkerRules.budget(day: number, trip: number): { out: number, home: number }
	return { out = 1, home = if day <= 1 and trip <= 1 then 0 else 1 }
end

-- With no strike on, for whoever is out driving: seconds until the first of them, from one lot
-- to the next, and for somebody who has just set out again.
RoadWalkerRules.ROAM_NEAREST = 210 -- nobody sees them turn up
RoadWalkerRules.ROAM_FIRST, RoadWalkerRules.ROAM_AGAIN, RoadWalkerRules.ROAM_FRESH = { 15, 35 }, { 35, 75 }, { 8, 20 }

-- Now and then one war machine in place of them (server/War.luau's guards), only out in the open
-- country and never as the first thing of a day.
RoadWalkerRules.WAR_KINDS = { "Tracker", "Breacher", "Longshot" }
RoadWalkerRules.WAR_CHANCE = 0.45
RoadWalkerRules.WAR_FROM = 500 -- this far south of the base's middle
RoadWalkerRules.WAR_SEES = 170 -- a car is there soon
RoadWalkerRules.WAR_LEFT = 420 -- gone with nobody this near

function RoadWalkerRules.hasWar(spot: Spot, met: number, roll: number): boolean
	return spot.z >= RoadWalkerRules.WAR_FROM and met >= 1 and roll < RoadWalkerRules.WAR_CHANCE
end

function RoadWalkerRules.count(day: number, crew: number): number
	return math.clamp(day, 1, 3) + (if crew >= 4 then 1 else 0)
end

-- The last one of them.
function RoadWalkerRules.hasHeavy(day: number, isHomeward: boolean): boolean
	return day >= 3 or (day == 2 and isHomeward)
end

-- `index` of them, `off` studs off the road.
function RoadWalkerRules.standAt(spot: Spot, index: number, count: number, off: number): Vector3
	local across = RoadTrapRules.across(spot) * (spot.side or 1)
	return Vector3.new(spot.x, 0, spot.z)
		+ across * (spot.half + off)
		+ RoadTrapRules.along(spot) * ((index - (count + 1) / 2) * RoadWalkerRules.APART)
end

-- Where on the road one goes: the car's lane, and every second one the other half of it.
function RoadWalkerRules.goal(spot: Spot, index: number, count: number, car: Vector3): Vector3
	local across = RoadTrapRules.across(spot)
	local lane = (car - Vector3.new(spot.x, 0, spot.z)):Dot(across)
	local most = spot.half - 3
	lane = math.clamp(lane, -most, most)
	if index % 2 == 0 then
		lane = math.clamp(if lane > 0 then lane - spot.half else lane + spot.half, -most, most)
	end
	local base = RoadWalkerRules.standAt(spot, index, count, 0)
	return base - across * (spot.side or 1) * spot.half + across * lane
end

-- Whether somebody in a car there is on the way to it, and soon enough.
function RoadWalkerRules.isComing(spot: Spot, at: Vector3, vel: Vector3): boolean
	local along, across = RoadTrapRules.along(spot), RoadTrapRules.across(spot)
	local way = Vector3.new(spot.x - at.X, 0, spot.z - at.Z)
	local far, speed = way:Dot(along), vel:Dot(along)
	if speed < 0 then
		far, speed = -far, -speed
	end
	if far <= 0 or speed < 15 or at.Y > 6 or math.abs(way:Dot(across)) > spot.half + 2 then
		return false
	end
	local lead = far / math.max(speed, RoadWalkerRules.LEAST_PACE)
	return lead >= RoadWalkerRules.LEAD[1] and lead <= RoadWalkerRules.LEAD[2] and RoadTrapRules.isPastJumps(spot, at)
end

-- On the same straight, not round a corner.
function RoadWalkerRules.isOnLine(spot: Spot, at: Vector3): boolean
	return math.abs((at - Vector3.new(spot.x, 0, spot.z)):Dot(RoadTrapRules.across(spot))) <= spot.half + 4
end

-- Whether that one may still change its mind about the lane.
function RoadWalkerRules.isOpen(spot: Spot, walker: Vector3, at: Vector3, speed: number): boolean
	return math.abs((walker - at):Dot(RoadTrapRules.along(spot))) > RoadWalkerRules.SET * math.max(speed, RoadWalkerRules.LEAST_PACE)
end

function RoadWalkerRules.isRam(gap: number, speed: number): boolean
	return gap < RaidRules.RAM_REACH + 1.5 and speed >= RaidRules.RAM_SPEED * 0.9
end

return RoadWalkerRules
