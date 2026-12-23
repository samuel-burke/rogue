--!nocheck
-- Finding your way in the bigger base: the lamps at each doorway, the marks on
-- the stairs, what each room is called, the first easy job, the cameras of two
-- openings and the picture of the base on the big wall. Each with the switch
-- off as well, when all of it must be as it was.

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

-- THE CHIP, THE LAMPS AND THE MARKS ------------------------------------------------

local function setupHud(isBigger: boolean)
	local world, me, Base = newWorld(isBigger)
	local services = world.services
	services.Workspace.Terrain = world.new("Terrain", "Terrain")
	services.Workspace.Raycast = function() end
	world.stubs["src/client/PhaseHud"] = {
		follow = function(put)
			put(72)
		end,
		origin = function()
			return roblox.Vector2.new(0, 0)
		end,
		rect = function() end,
	}
	world.stubs["src/client/PackRegions"] = { asset = "", sounds = {} }
	local round = world.new("Folder", "Round")
	world.new("RemoteEvent", "CommandVoice").Parent = round
	local Hud = world.load("src/client/DutyHud")
	Hud.start(round)
	local s = { world = world, me = me, Base = Base, Hud = Hud, cues = services.Workspace.DutyCues, count = 0 }
	function s.lamps(isLit)
		local list = {}
		for _, item in s.cues:GetChildren() do
			if item.Name == "WayLamp" and (not isLit or item.PointLight.Brightness > 0) then
				table.insert(list, item)
			end
		end
		return list
	end
	function s.stand(at)
		me.Character.HumanoidRootPart.Position = at
	end
	-- A new duty, from here to there. Gives back the lamps that swell.
	function s.go(from, to, extra)
		for _, lamp in s.lamps() do
			lamp.PointLight.Brightness = 0
		end
		s.count += 1
		s.stand(from)
		local duty = { kind = "Job", title = "JOB" .. s.count, place = "", mark = "", x = to.X, y = to.Y, z = to.Z, near = 2, urgency = 1 }
		for key, value in extra or {} do
			duty[key] = value
		end
		me:SetAttribute("Duty", serde.encode("json", duty))
		world.run(0.3)
		return s.lamps(true)
	end
	function s.label()
		return me.PlayerGui.DutyHud.Frame.TextLabel.Text
	end
	return s
end

-- A floor for the rays: the flights, their landing, and the rooms' floors.
local function floorUnder(Base, at)
	local best, normal = -math.huge, V(0, 1, 0)
	local function try(y, up)
		if y <= at.Y and y > best then
			best, normal = y, up
		end
	end
	for _, flight in Base.Flights do
		local along = flight.to - flight.from
		local share = (at.X - flight.from.X) / along.X
		if share >= 0 and share <= 1 and math.abs(at.Z - flight.from.Z) <= flight.width / 2 then
			local flat = (along * FLAT).Unit
			try(flight.from.Y + along.Y * share, (V(0, 1, 0) * math.abs(along.X) + flat * math.abs(along.Y)).Unit)
		end
	end
	if at.X >= 60 and at.X <= 68 and at.Z >= 1.2 and at.Z <= 16.5 then
		try(Base.DOWN / 2, V(0, 1, 0))
	end
	-- The floors at the ends of the flights.
	if at.X > 42 and at.X < 47 and at.Z < 8.3 or at.X < -34 and at.Z < -35 then
		try(0, V(0, 1, 0))
	end
	local place = Base.placeOf(at)
	local box = boxOf(Base, place)
	if box then
		try(box.y0, V(0, 1, 0))
	end
	return best, normal
end

-- WHO IS SENT WHERE ----------------------------------------------------------------------

local function setupDuty(isBigger: boolean)
	local world, me, Base = newWorld(isBigger)
	local s = { world = world, me = me, Base = Base, strikes = {}, dead = {}, wheels = {}, said = {} }
	world.stubs["src/server/Crisis"] = { peek = function()
		return s.strikes
	end }
	world.stubs["src/server/Doors"] = { Spots = {}, isOpen = function(name)
		return name ~= s.shut
	end }
	world.stubs["src/server/Errands"] = { list = function()
		return {}
	end }
	world.stubs["src/server/Items"] = {
		has = function(_, kind)
			return kind == s.has
		end,
		lying = function()
			return {}
		end,
	}
	world.stubs["src/server/LaunchSite"] = { Pad = roblox.CFrame.new(400, 0, 0) }
	world.stubs["src/server/Outage"] = { list = function()
		return s.dead
	end }
	world.stubs["src/server/PowerPlant"] = { ArrivalPosition = V(500, 3, 0) }
	world.stubs["src/server/WaterRoom"] = { works = function()
		return { wheels = s.wheels }
	end }
	local round = world.new("Folder", "Round")
	s.round = round
	round:SetAttribute("State", "Assault")
	local room = world.new("Model", "CommandRoom")
	world.new("Folder", "Consoles").Parent = room
	world.load("src/server/Duty").start(room, round)
	round.CommandVoice.OnClientEvent:Connect(function(text)
		table.insert(s.said, text)
	end)
	function s.stand(at)
		me.Character.HumanoidRootPart.Position = at
	end
	function s.strike(name, at)
		local part = world.new("Part", name)
		part.Position = at
		s.strikes = { { id = #s.strikes + 1, site = { name = name, part = part }, users = {}, endsAt = world.clock + 1000 } }
	end
	function s.hazard(kind, at)
		round:SetAttribute("Hazards", serde.encode("json", { { id = 1, kind = kind, x = at.X, y = at.Y, z = at.Z, endsAt = 0 } }))
	end
	function s.duty(seconds)
		world.run(seconds or 1.1, 0.1)
		local text = me:GetAttribute("Duty")
		return if text and text ~= "" then serde.decode("json", text) else nil
	end
	return s
end

return function(t)
	t.test("off: the same sixteen lamps, where they were", function()
		local s = setupHud(false)
		t.eq(#s.lamps(), 16)
		t.eq(#s.cues:GetChildren(), 21, "and five marks, no arms")
		local lit = s.go(V(0, 3, 0), V(60, 3, 9))
		t.eq(#lit, 2)
		for _, lamp in lit do
			t.ok(near(lamp.CFrame.Position, V(41, 7.4, 1.4)) or near(lamp.CFrame.Position, V(41, 7.4, 8.1)), `{lamp.CFrame.Position}`)
		end
	end)

	t.test("on: every doorway has its lamps, on both sides, in the room they are for", function()
		local s = setupHud(true)
		t.eq(#s.lamps(), 48)
		for _, door in s.Base.Doors do
			for _, side in { { door.near, door.far, door.from }, { door.far, door.near, door.to } } do
				if door.isOneWay and side[1] == door.far then
					continue
				elseif door.name == "Ladder" and side[1] == door.far then
					continue -- down from there the pole is always quicker
				end
				local what = `{door.name}, in {side[3]}`
				local lit = s.go(side[1], side[2])
				t.eq(#lit, 2, what)
				local box = boxOf(s.Base, side[3])
				for _, lamp in lit do
					local at = lamp.CFrame.Position
					t.ok(box == nil or inside(box, at, 0.05), `{what}: {at} is in a wall`)
					t.ok(((at - side[1]) * FLAT).Magnitude < 9, `{what}: {at} is not by the doorway`)
					-- It looks at whoever is coming.
					local looks = lamp.CFrame.LookVector
					t.ok(looks.Y > 0.9 or looks:Dot((side[1] - at) * FLAT) > 0, `{what}: turned away`)
				end
			end
		end
	end)

	t.test("on: no lamp hangs in the way, over the pole or in an opening", function()
		local s = setupHud(true)
		for _, lamp in s.lamps() do
			local at = lamp.CFrame.Position
			for _, door in s.Base.Doors do
				local h = door.hole
				local isIn = at.X > h.x0 and at.X < h.x1 and at.Z > h.z0 and at.Z < h.z1 and at.Y > h.y0 and at.Y < h.y1 + 0.2
				t.ok(not isIn, `{at} is in the {door.name} opening`)
			end
		end
	end)

	t.test("on: the next doorway shows even when it comes at once", function()
		local s = setupHud(true)
		local goal = s.Base.standAt(s.Base.Consoles.FOOD)
		s.go(V(23.5, 3, 20), goal)
		local passed = {}
		for _, at in { V(23.5, -17, 23), V(12.5, -17, 9.5) } do
			for _, lamp in s.lamps() do
				lamp.PointLight.Brightness = 0
			end
			s.stand(at)
			s.world.run(0.6)
			table.insert(passed, #s.lamps(true))
		end
		t.eq(passed[1], 2, "from the power house")
		t.eq(passed[2], 2, "from the cooling hall")
	end)

	t.test("the chip says how far off it is from another floor, and just the name in the hall", function()
		local on = setupHud(true)
		on.go(V(0, 3, 20), V(0, 3, -25), { place = "COMMAND", title = "SILOS" })
		t.eq(on.label(), "SILOS")
		on.go(V(0, -17, -10), V(0, 3, -25), { place = "COMMAND", title = "SILOS B" })
		t.ok(string.match(on.label(), "^SILOS B  %d+$"), on.label())
		-- The car in the yard is not reached from the basement next to it.
		on.go(V(25, -17, 27), V(18, 3, 40), { place = "YARD", title = "THE CAR", near = 25 })
		t.ok(on.label() ~= "THE CAR", on.label())
		local off = setupHud(false)
		off.go(V(0, 3, 20), V(0, 3, -25), { place = "HALL", title = "SILOS" })
		t.eq(off.label(), "SILOS")
	end)

	t.test("on a stair the way follows the flights, down and up", function()
		local s = setupHud(true)
		local down, up = V(45, 3, 4.75), V(45, -17, 13)
		for _, ends in { { down, up }, { up, down }, { V(-36.5, 3, -39), V(-0.5, -17, -38) }, { V(66, -7, 4.75), up }, { V(55, -3, 4.75), up }, { V(55, -10.8, 13), down } } do
			local at = ends[1]
			local path = s.Hud.path(at, ends[2])
			t.ok(near(path[#path], ends[2]), "it gets there")
			t.ok(#path >= 2, "round the corners")
			for _, point in path do
				local count = math.max(1, math.ceil((point - at).Magnitude))
				for step = 0, count do
					local here = at:Lerp(point, step / count)
					local floor = floorUnder(s.Base, here)
					t.ok(math.abs(here.Y - 3 - floor) < 1.3, `{here} is {here.Y - floor} over the floor`)
				end
				at = point
			end
		end
	end)

	t.test("on the level it is one straight line, on or off", function()
		for _, isBigger in { false, true } do
			local s = setupHud(isBigger)
			local path = s.Hud.path(V(0, 3, 0), V(10, 5.6, 10))
			t.eq(#path, 1)
			t.ok(near(path[1], V(10, 3, 10)))
		end
	end)

	t.test("the marks lie on the slope for somebody who is lost there", function()
		local s = setupHud(true)
		s.world.services.Workspace.Raycast = function(_, from, way)
			if way.X ~= 0 or way.Z ~= 0 then
				return nil
			end
			local y, normal = floorUnder(s.Base, from)
			return if from.Y - y <= -way.Y then { Position = V(from.X, y, from.Z), Normal = normal, Distance = from.Y - y } else nil
		end
		for _, case in { { V(45, 3, 4.75), "POWER" }, { V(45, -17, 13), "SILOS" }, { V(-36.5, 3, -39), "FOOD" } } do
			local from = case[1]
			for _, mark in s.cues:GetChildren() do
				if mark.Name == "WayMark" then
					mark.Transparency = 1
				end
			end
			s.go(from, s.Base.standAt(s.Base.Consoles[case[2]]))
			s.world.run(25, 0.1)
			local shown, tilted = 0, 0
			for _, mark in s.cues:GetChildren() do
				if mark.Name == "WayMark" and mark.Transparency < 1 then
					shown += 1
					local at = mark.CFrame.Position
					local y, normal = floorUnder(s.Base, at + V(0, 0.5, 0))
					t.ok(math.abs(at.Y - y) < 0.08, `{at} is {at.Y - y} off the floor`)
					-- A disc's axis is its X.
					t.ok(math.abs(mark.CFrame.RightVector:Dot(normal)) > 0.99, "flat on it")
					tilted += if normal.Y < 0.95 then 1 else 0
				end
			end
			t.eq(shown, 5, case[2])
			t.ok(tilted >= 3, `{tilted} on the slope`)
		end
	end)

	t.test("each room has its name in a duty", function()
		local on = setupDuty(true)
		local NAMES = {
			SILOS = "COMMAND", DOORS = "COMMAND", AVIATION = "CONTROL ROOM", RELAY = "CONTROL ROOM", POWER = "POWER HOUSE", FUSES = "POWER HOUSE",
			COOLANT = "COOLING HALL", WATER = "WATER ROOM", FOOD = "FOOD STORE", AIR = "FOOD STORE",
		}
		for name, wanted in NAMES do
			on.strike(name, on.Base.markerOf(on.Base.Consoles[name]).Position)
			local duty = on.duty()
			t.eq(duty.title, name)
			t.eq(duty.place, wanted, name)
		end
		on.strike("X", V(50, 3, 4.75))
		t.eq(on.duty().place, "STAIRS")
		on.strike("Y", V(-20, -10, -40))
		t.eq(on.duty().place, "STAIRS")
		local off = setupDuty(false)
		off.strike("SILOS", V(0, 4, -24))
		t.eq(off.duty().place, "HALL")
		off.strike("WATER", V(60, 5, 9))
		t.eq(off.duty().place, "WATER ROOM")
	end)

	t.test("the locked stores keep their places", function()
		for _, isBigger in { false, true } do
			for name, wanted in { Storage = "YARD", Comms = "YARD", GuardHut = "YARD", Locker = if isBigger then "COMMAND" else "HALL" } do
				local s = setupDuty(isBigger)
				s.has, s.shut = "Crowbar", name
				local duty = s.duty()
				t.eq(duty.title, "LOCKED STORE", name)
				t.eq(duty.place, wanted, name)
			end
		end
	end)

	t.test("standing on the other side of a wall is not being there", function()
		-- Two jobs: a fire far off, and a wheel through the wall.
		for _, isBigger in { false, true } do
			local s = setupDuty(isBigger)
			local wheel = V(30, -15.8, -7.1)
			s.wheels = { { at = wheel }, { at = V(23.5, -15.8, -28.9) } }
			s.stand(V(30, -17, -3))
			s.hazard("Fire", V(20, -20, 24))
			t.eq(s.duty().title, "FIRE")
			s.round:SetAttribute("Hazards", serde.encode("json", {
				{ id = 1, kind = "Fire", x = 20, y = -20, z = 24, endsAt = 0 },
				{ id = 2, kind = "Flood", x = 0, y = 0, z = 0, endsAt = 0 },
			}))
			t.eq(s.duty(2.5).title, if isBigger then "FIRE" else "FLOOD", tostring(isBigger))
		end
	end)

	t.test("a drone is met outside in the bigger base, under it or on the roof", function()
		local on = setupDuty(true)
		for _, case in { { V(20, 14, 60), V(20, 3, 60), "YARD" }, { V(-10, 40, 5), V(-10, 30, 5), "ROOF" }, { V(60, 25, -14), V(0, 3, 44), "YARD" } } do
			on.hazard("Drones", case[1])
			local duty = on.duty()
			t.ok(near(V(duty.x, duty.y, duty.z), case[2]), `{duty.x}, {duty.y}, {duty.z}`)
			t.eq(duty.place, case[3])
		end
		local off = setupDuty(false)
		off.hazard("Drones", V(20, 14, 60))
		local duty = off.duty()
		t.ok(near(V(duty.x, duty.y, duty.z), V(20, 3, 30)))
	end)

	t.test("command tells a new player which floor", function()
		for _, case in {
			{ true, "POWER", V(0, 3, 0), "That is downstairs. Take the pole or stairs." },
			{ true, "WATER", V(0, -17, 0), "The water room. Through the cooling hall." },
			{ true, "AVIATION", V(0, 3, 0), "Up the ladder. The glass room." },
			{ true, "SILOS", V(0, 3, 0), "Command here. SILOS needs you. Go." },
			{ false, "WATER", V(0, 3, 0), "The water room. Door on the right wall." },
		} do
			local s = setupDuty(case[1])
			s.stand(case[3])
			s.strike(case[2], if case[1] then s.Base.markerOf(s.Base.Consoles[case[2]]).Position else V(60, 5, 9))
			s.duty(11)
			t.eq(s.said[1], case[4])
			for text in string.gmatch(case[4], ".+") do
				local _, words = string.gsub(text, "%S+", "")
				t.ok(words <= 8, text)
			end
		end
	end)

	t.test("the quiet does not wait for somebody in the basement, only for one outside", function()
		local function rest(isBigger, at)
			local world, me = newWorld(isBigger)
			world.stubs["src/server/Items"] = { lying = function()
				return {}
			end }
			world.stubs["src/server/Props"] = { place = function() end, fit = function() end }
			world.stubs["src/server/Upgrades"] = { has = function() end, lend = function() end }
			local round = world.new("Folder", "Round")
			round:SetAttribute("State", "Quiet")
			local Errands = world.load("src/server/Errands")
			Errands.build(world.new("Model", "CommandRoom"), round)
			world.services.Workspace:SetAttribute("Errand", 1)
			world.run(0.3, 0.1)
			t.eq(#Errands.list(), 2, "two masts")
			me.Character.HumanoidRootPart.Position = at
			local from, seconds = world.clock, nil
			world.spawn(function()
				Errands.rest()
				seconds = world.clock - from
			end)
			world.run(40, 0.1)
			return seconds
		end
		local power, stairs, yard, roof = V(30, -17, 10), V(50, -5, 4.75), V(-60, 3, 30), V(-6, 30, -3)
		t.ok(rest(true, power) < 6, "in the power house")
		t.ok(rest(true, stairs) < 6, "on the stairs")
		t.ok(rest(true, V(33, 30, 26)) < 6, "in the control room")
		t.ok(rest(true, yard) > 25, "in the yard")
		t.ok(rest(true, roof) > 25, "on the roof")
		t.ok(rest(false, V(60, 3, 9)) > 25, "off, the water room is out")
		t.ok(rest(false, V(0, 3, 0)) < 6, "off, the hall is home")
	end)

	t.test("a new game starts at SILOS in the bigger base, and at POWER without it", function()
		local function first(isBigger, broken)
			local world = newWorld(isBigger)
			local forced = nil
			world.stubs["src/server/Crisis"] = {
				start = function() end,
				stop = function() end,
				force = function(kind)
					forced = kind
				end,
			}
			world.stubs["src/server/Outage"] = {}
			local round = world.new("Folder", "Round")
			local Opening = world.load("src/server/Opening")
			Opening.setup(round)
			world.spawn(Opening.run, round, broken)
			local text = round:GetAttribute("Briefing")
			world.run(60, 0.1)
			return forced, text
		end
		local kind, text = first(true, {})
		t.eq(kind, "Lockout")
		t.ok(string.find(text, "SILOS is running hot", 1, true), text)
		t.eq(first(true, { "SILOS" }), "Breakers")
		t.eq(first(false, {}), "Breakers")
		t.eq(first(false, { "POWER" }), "Lockout")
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

	t.test("the new openings are as long as the old ones, and the others are not touched", function()
		local old, new = openings(false), openings(true)
		for name, shots in old do
			t.eq(#new[name], #shots, name)
			for index, shot in shots do
				local other = new[name][index]
				t.eq(other.seconds, shot.seconds, `{name} {index}`)
				local isMoved = name == "FIRESTORM" or name == "HIGH WATER"
				t.eq(near(other.from.Position, shot.from.Position), not isMoved, `{name} {index}`)
			end
		end
		t.ok(near(old.FIRESTORM[1].from.Position, V(-34, 20, 26)))
	end)

	t.test("each new camera is in a room with what it looks at, and nothing stands between", function()
		local new, Base = openings(true)
		local up = V(0, 4, 0)
		local doorway
		for _, door in Base.Doors do
			doorway = if door.name == "Water" then door else doorway
		end
		local SUBJECTS = {
			{ new.FIRESTORM[1], "POWER", Base.Burns.POWER.at + up },
			{ new.FIRESTORM[2], "FOOD", Base.Burns.FOOD.at + up },
			-- The mouth of the doorway, on this side of the wall.
			{ new["HIGH WATER"][1], "COOLING", V(doorway.hole.x0 - 0.3, doorway.hole.y0 + 5, doorway.near.Z) },
			{ new["HIGH WATER"][2], "WATER", V(62, 5.5, 3) + Base.WATER_SHIFT },
		}
		-- What is sure to stand there: consoles, the pole, the power machinery.
		local solid = {}
		local function add(frame, size)
			table.insert(solid, { frame = frame, half = size / 2 })
		end
		for _, console in Base.Consoles do
			add(console.base * roblox.CFrame.new(0, 3.8, 0), V(5.6, 7.6, 1.8))
		end
		add(roblox.CFrame.new(Base.Pole.x, 0, Base.Pole.z), V(1.2, 100, 1.2))
		for _, x in { -6.5, -2, 2.5 } do
			add(Base.POWER_MACHINE * roblox.CFrame.new(x, 6.4, -4.2), V(2.6, 12.8, 2.6))
		end
		add(Base.POWER_MACHINE * roblox.CFrame.new(-10.9, 3.5, -1.2), V(5, 7, 4.4))
		local function isSolid(p)
			for _, thing in solid do
				local at = thing.frame:PointToObjectSpace(p)
				if math.abs(at.X) < thing.half.X and math.abs(at.Y) < thing.half.Y and math.abs(at.Z) < thing.half.Z then
					return true
				end
			end
			return false
		end
		for number, item in SUBJECTS do
			local shot, box, subject = item[1], boxOf(Base, item[2]), item[3]
			t.ok(inside(box, subject, 0.25), `{number}: what it shows is in {item[2]}`)
			for step = 0, 10 do
				local frame = shot.from:Lerp(shot.to, step / 10)
				local at = frame.Position
				-- Room for the lens to shake without going into a wall.
				t.ok(inside(box, at, 0.9), `{number}: the camera at {at}`)
				local way = subject - at
				t.ok(way.Magnitude > 4, `{number}: not too close`)
				local off = math.deg(math.acos(math.clamp(way.Unit:Dot(frame.LookVector), -1, 1)))
				t.ok(off < (shot.view or 60) / 2 - 8, `{number}: {off} degrees off`)
				local count = math.ceil(way.Magnitude * 4)
				for part = 0, count do
					local p = at + way * (part / count)
					t.ok(inside(box, p, 0.2) and not isSolid(p), `{number}: {p} is in the way`)
				end
			end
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
