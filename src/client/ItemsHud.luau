--!strict
-- Shows what this player is carrying, and asks the server to drop it. It never
-- says what anything is for. Nothing here runs every frame.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local CYAN = Color3.fromRGB(110, 225, 255)
local WHITE = Color3.fromRGB(235, 245, 255)
local INK = Color3.fromRGB(10, 13, 18)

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

	local chips: { TextLabel } = {}
	for index = 1, 2 do
		-- Narrow enough to sit between the car's touch buttons, and high enough
		-- to clear its keyboard help.
		local chip = words(screen, UDim2.new(0.5, (index - 1.5) * 126, 1, -72), UDim2.fromOffset(120, 30), 14)
		dress(chip, UDim.new(0, 4))
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 14
		limit.Parent = chip
		chip.TextScaled = true
		chip.Visible = false
		chips[index] = chip
	end
	local hint = words(screen, UDim2.new(0.5, 0, 1, -54), UDim2.fromOffset(240, 16), 12)
	hint.TextColor3 = CYAN
	local notice = words(screen, UDim2.new(0.5, 0, 1, -108), UDim2.fromOffset(240, 20), 15)
	notice.Visible = false

	-- Sits below the light button, clear of the jump button and the car's controls.
	local button = Instance.new("TextButton")
	button.Name = "DROP"
	button.Text = "DROP"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.new(1, -200, 1, -188)
	button.Size = UDim2.fromOffset(58, 58)
	button.TextColor3 = WHITE
	button.TextSize = 13
	button.Font = Enum.Font.GothamMedium
	button.Visible = false
	dress(button, UDim.new(1, 0))
	button.Parent = screen
	screen.Parent = playerGui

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

	local function refresh()
		local names: { string } = {}
		local shared = player:GetAttribute("Carrying")
		if type(shared) == "string" then
			names = HttpService:JSONDecode(shared)
		end
		count = #names
		for index, chip in chips do
			local name = names[index]
			chip.Visible = name ~= nil
			chip.Text = name or ""
		end
		-- One thing sits in the middle.
		chips[1].Position = UDim2.new(0.5, if count == 1 then 0 else -63, 1, -72)

		local preferred = UserInputService.PreferredInput
		local isTouch = preferred == Enum.PreferredInput.Touch
		button.Visible = isTouch and count > 0
		hint.Visible = not isTouch and count > 0
		hint.Text = if preferred == Enum.PreferredInput.Gamepad then "D-PAD DOWN: DROP" else "X: DROP"
	end

	player:GetAttributeChangedSignal("Carrying"):Connect(refresh)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	refresh()

	local shown = 0
	remote.OnClientEvent:Connect(function(message: unknown)
		if message ~= "Full" then
			return
		end
		shown += 1
		local mine = shown
		notice.Text = "Your hands are full."
		notice.Visible = true
		task.delay(1.8, function()
			if shown == mine then
				notice.Visible = false
			end
		end)
	end)
end

return ItemsHud
