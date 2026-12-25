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
--   LEAVE    it has not seen anybody for too long, or it is over
--   DOWN     shot: it comes down beside the road, never on it
--
-- It never fires without a LOCK, and at people alone it takes longer over that.
--
-- And how it is shot down:
--   HULL     anywhere. The long way
--   LAMP     the light under its chin. Without it only what is loud is found, and only close
--   ENGINE   behind the rotor. It counts double, and then it smokes and is slow
--   TAIL     the small rotor. The hardest to hit, and the quickest way to bring it down

local HidePlaces = require("./HidePlaces")
local MapPlan = require("./MapPlan")

export type Mode = "Come" | "Search" | "Lock" | "Fire" | "Rest" | "Wait" | "Leave" | "Down" | "Wreck" | "Gone"
export type Spot = "Hull" | "Lamp" | "Engine" | "Tail"
export type Prey = {
	key: any,
	at: Vector3,
	vel: Vector3,
	isCar: boolean,
	isHidden: boolean, -- something is between them, above all a roof
	isLoud: boolean,
}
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
	key: any, -- whom it is after
	inLight: number,
	outOf: number, -- how long whom it has locked has been out of sight
	lostFor: number, -- since anybody was in the light
	burst: Burst?,
	hull: number,
	hullMost: number,
	lamp: number,
	engine: number,
	tail: number,
	exit: Vector3,
	fallsFrom: Vector3,
	fallsTo: Vector3,
	fallsFor: number,
	hasWaited: boolean, -- it left because they were busy: it may come again
}

local HeliRules = {}

-- NUMBERS -------------------------------------------------------------------------------

-- WHEN IT COMES. `strike` is which trip of the day this is.
HeliRules.DAY_ONE = { [1] = 0.25, [2] = 0.4, [3] = 0.5 } :: { [number]: number } -- for a crew EON takes seriously
HeliRules.LATER = { [-2] = 0.2, [-1] = 0.35, [0] = 0.55, [1] = 0.67, [2] = 0.78, [3] = 0.85 } :: { [number]: number }
HeliRules.AGAIN = 0.5 -- times that, right after a drive that had it
HeliRules.HOMEWARD = 0.4 -- this many of them only come for the core on the way home
HeliRules.AFTER = { 0.8, 2.5 } -- seconds on the road until it is sent

-- THE HUNT
HeliRules.WIDE = 13 -- studs from the middle of its light to the edge
HeliRules.BLIND_WIDE = 7 -- and what it sees round the point it looks at without one
HeliRules.LIGHT_SPEED = 150 -- the car does 120, and 185 when it boosts
HeliRules.REACH = 120 -- how far off it can point the light, along the ground
HeliRules.HEARS = 240
HeliRules.SEE, HeliRules.SEE_BLIND = 0.35, 0.9 -- seconds in the light until it is on you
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
HeliRules.HARM_CAR, HeliRules.HARM_PERSON = 8, 12
HeliRules.ALONE = 0.7 -- times that for people alone. Sortie.luau does it for the car
HeliRules.CLOSE_SPEED = 55 -- a burst that misses a car this fast was a near miss

-- WHAT IT TAKES. A bullet is 1.
HeliRules.HULL, HeliRules.HULL_EACH, HeliRules.HULL_MOST = 48, 12, 110
HeliRules.LAMP, HeliRules.ENGINE, HeliRules.TAIL, HeliRules.TAIL_EACH = 6, 12, 20, 3
HeliRules.BLAST = 1.25 -- times what the shotgun does: it only scratches that far up
HeliRules.HURT = 0.5 -- with this much left it smokes

-- FLYING
HeliRules.OFF = 32 -- studs from them, along the ground
HeliRules.LOW = 34 -- over flat ground
HeliRules.SPEED, HeliRules.SPEED_LAME = 165, 100
HeliRules.PULL = 110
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

-- `nerve` is Nerve.step. Never on the very first trip.
function HeliRules.chance(number: number, strike: number, nerve: number, hadLast: boolean): number
	local step = math.clamp(nerve, -2, 3)
	local odds = if number <= 1 then (if strike <= 1 then 0 else HeliRules.DAY_ONE[step] or 0) else HeliRules.LATER[step]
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
function HeliRules.floor(x: number, z: number): number
	local low = math.max(HeliRules.LOW, MapPlan.height(x, z) + 26)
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
function HeliRules.start(random: Random, car: Vector3): Vector3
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

function HeliRules.new(random: Random, car: Vector3, people: number): Heli
	local at = HeliRules.start(random, car)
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
		guessVel = Vector3.zero,
		key = nil,
		inLight = 0,
		outOf = 0,
		lostFor = 0,
		burst = nil,
		hull = hull,
		hullMost = hull,
		lamp = HeliRules.LAMP,
		engine = HeliRules.ENGINE,
		tail = HeliRules.TAIL + HeliRules.TAIL_EACH * math.max(0, people - 1),
		exit = Vector3.zero,
		fallsFrom = Vector3.zero,
		fallsTo = Vector3.zero,
		fallsFor = 0,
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

-- Whoever is in the light, the one nearest to its middle first.
local function seen(heli: Heli, view: View): Prey?
	local best: Prey?, least = nil, HeliRules.wide(heli)
	for _, prey in view.preys do
		local far = away(prey.at, heli.spot)
		if far < least and not prey.isHidden and (heli.lamp > 0 or prey.isLoud) then
			best, least = prey, far
		end
	end
	return best
end

-- What it hears moves its guess, never all the way: it is always a little behind a
-- driver who turns.
local function listen(heli: Heli, view: View, dt: number)
	local best: Prey?, least = nil, HeliRules.HEARS
	for _, prey in view.preys do
		local far = away(prey.at, heli.at) - (if prey.key == heli.key then 40 else 0)
		if prey.isLoud and not prey.isHidden and far < least then
			best, least = prey, far
		end
	end
	if best then
		if heli.key ~= best.key then
			heli.key = best.key
		end
		heli.guess += heli.guessVel * dt
		heli.guess = heli.guess:Lerp(best.at * FLAT, 1 - math.exp(-2.6 * dt))
		heli.guessVel = heli.guessVel:Lerp(best.vel * FLAT, 1 - math.exp(-2.2 * dt))
	else
		-- It goes on the way they went, and then it looks round there.
		heli.guess += heli.guessVel * dt
		heli.guessVel *= math.exp(-1.6 * dt)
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
		local ahead = math.min(45, pace * 0.4) * (0.35 + 0.65 * math.sin(t * 2))
		pointLight(heli, heli.guess + way * ahead + side * 11 * math.sin(t * 2.9), dt)
		return
	end
	-- Round and round where it last had them, and wider all the time.
	local far = math.clamp(10 + heli.lostFor * 2.6, 10, 46)
	local angle = t * 0.95
	local out = far * math.abs(math.cos(t * 0.62))
	pointLight(heli, heli.guess + Vector3.new(math.cos(angle) * out, 0, math.sin(angle) * out), dt)
end

local BERTH = 75 -- it begins to turn away this far out
local function fly(heli: Heli, goal: Vector3, dt: number)
	local most = if heli.engine > 0 then HeliRules.SPEED else HeliRules.SPEED_LAME
	local way = (around(goal) - heli.at) * FLAT
	-- As fast as it can still stop from.
	local pace = math.min(most, math.sqrt(2 * HeliRules.PULL * 0.6 * way.Magnitude))
	local wanted = if way.Magnitude > 0.5 then way.Unit * pace else Vector3.zero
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
	local pull = HeliRules.PULL * dt
	level += if change.Magnitude <= pull then change else change.Unit * pull

	-- Up in time for what is coming.
	local low = 0
	for ahead = 0, 1.6, 0.4 do
		local spot = heli.at + level * ahead
		low = math.max(low, HeliRules.floor(spot.X, spot.Z))
	end
	local rise = math.clamp((low - heli.at.Y) * 2.5, -HeliRules.CLIMB * 0.6, HeliRules.CLIMB)
	heli.vel = Vector3.new(level.X, rise, level.Z)
	local at = heli.at + heli.vel * dt
	-- And whatever happens, not into it.
	local least = HeliRules.floor(at.X, at.Z) - 9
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

-- Beside whoever it is after, with a view of the road ahead of them.
local function stay(heli: Heli, dt: number)
	local ahead = heli.guess + heli.guessVel * 0.45
	local side = (heli.at - ahead) * FLAT
	-- It drifts round them slowly, so nobody can stay behind the same wall for ever.
	local turn = CFrame.Angles(0, 0.25, 0)
	local way = turn:VectorToWorldSpace(if side.Magnitude > 1 then side.Unit else Vector3.xAxis)
	fly(heli, ahead + way * HeliRules.OFF, dt)
	face(heli, heli.spot - heli.at, dt)
end

-- Where the nine rounds go. Down the road onto a car, and from its own side up to
-- somebody who stands still.
function HeliRules.aim(from: Vector3, at: Vector3, vel: Vector3, scatter: number, random: Random): { Vector3 }
	local level = vel * FLAT
	local isMoving = level.Magnitude > 15
	local line = (at - from) * FLAT
	local way = if isMoving then level.Unit elseif line.Magnitude > 1 then -line.Unit else Vector3.xAxis
	local side = Vector3.new(-way.Z, 0, way.X)
	local points = {}
	for index = 1, HeliRules.ROUNDS do
		local t = HeliRules.LEAD + (index - 1) * HeliRules.GAP
		local share = (index - 1) / (HeliRules.ROUNDS - 1)
		local off = HeliRules.FROM + (HeliRules.PAST - HeliRules.FROM) * share
		points[index] = at * FLAT + level * t + way * off + side * random:NextNumber(-scatter, scatter)
	end
	return points
end

local function stepFire(heli: Heli, view: View, events: { Event })
	local burst = heli.burst :: Burst
	while burst.shot < HeliRules.ROUNDS and heli.since >= HeliRules.LEAD + burst.shot * HeliRules.GAP do
		burst.shot += 1
		local at = burst.points[burst.shot]
		local hits: { Prey } = {}
		for _, prey in view.preys do
			local reach = if prey.isCar then HeliRules.HIT_CAR else HeliRules.HIT_PERSON
			if not prey.isHidden and away(prey.at, at) < reach and prey.at.Y < MapPlan.height(at.X, at.Z) + 9 then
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
		heli.burst = nil
		heli.inLight = 0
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

	-- What ends it, whatever it is doing.
	local isPatient = mode == "Wait" or mode == "Come"
	heli.lostFor += if isPatient then 0 else dt
	if view.isOver or heli.lostFor > (if view.isAlone then HeliRules.GIVE_UP_ALONE else HeliRules.GIVE_UP) then
		leave(heli)
		return events
	elseif isBusy(view) and mode ~= "Wait" and heli.lostFor >= 0 and not heli.burst then
		if mode == "Lock" then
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

	if mode == "Search" then
		listen(heli, view, dt)
		sweep(heli, dt)
		stay(heli, dt)
		local prey = seen(heli, view)
		heli.inLight = if prey then heli.inLight + dt else math.max(0, heli.inLight - dt * 2)
		if prey then
			heli.lostFor = math.min(heli.lostFor, 0)
			heli.key = prey.key
			if heli.inLight >= (if heli.lamp > 0 then HeliRules.SEE else HeliRules.SEE_BLIND) then
				heli.outOf = 0
				set(heli, "Lock")
				table.insert(events, { kind = "Lock", key = prey.key } :: Event)
			end
		end
	elseif mode == "Lock" then
		local prey = preyOf(heli, view)
		if prey and not prey.isHidden then
			pointLight(heli, prey.at + prey.vel * 0.1, dt)
			heli.guess = prey.at * FLAT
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
			if heli.since >= (if view.isAlone then HeliRules.TELL_ALONE else HeliRules.TELL) then
				local points = HeliRules.aim(heli.at, prey.at, prey.vel, if heli.lamp > 0 then 0.8 else 4, heli.random)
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
		if heli.since >= (if view.isAlone then HeliRules.REST_ALONE else HeliRules.REST) then
			set(heli, "Search")
		end
	end
	return events
end

-- Leaves them alone for so long: the car has stopped, and somebody has to mend it.
function HeliRules.breathe(heli: Heli, seconds: number)
	if heli.mode == "Search" or heli.mode == "Lock" or heli.mode == "Fire" or heli.mode == "Rest" then
		heli.burst = nil
		heli.inLight = 0
		set(heli, "Rest")
		heli.since = -seconds
	end
end

-- SHOT AT -------------------------------------------------------------------------------------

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
			if heli.mode == "Lock" or heli.mode == "Fire" then
				heli.burst = nil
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
	if heli.hull <= 0 or heli.tail <= 0 then
		heli.hull = math.max(0, heli.hull)
		heli.burst = nil
		heli.fallsFrom = heli.at
		heli.fallsTo = HeliRules.crashSpot(heli.at, heli.vel, preys)
		heli.fallsFor = math.clamp(away(heli.fallsFrom, heli.fallsTo) / 42, 2.6, 6)
		set(heli, "Down")
		return if broke == "Tail" then "Tail" else "Hull"
	end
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
