--!strict
-- Stops the local player from jumping out of the rocket in flight. The server
-- sets the RocketLocked attribute while they are flying or waiting in orbit.

local Players = game:GetService("Players")

local RocketSeat = {}

function RocketSeat.start()
	local player = Players.LocalPlayer
	local function apply()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, not player:GetAttribute("RocketLocked"))
		end
	end
	player:GetAttributeChangedSignal("RocketLocked"):Connect(apply)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid", 10)
		apply()
	end)
end

return RocketSeat
