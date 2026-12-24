--!strict
-- The score: licensed film music from Roblox's own library (APM Music), a new
-- track every time, stepping up with each phase. Over it go the stings: hits,
-- risers and stabs on the moments that matter (Moments.luau), and the music
-- drops out just before the big ones. No track runs a minute without a change.
-- During an assault the fight itself can take over: Doom when EON is winning,
-- Hero when the team is (see mood() and the numbers by LEVEL). Between rounds
-- it is Calm only at first: as the whole takeover grows it is Uneasy, then
-- Dread, and does not go back (shared/Mood.luau).
-- A hunting day has sets of its own for the drive out, the strike and the
-- escape, for each player where they are (HuntMusic.luau).
--
-- Every track was measured, and `loud` is its usual level, so they all play
-- equally loud whatever the recording.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Mood = require(ReplicatedStorage.Shared.Mood)
local Defeat = require(script.Parent.Defeat)
local HuntMusic = require(script.Parent.HuntMusic)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)
local Moments = require(script.Parent.Moments)
local Pack = require(script.Parent.Pack)
local SoundSwap = require(script.Parent.SoundSwap)

local Soundtrack = {}
-- Set to false to keep the plain phase lists during an assault, and Calm after a win.
Soundtrack.MOOD_MUSIC = true

type Track = { id: number, loud: number, from: number?, part: NumberRange? }

-- `from` skips a slow opening.
local LISTS: { [string]: { Track } } = {
	Calm = {
		{ id = 1838759899, loud = 0.085 },
		{ id = 1843866957, loud = 0.105 },
		{ id = 1843867314, loud = 0.055 },
		{ id = 1843821319, loud = 0.05 },
		{ id = 1846325632, loud = 0.08 },
	},
	-- Between rounds once EON has a hold on the world, and once it has most of
	-- it. All four are from one album, small string ensembles recorded at Abbey
	-- Road (KPM Main Series, Laura Rossi Dark Drama). All unmeasured, tune.
	Uneasy = {
		{ id = 9043585893, loud = 0.08 }, -- Night Search (b), 3:30: slow waves of strings
		{ id = 9043586295, loud = 0.08 }, -- The Missing (c), 3:04: dark, secretive strings
	},
	Dread = {
		{ id = 9043585865, loud = 0.1 }, -- The Monster in You (b), 2:41: "you are being watched", growling low strings
		{ id = 9043585698, loud = 0.1 }, -- Guilty (b), 3:35: deep strings, solo cello, far thumps
	},
	Think = {
		{ id = 1835899617, loud = 0.11 },
		{ id = 1839847752, loud = 0.09 },
		{ id = 9045232427, loud = 0.19 },
		{ id = 1843943906, loud = 0.05 },
	},
	-- Its own tense tracks, not Think's, so the first phase is no longer calm.
	-- The three trailer tracks are unmeasured, tune: 0.08 is the list's median.
	-- Trailer music is usually mastered hot, so if they come in too loud, raise
	-- `loud` toward 0.17 (the Rise4 and Climax median).
	Rise1 = {
		{ id = 1846265894, loud = 0.08 },
		{ id = 9044580204, loud = 0.08 }, -- Attack Formation (END) (Epic Score), 1:53: unmeasured, tune
		{ id = 1837824826, loud = 0.08 }, -- Ultimate Travesty (A) (Epic Score, Film Score), 1:37: unmeasured, tune
		{ id = 9042039434, loud = 0.08 }, -- Blindsided (Kosinus), 2:46: unmeasured, tune
	},
	Rise2 = {
		{ id = 107651138576223, loud = 0.095 },
		{ id = 1839238027, loud = 0.115 },
		{ id = 1848109123, loud = 0.175 },
	},
	Rise3 = {
		{ id = 9046674561, loud = 0.13 },
		{ id = 139561832987558, loud = 0.19 },
		{ id = 1843034048, loud = 0.2 },
		{ id = 9044846256, loud = 0.19 }, -- Escape Recursion (a edit 1) (KPM Trailers), 37 s: unmeasured, tune
	},
	Rise4 = {
		{ id = 1839260841, loud = 0.24 },
		{ id = 75790286893198, loud = 0.16, from = 74 },
		{ id = 9046506025, loud = 0.18, from = 40 },
	},
	Climax = {
		{ id = 1839498813, loud = 0.2 },
		{ id = 9046506025, loud = 0.16 },
		{ id = 1839260411, loud = 0.15 },
	},
	-- The team is fighting back and winning: saving the world. Played by mood()
	-- during an assault, and after a win. All unmeasured, tune: 0.17 is the
	-- Rise4 and Climax median.
	Hero = {
		{ id = 1837823897, loud = 0.17 }, -- You Were Born for This (A) (Aaron Sapp, Film Score), 2:18: unmeasured, tune
		{ id = 9044581775, loud = 0.17 }, -- Attack Formation (A) (Epic Score), 3:51: unmeasured, tune
		{ id = 9042040174, loud = 0.17 }, -- Gates Of Freedom (Kosinus), 2:59: unmeasured, tune
		{ id = 9044582534, loud = 0.17 }, -- Salvation Is In the Fight (B) (Epic Score), 2:41, no choir: unmeasured, tune
	},
	-- Systems falling, EON taking over, the team losing. Played by mood().
	-- All unmeasured, tune: 0.17 is the Rise4 and Climax median.
	Doom = {
		{ id = 9044584201, loud = 0.17 }, -- Evil Overlord (A) (Epic Score), 3:19: unmeasured, tune
		{ id = 9044714920, loud = 0.17 }, -- Massive Destruction (Kosinus), 3:25: unmeasured, tune
		{ id = 1841554557, loud = 0.17 }, -- Dark Empire (KPM Main), 2:24: unmeasured, tune
		{ id = 9042040296, loud = 0.17 }, -- Largely Outnumbered (Kosinus), 2:51: unmeasured, tune
	},
	-- A HUNTING DAY. No new music: these are tracks from the lists above. At the
	-- base it is Rise1, then Rise4, and never one of these, so that leaving is
	-- heard.
	Drive = {
		{ id = 1848109123, loud = 0.175 }, -- Mission Top Secret, 1:00
		{ id = 107651138576223, loud = 0.095 }, -- Night Fight 1, 1:41
	},
	Strike = {
		{ id = 1839238027, loud = 0.115 }, -- The Final Combat, 1:05
		{ id = 9046674561, loud = 0.13 }, -- Taiko Thunderstorm (ALT. 1), 2:27
		{ id = 1843034048, loud = 0.2 }, -- Thumped Out (Alternate Version), 1:23
	},
	Escape = {
		{ id = 9044846256, loud = 0.19 }, -- Escape Recursion (a edit 1), 0:37
		{ id = 139561832987558, loud = 0.19 }, -- Beyond Surrender (Underscore Version), 1:22
		{ id = 1839498813, loud = 0.2 }, -- Epic Modern Trailer, 1:29
	},
}
local FOR_STATE: { [string]: string } = {
	Quiet = "Calm",
	Order = "Calm",
	Alert = "Think",
	Hunt = "Think",
	Plant = "Rise2",
	Tower = "Rise2",
	Trap = "Think",
	Finale = "Climax",
	Launch = "Climax",
	Satellite = "Climax",
}
-- What the quieter lists turn into, by how far the takeover has got.
local BY_TIER: { [string]: { string } } = {
	Calm = { "Calm", "Uneasy", "Dread" },
	Think = { "Think", "Think", "Dread" },
}
-- About 1.6 times what it was (Calm 0.055 up to Climax 0.13): the music was
-- buried 10 to 17 dB under the effects.
local LEVEL: { [string]: number } = {
	Calm = 0.088,
	Uneasy = 0.1,
	Dread = 0.125,
	Think = 0.12,
	Rise1 = 0.085,
	Rise2 = 0.1,
	Rise3 = 0.115,
	Rise4 = 0.13,
	Climax = 0.15,
	Hero = 0.208,
	Doom = 0.135,
	Drive = 0.11,
	Strike = 0.125,
	Escape = 0.145,
}

-- The last 5 seconds of a timed phase. Samuel did not want a ticking clock, so
-- by default each second is a deep distant thump, like a hit on the base.
-- "Tick" brings back the old relay click, "Off" leaves those seconds to the
-- music. The camera kick in Cinema.luau stays either way.
local COUNTDOWN: "Thump" | "Tick" | "Off" = "Thump"

-- How the fight is going picks the music during an assault (mood() below).
-- EON holding 2 or more systems, or the base under 40 percent, is Doom. Late in
-- the takeover one system is enough, and 60 percent (shared/Mood.luau). A
-- system won back while EON holds at most one, or the closing stretch with
-- nothing held and the base at 60 or more, is Hero. Anything else plays the
-- phase's own Rise list. A list chosen this way plays at least MOOD_HOLD
-- seconds, so the music never flips back and forth.
local DOOM_SLACK = 5 -- Doom only lifts once the base is this much over the line again
local HERO_FROM = 60
local CLOSING_SECONDS = 40 -- the closing stretch: this much left on the clock, or the last wave
local MOOD_HOLD = 25
local DAWN_MUSIC_AT = 2.4 -- after a hunting day is won, when the lights are back
local WIN_MUSIC_AT = 6 -- seconds into a win before Hero comes in, after the win sound

-- Our own effects file: the parts are the ones in Sounds.luau.
local EFFECTS = 134570844653697

-- Hits. Each moment has a few, so none wears out.
local STINGS: { [string]: { Track } } = {
	Small = { { id = 1846902656, loud = 0.1 }, { id = 1846887425, loud = 0.115 }, { id = 9038132992, loud = 0.06 } },
	-- The last of Hazard, Big and Fear are unmeasured, tune: each list's median.
	Hazard = {
		{ id = 1837950656, loud = 0.2 },
		{ id = 9038130412, loud = 0.175 },
		{ id = 1843035158, loud = 0.14 },
		{ id = 9039981895, loud = 0.175 }, -- Hellish (Bruton), 6 s
	},
	Big = {
		{ id = 1842491883, loud = 0.165 },
		{ id = 1838970295, loud = 0.23 },
		{ id = 1841227589, loud = 0.26 },
		{ id = 1839571500, loud = 0.23, part = NumberRange.new(0, 4) }, -- Sudden Impact (Kosinus): its opening hit
	},
	Fear = {
		{ id = 1846441945, loud = 0.14 },
		{ id = 1841227385, loud = 0.21 },
		{ id = 1838970112, loud = 0.15 },
		{ id = 1835330595, loud = 0.15, part = NumberRange.new(0, 5) }, -- Bad Puncture Building Stabs (Aardvark): its first stabs
	},
	Rise = { { id = 9039937502, loud = 0.15 } },
	Build = { { id = 1837834390, loud = 0.16 }, { id = 1837834257, loud = 0.17 } },
	Taken = { { id = 1841227589, loud = 0.26 }, { id = 1842491883, loud = 0.165 } },
	Freed = { { id = EFFECTS, loud = 0.2, part = NumberRange.new(23.6, 26.6) } }, -- the start of the win
	Won = { { id = EFFECTS, loud = 0.2, part = NumberRange.new(23.6, 32.2) } }, -- EON is dark: the whole win
	Low = { { id = EFFECTS, loud = 0.2, part = NumberRange.new(32.7, 36.7) } }, -- the power going down
	-- EON takes another piece of the world: The Monster in You (sting), 0:24.
	Stage = { { id = 9043590051, loud = 0.1 } }, -- unmeasured, tune
}
-- Power Down 2 from the library in place of ours (SoundSwap.luau). Unmeasured, tune.
local lowSwap = SoundSwap.clip("Low")
if lowSwap then
	STINGS.Low = { { id = lowSwap, loud = 0.2 } }
end
local STING_LEVEL: { [string]: number } = { Small = 0.035, Hazard = 0.06, Big = 0.1, Fear = 0.08, Rise = 0.1, Build = 0.08, Taken = 0.12, Freed = 0.09, Won = 0.12, Low = 0.13, Stage = 0.15 }
local STING_REST: { [string]: number } = { Small = 14, Hazard = 9, Big = 6, Fear = 10, Rise = 20, Build = 8, Taken = 2, Freed = 3, Won = 5, Low = 10, Stage = 20 }
local LOUDEST = 3
local FADE = 2.2
local LOAD_SECONDS = 9
local LOAD_GAP = 0.6
local CHANGE_SECONDS = 46 -- then the next track, which can take a while to load
local REST_SECONDS = 9 -- the quiet after a round, before the music comes back
local REST_FADE = 4
local RESUME_ROOM = 60 -- a track picks up where it left off if this much is left
local RISE_SECONDS = 9.3 -- how long the riser climbs
local RISER_SECONDS = 4.6 -- how much of it a single strike gets
local RISER_GAP = 16
local RISER_SHARE = 0.6
local HUSH = 0.04
local HUSH_GAP = 12 -- the music only stops for a landing this often, not for every one
local DUCKED = 0.35 -- under the case score: still heard on a phone, where the score's bass is not
local NEAR_END = 12 -- the next track is asked for this long before a short one ends
local STING_WAIT = 0.15 -- time for an alarm about the same thing to start
local HEART = 0.8 -- the loudest the heartbeat ever gets in Sounds.luau
local RACE_SHARE = 0.7 -- of that, in the last moment before something lands
local YARD, AWAY = Vector3.new(0, 0, 50), 70 -- out on a hunting day, as in Countdown.luau

local changed = Instance.new("BindableEvent")
Soundtrack.Changed = changed.Event

local folder: Folder
local output: AudioFader
local musicBus: AudioFader
local stingPlayers: { [string]: AudioPlayer } = {}
local stingRuns: { [string]: number } = {}
local stingAt: { [string]: number } = {}
local stingTurn: { [string]: number } = {}

type Playing = { p: AudioPlayer, list: string, track: Track, began: number, asked: boolean? }
local current: Playing? = nil
local wantedList = ""
local lastId: { [string]: number } = {}
local leftAt: { [number]: number } = {}
local request = 0
local isDucked = false -- the case score, on the clock, has the floor
local isYielding = false -- a cutscene has its own music
local isAside = false -- a radio in the room is on

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

-- Music that is wanted now does not wait its turn behind the effects.
local function make(id: number, target: Instance, isUrgent: boolean?): AudioPlayer
	local p = Instance.new("AudioPlayer")
	p.Name = tostring(id)
	p.Volume = 0
	p.Parent = folder
	wire(p, target)
	Loads.set(p, `rbxassetid://{id}`, isUrgent)
	return p
end

-- True while this score is playing, or resting on purpose, so older loops can
-- step back.
local isResting = false
function Soundtrack.isOn(): boolean
	return current ~= nil or isResting
end

local function fadeOut(old: Playing, seconds: number)
	leftAt[old.track.id] = old.p.TimePosition
	TweenService:Create(old.p, TweenInfo.new(seconds), { Volume = 0 }):Play()
	task.delay(seconds + 0.1, function()
		old.p:Destroy()
	end)
end

local function choose(list: string): Track
	local tracks = LISTS[list]
	local choices: { Track } = {}
	for _, track in tracks do
		if track.id ~= lastId[list] and not (current and current.track.id == track.id) then
			table.insert(choices, track)
		end
	end
	return if #choices > 0 then choices[math.random(#choices)] else tracks[1]
end

-- A track that is likely next is fetched ahead, so that the music changes when
-- the moment does and not up to LOAD_SECONDS later. One at a time.
local warm: { list: string, track: Track, p: AudioPlayer }? = nil
local function cool()
	if warm then
		warm.p:Destroy()
		warm = nil
	end
end
local function warmUp(list: string?)
	if (if warm then warm.list else nil) == list then
		return
	end
	cool()
	if list then
		local track = choose(list)
		warm = { list = list, track = track, p = make(track.id, musicBus, true) }
	end
end

local function play(list: string)
	request += 1
	local mine = request
	wantedList = list
	isResting = false
	if list == "" then
		if current then
			fadeOut(current, 0.25)
			current = nil
			changed:Fire()
		end
		return
	end
	local ready = if warm and warm.list == list then warm else nil
	if ready then
		warm = nil
	end
	local track = if ready then ready.track else choose(list)
	task.spawn(function()
		local p = if ready then ready.p else make(track.id, musicBus, true)
		local giveUp = os.clock() + LOAD_SECONDS
		while not p.IsReady and os.clock() < giveUp do
			task.wait(0.1)
		end
		if mine ~= request then
			p:Destroy()
			return
		end
		if not p.IsReady then
			p:Destroy()
			-- Whatever was playing goes on. Try another in a while.
			task.wait(5)
			if mine == request then
				play(list)
			end
			return
		end
		lastId[list] = track.id
		local old = current
		local resume = leftAt[track.id]
		p.TimePosition = if resume and p.TimeLength - resume > RESUME_ROOM then resume else track.from or 0
		-- Some tracks are shorter than CHANGE_SECONDS. If the next one is slow
		-- to load, this one goes round again instead of leaving silence.
		p.Looping = true
		p:Play()
		local volume = math.min(LOUDEST, LEVEL[list] / track.loud)
		TweenService:Create(p, TweenInfo.new(if old then FADE else 0.8), { Volume = volume }):Play()
		current = { p = p, list = list, track = track, began = os.clock() }
		if old then
			fadeOut(old, FADE)
		end
		changed:Fire()
		p.Ended:Connect(function()
			if current and current.p == p and wantedList == list then
				play(list)
			end
		end)
	end)
end

-- A breath with no music at all, only the room, and then this list. Loud
-- moments only feel loud next to quiet ones.
local function rest(list: string)
	request += 1
	local mine = request
	wantedList = list
	isResting = true
	if current then
		fadeOut(current, REST_FADE)
		current = nil
	end
	changed:Fire()
	task.delay(REST_SECONDS, function()
		if mine == request then
			play(list)
		end
	end)
end

-- How loud the music is when nothing is fading it.
local function level(): number
	return if isYielding or isAside then 0 elseif isDucked then DUCKED else 1
end

function Soundtrack.duck(value: boolean)
	if isDucked ~= value and musicBus then
		isDucked = value
		if isYielding or isAside then
			return
		end
		TweenService:Create(musicBus, TweenInfo.new(1), { Volume = if value then DUCKED else 1 }):Play()
	end
end

-- Making room for EON and the alarms is the master mix's job (Mix.luau).
local dips = 0
-- The music stops dead for a moment, so that what comes next is heard.
function Soundtrack.hush(seconds: number)
	if isDucked or isYielding or isAside or not musicBus then
		return
	end
	dips += 1
	local mine = dips
	TweenService:Create(musicBus, TweenInfo.new(0.12), { Volume = HUSH }):Play()
	task.delay(seconds, function()
		if mine == dips and not isDucked and not isYielding and not isAside then
			TweenService:Create(musicBus, TweenInfo.new(0.35), { Volume = 1 }):Play()
		end
	end)
end

-- Steps aside while a cutscene plays its own music, and comes back after.
function Soundtrack.yield(value: boolean)
	if isYielding == value or not musicBus then
		return
	end
	isYielding = value
	TweenService:Create(musicBus, TweenInfo.new(if value then 0.8 else 2), { Volume = level() }):Play()
end

-- The same for a radio that somebody turned on close by (Comforts.luau): two pieces
-- of music at once are noise. Back quickly, since what ends it is often an alarm.
function Soundtrack.aside(value: boolean)
	if isAside == value or not musicBus then
		return
	end
	isAside = value
	if not isYielding then
		TweenService:Create(musicBus, TweenInfo.new(0.8), { Volume = level() }):Play()
	end
end

-- How near the thing is that is about to land, 0 to 1 (Countdown.luau): the
-- heartbeat comes up and races with it.
local nearNow = 0
function Soundtrack.race(near: number)
	nearNow = near
end
function Soundtrack.near(): number
	return nearNow
end

local function keyOf(track: Track): string
	return if track.part then `{track.id}/{track.part.Min}` else tostring(track.id)
end

-- `skip` starts that many seconds in, `share` makes it quieter.
local function strikeUp(track: Track, kind: string, skip: number, share: number): boolean
	local key = keyOf(track)
	local p = stingPlayers[key]
	if not p or not p.IsReady then
		return false
	end
	stingRuns[key] = (stingRuns[key] or 0) + 1
	p:Stop()
	p.TimePosition = (if track.part then track.part.Min else 0) + skip
	-- Ends a fade that is still running, which would pull this one down too.
	TweenService:Create(p, TweenInfo.new(0), { Volume = math.min(LOUDEST, STING_LEVEL[kind] / track.loud) * share }):Play()
	p:Play()
	return true
end

-- Takes a sting away before its end: what it was about is over.
function Soundtrack.still(kind: string, seconds: number)
	for _, track in STINGS[kind] do
		local key = keyOf(track)
		local p = stingPlayers[key]
		if p and p.IsPlaying then
			local run = stingRuns[key]
			TweenService:Create(p, TweenInfo.new(seconds), { Volume = 0 }):Play()
			task.delay(seconds, function()
				if stingRuns[key] == run then
					p:Stop()
				end
			end)
		end
	end
end

function Soundtrack.sting(kind: string)
	local list = STINGS[kind]
	if not list or not output or os.clock() - (stingAt[kind] or -100) < STING_REST[kind] then
		return
	end
	for _ = 1, #list do
		stingTurn[kind] = (stingTurn[kind] or math.random(#list)) % #list + 1
		local track = list[stingTurn[kind]]
		if strikeUp(track, kind, 0, 1) then
			stingAt[kind] = os.clock()
			return
		end
	end
end

local started = false
function Soundtrack.start(round: Instance)
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "RogueSoundtrack"
	folder.Parent = SoundService
	output = Mix.bus("Music")
	musicBus = Instance.new("AudioFader")
	musicBus.Parent = folder
	wire(musicBus, output)

	-- How many systems EON holds right now (the Owned list).
	local ownedCount = 0
	local function countOwned()
		local ok, list = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Owned") or "[]") :: string)
		end)
		ownedCount = if ok and type(list) == "table" then #list else 0
	end
	round:GetAttributeChangedSignal("Owned"):Connect(countOwned)
	countOwned()

	-- How far the whole takeover has got, for the whole game and not one round.
	local reach = 0
	local tier = 1
	local function readReach()
		reach = Mood.of(round:GetAttribute("Mood"), round:GetAttribute("TakeoverStage"))
		tier = Mood.tier(reach, tier)
	end
	readReach()

	local freedAt = -100 -- when a system was last won back in this assault
	local moodNow = "" -- "Hero", "Doom", or "" for the phase's own list
	local moodAt = -100 -- when moodNow last changed

	-- Which way the assault is going, as a list name. Doom wins over Hero.
	local function mood(clock: number): string
		local integrity = (round:GetAttribute("Integrity") or 100) :: number
		local floor = Mood.doomBelow(reach) + (if moodNow == "Doom" then DOOM_SLACK else 0)
		if ownedCount >= Mood.doomSystems(reach) or integrity < floor then
			return "Doom"
		end
		local left = ((round:GetAttribute("EndsAt") or 0) :: number) - Workspace:GetServerTimeNow()
		local isClosing = round:GetAttribute("LastWave") == true or (left > 0 and left <= CLOSING_SECONDS)
		local isComeback = clock - freedAt < Mood.heroSeconds(reach) and ownedCount <= 1
		if isComeback or (isClosing and ownedCount == 0 and integrity >= HERO_FROM) then
			return "Hero"
		end
		return ""
	end

	-- A HUNTING DAY: what this player is in the middle of.
	local function read(name: string): any
		local text = round:GetAttribute(name)
		if type(text) ~= "string" or text == "" then
			return nil
		end
		local ok, data = pcall(function()
			return HttpService:JSONDecode(text)
		end)
		return if ok and type(data) == "table" then data else nil
	end
	local huntList, huntAt = "", -100
	local homeAt, overAt = -100, -100
	local isAway = false
	local function huntNow(clock: number): HuntMusic.Now?
		local hunt, ending = read("Hunt"), read("HuntEnd")
		if not hunt and not ending then
			return nil
		end
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			-- A little slack, so that standing on the line does not change it.
			local away = ((root.Position - YARD) * Vector3.new(1, 0, 1)).Magnitude
			isAway = away > (if isAway then AWAY - 15 else AWAY)
		end
		local sortie = read("Sortie")
		local floor = Mood.doomBelow(reach) + (if huntList == "Doom" then DOOM_SLACK else 0)
		return {
			isAway = isAway,
			sortie = if sortie and sortie.hunt
				then { stage = sortie.stage, hasLeft = sortie.hasLeft == true, isOver = sortie.ramp == nil }
				else nil,
			phase = (round:GetAttribute("Phase") or 1) :: number,
			integrity = (round:GetAttribute("Integrity") or 100) :: number,
			doomBelow = floor,
			left = ((round:GetAttribute("EndsAt") or 0) :: number) - Workspace:GetServerTimeNow(),
			sinceHome = clock - homeAt,
			isFound = hunt ~= nil and hunt.place ~= nil,
			outcome = (round:GetAttribute("Outcome") or "") :: string,
			sinceOver = clock - overAt,
			ending = if ending then { isWin = ending.isWin == true, base = ending.base or 0 } else nil,
		}
	end
	round:GetAttributeChangedSignal("Surge"):Connect(function()
		homeAt = os.clock() -- a core has come home (server/Hunt.luau)
	end)

	local stateBefore = ""
	local function follow()
		local state = round:GetAttribute("State") :: string
		local isAfterRound = state == "Quiet" and stateBefore == "Result"
		stateBefore = state
		local clockNow = os.clock()
		local hunt = huntNow(clockNow)
		if hunt then
			local wanted = HuntMusic.list(hunt)
			local isAtOnce = HuntMusic.AT_ONCE[wanted] or HuntMusic.AT_ONCE[huntList]
			if wanted ~= huntList and (isAtOnce or clockNow - huntAt >= MOOD_HOLD) then
				huntList, huntAt = wanted, clockNow
			end
			if huntList ~= wantedList then
				play(huntList)
			end
			warmUp(HuntMusic.next(hunt))
			return
		elseif huntList ~= "" then
			huntList, homeAt = "", -100
			cool()
		end
		local list = FOR_STATE[state] or ""
		if Soundtrack.MOOD_MUSIC and BY_TIER[list] then
			list = BY_TIER[list][tier]
		end
		if state == "Assault" then
			list = `Rise{math.clamp((round:GetAttribute("Phase") or 1) :: number, 1, 4)}`
			if Soundtrack.MOOD_MUSIC and round:GetAttribute("Outcome") == "" then
				local clock = os.clock()
				local wanted = mood(clock)
				if wanted ~= moodNow and clock - moodAt >= MOOD_HOLD then
					moodNow, moodAt = wanted, clock
				end
			end
			if moodNow ~= "" then
				list = moodNow
			end
		else
			-- Each assault starts from the phase lists again.
			moodNow, moodAt, freedAt = "", -100, -100
			if state == "Losing" then
				list = "Rise4"
			end
		end
		if isAfterRound then
			rest(list)
		elseif list ~= wantedList then
			-- Darker music can wait for the end of the breath.
			if isResting and state == "Quiet" then
				rest(list)
			else
				play(list)
			end
		end
	end
	for _, name in { "Mood", "TakeoverStage" } do
		round:GetAttributeChangedSignal(name):Connect(function()
			readReach()
			-- A result keeps its own music until the next round starts.
			if round:GetAttribute("State") ~= "Result" then
				follow()
			end
		end)
	end
	local stageNow = (round:GetAttribute("TakeoverStage") or 0) :: number
	round:GetAttributeChangedSignal("TakeoverStage"):Connect(function()
		local stage = (round:GetAttribute("TakeoverStage") or 0) :: number
		local isMore = stage > stageNow
		stageNow = stage
		if isMore and round:GetAttribute("State") ~= "Result" then
			Soundtrack.hush(1)
			Soundtrack.sting("Stage")
		end
	end)
	round:GetAttributeChangedSignal("Outcome"):Connect(function()
		if round:GetAttribute("Outcome") ~= "" then
			overAt = os.clock()
		end
		if read("Hunt") then
			follow()
		end
	end)
	for _, name in { "Hunt", "HuntEnd", "Sortie" } do
		round:GetAttributeChangedSignal(name):Connect(function()
			if huntList ~= "" or read("Hunt") or read("HuntEnd") then
				follow()
			end
		end)
	end
	-- A hunting day is won: not a sound in the dark, and then the sun comes up.
	round:GetAttributeChangedSignal("Dawn"):Connect(function()
		if round:GetAttribute("Dawn") == true then
			Soundtrack.hush(DAWN_MUSIC_AT)
			task.wait(DAWN_MUSIC_AT)
			if round:GetAttribute("Dawn") == true then
				play(if Soundtrack.MOOD_MUSIC then "Hero" else "Calm")
			end
		end
	end)
	round:GetAttributeChangedSignal("State"):Connect(function()
		follow()
		local state = round:GetAttribute("State")
		Soundtrack.still("Rise", 0.3)
		Soundtrack.still("Build", 0.3)
		if state == "Assault" then
			Soundtrack.sting("Big")
		elseif state == "Result" then
			local isLost = round:GetAttribute("Outcome") ~= "Win"
			if isLost then
				-- Nothing but the breakers, until EON opens its eye. Then the cut
				-- to black takes all of it away at once.
				for kind in STINGS do
					Soundtrack.still(kind, 0.8)
				end
				task.delay(Defeat.EYE_AT, function()
					if round:GetAttribute("State") == "Result" then
						Soundtrack.sting("Fear")
					end
				end)
				task.delay(Defeat.CUT_AT, function()
					if round:GetAttribute("State") == "Result" then
						Soundtrack.still("Fear", 0.05)
					end
				end)
			end
			-- The room does not go quiet for long. A win gets the Hero music.
			task.delay(if isLost then Defeat.BACK_AT + 0.5 else WIN_MUSIC_AT, function()
				if round:GetAttribute("State") == "Result" and wantedList == "" then
					play(if not isLost and Soundtrack.MOOD_MUSIC then "Hero" else "Calm")
				end
			end)
		end
	end)
	round:GetAttributeChangedSignal("Phase"):Connect(function()
		follow()
		if ((round:GetAttribute("Phase") or 0) :: number) > 1 then
			-- With the card, on the hit of the phase sound (PhaseHud.luau).
			task.wait(0.3)
			Soundtrack.hush(0.6)
			task.wait(0.5)
			if round:GetAttribute("Outcome") == "" then
				Soundtrack.sting("Big")
			end
		end
	end)
	Moments.start(round)
	Moments.Happened:Connect(function(name: string)
		if name == "Taken" then
			Soundtrack.hush(0.5)
			Soundtrack.sting("Taken")
		elseif name == "Struck" then
			Soundtrack.sting("Fear")
		elseif name == "Freed" then
			if round:GetAttribute("State") == "Assault" then
				freedAt = os.clock()
			end
			Soundtrack.sting("Freed")
		elseif name == "Low" then
			-- After the hit that did it.
			task.wait(1)
			Soundtrack.hush(1.4)
			Soundtrack.sting("Low")
		elseif name == "LastWave" then
			Soundtrack.sting("Big")
			-- The one alarm of the night that goes on.
			Pack.play("Siren")
		elseif name == "Last" then
			-- An assault has its riser, and the case score is written to the clock.
			local state = round:GetAttribute("State")
			if state ~= "Assault" and state ~= "Losing" then
				Soundtrack.sting("Build")
			end
		elseif name == "Second" then
			if COUNTDOWN == "Thump" then
				-- The pack's own thunk until the library file loads, never a click.
				Pack.play("Count")
			elseif COUNTDOWN == "Tick" then
				Pack.play("Tick")
			end
		end
	end)

	-- The heartbeat is in Sounds.luau, turned low for most of an assault. Under
	-- 25 percent a second way out brings it up to its loudest, in the same beat.
	local heart = Instance.new("AudioFader")
	heart.Name = "Heart"
	heart.Volume = 0
	heart.Parent = folder
	wire(heart, output)
	local pulse: AudioPlayer? = nil
	local function beat()
		local isLow = Moments.isLow()
		local share = if isLow then 1 else nearNow * RACE_SHARE
		if share > 0 and not pulse then
			local sounds = SoundService:FindFirstChild("RogueSounds")
			local found = sounds and sounds:FindFirstChild("Pulse")
			if found and found:IsA("AudioPlayer") then
				pulse = found
				wire(found, heart)
			end
		end
		local goal = if share > 0 and pulse then math.clamp(HEART * share / math.max(pulse.Volume, 0.05) - 1, 0, 8) else 0
		if math.abs(goal - heart.Volume) > 0.005 then
			heart.Volume += (goal - heart.Volume) * 0.2
		end
	end

	-- The last seconds before a strike lands: a climb, then nothing, then the
	-- hit. If somebody stops it in time the climb just falls away.
	local riserOn, isHushed = false, false
	local hushAt = -HUSH_GAP
	local riserAt = -RISER_GAP
	local riserEnds = 0
	local function climb(clock: number)
		local left = if round:GetAttribute("Outcome") == "" then Moments.landing() else nil
		if riserOn then
			if not left or math.abs(clock + left - riserEnds) > 0.6 then
				riserOn = false
				-- Gone because it landed, or because it was stopped.
				Soundtrack.still("Rise", 0.35)
			end
		elseif left and left < RISER_SECONDS and left > 3 and clock - riserAt > RISER_GAP then
			local track = STINGS.Rise[1]
			local p = stingPlayers[keyOf(track)]
			-- The assault's own climb goes first.
			if p and not p.IsPlaying and strikeUp(track, "Rise", RISE_SECONDS - left, RISER_SHARE) then
				riserOn, riserAt, riserEnds = true, clock, clock + left
			end
		end
		if left and left < 0.45 then
			if not isHushed then
				isHushed = true
				if clock - hushAt > HUSH_GAP then
					hushAt = clock
					Soundtrack.hush(0.8)
				end
			end
		elseif isHushed then
			isHushed = false
		end
	end

	local known: { [number]: boolean } = {}
	local function listen(name: string, kind: string)
		round:GetAttributeChangedSignal(name):Connect(function()
			local ok, list = pcall(function()
				return HttpService:JSONDecode(round:GetAttribute(name) :: string)
			end)
			if not ok or type(list) ~= "table" then
				return
			end
			for _, item in list do
				local key = if name == "Hazards" then -item.id else item.id
				if not known[key] then
					known[key] = true
					if not item.retake then
						-- One or the other: the strike alarm (CrisisHud, HazardHud) or
						-- the hit, never both on top of each other.
						task.delay(STING_WAIT, function()
							if not Mix.isHeld("Alarm") then
								Soundtrack.sting(kind)
							end
						end)
					end
				end
			end
		end)
	end
	listen("Crises", "Small")
	listen("Hazards", "Hazard")

	-- Climbs into the last seconds of an assault's clock.
	local riseFor = 0
	local checkAt = 0
	local moodCheckAt = 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock < checkAt then
			return
		end
		checkAt = clock + 0.1
		beat()
		climb(clock)
		-- The mood follows the fight, checked twice a second.
		if clock >= moodCheckAt and Soundtrack.MOOD_MUSIC and (round:GetAttribute("State") == "Assault" or huntList ~= "" or read("HuntEnd")) then
			moodCheckAt = clock + 0.5
			follow()
		end
		local playing = current
		if playing and not isDucked and playing.list == wantedList then
			-- A short track asks for the next a little before its end, so they
			-- cross over instead of going round.
			local p = playing.p
			local isNearEnd = not playing.asked
				and p.TimeLength > 0
				and p.TimeLength - p.TimePosition < NEAR_END
				and clock - playing.began > 5
			if clock - playing.began > CHANGE_SECONDS or isNearEnd then
				playing.began = clock -- asked for once
				playing.asked = true
				play(wantedList)
			end
		end
		if round:GetAttribute("State") ~= "Assault" then
			return
		end
		local endsAt = round:GetAttribute("EndsAt") :: number
		local left = endsAt - Workspace:GetServerTimeNow()
		if left < 9.3 and left > 7 and riseFor ~= endsAt then
			riseFor = endsAt
			Soundtrack.sting("Rise")
		end
	end)

	task.spawn(function()
		follow()
		-- Stings load one at a time, after the first track.
		task.wait(3)
		for _, list in STINGS do
			for _, track in list do
				local key = keyOf(track)
				if stingPlayers[key] then
					continue -- some moments share one
				end
				local p = make(track.id, output)
				if track.part then
					p.PlaybackRegion = track.part
				end
				stingPlayers[key] = p
				task.wait(LOAD_GAP)
			end
		end
	end)
end

return Soundtrack
