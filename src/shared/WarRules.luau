--!strict
-- EON's war machines, in numbers: each kind fights in a way of its own (Samuel, Dec 26: "Each
-- unique", "I want them all strong and hard to beat"). server/War.luau runs them, and
-- client/WarMachines.luau draws them. No `game` in here.
--
--   BREACHER  behind a wall of steel, which turns most of every shot from in front. It swings
--             that aside, pulls its ram back, and comes straight on. It beats the garage door in for
--             the others. It is far too tall to go in there itself
--   LONGSHOT  far off. A red line finds you, goes bright, and then one shot from a rail gun.
--             Something solid in between, and it is not you
--   TRACKER   low, on tracks. Two rotary guns spin up and sweep after you, slower than somebody
--             who runs across close by. Then they have to cool
--
-- All of them say what comes, with what moves on them and how that sounds: MOVE, WARN, (LOCK,)
-- ACT, REST. No shot spoils it. A weak place gives a little more, and no more than that.

export type Kind = "Breacher" | "Longshot" | "Tracker"
export type Phase = "Move" | "Warn" | "Lock" | "Act" | "Rest"
export type State = { kind: Kind, phase: Phase, left: number, wait: number }
export type Info = {
	HITS: number, -- alone. A crew: CrewScale.BIG
	PACE: number, -- studs a second
	TURN: number, -- radians a second
	WARN: number,
	LOCK: number,
	ACT: number,
	REST: number,
	WAIT: number, -- from the end of a rest to the next warning, at the least
	RANGE: number,
	HARM: number,
	BODY: Vector3,
	RIDE: number, -- share of the harm for what somebody sits in
	RAMMED: number, -- share of it all that a car costs it
}

local CrewScale = require("./CrewScale")

local WarRules = {}

WarRules.KINDS = {
	Breacher = { HITS = 75, PACE = 9, TURN = 1.7, WARN = 0.95, LOCK = 0, ACT = 0.95, REST = 1.9, WAIT = 1.2, RANGE = 27, HARM = 55, BODY = Vector3.new(6, 10, 5), RIDE = 0.8, RAMMED = 0.1 },
	Longshot = { HITS = 50, PACE = 10, TURN = 1.6, WARN = 1.9, LOCK = 0.6, ACT = 0.2, REST = 3, WAIT = 1.6, RANGE = 190, HARM = 75, BODY = Vector3.new(5, 12, 6), RIDE = 0.7, RAMMED = 0.3 },
	Tracker = { HITS = 75, PACE = 10, TURN = 1.3, WARN = 1.1, LOCK = 0, ACT = 2.8, REST = 2.6, WAIT = 0.8, RANGE = 85, HARM = 3.7, BODY = Vector3.new(6, 7, 7), RIDE = 0.6, RAMMED = 0.22 },
} :: { [Kind]: Info }
WarRules.ORDER = { "Breacher", "Tracker", "Longshot" } :: { Kind }
-- How big the model is made. Samuel, Dec 26: "I like the idea of large models. For some units", and
-- "Breacher does not need to go inside": it beats the door in for the others and holds the yard.
WarRules.TALL = { Breacher = 1.15, Longshot = 1.15, Tracker = 1 } :: { [Kind]: number }
-- The middle of it over the ground, which is where shots go, and its visor (from the ground too).
WarRules.MID = { Breacher = 6.3, Longshot = 7.6, Tracker = 4 } :: { [Kind]: number }
WarRules.EYE = { Breacher = Vector3.new(0, 10.6, -1.2), Longshot = Vector3.new(0, 9, -3.2), Tracker = Vector3.new(0, 5.2, 0.7) } :: { [Kind]: Vector3 }
WarRules.TALLER = 10 -- more hits with each day, up to the third
WarRules.WEAK = 1.25 -- never more than this for a good aim
WarRules.DEAD_SECONDS = 9 -- a wreck lies there this long

-- BREACHER
WarRules.PLATE = 0.15 -- what gets past the shield
WarRules.PLATE_WIDE = 0.3 -- in front is up to here (the cosine)
WarRules.CHARGE = 34 -- studs a second
WarRules.CHARGE_WIDE = 5.5
WarRules.STUCK = 1.1 -- seconds longer to get going again, when it has run into a wall
WarRules.DOOR = 40 -- what one charge costs the garage door, of 100
WarRules.WALL = 1.5 -- percent of the base for a charge into its front
WarRules.AIMED = 0.92 -- it charges at what is this straight ahead

-- LONGSHOT
WarRules.NEAREST, WarRules.FARTHEST = 45, 105 -- it keeps between these
WarRules.RAIL_WIDE = 2
WarRules.EYES = Vector3.new(2.35, 8.7, -5.5) -- where its shot leaves, from the ground under it
WarRules.FINDS = 4.5 -- how fast the line comes to somebody

-- TRACKER
WarRules.GUNS = Vector3.new(0, 4.4, -2.5)
WarRules.SWEEP = 0.62 -- radians a second its guns turn while they fire
WarRules.BURST = 0.1 -- seconds between two of its rounds
WarRules.ROUND_WIDE = 1.8
WarRules.KEEPS = 34 -- it comes no nearer than this

function WarRules.hits(kind: Kind, crew: number, day: number): number
	return math.round(WarRules.KINDS[kind].HITS * CrewScale.big(crew)) + WarRules.TALLER * (math.clamp(day, 1, 3) - 1)
end

-- Whether what comes from there meets the shield.
function WarRules.isPlated(state: State, at: Vector3, look: Vector3, from: Vector3): boolean
	if state.kind ~= "Breacher" or state.phase ~= "Move" then
		return false
	end
	local way = Vector3.new(from.X - at.X, 0, from.Z - at.Z)
	return way.Magnitude > 0.1 and way.Unit:Dot(look) > WarRules.PLATE_WIDE
end

function WarRules.new(kind: Kind): State
	return { kind = kind, phase = "Move", left = 0, wait = WarRules.KINDS[kind].WAIT }
end

local NEXT: { [Phase]: Phase } = { Warn = "Lock", Lock = "Act", Act = "Rest", Rest = "Move" }
function WarRules.go(state: State, phase: Phase, seconds: number?)
	local info: any = WarRules.KINDS[state.kind]
	state.phase = phase
	state.left = seconds or (if phase == "Move" then 0 else info[string.upper(phase)])
	if phase == "Move" then
		state.wait = info.WAIT
	end
end

-- `isReady`: there is somebody it can do it to. Gives back what it begins with, or nil.
function WarRules.step(state: State, dt: number, isReady: boolean): Phase?
	if state.phase == "Move" then
		state.wait -= dt
		if isReady and state.wait <= 0 then
			WarRules.go(state, "Warn")
			return "Warn"
		end
		return nil
	end
	state.left -= dt
	if state.left > 0 then
		return nil
	end
	local new = NEXT[state.phase]
	if new == "Lock" and WarRules.KINDS[state.kind].LOCK == 0 then
		new = "Act"
	end
	WarRules.go(state, new)
	return new
end

-- `look` turned to `way`, but by no more than `most` radians.
function WarRules.turn(look: Vector3, way: Vector3, most: number): Vector3
	local flat = Vector3.new(way.X, 0, way.Z)
	if flat.Magnitude < 0.05 then
		return look
	end
	local a = math.atan2(look.X, look.Z)
	local off = (math.atan2(flat.X, flat.Z) - a + math.pi) % (2 * math.pi) - math.pi
	a += math.clamp(off, -most, most)
	return Vector3.new(math.sin(a), 0, math.cos(a))
end

-- Which way the guns point now: after somebody, at their own speed. Up and down they follow.
function WarRules.sweep(from: Vector3, spot: Vector3, goal: Vector3, most: number): Vector3
	local way = WarRules.turn(Vector3.new(spot.X - from.X, 0, spot.Z - from.Z).Unit, goal - from, most)
	local far = Vector3.new(goal.X - from.X, 0, goal.Z - from.Z).Magnitude
	return Vector3.new(from.X, goal.Y, from.Z) + way * math.max(far, 4)
end

-- WHICH OF THEM A WAVE HAS (HordeRules.luau). The first days show one after the other, so that
-- somebody new meets each by itself. From then on it is different every time.
WarRules.MOST = 4
WarRules.AFTER, WarRules.APART = 9, 14 -- seconds into the wave, and from one to the next
function WarRules.count(push: number, day: number, crew: number): number
	local full = if crew >= 7 then 1 else 0
	return math.min(WarRules.MOST + full, 1 + math.floor((push - 1 + math.min(day, 4) - 1) / 2) + (if crew >= 4 then 1 else 0) + full)
end

-- `roll` is from 0 to 1, one for the wave.
function WarRules.wave(push: number, day: number, crew: number, roll: number): { Kind }
	local list: { Kind } = {}
	local of = #WarRules.ORDER
	local first = if day == 1 then push - 1 else math.floor(roll * of)
	local by = if day == 1 or roll * of % 1 < 0.5 then 1 else 2
	for index = 0, WarRules.count(push, day, crew) - 1 do
		table.insert(list, WarRules.ORDER[(first + index * by) % of + 1])
	end
	return list
end

return WarRules
