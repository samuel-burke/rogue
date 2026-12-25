--!nocheck
-- What is modelled of EON's own things (assets/eon) fits where the game puts it: the sizes
-- in parts.json against the parts that are there without the models. With
-- ROGUE_MODELS=DIR the places themselves are built with them.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(t)
	local data = serde.decode("json", fs.readFile("assets/eon/parts.json"))
	local function around(name)
		local low, high = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
		for _, mesh in data.props[name].meshes do
			local at, half = Vector3.new(table.unpack(mesh.center)), Vector3.new(table.unpack(mesh.size)) / 2
			low, high = low:Min(at - half), high:Max(at + half)
		end
		return low, high
	end
	local function fits(name, low, high)
		local a, b = around(name)
		t.ok(a.X >= low.X and a.Y >= low.Y and a.Z >= low.Z, `{name} starts at {a}`)
		t.ok(b.X <= high.X and b.Y <= high.Y and b.Z <= high.Z, `{name} ends at {b}`)
	end

	t.test("the phones can take it", function()
		local meshes, all = 0, 0
		for name, prop in data.props do
			for mesh, info in prop.meshes do
				meshes += 1
				all += info.triangles
				t.ok(info.triangles < 10000, mesh)
			end
			if prop.swap then
				local count = 0
				for _ in prop.meshes do
					count += 1
				end
				t.eq(count, 1, `{name} stands in for one part`)
			end
		end
		t.ok(meshes <= 40, `{meshes} meshes`)
		-- They are never all in one place: what counts is a whole nest, further down.
		t.ok(all <= 40000, `{all} triangles`)
	end)

	t.test("each is as large as what it stands for", function()
		fits("EonCore", Vector3.new(-1.05, -0.01, -1.05), Vector3.new(1.05, 2.5, 1.05)) -- Sortie's case, two by 2.4
		fits("EonStack", Vector3.new(-2.05, -0.01, -1.8), Vector3.new(2.05, 12.1, 1.55)) -- NestRules.RACK
		fits("EonShell", Vector3.new(-0.1, 0, -1.6), Vector3.new(1.65, 3.25, 1.6)) -- half of NestRules.CRADLE
		fits("EonBox", Vector3.new(-2.6, -0.01, -2.1), Vector3.new(2.6, 9.4, 2.3)) -- PlugWays.BOX and the lamp
		fits("EonDoor", Vector3.new(-2.2, -3.5, -0.5), Vector3.new(2.2, 3.5, 0.35))
	end)

	if not process.env.ROGUE_MODELS then
		return
	end
	t.test("a place of EON's is built with them, and it opens and goes dark", function()
		local world = Pretend.new(".")
		world.useModels("Props")
		world.stubs["src/server/Hazards"] = {}
		world.stubs["src/server/Upgrades"] = { has = function()
			return false
		end }
		local Nest = world.load("src/server/Nest")
		local folder = world.new("Folder", "Things")
		folder.Parent = world.services.Workspace
		local nest = Nest.build(folder, folder, "FUEL", { "STRIKE", "RADAR", "COMMS" }, { onPull = function() end })
		local count = {}
		for _, item in nest.model:GetDescendants() do
			count[item.Name] = (count[item.Name] or 0) + 1
		end
		local whole = 0
		for name, prop in data.props do
			for _, info in prop.meshes do
				whole += info.triangles * (count[`{name}Prop`] or 0)
			end
		end
		t.ok(whole > 10000 and whole <= 40000, `{whole} triangles in a nest`)
		t.eq(count.EonStackProp, 3)
		t.eq(count.EonShellProp, 2)
		t.eq(count.EonCradleProp, 1)
		t.eq(count.EonEyeProp, 1)
		t.eq(#nest.halves, 4)
		t.eq(count.CradleSeam, nil, "no line hangs in the air")
		local cradle = nest.model:FindFirstChild("Cradle")
		t.ok(cradle.CanCollide and cradle.Transparency == 1, "still there to bump into")
		Nest.pull(nest, "RADAR")
		t.ok(not cradle.CanCollide, "open")
		t.eq(#nest.halves, 0)
		local plug = nest.plugs.RADAR
		t.ok(#plug.cable >= 3 and #plug.glow == 3)
		for _, list in { plug.cable, plug.glow } do
			for _, p in list do
				t.eq(p.Material, roblox.Enum.Material.SmoothPlastic, "dark")
			end
		end
		Nest.blind(nest)
		t.eq(nest.eyeGlass.Material, roblox.Enum.Material.SmoothPlastic)
	end)
end
