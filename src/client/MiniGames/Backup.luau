--!strict
-- RANSOMWARE. EON is scrambling a server, and the backups run left to right,
-- oldest to newest. Each bar is how random the data looks. Scrambled data sits
-- over the red line. Pick the newest snapshot from before the scramble and
-- RESTORE it. Skip one whose checksum failed. Do not trust the scanner.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.BackupPuzzle)

local W, H = 520, 270
local LEGEND_W = 52
local CHART_Y = 20
local BADGE_H = 16
local BAR_Y, BAR_H = 18, 100 -- inside a column; one pixel a point of entropy
local PCT_Y, FILES_Y, TIME_Y = 120, 136, 152
local COLUMN_H = 172
local PANEL_Y = 198
local RESTORE_X = 366
local GROW_SECONDS = 0.7
local NOTE_SECONDS = 2.6
local LOCK_SECONDS = 0.8
local BAR = Color3.fromRGB(150, 205, 235)
local LINE = Color3.fromRGB(255, 70, 55)

type Column = {
	button: TextButton,
	stroke: UIStroke,
	bar: Frame,
	stamp: TextLabel,
	mark: TextLabel,
	marked: boolean,
	flash: number,
	flashColor: Color3,
}

local function round(target: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

-- 9412 as "9.4K", for the narrow columns.
local function short(n: number): string
	if n >= 1000 then
		return string.format("%.1fK", n / 1000)
	end
	return tostring(n)
end

-- 9412 as "9,412".
local function commas(n: number): string
	local text = tostring(n)
	if #text > 3 then
		return string.sub(text, 1, #text - 3) .. "," .. string.sub(text, -3)
	end
	return text
end

-- A small coloured tag above a bar.
local function badge(parent: Instance, w: number, text: string, color: Color3)
	local plate = Kit.frame(parent, 3, 0, w - 6, BADGE_H - 2, Kit.INK)
	round(plate, 3)
	Kit.stroke(plate, color, 0, 1)
	local label = Kit.centered(plate, 0, 0, w - 6, BADGE_H - 2, 10, color)
	label.Text = text
	Kit.fit(label)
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
	local count = #puzzle.snapshots
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false
	local columns: { Column } = {}
	local chosen = 0
	local growing = 0 -- the bars rise as the panel opens
	local grow = 0
	local noteLeft = 0
	local lockLeft = 0

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	local title = Kit.text(root, 4, 0, 330, 18, 13, Kit.CYAN)
	title.Text = `BACKUPS OF {puzzle.server}`
	local ends = Kit.text(root, 330, 0, W - 334, 18, 12, Kit.DIM)
	ends.TextXAlignment = Enum.TextXAlignment.Right
	ends.Text = "OLDEST  >  NEWEST"

	-- Row names on the left.
	local function legend(y: number, h: number, text: string, color: Color3)
		local l = Kit.text(root, 2, CHART_Y + y, LEGEND_W - 4, h, 10, color)
		l.Text = text
		Kit.fit(l)
	end
	legend(0, BADGE_H, "SCAN", Kit.DIM)
	legend(BAR_Y + BAR_H - Puzzle.LINE - 12, 24, "SCRAM-\nBLED", LINE)
	legend(PCT_Y, 16, "ENTROPY", Kit.DIM)
	legend(FILES_Y, 16, "FILES", Kit.DIM)
	legend(TIME_Y, 18, "TIME", Kit.DIM)

	-- The snapshots, oldest first.
	local pitch = math.floor((W - LEGEND_W) / count)
	local colW = pitch - 4
	for index, snapshot in puzzle.snapshots do
		local button = Instance.new("TextButton")
		button.Name = "Snapshot" .. index
		button.Position = UDim2.fromOffset(LEGEND_W + (index - 1) * pitch, CHART_Y)
		button.Size = UDim2.fromOffset(colW, COLUMN_H)
		button.BackgroundColor3 = Kit.ROW
		button.BackgroundTransparency = 0.3
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = root
		round(button, 4)

		if not snapshot.checksumOk then
			badge(button, colW, "CHK FAIL", Kit.RED)
		elseif snapshot.verified then
			badge(button, colW, "CLEAN", Kit.GREEN)
		end
		local well = Kit.frame(button, colW / 2 - 9, BAR_Y, 18, BAR_H, Kit.INK)
		round(well, 2)
		local bar = Kit.frame(well, 0, BAR_H, 18, 0, BAR)
		bar.AnchorPoint = Vector2.new(0, 1)
		local pct = Kit.centered(button, 0, PCT_Y, colW, 16, 13, Kit.WHITE)
		pct.Text = `{snapshot.entropy}%`
		local files = Kit.centered(button, 0, FILES_Y, colW, 16, 12, Kit.DIM)
		files.Text = short(snapshot.changed)
		local stamp = Kit.centered(button, 0, TIME_Y, colW, 18, 14, Kit.WHITE)
		stamp.Text = if index == count then "NOW" else snapshot.clock
		-- A big letter over the bar once a restore of it has failed.
		local mark = Kit.centered(button, 0, BAR_Y + 30, colW, 40, 34, Kit.RED)
		mark.ZIndex = 3
		mark.Visible = false
		Kit.fit(mark) -- "OLD" has to fit the narrow columns of nine
		columns[index] = {
			button = button,
			stroke = Kit.stroke(button, Kit.CYAN, 0.7),
			bar = bar,
			stamp = stamp,
			mark = mark,
			marked = false,
			flash = 0,
			flashColor = Kit.CYAN,
		}
	end
	-- The red line, across every bar.
	local lineY = CHART_Y + BAR_Y + BAR_H - Puzzle.LINE
	local line = Kit.frame(root, LEGEND_W, lineY, W - LEGEND_W, 2, LINE, 0.1)
	line.ZIndex = 2

	-- What the picked snapshot says.
	local panel = Kit.frame(root, 0, PANEL_Y, RESTORE_X - 8, H - PANEL_Y, Kit.INK)
	round(panel, 5)
	Kit.stroke(panel, Kit.DIM, 0.6)
	local line1 = Kit.text(panel, 10, 4, RESTORE_X - 28, 22, 16, Kit.WHITE)
	Kit.fit(line1)
	local line2 = Kit.text(panel, 10, 26, RESTORE_X - 28, 20, 14, Kit.WHITE)
	Kit.fit(line2)
	local line3 = Kit.text(panel, 10, 48, RESTORE_X - 28, 20, 14, Kit.DIM)
	Kit.fit(line3)

	local restore, restoreStroke = Kit.button(root, RESTORE_X, PANEL_Y, W - RESTORE_X, H - PANEL_Y, 20, function() end)
	restore.Name = "Restore"
	restore.BackgroundColor3 = Color3.fromRGB(14, 46, 30)
	restore.BackgroundTransparency = 0
	restoreStroke.Color = Kit.GREEN
	restoreStroke.Transparency = 0.2
	restoreStroke.Thickness = 2
	restore.TextWrapped = true
	round(restore, 5)

	local function drawPanel()
		if noteLeft > 0 then
			return
		end
		local snapshot = puzzle.snapshots[chosen]
		if not snapshot then
			line1.Text = "Pick a snapshot"
			line2.Text = "Newest one from before the scramble"
			line3.Text = ""
			restore.Text = "RESTORE"
			return
		end
		local ago = if snapshot.hoursAgo == 0 then "NOW" else `{snapshot.hoursAgo} H AGO`
		line1.Text = `{snapshot.clock}   {ago}   {snapshot.sizeGb} GB`
		line2.Text = `FILES CHANGED {commas(snapshot.changed)}   CHECKSUM {if snapshot.checksumOk then "OK" else "FAILED"}`
		line2.TextColor3 = if snapshot.checksumOk then Kit.WHITE else Kit.RED
		line3.Text = if snapshot.verified then "SCANNER: VERIFIED CLEAN" else "SCANNER: NOT SCANNED"
		line3.TextColor3 = if snapshot.verified then Kit.GREEN else Kit.DIM
		-- Same name as the column, so the newest says NOW in both places.
		restore.Text = if won then "RESTORED" elseif snapshot.hoursAgo == 0 then "RESTORE NOW" else `RESTORE {snapshot.clock}`
	end

	local function choose(index: number)
		if stopped or won or index == chosen then
			return
		end
		chosen = index
		noteLeft = 0
		sound("Tap")
		drawPanel()
	end

	local function tryRestore()
		if stopped or won or lockLeft > 0 then
			return
		end
		if chosen == 0 then
			sound("Bad")
			return
		end
		local column = columns[chosen]
		if column.marked then
			-- Already tried, and it failed.
			sound("Bad")
			return
		end
		local verdict = Puzzle.verdict(puzzle, chosen)
		column.flash = 1
		if verdict == "Right" then
			won = true
			column.flashColor = Kit.GREEN
			drawPanel()
			line3.Text = Puzzle.reason(puzzle, chosen)
			line3.TextColor3 = Kit.GREEN
			sound("Good")
			if not stopped then
				api.win()
			end
			return
		end
		column.flashColor = Kit.RED
		column.marked = true
		column.mark.Visible = true
		column.mark.Text = if verdict == "Older" then "OLD" else "X"
		column.mark.TextColor3 = if verdict == "Infected" then Kit.RED else Kit.AMBER
		line3.Text = Puzzle.reason(puzzle, chosen)
		line3.TextColor3 = if verdict == "Infected" then Kit.RED else Kit.AMBER
		noteLeft = NOTE_SECONDS
		lockLeft = LOCK_SECONDS
		sound("Bad")
		if not stopped then
			api.slip()
		end
	end

	table.insert(connections, restore.Activated:Connect(tryRestore))
	for index, column in columns do
		table.insert(connections, column.button.Activated:Connect(function()
			choose(index)
			if api.isGamepad and not stopped and not won then
				GuiService.SelectedObject = restore
			end
		end))
		column.button.NextSelectionDown = restore
		if index > 1 then
			column.button.NextSelectionLeft = columns[index - 1].button
		end
		if index < count then
			column.button.NextSelectionRight = columns[index + 1].button
		end
	end

	-- With a gamepad, moving the highlight along the bars reads each one.
	table.insert(connections, GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
		local selected = GuiService.SelectedObject
		for index, column in columns do
			if selected == column.button then
				choose(index)
				restore.NextSelectionUp = column.button
			end
		end
	end))

	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Left then
			choose(math.max(1, if chosen == 0 then count else chosen - 1))
		elseif input.KeyCode == Enum.KeyCode.Right then
			choose(math.min(count, chosen + 1))
		elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
			tryRestore()
		end
	end))

	local function paint(dt: number)
		for index, column in columns do
			column.flash = math.max(0, column.flash - dt * 2)
			local edge, edgeClear, thickness = Kit.CYAN, 0.7, 1
			if won and index == chosen then
				edge, edgeClear, thickness = Kit.GREEN, 0, 3
			elseif index == chosen then
				edge, edgeClear, thickness = Kit.WHITE, 0, 2
			elseif column.marked then
				edge, edgeClear = Kit.RED, 0.4
			end
			column.button.BackgroundColor3 = Kit.ROW:Lerp(column.flashColor, column.flash * 0.5)
			column.stroke.Color = edge:Lerp(column.flashColor, column.flash)
			column.stroke.Transparency = edgeClear * (1 - column.flash)
			column.stroke.Thickness = thickness
			local height = puzzle.snapshots[index].entropy * grow
			column.bar.Size = UDim2.fromOffset(18, height)
			column.bar.Position = UDim2.fromOffset(0, BAR_H)
		end
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		if growing < 1 then
			growing = math.min(1, growing + dt / GROW_SECONDS)
			grow = 1 - (1 - growing) ^ 2
		end
		lockLeft = math.max(0, lockLeft - dt)
		if noteLeft > 0 then
			noteLeft -= dt
			if noteLeft <= 0 then
				noteLeft = 0
				drawPanel()
			end
		end
		paint(dt)
		restore.TextTransparency = if chosen == 0 or lockLeft > 0 then 0.5 else 0
	end))

	drawPanel()
	if api.isGamepad then
		GuiService.SelectedObject = columns[count].button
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
		growing, grow = 1, 1
		for _, column in columns do
			column.flash = 0
		end
		paint(0)
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Backup: Types.Game = {
	goal = "Restore the newest backup from before the scramble",
	start = start,
}

return Backup
