--!nocheck
-- The bigger base's list of rooms (shared/Base.luau): the rooms fit together, the
-- doorways lead where they say, nobody is ever nowhere, and the runs are as long
-- as the plan promised.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")

local Base = Pretend.new(".").load("src/shared/Base")
local V = roblox.Vector3.new
local TABLE = V(0, 3, 7) -- the open side of the command table

local function middle(b)
	return V((b.x0 + b.x1) / 2, (b.y0 + b.y1) / 2, (b.z0 + b.z1) / 2)
end
local function boxOf(place)
	for _, room in Base.Rooms do
		if room.place == place then
			return room.box
		end
	end
	return nil
end
local function overlaps(a, b)
	return a.x0 < b.x1 and b.x0 < a.x1 and a.y0 < b.y1 and b.y0 < a.y1 and a.z0 < b.z1 and b.z0 < a.z1
end
local function inside(b, p, spare)
	return p.X >= b.x0 + spare and p.X <= b.x1 - spare and p.Z >= b.z0 + spare and p.Z <= b.z1 - spare
end
-- Something that says 0, 1, 2 and so on in turn.
local function counter()
	local n = -1
	return { NextInteger = function(_, low, high)
		n += 1
		return low + n % (high - low + 1)
	end }
end

return function(t)
	t.test("no two rooms share space", function()
		for i, a in Base.Rooms do
			for j, b in Base.Rooms do
				t.ok(i == j or not overlaps(a.box, b.box), `{a.place} and {b.place}`)
			end
		end
	end)

	t.test("every doorway opens on to the rooms it names", function()
		for _, door in Base.Doors do
			t.eq(Base.placeOf(door.near), door.from, `{door.name}, before it`)
			t.eq(Base.placeOf(door.far), door.to, `{door.name}, after it`)
			for _, side in { { door.from, door.near }, { door.to, door.far } } do
				local room = boxOf(side[1])
				t.ok(room == nil or inside(room, side[2], 1), `{door.name}: room to stand on both sides`)
			end
			t.ok(door.hole.x1 - door.hole.x0 >= 0.5 and door.hole.z1 - door.hole.z0 >= 0.5, door.name)
		end
	end)

	t.test("a doorway fills the wall between its rooms, with no gap", function()
		for _, door in Base.Doors do
			local a, b = boxOf(door.from), boxOf(door.to)
			if a and b then
				local reach = { x0 = door.hole.x0 - 0.01, x1 = door.hole.x1 + 0.01, y0 = door.hole.y0 - 0.01, y1 = door.hole.y1 + 0.01, z0 = door.hole.z0 - 0.01, z1 = door.hole.z1 + 0.01 }
				t.ok(overlaps(reach, a), `{door.name} does not reach {door.from}`)
				t.ok(overlaps(reach, b), `{door.name} does not reach {door.to}`)
			end
		end
	end)

	t.test("the basement keeps clear of the floor above and of the server room", function()
		for _, room in Base.Rooms do
			if room.box.y1 <= 0 then
				t.eq(room.box.y1, Base.LID, room.place)
				t.ok(room.box.z1 < 34 and room.box.z0 > -34 and room.box.x1 <= 42.5 and room.box.x0 > -42, `{room.place} is under the hall`)
			end
		end
	end)

	t.test("the water room is today's, moved and not changed", function()
		local now = { x0 = 42.5, x1 = 68, z0 = -3, z1 = 23 }
		local there = boxOf("WATER")
		for _, name in { "x0", "x1" } do
			t.eq(there[name], now[name] + Base.WATER_SHIFT.X, name)
		end
		for _, name in { "z0", "z1" } do
			t.eq(there[name], now[name] + Base.WATER_SHIFT.Z, name)
		end
		-- Its tank and pipes reach 18 up.
		t.eq(there.y1 - there.y0, 18)
	end)

	t.test("the stairs can be walked, and meet the floors", function()
		for _, flight in Base.Flights do
			local run = V(flight.to.X - flight.from.X, 0, flight.to.Z - flight.from.Z).Magnitude
			local drop = flight.from.Y - flight.to.Y
			local slope = math.deg(math.atan2(drop, run))
			t.ok(slope > 20 and slope < 42, `{flight.place}: {slope} degrees`)
			local room = boxOf(flight.place)
			for _, x in { flight.from.X, flight.to.X } do
				t.ok(x >= room.x0 and x <= room.x1, "inside its room")
			end
			for _, side in { -1, 1 } do
				local z = flight.from.Z + side * flight.width / 2
				t.ok(z >= room.z0 and z <= room.z1, "as wide as it says")
			end
		end
		t.eq(Base.Flights[1].from.Y, 0)
		t.eq(Base.Flights[1].to.Y, Base.Flights[2].from.Y, "one landing")
		t.eq(Base.Flights[2].to.Y, Base.DOWN)
		t.eq(Base.Flights[3].to.Y, Base.DOWN)
	end)

	t.test("the pole goes through all three levels", function()
		local pole = Base.Pole
		for _, place in { "CONTROL", "COMMAND", "POWER" } do
			t.ok(inside(boxOf(place), V(pole.x, 0, pole.z), 1.8), place)
		end
		for _, door in Base.Doors do
			if door.isOneWay then
				t.eq((door.hole.x0 + door.hole.x1) / 2, pole.x, door.name)
				t.ok(math.abs((door.hole.z0 + door.hole.z1) / 2 - pole.z) < 1e-4, door.name)
			end
		end
	end)

	t.test("ten consoles, each inside its area with room to stand", function()
		local count = 0
		for name, console in Base.Consoles do
			count += 1
			local room = boxOf(console.area)
			t.ok(inside(room, console.base.Position, 0.3), `{name} is in its room`)
			t.ok(inside(room, Base.standAt(console), 1), `{name}: standing room`)
			t.eq(Base.areaOf(Base.standAt(console)), console.area, name)
			t.eq(Base.areaOf(Base.markerOf(console).Position), console.area, `{name}'s alarm`)
		end
		t.eq(count, 10)
	end)

	t.test("two consoles never answer to one player", function()
		for a, one in Base.Consoles do
			for b, two in Base.Consoles do
				if a < b then
					local apart = (Base.markerOf(one).Position - Base.markerOf(two).Position).Magnitude
					t.ok(apart > 14, `{a} and {b} are {apart} apart`)
				end
			end
		end
	end)

	-- Crisis only pairs consoles of two areas, more than 26 apart.
	t.test("a game for two always has a far end in another room", function()
		for a, one in Base.Consoles do
			local far = 0
			for b, two in Base.Consoles do
				local apart = (Base.markerOf(one).Position - Base.markerOf(two).Position).Magnitude
				if one.area ~= two.area and apart > 26 then
					far += 1
				end
			end
			t.ok(far >= 6, `{a} has {far}`)
		end
	end)

	t.test("nobody stands in a stair, a doorway or the pole's opening to work", function()
		for name, console in Base.Consoles do
			local spot = Base.standAt(console)
			for _, door in Base.Doors do
				local flat = V(spot.X - (door.hole.x0 + door.hole.x1) / 2, 0, spot.Z - (door.hole.z0 + door.hole.z1) / 2)
				if math.abs(spot.Y - door.hole.y0) < 6 then
					t.ok(flat.Magnitude > 3.5, `{name} and the {door.name} opening`)
				end
			end
		end
	end)

	t.test("every point of every room is somewhere", function()
		for _, room in Base.Rooms do
			local b = room.box
			for ix = 0, 6 do
				for iz = 0, 6 do
					local p = V(b.x0 + (b.x1 - b.x0) * ix / 6, b.y0 + 3, b.z0 + (b.z1 - b.z0) * iz / 6)
					t.ok(Base.placeOf(p) ~= "OUTSIDE", `{room.place} at {p.X}, {p.Z}`)
				end
			end
			t.eq(Base.placeOf(middle(b)), room.place)
		end
		t.eq(Base.placeOf(V(0, 30, 0)), "ROOF")
		t.eq(Base.placeOf(V(80, 3, 135)), "OUTSIDE")
		t.eq(Base.placeOf(V(0, 3, 0)), "COMMAND")
		t.eq(Base.placeOf(V(0, -17, 0)), "COOLING", "under the table is not the hall")
	end)

	t.test("the runs are what the plan says", function()
		local WANTED = { POWER = { 3.1, 4.6 }, COOLANT = { 3.6, 5.9 }, WATER = { 4.8, 5.9 }, FOOD = { 5.0, 5.7 } }
		for name, wanted in WANTED do
			local goal = Base.standAt(Base.Consoles[name])
			for index, seconds in { Base.seconds(TABLE, goal), Base.seconds(TABLE, goal, true) } do
				t.ok(math.abs(seconds - wanted[index]) < 0.5, `{name}: {seconds}, planned {wanted[index]}`)
			end
		end
	end)

	t.test("in the basement nothing is more than four seconds away", function()
		for a, one in Base.Consoles do
			for b, two in Base.Consoles do
				if one.base.Position.Y < 0 and two.base.Position.Y < 0 then
					local seconds = Base.seconds(Base.standAt(one), Base.standAt(two))
					t.ok(seconds <= 4, `{a} to {b}: {seconds}`)
				end
			end
		end
	end)

	t.test("the pole only goes down", function()
		local up, down = V(0, 3, 7), V(23.5, -17, 10)
		local steps = Base.route(up, down)
		t.eq(steps[1].door.name, "Pole")
		for _, step in Base.route(down, up) do
			t.ok(not step.door.isOneWay, step.door.name)
		end
		for _, step in Base.route(up, down, true) do
			t.ok(not step.door.isOneWay, step.door.name)
		end
	end)

	t.test("there is a way from everywhere to everywhere, and it joins up", function()
		local spots = { V(80, 3, 135), V(-6, 30, -3), V(60, 3, -14) }
		for _, console in Base.Consoles do
			table.insert(spots, Base.standAt(console))
		end
		for _, a in spots do
			for _, b in spots do
				local steps, studs = Base.route(a, b)
				t.ok(studs >= (b - a).Magnitude - 0.01 or #steps > 0, "a length")
				local place = Base.placeOf(a)
				for _, step in steps do
					t.eq(if step.isBack then step.door.to else step.door.from, place)
					place = if step.isBack then step.door.from else step.door.to
				end
				t.eq(place, Base.placeOf(b))
			end
		end
	end)

	t.test("every fire has a console that causes it, beside the thing that failed", function()
		for name, burn in Base.Burns do
			local console = Base.Consoles[name]
			t.ok(console, `{name} is a console`)
			t.eq(burn.area, console.area, name)
			t.eq(Base.areaOf(burn.at + V(0, 3, 0)), burn.area, name)
			t.ok(((burn.at - console.base.Position) * V(1, 0, 1)).Magnitude < 13, `{name}: near it`)
			t.ok(#burn.what > 0)
		end
		t.eq(Base.Burns.WATER, nil, "not in the water room")
	end)

	t.test("bigger crews get more areas, and a lone player gets two side by side", function()
		t.eq(Base.areaCount(1), 2)
		t.eq(Base.areaCount(2), 3)
		t.eq(Base.areaCount(3), 4)
		t.eq(Base.areaCount(4), 4)
		t.eq(Base.areaCount(8), 6)
		for _, set in Base.setsOf(2) do
			t.ok(table.find(Base.NEXT_TO[set[1]], set[2]), `{set[1]} and {set[2]}`)
		end
		for _, set in Base.setsOf(4) do
			t.ok(table.find(set, "CONTROL") and table.find(set, "COMMAND"), "all three levels")
		end
		t.eq(#Base.setsOf(6), 1)
	end)

	t.test("next door works both ways", function()
		for area, list in Base.NEXT_TO do
			for _, other in list do
				t.ok(table.find(Base.NEXT_TO[other], area), `{area} and {other}`)
			end
		end
	end)

	t.test("EON moves on, but never everywhere at once", function()
		local random = counter()
		for _, crew in { 1, 2, 3, 4 } do
			local last = nil
			local seen = {}
			for _ = 1, 60 do
				local now = Base.pickAreas(crew, random, last)
				t.eq(#now, Base.areaCount(crew))
				if last then
					local kept = 0
					for _, area in now do
						kept += if table.find(last, area) then 1 else 0
						seen[area] = true
					end
					t.ok(kept >= 1 and kept < #now, "one stays, one is new")
				end
				last = now
			end
			for _, area in Base.AREAS do
				t.ok(seen[area], `{area} comes up for a crew of {crew}`)
			end
		end
	end)

	t.test("areas have room for all the trouble there can be", function()
		-- Strikes and accidents at their most, from init.server.luau's ASSAULT and HAZARDS.
		local MOST = { 2, 4, 5, 7, 8, 9, 9, 11 }
		for crew, most in MOST do
			local room = 0
			local least = math.huge
			for _, set in Base.setsOf(Base.areaCount(crew)) do
				room = 0
				for _, area in set do
					room += Base.mostIn(area, crew)
				end
				least = math.min(least, room)
			end
			t.ok(least >= most, `a crew of {crew}: room for {least}, up to {most}`)
		end
	end)

	t.test("Places knows the levels once the switch is on, and is as before while it is off", function()
		local under, hall = V(0, -17, 0), V(0, 3, 0)
		for _, isOn in { false, true } do
			local world = Pretend.new(".")
			world.stubs["src/shared/Config"] = { BiggerBase = isOn }
			local Places = world.load("src/shared/Places")
			t.eq(Places.zone(hall), "HALL")
			t.eq(Places.zone(under), if isOn then "COOLING" else "HALL")
			t.eq(Places.zone(V(36, 30, 20)), if isOn then "CONTROL" else "ROOF")
			t.eq(Places.zone(V(0, 3, 60)), "OUTSIDE")
			t.eq(Places.route(hall, V(0, 3, 60))[1].gate, "Garage")
			t.eq(#Places.route(hall, V(10, 3, 10)), 0)
			t.ok(Places.distance(hall, V(0, 3, 60)) >= 60)
		end
	end)
end
