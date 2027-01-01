--!nocheck
-- Plays hundreds of hunting days, last nights and whole games with pretend players:
-- how long is one, who wins it, and are going early and holding out both worth it?
--
--   lune run tools/simulate_hunt          alone
--   lune run tools/simulate_hunt 3        a crew of three
--   lune run tools/simulate_hunt 3 games  only whole games
--   lune run tools/simulate_hunt 3 learns only what EON learns: whole games of a crew
--                                         that does the same every trip and of one that
--                                         looks at the wall and changes (Habits.luau)
--
-- It runs the real rules (src/shared/HuntDay.luau, LastNight.luau, Campaign.luau).
-- The players are a guess: how fast they are at a console, how often they shoot a
-- bomber or see through a call, how often a strike goes wrong. So read it for the
-- shape, not the number. ROGUE_WIDE=1 is the wide map, with its longer roads and its
-- three missions, which are played on their own rules (tools/hideout_players.luau).
-- ROGUE_GAMES=build/games.json takes the times at the consoles from what
-- tools/simulate_games.luau has measured, game by game, in place of one guess for all.
-- NET=1 (with ROGUE_WIDE=1) is what the game really plays on the wide map: EON moves about
-- between all its places and they have to find it (tools/search_players.luau).

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Habits = require("../src/shared/Habits")
local HuntDay = require("../src/shared/HuntDay")
local Nerve = require("../src/shared/Nerve")
local LastNight = require("../src/shared/LastNight")
local Pretend = require("../tests_pure/support/roblox")
local Campaign = Pretend.new(".").load("src/shared/Campaign")

-- CUTS=0.7: how often somebody pulls the core's cut-off rather than lose an alarm.
local CUTS = tonumber(process.env.CUTS) or 0
local cuts = 0
-- PUSH=1: with the waves of machines (HordeRules). How long one takes goes by who shoots.
local PUSH = process.env.PUSH == "1"
local Horde = Pretend.new(".").load("src/shared/HordeRules")
-- What somebody really hits with a rifle a second, loading and running about included, and
-- how much the roof gun gives (ten a second at three each, less its heat and the misses).
-- ROOF=0 leaves the roof gun empty.
local RIFLE = { ["new"] = 1.8, ["used to it"] = 3.1, ["good"] = 4.5 }
local ROOF = { ["new"] = 5, ["used to it"] = 8.5, ["good"] = 12 }
local LOAD, REFILL = 200, 9 -- hits that somebody carries, and seconds to the armory and back
local HAS_ROOF = process.env.ROOF ~= "0"
local Raid = Pretend.new(".").load("src/shared/RaidRules")
local pushes = { came = 0, beaten = 0, days = 0 }

local function newRandom(seed)
	local self, state = {}, seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	function self:NextNumber(a, b)
		state = state * 48271 % 2147483647
		local x = state / 2147483647
		return if a then a + (b - a) * x else x
	end
	function self:NextInteger(a, b)
		return a + math.floor(self:NextNumber() * (b - a + 1))
	end
	function self:Shuffle(list)
		for index = #list, 2, -1 do
			local other = self:NextInteger(1, index)
			list[index], list[other] = list[other], list[index]
		end
	end
	return self
end

-- `game` seconds at a console at level 1, and more for each level. `call` how
-- often a call is judged right. `loss` how often a strike fails, and more for
-- each plug it goes for. `pull` is how long the fight for a plug takes them by its
-- level, from tools/simulate_plugs.luau, with the guards that it calls.
local PLAYERS = {
	{ name = "new", game = 15, more = 2.1, walk = 5.5, bomber = 0.5, call = 0.65, guard = 6.5, loss = 0.08, risk = 0.11, pull = { 14.5, 17.5, 19, 23 } },
	{ name = "used to it", game = 10.5, more = 1.6, walk = 4.5, bomber = 0.8, call = 0.85, guard = 4.5, loss = 0.03, risk = 0.055, pull = { 9.4, 10, 10.4, 11 } },
	{ name = "good", game = 7.5, more = 1.2, walk = 4, bomber = 0.93, call = 0.95, guard = 3, loss = 0.01, risk = 0.027, pull = { 8.1, 8.3, 8.4, 8.6 } },
}

-- ROGUE_PULLS=build/pulls.json takes the seconds for a plug from what simulate_plugs has
-- measured for a crew of that size (`table`), with the looking for the box on top.
local LOOKS = { ["new"] = 7, ["used to it"] = 4.5, ["good"] = 3 }
local pulls = process.env.ROGUE_PULLS and serde.decode("json", fs.readFile(process.env.ROGUE_PULLS))
if pulls then
	local isCrew = (tonumber(process.args[1]) or 1) > 1
	for _, who in PLAYERS do
		for level = 1, 4 do
			-- A crew is given a quarter off below, and this was measured with a crew.
			who.pull[level] = (pulls[who.name][level] + LOOKS[who.name]) / (if isCrew then 0.75 else 1)
		end
	end
end

local measured = process.env.ROGUE_GAMES and serde.decode("json", fs.readFile(process.env.ROGUE_GAMES))
-- Seconds at a console, once there.
local function atConsole(random, who, item)
	local own = measured and not item.isDuo and measured[item.site]
	if own then
		-- One of the goes, whatever clock is on it now: whether that is in time shows here.
		local goes = own[who.name][item.level]
		local seconds = goes[random:NextInteger(1, #goes)] * random:NextNumber(0.9, 1.15)
		-- Without a clock it only takes longer.
		return if item.isRetake then math.min(seconds, 40) else seconds
	end
	return (who.game + who.more * (item.level - 1)) * random:NextNumber(0.7, 1.45)
end

local Hideouts, Sim = nil, nil
if process.env.ROGUE_WIDE == "1" then
	Sim = require("./hideout_players")
	Hideouts = Pretend.new(".").load("src/shared/Hideouts")
end
-- A strike on one of the three missions: seconds, and what came of it ("Won", "Lost" with
-- the core or somebody down, "Gone" for a convoy that got away). The fights that are left
-- are the plain ones, with the numbers of PLAYERS.
-- What it takes to win the fights for so many plugs. `ease` is for a machine half asleep.
local function pulling(day, who, size, ease)
	local seconds = 0
	for index = 1, size do
		seconds += who.pull[math.clamp(index + HuntDay.fury(day) - ease, 1, 4)] * (if day.crew > 1 then 0.75 else 1)
	end
	return seconds
end
-- A guard more than there would be is half of what a plug is, and so is a harder fight.
local function harder(day)
	return day.posted / 2 + Nerve.step(day.nerve) * 0.8
end
local missions = { count = {}, seconds = {}, bad = {} }
local NET = Sim and process.env.NET == "1"
local Searchers = if NET then require("./search_players") else nil
-- `road` is for a crew that has driven there already.
local function strike(random, day, who, skill, size, road)
	local seed = random:NextInteger(1, 1000000)
	local level = HuntDay.place(day)
	local kind = Hideouts.KINDS[HuntDay.SITES[day.site].part]
	local base, wakes = HuntDay.guards(day), HuntDay.wakes(day)
	local function fight(guards)
		return guards * who.guard + pulling(day, who, size, 0) + (size - 1) * wakes * who.guard + 7
	end
	-- The road there and back, and the core on it.
	local seconds, result = road or 31, "Won"
	local risk = who.loss + who.risk * (size * 0.5 + harder(day))
	if kind == "Sneak" then
		-- Going round is quiet and longer.
		seconds += 9
		local r = Sim.sneak(seed, skill, if random:NextNumber() < 0.5 then "jump" else "round", size, level, who, HuntDay.fury(day), day.crew)
		seconds += r.seconds
		if r.isSeen then
			-- What came out before is out.
			size = math.max(1, size - r.pulled)
			seconds += fight(base + 1)
			risk += who.risk * size * 0.5
		end
	elseif kind == "Hold" then
		local r = Sim.hold(seed, skill, size, base, day.crew, who, HuntDay.fury(day))
		seconds += r.seconds + 7
		if r.isLost then
			result = "Lost"
		end
	else
		local r = Sim.convoy(seed, skill, day.crew, level)
		seconds += r.seconds
		if r.isGone then
			result = "Gone"
		else
			seconds += fight(math.max(1, base - 1))
			risk += who.risk * size * 0.5
		end
	end
	if result == "Won" and random:NextNumber() < risk then
		result = "Lost"
	end
	missions.count[kind] = (missions.count[kind] or 0) + 1
	missions.seconds[kind] = (missions.seconds[kind] or 0) + seconds
	missions.bad[kind] = (missions.bad[kind] or 0) + (if result == "Won" then 0 else 1)
	return seconds, result
end

local STEP = 0.25
local IS_WIDE = process.env.ROGUE_WIDE == "1"
-- The bridge is this much longer than the jump, out and back, and this is what it
-- costs to find the way shut and turn round. In seconds.
local ROUND_SECONDS, TURN_SECONDS = 12, 14

-- Somebody who looks at the wall: not the number it expects.
local function another(goal, prep, plugs)
	if not prep or prep.count ~= goal or #plugs < 2 then
		return goal
	end
	return if goal > 1 then goal - 1 else 2
end

-- `goal` is how many plugs they wait for. `options` are the day's (HuntDay.Options).
-- With `habits` they have two roads: "Repeat" always jumps and always waits for as
-- many, "Change" goes the way and the number EON is not ready for. "Forget" is
-- "Repeat" against an EON that learns nothing.
local function play(seed, crew, who, goal, options, habits)
	local random = newRandom(seed)
	options = table.clone(options or {})
	options.hasRoads = habits ~= nil
	options.net = NET
	if not habits or habits == "Forget" then
		options.mind = nil
	end
	local day = HuntDay.new(random, crew, options)
	local trips = { warned = 0, sealed = 0, posted = 0, gone = 0 }
	local alarms, hands = {}, {}
	for site in day.held do
		table.insert(alarms, { site = site, level = 1, seconds = 60, endsAt = math.huge, isRetake = true })
	end
	for index = 1, crew do
		hands[index] = { freeAt = 0 }
	end
	local out = nil -- a strike: when it is back
	local trip, log = nil, {} -- with NET
	local jobs = {} -- { at, fn }
	local result, firstStrike, gaps, lastEvent = nil, nil, 0, 0
	local isCalm = 0
	local silo = {} -- how far EON got with the missiles
	local function later(seconds, fn)
		table.insert(jobs, { at = day.clock + seconds, fn = fn })
	end
	local push = Horde.new(options.number or 1, random:NextNumber())
	pushes.days += 1
	if PUSH then
		day.endsAt += Horde.LONGER
	end
	while result == nil do
		if PUSH then
			if push.isOn then
				push.ran += STEP
				if day.clock > push.endsAt then
					Horde.over(push, random:NextNumber())
					day.nextAt = math.max(day.nextAt, day.clock + Horde.BREATH)
					if push.isWon then
						pushes.beaten += 1
						HuntDay.beaten(day, Horde.MENDS, Horde.DOTS)
					end
				end
			elseif Horde.wait(push, STEP, day.clock, #alarms == 0 and not (out and crew == 1)) then
				pushes.came += 1
				local counts, count = Horde.counts(push.push, crew, push.day), 0
				for _, n in counts do
					count += n
				end
				-- One after the other, as they come: hunters first, since they are at your throat.
				-- A breaker that waits its turn tears at the base.
				local home = if out then crew - 1 else crew
				-- Two guns up there, and somebody has to stay below.
				local roof = if not HAS_ROOF then 0 elseif home >= 3 then 2 else 1
				local rifles = home - roof
				local a_second = rifles * RIFLE[who.name] / (1 + RIFLE[who.name] * REFILL / LOAD) + roof * ROOF[who.name]
				local base = Raid.hits(crew, push.day) * Horde.tough(push.push, crew)
				local function takes(times)
					return (base * times / a_second + 1.5 / home) * random:NextNumber(0.8, 1.4)
				end
				local each = takes(1)
				local free, harm, sent = 0, 0, 0
				for wave = 1, math.max(counts.Breaker, counts.Hunter) do
					for _, role in { "Hunter", "Breaker" } do
						if wave <= counts[role] then
							local at = 14 + sent * Horde.every(push.push)
							sent += 1
							-- Somebody hit has to get away first, or up again.
							local times = if role == "Hunter" and Horde.isRunner(push.push, push.day, wave) then Raid.QUICK.HITS
								elseif role == "Breaker" and wave == counts.Breaker and Horde.hasHeavy(push.push, push.day) then Raid.HEAVY.HITS else 1
							free = math.max(free, at) + takes(times) * (if role == "Hunter" then 1 + (1 - who.bomber) * 1.5 else 1)
							if role == "Breaker" then
								harm += (math.min(free, Horde.LASTS) - at) * Horde.WORK
							end
						end
					end
				end
				local seconds = free + counts.Guard * each + (if counts.Guard > 0 then 6 else 0)
				push.isWon = seconds < Horde.LASTS
				push.endsAt = day.clock + math.min(seconds, Horde.LASTS)
				HuntDay.mend(day, -math.min(Horde.harmMost(crew), harm))
				for index, hand in hands do
					hand.freeAt = if out and index == 1 then hand.freeAt else math.max(hand.freeAt, push.endsAt)
				end
			end
			day.isPushed = push.isOn or (push.isDue and day.clock < Horde.LATEST)
		end
		if not habits or habits == "Forget" then
			table.clear(day.mind)
			day.prep = nil
		end
		for _, e in HuntDay.step(day, STEP) do
			if e.kind == "Alarm" then
				table.insert(alarms, { site = e.site, level = e.level, seconds = e.seconds, endsAt = day.clock + e.seconds, isDuo = e.isDuo })
			elseif e.kind == "Bomber" then
				table.insert(alarms, { isBomber = true, endsAt = day.clock + 17 })
			elseif e.kind == "Trouble" then
				table.insert(alarms, { isTrouble = true, endsAt = day.clock + 30 })
			elseif e.kind == "Link" then
				-- Two boxes far apart: together, or one after the other.
				local seconds = (if crew == 1 then 38 else 24) * random:NextNumber(0.8, 1.5)
				for index = 1, math.min(crew, 2) do
					hands[index] = { freeAt = seconds }
				end
				later(seconds, function()
					HuntDay.linked(day, random:NextNumber() < 0.75 + who.bomber * 0.25)
				end)
			elseif e.kind == "Order" then
				local order = e.order
				later(random:NextNumber(5, 11), function()
					HuntDay.answer(day, order.id, (random:NextNumber() < who.call) ~= order.isFake)
				end)
			elseif e.kind == "Over" then
				result = e.isWin
			end
		end
		if result ~= nil then
			silo.gone = day.isLaunched or nil
			break
		end
		if trip then
			trip.step(STEP)
		end
		-- What waits for as long as it takes is not in the way of a strike.
		local pressing = 0
		for _, item in alarms do
			pressing += if item.isRetake then 0 else 1
		end
		if pressing == 0 then
			isCalm += STEP
		end
		-- Alone and away, every clock stands still.
		if out and crew == 1 then
			for _, item in alarms do
				item.endsAt += STEP
			end
		end
		for index = #jobs, 1, -1 do
			if day.clock >= jobs[index].at then
				local job = table.remove(jobs, index)
				job.fn()
			end
		end
		table.sort(alarms, function(a, b)
			return a.endsAt < b.endsAt
		end)
		for index = #alarms, 1, -1 do
			local item = alarms[index]
			if day.clock >= item.endsAt and not item.isDone then
				table.remove(alarms, index)
				if item.hand then
					item.hand.freeAt = math.min(item.hand.freeAt, day.clock + 1)
				end
				if item.isBomber then
					HuntDay.bomberOver(day, false)
				elseif item.isTrouble then
					HuntDay.troubleOver(day, false)
				elseif day.stage == "Hold" and random:NextNumber() < CUTS and HuntDay.mayCut(day) then
					-- Somebody saw that it would not be done, and pulled the core.
					cuts += 1
					local off = HuntDay.cut(day)
					for other = #alarms, 1, -1 do
						if alarms[other].site and not alarms[other].isRetake and table.find(off, alarms[other].site) then
							if alarms[other].hand then
								alarms[other].hand.freeAt = math.min(alarms[other].hand.freeAt, day.clock + 1)
							end
							table.remove(alarms, other)
						end
					end
					break
				else
					HuntDay.failed(day, item.site)
					if day.held[item.site] then
						table.insert(alarms, { site = item.site, level = 1, seconds = 60, endsAt = math.huge, isRetake = true })
					end
				end
			end
		end
		silo.open = silo.open or day.silo.stage == "Open" or nil
		silo.count = silo.count or day.silo.stage == "Count" or nil
		-- Go?
		local ready = HuntDay.ready(day)
		local wanted = math.min(if habits == "Change" then another(goal, day.prep, day.plugs) else goal, #day.plugs)
		if not out and pressing == 0 and ready >= 1 and (ready >= wanted or day.isWarned or day.base <= 30 or day.endsAt - day.clock < 85) and hands[1].freeAt <= day.clock then
			if not HuntDay.leave(day) then
				trips.gone += 1
				continue
			end
			firstStrike = firstStrike or day.clock
			local plugs = {}
			local locked = HuntDay.locked(day)
			for _, plug in day.plugs do
				if #plugs < day.allowed and plug ~= locked then
					table.insert(plugs, plug)
				end
			end
			if locked and #plugs < day.allowed then
				table.insert(plugs, locked)
			end
			trips.sealed += if day.allowed < ready then 1 else 0
			-- Which way, and what that brings.
			local extra = 0
			local prep = day.prep
			if habits then
				if prep and prep.shut == "JUMP" and habits ~= "Change" then
					HuntDay.road(day, "JUMP", true)
					trips.warned += 1
					extra = TURN_SECONDS + ROUND_SECONDS
				elseif habits == "Change" and prep and (prep.shut == "JUMP" or prep.watched == "JUMP") then
					HuntDay.road(day, "ROUND", false)
					extra = ROUND_SECONDS
				else
					HuntDay.road(day, "JUMP", false)
				end
			end
			trips.posted += day.posted
			if NET then
				out = math.huge
				hands[1].freeAt = math.huge
				-- What the wall said as they left.
				local entry = { at = day.clock, dots = day.trace, heard = day.heard, isKnown = day.isKnown, kind = day.kind, trick = day.trick.name, clue = day.clues[1] }
				trip = Searchers.trip(random, day, who, {
					later = later,
					fight = function(it, road, over)
						local small = HuntDay.isSmall(day)
						entry.mission = if small then "Catch" else Hideouts.KINDS[HuntDay.SITES[day.site].part]
						entry.site, entry.found = day.site, day.clock - entry.at
						local seconds, result
						if small then
							seconds = HuntDay.guards(day) * who.guard + pulling(day, who, 1, 0) + 7
							result = if random:NextNumber() < who.loss + who.risk * (0.5 + harder(day)) then "Lost" else "Won"
						else
							seconds, result = strike(random, day, who, Sim.PLAYERS[table.find(PLAYERS, who)], day.allowed, road)
						end
						later(seconds * random:NextNumber(0.85, 1.25), function()
							over(result)
						end)
					end,
					over = function(result, road, it)
						entry.result, entry.looked, entry.ran, entry.start, entry.fooled = result, it.looked, it.ran, it.start, it.fooled
						entry.site = entry.site or day.site
						table.insert(log, entry)
						local size = day.allowed
						-- Lost means on the way, or there.
						later(if result == "Lost" then 4 else road, function()
							out, trip = nil, nil
							hands[1].freeAt = day.clock
							entry.back = day.clock - entry.at
							if day.stage ~= "Strike" then
								return
							end
							if result == "Gone" then
								HuntDay.gone(day)
							elseif result == "Lost" then
								HuntDay.coreLost(day)
							else
								if result == "Won" then
									for index = 1, size do
										HuntDay.pull(day, plugs[index])
									end
								end
								HuntDay.home(day)
							end
						end)
					end,
				})
				continue
			end
			local seconds, isLost, isGone
			if Sim then
				local result
				seconds, result = strike(random, day, who, Sim.PLAYERS[table.find(PLAYERS, who)], #plugs)
				isLost, isGone = result == "Lost", result == "Gone"
			else
				seconds = 10 + 13 + HuntDay.guards(day) * who.guard + pulling(day, who, #plugs, 0) + (#plugs - 1) * HuntDay.wakes(day) * who.guard + 7 + 15
				isLost = random:NextNumber() < who.loss + who.risk * (#plugs + harder(day))
			end
			seconds += extra
			out = day.clock + seconds * random:NextNumber(0.85, 1.25)
			hands[1].freeAt = out
			local size = #plugs
			later(out - day.clock, function()
				out = nil
				if isGone then
					HuntDay.gone(day)
				elseif isLost then
					HuntDay.coreLost(day)
				else
					for index = 1, size do
						HuntDay.pull(day, plugs[index])
					end
					HuntDay.home(day)
				end
			end)
		end
		for _, hand in hands do
			if hand.freeAt <= day.clock and not (out and hand == hands[1]) then
				for _, item in alarms do
					-- A game for two takes the hands of two.
					local other = nil
					if item.isDuo and not item.hand then
						for _, second in hands do
							if second ~= hand and second.freeAt <= day.clock and not (out and second == hands[1]) then
								other = second
							end
						end
						if not other then
							continue
						end
					end
					if not item.hand then
						item.hand = hand
						local seconds
						if item.isBomber then
							seconds = 9
							local isHit = random:NextNumber() < who.bomber
							later(seconds, function()
								if table.find(alarms, item) and isHit then
									item.isDone = true
									table.remove(alarms, table.find(alarms, item))
									HuntDay.bomberOver(day, true)
								end
							end)
						elseif item.isTrouble then
							seconds = 6 + random:NextNumber(3, 14)
							local isHeld = random:NextNumber() < who.bomber + 0.1
							later(seconds, function()
								local at = table.find(alarms, item)
								if at then
									table.remove(alarms, at)
									HuntDay.troubleOver(day, isHeld)
								end
							end)
						elseif item.isRetake then
							seconds = 2 + who.walk * random:NextNumber(0.6, 1.5) + atConsole(random, who, item)
							later(seconds, function()
								table.remove(alarms, table.find(alarms, item))
								HuntDay.retaken(day, item.site)
							end)
						else
							seconds = 1.2 + who.walk * random:NextNumber(0.6, 1.5) + atConsole(random, who, item)
							later(seconds, function()
								local at = table.find(alarms, item)
								if at then
									table.remove(alarms, at)
									local start = item.endsAt - item.seconds
									HuntDay.cleared(day, item.site, (item.endsAt - day.clock) / item.seconds)
								end
							end)
						end
						hand.freeAt = day.clock + seconds
						if other then
							other.freeAt = hand.freeAt
						end
						break
					end
				end
			end
		end
	end
	return { isWin = result, seconds = day.clock, base = day.base, left = #day.plugs, grade = HuntDay.grade(day, result), first = firstStrike or day.clock, stats = day.stats, calm = isCalm / day.clock, held = HuntDay.heldList(day), trips = trips, silo = silo, log = log }
end

-- The last night. The first one flies, the rest hold the base. Somebody who waits
-- shuts one off only once `goal` are left, or when the time is nearly up.
local function playNight(seed, crew, who, goal, options)
	local random = newRandom(seed)
	local night = LastNight.new(random, crew, options)
	local alarms, hands, jobs = {}, {}, {}
	for index = 2, crew do
		hands[index - 1] = { freeAt = 0 }
	end
	-- Alone they come back from the rocket for the missiles, and for nothing else.
	if crew == 1 then
		hands[1] = { freeAt = 0, isAlone = true }
	end
	local result, pickAt, pullAt = nil, nil, nil
	local isCounted = false
	while result == nil do
		local isUp = night.stage == "Climb" or night.stage == "Orbit"
		for _, e in LastNight.step(night, STEP, { home = crew - (if night.stage == "Switch" then 0 else 1), aboard = if night.stage == "Switch" then 0 else 1 }) do
			if e.kind == "Alarm" then
				table.insert(alarms, { site = e.site, level = e.level, seconds = e.seconds, endsAt = night.clock + e.seconds })
			elseif e.kind == "Orbit" then
				pickAt = night.clock + random:NextNumber(4, 9)
			elseif e.kind == "Switch" then
				-- Out of the ship, or out of the hall, and into the server room.
				pullAt = night.clock + (if crew == 1 then 24 else 10) * random:NextNumber(0.8, 1.6) + 3
			elseif e.kind == "Over" then
				result = e.result
			end
		end
		if result ~= nil then
			break
		end
		isCounted = isCounted or night.silo.stage == "Count"
		if LastNight.isQuiet(night) then
			for _, item in alarms do
				item.endsAt += STEP
			end
		end
		for index = #jobs, 1, -1 do
			if night.clock >= jobs[index].at then
				table.remove(jobs, index).fn()
			end
		end
		for index = #alarms, 1, -1 do
			if night.clock >= alarms[index].endsAt then
				LastNight.failed(night, table.remove(alarms, index).site)
			end
		end
		for _, hand in hands do
			if hand.freeAt <= night.clock then
				for _, item in alarms do
					if not item.hand and (not hand.isAlone or item.site == "SILOS" or (item.site == "SERVERS" and night.silo.stage == "Count")) then
						item.hand = hand
						local seconds = 1.2 + (if hand.isAlone and night.silo.try == 1 then 12 else 0) + who.walk * random:NextNumber(0.6, 1.5) + atConsole(random, who, item)
						hand.freeAt = night.clock + seconds
						table.insert(jobs, { at = hand.freeAt, fn = function()
							local at = table.find(alarms, item)
							if at then
								table.remove(alarms, at)
								LastNight.cleared(night, item.site, (item.endsAt - night.clock) / item.seconds)
							end
						end })
						break
					end
				end
			end
		end
		if night.stage == "Orbit" and pickAt and night.clock >= pickAt and (LastNight.left(night) <= goal or night.endsAt - night.clock < 14) then
			local left = {}
			for index in LastNight.SATELLITES do
				if not table.find(night.out, index) then
					table.insert(left, index)
				end
			end
			LastNight.shut(night, left[random:NextInteger(1, #left)])
			pickAt = night.clock + 3
		elseif night.stage == "Switch" and pullAt and night.clock >= pullAt then
			LastNight.pull(night)
		end
	end
	return { result = result, seconds = night.clock, base = night.base, out = #night.out, isCounted = isCounted }
end

-- From START to the ending. The rests, films and results between are about 70 s a day,
-- the opening 60 if nobody skips.
local function playGame(seed, crew, who, goal, habits)
	local game_ = Campaign.new(newRandom(seed), tonumber(process.env.KNOWN))
	local seconds, days = 60, 0
	local silo = {}
	local logs = {}
	local trips = { warned = 0, sealed = 0, posted = 0, gone = 0, strikes = 0, inDays = 0 }
	while true do
		local kind = Campaign.nextDay(game_)
		days += 1
		local r = play(seed * 31 + days * 977, crew, who, goal, { kind = kind, number = game_.day, held = game_.held, base = Campaign.base(game_, crew), been = game_.been, mind = game_.mind, nerve = game_.nerve }, habits)
		seconds += r.seconds + 70
		table.insert(logs, { kind = kind, log = r.log, isWin = r.isWin })
		trips.inDays += r.seconds
		trips.strikes += r.stats.strikes
		for name, much in r.trips do
			trips[name] += much
		end
		for name in r.silo do
			silo[name] = true
		end
		game_.isLaunched = r.silo.gone == true
		Campaign.finish(game_, r.isWin, r.base, r.held, r.stats.fooled, crew, r.stats.caught)
		if Campaign.isLost(game_) then
			return { result = if game_.isLaunched then "Launched" else "Lost", seconds = seconds, days = days, trips = trips, silo = silo, logs = logs }
		elseif Campaign.isReady(game_) then
			break
		end
	end
	local n = playNight(seed * 13 + 5, crew, who, 2, { held = game_.held, base = Campaign.base(game_, crew), nerve = game_.nerve })
	silo.night = n.isCounted or nil
	return { result = n.result, seconds = seconds + n.seconds, days = days, trips = trips, silo = silo, logs = logs }
end

local crew = tonumber(process.args[1] or "1") or 1
local RUNS = tonumber(process.env.RUNS) or (if Sim then 60 else 300)

-- Everything at once, short: whole games won by a crew that always does the same, and by
-- one that reads the wall.
if process.args[2] == "all" then
	for _, who in PLAYERS do
		local line = string.format("%d %-11s", crew, who.name)
		for goal = 1, 3 do
			for _, habits in { "Repeat", "Change" } do
				local won, daysLost, days, seconds = 0, 0, 0, 0
				for run = 1, RUNS do
					local r = playGame(run * 7919 + goal, crew, who, goal, habits)
					won += if r.result == "Copy" or r.result == "Switch" then 1 else 0
					daysLost += if r.result == "Lost" then 2 else r.days - 3
					days += r.days
					seconds += r.trips.inDays
				end
				line ..= string.format(" | %d %s %3d%% (%2d%% days lost, %3.0f s)", goal, habits, won * 100 // RUNS, daysLost * 100 // days, seconds / days)
			end
		end
		print(line)
	end
	return
end

-- How much one hunt is like the one before, and like the nine before: where they went, in
-- which order, what told them and what they did there.
if process.args[2] == "repeats" then
	if not NET then
		print("only with NET=1 ROGUE_WIDE=1")
		return
	end
	local Search = require("../src/shared/Search")
	local function share(a, b)
		return if b == 0 then 0 else a * 100 / b
	end
	print(`\nHow alike hunts are, one after the other: a crew of {crew}, {RUNS} times ten hunts in a row, two plugs at a time`)
	for _, who in PLAYERS do
		local pairs_, sameFirst, samePlaces, sameJobs, sameClue, sameWay, common, all = 0, 0, 0, 0, 0, 0, 0, 0
		local firsts, jobs, clues, ways, orders, tens, most = 0, 0, 0, 0, 0, 0, 0
		local visits, trips, bare, kinds, tricks, nothing, known, looked, found, n = {}, 0, 0, {}, {}, 0, 0, 0, 0, 0
		local atStart, kindsOfClue, fooled, byTrick = {}, {}, 0, {}
		for run = 1, RUNS do
			local days = {}
			local game_ = 0
			while #days < 10 do
				game_ += 1
				local r = playGame(run * 7919 + game_ * 104729, crew, who, 2)
				for _, one in r.logs do
					if #days < 10 and #one.log > 0 then
						table.insert(days, one.log)
					end
				end
			end
			tens += 1
			local seenFirst, seenJob, seenClue, seenWay, seenOrder, countFirst = {}, {}, {}, {}, {}, {}
			local was = nil
			for _, log in days do
				local places, job, clue, way, set = {}, {}, {}, {}, {}
				for _, e in log do
					local name = Search.SITES[e.site].name
					table.insert(places, name)
					set[name] = true
					visits[name] = (visits[name] or 0) + 1
					trips += 1
					if e.mission then
						kinds[e.mission] = (kinds[e.mission] or 0) + 1
						found += e.found
						n += 1
					else
						nothing += 1
					end
					known += if e.isKnown then 1 else 0
					looked += e.looked
					fooled += e.fooled
					local one = byTrick[if (e.mission or "Catch") == "Catch" then e.trick else e.mission] or { n = 0, found = 0, ran = 0, bad = 0, all = 0 }
					byTrick[if (e.mission or "Catch") == "Catch" then e.trick else e.mission] = one
					one.n += 1
					one.found += e.found or 0
					one.ran += e.ran
					one.all += e.back or 0
					one.bad += if e.result == "Won" then 0 else 1
					tricks[e.trick] = (tricks[e.trick] or 0) + 1
					-- What they had to go by: a clue (with what it said), or only the circle.
					local told = if e.clue then `{e.clue.kind} {e.clue.word or e.clue.from // 90}` else "Circle"
					kindsOfClue[string.match(told, "%a+")] = (kindsOfClue[string.match(told, "%a+")] or 0) + 1
					atStart[told] = (atStart[told] or 0) + 1
					table.insert(clue, told)
					table.insert(job, e.mission or "None")
					-- The whole of what a trip asks: how to find it, and what to do there.
					table.insert(way, `{string.gsub(told, " .*", "")} {e.trick} {e.mission or "None"}`)
				end
				local now = { first = places[1], places = table.concat(places, ","), jobs = table.concat(job, ","), clue = table.concat(clue, ","), way = table.concat(way, ","), set = set }
				seenFirst[now.first], seenJob[now.jobs], seenClue[clue[1]], seenWay[now.way], seenOrder[now.places] = true, true, true, true, true
				countFirst[now.first] = (countFirst[now.first] or 0) + 1
				if was then
					pairs_ += 1
					sameFirst += if was.first == now.first then 1 else 0
					samePlaces += if was.places == now.places then 1 else 0
					sameJobs += if was.jobs == now.jobs then 1 else 0
					sameClue += if was.clue == now.clue then 1 else 0
					sameWay += if was.way == now.way then 1 else 0
					for name in set do
						all += 1
						common += if was.set[name] then 1 else 0
					end
				end
				was = now
			end
			local function size(t)
				local c = 0
				for _ in t do
					c += 1
				end
				return c
			end
			firsts += size(seenFirst)
			jobs += size(seenJob)
			clues += size(seenClue)
			ways += size(seenWay)
			orders += size(seenOrder)
			local top = 0
			for _, c in countFirst do
				top = math.max(top, c)
			end
			most += top
		end
		print(string.format("\n%s: %.1f trips a hunt, %d%% with the place known as they left, %.1f wrong places looked at first, %.0f s to find it, %d%% found nothing, at a wrong door %d%%", who.name, trips / tens / 10, share(known, trips), looked / trips, found / math.max(1, n), share(nothing, trips), share(fooled, trips)))
		print(string.format("  two in a row    same first place %d%%, same places in the same order %d%%, same missions in the same order %d%%, same clues %d%%, all of finding and doing the same %d%%, places met again %d%%", share(sameFirst, pairs_), share(samePlaces, pairs_), share(sameJobs, pairs_), share(sameClue, pairs_), share(sameWay, pairs_), share(common, all)))
		print(string.format("  ten in a row    %.1f first places (one of them %.1f times), %.1f orders of places, %.1f of missions, %.1f first clues, %.1f ways of finding and doing", firsts / tens, most / tens, orders / tens, jobs / tens, clues / tens, ways / tens))
		local function list(t)
			local names = {}
			for name, count in t do
				table.insert(names, { name, count })
			end
			table.sort(names, function(a, b)
				return a[2] > b[2]
			end)
			local out = {}
			for _, one in names do
				table.insert(out, string.format("%s %d%%", one[1], share(one[2], trips)))
			end
			return table.concat(out, ", ")
		end
		print(`  places          {list(visits)}`)
		print(`  missions        {list(kinds)}`)
		print(`  clues           {list(kindsOfClue)}`)
		for _, name in { "Plain", "Double", "FarMast", "Dark", "Sneak", "Hold", "Convoy" } do
			local one = byTrick[name]
			if one then
				print(string.format("    %-8s %3d%% of trips  %3.0f s to find it  got away %.2f times  %3.0f s in all  went wrong %d%%", name, share(one.n, trips), one.found / one.n, one.ran / one.n, one.all / one.n, share(one.bad, one.n)))
			end
		end
	end
	return
end

if process.args[2] == "learns" then
	print(`\nWhat EON learns: whole games of a crew of {crew}`)
	print("the same plan every trip, before and after, and a crew that looks at the wall and changes")
	for _, who in PLAYERS do
		for goal = 1, 3 do
			local line = string.format("%-11s %d", who.name, goal)
			for _, habits in { "Forget", "Repeat", "Change" } do
				local won, lost, seconds, days, trips = 0, 0, 0, 0, { warned = 0, sealed = 0, posted = 0, gone = 0, strikes = 0 }
				for run = 1, RUNS do
					local r = playGame(run * 7919 + goal, crew, who, goal, habits)
					won += if r.result == "Copy" or r.result == "Switch" then 1 else 0
					lost += if r.result == "Lost" then 1 else 0
					seconds += r.trips.inDays
					days += r.days
					for name in trips do
						trips[name] += r.trips[name]
					end
				end
				line ..= string.format("  | %s won %3d%%, a day %3.0f s, %3.1f trips, %4.1f guards, %3.1f blocks, %3.1f sealed, %3.1f gone", habits, won * 100 // RUNS, seconds / days, trips.strikes / days, trips.posted / RUNS, trips.warned / RUNS, trips.sealed / RUNS, trips.gone / RUNS)
			end
			print(line)
		end
	end
	return
end

if process.args[2] ~= "games" then
	for _, info in { { "First", 1 }, { "Silence", 2 }, { "Runner", 3 }, { "Siege", 3 } } do
		print(`\n{info[1]}, as day {info[2]}: a crew of {crew}, {RUNS} days each`)
		print(string.format("%-11s %-8s %5s %7s %7s %6s %6s %6s %6s %7s %7s", "player", "goes at", "win", "length", "won in", "base", "plugs", "lost", "calls", "strikes", "first"))
		for _, who in PLAYERS do
			for goal = 1, 3 do
				local wins, seconds, won, base, plugs, lost, calls, strikes, first, grades = 0, 0, 0, 0, 0, 0, 0, 0, 0, {}
				for run = 1, RUNS do
					local r = play(run * 7919 + goal, crew, who, goal, { kind = info[1], number = info[2] })
					wins += if r.isWin then 1 else 0
					won += if r.isWin then r.seconds else 0
					seconds += r.seconds
					base += r.base
					plugs += 3 - r.left
					lost += r.stats.lost
					calls += r.stats.lies + r.stats.fooled
					strikes += r.stats.strikes
					first += r.first
					grades[r.grade] = (grades[r.grade] or 0) + 1
				end
				print(string.format("%-11s %-8s %4.0f%% %6.0fs %6.0fs %6.0f %6.2f %6.1f %6.1f %7.1f %6.0fs  S%d A%d B%d", who.name, `{goal}`, wins / RUNS * 100, seconds / RUNS, won / math.max(1, wins), base / RUNS, plugs / RUNS, lost / RUNS, calls / RUNS, strikes / RUNS, first / RUNS,
					(grades.S or 0) * 100 // RUNS, (grades.A or 0) * 100 // RUNS, (grades.B or 0) * 100 // RUNS))
			end
		end
	end

	print(`\nThe last night, waiting for so many left: a crew of {crew}`)
	for _, who in PLAYERS do
		for goal = 1, 3 do
			local count, seconds, out = {}, 0, 0
			for run = 1, RUNS do
				local r = playNight(run * 7919 + goal, crew, who, goal)
				count[r.result] = (count[r.result] or 0) + 1
				seconds += r.seconds
				out += r.out
			end
			print(string.format("%-11s %d  Copy %3d%%  Switch %3d%%  Gone %3d%%  Base %3d%%  %4.0f s  %.1f ruled out", who.name, goal,
				(count.Copy or 0) * 100 // RUNS, (count.Switch or 0) * 100 // RUNS, (count.Gone or 0) * 100 // RUNS, (count.Base or 0) * 100 // RUNS, seconds / RUNS, out / RUNS))
		end
	end
end

print(`\nWhole games: a crew of {crew}`)
for _, who in PLAYERS do
	for goal = 1, 3 do
		local count, seconds, days, runs = {}, 0, 0, RUNS // 2
		for run = 1, runs do
			local r = playGame(run * 7919 + goal, crew, who, goal)
			count[r.result] = (count[r.result] or 0) + 1
			seconds += r.seconds
			days += r.days
			for name in r.silo do
				count[name] = (count[name] or 0) + 1
			end
		end
		local won = ((count.Copy or 0) + (count.Switch or 0)) * 100 // runs
		print(string.format("%-11s goes at %d  won %3d%% (copy %d%%, switch %d%%)  days lost %d%%  %4.1f days  %4.1f minutes  silo by day: open %d%%, counting %d%%, launched %d%%; last night: counting %d%%; any launch %d%%", who.name, goal, won,
			(count.Copy or 0) * 100 // runs, (count.Switch or 0) * 100 // runs, (count.Lost or 0) * 100 // runs, days / runs, seconds / runs / 60,
			(count.open or 0) * 100 // runs, (count.count or 0) * 100 // runs, (count.gone or 0) * 100 // runs, (count.night or 0) * 100 // runs, (count.Launched or 0) * 100 // runs))
	end
end
if Sim then
	print("\nThe missions, all strikes together")
	for kind, count in missions.count do
		print(string.format("%-8s %5d strikes  %4.0f s  went wrong %d%%", kind, count, missions.seconds[kind] / count, missions.bad[kind] * 100 // count))
	end
end
