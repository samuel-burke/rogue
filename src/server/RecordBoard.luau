--!strict
-- Two steel boards high on the front wall, either side of the garage door: the
-- crew's best results and orders on the left as you face it, and each person's own
-- service record on the right. Here is only the steel. client/RecordScreens.luau
-- writes on them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)

-- Between the pillars, over the warning signs and under the conduit. The wall
-- below stays bare for the extinguishers.
local WIDE, TALL = 11.6, 7.2
local HIGH, ASIDE = 15.2, 14.1

local RecordBoard = {}

function RecordBoard.build(room: Instance)
	local z = Config.RoomSize.Z / 2 - 0.75
	local folder = Instance.new("Folder")
	folder.Name = "RecordBoards"
	-- Facing the wall from the hall, +X is on the left.
	for name, x in { CrewRecord = ASIDE, ServiceRecord = -ASIDE } do
		-- Its back face is the one with the writing, so it is turned about.
		local at = CFrame.new(x, HIGH, z) * CFrame.Angles(0, math.pi, 0)
		local screen = Kit.part(folder, name, Vector3.new(WIDE, TALL, 0.2), at, Color3.fromRGB(12, 14, 18))
		screen.Name = name
		for _, y in { -1, 1 } do
			Kit.metal(Kit.part(folder, "BoardRim", Vector3.new(WIDE + 0.5, 0.25, 0.4), at * CFrame.new(0, y * (TALL / 2 + 0.12), 0), Kit.TRIM))
		end
		for _, side in { -1, 1 } do
			Kit.metal(Kit.part(folder, "BoardRim", Vector3.new(0.25, TALL + 0.5, 0.4), at * CFrame.new(side * (WIDE / 2 + 0.12), 0, 0), Kit.TRIM))
			for _, y in { -1, 1 } do
				Kit.metal(Kit.part(folder, "BoardBolt", Vector3.new(0.18, 0.18, 0.5), at * CFrame.new(side * (WIDE / 2 + 0.12), y * (TALL / 2 + 0.12), 0), Kit.METAL))
			end
		end
	end
	folder.Parent = room
end

return RecordBoard
