--!strict
-- GHOST FLIGHTS for two: only a locked ghost goes down, both panels agree where
-- everything is, and nobody gets stuck alone.

local Radar = require("../src/shared/Cyber/RadarPuzzle")
local Duo = require("../src/shared/Cyber/RadarDuo")

local function pick(game: Duo.Game, isGhost: boolean): number
	for index in game.puzzle.flights do
		if Radar.isGhost(game.puzzle, index) == isGhost and not game.down[index] then
			return index
		end
	end
	return 0
end

-- Runs the server's steps up to a moment.
local function run(game: Duo.Game, from: number, to: number, isSpotter: boolean, isGunner: boolean)
	local clock = from
	while clock < to do
		clock += 0.1
		Duo.step(game, clock, isSpotter, isGunner)
	end
end

return function(t)
	t.test("a tag moves once a turn, never twice, and stops at the end", function()
		for level = 1, 5 do
			for seed = 1, 60 do
				for _, flight in Radar.generate(seed * 31, level).flights do
					local last = 0
					for step = 0, 160 do
						local turns = step / 4
						local sweep = Radar.sweepAt(flight, turns)
						t.ok(sweep == last or sweep == last + 1, `jumped from {last} to {sweep}`)
						-- Hopping about, or right by the middle, one can be passed
						-- again after half a turn. Never sooner.
						t.ok(sweep <= turns * 2 + 1.01, "too early")
						last = sweep
					end
					t.ok(last >= 25 and last <= Radar.MAX_SWEEP, `ended at {last}`)
				end
			end
		end
	end)

	t.test("a tag moves as the sweep goes over it", function()
		for _, flight in Radar.generate(12, 3).flights do
			local at = Radar.turnAt(Radar.at(flight, 0))
			t.eq(Radar.sweepAt(flight, at - 0.001), 0, "before")
			t.eq(Radar.sweepAt(flight, at + 0.001), 1, "after")
		end
		t.eq(Radar.turnAt(0, -1), 0, "straight up")
		t.eq(Radar.turnAt(1, 0), 0.25, "right")
	end)

	t.test("lock, fire, splash, and all of them wins", function()
		for level = 1, 5 do
			for seed = 1, 60 do
				local game = Duo.new(seed, level, 0)
				Duo.step(game, 0, true, true)
				local clock = 0
				for left = game.puzzle.ghosts, 1, -1 do
					local ghost = pick(game, true)
					t.ok(not game.isWon, "won early")
					t.ok(Duo.act(game, 1, "Lock", ghost, clock), "lock")
					t.ok(Duo.act(game, 2, "Fire", ghost, clock), "fire")
					run(game, clock, clock + 4, true, true)
					clock += 4
					t.ok(game.down[ghost], "still up")
					t.eq(Radar.left(game.puzzle, game.down), left - 1)
				end
				t.ok(game.isWon, "not won")
				t.eq(game.cost, 0)
			end
		end
	end)

	t.test("no lock, or a lock let go, is a miss and costs only the missile", function()
		local game = Duo.new(3, 3, 0)
		Duo.step(game, 0, true, true)
		local ghost = pick(game, true)
		t.ok(Duo.act(game, 2, "Fire", ghost, 0))
		run(game, 0, 2, true, true)
		t.eq(game.news.kind, "Lost")
		t.ok(not game.down[ghost])
		Duo.act(game, 1, "Lock", ghost, 4)
		Duo.act(game, 2, "Fire", ghost, 4)
		run(game, 4, 4.5, true, true)
		Duo.act(game, 1, "Lock", ghost, 4.5) -- again lets it go
		t.eq(game.lock, 0)
		run(game, 4.5, 7, true, true)
		t.eq(game.news.kind, "Lost")
		t.eq(game.news.n, 2)
		t.eq(game.cost, 0)
	end)

	t.test("a locked real plane is called off, and costs time", function()
		local game = Duo.new(3, 3, 0)
		Duo.step(game, 0, true, true)
		local real = pick(game, false)
		Duo.act(game, 1, "Lock", real, 0)
		Duo.act(game, 2, "Fire", real, 0)
		run(game, 0, 3, true, true)
		t.eq(game.news.kind, "Abort")
		t.eq(game.cost, Duo.ABORT_COST)
		t.eq(game.lock, 0)
		t.ok(not game.down[real])
	end)

	t.test("two tubes, then a wait", function()
		local game = Duo.new(9, 5, 0)
		Duo.step(game, 0, true, true)
		t.ok(Duo.act(game, 2, "Fire", 1, 0))
		t.ok(not Duo.act(game, 2, "Fire", 1, 0), "two at one flight")
		t.ok(Duo.act(game, 2, "Fire", 2, 0))
		t.ok(not Duo.act(game, 2, "Fire", 3, 1), "empty")
		t.ok(Duo.act(game, 2, "Fire", 3, Duo.RELOAD_SECONDS + 0.1), "loaded again")
	end)

	t.test("each end only does its own job", function()
		local game = Duo.new(9, 3, 0)
		Duo.step(game, 0, true, true)
		t.ok(not Duo.act(game, 2, "Lock", 1, 0), "the gunner locked")
		t.ok(not Duo.act(game, 1, "Fire", 1, 0), "the spotter fired")
		for _, extra in { "1", {}, true, 0, -1, 99, 1.5, 0 / 0 } :: { any } do
			t.ok(not Duo.act(game, 1, "Lock", extra, 0), `took {extra}`)
		end
	end)

	t.test("alone at either end, it can still be won", function()
		for level = 1, 5 do
			local spotter = Duo.new(level * 17, level, 0)
			local clock = 0
			Duo.step(spotter, 0, true, false)
			while not spotter.isWon and clock < 60 do
				if spotter.lock == 0 then
					Duo.act(spotter, 1, "Lock", pick(spotter, true), clock)
				end
				run(spotter, clock, clock + 0.5, true, false)
				clock += 0.5
			end
			t.ok(spotter.isWon, `spotter alone, level {level}`)
			local gunner = Duo.new(level * 17, level, 0)
			clock = 0
			Duo.step(gunner, 0, false, true)
			while not gunner.isWon and clock < 60 do
				if #gunner.shots == 0 then
					Duo.act(gunner, 2, "Fire", pick(gunner, true), clock)
				end
				run(gunner, clock, clock + 0.5, false, true)
				clock += 0.5
			end
			t.ok(gunner.isWon, `gunner alone, level {level}`)
		end
	end)
end
