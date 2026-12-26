--!strict
-- Driving the army truck (server/Truck.luau) and the town's vehicles (server/TownCars.luau), and what everyone sees and hears
-- of it: doors, wheels, dust and engine. The driver's client runs the physics
-- (shared/TruckRide.luau). Anyone else aboard only gets the "Get out" control.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.ScreenKit)
local Underwheel = require(script.Parent.Underwheel)
local Regions = require(script.Parent.PackRegions)
local SoundSwap = require(script.Parent.SoundSwap)
local Breaking = require(script.Parent.Breaking)
local CarCamera = require(script.Parent.CarCamera)
local CarRide = require(ReplicatedStorage.Shared.CarRide)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local Leap = require(ReplicatedStorage.Shared.Leap)
local TruckRide = require(ReplicatedStorage.Shared.TruckRide)

local TAGS = { "ArmyTruck", "TownCar" }
local GO, BACK, BRAKE = 1, 2, 4
local BOARD_SPEED = 6

local CAMERA_DISTANCE = 27 -- it is a long truck
local CAMERA_AFTER = 1.2 -- View.luau has settled on the car's distance by then

local DOORS = { "DoorL", "DoorR", "Tailgate", "RearL", "RearR", "BackL", "BackR" }
local DOOR_SECONDS = 0.45
local MAX_STEER = math.rad(28)
local MAX_SPIN = 0.24 -- radians a frame; more and the tread seems to turn back
local SEE_FAR = 350

local ENGINE_VOLUME = 0.55
local HUM_VOLUME = 0.3
local LOAD_AFTER = 13 -- WorldSounds.luau has asked for its files by then
local LOAD_AGAIN = 10
local CAMERA_SIZE = { Truck = 1.45, Interceptor = 1, Scout = 1.12, Carrier = 1.2, Warden = 1.1 }
-- What each sounds like. `real` is the recording, `whine` an electric motor; the other two
-- are pieces of our own. How loud, how fast at rest, and how much faster at its top speed.
-- The truck's stand-ins are only for as long as its recording is not there.
type Tone = { volume: number, rest: number, climb: number }
local TONES: { [string]: { [string]: Tone } } = {
	Interceptor = { whine = { volume = 0.42, rest = 0.42, climb = 0.75 }, hum = { volume = 0.2, rest = 0.6, climb = 0.9 } },
	Scout = { real = { volume = 0.5, rest = 1.15, climb = 0.5 }, hum = { volume = 0.12, rest = 1, climb = 1.2 } },
	Carrier = { real = { volume = 0.6, rest = 0.74, climb = 0.22 }, chug = { volume = 0.3, rest = 0.6, climb = 0.6 } },
	Warden = { real = { volume = 0.54, rest = 0.94, climb = 0.62 }, whine = { volume = 0.1, rest = 0.6, climb = 0.7 } },
}
local GROUP = "Rogue" -- the listener on the camera is made by Sounds

local PANEL = Color3.fromRGB(12, 14, 18)
local TEXT = Color3.fromRGB(215, 235, 255)

local HELP = { keyboard = "WASD drive", gamepad = "RT/LT drive" }
local HELP_SECONDS = 10

local player = Players.LocalPlayer

local TruckControls = {}

---------------------------------------------------------------- controls

type Gui = {
	screen: ScreenGui,
	help: TextLabel,
	touch: Frame,
	exit: TextButton,
	buttons: { [string]: TextButton },
}

local function makeButton(parent: Instance, text: string, position: UDim2, size: UDim2): TextButton
	local button = Instance.new("TextButton")
	button.Name = text
	button.Text = text
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = position
	button.Size = size
	button.BackgroundColor3 = PANEL
	button.BackgroundTransparency = 0.45
	button.TextColor3 = TEXT
	button.TextSize = 14
	button.FontFace = Kit.MEDIUM
	button.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 2)
	corner.Parent = button
	button.Parent = parent
	return button
end

-- The same places as the car's (CarControls.luau).
local function makeGui(): Gui
	local screen = Instance.new("ScreenGui")
	screen.Name = "TruckGui"
	screen.ResetOnSpawn = false
	screen.Enabled = false

	local help = Instance.new("TextLabel")
	help.AnchorPoint = Vector2.new(0.5, 1)
	help.Position = UDim2.new(0.5, 0, 1, -58)
	help.Size = UDim2.fromOffset(140, 26)
	help.BackgroundColor3 = PANEL
	help.BackgroundTransparency = 0.55
	help.TextColor3 = TEXT
	help.TextSize = 14
	help.FontFace = Kit.MEDIUM
	help.BorderSizePixel = 0
	help.Parent = screen

	local touch = Instance.new("Frame")
	touch.BackgroundTransparency = 1
	touch.Size = UDim2.fromScale(1, 1)
	touch.Parent = screen

	local square = UDim2.fromOffset(62, 62)
	local buttons: { [string]: TextButton } = {
		Left = makeButton(touch, "<", UDim2.new(0, 50, 1, -55), square),
		Right = makeButton(touch, ">", UDim2.new(0, 122, 1, -55), square),
		Gas = makeButton(touch, "Go", UDim2.new(1, -50, 1, -55), square),
		Brake = makeButton(touch, "Brake", UDim2.new(1, -122, 1, -55), square),
	}
	local exit = makeButton(screen, "GET OUT", UDim2.new(0.5, 0, 1, -30), UDim2.fromOffset(110, 44))
	exit:SetAttribute("Keyed", true) -- no need for the pointer (Pointer.luau)
	buttons.Exit = exit

	screen.Parent = player:WaitForChild("PlayerGui")
	return { screen = screen, help = help, touch = touch, exit = exit, buttons = buttons }
end

local function makeContext(name: string): InputContext
	local context = Instance.new("InputContext")
	context.Name = name
	context.Priority = 2000
	context.Sink = true
	context.Enabled = false
	context.Parent = ReplicatedStorage
	return context
end

local function makeAction(context: InputContext, gui: Gui, name: string, keys: { Enum.KeyCode }): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = Enum.InputActionType.Bool
	for _, key in keys do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	local touch = Instance.new("InputBinding")
	touch.UIButton = gui.buttons[name]
	touch.Parent = action
	action.Parent = context
	return action
end

local function makeStick(context: InputContext): InputAction
	local stick = Instance.new("InputAction")
	stick.Name = "Stick"
	stick.Type = Enum.InputActionType.Direction2D
	local binding = Instance.new("InputBinding")
	binding.KeyCode = Enum.KeyCode.Thumbstick1
	binding.Parent = stick
	stick.Parent = context
	return stick
end

---------------------------------------------------------------- the engine

type Sound = { player: AudioPlayer, volume: number }
-- `real` is a recording of a truck. The other two stand in until it is here.
type Engine = { real: Sound?, whine: Sound?, chug: Sound?, hum: Sound?, hiss: Sound?, skid: Sound? }

local folder: Folder? = nil
local startedAt = os.clock()

local REAL_ENGINE = 9112736299 -- a 1995 Peterbilt, 46 seconds: driving, speeding up, idle
local SKID = 9119186021 -- grinding, squeals and stones, as the roadster's
local WHINE = 9117726024 -- as the roadster's (WorldSounds.luau), slower or faster

-- With an `id` it is that whole file, else a piece of our own.
local function newSound(name: string, target: Instance, loops: boolean, id: number?): Sound
	local home = folder
	if not home then
		home = Instance.new("Folder")
		home.Name = "RogueTruckSounds"
		home.Parent = SoundService
		folder = home
	end
	local p = Instance.new("AudioPlayer")
	local asset = if id then SoundSwap.asset(id) else Regions.asset
	p.Name = name
	p.Volume = 0
	if not id then
		local region = Regions.sounds[name]
		p.PlaybackRegion = region
		p.LoopRegion = region
		p.TimePosition = region.Min
	end
	p.Looping = loops
	p.Parent = home
	local wire = Instance.new("Wire")
	wire.SourceInstance = p
	wire.TargetInstance = target
	wire.Parent = target
	-- Roblox refuses sounds that all load at once.
	task.delay(math.max(0, LOAD_AFTER - os.clock() + startedAt) + math.random() * 0.3, function()
		for _ = 1, 4 do
			if not p.Parent or p.IsReady then
				return
			end
			p.Asset = ""
			p.Asset = asset
			task.wait(LOAD_AGAIN)
		end
	end)
	return { player = p, volume = 0 }
end

local function newEngine(root: BasePart, kind: string): Engine
	local emitter = Instance.new("AudioEmitter")
	emitter.AudioInteractionGroup = GROUP
	emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
	emitter.DistanceAttenuationBounds = NumberRange.new(30, 300) -- the camera is well behind it
	emitter.Parent = root
	local tones = TONES[kind]
	if tones then
		return {
			real = if tones.real then newSound("Truck", emitter, true, REAL_ENGINE) else nil,
			whine = if tones.whine then newSound("CarWhine", emitter, true, WHINE) else nil,
			chug = if tones.chug then newSound("Rumble", emitter, true) else nil,
			hum = if tones.hum then newSound("Hum1", emitter, true) else nil,
			skid = newSound("Skid", emitter, true, SKID),
			hiss = if kind == "Carrier" then newSound("Hiss", emitter, false) else nil,
		}
	end
	return {
		skid = newSound("Skid", emitter, true, SKID),
		real = newSound("Truck", emitter, true, REAL_ENGINE),
		-- The rocket's rumble has a beat in it. Slowed down it is a diesel.
		chug = newSound("Rumble", emitter, true),
		hum = newSound("Hum1", emitter, true),
		hiss = newSound("Hiss", emitter, false),
	}
end

local function setLoop(sound: Sound, goal: number, speed: number, dt: number)
	local p = sound.player
	sound.volume += (goal - sound.volume) * math.min(dt * 5, 1)
	if goal == 0 and sound.volume < 0.01 then
		sound.volume = 0
		if p.IsPlaying then
			p:Stop()
		end
	elseif p.IsReady and not p.IsPlaying then
		p.TimePosition = p.PlaybackRegion.Min
		p:Play()
	end
	p.Volume = sound.volume
	p.PlaybackSpeed = speed
end

local function playOnce(sound: Sound, volume: number, speed: number)
	local p = sound.player
	if p.IsReady then
		p:Stop()
		p.TimePosition = p.PlaybackRegion.Min
		p.Volume = volume
		p.PlaybackSpeed = speed
		p:Play()
	end
end

---------------------------------------------------------------- how it looks

type Hinge = { joint: Weld, rest: CFrame, axis: Vector3, angle: number }
type Wheel = { joint: Weld, rest: CFrame, radius: number, steers: boolean, spin: number, most: number, out: number }
type Look = {
	root: BasePart,
	kind: string,
	shape: TruckRide.Shape,
	engine: Engine?, -- once somebody has driven it
	names: { string }, -- of its wheels
	hinges: { [string]: Hinge },
	wheels: { [string]: Wheel },
	open: { [string]: number }, -- how far, 0 to 1
	steer: number,
	pull: number,
	quick: number, -- speed, lagging behind
}

local looks: { [Model]: Look } = {}

local function newLook(model: Model, root: BasePart): Look
	local kind = (model:GetAttribute("Kind") or "Truck") :: string
	local names: { string } = {}
	for _, item in model:GetChildren() do
		if item:GetAttribute("Radius") then
			table.insert(names, item.Name)
		end
	end
	local look: Look = { root = root, kind = kind, shape = TruckRide.SHAPES[kind] or TruckRide.SHAPES.Truck, engine = nil, names = names, hinges = {}, wheels = {}, open = {}, steer = 0, pull = 0, quick = 0 }
	looks[model] = look
	model.Destroying:Once(function()
		for _, sound in (look.engine or {}) :: { [string]: Sound } do
			sound.player:Destroy()
		end
		looks[model] = nil
	end)
	return look
end

-- The joint that a door or a wheel turns on, once it has arrived. Each is read
-- only once: after that the joint is no longer at rest.
local function jointOf(model: Model, name: string): (BasePart?, Weld?)
	local part = model:FindFirstChild(name)
	local joint = part and part:FindFirstChild("Joint")
	if part and part:IsA("BasePart") and joint and joint:IsA("Weld") then
		return part, joint
	end
	return nil, nil
end

local function hingeOf(model: Model, look: Look, name: string): Hinge?
	local known = look.hinges[name]
	if known then
		return known
	end
	local part, joint = jointOf(model, name)
	local axis = part and part:GetAttribute("Axis")
	local angle = part and part:GetAttribute("Angle")
	if joint and typeof(axis) == "Vector3" and type(angle) == "number" then
		local hinge: Hinge = { joint = joint, rest = joint.C0, axis = axis, angle = angle }
		look.hinges[name] = hinge
		return hinge
	end
	return nil
end

local function wheelOf(model: Model, look: Look, name: string): Wheel?
	local known = look.wheels[name]
	if known then
		return known
	end
	local part, joint = jointOf(model, name)
	local radius = part and part:GetAttribute("Radius")
	if part and joint and type(radius) == "number" then
		local wheel: Wheel = {
			joint = joint,
			rest = joint.C0,
			radius = radius,
			steers = part:GetAttribute("Steers") == true,
			spin = 0,
			most = (part:GetAttribute("Most") or MAX_STEER) :: number,
			out = (part:GetAttribute("Out") or 0) :: number, -- how far it moves out on full lock
		}
		look.wheels[name] = wheel
		return wheel
	end
	return nil
end

-- The parts of a plain door (server/Truck.luau) are only there while it is open.
local function unveil(model: Model, name: string, isOpen: boolean)
	for _, item in model:GetDescendants() do
		local shown = item:GetAttribute("Shown")
		if item:IsA("BasePart") and type(shown) == "number" and item:GetAttribute("Door") == name then
			item.Transparency = if isOpen then shown else 1
		end
	end
end

local function moveDoors(model: Model, look: Look, dt: number)
	for _, name in DOORS do
		local goal = if model:GetAttribute(name) == true then 1 else 0
		local now = look.open[name] or 0
		if now == goal then
			continue
		end
		local step = dt / DOOR_SECONDS
		if now == 0 then
			unveil(model, name, true)
		end
		now = if goal > now then math.min(now + step, 1) else math.max(now - step, 0)
		look.open[name] = now
		if now == 0 then
			unveil(model, name, false)
		end
		local hinge = hingeOf(model, look, name)
		if hinge then
			local eased = now * now * (3 - 2 * now)
			hinge.joint.C0 = hinge.rest * CFrame.fromAxisAngle(hinge.axis, hinge.angle * eased)
		end
	end
end

local function turnWheels(model: Model, look: Look, forward: number, yawRate: number, dt: number)
	local goal = 0
	if math.abs(forward) > 1.5 then
		-- The angle that would drive this curve. Also right in reverse.
		goal = math.clamp(math.atan(look.shape.base * yawRate / forward), -MAX_STEER, MAX_STEER)
	end
	local steer = look.steer + (goal - look.steer) * (1 - math.exp(-8 * dt))
	if math.abs(steer - goal) < 0.001 then
		steer = goal
	end
	local steered = steer ~= look.steer
	look.steer = steer
	for _, name in look.names do
		local wheel = wheelOf(model, look, name)
		if not wheel then
			continue
		end
		local turned = math.clamp(forward / wheel.radius * dt, -MAX_SPIN, MAX_SPIN)
		if turned == 0 and not (steered and wheel.steers) then
			continue
		end
		-- Negative about X rolls the top of the wheel forward.
		wheel.spin = (wheel.spin - turned) % (math.pi * 2)
		local angle = if wheel.steers then math.clamp(steer, -wheel.most, wheel.most) else 0
		wheel.joint.C0 = wheel.rest
			* CFrame.new(wheel.out * math.abs(angle) / wheel.most, 0, 0)
			* CFrame.Angles(0, angle, 0)
			* CFrame.Angles(wheel.spin, 0, 0)
	end
end

local function puff(model: Model, forward: number, pull: number, driven: boolean, slides: number)
	for _, part in model:GetChildren() do
		if part.Name ~= "Dust" and part.Name ~= "Exhaust" then
			continue
		end
		local emitter = part:FindFirstChildOfClass("ParticleEmitter")
		if not emitter then
			continue
		end
		local rate = 0
		if part.Name == "Dust" then
			rate = if math.abs(forward) > 8 then math.abs(forward) * 0.45 + slides * 1.6 else 0
		elseif driven then
			rate = 5 + math.clamp(pull, 0, 1) * 22
		end
		emitter.Enabled = rate > 0
		if rate > 0 and math.abs(emitter.Rate - rate) > 1 then
			emitter.Rate = rate
		end
	end
end

local function tagged(): { Instance }
	local list: { Instance } = {}
	for _, tag in TAGS do
		for _, model in CollectionService:GetTagged(tag) do
			table.insert(list, model)
		end
	end
	return list
end

-- The town's: what TONES says.
local function hum(look: Look, engine: Engine, share: number, loud: number, dt: number)
	for name, tone in TONES[look.kind] do
		local sound = (engine :: any)[name] :: Sound?
		if sound then
			setLoop(sound, tone.volume * loud, tone.rest + tone.climb * share + 0.1 * look.pull, dt)
		end
	end
end

local function show(dt: number)
	local camera = Workspace.CurrentCamera
	for _, model in tagged() do
		if not model:IsA("Model") or not model:IsDescendantOf(Workspace) then
			continue
		end
		local root = model.PrimaryPart
		if not root then
			continue
		end
		local look = looks[model] or newLook(model, root)
		local forward, yawRate = 0, 0
		if not root.Anchored and model:GetAttribute("Sunk") ~= true then
			forward = root.AssemblyLinearVelocity:Dot(root.CFrame.LookVector)
			yawRate = root.AssemblyAngularVelocity.Y
		end
		if math.abs(forward) < 0.3 then
			forward = 0
		end
		local driven = (model:GetAttribute("Seat1") or 0) ~= 0
		local speed = math.abs(forward)
		-- How hard it is pulling: the speed it is gaining.
		local gain = (speed - look.quick) * 3 / 20
		look.pull += (math.clamp(gain, 0, 1) - look.pull) * math.min(dt * 6, 1)
		local before = look.quick
		look.quick += (speed - look.quick) * math.min(dt * 3, 1)

		moveDoors(model, look, dt)
		if camera and (camera.CFrame.Position - root.Position).Magnitude < SEE_FAR then
			turnWheels(model, look, forward, yawRate, dt)
			local across = if root.Anchored then 0 else math.abs(root.AssemblyLinearVelocity:Dot(root.CFrame.RightVector))
			puff(model, forward, look.pull, driven, if across > 9 then across else 0)
		end

		local share = math.clamp(look.quick / look.shape.top, 0, 1)
		local loud = if driven then 0.5 + 0.25 * share + 0.25 * look.pull else 0
		if driven and not look.engine then
			look.engine = newEngine(root, look.kind)
		end
		local engine = look.engine
		if not engine then
			continue
		end
		local across = if root.Anchored then 0 else math.abs(root.AssemblyLinearVelocity:Dot(root.CFrame.RightVector))
		local slides = if speed > 15 and math.abs(root.AssemblyLinearVelocity.Y) < 12 then math.clamp((across - 9) / 30, 0, 1) else 0
		setLoop(engine.skid :: Sound, 0.4 * slides, 0.85 + 0.25 * share, dt)
		if TONES[look.kind] then
			hum(look, engine, share, loud, dt)
			if engine.hiss and speed < 1 and before >= 3 and look.quick < 3 then
				playOnce(engine.hiss, 0.35, 1)
			end
			continue
		end
		local real, chug, low = engine.real :: Sound, engine.chug :: Sound, engine.hum :: Sound
		local isReal = real.player.IsReady
		local standIn = if isReal then 0 else loud
		setLoop(real, if isReal then ENGINE_VOLUME * loud else 0, 0.9 + 0.3 * share + 0.05 * look.pull, dt)
		setLoop(chug, ENGINE_VOLUME * standIn, 0.75 + 0.95 * share + 0.15 * look.pull, dt)
		setLoop(low, HUM_VOLUME * standIn, 0.7 + 1.1 * share + 0.1 * look.pull, dt)
		-- Air brakes, as it comes to rest.
		if speed < 1 and before >= 3 and look.quick < 3 then
			playOnce(engine.hiss :: Sound, 0.45, 0.85)
		end
	end
end

---------------------------------------------------------------- start

local started = false

function TruckControls.start()
	if started then
		return
	end
	started = true

	local K = Enum.KeyCode
	local gui = makeGui()
	local driving = makeContext("TruckDriving")
	local riding = makeContext("TruckRiding")
	local gas = makeAction(driving, gui, "Gas", { K.W, K.Up, K.ButtonR2 })
	local brake = makeAction(driving, gui, "Brake", { K.S, K.Down, K.ButtonL2 })
	local left = makeAction(driving, gui, "Left", { K.A, K.Left })
	local right = makeAction(driving, gui, "Right", { K.D, K.Right })
	local stick = makeStick(driving)
	local driverExit = makeAction(driving, gui, "Exit", { K.G, K.ButtonB })
	local riderExit = makeAction(riding, gui, "Exit", { K.G, K.ButtonB })

	local truck: Model? = nil
	local isDriver = false
	local slammed = 0 -- what a machine it went through left of its pace
	local seen: { [Model]: number } = {}
	local enteredAt = 0
	local jumpBlocked: Humanoid? = nil
	local motion = TruckRide.newMotion()
	local ride = CarRide.newMotion(0) -- in one of the town's: an empty tank
	local pedal = 0
	local leaptAt = -10

	local function send(message: string, value: number?)
		local remote = truck and truck:FindFirstChild("Remote")
		if remote and remote:IsA("RemoteEvent") then
			remote:FireServer(message, value)
		end
	end

	local function allowJump()
		if jumpBlocked then
			jumpBlocked:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
			jumpBlocked = nil
		end
	end

	local function leave()
		allowJump()
		CarCamera.release()
		truck = nil
		isDriver = false
		driving.Enabled = false
		riding.Enabled = false
		gui.screen.Enabled = false
		player:SetAttribute("InCar", nil)
		GuiService.TouchControlsEnabled = true
	end

	local function enter(model: Model, driver: boolean)
		truck = model
		isDriver = driver
		enteredAt = os.clock()
		motion = TruckRide.newMotion()
		ride = CarRide.newMotion(0)
		pedal = 0
		driving.Enabled = driver
		riding.Enabled = not driver
		gui.screen.Enabled = true
		player:SetAttribute("InCar", true) -- what is carried steps aside (ItemsHud.luau)
		if driver then
			GuiService.TouchControlsEnabled = false
			local kind = model:GetAttribute("Kind")
			if CarRide.HANDLING[kind] then
				CarCamera.follow(model, ride, CAMERA_SIZE[kind])
			end
		end
	end

	for _, action in { driverExit, riderExit } do
		action.Pressed:Connect(function()
			send("Exit")
		end)
	end

	-- Which seat the server says we are in, and which doors have room.
	local function watchSeat()
		local found: Model? = nil
		local driver = false
		for _, model in tagged() do
			if not model:IsA("Model") then
				continue
			end
			local mine = 0
			local room: { [string]: boolean } = {}
			for index = 1, (model:GetAttribute("Seats") or 0) :: number do
				local door = model:GetAttribute(`Door{index}`) :: string
				room[door] = room[door] == true
				local id = model:GetAttribute(`Seat{index}`)
				if id == player.UserId then
					mine = index
				elseif id == 0 then
					room[door] = true
				end
			end
			if mine > 0 then
				found, driver = model, mine == 1
			end
			local root = model.PrimaryPart
			local slow = root ~= nil and model:GetAttribute("Sunk") ~= true and (root.Anchored or root.AssemblyLinearVelocity.Magnitude < BOARD_SPEED)
			for name, isFree in room do
				local handle = model:FindFirstChild(name .. "Handle")
				local prompt = handle and handle:FindFirstChildOfClass("ProximityPrompt")
				if prompt then
					-- A back door is so near to the front one that only one of them is offered:
					-- the front seat goes first.
					local isBehind = (name == "BackL" and room.DoorL) or (name == "BackR" and room.DoorR)
					prompt.Enabled = isFree and slow and mine == 0 and not isBehind
				end
			end
		end
		if found ~= truck or driver ~= isDriver then
			local wasIn = truck ~= nil
			leave()
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if found then
				enter(found, driver)
			elseif wasIn and humanoid and humanoid.Health > 0 then
				humanoid.Sit = false
				humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
		end
	end

	local function updateGui(dt: number)
		local model = truck
		local root = model and model.PrimaryPart
		if not root then
			return
		end
		local parked = root.AssemblyLinearVelocity.Magnitude < 3
		local preferred = UserInputService.PreferredInput
		local touch = preferred == Enum.PreferredInput.Touch
		local since = os.clock() - enteredAt
		gui.touch.Visible = touch and isDriver
		gui.help.Visible = isDriver and not touch and since < HELP_SECONDS
		gui.help.Text = if preferred == Enum.PreferredInput.Gamepad then HELP.gamepad else HELP.keyboard
		-- Faint until the truck has stopped.
		gui.exit.TextTransparency = if parked then 0 else 0.6
		gui.exit.BackgroundTransparency = if parked then 0.35 else 0.75
		gui.exit.Text = if touch
			then "GET OUT"
			elseif preferred == Enum.PreferredInput.Gamepad then "B  GET OUT"
			else "G  GET OUT"

		-- The others may jump out only when parked.
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and (isDriver or not parked) then
			jumpBlocked = humanoid
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		else
			allowJump()
		end

		-- Further back than for the car. Never below the minimum on the way.
		local distance = player.CameraMaxZoomDistance
		local isBig = model ~= nil and model:GetAttribute("Kind") == "Truck"
		if isBig and since > CAMERA_AFTER and humanoid and humanoid.SeatPart and distance < CAMERA_DISTANCE then
			distance = math.min(distance + math.max(CAMERA_DISTANCE - distance, 1) * math.min(dt * 5, 1), CAMERA_DISTANCE)
			player.CameraMaxZoomDistance = distance
			player.CameraMinZoomDistance = distance
		end
	end

	-- As the roadster, without what its thrusters do.
	local function roll(model: Model, root: BasePart, input: TruckRide.Input, handling: CarRide.Handling, dt: number): boolean
		local params = TruckRide.rayParams(model)
		local function cast(from: Vector3, down: number): CarRide.Hit?
			local hit = Workspace:Raycast(from, Vector3.new(0, -down, 0), params)
			return if hit then { y = hit.Position.Y, normal = hit.Normal or Vector3.yAxis } else nil
		end
		local velocity, spin = CarRide.step(ride, { cframe = root.CFrame, velocity = root.AssemblyLinearVelocity, spin = root.AssemblyAngularVelocity }, {
			go = input.go,
			brake = input.back,
			boost = false,
			hover = false,
			stop = input.stop,
			steer = input.steer,
			pitch = 0,
			roll = 0,
			drag = 1,
			soft = Underwheel.soft(root, params),
		}, cast, dt, handling)
		ride.gas = 0
		for _, event in ride.events do
			if event.what == "Land" then
				CarCamera.bump(event.much)
				Cinema.shake(math.clamp((event.much - 22) / 70, 0, 0.5))
			elseif event.what == "Crash" then
				CarCamera.bump(event.much * 0.4)
				Cinema.shake(math.clamp(event.much / 110, 0.25, 0.9))
			elseif event.what == "Scrape" then
				Cinema.shake(0.026)
				Foley.at("CarScrape", root.Position)
			end
		end
		-- Not past the edges of the map.
		local position, low, high = root.Position, TruckRide.LIMIT_MIN, TruckRide.LIMIT_MAX
		local x, z = velocity.X, velocity.Z
		if (position.X < low.X + 12 and x < 0) or (position.X > high.X - 12 and x > 0) then
			x = 0
		end
		if (position.Z < low.Z + 12 and z < 0) or (position.Z > high.Z - 12 and z > 0) then
			z = 0
		end
		-- Over the river: the ramp gives it what it lacks (shared/Leap.luau). Not where there
		-- is a bridge again.
		local up = velocity.Y
		if os.clock() - leaptAt > Leap.AGAIN then
			local leap, over = Leap.over(position, velocity, handling.most, CarRide.GRAVITY)
			if leap and over and not Workspace:Raycast(over + Vector3.new(0, 6, 0), Vector3.new(0, -10, 0), params) then
				leaptAt = os.clock()
				x, up, z = leap.X, leap.Y, leap.Z
				Cinema.shake(0.25)
			end
		end
		ride.last = Vector3.new(x, up, z)
		-- The engine takes gravity off during this step, so add it back first.
		root.AssemblyLinearVelocity = Vector3.new(x, up + Workspace.Gravity * math.min(dt, 1 / 20), z)
		root.AssemblyAngularVelocity = spin
		return ride.isGrounded and ride.push < -20 and (input.back or input.stop)
	end

	local function drive(dt: number)
		local model = truck
		local root = model and model.PrimaryPart
		if not model or not root or not isDriver then
			return
		end
		if root.Anchored or model:GetAttribute("Sunk") == true then
			motion = TruckRide.newMotion()
			CarRide.rest(ride)
			return
		end
		local steer = (if right:GetState() == true then 1 else 0) - (if left:GetState() == true then 1 else 0)
		local tilt = stick:GetState()
		if steer == 0 and typeof(tilt) == "Vector2" and math.abs(tilt.X) > 0.15 then
			steer = math.clamp(tilt.X, -1, 1)
		end
		local go, back = gas:GetState() == true, brake:GetState() == true
		-- Broken down (server/VehicleHull.luau): it rolls to a stop and that is all.
		if model:GetAttribute("Broken") == true then
			go = false
			back = back and root.AssemblyLinearVelocity.Magnitude > 6
		end
		local input = { go = go, back = back, stop = false, steer = steer }
		local shape = TruckRide.SHAPES[(model:GetAttribute("Kind") or "Truck") :: string]
		-- Through a machine (server/Raid.luau): a jolt, and pace gone.
		local slam = model:GetAttribute("Slam")
		if typeof(slam) == "Vector2" then
			if seen[model] and seen[model] ~= slam.X then
				slammed = slam.Y
				Cinema.shake(0.3 + 0.7 * (1 - slam.Y))
			end
			seen[model] = slam.X
		else
			seen[model] = 0
		end
		local handling = CarRide.HANDLING[model:GetAttribute("Kind") :: string]
		local left = (if slammed > 0 then slammed else 1) * (if handling then Breaking.ahead(root) else 1)
		slammed = 0
		if left < 1 then
			root.AssemblyLinearVelocity *= Vector3.new(left, 1, left)
			if ride.last then
				ride.last *= left -- not a crash
			end
		end
		local braking
		if handling then
			braking = roll(model, root, input, handling, dt)
		else
			braking = TruckRide.step(root, TruckRide.rayParams(model), motion, input, dt, shape)
		end

		-- For the brake lights, and so the server can tell when it is stuck.
		local bits = (if go then GO else 0) + (if back then BACK else 0) + (if braking then BRAKE else 0)
		if bits ~= pedal then
			pedal = bits
			send("Pedal", bits)
		end
	end

	RunService.PreSimulation:Connect(drive)
	RunService.RenderStepped:Connect(function(dt: number)
		watchSeat()
		updateGui(dt)
		show(dt)
	end)
end

return TruckControls
