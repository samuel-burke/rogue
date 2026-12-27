--!nocheck
-- The server's side of the guns (src/server/Sidearm.luau, Items.luau, GunRack.luau)
-- in a pretend Roblox: which shots count and for how much, what is in the hand, and
-- what is on the belt.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function setup(how)
	local world = Pretend.new(".")
	local space = rawget(world.services.Workspace, "_").props
	space.Raycast = function()
		return space.Wall
	end
	local player = world.addPlayer("P1", 1)
	rawget(player, "_").props.GetNetworkPing = function()
		return 0.08
	end
	for name, size in { RightHand = Vector3.new(1, 1.2, 1), LowerTorso = Vector3.new(2, 0.6, 1), UpperTorso = Vector3.new(2, 1.6, 1) } do
		local part = world.new("Part", name)
		part.CFrame = CFrame.new(1, 3, 44)
		part.Size = size
		part.Parent = player.Character
	end
	local root = player.Character.HumanoidRootPart
	root.Position = Vector3.new(0, 3, 44)
	root.AssemblyLinearVelocity = Vector3.zero
	local round = world.new("Folder", "Round")
	local Items = world.load("src/server/Items")
	Items.build()
	Items.issue("Flashlight")
	Items.issue("Sidearm")
	local Sidearm = world.load("src/server/Sidearm")
	Sidearm.start(round)
	local s = { world = world, player = player, root = root, Sidearm = Sidearm, Items = Items, space = space, round = round, blows = {} }
	function s.add(at)
		local drone = world.new("Model", "Drone")
		rawget(drone, "_").props.GetExtentsSize = function()
			return Vector3.new(3, 2, 3)
		end
		local body = world.new("Part", "Body")
		body.Position = at
		body.Parent = drone
		local eye = world.new("Part", "Eye")
		eye.Position = at + Vector3.new(0, -0.1, -0.9)
		eye.Parent = drone
		drone.Parent = world.services.Workspace
		Sidearm.track(drone, body, function(_, blow)
			table.insert(s.blows, blow)
		end, how or { weak = "Eye", takesBlow = true })
		return drone, body
	end
	s.drone, s.body = s.add(Vector3.new(0, 12, 64))
	s.eye = Vector3.new(2, 6, 36)
	function s.shoot(way, hits)
		round.Shoot.OnServerEvent:Fire(player, s.eye, way or (s.body.Position - s.eye), if hits == nil then { { s.drone, false } } else hits)
	end
	function s.hits()
		local count = #s.blows
		table.clear(s.blows)
		return count
	end
	function s.ask(what)
		world.run(0.2)
		world.services.ReplicatedStorage.ItemsDrop.OnServerEvent:Fire(player, what)
	end
	function s.carried()
		return serde.decode("json", player:GetAttribute("Carrying"))
	end
	-- The gun and what it hangs from.
	function s.gun(kind)
		for _, item in player.Character:GetChildren() do
			if item:GetAttribute("Gun") == (kind or "Sidearm") then
				return item, item.PrimaryPart:FindFirstChildOfClass("Weld").Part0.Name
			end
		end
	end
	return s
end

return function(t)
	t.test("dropping out and coming back is no refill, the armory is", function()
		local s = setup()
		local players = s.world.services.Players
		s.player:SetAttribute("InHand", "Sidearm")
		s.shoot()
		s.world.run(1)
		s.shoot()
		s.world.run(1)
		local all = s.world.load("src/shared/Gunplay").carries(s.world.load("src/shared/Gunplay").GUNS.Sidearm)
		t.eq(s.hits() > 0, true)
		players.PlayerRemoving:Fire(s.player)
		players.PlayerAdded:Fire(s.player)
		t.eq(s.player:GetAttribute("KeptSidearm"), all - 2)
		s.Sidearm.fill(s.player)
		t.eq(s.player:GetAttribute("KeptSidearm"), nil)
		players.PlayerRemoving:Fire(s.player)
		players.PlayerAdded:Fire(s.player)
		t.eq(s.player:GetAttribute("KeptSidearm"), nil, "full again")
	end)

	t.test("everybody has a sidearm in slot 2, on the hip until it is taken out", function()
		local s = setup()
		t.eq(#s.carried(), 2)
		t.eq(s.carried()[2].kind, "Sidearm")
		t.eq(s.carried()[2].slot, 2)
		t.eq(select(2, s.gun()), "LowerTorso")
		t.eq(s.player:GetAttribute("Drawn"), nil)
		s.shoot()
		t.eq(s.hits(), 0, "nothing in the hand, nothing fired")
		s.ask(2)
		t.eq(s.player:GetAttribute("Drawn"), "Sidearm")
		t.eq(select(2, s.gun()), "RightHand")
		s.shoot()
		t.eq(s.hits(), 1)
		s.world.run(30)
		t.eq(s.player:GetAttribute("Drawn"), "Sidearm", "it stays out until it is put away")
		s.ask("Away")
		t.eq(s.player:GetAttribute("Drawn"), nil)
		t.eq(select(2, s.gun()), "LowerTorso")
	end)

	t.test("there is only ever one of it", function()
		local s = setup()
		for _, what in { 2, 1, 2, "Away", 2 } do
			s.ask(what)
			local count = 0
			for _, item in s.player.Character:GetChildren() do
				count += if item:GetAttribute("Gun") then 1 else 0
			end
			t.eq(count, 1)
		end
	end)

	t.test("the eye counts double, and only if there is one there", function()
		local s = setup()
		s.ask(2)
		local eye = s.drone.Eye.Position
		s.shoot(eye - s.eye, { { s.drone, true } })
		t.eq(s.blows[1].much, 2)
		t.eq(s.blows[1].isWeak, true)
		t.eq(s.blows[1].kind, "Sidearm")
		s.world.run(1)
		s.shoot()
		t.eq(s.blows[2].much, 1)
	end)

	t.test("one that knows nothing of blows is hit once for each bullet's worth", function()
		local s = setup({ weak = "Eye" })
		s.ask(2)
		s.shoot(nil, { { s.drone, true } })
		t.eq(s.hits(), 2)
		s.world.run(1)
		s.shoot()
		t.eq(s.hits(), 1)
	end)

	t.test("the wrong way, through a wall, or at nothing does not count", function()
		local s = setup()
		s.ask(2)
		s.shoot(Vector3.new(1, 0, 0))
		s.world.run(1)
		local wall = s.world.new("Part", "Wall")
		wall.Size = Vector3.new(36, 26, 1)
		wall.Transparency = 0
		s.space.Wall = { Instance = wall }
		s.shoot()
		s.space.Wall = nil
		s.world.run(1)
		s.shoot(nil, {})
		t.eq(s.hits(), 0)
	end)

	t.test("not with full hands, not when dead, not once it is down", function()
		for _, name in { "Tool", "Burden", "HeldSince" } do
			local s = setup()
			s.ask(2)
			s.player:SetAttribute(name, 1)
			s.shoot()
			t.eq(s.hits(), 0, name)
		end
		local dead = setup()
		dead.ask(2)
		dead.player.Character.Humanoid.Health = 0
		dead.shoot()
		t.eq(dead.hits(), 0)
		local done = setup()
		done.ask(2)
		done.Sidearm.drop(done.drone)
		done.shoot()
		t.eq(done.hits(), 0)
	end)

	t.test("a desk in the way does not stop a shot", function()
		local s = setup()
		s.ask(2)
		local desk = s.world.new("Part", "Desk")
		desk.Size = Vector3.new(6, 3, 3)
		desk.Transparency = 0
		s.space.Raycast = function(_, _, _, how)
			return if table.find(how.FilterDescendantsInstances, desk) then nil else { Instance = desk }
		end
		s.shoot()
		t.eq(s.hits(), 1)
	end)

	t.test("a load in both hands puts it away", function()
		local s = setup()
		s.ask(2)
		s.player:SetAttribute("Burden", 0.6)
		s.world.run(0.5)
		t.eq(s.player:GetAttribute("Drawn"), nil)
	end)

	t.test("rubbish from a client is ignored", function()
		local s = setup()
		s.ask(2)
		for _, bad in { "x", 5, true, Vector3.zero, Vector3.new(0 / 0, 1, 0) } do
			s.shoot(bad)
		end
		s.world.run(1)
		for _, bad in { "x", 5, { 5 }, { "x" }, { { s.body, true } }, { { "x" } }, { [2] = { s.drone } } } do
			s.shoot(nil, bad)
			s.world.run(0.3)
		end
		t.eq(s.hits(), 0)
	end)

	t.test("every shot of a quick finger counts, a flood does not", function()
		local s = setup()
		s.ask(2)
		for _ = 1, 12 do
			s.shoot()
			s.world.run(0.14)
		end
		t.eq(s.hits(), 12)
		s.world.run(3)
		for _ = 1, 100 do
			s.shoot()
		end
		t.ok(s.hits() <= 4)
	end)

	t.test("it remembers when somebody last fired, for whoever hunts them", function()
		local s = setup()
		t.eq(s.Sidearm.firedAt(s.player), -math.huge)
		s.ask(2)
		s.shoot(nil, {})
		t.eq(s.Sidearm.firedAt(s.player), s.world.clock)
	end)

	t.test("a passenger draws by firing, and it goes back by itself", function()
		local s = setup()
		local seat = s.world.new("Seat", "PassengerSeat")
		s.player.Character.Humanoid.SeatPart = seat
		s.shoot()
		t.eq(s.hits(), 1)
		t.eq(s.player:GetAttribute("Drawn"), "Sidearm")
		t.eq(select(2, s.gun()), "RightHand")
		s.world.run(4)
		t.eq(s.player:GetAttribute("Drawn"), "Sidearm")
		s.world.run(2)
		t.eq(s.player:GetAttribute("Drawn"), nil)
		t.eq(select(2, s.gun()), "LowerTorso")
		-- And at once when they get out.
		s.shoot()
		s.player.Character.Humanoid.SeatPart = nil
		s.world.run(0.5)
		t.eq(s.player:GetAttribute("Drawn"), nil)
	end)

	t.test("a passenger with a rifle fires that, until it is empty; a driver never does", function()
		local s = setup()
		s.Items.issue("Rifle")
		s.world.run(0.2)
		local seat = s.world.new("Seat", "PassengerSeat")
		s.player.Character.Humanoid.SeatPart = seat
		s.shoot()
		t.eq(s.hits(), 1)
		t.eq(s.player:GetAttribute("Drawn"), "Rifle")
		t.eq(select(2, s.gun("Rifle")), "RightHand")
		for _ = 1, 400 do
			s.world.run(0.12)
			s.shoot()
			if s.player:GetAttribute("Drawn") ~= "Rifle" then
				break
			end
		end
		t.eq(s.player:GetAttribute("Drawn"), "Sidearm", "none left")

		s = setup()
		s.Items.issue("Rifle")
		s.world.run(0.2)
		local car = s.world.new("Model", "Car")
		car:SetAttribute("PassengerId", 0)
		local wheel = s.world.new("VehicleSeat", "Seat")
		wheel.Parent = car
		s.player.Character.Humanoid.SeatPart = wheel
		s.shoot()
		t.eq(s.player:GetAttribute("Drawn"), "Sidearm")
	end)

	t.test("a driver with somebody beside them has both hands on the wheel, and so has one in the truck", function()
		for _, beside in { 77, false } do
			local s = setup()
			local car = s.world.new("Model", "Car")
			if beside then
				car:SetAttribute("PassengerId", beside)
			end
			local seat = s.world.new("VehicleSeat", "Seat")
			seat.Parent = car
			s.player.Character.Humanoid.SeatPart = seat
			s.shoot()
			t.eq(s.hits(), 0)
			t.eq(s.player:GetAttribute("Drawn"), nil)
		end
	end)

	t.test("a driver alone shoots with one hand, and no faster than that", function()
		local s = setup()
		local car = s.world.new("Model", "Car")
		car:SetAttribute("PassengerId", 0)
		local seat = s.world.new("VehicleSeat", "Seat")
		seat.Parent = car
		s.player.Character.Humanoid.SeatPart = seat
		s.shoot()
		s.shoot()
		t.eq(s.hits(), 1, "two at once")
		t.eq(s.player:GetAttribute("Drawn"), "Sidearm")
		s.world.run(0.4)
		s.shoot()
		t.eq(s.hits(), 1)
	end)

	local function withRack()
		local s = setup()
		local room = s.world.new("Model", "Room")
		local Rack = s.world.load("src/server/GunRack")
		Rack.build(room)
		Rack.stock()
		function s.lying()
			local list = {}
			for _, item in s.world.services.Workspace.Items:GetChildren() do
				if item.Name == "Shotgun" then
					table.insert(list, item)
				end
			end
			return list
		end
		return s
	end

	t.test("two shotguns stand in the rack, barrel up, in front of the wall", function()
		local s = withRack()
		t.eq(#s.lying(), 2)
		for _, gun in s.lying() do
			local low, high = math.huge, -math.huge
			for _, part in gun:GetChildren() do
				local half = part.Size / 2
				for x = -1, 1, 2 do
					for y = -1, 1, 2 do
						for z = -1, 1, 2 do
							local at = part.CFrame * Vector3.new(half.X * x, half.Y * y, half.Z * z)
							low, high = math.min(low, at.Y), math.max(high, at.Y)
							t.ok(at.Z < 33.15 and at.Z > 32, `{part.Name} is in the wall or in the way: {at}`)
							t.ok(at.X > 12.3 and at.X < 15.5, `{part.Name} sticks out: {at}`)
						end
					end
				end
			end
			t.ok(low > 1.7 and low < 1.85, `the stock is at {low}`)
			t.ok(high < 5.1, high)
		end
	end)

	t.test("the shotgun comes off the rack into the hand, and hangs on the back", function()
		local s = withRack()
		s.world.run(1)
		s.root.Position = Vector3.new(13.5, 3, 30)
		s.lying()[1].PrimaryPart.ProximityPrompt.Triggered:Fire(s.player)
		t.eq(#s.lying(), 1)
		t.eq(s.player:GetAttribute("Drawn"), "Shotgun")
		t.eq(s.carried()[1].slot, 3)
		s.ask(2)
		t.eq(s.player:GetAttribute("Drawn"), "Sidearm")
		t.eq(select(2, s.gun("Shotgun")), "LowerTorso")
	end)

	t.test("a blast hits all that it is told, by how far each one is, and once each", function()
		local s = withRack()
		s.world.run(1)
		s.root.Position = Vector3.new(13.5, 3, 30)
		s.lying()[1].PrimaryPart.ProximityPrompt.Triggered:Fire(s.player)
		s.root.Position = Vector3.new(0, 3, 44)
		local near = s.add(Vector3.new(1, 9, 58))
		s.shoot(Vector3.new(0.5, 10.5, 61) - s.eye, { { s.drone, false }, { near, true }, { near, false } })
		t.eq(#s.blows, 2)
		t.ok(s.blows[2].much > s.blows[1].much, "the nearer one gets more")
		t.ok(s.blows[2].much > 2 and s.blows[2].much <= 4)
		t.eq(s.blows[2].isWeak, false)
		s.shoot()
		s.shoot()
		s.hits()
		s.shoot()
		t.eq(s.hits(), 0, "it has to be pumped")
	end)

	t.test("one left far away goes back to the rack, not while somebody is there", function()
		local s = withRack()
		s.world.run(1)
		s.root.Position = Vector3.new(13.5, 3, 30)
		s.lying()[1].PrimaryPart.ProximityPrompt.Triggered:Fire(s.player)
		s.root.Position = Vector3.new(-160, 3, 40)
		s.root.CFrame = CFrame.new(-160, 3, 40)
		s.world.run(0.5)
		s.space.Raycast = function(_, from, way)
			local ground = s.world.new("Part", "Ground")
			ground.Anchored = true
			return if way.Y < -1 then { Instance = ground, Position = Vector3.new(from.X, 0, from.Z), Distance = 3 } else nil
		end
		s.ask(nil)
		t.eq(#s.lying(), 2)
		local function far()
			local count = 0
			for _, gun in s.lying() do
				count += if (gun.PrimaryPart.CFrame.Position - Vector3.new(14, 2, 33)).Magnitude > 10 then 1 else 0
			end
			return count
		end
		s.world.run(12)
		t.eq(far(), 1, "somebody is beside it")
		s.root.Position = Vector3.new(0, 3, 20)
		s.root.CFrame = CFrame.new(0, 3, 20)
		s.world.run(6)
		t.eq(far(), 0)
	end)

	t.test("after a death: a new sidearm, and the shotgun lies where they fell", function()
		local s = withRack()
		s.world.run(1)
		s.root.Position = Vector3.new(13.5, 3, 30)
		s.lying()[1].PrimaryPart.ProximityPrompt.Triggered:Fire(s.player)
		t.eq(#s.carried(), 3)
		s.player.Character.Humanoid.Died:Fire()
		t.eq(#s.carried(), 0)
		t.eq(#s.lying(), 2)
		s.player.CharacterAdded:Fire(s.player.Character)
		s.world.run(0.5)
		t.eq(#s.carried(), 2)
	end)
end
