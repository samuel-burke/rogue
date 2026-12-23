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
	local s = { world = world, sent = {}, heard = {}, shakes = 0 }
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
	t.test("override: the presser's keys ask, the watcher's do not, and a mistake is felt", function()
		local s = setup("OverrideTwo", "OverrideDuo", 2, 5, 3, true)
		local code = s.Rules.code(5, 3, 1)
		s.touch("Key" .. code[1])
		t.eq(s.sent[1].action, "Key")
		t.eq(s.sent[1].extra, code[1])
		t.eq(s.game.entered, 1)
		s.touch("Key" .. code[2] % 9 + 1)
		t.eq(s.shakes, 1)
		for _, key in code do
			s.touch("Key" .. key)
		end
		t.eq(s.game.round, 2)
		s.run(3)
		local before = #s.sent
		s.touch("Key1")
		t.eq(#s.sent, before, "watching now")
		s.run(6)
		t.ok((s.heard.Tick or 0) >= 3, "the row never flashed for them")
		s.view.stop()
	end)

	t.test("code lock: pressing a wheel sends the letter in its window", function()
		for _, side in { 1, 2 } do
			local s = setup("DecryptTwo", "DecryptDuo", side, 9, 4, true)
			s.run(1)
			s.touch("Wheel2")
			local index = s.sent[1].extra // 100
			t.eq(index, side * 2)
			t.eq(s.sent[1].extra % 100, s.Rules.inWindow(s.game.wheels[index], s.game.began, s.clock()))
			s.run(20)
			t.ok(s.game.changes >= 1)
			s.view.stop()
		end
		local alone = setup("DecryptTwo", "DecryptDuo", 1, 9, 4, false)
		alone.run(3)
		alone.view.stop()
	end)

	t.test("ransomware: signing, a wrong one, and the second server", function()
		local s = setup("BackupTwo", "BackupDuo", 1, 77, 4, true)
		local bad = s.game.servers[1].puzzle.infectedFrom
		s.find("Backup" .. bad).Activated:Fire()
		t.eq(s.sent[1].action, "Sign")
		s.Rules.act(s.game, 2, "Sign", bad, s.clock())
		s.draw()
		s.run(1.5)
		t.eq(s.shakes, 1)
		s.find("Backup" .. bad).Activated:Fire()
		t.eq(#s.sent, 1, "tried it again")
		local answer = s.game.servers[1].answer
		s.find("Backup" .. answer).Activated:Fire()
		s.Rules.act(s.game, 2, "Sign", answer, s.clock())
		s.run(1.5)
		t.eq(s.game.round, 2)
		s.run(3)
		s.view.stop()
	end)

	t.test("pressure: holding the wheel winds it, and the partner's warning is heard", function()
		local s = setup("ValvesTwo", "ValvesDuo", 1, 3, 3, true)
		local wheel = s.find("Wheel")
		wheel.AbsolutePosition, wheel.AbsoluteSize = roblox.Vector2.new(0, 0), roblox.Vector2.new(200, 200)
		s.touch("Wheel")
		s.run(1.5)
		t.eq(s.sent[1].action, "Wind")
		t.ok(s.game.wheels[1].turned > 0.4, `{s.game.wheels[1].turned}`)
		s.run(10)
		t.ok((s.heard.Hiss or 0) >= 1, "no warning for the partner's pipe")
		t.ok(s.shakes >= 1, "never let go, and no kick")
		s.view.stop()
	end)

	t.test("callouts: a press sends its place in the list, and the partner's word shows", function()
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
		local stop = world.load("src/client/Callouts").start(gui, frame, marker, { id = 4, kind = "OverrideTwo" }, 1, function(action, extra)
			table.insert(sent, { action, extra })
		end)
		local buttons = {}
		for _, inst in gui:GetDescendants() do
			if inst:IsA("TextButton") then
				table.insert(buttons, inst)
			end
		end
		t.eq(#buttons, 9)
		buttons[6].Activated:Fire()
		t.eq(sent[1][1], "Call")
		t.eq(sent[1][2], 6)
		local banner
		for _, inst in frame:GetDescendants() do
			banner = if inst.Name == "Heard" then inst else banner
		end
		t.eq(banner.Visible, false)
		marker:SetAttribute("Call1", '{"id":4,"n":1,"word":"6"}')
		t.eq(banner.Visible, false, "their own word")
		marker:SetAttribute("Call2", '{"id":3,"n":1,"word":"2"}')
		t.eq(banner.Visible, false, "an older strike")
		marker:SetAttribute("Call2", '{"id":4,"n":2,"word":"9"}')
		t.eq(banner.Visible, true)
		t.eq(played[#played], "Count")
		world.run(3, 0.1)
		t.eq(banner.Visible, false, "it stays")
		stop()
		marker:SetAttribute("Call2", '{"id":4,"n":3,"word":"1"}')
		t.eq(banner.Visible, false, "after the end")
	end)
end
