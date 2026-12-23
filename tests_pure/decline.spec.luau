--!strict
-- A takeover that builds: the base gets darker every round, heals only part of the
-- way, and never gets so dark or so weak that it is no game any more.

local Decline = require("../src/shared/Decline")
local Mood = require("../src/shared/Mood")

return function(t)
	-- One game: each round's stage, losses so far and what was left of the base.
	local function play(rounds: { { number } }): { number }
		local mood, least = 0, 0
		local list = {}
		for index, r in rounds do
			-- A stage taken in the middle of the round comes first.
			mood = Decline.mood(r[1], if index > 1 then rounds[index - 1][2] else 0, 0, mood, least)
			mood = Decline.mood(r[1], r[2], Decline.wear(r[3], 1), mood, math.min(1, least + Decline.ROUND_STEP))
			least = mood
			list[index] = mood
		end
		return list
	end

	t.test("every round is a clear step darker, won or lost", function()
		for _, game in {
			{ { 1, 0, 90 }, { 2, 0, 90 }, { 2, 0, 90 }, { 2, 0, 90 } },
			{ { 1, 1, 0 }, { 3, 2, 0 }, { 4, 3, 0 } },
			{ { 1, 0, 50 }, { 2, 1, 0 }, { 3, 1, 80 }, { 4, 2, 0 }, { 5, 2, 60 } },
		} do
			local before = 0
			for _, mood in play(game) do
				t.ok(mood - before >= 0.1, `{before} to {mood}`)
				before = mood
			end
			t.ok(before >= Mood.TIER_AT[3], "it ends in dread")
		end
	end)

	t.test("mood stays in 0 to 1 and never gets lighter", function()
		t.eq(Decline.mood(0, 0, 0, 0, 0), 0)
		t.eq(Decline.mood(6, 2, 12, 0, 0), 1)
		t.eq(Decline.mood(6, 3, 12, 1, 1), 1)
		t.eq(Decline.mood(1, 0, 0, 0.5, 0), 0.5)
	end)

	t.test("the base heals most of the way, and a bad run does not add up", function()
		t.eq(Decline.wear(100, 4), 0)
		t.ok(math.abs(Decline.wear(80, 4) - 4) < 0.001)
		t.eq(Decline.wear(0, 1), 6)
		t.eq(Decline.wear(0, 2), 9)
		t.eq(Decline.wear(0, 8), 12)
		t.eq(Decline.start(0, 0, 1), 100)
		t.eq(Decline.start(6, 40, 1), 70)
		t.eq(Decline.start(12, 40, 8), 60)
		t.eq(Decline.start(6, 0, 0), 94, "nobody ready counts as one")
	end)

	t.test("the darkest step can still be seen by", function()
		local before = Decline.look(0, 0)
		for step = 1, 20 do
			local look = Decline.look(step / 20, 0)
			t.ok(look.power < before.power and look.red > before.red and look.out >= before.out, "darker")
			t.ok(look.lone > look.power, "the only row left keeps more")
			before = look
		end
		t.ok(before.power >= 0.65 and before.out <= 2)
		t.eq(Decline.look(1, 3).out, 0, "dead systems have taken enough lamps")
		-- A dark grey, with the takeover's own contrast at stage 6 on top.
		local look = Decline.look(1, 0)
		local function shown(contrast: number, lift: number): number
			return (0.2 - 0.5) * (1 + contrast) + 0.5 + lift
		end
		t.ok(shown(look.fight + 0.15, look.lift) > shown(0.2 + 0.15, 0), "a fight is not blacker than it was")
	end)
end
