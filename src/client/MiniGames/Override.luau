--!strict
-- A memory pad. Nine keys flash a sequence, and the player repeats it. Each
-- round adds one key to the end. At high levels EON slips in a red one.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

local KEY = 84
local GAP = 7
local SIDE_X = 296
local SIDE_W = 224
local FIRST_LENGTH = 3
local LAST_LENGTH = { 5, 5, 6, 6, 7 } -- by level
local STEP_SECONDS = { 0.46, 0.42, 0.38, 0.34, 0.3 } -- by level, one flash and its gap

local DIGITS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
	[Enum.KeyCode.KeypadOne] = 1,
	[Enum.KeyCode.KeypadTwo] = 2,
	[Enum.KeyCode.KeypadThree] = 3,
	[Enum.KeyCode.KeypadFour] = 4,
	[Enum.KeyCode.KeypadFive] = 5,
	[Enum.KeyCode.KeypadSix] = 6,
	[Enum.KeyCode.KeypadSeven] = 7,
	[Enum.KeyCode.KeypadEight] = 8,
	[Enum.KeyCode.KeypadNine] = 9,
}

type Step = { key: number, fake: boolean }
type Key = {
	button: TextButton,
	stroke: UIStroke,
	color: Color3,
	glow: number,
	hold: number, -- seconds left at full brightness
}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local rng = Random.new(seed)
	local grade = math.clamp(math.floor(level), 1, 5)
	local lastLength = LAST_LENGTH[grade]
	local stepSeconds = STEP_SECONDS[grade]
	local roundCount = lastLength - FIRST_LENGTH + 1

	local connections: { RBXScriptConnection } = {}
	local stopped = false

	-- The whole code, never the same key twice running, so each flash is clear.
	local code: { number } = {}
	for index = 1, lastLength do
		local key = rng:NextInteger(1, 9)
		if index > 1 and key == code[index - 1] then
			key = key % 9 + 1
		end
		table.insert(code, key)
	end

	-- What is shown each round, with EON's false flash from level 4.
	local rounds: { { Step } } = {}
	for round = 1, roundCount do
		local length = FIRST_LENGTH + round - 1
		local after = if grade >= 4 then rng:NextInteger(1, length - 1) else 0
		local steps: { Step } = {}
		for index = 1, length do
			table.insert(steps, { key = code[index], fake = false })
			if index == after then
				local fake = rng:NextInteger(1, 9)
				while fake == code[index] or fake == code[index + 1] do
					fake = fake % 9 + 1
				end
				table.insert(steps, { key = fake, fake = true })
			end
		end
		table.insert(rounds, steps)
	end

	-- The pad.
	local keys: { Key } = {}
	for index = 1, 9 do
		local column = (index - 1) % 3
		local row = (index - 1) // 3
		local button = Instance.new("TextButton")
		button.Name = "Key" .. index
		button.Position = UDim2.fromOffset(2 + column * (KEY + GAP), 2 + row * (KEY + GAP))
		button.Size = UDim2.fromOffset(KEY, KEY)
		button.BackgroundColor3 = Kit.ROW
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.FontFace = Kit.BOLD
		button.TextSize = 20
		button.TextColor3 = Kit.DIM
		button.Text = tostring(index)
		button.Parent = area
		corner(button, 5)
		table.insert(keys, {
			button = button,
			stroke = Kit.stroke(button, Kit.CYAN, 0.7),
			color = Kit.CYAN,
			glow = 0,
			hold = 0,
		})
	end

	-- What is happening, in words and lamps.
	local side = Kit.frame(area, SIDE_X, 2, SIDE_W, 266, Kit.BACK, 0.25)
	corner(side, 5)
	local sideStroke = Kit.stroke(side, Kit.CYAN, 0.65)
	local roundText = Kit.centered(side, 0, 18, SIDE_W, 20, 16, Kit.DIM)
	local state = Kit.centered(side, 0, 76, SIDE_W, 44, 36, Kit.CYAN)
	local lamps: { Frame } = {}
	for _ = 1, lastLength do
		local lamp = Kit.frame(side, 0, 146, 20, 20, Kit.ROW)
		corner(lamp, 10)
		table.insert(lamps, lamp)
	end
	local note = Kit.centered(side, 10, 212, SIDE_W - 20, 34, 16, Kit.RED)
	if grade >= 4 then
		note.Text = "Red is EON. Skip it."
	end

	local round = 1
	local phase = "wait" -- then "show", "input", and "won" at the end
	local timer = 0.45
	local stepIndex = 0
	local entered = 0
	local clock = 0

	local function light(index: number, color: Color3, hold: number)
		local key = keys[index]
		key.color = color
		key.glow = 1
		key.hold = hold
		key.button.Text = tostring(index)
	end

	local function lightAll(color: Color3, hold: number)
		for index = 1, 9 do
			light(index, color, hold)
		end
	end

	local function say(text: string, color: Color3)
		state.Text = text
		state.TextColor3 = color
		sideStroke.Color = color
	end

	local function drawLamps(lit: number, color: Color3)
		local length = FIRST_LENGTH + round - 1
		local left = (SIDE_W - (length * 28 - 8)) / 2
		for index, lamp in lamps do
			lamp.Visible = index <= length
			lamp.Position = UDim2.fromOffset(left + (index - 1) * 28, 146)
			lamp.BackgroundColor3 = if index <= lit then color else Kit.ROW
		end
		roundText.Text = `ROUND {round} OF {roundCount}`
	end

	local function press(index: number)
		if phase ~= "input" then
			return
		end
		local length = FIRST_LENGTH + round - 1
		if index ~= code[entered + 1] then
			phase = "wait"
			timer = 0.65
			lightAll(Kit.RED, 0.2)
			say("WRONG", Kit.RED)
			drawLamps(length, Kit.RED)
			api.sound("Bad")
			api.slip()
			return
		end
		entered += 1
		light(index, Kit.GREEN, 0.06)
		drawLamps(entered, Kit.GREEN)
		if entered < length then
			api.sound("Tap")
			return
		end
		api.sound("Good")
		lightAll(Kit.GREEN, 0.1)
		if round >= roundCount then
			phase = "won"
			say("OVERRIDE", Kit.GREEN)
			api.win()
			return
		end
		phase = "wait"
		timer = 0.5
		round += 1
		say("GOOD", Kit.GREEN)
	end

	for index, key in keys do
		-- On the press, not the release, so fast fingers are never dropped.
		table.insert(connections, key.button.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
				if input.UserInputState == Enum.UserInputState.Begin then
					press(index)
				end
			end
		end))
	end

	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		-- The selected key takes the A button, which counts as processed.
		if input.KeyCode == Enum.KeyCode.ButtonA then
			local selected = GuiService.SelectedObject
			for index, key in keys do
				if key.button == selected then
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

	local function advance(dt: number)
		if phase ~= "wait" and phase ~= "show" then
			return
		end
		timer -= dt
		if timer > 0 then
			return
		end
		if phase == "wait" then
			phase = "show"
			stepIndex = 0
			entered = 0
			timer = 0.2
			say("WATCH", Kit.CYAN)
			drawLamps(0, Kit.CYAN)
			return
		end
		stepIndex += 1
		local steps = rounds[round]
		local step = steps[stepIndex]
		if not step then
			phase = "input"
			say("REPEAT", Kit.AMBER)
			drawLamps(0, Kit.GREEN)
			return
		end
		light(step.key, if step.fake then Kit.RED else Kit.CYAN, stepSeconds * 0.5)
		if step.fake then
			keys[step.key].button.Text = "EON"
		end
		api.sound("Tick")
		-- The last flash hands over to the player a little sooner.
		timer = if stepIndex == #steps then stepSeconds * 0.75 else stepSeconds
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt
		advance(dt)

		local ready = phase == "input"
		local breathe = if ready then 0.35 + 0.2 * math.sin(clock * 7) else 0.75
		for index, key in keys do
			if key.glow > 0 then
				if key.hold > 0 then
					key.hold -= dt
				else
					key.glow = math.max(0, key.glow - dt * 8)
					if key.glow == 0 then
						key.button.Text = tostring(index)
					end
				end
				key.button.BackgroundColor3 = Kit.ROW:Lerp(key.color, key.glow * 0.9)
				key.button.TextColor3 = Kit.DIM:Lerp(Kit.INK, key.glow)
				key.stroke.Color = Kit.CYAN:Lerp(key.color, key.glow)
				key.stroke.Thickness = 1 + 2 * key.glow
			end
			key.stroke.Transparency = breathe * (1 - key.glow)
		end
	end))

	say("WATCH", Kit.CYAN)
	drawLamps(0, Kit.CYAN)
	if api.isGamepad then
		GuiService.SelectedObject = keys[5].button
	end

	return function()
		if stopped then
			return
		end
		stopped = true
		phase = "won"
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

local Override: Types.Game = {
	goal = "Watch the keys flash, then repeat them in order",
	start = start,
}

return Override
