--!nocheck
-- The nine small places EON hides in (src/shared/HidePlaces.luau): that each stands free
-- on the wide map, and the rules by which EON goes from one to the next
-- (src/shared/Search.luau and Catch.luau).

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local newRandom = require("./support/random")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local Strike = require("./support/strike")

local function apart(a, b, margin)
	local way = b.CFrame.Position - a.CFrame.Position
	if way.Magnitude > (a.Size.Magnitude + b.Size.Magnitude) / 2 + margin then
		return true
	end
	local function reach(p, axis)
		local s = p.Size / 2
		return math.abs(p.CFrame.RightVector:Dot(axis)) * s.X + math.abs(p.CFrame.UpVector:Dot(axis)) * s.Y + math.abs(p.CFrame.LookVector:Dot(axis)) * s.Z
	end
	for _, p in { a, b } do
		for _, axis in { p.CFrame.RightVector, p.CFrame.UpVector, p.CFrame.LookVector } do
			if math.abs(way:Dot(axis)) > reach(a, axis) + reach(b, axis) + margin then
				return true
			end
		end
	end
	return false
end

return function(t)
	if not Strike.IS_WIDE then
		return -- they stand on the wide map only (ROGUE_WIDE=1)
	end
	local world = Pretend.new(".")
	world.services.Workspace:SetAttribute("WideMap", true)
	world.useModels("Props")
	world.useModels("Rocket")
	for _, name in { "Hazards", "Nest", "Sidearm", "Credits" } do
		world.stubs[`src/server/{name}`] = {}
	end
	world.stubs["src/server/Ranks"] = { cleared = function() end }
	world.stubs["src/server/Upgrades"] = { has = function()
		return false
	end }
	local workspace = world.services.Workspace
	local Plan = world.load("src/shared/MapPlan")
	local Rules = world.load("src/shared/NestRules")
	local Places = world.load("src/shared/HidePlaces")
	local PlugHide = world.load("src/shared/PlugHide")
	local Search = world.load("src/shared/Search")
	local Catch = world.load("src/shared/Catch")
	local Hideouts = world.load("src/shared/Hideouts")
	world.load("src/server/Outside").build()
	world.load("src/server/PowerPlant").build()
	world.load("src/server/LaunchSite").build()
	world.load("src/server/SortieSites").build()
	local extras = world.new("Folder", "Extras")
	extras.Parent = workspace
	world.load("src/server/Sneak").build(extras)
	world.load("src/server/Convoy").build(extras)

	local function gather()
		local list = {}
		for _, item in workspace:GetDescendants() do
			if item:IsA("BasePart") and item.CanCollide and item.Name ~= "Barrier" and item.Name ~= "SortieRamp" then
				local tall = item.CFrame.Position.Y + item.Size.Y / 2
				if tall > 0.6 and item.CFrame.Position.Y - item.Size.Y / 2 < 20 then
					table.insert(list, item)
				end
			end
		end
		return list
	end
	local around = gather()
	local HideSites = world.load("src/server/HideSites")
	HideSites.build(workspace)
	local own = {}
	for _, item in gather() do
		if item:IsDescendantOf(workspace.HidePlaces) then
			table.insert(own, item)
		end
	end
	local function box(at, size)
		return { CFrame = at, Size = size }
	end

	t.test("they are built, and nothing of them stands in anything else", function()
		t.ok(#own > 60, `{#own} solid things`)
		for _, p in own do
			for _, other in around do
				-- Its foot may stand in the ground, not in a house.
				t.ok(apart(p, other, -0.3), `{p.Parent.Name}.{p.Name} at {p.CFrame.Position} is in {other.Parent.Name}.{other.Name} at {other.CFrame.Position}`)
			end
		end
	end)

	t.test("none is on a road, in the water or on a runway", function()
		for _, road in Plan.ROADS do
			for _, p in Plan.smooth(road.points, road.bend or 0, 6) do
				local lane = box(CFrame.new(p.x, 5, p.z), Vector3.new(road.wide - 3, 9, road.wide - 3))
				for _, item in own do
					t.ok(apart(lane, item, 0), `{item.Parent.Name}.{item.Name} at {item.CFrame.Position} is on the {road.name}`)
				end
			end
		end
		for _, place in Places.LIST do
			for right = -Places.WIDE, Places.WIDE, 4 do
				for ahead = -6, Places.FRONT, 4 do
					local x, z = Places.spot(place.x, place.z, place.degrees, right, ahead)
					t.ok(not Plan.isWater(x, z), `{place.name} at {x}, {z} is water`)
					t.ok(Plan.height(x, z) < 0.6, `{place.name} at {x}, {z} is a hill`)
				end
			end
			for _, p in own do
				local at = p.CFrame.Position
				t.ok(not Plan.isWater(at.X, at.Z), `{p.Parent.Name}.{p.Name} at {at} is over water`)
			end
			t.ok(not Plan.isWater(place.mast.x, place.mast.z) and Plan.height(place.mast.x, place.mast.z) < 0.6, `{place.name}: the mast`)
		end
	end)

	for _, place in Places.LIST do
		t.test(`{place.name}: room for the machine, its guards, the boxes and a car at the mast`, function()
			local frame = Rules.frame(place)
			local near = {}
			for _, list in { around, own } do
				for _, p in list do
					if (p.CFrame.Position - frame.Position).Magnitude < 90 + p.Size.Magnitude / 2 and p.Name ~= "HideShutter" then
						table.insert(near, p)
					end
				end
			end
			for _, one in Rules.boxes(place) do
				if one.name ~= "ARM" and not string.find(string.lower(one.name), "cover") then
					for _, p in near do
						t.ok(p.Name == "HideCover" or apart(box(one.at, one.size), p, 0.1), `{one.name} is in {p.Name}`)
					end
				end
			end
			for _, p in near do
				t.ok(p.Name == "HideCover" or apart(box(frame * CFrame.new(-1.5, 3, -8), Vector3.new(19, 5, 10)), p, 0), `{p.Name} is before the plugs`)
			end
			for slot = 1, Rules.MOST do
				for clock = 0, 60, 0.6 do
					local at = frame * Rules.pose(slot, clock)
					for _, p in near do
						t.ok(apart(box(CFrame.new(at), Vector3.new(3, 1.4, 3)), p, 0), `guard {slot} in {p.Name} at {frame:PointToObjectSpace(at)}`)
					end
				end
			end
			local free = 0
			for _, spot in PlugHide.SMALL.spots do
				local at = frame * CFrame.new(spot.x, 0, spot.z) * CFrame.Angles(0, math.rad(spot.turn), 0)
				local isFree = true
				for _, p in near do
					isFree = isFree and apart(box(at * CFrame.new(0, 3.9, 0), Vector3.new(6, 6, 5)), p, 0) and apart(box(at * CFrame.new(0, 2.8, -4.5), Vector3.new(4, 4, 5)), p, 0)
				end
				free += if isFree then 1 else 0
			end
			t.ok(free >= 6, `{free} spots for a box`)
			-- Somebody can drive at the mast, from one side at least.
			local mast = Vector3.new(place.mast.x, 3, place.mast.z)
			local ways = 0
			for turn = 0, 345, 15 do
				local lane = box(CFrame.new(mast) * CFrame.Angles(0, math.rad(turn), 0) * CFrame.new(0, 0, -20), Vector3.new(9, 4, 44))
				local isFree = true
				for _, p in near do
					isFree = isFree and apart(lane, p, 0)
				end
				ways += if isFree then 1 else 0
			end
			t.ok(ways >= 2, `{ways} ways to ram it`)
		end)
	end

	t.test("the convoy does not touch them", function()
		local convoy = Hideouts.newConvoy(1)
		for along = 0, Hideouts.LOOP, 4 do
			local body = box(Hideouts.onRoad(convoy, along) * CFrame.new(0, 7.5, 0.6), Vector3.new(18, 13, 8.6))
			for _, p in own do
				t.ok(apart(body, p, 0), `{p.Name} at {p.CFrame.Position}`)
			end
		end
	end)

	-- THE RULES --------------------------------------------------------------------------

	t.test("it never stays where it was, and always has somewhere to go", function()
		local random = newRandom(5)
		local been = {}
		for index, site in Search.SITES do
			for _, wantsBig in { true, false } do
				local to = Search.next(random, index, been, wantsBig)
				t.ok(to ~= index)
				t.ok(not wantsBig or not Search.SITES[to].small)
			end
			local after = Search.after(random, index, been)
			t.ok((Search.SITES[after].small == nil) == (site.small ~= nil))
			if site.small then
				local flee = Search.SITES[Search.flee(random, index, been)]
				-- The bridges stand, so it may cross the water, or it would only go to and fro.
				t.ok(flee.small and flee ~= site, `{site.name} to {flee.name}`)
				t.ok(math.sqrt((flee.x - site.x) ^ 2 + (flee.z - site.z) ^ 2) < 700, `{site.name} to {flee.name} is too far to go after it`)
			end
		end
		for _ = 1, 20 do
			t.eq(Search.SITES[Search.first(random, been, 1)].bank, "Near")
		end
	end)

	t.test("it is always in the circle, which only shrinks until it moves", function()
		for seed = 1, 40 do
			local random = newRandom(seed * 31)
			for index, site in Search.SITES do
				local fix = nil
				for dots = 1, 12 do
					local before = fix
					fix = Search.tighten(random, fix, index, dots)
					t.ok(Search.isInside(fix, site), `{site.name} at {dots}`)
					t.ok(not before or fix.r <= before.r)
				end
				local to = Search.next(random, index, {}, false)
				local wide = Search.widen(random, fix, to)
				t.ok(wide.r > fix.r and Search.isInside(wide, Search.SITES[to]))
				t.ok(not table.find(Search.out(wide, Search.SITES[to].hear, true), to))
			end
		end
	end)

	t.test("the mast: a car breaks it at once, bullets take five, and time runs out", function()
		local it = Catch.new(1, 0, 0)
		t.eq(Catch.step(it, 0.1, 200, true), nil)
		t.ok(not Catch.ram(it, 2, 60), "it does not stand up yet")
		t.eq(Catch.step(it, 0.1, 80, true), "Sends")
		t.ok(not Catch.ram(it, 2, 5) and not Catch.ram(it, 30, 60))
		t.ok(Catch.ram(it, 5, 60))
		t.eq(it.stage, "Stuck")
		it = Catch.new(2, 0, 0)
		Catch.step(it, 0.1, 80, true)
		for _ = 1, 4 do
			t.ok(not Catch.hit(it))
		end
		t.ok(Catch.hit(it))
		it = Catch.new(2, 0, 0)
		Catch.step(it, 0.1, 80, true)
		t.eq(Catch.step(it, Catch.SECONDS + 1, 80, true), "Gone")
		t.eq(Catch.step(Catch.new(2, 0, 2), 0.1, 80, false), "Stuck", "it has run often enough")
	end)

	-- PLAYED, on the real strike server -----------------------------------------------------

	local function trip(small, runs)
		local s = Strike.setup(1, { isWide = true })
		s.known = false
		local options
		function options(index, count)
			local site
			for _, one in Search.SITES do
				site = if one.small == index then one else site
			end
			return {
				part = site.part,
				small = index,
				runs = count,
				plugs = function() return s.plugs end,
				allowed = function() return 1 end,
				guards = function() return 1 end,
				wakes = function() return 0 end,
				chasers = function() return 1 end,
				onLeave = function() return true end,
				onPull = function(plug)
					table.insert(s.log, `pull {plug}`)
					return true
				end,
				onHome = function() table.insert(s.log, "home") end,
				onLost = function() table.insert(s.log, "lost") end,
				say = function(text) table.insert(s.said, text) end,
				isKnown = function() return s.known end,
				middle = function() return { x = site.x + 40, z = site.z } end,
				onRan = function() s.hasRun = true end,
			}
		end
		s.options = options
		s.Sortie.hunt(options(small, runs or 0))
		s.world.run(0.5)
		s.sit(s.players[1])
		s.root = s.car.model.PrimaryPart
		-- Not where the old spots are moved to (support/strike.luau).
		function s.near(index, ahead)
			local place = Places.LIST[index]
			local x, z = Places.spot(place.x, place.z, place.degrees, 0, ahead)
			s.root.CFrame = CFrame.new(x, 3, z)
			for _, player in s.seated do
				player.Character:PivotTo(s.root.CFrame)
			end
			s.world.run(0.2)
		end
		return s
	end
	local PUMPS, TUNNEL, FERRY = 2, 4, 7

	t.test("a trip: only a circle at first, then the mast, one plug, and home", function()
		local s = trip(PUMPS)
		s.near(TUNNEL, 60)
		local data = s.data()
		t.ok(data.hasLeft and data.isLost and data.part == "NEAR" and not data.mission and not data.ramp, "it gives nothing away")
		t.eq(data.at.x, Places.LIST[PUMPS].x + 40)
		s.known = true
		s.near(PUMPS, 60)
		data = s.data()
		t.eq(data.mission and data.mission.step, "Sends")
		t.eq(s.flying(), 0, "no guards yet")
		local mast = Places.LIST[PUMPS].mast
		s.root.CFrame = CFrame.new(mast.x + 12, 3, mast.z)
		s.world.run(0.1)
		s.root.AssemblyLinearVelocity = Vector3.new(-60, 0, 0)
		s.root.CFrame = CFrame.new(mast.x - 12, 3, mast.z)
		s.world.run(0.1)
		s.root.AssemblyLinearVelocity = Vector3.zero
		data = s.data()
		t.eq(data.mission.step, "Stuck", "fast enough to pass it between two steps, and still a hit")
		s.world.run(3)
		t.ok(s.flying() > 0, "now they come")
		s.leaveCar(s.players[1])
		s.shootAll()
		s.world.run(1)
		s.frame = Rules.frame(Places.LIST[PUMPS])
		t.ok(s.pull("RADAR"), "one plug")
		s.world.run(0.3)
		t.eq(s.data().pulled, 1)
		t.ok(s.take(), "the core")
		s.sit(s.players[1])
		s.leaveCar(s.players[1])
		s.loadCar()
		s.sit(s.players[1])
		s.root.CFrame = Strike.HOME
		s.world.run(1)
		t.ok(table.find(s.log, "home"), table.concat(s.log, ", "))
		t.eq(s.data(), nil)
	end)

	t.test("a trip: too late, and they go straight on to the next place", function()
		local s = trip(PUMPS)
		s.known = true
		s.near(PUMPS, 60)
		s.world.run(Catch.SECONDS + Catch.ALONE + 2, 0.1)
		t.ok(s.hasRun, "it got out")
		s.Sortie.follow(s.options(TUNNEL, 1))
		s.world.run(0.3)
		local data = s.data()
		t.ok(data and data.hasLeft, "still the same trip")
		t.eq(data.at.x, Places.LIST[TUNNEL].x)
		t.eq(data.mission.step, "Waits")
		s.near(TUNNEL, 60)
		t.eq(s.data().mission.step, "Sends")
		-- Out of the car, and five bullets.
		s.leaveCar(s.players[1])
		s.shootAll()
		t.eq(s.data().mission.step, "Stuck")
		-- The third time it has nowhere to go.
		s = trip(FERRY, Catch.RUNS)
		s.known = true
		s.near(FERRY, 60)
		t.eq(s.data().mission.step, "Stuck")
	end)

	t.test("a trip: they go home without having found it, and it is still there", function()
		local s = trip(TUNNEL)
		s.near(FERRY, 60)
		t.ok(s.data().hasLeft)
		s.root.CFrame = Strike.HOME
		s.players[1].Character:PivotTo(Strike.HOME)
		s.world.run(5)
		t.ok(table.find(s.log, "home"))
		t.eq(s.data().hasLeft, false)
	end)
end
