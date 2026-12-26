--!strict
-- Sends the dust storm of the day (shared/StormRules.luau has the numbers).
--
--   Storm.begin(round, day, random)   when a day begins
--   Storm.step(clock): Event?         once a step, with the seconds of the day
--   Storm.stop()                      when it is over
--   Storm.thick()                     0 to 1, for whoever looks for somebody
--   Storm.isGrounding()               the helicopter cannot stay up
--
-- On the round: StormAt and StormEnds, server times, 0 when there is none.
-- In Studio, on Workspace: HuntStorm = true sends one now.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.StormRules)

export type Event = "Seen" | "Here" | "Walkers" | "Gone"

local Today = require(script.Parent.Today)

local Storm = {}

local round: Instance? = nil
local plan: { at: number, seconds: number }? = nil
local storm: Rules.Storm? = nil
local number = 1
local told: { [string]: boolean } = {}

local function share()
	if round then
		round:SetAttribute("StormAt", if storm then storm.at else 0)
		round:SetAttribute("StormEnds", if storm then storm.ends else 0)
	end
end

local function send(warns: number, seconds: number)
	local here = Workspace:GetServerTimeNow() + warns
	storm = { at = here, ends = here + seconds }
	plan = nil
	table.clear(told)
	share()
end

function Storm.begin(newRound: Instance, day: number, random: Random)
	round, number = newRound, day
	plan, storm = Rules.plan(random, day, Today.span("Storm")), nil
	share()
end

function Storm.stop()
	Today.over()
	plan, storm = nil, nil
	share()
end

local function once(event: Event): Event?
	if told[event] then
		return nil
	end
	told[event] = true
	return event
end

function Storm.step(clock: number): Event?
	if RunService:IsStudio() and Workspace:GetAttribute("HuntStorm") == true then
		Workspace:SetAttribute("HuntStorm", nil)
		send(Rules.WARNS, Rules.LASTS[1])
	end
	if plan and clock >= plan.at then
		send(Rules.WARNS, plan.seconds)
	end
	local current = storm
	if not current then
		return nil
	end
	local now = Workspace:GetServerTimeNow()
	if now >= current.ends then
		storm = nil
		share()
		return "Gone"
	elseif now >= current.at + Rules.WALKERS_AT and number >= Rules.WALKERS_FROM and not told.Walkers then
		return once("Walkers")
	elseif now >= current.at + 1 and not told.Here then
		return once("Here")
	end
	return once("Seen")
end

function Storm.thick(): number
	return Rules.thick(storm, Workspace:GetServerTimeNow())
end

function Storm.isGrounding(): boolean
	return Storm.thick() >= Rules.GROUNDED
end

return Storm
