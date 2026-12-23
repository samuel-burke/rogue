--!strict
-- The puzzle behind FAKE CERTIFICATE. EON sits between the base's systems and
-- their servers and hands back certificates of its own. Each connection shows
-- the certificate it got: who it was issued to, who issued it, when it runs
-- out, and its key fingerprint. Block the ones that do not check out: the
-- wrong host (look-alikes too), an issuer we do not trust or a self-signed one,
-- a date in the past, or a fingerprint that is not the one we pinned for that
-- host. The padlock only says the line is encrypted. EON's lines have it too.
--
-- From level 3 EON's best fake has the right host, a trusted issuer, a good
-- date and a VERIFIED stamp. Only the pinned fingerprint gives it away.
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

export type Tell = "Host" | "Issuer" | "Expired" | "Pin"

export type Connection = {
	system: string, -- the base system that opened it
	host: string, -- the server it meant to reach
	subject: string, -- who the certificate was issued to
	issuer: string,
	validUntil: string, -- YYYY-MM-DD, good through the end of that day
	pin: string, -- the certificate's key fingerprint
	pinned: string?, -- what we pinned for this host, or nil when not pinned
	stamp: boolean, -- a green VERIFIED stamp. It proves nothing.
	bad: boolean,
	tell: Tell?, -- the tell the maker put in
	trick: boolean, -- EON's best fake: only the pin is wrong
}

export type Puzzle = {
	today: string,
	trusted: { string },
	connections: { Connection },
}

local Certs = {}

Certs.CONNECTIONS = { 4, 5, 5, 6, 7 } -- by level
Certs.BAD = { 1, 2, 2, 2, 3 }
Certs.PINNED = { 0, 0, 2, 3, 4 } -- hosts with a pinned fingerprint
Certs.TRICK_FROM = 3

-- Which system talks to which server.
local SYSTEMS = {
	{ "POWER", "grid.ops.base" },
	{ "WATER", "pumps.ops.base" },
	{ "SILOS", "silo.cmd.base" },
	{ "FOOD", "depot.cmd.base" },
	{ "FLIGHTS", "atc.relay.grid" },
	{ "MEDBAY", "med.relay.grid" },
	{ "COMMS", "mail.relay.grid" },
	{ "DOORS", "locks.cmd.base" },
}
local ISSUERS = { "BASE ROOT CA", "GRIDSAFE CA", "NORTHGATE CA", "IRONLEAF CA" }
-- Issuers nobody here trusts.
local STRANGERS = { "QUICKSIGN CA", "FREECERT CA", "EASYTRUST CA", "NOCHECK CA" }
-- Hosts plainly nothing to do with us, for the gentlest level.
local AWAY = { "x7-relay.grid", "eon-proxy.grid", "free-cdn.grid", "fastnet.grid" }
local EXTRA = { "login", "secure", "id", "check" }
local HEX = "0123456789ABCDEF"
-- Pairs that are easy to misread at a glance.
local LOOKS_LIKE: { [string]: string } = {
	["0"] = "D",
	["D"] = "0",
	["8"] = "B",
	["B"] = "8",
	["1"] = "7",
	["7"] = "1",
	["E"] = "F",
	["F"] = "E",
	["3"] = "8",
	["6"] = "B",
	["C"] = "0",
	["5"] = "6",
}
-- Letters in an issuer's name that a digit can stand in for.
local ISSUER_SWAPS: { [string]: string } = { I = "1", O = "0", S = "5", E = "3", A = "4", B = "8" }

local MONTH_DAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local BASE_YEAR = 2031

local function pick<T>(rng: Rng, list: { T }): T
	return list[rng.int(1, #list)]
end

local function shuffle<T>(rng: Rng, list: { T })
	for index = #list, 2, -1 do
		local other = rng.int(1, index)
		list[index], list[other] = list[other], list[index]
	end
end

local function isLeap(year: number): boolean
	return (year % 4 == 0 and year % 100 ~= 0) or year % 400 == 0
end

-- Day 0 is 1 January of BASE_YEAR. Days can go below 0.
function Certs.dateOf(day: number): string
	local year = BASE_YEAR
	while day < 0 do
		year -= 1
		day += if isLeap(year) then 366 else 365
	end
	while day >= (if isLeap(year) then 366 else 365) do
		day -= if isLeap(year) then 366 else 365
		year += 1
	end
	local month = 1
	while true do
		local length = MONTH_DAYS[month] + (if month == 2 and isLeap(year) then 1 else 0)
		if day < length then
			break
		end
		day -= length
		month += 1
	end
	return string.format("%04d-%02d-%02d", year, month, day + 1)
end

-- YYYY-MM-DD sorts the same as the days themselves.
function Certs.isExpired(puzzle: Puzzle, connection: Connection): boolean
	return connection.validUntil < puzzle.today
end

local function makePin(rng: Rng): string
	local parts: { string } = {}
	for _ = 1, 4 do
		local a, b = rng.int(1, 16), rng.int(1, 16)
		table.insert(parts, string.sub(HEX, a, a) .. string.sub(HEX, b, b))
	end
	return table.concat(parts, ":")
end

-- A pin that is not `pin`. Close to it at high levels, plainly different below.
local function otherPin(rng: Rng, pin: string, close: boolean): string
	if close then
		local spots: { number } = {}
		for index = 1, #pin do
			if LOOKS_LIKE[string.sub(pin, index, index)] then
				table.insert(spots, index)
			end
		end
		if #spots > 0 then
			local at = pick(rng, spots)
			return string.sub(pin, 1, at - 1) .. LOOKS_LIKE[string.sub(pin, at, at)] .. string.sub(pin, at + 1)
		end
		-- No look-alike in it: change one character to any other.
		local spot = pick(rng, { 1, 2, 4, 5, 7, 8, 10, 11 })
		local was = string.find(HEX, string.sub(pin, spot, spot), 1, true) :: number
		local now = was % 16 + 1
		return string.sub(pin, 1, spot - 1) .. string.sub(HEX, now, now) .. string.sub(pin, spot + 1)
	end
	local fresh = makePin(rng)
	while fresh == pin do
		fresh = makePin(rng)
	end
	return fresh
end

-- One letter of a host label swapped for one that looks like it.
local function swapLetters(rng: Rng, label: string, subtle: boolean): string?
	local options: { string } = {}
	local m = string.find(label, "m", 1, true)
	if m then
		table.insert(options, string.sub(label, 1, m - 1) .. "rn" .. string.sub(label, m + 1))
	end
	local o = string.find(label, "o", 1, true)
	if o then
		table.insert(options, string.sub(label, 1, o - 1) .. "0" .. string.sub(label, o + 1))
	end
	local l = string.find(label, "l", 1, true)
	if l then
		-- A capital I is the hardest to see; a 1 is easier.
		local stand = if subtle then "I" else "1"
		table.insert(options, string.sub(label, 1, l - 1) .. stand .. string.sub(label, l + 1))
	end
	local i = string.find(label, "i", 1, true)
	if i and subtle then
		table.insert(options, string.sub(label, 1, i - 1) .. "l" .. string.sub(label, i + 1))
	end
	if #options == 0 then
		return nil
	end
	return pick(rng, options)
end

-- A host that is not `host` but tries to pass for it.
local function lookAlike(rng: Rng, host: string, tier: number): string
	if tier <= 1 then
		return pick(rng, AWAY)
	end
	local labels = string.split(host, ".")
	local roll = rng.next()
	if tier >= 4 and roll < 0.3 then
		-- Our full name at the front, someone else's host at the end.
		return `{host}.{pick(rng, EXTRA)}.grid`
	end
	if tier >= 4 and roll < 0.45 then
		-- The right name with the other ending.
		local last = labels[#labels]
		labels[#labels] = if last == "base" then "grid" else "base"
		return table.concat(labels, ".")
	end
	-- Swap a letter in one of the first two labels.
	for _, at in (if rng.next() < 0.5 then { 1, 2 } else { 2, 1 }) do
		local swapped = swapLetters(rng, labels[at], tier >= 4)
		if swapped then
			labels[at] = swapped
			return table.concat(labels, ".")
		end
	end
	labels[1] = `{labels[1]}-{pick(rng, EXTRA)}`
	return table.concat(labels, ".")
end

-- An issuer we do not trust. Close to a trusted name from level 4.
local function badIssuer(rng: Rng, trusted: { string }, subject: string, tier: number): string
	local roll = rng.next()
	if roll < 0.3 then
		-- Signed by itself. Its issuer is its own name.
		return subject
	end
	if tier >= 4 and roll < 0.75 then
		local name = pick(rng, trusted)
		local spots: { number } = {}
		for index = 1, #name - 3 do
			if ISSUER_SWAPS[string.sub(name, index, index)] then
				table.insert(spots, index)
			end
		end
		if #spots > 0 then
			local at = pick(rng, spots)
			return string.sub(name, 1, at - 1) .. ISSUER_SWAPS[string.sub(name, at, at)] .. string.sub(name, at + 1)
		end
	end
	return pick(rng, STRANGERS)
end

-- How long ago an expired certificate ran out, in days, by level.
local function expiredBy(rng: Rng, tier: number): number
	if tier <= 1 then
		return rng.int(200, 700)
	elseif tier == 2 then
		return rng.int(20, 90)
	elseif tier == 3 then
		return rng.int(3, 15)
	end
	return rng.int(1, 5)
end

-- How long a good certificate still has. At high levels some run out soon.
local function validFor(rng: Rng, tier: number): number
	if tier >= 4 and rng.next() < 0.4 then
		return rng.int(1, 6)
	end
	return rng.int(30, 400)
end

local function tellsFor(tier: number): { Tell }
	if tier <= 2 then
		return { "Host", "Issuer", "Expired" }
	end
	return { "Host", "Host", "Issuer", "Issuer", "Expired" }
end

function Certs.generate(seed: number, level: number): Puzzle
	local rng = newRng(seed)
	local tier = math.clamp(math.floor(level), 1, 5)

	local todayDay = rng.int(20, 340)
	local today = Certs.dateOf(todayDay)
	local issuers = table.clone(ISSUERS)
	shuffle(rng, issuers)
	local trusted = { issuers[1], issuers[2] }

	local count = Certs.CONNECTIONS[tier]
	local systems = table.clone(SYSTEMS)
	shuffle(rng, systems)

	-- Which rows are bad, which carries the trick, which hosts are pinned.
	local bads: { boolean } = {}
	for index = 1, count do
		bads[index] = index <= Certs.BAD[tier]
	end
	shuffle(rng, bads)
	local trickAt = 0
	if tier >= Certs.TRICK_FROM then
		local badSpots: { number } = {}
		for index, isBad in bads do
			if isBad then
				table.insert(badSpots, index)
			end
		end
		trickAt = pick(rng, badSpots)
	end
	local pinnedSet: { [number]: boolean } = {}
	local pinCount = Certs.PINNED[tier]
	if pinCount > 0 then
		-- The trick's host is always pinned: that is how it can be caught.
		pinnedSet[trickAt] = true
		local others: { number } = {}
		for index = 1, count do
			if index ~= trickAt then
				table.insert(others, index)
			end
		end
		shuffle(rng, others)
		for n = 1, pinCount - 1 do
			pinnedSet[others[n]] = true
		end
	end

	local connections: { Connection } = {}
	for index = 1, count do
		local system = systems[index]
		local host = system[2]
		local pin = makePin(rng)
		local connection: Connection = {
			system = system[1],
			host = host,
			subject = host,
			issuer = pick(rng, trusted),
			validUntil = Certs.dateOf(todayDay + validFor(rng, tier)),
			pin = pin,
			pinned = if pinnedSet[index] then pin else nil,
			stamp = tier >= Certs.TRICK_FROM and rng.next() < 0.4,
			bad = bads[index],
			tell = nil,
			trick = false,
		}
		if index == trickAt then
			-- Right host, trusted issuer, good date, a stamp. Wrong key.
			connection.tell = "Pin"
			connection.trick = true
			connection.stamp = true
			connection.validUntil = Certs.dateOf(todayDay + rng.int(60, 400))
			connection.pin = otherPin(rng, pin, tier >= 4)
		elseif connection.bad then
			local tell = pick(rng, tellsFor(tier))
			connection.tell = tell
			if tell == "Host" then
				connection.subject = lookAlike(rng, host, tier)
			elseif tell == "Issuer" then
				connection.issuer = badIssuer(rng, trusted, connection.subject, tier)
			else
				connection.validUntil = Certs.dateOf(todayDay - expiredBy(rng, tier))
			end
			-- A forged certificate carries EON's key, never the server's. An
			-- expired one is the real server's, so its key still matches.
			if tell ~= "Expired" then
				connection.pin = otherPin(rng, pin, tier >= 4)
			end
		end
		table.insert(connections, connection)
	end
	return { today = today, trusted = trusted, connections = connections }
end

function Certs.isTrusted(puzzle: Puzzle, issuer: string): boolean
	return table.find(puzzle.trusted, issuer) ~= nil
end

-- Every tell a careful reader can see, worked out from what is on screen.
function Certs.tellsOf(puzzle: Puzzle, connection: Connection): { Tell }
	local found: { Tell } = {}
	if connection.subject ~= connection.host then
		table.insert(found, "Host")
	end
	if not Certs.isTrusted(puzzle, connection.issuer) then
		table.insert(found, "Issuer")
	end
	if Certs.isExpired(puzzle, connection) then
		table.insert(found, "Expired")
	end
	local pinned = connection.pinned
	if pinned and pinned ~= connection.pin then
		table.insert(found, "Pin")
	end
	return found
end

-- True when the call was right. `block` is true for BLOCK, false for ALLOW.
function Certs.judge(connection: Connection, block: boolean): boolean
	return block == connection.bad
end

-- One short line on why, shown after a wrong call.
function Certs.reason(puzzle: Puzzle, connection: Connection): string
	local first = Certs.tellsOf(puzzle, connection)[1]
	if first == nil then
		return "SAFE: EVERY CHECK PASSED"
	elseif first == "Host" then
		return `FAKE: ISSUED TO {connection.subject}`
	elseif first == "Issuer" then
		if connection.issuer == connection.subject then
			return "FAKE: IT SIGNED ITSELF"
		end
		return `FAKE: {connection.issuer} IS NOT TRUSTED`
	elseif first == "Expired" then
		return `BLOCK: EXPIRED {connection.validUntil}`
	end
	return "FAKE: KEY IS NOT THE ONE WE PINNED"
end

return Certs
