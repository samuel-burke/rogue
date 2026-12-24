--!strict
-- The sound under everything that never goes back to clear. As EON's takeover
-- grows, a deep machine drone comes up from nothing and stays, through the
-- quiet, the assault and a win, and the building starts to groan. It only goes
-- silent where the whole game does: the Silence before the end of a case, and
-- the cut to black after a loss. How loud comes from shared/Mood.luau.
--
-- Both are recordings from Pro Sound Effects, as in SoundSwap.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Mood = require(ReplicatedStorage.Shared.Mood)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)
local SoundSwap = require(script.Parent.SoundSwap)

local Dread = {}
-- Set to false for no drone and no groans.
Dread.ENABLED = true

-- Reactor Start Low Pitch Throbbing Drone 4 (SFX), 1:08: a low throb with far
-- off groans and metal in it.
local BED = 9118069484
-- Metal Creaks Interior Warehouse 1 (SFX), 0:40: rattles and booms in a big
-- room. Each groan is a few seconds of it, from a different place.
local GROANS = 9116553418
local GROAN_STARTS = { 0, 8, 16, 24, 32 }
local GROAN_SECONDS = 6
local GROAN_VOLUME = 0.3 -- at its loudest. Tune by ear
local GROAN_CUT = 0.35 -- seconds to get out of the way of EON or an alarm
-- The building only speaks when little else does.
local CALM: { [string]: boolean } = { Quiet = true, Order = true }
local FIGHT_SHARE = 0.5 -- how much of the drone is left under an assault's music
local BED_GAIN = 1 -- times the volume from Mood.bed. Tune by ear
local RISE_SECONDS, FALL_SECONDS = 6, 10 -- it comes up faster than it goes
local LOAD_AFTER = 22 -- after the sounds that are needed first
local TICK = 0.2

local started = false

function Dread.start(round: Instance)
	if started or not Dread.ENABLED or not SoundSwap.ENABLED then
		return
	end
	started = true

	local folder = Instance.new("Folder")
	folder.Name = "RogueDread"
	folder.Parent = SoundService
	local output = Mix.bus("Room")
	local function player(name: string, id: number, looping: boolean, after: number): AudioPlayer
		local p = Instance.new("AudioPlayer")
		p.Name = name
		p.Looping = looping
		p.Volume = 0
		p.Parent = folder
		local wire = Instance.new("Wire")
		wire.SourceInstance = p
		wire.TargetInstance = output
		wire.Parent = output
		task.delay(after, function()
			Loads.set(p, SoundSwap.asset(id))
		end)
		return p
	end
	local bed = player("Bed", BED, true, LOAD_AFTER)
	local groan = player("Groan", GROANS, false, LOAD_AFTER + 1)

	local goal = 0
	local groanAt = os.clock() + 30
	local groanTurn = 0

	local function moodNow(): number
		return Mood.of(round:GetAttribute("Mood"), round:GetAttribute("TakeoverStage"))
	end
	-- Where the game itself goes silent.
	local function isSilent(): boolean
		local state = round:GetAttribute("State")
		return state == "Silence" or (state == "Result" and round:GetAttribute("Outcome") ~= "Win")
	end

	local function set(volume: number, seconds: number)
		if volume ~= goal then
			goal = volume
			TweenService:Create(bed, TweenInfo.new(seconds), { Volume = volume }):Play()
		end
	end

	local function speak(volume: number)
		groanTurn = groanTurn % #GROAN_STARTS + 1
		groan:Stop()
		groan.TimePosition = GROAN_STARTS[groanTurn]
		groan.PlaybackSpeed = 0.85 + math.random() * 0.1
		TweenService:Create(groan, TweenInfo.new(0.8), { Volume = volume }):Play()
		groan:Play()
		local mine = groanTurn
		task.delay(GROAN_SECONDS, function()
			if groanTurn == mine then
				TweenService:Create(groan, TweenInfo.new(2), { Volume = 0 }):Play()
				task.delay(2, function()
					if groanTurn == mine then
						groan:Stop()
					end
				end)
			end
		end)
	end

	local function hushGroan()
		groanTurn = groanTurn % #GROAN_STARTS + 1
		local mine = groanTurn
		TweenService:Create(groan, TweenInfo.new(GROAN_CUT), { Volume = 0 }):Play()
		task.delay(GROAN_CUT, function()
			if groanTurn == mine then
				groan:Stop()
			end
		end)
	end

	local tickAt = 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock < tickAt then
			return
		end
		tickAt = clock + TICK
		if isSilent() then
			set(0, 0.05)
			groan.Volume = 0
			return
		end
		local mood = moodNow()
		local state = round:GetAttribute("State") :: string
		local volume = Mood.bed(mood) * BED_GAIN * (if CALM[state] or state == "Result" then 1 else FIGHT_SHARE)
		if bed.IsReady and volume > 0 and not bed.IsPlaying then
			bed:Play()
		end
		if bed.IsReady then
			set(volume, if volume > goal then RISE_SECONDS else FALL_SECONDS)
		end
		local every = Mood.groanEvery(mood)
		local canGroan = CALM[state] and not Mix.isBusy()
		if groan.IsPlaying and not canGroan then
			hushGroan()
		elseif every and canGroan and clock >= groanAt and groan.IsReady and Mix.allow("Groan", "Room", GROAN_SECONDS) then
			groanAt = clock + every * (0.7 + 0.6 * math.random())
			speak(GROAN_VOLUME * (0.4 + 0.6 * mood))
		end
	end)
end

return Dread
