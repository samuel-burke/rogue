--!strict
-- Checks the six cyber puzzle makers in src/shared/Cyber: every level, many
-- seeds, the same puzzle for the same seed, and each one fair and solvable.
-- The same ground the Lune tests in tests_pure cover, but runnable in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SEEDS = 120

return function(): string
	local cyber = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Cyber")
	local function load(name: string): any
		return (require :: any)(cyber:WaitForChild(name))
	end
	local Manifest = load("ManifestPuzzle")
	local Radar = load("RadarPuzzle")
	local Phish = load("PhishPuzzle")
	local Logs = load("LogsPuzzle")
	local Isolate = load("IsolatePuzzle")
	local Patch = load("PatchPuzzle")
	local out = {}

	-- Runs `check` for every level and seed, and notes how long it took.
	local function run(name: string, check: (level: number, seed: number, tag: string) -> ())
		local started = os.clock()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				check(level, seed * 7919 + level, `{name} level {level} seed {seed}`)
			end
		end
		table.insert(out, `{name}: {5 * SEEDS} puzzles in {math.round((os.clock() - started) * 1000)} ms`)
	end

	-- Note: Isolate and Patch take (level, seed), the other four (seed, level).
	run("Manifest", function(level, seed, tag)
		local puzzle = Manifest.generate(seed, level)
		assert(#puzzle.rows == Manifest.ROWS[level], `{tag}: rows`)
		assert(#Manifest.generate(seed, level).rows == #puzzle.rows, `{tag}: not the same twice`)
		local signed: { [string]: boolean } = {}
		for _, line in puzzle.ledger do
			if line.sealed then
				signed[line.print] = true
			end
		end
		local bad = 0
		for index, row in puzzle.rows do
			assert(row.print == Manifest.printOf(row), `{tag}: shown print is wrong`)
			assert(Manifest.isTampered(puzzle, index) == row.tampered, `{tag}: isTampered`)
			if row.tampered then
				bad += 1
				assert(not signed[row.print], `{tag}: a changed row is signed`)
			else
				assert(signed[row.print], `{tag}: a good row is not signed`)
			end
		end
		assert(bad == Manifest.BAD[level], `{tag}: {bad} changed rows`)
		assert(bad < #puzzle.rows, `{tag}: no good row`)
	end)

	run("Radar", function(level, seed, tag)
		local puzzle = Radar.generate(seed, level)
		assert(#puzzle.flights == Radar.FLIGHTS[level], `{tag}: flights`)
		assert(#Radar.generate(seed, level).flights == #puzzle.flights, `{tag}: not the same twice`)
		local ghosts = 0
		for index, flight in puzzle.flights do
			assert(Radar.isGhost(puzzle, index) == flight.isGhost, `{tag}: isGhost`)
			if flight.isGhost then
				ghosts += 1
			else
				for sweep = 0, Radar.MAX_SWEEP do
					assert(Radar.confirmed(flight, sweep), `{tag}: a real flight lost its return`)
				end
			end
		end
		assert(ghosts == Radar.GHOSTS[level], `{tag}: {ghosts} ghosts`)
		assert(ghosts < #puzzle.flights, `{tag}: no real flight`)
	end)

	run("Phish", function(level, seed, tag)
		local puzzle = Phish.generate(seed, level)
		assert(#puzzle.messages == Phish.COUNTS[level], `{tag}: messages`)
		local fakes = 0
		for _, message in puzzle.messages do
			local tells = Phish.tellsOf(puzzle, message)
			if message.fake then
				fakes += 1
				assert(#tells >= 1, `{tag}: a fake with no tell`)
			else
				assert(#tells == 0, `{tag}: a real message with a tell`)
			end
		end
		assert(fakes >= 1 and fakes < #puzzle.messages, `{tag}: {fakes} fakes`)
	end)

	run("Logs", function(level, seed, tag)
		local puzzle = Logs.generate(seed, level)
		assert(#puzzle.accounts == Logs.ACCOUNTS[level], `{tag}: accounts`)
		local suspects = Logs.suspects(puzzle)
		assert(#suspects == 1 and suspects[1] == puzzle.stolen, `{tag}: suspects {table.concat(suspects, ", ")}`)
		assert(Logs.generate(seed, level).stolen == puzzle.stolen, `{tag}: not the same twice`)
	end)

	run("Isolate", function(level, seed, tag)
		local puzzle = Isolate.generate(level, seed)
		assert(#puzzle.nodes == Isolate.NODES[level], `{tag}: nodes`)
		assert(puzzle.start ~= puzzle.target, `{tag}: worm on the target`)
		assert(Isolate.connected(puzzle), `{tag}: network in pieces`)
		assert(Isolate.hasPath(puzzle, {}), `{tag}: no path to start with`)
		assert(puzzle.minCut >= 1 and puzzle.minCut <= puzzle.budget, `{tag}: cut {puzzle.minCut}, budget {puzzle.budget}`)
		assert(Isolate.minCut(puzzle) == puzzle.minCut, `{tag}: min cut changed`)
		assert(Isolate.generate(level, seed).minCut == puzzle.minCut, `{tag}: not the same twice`)
	end)

	run("Patch", function(level, seed, tag)
		local puzzle = Patch.generate(level, seed)
		local shape = Patch.LEVELS[level]
		assert(#puzzle.services == shape.services, `{tag}: services`)
		assert(Patch.total(puzzle) == shape.affected, `{tag}: to patch`)
		assert(Patch.urgentLeft(puzzle, {}) == shape.urgent, `{tag}: urgent`)
		assert(not Patch.done(puzzle, {}), `{tag}: done before starting`)
		assert(Patch.total(Patch.generate(level, seed)) == shape.affected, `{tag}: not the same twice`)
	end)

	return table.concat(out, "\n")
end
