--!strict
-- What the server does for a body that dies: it stays in one piece and is held where it
-- fell, for client/Fallen.luau to lay it down. When and where they come back, what they
-- drop and who gets their seat is none of this file's business and stays as it was.
--
-- In a seat the body stays with it, but the seat itself is free at once, as it was when
-- Roblox broke every joint.
--
-- Off switch: FallPose.ENABLED.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FallPose = require(ReplicatedStorage.Shared.FallPose)
local HoldTogether = require(ReplicatedStorage.Shared.HoldTogether)

local DEEPEST = 80 -- as in client/Fallen.luau
local JUST_LEFT = 0.25 -- seconds: dying can throw them out of the seat first

local Fallen = {}

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
params.IgnoreWater = true -- they go to the bottom

local function hasFloor(at: Vector3): boolean
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	return Workspace:Raycast(at, Vector3.new(0, -DEEPEST, 0), params) ~= nil
end

local function leaveIn(seat: BasePart, character: Model, root: BasePart, humanoid: Humanoid)
	local hold = Instance.new("Weld")
	hold.Name = "Slumped"
	hold.Part0 = seat
	hold.Part1 = root
	hold.C0 = seat.CFrame:ToObjectSpace(root.CFrame)
	hold.Parent = root
	local joint = seat:FindFirstChild("SeatWeld")
	if joint then
		joint:Destroy()
	end
	-- Somebody else sits down there: not in the same place as this one.
	local link: RBXScriptConnection? = nil
	link = seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occupant = (seat :: any).Occupant
		if occupant and occupant ~= humanoid then
			if link then
				link:Disconnect()
			end
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") then
					part.Transparency = 1
				end
			end
		end
	end)
	character.Destroying:Once(function()
		if link then
			link:Disconnect()
		end
	end)
end

local function watch(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.BreakJointsOnDeath = false
	HoldTogether.keep(character, humanoid)
	local lastSeat: BasePart?, leftAt = nil, 0
	local now: BasePart? = nil
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		if now and not humanoid.SeatPart then
			lastSeat, leftAt = now, os.clock()
		end
		now = humanoid.SeatPart
	end)
	humanoid.Died:Connect(function()
		local root = character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return -- fell out of the world
		end
		character:SetAttribute("DownSince", Workspace:GetServerTimeNow())
		local seat = humanoid.SeatPart or (if os.clock() - leftAt < JUST_LEFT then lastSeat else nil)
		if seat and seat.Parent then
			leaveIn(seat, character, root, humanoid)
		elseif hasFloor(root.Position) then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.Anchored = true
			-- Nobody trips over them, and no car is stopped by them.
			for _, part in character:GetChildren() do
				if part:IsA("BasePart") then
					part.CanCollide = false
				end
			end
		end
	end)
end

local started = false
-- Before anybody has a body.
function Fallen.start()
	if started or not FallPose.ENABLED then
		return
	end
	started = true
	local function welcome(player: Player)
		player.CharacterAdded:Connect(watch)
		if player.Character then
			task.spawn(watch, player.Character)
		end
	end
	Players.PlayerAdded:Connect(welcome)
	for _, player in Players:GetPlayers() do
		welcome(player)
	end
end

return Fallen
