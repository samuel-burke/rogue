--!strict
-- CODE LOCK for two. Two turning letter wheels at each console. The letters they
-- must stop on are only on the partner's screen, so each reads out the other's.
--
-- The server plays it (shared/Cyber/DecryptDuo.luau). This only draws and asks.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Rules = require(ReplicatedStorage.Shared.Cyber.DecryptDuo)

local W, H = 520, 270
local COLUMN_W, COLUMN_GAP = 128, 12
local DRUM_H, LETTER_H = 168, 58
local SIDE_X, SIDE_W = 286, 234
local TURN_PART = 0.24 -- how much of a letter's time is spent rolling in
local NAMES = { "LEFT", "RIGHT" }

type Column = {
	button: TextButton,
	stroke: UIStroke,
	labels: { TextLabel },
	window: Frame,
	windowStroke: UIStroke,
	stop: TextLabel,
	glow: number,
	color: Color3,
}

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

-- Where the wheel is drawn. Each letter rolls in quickly, then sits still.
local function drawnTurn(turned: number): number
	local whole = math.floor(turned)
	local part = math.min(1, (turned - whole) / TURN_PART)
	return whole - 1 + part * part * (3 - 2 * part)
end

local function start(area: Frame, side: number, api: Types.DuoApi): Types.DuoView
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local state: any = nil
	local wheels: { Rules.Wheel } = {}
	local shown = side -- whose wheels are on the screen. A lone player can turn over
	local changed = 0 -- seconds left of the "new letters" flash
	local isStopped = false

	local function isAlone(): boolean
		return not state.manned[3 - side]
	end
	-- The wheel behind a column.
	local function wheelAt(column: number): number
		return (shown - 1) * 2 + column
	end

	local columns: { Column } = {}
	for index = 1, 2 do
		local button = Instance.new("TextButton")
		button.Name = "Wheel" .. index
		button.Position = UDim2.fromOffset(2 + (index - 1) * (COLUMN_W + COLUMN_GAP), 2)
		button.Size = UDim2.fromOffset(COLUMN_W, 266)
		button.BackgroundColor3 = Kit.ROW
		button.BackgroundTransparency = 0.3
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = root
		round(button, 6)
		local stroke = Kit.stroke(button, Kit.CYAN, 0.5)
		Kit.centered(button, 0, 4, COLUMN_W, 26, 18, Kit.DIM).Text = NAMES[index]
		local drum = Kit.frame(button, 5, 32, COLUMN_W - 10, DRUM_H, Kit.INK)
		drum.ClipsDescendants = true
		local labels = {}
		for slot = 1, 4 do
			local label = Kit.centered(drum, 0, 0, COLUMN_W - 10, LETTER_H, 46, Kit.WHITE)
			label.ZIndex = 2
			labels[slot] = label
		end
		local window = Kit.frame(drum, 5, (DRUM_H - LETTER_H) / 2, COLUMN_W - 20, LETTER_H, Kit.CYAN, 0.9)
		local stop = Kit.centered(button, 0, 34 + DRUM_H, COLUMN_W, 62, 26, Kit.WHITE)
		columns[index] = {
			button = button,
			stroke = stroke,
			labels = labels,
			window = window,
			windowStroke = Kit.stroke(window, Kit.CYAN, 0.1, 2),
			stop = stop,
			glow = 0,
			color = Kit.GREEN,
		}
	end
	columns[1].button.NextSelectionRight = columns[2].button
	columns[2].button.NextSelectionLeft = columns[1].button

	-- What the partner needs to hear.
	local panel = Kit.frame(root, SIDE_X, 2, SIDE_W, 266, Kit.INK, 0.2)
	round(panel, 6)
	local panelStroke = Kit.stroke(panel, Kit.AMBER, 0.4)
	local title = Kit.centered(panel, 6, 8, SIDE_W - 12, 44, 20, Kit.AMBER)
	local boxes: { { label: TextLabel, stroke: UIStroke } } = {}
	for index = 1, 2 do
		local x = 12 + (index - 1) * 108
		Kit.centered(panel, x, 56, 102, 20, 16, Kit.DIM).Text = NAMES[index]
		local box = Kit.frame(panel, x, 78, 102, 88, Kit.ROW)
		round(box, 6)
		boxes[index] = { label = Kit.centered(box, 0, 0, 102, 88, 66, Kit.AMBER), stroke = Kit.stroke(box, Kit.AMBER, 0.3, 2) }
	end
	local change = Kit.centered(panel, 6, 172, SIDE_W - 12, 22, 16, Kit.DIM)
	local help = Kit.centered(panel, 10, 196, SIDE_W - 20, 64, 17, Kit.WHITE)
	local turn = Kit.button(panel, 12, 208, SIDE_W - 24, 48, 18, function() end)
	turn.Text = "THE OTHER TWO WHEELS"
	turn.TextColor3 = Kit.AMBER
	turn.Visible = false

	local function press(column: number)
		if isStopped or not state then
			return
		end
		local index = wheelAt(column)
		if state.stopped[index] > 0 then
			return
		end
		local wheel = wheels[index]
		local letter = Rules.inWindow(wheel, state.began, Workspace:GetServerTimeNow())
		columns[column].glow, columns[column].color = 1, Kit.WHITE
		api.sound("Tap")
		api.send("Stop", index * 100 + letter)
	end

	local function turnOver()
		if state and isAlone() then
			shown = 3 - shown
			api.sound("Tap")
		end
	end
	turn.Activated:Connect(turnOver)

	for index, column in columns do
		-- On the press, not the release: the timing has to feel exact.
		column.button.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
				if input.UserInputState == Enum.UserInputState.Begin then
					press(index)
				end
			end
		end)
	end
	local typed = UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if input.KeyCode == Enum.KeyCode.ButtonA then
			for index, column in columns do
				if column.button == GuiService.SelectedObject then
					press(index)
				end
			end
		elseif input.KeyCode == Enum.KeyCode.ButtonY or input.KeyCode == Enum.KeyCode.Tab then
			turnOver()
		elseif not processed then
			if input.KeyCode == Enum.KeyCode.One or input.KeyCode == Enum.KeyCode.KeypadOne then
				press(1)
			elseif input.KeyCode == Enum.KeyCode.Two or input.KeyCode == Enum.KeyCode.KeypadTwo then
				press(2)
			end
		end
	end)

	local function drawColumn(column: Column, index: number, clock: number, dt: number)
		local wheel = wheels[index]
		local count = #wheel.letters
		local locked = state.stopped[index]
		local drawn = if locked > 0 then locked - 1 else drawnTurn(Rules.turned(wheel, state.began, clock))
		local base = math.floor(drawn)
		local top = (DRUM_H - LETTER_H) / 2
		for slot, label in column.labels do
			local away = base + slot - 2 - drawn
			label.Text = wheel.letters[(base + slot - 2) % count + 1]
			label.Position = UDim2.fromOffset(0, top + away * LETTER_H)
			label.TextTransparency = math.min(0.75, math.abs(away) * 0.75)
		end
		column.glow = math.max(0, column.glow - dt * 3)
		local rest = if locked > 0 then Kit.GREEN else Kit.CYAN
		column.stop.Text = if locked > 0 then "LOCKED" else "STOP"
		column.stop.TextColor3 = if locked > 0 then Kit.GREEN else Kit.WHITE
		column.windowStroke.Color = rest
		column.window.BackgroundColor3 = rest
		column.stroke.Color = rest:Lerp(column.color, column.glow)
		column.stroke.Thickness = 1 + 2 * column.glow
		column.button.BackgroundColor3 = Kit.ROW:Lerp(column.color, column.glow * 0.5)
	end

	local step = RunService.RenderStepped:Connect(function(delta: number)
		if not state then
			return
		end
		local dt = math.min(delta, 0.1)
		local clock = Workspace:GetServerTimeNow()
		changed = math.max(0, changed - dt)
		local alone = isAlone()
		if not alone then
			shown = side
		end
		for index, column in columns do
			drawColumn(column, wheelAt(index), clock, dt)
		end
		-- The partner's letters, or with nobody there, the ones on the screen.
		local whose = if alone then shown else 3 - side
		title.Text = if alone then "NOBODY IS THERE. YOUR LETTERS" else "READ THESE TO YOUR PARTNER"
		for index, box in boxes do
			local at = (whose - 1) * 2 + index
			local isDone = state.stopped[at] > 0
			box.label.Text = wheels[at].letters[state.want[at]]
			local color = if isDone then Kit.GREEN elseif changed > 0 then Kit.WHITE else Kit.AMBER
			box.label.TextColor3 = color
			box.label.TextTransparency = if isDone then 0.5 else 0
			box.stroke.Color = color
		end
		panelStroke.Color = if changed > 0 then Kit.WHITE else Kit.AMBER
		turn.Visible = alone
		help.Visible = not alone
		help.Text = "Your own letters are on their screen. Ask."
		if state.changeAt > 0 and not alone then
			change.Text = if changed > 0 then "NEW LETTERS" else `NEW LETTERS IN {math.max(0, math.ceil(state.changeAt - clock))}`
			change.TextColor3 = if changed > 0 then Kit.WHITE else Kit.DIM
		else
			change.Text = ""
		end
	end)

	if api.isGamepad then
		GuiService.SelectedObject = columns[1].button
	end

	return {
		draw = function(new: any)
			local old = state
			if not old then
				wheels = Rules.generate(new.seed, new.level)
				state = new
				return
			end
			state = new
			if new.wrong > old.wrong then
				for _, column in columns do
					column.glow, column.color = 1, Kit.RED
				end
				api.sound("Bad")
				api.shake()
			end
			for index, letter in new.stopped do
				if letter > 0 and old.stopped[index] == 0 then
					api.sound("Good")
					if Rules.sideOf(index) == shown then
						local column = columns[(index - 1) % 2 + 1]
						column.glow, column.color = 1, Kit.GREEN
					end
				end
			end
			if new.changes > old.changes then
				changed = 1.2
				api.sound("Tick")
			end
		end,
		stop = function()
			isStopped = true
			step:Disconnect()
			typed:Disconnect()
			local selected = GuiService.SelectedObject
			if selected and selected:IsDescendantOf(root) then
				GuiService.SelectedObject = nil
			end
		end,
	}
end

local DecryptTwo: Types.Duo = {
	start = start,
}

return DecryptTwo
