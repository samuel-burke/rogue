--!strict
-- The worm puzzle: same network for the same seed, always solvable, and the
-- fewest cuts it reports is really the fewest.

local Isolate = require("../src/shared/Cyber/IsolatePuzzle")

type Puzzle = Isolate.Puzzle

local SEEDS = 150

-- A puzzle made by hand, for the small graphs below.
local function handMade(count: number, edges: { { number } }, start: number, target: number): Puzzle
	local nodes = {}
	for index = 1, count do
		nodes[index] = { x = (index - 1) / math.max(count - 1, 1), y = 0.5 }
	end
	local list = {}
	for _, pair in edges do
		table.insert(list, { a = pair[1], b = pair[2] })
	end
	return {
		nodes = nodes,
		edges = list,
		start = start,
		target = target,
		targetName = "TEST",
		minCut = 0,
		budget = 0,
		hop = 1,
		level = 1,
	}
end

-- The fewest links whose loss splits start from target, by trying every set
-- of links from the smallest up.
local function bruteCut(puzzle: Puzzle, limit: number): number
	local count = #puzzle.edges
	if not Isolate.hasPath(puzzle, {}) then
		return 0
	end
	local best = math.huge
	for mask = 1, 2 ^ count - 1 do
		local cut = {}
		local size = 0
		local bits = mask
		for index = 1, count do
			if bits % 2 == 1 then
				cut[index] = true
				size += 1
			end
			bits = bits // 2
		end
		if size < best and size <= limit and not Isolate.hasPath(puzzle, cut) then
			best = size
		end
	end
	return best
end

-- Every way to choose `size` links from `count`, for the bigger made graphs.
local function anyCutOfSize(puzzle: Puzzle, size: number): boolean
	local count = #puzzle.edges
	local picked: { number } = {}
	local function step(from: number, left: number): boolean
		if left == 0 then
			local cut = {}
			for _, index in picked do
				cut[index] = true
			end
			return not Isolate.hasPath(puzzle, cut)
		end
		for index = from, count - left + 1 do
			table.insert(picked, index)
			if step(index + 1, left - 1) then
				return true
			end
			table.remove(picked)
		end
		return false
	end
	return step(1, size)
end

local function degree(puzzle: Puzzle, node: number): number
	local total = 0
	for _, edge in puzzle.edges do
		if edge.a == node or edge.b == node then
			total += 1
		end
	end
	return total
end

return function(t)
	t.test("same seed, same puzzle", function()
		for level = 1, 5 do
			for _, seed in { 1, 42, 99991, 123456789 } do
				local a = Isolate.generate(level, seed)
				local b = Isolate.generate(level, seed)
				t.eq(#a.nodes, #b.nodes, "node count")
				t.eq(#a.edges, #b.edges, "link count")
				for index, node in a.nodes do
					t.eq(node.x, b.nodes[index].x, "node x")
					t.eq(node.y, b.nodes[index].y, "node y")
				end
				for index, edge in a.edges do
					t.eq(edge.a, b.edges[index].a, "link end a")
					t.eq(edge.b, b.edges[index].b, "link end b")
				end
				t.eq(a.minCut, b.minCut, "min cut")
				t.eq(a.targetName, b.targetName, "target name")
			end
		end
	end)

	t.test("different seeds give different networks", function()
		local a = Isolate.generate(3, 10)
		local b = Isolate.generate(3, 11)
		local same = #a.edges == #b.edges
		if same then
			for index, node in a.nodes do
				if node.x ~= b.nodes[index].x then
					same = false
					break
				end
			end
		end
		t.ok(not same, "seeds 10 and 11 made the same network")
	end)

	t.test("odd seeds still work", function()
		for _, seed in { 0, -5, 2147483647, 2147483646 * 3, 0.5, 1e12 } do
			local puzzle = Isolate.generate(3, seed)
			t.ok(puzzle.minCut >= 1, `seed {seed} gave no puzzle`)
		end
	end)

	t.test("min cut matches brute force on small graphs", function()
		-- A square with a diagonal: two ways round, plus the diagonal.
		local square = handMade(4, { { 1, 2 }, { 2, 4 }, { 1, 3 }, { 3, 4 }, { 2, 3 } }, 1, 4)
		t.eq(Isolate.minCut(square), 2, "square")
		t.eq(bruteCut(square, 99), 2, "square brute")
		-- A bridge in the middle of two triangles.
		local bridge = handMade(6, { { 1, 2 }, { 2, 3 }, { 1, 3 }, { 3, 4 }, { 4, 5 }, { 5, 6 }, { 4, 6 } }, 1, 6)
		t.eq(Isolate.minCut(bridge), 1, "bridge")
		-- Complete graph on five: four separate ways in.
		local full = {}
		for a = 1, 4 do
			for b = a + 1, 5 do
				table.insert(full, { a, b })
			end
		end
		local k5 = handMade(5, full, 1, 5)
		t.eq(Isolate.minCut(k5), 4, "K5")
		t.eq(bruteCut(k5, 99), 4, "K5 brute")
		-- Already apart.
		local apart = handMade(4, { { 1, 2 }, { 3, 4 } }, 1, 4)
		t.eq(Isolate.minCut(apart), 0, "apart")
	end)

	t.test("min cut matches brute force on random graphs", function()
		local state = 7
		local function roll(n: number): number
			state = (state * 48271) % 2147483647
			return state % n + 1
		end
		for _ = 1, 120 do
			local count = 4 + roll(3)
			local edges = {}
			local seen = {}
			for _ = 1, 4 + roll(7) do
				local a, b = roll(count), roll(count)
				local key = math.min(a, b) * 100 + math.max(a, b)
				if a ~= b and not seen[key] then
					seen[key] = true
					table.insert(edges, { a, b })
				end
			end
			local puzzle = handMade(count, edges, 1, count)
			t.eq(Isolate.minCut(puzzle), bruteCut(puzzle, 99), "random graph")
		end
	end)

	t.test("min cut with cuts and from a set", function()
		local square = handMade(4, { { 1, 2 }, { 2, 4 }, { 1, 3 }, { 3, 4 }, { 2, 3 } }, 1, 4)
		t.eq(Isolate.minCut(square, { [2] = true }), 1, "one way already cut")
		t.eq(Isolate.minCut(square, nil, { [1] = true, [2] = true, [3] = true }), 2, "worm on three nodes")
		t.eq(Isolate.minCut(square, nil, 4), math.huge, "worm on the target")
	end)

	t.test("every level makes a fair puzzle", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Isolate.generate(level, seed * 7919 + level)
				local tag = `level {level} seed {seed}`
				t.eq(#puzzle.nodes, Isolate.NODES[level], `{tag}: node count`)
				t.ok(puzzle.start ~= puzzle.target, `{tag}: worm on the target`)
				t.ok(Isolate.connected(puzzle), `{tag}: network in pieces`)
				t.ok(Isolate.hasPath(puzzle, {}), `{tag}: no path to start with`)
				t.ok(puzzle.minCut >= 1, `{tag}: nothing to cut`)
				t.ok(puzzle.minCut <= puzzle.budget, `{tag}: budget too small`)
				t.eq(puzzle.budget, puzzle.minCut + Isolate.SLACK[level], `{tag}: budget`)
				t.eq(Isolate.minCut(puzzle), puzzle.minCut, `{tag}: min cut changed`)
				for _, edge in puzzle.edges do
					t.ok(edge.a ~= edge.b, `{tag}: link to itself`)
				end
				for _, node in puzzle.nodes do
					t.ok(node.x >= 0 and node.x <= 1 and node.y >= 0 and node.y <= 1, `{tag}: node off the drawing`)
				end
			end
		end
	end)

	t.test("reported min cut is the true fewest", function()
		for level = 1, 5 do
			for seed = 1, 12 do
				local puzzle = Isolate.generate(level, seed * 31 + level)
				local tag = `level {level} seed {seed}`
				t.ok(anyCutOfSize(puzzle, puzzle.minCut), `{tag}: no cut of the reported size`)
				t.ok(not anyCutOfSize(puzzle, puzzle.minCut - 1), `{tag}: a smaller cut exists`)
			end
		end
	end)

	t.test("high levels make the player find the choke point", function()
		-- With no spare cuts, walling in the worm or the target is not enough.
		for level = 4, 5 do
			local walls = 0
			for seed = 1, SEEDS do
				local puzzle = Isolate.generate(level, seed)
				if degree(puzzle, puzzle.start) <= puzzle.budget or degree(puzzle, puzzle.target) <= puzzle.budget then
					walls += 1
				end
			end
			t.ok(walls <= SEEDS // 10, `level {level}: {walls} puzzles could just be walled in`)
		end
	end)

	t.test("the worm needs a few hops", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Isolate.generate(level, seed)
				local infected = { [puzzle.start] = true }
				local hops = 0
				while not infected[puzzle.target] do
					local node = Isolate.spread(puzzle, {}, infected)
					t.ok(node ~= nil, "worm stuck with no cuts")
					hops += 1
				end
				t.ok(hops >= 3, `level {level} seed {seed}: only {hops} hops`)
			end
		end
	end)

	t.test("the worm takes one hop at a time along a shortest way", function()
		-- 1 - 2 - 3 - 5 and 1 - 4 - 5: the short way is through 4.
		local puzzle = handMade(5, { { 1, 2 }, { 2, 3 }, { 3, 5 }, { 1, 4 }, { 4, 5 } }, 1, 5)
		local infected = { [1] = true }
		local edge, node = Isolate.nextHop(puzzle, {}, infected)
		t.eq(edge, 4, "crosses the link to 4")
		t.eq(node, 4, "lands on 4")
		t.eq(Isolate.spread(puzzle, {}, infected), 4, "spread lands on 4")
		t.ok(infected[4], "4 is marked")
		-- With 4 to 5 cut, it turns back the long way.
		local cut = { [5] = true }
		t.eq(Isolate.spread(puzzle, cut, infected), 2, "goes round by 2")
		t.eq(Isolate.spread(puzzle, cut, infected), 3, "then 3")
		t.eq(Isolate.spread(puzzle, cut, infected), 5, "then the target")
	end)

	t.test("a worm with no way left stays put", function()
		local puzzle = handMade(4, { { 1, 2 }, { 2, 3 }, { 3, 4 } }, 1, 4)
		local infected = { [1] = true }
		local cut = { [2] = true }
		-- It only ever moves toward the target, so once cut off it stops.
		t.eq(Isolate.spread(puzzle, cut, infected), nil, "no hop")
		t.ok(not infected[2], "2 is untouched")
		t.ok(Isolate.isolated(puzzle, cut, infected), "contained")
	end)

	t.test("cutting a link the worm already crossed does not help", function()
		local puzzle = handMade(4, { { 1, 2 }, { 2, 3 }, { 3, 4 } }, 1, 4)
		local infected = { [1] = true, [2] = true }
		t.ok(not Isolate.isolated(puzzle, { [1] = true }, infected), "cut behind the worm")
		t.ok(Isolate.isolated(puzzle, { [2] = true }, infected), "cut ahead of the worm")
		t.ok(Isolate.isolated(puzzle, { [1] = true }, { [1] = true }), "same cut before it moved")
	end)

	t.test("cutting the next hop over and over always contains it", function()
		for level = 1, 5 do
			for seed = 1, 20 do
				local puzzle = Isolate.generate(level, seed * 13)
				-- Greedy: keep cutting a link on a path until cut off. It must
				-- never need more than the edges there are.
				local cut = {}
				local used = 0
				while Isolate.hasPath(puzzle, cut) and used <= #puzzle.edges do
					local edge = Isolate.nextHop(puzzle, cut, { [puzzle.start] = true })
					t.ok(edge ~= nil, "a path with no first hop")
					cut[edge :: number] = true
					used += 1
				end
				t.ok(Isolate.isolated(puzzle, cut, { [puzzle.start] = true }), "never isolated")
				t.ok(used >= puzzle.minCut, "cut off with fewer than the min cut")
			end
		end
	end)
end
