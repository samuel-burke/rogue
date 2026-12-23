-- Run in Studio on the Server during play, with everyone standing at spawn.
-- Checks the rigs, the pool, the hidden sense, that a noise draws a robot, and
-- that there is a way through the base's openings. Takes about 15 seconds.
-- It uses its own copy of the robots and removes it at the end.
local PathfindingService = game:GetService("PathfindingService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Robots = require(ServerScriptService.Server.Robots:Clone())
local report = {}
local function check(ok, what)
	table.insert(report, (if ok then "ok    " else "FAIL  ") .. what)
end

local before = {}
for _, child in Workspace:GetChildren() do
	before[child] = true
end
Robots.build()
local folder
for _, child in Workspace:GetChildren() do
	if child.Name == "Robots" and not before[child] then
		folder = child
	end
end

local function active()
	local list = {}
	for _, model in folder:GetChildren() do
		if model:GetAttribute("State") ~= "Parked" then
			table.insert(list, model)
		end
	end
	return list
end

local ok, problem = pcall(function()
	check(#folder:GetChildren() == 3, "pool of three")
	for _, model in folder:GetChildren() do
		local parts, joints, welds = 0, 0, 0
		for _, item in model:GetDescendants() do
			if item:IsA("BasePart") then
				parts += 1
			elseif item:IsA("Motor6D") then
				joints += 1
			elseif item:IsA("Weld") then
				welds += 1
			end
		end
		check(parts <= 34 and joints == 20 and welds == parts - 21, `{model.Name}: {parts} parts, {joints} joints, {welds} welds`)
	end
	check(#active() == 0, "asleep after build")

	local seen = {}
	for seed = 1, 60 do
		Robots.reset(Random.new(seed))
		seen[Robots.getSense()] = true
	end
	check(seen.Sound and seen.Light and seen.Signal, "all three senses get picked")

	Robots.wake(9)
	check(#active() == 3, "never more than three")
	for _, model in active() do
		local at = model.PrimaryPart.Position
		check(Vector2.new(at.X, at.Z - 29).Magnitude > 45, `{model.Name} walks in far from spawn`)
	end
	Robots.wake(1)
	check(#active() == 1, "wake(1) leaves one")
	Robots.sleep()
	check(#active() == 0, "sleep parks them")

	-- A noise draws a robot that hears.
	local seed = 1
	repeat
		seed += 1
		Robots.reset(Random.new(seed))
	until Robots.getSense() == "Sound"
	Robots.wake(1)
	local robot = active()[1]
	local start = robot.PrimaryPart.Position
	local noise = start:Lerp(Vector3.new(0, start.Y, 75), 0.4)
	Robots.hear(noise, 500)
	task.wait(0.4)
	check(robot:GetAttribute("State") == "Alert", `stops and turns at a noise ({robot:GetAttribute("State")})`)
	task.wait(5)
	local gained = (start - noise).Magnitude - (robot.PrimaryPart.Position - noise).Magnitude
	check(gained > 10, `walks to the noise ({math.floor(gained)} studs closer)`)
	Robots.sleep()

	local function way(name, from, to)
		local path = PathfindingService:CreatePath(Robots.AGENT)
		path:ComputeAsync(from, to)
		check(path.Status == Enum.PathStatus.Success, `path: {name} ({path.Status.Name})`)
	end
	way("garage door", Vector3.new(0, 1, 60), Vector3.new(0, 1, 14))
	way("round the yard fence", Vector3.new(-120, 1, 10), Vector3.new(0, 1, 55))
	way("under the ladder", Vector3.new(0, 1, 55), Vector3.new(29, 1, 20))
	way("to the plant hall", Vector3.new(0, 1, 55), Vector3.new(300, 1, 0))
	way("to the launch site", Vector3.new(0, 1, 55), Vector3.new(0, 1, 200))
	-- Shut outside the finale, so no path is the right answer then.
	local door = Workspace.CommandRoom:FindFirstChild("Door", true)
	table.insert(report, `info  server room door is {if door.Position.Y > door.Size.Y then "open" else "shut"}`)
	local path = PathfindingService:CreatePath(Robots.AGENT)
	path:ComputeAsync(Vector3.new(30, 1, -14), Vector3.new(60, 1, -14))
	table.insert(report, `info  path: into the server room ({path.Status.Name}, should only succeed while open)`)
end)
check(ok, `ran to the end {if ok then "" else problem}`)

Robots.destroy()
local result = table.concat(report, "\n")
print(result)
return result
