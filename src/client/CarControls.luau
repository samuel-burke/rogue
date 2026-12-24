--!strict
-- Driving and flying the thruster car (server/Car.luau). The driver's client
-- runs the physics, using the Input Action System for keyboard, gamepad and
-- touch. A passenger only gets the "Get out" control.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

-- Speeds are studs a second.
local TOP_SPEED = 115
local ACCELERATION = 110
local BOOST_SPEED = 175
local BOOST_ACCELERATION = 190
local REVERSE_SPEED = 35
local BRAKING = 160
local COASTING = 25
local GRIP = 10
local STEER_RATE = 2.3 -- radians a second

local HOP_SPEED = 60
local AIR_GRAVITY = 90
local HOVER_HEIGHT = 14
local AIR_PUSH = 40
local PITCH_RATE = 6.5
local ROLL_RATE = 7
local YAW_RATE = 3

local GAS_FULL = 100
local BOOST_COST = 22 -- a second
local HOVER_COST = 20 -- a second: five seconds on a full tank
local HOP_COST = 12
local REFILL = 30 -- a second, on the ground

local BOOST, LIFT = 1, 2

local STOPPED = 5 -- studs a second. The server lets nobody out over 6
local ASK_AGAIN = 0.25 -- the server sees the car stop a moment after we do
local TOO_FAST = 10 -- to get in

local PANEL = Color3.fromRGB(12, 14, 18)
local TEXT = Color3.fromRGB(215, 235, 255)
local AMBER = Color3.fromRGB(255, 175, 70)

local HELP = {
	keyboard = "WASD drive   SPACE hop   R boost   F hover\nUP/DOWN pitch   Q/E roll",
	gamepad = "RT/LT drive   A hop   X boost   Y hover\nSTICK pitch   LB/RB roll",
}
local HELP_SECONDS = 10 -- then the road is all there is to look at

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
	button.BackgroundTransparency = 0.35
	button.TextColor3 = TEXT
	button.TextSize = 14
	button.Font = Enum.Font.GothamBold
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = button
	button.Parent = parent
	return button
end

local function makeGui(): Gui
	local screen = Instance.new("ScreenGui")
	screen.Name = "CarGui"
	screen.ResetOnSpawn = false
	screen.Enabled = false

	local panel = Instance.new("Frame")
	-- The gas and the way out share one row at the bottom, between the thumbs.
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, -59, 1, -30)
	panel.Size = UDim2.fromOffset(170, 34)
	panel.BackgroundColor3 = PANEL
	panel.BackgroundTransparency = 0.3
	panel.Parent = screen

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(8, 0)
	label.Size = UDim2.new(0, 40, 1, 0)
	label.Text = "GAS"
	label.TextColor3 = TEXT
	label.TextSize = 14
	label.Font = Enum.Font.GothamBold
	label.Parent = panel

	local bar = Instance.new("Frame")
	bar.Position = UDim2.fromOffset(56, 11)
	bar.Size = UDim2.new(1, -68, 0, 12)
	bar.BackgroundColor3 = Color3.fromRGB(50, 56, 64)
	bar.BorderSizePixel = 0
	bar.Parent = panel
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = AMBER
	fill.BorderSizePixel = 0
	fill.Parent = bar

	local help = Instance.new("TextLabel")
	help.AnchorPoint = Vector2.new(0.5, 1)
	help.Position = UDim2.new(0.5, 0, 1, -58)
	help.Size = UDim2.fromOffset(360, 36)
	help.BackgroundColor3 = PANEL
	help.BackgroundTransparency = 0.4
	help.TextColor3 = TEXT
	help.TextSize = 14
	help.TextWrapped = true
	help.Font = Enum.Font.Gotham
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
	add("Hop", "Hop", UDim2.new(1, -122, 1, -127))
	add("Hover", "Hover", UDim2.new(1, -194, 1, -55))

	local exit = makeButton(screen, "GET OUT", UDim2.new(0.5, 89, 1, -30), UDim2.fromOffset(110, 44))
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
		Hop = { K.Space, K.ButtonA },
		Boost = { K.R, K.ButtonX },
		Hover = { K.F, K.ButtonY },
		Exit = { K.G, K.ButtonB },
	}
	local actions: Actions = {}
	for name, list in keys do
		actions[name] = makeAction(context, gui, name, list, true)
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

local function approach(value: number, goal: number, step: number): number
	if value < goal then
		return math.min(value + step, goal)
	end
	return math.max(value - step, goal)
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

-- The turn that brings the roof back to the top.
local function levelling(cframe: CFrame): Vector3
	local up = cframe.UpVector
	local around = up:Cross(Vector3.yAxis)
	if around.Magnitude < 0.05 then
		-- Exactly upside down: roll over.
		return if up.Y < 0 then cframe.LookVector * math.pi else Vector3.zero
	end
	return around.Unit * math.acos(math.clamp(up.Y, -1, 1))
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
	local gas = GAS_FULL
	local helpUntil = 0
	local leftAt = 0 -- when we last stopped driving
	local hopWanted = false
	local hopTime = 0
	local thrust = 0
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
			gas = math.min(GAS_FULL, gas + (os.clock() - leftAt) * REFILL)
		end
		hopWanted = false
		hopTime = 0
		thrust = 0
		isLeaving = false
		driving.Enabled = driver
		riding.Enabled = not driver
		gui.screen.Enabled = true
		gui.panel.Visible = driver
		gui.help.Visible = false
		helpUntil = os.clock() + HELP_SECONDS
		-- A passenger has no gas to watch, so the button takes the middle.
		gui.exit.Position = UDim2.new(0.5, if driver then 89 else 0, 1, -30)
		player:SetAttribute("InCar", true) -- what is carried steps aside (ItemsHud.luau)
		if driver then
			GuiService.TouchControlsEnabled = false
		end
	end

	actions.Hop.Pressed:Connect(function()
		hopWanted = true
		isLeaving = false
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
		local canBoard = not aboard and root.AssemblyLinearVelocity.Magnitude < TOO_FAST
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

	local function updateGui()
		local model = car
		local root = model and model.PrimaryPart
		if not model or not root then
			return
		end
		local parked = root.AssemblyLinearVelocity.Magnitude < 6
		local preferred = UserInputService.PreferredInput
		local touch = preferred == Enum.PreferredInput.Touch
		gui.touch.Visible = touch and isDriver
		gui.help.Visible = isDriver and not touch and os.clock() < helpUntil
		gui.help.Text = if preferred == Enum.PreferredInput.Gamepad then HELP.gamepad else HELP.keyboard
		-- A driver can always press it: the car stops first. Faint for a passenger
		-- until it has.
		local isReady = parked or isDriver or isLeaving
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
		gui.fill.Size = UDim2.fromScale(gas / GAS_FULL, 1)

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

	local function drive(dt: number)
		local model = car
		local root = model and model.PrimaryPart
		if not model or not root or not isDriver or root.Anchored then
			hopWanted = false
			return
		end
		dt = math.min(dt, 1 / 20)

		local cframe = root.CFrame
		local position = root.Position
		local velocity = root.AssemblyLinearVelocity
		local ride = (model:GetAttribute("RideHeight") :: number?) or 1.6
		local low = model:GetAttribute("LimitMin") :: Vector3
		local high = model:GetAttribute("LimitMax") :: Vector3

		local hit = Workspace:Raycast(position, Vector3.new(0, -300, 0), groundParams(model))
		local height = if hit then position.Y - hit.Position.Y - ride else math.huge
		hopTime = math.max(hopTime - dt, 0)
		local hovering = held(actions, "Hover") and gas > 0 and not isLeaving
		local boosting = held(actions, "Boost") and gas > 0 and not isLeaving
		local grounded = height < 0.8 and cframe.UpVector.Y > 0.7 and velocity.Y < 8 and hopTime == 0 and not hovering

		local stickValue = actions.Stick:GetState()
		local stick = if typeof(stickValue) == "Vector2" then stickValue else Vector2.zero
		local steer = axis(actions, "Right", "Left", stick.X)
		local pitch = axis(actions, "PitchDown", "PitchUp", stick.Y)
		local roll = axis(actions, "RollRight", "RollLeft", 0)
		local go = held(actions, "Gas") and not isLeaving
		local brake = held(actions, "Brake") and not isLeaving

		local heading = cframe.LookVector * Vector3.new(1, 0, 1)
		heading = if heading.Magnitude > 0.05 then heading.Unit else cframe.UpVector * Vector3.new(1, 0, 1)
		heading = if heading.Magnitude > 0.05 then heading.Unit else -Vector3.zAxis
		local side = heading:Cross(Vector3.yAxis)

		local hopping = hopWanted and grounded and gas >= HOP_COST
		hopWanted = false
		local lifting = hovering or hopTime > 0
		local turn: Vector3

		if grounded then
			local forward = velocity:Dot(heading)
			local slide = velocity:Dot(side) * math.exp(-GRIP * dt)
			if boosting then
				forward = approach(forward, BOOST_SPEED, BOOST_ACCELERATION * dt)
			elseif go then
				-- Drones hanging on slow it down (server/Sortie.luau). The boost still pulls.
				local drag = math.clamp((model:GetAttribute("Drag") or 1) :: number, 0.5, 1)
				forward = approach(forward, TOP_SPEED * drag, (if forward < 0 then BRAKING else ACCELERATION) * dt)
			elseif isLeaving then
				forward = approach(forward, 0, BRAKING * dt)
			elseif brake then
				forward = if forward > 2
					then approach(forward, 0, BRAKING * dt)
					else approach(forward, -REVERSE_SPEED, ACCELERATION * 0.5 * dt)
			else
				forward = approach(forward, 0, COASTING * dt)
			end
			local rise = math.clamp(-height * 15, -20, 20)
			velocity = heading * forward + side * slide + Vector3.new(0, rise, 0)

			local rate = -steer * STEER_RATE * math.clamp(forward / 25, -1, 1)
			turn = levelling(cframe) * 12 + Vector3.new(0, rate, 0)

			if hopping then
				gas -= HOP_COST
				hopTime = 0.3
				velocity = Vector3.new(velocity.X, HOP_SPEED, velocity.Z)
			end
		else
			local vertical = velocity.Y
			local flat = velocity * Vector3.new(1, 0, 1)
			if go then
				flat += heading * AIR_PUSH * dt
			elseif brake then
				flat -= heading * AIR_PUSH * dt
			end
			if hovering and hit then
				local goal = hit.Position.Y + ride + HOVER_HEIGHT
				vertical = approach(vertical, math.clamp((goal - position.Y) * 3, -15, 30), 150 * dt)
				flat *= math.exp(-0.3 * dt)
			else
				vertical -= AIR_GRAVITY * dt
			end
			velocity = flat + Vector3.new(0, vertical, 0)
			-- Boost pushes wherever the nose points.
			if boosting then
				velocity += cframe.LookVector * BOOST_ACCELERATION * dt
			end

			-- Soft landing: the closer the ground, the slower the fall.
			local nearGround = height < 6 and velocity.Y <= 0 and hopTime == 0
			if hit and velocity.Y < 0 then
				local slowest = -(8 + math.max(height, 0) * 2.5)
				if velocity.Y < slowest then
					velocity = Vector3.new(velocity.X, slowest, velocity.Z)
					lifting = true
				end
			end
			-- Tipped over close to the ground: push up to make room to roll.
			if height < 3 and cframe.UpVector.Y < 0.5 then
				velocity = Vector3.new(velocity.X, math.max(velocity.Y, 14), velocity.Z)
				nearGround = true
			end

			if not nearGround and (pitch ~= 0 or roll ~= 0) then
				turn = cframe:VectorToWorldSpace(
					Vector3.new(-pitch * PITCH_RATE, -steer * YAW_RATE, -roll * ROLL_RATE)
				)
			else
				turn = levelling(cframe) * (if nearGround then 10 else 4) + Vector3.new(0, -steer * YAW_RATE, 0)
			end
		end

		-- Ease off before the edges of the site, and under the ceiling.
		local flatSpeed = velocity * Vector3.new(1, 0, 1)
		if flatSpeed.Magnitude > BOOST_SPEED then
			flatSpeed = flatSpeed.Unit * BOOST_SPEED
		end
		local x, y, z = flatSpeed.X, math.min(velocity.Y, HOP_SPEED), flatSpeed.Z
		if (position.X < low.X + 10 and x < 0) or (position.X > high.X - 10 and x > 0) then
			x = 0
		end
		if (position.Z < low.Z + 10 and z < 0) or (position.Z > high.Z - 10 and z > 0) then
			z = 0
		end
		if position.Y > high.Y - 20 then
			y = math.min(y, 0)
		end

		-- The engine takes gravity off during this step, so add it back first.
		root.AssemblyLinearVelocity = Vector3.new(x, y + Workspace.Gravity * dt, z)
		root.AssemblyAngularVelocity = root.AssemblyAngularVelocity:Lerp(turn, 1 - math.exp(-14 * dt))

		if boosting then
			gas -= BOOST_COST * dt
		end
		if hovering then
			gas -= HOVER_COST * dt
		end
		if grounded and not boosting then
			gas += REFILL * dt
		end
		gas = math.clamp(gas, 0, GAS_FULL)

		local bits = (if boosting then BOOST else 0) + (if lifting then LIFT else 0)
		if bits ~= thrust then
			thrust = bits
			send("Thrust", bits)
		end
	end

	RunService.PreSimulation:Connect(drive)
	RunService.RenderStepped:Connect(function()
		watchSeat()
		updateGui()
	end)
end

return CarControls
