--!nocheck
-- What a player sees of a hunting day (client/HuntHud.luau, and what CrisisHud,
-- PhaseHud and Menu do differently then), run in a pretend Roblox at phone size.
-- Where things are and what they say. How it looks needs a phone.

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

local function setup(view)
	local world = Pretend.new(".")
	view = view or Vector2.new(750, 381)
	local new = world.new
	local s = { world = world, played = {}, answers = {}, asked = {}, placed = {} }
	local function no() end

	local Players = world.services.Players
	rawget(world.services.RunService, "_").props.BindToRenderStep = no
	local me = world.addPlayer("Me", 1)
	s.me = me
	world.localPlayer = me
	rawget(Players, "_").props.LocalPlayer = me
	rawget(Players, "_").props.GetPlayerByUserId = function()
		return nil
	end
	local gui = me.PlayerGui
	-- A screen is as big as the window, and has its corner at zero.
	function s.fill()
		for _, screen in gui:GetChildren() do
			if screen.ClassName == "ScreenGui" then
				screen.AbsoluteSize = view
			end
		end
	end
	-- Whoever waits for the next frame in a loop waits for good.
	world.services.RunService.Heartbeat.Wait = function()
		coroutine.yield()
	end

	local camera = new("Camera", "Camera")
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 8, 10), Vector3.new(0, 4, 0))
	camera.ViewportSize = view
	rawget(camera, "_").props.WorldToViewportPoint = function(self, at)
		local p = self.CFrame:PointToObjectSpace(at)
		return Vector3.new(view.X / 2 + p.X, view.Y / 2 - p.Y, -p.Z)
	end
	rawget(world.services.Workspace, "_").props.CurrentCamera = camera
	s.camera = camera
	local ui = rawget(world.services.UserInputService, "_").props
	ui.PreferredInput = Enum.PreferredInput.Touch
	ui.GamepadEnabled = false
	world.services.ProximityPromptService = new("ProximityPromptService", "ProximityPromptService")
	world.services.Lighting = new("Lighting", "Lighting")
	world.services.TeleportService = { SetTeleportGui = no }
	world.services.SocialService = {}

	world.stubs["src/client/Sounds"] = { play = function(name)
		table.insert(s.played, name)
	end }
	world.stubs["src/client/Callouts"] = { start = function()
		return no
	end }
	world.stubs["src/client/DutyHud"] = {
		size = function()
			return 1
		end,
		place = function(way)
			table.insert(s.placed, way)
			return view / 2 + way
		end,
		setList = function(rect)
			s.list = rect
		end,
	}
	-- The panels have their own tests. This one is won when the test says so.
	for _, name in { "Splice", "Pressure", "Firewall", "Router", "Signal", "Override", "Reboot", "Decrypt", "Breakers", "Valves", "Lockout", "Manifest", "Radar", "Phish", "Logs", "Isolate", "Patch", "Certs", "Backup", "Flood", "Swipe" } do
		world.stubs["src/client/MiniGames/" .. name] = {
			goal = "Do it",
			start = function(_, _, _, tools)
				s.tools = tools
				return no
			end,
		}
	end
	for _, name in { "Faces", "Pump", "Shaft", "RadarTwo", "IsolateTwo", "OverrideTwo", "DecryptTwo", "BackupTwo", "ValvesTwo" } do
		world.stubs["src/client/MiniGames/" .. name] = {}
	end
	world.stubs["src/client/MiniGames/Types"] = {}

	local round = new("Folder", "Round")
	s.round = round
	for _, name in { "RequestCrisis", "HuntAnswer", "CrewAsk", "CrewSecret", "CrewSay" } do
		new("RemoteEvent", name).Parent = round
	end
	round.HuntAnswer.OnServerEvent:Connect(function(_, id, isTrusted)
		table.insert(s.answers, { id = id, isTrusted = isTrusted })
	end)
	round:SetAttribute("State", "Assault")
	round:SetAttribute("Phase", 1)
	round:SetAttribute("EndsAt", world.clock + 480)
	round:SetAttribute("Integrity", 100)

	local room = new("Model", "CommandRoom")
	s.room = room
	local consoles = new("Folder", "Consoles")
	consoles.Parent = room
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
	function s.walk(at)
		me.Character.HumanoidRootPart.Position = at
	end
	function s.run(seconds)
		world.run(seconds, 1 / 20)
	end
	function s.start()
		world.load("src/client/PhaseHud").start(round)
		world.load("src/client/CrisisHud").start(room, round)
		world.load("src/client/HuntHud").start(room, round)
		s.fill()
		s.run(0.3)
	end
	-- Which alarms are where, as somebody looking at the screen would say.
	function s.line()
		local found = {}
		if gui.HuntAlarms.Enabled then
			for _, inst in gui.HuntAlarms:GetDescendants() do
				if inst.Name == "Words" and inst.Parent.Visible then
					table.insert(found, inst.Text)
				end
			end
		end
		return found
	end
	function s.markers()
		local found = {}
		for _, frame in gui.CrisisMarkers:GetChildren() do
			if frame.Visible then
				for _, label in frame:GetChildren() do
					if label.ClassName == "TextLabel" and SPOTS[label.Text] then
						table.insert(found, label.Text)
					end
				end
			end
		end
		return found
	end
	function s.rows()
		local count = 0
		for _, row in gui.CrisisList.Frame:GetChildren() do
			if row.ClassName == "Frame" and row.Visible then
				count += 1
			end
		end
		return count
	end
	function s.alarm(id, site, left, more)
		local item = { id = id, kind = "Breakers", title = "OVERLOAD", site = site, level = 1, seed = 1, endsAt = world.clock + left, seconds = 30, users = {}, hunt = true, quickAt = world.clock + left - 16.5 }
		for key, value in more or {} do
			item[key] = value
		end
		return item
	end
	return s
end

local HUNT = { stage = "Hold", trace = 5, most = 12, ready = 1, place = "DEPOT", out = { "STATION", "PLANT" }, plugs = { "HANDS", "EYES", "VOICE" }, pulled = {} }
local function with(changes)
	local copy = table.clone(HUNT)
	for key, value in changes do
		copy[key] = value
	end
	return copy
end

return function(t)
	t.test("two alarms far away: both in the line, the most urgent first, and no marker", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.start()
		s.walk(Vector3.new(0, 4, 60))
		s.set("Crises", { s.alarm(1, "POWER", 24), s.alarm(2, "SILOS", 18) })
		s.run(0.3)
		local line = s.line()
		t.eq(#line, 2)
		t.eq(line[1], "SILOS 0:18")
		t.eq(line[2], "POWER 0:24")
		t.eq(#s.markers(), 0)
		t.eq(s.rows(), 0, "no list")
		t.eq(s.list, nil)
	end)

	t.test("every corner of the hall and the yard still shows the far alarms, a strike does not", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.start()
		s.set("Crises", { s.alarm(1, "RELAY", 24) })
		for _, at in { { -36, -29 }, { 36, -29 }, { -36, 29 }, { 36, 29 }, { 0, 110 }, { -30, 100 } } do
			s.walk(Vector3.new(at[1], 4, at[2]))
			s.run(0.3)
			t.eq(#s.line() + #s.markers(), 1, `at {at[1]}, {at[2]}`)
		end
		s.walk(Vector3.new(0, 4, 260))
		s.run(0.3)
		t.eq(#s.line(), 0, "out on a strike")
	end)

	t.test("walking close to one moves it out of the line and onto its marker, never both", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.start()
		s.walk(Vector3.new(0, 4, 60))
		s.set("Crises", { s.alarm(1, "POWER", 24), s.alarm(2, "SILOS", 28) })
		for z = 60, -80, -4 do
			s.walk(Vector3.new(-30, 4, z))
			s.run(0.15)
			local line, markers = s.line(), s.markers()
			t.eq(#line + #markers, 2, `at {z}`)
			for _, name in markers do
				for _, words in line do
					t.ok(not string.find(words, name), `{name} is there twice at {z}`)
				end
			end
			local isNear = math.abs(z) <= 26 or math.abs(z + 80) <= 26
			t.eq(#markers, if isNear then 1 else 0, `markers at {z}`)
		end
		s.walk(Vector3.new(-30, 4, 10))
		s.run(0.2)
		t.eq(s.markers()[1], "POWER")
		t.eq(#s.line(), 1)
	end)

	t.test("close to two, only the nearest has a marker", function()
		local Hud = setup().world.load("src/client/CrisisHud")
		local items = { { id = 1, site = "A", endsAt = 9, hunt = true }, { id = 2, site = "B", endsAt = 5, hunt = true }, { id = 3, site = "C", endsAt = 7, hunt = true } }
		local spots = { A = Vector3.new(5, 0, 0), B = Vector3.new(-6, 0, 0), C = Vector3.new(90, 0, 0) }
		local near, name, far = Hud.split(items, spots, Vector3.zero, nil)
		t.eq(near.id, 1)
		t.eq(name, "A")
		t.eq(far[1].id .. "," .. far[2].id, "2,3")
		-- Nobody standing, or somebody at a console: no marker.
		near, _, far = Hud.split(items, spots, nil, nil)
		t.eq(near, nil)
		t.eq(#far, 3)
		near, _, far = Hud.split(items, spots, Vector3.zero, 1)
		t.eq(near, nil)
		t.eq(#far, 2, "the one being played is in the panel")
	end)

	t.test("the line holds three, fits its width, and counts the rest", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.start()
		s.walk(Vector3.new(0, 4, 90))
		local list = {}
		for index, name in { "POWER", "WATER", "SILOS", "AVIATION", "RELAY" } do
			table.insert(list, s.alarm(index, name, 20 + index))
		end
		s.set("Crises", list)
		s.run(0.3)
		t.eq(#s.line(), 3)
		local isCounted = false
		for _, inst in s.me.PlayerGui.HuntAlarms:GetDescendants() do
			isCounted = isCounted or (inst.Text == "+2" and inst.Visible)
		end
		t.ok(isCounted, "+2")
		local Hud = s.world.load("src/client/CrisisHud")
		for count = 1, 6 do
			local last = 0
			for _, slot in Hud.slots(count) do
				t.ok(slot[1] >= last - 1e-6, "on top of each other")
				t.ok(slot[2] >= 96, "too narrow to read")
				last = slot[1] + slot[2]
			end
			t.ok(last <= 330, last)
		end
	end)

	t.test("the arrow turns to where it is", function()
		local Hud = setup().world.load("src/client/CrisisHud")
		local view = CFrame.lookAt(Vector3.new(0, 5, 0), Vector3.new(0, 2, -10))
		local function at(x, z)
			return math.round(Hud.turn(view, Vector3.new(x, 0, z)))
		end
		t.eq(at(0, -50), 0)
		t.eq(at(50, 0), 90)
		t.eq(at(-50, 0), -90)
		t.eq(math.abs(at(0, 50)), 180)
	end)

	t.test("the bar shows how much of the time still pays double", function()
		local Hud = setup().world.load("src/client/CrisisHud")
		local item = { id = 1, endsAt = 130, seconds = 30, quickAt = 113.5, hunt = true }
		local slow, quick = Hud.bar(item, 100)
		t.ok(math.abs(slow - 0.55) < 1e-6 and math.abs(quick - 0.45) < 1e-6)
		slow, quick = Hud.bar(item, 113.5)
		t.ok(math.abs(slow - 0.55) < 1e-6 and quick < 1e-6)
		slow, quick = Hud.bar(item, 125)
		t.ok(slow < 0.17 and quick == 0)
		t.eq(Hud.won(item, HUNT, 110), "TRACED +2")
		t.eq(Hud.won(item, HUNT, 120), "TRACED +1")
		t.eq(Hud.won(item, nil, 110), "TRACED +2")
		t.eq(Hud.won(item, with({ trace = 11 }), 110), "TRACED +1", "there was room for one")
		t.eq(Hud.won(item, with({ trace = 12 }), 110), "STOPPED")
		t.eq(Hud.won(item, with({ stage = "Strike" }), 110), "STOPPED")
		t.eq(Hud.won({ id = 1, endsAt = 130, seconds = 30 }, HUNT, 110), "STOPPED", "an ordinary strike")
	end)

	t.test("in the panel: x2 until it is too late, nothing to give up, TRACED at the end", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.start()
		s.walk(Vector3.new(-30, 4, 5))
		s.set("Crises", { s.alarm(1, "POWER", 24), s.alarm(2, "SILOS", 28) })
		s.run(0.2)
		s.consoles.POWER.CrisisPrompt.Triggered:Fire()
		s.run(0.2)
		local panel = s.me.PlayerGui.CrisisPanel
		local double
		for _, inst in panel:GetDescendants() do
			double = if inst.Name == "Double" then inst else double
			t.ok(not string.find(tostring(inst.Text or ""), "HOLD:"), "it can be given up")
		end
		t.eq(double.Visible, true)
		t.eq(#s.markers(), 0)
		s.run(8)
		t.eq(double.Visible, false)
		s.tools.win()
		local words = {}
		for _, inst in panel:GetDescendants() do
			words[inst.Text or ""] = true
		end
		t.ok(words["TRACED +1"])
		t.ok(not words.STOPPED)
	end)

	t.test("a normal strike is as it was: the list, a marker for each, a way to give up", function()
		local s = setup()
		s.start()
		s.walk(Vector3.new(0, 4, 60))
		s.set("Crises", {
			s.alarm(1, "POWER", 24, { hunt = false, quickAt = 0 }),
			s.alarm(2, "SILOS", 18, { hunt = false, quickAt = 0 }),
		})
		s.run(0.3)
		t.eq(s.rows(), 2)
		t.ok(s.list ~= nil)
		t.eq(#s.line(), 0)
		t.eq(#s.markers(), 2)
		t.eq(s.me.PlayerGui.HuntHud.Enabled, false)
		t.eq(s.me.PlayerGui.HuntCall.Enabled, false)
		s.consoles.POWER.CrisisPrompt.Triggered:Fire()
		s.run(0.1)
		local words = {}
		for _, inst in s.me.PlayerGui.CrisisPanel:GetDescendants() do
			words[inst.Text or ""] = true
			t.ok(inst.Name ~= "Double")
		end
		t.ok(words["HOLD: SHED THE LOAD  (the lights go out)"])
		s.tools.win()
		words = {}
		for _, inst in s.me.PlayerGui.CrisisPanel:GetDescendants() do
			words[inst.Text or ""] = true
		end
		t.ok(words.STOPPED)
	end)

	t.test("the strip: dots and one short word", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.start()
		local strip = s.me.PlayerGui.HuntHud.Strip
		t.eq(s.me.PlayerGui.HuntHud.Enabled, false, "nothing has changed yet: the board has it")
		t.eq(strip.Word.Text, "DEPOT: 1 PLUG")
		local Kit = s.world.load("src/client/ScreenKit")
		local function lit()
			local count, all = 0, 0
			for index = 1, 12 do
				local dot = strip["Dot" .. index]
				all += if dot.Visible then 1 else 0
				count += if dot.Visible and dot.BackgroundColor3 ~= Kit.ROW then 1 else 0
			end
			return count, all
		end
		local on, all = lit()
		t.eq(on, 5)
		t.eq(all, 12)
		t.eq(strip.Dot4.BackgroundColor3, Kit.GREEN, "in reach")
		t.eq(strip.Dot5.BackgroundColor3, Kit.CYAN)
		-- One plug is out, and it has moved.
		s.set("Hunt", { stage = "Hold", trace = 1, most = 8, ready = 0, out = {}, plugs = { "EYES", "VOICE" }, pulled = {} })
		on, all = lit()
		t.eq(on, 1)
		t.eq(all, 8)
		t.eq(strip.Word.Text, "TRACING")
		t.eq(s.me.PlayerGui.HuntHud.Enabled, true, "it has moved")
		s.run(4.5)
		t.eq(s.me.PlayerGui.HuntHud.Enabled, false, "and goes again")
		s.set("Hunt", with({ stage = "Strike", ready = 2, trace = 8, pulled = { "VOICE" } }))
		t.eq(strip.Word.Text, "STRIKE: 2 PLUGS")
		s.set("Hunt", "")
		t.eq(s.me.PlayerGui.HuntHud.Enabled, false)
	end)

	t.test("it takes a broken or half empty Hunt", function()
		local s = setup()
		s.start()
		for _, text in { "{", "[]", "{}", '{"trace":3}', '{"plugs":5,"out":7,"place":3}', "12", "" } do
			s.set("Hunt", text)
			s.set("HuntBoard", text)
			s.set("HuntOrder", text)
			s.set("HuntSay", text)
			s.run(0.2)
		end
		t.eq(s.me.PlayerGui.HuntCall.Enabled, false)
	end)

	t.test("the dots stay in their part of the strip, whatever is left", function()
		local Hud = setup().world.load("src/client/HuntHud")
		for _, most in { 12, 8, 4 } do
			local places = Hud.dots(most)
			t.eq(#places, most)
			local last = 0
			for _, at in places do
				t.ok(at[1] >= last, "on top of each other")
				t.ok(at[2] >= 7, "too small to see")
				last = at[1] + at[2]
			end
			t.ok(last <= 165, last)
		end
	end)

	t.test("the box, the strip and the line are one under the other, and tell the rest", function()
		local s = setup()
		local Phase = s.world.load("src/client/PhaseHud")
		local free
		Phase.follow(function(y)
			free = y
		end)
		s.start()
		t.eq(free, 48, "as it was without them")
		s.set("Hunt", HUNT)
		s.run(0.3)
		t.eq(free, 36, "a smaller box, and no strip")
		s.set("Hunt", with({ trace = 6 }))
		s.run(0.3)
		t.eq(free, 36 + 20 + 4)
		s.set("Crises", { s.alarm(1, "POWER", 24) })
		s.walk(Vector3.new(0, 4, 90))
		s.run(0.3)
		t.eq(free, 4 + 20 + 4 + 22 + 4, "the alarm is where the clock was")
		t.eq(s.me.PlayerGui.PhaseHud.Enabled, false)
		local strip = s.me.PlayerGui.HuntHud.Strip.Position.Y.Offset
		local line = s.me.PlayerGui.HuntAlarms.Frame.Position.Y.Offset
		t.eq(strip, 4)
		t.eq(line, 28)
		-- A mini game takes the whole of a phone.
		s.me:SetAttribute("InPanel", true)
		s.run(0.3)
		t.eq(s.me.PlayerGui.HuntHud.Enabled, false)
		t.eq(s.me.PlayerGui.HuntAlarms.Enabled, false)
		s.me:SetAttribute("InPanel", nil)
		s.set("Crises", "[]")
		s.set("Hunt", "")
		s.run(0.3)
		t.eq(free, 48)
	end)

	t.test("the box: only the clock and the base, no days held, and no card for a step", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.start()
		s.set("Owned", { "POWER" })
		s.set("Phase", 3)
		s.run(1.5)
		local isDark, isHeld = false, false
		for _, inst in s.me.PlayerGui.PhaseHud:GetDescendants() do
			isDark = isDark or (inst.Text == "BASE" and inst.Visible)
			isHeld = isHeld or (inst.Visible and string.find(tostring(inst.Text or ""), "EON HAS") ~= nil)
		end
		t.ok(isDark)
		t.ok(not isHeld)
		t.eq(s.me.PlayerGui.PhaseCard.Enabled, false)
		s.set("Hunt", "")
		s.set("Phase", 4)
		s.run(1.5)
		t.eq(s.me.PlayerGui.PhaseCard.Enabled, true, "a normal day still has it")
	end)

	local ORDER = { id = 7, name = "REYES", word = "HARBOR", place = "DEPOT", seconds = 20 }
	local function order(s, id)
		local copy = table.clone(ORDER)
		copy.id = id
		copy.endsAt = s.world.clock + 20
		return copy
	end

	t.test("the call: read, answered once with the right values, and gone with the server's word", function()
		for _, isTrusted in { true, false } do
			local s = setup()
			s.set("Hunt", HUNT)
			s.start()
			s.set("HuntOrder", order(s, 7))
			s.run(0.5)
			local gui = s.me.PlayerGui.HuntCall
			t.eq(gui.Enabled, true)
			local plain = string.gsub(gui.Card.Words.Text, "<[^>]+>", "")
			t.eq(plain, "“This is REYES at command.\nToday's word is HARBOR.\nNothing at the DEPOT.\nKeep the line open and we help the trace.”")
			local button = if isTrusted then gui.Card.Trust else gui.Card.Cut
			t.ok(button.Size.Y.Offset >= 48 and button.Size.X.Offset >= 48, "too small for a thumb")
			t.eq(gui.Card.Trust.BackgroundColor3, gui.Card.Cut.BackgroundColor3, "neither looks like the right one")
			button.Activated:Fire()
			button.Activated:Fire()
			gui.Card.Trust.Activated:Fire()
			gui.Card.Cut.Activated:Fire()
			s.run(0.3)
			t.eq(#s.answers, 1)
			t.eq(s.answers[1].id, 7)
			t.eq(s.answers[1].isTrusted, isTrusted)
			s.set("HuntOrder", "")
			s.run(0.1)
			t.eq(gui.Enabled, false)
			-- And the next one can be answered again.
			s.set("HuntOrder", order(s, 8))
			s.run(0.5)
			gui.Card.Cut.Activated:Fire()
			t.eq(#s.answers, 2)
			t.eq(s.answers[2].id, 8)
		end
	end)

	t.test("the card never shows whether it is a lie, even if somebody sent that", function()
		local function look(extra)
			local s = setup()
			s.set("Hunt", HUNT)
			s.start()
			local data = order(s, 7)
			for key, value in extra do
				data[key] = value
			end
			s.set("HuntOrder", data)
			s.run(0.5)
			local all = {}
			for _, inst in s.me.PlayerGui.HuntCall:GetDescendants() do
				table.insert(all, `{inst.Name} {inst.Text} {inst.BackgroundColor3} {inst.TextColor3} {inst.Color} {inst.Visible}`)
			end
			return table.concat(all, "\n")
		end
		t.eq(look({ isFake = true, lie = "Word" }), look({ isFake = false }))
	end)

	t.test("the hint is there for the first two calls only", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.start()
		for id = 1, 3 do
			s.set("HuntOrder", order(s, id))
			s.run(0.3)
			t.eq(s.me.PlayerGui.HuntCall.Card.Hint.Visible, id <= 2, `call {id}`)
			s.set("HuntOrder", "")
			s.run(0.2)
		end
	end)

	t.test("at a console the card is away, the time goes on, and the B that leaves cuts nothing", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.start()
		s.set("HuntOrder", order(s, 7))
		s.run(0.5)
		s.me:SetAttribute("InPanel", true)
		t.eq(s.me.PlayerGui.HuntCall.Enabled, false)
		local input = s.world.services.UserInputService.InputBegan
		local b = { KeyCode = Enum.KeyCode.ButtonB }
		input:Fire(b, false)
		s.run(5)
		s.me:SetAttribute("InPanel", nil)
		input:Fire(b, false)
		t.eq(#s.answers, 0)
		t.eq(s.me.PlayerGui.HuntCall.Enabled, true)
		s.run(0.5)
		input:Fire(b, false)
		t.eq(#s.answers, 1)
		t.eq(s.answers[1].isTrusted, false)
	end)

	t.test("T and C on a keyboard, not while typing, and it goes when the time is up", function()
		local s = setup(Vector2.new(1600, 900))
		s.set("Hunt", HUNT)
		s.start()
		local input = s.world.services.UserInputService.InputBegan
		s.set("HuntOrder", order(s, 1))
		s.run(0.5)
		input:Fire({ KeyCode = Enum.KeyCode.T }, true)
		t.eq(#s.answers, 0)
		input:Fire({ KeyCode = Enum.KeyCode.T }, false)
		t.eq(s.answers[1].isTrusted, true)
		s.set("HuntOrder", order(s, 2))
		s.run(22)
		t.eq(s.me.PlayerGui.HuntCall.Enabled, false)
		input:Fire({ KeyCode = Enum.KeyCode.C }, false)
		t.eq(#s.answers, 1)
	end)

	t.test("the card is on the picture, off the middle and above the thumb", function()
		local Hud = setup().world.load("src/client/HuntHud")
		-- The part under Roblox's own buttons, on a few phones and bigger ones.
		for _, size in { { 750, 335 }, { 667, 330 }, { 750, 323 }, { 640, 312 }, { 1024, 720 }, { 1600, 850 }, { 2560, 1380 } } do
			local wide, tall = size[1], size[2]
			local isPhone = tall < 500
			local x, y, scale = Hud.cardPlace(Vector2.new(wide, tall), (wide - (if isPhone then 330 else 420)) / 2, if isPhone then 26 else 60)
			t.ok(x >= 0 and y >= 0 and y + 198 * scale <= tall, `{wide} x {tall}: off the picture`)
			t.ok(x + 204 * scale < wide * 0.4, `{wide} x {tall}: in the middle`)
			t.ok(50 * scale >= 48, "buttons")
			if isPhone then
				t.ok(y + 198 * scale <= tall - 80, `{wide} x {tall}: under the thumb`)
			end
		end
	end)

	t.test("the news: one line in its colour, once, and never over a panel", function()
		local s = setup()
		s.set("Hunt", HUNT)
		s.set("HuntSay", { n = 3, text = "Old news", tone = "Good" })
		s.start()
		local gui = s.me.PlayerGui.HuntSay
		t.eq(gui.Enabled, false, "somebody who joins")
		s.set("HuntSay", { n = 4, text = "It slipped. 1 plug in reach.", tone = "Bad" })
		s.run(0.3)
		t.eq(gui.Enabled, true)
		t.eq(gui.TextLabel.Text, "It slipped. 1 plug in reach.")
		t.eq(s.played[#s.played], "Bad")
		s.run(4.5)
		t.eq(gui.Enabled, false)
		s.me:SetAttribute("InPanel", true)
		s.set("HuntSay", { n = 5, text = "FOUND IT.", tone = "Good" })
		s.run(1)
		t.eq(gui.Enabled, false)
		s.me:SetAttribute("InPanel", nil)
		s.run(0.3)
		t.eq(gui.Enabled, true)
		s.me:SetAttribute("InScene", true)
		s.run(0.2)
		t.eq(gui.Enabled, false, "it gives way to a scene")
	end)

	t.test("the board: the word, the names and a mark for each place, on both sides", function()
		local s = setup()
		s.set("Hunt", { stage = "Hold", trace = 1, most = 12, ready = 0, out = { "PLANT" }, plugs = HUNT.plugs, pulled = {} })
		s.set("HuntBoard", { word = "HARBOR", names = { "REYES", "HOLT" }, shift = 1 })
		s.start()
		local gui = s.me.PlayerGui
		t.eq(gui.HuntBoardFront.Enabled, false, "there is no board yet")
		local part = s.world.new("Part", "HuntBoard")
		part.Parent = s.room
		s.room.ChildAdded:Fire(part)
		for _, name in { "HuntBoardFront", "HuntBoardBack" } do
			local face = gui[name].Frame
			t.eq(gui[name].Enabled, true)
			t.eq(gui[name].Adornee, part)
			t.eq(face.Word.Text, "HARBOR")
			t.eq(face.Name1.Text .. face.Name2.Text, "REYESHOLT")
			t.eq(face.Place1.Mark.Text, "?")
			t.eq(face.Place3.Mark.Text, "X")
			t.eq(face.Place3.Strike.Visible, true)
			t.eq(face.Place1.Here.Visible, false)
		end
		s.set("Hunt", HUNT)
		s.set("HuntBoard", { word = "WINTER", names = { "SATO", "HOLT" }, shift = 2 })
		s.run(0.2)
		local face = gui.HuntBoardBack.Frame
		t.eq(face.Word.Text, "WINTER")
		t.eq(face.Place1.Here.Visible, true)
		t.eq(face.Place1.Here.Text, "EON IS HERE")
		t.eq(face.Place2.Mark.Text, "X")
		-- What has to be compared has one colour, here and on the card.
		local hex = string.match(s.world.load("src/client/HuntHud").call(ORDER), 'color="#(%x+)"')
		local color = face.Word.TextColor3
		t.eq(hex, string.format("%02X%02X%02X", math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255)))
		s.set("Hunt", "")
		s.run(0.2)
		t.eq(gui.HuntBoardBack.Enabled, false)
	end)

	t.test("the end card's words", function()
		local Menu = setup().world.load("src/client/Menu")
		local stats = { alarms = 14, quick = 9, lost = 3, lies = 2, fooled = 1, strikes = 2, coresLost = 0 }
		local win = Menu.huntWords({ isWin = true, grade = "A", left = 0, seconds = 372.4, base = 60, stats = stats, best = { seconds = 340, grade = "S" } })
		t.eq(win.headline, "EON IS UNPLUGGED")
		t.eq(win.big, "6:12  A")
		t.eq(win.best, "BEST 5:40  S")
		t.eq(win.facts, "QUICK 9 OF 17  ·  LIES CAUGHT 2 OF 3  ·  CORES LOST 0")
		t.eq(Menu.huntWords({ isWin = false, left = 1, base = 40, seconds = 480, grade = "C" }).headline, "2 OF 3 PLUGS. IT IS DARK.")
		t.eq(Menu.huntWords({ isWin = false, left = 2, base = 0 }).headline, "THE BASE IS GONE")
		t.eq(Menu.huntWords({}).best, "")
	end)

	t.test("the end card is on the screen after a hunting day, and the old one after any other", function()
		local s = setup()
		s.round:SetAttribute("MenuMode", "Crew")
		s.world.load("src/client/Menu").start(s.room, s.round)
		s.fill()
		local function words()
			local found = {}
			for _, inst in s.me.PlayerGui.GameOver:GetDescendants() do
				if inst.Text and inst.Visible then
					found[inst.Text] = true
				end
			end
			return found
		end
		s.set("Over", { result = "Won", endsAt = s.world.clock + 20, again = {} })
		t.eq(s.me.PlayerGui.GameOver.Enabled, true)
		t.ok(words()["YOU HELD THE WORLD"] and words()["PLAY AGAIN"])
		s.set("HuntEnd", { isWin = true, grade = "A", left = 0, seconds = 372, base = 60 })
		t.ok(words()["EON IS UNPLUGGED"] and words().AGAIN and words()["6:12  A"])
		t.ok(not words()["PLAY AGAIN"])
		-- Nothing on top of anything else.
		local frames = {}
		for _, inst in s.me.PlayerGui.GameOver.Frame.Parent:GetDescendants() do
			if (inst.ClassName == "TextLabel" or inst.ClassName == "TextButton") and inst.Visible and inst.Name ~= "FreeMouse" then
				table.insert(frames, { inst.Position.Y.Offset, inst.Position.Y.Offset + inst.Size.Y.Offset, inst.Text })
			end
		end
		table.sort(frames, function(a, b)
			return a[1] < b[1]
		end)
		for index = 2, #frames do
			t.ok(frames[index][1] >= frames[index - 1][2] - 1, `{frames[index][3]} is on {frames[index - 1][3]}`)
		end
		t.ok(frames[#frames][2] <= 300, "too tall")
		s.set("HuntEnd", "")
		t.ok(words()["YOU HELD THE WORLD"])
	end)
end
