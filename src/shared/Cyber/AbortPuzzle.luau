--!strict
-- Stopping the launch, at the core in the server room. As rules only, no `game` in here.
-- Samuel, Dec 25: the cables are fine for the doors, "but anticlimactic for stopping the
-- launches", and "I have also never seen the server room". So this is there.
--
-- Three missiles, one after the other. Each has a heavy arm that is hauled down by force,
-- and EON hauls the other way:
--
--   Calm    it gives. Hold it and it comes down
--   Warn    amber: something is coming. It still gives
--   Surge   red. Whoever holds it now has it torn out of the hand, nearly to the top.
--           Whoever let go in time loses nothing
--
-- From the second level on some warnings are a bluff. The third missile has two arms, and
-- each has its own surges. An arm that nobody holds creeps back up. One that is all the way
-- down locks, but with two of them EON works at the lock: it shakes, and after a while it
-- slips. A hand on it in time holds it.

export type Mode = "Calm" | "Warn" | "Surge"
export type Arm = {
	pull: number, -- 0 up, 1 down
	mode: Mode,
	ends: number, -- on the clock of the game
	isBluff: boolean,
	numbUntil: number, -- it was torn away: no grip before this
	slipsAt: number, -- once it is down, and there is another
}
export type Abort = {
	clock: number,
	missile: number, -- the one that is being stopped, from 1
	arms: { Arm },
	nextAt: number, -- between two of them there is a breath
	level: number,
	random: () -> number,
}
-- What happened in a step.
export type Event = { kind: "Warn" | "Surge" | "Torn" | "Locked" | "Slipped", arm: number } | { kind: "Stopped", arm: number } | { kind: "Won", arm: number }

local Abort = {}

Abort.MISSILES = 3
Abort.ARMS = { 1, 1, 2 } -- for each missile
Abort.BREATH = 0.7
-- For each level.
Abort.PULL = { 1.8, 1.9, 2, 2.1, 2.2 } -- seconds from top to bottom
Abort.CALM = { { 0.9, 1.5 }, { 0.8, 1.4 }, { 0.7, 1.3 }, { 0.65, 1.2 }, { 0.6, 1.1 } }
Abort.WARN = { 0.75, 0.68, 0.62, 0.57, 0.53 }
Abort.SURGE = { 0.6, 0.65, 0.7, 0.7, 0.75 }
Abort.BLUFF = { 0, 0.15, 0.2, 0.25, 0.3 } -- how many warnings are one
Abort.KEEP = 0.15 -- of the way down that is left when it is torn away
Abort.GRACE = 0.14 -- red for this long before it bites
Abort.NUMB = 0.45
Abort.CREEP = 0.05 -- a second, with nobody on it
Abort.LOCK = { 9, 8.5, 8, 7.5, 7 } -- seconds one of two stays down
Abort.SHAKES = 1.6 -- before it slips
Abort.SLIP = 0.7 -- of the way down that is left then

function Abort.rng(seed: number): () -> number
	local state = seed % 2147483646 + 1
	return function()
		state = state * 48271 % 2147483647
		return state / 2147483647
	end
end

local function calm(game_: { level: number, clock: number, random: () -> number }, arm: Arm, from: number)
	local range = Abort.CALM[game_.level]
	arm.mode = "Calm"
	arm.ends = from + range[1] + (range[2] - range[1]) * game_.random()
end

-- One arm. `slips` is whether it works loose once it is down, `grace` how long it is red
-- before it bites (AbortDuo.luau has the way to the server in it). `haul` is how much
-- heavier it is than for one.
function Abort.stepArm(game_: { level: number, clock: number, random: () -> number, haul: number? }, arm: Arm, index: number, dt: number, isHeld: boolean, slips: boolean, grace: number, events: { Event })
	local level, clock = game_.level, game_.clock
	if arm.pull >= 1 then
		if isHeld and arm.slipsAt - clock < Abort.SHAKES then
			arm.slipsAt = clock + Abort.LOCK[level]
		elseif clock >= arm.slipsAt then
			arm.pull = Abort.SLIP
			calm(game_, arm, clock)
			table.insert(events, { kind = "Slipped", arm = index })
		end
		return
	end
	if clock >= arm.ends then
		if arm.mode == "Calm" then
			arm.mode, arm.ends = "Warn", clock + Abort.WARN[level]
			arm.isBluff = game_.random() < Abort.BLUFF[level]
			table.insert(events, { kind = "Warn", arm = index })
		elseif arm.mode == "Warn" and not arm.isBluff then
			arm.mode, arm.ends = "Surge", clock + Abort.SURGE[level] + (grace - Abort.GRACE)
			table.insert(events, { kind = "Surge", arm = index })
		else
			calm(game_, arm, clock)
		end
	end
	local isGripped = isHeld and clock >= arm.numbUntil
	if arm.mode == "Surge" then
		local since = Abort.SURGE[level] + (grace - Abort.GRACE) - (arm.ends - clock)
		if isGripped and since >= grace then
			arm.pull *= Abort.KEEP
			arm.numbUntil = clock + Abort.NUMB
			table.insert(events, { kind = "Torn", arm = index })
		end
	elseif isGripped then
		arm.pull = math.min(1, arm.pull + dt / Abort.PULL[level] / (game_.haul or 1))
		if arm.pull >= 1 then
			arm.mode = "Calm"
			arm.slipsAt = if slips then clock + Abort.LOCK[level] else math.huge
			table.insert(events, { kind = "Locked", arm = index })
		end
	else
		arm.pull = math.max(0, arm.pull - dt * Abort.CREEP)
	end
end

-- An arm that is up. It gives from `from` on.
function Abort.newArm(game_: { level: number, clock: number, random: () -> number }, from: number): Arm
	local arm: Arm = { pull = 0, mode = "Calm", ends = 0, isBluff = false, numbUntil = 0, slipsAt = math.huge }
	calm(game_, arm, from)
	return arm
end

local function arms(game_: Abort): { Arm }
	local list = {}
	for index = 1, Abort.ARMS[game_.missile] do
		-- The second one never comes in step with the first.
		table.insert(list, Abort.newArm(game_, game_.nextAt + (index - 1) * 0.6))
	end
	return list
end

function Abort.new(seed: number, level: number): Abort
	local random = Abort.rng(seed)
	for _ = 1, 3 do
		random()
	end
	local game_: Abort = { clock = 0, missile = 1, arms = {}, nextAt = 0, level = math.clamp(level, 1, 5), random = random }
	game_.arms = arms(game_)
	return game_
end

function Abort.isWon(game_: Abort): boolean
	return game_.missile > Abort.MISSILES
end

-- `held` says which arms have a hand on them.
function Abort.step(game_: Abort, dt: number, held: { boolean }): { Event }
	local events: { Event } = {}
	if Abort.isWon(game_) then
		return events
	end
	game_.clock += dt
	if game_.clock < game_.nextAt then
		return events
	end
	local clock = game_.clock
	local isDown = true
	for index, arm in game_.arms do
		Abort.stepArm(game_, arm, index, dt, held[index] == true, #game_.arms > 1, Abort.GRACE, events)
		isDown = isDown and arm.pull >= 1
	end
	if isDown then
		local done = game_.missile
		game_.missile += 1
		if Abort.isWon(game_) then
			table.insert(events, { kind = "Won", arm = done })
		else
			game_.nextAt = clock + Abort.BREATH
			game_.arms = arms(game_)
			table.insert(events, { kind = "Stopped", arm = done })
		end
	end
	return events
end

return Abort
