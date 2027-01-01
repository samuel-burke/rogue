--!strict
-- Runs one hunting day (docs/HUNT_DAY.md). The rules and the numbers are in
-- shared/HuntDay.luau. This tells them what happened in the base and out there,
-- and does what they answer.
--
-- Hunt.setup(round, room)     once, before the round folder is shared
-- Hunt.run(count, options)    one whole day. Gives back how it went
-- Hunt.mend(amount)           a repair kit
--
-- What it shares is in the table at the end of docs/HUNT_DAY.md.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Habits = require(ReplicatedStorage.Shared.Habits)
local Hideouts = require(ReplicatedStorage.Shared.Hideouts)
local HordeRules = require(ReplicatedStorage.Shared.HordeRules)
local OutpostRules = require(ReplicatedStorage.Shared.OutpostRules)
local HuntDay = require(ReplicatedStorage.Shared.HuntDay)
local Nerve = require(ReplicatedStorage.Shared.Nerve)
local PlugNames = require(ReplicatedStorage.Shared.PlugNames)
local Search = require(ReplicatedStorage.Shared.Search)
local Tricks = require(ReplicatedStorage.Shared.Tricks)
local AirDefence = require(script.Parent.AirDefence)
local Credits = require(script.Parent.Credits)
local CoreLever = require(script.Parent.CoreLever)
local Crisis = require(script.Parent.Crisis)
local Horde = require(script.Parent.Horde)
local Outposts = require(script.Parent.Outposts)
local Hazards = require(script.Parent.Hazards)
local Downed = require(script.Parent.Downed)
local Drones = require(script.Parent.Drones)
local Helicopter = require(script.Parent.Helicopter)
local HideSites = require(script.Parent.HideSites)
local HuntNews = require(script.Parent.HuntNews)
local Storm = require(script.Parent.Storm)
local HuntTable = require(script.Parent.HuntTable)
local Line = require(script.Parent.Line)
local Ranks = require(script.Parent.Ranks)
local SiloNews = require(script.Parent.SiloNews)
local Sortie = require(script.Parent.Sortie)
local GarageDoor = require(script.Parent.GarageDoor)
local Smash = require(script.Parent.Smash)
local TrickSites = require(script.Parent.TrickSites)
local Upgrades = require(script.Parent.Upgrades)

local BEAT = 0.1
local END_SECONDS = 2.5 -- the last news stands for a moment before the day is over
local LAUNCH_SECONDS = 9 -- everybody watches the missiles go (client/SiloFx.luau)
-- EON goes dark with the last plug: everything does, and comes back white.
local WIN_SECONDS = 6
local WIN_DARK = 2.2
local CUT_DARK = 7 -- the lights are out, when the core is cut off
local ANSWER_REST = 0.3
local ARMOR = 0.8 -- what the base loses with that upgrade
local MEDIC = 0.35 -- and what comes back a second with the other, while it is calm
-- What went wrong with the building was held if it did less to it than this.
local TROUBLE_LEAST = 10

-- What command says as a day begins.
local Today = require(script.Parent.Today)

local OPENINGS: { [string]: { { at: number, text: string } } } = {
	First = {
		{ at = 0.5, text = "Five consoles in here can still say no to EON, for the whole world." },
		{ at = 4.6, text = "It wants all five before dark." },
	},
	Silence = {
		{ at = 0.5, text = "EON cut the line. Nothing can be traced." },
		{ at = 4.6, text = "Until it is mended, EON is anywhere." },
	},
	Runner = {
		{ at = 0.5, text = "It will not sit still today." },
		{ at = 4.6, text = "It knows now that you come looking." },
	},
	Siege = {
		{ at = 0.5, text = "Today it comes to you. Watch the building." },
		{ at = 4.6, text = "What it breaks, it breaks from close by." },
	},
}
-- The first day, by how it begins (shared/DayPlan.luau).
local BEGINS: { [string]: { { at: number, text: string } } } = {
	Road = {
		{ at = 0.5, text = "They are already on the road." },
		{ at = 5, text = "Five consoles in here can still say no to EON. It has sent walkers for them." },
	},
	Air = {
		{ at = 0.5, text = "Something is over the yard." },
		{ at = 5, text = "Five consoles in here can still say no to EON. It would like the building flat." },
	},
	Phone = {
		{ at = 0.5, text = "Five consoles in here can still say no to EON, for the whole world." },
	},
	Hush = {
		{ at = 0.5, text = "It is quiet. It has not been quiet for days." },
		{ at = 14, text = "Every other station went quiet like this, first." },
	},
	Rush = {
		{ at = 0.5, text = "It is in the wires. Two at once." },
		{ at = 6, text = "Five consoles in here can still say no to EON. It wants all five before dark." },
	},
}
local LATER: { [string]: { string } } = {
	Road = { "Movement on the road, and the coffee is not even hot.", "They walked all night. They are here." },
	Air = { "Engines. High up, and not ours.", "Look up. It did not wait for the sun." },
	Phone = { "The phone. At this hour?", "Somebody is on the line already." },
	Hush = { "Nothing. Not one alarm all night.", "It is letting us wake up. I do not like it." },
	Rush = { "Two alarms before breakfast.", "It was in the wires all night. Go." },
}
local TROUBLES: { [string]: string } = {
	Siege = "Something is at the garage door.",
	Flood = "The water room is flooding.",
	Cell = "A fuel cell is going to blow, in here.",
	Cable = "A live cable is down. The main switch feeds it.",
	Gale = "It has the fans.",
	Eye = "It is watching the hall. It sees what moves.",
	Raid = "Walkers on the road. They are after the boxes by the garage.",
}

export type Result = {
	isWin: boolean,
	isLaunched: boolean, -- the missiles went up, and that is the end of the game
	base: number, -- what is left of it, 0 to 100
	held: { string }, -- systems EON still has
	left: number, -- plugs
	seconds: number,
	grade: string,
	stats: { [string]: number },
}

local Hunt = {}
local round: Instance
local random = Random.new()
local day: HuntDay.Day? = nil

local function share(name: string, value: { [string]: any }?)
	local text = if value then HttpService:JSONEncode(value) else ""
	if round:GetAttribute(name) ~= text then
		round:SetAttribute(name, text)
	end
end

local say = HuntNews.say

-- What the place asks for, once on every trip, and not before they know which it is.
local isBriefed = false
local function brief(current: HuntDay.Day)
	if isBriefed or not Config.WideMap or not current.isKnown then
		return
	end
	isBriefed = true
	say(Hideouts.BRIEF[if HuntDay.isSmall(current) then "Catch" else Hideouts.KINDS[current.sites[current.site].part]], "Plain")
end

-- The way out to where EON is, and what comes back from there.
local function wayTo(current: HuntDay.Day): Sortie.Hunt
	local place = current.sites[current.site].part
	local small = if current.isNet then Search.SITES[current.site].small else nil
	return {
		part = place,
		plugs = function()
			return current.plugs :: { string }
		end,
		allowed = function()
			return current.allowed
		end,
		guards = function()
			return HuntDay.guards(current)
		end,
		wakes = function()
			return HuntDay.wakes(current)
		end,
		chasers = function()
			return HuntDay.chasers(current)
		end,
		hounds = function()
			-- In Studio, on Workspace: HuntHounds = 2 sends that many.
			local wanted = if RunService:IsStudio() then Workspace:GetAttribute("HuntHounds") else nil
			return if type(wanted) == "number" then wanted else HuntDay.hounds(current)
		end,
		sky = function()
			return { key = current, number = current.number, nerve = Nerve.step(current.nerve) }
		end,
		fury = function()
			return HuntDay.fury(current)
		end,
		onLeave = function()
			local isStrike = HuntDay.leave(current)
			isBriefed = false
			if isStrike and not current.isKnown then
				say(Tricks.SAYS[current.trick.name] or "It is somewhere in the circle.", "Plain")
			end
			return isStrike
		end,
		onPull = function(plug: string, _player: Player)
			return HuntDay.pull(current, plug :: any)
		end,
		onHome = function()
			HuntDay.home(current)
		end,
		onLost = function()
			HuntDay.coreLost(current)
		end,
		mission = if small then nil else Hideouts.KINDS[place],
		small = small,
		runs = current.runs,
		far = TrickSites.far(current),
		onRan = function()
			HuntDay.ran(current)
		end,
		isKnown = function()
			return current.isKnown
		end,
		middle = function()
			return current.fix
		end,
		level = HuntDay.place(current),
		say = say,
		onGone = function()
			HuntDay.gone(current)
		end,
		shut = if current.prep then current.prep.shut else nil,
		locked = if current.prep then current.prep.locked else nil,
		onRoad = function(way: Habits.Way, isSeen: boolean)
			return HuntDay.road(current, way, isSeen)
		end,
	}
end

-- `count` says how many are in the game now. Without options it is a first day.
function Hunt.run(count: () -> number, options: HuntDay.Options?): Result
	local set: HuntDay.Options = table.clone(options or {})
	set.hasRoads = Config.WideMap
	set.net = Config.WideMap
	set.opening = Today.opening()
	TrickSites.begin(set.number, set.been)
	local current = HuntDay.new(random, count(), set)
	day = current
	if Config.Horde then
		current.endsAt += HordeRules.LONGER
	end
	if set.isTraced then
		HuntDay.setTrace(current, 1)
	end
	local harm = current.harm
	local startedAt = Workspace:GetServerTimeNow()
	local result: boolean? = nil
	local toldAt = 0
	local opening = if current.kind == "First" then BEGINS[current.opening] or OPENINGS.First else OPENINGS[current.kind]
	-- On any other day what it starts with is said first, and then what kind of day it is.
	local starts = LATER[current.opening]
	if current.kind ~= "First" and starts then
		opening = { { at = 0.5, text = starts[random:NextInteger(1, #starts)] }, { at = 5, text = opening[1].text }, { at = 9.5, text = opening[2].text } }
	end
	-- What the trouble in the building has done so far.
	local hurtBy = 0
	local movesAt: number? = nil

	-- Everything a screen needs, and server time for what has a clock of its own.
	local function shareDay()
		local view = HuntDay.view(current)
		if current.movesAt < math.huge then
			local ends = Workspace:GetServerTimeNow() + current.movesAt - current.clock
			-- Not a new text every step for the same moment.
			if not movesAt or math.abs(movesAt - ends) > 1 then
				movesAt = math.floor(ends)
			end
			view.movesAt = movesAt
		else
			movesAt = nil
		end
		share("Hunt", view)
	end

	round:SetAttribute("Integrity", math.ceil(current.base))
	round:SetAttribute("EndsAt", startedAt + current.endsAt)
	round:SetAttribute("Phase", 1)
	round:SetAttribute("Outcome", "")
	round:SetAttribute("EonLine", "")
	share("HuntOrder", nil)
	shareDay()
	round:SetAttribute("State", "Assault")

	Crisis.start({
		onFail = function(_kind: string, site: string)
			HuntDay.failed(current, site)
			AirDefence.lost(current, site)
		end,
		onClear = function(_kind: string, players: { Player }, site: string, left: number)
			for _, player in players do
				Credits.add(player, "Alarm", 1)
			end
			AirDefence.won(current, site)
			HuntDay.cleared(current, site, left)
		end,
		onDrop = function(site: string)
			HuntDay.cancel(current, site)
		end,
		onRetake = function(site: string, player: Player?)
			if player then
				Credits.add(player, "Alarm", 1)
			end
			HuntDay.retaken(current, site)
		end,
	}, set.held)
	Hazards.start({
		crew = current.crew,
		isEasy = current.number <= 1,
		onDamage = function(amount: number, kind: string)
			if kind == "Bomb" then
				HuntDay.bombed(current, amount)
			elseif kind == current.trouble then
				hurtBy += amount
			else
				-- A fire that a bomb has started.
				HuntDay.burn(current, amount * Sortie.ease())
			end
		end,
		onClear = function(kind: string)
			if kind == "Bomber" then
				HuntDay.bomberOver(current, Drones.wasTurned(), 0)
				if Drones.wasTurned() then
					say("That is enough of them. The rest have turned back.", "Good")
				end
			elseif kind == current.trouble then
				HuntDay.troubleOver(current, hurtBy < TROUBLE_LEAST)
			end
		end,
	})

	CoreLever.arm(function()
		return HuntDay.mayCut(current)
	end, function(player: Player)
		local sites = HuntDay.cut(current)
		if not sites then
			return false
		end
		Crisis.release(sites)
		Credits.add(player, "Alarm", 1)
		local clock = Workspace:GetServerTimeNow()
		round:SetAttribute("Surge", clock)
		round:SetAttribute("CoreOff", clock + CUT_DARK)
		round:SetAttribute("Blackout", math.max((round:GetAttribute("Blackout") or 0) :: number, clock + CUT_DARK))
		return true
	end)

	Storm.begin(round, current.number, Random.new())
	local last = os.clock()
	local wasPushed = false
	local isWipedOut = false
	Downed.begin()
	GarageDoor.reset()
	Smash.reset()
	while result == nil do
		task.wait(BEAT)
		local clock = os.clock()
		local dt = math.min(clock - last, 1)
		last = clock
		HuntDay.setCrew(current, count())
		if round:GetAttribute("Siege") == true and current.crew == 1 and current.nextAt < math.huge then
			current.nextAt += dt -- one of them cannot be in two places
		end
		current.harm = harm * (if Upgrades.has("Armor") then ARMOR else 1)
		local line = opening[toldAt + 1]
		if line and current.clock >= line.at then
			toldAt += 1
			say(line.text, "Plain")
		end
		if RunService:IsStudio() then
			Hunt.shortcuts(current)
		end
		Crisis.step()
		CoreLever.step()
		Hazards.step()
		Line.step()
		local weather = Storm.step(current.clock)
		if weather == "Seen" then
			say("There is a wall of dust in the west. It is coming this way.", "Plain")
		elseif weather == "Here" then
			say("EON is as blind in this as we are. Its helicopter cannot fly.", "Plain")
		elseif weather == "Walkers" then
			-- Only if there is nothing else, and somebody to see them.
			if Hazards.count() == 0 and not Horde.isOn() and not Sortie.isOutAlone() and Hazards.force("Raid") then
				say("Something is walking in the dust.", "Bad")
			end
		elseif weather == "Gone" then
			say("The air is clear again, for them too.", "Plain")
		end
		Helicopter.roam(if current.stage == "Over" then nil else Sortie.roaming(), { key = current, number = current.number, nerve = Nerve.step(current.nerve) })
		if current.stage ~= "Over" then
			Sortie.prowl(current.number)
		end
		local isOutAlone = Sortie.isOutAlone()
		-- A spy that sees somebody. Not while there is nobody at home to hurry for.
		local seen = Hazards.hurry()
		if seen > 0 and not isOutAlone then
			HuntDay.hurry(current, seen)
		end
		if Upgrades.has("Medic") and Crisis.count() == 0 and Hazards.count() == 0 and next(current.held) == nil then
			HuntDay.mend(current, MEDIC * dt)
		end
		if Downed.step(dt) and current.stage ~= "Over" then
			isWipedOut = true
			HuntDay.finish(current, false)
		end
		local push = Horde.step(dt, current.clock, isOutAlone, current.stage ~= "Over")
		if push == "Bombers" and not current.hasBomber and Hazards.force("Bomber") then
			current.hasBomber = true
		elseif push == "Beaten" then
			HuntDay.beaten(current, HordeRules.MENDS, HordeRules.DOTS)
		end
		local dots = if current.stage ~= "Over" then Outposts.step(dt, current.clock, current.number) else nil
		if dots then
			HuntDay.beaten(current, 0, dots)
			HuntDay.hurry(current, -OutpostRules.DEAF)
		end
		local isOn = Horde.isOn()
		if wasPushed and not isOn then
			-- Quiet, to mend and get ready.
			current.nextAt = math.max(current.nextAt, current.clock + HordeRules.BREATH)
		end
		wasPushed = isOn
		current.isPushed = isOn or (Horde.isDue() and current.clock < HordeRules.LATEST)
		for _, effect in HuntDay.step(current, dt, isOutAlone) do
			if effect.kind == "Alarm" then
				if not Crisis.strikeAt(effect.site, effect.game, effect.level, effect.seconds, HuntDay.quick(effect.level)) then
					HuntDay.cancel(current, effect.site)
				end
			elseif effect.kind == "Bomber" then
				if Hazards.force("Bomber") then
					say("Something is coming over the yard.", "Bad")
				else
					current.hasBomber = false
				end
			elseif effect.kind == "Spy" then
				if Hazards.force("Spy") then
					say("A drone is watching the yard.", "Plain")
				end
			elseif effect.kind == "Trouble" then
				hurtBy = 0
				if Hazards.force(effect.trouble) then
					say(TROUBLES[effect.trouble], "Bad")
				else
					HuntDay.noTrouble(current)
				end
			elseif effect.kind == "Link" then
				Line.start({
					strike = function()
						HuntDay.strike(current)
					end,
					onEnd = function(isWin: boolean)
						HuntDay.linked(current, isWin)
					end,
				})
			elseif effect.kind == "Order" then
				-- Never whether it is a lie, or a client could read it.
				local order = effect.order
				share("HuntOrder", {
					id = order.id,
					name = order.name,
					word = order.word,
					line = order.line,
					hour = order.hour,
					place = order.place,
					endsAt = Workspace:GetServerTimeNow() + order.seconds,
					seconds = order.seconds,
				})
			elseif effect.kind == "OrderOver" then
				share("HuntOrder", nil)
			elseif effect.kind == "Board" then
				share("HuntBoard", effect.board :: any)
			elseif effect.kind == "Found" then
				Sortie.hunt(wayTo(current))
			elseif effect.kind == "Moved" then
				if current.trace > 0 then
					TrickSites.moved(effect.from, effect.to, effect.via)
				end
				HideSites.show(current.site)
				if effect.isOut then
					Sortie.follow(wayTo(current))
				elseif current.isFound and current.stage == "Hold" then
					Sortie.hunt(wayTo(current))
				end
			elseif effect.kind == "Lost" then
				Sortie.endHunt(effect.isKept)
			elseif effect.kind == "Help" then
				Sortie.help()
			elseif effect.kind == "Wake" then
				Sortie.wake()
			elseif effect.kind == "Hurt" then
				local signs: { string } = {}
				for index, plug in effect.plugs do
					signs[index] = PlugNames.BY[plug].sign
				end
				local names = table.concat(signs, " and ")
				say(`{names} {if #effect.plugs == 1 then "is" else "are"} gone for good. {#current.plugs} left.`, "Good", "CoreHome")
				-- The whole building feels it.
				round:SetAttribute("Surge", Workspace:GetServerTimeNow())
				round:SetAttribute("EonLine", PlugNames.BY[effect.plugs[#effect.plugs]].hurt)
			elseif effect.kind == "Say" then
				say(effect.text, effect.tone, effect.cue)
			elseif effect.kind == "Eon" then
				round:SetAttribute("EonLine", effect.text)
			elseif effect.kind == "Over" then
				result = effect.isWin
			end
		end
		if current.isNet and result == nil then
			HideSites.show(current.site)
			if TrickSites.step(current, dt) then
				HuntDay.seen(current)
			end
			if current.stage == "Strike" then
				brief(current)
			end
		end
		HuntNews.tell()
		shareDay()
		SiloNews.tell(round, current.silo, current.crew)
		local base = math.ceil(current.base)
		if round:GetAttribute("Integrity") ~= base then
			round:SetAttribute("Integrity", base)
		end
		-- The lights and the music close in with every notch.
		local phase = 1 + math.min(3, if current.stage == "Strike" then current.allowed else HuntDay.ready(current))
		if round:GetAttribute("Phase") ~= phase then
			round:SetAttribute("Phase", phase)
		end
	end

	local isWin = result == true
	local seconds = current.clock
	Crisis.stop()
	CoreLever.rest()
	Hazards.stop()
	Horde.stop()
	Outposts.stop()
	Line.stop()
	Sortie.endHunt()
	TrickSites.stop()
	HideSites.show(nil)
	share("HuntOrder", nil)
	say(
		if isWin then "EON is dark. All of it." elseif current.isLaunched then "They are away. All of them." elseif isWipedOut then "Nobody is left standing." elseif current.base <= 0 then "The base is gone." else "It is dark. EON has the night.",
		if isWin then "Good" else "Bad",
		if isWin then "Won" elseif current.base <= 0 or current.isLaunched then "Gone" else "Dark"
	)
	HuntNews.tell()
	if isWin then
		local clock = Workspace:GetServerTimeNow()
		round:SetAttribute("Surge", clock)
		round:SetAttribute("Blackout", clock + WIN_DARK)
		round:SetAttribute("Phase", 1) -- the lamps come back white, not red
		task.wait(WIN_SECONDS)
	else
		task.wait(if current.isLaunched then LAUNCH_SECONDS else END_SECONDS)
	end
	SiloNews.tell(round, nil)
	Downed.finish()
	day = nil
	return {
		isWin = isWin,
		isLaunched = current.isLaunched,
		base = current.base,
		held = HuntDay.heldList(current),
		left = #current.plugs,
		seconds = seconds,
		grade = HuntDay.grade(current, isWin),
		stats = table.clone(current.stats) :: any,
	}
end

-- Nothing of the day is on the screens any more. After its last picture.
function Hunt.clear()
	share("Hunt", nil)
	share("HuntBoard", nil)
	share("HuntOrder", nil)
end

-- False if there is nothing to mend.
function Hunt.mend(amount: number): boolean
	local current = day
	if not current or current.stage == "Over" or current.base >= 100 then
		return false
	end
	HuntDay.mend(current, amount)
	return true
end

-- In Studio, on Workspace: HuntPlace = "FUEL" (the convoy), "GUIDANCE" (the sneak),
-- "KEYS" (the hold) or the name of a small place (HidePlaces.LIST) says where EON is,
-- before it is found. HuntMove = true makes it move now. HuntTrace = a number of dots
-- sets the trace now, HuntCall = "True" or "Fake" makes the phone ring, HuntBase sets
-- the base, HuntHabits = "JUMP JUMP 3 HANDS" is what EON has learned for the next place
-- it is found at (Habits.read), and HuntSkip = "Win" or "Lose" ends the day. HuntSilo =
-- "Doors" makes EON go for the silo now, "Open" opens it, "Count" starts the countdown.
function Hunt.shortcuts(current: HuntDay.Day)
	local skip = Workspace:GetAttribute("HuntSkip")
	if skip == "Win" or skip == "Lose" then
		Workspace:SetAttribute("HuntSkip", nil)
		HuntDay.finish(current, skip == "Win")
	end
	local dots, call, base = Workspace:GetAttribute("HuntTrace"), Workspace:GetAttribute("HuntCall"), Workspace:GetAttribute("HuntBase")
	local habits = Workspace:GetAttribute("HuntHabits")
	if type(habits) == "string" then
		Workspace:SetAttribute("HuntHabits", nil)
		Habits.read(current.mind, habits)
	end
	local place = Workspace:GetAttribute("HuntPlace")
	if type(place) == "string" and not current.isFound then
		HuntDay.setPlace(current, place)
	end
	if Workspace:GetAttribute("HuntMove") == true then
		Workspace:SetAttribute("HuntMove", nil)
		HuntDay.setMoving(current)
	end
	if type(dots) == "number" then
		Workspace:SetAttribute("HuntTrace", nil)
		HuntDay.setTrace(current, dots)
	end
	if call ~= nil then
		Workspace:SetAttribute("HuntCall", nil)
		HuntDay.ring(current, call == "Fake")
	end
	local silo = Workspace:GetAttribute("HuntSilo")
	if silo == "Doors" or silo == "Open" or silo == "Count" then
		Workspace:SetAttribute("HuntSilo", nil)
		HuntDay.setSilo(current, silo)
	end
	if type(base) == "number" then
		Workspace:SetAttribute("HuntBase", nil)
		current.base = math.clamp(base, 1, 100)
	end
end

function Hunt.setup(newRound: Instance, room: Instance)
	round = newRound
	HuntNews.setup(round)
	Line.build(room, round)
	for _, name in { "Hunt", "HuntBoard", "HuntOrder", "Silo" } do
		round:SetAttribute(name, "")
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = "HuntAnswer"
	remote.Parent = round
	local answeredAt: { [Player]: number } = {}
	remote.OnServerEvent:Connect(function(player: Player, id: unknown, isTrusted: unknown)
		local current = day
		local clock = os.clock()
		if not current or type(id) ~= "number" or type(isTrusted) ~= "boolean" or clock - (answeredAt[player] or 0) < ANSWER_REST then
			return
		end
		answeredAt[player] = clock
		local order = current.order
		if order and HuntDay.answer(current, id, isTrusted) then
			Ranks.answered(player, order.isFake, isTrusted)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		answeredAt[player] = nil
	end)

	-- What there is to read is on the big wall (client/HuntWall.luau).
	HuntTable.setup(room, round)
	AirDefence.setup(round, room)
end

return Hunt
