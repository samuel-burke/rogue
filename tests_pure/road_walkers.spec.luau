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
			local seen, was, down = 0, s.hull(), 0
			s.pass(spot, 1, 250, 90, 4, function()
				seen = math.max(seen, #s.walkers())
				down = math.max(down, #s.world.services.Workspace.RoadWalkers:GetChildren() - #s.walkers())
			end)
			t.eq(seen, 1, `{spot.x}, {spot.z}`)
			t.eq(down, 1, `{spot.x}: down`)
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
