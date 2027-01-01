--!strict
-- How EON hides this time, and what gives it away (docs/EON_TRICKS.md). Search.luau says
-- where it goes. This says what is different about it there, so that looking for it is not
-- the same job every trip. No `game` in here: shared/HuntDay.luau asks it, server/TrickSites.luau
-- shows it, and tools/simulate_hunt.luau with NET=1 plays it.
--
--   HOW IT HIDES, at the small places (HidePlaces.luau)
--   Plain     red windows, a red lamp and smoke, as it was
--   Double    two places are lit. One is only lamps: no smoke, nothing under its shutter.
--             Whoever goes up to that one has warned it
--   FarMast   its mast stands at another place. A thin red line in the sky joins the two.
--             From the moment somebody is near the machine it sends itself out over there,
--             so the mast has to come down first, or they split up
--   Dark      nothing is lit. Every radio out there crackles, louder the nearer it is
--
--   HOW IT MOVES
--   Hop       it goes on from where the red line ends, a few seconds later, to a second
--             place. Command does not say which way: somebody has to see it
--
--   WHAT IS KNOWN, one thing with the first notch and another with each call judged right
--   or alarm beaten quickly
--   Sound     what is on the line there (Search.SOUNDS)
--   Echo      how far from the base it is: a ring on the wall, across the circle
--   Witness   what somebody saw it beside
--
-- Each has its turn before one comes back, through a whole game: HuntDay's `been` counts
-- them too, from KEY on.

local Search = require("./Search")

export type Name = "Plain" | "Double" | "FarMast" | "Dark"
export type Trick = {
	name: Name,
	other: number?, -- Search.SITES: the false one, or where its mast stands
	seconds: number?, -- FarMast: what it needs to get out
	isSprung: boolean, -- Double: somebody has been at the wrong door
}
export type Kind = "Sound" | "Echo" | "Witness"
export type Clue = {
	kind: Kind,
	word: string?, -- a key of SOUNDS or of SEEN
	from: number?, -- Echo: studs from the base, at least and at most
	to: number?,
}

local Tricks = {
	-- For trying one in Studio (server/TrickSites.luau): hidden like that from now on, and
	-- every move a hop.
	wanted = nil :: string?,
	wantsHop = false,
}

-- NUMBERS -----------------------------------------------------------------------------

local KEY = 100 -- in `been`, above any place
Tricks.NAMES = { "Double", "FarMast", "Dark", "Plain" } :: { Name }
Tricks.KINDS = { "Echo", "Witness", "Sound" } :: { Kind }
-- How near somebody has to be to know. With two lit, and with nothing lit, they have to go
-- right up to it. At the far mast they can tell which end is which.
Tricks.SEE_CLOSE, Tricks.SEE_MAST = 70, 80
Tricks.DOUBLE = { 90, 480 } -- studs between the two
Tricks.WARNED_GUARDS = 2 -- and as many drones, for the wrong door
-- The mast is over there: what it needs is the time somebody has to drive there.
Tricks.FAR_LEAST, Tricks.FAR_SPEED = 8, 45
Tricks.HEARS = 460 -- studs from which a radio crackles
Tricks.ECHO = 45 -- the ring is this wide to each side of its middle
Tricks.HOP_SECONDS = 3.5
Tricks.HOP_WIDER = 60 -- the circle grows by that much more

-- Two places that are not too far apart by road, and how far that is. From
-- tools/search_players.luau, and tests_pure/tricks.spec.luau checks it.
Tricks.PAIRS = {
	{ "TOWN HALL", "FERRY", 385 },
	{ "TOWN HALL", "LOOKOUT", 409 },
	{ "TOWN HALL", "CROSSING", 468 },
	{ "TOWN HALL", "PUMPS", 488 },
	{ "PUMPS", "DATA CENTER", 291 },
	{ "PUMPS", "TUNNEL", 559 },
	{ "LOOKOUT", "RANGER POST", 579 },
	{ "LOOKOUT", "PUMPS", 588 },
	{ "TUNNEL", "SOLAR", 565 },
	{ "SOLAR", "DAM", 344 },
	{ "CROSSING", "FERRY", 179 },
	{ "RANGER POST", "SLUICE", 667 },
	{ "BEACON", "FREIGHT", 699 },
	{ "BEACON", "TUNNEL", 713 },
} :: { { any } }

-- What stands beside each, as somebody would say it. Two of them in the country look alike,
-- so it takes the circle as well.
Tricks.SEEN = {
	CLOCK = "A clock that has stopped.",
	PIPES = "Two fat pipes, going into the ground.",
	LEGS = "A cabin on long legs, over the trees.",
	FAN = "A fan as tall as a house.",
	PANELS = "Glass panels, rows and rows of them.",
	ARM = "A signal arm, and rails.",
	BOAT = "A boat on dry land.",
	HALL = "A long hall, with fans on its roof.",
	GATES = "A house on top of a wall of concrete.",
	TRAILERS = "Trailers, in a row.",
	DISHES = "White dishes, all looking up.",
	TOWER = "A cooling tower. No steam.",
} :: { [string]: string }
local BESIDE: { [string]: string } = {
	["TOWN HALL"] = "CLOCK",
	["RANGER POST"] = "CLOCK",
	PUMPS = "PIPES",
	SLUICE = "PIPES",
	LOOKOUT = "LEGS",
	BEACON = "LEGS",
	TUNNEL = "FAN",
	SOLAR = "PANELS",
	CROSSING = "ARM",
	FERRY = "BOAT",
	["DATA CENTER"] = "HALL",
	FREIGHT = "HALL",
	DAM = "GATES",
	DEPOT = "TRAILERS",
	STATION = "DISHES",
	PLANT = "TOWER",
}

-- A PLACE ------------------------------------------------------------------------------

local function away(a: number, b: number): number
	local p, q = Search.SITES[a], Search.SITES[b]
	return math.sqrt((p.x - q.x) ^ 2 + (p.z - q.z) ^ 2)
end

function Tricks.beside(site: number): string
	return BESIDE[Search.SITES[site].name]
end
function Tricks.range(site: number): number
	local one = Search.SITES[site]
	return math.sqrt(one.x ^ 2 + one.z ^ 2)
end

-- The places its mast could stand at, with the studs of road between.
function Tricks.pairsOf(site: number): { { site: number, road: number } }
	local list = {}
	local name = Search.SITES[site].name
	for _, pair in Tricks.PAIRS do
		local other = if pair[1] == name then pair[2] elseif pair[2] == name then pair[1] else nil
		for index, one in Search.SITES do
			if one.name == other then
				table.insert(list, { site = index, road = pair[3] })
			end
		end
	end
	return list
end

-- One of those it has had least.
local function turn(random: Random, been: { [number]: number }, first: number, allowed: { boolean }): number?
	local best: { number }, least = {}, math.huge
	for index, isAllowed in allowed do
		local count = been[KEY + first + index] or 0
		if isAllowed and count < least then
			best, least = {}, count
		end
		if isAllowed and count == least then
			table.insert(best, index)
		end
	end
	return if #best == 0 then nil else best[random:NextInteger(1, #best)]
end
local function took(been: { [number]: number }, first: number, index: number)
	local key = KEY + first + index
	been[key] = (been[key] or 0) + 1
end

function Tricks.plain(): Trick
	return { name = "Plain", other = nil, seconds = nil, isSprung = false }
end

-- How it hides where it is now, once there is somebody to hide from. `left` are the places
-- the crew still thinks possible, none if they know.
function Tricks.hide(random: Random, been: { [number]: number }, site: number, left: { number }): Trick
	if not Search.SITES[site].small then
		return Tricks.plain() -- the big ones are missions of their own
	end
	local wanted = Tricks.wanted
	if wanted then
		local trick = Tricks.plain()
		Tricks.force(random, trick, site, wanted)
		return trick
	end
	local lit = {}
	for _, index in left do
		local far = if index ~= site and Search.SITES[index].small then away(site, index) else 0
		if far >= Tricks.DOUBLE[1] and far <= Tricks.DOUBLE[2] then
			table.insert(lit, index)
		end
	end
	local masts = Tricks.pairsOf(site)
	local index = turn(random, been, 0, { #lit > 0, #masts > 0, #left > 1, true }) or 4
	took(been, 0, index)
	local trick = Tricks.plain()
	trick.name = Tricks.NAMES[index]
	if trick.name == "Double" then
		trick.other = lit[random:NextInteger(1, #lit)]
	elseif trick.name == "FarMast" then
		local one = masts[random:NextInteger(1, #masts)]
		trick.other = one.site
		trick.seconds = math.round(Tricks.FAR_LEAST + one.road / Tricks.FAR_SPEED)
	end
	return trick
end

-- For trying one in Studio, and for the tests. False if it cannot be done there.
function Tricks.force(random: Random, trick: Trick, site: number, name: string): boolean
	if not Search.SITES[site].small or not table.find(Tricks.NAMES, name :: any) then
		return false
	end
	local plain = Tricks.plain()
	if name == "FarMast" then
		local masts = Tricks.pairsOf(site)
		local one = masts[random:NextInteger(1, #masts)]
		plain.other, plain.seconds = one.site, math.round(Tricks.FAR_LEAST + one.road / Tricks.FAR_SPEED)
	elseif name == "Double" then
		local least = math.huge
		for index, one in Search.SITES do
			local far = away(site, index)
			if one.small and far >= Tricks.DOUBLE[1] and far < least then
				plain.other, least = index, far
			end
		end
	end
	trick.name, trick.other, trick.seconds, trick.isSprung = name :: any, plain.other, plain.seconds, false
	return true
end

-- Where it goes through on its way, if it hops this time.
function Tricks.hop(random: Random, been: { [number]: number }, from: number, to: number): number?
	local index = turn(random, been, 20, { true, true })
	if not index then
		return nil
	end
	took(been, 20, index)
	if index == 1 and not Tricks.wantsHop then
		return nil
	end
	local straight, list = away(from, to), {}
	for site in Search.SITES do
		if site ~= from and site ~= to and away(from, site) > 120 and away(site, to) > 120 and away(from, site) + away(site, to) < straight + Search.FAR then
			table.insert(list, site)
		end
	end
	return if #list == 0 then nil else list[random:NextInteger(1, #list)]
end

-- CLUES --------------------------------------------------------------------------------

function Tricks.fits(clue: Clue, site: number): boolean
	if clue.kind == "Echo" then
		local range = Tricks.range(site)
		return range >= (clue.from or 0) and range <= (clue.to or math.huge)
	elseif clue.kind == "Witness" then
		return Tricks.beside(site) == clue.word
	end
	return Search.SITES[site].hear == clue.word
end

-- One more thing about where it is, of a kind they do not have yet. Nil if they have all.
function Tricks.clue(random: Random, been: { [number]: number }, site: number, known: { Clue }): Clue?
	local allowed = {}
	for index, kind in Tricks.KINDS do
		allowed[index] = true
		for _, one in known do
			if one.kind == kind then
				allowed[index] = false
			end
		end
	end
	local index = turn(random, been, 10, allowed)
	if not index then
		return nil
	end
	took(been, 10, index)
	local kind = Tricks.KINDS[index]
	if kind == "Echo" then
		-- Never with it in the very middle for sure.
		local middle = Tricks.range(site) + random:NextNumber(-0.8, 0.8) * Tricks.ECHO
		return { kind = kind, word = nil, from = math.round(middle - Tricks.ECHO), to = math.round(middle + Tricks.ECHO) }
	end
	return { kind = kind, word = if kind == "Witness" then Tricks.beside(site) else Search.SITES[site].hear, from = nil, to = nil }
end

-- The places that do not agree with what they know.
function Tricks.against(clues: { Clue }): { [number]: boolean }
	local list: { [number]: boolean } = {}
	for _, clue in clues do
		for site in Search.SITES do
			if not Tricks.fits(clue, site) then
				list[site] = true
			end
		end
	end
	return list
end

-- What command says about it. A fact, never what to do.
function Tricks.says(clue: Clue): string
	if clue.kind == "Echo" then
		return `It answers from {math.round(((clue.from or 0) + (clue.to or 0)) / 20) * 10} studs out.`
	elseif clue.kind == "Witness" then
		return `Somebody saw red light. Beside it: {string.lower(string.sub(Tricks.SEEN[clue.word or ""] or "", 1, 1))}{string.sub(Tricks.SEEN[clue.word or ""] or "", 2)}`
	end
	return `On the line: {string.lower(Search.SOUNDS[clue.word or ""] or "")}`
end

-- And about how it hides.
Tricks.SAYS = {
	Double = "Two places are lit. Only one of them is warm.",
	FarMast = "There is a red line over the country, from one roof to another.",
	Dark = "No lights out there. But every radio crackles.",
} :: { [Name]: string }
Tricks.WARNED = "Only lamps in there. Now it knows you are coming."

-- How loud a radio crackles that far from it, 0 to 1.
function Tricks.crackle(far: number): number
	return math.clamp(1 - far / Tricks.HEARS, 0, 1) ^ 1.6
end

-- A NEW GAME --------------------------------------------------------------------------

-- What was had in the last game has had its turn, so the next one begins with the rest.
function Tricks.carry(last: { [number]: number }?): { [number]: number }
	local been: { [number]: number } = {}
	for key, count in last or {} do
		been[key] = math.clamp(count, 0, 1)
	end
	-- If all of a kind have had a turn, they all start again.
	for first, size in { [0] = #Tricks.NAMES, [10] = #Tricks.KINDS, [20] = 2 } do
		local had = 0
		for index = 1, size do
			had += been[KEY + first + index] or 0
		end
		if had == size then
			for index = 1, size do
				been[KEY + first + index] = nil
			end
		end
	end
	return been
end

return Tricks
