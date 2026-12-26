--!nocheck
-- What EON learns from the crew's trips (src/shared/Habits.luau), in a day's rules
-- (HuntDay.luau), from day to day (Campaign.luau), and what it puts out there
-- (RoadBlocks.luau, server/EonReady.luau). A strike past a block is in
-- hunt_sortie.spec.luau, the big wall in hunt_wall.spec.luau.

local roblox = require("@lune/roblox")
local Habits = require("../src/shared/Habits")
local HuntDay = require("../src/shared/HuntDay")
local MapPlan = require("../src/shared/MapPlan")
local RoadBlocks = require("../src/shared/RoadBlocks")
local Random = require("./support/random")
local Roblox = require("./support/roblox")

local ALL = { "STRIKE", "RADAR", "COMMS" }

return function(t)
	local function newDay(mind, seed, crew)
		return HuntDay.new(Random(seed or 7), crew or 1, { mind = mind, hasRoads = true, number = 2 })
	end
	-- Found, with this many plugs in reach. Gives back what was said.
	local function find(day, count)
		day.nextAt = math.huge
		HuntDay.setTrace(day, 4)
		HuntDay.setTrace(day, count * 4)
		local said, eon, lost = {}, {}, nil
		for _, e in HuntDay.step(day, 0.01) do
			if e.kind == "Say" then
				table.insert(said, e.text)
			elseif e.kind == "Eon" then
				table.insert(eon, e.text)
			end
		end
		return table.concat(said, " "), eon
	end
	-- A whole trip that works.
	local function trip(day, count, way, first)
		day.nextAt = math.huge
		find(day, count)
		if not HuntDay.leave(day) then
			return false
		end
		HuntDay.road(day, way, false)
		for _, plug in { first, "COMMS", "RADAR", "STRIKE" } do
			HuntDay.pull(day, plug)
		end
		day.clock += 60
		HuntDay.home(day)
		return true
	end

	t.test("the same thing in a row counts up, something else starts at one", function()
		local mind = Habits.new()
		Habits.learn(mind, { road = "JUMP", count = 3 })
		Habits.learn(mind, { road = "JUMP", count = 2 })
		t.eq(Habits.times(mind, "road", "JUMP"), 2)
		t.eq(Habits.times(mind, "count", 2), 1)
		t.eq(Habits.times(mind, "count", 3), 0)
		Habits.forget(mind)
		t.eq(Habits.times(mind, "road", "JUMP"), 1)
		t.eq(mind.count, nil)
		Habits.read(mind, "JUMP JUMP 3 strike")
		t.eq(Habits.times(mind, "road", "JUMP"), 2)
		t.eq(Habits.times(mind, "count", 3), 1)
		t.eq(Habits.times(mind, "first", "STRIKE"), 1)
	end)

	t.test("whatever it has learned, there is a way round", function()
		for _, road in { "", "JUMP", "ROUND", "JUMP JUMP", "ROUND ROUND ROUND" } do
			for _, count in { "", "1", "2", "3", "1 1", "2 2", "3 3 3" } do
				for _, first in { "", "STRIKE", "EYES EYES", "COMMS" } do
					for _, plugs in { ALL, { "RADAR", "COMMS" }, { "STRIKE" }, { "COMMS" } } do
						local mind = Habits.new()
						Habits.read(mind, `{road} {count} {first}`)
						local prep = Habits.prepare(mind, plugs, true)
						t.ok(not (prep.shut and prep.watched), "one road at the most")
						t.ok(not prep.locked or #plugs >= 2, "another plug can be first")
						t.ok(not prep.count or #plugs >= 2, "another number can be had")
						t.ok(not prep.count or prep.count <= #plugs)
						if #plugs == 1 then
							t.eq(prep.count, nil)
							t.eq(prep.locked, nil)
						end
						t.eq(Habits.prepare(mind, plugs, false).shut, nil, "no block where there is one road")
					end
				end
			end
		end
	end)

	t.test("a road once is watched, twice it is shut, and trying it again keeps it shut", function()
		local mind = Habits.new()
		local day = newDay(mind)
		t.ok(trip(day, 1, "JUMP"))
		local _, eon = find(day, 2)
		t.eq(day.prep.watched, "JUMP")
		t.eq(#eon, 1, "it says so before anybody drives out")
		t.ok(HuntDay.leave(day))
		local guards = HuntDay.guards(day)
		t.eq(HuntDay.road(day, "JUMP", false), Habits.WATCHED_GUARDS)
		t.eq(HuntDay.guards(day), guards + 1)
		HuntDay.pull(day, "RADAR")
		day.clock += 60
		HuntDay.home(day)

		Habits.read(mind, "JUMP JUMP")
		day = newDay(mind)
		local said = find(day, 1)
		t.eq(day.prep.shut, "JUMP")
		t.ok(string.find(said, "The short bridge is blocked, go round.", 1, true), said)
		HuntDay.leave(day)
		t.eq(HuntDay.road(day, "JUMP", true), Habits.WARNED_GUARDS)
		t.eq(HuntDay.road(day, "ROUND", false), 0, "it has them already")
		HuntDay.pull(day, "RADAR")
		day.clock += 60
		HuntDay.home(day)
		t.eq(Habits.times(mind, "road", "JUMP"), 3, "driving up to it is doing it again")

		day = newDay(mind)
		find(day, 1)
		HuntDay.leave(day)
		t.eq(HuntDay.road(day, "ROUND", false), 0, "the other road costs nothing")
		HuntDay.pull(day, "COMMS")
		day.clock += 60
		HuntDay.home(day)
		t.eq(Habits.times(mind, "road", "JUMP"), 0, "and the first one is free again")
		t.eq(Habits.times(mind, "road", "ROUND"), 1)
	end)

	t.test("as many as last time: one is sealed. A third time and it runs", function()
		local mind = Habits.new()
		Habits.read(mind, "3")
		local day = newDay(mind)
		local _, eon = find(day, 3)
		t.eq(#eon, 1, table.concat(eon, " / "))
		t.ok(string.find(eon[1], "sealed"), eon[1])
		HuntDay.leave(day)
		t.eq(day.allowed, 2)

		Habits.read(mind, "3 3")
		day = newDay(mind)
		find(day, 3)
		local place = day.site
		t.eq(HuntDay.leave(day), false)
		t.eq(day.stage, "Hold")
		t.eq(day.trace, 2, "the trail is still warm")
		t.ok(day.site ~= place)
		local lost
		for _, e in HuntDay.step(day, 0.01) do
			lost = if e.kind == "Lost" then e else lost
		end
		t.eq(lost.isKept, true, "nobody is put anywhere")
		t.eq(day.stats.caught, 1)
		find(day, 2)
		t.ok(HuntDay.leave(day), "two is fine")
		t.eq(day.allowed, 2)
	end)

	t.test("always at once: more guards, then it runs. Waiting for a second is the way round", function()
		local mind = Habits.new()
		Habits.read(mind, "1")
		local day, free = newDay(mind), newDay(Habits.new())
		find(day, 1)
		find(free, 1)
		HuntDay.leave(day)
		HuntDay.leave(free)
		t.eq(HuntDay.guards(day), HuntDay.guards(free) + Habits.RUSH_GUARDS)
		t.eq(day.allowed, 1)
		Habits.read(mind, "1 1")
		day = newDay(mind)
		find(day, 1)
		t.eq(HuntDay.leave(day), false)
		find(day, 2)
		t.ok(HuntDay.leave(day))
	end)

	t.test("the plug they always take first is locked until another is out", function()
		local mind = Habits.new()
		Habits.read(mind, "STRIKE")
		local day = newDay(mind)
		find(day, 2)
		HuntDay.leave(day)
		t.eq(HuntDay.pull(day, "STRIKE"), false)
		t.ok(HuntDay.pull(day, "RADAR"))
		t.ok(HuntDay.pull(day, "STRIKE"))
		day.clock += 60
		HuntDay.home(day)
		t.eq(Habits.times(mind, "first", "RADAR"), 1)
		-- One left: nothing is held against it.
		Habits.read(mind, "VOICE 1 1")
		find(day, 1)
		t.eq(HuntDay.locked(day), nil)
		t.ok(HuntDay.leave(day))
		t.ok(HuntDay.pull(day, "COMMS"))
	end)

	t.test("it learns from what works: not from a slow crew, a broken base or a lost core", function()
		for _, case in { { slow = 400 }, { base = 30 }, { isLost = true } } do
			local mind = Habits.new()
			local day = newDay(mind)
			find(day, 1)
			HuntDay.leave(day)
			HuntDay.road(day, "JUMP", false)
			HuntDay.pull(day, "STRIKE")
			day.clock += case.slow or 60
			day.base = case.base or 100
			if case.isLost then
				HuntDay.coreLost(day)
			else
				HuntDay.home(day)
			end
			t.eq(next(mind), nil)
		end
		local mind = Habits.new()
		Habits.read(mind, "JUMP JUMP 3")
		local day = newDay(mind)
		find(day, 1)
		HuntDay.leave(day)
		HuntDay.coreLost(day)
		t.eq(Habits.times(mind, "road", "JUMP"), 1, "and a lost core sets it back")
		t.eq(mind.count, nil)
	end)

	t.test("home with nothing teaches it nothing", function()
		local mind = Habits.new()
		local day = newDay(mind)
		find(day, 1)
		HuntDay.leave(day)
		HuntDay.road(day, "JUMP", false)
		HuntDay.home(day)
		t.eq(next(mind), nil)
		t.ok(HuntDay.leave(day), "and they can go again")
		t.eq(day.posted, 0)
	end)

	t.test("no more guards than a crew can take, however much it has learned", function()
		for crew = 1, 4 do
			local mind = Habits.new()
			Habits.read(mind, "JUMP JUMP JUMP 1 HANDS")
			local day = newDay(mind, 7, crew)
			find(day, 1)
			HuntDay.leave(day)
			HuntDay.road(day, "JUMP", true)
			t.eq(day.posted, math.min(Habits.RUSH_GUARDS + Habits.WARNED_GUARDS, Habits.most(crew)))
		end
	end)

	t.test("from day to day: it remembers, a lost day clears it, but not one it won by knowing them", function()
		local world = Roblox.new(".")
		local Campaign = world.load("src/shared/Campaign")
		local game_ = Campaign.new(Random(3))
		Campaign.nextDay(game_)
		Habits.read(game_.mind, "JUMP 3")
		Campaign.finish(game_, true, 80, {}, 0, 1, 0)
		t.eq(Habits.times(game_.mind, "road", "JUMP"), 1)
		Campaign.finish(game_, false, 80, {}, 0, 1, 2)
		t.eq(Habits.times(game_.mind, "count", 3), 1)
		Campaign.finish(game_, false, 0, {}, 0, 1, 0)
		t.eq(next(game_.mind), nil)
		t.eq(next(Campaign.new(Random(3)).mind), nil, "a new game knows nothing")
	end)

	t.test("what it says fits the two lines there are, and never a dash", function()
		for _, road in { "JUMP", "ROUND" } do
			for _, kind in { "First", "Runner" } do
				for site = 1, 3 do
					local mind = Habits.new()
					Habits.read(mind, `{road} {road}`)
					local day = HuntDay.new(Random(5), 1, { mind = mind, hasRoads = true, kind = kind })
					day.site = site
					local said, eon = find(day, 1)
					t.ok(#said <= 78, `{#said}: {said}`)
					for _, text in { said, eon[1] } do
						t.ok(not string.find(text, "[\u{2013}\u{2014}]"), text)
					end
				end
			end
		end
	end)

	-- THE ROADS ---------------------------------------------------------------------------

	t.test("which way a car goes over the water, along each road", function()
		for name, two in MapPlan.ROUTES do
			for index, wanted in { "JUMP", "ROUND" } do
				local way
				for _, p in MapPlan.smooth(two[index], 30, 4) do
					way = RoadBlocks.over(p.x, p.z) or way
				end
				t.eq(way, wanted, name)
			end
		end
	end)

	t.test("a block stands on its own road, out of sight of the other one, and has seen nobody at the fork", function()
		for name, two in MapPlan.ROUTES do
			for index, way in { "JUMP", "ROUND" } do
				local spot = RoadBlocks.SPOTS[name][way]
				local function nearest(route)
					local best = math.huge
					for _, p in MapPlan.smooth(route, 30, 2) do
						best = math.min(best, math.sqrt((p.x - spot.x) ^ 2 + (p.z - spot.z) ^ 2))
					end
					return best
				end
				t.ok(nearest(two[index]) < 3, `{name} {way}: on the road`)
				t.ok(nearest(two[3 - index]) > spot.reach + 8, `{name} {way}: {nearest(two[3 - index])} from the other`)
				t.ok(not RoadBlocks.isSeen(spot, 0, 50) and not RoadBlocks.isSeen(spot, MapPlan.YARD.x1 - 1, 73), "not from the yard")
				-- A car that missed the jump starts again further back than this.
				t.ok(spot.reach + 16 < MapPlan.RUN, "and not where the car is put back")
			end
		end
	end)

	t.test("a block shuts the whole way, stands in nothing, and is gone without a trace", function()
		local world = Roblox.new(".")
		local workspace = world.services.Workspace
		workspace:SetAttribute("WideMap", true)
		world.useModels("Props")
		world.useModels("Rocket")
		world.stubs["src/server/Hazards"] = {}
		world.stubs["src/server/Ranks"] = { cleared = function() end }
		world.stubs["src/server/Upgrades"] = { has = function()
			return false
		end }
		world.load("src/server/Outside").build()
		world.load("src/server/PowerPlant").build()
		world.load("src/server/LaunchSite").build()
		world.load("src/server/SortieSites").build()
		local solids = {}
		for _, item in workspace:GetDescendants() do
			if item:IsA("BasePart") and item.CanCollide and item.CFrame.Position.Y + item.Size.Y / 2 > 0.6 and item.Name ~= "SortieRamp" then
				table.insert(solids, item)
			end
		end
		local EonReady = world.load("src/server/EonReady")
		local function box(p)
			local s = p.Size / 2
			local r, u, l = p.CFrame.RightVector, p.CFrame.UpVector, p.CFrame.LookVector
			local x = math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z
			local z = math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
			local at = p.CFrame.Position
			return at.X - x, at.X + x, at.Z - z, at.Z + z
		end
		for name, ways in RoadBlocks.SPOTS do
			for way, spot in ways do
				local count = #workspace:GetDescendants()
				local model = EonReady.build(workspace, spot)
				t.ok(#workspace:GetDescendants() - count < 60, "a handful of things")
				local across, high = {}, 0
				for _, p in model:GetDescendants() do
					if p:IsA("BasePart") and p.CanCollide then
						local x0, x1, z0, z1 = box(p)
						for _, other in solids do
							if other.Name == "Barrier" then
								continue
							end
							local a0, a1, b0, b1 = box(other)
							t.ok(x1 <= a0 or x0 >= a1 or z1 <= b0 or z0 >= b1, `{name} {way}: {p.Name} stands in {other.Name} at {other.CFrame.Position}`)
						end
						if p.Name == "Container" then
							high = math.max(high, p.CFrame.Position.Y + p.Size.Y / 2)
							table.insert(across, if way == "JUMP" or name ~= "KEYS" then { z0 - spot.z, z1 - spot.z } else { x0 - spot.x, x1 - spot.x })
						end
					end
				end
				-- The car is 7.9 wide: nothing gets by on the ramp or into the bridge.
				t.ok(across[1][1] < -10 and across[1][2] > 10, `{name} {way}: {across[1][1]} to {across[1][2]}`)
				t.ok(high > 17.5, "too high to hop")
				model:Destroy()
				t.eq(#workspace:GetDescendants(), count)
			end
		end
	end)

	t.test("a block waits until nobody is there, and beats faster once it has seen the car", function()
		local world = Roblox.new(".")
		world.services.Workspace:SetAttribute("WideMap", true)
		local EonReady = world.load("src/server/EonReady")
		local V = roblox.Vector3
		local road = EonReady.open(world.services.Workspace, "FUEL", "JUMP")
		local far = V.new(0, 3, 50)
		EonReady.step(road, far, false, false, function()
			return false
		end)
		t.eq(road.block, nil)
		local function isFree()
			return true
		end
		EonReady.step(road, far, false, false, isFree)
		t.ok(road.block, "there now")
		local way, isSeen = EonReady.step(road, V.new(-250, 3, 73), true, false, isFree)
		t.eq(way, nil, "the fork is far enough")
		way, isSeen = EonReady.step(road, V.new(-292, 3, 73), true, false, isFree)
		t.eq(way, "JUMP")
		t.eq(isSeen, true)
		-- Round by the bridge after all.
		t.eq((EonReady.step(road, V.new(-370, 3, 214), true, false, isFree)), nil)
		way, isSeen = EonReady.step(road, V.new(-410, 3, 214), true, true, isFree)
		t.eq(way, "ROUND")
		t.eq(isSeen, false)
		t.eq((EonReady.step(road, V.new(-420, 3, 214), true, true, isFree)), nil, "once")
		EonReady.close(road)
		t.eq(world.services.Workspace:FindFirstChild("RoadBlock"), nil)
	end)
end
