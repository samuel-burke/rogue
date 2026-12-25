--!strict
-- HIDDEN DRONES for two. The rules, with nothing from Roblox in them, so they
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
-- EON's drones fight back. The first one that is about to be hit jams both scopes,
-- once, and hides under a real plane's callsign. And one left alone for long breaks
-- off and dives at the base: both see it come, and it still takes a lock and a
-- missile. If it gets there it costs time and the tubes, and the next one flies
-- where it was.
--
-- With nobody at one end the other works both, more slowly: a lone spotter's
-- launcher fires by itself, and a lone gunner is shown the echoes now and then.

local RadarPuzzle = require("./RadarPuzzle")

export type Shot = { id: number, target: number, at: number, lands: number, tube: number }
export type News = { n: number, kind: string, target: number } -- kind: "Splash", "Mayday", "Lost", "Jam", "Dive", "Struck"
export type Dive = { target: number, at: number, lands: number }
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
	trades: { { number } }, -- { from, to }: whose place a drone has taken, in order
	dive: Dive?, -- the one that is coming for the base
	diveAt: number, -- when the next one does
	dives: number,
	hurt: { [number]: boolean }, -- real planes that were shot at
	-- For the server: seconds to take off the clock, and whether it is won.
	cost: number,
	isWon: boolean,
}

local RadarDuo = {}

RadarDuo.TURN = { 3.2, 3.0, 2.8, 2.5, 2.3 } -- by level
RadarDuo.FLIGHT_SECONDS = 1.5
RadarDuo.DODGE_AT = 0.6 -- how far along a shot EON jams
RadarDuo.CIVILIAN_AT = 0.85 -- and one at a real plane goes off beside it
RadarDuo.TUBES = 2
RadarDuo.RELOAD_SECONDS = 3.5
RadarDuo.LINK_SECONDS = 4
RadarDuo.CIVILIAN_COST = 8
RadarDuo.STRUCK_COST = 4
RadarDuo.DIVE_AFTER = { 13, 12, 11, 10, 9 } -- by level
RadarDuo.DIVE_SECONDS = { 8, 7.5, 7, 6.5, 6 }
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
		trades = {},
		dive = nil,
		diveAt = clock + RadarDuo.DIVE_AFTER[tier],
		dives = 0,
		hurt = {},
		cost = 0,
		isWon = false,
	}
end

local function tell(game: Game, kind: string, target: number)
	game.news = { n = game.news.n + 1, kind = kind, target = target }
end

-- A flight that is on the scope and can still be shot at. A plane that has called
-- mayday is known to be one.
local function isUp(game: Game, index: unknown): boolean
	return type(index) == "number" and game.puzzle.flights[index] ~= nil and not game.down[index] and not game.hurt[index]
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

-- Nothing goes up for a while.
local function emptyTubes(game: Game, clock: number)
	for tube, readyAt in game.tubes do
		game.tubes[tube] = math.max(readyAt, clock + RadarDuo.RELOAD_SECONDS)
	end
end

-- The drone about to be hit is somebody else. True if there was anybody to be.
local function dodge(game: Game, ghost: number): boolean
	if #game.trades > 0 or (game.dive and game.dive.target == ghost) then
		return false
	end
	local real = {}
	for index, flight in game.puzzle.flights do
		if not flight.isGhost and not game.hurt[index] and not RadarDuo.isAimedAt(game, index) then
			table.insert(real, index)
		end
	end
	local to = real[game.seed % math.max(#real, 1) + 1]
	if not to or not RadarPuzzle.trade(game.puzzle, ghost, to) then
		return false
	end
	table.insert(game.trades, { ghost, to })
	return true
end

-- One breaks off, one gets there. True if anything happened.
local function stepDive(game: Game, clock: number): boolean
	local dive = game.dive
	if dive then
		-- What is already on its way to it may still get there first.
		if clock < dive.lands or RadarDuo.isAimedAt(game, dive.target) then
			return false
		end
		game.dive = nil
		game.diveAt = clock + RadarDuo.DIVE_AFTER[game.level]
		game.cost += RadarDuo.STRUCK_COST
		emptyTubes(game, clock)
		if game.lock == dive.target then
			setLock(game, 0, clock)
		end
		tell(game, "Struck", dive.target)
		return true
	elseif clock < game.diveAt then
		return false
	end
	local free = {}
	for index, flight in game.puzzle.flights do
		if flight.isGhost and not game.down[index] and not RadarDuo.isAimedAt(game, index) then
			table.insert(free, index)
		end
	end
	if #free == 0 then
		return false
	end
	game.dives += 1
	local target = free[(game.seed + game.dives) % #free + 1]
	game.dive = { target = target, at = clock, lands = clock + RadarDuo.DIVE_SECONDS[game.level] }
	tell(game, "Dive", target)
	return true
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
		if not isGhost and isLocked and clock >= shot.at + RadarDuo.FLIGHT_SECONDS * RadarDuo.CIVILIAN_AT then
			-- The lock goes too, and the plane has to come down where it can.
			table.remove(game.shots, at)
			setLock(game, 0, clock)
			game.hurt[shot.target] = true
			game.cost += RadarDuo.CIVILIAN_COST
			emptyTubes(game, clock)
			tell(game, "Mayday", shot.target)
			isChanged = true
		elseif isGhost and isLocked and clock >= shot.at + RadarDuo.FLIGHT_SECONDS * RadarDuo.DODGE_AT and dodge(game, shot.target) then
			table.remove(game.shots, at)
			setLock(game, 0, clock)
			-- Time to look again before the next one comes down.
			game.diveAt = math.max(game.diveAt, clock + game.turn * 2)
			tell(game, "Jam", shot.target)
			isChanged = true
		elseif clock >= shot.lands then
			table.remove(game.shots, at)
			if isLocked and isGhost then
				game.down[shot.target] = true
				if game.dive and game.dive.target == shot.target then
					game.dive = nil
					game.diveAt = clock + RadarDuo.DIVE_AFTER[game.level]
				end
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
	if not game.isWon then
		isChanged = stepDive(game, clock) or isChanged
	end
	return isChanged
end

-- The picture for both panels. The panels make the flights from the seed.
function RadarDuo.share(game: Game): { [string]: any }
	local down, hurt = {}, {}
	for index in game.puzzle.flights do
		if game.hurt[index] then
			table.insert(hurt, index)
		end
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
		trades = game.trades,
		dive = game.dive,
		hurt = hurt,
	}
end

return RadarDuo
