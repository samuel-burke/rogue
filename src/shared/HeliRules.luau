--!strict
-- The helicopter EON sends after the car, in numbers and as a brain. The server
-- (server/Helicopter.luau) builds it and does what this says, client/Helicopter.luau
-- draws it, and tests_pure/helicopter.spec.luau flies it. No `game` in here.
--
-- How it hunts, so that it can be read, fooled and beaten without a word on the screen:
--
--   COME     low over the hills at the edge of the map. It is heard first
--   SEARCH   a white light sweeps the road ahead of the car. It goes by what it hears: an
--            engine, a shot. Somebody who is quiet has to be found with the light
--   LOCK     that long in the light and it is on you: the light goes red and stays on
--            you, and a tone climbs. Out of the light, or under something, and it is off
--   FIRE     nine rounds that walk down the road to where you WILL be. The course is the
--            one you had when it began: turn, brake or be under something, and it is not you
--   REST     then it leaves you alone for a moment
--   WAIT     where there are guards it stays back. One fight at a time
--   PULSE    instead of FIRE, for a car that has just boosted: the light goes a cold blue and
--            has to hold it for a moment more, then a dart comes down. It puts out the
--            boost for some seconds. Never twice without a burst in between
--   LEAVE    it has not seen anybody for too long, or it is over
--   DOWN     shot: it comes down beside the road, never on it
--
-- It never fires without a LOCK, and at people alone it takes longer over that.
--
-- How the chase tightens and lets go (HEAT, 0 to 1):
--   Every second in the light makes it bolder, and twice that for somebody who dawdles. It
--   comes closer, hangs on the tail, cuts in low over the road ahead and looks back at you.
--   Out of the light it cools. Under a roof or trees for SLIP_AFTER and it has lost you: its
--   light swings away over where it last had you, and it is deaf for a moment.
--   It is fast and heavy. Brake hard with it on your tail and it goes on over you.
--   It learns. Somebody who gets out of its bursts the same way twice finds the next one
--   lying there. Straight on is the way out of that one, and so is anything new.
--
-- And how it is shot down:
--   HULL     anywhere. The long way
--   LAMP     the light under its chin. Without it only what is loud is found, and only close
--   ENGINE   behind the rotor. It counts double, and then it smokes and is slow
--   TAIL     the small rotor. The hardest to hit, and the quickest way to bring it down

local HidePlaces = require("./HidePlaces")
local MapPlan = require("./MapPlan")
local RoadAhead = require("./RoadAhead")

export type Mode = "Come" | "Search" | "Lock" | "Fire" | "Pulse" | "Rest" | "Wait" | "Leave" | "Down" | "Wreck" | "Gone"
export type Spot = "Hull" | "Lamp" | "Engine" | "Tail"
export type Prey = {
	key: any,
	at: Vector3,
	vel: Vector3,
	isCar: boolean,
	isHidden: boolean, -- something is between them, above all a roof
	isLoud: boolean,
	isBoosting: boolean?,
	isDecoy: boolean?, -- a siren: it goes there, and forgets how close it was behind the car
}
export type Pose = "Beside" | "Behind" | "Ahead"
-- What somebody did to get out of a burst.
export type Dodge = "Left" | "Right" | "Brake" | "Boost"
export type Habit = { [string]: number }
export type View = {
	preys: { Prey },
	isAlone: boolean, -- one player in the game
	isOver: boolean, -- the strike is, or they are nearly home
	place: Vector3?, -- where the guards are. Near it they are left to them
}
export type Burst = { from: Vector3, vel: Vector3, points: { Vector3 }, shot: number, isHit: boolean }
export type Event =
	{ kind: "Lock", key: any }
	| { kind: "Lost" }
	| { kind: "Burst", points: { Vector3 } }
	| { kind: "Land", at: Vector3, hits: { Prey } }
	| { kind: "Missed", key: any } -- a whole burst, and nothing
	| { kind: "Crash", at: Vector3 }
	| { kind: "Dart", at: Vector3 } -- on its way, and lands there in DART_FLIES
	| { kind: "Jam", at: Vector3, hits: { Prey } }
	| { kind: "Slipped" } -- they got away from it under something
	| { kind: "Overshot" } -- and it went on over them
	| { kind: "Learned", dodge: Dodge } -- the first burst that lies where they always go
export type Heli = {
	random: Random,
	mode: Mode,
	since: number, -- seconds in it
	clock: number,
	at: Vector3,
	vel: Vector3,
	face: number, -- which way its nose points, in radians. 0 is -Z
	spot: Vector3, -- the middle of its light, on the ground
	guess: Vector3, -- where it takes them to be
	guessVel: Vector3,
	heardAt: Vector3, -- where it last heard anybody
	silentFor: number, -- and how long ago that is
	key: any, -- whom it is after
	inLight: number,
	outOf: number, -- how long whom it has locked has been out of sight
	lostFor: number, -- since anybody was in the light
	burst: Burst?,
	hull: number,
	hullMost: number,
	took: number, -- since it last broke off
	calm: number, -- seconds since it was last hit
	mendTo: number, -- it wins back no more than this
	duckTill: number,
	duckTo: Vector3, -- off whoever it is after
	lamp: number,
	engine: number,
	tail: number,
	exit: Vector3,
	fallsFrom: Vector3,
	fallsTo: Vector3,
	fallsFor: number,
	heat: number, -- how sure of itself it is, 0 to 1
	isCar: boolean, -- what it is after
	hiddenFor: number, -- how long whoever it is after has been under something
	deafUntil: number, -- on its clock
	slipsAt: number, -- not again before
	pose: Pose,
	poseUntil: number,
	fast: number, -- how fast the car has just been
	paceWas: Vector3, -- its velocity, a moment behind
	push: Vector3, -- how it is speeding up
	carry: number, -- seconds more that it is carried on past it
	carriesAt: number, -- not again before
	boostedAt: number, -- when it last saw the car boost
	pulsedAt: number,
	hasFired: boolean, -- since the last dart, or none yet
	dart: Vector3?,
	habit: Habit,
	hasLearned: boolean,
	hasWaited: boolean, -- it left because they were busy: it may come again
}

local HeliRules = {}

-- NUMBERS -------------------------------------------------------------------------------

-- WHEN IT COMES. `strike` is which trip of the day this is.
-- Samuel, Dec 25, after playing: "Is the heli in the game?" Nobody new could meet it.
HeliRules.DAY_ONE = { [-2] = 0.75, [-1] = 0.8, [0] = 0.88, [1] = 0.92, [2] = 0.96, [3] = 1 } :: { [number]: number } -- after the first trip
HeliRules.LATER = { [-2] = 0.85, [-1] = 0.9, [0] = 0.95, [1] = 0.97, [2] = 1, [3] = 1 } :: { [number]: number }
HeliRules.AGAIN = 0.95 -- times that, right after a drive that had it
HeliRules.HOMEWARD = 0.15 -- this many of them only come for the core on the way home
HeliRules.ROAM_AFTER = { 14, 40 } -- with no strike on: seconds somebody is out there until it comes
HeliRules.ROAM_AGAIN = { 45, 110 } -- and from when it left until it is back
HeliRules.AFTER = { 0.2, 1.2 } -- seconds on the road until it is sent

-- THE HUNT
HeliRules.DOUBTS = 5 -- seconds without a sound until it goes back to the last one
HeliRules.WIDE = 13 -- studs from the middle of its light to the edge
-- It has eyes as well: somebody on foot in the open, this near for this long, is seen, lamp
-- or no lamp. Time enough to slip away without a sound, not to stand there.
-- With the lamp shot out it went by noise alone, and hung over people who stood still.
HeliRules.EYES, HeliRules.EYES_TAKE = 32, 3
HeliRules.BLIND_WIDE = 7 -- and what it sees round the point it looks at without one
HeliRules.LIGHT_SPEED = 215 -- the car does 120, and 185 while its boost lasts
HeliRules.REACH = 120 -- how far off it can point the light, along the ground
HeliRules.HEARS = 240
HeliRules.HEARS_AT, HeliRules.HEARS_WAY = 3.4, 3 -- how fast it catches on to where, and which way
HeliRules.KEEN = 0.6 -- that much faster at full heat
HeliRules.SEE, HeliRules.SEE_BLIND = 0.35, 0.9 -- seconds in the light until it is on you
HeliRules.SEE_CAR = 0.22 -- something that big, with its lamps on
HeliRules.TELL, HeliRules.TELL_ALONE = 1.2, 1.5 -- and from there to the first round
HeliRules.SLIPS = 0.35 -- out of sight this long and it has lost you
HeliRules.REST, HeliRules.REST_ALONE = 2.4, 3.4
HeliRules.GIVE_UP, HeliRules.GIVE_UP_ALONE = 24, 18
HeliRules.NEAR_PLACE = 125 -- studs from the machine: there the guards see to them
HeliRules.WAITS = 40
HeliRules.STIRRED = 9 -- seconds it goes for somebody who shoots at it while it waits

-- THE BURST. Rounds land every GAP from LEAD on, from FROM studs ahead of the target to
-- PAST behind it.
HeliRules.ROUNDS = 9
HeliRules.LEAD, HeliRules.GAP = 0.25, 0.13
HeliRules.FROM, HeliRules.PAST = 28, -7
HeliRules.HIT_CAR, HeliRules.HIT_PERSON = 5.5, 3.6 -- studs from where a round lands
-- Two rounds of a burst hit somebody who stands still: three bursts for a whole person alone.
-- It was 12, and one could stand there and shoot it down (Dec 26).
HeliRules.HARM_CAR, HeliRules.HARM_PERSON = 10, 26
HeliRules.ALONE = 0.7 -- times that for people alone. Sortie.luau does it for the car
HeliRules.CLOSE_SPEED = 55 -- a burst that misses a car this fast was a near miss

-- THE CHASE
HeliRules.WARMS, HeliRules.WARMS_SLOW = 0.075, 0.15 -- a second in the light
HeliRules.SLOW = 50 -- studs a second: under that is dawdling
HeliRules.WARMS_LOCK = 0.06
HeliRules.COOLS, HeliRules.COOLS_HIDDEN = 0.025, 0.12
HeliRules.HUNTED, HeliRules.CLOSE = 0.35, 0.7 -- the steps
HeliRules.SLIP_FROM, HeliRules.SLIP_AFTER = 0.2, 0.9 -- heat, and seconds under something
HeliRules.DEAF = 4.5 -- seconds
HeliRules.SLIP_AGAIN = 14
HeliRules.OFF_CLOSE = 22 -- instead of OFF, at full heat
HeliRules.REST_CAR, HeliRules.REST_CLOSE = 0.7, 0.75 -- times REST after a car, and at full heat
HeliRules.POSES = {
	Beside = { seconds = 4.5, low = 34 },
	Behind = { seconds = 2.2, low = 27 },
	Ahead = { seconds = 3.4, low = 24 },
} :: { [string]: { seconds: number, low: number } }
HeliRules.TAILS, HeliRules.LEADS = 25, 85 -- studs behind and in front
-- Beside a car it keeps so far ahead of it and to one side: there the driver sees it. (Dec
-- 25: "I still don't see much of the heli". It was in the picture a third of the time.)
HeliRules.BESIDE_AHEAD, HeliRules.BESIDE_OFF = 75, 26
HeliRules.BESIDE_PACE = 60 -- a slower car has it nearer, where a lamp still blinds it (WatchRules.luau)
HeliRules.AHEAD_MOST = 90 -- with what the car does meanwhile. Its light has to reach back to it
HeliRules.BRAKED = 50 -- studs a second lost at once, and slower than STOPPED now: a hard stop
HeliRules.STOPPED = 48 -- no bend of the roads needs that
HeliRules.CARRIED, HeliRules.CARRY_AGAIN = 1.4, 10
HeliRules.LEARNS = 2 -- times the same way out, and more often than any other
HeliRules.LEAN_SIDE, HeliRules.LEAN_BRAKE, HeliRules.LEAN_BOOST = 11, -34, 26 -- studs, by the last round

-- THE DART
HeliRules.PULSE_TELL, HeliRules.PULSE_TELL_ALONE = 1.0, 1.3 -- the blue light, after the red one
HeliRules.PULSE_FROM = 0.6 -- so long red before it turns blue
HeliRules.DART_FLIES = 0.5
HeliRules.JAM_REACH = 11
HeliRules.JAM_SECONDS = 6 -- shared/CarRide.luau has what that does
HeliRules.PULSE_AGAIN = 20
HeliRules.PULSE_AFTER = 4 -- seconds since it saw the boost

-- WHAT IT TAKES. A bullet is 1, one from the rifle a little more. Samuel, Dec 26: "Heli was
-- too easy to take down". It was made for the sidearm: thirty from the rifle in its engine
-- were enough. And then: "very hard to take down", "more like 6
-- mags": 210 is six magazines of thirty at 1.15, five by way of the engine, four in the tail
-- rotor, for whoever can hit that. What it lost it keeps for the day.
HeliRules.HULL, HeliRules.HULL_EACH, HeliRules.HULL_MOST = 210, 90, 1200
HeliRules.LAMP, HeliRules.ENGINE, HeliRules.TAIL, HeliRules.TAIL_EACH = 14, 36, 140, 60
-- Each time this much of it is gone it breaks off, hard, to one side or right over them, and
-- comes back from there. Never while it has just done so.
HeliRules.DUCKS = 0.2
HeliRules.DUCK_SECONDS, HeliRules.DUCK_AGAIN = 3, 7
HeliRules.DUCK_OFF = 125
HeliRules.BLAST = 1.25 -- times what the shotgun does: it only scratches that far up
HeliRules.HURT = 0.5 -- with this much left it smokes

-- FLYING
HeliRules.OFF = 32 -- studs from them, along the ground
HeliRules.LOW = 34 -- over flat ground
HeliRules.SPEED, HeliRules.SPEED_LAME = 165, 100
HeliRules.SPEED_CHASE = 178 -- after a car. A little less than its boost, which does not last
HeliRules.PULL = 110
HeliRules.PULL_CHASE = 260
HeliRules.CLIMB = 60
HeliRules.TURN = 2.4 -- radians a second
HeliRules.WAIT_OFF = 135
HeliRules.GONE = 14 -- seconds at the most until it is off the map
HeliRules.WRECK = 80 -- seconds the wreck lies there

-- The joints of the model (assets/helicopter/build_helicopter.py), from the hull's.
HeliRules.JOINTS = {
	Hull = Vector3.new(0, 0, 0),
	Engine = Vector3.new(0, 2.1, 2.6),
	Rotor = Vector3.new(0, 4.5, -0.4),
	TailRotor = Vector3.new(0.95, 3.5, 17.1),
	Lamp = Vector3.new(0, -2.75, -4.2),
	Cannon = Vector3.new(0, -2, -7.5),
} :: { [string]: Vector3 }

-- What is there to be shot at, as boxes.
HeliRules.BOXES = {
	Hull = { at = Vector3.new(0, 0, -3), size = Vector3.new(4.5, 5, 5) },
	Lamp = { at = Vector3.new(0, -2.75, -4.2), size = Vector3.new(2, 2, 2) },
	Engine = { at = Vector3.new(0, 2.2, 2.8), size = Vector3.new(4.6, 2, 4.6) },
	Tail = { at = Vector3.new(0.6, 3.5, 17.1), size = Vector3.new(1.2, 4.4, 4.4) },
} :: { [string]: { at: Vector3, size: Vector3 } }

local FLAT = Vector3.new(1, 0, 1)

-- WHEN IT COMES --------------------------------------------------------------------------

-- `nerve` is Nerve.step. On the very first trip it always comes, but only for the core on
-- the way home: the way out is quiet, to learn the road.
function HeliRules.isFirst(number: number, strike: number): boolean
	return number <= 1 and strike <= 1
end

function HeliRules.chance(number: number, strike: number, nerve: number, hadLast: boolean): number
	local step = math.clamp(nerve, -2, 3)
	if HeliRules.isFirst(number, strike) then
		return 1
	end
	local odds = if number <= 1 then HeliRules.DAY_ONE[step] else HeliRules.LATER[step]
	return odds * (if hadLast then HeliRules.AGAIN else 1)
end

-- Of the drones that would be after the car, how many still are.
function HeliRules.share(count: number): number
	return count // 2
end

-- THE LAND BELOW IT -----------------------------------------------------------------------

type Tall = { x: number, z: number, wide: number, tall: number }
-- It goes over these.
local TALLS: { Tall } = {}
for _, house in MapPlan.HOUSES do
	table.insert(TALLS, { x = house.x, z = house.z, wide = math.max(house.wide, house.deep) / 2 + 20, tall = house.tall })
end
for _, list in { MapPlan.DISHES, MapPlan.TANKS, { MapPlan.WATER_TOWER } } :: { any } do
	for _, it in list do
		table.insert(TALLS, { x = it.x, z = it.z, wide = it.wide / 2 + 20, tall = it.tall })
	end
end
for _, mast in MapPlan.LAMP_MASTS do
	table.insert(TALLS, { x = mast.x, z = mast.z, wide = 20, tall = 24 })
end
table.insert(TALLS, { x = -520, z = MapPlan.CRANE.z, wide = 42, tall = MapPlan.CRANE.tall })

-- And round these: the base, the rocket, the mast on the hill, the cooling towers.
HeliRules.AVOID = {
	{ x = 0, z = 20, wide = 95 },
	{ x = 0, z = 340, wide = 62 },
	{ x = 80, z = 135, wide = 34 },
	{ x = 392, z = -18, wide = 44 },
	{ x = 440, z = -34, wide = 42 },
}

-- The lowest it may be there.
function HeliRules.floor(x: number, z: number, base: number?): number
	local open = base or HeliRules.LOW
	if open < HeliRules.LOW and (MapPlan.isCovered(x, z) or MapPlan.toRoad(x, z) > 4) then
		open = HeliRules.LOW -- only over the road itself
	end
	local low = math.max(open, MapPlan.height(x, z) + 26)
	if z < -66 then
		low = math.max(low, MapPlan.height(x, z) + 52) -- the power line runs there
	end
	for _, wood in MapPlan.WOODS do
		if MapPlan.isIn({ wood.area }, x, z, 14) then
			low = math.max(low, MapPlan.height(x, z) + 44)
			break
		end
	end
	-- Should the wind of its own speed carry it over the edge of the base all the same.
	if x * x + (z - 20) ^ 2 < 95 ^ 2 then
		low = math.max(low, 64)
	end
	for _, it in TALLS do
		if math.abs(x - it.x) < it.wide and math.abs(z - it.z) < it.wide then
			low = math.max(low, it.tall + 12)
		end
	end
	return low
end

-- That point, or the nearest one that is not on top of what it goes round.
local function around(at: Vector3): Vector3
	for _, it in HeliRules.AVOID do
		local middle = Vector3.new(it.x, 0, it.z)
		local away = (at - middle) * FLAT
		if away.Magnitude < it.wide then
			local way = if away.Magnitude > 0.5 then away.Unit else Vector3.xAxis
			at = middle + way * it.wide + Vector3.yAxis * at.Y
		end
	end
	return at
end

local EDGE = 115 -- behind the ridges all around

-- Where it comes from: behind the hills, far from the car.
-- `way` is where the car goes: rather from ahead, so that it does not have to catch up first.
function HeliRules.start(random: Random, car: Vector3, way: Vector3?): Vector3
	local b = MapPlan.BOUNDS
	local best, least = Vector3.new(b.x0 - EDGE, 0, b.z0 - EDGE), math.huge
	for _ = 1, 24 do
		local x, z
		if random:NextNumber() < 0.5 then
			x, z = random:NextNumber(b.x0 - EDGE, b.x1 + EDGE), if random:NextNumber() < 0.5 then b.z0 - EDGE else b.z1 + EDGE
		else
			x, z = if random:NextNumber() < 0.5 then b.x0 - EDGE else b.x1 + EDGE, random:NextNumber(b.z0 - EDGE, b.z1 + EDGE)
		end
		local away = ((Vector3.new(x, 0, z) - car) * FLAT).Magnitude
		local score = if away < 240 then 1e4 - away else math.abs(away - 290)
		if way and way.Magnitude > 20 then
			score -= 90 * ((Vector3.new(x, 0, z) - car) * FLAT).Unit:Dot(way.Unit)
		end
		if score < least then
			best, least = Vector3.new(x, 0, z), score
		end
	end
	return Vector3.new(best.X, HeliRules.floor(best.X, best.Z), best.Z)
end

local function exitFrom(at: Vector3): Vector3
	local b = MapPlan.BOUNDS
	local west, east, north, south = at.X - b.x0, b.x1 - at.X, at.Z - b.z0, b.z1 - at.Z
	local least = math.min(west, east, north, south)
	local far = EDGE + 25
	return if least == west then Vector3.new(b.x0 - far, 0, at.Z)
		elseif least == east then Vector3.new(b.x1 + far, 0, at.Z)
		elseif least == north then Vector3.new(at.X, 0, b.z0 - far)
		else Vector3.new(at.X, 0, b.z1 + far)
end

-- WHERE IT COMES DOWN ---------------------------------------------------------------------

local trees: { MapPlan.Tree }? = nil
local function isByTree(x: number, z: number, room: number): boolean
	local list = trees or MapPlan.trees()
	trees = list
	for _, tree in list do
		if (x - tree.x) ^ 2 + (z - tree.z) ^ 2 < room * room then
			return true
		end
	end
	return false
end
HeliRules.isByTree = isByTree

-- Open ground, off every road, out of the water, and nowhere near the base or a place
-- where somebody has something to do.
function HeliRules.mayCrash(x: number, z: number): boolean
	local b = MapPlan.BOUNDS
	if x < b.x0 + 20 or x > b.x1 - 20 or z < b.z0 + 14 or z > b.z1 - 14 then
		return false
	elseif x * x + (z - 20) ^ 2 < 170 ^ 2 or MapPlan.isIn({ MapPlan.SITE }, x, z, 14) or MapPlan.isIn({ MapPlan.TUNNEL.lane }, x, z, 24) then
		return false
	elseif MapPlan.toRoad(x, z) < 18 or MapPlan.isBuilt(x, z, 18) or HidePlaces.isOn(x, z, 12) then
		return false
	elseif MapPlan.isIn(MapPlan.runways(), x, z, 14) or MapPlan.height(x, z) > 9 then
		return false
	end
	for _, pits in MapPlan.PITS do
		if MapPlan.isIn(pits, x, z, 16) then
			return false
		end
	end
	for _, block in MapPlan.SOLAR do
		if MapPlan.isIn({ block.area }, x, z, 10) then
			return false
		end
	end
	for _, yard in MapPlan.YARDS do
		if (x - yard.x) ^ 2 + (z - yard.z) ^ 2 < 20 ^ 2 then
			return false
		end
	end
	local gantry = MapPlan.GANTRY
	if x > gantry.x0 - 16 and x < gantry.x1 + 16 and math.abs(z - gantry.z) < 18 then
		return false
	end
	return not isByTree(x, z, 11)
end

-- Nearest to where it drifts, and not on top of anybody.
function HeliRules.crashSpot(at: Vector3, vel: Vector3, preys: { Prey }): Vector3
	local drift = at + vel * FLAT * 0.7
	local start = math.atan2(vel.Z, vel.X)
	local function isGood(x: number, z: number): boolean
		if not HeliRules.mayCrash(x, z) then
			return false
		end
		for _, prey in preys do
			if (prey.at.X - x) ^ 2 + (prey.at.Z - z) ^ 2 < 24 ^ 2 then
				return false
			end
		end
		return true
	end
	-- Over the whole map if it has to be: over the lake there is not much.
	for far = 0, 900, 12 do
		local count = math.max(1, math.min(40, math.ceil(far / 5)))
		for turn = 0, count - 1 do
			local angle = start + turn / count * math.pi * 2
			local x, z = drift.X + math.cos(angle) * far, drift.Z + math.sin(angle) * far
			if isGood(x, z) then
				return Vector3.new(x, math.max(MapPlan.TOP, MapPlan.height(x, z)), z)
			end
		end
	end
	return Vector3.new(-600, MapPlan.TOP, 250) -- there is always one before this
end

-- THE BRAIN --------------------------------------------------------------------------------

function HeliRules.new(random: Random, car: Vector3, people: number, habit: Habit?, vel: Vector3?): Heli
	local at = HeliRules.start(random, car, vel)
	local way = (car - at) * FLAT
	local hull = math.min(HeliRules.HULL_MOST, HeliRules.HULL + HeliRules.HULL_EACH * math.max(0, people - 1))
	return {
		random = random,
		mode = "Come",
		since = 0,
		clock = random:NextNumber(0, 20),
		at = at,
		vel = way.Unit * HeliRules.SPEED,
		face = math.atan2(-way.X, -way.Z),
		spot = Vector3.new(car.X, 0, car.Z),
		guess = Vector3.new(car.X, 0, car.Z),
		guessVel = (vel or Vector3.zero) * FLAT,
		heardAt = Vector3.new(car.X, 0, car.Z),
		silentFor = 0,
		key = nil,
		inLight = 0,
		outOf = 0,
		lostFor = 0,
		burst = nil,
		hull = hull,
		hullMost = hull,
		took = 0,
		calm = 0,
		mendTo = hull,
		duckTill = -math.huge,
		duckTo = Vector3.zero,
		lamp = HeliRules.LAMP,
		engine = HeliRules.ENGINE,
		tail = HeliRules.TAIL + HeliRules.TAIL_EACH * math.max(0, people - 1),
		exit = Vector3.zero,
		fallsFrom = Vector3.zero,
		fallsTo = Vector3.zero,
		fallsFor = 0,
		heat = 0,
		isCar = false,
		hiddenFor = 0,
		deafUntil = 0,
		slipsAt = 0,
		pose = "Beside",
		poseUntil = 0,
		fast = 0,
		paceWas = Vector3.zero,
		push = Vector3.zero,
		carry = 0,
		carriesAt = 0,
		boostedAt = -math.huge,
		pulsedAt = -math.huge,
		hasFired = true, -- so the first thing it does may be the dart
		dart = nil,
		habit = habit or {}, -- the same table: whoever keeps it has what was learned
		hasLearned = false,
		hasWaited = false,
	}
end

local function set(heli: Heli, mode: Mode)
	heli.mode = mode
	heli.since = 0
end

local function leave(heli: Heli)
	heli.exit = exitFrom(heli.at)
	heli.burst = nil
	heli.dart = nil
	heli.heat = 0
	set(heli, "Leave")
end

function HeliRules.isDown(heli: Heli): boolean
	return heli.mode == "Down" or heli.mode == "Wreck" or heli.mode == "Gone"
end

function HeliRules.wide(heli: Heli): number
	return if heli.lamp > 0 then HeliRules.WIDE else HeliRules.BLIND_WIDE
end

local function preyOf(heli: Heli, view: View): Prey?
	for _, prey in view.preys do
		if prey.key == heli.key then
			return prey
		end
	end
	return nil
end

local function away(a: Vector3, b: Vector3): number
	return ((a - b) * FLAT).Magnitude
end

-- A car gets no such look: getting out of the light is how one shakes it off. Only one that
-- stands there without a sound, when the lamp is out.
local function isInView(heli: Heli, prey: Prey): boolean
	return not prey.isHidden
		and heli.clock >= heli.deafUntil
		and away(prey.at, heli.at) < HeliRules.EYES
		and (not prey.isCar or (heli.lamp <= 0 and not prey.isLoud))
end

-- Whoever is in the light, the one nearest to its middle first, or else right under it.
local function seen(heli: Heli, view: View): (Prey?, boolean)
	local best: Prey?, least = nil, HeliRules.wide(heli)
	for _, prey in view.preys do
		local far = away(prey.at, heli.spot)
		if far < least and not prey.isHidden and (heli.lamp > 0 or prey.isLoud) then
			best, least = prey, far
		end
	end
	local isByEye = best == nil
	if isByEye then
		least = math.huge
		for _, prey in view.preys do
			local far = away(prey.at, heli.at)
			if far < least and isInView(heli, prey) then
				best, least = prey, far
			end
		end
	end
	return best, isByEye
end

-- What it hears moves its guess, never all the way: it is always a little behind a
-- driver who turns.
local function listen(heli: Heli, view: View, dt: number)
	local best: Prey?, least = nil, HeliRules.HEARS
	for _, prey in if heli.clock < heli.deafUntil then {} else view.preys do
		local far = away(prey.at, heli.at) - (if prey.key == heli.key then 40 else 0)
		if prey.isLoud and not prey.isHidden and far < least then
			best, least = prey, far
		end
	end
	if best then
		heli.heardAt, heli.silentFor = best.at * FLAT, 0
		if heli.key ~= best.key then
			heli.key = best.key
		end
		heli.guess += heli.guessVel * dt
		-- The surer it is of itself, the closer it follows.
		local keen = 1 + HeliRules.KEEN * heli.heat
		heli.guess = heli.guess:Lerp(best.at * FLAT, 1 - math.exp(-HeliRules.HEARS_AT * keen * dt))
		heli.guessVel = heli.guessVel:Lerp(best.vel * FLAT, 1 - math.exp(-HeliRules.HEARS_WAY * keen * dt))
	else
		-- It goes on the way they went, and then it looks round there.
		heli.guess += heli.guessVel * dt
		heli.guessVel *= math.exp(-1.6 * dt)
		-- Somebody who brakes hard has it shoot past. Then it thinks again, and comes back
		-- to where it last heard them.
		heli.silentFor += dt
		if heli.silentFor > HeliRules.DOUBTS and heli.clock >= heli.deafUntil then
			heli.guess = heli.guess:Lerp(heli.heardAt, 1 - math.exp(-0.8 * dt))
		end
	end
end

local function pointLight(heli: Heli, goal: Vector3, dt: number)
	local ground = heli.at * FLAT
	local from = goal * FLAT - ground
	if from.Magnitude > HeliRules.REACH then
		goal = ground + from.Unit * HeliRules.REACH
	end
	local way = goal * FLAT - heli.spot
	local most = HeliRules.LIGHT_SPEED * dt
	heli.spot = if way.Magnitude <= most then goal * FLAT else heli.spot + way.Unit * most
end

-- Where the light looks while it does not have anybody.
local function sweep(heli: Heli, dt: number)
	local t = heli.clock
	local pace = heli.guessVel.Magnitude
	if pace > 14 then
		-- From side to side over the road ahead of them.
		local way = heli.guessVel.Unit
		local side = Vector3.new(-way.Z, 0, way.X)
		-- The bolder it is, the less it has to look for them.
		local loose = 1 - 0.6 * math.min(1, heli.heat * 2)
		local ahead = math.min(45, pace * 0.4) * (0.35 + 0.65 * math.sin(t * 2)) * loose
		pointLight(heli, heli.guess + way * ahead + side * 11 * loose * math.sin(t * 2.9), dt)
		return
	end
	-- Round and round where it last had them, and wider all the time.
	-- Back where it last heard them, it begins again from the middle.
	local since = if heli.silentFor > HeliRules.DOUBTS then math.max(0, heli.silentFor - HeliRules.DOUBTS - 4) else heli.lostFor
	local far = math.clamp(10 + since * 2.6, 10, 46)
	local angle = t * 0.95
	local out = far * math.abs(math.cos(t * 0.62))
	pointLight(heli, heli.guess + Vector3.new(math.cos(angle) * out, 0, math.sin(angle) * out), dt)
end

local BERTH = 75 -- it begins to turn away this far out
-- `with` is how fast the goal itself goes: it keeps up with that, and closes the gap on top.
local function fly(heli: Heli, goal: Vector3, dt: number, with: Vector3?)
	local lead = with or Vector3.zero
	local isChase = lead.Magnitude > 35
	local most = if heli.engine <= 0 then HeliRules.SPEED_LAME elseif isChase then HeliRules.SPEED_CHASE else HeliRules.SPEED
	local force = if isChase and heli.engine > 0 then HeliRules.PULL_CHASE else HeliRules.PULL
	local way = (around(goal) - heli.at) * FLAT
	-- As fast as it can still stop from.
	local pace = math.min(most, math.sqrt(2 * force * 0.6 * way.Magnitude))
	local wanted = lead + (if way.Magnitude > 0.5 then way.Unit * pace else Vector3.zero)
	for _, it in HeliRules.AVOID do
		local from = (heli.at - Vector3.new(it.x, 0, it.z)) * FLAT
		local far = from.Magnitude
		if far < it.wide + BERTH and far > 0.5 then
			local out = from.Unit
			local inward = -wanted:Dot(out)
			if inward > 0 then
				-- Round it, on the side it is on already, and all the more the nearer it is.
				local much = math.clamp((it.wide + BERTH - far) / BERTH * 1.4, 0, 1)
				local side = Vector3.new(-out.Z, 0, out.X)
				local turn = if side:Dot(wanted) + side:Dot(heli.vel) * 0.5 >= 0 then 1 else -1
				wanted += (out * inward + side * turn * inward) * much
			end
			if far < it.wide then
				wanted += out * math.min(140, (it.wide - far) * 10)
			end
		end
	end
	if wanted.Magnitude > most then
		wanted = wanted.Unit * most
	end
	local level = heli.vel * FLAT
	local change = wanted - level
	local pull = force * dt
	level += if change.Magnitude <= pull then change else change.Unit * pull

	-- Up in time for what is coming.
	local low = 0
	local base = if heli.mode == "Leave" or heli.mode == "Wait" then nil else HeliRules.POSES[heli.pose].low
	for ahead = 0, 1.6, 0.4 do
		local spot = heli.at + level * ahead
		low = math.max(low, HeliRules.floor(spot.X, spot.Z, base))
	end
	local rise = math.clamp((low - heli.at.Y) * 2.5, -HeliRules.CLIMB * 0.6, HeliRules.CLIMB)
	heli.vel = Vector3.new(level.X, rise, level.Z)
	local at = heli.at + heli.vel * dt
	-- And whatever happens, not into it.
	local least = HeliRules.floor(at.X, at.Z, base) - 9
	heli.at = Vector3.new(at.X, math.max(at.Y, least), at.Z)
end

local function face(heli: Heli, way: Vector3, dt: number)
	if away(way, Vector3.zero) < 1 then
		return
	end
	local goal = math.atan2(-way.X, -way.Z)
	local turn = (goal - heli.face + math.pi) % (2 * math.pi) - math.pi
	heli.face += math.clamp(turn, -HeliRules.TURN * dt, HeliRules.TURN * dt)
end

-- Where it hangs. Cool it keeps to one side. Bolder it sits on the tail, and at its boldest
-- it comes round in front, low over the road, and looks back.
local function choosePose(heli: Heli)
	-- It aims and shoots from where they can see it, and shoot back.
	local isAiming = heli.mode == "Lock" or heli.mode == "Pulse" or heli.mode == "Fire"
	if isAiming and heli.pose == "Behind" then
		heli.poseUntil = 0
	end
	if heli.clock < heli.poseUntil then
		return
	end
	local pose: Pose = "Beside"
	if heli.heat >= HeliRules.HUNTED and heli.guessVel.Magnitude > 35 then
		if heli.pose == "Behind" then
			pose = if heli.heat >= HeliRules.CLOSE and heli.engine > 0 then "Ahead" else "Beside"
		else
			pose = if isAiming then "Beside" else "Behind"
		end
	end
	heli.pose = pose
	heli.poseUntil = heli.clock + HeliRules.POSES[pose].seconds
end

-- How far the driver's camera tips up (radians) to keep it in the picture. `eye` looks along
-- `way`, `pitch` up from level, through a lens `lens` degrees tall.
HeliRules.TIPS_MOST = math.rad(13)
HeliRules.TIPS_WITHIN = 200 -- studs along the ground
function HeliRules.tipUp(eye: Vector3, way: Vector3, pitch: number, lens: number, at: Vector3): number
	local to = at - eye
	local flat = way * FLAT
	if flat.Magnitude < 0.01 then
		return 0
	end
	local ahead = to:Dot(flat.Unit)
	local far = (to * FLAT).Magnitude
	if ahead <= 1 or far > HeliRules.TIPS_WITHIN or ahead < far * 0.6 then
		return 0
	end
	-- So it is a little below the upper edge.
	return math.clamp(math.atan2(to.Y, ahead) - pitch - math.rad(lens / 2) * 0.72, 0, HeliRules.TIPS_MOST)
end

-- Beside whoever it is after, with a view of the road ahead of them.
local function stay(heli: Heli, dt: number)
	if heli.carry > 0 then
		-- Too fast to stop: on it goes, and its light with it.
		fly(heli, heli.at + heli.vel * FLAT * 1.2, dt)
		return
	end
	if heli.clock < heli.duckTill then
		fly(heli, heli.guess + heli.duckTo, dt, heli.guessVel)
		face(heli, heli.vel, dt)
		return
	end
	choosePose(heli)
	local pace = heli.guessVel.Magnitude
	if heli.pose ~= "Beside" and pace > 25 then
		local along = heli.guessVel.Unit
		local off = if heli.pose == "Ahead" then HeliRules.LEADS else -HeliRules.TAILS
		local across = Vector3.new(-along.Z, 0, along.X) * (6 * math.sin(heli.clock * 1.3))
		fly(heli, heli.guess + along * math.min(pace * 0.45 + off, HeliRules.AHEAD_MOST) + across, dt, heli.guessVel)
		face(heli, heli.spot - heli.at, dt)
		return
	end
	local ahead = heli.guess + heli.guessVel * 0.45
	local side = (heli.at - ahead) * FLAT
	if pace > 25 then
		local along = heli.guessVel.Unit
		local right = Vector3.new(-along.Z, 0, along.X)
		local off = right * (if side:Dot(right) < 0 then -HeliRules.BESIDE_OFF else HeliRules.BESIDE_OFF)
		fly(heli, heli.guess + along * math.min(pace * 0.45 + HeliRules.BESIDE_AHEAD * math.min(1, pace / HeliRules.BESIDE_PACE), HeliRules.AHEAD_MOST) + off, dt, heli.guessVel)
		face(heli, heli.spot - heli.at, dt)
		return
	end
	-- It drifts round them slowly, so nobody can stay behind the same wall for ever.
	local turn = CFrame.Angles(0, 0.25, 0)
	local way = turn:VectorToWorldSpace(if side.Magnitude > 1 then side.Unit else Vector3.xAxis)
	fly(heli, ahead + way * (HeliRules.OFF + (HeliRules.OFF_CLOSE - HeliRules.OFF) * heli.heat), dt, heli.guessVel)
	face(heli, heli.spot - heli.at, dt)
end

local WHEN: { number } = {}
for index = 1, HeliRules.ROUNDS do
	WHEN[index] = HeliRules.LEAD + (index - 1) * HeliRules.GAP
end

-- Where the nine rounds go. Down the road onto a car, and from its own side up to
-- somebody who stands still.
-- `push` is how a car speeds up. With it, it reckons with the road as well (RoadAhead.luau).
-- `expects` is the way out it has seen too often: the burst bends over to there.
function HeliRules.aim(from: Vector3, at: Vector3, vel: Vector3, scatter: number, random: Random, expects: Dodge?, push: Vector3?): { Vector3 }
	local level = vel * FLAT
	local isMoving = level.Magnitude > 15
	local line = (at - from) * FLAT
	local way = if isMoving then level.Unit elseif line.Magnitude > 1 then -line.Unit else Vector3.xAxis
	local side = Vector3.new(-way.Z, 0, way.X)
	local points = {}
	local road = if isMoving and push then RoadAhead.reckon(at, vel, push:Dot(way), WHEN) else nil
	local lean = Vector3.zero
	if isMoving and expects then
		lean = if expects == "Right" then side * HeliRules.LEAN_SIDE
			elseif expects == "Left" then -side * HeliRules.LEAN_SIDE
			else way * (if expects == "Brake" then HeliRules.LEAN_BRAKE else HeliRules.LEAN_BOOST)
	end
	for index = 1, HeliRules.ROUNDS do
		local t = HeliRules.LEAD + (index - 1) * HeliRules.GAP
		local share = (index - 1) / (HeliRules.ROUNDS - 1)
		local off = HeliRules.FROM + (HeliRules.PAST - HeliRules.FROM) * share
		local there = if road then road[index] else at * FLAT + level * t
		local to = if index < HeliRules.ROUNDS and road then (road[index + 1] - there) * FLAT else Vector3.zero
		if to.Magnitude > 1 then
			way = to.Unit
			side = Vector3.new(-way.Z, 0, way.X)
		end
		points[index] = there + way * off + lean * math.min(1, share * 1.6) + side * random:NextNumber(-scatter, scatter)
	end
	return points
end

-- What they did about that burst: where they are now, against where they were going.
function HeliRules.dodge(from: Vector3, vel: Vector3, at: Vector3, seconds: number): Dodge?
	local level = vel * FLAT
	if level.Magnitude < 15 then
		return nil
	end
	local way = level.Unit
	local off = (at - from) * FLAT - level * seconds
	local along, across = off:Dot(way), off:Dot(Vector3.new(-way.Z, 0, way.X))
	if math.abs(across) > 7 and math.abs(across) * 1.6 > math.abs(along) then
		return if across > 0 then "Right" else "Left"
	elseif along < -14 then
		return "Brake"
	elseif along > 14 then
		return "Boost"
	end
	return nil
end

-- The way out it counts on, if there is one.
function HeliRules.expects(habit: Habit): Dodge?
	local best: string?, most, isOne = nil, HeliRules.LEARNS - 1, false
	for name, count in habit do
		if count > most then
			best, most, isOne = name, count, true
		elseif count == most then
			isOne = false
		end
	end
	return if isOne then best :: any else nil
end

local function learn(heli: Heli, prey: Prey?, burst: Burst)
	local dodge = if prey and prey.isCar then HeliRules.dodge(burst.from, burst.vel, prey.at, heli.since) else nil
	for name, count in heli.habit do
		-- What is long ago counts for less.
		heli.habit[name] = if name == dodge then count else math.max(0, count - 0.5)
	end
	if dodge then
		heli.habit[dodge] = math.min(4, (heli.habit[dodge] or 0) + 1)
	end
end

local function stepFire(heli: Heli, view: View, events: { Event })
	local burst = heli.burst :: Burst
	while burst.shot < HeliRules.ROUNDS and heli.since >= HeliRules.LEAD + burst.shot * HeliRules.GAP do
		burst.shot += 1
		local at = burst.points[burst.shot]
		local hits: { Prey } = {}
		for _, prey in view.preys do
			local reach = if prey.isCar then HeliRules.HIT_CAR else HeliRules.HIT_PERSON
			if not prey.isHidden and away(prey.at, at) < reach and prey.at.Y < math.max(at.Y, MapPlan.height(at.X, at.Z)) + 9 and prey.at.Y > at.Y - 6 then
				table.insert(hits, prey)
				burst.isHit = true
			end
		end
		table.insert(events, { kind = "Land", at = at, hits = hits } :: Event)
	end
	if burst.shot >= HeliRules.ROUNDS then
		if not burst.isHit then
			table.insert(events, { kind = "Missed", key = heli.key } :: Event)
		end
		learn(heli, preyOf(heli, view), burst)
		heli.burst = nil
		heli.inLight = 0
		heli.hasFired = true
		set(heli, "Rest")
	end
end

-- Falls to where it was going to fall from the first moment.
local function stepDown(heli: Heli, events: { Event })
	local share = math.clamp(heli.since / heli.fallsFor, 0, 1)
	local level = heli.fallsFrom:Lerp(heli.fallsTo, share * (1.6 - 0.6 * share))
	-- It holds itself up at first, and then it does not.
	local at = Vector3.new(level.X, heli.fallsFrom.Y + (heli.fallsTo.Y - heli.fallsFrom.Y) * share ^ 2.1, level.Z)
	heli.vel = Vector3.zero
	heli.at = at
	if share >= 1 then
		heli.at = heli.fallsTo
		set(heli, "Wreck")
		table.insert(events, { kind = "Crash", at = heli.fallsTo } :: Event)
	end
end

local function isBusy(view: View): boolean
	local place = view.place
	if not place or #view.preys == 0 then
		return false
	end
	for _, prey in view.preys do
		if away(prey.at, place) > HeliRules.NEAR_PLACE then
			return false
		end
	end
	return true
end

-- How the chase stands: what it has seen of them in this step makes it bolder, or cools it.
local function feel(heli: Heli, view: View, dt: number, events: { Event })
	local prey = preyOf(heli, view)
	heli.carry = math.max(0, heli.carry - dt)
	if not prey then
		heli.hiddenFor = 0
		heli.heat = math.max(0, heli.heat - HeliRules.COOLS * dt)
		return
	end
	heli.isCar = prey.isCar
	if prey.isDecoy then
		heli.hiddenFor = 0
		heli.heat = math.max(0, heli.heat - HeliRules.COOLS_HIDDEN * dt)
		return
	end
	local pace = (prey.vel * FLAT).Magnitude
	local isHunting = heli.mode == "Search" or heli.mode == "Lock" or heli.mode == "Pulse" or heli.mode == "Rest"
	if prey.isHidden then
		heli.hiddenFor += dt
		heli.heat = math.max(0, heli.heat - HeliRules.COOLS_HIDDEN * dt)
		if prey.isCar and isHunting and heli.hiddenFor >= HeliRules.SLIP_AFTER and heli.heat >= HeliRules.SLIP_FROM and heli.clock >= heli.slipsAt then
			-- It has nothing to go by any more, and looks where they went in.
			heli.heat = 0
			heli.inLight = 0
			heli.carry = 0
			heli.pose = "Beside"
			heli.deafUntil = heli.clock + HeliRules.DEAF
			heli.slipsAt = heli.clock + HeliRules.SLIP_AGAIN
			heli.guessVel *= 0.4
			set(heli, "Rest")
			heli.since = -HeliRules.DEAF + (if view.isAlone then HeliRules.REST_ALONE else HeliRules.REST)
			table.insert(events, { kind = "Slipped" } :: Event)
		end
		return
	end
	heli.hiddenFor = 0
	local level = prey.vel * FLAT
	heli.push = heli.push:Lerp((level - heli.paceWas) / dt, 1 - math.exp(-10 * dt))
	heli.paceWas = level
	if prey.isBoosting then
		heli.boostedAt = heli.clock
	end
	if away(prey.at, heli.spot) < HeliRules.wide(heli) then
		heli.heat = math.min(1, heli.heat + dt * (if pace < HeliRules.SLOW then HeliRules.WARMS_SLOW else HeliRules.WARMS))
	else
		heli.heat = math.max(0, heli.heat - HeliRules.COOLS * dt)
	end
	-- It cannot stop the way a car can.
	heli.fast = math.max(pace, heli.fast - 45 * dt)
	if prey.isCar and heli.mode ~= "Fire" and isHunting and heli.fast - pace > HeliRules.BRAKED and pace < HeliRules.STOPPED and heli.clock >= heli.carriesAt and (heli.vel * FLAT).Magnitude > 60 then
		heli.carry = HeliRules.CARRIED
		heli.carriesAt = heli.clock + HeliRules.CARRY_AGAIN
		heli.fast = pace
		table.insert(events, { kind = "Overshot" } :: Event)
	end
end

-- How far it has got, for everybody to see: 0 to 3.
function HeliRules.stage(heli: Heli): number
	if heli.heat <= 0.02 or HeliRules.isDown(heli) or heli.mode == "Leave" or heli.mode == "Wait" then
		return 0
	end
	return if heli.heat >= HeliRules.CLOSE then 3 elseif heli.heat >= HeliRules.HUNTED then 2 else 1
end

local function mayPulse(heli: Heli, prey: Prey): boolean
	return prey.isCar and heli.lamp > 0 and heli.hasFired and heli.clock - heli.boostedAt < HeliRules.PULSE_AFTER and heli.clock - heli.pulsedAt > HeliRules.PULSE_AGAIN
end

local function restFor(heli: Heli, view: View): number
	return (if view.isAlone then HeliRules.REST_ALONE else HeliRules.REST) * (1 + (HeliRules.REST_CLOSE - 1) * heli.heat) * (if heli.isCar then HeliRules.REST_CAR else 1)
end

-- It mends itself, slowly, when nobody has hit it for a while, but never more than the fifth
-- it is in: going home for rounds must not undo a whole fight. What broke stays broken.
HeliRules.MEND_AFTER, HeliRules.MENDS = 8, 0.01
local function mend(heli: Heli, dt: number)
	heli.calm += dt
	if heli.calm > HeliRules.MEND_AFTER and heli.hull < heli.mendTo then
		heli.hull = math.min(heli.mendTo, heli.hull + heli.hullMost * HeliRules.MENDS * dt)
	end
end

-- One step. What the server has to do about it comes back.
function HeliRules.step(heli: Heli, dt: number, view: View): { Event }
	local events: { Event } = {}
	heli.clock += dt
	heli.since += dt
	local mode = heli.mode
	if mode == "Down" then
		stepDown(heli, events)
		return events
	elseif mode == "Wreck" then
		if heli.since > HeliRules.WRECK then
			set(heli, "Gone")
		end
		return events
	elseif mode == "Gone" then
		return events
	elseif mode == "Leave" then
		fly(heli, heli.exit, dt)
		face(heli, heli.vel, dt)
		pointLight(heli, heli.at + heli.vel * 0.4, dt)
		if away(heli.at, heli.exit) < 25 or heli.since > HeliRules.GONE then
			set(heli, "Gone")
		end
		return events
	end
	mend(heli, dt)

	-- What ends it, whatever it is doing.
	local isPatient = mode == "Wait" or mode == "Come"
	heli.lostFor += if isPatient then 0 else dt
	if view.isOver or heli.lostFor > (if view.isAlone then HeliRules.GIVE_UP_ALONE else HeliRules.GIVE_UP) then
		leave(heli)
		return events
	elseif isBusy(view) and mode ~= "Wait" and heli.lostFor >= 0 and not heli.burst then
		heli.dart = nil
		heli.pose = "Beside"
		if mode == "Lock" or mode == "Pulse" then
			table.insert(events, { kind = "Lost" } :: Event)
		end
		heli.inLight = 0
		set(heli, "Wait")
		mode = "Wait"
	end

	if mode == "Wait" then
		local place = view.place or heli.guess
		if not isBusy(view) then
			heli.lostFor = 0
			set(heli, "Search")
		elseif heli.since > HeliRules.WAITS then
			heli.hasWaited = true
			leave(heli)
			return events
		end
		-- Round and round, well off, with the light on nothing much.
		local from = (heli.at - place) * FLAT
		local way = CFrame.Angles(0, 0.35, 0):VectorToWorldSpace(if from.Magnitude > 1 then from.Unit else Vector3.xAxis)
		fly(heli, place + way * HeliRules.WAIT_OFF, dt)
		face(heli, heli.vel, dt)
		pointLight(heli, heli.at + heli.vel * 0.5, dt)
		return events
	end

	if mode == "Come" then
		listen(heli, view, dt)
		sweep(heli, dt)
		stay(heli, dt)
		if away(heli.at, heli.guess) < HeliRules.REACH or heli.since > 9 then
			set(heli, "Search")
		end
		return events
	end

	feel(heli, view, dt, events)
	mode = heli.mode

	if mode == "Search" then
		listen(heli, view, dt)
		if heli.carry > 0 then
			pointLight(heli, heli.at + heli.vel * FLAT * 0.5, dt)
		else
			sweep(heli, dt)
		end
		stay(heli, dt)
		local prey, isByEye = seen(heli, view)
		heli.inLight = if prey then heli.inLight + dt else math.max(0, heli.inLight - dt * 2)
		if prey then
			heli.lostFor = math.min(heli.lostFor, 0)
			heli.key = prey.key
			if heli.inLight >= (if isByEye then HeliRules.EYES_TAKE elseif heli.lamp <= 0 then HeliRules.SEE_BLIND elseif prey.isCar then HeliRules.SEE_CAR else HeliRules.SEE) then
				heli.outOf = 0
				if prey.isCar then
					heli.heat = math.min(1, heli.heat + HeliRules.WARMS_LOCK)
				end
				set(heli, "Lock")
				table.insert(events, { kind = "Lock", key = prey.key } :: Event)
			end
		end
	elseif mode == "Pulse" and heli.dart then
		-- The dart is on its way. The light stays where it comes down.
		pointLight(heli, heli.dart, dt)
		stay(heli, dt)
		if heli.since >= HeliRules.DART_FLIES then
			local at = heli.dart
			local hits: { Prey } = {}
			for _, prey in view.preys do
				if prey.isCar and not prey.isHidden and away(prey.at, at) < HeliRules.JAM_REACH then
					table.insert(hits, prey)
				end
			end
			heli.dart = nil
			heli.pulsedAt = heli.clock
			heli.hasFired = false
			heli.inLight = 0
			set(heli, "Rest")
			heli.since = restFor(heli, view) * 0.45 -- it wants to make use of it
			table.insert(events, { kind = "Jam", at = at, hits = hits } :: Event)
		end
	elseif mode == "Lock" or mode == "Pulse" then
		local prey = preyOf(heli, view)
		if heli.carry > 0 then
			pointLight(heli, heli.at + heli.vel * FLAT * 0.5, dt)
		elseif prey and not prey.isHidden then
			pointLight(heli, prey.at + prey.vel * 0.1, dt)
			heli.guess = prey.at * FLAT
			heli.heardAt, heli.silentFor = heli.guess, 0
			heli.guessVel = prey.vel * FLAT
		end
		stay(heli, dt)
		local isSeen = prey ~= nil and not prey.isHidden and away(prey.at, heli.spot) < HeliRules.wide(heli)
		heli.outOf = if isSeen then 0 else heli.outOf + dt
		if heli.outOf > HeliRules.SLIPS then
			heli.inLight = 0
			set(heli, "Search")
			table.insert(events, { kind = "Lost" } :: Event)
		elseif prey and isSeen then
			heli.lostFor = math.min(heli.lostFor, 0)
			if mode == "Pulse" then
				if heli.since >= (if view.isAlone then HeliRules.PULSE_TELL_ALONE else HeliRules.PULSE_TELL) then
					local road = RoadAhead.reckon(prey.at, prey.vel, if prey.vel.Magnitude > 1 then heli.push:Dot(prey.vel.Unit) else 0, { HeliRules.DART_FLIES })
					local at = if road then road[1] else (prey.at + prey.vel * HeliRules.DART_FLIES) * FLAT
					heli.dart = at
					heli.since = 0
					table.insert(events, { kind = "Dart", at = at } :: Event)
				end
			elseif heli.since >= HeliRules.PULSE_FROM and mayPulse(heli, prey) then
				set(heli, "Pulse")
			elseif heli.since >= (if view.isAlone then HeliRules.TELL_ALONE else HeliRules.TELL) then
				local expects = if prey.isCar then HeliRules.expects(heli.habit) else nil
				if expects and not heli.hasLearned then
					heli.hasLearned = true
					table.insert(events, { kind = "Learned", dodge = expects } :: Event)
				end
				local points = HeliRules.aim(heli.at, prey.at, prey.vel, if heli.lamp > 0 then 0.8 else 4, heli.random, expects, if prey.isCar then heli.push else nil)
				-- Somebody up on the roof: that is where they land, and not in the yard below.
				if not prey.isCar and prey.at.Y > MapPlan.height(prey.at.X, prey.at.Z) + 9 then
					for index, point in points do
						points[index] = Vector3.new(point.X, prey.at.Y - 3, point.Z)
					end
				end
				heli.burst = { from = prey.at, vel = prey.vel, points = points, shot = 0, isHit = false }
				set(heli, "Fire")
				table.insert(events, { kind = "Burst", points = points } :: Event)
			end
		end
	elseif mode == "Fire" then
		local burst = heli.burst :: Burst
		-- The light goes with the rounds, not with them.
		pointLight(heli, burst.points[math.min(HeliRules.ROUNDS, burst.shot + 1)], dt)
		heli.guess = burst.from * FLAT + burst.vel * FLAT * heli.since
		heli.guessVel = burst.vel * FLAT
		stay(heli, dt)
		stepFire(heli, view, events)
	elseif mode == "Rest" then
		listen(heli, view, dt)
		sweep(heli, dt)
		stay(heli, dt)
		if heli.since >= restFor(heli, view) then
			set(heli, "Search")
		end
	end
	return events
end

-- Leaves them alone for so long: the car has stopped, and somebody has to mend it.
function HeliRules.breathe(heli: Heli, seconds: number)
	if heli.mode == "Search" or heli.mode == "Lock" or heli.mode == "Pulse" or heli.mode == "Fire" or heli.mode == "Rest" then
		heli.burst = nil
		heli.dart = nil
		heli.inLight = 0
		set(heli, "Rest")
		heli.since = -seconds
	end
end

-- It sees and hears nothing for so long, and has to begin again with them after that. True
-- if it did see before.
function HeliRules.blind(heli: Heli, seconds: number): boolean
	local wasFree = heli.clock >= heli.deafUntil
	heli.burst = nil
	heli.dart = nil
	heli.heat = 0
	heli.inLight = 0
	heli.pose = "Beside"
	heli.guessVel = Vector3.zero
	heli.deafUntil = math.max(heli.deafUntil, heli.clock + seconds)
	heli.slipsAt = heli.clock + HeliRules.SLIP_AGAIN
	local since = -math.max(0, seconds - HeliRules.REST * HeliRules.REST_CAR)
	if heli.mode ~= "Rest" or heli.since > since then
		set(heli, "Rest")
		heli.since = since
	end
	return wasFree
end

-- The crew's drone has stung it once too often: it turns away from whoever it was behind, and
-- looks for that. False if there is nobody to turn away from.
function HeliRules.turnOn(heli: Heli, at: Vector3, seconds: number): boolean
	if HeliRules.isDown(heli) or heli.mode == "Leave" or heli.mode == "Come" or heli.mode == "Wait" then
		return false
	end
	HeliRules.blind(heli, seconds)
	heli.guess = at * FLAT
	heli.heardAt = heli.guess
	return true
end

-- Something went off right beside it (RoadTraps.luau).
HeliRules.STUN, HeliRules.STUN_HARM = 8, 14
function HeliRules.stun(heli: Heli): boolean
	if HeliRules.isDown(heli) or heli.mode == "Leave" then
		return false
	end
	heli.hull = math.max(1, heli.hull - HeliRules.STUN_HARM)
	HeliRules.blind(heli, HeliRules.STUN + HeliRules.REST)
	return true
end

-- SHOT AT -------------------------------------------------------------------------------------

-- That hurt: away from there.
local function duck(heli: Heli)
	local mode = heli.mode
	if heli.took < heli.hullMost * HeliRules.DUCKS or heli.clock < heli.duckTill + HeliRules.DUCK_AGAIN then
		return
	elseif mode ~= "Search" and mode ~= "Lock" and mode ~= "Pulse" and mode ~= "Fire" and mode ~= "Rest" then
		return
	end
	heli.took = 0
	heli.burst = nil
	heli.dart = nil
	heli.inLight = 0
	local from = (heli.at - heli.guess) * FLAT
	local out = if from.Magnitude > 1 then from.Unit else Vector3.xAxis
	-- Off to one side, or over their heads and out on the other.
	local turn = heli.random:NextNumber(0.5, 1.3) * (if heli.random:NextNumber() < 0.5 then -1 else 1) + (if heli.random:NextNumber() < 0.4 then math.pi else 0)
	heli.duckTo = CFrame.Angles(0, turn, 0):VectorToWorldSpace(out) * HeliRules.DUCK_OFF
	heli.duckTill = heli.clock + HeliRules.DUCK_SECONDS
	heli.poseUntil = 0
	set(heli, "Rest")
	heli.since = HeliRules.REST * HeliRules.REST_CAR - HeliRules.DUCK_SECONDS -- and then it wants them
end

-- `preys` is who must not be under it when it comes down. Gives back what broke.
function HeliRules.hit(heli: Heli, spot: Spot, much: number, from: Vector3?, preys: { Prey }): Spot?
	if HeliRules.isDown(heli) then
		return nil
	end
	local broke: Spot? = nil
	local worth = much
	if spot == "Lamp" and heli.lamp > 0 then
		heli.lamp -= much
		if heli.lamp <= 0 then
			broke = "Lamp"
			-- It has lost whoever it had.
			if heli.mode == "Lock" or heli.mode == "Pulse" or heli.mode == "Fire" then
				heli.burst = nil
				heli.dart = nil
				heli.inLight = 0
				set(heli, "Rest")
			end
		end
	elseif spot == "Engine" then
		worth *= if heli.engine > 0 then 2 else 1
		if heli.engine > 0 then
			heli.engine -= much
			broke = if heli.engine <= 0 then "Engine" else nil
		end
	elseif spot == "Tail" then
		heli.tail -= much
		broke = if heli.tail <= 0 then "Tail" else nil
	end
	heli.hull -= worth
	local fifth = heli.hullMost * HeliRules.DUCKS
	heli.calm = 0
	heli.mendTo = math.min(heli.mendTo, (math.floor(math.max(0, heli.hull) / fifth) + 1) * fifth)
	if heli.hull <= 0 or heli.tail <= 0 then
		heli.hull = math.max(0, heli.hull)
		heli.burst = nil
		heli.dart = nil
		heli.heat = 0
		heli.fallsFrom = heli.at
		heli.fallsTo = HeliRules.crashSpot(heli.at, heli.vel, preys)
		heli.fallsFor = math.clamp(away(heli.fallsFrom, heli.fallsTo) / 42, 2.6, 6)
		set(heli, "Down")
		return if broke == "Tail" then "Tail" else "Hull"
	end
	heli.took += worth
	duck(heli)
	-- It heard where that came from.
	if from and (heli.mode == "Search" or heli.mode == "Wait" or heli.mode == "Come") then
		heli.guess = from * FLAT
		heli.guessVel = Vector3.zero
		if heli.mode ~= "Search" then
			set(heli, "Search")
		end
		heli.lostFor = -HeliRules.STIRRED -- so it is not called back at once
	end
	return broke
end

-- How much of it is left, 0 to 1.
function HeliRules.health(heli: Heli): number
	return math.clamp(heli.hull / heli.hullMost, 0, 1)
end

return HeliRules
