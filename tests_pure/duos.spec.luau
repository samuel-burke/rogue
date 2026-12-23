--!nocheck
-- The rules of the four newer two-player games: nobody can win one alone while a
-- partner is there, a pair that talks can, and one player left alone still can.

local Override = require("../src/shared/Cyber/OverrideDuo")
local Decrypt = require("../src/shared/Cyber/DecryptDuo")
local Backup = require("../src/shared/Cyber/BackupDuo")
local BackupPuzzle = require("../src/shared/Cyber/BackupPuzzle")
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
	-- OVERRIDE ----------------------------------------------------------------
	t.test("override: the same row for everyone, no key twice running, one fake from level 3", function()
		each(function(seed, level, tag)
			for round = 1, Override.ROUNDS do
				local steps, again = Override.steps(seed, level, round), Override.steps(seed, level, round)
				local fakes, last = 0, 0
				for index, step in steps do
					t.eq(step.key, again[index].key, tag)
					t.ok(step.key >= 1 and step.key <= 9 and step.key ~= last, `{tag}: key {step.key} after {last}`)
					last = step.key
					fakes += if step.isFake then 1 else 0
				end
				t.eq(fakes, if level >= 3 then 1 else 0, `{tag}: fakes`)
				t.ok(not steps[1].isFake and not steps[#steps].isFake, `{tag}: a fake at an end`)
				t.eq(#Override.code(seed, level, round), Override.LENGTHS[level][round], tag)
			end
		end)
	end)

	t.test("override: the watcher's own keypad is dead, and they swap", function()
		local game = Override.new(5, 3, 0)
		Override.step(game, 0.1, true, true)
		local code = Override.code(5, 3, 1)
		t.ok(not Override.act(game, 1, "Key", code[1], 1), "the watcher pressed")
		for _, key in code do
			t.ok(Override.act(game, 2, "Key", key, 1))
		end
		t.eq(game.round, 2)
		t.ok(not Override.act(game, 2, "Key", Override.code(5, 3, 2)[1], 4), "no swap")
		t.ok(Override.act(game, 1, "Key", Override.code(5, 3, 2)[1], 4), "side 1 presses now")
	end)

	t.test("override: hammering a wrong key costs once, and a late press after a round costs nothing", function()
		local game = Override.new(5, 1, 0)
		Override.step(game, 0.1, true, true)
		local code = Override.code(5, 1, 1)
		local bad = code[1] % 9 + 1
		t.ok(Override.act(game, 2, "Key", bad, 1))
		for tick = 1, 7 do
			t.ok(not Override.act(game, 2, "Key", bad, 1 + tick * 0.1), "counted again")
		end
		t.eq(game.cost, Override.WRONG_COST)
		t.eq(game.wrong, 1)
		t.ok(Override.act(game, 2, "Key", bad, 2), "a real second mistake still counts")
		t.eq(game.cost, Override.WRONG_COST * 2)
		-- Alone, the last key hit twice lands in the next round.
		local alone = Override.new(5, 1, 0)
		Override.step(alone, 0.1, true, false)
		for _, key in code do
			Override.act(alone, 1, "Key", key, 1)
		end
		t.eq(alone.round, 2)
		Override.act(alone, 1, "Key", code[#code], 1.2)
		t.eq(alone.cost, 0)
	end)

	t.test("override: a wrong key costs time and starts the round again, EON's key too", function()
		local game = Override.new(5, 3, 0)
		Override.step(game, 0.1, true, true)
		local code = Override.code(5, 3, 1)
		Override.act(game, 2, "Key", code[1], 1)
		Override.act(game, 2, "Key", code[2] % 9 + 1, 1)
		t.eq(game.entered, 0)
		t.eq(game.cost, Override.WRONG_COST)
		for _, bad in { 0, 10, 2.5, "3", 0 / 0 } do
			t.ok(not Override.act(game, 2, "Key", bad, 2), `took {bad}`)
		end
	end)

	t.test("override: one key is lit at a time, long enough to say it, and it repeats", function()
		for level = 1, 5 do
			local count = 5
			local long = count * Override.STEP[level] + Override.PAUSE
			local seen = {}
			for at = 0.0071, long - 0.01, 0.02 do
				local lit = Override.lit(level, count, at)
				seen[lit] = (seen[lit] or 0) + 0.02
				t.eq(Override.lit(level, count, at + long * 2), lit, "does not repeat")
			end
			for index = 1, count do
				t.ok(seen[index] >= 0.45, `level {level}: step {index} lit {seen[index]} s`)
			end
			t.eq(Override.lit(level, count, -0.5), 0)
		end
	end)

	t.test("override: a pair wins in time at every level, and so does one player", function()
		each(function(seed, level, tag)
			for _, isPair in { true, false } do
				local nextAt = 0
				local took = run(Override, seed, level, true, isPair, 54, function(game, clock)
					local code = Override.code(game.seed, game.level, game.round)
					local row = #Override.steps(game.seed, game.level, game.round) * Override.STEP[level]
					-- They hear the whole row once, then press it.
					if clock < math.max(nextAt, game.showAt + row) then
						return
					end
					nextAt = clock + 0.45
					local side = if isPair then 3 - Override.watcher(game.round) else 1
					Override.act(game, side, "Key", code[game.entered + 1], clock)
				end)
				t.ok(took, `{tag}: {if isPair then "a pair" else "one"} ran out of time`)
			end
		end)
	end)

	-- CODE LOCK ---------------------------------------------------------------
	t.test("code lock: only what was in the window counts, and only their own wheels", function()
		local game = Decrypt.new(9, 3, 0)
		Decrypt.step(game, 0.1, true, true)
		local wheel = game.wheels[1]
		-- Right as the wanted letter comes up.
		local at = 1
		while Decrypt.inWindow(wheel, 0, at) ~= wheel.target do
			at += 0.05
		end
		at += 0.1
		t.ok(not Decrypt.act(game, 2, "Stop", 100 + wheel.target, at), "the partner stopped it")
		t.ok(not Decrypt.act(game, 1, "Stop", 100 + wheel.target, at + wheel.seconds * 2.5), "stopped long after")
		for _, bad in { 0, 100, 199, 501, 1.5, "101", -100 } do
			t.ok(not Decrypt.act(game, 1, "Stop", bad, at), `took {bad}`)
		end
		t.ok(Decrypt.act(game, 1, "Stop", 100 + wheel.target, at))
		t.eq(wheel.stopped, wheel.target)
		t.eq(game.cost, 0)
	end)

	t.test("code lock: a wrong letter costs time and jams the wheel for a moment", function()
		local game = Decrypt.new(9, 3, 0)
		Decrypt.step(game, 0.1, true, true)
		local wheel = game.wheels[1]
		local at = 1
		while Decrypt.inWindow(wheel, 0, at) == wheel.target do
			at += 0.1
		end
		local letter = Decrypt.inWindow(wheel, 0, at)
		t.ok(Decrypt.act(game, 1, "Stop", 100 + letter, at))
		t.eq(game.cost, Decrypt.WRONG_COST)
		t.ok(not Decrypt.act(game, 1, "Stop", 100 + letter, at + 0.1), "no jam")
	end)

	t.test("code lock: new letters are never the old ones, and never on a stopped wheel", function()
		each(function(seed, level, tag)
			local game = Decrypt.new(seed, level, 0)
			Decrypt.step(game, 0.1, true, true)
			game.wheels[2].stopped = game.wheels[2].target
			for round = 1, 3 do
				local before = {}
				for index, wheel in game.wheels do
					before[index] = wheel.target
				end
				Decrypt.step(game, round * 20, true, true)
				for index, wheel in game.wheels do
					t.ok(wheel.letters[wheel.target], tag)
					if index == 2 or level < 3 then
						t.eq(wheel.target, before[index], `{tag}: changed`)
					else
						t.ok(wheel.target ~= before[index], `{tag}: the same letter`)
					end
				end
			end
		end)
	end)

	t.test("code lock: a press that was right when they made it is right when it gets here", function()
		local late, wrong = 0, 0
		each(function(seed, level, tag)
			if level < 3 then
				return
			end
			local game = Decrypt.new(seed, level, 0)
			Decrypt.step(game, 0.1, true, true)
			local change = game.changeAt
			local wheel = game.wheels[1]
			local old = wheel.target
			if Decrypt.inWindow(wheel, 0, change - 0.05) ~= old then
				return
			end
			Decrypt.step(game, change, true, true)
			t.ok(wheel.target ~= old, tag)
			-- Long after, the old letter is a wrong one.
			local after = change + wheel.seconds * #wheel.letters
			local other = table.clone(game)
			other.wheels = {}
			for index, each_ in game.wheels do
				other.wheels[index] = table.clone(each_)
			end
			if Decrypt.act(other, 1, "Stop", 100 + old, after - 0.05) then
				t.eq(other.cost, Decrypt.WRONG_COST, tag)
				wrong += 1
			end
			t.ok(Decrypt.act(game, 1, "Stop", 100 + old, change + 0.1), tag)
			t.eq(game.cost, 0, `{tag}: charged`)
			t.eq(wheel.stopped, old, tag)
			t.eq(Decrypt.share(game).want[1], old, `{tag}: both screens show it`)
			late += 1
		end)
		t.ok(late > 20 and wrong > 20, `tried {late} late and {wrong} wrong`)
	end)

	t.test("code lock: a pair wins in time, and so does one player", function()
		each(function(seed, level, tag)
			for _, isPair in { true, false } do
				local heardAt, heard = {}, {}
				local took = run(Decrypt, seed, level, true, isPair, 50, function(game, clock)
					for index, wheel in game.wheels do
						-- A new letter takes a few seconds to be read out.
						if heard[index] ~= wheel.target then
							heard[index], heardAt[index] = wheel.target, clock + 1.5 * (if isPair then (index - 1) % 2 + 1 else index)
						end
						if wheel.stopped == 0 and clock >= heardAt[index] and Decrypt.inWindow(wheel, game.began, clock) == wheel.target then
							Decrypt.act(game, if isPair then Decrypt.sideOf(index) else 1, "Stop", index * 100 + wheel.target, clock)
						end
					end
				end)
				t.ok(took, `{tag}: {if isPair then "a pair" else "one"} ran out of time`)
			end
		end)
	end)

	-- RANSOMWARE --------------------------------------------------------------
	t.test("ransomware: one right answer, and in one server at least neither can tell alone", function()
		each(function(seed, level, tag)
			local servers = Backup.generate(seed, level)
			local traps = 0
			for round, server in servers do
				local list = server.puzzle.snapshots
				t.ok(#list <= 8, `{tag}: {#list} do not fit with YES and NO`)
				t.eq(BackupPuzzle.solve(server.puzzle), server.answer, `{tag} server {round}`)
				t.eq(BackupPuzzle.verdict(server.puzzle, server.answer), "Right", tag)
				-- The scanner alone would take the newest that is not scrambled.
				if server.puzzle.infectedFrom - 1 ~= server.answer then
					traps += 1
				end
				-- The vault alone would take the newest that is whole.
				local newest = 0
				for index, snapshot in list do
					newest = if snapshot.checksumOk then index else newest
				end
				t.ok(newest ~= server.answer or not list[newest].infected, tag)
			end
			t.ok(traps >= 1, `{tag}: the scanner is enough`)
		end)
	end)

	t.test("ransomware: it takes both signatures on the same one, and time to take it back", function()
		local game = Backup.new(77, 3, 0)
		Backup.step(game, 0.1, true, true)
		local answer = game.servers[1].answer
		Backup.act(game, 1, "Sign", answer, 1)
		Backup.step(game, 5, true, true)
		t.eq(game.round, 1, "one signature was enough")
		Backup.act(game, 2, "Sign", answer, 5)
		Backup.act(game, 2, "Sign", answer, 5.5)
		Backup.step(game, 9, true, true)
		t.eq(game.round, 1, "it was taken back")
		Backup.act(game, 2, "Sign", answer, 9)
		Backup.step(game, 9.5, true, true)
		t.eq(game.round, 1)
		Backup.step(game, 10.1, true, true)
		t.eq(game.round, 2)
		t.eq(game.cost, 0)
	end)

	t.test("ransomware: a wrong one costs time, says why, and cannot be tried again", function()
		local game = Backup.new(77, 3, 0)
		Backup.step(game, 0.1, true, true)
		local bad = game.servers[1].puzzle.infectedFrom
		for side = 1, 2 do
			Backup.act(game, side, "Sign", bad, 1)
		end
		Backup.step(game, 3, true, true)
		t.eq(game.cost, Backup.WRONG_COST)
		t.eq(game.news.verdict, "Infected")
		t.eq(Backup.share(game).tried[bad], "Infected")
		t.ok(not Backup.act(game, 1, "Sign", bad, 4))
		t.ok(not Backup.act(game, 1, "Sign", 99, 4))
	end)

	t.test("ransomware: one player signs for both", function()
		local game = Backup.new(77, 5, 0)
		for round = 1, 2 do
			Backup.step(game, round * 10, true, false)
			Backup.act(game, 1, "Sign", game.servers[round].answer, round * 10)
			Backup.step(game, round * 10 + 2, true, false)
		end
		t.ok(game.isWon)
	end)

	t.test("ransomware: a signature goes when its player does", function()
		for leaver = 1, 2 do
			local game = Backup.new(77, 3, 0)
			Backup.step(game, 0.1, true, true)
			local answer = game.servers[1].answer
			Backup.act(game, leaver, "Sign", answer, 1)
			Backup.step(game, 1.1, leaver ~= 1, leaver ~= 2)
			t.eq(game.picks[leaver], 0, "it stayed")
			-- They come back, and the other has signed for both in between.
			Backup.act(game, 3 - leaver, "Sign", answer, 2)
			Backup.step(game, 3.1, leaver ~= 1, leaver ~= 2)
			t.eq(game.round, 2, "one player can still finish")
			-- Gone in the second when both have signed: nothing is restored.
			game = Backup.new(77, 3, 0)
			Backup.step(game, 0.1, true, true)
			Backup.act(game, 1, "Sign", answer, 1)
			Backup.act(game, 2, "Sign", answer, 1)
			t.ok(game.agreedAt > 0)
			Backup.step(game, 2.5, leaver ~= 1, leaver ~= 2)
			t.eq(game.round, 1)
			t.eq(game.agreedAt, 0)
			t.eq(game.cost, 0)
		end
	end)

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
			OverrideTwo = Override,
			DecryptTwo = Decrypt,
			BackupTwo = Backup,
			ValvesTwo = Valves,
			Keys = false,
			Disarm = false,
			Faces = false,
			Pump = false,
			Shaft = false,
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
		t.eq(#Callouts.words("Splice", 1, nil), 0)
		t.eq(#Callouts.words("DecryptTwo", 1, nil), 0, "no picture yet")
	end)

	t.test("callouts: the code lock offers the letters the partner needs, not your own", function()
		local game = Decrypt.new(12, 3, 0)
		local words = Callouts.words("DecryptTwo", 1, Decrypt.share(game))
		t.eq(words[1], `LEFT: {game.wheels[3].letters[game.wheels[3].target]}`)
		t.eq(words[2], `RIGHT: {game.wheels[4].letters[game.wheels[4].target]}`)
		game.wheels[3].stopped = game.wheels[3].target
		t.eq(Callouts.words("DecryptTwo", 1, Decrypt.share(game))[1], words[2], "one that is done is gone")
	end)
end
