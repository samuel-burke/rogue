--!strict
-- Our people have broad shoulders, and with the doors shut their elbows would come out through
-- them. In what stands in the town (tag TownCar) they keep their arms closer in.
--
--   SeatFit.start()   once

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local IN = 0.72 -- studs

local SeatFit = {}

local last: { [Instance]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

local function isAboard(humanoid: Humanoid): boolean
	local at: Instance? = humanoid.SeatPart
	while at and at ~= Workspace do
		if at:HasTag("TownCar") then
			return true
		end
		at = at.Parent
	end
	return false
end

local function step()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not character or not humanoid or not humanoid.SeatPart or not isAboard(humanoid) then
			continue
		end
		for side, name in { [1] = "Left", [-1] = "Right" } do
			local arm = character:FindFirstChild(name .. "UpperArm")
			local joint: any = arm and arm:FindFirstChild(name .. "Shoulder")
			-- What is there already is from the step before: nothing has moved it since.
			if joint and joint.Transform ~= last[joint] then
				local new = CFrame.new(side * IN, 0, 0) * joint.Transform
				joint.Transform = new
				last[joint] = joint.Transform
			end
		end
	end
end

function SeatFit.start()
	-- After the animations of this frame.
	RunService.PreSimulation:Connect(step)
end

return SeatFit
