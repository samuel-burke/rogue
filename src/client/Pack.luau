--!strict
-- The base's own sound pack: every short sound, and the beds that change with
-- the world. Each system hums its own way from where it stands, the room's hum
-- climbs with EON's phases, and a system that falls says so.

local HttpService = game:GetService("HttpService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Regions = require(script.Parent.PackRegions)

local GROUP = "Rogue"
local VOICES = 6 -- short sounds that can overlap
local LOAD_GAP = 0.5
local FIRST_LOAD = 1.5
local SPOTS = { POWER = "PowerHum", WATER = "WaterFlow", SILOS = "SiloBed" }
local BED_VOLUME = 0.35
local HUM_VOLUME = { 0.1, 0.14, 0.19, 0.24 }
local LEVEL: { [string]: number } = { Tap = 0.5, Tick = 0.35, Open = 0.6, Phase = 1.2, Taken = 1.2, Strike = 1.1 }

local Pack = {}
local voices: { AudioPlayer } = {}
local turn = 0
local folder: Folder
local output: AudioDeviceOutput

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

local loads = 0
local function player(target: Instance, region: NumberRange?, looping: boolean): AudioPlayer
	local p = Instance.new("AudioPlayer")
	p.Looping = looping
	p.Volume = 0
	p.Parent = folder
	wire(p, target)
	if region then
		p.PlaybackRegion = region
		p.LoopRegion = region
	end
	loads += 1
	task.delay(FIRST_LOAD + loads * LOAD_GAP, function()
		p.Asset = Regions.asset
	end)
	return p
end

-- True if the sound was played from here.
function Pack.play(name: string): boolean
	local region = Regions.sounds[name]
	if not region or #voices == 0 then
		return false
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
	local region = Regions.sounds[name]
	if not region or not folder then
		return nil
	end
	local p = Instance.new("AudioPlayer")
	p.Looping = true
	p.Volume = volume
	p.PlaybackSpeed = speed
	p.PlaybackRegion = region
	p.LoopRegion = region
	p.Asset = Regions.asset
	p.Parent = target or folder
	wire(p, target or output)
	task.spawn(function()
		while p.Parent and not p.IsReady do
			task.wait(0.05)
		end
		if p.Parent then
			p.TimePosition = region.Min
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
	output = Instance.new("AudioDeviceOutput")
	output.Parent = folder
	for index = 1, VOICES do
		voices[index] = player(output, nil, false)
	end

	local function fade(p: AudioPlayer, volume: number, seconds: number)
		TweenService:Create(p, TweenInfo.new(seconds), { Volume = volume }):Play()
		if volume > 0 and not p.IsPlaying then
			p.TimePosition = p.LoopRegion.Min
			p:Play()
		end
	end

	local beds: { [string]: { bed: AudioPlayer, noise: AudioPlayer } } = {}
	local consoles = room:WaitForChild("Consoles")
	for site, name in SPOTS do
		local emitter = Instance.new("AudioEmitter")
		emitter.AudioInteractionGroup = GROUP
		emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
		emitter.DistanceAttenuationBounds = NumberRange.new(5, 90)
		emitter.Parent = consoles:WaitForChild(site)
		beds[site] = {
			bed = player(emitter, Regions.sounds[name], true),
			noise = player(emitter, Regions.sounds.Static, true),
		}
	end
	local hums: { AudioPlayer } = {}
	for index = 1, 4 do
		hums[index] = player(output, Regions.sounds["Hum" .. index], true)
	end

	local owned: { [string]: boolean } = {}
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
			local off = if site == "POWER" then "Blackout" elseif site == "WATER" then "Heat" else "Blind"
			local isOff = ((round:GetAttribute(off) or 0) :: number) > now
			local isOwned = owned[site] == true
			fade(bed.bed, if isSilent or isOff or isOwned then 0 else BED_VOLUME, 0.6)
			fade(bed.noise, if isOwned and not isSilent then 0.4 else 0, 0.3)
		end
	end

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
	for _, name in { "Blackout", "Heat", "Blind" } do
		round:GetAttributeChangedSignal(name):Connect(function()
			mix()
			local left = ((round:GetAttribute(name) or 0) :: number) - Workspace:GetServerTimeNow()
			if left > 0 then
				task.delay(left + 0.1, mix)
			end
		end)
	end
	-- The beds need their file first.
	task.delay(FIRST_LOAD + loads * LOAD_GAP + 2, mix)
	mix()
end

return Pack
