--!strict
-- Shows what this player is carrying, what each thing is for, and where the one
-- in the hand goes. Asks the server to drop it. Nothing here runs every frame.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local View = require(script.Parent.View)

local CYAN = Color3.fromRGB(110, 225, 255)
local WHITE = Color3.fromRGB(235, 245, 255)
local INK = Color3.fromRGB(10, 13, 18)

local WIDE, GAP = 190, 8
local TALL, SHORT = 56, 28 -- with what it is for, and without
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

	-- One card for each thing: its name, and for a moment what it is for.
	type Chip = { frame: Frame, name: TextLabel, use: TextLabel }
	local chips: { Chip } = {}
	for index = 1, 2 do
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 1)
		frame.Size = UDim2.fromOffset(WIDE, SHORT)
		frame.Visible = false
		dress(frame, UDim.new(0, 5))
		frame.Parent = screen
		local name = words(frame, UDim2.new(0.5, 0, 0, 23), UDim2.new(1, -12, 0, 18), 14)
		name.TextColor3 = CYAN
		name.Font = Enum.Font.GothamBold
		local use = words(frame, UDim2.new(0.5, 0, 1, -3), UDim2.new(1, -12, 0, 28), 12)
		use.TextWrapped = true
		chips[index] = { frame = frame, name = name, use = use }
	end
	local hint = words(screen, UDim2.new(0.5, 0, 1, -14), UDim2.fromOffset(240, 16), 12)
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
	context.Parent = ReplicatedStorage

	local count = 0
	drop.Pressed:Connect(function()
		if count > 0 then
			remote:FireServer()
		end
	end)

	type Thing = { kind: string, title: string, use: string }
	local names: { Thing } = {}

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

	-- Puts the cards along the bottom, or away when something else has the screen.
	local function lay()
		local preferred = UserInputService.PreferredInput
		local isTouch = preferred == Enum.PreferredInput.Touch
		local isUp = not (player:GetAttribute("InPanel") or player:GetAttribute("InScene") or player:GetAttribute("InCar"))
		local isNew = os.clock() < usesUntil
		local base = if isTouch then 8 else 36 -- the drop key goes below
		for index, chip in chips do
			local thing = names[index]
			chip.frame.Visible = isUp and thing ~= nil
			if thing then
				chip.name.Text = thing.title
				chip.use.Text = thing.use
			end
			chip.use.Visible = isNew
			chip.frame.Size = UDim2.fromOffset(WIDE, if isNew then TALL else SHORT)
			chip.frame.Position = UDim2.new(0.5, if #names < 2 then 0 else (index - 1.5) * (WIDE + GAP), 1, -base)
		end
		button.Visible = isUp and isTouch and count > 0
		hint.Visible = isUp and not isTouch and count > 0
		hint.Text = if preferred == Enum.PreferredInput.Gamepad then "D-PAD DOWN  DROP" else "X  DROP"
		notice.Position = UDim2.new(0.5, 0, 1, -base - TALL - 2)
	end

	local function refresh()
		local before = count
		names = {}
		local shared = player:GetAttribute("Carrying")
		if type(shared) == "string" then
			names = HttpService:JSONDecode(shared)
		end
		count = #names
		if count > before then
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
