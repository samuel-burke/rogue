--!strict
-- One hunting day, as rules only. The crew does not wait for EON: it hunts it.
--
--   TRACE    EON runs from a machine hidden at one of three places. Every alarm
--            the crew beats adds a dot to the trace, a quick one two. Four dots
--            are a notch. The first notch says where it is
--   CHOOSE   each notch is one plug that can be pulled there. Go now for one, or
--            stay for two or three. EON feels the trace and hits harder with each
--            notch, and an alarm that is lost takes a dot away again
--   STRIKE   drive out, shoot the guards, pull the plugs, carry the core home.
--            It only counts at home. Then EON hides somewhere new
--   DOUBT    calls come in. Some are EON (HuntOrder.luau)
--
-- EON has three plugs, and each one is something it can do:
--   HANDS    it hits two consoles at once, and harder. Without it, one at a time
--   EYES     its drones. Without it no bombers, and one guard less
--   VOICE    it can sound like command. Without it every call is true
-- Pull all three before dark and the day is won.
--
-- server/Hunt.luau feeds this what happens and does what comes back. The same
-- file runs in tools/simulate_hunt.luau, so what the simulator says is about the
-- game itself. No `game` in here.

local HuntOrder = require("./HuntOrder")

export type Plug = "HANDS" | "EYES" | "VOICE"
export type Stage = "Hold" | "Strike" | "Over"
export type Tone = "Good" | "Bad" | "Plain"
export type Effect =
	{ kind: "Alarm", site: string, game: string, level: number, seconds: number }
	| { kind: "Bomber" }
	| { kind: "Order", order: HuntOrder.Order }
	| { kind: "OrderOver" }
	| { kind: "Board", board: HuntOrder.Board }
	| { kind: "Found", place: string } -- the way there opens
	| { kind: "Lost" } -- it has moved: that way is shut again
	| { kind: "Help" } -- the crew at home takes one drone off the ones outside
	| { kind: "Wake" } -- and here they let one more come
	| { kind: "Hurt", plugs: { Plug } }
	| { kind: "Say", text: string, tone: Tone, cue: string? }
	| { kind: "Over", isWin: boolean }

export type Day = {
	random: Random,
	crew: number,
	clock: number,
	endsAt: number,
	base: number, -- 0 to 100
	stage: Stage,
	trace: number,
	isFound: boolean,
	site: number, -- where it is, an index in SITES
	out: { number }, -- places it is not at, as the crew knows
	plugs: { Plug }, -- still in
	pulled: { Plug }, -- in the core that is on its way home
	allowed: number, -- how many may be pulled on this strike
	board: HuntOrder.Board,
	order: HuntOrder.Order?,
	orderEnds: number,
	calls: number,
	quiet: number, -- breaths since the last call
	live: { [string]: number }, -- alarms on now, and how hard each one is
	hasBomber: boolean,
	waves: number,
	nextAt: number, -- of the next wave, or math.huge while one is on
	second: { site: string, game: string, level: number, at: number }?,
	bag: { string },
	streak: number, -- alarms beaten quickly, one after the other
	effects: { Effect },
	-- For the card at the end.
	stats: { calls: number, right: number, alarms: number, quick: number, lost: number, lies: number, fooled: number, strikes: number, coresLost: number },
}

local HuntDay = {}

-- NUMBERS. Everything there is to tune about the day is here --------------------

HuntDay.SECONDS = 480 -- of daylight
HuntDay.OVERTIME = 75 -- for a strike that is out when it gets dark
HuntDay.DOTS = 4 -- in a notch
-- This much of an alarm's time left when it is beaten, by level: two dots.
HuntDay.QUICK = { 0.55, 0.52, 0.46, 0.4, 0.34 }
HuntDay.SITES = {
	{ part = "FUEL", name = "DEPOT", way = "WEST" },
	{ part = "GUIDANCE", name = "STATION", way = "NORTH" },
	{ part = "KEYS", name = "PLANT", way = "EAST" },
}
HuntDay.PLUGS = { "HANDS", "EYES", "VOICE" } :: { Plug }
-- One console, one game, always the same, so they can be learned.
HuntDay.GAMES = {
	{ site = "POWER", game = "Breakers" },
	{ site = "WATER", game = "Valves" },
	{ site = "SILOS", game = "Lockout" },
	{ site = "AVIATION", game = "Radar" },
	{ site = "RELAY", game = "Firewall" },
	{ site = "FUSES", game = "Isolate" },
}
-- By notches: 0 none yet, 1 to 3 that many.
local BREATH = { [0] = 8, 8, 6, 4 }
local ALARM_SECONDS = { 32, 29, 26, 23, 21 } -- by level
local DAMAGE = { [0] = 13, 15, 18, 22 }
local BOMB_DAMAGE = 10
local SECOND_AFTER = 5 -- a wave of two does not land all at once
local FIRST_AT = 10
local CALL_CHANCE = { [0] = 0, 0.7, 1 } -- by breaths since the last one
local FAKE_SHARE = 0.5
local CALL_DOTS = 2 -- for a true call kept open, or a liar cut off
local FOOLED_DOTS = 2
local FOOLED_DAMAGE = 8
local MEND = 10 -- for each plug, once home
local CORE_LOST_TRACE = 1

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

-- How many plugs a strike could pull now.
function HuntDay.ready(day: Day): number
	return if day.isFound then math.min(day.trace // HuntDay.DOTS, #day.plugs) else 0
end

function HuntDay.most(day: Day): number
	return #day.plugs * HuntDay.DOTS
end

-- How hard EON hits, 1 to 5. Every notch is a step, and so is every plug gone:
-- it gets desperate. It also learns: against somebody who beats two quickly in a
-- row it goes a step up, until one gets through. Without its hands it is a step
-- weaker.
function HuntDay.level(day: Day): number
	local gone = #HuntDay.PLUGS - #day.plugs
	return math.clamp(1 + HuntDay.ready(day) + gone + math.min(2, day.streak // 2) - (if has(day, "HANDS") then 0 else 1), 1, 5)
end

-- Guards at the machine when the crew gets there.
function HuntDay.guards(day: Day): number
	return math.max(1, 1 + day.allowed + math.min(3, day.crew - 1) - (if has(day, "EYES") then 0 else 1))
end

-- And after each plug but the last.
function HuntDay.wakes(day: Day): number
	return if day.crew >= 3 then 2 else 1
end

-- What hangs on behind the car.
function HuntDay.chasers(day: Day): number
	return math.clamp(#day.pulled + (if day.crew >= 3 then 1 else 0) - (if has(day, "EYES") then 0 else 1), 1, 4)
end

local function liveCount(day: Day): number
	local count = 0
	for _ in day.live do
		count += 1
	end
	return count
end

local function hide(day: Day)
	local places = {}
	for index in HuntDay.SITES do
		if index ~= day.site then
			table.insert(places, index)
		end
	end
	day.site = places[day.random:NextInteger(1, #places)]
	day.out = {}
	day.isFound = false
end

local function over(day: Day, isWin: boolean)
	if day.stage ~= "Over" then
		day.stage = "Over"
		table.insert(day.effects, { kind = "Over", isWin = isWin })
	end
end

local function hurt(day: Day, amount: number)
	day.base = math.clamp(day.base - amount, 0, 100)
	if day.base <= 0 then
		over(day, false)
	end
end

-- Adds dots, or takes them. What has been found stays found.
local function trace(day: Day, dots: number)
	if day.stage ~= "Hold" then
		return -- fixed the moment somebody drives out
	end
	local before = HuntDay.ready(day)
	local least = if day.isFound then HuntDay.DOTS else 0
	day.trace = math.clamp(day.trace + dots, least, math.max(least, HuntDay.most(day)))
	if day.trace >= 1 and #day.out == 0 then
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
		day.out = {}
		for index in HuntDay.SITES do
			if index ~= day.site then
				table.insert(day.out, index)
			end
		end
		day.quiet = 0 -- no call in this breath: there is something to decide
		table.insert(day.effects, { kind = "Found", place = HuntDay.SITES[day.site].part })
		say(day, `FOUND IT. EON is at the {HuntDay.name(day.site)}. Go now, or stay for more.`, "Good", "Trace")
		return
	end
	local after = HuntDay.ready(day)
	if after > before then
		say(day, if after >= #day.plugs then "ALL OF IT IS IN REACH. GO." else `{after} plugs in reach. It knows.`, "Good", "Trace")
	elseif after < before then
		say(day, `It slipped. {after} {if after == 1 then "plug" else "plugs"} in reach.`, "Bad", "Trace")
	end
end

-- A NEW DAY ------------------------------------------------------------------------

function HuntDay.new(random: Random, crew: number): Day
	local day: Day = {
		random = random,
		crew = math.max(1, crew),
		clock = 0,
		endsAt = HuntDay.SECONDS,
		base = 100,
		stage = "Hold",
		trace = 0,
		isFound = false,
		site = random:NextInteger(1, #HuntDay.SITES),
		out = {},
		plugs = table.clone(HuntDay.PLUGS),
		pulled = {},
		allowed = 0,
		board = HuntOrder.board(random, nil),
		order = nil,
		orderEnds = 0,
		calls = 0,
		quiet = 0,
		live = {},
		hasBomber = false,
		waves = 0,
		nextAt = FIRST_AT,
		second = nil,
		bag = {},
		streak = 0,
		effects = {},
		stats = { calls = 0, right = 0, alarms = 0, quick = 0, lost = 0, lies = 0, fooled = 0, strikes = 0, coresLost = 0 },
	}
	table.insert(day.effects, { kind = "Board", board = day.board })
	return day
end

-- WHAT EON DOES --------------------------------------------------------------------

local function pick(day: Day): (string?, string?)
	for _ = 1, 2 do
		for index, name in day.bag do
			if not day.live[name] and not (day.second and day.second.site == name) then
				table.remove(day.bag, index)
				for _, info in HuntDay.GAMES do
					if info.site == name then
						return name, info.game
					end
				end
			end
		end
		-- Every console once before any comes back.
		day.bag = {}
		for _, info in HuntDay.GAMES do
			table.insert(day.bag, info.site)
		end
		day.random:Shuffle(day.bag)
	end
	return nil, nil
end

local function alarm(day: Day, site: string, kind: string, level: number)
	day.live[site] = level
	local seconds = ALARM_SECONDS[level] + (if day.crew == 1 then 4 else 0)
	table.insert(day.effects, { kind = "Alarm", site = site, game = kind, level = level, seconds = seconds })
end

function HuntDay.quick(level: number): number
	return HuntDay.QUICK[math.clamp(level, 1, #HuntDay.QUICK)]
end

-- How many consoles a wave goes for.
function HuntDay.waveSize(day: Day): number
	local notches = HuntDay.ready(day)
	local size = 1
	if has(day, "HANDS") and (notches >= 2 or (notches == 1 and day.waves % 2 == 0)) then
		size = 2
	end
	if day.stage == "Strike" then
		-- Fewer hands at home, so one console, and one more for every two of them.
		return math.min(1 + (day.crew - 2) // 2, #HuntDay.GAMES - 1)
	elseif day.crew > 1 then
		-- Two people get a third console every other wave, three always, and so on.
		size += (day.crew - 1 + day.waves % 2) // 2
	end
	return math.min(size, #HuntDay.GAMES - 1)
end

local function wave(day: Day)
	day.waves += 1
	day.quiet += 1
	day.nextAt = math.huge
	local size = HuntDay.waveSize(day)
	local level = HuntDay.level(day)
	-- Every third one from the first notch on brings a bomber instead of its
	-- second console. It has to be shot from the yard.
	if has(day, "EYES") and HuntDay.ready(day) >= 1 and day.waves % 3 == 0 and day.stage == "Hold" and not day.hasBomber then
		day.hasBomber = true
		table.insert(day.effects, { kind = "Bomber" })
		size = math.max(if day.crew == 1 then 0 else 1, size - 1)
	end
	for index = 1, size do
		local site, kind = pick(day)
		if not site or not kind then
			return
		end
		if index == 2 and day.crew == 1 then
			day.second = { site = site, game = kind, level = level, at = day.clock + SECOND_AFTER }
		else
			alarm(day, site, kind, level)
		end
	end
end

local function call(day: Day, wanted: boolean?)
	day.calls += 1
	day.stats.calls += 1
	day.quiet = 0
	local out, left = {}, {}
	for index, info in HuntDay.SITES do
		table.insert(if table.find(day.out, index) then out else left, info.name)
	end
	-- The first one is true and the second is EON, so both are seen once early.
	local isFake = if wanted ~= nil
		then wanted
		else has(day, "VOICE")
			and (if day.calls == 1 then false elseif day.calls == 2 then true else day.random:NextNumber() < FAKE_SHARE)
	local order = HuntOrder.new(day.random, day.calls, day.board, isFake, day.calls > 3, out, left)
	day.order = order
	day.orderEnds = day.clock + order.seconds
	table.insert(day.effects, { kind = "Order", order = order })
end

local function rest(day: Day)
	day.nextAt = day.clock + BREATH[HuntDay.ready(day)] + (if day.crew == 1 then 2 else 0)
	-- The phone rings in the quiet, never on top of an alarm.
	if day.stage == "Hold" and HuntDay.ready(day) < #day.plugs and day.random:NextNumber() < CALL_CHANCE[math.min(day.quiet, #CALL_CHANCE)] then
		call(day)
	end
end

local function settle(day: Day)
	if liveCount(day) == 0 and not day.second and not day.hasBomber and day.nextAt == math.huge then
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

-- Call often. `dt` in seconds, `isEmpty` when nobody at all is home. Gives back what has to happen, oldest first.
function HuntDay.step(day: Day, dt: number, isEmpty: boolean?): { Effect }
	if day.stage ~= "Over" then
		day.clock += dt
		local isOut = day.stage == "Strike"
		if isOut and (day.crew == 1 or isEmpty) then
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
				alarm(day, second.site, second.game, second.level)
			end
			if day.order then
				if day.clock >= day.orderEnds then
					say(day, "Nobody answered. The line is dead.", "Plain", "Dead")
					hangUp(day)
				end
			elseif day.clock >= day.nextAt then
				wave(day)
			end
		end
		if day.clock >= day.endsAt + (if isOut then HuntDay.OVERTIME else 0) then
			over(day, false)
		end
	end
	local effects = day.effects
	day.effects = {}
	return effects
end

-- WHAT THE CREW DOES ---------------------------------------------------------------

-- An alarm was beaten with this share of its time left.
function HuntDay.cleared(day: Day, site: string, left: number)
	local level = day.live[site]
	if not level then
		return
	end
	day.live[site] = nil
	day.stats.alarms += 1
	local isQuick = left >= HuntDay.quick(level)
	if isQuick then
		day.stats.quick += 1
		day.streak += 1
	else
		day.streak = math.max(0, day.streak - 1)
	end
	if day.stage == "Strike" then
		table.insert(day.effects, { kind = "Help" })
		say(day, "Stopped. One drone less out there.", "Good")
	else
		trace(day, if isQuick then 2 else 1)
	end
	settle(day)
end

function HuntDay.failed(day: Day, site: string)
	if not day.live[site] then
		return
	end
	day.live[site] = nil
	day.stats.lost += 1
	day.streak = 0
	hurt(day, DAMAGE[HuntDay.ready(day)])
	if day.stage == "Strike" then
		table.insert(day.effects, { kind = "Wake" })
		say(day, `{site} is hit. It sent one more after them.`, "Bad")
	else
		trace(day, -1)
	end
	settle(day)
end

function HuntDay.bomberOver(day: Day, isShot: boolean)
	if not day.hasBomber then
		return
	end
	day.hasBomber = false
	if isShot then
		trace(day, 1)
	else
		hurt(day, BOMB_DAMAGE)
	end
	settle(day)
end

-- `isTrusted`: the line was kept open. Else it was cut.
function HuntDay.answer(day: Day, id: number, isTrusted: boolean): boolean
	local order = day.order
	if not order or order.id ~= id or day.stage == "Over" then
		return false
	end
	if order.isFake and isTrusted then
		day.stats.fooled += 1
		local why = if order.lie == "Word" then "The word was wrong." elseif order.lie == "Name" then "Nobody by that name is on duty." else "The trace says otherwise."
		say(day, `That was EON. {why}`, "Bad", "Fooled")
		hurt(day, FOOLED_DAMAGE)
		trace(day, -FOOLED_DOTS)
	elseif order.isFake then
		day.stats.lies += 1
		day.stats.right += 1
		say(day, "It was EON. Its own call gave it away.", "Good", "Caught")
		trace(day, CALL_DOTS)
	elseif isTrusted then
		day.stats.right += 1
		say(day, "Command has the line. Good trace.", "Good", "True")
		trace(day, CALL_DOTS)
	else
		say(day, "That was really command. No help from them.", "Plain", "Refused")
	end
	hangUp(day)
	return true
end

-- Somebody drives out. From now on the trace is what it is.
function HuntDay.leave(day: Day): boolean
	local ready = HuntDay.ready(day)
	if day.stage ~= "Hold" or ready < 1 then
		return false
	end
	hangUp(day)
	day.stage = "Strike"
	day.allowed = ready
	day.pulled = {}
	day.stats.strikes += 1
	if day.crew > 1 then
		day.nextAt = math.min(day.nextAt, day.clock + 6)
	end
	return true
end

-- One plug, by hand. True if it came out.
function HuntDay.pull(day: Day, plug: Plug): boolean
	if day.stage ~= "Strike" or #day.pulled >= day.allowed or table.find(day.pulled, plug) or not has(day, plug) then
		return false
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
		return
	end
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

-- What burns takes from the base, whoever lit it.
function HuntDay.burn(day: Day, amount: number)
	hurt(day, amount)
end

-- An alarm that could not be raised after all.
function HuntDay.cancel(day: Day, site: string)
	day.live[site] = nil
	settle(day)
end

-- For trying things in Studio.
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
		table.insert(out, HuntDay.name(index))
	end
	return {
		stage = day.stage,
		trace = day.trace,
		most = HuntDay.most(day),
		ready = if day.stage == "Strike" then day.allowed else HuntDay.ready(day),
		place = if day.isFound then HuntDay.name(day.site) else nil,
		out = out,
		plugs = day.plugs,
		pulled = day.pulled,
	}
end

-- A for a fast, clean day.
function HuntDay.grade(day: Day, isWin: boolean): string
	if not isWin then
		return if #day.plugs == 1 then "C" elseif #day.plugs == 2 then "D" else "F"
	end
	local score = day.clock + day.stats.lost * 12 + day.stats.fooled * 20 + day.stats.coresLost * 30
	return if score < 270 then "S" elseif score < 350 then "A" else "B"
end

return HuntDay
