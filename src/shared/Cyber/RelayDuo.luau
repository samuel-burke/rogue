--!strict
-- RELAY for two. The rules, with nothing from Roblox in them, so they can be tested
-- outside Studio. The server plays this (server/Crisis.luau) and both panels draw what
-- `share` gives (client/MiniGames/RelayTwo.luau).
--
-- The board of RelayPuzzle.luau, with every other piece in the hands of the other player.
-- So a line takes both. Once it is joined a call goes along it, and EON takes hold of a
-- piece ahead of it. That shows only on the screen of the one who cannot do anything about
-- it: they have to say which, and the other one's press holds it. A piece EON does turn
-- cuts the call off, and it has to be laid and sent again.
--
-- With nobody at one end, the other sees everything and turns every piece.

local RelayPuzzle = require("./RelayPuzzle")

export type Call = { index: number, side: number, movesAt: number, waits: number, line: { number } }
export type Grip = { index: number, at: number }
export type Game = {
	level: number,
	random: () -> number,
	board: RelayPuzzle.Board,
	burns: { number },
	call: Call?,
	grip: Grip?,
	hands: number, -- left for this call
	handAt: number,
	creepAt: number,
	calls: number, -- that have to arrive
	through: number,
	kicks: number, -- pieces EON turned
	held: number, -- and those it could not
	lost: number, -- calls cut off
	manned: { boolean },
	steppedAt: number,
	-- For the server: seconds to take off the clock, and whether it is won.
	cost: number,
	isWon: boolean,
}

local RelayDuo = {}

-- All by level.
RelayDuo.CALLS = { 2, 3, 3, 3, 3 }
RelayDuo.LEAST = { 3, 4, 4, 5, 5 } -- presses for the first line
RelayDuo.MOST = { 5, 6, 6, 7, 7 }
RelayDuo.HOP = { 0.8, 0.75, 0.7, 0.65, 0.62 } -- seconds a call takes for one piece
RelayDuo.HANDS = { 1, 2, 2, 2, 2 } -- pieces EON goes for with each call
RelayDuo.WARN = { 2.4, 2.2, 2.1, 2, 1.9 } -- time to see it, say it, hear it and press
RelayDuo.CREEP = { 0, 0, 7, 6, 5 } -- seconds between those it goes for while the line is laid, or 0
RelayDuo.AFTER_LEAST, RelayDuo.AFTER_MOST = 2, 4
RelayDuo.PATIENCE = 1.2 -- how long a call waits at a break
RelayDuo.FIRST_HAND = 0.3
RelayDuo.LOST_COST = 4
RelayDuo.KEEP_BURNT = 2

-- Whose piece it is, and its number in their hands.
function RelayDuo.owner(index: number): number
	return if index % 2 == 1 then 1 else 2
end
function RelayDuo.number(index: number): number
	return (index + 1) // 2
end

function RelayDuo.new(seed: number, level: number, clock: number): Game
	local tier = math.clamp(math.floor(level), 1, 5)
	local random = RelayPuzzle.rng(seed)
	for _ = 1, 3 do
		random()
	end
	return {
		level = tier,
		random = random,
		board = RelayPuzzle.new(random, RelayDuo.LEAST[tier], RelayDuo.MOST[tier]),
		burns = {},
		call = nil,
		grip = nil,
		hands = 0,
		handAt = 0,
		creepAt = clock + RelayDuo.CREEP[tier],
		calls = RelayDuo.CALLS[tier],
		through = 0,
		kicks = 0,
		held = 0,
		lost = 0,
		manned = { false, false },
		steppedAt = clock,
		cost = 0,
		isWon = false,
	}
end

local function turn(game: Game, index: number)
	local tile = game.board.tiles[index]
	tile.turn = (tile.turn + 1) % 4
end

-- What a player asked for: "Turn" a piece of theirs, or any with nobody at the other end.
-- On the piece EON has its hand on, that holds it still. True if it changed anything.
function RelayDuo.act(game: Game, side: number, action: string, extra: unknown, _clock: number): boolean
	if game.isWon or action ~= "Turn" or type(extra) ~= "number" or not game.board.tiles[extra] or game.board.burnt[extra] then
		return false
	elseif RelayDuo.owner(extra) ~= side and game.manned[3 - side] then
		return false
	end
	local grip = game.grip
	if grip and grip.index == extra then
		game.grip = nil
		game.held += 1
	else
		turn(game, extra)
	end
	return true
end

-- EON takes hold of one of these, from that one on.
local function reach(game: Game, list: { number }, from: number, clock: number)
	if not game.grip and #list >= from then
		local index = list[from + math.floor(game.random() * (#list - from + 1))]
		game.grip = { index = index, at = clock + RelayDuo.WARN[game.level] }
	end
end

local function arrive(game: Game, line: { number }, clock: number)
	game.call, game.grip = nil, nil
	game.through += 1
	if game.through >= game.calls then
		game.isWon = true
		return
	end
	RelayPuzzle.strike(game.board, line, game.burns, game.random, RelayDuo.AFTER_LEAST, RelayDuo.AFTER_MOST, RelayDuo.KEEP_BURNT)
	game.creepAt = clock + RelayDuo.CREEP[game.level]
end

local function travel(game: Game, clock: number, passed: number): boolean
	local one = game.call
	if not one then
		local line = RelayPuzzle.route(game.board)
		if not line then
			return false
		end
		game.call = { index = line[1], side = 3, movesAt = clock + RelayDuo.HOP[game.level], waits = 0, line = { line[1] } }
		game.hands, game.handAt = RelayDuo.HANDS[game.level], clock + RelayDuo.FIRST_HAND
		game.grip = nil
		return true
	end
	local ahead = RelayPuzzle.route(game.board, one.index, one.side)
	if not ahead then
		local was = one.waits
		one.waits += passed
		one.movesAt += passed
		if one.waits >= RelayDuo.PATIENCE then
			game.call, game.grip = nil, nil
			game.lost += 1
			game.cost += RelayDuo.LOST_COST
			game.creepAt = clock + RelayDuo.CREEP[game.level]
			return true
		end
		return was == 0
	end
	local isChanged = one.waits > 0
	one.waits = 0
	if game.hands > 0 and clock >= game.handAt and not game.grip then
		-- Not so near that the call is over it before EON can turn it.
		local from = math.ceil(RelayDuo.WARN[game.level] / RelayDuo.HOP[game.level]) + 1
		game.hands -= 1
		reach(game, ahead, math.min(from, #ahead), clock)
		isChanged = true
	end
	if clock >= one.movesAt then
		local after = ahead[2]
		if not after then
			arrive(game, one.line, clock)
			return true
		end
		for side = 0, 3 do
			if RelayPuzzle.beside(one.index, side) == after then
				one.side = (side + 2) % 4
				break
			end
		end
		one.index = after
		one.movesAt = clock + RelayDuo.HOP[game.level]
		table.insert(one.line, after)
		isChanged = true
	end
	return isChanged
end

-- Call often. True if the picture changed.
function RelayDuo.step(game: Game, clock: number, isFirst: boolean, isSecond: boolean): boolean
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
		game.creepAt += passed
		if game.grip then
			game.grip.at += passed
		end
		if game.call then
			game.call.movesAt += passed
		end
		return isChanged
	end
	if not game.call and RelayDuo.CREEP[game.level] > 0 and clock >= game.creepAt then
		game.creepAt = clock + RelayDuo.CREEP[game.level]
		local list: { number } = {}
		for index in RelayPuzzle.live(game.board) do
			table.insert(list, index)
		end
		table.sort(list)
		if #list >= 2 then
			reach(game, list, 1, clock)
			isChanged = true
		end
	end
	local grip = game.grip
	if grip and clock >= grip.at then
		game.grip = nil
		game.kicks += 1
		turn(game, grip.index)
		isChanged = true
	end
	return travel(game, clock, passed) or isChanged
end

function RelayDuo.share(game: Game): { [string]: any }
	local kinds, turns, burnt = {}, {}, {}
	for index, tile in game.board.tiles do
		kinds[index], turns[index] = tile.kind, tile.turn
		if game.board.burnt[index] then
			table.insert(burnt, index)
		end
	end
	local one = game.call
	return {
		game = "RelayTwo",
		level = game.level,
		kinds = table.concat(kinds),
		turns = turns,
		burnt = burnt,
		from = game.board.from,
		to = game.board.to,
		call = if one then { index = one.index, side = one.side, isStuck = one.waits > 0 } else nil,
		hop = RelayDuo.HOP[game.level],
		grip = if game.grip then game.grip.index else nil,
		calls = game.calls,
		through = game.through,
		kicks = game.kicks,
		held = game.held,
		lost = game.lost,
		manned = game.manned,
	}
end

return RelayDuo
