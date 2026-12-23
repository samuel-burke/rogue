--!nocheck
-- The films between two days (src/shared/Days.luau), for every way a game can
-- go: the right ones, short, and never the same picture twice.

local Pretend = require("./support/roblox")

local NAMES = { "POWER", "WATER", "FOOD", "AVIATION", "SILOS" }

-- Every order of won and lost days up to the end of a game. `each` is told how
-- things stand at the end of each one.
local function games(run)
	local function go(path, wins, losses)
		if wins >= 4 or losses >= 3 then
			run(path)
			return
		end
		for _, isWin in { true, false } do
			local longer = table.clone(path)
			table.insert(longer, isWin)
			go(longer, wins + (if isWin then 1 else 0), losses + (if isWin then 0 else 1))
		end
	end
	go({}, 0, 0)
end

-- Plays one game's films. `stageOf(day)` is the takeover at the end of a day.
local function play(Days, path, stageOf, seed, look)
	local shown, dead = {}, {}
	local wins, losses, before = 0, 0, 0
	for day, isWin in path do
		wins += if isWin then 1 else 0
		losses += if isWin then 0 else 1
		if not isWin then
			-- A lost day always leaves one more system dead.
			local name = NAMES[(seed + day * 2) % 5 + 1]
			while table.find(dead, name) do
				name = NAMES[table.find(NAMES, name) % 5 + 1]
			end
			table.insert(dead, name)
		end
		local facts = { day = day, isWin = isWin, wins = wins, losses = losses, stage = stageOf(day), stageBefore = before, dead = table.clone(dead) }
		before = facts.stage
		if Days.hasNext(facts) then
			look(facts, Days.night(facts, shown), Days.morning(facts, shown))
		end
	end
end

return function(t)
	local function load()
		local world = Pretend.new(".")
		return world.load("src/shared/Days"), world.load("src/shared/SceneCues")
	end

	t.test("the rules of the game are the ones it has", function()
		local Days = load()
		local file = require("@lune/fs").readFile("src/shared/Config.luau")
		t.ok(string.find(file, `WinsNeeded = {Days.WINS_NEEDED},`, 1, true), "wins")
		t.ok(string.find(file, `LossesAllowed = {Days.LOSSES_ALLOWED},`, 1, true), "losses")
	end)

	t.test("no picture twice in a game, however it goes", function()
		local Days, Cues = load()
		local longest, count = 0, 0
		games(function(path)
			count += 1
			for seed = 1, 10 do
				for _, stageOf in {
					function()
						return 0
					end,
					function(day)
						return math.min(day, 5)
					end,
					function(day)
						return math.min(day // 2, 5)
					end,
					function(day)
						return if day >= 2 then 4 else 1
					end,
				} do
					local seen, tag = {}, `game {count} seed {seed}`
					play(Days, path, stageOf, seed, function(facts, night, morning)
						longest = math.max(longest, morning.day)
						for _, film in { night, morning } do
							for _, shot in film.shots do
								t.ok(Cues.PICTURES[shot.picture], shot.picture)
								t.eq(shot.seconds, Cues.PICTURES[shot.picture].seconds)
								if shot.picture ~= "Wall" then
									t.ok(not seen[shot.picture], `{tag}: {shot.picture} again on day {facts.day}`)
									seen[shot.picture] = true
								end
							end
						end
					end)
				end
			end
		end)
		t.eq(longest, 6, "the longest game")
	end)

	t.test("short enough to sit through, and the words can be read", function()
		local Days = load()
		games(function(path)
			play(Days, path, function(day)
				return math.min(day, 5)
			end, 3, function(_, night, morning)
				for _, film in { night, morning } do
					local length = Days.length(film)
					t.ok(length >= 5 and length <= 8, `{film.kind} {film.day}: {length} s`)
					for _, shot in film.shots do
						local text = shot.words or shot.eon
						t.ok(text and #text > 0, `{shot.picture}: no words`)
						t.ok(#text <= shot.seconds * 24, `{shot.picture}: "{text}" in {shot.seconds} s`)
					end
				end
			end)
		end)
	end)

	t.test("the morning says its day, and what the day is worth", function()
		local Days = load()
		local function words(wins, losses)
			local facts = { day = wins + losses, isWin = true, wins = wins, losses = losses, stage = 1, stageBefore = 1, dead = {} }
			local shot = Days.morning(facts, {}).shots[1]
			t.eq(shot.title, `DAY {wins + losses + 1}`)
			t.eq(shot.picture, `Dawn{wins + losses + 1}`)
			return shot.words
		end
		t.eq(words(1, 0), "The sun came up. Not everywhere.")
		t.eq(words(3, 0), "Hold today, and you can reach it.")
		t.eq(words(0, 2), "Lose today, and it is over.")
		t.eq(words(3, 2), "Today decides it.")
	end)

	t.test("what EON took since yesterday comes first", function()
		local Days = load()
		local function second(stage, before, dead, shown)
			return Days.morning({ day = 2, isWin = true, wins = 2, losses = 0, stage = stage, stageBefore = before, dead = dead }, shown or {}).shots[2].picture
		end
		t.eq(second(3, 1, { "FOOD" }), "News3")
		t.eq(second(3, 3, { "FOOD", "WATER" }), "DeadWATER", "the newest")
		t.eq(second(3, 3, { "FOOD", "WATER" }, { DeadWATER = true }), "DeadFOOD")
		t.eq(second(3, 3, {}), "Calm1")
	end)

	t.test("no film before the finale or an ending", function()
		local Days = load()
		local function has(wins, losses, stage)
			return Days.hasNext({ day = wins + losses, isWin = true, wins = wins, losses = losses, stage = stage, stageBefore = 0, dead = {} })
		end
		t.ok(has(3, 2, 5))
		t.ok(not has(4, 0, 0))
		t.ok(not has(1, 3, 0))
		t.ok(not has(1, 0, 6), "EON has everything")
	end)

	t.test("the wall counts right, and never says that anything healed", function()
		local Days = load()
		t.eq(Days.tally({}), "All five systems are still yours.")
		t.eq(Days.tally({ "FOOD" }), "FOOD is dead. The other four are yours.")
		t.eq(Days.tally({ "FOOD", "SILOS" }), "FOOD and SILOS are dead. Three are yours.")
		t.eq(Days.tally({ "FOOD", "SILOS", "WATER" }), "Three systems are dead. Two are yours.")
		t.eq(Days.tally({ "FOOD", "SILOS", "WATER", "POWER" }), "Four systems are dead. One is yours.")
		t.eq(Days.tally(NAMES), "All five are dead. The base is still yours.")
	end)

	t.test("EON says on the screen what it says out loud", function()
		local Days, Cues = load()
		for losses = 1, 2 do
			local film = Days.night({ day = losses, isWin = false, wins = 0, losses = losses, stage = 0, stageBefore = 0, dead = { "FOOD" } }, {})
			local last = film.shots[#film.shots]
			t.eq(last.eon, Cues.PICTURES[last.picture].eon)
		end
	end)

	t.test("light in the morning, dark by the last quarter, and day 1 starts before the sun", function()
		local Days = load()
		t.ok(Days.hour(1, 0) < 6)
		for day = 2, 6 do
			t.ok(Days.hour(day, 0) > 6 and Days.hour(day, 0) < 8)
			t.ok(Days.hour(day, 0.5) > 12 and Days.hour(day, 0.5) < 16)
			t.ok(Days.hour(day, 0.9) > 19)
			t.ok(Days.hour(day, 2) < 24)
		end
	end)
end
