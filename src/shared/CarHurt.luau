--!strict
-- What the car can take, and what comes after it on the road, in numbers. The server
-- (server/CarDamage.luau, server/Sortie.luau) plays it. No `game` in here.
--
-- The car shields EON's core. What hits it takes from the hull. Under SMOKES it smokes
-- and is slower. At nothing it stops, and from then on every hit is one on the core.
-- Somebody has to get out and mend it under the hood. At home it mends by itself.
-- The river takes all of it (shared/River.luau).
--
--   MAGNET   sticks to the roof, blinks faster and faster, and goes off. A barrel roll
--            throws it off, and so does a bullet from the passenger
--   GUN      stays behind. Its line follows the car, then goes bright and holds the
--            course the car had. Whoever steers, brakes or boosts is not there any more
--   RAM      dives at where the car will be
--   BOMBS    drops charges ahead of it

local CarHurt = {}

CarHurt.FULL = 100
CarHurt.SMOKES = 50
CarHurt.SLOW = 0.82 -- its speed when it smokes

CarHurt.MAGNET, CarHurt.CHARGE, CarHurt.RAM, CarHurt.SHOT = 32, 20, 16, 9 -- what each takes
CarHurt.ALONE = 0.7 -- times that, for somebody alone

CarHurt.FUSE, CarHurt.FUSE_ALONE = 4.5, 5.5 -- seconds on the roof
CarHurt.OVER = -0.35 -- the roof points down this much: it has been rolled

CarHurt.FOLLOW, CarHurt.LOCK, CarHurt.REST = 1.2, 0.55, 2.6 -- the gun
CarHurt.WIDTH = 5.5 -- studs from the course that are still a hit

CarHurt.MEND_SECONDS = 4 -- under the hood
CarHurt.MENDS = 50 -- what one go gives
CarHurt.DRY_SECONDS = 6 -- and out of the river, for one person. It drives again after one go
CarHurt.MEND_BELOW = 75 -- better than this there is nothing to do
CarHurt.AT_HOME = 1.5 -- a second, parked at the base. The wrench is far quicker
CarHurt.LEFT_ALONE = 10 -- seconds without a hit before that begins
CarHurt.BREATHER = 9 -- seconds until more of them come, once it has stopped

-- THE THRUSTERS that push it from behind. Hit there too often, or with little of the hull
-- left, they are out until somebody has been under the hood, or it stands at home. Hopping
-- and hovering still work, and every jump can be done without a boost.
CarHurt.REAR_HOLDS = 24 -- what they take from behind
CarHurt.REAR_FROM = 2 -- studs behind the middle that are the back
CarHurt.OUT_BELOW = 30 -- of the hull
CarHurt.LIT_FROM = 60 -- at home, once the hull is back to this

export type Kind = "Swarm" | "Bombs" | "Ram" | "Guns"

-- Who comes, by the road there is. The first is what the road is known for.
local KINDS: { [string]: { Kind } } = {
	Swarm = { "Swarm", "Guns", "Swarm", "Guns", "Swarm" },
	Bombs = { "Bombs", "Swarm", "Guns", "Swarm", "Guns" },
	Ram = { "Ram", "Swarm", "Guns", "Swarm", "Guns" },
}
function CarHurt.kind(mode: string, slot: number): Kind
	local list = KINDS[mode] or KINDS.Swarm
	return list[(slot - 1) % #list + 1]
end

-- The hull after it, and what goes through to the core.
function CarHurt.take(hull: number, amount: number): (number, number)
	return math.max(0, hull - amount), math.max(0, amount - hull)
end

-- Whether a hit from there, in the car's own space, is one on its back.
function CarHurt.isRear(z: number): boolean
	return z > CarHurt.REAR_FROM
end

-- Blinks a second, with this long to go.
function CarHurt.blink(left: number, fuse: number): number
	return 1.5 + 7 * (1 - math.clamp(left / fuse, 0, 1)) ^ 2
end

-- Whether the shot goes home: the car against the course it had when the line locked.
function CarHurt.isHit(atX: number, atZ: number, wayX: number, wayZ: number, nowX: number, nowZ: number): boolean
	local x, z = nowX - atX - wayX * CarHurt.LOCK, nowZ - atZ - wayZ * CarHurt.LOCK
	return x * x + z * z <= CarHurt.WIDTH * CarHurt.WIDTH
end

return CarHurt
