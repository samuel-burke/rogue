--!strict
-- The fight for each plug, as rules only (docs/PLUG_FIGHTS.md). Pulling one is no
-- longer a button held for a second: EON fights for it, each plug in its own way.
--
--   HANDS   two machine arms. The one on the floor sweeps low: jump it. The one over
--           the rack comes straight down on somebody: step aside. Both can be done
--           without letting go of the plug
--   EYES    the light of its eye goes over the ground before the machine. In it for a
--           moment, and it calls a guard and clamps the plug. Now and then it looks
--           straight at whoever is pulling. A few hits on the eye blind it for a while
--   VOICE   it talks through one cable of four, out on the ground. It says which one to
--           pull, and every word is a lie. The live cable is only lit while it talks.
--           Cut that, and it jumps to another. Cut that too, and it is out. Until then
--           it goes on calling guards
--
-- What was loosened stays loose if somebody lets go, for a while. It goes faster with
-- a friend close by, and faster still with four hands on the plug. Each plug that came
-- out on the same trip makes the next fight a level harder, up to four.
--
-- server/PlugFights.luau feeds this who stands where and does what comes back, and
-- tools/simulate_plugs.luau plays it. All places are in the machine's own space, as in
-- NestRules.luau: the front is -Z, and the ground is 0. No `game` in here.

export type Plug = "HANDS" | "EYES" | "VOICE"
export type Body = {
	id: number,
	at: Vector3, -- the middle of the body, 3 over the ground
	-- What they hold on to: "Plug", or a cable's number.
	holds: (string | number)?,
	lag: number, -- how late their screen is, in seconds
	isHidden: boolean, -- something solid is between them and the eye
}
export type Arm = {
	name: "Low" | "High",
	mood: "Rest" | "Tell" | "Swing" | "Limp",
	from: number, -- on the fight's clock: when this mood began
	ends: number, -- and when it is over
	target: number?, -- the high arm: whose head it is over
	spot: Vector3, -- and where it comes down
	isSet: boolean, -- that no longer changes
	hits: number,
	armoredTo: number, -- after it was shot limp: no shot counts before this
	done: { [number]: boolean }, -- who this swing has been judged for
	jumped: { [number]: boolean }, -- and who was seen off the ground, or out from under
}
export type Light = {
	mood: "Sweep" | "Turn" | "Look" | "Stare" | "Red" | "Blind",
	from: number,
	ends: number,
	a: Vector3, -- from here
	b: Vector3, -- to there, at an even speed
	radius: number,
	prey: number?, -- who it is after
	hits: number,
	armoredTo: number,
}
export type Cable = { number: number, state: "Live" | "Dead" | "Cut" | "None", work: number }
export type Shout = { n: number, text: string, cable: number, isNot: boolean, from: number, ends: number }
export type Event =
	{ kind: "Arm", arm: Arm } -- it does something new: every screen should know
	| { kind: "Light" }
	| { kind: "Hit", id: number, damage: number, by: "Low" | "High" | "Shock", way: Vector3 }
	| { kind: "Spotted", id: number }
	| { kind: "Call", count: number } -- guards
	| { kind: "Open" } -- the way to the cables
	| { kind: "Shout", shout: Shout }
	| { kind: "Jumped", cable: number, id: number } -- that was the one, and now it is another
	| { kind: "Wrong", cable: number, id: number }
	| { kind: "Asleep" }
	| { kind: "Awake" }
	| { kind: "Out", id: number } -- it came out, in whose hands
export type Fight = {
	plug: Plug,
	level: number,
	clock: number,
	random: Random,
	work: number, -- 0 to 1
	isOpen: boolean, -- VOICE: the hatch
	isAsleep: boolean,
	isOut: boolean,
	quietFor: number, -- nobody has held it for so long
	awayFor: number, -- and nobody was near it
	shutTo: number, -- it cannot be pulled before this
	nextAt: number, -- the next swing, shout and so on
	lastArm: string?,
	sameArm: number,
	arms: { Arm },
	light: Light,
	heldFor: number, -- since the light last looked at the plug
	seenFor: { [number]: number },
	side: number, -- which end the light is at
	cables: { Cable },
	shout: Shout?,
	said: { [number]: boolean },
	shouts: number,
	callAt: number,
	linesCut: number,
	isCrewed: boolean, -- more than one is near
	near: number,
}

local PlugRules = {}

-- NUMBERS. Everything there is to tune ---------------------------------------------

PlugRules.SECONDS = { HANDS = 9, EYES = 6.5, VOICE = 1.2 } :: { [string]: number } -- of holding on, alone
PlugRules.CUT = 1.5 -- seconds on a cable
PlugRules.LINES_TO_CUT = 2 -- it jumps to another cable that often, less one
PlugRules.COVER = 1.3 -- times as fast with a friend this close
PlugRules.COVER_REACH = 34
PlugRules.HELP = 1.7 -- with two on the same plug
PlugRules.LEAK = 0.03 -- of the work, a second, once nobody has held it for
PlugRules.LEAK_AFTER = 2.5
PlugRules.REACH = 9 -- from the plug, to hold on to it
PlugRules.NEAR = 24 -- further from the machine than this, and it is left alone
PlugRules.SLEEP = 3 -- seconds of that
local SHAKEN = 0.7 -- shut for this long after a blow

-- The arms, by level.
local TELL = { 1, 0.9, 0.8, 0.72 }
local SWEEP = { 0.85, 0.75, 0.68, 0.62 } -- seconds for the low one to come round
local GAP = { 1.2, 0.9, 0.7, 0.5 } -- after one, before the next
local DROP = 0.16 -- the high one is down that long after its tell
local FOLLOWS = 0.35 -- of its tell it still follows. Then the spot stands
local BACK = 0.5 -- to lift again
PlugRules.LOW_DAMAGE, PlugRules.HIGH_DAMAGE = 14, 22
PlugRules.LOW_REACH = 10
PlugRules.HIGH_REACH = 8.5
PlugRules.HIGH_RADIUS = 2.7
PlugRules.LOW_TALL = 1.3 -- feet over this are over the arm
local BLOW_COST = 0.1 -- of the work
PlugRules.ARM_HITS = 4 -- a bullet is 1, and the hub counts double
PlugRules.LIMP = 3.5
local ARM_ARMOR = 6

-- The light, by level.
local SPEED = { 8.5, 9.5, 11, 12.5 } -- studs a second
local TURN = { 1.5, 1.1, 0.8, 0.5 } -- how long it stops at each end
local DOUBLES = { 0, 0.25, 0.35, 0.45 } -- how often it turns back half way
PlugRules.LIGHT, PlugRules.STARE = 3.6, 4.2 -- studs across, half of it
local LOOK, STARES = 0.9, 1.2 -- its warning, and how long it stays there
local LOOK_AFTER = { 4.2, 3.4, 2.8, 2.2 } -- seconds of pulling
PlugRules.GRACE = 0.3 -- in the light this long is seen
local CLAMP = 1.6
local SEEN_COST = 0.08
local RED = 2
PlugRules.EYE_HITS = 4
PlugRules.BLIND = 3
local EYE_ARMOR = 5
local SWEEP_X = 15
local SWEEP_Z = { -4.4, -7.6 }

-- The voice, by level.
local TALK = 1.9 -- seconds of one line
local PAUSE = { 1.3, 1.1, 0.9, 0.8 }
local NOTS = { 0, 0.15, 0.2, 0.25 } -- how often it warns of the right one
PlugRules.CALLS = { 13, 12, 10, 9 } -- seconds between the guards it calls
PlugRules.SHOCK = 16

-- WHERE THINGS STAND -----------------------------------------------------------------

PlugRules.LOW_ARM = Vector3.new(8.4, 0, -3.2)
PlugRules.HIGH_ARM = Vector3.new(4.1, 12.4, -2.2)
PlugRules.PLUG_AT = {
	HANDS = Vector3.new(4.1, 4.2, -2.4),
	EYES = Vector3.new(0, 4.2, -2.4),
	VOICE = Vector3.new(-4.1, 4.2, -2.4),
} :: { [string]: Vector3 }
PlugRules.CABLES = { Vector3.new(4.5, 0, -15), Vector3.new(-0.5, 0, -15), Vector3.new(-5.5, 0, -15), Vector3.new(-10.5, 0, -15) }
PlugRules.POST = Vector3.new(1.4, 2.6, 1.1)
PlugRules.CABLE_REACH = 5.5
local FLAT = Vector3.new(1, 0, 1)
local FEET = 2.9 -- under the middle of a body

function PlugRules.levelOf(pulled: number, fury: number): number
	return math.clamp(1 + pulled + fury, 1, 4)
end

local function flat(a: Vector3, b: Vector3): number
	return ((a - b) * FLAT).Magnitude
end

local function newArm(name: "Low" | "High"): Arm
	return { name = name, mood = "Rest", from = 0, ends = 0, target = nil, spot = Vector3.zero, isSet = false, hits = 0, armoredTo = 0, done = {}, jumped = {} }
end

function PlugRules.new(plug: Plug, level: number, crew: number, random: Random): Fight
	local cables: { Cable } = {}
	if plug == "VOICE" then
		-- On the first try alone there is one less to doubt.
		local count = if level <= 1 and crew <= 1 then 3 else 4
		local live = random:NextInteger(1, 4)
		for index = 1, 4 do
			cables[index] = { number = index, state = if index == live then "Live" else "Dead", work = 0 }
		end
		if count == 3 then
			local none = (live + random:NextInteger(1, 3) - 1) % 4 + 1
			cables[none].state = "None"
		end
	end
	return {
		plug = plug,
		level = math.clamp(level, 1, 4),
		clock = 0,
		random = random,
		work = 0,
		isOpen = false,
		isAsleep = false,
		isOut = false,
		quietFor = 0,
		awayFor = 0,
		shutTo = 0,
		nextAt = 1.1,
		lastArm = nil,
		sameArm = 0,
		arms = { newArm("Low"), newArm("High") },
		light = { mood = "Turn", from = 0, ends = 0.7, a = Vector3.new(SWEEP_X, 0, SWEEP_Z[1]), b = Vector3.new(SWEEP_X, 0, SWEEP_Z[1]), radius = PlugRules.LIGHT, prey = nil, hits = 0, armoredTo = 0 },
		heldFor = 0,
		seenFor = {},
		side = if random:NextNumber() < 0.5 then 1 else -1,
		cables = cables,
		shout = nil,
		said = {},
		shouts = 0,
		callAt = math.huge,
		linesCut = 0,
		isCrewed = crew > 1,
		near = crew,
	}
end

function PlugRules.isShut(fight: Fight): boolean
	return fight.clock < fight.shutTo
end

-- How fast it goes with this many on it and near it.
function PlugRules.pace(holders: number, near: number): number
	return if holders >= 2 then PlugRules.HELP elseif holders == 1 and near >= 2 then PlugRules.COVER else holders
end

-- Seconds until it is out, or a cable is through, for somebody who holds on now.
function PlugRules.left(fight: Fight, cable: number?): number
	local pace = PlugRules.pace(1, fight.near)
	local one = if cable then fight.cables[cable] else nil
	if one then
		return (1 - one.work) * PlugRules.CUT / pace
	end
	return (1 - fight.work) * PlugRules.SECONDS[fight.plug] / pace
end

local function shut(fight: Fight, seconds: number, cost: number)
	fight.shutTo = math.max(fight.shutTo, fight.clock + seconds)
	fight.work = math.max(0, fight.work - cost)
end

-- THE ARMS -----------------------------------------------------------------------------

-- Which way the low arm points at this share of its swing, in radians from straight
-- ahead, and when it goes by somebody there. It comes round from outside, over the
-- front, to the racks.
local FIRST, LAST = math.rad(80), math.rad(-82)
function PlugRules.sweepAngle(share: number): number
	return FIRST + (LAST - FIRST) * math.clamp(share, 0, 1)
end

local function angleOf(at: Vector3): number
	local way = at - PlugRules.LOW_ARM
	return math.atan2(way.X, -way.Z)
end

function PlugRules.passes(at: Vector3): number
	return math.clamp((angleOf(at) - FIRST) / (LAST - FIRST), 0, 1)
end

local function inReach(arm: Arm, at: Vector3): boolean
	if arm.name == "Low" then
		return flat(at, PlugRules.LOW_ARM) <= PlugRules.LOW_REACH + 0.6 and math.abs(angleOf(at)) < math.rad(100)
	end
	return flat(at, PlugRules.HIGH_ARM) <= PlugRules.HIGH_REACH + 1
end

-- Where the high arm can come down: in its reach, and not on the machine.
local function under(at: Vector3): Vector3
	local way = (at - PlugRules.HIGH_ARM) * FLAT
	if way.Magnitude > PlugRules.HIGH_REACH then
		way = way.Unit * PlugRules.HIGH_REACH
	end
	local spot = PlugRules.HIGH_ARM * FLAT + way
	return Vector3.new(spot.X, 0, math.min(spot.Z, -3.4))
end

local function set(fight: Fight, arm: Arm, mood: "Rest" | "Tell" | "Swing" | "Limp", seconds: number, events: { Event })
	arm.mood = mood
	arm.from = fight.clock
	arm.ends = fight.clock + seconds
	table.insert(events, { kind = "Arm", arm = arm })
end

local function blow(fight: Fight, body: Body, damage: number, by: "Low" | "High", way: Vector3, events: { Event })
	table.insert(events, { kind = "Hit", id = body.id, damage = damage, by = by, way = way })
	if body.holds then
		shut(fight, SHAKEN, BLOW_COST)
	end
end

local function stepArm(fight: Fight, arm: Arm, bodies: { Body }, events: { Event })
	local level, clock = fight.level, fight.clock
	if arm.mood == "Tell" then
		if arm.name == "High" and not arm.isSet then
			for _, body in bodies do
				if body.id == arm.target then
					arm.spot = under(body.at)
				end
			end
			if clock >= arm.from + (arm.ends - arm.from) * FOLLOWS then
				arm.isSet = true
				table.insert(events, { kind = "Arm", arm = arm })
			end
		end
		if clock >= arm.ends then
			table.clear(arm.done)
			table.clear(arm.jumped)
			set(fight, arm, "Swing", if arm.name == "Low" then SWEEP[level] else DROP, events)
		end
	elseif arm.mood == "Swing" then
		for _, body in bodies do
			if arm.done[body.id] then
				continue
			end
			-- When it is there, and a moment on each side of that, so that nobody on a
			-- slow line is hit by what they have jumped on their own screen.
			local at = if arm.name == "Low" then arm.from + PlugRules.passes(body.at) * (arm.ends - arm.from) else arm.ends
			local slack = if arm.name == "Low" then 0.09 else 0.03
			if clock < at - slack then
				continue
			end
			local isSafe = if arm.name == "Low"
				then body.at.Y - FEET > PlugRules.LOW_TALL or not inReach(arm, body.at)
				else flat(body.at, arm.spot) > PlugRules.HIGH_RADIUS + 0.4
			if isSafe then
				arm.jumped[body.id] = true
			end
			if clock >= at + slack + body.lag then
				arm.done[body.id] = true
				if not arm.jumped[body.id] then
					local way = if arm.name == "Low" then Vector3.new(-0.6, 0, -1).Unit else (body.at - arm.spot) * FLAT
					blow(fight, body, if arm.name == "Low" then PlugRules.LOW_DAMAGE else PlugRules.HIGH_DAMAGE, arm.name, way, events)
				end
			end
		end
		if clock >= arm.ends + 0.35 then
			set(fight, arm, "Rest", BACK, events)
		end
	elseif arm.mood == "Limp" and clock >= arm.ends then
		arm.hits = 0
		arm.armoredTo = clock + ARM_ARMOR
		set(fight, arm, "Rest", BACK, events)
	end
end

local function stepArms(fight: Fight, bodies: { Body }, events: { Event })
	for _, arm in fight.arms do
		stepArm(fight, arm, bodies, events)
	end
	if fight.clock < fight.nextAt then
		return
	end
	local level = fight.level
	local free: { Arm } = {}
	local prey: { [string]: Body } = {}
	for _, arm in fight.arms do
		if arm.mood ~= "Rest" or fight.clock < arm.ends then
			if arm.mood ~= "Limp" and not fight.isCrewed then
				return -- alone there is never more than one at a time
			end
			continue
		end
		-- Whoever is pulling first, or anybody it can reach.
		local best: Body? = nil
		for _, body in bodies do
			if inReach(arm, body.at) and (not best or (body.holds and not best.holds)) then
				best = body
			end
		end
		if best then
			prey[arm.name] = best
			table.insert(free, arm)
		end
	end
	if #free == 0 then
		fight.nextAt = fight.clock + 0.2
		return
	end
	local arm = free[fight.random:NextInteger(1, #free)]
	-- Not the same one for ever.
	if #free > 1 and arm.name == fight.lastArm and fight.sameArm >= 2 then
		arm = if free[1] == arm then free[2] else free[1]
	end
	fight.sameArm = if arm.name == fight.lastArm then fight.sameArm + 1 else 1
	fight.lastArm = arm.name
	arm.target = prey[arm.name].id
	arm.spot = under(prey[arm.name].at)
	arm.isSet = arm.name == "Low"
	set(fight, arm, "Tell", TELL[level], events)
	local swing = if arm.name == "Low" then SWEEP[level] else DROP
	-- With more of them the other one starts while this one swings.
	fight.nextAt = fight.clock + TELL[level] + (if fight.isCrewed then 0.4 else swing + 0.35) + GAP[level] * (if fight.isCrewed then 0.7 else 1)
end

-- Somebody has shot an arm's hub. True if that did something.
function PlugRules.shootArm(fight: Fight, name: string, much: number, events: { Event }): boolean
	for _, arm in fight.arms do
		if arm.name == name and fight.plug == "HANDS" and not fight.isAsleep and arm.mood ~= "Limp" and fight.clock >= arm.armoredTo then
			arm.hits += much
			if arm.hits >= PlugRules.ARM_HITS - 0.01 then
				set(fight, arm, "Limp", PlugRules.LIMP, events)
			end
			return true
		end
	end
	return false
end

-- THE LIGHT ----------------------------------------------------------------------------

-- Where the middle of it is on the ground.
function PlugRules.lightAt(light: Light, clock: number): Vector3
	local long = light.ends - light.from
	return light.a:Lerp(light.b, if long <= 0 then 1 else math.clamp((clock - light.from) / long, 0, 1))
end

function PlugRules.isLit(light: Light): boolean
	return light.mood == "Sweep" or light.mood == "Turn" or light.mood == "Stare" or light.mood == "Red"
end

local function turnLight(fight: Fight, mood: "Sweep" | "Turn" | "Look" | "Stare" | "Red" | "Blind", seconds: number, a: Vector3, b: Vector3, events: { Event })
	local light = fight.light
	light.mood = mood
	light.from, light.ends = fight.clock, fight.clock + seconds
	light.a, light.b = a, b
	light.radius = if mood == "Stare" or mood == "Red" then PlugRules.STARE else PlugRules.LIGHT
	table.insert(events, { kind = "Light" })
end

-- From the end it is at, over the front of the machine to the other one.
local function sweep(fight: Fight, events: { Event })
	local light, level = fight.light, fight.level
	local function z(): number
		return fight.random:NextNumber(SWEEP_Z[2], SWEEP_Z[1])
	end
	local a = light.b
	local goal = -fight.side * SWEEP_X
	-- Half way, and back again.
	if fight.random:NextNumber() < DOUBLES[level] then
		goal = -fight.side * fight.random:NextNumber(4, 7)
	else
		fight.side = -fight.side
	end
	local b = Vector3.new(goal, 0, z())
	turnLight(fight, "Sweep", math.max(0.3, (b - a).Magnitude / SPEED[level]), a, b, events)
end

local function bodyOf(bodies: { Body }, id: number?): Body?
	for _, body in bodies do
		if body.id == id then
			return body
		end
	end
	return nil
end

local function stepLight(fight: Fight, dt: number, bodies: { Body }, events: { Event })
	local light, level, clock = fight.light, fight.level, fight.clock
	local holder: Body? = nil
	for _, body in bodies do
		holder = if body.holds then body else holder
	end
	fight.heldFor += if holder then dt else 0

	if light.mood == "Sweep" or light.mood == "Turn" then
		local isLate = holder ~= nil and fight.heldFor >= LOOK_AFTER[level]
		if holder and isLate and flat(PlugRules.lightAt(light, clock), holder.at) > PlugRules.LIGHT + 3 then
			-- It has heard them. The light goes out: that is the warning.
			fight.heldFor = 0
			light.prey = holder.id
			local at = PlugRules.lightAt(light, clock)
			turnLight(fight, "Look", LOOK, at, at, events)
		elseif clock >= light.ends then
			if light.mood == "Sweep" then
				turnLight(fight, "Turn", TURN[level], light.b, light.b, events)
			else
				sweep(fight, events)
			end
		end
	elseif light.mood == "Look" then
		local prey = bodyOf(bodies, light.prey)
		-- Where they are half way through the warning is where it will look.
		if prey and clock < light.from + (light.ends - light.from) * 0.4 then
			light.b = Vector3.new(prey.at.X, 0, math.min(prey.at.Z, -3.6))
		end
		if clock >= light.ends then
			turnLight(fight, "Stare", STARES, light.b, light.b, events)
		end
	elseif clock >= light.ends then
		if light.mood == "Blind" then
			light.hits = 0
			light.armoredTo = clock + EYE_ARMOR
			-- It looks for whoever did that.
			local prey = bodyOf(bodies, light.prey)
			if prey then
				local at = Vector3.new(prey.at.X, 0, math.min(prey.at.Z, -3.6))
				turnLight(fight, "Look", LOOK, light.b, at, events)
				return
			end
		end
		-- Back to the end it came from, so nobody stands in it all over again.
		local at = Vector3.new(fight.side * SWEEP_X, 0, SWEEP_Z[1])
		turnLight(fight, "Turn", TURN[level], at, at, events)
	end

	if not PlugRules.isLit(light) or light.mood == "Red" then
		table.clear(fight.seenFor)
		return
	end
	local middle = PlugRules.lightAt(light, clock)
	for _, body in bodies do
		local seen = fight.seenFor[body.id] or 0
		local isIn = not body.isHidden and flat(body.at, middle) <= light.radius
		seen = if isIn then seen + dt else math.max(0, seen - dt * 2)
		fight.seenFor[body.id] = seen
		if seen > PlugRules.GRACE + body.lag then
			table.clear(fight.seenFor)
			shut(fight, CLAMP, SEEN_COST)
			light.prey = body.id
			local at = Vector3.new(body.at.X, 0, body.at.Z)
			turnLight(fight, "Red", RED, middle, at, events)
			table.insert(events, { kind = "Spotted", id = body.id })
			table.insert(events, { kind = "Call", count = if fight.near >= 3 then 2 else 1 })
			return
		end
	end
end

function PlugRules.shootEye(fight: Fight, id: number, much: number, events: { Event }): boolean
	local light = fight.light
	if fight.plug ~= "EYES" or fight.isAsleep or light.mood == "Blind" or fight.clock < light.armoredTo then
		return false
	end
	light.hits += much
	if light.hits >= PlugRules.EYE_HITS - 0.01 then
		light.prey = id
		local at = PlugRules.lightAt(light, fight.clock)
		turnLight(fight, "Blind", PlugRules.BLIND, at, at, events)
	end
	return true
end

-- THE VOICE ----------------------------------------------------------------------------

local WORDS = { "one", "two", "three", "four" }
local SAYS = { "Cable %s. Pull it.", "It is number %s. Hurry.", "This is command. Take %s." }
local NOT_SAYS = { "Not %s. Leave it alone." }
PlugRules.LINES = {} :: { string } -- all of them, to be spoken ahead of time
for _, list in { SAYS, NOT_SAYS } do
	for _, text in list do
		for _, word in WORDS do
			table.insert(PlugRules.LINES, string.format(text, word))
		end
	end
end

function PlugRules.liveCable(fight: Fight): number
	for index, cable in fight.cables do
		if cable.state == "Live" then
			return index
		end
	end
	return 0
end

-- A new lie. "Pull it" is a wrong one, always. "Leave it" is the right one, always.
local function speak(fight: Fight, events: { Event })
	local random, level = fight.random, fight.level
	local live = PlugRules.liveCable(fight)
	local wrong: { number }, fresh: { number } = {}, {}
	for index, cable in fight.cables do
		if cable.state == "Dead" then
			table.insert(wrong, index)
			if not fight.said[index] then
				table.insert(fresh, index)
			end
		end
	end
	-- With only the right one left all it can do is warn of it.
	local isNot = #wrong == 0 or (fight.shouts > 0 and random:NextNumber() < NOTS[level])
	local pick = live
	if not isNot then
		-- The first two levels go through them all, so whoever listens can count.
		local list = if #fresh > 0 and (level <= 2 or random:NextNumber() < 0.6) then fresh else wrong
		pick = list[random:NextInteger(1, #list)]
		fight.said[pick] = true
	end
	fight.shouts += 1
	local list = if isNot then NOT_SAYS else SAYS
	local shout: Shout = {
		n = fight.shouts,
		text = string.format(list[random:NextInteger(1, #list)], WORDS[pick]),
		cable = pick,
		isNot = isNot,
		from = fight.clock,
		ends = fight.clock + TALK,
	}
	fight.shout = shout
	fight.nextAt = shout.ends + PAUSE[level]
	table.insert(events, { kind = "Shout", shout = shout })
end

local function stepVoice(fight: Fight, dt: number, bodies: { Body }, events: { Event })
	if not fight.isOpen then
		return
	end
	if fight.clock >= fight.nextAt then
		speak(fight, events)
	end
	if fight.clock >= fight.callAt then
		fight.callAt = fight.clock + PlugRules.CALLS[fight.level]
		table.insert(events, { kind = "Call", count = if fight.near >= 3 then 2 else 1 })
	end
	if PlugRules.isShut(fight) then
		return
	end
	for index, cable in fight.cables do
		local count, last = 0, 0
		for _, body in bodies do
			if body.holds == index then
				count += 1
				last = body.id
			end
		end
		if count == 0 then
			cable.work = math.max(0, cable.work - dt * 0.5)
			continue
		elseif cable.state == "Cut" or cable.state == "None" then
			continue
		end
		cable.work += dt * PlugRules.pace(count, fight.near) / PlugRules.CUT
		if cable.work < 1 then
			continue
		end
		if cable.state == "Live" then
			cable.state = "Cut"
			fight.linesCut += 1
			local dead: { Cable } = {}
			for _, other in fight.cables do
				if other.state == "Dead" then
					table.insert(dead, other)
				end
			end
			if fight.linesCut >= PlugRules.LINES_TO_CUT or #dead == 0 then
				fight.isOut = true
				table.insert(events, { kind = "Out", id = last })
				return
			end
			-- It jumps to another line, and starts all over again.
			dead[fight.random:NextInteger(1, #dead)].state = "Live"
			table.clear(fight.said)
			fight.shout = nil
			fight.shouts = 0
			fight.nextAt = fight.clock + 0.9
			table.insert(events, { kind = "Jumped", cable = index, id = last })
			return
		end
		cable.state = "Cut"
		shut(fight, SHAKEN, 0)
		table.insert(events, { kind = "Wrong", cable = index, id = last })
		table.insert(events, { kind = "Hit", id = last, damage = PlugRules.SHOCK, by = "Shock", way = Vector3.new(0, 0, -1) })
		table.insert(events, { kind = "Call", count = 1 })
	end
end

-- ALL OF IT ------------------------------------------------------------------------------

-- Everybody has walked away: it folds up, and what they did comes undone slowly.
local function rest(fight: Fight, events: { Event })
	fight.isAsleep = true
	fight.shout = nil
	for _, arm in fight.arms do
		if arm.mood ~= "Rest" then
			set(fight, arm, "Rest", BACK, events)
		end
	end
	fight.light.hits = 0
	table.insert(events, { kind = "Asleep" })
end

function PlugRules.step(fight: Fight, dt: number, bodies: { Body }): { Event }
	local events: { Event } = {}
	if fight.isOut then
		return events
	end
	fight.clock += dt
	local holders, near, last = 0, 0, 0
	local isAnyoneThere = false
	for _, body in bodies do
		if body.holds == "Plug" then
			holders += 1
			last = body.id
		end
		local away = flat(body.at, Vector3.zero)
		isAnyoneThere = isAnyoneThere or away <= PlugRules.NEAR or body.holds ~= nil
		near += if away <= PlugRules.COVER_REACH then 1 else 0
	end
	fight.near = near
	fight.isCrewed = near >= 2
	fight.awayFor = if isAnyoneThere then 0 else fight.awayFor + dt
	fight.quietFor = if holders > 0 then 0 else fight.quietFor + dt
	if fight.quietFor > PlugRules.LEAK_AFTER and not fight.isOpen then
		fight.work = math.max(0, fight.work - PlugRules.LEAK * dt)
	end
	if fight.isAsleep then
		if holders == 0 then
			-- The cables lie open: it wakes as soon as somebody comes back to them.
			if not (fight.isOpen and isAnyoneThere) then
				return events
			end
		end
		fight.isAsleep = false
		fight.awayFor = 0
		fight.nextAt = fight.clock + 1.1
		fight.callAt = if fight.isOpen then fight.clock + PlugRules.CALLS[fight.level] else math.huge
		fight.heldFor = 0
		turnLight(fight, "Turn", 0.7, fight.light.b, fight.light.b, events)
		table.insert(events, { kind = "Awake" })
	elseif fight.awayFor > PlugRules.SLEEP then
		rest(fight, events)
		return events
	end

	if holders > 0 and not PlugRules.isShut(fight) and not fight.isOpen then
		fight.work += dt * PlugRules.pace(holders, near) / PlugRules.SECONDS[fight.plug]
		if fight.work >= 1 then
			fight.work = 1
			if fight.plug == "VOICE" then
				fight.isOpen = true
				fight.nextAt = fight.clock + 0.5
				fight.callAt = fight.clock + PlugRules.CALLS[fight.level]
				table.insert(events, { kind = "Open" })
			else
				fight.isOut = true
				table.insert(events, { kind = "Out", id = last })
				return events
			end
		end
	end
	if fight.plug == "HANDS" then
		stepArms(fight, bodies, events)
	elseif fight.plug == "EYES" then
		stepLight(fight, dt, bodies, events)
	else
		stepVoice(fight, dt, bodies, events)
	end
	return events
end

return PlugRules
