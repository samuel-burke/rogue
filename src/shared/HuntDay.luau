--!strict
-- One hunting day, as rules only. The crew does not wait for EON: it hunts it.
--
-- On the wide map EON is at one of many places and keeps moving between them, and the
-- trace is a circle round it (`net` in the options, Search.luau). Without it:
--
--   TRACE    EON runs from a machine hidden at one of three places. Every alarm
--            the crew beats adds a dot to the trace, a quick one two. Four dots
--            are a notch. The first notch says where it is
--   CHOOSE   each notch is one plug that can be pulled there. Go now for one, or
--            stay for two or three. EON feels the trace and hits harder with each
--            notch, and an alarm that is lost takes a dot away again
--   RAID     drive out, find the plugs, get them out, carry the core home.
--            It only counts at home. Then EON hides somewhere new
--   DOUBT    calls come in. Some are EON (HuntOrder.luau)
--
-- EON has three plugs, and each one is something it can do (names: PlugNames.luau):
--   STRIKE   it hits two consoles at once, and harder. Without it, one at a time
--   RADAR    guides its drones. Without it no bombers, and one guard less
--   COMMS    it can sound like command. Without it every call is true
-- Pull all three before dark and the day is won.
--
-- A game is a few of these in a row (Campaign.luau), and no two play alike:
--   First     the hunt as it is
--   Silence   EON has cut the line. Nothing is traced until the crew has mended it,
--             from two places at once (`linked`). And it knows more about command
--   Runner    it does not sit still. Found, it packs up and goes after a while, so
--             waiting for more plugs has an end
--   Siege     it comes to the base: the garage door, the water, what the building
--             has in it (`troubleOver`). No bombers
--
-- A system that EON gets (`failed`) is EON's until somebody takes it back at its
-- console. As long as it has one the base bleeds, and what it still has at the end
-- of a day it has in the morning.
--
-- And it learns from every trip that works (Habits.luau): a road, a number of plugs or
-- a first plug that the crew uses again is what it is ready for.
--
-- server/Hunt.luau feeds this what happens and does what comes back. The same
-- file runs in tools/simulate_hunt.luau, so what the simulator says is about the
-- game itself. No `game` in here.

local Days = require("./Days")
local Habits = require("./Habits")
local Nerve = require("./Nerve")
local HuntOrder = require("./HuntOrder")
local Search = require("./Search")
local Silo = require("./Silo")
local Tricks = require("./Tricks")

export type Plug = "STRIKE" | "RADAR" | "COMMS"
export type Stage = "Hold" | "Strike" | "Over"
export type Tone = "Good" | "Bad" | "Plain"
export type Kind = "First" | "Silence" | "Runner" | "Siege"
export type Trouble = "Siege" | "Flood" | "Cell" | "Cable" | "Gale" | "Eye" | "Raid"
export type Options = {
	kind: Kind?,
	number: number?, -- which day of the game it is
	held: { string }?, -- systems EON had when the last one ended
	base: number?, -- what the base starts with
	gap: number?, -- how hard the crew wants it: times the quiet between waves
	harm: number?, -- and times what the base loses
	been: { [number]: number }?, -- `been` of the day before
	nerve: Nerve.Nerve?, -- how seriously it takes them. Goes on from day to day
	isTraced: boolean?, -- the attack before the day was stopped: one dot (server/Hunt.luau)
	mind: Habits.Mind?, -- what EON has learned so far. Goes on learning
	opening: string?, -- how it begins (DayPlan.luau), "Console" if it does not say
	hasRoads: boolean?, -- there are two ways to every place
	net: boolean?, -- it moves about between all the places of Search.luau
}
export type Effect =
	{ kind: "Alarm", site: string, game: string, level: number, seconds: number, isDuo: boolean }
	| { kind: "Bomber" }
	| { kind: "Spy" }
	| { kind: "Trouble", trouble: Trouble }
	| { kind: "Link" } -- the line is dead: somebody has to mend it
	| { kind: "Order", order: HuntOrder.Order }
	| { kind: "OrderOver" }
	| { kind: "Board", board: HuntOrder.Board }
	| { kind: "Found", place: string } -- the way there opens
	| { kind: "Moved", from: number, to: number, isOut: boolean, via: number? } -- to another place, by itself. `isOut`: they go straight on after it. `via`: in two hops
	| { kind: "Lost", isKept: boolean? } -- it has moved: that way is shut again. `isKept`: the car stays where it is
	| { kind: "Help" } -- the crew at home takes one drone off the ones outside
	| { kind: "Wake" } -- and here they let one more come
	| { kind: "Hurt", plugs: { Plug } }
	| { kind: "Say", text: string, tone: Tone, cue: string? }
	| { kind: "Eon", text: string } -- EON itself, about what it has learned
	| { kind: "Over", isWin: boolean }

export type Day = {
	random: Random,
	crew: number,
	kind: Kind,
	number: number,
	gap: number,
	harm: number, -- the server may change it as the crew earns things
	clock: number,
	endsAt: number,
	base: number, -- 0 to 100
	stage: Stage,
	trace: number,
	isFound: boolean,
	site: number, -- where it is, an index in `sites`
	sites: { { part: string, name: string } }, -- SITES, or all of Search.SITES
	isNet: boolean,
	isKnown: boolean, -- the crew knows which place it is
	fix: Search.Fix?, -- the circle it is in
	heard: string?, -- what was heard there
	clues: { Tricks.Clue }, -- all they know about where it is, the circle aside
	trick: Tricks.Trick, -- how it hides there
	runs: number, -- how often it got away on this trip (`ran`)
	out: { number }, -- places it is not at, as the crew knows
	been: { [number]: number }, -- how often it has left each. Goes on from day to day
	plugs: { Plug }, -- still in
	pulled: { Plug }, -- in the core that is on its way home
	allowed: number, -- how many may be pulled on this strike
	board: HuntOrder.Board,
	order: HuntOrder.Order?,
	orderEnds: number,
	calls: number,
	quiet: number, -- breaths since the last call
	live: { [string]: number }, -- alarms on now, and how hard each one is
	duos: { [string]: boolean }, -- the ones of them that take two
	held: { [string]: boolean }, -- systems EON has
	silo: Silo.Silo, -- the missiles
	isCut: boolean, -- the core's cut-off has been pulled today
	isCutTold: boolean,
	owed: number, -- consoles more in the next wave, for that
	isLaunched: boolean, -- and they are away: that is the end of the game
	hasBomber: boolean,
	opening: string,
	isPushed: boolean, -- machines are coming (server/Horde.luau), and EON leaves the consoles alone
	raidFrom: number, -- the wave the walkers first come with
	trouble: Trouble?, -- in the building, now
	troubles: { Trouble }, -- a bag, as for the consoles
	raids: number, -- how often the walkers have been here today, on a day that is not a Siege
	raidWave: number, -- and with which wave the last time
	isSilent: boolean, -- the line is dead
	movesAt: number, -- when it leaves the place it was found at, or math.huge
	isWarned: boolean, -- that it is about to
	waves: number,
	nextAt: number, -- of the next wave, or math.huge while one is on
	second: { site: string, level: number, at: number }?,
	bag: { string },
	streak: number, -- alarms beaten quickly, one after the other, or below zero lost
	effects: { Effect },
	mind: Habits.Mind,
	nerve: Nerve.Nerve,
	hasRoads: boolean,
	prep: Habits.Prep?, -- what it has ready where it was found
	trip: Habits.Trip, -- what they have done on this strike
	hiddenAt: number, -- when it went to where it is
	posted: number, -- guards more on this strike, for what it had learned
	-- For the card at the end.
	stats: { calls: number, right: number, alarms: number, quick: number, lost: number, lies: number, fooled: number, strikes: number, coresLost: number, moved: number, held: number, taken: number, caught: number },
}

local HuntDay = {}

-- NUMBERS. Everything there is to tune about the day is here --------------------

HuntDay.SECONDS = 540 -- of daylight
HuntDay.ALONE = 45 -- more of it for one person, who has to do everything
HuntDay.OVERTIME = 75 -- for a strike that is out when it gets dark
HuntDay.DOTS = 4 -- in a notch
-- This much of an alarm's time left when it is beaten, by level: two dots.
-- Somebody good is that quick up to the fourth step (tools/simulate_games.luau). Somebody
-- used to it only at some of them, mostly on the first day.
HuntDay.QUICK = { 0.4, 0.38, 0.38, 0.36, 0.34 }
HuntDay.SITES = {
	{ part = "FUEL", name = "DEPOT", way = "WEST" },
	{ part = "GUIDANCE", name = "STATION", way = "NORTH" },
	{ part = "KEYS", name = "PLANT", way = "EAST" },
}
HuntDay.PLUGS = { "STRIKE", "RADAR", "COMMS" } :: { Plug }
-- One console, one game, always the same, so they can be learned. `duo` is the
-- same trouble for two people at two consoles, `from` the day it is there from.
-- `seconds` is its clock by level, for a crew, with the way there. Samuel, Dec 24: "A lot
-- of the missions seem to have too much time." So each has its own, by what it takes
-- (tools/simulate_games.luau): at the first three steps somebody used to it has about a
-- third left. The last two were tight already and are as they were.
export type Game = { site: string, game: string, duo: string?, from: number, seconds: { number } }
HuntDay.GAMES = {
	{ site = "POWER", game = "Breakers", from = 1, seconds = { 19, 23, 25, 23, 21 } },
	{ site = "WATER", game = "Valves", duo = "ValvesTwo", from = 1, seconds = { 19, 23, 25, 23, 21 } },
	-- SILOS is not one of them: EON goes for the missiles when it has the rest (Silo.luau).
	{ site = "AVIATION", game = "Radar", duo = "RadarTwo", from = 1, seconds = { 21, 27, 26, 23, 21 } },
	{ site = "RELAY", game = "Firewall", duo = "RelayTwo", from = 1, seconds = { 21, 23, 26, 23, 21 } },
	-- The worm is in the network, so it is fought in the server room, from the first day on.
	{ site = "SERVERS", game = "Isolate", duo = "IsolateTwo", from = 1, seconds = { 25, 27, 27, 23, 23 } },
	{ site = "FOOD", game = "Manifest", from = 2, seconds = { 23, 27, 27, 29, 29 } },
	{ site = "COOLANT", game = "Pressure", from = 3, seconds = { 24, 26, 26, 27, 25 } },
} :: { Game }
-- What EON can take. The rest are only consoles.
HuntDay.SYSTEMS = { POWER = true, WATER = true, FOOD = true, AVIATION = true } :: { [string]: boolean }
HuntDay.TROUBLES = { "Siege", "Flood", "Cell", "Cable", "Gale", "Eye", "Raid" } :: { Trouble }
-- By notches: 0 none yet, 1 to 3 that many.
local BREATH = { [0] = 8, 8, 6, 4 }
local ALARM_ALONE = { 1, 1, 1, 1, 1 } -- more of an alarm's clock for one person, by level
local ALARM_FIRST_DAY = { 5, 3, 1, 0, 0 } -- and for everybody on the first day, who has to find the console
local DAMAGE = { [0] = 13, 15, 18, 22 }
local BOMB_DAMAGE = 10
local SECOND_AFTER = 5 -- a wave of two does not land all at once
local FIRST_AT = 10
-- With the walkers already on the road, a bomber in the air, the phone first, a long quiet
-- and then two at once, or two at once right away.
local BEGINS: { [string]: number } = { Road = 7, Air = 7, Phone = 24, Hush = 26, Rush = 4 }
local CALL_CHANCE = { [0] = 0, 0.7, 1 } -- by breaths since the last one
local FAKE_SHARE = 0.5
local CUT_DOTS = 1 -- lost with the line, when the core is cut off
local CUT_OWED = 1
local CALL_DOTS = 2 -- for a true call kept open, or a liar cut off
local FOOLED_DOTS = 2
local FOOLED_DAMAGE = 8
local MEND = 10 -- for each plug, once home
local CORE_LOST_TRACE = 1
HuntDay.BLEED = 0.09 -- of the base, a second, for each system EON has
-- For two people. From the second day on, and one at a time.
HuntDay.DUO_SECONDS = { 42, 40, 38, 36, 35 } -- by level. Not measured: nobody pretends to talk
HuntDay.DUO_FROM = 2
local DUO_CHANCE = 0.4
-- More is hit at once, so each costs less, by the size of the crew.
local HARM = { 1, 0.85, 0.75, 0.65 }
-- EON reads the crew (HuntDay.pace).
local PACE_FROM, PACE_MOST = 2, 5
local LEAST_CLOCK = 0.66 -- of an alarm's usual clock, however good they are: the way there takes as long
local PACE_FASTER, PACE_SLOWER = 0.05, 0.1
-- Silence
local SILENCE_SECONDS = 75 -- more daylight, for the mending: it takes 55 to 95
local LINKED_DOTS, UNLINKED_DAMAGE = 2, 8
local SILENCE_FAKES = 0.68
-- Runner
HuntDay.STAYS = 70 -- seconds, once it is found
local STAYS_ALONE, STAYS_MORE = 20, 25 -- more alone, and more for each notch
local MOVE_WARNING = 22
local MOVED_DOTS = 2 -- the trail is still warm
-- Siege
local TROUBLE_DAMAGE, TROUBLE_DOTS = 14, 2
-- The walkers on any other day (Raid.luau): with which wave they first come, how many more
-- waves until they come again, and how often in a day. Samuel, Dec 25: more bots, and more
-- often. Before that nobody met one on the first day.
local RAID_WAVE, RAID_AGAIN = 3, 4
local function raidsOf(day: Day): number
	return (if day.number <= 1 then 1 else 2) + (if Nerve.step(day.nerve) >= Nerve.CROWDED then 1 else 0)
end
-- A spy every so often, from the second day on. It makes the next wave come sooner.
local SPY_EVERY = 5

-- `cue` is for the ears: what it is about, where the tone does not say it
-- (client/HuntSound.luau).
local function say(day: Day, text: string, tone: Tone, cue: string?)
	table.insert(day.effects, { kind = "Say", text = text, tone = tone, cue = cue })
end

function HuntDay.name(index: number): string
	return HuntDay.SITES[index].name
end

local function has(day: Day, plug: Plug): boolean
	return table.find(day.plugs, plug) ~= nil
end
HuntDay.has = has

-- One of the small places, where one plug is all there is to pull.
local function isSmall(day: Day): boolean
	return day.isNet and Search.SITES[day.site].small ~= nil
end
HuntDay.isSmall = isSmall

-- How many plugs a strike could pull now.
function HuntDay.ready(day: Day): number
	return if day.isFound then math.min(day.trace // HuntDay.DOTS, #day.plugs) else 0
end

function HuntDay.most(day: Day): number
	return #day.plugs * HuntDay.DOTS
end

-- How hard EON hits, 1 to 5. Every notch is a step, and so is every plug gone:
-- it gets desperate. It also learns: against somebody who beats two quickly in a
-- row it goes a step up, until one gets through. While it is winning it gets careless.
-- Without its hands it is a step weaker.
function HuntDay.level(day: Day): number
	local gone = #HuntDay.PLUGS - #day.plugs
	local late = if day.number >= 3 then 1 else 0
	return math.clamp(1 + late + Nerve.step(day.nerve) + HuntDay.ready(day) + gone + math.clamp(day.streak // 2, -1, 2) - (if has(day, "STRIKE") then 0 else 1), 1, 5)
end

-- Guards at the machine when the crew gets there.
function HuntDay.guards(day: Day): number
	local late = if day.number >= 3 then 1 else 0
	return math.max(1, 1 + late + Nerve.step(day.nerve) + day.allowed + math.min(3, day.crew - 1) - (if has(day, "RADAR") then 0 else 1) - (if isSmall(day) then 1 else 0)) + day.posted
end

-- And after each plug but the last.
function HuntDay.wakes(day: Day): number
	return if day.crew >= 3 then 2 else 1
end

-- How far the place itself has got ready, 0 to 3 (Hideouts.luau), and how much harder than
-- usual it guards its plugs (PlugHide.luau).
function HuntDay.place(day: Day): number
	return math.clamp(math.max(day.number - 1, Nerve.step(day.nerve)), 0, 3)
end
function HuntDay.fury(day: Day): number
	return (if day.number >= 3 then 1 else 0) + Nerve.step(day.nerve)
end

-- What hangs on behind the car.
function HuntDay.chasers(day: Day): number
	return math.clamp(#day.pulled + (if day.crew >= 3 then 1 else 0) + math.max(0, Nerve.step(day.nerve) - 1) - (if has(day, "RADAR") then 0 else 1), 1, 4)
end

-- What comes after it on the way out. The first trip of a first day is left in peace.
function HuntDay.hounds(day: Day): number
	return math.clamp(#day.pulled + (if day.number > 1 then 1 else 0) - (if has(day, "RADAR") then 0 else 1), 0, if day.crew >= 3 then 3 else 2)
end

local function liveCount(day: Day): number
	local count = 0
	for _ in day.live do
		count += 1
	end
	return count
end

local function nameOf(day: Day): string
	return day.sites[day.site].name
end

-- Where it is now, and nothing is known about that.
local function settleIn(day: Day, site: number)
	day.site = site
	day.fix, day.heard, day.isKnown = nil, nil, false
	day.clues, day.trick = {}, Tricks.plain()
	day.isWarned = false
	day.movesAt = day.clock + Search.stays(site, day.crew, day.kind == "Runner", false)
end

-- What the crew can tell from the circle.
local function read(day: Day)
	day.out = if day.isKnown then {} else Search.out(day.fix, nil, false)
	-- On the first day the wall works it out for them, unless they have won before. After that
	-- they do.
	for site in if day.number == 1 and Nerve.step(day.nerve) <= 0 and not day.isKnown then Tricks.against(day.clues) else {} do
		if not table.find(day.out, site) then
			table.insert(day.out, site)
		end
	end
	if not day.isKnown and #day.out == #day.sites - 1 then
		day.isKnown = true
	end
	if day.isKnown then
		table.clear(day.out)
		for index in day.sites do
			if index ~= day.site then
				table.insert(day.out, index)
			end
		end
	end
end

local function hide(day: Day)
	if day.isNet then
		day.been[day.site] = (day.been[day.site] or 0) + 1
		settleIn(day, Search.after(day.random, day.site, day.been))
		day.out = {}
		day.isFound = false
		day.prep = nil
		day.hiddenAt = day.clock
		return
	end
	-- Never the same place twice in a row, and all of them before one comes back:
	-- each is a mission of its own (Hideouts.luau).
	day.been[day.site] = (day.been[day.site] or 0) + 1
	local places, least = {}, math.huge
	for index in HuntDay.SITES do
		local been = day.been[index] or 0
		if index ~= day.site and been <= least then
			if been < least then
				places, least = {}, been
			end
			table.insert(places, index)
		end
	end
	day.site = places[day.random:NextInteger(1, #places)]
	day.out = {}
	day.isFound = false
	day.movesAt, day.isWarned = math.huge, false
	day.prep = nil
	day.hiddenAt = day.clock
end

local function over(day: Day, isWin: boolean)
	if day.stage ~= "Over" then
		day.stage = "Over"
		table.insert(day.effects, { kind = "Over", isWin = isWin })
	end
end

local function hurt(day: Day, amount: number)
	day.base = math.clamp(day.base - amount * day.harm * HARM[math.min(day.crew, #HARM)] * Nerve.HARM[Nerve.step(day.nerve)], 0, 100)
	if day.base <= 0 then
		over(day, false)
	end
end

-- One more thing about where it is (Tricks.luau).
local function learn(day: Day)
	if not day.isNet or day.stage ~= "Hold" or day.isSilent or day.isKnown then
		return
	end
	local clue = Tricks.clue(day.random, day.been, day.site, day.clues)
	if not clue then
		return
	end
	table.insert(day.clues, clue)
	day.heard = if clue.kind == "Sound" then clue.word else day.heard
	read(day)
	say(day, `{Tricks.says(clue)}{if day.isKnown then ` The {nameOf(day)}.` else ""}`, "Good", "Trace")
end

-- And how it hides there, once somebody may come.
local function disguise(day: Day)
	if not day.isNet or not day.isFound then
		return
	end
	local left = {}
	for site in if day.isKnown then {} else day.sites do
		if not table.find(day.out, site) then
			table.insert(left, site)
		end
	end
	day.trick = Tricks.hide(day.random, day.been, day.site, left)
	local line = Tricks.SAYS[day.trick.name]
	if line and day.stage == "Strike" then
		say(day, line, "Plain", "Trace") -- at home they hear it as they drive out (server/Hunt.luau)
	end
end

-- Adds dots, or takes them. What has been found stays found.
local function trace(day: Day, dots: number)
	if day.stage ~= "Hold" or day.isSilent then
		return -- fixed the moment somebody drives out, and nothing without a line
	end
	local before = HuntDay.ready(day)
	local least = if day.isFound then HuntDay.DOTS else 0
	local wasKnown = day.isKnown
	day.trace = math.clamp(day.trace + dots, least, math.max(least, HuntDay.most(day)))
	if day.isNet then
		if dots > 0 then
			day.fix = Search.tighten(day.random, day.fix, day.site, day.trace)
			read(day)
		end
	elseif day.trace >= 1 and #day.out == 0 then
		local wrong = {}
		for index in HuntDay.SITES do
			if index ~= day.site then
				table.insert(wrong, index)
			end
		end
		table.insert(day.out, wrong[day.random:NextInteger(1, #wrong)])
	end
	if day.trace >= HuntDay.DOTS and not day.isFound then
		day.isFound = true
		if not day.isNet then
			day.isKnown = true
			day.out = {}
			for index in HuntDay.SITES do
				if index ~= day.site then
					table.insert(day.out, index)
				end
			end
		end
		day.quiet = 0 -- no call in this breath: there is something to decide
		local isNear = day.sites[day.site].part == "NEAR" -- one road, and no water
		local prep = Habits.prepare(day.mind, day.plugs, day.hasRoads and not isNear)
		day.prep = prep
		table.insert(day.effects, { kind = "Found", place = day.sites[day.site].part })
		local plain = Habits.plain(prep)
		if day.isNet then
			-- It moves anyway.
		elseif day.kind == "Runner" then
			day.movesAt = day.clock + HuntDay.STAYS + (if day.crew == 1 then STAYS_ALONE else 0)
		end
		if not day.isKnown then
			say(day, "EON is inside the circle.", "Good", "Trace") -- and then what else is known
		elseif plain then
			-- Two short sentences: there is room for two lines.
			say(day, `EON is at the {nameOf(day)}{if day.kind == "Runner" then ", not for long" else ""}. {plain}`, "Good", "Trace")
		elseif day.kind == "Runner" then
			say(day, `EON is at the {nameOf(day)}, and it will not stay long.`, "Good", "Trace")
		else
			say(day, `EON is at the {nameOf(day)}. Go now, or wait?`, "Good", "Trace")
		end
		learn(day)
		disguise(day)
		local taunt = Habits.taunt(prep) or Habits.expect(prep, HuntDay.ready(day))
		if taunt then
			table.insert(day.effects, { kind = "Eon", text = taunt })
		end
		return
	end
	if dots > 0 and day.isFound and #day.clues == 0 then
		learn(day) -- it has moved since
	end
	local after = HuntDay.ready(day)
	if after > before then
		if day.isNet then
			-- In a big place it digs in.
			if after >= 2 and not isSmall(day) then
				day.movesAt = math.max(day.movesAt, day.clock + Search.stays(day.site, day.crew, day.kind == "Runner", true))
				day.isWarned = false
			end
		elseif day.movesAt < math.huge then
			day.movesAt += STAYS_MORE * (after - before)
			day.isWarned = false
		end
		say(day, if after >= #day.plugs then "ALL OF IT IS IN REACH. GO." else `{after} plugs in reach. It knows.`, "Good", "Trace")
		local taunt = if day.prep then Habits.expect(day.prep, after) else nil
		if taunt then
			table.insert(day.effects, { kind = "Eon", text = taunt })
		end
	elseif after < before then
		say(day, `It slipped. {after} {if after == 1 then "plug" else "plugs"} in reach.`, "Bad", "Trace")
	elseif day.isNet and day.isKnown and not wasKnown then
		say(day, `It can only be the {nameOf(day)}.`, "Good", "Trace")
	end
end

-- On to another place, by itself or because somebody came.
local function move(day: Day, to: number, isOut: boolean): number?
	local from = day.site
	local fix = day.fix
	if day.isKnown then
		local site = Search.SITES[from]
		fix = { x = site.x, z = site.z, r = Search.REACH[#Search.REACH] }
	end
	local via = if isOut then nil else Tricks.hop(day.random, day.been, from, to)
	if via and fix then
		fix = { x = fix.x, z = fix.z, r = fix.r + Tricks.HOP_WIDER }
	end
	day.stats.moved += 1
	day.been[from] = (day.been[from] or 0) + 1
	settleIn(day, to)
	day.fix = Search.widen(day.random, fix, to)
	if day.prep and Search.SITES[to].part == "NEAR" then
		day.prep.shut, day.prep.watched = nil, nil -- one road, and no water
	end
	table.insert(day.effects, { kind = "Moved", from = from, to = to, isOut = isOut, via = via })
	return via
end

-- A NEW DAY ------------------------------------------------------------------------

-- Where it is in the morning: a place it has been to least.
local function first(random: Random, been: { [number]: number }?): number
	local places, least = {}, math.huge
	for index in HuntDay.SITES do
		local count = been and been[index] or 0
		if count < least then
			places, least = {}, count
		end
		if count == least then
			table.insert(places, index)
		end
	end
	return places[random:NextInteger(1, #places)]
end

function HuntDay.new(random: Random, crew: number, options: Options?): Day
	local set: Options = options or {}
	local kind: Kind = set.kind or "First"
	local held: { [string]: boolean } = {}
	for _, site in set.held or {} do
		held[site] = true
	end
	local isNet = set.net == true
	local been = set.been or {}
	local day: Day = {
		random = random,
		crew = math.max(1, crew),
		kind = kind,
		number = set.number or 1,
		gap = set.gap or 1,
		harm = set.harm or 1,
		clock = 0,
		endsAt = HuntDay.SECONDS + (if crew <= 1 then HuntDay.ALONE else 0) - (if set.nerve then math.max(0, Nerve.step(set.nerve)) * Nerve.DAYLIGHT else 0) + (if kind == "Silence" then SILENCE_SECONDS else 0),
		base = math.clamp(set.base or 100, 1, 100),
		stage = "Hold",
		trace = 0,
		isFound = false,
		clues = {},
		trick = Tricks.plain(),
		site = if isNet then Search.first(random, been, set.number or 1) else first(random, been),
		sites = if isNet then Search.SITES :: any else HuntDay.SITES,
		isNet = isNet,
		isKnown = false,
		fix = nil,
		heard = nil,
		runs = 0,
		out = {},
		been = been,
		plugs = table.clone(HuntDay.PLUGS),
		pulled = {},
		allowed = 0,
		board = HuntOrder.board(random, nil),
		order = nil,
		orderEnds = 0,
		calls = 0,
		quiet = 0,
		live = {},
		duos = {},
		held = held,
		silo = Silo.new(),
		isCut = false,
		isCutTold = false,
		owed = if set.opening == "Hush" or set.opening == "Rush" then 1 else 0,
		isLaunched = false,
		hasBomber = false,
		trouble = nil,
		troubles = {},
		raids = 0,
		raidWave = 0,
		raidFrom = if set.opening then random:NextInteger(RAID_WAVE - 1, RAID_WAVE + 1) else RAID_WAVE,
		opening = set.opening or "Console",
		isPushed = false,
		isSilent = kind == "Silence",
		movesAt = math.huge,
		isWarned = false,
		waves = 0,
		nextAt = BEGINS[set.opening or ""] or FIRST_AT,
		second = nil,
		bag = {},
		streak = 0,
		effects = {},
		mind = set.mind or Habits.new(),
		nerve = set.nerve or Nerve.new(),
		hasRoads = set.hasRoads == true,
		prep = nil,
		trip = {},
		hiddenAt = 0,
		posted = 0,
		stats = { calls = 0, right = 0, alarms = 0, quick = 0, lost = 0, lies = 0, fooled = 0, strikes = 0, coresLost = 0, moved = 0, held = 0, taken = 0, caught = 0 },
	}
	if isNet then
		settleIn(day, day.site)
	end
	table.insert(day.effects, { kind = "Board", board = day.board })
	local line = Nerve.line(Nerve.step(day.nerve))
	if line then
		table.insert(day.effects, { kind = "Eon", text = line })
	end
	if day.isSilent then
		table.insert(day.effects, { kind = "Link" })
	end
	return day
end

-- WHAT EON DOES --------------------------------------------------------------------

local function pick(day: Day): Game?
	for _ = 1, 2 do
		for index, name in day.bag do
			if not day.live[name] and not day.held[name] and not (day.second and day.second.site == name) then
				table.remove(day.bag, index)
				for _, info in HuntDay.GAMES do
					if info.site == name then
						return info
					end
				end
			end
		end
		-- Every console once before any comes back.
		day.bag = {}
		for _, info in HuntDay.GAMES do
			if info.from <= day.number then
				table.insert(day.bag, info.site)
			end
		end
		day.random:Shuffle(day.bag)
	end
	return nil
end

local function infoOf(site: string): Game?
	for _, info in HuntDay.GAMES do
		if info.site == site then
			return info
		end
	end
	return nil
end

-- How it reads the crew: a share of the usual clock. Against somebody who beats one
-- after the other quickly it hurries, and after it has got through it takes its time.
function HuntDay.pace(streak: number): number
	return if streak < 0 then 1 + PACE_SLOWER * math.min(PACE_MOST, -streak) else 1 - PACE_FASTER * math.clamp(streak - PACE_FROM, 0, PACE_MOST)
end

-- What an alarm gets on its clock. `number` is the day.
function HuntDay.seconds(info: Game, level: number, crew: number, isDuo: boolean?, number: number?): number
	return if isDuo then HuntDay.DUO_SECONDS[level] else info.seconds[level] + (if crew == 1 then ALARM_ALONE[level] else 0) + (if number == 1 then ALARM_FIRST_DAY[level] else 0)
end

local function alarm(day: Day, info: Game, level: number, isDuo: boolean)
	day.live[info.site] = level
	day.duos[info.site] = if isDuo then true else nil
	table.insert(day.effects, {
		kind = "Alarm",
		site = info.site,
		game = if isDuo then info.duo :: string else info.game,
		level = level,
		seconds = math.round(HuntDay.seconds(info, level, day.crew, isDuo, day.number) * math.max(LEAST_CLOCK, HuntDay.pace(day.streak) * Nerve.ALARM[Nerve.step(day.nerve)])),
		isDuo = isDuo,
	})
	if not day.isCut and not day.isCutTold and liveCount(day) >= 2 then
		day.isCutTold = true
		say(day, "There is a cut-off behind the core. It holds for one pull a day.", "Plain")
	end
end

function HuntDay.quick(level: number): number
	return HuntDay.QUICK[math.clamp(level, 1, #HuntDay.QUICK)]
end

-- How many consoles a wave goes for.
function HuntDay.waveSize(day: Day): number
	local notches = HuntDay.ready(day)
	local size = 1
	if has(day, "STRIKE") and (notches >= 2 or (notches == 1 and day.waves % 2 == 0)) then
		size = 2
	end
	if Nerve.step(day.nerve) >= Nerve.CROWDED then
		size += 1
	end
	if day.stage == "Strike" then
		-- Fewer hands at home, so one console, and one more for every two of them.
		return math.min(1 + (day.crew - 2) // 2, #HuntDay.GAMES - 1)
	elseif day.crew > 1 then
		-- Two people get a third console every other wave, three always, and so on.
		size += (day.crew - 1 + day.waves % 2) // 2
	end
	return math.min(size + day.owed, #HuntDay.GAMES - 1)
end

-- EON goes for the missiles, and for nothing else as long as it does.
local function silo(day: Day)
	local try = Silo.attempt(day.silo, HuntDay.level(day), day.crew)
	day.live[try.site] = try.level
	day.nextAt = math.huge
	table.insert(day.effects, { kind = "Alarm", site = try.site, game = try.game, level = try.level, seconds = try.seconds, isDuo = false })
end

local function heldCount(day: Day): number
	local count = 0
	for _ in day.held do
		count += 1
	end
	return count
end

local function wave(day: Day)
	-- Not while somebody is out on a strike, unless it is about to launch.
	if (day.stage == "Hold" or day.silo.stage == "Count") and Silo.isNext(day.silo, heldCount(day), day.number) then
		silo(day)
		return
	end
	Silo.waited(day.silo)
	day.waves += 1
	day.quiet += 1
	day.nextAt = math.huge
	local size = HuntDay.waveSize(day)
	day.owed = 0
	local level = HuntDay.level(day)
	if day.kind == "Siege" then
		-- Every other one, something is wrong with the building itself.
		if day.waves % 2 == 0 and day.stage == "Hold" and not day.trouble then
			if #day.troubles == 0 then
				day.troubles = table.clone(HuntDay.TROUBLES)
				day.random:Shuffle(day.troubles)
				-- The walkers first, whatever else is in it.
				table.remove(day.troubles, table.find(day.troubles, "Raid") :: number)
				table.insert(day.troubles, "Raid")
			end
			local trouble = table.remove(day.troubles) :: Trouble
			day.trouble = trouble
			table.insert(day.effects, { kind = "Trouble", trouble = trouble })
			size = math.max(if day.crew == 1 then 0 else 1, size - 1)
		end
	-- Every third one from the first notch on brings a bomber instead of its
	-- second console. It has to be shot from the yard.
	elseif has(day, "RADAR") and ((HuntDay.ready(day) >= 1 and day.waves % 3 == 0) or (day.opening == "Air" and day.waves == 1)) and day.stage == "Hold" and not day.hasBomber then
		day.hasBomber = true
		table.insert(day.effects, { kind = "Bomber" })
		size = math.max(if day.crew == 1 then 0 else 1, size - 1)
	-- Its walkers come up the road: once on the first day, twice on any other.
	elseif day.raids < raidsOf(day) and day.waves >= (if day.raids == 0 then (if day.opening == "Road" then 1 else day.raidFrom) else day.raidWave + RAID_AGAIN) and day.stage == "Hold" and not day.trouble then
		day.raids += 1
		day.raidWave = day.waves
		day.trouble = "Raid"
		table.insert(day.effects, { kind = "Trouble", trouble = "Raid" })
		size = math.max(if day.crew == 1 then 0 else 1, size - 1)
	end
	if day.number >= 2 and day.kind ~= "Siege" and has(day, "RADAR") and day.stage == "Hold" and day.waves % SPY_EVERY == 2 then
		table.insert(day.effects, { kind = "Spy" })
	end
	-- One that takes two stands for two.
	local mayPair = day.crew >= 2 and day.number >= HuntDay.DUO_FROM and size >= 2 and day.stage == "Hold" and next(day.duos) == nil
	local index = 1
	while index <= size do
		local info = pick(day)
		if not info then
			break
		end
		if index == 2 and day.crew == 1 then
			day.second = { site = info.site, level = level, at = day.clock + SECOND_AFTER }
		elseif mayPair and info.duo and index < size and day.random:NextNumber() < DUO_CHANCE then
			mayPair = false
			alarm(day, info, level, true)
			index += 1
		else
			alarm(day, info, level, false)
		end
		index += 1
	end
end

local function call(day: Day, wanted: boolean?)
	day.calls += 1
	day.stats.calls += 1
	day.quiet = 0
	local out, left = {}, {}
	for index, info in day.sites do
		table.insert(if table.find(day.out, index) then out else left, info.name)
	end
	-- The first one is true and the second is EON, so both are seen once early.
	local isFake = if wanted ~= nil
		then wanted
		else has(day, "COMMS")
			and (if day.calls == 1 then false elseif day.calls == 2 then true else day.random:NextNumber() < (if day.kind == "Silence" then SILENCE_FAKES else FAKE_SHARE))
	local order = HuntOrder.new(day.random, day.calls, day.board, isFake, day.calls > 3, out, left, Days.hour(day.number, day.clock / day.endsAt))
	day.order = order
	day.orderEnds = day.clock + order.seconds
	table.insert(day.effects, { kind = "Order", order = order })
end

local function rest(day: Day)
	day.nextAt = day.clock + BREATH[HuntDay.ready(day)] * day.gap + (if day.crew == 1 and HuntDay.ready(day) == 0 then 2 else 0)
	-- The phone rings in the quiet, never on top of an alarm.
	if day.stage == "Hold" and HuntDay.ready(day) < #day.plugs and day.random:NextNumber() < CALL_CHANCE[math.min(day.quiet, #CALL_CHANCE)] then
		call(day)
	end
end

local function settle(day: Day)
	if liveCount(day) == 0 and not day.second and not day.trouble and day.nextAt == math.huge then
		rest(day)
	end
end

local function hangUp(day: Day)
	if day.order then
		day.order = nil
		table.insert(day.effects, { kind = "OrderOver" })
		day.nextAt = math.max(day.nextAt, day.clock + 3)
	end
end

-- A call that nobody took in time.
local function ringOut(day: Day)
	if day.order and day.clock >= day.orderEnds then
		say(day, "Nobody answered. The line is dead.", "Plain", "Dead")
		hangUp(day)
	end
end

-- Call often. `dt` in seconds, `isEmpty` when nobody at all is home. Gives back what has to happen, oldest first.
function HuntDay.step(day: Day, dt: number, isEmpty: boolean?): { Effect }
	if day.stage ~= "Over" then
		day.clock += dt
		local isOut = day.stage == "Strike"
		if day.isSilent then
			-- EON is busy with the line. `linked` ends it.
			day.nextAt += dt
		elseif day.isPushed and not isOut then
			-- What is on already runs on. Nothing new.
			day.nextAt += dt
			ringOut(day)
			if day.second then
				day.second.at += dt
			end
			local held = 0
			for _ in day.held do
				held += 1
			end
			if held > 0 then
				hurt(day, HuntDay.BLEED * held * dt)
			end
		elseif isOut and (day.crew == 1 or isEmpty) then
			-- Nobody home: EON has eyes only for the one who is coming.
			if day.nextAt < math.huge then
				day.nextAt += dt
			end
			if day.second then
				day.second.at += dt
			end
		else
			local second = day.second
			if second and day.clock >= second.at then
				day.second = nil
				local info = infoOf(second.site)
				if info and not day.held[second.site] then
					alarm(day, info, second.level, false)
				else
					settle(day)
				end
			end
			local held = 0
			for _ in day.held do
				held += 1
			end
			if held > 0 then
				hurt(day, HuntDay.BLEED * held * dt)
			end
			if day.order then
				ringOut(day)
			elseif day.opening == "Phone" and day.calls == 0 and day.clock >= 5 and day.waves == 0 then
				call(day, false)
			elseif day.clock >= day.nextAt then
				wave(day)
				settle(day) -- if there was nothing left to go for
			end
		end
		if day.isNet then
			if day.isSilent then
				day.movesAt += dt
			elseif day.clock >= day.movesAt and day.stage ~= "Over" then
				local isKnown = day.trace > 0
				local from = day.site
				local to = if isOut then Search.flee(day.random, from, day.been) else Search.next(day.random, from, day.been, HuntDay.ready(day) >= 2)
				local via = move(day, to, isOut)
				read(day)
				if via and isKnown then
					say(day, "It has moved, and then it moved again.", "Bad", "Trace") -- who was looking?
					learn(day)
				elseif isKnown then
					say(day, `It has moved. A red line went {Search.way(from, to)}.`, "Bad", "Trace")
				end
				disguise(day)
			elseif day.isKnown and day.isFound and not day.isWarned and day.clock >= day.movesAt - Search.WARNS then
				day.isWarned = true
				say(day, `It is about to leave the {nameOf(day)}.`, "Bad", "Trace")
			end
		elseif day.stage == "Hold" and day.isFound and day.movesAt < math.huge then
			if day.clock >= day.movesAt then
				day.stats.moved += 1
				hide(day)
				day.trace = 0
				table.insert(day.effects, { kind = "Lost" })
				say(day, "It has moved. The trail is still warm.", "Bad", "Trace")
				trace(day, MOVED_DOTS)
			elseif not day.isWarned and day.clock >= day.movesAt - MOVE_WARNING then
				day.isWarned = true
				say(day, `It is leaving the {nameOf(day)}. Go now or lose it.`, "Bad", "Trace")
			end
		end
		-- Nobody goes to bed while the missiles are counting.
		if day.silo.stage ~= "Count" and day.clock >= day.endsAt + (if isOut then HuntDay.OVERTIME else 0) then
			over(day, false)
		end
	end
	local effects = day.effects
	day.effects = {}
	return effects
end

-- WHAT THE CREW DOES ---------------------------------------------------------------

-- The missiles: this try of the crew's is over.
local function siloOver(day: Day, isWin: boolean)
	if isWin then
		day.stats.alarms += 1
		local wasOpen = day.silo.stage ~= "Shut"
		if Silo.won(day.silo) then
			say(day, "The count has stopped. They are all still down there.", "Good")
			table.insert(day.effects, { kind = "Eon", text = "You were not supposed to be that quick." })
		else
			say(day, if wasOpen then "The silo is shut again." else "It is out of the silos.", "Good")
		end
		trace(day, Silo.STOPPED_DOTS)
		settle(day)
		return
	end
	day.stats.lost += 1
	local before = day.silo.stage
	local stage = Silo.lost(day.silo)
	if stage == "Open" then
		say(day, "The silo is open. It does not have the launch code yet.", "Bad", "Silo")
		settle(day)
	elseif stage == "Count" then
		say(day, if before == "Open" then "It has the code. The missiles are counting down." else "It has changed the locks. Still counting.", "Bad", "Silo")
		silo(day)
	elseif stage == "Gone" then
		day.isLaunched = true
		HuntDay.finish(day, false)
	end
end

-- An alarm was beaten with this share of its time left.
function HuntDay.cleared(day: Day, site: string, left: number)
	local level = day.live[site]
	if not level then
		return
	end
	day.live[site] = nil
	if Silo.isAt(day.silo, site) then
		siloOver(day, true)
		return
	end
	local isDuo = day.duos[site] == true
	day.duos[site] = nil
	day.stats.alarms += 1
	local isQuick = left >= HuntDay.quick(level)
	if isQuick then
		day.stats.quick += 1
		day.streak = math.max(0, day.streak) + 1
	elseif day.streak < 0 then
		day.streak += 1
	end
	if day.stage == "Strike" then
		table.insert(day.effects, { kind = "Help" })
		say(day, "Stopped. One drone less out there.", "Good")
	else
		local step = Nerve.step(day.nerve)
		trace(day, (if isQuick and step < Nerve.COVERED then 2 else 1) + (if isDuo then 1 else 0) + (if step <= Nerve.TRAIL and day.crew == 1 then 1 else 0))
		if isQuick then
			learn(day)
		end
	end
	settle(day)
end

function HuntDay.failed(day: Day, site: string)
	if not day.live[site] then
		return
	end
	day.live[site] = nil
	day.duos[site] = nil
	if Silo.isAt(day.silo, site) then
		siloOver(day, false)
		return
	end
	day.stats.lost += 1
	day.streak = math.min(day.streak, 0) - 1
	Nerve.failed(day.nerve)
	hurt(day, DAMAGE[HuntDay.ready(day)])
	local isTaken = HuntDay.SYSTEMS[site] == true
	if isTaken then
		day.held[site] = true
		day.stats.held += 1
	end
	if day.stage == "Strike" then
		table.insert(day.effects, { kind = "Wake" })
		say(day, `{if isTaken then `EON has the {HuntDay.systemName(site)}` else `{site} is hit`}. It sent one more after them.`, "Bad")
	else
		if isTaken then
			say(day, `EON has the {HuntDay.systemName(site)}.`, "Bad")
		end
		trace(day, -1)
	end
	settle(day)
end

local NAMES: { [string]: string } = { POWER = "power", WATER = "water", FOOD = "food", AVIATION = "flights" }
function HuntDay.systemName(site: string): string
	return NAMES[site] or site
end

-- Somebody has won a system back at its console.
function HuntDay.retaken(day: Day, site: string)
	if day.held[site] then
		day.held[site] = nil
		day.stats.taken += 1
		say(day, `The {HuntDay.systemName(site)} {if site == "AVIATION" then "are" else "is"} ours again, but weaker.`, "Good")
	end
end

-- What EON has now, in the order of the alphabet.
function HuntDay.heldList(day: Day): { string }
	local list = {}
	for site in day.held do
		table.insert(list, site)
	end
	table.sort(list)
	return list
end

-- A bomb has landed. A convoy tells of each.
function HuntDay.bombed(day: Day, amount: number)
	hurt(day, amount)
end

-- `harm` when they were not sent back, or what one usually costs.
function HuntDay.bomberOver(day: Day, isShot: boolean, harm: number?)
	if not day.hasBomber then
		return
	end
	day.hasBomber = false
	if isShot then
		trace(day, 1)
	else
		hurt(day, harm or BOMB_DAMAGE)
	end
	settle(day)
end

-- What was wrong with the building is over.
function HuntDay.troubleOver(day: Day, isHeld: boolean)
	if not day.trouble then
		return
	end
	day.trouble = nil
	if isHeld then
		say(day, "Held. It showed itself doing that.", "Good")
		trace(day, TROUBLE_DOTS)
	else
		hurt(day, TROUBLE_DAMAGE)
	end
	settle(day)
end

-- It could not come after all.
function HuntDay.noTrouble(day: Day)
	day.trouble = nil
	settle(day)
end

-- The line is up again, by hand or because EON let go of it.
function HuntDay.linked(day: Day, isWin: boolean)
	if not day.isSilent then
		return
	end
	day.isSilent = false
	if isWin then
		say(day, "The line is up. We can trace it again.", "Good", "Trace")
		trace(day, LINKED_DOTS)
	else
		say(day, "EON let go of the line. It has what it wanted.", "Bad")
		hurt(day, UNLINKED_DAMAGE)
	end
	day.nextAt = day.clock + (if isWin then 7 else 3)
end

-- A drone is watching, and EON acts on what it sees: this many seconds sooner.
function HuntDay.hurry(day: Day, seconds: number)
	if day.nextAt < math.huge and not day.order then
		day.nextAt -= seconds
	end
end

-- A repair kit, or whatever else mends the base.
-- A push of machines is beaten (server/Horde.luau).
function HuntDay.beaten(day: Day, mends: number, dots: number)
	HuntDay.mend(day, mends)
	if day.stage == "Hold" then
		trace(day, dots)
	end
end

function HuntDay.mend(day: Day, amount: number)
	if day.stage ~= "Over" then
		day.base = math.clamp(day.base + amount, 0, 100)
	end
end

-- One easy alarm, while the line is being mended and some are left at home.
function HuntDay.strike(day: Day)
	local info = if liveCount(day) == 0 and day.stage == "Hold" then pick(day) else nil
	if info then
		alarm(day, info, 1, false)
	end
end

-- `isTrusted`: the line was kept open. Else it was cut.
function HuntDay.answer(day: Day, id: number, isTrusted: boolean): boolean
	local order = day.order
	if not order or order.id ~= id or day.stage == "Over" then
		return false
	end
	if order.isFake and isTrusted then
		day.stats.fooled += 1
		local why = if order.lie == "Word" then "That was not the word for that line." elseif order.lie == "Name" then "Nobody by that name is on duty." else "The trace says otherwise."
		say(day, `That was EON. {why}`, "Bad", "Fooled")
		hurt(day, FOOLED_DAMAGE)
		trace(day, -FOOLED_DOTS)
	elseif order.isFake then
		day.stats.lies += 1
		day.stats.right += 1
		say(day, "It was EON. Its own call gave it away.", "Good", "Caught")
		trace(day, CALL_DOTS)
		learn(day)
	elseif isTrusted then
		day.stats.right += 1
		say(day, "Command has the line. Good trace.", "Good", "True")
		trace(day, CALL_DOTS)
		learn(day)
	else
		say(day, "That was really command. No help from them.", "Plain", "Refused")
	end
	hangUp(day)
	return true
end

-- Somebody drives out. From now on the trace is what it is.
function HuntDay.leave(day: Day): boolean
	local ready = HuntDay.ready(day)
	if day.stage ~= "Hold" or ready < 1 or day.isSilent then
		return false
	end
	hangUp(day)
	local prep = day.prep
	local how = if prep and prep.count == ready then prep.how else nil
	if how == "Gone" then
		-- They have come with as many too often. It does not wait for the car.
		day.stats.caught += 1
		hide(day)
		day.trace = 0
		table.insert(day.effects, { kind = "Lost", isKept = true })
		say(day, "It ran as you left. The trail is still warm.", "Bad", "Trace")
		table.insert(day.effects, { kind = "Eon", text = Habits.GONE })
		trace(day, MOVED_DOTS)
		return false
	end
	day.stage = "Strike"
	day.allowed = if how == "Sealed" then ready - 1 else ready
	if day.isNet then
		day.runs = 0
		if isSmall(day) then
			day.allowed = 1
			day.movesAt = math.max(day.movesAt, day.clock + Search.STAYS_OUT)
			day.isWarned = false
		else
			day.movesAt = math.huge -- it has dug in, and waits for them
		end
	end
	day.trip = if #day.plugs >= 2 then { count = ready } else {}
	day.posted = if how == "Guards" then Habits.RUSH_GUARDS else 0
	day.pulled = {}
	day.stats.strikes += 1
	if day.crew > 1 then
		day.nextAt = math.min(day.nextAt, day.clock + 6)
	end
	return true
end

-- The car is over the water, by this way, or it has driven up to the block on the one
-- that is shut (`isWarned`). Gives back how many more guards that brings.
function HuntDay.road(day: Day, way: Habits.Way, isWarned: boolean): number
	local prep = day.prep
	if day.stage ~= "Strike" or not prep or day.trip.isWarned then
		return 0
	end
	local more = 0
	day.trip.road = way
	if isWarned or prep.shut == way then
		-- Trying it again is doing it again, whichever way they end up going.
		day.trip.isWarned = true
		day.stats.caught += 1
		more = Habits.WARNED_GUARDS
	elseif prep.watched == way then
		more = Habits.WATCHED_GUARDS
	end
	more = math.clamp(Habits.most(day.crew) - day.posted, 0, more)
	day.posted += more
	if day.trip.isWarned then
		say(day, "The block has seen you. EON is ready for you.", "Bad")
	elseif more > 0 then
		say(day, "It was watching this road. One more guard.", "Bad")
	end
	return more
end

-- Somebody out there sees its lights.
function HuntDay.seen(day: Day)
	if not day.isNet or day.stage == "Over" then
		return
	end
	if day.stage == "Strike" then
		day.movesAt = math.huge
	end
	if not day.isKnown then
		day.isKnown = true
		read(day)
		say(day, if day.trick.name == "FarMast" then `It is at the {nameOf(day)}. Its mast is not.` elseif day.trick.name == "Dark" then `There. It is at the {nameOf(day)}.` else `Red lights. It is at the {nameOf(day)}.`, "Good", "Trace")
	end
end

-- Somebody is at the door of the place that is only lit (Tricks.luau). True the first time.
function HuntDay.fooled(day: Day): boolean
	local trick = day.trick
	if day.stage ~= "Strike" or trick.name ~= "Double" or trick.isSprung or day.isKnown then
		return false
	end
	trick.isSprung = true
	day.posted += math.clamp(Habits.most(day.crew) - day.posted, 0, Tricks.WARNED_GUARDS)
	table.insert(day.out, trick.other :: number)
	say(day, Tricks.WARNED, "Bad", "Fooled")
	return true
end

-- It got out of a small place before they could stop it, and into the next one. They see
-- where to.
function HuntDay.ran(day: Day)
	if day.stage ~= "Strike" or not day.isNet or #day.pulled > 0 then
		return
	end
	local from = day.site
	move(day, Search.flee(day.random, from, day.been), true)
	day.runs += 1
	day.movesAt = math.huge
	day.isKnown = true
	read(day)
	say(day, `It ran {Search.way(from, day.site)}, to the {nameOf(day)}. After it.`, "Bad", "Trace")
end

-- For a new kind of hideout: something else about this trip that EON may learn.
function HuntDay.note(day: Day, name: string, value: any)
	if day.stage == "Strike" then
		day.trip[name] = value
	end
end

-- The plug that cannot be the first one now.
function HuntDay.locked(day: Day): Plug?
	local prep = day.prep
	return if prep and #day.pulled == 0 then prep.locked :: any else nil
end

-- One plug, by hand. True if it came out.
function HuntDay.pull(day: Day, plug: Plug): boolean
	if day.stage ~= "Strike" or #day.pulled >= day.allowed or table.find(day.pulled, plug) or not has(day, plug) or HuntDay.locked(day) == plug then
		return false
	end
	if #day.pulled == 0 and #day.plugs == #HuntDay.PLUGS then
		day.trip.first = plug
	end
	table.insert(day.pulled, plug)
	return true
end

-- The core is home.
function HuntDay.home(day: Day)
	if day.stage ~= "Strike" then
		return
	end
	day.stage = "Hold"
	if #day.pulled == 0 then
		-- They looked and came back. It is still there.
		if day.isNet then
			day.movesAt = day.clock + Search.stays(day.site, day.crew, day.kind == "Runner", false) / 2
			day.isWarned = false
		end
		return
	end
	day.trip.isWarned = nil
	local began = if day.kind == "Silence" then math.max(day.hiddenAt, SILENCE_SECONDS) else day.hiddenAt
	if Habits.isWorthIt(day.base, day.clock - began, #day.pulled) then
		Habits.learn(day.mind, day.trip)
	end
	Nerve.home(day.nerve, #day.pulled, day.base, day.clock - began)
	for _, plug in day.pulled do
		local at = table.find(day.plugs, plug)
		if at then
			table.remove(day.plugs, at)
		end
	end
	local pulled = day.pulled
	day.pulled = {}
	day.base = math.min(100, day.base + MEND * #pulled)
	table.insert(day.effects, { kind = "Hurt", plugs = pulled })
	if #day.plugs == 0 then
		day.been[day.site] = (day.been[day.site] or 0) + 1
		over(day, true)
		return
	end
	day.trace = 0
	hide(day)
	table.insert(day.effects, { kind = "Lost" })
	day.board = HuntOrder.board(day.random, day.board)
	table.insert(day.effects, { kind = "Board", board = day.board })
	day.quiet = 0
	if day.nextAt < math.huge then
		day.nextAt = day.clock + 9
	end
end

-- The core was shot to pieces, or everybody who went is down.
function HuntDay.coreLost(day: Day)
	if day.stage ~= "Strike" then
		return
	end
	day.stats.coresLost += 1
	Habits.forget(day.mind)
	Nerve.coreLost(day.nerve)
	day.pulled = {}
	day.stage = "Hold"
	hide(day)
	day.trace = 0
	table.insert(day.effects, { kind = "Lost" })
	say(day, "The core is gone. EON plugs itself in somewhere else.", "Bad", "CoreLost")
	trace(day, CORE_LOST_TRACE)
	if day.nextAt < math.huge then
		day.nextAt = day.clock + 9
	end
end

-- The machine got away from the ones who went for it: like one that has moved.
function HuntDay.gone(day: Day)
	if day.stage ~= "Strike" then
		return
	end
	day.stats.moved += 1
	day.pulled = {}
	day.stage = "Hold"
	hide(day)
	day.trace = 0
	table.insert(day.effects, { kind = "Lost" })
	trace(day, MOVED_DOTS)
	if day.nextAt < math.huge then
		day.nextAt = day.clock + 9
	end
end

-- What burns takes from the base, whoever lit it.
function HuntDay.burn(day: Day, amount: number)
	hurt(day, amount)
end

-- An alarm that could not be raised after all.
function HuntDay.cancel(day: Day, site: string)
	day.live[site] = nil
	day.duos[site] = nil
	settle(day)
end

-- Whether the cut-off behind the core would do anything now. The missiles have a line of
-- their own: they are not stopped by it.
function HuntDay.mayCut(day: Day): boolean
	if day.isCut or day.stage == "Over" then
		return false
	end
	for site in day.live do
		if not Silo.isAt(day.silo, site) then
			return true
		end
	end
	return false
end

-- Somebody has pulled it. Gives back the consoles that are quiet now, or nil.
function HuntDay.cut(day: Day): { string }?
	if not HuntDay.mayCut(day) then
		return nil
	end
	day.isCut = true
	day.owed = CUT_OWED
	day.second = nil
	day.streak = math.min(day.streak, 0)
	local sites = {}
	for site in day.live do
		if not Silo.isAt(day.silo, site) then
			table.insert(sites, site)
		end
	end
	table.sort(sites)
	for _, site in sites do
		day.live[site] = nil
		day.duos[site] = nil
	end
	say(day, "The core is off. EON is out of the network, for a breath.", "Good")
	table.insert(day.effects, { kind = "Eon", text = "You blinded yourselves. I will bring more." })
	trace(day, -CUT_DOTS)
	settle(day)
	return sites
end

-- For trying things in Studio: EON goes for the doors, they stand open, or it counts.
function HuntDay.setSilo(day: Day, stage: string)
	if day.stage == "Over" or day.live[Silo.SITE] or day.live[Silo.CORE] then
		return
	end
	local isOpen = stage ~= "Doors"
	day.silo = Silo.new(isOpen)
	if stage == "Count" then
		Silo.lost(day.silo)
	end
	if stage ~= "Open" then
		silo(day)
	end
end

function HuntDay.finish(day: Day, isWin: boolean)
	if isWin then
		day.plugs = {}
	end
	over(day, isWin)
end
-- Before it has been found: "FUEL", "GUIDANCE" or "KEYS", or the name of any place. It
-- stays there.
function HuntDay.setPlace(day: Day, part: string)
	for index, info in day.sites do
		if (info.part == part and index <= #HuntDay.SITES or info.name == part) and not day.isFound then
			if day.isNet and day.site ~= index then
				settleIn(day, index)
			end
			day.site = index
			day.out = {}
			if day.isNet then
				day.movesAt = math.max(day.movesAt, day.clock + 5)
			end
			return
		end
	end
end
-- It moves now.
function HuntDay.setMoving(day: Day)
	if day.isNet and day.stage ~= "Over" then
		day.movesAt = day.clock
	end
end
function HuntDay.setTrace(day: Day, dots: number)
	trace(day, dots - day.trace)
end
function HuntDay.ring(day: Day, isFake: boolean)
	if day.stage == "Hold" and not day.order then
		call(day, isFake)
	end
end

-- Somebody joined or left.
function HuntDay.setCrew(day: Day, crew: number)
	day.crew = math.max(1, crew)
end

-- Everything a screen needs.
function HuntDay.view(day: Day): { [string]: any }
	local out = {}
	for _, index in day.out do
		table.insert(out, day.sites[index].name)
	end
	return {
		stage = day.stage,
		trace = day.trace,
		most = HuntDay.most(day),
		ready = if day.stage == "Strike" then day.allowed else HuntDay.ready(day),
		place = if day.isKnown then nameOf(day) else nil,
		out = out,
		plugs = day.plugs,
		pulled = day.pulled,
		day = day.kind,
		silent = if day.isSilent then true else nil,
		-- What EON has on the roads only says something once they know where it is.
		prep = if day.isKnown then day.prep else nil,
		net = if day.isNet then true else nil,
		fix = if day.fix and not day.isKnown then { x = math.round(day.fix.x), z = math.round(day.fix.z), r = math.round(day.fix.r) } else nil,
		heard = if not day.isKnown then day.heard else nil,
		clues = if day.isNet and not day.isKnown and #day.clues > 0 then day.clues else nil,
	}
end

-- A for a fast, clean day.
function HuntDay.grade(day: Day, isWin: boolean): string
	if not isWin then
		return if #day.plugs == 1 then "C" elseif #day.plugs == 2 then "D" else "F"
	end
	local clock = day.clock - (if day.kind == "Silence" then SILENCE_SECONDS else 0)
	local score = clock + day.stats.lost * 12 + day.stats.fooled * 20 + day.stats.coresLost * 30
	return if score < 270 then "S" elseif score < 350 then "A" else "B"
end

return HuntDay
