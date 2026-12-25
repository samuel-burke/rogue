--!strict
-- The gun on the base's roof: where it stands, how long its rounds are under way,
-- and where a drone comes down that was hit far out. Used by server/AirDefence.luau
-- and client/AirFx.luau, and tested in tests_pure/air_defence.spec.luau.

export type Fall = { from: Vector3, to: Vector3 }

local AirShots = {}

-- At the front, clear of the dish, the vents and the walkway. The low wall there is
-- 4 studs high, and the barrels are over it.
AirShots.MOUNT = Vector3.new(-16, 27, 26)
AirShots.PIVOT = AirShots.MOUNT + Vector3.new(0, 4.6, 0) -- what the barrels turn about
AirShots.BARREL = 6

local SPEED = 420 -- studs a second
local LEAST, MOST = 0.6, 1.3 -- seconds

function AirShots.seconds(far: number): number
	return math.clamp(far / SPEED, LEAST, MOST)
end

-- Over the hills, from where it is hit to where it goes down behind them: the ridge by
-- the east road, the rise in the forest, and the hills behind the base.
AirShots.FALLS = {
	{ from = Vector3.new(170, 190, 300), to = Vector3.new(372, 0, 440) },
	{ from = Vector3.new(-130, 180, 300), to = Vector3.new(-330, 0, 520) },
	{ from = Vector3.new(110, 165, -130), to = Vector3.new(-50, 0, -330) },
} :: { Fall }
AirShots.FALL_SECONDS = 4.6

-- Where it is on its way down. `part` is 0 to 1. It goes on for a moment, then drops.
function AirShots.fallAt(fall: Fall, part: number): Vector3
	local flat = fall.from:Lerp(fall.to, part)
	return Vector3.new(flat.X, fall.from.Y + (fall.to.Y - fall.from.Y) * part ^ 1.8, flat.Z)
end

return AirShots
