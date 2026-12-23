--!strict
-- THE BOMB. It wears a face and has four pads. The book at the other console
-- shows every face with its pad. One player describes, the other hunts.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

type Face = { eyes: number, top: number, mouth: number, head: number }

local W, H = 520, 270
local SKIN = Color3.fromRGB(226, 206, 150)
local EDGE = Color3.fromRGB(150, 120, 70)
local DARK = Color3.fromRGB(28, 24, 26)
local CASE = Color3.fromRGB(44, 47, 54)
local CASE_EDGE = Color3.fromRGB(95, 102, 114)
local PAPER = Color3.fromRGB(222, 215, 196)
local HAIR = Color3.fromRGB(120, 52, 34)
local WHITE = Color3.new(1, 1, 1)
-- A colour and a shape each, so colour is never the only way to tell.
local SIGNS = {
	Color3.fromRGB(225, 60, 50),
	Color3.fromRGB(50, 120, 245),
	Color3.fromRGB(235, 165, 30),
	Color3.fromRGB(40, 165, 95),
}
local SHAKE_SECONDS = 0.5

local KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
}

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

-- A block set by its middle.
local function bit(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, turn: number, radius: number): Frame
	local f = Kit.frame(parent, x, y, w, h, color)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Rotation = turn
	f.ZIndex = 4
	if radius > 0 then
		round(f, radius)
	end
	return f
end

-- Circle, square, diamond, cross.
local function sign(parent: Instance, x: number, y: number, size: number, pad: number)
	local color = SIGNS[pad]
	if pad == 1 then
		bit(parent, x, y, size, size, color, 0, size / 2)
	elseif pad == 2 then
		bit(parent, x, y, size * 0.9, size * 0.9, color, 0, 0)
	elseif pad == 3 then
		bit(parent, x, y, size * 0.76, size * 0.76, color, 45, 0)
	else
		bit(parent, x, y, size, size * 0.34, color, 0, 0)
		bit(parent, x, y, size * 0.34, size, color, 0, 0)
	end
end

-- Draws a face in a square of `size`. Everything below is out of 100.
local function drawFace(parent: Instance, x: number, y: number, size: number, face: Face): Frame
	local holder = Kit.frame(parent, x, y, size, size, SKIN, 1)
	holder.ZIndex = 3
	local u = size / 100
	local function put(px: number, py: number, w: number, h: number, color: Color3, turn: number, radius: number)
		bit(holder, px * u, py * u, w * u, h * u, color, turn, radius * u)
	end

	local crown = if face.head == 1 then 29 elseif face.head == 2 then 31 else 39
	if face.top == 1 then
		-- Horns, tucked behind the head.
		put(33, crown, 9, 32, HAIR, -24, 4)
		put(67, crown, 9, 32, HAIR, 24, 4)
	elseif face.top == 3 then
		put(50, crown - 6, 4, 24, DARK, 0, 0)
		put(50, crown - 19, 14, 14, HAIR, 0, 7)
	elseif face.top == 4 then
		for index = -1, 1 do
			put(50 + index * 14, crown - 1, 8, 26, HAIR, index * 16, 3)
		end
	end
	if face.head == 1 then
		put(50, 60, 66, 66, EDGE, 0, 33)
		put(50, 60, 62, 62, SKIN, 0, 31)
	elseif face.head == 2 then
		put(50, 60, 66, 62, EDGE, 0, 5)
		put(50, 60, 62, 58, SKIN, 0, 4)
	else
		put(50, 63, 90, 50, EDGE, 0, 25)
		put(50, 63, 86, 46, SKIN, 0, 23)
	end
	if face.top == 2 then
		put(50, crown - 9, 34, 24, DARK, 0, 0)
		put(50, crown + 3, 56, 6, DARK, 0, 2)
	end

	local wide = if face.eyes == 1 then 22 elseif face.eyes == 2 then 16 else 12
	local gap = if face.eyes == 2 then 24 else 15
	for index = 1, face.eyes do
		local ex = 50 + (index - (face.eyes + 1) / 2) * gap
		put(ex, 54, wide + 2, wide + 2, DARK, 0, wide / 2 + 1)
		put(ex, 54, wide, wide, WHITE, 0, wide / 2)
		put(ex + 1, 55, wide * 0.45, wide * 0.45, DARK, 0, wide / 4)
	end

	if face.mouth == 1 then
		put(50, 76, 30, 5, DARK, 0, 2)
	elseif face.mouth == 2 then
		put(50, 76, 15, 15, DARK, 0, 7)
	elseif face.mouth == 3 then
		put(50, 73, 34, 6, DARK, 0, 2)
		put(40, 78, 6, 9, WHITE, 0, 1)
		put(60, 78, 6, 9, WHITE, 0, 1)
	else
		-- A drooping moustache.
		put(40, 74, 24, 8, HAIR, -20, 4)
		put(60, 74, 24, 8, HAIR, 20, 4)
	end
	return holder
end

local function startBomb(area: Frame, api: Types.DuoApi): Types.DuoView
	local case = Kit.frame(area, 0, 0, W, H, CASE)
	round(case, 14)
	local caseStroke = Kit.stroke(case, CASE_EDGE, 0, 3)
	for _, x in { 12, W - 12 } do
		for _, y in { 12, H - 12 } do
			bit(case, x, y, 10, 10, CASE_EDGE, 0, 5)
		end
	end
	local window = Kit.frame(case, 22, 20, 222, 230, Color3.fromRGB(86, 104, 98))
	round(window, 10)
	Kit.stroke(window, DARK, 0, 4)

	local lamps: { Frame } = {}
	local strikes: { Frame } = {}
	local function lamp(x: number): Frame
		local f = bit(case, x, 34, 20, 20, DARK, 0, 10)
		Kit.stroke(f, CASE_EDGE, 0.2, 2)
		return f
	end
	for index = 1, 3 do
		lamps[index] = lamp(250 + index * 26)
		strikes[index] = lamp(394 + index * 26)
	end

	local buttons: { TextButton } = {}
	local function press(pad: number)
		api.sound("Tap")
		api.send("Pad", pad)
	end
	for pad = 1, 4 do
		local x = if pad % 2 == 1 then 262 else 386
		local y = if pad <= 2 then 58 else 158
		local button, stroke = Kit.button(case, x, y, 116, 92, 20, function()
			press(pad)
		end)
		button.BackgroundColor3 = Color3.fromRGB(232, 232, 226)
		button.BackgroundTransparency = 0
		stroke.Color = DARK
		stroke.Transparency = 0
		stroke.Thickness = 3
		round(button, 10)
		sign(button, 58, 46, 56, pad)
		buttons[pad] = button
	end
	if api.isGamepad then
		GuiService.SelectedObject = buttons[1]
	end
	local keys = UserInputService.InputBegan:Connect(function(input)
		local pad = KEYS[input.KeyCode]
		if pad then
			press(pad)
		end
	end)

	local shown: Frame? = nil
	local shownAt, wrong, done = 0, 0, 0
	local clock, shakeUntil, tickAt = 0, 0, 1
	local step = RunService.RenderStepped:Connect(function(dt)
		clock += dt
		if clock >= tickAt then
			-- It ticks faster once it has been upset.
			tickAt = clock + (if wrong > 0 then 0.5 else 1)
			api.sound("Tick")
		end
		local isAngry = clock < shakeUntil
		caseStroke.Color = if isAngry then Kit.RED else CASE_EDGE
		local face = shown
		if face and not GuiService.ReducedMotionEnabled then
			face.Rotation = if isAngry then math.sin(clock * 60) * 9 else math.sin(clock * 2.2) * 4
		end
	end)

	return {
		draw = function(state: any)
			if state.at ~= shownAt then
				shownAt = state.at
				local old = shown
				if old then
					old:Destroy()
				end
				shown = drawFace(window, 9, 13, 204, state.face)
			end
			if state.wrong > wrong then
				shakeUntil = clock + SHAKE_SECONDS
				api.sound("Bad")
				api.shake()
			elseif state.done > done then
				api.sound("Good")
			end
			wrong, done = state.wrong, state.done
			for index = 1, 3 do
				lamps[index].Visible = index <= state.need
				lamps[index].BackgroundColor3 = if index <= done then Kit.GREEN else DARK
				strikes[index].Visible = index <= state.most
				strikes[index].BackgroundColor3 = if index <= wrong then Kit.RED else DARK
			end
		end,
		stop = function()
			keys:Disconnect()
			step:Disconnect()
			local selected = GuiService.SelectedObject
			if selected and selected:IsDescendantOf(area) then
				GuiService.SelectedObject = nil
			end
		end,
	}
end

local function startBook(area: Frame): Types.DuoView
	local paper = Kit.frame(area, 0, 0, W, H, PAPER)
	round(paper, 3)
	local isDrawn = false
	return {
		draw = function(state: any)
			-- The book never changes while it is open.
			if isDrawn then
				return
			end
			isDrawn = true
			local columns = #state.page / 2
			local wide, tall = W / columns, H / 2
			for index, entry in state.page do
				local x = ((index - 1) % columns) * wide
				local y = if index <= columns then 0 else tall
				local card = Kit.frame(paper, x + 4, y + 4, wide - 8, tall - 8, Color3.fromRGB(238, 233, 218))
				Kit.stroke(card, EDGE, 0.5)
				drawFace(card, wide / 2 - 52, -2, 96, entry.face)
				sign(card, wide / 2 - 4, 109, 26, entry.pad)
			end
		end,
		stop = function() end,
	}
end

local Faces: Types.Duo = {
	start = function(area: Frame, side: number, api: Types.DuoApi): Types.DuoView
		return if side == 1 then startBomb(area, api) else startBook(area)
	end,
}

return Faces
