--!strict
-- What a player sees and hears of the robots (server/Robots.luau): moving
-- limbs, the face line, footsteps and a warning when one comes near, and the
-- static when one takes hold. Also tells the server when the flashlight is on.
--
-- Robots past 120 studs are not animated.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ANIMATE_RANGE = 120
local WARN_RANGE = 40
local WARN_FORGET_RANGE = 50

-- Only sounds that ship with Roblox. An empty one is a hook still to fill.
local SOUNDS = {
	Warning = "rbxasset://sounds/volume_slider.ogg",
	Steps = "rbxasset://sounds/action_footsteps_plastic.mp3",
	Knock = "rbxasset://sounds/action_jump_land.mp3",
	Listen = "",
	Static = "",
}

local DIM = Color3.fromRGB(120, 150, 170)
local BRIGHT = Color3.fromRGB(235, 248, 255)
local OFF = Color3.fromRGB(30, 36, 42)

type Joint = { motor: Motor6D, base: CFrame }

type View = {
	model: Model,
	root: BasePart,
	face: BasePart,
	light: PointLight,
	joints: { [string]: Joint },
	sounds: { [string]: Sound },
	last: Vector3,
	speed: number,
	phase: number,
	headYaw: number,
	headPitch: number,
	tip: number,
	reach: number,
	idle: number, -- how much of the standing sway is showing
	clock: number, -- runs only while it sways
	warned: boolean,
	state: string,
}

local player = Players.LocalPlayer

local RobotsView = {}
local started = false

local function makeSound(parent: Instance, id: string, speed: number, volume: number, looped: boolean): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.PlaybackSpeed = speed
	sound.Volume = volume
	sound.Looped = looped
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 8
	sound.RollOffMaxDistance = 70
	sound.Parent = parent
	return sound
end

local function play(sound: Sound)
	if sound.SoundId ~= "" then
		sound:Play()
	end
end

local function watch(model: Model): View
	local root = model:WaitForChild("Root") :: BasePart
	local face = model:WaitForChild("Face") :: BasePart
	-- 20 moving joints. The rest of the body is welded to them.
	local joints: { [string]: Joint } = {}
	local count = 0
	while count < 20 do
		count = 0
		for _, item in model:GetDescendants() do
			if item:IsA("Motor6D") then
				joints[item.Name] = { motor = item, base = item.C0 }
				count += 1
			end
		end
		if count < 20 then
			task.wait(0.2)
		end
	end
	return {
		model = model,
		root = root,
		face = face,
		light = face:WaitForChild("PointLight") :: PointLight,
		joints = joints,
		sounds = {
			Warning = makeSound(root, SOUNDS.Warning, 0.3, 1.5, false),
			Steps = makeSound(root, SOUNDS.Steps, 0.55, 0.9, true),
			Knock = makeSound(root, SOUNDS.Knock, 0.45, 2, false),
			Listen = makeSound(root, SOUNDS.Listen, 1, 1, false),
		},
		last = root.Position,
		speed = 0,
		phase = 0,
		headYaw = 0,
		headPitch = 0,
		tip = 0,
		reach = 0,
		idle = 0,
		clock = math.random() * 20,
		warned = false,
		state = "Parked",
	}
end

local function turn(view: View, name: string, rotation: CFrame)
	local joint = view.joints[name]
	if joint then
		joint.motor.C0 = joint.base * rotation
	end
end

local function toward(value: number, goal: number, rate: number, dt: number): number
	return value + (goal - value) * (1 - math.exp(-rate * dt))
end

local function animate(view: View, camera: Vector3, dt: number)
	local state = view.model:GetAttribute("State") :: string
	local position = view.root.Position
	if state == "Parked" then
		view.state = state
		view.warned = false
		view.last = position
		if view.sounds.Steps.IsPlaying then
			view.sounds.Steps:Stop()
		end
		return
	end

	local distance = (position - camera).Magnitude
	if not view.warned and distance < WARN_RANGE then
		view.warned = true
		play(view.sounds.Warning)
	elseif distance > WARN_FORGET_RANGE then
		view.warned = false
	end
	if state ~= view.state then
		if state == "Down" then
			play(view.sounds.Knock)
		elseif state == "Listen" then
			play(view.sounds.Listen)
		elseif state == "Alert" and distance < WARN_RANGE then
			play(view.sounds.Warning)
		end
		view.state = state
	end

	local moved = Vector3.new(position.X - view.last.X, 0, position.Z - view.last.Z).Magnitude
	view.last = position
	view.speed = toward(view.speed, if moved < 4 then moved / math.max(dt, 1 / 240) else 0, 10, dt)
	local walking = view.speed > 0.6 and state ~= "Down"
	local steps = view.sounds.Steps
	if walking and not steps.IsPlaying then
		play(steps)
	elseif not walking and steps.IsPlaying then
		steps:Stop()
	end

	-- The face line brightens when something has drawn it.
	local drawn = state == "Alert" or state == "Follow" or state == "Holding"
	local color = if state == "Down" then OFF elseif drawn then BRIGHT else DIM
	view.face.Color = view.face.Color:Lerp(color, 1 - math.exp(-5 * dt))
	view.light.Color = view.face.Color
	view.light.Brightness = toward(view.light.Brightness, if state == "Down" then 0 elseif drawn then 1.4 else 0.6, 5, dt)

	if distance > ANIMATE_RANGE then
		return
	end

	-- Waiting or listening, it shifts its weight like a person. When it is
	-- Still or knocked down, nothing moves at all.
	local swaying = not walking and state ~= "Still" and state ~= "Down"
	view.idle = toward(view.idle, if swaying then 1 else 0, if swaying then 2 else 8, dt)
	if view.idle < 0.01 then
		view.idle = 0
	else
		view.clock += dt
	end
	local shift = math.sin(view.clock * 0.9) * 0.03 * view.idle

	-- Legs and arms.
	if walking then
		view.phase = (view.phase + dt * view.speed * 1.05) % (math.pi * 2)
	end
	local amount = if walking then math.min(view.speed / 7, 1) else 0
	view.reach = toward(view.reach, if state == "Holding" then 1 else 0, 4, dt)
	for side, offset in { Left = 0, Right = math.pi } do
		local swing = math.sin(view.phase + offset) * amount
		local knee = math.max(math.cos(view.phase + offset), 0) * amount
		-- The legs lean against the hips, so the feet stay put.
		turn(view, side .. "Leg", CFrame.Angles(swing * 0.5, 0, -shift))
		turn(view, side .. "Knee", CFrame.Angles(-knee * 0.8, 0, 0))
		turn(view, side .. "Ankle", CFrame.Angles(-swing * 0.5 + knee * 0.8, 0, 0))
		turn(view, side .. "Arm", CFrame.Angles(-swing * 0.25 * (1 - view.reach) + view.reach * 1.2, 0, 0))
		turn(view, side .. "Elbow", CFrame.Angles(view.reach * 0.4 + amount * 0.1, 0, 0))
	end

	-- The head turns to what drew it, even right round behind.
	local yaw, pitch = 0, 0
	turn(view, "Spine", CFrame.Angles(0, 0, -shift * 0.6))

	local target = view.model:GetAttribute("Look")
	if typeof(target) == "Vector3" and state ~= "Down" then
		local at = view.root.CFrame:PointToObjectSpace(target) - Vector3.new(0, 5.5, 0)
		yaw = math.clamp(math.atan2(-at.X, -at.Z), -2.5, 2.5)
		pitch = math.clamp(math.atan2(at.Y, math.max(Vector2.new(at.X, at.Z).Magnitude, 0.1)), -0.7, 1.2)
	else
		-- Nothing to look at: a slow look about.
		yaw = math.sin(view.clock * 0.45) * 0.3 * view.idle
		pitch = math.sin(view.clock * 0.3) * 0.06 * view.idle
	end
	view.headYaw = toward(view.headYaw, yaw, 7, dt)
	view.headPitch = toward(view.headPitch, pitch, 7, dt)
	turn(view, "Neck", CFrame.fromEulerAnglesYXZ(view.headPitch, view.headYaw, 0))

	-- Knocked down: the whole body tips back about the feet.
	view.tip = toward(view.tip, if state == "Down" then 1 else 0, if state == "Down" then 9 else 2, dt)
	local hips = view.joints.Hips
	if hips then
		-- The pivot is half a stud under the root's middle, at the floor.
		local foot = CFrame.new(0, -0.5 + view.tip * 0.35, 0)
		local rise = CFrame.new(0, hips.base.Position.Y + 0.5, 0)
		hips.motor.C0 = foot * CFrame.Angles(view.tip * math.pi / 2, 0, 0) * rise * CFrame.Angles(0, 0, shift)
	end
end

local function buildStatic()
	local screen = Instance.new("ScreenGui")
	screen.Name = "RobotStatic"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.None
	screen.DisplayOrder = 30
	screen.Enabled = false

	local shade = Instance.new("Frame")
	shade.Size = UDim2.fromScale(1, 1)
	shade.BorderSizePixel = 0
	shade.BackgroundColor3 = Color3.fromRGB(28, 32, 38)
	shade.Parent = screen

	local random = Random.new()
	local lines: { Frame } = {}
	for index = 1, 60 do
		local line = Instance.new("Frame")
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Color3.fromRGB(150, 158, 168)
		line.Parent = screen
		lines[index] = line
	end
	local function scatter()
		for _, line in lines do
			line.Position = UDim2.fromScale(random:NextNumber(-0.2, 0.9), random:NextNumber())
			line.Size = UDim2.new(random:NextNumber(0.1, 0.6), 0, 0, random:NextInteger(1, 4))
		end
	end
	scatter()
	screen.Parent = player:WaitForChild("PlayerGui")

	local noise = makeSound(screen, SOUNDS.Static, 1, 0.6, false)
	local strength = 0
	local takenUntil = 0
	local nextScatter = 0

	player:GetAttributeChangedSignal("RobotTaken"):Connect(function()
		takenUntil = os.clock() + 1.6
		play(noise)
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		local now = os.clock()
		local reduced = GuiService.ReducedMotionEnabled
		-- Held, the view is dimmed enough to still see who comes to help.
		local goal = if now < takenUntil then 1 elseif player:GetAttribute("RobotHeld") then 0.45 else 0
		if goal == 0 and strength < 0.01 then
			strength = 0
			screen.Enabled = false
			return
		end
		strength = toward(strength, goal, 4, dt)
		screen.Enabled = true
		shade.BackgroundTransparency = 1 - strength * 0.95
		for _, line in lines do
			line.Visible = not reduced
			line.BackgroundTransparency = 1 - strength * 0.35
		end
		-- Slow and faint: no flashing.
		if not reduced and now >= nextScatter then
			nextScatter = now + 0.18
			scatter()
		end
	end)
end

-- The flashlight is made by View, inside the camera. Report it as it changes.
local function reportFlashlight()
	local shared = ReplicatedStorage:WaitForChild("RobotsShared")
	local remote = shared:WaitForChild("Flashlight") :: RemoteEvent
	local sent = false
	while true do
		local camera = Workspace.CurrentCamera
		local lamp = camera and camera:FindFirstChild("Flashlight")
		local beam = lamp and lamp:FindFirstChildOfClass("SpotLight")
		local on = beam ~= nil and beam.Enabled
		if on ~= sent then
			sent = on
			remote:FireServer(on)
		end
		task.wait(0.25)
	end
end

function RobotsView.start()
	if started then
		return
	end
	started = true
	buildStatic()
	task.spawn(reportFlashlight)

	task.spawn(function()
		local folder = Workspace:WaitForChild("Robots")
		local views: { View } = {}
		for index = 1, 3 do
			local model = folder:WaitForChild("Robot" .. index) :: Model
			table.insert(views, watch(model))
		end
		RunService.PreSimulation:Connect(function(dt: number)
			local camera = Workspace.CurrentCamera
			if not camera then
				return
			end
			local at = camera.CFrame.Position
			for _, view in views do
				animate(view, at, math.min(dt, 1 / 15))
			end
		end)
	end)
end

return RobotsView
