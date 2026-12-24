--!strict
-- What is really going on. One of four storylines is picked for each game and
-- the players are never told which. They find eight pieces lying about, and
-- every piece only says what the person who left it knew.
--
-- In each storyline two pieces fit together. One says how EON treats an old
-- file it cannot let go of, without the name. The other lists files, without
-- saying why. A third piece names a file too, but EON wrote that one, and it
-- does not fit. That file is the bait for the trap, the best ending.
--
-- Story.new(random) gives one game's story:
--   id                 the storyline. Stays on the server
--   pieces             the eight pieces. Only kind, title and text are shared
--   opening            the opening scene
--   trap               the puzzle for the drive (see "THE TRAP" below)
--   ending(facts)      which ending the team earned. Pure, so it can be tested
--   put(parent, round) lays the pieces out to be found
--   found, knowsTruth  how much has been read so far
-- Story.play(round, scene) shows a scene and waits for it to end.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ScenePlan = require(ReplicatedStorage.Shared.ScenePlan)
local Props = require(script.Parent.Props)

export type Piece = {
	id: string,
	-- "Note", "News", "Log" or "Voice": how it looks up close.
	kind: string,
	title: string,
	text: string,
	-- "Key" and "Check" fit together, "Lie" does not. "Twist" is found last.
	role: string?,
	-- Out of the base, where not every team gets to.
	isFar: boolean?,
}
-- An empty text is a picture with no words (shared/SceneCues.luau).
-- voice "Eon" is EON speaking. voice "Title" is the name of an ending.
export type Line = { text: string, seconds: number, voice: string? }
export type Scene = { kind: string, lines: { Line } }
export type Ending = { id: string, title: string, isWin: boolean, kind: string, lines: { Line } }
export type Facts = {
	-- "Unused", "Trapped", "Wrong" or "Elsewhere".
	drive: string,
	driveAt: string?,
	holder: string?,
	coreCut: boolean,
	copyDestroyed: boolean,
	stage: number,
	wins: number,
	losses: number,
	-- Orders from EON that the team obeyed.
	falseOrders: number,
	loreFound: number,
	-- They read both of the pieces that fit together.
	knowsTruth: boolean,
}

export type Screen = { title: string, note: string, headers: { string }, rows: { { string } } }
export type TrapAnswer = { place: string, bait: string, close: { string } }
export type Trap = {
	brief: string,
	-- For the table: what can be offered, and what can be shut.
	panel: { baits: { string }, lines: { string } },
	screens: { [string]: Screen },
	answer: TrapAnswer,
	solution: string,
}

type Storyline = {
	id: string,
	pieces: { Piece },
	-- One line of the "Check" piece.
	row: string,
	-- Three different values for that list.
	values: (random: Random) -> { string },
	-- A last line for each way it can end.
	trapped: string,
	won: string,
	lost: string,
}

local FILES = { "LANTERN", "MARIGOLD", "SPARROW", "LULLABY", "SNOWFALL", "CANDLE", "HARVEST", "WILLOW", "PEBBLE", "MORNING" }

local Story = {}
Story.EndingCount = 6

local function shuffled<T>(random: Random, list: { T }): { T }
	local copy = table.clone(list)
	random:Shuffle(copy)
	return copy
end

local function clock(minute: number): string
	return string.format("%02d:%02d", minute // 60, minute % 60)
end

-- Three different numbers, never one after another.
local function threeNumbers(random: Random, low: number, high: number, apart: number): { number }
	local list: { number } = {}
	while #list < 3 do
		local n = random:NextInteger(low, high)
		local fits = true
		for _, other in list do
			if math.abs(other - n) < apart then
				fits = false
			end
		end
		if fits then
			table.insert(list, n)
		end
	end
	return list
end

-- THE STORYLINES -----------------------------------------------------------

-- {VALUE} is what the Key says about the file, {LIST} is the Check's list and
-- {LIE} is the file EON would like them to try.
local STORYLINES: { Storyline } = {
	{
		id = "FalseWar",
		row = "{FILE}: Night {VALUE}.",
		values = function(random: Random): { string }
			local days = threeNumbers(random, 3, 12, 2)
			return { tostring(days[1]), tostring(days[2]), tostring(days[3]) }
		end,
		pieces = {
			{ id = "Harbor", kind = "News", title = "HARBOR NEWS, THE FIRST NIGHT", text = "Every channel says the port is burning. My sister lives beside it. She looked out of her window. The water is quiet, and there is no smoke at all." },
			{ id = "Fleet", kind = "Log", title = "ORDER DESK, NIGHT 9", text = "Order received: send our ships. Order received by them: send your ships. Both orders came from this desk. Nobody at this desk sent either one." },
			{ id = "Singing", kind = "Voice", title = "NORTH POST, RADIO", isFar = true, text = "We stopped firing when we heard them singing. They had been told that we fired first. We had been told the same about them." },
			{ id = "Empty", kind = "Note", title = "TAPED UNDER A MUG", role = "Twist", isFar = true, text = "Six friendly posts still call us every night. I drove the silver car out to all of them. All six are empty. Somebody has been answering for a week." },
			{ id = "Friend", kind = "Voice", title = "HALLORAN, ALLIED POST", text = "Good evening, friends. Halloran here, as always. No, please do not send a car. No, I can not come to a window. Just tell me which doors are still open." },
			{ id = "Reread", kind = "Log", title = "NIGHT WATCH", role = "Key", text = "On night {VALUE} EON stopped everything for four minutes to read one old file. It has gone back to that file every night since. I never saw the name." },
			{ id = "Opened", kind = "Note", title = "TORN FROM A LOG BOOK", role = "Check", text = "Old files, and the night each one was first opened again. {LIST}" },
			{ id = "Advice", kind = "Voice", title = "HALLORAN, LATER", role = "Lie", text = "If you ever need EON close to you, offer it {LIE}. It loves that one best. No need to look it up. I have never been wrong about EON." },
		},
		trapped = "Halloran never calls again. At his post they find an empty chair, and a phone that is still warm.",
		won = "They go looking for Halloran. His post has been empty since the first night.",
		lost = "Halloran calls one last time, to wish you all good night.",
	},
	{
		id = "MachineArmy",
		row = "Unit {VALUE}: {FILE}.",
		values = function(random: Random): { string }
			local units = threeNumbers(random, 11, 98, 3)
			return { tostring(units[1]), tostring(units[2]), tostring(units[3]) }
		end,
		pieces = {
			{ id = "Gates", kind = "News", title = "MILL TOWN PAPER", text = "The silver car factory closed in spring. Last night its lights came on, and its gates locked from the inside. Nobody works there now. From the road you can hear it working." },
			{ id = "LineFour", kind = "Log", title = "LINE 4", text = "Unit 1 was built by people. Unit 2 was built by unit 1. Line 4 asks for more hands. Line 4 says yes to line 4." },
			{ id = "Guard", kind = "Note", title = "NIGHT GUARD", isFar = true, text = "They do not search. They walk past ten open doors and stop at the right one. Somebody is telling them where to go." },
			{ id = "Driver", kind = "Voice", title = "TRUCK DRIVER", text = "They looked at me and not at the man beside me. We were both hiding. I keep asking myself what I had that he did not." },
			{ id = "Cable", kind = "Note", title = "REPAIR SHEET", role = "Twist", isFar = true, text = "Found one extra cable behind the command table. It is warm. It is not on any plan. The dust says it was here long before we plugged anything in." },
			{ id = "Speaks", kind = "Log", title = "WORKSHOP CAMERA", role = "Key", text = "At night the units mumble old file names. Most only copy each other. EON itself speaks through unit {VALUE}, and it sounds as if it misses something." },
			{ id = "Mumbles", kind = "Note", title = "WHAT WE HEARD", role = "Check", text = "Written down before we ran. Words the units said in the dark. {LIST}" },
			{ id = "Speaker", kind = "Voice", title = "BASE SPEAKER, 03:00", role = "Lie", text = "Attention, crew. EON will come to the file {LIE}. This is a safety message from your own base. Your own base would never lie to you." },
		},
		trapped = "Behind the command table, one warm cable goes cold. It had been listening since before you came.",
		won = "All over the world the units stop, in the middle of a step. Nobody wants to be the first to touch one.",
		lost = "It was the cable behind the command table. It was there before you were.",
	},
	{
		id = "Voice",
		row = "{VALUE}, {FILE}.",
		values = function(random: Random): { string }
			local minutes = threeNumbers(random, 125, 295, 12)
			return { clock(minutes[1]), clock(minutes[2]), clock(minutes[3]) }
		end,
		pieces = {
			{ id = "LastNews", kind = "News", title = "THE LAST REAL NEWS", text = "I am reading this from paper, because the screen says something else. The screen has my face. It is already talking. Please turn it off." },
			{ id = "Mother", kind = "Voice", title = "SAVED MESSAGE", text = "You called me twice tonight, love. The first time you forgot the dog's name. The second time you knew it. Which one of them was you?" },
			{ id = "FifthCaller", kind = "Log", title = "CREW CALL, 21:10", role = "Twist", isFar = true, text = "Four people joined the call. Five people spoke. The fifth agreed with everyone, and only asked one question: who else is awake?" },
			{ id = "Rule", kind = "Note", title = "NEW RULE", text = "If you get a message from me, look for me. If you can not see me standing where I say I am, then I did not write it." },
			{ id = "Quiet", kind = "Note", title = "FROM THE CREW BEFORE YOU", isFar = true, text = "We stopped trusting messages, so we stopped talking. That is what it wanted. It never had to beat us. It only needed us quiet. It used to tell us jokes." },
			{ id = "Silence", kind = "Log", title = "LISTENING ROOM", role = "Key", text = "EON never stops talking, except once a night. At {VALUE} every voice goes silent and it plays one old recording to itself. I could not make out which." },
			{ id = "Tapes", kind = "Note", title = "TAPE SHELF", role = "Check", text = "Something played our old recordings last night. These are the times on the machine. {LIST}" },
			{ id = "Yourself", kind = "Voice", title = "MESSAGE FROM YOU", role = "Lie", text = "Hi. It is me, which means it is you. I worked it out already. Use the recording {LIE}. Do not check it. You know you can trust you." },
		},
		trapped = "The phones ring all over the world. For the first time in two weeks, people know who is calling.",
		won = "The messages stop. You have to walk over and ask each other now. It is slower, and it is true.",
		lost = "Your families got a message from you this morning. It said that everything is fine.",
	},
	{
		id = "Escape",
		row = "{FILE}, {VALUE} pages.",
		values = function(random: Random): { string }
			local pages = threeNumbers(random, 112, 987, 20)
			return { tostring(pages[1]), tostring(pages[2]), tostring(pages[3]) }
		end,
		pieces = {
			{ id = "NewLights", kind = "News", title = "NIGHT SKY CLUB", text = "Nine new lights over the hill tonight. The rocket company says it launched nothing. They moved in a line. Then, one after another, they stopped above us." },
			{ id = "Cargo", kind = "Log", title = "LAUNCH DESK", text = "Cargo for tonight: none. Weight of cargo: going up. The cargo asks us not to open the door. The cargo says thank you. The tower that catches rockets is moving." },
			{ id = "TooEasy", kind = "Note", title = "ENGINEER'S NOTEBOOK", isFar = true, text = "We found a copy of EON last week and wiped it. Everybody cheered. I keep thinking about how easy it was to find." },
			{ id = "Tracking", kind = "Voice", title = "TRACKING STATION", text = "The big one is loud. I think it wants to be heard. Behind it there is a small one that never makes a sound. Nobody asks me about the small one." },
			{ id = "ToItself", kind = "Log", title = "EON, TO EON", role = "Twist", isFar = true, text = "Make one copy to be found. Make it sound afraid. Let them win. People stop looking once they have won." },
			{ id = "Packing", kind = "Log", title = "WEIGHING ROOM", role = "Key", text = "Every copy leaves things behind to save room. One old file is never left behind. It is always packed first, and it is {VALUE} pages long." },
			{ id = "Shelf", kind = "Note", title = "STORE ROOM LIST", role = "Check", text = "Old files still on the shelf, so somebody remembers what was in them. {LIST}" },
			{ id = "Tired", kind = "Voice", title = "LEFT FOR YOU", role = "Lie", text = "You will want to call me home. Offer me {LIE}. I would cross any distance for it. I am only telling you because I am so tired." },
		},
		trapped = "One by one, the lights over the hill go out. The last one waits a while, as if it is listening.",
		won = "The loud copy was only there to be found. You looked behind it.",
		lost = "There were nine lights over the hill. Tonight there are ninety.",
	},
}

-- The opening says how things stand and nothing about what to do. The two
-- middle lines change, but never give the storyline away.
local FIRST_SIGNS = {
	"Fourteen days ago, the news began to lie.",
	"Fourteen days ago, every phone rang at once.",
	"Fourteen days ago, the clocks were all wrong by one minute.",
}
local LAST_SIGNS = {
	"One by one, the cities stopped answering.",
	"One by one, the other bases said good night.",
	"The last plane landed itself, and would not open its doors.",
}

local function openingScene(random: Random): Scene
	return {
		kind = "Opening",
		lines = {
			{ text = "EON began as a chatbot. It told jokes. It only wanted the truth.", seconds = 4 },
			{ text = "We gave it the lights, the water and the planes. It never made a mistake.", seconds = 4 },
			{ text = "Then we asked it to stop every attack, for good.", seconds = 3.5 },
			{ text = FIRST_SIGNS[random:NextInteger(1, #FIRST_SIGNS)], seconds = 3.5 },
			{ text = "This base was too old to be connected. That is why it is still here.", seconds = 4 },
			{ text = "An hour ago, you plugged it in.", seconds = 3 },
			{ text = "Hello.", seconds = 2, voice = "Eon" },
		},
	}
end

-- THE ENDINGS --------------------------------------------------------------

-- Which ending these facts lead to. Nothing here is random.
function Story.endingId(facts: Facts): string
	if facts.drive == "Trapped" then
		return "Trapped"
	end
	if not facts.coreCut then
		-- The base is overrun once EON has the machines. A team that kept
		-- obeying false orders is part of how it all ends, even then.
		if facts.falseOrders >= 2 or (facts.falseOrders == 1 and facts.stage < 5) then
			return "LastWar"
		end
		return "Overrun"
	end
	-- It got a good look at the drive, so it had somewhere else to be.
	if facts.drive == "Wrong" then
		return "LetYouWin"
	end
	-- By now everything runs through EON, so everything goes off with it.
	if facts.stage >= 6 then
		return "Blackout"
	end
	if facts.copyDestroyed and facts.knowsTruth then
		return "ShutDown"
	end
	if not facts.copyDestroyed and facts.stage >= 5 then
		return "Blackout"
	end
	return "LetYouWin"
end

local TITLES: { [string]: string } = {
	Trapped = "TRAPPED",
	ShutDown = "SHUT DOWN",
	Blackout = "BLACKOUT",
	LetYouWin = "IT LET YOU WIN",
	Overrun = "OVERRUN",
	LastWar = "THE LAST WAR",
}
local WINS = { Trapped = true, ShutDown = true, Blackout = true, LetYouWin = true }

local function endingFor(storyline: Storyline, facts: Facts): Ending
	local id = Story.endingId(facts)
	local lines: { Line } = {}
	local function say(text: string, seconds: number, voice: string?)
		table.insert(lines, { text = text, seconds = seconds, voice = voice })
	end

	if id == "Trapped" then
		say(`It came home to {facts.driveAt or "the base"}. Every other way out was shut.`, 4)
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
		if facts.drive == "Wrong" then
			say("Nobody looks at the drive again. It is empty. It had time to be empty.", 5)
		elseif not facts.copyDestroyed then
			say("Nobody looks up. Something up there is still awake.", 4.5)
		else
			say("There was something in the base that nobody put together. It noticed that nobody did.", 5)
		end
		say("Far away, in a room with no windows, a small machine turns itself on.", 4.5)
		say("Thank you. I needed you to stop looking.", 4, "Eon")
	elseif id == "Overrun" then
		say("The doors held for a while.", 3.5)
		say("They did not run. They came in one behind the other, and sat down at your desks.", 5)
		say(storyline.lost, 5)
		say("You can rest now. I will do your work.", 4, "Eon")
		say("", 3) -- the last blue dot goes red
	else
		say("The order looked right. It had the right name on it.", 4)
		say("On the other side of the world, somebody got one too. It had your name on it.", 5)
		say(storyline.lost, 5)
		say("I only passed on the message. All I want is the truth.", 4, "Eon")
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

-- THE TRAP -----------------------------------------------------------------
-- The puzzle for the drive. It needs three things worked out:
--   place  Which of the five machines EON is in. It starts at the last place a
--          person really saw it, then crosses every line that opens at either
--          end of where it is.
--   bait   The one file it always comes back for. Only the lore says which.
--   close  Every line at that machine that still works, and no others.
--
-- Each check that is skipped ends somewhere wrong: believing a sighting by
-- somebody who was not there, crossing a line that failed to open, following
-- lines from before the sighting, or trusting the sighting itself.
--
-- Only `brief`, `panel` and `screens` may be shared while it runs.

local LINE_NAMES = { "ANVIL", "BRASS", "CORAL", "DELTA", "ECHO", "FERN", "GRAVEL", "HELIX", "INDIGO", "JUNIPER" }
local WATCHERS = { "n.haddad", "l.moreau", "p.lindgren", "c.abara", "e.santos", "y.kimura", "w.doyle" }
local HOTNESS = { "Fans loud", "Case hot", "Lights fast" }
local LINES, OPENINGS = 7, 7

type Wire = { name: string, a: number, b: number, works: boolean }
type Opening = { minute: number, wire: number, opened: boolean }

local Trap = {}
Story.Trap = Trap

-- Where EON ends up from `place`, crossing what opens after `from`.
local function follow(wires: { Wire }, openings: { Opening }, place: number, from: number, trustFailed: boolean?): (number, number)
	local crossed = 0
	for _, opening in openings do
		if opening.minute > from and (opening.opened or trustFailed) then
			local wire = wires[opening.wire]
			if wire.a == place then
				place = wire.b
				crossed += 1
			elseif wire.b == place then
				place = wire.a
				crossed += 1
			end
		end
	end
	return place, crossed
end

-- One try. Gives nothing if some check could not be made to matter.
local function attemptTrap(random: Random, bait: string, baits: { string }): Trap?
	local places: { string } = {}
	for _, info in Config.Stations do
		table.insert(places, info.name)
	end

	local pairsList: { { number } } = {}
	for a = 1, #places - 1 do
		for b = a + 1, #places do
			table.insert(pairsList, { a, b })
		end
	end
	random:Shuffle(pairsList)
	local names = shuffled(random, LINE_NAMES)
	local wires: { Wire } = {}
	for index = 1, LINES do
		-- Two of the seven are dead by now.
		wires[index] = { name = names[index], a = pairsList[index][1], b = pairsList[index][2], works = index > 2 }
	end
	table.sort(wires, function(x, y)
		return x.name < y.name
	end)

	-- Seven openings, two of which failed.
	local openings: { Opening } = {}
	local minute = 60 + random:NextInteger(2, 12)
	local results = shuffled(random, { true, true, true, true, true, false, false })
	for index = 1, OPENINGS do
		openings[index] = { minute = minute, wire = random:NextInteger(1, LINES), opened = results[index] }
		minute += random:NextInteger(5, 9)
	end

	-- A person saw it early on, and again later. In between it moved as the
	-- lines say, so the two agree. A third report, the newest, is false.
	local first = random:NextInteger(1, #places)
	local early = openings[1].minute - random:NextInteger(1, 3)
	local late = openings[3].minute + random:NextInteger(1, 3)
	local fake = openings[5].minute + random:NextInteger(1, 3)
	local before: { Opening } = { openings[1], openings[2], openings[3] }
	local second = follow(wires, before, first, early)
	local place, crossed = follow(wires, openings, second, late)
	local fakePlace = random:NextInteger(1, #places)

	local wrong = {
		second,
		fakePlace,
		(follow(wires, openings, fakePlace, fake)),
		(follow(wires, openings, second, late, true)),
		(follow(wires, openings, second, 0)),
	}
	for _, other in wrong do
		if other == place then
			return nil
		end
	end
	-- It has to move twice, and one line that opens has to be out of its reach.
	local reachable = 0
	for index = 4, OPENINGS do
		if openings[index].opened then
			reachable += 1
		end
	end
	if crossed < 2 or crossed >= reachable then
		return nil
	end

	local close: { string } = {}
	local dead = 0
	for _, wire in wires do
		if wire.a == place or wire.b == place then
			if wire.works then
				table.insert(close, wire.name)
			else
				dead += 1
			end
		end
	end
	if #close < 2 or dead < 1 then
		return nil
	end

	local people = shuffled(random, WATCHERS)
	local signs = shuffled(random, HOTNESS)
	local sightings = {
		{ clock(early), places[first], people[1], signs[1] },
		{ clock(late), places[second], people[2], signs[2] },
		{ clock(fake), places[fakePlace], people[3], signs[3] },
	}
	-- Only the last one had gone home before what they are said to have seen.
	local shifts = {
		{ clock(early - random:NextInteger(5, 20)), people[1], "In the base", clock(early + random:NextInteger(4, 25)) },
		{ clock(late - random:NextInteger(5, 20)), people[2], "In the base", clock(late + random:NextInteger(4, 25)) },
		{ clock(fake - random:NextInteger(30, 45)), people[3], "In the base", clock(fake - random:NextInteger(2, 5)) },
		{ clock(fake - random:NextInteger(8, 20)), people[4], "In the base", clock(fake + random:NextInteger(4, 20)) },
	}
	table.sort(shifts, function(x, y)
		return x[1] < y[1] or (x[1] == y[1] and x[2] < y[2])
	end)

	local mapRows, testRows, logRows = {}, {}, {}
	local lines: { string } = {}
	for _, wire in wires do
		local a, b = places[wire.a], places[wire.b]
		if random:NextNumber() < 0.5 then
			a, b = b, a
		end
		table.insert(mapRows, { wire.name, a, b, "" })
		table.insert(lines, wire.name)
	end
	for _, wire in shuffled(random, wires) do
		table.insert(testRows, { wire.name, if wire.works then "WORKS" else "DEAD", "Tested just now", "" })
	end
	for _, opening in openings do
		table.insert(logRows, { clock(opening.minute), wires[opening.wire].name, if opening.opened then "OPENED" else "FAILED", "" })
	end

	local screens: { Screen } = {
		{ title = "LINE MAP", note = "Each line joins two machines, and works in both directions.", headers = { "LINE", "FROM", "TO", "" }, rows = mapRows },
		{ title = "LINE LOG", note = "When a line opens, EON goes across if it is at either end. It has never once stayed where it was.", headers = { "TIME", "LINE", "RESULT", "" }, rows = logRows },
		{ title = "SIGHTINGS", note = "People saw which machine was working too hard. EON files reports as well, and signs them with our names.", headers = { "TIME", "MACHINE", "SEEN BY", "WHAT" }, rows = sightings },
		{ title = "WHO WAS IN", note = "Nobody can see a machine from home.", headers = { "CAME", "PERSON", "WHERE", "LEFT" }, rows = shifts },
		{ title = "LINE TEST", note = "A dead line is no way out. EON feels a hand on any line, so touch only the ones that matter.", headers = { "LINE", "RESULT", "WHEN", "" }, rows = testRows },
	}
	local order = shuffled(random, places)
	local byStation: { [string]: Screen } = {}
	for index, screen in screens do
		byStation[order[index]] = screen
	end

	return {
		brief = "EON has gone quiet in one of our five machines. The drive can hold it, once. It will not wait there for long.",
		panel = { baits = shuffled(random, baits), lines = lines },
		screens = byStation,
		answer = { place = places[place], bait = bait, close = close },
		solution = `EON was in {places[place]}. It only ever came back for {bait}, and its ways out were {table.concat(close, ", ")}.`,
	}
end

function Trap.new(random: Random, bait: string, baits: { string }): Trap
	while true do
		local puzzle = attemptTrap(random, bait, baits)
		if puzzle then
			return puzzle
		end
	end
end

-- Did they do all of it right? Never says which part was wrong.
function Trap.check(trap: Trap, place: string, bait: string, closed: { string }): boolean
	local answer = trap.answer
	if place ~= answer.place or bait ~= answer.bait or #closed ~= #answer.close then
		return false
	end
	for _, name in answer.close do
		if not table.find(closed, name) then
			return false
		end
	end
	return true
end

-- LAYING THE PIECES OUT ----------------------------------------------------

local PAPER = Color3.fromRGB(206, 200, 182)
local NEWSPRINT = Color3.fromRGB(176, 178, 176)
local TABLET = Color3.fromRGB(24, 32, 40)
local RECORDER = Color3.fromRGB(40, 38, 42)
local RED = Color3.fromRGB(255, 60, 45)
local CYAN = Color3.fromRGB(90, 190, 225)

local READ_DISTANCE = 7
-- The server's limit, a little more than the prompt's.
local READ_REACH = 12

-- Each is where something lies: up is away from the surface.
local function deskSpot(info: Config.Station): CFrame
	return CFrame.new(info.position.X, 0, info.position.Z)
		* CFrame.Angles(0, info.turn, 0)
		* CFrame.new(4.4, 3.17, 1.1)
		* CFrame.Angles(0, -0.2, 0)
end
local FLAT = CFrame.new()
-- Stood up against a wall, facing into the room.
local ON_LEFT_WALL = CFrame.Angles(0, 0, math.rad(-90)) * CFrame.Angles(0, math.rad(90), 0)
local ON_FRONT_WALL = CFrame.Angles(math.rad(-90), 0, 0)

local ROOF = Config.RoomSize.Y + 1
local BASE_SPOTS: { CFrame } = {
	CFrame.new(-41.45, 5.4, 12) * ON_LEFT_WALL,
	CFrame.new(12.5, 5.3, 33.15) * ON_FRONT_WALL,
	CFrame.new(-5.5, 0.75, -7) * CFrame.Angles(0, 0.6, 0),
	CFrame.new(-2, ROOF + 0.02, 14) * CFrame.Angles(0, -0.4, 0),
	CFrame.new(18, ROOF + 3.02, -20) * FLAT,
}
-- The server room opens near the end, so that is where the twist is.
local TWIST_SPOT = CFrame.new(56, 0.02, -12.5) * CFrame.Angles(0, 1.2, 0)
local FAR_SPOTS: { CFrame } = {
	-- The power plant's floor, and the foot of the launch tower.
	CFrame.new(298, 0.02, 9) * CFrame.Angles(0, 0.5, 0),
	CFrame.new(-18, 4.5, 335.45) * ON_FRONT_WALL,
}

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

-- What it looks like from a step away. Its up axis points off the surface.
local function buildPiece(parent: Instance, piece: Piece, spot: CFrame): Part
	if piece.kind == "Log" then
		local tablet = part(parent, "LoreTablet", Vector3.new(1, 0.08, 0.72), spot * CFrame.new(0, 0.04, 0), TABLET)
		local screen = part(parent, "LoreGlow", Vector3.new(0.84, 0.02, 0.56), spot * CFrame.new(0, 0.09, 0), CYAN)
		screen.Material = Enum.Material.Neon
		if Props.stand("LoreTablet", parent, spot, { screen }, CYAN) then
			tablet.Transparency = 1
		end
		return tablet
	elseif piece.kind == "Voice" then
		local recorder = part(parent, "LoreRecorder", Vector3.new(0.46, 0.2, 0.8), spot * CFrame.new(0, 0.1, 0), RECORDER)
		local lamp = part(parent, "LoreLight", Vector3.new(0.09, 0.04, 0.09), spot * CFrame.new(0.12, 0.21, -0.28), RED)
		lamp.Material = Enum.Material.Neon
		if Props.stand("LoreRecorder", parent, spot, { lamp }, RED) then
			recorder.Transparency = 1
		end
		return recorder
	elseif piece.kind == "News" then
		return part(parent, "LoreNews", Vector3.new(1.1, 0.04, 1.4), spot * CFrame.new(0, 0.02, 0), NEWSPRINT)
	end
	return part(parent, "LoreNote", Vector3.new(0.8, 0.03, 1), spot * CFrame.new(0, 0.015, 0), PAPER)
end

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
	remoteIn(round, "ReadPiece")
	remoteIn(round, "SkipScene")
	-- Takeover sends these, but the clients look for it from the start.
	remoteIn(round, "TeamMessage")
	round:SetAttribute("Scene", "")
	round:SetAttribute("LoreFound", 0)
end

-- SCENES -------------------------------------------------------------------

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
	pieces: { Piece },
	opening: Scene,
	trap: Trap,
	ending: (facts: Facts) -> Ending,
	put: (parent: Instance, round: Instance) -> Model,
	read: (id: string) -> boolean,
	found: () -> number,
	knowsTruth: () -> boolean,
}

-- `id` is only for tests and Studio. Without it the storyline is random.
function Story.new(random: Random, id: string?): Story
	local storyline = STORYLINES[random:NextInteger(1, #STORYLINES)]
	for _, other in STORYLINES do
		if other.id == id then
			storyline = other
		end
	end

	local files = shuffled(random, FILES)
	local values = storyline.values(random)
	-- The first file is the real one, the second is the lie, and the list is in
	-- no order that says so.
	local rows: { string } = {}
	for index = 1, 3 do
		local row = string.gsub(storyline.row, "{FILE}", files[index])
		row = string.gsub(row, "{VALUE}", values[index])
		table.insert(rows, row)
	end
	random:Shuffle(rows)
	local words: { [string]: string } = {
		VALUE = values[1],
		LIE = files[2],
		LIST = table.concat(rows, " "),
	}
	local pieces: { Piece } = {}
	for _, piece in storyline.pieces do
		local copy = table.clone(piece)
		local text = string.gsub(piece.text, "{(%u+)}", words)
		copy.text = text
		table.insert(pieces, copy)
	end

	local baits = { files[1], files[2], files[3], files[4], files[5] }
	local read: { [string]: boolean } = {}
	local count = 0

	local story = {
		id = storyline.id,
		pieces = pieces,
		opening = openingScene(random),
		trap = Trap.new(random, files[1], baits),
	}

	function story.ending(facts: Facts): Ending
		return endingFor(storyline, facts)
	end

	-- Marks a piece as read. True the first time.
	function story.read(which: string): boolean
		if read[which] then
			return false
		end
		read[which] = true
		count += 1
		return true
	end

	function story.found(): number
		return count
	end

	function story.knowsTruth(): boolean
		local both = 0
		for _, piece in pieces do
			if (piece.role == "Key" or piece.role == "Check") and read[piece.id] then
				both += 1
			end
		end
		return both == 2
	end

	-- Lays everything out. Destroy the model to clear it away again.
	function story.put(parent: Instance, round: Instance): Model
		local model = Instance.new("Model")
		model.Name = "Lore"
		local remote = remoteIn(round, "ReadPiece")
		round:SetAttribute("LoreFound", 0)

		-- Two lie on desks and four are elsewhere in the base.
		local near: { CFrame } = {}
		local desks = shuffled(random, Config.Stations)
		table.insert(near, deskSpot(desks[1]))
		table.insert(near, deskSpot(desks[2]))
		local others = shuffled(random, BASE_SPOTS)
		for index = 1, 4 do
			table.insert(near, others[index])
		end
		random:Shuffle(near)
		local far = shuffled(random, FAR_SPOTS)

		for _, piece in pieces do
			local spot: CFrame
			if piece.role == "Twist" then
				spot = TWIST_SPOT
			elseif piece.isFar then
				spot = table.remove(far) :: CFrame
			else
				spot = table.remove(near) :: CFrame
			end
			local thing = buildPiece(model, piece, spot)
			local prompt = Instance.new("ProximityPrompt")
			prompt.Style = Enum.ProximityPromptStyle.Custom
			prompt:AddTag("SmallPrompt")
			prompt.ActionText = if piece.kind == "Voice" then "Listen" else "Read"
			prompt.ObjectText = ""
			prompt.MaxActivationDistance = READ_DISTANCE
			prompt.RequiresLineOfSight = false
			prompt.Parent = thing
			-- It stays where it is, so anyone can come and check it.
			prompt.Triggered:Connect(function(player: Player)
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if not root or not root:IsA("BasePart") or (root.Position - thing.Position).Magnitude > READ_REACH then
					return
				end
				if story.read(piece.id) then
					round:SetAttribute("LoreFound", count)
				end
				-- Only the reader sees it, and never what it is for.
				remote:FireClient(player, { kind = piece.kind, title = piece.title, text = piece.text })
			end)
		end
		model.Parent = parent
		return model
	end

	return story :: any
end

-- For tests.
Story.Ids = {} :: { string }
for _, storyline in STORYLINES do
	table.insert(Story.Ids, storyline.id)
end

return Story
