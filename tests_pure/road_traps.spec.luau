--!nocheck
-- EON's hold on the road: where it stands, that there is always a way through, that it is
-- told in time and seldom (shared/RoadTrapRules.luau), and the server's side of it on a
-- pretend strike (server/RoadTraps.luau). Run it with ROGUE_WIDE=1 or without.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Strike = require("./support/strike")
local Track = require("./support/track")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local world = Pretend.new(".")
local Rules = world.load("src/shared/RoadTrapRules")
local Plan = world.load("src/shared/MapPlan")

local function setup()
	local s = Strike.setup(1, { isWide = true })
	s.round.HeliFire.FireAllClients = function() end
	-- The walkers would take a trap's place now and then (road_walkers.spec.luau).
	s.world.load("src/server/RoadWalkers").tell = function() end
	s.world.isStudio = true
	s.traps = s.world.services.Workspace.Sorties:FindFirstChild("RoadTraps", true)
	-- Whatever is pulled along is where it is told to be.
	s.world.services.RunService.Heartbeat:Connect(function()
		for _, model in s.traps:GetChildren() do
			local align = model.PrimaryPart and model.PrimaryPart:FindFirstChildOfClass("AlignPosition")
			if align and not model.PrimaryPart.Anchored then
				model.PrimaryPart.CFrame = CFrame.new(align.Position) * model.PrimaryPart.CFrame.Rotation
			end
		end
	end)
	function s.trap(kind, index)
		for _, model in s.traps:GetChildren() do
			if model.Name == "Road" .. kind then
				index -= 1
				if index == 0 then
					return model
				end
			end
		end
	end
	-- Straight on past a spot, from so far before it.
	function s.pass(spot, way, from, speed, side, each)
		local along, across = Rules.along(spot) * way, Rules.across(spot)
		local chassis = s.car.model.PrimaryPart
		local far = from
		while far > -60 do
			far -= speed * 0.05
			local at = Vector3.new(spot.x, 3, spot.z) - along * far + across * (if type(side) == "function" then side(far) else side)
			chassis.CFrame = CFrame.lookAlong(at, along)
			chassis.AssemblyLinearVelocity = along * speed
			s.world.run(0.05)
			if each then
				each(far)
			end
		end
	end
	function s.hull()
		return s.car.model:GetAttribute("Hull") or 100
	end
	return s
end

return function(t)
	t.test("all of it stands beside the road, on dry land, clear of houses, trees and film cameras", function()
		local trees = Plan.trees()
		for _, list in { Rules.SPOTS, Rules.POLES } do
			for _, spot in list do
				t.ok(Plan.toRoad(spot.x, spot.z) < 1.5 - spot.half, `{spot.kind} {spot.x}, {spot.z}: not in the middle of a road`)
				local sides = if spot.kind == "Arm" then { -1, 1 } else { spot.side }
				for _, side in sides do
					local across = Rules.across(spot) * side
					local long = if spot.kind == "Hauler" then Rules.HAULER_OFF + Rules.HAULER.X else 8
					for off = 1, long, 1 do
						local at = Vector3.new(spot.x, 0, spot.z) + across * (spot.half + off)
						local name = `{spot.kind} {spot.x}, {spot.z}, {off} off`
						t.ok(not Plan.isWater(at.X, at.Z), `{name}: water`)
						t.ok(not Plan.isBuilt(at.X, at.Z, 2), `{name}: something stands there`)
						t.ok(Plan.height(at.X, at.Z) < 1, `{name}: a hill`)
						t.ok(off < 2 or Plan.toRoad(at.X, at.Z) > 0, `{name}: on another road`)
						for _, tree in trees do
							t.ok((tree.x - at.X) ^ 2 + (tree.z - at.Z) ^ 2 > 3.5 ^ 2, `{name}: a tree`)
						end
						for _, camera in Plan.CAMERAS do
							t.ok((camera.x - at.X) ^ 2 + (camera.z - at.Z) ^ 2 > 12 ^ 2, `{name}: a film camera`)
						end
					end
				end
			end
		end
	end)

	t.test("there is always a way through, wider than the car", function()
		for _, spot in Rules.SPOTS do
			local across = Rules.across(spot)
			for _, side in if spot.kind == "Arm" then { -1, 1 } else { spot.side } do
				-- The middle of what is left open.
				local free = Vector3.new(spot.x, 3, spot.z) - across * side * (spot.half - Rules.GAP / 2)
				local car = CFrame.lookAlong(free, Rules.along(spot))
				if spot.kind == "Hauler" then
					t.ok(not Rules.touches(Rules.haulerAt(spot, 1) * CFrame.new(0, 3, 0), Rules.HAULER, car), `{spot.x}`)
					local mid = CFrame.lookAlong(Vector3.new(spot.x, 3, spot.z), Rules.along(spot))
					t.ok(Rules.touches(Rules.haulerAt(spot, 1) * CFrame.new(0, 3, 0), Rules.HAULER, mid), "and straight on is not it")
					t.ok(not Rules.touches(Rules.haulerAt(spot, 0) * CFrame.new(0, 3, 0), Rules.HAULER, mid), "waiting it is in nobody's way")
				else
					t.ok(spot.half * 2 - (Rules.armLong(spot) - 2) >= Rules.GAP - 0.01)
				end
			end
		end
	end)

	-- The real car (CarRide.luau) on the side that closes, at the last moment it may go off.
	local function meet(spot, speed, looks)
		local along, across = Rules.along(spot), Rules.across(spot)
		local side = spot.side or 1
		local far = Rules.least(spot) * math.max(speed, Rules.LEAST_PACE) + 1
		local from = Vector3.new(spot.x, 1.6, spot.z) - along * far + across * side * 3
		local car = Track.new(Track.flat, { world = world, cframe = CFrame.lookAlong(from, along), speed = speed })
		local free = -side * (spot.half - Rules.GAP / 2)
		local isHit = false
		while car.time < 6 do
			local at = car.cframe.Position
			local gone = (at - Vector3.new(spot.x, 0, spot.z)):Dot(along)
			if gone > 25 then
				break
			end
			-- They need 0.45 s to understand it.
			local lane = if looks and car.time > 0.45 then free else side * 3
			local goal = Vector3.new(spot.x, at.Y, spot.z) + along * (gone + 14 + speed * 0.25) + across * lane
			local to = car.cframe:PointToObjectSpace(goal)
			car.step({ go = true, steer = math.clamp(math.atan2(to.X, -to.Z) * 3.2, -1, 1) }, 1 / 60)
			if spot.kind == "Hauler" then
				local share = math.clamp((car.time - Rules.HAULER_TELL) / Rules.HAULER_GOES, 0, 1)
				isHit = isHit or Rules.touches(Rules.haulerAt(spot, share) * CFrame.new(0, 3, 0), Rules.HAULER, car.cframe)
			else
				local long = Rules.armLong(spot)
				local middle = Vector3.new(spot.x, 1.7, spot.z) + across * side * (spot.half + 2 - long / 2)
				isHit = isHit or (car.time > Rules.ARM_TELL + Rules.ARM_FALLS * 0.85 and Rules.touches(CFrame.fromMatrix(middle, across, Vector3.yAxis), Vector3.new(long, 3.4, 0.8), car.cframe))
			end
		end
		return isHit
	end
	t.test("the real car gets round it at any speed if somebody looks, and not if nobody does", function()
		for _, spot in Rules.SPOTS do
			for _, speed in { 60, 90, 120, 150, 185 } do
				t.ok(not meet(spot, speed, true), `{spot.kind} at {spot.x}, {speed}: looked, and was hit all the same`)
				t.ok(meet(spot, speed, false), `{spot.kind} at {spot.x}, {speed}: nobody looked`)
			end
		end
	end)

	t.test("it goes off in time to be seen, and only for somebody who can still do something", function()
		for _, spot in Rules.SPOTS do
			local fired = 0
			for _, way in { -1, 1 } do
				for speed = 40, 185, 5 do
					local vel = Rules.along(spot) * way * speed
					for far = 400, 0, -2 do
						local at = Vector3.new(spot.x, 2, spot.z) - Rules.along(spot) * way * far
						if Rules.mayFire(spot, at, vel) then
							fired += 1
							t.ok(far / speed >= Rules.least(spot) and far > 125, `{spot.x}: {far} studs before it at {speed}`)
						end
						t.ok(not Rules.mayFire(spot, at + Vector3.new(0, 12, 0), vel), "not in the air")
					end
				end
			end
			t.ok(fired > 0, `{spot.kind} at {spot.x}, {spot.z} never can`)
		end
	end)

	t.test("seldom: none on the first trip, at most one each way after that", function()
		t.eq(Rules.budget(1, 1, 0.5).out + Rules.budget(1, 1, 0.5).home, 0)
		local both, none = 0, 0
		for roll = 0, 0.99, 0.01 do
			local b = Rules.budget(2, 1, roll)
			t.ok(b.out <= 1 and b.home <= 1)
			both += if b.out + b.home == 2 then 1 else 0
			none += if b.out + b.home == 0 then 1 else 0
		end
		t.eq(none, 0)
		t.ok(both > 15 and both < 35, `{both}`)
	end)

	t.test("the truck: straight on is hit once, steering round it is a near miss, and it goes back", function()
		local spot = Rules.SPOTS[1]
		local function go(side)
			local s = setup()
			s.world.services.Workspace:SetAttribute("HuntChase", true)
			s.sit(s.players[1])
			local states = {}
			s.pass(spot, 1, 182, 90, side, function()
				states[s.trap("Hauler", 1):GetAttribute("State")] = true
			end)
			return s, states
		end
		local s, states = go(0)
		t.ok(states.Tell and states.Hit, "straight on")
		local lost = 100 - s.hull()
		t.ok(lost >= Rules.HAULER_HARM * 0.7 - 1 and lost <= Rules.HAULER_HARM + 1, `{lost}`)
		s.world.services.Workspace:SetAttribute("HuntChase", nil)
		s.world.run(14)
		t.eq(s.trap("Hauler", 1):GetAttribute("State"), "Rest")
		s, states = go(function(far)
			return if far < 90 then -5.2 * spot.side else 0
		end)
		t.ok(states.Out and not states.Hit, "round it")
		t.ok((s.car.model:GetAttribute("Close") or 0) >= 1, "and that was close")
	end)

	t.test("the barrier: down on the side the car is on, breakable only while it is down", function()
		local spot = Rules.SPOTS[3]
		local s = setup()
		s.world.services.Workspace:SetAttribute("HuntChase", true)
		s.sit(s.players[1])
		local model = s.trap("Arm", 1)
		local wasDown = 0
		t.eq(model.SignBoard.SurfaceGui.TextLabel.Text, Rules.PLAIN)
		local words = nil
		s.pass(spot, 1, 170, 90, 4, function()
			local count = 0
			for _, arm in model:GetChildren() do
				if arm.Name == "BarrierArm" and arm:HasTag("Breaks") then
					count += 1
					t.ok(arm.PrimaryPart.CFrame.Position.Z > spot.z, "their side")
				end
			end
			wasDown = math.max(wasDown, count)
			words = if model:GetAttribute("State") ~= "Rest" then model.SignBoard.SurfaceGui.TextLabel.Text else words
		end)
		t.eq(wasDown, 1)
		t.ok(table.find(Rules.WORDS, words), tostring(words))
		s.world.services.Workspace:SetAttribute("HuntChase", nil)
		s.world.run(10)
		t.eq(model:GetAttribute("State"), "Rest")
		t.eq(model.SignBoard.SurfaceGui.TextLabel.Text, Rules.PLAIN)
		for _, arm in model:GetChildren() do
			t.ok(not arm:HasTag("Breaks"))
		end
	end)

	t.test("a pole: through its prop and it blows, on the road it is left alone", function()
		local spot = Rules.POLES[1]
		local s = setup()
		s.world.services.Workspace:SetAttribute("HuntChase", true)
		s.sit(s.players[1])
		local model = s.trap("Pole", 1)
		s.pass(spot, 1, 60, 70, 0)
		t.eq(model:GetAttribute("State"), "Live", "straight down the road")
		t.ok(s.targets[model], "and it can be shot")
		s.pass(spot, 1, 60, 70, spot.side * (spot.half + 1))
		s.world.run(0.5)
		t.eq(model:GetAttribute("State"), "Blown")
		t.eq(s.targets[model], nil)
		-- It lies beside the road.
		local mast = model.Mast
		for _, up in { -11, 0, 11 } do
			local at = (mast.CFrame * CFrame.new(0, up, 0)).Position
			t.ok(Plan.toRoad(at.X, at.Z) > 3, `{at}`)
		end
		-- And shot.
		s = setup()
		s.world.services.Workspace:SetAttribute("HuntChase", true)
		s.sit(s.players[1])
		s.pass(spot, 1, 60, 70, 0)
		model = s.trap("Pole", 1)
		for _ = 1, Rules.POLE_HITS do
			s.targets[model](s.players[1], { much = 1, isWeak = false, kind = "Sidearm" })
		end
		s.world.run(Rules.POLE_CREAKS + 0.2)
		t.eq(model:GetAttribute("State"), "Blown")
	end)

	t.test("dazzled from home it has lost them too, and is told of it once", function()
		local Heli = world.load("src/shared/HeliRules")
		local heli = Heli.new(require("./support/random")(3), Vector3.new(-262, 3, 100), 1)
		heli.heat = 0.9
		heli.mode = "Lock"
		t.eq(Heli.blind(heli, 6), true)
		t.eq(Heli.blind(heli, 6), false)
		t.eq(heli.mode, "Rest")
		t.eq(Heli.stage(heli), 0)
		t.ok(heli.since < -3 and heli.deafUntil >= heli.clock + 6)
	end)

	t.test("blown up beside it the helicopter sees nothing for a while", function()
		local Heli = world.load("src/shared/HeliRules")
		local random = require("./support/random")
		local heli = Heli.new(random(2), Vector3.new(-262, 3, 100), 1)
		heli.heat = 0.8
		local hull = heli.hull
		t.ok(Heli.stun(heli))
		t.ok(heli.hull < hull and heli.heat == 0)
		local me = { key = 1, at = heli.at * Vector3.new(1, 0, 1), vel = Vector3.new(60, 0, 0), isCar = true, isHidden = false, isLoud = true }
		local locks = 0
		for _ = 1, Heli.STUN * 20 - 4 do
			for _, event in Heli.step(heli, 1 / 20, { preys = { me }, isAlone = true, isOver = false }) do
				locks += if event.kind == "Lock" then 1 else 0
			end
		end
		t.eq(locks, 0)
	end)
end
