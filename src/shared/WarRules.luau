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
--   SCORCHER  comes close and washes the yard with fire, and what it hits goes on burning. It
--             carries its fuel on its back: when it goes down, that goes up
--   VOLLEY    stands far off on four feet and never needs to see you. Its pods tip up, and rockets
--             come down over all of the yard, some of them where you are. Run, or get under a roof
--   CRUSHER   the giant. Behind a blade that turns half of every shot from in front, with a hammer
--             that it brings down on doors, walls, cars and people. It is slow to lift it again
--   SAPPER    on six wheels, round and round you. Its arm throws mines on to where you are going.
--             A shot sets one off, also under another machine. Its own racks go up with it
--   BLACKOUT  far behind the others. It gathers itself, and then the lights, the guns on the roof
--             and whatever is near it go out. What it lives on is on its back
--   DROPGUN   comes down out of the sky next to you, shut. Its doors fall open, it fires all round,
--             and shuts itself again. Shut, nothing gets through
--   OVERSEER  the giant that gives the orders. While it stands the others wait less and turn their
--             guns faster. A cannon that a vehicle would carry, a foot for who comes close, and
--             half shot to pieces it has more of them sent. When it goes down the others lose the
--             thread for a moment
--
-- All of them say what comes, with what moves on them and how that sounds: MOVE, WARN, (LOCK,)
-- ACT, REST. No shot spoils it. A weak place gives a little more, and no more than that.

export type Kind = "Breacher" | "Longshot" | "Tracker" | "Scorcher" | "Volley" | "Crusher" | "Sapper" | "Blackout" | "Dropgun" | "Overseer"
export type Phase = "Move" | "Warn" | "Lock" | "Act" | "Rest"
export type State = { kind: Kind, phase: Phase, left: number, wait: number, isLed: boolean? }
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
	Breacher = { HITS = 54, PACE = 9, TURN = 1.7, WARN = 0.95, LOCK = 0, ACT = 0.95, REST = 1.9, WAIT = 1.2, RANGE = 27, HARM = 55, BODY = Vector3.new(6, 10, 5), RIDE = 0.8, RAMMED = 0.1 },
	Longshot = { HITS = 38, PACE = 10, TURN = 1.6, WARN = 1.9, LOCK = 0.6, ACT = 0.2, REST = 3, WAIT = 1.6, RANGE = 190, HARM = 75, BODY = Vector3.new(5, 12, 6), RIDE = 0.7, RAMMED = 0.3 },
	Tracker = { HITS = 54, PACE = 10, TURN = 1.3, WARN = 1.1, LOCK = 0, ACT = 2.8, REST = 2.6, WAIT = 0.8, RANGE = 85, HARM = 3.7, BODY = Vector3.new(6, 7, 7), RIDE = 0.6, RAMMED = 0.22 },
	Scorcher = { HITS = 56, PACE = 11, TURN = 1.6, WARN = 1.1, LOCK = 0, ACT = 3, REST = 2.4, WAIT = 0.8, RANGE = 26, HARM = 3.7, BODY = Vector3.new(5, 10, 5), RIDE = 0.6, RAMMED = 0.2 },
	Volley = { HITS = 50, PACE = 9, TURN = 1.1, WARN = 1.9, LOCK = 0, ACT = 3.6, REST = 4, WAIT = 1.5, RANGE = 180, HARM = 15, BODY = Vector3.new(7, 9, 7), RIDE = 0.6, RAMMED = 0.2 },
	Crusher = { HITS = 92, PACE = 8, TURN = 0.95, WARN = 1.25, LOCK = 0, ACT = 0.3, REST = 2.8, WAIT = 0.9, RANGE = 15, HARM = 70, BODY = Vector3.new(7, 7, 8), RIDE = 1.2, RAMMED = 0.05 },
	Sapper = { HITS = 46, PACE = 17, TURN = 2.3, WARN = 0.95, LOCK = 0, ACT = 0.4, REST = 0.9, WAIT = 1, RANGE = 48, HARM = 48, BODY = Vector3.new(4.5, 5, 7), RIDE = 0.8, RAMMED = 0.28 },
	Blackout = { HITS = 52, PACE = 9, TURN = 1.3, WARN = 1.9, LOCK = 0, ACT = 0.5, REST = 3, WAIT = 3, RANGE = 80, HARM = 30, BODY = Vector3.new(5, 10, 5), RIDE = 1, RAMMED = 0.2 },
	Dropgun = { HITS = 58, PACE = 0, TURN = 0, WARN = 1.1, LOCK = 0, ACT = 3, REST = 2.4, WAIT = 1.8, RANGE = 120, HARM = 4.4, BODY = Vector3.new(5, 6, 5), RIDE = 0.65, RAMMED = 0.08 },
	Overseer = { HITS = 120, PACE = 8, TURN = 1.1, WARN = 1.3, LOCK = 0, ACT = 2.6, REST = 2.6, WAIT = 1.2, RANGE = 170, HARM = 22, BODY = Vector3.new(5, 13.6, 4.5), RIDE = 0.9, RAMMED = 0.04 },
} :: { [Kind]: Info }
WarRules.ORDER = { "Breacher", "Dropgun", "Scorcher", "Sapper", "Tracker", "Blackout", "Volley", "Longshot", "Crusher" } :: { Kind } -- and the Overseer on top of them (leads)
-- How big the model is made. Samuel, Dec 26: "I like the idea of large models. For some units", and
-- "Breacher does not need to go inside": it beats the door in for the others and holds the yard.
WarRules.TALL = { Breacher = 1.15, Longshot = 1.15, Tracker = 1, Scorcher = 1.1, Volley = 1.15, Crusher = 1.4, Sapper = 1.2, Blackout = 1.2, Dropgun = 1.25, Overseer = 1.25 } :: { [Kind]: number }
-- The middle of it over the ground, which is where shots go, and its visor (from the ground too).
WarRules.MID = { Breacher = 6.3, Longshot = 7.6, Tracker = 4, Scorcher = 6, Volley = 6.5, Crusher = 5.5, Sapper = 3.4, Blackout = 7, Dropgun = 4.4, Overseer = 8.9 } :: { [Kind]: number }
WarRules.EYE = { Breacher = Vector3.new(0, 10.6, -1.2), Longshot = Vector3.new(0, 9, -3.2), Tracker = Vector3.new(0, 5.2, 0.7), Scorcher = Vector3.new(0, 9.1, 2.3), Volley = Vector3.new(0, 6.4, -4), Crusher = Vector3.new(-1, 6, -2.7), Sapper = Vector3.new(0, 4.35, 1.6), Blackout = Vector3.new(0, 10.2, -0.8), Dropgun = Vector3.new(0, 5, -1.6), Overseer = Vector3.new(0, 13.1, -1) } :: { [Kind]: Vector3 }
-- On guard at one of EON's masts (Outposts.luau): only those that leave nothing in the air or on
-- the ground, for that is stepped with the waves.
WarRules.GUARDS = { "Tracker", "Breacher", "Longshot", "Crusher" } :: { Kind }
WarRules.POST_SEES, WarRules.POST_ROUSED = 90, 190 -- studs from the mast to who it goes for, and once it is awake
WarRules.POST_KEEPS = 95 -- it goes no further from the mast
WarRules.TALLER = 10 -- more hits with each day, up to the third
WarRules.WEAK = 1.25 -- never more than this for a good aim
WarRules.DEAD_SECONDS = 9 -- a wreck lies there this long

-- BREACHER, and the CRUSHER's blade
-- Samuel, Dec 26: "Shooting a Shield should do little or no damage. Shooting Armor should do
-- significantly less damage." So it counts where a shot lands. Places are studs from the ground
-- under it, right, up and back, as it stands (tools/war_frames.py has the joints).
WarRules.PLATE = 0.04 -- of what hits a shield
WarRules.ARMOR = 0.4 -- of what hits anything not in SOFT, or the Eye
WarRules.SHIELD = {
	Breacher = { from = Vector3.new(-7.6, 3.2, -4.3), to = Vector3.new(-0.5, 11.2, -4.3) },
	Crusher = { from = Vector3.new(-5.9, 0, -5.3), to = Vector3.new(5.9, 4.7, -5.3) },
} :: { [Kind]: { from: Vector3, to: Vector3 } }
-- Joints, hips, where a gun hangs, what it carries on its back. x, y, z, and how wide.
WarRules.SOFT = {
	Breacher = { { 1.4, 3.5, 1, 1.2 }, { -1.4, 3.7, -1.5, 1.2 }, { 0, 6.7, 0, 1.3 }, { 3.8, 8.5, 0.6, 1.4 } },
	Longshot = { { 2, 4.7, -1, 1.2 }, { -1.9, 5.8, -2.7, 1.2 }, { 2, 3, 2.2, 1 }, { -2.1, 2.7, -1.1, 1 }, { 0, 8.1, 0, 1.4 }, { 2.7, 10.6, -0.7, 1.4 } },
	Tracker = { { 1.6, 3.4, -0.7, 1.1 }, { -1.6, 3.4, -0.7, 1.1 }, { 0, 2.4, 0.3, 1.2 } },
	Scorcher = { { 1.2, 3.2, 0.9, 1.1 }, { -1.2, 3.3, -1.2, 1.1 }, { 0, 6, 0, 1.2 }, { 2.9, 6.8, 0.1, 1.2 }, { 0, 9.2, 2, 2 } },
	Volley = { { 2.1, 3.5, -3.5, 1.1 }, { -2.1, 3.5, -3.5, 1.1 }, { 2.1, 3.5, 3.5, 1.1 }, { -2.1, 3.5, 3.5, 1.1 }, { 0, 8, 0.3, 1.5 } },
	Sapper = { { 0, 4, -1.8, 1.2 }, { 0.5, 7, -3.1, 1.2 }, { 2, 3.7, 0.8, 1.3 }, { -2, 3.7, 0.8, 1.3 } },
	-- Its generator, and that is behind it.
	Blackout = { { 0, 9.7, 2.6, 1.9 }, { 1.1, 6.3, 0, 1.1 }, { -1.1, 6.3, 0, 1.1 }, { 3, 7.2, -1, 1.3 } },
	Dropgun = { { 0, 3.4, 0, 1.4 }, { 2.2, 5.8, -0.1, 1.2 }, { -2.2, 5.8, -0.1, 1.2 } },
	-- Its waist, the radios on its back, its knees and the elbow behind that cannon.
	Overseer = { { 0, 8.5, 0, 1.3 }, { 0, 11.3, 1.9, 1.8 }, { 1.2, 4, 0.9, 1.1 }, { -1.2, 4.3, -1.6, 1.1 }, { 2.9, 8.9, -0.4, 1.1 } },
	Crusher = { { 1.6, 5.1, -0.3, 1.3 }, { 1.6, 11.1, -0.9, 1.3 }, { 1.6, 11.7, -5.2, 1.3 }, { 0, 4.9, 4.4, 1.6 } },
} :: { [Kind]: { { number } } }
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

-- SCORCHER
WarRules.NOZZLE = Vector3.new(2.3, 5.2, -6) -- from the ground under it
WarRules.FLAME, WarRules.FLAME_WIDE = 25, 0.24 -- studs from there, and radians to each side
WarRules.FLAME_TICK = 0.2 -- HARM is for each of these
WarRules.FLAME_SWEEP = 0.8 -- radians a second it swings after somebody
WarRules.POOL_EVERY, WarRules.POOL_SECONDS, WarRules.POOL_MOST = 0.55, 7, 9
WarRules.POOL_WIDE, WarRules.POOL_HARM = 4, 1.3 -- and for each tick in the middle of it
WarRules.TANK_WIDE, WarRules.TANK_HARM = 12, 35 -- its fuel, when it goes down

-- VOLLEY
WarRules.STANDS = { 55, 115 } -- it keeps between these
WarRules.FLIGHT = 1.8 -- seconds from its pods to the ground
WarRules.ROCKET_WIDE, WarRules.SCATTER = 7.5, 24
WarRules.AIMED_EVERY = 4 -- each fourth one comes to where somebody is

-- CRUSHER
WarRules.HAMMER = 9.8 -- studs before it, where that lands
WarRules.HAMMER_WIDE = 9
WarRules.HAMMER_DOOR = 55
WarRules.SHOVE, WarRules.SHOVE_WIDE, WarRules.SHOVE_AGAIN = 16, 8, 1.8 -- its blade, while it rolls

-- SAPPER
WarRules.CIRCLE = 25 -- studs from who it is after
WarRules.HAND = Vector3.new(0, 6.5, -4)
WarRules.MINE_FLIGHT, WarRules.MINE_ARMS, WarRules.MINE_FUSE = 1.1, 0.9, 0.5
WarRules.MINE_NEAR, WarRules.MINE_WIDE = 5.5, 10
WarRules.MINE_SECONDS, WarRules.MINE_MOST = 40, 10 -- MOST: alone, and one more for each other
WarRules.MINE_OWN = 9 -- hits for another machine right next to it

-- How many it throws at once.
function WarRules.mines(crew: number): number
	return 2 + math.floor((math.clamp(crew, 1, CrewScale.MOST) - 1) / 3)
end

-- What one costs somebody that far off.
function WarRules.mine(far: number): number
	return if far > WarRules.MINE_WIDE then 0 else WarRules.KINDS.Sapper.HARM * (1 - 0.55 * math.max(0, far - 3) / (WarRules.MINE_WIDE - 3))
end

-- BLACKOUT
WarRules.BEHIND = 36 -- it comes no nearer than this
WarRules.PULSE_WIDE, WarRules.DARK = 55, 7 -- DARK: seconds

-- DROPGUN
WarRules.FALL = 1.9 -- seconds from when it is to be seen
WarRules.LANDS = { 13, 21 } -- studs from somebody
WarRules.LAND_WIDE, WarRules.LAND_HARM = 8, 60
WarRules.TWINS = Vector3.new(0, 4.65, 0)
WarRules.TWIN_SWEEP, WarRules.TWIN_BURST = 0.8, 0.11

-- OVERSEER
WarRules.SHELLS = Vector3.new(2.9, 7.4, -6) -- where they leave, from the ground under it
WarRules.SHELL_EVERY, WarRules.SHELL_WIDE, WarRules.SHELL_SWEEP = 0.8, 8, 0.55
WarRules.STANDS_OFF = { 24, 75 } -- it comes to somewhere between these
WarRules.STOMP_NEAR, WarRules.STOMP_WIDE = 11, 13
WarRules.STOMP_WARN, WarRules.STOMP_AGAIN, WarRules.STOMP_HARM = 0.85, 4.5, 50
WarRules.CALLS_AT = 0.5 -- of its health, and then it has more of them sent
WarRules.CALLED = 0.6 -- they are that much of a whole one
WarRules.LED_PAUSE, WarRules.LED_SWEEP = 1.35, 1.25 -- the others, while it stands
WarRules.CUT = 3 -- seconds they stand there when it has gone down

function WarRules.shell(far: number): number
	return if far > WarRules.SHELL_WIDE then 0 else WarRules.KINDS.Overseer.HARM * (1 - 0.65 * math.max(0, far - 2.5) / (WarRules.SHELL_WIDE - 2.5))
end

-- How many Drop Guns come when it calls.
function WarRules.calls(crew: number): number
	return 1 + math.floor((math.clamp(crew, 1, CrewScale.MOST) - 1) / 4)
end

-- How many rockets there are in one volley. Twenty for one, forty for eight, fifty for twelve.
function WarRules.rockets(crew: number): number
	return 20 + math.floor(20 * (math.clamp(crew, 1, CrewScale.MOST) - 1) / 7)
end

-- Whether somebody there is in the flame that points at `spot`.
function WarRules.isInFlame(from: Vector3, spot: Vector3, at: Vector3): boolean
	local way = Vector3.new(at.X - from.X, 0, at.Z - from.Z)
	if way.Magnitude > WarRules.FLAME or math.abs(at.Y - from.Y) > 7 then
		return false
	elseif way.Magnitude < 2.5 then
		return true
	end
	local aim = Vector3.new(spot.X - from.X, 0, spot.Z - from.Z)
	return aim.Magnitude > 0.1 and way.Unit:Dot(aim.Unit) > math.cos(WarRules.FLAME_WIDE)
end

-- What a rocket costs somebody that far from where it comes down.
function WarRules.rocket(far: number): number
	return if far > WarRules.ROCKET_WIDE then 0 else WarRules.KINDS.Volley.HARM * (1 - 0.6 * math.max(0, far - 3) / (WarRules.ROCKET_WIDE - 3))
end

function WarRules.hits(kind: Kind, crew: number, day: number): number
	return math.round(WarRules.KINDS[kind].HITS * CrewScale.big(crew)) + WarRules.TALLER * (math.clamp(day, 1, 3) - 1)
end

-- Whether its shield is where it stands with it: the Breacher swings that aside to charge, and
-- the blade is down until the hammer is.
function WarRules.isGuarded(state: State): boolean
	if state.kind == "Dropgun" then
		return state.phase == "Move" -- all round: its doors are shut
	end
	return WarRules.SHIELD[state.kind] ~= nil and (state.phase == "Move" or (state.kind == "Crusher" and state.phase == "Warn"))
end

export type Zone = "Shield" | "Armor" | "Soft"

-- What a shot from `eye` along `way` meets. Both as the machine sees them: from the ground
-- under it, -z is where it looks. The second is the place, for what is to be seen there.
function WarRules.zone(state: State, eye: Vector3, way: Vector3): (Zone, Vector3?)
	local unit = way.Unit
	if state.kind == "Dropgun" and WarRules.isGuarded(state) then
		return "Shield", nil
	end
	local shield = WarRules.SHIELD[state.kind]
	if shield and WarRules.isGuarded(state) and unit.Z > 0.01 and eye.Z < shield.from.Z then
		local along = (shield.from.Z - eye.Z) / unit.Z
		local at = eye + unit * along
		if at.X > shield.from.X and at.X < shield.to.X and at.Y > shield.from.Y and at.Y < shield.to.Y then
			return "Shield", at
		end
	end
	local best: Vector3?, least = nil, 1
	for _, soft in WarRules.SOFT[state.kind] do
		local place = Vector3.new(soft[1], soft[2], soft[3])
		local along = (place - eye):Dot(unit)
		local off = (eye + unit * along - place).Magnitude / soft[4]
		if along > 0 and off < least then
			best, least = place, off
		end
	end
	if best then
		return "Soft", best
	end
	return "Armor", nil
end

-- As far as any of it is from its middle: no shot that goes further past is a hit (the client
-- says what was hit, from where each piece of it is drawn).
WarRules.REACH = { Breacher = 8.5, Longshot = 9, Tracker = 5, Scorcher = 7.5, Volley = 7.5, Crusher = 12, Sapper = 6.5, Blackout = 8.5, Dropgun = 6.5, Overseer = 11 } :: { [Kind]: number }

-- Nobody knows where on it that landed (one of ours fires at the middle of it, a grenade): as
-- much as before there were zones.
WarRules.BLIND = 0.72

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
	if state.isLed and (state.phase == "Move" or state.phase == "Rest") then
		dt *= WarRules.LED_PAUSE -- never less of a warning
	end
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
	local full = if crew >= 11 then 2 elseif crew >= 7 then 1 else 0
	return math.min(WarRules.MOST + full, 1 + math.floor((push - 1 + math.min(day, 4) - 1) / 2) + (if crew >= 4 then 1 else 0) + full)
end

-- Whether the Overseer comes with it, on top of the others: with the fifth of the first day,
-- so that all nine are known, and then with about every other one.
function WarRules.leads(push: number, day: number, roll: number): boolean
	if day == 1 then
		return push == 5 or push == 7
	end
	return push >= (if day == 2 then 3 else 2) and roll * 13 % 1 < 0.5
end

-- `roll` is from 0 to 1, one for the wave.
function WarRules.wave(push: number, day: number, crew: number, roll: number): { Kind }
	local list: { Kind } = {}
	local of = #WarRules.ORDER
	local first = math.floor(roll * of)
	if day == 1 then
		first = 0
		for before = 1, push - 1 do
			first += WarRules.count(before, day, crew)
		end
	end
	local by = if day == 1 or roll * of % 1 < 0.5 then 1 else of - 1
	for index = 0, WarRules.count(push, day, crew) - 1 do
		table.insert(list, WarRules.ORDER[(first + index * by) % of + 1])
	end
	if WarRules.leads(push, day, roll) then
		table.insert(list, if day == 1 then #list + 1 else math.min(2, #list + 1), "Overseer")
	end
	return list
end

return WarRules
