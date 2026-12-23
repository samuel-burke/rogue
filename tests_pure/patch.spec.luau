--!strict
-- The zero day puzzle: real version order, the right services hit, and the
-- outside-and-exploited-first rule.

local Patch = require("../src/shared/Cyber/PatchPuzzle")

type Puzzle = Patch.Puzzle

local SEEDS = 200

local function advisory(
	product: string,
	below: boolean,
	low: string,
	high: string,
	exploited: boolean,
	withdrawn: boolean
): Patch.Advisory
	return {
		id = "EA-0417",
		product = product,
		below = below,
		low = low,
		high = high,
		exploited = exploited,
		withdrawn = withdrawn,
	}
end

local function service(product: string, version: string, outside: boolean): Patch.Service
	return { product = product, version = version, outside = outside }
end

return function(t)
	t.test("version compare", function()
		t.eq(Patch.compare("3.10", "3.9"), 1, "3.10 is newer than 3.9")
		t.eq(Patch.compare("3.9", "3.10"), -1, "3.9 is older than 3.10")
		t.eq(Patch.compare("3.1", "3.1.0"), 0, "a missing part is 0")
		t.eq(Patch.compare("3.1.0.0", "3.1"), 0, "more zeros")
		t.eq(Patch.compare("3.1.1", "3.1"), 1, "a third part counts")
		t.eq(Patch.compare("2.10", "10.2"), -1, "major first")
		t.eq(Patch.compare("1.02", "1.2"), 0, "leading zero is the same number")
		t.eq(Patch.compare("4.0", "4.0"), 0, "equal")
		t.eq(Patch.compare("12.0", "9.99"), 1, "two-digit major")
		t.eq(Patch.compare("0.9", "1"), -1, "single part")
		local parts = Patch.parse("6.12.3")
		t.eq(#parts, 3, "three parts")
		t.eq(parts[2], 12, "second part")
	end)

	t.test("below and range advisories", function()
		local below = advisory("PUMPLINK", true, "3.0", "3.1", true, false)
		t.ok(Patch.matches(below, service("PUMPLINK", "3.0", true)), "3.0 is below 3.1")
		t.ok(Patch.matches(below, service("PUMPLINK", "2.9", true)), "2.9 is below 3.1")
		t.ok(not Patch.matches(below, service("PUMPLINK", "3.1", true)), "3.1 is not below 3.1")
		t.ok(not Patch.matches(below, service("PUMPLINK", "3.10", true)), "3.10 is not below 3.1")
		t.ok(not Patch.matches(below, service("GATEKEEPER", "1.0", true)), "another product")
		local range = advisory("GATEKEEPER", false, "2.0", "2.7", false, false)
		t.ok(Patch.matches(range, service("GATEKEEPER", "2.0", false)), "low end included")
		t.ok(Patch.matches(range, service("GATEKEEPER", "2.7", false)), "high end included")
		t.ok(Patch.matches(range, service("GATEKEEPER", "2.4", false)), "middle")
		t.ok(not Patch.matches(range, service("GATEKEEPER", "2.10", false)), "2.10 is above 2.7")
		t.ok(not Patch.matches(range, service("GATEKEEPER", "1.9", false)), "1.9 is below 2.0")
		t.ok(not Patch.matches(range, service("GATEKEEPER", "2.8", false)), "2.8 is above 2.7")
		t.eq(Patch.describe(below), "PUMPLINK below 3.1", "below text")
		t.eq(Patch.describe(range), "GATEKEEPER 2.0 to 2.7", "range text")
	end)

	t.test("press rules on a board made by hand", function()
		local puzzle: Puzzle = {
			level = 3,
			advisories = {
				advisory("PUMPLINK", true, "3.0", "3.1", true, false),
				advisory("GATEKEEPER", false, "2.0", "2.7", false, false),
				advisory("SILOVIEW", true, "1.0", "1.5", true, true),
			},
			services = {
				service("PUMPLINK", "3.0", true), -- 1: outside, exploited: first
				service("PUMPLINK", "2.9", false), -- 2: inside, exploited: later
				service("GATEKEEPER", "2.4", true), -- 3: outside, not exploited: later
				service("GATEKEEPER", "2.10", true), -- 4: safe look-alike
				service("SILOVIEW", "1.2", true), -- 5: its advisory was withdrawn
				service("MAILKEEP", "1.0", true), -- 6: no advisory at all
			},
		}
		t.eq(Patch.total(puzzle), 3, "three to patch")
		t.eq(Patch.urgentLeft(puzzle, {}), 1, "one goes first")
		t.ok(Patch.urgent(puzzle, 1), "outside and exploited is urgent")
		t.ok(not Patch.urgent(puzzle, 2), "inside is never urgent")
		t.ok(not Patch.urgent(puzzle, 3), "not exploited is not urgent")
		t.ok(not Patch.urgent(puzzle, 5), "withdrawn is not urgent")

		local patched = {}
		t.eq(Patch.press(puzzle, patched, 2), "OutsideFirst", "inside before the exposed one")
		t.eq(Patch.press(puzzle, patched, 3), "OutsideFirst", "not exploited before the exposed one")
		t.ok(not patched[2] and not patched[3], "a refused press changes nothing")
		t.eq(Patch.press(puzzle, patched, 4), "NotAffected", "the look-alike")
		t.eq(Patch.press(puzzle, patched, 5), "NotAffected", "withdrawn")
		t.eq(Patch.press(puzzle, patched, 6), "NotAffected", "not on the board")
		t.eq(Patch.why(puzzle, patched, 4), "2.10 is not in 2.0 to 2.7", "why the look-alike")
		t.eq(Patch.why(puzzle, patched, 5), "EA-0417 was withdrawn", "why withdrawn")
		t.eq(Patch.why(puzzle, patched, 6), "No advisory names MAILKEEP", "why not named")
		t.eq(Patch.why(puzzle, patched, 2), "Patch outside and exploited first", "why later")

		t.eq(Patch.press(puzzle, patched, 1), "Patched", "the exposed one")
		t.eq(Patch.press(puzzle, patched, 1), "Already", "twice")
		t.ok(not Patch.done(puzzle, patched), "two left")
		t.eq(Patch.press(puzzle, patched, 3), "Patched", "then any order")
		t.eq(Patch.press(puzzle, patched, 2), "Patched", "the inside one")
		t.ok(Patch.done(puzzle, patched), "all done")
	end)

	t.test("same seed, same board", function()
		for level = 1, 5 do
			for _, seed in { 1, 77, 31337, 987654321 } do
				local a = Patch.generate(level, seed)
				local b = Patch.generate(level, seed)
				t.eq(#a.services, #b.services, "service count")
				for index, item in a.services do
					local other = b.services[index]
					t.eq(item.product, other.product, "product")
					t.eq(item.version, other.version, "version")
					t.eq(item.outside, other.outside, "outside")
				end
				t.eq(#a.advisories, #b.advisories, "advisory count")
				for index, item in a.advisories do
					local other = b.advisories[index]
					t.eq(item.id, other.id, "id")
					t.eq(Patch.describe(item), Patch.describe(other), "range")
					t.eq(item.exploited, other.exploited, "exploited")
					t.eq(item.withdrawn, other.withdrawn, "withdrawn")
				end
			end
		end
	end)

	t.test("every level makes the board it promises", function()
		for level = 1, 5 do
			local shape = Patch.LEVELS[level]
			local twoDigitTraps = 0
			for seed = 1, SEEDS do
				local puzzle = Patch.generate(level, seed * 104729 + 3)
				local tag = `level {level} seed {seed}`
				t.eq(#puzzle.services, shape.services, `{tag}: services`)
				t.eq(#puzzle.advisories, shape.live + shape.withdrawn, `{tag}: advisories`)
				t.eq(Patch.total(puzzle), shape.affected, `{tag}: to patch`)
				t.eq(Patch.urgentLeft(puzzle, {}), shape.urgent, `{tag}: urgent`)

				local ids, names = {}, {}
				local withdrawn = 0
				for _, item in puzzle.advisories do
					t.ok(not ids[item.id], `{tag}: repeated id`)
					ids[item.id] = true
					t.ok(string.match(item.id, "^EA%-%d%d%d%d$") ~= nil, `{tag}: id {item.id}`)
					if item.withdrawn then
						withdrawn += 1
					end
					if not item.below then
						t.ok(shape.ranges, `{tag}: a range too early`)
						t.ok(Patch.compare(item.low, item.high) < 0, `{tag}: empty range`)
					end
				end
				t.eq(withdrawn, shape.withdrawn, `{tag}: withdrawn`)

				local lookalikes = 0
				for index, item in puzzle.services do
					local name = `{item.product} {item.version} {item.outside}`
					t.ok(not names[name], `{tag}: two rows the same: {name}`)
					names[name] = true
					local named = false
					for _, notice in puzzle.advisories do
						if notice.product == item.product and not notice.withdrawn then
							named = true
						end
					end
					if named and not Patch.affected(puzzle, index) then
						lookalikes += 1
						if #Patch.parse(item.version) == 2 and Patch.parse(item.version)[2] >= 10 then
							twoDigitTraps += 1
						end
					end
				end
				t.eq(lookalikes, shape.lookalikes, `{tag}: look-alikes`)
			end
			if shape.lookalikes > 0 then
				t.ok(twoDigitTraps > SEEDS // 4, `level {level}: few 3.10 style traps ({twoDigitTraps})`)
			end
		end
	end)

	t.test("every board can be won by the rules, and order matters", function()
		for level = 1, 5 do
			local orderMatters = 0
			for seed = 1, SEEDS do
				local puzzle = Patch.generate(level, seed * 7 + level)
				local tag = `level {level} seed {seed}`
				local patched = {}
				-- Urgent first, then the rest.
				for index in puzzle.services do
					if Patch.urgent(puzzle, index) then
						t.eq(Patch.press(puzzle, patched, index), "Patched", `{tag}: urgent refused`)
					end
				end
				t.eq(Patch.urgentLeft(puzzle, patched), 0, `{tag}: urgent left`)
				for index in puzzle.services do
					local result = Patch.press(puzzle, patched, index)
					if Patch.affected(puzzle, index) then
						t.ok(result == "Patched" or result == "Already", `{tag}: hit service refused`)
					else
						t.eq(result, "NotAffected", `{tag}: safe service patched`)
					end
				end
				t.ok(Patch.done(puzzle, patched), `{tag}: not done`)

				-- From a fresh start, some hit service is held back.
				for index in puzzle.services do
					if Patch.check(puzzle, {}, index) == "OutsideFirst" then
						orderMatters += 1
						break
					end
				end
			end
			t.eq(orderMatters, SEEDS, `level {level}: boards where order does not matter`)
		end
	end)

	t.test("withdrawn advisories hit their own range on paper only", function()
		for seed = 1, SEEDS do
			local puzzle = Patch.generate(5, seed)
			for _, notice in puzzle.advisories do
				if notice.withdrawn then
					local onPaper = false
					for index, item in puzzle.services do
						if Patch.matches(notice, item) then
							onPaper = true
							t.ok(not Patch.affected(puzzle, index), "a withdrawn advisory still counts")
						end
					end
					t.ok(onPaper, "the withdrawn advisory has no trap")
				end
			end
		end
	end)

	t.test("odd seeds still work", function()
		for _, seed in { 0, -12, 2147483647, 1e13, 0.25 } do
			local puzzle = Patch.generate(4, seed)
			t.eq(Patch.total(puzzle), Patch.LEVELS[4].affected, `seed {seed}`)
		end
	end)
end
