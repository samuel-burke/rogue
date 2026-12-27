--!strict
-- SILOS. Launch cables hang in a steel frame. The ones EON is using carry big
-- red pulses. Pull those, leave the rest, then slam the blast doors shut.
--
-- EON fights back. It plugs one back in. And when it loses a cable its signal jumps
-- from another one to a safety line, with a spark along the rail: so look again before
-- each pull, a row learned by heart is wrong.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

local W, H = 520, 270
local STEEL = Color3.fromRGB(112, 118, 126)
local DARK = Color3.fromRGB(24, 25, 28)
local RED = Color3.fromRGB(255, 38, 28)
local HAZARD = Color3.fromRGB(240, 190, 30)
type Tune = {
	counts: { number },
	hot: { number },
	gap: { number }, -- seconds between a cable's pulses
	reconnect: { number }, -- seconds between EON plugging one back in
	mostBack: { number }, -- how often it does that at most
	jumps: { number }, -- how often its signal goes to another cable
	tugs: { number }, -- to get one out
	lock: number, -- seconds to hold the doors
}
-- The pulses come thick and fast, so there is no waiting for
-- one, and a cable has to be worked loose. EON plugs them back in, from the
-- first level on. Each level adds one thing: a sixth cable and a signal that jumps,
-- a seventh, more put back, then plugs that hold tighter. Seven cables is as many
-- as a thumb can tell apart.
local TUNE: Tune = {
	counts = { 5, 6, 7, 7, 7 },
	hot = { 2, 3, 4, 4, 4 },
	gap = { 0.3, 0.35, 0.4, 0.5, 0.6 },
	reconnect = { 2.4, 2.8, 3, 3, 3 },
	mostBack = { 1, 1, 1, 2, 2 },
	jumps = { 0, 1, 2, 2, 2 },
	tugs = { 2, 2, 2, 2, 3 },
	lock = 0.45,
}
local PULSE_SECONDS = 0.7
local JUMP_SECONDS = 0.35 -- the spark, from one cable to the other
local FORGIVE = 0.7 -- a pull at a cable EON has only just left costs nothing
local ROPE_TOP, ROPE_LONG, ROPE_SHORT = 30, 160, 46

local KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
}

type Cable = {
	isHot: boolean,
	isOut: boolean,
	rope: Frame,
	plug: Frame,
	pulse: Frame,
	length: number,
	pulseAt: number,
	outAt: number,
	tugs: number,
	tugAt: number,
	leftAt: number, -- when EON's signal went from here
	quietUntil: number, -- no pulse before this
}
type Spark = { frame: Frame, from: number, to: number, age: number }

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local rng = Random.new(seed)
	local count, gap = TUNE.counts[level], TUNE.gap[level]
	local cables: { Cable } = {}
	local clock = 0
	local locking = 0
	local isHolding = false
	local isReady = false
	local won = false
	area.ClipsDescendants = true

	-- The steel frame, and the sockets the cables plug into.
	local rail = Kit.frame(area, 0, 0, W, 30, STEEL)
	round(rail, 3)
	for index = 0, 12 do
		Kit.frame(rail, index * 42 + 6, 11, 24, 8, HAZARD)
	end
	Kit.frame(area, 0, 200, W, 16, STEEL)

	local hot: { boolean } = {}
	for index = 1, count do
		hot[index] = index <= TUNE.hot[level]
	end
	rng:Shuffle(hot)

	local pitch = W / count
	local jumpsLeft = TUNE.jumps[level]
	local sparks: { Spark } = {}

	-- What runs down a cable: a long red pulse, or a short grey one.
	local function dress(cable: Cable)
		cable.pulse.Size = UDim2.fromOffset(14, if cable.isHot then 34 else 12)
		cable.pulse.BackgroundColor3 = if cable.isHot then RED else STEEL
	end

	-- EON's signal goes from one cable that is still in to a safety line. There are as
	-- many to pull as before, only not the same ones.
	local function jump()
		local from: { number }, to: { number } = {}, {}
		for index, cable in cables do
			if not cable.isOut then
				table.insert(if cable.isHot then from else to, index)
			end
		end
		if jumpsLeft <= 0 or #from == 0 or #to == 0 then
			return
		end
		jumpsLeft -= 1
		local a, b = from[rng:NextInteger(1, #from)], to[rng:NextInteger(1, #to)]
		local old, new = cables[a], cables[b]
		old.isHot, new.isHot = false, true
		old.tugs, new.tugs = 0, 0
		old.leftAt = clock
		old.quietUntil = clock + JUMP_SECONDS
		new.quietUntil = clock + JUMP_SECONDS
		-- The first pulse runs from the top as the spark gets there.
		new.pulseAt = new.quietUntil
		dress(old)
		dress(new)
		local spark = Kit.frame(area, (a - 0.5) * pitch, 15, 22, 10, RED)
		spark.AnchorPoint = Vector2.new(0.5, 0.5)
		spark.ZIndex = 6
		round(spark, 5)
		Kit.stroke(spark, Kit.WHITE, 0, 2)
		table.insert(sparks, { frame = spark, from = (a - 0.5) * pitch, to = (b - 0.5) * pitch, age = 0 })
		api.sound("Tick")
	end

	-- EON plugs one of its cables back in. True if there was one out.
	local function plugBack(): boolean
		for _, cable in cables do
			if cable.isHot and cable.isOut then
				cable.isOut = false
				api.sound("Tick")
				return true
			end
		end
		return false
	end

	local function pull(index: number)
		local cable = cables[index]
		if won or isReady or not cable or cable.isOut then
			return
		end
		cable.tugAt = clock
		if not cable.isHot and clock - cable.leftAt < FORGIVE then
			api.sound("Tap") -- the hand was already on its way
			return
		end
		cable.tugs += 1
		if cable.isHot and cable.tugs < TUNE.tugs[level] then
			api.sound("Tap") -- looser, but still in
			return
		end
		cable.tugs = 0
		cable.isOut = true
		cable.outAt = clock
		api.sound("Unplug")
		if not cable.isHot then
			-- A safety line. It drops back in by itself, but it kept EON out: from the
			-- second level on one of its cables goes back in too, so pulling
			-- everything gets nowhere.
			if level > 1 then
				plugBack()
			end
			api.sound("Bad")
			api.slip()
		else
			jump()
		end
	end

	for index = 1, count do
		local x = (index - 0.5) * pitch
		local socket = Kit.frame(area, x - 17, 192, 34, 22, DARK)
		round(socket, 4)
		local rope = Kit.frame(area, x - 7, ROPE_TOP, 14, ROPE_LONG, Color3.fromRGB(46, 48, 54))
		rope.ZIndex = 2
		rope.ClipsDescendants = true
		local pulse = Kit.frame(rope, 0, -40, 14, if hot[index] then 34 else 12, if hot[index] then RED else STEEL)
		pulse.ZIndex = 3
		local plug = Kit.frame(area, x - 15, ROPE_TOP + ROPE_LONG - 12, 30, 34, STEEL)
		plug.ZIndex = 4
		round(plug, 5)
		Kit.frame(plug, 6, 9, 18, 4, DARK).ZIndex = 5
		Kit.frame(plug, 6, 17, 18, 4, DARK).ZIndex = 5
		cables[index] = {
			isHot = hot[index],
			isOut = false,
			rope = rope,
			plug = plug,
			pulse = pulse,
			length = ROPE_LONG,
			pulseAt = rng:NextNumber(0, gap),
			outAt = 0,
			tugs = 0,
			tugAt = -1,
			leftAt = -1,
			quietUntil = 0,
		}
		local button = Instance.new("TextButton")
		button.Text = ""
		button.BackgroundTransparency = 1
		button.Position = UDim2.fromOffset(x - pitch / 2, 30)
		button.Size = UDim2.fromOffset(pitch, 186)
		button.ZIndex = 8
		button.Parent = area
		button.Activated:Connect(function()
			pull(index)
		end)
	end

	-- The blast doors, waiting on both sides.
	local function jaw(isLeft: boolean): Frame
		local f = Kit.frame(area, if isLeft then -270 else W + 10, 0, 260, H, STEEL)
		f.ZIndex = 12
		for index = 0, 6 do
			local stripe = Kit.frame(f, if isLeft then 226 else 0, index * 42, 34, 20, if index % 2 == 0 then HAZARD else DARK)
			stripe.ZIndex = 13
		end
		for _, y in { 60, 190 } do
			local rivet = Kit.frame(f, 100, y, 60, 20, DARK, 0.4)
			rivet.ZIndex = 13
			round(rivet, 10)
		end
		return f
	end
	local left, right = jaw(true), jaw(false)

	local slam, slamStroke = Kit.button(area, 110, 222, 300, 46, 24, function() end)
	slam.Text = "HOLD TO LOCK"
	slam.BackgroundColor3 = DARK
	slam.BackgroundTransparency = 0
	slam.TextColor3 = Color3.fromRGB(90, 94, 100)
	slam.ZIndex = 20
	slamStroke.Color = STEEL
	round(slam, 5)
	slam.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			isHolding = isReady
		end
	end)

	local began = UserInputService.InputBegan:Connect(function(input)
		local index = KEYS[input.KeyCode]
		if index then
			pull(index)
		elseif input.KeyCode == Enum.KeyCode.Space or (input.KeyCode == Enum.KeyCode.ButtonA and isReady) then
			isHolding = isReady
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.Space
			or input.KeyCode == Enum.KeyCode.ButtonA
		then
			isHolding = false
		end
	end)

	local reconnectAt, timesBack = TUNE.reconnect[level], 0
	local step = RunService.RenderStepped:Connect(function(dt)
		if won then
			return
		end
		clock += dt
		local live = 0
		for _, cable in cables do
			if cable.isHot and not cable.isOut then
				live += 1
			end
			if not cable.isHot and cable.isOut and clock - cable.outAt > 1 then
				cable.isOut = false
			end
			-- One that has been tugged hangs a little higher, and jerks.
			local goal = if cable.isOut then ROPE_SHORT else ROPE_LONG - cable.tugs * 16 - math.max(0, 0.12 - (clock - cable.tugAt)) * 200
			cable.length += (goal - cable.length) * (1 - math.exp(-16 * dt))
			cable.rope.Size = UDim2.fromOffset(14, cable.length)
			cable.plug.Position = UDim2.fromOffset(cable.plug.Position.X.Offset, ROPE_TOP + cable.length - 12)
			-- Its signal runs down it now and then.
			local t = (clock - cable.pulseAt) % (PULSE_SECONDS + gap)
			cable.pulse.Visible = not cable.isOut and clock >= cable.quietUntil and t < PULSE_SECONDS
			cable.pulse.Position = UDim2.fromOffset(0, -34 + (ROPE_LONG + 34) * t / PULSE_SECONDS)
		end

		for index = #sparks, 1, -1 do
			local spark = sparks[index]
			spark.age += dt
			local t = math.min(1, spark.age / JUMP_SECONDS)
			spark.frame.Position = UDim2.fromOffset(spark.from + (spark.to - spark.from) * t, 15)
			if t >= 1 then
				spark.frame:Destroy()
				table.remove(sparks, index)
			end
		end

		if not isReady and live == 0 then
			isReady = true
			slam.TextColor3 = Kit.WHITE
			slam.BackgroundColor3 = Color3.fromRGB(150, 24, 18)
			slamStroke.Color = RED
			slamStroke.Transparency = 0
			-- The cables are done with, so it can be as big as a hand.
			slam.Position = UDim2.fromOffset(60, 168)
			slam.Size = UDim2.fromOffset(400, 98)
			slam.TextSize = 38
			api.sound("Klaxon")
		elseif not isReady and TUNE.reconnect[level] > 0 and timesBack < TUNE.mostBack[level] and clock >= reconnectAt then
			reconnectAt = clock + TUNE.reconnect[level]
			if plugBack() then
				timesBack += 1
			end
		end

		locking = if isHolding then locking + dt / TUNE.lock else math.max(0, locking - dt * 3)
		local shut = math.clamp(locking, 0, 1) ^ 2
		left.Position = UDim2.fromOffset(-270 + 270 * shut, 0)
		right.Position = UDim2.fromOffset(W + 10 - 270 * shut, 0)
		if locking >= 1 then
			won = true
			slam.Text = "LOCKED"
			slam.BackgroundColor3 = DARK
			slam.TextColor3 = Kit.GREEN
			api.sound("Bolt")
			api.win()
		end
	end)

	return function()
		began:Disconnect()
		ended:Disconnect()
		step:Disconnect()
	end
end

local Lockout: Types.Game = {
	goal = "Some of these cables are EON's. Theirs pulse long and red",
	start = start,
}

return Lockout
