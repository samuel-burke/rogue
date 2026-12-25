--!nocheck
-- How EON fights back in three of the games: the worm that welds links (FUSES), the
-- cables whose signal jumps (SILOS) and the papers it goes on writing in (FOOD). Each
-- must stay solvable whatever it does, over many seeds, and must not be won by
-- somebody who only presses everything. Played by support/hand.luau.

local Hand = require("./support/hand")
local HuntDay = require("../src/shared/HuntDay")
local ManifestPuzzle = require("../src/shared/Cyber/ManifestPuzzle")

local setup, Players, Careless = Hand.setup, Hand.Players, Hand.Careless
local MANY = 60

local function count(set)
	local many = 0
	for _, on in set do
		many += if on then 1 else 0
	end
	return many
end

local function sheetOf(s)
	for _, button in s.all("TextButton") do
		if button.ZIndex == 10 then
			return button
		end
	end
	error("no sheet")
end

local function cutLink(s, index)
	local _, knobs = Hand.readWorm(s)
	local at = knobs[index].Position
	s.press(sheetOf(s), at.X.Offset, at.Y.Offset)
end

-- How many of `seeds` goes the best careless way wins before its clock is out.
local function mashed(name, site, level, seeds)
	local clock = 21 -- the missiles have their own (Silo.luau): the last try, once there
	for _, info in HuntDay.GAMES do
		clock = if info.site == site then HuntDay.seconds(info, level, 1) - 5.7 else clock
	end
	local best = 0
	for _, way in Careless[name] do
		local won = 0
		for seed = 1, seeds do
			local s = setup(name, level, seed * 911 + level)
			way(s, clock)
			won += if s.wins > 0 and s.wonAt + s.slips * 2 <= clock then 1 else 0
			s.stop()
		end
		best = math.max(best, won)
	end
	return best
end

return function(t)
	t.test("pressing everything does not do at the harder levels", function()
		for _, info in { { "Isolate", "FUSES" }, { "Lockout", "SILOS" }, { "Manifest", "FOOD" } } do
			-- Before EON fought back here, it won nearly every go at the fourth level.
			for _, one in { { level = 4, goes = 40, most = 28 }, { level = 5, goes = 16, most = 4 } } do
				local won = mashed(info[1], info[2], one.level, one.goes)
				t.ok(won <= one.most, `{info[1]} {one.level}: won {won} of {one.goes} without a look`)
			end
		end
	end)

	-- FUSES ----------------------------------------------------------------------------

	t.test("worm: from the second level on, the links at the amber box do not do", function()
		for level = 2, 5 do
			for seed = 1, MANY do
				local s = setup("Isolate", level, seed * 7717)
				local puzzle, _, steel = Hand.readWorm(s)
				local beside = 0
				for index, edge in puzzle.edges do
					if edge.a == puzzle.target or edge.b == puzzle.target then
						beside += if steel[index] then 1 else 0
					end
				end
				t.ok(beside >= 1, `level {level}, seed {seed}: no steel at the box`)
				local plan = Hand.wormAnswer(s, puzzle, steel)
				t.ok(plan and #plan <= puzzle.minCut, `level {level}, seed {seed}: no way`)
				s.stop()
			end
		end
	end)

	t.test("worm: it welds the link that would do, and there is always another way", function()
		local welds = 0
		for level = 2, 5 do
			for seed = 1, MANY do
				local s = setup("Isolate", level, seed * 7717)
				-- To the last worm, where it welds.
				local plan
				for _ = 1, 3 do
					local puzzle, _, steel = Hand.readWorm(s)
					plan = Hand.wormAnswer(s, puzzle, steel)
					if #s.puzzles == (if level == 5 then 3 else 2) then
						break
					end
					for _, index in plan do
						cutLink(s, index)
					end
					s.wait(0.4)
				end
				cutLink(s, plan[1])
				s.wait(1.5)
				local puzzle, _, steel = Hand.readWorm(s)
				if s.heard.Bolt then
					welds += 1
					t.ok(not steel[plan[1]], "it welds what is cut")
				end
				local other = Hand.wormAnswer(s, puzzle, steel, s.infected, s.cut)
				t.ok(other and #other <= puzzle.minCut + (if level == 2 then 1 else 0), `level {level}, seed {seed}: no way left`)
				-- And it can be done with the cuts there are.
				for index in table.clone(s.cut) do
					if not table.find(other, index) then
						cutLink(s, index)
					end
				end
				for _, index in other do
					if not s.cut[index] then
						cutLink(s, index)
					end
				end
				s.wait(0.1)
				t.eq(s.wins, 1, `level {level}, seed {seed}: not stopped`)
				t.eq(s.slips, 0, `level {level}, seed {seed}: slips`)
				s.stop()
			end
		end
		t.ok(welds >= MANY * 4 * 0.6, `only {welds} welds`)
	end)

	t.test("worm: hitting steel brings it on, and it can be stopped after it starts over", function()
		for level = 3, 5 do
			for seed = 1, 20 do
				local s = setup("Isolate", level, seed * 7717)
				local _, _, steel = Hand.readWorm(s)
				local hard = next(steel)
				cutLink(s, hard)
				s.wait(0.1)
				t.eq(count(s.infected), 2, `level {level}: it does not hop`)
				-- A second press at once is the same mistake.
				cutLink(s, hard)
				s.wait(0.1)
				t.eq(count(s.infected), 2, `level {level}: hops twice`)
				for _ = 1, 4 do
					s.wait(0.9)
					cutLink(s, hard)
				end
				t.ok(s.slips >= 1, `level {level}, seed {seed}: it never broke in`)
				Players.Isolate(s)
				t.eq(s.wins, 1, `level {level}, seed {seed}: not stopped after`)
				s.stop()
			end
		end
	end)

	-- SILOS ----------------------------------------------------------------------------

	t.test("cables: the signal jumps, and there are never more of them to pull", function()
		for level = 1, 5 do
			local jumps = 0
			for seed = 1, MANY do
				local s = setup("Lockout", level, seed * 7717)
				local buttons, slam, ropes, before = Hand.readCables(s)
				local much = count(before)
				for _ = 1, 60 do
					local _, _, _, hot = Hand.readCables(s)
					t.eq(count(hot), much, `level {level}, seed {seed}`)
					for index in hot do
						if hot[index] ~= before[index] then
							jumps += 0.5
						end
					end
					before = hot
					if slam.TextSize == 38 then
						break
					end
					for index, button in buttons do
						if hot[index] and ropes[index].Size.Y.Offset > 105 then
							s.press(button)
							break
						end
					end
					s.wait(0.2)
				end
				t.eq(slam.TextSize, 38, `level {level}, seed {seed}: never all out`)
				t.eq(s.slips, 0)
				s.stop()
			end
			if level == 1 then
				t.eq(jumps, 0, "none on the first level")
			else
				t.ok(jumps >= MANY * 0.9, `level {level}: {jumps} jumps`)
			end
		end
	end)

	t.test("cables: a hand already on its way costs nothing, a safety line lets one back in", function()
		local forgiven = 0
		for seed = 1, 20 do
			local s = setup("Lockout", 3, seed * 7717)
			local buttons, _, ropes, before = Hand.readCables(s)
			local first = table.find(before, true)
			s.press(buttons[first])
			s.press(buttons[first])
			local _, _, _, now = Hand.readCables(s)
			for index in now do
				if before[index] and not now[index] then
					forgiven += 1
					s.press(buttons[index])
					t.eq(s.slips, 0, "the one it has just left")
					s.wait(1)
					s.press(buttons[index])
					t.eq(s.slips, 1, "a safety line by now")
					s.wait(0.6)
					t.ok(ropes[first].Size.Y.Offset > 105, "nothing goes back in")
				end
			end
			s.stop()
		end
		t.eq(forgiven, 20)
	end)

	-- FOOD -----------------------------------------------------------------------------

	t.test("papers: whatever EON writes, the ledger says what to hold back", function()
		for level = 1, 5 do
			for seed = 1, 300 do
				local puzzle = ManifestPuzzle.generate(seed * 7919, level)
				local ledger = #puzzle.ledger
				for turn = 1, 12 do
					local index = (seed + turn * 3) % #puzzle.rows + 1
					local wasBad = ManifestPuzzle.isTampered(puzzle, index)
					local isDone = ManifestPuzzle.rewrite(puzzle, index, seed * 31 + turn)
					t.ok(not (wasBad and isDone), "a bad one again")
					t.eq(ManifestPuzzle.isTampered(puzzle, index), wasBad or isDone, `level {level}, seed {seed}`)
				end
				local good, held, prints = 0, {}, {}
				for index, row in puzzle.rows do
					t.eq(row.print, ManifestPuzzle.printOf(row), "the print shown")
					t.eq(row.tampered, ManifestPuzzle.isTampered(puzzle, index))
					t.ok(not prints[row.print], "two the same")
					prints[row.print] = true
					if row.tampered then
						held[index] = true
					else
						good += 1
					end
				end
				t.eq(#puzzle.ledger, ledger)
				t.ok(good >= ManifestPuzzle.FEWEST_GOOD, `level {level}, seed {seed}: {good} good left`)
				t.ok(ManifestPuzzle.canRelease(puzzle, held))
			end
		end
	end)

	t.test("papers: can always be done, no slip for one who reads them, and longer each level", function()
		local last = 0
		for level = 1, 5 do
			local sum = 0
			for seed = 1, Hand.SEEDS do
				local s = setup("Manifest", level, seed * 7717)
				Players.Manifest(s)
				t.eq(s.wins, 1, `level {level}, seed {seed}: not done after {s.at} s`)
				t.eq(s.slips, 0, `level {level}, seed {seed}`)
				sum += s.wonAt
				s.stop()
			end
			t.ok(sum / Hand.SEEDS > last, `level {level} takes {sum / Hand.SEEDS}, the one before {last}`)
			last = sum / Hand.SEEDS
		end
		t.ok(last >= 9 and last <= 14.5, `level 5 takes {last}`)
	end)

	t.test("papers: a second press lets a row go, all of them held is not it, and EON writes", function()
		for level = 1, 5 do
			local s = setup("Manifest", level, 77 + level)
			local puzzle, rows, release = Hand.readPapers(s)
			local before = puzzle.tampered
			s.press(rows[1])
			s.wait(0.6)
			t.ok(Hand.isHeldRow(rows[1]), "held")
			s.press(rows[1])
			s.wait(0.6)
			t.ok(not Hand.isHeldRow(rows[1]), "let go")
			t.eq(s.slips, 0)
			for _, row in rows do
				s.press(row)
			end
			s.press(release)
			t.eq(s.wins, 0)
			t.eq(s.slips, 1)
			for _, row in rows do
				s.press(row)
			end
			s.wait(30)
			t.eq(puzzle.tampered - before, if level == 1 then 0 else math.min(ManifestPuzzle.REWRITES[level], #rows - before - 2), `level {level}`)
			for index, row in puzzle.rows do
				local labels = {}
				for _, label in rows[index]:GetChildren() do
					if label:IsA("TextLabel") then
						labels[label.Text] = true
					end
				end
				t.ok(labels[row.print] and labels[row.route], `level {level}, row {index}: the screen says something else`)
			end
			Players.Manifest(s)
			t.eq(s.wins, 1, `level {level}: not done`)
			s.stop()
		end
	end)
end
