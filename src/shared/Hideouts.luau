--!strict
-- What kind of mission each hideout is on a hunting day (docs/HUNT_DAY.md), as rules
-- only. Samuel, Dec 24: "Is this just too easy and repeatable to win the day that way?"
-- So no two of the three are taken the same way:
--
--   STATION  Sneak    three lamps sweep the ground, and the guards sleep. Keep to the
--                     dark and every plug comes out without a shot. Seen for a second
--                     and a half, or too much noise, and everything wakes up. A jump is
--                     loud, the road round is quiet
--   PLANT    Hold     a blast screen stands before the plugs. Throw the breaker and stay
--                     in the yard while EON sends wave after wave. The screen drops once
--                     for every plug that has been held out for. Some drones go for the
--                     breaker and not for you
--   DEPOT    Convoy   the machine is on a hauler that runs as soon as it hears a car.
--                     Ram its wheels, or shoot them from the other seat, and it rolls to a
--                     stop and opens up. Two trucks are with it: the last one drops charges,
--                     the first one keeps sending drones. Too slow, and it is gone
--
-- All three end the same way: pull what may be pulled, take the core, drive it home.
-- Nest.luau is the machine and its guards, Sortie.luau the way there and back, and
-- Sneak.luau, HoldOut.luau and Convoy.luau in server do what is in here.
-- tools/simulate_hideouts.luau plays all three. No `game` in here.

local MapPlan = require("./MapPlan")

export type Kind = "Sneak" | "Hold" | "Convoy" | "Catch"
export type Spot = MapPlan.Spot

local Hideouts = {}

Hideouts.KINDS = { GUIDANCE = "Sneak", KEYS = "Hold", FUEL = "Convoy" } :: { [string]: Kind }

-- What the crew hears as somebody drives out.
Hideouts.BRIEF = {
	Sneak = "The station listens. Go slowly, and keep out of the light.",
	Hold = "It has shut itself in. Throw the breaker, then hold the yard.",
	Convoy = "It is on wheels. Run it down before it is gone.",
	Catch = "It will run when it sees you. Watch the mast.",
} :: { [Kind]: string }

local FLAT = Vector3.new(1, 0, 1)
local TOP = MapPlan.TOP

-- SNEAK -----------------------------------------------------------------------------

Hideouts.SNEAK = {
	WIDE = 7.5, -- the light on the ground, from its middle
	SPEED = 10, -- studs a second that it goes round
	LEVEL = 0.18, -- more of that with each level
	FASTER = 0.12, -- more of that for every plug that is out
	CHASE = 15, -- after somebody it sees. Walking is 13, running 24
	LOSE = 1.6, -- seconds with nobody in it, and it goes back to its round
	SEE = 1.5, -- in the light this long in all, and it is sure
	FORGET = 12, -- from sure to nothing
	SHOT = 0.4, -- how much one shot is heard
	HEARD = 130, -- from the machine
	LOUD = 50, -- a car faster than this
	CAR = 1 / 150, -- a second, for each stud a second above that
	PLUG = 0.25, -- and a plug
	-- It never quite forgets these.
	PLUG_STAYS = 0.08,
	LAMP_STAYS = 0.25,
	CALL = 0.3, -- the machine shouts for its guards in the fight for a plug
	CALL_STAYS = 0.12,
	WARNED_STAYS = 0.3, -- a block on the road has told it
	DEAF = 0.3, -- of a car, where it has shut the quiet road and listens there
	GUARDS = 1, -- more of them once it knows, and one more from three people on
	HEAD_START = 9, -- seconds more on the way home if it never knew
}
local SNEAK = Hideouts.SNEAK

export type Lamp = {
	from: Vector3,
	round: { Vector3 },
	long: number,
	along: number,
	spot: Vector3, -- the middle of the light, on the ground
	isWatching: boolean,
	emptyFor: number,
	isOut: boolean,
}
-- `level` is 0 on the first day of a game and up to 3 (HuntDay.place).
export type Watch = { level: number, lamps: { Lamp }, alert: number, stays: number, isAlarm: boolean, pulled: number }

local function roundLength(round: { Vector3 }): number
	local total = 0
	for index, p in round do
		total += (round[index % #round + 1] - p).Magnitude
	end
	return total
end

local function onRound(round: { Vector3 }, along: number): Vector3
	for index, p in round do
		local way = round[index % #round + 1] - p
		if along <= way.Magnitude then
			return p + way.Unit * along
		end
		along -= way.Magnitude
	end
	return round[1]
end

function Hideouts.newWatch(level: number?): Watch
	local lamps: { Lamp } = {}
	for index, info in MapPlan.LAMPS do
		local round = {}
		for _, p in info.round do
			table.insert(round, Vector3.new(p.x, TOP, p.z))
		end
		table.insert(lamps, {
			from = Vector3.new(info.x, info.y, info.z),
			round = round,
			long = roundLength(round),
			along = 0,
			spot = round[1],
			isWatching = false,
			emptyFor = 0,
			isOut = false,
		})
		lamps[index].along = lamps[index].long * (index - 1) / 3
		lamps[index].spot = onRound(round, lamps[index].along)
	end
	return { level = level or 0, lamps = lamps, alert = 0, stays = 0, isAlarm = false, pulled = 0 }
end

-- Something was heard. True if that was enough.
function Hideouts.noise(watch: Watch, much: number, stays: number?): boolean
	if watch.isAlarm then
		return false
	end
	watch.stays = math.min(0.95, watch.stays + (stays or 0))
	watch.alert = math.max(watch.stays, watch.alert) + much
	if watch.alert >= 1 then
		watch.alert = 1
		watch.isAlarm = true
		return true
	end
	return false
end

-- How much a car is heard, a second. `shut` is the way EON has blocked (Habits.luau): with
-- the bridge gone there is only the jump, so that one may be made without waking it.
function Hideouts.carNoise(speed: number, shut: string?): number
	return math.max(0, speed - SNEAK.LOUD) * SNEAK.CAR * (if shut == "ROUND" then SNEAK.DEAF else 1)
end

function Hideouts.isLit(lamp: Lamp, at: Vector3): boolean
	return not lamp.isOut and ((at - lamp.spot) * FLAT).Magnitude <= SNEAK.WIDE
end

-- `people` is who is out there, `clear` whether nothing stands in between. "Seen" when
-- a lamp stops on somebody, "Alarm" when it is sure.
function Hideouts.stepWatch(watch: Watch, dt: number, people: { Vector3 }, clear: (from: Vector3, to: Vector3) -> boolean): ("Seen" | "Alarm")?
	local event: ("Seen" | "Alarm")? = nil
	local isSeen = false
	for _, lamp in watch.lamps do
		if lamp.isOut then
			continue
		end
		local best: Vector3?, least = nil, SNEAK.WIDE
		for _, at in people do
			local away = ((at - lamp.spot) * FLAT).Magnitude
			if away <= least and clear(lamp.from, at) then
				best, least = at, away
			end
		end
		if best then
			isSeen = true
			lamp.emptyFor = 0
			if not lamp.isWatching then
				lamp.isWatching = true
				event = event or "Seen"
			end
			local way = (best - lamp.spot) * FLAT
			lamp.spot += if way.Magnitude > 0.1 then way.Unit * math.min(way.Magnitude, SNEAK.CHASE * dt) else Vector3.zero
		elseif lamp.isWatching then
			lamp.emptyFor += dt
			if lamp.emptyFor >= SNEAK.LOSE then
				lamp.isWatching = false
			end
		else
			lamp.along = (lamp.along + SNEAK.SPEED * (1 + SNEAK.FASTER * watch.pulled + SNEAK.LEVEL * watch.level) * dt) % lamp.long
			-- Back to its round no faster than it goes after somebody.
			local way = onRound(lamp.round, lamp.along) - lamp.spot
			lamp.spot += if way.Magnitude > 0.01 then way.Unit * math.min(way.Magnitude, SNEAK.CHASE * dt) else Vector3.zero
		end
	end
	if watch.isAlarm then
		return nil
	elseif isSeen then
		if Hideouts.noise(watch, dt / SNEAK.SEE) then
			return "Alarm"
		end
	else
		watch.alert = math.max(watch.stays, watch.alert - dt / SNEAK.FORGET)
	end
	return event
end

-- HOLD ----------------------------------------------------------------------------------

Hideouts.HOLD = {
	BOX = Vector3.new(15.5, 0, -11.5), -- the breaker, in the machine's own space
	MIDDLE = Vector3.new(0, 0, -16), -- of the yard that has to be held
	RING = 37, -- and how far it goes. The walkway is in it
	STEP = 18, -- seconds for each plug. Shorter would only be easier: the waves press here
	SLIP = 0.4, -- of a second lost each second that nobody is there
	FIRST = 1.5, -- the first wave
	-- After the last one of a wave is down, or this long after the one before. With company they
	-- come closer together: alone, that puts somebody new down every time.
	GAP = 2.5,
	LONG = 11,
	GAP_TOGETHER = 1.5,
	LONG_TOGETHER = 9.5,
	BREATH = 12, -- once the screen drops, to clear them out and begin on a plug
	JAM_FROM = 2, -- from this wave on one of them goes for the breaker, every other time
	JAM_HITS = 2,
	SCREEN = Vector3.new(13, 9, 0.7), -- across all three plugs
	SCREEN_AT = -4.1,
}
local HOLD = Hideouts.HOLD

export type Hold = {
	isOn: boolean,
	done: number, -- seconds held
	allowed: number, -- how many plugs there are to hold for
	open: number, -- how many the screen has dropped for
	waves: number,
	nextAt: number, -- clocks of its own
	since: number, -- the last wave
	clock: number,
}
export type HoldEvent = { kind: "Wave", size: number, jams: boolean } | { kind: "Open" }

function Hideouts.newHold(allowed: number): Hold
	return { isOn = false, done = 0, allowed = allowed, open = 0, waves = 0, nextAt = math.huge, since = 0, clock = 0 }
end

function Hideouts.throwBreaker(hold: Hold)
	if not hold.isOn then
		hold.isOn = true
		hold.nextAt = hold.clock + HOLD.FIRST
	end
end

-- How many come at once. `guards` is what the day would post at any other place.
function Hideouts.waveSize(index: number, guards: number, crew: number): number
	return math.clamp(1 + (guards - 1) // 2 + (index - 1) // 3 - (if index <= 2 and crew == 1 then 1 else 0), 1, if crew >= 3 then 5 else 3)
end

function Hideouts.isHeld(hold: Hold): boolean
	return hold.open >= hold.allowed
end

-- `inside` people in the ring, `up` guards in the air or on their way, `jams` drones on
-- the breaker, `pulled` plugs that are out. `isBusy`: the machine is fighting for a plug
-- (PlugWays.luau), so everything else waits.
function Hideouts.stepHold(hold: Hold, dt: number, now: { inside: number, up: number, jams: number, pulled: number, guards: number, crew: number, isBusy: boolean? }): { HoldEvent }
	local events: { HoldEvent } = {}
	if not now.isBusy then
		hold.clock += dt
	end
	if not hold.isOn or now.isBusy or Hideouts.isHeld(hold) then
		return events
	end
	if now.jams == 0 then
		local least = hold.open * HOLD.STEP
		hold.done = math.max(least, hold.done + (if now.inside > 0 then dt else -HOLD.SLIP * dt))
	end
	if hold.done >= (hold.open + 1) * HOLD.STEP then
		hold.open += 1
		hold.nextAt = math.max(hold.nextAt, hold.clock + HOLD.BREATH)
		table.insert(events, { kind = "Open" })
		if Hideouts.isHeld(hold) then
			return events
		end
	end
	-- The next one, once they are all down, or because it has waited long enough.
	if hold.nextAt == math.huge and (now.up == 0 or hold.clock - hold.since >= (if now.crew > 1 then HOLD.LONG_TOGETHER else HOLD.LONG)) then
		hold.nextAt = hold.clock + (if now.crew > 1 then HOLD.GAP_TOGETHER else HOLD.GAP)
	end
	if hold.clock >= hold.nextAt then
		hold.waves += 1
		hold.since = hold.clock
		hold.nextAt = math.huge
		local jams = hold.waves >= HOLD.JAM_FROM and hold.waves % 2 == 0
		table.insert(events, { kind = "Wave", size = Hideouts.waveSize(hold.waves, now.guards, now.crew), jams = jams })
	end
	return events
end

-- Of the plug they hold for now, 0 to 1.
function Hideouts.share(hold: Hold): number
	return if Hideouts.isHeld(hold) then 1 else math.clamp(hold.done / HOLD.STEP - hold.open, 0, 1)
end

-- CONVOY -----------------------------------------------------------------------------------

Hideouts.CONVOY = {
	SPEED = { [0] = 50, 44, 37, 30 }, -- by wheels that are gone. The car does 120
	COAST = 30, -- once it is broken, to the next stand
	STOPPING = 16, -- studs a second, each second
	STARTS = 1.6, -- from hearing them to rolling
	PULLS = 14, -- how fast it gets to its speed
	-- Seconds it can be chased. Half of those who are used to it have it after 34 to 43 (54 at
	-- the last level), somebody new after 45 to 75 (tools/simulate_hideouts.luau).
	STAYS = 72,
	ALONE = 12, -- more, for a driver without a gun
	LEVEL = 4, -- fewer with each level: it can lose more wheels as well
	WARNS = 22, -- before that
	WHEELS = 3, -- it can lose, one more after the first day, and one more at level 3
	WHEELS_ALONE = 2, -- a driver has no gun
	HITS = 5, -- bullets for a wheel
	-- The trailer in the machine's own space, whose x is the way it drives.
	BACK = -12.5,
	FRONT = 8.5,
	CAB = 24, -- the front of the cab
	SIDE = 4.5,
	LEAD = 46, -- the trucks, in front and behind
	TAIL = -32,
	TRUCK_HITS = 5,
	RAM = 11, -- studs a second towards its side
	RAM_BEHIND = 22,
	RAM_GAP = 1.1, -- seconds
	CHARGE = 3.2, -- between two charges behind it
	SENDS = 13, -- between two drones from the first truck
	DRONES = 2, -- most at once alone, and one more from three people on
}
local CONVOY = Hideouts.CONVOY

local loop: { Spot } = {}
local far: { number } = {} -- how far along each point is
do
	loop = MapPlan.smooth(MapPlan.CONVOY.points, MapPlan.CONVOY.bend, 12)
	local total = 0
	for index, p in loop do
		if index > 1 then
			local last = loop[index - 1]
			total += math.sqrt((p.x - last.x) ^ 2 + (p.z - last.z) ^ 2)
		end
		far[index] = total
	end
end
Hideouts.LOOP = far[#far]

local function onLoop(along: number): Vector3
	along %= Hideouts.LOOP
	local low, high = 1, #loop
	while high - low > 1 do
		local middle = (low + high) // 2
		if far[middle] <= along then
			low = middle
		else
			high = middle
		end
	end
	local a, b = loop[low], loop[high]
	local t = (along - far[low]) / math.max(0.001, far[high] - far[low])
	return Vector3.new(a.x + (b.x - a.x) * t, TOP, a.z + (b.z - a.z) * t)
end

-- How far along the loop is nearest to a spot on it.
local function whereOn(spot: Spot): number
	local best, least = 0, math.huge
	for along = 0, Hideouts.LOOP, 1 do
		local p = onLoop(along)
		local away = (p.X - spot.x) ^ 2 + (p.Z - spot.z) ^ 2
		if away < least then
			best, least = along, away
		end
	end
	return best
end

local STARTS, LEAVES = whereOn(MapPlan.CONVOY.starts), whereOn(MapPlan.CONVOY.leaves)
local OUT = Vector3.new(MapPlan.CONVOY.out.x, TOP, MapPlan.CONVOY.out.z)
local LAST = (OUT - onLoop(LEAVES)).Magnitude
Hideouts.STANDS = {} :: { { name: string, along: number, place: MapPlan.Place } }
for name, place in MapPlan.STANDS do
	table.insert(Hideouts.STANDS, { name = name, along = whereOn({ x = place.x, z = place.z }), place = place })
end
table.sort(Hideouts.STANDS, function(a, b)
	return a.along < b.along
end)

export type Stage = "Parked" | "Rolling" | "Coasting" | "Stopped" | "Gone"
export type Convoy = {
	stage: Stage,
	along: number, -- of the machine. Goes up and up
	speed: number,
	lost: number, -- wheels
	wheels: number, -- it can lose
	clock: number, -- since it heard them
	stays: number,
	isWarned: boolean,
	leavesAt: number?, -- this far along it turns off
	stopsAt: number?,
	stand: number, -- an index in STANDS, once it stops there
}

function Hideouts.newConvoy(crew: number, level: number?): Convoy
	return {
		stage = "Parked",
		along = STARTS,
		speed = 0,
		lost = 0,
		wheels = (if crew <= 1 then CONVOY.WHEELS_ALONE else CONVOY.WHEELS) + (if (level or 0) >= 1 then 1 else 0) + (if (level or 0) >= 3 then 1 else 0),
		clock = 0,
		stays = CONVOY.STAYS + (if crew <= 1 then CONVOY.ALONE else 0) - CONVOY.LEVEL * (level or 0),
		isWarned = false,
		leavesAt = nil,
		stopsAt = nil,
		stand = 0,
	}
end

-- The place of something that far along: its x is the way it drives, and it looks in
-- over the loop, as the machine does.
function Hideouts.onRoad(convoy: Convoy, along: number): CFrame
	local function at(s: number): Vector3
		local leaves = convoy.leavesAt
		if leaves and s > leaves then
			local from = onLoop(leaves)
			return from + (OUT - from).Unit * (s - leaves)
		end
		return onLoop(s)
	end
	-- Both axles on the road, so a long one cuts its corners.
	local back, front = at(along - 7), at(along + 7)
	local way = (front - back).Unit
	local middle = (back + front) / 2
	return CFrame.fromMatrix(middle, way, Vector3.yAxis, way:Cross(Vector3.yAxis))
end

function Hideouts.hear(convoy: Convoy)
	if convoy.stage == "Parked" then
		convoy.stage = "Rolling"
		convoy.clock = 0
	end
end

-- A wheel is gone. True if that was the last it could lose.
function Hideouts.breakWheel(convoy: Convoy): boolean
	if convoy.stage ~= "Rolling" then
		return false
	end
	convoy.lost += 1
	if convoy.lost < convoy.wheels then
		return false
	end
	convoy.stage = "Coasting"
	convoy.leavesAt = nil
	-- The next stand that it can still stop at.
	local room = convoy.speed ^ 2 / (2 * CONVOY.STOPPING) + 4
	local laps = convoy.along // Hideouts.LOOP * Hideouts.LOOP
	for lap = 0, 1 do
		for index, stand in Hideouts.STANDS do
			local at = laps + lap * Hideouts.LOOP + stand.along
			if not convoy.stopsAt and at > convoy.along + room then
				convoy.stopsAt = at
				convoy.stand = index
			end
		end
	end
	return true
end

function Hideouts.stepConvoy(convoy: Convoy, dt: number): ("Rolls" | "Warns" | "Stops" | "Gone")?
	if convoy.stage == "Rolling" then
		local wasStill = convoy.clock < CONVOY.STARTS
		convoy.clock += dt
		if convoy.clock < CONVOY.STARTS then
			return nil
		end
		local goal = CONVOY.SPEED[math.min(convoy.lost, #CONVOY.SPEED)]
		convoy.speed = if convoy.speed < goal then math.min(goal, convoy.speed + CONVOY.PULLS * dt) else math.max(goal, convoy.speed - CONVOY.STOPPING * dt)
		convoy.along += convoy.speed * dt
		if convoy.clock >= convoy.stays and not convoy.leavesAt then
			-- Round to the end of the road once more, and out.
			local at = convoy.along // Hideouts.LOOP * Hideouts.LOOP + LEAVES
			convoy.leavesAt = if at > convoy.along + CONVOY.CAB + CONVOY.LEAD then at else at + Hideouts.LOOP
		elseif convoy.leavesAt and convoy.along >= convoy.leavesAt + LAST then
			convoy.stage = "Gone"
			return "Gone"
		end
		if wasStill then
			return "Rolls"
		elseif not convoy.isWarned and convoy.clock >= convoy.stays - CONVOY.WARNS then
			convoy.isWarned = true
			return "Warns"
		end
	elseif convoy.stage == "Coasting" then
		local left = (convoy.stopsAt :: number) - convoy.along
		local may = math.sqrt(math.max(0, 2 * CONVOY.STOPPING * left))
		convoy.speed = math.min(math.max(convoy.speed - CONVOY.STOPPING * dt, CONVOY.COAST), may)
		convoy.along += math.max(convoy.speed, 1.5) * dt
		if convoy.along >= convoy.stopsAt :: number - 0.05 then
			convoy.along = convoy.stopsAt :: number
			convoy.speed = 0
			convoy.stage = "Stopped"
			return "Stops"
		end
	end
	return nil
end

-- Whether a car at `at` runs into something of that length on the road, hard enough to
-- count. Both speeds are in the world.
function Hideouts.isRam(frame: CFrame, back: number, front: number, speed: Vector3, at: Vector3, carSpeed: Vector3): boolean
	local here = frame:PointToObjectSpace(at)
	if math.abs(here.Y) > 9 then
		return false
	end
	local toward = frame:VectorToObjectSpace(carSpeed - speed)
	if here.X > back - 5 and here.X < front + 5 and math.abs(here.Z) < CONVOY.SIDE + 7.5 then
		return -math.sign(here.Z) * toward.Z > CONVOY.RAM
	end
	-- Into the back of it.
	return here.X > back - 11 and here.X <= back - 5 and math.abs(here.Z) < CONVOY.SIDE + 2 and toward.X > CONVOY.RAM_BEHIND
end

-- WHAT THE MARKER SAYS (client/SortieHud.luau) ----------------------------------------------

export type View = {
	kind: Kind,
	step: string, -- Sneak: "Dark", "Seen" or "Alarm". Hold: "Shut", "Hold", "Jammed" or "Open". Convoy: a Stage. Catch: Catch.Stage
	n: number?, -- seconds, or wheels
	at: { x: number, y: number, z: number }?, -- if it is not the machine
}
export type Look = { isRiding: boolean, isPassenger: boolean, isIn: boolean, hasJump: boolean, shut: string?, guards: number, pulled: number, allowed: number }

-- As NestRules.words: where to go, and why. Nothing where that one says it already.
function Hideouts.words(view: View, look: Look): (string?, string, string?)
	if view.kind == "Sneak" and view.step ~= "Alarm" then
		if look.hasJump and look.shut then
			return "Jump", if look.shut == "JUMP" then "BLOCKED, GO ROUND" else "JUMP, THEN BRAKE", nil
		elseif look.hasJump then
			return "Jump", "A JUMP IS LOUD", "THE ROAD ROUND IS QUIET"
		elseif view.step == "Seen" then
			return "Machine", "OUT OF THE LIGHT", nil
		elseif look.pulled == 0 then
			return "Machine", if look.isRiding then "PARK, THEN WALK" else "KEEP TO THE DARK", nil
		end
		return "Machine", "TAKE THE CORE", if look.pulled < look.allowed then "OR ONE MORE PLUG" else nil
	elseif look.hasJump then
		return nil, "", nil
	elseif view.kind == "Hold" then
		if view.step == "Shut" then
			return "At", "THROW THE BREAKER", nil
		elseif view.step == "Jammed" then
			return "At", "FREE THE BREAKER", nil
		elseif view.step == "Hold" and look.pulled == 0 then
			if not look.isIn then
				return "At", "BACK TO THE YARD", nil
			end
			return "Machine", `HOLD THE YARD {view.n or 0}`, nil
		elseif view.step == "Hold" and look.guards == 0 then
			return "Machine", "TAKE THE CORE", `OR HOLD {view.n or 0} MORE`
		end
	elseif view.kind == "Convoy" then
		if view.step == "Coasting" then
			return "At", "IT IS GOING DOWN", nil
		elseif view.step == "Rolling" or view.step == "Parked" then
			if not look.isRiding then
				return "Car", "TO THE CAR", nil
			end
			return "At", if look.isPassenger then `SHOOT ITS WHEELS {view.n or 0}` else `RAM ITS WHEELS {view.n or 0}`, nil
		end
	elseif view.kind == "Catch" then
		if view.step == "Sends" then
			return "At", `BREAK THE MAST {view.n or 0}`, nil
		elseif view.step == "Gone" then
			return "Machine", "IT IS GETTING OUT", nil
		end
	end
	return nil, "", nil
end

return Hideouts
