--!strict
-- POWER. Two amber busbars and a row of breakers. Each breaker carries a load,
-- shown as blocks. Throw them up or down until neither bar is past its limit.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

local W = 520
local AMBER = Color3.fromRGB(255, 160, 45)
local HOT = Color3.fromRGB(255, 62, 40)
local COPPER = Color3.fromRGB(150, 82, 30)
local IRON = Color3.fromRGB(34, 27, 20)
local COUNTS = { 4, 5, 5, 6, 6 }
local SLACK = { 1, 1, 0, 0, 0 }
local MEDDLE = { 0, 0, 7, 6, 5 } -- seconds between EON throwing one back
local HOLD_SECONDS = 1.1
local LEVER_TOP, LEVER_BOTTOM = 8, 66

local KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
}

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

type Bar = { fill: Frame, frame: Frame, stroke: UIStroke }

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local rng = Random.new(seed)
	local count = COUNTS[level]
	local loads: { number } = {}
	local total = 0
	for index = 1, count do
		loads[index] = rng:NextInteger(1, 5)
		total += loads[index]
	end
	-- The best split there is, so it can always be done.
	local best = total
	for mask = 0, 2 ^ count - 1 do
		local up = 0
		for index = 1, count do
			if bit32.btest(mask, bit32.lshift(1, index - 1)) then
				up += loads[index]
			end
		end
		best = math.min(best, math.max(up, total - up))
	end
	local limit = best + SLACK[level]
	local most = total -- a bar as long as this would carry everything

	local isUp: { boolean } = {}
	local function sums(): (number, number)
		local up = 0
		for index = 1, count do
			up += if isUp[index] then loads[index] else 0
		end
		return up, total - up
	end
	for index = 1, count do
		isUp[index] = true
	end
	isUp[rng:NextInteger(1, count)] = false
	local a, b = sums()
	if a <= limit and b <= limit then
		for index = 1, count do
			isUp[index] = true
		end
	end

	local function bar(y: number): Bar
		local f = Kit.frame(area, 10, y, W - 20, 26, IRON)
		round(f, 4)
		local fill = Kit.frame(f, 0, 0, 10, 26, AMBER)
		round(fill, 4)
		-- The limit: past this it burns.
		local mark = Kit.frame(f, (W - 20) * limit / most, -5, 4, 36, Kit.WHITE)
		mark.ZIndex = 3
		return { fill = fill, frame = f, stroke = Kit.stroke(f, COPPER, 0, 2) }
	end
	local top, bottom = bar(6), bar(238)

	local levers: { Frame } = {}
	local wires: { { Frame } } = {}
	local shownAt: { number } = {}
	local pitch = (W - 20) / count
	local won = false
	local held = 0

	local function throw(index: number, byEon: boolean)
		if won or not levers[index] then
			return
		end
		isUp[index] = not isUp[index]
		held = 0
		levers[index].BackgroundColor3 = if byEon then HOT else AMBER
		api.sound("Breaker")
	end

	for index = 1, count do
		local x = 10 + (index - 1) * pitch + pitch / 2
		local up = Kit.frame(area, x - 5, 32, 10, 34, AMBER)
		local down = Kit.frame(area, x - 5, 204, 10, 34, AMBER)
		wires[index] = { up, down }
		local plate = Instance.new("TextButton")
		plate.Text = ""
		plate.AutoButtonColor = false
		plate.Position = UDim2.fromOffset(x - 36, 66)
		plate.Size = UDim2.fromOffset(72, 138)
		plate.BackgroundColor3 = IRON
		plate.BorderSizePixel = 0
		plate.Parent = area
		round(plate, 5)
		Kit.stroke(plate, COPPER, 0.1, 2)
		-- The slot and its lever.
		local slot = Kit.frame(plate, 9, 6, 24, 126, Color3.fromRGB(10, 8, 6))
		round(slot, 6)
		local lever = Kit.frame(plate, 5, if isUp[index] then LEVER_TOP else LEVER_BOTTOM, 32, 62, AMBER)
		round(lever, 5)
		Kit.frame(lever, 5, 27, 22, 3, IRON)
		Kit.frame(lever, 5, 33, 22, 3, IRON)
		levers[index] = lever
		shownAt[index] = lever.Position.Y.Offset
		-- Its load, as blocks.
		for block = 1, loads[index] do
			local piece = Kit.frame(plate, 46, 130 - block * 24, 18, 19, AMBER, 0.1)
			round(piece, 3)
		end
		plate.Activated:Connect(function()
			throw(index, false)
		end)
	end

	local keys = UserInputService.InputBegan:Connect(function(input)
		local index = KEYS[input.KeyCode]
		if index and index <= count then
			throw(index, false)
		end
	end)

	local clock, meddleAt = 0, MEDDLE[level]
	local shownA, shownB = 0, 0
	local step = RunService.RenderStepped:Connect(function(dt)
		if won then
			return
		end
		clock += dt
		local upLoad, downLoad = sums()
		local ease = 1 - math.exp(-14 * dt)
		shownA += (upLoad - shownA) * ease
		shownB += (downLoad - shownB) * ease
		for _, pair in { { top, shownA, upLoad }, { bottom, shownB, downLoad } } do
			local one, shown, real = pair[1] :: Bar, pair[2] :: number, pair[3] :: number
			local isOver = real > limit
			-- An overloaded bar trembles.
			local shiver = if isOver then math.sin(clock * 50) * 1.5 else 0
			one.fill.Size = UDim2.fromOffset(math.max(6, (W - 20) * shown / most + shiver), 26)
			one.fill.BackgroundColor3 = if isOver then HOT elseif held > 0 then Kit.GREEN else AMBER
			one.stroke.Color = if isOver then HOT else COPPER
		end
		for index = 1, count do
			local goal = if isUp[index] then LEVER_TOP else LEVER_BOTTOM
			shownAt[index] += (goal - shownAt[index]) * (1 - math.exp(-26 * dt))
			levers[index].Position = UDim2.fromOffset(5, shownAt[index])
			levers[index].BackgroundColor3 = levers[index].BackgroundColor3:Lerp(AMBER, math.min(1, dt * 2))
			wires[index][1].BackgroundColor3 = if isUp[index] then AMBER else IRON
			wires[index][2].BackgroundColor3 = if isUp[index] then IRON else AMBER
		end
		if upLoad <= limit and downLoad <= limit then
			held += dt
			if held >= HOLD_SECONDS then
				won = true
				api.sound("Good")
				api.win()
			end
			return
		end
		held = 0
		if MEDDLE[level] > 0 and clock >= meddleAt then
			meddleAt = clock + MEDDLE[level]
			throw(rng:NextInteger(1, count), true)
		end
	end)

	return function()
		keys:Disconnect()
		step:Disconnect()
	end
end

local Breakers: Types.Game = {
	goal = "Throw the breakers. Keep both bars under the line",
	start = start,
}

return Breakers
