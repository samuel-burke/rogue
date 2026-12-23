--!nocheck
-- The real sound modules, played through a whole game in a pretend Roblox
-- (support/roblox.luau): what is asked to play, how loud, and what EON says.
-- What it sounds like still needs ears.

local Pretend = require("./support/roblox")

local QUIET = {
	Calm = { 1838759899, 1843866957, 1843867314, 1843821319, 1846325632 },
	Uneasy = { 9043585893, 9043586295 },
	Dread = { 9043585865, 9043585698 },
	Hero = { 1837823897, 9044581775, 9042040174, 9044582534 },
	Doom = { 9044584201, 9044714920, 1841554557, 9042040296 },
}

local function setup()
	local world = Pretend.new(".")
	world.services.Players.LocalPlayer = world.addPlayer("P1", 1)
	world.stubs["src/client/Defeat"] = { EYE_AT = 1, CUT_AT = 4, BACK_AT = 6 }
	local room = world.new("Model", "CommandRoom")
	for _, name in { "Speaker", "TableScreen", "MapWall", "Stations", "Consoles" } do
		world.new("Part", name).Parent = room
	end
	for _, name in { "POWER", "WATER", "SILOS", "FOOD", "AVIATION" } do
		world.new("Part", name).Parent = room.Consoles
	end
	local round = world.new("Folder", "Round")
	local s = { world = world, round = round, said = {} }
	function s.set(values)
		for name, value in values do
			round:SetAttribute(name, value)
		end
	end
	s.set({ State = "Quiet", Outcome = "", Phase = 0, EndsAt = 0, Integrity = 100, Owned = "[]", Crises = "[]", Hazards = "[]",
		Scarred = "[]", TakeoverStage = 0, LastWave = false, Struck = "", EonLine = "", Scene = "" })
	local Voice = world.load("src/client/EonVoice")
	local say = Voice.say
	Voice.say = function(text, options)
		table.insert(s.said, text)
		say(text, options)
	end
	world.load("src/client/Sounds").start(room, round)
	world.load("src/client/Pack").start(room, round)
	world.load("src/client/Soundtrack").start(round)
	world.load("src/client/Dread").start(round)
	Voice.start(room, round)
	local sounds = world.services.SoundService
	function s.run(seconds)
		world.run(seconds, 0.1)
	end
	-- Which list the track that plays now is from.
	function s.list(): string
		for _, p in sounds.RogueSoundtrack:GetChildren() do
			if p.ClassName == "AudioPlayer" and p.IsPlaying and p.Volume > 0 then
				for name, ids in QUIET do
					if table.find(ids, tonumber(p.Name)) then
						return name
					end
				end
			end
		end
		return ""
	end
	function s.bed(): number
		return sounds.RogueDread.Bed.Volume
	end
	function s.voice(name: string)
		return sounds.RogueEonVoice:FindFirstChildOfClass(name)
	end
	s.radio = sounds.RogueEonVoice.SuitRadio
	-- One round from quiet to a win, and back to quiet.
	function s.round_(stage)
		s.set({ State = "Assault", Phase = 1, EndsAt = world.clock + 150, Outcome = "" })
		s.run(20)
		round:SetAttribute("TakeoverStage", stage)
		s.run(40)
		s.set({ Outcome = "Win" })
		round:SetAttribute("State", "Result")
		s.run(15)
		s.win = s.list()
		s.winBed = s.bed()
		s.set({ Outcome = "" })
		round:SetAttribute("State", "Quiet")
		s.run(2)
		s.breath = s.list()
		s.run(18)
	end
	s.run(40)
	return s
end

return function(t)
	t.test("a whole game: each quiet is darker, and nothing goes back to clear", function()
		local s = setup()
		t.eq(s.list(), "Calm", "a new game")
		t.eq(s.bed(), 0, "no drone yet")
		local lists = {}
		local bed, radio = 0, s.radio.Volume
		for stage = 1, 6 do
			s.round_(stage)
			table.insert(lists, s.list())
			t.eq(s.win, "Hero", `a win at stage {stage} still lifts`)
			t.ok(s.winBed > 0, "the drone stays under a win")
			t.eq(s.breath, "", "a breath with no music after the round")
			t.ok(s.bed() > bed, `drone at stage {stage}: {s.bed()}`)
			t.ok(s.radio.Volume > radio, "EON comes closer")
			bed, radio = s.bed(), s.radio.Volume
		end
		t.eq(table.concat(lists, " "), "Calm Uneasy Uneasy Dread Dread Dread")
	end)

	t.test("EON says each stage, and gets bolder about what it takes", function()
		local s = setup()
		local Lines = s.world.load("src/shared/EonLines")
		s.set({ State = "Assault", EndsAt = s.world.clock + 900 })
		s.run(8)
		local function take(stage)
			s.round:SetAttribute("TakeoverStage", stage)
			t.eq(s.said[#s.said], Lines.STAGES[stage], `stage {stage}`)
			s.run(8)
			s.round:SetAttribute("Owned", '["WATER"]')
			local line = s.said[#s.said]
			s.run(8)
			s.round:SetAttribute("Owned", "[]")
			s.run(8)
			return line, s.said[#s.said]
		end
		for index, stage in { 1, 2, 4 } do
			local taken, freed = take(stage)
			t.eq(taken, Lines.TAKEN.WATER[index][1], "taken")
			t.eq(freed, Lines.FREED[index][1], "won back")
		end
	end)

	t.test("the voice drops as it goes, and is asked for again in the new pitch", function()
		local s = setup()
		local function pitchOf(text)
			for _, tts in s.world.services.SoundService.RogueEonVoice:GetChildren() do
				if tts.ClassName == "AudioTextToSpeech" and tts.Text == text then
					return tts.Pitch
				end
			end
			return nil
		end
		local Voice = s.world.load("src/client/EonVoice")
		Voice.say("Almost home.")
		s.run(12)
		t.eq(pitchOf("Almost home."), -4)
		s.round:SetAttribute("TakeoverStage", 5)
		s.run(12)
		t.eq(pitchOf("Almost home."), nil, "the old one is let go")
		Voice.say("Almost home.")
		s.run(6)
		t.eq(pitchOf("Almost home."), -6)
	end)

	t.test("Doom comes sooner late in the takeover", function()
		local s = setup()
		s.set({ State = "Assault", Phase = 2, EndsAt = s.world.clock + 900 })
		s.run(30)
		s.round:SetAttribute("Owned", '["FOOD"]')
		s.run(30)
		t.ok(s.list() ~= "Doom", "one system early on")
		s.round:SetAttribute("TakeoverStage", 4)
		s.run(30)
		t.eq(s.list(), "Doom", "one system late on")
	end)

	t.test("a weak console keeps crackling until a new game", function()
		local s = setup()
		-- The crackle is the second player at each console.
		local function crackle(): number
			local most = 0
			for _, p in s.world.services.SoundService.RoguePack:GetChildren() do
				if p.ClassName == "AudioPlayer" and p.Looping and p.Asset == "rbxassetid://9117070077" then
					most = math.max(most, p.Volume)
				end
			end
			return most
		end
		s.set({ State = "Assault", EndsAt = s.world.clock + 900 })
		s.run(5)
		t.eq(crackle(), 0, "clean")
		s.round:SetAttribute("Owned", '["WATER"]')
		s.run(5)
		local held = crackle()
		s.round:SetAttribute("Scarred", '["WATER"]')
		s.round:SetAttribute("Owned", "[]")
		s.run(5)
		t.ok(crackle() > 0 and crackle() < held, `weak: {crackle()} of {held}`)
		s.run(400)
		t.ok(crackle() > 0, "it does not heal")
		s.round:SetAttribute("Scarred", "[]")
		s.run(1)
		t.eq(crackle(), 0, "a new game")
	end)

	t.test("a loss still cuts to silence", function()
		local s = setup()
		s.round_(5)
		t.ok(s.bed() > 0)
		s.set({ Outcome = "Lose" })
		s.round:SetAttribute("State", "Result")
		s.run(1)
		t.eq(s.bed(), 0)
		s.set({ Outcome = "" })
		s.round:SetAttribute("State", "Quiet")
		s.run(5)
		t.ok(s.bed() > 0, "and it is back after")
	end)

	t.test("the building only groans when it is calm, and never over EON", function()
		local s = setup()
		local groan = s.world.services.SoundService.RogueDread.Groan
		local Mix = s.world.load("src/client/Mix")
		s.round:SetAttribute("TakeoverStage", 5)
		-- Counts groans over some minutes, and the most that sound over a voice.
		local function listen(minutes)
			local count, over, was = 0, 0, false
			for _ = 1, minutes * 600 do
				s.run(0.1)
				local isOn = groan.IsPlaying and groan.Volume > 0
				if isOn and not was then
					count += 1
				end
				over = if isOn and Mix.isBusy() then over + 0.1 else 0
				t.ok(over < 0.7, "a groan over EON or an alarm")
				was = isOn
			end
			return count
		end
		local quiet = listen(10)
		t.ok(quiet >= 5 and quiet <= 12, `rare: {quiet} in ten minutes`)
		s.set({ State = "Assault", Phase = 2, EndsAt = s.world.clock + 9000 })
		s.run(3)
		t.eq(listen(5), 0, "none in a fight")
		s.round:SetAttribute("State", "Quiet")
		-- EON starts talking in the middle of one.
		for _ = 1, 3000 do
			s.run(0.1)
			if groan.IsPlaying and groan.Volume > 0 then
				break
			end
		end
		t.ok(groan.IsPlaying, "one came")
		s.world.load("src/client/EonVoice").say("Almost home.")
		s.run(3)
		t.ok(not groan.IsPlaying or groan.Volume == 0 or not Mix.isBusy(), "it gets out of the way")
	end)

	t.test("the wall alarm is a burst, not a loop through the whole fight", function()
		local s = setup()
		local alarm = s.world.services.SoundService.RogueSounds.Alarm
		s.set({ State = "Assault", Phase = 1, EndsAt = s.world.clock + 900 })
		s.run(1)
		t.ok(alarm.Volume > 0, "it starts")
		s.run(8)
		t.eq(alarm.Volume, 0, "and stops")
		s.round:SetAttribute("Phase", 3)
		s.run(1)
		t.ok(alarm.Volume > 0, "worse: again")
		s.run(8)
		t.eq(alarm.Volume, 0)
	end)

	t.test("everything goes through the master mix", function()
		local s = setup()
		local outputs = 0
		for _, item in s.world.services.SoundService:GetDescendants() do
			if item.ClassName == "AudioDeviceOutput" then
				outputs += 1
			end
		end
		t.eq(outputs, 1, "one way out")
	end)
end
