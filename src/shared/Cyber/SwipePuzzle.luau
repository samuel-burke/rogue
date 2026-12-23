--!strict
-- The puzzle behind SPOOFED. EON spoofs the crew's mail and the base's
-- connections. Cards come up one at a time: a message or a connection, each
-- with two or three short facts. A real card passes every check. A fake card
-- has exactly one tell among its facts, and nothing marks which one it is.
--
-- Messages come from PHISHING: a sender that is not ours, failed SPF/DKIM, a
-- link that goes somewhere else, or replies that go outside. Connections come
-- from FAKE CERTIFICATE: a certificate for the wrong host, an issuer we do not
-- trust, a date in the past, or a key that is not the one we pinned.
--
-- From level 3 EON's best fake is a connection with the right host, a trusted
-- issuer, a good date and a VERIFIED stamp. Only the pinned key gives it away.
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

export type Kind = "Message" | "Connection"
export type Tell = "Sender" | "Auth" | "Link" | "ReplyTo" | "Host" | "Issuer" | "Expired" | "Pin"
-- What a fact is about, so the tells can be worked out from what is shown.
export type Check = "From" | "Auth" | "Link" | "ReplyTo" | "CertFor" | "Issuer" | "Expires" | "Key" | "Pinned"

export type Fact = {
	check: Check,
	label: string,
	value: string,
}

export type Card = {
	kind: Kind,
	-- A small line above the title: MAIL, or the system that opened the line.
	tag: string,
	-- The subject of a message, or the host a connection meant to reach.
	title: string,
	facts: { Fact },
	-- A green VERIFIED stamp on some connections. It proves nothing.
	stamp: boolean,
	fake: boolean,
	-- The tell the maker put in.
	tell: Tell?,
	-- EON's best fake: only the pinned key is wrong.
	trick: boolean,
}

export type Puzzle = {
	-- The crew's own mail domains. Anything else is outside.
	ours: { string },
	-- The certificate issuers we trust.
	trusted: { string },
	today: string,
	cards: { Card },
}

local Swipe = {}

Swipe.COUNTS = { 6, 7, 8, 9, 10 } -- cards, by level
Swipe.MIN_FAKES = 2
Swipe.MAX_RUN = 3 -- never more fakes than this in a row
Swipe.MAX_FACTS = 3
Swipe.TRICK_FROM = 3
Swipe.SAME = "same as sender"
Swipe.PASS = "PASS"
Swipe.FAIL = "FAIL"

-- Mail domains. Name and ending kept apart, so look-alikes can change either.
local DOMAINS = {
	{ name = "cmd", tld = "base" },
	{ name = "ops", tld = "base" },
	{ name = "medbay", tld = "base" },
	{ name = "depot", tld = "grid" },
	{ name = "relay", tld = "grid" },
	{ name = "silo", tld = "grid" },
}
local USERS = { "ops", "chief", "watch", "comms", "supply", "medic", "duty" }
local EXTRA = { "secure", "login", "verify", "alerts", "help" }
-- Domains plainly nothing to do with us, for the gentlest levels.
local STRANGERS = { "free-prizes.grid", "eon-mail.grid", "x7-relay.grid", "quick-codes.grid" }
-- Hosts a fake link can hide behind.
local TRAPS = { "login-check.grid", "badge-reset.grid", "codes-now.grid", "x7-relay.grid" }

-- Each order has a link path, so the link fits the message.
local CALM = {
	{ text = "New shift roster", path = "roster" },
	{ text = "Fuel log for the week", path = "fuel" },
	{ text = "Drill at the silos, 1400", path = "drill" },
	{ text = "Sign the supply sheet", path = "supply" },
	{ text = "Power test tonight", path = "power" },
	{ text = "Water main report", path = "water" },
	{ text = "Updated gate codes", path = "gate" },
	{ text = "Badge photos due Friday", path = "badge" },
}
local URGENT = {
	{ text = "Badge expires in 5 min", path = "badge" },
	{ text = "Confirm codes or lose access", path = "codes" },
	{ text = "Power cut in 2 min", path = "power" },
	{ text = "Silo doors open NOW", path = "silo" },
	{ text = "Gate locked: reset now", path = "gate" },
	{ text = "Coolant leak, act now", path = "water" },
	{ text = "Roster wrong, fix today", path = "roster" },
}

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
local BAD_ISSUERS = { "QUICKSIGN CA", "FREECERT CA", "EASYTRUST CA", "NOCHECK CA" }
-- Hosts plainly nothing to do with us, for the gentlest level.
local AWAY = { "x7-relay.grid", "eon-proxy.grid", "free-cdn.grid", "fastnet.grid" }
local HOST_EXTRA = { "login", "secure", "id", "check" }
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

local function full(domain: { name: string, tld: string }): string
	return `{domain.name}.{domain.tld}`
end

local function isLeap(year: number): boolean
	return (year % 4 == 0 and year % 100 ~= 0) or year % 400 == 0
end

-- Day 0 is 1 January of BASE_YEAR. Days can go below 0.
function Swipe.dateOf(day: number): string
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

-- One letter swapped for one that looks like it. Nil if this name has none.
local function swapLetters(rng: Rng, name: string, subtle: boolean): string?
	local options: { string } = {}
	local m = string.find(name, "m", 1, true)
	if m then
		table.insert(options, string.sub(name, 1, m - 1) .. "rn" .. string.sub(name, m + 1))
	end
	local o = string.find(name, "o", 1, true)
	if o then
		table.insert(options, string.sub(name, 1, o - 1) .. "0" .. string.sub(name, o + 1))
	end
	local l = string.find(name, "l", 1, true)
	if l then
		-- A capital I is the hardest to see; a 1 is easier.
		local stand = if subtle then "I" else "1"
		table.insert(options, string.sub(name, 1, l - 1) .. stand .. string.sub(name, l + 1))
	end
	local i = string.find(name, "i", 1, true)
	if i and subtle then
		table.insert(options, string.sub(name, 1, i - 1) .. "l" .. string.sub(name, i + 1))
	end
	if #options == 0 then
		return nil
	end
	return pick(rng, options)
end

-- A mail domain that is not ours but tries to look like `domain`.
local function lookAlikeDomain(rng: Rng, domain: { name: string, tld: string }, tier: number): string
	if tier <= 1 then
		if rng.next() < 0.5 then
			return pick(rng, STRANGERS)
		end
		return `{domain.name}-{pick(rng, EXTRA)}.{domain.tld}`
	end
	local roll = rng.next()
	if tier == 2 then
		if roll < 0.5 then
			return `{domain.name}-{pick(rng, EXTRA)}.{domain.tld}`
		end
		return (swapLetters(rng, domain.name, false) or `{domain.name}-{pick(rng, EXTRA)}`) .. "." .. domain.tld
	end
	if tier >= 4 and roll < 0.3 then
		-- The right name with the other ending.
		local other = if domain.tld == "base" then "grid" else "base"
		return `{domain.name}.{other}`
	end
	if roll < 0.75 or tier >= 4 then
		local swapped = swapLetters(rng, domain.name, tier >= 4)
		if swapped then
			return `{swapped}.{domain.tld}`
		end
	end
	return `{domain.name}-{pick(rng, EXTRA)}.{domain.tld}`
end

-- Where a fake link really goes.
local function trapLink(rng: Rng, domain: { name: string, tld: string }, path: string, tier: number): string
	local roll = rng.next()
	if tier >= 4 and roll < 0.5 then
		-- Our name at the front, someone else's host at the end.
		return `{full(domain)}.{pick(rng, { "login", "check", "id" })}.grid/{path}`
	end
	if roll < 0.75 then
		return `{lookAlikeDomain(rng, domain, math.max(tier, 3))}/{path}`
	end
	return `{pick(rng, TRAPS)}/{path}`
end

-- A host that is not `host` but tries to pass for it.
local function lookAlikeHost(rng: Rng, host: string, tier: number): string
	if tier <= 1 then
		return pick(rng, AWAY)
	end
	local labels = string.split(host, ".")
	local roll = rng.next()
	if tier >= 4 and roll < 0.3 then
		-- Our full name at the front, someone else's host at the end.
		return `{host}.{pick(rng, HOST_EXTRA)}.grid`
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
	labels[1] = `{labels[1]}-{pick(rng, HOST_EXTRA)}`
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
	return pick(rng, BAD_ISSUERS)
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

local function messageTells(tier: number): { Tell }
	if tier <= 1 then
		return { "Sender", "Auth" }
	elseif tier == 2 then
		return { "Sender", "Auth", "ReplyTo" }
	elseif tier == 3 then
		return { "Sender", "Auth", "ReplyTo", "Link" }
	end
	-- Failed checks are the easy catch, so they turn up less.
	return { "Sender", "Sender", "Link", "Link", "ReplyTo", "ReplyTo", "Auth" }
end

local function connectionTells(tier: number): { Tell }
	if tier <= 2 then
		return { "Host", "Issuer", "Expired" }
	end
	return { "Host", "Host", "Issuer", "Issuer", "Expired" }
end

-- Facts always read in this order, so the eye knows where to look and the
-- key sits right above its pin.
local ORDER: { [Check]: number } = {
	From = 1,
	Auth = 2,
	ReplyTo = 3,
	Link = 4,
	CertFor = 1,
	Issuer = 2,
	Expires = 3,
	Key = 4,
	Pinned = 5,
}

-- Takes every fact in `must`, then fills up to `room` from `extra` at random.
local function choose(rng: Rng, must: { Fact }, extra: { Fact }, room: number): { Fact }
	local facts = table.clone(must)
	shuffle(rng, extra)
	for _, fact in extra do
		if #facts >= room then
			break
		end
		table.insert(facts, fact)
	end
	table.sort(facts, function(a: Fact, b: Fact): boolean
		return ORDER[a.check] < ORDER[b.check]
	end)
	return facts
end

type Context = {
	tier: number,
	homes: { { name: string, tld: string } },
	trusted: { string },
	todayDay: number,
	systems: { { string } },
	nextSystem: number,
	subjects: { [string]: boolean },
}

local function makeMessage(rng: Rng, context: Context, fake: boolean): Card
	local tier = context.tier
	local home = pick(rng, context.homes)
	local urgent: boolean
	if tier <= 2 then
		-- At first urgency goes with the fakes, so it is a fair hint.
		urgent = fake
	elseif tier == 3 then
		urgent = rng.next() < (if fake then 0.7 else 0.35)
	else
		urgent = rng.next() < (if fake then 0.5 else 0.6)
	end
	-- The same subject twice in one round reads like a repeat, so try again.
	local orders = if urgent then URGENT else CALM
	local order = pick(rng, orders)
	for _ = 1, 4 do
		if not context.subjects[order.text] then
			break
		end
		order = pick(rng, orders)
	end
	context.subjects[order.text] = true
	local user = pick(rng, USERS)
	local domain = full(home)
	local fromDomain = domain
	local auth = Swipe.PASS
	local link = `{domain}/{order.path}`
	local replyTo = Swipe.SAME

	local tell: Tell? = nil
	if fake then
		tell = pick(rng, messageTells(tier))
		if tell == "Sender" then
			-- A look-alike domain belongs to EON, so its own checks pass.
			fromDomain = lookAlikeDomain(rng, home, tier)
		elseif tell == "Auth" then
			auth = Swipe.FAIL
		elseif tell == "ReplyTo" then
			local away = if tier <= 2 then pick(rng, STRANGERS) else lookAlikeDomain(rng, home, tier)
			replyTo = `{user}@{away}`
		else
			link = trapLink(rng, home, order.path, tier)
		end
	elseif tier >= 4 and rng.next() < 0.35 then
		-- A real order can still ask for replies at another of our domains.
		local other = home
		while other == home do
			other = pick(rng, context.homes)
		end
		replyTo = `{pick(rng, USERS)}@{full(other)}`
	end

	local from: Fact = { check = "From", label = "FROM", value = `{user}@{fromDomain}` }
	local authFact: Fact = { check = "Auth", label = "SPF/DKIM", value = auth }
	local linkFact: Fact = { check = "Link", label = "LINK TO", value = link }
	local replyFact: Fact = { check = "ReplyTo", label = "REPLY TO", value = replyTo }

	-- The sender is always shown. A look-alike sender would link to its own
	-- domain too, so its card leaves the link out to keep one tell.
	local must: { Fact } = { from }
	local extra: { Fact } = {}
	if tell == "Auth" then
		table.insert(must, authFact)
	elseif tell == "Link" then
		table.insert(must, linkFact)
	elseif tell == "ReplyTo" then
		table.insert(must, replyFact)
	end
	for _, fact in { authFact, linkFact, replyFact } do
		if not table.find(must, fact) and not (fact == linkFact and tell == "Sender") then
			table.insert(extra, fact)
		end
	end
	local room = if rng.next() < 0.5 then 2 else 3
	return {
		kind = "Message",
		tag = "MAIL",
		title = order.text,
		facts = choose(rng, must, extra, room),
		stamp = false,
		fake = fake,
		tell = tell,
		trick = false,
	}
end

local function makeConnection(rng: Rng, context: Context, fake: boolean, trick: boolean, pinned: boolean): Card
	local tier = context.tier
	context.nextSystem = context.nextSystem % #context.systems + 1
	local system = context.systems[context.nextSystem]
	local host = system[2]
	local subject = host
	local issuer = pick(rng, context.trusted)
	local validUntil = Swipe.dateOf(context.todayDay + validFor(rng, tier))
	local pin = makePin(rng)
	local key = pin

	local tell: Tell? = nil
	if trick then
		-- Right host, trusted issuer, good date, a stamp. Wrong key.
		tell = "Pin"
		validUntil = Swipe.dateOf(context.todayDay + rng.int(60, 400))
		key = otherPin(rng, pin, tier >= 4)
	elseif fake then
		tell = pick(rng, connectionTells(tier))
		if tell == "Host" then
			subject = lookAlikeHost(rng, host, tier)
		elseif tell == "Issuer" then
			issuer = badIssuer(rng, context.trusted, subject, tier)
		else
			validUntil = Swipe.dateOf(context.todayDay - expiredBy(rng, tier))
		end
	end

	local certFor: Fact = { check = "CertFor", label = "CERT FOR", value = subject }
	local issuerFact: Fact = { check = "Issuer", label = "SIGNED BY", value = issuer }
	local expires: Fact = { check = "Expires", label = "VALID TO", value = validUntil }

	local facts: { Fact }
	if pinned or trick then
		-- The key and the pin take two lines; one more fact joins them.
		local keyFact: Fact = { check = "Key", label = "KEY", value = key }
		local pinFact: Fact = { check = "Pinned", label = "PINNED", value = pin }
		facts = choose(rng, { keyFact, pinFact }, { certFor, issuerFact, expires }, 3)
	else
		local must: { Fact } = {}
		local extra: { Fact } = {}
		for _, fact in { certFor, issuerFact, expires } do
			local isTell = (tell == "Host" and fact == certFor)
				or (tell == "Issuer" and fact == issuerFact)
				or (tell == "Expired" and fact == expires)
			table.insert(if isTell then must else extra, fact)
		end
		facts = choose(rng, must, extra, if rng.next() < 0.4 then 2 else 3)
	end

	return {
		kind = "Connection",
		tag = `{system[1]} LINK`,
		title = host,
		facts = facts,
		stamp = trick or (tier >= Swipe.TRICK_FROM and rng.next() < 0.4),
		fake = fake,
		tell = tell,
		trick = trick,
	}
end

-- True when some run of fakes is longer than MAX_RUN.
local function runTooLong(fakes: { boolean }): boolean
	local run = 0
	for _, fake in fakes do
		run = if fake then run + 1 else 0
		if run > Swipe.MAX_RUN then
			return true
		end
	end
	return false
end

function Swipe.generate(seed: number, level: number): Puzzle
	local rng = newRng(seed)
	local tier = math.clamp(math.floor(level), 1, 5)

	local pool = table.clone(DOMAINS)
	shuffle(rng, pool)
	local homes = { pool[1], pool[2] }
	local issuers = table.clone(ISSUERS)
	shuffle(rng, issuers)
	local trusted = { issuers[1], issuers[2] }
	local todayDay = rng.int(20, 340)
	local systems = table.clone(SYSTEMS)
	shuffle(rng, systems)

	local count = Swipe.COUNTS[tier]
	-- About two fakes in five, never fewer than MIN_FAKES.
	local fakeCount = rng.int(math.floor(count * 0.35 + 0.5), math.floor(count * 0.5 + 0.5))
	fakeCount = math.clamp(fakeCount, Swipe.MIN_FAKES, count - 2)

	local fakes: { boolean } = {}
	for index = 1, count do
		fakes[index] = index <= fakeCount
	end
	local tries = 0
	repeat
		shuffle(rng, fakes)
		tries += 1
	until not runTooLong(fakes) or tries >= 40
	if runTooLong(fakes) then
		-- Fakes on every other card can never make a long run.
		for index = 1, count do
			fakes[index] = index % 2 == 0 and index // 2 <= fakeCount
		end
	end

	-- Both the fakes and the real ones get some of each kind, so neither kind
	-- gives the answer away.
	local kinds: { Kind } = {}
	for _, wantFake in { true, false } do
		local spots: { number } = {}
		for index, fake in fakes do
			if fake == wantFake then
				table.insert(spots, index)
			end
		end
		shuffle(rng, spots)
		for n, index in spots do
			kinds[index] = if n % 2 == 1 then "Message" else "Connection"
		end
	end

	-- From TRICK_FROM one fake connection is EON's trick, and at least one real
	-- connection is pinned too, so a pinned key alone is no clue.
	local trickAt, pinnedReal = 0, 0
	if tier >= Swipe.TRICK_FROM then
		local fakeLines, realLines = {}, {}
		for index, kind in kinds do
			if kind == "Connection" then
				table.insert(if fakes[index] then fakeLines else realLines, index)
			end
		end
		trickAt = pick(rng, fakeLines)
		pinnedReal = pick(rng, realLines)
	end

	local context: Context = {
		tier = tier,
		homes = homes,
		trusted = trusted,
		todayDay = todayDay,
		systems = systems,
		nextSystem = 0,
		subjects = {},
	}
	local cards: { Card } = {}
	for index = 1, count do
		local fake = fakes[index]
		if kinds[index] == "Message" then
			table.insert(cards, makeMessage(rng, context, fake))
		else
			local trick = index == trickAt
			-- Other real connections are pinned now and then from TRICK_FROM.
			local pinned = index == pinnedReal or (tier >= Swipe.TRICK_FROM and not fake and rng.next() < 0.3)
			table.insert(cards, makeConnection(rng, context, fake, trick, pinned))
		end
	end

	local ours = { full(homes[1]), full(homes[2]) }
	return { ours = ours, trusted = trusted, today = Swipe.dateOf(todayDay), cards = cards }
end

function Swipe.isFake(puzzle: Puzzle, index: number): boolean
	local card = puzzle.cards[index]
	return card ~= nil and card.fake
end

-- The host in "host/path" or "user@host".
function Swipe.host(address: string): string
	local at = string.find(address, "@", 1, true)
	if at then
		address = string.sub(address, at + 1)
	end
	local slash = string.find(address, "/", 1, true)
	if slash then
		address = string.sub(address, 1, slash - 1)
	end
	return address
end

function Swipe.isOurs(puzzle: Puzzle, host: string): boolean
	return table.find(puzzle.ours, host) ~= nil
end

function Swipe.isTrusted(puzzle: Puzzle, issuer: string): boolean
	return table.find(puzzle.trusted, issuer) ~= nil
end

-- Every tell a careful reader can see, worked out from what is on the card.
function Swipe.tellsOf(puzzle: Puzzle, card: Card): { Tell }
	local found: { Tell } = {}
	local key: string?, pinned: string? = nil, nil
	for _, fact in card.facts do
		local value = fact.value
		if fact.check == "From" then
			if not Swipe.isOurs(puzzle, Swipe.host(value)) then
				table.insert(found, "Sender")
			end
		elseif fact.check == "Auth" then
			if value ~= Swipe.PASS then
				table.insert(found, "Auth")
			end
		elseif fact.check == "Link" then
			if not Swipe.isOurs(puzzle, Swipe.host(value)) then
				table.insert(found, "Link")
			end
		elseif fact.check == "ReplyTo" then
			if value ~= Swipe.SAME and not Swipe.isOurs(puzzle, Swipe.host(value)) then
				table.insert(found, "ReplyTo")
			end
		elseif fact.check == "CertFor" then
			if value ~= card.title then
				table.insert(found, "Host")
			end
		elseif fact.check == "Issuer" then
			if not Swipe.isTrusted(puzzle, value) then
				table.insert(found, "Issuer")
			end
		elseif fact.check == "Expires" then
			-- YYYY-MM-DD sorts the same as the days themselves.
			if value < puzzle.today then
				table.insert(found, "Expired")
			end
		elseif fact.check == "Key" then
			key = value
		elseif fact.check == "Pinned" then
			pinned = value
		end
	end
	if key and pinned and key ~= pinned then
		table.insert(found, "Pin")
	end
	return found
end

-- True when the call was right. `block` is true for BLOCK, false for TRUST.
function Swipe.judge(puzzle: Puzzle, index: number, block: boolean): boolean
	return block == Swipe.isFake(puzzle, index)
end

local function valueOf(card: Card, check: Check): string
	for _, fact in card.facts do
		if fact.check == check then
			return fact.value
		end
	end
	return ""
end

-- One short line on why, shown after a wrong call.
function Swipe.reason(puzzle: Puzzle, index: number): string
	local card = puzzle.cards[index]
	local first = Swipe.tellsOf(puzzle, card)[1]
	if first == nil then
		return "REAL: EVERY CHECK PASSED"
	elseif first == "Sender" then
		return `FAKE: {Swipe.host(valueOf(card, "From"))} IS NOT OURS`
	elseif first == "Auth" then
		return "FAKE: SPF/DKIM FAILED"
	elseif first == "Link" then
		return `FAKE: LINK GOES TO {Swipe.host(valueOf(card, "Link"))}`
	elseif first == "ReplyTo" then
		return `FAKE: REPLIES GO TO {Swipe.host(valueOf(card, "ReplyTo"))}`
	elseif first == "Host" then
		return `FAKE: CERT IS FOR {valueOf(card, "CertFor")}`
	elseif first == "Issuer" then
		local issuer = valueOf(card, "Issuer")
		if issuer == card.title then
			return "FAKE: IT SIGNED ITSELF"
		end
		return `FAKE: {issuer} IS NOT TRUSTED`
	elseif first == "Expired" then
		return `FAKE: RAN OUT {valueOf(card, "Expires")}`
	end
	return "FAKE: KEY IS NOT THE PINNED ONE"
end

return Swipe
