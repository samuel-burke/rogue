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
-- Also when that is nearer than the end of the barrel: then the barrel lies across it.
function Aim.turn(pivot: CFrame, turn: CFrame, rest: CFrame, muzzle: Vector3, way: Vector3, target: Vector3, most: number): CFrame
	-- Everything from the joint. The barrel is a line that goes past it at `beside`; the point
	-- of that line which is as far from the joint as the target is, has to come to the target.
	local goal = pivot:PointToObjectSpace(target) - turn.Position
	local line = rest:VectorToWorldSpace(way).Unit
	local point = rest * muzzle
	local beside = point - line * point:Dot(line)
	local along = goal:Dot(goal) - beside:Dot(beside)
	if along < 0.01 then
		return turn
	end
	local from = turn:VectorToWorldSpace(beside + line * math.sqrt(along)).Unit
	local to = goal.Unit
	local axis = from:Cross(to)
	if axis.Magnitude < 1e-5 then
		return turn
	end
	local angle = math.min(math.atan2(axis.Magnitude, from:Dot(to)), most)
	return CFrame.new(turn.Position) * CFrame.fromAxisAngle(axis.Unit, angle) * turn.Rotation
end

-- How far beside it a barrel points, in radians.
function Aim.off(gun: CFrame, muzzle: Vector3, way: Vector3, target: Vector3): number
	local from, to = gun:VectorToWorldSpace(way).Unit, (target - gun * muzzle).Unit
	return math.atan2(from:Cross(to).Magnitude, from:Dot(to))
end

return Aim
