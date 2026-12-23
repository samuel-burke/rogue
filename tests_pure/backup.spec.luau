--!strict
-- RANSOMWARE: the answer can always be found from the screen alone, every
-- wrong pick has a reason, EON's stamp shows from level 3, and the same seed
-- always makes the same timeline.

local Backup = require("../src/shared/Cyber/BackupPuzzle")

local SEEDS = 400

local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not same(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

return function(t)
	t.test("same seed, same puzzle", function()
		for level = 1, 5 do
			for seed = 1, 50 do
				t.ok(same(Backup.generate(seed * 7919, level), Backup.generate(seed * 7919, level)), `seed {seed} level {level} changed`)
			end
		end
	end)

	t.test("different seeds give different timelines", function()
		local differ = 0
		for seed = 1, 50 do
			if not same(Backup.generate(seed, 3), Backup.generate(seed + 1, 3)) then
				differ += 1
			end
		end
		t.ok(differ >= 48, `only {differ} of 50 differed`)
	end)

	t.test("sizes follow the level", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Backup.generate(seed, level)
				t.eq(#puzzle.snapshots, Backup.SNAPSHOTS[level], `snapshots at level {level}`)
				t.ok(puzzle.infectedFrom >= 2 and puzzle.infectedFrom <= #puzzle.snapshots, "infection inside the timeline")
				t.ok(puzzle.answer >= 1 and puzzle.answer < puzzle.infectedFrom, "answer before the infection")
				if level >= 2 then
					t.ok(puzzle.answer >= 2, "a clean one older than the answer")
				end
			end
		end
	end)

	t.test("levels outside 1 to 5 are clamped", function()
		t.eq(#Backup.generate(5, 0).snapshots, Backup.SNAPSHOTS[1], "level 0")
		t.eq(#Backup.generate(5, 9).snapshots, Backup.SNAPSHOTS[5], "level 9")
	end)

	t.test("the screen alone gives the answer", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Backup.generate(seed, level)
				t.eq(Backup.solve(puzzle), puzzle.answer, `seed {seed} level {level}`)
				for index, snapshot in puzzle.snapshots do
					t.eq(Backup.looksInfected(snapshot), snapshot.infected, `seed {seed} level {level} snapshot {index}`)
					if snapshot.infected then
						t.ok(snapshot.entropy >= Backup.LINE + 3, "infected sits clearly over the line")
						t.ok(snapshot.checksumOk, "a backup of scrambled files still checks out")
					else
						t.ok(snapshot.entropy <= Backup.LINE - 9, "clean sits clearly under the line")
					end
					t.ok(snapshot.entropy >= 0 and snapshot.entropy <= 100, "entropy is a percent")
				end
				t.ok(puzzle.snapshots[puzzle.answer].checksumOk, "the answer is whole")
			end
		end
	end)

	t.test("exactly one right pick, every other has a reason", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Backup.generate(seed, level)
				local right = 0
				for index in puzzle.snapshots do
					local verdict = Backup.verdict(puzzle, index)
					if verdict == "Right" then
						right += 1
						t.eq(index, puzzle.answer, "the right one is the answer")
					end
					t.ok(#Backup.reason(puzzle, index) <= 44, `long reason {Backup.reason(puzzle, index)}`)
				end
				t.eq(right, 1, `seed {seed} level {level}`)
			end
		end
	end)

	t.test("the trick: from level 3 the first infected one is stamped clean", function()
		local cleanStamped = 0
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Backup.generate(seed, level)
				local first = puzzle.snapshots[puzzle.infectedFrom]
				t.eq(first.verified, level >= Backup.TRICK_FROM, `level {level} stamp on the first infected`)
				for index, snapshot in puzzle.snapshots do
					if index > puzzle.infectedFrom then
						t.ok(not snapshot.verified, "only the first infected one is stamped")
					end
					if snapshot.verified and not snapshot.infected then
						cleanStamped += 1
					end
					if level < Backup.TRICK_FROM then
						t.ok(not snapshot.verified, "no scanner below level 3")
					end
				end
				if level >= Backup.TRICK_FROM then
					t.ok(string.find(Backup.reason(puzzle, puzzle.infectedFrom), "LIED", 1, true) ~= nil, "the reason calls out the scan")
				end
			end
		end
		t.ok(cleanStamped > 0, "the stamp is only ever on the trick")
	end)

	t.test("files changed is not proof at high levels", function()
		local bigClean, smallFirst, damagedNewest = 0, 0, 0
		for seed = 1, SEEDS do
			local puzzle = Backup.generate(seed, 5)
			for index, snapshot in puzzle.snapshots do
				if not snapshot.infected and snapshot.changed >= 2000 then
					bigClean += 1
				end
				if index == puzzle.infectedFrom and snapshot.changed < 2000 then
					smallFirst += 1
				end
			end
			if not puzzle.snapshots[puzzle.infectedFrom - 1].checksumOk then
				damagedNewest += 1
			end
		end
		t.ok(bigClean > 0, "no big clean update")
		t.ok(smallFirst > 0, "no quiet start")
		t.ok(damagedNewest > 0, "the newest clean one is never damaged")
		-- At level 1 the jump is plain.
		for seed = 1, SEEDS do
			local puzzle = Backup.generate(seed, 1)
			t.ok(puzzle.snapshots[puzzle.infectedFrom].entropy >= 90, "level 1 jump")
			t.ok(puzzle.snapshots[puzzle.infectedFrom].changed >= 4000, "level 1 files")
			for _, snapshot in puzzle.snapshots do
				t.ok(snapshot.checksumOk, "no damaged ones at level 1")
			end
		end
	end)

	t.test("verdicts and reasons", function()
		local function snap(entropy: number, ok: boolean, hoursAgo: number, verified: boolean): any
			return {
				clock = "00:00", hoursAgo = hoursAgo, sizeGb = 400, changed = 100, checksumOk = ok,
				entropy = entropy, verified = verified, infected = entropy >= Backup.LINE,
			}
		end
		local puzzle = {
			server = "grid.ops.base",
			snapshots = { snap(40, true, 8, false), snap(42, true, 6, false), snap(44, false, 4, false), snap(81, true, 2, true), snap(95, true, 0, false) },
			infectedFrom = 4,
			answer = 2,
		}
		t.eq(Backup.solve(puzzle :: any), 2, "skips the damaged one")
		t.eq(Backup.verdict(puzzle :: any, 2), "Right", "right")
		t.eq(Backup.verdict(puzzle :: any, 1), "Older", "older")
		t.eq(Backup.verdict(puzzle :: any, 3), "Damaged", "damaged")
		t.eq(Backup.verdict(puzzle :: any, 4), "Infected", "infected")
		t.eq(Backup.reason(puzzle :: any, 1), "CLEAN, BUT LOSES 2 H OF WORK", "older reason")
		t.eq(Backup.reason(puzzle :: any, 3), "DAMAGED: ITS CHECKSUM FAILED", "damaged reason")
		t.eq(Backup.reason(puzzle :: any, 4), "INFECTED: ENTROPY 81%. THE SCAN LIED", "trick reason")
		t.eq(Backup.reason(puzzle :: any, 5), "INFECTED: ENTROPY 95% IS OVER THE LINE", "infected reason")
	end)
end
