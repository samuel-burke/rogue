--!strict
-- The base's own sound pack: every short sound, and the beds that change with
-- the world. Each system hums its own way from where it stands, the room's hum
-- climbs with EON's phases, and a system that falls says so.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)
local Regions = require(script.Parent.PackRegions)
local SoundSwap = require(script.Parent.SoundSwap)

local GROUP = "RogueRoom" -- the consoles' beds are background (Mix.luau)
local VOICES = 6 -- short sounds that can overlap
local LOAD_GAP = 0.5
local FIRST_LOAD = 1.5
local SPOTS = { POWER = "PowerHum", WATER = "WaterFlow", SILOS = "SiloBed" }
local BED_VOLUME = 0.35
local HUM_VOLUME = { 0.1, 0.14, 0.19, 0.24 }
local STAND_IN: { [string]: string } = { Launch = "Hiss", Splash = "Bolt", Count = "Thunk", Scar = "Buzz", Siren = "Klaxon",
	Ring = "Klaxon", CallTrue = "Good", CallFake = "Bad", LineDead = "Tap", TraceUp = "Good", TraceDown = "Bad", Found = "Clear", Shot = "Strike" }
local LOOP_STAND_IN: { [string]: string } = { Spray = "Wind", Gale = "Wind", NestHum = "Hum3", RadioTalk = "Static" }
local OWNED_NOISE, SCAR_NOISE = 0.4, 0.13 -- the crackle of a console EON has, and of one it had
local SCAR_AFTER = 1.3 -- seconds after the sound of a system coming back
local LEVEL: { [string]: number } = { Tap = 0.5, Tick = 0.35, Open = 0.6, Phase = 1.2, Taken = 1.2, Strike = 1.1, Launch = 0.5, Splash = 0.7, Count = 0.4 }
local SWAP_WAIT = 12 -- seconds a library loop gets to load before our own plays
-- What turns each console's bed off: its price paid (server/Crisis.luau).
local OFF: { [string]: string } = { POWER = "Blackout", WATER = "Heat", SILOS = "Blind", FOOD = "Ration", AVIATION = "Grounded" }

local Pack = {}
local voices: { AudioPlayer } = {}
local turn = 0
local folder: Folder
local gains: { [AudioPlayer]: number } = {} -- library loops are not all as loud
local remix: (() -> ())? = nil

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

local function useRegion(p: AudioPlayer, region: NumberRange)
	p.PlaybackRegion = region
	p.LoopRegion = region
end

-- `name` is the part of the pack it plays. A library loop (SoundSwap.luau) is
-- tried first, and our own part plays if that one does not load, at
-- `spareGain` times its usual volume.
local loads = 0
local function player(
	target: Instance,
	name: string?,
	looping: boolean,
	swap: SoundSwap.Loop?,
	spareGain: number?
): AudioPlayer
	local region = if name then Regions.sounds[name] else nil
	local lib = swap or (if name then SoundSwap.loopFor(name) else nil)
	local p = Instance.new("AudioPlayer")
	p.Looping = looping
	p.Volume = 0
	p.Parent = folder
	wire(p, target)
	if region and not lib then
		useRegion(p, region)
	end
	if lib then
		gains[p] = lib.gain
	end
	loads += 1
	task.delay(FIRST_LOAD + loads * LOAD_GAP, function()
		if not lib then
			Loads.set(p, Regions.asset)
			return
		end
		Loads.set(p, SoundSwap.asset(lib.id))
		local isReady = SoundSwap.waitReady(p, SWAP_WAIT)
		if not isReady then
			p:Stop()
			p.Asset = ""
			if not region then
				return -- nothing of ours to fall back on: silent, as before
			end
			gains[p] = spareGain
			useRegion(p, region)
			p.Asset = Regions.asset
			isReady = SoundSwap.waitReady(p, SWAP_WAIT)
		end
		-- It may have been wanted while it loaded.
		if isReady and remix then
			remix()
		end
	end)
	return p
end

-- True if the sound was played from here.
function Pack.play(name: string): boolean
	-- The library sound, once loaded (SoundSwap.luau).
	if SoundSwap.play(name) then
		return true
	end
	-- Sounds the pack has no part for borrow one until the library file loads.
	local region = Regions.sounds[name] or Regions.sounds[STAND_IN[name] or ""]
	if not region or #voices == 0 then
		return false
	end
	-- Handled, but left out: too much is sounding already (Mix.luau).
	if not Mix.allow(name, "Effect", (region.Max - region.Min)) then
		return true
	end
	-- The next one that is free, or the one that has played longest.
	for _ = 1, #voices do
		turn = turn % #voices + 1
		if voices[turn].IsReady and not voices[turn].IsPlaying then
			break
		end
	end
	local p = voices[turn]
	if not p.IsReady then
		return false
	end
	p:Stop()
	p.PlaybackRegion = region
	p.TimePosition = region.Min
	p.Volume = LEVEL[name] or 0.8
	p.PlaybackSpeed = 0.97 + math.random() * 0.06
	p:Play()
	return true
end

-- A looping sound of the pack on something in the world, or flat if nil. It
-- goes when its emitter does, or when destroyed.
function Pack.loop(name: string, target: AudioEmitter?, volume: number, speed: number): AudioPlayer?
	local region = Regions.sounds[name] or Regions.sounds[LOOP_STAND_IN[name] or ""]
	if not region or not folder then
		return nil
	end
	local swap = SoundSwap.loopFor(name)
	local p = Instance.new("AudioPlayer")
	p.Looping = true
	p.Volume = if swap then volume * swap.gain else volume
	p.PlaybackSpeed = speed
	if swap then
		p.Asset = SoundSwap.asset(swap.id) -- the whole library file
	else
		useRegion(p, region)
		p.Asset = Regions.asset
	end
	p.Parent = target or folder
	wire(p, target or Mix.bus("World"))
	task.spawn(function()
		if swap and not SoundSwap.waitReady(p, SWAP_WAIT) and p.Parent then
			-- The library loop did not come, so our own.
			p.Volume = volume
			p.Asset = ""
			useRegion(p, region)
			p.Asset = Regions.asset
		end
		while p.Parent and not p.IsReady do
			task.wait(0.05)
		end
		if p.Parent then
			p.TimePosition = if p.Asset == Regions.asset then region.Min else 0
			p:Play()
		end
	end)
	return p
end

function Pack.start(room: Instance, round: Instance)
	if Regions.asset == "" then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "RoguePack"
	folder.Parent = SoundService
	for index = 1, VOICES do
		voices[index] = player(Mix.bus("Effect"), nil, false)
	end

	local function fade(p: AudioPlayer, volume: number, seconds: number)
		TweenService:Create(p, TweenInfo.new(seconds), { Volume = volume * (gains[p] or 1) }):Play()
		if volume > 0 and not p.IsPlaying then
			p.TimePosition = p.LoopRegion.Min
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
			bed = player(emitter, name, true),
			noise = player(emitter, "Static", true),
		}
	end
	-- FOOD and AVIATION have beds of their own once they are systems too.
	if Config.FiveSystems then
		for site, info in SoundSwap.beds() do
			local console = consoles:WaitForChild(site, 2) -- made with the others, so a short wait
			if console then
				local emitter = emitterOn(console)
				beds[site] = {
					bed = player(emitter, info.spare, true, { id = info.id, gain = info.gain }, info.spareGain),
					noise = player(emitter, "Static", true),
				}
			end
		end
	end
	local hums: { AudioPlayer } = {}
	for index = 1, 4 do
		hums[index] = player(Mix.bus("Room"), "Hum" .. index, true)
	end

	local owned: { [string]: boolean } = {}
	-- Won back but weak until a new game (Scarred, server/Crisis.luau).
	local scars: { [string]: boolean } = {}
	local function mix()
		local state = round:GetAttribute("State")
		local isSilent = state == "Silence" or state == "Result"
		local phase = if state == "Assault" then (round:GetAttribute("Phase") or 0) :: number else 0
		local now = Workspace:GetServerTimeNow()
		for index, p in hums do
			fade(p, if index == phase then HUM_VOLUME[index] else 0, 1.5)
		end
		for site, bed in beds do
			-- No power, no hum; no water, no flow; no links, no relays.
			local off = OFF[site] or "Blind"
			local isOff = ((round:GetAttribute(off) or 0) :: number) > now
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
	round:GetAttributeChangedSignal("StallUntil"):Connect(function()
		if ((round:GetAttribute("StallUntil") or 0) :: number) > Workspace:GetServerTimeNow() then
			Pack.play("Stall")
		end
	end)
	for _, name in { "State", "Phase" } do
		round:GetAttributeChangedSignal(name):Connect(mix)
	end
	for _, name in { "Blackout", "Heat", "Blind", "Ration", "Grounded" } do
		round:GetAttributeChangedSignal(name):Connect(function()
			mix()
			local left = ((round:GetAttribute(name) or 0) :: number) - Workspace:GetServerTimeNow()
			if left > 0 then
				task.delay(left + 0.1, mix)
			end
		end)
	end
	remix = mix
	-- The beds need their file first.
	task.delay(FIRST_LOAD + loads * LOAD_GAP + 2, mix)
	mix()
	-- The library's short sounds load after all of ours (SoundSwap.luau).
	SoundSwap.start(folder, FIRST_LOAD + (loads + 1) * LOAD_GAP)
end

return Pack
