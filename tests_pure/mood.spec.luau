--!strict
-- How the sound gets darker with the takeover, and what EON says about it.

local fs = require("@lune/fs")
local EonLines = require("../src/shared/EonLines")
local Mood = require("../src/shared/Mood")

return function(t)
	t.test("Mood is used when round flow sets it, or the stage stands in", function()
		t.eq(Mood.of(0.4, 6), 0.4)
		t.eq(Mood.of(nil, 3), 0.5)
		t.eq(Mood.of(nil, nil), 0)
		t.eq(Mood.of(7, 0), 1)
		t.eq(Mood.of(-1, 0), 0)
		t.eq(Mood.of(0 / 0, 6), 1, "not a number")
	end)

	t.test("every step of the takeover is darker than the last, never lighter", function()
		local tier = 1
		for stage = 1, 6 do
			local before, now = Mood.of(nil, stage - 1), Mood.of(nil, stage)
			local was = tier
			tier = Mood.tier(now, tier)
			t.ok(tier >= was, "tier")
			t.ok(Mood.bed(now) > Mood.bed(before), "drone")
			t.ok(Mood.doomBelow(now) >= Mood.doomBelow(before), "doom")
			t.ok(Mood.heroSeconds(now) < Mood.heroSeconds(before), "hope")
			local a, b = Mood.voice(before, was), Mood.voice(now, tier)
			t.ok(b.pitch <= a.pitch and b.speed <= a.speed and b.radio > a.radio and b.edge > a.edge and b.room < a.room, "voice")
		end
		t.eq(tier, 3)
		t.eq(Mood.bed(0), 0, "a new game is clear")
		t.eq(Mood.groanEvery(0), nil)
	end)

	t.test("all three tiers are reached, by stages 0, 2 and 4", function()
		t.eq(Mood.tier(Mood.of(nil, 1), 1), 1)
		t.eq(Mood.tier(Mood.of(nil, 2), 1), 2)
		t.eq(Mood.tier(Mood.of(nil, 3), 2), 2)
		t.eq(Mood.tier(Mood.of(nil, 4), 2), 3)
	end)

	t.test("a small win does not clear it, a new game does", function()
		t.eq(Mood.tier(0.25, 2), 2)
		t.eq(Mood.tier(0.5, 3), 3)
		t.eq(Mood.tier(0.45, 3), 2)
		t.eq(Mood.tier(0, 3), 1)
	end)

	t.test("the voice stays in a range that still sounds like a man", function()
		for mood = 0, 1, 0.1 do
			for tier = 1, 3 do
				local voice = Mood.voice(mood, tier)
				t.ok(voice.pitch >= -6 and voice.pitch <= -4, "pitch")
				t.ok(voice.speed >= 0.79 and voice.speed <= 0.9, "speed")
				t.ok(voice.radio <= 0.75 and voice.edge <= 0.18, "level")
			end
		end
	end)

	t.test("the stage lines are the ones on the screen", function()
		local source = fs.readFile("src/client/StoryScreens.luau")
		local block = string.match(source, "local STAGE_LINES = (%b{})") or ""
		local index = 0
		for line in string.gmatch(block, '"([^"]+)"') do
			index += 1
			t.eq(EonLines.STAGES[index], line, `stage {index}`)
		end
		t.eq(index, #EonLines.STAGES)
	end)

	t.test("every system and tier has a line, short enough to say", function()
		for _, name in { "POWER", "WATER", "SILOS", "FOOD", "AVIATION" } do
			for tier = 1, 3 do
				t.ok(EonLines.pick(EonLines.TAKEN[name], tier, 0.5) ~= "", `{name} {tier}`)
			end
		end
		for _, lines in { EonLines.FREED, EonLines.ASSAULT, EonLines.BETWEEN } :: { any } do
			for _, own in lines do
				for _, line in own do
					t.ok(#line <= 80, line)
				end
			end
		end
	end)

	t.test("quiet at first, and never the same line twice running", function()
		t.eq(EonLines.pick(EonLines.BETWEEN, 1, 0.5), "")
		t.eq(EonLines.pick(nil, 2, 0.5), "")
		for roll = 0, 1, 0.05 do
			for tier = 2, 3 do
				local last = EonLines.pick(EonLines.BETWEEN, tier, roll)
				t.ok(last ~= "")
				t.ok(EonLines.pick(EonLines.BETWEEN, tier, roll, last) ~= last, "said twice")
			end
		end
	end)
end
