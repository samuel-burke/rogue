--!strict
-- The cutscenes, shot by shot: how long each lasts, which of the story's lines
-- it goes with, and what is heard. The storyboards are in docs/CUTSCENES.md.
-- The camera (client/Cinema.luau) and the sound (client/SceneSounds.luau) both
-- read this, so picture and sound cannot drift apart.
--
-- Every recording is from Roblox's own library (Pro Sound Effects and APM
-- Music). They were chosen from what the library says about them. Nobody has
-- heard them in the game yet, so every `volume` is a starting guess.
--
-- No Roblox in here, so it can be tested outside Studio.

local SceneCues = {}

-- `from` starts that many seconds in, `cut` ends it after so many. `voices` is
-- how many can sound at once. A `loop` goes on into the next shots until one
-- of them lists it in `stop`.
export type Sound = {
	ids: { number },
	bus: "Effect" | "Impact" | "Music",
	volume: number,
	from: number?,
	cut: number?,
	speed: number?,
	voices: number?,
	loop: boolean?,
}
local SOUNDS: { [string]: Sound } = {
	-- ROOMS AND WEATHER
	-- Volkswagen Rabbit 2: an air conditioning fan on low, from after it is on
	RoomAir = { ids = { 9120449900 }, bus = "Effect", volume = 0.25, from = 4, cut = 18, loop = true },
	Wind = { ids = { 9114057128 }, bus = "Effect", volume = 0.45, loop = true }, -- Desert Wind Whistley Light Gusts 2
	Birds = { ids = { 9112831284 }, bus = "Effect", volume = 0.35, loop = true }, -- Morning Birds 1
	-- Party Walla 1: ten or fifteen people laughing, kept far away
	Laughter = { ids = { 9112842046 }, bus = "Effect", volume = 0.1, cut = 3.5 },
	-- Bar Crowd Yelling 1: clapping and whoops. The crew after a win
	Cheer = { ids = { 9113273657 }, bus = "Effect", volume = 0.3, cut = 3.6 },

	-- THE WORLD GOING OUT
	PowerDown = { ids = { 9117873165, 9117872810 }, bus = "Effect", volume = 0.5, cut = 5, voices = 2 }, -- Power Down 6, 2
	Switch = { ids = { 9119727134 }, bus = "Impact", volume = 0.8, cut = 2, speed = 0.8 }, -- Switch Impact On Flip Up Large Metal 2
	Switches = { ids = { 9120094547, 9120093264, 9120102194 }, bus = "Effect", volume = 0.4, cut = 1 }, -- Toggle Switch Metal Industrial 14, 12, 10
	-- Dvd Play Motor Spin Up And Continuous 2: a small machine wakes up
	SmallFan = { ids = { 9114217046 }, bus = "Effect", volume = 0.45, cut = 12 },
	-- The same, already turning: the drive in somebody's hand
	DriveHum = { ids = { 9114217046 }, bus = "Effect", volume = 0.15, from = 9, cut = 9 },
	-- German Phone Rings Constant Ringing 5
	Phone = { ids = { 9114566172 }, bus = "Effect", volume = 0.4, cut = 3.7 },
	Match = { ids = { 9120930385 }, bus = "Effect", volume = 0.5, cut = 4 }, -- Wood Matches 4

	-- HITS
	Thump = { ids = { 9125404340 }, bus = "Impact", volume = 0.6, cut = 3.5, voices = 2 }, -- Boom Impact Deep Distant Thumping
	Boom = { ids = { 9125484526, 9125484367 }, bus = "Impact", volume = 0.7, cut = 5, voices = 2 }, -- Deep Hits Big Reverberant Booms 1, 2
	DoorHit = { ids = { 9114205783, 9114206542 }, bus = "Impact", volume = 0.7, cut = 2, voices = 2 }, -- Dumpster Impact 1
	MetalStrain = { ids = { 9118199054 }, bus = "Effect", volume = 0.35, cut = 2.4 }, -- Robot Arm Large Metal Creaks 7
	CableSnap = { ids = { 9116699396 }, bus = "Impact", volume = 0.8, cut = 2.2 }, -- Metal Impacts 7

	-- DOORS AND MACHINES
	Bolt = { ids = { 9117911726 }, bus = "Effect", volume = 0.55, cut = 2.2, voices = 3 }, -- Prison Door 2
	Slam = { ids = { 9117911872 }, bus = "Impact", volume = 0.7, cut = 3 }, -- Prison Door 1
	CarDoor = { ids = { 9113022904 }, bus = "Effect", volume = 0.6, cut = 1.6 }, -- 2007 Dodge Charger 7
	Motor = { ids = { 9116982942 }, bus = "Effect", volume = 0.5, cut = 3 }, -- Motor Whir Floor Raising Lowering 2
	Air = { ids = { 9116495977, 9116495722 }, bus = "Effect", volume = 0.35, cut = 2 }, -- Medium Pressure Air Release 4, 2
	Boots = { ids = { 9116669528 }, bus = "Effect", volume = 0.35, cut = 0.35, voices = 2 }, -- Metal Impact 9
	Siren = { ids = { 9113073742 }, bus = "Effect", volume = 0.12, cut = 6 }, -- Air Raid Siren Old Fashioned 1, far away
	-- Robot Footsteps On Concrete: EON's machines, all in step
	Machines = { ids = { 9118250959, 9118249853, 9118248886, 9118250616 }, bus = "Impact", volume = 0.5, cut = 0.8 },

	-- SYSTEMS
	Water = { ids = { 9120549625 }, bus = "Effect", volume = 0.4, cut = 2.8 }, -- Waterfall Background Water Roar 2
	Compressor = { ids = { 9112840423 }, bus = "Effect", volume = 0.4, cut = 3 }, -- Old Ice Machine 2
	-- Spaceship Interior Rocket Engine Constant 2, as our own rocket has it (WorldSounds.luau)
	Roar = { ids = { 9119413402 }, bus = "Effect", volume = 0.6, loop = true },
	Jets = { ids = { 9113201092 }, bus = "Effect", volume = 0.45, cut = 3 }, -- Atmosphere Formation 2: jets passing overhead

	-- MUSIC. The first four are in the soundtrack already, and Samuel kept them.
	Secret = { ids = { 9043586295 }, bus = "Music", volume = 1.2, cut = 60 }, -- The Missing (c), KPM, Abbey Road strings
	Uneasy = { ids = { 9043585893 }, bus = "Music", volume = 1.2, cut = 60 }, -- Night Search (b), the same album
	Launch = { ids = { 1837823897 }, bus = "Music", volume = 1.2, cut = 60 }, -- You Were Born for This (A)
	Saved = { ids = { 9044582534 }, bus = "Music", volume = 1.2, cut = 60 }, -- Salvation Is In the Fight (B)
	Cello = { ids = { 1836716162 }, bus = "Music", volume = 1, cut = 60 }, -- Hope Springs Eternal, the solo cello version
}
SceneCues.SOUNDS = SOUNDS

-- `at` is seconds into the shot. `share` is times the sound's own volume,
-- `speedTo` slides the speed there by the end of its cut.
export type Cue = { at: number, sound: string, share: number?, speed: number?, speedTo: number? }
export type Shot = {
	seconds: number,
	-- How the story's lines that go with this shot begin (server/Story.luau). A
	-- line that no later shot asks for stays on the shot that is on.
	says: { string }?,
	-- Words that are new, not in Story.luau.
	words: string?,
	eon: string?, -- EON says this, and the story does not already
	eonAfter: number?, -- seconds into the shot. SceneSounds has the usual wait
	cues: { Cue },
	stop: { string }?, -- loops that end as this shot begins
	-- "Off": the scene's music fades. "Back": the game's own music returns.
	-- A number: it goes down (or up) to that share.
	music: ("Off" | "Back" | number)?,
	speaker: ("Box" | "First")?, -- how EON sounds (client/EonVoice.luau)
}
export type Scene = {
	title: string?, -- the last line of the ending, which tells them apart
	isFilm: boolean, -- takes the camera or the whole screen. The rest play under the game
	keepsWorld: boolean?, -- the world's own sound goes on (the rocket)
	shots: { Shot },
}

local function steps(count: number, first: number, share: number, toShare: number): { Cue }
	local cues: { Cue } = {}
	for i = 1, count do
		local along = (i - 1) / math.max(count - 1, 1)
		table.insert(cues, { at = first + (i - 1) * 0.75, sound = "Machines", share = share + (toShare - share) * along })
	end
	return cues
end

local SCENES: { [string]: Scene } = {
	-- THE NIGHT IT WOKE
	Opening = {
		isFilm = true,
		shots = {
			{ seconds = 10.4, says = { "EON began as a chatbot" }, cues = { { at = 0, sound = "RoomAir" } } },
			{ seconds = 4, says = { "So we gave it the stations" }, cues = { { at = 0, sound = "Secret", share = 0.5 } } },
			{ seconds = 3.5, says = { "Lately," }, cues = { { at = 0.3, sound = "Thump" } } },
			{
				seconds = 3.5,
				says = { "A city went dark" },
				cues = {
					{ at = 0.2, sound = "PowerDown" },
					{ at = 1.2, sound = "PowerDown", share = 0.6, speed = 0.9 },
					{ at = 2.2, sound = "PowerDown", share = 0.3, speed = 0.8 },
				},
			},
			{ seconds = 4, says = { "One base was never" }, stop = { "RoomAir" }, music = "Off", cues = { { at = 0, sound = "Wind" } } },
			{
				seconds = 3,
				says = { "Tonight, we pulled" },
				stop = { "Wind" },
				cues = { { at = 1, sound = "Switch" }, { at = 1.4, sound = "RoomAir", speed = 0.7, share = 1.3 } },
			},
			{ seconds = 2, says = { "Hello." }, cues = {} }, -- EON's voice, alone
			{ seconds = 2.4, cues = { { at = 0, sound = "Uneasy", share = 0.8 } } }, -- the yard (Cinema)
			{ seconds = 2.2, cues = {} }, -- the hall (Cinema). Then the briefing
		},
	},

	-- THE LAST WAY UP. Not started by the story: see SceneSounds.shot. The times
	-- are the rocket's own: liftoff is 1 second into shot 6, separation 18 later.
	Launch = {
		isFilm = true,
		keepsWorld = true,
		shots = {
			{ seconds = 3, words = "THE LAST WAY UP", cues = { { at = 0, sound = "Wind" }, { at = 0.3, sound = "Siren" } } },
			{
				seconds = 3,
				words = "It leaves with you or without you.",
				cues = {
					{ at = 0.2, sound = "Boots" },
					{ at = 0.65, sound = "Boots", share = 0.8 },
					{ at = 1.15, sound = "Boots" },
					{ at = 1.6, sound = "Boots", share = 0.7 },
					{ at = 2.1, sound = "Bolt" },
				},
			},
			{ -- ten seconds left
				seconds = 4,
				words = "Ten.",
				stop = { "Wind" },
				cues = {
					{ at = 0, sound = "RoomAir", share = 0.8 },
					{ at = 0.4, sound = "Switches", share = 0.8 },
					{ at = 0.9, sound = "Switches", share = 0.6 },
					{ at = 0.1, sound = "Thump", share = 0.5 },
					{ at = 2.1, sound = "Thump", share = 0.7 },
				},
			},
			{ seconds = 3, words = "Six.", stop = { "RoomAir" }, cues = { { at = 0.2, sound = "Air" }, { at = 1.6, sound = "Air", share = 0.7 } } },
			{ seconds = 2, words = "Three.", cues = { { at = 0, sound = "Motor" }, { at = 1.2, sound = "Slam" } } },
			{ seconds = 3, cues = {} }, -- a second of nothing, then the engines (WorldSounds)
			{ seconds = 16, cues = { { at = 0.5, sound = "Launch" } } },
			{ seconds = 3, music = "Off", cues = { { at = 0, sound = "Boom" } } }, -- separation
			{ seconds = 7, eon = "It is so quiet up here. Stay a while.", cues = {} }, -- EON after three seconds
			{ seconds = 5, words = "FIND THE COPY", music = "Back", cues = {} },
		},
	},

	-- THE ENDINGS
	ShutDown = {
		title = "SHUT DOWN",
		isFilm = true,
		shots = {
			{ seconds = 4, says = { "The last cable fell" }, cues = { { at = 0, sound = "RoomAir" }, { at = 1.6, sound = "CableSnap" } } },
			{ seconds = 3, stop = { "RoomAir" }, cues = { { at = 0, sound = "PowerDown", speed = 0.8 } } },
			{ seconds = 4, says = { "On every road" }, cues = { { at = 1.4, sound = "CarDoor" } } },
			{ seconds = 4.5, says = { "For the first time" }, cues = { { at = 0.2, sound = "Phone" }, { at = 0.8, sound = "Saved", share = 0.45 } } },
			{ seconds = 7, music = 1, says = { "They drive out", "All over the world", "The messages stop", "Four of the five" }, cues = {} },
			{ seconds = 4.5, music = 0.35, cues = { { at = 0.5, sound = "Birds" } } },
		},
	},
	Overrun = {
		title = "OVERRUN",
		isFilm = true,
		shots = {
			{
				seconds = 3.5,
				says = { "The doors held" },
				cues = {
					{ at = 0, sound = "DoorHit", share = 0.4 },
					{ at = 1.1, sound = "DoorHit", share = 0.7 },
					{ at = 1.6, sound = "MetalStrain" },
					{ at = 2.5, sound = "DoorHit" },
				},
			},
			{ seconds = 5, says = { "They did not run" }, cues = steps(7, 0, 0.5, 1) },
			{
				seconds = 5,
				says = { "Command calls", "It was the cable", "Your families", "There were nine" },
				cues = {
					{ at = 0.3, sound = "Switches" },
					{ at = 0.8, sound = "Switches" },
					{ at = 1.5, sound = "Switches" },
					{ at = 1.8, sound = "RoomAir", share = 1.2 },
				},
			},
			{ seconds = 4, says = { "You can rest now" }, cues = {} },
			{ seconds = 3, stop = { "RoomAir" }, cues = { { at = 0.4, sound = "Thump" } } },
			{ seconds = 3.5, cues = { { at = 0, sound = "Wind" } } },
		},
	},
	LetYouWin = {
		title = "IT LET YOU WIN",
		isFilm = true,
		shots = {
			{ seconds = 4, says = { "The wall turns green" }, cues = { { at = 0, sound = "Saved", share = 0.9 }, { at = 0.4, sound = "Cheer" } } },
			{ seconds = 4.5, says = { "Nobody looks" }, music = 0.3, cues = { { at = 0.2, sound = "Birds", share = 0.7 } } },
			{
				seconds = 4.5,
				says = { "Far away" },
				stop = { "Birds" },
				music = "Off",
				cues = { { at = 0.8, sound = "Switches" }, { at = 1.1, sound = "SmallFan" } },
			},
			{ seconds = 4, says = { "Thank you." }, speaker = "First", cues = {} },
			{ seconds = 4, cues = {} },
		},
	},
	Trapped = {
		title = "TRAPPED",
		isFilm = true,
		shots = {
			{
				seconds = 4,
				says = { "It came home" },
				cues = {
					{ at = 0.2, sound = "Bolt", share = 0.4 },
					{ at = 0.9, sound = "Bolt", share = 0.6 },
					{ at = 1.6, sound = "Bolt", share = 0.85 },
					{ at = 2.5, sound = "Slam" },
				},
			},
			-- The story puts two or three lines here before the drive.
			{ seconds = 5, says = { "A small light" }, cues = { { at = 0, sound = "DriveHum" }, { at = 0.3, sound = "Switches", share = 0.5 } } },
			{ seconds = 4, says = { "It is very small" }, speaker = "Box", cues = { { at = 0, sound = "DriveHum" } } },
			{ seconds = 4, cues = {} },
		},
	},
	Blackout = {
		title = "BLACKOUT",
		isFilm = true,
		shots = {
			{ seconds = 5, says = { "EON was in everything" }, cues = { { at = 0, sound = "RoomAir" }, { at = 3.4, sound = "Switch" } } },
			{ seconds = 5, says = { "No lights." }, stop = { "RoomAir" }, cues = { { at = 0, sound = "PowerDown", speed = 0.75 }, { at = 1.5, sound = "Wind" } } },
			{ seconds = 5, says = { "People come outside" }, cues = { { at = 0.8, sound = "Laughter" } } },
			{ seconds = 4, says = { "Somewhere" }, cues = { { at = 0.5, sound = "Match" }, { at = 2, sound = "Cello" } } },
			{ seconds = 4, stop = { "Wind" }, cues = {} },
		},
	},
	-- Two ways in: the missiles went up, or EON's order was obeyed, which has shot 1
	-- before the same film. No drums, and nothing that goes on and on: a roar that
	-- goes over, one phone, a cello, wind.
	LastWar = {
		title = "THE LAST WAR",
		isFilm = true,
		shots = {
			{
				seconds = 4,
				says = { "The order looked right" },
				cues = { { at = 0, sound = "RoomAir" }, { at = 1.1, sound = "Switches", share = 0.5 }, { at = 2.6, sound = "Switch" } },
			},
			{
				seconds = 4,
				says = { "They went up" },
				stop = { "RoomAir" },
				cues = { { at = 0, sound = "Roar" }, { at = 0.1, sound = "Air" }, { at = 1.5, sound = "Boom", share = 0.7 } },
			},
			{ seconds = 3.5, cues = { { at = 0.3, sound = "Jets" }, { at = 0.8, sound = "MetalStrain", share = 0.6 } } },
			{
				seconds = 5,
				says = { "On the other side of the world" },
				stop = { "Roar" },
				cues = { { at = 0, sound = "RoomAir", share = 0.8 }, { at = 0.6, sound = "Phone", share = 0.8 } },
			},
			{ seconds = 4, stop = { "RoomAir" }, cues = { { at = 0, sound = "Secret", share = 0.5 }, { at = 1.2, sound = "Siren", share = 0.7 } } },
			{
				seconds = 5,
				says = { "Command calls", "It was the cable", "Your families", "There were nine" },
				cues = { { at = 0.2, sound = "Cello" } },
			},
			-- Out of a telephone, on a desk.
			{ seconds = 4, says = { "I only passed on" }, music = 0.35, speaker = "Box", cues = {} },
			{ seconds = 3.5, music = "Off", cues = { { at = 0.4, sound = "PowerDown", share = 0.6, speed = 0.7 } } },
			{ seconds = 5, cues = { { at = 0, sound = "Wind" }, { at = 3.1, sound = "Switches", share = 0.4 } } }, -- the last light
		},
	},

	-- A SYSTEM FALLS: the first time each one does, on the wall. The hit and
	-- EON's line are played by Sounds already, so these stay under them.
	-- POWER has none of its own: the hit is a power-down.
	FallWATER = { isFilm = false, shots = { { seconds = 3, cues = { { at = 0.5, sound = "Motor", share = 0.6 }, { at = 0.9, sound = "Water" } } } } },
	FallFOOD = { isFilm = false, shots = { { seconds = 3, cues = { { at = 0.5, sound = "Compressor", speedTo = 0.4 } } } } },
	FallAVIATION = { isFilm = false, shots = { { seconds = 3, cues = { { at = 0.5, sound = "Jets" } } } } },
	FallSILOS = { isFilm = false, shots = { { seconds = 3, cues = { { at = 0.4, sound = "Motor" }, { at = 2.3, sound = "Slam", share = 0.8 } } } } },

	-- EON TAKES ANOTHER PIECE: stages 3, 4 and 5. The string hit and EON's line
	-- are there already.
	Stage3 = {
		isFilm = false,
		shots = {
			{
				seconds = 4,
				words = "Every door in the base has a new owner.",
				cues = {
					{ at = 0.4, sound = "Bolt", share = 0.35 },
					{ at = 1.1, sound = "Bolt", share = 0.55 },
					{ at = 1.8, sound = "Bolt", share = 0.75 },
					{ at = 2.5, sound = "Bolt" },
				},
			},
		},
	},
	Stage4 = { isFilm = false, shots = { { seconds = 4, words = "The lights were never yours.", cues = { { at = 0.8, sound = "PowerDown", speed = 0.75 } } } } },
	Stage5 = { isFilm = false, shots = { { seconds = 4, words = "They are finished. They are walking.", cues = steps(4, 0.5, 0.4, 0.9) } } },
}
SceneCues.SCENES = SCENES

-- THE DAYS: the pictures between two rounds. Which ones a night or a morning is
-- made of, and the words over them, comes from shared/Days.luau. Each stands on
-- its own, so it stops the loops it does not want. No new recordings in here.
local WIND: { Cue } = { { at = 0, sound = "Wind" } }
local function with(first: { Cue }, ...: Cue): { Cue }
	local all = table.clone(first)
	for _, cue in { ... } do
		table.insert(all, cue)
	end
	return all
end
-- The five systems on the wall, one after another.
local function tally(): { Cue }
	local cues: { Cue } = { { at = 0, sound = "RoomAir", share = 0.7 } }
	for i = 1, 5 do
		table.insert(cues, { at = 0.2 + i * 0.3, sound = "Switches", share = 0.35 })
	end
	return cues
end
local PICTURES: { [string]: Shot } = {
	-- The base from outside, with the day's name over it.
	Dawn2 = { seconds = 3, cues = with(WIND, { at = 0.3, sound = "Thump", share = 0.5 }) },
	Dawn3 = { seconds = 3, cues = with(WIND, { at = 0.3, sound = "Thump", share = 0.5 }, { at = 1.2, sound = "MetalStrain", share = 0.35 }) },
	Dawn4 = { seconds = 3.4, cues = with(WIND, { at = 0.02, sound = "Machines", share = 0.6 }, { at = 0.62, sound = "Machines", share = 0.7 }, { at = 1.24, sound = "Machines", share = 0.8 }, { at = 1.86, sound = "Machines", share = 0.9 }, { at = 2.48, sound = "Machines" }) },
	Dawn5 = { seconds = 3, cues = with(WIND, { at = 0.3, sound = "Thump", share = 0.7 }, { at = 0.8, sound = "Siren", share = 0.8 }) },
	Dawn6 = {
		seconds = 3,
		cues = { { at = 0, sound = "RoomAir", speed = 0.6, share = 1.2 }, { at = 0.3, sound = "Thump", share = 0.8 }, { at = 1.6, sound = "Thump", share = 0.5 } },
	},

	-- A new stage of the takeover. 3 to 5 are the kept ones, in the morning.
	News1 = {
		seconds = 3.5,
		stop = { "Wind" },
		cues = {
			{ at = 0, sound = "RoomAir" },
			{ at = 0.4, sound = "Switches", share = 0.8 },
			{ at = 1, sound = "Switches", share = 0.8 },
			{ at = 1.6, sound = "Switches" },
			{ at = 1.9, sound = "Thump", share = 0.4 },
		},
	},
	News2 = { seconds = 3.5, stop = { "Wind" }, cues = { { at = 0, sound = "RoomAir" }, { at = 0.2, sound = "Phone", share = 0.8 } } },
	News3 = { seconds = 4, stop = { "Wind" }, cues = SCENES.Stage3.shots[1].cues },
	News4 = { seconds = 4, cues = SCENES.Stage4.shots[1].cues },
	News5 = { seconds = 4, stop = { "Wind" }, cues = SCENES.Stage5.shots[1].cues },

	-- What a dead system did to the world outside.
	DeadPOWER = { seconds = 3.5, cues = { { at = 0.6, sound = "PowerDown", speed = 0.9, share = 0.8 } } },
	DeadWATER = { seconds = 3.5, cues = SCENES.FallWATER.shots[1].cues },
	DeadFOOD = { seconds = 3.5, stop = { "Wind" }, cues = SCENES.FallFOOD.shots[1].cues },
	DeadAVIATION = { seconds = 3.5, cues = SCENES.FallAVIATION.shots[1].cues },
	DeadSILOS = { seconds = 3.5, cues = SCENES.FallSILOS.shots[1].cues },

	-- A morning when nothing fell.
	Calm1 = { seconds = 3.5, stop = { "Wind" }, cues = { { at = 0, sound = "RoomAir" }, { at = 1.2, sound = "Thump", share = 0.3 } } },
	Calm2 = { seconds = 3.5, stop = { "Wind" }, cues = { { at = 0, sound = "RoomAir" }, { at = 1, sound = "Switches", share = 0.6 }, { at = 1.9, sound = "Switches", share = 0.6 } } },
	Calm3 = { seconds = 3.5, cues = { { at = 1.4, sound = "CarDoor", share = 0.35 } } },
	Calm4 = { seconds = 3.5, stop = { "Wind" }, cues = { { at = 0, sound = "RoomAir" }, { at = 2, sound = "Switch", share = 0.35 } } },

	-- The end of a day.
	Wall = { seconds = 2.5, cues = tally() },
	Held1 = { seconds = 4, cues = { { at = 0.2, sound = "Secret", share = 0.35 }, { at = 0.6, sound = "Laughter", share = 0.8 } } },
	Held2 = { seconds = 4, stop = { "RoomAir" }, cues = with(WIND, { at = 0.2, sound = "Secret", share = 0.4 }) },
	Held3 = {
		seconds = 4,
		cues = {
			{ at = 0.2, sound = "Uneasy", share = 0.4 },
			{ at = 0.5, sound = "Motor", share = 0.4 },
			{ at = 1.6, sound = "Boots", share = 0.6 },
			{ at = 2.2, sound = "Boots", share = 0.5 },
			{ at = 2.8, sound = "CarDoor", share = 0.4 },
		},
	},
	Lost1 = { seconds = 3, cues = { { at = 0.3, sound = "MetalStrain", share = 0.5 }, { at = 1.4, sound = "Boots", share = 0.4 }, { at = 2, sound = "Boots", share = 0.3 } } },
	Lost2 = { seconds = 3, cues = { { at = 0.3, sound = "Bolt", share = 0.6 }, { at = 1.8, sound = "DoorHit", share = 0.25 } } },
	-- EON, from the wall, to a crew that is trying to sleep.
	Lullaby1 = { seconds = 2.5, eon = "Go to sleep. I will watch the door.", eonAfter = 0.3, cues = {} },
	Lullaby2 = { seconds = 2.5, eon = "You did your best. I measured it.", eonAfter = 0.3, stop = { "RoomAir" }, cues = {} },
}
SceneCues.PICTURES = PICTURES

export type Line = { text: string, seconds: number, voice: string? }
export type Step = { shot: number, at: number, seconds: number }

-- Which scene these story lines are: the opening, or an ending by its title.
function SceneCues.nameOf(kind: string, lines: { Line }): string?
	if kind == "Opening" then
		return "Opening"
	end
	local last = lines[#lines]
	for name, scene in SCENES do
		if last and scene.title == last.text then
			return name
		end
	end
	return nil
end

local function begins(text: string, starts: { string }?): boolean
	for _, start in starts or {} do
		if string.sub(text, 1, #start) == start then
			return true
		end
	end
	return false
end

-- When each shot is on, in seconds from the first line. The lines keep their
-- own times. An empty line is a shot with no words, and the title is the last
-- shot. Shots after the last line are not in here.
function SceneCues.plan(name: string, lines: { Line }): { Step }
	local shots = SCENES[name].shots
	local plan: { Step } = {}
	local now, at = 0, 0
	for _, line in lines do
		local wanted = math.max(now, 1)
		if line.voice == "Title" then
			wanted = #shots
		elseif line.text == "" then
			wanted = math.min(now + 1, #shots)
		else
			for i = now + 1, #shots do
				if begins(line.text, shots[i].says) then
					wanted = i
					break
				end
			end
		end
		if wanted == now then
			plan[#plan].seconds += line.seconds
		else
			table.insert(plan, { shot = wanted, at = at, seconds = line.seconds })
			now = wanted
		end
		at += line.seconds
	end
	return plan
end

return SceneCues
