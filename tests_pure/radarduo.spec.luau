--!strict
-- HIDDEN DRONES for two: only a locked drone goes down, EON fights back, both panels agree where
-- everything is, and nobody gets stuck alone.

local Radar = require("../src/shared/Cyber/RadarPuzzle")
local Duo = require("../src/shared/Cyber/RadarDuo")
local Tags = require("../src/shared/Cyber/RadarTags")

local function pick(game: Duo.Game, isGhost: boolean): number
	-- The one that is coming for the base first.
	if isGhost and game.dive then
		return game.dive.target
	end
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
				local clock, jams = 0, 0
				while not game.isWon and clock < 40 do
					local ghost, left = pick(game, true), Radar.left(game.puzzle, game.down)
					t.ok(Duo.act(game, 1, "Lock", ghost, clock), "lock")
					t.ok(Duo.act(game, 2, "Fire", ghost, clock), "fire")
					local before = game.news.n
					run(game, clock, clock + 2, true, true)
					clock += 4
					run(game, clock - 2, clock, true, true)
					t.ok(game.news.n > before, "nothing came of it")
					local now = Radar.left(game.puzzle, game.down)
					if now == left then
						jams += 1
						t.ok(not game.down[ghost])
					else
						t.eq(now, left - 1)
						t.ok(game.down[ghost], "still up")
					end
				end
				t.eq(jams, #game.trades)
				t.ok(jams <= 1, "it hides once")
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

	t.test("from the first level on one hides again, in a real plane's place, and nothing jumps", function()
		local hidden = { 0, 0, 0, 0, 0 }
		for level = 1, 5 do
			for seed = 1, 60 do
				local game = Duo.new(seed, level, 0)
				Duo.step(game, 0, true, true)
				local ghost = pick(game, true)
				local trick = game.puzzle.flights[ghost].trick
				local was = {}
				for index, flight in game.puzzle.flights do
					was[index] = { Radar.at(flight, 3) }
				end
				Duo.act(game, 1, "Lock", ghost, 0)
				Duo.act(game, 2, "Fire", ghost, 0)
				run(game, 0, 1.2, true, true)
				if trick == "Jump" then
					t.eq(#game.trades, 0, "one that hops cannot")
					continue
				end
				hidden[level] += 1
				t.eq(game.news.kind, "Jam")
				t.eq(game.lock, 0)
				t.eq(#game.shots, 0)
				t.eq(game.cost, 0, "it is no mistake")
				t.ok(not Radar.isGhost(game.puzzle, ghost) and Radar.isGhost(game.puzzle, game.trades[1][2]))
				t.eq(Radar.left(game.puzzle, game.down), Radar.GHOSTS[level], "as many as before")
				for index, flight in game.puzzle.flights do
					local x, y = Radar.at(flight, 3)
					t.ok(x == was[index][1] and y == was[index][2], "a tag jumped")
					t.eq(Radar.confirmed(flight, 3), not flight.isGhost, "the echoes tell")
				end
				-- A panel that opens now, from the seed and what is shared.
				local late, picture = Radar.generate(seed, level), Duo.share(game)
				for _, trade in picture.trades do
					t.ok(Radar.trade(late, trade[1], trade[2]))
				end
				for index, flight in late.flights do
					t.eq(flight.isGhost, game.puzzle.flights[index].isGhost)
				end
			end
			t.ok(hidden[level] >= 15, `level {level}: {hidden[level]} of 60`)
		end
	end)

	t.test("left alone, one dives at the base, costs time, and is back", function()
		for level = 1, 5 do
			local game = Duo.new(level * 7, level, 0)
			run(game, 0, Duo.DIVE_AFTER[level] + 0.3, true, true)
			local dive = game.dive :: Duo.Dive
			t.ok(dive ~= nil, "it never comes")
			t.eq(game.news.kind, "Dive")
			t.ok(Radar.isGhost(game.puzzle, dive.target))
			t.ok(dive.lands - dive.at >= 6, "time to lock and to fire")
			t.eq(game.cost, 0, "not yet")
			run(game, dive.at, dive.lands + 0.2, true, true)
			t.eq(game.news.kind, "Struck")
			t.eq(game.cost, Duo.STRUCK_COST)
			t.eq(game.dive, nil)
			t.eq(Radar.left(game.puzzle, game.down), Radar.GHOSTS[level], "waiting wins nothing")
			t.ok(not Duo.act(game, 2, "Fire", pick(game, true), dive.lands + 0.3), "the tubes are out")
		end
	end)

	t.test("one that dives can be shot, and does not hide any more", function()
		local game = Duo.new(5, 1, 0)
		run(game, 0, Duo.DIVE_AFTER[1] + 0.3, true, true)
		local dive = game.dive :: Duo.Dive
		-- Late: the missile is still on its way when it would land.
		local clock = dive.lands - 0.5
		run(game, dive.at, clock, true, true)
		t.ok(Duo.act(game, 1, "Lock", dive.target, clock))
		t.ok(Duo.act(game, 2, "Fire", dive.target, clock))
		run(game, clock, clock + 2, true, true)
		t.ok(game.isWon, game.news.kind)
		t.eq(game.cost, 0)
	end)

	t.test("a real plane that is hit costs a lot of time, and both tubes", function()
		local game = Duo.new(3, 3, 0)
		Duo.step(game, 0, true, true)
		local real = pick(game, false)
		Duo.act(game, 1, "Lock", real, 0)
		Duo.act(game, 2, "Fire", real, 0)
		run(game, 0, 3, true, true)
		t.eq(game.news.kind, "Mayday")
		t.eq(game.cost, Duo.CIVILIAN_COST)
		t.eq(game.lock, 0)
		t.ok(not game.down[real], "it does not go down")
		t.eq(Duo.share(game).hurt[1], real)
		t.ok(not Duo.act(game, 1, "Lock", real, 3), "everybody knows by now what it is")
		t.ok(not Duo.act(game, 2, "Fire", pick(game, true), 3), "held")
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

	t.test("callsigns keep off the bracket, off each other and on the scope", function()
		-- The scope as the panel has it.
		local CX, CY, R = 260, 135, 128
		local edge = { x = CX - R - 6, y = 0, w = R * 2 + 12, h = 270 }
		local reach = Tags.LOCK / 2 + Tags.LOCK_LINE
		for level = 1, 5 do
			local frames, over, before = 0, 0, 0
			for seed = 1, 25 do
				local puzzle = Radar.generate(seed * 7919, level)
				local sides = {}
				for turns = 0, 12, 0.2 do
					local tags = {}
					for index, flight in puzzle.flights do
						local x, y = Radar.at(flight, Radar.sweepAt(flight, turns))
						tags[index] = { x = CX + x * R, y = CY + y * R, text = flight.callsign, side = sides[index] or 0 }
					end
					sides = Tags.layout(tags, edge)
					local most, plain = 0, 0
					for a, tag in tags do
						local box = Tags.box(tag, sides[a])
						local bracket = { x = tag.x - reach, y = tag.y - reach, w = reach * 2, h = reach * 2 }
						t.eq(Tags.shared(box, bracket), 0, "under its own bracket")
						for b = a + 1, #tags do
							most = math.max(most, Tags.shared(box, Tags.box(tags[b], sides[b])))
							plain = math.max(plain, Tags.shared(Tags.box(tag, 1), Tags.box(tags[b], 1)))
						end
					end
					frames += 1
					-- A sliver of two boxes is only the air round the letters.
					over += if most > 20 then 1 else 0
					before += if plain > 20 then 1 else 0
				end
			end
			local most = if level <= 3 then 0.005 else 0.08
			t.ok(over / frames <= most, `level {level}: {over} of {frames}, and {before} without this`)
		end
	end)

	t.test("a thin line joins each callsign to its own plane, on every side", function()
		for side = 1, #Tags.SIDES do
			local tag = { x = 200, y = 100, text = "DAL432", side = side }
			local box = Tags.box(tag, side)
			local x1, y1, x2, y2 = Tags.thread(tag, side)
			local from, to = math.sqrt((x1 - 200) ^ 2 + (y1 - 100) ^ 2), math.sqrt((x2 - 200) ^ 2 + (y2 - 100) ^ 2)
			t.ok(from >= 5 and from <= 9, `side {side}: starts {from} from the plane`)
			t.ok(to > from + 6, `side {side}: too short to see`)
			-- It ends right at the words.
			local offX = math.max(box.x - x2, 0, x2 - box.x - box.w)
			local offY = math.max(box.y - y2, 0, y2 - box.y - box.h)
			t.ok(offX <= 1 and offY <= 1, `side {side}: ends {offX}, {offY} from the words`)
			-- And does not run through them.
			local inX = math.min(x2 - box.x, box.x + box.w - x2)
			local inY = math.min(y2 - box.y, box.y + box.h - y2)
			t.ok(inX <= 0 or inY <= 5, `side {side}: into the words`)
		end
	end)

	t.test("no line runs through another plane, at any level", function()
		for level = 1, 5 do
			for seed = 1, 25 do
				local puzzle = Radar.generate(seed * 7919, level)
				local sides = {}
				for turns = 0, 12, 0.2 do
					local tags = {}
					for index, flight in puzzle.flights do
						local x, y = Radar.at(flight, Radar.sweepAt(flight, turns))
						tags[index] = { x = 260 + x * 128, y = 135 + y * 128, text = flight.callsign, side = sides[index] or 0 }
					end
					sides = Tags.layout(tags, { x = 126, y = 0, w = 268, h = 270 })
					for index, tag in tags do
						local x1, y1, x2, y2 = Tags.thread(tag, sides[index])
						for other, each in tags do
							for part = 0, 1, 0.25 do
								local x, y = x1 + (x2 - x1) * part, y1 + (y2 - y1) * part
								local isClear = other == index or math.abs(x - each.x) + math.abs(y - each.y) > 7
								t.ok(isClear, `level {level} seed {seed}: through {each.text}`)
							end
						end
					end
				end
			end
		end
	end)

	t.test("a callsign stays where it is while nothing is in its way", function()
		local edge = { x = 126, y = 0, w = 268, h = 270 }
		local one = { x = 240, y = 100, text = "DAL432", side = 2 }
		t.eq(Tags.layout({ one }, edge)[1], 2)
		local near = { { x = 200, y = 100, text = "DAL432", side = 1 }, { x = 230, y = 104, text = "UAL2210", side = 1 } }
		local sides = Tags.layout(near, edge)
		t.eq(Tags.shared(Tags.box(near[1], sides[1]), Tags.box(near[2], sides[2])), 0)
	end)
end
