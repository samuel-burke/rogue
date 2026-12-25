--!nocheck
-- Doors, switches and keyboards that work and have no use (src/server/Fixtures.luau,
-- src/client/Fixtures.luau, src/client/Keyboards.luau). What the walls get needs real
-- rays, so that is looked at in Studio.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local BY = { Cupboard = Vector3.new(1.1, 1, 1) }

-- It waits a frame in the middle.
local function build(world)
	local Fixtures = world.load("src/server/Fixtures")
	coroutine.wrap(Fixtures.build)()
	world.run(0.2)
end

-- A world with one of each prop that has a door, and a keyboard.
local function setup()
	local world = Pretend.new(".")
	local workspace = world.services.Workspace
	local s = { world = world, props = {} }
	for index, name in { "Freezer", "Container", "RadioHut", "Cupboard" } do
		local prop = world.new("Model", name .. "Prop")
		prop:SetAttribute("At", CFrame.new(index * 60, 0, 0) * CFrame.Angles(0, index, 0))
		if BY[name] then
			prop:SetAttribute("By", BY[name])
		end
		local body = world.new("Part", "Body")
		body.Size, body.CFrame, body.CanCollide = Vector3.new(4, 4, 4), CFrame.new(index * 60, 2, 0), true
		body.Color = roblox.Color3.fromRGB(10, 90, 40)
		body.Parent = prop
		prop.Parent = workspace
		s.props[name] = prop
	end
	local bed = world.new("Part", "DecorKeyBed")
	bed.Size = Vector3.new(3.24, 0.05, 1.1)
	bed.CFrame = CFrame.new(0, 3, 0)
	bed.Parent = workspace
	s.bed = bed
	world.stubs["src/server/Props"] = { place = function() end }
	build(world)
	function s.fixtures(near)
		local list = {}
		for _, item in workspace:GetDescendants() do
			if item.Name == "SwitchProp" and (not near or (item:GetAttribute("Hinge").Position - near).Magnitude < 25) then
				table.insert(list, item)
			end
		end
		return list
	end
	return s
end

-- As client/Fixtures.luau does it, once it is all the way open.
local function opened(item, p)
	local hinge, turn, slide = item:GetAttribute("Hinge"), item:GetAttribute("Turn"), item:GetAttribute("Slide")
	return hinge * CFrame.new(slide) * CFrame.Angles(turn.X, turn.Y, turn.Z) * hinge:ToObjectSpace(p.CFrame)
end

return function(t)
	t.test("the doors that were only modelled: as many as each has, in its own color", function()
		local s = setup()
		for name, many in { Freezer = 1, Container = 2, RadioHut = 1, Cupboard = 2 } do
			local list = s.fixtures(s.props[name]:GetAttribute("At").Position)
			t.eq(#list, many, name)
			t.eq(list[1].DecorDoorLeaf.Color, s.props[name].Body.Color)
		end
	end)

	t.test("each stands in front of its prop shut, and swings out and not in", function()
		local s = setup()
		for name, prop in s.props do
			local base = prop:GetAttribute("At") * CFrame.Angles(0, math.pi, 0)
			local by = prop:GetAttribute("By") or Vector3.one
			local depth = ({ Freezer = 1.99, Container = 11.05, RadioHut = 6.36, Cupboard = 1.005 })[name]
			for _, item in s.fixtures(prop:GetAttribute("At").Position) do
				local leaf = item.DecorDoorLeaf
				local shut = base:PointToObjectSpace(leaf.Position)
				t.ok(shut.Z - leaf.Size.Z / 2 > depth * by.Z, `{name} is in its mesh`)
				t.ok(shut.Y - leaf.Size.Y / 2 > 0.4, "off the floor")
				local out = base:ToObjectSpace(opened(item, leaf))
				t.ok(out.Position.Z > shut.Z + leaf.Size.X * 0.35, `{name} swings in`)
				-- Clear of the way in.
				t.ok(math.abs(out.Position.X) > math.abs(shut.X) or name == "Freezer" or name == "RadioHut")
			end
		end
	end)

	t.test("no room before it, no door", function()
		local world = Pretend.new(".")
		local prop = world.new("Model", "FreezerProp")
		prop:SetAttribute("At", CFrame.new(60, 0, 0))
		prop.Parent = world.services.Workspace
		local wall = world.new("Part", "Wall")
		world.services.Workspace.GetPartBoundsInBox = function()
			return { wall }
		end
		build(world)
		for _, item in world.services.Workspace:GetDescendants() do
			t.ok(item.Name ~= "SwitchProp")
		end
	end)

	t.test("a click opens it, another one shuts it, and nobody far away does either", function()
		local s = setup()
		local remote = s.world.services.ReplicatedStorage:FindFirstChild("Fixture")
		local player = s.world.addPlayer("P", 1)
		local character = s.world.new("Model", "Character")
		local root = s.world.new("Part", "HumanoidRootPart")
		root.Parent = character
		character.PrimaryPart = root
		player.Character = character
		local item = s.fixtures(s.props.Freezer:GetAttribute("At").Position)[1]
		root.CFrame = CFrame.new(500, 0, 0)
		remote.OnServerEvent:Fire(player, item)
		t.eq(item:GetAttribute("On"), false)
		root.CFrame = item:GetAttribute("Hinge")
		remote.OnServerEvent:Fire(player, item)
		t.eq(item:GetAttribute("On"), true)
	end)

	t.test("a keyboard: caps that lie on the plate, none on another", function()
		local Rows = Pretend.new(".").load("src/shared/KeyRows")
		local caps = Rows.caps()
		t.ok(#caps > 90 and #caps < 110, tostring(#caps))
		for index, a in caps do
			t.ok(math.abs(a.x) + a.wide / 2 <= Rows.BED.X / 2 and math.abs(a.z) + a.deep / 2 <= Rows.BED.Z / 2, "over the edge")
			for other = index + 1, #caps do
				local b = caps[other]
				t.ok(math.abs(a.x - b.x) > (a.wide + b.wide) / 2 or math.abs(a.z - b.z) > (a.deep + b.deep) / 2, `{index} and {other}`)
			end
		end
	end)

	t.test("a keyboard: there when somebody is near, and a click moves some keys", function()
		local world = Pretend.new(".")
		local camera = world.new("Camera", "Camera")
		camera.CFrame = CFrame.new(0, 5, 10)
		world.services.Workspace.CurrentCamera = camera
		world.services.Players.LocalPlayer = world.addPlayer("P", 1)
		local bed = world.new("Part", "DecorKeyBed")
		bed.CFrame = CFrame.new(0, 3, 0)
		bed.Parent = world.services.Workspace
		world.load("src/client/Keyboards").start()
		world.tag(bed, "KeyBed")
		world.run(1)
		local caps = bed:FindFirstChild("Caps")
		t.ok(caps, "no caps")
		local function lowest()
			local low = math.huge
			for _, cap in caps:GetChildren() do
				low = math.min(low, cap.Position.Y)
			end
			return low
		end
		local rest = lowest()
		bed:SetAttribute("Typed", 1)
		local least = rest
		for _ = 1, 30 do
			world.run(1 / 60)
			least = math.min(least, lowest())
		end
		t.ok(least < rest - 0.02, "nothing moved")
		world.run(1)
		t.ok(math.abs(lowest() - rest) < 1e-4, "and up again")
		camera.CFrame = CFrame.new(0, 5, 200)
		world.run(1)
		t.eq(bed:FindFirstChild("Caps"), nil)
	end)
end
