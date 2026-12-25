--!strict
-- The first half minute of a new game, and already the hunt: the map of it is on the big
-- wall (OnShift in Game.luau). The base commander says what has happened while everyone
-- can walk about, EON tries one easy console, and stopping that is the first dot of the
-- trace. Then the first day simply goes on from there. (It used to begin with "every system
-- reads normal", a blackout and a title, and Samuel, Dec 24: "I don't get how the game
-- starts one way and then switches to hunt".)
--
-- To change what is said, edit the lines below. To put something else in its
-- place, change the one call to Opening.run in Game.luau.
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

-- cue: what the base does as the line starts. "Lights" hesitate, a far "Thud",
-- one screen has a "Glitch", or everything goes "Dark". No text is a silence.
export type Line = { text: string, seconds: number, cue: string? }

-- {SITE} is the console with the easy job.
local BRIEFING: { Line } = {
	{ text = "Every other station runs itself now. EON runs them.", seconds = 3.2 },
	{ text = "We are the one it cannot switch off. So it came here.", seconds = 3.3 },
	{ text = "", seconds = 1.1, cue = "Lights" },
	{ text = "There is no line in. It is on a machine, somewhere near.", seconds = 3.3 },
	{ text = "Each time it reaches in, we can trace it.", seconds = 2.6 },
	{ text = "Then somebody drives out and pulls its plugs.", seconds = 2.9 },
	{ text = "", seconds = 1.1, cue = "Thud" },
	{ text = "There it is. {SITE}.", seconds = 2.2, cue = "Glitch" },
}
local HELD: { Line } = {
	{ text = "Good hands. That is the start of a trace.", seconds = 2.6 },
}
-- Nobody got to it in time.
local MISSED: { Line } = {
	{ text = "It let go by itself. It is only trying you out.", seconds = 2.8 },
}

-- The easy job. In the bigger base the one in sight of where everybody wakes up:
-- nobody starts by getting lost.
local JOB = if Config.BiggerBase then { site = "SILOS", kind = "Lockout" } else { site = "POWER", kind = "Breakers" }
-- While somebody is working on it, its clock waits for them, up to this long.
local PATIENCE_SECONDS, PATIENCE_STEP = 30, 5
local NEARLY_OUT = 1.5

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
	-- Nothing to lose.
	Crisis.start({
		onFail = function() end,
		onClear = function() end,
	})
	local id = Crisis.strikeAt(site, kind, 1, Config.FirstJobSeconds, Crisis.NEVER_QUICK)
	local item = nil
	for _, live in Crisis.peek() do
		item = if live.id == id then live else item
	end
	local isHeld = false
	if item then
		round:SetAttribute("FirstJob", site)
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
	end
	-- Also takes back what giving the system up would have cost.
	Crisis.stop()
	return isHeld
end

-- Returns when the first day should begin, and whether the crew stopped the first attack.
function Opening.run(round: Instance): boolean
	local job = JOB

	local lines: { Line } = {}
	for index, line in BRIEFING do
		local text = string.gsub(line.text, "{SITE}", job.site)
		lines[index] = { text = text, seconds = line.seconds, cue = line.cue }
	end
	talk(round, lines, true)

	local isHeld = runJob(round, job.site, job.kind)
	talk(round, if isHeld then HELD else MISSED, false)
	return isHeld
end

return Opening
