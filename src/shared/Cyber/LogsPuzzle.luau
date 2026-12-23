--!strict
-- The puzzle behind STOLEN LOGIN. A day of sign-in logs, the way a security
-- desk reads them. One account has been taken, and it shows one of three
-- patterns:
--   Travel: two good sign-ins from places too far apart for the time between.
--   Burst: four or more failures in a row, then a success.
--   Device: a device the account has never used, at night, then admin
--     rights a few minutes later. Each part alone is innocent.
-- The other accounts carry decoys: half of a pattern, or a harmless look-alike.
--
-- Plain Luau only, so the tests can run it outside Roblox.

local function newRng(seed: number)
	local state = math.floor(seed) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	local rng = {}
	-- Park-Miller. Same numbers on every device for the same seed.
	function rng.next(): number
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
	function rng.int(low: number, high: number): number
		return low + math.floor(rng.next() * (high - low + 1))
	end
	return rng
end

type Rng = typeof(newRng(1))

export type Result = "OK" | "FAIL" | "ADMIN+"
export type Pattern = "Travel" | "Burst" | "Device"

export type Row = {
	-- Minutes after midnight, 0 to 1439.
	time: number,
	account: string,
	place: string,
	device: string,
	result: Result,
	-- The first time this account has used this device. Filled in at the end.
	new: boolean,
}

export type Puzzle = {
	-- Oldest first. The log runs from 06:00 to 05:59 the next morning.
	rows: { Row },
	accounts: { string },
	stolen: string,
	pattern: Pattern,
}

local Logs = {}

Logs.ACCOUNTS = { 4, 5, 5, 6, 7 } -- by level
Logs.FAR_MINUTES = 360 -- a far place is six hours from the base, and from each other
Logs.NIGHT_END = 300 -- 00:00 to 04:59 is night
Logs.BURST = 4 -- failures in a row that count as an attack
Logs.BURST_GAP = 10 -- minutes between those failures, and to the success after
Logs.ADMIN_GAP = 30 -- minutes from the new device to the admin change
Logs.LOG_START = 360 -- 06:00

local NAMES = { "avance", "bkort", "cdune", "dmarr", "eholt", "fwren", "gpike", "hstarn", "ilund", "jtorv", "kmose", "lpratt" }
local NEAR = { "BASE", "DEPOT 4", "RIDGE", "N YARD" }
local FAR = { "ISLE 7", "FAR COAST", "S REACH" }
local KINDS = { "PC", "TAB", "LAP" }

local function pick<T>(rng: Rng, list: { T }): T
	return list[rng.int(1, #list)]
end

local function shuffle<T>(rng: Rng, list: { T })
	for index = #list, 2, -1 do
		local other = rng.int(1, index)
		list[index], list[other] = list[other], list[index]
	end
end

-- Where a time sits in the log, counting from 06:00.
function Logs.order(time: number): number
	return (time - Logs.LOG_START) % 1440
end

-- A time from a place in the log.
local function at(order: number): number
	return (math.floor(order) + Logs.LOG_START) % 1440
end

function Logs.isFar(place: string): boolean
	return table.find(FAR, place) ~= nil
end

function Logs.isNight(time: number): boolean
	return time < Logs.NIGHT_END
end

-- "09:05"
function Logs.clock(time: number): string
	return string.format("%02d:%02d", time // 60, time % 60)
end

-- Minutes in the log for each part of the day.
local DAY_FROM, DAY_TO = 60, 900 -- 07:00 to 21:00
local NIGHT_FROM, NIGHT_TO = 1080, 1370 -- 00:00 to 04:50

local devicesUsed: { [string]: boolean } = {}

local function newDevice(rng: Rng): string
	for _ = 1, 100 do
		local name = `{pick(rng, KINDS)}-{rng.int(10, 99)}`
		if not devicesUsed[name] then
			devicesUsed[name] = true
			return name
		end
	end
	return "PC-00"
end

type Person = { name: string, home: string, device: string }

local function row(rows: { Row }, person: Person, order: number, place: string?, device: string?, result: Result?)
	table.insert(rows, {
		time = at(order),
		account = person.name,
		place = place or person.home,
		device = device or person.device,
		result = result or "OK",
		new = false,
	})
end

-- Ordinary sign-ins in the day, at home on the usual device. Spread out so
-- they never look like a burst.
local function everyday(rng: Rng, rows: { Row }, person: Person, count: number, from: number, to: number)
	local span = (to - from) / count
	for index = 1, count do
		local low = from + (index - 1) * span
		row(rows, person, rng.int(math.floor(low), math.floor(low + span * 0.7)))
	end
end

local DECOYS: { { string } } = {
	{ "Trip", "Typo" },
	{ "Trip", "Typo", "Laptop", "Promoted" },
	{ "Trip", "Typo", "Laptop", "Promoted", "Sprayed" },
	{ "Trip", "Typo", "Laptop", "Promoted", "Sprayed", "Nightshift", "NightLaptop" },
	{ "Trip", "Typo", "Laptop", "Promoted", "Sprayed", "Nightshift", "NightLaptop", "NightAdmin" },
}

-- The decoys that look most like each pattern, so one of them always shows up
-- beside it from level 3.
local CLOSE: { [string]: { string } } = {
	Travel = { "Trip" },
	Burst = { "Sprayed", "Typo" },
	Device = { "NightLaptop", "NightAdmin", "Promoted" },
}

local function decoy(rng: Rng, rows: { Row }, person: Person, kind: string)
	if kind == "Trip" then
		-- Goes far away and signs in again, with plenty of time to get there.
		-- Leaves after the morning sign-ins, so none of them is too close.
		local leave = rng.int(DAY_FROM + 150, DAY_FROM + 300)
		row(rows, person, leave)
		row(rows, person, leave + rng.int(Logs.FAR_MINUTES + 60, Logs.FAR_MINUTES + 240), pick(rng, FAR))
	elseif kind == "Typo" then
		-- One or two slips, then in.
		local start = rng.int(DAY_FROM + 100, DAY_TO - 60)
		local misses = rng.int(1, 2)
		for index = 1, misses do
			row(rows, person, start + index - 1, nil, nil, "FAIL")
		end
		row(rows, person, start + misses + rng.int(0, 1))
	elseif kind == "Sprayed" then
		-- Someone tried hard and never got in. The account is still safe.
		local start = rng.int(DAY_TO + 30, NIGHT_TO - 30)
		local misses = rng.int(Logs.BURST, Logs.BURST + 1)
		for index = 1, misses do
			row(rows, person, start + (index - 1) * rng.int(1, 2), pick(rng, NEAR), "??", "FAIL")
		end
	elseif kind == "Laptop" then
		-- A new laptop in the day. No admin change.
		row(rows, person, rng.int(DAY_FROM + 300, DAY_TO), nil, newDevice(rng))
	elseif kind == "Promoted" then
		-- Given admin in the day, on the usual device.
		local when = rng.int(DAY_FROM + 200, DAY_TO)
		row(rows, person, when)
		row(rows, person, when + rng.int(2, 10), nil, nil, "ADMIN+")
	elseif kind == "Nightshift" then
		-- Works nights. Signs in at odd hours on the usual device.
		everyday(rng, rows, person, 2, NIGHT_FROM, NIGHT_TO)
	elseif kind == "NightLaptop" then
		-- A new device at night, but no admin change after it.
		row(rows, person, rng.int(NIGHT_FROM, NIGHT_TO), nil, newDevice(rng))
	elseif kind == "NightAdmin" then
		-- Admin at night, on the usual device.
		local when = rng.int(NIGHT_FROM, NIGHT_TO - 20)
		row(rows, person, when)
		row(rows, person, when + rng.int(2, 10), nil, nil, "ADMIN+")
	end
end

local function steal(rng: Rng, rows: { Row }, person: Person, pattern: Pattern)
	if pattern == "Travel" then
		-- Signed in at home, then somewhere far away minutes later.
		local first = rng.int(DAY_FROM + 200, NIGHT_TO - 120)
		row(rows, person, first)
		local device = if rng.next() < 0.5 then person.device else newDevice(rng)
		row(rows, person, first + rng.int(15, 90), pick(rng, FAR), device)
	elseif pattern == "Burst" then
		local start = rng.int(DAY_TO, NIGHT_TO - 30)
		local place = pick(rng, NEAR)
		local device = newDevice(rng)
		local misses = rng.int(Logs.BURST, Logs.BURST + 1)
		local now = start
		for _ = 1, misses do
			row(rows, person, now, place, device, "FAIL")
			now += rng.int(0, 2)
		end
		row(rows, person, now + rng.int(1, 3), place, device, "OK")
	else
		local when = rng.int(NIGHT_FROM, NIGHT_TO - 40)
		local device = newDevice(rng)
		row(rows, person, when, nil, device)
		row(rows, person, when + rng.int(2, Logs.ADMIN_GAP - 5), nil, device, "ADMIN+")
	end
end

-- Marks the first use of each device by each account, after the account's
-- first sign-in.
local function markNew(rows: { Row })
	local seen: { [string]: { [string]: boolean } } = {}
	for _, each in rows do
		local mine = seen[each.account]
		if not mine then
			mine = {}
			seen[each.account] = mine
			mine[each.device] = true
		elseif not mine[each.device] and each.device ~= "??" then
			each.new = true
			mine[each.device] = true
		end
	end
end

function Logs.generate(seed: number, level: number): Puzzle
	local rng = newRng(seed)
	local tier = math.clamp(math.floor(level), 1, 5)
	table.clear(devicesUsed)
	devicesUsed["??"] = true

	local names = table.clone(NAMES)
	shuffle(rng, names)
	local count = Logs.ACCOUNTS[tier]
	local people: { Person } = {}
	for index = 1, count do
		table.insert(people, { name = names[index], home = pick(rng, NEAR), device = newDevice(rng) })
	end

	local patterns: { Pattern } = if tier <= 1 then { "Travel", "Burst" } else { "Travel", "Burst", "Device" }
	local pattern = pick(rng, patterns)
	local stolenIndex = rng.int(1, count)

	-- Decoys for the others. From level 3 one always looks like the real tell.
	local kinds = table.clone(DECOYS[tier])
	shuffle(rng, kinds)
	if tier >= 3 then
		local close = pick(rng, CLOSE[pattern])
		local index = table.find(kinds, close)
		if index then
			table.remove(kinds, index)
		end
		table.insert(kinds, 1, close)
	end
	local decoys = math.min(count - 1, tier)

	local rows: { Row } = {}
	local given = 0
	for index, person in people do
		-- Every account signs in a few times first, so its device is known.
		everyday(rng, rows, person, rng.int(2, if tier >= 5 then 3 else 2), 0, DAY_FROM + 120)
		if index == stolenIndex then
			steal(rng, rows, person, pattern)
		elseif given < decoys then
			given += 1
			decoy(rng, rows, person, kinds[(given - 1) % #kinds + 1])
		else
			everyday(rng, rows, person, 1, DAY_FROM + 200, DAY_TO)
		end
	end

	table.sort(rows, function(a: Row, b: Row): boolean
		local x, y = Logs.order(a.time), Logs.order(b.time)
		if x ~= y then
			return x < y
		end
		if a.account ~= b.account then
			return a.account < b.account
		end
		-- A failure before the success that ends it.
		return a.result == "FAIL" and b.result ~= "FAIL"
	end)
	markNew(rows)

	local accounts: { string } = {}
	for _, person in people do
		table.insert(accounts, person.name)
	end
	table.sort(accounts)
	return { rows = rows, accounts = accounts, stolen = people[stolenIndex].name, pattern = pattern }
end

-- The rows of one account, oldest first.
function Logs.rowsOf(puzzle: Puzzle, account: string): { Row }
	local mine: { Row } = {}
	for _, each in puzzle.rows do
		if each.account == account then
			table.insert(mine, each)
		end
	end
	return mine
end

local function gap(a: Row, b: Row): number
	return math.abs(Logs.order(b.time) - Logs.order(a.time))
end

-- Which pattern this account shows, worked out from the rows alone. Nil if none.
function Logs.patternOf(puzzle: Puzzle, account: string): Pattern?
	local mine = Logs.rowsOf(puzzle, account)

	-- Travel: two good sign-ins, one of them far, too close together.
	for i = 1, #mine do
		for j = i + 1, #mine do
			local a, b = mine[i], mine[j]
			if a.result ~= "FAIL" and b.result ~= "FAIL" and a.place ~= b.place then
				if (Logs.isFar(a.place) or Logs.isFar(b.place)) and gap(a, b) < Logs.FAR_MINUTES then
					return "Travel"
				end
			end
		end
	end

	-- Burst: failures in a row, close together, then a success soon after.
	local run = 0
	for index, each in mine do
		if each.result == "FAIL" then
			if run > 0 and gap(mine[index - 1], each) > Logs.BURST_GAP then
				run = 0
			end
			run += 1
		else
			if run >= Logs.BURST and gap(mine[index - 1], each) <= Logs.BURST_GAP then
				return "Burst"
			end
			run = 0
		end
	end

	-- Device: a new device at night, then admin soon after.
	for index, each in mine do
		if each.new and Logs.isNight(each.time) then
			for later = index + 1, #mine do
				local after = mine[later]
				if gap(each, after) > Logs.ADMIN_GAP then
					break
				end
				if after.result == "ADMIN+" then
					return "Device"
				end
			end
		end
	end
	return nil
end

-- Every account that shows a pattern. A fair puzzle has exactly one.
function Logs.suspects(puzzle: Puzzle): { string }
	local found: { string } = {}
	for _, account in puzzle.accounts do
		if Logs.patternOf(puzzle, account) then
			table.insert(found, account)
		end
	end
	return found
end

-- True when locking this account is right.
function Logs.judge(puzzle: Puzzle, account: string): boolean
	return account == puzzle.stolen
end

return Logs
