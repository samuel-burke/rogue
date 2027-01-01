--!strict
-- Where EON is on the wide map, how it moves, and what a crew can know about it
-- (docs/EON_MOVES.md). Samuel, Dec 24: "Eon continues to move around the map and hide in
-- different data centers computers etc." And: "Finding and getting plugs needs to be hard
-- and different each time."
--
--   PLACES   the three big hideouts, each a mission of its own (Hideouts.luau), and the
--            small ones of HidePlaces.luau, where only one plug can be pulled
--   MOVES    it stays a while and goes on to one nearby. Once two plugs are in reach it
--            goes to a big one and digs in there
--   CIRCLE   the trace puts a circle on the map and EON is always in it. Every dot
--            makes it smaller. When it moves the circle grows again, and a red line
--            across the sky shows which way it went
--   SOUND    a quick win, or a call judged right, and something is heard on the line:
--            water, bells, wind, a hum, engines. Few places in a circle sound the same
--   LIGHTS   out there, the place it is in has red windows, a red lamp on top and smoke.
--            All the others are dark. Whoever sees it has found it
--
-- shared/HuntDay.luau asks this and tools/simulate_hunt.luau plays it. No `game` in here.

local HidePlaces = require("./HidePlaces")

export type Site = {
	part: string, -- whose way over the water leads there: "FUEL", "GUIDANCE", "KEYS", or "NEAR" for none
	name: string,
	x: number,
	z: number,
	hear: string,
	bank: HidePlaces.Bank,
	small: number?, -- which of HidePlaces.LIST
}
export type Fix = { x: number, z: number, r: number }

local Search = {}

-- NUMBERS ---------------------------------------------------------------------------

-- How large the circle is, by dots of the trace. A small one holds one place.
-- There are sixteen places now, so it stays wider than it was with twelve: a circle alone
-- leaves two to four of them, and what else is known (Tricks.luau) says which.
Search.REACH = { 360, 345, 330, 315, 300, 290, 280, 270, 260, 250, 240, 230 }
Search.GROWS = 100 -- by that much when it moves
Search.WIDEST = 380
Search.FAR = 520 -- it goes no further than this at once
Search.NEIGHBOURS = 4 -- but always to one of so many at least: the south is wide
-- How long it stays, in seconds.
-- A shorter stay at the small ones only helps EON: the best crews then lose it one game more
-- in ten.
-- At a big one it waits, or the three missions hardly ever come up: with 95 seconds four
-- trips in five went to a small one (tools/simulate_hunt.luau with NET=1, repeats).
Search.STAYS_SMALL, Search.STAYS_BIG = 75, 190
Search.STAYS_ALONE = 20 -- more
Search.STAYS_RUNNER = 0.6 -- times that, on the day it never rests
Search.DUG_IN = 1.6 -- times that, in a big one with two plugs in reach
Search.WARNS = 20 -- before it goes, if they know where it is
-- With somebody on the way it stays at least this long, and once they see it, it does not
-- move by itself any more (shared/Catch.luau).
Search.STAYS_OUT = 60
-- How near somebody has to be to see its lights.
Search.SEE_SMALL, Search.SEE_BIG = 115, 150

Search.SOUNDS = {
	WATER = "Running water.",
	BELLS = "A bell.",
	WIND = "Wind in the wires.",
	HUM = "A deep hum.",
	ENGINES = "Engines.",
} :: { [string]: string }

-- The big ones first and in this order: HuntDay.SITES. They stand on the wall where
-- HuntMap.MARKS has them.
Search.SITES = {
	{ part = "FUEL", name = "DEPOT", x = -560, z = 30, hear = "ENGINES", bank = "West" },
	{ part = "GUIDANCE", name = "STATION", x = -560, z = 366, hear = "WIND", bank = "West" },
	{ part = "KEYS", name = "PLANT", x = 500, z = 10, hear = "HUM", bank = "East" },
} :: { Site }
for index, place in HidePlaces.LIST do
	local bank = HidePlaces.bank(place.x, place.z)
	table.insert(Search.SITES, {
		part = if bank == "Near" then "NEAR" elseif bank == "East" then "KEYS" elseif place.z < 236 then "FUEL" else "GUIDANCE",
		name = place.name,
		x = place.x,
		z = place.z,
		hear = place.hear,
		bank = bank,
		small = index,
	})
end

-- WHERE IT GOES -----------------------------------------------------------------------

local function away(a: Site, b: Site): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

-- One of those it has been to least.
local function pick(random: Random, list: { number }, been: { [number]: number }): number
	local best, least = {}, math.huge
	for _, index in list do
		local count = been[index] or 0
		if count < least then
			best, least = {}, count
		end
		if count == least then
			table.insert(best, index)
		end
	end
	return best[random:NextInteger(1, #best)]
end

-- The ones within reach of it, or the nearest few. `fits` says which count at all.
local function reach(from: number, least: number, fits: (site: Site) -> boolean): { number }
	local here = Search.SITES[from]
	local list: { number } = {}
	for index, site in Search.SITES do
		if index ~= from and fits(site) then
			table.insert(list, index)
		end
	end
	table.sort(list, function(a, b)
		return away(here, Search.SITES[a]) < away(here, Search.SITES[b])
	end)
	for index = #list, least + 1, -1 do
		if away(here, Search.SITES[list[index]]) > Search.FAR then
			table.remove(list, index)
		end
	end
	return list
end

-- In the morning. The first day of a game begins in a small one without a jump.
function Search.first(random: Random, been: { [number]: number }, number: number): number
	local list = {}
	for index, site in Search.SITES do
		if number > 1 or (site.small and site.bank == "Near" and math.abs(site.x) < 300) then
			table.insert(list, index)
		end
	end
	return pick(random, list, been)
end

-- After a trip: out of a small one into a big one, and the other way round.
function Search.after(random: Random, from: number, been: { [number]: number }): number
	local isBig = Search.SITES[from].small ~= nil
	local list = {}
	for index, site in Search.SITES do
		if index ~= from and (site.small == nil) == isBig then
			table.insert(list, index)
		end
	end
	return pick(random, list, been)
end

-- When it has stayed long enough. `wantsBig` with two plugs in reach.
function Search.next(random: Random, from: number, been: { [number]: number }, wantsBig: boolean): number
	local list = reach(from, if wantsBig then #Search.SITES else Search.NEIGHBOURS, function(site: Site)
		return not wantsBig or site.small == nil
	end)
	return pick(random, list, been)
end

-- With somebody out there: a small one not far off that it has been to least. They can go
-- straight on after it. On the same side of the water if there are two to choose from, or it
-- would only go to and fro between them. The bridges stand.
function Search.flee(random: Random, from: number, been: { [number]: number }): number
	local bank = Search.SITES[from].bank
	local list = reach(from, 0, function(site: Site)
		return site.small ~= nil and site.bank == bank
	end)
	if #list < 2 then
		list = reach(from, 3, function(site: Site)
			return site.small ~= nil
		end)
	end
	return pick(random, list, been)
end

function Search.stays(site: number, crew: number, isRunner: boolean, isDugIn: boolean): number
	local isSmall = Search.SITES[site].small ~= nil
	return ((if isSmall then Search.STAYS_SMALL else Search.STAYS_BIG) + (if crew == 1 then Search.STAYS_ALONE else 0))
		* (if isRunner then Search.STAYS_RUNNER else 1)
		* (if isDugIn and not isSmall then Search.DUG_IN else 1)
end

-- WHAT IS KNOWN ------------------------------------------------------------------------

function Search.isInside(fix: Fix, site: Site): boolean
	return (site.x - fix.x) ^ 2 + (site.z - fix.z) ^ 2 <= fix.r * fix.r
end

-- A circle of that size somewhere around it, never with it in the very middle for sure,
-- and inside the one before if there was one.
local function around(random: Random, site: Site, r: number, old: Fix?): Fix
	for _ = 1, 24 do
		local turn, far = random:NextNumber() * math.pi * 2, 0.85 * r * math.sqrt(random:NextNumber())
		-- The country is wide and not deep.
		local x, z = site.x + math.cos(turn) * far, site.z + math.sin(turn) * far * 0.6
		if not old or math.sqrt((x - old.x) ^ 2 + (z - old.z) ^ 2) <= old.r - r then
			return { x = x, z = z, r = r }
		end
	end
	-- Straight towards it, just far enough.
	local before = old :: Fix
	local dx, dz = site.x - before.x, site.z - before.z
	local far = math.sqrt(dx * dx + dz * dz)
	local step = if far > 0 then math.min(1, (before.r - r) / far) else 0
	return { x = before.x + dx * step, z = before.z + dz * step, r = r }
end

-- One more dot, or the same as before after it has moved: smaller, if that is any smaller.
function Search.tighten(random: Random, fix: Fix?, site: number, dots: number): Fix?
	if dots < 1 then
		return fix
	end
	local r = Search.REACH[math.min(dots, #Search.REACH)]
	if fix and fix.r <= r then
		return fix
	end
	return around(random, Search.SITES[site], r, fix)
end

-- It has moved.
function Search.widen(random: Random, fix: Fix?, site: number): Fix?
	return if fix then around(random, Search.SITES[site], math.min(Search.WIDEST, fix.r + Search.GROWS), nil) else nil
end

-- The places it cannot be at. What was heard only counts here with `isTold`: on the first
-- day the wall works it out for them, after that they do.
function Search.out(fix: Fix?, heard: string?, isTold: boolean): { number }
	local list = {}
	for index, site in Search.SITES do
		if (fix and not Search.isInside(fix, site)) or (isTold and heard and site.hear ~= heard) then
			table.insert(list, index)
		end
	end
	return list
end

-- Which way it went, in a word.
function Search.way(from: number, to: number): string
	local a, b = Search.SITES[from], Search.SITES[to]
	local dx, dz = b.x - a.x, b.z - a.z
	return if math.abs(dx) >= math.abs(dz) then (if dx > 0 then "east" else "west") elseif dz > 0 then "south" else "north"
end

return Search
