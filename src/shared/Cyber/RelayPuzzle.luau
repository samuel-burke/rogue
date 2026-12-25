--!strict
-- RELAY. The board behind the BROKEN LINE screen (client/MiniGames/Firewall.luau), with
-- nothing from Roblox in it, so it can be tested outside Studio.
--
-- Fifteen pieces of line between the base on the left and the mast on the right. A press
-- turns one a quarter to the right. Once the two ends are joined a call goes along it, and
-- EON turns pieces ahead of it, burns one out behind it, and moves the mast. So the same
-- line is never of use twice.

export type Tile = { kind: string, turn: number } -- "I", "L" or "T", and quarters to the right
export type Step = { index: number, turn: number, taps: number } -- a piece, how it has to stand, and the presses
export type Board = {
	tiles: { Tile },
	burnt: { [number]: boolean },
	from: number, -- the row of the base
	to: number, -- the row of the mast
}

local RelayPuzzle = {}

RelayPuzzle.COLUMNS, RelayPuzzle.ROWS = 5, 3
local COLUMNS, ROWS = RelayPuzzle.COLUMNS, RelayPuzzle.ROWS
-- Sides: 0 up, 1 right, 2 down, 3 left. The open ones of a piece that is not turned.
local OPEN: { [string]: { number } } = { I = { 1, 3 }, L = { 0, 1 }, T = { 0, 1, 3 } }
local DX, DY = { [0] = 0, 1, 0, -1 }, { [0] = -1, 0, 1, 0 }

function RelayPuzzle.rng(seed: number): () -> number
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

function RelayPuzzle.at(column: number, row: number): number
	return (row - 1) * COLUMNS + column
end

-- The piece on that side of this one, or nil at the edge.
function RelayPuzzle.beside(index: number, side: number): number?
	local column, row = (index - 1) % COLUMNS + 1 + DX[side], (index - 1) // COLUMNS + 1 + DY[side]
	if column < 1 or column > COLUMNS or row < 1 or row > ROWS then
		return nil
	end
	return RelayPuzzle.at(column, row)
end

function RelayPuzzle.isOpen(kind: string, turn: number, side: number): boolean
	return table.find(OPEN[kind], (side - turn) % 4) ~= nil
end

-- From a piece and the side the line came in at, the pieces up to the mast as the board
-- stands, the shortest way. Nil if they are not joined.
function RelayPuzzle.route(board: Board, from: number?, inSide: number?): { number }?
	local first = from or RelayPuzzle.at(1, board.from)
	local came: { [number]: number } = {}
	local entered = { [first] = inSide or 3 }
	local queue = { first }
	local goal = RelayPuzzle.at(COLUMNS, board.to)
	if board.burnt[first] or (not from and not RelayPuzzle.isOpen(board.tiles[first].kind, board.tiles[first].turn, 3)) then
		return nil
	end
	local head = 1
	while queue[head] do
		local index = queue[head]
		head += 1
		local tile = board.tiles[index]
		if index == goal and RelayPuzzle.isOpen(tile.kind, tile.turn, 1) and not (index == first and entered[index] == 1) then
			local list = { index }
			while came[list[1]] do
				table.insert(list, 1, came[list[1]])
			end
			return list
		end
		for side = 0, 3 do
			local other = RelayPuzzle.beside(index, side)
			if other and not entered[other] and side ~= entered[index] and not board.burnt[other] and RelayPuzzle.isOpen(tile.kind, tile.turn, side) then
				local next_ = board.tiles[other]
				if RelayPuzzle.isOpen(next_.kind, next_.turn, (side + 2) % 4) then
					entered[other], came[other] = (side + 2) % 4, index
					table.insert(queue, other)
				end
			end
		end
	end
	return nil
end

-- The pieces the base can reach as the board stands.
function RelayPuzzle.live(board: Board): { [number]: boolean }
	local live: { [number]: boolean } = {}
	local first = RelayPuzzle.at(1, board.from)
	local tile = board.tiles[first]
	if board.burnt[first] or not RelayPuzzle.isOpen(tile.kind, tile.turn, 3) then
		return live
	end
	live[first] = true
	local list = { first }
	while #list > 0 do
		local index = table.remove(list) :: number
		local one = board.tiles[index]
		for side = 0, 3 do
			local other = RelayPuzzle.beside(index, side)
			if other and not live[other] and not board.burnt[other] and RelayPuzzle.isOpen(one.kind, one.turn, side) then
				local next_ = board.tiles[other]
				if RelayPuzzle.isOpen(next_.kind, next_.turn, (side + 2) % 4) then
					live[other] = true
					table.insert(list, other)
				end
			end
		end
	end
	return live
end

-- The fewest presses until a piece is open on both sides, and how it stands then.
function RelayPuzzle.taps(tile: Tile, one: number, other: number): number?
	for taps = 0, 3 do
		local turn = (tile.turn + taps) % 4
		if RelayPuzzle.isOpen(tile.kind, turn, one) and RelayPuzzle.isOpen(tile.kind, turn, other) then
			return taps
		end
	end
	return nil
end

-- Every line there could be, with the presses it takes, no more than `most` of them. From
-- the base, or from a piece on the way and the side the line came in at.
function RelayPuzzle.lines(board: Board, most: number, from: number?, inSide: number?): { { taps: number, steps: { Step } } }
	local found = {}
	local goal = RelayPuzzle.at(COLUMNS, board.to)
	local used: { [number]: boolean } = {}
	local steps: { Step } = {}
	local function go(index: number, side: number, taps: number)
		if used[index] or board.burnt[index] or taps > most then
			return
		end
		used[index] = true
		local tile = board.tiles[index]
		for out = 0, 3 do
			local need = if out == side then nil else RelayPuzzle.taps(tile, side, out)
			if not need or taps + need > most then
				continue
			end
			table.insert(steps, { index = index, turn = (tile.turn + need) % 4, taps = need })
			if index == goal and out == 1 then
				table.insert(found, { taps = taps + need, steps = table.clone(steps) })
			else
				local other = RelayPuzzle.beside(index, out)
				if other then
					go(other, (out + 2) % 4, taps + need)
				end
			end
			table.remove(steps)
		end
		used[index] = nil
	end
	go(from or RelayPuzzle.at(1, board.from), inSide or 3, 0)
	return found
end

-- The fewest presses that join the ends, or nil if nothing does.
function RelayPuzzle.fewest(board: Board, most: number): number?
	local best: number? = nil
	for _, line in RelayPuzzle.lines(board, most) do
		best = if best then math.min(best, line.taps) else line.taps
	end
	return best
end

-- A board that takes from `least` to `most` presses.
function RelayPuzzle.new(random: () -> number, least: number, most: number): Board
	local board: Board = { tiles = {}, burnt = {}, from = 1, to = 1 }
	for _ = 1, 200 do
		board.from = 1 + math.floor(random() * ROWS)
		board.to = 1 + math.floor(random() * ROWS)
		for index = 1, COLUMNS * ROWS do
			local dice = random()
			board.tiles[index] = { kind = if dice < 0.22 then "I" elseif dice < 0.6 then "L" else "T", turn = math.floor(random() * 4) }
		end
		local fewest = RelayPuzzle.fewest(board, most)
		if fewest and fewest >= least then
			return board
		end
	end
	-- Not seen in testing: a board of corners and threes that has a line for sure.
	for index = 1, COLUMNS * ROWS do
		board.tiles[index] = { kind = "T", turn = 1 }
	end
	return board
end

-- A call went through. EON burns out one of the pieces it went over, moves the mast to
-- another row, and changes other pieces until it takes `least` presses again. What
-- burnt before is mended when there would be more than `keep`. Gives back the piece.
function RelayPuzzle.strike(board: Board, line: { number }, burns: { number }, random: () -> number, least: number, most: number, keep: number): number?
	local was = board.to
	local mended = if #burns >= keep then table.remove(burns, 1) else nil
	if mended then
		board.burnt[mended] = nil
	end
	-- In the far half of it, where most has to be laid again. If that leaves no way, any.
	local many = #line
	for try = 1, 40 do
		local first = if try <= 20 then many // 2 + 1 else 1
		local index = line[first + math.floor(random() * (many - first + 1))]
		board.burnt[index] = true
		board.to = (was + (if random() < 0.5 then 0 else 1)) % ROWS + 1
		-- As little as will do is changed: pieces turned, and if that is not enough a piece
		-- that is open on three sides put in for another. Less strict only at the end.
		local loosely = if try > 20 then try // 10 - 1 else 0
		local near, far = math.max(1, least - loosely), most + loosely
		for _ = 1, 8 do
			local fewest = RelayPuzzle.fewest(board, far)
			if fewest and fewest >= near then
				table.insert(burns, index)
				return index
			end
			local loose = board.tiles[1 + math.floor(random() * #board.tiles)]
			loose.turn = (loose.turn + 1) % 4
			if not fewest and try > 4 and random() < 0.5 then
				loose.kind = "T"
			end
		end
		board.burnt[index] = nil
	end
	-- Not seen in testing: the line is only broken where it ended.
	local last = board.tiles[line[many]]
	last.turn = (last.turn + (if last.kind == "T" then 2 else 1)) % 4
	return nil
end

return RelayPuzzle
