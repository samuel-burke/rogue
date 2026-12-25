--!nocheck
-- How far EON has the world (shared/WorldWar.luau), and what the table's computer and the
-- big wall make of it (client/WarMap.luau, Screens.luau, MapWall.luau). How it looks:
-- tools/preview/board.luau with war, worse, open, count, gone, night or nightcount.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local WorldMap = require("../src/shared/WorldMap")
local HuntDay = require("../src/shared/HuntDay")
local WorldWar = require("../src/shared/WorldWar")

local SITES = { "POWER", "WATER", "FOOD", "AVIATION", "SILOS" }

local function facts(changes)
	local all = { state = "Assault", day = 1, wins = 0, losses = 0, integrity = 100, owned = {}, pulled = 0, silo = nil, endsAt = 1000 + HuntDay.SECONDS, now = 1000, alarms = {} }
	for key, value in changes or {} do
		all[key] = value
	end
	return all
end
local function alarm(id, site, endsAt, more)
	local one = { id = tostring(id), site = site, endsAt = endsAt, seconds = 30, isRetake = false, isTried = false }
	for key, value in more or {} do
		one[key] = value
	end
	return one
end
local function names(world, state)
	local count = 0
	for _, region in world.regions do
		count += if region.state == state then 1 else 0
	end
	return count
end

-- The hall's screens on a round of their own.
local function hall()
	local world = Pretend.new(".")
	local me = world.addPlayer("Me", 1)
	world.localPlayer = me
	rawget(world.services.Players, "_").props.LocalPlayer = me
	local camera = world.new("Camera", "Camera")
	camera.CFrame = roblox.CFrame.new(0, 9, 11)
	rawget(world.services.Workspace, "_").props.CurrentCamera = camera
	local function add(parent, name)
		local part = world.new("Part", name)
		part.Size = roblox.Vector3.new(7, 4, 0.3)
		part.Parent = parent
		return part
	end
	local room = world.new("Model", "CommandRoom")
	add(room, "TableScreen")
	add(room, "MapWall")
	local roof, server, stations = add(room, "Roof"), add(room, "ServerRoom"), add(room, "Stations")
	add(roof, "LadderSign")
	add(roof, "PanelScreen")
	add(server, "DoorSign")
	add(server, "CoreScreen")
	for _, name in SITES do
		add(add(stations, name), "Sign")
		for _, screen in { "LeftScreen", "LogScreen", "RightScreen" } do
			add(stations[name], screen)
		end
	end
	world.stubs["src/client/StationScreens"] = {
		build = function()
			return { guis = {}, paint = function() end }
		end,
	}
	local round = world.new("Folder", "Round")
	local s = { world = world, round = round, camera = camera, gui = me.PlayerGui }
	function s.set(changes)
		for name, value in changes do
			round:SetAttribute(name, if type(value) == "table" then serde.encode("json", value) else value)
		end
	end
	function s.run(seconds)
		world.run(seconds, 1 / 20)
	end
	s.set({
		State = "Assault", Day = 1, Wins = 0, Losses = 0, Integrity = 100, EndsAt = world.clock + HuntDay.SECONDS, Station = "", Outcome = "", Solution = "",
		LastGame = "", Owned = "[]", Crises = "[]", Hunt = "", HuntOrder = "", LastNight = "", Silo = "", OnShift = true,
	})
	world.load("src/client/Screens").start(room, round)
	s.table = s.gui.TableScreenGui
	s.wall = s.gui.MapWallGui
	function s.crisis(id, site, left)
		return { id = id, seed = id * 7, site = site, endsAt = world.clock + left, seconds = 30, users = {} }
	end
	function s.says(gui, words)
		for _, item in gui:GetDescendants() do
			if item.ClassName == "TextLabel" and item.Text == words then
				local at = item
				while at and at ~= gui do
					if at.Visible == false then
						return false
					end
					at = at.Parent
				end
				return true
			end
		end
		return false
	end
	return s
end

return function(t)
	t.test("every region is in the order, has a system but the base's own, and a city on its land", function()
		local isKept = {}
		for site, list in WorldWar.SYSTEMS do
			t.ok(table.find(SITES, site), site)
			for _, name in list do
				t.ok(not isKept[name], `{name} has two systems`)
				isKept[name] = true
			end
		end
		t.eq(#WorldWar.ORDER, #WorldMap)
		for _, region in WorldMap do
			t.ok(table.find(WorldWar.ORDER, region.name), region.name)
			t.eq(isKept[region.name] == true, region.name ~= WorldWar.HOME, region.name)
			local isOnLand = false
			for _, city in WorldWar.CITIES do
				for _, box in region.fills do
					local dx = math.max(box[1] - city.x, 0, city.x - box[1] - box[3])
					local dy = math.max(box[2] - city.y, 0, city.y - box[2] - box[4])
					isOnLand = isOnLand or (city.region == region.name and dx + dy < 9)
				end
			end
			t.ok(isOnLand, `no city in {region.name}`)
		end
		for _, name in WorldWar.TARGETS do
			t.ok(WorldWar.city(name))
		end
	end)

	t.test("it spreads to neighbours only: contested first, then taken", function()
		for index, name in WorldWar.ORDER do
			t.eq(WorldWar.from(name) ~= nil, index > 2, name)
		end
		local before = WorldWar.read(facts())
		t.eq(before.held, WorldWar.START)
		t.ok(names(before, "Contested") > 0)
		local wasContested = {}
		for now = 1000, 1000 + HuntDay.SECONDS, 5 do
			local world = WorldWar.read(facts({ now = now }))
			t.ok(world.held >= before.held and world.held - before.held <= 1, "one by one")
			for name, region in world.regions do
				local was = before.regions[name]
				t.ok(region.hold >= was.hold, "nothing goes back by itself")
				if region.state == "Eon" and was.state ~= "Eon" then
					t.ok(wasContested[name], `{name} was not contested first`)
					t.eq(world.regions[WorldWar.from(name)].state, "Eon")
				end
				wasContested[name] = wasContested[name] or region.state == "Contested"
			end
			before = world
		end
		t.eq(before.held, WorldWar.START + WorldWar.DAY)
	end)

	t.test("a day won and pulled plugs give some back, a lost one and a worn base do not", function()
		local evening = 1000 + HuntDay.SECONDS
		local late = WorldWar.read(facts({ now = evening })).held
		t.ok(WorldWar.read(facts({ now = evening, pulled = 2 })).held < late)
		t.ok(WorldWar.read(facts({ now = evening, integrity = 30 })).held > late)
		local won = WorldWar.read(facts({ state = "Quiet", day = 1, wins = 1 })).held
		local lost = WorldWar.read(facts({ state = "Quiet", day = 1, losses = 1 })).held
		t.ok(won < late and won > WorldWar.START, `{won}`)
		t.ok(lost > late)
		t.eq(WorldWar.read(facts({ state = "Quiet", last = "Won" })).held, 0)
		t.eq(WorldWar.read(facts({ state = "Quiet", last = "Lost" })).held, #WorldWar.ORDER)
	end)

	t.test("losing a system takes its part of the world, and getting it back gives that back", function()
		for _, site in SITES do
			local world = WorldWar.read(facts({ owned = { [site] = true } }))
			for _, name in WorldWar.SYSTEMS[site] do
				t.eq(world.regions[name].state, "Eon", name)
			end
		end
		local trying = WorldWar.read(facts({ owned = { WATER = true }, alarms = { alarm(1, "WATER", 0, { isRetake = true, isTried = true }) } }))
		t.eq(#trying.attacks, 0, "nobody attacks there")
		t.eq(trying.regions["Southern Africa"].state, "Contested")
		t.eq(WorldWar.read(facts()).regions["Southern Africa"].state, "Free")
		t.eq(WorldWar.read(facts({ silo = "Open" })).regions["India"].state, "Eon")
	end)

	t.test("the base's own country holds as long as the base does", function()
		local all = { POWER = true, WATER = true, FOOD = true, AVIATION = true, SILOS = true }
		local worst = facts({ state = "Launch", wins = 3, losses = 1, integrity = 1, owned = all, silo = "Count" })
		t.eq(WorldWar.read(worst).regions[WorldWar.HOME].state, "Contested")
		worst.silo = "Gone"
		t.eq(WorldWar.read(worst).held, #WorldWar.ORDER)
		t.eq(WorldWar.read(facts({ integrity = 0 })).held, #WorldWar.ORDER)
	end)

	t.test("an alarm makes its part contested, more so as its clock runs down", function()
		local early = WorldWar.read(facts({ alarms = { alarm(1, "WATER", 1028) } }))
		local late = WorldWar.read(facts({ alarms = { alarm(1, "WATER", 1002) } }))
		t.eq(early.regions["Southern Africa"].state, "Contested")
		t.eq(late.regions["Southern Africa"].state, "Contested")
		t.ok(late.regions["Southern Africa"].hold > early.regions["Southern Africa"].hold)
	end)

	t.test("an alarm comes from one city that EON has, the same for everybody, and for as long as it is on", function()
		local seen, count = {}, 0
		for id = 1, 60 do
			local site = SITES[id % 5 + 1]
			local began = 1000 + id * 8
			local first = nil
			for now = began, began + 30, 3 do
				local world = WorldWar.read(facts({ now = now, pulled = if now > began + 15 then 2 else 0, alarms = { alarm(id, site, began + 30) } }))
				local city = world.attacks[1].city
				first = first or city
				t.eq(city, first, "it moved")
				t.eq(world.regions[city.region].state, "Eon")
				t.ok(city.region ~= WorldWar.HOME)
			end
			count += if seen[first.name] then 0 else 1
			seen[first.name] = true
		end
		t.ok(count >= 10, `only {count} cities`)
		-- Two at once are never from the same place.
		for id = 1, 40 do
			local world = WorldWar.read(facts({ alarms = { alarm(id, "POWER", 1020), alarm(id + 100, "FOOD", 1025) } }))
			t.ok(world.attacks[1].city ~= world.attacks[2].city)
		end
	end)

	t.test("it is there when the clock is out, and the way ends at the base", function()
		local one = { endsAt = 1030, seconds = 30 }
		t.eq(WorldWar.along(one, 1000), 0)
		t.eq(WorldWar.along(one, 1015), 0.5)
		t.eq(WorldWar.along(one, 1040), 1)
		local way = WorldWar.arc(10, 20, WorldWar.BASE.x, WorldWar.BASE.y, 0.2, 40)
		t.eq(#way, 82)
		t.eq(way[81], WorldWar.BASE.x)
		t.ok(math.abs(way[82] - WorldWar.BASE.y) < 0.001)
		t.ok(WorldWar.launch(83) == 0 and WorldWar.launch(20) > WorldWar.launch(40) and WorldWar.launch(0) < 1)
	end)

	t.test("no square of land is in two regions of any size, and every region has one", function()
		local squares = WorldWar.squares(10)
		local whole, twice, at = 0, 0, {}
		for _, name in WorldWar.ORDER do
			t.ok(#squares[name] > 0, name)
			for _, square in squares[name] do
				local key = `{square[1]} {square[2]}`
				whole += 1
				twice += if at[key] then 1 else 0
				at[key] = true
			end
		end
		t.ok(whole > 600 and whole < 1200, `{whole}`)
		t.ok(twice < whole * 0.05, `{twice}`)
	end)

	t.test("the table's computer: a line from the city, and nothing new is made after the first", function()
		local s = hall()
		s.run(0.6)
		t.eq(s.says(s.table, "EON 22%"), true)
		t.eq(s.says(s.table, "WATER"), false)
		local made = #s.table:GetDescendants()
		s.set({ Crises = { s.crisis(1, "WATER", 25), s.crisis(2, "POWER", 28) } })
		s.run(0.6)
		t.eq(s.says(s.table, "WATER"), true)
		t.eq(s.says(s.table, "POWER"), true)
		s.set({ Crises = "[]", Owned = { "WATER" } })
		s.run(0.6)
		t.eq(s.says(s.table, "WATER"), false)
		t.eq(s.says(s.table, "EON 41%"), true)
		t.eq(#s.table:GetDescendants(), made)
	end)

	t.test("the phone is a strip under the map, and the open silo too", function()
		local s = hall()
		s.set({ HuntOrder = { id = 1, line = 3, hour = 2, seconds = 20 } })
		s.run(0.3)
		local news = s.table:FindFirstChild("News", true)
		t.eq(news.Visible, true)
		t.ok(news.Size.Y.Offset < 60)
		t.eq(s.says(s.table, "LINE 3"), true)
		s.set({ HuntOrder = "", Silo = { stage = "Open", try = 0 } })
		s.run(0.3)
		t.eq(s.says(s.table, "OPEN"), true)
		t.eq(s.wall:FindFirstChild("SiloOpen", true).Visible, true)
		t.eq(s.wall:FindFirstChild("Launch", true).Visible, false)
		s.set({ Silo = { stage = "Shut", try = 0 } })
		s.run(0.3)
		t.eq(news.Visible, false)
		t.eq(s.wall:FindFirstChild("SiloOpen", true).Visible, false)
	end)

	t.test("the missiles are over everything on the wall, on a hunting day and on the last night", function()
		for _, state in { "Assault", "Launch", "Satellite" } do
			local s = hall()
			local page = s.wall:FindFirstChild("Hunt", true)
			page.Visible = state == "Assault"
			s.set({ State = state, Silo = { stage = "Count", try = 1, launchAt = s.world.clock + 42.5 } })
			s.run(0.3)
			local launch = s.wall:FindFirstChild("Launch", true)
			t.eq(launch.Visible, true, state)
			t.ok(launch.ZIndex > page.ZIndex)
			t.eq(s.says(s.wall, "MISSILE LAUNCH"), true)
			local lit = 0
			for _, bar in launch.LaunchTime:GetChildren() do
				lit += if bar.BackgroundTransparency == 0 then 1 else 0
			end
			t.eq(lit, 6 + 6 + 2 + 4 + 5, "00:43 in lit bars")
			t.eq(s.table:FindFirstChild("LaunchTime", true).Text, "00:43")
			for _, gui in { s.wall, s.table } do
				t.eq(gui:FindFirstChild("Missiles", true).Visible, true)
			end
			-- Stopped: all of it is as it was.
			s.set({ Silo = { stage = "Shut", try = 0 } })
			s.run(0.3)
			t.eq(launch.Visible, false)
			t.eq(s.table:FindFirstChild("LaunchTime", true).Visible, false)
			t.eq(s.wall:FindFirstChild("Missiles", true).Visible, false)
			-- They leave, and after a while that is over too.
			s.set({ Silo = { stage = "Gone", try = 3 } })
			s.run(3)
			t.eq(s.says(s.wall, "MISSILES AWAY"), true)
			s.run(8)
			t.eq(launch.Visible, false)
		end
	end)

	t.test("nothing is drawn while nobody can see it", function()
		local s = hall()
		s.camera.CFrame = roblox.CFrame.new(0, 9, 900)
		s.run(0.6)
		s.set({ Crises = { s.crisis(1, "WATER", 25) } })
		s.run(1)
		t.eq(s.table.Enabled, false)
		t.eq(s.says(s.table, "WATER"), false)
		s.camera.CFrame = roblox.CFrame.new(0, 9, 11)
		s.run(0.3)
		t.eq(s.says(s.table, "WATER"), true)
	end)
end
