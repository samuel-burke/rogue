--!nocheck
-- A whole game as rules (src/shared/Campaign.luau): how many days, which kinds, and
-- what goes from one to the next.

local Pretend = require("./support/roblox")

local world = Pretend.new(".")
local HuntDay = world.load("src/shared/HuntDay")
local Campaign = world.load("src/shared/Campaign")

local function fresh(seed)
	return Campaign.new(require("./support/random")(seed))
end

-- Plays the days with these results. Gives back the game and the kinds it had.
local function play(seed, wins, base, held)
	local game_, kinds = fresh(seed), {}
	for _, isWin in wins do
		table.insert(kinds, Campaign.nextDay(game_))
		Campaign.finish(game_, isWin, base or 80, held or {}, 0, 2)
		if Campaign.isLost(game_) or Campaign.isReady(game_) then
			break
		end
	end
	return game_, kinds
end

return function(t)
	t.test("three won days and the rocket is ready, two lost and it is over", function()
		local game_, kinds = play(1, { true, true, true, true })
		t.eq(#kinds, 3)
		t.ok(Campaign.isReady(game_) and not Campaign.isLost(game_))
		t.eq(#Campaign.PARTS, 3, "a part of the rocket for each")
		game_, kinds = play(1, { true, false, false, true })
		t.eq(#kinds, 3)
		t.ok(Campaign.isLost(game_) and not Campaign.isReady(game_))
	end)

	t.test("the first day is the plain hunt, and no two days of a game are alike", function()
		local orders = {}
		for seed = 1, 60 do
			local _, kinds = play(seed, { true, false, true, true })
			t.eq(#kinds, 4, "the longest game there is")
			t.eq(kinds[1], "First")
			local seen = {}
			for _, kind in kinds do
				t.ok(not seen[kind], `{kind} twice`)
				seen[kind] = true
				t.ok(Campaign.NAMES[kind], "it has a name")
			end
			orders[table.concat(kinds, " ")] = true
		end
		local count = 0
		for _ in orders do
			count += 1
		end
		t.eq(count, 6, "every order comes up")
	end)

	t.test("in Studio a kind can be asked for, and does not come twice", function()
		for seed = 1, 20 do
			local game_ = fresh(seed)
			t.eq(Campaign.nextDay(game_, "Siege"), "Siege")
			for _ = 1, 2 do
				t.ok(Campaign.nextDay(game_) ~= "Siege")
			end
		end
	end)

	t.test("what EON has at night it has in the morning, and it costs the base", function()
		local whole = play(3, { true }, 100, {})
		local worn = play(3, { true }, 100, { "POWER", "WATER" })
		t.eq(#worn.held, 2)
		t.ok(Campaign.base(worn, 2) < Campaign.base(whole, 2))
		t.ok(Campaign.base(worn, 2) >= 50, "never hopeless")
		local tired = play(3, { true }, 10, {})
		t.ok(Campaign.base(tired, 2) < Campaign.base(whole, 2), "a bad day shows the next morning")
	end)

	t.test("EON only ever gets further, and further on a lost day", function()
		for seed = 1, 10 do
			for _, wins in { { true, true, true }, { true, false, true, true }, { false, true, true, true }, { false, false } } do
				local game_ = fresh(seed)
				local before = 0
				for _, isWin in wins do
					Campaign.nextDay(game_)
					Campaign.finish(game_, isWin, 60, {}, 1, 3)
					t.ok(game_.stage >= before and game_.stage <= 5, `{game_.stage} after {before}`)
					t.eq(game_.stageBefore, before)
					before = game_.stage
				end
				t.eq(game_.fooled, #wins)
			end
		end
		t.ok(play(1, { false }).stage > play(1, { true }).stage)
	end)

	t.test("the films get what they need", function()
		local game_ = play(1, { true, false }, 50, { "SILOS" })
		local facts = Campaign.facts(game_, false)
		t.eq(facts.day, 2)
		t.eq(facts.wins, 1)
		t.eq(facts.losses, 1)
		t.eq(facts.dead[1], "SILOS")
		t.ok(HuntDay.SYSTEMS[facts.dead[1]])
	end)
end
