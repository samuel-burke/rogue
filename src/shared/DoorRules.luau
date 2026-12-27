--!strict
-- The garage door that opens by itself (server/GarageDoor.luau), and what machines do to the
-- things in the base when nobody stops them (server/Smash.luau), in numbers. Samuel, Dec 25:
-- "The base needs an auto door that the bots try to break down too on the raid." and "The bots
-- can smash all kinds of things that may need repairs. Computers cars etc." No `game` in here.

local DoorRules = {}

DoorRules.Z = 34 -- the front wall
DoorRules.HALF = 7 -- how far to the side is still at the door
DoorRules.OPENS, DoorRules.OPENS_WARY = 13, 3 -- studs from it, and while machines are coming
DoorRules.AHEAD, DoorRules.AHEAD_WARY = 0.25, 0.5 -- seconds of the way that somebody goes on top of that
DoorRules.STAYS = 1.2 -- seconds open after the last one is through
DoorRules.FULL = 100
DoorRules.BLOW = 3.2 -- a second, for each machine at it. There is room for three
DoorRules.JACKS = 0.5 -- times that, with the door jacks
DoorRules.HURT, DoorRules.TORN = 70, 35 -- it looks beaten in from here, and torn
DoorRules.MENDS, DoorRules.MEND_SECONDS = 50, 5 -- one go with the wrench
DoorRules.REACH = 6.5 -- a machine is this near when it beats on it (one stops up to 2.2 short of its place)

-- Whether it is one step from the other side.
function DoorRules.isAcross(at: Vector3, to: Vector3): boolean
	return (at.Z > DoorRules.Z) ~= (to.Z > DoorRules.Z)
end

-- Whether it goes up for somebody there. While machines are about, only for who walks to it
-- or stands in it: the crew starts the day five studs behind it, and whoever just stood there
-- held it open for a gun out in the yard (Dec 27).
function DoorRules.isWanted(at: Vector3, going: Vector3, isWary: boolean): boolean
	local x, z = at.X, at.Z - DoorRules.Z
	if math.abs(x) >= 11 then
		return false
	end
	local far = math.sqrt(x * x + z * z)
	if not isWary then
		return far < DoorRules.OPENS + math.sqrt(going.X * going.X + going.Z * going.Z) * DoorRules.AHEAD
	end
	local towards = math.max(0, if z > 0 then -going.Z else going.Z)
	return far < DoorRules.OPENS_WARY + towards * DoorRules.AHEAD_WARY
end

-- Who stands where at it. Three abreast beat on it, each at a place of its own, and the
-- others wait behind them and step up when one falls. `places` is what this keeps for one
-- side of the door: who has which. `isThere` says whether that one is still about.
DoorRules.BACK = 16 -- studs before it, the furthest that one waits
DoorRules.ABREAST = { 0, -4.8, 4.8 }
function DoorRules.claim(places: { [number]: any }, who: any, at: Vector3, isThere: (any) -> boolean): number?
	local best: number?, least = nil, math.huge
	for index, x in DoorRules.ABREAST do
		local has = places[index]
		if has == who then
			return index
		elseif has == nil or not isThere(has) then
			local far = math.abs(at.X - x)
			if far < least then
				best, least = index, far
			end
		end
	end
	-- Only from close by, the row that waits included: it is not kept for one a long way off.
	if best and math.abs(at.Z - DoorRules.Z) < DoorRules.BACK + 3 and math.abs(at.X) < 18 then
		places[best] = who
		return best
	end
	return nil
end

function DoorRules.spot(place: number?, number: number, at: Vector3): Vector3
	local way = if at.Z > DoorRules.Z then 1 else -1
	if place then
		return Vector3.new(DoorRules.ABREAST[place], 0, DoorRules.Z + 3.6 * way)
	end
	return Vector3.new((number * 5) % 23 - 11, 0, DoorRules.Z + (DoorRules.BACK - 6 + number % 3 * 3) * way)
end

function DoorRules.isAt(at: Vector3): boolean
	return math.abs(at.X) < DoorRules.HALF and math.abs(at.Z - DoorRules.Z) < DoorRules.REACH
end

function DoorRules.look(left: number): string
	return if left <= 0 then "Open" elseif left < DoorRules.TORN then "Wreck" elseif left < DoorRules.HURT then "Hurt" else "Whole"
end

-- SMASHING -----------------------------------------------------------------------

DoorRules.SMASH_SECONDS = 12 -- of one machine, for a computer. There is one at each, so all of them go at once
DoorRules.SMASH_HARM = 1.5 -- percent of the base for each that goes
DoorRules.SMASH_MEND = 4 -- seconds with the wrench

return DoorRules
