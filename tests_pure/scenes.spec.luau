--!nocheck
-- The long scenes (src/client/Scenes): every shot is on at its time, a press or
-- a death gives everything back, and a broken file is still words on black.
-- What it looks like has to be seen in Studio.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")

local OPENING = {
	{ text = "EON began as a chatbot. It told jokes. It never made a mistake.", seconds = 10.5 },
	{ text = "So we gave it the stations. One by one, the people went home.", seconds = 4 },
	{ text = "Lately, strange things have been happening.", seconds = 3.5 },
	{ text = "A city went dark, and every phone in it rang at once.", seconds = 3.5 },
	{ text = "One base was never handed over. Off the grid, run by people. Built for this.", seconds = 4 },
	{ text = "Tonight, we pulled the last line out.", seconds = 3 },
	{ text = "Hello.", seconds = 2, voice = "Eon" },
}

local function setup(options)
	options = options or {}
	local world = Pretend.new(".")
	local services = world.services
	services.GuiService.ReducedMotionEnabled = options.isReduced == true
	for _, name in { "Lighting", "ProximityPromptService" } do
		services[name] = world.new(name, name)
	end
	services.ProximityPromptService.Enabled = true
	services.UserInputService.GetFocusedTextBox = function() end
	services.RunService.BindToRenderStep = function() end
	local waiting = {}
	services.RunService.RenderStepped = {
		Wait = function()
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end,
		Fire = function()
			local now = waiting
			waiting = {}
			for _, thread in now do
				world.spawn(thread)
			end
		end,
	}
	local me = world.addPlayer("P1", 1)
	world.localPlayer = me
	services.Players.LocalPlayer = me
	me.Character.PivotTo = function() end
	me.Character.Humanoid.Died = world.new("Signal").Activated
	local camera = world.new("Camera", "Camera")
	camera.FieldOfView, camera.CameraType = 70, roblox.Enum.CameraType.Custom
	camera.ViewportSize = roblox.Vector2.new(1280, 720)
	services.Workspace.CurrentCamera = camera

	local quiet = { Connect = function() end }
	world.stubs["src/client/Moments"] = { start = function() end, Happened = quiet, isLow = function() end }
	world.stubs["src/client/Defeat"] = { start = function() end, EYE_AT = 1, CUT_AT = 4, BACK_AT = 6 }
	world.stubs["src/client/PhaseHud"] = { follow = function() end }
	local s = { world = world, camera = camera, me = me, sounds = {}, stops = 0 }
	world.stubs["src/client/SceneSounds"] = {
		shot = function(name, index)
			table.insert(s.sounds, `{name}{index}`)
		end,
		stop = function()
			s.stops += 1
		end,
	}
	if options.isBroken then
		world.stubs["src/client/Scenes/Sets"] = {}
	end

	local function add(parent, class, name)
		local item = world.new(class, name)
		item.Parent = parent
		return item
	end
	local room = add(services.Workspace, "Model", "CommandRoom")
	local wall = add(room, "Part", "MapWall")
	add(room, "Part", "TableScreen")
	add(add(room, "Folder", "Decor"), "Part", "DecorTower")
	local desk = add(add(room, "Folder", "Stations"), "Model", "SILOS")
	for _, name in { "LeftScreen", "LogScreen", "RightScreen", "Sign" } do
		add(desk, "Part", name)
	end
	s.strip = add(room, "Part", "Strip")
	s.strip.Material, s.strip.LocalTransparencyModifier = roblox.Enum.Material.Neon, 0
	local rocket = add(services.Workspace, "Model", "Rocket")
	add(rocket, "Part", "ShipRoot")
	add(add(rocket, "Part", "BoosterExhaust"), "PointLight", "PointLight")
	-- A bit of the real wall, and another screen that must step aside.
	local map = add(me.PlayerGui, "SurfaceGui", "MapWallGui")
	map.Adornee = wall
	s.land = add(map, "Frame", "Land")
	s.land.Position, s.land.BackgroundColor3 = roblox.UDim2.fromOffset(700, 100), roblox.Color3.fromRGB(8, 43, 61)
	s.blue = s.land.BackgroundColor3
	s.hud = add(me.PlayerGui, "ScreenGui", "Hud")
	s.hud.ResetOnSpawn = false

	local round = world.new("Folder", "Round")
	s.round = round
	for name, value in { State = "Quiet", Scene = "", Phase = 0, TakeoverStage = 0, Report = "", TrapData = "", TrapChoice = "" } do
		round:SetAttribute(name, value)
	end
	for _, name in { "SkipScene", "ReadPiece", "TeamMessage", "RequestTrap" } do
		add(round, "RemoteEvent", name)
	end
	s.skips = 0
	round.SkipScene.OnServerEvent:Connect(function()
		s.skips += 1
	end)
	s.Cinema = world.load("src/client/Cinema")
	s.Story = world.load("src/client/StoryScreens")
	s.Scenes = world.load("src/client/Scenes")
	world.load("src/client/Scenes/Opening") -- reading a file cannot wait until it plays
	s.Story.start(room, round)
	s.Cinema.start(room, round)
	s.Scenes.start(room, round)
	function s.open(ago)
		round:SetAttribute("Scene", services.HttpService:JSONEncode({ number = 1, kind = "Opening", lines = OPENING, startsAt = world.clock - (ago or 0) }))
	end
	function s.run(seconds)
		world.run(seconds, 0.05)
	end
	function s.black()
		return me.PlayerGui.StoryScene.Frame.BackgroundTransparency
	end
	function s.press()
		services.UserInputService.InputBegan:Fire({ UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode.W })
	end
	-- True once the player has everything back.
	function s.isFree()
		local left = {}
		for _, item in services.Workspace:GetChildren() do
			if string.sub(item.Name, 1, 5) == "Scene" then
				table.insert(left, item.Name)
			end
		end
		for _, item in me.PlayerGui:GetChildren() do
			if string.sub(item.Name, 1, 5) == "Scene" then
				table.insert(left, item.Name)
			end
		end
		return #left == 0
			and camera.CameraType == roblox.Enum.CameraType.Custom
			and camera.FieldOfView == 70
			and s.hud.Parent == me.PlayerGui
			and services.ProximityPromptService.Enabled
			and not me:GetAttribute("InScene")
			and not s.Cinema.isPlaying()
			and s.strip.LocalTransparencyModifier == 0
			and s.land.BackgroundColor3 == s.blue
			and not me.PlayerGui.StoryScene.Enabled
	end
	return s
end

return function(t)
	t.test("a plan goes on after the last words, and the rocket's is its own", function()
		local Plan = Pretend.new(".").load("src/shared/ScenePlan")
		local steps = Plan.of("Opening", OPENING)
		t.eq(#steps, 9)
		t.eq(steps[8].at, 30.5)
		t.ok(math.abs(Plan.length("Opening", OPENING) - 35.1) < 1e-6, "the way in is part of it")
		local at = {}
		for _, step in Plan.of("Launch", {}) do
			table.insert(at, step.at - 16)
		end
		t.eq(table.concat(at, " "), "-16 -13 -10 -6 -3 -1 2 18 21 28", "docs/CUTSCENES.md")
		t.eq(Plan.length("Ending", { { text = "No storyboard", seconds = 5 } }), 5)
	end)

	t.test("every shot of the opening is on at its time, and then all of it is gone", function()
		local s = setup()
		s.open()
		local seen = {}
		local before = nil
		for step = 1, 71 do
			s.run(0.5)
			t.eq(s.black(), if step <= 70 then 1 else s.black(), `a picture at {step / 2}`)
			local at = s.camera.CFrame.Position
			if before and (at - before).Magnitude > 20 then
				table.insert(seen, step / 2)
			end
			before = at
		end
		-- The cuts. Shots 1 to 3 are one move.
		t.eq(table.concat(seen, " "), "18.5 22 26 29 31 33", "cuts")
		s.run(1.5)
		t.ok(s.isFree(), "everything is back")
	end)

	t.test("one press skips all of it within a second, in any shot", function()
		for _, at in { 1, 6, 12, 16.5, 19.5, 23.5, 27, 29.5, 31.5, 34.5 } do
			local s = setup()
			s.open()
			s.run(at)
			s.press()
			s.run(0.95)
			t.ok(s.isFree(), `skipped at {at}`)
			t.eq(s.skips, 1, "the server is told")
			t.eq(s.stops > 0, at >= 30.5, "the way in's sound is stopped by hand")
		end
	end)

	t.test("a press left over from before does not skip it", function()
		local s = setup()
		s.open()
		s.run(0.3)
		s.press()
		s.run(1)
		t.eq(s.skips, 0)
	end)

	t.test("a late player starts at the right shot", function()
		for _, late in { 5, 22.5, 26.5, 33.2 } do
			local early, new = setup(), setup()
			early.open()
			early.run(late + 0.5)
			new.open(late)
			new.run(0.5)
			t.ok((early.camera.CFrame.Position - new.camera.CFrame.Position).Magnitude < 0.6, `the same place at {late}`)
			t.eq(new.black(), 1)
		end
	end)

	t.test("reduced motion: the camera only cuts", function()
		local s = setup({ isReduced = true })
		s.open()
		s.run(0.5)
		local places = {}
		for _ = 1, 138 do
			places[tostring(s.camera.CFrame)] = true
			s.run(0.25)
		end
		local count = 0
		for _ in places do
			count += 1
		end
		t.eq(count, 9, "one place to a shot")
	end)

	t.test("a death or a new state gives everything back", function()
		local s = setup()
		s.open()
		s.run(23.5)
		s.me.Character.Humanoid.Died:Fire()
		s.run(1)
		t.eq(s.camera.CameraType, roblox.Enum.CameraType.Custom)
		t.eq(s.black(), 0, "the rest of the words are on black")
		s.run(8.5)
		t.ok(s.isFree(), "after a death")

		s = setup()
		s.open()
		s.run(23.5)
		s.round:SetAttribute("State", "Assault")
		s.run(1)
		t.ok(s.isFree(), "after a new state")
	end)

	t.test("a broken file is words on black", function()
		local s = setup({ isBroken = true })
		s.open()
		s.run(6)
		t.eq(s.black(), 0)
		t.eq(s.camera.CameraType, roblox.Enum.CameraType.Custom)
		s.run(27)
		t.ok(s.isFree())
	end)
end
