--!strict
-- Whether a car is on something paved or in the grass: 0 is hard, 1 soft. It is asked every
-- frame and looks ten times a second.
--
--   Underwheel.soft(root, params)     `params` leaves out the car and everybody in it

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapPlan = require(ReplicatedStorage.Shared.MapPlan)

local EVERY = 0.1
local EDGE = 0.5 -- studs past the edge of a road
local SOFT: { [Enum.Material]: boolean } = {
	[Enum.Material.Grass] = true, [Enum.Material.LeafyGrass] = true, [Enum.Material.Ground] = true,
	[Enum.Material.Sand] = true, [Enum.Material.Mud] = true, [Enum.Material.Snow] = true, [Enum.Material.Rock] = true,
}

local Underwheel = {}

local lookedAt, last = -math.huge, 0

function Underwheel.soft(root: BasePart, params: RaycastParams): number
	local clock = os.clock()
	if clock - lookedAt < EVERY then
		return last
	end
	lookedAt = clock
	local at = root.Position
	local hit = Workspace:Raycast(at, Vector3.new(0, -8, 0), params)
	if hit then -- in the air it stays what it was
		-- Roads are painted on the grass, and nothing stands on paint.
		last = if SOFT[hit.Material] and MapPlan.toRoad(at.X, at.Z) > EDGE then 1 else 0
	end
	return last
end

return Underwheel
