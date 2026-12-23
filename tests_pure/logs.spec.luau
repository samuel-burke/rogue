--!strict
-- STOLEN LOGIN: exactly one account shows a pattern, it is the stolen one, the
-- picture holds that pattern inside one group, and the same seed always makes
-- the same day.

local Logs = require("../src/shared/Cyber/LogsPuzzle")

type Event = Logs.Event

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

local function event(time: number, slot: number, kind: string, far: boolean?, new: boolean?): Event
	return { time = time, slot = slot, kind = kind :: any, far = far or false, new = new or false }
end

local function account(events: { Event }): Logs.Account
	return { name = "a", events = events }
end

-- True when the pattern sits inside one group, so the picture shows it.
local function shownInOneGroup(target: Logs.Account, pattern: string): boolean
	for _, each in Logs.groups(target) do
		local events: { Event } = {}
		for at = each.first, each.last do
			table.insert(events, target.events[at])
		end
		if Logs.patternOf({ name = target.name, events = events }) == pattern then
			return true
		end
	end
	return false
end

return function(t)
	t.test("same seed, same puzzle", function()
		for level = 1, 5 do
			for seed = 1, 60 do
				t.ok(same(Logs.generate(seed, level), Logs.generate(seed, level)), `seed {seed} level {level} changed`)
			end
		end
	end)

	t.test("different seeds give different days", function()
		t.ok(not same(Logs.generate(21, 3), Logs.generate(22, 3)), "two seeds made the same day")
	end)

	t.test("exactly one suspect, and it is the stolen account", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Logs.generate(seed, level)
				local suspects = Logs.suspects(puzzle)
				local tag = `seed {seed} level {level}`
				t.eq(#suspects, 1, `{tag}: suspects {table.concat(suspects, ", ")}`)
				t.eq(suspects[1], puzzle.stolen, `{tag}: wrong suspect`)
				local stolen = Logs.find(puzzle, puzzle.stolen)
				t.ok(stolen ~= nil, `{tag}: stolen account missing`)
				t.eq(Logs.patternOf(stolen :: any), puzzle.pattern, `{tag}: pattern`)
				t.ok(shownInOneGroup(stolen :: any, puzzle.pattern), `{tag}: the pattern is split over the row`)
				for _, other in puzzle.accounts do
					if other.name ~= puzzle.stolen then
						t.ok(not Logs.judge(puzzle, other.name), `{tag}: a decoy is the answer`)
					end
				end
			end
		end
	end)

	t.test("account count follows the level", function()
		for level = 1, 5 do
			local puzzle = Logs.generate(7, level)
			t.eq(#puzzle.accounts, Logs.ACCOUNTS[level], `level {level}`)
			t.ok(Logs.find(puzzle, puzzle.stolen) ~= nil, "stolen account is listed")
		end
		t.eq(Logs.ACCOUNTS[1], 3, "three accounts at level 1")
		t.eq(Logs.ACCOUNTS[5], 5, "five accounts at level 5")
		t.eq(#Logs.generate(7, 0).accounts, Logs.ACCOUNTS[1], "level 0 is clamped")
		t.eq(#Logs.generate(7, 12).accounts, Logs.ACCOUNTS[5], "level 12 is clamped")
	end)

	t.test("every row fits the clock and reads right", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Logs.generate(seed, level)
				local tag = `seed {seed} level {level}`
				local names: { [string]: boolean } = {}
				for index, each in puzzle.accounts do
					t.ok(not names[each.name], `{tag}: two accounts called {each.name}`)
					names[each.name] = true
					if index > 1 then
						t.ok(puzzle.accounts[index - 1].name < each.name, `{tag}: accounts not sorted`)
					end
					t.ok(#each.events >= 2, `{tag}: {each.name} has too few events`)
					for at, item in each.events do
						t.ok(item.time >= 0 and item.time < 1440, `{tag}: bad time {item.time}`)
						t.ok(item.slot >= 0 and item.slot < Logs.SLOTS, `{tag}: slot {item.slot} off the row`)
						-- Night icons sit under the night band, day ones outside it.
						t.eq(Logs.isNight(item.time), item.slot >= Logs.NIGHT_SLOT, `{tag}: {Logs.clock(item.time)} in slot {item.slot}`)
						if at > 1 then
							local before = each.events[at - 1]
							t.ok(before.slot < item.slot, `{tag}: two icons in one slot`)
							t.ok(Logs.order(before.time) < Logs.order(item.time), `{tag}: out of order`)
						end
					end
					-- Groups never touch, so each one reads as one moment.
					local groups = Logs.groups(each)
					for g, item in groups do
						t.ok(item.minutes <= Logs.GROUP_MINUTES, `{tag}: a group spans {item.minutes} minutes`)
						if g > 1 then
							local gapSlots = each.events[item.first].slot - each.events[groups[g - 1].last].slot
							t.ok(gapSlots >= 2, `{tag}: two groups touch`)
						end
					end
				end
			end
		end
	end)

	t.test("the hint shows at levels 1 and 2 only", function()
		for level = 1, 5 do
			for seed = 1, 50 do
				local puzzle = Logs.generate(seed, level)
				if level <= 2 then
					t.eq(puzzle.hint, Logs.HINTS[puzzle.pattern], `level {level}: hint`)
				else
					t.eq(puzzle.hint, nil, `level {level}: a hint`)
				end
			end
		end
		for _, text in Logs.HINTS do
			t.ok(#text <= 46, `hint too long: {text}`)
		end
	end)

	t.test("level 1 uses only travel and bursts", function()
		for seed = 1, SEEDS do
			local pattern = Logs.generate(seed, 1).pattern
			t.ok(pattern == "Travel" or pattern == "Burst", `level 1 used {pattern}`)
		end
	end)

	t.test("every pattern turns up from level 2", function()
		for level = 2, 5 do
			local seen: { [string]: boolean } = {}
			for seed = 1, SEEDS do
				seen[Logs.generate(seed, level).pattern] = true
			end
			t.ok(seen.Travel and seen.Burst and seen.Device, `level {level} misses a pattern`)
		end
	end)

	t.test("a decoy always shows half of the real pattern", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Logs.generate(seed, level)
				local close = 0
				for _, other in puzzle.accounts do
					if other.name ~= puzzle.stolen then
						local half = false
						for _, item in other.events do
							local far = puzzle.pattern == "Travel" and item.far
							local fail = puzzle.pattern == "Burst" and item.kind == "Fail"
							local odd = puzzle.pattern == "Device" and (item.kind == "Admin" or item.new)
							half = half or far or fail or odd
						end
						if half then
							close += 1
						end
					end
				end
				t.ok(close >= (if level >= 3 then 2 else 1), `seed {seed} level {level}: {close} close decoys`)
			end
		end
	end)

	t.test("the hard levels mix in decoys of other patterns", function()
		local kinds: { [string]: boolean } = {}
		for seed = 1, SEEDS do
			local puzzle = Logs.generate(seed, 5)
			for _, other in puzzle.accounts do
				if other.name ~= puzzle.stolen then
					for _, item in other.events do
						if item.far then
							kinds.far = true
						end
						if item.kind == "Fail" then
							kinds.fail = true
						end
						if item.new then
							kinds.new = true
						end
						if item.kind == "Admin" then
							kinds.admin = true
						end
						if Logs.isNight(item.time) and item.kind == "Ok" and not item.new then
							kinds.night = true
						end
					end
				end
			end
		end
		for _, kind in { "far", "fail", "new", "admin", "night" } do
			t.ok(kinds[kind], `no innocent {kind} at level 5`)
		end
	end)

	t.test("clock helpers", function()
		t.eq(Logs.clock(0), "00:00", "midnight")
		t.eq(Logs.clock(545), "09:05", "morning")
		t.eq(Logs.clock(1439), "23:59", "last minute")
		t.eq(Logs.order(360), 0, "the day starts at 06:00")
		t.eq(Logs.order(0), 1080, "midnight is late in the day")
		t.eq(Logs.slotTime(0), 360, "slot 0 is 06:00")
		t.eq(Logs.slotTime(Logs.NIGHT_SLOT), 0, "the night slots start at midnight")
		t.ok(Logs.isNight(120) and not Logs.isNight(360), "night ends at 06:00")
	end)

	t.test("patternOf reads each pattern from hand-made rows", function()
		t.eq(Logs.patternOf(account({
			event(600, 2, "Ok"),
			event(620, 3, "Ok", true),
		})), "Travel", "a far sign-in 20 minutes after one at the base")

		t.eq(Logs.patternOf(account({
			event(480, 1, "Ok"),
			event(1000, 5, "Ok", true),
		})), nil, "a far sign-in hours later is a trip")

		t.eq(Logs.patternOf(account({
			event(480, 1, "Ok"),
			event(1000, 5, "Ok", true),
			event(1020, 6, "Ok", true),
		})), nil, "two far sign-ins together, already away")

		t.eq(Logs.patternOf(account({
			event(1000, 5, "Fail"),
			event(1001, 6, "Fail"),
			event(1003, 7, "Fail"),
			event(1005, 8, "Ok"),
		})), "Burst", "three wrong passwords then in")

		t.eq(Logs.patternOf(account({
			event(700, 2, "Fail"),
			event(701, 3, "Fail"),
			event(702, 4, "Ok"),
		})), nil, "two typos are not an attack")

		t.eq(Logs.patternOf(account({
			event(600, 2, "Ok"),
			event(1000, 5, "Fail"),
			event(1001, 6, "Fail"),
			event(1002, 7, "Fail"),
		})), nil, "fails that never get in are not a stolen login")

		t.eq(Logs.patternOf(account({
			event(600, 2, "Ok"),
			event(130, 10, "Ok", false, true),
			event(140, 11, "Admin"),
		})), "Device", "new device at night then admin")

		t.eq(Logs.patternOf(account({
			event(600, 2, "Ok", false, true),
			event(610, 3, "Admin"),
		})), nil, "the same in the day is a new laptop")

		t.eq(Logs.patternOf(account({
			event(130, 10, "Ok"),
			event(140, 11, "Admin"),
		})), nil, "admin at night on the usual device")

		t.eq(Logs.patternOf(account({
			event(130, 10, "Ok", false, true),
		})), nil, "a new device at night and nothing after")
	end)

	t.test("groups follow the slots and the minutes", function()
		local row = account({
			event(480, 1, "Ok"),
			event(1000, 5, "Fail"),
			event(1001, 6, "Fail"),
			event(1003, 7, "Ok"),
			event(130, 10, "Ok"),
		})
		local groups = Logs.groups(row)
		t.eq(#groups, 3, "three groups")
		t.eq(groups[2].first, 2, "the burst starts at the second event")
		t.eq(groups[2].last, 4, "and ends at the fourth")
		t.eq(groups[2].minutes, 3, "three minutes")
		t.eq(groups[3].first, 5, "the night sign-in stands alone")
		t.eq(groups[3].last, 5, "and is a group of one")
	end)

	t.test("judge", function()
		local puzzle = Logs.generate(99, 3)
		t.ok(Logs.judge(puzzle, puzzle.stolen), "locking the stolen account is right")
		for _, other in puzzle.accounts do
			if other.name ~= puzzle.stolen then
				t.ok(not Logs.judge(puzzle, other.name), `locking {other.name} is wrong`)
			end
		end
	end)

	t.test("odd seeds still work", function()
		for _, seed in { 0, -12, 2147483647, 1e13, 0.25 } do
			local puzzle = Logs.generate(seed, 4)
			t.eq(#Logs.suspects(puzzle), 1, `seed {seed}`)
		end
	end)
end
