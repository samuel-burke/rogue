--!strict
-- Over the water in anything but the roadster. Samuel, Dec 26: "The river jumps are a big
-- issue with the non roadster cars." They have no thrusters, and by themselves the slower
-- ones fall short however fast they come. So the ramp gives whatever drives off it at a fair
-- pace the push that it needs to land on the other side (client/TruckControls.luau). No
-- `game` in here.

local MapPlan = require("./MapPlan")

local Leap = {}

Leap.LEAST = 24 -- slower than this and it tips in
Leap.PACE = 74 -- the least it flies with, if it can go that fast
Leap.LANDS = 17 -- studs past the far edge
Leap.WIDE = 12 -- to either side of the middle of the road
Leap.AGAIN = 3 -- seconds
local FROM, TO = -7, 9 -- of the edge, where it is given

-- The speed it should have, or nil if it is not going over any. `most` is the fastest it
-- can go, and `gravity` what it falls with.
function Leap.over(at: Vector3, velocity: Vector3, most: number, gravity: number): (Vector3?, Vector3?)
	for _, jump in MapPlan.JUMPS do
		for _, ends in { { jump.near, jump.far }, { jump.far, jump.near } } do
			local from, to = Vector3.new(ends[1].x, 0, ends[1].z), Vector3.new(ends[2].x, 0, ends[2].z)
			local way = (to - from).Unit
			local along = (at - from):Dot(way)
			local pace = velocity:Dot(way)
			if along > FROM and along < TO and math.abs(at.Z - from.Z) < Leap.WIDE and at.Y > -1 and at.Y < 16 and pace > Leap.LEAST then
				local far = (to - from).Magnitude + Leap.LANDS - along
				local quick = math.clamp(pace, math.min(Leap.PACE, most), most)
				local seconds = far / quick
				-- Straight over: whatever it had to the side is mostly gone.
				local side = velocity - way * pace
				return way * quick + Vector3.new(0, gravity * seconds / 2, side.Z * 0.2), from + way * 14
			end
		end
	end
	return nil, nil
end

return Leap
