--!strict
-- The pole from the control room to the power house. Step into its opening and
-- you slide; there is no button. Steering for the table (north) as you pass the
-- hall gets you off there. Only your own body, which your own client moves anyway.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Base = require(ReplicatedStorage.Shared.Base)

local SPEED = 24 -- studs a second, one floor in about a second
local REACH = 1.7 -- inside the opening, which is 3.6 wide
local PULL = 6 -- how firmly you are drawn to the pole
local STEP_OFF = 18
local HEIGHT = 3 -- a body's root above its feet
-- The ladder comes up at the edge of its opening. From one side you would go over
-- the top and fall again, from another your head meets the floor. So the last
-- piece of the climb is ours, from any side.
local TAKE_AT = Base.UP - 4.4 -- a body's root, before its head is at the floor
local OUT_SECONDS = 0.55
local ladder = (function(): Base.Box
	for _, door in Base.Doors do
		if door.name == "Ladder" then
			return door.hole
		end
	end
	error("Base has no ladder")
end)()

local PoleSlide = {}

-- What a body should do here: its speed, or nil to leave it alone. `move` is where
-- the player steers.
function PoleSlide.pull(at: Vector3, move: Vector3): Vector3?
	local pole = Base.Pole
	local away = Vector3.new(at.X - pole.x, 0, at.Z - pole.z)
	if math.abs(away.X) > REACH or math.abs(away.Z) > REACH then
		return nil
	end
	-- Not standing at the bottom, nor above the top floor yet.
	if at.Y < pole.foot + HEIGHT + 0.8 or at.Y > Base.UP + HEIGHT + 0.5 then
		return nil
	end
	local isAtHall = at.Y > HEIGHT - 1 and at.Y < HEIGHT + 3
	-- Rails stand on the other three sides, and whoever walks in faces south.
	if isAtHall and move.Z < -0.3 then
		return Vector3.new(0, 2, -STEP_OFF)
	end
	-- Beside the pole, not in it.
	local flat = away.Magnitude
	local goal = if flat > 0.05 then away.Unit * 0.9 else Vector3.new(0, 0, -0.9)
	local pull = (goal - away) * PULL
	return Vector3.new(pull.X, -SPEED, pull.Z)
end

-- The way off the ladder: up beside it, then west onto the floor. `share` is 0 to 1.
function PoleSlide.climbOut(from: Vector3, share: number): Vector3
	local over = Vector3.new(from.X, Base.UP + HEIGHT + 0.3, from.Z)
	local to = Vector3.new(ladder.x0 - 2, Base.UP + HEIGHT + 0.1, (ladder.z0 + ladder.z1) / 2)
	if share < 0.6 then
		return from:Lerp(over, share / 0.6)
	end
	return over:Lerp(to, math.min(1, (share - 0.6) / 0.4))
end

function PoleSlide.isAtTop(at: Vector3): boolean
	return at.Y > TAKE_AT
		and at.Y < Base.UP + HEIGHT + 1
		and at.X > ladder.x0 - 2.5
		and at.X < ladder.x1
		and at.Z > ladder.z0
		and at.Z < ladder.z1
end

-- Whoever climbs from the west still holds the key that walks them east, back into
-- the opening. Until they let go or turn, they wait at its edge: how far to put
-- them back, or nil. Their speed alone will not do: walking wins it back at once.
function PoleSlide.wait(at: Vector3): number?
	local edge = ladder.x0 - 1.6
	if at.X <= edge or at.X > ladder.x0 + 2 or at.Y < Base.UP + 1 or at.Z < ladder.z0 - 1 or at.Z > ladder.z1 + 1 then
		return nil
	end
	return edge - at.X
end

function PoleSlide.isStillGoing(move: Vector3): boolean
	return move.X > 0.3
end

function PoleSlide.start()
	local from: Vector3? = nil
	local isWaiting = false
	local began = 0
	RunService.Heartbeat:Connect(function()
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 or humanoid.Sit then
			from = nil
			isWaiting = false
			return
		end
		local at = root.Position
		if from then
			local share = (os.clock() - began) / OUT_SECONDS
			-- Upright all the way, or the body tumbles and stays down.
			local look = root.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			local place = PoleSlide.climbOut(from, share)
			root.CFrame = if flat.Magnitude > 0.1 then CFrame.lookAt(place, place + flat) else CFrame.new(place)
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			if share >= 1 then
				from = nil
				isWaiting = true
				humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
				humanoid:ChangeState(Enum.HumanoidStateType.Running)
			end
			return
		end
		if humanoid:GetState() == Enum.HumanoidStateType.Climbing and root.AssemblyLinearVelocity.Y > 1 and PoleSlide.isAtTop(at) then
			from, began = at, os.clock()
			humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
			return
		end
		if isWaiting then
			isWaiting = PoleSlide.isStillGoing(humanoid.MoveDirection)
			local back = if isWaiting then PoleSlide.wait(at) else nil
			if back then
				local speed = root.AssemblyLinearVelocity
				root.CFrame += Vector3.new(back, 0, 0)
				root.AssemblyLinearVelocity = Vector3.new(0, speed.Y, speed.Z)
				return
			end
		end
		local speed = PoleSlide.pull(at, humanoid.MoveDirection)
		if speed then
			root.AssemblyLinearVelocity = speed
		end
	end)
end

return PoleSlide
