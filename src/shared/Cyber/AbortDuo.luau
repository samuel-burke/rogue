--!strict
-- Stopping the launch, for two: one arm at the core in the server room, one at the silo
-- desk in the hall. The server plays it (server/Crisis.luau) and both panels draw what
-- `share` gives (client/MiniGames/AbortTwo.luau). The arms are those of AbortPuzzle.luau.
--
-- First each has a missile of their own, both at once. The third has both arms on it: they
-- have to be down together, and one that is down works loose again. So whoever is down
-- first holds on, and the other hurries.
--
-- With nobody at one end, the other has both arms.

local AbortPuzzle = require("./AbortPuzzle")

export type Game = {
	level: number,
	clock: number,
	random: () -> number,
	arms: { AbortPuzzle.Arm },
	stopped: { boolean }, -- by missile
	haul: number,
	isLast: boolean, -- both arms are on the third
	held: { number }, -- by arm: when the hand on it was last heard of
	torn: number, -- counted, so that the panels hear of it
	slipped: number,
	locked: number,
	manned: { boolean },
	-- For the server: seconds to take off the clock, and whether it is won.
	cost: number,
	isWon: boolean,
	shared: string,
}

local AbortDuo = {}

AbortDuo.GRACE = 0.4 -- red this long before it bites: the word has to get there and back
AbortDuo.HAUL = 1.6 -- an arm is this much heavier when each has only one
AbortDuo.COST = 2 -- seconds, each time one is torn away: as alone
AbortDuo.LAPSE = 0.5 -- a hand is on it for this long after it was last heard of

function AbortDuo.new(seed: number, level: number, clock: number): Game
	local random = AbortPuzzle.rng(seed)
	for _ = 1, 3 do
		random()
	end
	local game: Game = {
		level = math.clamp(math.floor(level), 1, 5),
		clock = clock,
		random = random,
		arms = {},
		stopped = { false, false, false },
		haul = 1,
		isLast = false,
		held = { -10, -10 },
		torn = 0,
		slipped = 0,
		locked = 0,
		manned = { false, false },
		cost = 0,
		isWon = false,
		shared = "",
	}
	for index = 1, 2 do
		game.arms[index] = AbortPuzzle.newArm(game, clock + (index - 1) * 0.6)
	end
	return game
end

-- "Grip" says a hand is on an arm, often, and "Let" that it is off. `extra` is which arm.
function AbortDuo.act(game: Game, side: number, action: string, extra: unknown, clock: number): boolean
	if game.isWon or (extra ~= 1 and extra ~= 2) then
		return false
	end
	local index = extra :: number
	if index ~= side and game.manned[index] then
		return false
	end
	if action == "Grip" then
		game.held[index] = clock
	elseif action == "Let" then
		game.held[index] = -10
	end
	return false -- the next step shows it
end

-- What is on the panels, short. The same again is not sent.
local function picture(game: Game): string
	local parts = {}
	for _, arm in game.arms do
		table.insert(parts, `{math.floor(arm.pull * 25)}{arm.mode}{arm.slipsAt - game.clock < AbortPuzzle.SHAKES}`)
	end
	return `{table.concat(parts, " ")} {game.torn} {game.slipped} {game.locked} {game.isLast} {game.manned[1]} {game.manned[2]}`
end

-- Call often. True if the picture changed.
function AbortDuo.step(game: Game, clock: number, isFirst: boolean, isSecond: boolean): boolean
	if game.isWon then
		return false
	end
	local passed = math.clamp(clock - game.clock, 0, 0.5)
	game.clock = clock
	game.manned = { isFirst, isSecond }
	game.haul = if isFirst and isSecond then AbortDuo.HAUL else 1
	local events: { AbortPuzzle.Event } = {}
	for index, arm in game.arms do
		if not game.isLast and game.stopped[index] then
			continue
		end
		local isHeld = (isFirst or isSecond) and clock - game.held[index] < AbortDuo.LAPSE
		AbortPuzzle.stepArm(game, arm, index, passed, isHeld, game.isLast, AbortDuo.GRACE, events)
	end
	for _, event in events do
		if event.kind == "Torn" then
			game.torn += 1
			game.cost += AbortDuo.COST
		elseif event.kind == "Slipped" then
			game.slipped += 1
		elseif event.kind == "Locked" then
			game.locked += 1
			if not game.isLast then
				game.stopped[event.arm] = true
			end
		end
	end
	if game.isLast then
		if game.arms[1].pull >= 1 and game.arms[2].pull >= 1 then
			game.stopped[3] = true
			game.isWon = true
			return true
		end
	elseif game.stopped[1] and game.stopped[2] then
		game.isLast = true
		game.held = { -10, -10 }
		for index = 1, 2 do
			game.arms[index] = AbortPuzzle.newArm(game, clock + AbortPuzzle.BREATH + (index - 1) * 0.6)
		end
	end
	local new = picture(game)
	local isChanged = new ~= game.shared
	game.shared = new
	return isChanged
end

function AbortDuo.share(game: Game): { [string]: any }
	local arms = {}
	for index, arm in game.arms do
		arms[index] = {
			pull = math.round(arm.pull * 100) / 100,
			mode = arm.mode,
			isLoose = arm.pull >= 1 and arm.slipsAt - game.clock < AbortPuzzle.SHAKES,
		}
	end
	return {
		game = "AbortTwo",
		level = game.level,
		arms = arms,
		stopped = game.stopped,
		isLast = game.isLast,
		torn = game.torn,
		slipped = game.slipped,
		locked = game.locked,
		haul = game.haul,
		manned = game.manned,
	}
end

return AbortDuo
