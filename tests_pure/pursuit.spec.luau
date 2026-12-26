--!nocheck
-- The pursuit: how EON's helicopter gets bolder, loses you, overshoots and learns
-- (shared/HeliRules.luau), the boost that does not last (shared/CarRide.luau,
-- server/CarDamage.luau), and whole drives of both (support/pursuit.luau). The rest of the
-- helicopter is in helicopter.spec.luau.

local roblox = require("@lune/roblox")
local Pursuit = require("./support/pursuit")
local Strike = require("./support/strike")
local Track = require("./support/track")
local newRandom = require("./support/random")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local DT = 1 / 20
local FLAT = Vector3.new(1, 0, 1)
local Rules, Plan = Pursuit.Rules, Pursuit.Plan
local Ride = Pursuit.world.load("src/shared/CarRide")
local RoadAhead = Pursuit.world.load("src/shared/RoadAhead")

-- A car on an endless straight. `each(t, me)` changes how it goes.
local function chase(seed, speed, each, habit)
	local me = { key = "Car", at = Vector3.new(-600, 3, 700), vel = Vector3.new(speed, 0, 0), isCar = true, isHidden = false, isLoud = true, isBoosting = false }
	local heli = Rules.new(newRandom(seed), me.at, 1, habit, me.vel)
	heli.at = me.at + Vector3.new(60, 40, 0)
	local c = { heli = heli, me = me, time = 0, events = {}, count = {} }
	function c.run(seconds)
		for _ = 1, math.floor(seconds / DT + 0.5) do
			c.time += DT
			me.at += me.vel * DT
			if each then
				each(c.time, me, c)
			end
			for _, event in Rules.step(heli, DT, { preys = { me }, isAlone = true, isOver = false }) do
				table.insert(c.events, { at = c.time, kind = event.kind, event = event })
				c.count[event.kind] = (c.count[event.kind] or 0) + 1
			end
		end
	end
	function c.untilIt(kind, most)
		while not c.count[kind] and c.time < (most or 60) do
			c.run(DT)
		end
		return c.count[kind] ~= nil
	end
	return c
end

return function(t)
	-- THE BOOST --------------------------------------------------------------------------

	t.test("every jump is made on the gas alone: empty, knocked out or shot out", function()
		for name, jump in Plan.JUMPS do
			local gap = math.abs(jump.near.x - jump.far.x)
			for _, gas in { 0, Ride.RESERVE, Ride.GAS_FULL } do
				local car = Track.new(Track.jump(jump.tall, 24, gap), { z = Plan.RUN, gas = gas })
				local landed = nil
				car.drive(6, { go = true, boost = gas == Ride.GAS_FULL }, function()
					local at = car.cframe.Position
					if at.Z < -8 and car.motion.isGrounded then
						landed = -at.Z - 5
					end
					return landed ~= nil or at.Y < -3
				end)
				t.ok(landed and landed > gap + 10, `{name} with {gas}: down at {landed}, the trench is {gap}`)
				t.ok(landed < Plan.FLIGHT, `{name} with {gas}: {landed} is past the clear piece`)
			end
		end
	end)

	t.test("the tank: under three seconds of boost, a hop always left, and slow to come back", function()
		local car = Track.new(Track.flat, { speed = 110 })
		local lasted = 0
		car.drive(6, { go = true, boost = true }, function()
			lasted += if car.motion.isBoosting then 1 / 60 else 0
		end)
		t.ok(lasted > 2.2 and lasted < 3.6, `{lasted} seconds of it in six`)
		t.ok(car.motion.gas >= 12, "enough for a hop")
		car = Track.new(Track.flat, { speed = 110, gas = Ride.RESERVE })
		car.drive(4, { go = true })
		t.ok(car.motion.gas > 28 and car.motion.gas < 40, `four seconds later: {car.motion.gas}`)
		t.ok(Ride.CLOSE_GAS > (car.motion.gas - Ride.RESERVE) * 0.9, "a near miss is worth as much as that")
		local last = -1
		for gas = 0, 100 do
			local full = Ride.tank(gas)
			t.ok(full >= last and full <= Ride.TANKS and full % 1 == 0)
			last = full
		end
		t.eq(Ride.tank(Ride.RESERVE), 0)
		t.eq(Ride.tank(100), Ride.TANKS)
	end)

	t.test("shot from behind the boost is out until the car is mended, from ahead it is not", function()
		local s = Strike.setup(1, { isWide = true })
		local Damage, Hurt = s.world.load("src/server/CarDamage"), s.world.load("src/shared/CarHurt")
		local model = s.car.model
		local root = model.PrimaryPart
		local function from(z)
			return root.CFrame:PointToWorldSpace(Vector3.new(0, 0, z))
		end
		Damage.hit(30, from(-6))
		t.eq(model:GetAttribute("ThrustOut"), nil, "the hood")
		Damage.hit(12, from(6))
		t.eq(model:GetAttribute("ThrustOut"), nil, "once")
		Damage.hit(12, from(6))
		t.eq(model:GetAttribute("ThrustOut"), true)
		Damage.reset()
		t.eq(model:GetAttribute("ThrustOut"), nil)
		Damage.hit(100 - Hurt.OUT_BELOW + 1)
		t.eq(model:GetAttribute("ThrustOut"), true, "hardly any hull left")
		Damage.reset()
		Damage.jam(6)
		t.eq(model:GetAttribute("Jammed"), true)
		s.world.run(3)
		t.eq(model:GetAttribute("Jammed"), true)
		s.world.run(3.2)
		t.eq(model:GetAttribute("Jammed"), nil, "it comes back by itself")
	end)

	-- THE SHAPE OF IT --------------------------------------------------------------------

	t.test("in its light it gets bolder, all the more for somebody who dawdles, and shows it", function()
		local fast, slow = chase(3, 110), chase(3, 30)
		fast.run(12)
		slow.run(12)
		t.ok(slow.heli.heat > fast.heli.heat, `{slow.heli.heat} and {fast.heli.heat}`)
		t.ok(fast.heli.heat > 0.1)
		local poses = {}
		for _ = 1, 40 do
			fast.run(1)
			poses[fast.heli.pose] = true
		end
		t.ok(poses.Behind and poses.Ahead, "on the tail, and round in front")
		t.eq(Rules.stage(fast.heli), 3)
		t.ok(fast.heli.at.Y > 15, "never into the road")
	end)

	t.test("under a roof it loses you: once, its light goes elsewhere, and it is quiet for a moment", function()
		local c = chase(4, 90)
		c.run(16)
		t.ok(c.heli.heat > Rules.SLIP_FROM)
		c.me.isHidden = true
		c.run(Rules.SLIP_AFTER + 0.2)
		t.eq(c.count.Slipped, 1)
		t.eq(Rules.stage(c.heli), 0)
		c.me.isHidden = false
		local locks = c.count.Lock
		c.run(Rules.DEAF - 0.5)
		t.eq(c.count.Lock, locks, "nothing for that long, even in the open and loud")
		t.ok(((c.heli.spot - c.me.at) * FLAT).Magnitude > 60, "its light is not near")
		t.eq(c.count.Slipped, 1)
		-- Too short is only a roof.
		c = chase(4, 90)
		c.run(16)
		c.me.isHidden = true
		c.run(Rules.SLIP_AFTER - 0.3)
		c.me.isHidden = false
		c.run(1)
		t.eq(c.count.Slipped, nil)
	end)

	t.test("brake hard with it on your tail and it goes on over you", function()
		local c = chase(5, 115)
		c.run(14)
		local before = c.count.Overshot or 0
		c.me.vel = Vector3.new(20, 0, 0)
		c.run(0.3)
		t.eq(c.count.Overshot, before + 1)
		c.run(Rules.CARRIED - 0.4)
		t.ok((c.heli.at - c.me.at).X > 40, "past, and going on")
		t.ok((c.heli.spot - c.me.at).X > 30, "its light too")
	end)

	t.test("it learns: twice out of it the same way and the next burst lies there", function()
		t.eq(Rules.expects({}), nil)
		t.eq(Rules.expects({ Right = 1 }), nil)
		t.eq(Rules.expects({ Right = 2, Brake = 1 }), "Right")
		t.eq(Rules.expects({ Right = 2, Brake = 2 }), nil, "it cannot tell")
		local at, vel = Vector3.new(0, 3, 0), Vector3.new(100, 0, 0)
		t.eq(Rules.dodge(at, vel, Vector3.new(100, 3, 12), 1), "Right")
		t.eq(Rules.dodge(at, vel, Vector3.new(100, 3, -12), 1), "Left")
		t.eq(Rules.dodge(at, vel, Vector3.new(60, 3, 3), 1), "Brake")
		t.eq(Rules.dodge(at, vel, Vector3.new(140, 3, 0), 1), "Boost")
		t.eq(Rules.dodge(at, vel, Vector3.new(103, 3, 2), 1), nil)
		local from = Vector3.new(0, 34, 40)
		local plain = Rules.aim(from, at, vel, 0, newRandom(3))
		local learned = Rules.aim(from, at, vel, 0, newRandom(3), "Right")
		t.ok(learned[1].Z < 2 and learned[9].Z > 8, "it bends over to the right")
		t.ok(Rules.aim(from, at, vel, 0, newRandom(3), "Brake")[9].X < plain[9].X - 25)
		-- And over a chase: always right, always the same.
		local habit = {}
		local c = chase(6, 100, function(_, me, c)
			local isFire = c.heli.mode == "Fire" and c.heli.since > 0.3
			me.vel = Vector3.new(100, 0, if isFire then 22 else 0)
		end, habit)
		c.run(40)
		t.ok(habit.Right and habit.Right >= Rules.LEARNS, `{habit.Right}`)
		t.eq(c.count.Learned, 1, "it says so once")
	end)

	t.test("the dart: only after a boost, seen coming, and never twice without a burst in between", function()
		local calm = chase(7, 110)
		calm.run(60)
		t.eq(calm.count.Dart, nil, "nobody boosted")
		t.ok(calm.count.Burst >= 5)
		local c = chase(7, 110, function(_, me)
			me.isBoosting = true
		end)
		c.run(90)
		t.ok(c.count.Dart >= 2 and c.count.Jam == c.count.Dart, `{c.count.Dart}`)
		local last, seen, dartAt = nil, nil, nil
		for _, item in c.events do
			if item.kind == "Lock" then
				seen = item.at
			elseif item.kind == "Dart" then
				t.ok(last ~= "Dart", "twice")
				t.ok(item.at - seen >= Rules.PULSE_FROM + Rules.PULSE_TELL_ALONE - DT * 2, `{item.at - seen} seconds of light`)
				t.ok(not dartAt or item.at - dartAt >= Rules.PULSE_AGAIN)
				last, dartAt = "Dart", item.at
			elseif item.kind == "Jam" then
				t.ok(item.at - dartAt >= Rules.DART_FLIES - DT * 1.5)
				t.eq(#item.event.hits, 1, "straight on it hits")
			elseif item.kind == "Burst" then
				last = "Burst"
			end
		end
		t.ok(Rules.JAM_SECONDS < Rules.PULSE_AGAIN / 2)
		-- A hard stop, or a swerve, once it is on its way.
		c = chase(7, 110, function(_, me, c)
			me.isBoosting = true
			if c.heli.dart then
				me.vel = Vector3.new(math.max(10, me.vel.X - 165 * DT), 0, 0)
			end
		end)
		t.ok(c.untilIt("Jam"))
		t.eq(#c.events[#c.events].event.hits, 0)
	end)

	t.test("it knows the road, and reckons with the bends", function()
		-- Up the mill lane, and round to the west.
		local list = RoadAhead.reckon(Vector3.new(-262, 3, 130), Vector3.new(0, 0, 90), 0, { 0.3, 0.8, 1.6 })
		t.ok(list and #list == 3)
		t.ok(math.abs(list[1].X + 262) < 2 and list[1].Z > 150)
		t.ok(list[3].X < -290 and math.abs(list[3].Z - 214) < 14, tostring(list[3]))
		for _, name in { "FUEL", "GUIDANCE", "KEYS" } do
			for way = 1, 2 do
				local path = Plan.smooth(Plan.ROUTES[name][way], 48, 4)
				for index = 20, #path - 40, 9 do
					local a, b = path[index], path[index + 1]
					local vel = Vector3.new(b.x - a.x, 0, b.z - a.z).Unit * 80
					local there = RoadAhead.reckon(Vector3.new(a.x, 3, a.z), vel, 0, { 0.25, 1.3 })
					for _, at in there or {} do
						-- Where a road ends at a T, there is no telling which way they go.
						local isT = name == "KEYS" and way == 2 and math.abs(a.x) < 40
						t.ok(at.X == at.X and isT or Plan.toRoad(at.X, at.Z) < 9, `{name}{way} at {a.x}, {a.z}: {at}`)
					end
				end
			end
		end
		t.eq(RoadAhead.reckon(Vector3.new(-262, 3, 130), Vector3.new(80, 0, 0), 0, { 1 }), nil, "across it")
		t.eq(RoadAhead.reckon(Vector3.new(-262, 3, 130), Vector3.zero, 0, { 1 }), nil)
	end)

	-- ON A SCREEN ------------------------------------------------------------------------

	t.test("the car shows its tank on its nozzles, and posts, the dart and the escape are heard", function()
		local w = Pretend.new(".")
		w.services.Players.LocalPlayer = w.addPlayer("Me", 1)
		local space = w.services.Workspace
		space.CurrentCamera = { CFrame = CFrame.new(0, 5, 20) }
		local heard, held, said = {}, {}, 0
		w.stubs["src/client/Cinema"] = { shake = function() end }
		w.stubs["src/client/EonVoice"] = { say = function() said += 1 end }
		w.stubs["src/client/Foley"] = { at = function(name) heard[name] = (heard[name] or 0) + 1 return true end }
		w.stubs["src/client/Mix"] = { bus = function() return w.new("AudioFader", "World") end, hold = function(kind) held[kind] = true end }
		w.stubs["src/client/Loads"] = { set = function() end }
		w.stubs["src/client/SoundSwap"] = { asset = function() return "" end }
		local model = w.new("Model", "Car")
		local root = w.new("Part", "Chassis")
		root.Size = Vector3.new(6.6, 0.8, 13)
		root.CFrame = CFrame.new(0, 2, 0)
		root.Parent = model
		model.PrimaryPart = root
		local nozzle, under = w.new("Part", "Thruster"), w.new("Part", "Thruster")
		nozzle.CFrame = CFrame.new(1.6, 2, 7) * CFrame.Angles(0, -math.pi / 2, 0)
		under.CFrame = CFrame.new(1.6, 1, 2) * CFrame.Angles(0, 0, -math.pi / 2)
		under.Transparency = 1
		nozzle.Parent, under.Parent = model, model
		model:SetAttribute("DriverId", 1)
		model:SetAttribute("Tank", 4)
		model.Parent = space
		w.tag(model, "ThrusterCar")
		local post = w.new("Part", "LampPost")
		post.CFrame = CFrame.new(8, 7, -40)
		post.Size = Vector3.new(0.6, 14, 0.6)
		post.Parent = space
		w.services.CollectionService.GetTagged = function(_, tag)
			return if tag == "ThrusterCar" then { model } else {}
		end
		space.GetPartBoundsInBox = function() return { post } end
		w.load("src/client/ChaseFx").start()
		w.run(0.2)
		local full = nozzle.Transparency
		t.ok(full < 0.4, `{full}`)
		t.eq(under.Transparency, 1, "only the ones behind")
		model:SetAttribute("Tank", 0)
		w.run(0.1)
		t.ok(nozzle.Transparency > full + 0.3, `nearly out: {nozzle.Transparency}, {full}`)
		model:SetAttribute("Jammed", true)
		w.run(0.1)
		t.eq(heard.BoostDies, 1)
		model:SetAttribute("Jammed", nil)
		w.run(0.1)
		t.eq(heard.BoostBack, 1)
		model:SetAttribute("ThrustOut", true)
		w.run(0.1)
		t.eq(heard.BoostDies, 2)
		t.ok(root.ThrustSmoke.ThrustSmoke.Enabled, "smoke")
		root.AssemblyLinearVelocity = Vector3.new(0, 0, -120)
		w.run(0.1)
		t.eq(heard.PassBy, nil, "it is still ahead")
		root.CFrame = CFrame.new(0, 2, -44)
		w.run(0.1)
		t.eq(heard.PassBy, 1)
		w.run(1)
		t.eq(heard.PassBy, 1, "once")
		local hull = w.new("Model", "HeliHull")
		hull.Parent = space
		w.tag(hull, "Helicopter")
		w.run(0.1)
		hull:SetAttribute("Slips", 1)
		hull:SetAttribute("Learned", "Right")
		t.ok(held.Slip, "quiet")
		t.ok(said <= 1, "one thing at a time")
	end)

	t.test("in Studio HuntChase brings it with no strike on, one after the other", function()
		local s = Strike.setup(1, { isWide = true })
		s.world.isStudio = true
		local space = s.world.services.Workspace
		s.round.HeliFire.FireAllClients = function() end
		local chassis = s.car.model.PrimaryPart
		s.sit(s.players[1])
		chassis.CFrame = CFrame.new(-250, 3, 73)
		chassis.AssemblyLinearVelocity = Vector3.new(-80, 0, 0)
		s.world.run(3)
		t.eq(space.Sorties:FindFirstChild("Helicopter"), nil)
		space:SetAttribute("HuntChase", true)
		s.world.run(3)
		t.ok(space.Sorties:FindFirstChild("Helicopter"), "there it is")
		s.world.run(6)
		t.ok(space.Sorties.Helicopter.HeliHull:GetAttribute("Stage") >= 1, "and bold")
	end)

	-- WHOLE DRIVES -----------------------------------------------------------------------

	t.test("full throttle no longer gets away: out and home it is met one to three times, and it is survived", function()
		local attacks, trips, worst = 0, 0, 0
		for _, name in { "FUEL", "GUIDANCE", "KEYS" } do
			for seed = 1, 4 do
				local points = Plan.ROUTES[name][2]
				local own, hurt = 0, 0
				for _, isHome in { false, true } do
					local run = Pursuit.drive({ seed = seed * 7, points = if isHome then Pursuit.back(points) else points, driver = "Throttle", isHome = isHome })
					t.ok(run.finished, `{name} {seed}`)
					own += run.bursts + run.darts
					hurt += run.hurt
				end
				t.ok(own >= 1 and own <= 4, `{name} {seed}: {own}`)
				attacks += own
				trips += 1
				worst = math.max(worst, hurt)
			end
		end
		t.ok(attacks / trips >= 1 and attacks / trips <= 3.5, `{attacks / trips} a trip`)
		t.ok(worst < 60, `{worst} off the car at worst`)
	end)
end
