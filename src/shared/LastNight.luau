--!strict
-- The last night of a game, as rules only. Three days are won, EON is unplugged
-- everywhere on the ground, and the rocket has its fuel, its guidance and its keys.
-- What is left of EON is one copy, hidden in one of five satellites.
--
--   COUNT    the rocket leaves when the clock is out, with whoever sits in it.
--            EON hits the base with all it has. To reach the base it has to use a
--            satellite, so every alarm the crew beats rules one out
--   CLIMB    up there takes half a minute. Everybody watches, EON too: nothing is
--            hit from the moment the ship is locked until it is up there
--   ORBIT    the ones in the ship say which satellite it is. Guess early, or wait
--            for the base to rule out one more. Two wrong ones, or no time left,
--            and it is gone
--   SWITCH   if that happens, or nobody was aboard: there is one switch in the
--            server room that turns off everything, everywhere. EON and the lights
--
-- And it plays its biggest card: the night begins with the doors over the missiles open,
-- and soon they are counting down (Silo.luau). Every game has that once, however good the
-- crew was until then. The rocket waits for as long as they count.
--
-- Over with one of these: "Copy" (it is shut off up there), "Switch" (everything
-- is), "Gone" (it got away), "Base" (nothing is left of the base) or "Launched" (the
-- missiles are away).
--
-- server/LastNight.luau feeds this what happens and does what comes back. No
-- `game` in here, so tests and tools/simulate_hunt.luau can run it too.

local HuntDay = require("./HuntDay")
local Nerve = require("./Nerve")
local Silo = require("./Silo")

export type Stage = "Count" | "Climb" | "Orbit" | "Switch" | "Over"
export type Result = "Copy" | "Switch" | "Gone" | "Base" | "Launched"
export type Effect =
	{ kind: "Alarm", site: string, game: string, level: number, seconds: number }
	| { kind: "Ignite" } -- ten seconds: the ship is locked
	| { kind: "Away", isManned: boolean }
	| { kind: "Orbit" }
	| { kind: "Home" } -- the ship may come down
	| { kind: "Switch" } -- the server room opens
	| { kind: "Say", text: string, tone: HuntDay.Tone, cue: string? }
	| { kind: "Over", result: Result }
export type Options = {
	held: { string }?, -- systems EON has
	base: number?,
	gap: number?,
	harm: number?,
	nerve: Nerve.Nerve?, -- how seriously it takes them, from the days before
}
export type Crew = { home: number, aboard: number } -- who is where, right now
export type Night = {
	random: Random,
	crew: number,
	gap: number,
	harm: number,
	nerve: number, -- a step of Nerve.luau
	base: number,
	clock: number,
	stage: Stage,
	endsAt: number, -- of this stage, on `clock`
	isLit: boolean,
	isManned: boolean,
	copy: number, -- which satellite it is. Never told to a client
	out: { number }, -- the ones it is not, in the order they went
	wrong: number,
	scanAt: number, -- when the ship rules one out by itself, or math.huge
	live: { [string]: number },
	held: { [string]: boolean },
	nextAt: number,
	silo: Silo.Silo,
	bag: { string },
	effects: { Effect },
	stats: { alarms: number, quick: number, lost: number },
}

local LastNight = {}

-- NUMBERS ----------------------------------------------------------------------

LastNight.SATELLITES = { "KESTREL", "HERON", "PLOVER", "SWIFT", "ORIOLE" }
LastNight.COUNT = 90 -- two alarms, one after the other, and the way to the rocket
LastNight.IGNITE = 10 -- before the end of it, the ship is locked
LastNight.CLIMB = 34 -- at the most. The server says when the ship is there
LastNight.ORBIT = 48
LastNight.SWITCH = 28
LastNight.SWITCH_ALONE = 12 -- more, for the only one, who comes from the rocket
LastNight.WRONG_ALLOWED = 1
LastNight.OUT_EARLY = 2 -- no more than this before the ship is up there
local WRONG_SECONDS = 12
local SCAN_SECONDS = 10 -- a ship with nobody at home has to look for itself
local SCAN_SLOWER, ORBIT_SHORTER = 1.5, 4 -- seconds, for each step of Nerve.luau
local NO_MISTAKES = 2 -- from that step on the first wrong one is one too many
local FIRST_AT = 7
local SILO_AT = 20 -- when the missiles begin to count
local GAP = 9
local LEVEL, LEVEL_ALONE = 3, 2
local DAMAGE = 14
local BIG_CREW, BIG_CREW_HARM = 3, 0.75

local function say(night: Night, text: string, tone: HuntDay.Tone, cue: string?)
	table.insert(night.effects, { kind = "Say", text = text, tone = tone, cue = cue })
end

function LastNight.new(random: Random, crew: number, options: Options?): Night
	local set: Options = options or {}
	local held: { [string]: boolean } = {}
	for _, site in set.held or {} do
		held[site] = true
	end
	return {
		random = random,
		crew = math.max(1, crew),
		gap = set.gap or 1,
		harm = set.harm or 1,
		nerve = if set.nerve then Nerve.step(set.nerve) else 0,
		base = math.clamp(set.base or 100, 1, 100),
		clock = 0,
		stage = "Count",
		endsAt = LastNight.COUNT,
		isLit = false,
		isManned = false,
		copy = random:NextInteger(1, #LastNight.SATELLITES),
		out = {},
		wrong = 0,
		scanAt = math.huge,
		live = {},
		held = held,
		nextAt = FIRST_AT,
		silo = Silo.new(true),
		bag = {},
		effects = {},
		stats = { alarms = 0, quick = 0, lost = 0 },
	}
end

local function over(night: Night, result: Result)
	if night.stage ~= "Over" then
		night.stage = "Over"
		table.insert(night.effects, { kind = "Over", result = result })
	end
end

local function hurt(night: Night, amount: number)
	if night.stage == "Over" then
		return
	end
	night.base = math.clamp(night.base - amount * night.harm * Nerve.HARM[night.nerve] * (if night.crew >= BIG_CREW then BIG_CREW_HARM else 1), 0, 100)
	if night.base <= 0 then
		over(night, "Base")
	end
end

-- How many it could still be.
function LastNight.left(night: Night): number
	return #LastNight.SATELLITES - #night.out
end

-- One more that it is not. Gives back its name, if there is one to rule out.
local function ruleOut(night: Night): string?
	if night.stage == "Count" or night.stage == "Climb" then
		if #night.out >= LastNight.OUT_EARLY then
			return nil
		end
	elseif night.stage ~= "Orbit" then
		return nil
	end
	local free = {}
	for index in LastNight.SATELLITES do
		if index ~= night.copy and not table.find(night.out, index) then
			table.insert(free, index)
		end
	end
	if #free == 0 then
		return nil
	end
	local index = free[night.random:NextInteger(1, #free)]
	table.insert(night.out, index)
	return LastNight.SATELLITES[index]
end

local function tellOut(night: Night, name: string?)
	if name then
		local left = LastNight.left(night)
		say(night, if left == 1 then `Not {name}. There is only one left.` else `Not {name}. One of {left}.`, "Good", "Trace")
	end
end

-- The other end of the game: turn off everything there is.
local function toSwitch(night: Night)
	night.stage = "Switch"
	night.endsAt = night.clock + LastNight.SWITCH + (if night.crew == 1 then LastNight.SWITCH_ALONE else 0)
	night.scanAt = math.huge
	night.nextAt = math.huge
	table.insert(night.effects, { kind = "Home" })
	table.insert(night.effects, { kind = "Switch" })
	say(night, "It is getting away. The main switch, in the server room. All of it, off.", "Bad")
end

local function pick(night: Night): HuntDay.Game?
	for _ = 1, 2 do
		for index, name in night.bag do
			if not night.live[name] and not night.held[name] then
				table.remove(night.bag, index)
				for _, info in HuntDay.GAMES do
					if info.site == name then
						return info
					end
				end
			end
		end
		night.bag = {}
		for _, info in HuntDay.GAMES do
			table.insert(night.bag, info.site)
		end
		night.random:Shuffle(night.bag)
	end
	return nil
end

local function wave(night: Night, home: number)
	-- One for every two at home, and never more than somebody could get to.
	local level = math.clamp((if night.crew == 1 then LEVEL_ALONE else LEVEL) + night.nerve, 1, 5)
	if LastNight.isCounting(night) then
		local try = Silo.attempt(night.silo, level, night.crew)
		night.live[try.site] = try.level
		table.insert(night.effects, { kind = "Alarm", site = try.site, game = try.game, level = try.level, seconds = try.seconds })
		night.nextAt = math.huge
		return
	end
	for _ = 1, math.clamp((math.max(home, 1) + 1) // 2, 1, 4) do
		local info = pick(night)
		if info then
			night.live[info.site] = level
			table.insert(night.effects, {
				kind = "Alarm",
				site = info.site,
				game = info.game,
				level = level,
				seconds = math.round(HuntDay.seconds(info, level, night.crew) * Nerve.ALARM[night.nerve]),
			})
		end
	end
	night.nextAt = math.huge
end

local function settle(night: Night)
	if next(night.live) == nil and night.nextAt == math.huge and night.stage ~= "Switch" then
		night.nextAt = night.clock + GAP * night.gap
	end
end

-- The missiles are counting down.
function LastNight.isCounting(night: Night): boolean
	return night.silo.stage == "Count"
end

local function siloOver(night: Night, isWin: boolean)
	if isWin then
		night.stats.alarms += 1
		Silo.won(night.silo)
		say(night, "The count has stopped. They are all still down there.", "Good")
		settle(night)
		return
	end
	night.stats.lost += 1
	local stage = Silo.lost(night.silo)
	if stage == "Count" then
		say(night, "It has changed the locks. Still counting.", "Bad", "Silo")
		night.nextAt = night.clock
	elseif stage == "Gone" then
		say(night, "They are away.", "Bad", "Gone")
		over(night, "Launched")
	end
end

-- The rocket is leaving, and nobody looks at anything else.
function LastNight.isQuiet(night: Night): boolean
	return night.stage == "Climb" or (night.stage == "Count" and night.isLit)
end

-- Call often. Gives back what has to happen, oldest first.
function LastNight.step(night: Night, dt: number, crew: Crew): { Effect }
	if night.stage ~= "Over" then
		night.clock += dt
		-- The only one there is out by the rocket, or in it. Or it is leaving.
		local isStill = not LastNight.isCounting(night) and ((crew.home == 0 and night.crew == 1) or LastNight.isQuiet(night))
		if LastNight.isCounting(night) and night.stage == "Count" then
			night.endsAt += dt
		elseif night.silo.stage == "Open" and night.stage == "Count" and night.clock >= SILO_AT and not night.isLit and not night.live[Silo.CORE] then
			-- (Not while the worm is on at the core, where they have to be stopped.)
			Silo.lost(night.silo)
			say(night, "It has the code. The missiles are counting down. The rocket has to wait.", "Bad", "Silo")
			night.nextAt = night.clock
		end
		if isStill and night.nextAt < math.huge then
			night.nextAt += dt
		end
		local held = 0
		for _ in night.held do
			held += 1
		end
		if held > 0 then
			hurt(night, HuntDay.BLEED * held * dt)
		end
		if night.stage == "Count" then
			if not night.isLit and night.clock >= night.endsAt - LastNight.IGNITE then
				night.isLit = true
				table.insert(night.effects, { kind = "Ignite" })
			end
			if night.clock >= night.endsAt then
				night.isManned = crew.aboard > 0
				table.insert(night.effects, { kind = "Away", isManned = night.isManned })
				if night.isManned then
					night.stage = "Climb"
					night.endsAt = night.clock + LastNight.CLIMB
					say(night, "They are on the way up. It has gone quiet.", "Plain")
				else
					say(night, "It left with nobody in it.", "Bad")
					toSwitch(night)
				end
			end
		elseif night.stage == "Climb" then
			if night.clock >= night.endsAt then
				LastNight.reached(night)
			end
		elseif night.stage == "Orbit" then
			-- With nobody at home the ship has to look for itself, slowly.
			if crew.home > 0 then
				night.scanAt = math.huge
			elseif night.scanAt == math.huge then
				night.scanAt = night.clock + SCAN_SECONDS + SCAN_SLOWER * math.max(0, night.nerve)
			elseif night.clock >= night.scanAt then
				night.scanAt = night.clock + SCAN_SECONDS + SCAN_SLOWER * math.max(0, night.nerve)
				tellOut(night, ruleOut(night))
			end
			if night.clock >= night.endsAt then
				toSwitch(night)
			end
		elseif night.stage == "Switch" and night.clock >= night.endsAt then
			over(night, "Gone")
		end
		if (night.stage :: string) ~= "Over" and night.clock >= night.nextAt then
			wave(night, crew.home)
			settle(night)
		end
	end
	local effects = night.effects
	night.effects = {}
	return effects
end

-- The ship is up there.
function LastNight.reached(night: Night)
	if night.stage ~= "Climb" then
		return
	end
	night.stage = "Orbit"
	night.endsAt = night.clock + LastNight.ORBIT - ORBIT_SHORTER * math.max(0, night.nerve)
	table.insert(night.effects, { kind = "Orbit" })
	say(night, `One of these {LastNight.left(night)} is EON. Shut it off.`, "Plain", "Trace")
	if night.nextAt < math.huge then
		night.nextAt = math.min(night.nextAt, night.clock + 3)
	end
end

-- Somebody in the ship shuts one off.
function LastNight.shut(night: Night, index: number): boolean
	if night.stage ~= "Orbit" or not LastNight.SATELLITES[index] or table.find(night.out, index) then
		return false
	end
	if index == night.copy then
		say(night, `{LastNight.SATELLITES[index]} is dark. That was the last of it.`, "Good", "Won")
		table.insert(night.effects, { kind = "Home" })
		over(night, "Copy")
		return true
	end
	table.insert(night.out, index)
	night.wrong += 1
	night.endsAt -= WRONG_SECONDS
	if night.wrong > (if night.nerve >= NO_MISTAKES then 0 else LastNight.WRONG_ALLOWED) then
		toSwitch(night)
	else
		say(night, `{LastNight.SATELLITES[index]} was only a satellite. It saw you do that.`, "Bad", "Fooled")
	end
	return true
end

-- Somebody has held the main switch down.
function LastNight.pull(night: Night): boolean
	if night.stage ~= "Switch" then
		return false
	end
	over(night, "Switch")
	return true
end

function LastNight.cleared(night: Night, site: string, left: number)
	local level = night.live[site]
	if not level then
		return
	end
	night.live[site] = nil
	if Silo.isAt(night.silo, site) then
		siloOver(night, true)
		return
	end
	night.stats.alarms += 1
	if left >= HuntDay.quick(level) then
		night.stats.quick += 1
	end
	tellOut(night, ruleOut(night))
	settle(night)
end

function LastNight.failed(night: Night, site: string)
	if not night.live[site] then
		return
	end
	night.live[site] = nil
	if Silo.isAt(night.silo, site) then
		siloOver(night, false)
		return
	end
	night.stats.lost += 1
	hurt(night, DAMAGE)
	if HuntDay.SYSTEMS[site] then
		night.held[site] = true
		say(night, `EON has the {HuntDay.systemName(site)}.`, "Bad")
	else
		say(night, `{site} is hit.`, "Bad")
	end
	settle(night)
end

function LastNight.retaken(night: Night, site: string)
	night.held[site] = nil
end

function LastNight.cancel(night: Night, site: string)
	night.live[site] = nil
	settle(night)
end

function LastNight.burn(night: Night, amount: number)
	hurt(night, amount)
end

function LastNight.mend(night: Night, amount: number)
	if night.stage ~= "Over" then
		night.base = math.clamp(night.base + amount, 0, 100)
	end
end

-- For trying things in Studio.
function LastNight.finish(night: Night, result: Result)
	over(night, result)
end

-- What a screen may know. Not which one it is.
function LastNight.view(night: Night): { [string]: any }
	return {
		stage = night.stage,
		names = LastNight.SATELLITES,
		out = night.out,
		wrong = night.wrong,
		left = LastNight.left(night),
	}
end

return LastNight
