--!strict
-- THE LOOSE ROD. One player steers it and sees nothing. The other sees the
-- crooked shaft and lets the rod down, and has to call left and right. With
-- nobody at the picture, the one steering gets glimpses of it.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

local W, H = 520, 270
local ROCK = Color3.fromRGB(92, 78, 66)
local DEEP = Color3.fromRGB(10, 14, 18)
local STEEL = Color3.fromRGB(70, 76, 86)
local ROWS = 27
local ROD = 0.025 -- half its width, as part of the picture
local FEED_BEAT, STEER_BEAT = 0.15, 0.2
local GLIMPSE_EVERY, GLIMPSE_SECONDS = 1.7, 0.8
local KNOCK_SECONDS = 0.6

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

-- The same line as in server/Crisis.luau.
local function middleAt(track: { number }, depth: number): number
	local index = math.clamp(math.floor(depth), 0, #track - 2)
	local part = math.clamp(depth - index, 0, 1)
	return track[index + 1] + (track[index + 2] - track[index + 1]) * part
end

type Picture = (state: any, x: number, depth: number, isHit: boolean) -> ()

-- The shaft from the side, moving up past the rod.
local function picture(parent: Instance, w: number, h: number): Picture
	local frame = Kit.frame(parent, 0, 0, w, h, DEEP)
	frame.ClipsDescendants = true
	local rodY = h * 0.42
	local pitch = h * 0.34 -- pixels to a bend
	local tall = h / ROWS
	local lefts: { Frame } = {}
	local rights: { Frame } = {}
	for row = 1, ROWS do
		local y = (row - 1) * tall
		lefts[row] = Kit.frame(frame, 0, y, 10, tall + 1, ROCK)
		rights[row] = Kit.frame(frame, 0, y, 10, tall + 1, ROCK)
	end
	local goal = Kit.frame(frame, 0, 0, w, 14, Kit.GREEN)
	goal.ZIndex = 2
	local cable = Kit.frame(frame, 0, 0, 3, rodY, STEEL)
	cable.AnchorPoint = Vector2.new(0.5, 0)
	cable.ZIndex = 3
	local rod = Kit.frame(frame, 0, rodY, ROD * 2 * w, h * 0.3, Kit.WHITE)
	rod.AnchorPoint = Vector2.new(0.5, 1)
	rod.ZIndex = 4
	round(rod, 5)

	return function(state: any, x: number, depth: number, isHit: boolean)
		local half = state.half + ROD
		for row = 1, ROWS do
			local at = depth + ((row - 0.5) * tall - rodY) / pitch
			local middle = middleAt(state.track, at)
			local left, right = (middle - half) * w, (middle + half) * w
			lefts[row].Size = UDim2.fromOffset(math.max(0, left), tall + 1)
			rights[row].Position = UDim2.fromOffset(right, (row - 1) * tall)
			rights[row].Size = UDim2.fromOffset(math.max(0, w - right), tall + 1)
		end
		goal.Position = UDim2.fromOffset(0, rodY + (#state.track - 1 - depth) * pitch)
		cable.Position = UDim2.fromOffset(x * w, 0)
		rod.Position = UDim2.fromOffset(x * w, rodY)
		rod.BackgroundColor3 = if isHit then Kit.RED else Kit.WHITE
	end
end

-- What both panels keep: the last state, smoothed, and the last knock.
type Follow = { state: any, x: number, depth: number, hitUntil: number }

local function follow(f: Follow, dt: number)
	local ease = 1 - math.exp(-14 * dt)
	f.x += (f.state.x - f.x) * ease
	f.depth += (f.state.depth - f.depth) * ease
end

local function take(f: Follow, state: any, api: Types.DuoApi)
	local old = f.state
	f.state = state
	if not old then
		f.x, f.depth = state.x, state.depth
	elseif state.knocks > old.knocks then
		f.hitUntil = os.clock() + KNOCK_SECONDS
		api.sound("Bad")
		api.shake()
	end
end

local function startWatch(area: Frame, api: Types.DuoApi): Types.DuoView
	local paint = picture(area, 396, H)
	local f: Follow = { state = nil, x = 0.5, depth = 0, hitUntil = 0 }
	local isHeld = false
	local sentAt = 0

	-- A big pedal: hold it and the rod goes down.
	local pedal, stroke = Kit.button(area, 408, 0, 112, H, 20, function() end)
	pedal.AutoButtonColor = false
	pedal.BackgroundTransparency = 0
	round(pedal, 10)
	stroke.Thickness = 3
	local chevrons: { Frame } = {}
	for index = 1, 3 do
		local holder = Kit.frame(pedal, 26, 0, 60, 30, Kit.WHITE, 1)
		for _, half in { -1, 1 } do
			local stick = Kit.frame(holder, 30 + half * 13, 15, 38, 10, Kit.WHITE)
			stick.AnchorPoint = Vector2.new(0.5, 0.5)
			stick.Rotation = half * -35
			round(stick, 4)
		end
		chevrons[index] = holder
	end

	local function hold(value: boolean)
		if value ~= isHeld then
			isHeld = value
			sentAt = os.clock()
			api.send("Feed", value)
			if value then
				api.sound("Tap")
			end
		end
	end
	local function isKey(input: InputObject): boolean
		return input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA
	end
	local hand: InputObject? = nil
	pedal.InputBegan:Connect(function(input)
		if isPress(input) and input.UserInputState == Enum.UserInputState.Begin then
			hand = input
			hold(true)
		end
	end)
	local began = UserInputService.InputBegan:Connect(function(input)
		if isKey(input) then
			hold(true)
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		-- Another finger may lift without letting go of the pedal.
		if input == hand or input.UserInputType == Enum.UserInputType.MouseButton1 or isKey(input) then
			hand = nil
			hold(false)
		end
	end)

	local run = 0
	local step = RunService.RenderStepped:Connect(function(dt)
		if isHeld and os.clock() - sentAt > FEED_BEAT then
			sentAt = os.clock()
			api.send("Feed", true)
		end
		run += if isHeld then dt * 2 else dt * 0.7
		pedal.BackgroundColor3 = if isHeld then Color3.fromRGB(30, 110, 130) else Kit.ROW
		stroke.Transparency = if isHeld then 0 else 0.3
		for index, chevron in chevrons do
			chevron.Position = UDim2.fromOffset(26, 40 + ((run + index / 3) % 1) * 160)
		end
		if f.state then
			follow(f, dt)
			paint(f.state, f.x, f.depth, os.clock() < f.hitUntil)
		end
	end)

	return {
		draw = function(state: any)
			take(f, state, api)
		end,
		stop = function()
			hold(false)
			began:Disconnect()
			ended:Disconnect()
			step:Disconnect()
		end,
	}
end

local function startSteer(area: Frame, api: Types.DuoApi): Types.DuoView
	local viewH = 146
	local paint = picture(area, W, viewH)
	local f: Follow = { state = nil, x = 0.5, depth = 0, hitUntil = 0 }

	-- A dead screen, with an eye crossed out.
	local cover = Kit.frame(area, 0, 0, W, viewH, Color3.fromRGB(18, 22, 26))
	cover.ZIndex = 6
	local eye = Kit.frame(cover, W / 2 - 50, viewH / 2 - 26, 100, 52, DEEP)
	round(eye, 26)
	Kit.stroke(eye, STEEL, 0, 6)
	local pupil = Kit.frame(eye, 36, 12, 28, 28, STEEL)
	round(pupil, 14)
	local slash = Kit.frame(cover, W / 2, viewH / 2, 130, 8, Kit.RED)
	slash.AnchorPoint = Vector2.new(0.5, 0.5)
	slash.Rotation = -32
	slash.ZIndex = 2
	-- The side it was hit on lights up. That much can be felt.
	local dents: { Frame } = {}
	for index, x in { 0, W - 26 } do
		local dent = Kit.frame(area, x, 0, 26, viewH, Kit.RED)
		dent.ZIndex = 8
		dent.Visible = false
		dents[index] = dent
	end

	-- The tiller. It springs back to the middle.
	local slotW, slotY = 440, 212
	local reach = 170
	local slot = Kit.frame(area, (W - slotW) / 2, slotY - 16, slotW, 32, DEEP)
	round(slot, 16)
	Kit.stroke(slot, STEEL, 0, 3)
	Kit.frame(area, W / 2 - 2, slotY - 28, 4, 56, STEEL)
	for _, half in { -1, 1 } do
		-- An arrowhead at each end of the slot.
		for _, up in { -1, 1 } do
			local stick = Kit.frame(area, W / 2 + half * 243, slotY + up * 9, 28, 7, Kit.CYAN)
			stick.AnchorPoint = Vector2.new(0.5, 0.5)
			stick.Rotation = half * up * -45
			round(stick, 3)
		end
	end
	local knob = Kit.frame(area, W / 2, slotY, 100, 100, Color3.fromRGB(205, 60, 45))
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.ZIndex = 4
	round(knob, 50)
	Kit.stroke(knob, DEEP, 0, 5)
	local cap = Kit.frame(knob, 28, 28, 44, 44, Color3.fromRGB(235, 110, 90))
	round(cap, 22)

	local zone = Instance.new("TextButton")
	zone.Text = ""
	zone.AutoButtonColor = false
	zone.Selectable = false
	zone.BackgroundTransparency = 1
	zone.Position = UDim2.fromOffset(0, viewH)
	zone.Size = UDim2.fromOffset(W, H - viewH)
	zone.ZIndex = 9
	zone.Parent = area

	local hand: InputObject? = nil
	local byHand, stick = 0, 0
	local sent, sentAt = 0, 0
	local shown = 0

	local function aim(screenX: number)
		local scale = math.max(area.AbsoluteSize.X / W, 0.1)
		local middle = area.AbsolutePosition.X + area.AbsoluteSize.X / 2
		byHand = math.clamp((screenX - middle) / scale / reach, -1, 1)
	end
	zone.InputBegan:Connect(function(input)
		if isPress(input) and input.UserInputState == Enum.UserInputState.Begin then
			hand = input
			aim(input.Position.X)
			api.sound("Tap")
		end
	end)
	local moved = UserInputService.InputChanged:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			stick = if math.abs(input.Position.X) > 0.15 then input.Position.X else 0
			return
		end
		local held = hand
		if held then
			local isMouse = input.UserInputType == Enum.UserInputType.MouseMovement and held.UserInputType == Enum.UserInputType.MouseButton1
			if input == held or isMouse then
				aim(input.Position.X)
			end
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		local held = hand
		if held and (input == held or (input.UserInputType == Enum.UserInputType.MouseButton1 and held.UserInputType == input.UserInputType)) then
			hand = nil
			byHand = 0
		elseif input.KeyCode == Enum.KeyCode.Thumbstick1 then
			stick = 0
		end
	end)

	local function key(a: Enum.KeyCode, b: Enum.KeyCode): number
		return if UserInputService:IsKeyDown(a) or UserInputService:IsKeyDown(b) then 1 else 0
	end
	local clock = 0
	local step = RunService.RenderStepped:Connect(function(dt)
		clock += dt
		local keys = key(Enum.KeyCode.D, Enum.KeyCode.Right) - key(Enum.KeyCode.A, Enum.KeyCode.Left)
		local steer = math.clamp(byHand + stick + keys, -1, 1)
		local time = os.clock()
		local isChanged = math.abs(steer - sent) > 0.08 or (steer == 0 and sent ~= 0)
		if (isChanged and time - sentAt > 0.06) or (steer ~= 0 and time - sentAt > STEER_BEAT) then
			sent, sentAt = steer, time
			api.send("Steer", steer)
		end

		shown += (steer - shown) * (1 - math.exp(-22 * dt))
		local state = f.state
		if not state then
			return
		end
		follow(f, dt)
		local isHit = time < f.hitUntil
		-- The tiller trembles while the rod is going down.
		local tremble = if state.falling and not GuiService.ReducedMotionEnabled then math.sin(clock * 55) * 2 else 0
		knob.Position = UDim2.fromOffset(W / 2 + shown * reach, slotY + tremble)
		dents[1].Visible = isHit and state.side < 0
		dents[2].Visible = isHit and state.side > 0
		local isDark = state.watched or clock % GLIMPSE_EVERY > GLIMPSE_SECONDS
		cover.Visible = isDark
		if not isDark then
			paint(state, f.x, f.depth, isHit)
		end
	end)

	return {
		draw = function(state: any)
			take(f, state, api)
		end,
		stop = function()
			api.send("Steer", 0)
			moved:Disconnect()
			ended:Disconnect()
			step:Disconnect()
		end,
	}
end

local Shaft: Types.Duo = {
	start = function(area: Frame, side: number, api: Types.DuoApi): Types.DuoView
		return if side == 1 then startSteer(area, api) else startWatch(area, api)
	end,
}

return Shaft
