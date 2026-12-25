--!strict
-- AVIATION. The puzzle behind the HIDDEN DRONES screen, with nothing from Roblox
-- in it, so it can be tested outside Studio.
--
-- Every flight sends out where it is (its transponder). Real ones also bounce
-- back the radar's own beam, so a faint return shows under them as the sweep
-- passes. EON's drones hide under stolen callsigns, and only send ("ghosts", in
-- here): no return, a return somewhere else, a hop no
-- plane could make between two sweeps, or a spot right beside a real one.
--
-- Positions are on a unit scope: 0, 0 is the middle and 1 is the edge. y grows
-- downwards, like the screen.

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

export type Trick = "None" | "Silent" | "Stray" | "Jump" | "Shadow"

export type Flight = {
	callsign: string,
	isGhost: boolean,
	trick: Trick,
	x: number,
	y: number,
	vx: number, -- scope units a sweep
	vy: number,
	-- Stray: where its lone return sits, from the flight.
	strayX: number,
	strayY: number,
	-- Jump: the spots it hops between, one a sweep.
	hops: { { number } },
	partner: number, -- Shadow: the real flight it hides beside. 0 if none
	noise: number, -- makes each return wobble a little, the same everywhere
}

export type Puzzle = {
	level: number,
	flights: { Flight },
	ghosts: number,
}

-- A smaller sky, laid out for thumbs, for the short game (MiniGames/
-- Radar.luau). `space` is how far apart the flights try to be. That holds for
-- `sweeps` sweeps, and the game lets them move no longer than that.
export type Sky = { flights: number, ghosts: number, tricks: { Trick }, space: number, sweeps: number }

local Radar = {}

-- After this many sweeps everything holds still, so a slow round stays tidy.
Radar.MAX_SWEEP = 30
-- How many of each, by level 1 to 5.
Radar.FLIGHTS = { 4, 5, 6, 7, 8 }
Radar.GHOSTS = { 1, 2, 2, 3, 3 }
-- The ghost tricks each level can use. Gentle levels only use the plain ones.
local TRICKS: { { Trick } } = {
	{ "Silent" },
	{ "Silent", "Stray" },
	{ "Silent", "Stray", "Jump" },
	{ "Shadow", "Silent", "Stray", "Jump" },
	{ "Shadow", "Jump", "Stray", "Silent" },
}
Radar.TRICKS = TRICKS

local EDGE = 0.86 -- nothing sits further out than this
local SPACE = 0.24 -- how close two flights may get
local SHADOW_GAP = 0.2 -- a shadow ghost sits this far above or below its partner
local STRAY_GAP = 0.45 -- a stray return is at least this far from its flight
local HOP_GAP = 0.45 -- a hop is at least this far
local AIRLINES = { "DAL", "UAL", "AAL", "SWA", "JBU", "FDX", "UPS", "ASA", "SKW", "RPA", "PDT", "NKS" }

local function length(x: number, y: number): number
	return math.sqrt(x * x + y * y)
end

local function clampSweep(sweep: number): number
	return math.clamp(math.floor(sweep), 0, Radar.MAX_SWEEP)
end

-- A small wobble, -1 to 1, from two whole numbers. No state, so any device
-- can ask for any sweep in any order.
local function wobble(a: number, b: number): number
	local h = (a * 7919 + b * 104729 + 12345) % 2147483647
	h = (h * 48271) % 2147483647
	h = (h * 48271) % 2147483647
	return (h / 2147483647) * 2 - 1
end

-- Where the flight says it is after this many sweeps.
function Radar.at(flight: Flight, sweep: number): (number, number)
	local k = clampSweep(sweep)
	if flight.trick == "Jump" then
		local hop = flight.hops[k % #flight.hops + 1]
		return hop[1] + flight.vx * k, hop[2] + flight.vy * k
	end
	return flight.x + flight.vx * k, flight.y + flight.vy * k
end

-- Where the radar's own beam finds something for this flight, or nil.
function Radar.echo(flight: Flight, sweep: number): (number?, number?)
	local k = clampSweep(sweep)
	if flight.trick == "Silent" or flight.trick == "Jump" or flight.trick == "Shadow" then
		return nil, nil
	end
	local x, y = Radar.at(flight, k)
	if flight.trick == "Stray" then
		x += flight.strayX
		y += flight.strayY
	end
	return x + wobble(flight.noise, k) * 0.012, y + wobble(flight.noise + 1, k) * 0.012
end

local function fits(x: number, y: number): boolean
	return length(x, y) <= EDGE
end

-- Every spot it uses, sweep by sweep, stays on the scope.
local function staysOn(flight: Flight, sweeps: number?): boolean
	for k = 0, sweeps or Radar.MAX_SWEEP do
		local x, y = Radar.at(flight, k)
		if not fits(x, y) then
			return false
		end
		local ex, ey = Radar.echo(flight, k)
		if ex and ey and not fits(ex, ey) then
			return false
		end
	end
	return true
end

-- Far enough from the others at every sweep that the labels can be read: two
-- on the same height need more room side to side, for the callsign.
local function clear(flight: Flight, others: { Flight }, space: number, skip: number, sweeps: number?): boolean
	local strayRoom = if sweeps then space / 2 else space
	for index, other in others do
		if index ~= skip then
			for k = 0, sweeps or Radar.MAX_SWEEP do
				local ax, ay = Radar.at(flight, k)
				local bx, by = Radar.at(other, k)
				local dx, dy = math.abs(ax - bx), math.abs(ay - by)
				if length(dx, dy) < space or (not sweeps and dy < space * 0.55 and dx < space * 2) then
					return false
				end
				-- A stray return must not sit under someone else.
				local ex, ey = Radar.echo(flight, k)
				if ex and ey and flight.trick == "Stray" and length(ex - bx, ey - by) < strayRoom then
					return false
				end
				local ox, oy = Radar.echo(other, k)
				if ox and oy and other.trick == "Stray" and length(ox - ax, oy - ay) < strayRoom then
					return false
				end
			end
		end
	end
	return true
end

local function pickSpot(rng: any, reach: number): (number, number)
	local angle = rng.next() * math.pi * 2
	local r = math.sqrt(rng.next()) * reach
	return math.cos(angle) * r, math.sin(angle) * r
end

local function newFlight(rng: any, callsign: string, trick: Trick, reach: number?): Flight
	local x, y = pickSpot(rng, reach or EDGE - 0.15)
	local heading = rng.next() * math.pi * 2
	local speed = 0.006 + rng.next() * 0.006
	return {
		callsign = callsign,
		isGhost = trick ~= "None",
		trick = trick,
		x = x,
		y = y,
		vx = math.cos(heading) * speed,
		vy = math.sin(heading) * speed,
		strayX = 0,
		strayY = 0,
		hops = {},
		partner = 0,
		noise = rng.int(1, 100000),
	}
end

local function shuffle<T>(list: { T }, rng: any)
	for index = #list, 2, -1 do
		local other = rng.int(1, index)
		list[index], list[other] = list[other], list[index]
	end
end

function Radar.generate(seed: number, level: number, sky: Sky?): Puzzle
	local tier = math.clamp(math.floor(level), 1, 5)
	local rng = newRng(seed)
	local count, ghosts = Radar.FLIGHTS[tier], Radar.GHOSTS[tier]
	local tricks = TRICKS[tier]
	if sky then
		count, ghosts, tricks = sky.flights, sky.ghosts, sky.tricks
	end

	local used: { [string]: boolean } = {}
	local function callsign(): string
		local name = ""
		repeat
			name = AIRLINES[rng.int(1, #AIRLINES)] .. tostring(rng.int(10, 2899))
		until not used[name]
		used[name] = true
		return name
	end

	-- Real ones first, so a shadow has someone to hide beside.
	local plan: { Trick } = {}
	for _ = 1, count - ghosts do
		table.insert(plan, "None")
	end
	for pick = 1, ghosts do
		table.insert(plan, tricks[(pick - 1) % #tricks + 1])
	end

	local flights: { Flight } = {}
	local space = if sky then sky.space else SPACE
	local sweeps = if sky then sky.sweeps else nil
	local reach = if sky then EDGE - 0.03 else EDGE - 0.15
	local index = 1
	local tries = 0
	while index <= #plan do
		local trick = plan[index]
		local flight = newFlight(rng, callsign(), trick, reach)
		local skip = 0
		if trick == "Shadow" then
			-- Right above or below a real flight, flying with it.
			local partner = rng.int(1, count - ghosts)
			local mate = flights[partner]
			local side = if rng.next() < 0.5 then -1 else 1
			flight.x, flight.y = mate.x + (rng.next() - 0.5) * 0.06, mate.y + side * SHADOW_GAP
			flight.vx, flight.vy = mate.vx, mate.vy
			flight.partner = partner
			skip = partner
		elseif trick == "Stray" then
			local angle = rng.next() * math.pi * 2
			local gap = STRAY_GAP + rng.next() * 0.2
			flight.strayX, flight.strayY = math.cos(angle) * gap, math.sin(angle) * gap
		elseif trick == "Jump" then
			-- Three spots far apart. It shows up at the next one each sweep.
			local hops: { { number } } = { { flight.x, flight.y } }
			for _ = 1, 20 do
				local hx, hy = pickSpot(rng, reach)
				local isFar = true
				for _, hop in hops do
					if length(hx - hop[1], hy - hop[2]) < HOP_GAP then
						isFar = false
					end
				end
				if isFar then
					table.insert(hops, { hx, hy })
					if #hops == (if sky then 2 else 3) then
						break
					end
				end
			end
			flight.hops = hops
			flight.vx *= 0.5
			flight.vy *= 0.5
		end

		local isOk = staysOn(flight, sweeps) and clear(flight, flights, space, skip, sweeps) and (trick ~= "Jump" or #flight.hops >= 2)
		if isOk and trick == "Shadow" then
			-- Its partner is the only one it may crowd.
			local mate = flights[flight.partner]
			for k = 0, Radar.MAX_SWEEP, 2 do
				local ax, ay = Radar.at(flight, k)
				local bx, by = Radar.at(mate, k)
				if length(ax - bx, ay - by) < SHADOW_GAP * 0.8 then
					isOk = false
				end
			end
		end
		if isOk then
			table.insert(flights, flight)
			index += 1
			tries = 0
		else
			used[flight.callsign] = nil
			tries += 1
			-- A crowded scope: ask for a little less room rather than give up.
			if tries > 80 then
				tries = 0
				space *= 0.9
				if space < 0.05 then
					error("RadarPuzzle could not fit the flights")
				end
			end
		end
	end

	-- Mix them so the ghosts are not always last.
	local order: { number } = {}
	for each = 1, #flights do
		order[each] = each
	end
	shuffle(order, rng)
	local mixed: { Flight } = {}
	local where: { number } = {}
	for at, from in order do
		mixed[at] = flights[from]
		where[from] = at
	end
	for _, flight in mixed do
		if flight.partner > 0 then
			flight.partner = where[flight.partner]
		end
	end
	return { level = tier, flights = mixed, ghosts = ghosts }
end

function Radar.isGhost(puzzle: Puzzle, index: number): boolean
	local flight = puzzle.flights[index]
	return flight ~= nil and flight.isGhost
end

-- A ghost gives its callsign up and hides under a real plane's, whose return stops.
-- Nothing moves, so two consoles that are told of it keep the same picture. False
-- if it cannot: one that hops about would leave a real plane hopping.
function Radar.trade(puzzle: Puzzle, ghost: number, real: number): boolean
	local from, to = puzzle.flights[ghost], puzzle.flights[real]
	if not from or not to or not from.isGhost or to.isGhost or from.trick == "Jump" then
		return false
	end
	from.isGhost, from.trick, from.partner = false, "None", 0
	to.isGhost, to.trick, to.partner = true, "Silent", 0
	return true
end

-- True if the radar's own return sits under where the flight says it is.
-- This is the check the player makes by eye.
function Radar.confirmed(flight: Flight, sweep: number): boolean
	local x, y = Radar.at(flight, sweep)
	local ex, ey = Radar.echo(flight, sweep)
	return ex ~= nil and ey ~= nil and length(ex - x, ey - y) < 0.05
end

-- How far it moved between two sweeps, in scope units.
function Radar.hop(flight: Flight, sweep: number): number
	if sweep <= 0 then
		return 0
	end
	local ax, ay = Radar.at(flight, sweep - 1)
	local bx, by = Radar.at(flight, sweep)
	return length(bx - ax, by - ay)
end

-- Where the sweep passes a spot, as a part of a turn. The sweep starts straight
-- up and goes clockwise.
function Radar.turnAt(x: number, y: number): number
	return ((math.deg(math.atan2(y, x)) + 90) % 360) / 360
end

-- How many times a flight's tag has moved once the sweep has made this many
-- turns: a tag moves as the sweep goes over it. For two consoles that must show
-- the same picture, from one shared start time.
function Radar.sweepAt(flight: Flight, turns: number): number
	local sweep, movedAt = 0, -1
	while sweep < Radar.MAX_SWEEP do
		local at = Radar.turnAt(Radar.at(flight, sweep))
		-- The first pass over it at least half a turn after the last move.
		local from = math.max(movedAt + 0.5, 0)
		local pass = at + math.max(0, math.ceil(from - at))
		if pass > turns then
			break
		end
		sweep += 1
		movedAt = pass
	end
	return sweep
end

-- How many ghosts are still on the scope.
function Radar.left(puzzle: Puzzle, dropped: { [number]: boolean }): number
	local left = 0
	for index, flight in puzzle.flights do
		if flight.isGhost and not dropped[index] then
			left += 1
		end
	end
	return left
end

return Radar
