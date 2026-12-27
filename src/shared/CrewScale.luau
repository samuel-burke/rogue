--!strict
-- How much stronger EON's machines are for each more in the crew, from one to twelve. Samuel,
-- Dec 26: "Make sure every ai bot scales properly with more people." They used to change at
-- two and at five, and never again. Every kind of machine asks here. No `game` in here.
--
-- What one takes grows less than the guns do: there are more of them as well (the `count` of
-- each kind), and a crew does not all shoot at the same one.

local CrewScale = {}

CrewScale.MOST = 12
-- Times what it takes for somebody alone.
CrewScale.TOUGH = { 1, 4 / 3, 1.42, 1.5, 5 / 3, 1.8, 1.9, 2, 2.1, 2.2, 2.3, 2.4 } -- walkers, masts and relays
CrewScale.BIG = { 1, 1.4, 1.5, 1.65, 1.8, 1.95, 2.1, 2.25, 2.4, 2.55, 2.7, 2.85 } -- the war machines: everybody shoots at those

-- The one for this many out of a list with one for each number of people.
function CrewScale.pick(list: { number }, crew: number): number
	return list[math.clamp(math.floor(crew), 1, #list)]
end

function CrewScale.tough(crew: number): number
	return CrewScale.pick(CrewScale.TOUGH, crew)
end

function CrewScale.big(crew: number): number
	return CrewScale.pick(CrewScale.BIG, crew)
end

return CrewScale
