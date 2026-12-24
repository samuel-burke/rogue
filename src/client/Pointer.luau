--!strict
-- Who has the mouse: the view, or a pointer to click with. On foot and in a seat the
-- mouse turns the view and there is no arrow, as in any game in first or third person.
-- Roblox's own way, holding the right button to look, is what makes a game feel like
-- Roblox. A gamepad and a thumb have nothing to do with any of this.
--
-- The pointer comes back by itself whenever something is there to be clicked: any
-- button or text box on the screen that can be seen. So a new panel needs nothing from
-- here. A button that also has a key of its own says so with the attribute `Keyed`, and
-- then the view keeps the mouse. What is not on the screen but in the world asks with
-- `Pointer.want`. When in doubt there is a pointer. Left Alt always gives one.
--
-- `PointerWhy` on the local player says why there is one, to look up in Studio.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LOOK_EVERY = 0.1 -- seconds between looks at the buttons

local player = Players.LocalPlayer
local Pointer = {}

-- False is how it was: a pointer on foot, and the view turns with the right button.
Pointer.MOUSE_LOOK = true

-- "Look": the mouse turns the view. "Point": there is an arrow. "Hide": a film, with
-- nothing to turn and nothing to click. "Off": no mouse.
export type State = "Look" | "Point" | "Hide" | "Off"

local state: State = "Off"
local wanted: { [string]: boolean } = {} -- who asks for the pointer
local lookers: { [string]: boolean } = {} -- who needs the view, also with MOUSE_LOOK off
local pressable: { [Instance]: boolean } = {}
local isTyping, isAway, isAltDown, isRightDown = false, false, false, false
local shown: string? = nil -- a button on the screen now
local lookAt = 0
local modal: TextButton? = nil

-- Asks for the pointer, or lets go of it.
function Pointer.want(who: string, isWanted: boolean)
	wanted[who] = if isWanted then true else nil
end

-- Asks for the view to follow the mouse, as a gun does. Only counts while nothing needs
-- the pointer.
function Pointer.look(who: string, isWanted: boolean)
	lookers[who] = if isWanted then true else nil
end

-- True while the mouse turns the view.
function Pointer.isLooking(): boolean
	return state == "Look"
end

-- Is this one really there to be pressed? The pretend Roblox of the tests has no
-- GuiButton to ask IsA of, so by name.
local function isPressable(item: Instance): boolean
	return item.ClassName == "TextButton" or item.ClassName == "ImageButton" or item.ClassName == "TextBox"
end

local function isOnScreen(item: any): boolean
	if item:GetAttribute("Keyed") == true or item.Active == false then
		return false
	end
	local current: any = item
	while current and not current:IsA("ScreenGui") do
		if current:IsA("BillboardGui") or current:IsA("SurfaceGui") or current.Visible == false then
			return false
		end
		current = current.Parent
	end
	return current ~= nil and current.Enabled ~= false and current.Parent ~= nil
end

local function findButton(): string?
	for item in pressable do
		if isOnScreen(item) then
			return item.Name
		end
	end
	-- Roblox's own console (F9) is all buttons.
	local ok, isOpen = pcall(function()
		return StarterGui:GetCore("DevConsoleVisible")
	end)
	return if ok and isOpen == true then "Console" else nil
end

local function isChatting(): boolean
	local ok, isIn = pcall(function()
		local bar: any = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
		return bar ~= nil and bar.IsFocused
	end)
	return ok and isIn == true
end

-- What needs the pointer now, if anything.
local function why(): string?
	if GuiService.MenuIsOpen == true then
		return "RobloxMenu"
	elseif isAway then
		return "Away"
	elseif isAltDown then
		return "Alt"
	elseif isTyping or UserInputService:GetFocusedTextBox() ~= nil or isChatting() then
		return "Typing"
	elseif player:GetAttribute("InPanel") == true then
		return "InPanel"
	elseif player:GetAttribute("InMenu") == true then
		return "InMenu"
	elseif next(wanted) then
		return next(wanted)
	end
	return shown
end

local function isFirstPerson(): boolean
	local camera = Workspace.CurrentCamera
	return camera ~= nil and camera.Focus ~= nil and (camera.CFrame.Position - camera.Focus.Position).Magnitude < 1
end

local function isFilm(): boolean
	local camera = Workspace.CurrentCamera
	return player:GetAttribute("InScene") == true or (camera ~= nil and camera.CameraType == Enum.CameraType.Scriptable)
end

local function setArrow(isOn: boolean)
	if UserInputService.MouseIconEnabled ~= isOn then
		UserInputService.MouseIconEnabled = isOn
	end
end

local function step()
	local before = state
	local preferred = UserInputService.PreferredInput
	local reason: string? = nil
	if preferred == Enum.PreferredInput.Gamepad or preferred == Enum.PreferredInput.Touch then
		state = "Off"
	else
		local clock = os.clock()
		if clock >= lookAt then
			lookAt = clock + LOOK_EVERY
			shown = if Pointer.MOUSE_LOOK then findButton() else nil
		end
		reason = why()
		if reason then
			state = "Point"
		elseif Pointer.MOUSE_LOOK and isFilm() then
			state = "Hide"
		elseif Pointer.MOUSE_LOOK or next(lookers) then
			state = "Look"
		else
			state = "Point"
		end
	end

	-- Roblox's camera has had its say this frame. It holds the mouse in first person,
	-- and with the right button down, which goes on working while there is a pointer.
	if state == "Look" then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	elseif before == "Look" then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	elseif reason and not isRightDown and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	-- For a thumb and a gamepad as it always was: Roblox draws them no arrow.
	setArrow(if state == "Look" or state == "Hide" then false elseif reason then true else not isFirstPerson())
	-- The way Roblox means it to be freed in first person.
	if modal then
		modal.Visible = reason ~= nil and isFirstPerson()
	end
	if player:GetAttribute("PointerWhy") ~= reason then
		player:SetAttribute("PointerWhy", reason)
	end
end

local started = false
function Pointer.start()
	if started then
		return
	end
	started = true
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "PointerFree"
	gui.ResetOnSpawn = false
	local free = Instance.new("TextButton")
	free.Name = "Free"
	free.Text = ""
	free.BackgroundTransparency = 1
	free.Size = UDim2.fromOffset(1, 1)
	free.Selectable = false
	free.Modal = true
	free.Visible = false
	free:SetAttribute("Keyed", true)
	free.Parent = gui
	gui.Parent = playerGui
	modal = free

	playerGui.DescendantAdded:Connect(function(item: Instance)
		if isPressable(item) then
			pressable[item] = true
		end
	end)
	playerGui.DescendantRemoving:Connect(function(item: Instance)
		pressable[item] = nil
	end)
	for _, item in playerGui:GetDescendants() do
		if isPressable(item) then
			pressable[item] = true
		end
	end

	UserInputService.TextBoxFocused:Connect(function()
		isTyping = true
	end)
	UserInputService.TextBoxFocusReleased:Connect(function()
		isTyping = false
	end)
	-- Another window is in front. The mouse is that one's.
	UserInputService.WindowFocusReleased:Connect(function()
		isAway, isAltDown, isRightDown = true, false, false
	end)
	UserInputService.WindowFocused:Connect(function()
		isAway, isAltDown, isRightDown = false, false, false
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.LeftAlt then
			isAltDown = true
			return
		end
		-- A press in the picture means the window is in front, whatever we were told.
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Keyboard then
			isAway = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			isAway, isRightDown = false, true
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.LeftAlt then
			isAltDown = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			isRightDown = false
		end
	end)

	-- After Roblox's camera and before anything of ours that asks (Sidearm.luau).
	RunService:BindToRenderStep("RoguePointer", Enum.RenderPriority.Camera.Value + 1, step)
end

return Pointer
