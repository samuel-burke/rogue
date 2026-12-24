--!strict
-- Going straight through things (shared/Breaks.luau, server/Breakables.luau).
--
--   Breaking.ahead(root)    each frame for whoever drives: what is right in front is out
--                           of the way before the car gets there. Gives back how much of
--                           the speed is left
--   Breaking.start()        the pieces fly, for everybody

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Breaks = require(ReplicatedStorage.Shared.Breaks)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)

local LOOK = 0.09 -- seconds ahead
local MARGIN = 0.8
local POINTS = {
	Vector3.new(-3, 0, -6.5), Vector3.new(0, 0, -6.5), Vector3.new(3, 0, -6.5),
	Vector3.new(-3, 0, 0), Vector3.new(3, 0, 0),
	Vector3.new(-3, 0, 6.5), Vector3.new(0, 0, 6.5), Vector3.new(3, 0, 6.5),
}
local SEEN = 260 -- studs: further off nobody misses the pieces
local LASTS = 5
local AT_ONCE = 14 -- models in pieces at the same time

local Breaking = {}

local gone: { [Model]: number } = {}
local flying = 0

local function open(model: Model)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.CanCollide = false
		end
	end
end

local function throw(model: Model, velocity: Vector3)
	local p = model.PrimaryPart
	local camera = Workspace.CurrentCamera
	local kind = Breaks.KINDS[(model:GetAttribute("Kind") or "") :: string]
	if not p or not kind then
		return
	end
	Foley.at(kind.sound, p.Position)
	local isFar = not camera or (camera.CFrame.Position - p.Position).Magnitude > SEEN or flying >= AT_ONCE
	local parts: { BasePart } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			if not isFar and item.Transparency ~= 1 and #parts < 8 then
				local copy = item:Clone()
				copy:ClearAllChildren()
				copy.LocalTransparencyModifier = 0
				table.insert(parts, copy)
			end
			item.LocalTransparencyModifier = 1
		end
	end
	if #parts == 0 then
		return
	end
	flying += 1
	local piece = Instance.new("Model")
	piece.Name = "Pieces"
	table.sort(parts, function(a, b)
		return a.Size.Magnitude > b.Size.Magnitude
	end)
	for index, copy in parts do
		copy.Anchored = false
		copy.CanCollide = false
		copy.CanTouch = false
		copy.CanQuery = false
		copy.Massless = index > 1
		copy.Parent = piece
		if index > 1 then
			local joint = Instance.new("WeldConstraint")
			joint.Part0, joint.Part1 = parts[1], copy
			joint.Parent = copy
		end
	end
	piece.Parent = Workspace
	local way = velocity * Vector3.new(1, 0, 1)
	local across = if way.Magnitude > 1 then Vector3.yAxis:Cross(way.Unit) else Vector3.xAxis
	parts[1].AssemblyLinearVelocity = way * kind.throw + Vector3.new(math.random(-6, 6), 8 + way.Magnitude * 0.12 * kind.throw, math.random(-6, 6))
	-- What stands tall goes over forwards.
	parts[1].AssemblyAngularVelocity = across * (if model:GetAttribute("Kind") == "Tree" then 1.6 else 4 + math.random() * 5)
	task.delay(0.35, function()
		for _, copy in parts do
			copy.CanCollide = true -- and lies where it comes down
		end
	end)
	task.delay(LASTS - 1, function()
		for _, copy in parts do
			copy.CanCollide = false
			TweenService:Create(copy, TweenInfo.new(1), { Transparency = 1 }):Play()
		end
	end)
	task.delay(LASTS, function()
		flying -= 1
		piece:Destroy()
	end)
end

function Breaking.ahead(root: BasePart): number
	local velocity = root.AssemblyLinearVelocity
	local speed = velocity.Magnitude
	if speed < 10 then
		return 1
	end
	local remote = ReplicatedStorage:FindFirstChild("Smash")
	local left = 1
	for _, model in CollectionService:GetTagged("Breaks") do
		local p = (model :: Model).PrimaryPart
		if not p or gone[model :: Model] or model:GetAttribute("Down") then
			continue
		end
		local reach = 12 + speed * LOOK + p.Size.Magnitude / 2
		local gap = p.Position - root.Position
		if gap.X * gap.X + gap.Z * gap.Z > reach * reach then
			continue
		end
		local kind = Breaks.KINDS[model:GetAttribute("Kind") :: string]
		if not kind or speed < kind.least then
			continue
		end
		local half = p.Size / 2 + Vector3.one * MARGIN
		local isHit = false
		for _, point in POINTS do
			local from = p.CFrame:PointToObjectSpace(root.CFrame:PointToWorldSpace(point))
			local way = p.CFrame:VectorToObjectSpace(velocity * LOOK)
			-- Two looks along the way, so that nothing thin is stepped over.
			for _, share in { 0.35, 0.7, 1 } do
				local at = from + way * share
				if math.abs(at.X) <= half.X and math.abs(at.Y) <= half.Y and math.abs(at.Z) <= half.Z then
					isHit = true
					break
				end
			end
			if isHit then
				break
			end
		end
		if isHit then
			gone[model :: Model] = os.clock()
			open(model :: Model)
			left *= kind.keep
			Cinema.kick(kind.kick)
			throw(model :: Model, velocity)
			if remote and remote:IsA("RemoteEvent") then
				remote:FireServer(model)
			end
		end
	end
	return left
end

local started = false
function Breaking.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild("Smash") :: RemoteEvent
		remote.OnClientEvent:Connect(function(model: Model?, velocity: Vector3)
			-- Whoever drove through it has seen it already.
			if model and not gone[model] then
				gone[model] = os.clock()
				throw(model, velocity)
			end
		end)
	end)
	-- It stands again: the server has put it back.
	local function watch(model: Instance)
		gone[model :: Model] = nil
		for _, item in model:GetDescendants() do
			if item:IsA("BasePart") then
				item.LocalTransparencyModifier = 0
			end
		end
	end
	CollectionService:GetInstanceAddedSignal("Breaks"):Connect(watch)
	CollectionService:GetInstanceRemovedSignal("Breaks"):Connect(function(model)
		gone[model :: Model] = nil
	end)
end

return Breaking
