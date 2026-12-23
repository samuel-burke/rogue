--!strict
-- Live wires. Join each severed wire to the socket with the same letter and colour,
-- by dragging, or by picking the left end and then the right one.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

type End = {
	button: TextButton,
	stroke: UIStroke,
	y: number,
	goalY: number,
	joined: boolean,
	shake: number,
}

type Wire = {
	color: Color3,
	left: End,
	right: End,
	segments: { Frame },
	tipX: number,
	tipY: number,
	flash: number,
}

type Spark = { frame: Frame, x: number, y: number, vx: number, vy: number, life: number }

local W, H = 520, 270
local PLATE_W, PLATE_H = 92, 44
local LEFT_X, RIGHT_X = 8, W - 8 - PLATE_W
local WIRE_START, WIRE_END = LEFT_X + PLATE_W, RIGHT_X
local WIRE_COUNTS = { 4, 5, 5, 6, 6 }
local COLORS = {
	Color3.fromRGB(255, 82, 70),
	Color3.fromRGB(255, 190, 70),
	Color3.fromRGB(90, 240, 150),
	Color3.fromRGB(80, 190, 255),
	Color3.fromRGB(190, 125, 255),
	Color3.fromRGB(225, 235, 240),
}
-- Letters that are hard to mistake for each other.
local LETTERS = { "A", "F", "K", "R", "X", "3" }

-- A bright core that fades out to a glow on both sides.
local GLOW = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.34, 0.76),
	NumberSequenceKeypoint.new(0.4, 0),
	NumberSequenceKeypoint.new(0.6, 0),
	NumberSequenceKeypoint.new(0.66, 0.76),
	NumberSequenceKeypoint.new(1, 1),
})

local function shuffled(count: number, rng: Random): { number }
	local order: { number } = {}
	for index = 1, count do
		order[index] = index
	end
	for index = count, 2, -1 do
		local other = rng:NextInteger(1, index)
		order[index], order[other] = order[other], order[index]
	end
	return order
end

-- Bends a chain of short pieces along a curve. Scale is used for the positions
-- because offsets are whole pixels, which would make the wire jitter.
local function bend(segments: { Frame }, ax: number, ay: number, bx: number, by: number, sway: number)
	local reach = math.max(20, math.abs(bx - ax) * 0.5)
	local x1, y1 = ax + reach, ay + sway
	local x2, y2 = bx - reach, by + sway
	local px, py = ax, ay
	local count = #segments
	for index = 1, count do
		local segment = segments[index]
		local t = index / count
		local u = 1 - t
		local x = u * u * u * ax + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t * bx
		local y = u * u * u * ay + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t * by
		local dx, dy = x - px, y - py
		local length = math.sqrt(dx * dx + dy * dy)
		segment.Position = UDim2.fromScale((px + x) / 2 / W, (py + y) / 2 / H)
		segment.Size = UDim2.fromScale((length + 2) / W, 16 / H)
		segment.Rotation = math.deg(math.atan2(dy, dx))
		px, py = x, y
	end
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local tier = math.clamp(math.floor(level), 1, 5)
	local rng = Random.new(seed)
	local looks = Random.new()
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false

	local count = WIRE_COUNTS[tier]
	local pitch = math.min(62, H / count)
	local top = (H - pitch * count) / 2 + pitch / 2
	local pieces = math.floor(42 / count)

	local function makeEnd(x: number, slot: number, letter: string, color: Color3): End
		local y = top + (slot - 1) * pitch
		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(0, 0.5)
		button.Position = UDim2.fromOffset(x, y)
		button.Size = UDim2.fromOffset(PLATE_W, PLATE_H)
		button.BackgroundColor3 = Kit.ROW:Lerp(color, 0.16)
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.FontFace = Kit.BOLD
		button.TextSize = 28
		button.TextColor3 = color
		button.Text = letter
		button.ZIndex = 3
		button.Parent = root
		return {
			button = button,
			stroke = Kit.stroke(button, color, 0.45, 1),
			y = y,
			goalY = y,
			joined = false,
			shake = 0,
		}
	end

	-- Wire number k is always slot leftOrder[k] on the left, rightOrder[k] on the right.
	local colorOrder = shuffled(#COLORS, rng)
	local letterOrder = shuffled(#LETTERS, rng)
	local leftOrder = shuffled(count, rng)
	local rightOrder = shuffled(count, rng)
	for _ = 1, 20 do
		local straight = 0
		for k = 1, count do
			if leftOrder[k] == rightOrder[k] then
				straight += 1
			end
		end
		if straight == 0 then
			break
		end
		rightOrder = shuffled(count, rng)
	end

	local wires: { Wire } = {}
	for k = 1, count do
		local color = COLORS[colorOrder[k]]
		local letter = LETTERS[letterOrder[k]]
		local segments: { Frame } = {}
		for index = 1, pieces do
			local segment = Kit.frame(root, 0, 0, 1, 1, Color3.new(1, 1, 1))
			segment.AnchorPoint = Vector2.new(0.5, 0.5)
			segment.ZIndex = 2
			local fade = Instance.new("UIGradient")
			fade.Rotation = 90
			fade.Transparency = GLOW
			fade.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, color),
				ColorSequenceKeypoint.new(0.38, color),
				ColorSequenceKeypoint.new(0.5, color:Lerp(Color3.new(1, 1, 1), 0.65)),
				ColorSequenceKeypoint.new(0.62, color),
				ColorSequenceKeypoint.new(1, color),
			})
			fade.Parent = segment
			segments[index] = segment
		end
		local left = makeEnd(LEFT_X, leftOrder[k], letter, color)
		wires[k] = {
			color = color,
			left = left,
			right = makeEnd(RIGHT_X, rightOrder[k], letter, color),
			segments = segments,
			tipX = WIRE_START + 40,
			tipY = left.y,
			flash = 0,
		}
	end

	local sparks: { Spark } = {}
	for index = 1, 10 do
		local frame = Kit.frame(root, 0, 0, 3, 3, Kit.WHITE)
		frame.Visible = false
		frame.ZIndex = 5
		sparks[index] = { frame = frame, x = 0, y = 0, vx = 0, vy = 0, life = 0 }
	end
	local nextSpark = 1

	local function emit(x: number, y: number, color: Color3, amount: number)
		for _ = 1, amount do
			local spark = sparks[nextSpark]
			nextSpark = nextSpark % #sparks + 1
			local angle = looks:NextNumber(0, math.pi * 2)
			local speed = looks:NextNumber(60, 210)
			spark.x, spark.y = x, y
			spark.vx, spark.vy = math.cos(angle) * speed, math.sin(angle) * speed - 40
			spark.life = looks:NextNumber(0.2, 0.45)
			spark.frame.BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), 0.5)
			spark.frame.Visible = true
		end
	end

	local picked = 0
	local dragInput: InputObject? = nil
	local dragX, dragY = 0, 0
	local dragFromX, dragFromY = 0, 0
	local joinedCount = 0

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	-- Moves the gamepad's highlight to the highest loose end on one side.
	local function focus(leftSide: boolean)
		if stopped or won or not api.isGamepad then
			return
		end
		local best: End? = nil
		for _, wire in wires do
			local candidate = if leftSide then wire.left else wire.right
			if not candidate.joined and (best == nil or candidate.goalY < best.goalY) then
				best = candidate
			end
		end
		if best then
			GuiService.SelectedObject = best.button
		end
	end

	local function toArea(position: Vector3): (number, number)
		local scale = math.max(root.AbsoluteSize.X / W, 0.01)
		local corner = root.AbsolutePosition
		return (position.X - corner.X) / scale, (position.Y - corner.Y) / scale
	end

	local function pick(k: number)
		if stopped or won or wires[k].left.joined then
			return
		end
		picked = k
		wires[k].flash = 0.6
		emit(wires[k].tipX, wires[k].tipY, wires[k].color, 2)
		sound("Tap")
	end

	local function join(k: number, target: number)
		local wire = wires[k]
		local socket = wires[target].right
		if stopped or won or wire.left.joined or socket.joined then
			return
		end
		picked = 0
		dragInput = nil
		if k ~= target then
			wire.left.shake = 0.35
			socket.shake = 0.35
			emit(WIRE_END, socket.y, Kit.RED, 8)
			focus(true)
			sound("Bad")
			if not stopped then
				api.slip()
			end
			return
		end
		wire.left.joined = true
		socket.joined = true
		wire.left.button.Selectable = false
		socket.button.Selectable = false
		wire.flash = 1
		joinedCount += 1
		emit(WIRE_END, socket.y, wire.color, 6)
		if joinedCount == count then
			won = true
			for _, each in wires do
				each.flash = 1
			end
		end
		focus(true)
		sound("Good")
		if won and not stopped then
			api.win()
		end
	end

	local function socketAt(x: number, y: number): number
		if x < RIGHT_X - 28 or x > W + 20 then
			return 0
		end
		local best, bestGap = 0, 30
		for k, wire in wires do
			local gap = math.abs(wire.right.y - y)
			if not wire.right.joined and gap < bestGap then
				best, bestGap = k, gap
			end
		end
		return best
	end

	for k, wire in wires do
		table.insert(connections, wire.left.button.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
				return
			end
			if stopped or won or dragInput or wire.left.joined then
				return
			end
			dragInput = input
			dragX, dragY = toArea(input.Position)
			dragFromX, dragFromY = dragX, dragY
			pick(k)
		end))
		table.insert(connections, wire.left.button.Activated:Connect(function(input: InputObject)
			local kind = input.UserInputType
			-- Mouse and touch were already handled when the press began.
			if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
				return
			end
			pick(k)
			if picked == k then
				focus(false)
			end
		end))
		table.insert(connections, wire.right.button.Activated:Connect(function()
			if picked > 0 then
				join(picked, k)
			end
		end))
	end

	table.insert(connections, UserInputService.InputChanged:Connect(function(input: InputObject)
		local held = dragInput
		if not held then
			return
		end
		local isMouse = held.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement
		if input == held or isMouse then
			dragX, dragY = toArea(input.Position)
		end
	end))

	table.insert(connections, UserInputService.InputEnded:Connect(function(input: InputObject)
		local held = dragInput
		if not held then
			return
		end
		local isMouse = held.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseButton1
		if input ~= held and not isMouse then
			return
		end
		dragX, dragY = toArea(input.Position)
		dragInput = nil
		if picked == 0 then
			return
		end
		local target = socketAt(dragX, dragY)
		if target > 0 then
			join(picked, target)
		elseif math.abs(dragX - dragFromX) + math.abs(dragY - dragFromY) > 30 then
			-- Dropped in mid air. A plain tap keeps the wire picked instead.
			picked = 0
		end
	end))

	-- From level 3, two loose ends shiver and then trade places.
	local swapEvery = if tier >= 3 then 6.2 - tier * 0.6 else math.huge
	local swapIn = swapEvery
	local warning = 0
	local swapA: End? = nil
	local swapB: End? = nil

	local function chooseSwap()
		local onLeft = picked == 0 and rng:NextNumber() < 0.35
		local loose: { End } = {}
		for _, wire in wires do
			local candidate = if onLeft then wire.left else wire.right
			if not candidate.joined then
				table.insert(loose, candidate)
			end
		end
		if #loose < 2 then
			return
		end
		local first = rng:NextInteger(1, #loose)
		local second = (first - 1 + rng:NextInteger(1, #loose - 1)) % #loose + 1
		swapA, swapB = loose[first], loose[second]
		warning = 0.55
	end

	local function doSwap()
		local a, b = swapA, swapB
		swapA, swapB = nil, nil
		if not a or not b or a.joined or b.joined then
			return
		end
		a.goalY, b.goalY = b.goalY, a.goalY
		local x = if a.button.Position.X.Offset < W / 2 then WIRE_START else WIRE_END
		emit(x, a.y, Kit.AMBER, 4)
		emit(x, b.y, Kit.AMBER, 4)
		sound("Tick")
	end

	local clock = 0

	local function drawEnd(item: End, x: number, active: boolean, dt: number)
		item.y += (item.goalY - item.y) * (1 - math.exp(-14 * dt))
		item.shake = math.max(0, item.shake - dt)
		local offset = 0
		if item.shake > 0 then
			offset = math.sin(clock * 75) * 5 * math.min(1, item.shake * 4)
		elseif not item.joined and (item == swapA or item == swapB) then
			offset = math.sin(clock * 60) * 2.5
		end
		item.button.Position = UDim2.fromOffset(x + offset, item.y)
		local stroke = item.stroke
		stroke.Thickness = if active then 3 elseif item.joined then 2 else 1
		stroke.Transparency = if active or item.joined then 0 else 0.45
		item.button.BackgroundTransparency = if item.joined then 0.35 else 0
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt

		if not won and tier >= 3 then
			if warning > 0 then
				warning -= dt
				if warning <= 0 then
					doSwap()
				end
			else
				swapIn -= dt
				if swapIn <= 0 then
					swapIn = swapEvery * rng:NextNumber(0.8, 1.2)
					chooseSwap()
				end
			end
		end

		for k, wire in wires do
			local active = picked == k
			drawEnd(wire.left, LEFT_X, active, dt)
			drawEnd(wire.right, RIGHT_X, false, dt)
			wire.flash = math.max(0, wire.flash - dt * 1.6)

			local goalX, goalY = WIRE_START + 42 + math.sin(clock * 2 + k) * 4, wire.left.y + 9 + math.sin(clock * 2.7 + k * 2) * 4
			local speed = 14
			if wire.left.joined then
				goalX, goalY = WIRE_END, wire.right.y
				speed = 30
			elseif active and dragInput then
				goalX, goalY = dragX, dragY
				speed = 40
			elseif active then
				goalX = WIRE_START + 120 + math.sin(clock * 5) * 8
				goalY = wire.left.y + math.sin(clock * 7) * 7
			end
			local follow = 1 - math.exp(-speed * dt)
			wire.tipX += (goalX - wire.tipX) * follow
			wire.tipY += (goalY - wire.tipY) * follow
			local sway = math.sin(clock * 3 + k * 1.7) * (if wire.left.joined then 3 else 6)
			bend(wire.segments, WIRE_START, wire.left.y, wire.tipX, wire.tipY, sway)

			-- Loose wires flicker, joined ones hum with a pulse running along them.
			local flicker = if active or wire.left.joined then 0 elseif looks:NextNumber() < 0.08 then 0.6 else 0.25
			for index, segment in wire.segments do
				local dim = flicker
				if wire.left.joined then
					dim = 0.16 + 0.16 * math.sin(clock * 9 - index * 0.9)
				end
				segment.BackgroundTransparency = math.clamp(dim - wire.flash, 0, 1)
			end
			if not wire.left.joined and looks:NextNumber() < dt * (if active then 9 else 0.8) then
				emit(wire.tipX, wire.tipY, wire.color, 1)
			end
		end

		for _, spark in sparks do
			if spark.life > 0 then
				spark.life -= dt
				spark.vy += 420 * dt
				spark.x += spark.vx * dt
				spark.y += spark.vy * dt
				spark.frame.Position = UDim2.fromOffset(spark.x, spark.y)
				spark.frame.BackgroundTransparency = math.clamp(1 - spark.life * 4, 0, 1)
				if spark.life <= 0 then
					spark.frame.Visible = false
				end
			end
		end
	end))

	focus(true)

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
		if won then
			for _, wire in wires do
				wire.right.y = wire.right.goalY
				bend(wire.segments, WIRE_START, wire.left.y, WIRE_END, wire.right.y, 0)
				wire.right.button.Position = UDim2.fromOffset(RIGHT_X, wire.right.y)
				for _, segment in wire.segments do
					segment.BackgroundTransparency = 0
				end
			end
			for _, spark in sparks do
				spark.frame.Visible = false
			end
		end
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Splice: Types.Game = {
	goal = "Join the wires that match",
	start = start,
}

return Splice
