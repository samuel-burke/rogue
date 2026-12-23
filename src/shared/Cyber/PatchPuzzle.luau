--!strict
-- The zero day puzzle, with nothing from Roblox in it so it runs outside Studio.
-- A few of the base's services as big tiles, each with a name and a version,
-- and one or two warning cards like "WEBMAIL older than 4.2". Patch every tile
-- a card hits. From level 3 the ones that face outside and are under attack go
-- first, and one tile is a look-alike: a name that is close but not the same,
-- or a version that is already fixed. Real patch triage works the same way.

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

export type Lookalike = "Name" | "Fixed"
export type Service = {
	name: string,
	version: string,
	outside: boolean, -- reachable from outside the base
	-- Set on the decoy: why it only looks like a hit.
	lookalike: Lookalike?,
}
export type Card = {
	product: string,
	fixed: string, -- every version older than this is hit
	attack: boolean, -- attacks seen now
}
export type Puzzle = { services: { Service }, cards: { Card }, level: number, ordered: boolean }
export type Result = "Patched" | "NotAffected" | "OutsideFirst" | "Already"
export type Set = { [number]: boolean }

local Patch = {}

-- Names in pairs that look alike, so one can be the decoy for the other.
Patch.PAIRS = {
	{ "WEBMAIL", "WEBCHAT" },
	{ "DOORLOCK", "DOORBELL" },
	{ "CAMVIEW", "CAMLINK" },
	{ "RADIONET", "RADIOLOG" },
	{ "FUELPUMP", "FUELTANK" },
	{ "MAPSERVE", "MAPSTORE" },
	{ "BADGEPASS", "BADGECAM" },
	{ "PAYROLL", "PAYDESK" },
}

type Shape = {
	services: number,
	cards: number,
	affected: number, -- tiles a card hits
	urgent: number, -- of those, outside and under attack
	lookalikes: number,
	ordered: boolean, -- tiles show inside or outside, and order counts
}
Patch.LEVELS = {
	{ services = 3, cards = 1, affected = 1, urgent = 0, lookalikes = 0, ordered = false },
	{ services = 4, cards = 2, affected = 2, urgent = 0, lookalikes = 0, ordered = false },
	{ services = 5, cards = 2, affected = 2, urgent = 1, lookalikes = 1, ordered = true },
	{ services = 5, cards = 2, affected = 3, urgent = 1, lookalikes = 1, ordered = true },
	{ services = 6, cards = 2, affected = 3, urgent = 2, lookalikes = 1, ordered = true },
} :: { Shape }

-- "3.10" is { 3, 10 }. Anything that is not a digit splits the parts.
function Patch.parse(version: string): { number }
	local parts: { number } = {}
	for digits in string.gmatch(version, "%d+") do
		table.insert(parts, tonumber(digits) :: number)
	end
	return parts
end

-- -1, 0 or 1. Part by part as numbers, so 3.10 is newer than 3.9, and a
-- missing part counts as 0, so 3.1 and 3.1.0 are the same.
function Patch.compare(a: string, b: string): number
	local pa, pb = Patch.parse(a), Patch.parse(b)
	for index = 1, math.max(#pa, #pb) do
		local x, y = pa[index] or 0, pb[index] or 0
		if x < y then
			return -1
		elseif x > y then
			return 1
		end
	end
	return 0
end

-- Does this card hit this service? Same name, and an older version.
function Patch.hits(card: Card, service: Service): boolean
	return card.product == service.name and Patch.compare(service.version, card.fixed) < 0
end

-- How a card reads.
function Patch.describe(card: Card): string
	return `{card.product} older than {card.fixed}`
end

-- The card that hits this service, if any.
function Patch.cardFor(puzzle: Puzzle, index: number): Card?
	local service = puzzle.services[index]
	for _, card in puzzle.cards do
		if Patch.hits(card, service) then
			return card
		end
	end
	return nil
end

function Patch.affected(puzzle: Puzzle, index: number): boolean
	return Patch.cardFor(puzzle, index) ~= nil
end

-- Hit by a card under attack, and reachable from outside.
function Patch.urgent(puzzle: Puzzle, index: number): boolean
	local service = puzzle.services[index]
	if not service.outside then
		return false
	end
	for _, card in puzzle.cards do
		if card.attack and Patch.hits(card, service) then
			return true
		end
	end
	return false
end

function Patch.urgentLeft(puzzle: Puzzle, patched: Set): number
	local left = 0
	for index in puzzle.services do
		if not patched[index] and Patch.urgent(puzzle, index) then
			left += 1
		end
	end
	return left
end

function Patch.remaining(puzzle: Puzzle, patched: Set): number
	local left = 0
	for index in puzzle.services do
		if not patched[index] and Patch.affected(puzzle, index) then
			left += 1
		end
	end
	return left
end

function Patch.total(puzzle: Puzzle): number
	return Patch.remaining(puzzle, {})
end

function Patch.done(puzzle: Puzzle, patched: Set): boolean
	return Patch.remaining(puzzle, patched) == 0
end

-- What tapping a tile would do, without doing it.
function Patch.check(puzzle: Puzzle, patched: Set, index: number): Result
	if patched[index] then
		return "Already"
	elseif not Patch.affected(puzzle, index) then
		return "NotAffected"
	elseif not Patch.urgent(puzzle, index) and Patch.urgentLeft(puzzle, patched) > 0 then
		return "OutsideFirst"
	end
	return "Patched"
end

-- Taps a tile. Marks it in `patched` when the patch goes on.
function Patch.press(puzzle: Puzzle, patched: Set, index: number): Result
	local result = Patch.check(puzzle, patched, index)
	if result == "Patched" then
		patched[index] = true
	end
	return result
end

-- One short line on why a tap went wrong, for the screen.
function Patch.why(puzzle: Puzzle, patched: Set, index: number): string
	local service = puzzle.services[index]
	local result = Patch.check(puzzle, patched, index)
	if result == "OutsideFirst" then
		return "OUTSIDE AND UNDER ATTACK GOES FIRST"
	elseif result ~= "NotAffected" then
		return ""
	end
	for _, card in puzzle.cards do
		if card.product == service.name then
			return `{service.version} IS NOT OLDER THAN {card.fixed}: SAFE`
		end
	end
	return `NO CARD NAMES {service.name}`
end

local function shuffle(rng: Rng, list: { any })
	for index = #list, 2, -1 do
		local other = rng.int(1, index)
		list[index], list[other] = list[other], list[index]
	end
end

local function version(major: number, minor: number): string
	return `{major}.{minor}`
end

-- The same level and seed always make the same board.
function Patch.generate(level: number, seed: number): Puzzle
	local tier = math.clamp(math.floor(level), 1, 5)
	local shape = Patch.LEVELS[tier]
	local rng = newRng(seed + tier * 6151)

	local pool = table.clone(Patch.PAIRS)
	shuffle(rng, pool)

	-- Each card takes one name of a pair. Its twin waits for the decoy.
	local cards: { Card } = {}
	local twins: { string } = {}
	for index = 1, shape.cards do
		local pair = pool[index]
		local side = rng.int(1, 2)
		table.insert(cards, {
			product = pair[side],
			fixed = version(rng.int(2, 8), rng.int(2, 8)),
			-- The first card is under attack. At the top level the second can
			-- be too, and then it only hits tiles inside.
			attack = index == 1 or (tier >= 5 and rng.next() < 0.5),
		})
		table.insert(twins, pair[3 - side])
	end

	local services: { Service } = {}
	local used: { [string]: boolean } = {}
	-- Adds a tile, picking a version from `make` that no other tile of that name
	-- has.
	local function add(name: string, make: () -> string, outside: boolean, lookalike: Lookalike?)
		local text = make()
		for _ = 1, 50 do
			if not used[`{name} {text}`] then
				break
			end
			text = make()
		end
		used[`{name} {text}`] = true
		table.insert(services, { name = name, version = text, outside = outside, lookalike = lookalike })
	end

	-- A version the card hits. Mostly the same major, so the compare is the
	-- small number after the dot.
	local function hitVersion(card: Card): string
		local parts = Patch.parse(card.fixed)
		if rng.next() < 0.25 then
			return version(parts[1] - 1, rng.int(0, 9))
		end
		return version(parts[1], rng.int(0, parts[2] - 1))
	end
	-- A version the card does not hit, close to the line: often the fix itself.
	local function safeVersion(card: Card): string
		local parts = Patch.parse(card.fixed)
		local roll = rng.next()
		if roll < 0.45 then
			return card.fixed
		elseif roll < 0.8 then
			return version(parts[1], rng.int(parts[2] + 1, 9))
		end
		return version(parts[1] + 1, rng.int(0, 2))
	end

	-- Which card each hit belongs to. The first `urgent` face outside and
	-- belong to the card under attack. Every card hits at least one.
	local owners: { number } = {}
	local covered: { [number]: boolean } = {}
	for _ = 1, shape.urgent do
		table.insert(owners, 1)
		covered[1] = true
	end
	for index = 1, #cards do
		if not covered[index] and #owners < shape.affected then
			table.insert(owners, index)
			covered[index] = true
		end
	end
	while #owners < shape.affected do
		table.insert(owners, rng.int(1, #cards))
	end
	for index, owner in owners do
		local card = cards[owner]
		local outside = false
		if shape.ordered then
			if index <= shape.urgent then
				outside = true
			elseif not card.attack then
				outside = rng.next() < 0.5
			end
		end
		add(card.product, function()
			return hitVersion(card)
		end, outside)
	end

	for _ = 1, shape.lookalikes do
		local which = rng.int(1, #cards)
		local card = cards[which]
		local outside = shape.ordered and rng.next() < 0.7
		if rng.next() < 0.5 then
			-- A close name on a version that would be hit if the name matched.
			add(twins[which], function()
				return hitVersion(card)
			end, outside, "Name")
		else
			add(card.product, function()
				return safeVersion(card)
			end, outside, "Fixed")
		end
	end

	-- The rest are other services the cards never name.
	local others: { string } = {}
	for index = shape.cards + 1, #pool do
		table.insert(others, pool[index][rng.int(1, 2)])
	end
	local function anyVersion(): string
		return version(rng.int(1, 9), rng.int(0, 9))
	end
	local taken = 0
	while #services < shape.services do
		taken += 1
		add(others[taken], anyVersion, shape.ordered and rng.next() < 0.5)
	end

	shuffle(rng, services)
	return { services = services, cards = cards, level = tier, ordered = shape.ordered }
end

return Patch
