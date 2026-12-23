--!strict
-- An oscilloscope. The wide pale wave is the target, the thin bright one is the
-- player's. Match them with the sliders and hold the match to lock it.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

local WIDTH = 520
local HEIGHT = 270
local SCOPE_W = 444
local ROW_H = 46
local TRACK_X = 92
local TRACK_W = 408
local SEGMENTS = 36
local HOLD_SECONDS = 1.2
local PAUSE_SECONDS = 0.45 -- between a lock and the next target
local NAMES = { "WIDTH", "HEIGHT", "SHIFT" }

type Slider = {
	button: TextButton,
	stroke: UIStroke,
	fill: Frame,
	handle: Frame,
	value: number,
	drag: InputObject?,
}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function makeWave(parent: Instance, color: Color3, transparency: number, zindex: number): { Frame }
	local pieces: { Frame } = table.create(SEGMENTS)
	for _ = 1, SEGMENTS do
		local piece = Kit.frame(parent, 0, 0, 1, 1, color, transparency)
		piece.AnchorPoint = Vector2.new(0.5, 0.5)
		piece.ZIndex = zindex
		table.insert(pieces, piece)
	end
	return pieces
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local rng = Random.new(seed)
	local grade = math.clamp(math.floor(level), 1, 5)
	local hard = (grade - 1) / 4
	local count = if grade >= 3 then 3 else 2
	local locksNeeded = if grade >= 4 then 3 else 2
	local tolerance = 0.085 - 0.022 * hard
	local drift = 0.012 + 0.023 * hard

	local connections: { RBXScriptConnection } = {}
	local stopped = false
	local won = false

	-- The scope.
	local scopeH = HEIGHT - count * ROW_H - 4
	local middle = scopeH / 2
	local reach = middle - 14
	local scope = Kit.frame(area, 0, 0, SCOPE_W, scopeH, Kit.BACK, 0.1)
	corner(scope, 4)
	local scopeStroke = Kit.stroke(scope, Kit.CYAN, 0.6)
	Kit.frame(scope, 0, middle, SCOPE_W, 1, Kit.CYAN, 0.75)
	for column = 1, 3 do
		Kit.frame(scope, column * SCOPE_W / 4, 0, 1, scopeH, Kit.CYAN, 0.88)
	end
	local flash = Kit.frame(scope, 0, 0, SCOPE_W, scopeH, Kit.GREEN, 1)
	flash.ZIndex = 5
	local status = Kit.text(scope, 10, 5, 240, 16, 14, Kit.DIM)
	status.ZIndex = 6
	local holdFill = Kit.frame(scope, 0, scopeH - 5, 0, 5, Kit.GREEN)
	holdFill.ZIndex = 6
	local targetWave = makeWave(scope, Kit.CYAN, 0.62, 2)
	local playerWave = makeWave(scope, Kit.RED, 0, 3)

	-- The meter and the lock lamps beside it.
	local meterX = SCOPE_W + 12
	local meterW = WIDTH - meterX
	Kit.centered(area, meterX, 0, meterW, 16, 13, Kit.DIM).Text = "MATCH"
	local meterH = scopeH - 42
	local meter = Kit.frame(area, meterX + 16, 20, meterW - 32, meterH, Kit.ROW)
	Kit.stroke(meter, Kit.CYAN, 0.6)
	local meterFill = Kit.frame(meter, 0, meterH, meterW - 32, 0, Kit.RED)
	meterFill.AnchorPoint = Vector2.new(0, 1)
	local lamps: { Frame } = {}
	local lampW = (meterW - (locksNeeded - 1) * 5) / locksNeeded
	for index = 1, locksNeeded do
		table.insert(lamps, Kit.frame(area, meterX + (index - 1) * (lampW + 5), scopeH - 12, lampW, 10, Kit.ROW))
	end

	-- The sliders. The whole row can be grabbed.
	local sliders: { Slider } = {}
	for index = 1, count do
		local button = Instance.new("TextButton")
		button.Name = NAMES[index]
		button.Position = UDim2.fromOffset(0, scopeH + 5 + (index - 1) * ROW_H)
		button.Size = UDim2.fromOffset(WIDTH, 44)
		button.BackgroundColor3 = Kit.ROW
		button.BackgroundTransparency = 0.45
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = area
		corner(button, 4)
		local stroke = Kit.stroke(button, Kit.CYAN, 0.75)
		Kit.text(button, 12, 0, TRACK_X - 14, 44, 16, Kit.WHITE).Text = NAMES[index]
		Kit.frame(button, TRACK_X, 20, TRACK_W, 4, Kit.DIM, 0.6)
		local fill = Kit.frame(button, TRACK_X, 20, 0, 4, Kit.CYAN)
		local handle = Kit.frame(button, TRACK_X, 22, 16, 32, Kit.WHITE)
		handle.AnchorPoint = Vector2.new(0.5, 0.5)
		corner(handle, 3)
		local slider: Slider = {
			button = button,
			stroke = stroke,
			fill = fill,
			handle = handle,
			value = 0.5,
			drag = nil,
		}
		table.insert(sliders, slider)
	end

	local function setValue(slider: Slider, value: number)
		slider.value = math.clamp(value, 0, 1)
		slider.fill.Size = UDim2.fromOffset(TRACK_W * slider.value, 4)
		slider.handle.Position = UDim2.fromOffset(TRACK_X + TRACK_W * slider.value, 22)
	end

	-- The panel may be scaled to fit the screen, so go through its real size.
	local function dragTo(slider: Slider, screenX: number)
		local size = slider.button.AbsoluteSize.X
		if size > 0 then
			local x = (screenX - slider.button.AbsolutePosition.X) * WIDTH / size
			setValue(slider, (x - TRACK_X) / TRACK_W)
		end
	end

	local function letGo(slider: Slider)
		slider.drag = nil
		slider.stroke.Transparency = 0.75
	end

	for index, slider in sliders do
		setValue(slider, 0.5)
		-- Left and right move the slider, so they must not change the selection.
		slider.button.NextSelectionLeft = slider.button
		slider.button.NextSelectionRight = slider.button
		if index > 1 then
			slider.button.NextSelectionUp = sliders[index - 1].button
		end
		if index < count then
			slider.button.NextSelectionDown = sliders[index + 1].button
		end
		table.insert(connections, slider.button.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
				return
			end
			if won or slider.drag or input.UserInputState ~= Enum.UserInputState.Begin then
				return
			end
			slider.drag = input
			slider.stroke.Transparency = 0.1
			dragTo(slider, input.Position.X)
			api.sound("Tap")
		end))
	end

	-- What the gamepad is asking for right now, -1 to 1.
	local stick = 0
	local padLeft = false
	local padRight = false
	local padHeld = 0

	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.DPadLeft then
			padLeft = true
		elseif input.KeyCode == Enum.KeyCode.DPadRight then
			padRight = true
		end
	end))

	table.insert(connections, UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			stick = input.Position.X
			return
		end
		local mouse = input.UserInputType == Enum.UserInputType.MouseMovement
		for _, slider in sliders do
			local drag = slider.drag
			if drag and not won then
				local byMouse = drag.UserInputType == Enum.UserInputType.MouseButton1
				if drag == input or (mouse and byMouse) then
					dragTo(slider, input.Position.X)
				end
			end
		end
	end))

	table.insert(connections, UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.DPadLeft then
			padLeft = false
		elseif input.KeyCode == Enum.KeyCode.DPadRight then
			padRight = false
		elseif input.KeyCode == Enum.KeyCode.Thumbstick1 then
			stick = 0
		end
		for _, slider in sliders do
			local drag = slider.drag
			if drag then
				local mouseUp = input.UserInputType == Enum.UserInputType.MouseButton1
					and drag.UserInputType == Enum.UserInputType.MouseButton1
				if drag == input or mouseUp then
					letGo(slider)
				end
			end
		end
	end))

	-- Targets. Each is well away from the last one, so every lock takes work.
	local target = { 0.5, 0.5, 0.5 }
	local wander = { 0, 0, 0 }
	for index = 1, 3 do
		wander[index] = rng:NextNumber(0, math.pi * 2)
	end
	local function newTarget()
		for index = 1, 3 do
			local last = target[index]
			local pick = last
			for _ = 1, 30 do
				pick = rng:NextNumber(0.12, 0.88)
				if math.abs(pick - last) >= 0.24 then
					break
				end
			end
			target[index] = pick
		end
	end
	newTarget()

	local clock = 0
	local locks = 0
	local held = 0
	local nextTick = 0.3
	local pause = 0
	local glow = 0
	local shown = 0 -- the meter's smoothed height

	local function drawWave(pieces: { Frame }, width: number, height: number, shift: number, thick: number, noise: number)
		local cycles = 4 - 2.75 * width
		local amplitude = reach * (0.14 + 0.86 * height)
		local phase = clock * 2.4 + (shift - 0.5) * math.pi * 1.6
		local lastX = 0
		local lastY = 0
		for index = 0, SEGMENTS do
			local along = index / SEGMENTS
			local x = along * SCOPE_W
			local y = middle - amplitude * math.sin((along - 0.5) * cycles * math.pi * 2 + phase)
			if noise > 0 then
				y += math.noise(index * 0.73, clock * 9, 4.2) * noise
			end
			if index > 0 then
				local dx = x - lastX
				local dy = y - lastY
				local piece = pieces[index]
				piece.Position = UDim2.fromOffset((x + lastX) / 2, (y + lastY) / 2)
				piece.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + 1, thick)
				piece.Rotation = math.deg(math.atan2(dy, dx))
			end
			lastX = x
			lastY = y
		end
	end

	local function moveByGamepad(dt: number)
		local pad = (if padRight then 1 else 0) - (if padLeft then 1 else 0)
		padHeld = if pad == 0 then 0 else padHeld + dt
		local speed = pad * math.min(0.16 + padHeld * 0.7, 0.75)
		if math.abs(stick) > 0.2 then
			speed += stick * math.abs(stick) * 0.8
		end
		if speed == 0 then
			return
		end
		local selected = GuiService.SelectedObject
		for _, slider in sliders do
			if slider.button == selected then
				setValue(slider, slider.value + speed * dt)
			end
		end
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt

		for _, slider in sliders do
			local drag = slider.drag
			if drag and (drag.UserInputState == Enum.UserInputState.End or drag.UserInputState == Enum.UserInputState.Cancel) then
				letGo(slider)
			end
		end
		if not won then
			moveByGamepad(dt)
		end

		local wanted1 = target[1] + drift * math.sin(clock * 1.3 + wander[1])
		local wanted2 = target[2] + drift * math.sin(clock * 1.1 + wander[2])
		local wanted3 = target[3] + drift * math.sin(clock * 1.2 + wander[3])
		if count < 3 then
			wanted3 = 0.5
		end

		local off1 = math.abs(sliders[1].value - wanted1)
		local off2 = math.abs(sliders[2].value - wanted2)
		local third = sliders[3]
		local off3 = if third then math.abs(third.value - wanted3) else 0
		-- A match is a little easier to keep than to find.
		local allowed = if held > 0 then tolerance * 1.25 else tolerance
		local matched = math.max(off1, off2, off3) <= allowed
		local close = math.clamp(1 - math.sqrt(off1 * off1 + off2 * off2 + off3 * off3) / 0.55, 0, 1)

		local justWon = false
		if won then
			matched = true
		elseif pause > 0 then
			matched = true
			pause -= dt
			if pause <= 0 then
				newTarget()
				held = 0
				nextTick = 0.3
			end
		elseif matched then
			held += dt
			if held >= HOLD_SECONDS then
				locks += 1
				lamps[locks].BackgroundColor3 = Kit.GREEN
				glow = 1
				if locks >= locksNeeded then
					won = true
					justWon = true
				else
					pause = PAUSE_SECONDS
				end
				api.sound("Good")
			elseif held >= nextTick then
				nextTick += 0.3
				api.sound("Tick")
			end
		else
			held = math.max(0, held - dt * 1.5)
			nextTick = (math.floor(held / 0.3) + 1) * 0.3
		end

		local color = if matched then Kit.GREEN else Kit.RED:Lerp(Kit.AMBER, close)
		local locked = won or pause > 0
		if won then
			status.Text = "SIGNAL LOCKED"
		elseif locked then
			status.Text = "LOCKED"
		elseif matched then
			status.Text = "HOLD IT"
		else
			status.Text = if close > 0.7 then "CLOSE" else "NO MATCH"
		end
		status.TextColor3 = color
		scopeStroke.Color = if matched then Kit.GREEN else Kit.CYAN
		holdFill.Size = UDim2.fromOffset(SCOPE_W * math.clamp(held / HOLD_SECONDS, 0, 1), 5)

		local goalHeight = if matched then 1 else close * 0.9
		shown += (goalHeight - shown) * math.min(1, dt * 14)
		meterFill.Size = UDim2.fromOffset(meterW - 32, meterH * shown)
		meterFill.BackgroundColor3 = color

		glow = math.max(0, glow - dt * 2.4)
		flash.BackgroundTransparency = 1 - glow * 0.45

		for _, piece in playerWave do
			piece.BackgroundColor3 = color
		end
		drawWave(targetWave, wanted1, wanted2, wanted3, 7, 0)
		if locked then
			drawWave(playerWave, wanted1, wanted2, wanted3, 3, 0)
		else
			local shift = if third then third.value else 0.5
			local noise = if matched then 0 else (1 - close) * 9
			drawWave(playerWave, sliders[1].value, sliders[2].value, shift, 3, noise)
		end

		if justWon then
			api.win()
		end
	end))

	if api.isGamepad then
		GuiService.SelectedObject = sliders[1].button
	end

	return function()
		if stopped then
			return
		end
		stopped = true
		won = true
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(area) then
			GuiService.SelectedObject = nil
		end
	end
end

local Signal: Types.Game = {
	goal = "Make your wave match the pale one, and hold it",
	start = start,
}

return Signal
