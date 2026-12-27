--!strict
-- EON's masts in the open country (server/Outposts.luau). Every day it puts up two, each with
-- machines round it. A mast that falls gives away where EON is, as an alarm that is beaten
-- does, and leaves it half deaf for a moment. Samuel, Dec 25: they can "guard critical points
-- on the map". No `game` in here.

export type Site = { name: string, at: Vector3 }
export type Plan = { sites: { number }, dueAt: { number } }

local OutpostRules = {}

-- Beside a long road, flat and open all round, and none near a hideout.
OutpostRules.SITES = {
	{ name = "beside the long straight south", at = Vector3.new(170, 0, 590) },
	{ name = "at the far end of the long straight", at = Vector3.new(170, 0, 1040) },
	{ name = "on the highway in the south", at = Vector3.new(-130, 0, 940) },
	{ name = "on the highway in the west", at = Vector3.new(-590, 0, 510) },
	{ name = "on the dam road in the east", at = Vector3.new(550, 0, 600) },
	{ name = "where the canyon road ends", at = Vector3.new(450, 0, 990) },
} :: { Site }

OutpostRules.EACH_DAY = 2
OutpostRules.APART = 330 -- studs between the two of a day
OutpostRules.DUE = { { 20, 40 }, { 130, 190 } } -- seconds into the day
OutpostRules.HITS = 45
OutpostRules.FROM = 90 -- a shot counts from this near
OutpostRules.RAY = 150 -- its red line, to be seen over the hills
OutpostRules.STANDS = 11 -- the guards, off the mast
OutpostRules.WAKES, OutpostRules.SLEEPS = 300, 380 -- its guards are there with somebody this near
OutpostRules.SEES, OutpostRules.KEEPS = 60, 45
-- Once somebody shoots at it, or at one of them, all of them come.
OutpostRules.ROUSED_SEES, OutpostRules.ROUSED_KEEPS = 130, 120
-- One with a gun on its shoulder stands by the mast and shoots further than anybody can shoot
-- at the mast from, so going round it in a car is no safe place (NestRules.lead).
OutpostRules.REACH = 115
OutpostRules.CALLS = 2 -- runners that come up when it is half gone
OutpostRules.ALONE = 1.5 -- times as much each of them takes, for somebody alone
OutpostRules.DOTS = 1
OutpostRules.WAR_DOTS = 2 -- with a war machine on guard
OutpostRules.WAR_STANDS = 16
OutpostRules.DEAF = 12 -- seconds later that EON's next alarm rings

-- Two of the places, not the ones of the day before where that can be helped.
function OutpostRules.plan(roll: () -> number, last: { number }): Plan
	local fresh, old = {}, {}
	for index in OutpostRules.SITES do
		table.insert(if table.find(last, index) then old else fresh, index)
	end
	local sites: { number } = {}
	for _, list in { fresh, old } do
		while #list > 0 and #sites < OutpostRules.EACH_DAY do
			local index = table.remove(list, math.min(#list, math.floor(roll() * #list) + 1)) :: number
			local isFree = true
			for _, other in sites do
				isFree = isFree and (OutpostRules.SITES[index].at - OutpostRules.SITES[other].at).Magnitude >= OutpostRules.APART
			end
			if isFree then
				table.insert(sites, index)
			end
		end
	end
	local dueAt = {}
	for index in sites do
		local range = OutpostRules.DUE[index]
		dueAt[index] = range[1] + (range[2] - range[1]) * roll()
	end
	return { sites = sites, dueAt = dueAt }
end

function OutpostRules.guards(day: number, crew: number): number
	return math.clamp(day, 1, 3) + 1 + (if crew >= 3 then 1 else 0) + (if crew >= 6 then 1 else 0) + (if crew >= 8 then 1 else 0)
end

function OutpostRules.gunners(day: number): number
	return if day >= 3 then 2 else 1
end

function OutpostRules.hasHeavy(day: number): boolean
	return day >= 2
end

-- Whether a war machine stands there in place of one of the guards: at the second mast of the
-- first day, and at every one after that.
function OutpostRules.hasWar(day: number, number: number): boolean
	return day >= 2 or number >= 2
end

return OutpostRules
