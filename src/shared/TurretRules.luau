--!strict
-- The three guns on the roof that somebody can stand behind (server/RoofTurret.luau,
-- client/RoofTurret.luau). They reach the yard, the road and whatever flies over it. What
-- stands right under the wall they cannot reach. The third is the big one for what flies
-- (server/AirDefence.luau): set back from the edge, it turns all the way round and points nearly
-- straight up, and hits harder and further, but the low wall is in its way for the yard.
-- No `game` in here.

local AirShots = require(script.Parent.AirShots)

local TurretRules = {}

-- On the low wall at the front of the roof, and the one behind it.
TurretRules.PIVOTS = { Vector3.new(-23, 33.6, 34.2), Vector3.new(23, 33.6, 34.2), AirShots.PIVOT }
TurretRules.NAMES = { "EdgeGun1", "EdgeGun2", "RoofGun" }
TurretRules.SKY = 3
TurretRules.STANDS = { Vector3.new(0, -3.5, -3.4), Vector3.new(0, -3.5, -3.4), Vector3.new(0, -1.5, -3.8) } -- the root, from there
TurretRules.EYE = 1.6 -- over the barrels, whichever way they point
TurretRules.BARREL = 6
TurretRules.DOWN, TurretRules.UP = { math.rad(-66), math.rad(-66), math.rad(-14) }, { math.rad(62), math.rad(62), math.rad(84) }
TurretRules.SIDE = { math.rad(100), math.rad(100), math.huge } -- to either side of straight out
TurretRules.GUN = {
	kind = "Sidearm", clip = 999, gap = 0.11, heldGap = 0.11, reload = 0, emptyReload = 0, isByShell = false, range = 170, much = 3,
	kickUp = 0, kickSide = 0, bloomEach = 0, bloomMost = 0, bloomBack = 1, cone = 0, view = 62, walk = 0, burst = 5,
}
local sky = table.clone(TurretRules.GUN)
sky.range, sky.much = 340, 5
TurretRules.GUNS = { TurretRules.GUN, TurretRules.GUN, sky }
TurretRules.HEATS = 1 / 42 -- a shot
TurretRules.COOLS = 0.32 -- a second
TurretRules.READY = 0.35 -- glowing, it fires again once it is down to this

export type Heat = { much: number, at: number, isOut: boolean }

function TurretRules.newHeat(clock: number): Heat
	return { much = 0, at = clock, isOut = false }
end

function TurretRules.cool(heat: Heat, clock: number)
	heat.much = math.max(0, heat.much - math.max(0, clock - heat.at) * TurretRules.COOLS)
	heat.at = clock
	if heat.isOut and heat.much <= TurretRules.READY then
		heat.isOut = false
	end
end

-- One shot more. False while it is too hot.
function TurretRules.fire(heat: Heat, clock: number): boolean
	TurretRules.cool(heat, clock)
	if heat.isOut then
		return false
	end
	heat.much += TurretRules.HEATS
	heat.isOut = heat.much >= 1
	return true
end

-- `turn` is to the side, 0 straight out over the yard.
function TurretRules.way(turn: number, tilt: number): Vector3
	return Vector3.new(math.sin(turn) * math.cos(tilt), math.sin(tilt), math.cos(turn) * math.cos(tilt))
end

-- Where the eye is. It goes round with the gun: straight over the pivot the barrels swung
-- up into the sights as soon as it looked down (Samuel, Dec 26).
function TurretRules.eye(pivot: Vector3, way: Vector3): Vector3
	local flat = (way * Vector3.new(1, 0, 1)).Unit
	local tilt = math.asin(math.clamp(way.Unit.Y, -1, 1))
	return pivot + (Vector3.yAxis * math.cos(tilt) - flat * math.sin(tilt)) * TurretRules.EYE
end

function TurretRules.isInReach(way: Vector3, index: number): boolean
	local unit = way.Unit
	local tilt = math.asin(math.clamp(unit.Y, -1, 1))
	return tilt > TurretRules.DOWN[index] - 0.05 and tilt < TurretRules.UP[index] + 0.05 and math.abs(math.atan2(unit.X, unit.Z)) < TurretRules.SIDE[index] + 0.05
end

return TurretRules
