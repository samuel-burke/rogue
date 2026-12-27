--!nocheck
-- EON's walkers on the road (shared/RoadWalkerRules.luau, server/RoadWalkers.luau).
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Strike = require("./support/strike")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local world = Pretend.new(".")
local Rules = world.load("src/shared/RoadWalkerRules")
local Traps = world.load("src/shared/RoadTrapRules")
local Plan = world.load("src/shared/MapPlan")

local function setup()
	local s = Strike.setup(1, { isWide = true })
	s.round.HeliFire.FireAllClients = function() end
	s.world.isStudio = true
	s.world.services.Workspace:SetAttribute("HuntChase", true)
	s.world.services.Workspace:SetAttribute("HuntGrab", false)
	s.sit(s.players[1])
	function s.walkers()
		local list = {}
		for _, model in s.world.services.Workspace.RoadWalkers:GetChildren() do
			if model:GetAttribute("Mode") ~= "Down" then
				table.insert(list, model)
			end
		end
		return list
	end
	-- Along a road past a spot. `speed` and `side` may go by how far it still is.
	function s.pass(spot, way, from, speed, side, each)
		local along, across = Traps.along(spot) * way, Traps.across(spot)
		local chassis = s.car.model.PrimaryPart
		local far, time = from, 0
		while far > -60 and time < 40 do
			local fast = if type(speed) == "function" then speed(far, time) else speed
			far -= fast * 0.05
			time += 0.05
			local at = Vector3.new(spot.x, 3, spot.z) - along * far + across * (if type(side) == "function" then side(far) else side)
			chassis.CFrame = CFrame.lookAlong(at, along)
			chassis.AssemblyLinearVelocity = along * fast
			s.world.run(0.05)
			if each then
				each(far, time)
			end
		end
	end
	function s.hull()
		return s.car.model:GetAttribute("Hull") or 100
	end
	return s
end

return function(t)
	t.test("where they wait it is dry, level and clear, on a road", function()
		local trees = Plan.trees()
		for _, spot in Rules.SPOTS do
			t.ok(Plan.toRoad(spot.x, spot.z) < 1.5 - spot.half, `{spot.x}, {spot.z}: in the middle of a road`)
			for count = 1, 4 do
				for index = 1, count do
					for _, off in { Rules.WAIT, 10, Rules.OFF } do
						local at = Rules.standAt(spot, index, count, off)
						local name = `{spot.x}, {spot.z}: {index} of {count}, {off} off`
						t.ok(not Plan.isWater(at.X, at.Z) and Plan.height(at.X, at.Z) < 1, `{name}: water or a hill`)
						t.ok(not Plan.isBuilt(at.X, at.Z, 2), `{name}: a house`)
						for _, tree in trees do
							t.ok((tree.x - at.X) ^ 2 + (tree.z - at.Z) ^ 2 > 4, `{name}: a tree`)
						end
					end
				end
			end
		end
	end)

	t.test("wherever the car is, they are on the road and leave a way through", function()
		for _, spot in Rules.SPOTS do
			local across = Traps.across(spot)
			for lane = -spot.half, spot.half do
				for index = 1, 4 do
					local goal = Rules.goal(spot, index, 4, Vector3.new(spot.x, 3, spot.z) + across * lane)
					local own = (goal - Vector3.new(spot.x, 0, spot.z)):Dot(across)
					t.ok(math.abs(own) <= spot.half - 2.9, `{spot.x}: {own}`)
					t.ok(spot.half + math.abs(own) >= 9, "beside it there is a lane")
				end
			end
		end
	end)

	t.test("every way to each hideout meets them, and the first trip is one alone", function()
		for name, ways in Plan.ROUTES do
			for index, points in ways do
				local met = 0
				for _, spot in Rules.SPOTS do
					local line = Plan.smooth(points, 40, 4)
					for _, p in line do
						if (p.x - spot.x) ^ 2 + (p.z - spot.z) ^ 2 < 36 then
							met += 1
							break
						end
					end
				end
				t.ok(met >= 1, `{name} {index}`)
			end
		end
		t.eq(Rules.count(1, 1), 1)
		t.eq(Rules.budget(1, 1).home, 0)
		t.ok(not Rules.hasHeavy(1, true))
		t.ok(Rules.count(3, 8) <= 4)
	end)

	t.test("it comes out into the lane, and at speed the car goes through it for a dent", function()
		for _, spot in Rules.SPOTS do
			local s = setup()
			local seen, was, floored = 0, s.hull(), false
			s.pass(spot, 1, 250, 90, 4, function()
				seen = math.max(seen, #s.walkers())
				for _, one in s.walkers() do
					floored = floored or one:GetAttribute("Mode") == "Floored"
				end
			end)
			t.eq(seen, 1, `{spot.x}, {spot.z}`)
			t.ok(floored, `{spot.x}: floored`)
			local lost = was - s.hull()
			t.ok(lost > 1 and lost <= Rules.DENT + 1, `{spot.x}: lost {lost}`)
		end
	end)

	t.test("steered round it costs nothing and is a near miss", function()
		local spot = Rules.SPOTS[2]
		local s = setup()
		s.pass(spot, 1, 250, 90, function(far)
			return if far < 40 then -7 else 4
		end)
		t.eq(s.hull(), 100)
		t.eq(#s.walkers(), 1)
		t.ok((s.car.model:GetAttribute("Close") or 0) >= 1)
	end)

	t.test("a car that stops beside it is hit, and one that is shot down is no dent", function()
		local spot = Rules.SPOTS[2]
		local s = setup()
		s.pass(spot, 1, 250, function(far)
			return if far > 9 then 60 else 0
		end, 4)
		t.ok(s.hull() < 90, `{s.hull()}`)
		s = setup()
		s.pass(spot, 1, 250, 90, 4, function(far)
			if far < 110 then
				for _, model in s.walkers() do
					if s.targets[model] then
						s.targets[model](s.players[1], { much = 50, isWeak = false, kind = "Sidearm" })
					end
				end
			end
		end)
		t.eq(s.hull(), 100)
	end)

	-- One that has got hold of the car. The car goes on as `drive` says, a step at a time.
	local function hangsOn(drive)
		local s = setup()
		s.world.services.Workspace:SetAttribute("HuntGrab", true)
		s.pass(Rules.SPOTS[2], 1, 250, 90, 4)
		local one = s.walkers()[1]
		t.ok(one and one:GetAttribute("Mode") == "Cling", `it is on the car: {one and one:GetAttribute("Mode")} {#s.world.services.Workspace.RoadWalkers:GetChildren()} {s.hull()}`)
		t.eq(#s.walkers(), 1)
		local after = s.hull()
		t.ok(after < 100 and after >= 100 - Rules.DENT - 10, `{after}`)
		local chassis = s.car.model.PrimaryPart
		local along = chassis.AssemblyLinearVelocity.Unit
		local time = 0
		while time < 12 and #s.walkers() == 1 and one:GetAttribute("Mode") == "Cling" do
			local speed, turned = drive(time, along)
			chassis.AssemblyLinearVelocity = speed
			chassis.CFrame = (turned or CFrame.lookAlong(chassis.Position, along)) + Vector3.zero
			one.Body.CFrame = chassis.CFrame * CFrame.new(0, 3, -4)
			one.Body.AssemblyLinearVelocity = speed
			time += 0.05
			s.world.run(0.05)
		end
		return s, one, time
	end

	t.test("one that gets hold of the car beats on it for as long as it is let", function()
		local s, one, time = hangsOn(function(_, along)
			return along * 90
		end)
		t.ok(time >= 12, `{time}`)
		t.ok(s.hull() < 80 and s.hull() > 40, `{s.hull()}`)
		-- A bend taken at a common pace does not get rid of it.
		s, one, time = hangsOn(function(now, along)
			local turn = CFrame.Angles(0, math.min(now, 1.6), 0)
			return turn * along * 90, CFrame.lookAlong(Vector3.new(0, 3, 0), turn * along)
		end)
		t.ok(time >= 12, `a bend: {time}`)
	end)

	t.test("a hard brake, a roll or a shot takes it off, thrown, and the driver has the tank for it", function()
		for name, drive in {
			brake = function(now, along)
				return along * math.max(20, 90 - now * 165)
			end,
			roll = function(now, along)
				return along * 90, CFrame.lookAlong(Vector3.new(0, 3, 0), along) * CFrame.Angles(0, 0, math.min(now * 4, 3))
			end,
		} do
			local s, one, time = hangsOn(drive)
			t.ok(time < 1.3, `{name}: {time}`)
			t.eq(one:GetAttribute("Mode"), "Floored", name)
			t.ok(math.abs(one:GetAttribute("Hits") - 0.55) < 0.03, name)
			t.ok(typeof(one:GetAttribute("Thrown")) == "Vector3", name)
			t.ok((s.car.model:GetAttribute("Close") or 0) >= 1, name)
		end
	end)

	t.test("stopped, it climbs down and goes on beside the car, and it can be shot off", function()
		local s, one, time = hangsOn(function(now, along)
			return along * 0.1
		end)
		t.ok(time < 1.5, `{time}`)
		local away = one.Body.CFrame.Position - s.car.model.PrimaryPart.CFrame.Position
		t.ok(math.abs(away.X) + math.abs(away.Z) > 5, `beside it: {away}`)
		s = setup()
		s.world.services.Workspace:SetAttribute("HuntGrab", true)
		s.pass(Rules.SPOTS[2], 1, 250, 90, 4)
		one = s.walkers()[1]
		s.targets[one](s.players[1], { much = 50, isWeak = false, kind = "Sidearm" })
		t.eq(one:GetAttribute("Mode"), "Down")
		local was = s.hull()
		s.world.run(3)
		t.eq(s.hull(), was)
	end)

	t.test("a heavy one can take the car and throw it, off the ground and past itself", function()
		local s = setup()
		s.world.services.Workspace:SetAttribute("HuntToss", true)
		s.pass(Rules.SPOTS[2], 1, 250, 90, 4)
		local toss = s.car.model:GetAttribute("Toss")
		t.ok(typeof(toss) == "Vector3" and toss.Y > 30, `{toss}`)
		t.eq(#s.walkers(), 1)
		t.ok(s.walkers()[1]:GetAttribute("Mode") ~= "Floored", "it stands there")
		t.ok(s.hull() < 100)
	end)

	t.test("with no strike on they turn up now and then for whoever drives, and not at once", function()
		local s = setup()
		s.world.services.Workspace:SetAttribute("HuntChase", nil)
		local spot = Rules.SPOTS[7]
		local met, first = 0, nil
		local clock = 0
		local stop = false
		for _ = 1, 40 do
			local had = false
			s.pass(spot, 1, 300, 100, 4, function()
				clock += 0.05
				s.players[1].Character.HumanoidRootPart.CFrame = s.car.model.PrimaryPart.CFrame
				s.Sortie.prowl(2)
				if s.hull() < 100 then
					had = true -- went through one
					first = first or clock
				end
			end)
			met += if had then 1 else 0
			-- On round the loop, out of their sight.
			s.pass({ x = 0, z = 2600, half = 13, alongX = false, side = 1, kind = "Walkers" }, 1, 200, 100, 0, function()
				clock += 0.05
				s.players[1].Character.HumanoidRootPart.CFrame = s.car.model.PrimaryPart.CFrame
				s.Sortie.prowl(2)
			end)
			s.car.model:SetAttribute("Hull", 100)
		end
		t.ok(first and first > Rules.ROAM_FIRST[1] - 1, `the first after {first}`)
		t.ok(met >= 2 and met <= 9, `{met} of 40 drives past`)
	end)

	t.test("out in the south one war machine can stand there in place of them, and goes once left behind", function()
		local south, town = Rules.SPOTS[7], Rules.SPOTS[1]
		t.ok(Rules.hasWar(south, 1, 0.1) and not Rules.hasWar(south, 0, 0.1) and not Rules.hasWar(town, 1, 0.1) and not Rules.hasWar(south, 1, 0.9))
		local s = setup()
		local models = s.world.new("Folder", "WarModels")
		s.world.new("Model", "Tracker").Parent = models
		models.Parent = s.world.services.ReplicatedStorage
		local room = s.world.new("Folder", "WarRoom")
		room.Parent = s.world.services.Workspace
		s.world.load("src/server/War").build(room)
		s.world.services.Workspace:SetAttribute("HuntRoadWar", "Tracker")
		local function drive(spot, from)
			local most, walkers = 0, 0
			s.pass(spot, 1, from, 100, 4, function()
				s.players[1].Character.HumanoidRootPart.CFrame = s.car.model.PrimaryPart.CFrame
				s.Sortie.prowl(2)
				most = math.max(most, #room.WarMachines:GetChildren())
				walkers = math.max(walkers, #s.walkers())
			end)
			return most, walkers
		end
		local most, walkers = drive(south, 320)
		t.eq(most, 1, "only one")
		t.eq(walkers, 0, "in place of them")
		s.world.services.Workspace:SetAttribute("HuntChase", nil)
		drive({ x = 0, z = 2600, half = 13, alongX = false, side = 1, kind = "Walkers" }, 200)
		t.eq(#room.WarMachines:GetChildren(), 0, "nobody near")
	end)

	t.test("at home with no strike on, nothing", function()
		local s = setup()
		s.world.services.Workspace:SetAttribute("HuntChase", nil)
		s.car.model.PrimaryPart.CFrame = CFrame.new(0, 3, 0)
		for _ = 1, 100 do
			s.Sortie.prowl(2)
			s.world.run(1)
		end
		t.eq(#s.walkers(), 0)
	end)

	t.test("over, and they are gone", function()
		local spot = Rules.SPOTS[2]
		local s = setup()
		s.pass(spot, 1, 250, 90, function(far)
			return if far < 40 then -7 else 4
		end)
		s.world.services.Workspace:SetAttribute("HuntChase", nil)
		s.car.model.PrimaryPart.CFrame = CFrame.new(0, 3, 50)
		s.world.run(8)
		t.eq(#s.walkers(), 0)
	end)
end
