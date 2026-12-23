--!strict
-- TAMPERED FOOD: the puzzle maker and the checks the screen uses.

local Manifest = require("../src/shared/Cyber/ManifestPuzzle")

local SEEDS = 300

local function same(a: any, b: any): boolean
	if #a.rows ~= #b.rows or #a.ledger ~= #b.ledger then
		return false
	end
	for index, row in a.rows do
		local other = b.rows[index]
		if row.batch ~= other.batch or row.cargo ~= other.cargo or row.route ~= other.route or row.temp ~= other.temp or row.print ~= other.print then
			return false
		end
	end
	for index, line in a.ledger do
		if line.print ~= b.ledger[index].print or line.sealed ~= b.ledger[index].sealed then
			return false
		end
	end
	return true
end

return function(t)
	t.test("same seed, same puzzle", function()
		for level = 1, 5 do
			for seed = 1, 40 do
				t.ok(same(Manifest.generate(seed * 7919, level), Manifest.generate(seed * 7919, level)), `seed {seed} level {level}`)
			end
		end
	end)

	t.test("different seeds give different puzzles", function()
		local differ = 0
		for seed = 1, 50 do
			if not same(Manifest.generate(seed, 3), Manifest.generate(seed + 1, 3)) then
				differ += 1
			end
		end
		t.ok(differ >= 45, `only {differ} of 50 differed`)
	end)

	t.test("fingerprints are six hex characters and change with any field", function()
		local base = Manifest.fingerprint("B417", "MILK", "RDU>CLT", 4)
		t.ok(string.match(base, "^%x%x%x%x%x%x$") ~= nil, base)
		t.eq(base, string.upper(base), "upper case")
		t.ok(Manifest.fingerprint("B418", "MILK", "RDU>CLT", 4) ~= base, "batch")
		t.ok(Manifest.fingerprint("B417", "EGGS", "RDU>CLT", 4) ~= base, "cargo")
		t.ok(Manifest.fingerprint("B417", "MILK", "RDU>GSO", 4) ~= base, "route")
		t.ok(Manifest.fingerprint("B417", "MILK", "RDU>CLT", 5) ~= base, "temp")
		t.eq(Manifest.fingerprint("B417", "MILK", "RDU>CLT", 4), base, "stable")
	end)

	t.test("every level and seed makes a fair puzzle", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Manifest.generate(seed * 104729 + level, level)
				local label = `level {level} seed {seed}`
				t.eq(#puzzle.rows, Manifest.ROWS[level], label .. " rows")
				local bad, good = 0, 0
				local signed: { [string]: boolean } = {}
				local unsigned = 0
				for _, line in puzzle.ledger do
					if line.sealed then
						signed[line.print] = true
					else
						unsigned += 1
					end
				end
				t.eq(unsigned, Manifest.FORGED[level], label .. " forged lines")
				local prints: { [string]: boolean } = {}
				local batches: { [string]: boolean } = {}
				for index, row in puzzle.rows do
					t.eq(row.print, Manifest.printOf(row), label .. " shown print is the real one")
					t.ok(not prints[row.print], label .. " prints differ")
					t.ok(not batches[row.batch], label .. " batches differ")
					prints[row.print] = true
					batches[row.batch] = true
					if row.tampered then
						bad += 1
						t.ok(not signed[row.print], label .. " a changed row has no signed match")
					else
						good += 1
						t.ok(signed[row.print], label .. " a good row is signed")
					end
					t.eq(Manifest.isTampered(puzzle, index), row.tampered, label .. " isTampered")
				end
				t.eq(bad, Manifest.BAD[level], label .. " changed rows")
				t.ok(good >= 1, label .. " at least one good row")
				t.eq(puzzle.tampered, bad, label .. " count")
				t.ok(#puzzle.ledger <= good + Manifest.LOOKALIKES[level] + Manifest.FORGED[level], label .. " ledger size")
				t.ok(#puzzle.ledger <= 11, label .. " ledger fits the panel")
			end
		end
	end)

	t.test("look-alike lines are one character off a changed row", function()
		local found = 0
		for seed = 1, SEEDS do
			local puzzle = Manifest.generate(seed, 5)
			for _, line in puzzle.ledger do
				if line.sealed then
					for _, row in puzzle.rows do
						if row.tampered then
							local off = 0
							for at = 1, 6 do
								if string.sub(line.print, at, at) ~= string.sub(row.print, at, at) then
									off += 1
								end
							end
							if off == 1 then
								found += 1
							end
						end
					end
				end
			end
		end
		t.ok(found >= SEEDS * 2, `only {found} look-alikes over {SEEDS} puzzles`)
	end)

	t.test("forged lines copy a changed row but carry no seal", function()
		for seed = 1, SEEDS do
			local puzzle = Manifest.generate(seed, 4)
			for _, line in puzzle.ledger do
				if not line.sealed then
					local matches = false
					for _, row in puzzle.rows do
						if row.tampered and row.print == line.print then
							matches = true
						end
					end
					t.ok(matches, `seed {seed}: forged line matches a changed row`)
				end
			end
		end
	end)

	t.test("release only once every changed row is held", function()
		local puzzle = Manifest.generate(4242, 3)
		local held: { [number]: boolean } = {}
		t.ok(not Manifest.canRelease(puzzle, held), "nothing held yet")
		t.eq(Manifest.left(puzzle, held), puzzle.tampered, "all left")
		local goodOne = 0
		for index, row in puzzle.rows do
			if row.tampered then
				held[index] = true
			elseif goodOne == 0 then
				goodOne = index
			end
		end
		t.eq(Manifest.left(puzzle, held), 0, "none left")
		t.ok(Manifest.canRelease(puzzle, held), "all held")
		held[goodOne] = true
		t.ok(not Manifest.canRelease(puzzle, held), "a good row held too")
	end)

	t.test("odd seeds and levels still work", function()
		for _, seed in { 0, -5, 1, 2 ^ 30, 2147483647, 12.7 } do
			local puzzle = Manifest.generate(seed, 3)
			t.eq(#puzzle.rows, Manifest.ROWS[3], `seed {seed}`)
		end
		t.eq(#Manifest.generate(9, 0).rows, Manifest.ROWS[1], "level 0 acts as 1")
		t.eq(#Manifest.generate(9, 9).rows, Manifest.ROWS[5], "level 9 acts as 5")
		t.ok(not Manifest.isTampered(Manifest.generate(9, 1), 99), "no such row")
	end)
end
