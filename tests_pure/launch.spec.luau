--!nocheck
-- The rocket's film (src/client/Scenes/Launch.luau) and who sees it, from when
-- (Cinema.luau). What it looks like has to be seen in Studio.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local V, CF = roblox.Vector3.new, roblox.CFrame.new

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
	local function add(parent, class, name)
		local item = world.new(class, name)
		item.Parent = parent
		return item
	end
	local function person(name, id)
		local who = world.addPlayer(name, id)
		local body = who.Character
		body.PivotTo = function() end
		body.Humanoid.Died = world.new("Signal").Activated
		body.Humanoid.HipHeight = 2
		body.HumanoidRootPart.Size = V(2, 2, 1)
		local torso = add(body, "Part", "UpperTorso")
		torso.Size, torso.CFrame = V(2, 2, 1), CF(0, 3, 0)
		body.Clone = function()
			local copy = world.new("Model", "Copy")
			copy.PivotTo = function() end
			add(copy, "Part", "HumanoidRootPart")
			return copy
		end
		return who
	end
	local s = { world = world, shots = {}, stops = 0 }
	local me = person("P1", 1)
	for index = 2, options.players or 1 do
		person(`P{index}`, index)
	end
	world.localPlayer, services.Players.LocalPlayer = me, me
	s.me, s.root, s.human = me, me.Character.HumanoidRootPart, me.Character.Humanoid
	local camera = world.new("Camera", "Camera")
	camera.FieldOfView, camera.CameraType = 70, roblox.Enum.CameraType.Custom
	camera.ViewportSize = roblox.Vector2.new(1280, 720)
	services.Workspace.CurrentCamera = camera
	s.camera = camera
	local haze = add(services.Lighting, "Atmosphere", "Haze")
	haze.Density, haze.Haze = 0.32, 2.2
	local sky = roblox.Color3.fromRGB(150, 172, 214)
	services.Lighting.Ambient, services.Lighting.OutdoorAmbient = sky, sky

	world.stubs["src/client/Moments"] = { start = function() end, Happened = { Connect = function() end }, isLow = function() end }
	world.stubs["src/client/Defeat"] = { start = function() end, EYE_AT = 1, CUT_AT = 4, BACK_AT = 6 }
	world.stubs["src/client/PhaseHud"] = { follow = function() end }
	world.stubs["src/shared/Config"] = { ClimbSeconds = 30 }
	world.stubs["src/client/SceneSounds"] = {
		shot = function(_, index)
			table.insert(s.shots, index)
		end,
		stop = function()
			s.stops += 1
		end,
	}
	local room = add(services.Workspace, "Model", "CommandRoom")
	for _, name in { "MapWall", "TableScreen" } do
		add(room, "Part", name)
	end
	s.pad = CF(0, 8, 340) * roblox.CFrame.Angles(0, math.pi, 0)
	local rocket = add(services.Workspace, "Model", "Rocket")
	for _, name in { "ShipRoot", "PadDust", "BoosterExhaust", "ShipExhaust", "ShipDoor", "ExitButton", "CabinLamp", "EngineGlow" } do
		s[name] = add(rocket, "Part", name)
		s[name].CFrame = s.pad
	end
	s.ShipRoot.CFrame, s.PadDust.CFrame = s.pad * CF(0, 158.5, 0), s.pad * CF(0, -7, 0)
	add(s.CabinLamp, "PointLight", "PointLight").Brightness = 1.4
	s.EngineGlow.LocalTransparencyModifier, s.ExitButton.LocalTransparencyModifier = 0, 0
	services.Lighting.ExposureCompensation = 0.55
	s.ShipDoor.Transparency = 1
	s.dust = add(s.PadDust, "ParticleEmitter", "ParticleEmitter")
	s.dust.Enabled = false
	s.booster = add(s.BoosterExhaust, "PointLight", "PointLight")
	s.ship = add(s.ShipExhaust, "PointLight", "PointLight")
	s.booster.Enabled, s.ship.Enabled = false, false
	s.seat = add(rocket, "Part", "CrewSeat")

	local round = world.new("Folder", "Round")
	s.round = round
	for name, value in { State = "Quiet", Scene = "", Phase = 0, TakeoverStage = 0, Report = "", TrapData = "", TrapChoice = "", EndsAt = 0 } do
		round:SetAttribute(name, value)
	end
	for _, name in { "SkipScene", "ReadPiece", "TeamMessage", "RequestTrap" } do
		add(round, "RemoteEvent", name)
	end
	s.Cinema = world.load("src/client/Cinema")
	local Story = world.load("src/client/StoryScreens")
	local Scenes = world.load("src/client/Scenes")
	world.load("src/client/Scenes/Launch") -- reading a file cannot wait until it plays
	if options.isBroken then
		s.PadDust:Destroy()
	end
	function s.start()
		Story.start(room, round)
		s.Cinema.start(room, round)
		Scenes.start(room, round)
		s.effects = #services.Lighting:GetChildren()
	end

	-- The server's side of it, at `t` seconds from liftoff.
	function s.open(left)
		s.liftoff = world.clock + left
		round:SetAttribute("EndsAt", s.liftoff)
		round:SetAttribute("State", "Launch")
	end
	function s.fly(t)
		if t >= -2.9 and t < 4 then
			if not s.isDusty then
				s.isDusty = true
				s.dust.Enabled, s.ShipDoor.Transparency = true, 0
			end
		elseif s.isDusty then
			s.isDusty = false
			s.dust.Enabled = false
		end
		if t > 0 and not options.isStuck then
			s.ShipRoot.CFrame = s.pad * CF(0, 158.5 + 480 * math.min(t / 18, 1) ^ 2, 0)
			s.booster.Enabled, s.ship.Enabled = t < 18.1, t >= 18.1 and t < 30
			if not options.isAlone and not s.isMoved then
				s.isMoved = true
				round:SetAttribute("EndsAt", world.clock + 30)
			end
		end
		if t >= 30.3 and not options.isAlone and not options.isStuck then
			round:SetAttribute("State", "Satellite")
		end
	end
	-- Runs on to `t` seconds from liftoff.
	function s.to(t)
		while world.clock < s.liftoff + t - 1e-6 do
			world.run(0.05, 0.05)
			s.fly(world.clock - s.liftoff)
		end
	end
	function s.sit(isDown)
		s.human.SeatPart = if isDown then s.seat else nil
	end
	function s.move(x, y, z)
		s.root.Position = V(x, y, z)
	end
	function s.press()
		services.UserInputService.InputBegan:Fire({ UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode.W })
	end
	function s.list()
		return table.concat(s.shots, " ")
	end
	function s.isFree()
		for _, item in services.Workspace:GetChildren() do
			if string.sub(item.Name, 1, 5) == "Scene" then
				return false
			end
		end
		return camera.CameraType == roblox.Enum.CameraType.Custom
			and services.ProximityPromptService.Enabled
			and not me:GetAttribute("InScene")
			and not s.Cinema.isPlaying()
			and haze.Density == 0.32
			and haze.Haze == 2.2
			and services.Lighting.Ambient == sky
			and services.Lighting.OutdoorAmbient == sky
			and services.Lighting.ExposureCompensation == 0.55
			and s.CabinLamp.PointLight.Brightness == 1.4
			and s.EngineGlow.LocalTransparencyModifier == 0
			and s.ExitButton.LocalTransparencyModifier == 0
			and not me.PlayerGui.StoryScene.Enabled
			and #s.ShipRoot:GetChildren() == 0
			and #services.Lighting:GetChildren() == s.effects
	end
	if not options.isWaiting then
		s.start()
	end
	return s
end

return function(t)
	t.test("a rider sees all ten, each at its time, and has the controls in orbit", function()
		for _, count in { 1, 2, 8 } do
			local s = setup({ players = count })
			s.sit(true)
			s.open(20)
			s.to(-16.5)
			t.eq(s.list(), "")
			t.ok(s.isFree(), "not before its time")
			local when = {}
			for tick = -16 * 4, 30 * 4 do
				s.to(tick / 4 + 0.2)
				if #s.shots > #when then
					table.insert(when, tick / 4)
				end
				t.eq(s.me.PlayerGui.StoryScene.Frame.BackgroundTransparency, 1, `a picture at {tick / 4}`)
			end
			t.eq(table.concat(when, " "), "-16 -13 -10 -6 -3 -1 2 18 21 28")
			s.to(31.3)
			t.ok(s.isFree(), "free as the satellite part starts")
			t.eq(s.ShipDoor.Transparency, 0, "the real door is as the server has it")
			t.eq(s.dust.Enabled, false)
			s.to(40)
			t.eq(#s.shots, 10, "once")
		end
	end)

	t.test("in the cabin a rider's camera goes up with the ship, a watcher's stays down", function()
		for _, isRider in { true, false } do
			local s = setup()
			s.sit(isRider)
			s.open(20)
			s.to(10)
			local at = s.camera.CFrame.Position
			if isRider then
				t.ok((at - s.ShipRoot.Position).Magnitude < 8, "in the cabin")
			else
				t.ok(at.Y < 10 and at.Z < 200, "on the ground")
			end
			s.to(17.9)
			t.eq(s.shots[#s.shots], 7)
			s.to(18.4)
			t.eq(s.shots[#s.shots], 8, "on the real separation")
			t.ok(s.ship.Enabled)
			t.ok((s.camera.CFrame.Position - s.ShipRoot.Position).Magnitude < 90, "both see it go")
		end
	end)

	t.test("the fire waits for the engines", function()
		local s = setup()
		s.sit(true)
		s.open(20)
		s.to(-0.1)
		local lamps = {}
		for _, item in s.PadDust:GetDescendants() do
			if item.ClassName == "PointLight" and item.Range == 60 then
				table.insert(lamps, item)
				t.eq(item.Brightness, 0)
			end
		end
		t.eq(#lamps, 2)
		t.eq(s.dust.Enabled, false, "nothing in front of the engines")
		s.to(0.5)
		for _, lamp in lamps do
			t.ok(lamp.Brightness > 1)
		end
	end)

	t.test("who has not sat down keeps the controls until Ten", function()
		local s = setup()
		s.open(20)
		s.to(-10.3)
		t.eq(s.list(), "")
		s.to(-9.5)
		t.eq(s.list(), "3")
	end)

	t.test("nobody running for it loses the camera while they can still board", function()
		-- On foot, waiting at the tower, and in the car.
		for _, kind in { "run", "tower", "car" } do
			local s = setup()
			if kind == "car" then
				s.human.SeatPart = s.world.new("Part", "DriveSeat")
			end
			s.open(20)
			for tick = -19 * 4, -2.75 * 4 do
				s.to(tick / 4)
				if kind == "run" then
					s.move(0, 3, 10 + tick)
				else
					s.move(20, 3, 325)
				end
				t.ok(s.isFree(), `{kind} at {tick / 4}`)
			end
			s.to(1)
			t.eq(s.list(), if kind == "car" then "" else "5 6", kind)
		end
	end)

	t.test("whoever sits down late comes in at the shot that is on", function()
		local s = setup()
		s.move(0, 170, 340)
		s.open(20)
		s.to(-7)
		t.eq(s.list(), "")
		s.sit(true)
		s.to(-6.5)
		t.eq(s.list(), "3")
	end)

	t.test("out of the seat early gives the controls back, and the seat the film", function()
		local s = setup()
		s.move(0, 170, 340)
		s.sit(true)
		s.open(20)
		s.to(-12)
		s.sit(false)
		s.to(-11)
		t.ok(s.isFree())
		s.sit(true)
		s.to(-9)
		t.eq(s.list(), "1 2 2 3")
	end)

	t.test("one press skips it for good", function()
		for _, at in { -14, -8, -2, 1, 10, 19, 25, 29 } do
			local s = setup()
			s.sit(true)
			s.open(20)
			s.to(at)
			s.press()
			s.to(at + 1)
			t.ok(s.isFree(), `skipped at {at}`)
			local seen = #s.shots
			s.to(math.max(at + 1.5, 28))
			t.eq(#s.shots, seen, "it stays away")
			t.eq(s.ShipDoor.Transparency, 0)
			t.eq(s.dust.Enabled, false)
		end
	end)

	t.test("a changed countdown starts it over", function()
		local s = setup()
		s.sit(true)
		s.open(20)
		s.to(-12)
		s.liftoff += 15
		s.round:SetAttribute("EndsAt", s.liftoff)
		s.to(-20)
		t.ok(s.isFree())
		s.to(3)
		t.eq(s.list(), "1 2 1 2 3 4 5 6 7")
		t.eq(s.stops, 1)
	end)

	t.test("called off, lost, or no fire: everything comes back", function()
		local s = setup()
		s.sit(true)
		s.open(20)
		s.to(-4)
		s.round:SetAttribute("State", "Quiet")
		s.world.run(1, 0.05)
		t.ok(s.isFree(), "called off")

		s = setup({ isStuck = true })
		s.sit(true)
		s.open(20)
		s.to(2.6)
		t.ok(s.isFree(), "it never lit")

		s = setup()
		s.sit(true)
		s.open(20)
		s.to(8)
		s.human.Died:Fire()
		s.to(9)
		t.ok(s.isFree(), "died on the way")

		s = setup({ isBroken = true })
		s.sit(true)
		s.open(20)
		s.to(-14)
		t.ok(s.isFree(), "a broken film is no film, not words on black")
	end)

	t.test("alone there is no orbit, so it ends after the booster", function()
		local s = setup({ isAlone = true })
		s.sit(true)
		s.open(20)
		s.to(24)
		t.eq(s.list(), "1 2 3 4 5 6 7 8")
		t.ok(s.isFree())
	end)

	t.test("a late player comes in at the right shot, before and after liftoff", function()
		for _, info in { { -2, "5 6" }, { 10, "7" }, { 22, "9" }, { 27, "" } } do
			local s = setup({ isWaiting = true })
			s.open(20)
			s.to(info[1])
			s.start()
			s.to(info[1] + 1.6)
			t.eq(s.list(), info[2], `at {info[1]}`)
		end
	end)

	t.test("reduced motion: one still place to a shot", function()
		for _, isRider in { true, false } do
			local s = setup({ isReduced = true })
			s.sit(isRider)
			s.open(20)
			s.to(2.5)
			local function place()
				local at = s.camera.CFrame
				return if isRider then s.ShipRoot.CFrame:ToObjectSpace(at).Position else at.Position
			end
			local before = place()
			s.to(16)
			t.ok((place() - before).Magnitude < 3)
		end
	end)
end
