--!strict
-- The base's short sounds, and the beds that change with the world. All of them are
-- recordings from Roblox's library (SoundSwap.luau): nothing here is generated. Each system hums its own way from where it stands, the room's hum
-- climbs with EON's phases, and a system that falls says so.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local RoundState = require(ReplicatedStorage.Shared.RoundState)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)
local SoundSwap = require(script.Parent.SoundSwap)

local GROUP = "RogueRoom" -- the consoles' beds are background (Mix.luau)
local LOAD_GAP = 0.5
local FIRST_LOAD = 1.5
local SPOTS = { POWER = "PowerHum", WATER = "WaterFlow", SILOS = "SiloBed" }
local BED_VOLUME = 0.35
local HUM_VOLUME = { 0.1, 0.14, 0.19, 0.24 }
local OWNED_NOISE, SCAR_NOISE = 0.4, 0.13 -- the crackle of a console EON has, and of one it had
local SCAR_AFTER = 1.3 -- seconds after the sound of a system coming back
local SWAP_WAIT = 12 -- seconds a recording gets to load before it is asked for again
-- What turns each console's bed off: its price paid (server/Crisis.luau).

local Pack = {}
local folder: Folder
local gains: { [AudioPlayer]: number } = {} -- library loops are not all as loud
local remix: (() -> ())? = nil

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

-- A looping player for one recording, by its name in SoundSwap.LOOPS or as `swap`.
-- Samuel, Jan 1: no generated sounds. Until a recording has loaded, and if it never
-- does, there is silence: nothing of our own steps in.
local loads = 0
local function player(target: Instance, name: string?, swap: SoundSwap.Loop?): AudioPlayer
	local lib = swap or (if name then SoundSwap.loopFor(name) else nil)
	local p = Instance.new("AudioPlayer")
	p.Looping = true
	p.Volume = 0
	p.Parent = folder
	wire(p, target)
	if not lib then
		return p
	end
	gains[p] = lib.gain
	p.PlaybackSpeed = lib.speed or 1
	loads += 1
	task.delay(FIRST_LOAD + loads * LOAD_GAP, function()
		for _ = 1, 2 do
			Loads.set(p, SoundSwap.asset(lib.id))
			if SoundSwap.waitReady(p, SWAP_WAIT) then
				break
			end
			p.Asset = ""
		end
		-- It may have been wanted while it loaded.
		if p.IsReady and remix then
			remix()
		end
	end)
	return p
end

-- True if the sound was played from here.
function Pack.play(name: string): boolean
	return SoundSwap.play(name)
end

-- A looping recording on something in the world, or flat if nil. It goes when its
-- emitter does, or when destroyed.
function Pack.loop(name: string, target: AudioEmitter?, volume: number, speed: number): AudioPlayer?
	local swap = SoundSwap.loopFor(name)
	if not swap or not folder then
		return nil
	end
	local p = Instance.new("AudioPlayer")
	p.Looping = true
	p.Volume = volume * swap.gain
	p.PlaybackSpeed = speed * (swap.speed or 1)
	p.Asset = SoundSwap.asset(swap.id)
	p.Parent = target or folder
	wire(p, target or Mix.bus("World"))
	task.spawn(function()
		while p.Parent and not p.IsReady do
			task.wait(0.05)
		end
		if p.Parent then
			p:Play()
		end
	end)
	return p
end

function Pack.start(room: Instance, round: Instance)
	folder = Instance.new("Folder")
	folder.Name = "RoguePack"
	folder.Parent = SoundService

	local function fade(p: AudioPlayer, volume: number, seconds: number)
		TweenService:Create(p, TweenInfo.new(seconds), { Volume = volume * (gains[p] or 1) }):Play()
		if volume > 0 and not p.IsPlaying then
			p.TimePosition = 0
			p:Play()
		end
	end

	local beds: { [string]: { bed: AudioPlayer, noise: AudioPlayer } } = {}
	local consoles = room:WaitForChild("Consoles")
	local function emitterOn(console: Instance): AudioEmitter
		local emitter = Instance.new("AudioEmitter")
		emitter.AudioInteractionGroup = GROUP
		emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
		emitter.DistanceAttenuationBounds = NumberRange.new(5, 90)
		emitter.Parent = console
		return emitter
	end
	for site, name in SPOTS do
		local emitter = emitterOn(consoles:WaitForChild(site))
		beds[site] = {
			bed = player(emitter, name),
			noise = player(emitter, "Static"),
		}
	end
	-- FOOD and AVIATION have beds of their own.
	for site, info in SoundSwap.beds() do
		local console = consoles:WaitForChild(site, 2) -- made with the others, so a short wait
		if console then
			local emitter = emitterOn(console)
			beds[site] = {
				bed = player(emitter, nil, info),
				noise = player(emitter, "Static"),
			}
		end
	end
	local hums: { AudioPlayer } = {}
	for index = 1, 4 do
		hums[index] = player(Mix.bus("Room"), "Hum" .. index)
	end

	local owned: { [string]: boolean } = {}
	-- Won back but weak until a new game (Scarred, server/Crisis.luau).
	local scars: { [string]: boolean } = {}
	local function mix()
		local state = round:GetAttribute("State")
		local isSilent = state == "Result"
		local phase = if RoundState.isFight(state) then (round:GetAttribute("Phase") or 0) :: number else 0
		local now = Workspace:GetServerTimeNow()
		for index, p in hums do
			fade(p, if index == phase then HUM_VOLUME[index] else 0, 1.5)
		end
		for site, bed in beds do
			-- No power, no hum.
			local isOff = site == "POWER" and ((round:GetAttribute("Blackout") or 0) :: number) > now
			local isOwned = owned[site] == true
			fade(bed.bed, if isSilent or isOff or isOwned then 0 else BED_VOLUME, 0.6)
			-- It never goes quite clean again.
			local noise = if isOwned then OWNED_NOISE elseif scars[site] then SCAR_NOISE else 0
			fade(bed.noise, if isSilent then 0 else noise, 0.3)
		end
	end

	local function readScars()
		local ok, list = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Scarred") or "[]") :: string)
		end)
		scars = {}
		for _, site in if ok and type(list) == "table" then list else {} do
			scars[site] = true
		end
	end
	round:GetAttributeChangedSignal("Scarred"):Connect(function()
		readScars()
		mix()
	end)
	readScars()
	round:GetAttributeChangedSignal("Owned"):Connect(function()
		local ok, list = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Owned") or "[]") :: string)
		end)
		local fresh: { [string]: boolean } = {}
		local gained, lost = false, false
		for _, name in if ok then list else {} do
			fresh[name] = true
			gained = gained or not owned[name]
		end
		for name in owned do
			lost = lost or not fresh[name]
		end
		owned = fresh
		if gained then
			Pack.play("Taken")
		elseif lost and round:GetAttribute("State") ~= "Result" then
			Pack.play("Freed")
			task.delay(SCAR_AFTER, Pack.play, "Scar")
		end
		mix()
	end)
	for _, name in { "State", "Phase" } do
		round:GetAttributeChangedSignal(name):Connect(mix)
	end
	round:GetAttributeChangedSignal("Blackout"):Connect(function()
		mix()
		local left = ((round:GetAttribute("Blackout") or 0) :: number) - Workspace:GetServerTimeNow()
		if left > 0 then
			task.delay(left + 0.1, mix)
		end
	end)
	remix = mix
	-- The beds need their file first.
	task.delay(FIRST_LOAD + loads * LOAD_GAP + 2, mix)
	mix()
	-- The library's short sounds load after all of ours (SoundSwap.luau).
	SoundSwap.start(folder, FIRST_LOAD + (loads + 1) * LOAD_GAP)
end

return Pack
