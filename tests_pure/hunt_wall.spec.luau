--!nocheck
-- The big wall on a hunting day (client/HuntWall.luau, shared/HuntMap.luau) and the
-- low table that takes the place of the one with a screen (server/HuntTable.luau).
-- What it says and where it is. How it looks: tools/preview/board.luau, and Studio.

local BOOK = { { "HARBOR", "WINTER", "COPPER" }, { "CANYON", "MARBLE", "SILVER" }, { "FALCON", "GARNET", "TIMBER" }, { "ANCHOR", "SUMMIT", "BARREL" } }
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")

local PLUGS = { "STRIKE", "RADAR", "COMMS" }
local HUNT = { stage = "Hold", trace = 5, most = 12, ready = 1, place = "DEPOT", out = { "STATION" }, plugs = PLUGS, pulled = {} }
local START = { stage = "Hold", trace = 1, most = 12, ready = 0, out = {}, plugs = PLUGS, pulled = {} }

local function with(from, changes)
	local copy = table.clone(from)
	for key, value in changes do
		copy[key] = value
	end
	return copy
end

local function setup(isWide)
	local world = Pretend.new(".")
	world.services.Workspace:SetAttribute("WideMap", isWide ~= false)
	local me = world.addPlayer("Me", 1)
	world.localPlayer = me
	rawget(world.services.Players, "_").props.LocalPlayer = me
	world.services.StarterGui = world.new("StarterGui", "StarterGui")
	rawget(world.services.StarterGui, "_").props.SetCoreGuiEnabled = function() end
	world.stubs["src/client/Sounds"] = { play = function() end }
	world.stubs["src/client/PhaseHud"] = {
		rect = function() return nil end,
		origin = function() return roblox.Vector2.new(0, 0) end,
		follow = function() end,
		reserve = function() end,
		row = function()
			return 0, 1, false
		end,
	}
	local round = world.new("Folder", "Round")
	for _, name in { "Hunt", "HuntBoard", "HuntOrder", "HuntSay" } do
		round:SetAttribute(name, "")
	end
	round.Parent = world.services.ReplicatedStorage
	local part = world.new("Part", "MapWall")
	part.Size = roblox.Vector3.new(57.4, 16.4, 0.6)
	local MapWall = world.load("src/client/MapWall")
	local s = { world = world, round = round, me = me, wall = MapWall.new(part), MapWall = MapWall }
	function s.set(name, value)
		round:SetAttribute(name, if type(value) == "table" then serde.encode("json", value) else value)
	end
	function s.run(seconds)
		world.run(seconds, 1 / 20)
	end
	world.load("src/client/HuntHud").start(round)
	s.page = MapWall.huntPage()
	function s.find(name)
		return s.page:FindFirstChild(name, true)
	end
	function s.lit()
		local count, shown = 0, 0
		local paper = s.find("STRIKE").TextColor3
		for index = 1, 12 do
			local dot = s.find(`Dot{index}`)
			shown += if dot.Visible then 1 else 0
			count += if dot.Visible and dot.BackgroundColor3 == paper then 1 else 0
		end
		return count, shown
	end
	return s
end

return function(t)
	t.test("nothing of it outside a hunting day, and nothing is drawn before one", function()
		local s = setup()
		s.run(0.2)
		t.eq(s.page.Visible, false)
		t.eq(#s.page:GetChildren(), 0)
		s.set("Hunt", START)
		s.set("HuntBoard", { book = BOOK, names = { "REYES", "HOLT" }, shift = 1 })
		s.run(0.2)
		t.eq(s.page.Visible, true)
		local made = #s.page:GetDescendants()
		s.set("Hunt", "")
		s.set("HuntBoard", "")
		s.run(0.2)
		t.eq(s.page.Visible, false)
		s.set("Hunt", HUNT)
		s.set("HuntBoard", { book = BOOK, names = { "SATO", "HOLT" }, shift = 1 })
		s.run(0.2)
		t.eq(#s.page:GetDescendants(), made, "the second day draws nothing new")
	end)

	t.test("the names, the places and what EON still has", function()
		local s = setup()
		s.set("Hunt", START)
		s.set("HuntBoard", { book = BOOK, names = { "REYES", "HOLT" }, shift = 1 })
		s.run(0.2)
		t.eq(s.find("Wins").Text, "0 OF 3")
		t.eq(s.find("Word"), nil, "the word is in the code book only")
		t.eq(s.find("Name1").Text .. s.find("Name2").Text, "REYESHOLT")
		t.eq(s.find("Reach").Text, "NOT FOUND YET")
		for _, name in { "DEPOT", "STATION", "PLANT" } do
			t.eq(s.find(name).Visible, true)
			t.eq(s.find("Here" .. name).Visible, false)
		end
		local plain = s.find("PLANT").TextColor3
		s.set("Hunt", with(HUNT, { pulled = { "RADAR" } }))
		s.set("HuntBoard", { book = BOOK, names = { "SATO", "HOLT" }, shift = 2 })
		s.run(3)
		t.eq(s.find("Name1").Text, "SATO")
		t.eq(s.find("HereDEPOT").Visible, true)
		t.eq(s.find("DEPOT").Visible, false, "its name is on the red tag now")
		t.eq(s.find("STATION").TextColor3 ~= plain, true, "one that is out goes dim")
		t.eq(s.find("Reach").Text, "1 PLUG IN REACH")
		t.eq(s.find("StrikeRADAR").Visible, true)
		t.eq(s.find("StrikeSTRIKE").Visible, false)
		-- It hides again: all three are open, and none is red.
		s.set("Hunt", with(START, { plugs = { "STRIKE", "COMMS" }, most = 8, trace = 0 }))
		s.run(3)
		t.eq(s.find("HereDEPOT").Visible, false)
		t.eq(s.find("STATION").TextColor3, plain)
		t.eq(s.find("StrikeRADAR").Visible, true)
	end)

	t.test("what EON has learned: the road, the number and the plug, once it is found", function()
		local s = setup()
		s.set("HuntBoard", { book = BOOK, names = { "REYES", "HOLT" }, shift = 1 })
		s.set("Hunt", HUNT)
		s.run(0.2)
		local here = s.find("HereDEPOT")
		local function up(name)
			return here:FindFirstChild(name).Visible
		end
		t.ok(up("RouteJUMP") and not up("RouteROUND") and not up("ShutJUMP") and not up("WatchedJUMP"))
		t.eq(s.find("Warning").Text, "")
		t.eq(s.find("LockSTRIKE").Visible, false)

		s.set("Hunt", with(HUNT, { prep = { shut = "JUMP", count = 3, how = "Sealed", locked = "STRIKE" } }))
		s.run(0.2)
		t.ok(up("RouteROUND") and up("ShutJUMP"), "the line goes the other way")
		t.ok(not up("RouteJUMP") and not up("ShutROUND"))
		t.eq(s.find("Warning").Text, "GO WITH 3: ONE IS SEALED")
		t.eq(s.find("Warning").Position.X.Offset, 908, "under the dots it is about")
		t.eq(s.find("LockSTRIKE").Visible, true)
		t.eq(s.find("LockRADAR").Visible, false)

		s.set("Hunt", with(HUNT, { prep = { watched = "ROUND", count = 1, how = "Gone" } }))
		s.run(0.2)
		t.ok(up("RouteJUMP") and up("WatchedROUND") and not up("ShutJUMP"))
		t.eq(s.find("Warning").Text, "GO WITH 1: IT RUNS")
		s.set("Hunt", START)
		s.run(0.2)
		t.eq(s.find("Warning").Text, "")
		t.eq(s.find("LockSTRIKE").Visible, false)
	end)

	t.test("the trace: a dot for each, wider with fewer plugs, inside its bar", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.set("HuntBoard", { book = BOOK, names = { "REYES", "HOLT" }, shift = 1 })
		s.run(0.2)
		t.eq((s.lit()), 5)
		t.eq(select(2, s.lit()), 12)
		s.set("Hunt", with(HUNT, { trace = 3, most = 8 }))
		s.run(2)
		t.eq((s.lit()), 3)
		t.eq(select(2, s.lit()), 8)
		local Wall = s.world.load("src/client/HuntWall")
		for _, most in { 4, 8, 12 } do
			local dots = Wall.dots(most)
			t.eq(#dots, most)
			local right = 372
			for _, dot in dots do
				t.ok(dot[1] >= right - 0.01 and dot[2] > 20)
				right = dot[1] + dot[2]
			end
			t.ok(math.abs(right - 1308) < 0.01, `ends at {right}`)
		end
		t.eq(Wall.reach(3), "3 PLUGS IN REACH")
		t.eq(Wall.reach(0, true), "NO LINE, NO TRACE")
	end)

	t.test("what has to be compared has one colour, here and on the phone, and nothing else has it", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.set("HuntBoard", { book = BOOK, names = { "REYES", "HOLT" }, shift = 1 })
		s.run(0.2)
		local call = s.world.load("src/client/HuntHud").call({ name = "REYES", word = "HARBOR" })
		local color = s.find("Name1").TextColor3
		t.eq(string.match(call, 'color="#(%x+)"'), string.format("%02X%02X%02X", math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255)))
		local count = 0
		for _, item in s.page:GetDescendants() do
			count += if item.ClassName == "TextLabel" and item.TextColor3 == color then 1 else 0
		end
		t.eq(count, 2)
	end)

	t.test("a picture still goes over it, and the wave rests under it", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.set("HuntBoard", { book = BOOK, names = { "REYES", "HOLT" }, shift = 1 })
		s.run(0.2)
		local feed = s.MapWall.openFeed()
		t.ok(feed.ZIndex > s.page.ZIndex)
		s.MapWall.closeFeed()
		t.eq(s.page.Visible, true)
		local sets = 0
		for _, item in s.me.PlayerGui.MapWallGui:GetDescendants() do
			if item.ClassName == "Path2D" then
				local own = item.SetControlPoints
				rawget(item, "_").props.SetControlPoints = function(...)
					sets += 1
					own(...)
				end
			end
		end
		s.wall:animate()
		t.eq(sets, 0)
		s.page.Visible = false
		s.wall:animate()
		t.eq(sets, 1)
	end)

	t.test("the map: every line fits one Path2D, stays near the wall, and joins what it is cut from", function()
		local Map = setup().world.load("src/shared/HuntMap")
		local heights = Map.heights()
		t.ok(#heights > 40 and #heights < 420, `{#heights} lines`)
		local total = 0
		for _, line in heights do
			total += #line.points // 2
			t.ok(#line.points // 2 <= Map.MOST)
			for index = 1, #line.points, 2 do
				local x, y = Map.toWall(line.points[index], line.points[index + 1])
				t.ok(x > -20 and x < 1700 and y > -20 and y < (Map.Z1 - Map.Z0) * Map.SCALE + 20, `{x}, {y}`)
			end
		end
		t.ok(total < 16000, `{total} points`)
		local long = {}
		for index = 1, 1000 do
			long[index] = index
		end
		local pieces, last = Map.split(long), nil
		for _, piece in pieces do
			if last then
				t.eq(piece[1], last[#last - 1])
				t.eq(piece[2], last[#last])
			end
			last = piece
		end
		t.eq(last[#last], 1000)
	end)

	t.test("the marks are the day's places, at the machines, and each road ends there", function()
		local s = setup()
		local Map, Plan = s.world.load("src/shared/HuntMap"), s.world.load("src/shared/MapPlan")
		for _, site in s.world.load("src/shared/HuntDay").SITES do
			local mark = Map.markOf(site.name)
			t.eq(mark.part, site.part)
			local place = Plan.PLACES[site.part]
			local far = math.sqrt((place.x - mark.x) ^ 2 + (place.z - mark.z) ^ 2)
			t.ok(far < 105, `{site.name} is {far} studs off`)
			local road = Map.route(mark)
			t.eq(road[#road - 1], mark.x)
			t.eq(road[#road], mark.z)
			local x, y = Map.toWall(mark.x, mark.z)
			-- Between the words, under the trace, and over the foot of the wall.
			t.ok(x > 400 and x < 1300 and y > 100 and y < 390, `{site.name} at {x}, {y}`)
		end
	end)

	t.test("without the wide map: the three ways and no country", function()
		local s = setup(false)
		s.set("Hunt", HUNT)
		s.set("HuntBoard", { book = BOOK, names = { "REYES", "HOLT" }, shift = 1 })
		s.run(0.2)
		local paths = 0
		for _, item in s.page:GetDescendants() do
			paths += if item.ClassName == "Path2D" then 1 else 0
		end
		t.eq(paths, 6)
		t.eq(s.find("HereDEPOT").Visible, true)
	end)

	t.test("the computer on the middle table stays, and the code book lies under the view of it", function()
		local world = Pretend.new(".")
		local room = world.new("Model", "CommandRoom")
		local screen = world.new("Part", "TableScreen")
		screen.Transparency = 0
		screen.Parent = room
		local round = world.new("Folder", "Round")
		round:SetAttribute("Hunt", "")
		world.load("src/server/HuntTable").setup(room, round)
		local low = room.HuntTable:GetChildren()
		t.ok(#low > 5)
		local prompt = room.HuntTable:FindFirstChild("CodeBookPrompt", true)
		t.eq(prompt.Enabled, false)
		round:SetAttribute("Hunt", "{}")
		t.eq(prompt.Enabled, true)
		t.eq(screen.Transparency, 0)
		for _, item in low do
			t.eq(item.CanCollide, false)
			-- The screen's lower edge is at 5.
			t.ok(item.Position.Y + 0.4 < 5.1)
		end
	end)

	t.test("the map is up from the first second of a game, and only a result takes its place", function()
		local s = setup()
		s.set("State", "Quiet")
		s.set("OnShift", true)
		s.run(0.2)
		t.eq(s.page.Visible, true)
		t.eq(s.find("Reach").Text, "NOT FOUND YET")
		t.eq(s.find("Name1").Text, "")
		s.set("Hunt", START)
		s.set("HuntBoard", { book = BOOK, names = { "REYES", "HOLT" }, shift = 1 })
		s.set("State", "Assault")
		s.run(0.2)
		t.eq(s.page.Visible, true)
		s.set("Hunt", "")
		s.set("HuntBoard", "")
		s.set("State", "Result")
		s.run(0.2)
		t.eq(s.page.Visible, false)
		s.set("Wins", 1)
		s.set("State", "Quiet")
		s.run(0.2)
		t.eq(s.page.Visible, true)
		t.eq(s.find("Wins").Text, "1 OF 3")
		s.set("OnShift", false)
		s.run(0.2)
		t.eq(s.page.Visible, false)
	end)

	t.test("the code book: read on the table and in the hand, and put down by walking away", function()
		local s = setup()
		local world, V3 = s.world, roblox.Vector3.new
		local room = world.new("Folder", "Room")
		for _, name in { "TableTop", "TableBase" } do
			local disc = world.new("Part", name)
			disc.Transparency = 1
			disc.Parent = room
		end
		room.Parent = world.services.Workspace
		world.load("src/server/HuntTable").setup(room, s.round)
		world.stubs["src/client/Foley"] = { at = function() end }
		world.services.Lighting = world.new("Lighting", "Lighting")
		world.load("src/client/CodeBook").start(room, s.round)
		s.set("Hunt", START)
		s.set("HuntBoard", { book = BOOK, names = { "REYES", "HOLT" }, shift = 3 })
		local character = world.new("Model", "Me")
		local root = world.new("Part", "HumanoidRootPart")
		root.Position = V3(0, 3, 4)
		root.Parent = character
		character.Parent = world.services.Workspace
		rawget(s.me, "_").props.Character = character
		s.run(0.3)
		local sheet = room.HuntTable.DecorCodePage
		local prompt = sheet.CodeBookPrompt
		t.eq(prompt.Enabled, true)
		-- The clock beside it: the time of day, and the call's own while there is one.
		local dial = s.me.PlayerGui.DecorClockFaceGui
		t.ok(string.match(dial:FindFirstChild("Time", true).Text, "^%d%d:%d[05]$"), dial:FindFirstChild("Time", true).Text)
		t.eq(dial:FindFirstChild("Line", true).Text, "")
		s.set("HuntOrder", { id = 1, name = "REYES", word = "SILVER", line = 3, hour = 14.6, seconds = 28, endsAt = 1e9 })
		s.run(0.3)
		t.eq(dial:FindFirstChild("Time", true).Text, "14:36")
		t.eq(dial:FindFirstChild("Line", true).Text, "LINE 3")
		s.set("HuntOrder", "")
		t.ok((sheet.Position - root.Position).Magnitude < prompt.MaxActivationDistance)
		local onTable = s.me.PlayerGui.DecorCodePageGui
		t.eq(onTable.Enabled, true)
		t.eq(onTable:FindFirstChild("Word23", true).Text, "SILVER")
		t.eq(onTable:FindFirstChild("Number", true).Text, "PAGE 3")
		local held = s.me.PlayerGui.CodeBook
		t.eq(held.Enabled, false)
		prompt.Triggered:Fire(s.me)
		t.eq(held.Enabled, true)
		t.eq(held:FindFirstChild("Word42", true).Text, "SUMMIT")
		prompt.Triggered:Fire(s.me)
		t.eq(held.Enabled, false)
		prompt.Triggered:Fire(s.me)
		root.Position = V3(0, 3, 24)
		s.run(0.3)
		t.eq(held.Enabled, false, "left behind")
	end)
end
