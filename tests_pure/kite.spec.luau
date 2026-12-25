--!nocheck
-- The crew's own drone: its rules (shared/KiteRules.luau), and the server's side of it
-- (server/Kite.luau) in a pretend Roblox. How it feels to fly is for Studio.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local K = Pretend.new(".").load("src/shared/KiteRules")
local DT = 1 / 20

local function setup()
	local world = Pretend.new(".")
	local s = { world = world, lures = 0, sent = {}, fx = {}, landed = {} }
	local function drone(start, parent)
		local model = world.new("Model", "Drone")
		local body = world.new("Part", "Body")
		body.CFrame = CFrame.new(start)
		body.AssemblyLinearVelocity = Vector3.zero
		body.CanSetNetworkOwnership = function()
			return false
		end
		body.Parent = model
		local align = world.new("AlignPosition")
		align.Position = start
		align.Parent = body
		world.new("AlignOrientation").Parent = body
		model.Parent = parent
		s.drone = { model = model, body = body, align = align, hits = 0 }
		return s.drone
	end
	world.stubs["src/server/Hazards"] = { makeDrone = drone }
	world.stubs["src/server/Helicopter"] = { turnOn = function()
		s.turns = (s.turns or 0) + 1
		return true
	end, lure = function()
		s.lures += 1
	end }
	world.stubs["src/server/Props"] = { stand = function() end }
	world.stubs["src/server/Sidearm"] = { from = function()
		return s.landed
	end }
	world.stubs["src/server/Sortie"] = { scene = function() end }
	s.round = world.new("Folder", "Round")
	s.player = world.addPlayer("P1", 1)
	s.root = s.player.Character.HumanoidRootPart
	s.root.Position = K.PAD + Vector3.new(0, 3, -5)
	s.Kite = world.load("src/server/Kite")
	s.Kite.build(s.round)
	s.round.KiteLink.FireClient = function(_, _, what)
		table.insert(s.sent, what)
	end
	s.round.KiteFx.FireAllClients = function(_, what)
		table.insert(s.fx, what)
	end
	s.prompt = world.services.Workspace.KiteStand.Desk.KitePrompt
	-- The body goes where it is held, as it does in the air.
	function s.run(seconds)
		for _ = 1, math.ceil(seconds / 0.1) do
			world.run(0.1)
			if not s.drone.body.Anchored then
				s.drone.body.CFrame = CFrame.new(s.drone.align.Position)
			end
		end
	end
	function s.mood()
		return s.drone.model:GetAttribute("Mood")
	end
	function s.fly(at)
		s.round.KitePose.OnServerEvent:Fire(s.player, at, Vector3.new(0, 0, 1), false)
	end
	return s
end

return function(t)
	t.test("a battery lasts for its time, less at full throttle, and loads on the stand", function()
		local function lasts(isBoost)
			local kite = K.new()
			kite.mood = "Up"
			local clock = 0
			while not K.step(kite, clock, DT, isBoost) do
				clock += DT
			end
			t.eq(kite.mood, "Wreck")
			return clock, kite
		end
		local calm, kite = lasts(false)
		t.ok(math.abs(calm - K.LASTS) < 1)
		t.ok(lasts(true) < K.LASTS / 2)
		t.ok(not K.mayFly(kite))
		t.eq(K.step(kite, calm + K.WRECK - 1, DT, false), nil)
		t.eq(K.step(kite, calm + K.WRECK, DT, false), "New")
		t.ok(K.mayFly(kite))
		kite.battery = 0
		for _ = 1, K.LOADS / DT do
			K.step(kite, 0, DT, false)
		end
		t.ok(kite.battery > 0.99)
	end)

	t.test("it finds its way back to the stand from the far end of the country", function()
		local seat = K.PAD + Vector3.new(0, K.SEAT, 0)
		local at, seconds, isDown = Vector3.new(-650, 5, 460), 0, false
		while not isDown and seconds < 60 do
			at, isDown = K.home(at, seat, DT)
			seconds += DT
		end
		t.ok(isDown, "never down")
		t.ok((at - seat).Magnitude < 0.01)
		t.ok(seconds < 25, tostring(seconds))
	end)

	t.test("whoever turns away from the line is missed, and whoever flies on is hit", function()
		for _, turns in { true, false } do
			local foe = K.anger(nil, 0, false)
			local at, velocity = Vector3.new(0, 20, 60), Vector3.new(60, 0, 0)
			t.eq(K.answer(foe, 0.1, Vector3.zero, at, velocity, true, 0), nil)
			t.eq(K.answer(foe, 1, Vector3.zero, at, velocity, true, 0), "Aim")
			local went = if turns then Vector3.new(0, 60, 0) else velocity
			t.eq(K.answer(foe, 1 + K.WARNS, Vector3.zero, at + went * K.WARNS, went, true, 0), if turns then "Miss" else "Hit")
		end
		local foe = K.anger(nil, 0, false)
		t.eq(K.answer(foe, 2, Vector3.zero, Vector3.new(0, 20, 60), Vector3.zero, false, 0), nil, "through a wall")
		t.eq(K.answer(foe, K.REMEMBERS + 1, Vector3.zero, Vector3.new(0, 20, 60), Vector3.zero, true, 0), "Over")
	end)

	t.test("nobody can say it is somewhere it cannot have flown to", function()
		local to = K.follow(Vector3.zero, Vector3.new(500, 0, 0), DT)
		t.ok(to.X < 25)
		t.eq(K.follow(Vector3.zero, Vector3.new(3, 0, 0), DT), Vector3.new(3, 0, 0))
	end)

	t.test("it is flown from the stand, comes home when let go, and rests", function()
		local s = setup()
		t.eq(s.mood(), "Rest")
		s.root.Position = Vector3.new(0, 3, -20)
		s.prompt.Triggered:Fire(s.player)
		t.eq(#s.sent, 0, "from across the hall")
		s.root.Position = K.PAD + Vector3.new(0, 3, -5)
		s.prompt.Triggered:Fire(s.player)
		t.eq(s.sent[1], "Open")
		s.run(0.2)
		t.eq(s.mood(), "Up")
		t.ok(not s.prompt.Enabled)
		for step = 1, 30 do
			s.fly(Vector3.new(25, 40, 44 + step * 8))
			s.run(0.1)
		end
		t.ok(s.drone.align.Position.Z > 200)
		s.root.Position = Vector3.new(0, 3, -20)
		s.run(0.2)
		t.eq(s.sent[#s.sent], "Close")
		t.eq(s.mood(), "Home")
		s.run(12)
		t.eq(s.mood(), "Rest")
		t.ok(s.drone.body.Anchored)
	end)

	t.test("a hit on the helicopter lures it, and what is hit shoots it down in the end", function()
		local s = setup()
		s.prompt.Triggered:Fire(s.player)
		s.run(0.2)
		local hull = s.world.new("Model", "HeliHull")
		local body = s.world.new("Part", "Body")
		body.CFrame = CFrame.new(25, 40, 90)
		body.Parent = hull
		hull.Parent = s.world.services.Workspace
		s.landed = { hull }
		for _ = 1, 40 do
			s.fly(Vector3.new(25, 20, 60))
			s.round.KiteShoot.OnServerEvent:Fire(s.player, Vector3.new(25, 20, 60), Vector3.new(0, 0, 1), {})
			s.run(0.5)
			if s.mood() == "Wreck" then
				break
			end
		end
		t.ok(s.lures > 0)
		t.ok(table.find(s.fx, "Aim") ~= nil)
		t.eq(s.mood(), "Wreck", "hanging still in front of it")
		t.ok(table.find(s.sent, "Hurt") ~= nil)
		t.eq(s.sent[#s.sent], "Close")
		s.run(K.WRECK + 1)
		t.eq(s.mood(), "Rest")
	end)

	t.test("five hits in a row draw the helicopter off, slow ones do not, and not again at once", function()
		local sting = K.newSting()
		for index = 1, K.STINGS - 1 do
			t.ok(not K.sting(sting, index * 0.2))
		end
		t.ok(K.sting(sting, K.STINGS * 0.2))
		K.turned(sting, 1)
		for index = 1, 12 do
			t.ok(not K.sting(sting, 1 + index * 0.2))
		end
		t.ok(K.sting(sting, 1 + K.TURNS_AGAIN) == false, "the row was broken")
		local slow = K.newSting()
		for index = 1, 12 do
			t.ok(not K.sting(slow, index * (K.STING_GAP + 0.1)))
		end
	end)
end
