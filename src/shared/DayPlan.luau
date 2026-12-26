--!strict
-- When the big things of a day come, and how the day begins. Until version 24 it was the
-- storm, then the dark, then the walker, and one alarm ten seconds in, every single time.
-- No `game` in here.

export type Name = "Storm" | "Dark" | "Siege"
export type Span = { number }
export type Opening = "Console" | "Road" | "Air" | "Phone" | "Hush" | "Rush"

local DayPlan = {}

DayPlan.NAMES = { "Storm", "Dark", "Siege" } :: { Name }
-- Seconds into the day. Whichever comes first is a different one each time.
DayPlan.SPANS = { { 70, 125 }, { 185, 250 }, { 305, 370 } } :: { Span }
DayPlan.OPENINGS = { "Console", "Road", "Air", "Phone", "Hush", "Rush" } :: { Opening }

function DayPlan.new(random: Random): { [Name]: Span }
	local names = table.clone(DayPlan.NAMES)
	random:Shuffle(names)
	local plan = {} :: { [Name]: Span }
	for index, name in names do
		plan[name] = DayPlan.SPANS[index]
	end
	return plan
end

-- Never the same twice in a row.
function DayPlan.opening(random: Random, last: Opening?): Opening
	local list = {}
	for _, name in DayPlan.OPENINGS do
		if name ~= last then
			table.insert(list, name)
		end
	end
	return list[random:NextInteger(1, #list)]
end

return DayPlan
