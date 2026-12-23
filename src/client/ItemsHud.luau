--!strict
-- The hotbar: three slots with a picture of what is in each. A number key or a
-- tap puts that one in the hand. Also what a thing is for, and where the one in
-- the hand goes. Nothing here runs every frame.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ItemKinds = require(ReplicatedStorage.Shared.ItemKinds)
local View = require(script.Parent.View)

local CYAN = Color3.fromRGB(110, 225, 255)
local WHITE = Color3.fromRGB(235, 245, 255)
local INK = Color3.fromRGB(10, 13, 18)

local SLOT, GAP = 60, 6
local USE_SECONDS = 6 -- how long a new thing says what it is for

local player = Players.LocalPlayer

local ItemsHud = {}

local function dress(target: GuiObject, radius: UDim)
	target.BackgroundColor3 = INK
	target.BackgroundTransparency = 0.35
	target.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = target
	local stroke = Instance.new("UIStroke")
	stroke.Color = CYAN
	stroke.Thickness = 1
	stroke.Transparency = 0.45
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = target
end

local function words(parent: Instance, position: UDim2, size: UDim2, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextSize = textSize
	label.TextColor3 = WHITE
	label.TextStrokeTransparency = 0.6
	label.Parent = parent
	return label
end

local started = false

function ItemsHud.start()
	if started then
		return
	end
	started = true

	local playerGui = player:WaitForChild("PlayerGui")
	local remote = ReplicatedStorage:WaitForChild("ItemsDrop") :: RemoteEvent

	local screen = Instance.new("ScreenGui")
	screen.Name = "ItemsGui"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 2

	-- The slots. An empty one stays in its place, so a number never moves.
	type Slot = { button: TextButton, stroke: UIStroke, view: ViewportFrame, kind: string }
	local bar = Instance.new("Frame")
	bar.Name = "Hotbar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.BackgroundTransparency = 1
	bar.Size = UDim2.fromOffset(ItemKinds.Slots * (SLOT + GAP) - GAP, SLOT)
	bar.Visible = false
	bar.Parent = screen
	local slots: { Slot } = {}
	for index = 1, ItemKinds.Slots do
		local slot = Instance.new("TextButton")
		slot.Name = "Slot" .. index
		slot.Text = ""
		slot.AutoButtonColor = false
		slot.Selectable = false
		slot.Position = UDim2.fromOffset((index - 1) * (SLOT + GAP), 0)
		slot.Size = UDim2.fromOffset(SLOT, SLOT)
		dress(slot, UDim.new(0, 6))
		slot.Parent = bar
		local view = Instance.new("ViewportFrame")
		view.BackgroundTransparency = 1
		view.Size = UDim2.new(1, -8, 1, -8)
		view.Position = UDim2.fromOffset(4, 4)
		view.Ambient = Color3.fromRGB(150, 155, 165)
		view.LightColor = Color3.fromRGB(255, 250, 240)
		view.LightDirection = Vector3.new(-1, -2, -1)
		view.Parent = slot
		local number = words(slot, UDim2.new(0, 10, 0, 18), UDim2.fromOffset(16, 16), 12)
		number.Text = tostring(index)
		number.TextColor3 = CYAN
		number.ZIndex = 2
		slots[index] = { button = slot, stroke = slot:FindFirstChildOfClass("UIStroke") :: UIStroke, view = view, kind = "" }
	end
	local name = words(screen, UDim2.new(0.5, 0, 1, 0), UDim2.fromOffset(320, 18), 15)
	name.Font = Enum.Font.GothamBold
	name.TextColor3 = CYAN
	local use = words(screen, UDim2.new(0.5, 0, 1, 0), UDim2.fromOffset(320, 16), 13)
	local hint = words(screen, UDim2.new(0.5, 0, 1, -14), UDim2.fromOffset(70, 16), 12)
	hint.AnchorPoint = Vector2.new(0, 1)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextColor3 = CYAN
	local notice = words(screen, UDim2.new(0.5, 0, 1, -94), UDim2.fromOffset(360, 18), 15)
	notice.Visible = false

	-- Sits beside the light button, clear of the jump button (View.luau).
	local button = Instance.new("TextButton")
	button.Name = "DROP"
	button.Text = "DROP"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Size = UDim2.fromOffset(58, 58)
	button.TextColor3 = WHITE
	button.TextSize = 13
	button.Font = Enum.Font.GothamMedium
	button.Visible = false
	dress(button, UDim.new(1, 0))
	button.Parent = screen
	screen.Parent = playerGui
	View.placeThumb(screen, button, "DROP")

	local context = Instance.new("InputContext")
	context.Name = "Items"
	context.Priority = 900
	context.Sink = false
	local drop = Instance.new("InputAction")
	drop.Name = "Drop"
	drop.Type = Enum.InputActionType.Bool
	for _, key in { Enum.KeyCode.X, Enum.KeyCode.DPadDown } do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = drop
	end
	local touch = Instance.new("InputBinding")
	touch.UIButton = button
	touch.Parent = drop
	drop.Parent = context
	-- The numbers, and left and right on a pad.
	local function press(title: string, key: Enum.KeyCode, act: () -> ())
		local action = Instance.new("InputAction")
		action.Name = title
		action.Type = Enum.InputActionType.Bool
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
		action.Parent = context
		action.Pressed:Connect(act)
	end
	context.Parent = ReplicatedStorage

	local count = 0
	drop.Pressed:Connect(function()
		if count > 0 and not (player:GetAttribute("InPanel") or player:GetAttribute("InScene") or player:GetAttribute("InCar")) then
			remote:FireServer()
		end
	end)

	type Thing = { kind: string, title: string, use: string, slot: number }
	local names: { Thing } = {}

	-- A mini game has the number keys to itself, and so do a seat and a scene.
	local function isFree(): boolean
		return not (player:GetAttribute("InPanel") or player:GetAttribute("InScene") or player:GetAttribute("InCar"))
	end
	local function choose(slot: number)
		if isFree() and names[1] and names[1].slot ~= slot then
			for _, thing in names do
				if thing.slot == slot then
					remote:FireServer(slot)
				end
			end
		end
	end
	local function turn(by: number)
		local first = names[1]
		for step = 1, ItemKinds.Slots - 1 do
			for _, thing in names do
				if first and thing.slot == (first.slot - 1 + by * step) % ItemKinds.Slots + 1 then
					choose(thing.slot)
					return
				end
			end
		end
	end
	for index, key in { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three } do
		press("Slot" .. index, key, function()
			choose(index)
		end)
		slots[index].button.Activated:Connect(function()
			choose(index)
		end)
	end
	press("Before", Enum.KeyCode.DPadLeft, function()
		turn(-1)
	end)
	press("After", Enum.KeyCode.DPadRight, function()
		turn(1)
	end)

	-- The thing itself, seen from a little above.
	local function picture(slot: Slot, kind: string)
		if slot.kind == kind then
			return
		end
		slot.kind = kind
		slot.view:ClearAllChildren()
		local info = ItemKinds.Kinds[kind]
		if not info then
			return
		end
		local model = Instance.new("Model")
		for _, spec in info.pieces do
			local p = Instance.new("Part")
			p.Size = spec.size
			p.CFrame = spec.at
			p.Color = spec.color
			p.Material = Enum.Material.SmoothPlastic
			if spec.shape then
				p.Shape = spec.shape
			end
			p.Parent = model
		end
		model.Parent = slot.view
		local middle, size = model:GetBoundingBox()
		local camera = Instance.new("Camera")
		camera.FieldOfView = 30
		camera.CFrame = CFrame.lookAt(middle.Position + Vector3.new(0.55, 0.75, 1).Unit * size.Magnitude * 1.75, middle.Position)
		camera.Parent = slot.view
		slot.view.CurrentCamera = camera
	end

	-- Where the thing in the hand goes: a small tag on the nearest place.
	local pointer = Instance.new("BillboardGui")
	pointer.Name = "ItemPointer"
	pointer.AlwaysOnTop = true
	pointer.ResetOnSpawn = false
	pointer.Size = UDim2.fromOffset(150, 40)
	pointer.StudsOffsetWorldSpace = Vector3.new(0, 1.6, 0)
	pointer.Enabled = false
	local tag = Instance.new("TextLabel")
	tag.Size = UDim2.fromScale(1, 1)
	tag.BackgroundTransparency = 1
	tag.Font = Enum.Font.GothamBold
	tag.TextSize = 13
	tag.TextColor3 = CYAN
	tag.TextStrokeTransparency = 0.4
	tag.Parent = pointer
	pointer.Parent = playerGui

	local function point()
		local thing = names[1]
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local best: BasePart?, nearest = nil, math.huge
		if thing and root and root:IsA("BasePart") and not player:GetAttribute("InPanel") and not player:GetAttribute("InScene") then
			for _, spot in CollectionService:GetTagged("ItemUse") do
				if spot:IsA("BasePart") and spot:GetAttribute("Kind") == thing.kind then
					local distance = (spot.Position - root.Position).Magnitude
					if distance < nearest then
						best, nearest = spot, distance
					end
				end
			end
		end
		pointer.Adornee = best
		pointer.Enabled = best ~= nil and nearest > 6
		if best then
			tag.Text = `{thing.title}  {math.round(nearest)}`
		end
	end

	-- Fitting a kit is only offered to somebody who has one.
	local function offerKit()
		local hasKit = false
		for _, thing in names do
			hasKit = hasKit or thing.kind == "RepairKit"
		end
		for _, prompt in CollectionService:GetTagged("KitPrompt") do
			if prompt:IsA("ProximityPrompt") then
				prompt.Enabled = hasKit
			end
		end
	end

	local usesUntil = 0

	-- Puts the bar along the bottom, or away when something else has the screen.
	local function lay()
		local preferred = UserInputService.PreferredInput
		local isTouch = preferred == Enum.PreferredInput.Touch
		local isUp = isFree() and count > 0
		local isNew = os.clock() < usesUntil
		local base = if isTouch then 6 else 12
		bar.Visible = isUp
		bar.Position = UDim2.new(0.5, 0, 1, -base)
		local inHand = names[1]
		for index, slot in slots do
			local mine: Thing? = nil
			for _, thing in names do
				if thing.slot == index then
					mine = thing
				end
			end
			picture(slot, if mine then mine.kind else "")
			local isHeld = mine ~= nil and mine == inHand
			slot.stroke.Thickness = if isHeld then 2.5 else 1
			slot.stroke.Transparency = if isHeld then 0 elseif mine then 0.45 else 0.8
			slot.button.BackgroundTransparency = if isHeld then 0.15 elseif mine then 0.4 else 0.7
		end
		name.Visible = isUp and isNew
		use.Visible = isUp and isNew
		if inHand then
			name.Text = inHand.title
			use.Text = inHand.use
		end
		use.Position = UDim2.new(0.5, 0, 1, -base - SLOT - 6)
		name.Position = UDim2.new(0.5, 0, 1, -base - SLOT - 23)
		button.Visible = isUp and isTouch
		hint.Visible = isUp and not isTouch
		hint.Position = UDim2.new(0.5, bar.Size.X.Offset / 2 + 10, 1, -base - SLOT / 2 + 8)
		hint.Text = if preferred == Enum.PreferredInput.Gamepad then "DOWN  DROP" else "X  DROP"
		notice.Position = UDim2.new(0.5, 0, 1, -base - SLOT - 44)
	end

	local function refresh()
		local before, was = count, names[1]
		names = {}
		local shared = player:GetAttribute("Carrying")
		if type(shared) == "string" then
			names = HttpService:JSONDecode(shared)
		end
		count = #names
		local now = names[1]
		if count > before or (now and (not was or was.slot ~= now.slot or was.kind ~= now.kind)) then
			usesUntil = os.clock() + USE_SECONDS
			task.delay(USE_SECONDS + 0.1, lay)
		end
		offerKit()
		lay()
	end

	task.spawn(function()
		while true do
			task.wait(0.25)
			if #names > 0 or pointer.Enabled then
				point()
			end
		end
	end)
	CollectionService:GetInstanceAddedSignal("KitPrompt"):Connect(offerKit)
	player:GetAttributeChangedSignal("Carrying"):Connect(refresh)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(lay)
	for _, name in { "InPanel", "InScene", "InCar" } do
		player:GetAttributeChangedSignal(name):Connect(lay)
	end
	refresh()

	local shown = 0
	remote.OnClientEvent:Connect(function(message: unknown)
		if type(message) ~= "string" then
			return
		end
		shown += 1
		local mine = shown
		notice.Text = message
		notice.Visible = true
		task.delay(1.8, function()
			if shown == mine then
				notice.Visible = false
			end
		end)
	end)
end

return ItemsHud
