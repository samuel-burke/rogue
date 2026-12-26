--!strict
-- The garage door that opens by itself (server/GarageDoor.luau), and what machines do to the
-- things in the base when nobody stops them (server/Smash.luau), in numbers. Samuel, Dec 25:
-- "The base needs an auto door that the bots try to break down too on the raid." and "The bots
-- can smash all kinds of things that may need repairs. Computers cars etc." No `game` in here.

local DoorRules = {}

DoorRules.Z = 34 -- the front wall
DoorRules.HALF = 7 -- how far to the side is still at the door
DoorRules.OPENS, DoorRules.OPENS_WARY = 13, 7 -- studs from it, and while machines are coming
DoorRules.STAYS = 1.2 -- seconds open after the last one is through
DoorRules.FULL = 100
DoorRules.BLOW = 1.5 -- a second, for each machine at it
DoorRules.JACKS = 0.5 -- times that, with the door jacks
DoorRules.HURT, DoorRules.TORN = 70, 35 -- it looks beaten in from here, and torn
DoorRules.MENDS, DoorRules.MEND_SECONDS = 50, 5 -- one go with the wrench
DoorRules.REACH = 5 -- a machine is this near when it beats on it

-- Whether it is one step from the other side.
function DoorRules.isAcross(at: Vector3, to: Vector3): boolean
	return (at.Z > DoorRules.Z) ~= (to.Z > DoorRules.Z)
end

-- Where the machine with this number stands to beat on it, on the side that it is on.
function DoorRules.spot(number: number, at: Vector3): Vector3
	local x = ({ 0, -3, 3, -5.2, 5.2 })[(number - 1) % 5 + 1]
	return Vector3.new(x, 0, DoorRules.Z + (if at.Z > DoorRules.Z then 3.6 else -3.6))
end

function DoorRules.isAt(at: Vector3): boolean
	return math.abs(at.X) < DoorRules.HALF and math.abs(at.Z - DoorRules.Z) < DoorRules.REACH
end

function DoorRules.look(left: number): string
	return if left <= 0 then "Open" elseif left < DoorRules.TORN then "Wreck" elseif left < DoorRules.HURT then "Hurt" else "Whole"
end

-- SMASHING -----------------------------------------------------------------------

DoorRules.SMASH_SECONDS = 7 -- of one machine, for a computer
DoorRules.SMASH_HARM = 1.5 -- percent of the base for each that goes
DoorRules.SMASH_MEND = 4 -- seconds with the wrench
DoorRules.CAR_BLOW = 5 -- of the car's hull a second, for each machine at it

return DoorRules
