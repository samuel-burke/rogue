--!strict
-- CODE LOCK for two. The rules, with nothing from Roblox in them, so they can be
-- tested outside Studio. The server plays this (server/Crisis.luau) and both
-- panels draw what `share` gives (client/MiniGames/DecryptTwo.luau).
--
-- Four letter wheels, two at each console, all turning. A wheel has to be
-- stopped on its letter, but the letters for one player's wheels are only on the
-- other player's screen. So each reads out what the other needs. From level 3
-- the lock changes the letters of the wheels still turning every so often.
--
-- With nobody at one end, the other sees all the letters and works all four.

export type Wheel = {
	letters: { string },
	seconds: number, -- time each letter stays in the window
	offset: number,
	target: number, -- its place on the wheel, 1 to #letters
	before: number, -- the target before the last change, or 0
	beforeUntil: number, -- it still counts until then
	stopped: number, -- the letter it was stopped on, or 0
	jamUntil: number,
}
export type Game = {
	seed: number,
	level: number,
	began: number,
	wheels: { Wheel }, -- 1 and 2 are side 1's, 3 and 4 are side 2's
	changes: number, -- how often the letters have changed
	changeAt: number,
	wrong: number,
	manned: { boolean },
	steppedAt: number,
	-- For the server: seconds to take off the clock, and whether it is won.
	cost: number,
	isWon: boolean,
}

local DecryptDuo = {}

DecryptDuo.GLYPHS = "ACEFHJKLMNPRTUVXY3479" -- no pairs that look alike
DecryptDuo.LETTERS = { 5, 5, 6, 6, 7 } -- on each wheel, by level
DecryptDuo.SECONDS = { 1.1, 1.0, 0.9, 0.82, 0.75 }
DecryptDuo.CHANGE = { 0, 0, 16, 14, 12 } -- seconds between new letters. 0: never
DecryptDuo.LATE = 0.45 -- a press is still good this long after its letter has gone: it had to travel
DecryptDuo.JAM_SECONDS = 0.7
DecryptDuo.WRONG_COST = 3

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

-- The wheels as they are at the start. The panels make the letters from this.
function DecryptDuo.generate(seed: number, level: number): { Wheel }
	local tier = math.clamp(math.floor(level), 1, 5)
	local rng = newRng(seed + tier * 3571)
	rng.next()
	local count = DecryptDuo.LETTERS[tier]
	local wheels: { Wheel } = {}
	for index = 1, 4 do
		local pool = string.split(DecryptDuo.GLYPHS, "")
		local letters = {}
		for _ = 1, count do
			table.insert(letters, table.remove(pool, rng.int(1, #pool)) :: string)
		end
		wheels[index] = {
			letters = letters,
			seconds = DecryptDuo.SECONDS[tier] * (0.94 + 0.05 * index),
			offset = rng.int(0, count - 1),
			target = rng.int(1, count),
			before = 0,
			beforeUntil = 0,
			stopped = 0,
			jamUntil = 0,
		}
	end
	return wheels
end

function DecryptDuo.sideOf(wheel: number): number
	return if wheel <= 2 then 1 else 2
end

-- How many letters have gone by. The whole part is the one in the window.
function DecryptDuo.turned(wheel: Wheel, began: number, clock: number): number
	return math.max(0, clock - began) / wheel.seconds + wheel.offset
end

-- The letter in the window, 1 to #letters.
function DecryptDuo.inWindow(wheel: Wheel, began: number, clock: number): number
	return math.floor(DecryptDuo.turned(wheel, began, clock)) % #wheel.letters + 1
end

function DecryptDuo.new(seed: number, level: number, clock: number): Game
	local tier = math.clamp(math.floor(level), 1, 5)
	local change = DecryptDuo.CHANGE[tier]
	return {
		seed = seed,
		level = tier,
		began = clock,
		wheels = DecryptDuo.generate(seed, tier),
		changes = 0,
		changeAt = if change > 0 then clock + change else 0,
		wrong = 0,
		manned = { false, false },
		steppedAt = clock,
		cost = 0,
		isWon = false,
	}
end

-- What a player asked for. `extra` is the wheel times 100 plus the letter they
-- saw in its window. True if it changed anything.
function DecryptDuo.act(game: Game, side: number, action: string, extra: unknown, clock: number): boolean
	if game.isWon or action ~= "Stop" or type(extra) ~= "number" or extra % 1 ~= 0 then
		return false
	end
	local index, letter = extra // 100, extra % 100
	local wheel = game.wheels[index]
	if not wheel or wheel.stopped > 0 or clock < wheel.jamUntil or not wheel.letters[letter] then
		return false
	elseif DecryptDuo.sideOf(index) ~= side and game.manned[3 - side] then
		return false
	end
	-- They can only stop it on what was really there a moment ago.
	if letter ~= DecryptDuo.inWindow(wheel, game.began, clock)
		and letter ~= DecryptDuo.inWindow(wheel, game.began, clock - DecryptDuo.LATE)
		and letter ~= DecryptDuo.inWindow(wheel, game.began, clock + 0.1)
	then
		return false
	end
	-- Right when they pressed it, and the letters changed on the way here.
	if letter == wheel.before and clock <= wheel.beforeUntil then
		wheel.target = letter
	end
	if letter ~= wheel.target then
		wheel.jamUntil = clock + DecryptDuo.JAM_SECONDS
		game.wrong += 1
		game.cost += DecryptDuo.WRONG_COST
		return true
	end
	wheel.stopped = letter
	for _, other in game.wheels do
		if other.stopped == 0 then
			return true
		end
	end
	game.isWon = true
	return true
end

-- Call often. True if the picture changed.
function DecryptDuo.step(game: Game, clock: number, isFirst: boolean, isSecond: boolean): boolean
	if game.isWon then
		return false
	end
	local isChanged = game.manned[1] ~= isFirst or game.manned[2] ~= isSecond
	game.manned = { isFirst, isSecond }
	local passed = math.max(0, clock - game.steppedAt)
	game.steppedAt = clock
	if game.changeAt > 0 then
		if not (isFirst and isSecond) then
			-- One pair of eyes has enough to do.
			game.changeAt += passed
			isChanged = true
		elseif clock >= game.changeAt then
			game.changes += 1
			game.changeAt = clock + DecryptDuo.CHANGE[game.level]
			for index, wheel in game.wheels do
				if wheel.stopped == 0 then
					local by = newRng(game.seed + game.changes * 911 + index * 37)
					by.next()
					wheel.before = wheel.target
					wheel.beforeUntil = clock + DecryptDuo.LATE
					-- Never the same letter again.
					wheel.target = (wheel.target - 1 + by.int(1, #wheel.letters - 1)) % #wheel.letters + 1
				end
			end
			isChanged = true
		end
	end
	return isChanged
end

-- The picture for both panels. The panels make the wheels from the seed.
function DecryptDuo.share(game: Game): { [string]: any }
	local want, stopped = {}, {}
	for index, wheel in game.wheels do
		want[index], stopped[index] = wheel.target, wheel.stopped
	end
	return {
		game = "DecryptTwo",
		seed = game.seed,
		level = game.level,
		began = game.began,
		want = want,
		stopped = stopped,
		changes = game.changes,
		changeAt = math.round(game.changeAt * 10) / 10,
		wrong = game.wrong,
		manned = game.manned,
	}
end

return DecryptDuo
