--!strict
-- The dust storm: when it comes over the desert, how thick it is, and what it does to
-- whoever looks for somebody. server/Storm.luau sends it, client/Storm.luau draws it.
--
-- It is there for the choice to go: EON's helicopter turns back and its guards see half as
-- far, but the road is hard to see too, and from day 2 walkers come out of it.

local StormRules = {}

StormRules.WARNS = 22 -- seconds the wall of dust is seen before it is here
StormRules.RISES, StormRules.FALLS = 7, 10
StormRules.LASTS = { 70, 90 } -- from here to gone
-- Seconds into the day. The first day has one for certain.
StormRules.FIRST = { 125, 185 }
StormRules.LATER = { 90, 300 }
StormRules.ODDS = 0.75
StormRules.GROUNDED = 0.45 -- this thick and nothing with a rotor that size stays up
StormRules.SIGHT = 0.5 -- times how far a machine sees, in the thick of it
StormRules.LAMPS = 0.5 -- and how fast a search lamp is sure of what it has
StormRules.WALKERS_FROM = 2 -- day
StormRules.WALKERS_AT = 9 -- seconds after it is here
StormRules.WIND = Vector3.new(1, 0, 0.28).Unit -- it comes from the west
StormRules.FAR = 1500 -- studs off when it is first seen

export type Storm = { at: number, ends: number } -- when it is here, and gone

function StormRules.plan(random: Random, day: number, when: { number }?): { at: number, seconds: number }?
	if day > 1 and random:NextNumber() > StormRules.ODDS then
		return nil
	end
	local span = when or if day <= 1 then StormRules.FIRST else StormRules.LATER
	return { at = random:NextNumber(span[1], span[2]), seconds = random:NextNumber(StormRules.LASTS[1], StormRules.LASTS[2]) }
end

-- 0 is a clear day, 1 the thick of it.
function StormRules.thick(storm: Storm?, now: number): number
	if not storm or now <= storm.at or now >= storm.ends then
		return 0
	end
	local x = math.min((now - storm.at) / StormRules.RISES, (storm.ends - now) / StormRules.FALLS, 1)
	return x * x * (3 - 2 * x)
end

-- How far off its wall still is, or nil when there is none to see.
function StormRules.front(storm: Storm?, now: number): number?
	if not storm or now < storm.at - StormRules.WARNS or now > storm.at + 2 then
		return nil
	end
	return math.max(0, StormRules.FAR * (storm.at - now) / StormRules.WARNS)
end

function StormRules.sight(thick: number): number
	return 1 + (StormRules.SIGHT - 1) * thick
end

function StormRules.sure(thick: number): number
	return 1 + (StormRules.LAMPS - 1) * thick
end

return StormRules
