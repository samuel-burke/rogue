--!strict
-- WORM for two: it always takes both players, in the same gap, and a pair that
-- finds the gate in time wins.

local Isolate = require("../src/shared/Cyber/IsolatePuzzle")
local Duo = require("../src/shared/Cyber/IsolateDuo")

local SEEDS = 120

-- The links in one gap of one half.
local function inGap(net: Duo.Net, half: number, gap: number): { number }
	local list = {}
	for index, link in net.links do
		if link.half == half and link.gap == gap then
			table.insert(list, index)
		end
	end
	return list
end

local function each(run: (Duo.Net, string) -> ())
	for level = 1, 5 do
		for seed = 1, SEEDS do
			run(Duo.generate(seed * 7919, level), `level {level} seed {seed}`)
		end
	end
end

return function(t)
	t.test("same seed, same network", function()
		for level = 1, 5 do
			local a, b = Duo.generate(4242, level), Duo.generate(4242, level)
			t.eq(#a.links, #b.links)
			t.eq(a.gate, b.gate)
			t.eq(a.targetName, b.targetName)
			for index, link in a.links do
				t.eq(link.a, b.links[index].a)
				t.eq(link.b, b.links[index].b)
			end
		end
	end)

	t.test("two cuts are enough, and only in the gate, one from each half", function()
		each(function(net, tag)
			t.eq(Isolate.minCut(net.puzzle), 2, `{tag}: fewest cuts`)
			local found = 0
			for a = 1, #net.links do
				for b = a + 1, #net.links do
					if Isolate.isolated(net.puzzle, { [a] = true, [b] = true }, nil) then
						found += 1
						local one, two = net.links[a], net.links[b]
						t.ok(one.half ~= two.half and one.half > 0 and two.half > 0, `{tag}: one half did it alone`)
						t.eq(one.gap, net.gate, `{tag}: first cut's gap`)
						t.eq(two.gap, net.gate, `{tag}: second cut's gap`)
					end
				end
			end
			t.eq(found, 1, `{tag}: ways to do it in two`)
		end)
	end)

	t.test("nobody can save it alone, however many cuts", function()
		each(function(net, tag)
			for half = 1, 2 do
				local cut = {}
				for index, link in net.links do
					if link.half == half or link.half == 0 then
						cut[index] = true
					end
				end
				t.ok(Isolate.hasPath(net.puzzle, cut), `{tag}: half {half} alone`)
			end
		end)
	end)

	t.test("each half has a decoy or the other does, never in the same gap", function()
		each(function(net, tag)
			local shared = 0
			for gap = 1, net.cols + 1 do
				local top, bottom = #inGap(net, 1, gap), #inGap(net, 2, gap)
				t.ok(top >= 1 and bottom >= 1, `{tag}: gap {gap} is empty`)
				if top == 1 and bottom == 1 then
					shared += 1
				end
			end
			t.eq(shared, 1, `{tag}: gaps thin in both`)
			t.eq(#inGap(net, 1, 1), 2, `{tag}: the worm's end is wide`)
		end)
	end)

	t.test("a pair that cuts the gate wins", function()
		each(function(net, tag)
			local game = Duo.new(1, net.level, 0)
			game.net = net
			Duo.step(game, 0.1, true, true)
			t.ok(Duo.act(game, 1, "Link", inGap(net, 1, net.gate)[1], 1), `{tag}: top cut`)
			t.ok(not game.isWon, `{tag}: won with one cut`)
			t.ok(Duo.act(game, 2, "Link", inGap(net, 2, net.gate)[1], 2), `{tag}: bottom cut`)
			t.ok(game.isWon, `{tag}: not won`)
		end)
	end)

	t.test("there is time to find the gate before the worm is past it", function()
		each(function(net, tag)
			local game = Duo.new(1, net.level, 0)
			game.net = net
			game.infected = { [net.start] = true }
			local clock = 0
			while game.breaches == 0 and clock < 120 do
				clock += 0.1
				Duo.step(game, clock, true, true)
			end
			t.ok(clock >= 17, `{tag}: past it after {clock} s`)
			t.ok(clock <= 60, `{tag}: never got there`)
			t.eq(game.cost, Duo.BREACH_COST, `{tag}: cost`)
			t.eq(next(game.cut), nil, `{tag}: starts over`)
		end)
	end)

	t.test("each end only cuts its own half and the crossings", function()
		local net = Duo.generate(99, 3)
		for index, link in net.links do
			t.eq(Duo.canCut(net, 1, index, false), link.half ~= 2, "top")
			t.eq(Duo.canCut(net, 2, index, false), link.half ~= 1, "bottom")
			t.ok(Duo.canCut(net, 1, index, true), "alone")
		end
		t.ok(not Duo.canCut(net, 1, 0, true) and not Duo.canCut(net, 1, 999, true) and not Duo.canCut(net, 1, 1.5, true), "no such link")
	end)

	t.test("cuts are shared, limited, and can be mended", function()
		local game = Duo.new(5, 4, 0)
		Duo.step(game, 0.1, true, true)
		local top, bottom = inGap(game.net, 1, 1), inGap(game.net, 2, 1)
		t.ok(Duo.act(game, 1, "Link", top[1], 1))
		t.ok(Duo.act(game, 2, "Link", bottom[1], 1))
		t.ok(not Duo.act(game, 1, "Link", top[2], 1), "over the limit")
		t.ok(not Duo.act(game, 2, "Link", top[1], 1), "the partner cannot mend it")
		t.ok(Duo.act(game, 1, "Link", top[1], 1), "mend")
		t.eq(game.cuts, 1)
		t.ok(Duo.act(game, 1, "Link", top[2], 1), "used again")
	end)

	t.test("bad requests do nothing", function()
		local game = Duo.new(5, 3, 0)
		Duo.step(game, 0.1, true, true)
		for _, extra in { "1", {}, true, -1, 0, 1000, 0 / 0, math.huge } :: { any } do
			t.ok(not Duo.act(game, 1, "Link", extra, 1), `took {extra}`)
		end
		t.ok(not Duo.act(game, 1, "Win", 1, 1), "wrong action")
	end)

	t.test("it waits for the first player, and is half as fast for one", function()
		local function timeToHop(isTop: boolean, isBottom: boolean): number
			local game = Duo.new(5, 3, 0)
			local clock = 0
			while next(game.infected, next(game.infected)) == nil and clock < 100 do
				clock += 0.1
				Duo.step(game, clock, isTop, isBottom)
			end
			return clock
		end
		local pair = timeToHop(true, true)
		t.ok(math.abs(pair - Duo.HOP[3] * Duo.FIRST_HOP) < 0.3, `a pair waits {pair}`)
		t.ok(math.abs(timeToHop(true, false) - pair * 2) < 0.5, "one player")
		t.ok(timeToHop(false, false) >= 100, "nobody there")
	end)

	t.test("one player can win from either end", function()
		for side = 1, 2 do
			local game = Duo.new(77, 5, 0)
			Duo.step(game, 0.1, side == 1, side == 2)
			for half = 1, 2 do
				t.ok(Duo.act(game, side, "Link", inGap(game.net, half, game.net.gate)[1], 1))
			end
			t.ok(game.isWon)
		end
	end)
end
