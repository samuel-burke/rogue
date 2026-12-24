--!nocheck
-- Finding your way in the bigger base: where a marker for something on another
-- floor goes, the first easy job, the cameras of the openings and the picture of the
-- base on the big wall. Each with the switch off as well.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")

local V = roblox.Vector3.new
local FLAT = V(1, 0, 1)

local function newWorld(isBigger: boolean)
	local world = Pretend.new(".")
	local config = table.clone(world.load("src/shared/Config"))
	config.BiggerBase = isBigger
	world.stubs["src/shared/Config"] = config
	local me = world.addPlayer("P1", 1)
	world.localPlayer = me
	world.services.Players.LocalPlayer = me
	return world, me, world.load("src/shared/Base")
end

local function boxOf(Base, place)
	for _, room in Base.Rooms do
		if room.place == place then
			return room.box
		end
	end
	return nil
end
local function inside(b, p, spare)
	return p.X >= b.x0 + spare and p.X <= b.x1 - spare and p.Y >= b.y0 + spare and p.Y <= b.y1 - spare and p.Z >= b.z0 + spare and p.Z <= b.z1 - spare
end
local function near(a, b, slack)
	return (a - b).Magnitude < (slack or 0.01)
end

-- THE WAY ------------------------------------------------------------------------------

local function newMarkers(isBigger: boolean)
	local world, me, Base = newWorld(isBigger)
	world.stubs["src/client/PhaseHud"] = {
		follow = function(put)
			put(72)
		end,
		origin = function()
			return roblox.Vector2.new(0, 0)
		end,
		rect = function() end,
	}
	return world.load("src/client/Markers"), Base, world, me
end

return function(t)
	t.test("a marker for another floor leads there, doorway by doorway", function()
		local Markers, Base = newMarkers(true)
		local starts = { V(0, 3, 20), V(30, -17, 10), V(-20, -17, -15), V(30, 30, 26), V(0, 3, 60), V(60, 3, 5) }
		for _, from in starts do
			for name, console in Base.Consoles do
				local goal = Base.standAt(console)
				local at, steps = from, 0
				local spot = Markers.next(at, goal)
				while not near(spot, goal) do
					steps += 1
					t.ok(steps < 20, `{name} from {from}: never there`)
					t.ok(near(spot, at) == false, `{name}: it stands on them`)
					at = spot
					spot = Markers.next(at, goal)
				end
				t.eq(Base.placeOf(at) == Base.placeOf(goal), true, `{name}: straight on from another room`)
			end
		end
	end)

	t.test("in the same room, or with the switch off, a marker is on the thing itself", function()
		local Markers, Base = newMarkers(true)
		t.ok(near(Markers.toward(V(0, 3, 20), V(5, 4, -20)), V(5, 4, -20)))
		t.ok(not near(Markers.toward(V(0, 3, 20), Base.standAt(Base.Consoles.POWER)), Base.standAt(Base.Consoles.POWER)))
		t.ok(near(Markers.toward(nil, V(1, -17, 1)), V(1, -17, 1)), "nobody to lead")
		local off = newMarkers(false)
		t.ok(near(off.toward(V(0, 3, 20), V(60, 5, 9)), V(60, 5, 9)))
		t.ok(near(off.next(V(0, 3, 20), V(60, 5, 9)), V(60, 5, 9)))
	end)

	t.test("right under you is not near", function()
		local Markers, Base = newMarkers(true)
		local power = Base.standAt(Base.Consoles.POWER)
		local above = V(power.X, 3, power.Z)
		t.ok(Markers.studs(above, power) > (above - power).Magnitude + 5)
		local off = newMarkers(false)
		t.ok(math.abs(off.studs(V(0, 0, 0), V(3, 4, 0)) - 5) < 0.01)
	end)

	t.test("a new game starts at SILOS in the bigger base, and at POWER without it", function()
		local function first(isBigger)
			local world = newWorld(isBigger)
			local struck
			world.stubs["src/server/Crisis"] = {
				NEVER_QUICK = 2,
				start = function() end,
				stop = function() end,
				step = function() end,
				peek = function()
					return {}
				end,
				strikeAt = function(site, kind)
					struck = { site, kind }
				end,
			}
			local round = world.new("Folder", "Round")
			local Opening = world.load("src/server/Opening")
			Opening.setup(round)
			world.spawn(Opening.run, round)
			local text = round:GetAttribute("Briefing")
			world.run(60, 0.1)
			return struck, text
		end
		local job, text = first(true)
		t.eq(job[1], "SILOS")
		t.eq(job[2], "Lockout")
		t.ok(string.find(text, "SILOS is running hot", 1, true), text)
		job = first(false)
		t.eq(job[1], "POWER")
		t.eq(job[2], "Breakers")
	end)

	-- THE CAMERAS ----------------------------------------------------------------------

	local function openings(isBigger)
		local world, _, Base = newWorld(isBigger)
		world.services.Lighting = world.new("Lighting", "Lighting")
		world.services.ProximityPromptService = world.new("ProximityPromptService")
		world.stubs["src/client/Moments"] = {}
		world.stubs["src/client/Defeat"] = {}
		return world.load("src/client/Cinema").OPENINGS, Base
	end

	t.test("each kind of day has its opening, and no camera is in a wall", function()
		local Campaign = newWorld(false).load("src/shared/Campaign")
		for _, isBigger in { false, true } do
			local list, Base = openings(isBigger)
			local count = 0
			for _, look in Campaign.NAMES do
				local shots = list[look.name]
				t.ok(shots and #shots >= 1, look.name)
				count += 1
				local seconds = 0
				for index, shot in shots do
					seconds += shot.seconds
					for step = 0, 10 do
						local at = shot.from:Lerp(shot.to, step / 10).Position
						local isInside = inside(boxOf(Base, "COMMAND"), at, 0.9)
						t.ok(isInside or at.Z > 35.5, `{look.name} {index}: the camera at {at}`)
					end
				end
				t.ok(seconds < 5, `{look.name}: {seconds} s`)
			end
			for _ in list do
				count -= 1
			end
			t.eq(count, 0, "none for a day that is not there")
		end
	end)

	-- THE WALL ---------------------------------------------------------------------------

	local function setupWall(isBigger)
		local world, me, Base = newWorld(isBigger)
		local round = world.new("Folder", "Round")
		round.Parent = world.services.ReplicatedStorage
		round:SetAttribute("State", "Assault")
		local wall = world.load("src/client/MapWall").new(world.new("Part", "MapWall"))
		local plan = nil
		for _, item in me.PlayerGui.MapWallGui:GetDescendants() do
			plan = if item.Name == "Fronts" then item else plan
		end
		return round, plan, Base, wall
	end

	t.test("the wall lights the rooms EON is going for, and hides them when there are none", function()
		local round, plan, Base = setupWall(true)
		t.eq(plan.Visible, false, "nothing yet")
		round:SetAttribute("Fronts", '["POWER","WATER"]')
		t.eq(plan.Visible, true)
		local dim = plan.FOOD.BackgroundColor3
		for _, area in Base.AREAS do
			t.eq(plan[area].TextLabel.Text, area)
			t.eq(plan[area].BackgroundColor3 ~= dim, area == "POWER" or area == "WATER", area)
		end
		round:SetAttribute("Fronts", '["FOOD"]')
		t.eq(plan.POWER.BackgroundColor3, dim)
		round:SetAttribute("Fronts", "[]")
		t.eq(plan.Visible, false)
		round:SetAttribute("Fronts", '["FOOD"]')
		round:SetAttribute("State", "Result")
		t.eq(plan.Visible, false, "not after the fight")
		round:SetAttribute("State", "Assault")
		round:SetAttribute("Fronts", "nonsense")
		t.eq(plan.Visible, false)
	end)

	t.test("the rooms on the wall do not lie over each other or the caption", function()
		local _, plan, Base = setupWall(true)
		local spots = {}
		for _, area in Base.AREAS do
			local f = plan[area]
			local x, y, w, h = f.Position.X.Offset, f.Position.Y.Offset, f.Size.X.Offset, f.Size.Y.Offset
			t.ok(x >= 1260 and x + w <= 1645 and y >= 256 and y + h <= 428, area)
			for other, b in spots do
				t.ok(x >= b[1] + b[3] or b[1] >= x + w or y >= b[2] + b[4] or b[2] >= y + h, `{area} and {other}`)
			end
			spots[area] = { x, y, w, h }
		end
	end)

	t.test("off: nothing of it is on the wall", function()
		local round, plan, _, wall = setupWall(false)
		round:SetAttribute("Fronts", '["POWER"]')
		t.eq(plan, nil)
		wall:setFronts({ "POWER" })
	end)
end
