--!strict
-- PRESSURE for two. A big wheel at each console, wound shut by dragging round
-- and round. It kicks back in a surge unless the hands are off it, and the gauge
-- that shows a surge coming is on the partner's screen.
--
-- The server plays it (shared/Cyber/ValvesDuo.luau). This only draws and asks.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Rules = require(ReplicatedStorage.Shared.Cyber.ValvesDuo)

local W, H = 520, 270
local TEAL = Color3.fromRGB(40, 205, 205)
local DEEP = Color3.fromRGB(9, 44, 50)
local PIPE = Color3.fromRGB(28, 74, 82)
local HOT = Color3.fromRGB(255, 90, 60)
local RADIUS = 100
local CENTRE_X, CENTRE_Y = 128, 135
local SIDE_X, SIDE_W = 272, 248
local STEADY = 0.45 -- just holding on, without dragging
local KEY_SPEED = 0.8
local SEND_EVERY = 0.15
-- How high the gauge stands in each state.
local LEVELS = { Calm = 0.3, Warn = 0.74, Surge = 1, Shut = 0.06 }

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function start(area: Frame, side: number, api: Types.DuoApi): Types.DuoView
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local state: any = nil
	local shown = side -- whose wheel is on the screen. A lone player can turn over
	local turned = 0 -- where the wheel is drawn, in turns
	local unsent = 0
	local sinceSend = 0
	local grabbed: InputObject? = nil
	local pointer = Vector2.zero
	local lastAngle = 0
	local isKeyDown = false
	local clock, creakAt = 0, 0
	local level = LEVELS.Calm
	local kicked = 0

	local pipe = Kit.frame(root, CENTRE_X - 30, 0, 60, H, PIPE)
	local flow = Kit.frame(pipe, 10, 0, 40, H, TEAL)
	local holder = Kit.frame(root, CENTRE_X, CENTRE_Y, RADIUS * 2, RADIUS * 2, DEEP, 0.3)
	holder.Name = "Wheel"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.ZIndex = 4
	holder.Active = true
	round(holder, RADIUS)
	local rim = Kit.stroke(holder, TEAL, 0, 14)
	for spoke = 0, 2 do
		local s = Kit.frame(holder, RADIUS, RADIUS, RADIUS * 2, 14, TEAL)
		s.AnchorPoint = Vector2.new(0.5, 0.5)
		s.Rotation = spoke * 60
		s.ZIndex = 4
	end
	-- One spoke end is marked, so the turning shows.
	local knob = Kit.frame(holder, RADIUS, 6, 28, 28, Kit.WHITE)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.ZIndex = 6
	round(knob, 14)
	local hub = Kit.frame(holder, RADIUS, RADIUS, 46, 46, DEEP)
	hub.AnchorPoint = Vector2.new(0.5, 0.5)
	hub.ZIndex = 5
	round(hub, 23)
	Kit.stroke(hub, TEAL, 0, 5)

	local panel = Kit.frame(root, SIDE_X, 2, SIDE_W, 266, Kit.INK, 0.2)
	round(panel, 6)
	local panelStroke = Kit.stroke(panel, TEAL, 0.4)
	local title = Kit.centered(panel, 6, 6, SIDE_W - 12, 24, 18, TEAL)
	Kit.fit(title)
	local tube = Kit.frame(panel, 14, 38, 44, 150, Kit.ROW)
	round(tube, 6)
	-- Where it starts to be dangerous.
	Kit.frame(tube, 0, 150 * 0.4, 44, 3, Kit.AMBER).ZIndex = 4
	local mercury = Kit.frame(tube, 4, 4, 36, 142, TEAL)
	local order = Kit.centered(panel, 66, 44, SIDE_W - 76, 138, 38, Kit.WHITE)
	Kit.fit(order)
	local bars: { { label: TextLabel, fill: Frame } } = {}
	for index = 1, 2 do
		local y = 196 + (index - 1) * 20
		local label = Kit.text(panel, 14, y, 66, 16, 14, Kit.DIM)
		local back = Kit.frame(panel, 82, y + 3, SIDE_W - 96, 10, Kit.ROW)
		round(back, 5)
		local fill = Kit.frame(back, 0, 0, 0, 10, TEAL)
		round(fill, 5)
		bars[index] = { label = label, fill = fill }
	end
	local foot = Kit.centered(panel, 8, 238, SIDE_W - 16, 24, 15, Kit.DIM)
	Kit.fit(foot)
	local turn = Kit.button(root, 2, 226, 110, 44, 16, function() end)
	turn.Text = "OTHER WHEEL"
	turn.TextColor3 = Kit.AMBER
	turn.ZIndex = 9
	turn.Visible = false

	local function isAlone(): boolean
		return not state.manned[3 - side]
	end
	local function letGo()
		grabbed, isKeyDown = nil, false
	end
	local function turnOver()
		if state and isAlone() then
			shown = 3 - shown
			turned = state.wheels[shown].turned
			unsent = 0
			letGo()
			api.sound("Tap")
		end
	end
	turn.Activated:Connect(turnOver)

	holder.InputBegan:Connect(function(input: InputObject)
		local isPress = input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
		if isPress and input.UserInputState == Enum.UserInputState.Begin and state and state.wheels[shown].mode ~= "Shut" then
			grabbed = input
			pointer = Vector2.new(input.Position.X, input.Position.Y)
			local middle = holder.AbsolutePosition + holder.AbsoluteSize / 2
			lastAngle = math.atan2(pointer.Y - middle.Y, pointer.X - middle.X)
			api.sound("Tap")
		end
	end)
	local moved = UserInputService.InputChanged:Connect(function(input: InputObject)
		local held = grabbed
		if held and (input == held or (input.UserInputType == Enum.UserInputType.MouseMovement and held.UserInputType == Enum.UserInputType.MouseButton1)) then
			pointer = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input: InputObject)
		local held = grabbed
		if held and (input == held or (input.UserInputType == Enum.UserInputType.MouseButton1 and held.UserInputType == Enum.UserInputType.MouseButton1)) then
			grabbed = nil
		elseif input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			isKeyDown = false
		end
	end)
	local began = UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			isKeyDown = true
		elseif input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.ButtonY then
			turnOver()
		end
	end)

	-- How far the hands move the wheel this frame, in turns.
	local function pushed(dt: number): number
		if grabbed then
			local middle = holder.AbsolutePosition + holder.AbsoluteSize / 2
			local away = pointer - middle
			local push = 0
			if away.Magnitude > 8 then
				local angle = math.atan2(away.Y, away.X)
				local delta = (angle - lastAngle + math.pi) % (math.pi * 2) - math.pi
				lastAngle = angle
				push = delta / (math.pi * 2)
			end
			-- Clockwise tightens. The other way does nothing.
			return if push < 0 then 0 else math.clamp(push, STEADY * dt, Rules.FASTEST * dt)
		elseif isKeyDown then
			return KEY_SPEED * dt
		end
		return 0
	end

	local step = RunService.RenderStepped:Connect(function(delta: number)
		if not state then
			return
		end
		local dt = math.min(delta, 0.1)
		clock += dt
		local alone = isAlone()
		if not alone and shown ~= side then
			shown = side
			turned = state.wheels[side].turned
		end
		local wheel = state.wheels[shown]
		local push = if wheel.mode == "Shut" then 0 else pushed(dt)
		turned += push
		unsent += push
		sinceSend += dt
		if unsent > 0 and sinceSend >= SEND_EVERY then
			api.send(if shown == side then "Wind" else "WindOther", unsent)
			unsent, sinceSend = 0, 0
		end
		-- Towards what the server says, gently.
		turned += (wheel.turned + unsent - turned) * (1 - math.exp(-3 * dt))
		if push > 0 and clock >= creakAt then
			creakAt = clock + 0.24
			api.sound("Tick")
		end

		kicked = math.max(0, kicked - dt * 1.6)
		local isShut = wheel.mode == "Shut"
		local color = (if isShut then Kit.GREEN else TEAL):Lerp(HOT, kicked)
		rim.Color = color
		local shake = if GuiService.ReducedMotionEnabled then 0 else math.sin(clock * 60) * 5 * kicked
		holder.Position = UDim2.fromOffset(CENTRE_X + shake, CENTRE_Y)
		holder.Rotation = turned * 360
		local open = 1 - math.clamp(turned / state.need, 0, 1)
		flow.Size = UDim2.fromOffset(40 * open, H)
		flow.Position = UDim2.fromOffset(30 - 20 * open, 0)
		flow.BackgroundColor3 = color

		-- The other pipe's gauge, or with nobody there, this one's.
		local watched = if alone then shown else 3 - side
		local gauge = state.wheels[watched]
		level += ((LEVELS :: any)[gauge.mode] - level) * (1 - math.exp(-7 * dt))
		local tint = if gauge.mode == "Surge" then HOT elseif gauge.mode == "Warn" then Kit.AMBER elseif gauge.mode == "Shut" then Kit.GREEN else TEAL
		mercury.Size = UDim2.fromOffset(36, 142 * level)
		mercury.Position = UDim2.fromOffset(4, 4 + 142 * (1 - level))
		mercury.BackgroundColor3 = tint
		panelStroke.Color = tint
		panelStroke.Thickness = if gauge.mode == "Warn" or gauge.mode == "Surge" then 4 else 1
		title.Text = if alone then "THIS PIPE'S PRESSURE" else "YOUR PARTNER'S PRESSURE"
		title.TextColor3 = tint
		order.TextColor3 = tint
		if gauge.mode == "Shut" then
			order.Text = "SHUT"
		elseif gauge.mode == "Calm" then
			order.Text = if alone then "WIND" else "STEADY"
		else
			order.Text = if alone then "LET GO" else "SAY:\nLET GO!"
		end
		for index, bar in bars do
			local at = if index == 1 then side else 3 - side
			bar.label.Text = if index == 1 then "YOURS" else "THEIRS"
			local part = math.clamp(state.wheels[at].turned / state.need, 0, 1)
			bar.fill.Size = UDim2.fromOffset((SIDE_W - 96) * part, 10)
			bar.fill.BackgroundColor3 = if state.wheels[at].mode == "Shut" then Kit.GREEN else TEAL
		end
		foot.Text = if alone
			then "Nobody is at the other wheel."
			elseif isShut then "Yours is shut. Watch theirs."
			else "They see your pressure. Listen."
		turn.Visible = alone
	end)

	return {
		draw = function(new: any)
			local old = state
			state = new
			if not old then
				turned = new.wheels[shown].turned
				return
			end
			if new.wheels[shown].kicks > old.wheels[shown].kicks then
				letGo()
				unsent = 0
				kicked = 1
				api.sound("Bad")
				api.shake()
			end
			for index = 1, 2 do
				if new.wheels[index].mode == "Shut" and old.wheels[index].mode ~= "Shut" then
					api.sound("Valve")
					if index == shown then
						letGo()
					end
				end
			end
			local watched = if isAlone() then shown else 3 - side
			if new.wheels[watched].mode == "Warn" and old.wheels[watched].mode ~= "Warn" then
				api.sound("Hiss")
			end
		end,
		stop = function()
			letGo()
			step:Disconnect()
			moved:Disconnect()
			ended:Disconnect()
			began:Disconnect()
		end,
	}
end

local ValvesTwo: Types.Duo = {
	start = start,
}

return ValvesTwo
