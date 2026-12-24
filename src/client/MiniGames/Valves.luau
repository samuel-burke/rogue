--!strict
-- WATER. Big hand wheels on teal pipes. Drag round and round to wind each one
-- shut. When a pipe surges, let go, or the wheel kicks back.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

local W = 520
local TEAL = Color3.fromRGB(40, 205, 205)
local DEEP = Color3.fromRGB(9, 44, 50)
local PIPE = Color3.fromRGB(28, 74, 82)
local HOT = Color3.fromRGB(255, 90, 60)
type Tune = {
	counts: { number },
	turns: { number },
	calm: { number }, -- seconds between surges, about
	first: { number }, -- the first one, from and to
	surge: number,
	slack: { number }, -- turns a second that a wheel nobody holds runs back
}
local NORMAL: Tune = {
	counts = { 2, 2, 3, 3, 3 },
	turns = { 2, 2.6, 2, 2.4, 2.8 },
	calm = { 3.4, 3, 2.8, 2.4, 2 },
	first = { 3, 4.5 },
	surge = 0.8,
	slack = { 0, 0, 0, 0, 0 },
}
-- A hunting day. Each level adds one thing: surges, a third wheel, more to
-- wind, then wheels that run back when you leave them half shut. There is
-- always another wheel to go to when one surges, but for the last.
local SHORT: Tune = {
	counts = { 2, 2, 3, 3, 3 },
	turns = { 2.4, 2.8, 2.3, 2.9, 3.1 },
	calm = { math.huge, 2.8, 2.6, 2.3, 2 },
	first = { 1.6, 3.4 },
	surge = 0.5,
	slack = { 0, 0, 0, 0, 0.12 },
}
local WARN_SECONDS = 0.55
local FASTEST = 1.7 -- turns a second
local STEADY = 0.45 -- just holding on, without dragging
local KEY_SPEED = 0.8
local RADIUS = 66
local CENTRE_Y = 176

type Wheel = {
	x: number,
	holder: Frame,
	rim: UIStroke,
	hub: Frame,
	flow: Frame,
	lamp: Frame,
	turned: number,
	mode: string, -- "Calm", "Warn", "Surge" or "Shut"
	modeEnds: number,
	kicked: boolean,
	shake: number,
}

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local rng = Random.new(seed)
	local isShort = api.isShort == true
	local tune = if isShort then SHORT else NORMAL
	local count, needed = tune.counts[level], tune.turns[level]
	local wheels: { Wheel } = {}
	local grabbed: Wheel? = nil
	local grabInput: InputObject? = nil
	local pointer = Vector2.zero
	local lastAngle = 0
	local isKeyDown = false
	local won = false

	-- One long pipe along the top feeds them all.
	local main = Kit.frame(area, 0, 8, W, 34, PIPE)
	round(main, 8)
	Kit.frame(main, 0, 7, W, 6, TEAL, 0.5)

	for index = 1, count do
		local x = W * (index - 0.5) / count
		local pipe = Kit.frame(area, x - 22, 36, 44, 234, PIPE)
		pipe.ZIndex = 1
		local flow = Kit.frame(pipe, 8, 0, 28, 234, TEAL)
		for _, y in { 62, 214 } do
			local flange = Kit.frame(area, x - 30, y + 14, 60, 12, Color3.fromRGB(52, 110, 118))
			flange.ZIndex = 2
			round(flange, 3)
		end
		local holder = Kit.frame(area, x, CENTRE_Y, RADIUS * 2, RADIUS * 2, DEEP, 0.35)
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.ZIndex = 4
		round(holder, RADIUS)
		local rim = Kit.stroke(holder, TEAL, 0, 12)
		for spoke = 0, 2 do
			local s = Kit.frame(holder, RADIUS, RADIUS, RADIUS * 2, 11, TEAL)
			s.AnchorPoint = Vector2.new(0.5, 0.5)
			s.Rotation = spoke * 60
			s.ZIndex = 4
		end
		-- One spoke end is marked, so the turning shows.
		local knob = Kit.frame(holder, RADIUS, 4, 20, 20, Kit.WHITE)
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.ZIndex = 6
		round(knob, 10)
		local hub = Kit.frame(holder, RADIUS, RADIUS, 34, 34, DEEP)
		hub.AnchorPoint = Vector2.new(0.5, 0.5)
		hub.ZIndex = 5
		round(hub, 17)
		Kit.stroke(hub, TEAL, 0, 4)
		local lamp = Kit.frame(area, x - 9, 16, 18, 18, TEAL)
		lamp.ZIndex = 5
		round(lamp, 9)
		local wheel: Wheel = {
			x = x,
			holder = holder,
			rim = rim,
			hub = hub,
			flow = flow,
			lamp = lamp,
			turned = 0,
			mode = "Calm",
			modeEnds = if tune.calm[level] == math.huge then math.huge else rng:NextNumber(tune.first[1], tune.first[2]),
			kicked = false,
			shake = 0,
		}
		wheels[index] = wheel
		holder.Active = true
		holder.InputBegan:Connect(function(input)
			local isPress = input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
			if isPress and input.UserInputState == Enum.UserInputState.Begin and wheel.mode ~= "Shut" and not won then
				grabbed = wheel
				grabInput = input
				pointer = Vector2.new(input.Position.X, input.Position.Y)
				local middle = holder.AbsolutePosition + holder.AbsoluteSize / 2
				lastAngle = math.atan2(pointer.Y - middle.Y, pointer.X - middle.X)
				api.sound("Tap")
			end
		end)
	end

	-- The first level shows what to do: a dot that goes round the first wheel,
	-- the way it winds shut, until a hand is on one.
	local hint: Frame? = nil
	if isShort and level == 1 then
		local dot = Kit.frame(area, wheels[1].x, CENTRE_Y - RADIUS, 30, 30, Kit.WHITE, 0.25)
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.ZIndex = 7
		round(dot, 15)
		hint = dot
	end

	local moved = UserInputService.InputChanged:Connect(function(input)
		if grabInput and (input == grabInput or (input.UserInputType == Enum.UserInputType.MouseMovement and grabInput.UserInputType == Enum.UserInputType.MouseButton1)) then
			pointer = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		if input == grabInput or (grabInput and input.UserInputType == grabInput.UserInputType and input.UserInputType == Enum.UserInputType.MouseButton1) then
			grabbed, grabInput = nil, nil
		elseif input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			isKeyDown = false
		end
	end)
	local began = UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			isKeyDown = true
		end
	end)

	local clock, creakAt = 0, 0
	local step = RunService.RenderStepped:Connect(function(dt)
		if won then
			return
		end
		clock += dt

		if hint then
			local angle = clock * math.pi * 1.4 - math.pi / 2
			hint.Position = UDim2.fromOffset(wheels[1].x + math.cos(angle) * RADIUS, CENTRE_Y + math.sin(angle) * RADIUS)
			if grabbed or isKeyDown then
				hint:Destroy()
				hint = nil
			end
		end

		-- How far the hand has moved the wheel this frame, in turns.
		local held = grabbed
		local push = 0
		if held then
			local middle = held.holder.AbsolutePosition + held.holder.AbsoluteSize / 2
			local away = pointer - middle
			if away.Magnitude > 8 then
				local angle = math.atan2(away.Y, away.X)
				local delta = (angle - lastAngle + math.pi) % (math.pi * 2) - math.pi
				lastAngle = angle
				push = math.clamp(delta / (math.pi * 2), -FASTEST * dt, FASTEST * dt)
			end
			-- Clockwise tightens. Going back the other way loosens it again.
			if push >= 0 then
				push = math.max(push, STEADY * dt)
			end
		elseif isKeyDown then
			for _, wheel in wheels do
				if wheel.mode ~= "Shut" then
					held = wheel
					push = KEY_SPEED * dt
					break
				end
			end
		end

		local isAllShut = true
		for _, wheel in wheels do
			if wheel.mode ~= "Shut" then
				isAllShut = false
				if clock >= wheel.modeEnds then
					if wheel.mode == "Calm" then
						wheel.mode, wheel.modeEnds = "Warn", clock + WARN_SECONDS
						if wheel == held then
							api.sound("Hiss")
						end
					elseif wheel.mode == "Warn" then
						wheel.mode, wheel.modeEnds, wheel.kicked = "Surge", clock + tune.surge, false
					else
						wheel.mode, wheel.modeEnds = "Calm", clock + tune.calm[level] * rng:NextNumber(0.75, 1.3)
					end
				end
				if wheel == held then
					if wheel.mode == "Surge" then
						if not wheel.kicked then
							wheel.kicked = true
							wheel.turned = math.max(0, wheel.turned - 0.6)
							grabbed, grabInput, isKeyDown = nil, nil, false
							api.sound("Bad")
							api.slip()
						end
					else
						wheel.turned = math.max(0, wheel.turned + push)
						if clock >= creakAt and push > 0 then
							creakAt = clock + 0.22
							api.sound("Tick")
						end
					end
				elseif tune.slack[level] > 0 then
					wheel.turned = math.max(0, wheel.turned - tune.slack[level] * dt)
				end
				if wheel.turned >= needed then
					wheel.mode = "Shut"
					grabbed, grabInput = nil, nil
					api.sound("Valve")
				end
			end

			local color = if wheel.mode == "Shut"
				then Kit.GREEN
				elseif wheel.mode == "Surge" then HOT
				elseif wheel.mode == "Warn" then Kit.AMBER
				else TEAL
			wheel.rim.Color = color
			wheel.lamp.BackgroundColor3 = color
			local isShaking = (wheel.mode == "Surge" or wheel.mode == "Warn") and not GuiService.ReducedMotionEnabled
			wheel.shake = if isShaking then math.sin(clock * 70) * (if wheel.mode == "Surge" then 4 else 2) else 0
			wheel.holder.Position = UDim2.fromOffset(wheel.x + wheel.shake, CENTRE_Y)
			wheel.holder.Rotation = wheel.turned * 360
			-- The water thins as the valve closes.
			local open = 1 - math.clamp(wheel.turned / needed, 0, 1)
			local width = 28 * open
			wheel.flow.Size = UDim2.fromOffset(width, 234)
			wheel.flow.Position = UDim2.fromOffset(22 - width / 2, 0)
			wheel.flow.BackgroundColor3 = if wheel.mode == "Surge" then HOT else TEAL
		end
		if isAllShut then
			won = true
			api.sound("Good")
			api.win()
		end
	end)

	return function()
		moved:Disconnect()
		ended:Disconnect()
		began:Disconnect()
		step:Disconnect()
	end
end

local Valves: Types.Game = {
	goal = "Wind the wheels shut. Let go when one turns amber",
	start = start,
}

return Valves
