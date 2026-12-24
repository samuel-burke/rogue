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
type Tune = {
	counts: { number },
	slack: { number },
	meddle: { number }, -- seconds between EON throwing one back
	hold: number,
	shifts: { number }, -- how often the load moves once it is balanced
}
local NORMAL: Tune = {
	counts = { 4, 5, 5, 6, 6 },
	slack = { 1, 1, 0, 0, 0 },
	meddle = { 0, 0, 7, 6, 5 },
	hold = 1.1,
	shifts = { 0, 0, 0, 0, 0 },
}
-- A hunting day. Balanced once, the load shifts, and again. Each level adds one
-- thing: a tight line, a fifth breaker, EON's hand on them, then a sixth.
local SHORT: Tune = {
	counts = { 4, 4, 5, 5, 6 },
	slack = { 1, 0, 0, 0, 0 },
	meddle = { 0, 0, 0, 5, 4 },
	hold = 0.4,
	shifts = { 2, 2, 3, 3, 4 },
}
local MOST_LOAD = 5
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

type Bar = { fill: Frame, frame: Frame, stroke: UIStroke, mark: Frame }

-- The load on the top bar for a way to set the breakers, a bit for each.
local function upOf(loads: { number }, mask: number): number
	local up = 0
	for index, load in loads do
		if bit32.btest(mask, bit32.lshift(1, index - 1)) then
			up += load
		end
	end
	return up
end

-- The heavier bar in the best split there is, so it can always be done.
local function bestSplit(loads: { number }, total: number): number
	local best = total
	for mask = 0, 2 ^ #loads - 1 do
		local up = upOf(loads, mask)
		best = math.min(best, math.max(up, total - up))
	end
	return best
end

-- The fewest throws that balance it.
local function throwsLeft(loads: { number }, isUp: { boolean }, total: number, limit: number): number
	local fewest = math.huge
	for mask = 0, 2 ^ #loads - 1 do
		local up = upOf(loads, mask)
		if math.max(up, total - up) <= limit then
			local throws = 0
			for index = 1, #loads do
				if isUp[index] ~= bit32.btest(mask, bit32.lshift(1, index - 1)) then
					throws += 1
				end
			end
			fewest = math.min(fewest, throws)
		end
	end
	return fewest
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local isShort = api.isShort == true
	local tune = if isShort then SHORT else NORMAL
	local rng = Random.new(seed)
	local count = tune.counts[level]
	local loads: { number } = {}
	local total = 0
	local isUp: { boolean } = {}
	local function deal()
		total = 0
		for index = 1, count do
			loads[index] = rng:NextInteger(1, MOST_LOAD)
			total += loads[index]
		end
	end
	deal()
	if isShort then
		-- Two throws at the least, so there is something to do. A row of four
		-- offers that about every other time.
		for _ = 1, 40 do
			for index = 1, count do
				isUp[index] = true
			end
			isUp[rng:NextInteger(1, count)] = false
			if throwsLeft(loads, isUp, total, bestSplit(loads, total) + tune.slack[level]) >= 2 then
				break
			end
			deal()
		end
	end
	local limit = bestSplit(loads, total) + tune.slack[level]
	local most = total -- a bar as long as this would carry everything
	local shiftsLeft = tune.shifts[level]

	local function sums(): (number, number)
		local up = 0
		for index = 1, count do
			up += if isUp[index] then loads[index] else 0
		end
		return up, total - up
	end
	if not isShort then
		for index = 1, count do
			isUp[index] = true
		end
		isUp[rng:NextInteger(1, count)] = false
	end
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
		return { fill = fill, frame = f, stroke = Kit.stroke(f, COPPER, 0, 2), mark = mark }
	end
	local top, bottom = bar(6), bar(238)

	-- One lamp for each time it has to be balanced.
	local lamps: { Frame } = {}
	for index = 1, if shiftsLeft > 0 then shiftsLeft + 1 else 0 do
		local lamp = Kit.frame(area, W - 16 - index * 22, 12, 14, 14, COPPER)
		lamp.ZIndex = 4
		round(lamp, 7)
		Kit.stroke(lamp, Kit.WHITE, 0.3, 2)
		lamps[index] = lamp
	end

	local levers: { Frame } = {}
	local blocks: { { Frame } } = {}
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
		blocks[index] = {}
		for block = 1, if isShort then MOST_LOAD else loads[index] do
			local piece = Kit.frame(plate, 46, 130 - block * 24, 18, 19, AMBER, 0.1)
			round(piece, 3)
			if block > loads[index] then
				piece.Visible = false
			end
			blocks[index][block] = piece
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

	-- Balanced once. Now some of the load moves from one breaker to another, and
	-- the line with it. It takes a throw or two to put right.
	local function shift()
		local ways: { { number } } = {}
		for from = 1, count do
			for to = 1, count do
				for much = 1, loads[from] - 1 do
					if from == to or loads[to] + much > MOST_LOAD then
						continue
					end
					loads[from] -= much
					loads[to] += much
					local throws = throwsLeft(loads, isUp, total, bestSplit(loads, total) + tune.slack[level])
					loads[from] += much
					loads[to] -= much
					if throws >= 1 and throws <= 2 then
						for _ = 1, throws do
							table.insert(ways, { from, to, much }) -- two is better than one
						end
					end
				end
			end
		end
		local way = if #ways > 0 then ways[rng:NextInteger(1, #ways)] else nil
		if way then
			loads[way[1]] -= way[3]
			loads[way[2]] += way[3]
		else
			-- Never seen in testing: EON throws one instead.
			local index = rng:NextInteger(1, count)
			isUp[index] = not isUp[index]
		end
		limit = bestSplit(loads, total) + tune.slack[level]
		for index, column in blocks do
			for block, piece in column do
				local isThere = block <= loads[index]
				if isThere and not piece.Visible then
					piece.BackgroundColor3 = HOT -- it is new here, and cools
				end
				piece.Visible = isThere
			end
		end
		for _, one in { top, bottom } do
			one.mark.Position = UDim2.fromOffset((W - 20) * limit / most, -5)
		end
		api.sound("Tick")
	end

	local clock, meddleAt = 0, tune.meddle[level]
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
			if isShort then
				for _, piece in blocks[index] do
					piece.BackgroundColor3 = piece.BackgroundColor3:Lerp(AMBER, math.min(1, dt * 1.5))
				end
			end
		end
		if upLoad <= limit and downLoad <= limit then
			held += dt
			if held >= tune.hold and shiftsLeft > 0 then
				lamps[tune.shifts[level] + 1 - shiftsLeft].BackgroundColor3 = Kit.GREEN
				shiftsLeft -= 1
				held = 0
				api.sound("Good")
				shift()
			elseif held >= tune.hold then
				won = true
				for _, lamp in lamps do
					lamp.BackgroundColor3 = Kit.GREEN
				end
				api.sound("Good")
				api.win()
			end
			return
		end
		held = 0
		if tune.meddle[level] > 0 and clock >= meddleAt then
			meddleAt = clock + tune.meddle[level]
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
