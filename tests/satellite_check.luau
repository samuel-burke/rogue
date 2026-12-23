-- Run in Studio on the Server during play. Solves every satellite mystery from
-- the shown clues alone and checks that exactly one satellite fits, that each
-- skipped check accuses an innocent one, and that neither side could have
-- found it alone.
local HttpService = game:GetService("HttpService")
local SatellitePuzzle = require(game.ServerScriptService.Server.SatellitePuzzle)
local report = {}

local function copy(value)
	return HttpService:JSONDecode(HttpService:JSONEncode(value))
end

local function byTitle(screens, title)
	for _, s in screens do
		if s.title == title then return s.rows end
	end
	error("no screen " .. title)
end

local function minutes(text)
	local h, m = string.match(text, "(%d+):(%d+)")
	return tonumber(h) * 60 + tonumber(m)
end

local function near(a, b)
	local apart = (a - b) % 12
	return apart <= 1 or apart == 11
end

local function read(screens)
	local books = { name = {}, keys = {}, orbit = {}, sites = {}, signals = {} }
	for _, r in byTitle(screens, "HULL REGISTER") do
		books.name[r[1]] = r[2]
		books.keys[r[2]] = { GOLD = r[3], SILVER = r[4] }
	end
	for _, r in byTitle(screens, "ORBIT BOOK") do
		books.orbit[r[2]] = { minutes = tonumber(r[3]), carries = r[4], burns = {} }
	end
	for _, r in byTitle(screens, "BURN LOG") do
		table.insert(books.orbit[r[2]].burns, {
			at = minutes(r[1]),
			ahead = tonumber(string.match(r[3], "%d+")),
			done = r[4] == "DONE",
		})
	end
	for _, r in byTitle(screens, "SITES AND ORDERS") do
		local sector = string.match(r[3], "Sector (%d+)")
		if sector then books.sites[r[2]] = tonumber(sector) end
		if r[1] == "B" then books.limit = tonumber(string.match(r[2], "%d+")) end
	end
	for _, r in byTitle(screens, "SIGNAL LOG") do
		table.insert(books.signals, { at = minutes(r[1]), site = r[2], signed = r[3] })
	end
	return books
end

-- The contacts that could have sent every one of EON's signals. `skip`
-- names one check to leave out.
local function suspects(ship, books, skip)
	local dark = ship.sun + 6
	local found = {}
	for index, contact in ship.contacts do
		local orbit = books.orbit[if skip == "beacon" then contact.beacon else books.name[contact.hull]]
		local fits = true
		for _, signal in books.signals do
			if signal.signed ~= "EON" then continue end
			local sector = contact.sector - (minutes(ship.fix) - signal.at) // orbit.minutes
			for _, burn in orbit.burns do
				local counts = if burn.done then skip ~= "burn" else skip == "aborted"
				if counts and signal.at < burn.at then sector -= burn.ahead end
			end
			if not near(sector, books.sites[signal.site]) then fits = false end
			if skip ~= "shadow" and near(sector, dark) then fits = false end
		end
		if fits then table.insert(found, index) end
	end
	return found
end

local function solve(ship, books)
	local answers = {}
	for _, index in suspects(ship, books) do
		local contact = ship.contacts[index]
		local name = books.name[contact.hull]
		local action = if books.orbit[name].carries == "Reactor" then "OFF"
			elseif contact.fuel >= books.limit then "PUSH"
			else "BLIND"
		table.insert(answers, { contact = index, action = action, key = books.keys[name][ship.lamp] })
	end
	return answers
end

local function count(set)
	local n = 0
	for _ in set do n += 1 end
	return n
end

local bad, first, sample = 0, nil, nil
local actions = {}
local started = os.clock()
for seed = 1, 500 do
	local ok, problem = pcall(function()
		local p = SatellitePuzzle.new(Random.new(seed))
		local ship, screens = copy(p.ship), copy(p.screens)
		local books = read(screens)
		local answers = solve(ship, books)
		assert(#answers == 1, `{#answers} answers`)
		local a, wanted = answers[1], p.answer
		assert(a.contact == wanted.contact and a.action == wanted.action and a.key == wanted.key,
			`solved {a.contact} {a.action} {a.key}, wanted {wanted.contact} {wanted.action} {wanted.key}`)
		assert(table.find(ship.keys, wanted.key), "key not offered")

		for _, skip in { "beacon", "burn", "aborted", "shadow" } do
			local wrong = false
			for _, index in suspects(ship, books, skip) do
				if index ~= wanted.contact then wrong = true end
			end
			assert(wrong, "skipping this accuses nobody new: " .. skip)
		end

		for _, name in { "POWER", "WATER", "FOOD", "AVIATION", "SILOS" } do
			assert(screens[name], "station with nothing to show: " .. name)
			assert(#screens[name].headers == 4 and #screens[name].rows <= 6, "bad screen")
			for _, r in screens[name].rows do assert(#r == 4, "bad row") end
		end

		-- The base cannot see the ship: the guilty satellite could be any of
		-- the contacts on the console, and its lamp either colour.
		local base = {}
		for other = 1, 5 do
			local moved = copy(ship)
			moved.contacts[other], moved.contacts[wanted.contact] = moved.contacts[wanted.contact], moved.contacts[other]
			for _, found in solve(moved, books) do base[found.contact] = true end
		end
		assert(count(base) == 5, "the base can tell which contact alone")
		local flipped = copy(ship)
		flipped.lamp = if ship.lamp == "GOLD" then "SILVER" else "GOLD"
		assert(solve(flipped, books)[1].key ~= wanted.key, "the base can tell the key alone")

		-- The ship cannot see the books: other books accuse other contacts.
		local alone = {}
		for _, contact in ship.contacts do
			for _, ago in { 12, 24, 36, 48 } do
				local other = table.clone(books)
				local orbit = books.orbit[books.name[contact.hull]]
				local sector = contact.sector - ago // orbit.minutes
				for _, burn in orbit.burns do
					if burn.done and minutes(ship.fix) - ago < burn.at then sector -= burn.ahead end
				end
				other.sites = { ONLY = sector }
				other.signals = { { at = minutes(ship.fix) - ago, site = "ONLY", signed = "EON" } }
				for _, index in suspects(ship, other) do alone[index] = true end
			end
		end
		assert(count(alone) >= 4, "the ship can tell which contact alone")

		actions[wanted.action] = (actions[wanted.action] or 0) + 1
		sample = p
	end)
	if not ok then
		bad += 1
		first = first or `seed {seed}: {problem}`
	end
	if seed % 25 == 0 then task.wait() end
end
table.insert(report, `Satellite: {bad} bad of 500 in {math.floor((os.clock() - started) * 10) / 10}s. {first or ""}`)
table.insert(report, `Actions: {HttpService:JSONEncode(actions)}`)
if sample then
	table.insert(report, `e.g. {HttpService:JSONEncode(sample)}`)
end
return table.concat(report, "\n")
