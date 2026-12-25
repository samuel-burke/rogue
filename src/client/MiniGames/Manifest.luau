--!strict
-- FOOD. A manifest of shipments, each with a fingerprint made from its own
-- fields, and the depot's signed ledger beside it. Quarantine every row whose
-- fingerprint was never signed, then release the rest. A line with no seal was
-- never signed, whatever it says.
--
-- EON fights back: a moment after a row is held back it writes in another one, and
-- the letters run while it does. Later on it only seems to, so a row that moved has
-- to be read again. Nothing says whether a row was the right one until RELEASE, so
-- trying them all gets nowhere: a row held back by mistake is let go by a second press.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.ManifestPuzzle)

local W, H = 520, 270
local TABLE_W = 352
local LEDGER_X, LEDGER_W = 362, 158
local TOP = 20
local GAP = 4
local MONO = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold)
local PAPER = Color3.fromRGB(22, 34, 30)
local SEAL = Color3.fromRGB(110, 230, 150)
local HELD = Color3.fromRGB(70, 14, 12)
local FLASH_SECONDS = 0.45
-- How long after a row is held back EON writes, by level, and how long it takes over
-- it. Nobody touching anything for a while does not keep it waiting for ever.
local WRITE_AFTER = { 2.4, 1.6, 1.4, 1.2, 1 }
local WRITE_SECONDS = 0.6
local WRITE_IDLE = 7
local HINT_AFTER = 2 -- wrong releases, on the first level, before it shows where
local LETTERS = "0123456789ABCDEF"

local KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
}

-- The columns: x, width, header.
local COLUMNS = {
	{ 22, 48, "BATCH" },
	{ 72, 84, "CARGO" },
	{ 158, 76, "ROUTE" },
	{ 236, 46, "MAX" },
	{ 288, 60, "PRINT" },
}

type Row = {
	button: TextButton,
	stroke: UIStroke,
	labels: { TextLabel },
	held: boolean,
	flash: number,
	flashColor: Color3,
	writing: number, -- seconds EON is still at it
}

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

-- A small round stamp: the depot's seal.
local function seal(parent: Instance, x: number, y: number, size: number): Frame
	local f = Kit.frame(parent, x, y, size, size, SEAL, 0.15)
	round(f, size)
	Kit.stroke(f, SEAL, 0, 2)
	local dot = Kit.frame(f, size / 2 - 3, size / 2 - 3, 6, 6, PAPER)
	round(dot, 3)
	return f
end

local function valuesOf(data: Puzzle.Row): { string }
	return { data.batch, data.cargo, data.route, `{data.temp}C`, data.print }
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local puzzle = Puzzle.generate(seed, level)
	local count = #puzzle.rows
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false
	local held: { [number]: boolean } = {}
	local rows: { Row } = {}
	local releaseFlash, releaseColor = 0, Kit.CYAN
	local releaseNote = 0
	-- What EON still has in mind, true for a real change, in an order nobody knows.
	local rng = Random.new(seed)
	local plans: { boolean } = {}
	for _ = 1, Puzzle.REWRITES[puzzle.level] do
		table.insert(plans, true)
	end
	for _ = 1, Puzzle.FEINTS[puzzle.level] do
		table.insert(plans, false)
	end
	rng:Shuffle(plans)
	local noise = Random.new() -- for the letters only
	local writeIn = WRITE_IDLE
	local wrongReleases = 0

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	-- The manifest.
	for _, column in COLUMNS do
		local head = Kit.text(root, column[1] :: number, 0, column[2] :: number, TOP - 2, 12, Kit.DIM)
		head.Text = column[3] :: string
	end
	local rowH = math.min(40, math.floor((H - TOP - (count - 1) * GAP) / count))
	local showKeys = not api.isTouch and not api.isGamepad
	for index, data in puzzle.rows do
		local button = Instance.new("TextButton")
		button.Name = "Row" .. index
		button.Position = UDim2.fromOffset(0, TOP + (index - 1) * (rowH + GAP))
		button.Size = UDim2.fromOffset(TABLE_W, rowH)
		button.BackgroundColor3 = Kit.ROW
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = root
		round(button, 4)
		local stroke = Kit.stroke(button, Kit.CYAN, 0.7)

		local key = Kit.centered(button, 2, 0, 18, rowH, 12, Kit.DIM)
		key.Text = if showKeys then tostring(index) else ""
		local labels: { TextLabel } = {}
		local values = valuesOf(data)
		for column, spec in COLUMNS do
			local label = Kit.text(button, spec[1] :: number, 0, spec[2] :: number, rowH, 15, Kit.WHITE)
			label.TextWrapped = false
			label.Text = values[column]
			if column == 5 then
				label.FontFace = MONO
				label.TextSize = 16
				label.TextColor3 = Kit.CYAN
			end
			Kit.fit(label)
			table.insert(labels, label)
		end
		rows[index] = {
			button = button,
			stroke = stroke,
			labels = labels,
			held = false,
			flash = 0,
			flashColor = Kit.CYAN,
			writing = 0,
		}
	end

	-- The ledger: what the depot signed.
	local ledger = Kit.frame(root, LEDGER_X, 0, LEDGER_W, 212, PAPER)
	round(ledger, 4)
	Kit.stroke(ledger, SEAL, 0.55)
	seal(ledger, 8, 5, 12)
	local title = Kit.text(ledger, 26, 2, LEDGER_W - 30, 18, 12, SEAL)
	title.Text = "SIGNED AT DEPOT"
	local lines = #puzzle.ledger
	local lineH = math.min(30, math.floor((212 - 26) / math.max(lines, 5)))
	for index, line in puzzle.ledger do
		local y = 24 + (index - 1) * lineH
		if line.sealed then
			seal(ledger, 12, y + (lineH - 14) / 2, 14)
		end
		local text = Kit.text(ledger, 36, y, LEDGER_W - 44, lineH, 17, Kit.WHITE)
		text.FontFace = MONO
		text.Text = line.print
	end

	local release: TextButton, releaseStroke: UIStroke
	local function drawRelease()
		if won then
			release.Text = "RELEASED"
		elseif releaseNote > 0 then
			release.Text = "CHECK AGAIN"
		else
			local out = 0
			for index in puzzle.rows do
				if not held[index] then
					out += 1
				end
			end
			release.Text = `RELEASE {out}`
		end
	end

	-- Held back, or let go again. Whether it was right shows at RELEASE.
	local function judge(index: number)
		local row = rows[index]
		if stopped or won or not row then
			return
		end
		row.held = not row.held
		held[index] = if row.held then true else nil
		row.flash = 0.6
		row.flashColor = if row.held then Kit.AMBER else Kit.CYAN
		if row.held and #plans > 0 then
			writeIn = math.min(writeIn, WRITE_AFTER[puzzle.level])
		end
		drawRelease()
	end

	-- EON writes in one of the rows that are to go out.
	local function write()
		writeIn = WRITE_IDLE
		local open: { number } = {}
		for index, row in rows do
			if not row.held and not Puzzle.isTampered(puzzle, index) then
				table.insert(open, index)
			end
		end
		if #open == 0 then
			return -- it waits until there is one
		end
		local index = open[rng:NextInteger(1, #open)]
		if table.remove(plans) then
			Puzzle.rewrite(puzzle, index, rng:NextInteger(1, 2 ^ 30))
		end
		rows[index].writing = WRITE_SECONDS
		sound("Tick")
	end

	local function tryRelease()
		if stopped or won then
			return
		end
		if Puzzle.canRelease(puzzle, held) then
			won = true
			for _, row in rows do
				if not row.held then
					row.flash = 1
					row.flashColor = Kit.GREEN
				end
			end
			releaseFlash, releaseColor = 1, Kit.GREEN
			drawRelease()
			sound("Good")
			if not stopped then
				api.win()
			end
		else
			-- Something bad is still in the load, or something good is not.
			releaseFlash, releaseColor = 1, Kit.RED
			releaseNote = 1.2
			drawRelease()
			wrongReleases += 1
			if puzzle.level == 1 and wrongReleases >= HINT_AFTER then
				for index, row in rows do
					if row.held ~= Puzzle.isTampered(puzzle, index) then
						row.flash = 1
						row.flashColor = Kit.AMBER
					end
				end
			end
			sound("Bad")
			if not stopped then
				api.slip()
			end
		end
	end

	release, releaseStroke = Kit.button(root, LEDGER_X, 220, LEDGER_W, 50, 22, tryRelease)
	release.Name = "Release"
	release.BackgroundColor3 = Color3.fromRGB(14, 46, 30)
	release.BackgroundTransparency = 0
	releaseStroke.Color = SEAL
	releaseStroke.Transparency = 0.2
	releaseStroke.Thickness = 2
	round(release, 5)
	drawRelease()

	for index, row in rows do
		table.insert(connections, row.button.Activated:Connect(function()
			sound("Tap")
			judge(index)
		end))
		-- Up and down the list, and across to RELEASE.
		row.button.NextSelectionRight = release
		if index > 1 then
			row.button.NextSelectionUp = rows[index - 1].button
		end
		if index < count then
			row.button.NextSelectionDown = rows[index + 1].button
		end
	end
	release.NextSelectionLeft = rows[1].button

	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject)
		local index = KEYS[input.KeyCode]
		if index and index <= count then
			sound("Tap")
			judge(index)
		elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
			tryRelease()
		end
	end))

	local function draw(row: Row, data: Puzzle.Row, dt: number)
		row.flash = math.max(0, row.flash - dt / FLASH_SECONDS)
		local back, edge, ink = Kit.ROW, Kit.CYAN, Kit.WHITE
		local edgeClear, thickness = 0.7, 1
		if row.held then
			back, edge, ink = HELD, Kit.RED, Color3.fromRGB(255, 150, 140)
			edgeClear, thickness = 0, 2
		elseif won then
			edge, edgeClear = Kit.GREEN, 0.2
		end
		row.button.BackgroundColor3 = back:Lerp(row.flashColor, row.flash * 0.6)
		if row.writing > 0 then
			-- Its letters run while EON writes, and stop on what it says now.
			row.writing = math.max(0, row.writing - dt)
			local isOver = row.writing <= 0 or dt == 0
			local values = valuesOf(data)
			for column = 3, #COLUMNS do
				local text = values[column]
				if not isOver and not GuiService.ReducedMotionEnabled then
					text = string.gsub(text, "%w", function()
						local at = noise:NextInteger(1, #LETTERS)
						return string.sub(LETTERS, at, at)
					end)
				end
				row.labels[column].Text = text
			end
			edge, edgeClear, thickness = Kit.AMBER, 0, 2
		end
		row.stroke.Color = edge:Lerp(row.flashColor, row.flash)
		row.stroke.Transparency = edgeClear * (1 - row.flash)
		row.stroke.Thickness = thickness
		for column, label in row.labels do
			label.TextColor3 = if column == 5 and not row.held then Kit.CYAN else ink
		end
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		if #plans > 0 and not won then
			writeIn -= dt
			if writeIn <= 0 then
				write()
			end
		end
		for index, row in rows do
			draw(row, puzzle.rows[index], dt)
		end
		releaseFlash = math.max(0, releaseFlash - dt / FLASH_SECONDS)
		releaseStroke.Color = SEAL:Lerp(releaseColor, releaseFlash)
		if releaseNote > 0 then
			releaseNote -= dt
			if releaseNote <= 0 then
				drawRelease()
			end
		end
	end))

	if api.isGamepad then
		GuiService.SelectedObject = rows[1].button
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
		for index, row in rows do
			row.flash = 0
			draw(row, puzzle.rows[index], 0)
		end
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Manifest: Types.Game = {
	goal = "Quarantine what the ledger did not sign, then release",
	start = start,
}

return Manifest
