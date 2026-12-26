--!strict
-- What somebody sits in, as something to be shot at. EON's machines are after people, and a
-- vehicle only counts while there is somebody in it: then its plates take what was meant for
-- them, until there is nothing left of those.
--
--   Ride.of(humanoid)          the roadster, the truck or one of the town's, or nil
--   Ride.harm(humanoid, much, at, share)   whoever that is, or what they sit in (times share)

local Workspace = game:GetService("Workspace")

local CarDamage = require(script.Parent.CarDamage)
local VehicleHull = require(script.Parent.VehicleHull)

export type Ride = { model: Model, root: BasePart, isCar: boolean }

local Ride = {}

function Ride.of(humanoid: Humanoid?): Ride?
	local at: Instance? = humanoid and humanoid.SeatPart
	while at and at ~= Workspace do
		local isCar = at.Name == "Car" and at.Parent == Workspace
		if at:IsA("Model") and at.PrimaryPart and (isCar or at:HasTag("TownCar") or at:HasTag("ArmyTruck")) then
			return { model = at, root = at.PrimaryPart, isCar = isCar }
		end
		at = at.Parent
	end
	return nil
end

function Ride.isBroken(ride: Ride): boolean
	return if ride.isCar then CarDamage.isBroken() else VehicleHull.isBroken(ride.model)
end

function Ride.hit(ride: Ride, much: number, at: Vector3?)
	if ride.isCar then
		CarDamage.hit(much, at or ride.root.Position)
	else
		VehicleHull.hit(ride.model, much)
	end
end

function Ride.harm(humanoid: Humanoid, much: number, at: Vector3?, share: number?)
	local ride = Ride.of(humanoid)
	if ride and not Ride.isBroken(ride) then
		Ride.hit(ride, much * (share or 1), at)
	else
		humanoid:TakeDamage(much)
	end
end

return Ride
