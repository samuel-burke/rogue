-- Run in Studio on the Server at the start of play, before anyone has opened a
-- door or moved a thing. Checks the budgets, that every hiding spot can be
-- reached by hand, and that nothing behind a shut door can be reached.
local Players = game:GetService("Players")
local Items = require(game.ServerScriptService.Server.Items)
local Doors = require(game.ServerScriptService.Server.Doors)
local report = {}
local bad = 0

local function check(ok, what)
	if not ok then
		bad += 1
		table.insert(report, "FAIL: " .. what)
	end
end

local items = workspace:FindFirstChild("Items")
local doors = workspace:FindFirstChild("Doors")
if not items or not doors then
	return "FAIL: Items.build or Doors.build has not run"
end

-- Budgets
local parts, lights = 0, 0
for _, root in { items, doors } do
	for _, thing in root:GetDescendants() do
		if thing:IsA("BasePart") then
			parts += 1
			check(not thing.CanTouch, "CanTouch on " .. thing:GetFullName())
			if root == items then
				check(not thing.CanQuery and not thing.CanCollide, "item part is solid: " .. thing:GetFullName())
			end
		elseif thing:IsA("Light") then
			lights += 1
			check(not thing.Shadows, "shadows on " .. thing:GetFullName())
		end
	end
end
check(parts <= 160, `{parts} parts`)
check(lights <= 6, `{lights} lights`)

local count = {}
for _, model in items:GetChildren() do
	count[model.Name] = (count[model.Name] or 0) + 1
	check(#model:GetChildren() <= 10, model.Name .. " has too many parts")
end
for kind, wanted in { Crowbar = 1, Screwdriver = 1, CircuitBoard = 3, Fuse = 2, KeyCard = 1, Radio = 1, BlankDrive = 1 } do
	check(count[kind] == wanted, `{kind}: {count[kind] or 0}, wanted {wanted}`)
end

-- Reaching
local ignore = { items }
for _, player in Players:GetPlayers() do
	if player.Character then
		table.insert(ignore, player.Character)
	end
end
local sight = RaycastParams.new()
sight.FilterType = Enum.RaycastFilterType.Exclude
sight.FilterDescendantsInstances = ignore
local ground = RaycastParams.new()
ground.FilterType = Enum.RaycastFilterType.Exclude
ground.FilterDescendantsInstances = ignore
ground.RespectCanCollide = true
local body = OverlapParams.new()
body.FilterType = Enum.RaycastFilterType.Exclude
body.FilterDescendantsInstances = ignore
body.RespectCanCollide = true

-- A place to stand from which `target` can be seen and is close enough.
local function standFor(target, isAllowed)
	for _, away in { 1.5, 2.5, 3.5, 5, 6.5 } do
		for step = 0, 23 do
			local angle = step / 24 * math.pi * 2
			local over = target + Vector3.new(math.cos(angle) * away, 3.5, math.sin(angle) * away)
			local floor = workspace:Raycast(over, Vector3.new(0, -12, 0), ground)
			if not floor or not isAllowed(floor.Position) then
				continue
			end
			local root = floor.Position + Vector3.new(0, 3, 0)
			if (root - target).Magnitude > 8 then
				continue
			end
			if #workspace:GetPartBoundsInBox(CFrame.new(root), Vector3.new(1.6, 4, 1.6), body) > 0 then
				continue
			end
			local eye = root + Vector3.new(0, 1.8, 0)
			if not workspace:Raycast(eye, target - eye, sight) then
				return floor.Position
			end
		end
	end
	return nil
end

local function anywhere()
	return true
end
for _, spot in Items.Spots do
	check(standFor(spot.cframe.Position + Vector3.new(0, 0.3, 0), anywhere), "cannot reach spot: " .. spot.name)
end

-- x0, x1, z0, z1 of each locked place.
local FOOTPRINTS = {
	Storage = { -50, -42.5, -2, 12 },
	Comms = { -49, -42.5, -25, -14 },
	Locker = { 39.1, 41.2, 21.25, 26.25 },
	GuardHut = { 91.5, 100.5, 26, 36 },
}
for _, name in Doors.Names do
	local f = FOOTPRINTS[name]
	local function outside(at)
		return at.X < f[1] or at.X > f[2] or at.Z < f[3] or at.Z > f[4]
	end
	for index, spot in Doors.Spots[name] do
		local from = standFor(spot.Position + Vector3.new(0, 0.3, 0), outside)
		check(not from, `{name} spot {index} can be reached from {from} with the door shut`)
	end
end

table.insert(report, `Items and doors: {bad} failures. {parts} parts, {lights} lights, {#Items.Spots} hiding spots.`)
return table.concat(report, "\n")
