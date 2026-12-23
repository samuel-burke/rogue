--!strict
-- The puzzle behind STOLEN LOGIN. Each account's day is one short row of
-- icons on a shared clock, from 06:00 to 06:00 the next morning. One account
-- has been taken, and it shows one of three patterns:
--   Travel: a sign-in at the base, then minutes later one from far away.
--   Burst: a run of wrong passwords, then one that gets in.
--   Device: a device the account has never used, at night, then admin rights.
-- Events minutes apart sit side by side in one group, so the picture shows the
-- pattern. The other accounts show half of a pattern at most.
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

export type Kind = "Ok" | "Fail" | "Admin"
export type Pattern = "Travel" | "Burst" | "Device"

export type Event = {
	-- Minutes after midnight, 0 to 1439.
	time: number,
	-- Where it sits on the row, 0 to SLOTS - 1. Each slot is two hours of the
	-- day, and a group takes one slot per event.
	slot: number,
	kind: Kind,
	far: boolean, -- signed in from far away
	new: boolean, -- on a device this account has never used
}

export type Account = { name: string, events: { Event } }

-- Events side by side on the row, minutes apart. Indexes into the events.
export type Group = { first: number, last: number, minutes: number }

export type Puzzle = {
	accounts: { Account }, -- sorted by name
	stolen: string,
	pattern: Pattern,
	-- What to look for, shown at the gentle levels only.
	hint: string?,
	level: number,
}

local Logs = {}

Logs.ACCOUNTS = { 3, 4, 4, 5, 5 } -- by level
Logs.SLOTS = 12
Logs.SLOT_MINUTES = 120
Logs.NIGHT_SLOT = 9 -- slots from here on are 00:00 to 05:59
Logs.LOG_START = 360 -- 06:00
Logs.FAR_MINUTES = 360 -- far away is six hours of travel from the base
Logs.BURST = 3 -- wrong passwords in a row that count as an attack
Logs.BURST_GAP = 10 -- minutes between those, and to the sign-in after
Logs.ADMIN_GAP = 30 -- minutes from the new device to the admin change
Logs.GROUP_MINUTES = 60 -- the longest a group can span
Logs.HINT_UNTIL = 2 -- the hint shows up to this level

Logs.HINTS = {
	Travel = "LOOK FOR: A FAR PIN MINUTES AFTER A TICK",
	Burst = "LOOK FOR: 3 OR MORE RED X, THEN A TICK",
	Device = "LOOK FOR: A NEW DEVICE AT NIGHT, THEN A CROWN",
} :: { [Pattern]: string }

type Shape = {
	patterns: { Pattern },
	close: number, -- accounts that show half of the real pattern
	other: number, -- accounts that show half of another pattern
	extra: number, -- more everyday sign-ins on the plain accounts
}
local LEVELS: { Shape } = {
	{ patterns = { "Travel", "Burst" }, close = 1, other = 0, extra = 0 },
	{ patterns = { "Travel", "Burst", "Device" }, close = 1, other = 1, extra = 0 },
	{ patterns = { "Travel", "Burst", "Device" }, close = 2, other = 1, extra = 0 },
	{ patterns = { "Travel", "Burst", "Device" }, close = 2, other = 2, extra = 0 },
	{ patterns = { "Travel", "Burst", "Device" }, close = 2, other = 2, extra = 1 },
}

-- The half patterns that look most like each real one. The gentle levels use
-- only the first.
Logs.CLOSE = {
	Travel = { "Trip", "Away" },
	Burst = { "Typo", "Sprayed" },
	Device = { "NightNew", "NightAdmin", "DayNew" },
} :: { [Pattern]: { string } }

local NAMES = { "avance", "bkort", "cdune", "dmarr", "eholt", "fwren", "gpike", "hstarn", "ilund", "jtorv", "kmose", "lpratt" }

local DAY_LAST = Logs.NIGHT_SLOT - 1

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

function Logs.isNight(time: number): boolean
	return time < Logs.LOG_START
end

-- "09:05"
function Logs.clock(time: number): string
	return string.format("%02d:%02d", time // 60, time % 60)
end

-- The clock time a slot starts at.
function Logs.slotTime(slot: number): number
	return (Logs.LOG_START + slot * Logs.SLOT_MINUTES) % 1440
end

-- One account's row while it is built.
type Lane = { used: { [number]: boolean }, events: { Event } }

-- A part of a group: what happens, and how many minutes after the part before.
type Part = { kind: Kind, far: boolean?, new: boolean?, gap: { number }? }

-- A start slot where `length` events fit inside low to high, with a free slot
-- on each side so groups never touch. Nil if there is no room.
local function reserve(rng: Rng, lane: Lane, length: number, low: number, high: number): number?
	local options: { number } = {}
	for start = low, high - length + 1 do
		local free = true
		for slot = start - 1, start + length do
			if lane.used[slot] then
				free = false
				break
			end
		end
		if free then
			table.insert(options, start)
		end
	end
	if #options == 0 then
		return nil
	end
	return options[rng.int(1, #options)]
end

-- Puts a group on the row, one slot per part. True if it fitted.
local function group(rng: Rng, lane: Lane, parts: { Part }, low: number, high: number): boolean
	local start = reserve(rng, lane, #parts, low, high)
	if not start then
		return false
	end
	local order = Logs.order(Logs.slotTime(start)) + rng.int(5, 55)
	for index, part in parts do
		if index > 1 then
			local gap = part.gap or { 1, 3 }
			order += rng.int(gap[1], gap[2])
		end
		lane.used[start + index - 1] = true
		table.insert(lane.events, {
			time = (order + Logs.LOG_START) % 1440,
			slot = start + index - 1,
			kind = part.kind,
			far = part.far == true,
			new = part.new == true,
		})
	end
	return true
end

local TICK: Part = { kind = "Ok" }

-- Everyday sign-ins at the base, each on its own.
local function ticks(rng: Rng, lane: Lane, count: number, low: number, high: number)
	for _ = 1, count do
		group(rng, lane, { TICK }, low, high)
	end
end

local function fails(count: number, last: Part?): { Part }
	local parts: { Part } = {}
	for _ = 1, count do
		table.insert(parts, { kind = "Fail" })
	end
	if last then
		table.insert(parts, last)
	end
	return parts
end

-- Builds one account's day. `story` is a pattern, a half pattern or "Plain".
-- The group that matters goes on first, so it always finds room. At the gentle
-- levels a typo is a single slip, so it is easy to tell from a run.
local function tell(rng: Rng, lane: Lane, story: string, extra: number, gentle: boolean)
	local night, last = Logs.NIGHT_SLOT, Logs.SLOTS - 1
	if story == "Travel" then
		-- In at the base, then from far away minutes later.
		group(rng, lane, { TICK, { kind = "Ok", far = true, gap = { 5, 40 } } }, 1, DAY_LAST)
		ticks(rng, lane, 1, 0, DAY_LAST)
	elseif story == "Burst" then
		local misses = rng.int(Logs.BURST, Logs.BURST + 1)
		group(rng, lane, fails(misses, { kind = "Ok", gap = { 1, 4 } }), 0, DAY_LAST)
		ticks(rng, lane, 1, 0, DAY_LAST)
	elseif story == "Device" then
		group(rng, lane, { { kind = "Ok", new = true }, { kind = "Admin", gap = { 3, 25 } } }, night, last)
		ticks(rng, lane, rng.int(1, 2), 0, DAY_LAST)
	elseif story == "Trip" then
		-- Leaves in the morning and signs in far away that evening: time enough.
		ticks(rng, lane, 1, 0, 1)
		group(rng, lane, { { kind = "Ok", far = true } }, 5, DAY_LAST)
	elseif story == "Away" then
		-- Already far away, and signs in twice there.
		ticks(rng, lane, 1, 0, 1)
		group(rng, lane, { { kind = "Ok", far = true }, { kind = "Ok", far = true, gap = { 5, 40 } } }, 5, DAY_LAST)
	elseif story == "Typo" then
		-- One or two slips, then in. Not enough to be an attack.
		local misses = if gentle then 1 else rng.int(1, Logs.BURST - 1)
		group(rng, lane, fails(misses, { kind = "Ok", gap = { 1, 3 } }), 0, DAY_LAST)
		ticks(rng, lane, 1, 0, DAY_LAST)
	elseif story == "Sprayed" then
		-- Someone tried hard and never got in. The account is still safe.
		if rng.next() < 0.5 then
			group(rng, lane, fails(Logs.BURST), night, last)
		else
			group(rng, lane, fails(Logs.BURST + rng.int(0, 1)), 0, DAY_LAST)
		end
		ticks(rng, lane, 1, 0, DAY_LAST)
	elseif story == "NightNew" then
		-- A new device at night, and nothing after it.
		group(rng, lane, { { kind = "Ok", new = true } }, night, last)
		ticks(rng, lane, rng.int(1, 2), 0, DAY_LAST)
	elseif story == "NightAdmin" then
		-- Admin at night, on a device it always uses.
		group(rng, lane, { TICK, { kind = "Admin", gap = { 3, 25 } } }, night, last)
		ticks(rng, lane, 1, 0, DAY_LAST)
	elseif story == "DayNew" then
		-- A new laptop and admin rights in the day: a promotion.
		group(rng, lane, { { kind = "Ok", new = true }, { kind = "Admin", gap = { 3, 25 } } }, 1, DAY_LAST)
		ticks(rng, lane, 1, 0, DAY_LAST)
	elseif story == "NightOwl" then
		-- Works late. One sign-in at night on the usual device.
		group(rng, lane, { TICK }, night, last)
		ticks(rng, lane, 1, 0, DAY_LAST)
	else
		ticks(rng, lane, 2 + extra, 0, DAY_LAST)
	end
end

function Logs.generate(seed: number, level: number): Puzzle
	local rng = newRng(seed)
	local tier = math.clamp(math.floor(level), 1, 5)
	local shape = LEVELS[tier]

	local names = table.clone(NAMES)
	shuffle(rng, names)
	local count = Logs.ACCOUNTS[tier]
	local pattern = shape.patterns[rng.int(1, #shape.patterns)]

	-- The stories: the real one, then the half patterns, then plain days.
	local stories: { string } = { pattern }
	local close = table.clone(Logs.CLOSE[pattern])
	if tier <= Logs.HINT_UNTIL then
		close = { close[1] }
	end
	shuffle(rng, close)
	for index = 1, shape.close do
		table.insert(stories, close[(index - 1) % #close + 1])
	end
	local others: { string } = { "NightOwl" }
	for other, kinds in Logs.CLOSE do
		if other ~= pattern then
			for _, kind in kinds do
				table.insert(others, kind)
			end
		end
	end
	table.sort(others)
	shuffle(rng, others)
	for index = 1, shape.other do
		table.insert(stories, others[index])
	end
	while #stories < count do
		table.insert(stories, "Plain")
	end
	shuffle(rng, stories)

	local accounts: { Account } = {}
	local stolen = ""
	for index = 1, count do
		local lane: Lane = { used = {}, events = {} }
		tell(rng, lane, stories[index], shape.extra, tier <= Logs.HINT_UNTIL)
		table.sort(lane.events, function(a: Event, b: Event): boolean
			return a.slot < b.slot
		end)
		table.insert(accounts, { name = names[index], events = lane.events })
		if stories[index] == pattern then
			stolen = names[index]
		end
	end
	table.sort(accounts, function(a: Account, b: Account): boolean
		return a.name < b.name
	end)

	return {
		accounts = accounts,
		stolen = stolen,
		pattern = pattern,
		hint = if tier <= Logs.HINT_UNTIL then Logs.HINTS[pattern] else nil,
		level = tier,
	}
end

function Logs.find(puzzle: Puzzle, name: string): Account?
	for _, account in puzzle.accounts do
		if account.name == name then
			return account
		end
	end
	return nil
end

local function gap(a: Event, b: Event): number
	return math.abs(Logs.order(b.time) - Logs.order(a.time))
end

-- The events drawn side by side: neighbouring slots, minutes apart.
function Logs.groups(account: Account): { Group }
	local list: { Group } = {}
	local events = account.events
	for index, each in events do
		local current = list[#list]
		if current and events[index - 1].slot + 1 == each.slot and gap(events[current.first], each) <= Logs.GROUP_MINUTES then
			current.last = index
			current.minutes = gap(events[current.first], each)
		else
			table.insert(list, { first = index, last = index, minutes = 0 })
		end
	end
	return list
end

-- Which pattern this account shows, worked out from its events alone. Nil if
-- none.
function Logs.patternOf(account: Account): Pattern?
	local events = account.events

	-- Travel: two good sign-ins, one far and one not, too close together.
	for i = 1, #events do
		for j = i + 1, #events do
			local a, b = events[i], events[j]
			if a.kind == "Ok" and b.kind == "Ok" and a.far ~= b.far and gap(a, b) < Logs.FAR_MINUTES then
				return "Travel"
			end
		end
	end

	-- Burst: wrong passwords in a row, close together, then a sign-in soon after.
	local run = 0
	for index, each in events do
		if each.kind == "Fail" then
			if run > 0 and gap(events[index - 1], each) > Logs.BURST_GAP then
				run = 0
			end
			run += 1
		else
			if each.kind == "Ok" and run >= Logs.BURST and gap(events[index - 1], each) <= Logs.BURST_GAP then
				return "Burst"
			end
			run = 0
		end
	end

	-- Device: a new device at night, then admin soon after.
	for index, each in events do
		if each.new and Logs.isNight(each.time) then
			for later = index + 1, #events do
				local after = events[later]
				if gap(each, after) > Logs.ADMIN_GAP then
					break
				end
				if after.kind == "Admin" then
					return "Device"
				end
			end
		end
	end
	return nil
end

-- A few words on why an account with no pattern is safe, for a wrong lock.
function Logs.reason(account: Account): string
	local far, misses, run, longest = 0, 0, 0, 0
	local newNight, newDay, admin, lateOk = false, false, false, false
	for _, each in account.events do
		if each.kind == "Fail" then
			misses += 1
			run += 1
			longest = math.max(longest, run)
		else
			run = 0
		end
		if each.kind == "Ok" then
			if each.far then
				far += 1
			end
			if each.new and Logs.isNight(each.time) then
				newNight = true
			elseif each.new then
				newDay = true
			elseif Logs.isNight(each.time) then
				lateOk = true
			end
		elseif each.kind == "Admin" then
			admin = true
		end
	end
	if far >= 2 then
		return "BOTH PINS FAR: ALREADY AWAY"
	elseif far == 1 then
		return "FAR PIN HOURS LATER: A TRIP"
	elseif misses > 0 and longest < Logs.BURST then
		return "JUST A TYPO, THEN IN"
	elseif misses > 0 then
		return "THE X RUN NEVER GOT IN"
	elseif newNight then
		return "NEW DEVICE, BUT NO CROWN"
	elseif newDay then
		return "A NEW LAPTOP IN THE DAY"
	elseif admin then
		return "CROWN ON A KNOWN DEVICE"
	elseif lateOk then
		return "JUST WORKING LATE"
	end
	return "NOTHING ODD HERE"
end

-- Every account that shows a pattern. A fair puzzle has exactly one.
function Logs.suspects(puzzle: Puzzle): { string }
	local found: { string } = {}
	for _, account in puzzle.accounts do
		if Logs.patternOf(account) then
			table.insert(found, account.name)
		end
	end
	return found
end

-- True when locking this account is right.
function Logs.judge(puzzle: Puzzle, name: string): boolean
	return name == puzzle.stolen
end

return Logs
