--!nocheck
-- The whole base as the server builds it with Config.BiggerBase on, with the real
-- sizes of the models, and a body walked through all of it (support/walker.luau).
-- How it looks is not checked here.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Walker = require("./support/walker")

local V = roblox.Vector3.new

local function setup(isOn)
	local world = Pretend.new(".")
	world.useModels("Props")
	local config = table.clone(Pretend.new(".").load("src/shared/Config"))
	config.BiggerBase = isOn
	world.stubs["src/shared/Config"] = config
	world.stubs["src/server/Hazards"] = { force = function() end }
	world.stubs["src/server/Ranks"] = { cleared = function() end }
	world.stubs["src/server/Upgrades"] = { has = function()
		return false
	end }
	local workspace = world.services.Workspace
	local floor = world.new("Part", "Floor")
	floor.Size, floor.CFrame, floor.Parent = V(84, 1, 68), roblox.CFrame.new(0, -0.5, 0), workspace
	local s = { world = world, Base = world.load("src/shared/Base") }
	local room = world.load("src/server/Room").build()
	s.WaterRoom = world.load("src/server/WaterRoom")
	s.WaterRoom.build(room)
	world.load("src/server/Decor").build(room)
	world.load("src/server/SystemsDecor").build(room)
	world.load("src/server/Outside").build()
	if isOn then
		world.load("src/server/Basement").build(room)
		world.load("src/server/ControlRoom").build(room)
	end
	local round = world.new("Folder", "Round")
	world.load("src/server/Crisis").build(room, round)
	s.room, s.workspace = room, workspace
	s.solid = {}
	for _, item in workspace:GetDescendants() do
		if item:IsA("BasePart") and item.CanCollide ~= false and item.Name ~= "Hill" and not item:IsA("TrussPart") then
			table.insert(s.solid, item)
		end
	end
	s.walker = Walker.new(s.solid)
	return s
end

return function(t)
	local s = setup(true)
	local Base, walker = s.Base, s.walker
	local pole = nil
	for _, door in Base.Doors do
		if door.name == "Pole" then
			pole = door.hole
		end
	end

	-- Inside the base: not the yard, and not the roof.
	local function isInside(x, y, z)
		return z < 33.6 and Base.placeOf(V(x, y + 3, z)) ~= "OUTSIDE"
	end
	local found, falls, blocks = walker.explore(0.5, 0, 24.5, isInside)

	t.test("nobody falls anywhere but down the pole", function()
		for _, fall in falls do
			local isPole = fall[1] > pole.x0 - 0.5 and fall[1] < pole.x1 + 0.5 and fall[3] > pole.z0 - 0.5 and fall[3] < pole.z1 + 0.5
			t.ok(isPole, `a fall at {fall[1]}, {fall[2]}, {fall[3]} to {fall[4]}`)
			t.ok(fall[4] ~= nil, `no floor under {fall[1]}, {fall[3]}`)
		end
		t.ok(#falls > 0, "the pole's opening can be stepped into")
	end)

	t.test("every room can be walked to, and there is room to move in it", function()
		local count = {}
		for _, at in found do
			local place = Base.placeOf(V(at[1], at[2] + 3, at[3]))
			count[place] = (count[place] or 0) + 1
		end
		for place, least in { COMMAND = 2000, POWER = 350, COOLING = 600, WATER = 250, FOOD = 300, STAIRS = 250, BACKSTAIRS = 200 } do
			t.ok((count[place] or 0) >= least, `{place}: {count[place]} places of {least}`)
		end
		t.eq(count.OUTSIDE, nil)
	end)

	t.test("every console below or in the hall can be stood at", function()
		for name, console in Base.Consoles do
			if console.area == "CONTROL" or console.area == "SERVER" then
				continue
			end
			local spot, best = Base.standAt(console), 1e9
			for _, at in found do
				best = math.min(best, (V(at[1], at[2] + 3, at[3]) - spot).Magnitude)
			end
			t.ok(best < 1.3, `{name}: {best} studs off`)
		end
	end)

	t.test("both sides of every doorway are clear, and the way through", function()
		for _, door in Base.Doors do
			if door.isOneWay or door.name == "Ladder" or door.name == "Garage" or door.name == "Server" then
				continue
			end
			local steps = math.ceil((door.far - door.near).Magnitude / 0.4)
			for step = 0, steps do
				local at = door.near:Lerp(door.far, step / steps)
				local isClear, hit = walker.clear(at.X, at.Y - 3, at.Z)
				t.ok(isClear, `{door.name}: {hit and hit.Name} at {at}`)
				local y = walker.ground(at.X, at.Y - 3, at.Z)
				t.ok(y and math.abs(y - (at.Y - 3)) < 0.9, `{door.name}: floor at {y}, not {at.Y - 3}`)
			end
		end
	end)

	t.test("the stairs are where the numbers say, with head room", function()
		for _, info in Base.Flights do
			for step = 0, 40 do
				local at = info.from:Lerp(info.to, step / 40)
				local y = walker.ground(at.X, at.Y, at.Z)
				t.ok(y and math.abs(y - at.Y) < 0.15, `{at}: {y}`)
				t.ok(walker.clear(at.X, at.Y + 0.1, at.Z), `no room at {at}`)
			end
		end
	end)

	t.test("the pole's way is open from the control room to the bottom", function()
		for y = Base.UP + 3, Base.DOWN + 1, -0.5 do
			for _, x in { -1.5, 0, 1.5 } do
				for _, z in { -1.5, 0, 1.5 } do
					local hit = walker.at(Base.Pole.x + x, y, Base.Pole.z + z)
					t.ok(hit == nil, `{hit and hit.Name} at {x}, {y}, {z}`)
				end
			end
		end
		local slide = s.world.load("src/client/PoleSlide").pull
		local still, north, south = V(0, 0, 0), V(0, 0, -1), V(0, 0, 1)
		local body = V(Base.Pole.x + 1, 0, Base.Pole.z)
		t.ok(slide(body + V(0, 20, 0), still).Y < -10, "down")
		t.ok(slide(body + V(0, 3, 0), south).Y < -10, "walking in at the hall goes down")
		t.ok(slide(body + V(0, 3, 0), north).Z < -10, "and steering north steps off")
		t.eq(slide(body + V(0, Base.DOWN + 3, 0), still), nil)
		t.eq(slide(body + V(4, 3, 0), still), nil)
		t.eq(slide(body + V(0, 45, 0), still), nil)
	end)

	t.test("the top of the ladder puts you on the floor from any side", function()
		local slide = s.world.load("src/client/PoleSlide")
		for _, from in { V(33, 0, 17.8), V(33, 0, 22.2), V(35.2, 0, 20), V(31, 0, 20) } do
			local at = V(from.X, Base.UP - 4, from.Z)
			t.ok(slide.isAtTop(at), `from {from}`)
			local to = slide.climbOut(at, 1)
			t.ok(to.X < 32 and to.Y >= Base.UP + 3 and to.Z == 20, `from {from} to {to}`)
			t.ok(slide.climbOut(at, 0).Y == at.Y, "no jump at the start")
		end
		-- The key that climbed also walks back into the opening: not until they let go.
		local top = slide.climbOut(V(31, Base.UP - 4, 20), 1)
		t.eq(slide.wait(top), nil, "free where the climb ends")
		t.ok(slide.wait(V(30.8, Base.UP + 3, 20)) < 0, "but no further")
		t.eq(slide.wait(V(30.8, 3, 20)), nil, "not down in the hall")
		t.eq(slide.wait(V(30.8, Base.UP + 3, 12)), nil, "not elsewhere in the room")
		t.eq(slide.isStillGoing(V(1, 0, 0)), true)
		t.eq(slide.isStillGoing(V(0, 0, 0)), false)
		t.eq(slide.isStillGoing(V(-1, 0, 0)), false)
		t.ok(not slide.isAtTop(V(33, 10, 20)), "not on the way up")
		t.ok(not slide.isAtTop(V(12, 25, 20)), "not anywhere else")
	end)

	t.test("the water room is all below, and knows it", function()
		local water
		for _, room in Base.Rooms do
			if room.place == "WATER" then
				water = room.box
			end
		end
		for _, item in s.room.WaterRoom:GetDescendants() do
			if item:IsA("BasePart") then
				local at = item.Position
				t.ok(at.X > water.x0 - 2.1 and at.X < water.x1 + 2 and at.Y > water.y0 - 2 and at.Y < water.y1 + 2 and at.Z > water.z0 - 2 and at.Z < water.z1 + 2, `{item.Name} at {at}`)
			end
		end
		t.ok(s.WaterRoom.contains(V(28, -17, -18)))
		t.ok(not s.WaterRoom.contains(V(28, 3, -18)), "not the hall over it")
		t.ok(not s.WaterRoom.contains(V(55, 3, 9)), "not the old place")
		local works = s.WaterRoom.works()
		for _, wheel in works.wheels do
			t.ok(s.WaterRoom.contains(wheel.at))
			local best = 1e9
			for _, at in found do
				best = math.min(best, (V(at[1], at[2] + 3, at[3]) - wheel.at).Magnitude)
			end
			t.ok(best < 7, `a wheel is {best} studs from anyone`)
		end
		t.ok(s.WaterRoom.contains(works.burstAt) and s.WaterRoom.contains(s.WaterRoom.DOORWAY))
		works.setDepth(4)
		local flood = s.room.WaterRoom.DecorFlood
		t.ok(math.abs(flood.Position.Y - flood.Size.Y / 2 - Base.DOWN) < 0.01)
	end)

	t.test("what can burn can be got at", function()
		for name, burn in Base.Burns do
			if burn.area == "CONTROL" then
				continue
			end
			local best = 1e9
			for _, at in found do
				best = math.min(best, (V(at[1], at[2], at[3]) - burn.at).Magnitude)
			end
			t.ok(best < 5, `{name}: {best}`)
		end
	end)

	t.test("with the switch off nothing of it is there", function()
		local off = setup(false)
		t.eq(off.room:FindFirstChild("Basement"), nil)
		t.eq(off.WaterRoom.MACHINE.Position, V(61, 0, 9))
		t.ok(off.WaterRoom.contains(V(55, 3, 9)))
		local floors = 0
		for _, item in off.workspace:GetChildren() do
			floors += if item.Name == "Floor" then 1 else 0
		end
		t.eq(floors, 1)
	end)
	return blocks
end
