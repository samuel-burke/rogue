--!nocheck
-- The control room and the comms tower, built in a pretend Roblox beside what is
-- already there: the hall, its roof, the yard, the launch site and the trenches.
-- Sizes and places are the real ones, the modelled props' too. How it looks is not
-- checked here.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")

local V, CF = roblox.Vector3.new, roblox.CFrame

local function setup()
	local world = Pretend.new(".")
	world.useModels("Props")
	world.useModels("Rocket")
	local s = { world = world, Base = world.load("src/shared/Base") }
	s.ControlRoom = world.load("src/server/ControlRoom")
	s.CommsTower = world.load("src/server/CommsTower")
	s.hall = world.new("Model", "CommandRoom")
	s.ControlRoom.build(s.hall)
	s.control = s.hall.ControlRoom
	s.land = world.new("Folder", "Land")
	s.CommsTower.build(s.land)
	s.tower = s.land.CommsTower
	return s
end

local function partsOf(model)
	local list = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			table.insert(list, item)
		end
	end
	return list
end

-- The box around a part, along the world's axes.
local function around(p)
	local at, half = p.CFrame, p.Size / 2
	local x, y, z = at.RightVector * half.X, at.UpVector * half.Y, at.LookVector * half.Z
	local reach = V(math.abs(x.X) + math.abs(y.X) + math.abs(z.X), math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y), math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z))
	return at.Position - reach, at.Position + reach
end

-- A mesh here is only the box around it. Around these the box is mostly air: what is
-- really in it was checked in Blender, triangle by triangle (docs/MODELS.md).
local HOLLOW = { ControlBoardProp = true, TowerMastProp = true, TowerDeckProp = true }
local function filled(parts)
	local list = {}
	for _, p in parts do
		if not (p.Parent and HOLLOW[p.Parent.Name]) then
			table.insert(list, p)
		end
	end
	return list
end

local function crosses(p, x0, x1, y0, y1, z0, z1): boolean
	local low, high = around(p)
	local e = 0.01
	return high.X > x0 + e and low.X < x1 - e and high.Y > y0 + e and low.Y < y1 - e and high.Z > z0 + e and low.Z < z1 - e
end

local function holds(p, at): boolean
	local own = p.CFrame:PointToObjectSpace(at)
	return math.abs(own.X) <= p.Size.X / 2 and math.abs(own.Y) <= p.Size.Y / 2 and math.abs(own.Z) <= p.Size.Z / 2
end

-- What stops a body whose root is here: 2 wide and 5 tall, less what a foot steps over.
local function blocker(parts, root)
	for _, p in parts do
		if p.CanCollide ~= false then
			for _, y in { -2.2, -1.2, 0, 1.2, 2 } do
				for angle = 0, 7 do
					local a = angle / 8 * math.pi * 2
					for _, r in { 0, 0.6, 1.1 } do
						if holds(p, root + V(math.cos(a) * r, y, math.sin(a) * r)) then
							return p
						end
					end
				end
			end
		end
	end
	return nil
end

local function walk(t, parts, points, what: string)
	for index = 1, #points - 1 do
		local from, to = points[index], points[index + 1]
		local steps = math.ceil((to - from).Magnitude / 0.4)
		for step = 0, steps do
			local at = from:Lerp(to, step / steps)
			local p = blocker(parts, at)
			t.ok(p == nil, `{what}: {p and p.Name} is in the way at {at}`)
		end
	end
end

-- What a look from one point to another meets.
local function meets(parts, from, to)
	local steps = math.ceil((to - from).Magnitude / 0.1)
	for step = 0, steps do
		local at = from:Lerp(to, step / steps)
		for _, p in parts do
			if (p.Transparency or 0) < 0.6 and holds(p, at) then
				return p
			end
		end
	end
	return nil
end

return function(t)
	local s = setup()
	local Base, tower, control = s.Base, s.tower, s.control
	local box, door = nil, {}
	for _, item in Base.Rooms do
		if item.place == "CONTROL" then
			box = item.box
		end
	end
	for _, item in Base.Doors do
		door[item.name] = item
	end
	local solidRoom = partsOf(control)
	local solidTower = partsOf(tower)

	-- What is there already.
	local world = Pretend.new(".")
	world.useModels("Props")
	world.useModels("Rocket")
	local hall = world.load("src/server/Room").build()
	local decor = world.new("Model", "Decor")
	decor.Parent = hall
	world.load("src/server/RoofDecor").build(decor, hall)
	-- The yard's failing lamp waits in a loop, which nothing runs here.
	world.load("src/server/Outside").build()
	world.load("src/server/LaunchSite").build()
	world.load("src/server/SortieSites").build()
	local old = {}
	for _, p in partsOf(world.services.Workspace) do
		-- The hills are huge balls under the land around the map: a box says nothing.
		if p.Name ~= "Hill" then
			table.insert(old, p)
		end
	end

	-- THE CONTROL ROOM ------------------------------------------------------------

	t.test("the control room keeps to its box", function()
		for _, p in solidRoom do
			local low, high = around(p)
			t.ok(low.Y > box.y0 - 0.01, `{p.Name} goes into the hall's ceiling`)
			t.ok(low.X > box.x0 - 1.4 and high.X < box.x1 + 1.4, `{p.Name} sticks out, x {low.X} to {high.X}`)
			t.ok(low.Z > box.z0 - 1.4 and high.Z < box.z1 + 1.4, `{p.Name} sticks out, z {low.Z} to {high.Z}`)
		end
	end)

	t.test("it is closed all round, but for the way out", function()
		local way = door.RoofDoor.hole
		local function isShut(at)
			for _, p in solidRoom do
				if p.CanCollide and holds(p, at) then
					return true
				end
			end
			return false
		end
		for y = box.y0 + 0.3, box.y1 - 0.2, 0.7 do
			for x = box.x0 + 0.1, box.x1, 0.7 do
				t.ok(isShut(V(x, y, box.z0 - 0.25)), `north wall, open at {x}, {y}`)
				t.ok(isShut(V(x, y, box.z1 + 0.25)), `south wall, open at {x}, {y}`)
			end
			for z = box.z0 + 0.1, box.z1, 0.7 do
				t.ok(isShut(V(box.x1 + 0.25, y, z)), `east wall, open at {z}, {y}`)
				local isWay = z > way.z0 and z < way.z1 and y < way.y1
				t.eq(isShut(V(box.x0 - 0.25, y, z)), not isWay, `west wall at {z}, {y}`)
			end
		end
		for x = box.x0, box.x1, 1 do
			for z = box.z0, box.z1, 1 do
				t.ok(isShut(V(x, box.y1 + 0.3, z)), "roof")
			end
		end
	end)

	t.test("nothing covers the ladder's opening or the pole's", function()
		for _, name in { "Ladder", "PoleTop" } do
			local hole = door[name].hole
			for _, p in solidRoom do
				-- What holds the pole's top is far over anybody's head.
				if p.Name ~= "DecorPoleHanger" and not string.find(p.Name, "^DecorRib") and not string.find(p.Name, "^DecorRoof") then
					t.ok(not crosses(p, hole.x0, hole.x1, box.y0, box.y0 + 9, hole.z0, hole.z1), `{p.Name} at {p.Position} {p.Size} is over the {name}`)
				end
			end
		end
	end)

	t.test("the consoles have their space, and every way through is clear", function()
		local up = V(0, box.y0 + 3, 0)
		local desk, relay = s.ControlRoom.desk(), Base.standAt(Base.Consoles.RELAY)
		t.eq(desk, Base.standAt(Base.Consoles.AVIATION), "where the desk's player stands")
		-- A desk 12.3 wide and a rack 5.7 wide.
		for _, p in solidRoom do
			if p.Name ~= "DecorDeck" then
				t.ok(not crosses(p, 26.8, 39.2, box.y0, box.y0 + 9, 28, 32.1), `{p.Name} stands where the desk goes`)
				t.ok(not crosses(p, 28.1, 33.9, box.y0, box.y0 + 9.5, 8.6, 10.9), `{p.Name} stands where the relay goes`)
			end
		end
		local ladder = door.Ladder.far
		walk(t, solidRoom, { ladder, desk }, "ladder to the desk")
		walk(t, solidRoom, { ladder, V(31.5, 0, 25.6) + up, V(30, 0, 14) + up, relay }, "ladder to the relay")
		walk(t, solidRoom, { ladder, V(31.5, 0, 25.6) + up, door.RoofDoor.near, door.RoofDoor.far, V(14, 0, 20) + up }, "ladder to the roof")
		walk(t, solidRoom, { ladder, V(31.5, 0, 25.6) + up, V(31, 0, 21.5) + up, V(23.5, 0, 21.5) + up, door.PoleTop.near, V(23.5, 0, 25.9) + up }, "ladder to the pole")
	end)

	t.test("its lamps cast shadows, and are few", function()
		local count = 0
		for _, item in control:GetDescendants() do
			if item:IsA("Light") then
				count += 1
				t.eq(item.Shadows, true, "or it shines through the floor")
			end
		end
		t.ok(count >= 1 and count <= 3, `{count} lamps`)
	end)

	t.test("on the old roof, only one lamp is in the way", function()
		local allowed = { RoofLamp = true, Ladder = true, DecorWalkway = true, DecorWalkwayLine = true }
		for _, p in old do
			local isBollard = p.Parent and p.Parent.Name == "BollardProp"
			if not allowed[p.Name] and not isBollard and p.Name ~= "Barrier" then
				t.ok(not crosses(p, box.x0, box.x1, box.y0 + 0.02, box.y1, box.z0, box.z1), `{p.Name} is inside the control room`)
			end
		end
		-- The walkway's paint is under the new floor.
		for _, p in old do
			local low, high = around(p)
			if (p.Name == "DecorWalkway" or p.Name == "DecorWalkwayLine") and high.X > box.x0 then
				t.ok(low.Y > box.y0 - 0.02 and high.Y < box.y0 + 0.079, "paint through the floor")
			end
		end
	end)

	-- THE TOWER --------------------------------------------------------------------

	local works = s.CommsTower.works()
	local lot, road, bay = s.CommsTower.LOT, s.CommsTower.ROAD, s.CommsTower.LAYBY

	t.test("the works are as the contract says", function()
		for _, name in { "breaker", "turn", "tilt", "key" } do
			local control_ = works[name]
			t.eq(type(control_.set), "function", name)
			t.eq(control_.prompt.ClassName, "ProximityPrompt", name)
			t.eq(control_.prompt.Enabled, false, `{name}'s prompt starts off`)
			t.ok((control_.prompt.Parent.Position - control_.at).Magnitude < 0.01, `{name}: the prompt is where it says`)
		end
		t.eq(type(works.knock), "function")
		t.eq(type(works.setPower), "function")
		t.ok(works.reach > 8 and works.reach < 20, "reach")
		works.plate.set("CEDAR 4")
		local found = false
		for _, item in tower:GetDescendants() do
			found = found or (item.ClassName == "TextLabel" and item.Text == "CEDAR 4")
		end
		t.ok(found, "the plate shows its name")
		works.plate.set("")
	end)

	t.test("all of it keeps to its own ground", function()
		for _, p in solidTower do
			local low, high = around(p)
			local name = p.Name
			t.ok(low.X >= road.x0 - 0.01 and high.X <= lot.x1 + 1.2, `{name}, x {low.X} to {high.X}`)
			t.ok(low.Z >= bay.z0 - 0.01 and high.Z <= lot.z1 + 1.2, `{name}, z {low.Z} to {high.Z}`)
			t.ok(high.Y < 80, `{name} is {high.Y} high`)
		end
	end)

	t.test("nothing that was there stands in it", function()
		t.ok(#old > 1000, `only {#old} parts were built`)
		local rects = { road, bay, { x0 = lot.x0 - 1, x1 = lot.x1 + 1, z0 = lot.z0 - 1, z1 = lot.z1 + 1 }, { x0 = 13, x1 = 25, z0 = 117, z1 = 120.5 } }
		for _, p in old do
			if p.Name ~= "Ground" and p.Name ~= "Horizon" then
				for _, r in rects do
					t.ok(not crosses(p, r.x0, r.x1, -20, 90, r.z0, r.z1), `{p.Name} at {p.CFrame.Position} is in the way`)
				end
			end
		end
		-- And there is flat ground under all of it.
		for x = road.x0, lot.x1 + 1, 7 do
			for z = bay.z0, lot.z1 + 1, 7 do
				local isOn = false
				for _, p in old do
					isOn = isOn or (p.Name == "Ground" and holds(p, V(x, -0.2, z)))
				end
				t.ok(isOn, `no ground at {x}, {z}`)
			end
		end
	end)

	t.test("the side road joins the south road, and a truck can use it", function()
		local isJoined = false
		for _, p in old do
			if p.Name == "Road" then
				local low, high = around(p)
				isJoined = isJoined or (math.abs(high.X - road.x0) < 0.05 and low.Z < road.z0 and high.Z > road.z1)
			end
		end
		t.ok(isJoined, "a gap before the south road")
		-- The truck is 7.6 wide and 7.4 tall. Neither bay nor road has a thing in it.
		for _, p in solidTower do
			if p.CanCollide and p.Name ~= "DecorPad" then
				for _, r in { road, bay } do
					t.ok(not crosses(p, r.x0, r.x1, 0, 9, r.z0, r.z1), `{p.Name} is on the road`)
				end
			end
		end
	end)

	t.test("on foot from the road to every control", function()
		local at = works.standAt
		walk(t, solidTower, { V(50, 3.2, 129), V(60, 3.2, 129), V(64.5, 3.2, 129), at }, "in by the gate")
		for _, name in { "breaker", "turn", "tilt", "key" } do
			local spot = works[name].at
			local stand = V(at.X, at.Y, spot.Z)
			walk(t, solidTower, { at, stand }, `to the {name}`)
			t.ok((spot - stand).Magnitude < works[name].prompt.MaxActivationDistance - 1, `{name}: too far to use`)
			t.ok((stand - at).Magnitude < works.reach - 2, `{name}: outside the tower's reach`)
			t.ok(spot.Y > 2 and spot.Y < 6, `{name} is at {spot.Y}`)
			-- Nothing but its own hub between a player's eyes and the thing.
			local hit = meets(filled(solidTower), stand + V(0, 1.5, 0), spot - V(0.9, 0, 0))
			t.ok(hit == nil or (hit.CFrame.Position - spot).Magnitude < 1.8, `{name} is behind {hit and hit.Name}`)
		end
		t.ok((works.plate.at - at).Magnitude < 14, "the plate can be read")
		-- Each prompt is nearest to one place to stand, so they don't take turns.
		for _, a in { "breaker", "turn", "tilt", "key" } do
			for _, b in { "breaker", "turn", "tilt", "key" } do
				t.ok(a == b or (works[a].at - works[b].at).Magnitude > 3.5, `{a} and {b} are too close`)
			end
		end
		-- The car and the truck stay out.
		local gate = s.CommsTower.GATE
		local free, widest = 0, 0
		for z = gate.z0 - 1, gate.z1 + 1, 0.1 do
			local isFree = true
			for _, p in solidTower do
				if p.CanCollide and p.Name ~= "DecorPad" and crosses(p, gate.x0, gate.x1, 0.5, 4, z - 0.02, z + 0.02) then
					isFree = false
				end
			end
			free = if isFree then free + 0.1 else 0
			widest = math.max(widest, free)
		end
		t.ok(widest > 2.6 and widest < 5, `the widest way in is {widest}`)
	end)

	local function look()
		local dish = tower.TowerDish
		local body = dish:FindFirstChild("DishHeadProp").Body.CFrame
		local tip
		for _, p in partsOf(dish) do
			if p.Name == "DecorFeed" then
				tip = p.CFrame.Position
			end
		end
		return body, tip
	end
	local hinge = V(80, 62.2, 135)

	t.test("the dish looks where it is set", function()
		for _, info in {
			{ 0, 0, V(0, 0, -1) },
			{ 90, 0, V(1, 0, 0) },
			{ 180, 0, V(0, 0, 1) },
			{ 270, 0, V(-1, 0, 0) },
			{ 0, 90, V(0, 1, 0) },
			{ 90, 45, V(1, 1, 0).Unit },
			{ -45, 30, V(-math.sin(math.pi / 4) * math.cos(math.pi / 6), 0.5, -math.cos(math.pi / 4) * math.cos(math.pi / 6)) },
		} do
			works.turn.set(info[1])
			works.tilt.set(info[2])
			local _, tip = look()
			local way = (tip - hinge).Unit
			t.ok((way - info[3]).Magnitude < 0.01, `{info[1]} and {info[2]} look along {way}`)
		end
	end)

	t.test("the dish goes round and up without touching the mast", function()
		local rest = {}
		local dish = tower.TowerDish
		for _, p in filled(solidTower) do
			if not p:IsDescendantOf(dish) and p.Name ~= "DecorNeck" and p.CFrame.Position.Y > 40 then
				table.insert(rest, p)
			end
		end
		t.ok(#rest > (if #filled(solidTower) < #solidTower then 5 else 20), "the top of the mast")
		for turn = 0, 345, 15 do
			for tilt = 0, 75, 15 do
				works.turn.set(turn)
				works.tilt.set(tilt)
				local at = CF.new(hinge) * CF.Angles(0, -math.rad(turn), 0) * CF.Angles(math.rad(tilt), 0, 0)
				-- Its rim and the shell behind it, from the model's own sizes.
				for angle = 0, 350, 10 do
					local a = math.rad(angle)
					for _, ring in { { 10.8, -3.7 }, { 7, 0.4 }, { 3, 2.6 } } do
						local point = at * V(math.cos(a) * ring[1], math.sin(a) * ring[1], ring[2])
						for _, p in rest do
							t.ok(not holds(p, point), `{p.Name} of {p.Parent.Name} is in the dish at {turn}, {tilt}`)
						end
					end
				end
			end
		end
	end)

	t.test("a knock shakes it for a moment, and it comes back", function()
		works.turn.set(40)
		works.tilt.set(25)
		local before = look()
		works.knock()
		s.world.run(0.1)
		t.ok((look().LookVector - before.LookVector).Magnitude > 0.02, "it moves")
		works.knock()
		s.world.run(2)
		t.ok((look().LookVector - before.LookVector).Magnitude < 1e-3, "and points where it did")
		-- What is set while it shakes is where it ends.
		works.knock()
		s.world.run(0.1)
		works.turn.set(100)
		s.world.run(2)
		local after = look()
		works.turn.set(100)
		t.ok((look().LookVector - after.LookVector).Magnitude < 1e-3, "the last word is the wheel's")
	end)

	t.test("without power only the warning lamps are on", function()
		local function count()
			local on, red = 0, 0
			for _, item in tower:GetDescendants() do
				if item:IsA("Light") and item.Enabled ~= false then
					on += 1
				end
				if item.Name == "DecorWarnLamp" and item.Material == roblox.Enum.Material.Neon then
					red += 1
				end
			end
			return on, red
		end
		works.setPower(true)
		local on, red = count()
		works.setPower(false)
		local off, still = count()
		t.eq(red, 8, "warning lamps")
		t.eq(still, red, "on a battery")
		t.ok(off < on - 8, `{on} lights with power, {off} without`)
		t.ok(on <= 20, `{on} lights are a lot`)
		works.setPower(true)
		t.eq(count(), on, "and back")
	end)

	t.test("the breaker, the wheels and the key can be seen to move", function()
		local function places(name)
			local list = {}
			for _, p in partsOf(tower[name]) do
				table.insert(list, p.CFrame)
			end
			return list
		end
		local function moved(name, one, two)
			one()
			local before = places(name)
			two()
			local count = 0
			for index, cf in places(name) do
				count += if cf ~= before[index] then 1 else 0
			end
			return count
		end
		local function to(name, value)
			return function()
				works[name].set(value)
			end
		end
		t.ok(moved("TowerBreaker", to("breaker", true), to("breaker", false)) >= 1, "breaker")
		t.ok(moved("TurnWheel", to("turn", 0), to("turn", 5)) >= 2, "turn")
		t.ok(moved("TiltWheel", to("tilt", 0), to("tilt", 5)) >= 2, "tilt")
		t.ok(moved("TowerKey", to("key", false), to("key", true)) >= 2, "key")
	end)

	-- FROM ONE TO THE OTHER -----------------------------------------------------------

	t.test("from the desk you see the tower through the glass", function()
		works.turn.set(0)
		works.tilt.set(0)
		local between = table.clone(solidRoom)
		for _, p in old do
			-- The lamp and the post Room.luau has to leave out are not on this side.
			local low, high = around(p)
			if high.Y > 26 and low.Z > 20 and low.Z < 140 and high.X > 15 and low.X < 110 and p.Name ~= "Barrier" and p.Name ~= "Horizon" then
				table.insert(between, p)
			end
		end
		-- Standing, and from where the picture is taken a little behind and above.
		local desk = s.ControlRoom.desk()
		for _, eye in { desk + V(0, 1.5, 0), desk + V(-1.5, 1.5, 0), desk + V(1.5, 1.5, 0), desk + V(0, 1.5, 1) } do
			for what, target in {
				dish = hinge,
				rim = hinge + V(0, 10, 0),
				["the deck's lamps"] = V(80, 51, 135),
				["the lamps half way"] = V(80, 33, 135),
			} do
				local hit = meets(between, eye, target)
				t.ok(hit == nil, `{what}: {hit and hit.Name} is in the way`)
			end
		end
	end)
end
