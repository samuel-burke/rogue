--!strict
-- The zero day puzzle, with nothing from Roblox in it so it runs outside Studio.
-- A list of the base's services and a board of advisories. Patch only what an
-- advisory really names, and the ones that face outside and are being
-- exploited now go first. Real patch triage works the same way.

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

export type Service = {
	product: string,
	version: string,
	outside: boolean, -- reachable from outside the base
}
export type Advisory = {
	id: string,
	product: string,
	-- With `below`, every version under `high` is hit. Without, `low` to
	-- `high`, both ends included.
	below: boolean,
	low: string,
	high: string,
	exploited: boolean, -- attacks seen now
	withdrawn: boolean, -- taken back: it hits nothing
}
export type Puzzle = { services: { Service }, advisories: { Advisory }, level: number }
export type Result = "Patched" | "NotAffected" | "OutsideFirst" | "Already"
export type Set = { [number]: boolean }

local Patch = {}

Patch.PRODUCTS = {
	"GATEKEEPER",
	"PUMPLINK",
	"SILOVIEW",
	"GRIDWARD",
	"RADARCAST",
	"MAILKEEP",
	"BADGEPASS",
	"COMMSHUB",
	"VAULTDB",
	"FUELMIND",
	"SKYWATCH",
	"DOORMAN",
}

type Shape = {
	services: number,
	live: number, -- advisories that stand
	withdrawn: number,
	affected: number, -- services a live advisory hits
	urgent: number, -- of those, outside and exploited now
	lookalikes: number, -- a named product on a safe version
	ranges: boolean, -- "2.0 to 2.7" as well as "below 3.1"
}
Patch.LEVELS = {
	{ services = 4, live = 2, withdrawn = 0, affected = 2, urgent = 1, lookalikes = 0, ranges = false },
	{ services = 5, live = 2, withdrawn = 0, affected = 2, urgent = 1, lookalikes = 1, ranges = false },
	{ services = 6, live = 2, withdrawn = 0, affected = 3, urgent = 1, lookalikes = 2, ranges = true },
	{ services = 7, live = 2, withdrawn = 1, affected = 3, urgent = 2, lookalikes = 2, ranges = true },
	{ services = 8, live = 3, withdrawn = 1, affected = 4, urgent = 2, lookalikes = 2, ranges = true },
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

-- Does this advisory's text cover this service? A withdrawn one still matches
-- here; `hits` is the one that counts it out.
function Patch.matches(advisory: Advisory, service: Service): boolean
	if advisory.product ~= service.product then
		return false
	end
	if advisory.below then
		return Patch.compare(service.version, advisory.high) < 0
	end
	return Patch.compare(service.version, advisory.low) >= 0 and Patch.compare(service.version, advisory.high) <= 0
end

function Patch.hits(advisory: Advisory, service: Service): boolean
	return not advisory.withdrawn and Patch.matches(advisory, service)
end

-- How the board shows an advisory's range.
function Patch.describe(advisory: Advisory): string
	if advisory.below then
		return `{advisory.product} below {advisory.high}`
	end
	return `{advisory.product} {advisory.low} to {advisory.high}`
end

function Patch.affected(puzzle: Puzzle, index: number): boolean
	local service = puzzle.services[index]
	for _, advisory in puzzle.advisories do
		if Patch.hits(advisory, service) then
			return true
		end
	end
	return false
end

-- Hit by an advisory with attacks seen now, and reachable from outside.
function Patch.urgent(puzzle: Puzzle, index: number): boolean
	local service = puzzle.services[index]
	if not service.outside then
		return false
	end
	for _, advisory in puzzle.advisories do
		if advisory.exploited and Patch.hits(advisory, service) then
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

-- What pressing a service would do, without doing it.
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

-- Presses a service. Marks it in `patched` when the patch goes on.
function Patch.press(puzzle: Puzzle, patched: Set, index: number): Result
	local result = Patch.check(puzzle, patched, index)
	if result == "Patched" then
		patched[index] = true
	end
	return result
end

-- One short line on why a press went wrong, for the screen.
function Patch.why(puzzle: Puzzle, patched: Set, index: number): string
	local service = puzzle.services[index]
	local result = Patch.check(puzzle, patched, index)
	if result == "OutsideFirst" then
		return "Patch outside and exploited first"
	elseif result ~= "NotAffected" then
		return ""
	end
	for _, advisory in puzzle.advisories do
		if advisory.product == service.product then
			if advisory.withdrawn and Patch.matches(advisory, service) then
				return `{advisory.id} was withdrawn`
			elseif advisory.below then
				return `{service.version} is not below {advisory.high}`
			else
				return `{service.version} is not in {advisory.low} to {advisory.high}`
			end
		end
	end
	return `No advisory names {service.product}`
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

type Plan = {
	advisory: Advisory,
	major: number,
	low: number, -- first minor hit
	high: number, -- last minor hit
	used: { [string]: boolean },
}

-- A new advisory on `product`. "below M.F" hits M.0 to M.(F-1).
local function makeAdvisory(rng: Rng, product: string, id: string, range: boolean): Plan
	local major = rng.int(1, 6)
	if range then
		local low = rng.int(0, 3)
		local high = low + rng.int(3, 6)
		return {
			advisory = {
				id = id,
				product = product,
				below = false,
				low = version(major, low),
				high = version(major, high),
				exploited = false,
				withdrawn = false,
			},
			major = major,
			low = low,
			high = high,
			used = {},
		}
	end
	local fixed = rng.int(2, 9)
	return {
		advisory = {
			id = id,
			product = product,
			below = true,
			low = version(major, 0),
			high = version(major, fixed),
			exploited = false,
			withdrawn = false,
		},
		major = major,
		low = 0,
		high = fixed - 1,
		used = {},
	}
end

-- A version the advisory hits, not used yet on this product.
local function hitVersion(rng: Rng, plan: Plan): string
	for _ = 1, 20 do
		local text = version(plan.major, rng.int(plan.low, plan.high))
		if not plan.used[text] then
			plan.used[text] = true
			return text
		end
	end
	for minor = plan.low, plan.high do
		local text = version(plan.major, minor)
		if not plan.used[text] then
			plan.used[text] = true
			return text
		end
	end
	return version(plan.major, plan.low)
end

-- A safe version that looks close. The two-digit ones are the trap: 3.10
-- reads like 3.1, but it is newer than 3.9.
local function safeVersion(rng: Rng, plan: Plan): string
	local options: { string } = {
		version(plan.major, plan.high + 1),
		version(plan.major, rng.int(10, 12)),
		version(plan.major + 1, rng.int(0, 2)),
	}
	if not plan.advisory.below and plan.low > 0 then
		table.insert(options, version(plan.major, plan.low - 1))
	end
	if not plan.advisory.below and plan.major > 1 then
		table.insert(options, version(plan.major - 1, 9))
	end
	-- Mostly the trap.
	local first = if rng.next() < 0.5 then 2 else rng.int(1, #options)
	for offset = 0, #options - 1 do
		local text = options[(first - 1 + offset) % #options + 1]
		if not plan.used[text] then
			plan.used[text] = true
			return text
		end
	end
	return options[2]
end

-- The same level and seed always make the same board.
function Patch.generate(level: number, seed: number): Puzzle
	local tier = math.clamp(math.floor(level), 1, 5)
	local shape = Patch.LEVELS[tier]
	local rng = newRng(seed + tier * 6151)

	local products = table.clone(Patch.PRODUCTS)
	shuffle(rng, products)
	local nextProduct = 0
	local function takeProduct(): string
		nextProduct += 1
		return products[nextProduct]
	end
	local ids: { [string]: boolean } = {}
	local function takeId(): string
		while true do
			local id = string.format("EA-%04d", rng.int(101, 989))
			if not ids[id] then
				ids[id] = true
				return id
			end
		end
	end

	local live: { Plan } = {}
	for index = 1, shape.live do
		-- From level 3 the second advisory always gives a range.
		local range = shape.ranges and (index == 2 or rng.next() < 0.4)
		table.insert(live, makeAdvisory(rng, takeProduct(), takeId(), range))
	end

	local services: { Service } = {}

	-- Which live advisory each hit service belongs to. Every advisory hits at
	-- least one; the rest are spread at random.
	local owners: { number } = {}
	for index = 1, shape.affected do
		owners[index] = if index <= #live then index else rng.int(1, #live)
	end
	shuffle(rng, owners)
	-- The first `urgent` of them face outside and their advisory is exploited.
	for index = 1, shape.urgent do
		live[owners[index]].advisory.exploited = true
	end
	for index, owner in owners do
		local plan = live[owner]
		local outside: boolean
		if index <= shape.urgent then
			outside = true
		elseif plan.advisory.exploited then
			-- Hit by an exploited advisory but inside: it can wait.
			outside = false
		else
			outside = rng.next() < 0.5
		end
		table.insert(services, { product = plan.advisory.product, version = hitVersion(rng, plan), outside = outside })
	end

	for _ = 1, shape.lookalikes do
		local plan = live[rng.int(1, #live)]
		table.insert(services, { product = plan.advisory.product, version = safeVersion(rng, plan), outside = rng.next() < 0.5 })
	end

	local board: { Advisory } = {}
	for _, plan in live do
		table.insert(board, plan.advisory)
	end
	for _ = 1, shape.withdrawn do
		-- It reads like any other, and its service sits right in its range.
		local plan = makeAdvisory(rng, takeProduct(), takeId(), shape.ranges and rng.next() < 0.5)
		plan.advisory.withdrawn = true
		plan.advisory.exploited = rng.next() < 0.5
		table.insert(board, plan.advisory)
		table.insert(services, { product = plan.advisory.product, version = hitVersion(rng, plan), outside = rng.next() < 0.5 })
	end

	while #services < shape.services do
		table.insert(services, {
			product = takeProduct(),
			version = version(rng.int(1, 9), rng.int(0, 12)),
			outside = rng.next() < 0.5,
		})
	end

	shuffle(rng, services)
	shuffle(rng, board)
	return { services = services, advisories = board, level = tier }
end

return Patch
