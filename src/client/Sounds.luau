--!strict
-- Sound and music follow the round state, as in the lights and sound plan.
-- Every asset is from the Pro Sound Effects or APM libraries on Roblox.

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local ASSETS = {
	Hum = "rbxassetid://9112777364",
	Drone = "rbxassetid://9112795583",
	Pulse = "rbxassetid://9043365842",
	Strings = "rbxassetid://9041782890",
	Alarm = "rbxassetid://9113087540",
	Phone = "rbxassetid://9117305259",
	Breath = "rbxassetid://9113586144",
	Breaker = "rbxassetid://9119727134",
	Click = "rbxassetid://9119717523",
	Win = "rbxassetid://9042047008",
}

-- Our own sounds, made by tools/render_audio.py from the files in audio/.
-- Each starts working once its Roblox asset ID is filled in. Until then the
-- library sound above plays, or nothing if there is no match.
local OWN: { [string]: string } = {
	Hum = "", -- hum_loop.wav
	Phone = "", -- phone.wav
	Breath = "", -- breath.wav
	Breaker = "", -- blackout.wav
	Win = "", -- win.wav
	Score = "", -- score.wav
	LightsOut = "", -- lights_out.wav
	WrongBlock = "", -- wrong_block.wav
	FrontDoor = "", -- eon_front_door.wav
}
local function isOwn(name: string): boolean
	return OWN[name] ~= nil and OWN[name] ~= ""
end
-- The score is written to the clock: its first second is 1:00 left.
local SCORE_SECONDS = 60
local SCORE_VOLUME = 0.9
-- The score has its own versions of these, so they stay quiet under it.
local IN_SCORE = { Drone = true, Pulse = true, Strings = true }

-- The heartbeat recording runs at this many beats a minute.
local PULSE_BPM = 96

-- How loud each loop is in each state. Anything missing is silent.
local MIX: { [string]: { [string]: number } } = {
	Quiet = { Hum = 0.5 },
	Order = { Hum = 0.5, Drone = 0.2 },
	Alert = { Hum = 0.5, Drone = 0.35 },
	Hunt = { Hum = 0.3, Drone = 0.5, Pulse = 0.6 },
	Losing = { Drone = 0.6, Pulse = 1, Strings = 0.5, Alarm = 0.35 },
	Plant = { Hum = 0.2, Drone = 0.5, Pulse = 0.35 },
	Launch = { Hum = 0.3, Drone = 0.25, Strings = 0.3 },
	Finale = { Drone = 0.6, Pulse = 0.9, Strings = 0.25, Alarm = 0.15 },
	Satellite = { Drone = 0.6, Pulse = 0.9, Strings = 0.25, Alarm = 0.15 },
	Trap = { Hum = 0.2, Drone = 0.6, Pulse = 0.5 },
	Silence = {},
	Result = {},
}

-- Keeps our 3D sound apart from any listener Roblox adds for voice chat.
local GROUP = "Rogue"

local Sounds = {}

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

	local output = Instance.new("AudioDeviceOutput")
	output.Parent = folder

	local function attachListener()
		local camera = Workspace.CurrentCamera
		if camera and not camera:FindFirstChild("RogueListener") then
			local listener = Instance.new("AudioListener")
			listener.Name = "RogueListener"
			listener.AudioInteractionGroup = GROUP
			listener.Parent = camera
			wire(listener, output)
		end
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(attachListener)
	attachListener()

	local function emitterOn(part: Instance): AudioEmitter
		local emitter = Instance.new("AudioEmitter")
		emitter.AudioInteractionGroup = GROUP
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
		-- Roblox refuses sounds that all load at once, so space them out.
		local asset = if isOwn(name) then OWN[name] else ASSETS[name]
		if asset then
			loading += 1
			task.delay(loading * 0.4, function()
				p.Asset = asset
			end)
		end
		return p
	end

	local speaker = emitterOn(room:WaitForChild("Speaker"))
	local stations = room:WaitForChild("Stations")
	-- The phone moves to whichever station is hit.
	local phoneSpot = emitterOn(room:WaitForChild("TableScreen"))
	local wall = emitterOn(room:WaitForChild("MapWall"))

	local loops: { [string]: AudioPlayer } = {
		Hum = player("Hum", output, true, 0),
		Drone = player("Drone", output, true, 0),
		Pulse = player("Pulse", output, true, 0),
		Strings = player("Strings", output, true, 0),
		Alarm = player("Alarm", wall, true, 0),
	}
	local phone = player("Phone", phoneSpot, false, 0.8)
	local breath = player("Breath", output, false, 1)
	local breaker = player("Breaker", output, false, 1.5)
	if not isOwn("Breaker") then
		breaker.PlaybackSpeed = 0.5
	end
	local click = player("Click", output, false, 1)
	local win = player("Win", output, false, 0.9)
	local score = player("Score", output, false, SCORE_VOLUME)
	local lightsOut = player("LightsOut", output, false, 1)
	local wrongBlock = player("WrongBlock", output, false, 1)
	local frontDoor = player("FrontDoor", speaker, false, 1.5)

	local voice = Instance.new("AudioTextToSpeech")
	voice.Name = "EON"
	voice.VoiceId = "2"
	voice.Pitch = -3
	voice.Speed = 0.85
	voice.Volume = 2
	voice.Parent = folder
	wire(voice, speaker)

	local taunt = voice:Clone()
	taunt.Name = "EonTaunt"
	taunt:ClearAllChildren()
	taunt.Text = "Thank you for the satellite."
	taunt.Parent = folder
	wire(taunt, speaker)
	-- After everything else, so it does not hit the loading limit.
	task.delay(9, function()
		taunt:LoadAsync()
	end)

	local function playOnce(p: AudioPlayer)
		p:Stop()
		p.TimePosition = 0
		p:Play()
	end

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
			p.TimePosition = 0
			p:Play()
		end
	end

	local function apply()
		local state = round:GetAttribute("State") :: string
		-- Silence has to be sudden. Everything else can blend.
		local seconds = if state == "Silence" or state == "Result" then 0 else 1.5
		for name in loops do
			local volume = (MIX[state] and MIX[state][name]) or 0
			if isOwn("Score") and IN_SCORE[name] and (state == "Hunt" or state == "Losing") then
				volume = 0
			end
			fade(name, volume, seconds)
		end

		if state ~= "Alert" then
			phone:Stop()
		end
		if state ~= "Silence" then
			breath:Stop()
		end
		if state ~= "Hunt" and state ~= "Losing" then
			voice:Pause()
		end

		if state == "Quiet" or state == "Order" then
			loops.Hum.PlaybackSpeed = 1
		elseif state == "Alert" then
			-- The hum drops a note.
			TweenService:Create(loops.Hum, TweenInfo.new(1), { PlaybackSpeed = 0.84 }):Play()
			phoneSpot.Parent = stations:WaitForChild(round:GetAttribute("Station") :: string)
				:WaitForChild("Lamp")
			playOnce(phone)
			if isOwn("LightsOut") then
				playOnce(lightsOut)
			end
		elseif state == "Hunt" then
			local line = round:GetAttribute("EonLine")
			if line and line ~= "" then
				voice.TimePosition = 0
				voice:Play()
			end
		elseif state == "Silence" then
			playOnce(breath)
		elseif state == "Result" then
			if round:GetAttribute("Outcome") == "Win" then
				loops.Hum.PlaybackSpeed = 1
				fade("Hum", 0.5, 2)
				playOnce(win)
			else
				playOnce(breaker)
			end
		end
	end

	-- Make the voice line early, so it is ready when the hunt starts.
	local function loadLine()
		local line = round:GetAttribute("EonLine")
		if line and line ~= "" then
			voice.Text = line
			task.spawn(function()
				-- Roblox only makes a few spoken lines a minute, so ask again.
				for _ = 1, 4 do
					voice:LoadAsync()
					if voice.IsLoaded or voice.Text ~= line then
						return
					end
					task.wait(15)
				end
			end)
		end
	end

	round:GetAttributeChangedSignal("EonLine"):Connect(loadLine)
	round:GetAttributeChangedSignal("State"):Connect(apply)
	round:GetAttributeChangedSignal("OrderResult"):Connect(function()
		local result = round:GetAttribute("OrderResult")
		if result == "" or result == "Missed" then
			return
		end
		playOnce(click)
		if result == "Fooled" then
			taunt.TimePosition = 0
			taunt:Play()
		end
	end)
	round:GetAttributeChangedSignal("Blocked"):Connect(function()
		if round:GetAttribute("Blocked") ~= "[]" then
			playOnce(click)
		end
	end)
	round:GetAttributeChangedSignal("WrongBlocks"):Connect(function()
		-- The first mistake gets an answer from EON. The second ends it.
		if round:GetAttribute("WrongBlocks") == 1 then
			if isOwn("WrongBlock") then
				playOnce(wrongBlock)
			end
			if isOwn("FrontDoor") then
				playOnce(frontDoor)
			end
		end
	end)
	loadLine()
	apply()

	-- Keeps the score on the clock, even when a mistake takes time away.
	local function followScore(left: number)
		local state = round:GetAttribute("State")
		local at = SCORE_SECONDS - left
		local isOn = isOwn("Score")
			and (state == "Alert" or state == "Hunt" or state == "Losing")
			and at >= 0
			and at < SCORE_SECONDS - 3
		if not isOn then
			if score.IsPlaying then
				score:Stop()
			end
		elseif score.IsReady then
			if not score.IsPlaying then
				score.TimePosition = at
				score:Play()
			elseif math.abs(score.TimePosition - at) > 0.5 then
				score.TimePosition = at
			end
		end
	end

	-- The pulse holds at 60 beats a minute, then climbs to 120 at the end.
	RunService.Heartbeat:Connect(function()
		local left = (round:GetAttribute("EndsAt") :: number) - Workspace:GetServerTimeNow()
		followScore(left)
		-- EndsAt is old or zero between attacks, so only follow it near the end.
		local rise = if left > 0 then math.clamp((15 - left) / 12, 0, 1) else 0
		loops.Pulse.PlaybackSpeed = (60 + 60 * rise) / PULSE_BPM
		loops.Strings.PlaybackSpeed = 1 + 0.35 * rise
	end)
end

return Sounds
