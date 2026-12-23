--!strict
-- Library sounds that stand in for parts of our own pack. Our own UI sounds
-- are bright tuned beeps, which made the base sound like a till, not a silo
-- being taken. These are heavy switches, relays, klaxons and booms from
-- Roblox's own library (Pro Sound Effects), all checked on the Creator Store.
--
-- Turn ENABLED off and every sound is our own again, exactly as before.
-- Library files are not all equally loud, so every volume here is a first
-- guess: tune by ear in Studio.

local TweenService = game:GetService("TweenService")

local SoundSwap = {}
SoundSwap.ENABLED = true

-- `ids`: one is picked at random each play. `layer`: one of these plays with
-- it, at `layerVolume`. `voices`: players for each id, for sounds that come
-- fast. `cut`: fades out after this many seconds, for long files.
type Entry = {
	ids: { number },
	volume: number,
	layer: { number }?,
	layerVolume: number?,
	voices: number?,
	cut: number?,
}

-- Short sounds, by their name in the pack (Pack.play).
local SHORT: { [string]: Entry } = {
	-- Toggle Switch Metal Industrial Equipment 14, 12, 10
	Tap = { ids = { 9120094547, 9120093264, 9120102194 }, volume = 0.3, voices = 2 },
	-- Relay Clicks 15, 14
	Tick = { ids = { 9118138693, 9118138684 }, volume = 0.25, voices = 2 },
	-- The countdown's last seconds (Soundtrack COUNTDOWN): Boom Impact Deep
	-- Distant Thumping Hits, one 3.3 s hit with a long decay, faded at 1.1 s so
	-- the next second's hit starts clean. Same file as a Strike take.
	Count = { ids = { 9125404340 }, volume = 0.4, cut = 1.1 },
	-- Ghost flights: the interceptor leaving the rail (Whoosh Fast Rumbling Pass
	-- By 10, cut short) and the track going up (Explosions 8, Explosions 2).
	Launch = { ids = { 9120707659 }, volume = 0.35, voices = 2, cut = 1.6 },
	Splash = { ids = { 9114362396, 9114362625 }, volume = 0.45, voices = 2 },
	-- Switch Impact On Flip Up Large Metal 2
	Good = { ids = { 9119727134 }, volume = 0.45, voices = 2 },
	-- Siren Blat 2, Alarm Buzzer 3
	Bad = { ids = { 9119159511, 9113085665 }, volume = 0.3, voices = 2 },
	-- Submarine Alarm Klaxon 6
	Alert = { ids = { 9119662934 }, volume = 0.35 },
	-- Submarine Alarm Klaxon 3 (6 s, so cut short), Sci Fi Alarm Buzzy Whining Klaxon 2
	Klaxon = { ids = { 9119662649, 9118805665 }, volume = 0.35, cut = 2.6 },
	-- Deep Hits Big Reverberant Booms 1, 2, Boom Impact Deep Distant Thumping,
	-- under Metal Crash 4, 2, 7
	Strike = {
		ids = { 9125484526, 9125484367, 9125404340 },
		volume = 0.8,
		layer = { 9116546593, 9116546326, 9116547037 },
		layerVolume = 0.25,
	},
	-- Deep Hits Big Reverberant Booms (two other takes)
	Phase = { ids = { 9125484743, 9125484709 }, volume = 0.75 },
	-- Power Down 6, with Sub Boom Slapback Element 1
	Taken = { ids = { 9117873165 }, volume = 0.6, layer = { 9119661511 }, layerVolume = 0.5 },
	-- Giant Servo Motor Powering Up 2, Power Up Accelerating Motors 1
	Freed = { ids = { 9114583503, 9117882503 }, volume = 0.45, cut = 4 },
	-- A system came back weak: it shorts and flickers. Neon Zaps Broken
	-- Intermittent Lights 2, the start of the loop an owned console plays.
	Scar = { ids = { 9117070077 }, volume = 0.4, cut = 2.2 },
	-- Power Up Sweeteners 12
	Clear = { ids = { 9117888197 }, volume = 0.4 },
	-- Bicycle Tire Impact Metal Dumpster 13: a booming metal thunk
	Stall = { ids = { 9113432516 }, volume = 0.5 },
}
-- The order they load in: what is heard most comes first.
local ORDER = { "Tap", "Strike", "Bad", "Good", "Tick", "Count", "Alert", "Phase", "Taken", "Clear", "Freed", "Klaxon", "Stall", "Launch", "Splash", "Scar" }

-- Loops, by their name in the pack (Pack.loop and the beds). `gain` is times
-- the volume the pack would use.
export type Loop = { id: number, gain: number }
local LOOPS: { [string]: Loop } = {
	Static = { id = 9117070077, gain = 1 }, -- Neon Zaps Broken Intermittent Lights 2
	Hum3 = { id = 9114353539, gain = 1 }, -- Evil Drone Eerie 2
	Hum4 = { id = 9114353374, gain = 0.8 }, -- Evil Drone Deep Unsettling Rumbly Keening 3, a little lower
}
-- Beds for the consoles that had none. `spare` is our own part to use if the
-- library file does not load, at `spareGain`.
export type Bed = { id: number, gain: number, spare: string?, spareGain: number? }
local BEDS: { [string]: Bed } = {
	FOOD = { id = 9114036693, gain = 0.8 }, -- Deep Synthetic Drone 3: a cold store's compressor
	AVIATION = { id = 9114036717, gain = 0.7, spare = "Jet", spareGain = 0.4 }, -- Deep Synthetic Drone 2
}
-- Whole files for Sounds.luau and Soundtrack.luau, in place of parts of ours.
local CLIPS: { [string]: number } = {
	WrongBlock = 9113086633, -- Alarm Buzzer 4
	LightsOut = 9117872810, -- Power Down 2
	Low = 9117872810, -- Power Down 2, the Soundtrack's sting when the base is low
}

local LOAD_GAP = 0.5
local LOAD_WAIT = 12
local FADE_OUT = 0.3

local players: { [number]: { AudioPlayer } } = {}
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

function SoundSwap.beds(): { [string]: Bed }
	return if SoundSwap.ENABLED then BEDS else {}
end

function SoundSwap.clip(name: string): number?
	return if SoundSwap.ENABLED then CLIPS[name] else nil
end

-- A ready player for one of these ids: a free one if there is one.
local function pick(ids: { number }): AudioPlayer?
	local start = math.random(#ids)
	local busy: AudioPlayer? = nil
	for step = 0, #ids - 1 do
		for _, p in players[ids[(start + step - 1) % #ids + 1]] or {} do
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

local function fire(p: AudioPlayer, volume: number, cut: number?)
	local turn = (turns[p] or 0) + 1
	turns[p] = turn
	p:Stop()
	p.TimePosition = 0
	-- Ends a fade that is still running, which would pull this one down too.
	TweenService:Create(p, TweenInfo.new(0), { Volume = volume }):Play()
	p.PlaybackSpeed = 0.97 + math.random() * 0.06
	p:Play()
	if cut then
		task.delay(cut, function()
			if turns[p] == turn and p.IsPlaying then
				TweenService:Create(p, TweenInfo.new(FADE_OUT), { Volume = 0 }):Play()
				task.delay(FADE_OUT, function()
					if turns[p] == turn then
						p:Stop()
					end
				end)
			end
		end)
	end
end

-- True if the library sound played. `scale` makes it quieter or louder.
function SoundSwap.play(name: string, scale: number?): boolean
	local entry = SHORT[name]
	if not SoundSwap.ENABLED or not entry then
		return false
	end
	local p = pick(entry.ids)
	if not p then
		return false
	end
	local share = scale or 1
	fire(p, entry.volume * share, entry.cut)
	local layer = entry.layer
	if layer then
		local under = pick(layer)
		if under then
			fire(under, (entry.layerVolume or entry.volume) * share, entry.cut)
		end
	end
	return true
end

-- Makes the players, one file every LOAD_GAP seconds from `after`: one of
-- each first, then the second voices.
function SoundSwap.start(folder: Instance, output: Instance, after: number)
	if not SoundSwap.ENABLED or started then
		return
	end
	started = true
	local queue: { number } = {}
	for _, name in ORDER do
		local entry = SHORT[name]
		for _, id in entry.ids do
			table.insert(queue, id)
		end
		for _, id in entry.layer or {} do
			table.insert(queue, id)
		end
	end
	for _, name in ORDER do
		local entry = SHORT[name]
		for _ = 2, entry.voices or 1 do
			for _, id in entry.ids do
				table.insert(queue, id)
			end
		end
	end
	for index, id in queue do
		local p = Instance.new("AudioPlayer")
		p.Name = `Swap{id}`
		p.Volume = 0
		p.Parent = folder
		wire(p, output)
		players[id] = players[id] or {}
		table.insert(players[id], p)
		task.delay(after + (index - 1) * LOAD_GAP, function()
			p.Asset = SoundSwap.asset(id)
			if not SoundSwap.waitReady(p, LOAD_WAIT) then
				-- One more try. Until then the pack's own sound plays.
				p.Asset = ""
				p.Asset = SoundSwap.asset(id)
			end
		end)
	end
end

return SoundSwap
