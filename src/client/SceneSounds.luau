--!strict
-- What is heard in the cutscenes. The cues are in shared/SceneCues.luau.
--
-- These play by themselves already, with today's words on black, from what the
-- server shares: the opening, the endings, the first time each system falls,
-- and takeover stages 3 to 5. When the pictures come, change nothing here: use
-- SceneCues.plan for the camera and the two stay together.
--
-- The rocket's film is started by the camera, a shot at a time:
--   SceneSounds.shot("Launch", 1)   and so on, as each shot begins
--   SceneSounds.stop()              when it ends or is skipped
--
-- So are the ones between two days (shared/Days.luau), from the list of shots:
--   SceneSounds.day(film.shots, 1)   and so on, then SceneSounds.stop()
--
-- A film quiets the room and the game's own music while it runs. The short ones
-- on the wall take their turn with everything else (Mix.luau).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local SceneCues = require(ReplicatedStorage.Shared.SceneCues)
local EonVoice = require(script.Parent.EonVoice)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)
local SoundSwap = require(script.Parent.SoundSwap)
local Soundtrack = require(script.Parent.Soundtrack)

local SceneSounds = {}
-- Set to false for scenes with no sound of their own, as before.
SceneSounds.ENABLED = true

local FADE_OUT = 0.3
local LOOP_FADE = 0.8 -- a loop coming in or going
local MUSIC_IN, MUSIC_OUT = 1.5, 2
local END_FADE = 1.2
local EON_AFTER = 3 -- seconds of quiet before a line of EON's in a shot
local FIRST_LOAD, LATER_LOAD, LOAD_GAP = 1, 45, 0.45 -- the opening comes at once
local HELD = 0.5 -- the hold on the mix is renewed this often

type Voice = { player: AudioPlayer, turn: number }
local voices: { [string]: { Voice } } = {}
local nextTake: { [string]: number } = {}
local loops: { [string]: Voice } = {} -- by sound, the ones that are on
local score: { voice: Voice, volume: number }? = nil

local started = false
local film: SceneCues.Scene? = nil -- the one that has the screen
local dayShots: any = nil -- the night or morning that has it, if one does
local DAY_FILM: SceneCues.Scene = { isFilm = true, shots = {} } -- stands for any of them
local run = 0 -- goes up with every scene and every end of one
local shotRun = 0

local function fade(voice: Voice, volume: number, seconds: number, stops: boolean)
	voice.turn += 1
	local turn = voice.turn
	TweenService:Create(voice.player, TweenInfo.new(seconds), { Volume = volume }):Play()
	if stops then
		task.delay(seconds, function()
			if voice.turn == turn then
				voice.player:Stop()
			end
		end)
	end
end

-- A take of this sound that has loaded: a free one if there is one.
local function pick(name: string): Voice?
	local list = voices[name] or {}
	local from = nextTake[name] or 0
	local busy: Voice? = nil
	for step = 1, #list do
		local index = (from + step - 1) % #list + 1
		local voice = list[index]
		if voice.player.IsReady then
			if not voice.player.IsPlaying then
				nextTake[name] = index
				return voice
			end
			busy = busy or voice
		end
	end
	return busy
end

local function fire(cue: SceneCues.Cue)
	local sound = SceneCues.SOUNDS[cue.sound]
	local voice = pick(cue.sound)
	if not voice then
		return
	end
	local p = voice.player
	local volume = sound.volume * (cue.share or 1)
	local isMusic = sound.bus == "Music"
	if isMusic and score then
		fade(score.voice, 0, MUSIC_OUT, true)
		score = nil
	end
	voice.turn += 1
	local turn = voice.turn
	p:Stop()
	p.TimePosition = sound.from or 0
	local speed = (sound.speed or 1) * (cue.speed or 1)
	p.PlaybackSpeed = speed
	local rise = if isMusic then MUSIC_IN elseif sound.loop then LOOP_FADE else 0
	if rise > 0 then
		p.Volume = 0
	end
	-- With no rise this ends a fade that is still running.
	TweenService:Create(p, TweenInfo.new(rise), { Volume = volume }):Play()
	p:Play()
	if sound.bus == "Impact" then
		Mix.hold("Impact", 1)
	end
	if isMusic then
		score = { voice = voice, volume = sound.volume }
	elseif sound.loop then
		loops[cue.sound] = voice
		return
	end
	local cut = sound.cut
	if cue.speedTo then
		TweenService:Create(p, TweenInfo.new(cut or 2), { PlaybackSpeed = cue.speedTo }):Play()
	end
	if cut then
		task.delay(cut, function()
			if voice.turn == turn and p.IsPlaying then
				fade(voice, 0, FADE_OUT, true)
			end
		end)
	end
end

local function endLoops(names: { string })
	for _, name in names do
		local voice = loops[name]
		if voice then
			loops[name] = nil
			fade(voice, 0, LOOP_FADE, true)
		end
	end
end

local function setMusic(what: string | number)
	local now = score
	if type(what) == "number" then
		if now then
			fade(now.voice, now.volume * what, MUSIC_OUT, false)
		end
		return
	end
	if now then
		fade(now.voice, 0, MUSIC_OUT, true)
		score = nil
	end
	if what == "Back" then
		Soundtrack.yield(false)
	end
end

-- The room and the game's music are out of the way for as long as a film runs.
local function holdRoom(mine: number, scene: SceneCues.Scene)
	Soundtrack.yield(true)
	task.spawn(function()
		while run == mine do
			Mix.hold("Film", HELD * 2)
			if not scene.keepsWorld then
				Mix.hold("Dark", HELD * 2)
			end
			task.wait(HELD)
		end
	end)
end

-- Ends the scene's sound: at its end, or because this player skipped it.
function SceneSounds.stop(seconds: number?)
	if not film then
		return
	end
	film = nil
	dayShots = nil
	run += 1
	shotRun += 1
	local out = seconds or END_FADE
	for name, voice in loops do
		loops[name] = nil
		fade(voice, 0, out, true)
	end
	for _, list in voices do
		for _, voice in list do
			if voice.player.IsPlaying then
				fade(voice, 0, out, true)
			end
		end
	end
	score = nil
	EonVoice.speaker("Room")
	Mix.hold("Film", 0)
	Mix.hold("Dark", 0)
	Soundtrack.yield(false)
end

local function playShot(scene: SceneCues.Scene, shot: SceneCues.Shot)
	local mine = shotRun
	if shot.stop then
		endLoops(shot.stop)
	end
	if shot.music then
		setMusic(shot.music)
	end
	if scene.isFilm then
		EonVoice.speaker(shot.speaker or "Room")
	end
	if shot.eon then
		EonVoice.say(shot.eon, { key = "Scene", delay = shot.eonAfter or EON_AFTER, once = 120 })
	end
	for _, cue in shot.cues do
		task.delay(cue.at, function()
			if shotRun == mine then
				fire(cue)
			end
		end)
	end
end

local function takeScreen(scene: SceneCues.Scene)
	SceneSounds.stop(0.2)
	film = scene
	run += 1
	holdRoom(run, scene)
end

-- The same for a night or a morning. `shots` is the film's own list, the same
-- table each time, so a new one is known for what it is.
function SceneSounds.day(shots: { { picture: string } }, index: number)
	local each = shots[index]
	local shot = each and SceneCues.PICTURES[each.picture]
	if not shot or not started then
		return
	end
	if film ~= DAY_FILM or dayShots ~= shots then
		takeScreen(DAY_FILM)
		dayShots = shots
	end
	shotRun += 1
	playShot(DAY_FILM, shot)
end

-- Plays what goes with one shot. Call it as the shot begins. What the last shot
-- had left to play is dropped, and its loops go on until one is told to stop.
function SceneSounds.shot(name: string, index: number)
	local scene = SceneCues.SCENES[name]
	local shot = scene and scene.shots[index]
	if not shot or not started then
		return
	end
	if scene.isFilm then
		if film ~= scene then
			takeScreen(scene)
		end
		shotRun += 1
	elseif film or not Mix.allow(name, "Effect", shot.seconds) then
		return -- a film is on, or there is too much going on already
	end
	playShot(scene, shot)
end

-- LOADING ------------------------------------------------------------------------

local function load()
	local folder = Instance.new("Folder")
	folder.Name = "RogueSceneSounds"
	folder.Parent = SoundService
	local order: { string } = {}
	local early = 0
	local function add(scene: SceneCues.Scene)
		for _, shot in scene.shots do
			for _, cue in shot.cues do
				if not table.find(order, cue.sound) then
					table.insert(order, cue.sound)
				end
			end
		end
	end
	add(SceneCues.SCENES.Opening)
	early = #order
	for _, scene in SceneCues.SCENES do
		add(scene)
	end
	local count, late = 0, 0
	for index, name in order do
		local sound = SceneCues.SOUNDS[name]
		voices[name] = {}
		for _ = 1, sound.voices or 1 do
			for _, id in sound.ids do
				local p = Instance.new("AudioPlayer")
				p.Name = name
				p.Volume = 0
				if sound.loop then
					p.Looping = true
					if sound.from and sound.cut then
						local part = NumberRange.new(sound.from, sound.from + sound.cut)
						p.PlaybackRegion = part
						p.LoopRegion = part
					end
				end
				p.Parent = folder
				local wire = Instance.new("Wire")
				wire.SourceInstance = p
				wire.TargetInstance = Mix.bus(sound.bus)
				wire.Parent = p
				table.insert(voices[name], { player = p, turn = 0 })
				local at
				if index <= early then
					at = FIRST_LOAD + count * LOAD_GAP
					count += 1
				else
					at = LATER_LOAD + late * LOAD_GAP
					late += 1
				end
				task.delay(at, function()
					Loads.set(p, SoundSwap.asset(id), index <= early)
				end)
			end
		end
	end
end

-- WHEN THEY PLAY -----------------------------------------------------------------

-- True while the story has the whole screen of this player (StoryScreens.luau).
local function isShown(): boolean
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local scene = gui and gui:FindFirstChild("StoryScene")
	local skip = scene and scene:FindFirstChild("Skip", true)
	return not (skip and skip:IsA("GuiObject")) or skip.Visible
end

local function followStory(round: Instance)
	local turn = 0
	local function apply()
		turn += 1
		local mine = turn
		local shared = round:GetAttribute("Scene")
		if type(shared) ~= "string" or shared == "" then
			-- The opening has two shots after its words, and a night or a morning is
			-- not the story's to end. Any other scene is over.
			if film and film ~= SceneCues.SCENES.Opening and film ~= DAY_FILM then
				SceneSounds.stop()
			end
			return
		end
		local ok, scene = pcall(function()
			return HttpService:JSONDecode(shared)
		end)
		if not ok or type(scene) ~= "table" or type(scene.lines) ~= "table" then
			return
		end
		local name = SceneCues.nameOf(scene.kind, scene.lines)
		if not name then
			return
		end
		local plan = SceneCues.plan(name, scene.lines)
		local function now(): number
			return Workspace:GetServerTimeNow() - scene.startsAt
		end
		task.spawn(function()
			task.wait(0.2) -- the screen comes up first
			for i, step in plan do
				-- Somebody who joins late starts at the shot that is on.
				if now() < step.at + step.seconds - 0.8 then
					while now() < step.at do
						task.wait(0.05)
						if mine ~= turn or not isShown() then
							break
						end
					end
					if mine ~= turn or not isShown() then
						break
					end
					SceneSounds.shot(name, step.shot)
				end
				if i == #plan then
					local ends = step.at + step.seconds
					while now() < ends and mine == turn and isShown() do
						task.wait(0.05)
					end
					if now() >= ends - 0.5 and name == "Opening" then
						-- The way in: the yard, then the hall (Cinema.luau).
						local shots = SceneCues.SCENES.Opening.shots
						for after = step.shot + 1, #shots do
							SceneSounds.shot(name, after)
							task.wait(shots[after].seconds)
						end
						SceneSounds.stop(3)
						return
					end
				end
			end
			SceneSounds.stop(if isShown() then nil else 0.6)
		end)
	end
	round:GetAttributeChangedSignal("Scene"):Connect(apply)
	apply()
end

local function followTakeover(round: Instance)
	local function isBusy(): boolean
		local scene = round:GetAttribute("Scene")
		return type(scene) == "string" and scene ~= ""
	end
	local fallen: { [string]: boolean } = {} -- each one once a game
	round:GetAttributeChangedSignal("Owned"):Connect(function()
		local ok, list = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Owned") or "[]") :: string)
		end)
		for _, name in if ok and type(list) == "table" then list else {} do
			if type(name) == "string" and not fallen[name] then
				fallen[name] = true
				SceneSounds.shot(`Fall{name}`, 1)
			end
		end
	end)
	-- The silo's doors, as the wall shows them (WallScenes.luau).
	local wasOpen = false
	round:GetAttributeChangedSignal("Silo"):Connect(function()
		local isOpen = string.find((round:GetAttribute("Silo") or "") :: string, '"Open"', 1, true) ~= nil
		if isOpen and not wasOpen and not isBusy() then
			SceneSounds.shot("FallSILOS", 1)
		end
		wasOpen = isOpen
	end)
	local reached = (round:GetAttribute("TakeoverStage") or 0) :: number
	round:GetAttributeChangedSignal("TakeoverStage"):Connect(function()
		local stage = (round:GetAttribute("TakeoverStage") or 0) :: number
		if stage == 0 then
			table.clear(fallen) -- a new game
		elseif stage > reached and not isBusy() and round:GetAttribute("DayFilm") == nil then
			-- Once rounds are days, the next morning shows it instead.
			SceneSounds.shot(`Stage{stage}`, 1)
		end
		reached = stage
	end)
end

function SceneSounds.start(round: Instance)
	if started or not SceneSounds.ENABLED or not SoundSwap.ENABLED then
		return
	end
	started = true
	load()
	followStory(round)
	followTakeover(round)
end

return SceneSounds
