--!strict
-- Makes one mystery. Its clues are split over all five stations, so no single
-- screen gives the answer. Which station holds which clue changes every time.
--
-- Every wrong choice at the table is what you get by skipping one check.

export type Screen = { title: string, note: string, headers: { string }, rows: { { string } } }
export type Case = {
	-- The station where the attack showed itself.
	station: string,
	brief: string,
	screens: { [string]: Screen },
	answer: string,
	choices: { string },
	-- Shown only after the round.
	solution: string,
}

type Puzzle = {
	brief: string,
	-- The first screen goes to the station that was hit.
	screens: { Screen },
	answer: string,
	choices: { string },
	solution: string,
}

local STAFF = { "j.ortiz", "m.chen", "s.patel", "r.lewis", "k.brooks", "a.novak", "d.reyes", "t.okafor" }
local RELAYS = { "ASH", "BIRCH", "CEDAR", "ELM", "FIR", "HAZEL", "LARCH", "MAPLE", "OAK", "PINE" }
local WORDS = { "ANCHOR", "BEACON", "COPPER", "DRIFT", "EMBER", "FALCON", "GRANITE" }

local Case = {}

local function shuffled<T>(random: Random, list: { T }): { T }
	local copy = table.clone(list)
	random:Shuffle(copy)
	return copy
end

local function clock(minute: number): string
	return string.format("%02d:%02d", 2 + minute // 60, minute % 60)
end

-- Gives different values each time it is called.
local function maker(random: Random, prefix: string, low: number, high: number): () -> string
	local used: { [number]: boolean } = {}
	return function()
		local n
		repeat
			n = random:NextInteger(low, high)
		until not used[n]
		used[n] = true
		return prefix .. n
	end
end

local function byFirstColumn(a: { string }, b: { string }): boolean
	return a[1] < b[1]
end

-- THE STOLEN KEY. One order was never approved. Three people hold that key.
-- Two of them were somewhere else at that minute. The third did it.
local function stolenKey(random: Random): Puzzle
	local staff = shuffled(random, STAFF)
	local thief, inRoom, atMeal = staff[1], staff[2], staff[3]
	local minute = random:NextInteger(22, 40)
	local nextKey = maker(random, "K-", 2, 19)
	local key = nextKey()

	local orders = { { clock(minute), key, "Open valve " .. random:NextInteger(1, 9), "NO RECORD" } }
	local register = { { key, thief, inRoom, atMeal } }
	random:Shuffle(register[1])
	-- Shuffling moved the key too, so put it back in front.
	table.remove(register[1], table.find(register[1], key) :: number)
	table.insert(register[1], 1, key)
	local jobs = shuffled(random, { "Close valve 3", "Start pump 2", "Read meters", "Dim lights", "Open gate 4" })
	for index = 1, 4 do
		local other = nextKey()
		local holders = shuffled(random, STAFF)
		table.insert(register, { other, holders[1], holders[2], holders[3] })
		local at = minute + random:NextInteger(2, 6) * (if index <= 2 then -index else index - 2)
		table.insert(orders, { clock(at), other, jobs[index], "APPROVED" })
	end
	table.sort(orders, byFirstColumn)
	table.sort(register, byFirstColumn)

	local rooms = shuffled(random, { "Vault", "Roof", "Fuel store", "Garage", "Archive", "Stairwell" })
	local doors = {
		{ clock(minute - random:NextInteger(4, 9)), inRoom, rooms[1], clock(minute + random:NextInteger(3, 8)) },
		-- The thief left just in time, which only shows if you read the minute.
		{ clock(minute - random:NextInteger(8, 12)), thief, rooms[2], clock(minute - random:NextInteger(1, 3)) },
		{ clock(minute + random:NextInteger(2, 4)), atMeal, rooms[3], clock(minute + random:NextInteger(9, 14)) },
	}
	for index = 4, 6 do
		local start = minute + random:NextInteger(-14, 6)
		table.insert(doors, { clock(start), staff[index], rooms[index], clock(start + random:NextInteger(3, 12)) })
	end
	table.sort(doors, byFirstColumn)

	local meals = {
		{ clock(minute - random:NextInteger(3, 8)), atMeal, "Soup", clock(minute + random:NextInteger(3, 9)) },
		{ clock(minute + random:NextInteger(1, 3)), thief, "Coffee", clock(minute + random:NextInteger(8, 12)) },
		{ clock(minute - random:NextInteger(16, 20)), inRoom, "Toast", clock(minute - random:NextInteger(11, 13)) },
	}
	for index = 7, 8 do
		local start = minute + random:NextInteger(-12, 4)
		table.insert(meals, { clock(start), staff[index], "Rice", clock(start + random:NextInteger(5, 10)) })
	end
	table.sort(meals, byFirstColumn)

	local nextTerminal = maker(random, "T-", 210, 989)
	local terminalOf: { [string]: string } = {}
	local desks = {}
	for index = 1, 7 do
		terminalOf[staff[index]] = nextTerminal()
		table.insert(desks, { "", staff[index], terminalOf[staff[index]], "" })
	end
	random:Shuffle(desks)
	for index, row in desks do
		row[1] = "D" .. index
		row[4] = "Floor " .. random:NextInteger(1, 3)
	end

	return {
		brief = "Somebody used a key they had no right to use. Block their terminal.",
		screens = {
			{ title = "ORDERS SENT", note = "Every order needs a key and an approval.", headers = { "TIME", "KEY", "ORDER", "APPROVAL" }, rows = orders },
			{ title = "KEY REGISTER", note = "Keys are shared. We never fixed that.", headers = { "KEY", "HOLDER", "HOLDER", "HOLDER" }, rows = register },
			{ title = "DOOR LOG", note = "No terminals behind any of these doors.", headers = { "IN", "PERSON", "ROOM", "OUT" }, rows = doors },
			{ title = "KITCHEN LOG", note = "Phones and laptops stay outside the kitchen.", headers = { "SAT", "PERSON", "MEAL", "LEFT" }, rows = meals },
			{ title = "DESK LIST", note = "One terminal each. Nobody shares.", headers = { "DESK", "PERSON", "TERMINAL", "WHERE" }, rows = desks },
		},
		answer = terminalOf[thief],
		choices = {
			terminalOf[thief], terminalOf[inRoom], terminalOf[atMeal],
			terminalOf[staff[4]], terminalOf[staff[5]], terminalOf[staff[6]],
		},
		solution = `Key {key} was used at {clock(minute)}. {inRoom} was in the {rooms[1]} and {atMeal} was eating. That leaves {thief}.`,
	}
end

-- THE LONG WAY IN. The attack hopped between relays. Follow its size back in
-- time, one log at a time, until nothing sent it: that is where it started.
local function longWayIn(random: Random): Puzzle
	local relays = shuffled(random, RELAYS)
	local chain = { relays[1], relays[2], relays[3], relays[4] }
	local size = random:NextInteger(220, 880)
	local function otherSize(): string
		local n
		repeat
			n = random:NextInteger(200, 900)
		until n ~= size
		return n .. " KB"
	end
	local sizeText = size .. " KB"

	-- times[i] is when chain[i] sent it to chain[i + 1].
	local times = { random:NextInteger(4, 9), 0, 0 }
	times[2] = times[1] + random:NextInteger(4, 8)
	times[3] = times[2] + random:NextInteger(4, 8)
	local strike = times[3] + random:NextInteger(2, 4)

	local logs: { { { string } } } = {}
	for hop = 1, 3 do
		local from, to = chain[hop], chain[hop + 1]
		local rows = {
			{ clock(times[hop]), from, to, sizeText },
			-- Right size, but it got there after it had already moved on.
			{ clock(times[hop] + random:NextInteger(12, 20)), relays[4 + hop], to, sizeText },
			-- Right time and place, wrong size.
			{ clock(times[hop] - random:NextInteger(1, 3)), relays[7 + hop], to, otherSize() },
		}
		if hop == 1 then
			-- Something reached the start as well, but only later.
			table.insert(rows, { clock(times[1] + random:NextInteger(3, 9)), relays[8], from, sizeText })
		end
		while #rows < 6 do
			local a, b = random:NextInteger(1, 10), random:NextInteger(1, 10)
			if a ~= b then
				table.insert(rows, { clock(random:NextInteger(2, 45)), relays[a], relays[b], otherSize() })
			end
		end
		table.sort(rows, byFirstColumn)
		logs[hop] = rows
	end

	local events = { { clock(strike), chain[4], "Shut off by file", sizeText } }
	for index = 5, 8 do
		table.insert(events, { clock(random:NextInteger(2, 45)), relays[index], "Normal update", otherSize() })
	end
	table.sort(events, byFirstColumn)

	local nextAddress = maker(random, "10.6.3.", 10, 99)
	local addressOf: { [string]: string } = {}
	local book = {}
	for index = 1, 7 do
		addressOf[relays[index]] = nextAddress()
		table.insert(book, { "", relays[index], addressOf[relays[index]], "Active" })
	end
	random:Shuffle(book)
	for index, row in book do
		row[1] = "#" .. index
	end

	local logHeaders = { "TIME", "FROM", "TO", "SIZE" }
	return {
		brief = "The attack did not start where it hit. Block the place it started.",
		screens = {
			{ title = "RELAY EVENTS", note = "A copied file never changes size.", headers = { "TIME", "RELAY", "EVENT", "FILE" }, rows = events },
			{ title = "NORTH TRAFFIC", note = "This log only covers part of the network.", headers = logHeaders, rows = logs[3] },
			{ title = "HARBOR TRAFFIC", note = "This log only covers part of the network.", headers = logHeaders, rows = logs[2] },
			{ title = "WEST TRAFFIC", note = "This log only covers part of the network.", headers = logHeaders, rows = logs[1] },
			{ title = "RELAY ADDRESSES", note = "Nothing can send a file before it has it.", headers = { "NO.", "RELAY", "ADDRESS", "STATE" }, rows = book },
		},
		answer = addressOf[chain[1]],
		choices = {
			addressOf[chain[1]], addressOf[chain[2]], addressOf[chain[3]],
			addressOf[relays[5]], addressOf[relays[6]], addressOf[relays[7]],
		},
		solution = `The {sizeText} file went {chain[1]}, {chain[2]}, {chain[3]}, {chain[4]}. Nothing sent it to {chain[1]} first.`,
	}
end

-- A NOTE TO ITSELF. EON sent a coded message. Three code books are in use,
-- and only the duty sheet shows which one was live at that minute.
local function noteToItself(random: Random): Puzzle
	local names = shuffled(random, { "RED", "BLUE", "GOLD" })
	local minute = random:NextInteger(24, 40)
	local message = shuffled(random, WORDS)

	local books: { { [string]: number } } = {}
	local pages: { { { string } } } = {}
	local function decode(book: { [string]: number }): string
		return `{book[message[1]]}{book[message[2]]}-{book[message[3]]}{book[message[4]]}`
	end
	local seen: { [string]: boolean } = {}
	for index = 1, 3 do
		repeat
			local digits = shuffled(random, { 1, 2, 3, 4, 5, 6, 7, 8, 9 })
			books[index] = {}
			for w, word in WORDS do
				books[index][word] = digits[w]
			end
		until not seen[decode(books[index])]
		seen[decode(books[index])] = true
		pages[index] = {}
		for _, word in shuffled(random, WORDS) do
			table.insert(pages[index], { "", word, tostring(books[index][word]), "" })
		end
		for row, page in pages[index] do
			page[1] = "P" .. row
		end
	end
	local answer = decode(books[1])

	-- Wrong codes that come from reading the message in the wrong order.
	local live = books[1]
	local mistakes = {
		`{live[message[2]]}{live[message[1]]}-{live[message[3]]}{live[message[4]]}`,
		`{live[message[1]]}{live[message[2]]}-{live[message[4]]}{live[message[3]]}`,
		`{live[message[3]]}{live[message[4]]}-{live[message[1]]}{live[message[2]]}`,
	}
	local choices = { answer, decode(books[2]), decode(books[3]) }
	for _, code in mistakes do
		if not seen[code] then
			seen[code] = true
			table.insert(choices, code)
		end
	end

	-- The words are listed by when they arrived, not by their place.
	local parts = {}
	for place = 1, 4 do
		table.insert(parts, { "", message[place], `Part {place} of 4`, "EON" })
	end
	random:Shuffle(parts)
	for index, row in parts do
		row[1] = clock(minute - 1 + index // 4)
	end

	local turn = minute - random:NextInteger(3, 6)
	local after = minute + random:NextInteger(3, 6)
	local duty = {
		{ clock(turn - 15), names[2], "Night team", clock(turn) },
		{ clock(turn), names[1], "Relief team", clock(after) },
		{ clock(after), names[3], "Day team", clock(after + 15) },
	}

	local pageHeaders = { "PAGE", "WORD", "DIGIT", "" }
	return {
		brief = "EON sent itself a message. It names the line to cut. Block that line.",
		screens = {
			{ title = "CAUGHT MESSAGE", note = "Radio parts do not always arrive in order.", headers = { "TIME", "WORD", "PLACE", "SENDER" }, rows = parts },
			{ title = `{names[1]} CODE BOOK`, note = "Lines are two digits, a dash, two digits.", headers = pageHeaders, rows = pages[1] },
			{ title = `{names[2]} CODE BOOK`, note = "Lines are two digits, a dash, two digits.", headers = pageHeaders, rows = pages[2] },
			{ title = `{names[3]} CODE BOOK`, note = "Lines are two digits, a dash, two digits.", headers = pageHeaders, rows = pages[3] },
			{ title = "DUTY SHEET", note = "Old books go back in the safe.", headers = { "FROM", "BOOK", "TEAM", "UNTIL" }, rows = duty },
		},
		answer = answer,
		choices = choices,
		solution = `The {names[1]} book was live at that time. {message[1]}, {message[2]}, {message[3]}, {message[4]} is {answer}.`,
	}
end

-- THE COPIED BADGE. One badge was at two doors too close together in time.
-- The door clocks disagree, and a cart makes a short trip fair.
local function copiedBadge(random: Random): Puzzle
	local staff = shuffled(random, STAFF)
	local doors = shuffled(random, { "LAB", "GYM", "BANK", "POOL", "HALL", "DOCK" })
	table.remove(doors)
	local west = { doors[1], doors[2] }
	local pairsList: { { string } } = {}
	for _, w in west do
		for index = 3, 5 do
			table.insert(pairsList, { w, doors[index] })
		end
	end

	type Trip = { from: string, to: string, took: number, walk: number, start: number }
	-- Who each trip is: the copy, three people who only look like it, and two
	-- who are plainly fine.
	local roles = { "copy", "clock", "cart", "short", "fine", "fine" }
	local offset: { [string]: number } = {}
	local walk: { [{ string }]: number } = {}
	local trips: { Trip } = {}
	local fits: boolean
	repeat
		fits = true
		table.clear(trips)
		for _, door in doors do
			offset[door] = random:NextInteger(-4, 4)
		end
		local near = pairsList[random:NextInteger(1, #pairsList)]
		local far = {}
		for _, pair in pairsList do
			walk[pair] = if pair == near then 3 else random:NextInteger(7, 10)
			if pair ~= near then
				table.insert(far, pair)
			end
		end
		for _, role in roles do
			local pair = if role == "short" then near else far[random:NextInteger(1, #far)]
			local minutes = walk[pair]
			local from, to = pair[1], pair[2]
			if random:NextNumber() < 0.5 then
				from, to = to, from
			end
			local took = if role == "copy"
				then random:NextInteger(4, minutes - 2)
				elseif role == "cart" then random:NextInteger(2, minutes - 3)
				elseif role == "clock" then minutes + random:NextInteger(0, 1)
				elseif role == "short" then 3
				else minutes + random:NextInteger(0, 4)
			-- What the trip looks like to somebody who trusts the door clocks.
			local seems = took + offset[to] - offset[from]
			if seems < 1 then
				fits = false
			elseif role == "clock" then
				fits = fits and seems <= minutes - 2
			elseif role ~= "cart" then
				fits = fits and seems >= minutes
			end
			table.insert(trips, { from = from, to = to, took = took, walk = minutes, start = random:NextInteger(20, 40) })
		end
	until fits

	local nextBadge = maker(random, "B-", 11, 89)
	local badges = {}
	local westRows, eastRows, carts = {}, {}, {}
	local function swipe(door: string, minute: number, index: number)
		local rows = if table.find(west, door) then westRows else eastRows
		table.insert(rows, { clock(minute), door, badges[index], staff[index] })
	end
	for index, trip in trips do
		badges[index] = nextBadge()
		local seenFrom = trip.start + offset[trip.from]
		local seenTo = trip.start + trip.took + offset[trip.to]
		swipe(trip.from, seenFrom, index)
		swipe(trip.to, seenTo, index)
		local first = math.min(seenFrom, trip.start)
		local last = math.max(seenTo, trip.start + trip.took)
		if roles[index] == "cart" then
			table.insert(carts, { clock(first - random:NextInteger(1, 4)), staff[index], "", clock(last + random:NextInteger(1, 4)) })
		elseif roles[index] == "copy" then
			-- They had a cart, but gave it back before this trip.
			local back = first - random:NextInteger(2, 4)
			table.insert(carts, { clock(back - random:NextInteger(3, 6)), staff[index], "", clock(back) })
		end
	end
	table.insert(carts, { clock(random:NextInteger(20, 40)), staff[7], "", clock(random:NextInteger(41, 55)) })
	for index, row in carts do
		row[3] = "CART " .. index
	end
	table.sort(westRows, byFirstColumn)
	table.sort(eastRows, byFirstColumn)
	table.sort(carts, byFirstColumn)

	local walks = {}
	for _, pair in pairsList do
		table.insert(walks, { pair[1], pair[2], walk[pair] .. " MIN", "On foot" })
	end
	local clocks = {}
	for index, door in shuffled(random, doors) do
		local off = offset[door]
		local says = if off == 0 then "RIGHT" else `{math.abs(off)} MIN {if off > 0 then "FAST" else "SLOW"}`
		table.insert(clocks, { door, staff[6 + index % 3], says, "" })
	end

	local copy = trips[1]
	local swipeHeaders = { "TIME", "DOOR", "BADGE", "OWNER" }
	return {
		brief = "A door was opened with a copied badge. Block the badge that was copied.",
		screens = {
			{ title = "WEST DOORS", note = "Each door stamps the time from its own clock.", headers = swipeHeaders, rows = westRows },
			{ title = "EAST DOORS", note = "A badge is meant to stay with its owner.", headers = swipeHeaders, rows = eastRows },
			{ title = "WALKING TIMES", note = "Nobody can run in here. A walk takes the same time both ways.", headers = { "DOOR", "DOOR", "TAKES", "HOW" }, rows = walks },
			{ title = "CLOCK CHECK", note = "A fast clock shows a later time than it really is.", headers = { "DOOR", "CHECKED BY", "CLOCK IS", "" }, rows = clocks },
			{ title = "CART LOG", note = "By cart, any trip takes 1 minute. The clock at this desk is right.", headers = { "OUT", "PERSON", "CART", "BACK" }, rows = carts },
		},
		answer = badges[1],
		choices = table.clone(badges),
		solution = `{badges[1]} went {copy.from} to {copy.to} in {copy.took} min with no cart. On foot that takes {copy.walk}.`,
	}
end

-- THE CLEAN BACKUP. Find when EON first got in, then the newest backup of
-- the locked system that was made before that and still opens.
local function cleanBackup(random: Random): Puzzle
	local staff = shuffled(random, STAFF)
	local systems = shuffled(random, { "PAYROLL", "MAPS", "MAIL", "RADAR", "CLINIC" })
	local hit, other = systems[1], systems[2]

	local at = { random:NextInteger(3, 6) }
	for index = 2, 11 do
		at[index] = at[index - 1] + random:NextInteger(2, 4)
	end
	local older, honest, refused, clean, broken = at[1], at[2], at[3], at[4], at[5]
	local wrongSystem, entry, late, loud, latest, strike = at[6], at[7], at[8], at[9], at[10], at[11]

	local nextBackup = maker(random, "BK-", 11, 98)
	local ids = {}
	local backups = {}
	for index, minute in { older, clean, broken, wrongSystem, late, latest } do
		ids[index] = nextBackup()
		local system = if index == 4 then other else hit
		table.insert(backups, { clock(minute), system, ids[index], "Shelf " .. random:NextInteger(1, 4) })
	end
	local tests = {}
	for index, order in shuffled(random, { 1, 2, 3, 4, 5, 6 }) do
		local result = if order == 3 then "BROKEN" else "OPENS"
		table.insert(tests, { clock(strike + index * 2), staff[random:NextInteger(6, 8)], ids[order], result })
	end

	local first, second = staff[1], staff[2]
	local busy1 = random:NextInteger(clean, wrongSystem)
	local busy2 = random:NextInteger(wrongSystem, latest)
	local logins = {}
	for _, login in {
		{ honest, first, "GOT IN" },
		{ refused, staff[3], "REFUSED" },
		{ entry, first, "GOT IN" },
		{ loud, second, "GOT IN" },
		{ busy1, staff[4], "GOT IN" },
		{ busy2, staff[5], "GOT IN" },
	} :: { { any } } do
		table.insert(logins, { clock(login[1]), login[2], "Desk " .. random:NextInteger(1, 9), login[3] })
	end
	table.sort(logins, byFirstColumn)

	local shifts = {}
	local function shift(person: string, from: number, to: number)
		table.insert(shifts, { clock(from), person, "On duty", clock(to) })
	end
	shift(first, honest - random:NextInteger(2, 3), honest + random:NextInteger(1, 2))
	shift(second, loud - random:NextInteger(9, 14), loud - random:NextInteger(1, 3))
	shift(staff[3], refused + random:NextInteger(1, 3), refused + random:NextInteger(12, 20))
	shift(staff[4], busy1 - random:NextInteger(1, 6), busy1 + random:NextInteger(1, 6))
	shift(staff[5], busy2 - random:NextInteger(1, 6), busy2 + random:NextInteger(1, 6))
	table.sort(shifts, byFirstColumn)

	local alerts = {
		{ clock(strike), hit, "FILES LOCKED", staff[6] },
		{ clock(random:NextInteger(3, 20)), other, "Disk nearly full", staff[7] },
		{ clock(random:NextInteger(21, 40)), systems[3], "Running slow", staff[8] },
		{ clock(random:NextInteger(3, 40)), systems[4], "Update done", staff[7] },
	}
	table.sort(alerts, byFirstColumn)

	return {
		brief = "Files are locked and EON is wiping backups. Block the newest clean one to save it.",
		screens = {
			{ title = "ALERTS", note = "Every system keeps its own backups.", headers = { "TIME", "SYSTEM", "ALERT", "SEEN BY" }, rows = alerts },
			{ title = "BACKUP LIST", note = "A backup copies everything, even things that should not be there.", headers = { "MADE", "SYSTEM", "BACKUP", "KEPT ON" }, rows = backups },
			{ title = "RESTORE TESTS", note = "A backup that will not open is no use to anyone.", headers = { "TESTED", "TESTER", "BACKUP", "RESULT" }, rows = tests },
			{ title = "LOGINS", note = "REFUSED means they did not get in.", headers = { "TIME", "NAME", "AT", "RESULT" }, rows = logins },
			{ title = "WHO WAS AT WORK", note = "You can not log in from home.", headers = { "FROM", "PERSON", "STATE", "UNTIL" }, rows = shifts },
		},
		answer = ids[2],
		choices = table.clone(ids),
		solution = `EON got in at {clock(entry)} as {first}. {ids[2]} is the newest good {hit} backup before that.`,
	}
end

-- THE QUIET LEAK. The gate's count can be trusted. Add up what each computer
-- can explain, and one of them has sent more than that.
local function quietLeak(random: Random): Puzzle
	local nextPc = maker(random, "PC-", 11, 49)
	local pcs = {}
	for index = 1, 6 do
		pcs[index] = nextPc()
	end

	local dayRows, nightRows, updates, gate, sockets = {}, {}, {}, {}, {}
	local totals: { number } = {}
	local leak, explained = 0, 0
	local socketOf = shuffled(random, { 1, 2, 3, 4, 5, 6 })
	-- pcs[1] is leaking. The others are each easy to blame for a different
	-- reason: two had updates, one sent a file twice, one had a failed send,
	-- and one is simply busy and also had an update.
	for index, pc in pcs do
		local low, high = 2, 6
		if index == 6 then
			low, high = 10, 12
		end
		local day, night = random:NextInteger(low, high), random:NextInteger(low, high)
		local dayResult, nightResult = "SENT", "SENT"
		local update = if index == 2 or index == 3 or index == 6 then random:NextInteger(3, 5) else 0
		local total = day + night + update
		if index == 1 then
			-- The leak is the same size as the send that failed, so it hides
			-- from anybody who does not read the result.
			nightResult = "FAILED"
			leak = night
			explained = day
		elseif index == 4 then
			dayResult = "SENT TWICE"
			total += day
		elseif index == 5 then
			nightResult = "FAILED"
			total -= night
		end
		totals[index] = total

		table.insert(dayRows, { clock(random:NextInteger(2, 25)), day .. " MB", pc, dayResult })
		table.insert(nightRows, { clock(random:NextInteger(30, 55)), night .. " MB", pc, nightResult })
		if update > 0 then
			table.insert(updates, { clock(random:NextInteger(2, 55)), update .. " MB", pc, "Update" })
		end
		table.insert(sockets, { "S" .. socketOf[index], "Cable " .. random:NextInteger(1, 9), pc, "Plugged in" })
		table.insert(gate, { "S" .. socketOf[index], "All day", total .. " MB", "Counted" })
	end
	for _, rows in { dayRows, nightRows, updates, gate, sockets } do
		table.sort(rows, byFirstColumn)
	end

	local logHeaders = { "TIME", "SIZE", "COMPUTER", "RESULT" }
	return {
		brief = "Secret files are slipping out of the building. Block the computer leaking them.",
		screens = {
			{ title = "GATE COUNT", note = "Everything that leaves goes through the gate. Nobody can edit its count.", headers = { "SOCKET", "WHEN", "SENT OUT", "" }, rows = gate },
			{ title = "DAY LOG", note = "Each computer writes down the files it was asked to send.", headers = logHeaders, rows = dayRows },
			{ title = "NIGHT LOG", note = "Each computer writes down the files it was asked to send.", headers = logHeaders, rows = nightRows },
			{ title = "UPDATE DESK", note = "Updates go out through the gate too. Computers do not log them.", headers = { "TIME", "SIZE", "COMPUTER", "WHY" }, rows = updates },
			{ title = "SOCKET MAP", note = "The gate knows sockets, not computer names.", headers = { "SOCKET", "CABLE", "COMPUTER", "STATE" }, rows = sockets },
		},
		answer = pcs[1],
		choices = table.clone(pcs),
		solution = `{pcs[1]} sent {totals[1]} MB but can only explain {explained}. Its failed file never left, so {leak} MB leaked.`,
	}
end

local KINDS: { [string]: (Random) -> Puzzle } = {
	StolenKey = stolenKey,
	LongWayIn = longWayIn,
	NoteToItself = noteToItself,
	CopiedBadge = copiedBadge,
	CleanBackup = cleanBackup,
	QuietLeak = quietLeak,
}
Case.Kinds = { "StolenKey", "LongWayIn", "NoteToItself", "CopiedBadge", "CleanBackup", "QuietLeak" }

function Case.new(random: Random, kind: string, stations: { string }): Case
	local puzzle = KINDS[kind](random)
	local places = shuffled(random, stations)
	local screens: { [string]: Screen } = {}
	for index, screen in puzzle.screens do
		screens[places[index]] = screen
	end
	random:Shuffle(puzzle.choices)
	return {
		station = places[1],
		brief = puzzle.brief,
		screens = screens,
		answer = puzzle.answer,
		choices = puzzle.choices,
		solution = puzzle.solution,
	}
end

return Case
