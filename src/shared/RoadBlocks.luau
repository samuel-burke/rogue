--!strict
-- The two ways over the water to each hideout, and where EON shuts one of them
-- (shared/Habits.luau says when, server/EonReady.luau builds it). Numbers only, from
-- shared/MapPlan.luau. No `game` in here. Only with Config.WideMap: without it there is
-- one way to every place, and nothing to shut.

local MapPlan = require("./MapPlan")

type Way = "JUMP" | "ROUND"
export type Spot = {
	x: number,
	z: number,
	degrees: number, -- its front looks at whoever comes from the base
	reach: number, -- nearer than this it has seen the car
	near: MapPlan.Spot, -- where the way over the water begins, on the base's side
	far: MapPlan.Spot, -- and on the other
}

local RoadBlocks = {}

-- What it is made of. Wide enough for the ramp and the bridges, too high to hop.
RoadBlocks.WIDE, RoadBlocks.TALL, RoadBlocks.DEEP = 22, 18, 9

local MILL: Spot = { x = -331, z = 214, degrees = -90, reach = 44, near = { x = -334, z = 214 }, far = { x = -408, z = 214 } }
local DAM: Spot = { x = 509, z = 209, degrees = 180, reach = 44, near = { x = 509, z = 205 }, far = { x = 509, z = 104 } }

-- On the foot of the ramp, so the car can still come down past the lip.
local function atJump(part: string, back: number, reach: number): Spot
	local jump = MapPlan.JUMPS[part]
	local way = if jump.far.x > jump.near.x then 1 else -1
	return { x = jump.near.x - way * back, z = jump.near.z, degrees = way * 90, reach = reach, near = jump.near, far = jump.far }
end

RoadBlocks.SPOTS = {
	FUEL = { JUMP = atJump("FUEL", 16, 44), ROUND = MILL },
	GUIDANCE = { JUMP = atJump("GUIDANCE", 16, 44), ROUND = MILL },
	-- Close to the yard, so it only sees who is really coming.
	KEYS = { JUMP = atJump("KEYS", 16, 26), ROUND = DAM },
} :: { [string]: { [string]: Spot } }

-- Which way over the water somebody is on right here. Nil on land.
function RoadBlocks.over(x: number, z: number): Way?
	for _, bridge in MapPlan.BRIDGES do
		if MapPlan.isIn({ bridge.lane }, x, z, 1) then
			return "ROUND"
		end
	end
	return if MapPlan.isWater(x, z) then "JUMP" else nil
end

function RoadBlocks.other(way: Way): Way
	return if way == "JUMP" then "ROUND" else "JUMP"
end

function RoadBlocks.isSeen(spot: Spot, x: number, z: number): boolean
	return (x - spot.x) ^ 2 + (z - spot.z) ^ 2 < spot.reach ^ 2
end

return RoadBlocks
