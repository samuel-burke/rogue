--!strict
-- The calls that come in during a hunting day. Command calls to help with the
-- trace. EON calls too, in the same words, and one thing it says is wrong.
--
-- A call says three things that can be checked:
--   the word                in the code book on the table (client/CodeBook.luau). Which one
--                           depends on the line it comes in on and on the time it was made:
--                           a column for each line, a row for each watch
--   who is calling          only people on the big wall are on duty
--   what the trace shows    a place already crossed out on the same wall
-- A true call has all three right. EON's has exactly one wrong. EON has seen pages of the
-- book: its wrong word is most often a right one, in the wrong square. So a word that is
-- somewhere on the page is no proof. When EON moves, the page is turned.
--
-- No `game` in here (tests_pure/hunt_day.spec.luau).

export type Lie = "Word" | "Name" | "Place"
-- `book[watch][line]`
export type Board = { book: { { string } }, names: { string }, shift: number }
export type Order = {
	id: number,
	name: string, -- who says they are calling
	word: string,
	line: number, -- it came in on, 1 to LINES
	hour: number, -- and when, 0 to 24
	place: string?, -- the place it says is empty
	isFake: boolean,
	lie: Lie?,
	seconds: number,
}

-- Each word and each name has one that is easy to mix it up with.
local WORDS = {
	{ "HARBOR", "HARPER" },
	{ "WINTER", "WANTER" },
	{ "COPPER", "COOPER" },
	{ "CANYON", "CANNON" },
	{ "MARBLE", "MARVEL" },
	{ "SILVER", "SLIVER" },
	{ "FALCON", "FALLON" },
	{ "GARNET", "GARRET" },
	{ "TIMBER", "TINDER" },
	{ "ANCHOR", "ARCHER" },
	{ "SUMMIT", "SUBMIT" },
	{ "BARREL", "BARRED" },
	{ "HOLLOW", "HALLOW" },
	{ "LANTERN", "LATERAL" },
	{ "MERCURY", "MERCERY" },
	{ "PILGRIM", "PILFER" },
	{ "SALMON", "SALOON" },
	{ "VELVET", "VERVET" },
}
local NAMES = {
	{ "REYES", "REYNA" },
	{ "HOLT", "HOLM" },
	{ "MARSH", "MARCH" },
	{ "OKAFOR", "OKADA" },
	{ "LINDEN", "LANDEN" },
	{ "BECKER", "BAKER" },
	{ "SATO", "SOTO" },
	{ "NOVAK", "NOWAK" },
}

local HuntOrder = {}
HuntOrder.WORDS = WORDS
HuntOrder.NAMES = NAMES
-- Long enough to walk to the table and read. Short enough that somebody has to.
HuntOrder.SECONDS = 28
HuntOrder.LINES = 3
-- When each watch begins. A day runs from first light to 21:36 (Days.hour).
HuntOrder.WATCHES = { 5, 9, 13, 17 }

function HuntOrder.watch(hour: number): number
	local at = 1
	for index, from in HuntOrder.WATCHES do
		if hour >= from then
			at = index
		end
	end
	return at
end

-- 9.25 is "09:15", as it is on the phone.
function HuntOrder.time(hour: number): string
	local minutes = math.floor(hour * 60)
	return string.format("%02d:%02d", minutes // 60 % 24, minutes % 60)
end

-- As at the side of the page: "09:00 to 13:00".
function HuntOrder.span(watch: number): string
	local from, to = HuntOrder.WATCHES[watch], HuntOrder.WATCHES[watch + 1] or 24
	return string.format("%02d:00 to %02d:00", from, to)
end

-- A new shift: another page and two other people on duty.
function HuntOrder.board(random: Random, last: Board?): Board
	local words: { string } = {}
	for _, pair in WORDS do
		table.insert(words, pair[1])
	end
	random:Shuffle(words)
	local book: { { string } } = {}
	for watch = 1, #HuntOrder.WATCHES do
		book[watch] = {}
		for line = 1, HuntOrder.LINES do
			local word = words[(watch - 1) * HuntOrder.LINES + line]
			local old = if last then last.book[watch][line] else nil
			if word == old then
				-- No square keeps its word: a page remembered is no page read.
				local spare = #HuntOrder.WATCHES * HuntOrder.LINES + 1
				words[(watch - 1) * HuntOrder.LINES + line], words[spare] = words[spare], word
				word = words[(watch - 1) * HuntOrder.LINES + line]
			end
			book[watch][line] = word
		end
	end
	local names: { string } = {}
	for _, pair in NAMES do
		if not last or not table.find(last.names, pair[1]) then
			table.insert(names, pair[1])
		end
	end
	random:Shuffle(names)
	return {
		book = book,
		names = { names[1], names[2] },
		shift = if last then last.shift + 1 else 1,
	}
end

-- Another one from the same list. A hard one looks almost the same.
local function wrong(random: Random, list: { { string } }, right: string, taken: { string }, isHard: boolean): string
	local others: { string } = {}
	for _, pair in list do
		if pair[1] == right then
			if isHard then
				return pair[2]
			end
		elseif not table.find(taken, pair[1]) then
			table.insert(others, pair[1])
		end
	end
	return others[random:NextInteger(1, #others)]
end

-- What the book has for a call.
function HuntOrder.word(board: Board, line: number, hour: number): string
	return board.book[HuntOrder.watch(hour)][line]
end

-- A right word in the wrong square: the same watch on another line, or the same line in
-- another watch. Both are what somebody finds who looks at only half of it.
local function misplaced(random: Random, board: Board, line: number, hour: number): string
	local watch = HuntOrder.watch(hour)
	if random:NextInteger(1, 2) == 1 then
		return board.book[watch][(line - 1 + random:NextInteger(1, HuntOrder.LINES - 1)) % HuntOrder.LINES + 1]
	end
	local count = #HuntOrder.WATCHES
	return board.book[(watch - 1 + random:NextInteger(1, count - 1)) % count + 1][line]
end

-- `out` is the places the trace has crossed out, `left` the ones it has not. `hour` is
-- the time of day.
function HuntOrder.new(random: Random, id: number, board: Board, isFake: boolean, isHard: boolean, out: { string }, left: { string }, hour: number): Order
	local name = board.names[random:NextInteger(1, #board.names)]
	local line = random:NextInteger(1, HuntOrder.LINES)
	local word = HuntOrder.word(board, line, hour)
	local order: Order = {
		id = id,
		name = name,
		word = word,
		line = line,
		hour = hour,
		place = if #out > 0 then out[random:NextInteger(1, #out)] else nil,
		isFake = isFake,
		lie = nil,
		seconds = HuntOrder.SECONDS,
	}
	if not isFake then
		return order
	end
	-- Twice, so that the book is what most calls are about.
	local lies: { Lie } = { "Word", "Word", "Name" }
	if #out > 0 and #left > 0 then
		table.insert(lies, "Place")
	end
	local lie = lies[random:NextInteger(1, #lies)]
	order.lie = lie
	if lie == "Word" then
		order.word = if isHard and random:NextInteger(1, 3) == 1 then wrong(random, WORDS, word, {}, true) else misplaced(random, board, line, hour)
	elseif lie == "Name" then
		order.name = wrong(random, NAMES, name, board.names, isHard)
	else
		order.place = left[random:NextInteger(1, #left)]
	end
	return order
end

-- What a player who reads the book and the wall knows. The game never asks this; the
-- tests do.
function HuntOrder.check(order: Order, board: Board, out: { string }): boolean
	return order.word == HuntOrder.word(board, order.line, order.hour)
		and table.find(board.names, order.name) ~= nil
		and (order.place == nil or table.find(out, order.place) ~= nil)
end

return HuntOrder
