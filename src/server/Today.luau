--!strict
-- What is planned for this day (shared/DayPlan.luau), the same for everybody who asks.
--
--   Today.span("Storm")   between which seconds of the day that comes
--   Today.over()          the day is done: the next one gets another plan

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DayPlan = require(ReplicatedStorage.Shared.DayPlan)

local Today = {}

local random = Random.new()
local plan = DayPlan.new(random)
local last: DayPlan.Opening? = nil

function Today.span(name: DayPlan.Name): DayPlan.Span
	return plan[name]
end

function Today.opening(): DayPlan.Opening
	last = DayPlan.opening(random, last)
	return last :: DayPlan.Opening
end

function Today.over()
	plan = DayPlan.new(random)
end

return Today
