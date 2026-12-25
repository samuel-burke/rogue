--!strict
-- How far EON has the world, as rules only. The computer on the command table and the big
-- wall both draw what this says (client/WarMap.luau), so they always agree.
--
-- Samuel, Dec 24: "We already have the blue map but it does not really mean anything since
-- it's just blue or red. Instead of like a more gradual takeover or showing where the
-- attack is coming from."
--
--   The front    EON goes from region to region, always to a neighbour of one it has. It
--                gets further through every day. A day won throws it back, a day lost and
--                a worn base help it on, and every pulled plug costs it some ground
--   The systems  each of the five watches over a part of the world. An alarm there makes
--                that part contested, more so as the clock runs down. If EON gets the
--                system it has all of them, until it is taken back
--   The attacks  every alarm comes out of a city that EON has, the same one on every
--                screen, and gets to the base when its clock is out
--
-- Everything is worked out from what the round already shares, with nothing left to
-- chance, so nobody has to be told. No `game` in here.

local HuntDay = require("./HuntDay")
local Silo = require("./Silo")
local WorldMap = require("./WorldMap")

export type State = "Free" | "Contested" | "Eon"
-- hold: how much of it EON has, 0 to 1.
export type Region = { state: State, hold: number }
export type Alarm = { id: string, site: string, endsAt: number, seconds: number, isRetake: boolean, isTried: boolean }
export type City = { name: string, region: string, x: number, y: number }
export type Attack = { id: string, site: string, city: City, endsAt: number, seconds: number }
export type Facts = {
	state: string, -- the round's State
	day: number,
	wins: number,
	losses: number,
	integrity: number,
	owned: { [string]: boolean },
	pulled: number, -- plugs, today
	silo: string?, -- its stage
	endsAt: number, -- of the day
	now: number,
	alarms: { Alarm },
	-- Between two games: how the last one went.
	last: string?,
}
export type World = { regions: { [string]: Region }, held: number, attacks: { Attack } }

local WorldWar = {}

-- TUNE HERE. All in regions.
WorldWar.START = 6 -- it has these when the first day begins: the stations that went first
WorldWar.DAY = 7 -- more by the end of a day
WorldWar.WON, WorldWar.LOST = 1, 8 -- what is left of that the next morning
local WORN = 4 -- with nothing left of the base
local PLUG = 1.5 -- back, for each one pulled
local FRONT = 3 -- so many at once are on their way

-- The order they go in. Every one but the first two is a neighbour of one before it. The
-- base is in the last one, and EON never quite has that while the base stands.
WorldWar.ORDER = {
	"Western Europe", "Eastern Asia", "Northern Europe", "Southern Europe", "China", "South-Eastern Asia",
	"Eastern Europe", "Northern Africa", "Western Asia", "Russia", "Greenland", "Southern Asia", "Central Asia",
	"Western Africa", "India", "Middle Africa", "Melanesia", "Eastern Africa", "Australia", "Brazil",
	"Southern Africa", "Australia and New Zealand", "South America", "Central America", "Caribbean", "Canada",
	"United States",
}
WorldWar.HOME = "United States"
-- Somewhere in the desert in the west of it, off the grid.
WorldWar.BASE = { x = 592, y = 198 }

-- Over land, or a short way over water.
WorldWar.NEIGHBOURS = {
	{ "Western Europe", "Northern Europe" }, { "Western Europe", "Southern Europe" }, { "Western Europe", "Eastern Europe" },
	{ "Southern Europe", "Eastern Europe" }, { "Southern Europe", "Northern Africa" }, { "Southern Europe", "Western Asia" },
	{ "Northern Europe", "Russia" }, { "Northern Europe", "Greenland" }, { "Eastern Europe", "Russia" }, { "Eastern Asia", "Russia" },
	{ "Eastern Asia", "China" }, { "China", "South-Eastern Asia" }, { "China", "India" }, { "China", "Central Asia" }, { "China", "Russia" },
	{ "Central Asia", "Russia" }, { "Central Asia", "Southern Asia" }, { "Western Asia", "Southern Asia" }, { "Western Asia", "Northern Africa" },
	{ "Southern Asia", "India" }, { "Northern Africa", "Western Africa" }, { "Northern Africa", "Middle Africa" }, { "Northern Africa", "Eastern Africa" },
	{ "Western Africa", "Middle Africa" }, { "Middle Africa", "Eastern Africa" }, { "Middle Africa", "Southern Africa" },
	{ "Eastern Africa", "Southern Africa" }, { "Western Africa", "Brazil" }, { "South-Eastern Asia", "Melanesia" }, { "South-Eastern Asia", "Australia" },
	{ "Melanesia", "Australia" }, { "Australia", "Australia and New Zealand" }, { "Brazil", "South America" }, { "South America", "Central America" },
	{ "Central America", "Caribbean" }, { "Greenland", "Canada" }, { "Central America", "United States" }, { "Canada", "United States" },
}

-- Which part of the world each system keeps. Nobody keeps the country the base is in but
-- the base.
WorldWar.SYSTEMS = {
	POWER = { "Western Europe", "Northern Europe", "Southern Europe", "Eastern Europe", "Western Asia" },
	WATER = { "Northern Africa", "Western Africa", "Middle Africa", "Eastern Africa", "Southern Africa" },
	FOOD = { "Canada", "Greenland", "Central America", "Caribbean", "Brazil", "South America" },
	AVIATION = { "Eastern Asia", "South-Eastern Asia", "Melanesia", "Australia", "Australia and New Zealand" },
	SILOS = { "Russia", "China", "Central Asia", "Southern Asia", "India" },
} :: { [string]: { string } }

-- On the map wall's pixels, like WorldMap.luau.
WorldWar.CITIES = {
	{ name = "Paris", region = "Western Europe", x = 849, y = 167 },
	{ name = "Berlin", region = "Western Europe", x = 873, y = 157 },
	{ name = "Tokyo", region = "Eastern Asia", x = 1148, y = 202 },
	{ name = "Seoul", region = "Eastern Asia", x = 1121, y = 197 },
	{ name = "London", region = "Northern Europe", x = 844, y = 160 },
	{ name = "Stockholm", region = "Northern Europe", x = 883, y = 136 },
	{ name = "Madrid", region = "Southern Europe", x = 836, y = 190 },
	{ name = "Rome", region = "Southern Europe", x = 871, y = 186 },
	{ name = "Beijing", region = "China", x = 1097, y = 191 },
	{ name = "Chengdu", region = "China", x = 1070, y = 214 },
	{ name = "Bangkok", region = "South-Eastern Asia", x = 1063, y = 253 },
	{ name = "Jakarta", region = "South-Eastern Asia", x = 1077, y = 297 },
	{ name = "Kyiv", region = "Eastern Europe", x = 910, y = 163 },
	{ name = "Cairo", region = "Northern Africa", x = 912, y = 216 },
	{ name = "Algiers", region = "Northern Africa", x = 851, y = 200 },
	{ name = "Ankara", region = "Western Asia", x = 916, y = 191 },
	{ name = "Riyadh", region = "Western Asia", x = 946, y = 228 },
	{ name = "Moscow", region = "Russia", x = 926, y = 147 },
	{ name = "Novosibirsk", region = "Russia", x = 1025, y = 149 },
	{ name = "Yakutsk", region = "Russia", x = 1126, y = 127 },
	{ name = "Nuuk", region = "Greenland", x = 733, y = 117 },
	{ name = "Tehran", region = "Southern Asia", x = 956, y = 202 },
	{ name = "Karachi", region = "Southern Asia", x = 990, y = 226 },
	{ name = "Astana", region = "Central Asia", x = 999, y = 161 },
	{ name = "Tashkent", region = "Central Asia", x = 995, y = 188 },
	{ name = "Lagos", region = "Western Africa", x = 851, y = 269 },
	{ name = "Dakar", region = "Western Africa", x = 808, y = 251 },
	{ name = "Delhi", region = "India", x = 1012, y = 219 },
	{ name = "Mumbai", region = "India", x = 1003, y = 241 },
	{ name = "Kinshasa", region = "Middle Africa", x = 878, y = 293 },
	{ name = "Port Moresby", region = "Melanesia", x = 1162, y = 298 },
	{ name = "Nairobi", region = "Eastern Africa", x = 924, y = 286 },
	{ name = "Sydney", region = "Australia", x = 1172, y = 360 },
	{ name = "Perth", region = "Australia", x = 1097, y = 355 },
	{ name = "Sao Paulo", region = "Brazil", x = 743, y = 335 },
	{ name = "Manaus", region = "Brazil", x = 713, y = 290 },
	{ name = "Cape Town", region = "Southern Africa", x = 885, y = 359 },
	{ name = "Wellington", region = "Australia and New Zealand", x = 1226, y = 376 },
	{ name = "Buenos Aires", region = "South America", x = 716, y = 362 },
	{ name = "Lima", region = "South America", x = 677, y = 309 },
	{ name = "Mexico City", region = "Central America", x = 628, y = 240 },
	{ name = "Havana", region = "Caribbean", x = 673, y = 236 },
	{ name = "Vancouver", region = "Canada", x = 578, y = 164 },
	{ name = "Toronto", region = "Canada", x = 671, y = 179 },
	{ name = "New York", region = "United States", x = 682, y = 189 },
	{ name = "Los Angeles", region = "United States", x = 588, y = 205 },
} :: { City }

-- Where the missiles go.
WorldWar.TARGETS = { "New York", "London", "Moscow", "Cairo", "Delhi", "Beijing", "Tokyo", "Sydney", "Lagos", "Sao Paulo" }

local PLACE: { [string]: number } = {}
for index, name in WorldWar.ORDER do
	PLACE[name] = index
end

local DEAL: { [string]: number } = { POWER = 0, WATER = 1, FOOD = 2, AVIATION = 3, SILOS = 4 }

function WorldWar.city(name: string): City
	for _, city in WorldWar.CITIES do
		if city.name == name then
			return city
		end
	end
	error(`no city called {name}`)
end

-- The neighbour that EON comes from into this one. Nil for where it began.
function WorldWar.from(region: string): string?
	local best: string? = nil
	for _, pair in WorldWar.NEIGHBOURS do
		local other = if pair[1] == region then pair[2] elseif pair[2] == region then pair[1] else nil
		if other and PLACE[other] < PLACE[best or region] then
			best = other
		end
	end
	return best
end

-- How much of the day has gone at this time, 0 to 1.
local function dayGone(facts: Facts, at: number): number
	if facts.state == "Assault" then
		return math.clamp(1 - (facts.endsAt - at) / HuntDay.SECONDS, 0, 1)
	elseif facts.state == "Quiet" then
		return 0
	elseif facts.state == "Result" then
		-- Until the day is counted.
		return if facts.day > facts.wins + facts.losses then 1 else 0
	end
	return 1 -- the last night
end

-- How many regions the front has passed, by the days and the clock alone.
local function reach(facts: Facts, at: number): number
	return WorldWar.START + facts.wins * WorldWar.WON + facts.losses * WorldWar.LOST + dayGone(facts, at) * WorldWar.DAY
end

-- The same number for the same words, on every machine.
local function hash(text: string): number
	local value = 5381
	for index = 1, #text do
		value = (value * 33 + string.byte(text, index)) % 4294967296
	end
	-- Mixed again, so that words with one letter between them end far apart.
	value = bit32.bxor(value, bit32.rshift(value, 15))
	value = (value % 65536 * 40503 + value // 65536) % 4294967296
	return bit32.bxor(value, bit32.rshift(value, 13))
end

-- Where an alarm comes from: a city in a region that the front had passed when it began.
-- Each city has its own number for this alarm and the highest one has it, so it stays
-- the same one while the front goes on. The cities are dealt out over the five systems,
-- so two alarms never come from the same one.
function WorldWar.origin(facts: Facts, alarm: Alarm): City
	local most = math.max(1, math.floor(reach(facts, alarm.endsAt - alarm.seconds)))
	local deal = DEAL[alarm.site]
	local best, highest = WorldWar.CITIES[1], -1
	for index, city in WorldWar.CITIES do
		local isIn = PLACE[city.region] <= most and city.region ~= WorldWar.HOME and (not deal or index % 5 == deal)
		local value = if isIn then hash(`{alarm.id} {city.name}`) else -1
		if value > highest then
			best, highest = city, value
		end
	end
	return best
end

function WorldWar.isOver(facts: Facts): boolean
	return facts.integrity <= 0 or facts.silo == "Gone"
end

-- `known` keeps where each alarm came from, for as long as it is on.
function WorldWar.read(facts: Facts, known: { [string]: City }?): World
	local hold: { [string]: number } = {}
	local function atLeast(name: string, share: number)
		hold[name] = math.max(hold[name] or 0, share)
	end

	local steady = WorldWar.START + facts.wins * WorldWar.WON + facts.losses * WorldWar.LOST
	local far = math.max(steady, reach(facts, facts.now) + (1 - math.clamp(facts.integrity, 0, 100) / 100) * WORN - facts.pulled * PLUG)
	for index, name in WorldWar.ORDER do
		hold[name] = math.clamp((far - index + FRONT) / FRONT, 0, 1)
	end

	local origins: { [string]: City } = known or {}
	local isLive: { [string]: boolean } = {}
	local attacks: { Attack } = {}
	for _, alarm in facts.alarms do
		if alarm.isRetake then
			continue
		end
		isLive[alarm.id] = true
		local city = origins[alarm.id] or WorldWar.origin(facts, alarm)
		origins[alarm.id] = city
		table.insert(attacks, { id = alarm.id, site = alarm.site, city = city, endsAt = alarm.endsAt, seconds = alarm.seconds })
		for _, name in WorldWar.SYSTEMS[alarm.site] or {} do
			atLeast(name, 0.05 + 0.9 * WorldWar.along(attacks[#attacks], facts.now))
		end
	end
	for id in origins do
		if not isLive[id] then
			origins[id] = nil
		end
	end

	local isOpen = facts.silo ~= nil and facts.silo ~= "Shut"
	for site, names in WorldWar.SYSTEMS do
		if facts.owned[site] or (site == Silo.SITE and isOpen) then
			for _, name in names do
				hold[name] = 1
			end
		end
	end
	for _, alarm in facts.alarms do
		-- Somebody is getting it back right now.
		if alarm.isRetake and alarm.isTried and facts.owned[alarm.site] then
			for _, name in WorldWar.SYSTEMS[alarm.site] or {} do
				hold[name] = 0.5
			end
		end
	end
	for _, attack in attacks do
		hold[attack.city.region] = 1
	end
	if isOpen then
		atLeast(WorldWar.HOME, 0.4)
	end
	hold[WorldWar.HOME] = math.min(hold[WorldWar.HOME], 0.8)

	local isAll = if WorldWar.isOver(facts) or facts.last == "Lost" then 1 elseif facts.last == "Won" then 0 else nil
	local regions: { [string]: Region } = {}
	local held = 0
	for _, name in WorldWar.ORDER do
		local share = isAll or hold[name]
		held += if share >= 1 then 1 else 0
		regions[name] = { state = if share >= 1 then "Eon" elseif share > 0 then "Contested" else "Free", hold = share }
	end
	return { regions = regions, held = held, attacks = attacks }
end

-- How far an attack has come, 0 at its city and 1 at the base.
function WorldWar.along(attack: { endsAt: number, seconds: number }, now: number): number
	return math.clamp(1 - (attack.endsAt - now) / math.max(attack.seconds, 1), 0, 1)
end

-- How far the missiles are drawn on their way before they have left.
function WorldWar.launch(left: number): number
	local whole = 0
	for _, seconds in Silo.TRIES do
		whole += seconds
	end
	return math.clamp(1 - left / whole, 0, 1) * 0.9
end

-- The way from one place to another as x, y pairs, bent upwards by `lift` of its length.
function WorldWar.arc(x1: number, y1: number, x2: number, y2: number, lift: number, steps: number): { number }
	local points = table.create((steps + 1) * 2)
	local high = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) * lift
	for step = 0, steps do
		local t = step / steps
		table.insert(points, x1 + (x2 - x1) * t)
		table.insert(points, y1 + (y2 - y1) * t - 4 * high * t * (1 - t))
	end
	return points
end

-- The land as squares, so that a region can change a square at a time. In every region
-- the first ones are the nearest to where EON comes from.
function WorldWar.squares(pitch: number): { [string]: { { number } } }
	local taken: { [string]: { { number } } } = {}
	local middle: { [string]: { number } } = {}
	for _, region in WorldMap do
		local list = {}
		local sumX, sumY = 0, 0
		for y = 0, 480, pitch do
			-- The boxes of the map are rows, 5 high.
			local spans: { [number]: number } = {}
			for _, box in region.fills do
				local tall = math.min(box[2] + box[4], y + pitch) - math.max(box[2], y)
				if tall > 0 then
					for column = math.floor(box[1] / pitch), math.floor((box[1] + box[3]) / pitch) do
						local wide = math.min(box[1] + box[3], (column + 1) * pitch) - math.max(box[1], column * pitch)
						spans[column] = (spans[column] or 0) + math.max(0, wide) * tall
					end
				end
			end
			for column, land in spans do
				if land >= pitch * pitch * 0.42 then
					table.insert(list, { column * pitch, y })
					sumX += column * pitch
					sumY += y
				end
			end
		end
		if #list == 0 then
			-- Too small for that, but it is there.
			local box = region.fills[1]
			sumX, sumY = math.floor(box[1] / pitch) * pitch, math.floor(box[2] / pitch) * pitch
			list[1] = { sumX, sumY }
		end
		taken[region.name] = list
		middle[region.name] = { sumX / #list, sumY / #list }
	end
	for name, list in taken do
		local at = middle[WorldWar.from(name) or name]
		table.sort(list, function(a, b)
			local da, db = (a[1] - at[1]) ^ 2 + (a[2] - at[2]) ^ 2, (b[1] - at[1]) ^ 2 + (b[2] - at[2]) ^ 2
			if da ~= db then
				return da < db
			end
			return if a[1] ~= b[1] then a[1] < b[1] else a[2] < b[2]
		end)
	end
	return taken
end

return WorldWar
