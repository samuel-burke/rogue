--!strict
-- Reasons to come back: XP and ranks, medals, patches for each job, orders for
-- the day and week, and best results. All of it is looks and records. Nothing
-- here changes how the game plays, and missing a day costs nothing.
--
-- It follows the round by its attributes, so it needs few calls:
--   Ranks.start(round, room)          once, when the room is built
--   Ranks.dress(character, gear, isSuit)   from Crew.luau, for each set of clothes
--   Ranks.cleared(strike)             from Crisis.luau, for each strike beaten
--   Ranks.ending(id, isWin)           when a game is over
--   Ranks.chooseThreat(room, seconds), Ranks.threat()   how hard, see Threat.luau
--   Ranks.daily()                     today's twist and orders
--
-- On each player: Rank, RankName, RankShort, RankTitle, Xp, NextXp (0 at the top),
-- Streak, GamesPlayed, Service (JSON for the board) and XpCard (JSON for the card).
-- On the round: CrewRecord (JSON for the board) and Threat (the DEFCON number).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Credits = require(script.Parent.Credits)
local Insignia = require(script.Parent.Insignia)
local RecordBoard = require(script.Parent.RecordBoard)
local SaveStore = require(script.Parent.SaveStore)
local Service = require(script.Parent.Service)
local Threat = require(script.Parent.Threat)

type Own = SaveStore.Own

-- XP for one of each deed. The kinds are those in Credits.luau.
local DEEDS: { [string]: number } = { Alarm = 10, Foam = 1.2, Swat = 3, Brace = 4, Cell = 2.5, Wheel = 2, Kit = 20, Switch = 2, Plug = 20, Gale = 2.5 }
local DEED_CAP = 60 -- from one kind in one round, so doing a bit of everything is best
local DUTY_XP = 20
local ROUND_XP: { [string]: number } = { Assault = 60, Case = 60, Plant = 80, Finale = 100, Satellite = 120, Trap = 120 }
local GAME_XP, LOSS_XP = 250, 80
local STREAK_XP, STREAK_CAP = 40, 5
local MEDAL_XP, PATCH_XP = 60, 60
local LOAD_SECONDS = 5

-- Which deeds count for which patch. Others come from Ranks.cleared.
local WORK: { [string]: { string } } = {
	Fires = { "Foam" },
	Drones = { "Swat" },
	Floods = { "Wheel" },
	Keys = { "Team" },
	Repairs = { "Kit", "Retake" },
}
-- Strikes for two, and the medal for each.
local TEAM: { [string]: string } = {
	Keys = "TwoKeys", Pump = "TwoKeys",
	Disarm = "SteadyVoice", Faces = "SteadyVoice", Shaft = "SteadyVoice",
}
-- These can also be beaten alone, and then count as any other console.
local TEAM_OF_TWO = { RadarTwo = true, IsolateTwo = true, OverrideTwo = true, DecryptTwo = true, BackupTwo = true, ValvesTwo = true }
local IDLE = { Quiet = true, Order = true, Result = true }
local CASE = { Alert = true, Hunt = true, Losing = true, Silence = true }

local Ranks = {}

local round: Instance? = nil
local roundKind: string? = nil
local roundAt = 0
local gameAt = 0 -- when this game's first round began
local here: { [Player]: boolean } = {} -- since the start of the round
local served: { [Player]: boolean } = {} -- took part in this game
local tally: { [Player]: { [string]: number } } = {}
-- Medals earned since the last card, so that each is shown once.
local news: { [Player]: { string } } = {}
local cardNumber = 0
local lastDump: unknown = nil
local crew = { day = 0, week = 0, daily = {} :: { [string]: number }, weekly = {} :: { [string]: number } }

local function ownOf(player: Player): Own?
	return SaveStore.get(player.UserId)
end

local function attribute(name: string): any
	local current = round
	return if current then current:GetAttribute(name) else nil
end

-- ORDERS --------------------------------------------------------------------

local function today(): Service.Daily
	local daily = Service.daily()
	if daily.day ~= crew.day then
		crew.day = daily.day
		crew.daily = {}
	end
	if daily.week ~= crew.week then
		crew.week = daily.week
		crew.weekly = {}
	end
	return daily
end

local function count(kind: string, amount: number)
	local daily = today()
	for _, order in daily.orders do
		if order.kind == kind then
			crew.daily[order.id] = (crew.daily[order.id] or 0) + amount
		end
	end
	if daily.weekly.kind == kind then
		crew.weekly[daily.weekly.id] = (crew.weekly[daily.weekly.id] or 0) + amount
	end
end

function Ranks.daily(): Service.Daily
	return today()
end

-- WHAT PEOPLE DO --------------------------------------------------------------

local function note(player: Player, kind: string, amount: number)
	if not roundKind then
		return
	end
	local own = tally[player]
	if not own then
		own = {}
		tally[player] = own
		here[player] = true -- somebody who came late, and helped
	end
	own[kind] = (own[kind] or 0) + amount
end

local function did(player: Player, kind: string): number
	local own = tally[player]
	return if own then own[kind] or 0 else 0
end

-- Credits.luau keeps its scores to itself, so listen to them being added.
local addCredit = Credits.add
Credits.add = function(player: Player, kind: string, amount: number)
	addCredit(player, kind, amount)
	if roundKind then
		note(player, kind, amount)
		count(kind, amount)
	end
end

local function award(player: Player, id: string)
	local own = ownOf(player)
	-- Without the save, nobody knows whether it was earned before.
	if not own or not own.isLoaded or SaveStore.total(own).medals[id] then
		return
	end
	local gain = SaveStore.gain(own)
	gain.medals[id] = true
	gain.xp += MEDAL_XP
	local fresh = news[player] or {}
	news[player] = fresh
	table.insert(fresh, id)
end

export type Strike = {
	kind: string,
	player: Player?, -- who beat it
	users: { [Player]: number }, -- everyone at it, and when each opened it
	left: number, -- seconds on its clock
	isRetake: boolean,
}

function Ranks.cleared(strike: Strike)
	if not roundKind then
		return
	end
	-- Giving a system up is quick, and also comes through here.
	local dump = attribute("Dumped")
	local isDump = dump ~= lastDump and dump ~= ""
	lastDump = dump
	local player = strike.player
	local medal = TEAM[strike.kind]
	if TEAM_OF_TWO[strike.kind] and not isDump then
		local first = next(strike.users)
		if first and next(strike.users, first) then
			medal = "SteadyVoice"
		end
	end
	if medal then
		for user in strike.users do
			note(user, "Team", 1)
			award(user, medal)
		end
		if player then
			note(player, "NotConsole", 1)
		end
		return
	elseif not player then
		return
	elseif isDump then
		note(player, "NotConsole", 1)
		return
	end
	if strike.isRetake then
		note(player, "Retake", 1)
		award(player, "TakenBack")
	elseif strike.left < 1 then
		award(player, "LastSecond")
	end
	local opened = strike.users[player]
	if opened and os.clock() - opened <= 8 then
		award(player, "QuickDraw")
	end
end

-- SHOWING IT --------------------------------------------------------------------

local function patchesOf(save: SaveStore.Save): { number }
	local patches = {}
	for index, job in Service.Jobs do
		patches[index] = Service.patchFor(job, save.jobs[job.id] or 0)
	end
	return patches
end

-- Crew.luau calls this for each new set of clothes, before they are put on.
function Ranks.dress(character: Model, gear: Model, isSuit: boolean)
	local player = Players:GetPlayerFromCharacter(character)
	local own = player and ownOf(player)
	if own and not isSuit then
		local save = SaveStore.total(own)
		Insignia.dress(character, gear, Service.rankFor(save.xp), patchesOf(save))
	end
end

local worn: { [Player]: string } = {}
local function redress(player: Player, save: SaveStore.Save)
	local looks = `{Service.rankFor(save.xp)} {table.concat(patchesOf(save), " ")}`
	if worn[player] == looks then
		return
	end
	worn[player] = looks
	local character = player.Character
	local gear = character and character:FindFirstChild("CrewGear")
	if character and gear and gear:IsA("Model") then
		Ranks.dress(character, gear, character:GetAttribute("Suited") == true)
	end
end

type OrderLine = { text: string, count: number, need: number }
local function orderLine(order: Service.Order, done: { [string]: number }): OrderLine
	return { text = order.text, count = math.min(order.need, math.floor(done[order.id] or 0)), need = order.need }
end

local function shareCrew()
	local current = round
	if not current then
		return
	end
	local daily = today()
	local hold, fast, streak, threat = { value = 0, name = "" }, { value = 0, name = "" }, { value = 0, name = "" }, { value = 0, name = "" }
	for _, player in Players:GetPlayers() do
		local own = ownOf(player)
		if own then
			local best = SaveStore.total(own).best
			local name = player.DisplayName
			if best.hold > hold.value then
				hold = { value = best.hold, name = name }
			end
			if best.fast > 0 and (fast.value == 0 or best.fast < fast.value) then
				fast = { value = best.fast, name = name }
			end
			if best.streak > streak.value then
				streak = { value = best.streak, name = name }
			end
			if best.threat > threat.value then
				threat = { value = best.threat, name = name }
			end
		end
	end
	-- Shown as the DEFCON number, where lower is harder.
	if threat.value > 0 then
		threat.value = Threat.Count + 1 - threat.value
	end
	local orders = {}
	for index, order in daily.orders do
		orders[index] = orderLine(order, crew.daily)
	end
	current:SetAttribute("Threat", Threat.get().level)
	current:SetAttribute("CrewRecord", HttpService:JSONEncode({
		hold = hold,
		fast = fast,
		streak = streak,
		threat = threat,
		twist = daily.twist,
		orders = orders,
		weekly = orderLine(daily.weekly, crew.weekly),
	}))
end

local function publish(player: Player)
	local own = ownOf(player)
	if not own then
		return
	end
	local save = SaveStore.total(own)
	local rank = Service.rankFor(save.xp)
	local info = Service.Ranks[rank]
	player:SetAttribute("Rank", rank)
	player:SetAttribute("RankName", info.name)
	player:SetAttribute("RankShort", info.short)
	player:SetAttribute("RankTitle", Service.lookFor(rank).title or "")
	player:SetAttribute("Xp", math.floor(save.xp))
	player:SetAttribute("NextXp", Service.Needs[rank + 1] or 0)
	player:SetAttribute("Streak", save.streak)
	player:SetAttribute("GamesPlayed", save.games)
	local jobs = {}
	for index, job in Service.Jobs do
		local amount = save.jobs[job.id] or 0
		local step = Service.patchFor(job, amount)
		jobs[index] = { name = job.name, count = math.floor(amount), need = job.steps[step + 1] or 0, step = step }
	end
	local medals = {}
	for index, medal in Service.Medals do
		local isEarned = save.medals[medal.id] == true
		-- The client is never told the name of a secret one.
		local isHidden = medal.isSecret and not isEarned
		medals[index] = {
			name = if isHidden then "CLASSIFIED" else medal.name,
			line = if isHidden then "" else medal.line,
			got = isEarned,
		}
	end
	player:SetAttribute("Service", HttpService:JSONEncode({
		low = Service.Needs[rank],
		wins = save.wins,
		jobs = jobs,
		medals = medals,
	}))
	redress(player, save)
end

-- PAYING OUT ----------------------------------------------------------------------

type Line = { name: string, xp: number }

-- Pays for orders the crew has finished. Everyone who was here is paid once.
local function payOrders(own: Own): number
	local daily = today()
	local save = SaveStore.total(own)
	local gain = SaveStore.gain(own)
	local paidDay = if save.daily.number == daily.day then table.clone(save.daily.paid) else {}
	local paidWeek = if save.weekly.number == daily.week then table.clone(save.weekly.paid) else {}
	local xp, done = 0, 0
	for _, order in daily.orders do
		if (crew.daily[order.id] or 0) >= order.need then
			done += 1
			if not paidDay[order.id] then
				paidDay[order.id] = true
				xp += Service.DailyXp
			end
		end
	end
	if (crew.weekly[daily.weekly.id] or 0) >= daily.weekly.need and not paidWeek[daily.weekly.id] then
		paidWeek[daily.weekly.id] = true
		xp += Service.WeeklyXp
	end
	gain.daily = { number = daily.day, count = table.clone(crew.daily), paid = paidDay }
	gain.weekly = { number = daily.week, count = table.clone(crew.weekly), paid = paidWeek }
	gain.xp += xp
	if done == #daily.orders then
		local player = Players:GetPlayerByUserId(own.userId)
		if player then
			award(player, "StandingOrders")
		end
	end
	return xp
end

-- One step of the bar for each rank passed on the way.
local function climb(from: number, to: number): { { [string]: any } }
	local steps = {}
	for rank = Service.rankFor(from), Service.rankFor(to) do
		local low = Service.Needs[rank]
		local high = Service.Needs[rank + 1] or low
		table.insert(steps, {
			name = Service.Ranks[rank].name,
			unlock = Service.Ranks[rank].unlock or "",
			low = low,
			high = high,
			from = math.max(from, low),
			to = if high > low then math.min(to, high) else to,
		})
	end
	return steps
end

-- Adds it all up for one player and sends the card.
local function pay(player: Player, before: number, lines: { Line })
	local own = ownOf(player)
	if not own then
		return
	end
	local gain = SaveStore.gain(own)
	for _, line in lines do
		gain.xp += line.xp
	end
	if not own.isLoaded then
		return -- it is added on once the save arrives
	end
	local orders = payOrders(own)
	if orders > 0 then
		table.insert(lines, { name = "ORDERS", xp = orders })
	end
	local earned = {}
	for _, id in news[player] or {} do
		for _, medal in Service.Medals do
			if medal.id == id then
				table.insert(earned, medal.name)
			end
		end
	end
	news[player] = nil
	if #earned > 0 then
		table.insert(lines, { name = "MEDALS", xp = #earned * MEDAL_XP })
	end
	local daily = today()
	local list = {}
	for index, order in daily.orders do
		list[index] = orderLine(order, crew.daily)
	end
	list[#list + 1] = orderLine(daily.weekly, crew.weekly)
	local after = math.floor(SaveStore.total(own).xp)
	cardNumber += 1
	player:SetAttribute("XpCard", HttpService:JSONEncode({
		number = cardNumber,
		gained = after - before,
		steps = climb(before, after),
		lines = lines,
		medals = earned,
		orders = list,
	}))
	publish(player)
end

-- Medals earned in the middle of a round are already in the total. The card
-- should start from before them.
local function xpBefore(player: Player): number
	local own = ownOf(player)
	if not own then
		return 0
	end
	return math.floor(SaveStore.total(own).xp) - #(news[player] or {}) * MEDAL_XP
end

local function shareOfCrew(kind: string, least: number): number
	local number = 0
	for player in here do
		if did(player, kind) >= least then
			number += 1
		end
	end
	return number
end

-- A round is over. `kind` is what it was.
local function finish(kind: string, isWin: boolean)
	local tier = Threat.get()
	local length = Workspace:GetServerTimeNow() - roundAt
	local integrity = (attribute("Integrity") or 100) :: number
	local isDefence = kind == "Assault" or kind == "Case"
	local people, idle = 0, 0
	for player in here do
		people += 1
		if not tally[player] then
			idle += 1
		end
	end
	if isWin and kind == "Assault" then
		count("Hold", 1)
	elseif isWin and kind == "Case" then
		count("Case", 1)
	end
	local isShoulder, isPotato = shareOfCrew("Brace", 1) >= 3, shareOfCrew("Cell", 0.5) >= 3
	for player in here do
		local own = ownOf(player)
		if not own then
			continue
		end
		served[player] = true
		local before = xpBefore(player)
		local deeds = tally[player] or {}
		local deedXp = 0
		for name, amount in deeds do
			deedXp += math.min(DEED_CAP, amount * (DEEDS[name] or 0))
		end
		local lines: { Line } = { { name = "DUTY", xp = math.round(DUTY_XP * tier.xp) } }
		if deedXp >= 1 then
			table.insert(lines, { name = "DEEDS", xp = math.round(deedXp * tier.xp) })
		end
		if isWin then
			table.insert(lines, { name = "WIN", xp = math.round((ROUND_XP[kind] or 60) * tier.xp) })
		end

		local save = SaveStore.total(own)
		local gain = SaveStore.gain(own)
		local patches = 0
		local function work(job: Service.Job, amount: number)
			if amount > 0 then
				local old = save.jobs[job.id] or 0
				gain.jobs[job.id] = (gain.jobs[job.id] or 0) + amount
				patches += Service.patchFor(job, old + amount) - Service.patchFor(job, old)
			end
		end
		for _, job in Service.Jobs do
			local amount = 0
			for _, name in WORK[job.id] or {} do
				amount += deeds[name] or 0
			end
			if job.id == "Consoles" then
				amount = math.max(0, (deeds.Alarm or 0) - (deeds.NotConsole or 0))
			end
			work(job, amount)
		end
		if patches > 0 then
			table.insert(lines, { name = "PATCH", xp = patches * PATCH_XP })
		end

		if kind == "Assault" then
			gain.best.hold = math.max(gain.best.hold, math.floor(length))
			if isWin then
				award(player, "FirstWatch")
				if integrity >= 95 then
					award(player, "Untouched")
				elseif integrity <= 10 then
					award(player, "ByAThread")
				end
				if people >= 3 and idle == 0 then
					award(player, "AllHands")
				end
			end
		elseif kind == "Case" and isWin and attribute("WrongBlocks") == 0 then
			award(player, "ColdCase")
		elseif kind == "Satellite" and isWin then
			award(player, "HighGround")
		elseif kind == "Launch" and not isWin then
			award(player, "MissedTheBus")
		end
		if (deeds.Alarm or 0) >= 8 then
			award(player, "Switchboard")
		end
		if (deeds.Burnt or 0) >= 3 then
			award(player, "Butterfingers")
		end
		if isShoulder and did(player, "Brace") >= 1 then
			award(player, "Shoulder")
		end
		if isPotato and did(player, "Cell") >= 0.5 then
			award(player, "HotPotato")
		end
		if isDefence and isWin and not tally[player] and people > 1 then
			award(player, "MoralSupport")
		end
		pay(player, before, lines)
	end
	shareCrew()
end

-- A whole game is over, and this is how it ended (Story.luau).
function Ranks.ending(id: string, isWin: boolean)
	local tier, step = Threat.get(), Threat.step()
	local length = Workspace:GetServerTimeNow() - gameAt
	local isClean = isWin and attribute("Losses") == 0
	if isWin then
		count("Game", 1)
	end
	for player in served do
		local own = ownOf(player)
		if not own or not player.Parent then
			continue
		end
		local before = xpBefore(player)
		local gain = SaveStore.gain(own)
		gain.games += 1
		gain.endings[id] = true
		local lines: { Line } = {}
		if isWin then
			gain.wins += 1
			gain.streak += 1
			gain.best.threat = math.max(gain.best.threat, step)
			local seconds = math.floor(length)
			if gameAt > 0 and seconds > 0 then
				gain.best.fast = if gain.best.fast == 0 then seconds else math.min(gain.best.fast, seconds)
			end
			table.insert(lines, { name = "GAME WON", xp = math.round(GAME_XP * tier.xp) })
			local streak = SaveStore.total(own).streak
			if streak > 1 then
				table.insert(lines, { name = `STREAK {streak}`, xp = math.min(streak - 1, STREAK_CAP) * STREAK_XP })
			end
			if isClean then
				award(player, "CleanSheet")
			end
			if tier.level == 1 then
				award(player, "DeepEnd")
			end
		else
			gain.streak = 0
			gain.lost = true
			table.insert(lines, { name = "GAME OVER", xp = math.round(LOSS_XP * tier.xp) })
		end
		if id == "Trapped" or id == "Blackout" or id == "LetYouWin" then
			award(player, id)
		end
		local seen = 0
		for _ in SaveStore.total(own).endings do
			seen += 1
		end
		if seen >= Service.Endings then
			award(player, "AllEndings")
		end
		-- The story counts them for this server only. This count is saved.
		player:SetAttribute("EndingsFound", math.max(seen, (player:GetAttribute("EndingsFound") or 0) :: number))
		pay(player, before, lines)
	end
	table.clear(served)
	gameAt = 0
	shareCrew()
end

-- HOW HARD --------------------------------------------------------------------------

-- The hardest step this player has opened. 1 until their save is here.
function Ranks.open(player: Player): number
	local own = ownOf(player)
	return if own and own.isLoaded then math.clamp(SaveStore.total(own).best.threat + 1, 1, Threat.Count) else 1
end

function Ranks.setThreat(step: number)
	Threat.set(step)
	shareCrew()
end

function Ranks.threat(): Threat.Tier
	return Threat.get()
end

-- Waits while the crew picks. The furthest anyone here has been opens the way
-- for everybody. Gives back at once if there is nothing to pick yet.
function Ranks.chooseThreat(room: Instance, seconds: number)
	-- The first to join may still be waiting for their save.
	local giveUp = os.clock() + LOAD_SECONDS
	local isWaiting = true
	while isWaiting and os.clock() < giveUp do
		isWaiting = false
		for _, player in Players:GetPlayers() do
			local own = ownOf(player)
			isWaiting = isWaiting or (own ~= nil and not own.isLoaded)
		end
		if isWaiting then
			task.wait(0.2)
		end
	end
	local beaten = 0
	for _, player in Players:GetPlayers() do
		local own = ownOf(player)
		if own then
			beaten = math.max(beaten, SaveStore.total(own).best.threat)
		end
	end
	Threat.offer(room, beaten + 1, seconds)
	shareCrew()
end

-- FOLLOWING THE ROUND ------------------------------------------------------------

local function onState()
	local state = attribute("State")
	if state == "Result" then
		local kind = roundKind
		roundKind = nil
		if kind then
			finish(kind, attribute("Outcome") == "Win")
		end
	elseif type(state) ~= "string" or IDLE[state] then
		roundKind = nil
	elseif not roundKind then
		roundKind = if CASE[state] then "Case" else state
		roundAt = Workspace:GetServerTimeNow()
		if gameAt == 0 then
			gameAt = roundAt
		end
		table.clear(tally)
		table.clear(here)
		for _, player in Players:GetPlayers() do
			here[player] = true
		end
	else
		-- One long part can lead straight into the next: the launch, then orbit.
		roundKind = if CASE[state] then "Case" else state
	end
end

local changed = Instance.new("BindableEvent")
Ranks.Changed = changed.Event

local function onLoad(own: Own)
	local daily = today()
	-- The crew carries on from where any of them had got to.
	local save = SaveStore.total(own)
	if save.daily.number == daily.day then
		for id, amount in save.daily.count do
			crew.daily[id] = math.max(crew.daily[id] or 0, amount)
		end
	end
	if save.weekly.number == daily.week then
		for id, amount in save.weekly.count do
			crew.weekly[id] = math.max(crew.weekly[id] or 0, amount)
		end
	end
	local player = Players:GetPlayerByUserId(own.userId)
	if player then
		publish(player)
	end
	shareCrew()
	changed:Fire()
end

local function join(player: Player)
	SaveStore.join(player.UserId, onLoad)
	publish(player)
	player:GetAttributeChangedSignal("BurntUntil"):Connect(function()
		note(player, "Burnt", 1)
	end)
end

function Ranks.start(newRound: Instance, room: Instance)
	if round then
		return
	end
	round = newRound
	RecordBoard.build(room)
	SaveStore.start()
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		join(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		here[player] = nil
		served[player] = nil
		tally[player] = nil
		news[player] = nil
		worn[player] = nil
		SaveStore.leave(player.UserId)
		shareCrew()
	end)
	newRound:GetAttributeChangedSignal("State"):Connect(onState)
	newRound:GetAttributeChangedSignal("OrderResult"):Connect(function()
		local result = attribute("OrderResult")
		local medal = if result == "Fooled" then "YesSir" elseif result == "CutFriend" then "WrongNumber" else nil
		if medal then
			for _, player in Players:GetPlayers() do
				award(player, medal)
			end
		end
	end)
	shareCrew()
	-- The orders change at midnight, whether or not anyone is playing.
	task.spawn(function()
		local day = today().day
		while true do
			task.wait(30)
			if today().day ~= day then
				day = today().day
				shareCrew()
			end
		end
	end)
end

return Ranks
