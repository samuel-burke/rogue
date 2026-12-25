--!nocheck
-- The fifty models and the hunting day in one place: nothing EON's machine, the
-- drive or the board needs stands in a model. With Config.BiggerBase off, as it is
-- played.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function around(p)
	local c, half = p.CFrame, p.Size / 2
	local low, high = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				local at = c * (half * Vector3.new(x, y, z))
				low, high = low:Min(at), high:Max(at)
			end
		end
	end
	return low, high
end

local function touch(a, b)
	local a0, a1 = around(a)
	local b0, b1 = around(b)
	return a0.X < b1.X and b0.X < a1.X and a0.Y < b1.Y and b0.Y < a1.Y and a0.Z < b1.Z and b0.Z < a1.Z
end

return function(t)
	local world = Pretend.new(".")
	world.useModels("Props")
	world.useModels("Rocket")
	world.stubs["src/server/Hazards"] = {}
	world.stubs["src/server/Ranks"] = { cleared = function() end }
	world.stubs["src/server/Upgrades"] = { has = function()
		return false
	end }
	local workspace = world.services.Workspace
	local room = world.load("src/server/Room").build()
	world.load("src/server/WaterRoom").build(room)
	world.load("src/server/Decor").build(room)
	world.load("src/server/SystemsDecor").build(room)
	world.load("src/server/Outside").build()
	world.load("src/server/LaunchSite").build()
	world.load("src/server/Doors").build(room)
	world.load("src/server/Items").build()
	local _, sites = world.load("src/server/SortieSites").build()
	local Rules = world.load("src/shared/NestRules")
	local Nest = world.load("src/server/Nest")

	local meshes, stands = {}, {}
	for _, item in workspace:GetDescendants() do
		if item.ClassName == "MeshPart" then
			table.insert(meshes, item)
		end
	end
	local things = world.new("Folder", "Things")
	things.Parent = workspace
	for name in Rules.PLACES do
		Nest.build(things, things, name, { "STRIKE", "RADAR", "COMMS" }, { onPull = function() end })
	end
	local function box(name, size, at)
		local p = world.new("Part", name)
		p.Size, p.CFrame, p.Parent = size, at, things
	end
	box("Board", Vector3.new(13, 6.5, 0.3), CFrame.new(0, 14.5, -4))
	box("Car", Vector3.new(17, 5, 8), CFrame.new(18, 2.7, 56))
	for _, site in sites do
		box("Core", Vector3.new(3, 4, 3), CFrame.new(site.case + Vector3.new(0, 2.1, 0)))
		-- The way of the car, over the jump and back.
		local from, to = site.near.Position, site.far.Position
		box("Way", Vector3.new(8, 24, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to) * CFrame.new(0, 12.6, 0))
	end
	for _, item in things:GetDescendants() do
		if item.ClassName == "Part" then
			table.insert(stands, item)
		end
	end

	t.test("no model stands in the machine, its walls, the car, the board or the way there", function()
		t.ok(#meshes > 300, `only {#meshes} meshes`)
		for _, mesh in meshes do
			for _, p in stands do
				-- The jump ramp and the bridges, torn or whole, are what the way leads over.
				if touch(mesh, p) and not (p.Name == "Way" and (mesh.Parent.Name == "JumpRampProp" or string.find(mesh.Parent.Name, "^Bridge") ~= nil)) then
					t.ok(false, `{mesh.Parent.Name} {mesh.Name} at {mesh.CFrame.Position} in {p.Name} at {p.CFrame.Position}`)
				end
			end
		end
	end)

	if require("@lune/process").env.ROGUE_WIDE == "1" then
		return -- the jump is far from it there, and it stays (map.spec.luau)
	end
	t.test("the old road block at the jump goes with its model, the two beside it stay", function()
		local left = 0
		for _, item in workspace.Outside:GetChildren() do
			if item.Name == "SawhorseProp" or item.Name == "TrafficConeProp" then
				left += 1
				t.ok(item:FindFirstChildWhichIsA("BasePart").Position.X > -70, `{item.Name} still stands at the jump`)
			end
		end
		local isUploaded = world.load("src/server/Props").has("Sawhorse")
		t.eq(left, if isUploaded then 3 else 1, "two saw horses and a cone")
	end)
end
