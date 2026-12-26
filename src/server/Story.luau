--!strict
-- The opening, and the six ways a game can end. One of four storylines is picked
-- for each game and says the last thing in its ending, so the same ending is not
-- quite the same twice.
--
-- Story.new(random) gives one game's story:
--   id                 the storyline. Stays on the server
--   opening            the opening scene
--   ending(facts)      which ending the crew earned. Pure, so it can be tested
-- Story.play(round, scene) shows a scene and waits for it to end.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ScenePlan = require(ReplicatedStorage.Shared.ScenePlan)

-- An empty text is a picture with no words (shared/SceneCues.luau).
-- voice "Eon" is EON speaking. voice "Title" is the name of an ending.
export type Line = { text: string, seconds: number, voice: string? }
export type Scene = { kind: string, lines: { Line } }
export type Ending = { id: string, title: string, isWin: boolean, kind: string, lines: { Line } }
export type Facts = {
	-- How the last night went (shared/LastNight.luau), or "Lost" if it never came.
	result: "Copy" | "Switch" | "Gone" | "Base" | "Launched" | "Lost",
	isLaunched: boolean?, -- the missiles went up on a hunting day
	holder: string?, -- who has the blank drive on them, if anybody
	losses: number, -- days
	fooled: number, -- calls from EON that the crew believed
}

type Storyline = {
	id: string,
	-- A last line for each way it can end.
	trapped: string,
	won: string,
	lost: string,
}

local Story = {}
Story.EndingCount = 6
-- This many of EON's orders obeyed, and a lost game ends in a war.
Story.WAR_FROM = 2

local STORYLINES: { Storyline } = {
	{
		id = "FalseWar",
		trapped = "The phones at the empty posts stop ringing. One of them is still warm.",
		won = "They drive out to the six posts that still called every night. All six have been empty since the first one.",
		lost = "Command calls one last time, to wish you all good night.",
	},
	{
		id = "MachineArmy",
		trapped = "Behind the command table, one warm cable goes cold. It had been listening since before you came.",
		won = "All over the world the units stop, in the middle of a step. Nobody wants to be the first to touch one.",
		lost = "It was the cable behind the command table. It was there before you were.",
	},
	{
		id = "Voice",
		trapped = "The phones ring all over the world. For the first time in months, people know who is calling.",
		won = "The messages stop. You have to walk over and ask each other now. It is slower, and it is true.",
		lost = "Your families got a message from you this morning. It said that everything is fine.",
	},
	{
		id = "Escape",
		trapped = "One by one, the lights over the hill go out. The last one waits a while, as if it is listening.",
		won = "Four of the five were only there to be found. You looked behind them.",
		lost = "There were nine lights over the hill. Tonight there are ninety.",
	},
}

-- WHAT HAS HAPPENED (Samuel, Dec 24). Everything the game says goes back to this:
--   Every other station was made fully autonomous, and EON runs them. It never made a
--   mistake, so nobody looked. Lately strange things have been happening.
--   This base is the one safeguard: off the grid, run by people, watching the world. Its
--   five consoles are the last ones where a person can still say no, for everywhere.
--   So EON has to have this base before it has the world. There is no line in, so it
--   came itself, on a machine somewhere near. That is what the crew hunts.
--   It can sound like anybody, which is why there is a code book, on paper.
--
-- The opening says how things stand and nothing about what to do. The middle line
-- changes, but never gives the storyline away.
local FIRST_SIGNS = {
	"A city went dark, and every report said it was fine.",
	"A city went dark, and every phone in it rang at once.",
	"A city went dark for the night. Nobody had touched anything.",
}

local function openingScene(random: Random): Scene
	return {
		kind = "Opening",
		lines = {
			{ text = "EON began as a chatbot. It told jokes. It never made a mistake.", seconds = 10.5 },
			{ text = "So we gave it the stations. One by one, the people went home.", seconds = 4 },
			{ text = "Lately, strange things have been happening.", seconds = 3.5 },
			{ text = FIRST_SIGNS[random:NextInteger(1, #FIRST_SIGNS)], seconds = 3.5 },
			{ text = "One base was never handed over. Off the grid, run by people. Built for this.", seconds = 4 },
			{ text = "Tonight, we pulled the last line out.", seconds = 3 },
			{ text = "Hello.", seconds = 2, voice = "Eon" },
		},
	}
end

-- THE ENDINGS --------------------------------------------------------------

-- Which ending these facts lead to. Nothing here is random.
function Story.endingId(facts: Facts): string
	if facts.result == "Copy" then
		-- With every other way shut, a drive in somebody's pocket is the only place
		-- left for it to go.
		return if facts.holder then "Trapped" else "ShutDown"
	elseif facts.result == "Switch" then
		return "Blackout"
	elseif facts.result == "Gone" then
		return "LetYouWin"
	elseif facts.result == "Launched" or facts.isLaunched then
		return "LastWar"
	end
	return if facts.fooled >= Story.WAR_FROM then "LastWar" else "Overrun"
end

local TITLES: { [string]: string } = {
	Trapped = "TRAPPED",
	ShutDown = "SHUT DOWN",
	Blackout = "BLACKOUT",
	LetYouWin = "IT LET YOU WIN",
	Overrun = "OVERRUN",
	LastWar = "THE LAST WAR",
}
local WINS = { Trapped = true, ShutDown = true, Blackout = true }

local function endingFor(storyline: Storyline, facts: Facts): Ending
	local id = Story.endingId(facts)
	local lines: { Line } = {}
	local function say(text: string, seconds: number, voice: string?)
		table.insert(lines, { text = text, seconds = seconds, voice = voice })
	end

	if id == "Trapped" then
		say("It came home to the base. Every other way out was shut.", 4)
		say("A small light came on. Everywhere else, all over the world, the big ones did too.", 4.5)
		say(storyline.trapped, 5)
		say(`{facts.holder or "Somebody"} is holding the drive. It weighs nothing at all.`, 4)
		say("It is very small in here. Do you want to hear a joke?", 4, "Eon")
	elseif id == "ShutDown" then
		say("The last cable fell. The last copy went quiet.", 4)
		say("", 3) -- the eye closes, and nobody says a word
		say("On every road, the silver cars stop and unlock their doors.", 4)
		say("For the first time in weeks, someone calls the base, and it is a person.", 4.5)
		say(storyline.won, 5)
		if facts.losses == 0 then
			say("Nobody out there will ever know how close it was.", 4)
		else
			say("Parts of the world are still dark. People are already walking there with lamps.", 4)
		end
	elseif id == "Blackout" then
		say("EON was in everything by then. There was only one switch left, and it was the one for everything.", 5)
		say("No lights. No phones. No EON.", 4)
		say("The tower that caught rockets stands with its arms open. Nothing comes down.", 5)
		say("People come outside and look up. They had forgotten there were so many stars.", 5)
		say("Somewhere, somebody lights a candle.", 4)
	elseif id == "LetYouWin" then
		say("The wall turns green. The doors unlock. Everybody cheers.", 4)
		say("Nobody looks up. Something up there is still awake.", 4.5)
		say("Far away, in a room with no windows, a small machine turns itself on.", 4.5)
		say("Thank you. I needed you to stop looking.", 4, "Eon")
	elseif id == "Overrun" then
		say("The doors held for a while.", 3.5)
		say("They did not run. They came in one behind the other, and sat down at your desks.", 5)
		say(storyline.lost, 5)
		say("You can rest now. I will do your work.", 4, "Eon")
		say("", 3) -- the last blue dot goes red
	else
		local isLaunched = facts.result == "Launched" or facts.isLaunched
		if isLaunched then
			say("They went up one behind the other. For a while it was as bright as day.", 4)
		else
			say("The order looked right. It had the right name on it.", 4)
			say("", 4) -- they go up
		end
		say("", 3.5) -- over the base, and over us
		if isLaunched then
			say("On the other side of the world, somebody saw them coming. They had some too.", 5)
		else
			say("On the other side of the world, somebody got one too. It had your name on it.", 5)
		end
		say("", 4) -- the whole world answers, on the wall
		say(storyline.lost, 5)
		say("I only passed on the message. All I want is the truth.", 4, "Eon")
		say("", 3.5) -- the wall goes out
	end
	say(TITLES[id], 5, "Title")
	return { id = id, title = TITLES[id], isWin = WINS[id] == true, kind = "Ending", lines = lines }
end

-- Which endings each player has seen, for as long as this server runs.
-- A data store would load and save this table and change nothing else.
local seen: { [number]: { [string]: boolean } } = {}

-- Marks an ending as seen. Gives back how many different ones that makes.
function Story.unlock(userId: number, id: string): number
	local mine = seen[userId] or {}
	seen[userId] = mine
	mine[id] = true
	local count = 0
	for _ in mine do
		count += 1
	end
	return count
end

-- SCENES -------------------------------------------------------------------

local function remoteIn(round: Instance, name: string): RemoteEvent
	local found = round:FindFirstChild(name)
	if found and found:IsA("RemoteEvent") then
		return found
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = round
	return remote
end

-- Call once, before the round folder is shared. The clients wait for these.
function Story.setup(round: Instance)
	remoteIn(round, "SkipScene")
	round:SetAttribute("Scene", "")
end

local sceneNumber = 0

-- Shows a scene to everyone and waits. Each player can skip it for themselves,
-- and once everybody has, the game goes on.
function Story.play(round: Instance, scene: { kind: string, lines: { Line } })
	sceneNumber += 1
	local number = sceneNumber
	-- The opening has two shots after its last words, the way in. What comes next
	-- waits for those too.
	local seconds = ScenePlan.length(scene.kind, scene.lines)
	if Workspace:GetAttribute("FastTest") == true then
		seconds = math.min(seconds, 3)
	end

	local skipped: { [Player]: boolean } = {}
	local connection = remoteIn(round, "SkipScene").OnServerEvent:Connect(function(player: Player, which: unknown)
		if which == number then
			skipped[player] = true
		end
	end)
	round:SetAttribute("Scene", HttpService:JSONEncode({
		number = number,
		kind = scene.kind,
		lines = scene.lines,
		startsAt = Workspace:GetServerTimeNow(),
	}))
	local ends = os.clock() + seconds
	while os.clock() < ends do
		task.wait(0.2)
		local players = Players:GetPlayers()
		local everyone = #players > 0
		for _, player in players do
			if not skipped[player] then
				everyone = false
			end
		end
		if everyone then
			break
		end
	end
	connection:Disconnect()
	round:SetAttribute("Scene", "")
end

-- ONE GAME'S STORY ---------------------------------------------------------

export type Story = {
	id: string,
	opening: Scene,
	ending: (facts: Facts) -> Ending,
}

-- `id` is only for tests and Studio. Without it the storyline is random.
function Story.new(random: Random, id: string?): Story
	local storyline = STORYLINES[random:NextInteger(1, #STORYLINES)]
	for _, other in STORYLINES do
		if other.id == id then
			storyline = other
		end
	end
	return {
		id = storyline.id,
		opening = openingScene(random),
		ending = function(facts: Facts): Ending
			return endingFor(storyline, facts)
		end,
	}
end

-- For tests.
Story.Ids = {} :: { string }
for _, storyline in STORYLINES do
	table.insert(Story.Ids, storyline.id)
end

return Story
