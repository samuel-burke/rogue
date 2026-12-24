--!strict
-- Hides the default Roblox panels and draws our own interaction prompts.
-- Text chat and the Roblox menu stay: players must be able to talk and report.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.ScreenKit)
local Pointer = require(script.Parent.Pointer)

local WHITE = Color3.fromRGB(235, 245, 255)
local INK = Color3.fromRGB(10, 13, 18)
local FAINT = 0.35 -- how clear the second line is

local HIDDEN = {
	Enum.CoreGuiType.PlayerList,
	Enum.CoreGuiType.Health,
	Enum.CoreGuiType.Backpack,
	Enum.CoreGuiType.EmotesMenu,
}

local player = Players.LocalPlayer

local Hud = {}

type Entry = { gui: BillboardGui, connections: { RBXScriptConnection } }

local function label(parent: Instance, x: number, y: number, w: number, h: number, size: number): TextLabel
	local result = Instance.new("TextLabel")
	result.BackgroundTransparency = 1
	result.Position = UDim2.fromOffset(x, y)
	result.Size = UDim2.fromOffset(w, h)
	result.TextSize = size
	result.TextColor3 = WHITE
	result.TextXAlignment = Enum.TextXAlignment.Left
	result.TextTruncate = Enum.TextTruncate.AtEnd
	result.FontFace = Kit.MEDIUM
	result.Parent = parent
	return result
end

local function keyText(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): string
	if inputType == Enum.ProximityPromptInputType.Touch then
		return "TAP"
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		return (string.gsub(prompt.GamepadKeyCode.Name, "Button", ""))
	end
	local text = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
	return if text ~= "" then text else prompt.KeyboardKeyCode.Name
end

local function build(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType, parent: Instance): Entry?
	local adornee = prompt.Parent
	if not adornee or not (adornee:IsA("BasePart") or adornee:IsA("Attachment") or adornee:IsA("Model")) then
		return nil
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "Prompt"
	gui.Adornee = adornee
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false

	local button = Instance.new("TextButton")
	button.Text = ""
	button.AutoButtonColor = false
	button.Selectable = false
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundColor3 = INK
	button.BackgroundTransparency = 0.45
	button.BorderSizePixel = 0
	button.Parent = gui
	-- With the mouse turning the view, a click in the middle of the picture is the
	-- gun's or the extinguisher's, not the prompt's. That has its key.
	local isClicked = inputType ~= Enum.ProximityPromptInputType.Keyboard or not Pointer.MOUSE_LOOK
	gui.Active = isClicked
	button.Active = isClicked

	local key = label(button, 10, 10, 32, 32, 14)
	key.Text = keyText(prompt, inputType)
	key.TextXAlignment = Enum.TextXAlignment.Center
	local keyStroke = Instance.new("UIStroke")
	keyStroke.Color = WHITE
	keyStroke.Thickness = 1
	keyStroke.Transparency = 0.6
	keyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	keyStroke.Parent = key

	local action = label(button, 52, 8, 158, 20, 16)
	local object = label(button, 52, 28, 158, 16, 13)
	object.TextTransparency = FAINT
	object.TextWrapped = true
	object.TextYAlignment = Enum.TextYAlignment.Top
	-- "NAME: what it is for" reads as the name with its use under it, in full.
	-- The key says the rest, so "Pick up" can go.
	local function words()
		local name, use = string.match(prompt.ObjectText, "^(.-): (.+)$")
		action.Text = name or prompt.ActionText
		object.Text = use or prompt.ObjectText
		local tall = if use then 68 else 52
		object.Size = UDim2.fromOffset(158, if use then 32 else 16)
		gui.Size = UDim2.fromOffset(220, tall)
		gui.SizeOffset = Vector2.new(prompt.UIOffset.X / 220, prompt.UIOffset.Y / tall)
	end
	words()

	-- Fills along the bottom while a prompt is held.
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.fromScale(0, 1)
	bar.Size = UDim2.new(0, 0, 0, 2)
	bar.BackgroundColor3 = WHITE
	bar.BorderSizePixel = 0
	bar.Parent = button

	local holding = false
	button.InputBegan:Connect(function(input)
		local press = input.UserInputType == Enum.UserInputType.Touch
			or (input.UserInputType == Enum.UserInputType.MouseButton1 and prompt.ClickablePrompt)
		if press and input.UserInputState ~= Enum.UserInputState.Change then
			holding = true
			prompt:InputHoldBegin()
		end
	end)
	button.InputEnded:Connect(function(input)
		local press = input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		if press and holding then
			holding = false
			prompt:InputHoldEnd()
		end
	end)

	local connections = {
		prompt:GetPropertyChangedSignal("ActionText"):Connect(words),
		prompt:GetPropertyChangedSignal("ObjectText"):Connect(words),
		prompt.PromptButtonHoldBegan:Connect(function()
			if prompt.HoldDuration > 0 then
				local info = TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear)
				TweenService:Create(bar, info, { Size = UDim2.new(1, 0, 0, 2) }):Play()
			end
		end),
		prompt.PromptButtonHoldEnded:Connect(function()
			TweenService:Create(bar, TweenInfo.new(0.1), { Size = UDim2.new(0, 0, 0, 2) }):Play()
		end),
	}

	gui.Parent = parent
	return { gui = gui, connections = connections }
end

local isQuiet = false

-- The part that must not wait for the menu to close: Roblox's own list of players
-- would stand in it.
function Hud.quiet()
	if isQuiet then
		return
	end
	isQuiet = true
	-- The core panels may not be ready on the first try.
	task.spawn(function()
		for _ = 1, 20 do
			local ok = pcall(function()
				for _, kind in HIDDEN do
					StarterGui:SetCoreGuiEnabled(kind, false)
				end
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, true)
			end)
			if ok then
				break
			end
			task.wait(0.5)
		end
	end)
end

local started = false

function Hud.start()
	if started then
		return
	end
	started = true
	Hud.quiet()

	local playerGui = player:WaitForChild("PlayerGui")
	local entries: { [ProximityPrompt]: Entry } = {}

	local function remove(prompt: ProximityPrompt)
		local entry = entries[prompt]
		if entry then
			entries[prompt] = nil
			for _, connection in entry.connections do
				connection:Disconnect()
			end
			entry.gui:Destroy()
		end
	end

	ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
		if prompt.Style ~= Enum.ProximityPromptStyle.Custom then
			return
		end
		remove(prompt)
		local entry = build(prompt, inputType, playerGui)
		if entry then
			entries[prompt] = entry
		end
	end)
	ProximityPromptService.PromptHidden:Connect(remove)

	local function restyle(item: Instance)
		if item:IsA("ProximityPrompt") then
			item.Style = Enum.ProximityPromptStyle.Custom
		end
	end
	Workspace.DescendantAdded:Connect(restyle)
	for _, item in Workspace:GetDescendants() do
		restyle(item)
	end
end

return Hud
