--!strict
-- How the player sees and moves: a camera behind the player that can zoom in to
-- first person, a wider one in the car, running and the flashlight. The mouse turns
-- it (Pointer.luau). The centre dot shows while there is no pointer.
--
-- Cost each frame: at most one raycast, and no new instances.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local WALK_SPEED = 13
local RUN_SPEED = 24
local START_SPEED = 6 -- speed on the first step, before building up
local SPEED_UP = 45 -- studs a second, each second
local JUMP_HEIGHT = 3
local EASE_DOWN = 70 -- letting go for a moment does not start all over again
local LAND_WAIT = 0.35 -- after a landing, before another jump
local LAND_SOFT, LAND_HARD = 20, 95 -- falling speeds: nothing, and as slow as it gets
local LAND_SLOW = 0.7 -- of the speed, after the hardest

local FIELD_OF_VIEW = 70
local RUN_FIELD_OF_VIEW = 80
local RIDE_FIELD_OF_VIEW = 82 -- beside the driver, at full speed
local FIRST_PERSON = 0.5
local FOOT_DISTANCE = 9 -- where the camera starts behind the player
local FOOT_FURTHEST = 14
local SHOULDER = 2.2 -- how far right the camera sits, so the body hides less
local CAR_DISTANCE = 17
local STAND_DELAY = 0.3 -- the server may re-seat someone, so wait before leaving

local REACH = 20 -- how far the centre dot looks
local HELMET_LIGHT_RANGE = 60
local HELMET_CHECK_SECONDS = 0.3

local WHITE = Color3.fromRGB(235, 245, 255)
local INK = Color3.fromRGB(10, 13, 18)

local Gunplay = require(ReplicatedStorage.Shared.Gunplay)

local CarCamera = require(script.Parent.CarCamera)
local Kit = require(script.Parent.ScreenKit)
local Pointer = require(script.Parent.Pointer)

local player = Players.LocalPlayer

local View = {}

-- Where the thumb buttons go, from the bottom right corner: in a block just
-- above Roblox's jump button, which is bigger on a tablet.
local THUMB: { [string]: { small: Vector2, large: Vector2 } } = {
	RUN = { small = Vector2.new(-60, -132), large = Vector2.new(-80, -249) },
	DROP = { small = Vector2.new(-60, -200), large = Vector2.new(-148, -249) },
	AWAY = { small = Vector2.new(-128, -200), large = Vector2.new(-216, -249) },
}

-- Keeps a thumb button in its place whatever size the screen is.
function View.placeThumb(gui: ScreenGui, button: GuiObject, name: string)
	local spot = THUMB[name]
	local function place()
		local size = gui.AbsoluteSize
		local at = if math.min(size.X, size.Y) <= 500 then spot.small else spot.large
		button.Position = UDim2.new(1, at.X, 1, at.Y)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()
end

local started = false

function View.start()
	if started then
		return
	end
	started = true

	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

	-- Screen pieces

	local screen = Instance.new("ScreenGui")
	screen.Name = "ViewGui"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- the camera's own middle, also with a notch
	screen.DisplayOrder = 1

	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(3, 3)
	dot.BorderSizePixel = 0
	dot.BackgroundColor3 = WHITE
	dot.BackgroundTransparency = 0.5
	dot.Visible = false
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = dot
	dot.Parent = screen

	-- The buttons stay inside the safe area, clear of notches, unlike the dot.
	local buttonScreen = Instance.new("ScreenGui")
	buttonScreen.Name = "ViewButtons"
	buttonScreen.ResetOnSpawn = false
	buttonScreen.DisplayOrder = 1

	local function touchButton(text: string): TextButton
		local button = Instance.new("TextButton")
		button.Name = text
		button.Text = text
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Size = UDim2.fromOffset(58, 58)
		button.BackgroundColor3 = INK
		button.BackgroundTransparency = 0.4
		button.TextColor3 = WHITE
		button.TextSize = 13
		button.FontFace = Kit.MEDIUM
		button.Visible = false
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = button
		local stroke = Instance.new("UIStroke")
		stroke.Color = WHITE
		stroke.Thickness = 1
		stroke.Transparency = 0.7
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = button
		button.Parent = buttonScreen
		View.placeThumb(buttonScreen, button, text)
		return button
	end
	local runButton = touchButton("RUN")
	screen.Parent = playerGui
	buttonScreen.Parent = playerGui
	Pointer.start()

	-- The box drawn around a button picked with a gamepad.
	local selection = Instance.new("Frame")
	selection.BackgroundTransparency = 1
	selection.Size = UDim2.fromScale(1, 1)
	local selectionStroke = Instance.new("UIStroke")
	selectionStroke.Color = WHITE
	selectionStroke.Thickness = 1
	selectionStroke.Parent = selection
	playerGui.SelectionImageObject = selection
	GuiService.AutoSelectGuiEnabled = false

	-- The flashlight's beam: one local part that follows the camera. It is on while
	-- the flashlight is in the hand (server/Items.luau). Only this player sees it.

	local lamp = Instance.new("Part")
	lamp.Name = "Flashlight"
	lamp.Size = Vector3.new(0.2, 0.2, 0.2)
	lamp.Transparency = 1
	lamp.Anchored = true
	lamp.CanCollide = false
	lamp.CanTouch = false
	lamp.CanQuery = false
	lamp.CastShadow = false
	local beam = Instance.new("SpotLight")
	beam.Face = Enum.NormalId.Front
	beam.Angle = 55
	beam.Range = 60
	beam.Brightness = 2.5
	beam.Color = Color3.fromRGB(230, 240, 255)
	beam.Shadows = true
	beam.Enabled = false
	beam.Parent = lamp

	-- Input

	local context = Instance.new("InputContext")
	context.Name = "OnFoot"
	context.Priority = 1000 -- below the car, so its keys win while driving
	context.Sink = false
	context.Parent = ReplicatedStorage

	local function action(name: string, keys: { Enum.KeyCode }, button: TextButton?): InputAction
		local result = Instance.new("InputAction")
		result.Name = name
		result.Type = Enum.InputActionType.Bool
		for _, key in keys do
			local binding = Instance.new("InputBinding")
			binding.KeyCode = key
			binding.Parent = result
		end
		if button then
			local binding = Instance.new("InputBinding")
			binding.UIButton = button
			binding.Parent = result
		end
		result.Parent = context
		return result
	end
	local runHold = action("Run", { Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift })
	local runToggle = action("RunToggle", { Enum.KeyCode.ButtonL3 }, runButton)
	local flashlight = action("Flashlight", { Enum.KeyCode.F, Enum.KeyCode.ButtonY })

	local runOn = false
	runToggle.Pressed:Connect(function()
		runOn = not runOn
	end)
	flashlight.Pressed:Connect(function()
		-- F and Y are keys in some of the mini games.
		if player:GetAttribute("InPanel") then
			return
		end
		-- F takes it out and puts it away, whatever slot it is in. A thumb taps the slot
		-- itself (ItemsHud.luau), so there is no button for it.
		local drop = ReplicatedStorage:FindFirstChild("ItemsDrop")
		if not drop or not drop:IsA("RemoteEvent") then
			return
		elseif player:GetAttribute("InHand") == "Flashlight" then
			drop:FireServer("Away")
			return
		end
		local ok, list = pcall(function()
			return HttpService:JSONDecode(player:GetAttribute("Carrying") :: string)
		end)
		for _, thing in if ok and type(list) == "table" then list else {} do
			if thing.kind == "Flashlight" then
				drop:FireServer(thing.slot)
				return
			end
		end
	end)
	local function shine()
		local isLit = player:GetAttribute("InHand") == "Flashlight"
		if beam.Enabled ~= isLit then
			beam.Enabled = isLit
		end
	end
	player:GetAttributeChangedSignal("InHand"):Connect(shine)
	shine()

	-- Buttons on in-world screens, grouped by the part they are drawn on.

	local buttonsOn: { [BasePart]: { GuiButton } } = {}
	local partOf: { [GuiButton]: BasePart } = {}

	local function addButton(item: Instance)
		if not item:IsA("GuiButton") or partOf[item] then
			return
		end
		local surface = item:FindFirstAncestorOfClass("SurfaceGui") :: SurfaceGui?
		local adornee = surface and surface.Adornee
		if adornee and adornee:IsA("BasePart") then
			local list = buttonsOn[adornee] or {}
			table.insert(list, item)
			buttonsOn[adornee] = list
			partOf[item] = adornee
		end
	end
	playerGui.DescendantAdded:Connect(addButton)
	playerGui.DescendantRemoving:Connect(function(item)
		if not item:IsA("GuiButton") then
			return
		end
		local part = partOf[item]
		if part then
			partOf[item] = nil
			local list = buttonsOn[part]
			local index = list and table.find(list, item)
			if list and index then
				table.remove(list, index)
			end
		end
	end)
	for _, item in playerGui:GetDescendants() do
		addButton(item)
	end

	local prompts: { [ProximityPrompt]: boolean } = {}
	ProximityPromptService.PromptShown:Connect(function(prompt)
		prompts[prompt] = true
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		prompts[prompt] = nil
	end)

	-- The character

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude

	local character: Model? = nil
	local gearParts: { BasePart } = {}

	local function watchCharacter(new: Model)
		character = new
		table.clear(gearParts)
		rayParams.FilterDescendantsInstances = { new }
		runOn = false
		local function collect(item: Instance)
			local gear = new:FindFirstChild("CrewGear")
			if gear and item:IsA("BasePart") and item:IsDescendantOf(gear) then
				table.insert(gearParts, item)
			end
		end
		new.DescendantAdded:Connect(collect)
		-- The space suit comes and goes, and its old parts must not pile up.
		new.DescendantRemoving:Connect(function(item)
			local index = if item:IsA("BasePart") then table.find(gearParts, item) else nil
			if index then
				table.remove(gearParts, index)
			end
		end)
		local gear = new:FindFirstChild("CrewGear")
		if gear then
			for _, item in gear:GetDescendants() do
				collect(item)
			end
		end
	end
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end

	-- Camera state

	local seated = false
	local inRocket = false
	local standingFor = 0
	local distance = FOOT_DISTANCE
	local footDistance = FOOT_DISTANCE -- what the player last chose on foot
	local easing = true
	local speed = START_SPEED
	local falling, landWait = 0, 0
	local phase = 0
	local weight = 0
	local elapsed = 0
	local lightCheck = 0
	local selected: GuiButton? = nil
	local selectAfter = 0

	local function setZoom(value: number)
		-- Keep minimum <= maximum at every step.
		if value > player.CameraMaxZoomDistance then
			player.CameraMaxZoomDistance = value
			player.CameraMinZoomDistance = value
		else
			player.CameraMinZoomDistance = value
			player.CameraMaxZoomDistance = value
		end
	end

	local function setSeated(value: boolean, rocket: boolean)
		if not seated and not easing then
			footDistance = distance
		end
		seated = value
		inRocket = rocket
		easing = true
	end

	player.CameraMode = Enum.CameraMode.Classic
	setZoom(FOOT_DISTANCE)

	local function shown(button: GuiButton): boolean
		local current: Instance? = button
		while current and current:IsA("GuiObject") do
			if not current.Visible then
				return false
			end
			current = current.Parent
		end
		return current ~= nil and current:IsA("SurfaceGui") and current.Enabled
	end

	-- The screen button under the centre dot.
	local function lookedAt(camera: Camera): GuiButton?
		local from = camera.CFrame
		local hit = Workspace:Raycast(from.Position, from.LookVector * (REACH + distance), rayParams)
		if not hit then
			return nil
		end
		local part = hit.Instance :: BasePart
		local list = buttonsOn[part]
		if not list then
			return nil
		end
		local at = part.CFrame:PointToObjectSpace(hit.Position)
		local normal = part.CFrame:VectorToObjectSpace(hit.Normal)
		local size = part.Size
		for _, button in list do
			local surface = button:FindFirstAncestorOfClass("SurfaceGui") :: SurfaceGui?
			if not surface or not button.Active or not shown(button) then
				continue
			end
			local across: number
			if surface.Face == Enum.NormalId.Back and normal.Z > 0.7 then
				across = at.X + size.X / 2
			elseif surface.Face == Enum.NormalId.Front and normal.Z < -0.7 then
				across = size.X / 2 - at.X
			else
				continue
			end
			local x = across * surface.PixelsPerStud
			local y = (size.Y / 2 - at.Y) * surface.PixelsPerStud
			local corner, span = button.AbsolutePosition, button.AbsoluteSize
			if x >= corner.X and x <= corner.X + span.X and y >= corner.Y and y <= corner.Y + span.Y then
				return button
			end
		end
		return nil
	end

	local function promptAtCentre(camera: Camera): boolean
		local centre = camera.ViewportSize / 2
		for prompt in prompts do
			local parent = prompt.Parent
			local position: Vector3? = nil
			if parent and parent:IsA("BasePart") then
				position = parent.Position
			elseif parent and parent:IsA("Attachment") then
				position = parent.WorldPosition
			end
			if position then
				local point, visible = camera:WorldToViewportPoint(position)
				if visible and (Vector2.new(point.X, point.Y) - centre).Magnitude < 90 then
					return true
				end
			end
		end
		return false
	end

	local function deselect()
		if selected then
			if GuiService.SelectedObject == selected then
				GuiService.SelectedObject = nil
			end
			selected = nil
		end
	end

	-- Moving the left stick must walk, not move between buttons.
	UserInputService.InputChanged:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Thumbstick1 and input.Position.Magnitude > 0.3 then
			selectAfter = os.clock() + 0.4
			deselect()
		end
	end)

	local function cullHelmetLights(camera: Camera)
		for _, other in Players:GetPlayers() do
			local model = other.Character
			local gear = model and model:FindFirstChild("CrewGear")
			local light = gear and gear:FindFirstChild("CrewLight", true)
			if model and light and light:IsA("PointLight") then
				light.Enabled = other ~= player
					and (model:GetPivot().Position - camera.CFrame.Position).Magnitude <= HELMET_LIGHT_RANGE
			end
		end
	end

	local function update(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		dt = math.min(dt, 1 / 15)
		elapsed += dt
		lightCheck -= dt
		if lightCheck <= 0 then
			lightCheck = HELMET_CHECK_SECONDS
			cullHelmetLights(camera)
		end
		if lamp.Parent ~= camera then
			lamp.Parent = camera
		end

		local body = character
		local humanoid = body and body:FindFirstChildOfClass("Humanoid")
		local root = body and body:FindFirstChild("HumanoidRootPart")
		if not humanoid or not root or not root:IsA("BasePart") then
			return
		end
		local reduced = GuiService.ReducedMotionEnabled

		local seat = humanoid.SeatPart
		if seat and seat.Name == "ChairSeat" then
			seat = nil -- a chair in the hall: the same camera as on foot
		end
		if seat then
			standingFor = 0
			local rocket = seat.Name == "CrewSeat"
			if not seated or rocket ~= inRocket then
				setSeated(true, rocket)
			end
		elseif seated then
			standingFor += dt
			if standingFor >= STAND_DELAY or humanoid.Health <= 0 then
				setSeated(false, false)
			end
		end

		-- Ease to the right distance, then let the player zoom while on foot.
		-- Aboard the ship the camera moves in close, to read the console.
		if easing then
			local goal = if not seated then footDistance elseif inRocket then FIRST_PERSON else CAR_DISTANCE
			local step = if reduced then 1 else 1 - math.exp(-6 * dt)
			distance += (goal - distance) * step
			if math.abs(goal - distance) < 0.05 then
				distance = goal
				easing = false
			end
			setZoom(distance)
			if not easing and not seated then
				player.CameraMinZoomDistance = FIRST_PERSON
				player.CameraMaxZoomDistance = FOOT_FURTHEST
			end
		elseif not seated then
			distance = (camera.CFrame.Position - camera.Focus.Position).Magnitude
		end
		local firstPerson = distance < 1

		-- Walking and running
		local moving = humanoid.MoveDirection.Magnitude > 0.1
		local running = moving and not seated and (runOn or runHold:GetState() == true)
		if moving and not seated then
			-- Something heavy in both hands (server/Hazards.luau).
			local burden = math.min((player:GetAttribute("Burden") or 1) :: number, (player:GetAttribute("Wade") or 1) :: number)
			local goal = (if running then RUN_SPEED * ((player:GetAttribute("RunBoost") or 1) :: number) else WALK_SPEED) * burden
			speed = if speed < goal then math.min(speed + SPEED_UP * dt, goal) else math.max(speed - SPEED_UP * dt, goal)
		else
			speed = math.max(speed - EASE_DOWN * dt, START_SPEED)
		end
		-- A landing takes the pace out of you, the more the higher it was, and there is
		-- no hopping on from it. Only the wish to jump is dropped: JumpHeight is the
		-- car's, the truck's and the rocket's to change.
		landWait -= dt
		if seated or humanoid.Sit then
			falling, landWait = 0, 0
		elseif humanoid.FloorMaterial == Enum.Material.Air then
			falling = math.max(falling, -root.AssemblyLinearVelocity.Y)
		elseif falling > 0 then
			local hard = math.clamp((falling - LAND_SOFT) / (LAND_HARD - LAND_SOFT), 0, 1)
			if hard > 0 then
				speed = math.max(speed * (1 - LAND_SLOW * hard), START_SPEED)
				landWait = LAND_WAIT
			end
			falling = 0
		end
		if landWait > 0 then
			humanoid.Jump = false
		end
		if not seated then
			if math.abs(humanoid.WalkSpeed - speed) > 0.05 then
				humanoid.WalkSpeed = speed
			end
			if humanoid.UseJumpPower then
				humanoid.UseJumpPower = false
				humanoid.JumpHeight = JUMP_HEIGHT
			end
		end

		-- Head sway and footsteps
		local velocity = root.AssemblyLinearVelocity
		local flat = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		local walking = not seated and flat > 1 and humanoid.FloorMaterial ~= Enum.Material.Air
		weight += ((if walking then 1 else 0) - weight) * (1 - math.exp(-7 * dt))
		if walking then
			phase = (phase + dt * flat * 0.55) % (math.pi * 2)
		end
		local offset = Vector3.zero
		if seated then
			offset = Vector3.new(0, 1.5, 0)
		elseif not firstPerson then
			-- Along the camera's right, whichever way the body is facing. It
			-- closes up as the player zooms in.
			local aside = SHOULDER * math.clamp((distance - 1) / 5, 0, 1)
			offset = root.CFrame:VectorToObjectSpace(camera.CFrame.RightVector * aside) + Vector3.new(0, 0.7, 0)
		elseif not reduced then
			local breathe = math.sin(elapsed * 1.4) * 0.012
			local drift = math.sin(elapsed * 0.7) * 0.012
			offset = Vector3.new(drift + math.sin(phase) * 0.035 * weight, breathe + math.sin(phase * 2) * 0.055 * weight, 0)
		end
		humanoid.CameraOffset = offset

		local wide = running and flat > WALK_SPEED and not reduced
		local view = if wide then RUN_FIELD_OF_VIEW else FIELD_OF_VIEW
		if seated and not inRocket and not reduced then
			view += (RIDE_FIELD_OF_VIEW - FIELD_OF_VIEW) * math.clamp(flat / 120, 0, 1.4)
		end
		-- The driver's lens is the car's (CarCamera.luau).
		if not CarCamera.isOn() then
			camera.FieldOfView += (view - camera.FieldOfView) * (1 - math.exp(-5 * dt))
		end

		-- Own helmet must not block the view.
		local headPart = body and body:FindFirstChild("Head")
		local near = headPart ~= nil
			and headPart:IsA("BasePart")
			and (camera.CFrame.Position - headPart.Position).Magnitude < 2
		local hidden = if near then 1 else 0
		for _, p in gearParts do
			p.LocalTransparencyModifier = hidden
		end

		if beam.Enabled then
			local at = camera.CFrame
			-- In third person, shine from the head, not from behind.
			local head = body and body:FindFirstChild("Head")
			local origin = if firstPerson or not head or not head:IsA("BasePart") then at.Position else head.Position
			lamp.CFrame = at.Rotation + origin + at.LookVector * (if firstPerson then 0.5 else 1.3)
		end

		-- Centre dot
		local preferred = UserInputService.PreferredInput
		local touch = preferred == Enum.PreferredInput.Touch
		local alive = humanoid.Health > 0
		-- A mini game is open and wants the pointer (CrisisHud.luau).
		local inPanel = player:GetAttribute("InPanel") == true
		local canPress = touch and not seated and alive and not inPanel and player:GetAttribute("InScene") ~= true
		runButton.Visible = canPress
		runButton.BackgroundColor3 = if runOn then WHITE else INK
		runButton.TextColor3 = if runOn then INK else WHITE
		local isPad = preferred == Enum.PreferredInput.Gamepad
		local hasDot = if touch
			then firstPerson
			elseif isPad then firstPerson or not seated
			else not UserInputService.MouseIconEnabled and (firstPerson or not seated)
		local aiming = alive and not inPanel and player:GetAttribute("InScene") ~= true and hasDot
		-- A gun over the shoulder has a dot of its own (Sidearm.luau).
		dot.Visible = aiming and (firstPerson or Gunplay.GUNS[player:GetAttribute("InHand") :: any] == nil)

		local button = if aiming then lookedAt(camera) else nil
		local active = button ~= nil or (aiming and promptAtCentre(camera))
		dot.BackgroundTransparency = if active then 0 else 0.5
		dot.Size = if active then UDim2.fromOffset(5, 5) else UDim2.fromOffset(3, 3)

		-- A gamepad has no pointer: pick the button under the dot so A presses it.
		if isPad and button and os.clock() >= selectAfter then
			if GuiService.SelectedObject ~= button then
				selected = button
				GuiService.SelectedObject = button
			end
		else
			deselect()
		end
	end

	RunService:BindToRenderStep("CrewView", Enum.RenderPriority.Camera.Value - 1, update)
end

return View
