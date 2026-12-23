--!strict
-- STOLEN LOGIN: exactly one account shows a pattern, it is the stolen one, and
-- the same seed always makes the same log.

local Logs = require("../src/shared/Cyber/LogsPuzzle")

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

local function row(time: number, account: string, place: string, device: string, result: string, new: boolean?): any
	return { time = time, account = account, place = place, device = device, result = result, new = new or false }
end

return function(t)
	t.test("same seed, same puzzle", function()
		for level = 1, 5 do
			for seed = 1, 50 do
				t.ok(same(Logs.generate(seed, level), Logs.generate(seed, level)), `seed {seed} level {level} changed`)
			end
		end
	end)

	t.test("different seeds give different logs", function()
		t.ok(not same(Logs.generate(21, 3), Logs.generate(22, 3)), "two seeds made the same log")
	end)

	t.test("exactly one suspect, and it is the stolen account", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Logs.generate(seed, level)
				local suspects = Logs.suspects(puzzle)
				t.eq(#suspects, 1, `seed {seed} level {level}: suspects {table.concat(suspects, ", ")}`)
				t.eq(suspects[1], puzzle.stolen, `seed {seed} level {level}: wrong suspect`)
				t.eq(Logs.patternOf(puzzle, puzzle.stolen), puzzle.pattern, `seed {seed} level {level}: pattern`)
			end
		end
	end)

	t.test("account count follows the level", function()
		for level = 1, 5 do
			local puzzle = Logs.generate(7, level)
			t.eq(#puzzle.accounts, Logs.ACCOUNTS[level], `level {level}`)
			t.ok(table.find(puzzle.accounts, puzzle.stolen) ~= nil, "stolen account is listed")
		end
		t.eq(#Logs.generate(7, 0).accounts, Logs.ACCOUNTS[1], "level 0 is clamped")
		t.eq(#Logs.generate(7, 12).accounts, Logs.ACCOUNTS[5], "level 12 is clamped")
	end)

	t.test("rows are in log order and every account signs in", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Logs.generate(seed, level)
				for index = 2, #puzzle.rows do
					t.ok(Logs.order(puzzle.rows[index - 1].time) <= Logs.order(puzzle.rows[index].time), "out of order")
				end
				for _, account in puzzle.accounts do
					t.ok(#Logs.rowsOf(puzzle, account) >= 2, `{account} has too few rows`)
				end
				for _, each in puzzle.rows do
					t.ok(each.time >= 0 and each.time < 1440, `bad time {each.time}`)
					t.ok(#each.place <= 10 and #each.device <= 6, "cell too long for the table")
				end
			end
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

	t.test("high levels carry decoys: night work, failed attacks, trips", function()
		local nightOk, failsNoEntry, farTrips = 0, 0, 0
		for seed = 1, SEEDS do
			local puzzle = Logs.generate(seed, 5)
			for _, account in puzzle.accounts do
				if account ~= puzzle.stolen then
					local mine = Logs.rowsOf(puzzle, account)
					local fails = 0
					for _, each in mine do
						if Logs.isNight(each.time) and each.result ~= "FAIL" then
							nightOk += 1
						end
						if each.result == "FAIL" then
							fails += 1
						end
						if Logs.isFar(each.place) then
							farTrips += 1
						end
					end
					if fails >= Logs.BURST then
						failsNoEntry += 1
					end
				end
			end
		end
		t.ok(nightOk > 0, "no innocent night sign-ins")
		t.ok(failsNoEntry > 0, "no failed attacks on safe accounts")
		t.ok(farTrips > 0, "no innocent trips")
	end)

	t.test("from level 3 a close decoy sits beside the real tell", function()
		for seed = 1, SEEDS do
			local puzzle = Logs.generate(seed, 3)
			local close = false
			for _, account in puzzle.accounts do
				if account ~= puzzle.stolen then
					for _, each in Logs.rowsOf(puzzle, account) do
						local isFar = puzzle.pattern == "Travel" and Logs.isFar(each.place)
						local isFail = puzzle.pattern == "Burst" and each.result == "FAIL"
						local isOdd = puzzle.pattern == "Device" and (each.result == "ADMIN+" or (each.new and Logs.isNight(each.time)))
						if isFar or isFail or isOdd then
							close = true
						end
					end
				end
			end
			t.ok(close, `seed {seed}: no decoy near the {puzzle.pattern} tell`)
		end
	end)

	t.test("clock and order", function()
		t.eq(Logs.clock(0), "00:00", "midnight")
		t.eq(Logs.clock(545), "09:05", "morning")
		t.eq(Logs.clock(1439), "23:59", "last minute")
		t.eq(Logs.order(360), 0, "the log starts at 06:00")
		t.eq(Logs.order(0), 1080, "midnight is late in the log")
		t.ok(Logs.isNight(120) and not Logs.isNight(300), "night ends at 05:00")
	end)

	t.test("patternOf reads each pattern from hand-made rows", function()
		local travel = { accounts = { "a" }, rows = {
			row(600, "a", "BASE", "PC-11", "OK"),
			row(640, "a", "ISLE 7", "PC-11", "OK"),
		}, stolen = "a", pattern = "Travel" }
		t.eq(Logs.patternOf(travel :: any, "a"), "Travel", "40 minutes to a far place")

		local trip = { accounts = { "a" }, rows = {
			row(480, "a", "BASE", "PC-11", "OK"),
			row(900, "a", "ISLE 7", "PC-11", "OK"),
		}, stolen = "a", pattern = "Travel" }
		t.eq(Logs.patternOf(trip :: any, "a"), nil, "seven hours is a normal trip")

		local burst = { accounts = { "a" }, rows = {
			row(600, "a", "BASE", "PC-11", "OK"),
			row(1000, "a", "RIDGE", "TAB-40", "FAIL", true),
			row(1001, "a", "RIDGE", "TAB-40", "FAIL"),
			row(1002, "a", "RIDGE", "TAB-40", "FAIL"),
			row(1003, "a", "RIDGE", "TAB-40", "FAIL"),
			row(1005, "a", "RIDGE", "TAB-40", "OK"),
		}, stolen = "a", pattern = "Burst" }
		t.eq(Logs.patternOf(burst :: any, "a"), "Burst", "four fails then in")

		local typo = { accounts = { "a" }, rows = {
			row(600, "a", "BASE", "PC-11", "OK"),
			row(700, "a", "BASE", "PC-11", "FAIL"),
			row(701, "a", "BASE", "PC-11", "FAIL"),
			row(702, "a", "BASE", "PC-11", "OK"),
		}, stolen = "a", pattern = "Burst" }
		t.eq(Logs.patternOf(typo :: any, "a"), nil, "two typos are not an attack")

		local sprayed = { accounts = { "a" }, rows = {
			row(600, "a", "BASE", "PC-11", "OK"),
			row(1000, "a", "BASE", "??", "FAIL"),
			row(1001, "a", "BASE", "??", "FAIL"),
			row(1002, "a", "BASE", "??", "FAIL"),
			row(1003, "a", "BASE", "??", "FAIL"),
		}, stolen = "a", pattern = "Burst" }
		t.eq(Logs.patternOf(sprayed :: any, "a"), nil, "fails that never get in are not a stolen login")

		local device = { accounts = { "a" }, rows = {
			row(600, "a", "BASE", "PC-11", "OK"),
			row(130, "a", "BASE", "LAP-52", "OK", true),
			row(140, "a", "BASE", "LAP-52", "ADMIN+"),
		}, stolen = "a", pattern = "Device" }
		t.eq(Logs.patternOf(device :: any, "a"), "Device", "new device at night then admin")

		local dayLaptop = { accounts = { "a" }, rows = {
			row(600, "a", "BASE", "PC-11", "OK"),
			row(800, "a", "BASE", "LAP-52", "OK", true),
			row(810, "a", "BASE", "LAP-52", "ADMIN+"),
		}, stolen = "a", pattern = "Device" }
		t.eq(Logs.patternOf(dayLaptop :: any, "a"), nil, "the same in the day is a new laptop")

		local nightAdmin = { accounts = { "a" }, rows = {
			row(600, "a", "BASE", "PC-11", "OK"),
			row(130, "a", "BASE", "PC-11", "OK"),
			row(140, "a", "BASE", "PC-11", "ADMIN+"),
		}, stolen = "a", pattern = "Device" }
		t.eq(Logs.patternOf(nightAdmin :: any, "a"), nil, "admin at night on the usual device")
	end)

	t.test("judge", function()
		local puzzle = Logs.generate(99, 3)
		t.ok(Logs.judge(puzzle, puzzle.stolen), "locking the stolen account is right")
		for _, account in puzzle.accounts do
			if account ~= puzzle.stolen then
				t.ok(not Logs.judge(puzzle, account), `locking {account} is wrong`)
			end
		end
	end)
end
