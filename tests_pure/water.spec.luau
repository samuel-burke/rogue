--!nocheck
-- Falling into the river (src/shared/River.luau, src/server/River.luau, and what
-- Sortie.luau makes of it): nobody is put back any more. That a swimmer can always get
-- out, that the ladders are in nobody's way, that the car goes to a bank where its people
-- are, and that the core is never lost in there. How it swims, looks and sounds needs
-- Studio. How the car and the truck go down is in car.spec.luau and truck.spec.luau.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Strike = require("./support/strike")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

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
	local River = world.load("src/shared/River")
	local Places = world.load("src/shared/HidePlaces")
	local Blocks = world.load("src/shared/RoadBlocks")
	local CarHurt = world.load("src/shared/CarHurt")

	-- THE RULES ----------------------------------------------------------------------------

	-- Every spot a swimmer can be at, 2 studs apart.
	local function swim(visit)
		for _, r in River.POOLS do
			for x = r.x0 + 2, r.x1 - 2, 2 do
				for z = r.z0 + 2, r.z1 - 2, 2 do
					visit(x, z)
				end
			end
		end
	end

	t.test("wherever you are in the water, a ladder is a short swim away", function()
		local worst, where, count, over = 0, "", 0, 0
		swim(function(x, z)
			local _, far = River.nearest(x, z)
			count += 1
			over += if far > 35 then 1 else 0
			if far > worst then
				worst, where = far, `{x}, {z}`
			end
		end)
		t.ok(count > 10000, `{count}`)
		t.ok(worst < 40, `{worst} studs at {where}`)
		t.ok(over / count < 0.01, `{over} of {count} are over 35`)
	end)

	t.test("both banks have one close by, at every jump and every bridge", function()
		for name, jump in Plan.JUMPS do
			for _, edge in { jump.near, jump.far } do
				for _, side in { -1, 1 } do
					local _, far = River.nearest(edge.x, edge.z + side * 25, Places.bank(edge.x + (if edge == jump.near then -1 else 1) * math.sign(jump.far.x - jump.near.x) * 6, edge.z))
					t.ok(far < 8, `{name} at {edge.x}: {far}`)
				end
			end
		end
		for _, bridge in Plan.BRIDGES do
			local r = bridge.lane
			for _, at in if bridge.isAlongX then { { r.x0, r.z0 }, { r.x0, r.z1 }, { r.x1, r.z0 }, { r.x1, r.z1 } } else { { r.x0, r.z0 }, { r.x0, r.z1 }, { r.x1, r.z0 }, { r.x1, r.z1 } } do
				local least = math.huge
				for _, ladder in River.LADDERS do
					least = math.min(least, math.sqrt((ladder.x - at[1]) ^ 2 + (ladder.z - at[2]) ^ 2))
				end
				t.ok(least < 18, `{bridge.name} at {at[1]}, {at[2]}: {least}`)
			end
		end
	end)

	t.test("on foot everybody gets to every bank from every bank", function()
		-- Across the river and the canal, a swim that does not hurt.
		for _, pair in { { "Near", "West" }, { "Near", "East" } } do
			local least = math.huge
			for _, a in River.LADDERS do
				for _, b in River.LADDERS do
					if a.bank == pair[1] and b.bank == pair[2] then
						local ax, az = River.foot(a)
						local bx, bz = River.foot(b)
						least = math.min(least, math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2))
					end
				end
			end
			t.ok(least < 60, `{pair[2]}: {least}`)
		end
		-- And from a jump itself, at 16 studs a second, in less than the cold leaves.
		for name, jump in Plan.JUMPS do
			local x, z = (jump.near.x + jump.far.x) / 2, jump.near.z
			for _, bank in { Places.bank(jump.near.x, z), if x < 0 then "West" else "East" } do
				local _, far = River.nearest(x, z, bank)
				t.ok(far / 16 < River.COLD_AFTER - 5, `{name} to {bank}: {far}`)
			end
		end
	end)

	t.test("the current is gentle, goes along the water, and lets go by a ladder", function()
		local most = 0
		swim(function(x, z)
			local fx, fz = River.flow(x, z)
			local speed = math.sqrt(fx * fx + fz * fz)
			most = math.max(most, speed)
			local _, far = River.nearest(x, z)
			t.ok(far > 3.2 or speed < 0.2, `{x}, {z}`)
		end)
		t.ok(most > 3.5 and most <= River.SPEED + 0.01, `{most}`)
		-- Whoever only floats is not carried into a wall for long: it goes on, or it stops.
		for _, from in { { -370, 80 }, { -370, 330 }, { 176, 20 }, { 176, 80 }, { 160, 140 } } do
			local x, z = from[1], from[2]
			local closest = math.huge
			for _ = 1, 37 * 10 do
				local fx, fz = River.flow(x, z)
				x, z = x + fx / 10, z + fz / 10
				t.ok(Plan.isWater(x, z), `out of it at {x}, {z}`)
				closest = math.min(closest, select(2, River.nearest(x, z)))
			end
			t.ok(closest < 35)
		end
		local fx, fz = River.flow(0, 0)
		t.ok(fx == 0 and fz == 0, "on land")
	end)

	t.test("swimming against a ladder takes hold of it, swimming past it does not", function()
		local River = world.load("src/shared/River")
		for _, ladder in River.LADDERS do
			local x, z = ladder.x + ladder.outX * (ladder.reach + 3.6), ladder.z + ladder.outZ * (ladder.reach + 3.6)
			t.eq(River.isReaching(x, z, -ladder.outX, -ladder.outZ), true)
			t.eq(River.isReaching(x, z, ladder.outX, ladder.outZ), false)
			t.eq(River.isReaching(x, z, ladder.outZ, ladder.outX), false)
			-- Where a flat body really stops: with its middle 5.1 from the bank.
			t.eq(River.isReaching(x + ladder.outX * 2.1, z + ladder.outZ * 2.1, -ladder.outX, -ladder.outZ), true)
			local gx, gz, own = River.grip(x + ladder.outX * 2.1 + ladder.outZ * 3, z + ladder.outZ * 2.1 + ladder.outX * 3)
			t.eq(own, ladder)
			t.ok(math.abs((gx - ladder.x) * ladder.outX + (gz - ladder.z) * ladder.outZ - ladder.reach - 4.6) < 0.01, "on the rungs")
			t.ok(math.abs((gx - ladder.x) * ladder.outZ) + math.abs((gz - ladder.z) * ladder.outX) < 1.5, "not beside them")
			t.eq(River.isReaching(x + ladder.outX * 6, z + ladder.outZ * 6, -ladder.outX, -ladder.outZ), false)
		end
	end)

	t.test("the cold: 12 seconds for nothing, then slowly, and it always ends", function()
		local health, cold, clock, first = 100, 0, 0, nil
		while health > 0 and clock < 100 do
			local hurts
			cold, hurts = River.chill(cold, true, 0.1)
			health -= hurts
			clock += 0.1
			first = first or (hurts > 0 and clock or nil)
		end
		t.ok(first > 11.8 and first < 12.3, `{first}`)
		t.ok(clock > 30 and clock < 34, `{clock}`)
		-- Even with what a body mends by itself.
		t.ok(River.COLD_HURTS > 2)
		-- It goes away on land, and comes no quicker for having been there.
		local after = River.chill(12, false, 2)
		t.eq(after, 6)
		t.eq(select(2, River.chill(3, false, 1)), 0)
	end)

	t.test("a car goes nose down, floats, and is under before it is washed up", function()
		local low = River.FLOOR + 1.9
		local last = River.CAR_IN
		for tick = 0, River.WASHES_UP * 60 do
			local y, nose = River.sinks(tick / 60, River.CAR_IN, low)
			t.ok(math.abs(y - last) < 0.5, `a jerk at {tick / 60}`)
			t.ok(nose >= 0 and nose <= 35)
			-- Its nose is never under the bed, and its people get out where there is air.
			t.ok(y - math.sin(math.rad(nose)) * 6.5 > River.FLOOR - 0.6, `{tick / 60}: {y}, {nose}`)
			if tick / 60 <= River.LET_OUT then
				t.ok(y > River.SURFACE - 1.6)
			end
			last = y
		end
		t.ok(last < River.SURFACE - 5)
		t.eq(River.FLOOR % 4, 0, "on the terrain's grid")
		t.eq(River.SURFACE % 4, 0)
		t.ok(River.SURFACE - River.FLOOR >= 6, "deep enough to swim")
	end)

	t.test("which bank: the first of its people to climb out says it", function()
		local swims, dead = { bank = nil, isGone = false }, { bank = nil, isGone = true }
		t.eq(River.decide(4.9, { swims }, "West", "Near"), nil, "not before five seconds")
		t.eq(River.decide(5, { swims, swims }, "West", "Near"), "West")
		t.eq(River.decide(5, { swims }, nil, "Near"), nil, "it waits for them")
		t.eq(River.decide(5, { dead, swims }, nil, "Near"), nil)
		t.eq(River.decide(5, { dead, dead }, nil, "Near"), "Near", "nobody left")
		t.eq(River.decide(5, {}, nil, "East"), "East", "nobody was in it")
	end)

	t.test("from every ladder it is a walk to where the car is washed up, on the same bank", function()
		local worst, where = 0, ""
		for _, ladder in River.LADDERS do
			local x, z = River.top(ladder)
			local spot = River.washUp(ladder.bank, x, z)
			t.eq(spot.bank, ladder.bank, `{ladder.x}, {ladder.z}`)
			t.eq(Places.bank(x, z), ladder.bank)
			t.ok(not Plan.isWater(x, z))
			local far = math.sqrt((spot.x - x) ^ 2 + (spot.z - z) ^ 2)
			if far > worst then
				worst, where = far, `{x}, {z}`
			end
		end
		t.ok(worst < 165, `{worst} from {where}`)
		-- Next to a jump it is the run-up, ready to try again.
		for name, jump in Plan.JUMPS do
			local spot = River.washUp(Places.bank(jump.near.x - 30 * math.sign(jump.far.x - jump.near.x), jump.near.z), jump.near.x, jump.near.z + 25)
			t.ok(spot.isJump and spot.z == jump.near.z, name)
			t.ok(math.abs(spot.x - jump.near.x) == Plan.RUN)
		end
		-- With somebody's truck on it, the next one. With all of them taken, still one.
		local first = River.washUp("West", -400, 100)
		local second = River.washUp("West", -400, 100, function(one)
			return one ~= first
		end)
		t.ok(second ~= first and second.bank == "West")
		t.eq(River.washUp("West", -400, 100, function()
			return false
		end), first)
	end)

	t.test("one person has it going again in 5 to 8 seconds", function()
		t.ok(CarHurt.DRY_SECONDS >= 5 and CarHurt.DRY_SECONDS <= 8)
		t.ok(CarHurt.MENDS > 0)
	end)

	-- WHAT STANDS THERE ----------------------------------------------------------------------

	local outside = world.load("src/server/Outside").build()
	world.load("src/server/PowerPlant").build()
	world.load("src/server/LaunchSite").build()
	world.load("src/server/SortieSites").build()
	local extras = world.new("Folder", "Extras")
	extras.Parent = workspace
	world.load("src/server/Sneak").build(extras)
	world.load("src/server/Convoy").build(extras)
	world.load("src/server/HideSites").build(extras)
	local solids = {}
	for _, item in workspace:GetDescendants() do
		if item:IsA("BasePart") and (item.CanCollide or item.ClassName == "TrussPart") and item.Name ~= "Barrier" and item.Name ~= "SortieRamp" and item.Name ~= "TrenchFloor" and item.Name ~= "TrenchWall" and item.Name ~= "Ground" then
			table.insert(solids, item)
		end
	end
	local shore = world.new("Folder", "ShoreHolder")
	shore.Parent = workspace
	world.load("src/server/River").build(shore)

	t.test("the ladders stand free: no road, jump, bridge, place or tree", function()
		local count, lamps = 0, 0
		for _, item in shore:GetDescendants() do
			if item:IsA("BasePart") then
				local at = item.CFrame.Position
				lamps += if item.Name == "ShoreLamp" then 1 else 0
				-- It may lean on the wall of the bank, and that is all.
				for _, p in solids do
					t.ok(apart(item, p, -0.1), `{item.Name} at {at} is in {p.Name} at {p.CFrame.Position}`)
				end
				t.ok(Plan.toRoad(at.X, at.Z) > 1 or Plan.isWater(at.X, at.Z) and not Plan.isIn({ Plan.BRIDGES[1].lane, Plan.BRIDGES[2].lane, Plan.BRIDGES[3].lane }, at.X, at.Z, 4), `{item.Name} at {at} is on a road`)
				t.ok(not Plan.isIn(Plan.runways(), at.X, at.Z, 4), `{item.Name} at {at} is where a car jumps`)
				t.ok(not (item.Name == "Ladder" or item.Name == "Jetty") or not Places.isOn(at.X, at.Z, 1), `{item.Name} at {at} is in a hiding place`)
				if item.Name == "Ladder" then
					count += 1
					t.ok(Plan.isWater(at.X, at.Z), "in the water")
					local top, foot = at.Y + item.Size.Y / 2, at.Y - item.Size.Y / 2
					t.ok(top > Plan.TOP + 0.5 and top < Plan.TOP + 2.1, `{top}`)
					t.ok(foot < River.SURFACE - 4, "hangs too high")
				end
			end
		end
		t.eq(count, 2 * #River.LADDERS)
		t.eq(lamps, #River.LADDERS)
		t.ok(#River.LADDERS < 95, `{#River.LADDERS} lamps`)
	end)

	t.test("whoever climbs out can walk on, and the core can be reached there", function()
		for _, ladder in River.LADDERS do
			local x, z = River.top(ladder)
			local edge = Vector3.new(ladder.x, 0, ladder.z)
			local way = Vector3.new(x - ladder.x, 0, z - ladder.z).Unit
			t.eq(Plan.height(x, z), 0, `a hill at {x}, {z}`)
			local long = River.INLAND + 1.5
			local strip = { CFrame = CFrame.lookAt(edge, edge + way) * CFrame.new(0, 3.2, -long / 2), Size = Vector3.new(2.6, 5, long) }
			for _, p in solids do
				t.ok(apart(strip, p, 0), `{p.Name} at {p.CFrame.Position} shuts the ladder at {ladder.x}, {ladder.z}`)
			end
		end
	end)

	t.test("no rock of the bank lies over a ladder", function()
		for _, lump in world.load("src/server/Land").banks() do
			for _, ladder in River.LADDERS do
				local fx, fz = River.foot(ladder)
				local away = math.sqrt((lump.at.X - fx) ^ 2 + (lump.at.Z - fz) ^ 2)
				if ladder.reach == 0 then
					t.ok(away > lump.radius + 1, `at {ladder.x}, {ladder.z}`)
				end
			end
		end
	end)

	t.test("where a car is washed up there is room for it and for the truck", function()
		for _, spot in River.SPOTS do
			local at = Vector3.new(spot.x, 0, spot.z)
			t.eq(spot.bank, Places.bank(spot.x, spot.z))
			t.eq(Plan.height(spot.x, spot.z), 0)
			local body = { CFrame = CFrame.lookAt(at, at + Vector3.new(spot.wayX, 0, spot.wayZ)) * CFrame.new(0, 4.5, 0), Size = Vector3.new(9, 7.5, 19) }
			for _, p in solids do
				t.ok(apart(body, p, 0), `{p.Name} at {p.CFrame.Position} on the one at {at}`)
			end
			for _, two in Blocks.SPOTS do
				for _, block in two do
					t.ok((block.x - spot.x) ^ 2 + (block.z - spot.z) ^ 2 > 26 ^ 2, `a block of EON's on {at}`)
				end
			end
			for _, corner in { -10, 0, 10 } do
				t.ok(not Plan.isIn(Plan.PITS.FUEL, spot.x + corner, spot.z) and not Plan.isWater(spot.x + spot.wayX * corner, spot.z + spot.wayZ * corner))
			end
		end
	end)

	t.test("the water is as deep as the walls, the dam and the piers", function()
		local floor = -math.huge
		for _, item in workspace.Sorties:GetChildren() do
			if item.Name == "TrenchFloor" then
				floor = math.max(floor, item.CFrame.Position.Y + item.Size.Y / 2)
			end
		end
		t.ok(math.abs(floor - (River.FLOOR + Plan.TOP)) < 0.01, `{floor}`)
		for _, item in { outside.Country.MillBridge.Pier, outside.Country.DamRoad.DamWall } do
			t.ok(math.abs(item.CFrame.Position.Y - item.Size.Y / 2 - floor) < 0.01, item.Name)
		end
	end)

	-- A STRIKE THAT GOES INTO THE WATER -----------------------------------------------------------

	-- The middle of the river by the jump to the depot, and both sides of it.
	local WET, NEAR, FAR = Vector3.new(-370, -6, 73), Vector3.new(-341, 3, 98), Vector3.new(-399, 3, 98)
	local ON_ROAD = Vector3.new(-300, 3, 73)
	local function start(crew, truck)
		local s = Strike.setup(crew or 1, { isWide = true, truck = truck })
		local missed = 0
		s.round.SortieAction.FireClient = function(_, _, what)
			missed += if what == "Missed" then 1 else 0
		end
		function s.missed()
			return missed
		end
		s.moves = 0
		for _, player in s.players do
			local character = player.Character
			local pivot = character.PivotTo
			character.PivotTo = function(self, to)
				if not s.isOurs then
					s.moves += 1
				end
				pivot(self, to)
			end
		end
		-- What the tests do themselves is not counted.
		function s.put(player, to)
			s.isOurs = true
			s.at(player, to)
			s.isOurs = false
		end
		function s.roll(to)
			s.isOurs = true
			s.drive(to)
			s.isOurs = false
		end
		function s.out(player, to)
			s.isOurs = true
			s.leaveCar(player)
			s.at(player, to)
			s.isOurs = false
		end
		function s.enter(player)
			s.isOurs = true
			s.sit(player)
			s.isOurs = false
		end
		s.hunt("FUEL")
		s.world.run(0.3)
		return s
	end
	local function chassis(s)
		return s.car.model.PrimaryPart
	end

	t.test("people who fall in are not moved, and climb out where they like", function()
		local s = start(1)
		local player = s.players[1]
		for _, at in { WET, Vector3.new(-370, -9, 330), Vector3.new(176, -9, 40), Vector3.new(420, -9, 156), Vector3.new(560, -9, 150) } do
			s.put(player, at)
			s.world.run(3)
			local now = player.Character.HumanoidRootPart.Position
			t.ok((now - at).Magnitude < 0.01, `moved from {at} to {now}`)
			s.put(player, Vector3.new(0, 3, 60))
			s.world.run(5)
		end
		t.eq(s.moves, 0)
		t.eq(s.health(player), 100)
	end)

	t.test("too long in the cold is the end of it, and a moment on land helps", function()
		local s = start(1)
		local player = s.players[1]
		s.put(player, Vector3.new(-370, -9, 40))
		s.world.run(11.5)
		t.eq(s.health(player), 100)
		s.world.run(6)
		local health = s.health(player)
		t.ok(health < 85 and health > 60, `{health}`)
		s.put(player, NEAR)
		s.world.run(6)
		health = s.health(player)
		s.put(player, Vector3.new(-370, -9, 40))
		s.world.run(11)
		t.eq(s.health(player), health)
		s.world.run(30)
		t.eq(s.health(player), 0)
	end)

	for _, info in { { "back on the side they came from", NEAR, "Near" }, { "over on the other side", FAR, "West" } } do
		t.test(`the car waits for its people and is washed up {info[1]}`, function()
			local s = start(1)
			local player = s.players[1]
			s.enter(player)
			s.roll(ON_ROAD)
			s.roll(Vector3.new(-350, 3, 73))
			s.roll(WET)
			t.eq(s.car:isSunk(), true)
			t.eq(s.missed(), 1)
			t.eq(s.car.model:GetAttribute("Hull"), 0, "the engine is dead")
			t.eq(s.car.model:GetAttribute("Broken"), nil, "no marker says to mend it in there")
			s.out(player, Vector3.new(-370, -8, 80))
			s.world.run(6)
			t.eq(s.car:isSunk(), true, "nobody is out yet")
			s.put(player, info[2])
			s.world.run(0.3)
			t.eq(s.car:isSunk(), false)
			local at = chassis(s).CFrame.Position
			t.eq(Places.bank(at.X, at.Z), info[3])
			t.ok(not Plan.isWater(at.X, at.Z))
			t.eq(s.car.model:GetAttribute("Broken"), true, "wet")
			-- And it is not fetched home while they walk to it.
			s.world.run(12)
			t.eq(s.car.resets, 0)
			-- One go under the hood.
			local mend = chassis(s).Hood.Mend
			t.eq(mend.Enabled, true)
			t.eq(mend.HoldDuration, CarHurt.DRY_SECONDS)
			s.put(player, chassis(s).CFrame.Position + Vector3.new(4, 0, 0))
			mend.Triggered:Fire(player)
			t.eq(s.car.model:GetAttribute("Broken"), nil)
			t.eq(mend.HoldDuration, CarHurt.MEND_SECONDS)
			t.eq(s.moves, 0, "nobody was moved")
		end)
	end

	t.test("two people, two banks: the first one out has it, and nobody can mend it under water", function()
		local s = start(2)
		local one, two = s.players[1], s.players[2]
		s.enter(one)
		s.enter(two)
		s.roll(ON_ROAD)
		s.roll(WET)
		chassis(s).Hood.Mend.Triggered:Fire(one)
		t.eq(s.car.model:GetAttribute("Hull"), 0)
		s.world.run(0.3)
		t.eq(chassis(s).Hood.Mend.Enabled, false)
		s.out(one, Vector3.new(-370, -8, 80))
		s.out(two, Vector3.new(-370, -8, 66))
		s.world.run(3)
		s.put(two, FAR)
		s.world.run(1)
		s.put(one, NEAR)
		s.world.run(1.5)
		local at = chassis(s).CFrame.Position
		t.eq(Places.bank(at.X, at.Z), "West")
	end)

	t.test("with nobody left it comes out where it went in, and goes home as ever", function()
		local s = start(1)
		s.enter(s.players[1])
		s.roll(ON_ROAD)
		s.roll(WET)
		s.players[1].Character.Humanoid.Health = 0
		s.world.run(5.3)
		t.eq(s.car:isSunk(), false)
		s.world.run(8)
		t.ok(s.car.resets >= 1)
		t.ok((chassis(s).CFrame.Position - Strike.HOME.Position).Magnitude < 5)
	end)

	t.test("no way in is without a way on: every place, both banks", function()
		for name, jump in Plan.JUMPS do
			local site = Plan.PITS[name]
			for _, ladder in River.LADDERS do
				if Plan.isIn(site, ladder.x + ladder.outX * 3, ladder.z + ladder.outZ * 3) then
					local s = start(1)
					s.hunt(name)
					local player = s.players[1]
					s.enter(player)
					local fx, fz = River.foot(ladder)
					local inX, inZ = River.keepIn(fx, fz, 10)
					local way = math.sign(jump.far.x - jump.near.x)
					s.roll(Vector3.new(jump.near.x - way * 40, 3, jump.near.z))
					s.roll(Vector3.new(inX, -6, inZ))
					t.eq(s.car:isSunk(), true, `{name} at {inX}, {inZ}`)
					s.out(player, Vector3.new(fx, -8, fz))
					s.world.run(2)
					local x, z = River.top(ladder)
					s.put(player, Vector3.new(x, 3, z))
					s.world.run(3.3)
					local at = chassis(s).CFrame.Position
					t.eq(s.car:isSunk(), false)
					t.eq(Places.bank(at.X, at.Z), ladder.bank, `{name} out at {x}, {z}`)
				end
			end
		end
	end)

	-- The core, in hand or on the car.
	local function carrying()
		local s = start(1)
		local player = s.players[1]
		s.enter(player)
		s.roll(ON_ROAD)
		s.roll(Vector3.new(-470, 3, 73))
		s.out(player, Vector3.new(-466, 3, 50))
		s.world.run(0.2)
		s.isOurs = true
		s.shootAll()
		s.pull(s.plugs[1])
		t.ok(s.take(), "took it")
		s.isOurs = false
		s.moves = 0
		return s, player
	end

	t.test("the core drifts to the bank it came from, by a ladder, and is taken up again", function()
		local s, player = carrying()
		s.put(player, Vector3.new(-410, 3, 90))
		s.world.run(0.2)
		for _, where in { Vector3.new(-380, -8.5, 60), Vector3.new(-352, -8.5, 20) } do
			s.put(player, where)
			s.world.run(0.2)
			t.eq(player:GetAttribute("Burden"), nil, "not across the river with it")
			local at = s.case().CFrame.Position
			t.ok(not Plan.isWater(at.X, at.Z) and at.Y > -0.2, `{at}`)
			t.eq(Places.bank(at.X, at.Z), "West", `{at}`)
			t.ok(at.Y < 3)
			t.eq(s.data().place, "Ground")
			-- The one who swims is still where they were.
			t.ok((player.Character.HumanoidRootPart.Position - where).Magnitude < 0.01)
			s.world.run(6)
			s.put(player, at + Vector3.new(0, 2, 2))
			s.case().ProximityPrompt.Triggered:Fire(player)
			s.world.run(0.1)
			t.ok(player:GetAttribute("Burden") ~= nil, "and up again")
		end
		t.eq(s.moves, 0)
		-- Let go of in mid air over the water, by whoever dies there: the same.
		s.put(player, Vector3.new(-370, 4, 73))
		player.Character.Humanoid.Health = 0
		s.world.run(0.1)
		local at = s.case().CFrame.Position
		t.ok(not Plan.isWater(at.X, at.Z), `{at}`)
	end)

	t.test("let go of on the mill bridge, it lies on the bridge", function()
		local s, player = carrying()
		s.put(player, Vector3.new(-370, 3, 214))
		s.world.run(0.1)
		player.Character.Humanoid.Health = 0
		s.world.run(0.1)
		local at = s.case().CFrame.Position
		t.ok((at - Vector3.new(-370, at.Y, 214)).Magnitude < 4 and at.Y > 0, `{at}`)
	end)

	t.test("on the car the core loses some, never all, and comes out with it", function()
		local s, player = carrying()
		s.put(player, chassis(s).CFrame.Position + Vector3.new(5, 0, 0))
		s.world.run(0.2)
		t.eq(s.data().place, "Car")
		for turn = 1, 6 do
			s.enter(player)
			s.roll(Vector3.new(-440, 3, 73))
			local before = s.data().condition
			s.roll(WET)
			s.world.run(0.1)
			local after = s.data().condition
			if turn == 1 then
				t.ok(before - after >= River.CORE_LOSES - 1 and before - after <= River.CORE_LOSES + 1, `{before} to {after}`)
			end
			t.ok(after >= math.min(before, River.CORE_KEEPS), `{after}`)
			s.out(player, Vector3.new(-380, -8, 80))
			s.world.run(3)
			s.put(player, FAR)
			s.world.run(2.5)
			t.eq(s.car:isSunk(), false)
			t.ok(s.case() ~= nil, "still there")
			local at = s.case().CFrame.Position
			t.ok((at - chassis(s).CFrame.Position).Magnitude < 9, `{at}`)
			t.ok(not Plan.isWater(at.X, at.Z))
			s.shootAll()
		end
		t.ok(not string.find(s.logged(), "lost"), s.logged())
	end)

	t.test("the truck: washed up on the bank where its people climb out", function()
		local root = nil
		local truck = { isDown = false, seated = {} }
		local s
		s = start(1, {
			root = function() return root end,
			getSeated = function() return truck.seated end,
			sink = function() truck.isDown = true end,
			isSunk = function() return truck.isDown end,
			placeAt = function(at)
				truck.isDown = false
				root.CFrame = at + Vector3.new(0, 2.4, 0)
			end,
			reset = function() truck.isDown, truck.isHome = false, true end,
		})
		root = s.world.new("Part", "TruckRoot")
		root.CFrame = CFrame.new(-300, 2, 73)
		s.world.run(0.1)
		truck.seated = { s.players[1] }
		s.put(s.players[1], Vector3.new(-370, -5, 73))
		root.CFrame = CFrame.new(-370, -5, 73)
		s.world.run(0.1)
		t.eq(truck.isDown, true)
		truck.seated = {}
		s.put(s.players[1], Vector3.new(-370, -8, 80))
		s.world.run(5)
		s.put(s.players[1], FAR)
		s.world.run(0.5)
		t.eq(truck.isDown, false)
		t.eq(Places.bank(root.CFrame.Position.X, root.CFrame.Position.Z), "West")
		-- With nobody left it goes back to its place.
		root.CFrame = CFrame.new(-370, -5, 73)
		s.world.run(5.3)
		t.eq(truck.isHome, true)
	end)

	-- ON THE SCREEN ------------------------------------------------------------------------------------

	t.test("the current takes a swimmer along, and nobody else; splashes and drips", function()
		local s = Pretend.new(".")
		s.services.Workspace:SetAttribute("WideMap", true)
		local player = s.addPlayer("P1", 1)
		s.services.Players.LocalPlayer = player
		local character = player.Character
		character.Parent = s.services.Workspace
		local root, humanoid = character.HumanoidRootPart, character.Humanoid
		root.Position = nil -- it goes by its CFrame
		local camera = s.new("Camera", "Camera")
		s.services.Workspace.CurrentCamera = camera
		local isWall = false
		s.services.Workspace.Raycast = function()
			return if isWall then {} else nil
		end
		local model = s.new("Model", "Car")
		local chassis = s.new("Part", "Chassis")
		chassis.CFrame = CFrame.new(-370, -6, 73)
		chassis.Parent = model
		model.PrimaryPart = chassis
		model.GetPivot = function()
			return chassis.CFrame
		end
		model.Parent = s.services.Workspace
		s.services.CollectionService.GetTagged = function(_, tag)
			return if tag == "ThrusterCar" then { model } else {}
		end
		local bursts = 0
		local River = s.load("src/client/River")
		River.start()
		for _, item in s.services.Workspace.SplashSpot:GetChildren() do
			item.Emit = function(_, count)
				bursts += count
			end
		end
		humanoid.MoveDirection = Vector3.zero
		local state = roblox.Enum.HumanoidStateType.Swimming
		humanoid.GetState = function()
			return state
		end
		local function swim(from, seconds)
			root.CFrame = CFrame.new(from)
			camera.CFrame = CFrame.new(from)
			for _ = 1, seconds * 60 do
				s.services.RunService.PreSimulation:Fire(1 / 60)
			end
			return root.CFrame.Position - from
		end
		local way = swim(Vector3.new(-370, -8, 73), 2)
		t.ok(way.Z < -6 and way.Z > -8.1 and math.abs(way.X) < 0.1, `{way}`)
		isWall = true
		t.ok(swim(Vector3.new(-370, -8, 73), 2).Magnitude < 0.01, "not into a wall")
		isWall = false
		state = roblox.Enum.HumanoidStateType.Climbing
		t.ok(swim(Vector3.new(-370, -8, 73), 2).Magnitude < 0.01, "not off a ladder")
		state = roblox.Enum.HumanoidStateType.Running
		t.ok(swim(Vector3.new(-300, 3, 73), 2).Magnitude < 0.01)
		-- In with a splash, once, and dripping when out again.
		s.run(0.1)
		t.eq(bursts, 0)
		root.CFrame = CFrame.new(-370, -8, 73)
		s.run(0.5)
		t.eq(bursts, 25)
		root.CFrame = CFrame.new(-341, 3, 98)
		s.run(0.2)
		t.eq(root.Drips.Enabled, true)
		s.run(6)
		t.eq(root.Drips.Enabled, false)
		bursts = 0
		model:SetAttribute("Sunk", true)
		s.run(3)
		t.ok(bursts > 100, `{bursts}`)
		model:SetAttribute("Sunk", nil)
		s.run(0.5)
		bursts = 0
		s.run(1)
		t.eq(bursts, 0, "no more air comes up")
		t.eq(chassis.Drips.Enabled, true)
		s.run(10)
		t.eq(chassis.Drips.Enabled, false)
	end)
end
