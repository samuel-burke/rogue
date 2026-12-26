--!strict
-- A whole game, over and over (shared/Campaign.luau has the rules):
--
--   the opening film, command's briefing and one easy console
--   hunting days (Hunt.luau) until three are won or two are lost. Between two of
--   them: the film of the night, a rest with a reward for a win, and the morning
--   three won: the rocket has all its parts, and it is the last night (LastNight.luau)
--   an ending (Story.luau), and the card with who wants to go again (Lobby.luau)
--
-- Game.build(parts)   once, before the round folder is shared
-- Game.loop()         never comes back
--
-- In Studio, on Workspace: HuntKind = "First", "Silence", "Runner" or "Siege" is what
-- the next day will be, HuntNight = true goes straight to the last night, and
-- HuntSkip = "Win" or "Lose" ends a day at once ("Copy", "Switch", "Gone" or "Base"
-- the last night).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Campaign = require(ReplicatedStorage.Shared.Campaign)
local Config = require(ReplicatedStorage.Shared.Config)
local Days = require(ReplicatedStorage.Shared.Days)
local HuntDay = require(ReplicatedStorage.Shared.HuntDay)
local Nerve = require(ReplicatedStorage.Shared.Nerve)
local Break = require(script.Parent.Break)
local Credits = require(script.Parent.Credits)
local Crisis = require(script.Parent.Crisis)
local DayFilms = require(script.Parent.DayFilms)
local Doors = require(script.Parent.Doors)
local EonMind = require(script.Parent.EonMind)
local Hunt = require(script.Parent.Hunt)
local Items = require(script.Parent.Items)
local LastNight = require(script.Parent.LastNight)
local Lobby = require(script.Parent.Lobby)
local Opening = require(script.Parent.Opening)
local Ranks = require(script.Parent.Ranks)
local RocketParts = require(script.Parent.RocketParts)
local Story = require(script.Parent.Story)
local Upgrades = require(script.Parent.Upgrades)

-- What the round needs of the place it is played in (init.server.luau).
export type Parts = {
	round: Instance,
	room: Instance,
	count: () -> number, -- players who are here, with a body
	lineUp: () -> (), -- the crew in a row, for the picture at the end of a win
	openServerRoom: () -> (),
	reset: () -> (), -- everything and everybody back where a game begins
	waitForShip: (seconds: number) -> (), -- until the rocket is down
}

-- From this stage of the takeover on, EON holds the doors.
local DENIED_FROM = 3
local SHIP_SECONDS = 45
local LINE_AFTER = 8 -- so that two things EON says never lie over each other

local EON_LINES = {
	"You blocked the front door. I was already inside.",
	"You are reading my work. Do you like it?",
	"Take your time. I have plenty of yours.",
	"One of those is mine. Are you sure which?",
	"Your lights are only on because I allow it.",
}
-- How the last night went, under the picture of it.
local NIGHTS: { [string]: string } = {
	Copy = "The last copy is dark.",
	Switch = "Everything is off. EON too.",
	Gone = "The base held. One copy got away.",
	Base = "Nothing is left of the base.",
	Launched = "The missiles are gone. Other ones are on their way here.",
}

local Game = {}
local parts: Parts
local random = Random.new()
local best: { seconds: number, grade: string }? = nil -- in this server

local function share(values: { [string]: any })
	for name, value in values do
		local new = if type(value) == "table" then HttpService:JSONEncode(value) else value
		if parts.round:GetAttribute(name) ~= new then
			parts.round:SetAttribute(name, new)
		end
	end
end

local function clearRound(base: number)
	share({
		EndsAt = 0,
		Station = "",
		Integrity = base,
		Phase = 0,
		Twist = "",
		Solution = "",
		Outcome = "",
		Blackout = 0,
		EonLine = "",
	})
end

local function studio(name: string): any
	if not RunService:IsStudio() then
		return nil
	end
	local value = Workspace:GetAttribute(name)
	if value ~= nil then
		Workspace:SetAttribute(name, nil)
	end
	return value
end

local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, math.floor(seconds % 60))
end

-- The picture and the cards at the end of a day or of the last night.
local function showResult(isWin: boolean, words: string, station: string)
	share({ Solution = words, Outcome = if isWin then "Win" else "Lose", Station = station })
	if isWin and station == "BASE" then
		parts.lineUp()
	end
	share({ Credits = Credits.share() })
	share({ State = "Result" })
	task.wait(Config.ResultSeconds)
	share({ Credits = "[]" })
end

-- One day. Gives back how it went.
-- `isTraced`: the first attack was stopped, so there is something to go by already.
local function playDay(game_: Campaign.Game, isTraced: boolean): Hunt.Result
	local tier = Ranks.threat()
	local crew = math.max(1, parts.count())
	local names = Campaign.NAMES[game_.kind]
	Credits.reset()
	clearRound(Campaign.base(game_, crew))
	share({ Twist = { name = names.name, line = names.line }, Day = game_.day })
	local result = Hunt.run(parts.count, {
		kind = game_.kind,
		number = game_.day,
		held = game_.held,
		base = Campaign.base(game_, crew),
		gap = tier.gap,
		harm = tier.damage,
		been = game_.been,
		mind = game_.mind,
		nerve = game_.nerve,
		isTraced = isTraced,
	})
	Campaign.finish(game_, result.isWin, result.base, result.held, result.stats.fooled, crew, result.stats.caught)
	game_.isLaunched = result.isLaunched
	-- First, so that nothing of it comes in the middle of the picture.
	share({ Wins = game_.wins, Losses = game_.losses, Mood = game_.mood })
	if game_.stage >= DENIED_FROM then
		Doors.setDenied(true)
	end
	if result.isWin then
		RocketParts.set(game_.wins)
	end
	Hunt.clear()
	showResult(
		result.isWin,
		if result.isWin
			then `EON unplugged in {clock(result.seconds)}, grade {result.grade}.`
			elseif result.isLaunched then "The missiles are gone. Other ones are on their way here."
			elseif result.base <= 0 then "The base went down before EON did."
			else `{#HuntDay.PLUGS - result.left} of {#HuntDay.PLUGS} plugs were out when it got dark.`,
		"BASE"
	)
	share({ State = "Quiet" })
	return result
end

-- Between two days.
local function rest(game_: Campaign.Game, wasWin: boolean)
	clearRound(Campaign.base(game_, math.max(1, parts.count())))
	DayFilms.night()
	-- What EON has got to: the dark at the edges, and the line it says about it.
	share({ TakeoverStage = game_.stage })
	local spare = EON_LINES[random:NextInteger(1, #EON_LINES)]
	local facts = {
		if wasWin then "They found you today, and pulled your plugs." else "You kept them away from you all day.",
		if #game_.held > 0 then "Part of their base is yours." else "Their base is still whole.",
	}
	-- Shared once, when it is ready. Every new line costs a spoken one.
	task.spawn(function()
		local line, isLive = EonMind.line(random, facts, spare)
		task.wait(LINE_AFTER)
		if (parts.round:GetAttribute("Break") or "") == "" then
			return -- too late: the next day has begun
		end
		share({ EonLive = isLive })
		share({ EonLine = line })
	end)
	Break.run({
		number = game_.day,
		isWin = wasWin,
		wins = game_.wins,
		losses = game_.losses,
		need = Days.WINS_NEEDED,
		allowed = Days.LOSSES_ALLOWED,
	}, if wasWin then Config.BreakSeconds / 2 else Config.BreakSeconds, if wasWin
		then function()
			Upgrades.offer(parts.room, Config.OfferSeconds)
		end
		else nil)
end

local function driveHolder(): string?
	for _, player in Players:GetPlayers() do
		if Items.has(player, "BlankDrive") then
			return player.DisplayName
		end
	end
	return nil
end

local here = random:NextInteger(0, 2) -- games on this server: one that is not finished counts too

-- One game from beginning to end. True if it was won.
local function play(): boolean
	local round = parts.round
	local streaks = {}
	local played = 0
	here += 1
	for _, player in Players:GetPlayers() do
		-- Ranks.luau. Somebody whose save is not there yet counts as new.
		table.insert(streaks, (player:GetAttribute("Streak") or 0) :: number)
		played = math.max(played, (player:GetAttribute("GamesPlayed") or 0) :: number)
	end
	local game_ = Campaign.new(random, Nerve.known(streaks), played + here)
	local story = Story.new(random)
	local began = Workspace:GetServerTimeNow()
	local totals = { alarms = 0, quick = 0, lies = 0, fooled = 0, coresLost = 0, calls = 0, right = 0 } :: { [string]: number }
	DayFilms.newGame()
	Upgrades.reset()
	Crisis.heal()
	RocketParts.set(0)
	-- The map of the hunt is on the wall and the code book on the table from now on, so the
	-- first day is no other game than its opening.
	share({ Wins = 0, Losses = 0, Mood = 0, TakeoverStage = 0, GameEnd = "", OnShift = true })
	local isTraced = false

	local isNight = studio("HuntNight") == true
	if not isNight then
		Story.play(round, story.opening)
		if Workspace:GetAttribute("HuntKind") == nil then
			isTraced = Opening.run(round)
		end
	end
	while not isNight do
		Campaign.nextDay(game_, studio("HuntKind"))
		local result = playDay(game_, isTraced)
		isTraced = false
		for name in totals do
			totals[name] += result.stats[name] or 0
		end
		DayFilms.finish({
			isWin = result.isWin,
			wins = game_.wins,
			losses = game_.losses,
			stage = game_.stage,
			dead = game_.held,
		})
		if Campaign.isLost(game_) then
			break
		end
		-- Before the last night too: a reward, and a moment to sit down.
		rest(game_, result.isWin)
		if Campaign.isReady(game_) then
			break
		end
		-- "DAY 3". Everybody was ready, so it may end as soon as they skip it.
		DayFilms.morning()
	end

	share({ OnShift = false })
	local facts: Story.Facts = { result = "Lost", holder = nil, losses = game_.losses, fooled = game_.fooled, isLaunched = game_.isLaunched }
	if not Campaign.isLost(game_) then
		local tier = Ranks.threat()
		local base = Campaign.base(game_, math.max(1, parts.count()))
		clearRound(base)
		RocketParts.set(#Campaign.PARTS)
		Credits.reset()
		local night = LastNight.run(parts.count, { held = game_.held, base = base, gap = tier.gap, harm = tier.damage, nerve = game_.nerve }, parts.openServerRoom)
		for name in totals do
			totals[name] += night.stats[name] or 0
		end
		facts.result = night.result
		facts.holder = driveHolder()
		showResult(night.result ~= "Base" and night.result ~= "Launched", NIGHTS[night.result], "CORE")
		if night.wasManned then
			parts.waitForShip(SHIP_SECONDS)
		end
	end

	clearRound(100)
	share({ State = "Quiet" })
	DayFilms.stop()
	local ending = story.ending(facts)
	for _, player in Players:GetPlayers() do
		player:SetAttribute("EndingsFound", Story.unlock(player.UserId, ending.id))
	end
	Ranks.ending(ending.id, ending.isWin)
	Story.play(round, ending)

	local seconds = Workspace:GetServerTimeNow() - began
	local before = best
	if ending.isWin and (not before or seconds < before.seconds) then
		best = { seconds = seconds, grade = "" }
	end
	share({
		GameEnd = {
			title = ending.title,
			isWin = ending.isWin,
			days = game_.day,
			won = game_.wins,
			seconds = math.floor(seconds),
			best = if before then math.floor(before.seconds) else nil,
			stats = totals,
		},
	})
	return ending.isWin
end

function Game.loop()
	while true do
		clearRound(100)
		share({ State = "Quiet", EonLive = false })
		while parts.count() == 0 do
			task.wait(0.5)
		end
		-- Chosen on the menu, unless there was none.
		if Lobby.mode == "Skip" then
			Ranks.chooseThreat(parts.room, Config.OfferSeconds)
		end
		local isWin = play()
		Upgrades.reset()
		Crisis.heal()
		share({ Wins = 0, Losses = 0, Mood = 0, TakeoverStage = 0, LastGame = if isWin then "Won" else "Lost" })
		parts.reset()
		RocketParts.set(0)
		clearRound(100)
		share({ State = "Quiet" })
		Lobby.over(if isWin then "Won" else "Lost")
		share({ GameEnd = "" })
	end
end

function Game.build(new: Parts)
	parts = new
	clearRound(100)
	share({
		State = "Quiet",
		Wins = 0,
		Losses = 0,
		Mood = 0,
		TakeoverStage = 0,
		LastGame = "",
		GameEnd = "",
		Credits = "[]",
		EonLive = false,
		OnShift = false,
	})
end

return Game
