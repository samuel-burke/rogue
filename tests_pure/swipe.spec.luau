--!strict
-- SPOOFED: the same seed always makes the same cards, the count follows the
-- level, there are always a few fakes but never a long run of them, and each
-- fake shows exactly one tell while each real card shows none.

local Swipe = require("../src/shared/Cyber/SwipePuzzle")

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
				t.ok(same(Swipe.generate(seed, level), Swipe.generate(seed, level)), `seed {seed} level {level} changed`)
			end
		end
	end)

	t.test("different seeds give different cards", function()
		t.ok(not same(Swipe.generate(11, 3), Swipe.generate(12, 3)), "two seeds made the same cards")
	end)

	t.test("card count follows the level", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Swipe.generate(seed, level)
				t.eq(#puzzle.cards, Swipe.COUNTS[level], `count at level {level}`)
				t.ok(#puzzle.cards >= 6 and #puzzle.cards <= 10, "6 to 10 cards")
				t.eq(#puzzle.ours, 2, "two domains of ours")
				t.eq(#puzzle.trusted, 2, "two trusted issuers")
			end
		end
	end)

	t.test("levels outside 1 to 5 are clamped", function()
		t.eq(#Swipe.generate(5, 0).cards, Swipe.COUNTS[1], "level 0")
		t.eq(#Swipe.generate(5, 9).cards, Swipe.COUNTS[5], "level 9")
	end)

	t.test("at least two fakes, some real, never four fakes in a row", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Swipe.generate(seed, level)
				local fakes, run, longest = 0, 0, 0
				for index = 1, #puzzle.cards do
					if Swipe.isFake(puzzle, index) then
						fakes += 1
						run += 1
						longest = math.max(longest, run)
					else
						run = 0
					end
				end
				t.ok(fakes >= Swipe.MIN_FAKES, `seed {seed} level {level} has {fakes} fakes`)
				t.ok(fakes <= #puzzle.cards - 2, `seed {seed} level {level} has too few real cards`)
				t.ok(longest <= 3, `seed {seed} level {level} has {longest} fakes in a row`)
			end
		end
	end)

	t.test("each fake shows exactly its one tell, each real card none", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Swipe.generate(seed, level)
				for index, card in puzzle.cards do
					local tells = Swipe.tellsOf(puzzle, card)
					if card.fake then
						t.eq(#tells, 1, `seed {seed} level {level} card {index} tells`)
						t.eq(tells[1], card.tell, `seed {seed} level {level} card {index} shows the wrong tell`)
					else
						t.eq(#tells, 0, `seed {seed} level {level} card {index} is real but shows {tells[1]}`)
						t.eq(card.tell, nil, "a real card has no tell")
					end
				end
			end
		end
	end)

	t.test("two or three short facts on every card", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Swipe.generate(seed, level)
				for _, card in puzzle.cards do
					t.ok(#card.facts >= 2 and #card.facts <= Swipe.MAX_FACTS, `{#card.facts} facts`)
					t.ok(#card.title <= 30, `title too long: {card.title}`)
					for _, fact in card.facts do
						t.ok(#fact.value <= 30, `fact too long: {fact.value}`)
						t.ok(#fact.label <= 10, `label too long: {fact.label}`)
					end
				end
			end
		end
	end)

	t.test("both kinds turn up among the fakes and the real cards", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Swipe.generate(seed, level)
				local seen: { [string]: boolean } = {}
				for _, card in puzzle.cards do
					seen[`{card.kind}{card.fake}`] = true
				end
				for _, key in { "Messagetrue", "Messagefalse", "Connectiontrue", "Connectionfalse" } do
					t.ok(seen[key], `seed {seed} level {level} has no {key}`)
				end
			end
		end
	end)

	t.test("EON's trick turns up from level 3, never before", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Swipe.generate(seed, level)
				local tricks, pinnedReal = 0, 0
				for _, card in puzzle.cards do
					local hasPin = false
					for _, fact in card.facts do
						if fact.check == "Pinned" then
							hasPin = true
						end
					end
					if card.trick then
						tricks += 1
						t.ok(card.fake and card.tell == "Pin" and card.stamp, "the trick is a stamped fake with a wrong key")
						t.ok(hasPin, "the trick shows its pin")
					elseif hasPin then
						t.ok(not card.fake, "only the trick and real cards are pinned")
						pinnedReal += 1
					end
				end
				if level >= Swipe.TRICK_FROM then
					t.eq(tricks, 1, `seed {seed} level {level} tricks`)
					t.ok(pinnedReal >= 1, `seed {seed} level {level} has no pinned real card`)
				else
					t.eq(tricks, 0, `seed {seed} level {level} tricks`)
					t.eq(pinnedReal, 0, `seed {seed} level {level} pinned`)
				end
			end
		end
	end)

	t.test("judge and reason agree with the card", function()
		for level = 1, 5 do
			for seed = 1, 100 do
				local puzzle = Swipe.generate(seed, level)
				for index, card in puzzle.cards do
					t.ok(Swipe.judge(puzzle, index, card.fake), "the right call")
					t.ok(not Swipe.judge(puzzle, index, not card.fake), "the wrong call")
					local reason = Swipe.reason(puzzle, index)
					t.eq(string.sub(reason, 1, 5), if card.fake then "FAKE:" else "REAL:", `reason {reason}`)
					t.ok(#reason <= 50, `reason too long: {reason}`)
				end
			end
		end
	end)

	t.test("a card past the end is not fake", function()
		t.eq(Swipe.isFake(Swipe.generate(1, 1), 99), false, "a missing card is not fake")
	end)
end
