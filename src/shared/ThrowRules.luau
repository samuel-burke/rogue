--!strict
-- A car through one of EON's walkers (server/Raid.luau, client/Walkers.luau), in numbers.
-- No `game` in here.
--
-- It is thrown: up and to the side it was hit on, over and over, down, and along the ground.
-- That costs it half of what it can take. It lies there, gets up again, and the second time
-- it stays down (Samuel, Dec 26).
-- A heavy one hardly flies, and takes the pace out of the car. And some get hold of the
-- bonnet (server/RoadWalkers.luau) and beat on it from there. They come off when the car is
-- rolled, when it brakes hard or is thrown about, or when somebody shoots them.

local ThrowRules = {}

ThrowRules.PULL = 62 -- studs a second, a second: down
ThrowRules.SLIDE = 0.55 -- seconds along the ground
ThrowRules.MOST = 50 -- studs a second along
ThrowRules.KEEPS, ThrowRules.HEAVY_KEEPS = 0.9, 0.55 -- of the car's pace

ThrowRules.COSTS = 0.55 -- of all it can take, so twice is the end, unless it has had the time to mend
ThrowRules.HEAVY_COSTS = 0.12 -- a large one only gets up angry
ThrowRules.DENT, ThrowRules.HEAVY_DENT = 4, 16 -- and what it costs the car
ThrowRules.LIES, ThrowRules.RISES = 1.1, 1 -- seconds on its back, and getting up

-- THROWING THE CAR (Samuel, Dec 26: "sometimes the bot maybe can grab the car and toss it")
-- Only a heavy one can: it stands, takes the car by the nose and throws it past itself.
-- In the air it rolls over once, and whoever drives can roll against that.
ThrowRules.TOSSES = 0.4 -- of the times, driven into or stood beside
ThrowRules.TOSS_REST = 20 -- seconds before one throws again
ThrowRules.TOSS_UP, ThrowRules.TOSS_OUT, ThrowRules.TOSS_KEEPS = 46, 26, 0.45
ThrowRules.TOSS_ROLL = 6.6 -- radians a second

-- What the car flies off with. `side` is the side of it the machine is on.
function ThrowRules.toss(speed: Vector3, away: Vector3): Vector3
	local flat = Vector3.new(speed.X, 0, speed.Z) * ThrowRules.TOSS_KEEPS
	local out = Vector3.new(away.X, 0, away.Z)
	if out.Magnitude > 0.1 then
		flat += out.Unit * ThrowRules.TOSS_OUT
	end
	return flat + Vector3.new(0, ThrowRules.TOSS_UP, 0)
end

function ThrowRules.tosses(isHeavy: boolean, since: number, roll: number): boolean
	return isHeavy and since > ThrowRules.TOSS_REST and roll < ThrowRules.TOSSES
end

-- HOLDING ON
ThrowRules.SURE, ThrowRules.RARE = 40, 130 -- studs a second: nearly always, hardly ever
ThrowRules.EVERY = 1.7 -- seconds from blow to blow
ThrowRules.BLOW = 5 -- of the hull
ThrowRules.TIRED = 0.16 -- the car's pace is taken over this long
ThrowRules.TUG = 90 -- studs a second, a second: more than this pulls at it. A bend does not
ThrowRules.HOLDS = 13 -- how much of that it stands
ThrowRules.BACK = 9 -- a second, it takes hold again
ThrowRules.FORGETS = 30 -- studs a second, a second: how fast its own pace goes once the car has lost it
ThrowRules.STOPPED = 14 -- slower than this it climbs down
ThrowRules.OVER = -0.35 -- the roof points down this much

-- `side`: +1 or -1 of `along`, which way it was off the car's middle.
function ThrowRules.away(speed: Vector3, side: number, isHeavy: boolean): Vector3
	local flat = Vector3.new(speed.X, 0, speed.Z)
	local pace = flat.Magnitude
	if pace < 1 then
		return Vector3.zero
	end
	local along = flat / pace
	local across = Vector3.new(-along.Z, 0, along.X) * (if side < 0 then -1 else 1)
	local go = math.min(pace * 0.6, ThrowRules.MOST) * (if isHeavy then 0.4 else 1)
	return along * go + across * go * 0.42 + Vector3.new(0, (if isHeavy then 9 else 15) + go * 0.2, 0)
end

function ThrowRules.airTime(v: Vector3): number
	return 2 * v.Y / ThrowRules.PULL
end

-- Where it is after `t` seconds, from where it stood. It lies on the ground at the end.
function ThrowRules.at(v: Vector3, t: number): Vector3
	local air = ThrowRules.airTime(v)
	local flown = math.min(t, air)
	local flat = Vector3.new(v.X, 0, v.Z)
	local slid = math.clamp(t - air, 0, ThrowRules.SLIDE)
	-- Half its pace is gone with the landing, the rest along the ground.
	local along = flown + 0.5 * (slid - slid * slid / (2 * ThrowRules.SLIDE))
	return flat * along + Vector3.new(0, math.max(0, v.Y * flown - ThrowRules.PULL * flown * flown / 2), 0)
end

-- How far along it comes to rest.
function ThrowRules.reach(v: Vector3): number
	return ThrowRules.at(v, ThrowRules.airTime(v) + ThrowRules.SLIDE).Magnitude
end

-- Until it lies still. From then on a car can hit it again.
function ThrowRules.landed(v: Vector3): number
	return ThrowRules.airTime(v) + ThrowRules.SLIDE
end

-- Whether it gets hold of the car. `roll` is 0 to 1.
function ThrowRules.grabs(pace: number, isHeavy: boolean, roll: number): boolean
	local share = math.clamp((pace - ThrowRules.SURE) / (ThrowRules.RARE - ThrowRules.SURE), 0, 1)
	return not isHeavy and roll < 0.85 - 0.65 * share
end

-- What is left of its hold, `pull` the car's change of pace, a second. Nothing: it is off.
function ThrowRules.hold(left: number, pull: number, dt: number): number
	if pull > ThrowRules.TUG then
		return left - (pull - ThrowRules.TUG) * dt
	end
	return math.min(ThrowRules.HOLDS, left + ThrowRules.BACK * dt)
end

return ThrowRules
