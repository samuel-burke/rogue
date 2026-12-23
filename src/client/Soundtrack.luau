--!strict
-- The score: licensed film music from Roblox's own library (APM Music), a new
-- track every time, stepping up with each phase. Over it go the stings: hits,
-- risers and stabs on the moments that matter.
--
-- Every track was measured, and `loud` is its usual level, so they all play
-- equally loud whatever the recording.

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

type Track = { id: number, loud: number, from: number? }

-- `from` skips a slow opening.
local LISTS: { [string]: { Track } } = {
	Calm = {
		{ id = 1838759899, loud = 0.085 },
		{ id = 1843866957, loud = 0.105 },
		{ id = 1843867314, loud = 0.055 },
		{ id = 1843821319, loud = 0.05 },
		{ id = 1846325632, loud = 0.08 },
	},
	Think = {
		{ id = 1835899617, loud = 0.11 },
		{ id = 1839847752, loud = 0.09 },
		{ id = 9045232427, loud = 0.19 },
		{ id = 1843943906, loud = 0.05 },
	},
	Rise1 = {
		{ id = 1839847752, loud = 0.09 },
		{ id = 1835899617, loud = 0.11 },
		{ id = 1846265894, loud = 0.08 },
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
}
local FOR_STATE: { [string]: string } = {
	Quiet = "Calm",
	Order = "Calm",
	Alert = "Think",
	Hunt = "Think",
	Plant = "Rise2",
	Trap = "Think",
	Finale = "Climax",
	Satellite = "Climax",
}
local LEVEL: { [string]: number } = { Calm = 0.055, Think = 0.075, Rise1 = 0.085, Rise2 = 0.1, Rise3 = 0.115, Rise4 = 0.13, Climax = 0.13 }

-- Hits. Each moment has a few, so none wears out.
local STINGS: { [string]: { Track } } = {
	Small = { { id = 1846902656, loud = 0.1 }, { id = 1846887425, loud = 0.115 }, { id = 9038132992, loud = 0.06 } },
	Hazard = { { id = 1837950656, loud = 0.2 }, { id = 9038130412, loud = 0.175 }, { id = 1843035158, loud = 0.14 } },
	Big = { { id = 1842491883, loud = 0.165 }, { id = 1838970295, loud = 0.23 }, { id = 1841227589, loud = 0.26 } },
	Fear = { { id = 1846441945, loud = 0.14 }, { id = 1841227385, loud = 0.21 }, { id = 1838970112, loud = 0.15 } },
	Rise = { { id = 9039937502, loud = 0.15 } },
	Build = { { id = 1837834390, loud = 0.16 }, { id = 1837834257, loud = 0.17 } },
}
local STING_LEVEL: { [string]: number } = { Small = 0.09, Hazard = 0.15, Big = 0.18, Fear = 0.15, Rise = 0.16, Build = 0.13 }
local STING_REST: { [string]: number } = { Small = 7, Hazard = 3, Big = 2, Fear = 4, Rise = 20, Build = 8 }
local LOUDEST = 3
local FADE = 2.2
local LOAD_SECONDS = 9
local LOAD_GAP = 0.6

local Soundtrack = {}
local changed = Instance.new("BindableEvent")
Soundtrack.Changed = changed.Event

local folder: Folder
local output: AudioDeviceOutput
local musicBus: AudioFader
local stingPlayers: { [number]: AudioPlayer } = {}
local stingAt: { [string]: number } = {}
local stingTurn: { [string]: number } = {}

type Playing = { p: AudioPlayer, list: string, track: Track }
local current: Playing? = nil
local wantedList = ""
local lastId: { [string]: number } = {}
local request = 0
local isDucked = false -- the case score, on the clock, has the floor

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

local function make(id: number, target: Instance): AudioPlayer
	local p = Instance.new("AudioPlayer")
	p.Name = tostring(id)
	p.Volume = 0
	p.Parent = folder
	wire(p, target)
	p.Asset = `rbxassetid://{id}`
	return p
end

-- True while a track of this score is playing, so older loops can step back.
function Soundtrack.isOn(): boolean
	return current ~= nil
end

local function fadeOut(old: Playing, seconds: number)
	TweenService:Create(old.p, TweenInfo.new(seconds), { Volume = 0 }):Play()
	task.delay(seconds + 0.1, function()
		old.p:Destroy()
	end)
end

local function play(list: string)
	request += 1
	local mine = request
	wantedList = list
	if list == "" then
		if current then
			fadeOut(current, 0.25)
			current = nil
			changed:Fire()
		end
		return
	end
	local tracks = LISTS[list]
	local choices: { Track } = {}
	for _, track in tracks do
		if track.id ~= lastId[list] and not (current and current.track.id == track.id) then
			table.insert(choices, track)
		end
	end
	local track = if #choices > 0 then choices[math.random(#choices)] else tracks[1]
	task.spawn(function()
		local p = make(track.id, musicBus)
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
		p.TimePosition = track.from or 0
		p:Play()
		local volume = math.min(LOUDEST, LEVEL[list] / track.loud)
		TweenService:Create(p, TweenInfo.new(if old then FADE else 0.8), { Volume = volume }):Play()
		current = { p = p, list = list, track = track }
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

function Soundtrack.duck(value: boolean)
	if isDucked ~= value and musicBus then
		isDucked = value
		TweenService:Create(musicBus, TweenInfo.new(1), { Volume = if value then 0 else 1 }):Play()
	end
end

-- Lets EON be heard.
local dips = 0
function Soundtrack.dip(seconds: number)
	if isDucked or not musicBus then
		return
	end
	dips += 1
	local mine = dips
	TweenService:Create(musicBus, TweenInfo.new(0.4), { Volume = 0.45 }):Play()
	task.delay(seconds, function()
		if mine == dips and not isDucked then
			TweenService:Create(musicBus, TweenInfo.new(1.2), { Volume = 1 }):Play()
		end
	end)
end

function Soundtrack.sting(kind: string)
	local list = STINGS[kind]
	if not list or not output or os.clock() - (stingAt[kind] or -100) < STING_REST[kind] then
		return
	end
	for _ = 1, #list do
		stingTurn[kind] = (stingTurn[kind] or math.random(#list)) % #list + 1
		local track = list[stingTurn[kind]]
		local p = stingPlayers[track.id]
		if p and p.IsReady then
			stingAt[kind] = os.clock()
			p:Stop()
			p.TimePosition = 0
			p.Volume = math.min(LOUDEST, STING_LEVEL[kind] / track.loud)
			p:Play()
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
	output = Instance.new("AudioDeviceOutput")
	output.Parent = folder
	musicBus = Instance.new("AudioFader")
	musicBus.Parent = folder
	wire(musicBus, output)

	local function follow()
		local state = round:GetAttribute("State") :: string
		local list = FOR_STATE[state] or ""
		if state == "Assault" then
			list = `Rise{math.clamp((round:GetAttribute("Phase") or 1) :: number, 1, 4)}`
		elseif state == "Losing" then
			list = "Rise4"
		end
		if list ~= wantedList then
			play(list)
		end
	end
	round:GetAttributeChangedSignal("State"):Connect(function()
		follow()
		local state = round:GetAttribute("State")
		if state == "Assault" then
			Soundtrack.sting("Big")
		elseif state == "Result" then
			if round:GetAttribute("Outcome") ~= "Win" then
				Soundtrack.sting("Fear")
			end
			-- The room does not go quiet for long.
			task.delay(6, function()
				if round:GetAttribute("State") == "Result" and wantedList == "" then
					play("Calm")
				end
			end)
		end
	end)
	round:GetAttributeChangedSignal("Phase"):Connect(function()
		follow()
		if ((round:GetAttribute("Phase") or 0) :: number) > 1 then
			Soundtrack.sting("Big")
		end
	end)
	round:GetAttributeChangedSignal("Struck"):Connect(function()
		Soundtrack.sting("Fear")
	end)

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
						Soundtrack.sting(kind)
					end
				end
			end
		end)
	end
	listen("Crises", "Small")
	listen("Hazards", "Hazard")

	-- Climbs into the last seconds of an assault's clock.
	local riseFor = 0
	RunService.Heartbeat:Connect(function()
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
				stingPlayers[track.id] = make(track.id, output)
				task.wait(LOAD_GAP)
			end
		end
	end)
end

return Soundtrack
