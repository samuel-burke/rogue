--!strict
-- A grid of power traces. Turn the tiles until power runs from the source on
-- the left to the core on the right. From level 3 EON turns dark tiles back.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

type Tile = {
	button: TextButton,
	stroke: UIStroke,
	holder: Frame,
	traces: { Frame },
	-- Which sides are open before turning: up, right, down, left.
	open: { boolean },
	turns: number,
	angle: number,
	lit: boolean,
	-- The tile that feeds this one, or 0 for the source.
	from: number,
	depth: number,
	glow: number,
	flash: number,
	flashColor: Color3,
}

local W, H = 520, 270
local COLUMNS, ROWS = 5, 3
local TILE, PITCH = 80, 84
local LEFT = (W - COLUMNS * PITCH) / 2 + (PITCH - TILE) / 2
local TOP = (H - ROWS * PITCH) / 2 + (PITCH - TILE) / 2
local TRACE = 10
local DARK = Color3.fromRGB(62, 88, 106)

local STRAIGHT = { false, true, false, true }
local ELBOW = { true, true, false, false }
local TEE = { true, true, true, false }

-- Sides are numbered 1 to 4: up, right, down, left. Turning goes clockwise.
local function isOpen(open: { boolean }, turns: number, side: number): boolean
	return open[(side - 1 - turns) % 4 + 1]
end

local function tileIndex(column: number, row: number): number
	return (row - 1) * COLUMNS + column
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
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false

	-- Lay a real route first: along each column, then on to the next.
	local shapes: { { boolean } } = {}
	local sourceRow = rng:NextInteger(1, ROWS)
	local row = sourceRow
	for column = 1, COLUMNS do
		local target = row
		if rng:NextNumber() < 0.4 + tier * 0.09 then
			target = (row - 1 + rng:NextInteger(1, ROWS - 1)) % ROWS + 1
		end
		if target == row then
			shapes[tileIndex(column, row)] = STRAIGHT
		else
			local step = if target > row then 1 else -1
			shapes[tileIndex(column, row)] = ELBOW
			for between = row + step, target - step, step do
				shapes[tileIndex(column, between)] = STRAIGHT
			end
			shapes[tileIndex(column, target)] = ELBOW
		end
		row = target
	end
	local coreRow = row

	local firstTile = tileIndex(1, sourceRow)
	local lastTile = tileIndex(COLUMNS, coreRow)
	local teeShare = if tier >= 3 then 0.2 else 0.1

	local tiles: { Tile } = {}
	for index = 1, COLUMNS * ROWS do
		local shape = shapes[index]
		if not shape then
			shape = if rng:NextNumber() < 0.45 then STRAIGHT else ELBOW
		end
		-- A tee can stand in for either other shape, so the route still works.
		if rng:NextNumber() < teeShare then
			shape = TEE
		end
		local turns = rng:NextInteger(0, 3)
		if index == firstTile then
			-- The first tile never starts connected, so there is always work to do.
			while isOpen(shape, turns, 4) do
				turns = (turns + 1) % 4
			end
		end

		local column = (index - 1) % COLUMNS + 1
		local tileRow = (index - 1) // COLUMNS + 1
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(LEFT + (column - 1) * PITCH, TOP + (tileRow - 1) * PITCH)
		button.Size = UDim2.fromOffset(TILE, TILE)
		button.BackgroundColor3 = Kit.ROW
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = root

		local holder = Kit.layer(button, TILE, TILE)
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = UDim2.fromScale(0.5, 0.5)
		holder.Rotation = turns * 90
		local near = (TILE - TRACE) / 2
		local traces: { Frame } = {}
		if shape == STRAIGHT then
			table.insert(traces, Kit.frame(holder, 0, near, TILE, TRACE, DARK))
		elseif shape == ELBOW then
			table.insert(traces, Kit.frame(holder, near, 0, TRACE, near + TRACE, DARK))
			table.insert(traces, Kit.frame(holder, near, near, TILE - near, TRACE, DARK))
		else
			table.insert(traces, Kit.frame(holder, near, 0, TRACE, TILE, DARK))
			table.insert(traces, Kit.frame(holder, near, near, TILE - near, TRACE, DARK))
		end

		tiles[index] = {
			button = button,
			stroke = Kit.stroke(button, Kit.CYAN, 0.75),
			holder = holder,
			traces = traces,
			open = shape,
			turns = turns,
			angle = turns * 90,
			lit = false,
			from = 0,
			depth = 0,
			glow = 0,
			flash = 0,
			flashColor = Kit.WHITE,
		}
	end

	-- The source feeds in from the left edge, the core takes power at the right.
	local function terminal(x: number, terminalRow: number, text: string, color: Color3): (Frame, UIStroke, TextLabel)
		local plate = Kit.frame(root, x, TOP + (terminalRow - 1) * PITCH + 10, 44, TILE - 20, Kit.INK)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 5)
		corner.Parent = plate
		local label = Kit.centered(plate, 0, 0, 44, TILE - 20, 13, color)
		label.Text = text
		return plate, Kit.stroke(plate, color, 0, 2), label
	end
	local _, sourceStroke = terminal(3, sourceRow, "POWER", Kit.CYAN)
	local corePlate, coreStroke, coreText = terminal(W - 47, coreRow, "CORE", Kit.AMBER)

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	-- Follows the power out from the source. Gives back how many tiles it lights
	-- and whether it reaches the core.
	local function trace(): (number, boolean)
		for _, tile in tiles do
			tile.lit = false
		end
		local first = tiles[firstTile]
		if not isOpen(first.open, first.turns, 4) then
			return 0, false
		end
		first.lit = true
		first.from = 0
		first.depth = 1
		local queue: { number } = { firstTile }
		local at = 1
		while at <= #queue do
			local index = queue[at]
			at += 1
			local tile = tiles[index]
			local column = (index - 1) % COLUMNS + 1
			local tileRow = (index - 1) // COLUMNS + 1
			for side = 1, 4 do
				if isOpen(tile.open, tile.turns, side) then
					local nextColumn = column + (if side == 2 then 1 elseif side == 4 then -1 else 0)
					local nextRow = tileRow + (if side == 3 then 1 elseif side == 1 then -1 else 0)
					if nextColumn >= 1 and nextColumn <= COLUMNS and nextRow >= 1 and nextRow <= ROWS then
						local other = tileIndex(nextColumn, nextRow)
						local neighbour = tiles[other]
						if not neighbour.lit and isOpen(neighbour.open, neighbour.turns, (side + 1) % 4 + 1) then
							neighbour.lit = true
							neighbour.from = index
							neighbour.depth = tile.depth + 1
							table.insert(queue, other)
						end
					end
				end
			end
		end
		local last = tiles[lastTile]
		return #queue, last.lit and isOpen(last.open, last.turns, 2)
	end

	local litCount = trace()

	local function turn(index: number)
		if stopped or won then
			return
		end
		local tile = tiles[index]
		tile.turns += 1
		tile.flash = 0.6
		tile.flashColor = Kit.WHITE
		local before = litCount
		local solved = false
		litCount, solved = trace()
		if solved then
			won = true
			for _, each in tiles do
				if each.lit then
					each.flash = 1
					each.flashColor = Kit.GREEN
				end
			end
			coreText.Text = "ONLINE"
			coreText.TextSize = 11
			coreText.TextColor3 = Kit.GREEN
			coreStroke.Color = Kit.GREEN
			corePlate.BackgroundColor3 = Color3.fromRGB(10, 60, 36)
			sound("Good")
			if not stopped then
				api.win()
			end
		else
			sound(if litCount > before then "Good" else "Tap")
		end
	end

	for index, tile in tiles do
		table.insert(connections, tile.button.Activated:Connect(function()
			turn(index)
		end))
	end

	local meddleEvery = if tier >= 3 then 8 - tier * 0.9 else math.huge
	local meddleIn = meddleEvery
	local marked = 0
	local markLeft = 0

	local function mark()
		local dark: { number } = {}
		for index, tile in tiles do
			if not tile.lit then
				table.insert(dark, index)
			end
		end
		if #dark > 0 then
			marked = dark[rng:NextInteger(1, #dark)]
			markLeft = 0.7
		end
	end

	-- Lighting a marked tile in time saves it.
	local function meddle()
		local tile = tiles[marked]
		marked = 0
		if not tile or tile.lit then
			return
		end
		-- EON must never finish the puzzle by accident.
		for _ = 1, 3 do
			tile.turns += 1
			local solved = false
			litCount, solved = trace()
			if not solved then
				break
			end
		end
		tile.flash = 1
		tile.flashColor = Kit.RED
		sound("Tick")
	end

	local clock = 0

	local function paint(dt: number)
		local ease = 1 - math.exp(-20 * dt)
		for index, tile in tiles do
			tile.angle += (tile.turns * 90 - tile.angle) * ease
			tile.holder.Rotation = tile.angle
			tile.flash = math.max(0, tile.flash - dt * 2.5)

			-- Light runs along the route: each tile waits for the one feeding it.
			local feeder = tiles[tile.from]
			if tile.lit and (feeder == nil or feeder.glow > 0.55) then
				tile.glow = math.min(1, tile.glow + dt * 14)
			elseif not tile.lit then
				tile.glow = math.max(0, tile.glow - dt * 7)
			end

			local pulse = 0.82 + 0.18 * math.sin(clock * 8 - tile.depth * 1.1)
			local live = if won then Kit.GREEN else Kit.CYAN
			local color = DARK:Lerp(live, tile.glow * pulse):Lerp(tile.flashColor, tile.flash * 0.7)
			for _, part in tile.traces do
				part.BackgroundColor3 = color
			end
			tile.button.BackgroundColor3 = Kit.ROW:Lerp(live, tile.glow * 0.16):Lerp(tile.flashColor, tile.flash * 0.25)
			if index == marked and not won then
				local blink = math.sin(clock * 34) > 0
				tile.stroke.Color = Kit.AMBER
				tile.stroke.Transparency = if blink then 0 else 0.6
				tile.stroke.Thickness = 3
				tile.holder.Rotation = tile.angle + math.sin(clock * 60) * 4
			else
				tile.stroke.Color = if tile.flash > 0 then tile.flashColor else live
				tile.stroke.Transparency = 0.75 - 0.5 * math.max(tile.glow, tile.flash)
				tile.stroke.Thickness = 1
			end
		end
		sourceStroke.Transparency = 0.25 + 0.25 * math.sin(clock * 8)
		coreStroke.Transparency = if won then 0 else 0.35 + 0.35 * math.sin(clock * 5)
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt

		if not won and tier >= 3 then
			if marked > 0 then
				markLeft -= dt
				if markLeft <= 0 then
					meddle()
				end
			else
				meddleIn -= dt
				if meddleIn <= 0 then
					meddleIn = meddleEvery * rng:NextNumber(0.8, 1.2)
					mark()
				end
			end
		end

		paint(dt)
	end))

	if api.isGamepad then
		GuiService.SelectedObject = tiles[firstTile].button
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
		if won then
			for _, tile in tiles do
				tile.angle = tile.turns * 90
				tile.glow = if tile.lit then 1 else 0
			end
			paint(0)
		end
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Router: Types.Game = {
	goal = "Turn the tiles. Get power to the core",
	start = start,
}

return Router
