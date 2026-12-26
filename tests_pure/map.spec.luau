--!nocheck
-- The wide map (Config.WideMap): that the plan fits together, and that what the
-- server builds from it leaves every road, jump, plug and film camera free.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

-- Two boxes that may be turned, seen from above and from the side.
local function apart(a, b, margin)
	local function axes(p)
		return { p.CFrame.RightVector, p.CFrame.UpVector, p.CFrame.LookVector }
	end
	local function reach(p, axis)
		local s = p.Size / 2
		return math.abs(p.CFrame.RightVector:Dot(axis)) * s.X + math.abs(p.CFrame.UpVector:Dot(axis)) * s.Y + math.abs(p.CFrame.LookVector:Dot(axis)) * s.Z
	end
	local way = b.CFrame.Position - a.CFrame.Position
	if way.Magnitude > (a.Size.Magnitude + b.Size.Magnitude) / 2 + margin then
		return true
	end
	for _, p in { a, b } do
		for _, axis in axes(p) do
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
	world.stubs["src/server/Hazards"] = {}
	world.stubs["src/server/Ranks"] = { cleared = function() end }
	world.stubs["src/server/Upgrades"] = { has = function()
		return false
	end }
	local workspace = world.services.Workspace
	local Plan = world.load("src/shared/MapPlan")
	local Rules = world.load("src/shared/NestRules")
	local outside = world.load("src/server/Outside").build()
	world.load("src/server/PowerPlant").build()
	world.load("src/server/LaunchSite").build()
	world.load("src/server/SiloField").build()
	local folder, sites = world.load("src/server/SortieSites").build()
	local Sites = world.load("src/server/SortieSites")
	local TOP = Plan.TOP
	-- What the missions put there for good (shared/Hideouts.luau).
	world.stubs["src/server/Nest"] = {}
	world.stubs["src/server/Sidearm"] = {}
	world.stubs["src/server/Credits"] = {}
	local extras = world.new("Folder", "Extras")
	extras.Parent = workspace
	world.load("src/server/Sneak").build(extras)
	world.load("src/server/Convoy").build(extras)
	local Hideouts = world.load("src/shared/Hideouts")

	t.test("the switch is off in the game as it is", function()
		if require("@lune/process").env.ROGUE_WIDE == "1" then
			return
		end
		t.eq(Pretend.new(".").load("src/shared/Config").WideMap, false)
	end)

	-- Everything a car or a body can bump into, that stands on the ground.
	local solids, count = {}, 0
	for _, item in workspace:GetDescendants() do
		if item:IsA("BasePart") then
			count += 1
			local low = item.CFrame.Position.Y - item.Size.Y / 2
			if item.CanCollide and item.Name ~= "Barrier" and item.Name ~= "SortieRamp" and item.CFrame.Position.Y + item.Size.Y / 2 > 0.6 and low < 12 then
				table.insert(solids, item)
			end
		end
	end
	t.test("it is not too much to draw", function()
		local own = 0
		for _, item in outside.Country:GetDescendants() do
			-- A baked surface is part of its mesh, not one more thing to draw.
			own += if item.ClassName == "SurfaceAppearance" then 0 else 1
		end
		t.ok(own < 5900, `{own} things in the country`)
		-- The open country in the south came to it on Dec 26. 3292 before the houses, cars and trees were made real, and 700 more at the most.
		local parts, shadows = 0, 0
		for _, p in outside.Country:GetDescendants() do
			if p:IsA("BasePart") then
				parts += 1
				shadows += if p.ClassName ~= "MeshPart" and p.CastShadow then 1 else 0
				-- What cannot be bumped into costs nothing else either.
				t.ok(p.CanCollide or p.ClassName == "TrussPart" or not (p.CanQuery or p.CanTouch), `{p.Name} can be hit`)
			end
		end
		t.ok(parts <= 4800, `{parts} parts in the country`)
		t.ok(shadows < 60, `{shadows} parts with a shadow`)
	end)

	t.test("everything solid in the country is where it always was", function()
		-- The look may change, what a car or a body bumps into may not: jumps, guards and
		-- films were set by it. With models or without. If a place is changed on purpose,
		-- put the new number here.
		local list = {}
		for _, p in outside.Country:GetDescendants() do
			if p:IsA("BasePart") and (p.CanCollide or p.ClassName == "TrussPart") then
				local numbers = { p.Size.X, p.Size.Y, p.Size.Z, p.CFrame:GetComponents() }
				for index, number in numbers do
					numbers[index] = string.format("%.2f", number + 0.0001)
				end
				table.insert(list, `{p.Name} {table.concat(numbers, " ")}`)
			end
		end
		table.sort(list)
		local sum = 0
		for _, line in list do
			for index = 1, #line do
				sum = (sum * 31 + string.byte(line, index)) % 2147483647
			end
		end
		t.eq(#list, 674) -- the ten vehicles of the town drive, two of them four-doors, and the open country (Dec 26)
		t.eq(sum, 96734768, "the sum of all solid things")
	end)

	t.test("a way round is longer than the jump, and both are a real drive", function()
		for name, two in Plan.ROUTES do
			local short, long = Plan.length(Plan.smooth(two[1], 30, 8)), Plan.length(Plan.smooth(two[2], 30, 8))
			t.ok(short > 450, `{name}: {short}`)
			t.ok(long > short * 1.35 and long < short * 2.3, `{name}: {short} and {long}`)
		end
	end)

	t.test("nothing solid stands on a road", function()
		for _, road in Plan.ROADS do
			local points = Plan.smooth(road.points, road.bend or 0, 60)
			for index = 2, #points do
				local a, b = points[index - 1], points[index]
				local from, to = Vector3.new(a.x, 6.5, a.z), Vector3.new(b.x, 6.5, b.z)
				local lane = { CFrame = CFrame.lookAt((from + to) / 2, to), Size = Vector3.new(road.wide - 2, 11.5, (to - from).Magnitude) }
				for _, p in solids do
					-- The water is the jump's business, and so is what is under a bridge.
					t.ok(apart(lane, p, 0), `{p.Name} at {p.CFrame.Position} is on the {road.name}`)
				end
			end
		end
	end)

	t.test("EON's things on the road have their own ground", function()
		local Traps = world.load("src/shared/RoadTrapRules")
		for _, list in { Traps.SPOTS, Traps.POLES } do
			for _, spot in list do
				local across = Traps.across(spot)
				for _, side in if spot.kind == "Arm" then { -1, 1 } else { spot.side } do
					local long = if spot.kind == "Hauler" then Traps.HAULER.X + 2 else 5
					local off = if spot.kind == "Hauler" then Traps.HAULER_OFF - 1 else 2
					local at = Vector3.new(spot.x, 4, spot.z) + across * side * (spot.half + off + long / 2)
					local own = { CFrame = CFrame.fromMatrix(at, across, Vector3.yAxis), Size = Vector3.new(long, 6, if spot.kind == "Hauler" then 9 else 3) }
					for _, p in solids do
						t.ok(apart(own, p, 0), `{p.Name} at {p.CFrame.Position} is in the {spot.kind} at {spot.x}, {spot.z}`)
					end
				end
			end
		end
	end)

	t.test("drones follow a car through the tunnel and over the mill bridge, never through the rock", function()
		for _, lane in { Plan.TUNNEL.lane, Plan.BRIDGES[1].lane, Plan.BRIDGES[3].lane } do
			local middle = (lane.z0 + lane.z1) / 2
			for _, way in { 1, -1 } do
				for _, speed in { 60, 120, 185 } do
					for slot, off in { Vector3.new(-10, 0, 15), Vector3.new(-10, 0, -15), Vector3.new(-40, 0, 10), Vector3.new(4, 0, 7) } do
						local from, to = if way > 0 then lane.x0 - 80 else lane.x1 + 80, if way > 0 then lane.x1 + 80 else lane.x0 - 80
						local car = { x = from, z = middle + 3 }
						local dx, dz = from + off.X * way, middle + off.Z
						local wasIn = false
						for _ = 1, 600 do
							car.x = if way > 0 then math.min(to, car.x + speed / 60) else math.max(to, car.x - speed / 60)
							local x, z, isIn = Plan.through(car, way, { x = dx, z = dz }, slot)
							wasIn = wasIn or isIn
							x = if x then x + (if isIn then way * speed * 0.15 else 0) else car.x + off.X * way
							z = z or middle + off.Z
							-- As fast as AlignPosition may go.
							local far = math.sqrt((x - dx) ^ 2 + (z - dz) ^ 2)
							local step = math.min(far * 0.4, 190 / 60)
							if far > 0.01 then
								dx, dz = dx + (x - dx) / far * step, dz + (z - dz) / far * step
							end
							local isOver = dx > lane.x0 + 1 and dx < lane.x1 - 1
							t.ok(not isOver or (dz > lane.z0 + 0.6 and dz < lane.z1 - 0.6), `{way} at {speed}, slot {slot}: {dx}, {dz}`)
						end
						t.ok(wasIn, "went in")
						t.ok(math.abs(dx - to) < 45, `{way} at {speed}, slot {slot}: out again, {dx}`)
					end
				end
			end
		end
	end)

	t.test("a road goes over water only where there is a bridge or a jump", function()
		local over = {}
		for _, b in Plan.BRIDGES do
			table.insert(over, b.lane)
		end
		for _, road in Plan.ROADS do
			for _, p in Plan.smooth(road.points, road.bend or 0, 4) do
				t.ok(not Plan.isWater(p.x, p.z) or Plan.isIn(over, p.x, p.z, 1), `{road.name} at {p.x}, {p.z}`)
			end
		end
	end)

	t.test("the ground is there under every road and place, and gone over the water", function()
		local grounds = {}
		for _, where in { outside, workspace.LaunchSite } do
			for _, item in where:GetChildren() do
				if item.Name == "Ground" then
					table.insert(grounds, item)
				end
			end
		end
		for _, item in folder:GetChildren() do
			if string.find(item.Name, "Bridge$") and item.ClassName == "Part" then
				table.insert(grounds, item)
			end
		end
		for _, name in { "MillBridge", "DamRoad", "SouthBridge" } do
			table.insert(grounds, outside.Country[name].Deck)
		end
		local function isGround(x, z)
			for _, g in grounds do
				local at, half = g.CFrame.Position, g.Size / 2
				if math.abs(x - at.X) <= half.X + 0.01 and math.abs(z - at.Z) <= half.Z + 0.01 and math.abs(at.Y + half.Y - TOP) < 0.12 then
					return true
				end
			end
			return false
		end
		for name, two in Plan.ROUTES do
			for index, route in two do
				for _, p in Plan.smooth(route, 30, 4) do
					local isJump = index == 1 and Plan.isWater(p.x, p.z)
					t.ok(isJump or isGround(p.x, p.z), `{name} {index}: a hole at {p.x}, {p.z}`)
				end
			end
		end
		for x = Plan.BOUNDS.x0 + 3.5, Plan.BOUNDS.x1 - 3, 9 do
			for z = Plan.BOUNDS.z0 + 3.5, Plan.BOUNDS.z1 - 3, 9 do
				local isBridge = false
				for _, jump in Plan.JUMPS do
					isBridge = isBridge or (x > math.min(jump.near.x, jump.far.x) - 1 and x < math.max(jump.near.x, jump.far.x) + 1 and math.abs(z - jump.near.z) < 13)
				end
				for _, b in Plan.BRIDGES do
					isBridge = isBridge or Plan.isIn({ b.lane }, x, z, 0.1)
				end
				if not isBridge then
					t.eq(isGround(x, z), not Plan.isWater(x, z), `at {x}, {z}`)
				end
			end
		end
	end)

	t.test("whoever boosts off a lip lands on free ground, both ways (docs/DRIVING.md)", function()
		for _, r in Plan.runways() do
			-- From two studs up: a ramp or a kerb is no wall.
			local lane = { CFrame = CFrame.new((r.x0 + r.x1) / 2, 11, (r.z0 + r.z1) / 2), Size = Vector3.new(r.x1 - r.x0, 21, r.z1 - r.z0) }
			t.ok(r.x0 > Plan.BOUNDS.x0 and r.x1 < Plan.BOUNDS.x1)
			for _, p in solids do
				t.ok(apart(lane, p, 0), `{p.Name} at {p.CFrame.Position}`)
			end
		end
	end)

	t.test("the bends on the way out are wide enough to drift", function()
		for _, name in { "Mill lane", "Rail road", "Dish road", "Forest road", "Tunnel road" } do
			for _, road in Plan.ROADS do
				if road.name == name then
					local points = Plan.smooth(road.points, road.bend, 200)
					local least = math.huge
					for index = 2, #points - 1 do
						local a, b, c = points[index - 1], points[index], points[index + 1]
						local ab, bc = Vector3.new(b.x - a.x, 0, b.z - a.z), Vector3.new(c.x - b.x, 0, c.z - b.z)
						local turn = math.acos(math.clamp(ab.Unit:Dot(bc.Unit), -1, 1))
						if turn > 0.02 then
							least = math.min(least, math.min(ab.Magnitude, bc.Magnitude) / turn)
						end
					end
					t.ok(least > 24, `{name}: {least}`)
				end
			end
		end
	end)

	t.test("the hills stay off the roads, the water and the places", function()
		for _, road in Plan.ROADS do
			for _, p in Plan.smooth(road.points, road.bend or 0, 6) do
				if not Plan.isIn({ Plan.TUNNEL.lane }, p.x, p.z, 4) then
					t.eq(Plan.height(p.x, p.z), 0, `{road.name} at {p.x}, {p.z}`)
				end
			end
		end
		for name, place in Plan.PLACES do
			for dx = -45, 45, 9 do
				for dz = -45, 45, 9 do
					t.eq(Plan.height(place.x + dx, place.z + dz), 0, name)
				end
			end
		end
		for _, h in Plan.HOUSES do
			t.eq(Plan.height(h.x, h.z), 0, `a house at {h.x}, {h.z}`)
		end
		-- And there is a hill over the tunnel.
		local lane = Plan.TUNNEL.lane
		t.ok(Plan.height((lane.x0 + lane.x1) / 2, (lane.z0 + lane.z1) / 2) > Plan.TUNNEL.tall + 6)
		for z = lane.z0, lane.z1, 4 do
			t.ok(Plan.height(lane.x0 + 12, z) > 10)
		end
	end)

	t.test("the land around is higher than the ground, all the way", function()
		local b = Plan.BOUNDS
		local open, all = 0, 0
		for x = b.x0, b.x1, 12 do
			for _, z in { b.z0 - 50, b.z1 + 50 } do
				all += 1
				open += if Plan.height(x, z) < 6 then 1 else 0
			end
		end
		t.ok(open / all < 0.2, `{open} of {all} have no hill`)
	end)

	for _, site in sites do
		local name = site.part
		local place = Plan.PLACES[name]
		local frame = Rules.frame(place)
		local own = Rules.boxes(place)
		local function box(at, size)
			return { CFrame = at, Size = size }
		end

		t.test(`{name}: the jump is one a car makes, with nothing in its way`, function()
			local from, to = site.near.Position, site.far.Position
			local gap = (Vector3.new(site.nearRamp.spot.X, 0, site.nearRamp.spot.Z) - Vector3.new(site.farRamp.spot.X, 0, site.farRamp.spot.Z)).Magnitude
			t.ok(gap >= 43 and gap <= 64.5, `{gap} studs`)
			t.ok(site.near.LookVector:Dot((to - from).Unit) > 0.99 and site.far.LookVector:Dot((from - to).Unit) > 0.99)
			local lane = box(CFrame.lookAt((from + to) / 2, to) * CFrame.new(0, 13, 0), Vector3.new(16, 24, (to - from).Magnitude + 12))
			for _, p in solids do
				t.ok(apart(lane, p, 0), `{p.Name} at {p.CFrame.Position}`)
			end
			t.ok(Sites.isIn(site.island, to) and not Sites.isIn(site.island, from))
			t.ok(not Sites.isIn(site.pits, to) and not Sites.isIn(site.pits, from))
			-- And from there it is a short walk to the machine.
			t.ok((site.case - to).Magnitude < 230, `{(site.case - to).Magnitude}`)
		end)

		t.test(`{name}: the machine and its walls stand free`, function()
			t.ok((frame * Rules.CORE - site.case).Magnitude < 0.05)
			for index, one in own do
				for _, p in solids do
					t.ok(apart(box(one.at, one.size), p, 0.8), `{one.name} is in {p.Name} at {p.CFrame.Position}`)
				end
				for later = index + 1, #own do
					local other = own[later]
					local isRow = index <= 3 and later <= 3
					t.ok(apart(box(one.at, one.size), box(other.at, other.size), if isRow then -0.1 else 0.8), `{one.name} and {other.name}`)
				end
			end
			-- Room in front of the plugs, and a way by on both sides to the back.
			for _, free in { box(frame * CFrame.new(-2, 3, -6), Vector3.new(24, 5, 8)), box(frame * CFrame.new(-14, 3, 4), Vector3.new(5, 5, 18)), box(frame * CFrame.new(0, 3, 8), Vector3.new(14, 5, 8)) } do
				for _, p in solids do
					t.ok(apart(free, p, 0), `{p.Name} at {p.CFrame.Position} is in the way`)
				end
				for index = 5, #own do
					-- But for the arm that fights for the first plug, at the end of the row.
					t.ok(own[index].name == "ARM" or apart(free, box(own[index].at, own[index].size), 0), own[index].name)
				end
			end
		end)

		t.test(`{name}: there is always a next wall, from the landing to the plugs`, function()
			-- Short runs from one hidden spot to the next, never longer than 21 studs.
			local spots = {}
			for _, cover in place.covers do
				table.insert(spots, Vector3.new(cover.x, 0, cover.z))
			end
			local goal = frame * Vector3.new(0, 0, -4)
			local reached, isMore = { goal }, true
			local left = table.clone(spots)
			while isMore do
				isMore = false
				for index = #left, 1, -1 do
					for _, at in reached do
						if (Vector3.new(at.X, 0, at.Z) - left[index]).Magnitude <= 24 then
							table.insert(reached, left[index])
							table.remove(left, index)
							isMore = true
							break
						end
					end
				end
			end
			t.eq(#left, 0, "a wall nobody gets to")
			local far = 0
			for _, at in spots do
				far = math.max(far, (at - Vector3.new(goal.X, 0, goal.Z)).Magnitude)
			end
			t.ok(far > 30, `they end {far} from the plugs`)
		end)

		t.test(`{name}: guards fly free of everything`, function()
			for slot = 1, Rules.MOST do
				for clock = 0, 60, 0.4 do
					local at = frame * Rules.pose(slot, clock)
					local body = box(CFrame.new(at), Vector3.new(3, 1.4, 3))
					for _, p in solids do
						t.ok(apart(body, p, 0), `guard {slot} in {p.Name} at {at}`)
					end
				end
			end
		end)
	end

	t.test("the convoy drives round, and out, without touching anything", function()
		local RULES = Hideouts.CONVOY
		local function check(convoy, from, to)
			for along = from, to, 4 do
				local at = Hideouts.onRoad(convoy, along)
				local body = { CFrame = at * CFrame.new(0, 7.5, 0.6), Size = Vector3.new(18, 13, 8.6) }
				for _, p in solids do
					t.ok(apart(body, p, 0), `{p.Name} at {p.CFrame.Position} is on its way at {at.Position}`)
				end
			end
		end
		local convoy = Hideouts.newConvoy(1)
		check(convoy, 0, Hideouts.LOOP)
		-- The way out, at the end of the road.
		local gone = Hideouts.newConvoy(1)
		Hideouts.hear(gone)
		while gone.stage ~= "Gone" do
			Hideouts.stepConvoy(gone, 0.1)
		end
		check(gone, gone.leavesAt, gone.along)
		-- And a trailer this long, with its cab, in the bends.
		for along = 0, Hideouts.LOOP, 6 do
			local at = Hideouts.onRoad(convoy, along)
			local body = { CFrame = at * CFrame.new((RULES.BACK + RULES.CAB) / 2, 7.5, 0.6), Size = Vector3.new(RULES.CAB - RULES.BACK, 13, 8.6) }
			for _, p in solids do
				t.ok(apart(body, p, 0), `{p.Name} at {p.CFrame.Position} is in the bend at {at.Position}`)
			end
		end
	end)

	for _, stand in Hideouts.STANDS do
		t.test(`the stand in the {stand.name}: free ground for the machine, its guards and whoever comes`, function()
			local place = stand.place
			local frame = Rules.frame(place)
			local around = {}
			for _, p in solids do
				if p.Name ~= "StandCover" then
					table.insert(around, p)
				end
			end
			for _, one in Rules.boxes(place) do
				for _, p in around do
					t.ok(apart({ CFrame = one.at, Size = one.size }, p, 0.8), `{one.name} is in {p.Name} at {p.CFrame.Position}`)
				end
			end
			for slot = 1, Rules.MOST do
				for clock = 0, 60, 0.4 do
					local at = frame * Rules.pose(slot, clock)
					for _, p in solids do
						t.ok(apart({ CFrame = CFrame.new(at), Size = Vector3.new(3, 1.4, 3) }, p, 0), `guard {slot} in {p.Name} at {at}`)
					end
				end
			end
			local front = { CFrame = frame * CFrame.new(-2, 3, -8), Size = Vector3.new(24, 5, 12) }
			for _, p in solids do
				t.ok(apart(front, p, 0), `{p.Name} at {p.CFrame.Position} is before the plugs`)
			end
		end)
	end

	t.test("the breaker and the blast screen of the plant stand free", function()
		local place = Plan.PLACES.KEYS
		local frame = Rules.frame(place)
		local RULES = Hideouts.HOLD
		local box = { CFrame = frame * CFrame.new(RULES.BOX + Vector3.new(0, 4, 0.5)), Size = Vector3.new(2, 8, 3) }
		local screen = { CFrame = frame * CFrame.new(0, RULES.SCREEN.Y / 2, RULES.SCREEN_AT), Size = RULES.SCREEN + Vector3.new(1.2, 0, 0.6) } -- with its posts
		t.ok(apart(box, screen, 1))
		for _, one in { box, screen } do
			for _, p in solids do
				t.ok(apart(one, p, 0.5), `{p.Name} at {p.CFrame.Position}`)
			end
			for _, own in Rules.boxes(place) do
				t.ok(apart(one, { CFrame = own.at, Size = own.size }, 0.2), own.name)
			end
		end
		-- The walkway is inside the ring, and so is every wall.
		local middle = frame * RULES.MIDDLE
		local walk = Vector3.new(math.clamp(middle.X, Plan.GANTRY.x0, Plan.GANTRY.x1), middle.Y, Plan.GANTRY.z)
		t.ok((walk - middle).Magnitude < RULES.RING - 3)
		for _, cover in place.covers do
			t.ok((Vector3.new(cover.x, middle.Y, cover.z) - middle).Magnitude < RULES.RING)
		end
	end)

	t.test("the station's lamps hang free, and see the ground they light", function()
		for index, info in Plan.LAMPS do
			local from = Vector3.new(info.x, info.y, info.z)
			for _, p in solids do
				t.ok(apart({ CFrame = CFrame.new(from), Size = Vector3.new(2.6, 2.6, 2.6) }, p, 0), `lamp {index} is in {p.Name} at {p.CFrame.Position}`)
			end
			for _, p in info.round do
				t.ok((Vector3.new(p.x, 0, p.z) - from).Magnitude < 58, `lamp {index} is too far from {p.x}, {p.z}`)
			end
		end
	end)

	t.test("the films look from nowhere that is built on", function()
		for _, eye in { { -160, 24, 104 }, { -176, 27, 112 }, { -58, 12, 162 }, { -66, 13, 176 }, { -90, 15, 106 }, { -98, 15, 112 }, { -112, 24, 142 }, { -126, 2.6, 72 }, { -146, 3.4, 79.6 }, { -150, 12, 88 }, { -151, 4.2, 81 }, { -168, 30, 196 }, { 182, 14, 94 }, { 190, 17, 98 }, { 222, 7, 73 }, { 300, 4, -78 }, { 330, 4, 46 }, { 350, 4, -28 } } do
			local body = { CFrame = CFrame.new(eye[1], eye[2], eye[3]), Size = Vector3.new(3, 3, 3) }
			for _, p in outside.Country:GetDescendants() do
				if p:IsA("BasePart") and p.Name ~= "Road" and p.Name ~= "RoadLine" then
					t.ok(apart(body, p, 0), `{p.Name} at {p.CFrame.Position} in front of the camera at {eye[1]}, {eye[3]}`)
				end
			end
		end
	end)

	t.test("the ladders lead to a roof you can stand on, in sight of the guards", function()
		local ladders = {}
		for _, item in outside.Country:GetDescendants() do
			if item.Name == "Ladder" then
				table.insert(ladders, item)
			end
		end
		t.eq(#ladders, 4)
		for _, it in ladders do
			local top = it.CFrame.Position.Y + it.Size.Y / 2
			t.ok(top > 11 and top < 17, `{top}`)
			local least = math.huge
			for _, place in Plan.PLACES do
				least = math.min(least, (Vector3.new(place.x, 0, place.z) - it.CFrame.Position * Vector3.new(1, 0, 1)).Magnitude)
			end
			t.ok(least < Rules.RANGE + 5, `{least} from the machine`)
		end
	end)
end
