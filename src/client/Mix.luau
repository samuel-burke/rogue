--!strict
-- The master mix: every level in the game is set here, by us, before release.
-- There is no volume screen for players.
--
-- Each sound goes to one bus. The buses meet in one master with a limiter on
-- it, so that nothing ever clips however much happens at once:
--
--   Voice   EON, and the case's recordings. The reference: all else is set to it
--   Alarm   a new strike, a hazard, the last wave
--   Impact  the big hits: a strike landing, a system taken, a phase
--   Effect  the rest of the short sounds with no place: won, cleared, launched
--   World   everything with a place: doors, cars, tools, feet (the 3D listener)
--   Small   taps, ticks and buttons
--   Music   the soundtrack and its stings
--   Room    beds under everything: hums, drone, wind, consoles, groans
--
-- Three rules keep it from turning into noise:
--   1. What matters most makes room. While EON talks or an alarm sounds, the
--      buses in DUCK drop, and come back slowly after.
--   2. Only a few sounds at once (CAP and TOTAL). A small one is dropped before
--      a big one, and the same one never stacks on itself (GAP).
--   3. The background keeps quiet when anything else is happening (isBusy).

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Mix = {}

export type Bus = "Voice" | "Alarm" | "Impact" | "Effect" | "World" | "Small" | "Music" | "Room"

-- In dB, next to EON's voice. Starting levels from common practice, not from
-- listening: speech on top, big hits near it, music 6 to 8 under, beds 14 or
-- more under. Set them for good in the Studio playtest (HANDOFF.md).
Mix.LEVEL = {
	Voice = 0,
	Alarm = -3,
	Impact = -2,
	Effect = -4,
	World = -3,
	Small = -9,
	Music = -4, -- the tracks are already set 14 to 21 under full scale (Soundtrack LEVEL)
	Room = -7,
} :: { [string]: number }
Mix.MASTER = -1

-- How far each bus drops, in dB, while one of these is sounding.
Mix.DUCK = {
	Voice = { Music = -7, World = -5, Effect = -5, Impact = -3, Alarm = -5, Small = -8, Room = -10 },
	Alarm = { Music = -4, World = -2, Effect = -3, Small = -5, Room = -9 },
	Impact = { Music = -3, World = -2, Effect = -3, Small = -5, Room = -7 },
	-- While a cutscene has the screen (SceneSounds.luau): the room is gone, and
	-- the world too, unless the scene is about something in it.
	Film = { Room = -40, Small = -20 },
	Dark = { World = -20 },
	-- The helicopter has lost them (ChaseFx.luau).
	Slip = { World = -7, Music = -14, Room = -10 },
} :: { [string]: { [string]: number } }
local ATTACK, RELEASE = 0.08, 0.9 -- seconds to drop, and to come back

-- How many can sound at once on each bus, and on all of them.
Mix.CAP = { Alarm = 1, Impact = 2, Effect = 2, World = 5, Small = 2, Room = 1 } :: { [string]: number }
Mix.TOTAL = 8
-- Seconds before the same sound can play again.
Mix.GAP = { Alarm = 2.5, Impact = 0.4, Effect = 0.15, World = 0.12, Small = 0.05, Room = 20 } :: { [string]: number }
local FIRST: { [string]: boolean } = { Alarm = true, Impact = true } -- never dropped for the total

-- The camera has one listener for each of these, so that a sound with a place
-- can still go to the right bus.
local GROUPS: { [string]: Bus } = { Rogue = "World", RogueVoice = "Voice", RogueAlarm = "Alarm", RogueRoom = "Room" }

local folder: Folder? = nil
local faders: { [string]: AudioFader } = {}
local ducks: { [string]: number } = {} -- each bus's drop right now, in dB
local holds: { [string]: number } = {} -- until when each kind of DUCK lasts
type Live = { bus: string, ends: number }
local live: { Live } = {}
local heardAt: { [string]: number } = {}

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

function Mix.gain(db: number): number
	return 10 ^ (db / 20)
end

local function level(bus: string): number
	return Mix.gain((Mix.LEVEL[bus] or 0) + (ducks[bus] or 0))
end

local function start(): Folder
	if folder then
		return folder
	end
	local made = Instance.new("Folder")
	made.Name = "RogueMix"
	made.Parent = SoundService
	folder = made
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = made
	-- Holds the peaks when everything goes off at once. It does nothing at
	-- ordinary levels.
	local limiter = Instance.new("AudioCompressor")
	limiter.Name = "Limiter"
	limiter.Threshold = -6
	limiter.Ratio = 12
	limiter.Attack = 0.003
	limiter.Release = 0.12
	limiter.MakeupGain = 0
	limiter.Parent = made
	wire(limiter, output)
	local master = Instance.new("AudioFader")
	master.Name = "Master"
	master.Volume = Mix.gain(Mix.MASTER)
	master.Parent = made
	wire(master, limiter)
	for bus in Mix.LEVEL do
		local fader = Instance.new("AudioFader")
		fader.Name = bus
		fader.Volume = level(bus)
		fader.Parent = made
		wire(fader, master)
		faders[bus] = fader
	end

	RunService.Heartbeat:Connect(function(dt: number)
		local clock = os.clock()
		for bus, fader in faders do
			local goal = 0
			for kind, ends in holds do
				if clock < ends then
					goal = math.min(goal, Mix.DUCK[kind][bus] or 0)
				end
			end
			local now = ducks[bus] or 0
			if now ~= goal then
				local seconds = if goal < now then ATTACK else RELEASE
				now += (goal - now) * (1 - math.exp(-dt / (seconds / 3)))
				if math.abs(goal - now) < 0.05 then
					now = goal
				end
				ducks[bus] = now
				fader.Volume = level(bus)
			end
		end
	end)
	return made
end

-- Where a sound of this kind is wired to.
function Mix.bus(bus: Bus): AudioFader
	start()
	return faders[bus]
end

-- The listeners on the camera. Safe to call again for a new camera.
function Mix.listen()
	start()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	for group, bus in GROUPS do
		local name = `{group}Listener`
		if not camera:FindFirstChild(name) then
			local listener = Instance.new("AudioListener")
			listener.Name = name
			listener.AudioInteractionGroup = group
			listener.Parent = camera
			wire(listener, faders[bus])
		end
	end
end

-- The rest makes room for this kind for so many seconds. 0 ends it.
function Mix.hold(kind: string, seconds: number)
	start()
	local ends = os.clock() + seconds
	holds[kind] = if seconds <= 0 then 0 else math.max(holds[kind] or 0, ends)
end

-- True while this kind is sounding.
function Mix.isHeld(kind: string): boolean
	return os.clock() < (holds[kind] or 0)
end

-- True while something is going on that the background should keep out of.
function Mix.isBusy(): boolean
	return Mix.isHeld("Voice") or Mix.isHeld("Alarm") or Mix.isHeld("Impact")
end

-- Asks to play a short sound of `seconds`. False means leave it out: too many
-- at once, or the same one again too soon (`gap`, or the bus's own). If true,
-- it is counted as playing.
function Mix.allow(name: string, bus: Bus, seconds: number, gap: number?): boolean
	local clock = os.clock()
	if clock - (heardAt[name] or -100) < (gap or Mix.GAP[bus] or 0) then
		return false
	end
	local onBus, all = 0, 0
	for i = #live, 1, -1 do
		if live[i].ends <= clock then
			table.remove(live, i)
		else
			all += 1
			if live[i].bus == bus then
				onBus += 1
			end
		end
	end
	if onBus >= (Mix.CAP[bus] or 1) or (all >= Mix.TOTAL and not FIRST[bus]) then
		return false
	end
	heardAt[name] = clock
	table.insert(live, { bus = bus, ends = clock + seconds })
	if Mix.DUCK[bus] then
		Mix.hold(bus, seconds)
	end
	return true
end

return Mix
