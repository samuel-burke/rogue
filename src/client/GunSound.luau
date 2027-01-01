--!strict
-- What a gun sounds like to whoever fires it. What others hear of it, and all that
-- happens where a bullet lands, is in Foley.luau.
--
-- Recordings by Pro Sound Effects from the Creator Store. The guns in the hand have files of
-- their own (LegendaryShots.luau, asked first by Rewards.luau): what is here for a shot and for
-- the hands is heard until those are up and have loaded, and from the kite.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Gunplay = require(game:GetService("ReplicatedStorage").Shared.Gunplay)
local SoundLevels = require(game:GetService("ReplicatedStorage").Shared.SoundLevels)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)

type Voice = { id: number, p: AudioPlayer, turn: number }
type Entry = { ids: { number }, volume: number, cut: number, speed: number?, copies: number?, bus: string?, spare: string? }

-- `cut` fades it out after so many seconds, `copies` lets it sound over itself.
local SOUNDS: { [string]: Entry } = {
	-- Gun 9 Mm Beretta 102 and 901
	Sidearm = { ids = { 9114692325, 9114693911 }, volume = 0.7, cut = 0.75, copies = 2, spare = "Soft" },
	-- The same recordings, lower and cut short: ten of them a second
	Rifle = { ids = { 9114692325, 9114693911 }, volume = 0.75, cut = 0.32, speed = 0.8, copies = 3, spare = "Soft" },
	-- 12 Gauge Shotgun 1
	Shotgun = { ids = { 9112910429 }, volume = 0.9, cut = 1.3, copies = 2, spare = "Soft" },
	-- Beretta 901, quiet: in place of one that has not loaded
	Soft = { ids = { 9114693911 }, volume = 0.45, cut = 0.5, copies = 2 },
	-- Ammo Magazine 3
	MagOut = { ids = { 9113104337 }, volume = 0.45, cut = 0.5, speed = 1.12, bus = "Small" },
	MagIn = { ids = { 9113104337 }, volume = 0.42, cut = 0.5, speed = 0.96, bus = "Small" },
	-- Switch Impact On Flip Up Large Metal 2: the slide, the pump, a shell
	Rack = { ids = { 9119727134 }, volume = 0.4, cut = 0.3, speed = 1.25, copies = 2, bus = "Small" },
	Pump = { ids = { 9119727134 }, volume = 0.5, cut = 0.3, speed = 0.92, copies = 2, bus = "Small" },
	Shell = { ids = { 9113633463 }, volume = 3, cut = 0.4, copies = 2, bus = "Small" },
	Click = { ids = { 9120484518 }, volume = 0.6, cut = 0.2, speed = 1.3, bus = "Small" },
	-- Robot Debris Metal Parts Target Drone 2, cut short and high: the answer to a hit
	Hit = { ids = { 9118201324 }, volume = 0.34, cut = 0.12, speed = 1.5, copies = 2, bus = "Small" },
	-- Bullet Impact 9 over it: the weak spot
	Weak = { ids = { 9113632396 }, volume = 0.48, cut = 0.3, speed = 1.2, copies = 2, bus = "Small" },
	Down = { ids = { 9118201896 }, volume = 0.36, cut = 0.7, speed = 1.1, bus = "Small" },
}

local GunSound = {}
GunSound.SOUNDS = SOUNDS
-- What a hit on a robot sounds like goes ahead of everything else that loads.
local FIRST = { Hit = true, Weak = true, Down = true } :: { [string]: boolean }
GunSound.isLast = false -- the shot that is played now empties it (client/Sidearm.luau)
local voices: { [string]: { Voice } } = {}
local turns: { [string]: number } = {}

function GunSound.start()
	if next(voices) then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "SidearmSounds"
	folder.Parent = SoundService
	for name, entry in SOUNDS do
		local list = {}
		for _ = 1, entry.copies or 1 do
			for _, id in entry.ids do
				local p = Instance.new("AudioPlayer")
				p.Volume = 0
				p.Parent = folder
				task.spawn(Loads.set, p, `rbxassetid://{id}`, FIRST[name])
				local w = Instance.new("Wire")
				w.SourceInstance = p
				w.TargetInstance = Mix.bus((entry.bus or "Effect") :: any)
				w.Parent = p
				table.insert(list, { id = id, p = p, turn = 0 })
			end
		end
		voices[name] = list
	end
end

function GunSound.play(name: string, share: number?, speed: number?)
	local entry, list = SOUNDS[name], voices[name]
	if not entry or not list then
		return
	end
	-- The next one that is there. One that has not come is passed over, not waited for.
	local turn = turns[name] or 0
	local voice = list[1]
	for _ = 1, #list do
		turn = turn % #list + 1
		voice = list[turn]
		if voice.p.IsReady then
			break
		end
	end
	turns[name] = turn
	if not voice.p.IsReady then
		if entry.spare then
			GunSound.play(entry.spare, share, speed)
		end
		return
	end
	voice.turn += 1
	local mine = voice.turn
	local p = voice.p
	p:Stop()
	p.TimePosition = SoundLevels.starts(voice.id)
	-- Ends a fade that is still running, which would pull this one down too.
	TweenService:Create(p, TweenInfo.new(0), { Volume = SoundLevels.volume(entry.volume * (share or 1), entry.ids, voice.id) }):Play()
	p.PlaybackSpeed = (entry.speed or 1) * (speed or 1) * (0.96 + math.random() * 0.08)
	p:Play()
	task.delay(entry.cut, function()
		if voice.turn == mine then
			TweenService:Create(p, TweenInfo.new(0.12), { Volume = 0 }):Play()
			task.delay(0.12, function()
				if voice.turn == mine then
					p:Stop()
				end
			end)
		end
	end)
end

-- Each hit on the same one is a little higher. `health` is what it has left.
function GunSound.hit(health: number, isWeak: boolean)
	GunSound.play("Hit", 1, Gunplay.pitch(health))
	if isWeak then
		GunSound.play("Weak")
	end
end

return GunSound
