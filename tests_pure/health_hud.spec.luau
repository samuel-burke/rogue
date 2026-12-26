--!nocheck
-- The two bars in the top right corner (src/client/HealthHud.luau), and what the truck and
-- the town's vehicles can take (src/server/VehicleHull.luau).

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3 = roblox.Vector3

return function(t)
	local function setup()
		local world = Pretend.new(".")
		world.stubs["src/server/Credits"] = { add = function() end }
		local model = world.new("Model", "Truck")
		local root = world.new("Part", "Chassis")
		root.Parent = model
		model.PrimaryPart = root
		root.CFrame = roblox.CFrame.new(0, 3, 0)
		root.AssemblyLinearVelocity = Vector3.zero
		model.Parent = world.services.Workspace
		return world, model, root
	end

	t.test("a vehicle wears down, breaks, and is as new after a reset", function()
		local world, model = setup()
		local Hull = world.load("src/server/VehicleHull")
		Hull.build(model, Vector3.new(8, 4, 20))
		t.eq(model:GetAttribute("Hull"), 100)
		Hull.hit(model, 60)
		t.eq(model:GetAttribute("Hull"), 40)
		t.eq(model:GetAttribute("Broken"), nil)
		Hull.hit(model, 60)
		t.eq(model:GetAttribute("Hull"), 0)
		t.eq(model:GetAttribute("Broken"), true)
		t.ok(Hull.isBroken(model))
		Hull.reset(model)
		t.eq(model:GetAttribute("Hull"), 100)
		t.eq(model:GetAttribute("Broken"), nil)
		Hull.hit(world.new("Model", "Other"), 10) -- not one of them: nothing happens
	end)

	t.test("the bar turns amber and then red, and knows what somebody sits in", function()
		local world, model, root = setup()
		local Hud = world.load("src/client/HealthHud")
		t.ok(Hud.color(1) ~= Hud.color(0.4) and Hud.color(0.4) ~= Hud.color(0.2))
		local seat = world.new("VehicleSeat", "DriverSeat")
		seat.Parent = model
		t.eq(Hud.vehicle(seat), nil, "a chair is no vehicle")
		t.eq(Hud.vehicle(nil), nil)
		model:AddTag("ArmyTruck")
		t.eq(Hud.vehicle(seat), model)
		model:SetAttribute("Kind", "Truck")
		t.eq(Hud.title(model), "TRUCK")
		model:SetAttribute("Kind", "Scout")
		t.eq(Hud.title(model), "SCOUT")
	end)
end
