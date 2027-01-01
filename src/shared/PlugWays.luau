--!strict
-- The seven ways to get a plug out of its box, as rules only (docs/PLUG_FIGHTS.md).
-- None of them is a button held down. Once a way is done the box is open, and the plug
-- is taken with one press.
--
--   Bolts      they light up one after another: shoot them in that order
--   Tow        a hook on a rope. Run it to the car, and drive off hard enough
--   Crossfire  only the shot of one of its own drones gets through that door. Stand before
--              it, let one take aim, and step aside
--   Liar       four cables, and a voice that says which to cut. Every word is a lie. The
--              live one is only lit while it talks
--   Arms       two machine arms. They can be hurt only while they strike. Both have to
--              hang at the same time
--   Light      switches round about, all to be pressed, and a light that must not see it
--   Battery    the lock is dead. Of the batteries lying about most are flat. Carry a
--              full one over, slowly, with no hands for a gun
--
-- server/PlugBoxes.luau feeds this who stands where and builds what is in `gear`.
-- client/PlugFx.luau shows `view`. tools/simulate_plugs.luau plays it. All places are in
-- the box's own space: it stands at 0, its door looks to -Z, and the ground is 0. No
-- `game` in here.

export type Body = {
	id: number,
	at: Vector3, -- the middle of the body, 3 over the ground
	lag: number, -- how late their screen is, in seconds
	isHidden: boolean, -- something solid is between them and the lamp on the box
}
export type Car = { at: Vector3, speed: Vector3 }
export type Now = { bodies: { Body }, car: Car?, guards: number } -- in the air or on their way
export type Event =
	{ kind: "Hit", id: number, damage: number, way: Vector3 }
	| { kind: "Call", count: number } -- guards
	| { kind: "Show" } -- `view` has something new
	| { kind: "Voice", text: string, seconds: number } -- EON says it
	| { kind: "Tell", what: string } -- and command that (PlugNames.SAY)
	| { kind: "Sound", name: string, at: Vector3 }
	| { kind: "Drop" } -- whoever carries something no longer does
	| { kind: "Free" }
-- Something to build, once, as the box unfolds. `isOn` says when it can be used.
export type Gear = { key: string, kind: "Shoot" | "Press", at: Vector3, words: string? }

export type Arm = {
	name: "Low" | "High",
	mood: "Rest" | "Tell" | "Swing" | "Limp",
	from: number,
	ends: number,
	target: number?,
	spot: Vector3,
	isSet: boolean, -- the spot no longer changes
	hits: number,
	done: { [number]: boolean }, -- who this swing has been judged for
	clear: { [number]: boolean }, -- and who was seen off the ground, or out from under
}
export type Light = { mood: "Sweep" | "Turn" | "Look" | "Stare" | "Red" | "Blind", from: number, ends: number, a: Vector3, b: Vector3, radius: number }

export type Fight = {
	way: string,
	level: number,
	crew: number,
	room: number,
	random: Random,
	clock: number,
	isFree: boolean,
	callAt: number,
	-- Bolts
	order: { number },
	got: number,
	round: number,
	phase: string,
	from: number,
	ends: number,
	-- Tow
	holder: number?, -- who has the hook, or the battery
	isHooked: boolean,
	rope: number,
	best: number, -- the car's speed away from the box, just now
	isTight: boolean,
	done: number, -- pulls, shots, lines or batteries so far
	need: number,
	-- Liar
	cables: { string }, -- "Live", "Dead" or "Cut"
	talksTo: number,
	shoutAt: number,
	said: { [number]: boolean },
	shutTo: number,
	-- Arms
	arms: { Arm },
	nextAt: number,
	lastArm: string?,
	sameArm: number,
	-- Light
	light: Light,
	pressed: { [number]: number }, -- when
	lastPressed: number?,
	seenFor: { [number]: number },
	side: number,
	eyeHits: number,
	armoredTo: number,
	lookFor: Vector3?,
	switches: { Vector3 },
	-- Battery
	batteries: { { at: Vector3, isFull: boolean, isGone: boolean } },
	held: number?,
	slotTo: number, -- its slot is shut until then
	told: { [string]: boolean },
	-- All of them
	actedAt: number, -- when somebody last did something about it
	tried: number, -- seconds of that. Standing by does not wear a lock out
	nagAt: number,
	isSettling: boolean, -- Light: no power on the switches until it has looked
	more: any, -- what the ways of PlugMore.luau keep
}

local CrewScale = require(script.Parent.CrewScale)
local PlugMore = require(script.Parent.PlugMore)

local PlugWays = {}

PlugWays.ALL = { "Bolts", "Tow", "Crossfire", "Liar", "Arms", "Light", "Battery" }

-- What a place must have for it: studs of open ground before the door, a car, open sky.
-- `isQuiet`: it can be done without a shot.
PlugWays.NEEDS = {
	Bolts = { room = 5 },
	Tow = { room = 14, hasCar = true },
	Crossfire = { room = 10, hasSky = true },
	Liar = { room = 6, isQuiet = true },
	Arms = { room = 11 },
	Light = { room = 9, isQuiet = true },
	Battery = { room = 7, isQuiet = true },
} :: { [string]: { room: number, hasCar: boolean?, hasSky: boolean?, isQuiet: boolean? } }

-- And those of PlugMore.luau.
for _, name in PlugMore.ALL do
	table.insert(PlugWays.ALL, name)
	PlugWays.NEEDS[name] = PlugMore.NEEDS[name]
end

function PlugWays.fits(way: string, room: number, site: { hasCar: boolean, hasSky: boolean, isQuiet: boolean }): boolean
	local needs = PlugWays.NEEDS[way]
	return room >= needs.room and (site.hasCar or not needs.hasCar) and (site.hasSky or not needs.hasSky) and (needs.isQuiet == true or not site.isQuiet)
end

-- NUMBERS. Everything there is to tune, by level from 1 to 5 -----------------------------

PlugWays.BOX = Vector3.new(4.6, 7.2, 3.2)
local FRONT = -PlugWays.BOX.Z / 2
PlugWays.PLUG = Vector3.new(0, 3.6, FRONT + 0.5)
PlugWays.TAKE_REACH = 8
PlugWays.SOFTER_AFTER, PlugWays.SOFTER_AGAIN = 40, 65 -- seconds, and it is a level easier
PlugWays.BURNS_OUT = 100 -- and then EON loses the lock by itself
-- Those three count only while somebody is at it. Whoever waits it out waits this long.
PlugWays.BURNS_OUT_IDLE = 300
local STILL_AT_IT, NAG = 14, 20 -- seconds since anybody did something, and it sends for a guard

PlugWays.BOLTS = { 3, 4, 4, 5, 5 }
PlugWays.BOLT_ROUNDS = { 1, 1, 2, 2, 2 }
PlugWays.BEAT = { 0.75, 0.65, 0.56, 0.48, 0.42 }
local WINDOW = { 7, 6.2, 5.5, 5, 4.5 } -- seconds to shoot them all
local BOLT_SHOCK, BOLT_SHOCK_REACH = 8, 9
PlugWays.BOLT_AT = { Vector3.new(-1.3, 5.7, FRONT - 0.2), Vector3.new(1.3, 5.7, FRONT - 0.2), Vector3.new(-1.3, 1.7, FRONT - 0.2), Vector3.new(1.3, 1.7, FRONT - 0.2), Vector3.new(0, 3.7, FRONT - 0.2) }

local YANKS = { 1, 2, 2, 3, 3 }
PlugWays.YANK = { 24, 28, 32, 36, 40 } -- studs a second. The car does 120
PlugWays.HOOK_REACH = 9 -- from the car
PlugWays.ROPE_LEAST, PlugWays.ROPE_MOST = 22, 52
PlugWays.HOOK_AT = Vector3.new(0, 3.4, FRONT - 0.5)

local SHOTS = { 1, 2, 2, 3, 3 }
local SHOT_PAST = 18 -- a shot goes on this far behind whoever it was for

PlugWays.LINES = { 2, 2, 3, 3, 4 } -- it jumps to another cable that often, less one
local TALK = 1.9
local PAUSE = { 1.3, 1.1, 0.9, 0.8, 0.7 }
local NOTS = { 0, 0.1, 0.18, 0.24, 0.3 } -- how often it warns of the right one
PlugWays.SHOCK = 22
local SPARES = 2.6 -- seconds until it has other lines up, after a wrong cut
PlugWays.CABLE_AT = { Vector3.new(5.6, 0, -2.6), Vector3.new(3.5, 0, -2.2), Vector3.new(-3.5, 0, -2.2), Vector3.new(-5.6, 0, -2.6), Vector3.new(7.7, 0, -3) }

local TELL = { 1.05, 0.92, 0.82, 0.74, 0.68 }
local SWEEP = { 0.85, 0.76, 0.69, 0.64, 0.6 }
local GAP = { 1.1, 0.8, 0.6, 0.5, 0.4 }
local DROP, FOLLOWS, BACK = 0.16, 0.22, 0.5 -- it looks away sooner than it did: at the hardest nobody had time to step aside
PlugWays.LOW_DAMAGE, PlugWays.HIGH_DAMAGE = 14, 20
PlugWays.LOW_REACH, PlugWays.HIGH_REACH = 10, 9
PlugWays.HIGH_RADIUS = 2.7
PlugWays.LOW_TALL = 1.3 -- feet over this are over the arm
PlugWays.ARM_HITS = { 4.5, 6, 7.5, 9, 10 } -- a bullet is 1, and the hub counts double
-- Times that, from one to twelve people: here they do all shoot at the same one.
PlugWays.ARM_TOUGH = { 1, 2, 3, 3.9, 4.8, 5.6, 6.4, 7.2, 8, 8.8, 9.5, 10.2 }
PlugWays.LIMP = { 12, 11.5, 11, 11, 11 }
PlugWays.LOW_ARM = Vector3.new(4.8, 0, -1)
PlugWays.HIGH_ARM = Vector3.new(0, 8.6, -0.6)

PlugWays.SWITCHES = { 2, 3, 3, 4, 4 }
local SPEED = { 10, 11.5, 13, 15, 17 }
local TURN = { 1.5, 1.2, 0.9, 0.7, 0.5 }
local DOUBLES = { 0, 0.2, 0.3, 0.4, 0.45 } -- how often it turns back half way
local LOOK, STARES = 1.05, 1.1
PlugWays.LIGHT, PlugWays.STARE = 3.5, 4
PlugWays.GRACE = 0.22 -- in the light this long is seen
local RED = 1.8
PlugWays.EYE_HITS = 4
PlugWays.BLIND = 3.2
local EYE_ARMOR = 6
PlugWays.LAMP_AT = Vector3.new(0, 9.2, -0.8)
local SWEEP_X, SWEEP_Z = 14, { -4.5, -13 }
PlugWays.SWITCH_AT = { Vector3.new(-7, 0, -6), Vector3.new(7, 0, -7), Vector3.new(0, 0, -13), Vector3.new(-11, 0, -12), Vector3.new(11, 0, -13), Vector3.new(-5, 0, -15), Vector3.new(6, 0, -12) }

PlugWays.BATTERIES = { 3, 4, 4, 5, 6 }
local FULL = { 1, 2, 2, 3, 3 }
local SLOT_SHUT = 2.5 -- seconds, after a flat one
PlugWays.SLOT_REACH = 5.5
PlugWays.SLOT_AT = Vector3.new(0, 1.6, FRONT - 0.3)
PlugWays.BATTERY_AT = { Vector3.new(-13, 0, -9), Vector3.new(13, 0, -10), Vector3.new(4, 0, -16), Vector3.new(-6, 0, -17), Vector3.new(-10, 0, -14), Vector3.new(11, 0, -15), Vector3.new(-9, 0, -5), Vector3.new(9, 0, -5.5) }

local CALLS = { 15, 13, 11, 10, 9 } -- seconds between two of its calls for a guard, where it calls
local FLAT = Vector3.new(1, 0, 1)
local FEET = 2.9 -- under the middle of a body

-- How far things stand off, where there is less room than in a yard.
local function spread(fight: Fight): number
	return math.clamp(fight.room / 16, 0.55, 1)
end

-- Out there, or nearer to the box if something stands there.
local function put(fight: Fight, at: Vector3, isClear: ((Vector3) -> boolean)?): Vector3
	for _, share in { 1, 0.85, 0.7, 0.55 } do
		local spot = at * spread(fight) * share
		if not isClear or isClear(spot) then
			return spot
		end
	end
	return at * spread(fight) * 0.55
end

-- Easier once they have been at it for long.
function PlugWays.level(fight: Fight): number
	local less = if fight.tried >= PlugWays.SOFTER_AGAIN then 2 elseif fight.tried >= PlugWays.SOFTER_AFTER then 1 else 0
	return math.max(1, fight.level - less)
end

-- So many more of something for a crew than for somebody alone.
local function more(crew: number, first: number, second: number): number
	return if crew >= second then 2 elseif crew >= first then 1 else 0
end

local function flat(a: Vector3, b: Vector3): number
	return ((a - b) * FLAT).Magnitude
end

local function bodyOf(bodies: { Body }, id: number?): Body?
	for _, body in bodies do
		if body.id == id then
			return body
		end
	end
	return nil
end

local function mix(random: Random, count: number): { number }
	local list = {}
	for index = 1, count do
		list[index] = index
	end
	for index = count, 2, -1 do
		local other = random:NextInteger(1, index)
		list[index], list[other] = list[other], list[index]
	end
	return list
end

local function free(fight: Fight, events: { Event })
	if not fight.isFree then
		fight.isFree = true
		table.insert(events, { kind = "Drop" })
		table.insert(events, { kind = "Show" })
		table.insert(events, { kind = "Free" })
	end
end

local function callGuard(fight: Fight, events: { Event })
	table.insert(events, { kind = "Call", count = 1 + more(fight.crew, 3, 7) })
end

local function newArm(name: "Low" | "High"): Arm
	return { name = name, mood = "Rest", from = 0, ends = 0, target = nil, spot = Vector3.zero, isSet = false, hits = 0, done = {}, clear = {} }
end

local KIT: PlugMore.Kit = { level = PlugWays.level, put = put, free = free, call = callGuard, more = more }

-- `isClear` says whether something can stand there. Without it everything can.
function PlugWays.new(way: string, level: number, crew: number, room: number, random: Random, isClear: ((Vector3) -> boolean)?): Fight
	local fight: Fight = {
		way = way,
		level = math.clamp(level, 1, 5),
		crew = crew,
		room = room,
		random = random,
		clock = 0,
		isFree = false,
		callAt = math.huge,
		order = {},
		got = 0,
		round = 1,
		phase = "",
		from = 0,
		ends = 0,
		holder = nil,
		isHooked = false,
		rope = 0,
		best = 0,
		isTight = false,
		done = 0,
		need = 1,
		cables = {},
		talksTo = 0,
		shoutAt = 1.2,
		said = {},
		shutTo = 0,
		arms = {},
		nextAt = 1.2,
		lastArm = nil,
		sameArm = 0,
		light = { mood = "Turn", from = 0, ends = 0.9, a = Vector3.zero, b = Vector3.zero, radius = PlugWays.LIGHT },
		pressed = {},
		lastPressed = nil,
		seenFor = {},
		side = if random:NextNumber() < 0.5 then 1 else -1,
		eyeHits = 0,
		armoredTo = 0,
		lookFor = nil,
		switches = {},
		batteries = {},
		held = nil,
		slotTo = 0,
		told = {},
		actedAt = 0,
		tried = 0,
		nagAt = NAG,
		isSettling = false,
		more = nil,
	}
	level = fight.level
	if way == "Bolts" then
		fight.phase = "Wait"
		fight.ends = 1
		fight.need = PlugWays.BOLT_ROUNDS[level] + more(crew, 5, 9)
		fight.order = mix(random, PlugWays.BOLTS[level])
		fight.callAt = if level >= 2 then 6 else math.huge
	elseif way == "Tow" then
		fight.need = YANKS[level] + more(crew, 6, 13)
	elseif way == "Crossfire" then
		fight.need = SHOTS[level] + more(crew, 5, 9)
		fight.callAt = 0.6
	elseif way == "Liar" then
		fight.need = PlugWays.LINES[level] + more(crew, 4, 13)
		-- On the first try alone there is one less to doubt.
		local count = if level <= 1 and crew <= 1 then 3 elseif level >= 4 or crew >= 4 then 5 else 4
		for index = 1, count do
			fight.cables[index] = "Dead"
		end
		fight.cables[random:NextInteger(1, count)] = "Live"
		fight.callAt = CALLS[level]
	elseif way == "Arms" then
		fight.arms = { newArm("Low"), newArm("High") }
	elseif way == "Light" then
		fight.need = PlugWays.SWITCHES[level] + more(crew, 4, 8)
		local at = Vector3.new(fight.side * SWEEP_X, 0, SWEEP_Z[1]) * spread(fight)
		fight.light.a, fight.light.b = at, at
		for index = 1, fight.need do
			fight.switches[index] = put(fight, PlugWays.SWITCH_AT[index], isClear)
		end
	elseif way == "Battery" then
		local count = PlugWays.BATTERIES[level] + more(crew, 3, 7)
		fight.need = FULL[level] + more(crew, 3, 7)
		local spots = mix(random, #PlugWays.BATTERY_AT)
		for index = 1, count do
			fight.batteries[index] = { at = put(fight, PlugWays.BATTERY_AT[spots[index]], isClear), isFull = index <= fight.need, isGone = false }
		end
	end
	local rules = PlugMore.of(way)
	if rules then
		fight.more = rules.new(fight, KIT, isClear)
		if not fight.more then
			-- Something stands in the way of all of it. This one fits anywhere.
			fight.way = "Breakers"
			fight.more = (PlugMore.of("Breakers") :: any).new(fight, KIT, isClear)
		end
	end
	return fight
end

-- What there is to build for it.
function PlugWays.gear(fight: Fight): { Gear }
	local rules = PlugMore.of(fight.way)
	if rules then
		return rules.gear(fight)
	end
	local list: { Gear } = {}
	if fight.way == "Bolts" then
		for index in fight.order do
			table.insert(list, { key = `Bolt{index}`, kind = "Shoot", at = PlugWays.BOLT_AT[index] })
		end
	elseif fight.way == "Tow" then
		table.insert(list, { key = "Hook", kind = "Press", at = PlugWays.HOOK_AT, words = "Take the hook" })
	elseif fight.way == "Liar" then
		for index in fight.cables do
			table.insert(list, { key = `Cable{index}`, kind = "Press", at = PlugWays.CABLE_AT[index], words = "Cut it" })
		end
	elseif fight.way == "Arms" then
		table.insert(list, { key = "Low", kind = "Shoot", at = PlugWays.LOW_ARM + Vector3.new(0, 1.5, 0) })
		table.insert(list, { key = "High", kind = "Shoot", at = PlugWays.HIGH_ARM })
	elseif fight.way == "Light" then
		table.insert(list, { key = "Eye", kind = "Shoot", at = PlugWays.LAMP_AT })
		for index = 1, fight.need do
			table.insert(list, { key = `Switch{index}`, kind = "Press", at = fight.switches[index], words = "Press it" })
		end
	elseif fight.way == "Battery" then
		for index, one in fight.batteries do
			table.insert(list, { key = `Battery{index}`, kind = "Press", at = one.at, words = "Pick it up" })
		end
	end
	return list
end

local function numberOf(key: string): number
	return tonumber(string.match(key, "%d+")) or 0
end

function PlugWays.isOn(fight: Fight, key: string): boolean
	if fight.isFree or fight.clock < fight.shutTo then
		return false
	end
	local rules = PlugMore.of(fight.way)
	if rules then
		return rules.isOn(fight, key)
	elseif key == "Hook" then
		return fight.holder == nil and not fight.isHooked
	elseif fight.way == "Liar" then
		local state = fight.cables[numberOf(key)]
		return state == "Live" or state == "Dead"
	elseif fight.way == "Light" then
		return key ~= "Eye" and not fight.isSettling and fight.pressed[numberOf(key)] == nil
	elseif fight.way == "Battery" then
		local one = fight.batteries[numberOf(key)]
		return fight.held == nil and one ~= nil and not one.isGone
	end
	return true
end

-- What every screen has to know. Times are on the fight's own clock.
function PlugWays.view(fight: Fight): { [string]: any }
	local function spot(at: Vector3): { number }
		return { math.round(at.X * 100) / 100, math.round(at.Y * 100) / 100, math.round(at.Z * 100) / 100 }
	end
	local function time(at: number): number
		return math.round(at * 100) / 100
	end
	local rules = PlugMore.of(fight.way)
	if fight.isFree then
		return {}
	elseif rules then
		return rules.view(fight)
	elseif fight.way == "Bolts" then
		return { phase = fight.phase, from = time(fight.from), ends = time(fight.ends), order = fight.order, got = fight.got, beat = PlugWays.BEAT[PlugWays.level(fight)] }
	elseif fight.way == "Tow" then
		return { holder = fight.holder, isHooked = fight.isHooked, done = fight.done, need = fight.need }
	elseif fight.way == "Crossfire" then
		return { done = fight.done, need = fight.need }
	elseif fight.way == "Liar" then
		return { cables = fight.cables, talksTo = time(fight.talksTo), isLoose = fight.level >= 2 }
	elseif fight.way == "Arms" then
		local arms = {}
		for index, arm in fight.arms do
			arms[index] = { name = arm.name, mood = arm.mood, from = time(arm.from), ends = time(arm.ends), at = spot(arm.spot), isSet = arm.isSet }
		end
		return { arms = arms }
	elseif fight.way == "Light" then
		local light = fight.light
		local down = {}
		for index = 1, fight.need do
			down[index] = fight.pressed[index] ~= nil
		end
		return { mood = light.mood, from = time(light.from), ends = time(light.ends), a = spot(light.a), b = spot(light.b), radius = light.radius, down = down, isOut = fight.isSettling }
	end
	local list = {}
	for index, one in fight.batteries do
		list[index] = { at = spot(one.at), bars = if one.isFull then 4 else (if fight.level >= 3 then 2 else 1) + (index % 2), isGone = one.isGone, isHeld = fight.held == index }
	end
	return { batteries = list, holder = fight.holder, done = fight.done, need = fight.need }
end

-- BOLTS -----------------------------------------------------------------------------------

local function turnBolts(fight: Fight, phase: string, seconds: number, events: { Event })
	fight.phase = phase
	fight.from, fight.ends = fight.clock, fight.clock + seconds
	table.insert(events, { kind = "Show" })
end

local function showBolts(fight: Fight, events: { Event })
	fight.got = 0
	turnBolts(fight, "Show", #fight.order * PlugWays.BEAT[PlugWays.level(fight)] + 0.3, events)
end

local function resetBolts(fight: Fight, events: { Event })
	-- The first two levels show the same order again, so it can be learned.
	if PlugWays.level(fight) >= 3 then
		fight.order = mix(fight.random, #fight.order)
	end
	fight.got = 0
	turnBolts(fight, "Wait", 0.9, events)
end

local function stepBolts(fight: Fight, events: { Event })
	if fight.clock < fight.ends then
		return
	elseif fight.phase == "Show" then
		turnBolts(fight, "Shoot", WINDOW[PlugWays.level(fight)], events)
	elseif fight.phase == "Shoot" then
		table.insert(events, { kind = "Sound", name = "LockShut", at = PlugWays.BOLT_AT[5] })
		resetBolts(fight, events)
	else
		showBolts(fight, events)
	end
end

local function shootBolt(fight: Fight, index: number, bodies: { Body }, events: { Event }): boolean
	if fight.phase ~= "Shoot" then
		return false
	end
	for got = 1, fight.got do
		if fight.order[got] == index then
			return false -- gone already
		end
	end
	if fight.order[fight.got + 1] == index then
		fight.got += 1
		table.insert(events, { kind = "Sound", name = "BoltOff", at = PlugWays.BOLT_AT[index] })
		if fight.got >= #fight.order then
			fight.done += 1
			if fight.done >= fight.need then
				free(fight, events)
				return true
			end
			fight.order = mix(fight.random, #fight.order)
			fight.got = 0
			turnBolts(fight, "Wait", 1, events)
		else
			table.insert(events, { kind = "Show" })
		end
		return true
	end
	-- The wrong one: it all shuts again, and bites whoever is close.
	table.insert(events, { kind = "Sound", name = "LockShut", at = PlugWays.BOLT_AT[index] })
	for _, body in bodies do
		if flat(body.at, Vector3.zero) <= BOLT_SHOCK_REACH then
			table.insert(events, { kind = "Hit", id = body.id, damage = BOLT_SHOCK, way = body.at * FLAT })
		end
	end
	resetBolts(fight, events)
	return true
end

-- THE ROPE --------------------------------------------------------------------------------------

local function tellOnce(fight: Fight, what: string, events: { Event })
	if not fight.told[what] then
		fight.told[what] = true
		table.insert(events, { kind = "Tell", what = what })
	end
end

local function stepTow(fight: Fight, dt: number, now: Now, events: { Event })
	local car = now.car
	if fight.holder then
		local body = bodyOf(now.bodies, fight.holder)
		if not body or flat(body.at, Vector3.zero) > PlugWays.ROPE_MOST + 6 then
			fight.holder = nil
			table.insert(events, { kind = "Drop" })
			table.insert(events, { kind = "Show" })
		elseif car and flat(body.at, car.at) <= PlugWays.HOOK_REACH then
			local far = flat(car.at, Vector3.zero)
			if far > PlugWays.ROPE_MOST - 6 then
				tellOnce(fight, "closer", events)
			else
				fight.holder = nil
				fight.isHooked = true
				fight.isTight = false
				fight.best = 0
				fight.rope = math.clamp(far + 8, PlugWays.ROPE_LEAST, PlugWays.ROPE_MOST)
				table.insert(events, { kind = "Drop" })
				table.insert(events, { kind = "Sound", name = "HookOn", at = car.at })
				table.insert(events, { kind = "Show" })
			end
		end
	end
	if not fight.isHooked then
		return
	elseif not car then
		fight.isHooked = false
		table.insert(events, { kind = "Show" })
		return
	end
	local far = flat(car.at, Vector3.zero)
	local out = if far > 0.1 then (car.speed * FLAT):Dot((car.at * FLAT).Unit) else 0
	-- The rope itself stops the car, so what counts is how fast it was just before.
	fight.best = math.max(out, fight.best - 60 * dt)
	if far >= fight.rope - 0.6 then
		if fight.isTight then
			return
		end
		fight.isTight = true
		if fight.best >= PlugWays.YANK[PlugWays.level(fight)] then
			fight.done += 1
			table.insert(events, { kind = "Sound", name = if fight.done >= fight.need then "DoorTear" else "DoorBend", at = PlugWays.HOOK_AT })
			table.insert(events, { kind = "Show" })
			if fight.done >= fight.need then
				free(fight, events)
			end
		elseif fight.best > 5 then
			table.insert(events, { kind = "Sound", name = "RopeTight", at = PlugWays.HOOK_AT })
			tellOnce(fight, "faster", events)
		end
	elseif far < fight.rope - 4 then
		fight.isTight = false
	end
end

-- ITS OWN SHOTS -----------------------------------------------------------------------------------

-- A guard has fired from there at that spot. True if it went on into the door.
function PlugWays.guardShot(fight: Fight, from: Vector3, to: Vector3, events: { Event }): boolean
	if fight.way ~= "Crossfire" or fight.isFree then
		return false
	end
	local way = to - from
	if way.Magnitude < 0.1 or way.Z <= 0 or from.Z >= FRONT then
		return false
	end
	local share = (FRONT - from.Z) / way.Z
	local at = from + way * share
	local half = PlugWays.BOX.X / 2 + 0.7
	if (at - to):Dot(way.Unit) > SHOT_PAST or math.abs(at.X) > half or at.Y < -1.2 or at.Y > PlugWays.BOX.Y + 0.6 then
		return false
	end
	fight.done += 1
	table.insert(events, { kind = "Sound", name = if fight.done >= fight.need then "DoorTear" else "DoorBend", at = Vector3.new(at.X, math.clamp(at.Y, 0.6, PlugWays.BOX.Y), FRONT) })
	table.insert(events, { kind = "Show" })
	if fight.done >= fight.need then
		free(fight, events)
	end
	return true
end

local function stepCrossfire(fight: Fight, now: Now, events: { Event })
	-- There has to be one up there to do it.
	if now.guards == 0 and fight.clock >= fight.callAt then
		fight.callAt = fight.clock + 4
		callGuard(fight, events)
	end
end

-- THE LIAR ------------------------------------------------------------------------------------------

local WORDS = { "one", "two", "three", "four", "five" }
local SAYS = { "Cable %s. Cut it.", "It is number %s. Hurry.", "This is command. Cut %s." }
local NOT_SAYS = { "Not %s. Leave it alone." }
PlugWays.SPOKEN = {} :: { string } -- all of them, to be spoken ahead of time
for _, list in { SAYS, NOT_SAYS } do
	for _, text in list do
		for _, word in WORDS do
			table.insert(PlugWays.SPOKEN, string.format(text, word))
		end
	end
end

function PlugWays.liveCable(fight: Fight): number
	return table.find(fight.cables, "Live") or 0
end

-- A new lie. "Cut it" is a wrong one, always. "Leave it" is the right one, always.
local function speak(fight: Fight, events: { Event })
	local random, level = fight.random, PlugWays.level(fight)
	local wrong: { number }, fresh: { number } = {}, {}
	for index, state in fight.cables do
		if state == "Dead" then
			table.insert(wrong, index)
			if not fight.said[index] then
				table.insert(fresh, index)
			end
		end
	end
	-- With only the right one left all it can do is warn of it.
	local isNot = #wrong == 0 or random:NextNumber() < NOTS[level]
	local pick = PlugWays.liveCable(fight)
	if not isNot then
		-- The first two levels go through them all, so whoever listens can count.
		local list = if #fresh > 0 and (level <= 2 or random:NextNumber() < 0.6) then fresh else wrong
		pick = list[random:NextInteger(1, #list)]
		fight.said[pick] = true
	end
	local list = if isNot then NOT_SAYS else SAYS
	fight.talksTo = fight.clock + TALK
	fight.shoutAt = fight.talksTo + PAUSE[level]
	table.insert(events, { kind = "Voice", text = string.format(list[random:NextInteger(1, #list)], WORDS[pick]), seconds = TALK })
	table.insert(events, { kind = "Show" })
end

local function stepLiar(fight: Fight, events: { Event })
	if fight.clock >= fight.shoutAt then
		speak(fight, events)
	end
	if fight.clock >= fight.callAt then
		fight.callAt = fight.clock + CALLS[PlugWays.level(fight)]
		callGuard(fight, events)
	end
end

local function cut(fight: Fight, id: number, index: number, events: { Event })
	local state = fight.cables[index]
	if state == "Live" then
		fight.cables[index] = "Cut"
		fight.done += 1
		table.insert(events, { kind = "Sound", name = "CableCut", at = PlugWays.CABLE_AT[index] })
		local dead: { number } = {}
		for other, how in fight.cables do
			if how == "Dead" then
				table.insert(dead, other)
			end
		end
		if fight.done >= fight.need or #dead == 0 then
			free(fight, events)
			return
		end
		-- It jumps to another line, and starts all over again.
		fight.cables[dead[fight.random:NextInteger(1, #dead)]] = "Live"
		table.clear(fight.said)
		fight.talksTo = 0
		fight.shoutAt = fight.clock + 0.9
		table.insert(events, { kind = "Show" })
	elseif state == "Dead" then
		-- It bites, and puts everything on its spare lines. Cutting one after the other
		-- until it opens does not get anybody anywhere.
		local live = fight.random:NextInteger(1, #fight.cables)
		for other in fight.cables do
			fight.cables[other] = if other == live then "Live" else "Dead"
		end
		fight.done = 0
		fight.shutTo = fight.clock + SPARES
		table.clear(fight.said)
		fight.talksTo = 0
		fight.shoutAt = fight.shutTo + 0.3
		table.insert(events, { kind = "Sound", name = "LockShut", at = PlugWays.CABLE_AT[index] })
		table.insert(events, { kind = "Hit", id = id, damage = PlugWays.SHOCK, way = Vector3.new(0, 0, -1) })
		callGuard(fight, events)
		table.insert(events, { kind = "Show" })
	end
end

-- THE ARMS -----------------------------------------------------------------------------

-- Which way the low arm points at this share of its swing, in radians from straight
-- ahead, and when it goes by somebody there. It comes round from outside, past the door.
local FIRST, LAST = math.rad(75), math.rad(-86)
function PlugWays.sweepAngle(share: number): number
	return FIRST + (LAST - FIRST) * math.clamp(share, 0, 1)
end

local function angleOf(at: Vector3): number
	local way = at - PlugWays.LOW_ARM
	return math.atan2(way.X, -way.Z)
end

function PlugWays.passes(at: Vector3): number
	return math.clamp((angleOf(at) - FIRST) / (LAST - FIRST), 0, 1)
end

function PlugWays.inReach(name: string, at: Vector3): boolean
	if at.Z > -0.5 then
		return false
	elseif name == "Low" then
		return flat(at, PlugWays.LOW_ARM) <= PlugWays.LOW_REACH + 0.6
	end
	return flat(at, PlugWays.HIGH_ARM) <= PlugWays.HIGH_REACH + 1
end

-- Where the high arm can come down: in its reach, and not on the box.
local function under(at: Vector3): Vector3
	local way = (at - PlugWays.HIGH_ARM) * FLAT
	if way.Magnitude > PlugWays.HIGH_REACH then
		way = way.Unit * PlugWays.HIGH_REACH
	end
	local spot = PlugWays.HIGH_ARM * FLAT + way
	return Vector3.new(spot.X, 0, math.min(spot.Z, -3.4))
end

local function set(fight: Fight, arm: Arm, mood: "Rest" | "Tell" | "Swing" | "Limp", seconds: number, events: { Event })
	arm.mood = mood
	arm.from, arm.ends = fight.clock, fight.clock + seconds
	table.insert(events, { kind = "Show" })
end

local function stepArm(fight: Fight, arm: Arm, bodies: { Body }, events: { Event })
	local level, clock = PlugWays.level(fight), fight.clock
	if arm.mood == "Tell" then
		if arm.name == "High" and not arm.isSet then
			local prey = bodyOf(bodies, arm.target)
			if prey then
				arm.spot = under(prey.at)
			end
			if clock >= arm.from + (arm.ends - arm.from) * FOLLOWS then
				arm.isSet = true
			end
			table.insert(events, { kind = "Show" })
		end
		if clock >= arm.ends then
			table.clear(arm.done)
			table.clear(arm.clear)
			set(fight, arm, "Swing", if arm.name == "Low" then SWEEP[level] else DROP, events)
		end
	elseif arm.mood == "Swing" then
		for _, body in bodies do
			if arm.done[body.id] then
				continue
			end
			-- When it is there, and a moment on each side of that, so that nobody on a
			-- slow line is hit by what they have jumped on their own screen.
			local at = if arm.name == "Low" then arm.from + PlugWays.passes(body.at) * (arm.ends - arm.from) else arm.ends
			local slack = if arm.name == "Low" then 0.09 else 0.03
			if clock < at - slack then
				continue
			end
			if if arm.name == "Low"
				then body.at.Y - FEET > PlugWays.LOW_TALL or not PlugWays.inReach("Low", body.at)
				else flat(body.at, arm.spot) > PlugWays.HIGH_RADIUS + 0.4
			then
				arm.clear[body.id] = true
			end
			if clock >= at + slack + body.lag then
				arm.done[body.id] = true
				if not arm.clear[body.id] then
					local way = if arm.name == "Low" then Vector3.new(-0.6, 0, -1).Unit else (body.at - arm.spot) * FLAT
					table.insert(events, { kind = "Hit", id = body.id, damage = if arm.name == "Low" then PlugWays.LOW_DAMAGE else PlugWays.HIGH_DAMAGE, way = way })
				end
			end
		end
		if clock >= arm.ends + 0.35 then
			set(fight, arm, "Rest", BACK, events)
		end
	elseif arm.mood == "Limp" and clock >= arm.ends then
		arm.hits = 0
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
	local level, isCrewed = PlugWays.level(fight), #bodies >= 2
	local ready: { Arm } = {}
	local prey: { [string]: Body } = {}
	for _, arm in fight.arms do
		if arm.mood ~= "Rest" or fight.clock < arm.ends then
			if arm.mood ~= "Limp" and not isCrewed then
				return -- alone there is never more than one at a time
			end
			continue
		end
		for _, body in bodies do
			if PlugWays.inReach(arm.name, body.at) and (not prey[arm.name] or fight.random:NextNumber() < 0.5) then
				prey[arm.name] = body
			end
		end
		if prey[arm.name] then
			table.insert(ready, arm)
		end
	end
	if #ready == 0 then
		fight.nextAt = fight.clock + 0.2
		return
	end
	local arm = ready[fight.random:NextInteger(1, #ready)]
	-- Not the same one for ever.
	if #ready > 1 and arm.name == fight.lastArm and fight.sameArm >= 2 then
		arm = if ready[1] == arm then ready[2] else ready[1]
	end
	fight.sameArm = if arm.name == fight.lastArm then fight.sameArm + 1 else 1
	fight.lastArm = arm.name
	arm.target = prey[arm.name].id
	arm.spot = under(prey[arm.name].at)
	arm.isSet = arm.name == "Low"
	set(fight, arm, "Tell", TELL[level], events)
	local swing = if arm.name == "Low" then SWEEP[level] else DROP
	-- With more of them the other one starts while this one swings.
	fight.nextAt = fight.clock + TELL[level] + (if isCrewed then 0.4 else swing + 0.35) + GAP[level] * (if isCrewed then 0.7 else 1)
end

local function shootArm(fight: Fight, name: string, much: number, events: { Event }): boolean
	for _, arm in fight.arms do
		-- Folded up it is all steel.
		if arm.name == name and (arm.mood == "Tell" or arm.mood == "Swing") then
			local level = PlugWays.level(fight)
			arm.hits += much
			if arm.hits >= PlugWays.ARM_HITS[level] * CrewScale.pick(PlugWays.ARM_TOUGH, fight.crew) - 0.01 then
				table.insert(events, { kind = "Sound", name = "ArmLimp", at = if name == "Low" then PlugWays.LOW_ARM else PlugWays.HIGH_ARM })
				set(fight, arm, "Limp", PlugWays.LIMP[level], events)
				if fight.arms[1].mood == "Limp" and fight.arms[2].mood == "Limp" then
					free(fight, events)
				end
			end
			return true
		end
	end
	return false
end

-- THE LIGHT ----------------------------------------------------------------------------

function PlugWays.lightAt(light: Light, clock: number): Vector3
	local long = light.ends - light.from
	return light.a:Lerp(light.b, if long <= 0 then 1 else math.clamp((clock - light.from) / long, 0, 1))
end

function PlugWays.isLit(light: Light): boolean
	return light.mood ~= "Look" and light.mood ~= "Blind"
end

local function turnLight(fight: Fight, mood: "Sweep" | "Turn" | "Look" | "Stare" | "Red" | "Blind", seconds: number, a: Vector3, b: Vector3, events: { Event })
	local light = fight.light
	light.mood = mood
	light.from, light.ends = fight.clock, fight.clock + seconds
	light.a, light.b = a, b
	light.radius = if mood == "Stare" or mood == "Red" then PlugWays.STARE else PlugWays.LIGHT
	table.insert(events, { kind = "Show" })
end

-- From the side it is on, over the ground before the box to the other one.
local function sweep(fight: Fight, events: { Event })
	local light, level, k = fight.light, PlugWays.level(fight), spread(fight)
	local a = light.b
	local goal = -fight.side * SWEEP_X * k
	-- Half way, and back again.
	if fight.random:NextNumber() < DOUBLES[level] then
		goal = -fight.side * fight.random:NextNumber(4, 7) * k
	else
		fight.side = -fight.side
	end
	local z = fight.random:NextNumber(SWEEP_Z[2], SWEEP_Z[1]) * k
	-- It goes over one of the switches that are left, so that is no place to wait.
	local left: { Vector3 } = {}
	for index, at in fight.switches do
		if fight.pressed[index] == nil and (at.X - a.X) * (goal - a.X) > 0 and math.abs(at.X - a.X) > 2 then
			table.insert(left, at)
		end
	end
	if #left > 0 then
		local at = left[fight.random:NextInteger(1, #left)]
		z = math.clamp(a.Z + (at.Z - a.Z) * (goal - a.X) / (at.X - a.X), -19 * k, -3)
	end
	local b = Vector3.new(goal, 0, z)
	turnLight(fight, "Sweep", math.max(0.3, (b - a).Magnitude / SPEED[level]), a, b, events)
end

local function stepLight(fight: Fight, dt: number, bodies: { Body }, events: { Event })
	local light, level, clock = fight.light, PlugWays.level(fight), fight.clock
	local prey = fight.lookFor
	-- Power comes back to the switches once the light has gone over them.
	if fight.isSettling and not prey and light.mood == "Sweep" and clock >= light.from + (light.ends - light.from) * 0.6 then
		fight.isSettling = false
	end
	if prey and (light.mood == "Sweep" or light.mood == "Turn") then
		-- A switch went down. The light goes out: that is the warning.
		fight.lookFor = nil
		turnLight(fight, "Look", LOOK, PlugWays.lightAt(light, clock), prey, events)
	elseif clock >= light.ends then
		if light.mood == "Sweep" then
			turnLight(fight, "Turn", TURN[level], light.b, light.b, events)
		elseif light.mood == "Turn" then
			sweep(fight, events)
		elseif light.mood == "Look" then
			turnLight(fight, "Stare", STARES, light.b, light.b, events)
		else
			if light.mood == "Blind" then
				fight.eyeHits = 0
				fight.armoredTo = clock + EYE_ARMOR
			end
			-- Back to the side it came from, so nobody stands in it all over again.
			local at = Vector3.new(fight.side * SWEEP_X, 0, SWEEP_Z[1]) * spread(fight)
			turnLight(fight, "Turn", TURN[level], at, at, events)
		end
	end
	if not PlugWays.isLit(light) or light.mood == "Red" then
		table.clear(fight.seenFor)
		return
	end
	local middle = PlugWays.lightAt(light, clock)
	for _, body in bodies do
		local seen = fight.seenFor[body.id] or 0
		local isIn = not body.isHidden and flat(body.at, middle) <= light.radius
		seen = if isIn then seen + dt else math.max(0, seen - dt * 2)
		fight.seenFor[body.id] = seen
		if seen > PlugWays.GRACE + body.lag then
			table.clear(fight.seenFor)
			-- The last switch pops out again.
			if fight.lastPressed then
				fight.pressed[fight.lastPressed] = nil
				fight.lastPressed = nil
			end
			fight.lookFor = nil
			fight.isSettling = true
			turnLight(fight, "Red", RED, middle, body.at * FLAT, events)
			callGuard(fight, events)
			return
		end
	end
end

local function pressSwitch(fight: Fight, index: number, events: { Event })
	fight.pressed[index] = fight.clock
	fight.lastPressed = index
	table.insert(events, { kind = "Sound", name = "SwitchDown", at = fight.switches[index] })
	local count = 0
	for _ in fight.pressed do
		count += 1
	end
	if count >= fight.need then
		free(fight, events)
		return
	end
	fight.lookFor = fight.switches[index]
	fight.isSettling = true -- one at a time, however many they are
	table.insert(events, { kind = "Show" })
end

local function shootEye(fight: Fight, much: number, events: { Event }): boolean
	local light = fight.light
	if light.mood == "Blind" or fight.clock < fight.armoredTo then
		return false
	end
	fight.eyeHits += much
	if fight.eyeHits >= PlugWays.EYE_HITS - 0.01 then
		local at = PlugWays.lightAt(light, fight.clock)
		turnLight(fight, "Blind", PlugWays.BLIND, at, at, events)
	end
	return true
end

-- THE BATTERIES -------------------------------------------------------------------------------

function PlugWays.drop(fight: Fight, at: Vector3?, events: { Event })
	if fight.way == "Tow" and fight.holder then
		fight.holder = nil
		table.insert(events, { kind = "Show" })
	elseif fight.way == "Battery" and fight.held then
		local one = fight.batteries[fight.held]
		if at and one then
			one.at = at * FLAT
		end
		fight.held, fight.holder = nil, nil
		table.insert(events, { kind = "Show" })
	end
end

local function stepBattery(fight: Fight, bodies: { Body }, events: { Event })
	local held = fight.held
	if not held then
		return
	end
	local one, body = fight.batteries[held], bodyOf(bodies, fight.holder)
	if not body then
		fight.held, fight.holder = nil, nil
		table.insert(events, { kind = "Drop" })
		table.insert(events, { kind = "Show" })
		return
	end
	one.at = body.at * FLAT
	if flat(body.at, PlugWays.SLOT_AT) > PlugWays.SLOT_REACH or body.at.Z > FRONT or fight.clock < fight.slotTo then
		return
	end
	-- Into the slot.
	one.isGone = true
	fight.held, fight.holder = nil, nil
	table.insert(events, { kind = "Drop" })
	if one.isFull then
		fight.done += 1
		table.insert(events, { kind = "Sound", name = "BatteryIn", at = PlugWays.SLOT_AT })
		if fight.done >= fight.need then
			free(fight, events)
			return
		end
	else
		fight.slotTo = fight.clock + SLOT_SHUT
		table.insert(events, { kind = "Sound", name = "LockShut", at = PlugWays.SLOT_AT })
		table.insert(events, { kind = "Hit", id = body.id, damage = PlugWays.SHOCK, way = Vector3.new(0, 0, -1) })
		callGuard(fight, events)
	end
	table.insert(events, { kind = "Show" })
end

-- WHAT THE CREW DOES ------------------------------------------------------------------------------

-- Somebody has pressed that. `isFull`: they have no hand free.
function PlugWays.press(fight: Fight, id: number, key: string, events: { Event }): boolean
	if not PlugWays.isOn(fight, key) then
		return false
	end
	fight.actedAt = fight.clock
	local rules = PlugMore.of(fight.way)
	if rules and rules.press then
		rules.press(fight, KIT, id, key, events)
	elseif fight.way == "Tow" then
		fight.holder = id
		table.insert(events, { kind = "Sound", name = "HookOn", at = PlugWays.HOOK_AT })
		table.insert(events, { kind = "Show" })
		if fight.callAt == math.huge then
			fight.callAt = fight.clock + 1
		end
	elseif fight.way == "Liar" then
		cut(fight, id, numberOf(key), events)
	elseif fight.way == "Light" then
		pressSwitch(fight, numberOf(key), events)
	elseif fight.way == "Battery" then
		fight.held, fight.holder = numberOf(key), id
		table.insert(events, { kind = "Show" })
		if not fight.told[key] then
			fight.told[key] = true
			callGuard(fight, events)
		end
	else
		return false
	end
	return true
end

-- Somebody has shot that. True if it did something. `from`: where they stand, `id`: who.
function PlugWays.shoot(fight: Fight, key: string, much: number, bodies: { Body }, events: { Event }, from: Vector3?, id: number?): boolean
	if fight.isFree then
		return false
	end
	fight.actedAt = fight.clock
	local rules = PlugMore.of(fight.way)
	if rules then
		return rules.shoot ~= nil and rules.shoot(fight, KIT, much, from, id, events)
	elseif fight.way == "Bolts" then
		return shootBolt(fight, numberOf(key), bodies, events)
	elseif fight.way == "Arms" then
		return shootArm(fight, key, much, events)
	elseif fight.way == "Light" and key == "Eye" then
		return shootEye(fight, much, events)
	end
	return false
end

local function standsBefore(bodies: { Body }): boolean
	for _, body in bodies do
		if math.abs(body.at.X) < 3.5 and body.at.Z < FRONT and body.at.Z > -16 then
			return true
		end
	end
	return false
end

function PlugWays.step(fight: Fight, dt: number, now: Now): { Event }
	local events: { Event } = {}
	if fight.isFree then
		return events
	end
	fight.clock += dt
	if fight.isHooked or fight.held or (fight.way == "Crossfire" and now.guards > 0 and standsBefore(now.bodies)) then
		fight.actedAt = fight.clock
	end
	if fight.clock - fight.actedAt < STILL_AT_IT then
		fight.tried += dt
		fight.nagAt = fight.actedAt + NAG
	elseif fight.clock >= fight.nagAt and fight.clock < PlugWays.BURNS_OUT_IDLE then
		fight.nagAt = fight.clock + NAG
		if not PlugWays.NEEDS[fight.way].isQuiet and fight.way ~= "Crossfire" then
			callGuard(fight, events)
		end
	end
	local rules = PlugMore.of(fight.way)
	if fight.tried >= PlugWays.BURNS_OUT or fight.clock >= PlugWays.BURNS_OUT_IDLE then
		table.insert(events, { kind = "Tell", what = "burnt" })
		free(fight, events)
	elseif rules then
		rules.step(fight, KIT, dt, now.bodies, events)
	elseif fight.way == "Bolts" then
		if fight.clock >= fight.callAt then
			fight.callAt = fight.clock + CALLS[PlugWays.level(fight)] + 4
			callGuard(fight, events)
		end
		stepBolts(fight, events)
	elseif fight.way == "Tow" then
		if fight.clock >= fight.callAt then
			fight.callAt = fight.clock + CALLS[PlugWays.level(fight)]
			callGuard(fight, events)
		end
		stepTow(fight, dt, now, events)
	elseif fight.way == "Crossfire" then
		stepCrossfire(fight, now, events)
	elseif fight.way == "Liar" then
		stepLiar(fight, events)
	elseif fight.way == "Arms" then
		stepArms(fight, now.bodies, events)
	elseif fight.way == "Light" then
		stepLight(fight, dt, now.bodies, events)
	else
		stepBattery(fight, now.bodies, events)
	end
	return events
end

return PlugWays
