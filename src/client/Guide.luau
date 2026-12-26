--!strict
-- The lights in the floor that lead to an alarm. Samuel, Dec 26: "Stuff can also be a little
-- confusing where to go when an alarm goes off. And getting lost downstairs." As the ones in
-- a real building: a row of small arrows along the floor, round what stands in the way, down
-- the stairs and to the console. No words, and nothing out in the open.
--
--   Guide.to("Alarm", spot, isHurry)   the first of ORDER that has a place is led to
--   Guide.to("Alarm", nil)

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Base = require(ReplicatedStorage.Shared.Base)
local Config = require(ReplicatedStorage.Shared.Config)
local Markers = require(script.Parent.Markers)

local ORDER = { "Alarm", "Trouble" }
local COUNT, STEP = 14, 3.2 -- arrows, and studs between two
local FIRST = 3 -- studs ahead of the feet
local THERE = 9 -- close enough: the thing itself is lit
local STRAY = 7 -- off the way by this much: another one is looked for
local LOOK = 0.5 -- seconds between two looks
local RUN = 26 -- studs a second that the pulse runs
local AMBER, RED = Color3.fromRGB(255, 176, 64), Color3.fromRGB(255, 58, 44)
local BARS = 0.95 -- long, each half of an arrow
local LEGS = 5

local player = Players.LocalPlayer
local Guide = {}

type Goal = { at: Vector3, isHurry: boolean }
local goals: { [string]: Goal } = {}

function Guide.to(who: string, at: Vector3?, isHurry: boolean?)
	goals[who] = if at then { at = at, isHurry = isHurry == true } else nil
end

function Guide.goal(): Goal?
	for _, who in ORDER do
		if goals[who] then
			return goals[who]
		end
	end
	return nil
end

-- Doorway by doorway, the ends of each leg of the way there.
function Guide.legs(from: Vector3, to: Vector3): { Vector3 }
	local list = { from }
	local at = from
	for _ = 1, LEGS do
		local spot = Markers.next(at, to)
		table.insert(list, spot)
		if spot == to then
			break
		end
		at = spot
	end
	return list
end

-- Spots `step` apart along a line of points, and which way it goes on at each.
function Guide.along(points: { Vector3 }, first: number, step: number, count: number): { { at: Vector3, way: Vector3 } }
	local list = {}
	local wanted, gone = first, 0
	for index = 1, #points - 1 do
		local from, to = points[index], points[index + 1]
		local long = (to - from).Magnitude
		while long > 0.01 and wanted <= gone + long and #list < count do
			table.insert(list, { at = from:Lerp(to, (wanted - gone) / long), way = (to - from).Unit })
			wanted += step
		end
		gone += long
	end
	return list
end

-- How far somebody is along it, and how far beside it.
function Guide.where(points: { Vector3 }, at: Vector3): (number, number)
	local best, along, gone = math.huge, 0, 0
	for index = 1, #points - 1 do
		local from, to = points[index], points[index + 1]
		local way = to - from
		local long = way.Magnitude
		if long > 0.01 then
			local share = math.clamp((at - from):Dot(way) / (long * long), 0, 1)
			local off = (from + way * share - at).Magnitude
			if off < best then
				best, along = off, gone + long * share
			end
		end
		gone += long
	end
	return along, best
end

function Guide.start()
	if not Config.BiggerBase then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "GuideLights"
	local arrows: { { left: Part, right: Part } } = {}
	local function bar(): Part
		local p = Instance.new("Part")
		p.Name = "GuideLight"
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Size = Vector3.new(0.16, 0.05, BARS)
		p.Transparency = 1
		p.Parent = folder
		return p
	end
	for index = 1, COUNT do
		arrows[index] = { left = bar(), right = bar() }
	end
	folder.Parent = Workspace

	local finder = PathfindingService:CreatePath({ AgentRadius = 1.8, AgentHeight = 5, AgentCanJump = false, WaypointSpacing = 4 })
	local points: { Vector3 }? = nil -- on the way, at the feet
	local led: Vector3? = nil -- what they lead to
	local isLooking = false
	local lookedAt = -math.huge
	local spots: { { at: Vector3, way: Vector3 } } = {}
	local shown = -1

	-- Round the desks in this room and the next, straight on after that.
	local function look(from: Vector3, to: Vector3)
		isLooking = true
		local legs = Guide.legs(from, to)
		local found: { Vector3 } = {}
		for index = 1, #legs - 1 do
			local a, b = legs[index], legs[index + 1]
			local isDone = false
			local onStairs = Base.onRise((a + b) / 2) ~= nil
			if index <= 2 and not onStairs then
				local ok = pcall(function()
					finder:ComputeAsync(a, b)
				end)
				if ok and finder.Status == Enum.PathStatus.Success then
					for _, point in finder:GetWaypoints() do
						table.insert(found, point.Position + Vector3.new(0, 1, 0))
					end
					isDone = true
				end
			end
			if not isDone then
				table.insert(found, a)
				table.insert(found, b)
			end
		end
		points, led = found, to
		shown = -1
		isLooking = false
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local function lay()
		local ignore: { Instance } = { folder }
		for _, other in Players:GetPlayers() do
			if other.Character then
				table.insert(ignore, other.Character)
			end
		end
		params.FilterDescendantsInstances = ignore
		params.RespectCanCollide = true
		for index, arrow in arrows do
			local spot = spots[index]
			local hit = if spot then Workspace:Raycast(spot.at + Vector3.new(0, 1.5, 0), Vector3.new(0, -7, 0), params) else nil
			if not spot or not hit then
				arrow.left.Transparency, arrow.right.Transparency = 1, 1
				arrow.left:SetAttribute("Lies", nil)
				continue
			end
			local normal = hit.Normal
			local way = spot.way - normal * spot.way:Dot(normal)
			way = if way.Magnitude > 0.05 then way.Unit else Vector3.xAxis
			local at = CFrame.lookAt(hit.Position + normal * 0.09, hit.Position + normal * 0.09 + way, normal)
			arrow.left.CFrame = at * CFrame.new(-0.3, 0, 0) * CFrame.Angles(0, math.rad(-40), 0)
			arrow.right.CFrame = at * CFrame.new(0.3, 0, 0) * CFrame.Angles(0, math.rad(40), 0)
			arrow.left:SetAttribute("Lies", true)
		end
	end
	local isOut = true
	local function clear()
		points, led = nil, nil
		if not isOut then
			isOut = true
			for _, arrow in arrows do
				arrow.left.Transparency, arrow.right.Transparency = 1, 1
			end
		end
	end

	RunService.Heartbeat:Connect(function()
		local goal = Guide.goal()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not goal or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 or humanoid.Sit or player:GetAttribute("InPanel") or player:GetAttribute("InScene") then
			clear()
			return
		end
		local at = root.Position
		local place = Base.placeOf(at)
		if place == "OUTSIDE" or place == "ROOF" or Base.placeOf(goal.at) == "OUTSIDE" or (goal.at - at).Magnitude < THERE then
			clear()
			return
		end
		local clock = os.clock()
		local along, off = 0, math.huge
		if points then
			along, off = Guide.where(points, at)
		end
		if not isLooking and clock - lookedAt > LOOK and (not points or off > STRAY or not led or (led - goal.at).Magnitude > 2) then
			lookedAt = clock
			task.spawn(look, at, goal.at)
		end
		local line = points
		if not line then
			return
		end
		-- They stay where they lie, and go out behind whoever walks.
		local from = math.ceil((along + FIRST) / STEP) * STEP
		if from ~= shown then
			shown = from
			spots = Guide.along(line, from, STEP, COUNT)
			lay()
		end
		isOut = false
		local color = if goal.isHurry then RED else AMBER
		for index, arrow in arrows do
			if arrow.left:GetAttribute("Lies") then
				local wave = (clock * RUN - (from + index * STEP)) % (COUNT * STEP) / (COUNT * STEP)
				local glow = 0.72 - 0.6 * wave ^ 3 + 0.2 * (index / COUNT)
				for _, p in { arrow.left, arrow.right } do
					p.Color = color
					p.Transparency = math.clamp(glow, 0.08, 0.92)
				end
			end
		end
	end)
end

return Guide
