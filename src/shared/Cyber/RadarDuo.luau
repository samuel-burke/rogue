--!strict
-- GHOST FLIGHTS for two. The rules, with nothing from Roblox in them, so they
-- can be tested outside Studio. The server plays this (server/Crisis.luau) and
-- both panels draw what `share` gives (client/MiniGames/RadarTwo.luau).
--
-- Side 1 is the spotter, at the radar: sees the echoes, so knows the ghosts,
-- and holds the lock on one tag at a time. Side 2 is the gunner, at the
-- launcher: sees plain tags and fires. A missile rides the spotter's lock all
-- the way in, so it only hits what is still locked when it gets there.
--
-- The gunner is told at once THAT something is locked, but WHICH only after
-- LINK_SECONDS. Saying the callsign out loud is quicker. Nobody has to.
--
-- With nobody at one end the other works both, more slowly: a lone spotter's
-- launcher fires by itself, and a lone gunner is shown the echoes now and then.

local RadarPuzzle = require("./RadarPuzzle")

export type Shot = { id: number, target: number, at: number, lands: number, tube: number }
export type News = { n: number, kind: string, target: number } -- kind: "Splash", "Abort", "Lost"
export type Game = {
	seed: number,
	level: number,
	puzzle: RadarPuzzle.Puzzle,
	began: number,
	turn: number, -- seconds for one turn of the sweep
	lock: number, -- the locked flight, 0 for none
	lockAt: number,
	down: { [number]: boolean },
	shots: { Shot },
	tubes: { number }, -- when each is loaded again
	nextShot: number,
	news: News,
	manned: { boolean },
	-- For the server: seconds to take off the clock, and whether it is won.
	cost: number,
	isWon: boolean,
}

local RadarDuo = {}

RadarDuo.TURN = { 3.2, 3.0, 2.8, 2.5, 2.3 } -- by level
RadarDuo.FLIGHT_SECONDS = 1.5
RadarDuo.ABORT_AT = 0.6 -- how far along a shot at a real plane is called off
RadarDuo.TUBES = 2
RadarDuo.RELOAD_SECONDS = 3.5
RadarDuo.LINK_SECONDS = 4
RadarDuo.ABORT_COST = 6
RadarDuo.AUTO_FIRE_SECONDS = 1.2

function RadarDuo.new(seed: number, level: number, clock: number): Game
	local tier = math.clamp(math.floor(level), 1, 5)
	return {
		seed = seed,
		level = tier,
		puzzle = RadarPuzzle.generate(seed, tier),
		began = clock,
		turn = RadarDuo.TURN[tier],
		lock = 0,
		lockAt = clock,
		down = {},
		shots = {},
		tubes = table.create(RadarDuo.TUBES, clock),
		nextShot = 1,
		news = { n = 0, kind = "", target = 0 },
		manned = { false, false },
		cost = 0,
		isWon = false,
	}
end

local function tell(game: Game, kind: string, target: number)
	game.news = { n = game.news.n + 1, kind = kind, target = target }
end

-- A flight that is on the scope and can still be shot at.
local function isUp(game: Game, index: unknown): boolean
	return type(index) == "number" and game.puzzle.flights[index] ~= nil and not game.down[index]
end

function RadarDuo.isAimedAt(game: Game, index: number): boolean
	for _, shot in game.shots do
		if shot.target == index then
			return true
		end
	end
	return false
end

local function setLock(game: Game, index: number, clock: number)
	if game.lock ~= index then
		game.lock = index
		game.lockAt = clock
	end
end

-- Sends one up from a loaded tube. True if there was one.
local function launch(game: Game, index: number, clock: number): boolean
	if RadarDuo.isAimedAt(game, index) then
		return false
	end
	for tube, readyAt in game.tubes do
		if clock >= readyAt then
			game.tubes[tube] = clock + RadarDuo.RELOAD_SECONDS
			table.insert(game.shots, {
				id = game.nextShot,
				target = index,
				at = clock,
				lands = clock + RadarDuo.FLIGHT_SECONDS,
				tube = tube,
			})
			game.nextShot += 1
			return true
		end
	end
	return false
end

-- What a player asked for. True if it changed anything.
function RadarDuo.act(game: Game, side: number, action: string, extra: unknown, clock: number): boolean
	if game.isWon or not isUp(game, extra) then
		return false
	end
	local index = extra :: number
	if action == "Lock" and side == 1 then
		-- The same tag again lets it go.
		setLock(game, if game.lock == index then 0 else index, clock)
		return true
	elseif action == "Fire" and side == 2 then
		if not launch(game, index, clock) then
			return false
		end
		if not game.manned[1] then
			setLock(game, index, clock)
		end
		return true
	end
	return false
end

-- Call often. True if the picture changed.
function RadarDuo.step(game: Game, clock: number, isSpotter: boolean, isGunner: boolean): boolean
	if game.isWon then
		return false
	end
	local isChanged = game.manned[1] ~= isSpotter or game.manned[2] ~= isGunner
	game.manned = { isSpotter, isGunner }
	-- Nobody at the launcher: it follows the lock by itself, a little late.
	if isSpotter and not isGunner and game.lock > 0 and clock - game.lockAt >= RadarDuo.AUTO_FIRE_SECONDS then
		isChanged = launch(game, game.lock, clock) or isChanged
	end
	for at = #game.shots, 1, -1 do
		local shot = game.shots[at]
		local isLocked = game.lock == shot.target
		local isGhost = RadarPuzzle.isGhost(game.puzzle, shot.target)
		if not isGhost and isLocked and clock >= shot.at + RadarDuo.FLIGHT_SECONDS * RadarDuo.ABORT_AT then
			-- Called off in time. The lock goes too, or it would be shot at again.
			table.remove(game.shots, at)
			setLock(game, 0, clock)
			game.cost += RadarDuo.ABORT_COST
			tell(game, "Abort", shot.target)
			isChanged = true
		elseif clock >= shot.lands then
			table.remove(game.shots, at)
			if isLocked and isGhost then
				game.down[shot.target] = true
				setLock(game, 0, clock)
				tell(game, "Splash", shot.target)
				if RadarPuzzle.left(game.puzzle, game.down) == 0 then
					game.isWon = true
				end
			else
				tell(game, "Lost", shot.target)
			end
			isChanged = true
		end
	end
	return isChanged
end

-- The picture for both panels. The panels make the flights from the seed.
function RadarDuo.share(game: Game): { [string]: any }
	local down = {}
	for index in game.puzzle.flights do
		if game.down[index] then
			table.insert(down, index)
		end
	end
	return {
		game = "RadarTwo",
		seed = game.seed,
		level = game.level,
		began = game.began,
		turn = game.turn,
		lock = game.lock,
		lockAt = game.lockAt,
		down = down,
		shots = game.shots,
		tubes = game.tubes,
		news = game.news,
		manned = game.manned,
	}
end

return RadarDuo
