--!strict
-- PRESSURE for two. A big wheel at each console, wound by dragging round and round: to
-- the right is shut, to the left is open. The needle it moves is on the partner's
-- screen, and here is the partner's, beside the one of the main, which both of them
-- move. EON's hand on a wheel shows on the partner's screen first.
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
local KEY_SPEED = 0.8
local SEND_EVERY = 0.15
local HOLD_EVERY = 0.25 -- to say that a hand is still on it
local GAUGE_Y, GAUGE_H, GAUGE_W = 58, 192, 34

type Gauge = { back: Frame, tube: Frame, glass: UIStroke, band: Frame, needle: Frame, label: TextLabel, shown: number }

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
	local shutKey, openKey = false, false
	local clock, creakAt = 0, 0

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
	local lamps: { Frame } = {}

	-- A gauge for each pipe. Which of them show depends on who is there.
	local gauges: { Gauge } = {}
	for pipe = 1, 3 do
		local back = Kit.frame(panel, 0, 30, 80, 232, Kit.INK, 1)
		local label = Kit.centered(back, 0, 0, 80, 20, 14, Kit.DIM)
		Kit.fit(label)
		local tube = Kit.frame(back, (80 - GAUGE_W) / 2, GAUGE_Y - 30, GAUGE_W, GAUGE_H, Kit.ROW)
		tube.Name = `Gauge{pipe}`
		round(tube, 5)
		local band = Kit.frame(tube, 0, 0, GAUGE_W, 10, Kit.GREEN, 0.55)
		band.Name = "Band"
		band.ZIndex = 4
		-- Past this it bursts.
		Kit.frame(tube, 0, 0, GAUGE_W, 10, HOT, 0.35).ZIndex = 4
		local needle = Kit.frame(tube, -9, 0, GAUGE_W + 18, 6, Kit.WHITE)
		needle.Name = "Needle"
		needle.AnchorPoint = Vector2.new(0, 0.5)
		needle.ZIndex = 6
		gauges[pipe] = { back = back, tube = tube, glass = Kit.stroke(tube, PIPE, 0, 3), band = band, needle = needle, label = label, shown = 0.5 }
	end
	local turn = Kit.button(root, 2, 226, 110, 44, 16, function() end)
	turn.Text = "OTHER WHEEL"
	turn.TextColor3 = Kit.AMBER
	turn.ZIndex = 9
	turn.Visible = false

	local function isAlone(): boolean
		return not state.manned[3 - side]
	end
	local function letGo()
		grabbed = nil
		shutKey, openKey = false, false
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
		if isPress and input.UserInputState == Enum.UserInputState.Begin and state then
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
		elseif input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Right or input.KeyCode == Enum.KeyCode.ButtonA then
			shutKey = false
		elseif input.KeyCode == Enum.KeyCode.Left or input.KeyCode == Enum.KeyCode.ButtonX then
			openKey = false
		end
	end)
	local began = UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Right or input.KeyCode == Enum.KeyCode.ButtonA then
			shutKey = true
		elseif input.KeyCode == Enum.KeyCode.Left or input.KeyCode == Enum.KeyCode.ButtonX then
			openKey = true
		elseif input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.ButtonY then
			turnOver()
		end
	end)

	-- How far the hands move the wheel this frame, in turns, and whether one is on it.
	local function pushed(dt: number): (number, boolean)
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
			return math.clamp(push, -Rules.FASTEST * dt, Rules.FASTEST * dt), true
		end
		return ((if shutKey then 1 else 0) - (if openKey then 1 else 0)) * KEY_SPEED * dt, shutKey or openKey
	end

	local function drawGauges(dt: number, alone: boolean)
		-- The partner's and the main's, or with nobody there, all three.
		local order = if alone then { side, Rules.MIDDLE, 3 - side } else { 3 - side, Rules.MIDDLE }
		local edge = TEAL
		for pipe, gauge in gauges do
			local place = table.find(order, pipe)
			gauge.back.Visible = place ~= nil
			if not place then
				continue
			end
			local info = state.pipes[pipe]
			local wheel = state.wheels[pipe]
			gauge.back.Position = UDim2.fromOffset(SIDE_W * (place - 0.5) / #order - 40, 30)
			gauge.shown += (info.at - gauge.shown) * (1 - math.exp(-9 * dt))
			gauge.band.Position = UDim2.fromScale(0, 1 - info.target - state.half)
			gauge.band.Size = UDim2.fromScale(1, state.half * 2)
			gauge.band.BackgroundTransparency = if info.isIn then 0.15 else 0.55
			gauge.needle.Position = UDim2.new(0, -9, 1 - math.clamp(gauge.shown, 0.01, 0.99), 0)
			gauge.needle.BackgroundColor3 = if info.isIn then Kit.GREEN elseif info.at > 0.85 then HOT else Kit.WHITE
			local mode = if wheel then wheel.mode else "Calm"
			local isEon = mode ~= "Calm"
			local tint = if mode == "Eon" then HOT elseif isEon then Kit.AMBER elseif info.isIn then Kit.GREEN else PIPE
			-- EON's hand on it: the glass blinks.
			gauge.glass.Color = if isEon and math.sin(clock * 20) < 0 then PIPE else tint
			gauge.glass.Thickness = if isEon then 6 else 3
			if isEon then
				edge = tint
			end
			gauge.label.Text = if pipe == Rules.MIDDLE then "MAIN" elseif isEon then "EON" elseif alone then (if pipe == shown then "THIS" else "OTHER") else "PARTNER"
			gauge.label.TextColor3 = if isEon then tint else Kit.DIM
		end
		panelStroke.Color = edge
		panelStroke.Thickness = if edge == TEAL then 1 else 4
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
			unsent = 0
		end
		local wheel = state.wheels[shown]
		local push, isHeld = pushed(dt)
		turned += push
		unsent += push
		sinceSend += dt
		if (unsent ~= 0 and sinceSend >= SEND_EVERY) or (isHeld and sinceSend >= HOLD_EVERY) then
			api.send(if shown == side then "Wind" else "WindOther", unsent)
			unsent, sinceSend = 0, 0
		end
		-- Towards what the server says, gently.
		turned += (wheel.turned + unsent - turned) * (1 - math.exp(-4 * dt))
		if push ~= 0 and clock >= creakAt then
			creakAt = clock + 0.24
			api.sound("Tick")
		end

		-- Its own wheel only shows EON once it turns.
		local isTurning = wheel.mode == "Eon" or (alone and wheel.mode == "Warn")
		local color = if wheel.mode == "Eon" then HOT elseif isTurning then Kit.AMBER else TEAL
		rim.Color = color
		local shake = if GuiService.ReducedMotionEnabled or not isTurning then 0 else math.sin(clock * 60) * 3
		holder.Position = UDim2.fromOffset(CENTRE_X + shake, CENTRE_Y)
		holder.Rotation = turned * 360
		-- The water in this pipe says little: only that there is some.
		flow.BackgroundColor3 = color
		for index, lamp in lamps do
			lamp.BackgroundColor3 = if index <= state.lit then Kit.GREEN else DEEP
		end
		drawGauges(dt, alone)
		turn.Visible = alone
	end)

	local function drawLamps(many: number)
		for index = #lamps + 1, many do
			local lamp = Kit.frame(panel, SIDE_W / 2 + (index - (many + 1) / 2) * 24 - 8, 8, 16, 16, DEEP)
			lamp.Name = "Lamp"
			lamp.ZIndex = 5
			round(lamp, 8)
			Kit.stroke(lamp, Kit.WHITE, 0.3, 2)
			lamps[index] = lamp
		end
	end

	return {
		draw = function(new: any)
			local old = state
			state = new
			drawLamps(new.lamps)
			if not old then
				turned = new.wheels[shown].turned
				for pipe, gauge in gauges do
					gauge.shown = new.pipes[pipe].at
				end
				return
			end
			if new.bursts > old.bursts then
				-- Too much in one pipe, and the wheels spin back.
				letGo()
				unsent = 0
				api.sound("Bad")
				api.sound("Hiss")
				api.shake()
			elseif new.lit > old.lit then
				api.sound("Good")
				api.sound("Hiss")
			end
			for index = 1, 2 do
				-- The partner's wheel, or either of them for somebody alone.
				local isSeen = index ~= side or isAlone()
				local mode, before = new.wheels[index].mode, old.wheels[index].mode
				if mode == "Warn" and before ~= "Warn" and isSeen then
					api.sound("Thunk")
				elseif mode == "Eon" and before ~= "Eon" then
					api.sound("Valve")
				end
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
