--!strict
-- What every gun in the hand sounds like: the legendary ones of shared/LegendaryGuns.luau, by
-- their names, and the plain ones, by their kinds ("Sidearm", "Rifle", "Shotgun"). Each has a file
-- of its own, audio/legend_<name>.wav or audio/gun_<kind>.wav, cut from real recordings by
-- tools/cut_guns.py: the shot four times over, the last round, what the room or the open gives
-- back, and everything that is done by hand. LegendaryCuts.luau says where each piece is in it.
--
-- A whole shot is one piece and one voice, so ten a second are no more than the plain rifle's.
-- What comes back is another, and is not started again before TAIL_EVERY: two voices at most.
--
--   LegendaryShots.start(player)                 gets the file of a gun as soon as it is put on
--   LegendaryShots.play(look, name, share, speed, isLast)   "Sidearm", "MagOut", "Pump"... as
--                                                GunSound.play has them. False: not there (yet)
--   LegendaryShots.at(look, position)            somebody else's shot, from there
--
-- Until a file has been uploaded its number here is 0. A plain gun then sounds as GunSound.luau has
-- it, and a legendary one as in SHOTS below: recordings that the game has (shared/SoundLevels.luau),
-- at other speeds and two at once.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage").Shared
local CUTS = require(Shared.LegendaryCuts)
local Skins = require(Shared.Skins)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)

local LegendaryShots = {}

-- The six uploads (docs/LEGENDARY_GUNS.md).
LegendaryShots.FILES = { Vesper = 113489989939784, Halberd = 102549277544349, Breakwater = 126098757715366, Sidearm = 138860947344686, Rifle = 82268151918219, Shotgun = 115370508169786 } :: { [string]: number }

-- How loud each gun's shots are, and everybody's hands. tools/cut_guns_demo.py reads this line.
-- Samuel, Jan 1: only the Halberd "sounds good". So every gun is set to be as loud as the
-- Halberd at 0.72, by LOUD, and TAIL brings up what rings on after the shot: a pistol's is
-- 8 dB thinner than the Halberd's, and a shot with nothing behind it is a click.
local LEVEL: { [string]: number } = { Vesper = 1.3, Halberd = 0.72, Breakwater = 0.55, Sidearm = 1, Rifle = 0.74, Shotgun = 0.64, Hand = 0.55, Far = 0.6 }
LegendaryShots.LEVEL = LEVEL
-- Times LEVEL, for Outside and Inside. A shotgun's shot and its Outside are two halves of one
-- recording, so they stay at 1.
local TAIL: { [string]: number } = { Vesper = 2.2, Halberd = 1, Breakwater = 1, Sidearm = 2.4, Rifle = 1.3, Shotgun = 1 }
LegendaryShots.TAIL = TAIL
-- The pump, where it is not LEVEL.Hand: under the boom it has to come through, as in the clip he picked.
local PUMP: { [string]: number } = { Shotgun = 0.87 }
-- A pistol's ring indoors is gone after 0.15 s: nothing was left of it but the click. It gets
-- the one from outdoors.
local RING_INSIDE: { [string]: string } = { Vesper = "Outside", Sidearm = "Outside" }
-- The loudest 0.4 s of a shot with its tail at volume 1, in LUFS, and how loud
-- it still is between 0.15 and 0.55 s, in dB. Measured from audio/gun_*.wav and legend_*.wav.
LegendaryShots.LOUD = { Vesper = { shot = -23.1, ring = -40.6 }, Halberd = { shot = -17.0, ring = -36.9 }, Breakwater = { shot = -12.0, ring = -18.8 }, Sidearm = { shot = -20.0, ring = -39.4 }, Rifle = { shot = -17.4, ring = -38.2 }, Shotgun = { shot = -14.0, ring = -25.2 } } :: { [string]: { shot: number, ring: number } }
local TAIL_EVERY, TAIL_OUT = 0.28, 0.25
local ROOF = 40 -- studs: with something over their head that near they are indoors

local SHOTS: { [string]: any } = {
	-- VESPER. The Beretta, cut very short. Switch Impact 2, high and tiny: the bolt
	Vesper = { ids = { 9114693911 }, volume = 0.6, cut = 0.16, speed = 0.9, copies = 3 },
	VesperBolt = { ids = { 9119727134 }, volume = 0.17, cut = 0.12, speed = 2.1, copies = 2 },
	VesperMagOut = { ids = { 9113104337 }, volume = 0.36, cut = 0.4, speed = 1.3, bus = "Small" },
	VesperMagIn = { ids = { 9113104337 }, volume = 0.38, cut = 0.4, speed = 1.14, bus = "Small" },
	VesperRack = { ids = { 9119727134 }, volume = 0.34, cut = 0.2, speed = 1.6, bus = "Small" },

	-- HALBERD. The Beretta, deep and cut short. 12 Gauge Shotgun 1, high and shorter still, for
	-- the weight behind it. Metal Impact 3: the barrel, coming home
	Halberd = { ids = { 9114692325, 9114693911 }, volume = 0.78, cut = 0.26, speed = 0.66, copies = 3, spare = "Soft" },
	HalberdPunch = { ids = { 9112910429 }, volume = 0.32, cut = 0.13, speed = 1.45, copies = 3 },
	HalberdBarrel = { ids = { 9116669896 }, volume = 0.11, cut = 0.12, speed = 1.15, copies = 3 },
	HalberdMagOut = { ids = { 9113104337 }, volume = 0.46, cut = 0.5, speed = 0.94, bus = "Small" },
	HalberdMagIn = { ids = { 9113104337 }, volume = 0.48, cut = 0.5, speed = 0.8, bus = "Small" },
	HalberdRack = { ids = { 9119727134 }, volume = 0.46, cut = 0.32, speed = 1.02, bus = "Small" },

	-- BREAKWATER. The shotgun, slow and long. The Beretta an octave down under it: the gas out
	-- of the slots in front. Its pump is steel on steel
	Breakwater = { ids = { 9112910429 }, volume = 1, cut = 1.6, speed = 0.84, copies = 2, spare = "Soft" },
	BreakwaterGas = { ids = { 9114692325 }, volume = 0.34, cut = 0.5, speed = 0.48, copies = 2 },
	BreakwaterPump = { ids = { 9119727134 }, volume = 0.6, cut = 0.34, speed = 0.74, copies = 2, bus = "Small" },
	BreakwaterShell = { ids = { 9113633463 }, volume = 3, cut = 0.4, speed = 0.88, copies = 2, bus = "Small" },
}
LegendaryShots.SHOTS = SHOTS

-- For GunSound.start, whether somebody has the gun or not.
function LegendaryShots.add(sounds: { [string]: any })
	for name, entry in SHOTS do
		sounds[name] = entry
	end
end

local HANDLING = { MagOut = true, MagIn = true, Rack = true, Pump = true, Shell = true } :: { [string]: boolean }

-- The one of SHOTS in place of "MagOut", "Rack" and so on. `look` is the gun in the hand, or nil.
function LegendaryShots.of(name: string, look: string?): string
	local own = if look and HANDLING[name] then look .. name else name
	return if SHOTS[own] then own else name
end

-- THE FILES -----------------------------------------------------------------------------

type Voice = { p: AudioPlayer, turn: number, spot: Part?, fade: Tween? }
type File = { shot: { Voice }, tail: { Voice }, hand: { Voice }, far: { Voice }, turns: { [string]: number }, tailAt: number }
local files: { [string]: File } = {}
local folder: Folder? = nil

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance, w.TargetInstance = from, to
	w.Parent = to
end

local function voices(count: number, asset: string, target: (() -> (Instance, Part?))): { Voice }
	local list = {}
	for _ = 1, count do
		local p = Instance.new("AudioPlayer")
		p.Volume = 0
		p.Parent = folder
		local to, spot = target()
		wire(p, to)
		task.spawn(Loads.set, p, asset, true)
		table.insert(list, { p = p, turn = 0, spot = spot })
	end
	return list
end

-- Nil if it has not been uploaded. It is there at once, and heard once it has loaded.
local function open(look: string): File?
	local id = LegendaryShots.FILES[look]
	if files[look] or not CUTS[look] or not id or id == 0 then
		return files[look]
	end
	if not folder then
		local made = Instance.new("Folder")
		made.Name = "LegendarySounds"
		made.Parent = SoundService
		folder = made
	end
	local asset = `rbxassetid://{id}`
	local function bus(name: Mix.Bus)
		return function()
			return Mix.bus(name), nil
		end
	end
	files[look] = {
		shot = voices(4, asset, bus("Effect")), tail = voices(2, asset, bus("Effect")), hand = voices(3, asset, bus("Small")),
		far = voices(2, asset, function()
			local spot = Instance.new("Part")
			spot.Name = "LegendaryFar"
			spot.Size = Vector3.one * 0.2
			spot.Transparency = 1
			spot.Anchored = true
			spot.CanCollide, spot.CanQuery, spot.CanTouch = false, false, false
			spot.Parent = Workspace
			local emitter = Instance.new("AudioEmitter")
			emitter.AudioInteractionGroup = "Rogue" -- the World bus (Foley.luau)
			emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
			emitter.DistanceAttenuationBounds = NumberRange.new(20, 260)
			emitter.Parent = spot
			return emitter, spot
		end),
		turns = {}, tailAt = -10,
	}
	return files[look]
end

-- The next voice of a kind plays this piece. Nil if there is no such piece or it has not loaded.
local function start(file: File, kind: string, look: string, piece: string, volume: number, speed: number): Voice?
	local cut, list = CUTS[look][piece], (file :: any)[kind] :: { Voice }
	if not cut then
		return nil
	end
	-- The next one that is there. One that has not come must not stop the gun for good.
	local turn = file.turns[kind] or 0
	local voice = list[1]
	for _ = 1, #list do
		turn = turn % #list + 1
		voice = list[turn]
		if voice.p.IsReady then
			break
		end
	end
	if not voice.p.IsReady then
		return nil
	end
	file.turns[kind] = turn
	voice.turn += 1
	local p = voice.p
	p:Stop()
	p.PlaybackRegion = NumberRange.new(cut[1], cut[2])
	p.TimePosition = cut[1]
	if voice.fade then
		voice.fade:Cancel()
		voice.fade = nil
	end
	p.Volume = volume
	p.PlaybackSpeed = speed
	p:Play()
	return voice
end

-- One of the pieces that start like this, and not the same twice running.
local function another(file: File, look: string, first: string): string
	local count = 0
	while CUTS[look][first .. tostring(count + 1)] do
		count += 1
	end
	if count == 0 then
		return first
	end
	local last = file.turns[first] or 0
	local turn = (last + math.random(math.max(1, count - 1)) - 1) % count + 1
	file.turns[first] = turn
	return first .. tostring(turn)
end

local function isIndoors(): boolean
	local camera = Workspace.CurrentCamera
	local player = game:GetService("Players").LocalPlayer
	local character = player and player.Character
	local human = character and character:FindFirstChildOfClass("Humanoid")
	if not camera or (human and human.SeatPart) then
		return false -- the roof over them is a car's
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character :: any, camera }
	return Workspace:Raycast(camera.CFrame.Position, Vector3.new(0, ROOF, 0), params) ~= nil
end

-- What a name of GunSound.play is here. A rack at less than full is the gun being drawn
-- (client/Sidearm.luau), and the pump is two: back at a lower speed, home at a higher one.
local function pieceOf(file: File, look: string, name: string, share: number?, speed: number?): string?
	if name == "Rack" then
		return if share and share < 1 then "Draw" elseif CUTS[look].Rack then "Rack" else "PumpHome"
	elseif name == "Pump" then
		return if speed and speed > 1 then "PumpHome" else "PumpBack"
	elseif name == "Shell" then
		return if speed and speed > 1 then "ShellFull" else another(file, look, "Shell")
	elseif name == "Click" then
		return "Dry"
	end
	return if name == "MagOut" or name == "MagIn" then name else nil
end

function LegendaryShots.play(look: string?, name: string, share: number?, speed: number?, isLast: boolean?): boolean
	local file = if look then open(look) else nil
	if not file or not look then
		return false
	end
	if not table.find(Skins.GUNS, name) then
		local piece = pieceOf(file, look, name, share, speed)
		return piece ~= nil and start(file, "hand", look, piece, if string.match(piece, "^Pump") then PUMP[look] or LEVEL.Hand else LEVEL.Hand, 0.98 + math.random() * 0.04) ~= nil
	end
	local much = share or 1
	local piece = if isLast then "Last" else another(file, look, "Shot")
	if not start(file, "shot", look, piece, LEVEL[look] * much * (0.94 + math.random() * 0.06), 0.985 + math.random() * 0.03) then
		return false
	end
	local clock = os.clock()
	if clock - file.tailAt >= TAIL_EVERY then
		file.tailAt = clock
		local old = file.tail[file.turns.tail or 1]
		start(file, "tail", look, if isIndoors() then RING_INSIDE[look] or "Inside" else "Outside", LEVEL[look] * TAIL[look] * much, 1)
		local turn = old.turn
		if old.p.IsPlaying and old ~= file.tail[file.turns.tail or 1] then
			local fade = TweenService:Create(old.p, TweenInfo.new(TAIL_OUT), { Volume = 0 })
			old.fade = fade
			fade:Play()
			task.delay(TAIL_OUT, function()
				if old.turn == turn then
					old.p:Stop()
				end
			end)
		end
	end
	return true
end

function LegendaryShots.at(look: string, position: Vector3): boolean
	local file = open(look)
	local camera = Workspace.CurrentCamera
	if not file or not (file.far[1].p.IsReady or file.far[2].p.IsReady) then
		return false
	elseif camera and (camera.CFrame.Position - position).Magnitude > 260 then
		return true -- too far to matter
	elseif not Mix.allow(look .. "Far", "World", 0.8, 0.05) then
		return true -- enough is sounding already
	end
	local voice = start(file, "far", look, "Far", LEVEL.Far, 0.97 + math.random() * 0.06)
	if voice and voice.spot then
		voice.spot.Position = position
	end
	return true
end

function LegendaryShots.start(player: Player)
	for _, slot in Skins.GUNS do
		local function get()
			local skin = Skins.get(player:GetAttribute(Skins.attribute(slot)))
			open(slot)
			if skin and skin.model then
				open(skin.model)
			end
		end
		player:GetAttributeChangedSignal(Skins.attribute(slot)):Connect(get)
		get()
	end
end

return LegendaryShots
