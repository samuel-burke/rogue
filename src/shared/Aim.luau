--!strict
-- Points a gun at something: at it, not beside it. Samuel, Dec 26: "Make sure weapons aim
-- correctly at the target with the animations." A machine leans, sways and steps while it
-- aims, and its muzzle is not where the joint is that turns the gun. So the pose is made
-- first, and then the last joint before the gun is corrected by what is still missing.

local Aim = {}

-- `pivot`: the joint in the world before it turns. `turn`: how the pose has it. `rest`: what
-- comes after the turn, to the piece the gun belongs to. `muzzle` and `way`: the end of the
-- barrel and the direction it shoots in, both from that piece. Gives the turn that has the
-- line out of the barrel go through `target`; no more than `most` radians from the pose.
function Aim.turn(pivot: CFrame, turn: CFrame, rest: CFrame, muzzle: Vector3, way: Vector3, target: Vector3, most: number): CFrame
	local now = turn
	for _ = 1, 14 do -- three or four, unless it is very near
		local gun = pivot * now * rest
		local line = target - gun * muzzle
		-- What it aims at is inside of its own reach: there is no such line.
		if line.Magnitude < 1 then
			break
		end
		local from, to = gun:VectorToWorldSpace(way).Unit, line.Unit
		local axis = from:Cross(to)
		if axis.Magnitude < 5e-4 then
			break
		end
		local angle = math.atan2(axis.Magnitude, from:Dot(to))
		local inside = pivot:VectorToObjectSpace(axis.Unit)
		now = CFrame.new(now.Position) * CFrame.fromAxisAngle(inside, angle) * now.Rotation
	end
	local axis, much = (turn.Rotation:Inverse() * now.Rotation):ToAxisAngle()
	if math.abs(much) > most then
		return turn * CFrame.fromAxisAngle(axis, if much < 0 then -most else most)
	end
	return now
end

-- How far beside it a barrel points, in radians.
function Aim.off(gun: CFrame, muzzle: Vector3, way: Vector3, target: Vector3): number
	local from, to = gun:VectorToWorldSpace(way).Unit, (target - gun * muzzle).Unit
	return math.atan2(from:Cross(to).Magnitude, from:Dot(to))
end

return Aim
