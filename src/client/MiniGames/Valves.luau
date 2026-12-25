--!strict
-- WATER. Three hand wheels on three pipes out of one main. What one keeps back goes into
-- the two others, and all three needles have to stand in their bands together
-- (shared/Cyber/WaterBalance.luau). To the right is shut, to the left is open.
--
-- EON fights for it. Each time the needles stand, a lamp lights and it sends a surge
-- down the main. And it takes hold of a wheel and turns it back: the rim is amber first,
-- then red. A hand on the wheel stops it, and so does one that is there already.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Water = require(ReplicatedStorage.Shared.Cyber.WaterBalance)

local W = 520
local TEAL = Color3.fromRGB(40, 205, 205)
local DEEP = Color3.fromRGB(9, 44, 50)
local PIPE = Color3.fromRGB(28, 74, 82)
local HOT = Color3.fromRGB(255, 90, 60)
type Tune = {
	lamps: { number }, -- how often it has to be balanced
	half: { number }, -- half a band
	least: { number }, -- turns to wind, on each of two wheels
	most: { number },
	every: { number }, -- seconds between EON's hands, about
	warn: { number }, -- how long a rim is amber
	back: { number }, -- turns EON takes back if nobody stops it
}
local TUNE: Tune = {
	lamps = { 2, 2, 3, 3, 3 },
	half = { 0.095, 0.08, 0.082, 0.072, 0.066 },
	least = { 0.45, 0.5, 0.45, 0.5, 0.55 },
	most = { 0.65, 0.9, 0.7, 0.85, 0.95 },
	every = { 4.6, 4.2, 4.4, 4, 3.8 },
	warn = { 1, 0.95, 0.9, 0.8, 0.75 },
	back = { 0.6, 0.65, 0.7, 0.75, 0.8 },
}
local HOLD = 0.5 -- how long they have to stand
local REST = 1.2 -- after a surge, before EON's next hand
local EON_SPEED = 0.8 -- turns a second
local FASTEST = 1.7
local KEY_SPEED = 0.8
local BURST = 0.98 -- of a gauge
local RADIUS = 58
local CENTRE_Y = 160
local WHEEL_X, GAUGE_X = 66, 138 -- in a column
local GAUGE_Y, GAUGE_H, GAUGE_W = 58, 196, 24

type Wheel = {
	x: number,
	holder: Frame,
	rim: UIStroke,
	flow: Frame,
	needle: Frame,
	band: Frame,
	tube: UIStroke,
	shown: number, -- where the needle is drawn
	shownTurn: number,
	mode: string, -- "Calm", "Warn" or "Eon"
	modeEnds: number,
}

local KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
}

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local random = Water.rng(seed)
	for _ = 1, 3 do
		random()
	end
	local water = Water.new(random, TUNE.half[level])
	Water.upset(water, random, TUNE.least[level], TUNE.most[level])

	local wheels: { Wheel } = {}
	local grabbed: number? = nil
	local grabInput: InputObject? = nil
	local pointer = Vector2.zero
	local lastAngle = 0
	local picked = 1 -- by the keys
	local usesKeys = api.isGamepad
	local shutKey, openKey = false, false
	local won = false
	local clock, creakAt = 0, 0
	local standing = 0
	local lit = 0
	local handAt = TUNE.every[level] * (0.7 + 0.3 * random())

	-- The main along the top feeds them all.
	local main = Kit.frame(area, 0, 8, W, 34, PIPE)
	round(main, 8)
	local stream = Kit.frame(main, 0, 7, W, 6, TEAL, 0.5)
	local lamps: { Frame } = {}
	for index = 1, TUNE.lamps[level] do
		local lamp = Kit.frame(area, W - 16 - (TUNE.lamps[level] + 1 - index) * 24, 17, 16, 16, DEEP)
		lamp.Name = "Lamp"
		lamp.ZIndex = 5
		round(lamp, 8)
		Kit.stroke(lamp, Kit.WHITE, 0.3, 2)
		lamps[index] = lamp
	end

	local pitch = W / Water.PIPES
	for index = 1, Water.PIPES do
		local left = pitch * (index - 1)
		local x = left + WHEEL_X
		local pipe = Kit.frame(area, x - 22, 36, 44, 234, PIPE)
		pipe.ZIndex = 1
		local flow = Kit.frame(pipe, 8, 0, 28, 234, TEAL)
		for _, y in { 76, 228 } do
			local flange = Kit.frame(area, x - 30, y, 60, 12, Color3.fromRGB(52, 110, 118))
			flange.ZIndex = 2
			round(flange, 3)
		end
		local holder = Kit.frame(area, x, CENTRE_Y, RADIUS * 2, RADIUS * 2, DEEP, 0.35)
		holder.Name = `Wheel{index}`
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.ZIndex = 4
		round(holder, RADIUS)
		local rim = Kit.stroke(holder, TEAL, 0, 11)
		for spoke = 0, 2 do
			local s = Kit.frame(holder, RADIUS, RADIUS, RADIUS * 2, 10, TEAL)
			s.AnchorPoint = Vector2.new(0.5, 0.5)
			s.Rotation = spoke * 60
			s.ZIndex = 4
		end
		-- One spoke end is marked, so the turning shows.
		local knob = Kit.frame(holder, RADIUS, 4, 20, 20, Kit.WHITE)
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.ZIndex = 6
		round(knob, 10)
		local hub = Kit.frame(holder, RADIUS, RADIUS, 32, 32, DEEP)
		hub.AnchorPoint = Vector2.new(0.5, 0.5)
		hub.ZIndex = 5
		round(hub, 16)
		Kit.stroke(hub, TEAL, 0, 4)

		-- The gauge of this pipe: a band to be in, and a needle.
		local tube = Kit.frame(area, left + GAUGE_X, GAUGE_Y, GAUGE_W, GAUGE_H, Kit.INK)
		tube.Name = `Gauge{index}`
		tube.ZIndex = 3
		round(tube, 4)
		local glass = Kit.stroke(tube, PIPE, 0, 3)
		local band = Kit.frame(tube, 0, 0, GAUGE_W, 10, Kit.GREEN, 0.55)
		band.Name = "Band"
		band.ZIndex = 4
		band.Position = UDim2.fromScale(0, 1 - water.target[index] - water.half)
		band.Size = UDim2.fromScale(1, water.half * 2)
		-- Past this it bursts.
		local top = Kit.frame(tube, 0, 0, GAUGE_W, 10, HOT, 0.35)
		top.ZIndex = 4
		local needle = Kit.frame(tube, -8, 0, GAUGE_W + 16, 5, Kit.WHITE)
		needle.Name = "Needle"
		needle.AnchorPoint = Vector2.new(0, 0.5)
		needle.ZIndex = 6

		local wheel: Wheel = {
			x = x,
			holder = holder,
			rim = rim,
			flow = flow,
			needle = needle,
			band = band,
			tube = glass,
			shown = Water.pressure(water, index),
			shownTurn = 0,
			mode = "Calm",
			modeEnds = 0,
		}
		wheels[index] = wheel
		holder.Active = true
		holder.InputBegan:Connect(function(input)
			local isPress = input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
			if isPress and input.UserInputState == Enum.UserInputState.Begin and not won then
				grabbed, grabInput = index, input
				usesKeys = false
				pointer = Vector2.new(input.Position.X, input.Position.Y)
				local middle = holder.AbsolutePosition + holder.AbsoluteSize / 2
				lastAngle = math.atan2(pointer.Y - middle.Y, pointer.X - middle.X)
				api.sound("Tap")
			end
		end)
	end

	local moved = UserInputService.InputChanged:Connect(function(input)
		if grabInput and (input == grabInput or (input.UserInputType == Enum.UserInputType.MouseMovement and grabInput.UserInputType == Enum.UserInputType.MouseButton1)) then
			pointer = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		if input == grabInput or (grabInput and input.UserInputType == grabInput.UserInputType and input.UserInputType == Enum.UserInputType.MouseButton1) then
			grabbed, grabInput = nil, nil
		elseif input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Right or input.KeyCode == Enum.KeyCode.ButtonA then
			shutKey = false
		elseif input.KeyCode == Enum.KeyCode.Left or input.KeyCode == Enum.KeyCode.ButtonX then
			openKey = false
		end
	end)
	-- 1 to 3 pick a wheel. The right arrow or the space bar winds it shut, the left one open.
	local began = UserInputService.InputBegan:Connect(function(input)
		local key = input.KeyCode
		if KEYS[key] then
			picked, usesKeys = KEYS[key], true
		elseif key == Enum.KeyCode.Tab or key == Enum.KeyCode.ButtonR1 then
			picked, usesKeys = picked % Water.PIPES + 1, true
		elseif key == Enum.KeyCode.ButtonL1 then
			picked, usesKeys = (picked - 2) % Water.PIPES + 1, true
		elseif key == Enum.KeyCode.Space or key == Enum.KeyCode.Right or key == Enum.KeyCode.ButtonA then
			shutKey, usesKeys = true, true
		elseif key == Enum.KeyCode.Left or key == Enum.KeyCode.ButtonX then
			openKey, usesKeys = true, true
		end
	end)

	local function letGo()
		grabbed, grabInput = nil, nil
		shutKey, openKey = false, false
	end

	local function calmAll()
		for _, wheel in wheels do
			wheel.mode = "Calm"
		end
	end

	-- EON sends more of it down the main, and what stood stands no longer.
	local function surge()
		letGo()
		calmAll()
		Water.upset(water, random, TUNE.least[level], TUNE.most[level])
		handAt = clock + REST + TUNE.every[level] * (0.4 + 0.5 * random())
		api.sound("Hiss")
	end

	-- What the hand does this frame: which wheel, and how far, in turns.
	local function hand(dt: number): (number?, number)
		if grabbed then
			local holder = wheels[grabbed].holder
			local away = pointer - (holder.AbsolutePosition + holder.AbsoluteSize / 2)
			local push = 0
			if away.Magnitude > 8 then
				local angle = math.atan2(away.Y, away.X)
				local delta = (angle - lastAngle + math.pi) % (math.pi * 2) - math.pi
				lastAngle = angle
				push = math.clamp(delta / (math.pi * 2), -FASTEST * dt, FASTEST * dt)
			end
			return grabbed, push
		elseif shutKey or openKey then
			return picked, (if shutKey then KEY_SPEED else 0) * dt - (if openKey then KEY_SPEED else 0) * dt
		end
		return nil, 0
	end

	-- EON's hand on a wheel nobody holds: amber, then it turns back what was wound.
	local function eon(dt: number, held: number?)
		if clock >= handAt then
			handAt = clock + TUNE.every[level] * (0.8 + 0.4 * random())
			local free: { number } = {}
			for index, wheel in wheels do
				if index ~= held and wheel.mode == "Calm" then
					table.insert(free, index)
				end
			end
			local one = wheels[free[1 + math.floor(random() * #free)]]
			if one then
				one.mode, one.modeEnds = "Warn", clock + TUNE.warn[level]
			end
		end
		for index, wheel in wheels do
			if wheel.mode == "Calm" then
				continue
			elseif index == held then
				-- Two hands on it, and it lets go.
				wheel.mode = "Calm"
				api.sound("Thunk")
			elseif wheel.mode == "Warn" and clock >= wheel.modeEnds then
				wheel.mode, wheel.modeEnds = "Eon", clock + TUNE.back[level] / EON_SPEED
				api.sound("Valve")
			elseif wheel.mode == "Eon" then
				-- It opens them. From a pipe that is full already it takes water instead.
				local way = if Water.pressure(water, index) > 0.8 then 1 else -1
				Water.wind(water, index, way * EON_SPEED * dt)
				if clock >= wheel.modeEnds then
					wheel.mode = "Calm"
				end
			end
		end
	end

	local function draw(dt: number, held: number?)
		local ease = 1 - math.exp(-14 * dt)
		local isMoving = not GuiService.ReducedMotionEnabled
		for index, wheel in wheels do
			local pressure = Water.pressure(water, index)
			wheel.shown += (pressure - wheel.shown) * ease
			wheel.shownTurn += (water.turned[index] - wheel.shownTurn) * (1 - math.exp(-30 * dt))
			local isIn = won or Water.isIn(water, index)
			local shown = math.clamp(wheel.shown, 0.01, 0.99)
			local color = if wheel.mode == "Eon" then HOT elseif wheel.mode == "Warn" then Kit.AMBER elseif won then Kit.GREEN else TEAL
			wheel.rim.Color = color
			wheel.rim.Thickness = if usesKeys and picked == index and not won then 15 else 11
			local shake = if wheel.mode ~= "Calm" and isMoving then math.sin(clock * 70) * 2.5 else 0
			wheel.holder.Position = UDim2.fromOffset(wheel.x + shake, CENTRE_Y)
			wheel.holder.Rotation = wheel.shownTurn * 360
			wheel.needle.Position = UDim2.new(0, -8, 1 - shown, 0)
			wheel.needle.BackgroundColor3 = if isIn then Kit.GREEN elseif pressure > 0.85 then HOT else Kit.WHITE
			wheel.band.BackgroundTransparency = if isIn then 0.15 else 0.55
			wheel.tube.Color = if isIn then Kit.GREEN elseif pressure > 0.85 then HOT else PIPE
			-- As much water as there is pressure.
			local width = 34 * math.clamp(wheel.shown, 0.05, 1)
			wheel.flow.Size = UDim2.fromOffset(width, 234)
			wheel.flow.Position = UDim2.fromOffset(22 - width / 2, 0)
			wheel.flow.BackgroundColor3 = if pressure > 0.85 then HOT else TEAL
		end
		stream.BackgroundTransparency = if held then 0.3 else 0.5
	end

	local step = RunService.RenderStepped:Connect(function(delta)
		if won then
			return
		end
		local dt = math.min(delta, 0.1)
		clock += dt
		local held, push = hand(dt)
		if held and push ~= 0 then
			Water.wind(water, held, push)
			if clock >= creakAt then
				creakAt = clock + 0.22
				api.sound("Tick")
			end
		end
		eon(dt, held)

		for index in wheels do
			if Water.pressure(water, index) >= BURST then
				-- Too much in one pipe. The wheels spin back to where they began.
				water.turned = { 0, 0, 0 }
				letGo()
				calmAll()
				Water.upset(water, random, TUNE.least[level], TUNE.most[level])
				api.sound("Hiss")
				api.slip()
				break
			end
		end

		standing = if Water.isBalanced(water) then standing + dt else 0
		if standing >= HOLD then
			standing = 0
			lit += 1
			lamps[lit].BackgroundColor3 = Kit.GREEN
			api.sound("Good")
			if lit == #lamps then
				won = true
				calmAll()
				draw(dt, nil)
				api.win()
				return
			end
			surge()
		elseif lamps[lit + 1] then
			lamps[lit + 1].BackgroundColor3 = if standing > 0 then Kit.AMBER else DEEP
		end
		draw(dt, held)
	end)
	draw(1, nil)

	return function()
		moved:Disconnect()
		ended:Disconnect()
		began:Disconnect()
		step:Disconnect()
	end
end

local Valves: Types.Game = {
	goal = "",
	start = start,
}

return Valves
