--!nocheck
-- The three missions of the hunting day: their rules (src/shared/Hideouts.luau), and
-- each of them played on the strike server (Sneak, HoldOut and Convoy.luau).

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Strike = require("./support/strike")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local BULLET = Strike.BULLET

local world = Pretend.new(".")
world.services.Workspace:SetAttribute("WideMap", true)
local Hideouts = world.load("src/shared/Hideouts")
local MapPlan = world.load("src/shared/MapPlan")
local NestRules = world.load("src/shared/NestRules")

local function always()
	return true
end

-- At the place, with a mission on, `crew` in the car at `at`.
local function there(part, crew, at, options)
	local s = Strike.setup(crew, { isWide = true })
	for name, value in options or {} do
		s[name] = value
	end
	s.hunt(part, Hideouts.KINDS[part])
	s.world.run(0.5)
	for index = 1, math.min(crew or 1, 2) do
		s.sit(s.players[index])
	end
	s.drive(if part == "KEYS" then Vector3.new(80, 3, 73) else Vector3.new(-90, 3, 73))
	s.drive(at)
	s.root = s.car.model.PrimaryPart
	function s.mission()
		return s.data().mission
	end
	function s.find(name)
		return s.world.services.Workspace.Sorties:FindFirstChild(name, true)
	end
	return s
end

-- A shot that is heard, whatever it hits.
local function bang(s, player)
	s.fired[player or s.players[1]] = s.world.clock
end

return function(t)
	-- SNEAK, THE RULES ---------------------------------------------------------------

	t.test("sneak: in the light for a second and a half is enough, less is not", function()
		local watch = Hideouts.newWatch()
		local seen, alarmAt = 0, nil
		for step = 1, 40 do
			local event = Hideouts.stepWatch(watch, 0.1, { watch.lamps[1].spot }, always)
			seen += if event == "Seen" then 1 else 0
			if event == "Alarm" then
				alarmAt = step * 0.1
				break
			end
		end
		t.eq(seen, 1, "it is said once")
		t.ok(alarmAt and alarmAt > 1.3 and alarmAt < 1.8, `after {alarmAt} seconds`)
	end)

	t.test("sneak: it forgets, but not what it has lost", function()
		local watch = Hideouts.newWatch()
		t.ok(not Hideouts.noise(watch, 0.6))
		for _ = 1, 150 do
			Hideouts.stepWatch(watch, 0.1, {}, always)
		end
		t.eq(watch.alert, 0)
		Hideouts.noise(watch, 0.25, 0.3)
		for _ = 1, 150 do
			Hideouts.stepWatch(watch, 0.1, {}, always)
		end
		t.eq(watch.alert, 0.3)
		-- Three shots, one after the other, are too many.
		watch = Hideouts.newWatch()
		t.ok(not Hideouts.noise(watch, Hideouts.SNEAK.SHOT))
		t.ok(not Hideouts.noise(watch, Hideouts.SNEAK.SHOT))
		t.ok(Hideouts.noise(watch, Hideouts.SNEAK.SHOT))
	end)

	t.test("sneak: a light that follows can be outrun, and gives up", function()
		local watch = Hideouts.newWatch()
		local lamp = watch.lamps[1]
		local at = lamp.spot
		for _ = 1, 12 do
			at += Vector3.new(24 * 0.1, 0, 0)
			Hideouts.stepWatch(watch, 0.1, { at }, always)
		end
		t.ok(not watch.isAlarm)
		t.ok(not Hideouts.isLit(lamp, at), "out of it in little more than a second")
		for _ = 1, 25 do
			Hideouts.stepWatch(watch, 0.1, {}, always)
		end
		t.ok(not lamp.isWatching)
		for _ = 1, 100 do
			Hideouts.stepWatch(watch, 0.1, {}, always)
		end
		local least = math.huge
		for _, p in lamp.round do
			least = math.min(least, (p - lamp.spot).Magnitude)
		end
		t.ok(least < 40, "back on its round")
	end)

	t.test("sneak: nobody behind a wall is seen, and a quiet drive is not heard", function()
		local watch = Hideouts.newWatch()
		for _ = 1, 60 do
			Hideouts.stepWatch(watch, 0.1, { watch.lamps[2].spot }, function()
				return false
			end)
		end
		t.eq(watch.alert, 0)
		t.eq(Hideouts.carNoise(45), 0)
		-- A landing at top speed and the brakes, by docs/DRIVING.md: about 0.7 seconds.
		local loud = 0
		for step = 0, 6 do
			loud += Hideouts.carNoise(120 - step * 17) * 0.1
		end
		t.ok(loud > 0.1 and loud < 0.5, `{loud}`)
		t.ok(Hideouts.carNoise(120) * 3 > 1, "but three seconds of it is an alarm")
	end)

	t.test("sneak: there is always a way in, from the road and from behind", function()
		-- The best there is: anywhere at any time, as fast as somebody runs, never lit.
		local place = MapPlan.PLACES.GUIDANCE
		local frame = NestRules.frame(place)
		local Sim = require("../tools/hideout_players")
		local GRID, STEP = 3, 0.15
		for name, way in Sim.WAYS do
			for _, late in { 0, 6, 13 } do
				local watch = Hideouts.newWatch(2)
				for _ = 1, late / STEP do
					Hideouts.stepWatch(watch, STEP, {}, always)
				end
				local goal = frame * Vector3.new(0, 0, -5)
				local here = { [`{math.round(way.start.X / GRID)},{math.round(way.start.Z / GRID)}`] = true }
				local took = nil
				for step = 1, 300 do
					Hideouts.stepWatch(watch, STEP, {}, always)
					local nextOnes = {}
					for key in here do
						local parts = string.split(key, ",")
						local x, z = tonumber(parts[1]), tonumber(parts[2])
						for dx = -1, 1 do
							for dz = -1, 1 do
								local text = `{x + dx},{z + dz}`
								if nextOnes[text] == nil then
									local at = Vector3.new((x + dx) * GRID, 3, (z + dz) * GRID)
									local isLit = math.abs(at.X + 500) > 70 or at.Z < 320 or at.Z > 455
									for _, lamp in watch.lamps do
										isLit = isLit or (Hideouts.isLit(lamp, at) and Sim.clear(lamp.from, at))
									end
									nextOnes[text] = not isLit
								end
							end
						end
					end
					here = {}
					for key, isFree in nextOnes do
						here[key] = if isFree then true else nil
					end
					if here[`{math.round(goal.X / GRID)},{math.round(goal.Z / GRID)}`] then
						took = step * STEP
						break
					end
				end
				t.ok(took and took < 16, `{name}, {late} s in: {took}`)
			end
		end
	end)

	t.test("sneak: every light goes over ground, and none stays on the plugs", function()
		local watch = Hideouts.newWatch()
		local front = NestRules.frame(MapPlan.PLACES.GUIDANCE) * Vector3.new(0, 0, -5)
		local dark, longest = 0, 0
		for _ = 1, 2000 do
			Hideouts.stepWatch(watch, 0.1, {}, always)
			local isLit = false
			for _, lamp in watch.lamps do
				isLit = isLit or Hideouts.isLit(lamp, front)
				t.ok(not MapPlan.isWater(lamp.spot.X, lamp.spot.Z))
			end
			dark = if isLit then 0 else dark + 0.1
			longest = math.max(longest, dark)
		end
		t.ok(longest > 5 and longest < 40, `dark for {longest} s at most`)
	end)

	-- SNEAK, ON THE SERVER -------------------------------------------------------------

	t.test("the station: a quiet way in, all plugs, and nobody wakes", function()
		local s = there("GUIDANCE", 1, Vector3.new(-540, 3, 452), { allowed = 3, guards = 3 })
		t.eq(s.mission().kind, "Sneak")
		s.world.run(1)
		t.eq(s.data().guards, 3)
		t.eq(next(s.targets) ~= nil, true, "the lamps can be shot")
		s.leaveCar(s.players[1])
		-- Whatever the lights do, a wall is in between.
		s.world.services.Workspace.Raycast = function()
			return { Position = Vector3.zero }
		end
		for _, plug in { "STRIKE", "COMMS", "RADAR" } do
			t.ok(s.pull(plug), plug)
			s.world.run(6)
			t.eq(s.data().guards, 3, "no more of them")
		end
		t.eq(s.mission().step, "Dark")
		t.eq(s.health(s.players[1]), 100)
		t.ok(s.take())
		s.world.run(2)
		for _, drone in s.drones do
			t.eq(drone.model:GetAttribute("Asleep"), true)
		end
		s.loadCar()
		s.sit(s.players[1])
		s.drive(Vector3.new(-600, 3, 330))
		s.world.run(5)
		t.eq(s.data().drones, 0, "a head start")
		s.world.run(6)
		t.ok(s.data().drones > 0)
		s.drive(Vector3.new(0, 3, 50))
		s.world.run(1)
		t.eq(s.logged(), "leave, pull STRIKE, pull COMMS, pull RADAR, home")
	end)

	t.test("the station: seen, and it is a fight with one more of them", function()
		local s = there("GUIDANCE", 1, Vector3.new(-489, 3, 330), { allowed = 1, guards = 2 })
		s.leaveCar(s.players[1])
		s.walls = {}
		local lamp = s.find("SearchLamp")
		for _ = 1, 60 do
			s.at(s.players[1], lamp:GetAttribute("Spot") + Vector3.new(0, 3, 0))
			s.world.run(0.05)
			if s.mission().step == "Alarm" then
				break
			end
		end
		t.eq(s.mission().step, "Alarm")
		t.eq(lamp:GetAttribute("Look"), "Alarm")
		s.world.run(2)
		t.eq(s.data().guards, 3)
		t.ok(not s.pull("STRIKE"), "not under their eyes")
		s.shootAll()
		t.ok(s.pull("STRIKE"))
		t.ok(s.take())
		t.eq(lamp:GetAttribute("Look"), "Off")
	end)

	local function onFoot(s)
		local many = 0
		for model in s.targets do
			if model.Name == "Walker" and model.Parent and model.Parent.Name ~= "RoadWalkers" then
				many += 1
			end
		end
		return many
	end

	t.test("the station: once it knows, one comes on foot, but not alone on the first day", function()
		for level, wanted in { [0] = 0, [1] = 1 } do
			local s = there("GUIDANCE", 1, Vector3.new(-600, 3, 330), { allowed = 1, guards = 1, level = level })
			s.root.AssemblyLinearVelocity = Vector3.new(120, 0, 0)
			s.world.run(4)
			s.root.AssemblyLinearVelocity = Vector3.zero
			t.eq(s.mission().step, "Alarm")
			t.eq(onFoot(s), 0)
			s.leaveCar(s.players[1])
			s.at(s.players[1], s.nest().Lines.CFrame * CFrame.new(0, 3, -14))
			for _ = 1, 8 do
				s.players[1].Character.Humanoid.Health = 100
				s.world.run(1)
			end
			t.eq(onFoot(s), wanted, `level {level}`)
			if wanted == 1 then
				for model, onHit in table.clone(s.targets) do
					if model.Name ~= "Walker" then
						for _ = 1, 14 do
							onHit(s.players[1], BULLET)
						end
					end
				end
				t.ok(not s.pull("STRIKE"), "not while it stands")
			end
			s.shootAll()
			t.ok(s.pull("STRIKE"))
			s.world.run(12)
			t.eq(onFoot(s), 0, "one, and that was it")
		end
	end)

	t.test("the station: shots are heard, a lamp can be put out, three are too many", function()
		local s = there("GUIDANCE", 1, Vector3.new(-540, 3, 452), { guards = 1 })
		s.leaveCar(s.players[1])
		s.world.services.Workspace.Raycast = function()
			return { Position = Vector3.zero }
		end
		s.world.run(0.2)
		local lamps = {}
		for model in s.targets do
			table.insert(lamps, model)
		end
		t.eq(#lamps, 3)
		bang(s)
		s.world.run(0.1)
		bang(s)
		s.targets[lamps[1]](s.players[1], BULLET)
		s.world.run(0.1)
		t.eq(lamps[1]:GetAttribute("Look"), "Off")
		t.eq(s.targets[lamps[1]], nil)
		t.eq(s.mission().step, "Dark")
		s.world.run(20)
		bang(s)
		s.targets[lamps[2]](s.players[1], BULLET)
		s.world.run(0.1)
		t.eq(s.mission().step, "Dark")
		bang(s)
		s.world.run(0.1)
		t.eq(s.mission().step, "Alarm")
	end)

	t.test("the station: a car at full speed wakes it, a slow one does not", function()
		for speed, step in { [40] = "Dark", [120] = "Alarm" } do
			local s = there("GUIDANCE", 1, Vector3.new(-600, 3, 330))
			local floor = s.world.new("Part", "Floor")
			floor.Size = Vector3.new(4, 1, 4)
			s.world.services.Workspace.Raycast = function()
				return { Position = Vector3.zero, Instance = floor }
			end
			s.root.AssemblyLinearVelocity = Vector3.new(speed, 0, 0)
			s.world.run(4)
			t.eq(s.mission().step, step, `{speed}`)
		end
	end)

	t.test("the station: back with nothing, and it sleeps again", function()
		local s = there("GUIDANCE", 1, Vector3.new(-489, 3, 330), { guards = 2 })
		s.root.AssemblyLinearVelocity = Vector3.new(120, 0, 0)
		s.world.run(4)
		t.eq(s.mission().step, "Alarm")
		s.root.AssemblyLinearVelocity = Vector3.zero
		s.drive(Vector3.new(0, 3, 50))
		s.world.run(4)
		t.eq(s.logged(), "leave, home")
		t.eq(s.mission().step, "Dark")
		t.eq(s.find("SearchLamp"):GetAttribute("Look"), "Off")
		t.eq(next(s.targets), nil)
	end)

	t.test("the station: the machine shouts, and nobody comes until it has been heard too often", function()
		local watch = Hideouts.newWatch(0)
		t.ok(not Hideouts.noise(watch, Hideouts.SNEAK.CALL, Hideouts.SNEAK.CALL_STAYS))
		t.ok(not Hideouts.noise(watch, Hideouts.SNEAK.CALL, Hideouts.SNEAK.CALL_STAYS))
		t.ok(Hideouts.noise(watch, Hideouts.SNEAK.CALL, Hideouts.SNEAK.CALL_STAYS), "the third in a row")
	end)

	-- HOLD, THE RULES --------------------------------------------------------------------

	t.test("hold: it takes its time for each plug, and stands still with nobody there", function()
		local RULES = Hideouts.HOLD
		local hold = Hideouts.newHold(2)
		local now = { inside = 1, up = 0, jams = 0, pulled = 0, guards = 2, crew = 1 }
		for _ = 1, 100 do
			t.eq(#Hideouts.stepHold(hold, 0.1, now), 0, "not before the breaker")
		end
		Hideouts.throwBreaker(hold)
		local opens, waves = {}, 0
		local clock = 0
		local function run(seconds)
			for _ = 1, math.round(seconds / 0.1) do
				clock += 0.1
				for _, event in Hideouts.stepHold(hold, 0.1, now) do
					if event.kind == "Open" then
						table.insert(opens, clock)
					else
						waves += 1
					end
				end
			end
		end
		run(10)
		local before = hold.done
		now.inside = 0
		run(5)
		t.ok(hold.done < before, "it slips")
		now.inside, now.jams = 1, 1
		local jammed = hold.done
		run(5)
		t.eq(hold.done, jammed, "one on the breaker, and nothing moves")
		now.jams = 0
		run(60)
		t.eq(#opens, 2)
		t.ok(opens[1] > RULES.STEP + 9 and opens[1] < RULES.STEP + 14, `{opens[1]}`)
		t.ok(math.abs(opens[2] - opens[1] - RULES.STEP) < 0.3)
		t.ok(Hideouts.isHeld(hold))
		local count = waves
		run(30)
		t.eq(waves, count, "and then no more of them")
		t.ok(waves >= 3, `{waves} waves`)
	end)

	t.test("hold: everything waits while the machine fights for a plug", function()
		local hold = Hideouts.newHold(2)
		Hideouts.throwBreaker(hold)
		local now = { inside = 1, up = 0, jams = 0, pulled = 0, guards = 2, crew = 1, isBusy = true }
		for _ = 1, 300 do
			t.eq(#Hideouts.stepHold(hold, 0.1, now), 0)
		end
		t.eq(hold.done, 0)
		now.isBusy = false
		local count = 0
		for _ = 1, 30 do
			count += #Hideouts.stepHold(hold, 0.1, now)
		end
		t.ok(count >= 1)
	end)

	t.test("hold: waves grow, with the day and with the crew, up to an end", function()
		t.eq(Hideouts.waveSize(1, 2, 1), 1)
		for index = 1, 12 do
			t.ok(Hideouts.waveSize(index, 6, 1) <= 3)
			t.ok(Hideouts.waveSize(index, 6, 4) <= 5)
			t.ok(Hideouts.waveSize(index, 4, 3) >= Hideouts.waveSize(index, 2, 3))
		end
		t.ok(Hideouts.waveSize(7, 2, 1) > Hideouts.waveSize(1, 2, 1))
	end)

	-- HOLD, ON THE SERVER ------------------------------------------------------------------

	local function atPlant(crew, options)
		local s = there("KEYS", crew, Vector3.new(430, 3, 60), options)
		for index = 1, math.min(crew or 1, 2) do
			s.leaveCar(s.players[index])
		end
		s.inYard = s.frame * CFrame.new(0, 3, -14)
		s.at(s.players[1], s.inYard)
		s.world.run(0.2)
		function s.throw()
			local box = s.find("BreakerBox")
			s.at(s.players[1], s.frame * CFrame.new(11, 3, -13))
			box.ProximityPrompt.Triggered:Fire(s.players[1])
			s.world.run(0.2)
		end
		-- Stays, and shoots whatever comes at once.
		function s.stand(seconds)
			for _ = 1, seconds do
				s.players[1].Character.Humanoid.Health = 100
				s.world.run(1)
				s.shootAll()
			end
		end
		return s
	end

	t.test("the plant: shut until the breaker is thrown", function()
		local s = atPlant(1, { allowed = 2, guards = 2 })
		t.eq(s.mission().kind, "Hold")
		t.eq(s.mission().step, "Shut")
		t.eq(s.data().guards, 0)
		t.ok(not s.pull("STRIKE"))
		t.eq(s.find("Screen").CanCollide, true)
		s.world.run(20)
		t.eq(s.data().guards, 0, "it waits for them")
		s.throw()
		t.eq(s.mission().step, "Hold")
		s.world.run(2)
		t.ok(s.data().guards >= 1)
	end)

	t.test("the plant: hold, pull one, hold again, pull the other", function()
		local s = atPlant(1, { allowed = 2, guards = 2 })
		s.throw()
		s.stand(16)
		t.ok(not s.pull("STRIKE"), "not yet")
		s.at(s.players[1], s.inYard)
		s.stand(4)
		t.eq(s.find("Screen").CanCollide, false)
		t.eq(s.mission().step, "Open")
		t.ok(s.pull("RADAR"))
		s.world.run(2)
		t.eq(s.find("Screen").CanCollide, true, "up again")
		t.ok(not s.pull("STRIKE"))
		s.at(s.players[1], s.inYard)
		s.stand(20)
		t.ok(s.pull("STRIKE"))
		s.world.run(5)
		t.eq(s.data().guards, 0, "held: nothing more comes")
		t.ok(s.take())
		t.eq(s.logged(), "leave, pull RADAR, pull STRIKE")
	end)

	t.test("the plant: with one plug out they may go, or hold on", function()
		local s = atPlant(1, { allowed = 3, guards = 2 })
		s.throw()
		s.stand(20)
		t.ok(s.pull("COMMS"))
		s.shootAll()
		s.world.run(0.1)
		t.ok(s.take(), "enough")
		s.world.run(30)
		t.eq(s.data().guards, 0, "and the waves are over")
	end)

	t.test("the plant: one of them sits on the breaker, and until it is shot nothing moves", function()
		local s = atPlant(1, { allowed = 1, guards = 1 })
		s.throw()
		s.at(s.players[1], s.inYard)
		local jammedAt = nil
		for _ = 1, 40 do
			s.players[1].Character.Humanoid.Health = 100
			s.world.run(0.5)
			for model, onHit in table.clone(s.targets) do
				if model:GetAttribute("Weak") == nil and model.Parent and model:GetAttribute("Hits") == nil and s.mission().step ~= "Jammed" then
					for _ = 1, 14 do
						onHit(s.players[1], BULLET)
					end
				end
			end
			if s.mission().step == "Jammed" then
				jammedAt = s.mission().n
				break
			end
		end
		if not jammedAt then
			return -- shot on its way there: that is allowed too
		end
		s.world.run(3)
		t.eq(s.mission().n, jammedAt)
		s.shootAll()
		s.world.run(2)
		t.ok(s.mission().n < jammedAt)
	end)

	t.test("the plant: from the third wave on one comes on foot, hits, and no plug comes out while it stands", function()
		local s = atPlant(1, { allowed = 2, guards = 1 })
		s.throw()
		s.at(s.players[1], s.inYard)
		local function walkers()
			local list = {}
			for model in s.targets do
				if model.Parent and model.Name == "Walker" then
					table.insert(list, model)
				end
			end
			return list
		end
		local swungAt, blow = nil, 0
		for _ = 1, 600 do
			local human = s.players[1].Character.Humanoid
			human.Health = 100
			s.world.run(0.1)
			for _, model in walkers() do
				t.eq(model:GetAttribute("Aim"), nil, "it has no gun")
				if model:GetAttribute("Swing") > 0 then
					swungAt = swungAt or s.world.clock
				end
			end
			blow = math.max(blow, 100 - human.Health)
			-- The ones that fly, not this one.
			for model, onHit in table.clone(s.targets) do
				if model.Name == "Drone" and model.Parent then
					for _ = 1, 14 do
						onHit(s.players[1], BULLET)
					end
				end
			end
			if swungAt and s.world.clock - swungAt > 1.5 then
				break
			end
		end
		t.ok(swungAt, "it never got there")
		t.ok(blow >= 22, "and it missed")
		t.eq(#walkers(), 1, "one at a time, alone")
		t.ok(not s.pull("STRIKE"))
		s.shootAll()
		s.world.run(0.2)
		t.eq(#walkers(), 0)
	end)

	-- One of them out in the yard, and somebody on foot at `at` from the middle.
	local function onYard(at, count)
		local s = atPlant(1, { allowed = 1, guards = 1 })
		local Raid, Rules = s.world.load("src/server/Raid"), s.world.load("src/shared/RaidRules")
		s.walls = {}
		local pack = Raid.pack(s.world.new("Folder", "Yard"), Vector3.zero, 60)
		for index = 1, count or 1 do
			pack.send(Vector3.new(30 + index, 0, 0), 1)
		end
		s.at(s.players[1], CFrame.new(at))
		local crowd = { { player = s.players[1], root = s.players[1].Character.HumanoidRootPart } }
		local function run(seconds, each)
			for _ = 1, seconds * 10 do
				s.world.clock += 0.1
				pack.step(0.1, crowd)
				if each then
					each()
				end
			end
		end
		return s, pack, run, Rules, crowd
	end
	local function wall(s, at, size)
		local p = s.world.new("Part", "Wall")
		p.Size, p.CFrame = size, CFrame.new(at)
		p.Parent = s.world.services.Workspace
		table.insert(s.walls, p)
	end

	t.test("one on foot that nobody can see gives up, so the plugs are not shut for good", function()
		local s, pack, run, Rules, crowd = onYard(Vector3.new(0, 3, 0))
		-- Shut in on every side.
		for _, side in { -1, 1 } do
			wall(s, Vector3.new(31 + side * 2.5, 6, 0), Vector3.new(1, 12, 6))
			wall(s, Vector3.new(31, 6, side * 2.5), Vector3.new(6, 12, 1))
		end
		run(Rules.HUNT_LOST - 1)
		t.eq(pack.count(), 1)
		-- All in the car: it waits.
		local one = table.remove(crowd)
		run(30)
		t.eq(pack.count(), 1)
		table.insert(crowd, one)
		run(2)
		t.eq(pack.count(), 0)
	end)

	t.test("one on foot that can be seen never gives up", function()
		-- Up on something, where it cannot come.
		local _, pack, run = onYard(Vector3.new(0, 14, 0))
		run(60)
		t.eq(pack.count(), 1)
	end)

	t.test("one on foot goes round a wall and does not hit through it", function()
		local s, pack, run = onYard(Vector3.new(0, 3, 0))
		wall(s, Vector3.new(3, 6, 0), Vector3.new(1, 12, 10))
		local human = s.players[1].Character.Humanoid
		run(12, function()
			local walker = pack.list[1]
			if human.Health < 100 then
				return
			end
			t.ok(walker.swings == 0 or math.abs(walker.at.Z) > 5 or walker.at.X < 2.5, `it swings at the wall from {walker.at}`)
		end)
		t.ok(human.Health < 100, "it never came round")
	end)

	t.test("three on foot after one do not walk into one another", function()
		local s, pack, run, Rules = onYard(Vector3.new(0, 3, 0), 3)
		for index, walker in pack.list do
			walker.at = Vector3.new(30, 0, index * 6 - 12)
		end
		run(8, function()
			s.players[1].Character.Humanoid.Health = 100
			for index, one in pack.list do
				for other = index + 1, #pack.list do
					local gap = (one.at - pack.list[other].at).Magnitude
					t.ok(gap > Rules.APART - 2, `{gap}`)
				end
			end
		end)
	end)

	t.test("the plant: down in the yard, and it is shut again for the next try", function()
		local s = atPlant(1, { allowed = 1, guards = 2 })
		s.throw()
		s.world.run(6)
		s.die(s.players[1])
		s.world.run(4)
		t.eq(s.logged(), "leave, home")
		t.eq(s.mission().step, "Shut")
		t.eq(s.flying(), 0)
	end)

	-- CONVOY, THE RULES ----------------------------------------------------------------------

	t.test("convoy: the loop is one road, and the two stands are on it, off the jump", function()
		t.ok(Hideouts.LOOP > 560 and Hideouts.LOOP < 720, `{Hideouts.LOOP}`)
		local convoy = Hideouts.newConvoy(1)
		for along = 0, Hideouts.LOOP * 1.5, 3 do
			local a, b = Hideouts.onRoad(convoy, along), Hideouts.onRoad(convoy, along + 1)
			t.ok((a.Position - b.Position).Magnitude < 1.3, `a jump at {along}`)
			t.ok(a.RightVector:Dot((b.Position - a.Position).Unit) > 0.98, "it drives to its own x")
			t.ok(MapPlan.toRoad(a.X, a.Z) < 9, `off the road at {a.Position}`)
		end
		t.eq(#Hideouts.STANDS, 2)
		for _, stand in Hideouts.STANDS do
			local at = Hideouts.onRoad(convoy, stand.along)
			local place = NestRules.frame(stand.place)
			t.ok((at.Position - place.Position).Magnitude < 0.6, `{stand.name}: {at.Position}`)
			t.ok(at.LookVector:Dot(place.LookVector) > 0.999, `{stand.name} looks the wrong way`)
			for _, r in MapPlan.runways() do
				t.ok(place.X < r.x0 or place.X > r.x1 or place.Z + 30 < r.z0 or place.Z - 30 > r.z1, `{stand.name} is in the way of the jump`)
			end
		end
	end)

	t.test("convoy: it waits, runs, and is gone when nobody stops it", function()
		local convoy = Hideouts.newConvoy(1)
		for _ = 1, 100 do
			t.eq(Hideouts.stepConvoy(convoy, 0.1), nil)
		end
		t.eq(convoy.speed, 0)
		Hideouts.hear(convoy)
		local events, clock = {}, 0
		while convoy.stage ~= "Gone" and clock < 200 do
			clock += 0.05
			local event = Hideouts.stepConvoy(convoy, 0.05)
			if event then
				table.insert(events, `{event}`)
			end
			t.ok(convoy.speed <= 50)
		end
		t.eq(table.concat(events, " "), "Rolls Warns Gone")
		t.ok(clock > convoy.stays and clock < convoy.stays + 24, `{clock}`)
		local out = Hideouts.onRoad(convoy, convoy.along)
		t.ok(out.X < -640 and math.abs(out.Z - 73) < 2, `{out.Position}`)
	end)

	t.test("convoy: each wheel slows it, and wherever it breaks it stops at a stand", function()
		for crew, wheels in { [1] = 3, [2] = 4 } do
			t.eq(Hideouts.newConvoy(crew).wheels, wheels - 1, "one fewer on the first day")
			for wait = 2, 26, 1.7 do
				local convoy = Hideouts.newConvoy(crew, 1)
				Hideouts.hear(convoy)
				for _ = 1, wait * 20 do
					Hideouts.stepConvoy(convoy, 0.05)
				end
				for index = 1, wheels do
					t.eq(Hideouts.breakWheel(convoy), index == wheels)
				end
				local from, clock, stopped = convoy.along, 0, false
				while not stopped and clock < 60 do
					clock += 0.05
					stopped = Hideouts.stepConvoy(convoy, 0.05) == "Stops"
				end
				t.ok(stopped and clock < 18, `{clock} s`)
				local stand = Hideouts.STANDS[convoy.stand]
				local at = Hideouts.onRoad(convoy, convoy.along).Position
				t.ok((at - Vector3.new(stand.place.x, at.Y, stand.place.z)).Magnitude < 0.6, `{at}`)
				t.ok(convoy.along - from < Hideouts.LOOP)
			end
		end
	end)

	t.test("convoy: a ram is into its side or its back, hard, and never away from it", function()
		local RULES = Hideouts.CONVOY
		local frame = CFrame.new(-612, -0.1, 150) * CFrame.Angles(0, math.rad(270), 0)
		local along = frame.RightVector * 50
		local function ram(x, z, vx, vz)
			return Hideouts.isRam(frame, RULES.BACK, RULES.CAB, along, frame * Vector3.new(x, 2, z), frame:VectorToWorldSpace(Vector3.new(vx, 0, vz)))
		end
		t.ok(ram(0, 10, 50, -20))
		t.ok(ram(0, -10, 50, 20))
		t.ok(ram(18, 10, 60, -20), "the cab too")
		t.ok(not ram(0, 10, 50, 0), "beside it")
		t.ok(not ram(0, 10, 50, 20), "away from it")
		t.ok(not ram(0, 25, 50, -40), "too far off")
		t.ok(ram(RULES.BACK - 8, 0, 90, 0))
		t.ok(not ram(RULES.BACK - 8, 0, 55, 0), "a nudge")
	end)

	-- CONVOY, ON THE SERVER ----------------------------------------------------------------------

	-- Drives beside it, on `side` of it, that far off, and that fast towards it.
	local function beside(s, z, toward)
		local root = s.find("Hauler").Root
		local frame = root.CFrame
		s.root.CFrame = frame * CFrame.new(0, 1, z)
		for _, player in s.seated do
			s.at(player, s.root.CFrame)
		end
		local mission = s.mission()
		s.root.AssemblyLinearVelocity = frame:VectorToWorldSpace(Vector3.new(46, 0, -math.sign(z) * toward))
		return mission
	end
	local function ramOnce(s, z)
		beside(s, z or 10, 25)
		s.root.CFrame = s.find("Hauler").Root.CFrame * CFrame.new(0, 1, z or 10)
		s.world.run(0.05)
		s.root.AssemblyLinearVelocity = Vector3.zero
		s.root.CFrame = s.find("Hauler").Root.CFrame * CFrame.new(-60, 1, 40)
		s.world.run(1.3)
	end

	t.test("the depot: parked and shut until somebody is over the river", function()
		local s = there("FUEL", 1, Vector3.new(-300, 3, 73), { guards = 2 })
		t.eq(s.mission().kind, "Convoy")
		t.eq(s.mission().step, "Parked")
		t.eq(s.nest(), nil, "the machine is in the trailer")
		local from = s.mission().at
		s.world.run(8)
		t.eq(s.mission().at.z, from.z)
		s.drive(Vector3.new(-470, 3, 73))
		s.world.run(5)
		t.eq(s.mission().step, "Rolling")
		t.ok(math.abs(s.mission().at.z - from.z) > 40)
		t.eq(s.data().guards, 0)
	end)

	t.test("the depot: three rams alone, and the machine opens at a stand", function()
		local s = there("FUEL", 1, Vector3.new(-470, 3, 73), { guards = 3, allowed = 2, level = 1 })
		s.world.run(2.2)
		t.ok(s.data().drones >= 1, "the first truck has sent some")
		s.world.run(4)
		t.eq(s.mission().n, 3)
		ramOnce(s, 10)
		t.eq(s.mission().n, 2)
		ramOnce(s, -10)
		t.eq(s.mission().n, 1)
		t.eq(s.data().condition, 100, "no core on the car yet")
		ramOnce(s, 10)
		t.eq(s.mission().step, "Coasting")
		t.eq(s.data().drones, 0, "they let go")
		s.world.run(18)
		t.eq(s.mission().step, "Stopped")
		local nest = s.nest()
		t.ok(nest, "and there it is")
		s.frame = nest.Lines.CFrame
		t.eq(onFoot(s), 0, "nobody is on foot there yet")
		local isAtStand = false
		for _, stand in Hideouts.STANDS do
			isAtStand = isAtStand or (s.frame.Position - NestRules.frame(stand.place).Position).Magnitude < 1
		end
		t.ok(isAtStand)
		t.ok(s.data().guards >= 1)
		t.eq(s.data().allowed, 2)
		s.leaveCar(s.players[1])
		s.players[1].Character.Humanoid.TakeDamage = function() end
		s.shootAll()
		t.ok(s.pull("STRIKE"))
		s.world.run(3)
		t.eq(s.data().guards, 1, "a plug wakes one more")
		s.shootAll()
		t.ok(s.pull("RADAR"))
		t.ok(s.take())
		s.root.CFrame = CFrame.new(s.frame * Vector3.new(-20, 3, -20))
		s.loadCar()
		s.sit(s.players[1])
		s.drive(Vector3.new(0, 3, 50))
		s.world.run(1)
		t.eq(s.logged(), "leave, pull STRIKE, pull RADAR, home")
		t.eq(s.find("Hauler"), nil, "nothing is left of it")
		t.eq(s.find("ConvoyTruck"), nil)
		t.eq(s.find("Wheel"), nil)
		t.eq(s.flying(), 0)
	end)

	t.test("the depot: whoever sits beside the driver can shoot the wheels", function()
		local s = there("FUEL", 2, Vector3.new(-470, 3, 73), { guards = 2, level = 2 })
		s.world.run(5)
		t.eq(s.mission().n, 4)
		local gone = 0
		for model, onHit in table.clone(s.targets) do
			if model.Name == "Wheel" then
				for _ = 1, Hideouts.CONVOY.HITS do
					onHit(s.players[2], BULLET)
				end
				gone += 1
			end
		end
		t.eq(gone, 4)
		t.eq(s.mission().step, "Coasting")
	end)

	t.test("the depot: the last truck drops charges until it is off the road", function()
		local s = there("FUEL", 1, Vector3.new(-470, 3, 73), { guards = 1 })
		local swarm = s.world.services.Workspace.Sorties.Swarm
		local function charges(seconds)
			local count, wasThere = 0, false
			for _ = 1, seconds * 20 do
				s.root.CFrame = s.find("Hauler").Root.CFrame * CFrame.new(-60, 1, 30)
				s.world.run(0.05)
				local isThere = swarm:FindFirstChild("ChargeMark") ~= nil
				count += if isThere and not wasThere then 1 else 0
				wasThere = isThere
			end
			return count
		end
		s.world.run(3)
		t.ok(charges(8) >= 2)
		for model, onHit in table.clone(s.targets) do
			if model.Name == "ConvoyTruck" then
				for _ = 1, Hideouts.CONVOY.TRUCK_HITS do
					onHit(s.players[1], BULLET)
				end
			end
		end
		s.world.run(1.5)
		t.eq(charges(8), 0)
		t.eq(s.find("ConvoyTruck"), nil, "and they are cleared away")
	end)

	t.test("the depot: with the modelled trailer the roof and the side still come off, and the wheels are still what is shot at", function()
		local s = Strike.setup(1, { isWide = true, dress = function(folder, world)
			for _, name in { "TrailerBody_Body", "TrailerBody_Slit", "TrailerRoof_Body", "TrailerSide_Body", "TrailerSide_Slit", "SensorMast_Body", "SensorMast_Slit", "TruckWheel_Rubber" } do
				local mesh = world.new("MeshPart", name)
				mesh.Size, mesh.CFrame, mesh.Color = Vector3.new(7, 10, 20), CFrame.new(0, 6, 0), roblox.Color3.new(1, 1, 1)
				mesh.Material = roblox.Enum.Material.SmoothPlastic
				world.new("SurfaceAppearance", "SurfaceAppearance").Parent = mesh
				mesh.Parent = folder
			end
		end })
		s.guards = 1
		s.hunt("FUEL", "Convoy")
		s.world.run(0.5)
		local function find(name)
			return s.world.services.Workspace.Sorties:FindFirstChild(name, true)
		end
		local hauler = find("Hauler")
		t.eq(hauler:FindFirstChild("Rib"), nil, "blocks where the model is")
		t.eq(hauler.BackWall.Transparency, 1)
		t.ok(hauler:FindFirstChild("Frame") and hauler:FindFirstChild("Roof") and hauler:FindFirstChild("SideRib"))
		t.ok(hauler.Beacon:FindFirstChildOfClass("PointLight"))
		t.eq(find("ConvoyTruck").Sensor.Transparency, 1)
		t.ok(find("ConvoyTruck").SensorSlit:FindFirstChildOfClass("PointLight"))
		local wheels = 0
		for model in s.targets do
			if model.Name == "Wheel" then
				wheels += 1
				t.eq(model.PrimaryPart.Name, "Body")
				t.eq(model.PrimaryPart.Transparency or 0, 0)
			end
		end
		t.ok(wheels == 0 or wheels == 4, `{wheels} wheels`)
	end)

	t.test("the depot: too slow, and it is gone", function()
		local s = there("FUEL", 1, Vector3.new(-470, 3, 73), { guards = 1 })
		s.car.model:SetAttribute("Close", 0)
		for _ = 1, 130 do
			if s.log[#s.log] == "gone" then
				break
			end
			s.world.run(1)
		end
		t.eq(s.logged(), "leave, gone")
		t.eq(s.data(), nil)
		t.eq(s.find("Hauler"), nil)
		t.eq(s.flying(), 0)
	end)

	t.test("the depot: home again with nothing, and it waits as before", function()
		local s = there("FUEL", 1, Vector3.new(-470, 3, 73), { guards = 2 })
		s.world.run(6)
		ramOnce(s, 10)
		s.drive(Vector3.new(0, 3, 50))
		s.world.run(4)
		t.eq(s.logged(), "leave, home")
		t.eq(s.mission().step, "Parked")
		t.eq(s.mission().n, 2)
		t.eq(s.flying(), 0)
		s.drive(Vector3.new(-90, 3, 73))
		s.drive(Vector3.new(-470, 3, 73))
		s.world.run(4)
		t.eq(s.mission().step, "Rolling")
	end)

	-- WITH WHAT EON HAS LEARNED (shared/Habits.luau) ---------------------------------------------

	local function route(part, way)
		return MapPlan.smooth(MapPlan.ROUTES[part][if way == "JUMP" then 1 else 2], 30, 12)
	end
	-- Drives all of it, or all of it back. `placed` in support/strike.luau is for the old map.
	local function along(s, points, isBack)
		local from, to, step = 1, #points, 1
		if isBack then
			from, to, step = #points, 1, -1
		end
		for index = from, to, step do
			s.root.CFrame = CFrame.new(points[index].x, 3, points[index].z)
			for _, player in s.seated do
				s.at(player, s.root.CFrame)
			end
			s.world.run(0.1)
		end
	end

	t.test("the depot: with either road blocked, the convoy is reached by the other one, stopped, and the core gets home", function()
		for _, shut in { "JUMP", "ROUND" } do
			local open = if shut == "JUMP" then "ROUND" else "JUMP"
			local s = Strike.setup(1, { isWide = true })
			s.shut, s.locked, s.guards, s.allowed = shut, "STRIKE", 1, 2
			s.hunt("FUEL", "Convoy")
			s.root = s.car.model.PrimaryPart
			function s.mission()
				return s.data().mission
			end
			function s.find(name)
				return s.world.services.Workspace.Sorties:FindFirstChild(name, true)
			end
			s.world.run(0.5)
			t.ok(s.find("RoadBlock"), shut)
			s.sit(s.players[1])
			local points = route("FUEL", open)
			along(s, points)
			t.eq(s.logged(true), `leave, road {open}`, "and it never saw them")
			s.world.run(4)
			t.eq(s.mission().step, "Rolling", shut)
			while s.mission().step == "Rolling" do
				ramOnce(s, 10)
			end
			s.world.run(18)
			t.eq(s.mission().step, "Stopped", shut)
			s.frame = s.nest().Lines.CFrame
			t.ok(s.nest():FindFirstChild("PlugClamp"), "the clamp went along")
			s.leaveCar(s.players[1])
			s.players[1].Character.Humanoid.TakeDamage = function() end
			s.shootAll()
			t.ok(not s.pull("STRIKE"), "that one is locked")
			t.ok(s.pull("RADAR"))
			t.eq(s.nest():FindFirstChild("PlugClamp"), nil)
			s.world.run(3)
			s.shootAll()
			t.ok(s.pull("STRIKE"))
			t.ok(s.take())
			s.root.CFrame = CFrame.new(s.frame * Vector3.new(-20, 3, -20))
			s.loadCar()
			s.sit(s.players[1])
			along(s, points, true)
			s.drive(Vector3.new(0, 3, 50))
			s.world.run(1)
			t.eq(s.logged(), "leave, pull RADAR, pull STRIKE, home", shut)
			t.eq(s.find("RoadBlock"), nil)
		end
	end)

	t.test("the depot: neither block stands on the convoy's way, and it stops at neither", function()
		local RoadBlocks = world.load("src/shared/RoadBlocks")
		for way, spot in RoadBlocks.SPOTS.FUEL do
			local convoy = Hideouts.newConvoy(1)
			for at = 0, Hideouts.LOOP, 4 do
				local p = Hideouts.onRoad(convoy, at).Position
				t.ok(math.sqrt((p.X - spot.x) ^ 2 + (p.Z - spot.z) ^ 2) > spot.reach + 20, way)
			end
			-- The mouth of the other way is free of a hauler that stands.
			for _, stand in Hideouts.STANDS do
				for _, back in { Hideouts.CONVOY.TAIL, 0, Hideouts.CONVOY.LEAD } do
					local p = Hideouts.onRoad(convoy, stand.along + back).Position
					t.ok(math.sqrt((p.X - spot.far.x) ^ 2 + (p.Z - spot.far.z) ^ 2) > 24, `{way} {stand.name}`)
				end
			end
		end
	end)

	t.test("the station: with the bridge blocked, a jump and the brakes do not wake it", function()
		t.ok(Hideouts.carNoise(120, "ROUND") < Hideouts.carNoise(120) / 2)
		t.eq(Hideouts.carNoise(120, "JUMP"), Hideouts.carNoise(120))
		do
			local s = Strike.setup(1, { isWide = true })
			s.shut = "ROUND"
			s.hunt("GUIDANCE", "Sneak")
			s.world.services.Workspace.Raycast = function()
				return { Position = Vector3.zero }
			end
			s.world.run(0.5)
			s.sit(s.players[1])
			local root = s.car.model.PrimaryPart
			-- Off the lip at full speed, and a second and a half of braking.
			root.AssemblyLinearVelocity = Vector3.new(-120, 0, 0)
			for x = -300, -500, -12 do
				root.CFrame = CFrame.new(x, 3, 330)
				s.at(s.players[1], root.CFrame)
				s.world.run(0.1)
			end
			for speed = 120, 40, -8 do
				root.AssemblyLinearVelocity = Vector3.new(-speed, 0, 0)
				s.world.run(0.1)
			end
			t.eq(s.data().mission.step, "Dark")
		end
	end)

	t.test("the station: warned by its block it is uneasy, with more asleep, and can still be fooled", function()
		local s = there("GUIDANCE", 1, Vector3.new(-250, 3, 214), { shut = "ROUND", more = 2, guards = 1 })
		s.root.CFrame = CFrame.new(-300, 3, 214)
		s.at(s.players[1], s.root.CFrame)
		s.world.run(0.3)
		t.eq(s.logged(true), "leave, road ROUND seen")
		s.world.run(2)
		t.eq(s.data().guards, 3)
		t.eq(s.mission().step, "Dark")
	end)

	t.test("called off in the middle of each, and nothing is left", function()
		for part, at in { FUEL = Vector3.new(-470, 3, 73), GUIDANCE = Vector3.new(-489, 3, 330), KEYS = Vector3.new(430, 3, 60) } do
			local s = there(part, 2, at)
			s.world.run(4)
			s.Sortie.endHunt()
			s.world.run(1)
			t.eq(s.data(), nil)
			t.eq(next(s.targets), nil, part)
			t.eq(s.flying(), 0)
			for _, name in { "Hauler", "HoldOut", "ConvoyTruck", "Wheel", "Nest" } do
				t.eq(s.find(name), nil, name)
			end
			s.Sortie.help()
			s.Sortie.wake()
		end
	end)

	-- THE MARKER -----------------------------------------------------------------------------------

	t.test("the marker is a place, and not a word about it", function()
		local views = {
			{ kind = "Sneak", step = "Dark" }, { kind = "Sneak", step = "Seen" }, { kind = "Sneak", step = "Alarm" },
			{ kind = "Hold", step = "Shut" }, { kind = "Hold", step = "Hold", n = 14 }, { kind = "Hold", step = "Jammed", n = 9 }, { kind = "Hold", step = "Open" },
			{ kind = "Convoy", step = "Parked", n = 3 }, { kind = "Convoy", step = "Rolling", n = 2 }, { kind = "Convoy", step = "Coasting" }, { kind = "Convoy", step = "Stopped" },
		}
		for _, view in views do
			for bits = 0, 31 do
				local function bit(n)
					return bits // n % 2 == 1
				end
				local look = { isRiding = bit(1), isPassenger = bit(1) and bit(2), isIn = bit(4), hasJump = bit(8), guards = 0, pulled = if bit(16) then 1 else 0, allowed = 2 }
				local got = table.pack(Hideouts.where(view, look))
				t.ok(got.n <= 1)
				t.ok(got[1] == nil or table.find({ "At", "Jump", "Car", "Machine" }, got[1]), got[1])
			end
		end
		t.eq(Hideouts.where({ kind = "Sneak", step = "Dark" }, { hasJump = false, pulled = 0, allowed = 1 }), "Machine")
		t.eq(Hideouts.where({ kind = "Convoy", step = "Rolling", n = 2 }, { isRiding = true, pulled = 0, allowed = 1 }), "At")
	end)

	-- ON A SCREEN ------------------------------------------------------------------------------------

	local function screen()
		local pretend = Pretend.new(".")
		pretend.services.Workspace:SetAttribute("WideMap", true)
		local heard, shakes = {}, {}
		pretend.stubs["src/client/Cinema"] = { shake = function(much) table.insert(shakes, much) end, flash = function() end }
		pretend.stubs["src/client/Sounds"] = { play = function(name) table.insert(heard, name) end }
		pretend.stubs["src/client/Foley"] = { at = function(name) table.insert(heard, name) return true end }
		pretend.stubs["src/client/SoundSwap"] = { asset = function(id) return `rbxassetid://{id}` end }
		pretend.stubs["src/client/Loads"] = { set = function(p, asset) p.Asset = asset end }
		local round = pretend.new("Folder", "Round")
		pretend.new("RemoteEvent", "SortieAction").Parent = round
		local camera = pretend.new("Camera", "Camera")
		camera.CFrame = CFrame.new(-480, 6, 340)
		pretend.services.Workspace.CurrentCamera = camera
		pretend.load("src/client/HideoutFx").start(round)
		return pretend, round, heard, shakes
	end

	t.test("the screen: a lamp turns to its light, in the color of what it knows", function()
		local pretend = screen()
		local model = pretend.new("Model", "SearchLamp")
		local body = pretend.new("Part", "Body")
		body.CFrame = CFrame.new(-464, 21, 409)
		body.Parent = model
		model.PrimaryPart = body
		model:SetAttribute("Look", "Off")
		model:SetAttribute("Spot", Vector3.new(-486, 0, 382))
		model.Parent = pretend.services.Workspace
		pretend.tag(model, "SearchLamp")
		pretend.run(0.5)
		t.eq(body.SpotLight.Enabled, false)
		t.eq(body.Beam.Enabled, false)
		model:SetAttribute("Look", "Sweep")
		pretend.run(1.5)
		t.eq(body.SpotLight.Enabled, true)
		local way = (Vector3.new(-486, 0, 382) - body.Position).Unit
		t.ok(body.CFrame.LookVector:Dot(way) > 0.999, "it looks where its light is")
		local pool = pretend.services.Workspace.LampLight
		t.ok((pool.CFrame.Position - Vector3.new(-486, 0.12, 382)).Magnitude < 0.1)
		local before = pool.Color
		model:SetAttribute("Look", "Alarm")
		t.ok(pool.Color ~= before)
		model:SetAttribute("Look", "Off")
		t.eq(pool.Transparency, 1)
	end)

	t.test("the screen: what the strike tells is heard near it, and only there", function()
		local pretend, round, heard, shakes = screen()
		for name in pretend.load("src/client/HideoutFx").HEARD do
			round.SortieAction.OnClientEvent:Fire(name, Vector3.new(-480, 0, 380))
		end
		t.ok(#heard >= 9, `{#heard}`)
		t.ok(#shakes >= 3)
		local count = #heard
		round.SortieAction.OnClientEvent:Fire("Ram", Vector3.new(480, 0, 380))
		round.SortieAction.OnClientEvent:Fire("Missed")
		t.eq(#heard, count)
	end)

	t.test("every sound a mission asks for is one the game has", function()
		local fs = require("@lune/fs")
		local foley, sounds = fs.readFile("src/client/Foley.luau"), fs.readFile("src/client/Sounds.luau")
		for name, entry in select(1, screen()).load("src/client/HideoutFx").HEARD do
			t.ok(not entry.foley or string.find(foley, `\n\t{entry.foley} = `), `{name}: {entry.foley}`)
			t.ok(not entry.sound or string.find(sounds, `\n\t{entry.sound} = `), `{name}: {entry.sound}`)
		end
	end)

	t.test("the screen: a convoy's engine runs until it stands", function()
		local pretend = screen()
		local root = pretend.new("Part", "Root")
		root.Parent = pretend.services.Workspace
		pretend.tag(root, "ConvoyEngine")
		local engine = root.AudioEmitter.AudioPlayer
		t.eq(engine.IsPlaying, true)
		pretend.services.CollectionService:GetInstanceRemovedSignal("ConvoyEngine"):Fire(root)
		t.eq(root:FindFirstChild("AudioEmitter"), nil)
	end)
end
