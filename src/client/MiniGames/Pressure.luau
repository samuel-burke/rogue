--!strict
-- COOLANT. Climbing gauges. Hold a gauge to vent it, which pushes the others up a little.
-- Keep every gauge in the green together until the bar at the top is full.
--
-- EON fights for it: gauges surge, and it jams a vent for a moment, one that is needed
-- soon. The vent is amber before it goes, so there is just time to let it out first.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

type Gauge = {
	button: TextButton,
	frameStroke: UIStroke,
	fill: Frame,
	needle: Frame,
	tubeStroke: UIStroke,
	band: Frame,
	valve: Frame,
	valveStroke: UIStroke,
	valveText: TextLabel,
	status: TextLabel,
	value: number,
	shown: number,
	rate: number,
	surge: number,
	warn: number, -- seconds until EON jams its vent
	jam: number, -- seconds it is jammed for
	flash: number,
	venting: boolean,
}

local W, H = 520, 270
local TUBE_Y, TUBE_H = 46, 156
local COLUMN_Y = 28
local BAND_LOW, BAND_HIGH = 0.34, 0.68
local DRAIN = 0.25
local JAM_WARN = 1.1
local JAM_SECONDS = { 1.6, 1.7, 1.8, 2, 2.2 } -- by level
local JAM_EVERY = { 5.5, 5.2, 5, 4.8, 4.5 }

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local tier = math.clamp(math.floor(level), 1, 5)
	local rng = Random.new(seed)
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false

	-- One hand must be able to keep up: vent speed stays well above all climbs added up.
	local count = if tier >= 4 then 4 else 3
	local climb = if tier >= 4 then 0.034 + tier * 0.003 else 0.04 + tier * 0.005
	local ventSpeed = 0.6
	local push = 0.02
	local needed = 5.6 + tier * 0.4

	local track = Kit.frame(root, 8, 4, W - 16, 16, Kit.ROW)
	local trackStroke = Kit.stroke(track, Kit.CYAN, 0.5)
	local bar = Kit.frame(track, 0, 0, 0, 16, Kit.GREEN)
	bar.Size = UDim2.fromScale(0, 1)
	local barText = Kit.centered(track, 0, 0, W - 16, 16, 13, Kit.WHITE)
	barText.ZIndex = 2

	local gauges: { Gauge } = {}
	local pitch = W / count
	local columnW = 118

	for index = 1, count do
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(pitch * (index - 0.5) - columnW / 2, COLUMN_Y)
		button.Size = UDim2.fromOffset(columnW, H - COLUMN_Y - 2)
		button.BackgroundColor3 = Kit.BACK
		button.BackgroundTransparency = 0.25
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = root

		local top = TUBE_Y - COLUMN_Y
		local tube = Kit.frame(button, 36, top, 46, TUBE_H, Kit.INK)
		local band = Kit.frame(tube, 0, 0, 46, 1, Kit.GREEN, 0.75)
		band.Position = UDim2.fromScale(0, 1 - BAND_HIGH)
		band.Size = UDim2.fromScale(1, BAND_HIGH - BAND_LOW)
		local fill = Kit.frame(tube, 8, 0, 30, 1, Kit.CYAN, 0.1)
		fill.AnchorPoint = Vector2.new(0, 1)
		fill.Position = UDim2.new(0, 8, 1, 0)
		local fade = Instance.new("UIGradient")
		fade.Rotation = 90
		fade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(70, 70, 80))
		fade.Parent = fill
		local needle = Kit.frame(tube, -6, 0, 58, 3, Kit.WHITE)
		needle.AnchorPoint = Vector2.new(0, 0.5)
		needle.ZIndex = 3
		for step = 1, 4 do
			Kit.frame(button, 88, top + TUBE_H * step / 5, if step % 2 == 0 then 12 else 7, 1, Kit.DIM, 0.3)
		end

		local status = Kit.centered(button, 0, 1, columnW, 16, 13, Kit.DIM)
		local valve = Kit.frame(button, 8, top + TUBE_H + 8, columnW - 16, 48, Kit.ROW)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = valve
		local valveText = Kit.centered(valve, 0, 0, columnW - 16, 48, 18, Kit.WHITE)
		valveText.Text = "VENT"

		gauges[index] = {
			button = button,
			frameStroke = Kit.stroke(button, Kit.CYAN, 0.75),
			fill = fill,
			needle = needle,
			tubeStroke = Kit.stroke(tube, Kit.CYAN, 0.4),
			band = band,
			valve = valve,
			valveStroke = Kit.stroke(valve, Kit.CYAN, 0.4),
			valveText = valveText,
			status = status,
			value = rng:NextNumber(0.62, 0.82),
			shown = 0,
			rate = climb * rng:NextNumber(0.75, 1.25),
			surge = 0,
			warn = 0,
			jam = 0,
			flash = 0,
			venting = false,
		}
	end

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	-- Which gauge each finger, mouse button or gamepad button is holding.
	local holds: { [InputObject]: number } = {}

	local function canHold(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.ButtonA
	end

	for index, gauge in gauges do
		table.insert(connections, gauge.button.InputBegan:Connect(function(input: InputObject)
			if stopped or won or not canHold(input) or holds[input] then
				return
			end
			holds[input] = index
			sound("Tap")
		end))
	end

	table.insert(connections, UserInputService.InputEnded:Connect(function(input: InputObject)
		if not canHold(input) then
			return
		end
		holds[input] = nil
		-- A mouse or gamepad button may come back as a different object.
		if input.UserInputType ~= Enum.UserInputType.Touch then
			for other in holds do
				if other.UserInputType == input.UserInputType and other.KeyCode == input.KeyCode then
					holds[other] = nil
				end
			end
		end
	end))
	table.insert(connections, UserInputService.WindowFocusReleased:Connect(function()
		table.clear(holds)
	end))

	local clock = 0
	local steady = 0
	local wasGreen = false
	local surgeIn = 2.5
	local jamIn = JAM_EVERY[tier] * 0.7
	local tickIn = 0
	local goodIn = 0

	local function draw(gauge: Gauge, dt: number)
		gauge.shown += (gauge.value - gauge.shown) * (1 - math.exp(-16 * dt))
		gauge.flash = math.max(0, gauge.flash - dt * 1.5)
		local green = gauge.value >= BAND_LOW and gauge.value <= BAND_HIGH
		local danger = gauge.value > 0.84
		local blink = math.sin(clock * 22) > 0

		local color = if green then Kit.GREEN elseif gauge.value < BAND_LOW then Kit.CYAN elseif danger then Kit.RED else Kit.AMBER
		-- The liquid trembles more as it nears the top.
		local tremble = math.sin(clock * 41 + gauge.rate * 900) * (0.003 + math.max(0, gauge.shown - 0.6) * 0.03)
		local height = math.clamp(gauge.shown + tremble, 0, 1)
		gauge.fill.Size = UDim2.new(0, 30, height, 0)
		gauge.fill.BackgroundColor3 = color:Lerp(Kit.WHITE, gauge.flash * 0.8)
		gauge.needle.Position = UDim2.new(0, -6, 1 - height, 0)
		gauge.needle.BackgroundColor3 = color:Lerp(Kit.WHITE, 0.5)
		gauge.band.BackgroundTransparency = if green then 0.6 else 0.8
		gauge.tubeStroke.Color = if gauge.flash > 0 then Kit.RED else color
		gauge.tubeStroke.Thickness = if danger and blink then 3 else 1
		gauge.frameStroke.Color = color
		gauge.frameStroke.Transparency = if danger and blink then 0 else 0.75
		gauge.button.BackgroundColor3 = Kit.BACK:Lerp(Kit.RED, math.max(gauge.flash * 0.6, if danger and blink then 0.22 else 0))

		if gauge.flash > 0.4 then
			gauge.status.Text = "BURST"
		elseif danger then
			gauge.status.Text = "DANGER"
		elseif gauge.surge > 0 then
			gauge.status.Text = "SURGE"
		elseif green then
			gauge.status.Text = "STABLE"
		elseif gauge.value < BAND_LOW then
			gauge.status.Text = "LOW"
		else
			gauge.status.Text = "HIGH"
		end
		gauge.status.TextColor3 = if gauge.surge > 0 and not danger then Kit.AMBER else color

		local isJammed, isGoing = gauge.jam > 0, gauge.warn > 0 and blink
		gauge.valve.BackgroundColor3 = if isJammed then Color3.fromRGB(70, 14, 12) elseif gauge.venting then Kit.CYAN else Kit.ROW
		gauge.valveText.TextColor3 = if gauge.venting then Kit.INK else Kit.WHITE
		gauge.valveText.Text = if isJammed then "JAMMED" elseif gauge.venting then "VENTING" else "VENT"
		local shake = if gauge.venting then math.sin(clock * 70) * 1.5 else 0
		gauge.valveText.Position = UDim2.fromOffset(shake, 0)
		gauge.valveStroke.Color = if isJammed then Kit.RED elseif gauge.warn > 0 then Kit.AMBER else Kit.CYAN
		gauge.valveStroke.Thickness = if gauge.venting or isJammed or isGoing then 3 else 1
	end

	local function drawBar(allGreen: boolean)
		local part = math.clamp(steady / needed, 0, 1)
		bar.Size = UDim2.fromScale(part, 1)
		bar.BackgroundColor3 = if allGreen then Kit.GREEN else Kit.AMBER
		bar.BackgroundTransparency = if allGreen then 0.25 + 0.15 * math.sin(clock * 10) else 0.5
		trackStroke.Color = if allGreen then Kit.GREEN else Kit.AMBER
		barText.Text = if won then "PRESSURE STABLE" elseif allGreen then `{math.floor(part * 100)}%` else "UNSTABLE"
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt
		if won then
			for _, gauge in gauges do
				draw(gauge, dt)
			end
			drawBar(true)
			return
		end

		surgeIn -= dt
		if surgeIn <= 0 then
			surgeIn = rng:NextNumber(2.4, 4.2) - tier * 0.15
			gauges[rng:NextInteger(1, count)].surge = 1.2
		end

		-- EON's hand on a vent: the fullest one that is not burning yet.
		jamIn -= dt
		if jamIn <= 0 then
			jamIn = JAM_EVERY[tier] * rng:NextNumber(0.85, 1.2)
			local fullest: Gauge? = nil
			for _, gauge in gauges do
				if gauge.value < 0.75 and (not fullest or gauge.value > fullest.value) then
					fullest = gauge
				end
			end
			if fullest then
				fullest.warn = JAM_WARN
				sound("Thunk")
			end
		end

		local venting = 0
		for _, gauge in gauges do
			gauge.venting = false
			gauge.jam = math.max(0, gauge.jam - dt)
			if gauge.warn > 0 then
				gauge.warn = math.max(0, gauge.warn - dt)
				if gauge.warn <= 0 then
					gauge.jam = JAM_SECONDS[tier]
					sound("Bolt")
				end
			end
		end
		for _, index in holds do
			gauges[index].venting = gauges[index].jam <= 0
		end
		for _, gauge in gauges do
			if gauge.venting then
				venting += 1
			end
		end

		local allGreen = true
		local anyDanger = false
		local bursts = 0
		for _, gauge in gauges do
			gauge.surge = math.max(0, gauge.surge - dt)
			local speed = gauge.rate * (if gauge.surge > 0 then 1.6 + tier * 0.1 else 1)
			local others = venting - (if gauge.venting then 1 else 0)
			speed += push * others
			if gauge.venting then
				speed -= ventSpeed
			end
			gauge.value = math.max(0.02, gauge.value + speed * dt)
			if gauge.value >= 1 then
				gauge.value = (BAND_LOW + BAND_HIGH) / 2
				gauge.flash = 1
				gauge.surge = 0
				bursts += 1
			end
			if gauge.value < BAND_LOW or gauge.value > BAND_HIGH then
				allGreen = false
			end
			if gauge.value > 0.84 then
				anyDanger = true
			end
		end

		steady = if allGreen then steady + dt else math.max(0, steady - DRAIN * dt)
		if steady >= needed then
			won = true
			table.clear(holds)
			for _, gauge in gauges do
				gauge.venting = false
			end
		end
		for _, gauge in gauges do
			draw(gauge, dt)
		end
		drawBar(allGreen)

		-- The panel may close during any of these calls, so each one checks first.
		if won then
			sound("Good")
			if not stopped then
				api.win()
			end
			return
		end
		goodIn -= dt
		if allGreen and not wasGreen and goodIn <= 0 then
			goodIn = 1
			sound("Good")
		end
		wasGreen = allGreen
		tickIn -= dt
		if anyDanger and tickIn <= 0 then
			tickIn = 0.35
			sound("Tick")
		end
		for _ = 1, bursts do
			sound("Bad")
			if not stopped then
				api.slip()
			end
		end
	end))

	if api.isGamepad then
		GuiService.SelectedObject = gauges[1].button
	end

	-- The last picture stays up; whoever owns the area clears it.
	return function()
		if stopped then
			return
		end
		stopped = true
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		table.clear(holds)
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Pressure: Types.Game = {
	goal = "",
	start = start,
}

return Pressure
