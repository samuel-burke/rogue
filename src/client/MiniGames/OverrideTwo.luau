--!strict
-- OVERRIDE for two. One player sees nine keys flash in order and calls them. The
-- other has the keypad and sees nothing. They swap each round. A red key is
-- EON's, and only the one who sees it can say so.
--
-- The server plays it (shared/Cyber/OverrideDuo.luau). This only draws and asks.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Rules = require(ReplicatedStorage.Shared.Cyber.OverrideDuo)

local W, H = 520, 270
local KEY, GAP = 84, 7
local SIDE_X, SIDE_W = 288, 232
local LAMP = 24
local SWAP_SECONDS = 1.4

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

type Key = { button: TextButton, stroke: UIStroke, glow: number, color: Color3 }

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function start(area: Frame, side: number, api: Types.DuoApi): Types.DuoView
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local state: any = nil
	local steps: { Rules.Step } = {}
	local length = 0
	local swap = 0
	local lastLit = 0
	local isStopped = false

	local keys: { Key } = {}
	for index = 1, 9 do
		local column, row = (index - 1) % 3, (index - 1) // 3
		local button, stroke = Kit.button(root, 2 + column * (KEY + GAP), 2 + row * (KEY + GAP), KEY, KEY, 34, function() end)
		button.Name = "Key" .. index
		button.AutoButtonColor = false
		button.Text = tostring(index)
		round(button, 6)
		keys[index] = { button = button, stroke = stroke, glow = 0, color = Kit.CYAN }
	end

	local panel = Kit.frame(root, SIDE_X, 2, SIDE_W, 266, Kit.INK, 0.2)
	round(panel, 6)
	local panelStroke = Kit.stroke(panel, Kit.CYAN, 0.6)
	local roundText = Kit.centered(panel, 0, 12, SIDE_W, 20, 16, Kit.DIM)
	local role = Kit.centered(panel, 8, 44, SIDE_W - 16, 70, 32, Kit.CYAN)
	local lamps: { Frame } = {}
	for _ = 1, 6 do
		local lamp = Kit.frame(panel, 0, 132, LAMP, LAMP, Kit.ROW)
		round(lamp, LAMP // 2)
		table.insert(lamps, lamp)
	end
	local help = Kit.centered(panel, 12, 176, SIDE_W - 24, 78, 18, Kit.WHITE)

	local function isAlone(): boolean
		return not state.manned[3 - side]
	end
	local function isWatching(): boolean
		return isAlone() or Rules.watcher(state.round) == side
	end
	local function isPressing(): boolean
		return isAlone() or Rules.watcher(state.round) ~= side
	end

	local function light(index: number, color: Color3)
		keys[index].glow = 1
		keys[index].color = color
	end

	local function press(index: number)
		if isStopped or not state or swap > 0 then
			return
		end
		if not isPressing() then
			-- Their keypad is dead this round.
			api.sound("Tick")
			return
		elseif Rules.isResting(state.showAt, Workspace:GetServerTimeNow()) then
			-- Still red from the last one. The server would not count it.
			return
		end
		light(index, Kit.WHITE)
		api.sound("Tap")
		api.send("Key", index)
	end

	for index, key in keys do
		-- On the press, not the release, so fast fingers are never dropped.
		key.button.InputBegan:Connect(function(input: InputObject)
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
			-- The selected key takes the A button, which counts as processed.
			for index, key in keys do
				if key.button == GuiService.SelectedObject then
					press(index)
				end
			end
			return
		end
		local digit = DIGITS[input.KeyCode]
		if digit and not processed then
			press(digit)
		end
	end)

	local function write()
		roundText.Text = `ROUND {state.round} OF {Rules.ROUNDS}`
		local left = (SIDE_W - (length * (LAMP + 8) - 8)) / 2
		for index, lamp in lamps do
			lamp.Visible = index <= length
			lamp.Position = UDim2.fromOffset(left + (index - 1) * (LAMP + 8), 132)
			lamp.BackgroundColor3 = if index <= state.entered then Kit.GREEN else Kit.ROW
		end
		if swap > 0 then
			role.Text, role.TextColor3 = "SWAP", Kit.GREEN
			help.Text = if isPressing() then "Now you press." else "Now you call the numbers."
		elseif isAlone() then
			role.Text, role.TextColor3 = "WATCH, THEN PRESS", Kit.CYAN
			help.Text = if state.level >= Rules.FAKE_FROM then "Leave out the red one. It is EON's." else "Nobody is at the other console."
		elseif isWatching() then
			role.Text, role.TextColor3 = "CALL THE NUMBERS", Kit.AMBER
			help.Text = if state.level >= Rules.FAKE_FROM
				then "Your partner sees nothing. Leave out the red one."
				else "Your partner sees nothing. It keeps repeating."
		else
			role.Text, role.TextColor3 = "PRESS WHAT THEY CALL", Kit.CYAN
			help.Text = "Only your partner sees the keys flash."
		end
		panelStroke.Color = role.TextColor3
	end

	local step = RunService.RenderStepped:Connect(function(delta: number)
		if not state then
			return
		end
		local dt = math.min(delta, 0.1)
		if swap > 0 then
			swap = math.max(0, swap - dt)
			if swap == 0 then
				write()
			end
		end
		local lit = 0
		if isWatching() and swap == 0 then
			lit = Rules.lit(state.level, #steps, Workspace:GetServerTimeNow() - state.showAt)
		end
		if lit ~= lastLit then
			lastLit = lit
			if lit > 0 then
				api.sound("Tick")
			end
		end
		local now = steps[lit]
		for index, key in keys do
			key.glow = math.max(0, key.glow - dt * 5)
			local color, glow = key.color, key.glow
			key.button.Text = tostring(index)
			if now and now.key == index then
				color, glow = if now.isFake then Kit.RED else Kit.CYAN, 1
				if now.isFake then
					key.button.Text = "EON"
				end
			end
			local isDead = not isPressing() and glow == 0
			key.button.BackgroundColor3 = Kit.ROW:Lerp(color, glow * 0.9)
			key.button.TextColor3 = (if isDead then Kit.DIM else Kit.WHITE):Lerp(Kit.INK, glow)
			key.stroke.Color = Kit.CYAN:Lerp(color, glow)
			key.stroke.Transparency = if isDead then 0.8 else 0.3
		end
	end)

	if api.isGamepad then
		GuiService.SelectedObject = keys[5].button
	end

	return {
		draw = function(new: any)
			local old = state
			state = new
			if not old or old.round ~= new.round then
				steps = Rules.steps(new.seed, new.level, new.round)
				length = #Rules.code(new.seed, new.level, new.round)
			end
			if old then
				if new.round > old.round then
					swap = SWAP_SECONDS
					api.sound("Good")
				elseif new.wrong > old.wrong then
					for index in keys do
						light(index, Kit.RED)
					end
					api.sound("Bad")
					api.shake()
				elseif new.entered > old.entered and not isPressing() then
					api.sound("Tap") -- the one who calls hears that it went in
				end
			end
			write()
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

local OverrideTwo: Types.Duo = {
	start = start,
}

return OverrideTwo
