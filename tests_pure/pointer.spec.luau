--!nocheck
-- Who has the mouse (src/client/Pointer.luau), with the whole game's own screens in the
-- pretend Roblox: on foot it turns the view, and there is a pointer for everything that
-- has to be clicked. How it feels is for Studio.

local roblox = require("@lune/roblox")
local Server = require("./support/server")
local Enum, UDim2, CFrame, Vector3 = roblox.Enum, roblox.UDim2, roblox.CFrame, roblox.Vector3

local LOCKED, FREE = Enum.MouseBehavior.LockCenter, Enum.MouseBehavior.Default

-- `hasFilms`: with the films as they come. Without them nothing takes the picture away
-- while something else is looked at.
local function setup(hasFilms)
	local s = Server(1)
	if not hasFilms then
		local none = setmetatable({ BAR = 0.1 }, { __index = function()
			return function()
				return false
			end
		end })
		for _, name in { "Cinema", "Scenes", "StoryScreens" } do
			s.world.stubs["src/client/" .. name] = none
		end
	end
	s.ui = s.services.UserInputService
	s.ui.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
	s.startScreens()
	s.me = s.crew[1]
	s.gui = s.me.PlayerGui
	s.camera = s.services.Workspace.CurrentCamera
	s.camera.CameraType = Enum.CameraType.Custom
	s.Pointer = s.world.load("src/client/Pointer")
	-- Until every part of the client has started.
	s.until_(60, function()
		return s.me:GetAttribute("ClientUp") == true
	end)
	s.run(1)
	function s.is(name)
		return s.ui.MouseBehavior == (if name == "Look" then LOCKED else FREE) and s.ui.MouseIconEnabled == (name == "Point")
	end
	function s.key(code, isUp, isTaken)
		s.ui[if isUp then "InputEnded" else "InputBegan"]:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode[code] }, isTaken == true)
		s.run(0.3)
	end
	return s
end

return function(t)
	local s = setup()
	-- Something needs the pointer, and then it does not.
	local function lends(name, on, off)
		on()
		s.run(0.3)
		t.ok(s.is("Point"), `{name}: no pointer`)
		t.ok(s.me:GetAttribute("PointerWhy") ~= nil, name)
		off()
		s.run(0.3)
		t.ok(s.is("Look"), `{name}: the view did not get the mouse back, because of {s.me:GetAttribute("PointerWhy")}`)
	end

	t.test("on foot the mouse turns the view, with a dot and no arrow", function()
		t.ok(s.is("Look"), s.me:GetAttribute("PointerWhy"))
		t.eq(s.gui.ViewGui.Dot.Visible, true)
		t.ok(s.gui.ViewGui.Dot.Size.X.Offset <= 5, "a tiny one")
	end)

	t.test("a panel, the menu, Roblox's own menu and the console have a pointer", function()
		for _, name in { "InPanel", "InMenu" } do
			lends(name, function()
				s.me:SetAttribute(name, true)
			end, function()
				s.me:SetAttribute(name, nil)
			end)
		end
		lends("Esc", function()
			s.services.GuiService.MenuIsOpen = true
		end, function()
			s.services.GuiService.MenuIsOpen = false
		end)
		local real = s.services.StarterGui.GetCore
		lends("F9", function()
			s.services.StarterGui.GetCore = function(_, name)
				return name == "DevConsoleVisible"
			end
		end, function()
			s.services.StarterGui.GetCore = real
		end)
	end)

	t.test("so has typing, in a box of ours and in the chat", function()
		lends("box", function()
			s.ui.TextBoxFocused:Fire()
		end, function()
			s.ui.TextBoxFocusReleased:Fire()
		end)
		local bar = s.services.TextChatService.ChatInputBarConfiguration
		lends("chat", function()
			bar.IsFocused = true
		end, function()
			bar.IsFocused = false
		end)
	end)

	t.test("holding left Alt frees it, and another window in front does", function()
		lends("Alt", function()
			s.key("LeftAlt")
		end, function()
			s.key("LeftAlt", true)
		end)
		lends("away", function()
			s.ui.WindowFocusReleased:Fire()
		end, function()
			s.ui.WindowFocused:Fire()
		end)
		-- Alt and Tab: the end of the key never comes.
		lends("Alt Tab", function()
			s.key("LeftAlt")
			s.ui.WindowFocusReleased:Fire()
		end, function()
			s.ui.WindowFocused:Fire()
		end)
		-- And if nobody says that the window is back, a press in it does.
		lends("no word", function()
			s.ui.WindowFocusReleased:Fire()
		end, function()
			s.ui.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1 }, false)
		end)
	end)

	t.test("any button on the screen that can be seen gets it, without asking", function()
		local new = s.world.new
		local screen = new("ScreenGui", "SomethingNew")
		screen.Enabled = true
		local holder = new("Frame", "Holder")
		holder.Parent = screen
		for _, class in { "TextButton", "ImageButton", "TextBox" } do
			local item = new(class, "New" .. class)
			item.Parent = holder
			lends(class, function()
				screen.Parent = s.gui
			end, function()
				screen.Parent = nil
			end)
			screen.Parent = nil
			item:Destroy()
		end
		local item = new("TextButton", "Press")
		item.Parent = holder
		lends("again", function()
			screen.Parent = s.gui
		end, function()
			holder.Visible = false
		end)
		lends("shown", function()
			holder.Visible = true
		end, function()
			screen.Enabled = false
		end)
		lends("on", function()
			screen.Enabled = true
		end, function()
			item:SetAttribute("Keyed", true)
		end)
		screen:Destroy()
	end)

	t.test("the crew box opens with M and gives the pointer, and not while somebody types", function()
		local open = s.gui.MenuButton:FindFirstChildOfClass("TextButton")
		t.eq(open.Text, "M  CREW")
		lends("M", function()
			s.key("M")
			t.eq(s.gui.CrewMenu.Enabled, true)
		end, function()
			s.key("M")
		end)
		t.eq(s.gui.CrewMenu.Enabled, false)
		s.key("M", false, true)
		t.eq(s.gui.CrewMenu.Enabled, false, "the chat had that one")
		s.me:SetAttribute("InPanel", true)
		s.key("M")
		t.eq(s.gui.CrewMenu.Enabled, false, "a letter in a mini game")
		s.me:SetAttribute("InPanel", nil)
		s.run(0.3)
	end)

	t.test("the ship's console has it once a satellite can be shut off", function()
		lends("Orbit", function()
			s.Pointer.want("Orbit", true)
		end, function()
			s.Pointer.want("Orbit", false)
		end)
	end)

	t.test("a film has neither an arrow nor the view", function()
		s.me:SetAttribute("InScene", true)
		s.run(0.3)
		t.ok(s.is("Hide"))
		t.eq(s.gui.ViewGui.Dot.Visible, false)
		s.me:SetAttribute("InScene", nil)
		s.camera.CameraType = Enum.CameraType.Scriptable
		s.run(0.3)
		t.ok(s.is("Hide"), "also when only the camera is a film's")
		s.camera.CameraType = Enum.CameraType.Custom
		s.run(0.3)
		t.ok(s.is("Look"))
	end)

	t.test("in first person a panel frees it, and the right button still turns the view there", function()
		local far = s.camera.CFrame
		s.camera.CFrame = CFrame.new(s.camera.Focus.Position + Vector3.new(0, 0, 0.5))
		s.me:SetAttribute("InPanel", true)
		s.run(0.3)
		t.eq(s.gui.PointerFree.Free.Visible, true)
		s.ui.MouseBehavior = LOCKED -- Roblox's camera does this each frame in first person
		s.run(0.1)
		t.ok(s.is("Point"))
		s.ui.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton2 }, false)
		s.ui.MouseBehavior = LOCKED
		s.run(0.1)
		t.eq(s.ui.MouseBehavior, LOCKED)
		s.ui.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton2 }, false)
		s.run(0.1)
		t.ok(s.is("Point"))
		s.me:SetAttribute("InPanel", nil)
		s.run(0.3)
		t.eq(s.gui.PointerFree.Free.Visible, false)
		t.ok(s.is("Look"))
		s.camera.CFrame = far
	end)

	t.test("dying and coming back does not keep the pointer or lose it", function()
		s.me.Character.Humanoid.Health = 0
		s.run(0.3)
		t.ok(s.is("Look"))
		s.me:SetAttribute("InPanel", true)
		s.run(0.3)
		t.ok(s.is("Point"))
		s.me:SetAttribute("InPanel", nil)
		s.me.Character.Humanoid.Health = 100
		s.run(0.3)
		t.ok(s.is("Look"))
	end)

	t.test("switched off, it is as it was: an arrow on foot, and the view for a gun", function()
		s.Pointer.MOUSE_LOOK = false
		s.run(0.3)
		t.ok(s.is("Point"))
		s.Pointer.look("Test", true)
		s.run(0.3)
		t.ok(s.is("Look"))
		s.Pointer.look("Test", false)
		s.run(0.3)
		t.ok(s.is("Point"))
		s.Pointer.MOUSE_LOOK = true
		s.run(0.3)
		t.ok(s.is("Look"))
	end)

	t.test("a thumb and a gamepad are left alone", function()
		for _, name in { "Touch", "Gamepad" } do
			s.ui.PreferredInput = Enum.PreferredInput[name]
			s.run(0.3)
			t.eq(s.ui.MouseBehavior, FREE, name)
			-- Whatever Roblox does with the mouse then is not changed.
			s.ui.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
			s.run(0.3)
			t.eq(s.ui.MouseBehavior, Enum.MouseBehavior.LockCurrentPosition, name)
			t.eq(s.ui.MouseIconEnabled, true, name)
			s.ui.MouseBehavior = FREE
		end
		t.eq(s.gui.ViewGui.Dot.Visible, true, "a gamepad always had the dot")
		t.eq(s.gui.MenuButton:FindFirstChildOfClass("TextButton").Text, "CREW")
		s.ui.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
		s.run(0.3)
		t.ok(s.is("Look"))
	end)

	t.test("over a whole game: nothing keeps the pointer that has no need of it, and the card at the end has it", function()
		local g = setup(true)
		local last, since = "", 0
		local out, all = 0, 0
		local whys = {}
		local pressed = nil -- what READY says once its key has been pressed
		t.ok(g.until_(1500, function()
			local state = g.round:GetAttribute("State")
			if state ~= last then
				last, since = state, g.world.clock
			end
			local at = g.world.clock - since
			if at > 40 and at < 40.5 and state == "Assault" then
				g.services.Workspace:SetAttribute("HuntSkip", "Win")
			elseif at > 60 and at < 60.5 and state == "Launch" then
				g.services.Workspace:SetAttribute("HuntSkip", "Copy")
			end
			local card = g.gui:FindFirstChild("Break") -- a film takes the screens away
			local ready = card and card:FindFirstChild("Frame"):FindFirstChildOfClass("TextButton")
			if not pressed and card and card.Enabled and ready.Visible and ready.Text == "ENTER  READY" then
				g.key("Return")
				pressed = ready.Text
			end
			local isOver = (g.round:GetAttribute("GameEnd") or "") ~= ""
			if not isOver and g.me:GetAttribute("InScene") ~= true then
				all += 1
				local why = g.me:GetAttribute("PointerWhy")
				if why then
					out += 1
					whys[why] = true
				end
			end
			return isOver
		end))
		local names = {}
		for name in whys do
			table.insert(names, name)
		end
		t.ok(all > 500, all)
		-- Alone, everybody is ready then, and the break may be over at once.
		t.ok(pressed ~= nil, "the break never offered its key")
		t.ok(out <= 3, `{out} of {all} looks: {table.concat(names, ", ")}`)
		g.run(3)
		t.eq(g.gui.GameOver.Enabled, true)
		t.ok(g.is("Point"), "PLAY AGAIN has to be clicked")
	end)
end
