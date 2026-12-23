--!strict
-- GHOST FLIGHTS: the puzzle maker and the checks the screen uses.

local Radar = require("../src/shared/Cyber/RadarPuzzle")

local SEEDS = 200

local function length(x: number, y: number): number
	return math.sqrt(x * x + y * y)
end

local function same(a: any, b: any): boolean
	if #a.flights ~= #b.flights then
		return false
	end
	for index, flight in a.flights do
		local other = b.flights[index]
		if flight.callsign ~= other.callsign or flight.trick ~= other.trick then
			return false
		end
		for k = 0, Radar.MAX_SWEEP do
			local ax, ay = Radar.at(flight, k)
			local bx, by = Radar.at(other, k)
			if ax ~= bx or ay ~= by then
				return false
			end
			local ex, ey = Radar.echo(flight, k)
			local fx, fy = Radar.echo(other, k)
			if ex ~= fx or ey ~= fy then
				return false
			end
		end
	end
	return true
end

-- Could a careful player tell this one is a ghost from what the scope shows?
local function looksFake(flight: any): boolean
	for k = 1, Radar.MAX_SWEEP do
		if not Radar.confirmed(flight, k) or Radar.hop(flight, k) > 0.3 then
			return true
		end
	end
	return false
end

return function(t)
	t.test("same seed, same puzzle", function()
		for level = 1, 5 do
			for seed = 1, 30 do
				t.ok(same(Radar.generate(seed * 7919, level), Radar.generate(seed * 7919, level)), `seed {seed} level {level}`)
			end
		end
	end)

	t.test("different seeds give different puzzles", function()
		local differ = 0
		for seed = 1, 50 do
			if not same(Radar.generate(seed, 3), Radar.generate(seed + 1, 3)) then
				differ += 1
			end
		end
		t.ok(differ >= 48, `only {differ} of 50 differed`)
	end)

	t.test("every level and seed makes a fair scope", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Radar.generate(seed * 104729 + level, level)
				local label = `level {level} seed {seed}`
				t.eq(#puzzle.flights, Radar.FLIGHTS[level], label .. " flights")
				local ghosts, real = 0, 0
				local names: { [string]: boolean } = {}
				for index, flight in puzzle.flights do
					t.ok(not names[flight.callsign], label .. " callsigns differ")
					names[flight.callsign] = true
					t.ok(#flight.callsign >= 5 and #flight.callsign <= 7, label .. " callsign length")
					t.eq(Radar.isGhost(puzzle, index), flight.isGhost, label .. " isGhost")
					for k = 0, Radar.MAX_SWEEP do
						local x, y = Radar.at(flight, k)
						t.ok(length(x, y) <= 0.9, label .. " stays on the scope")
						local ex, ey = Radar.echo(flight, k)
						if ex and ey then
							t.ok(length(ex, ey) <= 0.9, label .. " return on the scope")
						end
					end
					if flight.isGhost then
						ghosts += 1
						t.ok(looksFake(flight), label .. ` a {flight.trick} ghost can be told apart`)
					else
						real += 1
						for k = 0, Radar.MAX_SWEEP do
							t.ok(Radar.confirmed(flight, k), label .. " a real flight always has its return")
							t.ok(Radar.hop(flight, k) < 0.05, label .. " a real flight moves smoothly")
						end
					end
				end
				t.eq(ghosts, Radar.GHOSTS[level], label .. " ghosts")
				t.eq(puzzle.ghosts, ghosts, label .. " count")
				t.ok(real >= 1, label .. " at least one real flight")
			end
		end
	end)

	t.test("gentle levels only use the plain tricks", function()
		for seed = 1, SEEDS do
			for _, flight in Radar.generate(seed, 1).flights do
				t.ok(flight.trick == "None" or flight.trick == "Silent", `seed {seed}: {flight.trick}`)
			end
		end
	end)

	t.test("a shadow ghost sits just beside a real flight and no return is under it", function()
		local seen = 0
		for seed = 1, SEEDS do
			local puzzle = Radar.generate(seed, 5)
			for _, flight in puzzle.flights do
				if flight.trick == "Shadow" then
					seen += 1
					local mate = puzzle.flights[flight.partner]
					t.ok(mate ~= nil and not mate.isGhost, `seed {seed}: partner is real`)
					local ax, ay = Radar.at(flight, 0)
					local bx, by = Radar.at(mate, 0)
					local gap = length(ax - bx, ay - by)
					t.ok(gap >= 0.15 and gap <= 0.3, `seed {seed}: gap {gap}`)
					t.ok(not Radar.confirmed(flight, 0), `seed {seed}: no return of its own`)
				end
			end
		end
		t.eq(seen, SEEDS, "one shadow at every level 5")
	end)

	t.test("real flights stay apart so the labels can be read", function()
		for level = 1, 5 do
			for seed = 1, 60 do
				local puzzle = Radar.generate(seed, level)
				for a, one in puzzle.flights do
					for b, two in puzzle.flights do
						if a < b and one.partner ~= b and two.partner ~= a then
							local ax, ay = Radar.at(one, 0)
							local bx, by = Radar.at(two, 0)
							t.ok(length(ax - bx, ay - by) >= 0.12, `level {level} seed {seed}: {one.callsign} and {two.callsign} overlap`)
						end
					end
				end
			end
		end
	end)

	t.test("left counts the ghosts still up", function()
		local puzzle = Radar.generate(777, 4)
		local dropped: { [number]: boolean } = {}
		t.eq(Radar.left(puzzle, dropped), puzzle.ghosts, "all up")
		for index, flight in puzzle.flights do
			if flight.isGhost then
				dropped[index] = true
				break
			end
		end
		t.eq(Radar.left(puzzle, dropped), puzzle.ghosts - 1, "one down")
		for index, flight in puzzle.flights do
			if not flight.isGhost then
				dropped[index] = true
			end
		end
		t.eq(Radar.left(puzzle, dropped), puzzle.ghosts - 1, "real ones do not count")
	end)

	t.test("odd seeds and levels still work", function()
		for _, seed in { 0, -5, 1, 2 ^ 30, 2147483647, 12.7 } do
			t.eq(#Radar.generate(seed, 3).flights, Radar.FLIGHTS[3], `seed {seed}`)
		end
		t.eq(#Radar.generate(9, 0).flights, Radar.FLIGHTS[1], "level 0 acts as 1")
		t.eq(#Radar.generate(9, 9).flights, Radar.FLIGHTS[5], "level 9 acts as 5")
		t.ok(not Radar.isGhost(Radar.generate(9, 1), 99), "no such flight")
	end)
end
