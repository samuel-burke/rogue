--!strict
-- The first minute of a new game. The base commander talks for about twenty
-- seconds while everyone can already walk about, then one easy console goes
-- wrong, and then the first assault breaks in. The calm is meant to feel wrong.
--
-- To change what is said, edit the lines below. To put something else in its
-- place, change the one call to Opening.run in init.server.luau.
--
-- Shared on the round folder, so whoever joins late is in the same moment:
--   Briefing   JSON of what command is saying now: { number, lines, startsAt,
--              canSkip }, or "" (client/Briefing.luau)
--   FirstJob   the console the crew is asked to go to, or ""

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Crisis = require(script.Parent.Crisis)
local Outage = require(script.Parent.Outage)

-- cue: what the base does as the line starts. "Lights" hesitate, a far "Thud",
-- one screen has a "Glitch", or everything goes "Dark". No text is a silence.
export type Line = { text: string, seconds: number, cue: string? }

-- {SITE} is the console with the easy job.
local BRIEFING: { Line } = {
	{ text = "Command here. Good, you are awake.", seconds = 2.4 },
	{ text = "You are the last base still answering.", seconds = 2.6 },
	{ text = "Every system reads normal.", seconds = 2.2 },
	{ text = "", seconds = 1.3, cue = "Lights" },
	{ text = "Your lights. Ours did that too, before.", seconds = 2.7 },
	{ text = "", seconds = 1.5, cue = "Thud" },
	{ text = "Nobody is supposed to be out there.", seconds = 2.5, cue = "Glitch" },
	{ text = "Stay calm. One small thing first.", seconds = 2.3 },
	{ text = "{SITE} is running hot. Go and settle it.", seconds = 2.6 },
}
local HELD: { Line } = {
	{ text = "Good hands. It held.", seconds = 2.1 },
	{ text = "It has never done that before.", seconds = 2.4 },
}
-- Nobody got to it in time.
local MISSED: { Line } = {
	{ text = "It stopped by itself.", seconds = 2.1 },
	{ text = "I do not like that.", seconds = 2.4 },
}
local BREAK: { Line } = {
	{ text = "", seconds = 1.2, cue = "Thud" },
	{ text = "Wait. Something is", seconds = 1.7 },
	{ text = "", seconds = 1.3, cue = "Dark" },
}

-- The easy job is the first of these that is not dead already.
local JOBS = if Config.BiggerBase
	then {
		-- The one in sight of where everybody wakes up. Nobody starts by getting lost.
		{ site = "SILOS", kind = "Lockout" },
		{ site = "POWER", kind = "Breakers" },
		{ site = "FOOD", kind = "Manifest" },
		{ site = "WATER", kind = "Valves" },
	}
	else {
		{ site = "POWER", kind = "Breakers" },
		{ site = "SILOS", kind = "Lockout" },
		{ site = "FOOD", kind = "Manifest" },
		{ site = "WATER", kind = "Valves" },
	}
-- While somebody is working on it, its clock waits for them, up to this long.
local PATIENCE_SECONDS, PATIENCE_STEP = 30, 5
local NEARLY_OUT = 1.5
-- When an assault's own strikes start, after it opens (init.server.luau).
local ASSAULT_LEAD = Config.AssaultFirstSeconds + 6

local Opening = {}

local skipRemote: RemoteEvent
local talks = 0

-- Once, before the round folder is shared.
function Opening.setup(round: Instance)
	skipRemote = Instance.new("RemoteEvent")
	skipRemote.Name = "SkipBriefing"
	skipRemote.Parent = round
	round:SetAttribute("Briefing", "")
	round:SetAttribute("FirstJob", "")
end

local function lengthOf(lines: { Line }): number
	local seconds = 0
	for _, line in lines do
		seconds += line.seconds
	end
	return math.min(seconds, Config.BriefingMostSeconds)
end

-- Says it to everyone and waits. Over early once everyone here has skipped it.
local function talk(round: Instance, lines: { Line }, canSkip: boolean)
	talks += 1
	local number = talks
	local skipped: { [Player]: boolean } = {}
	local connection = skipRemote.OnServerEvent:Connect(function(player: Player, which: unknown)
		if canSkip and which == number then
			skipped[player] = true
		end
	end)
	round:SetAttribute("Briefing", HttpService:JSONEncode({
		number = number,
		lines = lines,
		startsAt = Workspace:GetServerTimeNow(),
		canSkip = canSkip,
	}))
	local ends = os.clock() + lengthOf(lines)
	while os.clock() < ends do
		task.wait(0.1)
		local players = Players:GetPlayers()
		local isEveryone = #players > 0
		for _, player in players do
			isEveryone = isEveryone and skipped[player] == true
		end
		if isEveryone then
			break
		end
	end
	connection:Disconnect()
	round:SetAttribute("Briefing", "")
end

-- One strike that cannot hurt anyone. Gives back whether the crew stopped it.
local function runJob(round: Instance, site: string, kind: string): boolean
	-- No strikes of its own, and nothing to lose.
	Crisis.start({
		level = 1,
		gap = math.huge,
		atOnce = 0,
		onFail = function() end,
		onClear = function() end,
	}, math.huge)
	local item = Crisis.force(kind, 1)
	local isHeld = false
	if item then
		item.seconds = Config.FirstJobSeconds
		item.endsAt = Workspace:GetServerTimeNow() + Config.FirstJobSeconds
		Crisis.stall(0) -- shares the new clock
		round:SetAttribute("FirstJob", site)
		-- The console's own prompt comes before a dead system's.
		Outage.setBusy({ [site] = true })
		local patience = PATIENCE_SECONDS
		while Crisis.isLive(item.id) do
			-- Looked at before every step, so it never gets to run out and take
			-- the system with it.
			if item.endsAt - Workspace:GetServerTimeNow() < NEARLY_OUT then
				if next(item.users) == nil or patience <= 0 then
					break
				end
				patience -= PATIENCE_STEP
				item.endsAt += PATIENCE_STEP
				Crisis.stall(0)
			end
			Crisis.step()
			task.wait(0.1)
		end
		isHeld = Crisis.wasCleared(item.id)
		round:SetAttribute("FirstJob", "")
		Outage.setBusy({})
	end
	-- Also takes back what giving the system up would have cost.
	Crisis.stop()
	return isHeld
end

-- `broken` are the systems that are dead. Returns when the assault should start.
function Opening.run(round: Instance, broken: { string })
	local job = JOBS[1]
	for _, other in JOBS do
		if not table.find(broken, other.site) then
			job = other
			break
		end
	end

	local lines: { Line } = {}
	for index, line in BRIEFING do
		local text = string.gsub(line.text, "{SITE}", job.site)
		lines[index] = { text = text, seconds = line.seconds, cue = line.cue }
	end
	talk(round, lines, true)

	local breakAt = os.clock() + Config.FirstStrikeSeconds - ASSAULT_LEAD - lengthOf(BREAK)
	local isHeld = runJob(round, job.site, job.kind)
	talk(round, if isHeld then HELD else MISSED, false)
	-- A quick crew gets to stand in the silence.
	task.wait(math.max(0, breakAt - os.clock()))
	talk(round, BREAK, false)
end

return Opening
