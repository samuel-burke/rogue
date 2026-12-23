--!strict
-- DDOS. EON floods the front door. Each row is a block of addresses with its
-- owner, its traffic pattern, how long its visits last and its rate. Bots fire
-- identical bursts in step and never stay. Real users are ragged and stay a
-- while. Tap a row to block it. Keep the load bar under the line to win.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.FloodPuzzle)

local W, H = 520, 270
local LIST_W = 410
local HEAD_H = 18
local LIST_Y = 20
local LIST_BOTTOM = 246
local GAP = 3
local BARS = 12
local BAR_W, BAR_GAP = 6, 2
local METER_X, METER_W = 446, 44
local METER_Y, METER_H = 22, 208
local METER_TOP = 1.3 -- the meter shows up to this many times the line
local TICK_SECONDS = 0.2
local RAMP_SECONDS = 1.2
local WAVE_GAP = { 1.4, 1.4, 1.6, 1.4, 1.2 } -- before the flood moves, by level
local WRONG_SECONDS = 1.2
local NOTE_SECONDS = 2.4
local MONO = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold)
local BLOCKED_BACK = Color3.fromRGB(40, 12, 12)
local SPARK = Color3.fromRGB(150, 205, 235)

local KEYS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
}

-- The columns: x, width, header.
local COLUMNS = {
	block = { 16, 98, "SOURCE" },
	owner = { 116, 92, "OWNER" },
	spark = { 210, 96, "PATTERN" },
	session = { 310, 42, "VISIT" },
	rate = { 354, 52, "REQ/S" },
}

type Row = {
	button: TextButton,
	stroke: UIStroke,
	cells: { TextLabel },
	rate: TextLabel,
	bars: { Frame },
	history: { number },
	strike: Frame,
	shown: boolean,
	blocked: boolean,
	refused: number, -- seconds left showing REAL after a wrong block
	flash: number,
	flashColor: Color3,
}

local function round(target: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local tier = math.clamp(math.floor(level), 1, 5)
	local puzzle = Puzzle.generate(seed, tier)
	local count = #puzzle.sources
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false
	local blocked: { [number]: boolean } = {}
	local rows: { Row } = {}
	local live = 1 -- the newest wave on screen
	local ramp = 1
	local gapLeft = 0 -- counting down to the next wave
	local beat = 0
	local tickLeft = 0
	local load = Puzzle.load(puzzle, blocked, live, beat, ramp)
	local shownLoad = 0
	local holdLeft = puzzle.hold
	local noteLeft = 0
	local clock = 0

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	for _, column in COLUMNS do
		local head = Kit.text(root, column[1] :: number, 0, column[2] :: number, HEAD_H, 11, Kit.DIM)
		head.Text = column[3] :: string
	end

	-- The sources.
	local pitch = math.min(36, math.floor((LIST_BOTTOM - LIST_Y + GAP) / count))
	local rowH = pitch - GAP
	local showKeys = not api.isTouch and not api.isGamepad
	for index, source in puzzle.sources do
		local button = Instance.new("TextButton")
		button.Name = "Source" .. index
		button.Position = UDim2.fromOffset(0, LIST_Y + (index - 1) * pitch)
		button.Size = UDim2.fromOffset(LIST_W, rowH)
		button.BackgroundColor3 = Kit.ROW
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = root
		round(button, 4)
		local key = Kit.centered(button, 0, 0, 16, rowH, 11, Kit.DIM)
		key.Text = if showKeys and index <= 9 then tostring(index) else ""
		local blockText = Kit.text(button, COLUMNS.block[1] :: number, 0, COLUMNS.block[2] :: number, rowH, 13, Kit.WHITE)
		blockText.FontFace = MONO
		blockText.TextWrapped = false
		blockText.Text = source.block
		Kit.fit(blockText)
		local owner = Kit.text(button, COLUMNS.owner[1] :: number, 0, COLUMNS.owner[2] :: number, rowH, 12, Kit.WHITE)
		owner.TextWrapped = false
		owner.Text = source.owner
		Kit.fit(owner)
		local session = Kit.text(button, COLUMNS.session[1] :: number, 0, COLUMNS.session[2] :: number, rowH, 14, Kit.WHITE)
		session.Text = Puzzle.duration(source.session)
		local rate = Kit.text(button, COLUMNS.rate[1] :: number, 0, COLUMNS.rate[2] :: number, rowH, 15, Kit.WHITE)
		rate.TextXAlignment = Enum.TextXAlignment.Right
		-- The pattern: the last few ticks as small bars.
		local bars: { Frame } = {}
		local history: { number } = {}
		for n = 1, BARS do
			local bar = Kit.frame(button, (COLUMNS.spark[1] :: number) + (n - 1) * (BAR_W + BAR_GAP), rowH - 3, BAR_W, 0, SPARK)
			bar.AnchorPoint = Vector2.new(0, 1)
			bars[n] = bar
			history[n] = 0
		end
		local strike = Kit.frame(button, 12, rowH / 2 - 1, LIST_W - 24, 2, Kit.RED)
		strike.ZIndex = 3
		strike.Visible = false
		local shown = source.wave <= 1
		button.Selectable = shown
		for _, cell in { blockText, owner, session, rate } do
			cell.Visible = shown
		end
		rows[index] = {
			button = button,
			stroke = Kit.stroke(button, Kit.CYAN, 0.7),
			cells = { blockText, owner, session },
			rate = rate,
			bars = bars,
			history = history,
			strike = strike,
			shown = shown,
			blocked = false,
			refused = 0,
			flash = 0,
			flashColor = Kit.CYAN,
		}
	end

	-- What happened, under the list.
	local status = Kit.text(root, 4, LIST_BOTTOM + 2, LIST_W - 4, H - LIST_BOTTOM - 2, 14, Kit.AMBER)
	Kit.fit(status)

	-- The load meter, with the line.
	local meterTitle = Kit.centered(root, METER_X - 20, 0, METER_W + 40, HEAD_H, 11, Kit.DIM)
	meterTitle.Text = "LOAD"
	local well = Kit.frame(root, METER_X, METER_Y, METER_W, METER_H, Kit.INK)
	round(well, 4)
	Kit.stroke(well, Kit.DIM, 0.5)
	local fill = Kit.frame(well, 0, METER_H, METER_W, 0, Kit.GREEN)
	fill.AnchorPoint = Vector2.new(0, 1)
	round(fill, 4)
	local lineY = METER_Y + METER_H - METER_H / METER_TOP
	local line = Kit.frame(root, METER_X - 10, lineY - 1, METER_W + 20, 3, Kit.RED)
	line.ZIndex = 2
	-- Sits just above the line's right end, so the two never touch.
	local lineText = Kit.text(root, METER_X + METER_W + 2, lineY - 17, 26, 14, 10, Kit.RED)
	lineText.Text = "MAX"
	local holdText = Kit.centered(root, METER_X - 28, METER_Y + METER_H + 4, METER_W + 56, H - METER_Y - METER_H - 4, 16, Kit.WHITE)
	Kit.fit(holdText)

	local function say(text: string, color: Color3)
		status.Text = text
		status.TextColor3 = color
		noteLeft = NOTE_SECONDS
	end

	local function firstOpen(): TextButton?
		for _, row in rows do
			if row.shown and not row.blocked then
				return row.button
			end
		end
		return nil
	end

	local function block(index: number)
		local row = rows[index]
		if stopped or won or not row or not row.shown or row.blocked or row.refused > 0 then
			return
		end
		local source = puzzle.sources[index]
		row.flash = 1
		if Puzzle.judge(source) then
			row.blocked = true
			blocked[index] = true
			row.flashColor = Kit.AMBER
			row.strike.Visible = true
			row.button.Selectable = false
			row.rate.Text = "CUT"
			row.rate.TextColor3 = Kit.RED
			sound("Good")
			if api.isGamepad and GuiService.SelectedObject == row.button then
				GuiService.SelectedObject = firstOpen()
			end
			-- The whole wave is cut: EON moves the flood, if it has more.
			if Puzzle.waveCut(puzzle, blocked, live) and live < puzzle.waves and gapLeft <= 0 then
				gapLeft = WAVE_GAP[tier]
			end
		else
			-- Real people, cut off. The block is lifted at once.
			row.flashColor = Kit.RED
			row.refused = WRONG_SECONDS
			say(Puzzle.reason(source), Kit.RED)
			sound("Bad")
			if not stopped then
				api.slip()
			end
		end
	end

	local function nextWave()
		live += 1
		ramp = 0
		for index, row in rows do
			if puzzle.sources[index].wave == live then
				row.shown = true
				row.button.Selectable = true
				row.flash = 1
				row.flashColor = Kit.AMBER
				for _, cell in row.cells do
					cell.Visible = true
				end
				row.rate.Visible = true
			end
		end
		say("EON MOVED THE FLOOD TO NEW BLOCKS", Kit.AMBER)
		sound("Tick")
		if api.isGamepad and GuiService.SelectedObject == nil then
			GuiService.SelectedObject = firstOpen()
		end
	end

	for index, row in rows do
		table.insert(connections, row.button.Activated:Connect(function()
			sound("Tap")
			block(index)
		end))
	end
	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local index = KEYS[input.KeyCode]
		if index and not processed and index <= count then
			sound("Tap")
			block(index)
		end
	end))

	-- Once a beat: new pattern bars and rates.
	local function step()
		beat += 1
		load = Puzzle.load(puzzle, blocked, live, beat, ramp)
		for index, row in rows do
			table.remove(row.history, 1)
			local value = 0
			if row.shown and not row.blocked then
				local scale = if puzzle.sources[index].wave == live and live > 1 then ramp else 1
				value = Puzzle.sample(puzzle, index, beat) * scale
				if row.refused <= 0 then
					row.rate.Text = tostring(math.floor(puzzle.sources[index].rps * value + 0.5))
				end
			end
			table.insert(row.history, value)
			for n, bar in row.bars do
				local part = math.clamp((row.history[n] - Puzzle.SPARK_LOW) / (Puzzle.SPARK_HIGH - Puzzle.SPARK_LOW), 0, 1)
				local tall = if row.history[n] > 0 then math.max(2, part * (rowH - 6)) else 1
				bar.Size = UDim2.fromOffset(BAR_W, tall)
				-- A wave still to come shows nothing, not a flat line.
				bar.Visible = row.shown
			end
		end
	end

	local function paint(dt: number)
		for _, row in rows do
			row.flash = math.max(0, row.flash - dt * 2.5)
			local back, edge, edgeClear = Kit.ROW, Kit.CYAN, 0.7
			if not row.shown then
				back, edgeClear = Kit.INK, 0.9
			elseif row.blocked then
				back, edge, edgeClear = BLOCKED_BACK, Kit.RED, 0.5
			elseif row.refused > 0 then
				edge, edgeClear = Kit.RED, 0
			end
			row.button.BackgroundColor3 = back:Lerp(row.flashColor, row.flash * 0.5)
			row.stroke.Color = edge:Lerp(row.flashColor, row.flash)
			row.stroke.Transparency = edgeClear * (1 - row.flash)
			local ink = if row.blocked then Kit.DIM else Kit.WHITE
			for _, cell in row.cells do
				cell.TextColor3 = ink
			end
			for _, bar in row.bars do
				bar.BackgroundColor3 = if row.blocked then Kit.DIM else SPARK
			end
		end
		local part = shownLoad / puzzle.capacity
		fill.Size = UDim2.fromOffset(METER_W, math.clamp(part / METER_TOP, 0, 1) * METER_H)
		local over = part > 1
		local pulse = 0.5 + 0.5 * math.sin(clock * 12)
		fill.BackgroundColor3 = if won then Kit.GREEN elseif over then Kit.RED:Lerp(Kit.AMBER, pulse * 0.4) else Kit.GREEN
	end

	local function drawHold()
		if won then
			holdText.Text = "STABLE"
			holdText.TextColor3 = Kit.GREEN
		elseif load > puzzle.capacity then
			holdText.Text = "OVER"
			holdText.TextColor3 = Kit.RED
		else
			holdText.Text = string.format("HOLD %.1f", math.max(0, holdLeft))
			holdText.TextColor3 = Kit.WHITE
		end
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt
		if won then
			return
		end
		tickLeft -= dt
		if tickLeft <= 0 then
			tickLeft += TICK_SECONDS
			step()
		end
		if ramp < 1 then
			ramp = math.min(1, ramp + dt / RAMP_SECONDS)
		end
		if gapLeft > 0 then
			gapLeft -= dt
			if gapLeft <= 0 then
				gapLeft = 0
				nextWave()
			end
		end
		for _, row in rows do
			if row.refused > 0 then
				row.refused -= dt
				row.rate.Text = if row.refused > 0 then "REAL" else row.rate.Text
				row.rate.TextColor3 = if row.refused > 0 then Kit.RED else Kit.WHITE
			end
		end
		-- Under the line, and nothing left to come: hold it there.
		if load <= puzzle.capacity then
			holdLeft -= dt
		else
			holdLeft = puzzle.hold
		end
		local finished = live >= puzzle.waves and Puzzle.waveCut(puzzle, blocked, live)
		if finished and holdLeft <= 0 then
			won = true
			shownLoad = load
			say("FLOOD STOPPED. REAL USERS ONLINE", Kit.GREEN)
			noteLeft = 0
			-- The loop stops here, so show the line now, not on the fade.
			status.TextTransparency = 0
			sound("Good")
			if not stopped then
				api.win()
			end
		end
		if not finished and holdLeft < 0.5 then
			-- EON is not done yet: the clock waits for the next wave.
			holdLeft = 0.5
		end
		shownLoad += (load - shownLoad) * math.min(1, dt * 8)
		if noteLeft > 0 then
			noteLeft -= dt
			status.TextTransparency = math.clamp(1 - noteLeft * 2, 0, 1)
		end
		paint(dt)
		drawHold()
	end))

	step()
	shownLoad = load
	paint(0)
	drawHold()
	status.TextTransparency = 1
	if api.isGamepad then
		GuiService.SelectedObject = firstOpen()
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
		for _, row in rows do
			row.flash = 0
		end
		paint(0)
		drawHold()
		if won then
			status.TextTransparency = 0
		end
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Flood: Types.Game = {
	goal = "Block the bots. Keep real users. Hold under the line",
	start = start,
}

return Flood
