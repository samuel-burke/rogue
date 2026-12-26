--!nocheck
-- The first screen (src/first/Loading.client.luau) in a pretend Roblox. What matters
-- most: it always goes away. Also Roblox's chat and list of players, made quiet.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")

local function setup(how)
	how = how or {}
	local world = Pretend.new(".")
	world.preload("src/first")
	local s = { world = world, isLoaded = false, removed = 0 }
	local me = world.addPlayer("Me", 1)
	world.localPlayer = me
	world.services.Players.LocalPlayer = me
	local first = world.new("ReplicatedFirst", "ReplicatedFirst")
	first.RemoveDefaultLoadingScreen = function()
		s.removed += 1
		-- Ours has to be up by then, or the bare world shows.
		s.wasUp = me.PlayerGui:FindFirstChild("Loading") ~= nil
		if how.isBroken then
			error("not today")
		end
	end
	world.services.ReplicatedFirst = first
	if how.isBroken then
		world.services.TweenService = { Create = function()
			error("no tweens")
		end }
	end
	s.me = me
	function s.start()
		world.spawn(function()
			world.load("src/first/Loading.client")
		end)
		s.wasThere = me.PlayerGui:FindFirstChild("Loading") ~= nil
	end
	function s.screen()
		return me.PlayerGui:FindFirstChild("Loading")
	end
	-- `game` of the script asks this world.
	function s.finish()
		s.isLoaded = true
	end
	world.isLoaded = function()
		return s.isLoaded
	end
	return s
end

return function(t)
	t.test("black with the name on it at once, in place of Roblox's own", function()
		local s = setup()
		s.start()
		t.ok(s.screen())
		t.eq(s.removed, 1)
		t.eq(s.wasUp, true)
		t.eq(s.screen().Frame.Title.Image, (string.match(require("@lune/fs").readFile("src/client/Logo.luau"), 'Logo.IMAGE = "(.-)"')), "the same one as in the menu")
		t.eq(s.screen().Frame.Title.Plain.Text, "ROGUE")
		t.eq(s.screen().Frame.Title.Plain.Visible, true)
		t.eq(s.screen().Frame.BackgroundTransparency, 0)
	end)

	t.test("it waits for the game, then for the menu and for the crew in it", function()
		local s = setup()
		s.start()
		s.world.run(5)
		s.finish()
		s.world.run(2)
		t.ok(s.screen(), "loaded, but nothing is up yet")
		local menu = s.world.new("ScreenGui", "MainMenu")
		menu.Parent = s.me.PlayerGui
		s.me:SetAttribute("ClientUp", true)
		s.world.run(0.5)
		t.eq(s.screen().Frame.BackgroundTransparency, 0, "an empty room")
		local crew = s.world.new("Model", "MenuCrew")
		crew.Parent = s.world.services.Workspace
		s.world.run(0.2)
		t.eq(s.screen().Frame.BackgroundTransparency, 1, "a tween is over at once here")
		s.world.run(1.5)
		t.ok(s.wasThere, "it never came")
		t.eq(s.screen(), nil)
	end)

	t.test("somebody who joins a game has no menu to wait for", function()
		local s = setup()
		s.finish()
		s.me:SetAttribute("ClientUp", true)
		s.start()
		s.world.run(1.2)
		t.ok(s.wasThere, "it never came")
		t.eq(s.screen(), nil)
	end)

	t.test("nobody walks into the menu: it goes all the same", function()
		local s = setup()
		s.finish()
		s.world.new("ScreenGui", "MainMenu").Parent = s.me.PlayerGui
		s.me:SetAttribute("ClientUp", true)
		s.start()
		s.world.run(5)
		t.ok(s.wasThere, "it never came")
		t.eq(s.screen(), nil)
	end)

	t.test("our own scripts never say they are up: it goes 12 seconds after the game is in", function()
		local s = setup()
		s.start()
		s.world.run(3)
		s.finish()
		s.world.run(10)
		t.ok(s.screen())
		s.world.run(4)
		t.ok(s.wasThere, "it never came")
		t.eq(s.screen(), nil)
	end)

	t.test("the game never says it is loaded: a minute is the most", function()
		for _, isUp in { false, true } do
			local s = setup()
			if isUp then
				s.me:SetAttribute("ClientUp", true)
			end
			s.start()
			s.world.run(58)
			t.ok(s.screen())
			s.world.run(4)
			t.ok(s.wasThere, "it never came")
			t.eq(s.screen(), nil)
		end
	end)

	t.test("Roblox refuses everything it is asked: it still goes", function()
		local s = setup({ isBroken = true })
		s.start()
		s.finish()
		s.me:SetAttribute("ClientUp", true)
		s.world.run(3)
		t.ok(s.wasThere, "it never came")
		t.eq(s.screen(), nil)
	end)

	t.test("it needs nothing of ours, and both project files have it", function()
		local fs = require("@lune/fs")
		local serde = require("@lune/serde")
		local source = fs.readFile("src/first/Loading.client.luau")
		t.eq(string.find(source, "require(", 1, true), nil)
		-- One picture, and the name in letters for as long as that is not there.
		t.eq(select(2, string.gsub(source, "rbxassetid", "")), 1)
		for _, name in { "default.project.json", "test.project.json" } do
			local tree = serde.decode("json", fs.readFile(name)).tree
			t.eq(tree.ReplicatedFirst.First["$path"], "src/first", name)
		end
		-- The words it waits for are the ones the game says.
		t.ok(string.find(fs.readFile("src/client/init.client.luau"), 'SetAttribute("ClientUp", true)', 1, true))
	end)

	t.test("the chat: no bubbles, small, nearly clear, and out of the menu's way", function()
		local s = setup()
		s.world.services.UserInputService.PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse
		local chat = s.world.services.TextChatService
		s.me:SetAttribute("InMenu", true)
		s.world.load("src/client/ChatLook").start()
		t.eq(chat.BubbleChatConfiguration.Enabled, false)
		local window = chat.ChatWindowConfiguration
		t.ok(window.Enabled ~= false, "it can still be read")
		t.ok(chat.ChatInputBarConfiguration.Enabled ~= false, "and written")
		t.ok(window.BackgroundTransparency >= 0.7)
		t.ok(window.TextSize <= 14)
		t.eq(window.HorizontalAlignment, roblox.Enum.HorizontalAlignment.Right)
		s.me:SetAttribute("InMenu", false)
		t.eq(window.HorizontalAlignment, roblox.Enum.HorizontalAlignment.Left)
		t.eq(window.VerticalAlignment, roblox.Enum.VerticalAlignment.Bottom)
		s.world.services.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
		t.eq(window.VerticalAlignment, roblox.Enum.VerticalAlignment.Top, "clear of the thumb")
	end)

	t.test("Roblox's list of players is off and its chat on, before the menu", function()
		local s = setup()
		local seen = {}
		s.world.services.StarterGui.SetCoreGuiEnabled = function(_, kind, isOn)
			seen[kind] = isOn
		end
		s.world.load("src/client/Hud").quiet()
		t.eq(seen[roblox.Enum.CoreGuiType.PlayerList], false)
		t.eq(seen[roblox.Enum.CoreGuiType.Chat], true)
	end)

	t.test("no letters of Roblox's own menus on anything a player sees", function()
		local fs = require("@lune/fs")
		-- The big wall is Samuel's own pick. The other two are the removed old game's.
		local allowed = { ["src/client/ScreenKit.luau"] = true, ["src/server/Upgrades.luau"] = true, ["src/server/Threat.luau"] = true }
		local function walk(folder)
			for _, name in fs.readDir(folder) do
				local path = `{folder}/{name}`
				if fs.isDir(path) then
					walk(path)
				elseif string.match(name, "%.luau$") and not allowed[path] then
					local source = fs.readFile(path)
					t.ok(not string.find(source, "Font.Gotham") and not string.find(source, "Font.Builder") and not string.find(source, "BuilderSans.json"), path)
				end
			end
		end
		walk("src")
	end)
end
