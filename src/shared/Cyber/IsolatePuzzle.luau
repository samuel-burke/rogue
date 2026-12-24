--!strict
-- The worm puzzle, with nothing from Roblox in it so it runs outside Studio.
-- A small network: a worm sits on one node and heads for a critical one. Cut
-- links until no path is left. Real containment works the same way: find the
-- fewest links whose loss splits the network, and cut those first.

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

type Rng = typeof(newRng(1))

-- x and y run from 0 to 1 across the drawing. The drawing is twice as wide as
-- it is tall, so x counts double when measuring.
export type Node = { x: number, y: number }
-- `at` is where its cut mark sits, as a share of the way from a to b. The
-- middle when there is none.
export type Edge = { a: number, b: number, at: number? }
export type Set = { [number]: boolean }
export type Puzzle = {
	nodes: { Node },
	edges: { Edge },
	start: number, -- where the worm begins
	target: number, -- the node it must not reach
	targetName: string,
	minCut: number, -- the fewest cuts that save the target at the start
	budget: number, -- how many cuts the player may have at once
	hop: number, -- seconds between the worm's hops
	level: number,
}
-- A smaller network, laid out for thumbs, for the short game (MiniGames/
-- Isolate.luau). `columns` is how many nodes stand in each column between the
-- worm and the target. No two cut marks are nearer than `gap`, in heights.
export type Shape = { columns: { number }, gap: number, slack: number, hop: number }

local Isolate = {}

Isolate.NODES = { 7, 8, 9, 10, 12 } -- by level
Isolate.SLACK = { 2, 1, 1, 0, 0 } -- cuts to spare, by level
Isolate.HOP = { 6, 5.2, 4.6, 4.2, 3.8 } -- seconds between hops, by level
Isolate.FIRST_HOP = 1.6 -- the first hop waits longer, to read the map
Isolate.TARGETS = { "SILO CONTROL", "WATER PLC", "GRID CORE", "RADAR NET", "FUEL PUMPS", "BASE DOORS" }
-- The fewest cuts each level asks for. Three would mostly let a quick player
-- just cut round the worm, so higher levels tighten the spare cuts instead.
local WANT = { 2, 2, 2, 2, 2 }

local ASPECT = 2
local REACH = 0.84 -- longest link, in heights
local NODE_CLEAR = 0.13 -- a link keeps this far from every other node
local MIDDLE_GAP = 0.15 -- the middles of two links, where the cut marks go
local TRIES = 40
local END_MARK = 0.7 -- short game: out here the links of an end node have spread

local function clampLevel(level: number): number
	return math.clamp(math.floor(level), 1, 5)
end

function Isolate.budget(level: number, minCut: number): number
	return minCut + Isolate.SLACK[clampLevel(level)]
end

function Isolate.hopSeconds(level: number): number
	return Isolate.HOP[clampLevel(level)]
end

-- Each node's links that are still standing: { node, edge index } pairs.
local function links(count: number, edges: { Edge }, cut: Set?): { { { number } } }
	local out: { { { number } } } = {}
	for node = 1, count do
		out[node] = {}
	end
	for index, edge in edges do
		if not (cut and cut[index]) then
			table.insert(out[edge.a], { edge.b, index })
			table.insert(out[edge.b], { edge.a, index })
		end
	end
	return out
end

local function toSet(from: (number | Set)?, fallback: number): Set
	if from == nil then
		return { [fallback] = true }
	elseif type(from) == "number" then
		return { [from] = true }
	end
	local copy: Set = {}
	for node, on in from do
		if on then
			copy[node] = true
		end
	end
	return copy
end

-- Every node the worm could get to from `from` (the start, one node, or a set)
-- without crossing a cut link.
function Isolate.reach(puzzle: Puzzle, cut: Set?, from: (number | Set)?): Set
	local around = links(#puzzle.nodes, puzzle.edges, cut)
	local seen = toSet(from, puzzle.start)
	local queue: { number } = {}
	for node = 1, #puzzle.nodes do
		if seen[node] then
			table.insert(queue, node)
		end
	end
	local at = 1
	while at <= #queue do
		local node = queue[at]
		at += 1
		for _, link in around[node] do
			local other = link[1]
			if not seen[other] then
				seen[other] = true
				table.insert(queue, other)
			end
		end
	end
	return seen
end

function Isolate.hasPath(puzzle: Puzzle, cut: Set?, from: (number | Set)?): boolean
	return Isolate.reach(puzzle, cut, from)[puzzle.target] == true
end

-- True once the worm, wherever it has got to, can no longer reach the target.
function Isolate.isolated(puzzle: Puzzle, cut: Set?, infected: Set?): boolean
	return not Isolate.hasPath(puzzle, cut, infected)
end

-- The most separate paths from the sources to the sink, which is the same as
-- the fewest links to cut (max-flow, min-cut). Each link carries one.
local function maxFlow(count: number, edges: { Edge }, cut: Set?, sources: Set, sink: number): number
	if sources[sink] then
		return math.huge
	end
	local hub = count + 1
	local plenty = #edges + 1
	local room: { { number } } = {}
	for node = 1, hub do
		room[node] = table.create(hub, 0)
	end
	for index, edge in edges do
		if not (cut and cut[index]) and edge.a ~= edge.b then
			room[edge.a][edge.b] += 1
			room[edge.b][edge.a] += 1
		end
	end
	for node = 1, count do
		if sources[node] then
			room[hub][node] = plenty
		end
	end
	local flow = 0
	while true do
		local from = table.create(hub, 0)
		from[hub] = hub
		local queue = { hub }
		local at = 1
		while at <= #queue and from[sink] == 0 do
			local node = queue[at]
			at += 1
			for other = 1, hub do
				if from[other] == 0 and room[node][other] > 0 then
					from[other] = node
					table.insert(queue, other)
				end
			end
		end
		if from[sink] == 0 then
			break
		end
		local push = plenty
		local node = sink
		while node ~= hub do
			push = math.min(push, room[from[node]][node])
			node = from[node]
		end
		node = sink
		while node ~= hub do
			local back = from[node]
			room[back][node] -= push
			room[node][back] += push
			node = back
		end
		flow += push
	end
	return flow
end

-- The fewest links still to cut to keep `from` (the start by default) away
-- from the target. 0 means it is already cut off.
function Isolate.minCut(puzzle: Puzzle, cut: Set?, from: (number | Set)?): number
	return maxFlow(#puzzle.nodes, puzzle.edges, cut, toSet(from, puzzle.start), puzzle.target)
end

-- Hops from each node to the target over links still standing.
local function hopsToTarget(puzzle: Puzzle, cut: Set?): { [number]: number }
	local around = links(#puzzle.nodes, puzzle.edges, cut)
	local hops: { [number]: number } = { [puzzle.target] = 0 }
	local queue = { puzzle.target }
	local at = 1
	while at <= #queue do
		local node = queue[at]
		at += 1
		for _, link in around[node] do
			local other = link[1]
			if hops[other] == nil then
				hops[other] = hops[node] + 1
				table.insert(queue, other)
			end
		end
	end
	return hops
end

-- The link the worm crosses next and the node it lands on: always one step
-- along a shortest way to the target, lowest link number on a tie. Nil when it
-- has no way left.
function Isolate.nextHop(puzzle: Puzzle, cut: Set?, infected: Set): (number?, number?)
	local hops = hopsToTarget(puzzle, cut)
	local bestEdge: number? = nil
	local bestNode: number? = nil
	local bestHops = math.huge
	for index, edge in puzzle.edges do
		if not (cut and cut[index]) then
			local landing: number? = nil
			if infected[edge.a] and not infected[edge.b] then
				landing = edge.b
			elseif infected[edge.b] and not infected[edge.a] then
				landing = edge.a
			end
			if landing then
				local away = hops[landing]
				if away and away < bestHops then
					bestEdge, bestNode, bestHops = index, landing, away
				end
			end
		end
	end
	return bestEdge, bestNode
end

-- Moves the worm one hop. Marks the new node in `infected` and gives it back.
function Isolate.spread(puzzle: Puzzle, cut: Set?, infected: Set): number?
	local _, node = Isolate.nextHop(puzzle, cut, infected)
	if node then
		infected[node] = true
	end
	return node
end

-- How many links each node has.
local function degrees(count: number, edges: { Edge }): { number }
	local out = table.create(count, 0)
	for _, edge in edges do
		out[edge.a] += 1
		out[edge.b] += 1
	end
	return out
end

local function connected(count: number, edges: { Edge }): boolean
	local around = links(count, edges, nil)
	local seen: Set = { [1] = true }
	local queue = { 1 }
	local at = 1
	while at <= #queue do
		local node = queue[at]
		at += 1
		for _, link in around[node] do
			if not seen[link[1]] then
				seen[link[1]] = true
				table.insert(queue, link[1])
			end
		end
	end
	return #queue == count
end

function Isolate.connected(puzzle: Puzzle): boolean
	return connected(#puzzle.nodes, puzzle.edges)
end

local function turn(ax: number, ay: number, bx: number, by: number, cx: number, cy: number): number
	return (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
end

local function properlyCross(a: Node, b: Node, c: Node, d: Node): boolean
	local ax, bx, cx, dx = a.x * ASPECT, b.x * ASPECT, c.x * ASPECT, d.x * ASPECT
	local d1 = turn(cx, c.y, dx, d.y, ax, a.y)
	local d2 = turn(cx, c.y, dx, d.y, bx, b.y)
	local d3 = turn(ax, a.y, bx, b.y, cx, c.y)
	local d4 = turn(ax, a.y, bx, b.y, dx, d.y)
	return ((d1 > 0 and d2 < 0) or (d1 < 0 and d2 > 0)) and ((d3 > 0 and d4 < 0) or (d3 < 0 and d4 > 0))
end

local function gap2(ax: number, ay: number, bx: number, by: number): number
	return (ax - bx) * (ax - bx) + (ay - by) * (ay - by)
end

-- Squared distance from point p to the segment a-b.
local function toSegment2(p: Node, a: Node, b: Node): number
	local px, ax, bx = p.x * ASPECT, a.x * ASPECT, b.x * ASPECT
	local dx, dy = bx - ax, b.y - a.y
	local along = ((px - ax) * dx + (p.y - a.y) * dy) / math.max(dx * dx + dy * dy, 1e-9)
	along = math.clamp(along, 0, 1)
	return gap2(px, p.y, ax + dx * along, a.y + dy * along)
end

-- Places the nodes: the worm far left, the target far right, the rest in
-- columns of up to three between them. Gives back each node's column too.
local function place(rng: Rng, count: number, shape: Shape?): ({ Node }, { number }, number)
	local middle = count - 2
	local columns = if shape then #shape.columns else math.ceil(middle / 3)
	local nodes: { Node } = { { x = 0, y = 0.3 + rng.next() * 0.4 } }
	local column: { number } = { 0 }
	-- The end columns get three each when they can, so neither the worm nor the
	-- target is easy to wall in. The rest go to the columns between.
	local sizes = table.create(columns, 0)
	if shape then
		nodes[1].y = 0.5
		sizes = shape.columns
	elseif columns == 2 then
		local full = rng.int(1, 2)
		sizes[full] = 3
		sizes[3 - full] = middle - 3
	else
		sizes[1], sizes[columns] = 3, 3
		local left = middle - 6
		local c = 2
		while left > 0 do
			if sizes[c] < 3 then
				sizes[c] += 1
				left -= 1
			end
			c = if c >= columns - 1 then 2 else c + 1
		end
	end
	for c = 1, columns do
		local rows = { 0.08, 0.5, 0.92 }
		if shape and sizes[c] == 2 then
			rows = { 0.12, 0.88 }
		elseif sizes[c] == 2 then
			table.remove(rows, rng.int(1, 3))
		elseif sizes[c] == 1 then
			rows = { 0.3 + rng.next() * 0.4 }
		end
		for _, y in rows do
			table.insert(nodes, {
				x = c / (columns + 1) + (rng.next() - 0.5) * 0.06,
				y = math.clamp(y + (rng.next() - 0.5) * 0.14, 0, 1),
			})
			table.insert(column, c)
		end
	end
	table.insert(nodes, { x = 1, y = if shape then 0.5 else 0.3 + rng.next() * 0.4 })
	table.insert(column, columns + 1)
	return nodes, column, columns
end

-- Joins near nodes, shortest first, never crossing, never brushing a node,
-- and never putting two cut marks on top of each other.
local function join(nodes: { Node }, shape: Shape?): { Edge }
	local middleGap = if shape then shape.gap else MIDDLE_GAP
	local options: { { number } } = {}
	local count = #nodes
	for a = 1, count - 1 do
		for b = a + 1, count do
			local length2 = gap2(nodes[a].x * ASPECT, nodes[a].y, nodes[b].x * ASPECT, nodes[b].y)
			if length2 <= REACH * REACH then
				table.insert(options, { length2, a, b })
			end
		end
	end
	table.sort(options, function(p: { number }, q: { number }): boolean
		if p[1] ~= q[1] then
			return p[1] < q[1]
		elseif p[2] ~= q[2] then
			return p[2] < q[2]
		end
		return p[3] < q[3]
	end)
	local edges: { Edge } = {}
	local middles: { Node } = {}
	for _, pair in options do
		local a, b = pair[2], pair[3]
		local na, nb = nodes[a], nodes[b]
		local fits = true
		for _, edge in edges do
			if edge.a ~= a and edge.a ~= b and edge.b ~= a and edge.b ~= b then
				if properlyCross(na, nb, nodes[edge.a], nodes[edge.b]) then
					fits = false
					break
				end
			end
		end
		local mid = { x = (na.x + nb.x) / 2, y = (na.y + nb.y) / 2 }
		local at: number? = nil
		if shape and (a == 1 or b == count) then
			local share = if a == 1 then END_MARK else 1 - END_MARK
			mid = { x = na.x + (nb.x - na.x) * share, y = na.y + (nb.y - na.y) * share }
			at = share
		end
		if fits then
			for other, node in nodes do
				if other ~= a and other ~= b then
					if toSegment2(node, na, nb) < NODE_CLEAR * NODE_CLEAR then
						fits = false
						break
					end
				end
			end
		end
		if fits then
			for _, other in middles do
				if gap2(mid.x * ASPECT, mid.y, other.x * ASPECT, other.y) < middleGap * middleGap then
					fits = false
					break
				end
			end
		end
		if fits then
			table.insert(edges, { a = a, b = b, at = at })
			table.insert(middles, mid)
		end
	end
	return edges
end

local function shuffle(rng: Rng, list: { any })
	for index = #list, 2, -1 do
		local other = rng.int(1, index)
		list[index], list[other] = list[other], list[index]
	end
end

-- Takes out the link at `index` if the network stays in one piece and no
-- node is left with fewer than `least` links.
local function tryRemove(count: number, edges: { Edge }, index: number, least: number): boolean
	local edge = edges[index]
	local degree = degrees(count, edges)
	if degree[edge.a] <= least or degree[edge.b] <= least then
		return false
	end
	table.remove(edges, index)
	if connected(count, edges) then
		return true
	end
	table.insert(edges, index, edge)
	return false
end

type Try = { nodes: { Node }, edges: { Edge }, minCut: number, score: number }

local function attempt(rng: Rng, tier: number, want: number, shape: Shape?): Try?
	local count = Isolate.NODES[tier]
	if shape then
		count = 2
		for _, size in shape.columns do
			count += size
		end
	end
	local nodes, column, columns = place(rng, count, shape)
	local edges = join(nodes, shape)
	if not connected(count, edges) then
		return nil
	end

	-- A seam between two columns. Every way across it is a link that crosses
	-- it, so thinning those makes a choke point in the middle.
	local seam = if columns >= 4 then rng.int(2, columns - 1) else rng.int(1, columns - 1)
	local function crossing(edge: Edge): boolean
		local ca, cb = column[edge.a], column[edge.b]
		return (ca <= seam) ~= (cb <= seam)
	end
	local across: { Edge } = {}
	for _, edge in edges do
		if crossing(edge) then
			table.insert(across, edge)
		end
	end
	shuffle(rng, across)
	local left = #across
	for _, edge in across do
		if left <= want then
			break
		end
		local index = table.find(edges, edge)
		if index and tryRemove(count, edges, index, 1) then
			left -= 1
		end
	end

	-- Thin out the rest a little so it reads at a glance.
	local others: { Edge } = {}
	for _, edge in edges do
		if not crossing(edge) then
			table.insert(others, edge)
		end
	end
	shuffle(rng, others)
	for _, edge in others do
		if rng.next() < 0.3 then
			local index = table.find(edges, edge)
			if index then
				tryRemove(count, edges, index, 2)
			end
		end
	end

	local start, target = 1, count
	local minCut = maxFlow(count, edges, nil, { [start] = true }, target)
	local degree = degrees(count, edges)
	local score = 0
	if minCut == want then
		score += 4
	end
	if minCut >= 2 then
		score += 2
	end
	if degree[start] > minCut then
		score += 1
	end
	if degree[target] > minCut then
		score += 1
	end
	return { nodes = nodes, edges = edges, minCut = minCut, score = score }
end

-- The same level and seed always make the same network. With a shape, a small
-- one of that shape.
function Isolate.generate(level: number, seed: number, shape: Shape?): Puzzle
	local tier = clampLevel(level)
	local rng = newRng(seed + tier * 7919)
	local want = WANT[tier]
	local best: Try? = nil
	for _ = 1, TRIES do
		local try = attempt(rng, tier, want, shape)
		if try and try.minCut >= 1 and (best == nil or try.score > best.score) then
			best = try
			if try.score >= 8 then
				break
			end
		end
	end
	local chosen = best
	if chosen == nil then
		-- Never seen in testing. A plain ladder so the game always has a puzzle.
		local count = Isolate.NODES[tier]
		local nodes: { Node } = {}
		local edges: { Edge } = {}
		for index = 1, count do
			nodes[index] = { x = (index - 1) / (count - 1), y = if index % 2 == 0 then 0.25 else 0.75 }
			if index > 1 then
				table.insert(edges, { a = index - 1, b = index })
			end
		end
		chosen = { nodes = nodes, edges = edges, minCut = 1, score = 0 }
	end
	assert(chosen, "no puzzle")
	local names = Isolate.TARGETS
	return {
		nodes = chosen.nodes,
		edges = chosen.edges,
		start = 1,
		target = #chosen.nodes,
		targetName = names[rng.int(1, #names)],
		minCut = chosen.minCut,
		budget = if shape then chosen.minCut + shape.slack else Isolate.budget(tier, chosen.minCut),
		hop = if shape then shape.hop else Isolate.hopSeconds(tier),
		level = tier,
	}
end

return Isolate
