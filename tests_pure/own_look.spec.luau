--!nocheck
-- What was made to stop the game looking like any Roblox place: that none of it
-- gets in the way of a car or a body, and that nothing sticks out of the ground.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum

return function(t)
	local world = Pretend.new(".")
	world.services.Workspace:SetAttribute("WideMap", true)
	local workspace = world.services.Workspace
	local Plan = world.load("src/shared/MapPlan")

	local function folder(name)
		local item = world.new("Folder", name)
		item.Parent = workspace
		return item
	end

	t.test("a broken road and its ramp are only to look at", function()
		local BrokenRoad = world.load("src/server/BrokenRoad")
		local place = folder("Broken")
		local near, far = CFrame.new(-348, 0, 73), CFrame.new(-392, 0, 73)
		BrokenRoad.ramp(place, CFrame.new(0, 2, 0), 18, 4, 20)
		BrokenRoad.bank(place, Vector3.new(-348, Plan.TOP, 73), Vector3.new(-1, 0, 0), 36, 3)
		BrokenRoad.edge(place, Vector3.new(-348, Plan.TOP, 73), Vector3.new(-1, 0, 0), 4)
		BrokenRoad.pit(place, Vector3.new(-348, Plan.TOP, 73), Vector3.new(-392, Plan.TOP, 73), -12, 5)
		local count = 0
		for _, item in place:GetDescendants() do
			if item:IsA("BasePart") then
				count += 1
				t.ok(not item.CanCollide and not item.CanQuery and not item.CanTouch, `{item.Name} is in the way`)
			end
		end
		t.ok(count > 40, `{count} pieces`)
	end)

	t.test("the river banks stay under the ground a car drives on, and out of the jumps", function()
		local banks = world.load("src/server/Land").banks()
		t.ok(#banks > 100 and #banks < 900, `{#banks} lumps`)
		for _, lump in banks do
			t.ok(lump.at.Y + lump.radius <= -1.5, "a lump stands out of the ground")
			for name, jump in Plan.JUMPS do
				local low, high = math.min(jump.near.x, jump.far.x), math.max(jump.near.x, jump.far.x)
				if lump.at.X > low - 2 and lump.at.X < high + 2 then
					t.ok(math.abs(lump.at.Z - jump.near.z) - lump.radius > 11, `a lump in the {name} jump`)
				end
			end
		end
	end)

	t.test("the mountains and the far city are past the ground anybody can reach", function()
		local place = folder("Far")
		world.load("src/server/World").build(place)
		local b, seen = Plan.BOUNDS, { Ridge = 0, Tower = 0 }
		for _, item in place:GetDescendants() do
			if item:IsA("BasePart") and seen[item.Name] then
				seen[item.Name] += 1
				local at, wide = item.CFrame.Position, item.Size.X / 2
				t.ok(math.max(item.Size.X, item.Size.Y, item.Size.Z) <= 2048, "too large for a part")
				if item.Name == "Ridge" then
					-- How wide the ball is where it comes out of the ground.
					local up = -at.Y
					wide = math.sqrt(math.max(wide ^ 2 - up ^ 2, 0))
				end
				local away = Vector3.new(math.max(b.x0 - at.X, at.X - b.x1, 0), 0, math.max(b.z0 - at.Z, at.Z - b.z1, 0)).Magnitude
				t.ok(away > wide, `{item.Name} at {at} reaches in by {wide - away}`)
				t.ok(not item.CanCollide and not item.CastShadow)
			end
		end
		t.eq(seen.Ridge, 44)
		t.ok(seen.Tower > 60)
	end)

	t.test("plain plastic gets a real surface, and lamps are left alone", function()
		local Surfaces = world.load("src/server/Surfaces")
		local place = folder("Plain")
		local function part(name, material, clear)
			local p = world.new("Part", name)
			p.Material, p.Transparency = material, clear or 0
			p.Parent = place
			return p
		end
		local beam, lamp = part("MountBeam", Enum.Material.SmoothPlastic), part("RoadLamp", Enum.Material.SmoothPlastic)
		local lit = part("Rail", Enum.Material.Neon)
		local unseen = part("Pipe", Enum.Material.SmoothPlastic, 1)
		t.eq(Surfaces.dress(place), 1)
		t.eq(beam.Material, Enum.Material.Metal)
		t.eq(lamp.Material, Enum.Material.SmoothPlastic)
		t.eq(lit.Material, Enum.Material.Neon)
		t.eq(unseen.Material, Enum.Material.SmoothPlastic)
	end)

	t.test("no hill stands on a road, and the tunnel is open at both ends", function()
		local world = Pretend.new(".")
		local Land, MapPlan = world.load("src/server/Land"), world.load("src/shared/MapPlan")
		local tall = MapPlan.TUNNEL.tall
		for _, road in MapPlan.ROADS do
			local points = MapPlan.smooth(road.points, road.bend or 0, 60)
			for index = 1, #points - 1 do
				local a, b = points[index], points[index + 1]
				local dx, dz = b.x - a.x, b.z - a.z
				local long = math.sqrt(dx * dx + dz * dz)
				for along = 0, long, 2 do
					for _, side in { -1, -0.5, 0, 0.5, 1 } do
						local off = side * (road.wide / 2 - 1)
						local x, z = Land.cell(a.x + (dx * along - dz * off) / long, a.z + (dz * along + dx * off) / long)
						t.ok(MapPlan.height(x, z) <= 0.5 or Land.bottom(x, z) >= tall, `{road.name}: a hill in the way at {x}, {z}`)
					end
				end
			end
		end
	end)
end
