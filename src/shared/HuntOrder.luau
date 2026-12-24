--!strict
-- The calls that come in during a hunting day. Command calls to help with the
-- trace. EON calls too, in the same words, and one thing it says is wrong.
--
-- A call says three things that can be checked by looking up from the phone:
--   the word of the day     on the duty board by the command table
--   who is calling          only people on that board are on duty
--   what the trace shows    a place already crossed out on the same board
-- A true call has all three right. EON's has exactly one wrong. So a player who
-- looks, or who remembers the board, always knows.
--
-- No `game` in here (tests_pure/hunt_order.spec.luau).

export type Lie = "Word" | "Name" | "Place"
export type Board = { word: string, names: { string }, shift: number }
export type Order = {
	id: number,
	name: string, -- who says they are calling
	word: string,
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
HuntOrder.SECONDS = 20

-- A new shift: another word and two other people on duty.
function HuntOrder.board(random: Random, last: Board?): Board
	local words: { string } = {}
	for _, pair in WORDS do
		if not last or pair[1] ~= last.word then
			table.insert(words, pair[1])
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
		word = words[random:NextInteger(1, #words)],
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

-- `out` is the places the trace has crossed out, `left` the ones it has not.
function HuntOrder.new(random: Random, id: number, board: Board, isFake: boolean, isHard: boolean, out: { string }, left: { string }): Order
	local name = board.names[random:NextInteger(1, #board.names)]
	local order: Order = {
		id = id,
		name = name,
		word = board.word,
		place = if #out > 0 then out[random:NextInteger(1, #out)] else nil,
		isFake = isFake,
		lie = nil,
		seconds = HuntOrder.SECONDS,
	}
	if not isFake then
		return order
	end
	local lies: { Lie } = { "Word", "Name" }
	if #out > 0 and #left > 0 then
		table.insert(lies, "Place")
	end
	local lie = lies[random:NextInteger(1, #lies)]
	order.lie = lie
	if lie == "Word" then
		order.word = wrong(random, WORDS, board.word, {}, isHard)
	elseif lie == "Name" then
		order.name = wrong(random, NAMES, name, board.names, isHard)
	else
		order.place = left[random:NextInteger(1, #left)]
	end
	return order
end

-- What a player who reads the board knows. The game never asks this; the tests do.
function HuntOrder.check(order: Order, board: Board, out: { string }): boolean
	return order.word == board.word
		and table.find(board.names, order.name) ~= nil
		and (order.place == nil or table.find(out, order.place) ~= nil)
end

return HuntOrder
