--!strict
-- Roblox's own chat, made to look like ours: small, narrow letters and hardly any box
-- behind them, low on the left like the words of a film. No speech bubbles over heads.
-- It works as ever: / to write. In the menu it is on the other side, clear of the
-- buttons, and with a thumb it stays at the top, clear of the stick.

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.ScreenKit)

local ChatLook = {}

-- One at a time: a property that this Roblox does not have must not cost the others.
local function dress(class: string, look: { [string]: any })
	local target: any = TextChatService:FindFirstChildOfClass(class)
	if not target then
		return
	end
	for name, value in look do
		pcall(function()
			target[name] = value
		end)
	end
end

local function apply()
	local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local isMenu = Players.LocalPlayer:GetAttribute("InMenu") == true
	dress("BubbleChatConfiguration", { Enabled = false })
	dress("ChatWindowConfiguration", {
		FontFace = Kit.MEDIUM,
		TextSize = 14,
		TextColor3 = Kit.WHITE,
		TextStrokeTransparency = 0.85,
		BackgroundColor3 = Kit.INK,
		BackgroundTransparency = 0.8,
		HeightScale = 0.6, -- of what Roblox gives it
		WidthScale = 0.75,
		HorizontalAlignment = if isMenu and not isTouch then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left,
		VerticalAlignment = if isTouch then Enum.VerticalAlignment.Top else Enum.VerticalAlignment.Bottom,
	})
	dress("ChatInputBarConfiguration", {
		FontFace = Kit.MEDIUM,
		TextSize = 14,
		TextColor3 = Kit.WHITE,
		PlaceholderColor3 = Kit.DIM,
		TextStrokeTransparency = 1,
		BackgroundColor3 = Kit.INK,
		BackgroundTransparency = 0.75,
	})
end

local started = false
function ChatLook.start()
	if started then
		return
	end
	started = true
	apply()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(apply)
	Players.LocalPlayer:GetAttributeChangedSignal("InMenu"):Connect(apply)
	-- They may come in after us.
	TextChatService.ChildAdded:Connect(apply)
end

return ChatLook
