--!nocheck
-- A pretend base with a dressed crew in it, for the tests of the long scenes: the
-- opening's player (src/client/Scenes), the camera and the words, all real.
--
--   local s = Theatre.new(players, isReduced)
--   s.watch(film)     counts in s.problems what the player would turn into words
--   s.start()         then set round attributes, and s.run(seconds)
--   s.look()          everything that must come back after a scene, as text

local roblox = require("@lune/roblox")
local Pretend = require("./roblox")
local CFrame, Vector3, Color3 = roblox.CFrame, roblox.Vector3, roblox.Color3

-- Part, what it hangs on, the joint's name, and where the joint is in each.
local BODY = {
	{ "LowerTorso" }, { "UpperTorso", "LowerTorso", "Waist", 0.2, -0.8 }, { "Head", "UpperTorso", "Neck", 0.8, -0.6 },
}
for side, sign in { Left = -1, Right = 1 } do
	for _, info in {
		{ "UpperArm", "UpperTorso", "Shoulder", 0.56, 0.4 }, { "LowerArm", "UpperArm", "Elbow", -0.33, 0.26 }, { "Hand", "LowerArm", "Wrist", -0.5, 0.12 },
		{ "UpperLeg", "LowerTorso", "Hip", -0.2, 0.42 }, { "LowerLeg", "UpperLeg", "Knee", -0.4, 0.38 }, { "Foot", "LowerLeg", "Ankle", -0.55, 0.1 },
	} do
		local on = info[2]
		local isLimb = on ~= "UpperTorso" and on ~= "LowerTorso"
		table.insert(BODY, { side .. info[1], if isLimb then side .. on else on, side .. info[3], info[4], info[5], if isLimb then 0 else sign })
	end
end

-- What the pretend instances cannot do yet, for the ones that get copied.
local function make(world, class, name)
	local item = world.new(class, name)
	item.GetTags = function()
		return {}
	end
	item.RemoveTag = function() end
	item.Clone = function(self)
		local own = rawget(self, "_")
		local copy = make(world, self.ClassName, self.Name)
		for key, value in own.props do
			copy[key] = value
		end
		for key, value in own.attrs do
			copy:SetAttribute(key, value)
		end
		for _, child in own.children do
			child:Clone().Parent = copy
		end
		return copy
	end
	return item
end

local function dress(world, player, slot)
	player.DisplayName = player.Name
	local character = player.Character
	character.HumanoidRootPart.Transparency = 1
	character.PivotTo = function() end
	character.Humanoid.Died = world.new("Signal").Activated
	local gear = make(world, "Model", "CrewGear")
	for _, info in BODY do
		local part = make(world, "Part", info[1])
		part.Size, part.CFrame, part.Transparency = Vector3.new(0.9, 0.9, 0.9), CFrame.new(slot * 3, 3, 0), 1
		part.Parent = character
		local worn = make(world, "MeshPart", info[1] .. "_Jacket")
		worn.Size, worn.CFrame, worn.Transparency = part.Size, part.CFrame, 0
		worn.LocalTransparencyModifier = 0
		local weld = make(world, "Weld", "Weld")
		weld.Part0, weld.C0, weld.C1 = part, CFrame.new(), CFrame.new()
		weld.Parent = worn
		worn.Parent = gear
	end
	for _, info in BODY do
		if info[2] then
			for part, y in { [info[1]] = info[5], [info[2]] = info[4] } do
				local spot = make(world, "Attachment", info[3] .. "RigAttachment")
				spot.CFrame = CFrame.new(if part == info[2] then (info[6] or 0) * 0.8 else 0, y, 0)
				spot.Parent = character[part]
			end
		end
	end
	gear.Parent = character
end

local Theatre = {}

function Theatre.new(players, isReduced)
	local world = Pretend.new(".")
	world.useMachine()
	-- The hall as it was, whatever the switch says.
	local config = table.clone(world.load("src/shared/Config"))
	config.BiggerBase = false
	world.stubs["src/shared/Config"] = config
	local services = world.services
	services.GuiService.ReducedMotionEnabled = isReduced == true
	for _, service in { "Lighting", "ProximityPromptService" } do
		services[service] = world.new(service, service)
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
	services.Workspace.BulkMoveTo = function(_, parts, places)
		assert(#parts == #places, "a place for each part")
		for index, part in parts do
			part.CFrame = places[index]
		end
	end
	for slot = 1, players do
		dress(world, world.addPlayer(`P{slot}`, slot), slot)
	end
	local me = world.players[1]
	world.localPlayer = me
	services.Players.LocalPlayer = me
	local camera = world.new("Camera", "Camera")
	camera.FieldOfView, camera.CameraType = 70, roblox.Enum.CameraType.Custom
	camera.ViewportSize = roblox.Vector2.new(1280, 720)
	services.Workspace.CurrentCamera = camera

	local quiet = { Connect = function() end }
	world.stubs["src/client/Moments"] = { start = function() end, Happened = quiet, isLow = function() end }
	world.stubs["src/client/Defeat"] = { start = function() end, EYE_AT = 1, CUT_AT = 4, BACK_AT = 6 }
	world.stubs["src/client/PhaseHud"] = { follow = function() end }
	world.stubs["src/client/SceneSounds"] = { shot = function() end, stop = function() end }

	local function add(parent, class, called)
		local item = make(world, class, called)
		if class == "Part" then
			item.CFrame, item.Size, item.Transparency = CFrame.new(0, 40, 0), Vector3.new(1, 1, 1), 0
			item.Material, item.Color = roblox.Enum.Material.SmoothPlastic, Color3.new(1, 1, 1)
		end
		item.Parent = parent
		return item
	end
	local lighting = services.Lighting
	lighting.Ambient, lighting.OutdoorAmbient = Color3.new(0.1, 0.1, 0.1), Color3.new(0.2, 0.2, 0.2)
	lighting.ColorShift_Top = Color3.new()
	lighting.ClockTime, lighting.Brightness, lighting.ExposureCompensation = 2.2, 4, -0.25
	local haze = add(lighting, "Atmosphere", "Haze")
	haze.Density, haze.Haze, haze.Color, haze.Decay = 0.32, 2.2, Color3.new(), Color3.new()
	local grade = add(lighting, "ColorCorrectionEffect", "Grade")
	grade.TintColor, grade.Contrast, grade.Brightness, grade.Saturation = Color3.new(1, 1, 1), 0.12, 0, 0

	local room = add(services.Workspace, "Model", "CommandRoom")
	local wall = add(room, "Part", "MapWall")
	add(room, "Part", "TableScreen")
	add(add(room, "Folder", "Decor"), "Part", "DecorTower")
	local desk = add(add(room, "Folder", "Stations"), "Model", "SILOS")
	for _, screen in { "LeftScreen", "LogScreen", "RightScreen", "Sign" } do
		add(desk, "Part", screen)
	end
	add(add(room, "Model", "ServerRoom"), "Part", "CoreScreen")
	local strip = add(room, "Part", "Strip")
	strip.Material, strip.LocalTransparencyModifier = roblox.Enum.Material.Neon, 0
	local rocket = add(services.Workspace, "Model", "Rocket")
	add(rocket, "Part", "ShipRoot")
	add(add(rocket, "Part", "BoosterExhaust"), "PointLight", "PointLight")
	local car = add(services.Workspace, "Model", "Car")
	car.PrimaryPart = add(car, "Part", "Chassis")
	car.PrimaryPart.Transparency = 1
	add(car, "Part", "Body")
	local door = add(car, "Part", "DoorL_Body")
	door:SetAttribute("Hinge", Vector3.new(-3, 1, -3))
	door:SetAttribute("Axis", Vector3.new(-0.8, -0.5, 0))
	door:SetAttribute("Angle", 1.2)
	local headlight = add(car, "Part", "Headlight")
	headlight.Transparency = 1
	add(headlight, "SpotLight", "SpotLight")
	local map = add(me.PlayerGui, "SurfaceGui", "MapWallGui")
	map.Adornee = wall
	local land = add(map, "Frame", "Land")
	land.Position, land.BackgroundColor3 = roblox.UDim2.fromOffset(700, 100), Color3.fromRGB(8, 43, 61)

	local round = world.new("Folder", "Round")
	for key, value in { State = "Quiet", Scene = "", Phase = 0, TakeoverStage = 0, Report = "", TrapData = "", TrapChoice = "" } do
		round:SetAttribute(key, value)
	end
	for _, remote in { "SkipScene", "ReadPiece", "TeamMessage", "RequestTrap" } do
		add(round, "RemoteEvent", remote)
	end

	local s = { world = world, camera = camera, me = me, round = round }
	-- Everything that must come back, as text.
	local worn = me.Character.CrewGear.Head_Jacket
	function s.look()
		local list = {}
		for _, place in { services.Workspace, me.PlayerGui, lighting } do
			for _, item in place:GetChildren() do
				if not table.find({ "StoryScene", "Cinema", "CinemaBlack", "CinemaColor", "CinemaBlur" }, item.Name) then
					table.insert(list, item.Name)
				end
			end
		end
		for item, keys in {
			[lighting] = { "Ambient", "OutdoorAmbient", "ClockTime", "Brightness", "ExposureCompensation", "ColorShift_Top" },
			[haze] = { "Density", "Haze", "Color", "Decay" },
			[grade] = { "TintColor", "Contrast", "Brightness", "Saturation" },
			[strip] = { "LocalTransparencyModifier" },
			[worn] = { "LocalTransparencyModifier" },
			[land] = { "BackgroundColor3" },
			[camera] = { "CameraType", "FieldOfView" },
		} do
			for _, key in keys do
				table.insert(list, `{item.Name}.{key}={item[key]}`)
			end
		end
		table.sort(list)
		return table.concat(list, "\n")
	end

	local problems = {}
	s.problems = problems
	s.room, s.Cinema = room, world.load("src/client/Cinema")
	local StoryScreens = world.load("src/client/StoryScreens")
	local Scenes = world.load("src/client/Scenes")
	-- The player turns a shot that breaks into words on black. Here it counts.
	function s.watched(what, fn)
		return function(...)
			local result = table.pack(pcall(fn, ...))
			if not result[1] then
				table.insert(problems, `{what}: {result[2]}`)
				error(result[2], 0)
			end
			return table.unpack(result, 2, result.n)
		end
	end
	function s.watch(film)
		film.prepare = s.watched("prepare", film.prepare)
		for index, shot in film.shots do
			s.watchShot(index, shot)
		end
	end
	function s.watchShot(index, shot)
		local start = s.watched(`shot {index}`, shot.start)
		shot.start = function(...)
			local update = start(...)
			return if update then s.watched(`shot {index} moving`, update) else nil
		end
		if type(shot.camera) == "function" then
			shot.camera = s.watched(`camera {index}`, shot.camera)
		end
	end
	function s.start()
		StoryScreens.start(room, round)
		s.Cinema.start(room, round)
		Scenes.start(room, round)
		s.isPlaying = s.Cinema.isPlaying
		s.before = s.look()
	end
	function s.run(seconds)
		world.run(seconds, 0.1)
	end
	function s.black()
		return me.PlayerGui.StoryScene.Frame.BackgroundTransparency
	end
	return s
end

return Theatre
