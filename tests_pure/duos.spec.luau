--!nocheck
-- The rules of the pressure game for two: nobody can win it alone while a partner is
-- there, a pair that talks can, and one player left alone still can. And the words
-- of the callout buttons, for every game for two.

local Valves = require("../src/shared/Cyber/ValvesDuo")
local Relay = require("../src/shared/Cyber/RelayDuo")
local RelayPuzzle = require("../src/shared/Cyber/RelayPuzzle")
local Water = require("../src/shared/Cyber/WaterBalance")
local HuntDay = require("../src/shared/HuntDay")
local Pair = require("./support/pair")
local Callouts = require("../src/shared/Callouts")

local SEEDS = 60

return function(t)
	-- PRESSURE ----------------------------------------------------------------
	t.test("water: there is never more or less of it, and it takes both wheels", function()
		for level = 1, 5 do
			for seed = 1, SEEDS * 3 do
				local game = Valves.new(seed * 7919, level, 0)
				local tag = `level {level} seed {seed}`
				local function sum()
					local all = 0
					for pipe = 1, 3 do
						all += Water.pressure(game.water, pipe)
					end
					return all
				end
				t.ok(math.abs(sum() - 1.5) < 1e-6, tag)
				for pipe = 1, 3 do
					local at = Water.pressure(game.water, pipe)
					t.ok(at > 0.05 and at < 0.92, `{tag}: pipe {pipe} begins at {at}`)
				end
				t.ok(not Water.isBalanced(game.water), `{tag}: nothing to do`)
				-- With the pipe in the middle left alone there is one answer, and one wheel is
				-- never enough.
				local turns = Water.answer(game.water, Valves.MIDDLE)
				t.ok(math.abs(turns[1]) > 0.5 and math.abs(turns[2]) > 0.5, `{tag}: {turns[1]} and {turns[2]} turns`)
				Water.wind(game.water, 1, turns[1])
				t.ok(not Water.isBalanced(game.water), `{tag}: one wheel did it`)
				Water.wind(game.water, 2, turns[2])
				t.ok(Water.isBalanced(game.water), `{tag}: the answer is not it`)
				t.ok(math.abs(sum() - 1.5) < 1e-6, tag)
			end
		end
	end)

	t.test("pressure: a wheel turns no faster than hands can, whatever is asked for", function()
		local game = Valves.new(3, 5, 0)
		Valves.step(game, 0.1, true, true)
		Water.wind(game.water, 1, -3) -- plenty to shut
		local before = game.water.turned[1]
		for tick = 1, 20 do
			Valves.act(game, 1, "Wind", 1000, 0.1 + tick * 0.1)
		end
		local much = game.water.turned[1] - before
		t.ok(much > 1 and much <= 2.6 * Valves.FASTEST, `{much} turns in 2 s`)
		for _, bad in { 0 / 0, "far", {} } do
			t.ok(not Valves.act(game, 1, "Wind", bad, 3), "took nonsense")
		end
		t.ok(not Valves.act(game, 1, "Wind", 0, 3), "a hand that only holds moved it")
		t.ok(not Valves.act(game, 1, "WindOther", 1, 3), "wound the partner's")
		before = game.water.turned[1]
		t.ok(Valves.act(game, 1, "Wind", -0.1, 3.2), "it can be opened too")
		t.ok(game.water.turned[1] < before)
	end)

	t.test("pressure: EON turns back a wheel nobody holds, and not one that is held", function()
		for seed = 1, 40 do
			local game = Valves.new(seed * 331, 2, 0)
			local clock, moved = 0, false
			local function on(isHeld)
				for _ = 1, 400 do
					clock += 0.1
					if isHeld then
						Valves.act(game, 1, "Wind", 0, clock)
						Valves.act(game, 2, "Wind", 0, clock)
					end
					local before = table.clone(game.water.turned)
					Valves.step(game, clock, true, true)
					for side = 1, 2 do
						t.ok(not isHeld or game.water.turned[side] == before[side], "turned under a hand")
						moved = moved or game.water.turned[side] ~= before[side]
					end
					if game.kicks >= 3 or game.bursts > 0 then
						break
					end
				end
			end
			on(true)
			-- With both held it goes for the third pipe.
			t.ok(game.kicks >= 3 or game.bursts > 0, `seed {seed}: it sat still`)
			t.eq(game.water.turned[1], 0)
			game.kicks, game.bursts = 0, 0
			on(false)
			t.ok(moved, `seed {seed}: it left the wheels alone`)
		end
	end)

	t.test("pressure: nobody at the wheels, and it waits", function()
		local game = Valves.new(9, 3, 0)
		for tick = 1, 600 do
			Valves.step(game, tick * 0.1, false, false)
		end
		t.eq(game.kicks, 0)
		t.eq(game.lit, 0)
	end)

	t.test("pressure: a pair that talks wins in time, one that does not hardly ever, alone is possible", function()
		for level = 1, 5 do
			local talked, quiet, alone, seconds = 0, 0, 0, 0
			for seed = 1, SEEDS do
				local clock = HuntDay.DUO_SECONDS[level] - 8
				local took = Pair.play(seed * 7919, level, Pair.GOOD, clock)
				talked += if took then 1 else 0
				seconds += took or clock
				quiet += if Pair.play(seed * 7919, level, Pair.QUIET, clock) then 1 else 0
				alone += if Pair.play(seed * 7919, level, Pair.ALONE, clock) then 1 else 0
			end
			local tag = `level {level}: {talked} talked, {quiet} did not, {alone} alone, of {SEEDS}, {seconds / SEEDS} s`
			t.ok(talked >= SEEDS * (if level <= 3 then 0.9 else 0.6), tag)
			t.ok(quiet <= SEEDS * 0.15, tag)
			t.ok(alone >= SEEDS * 0.9, tag)
			t.ok(seconds / SEEDS > 11, tag .. ": too easy")
		end
	end)

	-- RELAY -------------------------------------------------------------------
	-- A pretend pair. `press` seconds between presses, `say` to see EON's hand, say it, be
	-- heard and press (0 for never), `alone` for one person with everything.
	local function relay(seed, level, who, most)
		local game = Relay.new(seed, level, 0)
		local free = { 1, 1 } -- when each has a hand free
		local saidAt, said = nil, nil
		local clock = 0
		while clock < most do
			clock += 0.1
			Relay.step(game, clock, true, not who.alone)
			if game.isWon then
				return clock + game.cost, game
			end
			local grip = game.grip
			if grip and grip ~= said then
				said, saidAt = grip, clock + who.say
			end
			if grip and who.say > 0 and clock >= saidAt then
				Relay.act(game, if who.alone then 1 else Relay.owner(grip.index), "Turn", grip.index, clock)
			end
			local call = game.call
			local way = if call then RelayPuzzle.route(game.board, call.index, call.side) else nil
			if way then
				continue
			end
			local best = nil
			for _, line in RelayPuzzle.lines(game.board, 12, call and call.index, call and call.side) do
				best = if not best or line.taps < best.taps then line else best
			end
			if not best then
				continue
			end
			for side = 1, if who.alone then 1 else 2 do
				if clock >= free[side] then
					for _, one in best.steps do
						if one.taps > 0 and (who.alone or Relay.owner(one.index) == side) then
							Relay.act(game, side, "Turn", one.index, clock)
							free[side] = clock + who.press
							break
						end
					end
				end
			end
		end
		return nil, game
	end

	t.test("relay for two: only one's own pieces, and only a hold saves the one EON has", function()
		local game = Relay.new(5, 3, 0)
		Relay.step(game, 0.1, true, true)
		t.ok(Relay.act(game, 1, "Turn", 1, 0.2) and not Relay.act(game, 1, "Turn", 2, 0.2), "turned the partner's")
		t.ok(Relay.act(game, 2, "Turn", 2, 0.2))
		for _, bad in { 0, 16, 1.5, 0 / 0, "1", {} } do
			t.ok(not Relay.act(game, 1, "Turn", bad, 0.3), "took nonsense")
		end
		local stood = game.board.tiles[3].turn
		game.grip = { index = 3, at = 9 }
		t.ok(Relay.act(game, 1, "Turn", 3, 0.4))
		t.eq(game.board.tiles[3].turn, stood, "a hold turned it")
		t.eq(game.grip, nil)
		-- The partner leaves, and every piece is free.
		Relay.step(game, 0.5, true, false)
		t.ok(Relay.act(game, 1, "Turn", 2, 0.6))
		local before = game.board.tiles[3].turn
		game.grip = { index = 3, at = 0.7 }
		Relay.step(game, 0.6, false, false)
		Relay.step(game, 5, false, false)
		t.eq(game.board.tiles[3].turn, before, "it went on with nobody there")
	end)

	t.test("relay for two: a pair that talks wins in time, one that does not is worse off, alone is possible", function()
		for level = 1, 5 do
			local clock = HuntDay.DUO_SECONDS[level] - 8
			local won, sums = {}, {}
			for name, who in {
				talk = { press = 0.9, say = 1.5 },
				quiet = { press = 0.9, say = 0 },
				alone = { press = 0.7, say = 0.8, alone = true },
			} do
				won[name], sums[name] = 0, 0
				for seed = 1, SEEDS do
					local took = relay(seed * 7919, level, who, clock)
					took = if took and took <= clock then took else nil
					won[name] += if took then 1 else 0
					sums[name] += took or clock
				end
			end
			local tag = `level {level}: {won.talk} talked ({sums.talk / SEEDS} s), {won.quiet} did not, {won.alone} alone, of {SEEDS}`
			t.ok(won.talk >= SEEDS * (if level <= 3 then 0.9 else 0.7), tag)
			-- The first step forgives it.
			t.ok(level == 1 or won.quiet <= won.talk * 0.5, tag)
			t.ok(won.alone >= SEEDS * 0.7, tag)
			t.ok(sums.talk / SEEDS > 11, tag .. ": too easy")
		end
	end)

	-- CALLOUTS ----------------------------------------------------------------
	t.test("callouts: every game for two has words for both sides that fit", function()
		local games = {
			RadarTwo = false,
			IsolateTwo = require("../src/shared/Cyber/IsolateDuo"),
			ValvesTwo = Valves,
			RelayTwo = Relay,
			Keys = false,
		}
		for kind, Rules in games do
			for level = 1, 5 do
				local picture = if Rules then Rules.share(Rules.new(level * 31, level, 0)) else nil
				for side = 1, 2 do
					local words = Callouts.words(kind, side, picture)
					t.ok(#words >= 2 and #words <= Callouts.MOST, `{kind} side {side}: {#words} words`)
					for _, word in words do
						t.ok(#word >= 1 and #word <= 12, `{kind}: "{word}" is too long`)
					end
				end
			end
		end
		t.eq(#Callouts.words("Breakers", 1, nil), 0)
		t.eq(#Callouts.words("IsolateTwo", 1, nil), 0, "no picture yet")
	end)
end
