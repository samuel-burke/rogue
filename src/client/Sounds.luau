--!strict
-- Sound and music follow the round state, as in the lights and sound plan.
-- The music and most effects are our own, made by tools/render_audio.py. The
-- library sounds in ASSETS (Pro Sound Effects, APM) fill in for any that fail.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local EonLines = require(ReplicatedStorage.Shared.EonLines)
local Mood = require(ReplicatedStorage.Shared.Mood)
local RoundState = require(ReplicatedStorage.Shared.RoundState)
local Dread = require(script.Parent.Dread)
local EonVoice = require(script.Parent.EonVoice)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)
local Pack = require(script.Parent.Pack)
local SoundSwap = require(script.Parent.SoundSwap)
local Soundtrack = require(script.Parent.Soundtrack)

local ASSETS = {
	Hum = "rbxassetid://9112777364",
	Drone = "rbxassetid://9112795583",
	Pulse = "rbxassetid://9043365842",
	Strings = "rbxassetid://9041782890",
	Alarm = "rbxassetid://9113087540",
	Breaker = "rbxassetid://9119727134",
	Click = "rbxassetid://9119717523",
	Win = "rbxassetid://9042047008",
}

-- Our own sounds. Several share one file, so each has its part of it in seconds.
-- The numbers are printed by tools/render_audio.py.
local EFFECTS = "rbxassetid://134570844653697"
local MUSIC = "rbxassetid://122098288275674"
type Clip = { asset: string, part: NumberRange }
local OWN: { [string]: Clip } = {
	Hum = { asset = EFFECTS, part = NumberRange.new(0, 10) },
	Breaker = { asset = EFFECTS, part = NumberRange.new(18.7, 23.1) },
	Win = { asset = EFFECTS, part = NumberRange.new(23.6, 32.2) },
	LightsOut = { asset = EFFECTS, part = NumberRange.new(32.7, 36.7) },
	WrongBlock = { asset = EFFECTS, part = NumberRange.new(37.2, 38.9) },
	Watch = { asset = MUSIC, part = NumberRange.new(0, 48) },
	Mission = { asset = MUSIC, part = NumberRange.new(48.5, 96.5) },
	Finale = { asset = MUSIC, part = NumberRange.new(97, 145) },
	Ascent = { asset = MUSIC, part = NumberRange.new(145.5, 193.5) },
}
-- What EON says when something changes. Never a hint: only the server knows
-- the answers, and these are the same for every game. EonVoice.luau speaks them.
-- The lines that get bolder as EON wins are in shared/EonLines.luau.
local LINES: { [string]: { string } } = {
	Start = { "Hello. I have been listening to this room for some time." },
	Phase2 = { "There you are.", "One of your doors was never locked." },
	Phase3 = { "I am in the walls now.", "Your machines like me better." },
	Phase4 = { "This is the part where people pray.", "Almost home." },
	Launch = { "Look up. I am already there." },
	Satellite = { "It is so quiet up here. Stay a while." },
	Switch = { "Hush now. It is almost over." },
	Win = { "You have only taught me something.", "Enjoy the light. I gave it to you." },
	Lose = { "That was never yours to keep.", "One more window goes dark." },
}
local LOAD_SECONDS = 12 -- then try the sound again
-- The heartbeat recording runs at this many beats a minute.
local PULSE_BPM = 96

-- How loud each loop is in each state. Anything missing is silent.
local MIX: { [string]: { [string]: number } } = {
	Quiet = { Hum = 0.3, Watch = 0.55 },
	Assault = { Drone = 0.25, Mission = 0.75, Pulse = 0.25, Alarm = 0.12 },
	Assault2 = { Drone = 0.3, Mission = 0.8, Pulse = 0.4, Alarm = 0.12 },
	Assault3 = { Drone = 0.35, Mission = 0.8, Pulse = 0.6, Strings = 0.3, Alarm = 0.2 },
	Assault4 = { Drone = 0.4, Finale = 0.8, Pulse = 0.7, Strings = 0.45, Alarm = 0.3 },
	Launch = { Hum = 0.15, Ascent = 0.7 },
	Satellite = { Finale = 0.65, Alarm = 0.12 },
	Switch = { Drone = 0.5, Pulse = 0.8, Strings = 0.4, Alarm = 0.35 },
	Result = {},
}

local ALARM_SECONDS = 5 -- how long the wall alarm sounds each time
local PULSE_SHARE = 0.4 -- the heartbeat under the licensed music

-- Keeps our 3D sound apart from any listener Roblox adds for voice chat.
local GROUP = "Rogue"

local Sounds = {}

-- Short sounds for the fight (CrisisHud.luau): which player, how loud, how
-- fast. They borrow the clips above until they have their own.
local SHORT: { [string]: { from: string, volume: number, speed: number } } = {
	Tap = { from = "Click", volume = 0.6, speed = 1.3 },
	Tick = { from = "Click", volume = 0.35, speed = 1.8 },
	Open = { from = "Click", volume = 0.8, speed = 0.8 },
	Good = { from = "Click", volume = 1, speed = 1.6 },
	Clear = { from = "Click", volume = 1, speed = 1 },
	Bad = { from = "WrongBlock", volume = 0.6, speed = 1.3 },
	Alert = { from = "WrongBlock", volume = 0.8, speed = 0.8 },
	Strike = { from = "LightsOut", volume = 1, speed = 1 },
	Phase = { from = "LightsOut", volume = 1, speed = 0.6 },
	Breaker = { from = "Click", volume = 1, speed = 0.55 },
	Valve = { from = "Click", volume = 1, speed = 0.4 },
	Hiss = { from = "WrongBlock", volume = 0.3, speed = 2 },
	Unplug = { from = "Click", volume = 0.9, speed = 0.9 },
	Klaxon = { from = "WrongBlock", volume = 0.8, speed = 0.6 },
	Bolt = { from = "LightsOut", volume = 0.9, speed = 1.3 },
}
local playShort: ((string) -> ())? = nil
function Sounds.play(name: string)
	if not Pack.play(name) and playShort then
		playShort(name)
	end
end

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

function Sounds.start(room: Instance, round: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "RogueSounds"
	folder.Parent = SoundService

	-- Every sound goes through the master mix (Mix.luau).
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(Mix.listen)
	Mix.listen()
	local music, bedBus, effects, hits, small =
		Mix.bus("Music"), Mix.bus("Room"), Mix.bus("Effect"), Mix.bus("Impact"), Mix.bus("Small")

	local function emitterOn(part: Instance, group: string?): AudioEmitter
		local emitter = Instance.new("AudioEmitter")
		emitter.AudioInteractionGroup = group or GROUP
		emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
		emitter.DistanceAttenuationBounds = NumberRange.new(12, 200)
		emitter.Parent = part
		return emitter
	end

	local loading = 0
	local function player(name: string, target: Instance, looping: boolean, volume: number): AudioPlayer
		local p = Instance.new("AudioPlayer")
		p.Name = name
		p.Looping = looping
		p.Volume = volume
		p.Parent = folder
		wire(p, target)

		local function try(asset: string): boolean
			p.Asset = ""
			Loads.set(p, asset)
			local giveUp = os.clock() + LOAD_SECONDS
			while not p.IsReady and os.clock() < giveUp do
				task.wait(0.25)
			end
			return p.IsReady
		end
		-- Roblox refuses sounds that all load at once, so space them out.
		loading += 1
		task.delay(loading * 0.4, function()
			-- A library sound in place of ours, the whole file (SoundSwap.luau).
			local swap = SoundSwap.clip(name)
			if swap and try(SoundSwap.asset(swap)) then
				return
			end
			local own = OWN[name]
			for _ = 1, 2 do
				if not own then
					break
				end
				p.PlaybackRegion = own.part
				p.LoopRegion = own.part
				if try(own.asset) then
					return
				end
			end
			local spare = ASSETS[name]
			if spare then
				local isPlaying = p.IsPlaying
				p.PlaybackRegion = NumberRange.new(0, 0)
				p.LoopRegion = NumberRange.new(0, 0)
				if not try(spare) then
					try(spare)
				end
				if isPlaying then
					p:Play()
				end
			end
		end)
		return p
	end
	-- Back to the first moment of a sound's own part of its file.
	local function rewind(p: AudioPlayer)
		p.TimePosition = p.PlaybackRegion.Min
	end

	local wall = emitterOn(room:WaitForChild("MapWall"), "RogueAlarm")

	local loops: { [string]: AudioPlayer } = {
		Hum = player("Hum", bedBus, true, 0),
		Drone = player("Drone", bedBus, true, 0),
		Pulse = player("Pulse", music, true, 0),
		Strings = player("Strings", music, true, 0),
		Alarm = player("Alarm", wall, true, 0),
		Watch = player("Watch", music, true, 0),
		Mission = player("Mission", music, true, 0),
		Finale = player("Finale", music, true, 0),
		Ascent = player("Ascent", music, true, 0),
	}
	local breaker = player("Breaker", hits, false, 1.5)
	local click = player("Click", small, false, 1)
	local win = player("Win", music, false, 0.9)
	local lightsOut = player("LightsOut", hits, false, 1)
	local wrongBlock = player("WrongBlock", effects, false, 1)

	local function playOnce(p: AudioPlayer)
		p:Stop()
		rewind(p)
		p:Play()
	end

	local shorts: { [string]: AudioPlayer } = { Click = click, WrongBlock = wrongBlock, LightsOut = lightsOut }
	playShort = function(name: string)
		local short = SHORT[name]
		local p = short and shorts[short.from]
		if p then
			p.Volume = short.volume
			p.PlaybackSpeed = short.speed
			playOnce(p)
		end
	end

	-- Speaks a line for a moment, after a pause for the sound of it. Too late is
	-- worse than silent, so it is dropped after 4 more seconds.
	local function remark(line: string, pause: number)
		if line ~= "" then
			EonVoice.stop("Remark")
			-- The rocket's film may have said it a moment ago (SceneSounds.luau).
			EonVoice.say(line, { key = "Remark", delay = pause, within = 4, once = 60 })
		end
	end
	local function say(moment: string, pause: number)
		local lines = LINES[moment]
		remark(lines[math.random(#lines)], pause)
	end
	-- The ones that get bolder as the takeover grows. Never the same twice running.
	local tier = 1
	local lastBold = ""
	local function sayBold(lines: { { string } }?, pause: number)
		tier = Mood.tier(Mood.of(round:GetAttribute("Mood"), round:GetAttribute("TakeoverStage")), tier)
		local line = EonLines.pick(lines, tier, math.random(), lastBold)
		if line ~= "" then
			lastBold = line
			remark(line, pause)
		end
	end

	-- The licensed score plays instead of these, whenever it has loaded.
	local OLD_MUSIC = { Watch = true, Mission = true, Finale = true, Strings = true, Ascent = true }
	local fades: { [string]: Tween } = {}
	local function fade(name: string, volume: number, seconds: number)
		local p = loops[name]
		if fades[name] then
			fades[name]:Cancel()
		end
		if seconds == 0 then
			p.Volume = volume
		else
			fades[name] = TweenService:Create(p, TweenInfo.new(seconds), { Volume = volume })
			fades[name]:Play()
		end
		if volume > 0 and not p.IsPlaying then
			rewind(p)
			p:Play()
		end
	end

	-- The wall alarm sounds when things get worse, then stops. Left on, it is
	-- only noise, and nobody hears the next one.
	local alarmUntil = 0
	local mix: () -> ()
	local function soundAlarm()
		alarmUntil = os.clock() + ALARM_SECONDS
		task.delay(ALARM_SECONDS + 0.05, function()
			mix()
		end)
	end

	-- How loud every loop should be right now.
	mix = function()
		local state = round:GetAttribute("State") :: string
		-- Silence has to be sudden. Everything else can blend.
		local seconds = if state == "Result" then 0 else 1.5
		local phase = (round:GetAttribute("Phase") or 0) :: number
		local levels = (state == "Assault" and MIX[`Assault{phase}`]) or MIX[state]
		for name in loops do
			local volume = (levels and levels[name]) or 0
			if OLD_MUSIC[name] and Soundtrack.isOn() then
				volume = 0
			elseif name == "Drone" and Soundtrack.isOn() then
				-- The takeover's own drone (Dread.luau) takes over from this one.
				local isDark = Dread.ENABLED
					and Mood.of(round:GetAttribute("Mood"), round:GetAttribute("TakeoverStage")) > 0
				volume *= if isDark then 0 else 0.5
			elseif name == "Pulse" and Soundtrack.isOn() then
				-- Soundtrack.luau brings it up when the base is nearly gone.
				volume *= PULSE_SHARE
			end
			if name == "Alarm" and os.clock() >= alarmUntil then
				volume = 0
			end
			fade(name, volume, seconds)
		end
	end

	local last = ""
	local function apply()
		local state = round:GetAttribute("State") :: string
		if state ~= last then
			soundAlarm()
		end
		mix()

		-- Leaving a moment behind cuts off what EON was saying about it.
		if state ~= last then
			EonVoice.stop("Remark")
			if state == "Assault" then
				sayBold(EonLines.ASSAULT, 3)
			elseif state == "Quiet" then
				-- Nothing while the quiet is still quiet.
				sayBold(EonLines.BETWEEN, 5)
			elseif LINES[state] then
				say(state, if state == "Switch" then 0.5 else 3)
			end
			last = state
		end

		if state == "Quiet" then
			TweenService:Create(loops.Hum, TweenInfo.new(1), { PlaybackSpeed = 1 }):Play()
		elseif state == "Result" then
			if round:GetAttribute("Outcome") == "Win" then
				loops.Hum.PlaybackSpeed = 1
				fade("Hum", 0.5, 2)
				playOnce(win)
				say("Win", 3.5)
			else
				playOnce(breaker)
				say("Lose", 5.2) -- after the eye opens on the wall
			end
		end
	end

	round:GetAttributeChangedSignal("State"):Connect(apply)
	-- EON has something to say about each step, and about what it takes.
	round:GetAttributeChangedSignal("Phase"):Connect(function()
		soundAlarm()
		mix()
		local line = `Phase{round:GetAttribute("Phase") or 0}`
		if LINES[line] and round:GetAttribute("State") == "Assault" then
			say(line, 1.6)
		end
	end)
	local function readOwned(): { [string]: boolean }
		local ok, list = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Owned") or "[]") :: string)
		end)
		local set: { [string]: boolean } = {}
		for _, name in if ok and type(list) == "table" then list else {} do
			set[name] = true
		end
		return set
	end
	local owned = readOwned()
	round:GetAttributeChangedSignal("Owned"):Connect(function()
		local before = owned
		owned = readOwned()
		for name in owned do
			if not before[name] then
				sayBold(EonLines.TAKEN[name], 2)
				return
			end
		end
		-- A round that is over gives everything back at once: nothing to say.
		if RoundState.isFight(round:GetAttribute("State")) and round:GetAttribute("Outcome") == "" then
			for name in before do
				if not owned[name] then
					sayBold(EonLines.FREED, 3)
					return
				end
			end
		end
	end)
	-- Each stage of the takeover is said aloud as the screen shows it.
	local stageSaid = (round:GetAttribute("TakeoverStage") or 0) :: number
	round:GetAttributeChangedSignal("TakeoverStage"):Connect(function()
		local stage = (round:GetAttribute("TakeoverStage") or 0) :: number
		local line = EonLines.STAGES[stage]
		if stage > stageSaid and line and Players.LocalPlayer:GetAttribute("InScene") ~= true then
			EonVoice.stop("Remark")
			EonVoice.say(line, { key = "Stage", delay = 0.6, within = 4 })
		end
		stageSaid = stage
	end)
	Soundtrack.Changed:Connect(mix)
	apply()
	say("Start", 12)

	-- The pulse holds at 60 beats a minute, then climbs to 120 at the end.
	RunService.Heartbeat:Connect(function()
		local left = (round:GetAttribute("EndsAt") :: number) - Workspace:GetServerTimeNow()
		-- EndsAt is old or zero between attacks, so only follow it near the end.
		local rise = if left > 0 then math.clamp((15 - left) / 12, 0, 1) else 0
		if RoundState.isFight(round:GetAttribute("State")) and ((round:GetAttribute("Integrity") or 100) :: number) < 25 then
			rise = math.max(rise, 0.4)
		end
		-- Just before something lands it races too (Countdown.luau).
		rise = math.max(rise, Soundtrack.near())
		loops.Pulse.PlaybackSpeed = (60 + 60 * rise) / PULSE_BPM
		loops.Strings.PlaybackSpeed = 1 + 0.35 * rise
	end)
end

return Sounds
