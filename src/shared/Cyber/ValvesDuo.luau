--!strict
-- PRESSURE for two. The rules, with nothing from Roblox in them, so they can be
-- tested outside Studio. The server plays this (server/Crisis.luau) and both
-- panels draw what `share` gives (client/MiniGames/ValvesTwo.luau).
--
-- A big wheel at each console, and both have to be wound shut. When a pipe
-- surges its wheel kicks back and undoes some of the work, unless the hands are
-- off it. But the gauge for one player's pipe is on the other player's screen.
-- So each winds blind and watches for the other: "let go!"
--
-- With nobody at one end, the other sees both gauges and winds either wheel.

export type Wheel = {
	turned: number,
	mode: string, -- "Calm", "Warn", "Surge" or "Shut"
	modeEnds: number,
	windAt: number, -- when it was last wound
	isKicked: boolean, -- already, in this surge
	kicks: number,
	surges: number,
}
export type Game = {
	seed: number,
	level: number,
	need: number, -- turns to shut one
	wheels: { Wheel }, -- by side
	manned: { boolean },
	steppedAt: number,
	-- For the server: seconds to take off the clock, and whether it is won.
	cost: number,
	isWon: boolean,
}

local ValvesDuo = {}

ValvesDuo.TURNS = { 5, 6, 7, 8, 9 } -- by level
ValvesDuo.CALM = { 5.5, 5, 4.5, 4, 3.6 } -- seconds between surges, about
ValvesDuo.WARN_SECONDS = 1.7 -- time to say it and to hear it
ValvesDuo.SURGE_SECONDS = 1.3
ValvesDuo.GRACE = 0.25 -- of a surge, before it kicks
ValvesDuo.KICK = 1.2 -- turns
ValvesDuo.KICK_COST = 2
ValvesDuo.FASTEST = 1.2 -- turns a second

local function newRng(seed: number)
	local state = math.floor(seed) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	-- Park-Miller. Same numbers on every device for the same seed.
	return function(): number
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
end

-- How long a wheel is calm before its next surge.
local function calm(game: Game, side: number): number
	local wheel = game.wheels[side]
	local random = newRng(game.seed + side * 6011 + wheel.surges * 389)
	random()
	return ValvesDuo.CALM[game.level] * (0.7 + 0.6 * random())
end

function ValvesDuo.new(seed: number, level: number, clock: number): Game
	local tier = math.clamp(math.floor(level), 1, 5)
	local game: Game = {
		seed = seed,
		level = tier,
		need = ValvesDuo.TURNS[tier],
		wheels = {},
		manned = { false, false },
		steppedAt = clock,
		cost = 0,
		isWon = false,
	}
	for side = 1, 2 do
		game.wheels[side] = {
			turned = 0,
			mode = "Calm",
			modeEnds = 0,
			windAt = 0,
			isKicked = false,
			kicks = 0,
			surges = 0,
		}
		game.wheels[side].modeEnds = clock + calm(game, side)
	end
	return game
end

-- What a player asked for: "Wind" their own wheel, or "WindOther" when nobody
-- is at it. `extra` is how far, in turns. True if it changed anything.
function ValvesDuo.act(game: Game, side: number, action: string, extra: unknown, clock: number): boolean
	-- The last test is for a number that is not one.
	if game.isWon or type(extra) ~= "number" or extra ~= extra or extra <= 0 then
		return false
	end
	local at = side
	if action == "WindOther" and not game.manned[3 - side] then
		at = 3 - side
	elseif action ~= "Wind" then
		return false
	end
	local wheel = game.wheels[at]
	if wheel.mode == "Shut" then
		return false
	end
	if wheel.mode == "Surge" then
		wheel.windAt = clock
		if wheel.isKicked or wheel.modeEnds - clock > ValvesDuo.SURGE_SECONDS - ValvesDuo.GRACE then
			return false
		end
		wheel.isKicked = true
		wheel.kicks += 1
		wheel.turned = math.max(0, wheel.turned - ValvesDuo.KICK)
		game.cost += ValvesDuo.KICK_COST
		return true
	end
	-- No faster than hands can, however much is asked for.
	local most = math.clamp(clock - wheel.windAt, 0, 0.5) * ValvesDuo.FASTEST
	wheel.windAt = clock
	wheel.turned += math.min(extra, most)
	if wheel.turned >= game.need then
		wheel.turned = game.need
		wheel.mode = "Shut"
		game.isWon = game.wheels[1].mode == "Shut" and game.wheels[2].mode == "Shut"
	end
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
		for _, wheel in game.wheels do
			wheel.modeEnds += passed
		end
		return isChanged
	end
	for side, wheel in game.wheels do
		if wheel.mode ~= "Shut" and clock >= wheel.modeEnds then
			if wheel.mode == "Calm" then
				wheel.mode, wheel.modeEnds = "Warn", clock + ValvesDuo.WARN_SECONDS
			elseif wheel.mode == "Warn" then
				wheel.mode, wheel.modeEnds = "Surge", clock + ValvesDuo.SURGE_SECONDS
				wheel.isKicked = false
				wheel.surges += 1
			else
				wheel.mode, wheel.modeEnds = "Calm", clock + calm(game, side)
			end
			isChanged = true
		end
	end
	return isChanged
end

function ValvesDuo.share(game: Game): { [string]: any }
	local wheels = {}
	for side, wheel in game.wheels do
		wheels[side] = {
			turned = math.round(wheel.turned * 100) / 100,
			mode = wheel.mode,
			kicks = wheel.kicks,
		}
	end
	return {
		game = "ValvesTwo",
		level = game.level,
		need = game.need,
		wheels = wheels,
		manned = game.manned,
	}
end

return ValvesDuo
