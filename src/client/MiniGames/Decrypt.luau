--!strict
-- Four code wheels. The letter each must stop on is right above it. At higher
-- levels those letters go dark and only blink back now and then. EON works a
-- locked wheel loose again: it shivers red first.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

local WHEELS = 4
local COLUMN_W = 118
local COLUMN_GAP = 16
local WHEEL_Y = 66
local WHEEL_H = 144
local LETTER_H = 50
-- No pairs that look alike.
local GLYPHS = "ACEFHJKLMNPRTUVXY3479"
local LETTERS = { 6, 6, 7, 8, 9 } -- on each wheel, by level
local FASTEST = { 0.66, 0.58, 0.5, 0.44, 0.37 } -- seconds each letter stays, by level
local SLOWER = { 1, 1.12, 1.25, 1.4 } -- one of these for each wheel
local TURN_PART = 0.24 -- how much of a letter's time is spent rolling in
local GRACE = 0.06 -- a stop this late still counts for the last letter
local FIRST_LOOK = 2
local LOOK_EVERY = 5
local LOOK_SECONDS = 0.8
local LOOSE_EVERY = { 7, 6.5, 6, 5.5, 5 } -- seconds between EON working one loose, by level
local LOOSE_MOST = { 1, 1, 2, 2, 3 }
local LOOSE_WARNING = 0.7

local DIGITS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.KeypadOne] = 1,
	[Enum.KeyCode.KeypadTwo] = 2,
	[Enum.KeyCode.KeypadThree] = 3,
	[Enum.KeyCode.KeypadFour] = 4,
}

type Wheel = {
	button: TextButton,
	stroke: UIStroke,
	labels: { TextLabel },
	window: Frame,
	windowStroke: UIStroke,
	stop: TextLabel,
	want: TextLabel,
	wantStroke: UIStroke,
	letters: { string },
	target: number, -- its place on the wheel, from 0
	turned: number, -- letters gone by since the start
	seconds: number, -- time each letter stays
	direction: number,
	base: number, -- the letter the labels were last written for
	locked: boolean,
	jam: number, -- after a wrong stop, seconds until it can be pressed again
	glow: number,
	color: Color3,
}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

-- Where the wheel is drawn. Each letter rolls in quickly, then sits still.
local function drawnTurn(turned: number): number
	local whole = math.floor(turned)
	local part = math.min(1, (turned - whole) / TURN_PART)
	return whole - 1 + part * part * (3 - 2 * part)
end

-- The letter in the window, counted from the start.
local function inWindow(turned: number): number
	return math.floor(drawnTurn(turned) + 0.5)
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local rng = Random.new(seed)
	local grade = math.clamp(math.floor(level), 1, 5)
	local letterCount = LETTERS[grade]
	local hides = grade >= 3

	local connections: { RBXScriptConnection } = {}
	local stopped = false
	local won = false

	local slower = table.clone(SLOWER)
	rng:Shuffle(slower)

	local wheels: { Wheel } = {}
	for index = 1, WHEELS do
		local x = (index - 1) * (COLUMN_W + COLUMN_GAP)

		local wantBox = Kit.frame(area, x + 29, 2, 60, 48, Kit.BACK, 0.1)
		corner(wantBox, 4)
		local wantStroke = Kit.stroke(wantBox, Kit.AMBER, 0.35)
		local want = Kit.centered(wantBox, 0, 0, 60, 48, 36, Kit.AMBER)

		-- The whole column is the button.
		local button = Instance.new("TextButton")
		button.Name = "Wheel" .. index
		button.Position = UDim2.fromOffset(x, WHEEL_Y)
		button.Size = UDim2.fromOffset(COLUMN_W, 202)
		button.BackgroundColor3 = Kit.ROW
		button.BackgroundTransparency = 0.3
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = area
		corner(button, 5)
		local stroke = Kit.stroke(button, Kit.CYAN, 0.55)

		local drum = Kit.frame(button, 4, 4, COLUMN_W - 8, WHEEL_H - 4, Color3.new(1, 1, 1))
		drum.ClipsDescendants = true
		local shade = Instance.new("UIGradient")
		shade.Rotation = 90
		shade.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(1, 3, 5)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(12, 28, 40)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(1, 3, 5)),
		})
		shade.Parent = drum
		local labels: { TextLabel } = {}
		for _ = 1, 4 do
			local label = Kit.centered(drum, 0, 0, COLUMN_W - 8, LETTER_H, 40, Kit.WHITE)
			label.ZIndex = 2
			table.insert(labels, label)
		end
		local window = Kit.frame(drum, 5, (WHEEL_H - 4 - LETTER_H) / 2, COLUMN_W - 18, LETTER_H, Kit.CYAN, 0.9)
		local windowStroke = Kit.stroke(window, Kit.CYAN, 0.1, 2)

		local stop = Kit.centered(button, 0, WHEEL_H + 2, COLUMN_W, 54, 22, Kit.WHITE)
		stop.Text = if api.isTouch or api.isGamepad then "STOP" else `STOP  {index}`

		-- Its letters: a few drawn from the full set, all different.
		local pool = string.split(GLYPHS, "")
		rng:Shuffle(pool)
		local letters: { string } = {}
		for pick = 1, letterCount do
			table.insert(letters, pool[pick])
		end
		local target = rng:NextInteger(0, letterCount - 1)
		want.Text = letters[target + 1]

		-- Start so the right letter is still a few turns away.
		local away = rng:NextInteger(3, letterCount - 1)
		table.insert(wheels, {
			button = button,
			stroke = stroke,
			labels = labels,
			window = window,
			windowStroke = windowStroke,
			stop = stop,
			want = want,
			wantStroke = wantStroke,
			letters = letters,
			target = target,
			turned = letterCount + target - away + 1,
			seconds = FASTEST[grade] * slower[index],
			direction = if index % 2 == 0 then -1 else 1,
			base = -1,
			locked = false,
			jam = 0,
			glow = 0,
			color = Kit.GREEN,
		})
	end

	-- A thin line that fills until the letters show again.
	local look: Frame? = nil
	if hides then
		look = Kit.frame(area, 0, 56, 0, 3, Kit.AMBER, 0.2)
	end

	for index, wheel in wheels do
		if index > 1 then
			wheel.button.NextSelectionLeft = wheels[index - 1].button
		end
		if index < WHEELS then
			wheel.button.NextSelectionRight = wheels[index + 1].button
		end
	end

	local clock = 0
	local locked = 0

	-- Moves a gamepad on to the next wheel still turning.
	local function selectNext(from: number)
		for step = 1, WHEELS - 1 do
			local wheel = wheels[(from - 1 + step) % WHEELS + 1]
			if not wheel.locked then
				GuiService.SelectedObject = wheel.button
				return
			end
		end
	end

	local function press(index: number)
		local wheel = wheels[index]
		if won or wheel.locked or wheel.jam > 0 then
			return
		end
		local now = inWindow(wheel.turned)
		local before = inWindow(wheel.turned - GRACE / wheel.seconds)
		wheel.glow = 1
		if now % letterCount ~= wheel.target and before % letterCount ~= wheel.target then
			wheel.color = Kit.RED
			wheel.jam = 0.4
			api.sound("Bad")
			api.slip()
			return
		end
		if now % letterCount ~= wheel.target then
			now = before
		end
		-- Settle exactly on the letter.
		wheel.turned = now + TURN_PART
		wheel.locked = true
		wheel.color = Kit.GREEN
		wheel.stop.Text = "LOCKED"
		wheel.stop.TextColor3 = Kit.GREEN
		wheel.stroke.Color = Kit.GREEN
		wheel.windowStroke.Color = Kit.GREEN
		wheel.window.BackgroundColor3 = Kit.GREEN
		wheel.wantStroke.Color = Kit.GREEN
		wheel.want.TextColor3 = Kit.GREEN
		wheel.want.Text = wheel.letters[wheel.target + 1]
		locked += 1
		api.sound("Good")
		if locked >= WHEELS then
			won = true
			api.win()
			return
		end
		if GuiService.SelectedObject == wheel.button then
			selectNext(index)
		end
	end

	for index, wheel in wheels do
		-- On the press, not the release: the timing has to feel exact.
		table.insert(connections, wheel.button.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
				if input.UserInputState == Enum.UserInputState.Begin then
					press(index)
				end
			end
		end))
	end

	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		-- The selected wheel takes the A button, which counts as processed.
		if input.KeyCode == Enum.KeyCode.ButtonA then
			local selected = GuiService.SelectedObject
			for index, wheel in wheels do
				if wheel.button == selected then
					press(index)
					return
				end
			end
			return
		end
		local digit = DIGITS[input.KeyCode]
		if digit and not processed then
			press(digit)
		end
	end))

	local function drawWheel(wheel: Wheel)
		local drawn = drawnTurn(wheel.turned)
		local base = math.floor(drawn)
		if base ~= wheel.base then
			wheel.base = base
			for slot, label in wheel.labels do
				label.Text = wheel.letters[(base + slot - 2) % letterCount + 1]
			end
		end
		local top = (WHEEL_H - 4 - LETTER_H) / 2
		for slot, label in wheel.labels do
			local away = base + slot - 2 - drawn
			label.Position = UDim2.fromOffset(0, top + away * wheel.direction * LETTER_H)
			label.TextTransparency = math.min(0.75, math.abs(away) * 0.75)
		end
	end

	local lastLook = true
	local looseIn, looseLeft = LOOSE_EVERY[grade], LOOSE_MOST[grade]
	local shaking: Wheel? = nil
	local shakeLeft = 0
	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt

		-- Letters are up at first, then for a moment every few seconds.
		local visible = true
		if hides and clock > FIRST_LOOK then
			local since = (clock - FIRST_LOOK) % LOOK_EVERY
			visible = clock - FIRST_LOOK >= LOOK_EVERY and since < LOOK_SECONDS
			if look then
				look.Size = UDim2.fromOffset(520 * since / LOOK_EVERY, 3)
			end
		end
		if visible ~= lastLook then
			lastLook = visible
			for _, wheel in wheels do
				if not wheel.locked then
					wheel.want.Text = if visible then wheel.letters[wheel.target + 1] else "?"
					wheel.want.TextColor3 = if visible then Kit.AMBER else Kit.DIM
				end
			end
			if visible and not won then
				api.sound("Tick")
			end
		end

		local loose = shaking
		if won then
			if loose then
				loose.window.Rotation = 0
				loose.windowStroke.Color = Kit.GREEN
				shaking = nil
			end
		elseif loose then
			shakeLeft -= dt
			loose.window.Rotation = math.sin(clock * 60) * 3
			loose.windowStroke.Color = Kit.RED
			if shakeLeft <= 0 then
				shaking = nil
				loose.window.Rotation = 0
				loose.locked = false
				loose.jam = loose.seconds + GRACE + 0.05 -- it has to roll off its letter first
				locked -= 1
				loose.color = Kit.RED
				loose.glow = 1
				loose.stop.Text = if api.isTouch or api.isGamepad then "STOP" else `STOP  {table.find(wheels, loose)}`
				loose.stop.TextColor3 = Kit.WHITE
				loose.windowStroke.Color = Kit.CYAN
				loose.window.BackgroundColor3 = Kit.CYAN
				loose.wantStroke.Color = Kit.AMBER
				loose.want.Text = if visible then loose.letters[loose.target + 1] else "?"
				loose.want.TextColor3 = if visible then Kit.AMBER else Kit.DIM
				api.sound("Unplug")
			end
		elseif looseLeft > 0 then
			looseIn -= dt
			if looseIn <= 0 then
				local held: { Wheel } = {}
				for _, wheel in wheels do
					if wheel.locked then
						table.insert(held, wheel)
					end
				end
				if #held > 0 then
					looseIn = LOOSE_EVERY[grade]
					looseLeft -= 1
					shaking = held[rng:NextInteger(1, #held)]
					shakeLeft = LOOSE_WARNING
					api.sound("Tick")
				else
					looseIn = 1.5 -- nothing to work loose yet
				end
			end
		end

		for _, wheel in wheels do
			if not wheel.locked then
				wheel.turned += dt / wheel.seconds
				wheel.jam = math.max(0, wheel.jam - dt)
			end
			drawWheel(wheel)
			if wheel.glow > 0 then
				wheel.glow = math.max(0, wheel.glow - dt * 3)
				wheel.button.BackgroundColor3 = Kit.ROW:Lerp(wheel.color, wheel.glow * 0.7)
				local rest = if wheel.locked then Kit.GREEN else Kit.CYAN
				wheel.stroke.Color = rest:Lerp(wheel.color, wheel.glow)
				wheel.stroke.Thickness = 1 + 2 * wheel.glow
			end
		end
	end))

	if api.isGamepad then
		GuiService.SelectedObject = wheels[1].button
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

local Decrypt: Types.Game = {
	goal = "Stop each wheel on its letter. Remember them: they hide",
	start = start,
}

return Decrypt
