--!strict
-- The zero day puzzle: real version order, the right tiles hit, the decoy never
-- hit, and the outside-and-under-attack-first rule.

local Patch = require("../src/shared/Cyber/PatchPuzzle")

type Puzzle = Patch.Puzzle

local SEEDS = 300

local function card(product: string, fixed: string, attack: boolean): Patch.Card
	return { product = product, fixed = fixed, attack = attack }
end

local function service(name: string, version: string, outside: boolean): Patch.Service
	return { name = name, version = version, outside = outside }
end

return function(t)
	t.test("version compare", function()
		t.eq(Patch.compare("3.10", "3.9"), 1, "3.10 is newer than 3.9")
		t.eq(Patch.compare("3.9", "3.10"), -1, "3.9 is older than 3.10")
		t.eq(Patch.compare("3.1", "3.1.0"), 0, "a missing part is 0")
		t.eq(Patch.compare("3.1.1", "3.1"), 1, "a third part counts")
		t.eq(Patch.compare("2.10", "10.2"), -1, "major first")
		t.eq(Patch.compare("1.02", "1.2"), 0, "leading zero is the same number")
		t.eq(Patch.compare("4.0", "4.0"), 0, "equal")
		t.eq(Patch.compare("0.9", "1"), -1, "single part")
		local parts = Patch.parse("6.12.3")
		t.eq(#parts, 3, "three parts")
		t.eq(parts[2], 12, "second part")
	end)

	t.test("a card hits older versions of its own name only", function()
		local webmail = card("WEBMAIL", "4.2", true)
		t.ok(Patch.hits(webmail, service("WEBMAIL", "4.1", true)), "4.1 is older than 4.2")
		t.ok(Patch.hits(webmail, service("WEBMAIL", "3.9", true)), "3.9 is older than 4.2")
		t.ok(not Patch.hits(webmail, service("WEBMAIL", "4.2", true)), "4.2 is the fix")
		t.ok(not Patch.hits(webmail, service("WEBMAIL", "4.5", true)), "4.5 is newer")
		t.ok(not Patch.hits(webmail, service("WEBCHAT", "4.1", true)), "a close name is another product")
		t.eq(Patch.describe(webmail), "WEBMAIL older than 4.2", "card text")
	end)

	t.test("tap rules on a board made by hand", function()
		local puzzle: Puzzle = {
			level = 3,
			ordered = true,
			cards = { card("WEBMAIL", "4.2", true), card("DOORLOCK", "2.5", false) },
			services = {
				service("WEBMAIL", "4.1", true), -- 1: outside, under attack: first
				service("WEBMAIL", "3.7", false), -- 2: inside, under attack: later
				service("DOORLOCK", "2.3", true), -- 3: outside, no attack yet: later
				service("WEBMAIL", "4.2", true), -- 4: already fixed
				service("WEBCHAT", "4.0", true), -- 5: a close name
				service("CAMVIEW", "1.0", true), -- 6: on no card
			},
		}
		t.eq(Patch.total(puzzle), 3, "three to patch")
		t.eq(Patch.urgentLeft(puzzle, {}), 1, "one goes first")
		t.ok(Patch.urgent(puzzle, 1), "outside and under attack is urgent")
		t.ok(not Patch.urgent(puzzle, 2), "inside is never urgent")
		t.ok(not Patch.urgent(puzzle, 3), "no attack is not urgent")

		local patched = {}
		t.eq(Patch.press(puzzle, patched, 2), "OutsideFirst", "inside before the exposed one")
		t.eq(Patch.press(puzzle, patched, 3), "OutsideFirst", "no attack before the exposed one")
		t.ok(not patched[2] and not patched[3], "a refused tap changes nothing")
		t.eq(Patch.press(puzzle, patched, 4), "NotAffected", "the fixed version")
		t.eq(Patch.press(puzzle, patched, 5), "NotAffected", "the close name")
		t.eq(Patch.press(puzzle, patched, 6), "NotAffected", "not on a card")
		t.eq(Patch.why(puzzle, patched, 4), "4.2 IS NOT OLDER THAN 4.2: SAFE", "why the fixed version")
		t.eq(Patch.why(puzzle, patched, 5), "NO CARD NAMES WEBCHAT", "why the close name")
		t.eq(Patch.why(puzzle, patched, 2), "OUTSIDE AND UNDER ATTACK GOES FIRST", "why later")

		t.eq(Patch.press(puzzle, patched, 1), "Patched", "the exposed one")
		t.eq(Patch.press(puzzle, patched, 1), "Already", "twice")
		t.ok(not Patch.done(puzzle, patched), "two left")
		t.eq(Patch.press(puzzle, patched, 3), "Patched", "then any order")
		t.eq(Patch.press(puzzle, patched, 2), "Patched", "the inside one")
		t.ok(Patch.done(puzzle, patched), "all done")
		t.eq((Patch.cardFor(puzzle, 3) :: Patch.Card).fixed, "2.5", "the fix for DOORLOCK")
	end)

	t.test("same seed, same board", function()
		for level = 1, 5 do
			for _, seed in { 1, 77, 31337, 987654321 } do
				local a = Patch.generate(level, seed)
				local b = Patch.generate(level, seed)
				t.eq(#a.services, #b.services, "service count")
				for index, item in a.services do
					local other = b.services[index]
					t.eq(item.name, other.name, "name")
					t.eq(item.version, other.version, "version")
					t.eq(item.outside, other.outside, "outside")
					t.eq(item.lookalike, other.lookalike, "look-alike")
				end
				t.eq(#a.cards, #b.cards, "card count")
				for index, item in a.cards do
					t.eq(Patch.describe(item), Patch.describe(b.cards[index]), "card")
					t.eq(item.attack, b.cards[index].attack, "attack")
				end
			end
		end
		local differ = false
		for seed = 2, 20 do
			if Patch.describe(Patch.generate(3, seed).cards[1]) ~= Patch.describe(Patch.generate(3, 1).cards[1]) then
				differ = true
			end
		end
		t.ok(differ, "seeds all made the same board")
	end)

	t.test("every level makes the board it promises", function()
		for level = 1, 5 do
			local shape = Patch.LEVELS[level]
			local kinds: { [string]: number } = {}
			for seed = 1, SEEDS do
				local puzzle = Patch.generate(level, seed * 104729 + 3)
				local tag = `level {level} seed {seed}`
				t.ok(#puzzle.services >= 3 and #puzzle.services <= 6, `{tag}: {#puzzle.services} tiles`)
				t.eq(#puzzle.services, shape.services, `{tag}: tiles`)
				t.eq(#puzzle.cards, shape.cards, `{tag}: cards`)
				t.eq(puzzle.ordered, shape.ordered, `{tag}: ordered`)
				t.eq(Patch.total(puzzle), shape.affected, `{tag}: to patch`)
				t.eq(Patch.urgentLeft(puzzle, {}), shape.urgent, `{tag}: urgent`)

				-- Every card hits a tile, and card names differ.
				for index, item in puzzle.cards do
					local hit = false
					for at in puzzle.services do
						if Patch.hits(item, puzzle.services[at]) then
							hit = true
						end
					end
					t.ok(hit, `{tag}: card {index} hits nothing`)
					t.ok(#Patch.describe(item) <= 24, `{tag}: card text too long`)
					if index > 1 then
						t.ok(item.product ~= puzzle.cards[1].product, `{tag}: two cards for one name`)
					end
				end

				local names: { [string]: boolean } = {}
				local lookalikes = 0
				for index, item in puzzle.services do
					local key = `{item.name} {item.version}`
					t.ok(not names[key], `{tag}: two tiles the same: {key}`)
					names[key] = true
					t.ok(#item.name <= 9, `{tag}: name too long for a tile`)
					if not shape.ordered then
						t.ok(not item.outside, `{tag}: outside shown before order counts`)
					end
					if item.lookalike then
						lookalikes += 1
						kinds[item.lookalike] = (kinds[item.lookalike] or 0) + 1
						-- The decoy is never the answer.
						t.ok(not Patch.affected(puzzle, index), `{tag}: the look-alike is hit`)
						t.eq(Patch.check(puzzle, {}, index), "NotAffected", `{tag}: the look-alike patches`)
						-- But it really looks like a hit: a card's name, or a twin of one.
						local close = false
						for _, notice in puzzle.cards do
							if item.lookalike == "Fixed" and notice.product == item.name then
								close = Patch.compare(item.version, notice.fixed) >= 0
							elseif item.lookalike == "Name" then
								for _, pair in Patch.PAIRS do
									if table.find(pair, item.name) and table.find(pair, notice.product) then
										close = item.name ~= notice.product
									end
								end
							end
						end
						t.ok(close, `{tag}: the look-alike does not look like anything`)
					end
				end
				t.eq(lookalikes, shape.lookalikes, `{tag}: look-alikes`)
			end
			if shape.lookalikes > 0 then
				t.ok((kinds.Name or 0) > SEEDS // 5, `level {level}: few close names`)
				t.ok((kinds.Fixed or 0) > SEEDS // 5, `level {level}: few fixed versions`)
			end
		end
	end)

	t.test("every board can be won by the rules, and order matters when it should", function()
		for level = 1, 5 do
			local shape = Patch.LEVELS[level]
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
						t.ok(result == "Patched" or result == "Already", `{tag}: hit tile refused`)
					else
						t.eq(result, "NotAffected", `{tag}: safe tile patched`)
						t.ok(Patch.why(puzzle, {}, index) ~= "", `{tag}: no reason for a safe tile`)
					end
				end
				t.ok(Patch.done(puzzle, patched), `{tag}: not done`)

				-- From a fresh start, some hit tile is held back.
				for index in puzzle.services do
					if Patch.check(puzzle, {}, index) == "OutsideFirst" then
						orderMatters += 1
						break
					end
				end
			end
			t.eq(orderMatters, if shape.ordered then SEEDS else 0, `level {level}: boards where order counts`)
		end
	end)

	t.test("odd seeds still work", function()
		for _, seed in { 0, -12, 2147483647, 1e13, 0.25 } do
			local puzzle = Patch.generate(4, seed)
			t.eq(Patch.total(puzzle), Patch.LEVELS[4].affected, `seed {seed}`)
		end
	end)
end
