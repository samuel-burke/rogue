--!strict
-- The puzzle behind PHISHING. EON mails fake orders to the crew. Each message
-- either passes every check or has at least one tell: a look-alike sender, a
-- failed SPF/DKIM check, a link that goes somewhere else, or a reply-to that is
-- not ours. Urgency is never proof on its own: from level 3 real orders can be
-- urgent and fakes can be calm.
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

export type Tell = "Sender" | "Auth" | "Link" | "ReplyTo"

export type Message = {
	fromUser: string,
	fromDomain: string,
	-- A full address, or nil when replies go back to the sender.
	replyTo: string?,
	-- SPF and DKIM both passed.
	authPass: boolean,
	subject: string,
	urgent: boolean,
	-- What the link says, and where it really goes. Both are host/path.
	linkText: string,
	linkReal: string,
	fake: boolean,
	-- The tell the maker put in, for the line shown after a wrong call.
	tell: Tell?,
}

export type Puzzle = {
	-- The crew's own domains. Anything else is outside.
	ours: { string },
	messages: { Message },
	-- Used in order, one each time the player gets one wrong.
	spares: { Message },
}

local Phish = {}

Phish.COUNTS = { 4, 5, 5, 6, 7 } -- messages, by level
Phish.SPARES = 3

-- Name and ending kept apart, so look-alikes can change either.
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
-- Domains that are plainly nothing to do with us, for the gentlest levels.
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

-- A sender domain that is not ours but tries to look like `domain`.
local function lookAlike(rng: Rng, domain: { name: string, tld: string }, tier: number): string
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
		return `{lookAlike(rng, domain, math.max(tier, 3))}/{path}`
	end
	return `{pick(rng, TRAPS)}/{path}`
end

-- The tells this level can use.
local function tellsFor(tier: number): { Tell }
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

local function makeMessage(rng: Rng, ours: { { name: string, tld: string } }, tier: number, fake: boolean): Message
	local home = pick(rng, ours)
	local urgent: boolean
	if tier <= 2 then
		-- At first urgency goes with the fakes, so it is a fair hint.
		urgent = fake
	elseif tier == 3 then
		urgent = rng.next() < (if fake then 0.7 else 0.35)
	else
		urgent = rng.next() < (if fake then 0.5 else 0.6)
	end
	local order = pick(rng, if urgent then URGENT else CALM)
	local domain = full(home)
	local message: Message = {
		fromUser = pick(rng, USERS),
		fromDomain = domain,
		replyTo = nil,
		authPass = true,
		subject = order.text,
		urgent = urgent,
		linkText = `{domain}/{order.path}`,
		linkReal = `{domain}/{order.path}`,
		fake = fake,
		tell = nil,
	}

	if fake then
		local tell = pick(rng, tellsFor(tier))
		message.tell = tell
		if tell == "Sender" then
			message.fromDomain = lookAlike(rng, home, tier)
			-- A look-alike domain belongs to EON, so its checks often pass.
			message.authPass = tier >= 3 and rng.next() < 0.7
			if tier <= 1 then
				message.authPass = false
			end
			-- The link points at the sender's own domain, like a real mail would.
			message.linkText = `{message.fromDomain}/{order.path}`
			message.linkReal = message.linkText
		elseif tell == "Auth" then
			message.authPass = false
		elseif tell == "ReplyTo" then
			local away = if tier <= 2 then pick(rng, STRANGERS) else lookAlike(rng, home, tier)
			message.replyTo = `{message.fromUser}@{away}`
		else
			message.linkReal = trapLink(rng, home, order.path, tier)
		end
	elseif tier >= 4 and #ours > 1 and rng.next() < 0.35 then
		-- A real order can still ask for replies at another of our domains.
		local other = home
		while other == home do
			other = pick(rng, ours)
		end
		message.replyTo = `{pick(rng, USERS)}@{full(other)}`
	end
	return message
end

function Phish.generate(seed: number, level: number): Puzzle
	local rng = newRng(seed)
	local tier = math.clamp(math.floor(level), 1, 5)

	local pool = table.clone(DOMAINS)
	shuffle(rng, pool)
	local chosen = { pool[1], pool[2] }
	local ours: { string } = { full(pool[1]), full(pool[2]) }

	local count = Phish.COUNTS[tier]
	-- Close to half are fakes, never all one kind.
	local fakes = rng.int(math.floor(count * 0.4 + 0.5), math.floor(count * 0.6 + 0.5))
	fakes = math.clamp(fakes, 1, count - 1)
	local kinds: { boolean } = {}
	for index = 1, count do
		kinds[index] = index <= fakes
	end
	shuffle(rng, kinds)

	local messages: { Message } = {}
	for _, fake in kinds do
		table.insert(messages, makeMessage(rng, chosen, tier, fake))
	end
	local spares: { Message } = {}
	for _ = 1, Phish.SPARES do
		table.insert(spares, makeMessage(rng, chosen, tier, rng.next() < 0.5))
	end
	return { ours = ours, messages = messages, spares = spares }
end

-- The host in "host/path" or "user@host".
function Phish.host(address: string): string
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

function Phish.isOurs(puzzle: Puzzle, host: string): boolean
	return table.find(puzzle.ours, host) ~= nil
end

-- Every tell a careful reader can see, worked out from what is on screen.
function Phish.tellsOf(puzzle: Puzzle, message: Message): { Tell }
	local found: { Tell } = {}
	if not Phish.isOurs(puzzle, message.fromDomain) then
		table.insert(found, "Sender")
	end
	if not message.authPass then
		table.insert(found, "Auth")
	end
	if Phish.host(message.linkReal) ~= Phish.host(message.linkText) or not Phish.isOurs(puzzle, Phish.host(message.linkReal)) then
		table.insert(found, "Link")
	end
	local replyTo = message.replyTo
	if replyTo and not Phish.isOurs(puzzle, Phish.host(replyTo)) then
		table.insert(found, "ReplyTo")
	end
	return found
end

-- True when the call was right. `report` is true for REPORT, false for TRUST.
function Phish.judge(message: Message, report: boolean): boolean
	return report == message.fake
end

-- One short line on why, shown after a wrong call.
function Phish.reason(puzzle: Puzzle, message: Message): string
	local tells = Phish.tellsOf(puzzle, message)
	local first = tells[1]
	if first == nil then
		return "REAL: IT PASSED EVERY CHECK"
	elseif first == "Sender" then
		return `FAKE: {message.fromDomain} IS NOT OURS`
	elseif first == "Auth" then
		return "FAKE: SPF/DKIM FAILED"
	elseif first == "Link" then
		return `FAKE: LINK GOES TO {Phish.host(message.linkReal)}`
	end
	return `FAKE: REPLIES GO TO {Phish.host(message.replyTo or "")}`
end

return Phish
