--!strict
-- Driving and flying the thruster car (server/Car.luau). The driver's client
-- runs the physics (shared/CarRide.luau) and its own camera (CarCamera.luau),
-- using the Input Action System for keyboard, gamepad and touch. A passenger only
-- gets the "Get out" control.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Breaking = require(script.Parent.Breaking)
local CarCamera = require(script.Parent.CarCamera)
local CarHurt = require(ReplicatedStorage.Shared.CarHurt)
local ThrowRules = require(ReplicatedStorage.Shared.ThrowRules)
local CarRide = require(ReplicatedStorage.Shared.CarRide)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local Kit = require(script.Parent.ScreenKit)
local Underwheel = require(script.Parent.Underwheel)

local GAS_FULL = CarRide.GAS_FULL
local REFILL = 5 -- a second, while nobody drives it

local BOOST, LIFT, DRIFT, BRAKE, SCRAPE = 1, 2, 4, 8, 16 -- server/Car.luau

local STOPPED = 5 -- studs a second. The server lets nobody out over 6
local ASK_AGAIN = 0.25 -- the server sees the car stop a moment after we do
local TOO_FAST = 10 -- to get in
local HOME, HOME_REACH = Vector3.new(0, 0, 50), 45 -- where the tank fills quickly

local PANEL = Color3.fromRGB(12, 14, 18)
local TEXT = Color3.fromRGB(215, 235, 255)
local AMBER = Color3.fromRGB(255, 175, 70)
local DEAD = Color3.fromRGB(104, 62, 56) -- the boost is out

local HELP = {
	keyboard = "WASD drive   SHIFT boost   SPACE hover\nQ E roll in the air   S in a turn to drift   C look back",
	gamepad = "RT/LT drive   X boost   A hover\nLB RB roll in the air   LT in a turn to drift",
}
local HELP_SECONDS = 9 -- then the road is all there is to look at
local HELP_TIMES = 2 -- and after two drives they know

local player = Players.LocalPlayer

local CarControls = {}

type Actions = { [string]: InputAction }

type Gui = {
	screen: ScreenGui,
	panel: Frame,
	fill: Frame,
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

local function makeGui(): Gui
	local screen = Instance.new("ScreenGui")
	screen.Name = "CarGui"
	screen.ResetOnSpawn = false
	screen.Enabled = false

	-- What is left in the tank: a thin line at the bottom, only there while it is
	-- not full.
	local panel = Instance.new("Frame")
	panel.Name = "Gas"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 1, -22)
	panel.Size = UDim2.fromOffset(180, 3)
	panel.BackgroundColor3 = PANEL
	panel.BackgroundTransparency = 0.35
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = screen
	local fill = Instance.new("Frame")
	fill.AnchorPoint = Vector2.new(0.5, 0)
	fill.Position = UDim2.fromScale(0.5, 0)
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = TEXT
	fill.BorderSizePixel = 0
	fill.Parent = panel

	local help = Instance.new("TextLabel")
	help.AnchorPoint = Vector2.new(0.5, 1)
	help.Position = UDim2.new(0.5, 0, 1, -62)
	help.Size = UDim2.fromOffset(360, 36)
	help.BackgroundColor3 = PANEL
	help.BackgroundTransparency = 0.55
	help.TextColor3 = TEXT
	help.TextSize = 14
	help.TextWrapped = true
	help.FontFace = Kit.MEDIUM
	help.BorderSizePixel = 0
	help.Parent = screen

	local touch = Instance.new("Frame")
	touch.BackgroundTransparency = 1
	touch.Size = UDim2.fromScale(1, 1)
	touch.Parent = screen

	local buttons: { [string]: TextButton } = {}
	local square = UDim2.fromOffset(62, 62)
	local function add(action: string, text: string, position: UDim2)
		buttons[action] = makeButton(touch, text, position, square)
	end
	-- Left thumb: steering, with the air controls above.
	add("Left", "<", UDim2.new(0, 50, 1, -55))
	add("Right", ">", UDim2.new(0, 122, 1, -55))
	add("RollLeft", "Roll L", UDim2.new(0, 50, 1, -127))
	add("RollRight", "Roll R", UDim2.new(0, 122, 1, -127))
	add("PitchDown", "Dive", UDim2.new(0, 194, 1, -127))
	add("PitchUp", "Climb", UDim2.new(0, 194, 1, -55))
	-- Right thumb: pedals and thrusters.
	add("Gas", "Go", UDim2.new(1, -50, 1, -55))
	add("Brake", "Brake", UDim2.new(1, -122, 1, -55))
	add("Boost", "Boost", UDim2.new(1, -50, 1, -127))
	add("Hover", "Hover", UDim2.new(1, -122, 1, -127))

	local exit = makeButton(screen, "GET OUT", UDim2.new(0.5, 0, 1, -54), UDim2.fromOffset(110, 44))
	exit:SetAttribute("Keyed", true) -- no need for the pointer (Pointer.luau)
	buttons.Exit = exit

	screen.Parent = player:WaitForChild("PlayerGui")
	return { screen = screen, panel = panel, fill = fill, help = help, touch = touch, exit = exit, buttons = buttons }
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

local function makeAction(context: InputContext, gui: Gui, name: string, keys: { Enum.KeyCode }, touch: boolean): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = Enum.InputActionType.Bool
	for _, key in keys do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	if touch then
		local binding = Instance.new("InputBinding")
		binding.UIButton = gui.buttons[name]
		binding.Parent = action
	end
	action.Parent = context
	return action
end

local function makeDriving(context: InputContext, gui: Gui): Actions
	local K = Enum.KeyCode
	local keys: { [string]: { Enum.KeyCode } } = {
		Gas = { K.W, K.ButtonR2 },
		Brake = { K.S, K.ButtonL2 },
		Left = { K.A },
		Right = { K.D },
		PitchDown = { K.Up },
		PitchUp = { K.Down },
		RollLeft = { K.Q, K.Left, K.ButtonL1 },
		RollRight = { K.E, K.Right, K.ButtonR1 },
		Boost = { K.LeftShift, K.R, K.ButtonX },
		LookBack = { K.C, K.ButtonR3 },
		Hover = { K.Space, K.ButtonA, K.F },
		Exit = { K.G, K.ButtonB },
	}
	local actions: Actions = {}
	for name, list in keys do
		actions[name] = makeAction(context, gui, name, list, name ~= "LookBack")
	end
	local stick = Instance.new("InputAction")
	stick.Name = "Stick"
	stick.Type = Enum.InputActionType.Direction2D
	local binding = Instance.new("InputBinding")
	binding.KeyCode = K.Thumbstick1
	binding.Parent = stick
	stick.Parent = context
	actions.Stick = stick
	return actions
end

local function held(actions: Actions, name: string): boolean
	return actions[name]:GetState() == true
end

local function axis(actions: Actions, positive: string, negative: string, analog: number): number
	local value = (if held(actions, positive) then 1 else 0) - (if held(actions, negative) then 1 else 0)
	if value == 0 and math.abs(analog) > 0.15 then
		return analog
	end
	return value
end

local function groundParams(car: Model): RaycastParams
	local ignore: { Instance } = { car }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

-- The end of a round, or a scene: the screen is not ours then.
local function isElsewhere(): boolean
	local round = ReplicatedStorage:FindFirstChild("Round")
	return player:GetAttribute("InScene") == true
		or (round ~= nil and round:GetAttribute("State") == "Result")
end

local started = false

function CarControls.start()
	if started then
		return
	end
	started = true

	local gui = makeGui()
	local driving = makeContext("CarDriving")
	local riding = makeContext("CarRiding")
	local actions = makeDriving(driving, gui)
	local riderExit = makeAction(riding, gui, "Exit", { Enum.KeyCode.G, Enum.KeyCode.ButtonB }, true)

	local car: Model? = nil
	local isDriver = false
	local jumpBlocked: Humanoid? = nil
	local motion = CarRide.newMotion()
	local helpUntil, helped = 0, 0
	local leftAt = 0 -- when we last stopped driving
	local thrust = 0
	local tank = -1
	local scrapeUntil = 0
	-- GET OUT was pressed, and it happens as soon as the car stands still. The
	-- driver's car brakes for it.
	local isLeaving = false
	local askedAt = 0
	local rides: { [Model]: boolean } = {} -- the prompt a car shows us: "Ride", not "Drive"

	local function send(message: string, value: number?)
		local remote = car and car:FindFirstChild("Remote")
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
		if isDriver then
			leftAt = os.clock()
		end
		car = nil
		isDriver = false
		isLeaving = false
		CarCamera.release()
		driving.Enabled = false
		riding.Enabled = false
		gui.screen.Enabled = false
		player:SetAttribute("InCar", nil)
		GuiService.TouchControlsEnabled = true
	end

	local function enter(model: Model, driver: boolean)
		car = model
		isDriver = driver
		if driver then
			-- The tank kept filling while we were out.
			motion = CarRide.newMotion(math.min(GAS_FULL, motion.gas + (os.clock() - leftAt) * REFILL))
			helped += 1
		end
		thrust = 0
		tank = -1
		isLeaving = false
		driving.Enabled = driver
		riding.Enabled = not driver
		gui.screen.Enabled = true
		gui.panel.Visible = false
		gui.help.Visible = false
		helpUntil = if helped <= HELP_TIMES then os.clock() + HELP_SECONDS else 0
		player:SetAttribute("InCar", true) -- what is carried steps aside (ItemsHud.luau)
		if driver then
			GuiService.TouchControlsEnabled = false
			CarCamera.follow(model, motion)
		end
	end

	actions.Hover.Pressed:Connect(function()
		isLeaving = false
	end)
	actions.LookBack.Pressed:Connect(function()
		CarCamera.lookBack(true)
	end)
	actions.LookBack.Released:Connect(function()
		CarCamera.lookBack(false)
	end)
	-- Stepping on it again means staying.
	for _, name in { "Gas", "Boost" } do
		actions[name].Pressed:Connect(function()
			isLeaving = false
		end)
	end
	local function askOut()
		askedAt = os.clock()
		send("Exit")
	end
	-- Pressed at speed it used to do nothing at all. Now it says what it waits
	-- for. A driver stays by stepping on it, a passenger by pressing again.
	local function wantOut()
		isLeaving = isDriver or not isLeaving
		if isLeaving then
			askOut()
		end
	end
	actions.Exit.Pressed:Connect(wantOut)
	riderExit.Pressed:Connect(wantOut)

	-- One prompt for the whole car, whichever side we come from. The wheel comes
	-- first. "Ride" is for when somebody has it, and in company also for the
	-- passenger's side. Alone there is nobody to ride with.
	local function showPrompts(model: Model, driverId: any, passengerId: any)
		local root = model.PrimaryPart
		local wayIn = root and root:FindFirstChild("WayIn")
		if not root or not wayIn then
			return
		end
		local aboard = driverId == player.UserId or passengerId == player.UserId
		local own = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if #Players:GetPlayers() < 2 then
			rides[model] = nil
		elseif own and own:IsA("BasePart") then
			-- Some room in the middle, or it would flicker behind the car.
			local across = root.CFrame:PointToObjectSpace(own.Position).X
			if across > 2 then
				rides[model] = true
			elseif across < 0.5 then
				rides[model] = nil
			end
		end
		local isRide = driverId ~= 0 or (rides[model] == true and passengerId == 0)
		local canBoard = not aboard and model:GetAttribute("Sunk") ~= true and root.AssemblyLinearVelocity.Magnitude < TOO_FAST
		for name, isShown in { Drive = driverId == 0 and not isRide, Ride = passengerId == 0 and isRide } do
			local prompt = wayIn:FindFirstChild(name)
			if prompt and prompt:IsA("ProximityPrompt") then
				prompt.Enabled = canBoard and isShown
			end
		end
	end

	-- Which car and seat the server says we are in.
	local function watchSeat()
		local found: Model? = nil
		local driver = false
		for _, model in CollectionService:GetTagged("ThrusterCar") do
			if not model:IsA("Model") then
				continue
			end
			local driverId = model:GetAttribute("DriverId")
			local passengerId = model:GetAttribute("PassengerId")
			if driverId == player.UserId then
				found, driver = model, true
			elseif passengerId == player.UserId then
				found = model
			end
			showPrompts(model, driverId, passengerId)
		end
		if found ~= car or driver ~= isDriver then
			local wasIn = car ~= nil
			local wasSunk = car ~= nil and (car :: Model):GetAttribute("Sunk") == true
			leave()
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if found then
				enter(found, driver)
			elseif wasIn and humanoid and humanoid.Health > 0 then
				humanoid.Sit = false
				-- Into the water it is a fall: from there they swim.
				humanoid:ChangeState(if wasSunk then Enum.HumanoidStateType.Freefall else Enum.HumanoidStateType.GettingUp)
			end
		end
	end

	local function updateGui()
		local model = car
		local root = model and model.PrimaryPart
		if not model or not root then
			return
		end
		local parked = root.AssemblyLinearVelocity.Magnitude < 6
		local preferred = UserInputService.PreferredInput
		local touch = preferred == Enum.PreferredInput.Touch
		local isAway = isElsewhere()
		gui.screen.Enabled = not isAway
		if isAway then
			helpUntil = 0
		end
		gui.touch.Visible = touch and isDriver
		gui.help.Visible = isDriver and not touch and os.clock() < helpUntil
		gui.help.Text = if preferred == Enum.PreferredInput.Gamepad then HELP.gamepad else HELP.keyboard
		-- A driver can always press it: the car stops first. With keys to press
		-- there is no need to show it on the move. Faint for a thumb until it has.
		local isReady = parked or isDriver or isLeaving
		gui.exit.Visible = touch or parked or isLeaving
		gui.exit.TextTransparency = if isReady then 0 else 0.6
		gui.exit.BackgroundTransparency = if isReady then 0.35 else 0.75
		gui.exit.TextColor3 = if isLeaving then AMBER else TEXT
		gui.exit.Text = if isLeaving
			then (if isDriver then "STOPPING" else "AT THE STOP")
			elseif touch then "GET OUT"
			elseif preferred == Enum.PreferredInput.Gamepad then "B  GET OUT"
			else "G  GET OUT"
		if isLeaving and root.AssemblyLinearVelocity.Magnitude < STOPPED and os.clock() - askedAt >= ASK_AGAIN then
			askOut()
		end
		gui.panel.Visible = isDriver and (motion.gas < GAS_FULL - 0.5 or model:GetAttribute("Jammed") == true)
		gui.fill.Size = UDim2.fromScale(motion.gas / GAS_FULL, 1)
		-- What the boost cannot have is not shown as something left.
		local isDead = model:GetAttribute("Jammed") == true or model:GetAttribute("ThrustOut") == true
		gui.fill.BackgroundColor3 = if isDead then DEAD elseif CarRide.tank(motion.gas) <= 1 then AMBER else TEXT

		-- A passenger may jump out only when parked.
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and (isDriver or not parked) then
			jumpBlocked = humanoid
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		else
			allowJump()
		end
	end

	-- What the driver feels of it. What everybody sees and hears is worked out from
	-- how the car moves (CarFx.luau, WorldSounds.luau).
	local function react(event: CarRide.Event)
		if event.what == "Land" then
			CarCamera.bump(event.much)
			Cinema.shake(math.clamp((event.much - 22) / 70, 0, 0.5))
		elseif event.what == "Crash" then
			CarCamera.bump(event.much * 0.4)
			Cinema.shake(math.clamp(event.much / 110, 0.25, 0.9))
		elseif event.what == "Scrape" then
			Cinema.shake(0.026) -- about what dies away in a frame
			scrapeUntil = os.clock() + 0.12
			if car then
				Foley.at("CarScrape", car:GetPivot().Position)
			end
		elseif event.what == "Kick" then
			Cinema.kick(7)
		end
	end

	local slammed = 1 -- of its pace, in the next step
	local tossed: Vector3? = nil -- what a machine threw it off with, in the next step
	local function drive(dt: number)
		local model = car
		local root = model and model.PrimaryPart
		if not model or not root or not isDriver then
			return
		end
		if root.Anchored or model:GetAttribute("Sunk") == true then
			-- Parked, just put down somewhere, or in the river, where the server has it
			-- (server/Sinking.luau): nothing carries over.
			CarRide.rest(motion)
			return
		end

		local stickValue = actions.Stick:GetState()
		local stick = if typeof(stickValue) == "Vector2" then stickValue else Vector2.zero
		-- Broken down (server/CarDamage.luau): it rolls to a stop and that is all.
		local isBroken = model:GetAttribute("Broken") == true
		local hull = (model:GetAttribute("Hull") or CarHurt.FULL) :: number
		local input: CarRide.Input = {
			go = not isBroken and held(actions, "Gas"),
			brake = held(actions, "Brake") and not (isBroken and root.AssemblyLinearVelocity.Magnitude < 6),
			-- Shot out, or knocked out by the helicopter (server/CarDamage.luau).
			boost = not isBroken and held(actions, "Boost") and model:GetAttribute("ThrustOut") ~= true and model:GetAttribute("Jammed") ~= true,
			hover = not isBroken and held(actions, "Hover"),
			stop = isLeaving,
			steer = axis(actions, "Right", "Left", stick.X),
			pitch = axis(actions, "PitchDown", "PitchUp", stick.Y),
			roll = axis(actions, "RollRight", "RollLeft", 0),
			-- Drones hanging on slow it down (server/Sortie.luau).
			soft = 0,
			drag = ((model:GetAttribute("Drag") or 1) :: number) * (if hull < CarHurt.SMOKES then CarHurt.SLOW else 1),
		}
		local params = groundParams(model)
		input.soft = Underwheel.soft(root, params)
		local function cast(from: Vector3, down: number): CarRide.Hit?
			local hit = Workspace:Raycast(from, Vector3.new(0, -down, 0), params)
			return if hit then { y = hit.Position.Y, normal = hit.Normal or Vector3.yAxis } else nil
		end
		local left = Breaking.ahead(root) * slammed
		slammed = 1
		if tossed then
			CarRide.toss(motion, (if root.CFrame.RightVector:Dot(tossed) < 0 then -1 else 1) * ThrowRules.TOSS_ROLL)
			motion.last = tossed
		end
		if left < 1 and motion.last then
			motion.last *= left -- not a crash
		end
		local body: CarRide.Body = {
			cframe = root.CFrame,
			velocity = tossed or root.AssemblyLinearVelocity * left,
			spin = root.AssemblyAngularVelocity,
		}
		tossed = nil
		local velocity, spin = CarRide.step(motion, body, input, cast, dt)
		for _, event in motion.events do
			react(event)
		end

		-- Ease off before the edges of the site, and under the ceiling.
		local position = root.Position
		local low = model:GetAttribute("LimitMin") :: Vector3
		local high = model:GetAttribute("LimitMax") :: Vector3
		local x, y, z = velocity.X, velocity.Y, velocity.Z
		if (position.X < low.X + 10 and x < 0) or (position.X > high.X - 10 and x > 0) then
			x = 0
		end
		if (position.Z < low.Z + 10 and z < 0) or (position.Z > high.Z - 10 and z > 0) then
			z = 0
		end
		if position.Y > high.Y - 20 then
			y = math.min(y, 0)
		end
		motion.last = Vector3.new(x, y, z)

		-- The engine takes gravity off during this step, so add it back first.
		root.AssemblyLinearVelocity = Vector3.new(x, y + Workspace.Gravity * math.min(dt, 1 / 20), z)
		root.AssemblyAngularVelocity = spin

		local isBraking = (input.brake or input.stop) and motion.isGrounded and motion.push < -20
		local bits = (if motion.isBoosting then BOOST else 0)
			+ (if motion.isLifting then LIFT else 0)
			+ (if motion.drift ~= 0 then DRIFT else 0)
			+ (if isBraking then BRAKE else 0)
			+ (if os.clock() < scrapeUntil then SCRAPE else 0)
		if bits ~= thrust then
			thrust = bits
			send("Thrust", bits)
		end
		if (root.Position * Vector3.new(1, 0, 1) - HOME).Magnitude < HOME_REACH then
			motion.gas = math.min(GAS_FULL, motion.gas + CarRide.HOME_REFILL * dt)
		end
		local full = CarRide.tank(motion.gas)
		if full ~= tank then
			tank = full
			send("Tank", full)
		end
	end

	-- Into one of EON's walkers (server/Raid.luau): it takes some of the pace.
	local function watchSlam(item: Instance)
		item:GetAttributeChangedSignal("Slam"):Connect(function()
			local slam = item:GetAttribute("Slam")
			if car ~= item or typeof(slam) ~= "Vector2" then
				return
			end
			if isDriver then
				slammed = slam.Y
			end
			CarCamera.bump(60 * (1 - slam.Y))
			Cinema.shake(0.35 + 0.8 * (1 - slam.Y))
			Foley.at("CarCrash", (item :: Model):GetPivot().Position)
		end)
	end

	-- A heavy one has thrown it (server/Raid.luau).
	local function watchToss(item: Instance)
		item:GetAttributeChangedSignal("Toss"):Connect(function()
			local toss = item:GetAttribute("Toss")
			if car ~= item or typeof(toss) ~= "Vector3" then
				return
			end
			if isDriver then
				tossed = toss
			end
			CarCamera.bump(45)
			Cinema.kick(7)
			Cinema.shake(0.8)
			Foley.at("ArmWind", (item :: Model):GetPivot().Position)
			Foley.at("CarCrash", (item :: Model):GetPivot().Position)
		end)
	end

	-- A near miss fills the tank (server/Sortie.luau).
	local function watchClose(item: Instance)
		if not item:IsA("Model") then
			return
		end
		watchSlam(item)
		watchToss(item)
		item:GetAttributeChangedSignal("Close"):Connect(function()
			if car == item then
				if isDriver then
					motion.gas = math.min(GAS_FULL, motion.gas + CarRide.CLOSE_GAS)
				end
				Cinema.kick(4)
				Cinema.shake(0.2)
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal("ThrusterCar"):Connect(watchClose)
	for _, item in CollectionService:GetTagged("ThrusterCar") do
		watchClose(item)
	end

	RunService.PreSimulation:Connect(drive)
	RunService.RenderStepped:Connect(function()
		watchSeat()
		updateGui()
	end)
end

return CarControls
