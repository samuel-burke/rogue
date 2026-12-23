--!strict
-- The real clock of the game. EON takes the digital world one piece at a time.
-- It creeps up on its own, jumps when the team slips and gives back a little
-- when they win, but a stage it has taken is never given back.
--
-- It also directs EON: it watches how the team plays and picks one fair moment
-- at a time from what EON holds, then lets them rest. No moment touches a
-- clue or an answer, and each can be checked or waited out.
--
-- Shared on the round folder, for the screens:
--   TakeoverStage  0 to 6
--   Takeover       0 to 1, in steps of 0.02
--   Report         a news line on the map wall, or ""
--   DarkStation    the station that is off for a moment, or ""
-- A RemoteEvent TeamMessage goes only to the player who gets a message.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

-- From nothing to everything, if nobody wins or slips.
local FULL_SECONDS = 20 * 60
-- How far EON has to be to take each stage: news, messages, locks, power,
-- machines, everything.
local STAGES = { 0.05, 0.16, 0.3, 0.45, 0.62, 1 }

-- Quiet time between moments, by how many are playing.
local REST_SECONDS = { 150, 110, 85, 65 }
local FIRST_REST = 40
-- A moment that slows a case down ends with at least this much clock left.
local SPARE_SECONDS = 45

local LOOK_SECONDS = 10
local ALONE_DISTANCE = 40
local CAMPING_LOOKS = 5
local NEAR_STATION = 11
-- A message never claims a station this close to its sender or reader.
local CLAIM_DISTANCE = 22

type MomentInfo = {
	stage: number,
	seconds: number,
	states: { [string]: boolean },
	-- It costs the team time, so it must leave them enough.
	slows: boolean?,
	minPlayers: number?,
}

local MOMENTS: { [string]: MomentInfo } = {
	FalseReport = { stage = 1, seconds = 25, states = { Order = true, Alert = true, Hunt = true, Plant = true } },
	FakeMessage = { stage = 2, seconds = 20, minPlayers = 2, states = { Order = true, Alert = true, Hunt = true, Plant = true } },
	LockRefused = { stage = 3, seconds = 35, slows = true, states = { Alert = true, Plant = true } },
	StationDark = { stage = 4, seconds = 15, slows = true, states = { Alert = true } },
	-- Long, because they walk in from far away.
	Robots = { stage = 5, seconds = 100, slows = true, states = { Alert = true, Plant = true } },
}
type Made = { data: { [string]: any }, begin: (() -> ())?, finish: (() -> ())? }

local KINDS = { "FalseReport", "FakeMessage", "LockRefused", "StationDark", "Robots" }

-- What each thing I am told about does to EON's confidence. A team doing well
-- sees more of it. A team in trouble is left alone for longer.
local MOOD: { [string]: number } = {
	FastSolve = 0.3,
	TrickCaught = 0.2,
	SlowSolve = -0.2,
	WrongBlock = -0.25,
	TrickFooled = -0.15,
	LostCase = -0.35,
	PlayerAlone = 0,
	PlayerCamping = 0,
	-- These only move the clock.
	WonCase = 0,
	DriveWasted = 0,
}

local MESSAGES = {
	"I am at %s. My screen went black. Come and read yours to me.",
	"I am at %s. Do not block anything until I get back.",
	"I am at %s. I found something. Do not say it out loud, just come.",
	"I am at %s. Stop reading. I already have the answer.",
}

local Takeover = {}

-- What to pass to :add(). Kept here so they are tuned next to the clock.
Takeover.Amounts = table.freeze({
	WrongBlock = 0.04,
	LostCase = 0.1,
	TrickFooled = 0.05,
	DriveWasted = 0.25,
	WonCase = -0.05,
	TrickCaught = -0.02,
})
Takeover.Stages = STAGES

export type Takeover = {
	-- (stage: number)
	StageTaken: RBXScriptSignal,
	-- (kind: string, data: { [string]: any })
	Moment: RBXScriptSignal,
	MomentEnded: RBXScriptSignal,
	start: (self: Takeover) -> (),
	stop: (self: Takeover) -> (),
	add: (self: Takeover, amount: number) -> (),
	note: (self: Takeover, kind: string, player: Player?) -> (),
	getStage: (self: Takeover) -> number,
	getProgress: (self: Takeover) -> number,
}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function present(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if rootOf(player) then
			table.insert(list, player)
		end
	end
	return list
end

local function nearestStation(player: Player): string?
	local root = rootOf(player)
	if root then
		for _, info in Config.Stations do
			if (root.Position - info.position).Magnitude <= NEAR_STATION then
				return info.name
			end
		end
	end
	return nil
end

-- `speed` runs the whole clock faster or slower, to suit the team.
-- In Studio, TakeoverSpeed on Workspace does the same for a real game.
function Takeover.new(round: Instance, random: Random, speed: number?): Takeover
	local stageTaken = Instance.new("BindableEvent")
	local moment = Instance.new("BindableEvent")
	local momentEnded = Instance.new("BindableEvent")

	local found = round:FindFirstChild("TeamMessage")
	local message: RemoteEvent
	if found and found:IsA("RemoteEvent") then
		message = found
	else
		message = Instance.new("RemoteEvent")
		message.Name = "TeamMessage"
		message.Parent = round
	end

	local progress, stage = 0, 0
	local running = false
	-- Goes up on every start and stop, so an old loop ends itself.
	local version = 0

	local mood = 0
	local current: { kind: string, data: { [string]: any }, left: number, finish: (() -> ())? }? = nil
	local rest = FIRST_REST
	local lastKind = ""
	local freshKind: string? = nil
	local fooled = 0
	-- Seconds since a player was last seen alone, or stayed at one station.
	local alone: Player? = nil
	local aloneAge = 0
	local camped: string? = nil
	local campedAge = 0
	local sinceLook = 0
	local stays: { [Player]: { station: string, looks: number } } = {}

	round:SetAttribute("Takeover", 0)
	round:SetAttribute("TakeoverStage", 0)
	round:SetAttribute("Report", "")
	round:SetAttribute("DarkStation", "")

	local function getSpeed(): number
		local tuned = if RunService:IsStudio() then Workspace:GetAttribute("TakeoverSpeed") else nil
		return (speed or 1) * (if type(tuned) == "number" then math.clamp(tuned, 0, 100) else 1)
	end

	local function add(amount: number)
		local floor = if stage > 0 then STAGES[stage] else 0
		progress = math.clamp(progress + amount, floor, 1)
		local shown = math.floor(progress * 50) / 50
		if round:GetAttribute("Takeover") ~= shown then
			round:SetAttribute("Takeover", shown)
		end
		-- A big jump can take more than one. Each is announced in order.
		while stage < #STAGES and progress >= STAGES[stage + 1] do
			stage += 1
			for kind, info in MOMENTS do
				if info.stage == stage then
					freshKind = kind
				end
			end
			round:SetAttribute("TakeoverStage", stage)
			stageTaken:Fire(stage)
		end
	end

	local function decoded(name: string): { any }
		local value = round:GetAttribute(name)
		return if type(value) == "string" and value ~= "" then HttpService:JSONDecode(value) else {}
	end

	-- Each of these gives nothing if it would not be fair right now.
	local make: { [string]: (MomentInfo) -> Made? } = {}

	-- A line of news on the wall. Most are false and some are true, so it has to
	-- be checked: by looking at the station, the wall's own bars or the roof.
	function make.FalseReport(_: MomentInfo): Made?
		local broken = decoded("Broken")
		local lies: { string } = {}
		local truths: { string } = {}
		for _, info in Config.Stations do
			if table.find(broken, info.name) then
				table.insert(truths, `{info.name} is failing. Its screens come and go.`)
			else
				table.insert(lies, `{info.name} is failing. Its screens come and go.`)
			end
		end
		local losses = round:GetAttribute("Losses")
		local lost = if type(losses) == "number" then losses else 0
		table.insert(lies, `The base has lost {lost + 1} {if lost == 0 then "case" else "cases"} tonight.`)
		if lost > 0 then
			table.insert(truths, `The base has lost {lost} {if lost == 1 then "case" else "cases"} tonight.`)
		end
		table.insert(lies, "The big dish on the base roof has fallen.")
		local isFalse = #truths == 0 or random:NextNumber() < 0.7
		local list = if isFalse then lies else truths
		local text = list[random:NextInteger(1, #list)]
		return {
			data = { text = text, isFalse = isFalse },
			begin = function()
				round:SetAttribute("Report", text)
			end,
			finish = function()
				round:SetAttribute("Report", "")
			end,
		}
	end

	-- A message with a teammate's name on it. The tell: it says where they are,
	-- and they are not there. One look, or one question, settles it.
	function make.FakeMessage(_: MomentInfo): Made?
		local list = present()
		if #list < 2 then
			return nil
		end
		random:Shuffle(list)
		local wanted = if alone and aloneAge < 60 then table.find(list, alone) else nil
		local reader = table.remove(list, wanted or 1) :: Player
		local sender = list[1]
		local readerRoot, senderRoot = rootOf(reader), rootOf(sender)
		if not readerRoot or not senderRoot then
			return nil
		end
		local claims: { string } = {}
		for _, info in Config.Stations do
			if
				(info.position - readerRoot.Position).Magnitude > CLAIM_DISTANCE
				and (info.position - senderRoot.Position).Magnitude > CLAIM_DISTANCE
			then
				table.insert(claims, info.name)
			end
		end
		if #claims == 0 then
			return nil
		end
		local claimed = claims[random:NextInteger(1, #claims)]
		local text = string.format(MESSAGES[random:NextInteger(1, #MESSAGES)], claimed)
		-- Signed with a suit colour, never with a real player's name.
		local name = `{sender:GetAttribute("SuitName") or "CREW"} SUIT`
		return {
			data = { to = reader, from = sender, text = text, claimed = claimed },
			begin = function()
				message:FireClient(reader, { from = name, text = text })
			end,
			-- Afterwards the reader learns that their friend never said it.
			finish = function()
				if reader.Parent then
					message:FireClient(reader, { from = name, text = "", isOver = true })
				end
			end,
		}
	end

	function make.LockRefused(info: MomentInfo): Made?
		return { data = { seconds = info.seconds } }
	end

	-- One working station goes off and comes back.
	function make.StationDark(info: MomentInfo): Made?
		local broken = decoded("Broken")
		local working: { string } = {}
		for _, station in Config.Stations do
			if not table.find(broken, station.name) then
				table.insert(working, station.name)
			end
		end
		if #working < 2 then
			return nil
		end
		local station = working[random:NextInteger(1, #working)]
		-- It has noticed where somebody likes to stand.
		if camped and campedAge < 90 and table.find(working, camped) and random:NextNumber() < 0.7 then
			station = camped
		end
		return {
			data = { station = station, seconds = info.seconds },
			begin = function()
				round:SetAttribute("DarkStation", station)
			end,
			finish = function()
				round:SetAttribute("DarkStation", "")
			end,
		}
	end

	function make.Robots(info: MomentInfo): Made?
		return { data = { count = math.clamp(#present() - 1, 1, 3), seconds = info.seconds } }
	end

	local function clockLeft(): number
		local endsAt = round:GetAttribute("EndsAt")
		return (if type(endsAt) == "number" then endsAt else 0) - Workspace:GetServerTimeNow()
	end

	local function restFor(): number
		local base = REST_SECONDS[math.clamp(#present(), 1, #REST_SECONDS)]
		return base * (1 - 0.35 * mood) * random:NextNumber(0.8, 1.25)
	end

	local function endMoment()
		local over = current
		if not over then
			return
		end
		current = nil
		rest = restFor()
		if over.finish then
			over.finish()
		end
		momentEnded:Fire(over.kind, over.data)
	end

	local function weight(kind: string): number
		local result = 1
		if kind == freshKind then
			result += 3
		end
		if kind == lastKind then
			result *= 0.25
		end
		if kind == "FalseReport" or kind == "FakeMessage" then
			-- It keeps using what works on this team.
			result += math.min(fooled, 2) * 0.5
		end
		if alone and aloneAge < 60 and (kind == "FakeMessage" or kind == "Robots") then
			result += 1
		end
		if camped and campedAge < 90 and kind == "StationDark" then
			result += 1.5
		end
		return result
	end

	local function beginMoment()
		local state = round:GetAttribute("State")
		local left, players = clockLeft(), #present()
		if type(state) ~= "string" or players == 0 then
			return
		end
		local able: { string } = {}
		for _, kind in KINDS do
			local info = MOMENTS[kind]
			local needed = info.seconds + (if info.slows then SPARE_SECONDS else 5)
			if stage >= info.stage and info.states[state] and players >= (info.minPlayers or 1) and left >= needed then
				table.insert(able, kind)
			end
		end
		while #able > 0 do
			local total = 0
			for _, kind in able do
				total += weight(kind)
			end
			local roll = random:NextNumber() * total
			local pick = #able
			for index, kind in able do
				roll -= weight(kind)
				if roll <= 0 then
					pick = index
					break
				end
			end
			local kind = table.remove(able, pick) :: string
			local info = MOMENTS[kind]
			local made = make[kind](info)
			if made then
				current = { kind = kind, data = made.data, left = info.seconds, finish = made.finish }
				lastKind = kind
				if freshKind == kind then
					freshKind = nil
				end
				if made.begin then
					made.begin()
				end
				moment:Fire(kind, made.data)
				return
			end
		end
	end

	local function note(kind: string, player: Player?)
		local change = MOOD[kind]
		if not change then
			warn(`Takeover does not know "{kind}"`)
			return
		end
		mood = math.clamp(mood + change, -1, 1)
		if kind == "TrickFooled" then
			fooled += 1
		elseif kind == "PlayerAlone" and player then
			alone, aloneAge = player, 0
		elseif kind == "PlayerCamping" and player then
			local station = nearestStation(player)
			if station then
				camped, campedAge = station, 0
			end
		end
	end

	-- Notices by itself who is alone and who never leaves a station.
	local function look()
		local list = present()
		for _, player in list do
			local root = rootOf(player) :: BasePart
			local isAlone = #list > 1
			for _, other in list do
				local otherRoot = if other ~= player then rootOf(other) else nil
				if otherRoot and (otherRoot.Position - root.Position).Magnitude < ALONE_DISTANCE then
					isAlone = false
				end
			end
			if isAlone then
				note("PlayerAlone", player)
			end
			local station = nearestStation(player)
			local stay = stays[player]
			if not station then
				stays[player] = nil
			elseif stay and stay.station == station then
				stay.looks += 1
				if stay.looks >= CAMPING_LOOKS then
					note("PlayerCamping", player)
				end
			else
				stays[player] = { station = station, looks = 1 }
			end
		end
		for player in stays do
			if not player.Parent then
				stays[player] = nil
			end
		end
	end

	local function direct(seconds: number)
		aloneAge += seconds
		campedAge += seconds
		sinceLook += seconds
		if sinceLook >= LOOK_SECONDS then
			sinceLook = 0
			look()
		end

		local now = current
		if now then
			now.left -= seconds
			local info = MOMENTS[now.kind]
			local state = round:GetAttribute("State")
			-- A mistake can cut the clock while the moment runs. The state can
			-- move on to the last minute, but not to anything else.
			local isAllowed = type(state) == "string" and (info.states[state] or state == "Hunt")
			if now.left <= 0 or not isAllowed or (info.slows and clockLeft() < SPARE_SECONDS) then
				endMoment()
			end
			return
		end
		rest -= seconds
		if rest <= 0 then
			beginMoment()
		end
	end

	local takeover = {
		StageTaken = stageTaken.Event,
		Moment = moment.Event,
		MomentEnded = momentEnded.Event,
	}

	function takeover.start(_: any)
		if running then
			return
		end
		running = true
		version += 1
		local mine = version
		task.spawn(function()
			local last = os.clock()
			while running and version == mine do
				task.wait(0.5)
				if not running or version ~= mine then
					return
				end
				local now = os.clock()
				local passed = (now - last) * getSpeed()
				last = now
				add(passed / FULL_SECONDS)
				direct(passed)
			end
		end)
	end

	-- Ends any moment too. What was taken stays shared until the next game.
	function takeover.stop(_: any)
		running = false
		version += 1
		endMoment()
	end

	function takeover.add(_: any, amount: number)
		add(amount)
	end

	function takeover.note(_: any, kind: string, player: Player?)
		note(kind, player)
	end

	function takeover.getStage(_: any): number
		return stage
	end

	function takeover.getProgress(_: any): number
		return progress
	end

	return takeover :: any
end

return Takeover
