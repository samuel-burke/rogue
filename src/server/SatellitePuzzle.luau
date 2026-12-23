--!strict
-- The satellite mystery, the last act. The crew in orbit sees five satellites
-- as they are now. The base holds the books. EON's copy is on the one that
-- could have sent every one of its signals.
--
-- Each rule-out depends on one check: whose name a beacon really is, a burn
-- that happened, a burn that did not, and the shadow. Every check skipped
-- leaves an innocent satellite looking guilty.
--
-- Everything returned is plain data. Only `ship` and `screens` may be shared
-- while the round runs; `answer` and `solution` stay on the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

export type Screen = { title: string, note: string, headers: { string }, rows: { { string } } }
export type Contact = { hull: string, beacon: string, sector: number, fuel: number }
export type Ship = {
	fix: string,
	sun: number,
	lamp: string,
	contacts: { Contact },
	keys: { string },
}
export type Answer = { contact: number, action: string, key: string }
export type Puzzle = {
	brief: string,
	ship: Ship,
	screens: { [string]: Screen },
	answer: Answer,
	solution: string,
}

-- A satellite as the books know it, by its true name. Times are minutes
-- before the fix.
type Burn = { ago: number, ahead: number, done: boolean }
type Orbit = { minutes: number, carries: string, burns: { Burn } }
type Signal = { ago: number, sector: number }

local NAMES = { "OSPREY", "HALO", "VEGA", "SABRE", "TALON", "CINDER", "ORCHID", "ROOK", "COMET" }
local HULLS = { "RING", "CROSS", "FORK", "DRUM", "CONE", "FIN", "BELL" }
local SITES = { "HARBOR", "MESA", "FJORD", "DELTA", "SUMMIT", "LAGOON", "QUARRY" }
local WORDS = {
	"ANVIL", "BRINE", "CEDAR", "DUNE", "EMBER", "FLINT", "GROVE", "IVORY",
	"KELP", "LARK", "MARBLE", "NICKEL", "ONYX", "PRAIRIE", "QUILL", "THORN",
}
local ACTIONS: { [string]: string } = { PUSH = "PUSH DOWN", OFF = "SHUT OFF", BLIND = "BLIND IT" }
-- The fix is taken at 04:00, in minutes.
local FIX = 240

local SatellitePuzzle = {}

local function shuffled<T>(random: Random, list: { T }): { T }
	local copy = table.clone(list)
	random:Shuffle(copy)
	return copy
end

local function first<T>(list: { T }, count: number): { T }
	return table.move(list, 1, count, 1, {})
end

local function clock(minute: number): string
	return string.format("%02d:%02d", minute // 60, minute % 60)
end

-- Sectors are 0 to 11 in here and 1 to 12 on the screens.
local function near(a: number, b: number): boolean
	local apart = (a - b) % 12
	return apart <= 1 or apart == 11
end

local function positionAt(now: number, orbit: Orbit, ago: number, skip: string?): number
	local sector = now - ago // orbit.minutes
	for _, burn in orbit.burns do
		local counts = if burn.done then skip ~= "burn" else skip == "aborted"
		-- Looking back past a burn takes its jump away again.
		if counts and ago > burn.ago then
			sector -= burn.ahead
		end
	end
	return sector % 12
end

-- Could a satellite at this sector now have sent every signal?
local function sentAll(now: number, orbit: Orbit, signals: { Signal }, dark: number, skip: string?): boolean
	for _, signal in signals do
		local at = positionAt(now, orbit, signal.ago, skip)
		if not near(at, signal.sector) or (skip ~= "shadow" and near(at, dark)) then
			return false
		end
	end
	return true
end

local function actionFor(carries: string, fuel: number, limit: number): string
	if carries == "Reactor" then
		return "OFF"
	end
	return if fuel >= limit then "PUSH" else "BLIND"
end

-- One try. Gives nothing if some check could not be made to matter.
local function attempt(random: Random): Puzzle?
	local names = first(shuffled(random, NAMES), 5)
	local hulls = first(shuffled(random, HULLS), 5)

	local speeds = { 2, 3, 4, 6 }
	table.insert(speeds, speeds[random:NextInteger(1, 4)])
	random:Shuffle(speeds)
	local carried = shuffled(random, { "Reactor", "Reactor", "Camera", "Relay", "Cargo" })
	local orbits: { [string]: Orbit } = {}
	for index, name in names do
		orbits[name] = { minutes = speeds[index], carries = carried[index], burns = {} }
	end

	-- Contact numbers: the guilty one, then one decoy for each check.
	local order = shuffled(random, { 1, 2, 3, 4, 5 })
	local guilty, byBeacon, byBurn, byAbort, byShadow = order[1], order[2], order[3], order[4], order[5]
	local function randomBurn(done: boolean): Burn
		return {
			ago = if random:NextNumber() < 0.5 then 18 else 30,
			ahead = random:NextInteger(2, 5),
			done = done,
		}
	end
	-- Who else has burns in the log says nothing about who is guilty.
	local others = shuffled(random, { guilty, byBeacon, byShadow })
	table.insert(orbits[names[others[1]]].burns, randomBurn(true))
	table.insert(orbits[names[others[2]]].burns, randomBurn(false))

	local agos = shuffled(random, { 12, 24, 36, 48 })
	local sectors = { 0, 0, 0, 0, 0 }
	sectors[guilty] = random:NextInteger(0, 11)
	local sites = first(shuffled(random, SITES), 3)
	local signals: { Signal } = {}
	local used: { [number]: boolean } = {}
	for index = 1, 3 do
		local at = positionAt(sectors[guilty], orbits[names[guilty]], agos[index])
		local sector
		repeat
			sector = (at + random:NextInteger(-1, 1)) % 12
		-- Two sites may not share a sector. Three neighbours always leave one.
		until not used[sector]
		used[sector] = true
		signals[index] = { ago = agos[index], sector = sector }
	end

	-- The dark side must not rule out the guilty one.
	local lit: { number } = {}
	for dark = 0, 11 do
		local clear = true
		for _, signal in signals do
			if near(positionAt(sectors[guilty], orbits[names[guilty]], signal.ago), dark) then
				clear = false
			end
		end
		if clear then
			table.insert(lit, dark)
		end
	end
	if #lit == 0 then
		return nil
	end

	-- Place each decoy so that it is innocent, but not if its check is skipped.
	local anySector = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 }
	local function place(contact: number, mistaken: Orbit, skip: string, dark: number): boolean
		for _, now in shuffled(random, anySector) do
			if not sentAll(now, orbits[names[contact]], signals, dark) and sentAll(now, mistaken, signals, dark, skip) then
				sectors[contact] = now
				return true
			end
		end
		return false
	end

	-- The dark side is chosen so that it is all that clears one of them.
	local dark: number? = nil
	for _, side in shuffled(random, lit) do
		if place(byShadow, orbits[names[byShadow]], "shadow", side) then
			dark = side
			break
		end
	end
	if not dark then
		return nil
	end

	-- A burn is given to each of these that makes its check matter.
	for _, trap in { { contact = byBurn, skip = "burn", done = true }, { contact = byAbort, skip = "aborted", done = false } } do
		local orbit = orbits[names[trap.contact]]
		local found = false
		for _ = 1, 12 do
			orbit.burns = { randomBurn(trap.done) }
			if place(trap.contact, orbit, trap.skip, dark) then
				found = true
				break
			end
		end
		if not found then
			return nil
		end
	end

	-- A false name that makes one of them look guilty.
	local borrowed: string? = nil
	for _, name in shuffled(random, names) do
		if name ~= names[byBeacon] and place(byBeacon, orbits[name], "beacon", dark) then
			borrowed = name
			break
		end
	end
	if not borrowed then
		return nil
	end

	-- No beacon tells the truth.
	local beacons: { string }
	local honest
	repeat
		local rest = shuffled(random, names)
		table.remove(rest, table.find(rest, borrowed) :: number)
		table.insert(rest, byBeacon, borrowed)
		beacons = rest
		honest = false
		for index, name in names do
			if beacons[index] == name then
				honest = true
			end
		end
	until not honest

	-- A signal from someone else, which the guilty one could not have heard out.
	local other: { site: number, ago: number }? = nil
	for _, site in shuffled(random, { 1, 2, 3 }) do
		if not near(positionAt(sectors[guilty], orbits[names[guilty]], agos[4]), signals[site].sector) then
			other = { site = site, ago = agos[4] }
			break
		end
	end
	if not other then
		return nil
	end

	local limit = random:NextInteger(8, 12) * 5
	local fuels: { number } = {}
	for index = 1, 5 do
		repeat
			fuels[index] = random:NextInteger(12, 94)
		until math.abs(fuels[index] - limit) >= 3
	end
	local action = actionFor(orbits[names[guilty]].carries, fuels[guilty], limit)
	-- Trusting the beacon must also get the action wrong.
	if action == actionFor(orbits[beacons[guilty]].carries, fuels[guilty], limit) then
		return nil
	end

	local words = shuffled(random, WORDS)
	local lamp = if random:NextNumber() < 0.5 then "GOLD" else "SILVER"
	local keys: { [string]: { [string]: string } } = {}
	local allKeys: { string } = {}
	for index, name in names do
		keys[name] = { GOLD = words[index * 2 - 1], SILVER = words[index * 2] }
		table.insert(allKeys, words[index * 2 - 1])
		table.insert(allKeys, words[index * 2])
	end
	table.sort(allKeys)

	local contacts: { Contact } = {}
	for index = 1, 5 do
		table.insert(contacts, {
			hull = hulls[index],
			beacon = beacons[index],
			sector = sectors[index] + 1,
			fuel = fuels[index],
		})
	end
	local sun = (dark + 6) % 12 + 1

	local hullRows = {}
	for _, index in shuffled(random, { 1, 2, 3, 4, 5 }) do
		local name = names[index]
		table.insert(hullRows, { hulls[index], name, keys[name].GOLD, keys[name].SILVER })
	end

	local orbitRows = {}
	local burns: { { ago: number, row: { string } } } = {}
	for number, name in shuffled(random, names) do
		local orbit = orbits[name]
		table.insert(orbitRows, { tostring(number), name, tostring(orbit.minutes), orbit.carries })
		for _, burn in orbit.burns do
			table.insert(burns, {
				ago = burn.ago,
				row = { clock(FIX - burn.ago), name, `Jump {burn.ahead} ahead`, if burn.done then "DONE" else "ABORTED" },
			})
		end
	end
	table.sort(burns, function(a, b)
		return a.ago > b.ago or (a.ago == b.ago and a.row[2] < b.row[2])
	end)
	local burnRows = {}
	for _, burn in burns do
		table.insert(burnRows, burn.row)
	end

	local signalRows = {}
	for index = 1, 3 do
		table.insert(signalRows, { clock(FIX - signals[index].ago), sites[index], "EON", "" })
	end
	table.insert(signalRows, { clock(FIX - other.ago), sites[other.site], "CONTROL", "" })
	-- 24-hour strings of one length sort by time.
	table.sort(signalRows, function(a, b)
		return a[1] < b[1]
	end)

	local chartRows = {}
	for number, index in shuffled(random, { 1, 2, 3 }) do
		table.insert(chartRows, { tostring(number), sites[index], `Sector {signals[index].sector + 1}`, "" })
	end
	table.insert(chartRows, { "A", "Reactor", ACTIONS.OFF, "Never push" })
	table.insert(chartRows, { "B", `Fuel {limit}%+`, ACTIONS.PUSH, "No reactor" })
	table.insert(chartRows, { "C", `Under {limit}%`, ACTIONS.BLIND, "No reactor" })

	local screens: { Screen } = {
		{ title = "HULL REGISTER", note = "A beacon can be rewritten. A hull cannot. Keys go by the true name and the ship's key lamp.", headers = { "HULL", "NAME", "GOLD KEY", "SILVER KEY" }, rows = hullRows },
		{ title = "ORBIT BOOK", note = "Every satellite climbs the sectors 1, 2, 3 up to 12, then starts at 1 again.", headers = { "NO.", "NAME", "MIN A SECTOR", "CARRIES" }, rows = orbitRows },
		{ title = "BURN LOG", note = "A finished burn moved the satellite ahead all at once.", headers = { "TIME", "NAME", "BURN", "RESULT" }, rows = burnRows },
		{ title = "SIGNAL LOG", note = "A site hears its own sector and one each side. In shadow there is no power to send: the sector opposite the Sun, and one each side.", headers = { "TIME", "HEARD AT", "SIGNED", "" }, rows = signalRows },
		{ title = "SITES AND ORDERS", note = "Orders for the satellite that holds the copy.", headers = { "NO.", "SITE / IF", "SECTOR / DO", "" }, rows = chartRows },
	}
	local places: { string } = {}
	for _, info in Config.Stations do
		table.insert(places, info.name)
	end
	random:Shuffle(places)
	local byStation: { [string]: Screen } = {}
	for index, screen in screens do
		byStation[places[index]] = screen
	end

	local key = keys[names[guilty]][lamp]
	return {
		brief = "EON kept one copy of itself in orbit. Find it, and end it.",
		ship = { fix = clock(FIX), sun = sun, lamp = lamp, contacts = contacts, keys = allKeys },
		screens = byStation,
		answer = { contact = guilty, action = action, key = key },
		solution = `The copy was on the {hulls[guilty]} hull, really {names[guilty]}: only it could have sent all three signals. `
			.. `The order was {ACTIONS[action]} with key {key}.`,
	}
end

function SatellitePuzzle.new(random: Random): Puzzle
	while true do
		local puzzle = attempt(random)
		if puzzle then
			return puzzle
		end
	end
end

return SatellitePuzzle
