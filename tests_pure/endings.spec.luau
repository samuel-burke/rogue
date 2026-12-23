--!nocheck
-- The five endings (src/client/Scenes/Endings.luau), with the lines the server
-- really sends: no shot breaks, for one player and for eight, and after the end,
-- a skip, a death or a new state everything is as it was. What they look like
-- has to be seen in Studio.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local CFrame, Vector3, Color3 = roblox.CFrame, roblox.Vector3, roblox.Color3

local FACTS = {
	ShutDown = {},
	Overrun = { coreCut = false },
	LetYouWin = { knowsTruth = false },
	Trapped = { drive = "Trapped", driveAt = "WATER", holder = "P2" },
	Blackout = { stage = 6 },
}
local SHOTS = { ShutDown = 6, Overrun = 6, LetYouWin = 5, Trapped = 4, Blackout = 5 }

-- A story is drawn at random, and draws again until it fits.
local seed = 7
local RANDOM = {
	NextNumber = function()
		seed = seed * 48271 % 2147483647
		return seed / 2147483647
	end,
}
function RANDOM:NextInteger(low, high)
	return low + math.floor(self:NextNumber() * (high - low + 1))
end
function RANDOM:Shuffle(list)
	for index = #list, 2, -1 do
		local other = self:NextInteger(1, index)
		list[index], list[other] = list[other], list[index]
	end
end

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

local function setup(name, players, isReduced)
	local world = Pretend.new(".")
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
	local Cinema = world.load("src/client/Cinema")
	local StoryScreens = world.load("src/client/StoryScreens")
	local Scenes = world.load("src/client/Scenes")
	-- The player turns a shot that breaks into words on black. Here it counts.
	local function watched(what, fn)
		return function(...)
			local result = table.pack(pcall(fn, ...))
			if not result[1] then
				table.insert(problems, `{what}: {result[2]}`)
				error(result[2], 0)
			end
			return table.unpack(result, 2, result.n)
		end
	end
	local film = world.load("src/client/Scenes/Endings")[name]
	film.prepare = watched("prepare", film.prepare)
	for index, shot in film.shots do
		local start = watched(`shot {index}`, shot.start)
		shot.start = function(...)
			local update = start(...)
			return if update then watched(`shot {index} moving`, update) else nil
		end
		if type(shot.camera) == "function" then
			shot.camera = watched(`camera {index}`, shot.camera)
		end
	end
	StoryScreens.start(room, round)
	Cinema.start(room, round)
	Scenes.start(room, round)
	s.isPlaying = Cinema.isPlaying
	s.before = s.look()

	local facts = { drive = "Unused", coreCut = true, copyDestroyed = true, stage = 3, wins = 3, losses = 1, falseOrders = 0, loreFound = 8, knowsTruth = true }
	for key, value in FACTS[name] do
		facts[key] = value
	end
	local ending = world.load("src/server/Story").new(RANDOM).ending(facts)
	s.id = ending.id
	s.steps = world.load("src/shared/ScenePlan").of(name, ending.lines)
	local last = s.steps[#s.steps]
	s.length = last.at + last.seconds
	round:SetAttribute("Scene", services.HttpService:JSONEncode({ number = 1, kind = "Ending", lines = ending.lines, startsAt = world.clock }))
	function s.run(seconds)
		world.run(seconds, 0.1)
	end
	function s.black()
		return me.PlayerGui.StoryScene.Frame.BackgroundTransparency
	end
	return s
end

return function(t)
	for name, shots in SHOTS do
		for _, players in { 1, 8 } do
			t.test(`{name} plays to its end for {players}, and then all of it is gone`, function()
				local s = setup(name, players)
				t.eq(s.id, name)
				t.eq(#s.steps, shots, "every shot is in the plan")
				s.run(0.3)
				t.eq(table.concat(s.problems, "\n"), "")
				t.ok(s.isPlaying(), "the camera is taken")
				for _, step in s.steps do
					s.run(step.seconds)
					t.eq(table.concat(s.problems, "\n"), "", `shot {step.shot}`)
				end
				s.run(1.5)
				t.eq(s.look(), s.before)
				t.ok(not s.isPlaying())
			end)
		end

		t.test(`{name} is all there with reduced motion, and the camera only cuts`, function()
			local s = setup(name, 2, true)
			s.run(0.3)
			local places, count = {}, 0
			for _ = 1, math.floor(s.length * 4) - 2 do
				if not places[tostring(s.camera.CFrame)] then
					places[tostring(s.camera.CFrame)] = true
					count += 1
				end
				s.run(0.25)
			end
			t.eq(table.concat(s.problems, "\n"), "")
			t.eq(count, shots, "one place to a shot")
		end)

		t.test(`{name} gives everything back on a skip, a new state and a death, in any shot`, function()
			local reference = setup(name, 1)
			for index, step in reference.steps do
				-- Each shot is left in one of the three ways.
				local how = ({ "Skip", "State", "Death" })[(index + #name) % 3 + 1]
				local s = setup(name, 2)
				s.run(step.at + math.min(step.seconds / 2, 3) + 0.5)
				if how == "Skip" then
					s.world.services.UserInputService.InputBegan:Fire({ UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode.W })
				elseif how == "State" then
					s.round:SetAttribute("State", "Assault")
				else
					s.me.Character.Humanoid.Died:Fire()
				end
				s.run(1)
				t.eq(s.problems[1], nil)
				t.eq(s.look(), s.before, `{how} in shot {step.shot}`)
			end
		end)
	end
end
