--!strict
-- The short sounds and loops of the base: heavy switches, relays, sirens, artillery and
-- machines, all recordings from Roblox's own library (Pro Sound Effects).
--
-- Samuel, Jan 1: "No generated sounds in the game. All real sound effects." So nothing in
-- here may come from the library's made up ones either: on the store page, the categories
-- Spaceships, Energy, Stings and Electric - Tonalities. docs/REAL_SOUNDS.md has the list.
--
-- Turn ENABLED off and these are silent.
-- Library files are not all equally loud, so every volume here is a first
-- guess: tune by ear in Studio.

local TweenService = game:GetService("TweenService")

local SoundLevels = require(game:GetService("ReplicatedStorage").Shared.SoundLevels)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)

local SoundSwap = {}
SoundSwap.ENABLED = true

-- `ids`: one is picked at random each play. `layer`: one of these plays with
-- it, at `layerVolume`. `voices`: players for each id, for sounds that come
-- fast. `cut`: fades out after this many seconds, for long files. `bus`: where
-- it goes in the master mix (Mix.luau). `counts`: how many seconds it takes up
-- one of the few places there, and other sounds make room for it. `gap`:
-- seconds before it can play again, if not the bus's own.
type Entry = {
	ids: { number },
	volume: number,
	bus: Mix.Bus,
	counts: number,
	gap: number?,
	layer: { number }?,
	layerVolume: number?,
	voices: number?,
	cut: number?,
	fade: number?,
}

-- Short sounds, by name (Pack.play).
local SHORT: { [string]: Entry } = {
	-- Toggle Switch Metal Industrial Equipment 14, 12, 10
	Tap = { ids = { 9120094547, 9120093264, 9120102194 }, bus = "Small", counts = 0.15, volume = 0.3, voices = 2 },
	-- Relay Clicks 15, 14
	Tick = { ids = { 9118138693, 9118138684 }, bus = "Small", counts = 0.1, volume = 0.25, voices = 2 },
	-- The countdown's last seconds (Soundtrack COUNTDOWN): Artillery Distant 2, one far
	-- boom, faded at 1.1 s so the next second's starts clean.
	Count = { ids = { 9113169432 }, bus = "Effect", counts = 0.7, volume = 0.4, cut = 1.1 },
	-- Hidden drones: the interceptor leaving the rail (Whoosh Fast Rumbling Pass
	-- By 10, cut short) and the track going up (Explosions 8, Explosions 2).
	Launch = { ids = { 9120707659 }, bus = "Effect", counts = 0.8, volume = 0.35, voices = 2, cut = 1.6 },
	Splash = { ids = { 9114362396, 9114362625 }, bus = "Effect", counts = 0.8, volume = 0.8, voices = 2 },
	-- Switch Impact On Flip Up Large Metal 2
	Good = { ids = { 9119727134 }, bus = "Small", counts = 0.3, volume = 0.45, voices = 2 },
	-- Metal Bangs Large Aircraft Fuselage, cut short: a dull knock. No buzzers, no
	-- bells: to Samuel those were "a McDonald's machine".
	Bad = { ids = { 9125661443, 9125661444 }, bus = "Effect", counts = 0.5, volume = 0.25, voices = 2, cut = 0.5 },
	-- A new strike: the horn of an aircraft carrier, heard inside it (Ship Horn Interior 1
	-- and 2, USS Constellation), cut short. Strikes that come close together get the
	-- softer hits in Soundtrack.luau instead.
	Alert = { ids = { 9119077202, 9119077201 }, bus = "Alarm", counts = 1.6, gap = 7, volume = 0.45, cut = 2.2 },
	-- Trouble in the room, and Lockout: Air Raid Siren Old Fashioned 1, its first
	-- wind up.
	Klaxon = { ids = { 9113073742 }, bus = "Alarm", counts = 2.5, gap = 9, volume = 0.5, cut = 4 },
	-- The last wave only: Air Raid Siren Old Fashioned 2, long, fading under it.
	Siren = { ids = { 9113073796 }, bus = "Alarm", counts = 3, gap = 30, volume = 0.6, cut = 14, fade = 4 },
	-- Artillery Distant 2, 1, 2: real guns far off, under Metal Crash 4, 2, 7
	Strike = {
		ids = { 9113169432, 9113169429, 9113169252 },
		bus = "Impact",
		counts = 1.4,
		volume = 0.8,
		layer = { 9116546593, 9116546326, 9116547037 },
		layerVolume = 0.25,
	},
	-- Artillery Distant 1, 2: the same guns
	Phase = { ids = { 9113169429, 9113169252 }, bus = "Impact", counts = 1.5, volume = 0.75 },
	-- Power Down 6, a big motor running down, with Artillery Distant 2
	Taken = { ids = { 9117873165 }, bus = "Impact", counts = 1.8, volume = 0.9, layer = { 9113169432 }, layerVolume = 0.5 },
	-- Giant Servo Motor Powering Up 2, Power Up Accelerating Motors 1
	Freed = { ids = { 9114583503, 9117882503 }, bus = "Effect", counts = 1.5, volume = 0.45, cut = 4 },
	-- A system came back weak: it shorts and flickers. Neon Zaps Broken
	-- Intermittent Lights 2, the start of the loop an owned console plays.
	Scar = { ids = { 9117070077 }, bus = "Effect", counts = 1, volume = 0.4, cut = 2.2 },
	-- Power Up Sweeteners 12: thumps, clicks and motors winding up, with air
	Clear = { ids = { 9117888197 }, bus = "Effect", counts = 0.8, volume = 0.5 },
	-- The names the screens call for things done with the hands. The same things
	-- done by others are heard from where they stand (Foley.luau).
	-- Metal Bangs Large Aircraft Fuselage, two takes
	Thunk = { ids = { 9125661443, 9125661444 }, bus = "Effect", counts = 0.8, volume = 0.35, cut = 1.6 },
	-- Metal Hinge Open Locker Series Of Squeaks 1, 3, slow: a valve
	Valve = { ids = { 9116646197, 9116646419 }, bus = "Effect", counts = 0.6, gap = 0.5, volume = 0.3, cut = 1.1 },
	-- Medium Pressure Air Release 6: steam, a burn
	Hiss = { ids = { 9116496074 }, bus = "Effect", counts = 0.6, volume = 1, cut = 1.1 },
	-- Electric Arcing 6: a shock
	Buzz = { ids = { 9114237705 }, bus = "Effect", counts = 0.8, volume = 0.45 },
	-- Prison Door 2: a heavy bolt goes home
	Bolt = { ids = { 9117911726 }, bus = "Effect", counts = 1, volume = 1.1, cut = 2.2 },
	-- Switch Impact On Flip Up Large Metal 2, Toggle Switch Metal Industrial 12
	Breaker = { ids = { 9119727134 }, bus = "Effect", counts = 0.5, volume = 0.6 },
	Unplug = { ids = { 9120093264 }, bus = "Effect", counts = 0.4, volume = 0.8 },
	Open = { ids = { 9120102194 }, bus = "Small", counts = 0.2, volume = 0.4 },
	Torch = { ids = { 9118138684 }, bus = "Small", counts = 0.1, volume = 0.35 },
	-- Wood Grab Muted Thuds 17, Foot Stomp 3
	PickUp = { ids = { 9120880314 }, bus = "Effect", counts = 0.4, volume = 1.2 },
	Drop = { ids = { 9114523345 }, bus = "Effect", counts = 0.4, volume = 0.7 },
	-- Bicycle Tire Impact Metal Dumpster 13: a booming metal thunk
	Stall = { ids = { 9113432516 }, bus = "Effect", counts = 0.7, volume = 0.9 },

	-- THE HUNTING DAY (HuntSound.luau). Picked by title and description only.
	-- Old Radio Click On Off Tuning Buzz 1: somebody who says they are command
	Ring = { ids = { 9117158538 }, bus = "Effect", counts = 1.5, gap = 1, volume = 1.2 },
	-- The heavy switch of Good over Power Up Sweeteners 12: the line is patched in
	CallTrue = { ids = { 9119727134 }, bus = "Effect", counts = 0.8, volume = 0.5, layer = { 9117888197 }, layerVolume = 0.35 },
	-- Shortwave Radio Calls 4, 7 s: a voice torn up on the air. It was EON
	CallFake = { ids = { 9119108923 }, bus = "Effect", counts = 1.2, volume = 0.6, cut = 1.6 },
	-- Phones Hang Up Small Group 3: the line is dead
	LineDead = { ids = { 9117307194 }, bus = "Effect", counts = 0.4, volume = 0.5 },
	-- Shortwave Radio Calls 5, 1.8 s: a burst comes through. The trace moves closer
	TraceUp = { ids = { 9119108239 }, bus = "Effect", counts = 0.8, gap = 0.8, volume = 0.5, cut = 1.8 },
	-- Old Radio Click On Off Tuning Buzz 1: it slips away
	TraceDown = { ids = { 9117158538 }, bus = "Effect", counts = 0.8, gap = 0.8, volume = 0.8, cut = 1 },
	-- Ship Horn Uss Constellation 2, outside: FOUND IT, over the boom of the new phase
	Found = { ids = { 9119077419 }, bus = "Effect", counts = 1.5, volume = 0.35, cut = 2.4 },
	-- Power Down 2, a plug pulled far from here
	PlugFar = { ids = { 9117873333 }, bus = "Effect", counts = 1, volume = 0.5, cut = 2.5 },
	-- Zaps Sharp Attack 1 on a deep thump: a guard got you
	Shot = { ids = { 9120985853 }, bus = "Impact", counts = 0.7, volume = 0.6, cut = 1.2, layer = { 9113169432 }, layerVolume = 0.6 },
}
SoundSwap.SOUNDS = SHORT
-- Only fetched once a hunting day starts (SoundSwap.loadHunt).
local HUNT_ORDER = { "Ring", "TraceUp", "CallFake", "LineDead", "CallTrue", "TraceDown", "Found", "Shot", "PlugFar" }
-- The order they load in: what is heard most comes first.
local ORDER = { "Tap", "Strike", "Bad", "Good", "Tick", "Count", "Alert", "Phase", "Taken", "Clear", "Freed", "Klaxon", "Stall", "Launch", "Splash", "Scar", "Siren",
	"Open", "PickUp", "Drop", "Thunk", "Hiss", "Buzz", "Breaker", "Valve", "Unplug", "Bolt", "Torch" }

-- Loops, by name (Pack.loop and the beds). `gain` is times the volume asked for.
-- All gains and speeds set on Jan 1 are FIRST GUESSES: nobody has listened yet.
export type Loop = { id: number, gain: number, speed: number? }
local LOOPS: { [string]: Loop } = {
	Static = { id = 9117070077, gain = 1 }, -- Neon Zaps Broken Intermittent Lights 2: a broken neon tube
	-- The attack's four phases: one oil refinery, closer each time, then slowed down.
	Hum1 = { id = 9112838943, gain = 1 }, -- Oil Refinery Ambience 1, 0:41: fans, clatter and groans
	Hum2 = { id = 9112839511, gain = 1 }, -- Oil Refinery Ambience 2, 0:51: turbine whine, compressors
	Hum3 = { id = 9112839813, gain = 1, speed = 0.8 }, -- Oil Refinery Ambience 1, 0:31: burners, pumps
	Hum4 = { id = 9112839293, gain = 1.1, speed = 0.62 }, -- Oil Refinery Ambience 2, 0:32: the same, far down
	-- The desks.
	PowerHum = { id = 9112889325, gain = 0.8 }, -- Transformer Hum 3, 0:52
	WaterFlow = { id = 9120549625, gain = 0.6 }, -- Waterfall Background Water Roar 2
	SiloBed = { id = 9112838931, gain = 0.9, speed = 0.75 }, -- Oil Refinery Ambience 2, 0:54: fans, metal groans
	-- Small drones: the rotor of a real helicopter, far off, run fast. No razor.
	CarWhine = { id = 9113417360, gain = 1, speed = 2.1 }, -- Bell Huey Helicopter Hover 1, 0:46
	-- The searching eye turns on a motor.
	RobotScan = { id = 9116982942, gain = 0.8 }, -- Motor Whir Floor Raising Lowering 2
	-- An extinguisher and the server fan.
	Spray = { id = 9120561607, gain = 0.6 }, -- Water Hose Gun 3, a long burst
	Gale = { id = 9120610374, gain = 0.8 }, -- Water Wake Constant 2: a hissing roar and deep wind
	-- Shortwave Radio Calls 3, 25 s: voices on the air, no word can be made out, so
	-- no real news and no real names. The talking channel of the radio (Comforts.luau).
	RadioTalk = { id = 9119106518, gain = 0.8 },
	NestHum = { id = 9112838465, gain = 0.9, speed = 0.85 }, -- Oil Refinery Ambience 2, 0:36: turbine whine. EON's machine
}
-- Beds for the desks that are not in Pack SPOTS.
local BEDS: { [string]: Loop } = {
	FOOD = { id = 9112840423, gain = 0.8 }, -- Old Ice Machine 2: a cold store's compressor
	AVIATION = { id = 9112812185, gain = 0.5 }, -- Landing Craft Interior 1, 0:36: gas turbines and air
}
-- Whole files for Sounds.luau.
local CLIPS: { [string]: number } = {
	WrongBlock = 9125661443, -- Metal Bangs Large Aircraft Fuselage
	LightsOut = 9117872810, -- Power Down 2
}

local LOAD_GAP = 0.5
local LOAD_WAIT = 12
local FADE_OUT = 0.3

local players: { [string]: { AudioPlayer } } = {} -- by bus and id: "Impact/9113169429"
local turns: { [AudioPlayer]: number } = {}
local started = false

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

function SoundSwap.asset(id: number): string
	return `rbxassetid://{id}`
end

-- Waits for a player's file, up to `seconds`. True once it is ready.
function SoundSwap.waitReady(p: AudioPlayer, seconds: number): boolean
	local giveUp = os.clock() + seconds
	while not p.IsReady and p.Parent and os.clock() < giveUp do
		task.wait(0.1)
	end
	return p.IsReady
end

function SoundSwap.loopFor(name: string): Loop?
	return if SoundSwap.ENABLED then LOOPS[name] else nil
end

function SoundSwap.beds(): { [string]: Loop }
	return if SoundSwap.ENABLED then BEDS else {}
end

function SoundSwap.clip(name: string): number?
	return if SoundSwap.ENABLED then CLIPS[name] else nil
end

-- A ready player for one of these ids: a free one if there is one.
local function pick(bus: string, ids: { number }): AudioPlayer?
	local start = math.random(#ids)
	local busy: AudioPlayer? = nil
	for step = 0, #ids - 1 do
		for _, p in players[`{bus}/{ids[(start + step - 1) % #ids + 1]}`] or {} do
			if p.IsReady then
				if not p.IsPlaying then
					return p
				end
				busy = busy or p
			end
		end
	end
	return busy
end

local function fire(p: AudioPlayer, ids: { number }, volume: number, cut: number?, fade: number?)
	local turn = (turns[p] or 0) + 1
	turns[p] = turn
	p:Stop()
	local id = tonumber((p.Name:gsub("Swap", ""))) or 0
	p.TimePosition = SoundLevels.starts(id)
	-- Ends a fade that is still running, which would pull this one down too.
	TweenService:Create(p, TweenInfo.new(0), { Volume = SoundLevels.volume(volume, ids, id) }):Play()
	p.PlaybackSpeed = 0.97 + math.random() * 0.06
	p:Play()
	if cut then
		task.delay(cut, function()
			if turns[p] == turn and p.IsPlaying then
				local seconds = fade or FADE_OUT
				TweenService:Create(p, TweenInfo.new(seconds), { Volume = 0 }):Play()
				task.delay(seconds, function()
					if turns[p] == turn then
						p:Stop()
					end
				end)
			end
		end)
	end
end

-- True if the library sound played, or was left out on purpose because too much
-- is sounding already (Mix.luau). `scale` makes it quieter or louder.
function SoundSwap.play(name: string, scale: number?): boolean
	local entry = SHORT[name]
	if not SoundSwap.ENABLED or not entry then
		return false
	end
	local p = pick(entry.bus, entry.ids)
	if not p then
		return false
	end
	if not Mix.allow(name, entry.bus, entry.counts, entry.gap) then
		return true
	end
	local share = scale or 1
	fire(p, entry.ids, entry.volume * share, entry.cut, entry.fade)
	local layer = entry.layer
	if layer then
		local under = pick(entry.bus, layer)
		if under then
			fire(under, layer, (entry.layerVolume or entry.volume) * share, entry.cut)
		end
	end
	return true
end

-- Takes one away before its end.
function SoundSwap.still(name: string, seconds: number)
	local entry = SHORT[name]
	for _, id in if entry then entry.ids else {} do
		for _, p in players[`{entry.bus}/{id}`] or {} do
			if p.IsPlaying then
				local turn = turns[p]
				TweenService:Create(p, TweenInfo.new(seconds), { Volume = 0 }):Play()
				task.delay(seconds, function()
					if turns[p] == turn then
						p:Stop()
					end
				end)
			end
		end
	end
end

-- Makes the players for these, one file every LOAD_GAP seconds from `after`:
-- one of each first, then the second voices.
local function load(names: { string }, folder: Instance, after: number)
	type Want = { bus: Mix.Bus, id: number }
	local queue: { Want } = {}
	for _, name in names do
		local entry = SHORT[name]
		for _, id in entry.ids do
			table.insert(queue, { bus = entry.bus, id = id })
		end
		for _, id in entry.layer or {} do
			table.insert(queue, { bus = entry.bus, id = id })
		end
	end
	for _, name in names do
		local entry = SHORT[name]
		for _ = 2, entry.voices or 1 do
			for _, id in entry.ids do
				table.insert(queue, { bus = entry.bus, id = id })
			end
		end
	end
	for index, want in queue do
		local id = want.id
		local key = `{want.bus}/{id}`
		local p = Instance.new("AudioPlayer")
		p.Name = `Swap{id}`
		p.Volume = 0
		p.Parent = folder
		wire(p, Mix.bus(want.bus))
		players[key] = players[key] or {}
		table.insert(players[key], p)
		task.delay(after + (index - 1) * LOAD_GAP, function()
			Loads.set(p, SoundSwap.asset(id))
			if not SoundSwap.waitReady(p, LOAD_WAIT) then
				-- One more try. Until then it is silent.
				Loads.again(p, SoundSwap.asset(id))
			end
		end)
	end
end

local home: Instance? = nil
function SoundSwap.start(folder: Instance, after: number)
	if not SoundSwap.ENABLED or started then
		return
	end
	started = true
	home = folder
	load(ORDER, folder, after)
end

local hasHunt = false
function SoundSwap.loadHunt()
	if home and not hasHunt then
		hasHunt = true
		load(HUNT_ORDER, home, 0)
	end
end

return SoundSwap
