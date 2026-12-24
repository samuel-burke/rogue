--!strict
-- Which part of the site a point is in. Used by the drones (server/Drones.luau): who
-- is out in the open?
--
-- With Config.BiggerBase on it comes from shared/Base.luau, which knows the levels:
-- without that, somebody in the basement would be in the hall.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Base = require(ReplicatedStorage.Shared.Base)
local Config = require(ReplicatedStorage.Shared.Config)

export type Zone =
	"HALL" | "WATER" | "SERVER" | "ROOF" | "OUTSIDE" | "CONTROL" | "POWER" | "COOLING" | "FOOD" | "STAIRS" | "BACKSTAIRS"

local WALL_X, WALL_Z = 42.3, 34.2
local ROOF_Y = 25

local Places = {}

function Places.zone(at: Vector3): Zone
	if Config.BiggerBase then
		local place = Base.placeOf(at)
		return if place == "COMMAND" then "HALL" else place :: any
	end
	if math.abs(at.X) <= WALL_X and math.abs(at.Z) <= WALL_Z then
		return if at.Y > ROOF_Y then "ROOF" else "HALL"
	elseif at.X > WALL_X and at.X < 69 and at.Z > -3.5 and at.Z < 23.5 and at.Y < 18 then
		return "WATER"
	elseif at.X > WALL_X and at.X < 84.5 and at.Z > -24.5 and at.Z <= -3.5 and at.Y < 14 then
		return "SERVER"
	end
	return "OUTSIDE"
end

return Places
