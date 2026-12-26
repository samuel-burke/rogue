-- How the truck and the town's vehicles look when they are hurt (client/VehicleHurt.luau).
local roblox = require("./support/roblox")

local function setup()
	local world = roblox.new(".")
	local Vector3, CFrame, Color3 = require("@lune/roblox").Vector3, require("@lune/roblox").CFrame, require("@lune/roblox").Color3
	local car = world.new("Model", "Warden")
	local root = world.new("Part", "Chassis")
	root.CFrame, root.Position = CFrame.new(0, 2, 0), Vector3.new(0, 2, 0)
	root.Parent = car
	car.PrimaryPart = root
	local function prop(name, layers)
		local model = world.new("Model", name)
		local made = {}
		for _, layer in layers do
			local mesh = world.new("MeshPart", layer)
			mesh.Transparency = if layer == "Glass" then 0.35 else 0
			mesh.Color = Color3.new(1, 1, 1)
			mesh.Material = if layer == "Glow" then require("@lune/roblox").Enum.Material.Neon else require("@lune/roblox").Enum.Material.SmoothPlastic
			if layer == "Body" then
				local skin = world.new("SurfaceAppearance", "SurfaceAppearance")
				skin.Color = Color3.new(1, 1, 1)
				skin.Parent = mesh
			end
			mesh.Parent = model
			made[layer] = mesh
		end
		model.Parent = car
		return made
	end
	local s = { world = world, car = car, body = prop("WardenBodyProp", { "Body", "Glass", "Glow" }), door = prop("WardenDoorLProp", { "Body", "Glass" }), root = root }
	car.Parent = world.services.Workspace
	world.services.CollectionService.GetTagged = function(_, tag)
		return if tag == "TownCar" then { car } else {}
	end
	local camera = world.new("Camera", "Camera")
	camera.CFrame = CFrame.new(0, 5, 20)
	world.services.Workspace.CurrentCamera = camera
	world.load("src/client/VehicleHurt").start()
	function s.hull(left)
		car:SetAttribute("Hull", left)
		world.services.RunService.RenderStepped:Fire(1 / 60)
	end
	return s
end

return function(t)
	t.test("one that nobody touched has nothing on it", function()
		local s = setup()
		s.hull(100)
		t.eq(s.root:FindFirstChild("Wound"), nil)
		t.eq(s.body.Body.SurfaceAppearance.Color.R, 1)
	end)

	t.test("soot, then the doors' windows, then all of them, then fire", function()
		local s = setup()
		s.hull(70)
		local some = s.body.Body.SurfaceAppearance.Color.R
		t.ok(some < 1)
		t.eq(s.door.Glass.Transparency, 0.35)
		s.hull(50)
		t.ok(s.body.Body.SurfaceAppearance.Color.R < some)
		t.eq(s.door.Glass.Transparency, 1)
		t.eq(s.body.Glass.Transparency, 0.35)
		t.eq(s.root.Wound.HurtFire.Enabled, false)
		s.hull(10)
		t.eq(s.body.Glass.Transparency, 1)
		t.eq(s.root.Wound.HurtFire.Enabled, true)
		s.hull(0)
		t.eq(s.body.Glow.Material, require("@lune/roblox").Enum.Material.SmoothPlastic)
	end)

	t.test("repaired it is as it was", function()
		local s = setup()
		s.hull(0)
		s.hull(100)
		t.eq(s.body.Body.SurfaceAppearance.Color.R, 1)
		t.eq(s.body.Glass.Transparency, 0.35)
		t.eq(s.door.Glass.Transparency, 0.35)
		t.eq(s.body.Glow.Material, require("@lune/roblox").Enum.Material.Neon)
		t.eq(s.body.Glow.Color.R, 1)
		t.eq(s.root.Wound.HurtFire.Enabled, false)
	end)
end
