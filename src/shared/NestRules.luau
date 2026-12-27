--!strict
-- The machine EON runs from and the drones that guard it, in numbers. The
-- server (server/Nest.luau) builds and flies them, and tests_pure/nest.spec.luau
-- checks all of this. No `game` in here.
--
-- How a guard fights, so that it can be read and beaten with a thumb:
--   FOLLOW   a thin red line on you. It moves with you
--   LOCK     the line goes bright and stands still. It will fire along it
--   FIRE     whoever is still on the line is hit. A step sideways or a crate in
--            between and it is not you
-- Alone there is never more than one line at a time.
--
-- And how it is beaten with a gun:
--   a hit while its line follows you throws the line off for a moment
--   its eye counts double, and a hit there makes it give up its aim, as a blast
--   from the shotgun does. Even once it has locked
--   behind a wall it cannot see you. Shoot over the top and it sees your head,
--   for a moment
-- They keep in front of whoever is nearest, a good way off and low enough to aim
-- at, and never hang overhead.
--
-- The machine is three racks side by side with a plug in each, and the core in
-- its cradle at one end. In its own space the front faces -Z, like every prop.

local CrewScale = require("./CrewScale")
local PlugNames = require("./PlugNames")

export type Cover = { x: number, z: number, wide: number, tall: number, deep: number, degrees: number }
export type Place = { x: number, z: number, degrees: number, covers: { Cover }, core: Vector3? }
export type Mood = "Rest" | "Follow" | "Lock"
export type Aim = { mood: Mood, left: number, blind: number, steady: number, jolted: number }
export type Box = { name: string, at: CFrame, size: Vector3 }

local NestRules = {}

-- THE FIGHT -------------------------------------------------------------------------

NestRules.FOLLOW = 1.1 -- seconds the line follows
NestRules.LOCK = 0.45 -- and stands still before it fires
NestRules.LAG_MOST = 0.2 -- a slow connection sees the lock later, so it gets that back
NestRules.REST = 1.4 -- between a guard's own shots
NestRules.BREATH = 0.5 -- between one guard's shot and the next one's line
NestRules.BLIND = 0.35 -- out of sight this long and it gives up
NestRules.BLIND_REST = 0.8
NestRules.FLINCH = 1.3 -- the same after a hit that spoilt its aim
NestRules.JOLT = 0.4 -- any other hit gives its line this much longer to go
-- Samuel, Dec 26: "Bots are too weak". Whoever kept the trigger down was never shot at: every
-- hit held the line up again. Now it only does so for a while, and spoilt once it holds on.
NestRules.JOLT_MOST = 0.6 -- of that for one line
NestRules.STEADY = 4.5 -- seconds after a spoilt aim that nothing spoils the next
NestRules.PEEK = 0.8 -- this long after a shot a head over a wall can be seen
NestRules.HEAD = 2.4 -- that much over the middle of the body
NestRules.DAMAGE = 26
NestRules.WIDTH = 2.5 -- studs from the line that still count
NestRules.RANGE = 70
NestRules.WAKE = 2.5 -- after somebody lands
NestRules.ARRIVE = 1.4 -- a new one flies in before it aims
NestRules.MORE_AFTER = 1.8 -- from a plug to the next guards: time to take the core and run
NestRules.MOST = 7 -- in the air at once
local CATCH_UP = 11 -- how fast the line follows

local HITS = { 18, 20, 24, 26, 28, 30, 33, 36, 39, 42, 44, 46 }
function NestRules.hits(crew: number): number
	return CrewScale.pick(HITS, crew)
end

-- How many may aim at once at this many people.
function NestRules.aimers(people: number): number
	return math.max(1, math.ceil(people / 2))
end

function NestRules.lockSeconds(ping: number): number
	return NestRules.LOCK + math.clamp(ping, 0, NestRules.LAG_MOST)
end

function NestRules.newAim(wait: number): Aim
	return { mood = "Rest", left = wait, blind = 0, steady = 0, jolted = 0 }
end

function NestRules.follow(aim: Aim)
	aim.mood = "Follow"
	aim.left = NestRules.FOLLOW
	aim.blind = 0
	aim.jolted = 0
end

-- Gives back "Lock" and "Fire" at the moment they happen, and "Lost" when it
-- gives up on somebody it cannot see.
function NestRules.step(aim: Aim, dt: number, isSeen: boolean, ping: number): ("Lock" | "Fire" | "Lost")?
	aim.left -= dt
	aim.steady = math.max(0, aim.steady - dt)
	if aim.mood == "Follow" then
		aim.blind = if isSeen then 0 else aim.blind + dt
		if aim.blind > NestRules.BLIND then
			aim.mood = "Rest"
			aim.left = NestRules.BLIND_REST
			return "Lost"
		elseif aim.left <= 0 then
			aim.mood = "Lock"
			aim.left = NestRules.lockSeconds(ping)
			return "Lock"
		end
	elseif aim.mood == "Lock" and aim.left <= 0 then
		aim.mood = "Rest"
		aim.left = NestRules.REST
		return "Fire"
	end
	return nil
end

-- A shot has hit it. True if that spoilt its aim: a hit in the eye, or a blast.
-- Any other only holds its line up. If each of them spoilt it, nobody who keeps
-- the trigger down would ever be shot at (tools/simulate_fight.luau).
function NestRules.flinch(aim: Aim, much: number, isWeak: boolean): boolean
	if aim.mood == "Rest" then
		return false
	elseif (isWeak or much >= 2) and aim.steady <= 0 then
		aim.steady = NestRules.STEADY
		aim.mood = "Rest"
		aim.left = NestRules.FLINCH
		return true
	elseif aim.mood == "Follow" then
		local more = math.min(NestRules.JOLT * much, NestRules.JOLT_MOST - aim.jolted, NestRules.FOLLOW - aim.left)
		if more > 0 then
			aim.jolted += more
			aim.left += more
		end
	end
	return false
end

-- Where the line points next, while it follows.
function NestRules.chase(from: Vector3, to: Vector3, dt: number): Vector3
	return from:Lerp(to, 1 - math.exp(-CATCH_UP * dt))
end

-- SOMEBODY AT A WHEEL. A line that stands still never hits what drives, so this one goes to
-- where they will be if they keep on as they do, in the same curve. It takes longer over it:
-- whoever turns, brakes or speeds up when it goes bright is somewhere else.
NestRules.RIDE_FROM = 12 -- studs a second. Slower than that counts as standing
NestRules.RIDE_LOCK = 0.3 -- on top of LOCK
NestRules.RIDE_WIDTH = 4.5

function NestRules.lead(at: Vector3, speed: Vector3, spin: number, seconds: number): Vector3
	local x, z = at.X, at.Z
	local STEPS = 8
	for step = 1, STEPS do
		local turned = spin * seconds * (step - 0.5) / STEPS
		x += (speed.X * math.cos(turned) + speed.Z * math.sin(turned)) * seconds / STEPS
		z += (speed.Z * math.cos(turned) - speed.X * math.sin(turned)) * seconds / STEPS
	end
	return Vector3.new(x, at.Y, z)
end

-- Whether somebody at `at` is on the line, which runs a little past its end.
function NestRules.isOnLine(at: Vector3, from: Vector3, to: Vector3, width: number?): boolean
	local way = to - from
	local wide = width or NestRules.WIDTH
	if way.Magnitude < 0.01 then
		return false
	end
	local along = math.clamp((at - from):Dot(way.Unit), 0, way.Magnitude + wide)
	return (from + way.Unit * along - at).Magnitude <= wide
end

-- WHAT TO DO NEXT, for the one marker of whoever is on it (client/SortieHud.luau) --

export type Look = {
	hasLeft: boolean, -- somebody has driven out
	stage: string, -- as in Sortie: "Fetch", "Carry" or "Home"
	isLoose: boolean, -- the core was dropped somewhere
	guards: number,
	pulled: number,
	allowed: number,
	hasJump: boolean, -- the car is on the wrong side
	isCarrier: boolean,
	isRiding: boolean, -- in the car, or in the truck with the core on it
	isSeated: boolean, -- in any other seat
	isOut: boolean,
	isByDoor: boolean, -- outside, or about to be
	fight: string?, -- the plug whose box is being opened (PlugBoxes.luau)
	isFree: boolean?, -- it is open: somebody only has to take it
	isLost: boolean?, -- nobody knows where in the circle it is
	isClose: boolean?, -- a few steps from that box, or from the ground where they are hidden
}

-- Where the marker goes: "Car", "Jump", "Machine", "Box" or "Home". Nothing if this is not
-- for them. Only where, never what to do there: finding that out is the game.
function NestRules.where(look: Look): string?
	if look.isCarrier then
		if look.isOut then
			return "Car"
		end
		return "Home"
	elseif look.isLost and look.hasLeft and (look.isRiding or look.isOut) and not look.isSeated then
		-- Only a circle to go by. In the middle of it their eyes have to do.
		if look.isClose then
			return nil
		end
		return "Machine"
	elseif look.isRiding and look.hasJump then
		return "Jump"
	elseif not look.hasLeft then
		if look.isByDoor and not look.isRiding and not look.isSeated then
			return "Car"
		end
		return nil
	elseif look.isSeated or not (look.isOut or look.isRiding) then
		return nil
	elseif look.stage == "Home" then
		return if look.isRiding then "Home" else "Car"
	elseif look.stage == "Carry" then
		return "Car"
	elseif look.isLoose then
		return "Machine"
	elseif look.fight then
		-- Whoever is in it has enough to look at.
		if look.isClose then
			return nil
		end
		return "Box"
	elseif look.guards > 0 then
		return "Machine"
	elseif look.pulled == 0 then
		-- Once they are there it is theirs to find.
		if look.isClose then
			return nil
		end
		return "Machine"
	end
	return "Machine"
end

-- WHERE THEY FLY ------------------------------------------------------------------------

-- All of this is in the machine's own space, from the floor. They hang on a piece
-- of a ring round the nearest of the crew, on the side where there is most room,
-- and swing about there.
local FAN = { -10, 13, -25, 27, 2, -38, 40 } -- degrees along the ring
local HIGH = { 0, 0.8, 0.5, -0.4, 2, 1.4, 0.4 }
local RING, SWING, DEEP = 17, 3.5, 2.5
local FAR_OFF = 42 -- nobody this near, and they wait before the machine
-- Never further than this, whoever is where: over the ground before the machine.
local WIDE, NEAREST, FURTHEST = 15, -5.5, -29
local MIDDLE = Vector3.new(0, 0, -17)
local ROOM = 12.5 -- less than this on their side, and they come round to the other
NestRules.LOW, NestRules.TALL = 8.2, 12
local FLAT = Vector3.new(1, 0, 1)

local function isNear(person: Vector3?): boolean
	return person ~= nil and ((person - MIDDLE) * FLAT).Magnitude <= FAR_OFF
end

-- Which way from this person they hang. `last` is where that was before: they stay
-- on that side as long as there is room.
function NestRules.side(person: Vector3?, last: Vector3): Vector3
	if not person or not isNear(person) then
		return Vector3.new(0, 0, 1)
	end
	local inner, outer = NEAREST - person.Z, person.Z - FURTHEST
	local isIn = last.Z >= 0
	if (if isIn then inner else outer) < ROOM then
		isIn = inner > outer
	end
	local way = Vector3.new(-person.X * 0.8, 0, (if isIn then NEAREST else FURTHEST) - person.Z)
	return if way.Magnitude < 1 then last else way.Unit
end

-- That turns no faster than this, or they would cut across over somebody's head.
local TURN = 1.6
function NestRules.turn(from: Vector3, to: Vector3, dt: number): Vector3
	local a, b = math.atan2(from.X, from.Z), math.atan2(to.X, to.Z)
	local left = (b - a + math.pi) % (2 * math.pi) - math.pi
	a += math.clamp(left, -TURN * dt, TURN * dt)
	return Vector3.new(math.sin(a), 0, math.cos(a))
end

function NestRules.pose(slot: number, clock: number, person: Vector3?, side: Vector3?): Vector3
	local index = (slot - 1) % #FAN + 1
	local phase = slot * 2.4
	local way = side or Vector3.new(0, 0, 1)
	local from = if person and isNear(person) then person * FLAT else Vector3.new(0, 0, -27)
	local turn = math.atan2(way.X, way.Z) + math.rad(FAN[index])
	local out = Vector3.new(math.sin(turn), 0, math.cos(turn))
	local across = Vector3.new(out.Z, 0, -out.X)
	local at = from + out * (RING + DEEP * math.sin(clock * 0.9 + phase * 1.7)) + across * SWING * math.sin(clock * 1.35 + phase)
	return Vector3.new(
		math.clamp(at.X, -WIDE, WIDE),
		math.clamp(9 + HIGH[index] + 1.2 * math.sin(clock * 2.1 + phase), NestRules.LOW, NestRules.TALL),
		math.clamp(at.Z, FURTHEST, NEAREST)
	)
end

-- And where a new one comes from: left, right, over the top, in turn.
local FROM = { Vector3.new(34, 24, 4), Vector3.new(-34, 24, 4), Vector3.new(6, 30, 30) }
function NestRules.from(turn: number): Vector3
	return FROM[(turn - 1) % #FROM + 1]
end

-- THE PLACES --------------------------------------------------------------------------------

NestRules.TOP = -0.1 -- the ground
-- From the middle of the machine. The plugs from left to right as you face it.
NestRules.PLUGS = {} :: { string }
NestRules.PLUG_X = {} :: { [string]: number }
for index, one in PlugNames.LIST do
	NestRules.PLUGS[index] = one.id
	NestRules.PLUG_X[one.id] = 4.1 * (2 - index)
end
NestRules.PLUG_HIGH = 4.2
NestRules.FACE = -1.5 -- the front of the racks
NestRules.CORE = Vector3.new(-8.5, 0, -1.5) -- the site's own stand for the case
NestRules.CORE_ROAD = Vector3.new(-7, 0, -8) -- beside a trailer: clear of its wheels, on the side that fell open

-- Where the core is at that place, from the middle of the machine.
function NestRules.coreOf(place: Place): Vector3
	return place.core or NestRules.CORE
end

local RACK, CRADLE = Vector3.new(4, 12, 3), Vector3.new(3, 3.2, 3)
NestRules.RACK, NestRules.CRADLE = RACK, CRADLE

local function wall(x: number, z: number, degrees: number): Cover
	return { x = x, z = z, wide = 9, tall = 5, deep = 1.6, degrees = degrees }
end

NestRules.PLACES = {
	-- The depot, facing the road the car comes in by.
	FUEL = { x = -168.5, z = 20.5, degrees = 180, covers = { wall(-177, 49, 0), wall(-160, 44, 0), wall(-143.5, 47, 50) } },
	-- The station, facing the trench.
	GUIDANCE = { x = -141.5, z = 385.5, degrees = 0, covers = { wall(-151.5, 356, 0), wall(-133, 357, 0), wall(-157.1, 369, 90) } },
	-- The plant, facing the road past its gate.
	KEYS = { x = 251.5, z = 15.5, degrees = 90, covers = { wall(246, 44, 0), wall(219, 37, -48), wall(218.5, 14, 90) } },
} :: { [string]: Place }

function NestRules.frame(place: Place): CFrame
	return CFrame.new(place.x, NestRules.TOP, place.z) * CFrame.Angles(0, math.rad(place.degrees), 0)
end

function NestRules.coverFrame(cover: Cover): CFrame
	return CFrame.new(cover.x, NestRules.TOP + cover.tall / 2, cover.z) * CFrame.Angles(0, math.rad(cover.degrees), 0)
end

-- Everything that always stands on the ground at one place: the racks, the core, the
-- walls. The plug boxes go up where there is room between them (PlugHide.luau).
function NestRules.boxes(place: Place): { Box }
	local frame = NestRules.frame(place)
	local list: { Box } = {}
	for _, plug in NestRules.PLUGS do
		table.insert(list, { name = plug, at = frame * CFrame.new(NestRules.PLUG_X[plug], RACK.Y / 2, 0), size = RACK })
	end
	table.insert(list, { name = "CORE", at = frame * CFrame.new(NestRules.CORE + Vector3.new(0, CRADLE.Y / 2, 0)), size = CRADLE })
	for index, cover in place.covers do
		table.insert(list, { name = `COVER {index}`, at = NestRules.coverFrame(cover), size = Vector3.new(cover.wide, cover.tall, cover.deep) })
	end
	return list
end

return NestRules
