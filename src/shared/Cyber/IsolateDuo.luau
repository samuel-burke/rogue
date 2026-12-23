--!strict
-- WORM for two. The rules, with nothing from Roblox in them, so they can be
-- tested outside Studio. The server plays this (server/Crisis.luau) and both
-- panels draw what `share` gives (client/MiniGames/IsolateTwo.luau).
--
-- The worm sits at the left end and heads for the critical node at the right.
-- The network is in two halves, joined only by crossing links. Side 1 has the
-- top half and side 2 the bottom, and each sees and cuts only its own. Both
-- halves lead all the way across, so it takes a cut from each. The spaces
-- between the columns are numbered gaps. The cuts have to be in the SAME gap, or
-- the worm goes round through a crossing, and there are too few cuts to stop
-- that. Each half has thin gaps, with one link in them, but only one gap is thin
-- in both: the two have to find it together.
--
-- With nobody at one end, the other can cut both halves and the worm is half
-- as fast.

local IsolatePuzzle = require("./IsolatePuzzle")

type Set = IsolatePuzzle.Set
export type Node = { half: number, col: number, row: number } -- half 0 is the two ends. Row 1 is the outer one, row 2 is by the other half
export type Link = { a: number, b: number, half: number, gap: number } -- half 0 is a crossing. gap 0 for links up and down a column
export type Net = {
	level: number,
	cols: number,
	nodes: { Node },
	links: { Link },
	start: number,
	target: number,
	targetName: string,
	gate: number, -- the gap that is thin in both halves
	budget: number,
	hop: number,
	puzzle: IsolatePuzzle.Puzzle, -- the same network, for the worm's own rules
}
export type Game = {
	seed: number,
	level: number,
	net: Net,
	cut: Set,
	cuts: number,
	infected: Set,
	hopAt: number,
	hopFor: number, -- how long this hop takes in all, for the bar
	breaches: number,
	manned: { boolean },
	steppedAt: number,
	-- For the server: seconds to take off the clock, and whether it is won.
	cost: number,
	isWon: boolean,
}

local IsolateDuo = {}

IsolateDuo.COLS = { 4, 4, 5, 5, 5 } -- by level
IsolateDuo.BUDGET = { 3, 3, 3, 2, 2 }
IsolateDuo.DECOYS = { 1, 2, 2, 2, 2 } -- thin gaps that are thin in one half only
IsolateDuo.HOP = { 7, 6.4, 5.8, 5.4, 5 }
IsolateDuo.FIRST_HOP = 1.6 -- the first hop waits longer, to read the map
IsolateDuo.ALONE = 2 -- times slower for one player
IsolateDuo.BREACH_COST = 7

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

-- The same seed and level always make the same network.
function IsolateDuo.generate(seed: number, level: number): Net
	local tier = math.clamp(math.floor(level), 1, 5)
	local rng = newRng(seed + tier * 6151)
	local cols = IsolateDuo.COLS[tier]
	local nodes: { Node } = { { half = 0, col = 0, row = 0 } }
	local spot: { { { number } } } = { {}, {} } -- [half][col][row]
	for half = 1, 2 do
		for col = 1, cols do
			spot[half][col] = {}
			for row = 1, 2 do
				table.insert(nodes, { half = half, col = col, row = row })
				spot[half][col][row] = #nodes
			end
		end
	end
	table.insert(nodes, { half = 0, col = cols + 1, row = 0 })
	local start, target = 1, #nodes

	-- Gap g is between column g - 1 and column g. The first and last gaps, at
	-- the ends, are always wide. The gate is not the first one the worm meets.
	local gate = rng.int(3, cols)
	local others: { number } = {}
	for gap = 2, cols do
		if gap ~= gate then
			table.insert(others, gap)
		end
	end
	for index = #others, 2, -1 do
		local other = rng.int(1, index)
		others[index], others[other] = others[other], others[index]
	end
	-- One decoy to a half, in different gaps.
	local thin: { Set } = { { [gate] = true }, { [gate] = true } }
	local first = rng.int(1, 2)
	for index = 1, math.min(IsolateDuo.DECOYS[tier], #others) do
		thin[if index % 2 == 1 then first else 3 - first][others[index]] = true
	end

	local links: { Link } = {}
	local function join(a: number, b: number, half: number, gap: number)
		table.insert(links, { a = a, b = b, half = half, gap = gap })
	end
	for half = 1, 2 do
		for row = 1, 2 do
			join(start, spot[half][1][row], half, 1)
			join(spot[half][cols][row], target, half, cols + 1)
		end
		local came = 0 -- the row the last gap's only link came in on
		for gap = 2, cols do
			if thin[half][gap] then
				-- One link: straight along a row, or across from one to the other.
				-- After another thin gap it goes on from the same node, or the
				-- link up and down between them would do as well as a gap.
				local from, to = rng.int(1, 2), rng.int(1, 2)
				from = if came > 0 then came else from
				came = to
				join(spot[half][gap - 1][from], spot[half][gap][to], half, gap)
			else
				came = 0
				for row = 1, 2 do
					join(spot[half][gap - 1][row], spot[half][gap][row], half, gap)
				end
			end
		end
		for col = 1, cols do
			join(spot[half][col][1], spot[half][col][2], half, 0)
		end
	end
	for col = 1, cols do
		join(spot[1][col][2], spot[2][col][2], 0, 0)
	end

	local plain: { IsolatePuzzle.Node } = {}
	for index in nodes do
		plain[index] = { x = 0, y = 0 }
	end
	local edges: { IsolatePuzzle.Edge } = {}
	for index, link in links do
		edges[index] = { a = link.a, b = link.b }
	end
	local names = IsolatePuzzle.TARGETS
	local name = names[rng.int(1, #names)]
	return {
		level = tier,
		cols = cols,
		nodes = nodes,
		links = links,
		start = start,
		target = target,
		targetName = name,
		gate = gate,
		budget = IsolateDuo.BUDGET[tier],
		hop = IsolateDuo.HOP[tier],
		puzzle = {
			nodes = plain,
			edges = edges,
			start = start,
			target = target,
			targetName = name,
			minCut = 2,
			budget = IsolateDuo.BUDGET[tier],
			hop = IsolateDuo.HOP[tier],
			level = tier,
		},
	}
end

local function restart(game: Game, clock: number)
	game.cut = {}
	game.cuts = 0
	game.infected = { [game.net.start] = true }
	game.hopFor = game.net.hop * IsolateDuo.FIRST_HOP
	game.hopAt = clock + game.hopFor
end

function IsolateDuo.new(seed: number, level: number, clock: number): Game
	local net = IsolateDuo.generate(seed, level)
	local game: Game = {
		seed = seed,
		level = net.level,
		net = net,
		cut = {},
		cuts = 0,
		infected = {},
		hopAt = 0,
		hopFor = 0,
		breaches = 0,
		manned = { false, false },
		steppedAt = clock,
		cost = 0,
		isWon = false,
	}
	restart(game, clock)
	return game
end

-- Can this end cut that link? Its own half, or a crossing. Alone, anything.
function IsolateDuo.canCut(net: Net, side: number, index: number, isAlone: boolean): boolean
	local link = net.links[index]
	return link ~= nil and (isAlone or link.half == 0 or link.half == side)
end

-- What a player asked for. True if it changed anything.
function IsolateDuo.act(game: Game, side: number, action: string, extra: unknown, _clock: number): boolean
	if game.isWon or action ~= "Link" or type(extra) ~= "number" then
		return false
	end
	if not IsolateDuo.canCut(game.net, side, extra, not game.manned[3 - side]) then
		return false
	end
	if game.cut[extra] then
		-- Mended, to use the cut somewhere else.
		game.cut[extra] = nil
		game.cuts -= 1
		return true
	elseif game.cuts >= game.net.budget then
		return false
	end
	game.cut[extra] = true
	game.cuts += 1
	if IsolatePuzzle.isolated(game.net.puzzle, game.cut, game.infected) then
		game.isWon = true
	end
	return true
end

-- True once no cuts they have could stop it: it is past every place that is
-- thin enough.
function IsolateDuo.isPast(game: Game): boolean
	return IsolatePuzzle.minCut(game.net.puzzle, nil, game.infected) > game.net.budget
end

-- Call often. True if the picture changed.
function IsolateDuo.step(game: Game, clock: number, isTop: boolean, isBottom: boolean): boolean
	if game.isWon then
		return false
	end
	local passed = math.max(0, clock - game.steppedAt)
	game.steppedAt = clock
	local isChanged = game.manned[1] ~= isTop or game.manned[2] ~= isBottom
	game.manned = { isTop, isBottom }
	if not isTop and not isBottom then
		-- Nobody is looking: it waits, so nobody walks up to a lost game.
		game.hopAt += passed
		return isChanged
	elseif isTop ~= isBottom then
		game.hopAt += passed * (1 - 1 / IsolateDuo.ALONE)
		isChanged = true
	end
	if clock >= game.hopAt then
		IsolatePuzzle.spread(game.net.puzzle, game.cut, game.infected)
		game.hopFor = game.net.hop
		game.hopAt = clock + game.hopFor
		if game.infected[game.net.target] or IsolateDuo.isPast(game) then
			game.breaches += 1
			game.cost += IsolateDuo.BREACH_COST
			restart(game, clock)
		end
		isChanged = true
	end
	return isChanged
end

local function listOf(set: Set): { number }
	local list = {}
	for index in set do
		table.insert(list, index)
	end
	table.sort(list)
	return list
end

-- The picture for both panels. The panels make the network from the seed.
function IsolateDuo.share(game: Game): { [string]: any }
	return {
		game = "IsolateTwo",
		seed = game.seed,
		level = game.level,
		cut = listOf(game.cut),
		infected = listOf(game.infected),
		hopAt = math.round(game.hopAt * 10) / 10,
		hopFor = game.hopFor,
		breaches = game.breaches,
		manned = game.manned,
	}
end

return IsolateDuo
