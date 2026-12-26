--!nocheck
-- The cutscenes' sound (src/shared/SceneCues.luau, src/client/SceneSounds.luau):
-- every line of the story finds its shot, the right things play at the right
-- time, and the room and the music come back after. Whether it sounds right
-- still needs ears.

local fs = require("@lune/fs")
local Pretend = require("./support/roblox")

local STORY = fs.readFile("src/server/Story.luau")

local OPENING = {
	{ text = "EON began as a chatbot. It told jokes. It never made a mistake.", seconds = 10.5 },
	{ text = "So we gave it the stations. One by one, the people went home.", seconds = 4 },
	{ text = "Lately, strange things have been happening.", seconds = 3.5 },
	{ text = "A city went dark, and every phone in it rang at once.", seconds = 3.5 },
	{ text = "One base was never handed over. Off the grid, run by people. Built for this.", seconds = 4 },
	{ text = "Tonight, we pulled the last line out.", seconds = 3 },
	{ text = "Hello.", seconds = 2, voice = "Eon" },
}
local SHUT_DOWN = {
	{ text = "The last cable fell. The last copy went quiet.", seconds = 4 },
	{ text = "On every road, the silver cars stop and unlock their doors.", seconds = 4 },
	{ text = "For the first time in weeks, someone calls the base, and it is a person.", seconds = 4.5 },
	{ text = "Four of the five were only there to be found. You looked behind them.", seconds = 5 },
	{ text = "Nobody out there will ever know how close it was.", seconds = 4 },
	{ text = "SHUT DOWN", seconds = 5, voice = "Title" },
}

local function setup(before)
	local world = Pretend.new(".")
	world.localPlayer = world.addPlayer("P1", 1)
	world.services.Players.LocalPlayer = world.localPlayer
	world.stubs["src/client/Defeat"] = { EYE_AT = 1, CUT_AT = 4, BACK_AT = 6 }
	local screen = world.new("Folder", "StoryScene")
	screen.Parent = world.localPlayer.PlayerGui
	local skip = world.new("TextButton", "Skip")
	skip.Parent = screen
	local room = world.new("Model", "CommandRoom")
	world.new("Part", "Speaker").Parent = room
	local round = world.new("Folder", "Round")
	for name, value in { State = "Quiet", Outcome = "", Phase = 0, EndsAt = 0, Integrity = 100, Owned = "[]", Crises = "[]", Hazards = "[]",
		Scarred = "[]", TakeoverStage = 0, LastWave = false, Struck = "", EonLine = "", Scene = "" } do
		round:SetAttribute(name, value)
	end
	if before then
		before(round, world)
	end
	local s = { world = world, round = round, skip = skip, heard = {} }
	world.load("src/client/Soundtrack").start(round)
	s.Voice = world.load("src/client/EonVoice")
	s.Voice.start(room, round)
	s.Cues = world.load("src/shared/SceneCues")
	s.Scenes = world.load("src/client/SceneSounds")
	s.Scenes.start(round)
	local folder = world.services.SoundService.RogueSceneSounds
	for _, p in folder:GetChildren() do
		p:GetPropertyChangedSignal("IsPlaying"):Connect(function()
			if p.IsPlaying then
				table.insert(s.heard, p.Name)
			end
		end)
	end
	function s.run(seconds)
		world.run(seconds, 0.05)
	end
	function s.on(name)
		for _, p in folder:GetChildren() do
			if p.Name == name and p.IsPlaying and p.Volume > 0 then
				return true
			end
		end
		return false
	end
	function s.any()
		for _, p in folder:GetChildren() do
			if p.IsPlaying then
				return p.Name
			end
		end
		return nil
	end
	function s.music()
		return world.services.SoundService.RogueSoundtrack:FindFirstChildOfClass("AudioFader").Volume
	end
	function s.scene(kind, lines)
		skip.Visible = true
		round:SetAttribute("Scene", world.services.HttpService:JSONEncode({ number = 1, kind = kind, lines = lines, startsAt = world.clock }))
	end
	function s.since()
		local list = s.heard
		s.heard = {}
		return table.concat(list, " ")
	end
	s.run(1)
	return s
end

return function(t)
	t.test("every cue has its sound, and fits in its shot", function()
		local Cues = Pretend.new(".").load("src/shared/SceneCues")
		local used = {}
		local all = table.clone(Cues.SCENES)
		for name, shot in Cues.PICTURES do
			all["Picture " .. name] = { shots = { shot } }
		end
		for name, scene in all do
			for i, shot in scene.shots do
				for _, cue in shot.cues do
					t.ok(Cues.SOUNDS[cue.sound], `{name} {i}: no sound {cue.sound}`)
					used[cue.sound] = true
					t.ok(cue.at >= 0 and cue.at < shot.seconds, `{name} {i}: {cue.sound} comes after the shot`)
				end
				for _, loop in shot.stop or {} do
					t.ok(Cues.SOUNDS[loop] and Cues.SOUNDS[loop].loop, `{name} {i}: {loop} is not a loop`)
				end
			end
		end
		for name in Cues.SOUNDS do
			t.ok(used[name], `{name} is never heard`)
		end
	end)

	t.test("the words the cues wait for are the story's own", function()
		local Cues = Pretend.new(".").load("src/shared/SceneCues")
		for name, scene in Cues.SCENES do
			for i, shot in scene.shots do
				for _, start in shot.says or {} do
					t.ok(string.find(STORY, `"{start}`, 1, true) or string.find(STORY, `\`{start}`, 1, true), `{name} {i}: "{start}" is not in Story.luau`)
				end
			end
			if scene.title then
				t.ok(string.find(STORY, `"{scene.title}"`, 1, true), `{scene.title} is not an ending`)
			end
		end
	end)

	t.test("each ending's line takes its shot, in order, for all four storylines", function()
		local Cues = Pretend.new(".").load("src/shared/SceneCues")
		local function planOf(lines)
			local name = Cues.nameOf("Ending", lines)
			local list, total = {}, 0
			for _, step in Cues.plan(name, lines) do
				t.eq(step.at, total, "no gaps")
				total += step.seconds
				table.insert(list, step.shot)
			end
			local wanted = 0
			for _, line in lines do
				wanted += line.seconds
			end
			t.eq(total, wanted, "as long as the words")
			return `{name} {table.concat(list, " ")}`
		end
		for _, won in { "They drive out", "All over the world the units", "The messages stop.", "Four of the five" } do
			local lines = table.clone(SHUT_DOWN)
			lines[4] = { text = won, seconds = 5 }
			t.eq(planOf(lines), "ShutDown 1 3 4 5 6")
			-- With the camera's own shot put in as an empty line.
			table.insert(lines, 2, { text = "", seconds = 3 })
			t.eq(planOf(lines), "ShutDown 1 2 3 4 5 6")
		end
		for _, lost in { "Command calls", "It was the cable", "Your families got", "There were nine" } do
			t.eq(planOf({
				{ text = "The doors held for a while.", seconds = 3.5 },
				{ text = "They did not run. They came in", seconds = 5 },
				{ text = lost, seconds = 5 },
				{ text = "You can rest now. I will do your work.", seconds = 4, voice = "Eon" },
				{ text = "", seconds = 3 },
				{ text = "OVERRUN", seconds = 5, voice = "Title" },
			}), "Overrun 1 2 3 4 5 6")
		end
		t.eq(planOf({
			{ text = "It came home to POWER. Every other way out was shut.", seconds = 4 },
			{ text = "A small light came on.", seconds = 4.5 },
			{ text = "Behind the command table, one warm cable goes cold.", seconds = 5 },
			{ text = "Somebody is holding the drive.", seconds = 4 },
			{ text = "It is very small in here. Do you want to hear a joke?", seconds = 4, voice = "Eon" },
			{ text = "TRAPPED", seconds = 5, voice = "Title" },
		}), "Trapped 1 2 3 4")
	end)

	t.test("the last war, as the server sends it: both ways in, all four storylines", function()
		local world = Pretend.new(".")
		local Cues, Story = world.load("src/shared/SceneCues"), world.load("src/server/Story")
		local random = {
			NextInteger = function(_, low)
				return low
			end,
		}
		for _, id in Story.Ids do
			for way, facts in {
				["2 3 4 5 6 7 8 9"] = { result = "Lost", isLaunched = true, losses = 1, fooled = 0 },
				["1 2 3 4 5 6 7 8 9"] = { result = "Lost", losses = 2, fooled = Story.WAR_FROM },
			} do
				local lines = Story.new(random, id).ending(facts).lines
				t.eq(Cues.nameOf("Ending", lines), "LastWar")
				local list = {}
				for _, step in Cues.plan("LastWar", lines) do
					table.insert(list, step.shot)
					t.eq(step.seconds, Cues.SCENES.LastWar.shots[step.shot].seconds, `{id} {step.shot}: a line to a shot`)
				end
				t.eq(table.concat(list, " "), way, id)
			end
		end
	end)

	t.test("the last war is quiet at the end: the roar goes by, one phone, and wind", function()
		local s = setup()
		s.scene("Ending", s.world.load("src/server/Story").new({
			NextInteger = function(_, low)
				return low
			end,
		}).ending({ result = "Launched", losses = 0, fooled = 0 }).lines)
		s.run(3)
		t.eq(s.since(), "Roar Air Boom")
		s.run(4.5)
		t.eq(s.since(), "Jets MetalStrain")
		s.run(3)
		t.eq(s.since(), "RoomAir Phone")
		t.ok(not s.on("Roar"), "far away nobody hears it")
		s.run(5)
		t.eq(s.since(), "Secret Siren")
		s.run(12)
		t.eq(s.since(), "Cello PowerDown")
		s.run(5)
		t.eq(s.since(), "Wind Switches")
		t.ok(not s.on("Cello"), "only the wind")
		s.run(4)
		t.eq(s.any(), nil)
	end)

	t.test("the opening, start to finish", function()
		local s = setup()
		s.run(15)
		t.ok(s.music() > 0)
		s.since()
		s.scene("Opening", OPENING)
		s.run(3)
		t.eq(s.since(), "RoomAir")
		t.eq(s.music(), 0, "the game's music steps aside")
		s.run(10.5)
		t.eq(s.since(), "Secret")
		s.run(8.5) -- the city has gone out, and the desert is on
		t.eq(s.since(), "Thump PowerDown PowerDown PowerDown Wind")
		s.run(1)
		t.ok(not s.on("RoomAir"), "only wind")
		s.run(4.5)
		t.eq(s.since(), "Switch RoomAir")
		t.ok(not s.on("Wind"))
		s.run(3)
		s.round:SetAttribute("Scene", "")
		s.skip.Visible = false
		s.run(2)
		t.eq(s.since(), "Uneasy", "the way in")
		s.run(8)
		t.eq(s.any(), nil, "all of it over")
		t.eq(s.music(), 1, "and the game's music is back")
	end)

	t.test("skipped, it stops at once and stays stopped", function()
		local s = setup()
		s.scene("Opening", OPENING)
		s.run(9)
		s.skip.Visible = false
		s.run(1.5)
		t.eq(s.any(), nil)
		t.eq(s.music(), 1)
		s.since()
		s.run(12)
		s.round:SetAttribute("Scene", "")
		s.run(5)
		t.eq(s.since(), "", "no way in either")
	end)

	t.test("somebody who joins late starts where it is", function()
		local s = setup(function(round, world)
			round:SetAttribute("Scene", world.services.HttpService:JSONEncode({ number = 1, kind = "Opening", lines = OPENING, startsAt = world.clock - 22 }))
		end)
		s.run(1)
		t.eq(s.since(), "Wind")
	end)

	t.test("the drive talks out of a tiny speaker, and only the drive", function()
		local s = setup()
		local chain = s.world.services.SoundService.RogueEonVoice
		local tone = chain:FindFirstChildOfClass("AudioEqualizer")
		local low = tone.LowGain
		s.scene("Ending", {
			{ text = "It came home to POWER.", seconds = 4 },
			{ text = "It is very small in here. Do you want to hear a joke?", seconds = 4, voice = "Eon" },
			{ text = "TRAPPED", seconds = 5, voice = "Title" },
		})
		s.run(3.5)
		t.eq(s.since(), "Bolt Bolt Bolt Slam")
		t.eq(tone.LowGain, low)
		s.run(2)
		t.ok(tone.LowGain < -20, "thin")
		s.run(10)
		t.eq(tone.LowGain, low, "and back")
	end)

	t.test("EON is friendly again when it let you win", function()
		local s = setup()
		s.round:SetAttribute("TakeoverStage", 6)
		s.run(8)
		s.scene("Ending", {
			{ text = "The wall turns green. The doors unlock. Everybody cheers.", seconds = 4 },
			{ text = "Thank you. I needed you to stop looking.", seconds = 4, voice = "Eon" },
			{ text = "IT LET YOU WIN", seconds = 5, voice = "Title" },
		})
		s.run(6)
		for _, tts in s.world.services.SoundService.RogueEonVoice:GetChildren() do
			if tts.ClassName == "AudioTextToSpeech" and string.sub(tts.Text, 1, 9) == "Thank you" then
				t.eq(tts.Pitch, -1)
				return
			end
		end
		error("the line was never asked for")
	end)

	t.test("a system's fall plays once a game", function()
		local s = setup()
		s.round:SetAttribute("TakeoverStage", 1)
		s.round:SetAttribute("Owned", '["WATER"]')
		s.run(4)
		t.eq(s.since(), "Motor Water")
		s.round:SetAttribute("Owned", "[]")
		s.run(4)
		s.round:SetAttribute("Owned", '["WATER"]')
		s.run(4)
		t.eq(s.since(), "")
		s.round:SetAttribute("Owned", '["WATER","POWER"]')
		s.run(4)
		t.eq(s.since(), "", "power has its own hit already")
		s.round:SetAttribute("TakeoverStage", 0)
		s.round:SetAttribute("Owned", '["FOOD"]')
		s.round:SetAttribute("Owned", '["FOOD","WATER"]')
		s.run(4)
		t.ok(string.find(s.since(), "Water"), "a new game")
	end)

	t.test("the stages: locks, the last lights, the machines", function()
		local s = setup()
		local list = {}
		for stage = 1, 6 do
			s.round:SetAttribute("TakeoverStage", stage)
			s.run(6)
			table.insert(list, `{stage}:{s.since()}`)
		end
		t.eq(table.concat(list, " "), "1: 2: 3:Bolt Bolt Bolt Bolt 4:PowerDown 5:Machines Machines Machines Machines 6:")
	end)

	t.test("a night and a morning, then the game's own music again", function()
		local s = setup()
		s.run(10)
		local Days = s.world.load("src/shared/Days")
		local facts = { day = 2, isWin = false, wins = 1, losses = 1, stage = 3, stageBefore = 2, dead = { "FOOD", "SILOS" } }
		local shown = {}
		local night, morning = Days.night(facts, shown), Days.morning(facts, shown)
		s.since()
		local function play(film)
			for i, shot in film.shots do
				s.Scenes.day(film.shots, i)
				s.run(shot.seconds)
			end
			s.Scenes.stop()
			s.run(2)
		end
		local said
		s.Voice.say = function(text)
			said = text
		end
		s.Scenes.day(night.shots, 1)
		s.run(2.5)
		t.eq(s.since(), "RoomAir Switches Switches Switches Switches Switches")
		t.eq(s.music(), 0)
		s.Scenes.day(night.shots, 2)
		s.run(3)
		t.ok(s.on("RoomAir"), "the room goes on from one picture to the next")
		s.Scenes.day(night.shots, 3)
		s.run(2)
		t.eq(said, night.shots[3].eon)
		t.ok(not s.on("RoomAir"), "EON, alone")
		s.Scenes.stop()
		s.run(2)
		t.eq(s.any(), nil)
		t.eq(s.music(), 1, "the break has its music")
		s.since()
		play(morning)
		t.eq(s.since(), "Wind Thump Siren Bolt Bolt Bolt Bolt")
		t.eq(s.any(), nil)
		-- Skipped in the middle of one.
		s.Scenes.day(night.shots, 1)
		s.run(0.6)
		s.Scenes.stop(0.6)
		s.run(1)
		s.since()
		s.run(4)
		t.eq(s.since(), "")
	end)

	t.test("with days, a new stage waits for the morning", function()
		local s = setup()
		s.round:SetAttribute("DayFilm", "")
		s.round:SetAttribute("TakeoverStage", 3)
		s.run(5)
		t.eq(s.since(), "")
	end)

	t.test("the story does not cut a night short", function()
		local s = setup()
		s.Scenes.day({ { picture = "Held2" } }, 1)
		s.run(1)
		s.round:SetAttribute("Scene", " ")
		s.round:SetAttribute("Scene", "")
		s.run(1)
		t.ok(s.on("Wind"))
	end)

	t.test("the rocket's film, a shot at a time, and the music after", function()
		local s = setup()
		s.run(2)
		local shots = s.Cues.SCENES.Launch.shots
		for i, shot in shots do
			s.Scenes.shot("Launch", i)
			if i == 6 then
				s.since()
				t.ok(not s.on("RoomAir"), "a second of nothing")
			end
			s.run(shot.seconds)
			if i == 9 then
				t.eq(s.any(), nil, "silence up there")
			end
		end
		t.eq(s.music(), 1, "the satellite music")
		-- The satellite's own line is the same one: once is enough.
		local count = 0
		local prepare = s.Voice.prepare
		s.Voice.prepare = function(...)
			count += 1
			prepare(...)
		end
		s.Voice.say("It is so quiet up here. Stay a while.", { once = 60 })
		t.eq(count, 0)
		s.Scenes.stop()
		s.run(2)
		t.eq(s.any(), nil)
	end)
end
