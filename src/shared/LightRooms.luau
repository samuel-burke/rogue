--!strict
-- Which of the base's lights can be seen from where. A light costs as much as it covers,
-- also through a floor or a wall: from the hall the basement's lamps took a tenth of every
-- picture, and in the basement each room paid for all the others (Dec 25). So those of a
-- room that is not in sight are off (client/LightRooms.luau). No `game` in here:
-- tests_pure/light_rooms.spec.luau.

export type Room = "Hall" | "Roof" | "Server" | "Stairs" | "Back" | "Power" | "Cooling" | "Water" | "Food" | "Out"

local LightRooms = {}

local HALF_X, HALF_Z = 42.5, 34.5 -- the walls of the hall
local LID = 26 -- the ceiling
local FAR = 330 -- outside, further off than this nobody sees what it falls on
local GARAGE = Vector3.new(0, 4, 34)

-- Where one room opens to the next, and from how far off that is looked through.
local OPENINGS: { { a: Room, b: Room, at: Vector3, near: number } } = {
	{ a = "Hall", b = "Stairs", at = Vector3.new(42, 4, 4.75), near = 30 },
	{ a = "Hall", b = "Back", at = Vector3.new(-35.5, 4, -34), near = 26 },
	{ a = "Hall", b = "Server", at = Vector3.new(42.5, 5, -14), near = 45 },
	{ a = "Hall", b = "Power", at = Vector3.new(23.5, -1, 25.9), near = 16 }, -- the pole
	{ a = "Power", b = "Stairs", at = Vector3.new(42.5, -16, 13), near = 30 },
	{ a = "Cooling", b = "Back", at = Vector3.new(-0.5, -16, -33), near = 28 },
	{ a = "Cooling", b = "Power", at = Vector3.new(15, -16, 9.5), near = 28 },
	{ a = "Cooling", b = "Water", at = Vector3.new(15, -16, -23.25), near = 28 },
	{ a = "Cooling", b = "Food", at = Vector3.new(-8.5, -16, -22.5), near = 28 },
}

function LightRooms.of(at: Vector3): Room
	if at.X >= 42.5 and at.X < 70 and at.Z > -3.5 and at.Z < 24 and at.Y < 19 then
		return "Stairs"
	elseif at.X > -46 and at.X < 4 and at.Z < -34.5 and at.Z > -48 and at.Y < 12 then
		return "Back"
	elseif at.Y < -0.5 and at.X > -46 and at.X < 43 and at.Z > -48 and at.Z < 38 then
		if at.X >= 15 then
			return if at.Z >= -4.5 then "Power" else "Water"
		end
		return if at.X >= -8.5 then "Cooling" else "Food"
	elseif math.abs(at.X) < HALF_X and math.abs(at.Z) < HALF_Z then
		return if at.Y > LID then "Roof" else "Hall"
	elseif at.X >= HALF_X and at.X < 86 and at.Z > -28 and at.Z <= -3.5 and at.Y < 20 then
		return "Server"
	end
	return "Out"
end

-- `reach` is how far the light goes.
function LightRooms.isSeen(room: Room, at: Vector3, reach: number, eye: Vector3): boolean
	local from = LightRooms.of(eye)
	local far = (at - eye).Magnitude - reach
	if room == from then
		return room ~= "Out" or far < FAR
	elseif room == "Roof" then
		return from == "Out" and far < FAR
	elseif from == "Roof" then
		return if room == "Out" then far < FAR else room == "Hall" and far < 0 and eye.Y < LID + 14 -- down the ladder
	elseif room == "Hall" and from == "Out" then
		-- In through the garage.
		return eye.Z > GARAGE.Z - 4 and (eye - GARAGE).Magnitude < 170
	elseif room == "Out" then
		-- What falls on the ground before the garage.
		return from == "Hall" and at.Z + reach > GARAGE.Z and math.abs(at.X) < 60 and far < 90
	end
	for _, opening in OPENINGS do
		if (opening.a == room and opening.b == from) or (opening.b == room and opening.a == from) then
			return (eye - opening.at).Magnitude < opening.near
		end
	end
	return false
end

return LightRooms
