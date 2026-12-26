--!nocheck
-- The panels of the newer two-player games, run in the pretend Roblox: do they
-- start, take every picture the server can send, and ask for the right thing
-- when pressed? This says nothing about how they look. That needs Studio.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")

local function setup(name, rulesName, side, seed, level, isPair)
	local world = Pretend.new(".")
	world.services.Players.LocalPlayer = world.addPlayer("P1", 1)
	local area = world.new("Frame", "Area")
	area.AbsoluteSize = roblox.Vector2.new(520, 270)
	local s = { world = world, area = area, sent = {}, heard = {}, shakes = 0 }
	local Rules = require("../src/shared/Cyber/" .. rulesName)
	s.Rules = Rules
	s.clock = function()
		return world.services.Workspace:GetServerTimeNow()
	end
	s.game = Rules.new(seed, level, s.clock())
	s.view = world.load("src/client/MiniGames/" .. name).start(area, side, {
		send = function(action, extra)
			table.insert(s.sent, { action = action, extra = extra })
			Rules.act(s.game, side, action, extra, s.clock())
			s.draw()
		end,
		shake = function()
			s.shakes += 1
		end,
		sound = function(sound)
			s.heard[sound] = (s.heard[sound] or 0) + 1
		end,
		isGamepad = false,
	})
	function s.draw()
		-- Through JSON, as in the real game.
		s.view.draw(serde.decode("json", serde.encode("json", Rules.share(s.game))))
	end
	function s.run(seconds)
		for _ = 1, math.ceil(seconds * 10) do
			world.run(0.1, 1 / 30)
			if Rules.step(s.game, s.clock(), side == 1 or isPair, side == 2 or isPair) then
				s.draw()
			end
		end
	end
	function s.find(child)
		for _, inst in area:GetDescendants() do
			if inst.Name == child then
				return inst
			end
		end
		return nil
	end
	function s.touch(child)
		local kind = roblox.Enum.UserInputType.MouseButton1
		s.find(child).InputBegan:Fire({ UserInputType = kind, UserInputState = roblox.Enum.UserInputState.Begin, Position = roblox.Vector3.new(60, 0, 0) })
	end
	s.Rules.step(s.game, s.clock(), side == 1 or isPair, side == 2 or isPair)
	s.draw()
	return s
end

return function(t)

	t.test("pressure: the wheel winds both ways, the partner's gauge shows and one's own does not", function()
		local s = setup("ValvesTwo", "ValvesDuo", 1, 3, 3, true)
		local input = s.world.services.UserInputService
		local function key(name, isUp)
			input[if isUp then "InputEnded" else "InputBegan"]:Fire({ KeyCode = roblox.Enum.KeyCode[name], UserInputType = roblox.Enum.UserInputType.Keyboard })
		end
		s.run(0.2)
		t.ok(s.find("Gauge2").Parent.Visible and s.find("Gauge3").Parent.Visible)
		t.ok(not s.find("Gauge1").Parent.Visible, "sees its own needle")
		key("Left")
		s.run(1)
		key("Left", true)
		t.eq(s.sent[1].action, "Wind")
		local opened = s.game.water.turned[1]
		t.ok(opened < -0.3, `opened {opened}`)
		key("Space")
		s.run(1)
		key("Space", true)
		t.ok(s.game.water.turned[1] > opened + 0.3, `shut {s.game.water.turned[1]}`)
		-- A hand that only holds is heard of too, so that EON cannot turn it.
		local before = #s.sent
		s.touch("Wheel")
		s.run(1.2)
		t.ok(#s.sent >= before + 3, "a still hand says nothing")
		t.ok(s.Rules.isHeld(s.game, 1, s.clock()))
		s.view.stop()

		s = setup("ValvesTwo", "ValvesDuo", 1, 3, 3, true)
		s.run(15)
		t.ok((s.heard.Thunk or 0) + (s.heard.Valve or 0) >= 1, "EON's hand is not heard")
		s.view.stop()

		-- Alone: all of them, and the other wheel.
		s = setup("ValvesTwo", "ValvesDuo", 1, 3, 3, false)
		s.run(0.2)
		for pipe = 1, 3 do
			t.ok(s.find("Gauge" .. pipe).Parent.Visible, `alone, gauge {pipe}`)
		end
		s.world.services.UserInputService.InputBegan:Fire({ KeyCode = roblox.Enum.KeyCode.Tab, UserInputType = roblox.Enum.UserInputType.Keyboard })
		s.world.services.UserInputService.InputBegan:Fire({ KeyCode = roblox.Enum.KeyCode.Space, UserInputType = roblox.Enum.UserInputType.Keyboard })
		s.run(0.6)
		t.eq(s.sent[1].action, "WindOther")
		s.view.stop()
	end)

	t.test("relay: one's own pieces turn, and EON's hand shows on the partner's only", function()
		for side = 1, 2 do
			for _, isPair in { true, false } do
				local s = setup("RelayTwo", "RelayDuo", side, 77, 3, isPair)
				s.run(0.2)
				t.ok(s.find("Piece15") and s.find("Call"))
				local mine, theirs = side, 3 - side
				local stood = s.game.board.tiles[mine].turn
				s.touch("Piece" .. mine)
				t.eq(s.sent[1].extra, mine)
				t.eq(s.game.board.tiles[mine].turn, (stood + 1) % 4)
				s.touch("Piece" .. theirs)
				t.eq(#s.sent, if isPair then 1 else 2, "the partner's piece")
				local function edge(index)
					for _, inst in s.find("Piece" .. index):GetChildren() do
						if inst:IsA("UIStroke") then
							return inst.Thickness
						end
					end
				end
				for _, index in { mine, theirs } do
					s.game.grip = { index = index, at = s.clock() + 50 }
					s.draw()
					s.world.run(0.1, 1 / 30)
					t.eq(edge(index) == 5, not isPair or index == theirs, `side {side}, piece {index}`)
				end
				s.run(12)
				s.view.stop()
			end
		end
	end)

	t.test("the launch: one's own arm comes down under any key, the partner's only when nobody is there", function()
		for side = 1, 2 do
			for _, isPair in { true, false } do
				local s = setup("AbortTwo", "AbortDuo", side, 8, 3, isPair)
				local input = s.world.services.UserInputService
				local function key(name, isUp)
					input[if isUp then "InputEnded" else "InputBegan"]:Fire({ KeyCode = roblox.Enum.KeyCode[name], UserInputType = roblox.Enum.UserInputType.Keyboard })
				end
				-- Until both missiles of the first half are shut.
				local isHeld = false
				for _ = 1, 400 do
					local isRed = false
					for index, arm in s.game.arms do
						isRed = isRed or ((index == side or not isPair) and arm.mode == "Surge")
					end
					if isRed == isHeld then
						key("Space", isRed)
						isHeld = not isRed
					end
					s.run(0.1)
					if s.game.stopped[side] then
						break
					end
				end
				t.ok(s.game.stopped[side], `side {side}`)
				t.eq(s.game.torn, 0)
				for _, one in s.sent do
					t.ok(not isPair or one.extra == side, "the partner's arm")
				end
				t.ok((s.heard.Bolt or 0) >= 1, "the tube shuts")
				key("Space", true)
				s.run(0.3)
				t.eq(s.sent[#s.sent].action, "Let")
				t.ok(s.find("Slot") and s.find("Whose"))
				s.view.stop()
			end
		end
	end)

	t.test("hidden drones: every callsign is clear of its own bracket, and big enough to press", function()
		for _, side in { 1, 2 } do
			local s = setup("RadarTwo", "RadarDuo", side, 4242, 5, true)
			for _ = 1, 6 do
				s.run(2)
				for index, flight in s.game.puzzle.flights do
					local button = s.find(flight.callsign)
					local label
					for _, inst in button:GetDescendants() do
						label = if inst:IsA("TextLabel") then inst else label
					end
					local dive = s.game.dive
					t.eq(label.Text, if dive and dive.target == index then "DRONE" else flight.callsign)
					t.ok(label.TextSize >= 18, "small words")
					t.ok(button.Size.Y.Offset >= 30, `{index}: {button.Size.Y.Offset} px to press`)
					local thread = s.find("Thread" .. flight.callsign)
					t.ok(thread.Size.X.Offset >= 7, "no line to its plane")
					t.ok(thread.BackgroundTransparency < 0.5, "a line nobody can see")
					-- It moves with its plane: near the mark in the button.
					local mark
					for _, inst in button:GetChildren() do
						mark = if inst:IsA("Frame") then inst else mark
					end
					local dx = button.Position.X.Offset + mark.Position.X.Offset - thread.Position.X.Offset
					local dy = button.Position.Y.Offset + mark.Position.Y.Offset - thread.Position.Y.Offset
					t.ok(math.sqrt(dx * dx + dy * dy) < 20, "the line was left behind")
				end
			end
			-- Shot down, the line goes with the name.
			local gone = s.game.puzzle.flights[2].callsign
			s.game.down[2] = true
			s.draw()
			s.run(1)
			t.eq(s.find(gone).Visible, false)
			t.eq(s.find("Thread" .. gone).Visible, false, "a line to nothing")
			local first = s.game.puzzle.flights[1].callsign
			s.find(first).Activated:Fire()
			t.eq(s.sent[1].extra, 1)
			s.view.stop()
		end
	end)

	t.test("hidden drones: both panels show it hide again, dive and fall, and stay in step", function()
		for _, side in { 1, 2 } do
			for seed = 1, 6 do
				local s = setup("RadarTwo", "RadarDuo", side, seed * 13, 4, true)
				local function act(one, action, index)
					s.Rules.act(s.game, one, action, index, s.clock())
					s.draw()
				end
				local seen = {}
				for _ = 1, 40 do
					if s.game.isWon then
						break
					end
					local target = s.game.dive and s.game.dive.target
					for index, flight in s.game.puzzle.flights do
						target = target or (flight.isGhost and not s.game.down[index] and index) or nil
					end
					if #s.game.shots == 0 and (seen.Dive or #s.game.trades == 0 or s.game.dive) then
						if s.game.lock ~= target then
							act(1, "Lock", target)
						end
						act(2, "Fire", target)
					end
					s.run(0.5)
					seen[s.game.news.kind] = true
					local dive = s.game.dive
					if dive then
						local name = s.game.puzzle.flights[dive.target].callsign
						local mark = s.find(name):FindFirstChild("DroneMark")
						t.ok(mark.Visible, "the one that dives still has its callsign")
					end
				end
				t.ok(s.game.isWon, `side {side} seed {seed}`)
				t.ok(s.shakes == 0, "nothing went wrong")
				t.ok((s.heard.Splash or 0) >= 2)
				s.run(1)
				t.eq(s.find("Static").Visible, false)
				t.eq(s.find("Wreck"), nil, "it is gone in the end")
				t.eq(s.find("Track"), nil)
				s.view.stop()
			end
		end
	end)

	t.test("alone: no screen asks for a partner who is not there", function()
		local function words(s)
			local all = {}
			for _, inst in s.area:GetDescendants() do
				if (inst:IsA("TextLabel") or inst:IsA("TextButton")) and inst.Visible then
					table.insert(all, inst.Text)
				end
			end
			return string.upper(table.concat(all, " | "))
		end
		for _, side in { 1, 2 } do
			local radar = setup("RadarTwo", "RadarDuo", side, 4242, 3, false)
			radar.run(1)
			local said = words(radar)
			for _, bad in { "YOUR GUNNER", "YOUR SPOTTER", "OUT LOUD" } do
				t.ok(not string.find(said, bad, 1, true), `side {side}: {said}`)
			end
			radar.view.stop()
			local worm = setup("IsolateTwo", "IsolateDuo", side, 4242, 3, false)
			worm.run(1)
			local half = if side == 1 then "TOP HALF" else "BOTTOM HALF"
			said = words(worm)
			local _, times = string.gsub(said, half, "")
			t.eq(times, 1, `the name shows through its button: {said}`)
			worm.view.stop()
		end
	end)

	t.test("callouts: a press sends the word on it, and the partner's word shows", function()
		local world = Pretend.new(".")
		world.services.Players.LocalPlayer = world.addPlayer("P1", 1)
		local played = {}
		world.stubs["src/client/Sounds"] = {
			play = function(name)
				table.insert(played, name)
			end,
		}
		local gui, frame, marker = world.new("ScreenGui", "CrisisPanel"), world.new("Frame", "Panel"), world.new("Part", "RELAY")
		gui.AbsoluteSize, frame.AbsoluteSize = roblox.Vector2.new(844, 390), roblox.Vector2.new(590, 378)
		frame.Parent = gui
		local sent = {}
		local stop = world.load("src/client/Callouts").start(gui, frame, marker, { id = 4, kind = "RadarTwo" }, 1, function(action, extra)
			table.insert(sent, { action, extra })
		end)
		local buttons = {}
		for _, inst in gui:GetDescendants() do
			if inst:IsA("TextButton") then
				table.insert(buttons, inst)
			end
		end
		t.eq(#buttons, 4)
		buttons[3].Activated:Fire()
		t.eq(sent[1][1], "Call")
		t.eq(sent[1][2], "WRONG ONE")
		local banner
		for _, inst in frame:GetDescendants() do
			banner = if inst.Name == "Heard" then inst else banner
		end
		t.eq(banner.Visible, false)
		marker:SetAttribute("Call1", '{"id":4,"n":1,"word":"WRONG ONE"}')
		t.eq(banner.Visible, false, "their own word")
		marker:SetAttribute("Call2", '{"id":3,"n":1,"word":"NEXT"}')
		t.eq(banner.Visible, false, "an older strike")
		marker:SetAttribute("Call2", '{"id":4,"n":2,"word":"FIRED"}')
		t.eq(banner.Visible, true)
		t.eq(played[#played], "Count")
		world.run(3, 0.1)
		t.eq(banner.Visible, false, "it stays")
		stop()
		marker:SetAttribute("Call2", '{"id":4,"n":3,"word":"WAIT"}')
		t.eq(banner.Visible, false, "after the end")
	end)
end
