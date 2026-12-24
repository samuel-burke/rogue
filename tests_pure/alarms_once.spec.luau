--!nocheck
-- The normal game's alarms, fires and drones on a phone's screen: each of them
-- once, one mark at a time and only close by, the rest in the line at the top.
-- CrisisHud, HazardHud, PhaseHud and DutyHud are all real here. The hunting day
-- has its own tests (hunt_hud.spec.luau). How it looks needs a phone.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Vector3, Vector2, CFrame, Enum = roblox.Vector3, roblox.Vector2, roblox.CFrame, roblox.Enum

local SPOTS = {
	POWER = Vector3.new(-30, 4, 0),
	WATER = Vector3.new(30, 4, 0),
	SILOS = Vector3.new(-30, 4, -80),
	AVIATION = Vector3.new(30, 4, -80),
	RELAY = Vector3.new(60, 4, -80),
	FUSES = Vector3.new(90, 4, -80),
}
local MIDDLE = Vector3.new(0, 4, 60) -- far from all of them
local GAMES = { "Splice", "Pressure", "Firewall", "Router", "Signal", "Override", "Reboot", "Decrypt", "Breakers", "Valves", "Lockout", "Manifest", "Radar", "Phish", "Logs", "Isolate", "Patch", "Certs", "Backup", "Flood", "Swipe", "Faces", "Pump", "Shaft", "RadarTwo", "IsolateTwo", "OverrideTwo", "DecryptTwo", "BackupTwo", "ValvesTwo", "Types" }

local function setup(crew, view)
	local world = Pretend.new(".")
	view = view or Vector2.new(750, 381)
	local new, services = world.new, world.services
	local s = { world = world }
	local function no() end
	local steps = {}
	rawget(services.RunService, "_").props.BindToRenderStep = function(_, _, _, fn)
		table.insert(steps, fn)
	end
	local others = {}
	for index = 1, crew or 1 do
		others[index] = world.addPlayer(`P{index}`, index)
	end
	local me = others[1]
	s.me, s.crew = me, others
	world.localPlayer = me
	local players = rawget(services.Players, "_").props
	players.LocalPlayer = me
	players.GetPlayerByUserId = function(_, id)
		return others[id]
	end
	local gui = me.PlayerGui
	local camera = new("Camera", "Camera")
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 8, 10), Vector3.new(0, 4, 0))
	camera.ViewportSize = view
	rawget(camera, "_").props.WorldToViewportPoint = function(self, at)
		local p = self.CFrame:PointToObjectSpace(at)
		return Vector3.new(view.X / 2 + p.X, view.Y / 2 - p.Y, -p.Z)
	end
	rawget(services.Workspace, "_").props.CurrentCamera = camera
	services.Workspace.Terrain = new("Terrain", "Terrain")
	services.Workspace.Raycast = no
	rawget(services.UserInputService, "_").props.PreferredInput = Enum.PreferredInput.Touch
	services.ProximityPromptService = new("ProximityPromptService", "ProximityPromptService")

	for _, name in GAMES do
		world.stubs["src/client/MiniGames/" .. name] = { goal = "Do it", start = function()
			return no
		end }
	end
	world.stubs["src/client/Sounds"] = { play = no }
	world.stubs["src/client/Callouts"] = { start = function()
		return no
	end }
	world.stubs["src/client/Cinema"] = { shake = no, kick = no, flash = no, blur = no }
	world.stubs["src/client/Pack"] = { loop = no }
	world.stubs["src/client/PackRegions"] = { asset = "", sounds = {} }
	world.stubs["src/client/MoreHazardsHud"] = { start = no, announce = no, mark = no, warning = no }

	local round = new("Folder", "Round")
	s.round = round
	for _, name in { "RequestCrisis", "HazardAction", "HazardPush", "CommandVoice" } do
		new("RemoteEvent", name).Parent = round
	end
	for name, value in { State = "Assault", Phase = 1, EndsAt = world.clock + 480, Integrity = 100, Crises = "[]", Hazards = "[]" } do
		round:SetAttribute(name, value)
	end
	local room = new("Model", "CommandRoom")
	local consoles = new("Folder", "Consoles")
	consoles.Parent = room
	new("Folder", "Hazards").Parent = room
	for name, at in SPOTS do
		local marker = new("Part", name)
		marker.Position = at
		new("ProximityPrompt", "CrisisPrompt").Parent = marker
		marker.Parent = consoles
	end
	s.consoles = consoles

	function s.set(name, value)
		round:SetAttribute(name, if type(value) == "table" then serde.encode("json", value) else value)
	end
	function s.walk(at, who)
		others[who or 1].Character.HumanoidRootPart.Position = at
	end
	function s.run(seconds)
		for _ = 1, math.ceil(seconds * 20) do
			for _, fn in steps do
				fn(1 / 20)
			end
			world.run(1 / 20, 1 / 20)
		end
	end
	world.load("src/client/PhaseHud").start(round)
	world.load("src/client/DutyHud").start(round)
	world.load("src/client/CrisisHud").start(room, round)
	world.load("src/client/HazardHud").start(room, round)
	for _, screen in gui:GetChildren() do
		if screen.ClassName == "ScreenGui" then
			screen.AbsoluteSize = view
		end
	end
	s.walk(MIDDLE)
	s.run(0.3)

	-- As somebody looking at the screen would say.
	function s.line()
		local found = {}
		if gui.HuntAlarms.Enabled then
			for index = 1, 3 do
				local entry = gui.HuntAlarms.Frame["Alarm" .. index]
				if entry.Visible then
					table.insert(found, entry.Words.Text)
				end
			end
		end
		return table.concat(found, " | ")
	end
	-- The whole line, with what it counts.
	function s.all()
		for _, inst in gui.HuntAlarms.Frame:GetChildren() do
			if inst.ClassName == "TextLabel" and inst.Visible and string.find(inst.Text, "^%+") then
				return `{s.line()} {inst.Text}`
			end
		end
		return s.line()
	end
	function s.clock()
		return gui.PhaseHud.Enabled
	end
	function s.markers()
		local found = {}
		for _, screen in { gui.CrisisMarkers, gui.HazardMarkers } do
			for _, frame in screen:GetChildren() do
				if frame.Visible then
					local words = {}
					for _, label in frame:GetChildren() do
						if label.ClassName == "TextLabel" and label.Visible and label.Text ~= "" then
							table.insert(words, label.Text)
						end
					end
					table.insert(found, table.concat(words, ", "))
				end
			end
		end
		return table.concat(found, " | "), #found
	end
	function s.chip()
		return if gui.DutyHud.Enabled then gui.DutyHud.Frame.TextLabel.Text else ""
	end
	function s.duty(kind, title, mark, at)
		me:SetAttribute("Duty", serde.encode("json", { kind = kind, title = title, place = "HALL", mark = mark, x = at.X, y = at.Y, z = at.Z, near = 12, urgency = 2 }))
	end
	function s.alarm(id, site, left, more)
		local item = { id = id, kind = "Lockout", title = "REMOTE LAUNCH", site = site, level = 1, seed = 1, endsAt = world.clock + left, seconds = 40, users = {} }
		for key, value in more or {} do
			item[key] = value
		end
		return item
	end
	function s.trouble(id, kind, at, left)
		return { id = id, kind = kind, x = at.X, y = at.Y, z = at.Z, endsAt = if left then world.clock + left else 0, level = 0.5 }
	end
	return s
end

return function(t)
	t.test("far from all of it: one alarm in the clock's place, how many more, no marker and no list", function()
		local s = setup()
		t.eq(s.clock(), true)
		s.set("Crises", { s.alarm(1, "POWER", 30), s.alarm(2, "SILOS", 18) })
		s.run(0.3)
		t.eq(s.all(), "SILOS 0:18 +1")
		t.eq(s.markers(), "")
		t.eq(s.clock(), false)
		t.eq(s.me.PlayerGui:FindFirstChild("CrisisList"), nil)
		s.set("Crises", "[]")
		s.run(0.3)
		t.eq(s.all(), "")
		t.eq(s.clock(), true)
	end)

	t.test("walking past all of them: one marker at most, only close by, and never the same alarm twice", function()
		for _, crew in { 1, 3 } do
			local s = setup(crew)
			s.set("Crises", { s.alarm(1, "POWER", 60), s.alarm(2, "SILOS", 61), s.alarm(3, "AVIATION", 62) })
			for _, way in { { Vector3.new(-30, 4, 60), Vector3.new(-30, 4, -80) }, { Vector3.new(-30, 4, -80), Vector3.new(30, 4, -80) } } do
				for step = 0, 30 do
					local at = way[1]:Lerp(way[2], step / 30)
					s.walk(at)
					s.run(0.15)
					local marker, count = s.markers()
					local nearest = math.huge
					for _, name in { "POWER", "SILOS", "AVIATION" } do
						nearest = math.min(nearest, (SPOTS[name] - at).Magnitude)
						t.ok(not (string.find(s.line(), name) and string.find(marker, name)), `{name} is there twice at step {step}`)
					end
					t.eq(count, if nearest <= 26 then 1 else 0, `step {step}`)
					local more = tonumber(string.match(s.all(), "%+(%d+)$"))
					t.eq(1 + more + count, 3, `all three are told, step {step}`)
				end
			end
		end
	end)

	t.test("the marker does not jump between two that are as near as each other", function()
		local Hud = setup().world.load("src/client/CrisisHud")
		local items = { { id = 1, site = "A", endsAt = 9 }, { id = 2, site = "B", endsAt = 5 } }
		local spots = { A = Vector3.new(-10, 0, 0), B = Vector3.new(10, 0, 0) }
		local _, name = Hud.split(items, spots, Vector3.new(-1, 0, 0), nil)
		t.eq(name, "A")
		_, name = Hud.split(items, spots, Vector3.new(1, 0, 0), nil, name)
		t.eq(name, "A")
		_, name = Hud.split(items, spots, Vector3.new(2, 0, 0), nil, name)
		t.eq(name, "B")
		_, name = Hud.split(items, spots, Vector3.new(-1, 0, 0), nil, name)
		t.eq(name, "B")
	end)

	t.test("at the console its button says what and where, so the marker keeps to the clock", function()
		local s = setup()
		s.set("Crises", { s.alarm(1, "SILOS", 30) })
		s.walk(SPOTS.SILOS + Vector3.new(0, 0, 20))
		s.run(0.2)
		t.ok(string.find(s.markers(), "REMOTE LAUNCH"))
		s.walk(SPOTS.SILOS + Vector3.new(0, 0, 6))
		s.consoles.SILOS.CrisisPrompt.PromptShown:Fire()
		s.run(0.2)
		t.eq(s.markers(), "30")
		s.consoles.SILOS.CrisisPrompt.PromptHidden:Fire()
		s.run(0.2)
		t.ok(string.find(s.markers(), "REMOTE LAUNCH"))
	end)

	t.test("fires, drones and alarms share the one marker and the one line", function()
		local s = setup()
		s.set("Crises", { s.alarm(1, "POWER", 30) })
		s.set("Hazards", { s.trouble(1, "Fire", Vector3.new(-30, 0, 30)), s.trouble(2, "Fire", Vector3.new(30, 0, -40)), s.trouble(3, "Bomber", Vector3.new(0, 30, 200), 20) })
		s.run(0.3)
		t.eq(s.markers(), "")
		t.eq(s.all(), "BOMBER 0:20 +2")
		s.walk(Vector3.new(-30, 4, 25))
		s.run(0.3)
		t.eq(s.markers(), "FIRE, SPRAY IT")
		t.eq(s.all(), "BOMBER 0:20 +2")
		s.walk(Vector3.new(-30, 4, 5))
		s.run(0.3)
		t.ok(string.find(s.markers(), "POWER"))
		t.eq(s.all(), "BOMBER 0:20 +1")
		s.set("Hazards", { s.trouble(1, "Fire", Vector3.new(-30, 0, 90)), s.trouble(2, "Fire", Vector3.new(30, 0, -40)) })
		s.run(0.3)
		t.eq(s.all(), "FIRE x2")
		s.set("Crises", "[]")
		s.set("Hazards", "[]")
		s.run(0.3)
		t.eq(s.markers() .. s.line(), "")
		t.eq(s.me.PlayerGui.HuntAlarms.Enabled, false)
	end)

	t.test("what is in your hands always has the marker", function()
		local s = setup()
		s.set("Crises", { s.alarm(1, "POWER", 30) })
		s.set("Hazards", { s.trouble(1, "Cell", Vector3.new(-30, 0, 0), 12) })
		s.me:SetAttribute("HeldSince", s.world.clock)
		s.walk(SPOTS.POWER)
		s.run(0.3)
		t.ok(string.find(s.markers(), "THROUGH HERE"))
		t.eq(s.line(), "POWER 0:30")
	end)

	t.test("the line has yours before a more urgent one, and the chip does not say it again", function()
		local s = setup(2)
		s.set("Crises", { s.alarm(1, "POWER", 30), s.alarm(2, "SILOS", 18) })
		s.duty("Alarm", "POWER", "POWER", SPOTS.POWER)
		s.run(0.5)
		t.eq(s.chip(), "")
		t.eq(s.all(), "POWER 0:30 +1")
		s.walk(SPOTS.POWER)
		s.set("Crises", { s.alarm(1, "POWER", 30) })
		s.run(0.5)
		t.eq(s.chip() .. s.line(), "", "it has the marker")
		-- In a mini game on a phone all of it is away.
		s.me:SetAttribute("InPanel", true)
		s.run(0.5)
		t.eq(s.chip() .. s.line(), "")
	end)

	t.test("in a crew, a job of your own comes before somebody else's alarm, until that gets close", function()
		local s = setup(2)
		s.duty("Job", "FUSES IS DEAD", "", SPOTS.FUSES)
		s.set("Crises", { s.alarm(1, "SILOS", 14) })
		s.run(0.5)
		t.ok(string.find(s.chip(), "FUSES IS DEAD"))
		t.eq(s.line(), "")
		s.run(4)
		t.eq(s.line(), "SILOS 0:10")
		t.eq(s.chip(), "")
		-- Alone there is nobody else to hear it.
		s = setup(1)
		s.duty("Job", "FUSES IS DEAD", "", SPOTS.FUSES)
		s.set("Crises", { s.alarm(1, "SILOS", 30) })
		s.run(0.5)
		t.eq(s.line(), "SILOS 0:30")
		t.eq(s.chip(), "")
	end)

	t.test("with six alarms the line has one, and it is the one you were sent to", function()
		local s = setup(3)
		local list = {}
		for index, name in { "POWER", "WATER", "SILOS", "AVIATION", "RELAY", "FUSES" } do
			table.insert(list, s.alarm(index, name, 20 + index))
		end
		s.set("Crises", list)
		s.duty("Alarm", "FUSES", "FUSES", SPOTS.FUSES)
		s.run(0.5)
		t.eq(s.all(), "FUSES 0:26 +5")
	end)

	t.test("what somebody else has in hand is left out", function()
		local s = setup(2)
		s.walk(SPOTS.POWER, 2)
		s.set("Crises", { s.alarm(1, "POWER", 18, { users = { 2 } }), s.alarm(2, "SILOS", 30) })
		s.run(0.3)
		t.eq(s.all(), "SILOS 0:30")
	end)

	t.test("a strike for two names both places, then the one that still needs somebody", function()
		local s = setup(3)
		local item = s.alarm(1, "POWER", 30, { partner = "SILOS", kind = "Shaft", title = "ROD LOOSE" })
		s.set("Crises", { item })
		s.run(0.3)
		t.eq(s.line(), "POWER+SILOS 0:30")
		s.walk(SPOTS.POWER, 2)
		item.users = { 2 }
		s.set("Crises", { item })
		s.run(0.3)
		t.eq(s.line(), "SILOS 0:30")
		s.walk(SPOTS.SILOS + Vector3.new(0, 0, 20))
		s.run(0.3)
		t.ok(string.find(s.markers(), "NEEDS ONE MORE"), s.markers())
		t.eq(s.line(), "")
		s.walk(MIDDLE)
		s.walk(SPOTS.SILOS, 3)
		item.users = { 2, 3 }
		s.set("Crises", { item })
		s.run(0.3)
		t.eq(s.line(), "", "both are there")
	end)

	t.test("sent to one end of it: that end is in the line, also while you pass the other", function()
		local s = setup(3)
		s.set("Crises", { s.alarm(1, "POWER", 30, { partner = "SILOS", kind = "Shaft" }) })
		s.duty("Alarm", "SILOS", "SILOS", SPOTS.SILOS)
		s.run(0.5)
		t.eq(s.line(), "SILOS 0:30")
		t.eq(s.chip(), "")
		s.walk(SPOTS.POWER)
		s.run(0.5)
		t.ok(string.find(s.markers(), "NEEDS TWO"))
		t.ok(string.find(s.chip(), "SILOS"), "the chip says where the other end is")
	end)

	t.test("close to a strike the edges of the view stay clear on a hunting day", function()
		local s = setup()
		local function reach()
			local most = 0
			for _, edge in s.me.PlayerGui.PhaseEdges:GetChildren() do
				if edge.ClassName == "Frame" and edge.Size and edge.Size.X.Scale == 1 then
					most = math.max(most, edge.Size.Y.Scale)
				end
			end
			return most
		end
		s.set("Hunt", { stage = "Strike", trace = 12, most = 12, ready = 3, out = {}, plugs = {}, pulled = {} })
		s.set("Phase", 1)
		s.run(0.3)
		s.set("Phase", 4)
		s.run(0.3)
		t.eq(reach(), 0)
		s.set("Hunt", "")
		s.set("Phase", 3)
		s.run(0.3)
		t.ok(reach() > 0, "the usual game still closes in")
	end)

	t.test("a system EON holds is on the wall and in the count, not in the line", function()
		local s = setup()
		s.set("Owned", { "SILOS" })
		s.set("Crises", { s.alarm(1, "SILOS", 9999, { retake = true }) })
		s.run(0.3)
		t.eq(s.line(), "")
		t.eq(s.clock(), true)
		local held = s.me.PlayerGui.PhaseHud.Frame.Held
		t.eq(held.Visible, true)
		t.ok(string.find(held.Text, "EON HAS 1/"))
		t.ok(held.Position.X.Offset + held.Size.X.Offset <= s.me.PlayerGui.PhaseHud.Frame.Size.X.Offset)
		s.walk(SPOTS.SILOS)
		s.run(0.3)
		t.ok(string.find(s.markers(), "TAKE IT BACK"))
	end)

	t.test("with the links cut there is one note, and nothing else", function()
		local s = setup()
		s.set("Crises", { s.alarm(1, "POWER", 60), s.alarm(2, "SILOS", 61) })
		s.set("Hazards", { s.trouble(1, "Fire", MIDDLE) })
		s.walk(SPOTS.POWER)
		s.round:SetAttribute("Blind", s.world.clock + 5)
		s.run(0.3)
		t.eq(s.markers() .. s.line(), "")
		t.eq(s.me.PlayerGui.HuntAlarms.Enabled, true)
		t.eq(s.me.PlayerGui.HuntAlarms.Frame.Blind.Visible, true)
		s.run(5.2)
		t.eq(s.me.PlayerGui.HuntAlarms.Frame.Blind.Visible, false)
		t.ok(string.find(s.markers(), "POWER"))
		t.eq(s.all(), "SILOS 0:56 +1")
	end)

	t.test("the note goes away by itself when nothing is wrong", function()
		local s = setup()
		s.round:SetAttribute("Blind", s.world.clock + 2)
		s.run(0.3)
		t.eq(s.me.PlayerGui.HuntAlarms.Enabled, true)
		s.run(2.2)
		t.eq(s.me.PlayerGui.HuntAlarms.Enabled, false)
		t.eq(s.clock(), true)
	end)

	t.test("an alarm outside an assault has its line too, but not over a scene or a result", function()
		local s = setup()
		s.round:SetAttribute("Phase", 0)
		s.round:SetAttribute("State", "Tower")
		s.set("Crises", { s.alarm(1, "SILOS", 40) })
		s.duty("Alarm", "SILOS", "SILOS", SPOTS.SILOS)
		s.run(0.5)
		t.eq(s.line(), "SILOS 0:40")
		t.eq(s.chip(), "")
		s.me:SetAttribute("InScene", true)
		s.run(0.3)
		t.eq(s.line(), "")
		s.me:SetAttribute("InScene", nil)
		s.round:SetAttribute("State", "Result")
		s.run(0.3)
		t.eq(s.line(), "")
	end)

	t.test("on a hunting day fires and drones are as they were", function()
		local s = setup()
		s.set("Hunt", { stage = "Hold" })
		s.set("Hazards", { s.trouble(1, "Fire", Vector3.new(-30, 0, -200)), s.trouble(2, "Bomber", Vector3.new(0, 30, 300), 20) })
		s.run(0.3)
		local _, count = s.markers()
		t.eq(count, 2)
		t.eq(s.line(), "")
	end)

	t.test("on a computer it is the same, and all of it fits", function()
		for _, view in { Vector2.new(1280, 720), Vector2.new(1600, 900), Vector2.new(2560, 1440), Vector2.new(750, 381) } do
			local s = setup(2, view)
			s.set("Crises", { s.alarm(1, "AVIATION", 30, { partner = "SILOS", kind = "Shaft" }), s.alarm(2, "POWER", 40) })
			s.run(0.3)
			t.eq(s.all(), "AVIATION+SILOS 0:30 +1")
			local line = s.me.PlayerGui.HuntAlarms.Frame
			local plate = line.Frame
			t.ok(plate.Position.X.Offset >= 0 and plate.Position.X.Offset + plate.Size.X.Offset <= 330, "off its place")
			t.ok(line.Position.Y.Offset <= 6, "where the clock was")
		end
	end)
end
