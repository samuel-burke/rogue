--!strict
-- OVERRIDE for two. The rules, with nothing from Roblox in them, so they can be
-- tested outside Studio. The server plays this (server/Crisis.luau) and both
-- panels draw what `share` gives (client/MiniGames/OverrideTwo.luau).
--
-- One player sees nine keys flash in order. The other has the keypad and sees
-- nothing. The one who sees calls the numbers, the other presses them. Each
-- round they swap. From level 3 EON slips a red key into the row, and only the
-- one who sees it knows to leave it out.
--
-- The row flashes over and over, so nobody has to ask for it again. With nobody
-- at one end, the other sees and presses, from memory.

export type Step = { key: number, isFake: boolean }
export type Game = {
	seed: number,
	level: number,
	round: number, -- 1 to OverrideDuo.ROUNDS
	entered: number, -- right keys so far this round
	showAt: number, -- when the row starts flashing. No key counts before that
	wrong: number,
	manned: { boolean },
	-- For the server: seconds to take off the clock, and whether it is won.
	cost: number,
	isWon: boolean,
}

local OverrideDuo = {}

OverrideDuo.ROUNDS = 3
OverrideDuo.LENGTHS = { { 3, 3, 4 }, { 3, 4, 4 }, { 3, 4, 5 }, { 4, 5, 5 }, { 4, 5, 6 } } -- by level
OverrideDuo.STEP = { 0.95, 0.9, 0.82, 0.76, 0.7 } -- seconds a key: long enough to say it
OverrideDuo.PAUSE = 1.3 -- dark, before the row starts again
OverrideDuo.FAKE_FROM = 3
OverrideDuo.WRONG_COST = 3
OverrideDuo.REST = 0.8 -- the keypad is dead this long after a wrong key

local function newRng(seed: number)
	local state = math.floor(seed) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	local rng = {}
	-- Park-Miller. Same numbers on every device for the same seed.
	function rng.next(): number
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
	function rng.int(low: number, high: number): number
		return low + math.floor(rng.next() * (high - low + 1))
	end
	return rng
end

local function tierOf(level: number): number
	return math.clamp(math.floor(level), 1, 5)
end

-- What flashes in a round. The same seed, level and round always give the same.
function OverrideDuo.steps(seed: number, level: number, round: number): { Step }
	local tier = tierOf(level)
	local rng = newRng(seed + tier * 7027 + round * 104729)
	rng.next()
	local length = OverrideDuo.LENGTHS[tier][round]
	local steps: { Step } = {}
	local last = 0
	for _ = 1, length do
		-- Never the same key twice running: two flashes would look like one.
		local key = rng.int(1, 9)
		if key == last then
			key = key % 9 + 1
		end
		table.insert(steps, { key = key, isFake = false })
		last = key
	end
	if tier >= OverrideDuo.FAKE_FROM then
		-- Between two real ones, and not the same as either.
		local at = rng.int(2, length)
		local key = rng.int(1, 9)
		while key == steps[at - 1].key or key == steps[at].key do
			key = key % 9 + 1
		end
		table.insert(steps, at, { key = key, isFake = true })
	end
	return steps
end

-- The keys to press, in order.
function OverrideDuo.code(seed: number, level: number, round: number): { number }
	local code = {}
	for _, step in OverrideDuo.steps(seed, level, round) do
		if not step.isFake then
			table.insert(code, step.key)
		end
	end
	return code
end

-- Who sees the row this round. The other has the keypad.
function OverrideDuo.watcher(round: number): number
	return if round % 2 == 1 then 1 else 2
end

-- Which step is lit, or 0 while it is dark. Lit for most of its time, so two
-- keys in a row are told apart.
function OverrideDuo.lit(level: number, count: number, since: number): number
	local step = OverrideDuo.STEP[tierOf(level)]
	local at = since % (count * step + OverrideDuo.PAUSE)
	local index = math.floor(at / step) + 1
	return if since >= 0 and index <= count and at % step < step * 0.72 then index else 0
end

function OverrideDuo.new(seed: number, level: number, clock: number): Game
	return {
		seed = seed,
		level = tierOf(level),
		round = 1,
		entered = 0,
		showAt = clock,
		wrong = 0,
		manned = { false, false },
		cost = 0,
		isWon = false,
	}
end

-- True while the keypad rests: after a wrong key, and while they swap. So one
-- mistake costs once, however often the key is hit.
function OverrideDuo.isResting(showAt: number, clock: number): boolean
	return clock < showAt
end

-- What a player asked for. True if it changed anything.
function OverrideDuo.act(game: Game, side: number, action: string, extra: unknown, clock: number): boolean
	if game.isWon or action ~= "Key" or type(extra) ~= "number" or extra % 1 ~= 0 or extra < 1 or extra > 9 then
		return false
	end
	local isAlone = not game.manned[3 - side]
	if side == OverrideDuo.watcher(game.round) and not isAlone then
		return false
	elseif OverrideDuo.isResting(game.showAt, clock) then
		return false
	end
	local code = OverrideDuo.code(game.seed, game.level, game.round)
	if extra ~= code[game.entered + 1] then
		game.entered = 0
		game.wrong += 1
		game.cost += OverrideDuo.WRONG_COST
		game.showAt = clock + OverrideDuo.REST
		return true
	end
	game.entered += 1
	if game.entered >= #code then
		if game.round >= OverrideDuo.ROUNDS then
			game.isWon = true
		else
			game.round += 1
			game.entered = 0
			-- A breath, to see that they have swapped.
			game.showAt = clock + 1.6
		end
	end
	return true
end

-- Call often. True if the picture changed.
function OverrideDuo.step(game: Game, clock: number, isFirst: boolean, isSecond: boolean): boolean
	local isChanged = game.manned[1] ~= isFirst or game.manned[2] ~= isSecond
	-- It starts again for whoever just came to watch it.
	local watcher = OverrideDuo.watcher(game.round)
	local isHere = if watcher == 1 then isFirst else isSecond
	if isHere and not game.manned[watcher] and game.entered == 0 then
		game.showAt = clock + 0.6
	end
	game.manned = { isFirst, isSecond }
	return isChanged
end

-- The picture for both panels. The panels make the row from the seed.
function OverrideDuo.share(game: Game): { [string]: any }
	return {
		game = "OverrideTwo",
		seed = game.seed,
		level = game.level,
		round = game.round,
		entered = game.entered,
		showAt = game.showAt,
		wrong = game.wrong,
		manned = game.manned,
	}
end

return OverrideDuo
