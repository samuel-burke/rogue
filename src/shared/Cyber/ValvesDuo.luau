--!strict
-- PRESSURE for two. The rules, with nothing from Roblox in them, so they can be
-- tested outside Studio. The server plays this (server/Crisis.luau) and both
-- panels draw what `share` gives (client/MiniGames/ValvesTwo.luau).
--
-- Three pipes out of one main (WaterBalance.luau): one wheel at each console, and a
-- third pipe that nobody has a wheel for. What a wheel keeps out of its own pipe goes
-- into the two others, and all three have to stand in their bands together. But the
-- gauge of one player's pipe is on the other player's screen. So each winds blind and
-- reads for the other, and whatever one of them does moves what the other one reads.
--
-- EON fights for it. Each time the three stand it sends a surge down the main. In between
-- it turns back a wheel that nobody holds. That is coming for a while before it does, on
-- the other player's screen, and a hand on the wheel stops it. And while both wheels are
-- held it goes for the third pipe, which nobody can hold: then both have to follow.
--
-- With nobody at one end, the other sees all the gauges and winds either wheel.

local WaterBalance = require("./WaterBalance")

export type Wheel = {
	mode: string, -- "Calm", "Warn" or "Eon"
	modeEnds: number,
	windAt: number, -- when it was last wound or held
}
export type Game = {
	seed: number,
	level: number,
	water: WaterBalance.Water,
	random: () -> number,
	wheels: { Wheel }, -- by side, and the third pipe, that only EON turns
	lamps: number, -- how often it has to be balanced
	lit: number,
	standing: number, -- seconds all three stand by now
	handAt: number, -- EON's next hand
	kicks: number, -- wheels it turned back
	bursts: number,
	manned: { boolean },
	steppedAt: number,
	-- For the server: seconds to take off the clock, and whether it is won.
	cost: number,
	isWon: boolean,
}

local ValvesDuo = {}

ValvesDuo.MIDDLE = 3 -- the pipe without a wheel
-- All by level.
ValvesDuo.LAMPS = { 3, 3, 3, 3, 3 }
ValvesDuo.HALF = { 0.072, 0.07, 0.07, 0.068, 0.066 } -- half a band
ValvesDuo.LEAST = { 0.6, 0.6, 0.6, 0.6, 0.6 } -- turns on each wheel
ValvesDuo.MOST = { 1.3, 1.3, 1.3, 1.4, 1.4 }
ValvesDuo.EVERY = { 4.8, 4.7, 4.5, 4.2, 4 } -- seconds between EON's hands, about
ValvesDuo.BACK = { 0.6, 0.65, 0.7, 0.75, 0.8 } -- turns it takes back
ValvesDuo.WARN_SECONDS = 1.8 -- time to say it, to hear it and to take hold
ValvesDuo.HOLD = 1 -- how long the three have to stand
ValvesDuo.GRIP = 0.6 -- a hand is on a wheel for this long after it was last heard of
ValvesDuo.EON_SPEED = 0.7 -- turns a second
ValvesDuo.FASTEST = 1.2
ValvesDuo.BURST = 0.98 -- of a gauge
ValvesDuo.BURST_COST = 2

local function calm(game: Game)
	for _, wheel in game.wheels do
		wheel.mode = "Calm"
	end
end

local function upset(game: Game, clock: number)
	WaterBalance.upset(game.water, game.random, ValvesDuo.LEAST[game.level], ValvesDuo.MOST[game.level], ValvesDuo.MIDDLE)
	calm(game)
	game.standing = 0
	game.handAt = clock + ValvesDuo.EVERY[game.level] * (0.6 + 0.5 * game.random())
end

function ValvesDuo.new(seed: number, level: number, clock: number): Game
	local tier = math.clamp(math.floor(level), 1, 5)
	local random = WaterBalance.rng(seed)
	for _ = 1, 3 do
		random()
	end
	local game: Game = {
		seed = seed,
		level = tier,
		water = WaterBalance.new(random, ValvesDuo.HALF[tier]),
		random = random,
		wheels = {},
		lamps = ValvesDuo.LAMPS[tier],
		lit = 0,
		standing = 0,
		handAt = 0,
		kicks = 0,
		bursts = 0,
		manned = { false, false },
		steppedAt = clock,
		cost = 0,
		isWon = false,
	}
	for side = 1, 3 do
		game.wheels[side] = { mode = "Calm", modeEnds = 0, windAt = -10 }
	end
	upset(game, clock)
	return game
end

function ValvesDuo.isHeld(game: Game, side: number, clock: number): boolean
	return clock - game.wheels[side].windAt < ValvesDuo.GRIP
end

-- What a player asked for: "Wind" their own wheel, or "WindOther" when nobody
-- is at it. `extra` is how far, in turns: more than 0 to the right, which is shut, less
-- than 0 to the left. 0 only holds it. True if it changed anything.
function ValvesDuo.act(game: Game, side: number, action: string, extra: unknown, clock: number): boolean
	-- The last test is for a number that is not one.
	if game.isWon or type(extra) ~= "number" or extra ~= extra then
		return false
	end
	local at = side
	if action == "WindOther" and not game.manned[3 - side] then
		at = 3 - side
	elseif action ~= "Wind" then
		return false
	end
	local wheel = game.wheels[at]
	-- No faster than hands can, however much is asked for.
	local most = math.clamp(clock - wheel.windAt, 0, 0.5) * ValvesDuo.FASTEST
	wheel.windAt = clock
	local turns = math.clamp(extra, -most, most)
	if turns == 0 then
		return false
	end
	WaterBalance.wind(game.water, at, turns)
	return true
end

-- Call often. True if the picture changed.
function ValvesDuo.step(game: Game, clock: number, isFirst: boolean, isSecond: boolean): boolean
	if game.isWon then
		return false
	end
	local isChanged = game.manned[1] ~= isFirst or game.manned[2] ~= isSecond
	game.manned = { isFirst, isSecond }
	local passed = math.max(0, clock - game.steppedAt)
	game.steppedAt = clock
	if not isFirst and not isSecond then
		-- Nobody is looking: it waits.
		game.handAt += passed
		for _, wheel in game.wheels do
			wheel.modeEnds += passed
		end
		return isChanged
	end

	-- EON's hand, on a wheel nobody holds just then.
	if clock >= game.handAt then
		-- Somebody alone has two wheels to mind, so it comes less often.
		local isPair = isFirst and isSecond
		game.handAt = clock + ValvesDuo.EVERY[game.level] * (0.8 + 0.4 * game.random()) * (if isPair then 1 else 1.4)
		local side = if game.random() < 0.5 then 1 else 2
		side = if ValvesDuo.isHeld(game, side, clock) then 3 - side else side
		side = if ValvesDuo.isHeld(game, side, clock) then ValvesDuo.MIDDLE else side
		local wheel = game.wheels[side]
		if wheel.mode == "Calm" then
			wheel.mode, wheel.modeEnds = "Warn", clock + ValvesDuo.WARN_SECONDS
			isChanged = true
		end
	end
	for side, wheel in game.wheels do
		if wheel.mode == "Calm" then
			continue
		elseif ValvesDuo.isHeld(game, side, clock) then
			wheel.mode = "Calm"
		elseif wheel.mode == "Warn" and clock >= wheel.modeEnds then
			wheel.mode, wheel.modeEnds = "Eon", clock + ValvesDuo.BACK[game.level] / ValvesDuo.EON_SPEED
			game.kicks += 1
		elseif wheel.mode == "Eon" then
			-- It opens them. From a pipe that is full already it takes water instead.
			local way = if WaterBalance.off(game.water, side) > 0.15 or WaterBalance.pressure(game.water, side) > 0.8 then 1 else -1
			WaterBalance.wind(game.water, side, way * ValvesDuo.EON_SPEED * math.min(passed, 0.5))
			if clock >= wheel.modeEnds then
				wheel.mode = "Calm"
			end
		else
			continue
		end
		isChanged = true
	end

	for pipe = 1, WaterBalance.PIPES do
		if WaterBalance.pressure(game.water, pipe) >= ValvesDuo.BURST then
			game.bursts += 1
			game.cost += ValvesDuo.BURST_COST
			game.water.turned = { 0, 0, 0 }
			upset(game, clock)
			return true
		end
	end
	local was = game.standing
	game.standing = if WaterBalance.isBalanced(game.water) then game.standing + passed else 0
	if game.standing >= ValvesDuo.HOLD then
		game.lit += 1
		if game.lit >= game.lamps then
			game.isWon = true
			calm(game)
		else
			upset(game, clock)
		end
		return true
	end
	return isChanged or (was > 0) ~= (game.standing > 0)
end

local function hundredth(value: number): number
	return math.round(value * 100) / 100
end

function ValvesDuo.share(game: Game): { [string]: any }
	local wheels, pipes = {}, {}
	for side, wheel in game.wheels do
		wheels[side] = { turned = hundredth(game.water.turned[side]), mode = wheel.mode }
	end
	for pipe = 1, WaterBalance.PIPES do
		pipes[pipe] = {
			at = math.round(WaterBalance.pressure(game.water, pipe) * 1000) / 1000,
			target = math.round(game.water.target[pipe] * 1000) / 1000,
			isIn = WaterBalance.isIn(game.water, pipe),
		}
	end
	return {
		game = "ValvesTwo",
		level = game.level,
		half = game.water.half,
		wheels = wheels,
		pipes = pipes,
		lamps = game.lamps,
		lit = game.lit,
		bursts = game.bursts,
		kicks = game.kicks,
		manned = game.manned,
	}
end

return ValvesDuo
