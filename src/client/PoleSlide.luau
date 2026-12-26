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

function PoleSlide.start()
	RunService.Heartbeat:Connect(function()
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 or humanoid.Sit then
			return
		end
		local at = root.Position
		local speed = PoleSlide.pull(at, humanoid.MoveDirection)
		if speed then
			root.AssemblyLinearVelocity = speed
		end
	end)
end

return PoleSlide
