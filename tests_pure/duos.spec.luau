--!nocheck
-- The rules of the pressure game for two: nobody can win it alone while a partner is
-- there, a pair that talks can, and one player left alone still can. And the words
-- of the callout buttons, for every game for two.

local Valves = require("../src/shared/Cyber/ValvesDuo")
local Callouts = require("../src/shared/Callouts")

local SEEDS = 150

local function each(run)
	for level = 1, 5 do
		for seed = 1, SEEDS do
			run(seed * 7919, level, `level {level} seed {seed}`)
		end
	end
end

-- Runs a game with both ends manned, 10 steps a second, with `play` each step.
-- Gives back how long it took, or nil.
local function run(Rules, seed, level, isFirst, isSecond, limit, play)
	local game = Rules.new(seed, level, 100)
	local clock = 100
	local paid = 0
	while clock < 100 + limit do
		clock += 0.1
		Rules.step(game, clock, isFirst, isSecond)
		play(game, clock)
		paid += game.cost
		game.cost = 0
		if game.isWon then
			return clock - 100, paid, game
		end
	end
	return nil, paid, game
end

return function(t)
	-- PRESSURE ----------------------------------------------------------------
	t.test("pressure: a wheel turns no faster than hands can, whatever is asked for", function()
		local game = Valves.new(3, 5, 0)
		Valves.step(game, 0.1, true, true)
		for tick = 1, 20 do
			Valves.act(game, 1, "Wind", 1000, 0.1 + tick * 0.1)
		end
		t.ok(game.wheels[1].turned <= 2.6 * Valves.FASTEST, `{game.wheels[1].turned} turns in 2 s`)
		for _, bad in { -1, 0, 0 / 0, "1" } do
			t.ok(not Valves.act(game, 1, "Wind", bad, 3), `took {bad}`)
		end
		t.ok(not Valves.act(game, 1, "WindOther", 1, 3), "wound the partner's")
	end)

	t.test("pressure: winding through a surge kicks back once, letting go does not", function()
		local game = Valves.new(3, 3, 0)
		Valves.step(game, 0.1, true, true)
		game.wheels[1].turned = 4
		local clock = 0.1
		while game.wheels[1].mode ~= "Surge" do
			clock += 0.1
			Valves.step(game, clock, true, true)
		end
		t.ok(not Valves.act(game, 1, "Wind", 0.1, clock + 0.05), "kicked at once")
		t.ok(Valves.act(game, 1, "Wind", 0.1, clock + 0.5))
		t.ok(not Valves.act(game, 1, "Wind", 0.1, clock + 0.7), "kicked twice")
		t.ok(math.abs(game.wheels[1].turned - (4 - Valves.KICK)) < 0.01)
		t.eq(game.wheels[1].kicks, 1)
		t.eq(game.wheels[2].kicks, 0)
	end)

	t.test("pressure: listening wins in time, winding blind loses far more, alone is possible", function()
		local careful, blind = 0, 0
		each(function(seed, level, tag)
			local function play(isListening, isPair)
				return function(game, clock)
					for side = 1, 2 do
						local at = side
						if not isPair then
							at = if game.wheels[1].mode ~= "Shut" then 1 else 2
						end
						local wheel = game.wheels[at]
						-- They hear it half a second after the warning.
						local isTold = wheel.mode == "Surge" or (wheel.mode == "Warn" and wheel.modeEnds - clock < Valves.WARN_SECONDS - 0.9)
						if not (isListening and isTold) then
							Valves.act(game, if isPair then side else 1, if isPair or at == 1 then "Wind" else "WindOther", 0.09, clock)
						end
						if not isPair then
							break
						end
					end
				end
			end
			local took, paid = run(Valves, seed, level, true, true, 50, play(true, true))
			t.ok(took, `{tag}: a careful pair ran out of time`)
			careful += took + paid
			local tookBlind, paidBlind = run(Valves, seed, level, true, true, 200, play(false, true))
			blind += (tookBlind or 200) + paidBlind
			t.ok(run(Valves, seed, level, true, false, 58, play(true, false)), `{tag}: one ran out of time`)
		end)
		t.ok(blind > careful * 1.25, `blind {blind} against {careful}`)
	end)

	-- CALLOUTS ----------------------------------------------------------------
	t.test("callouts: every game for two has words for both sides that fit", function()
		local games = {
			RadarTwo = false,
			IsolateTwo = require("../src/shared/Cyber/IsolateDuo"),
			ValvesTwo = Valves,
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
