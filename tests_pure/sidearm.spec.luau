--!nocheck
-- The server's side of the gun (src/server/Sidearm.luau) in a pretend Roblox:
-- which shots count, when it is in the hand, and when it is not.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function setup()
	local world = Pretend.new(".")
	local space = rawget(world.services.Workspace, "_").props
	space.Raycast = function()
		return space.Wall
	end
	local player = world.addPlayer("P1", 1)
	rawget(player, "_").props.GetNetworkPing = function()
		return 0.08
	end
	local hand = world.new("Part", "RightHand")
	hand.CFrame = CFrame.new(1, 3, 44)
	hand.Size = Vector3.new(1, 1.2, 1)
	hand.Parent = player.Character
	local root = player.Character.HumanoidRootPart
	root.Position = Vector3.new(0, 3, 44)
	local round = world.new("Folder", "Round")
	local Sidearm = world.load("src/server/Sidearm")
	Sidearm.start(round)
	local drone = world.new("Model", "Drone")
	rawget(drone, "_").props.GetExtentsSize = function()
		return Vector3.new(3, 2, 3)
	end
	local body = world.new("Part", "Body")
	body.Position = Vector3.new(0, 30, 90)
	body.Parent = drone
	drone.Parent = world.services.Workspace
	local s = { world = world, player = player, hits = 0, drone = drone, body = body, Sidearm = Sidearm, space = space }
	Sidearm.track(drone, body, function()
		s.hits += 1
	end)
	local eye = Vector3.new(2, 6, 36)
	function s.shoot(way, at)
		round.Shoot.OnServerEvent:Fire(player, eye, way or (body.Position - eye), if at == nil then drone else at)
	end
	return s
end

return function(t)
	t.test("a straight shot counts and draws the gun", function()
		local s = setup()
		t.ok(s.drone:HasTag("Shootable"))
		t.eq(s.player:GetAttribute("Drawn"), nil)
		s.shoot()
		t.eq(s.hits, 1)
		t.eq(s.player:GetAttribute("Drawn"), true)
		t.ok(s.player.Character:FindFirstChild("Sidearm"))
	end)

	t.test("it goes back on the hip by itself", function()
		local s = setup()
		s.shoot()
		s.world.run(4)
		t.eq(s.player:GetAttribute("Drawn"), true)
		s.world.run(2)
		t.eq(s.player:GetAttribute("Drawn"), nil)
		t.eq(s.player.Character:FindFirstChild("Sidearm"), nil)
	end)

	t.test("the wrong way, through a wall, or at nothing does not count", function()
		local s = setup()
		s.shoot(Vector3.new(1, 0, 0))
		s.world.run(1)
		local wall = s.world.new("Part", "Wall")
		wall.Size = Vector3.new(36, 26, 1)
		wall.Transparency = 0
		s.space.Wall = { Instance = wall }
		s.shoot()
		s.space.Wall = nil
		s.world.run(1)
		s.shoot(nil, false)
		t.eq(s.hits, 0)
	end)

	t.test("not with full hands, not when dead, not once it is down", function()
		for _, name in { "Tool", "Burden", "HeldSince" } do
			local s = setup()
			s.player:SetAttribute(name, 1)
			s.shoot()
			t.eq(s.hits, 0, name)
			t.eq(s.player:GetAttribute("Drawn"), nil, name)
		end
		local dead = setup()
		dead.player.Character.Humanoid.Health = 0
		dead.shoot()
		t.eq(dead.hits, 0)
		local done = setup()
		done.Sidearm.drop(done.drone)
		done.shoot()
		t.eq(done.hits, 0)
		t.eq(done.player:GetAttribute("Drawn"), nil, "nothing to shoot, nothing in the hand")
	end)

	t.test("a desk in the way does not stop a shot", function()
		local s = setup()
		local desk = s.world.new("Part", "Desk")
		desk.Size = Vector3.new(6, 3, 3)
		desk.Transparency = 0
		s.space.Raycast = function(_, _, _, how)
			return if table.find(how.FilterDescendantsInstances, desk) then nil else { Instance = desk }
		end
		s.shoot()
		t.eq(s.hits, 1)
	end)

	t.test("it goes away with the button, and by itself for a tool", function()
		local s = setup()
		local Hands = s.world.load("src/server/Hands")
		s.shoot()
		t.eq(s.player:GetAttribute("InHand"), "Sidearm")
		t.ok(Hands.away(s.player))
		t.eq(s.player:GetAttribute("Drawn"), nil)
		s.world.run(1)
		s.shoot()
		t.eq(s.player:GetAttribute("Drawn"), true)
		Hands.take(s.player, "Crowbar", function() end)
		t.eq(s.player:GetAttribute("Drawn"), nil)
		t.eq(s.player:GetAttribute("InHand"), "Crowbar")
	end)

	t.test("picking something up puts it away", function()
		local s = setup()
		s.shoot()
		s.player:SetAttribute("Burden", 0.6)
		s.world.run(0.5)
		t.eq(s.player:GetAttribute("Drawn"), nil)
	end)

	t.test("rubbish from a client is ignored", function()
		local s = setup()
		for _, bad in { "x", 5, true, Vector3.zero, Vector3.new(0 / 0, 1, 0) } do
			s.shoot(bad)
		end
		s.shoot(nil, "x")
		s.shoot(nil, s.body)
		t.eq(s.hits, 0)
	end)

	t.test("a held trigger all counts, a flood does not", function()
		local s = setup()
		for _ = 1, 10 do
			s.shoot()
			s.world.run(0.15)
		end
		t.eq(s.hits, 10)
		s.world.run(3)
		s.hits = 0
		for _ = 1, 100 do
			s.shoot()
		end
		t.ok(s.hits <= 4, s.hits)
	end)
end
