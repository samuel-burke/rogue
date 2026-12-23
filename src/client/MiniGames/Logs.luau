--!strict
-- STOLEN LOGIN. A day of sign-in logs, the way a security desk reads them.
-- Pick an account to light up its rows, find the one EON has taken, LOCK it.
-- Amber is a far place, red a failure, cyan the parts of a night takeover.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.LogsPuzzle)

local W, H = 520, 270
local TABLE_W = 392
local TOP = 26
local HEAD_H = 18
local ROW_H = 22
local SIDE_X = 400
local SIDE_W = W - SIDE_X
local NAME_H, NAME_GAP = 24, 3
local LOCK_H = 46
local REVEAL_SECONDS = 0.035 -- between rows as the log streams in
local NOTE_SECONDS = 1.6

-- Where each column starts, and how wide it is.
local COLUMNS = {
	time = { 4, 46 },
	account = { 52, 66 },
	place = { 120, 92 },
	device = { 214, 50 },
	new = { 264, 40 },
	result = { 306, 70 },
}

type Line = {
	button: TextButton,
	cells: { TextLabel },
	account: string,
	striped: boolean,
}

type Name = {
	button: TextButton,
	stroke: UIStroke,
	cleared: boolean,
}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local puzzle = Puzzle.generate(seed, level)
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false

	-- The three tells, in the colours the table uses for them.
	local chips = {
		{ text = "AMBER PLACES: 6 H AWAY", color = Kit.AMBER },
		{ text = "4+ FAILS, THEN OK", color = Kit.RED },
		{ text = "NEW + NIGHT + ADMIN", color = Kit.CYAN },
	}
	local chipW = (W - 2 * 6) / 3
	for index, chip in chips do
		local box = Kit.frame(root, (index - 1) * (chipW + 6), 0, chipW, 22, Kit.INK)
		corner(box, 4)
		Kit.stroke(box, chip.color, 0.4)
		local text = Kit.centered(box, 4, 0, chipW - 8, 22, 13, chip.color)
		text.Text = chip.text
		Kit.fit(text)
	end

	-- A note over the chips after each lock.
	local note = Kit.frame(root, 0, 0, W, 22, Kit.INK)
	note.ZIndex = 4
	note.Visible = false
	corner(note, 4)
	local noteStroke = Kit.stroke(note, Kit.AMBER, 0, 2)
	local noteText = Kit.centered(note, 0, 0, W, 22, 15, Kit.AMBER)
	noteText.ZIndex = 5

	local head = Kit.frame(root, 0, TOP, TABLE_W, HEAD_H, Kit.INK)
	local function heading(column: { number }, text: string)
		local l = Kit.text(head, column[1], 0, column[2] + 30, HEAD_H, 12, Kit.DIM)
		l.Text = text
	end
	heading(COLUMNS.time, "TIME")
	heading(COLUMNS.account, "ACCOUNT")
	heading(COLUMNS.place, "PLACE")
	heading(COLUMNS.device, "DEVICE")
	heading(COLUMNS.result, "RESULT")

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(0, TOP + HEAD_H)
	list.Size = UDim2.fromOffset(TABLE_W, H - TOP - HEAD_H)
	list.BackgroundColor3 = Kit.BACK
	list.BackgroundTransparency = 0.3
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.ScrollBarImageColor3 = Kit.CYAN
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.CanvasSize = UDim2.fromOffset(0, #puzzle.rows * ROW_H)
	list.Selectable = false
	list.Parent = root
	local listStroke = Kit.stroke(list, Kit.CYAN, 0.7)

	local selected: string? = nil
	local scrollTo: number? = nil

	local function cell(parent: Instance, column: { number }, text: string, color: Color3, size: number?): TextLabel
		local l = Kit.text(parent, column[1], 0, column[2], ROW_H, size or 14, color)
		l.TextWrapped = false
		l.Text = text
		return l
	end

	local lines: { Line } = {}
	for index, each in puzzle.rows do
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(0, (index - 1) * ROW_H)
		button.Size = UDim2.fromOffset(TABLE_W - 8, ROW_H)
		button.BackgroundColor3 = Kit.ROW
		button.BackgroundTransparency = if index % 2 == 0 then 0.55 else 0.85
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Selectable = false
		button.Text = ""
		button.Visible = false
		button.Parent = list

		local result = each.result
		local cells = {
			cell(button, COLUMNS.time, Puzzle.clock(each.time), if Puzzle.isNight(each.time) then Kit.CYAN else Kit.WHITE),
			cell(button, COLUMNS.account, each.account, Kit.WHITE),
			cell(button, COLUMNS.place, each.place, if Puzzle.isFar(each.place) then Kit.AMBER else Kit.WHITE),
			cell(button, COLUMNS.device, each.device, Kit.WHITE),
			cell(button, COLUMNS.new, if each.new then "NEW" else "", Kit.CYAN, 12),
			cell(
				button,
				COLUMNS.result,
				result,
				if result == "FAIL" then Kit.RED elseif result == "ADMIN+" then Kit.CYAN else Kit.GREEN
			),
		}
		table.insert(lines, { button = button, cells = cells, account = each.account, striped = index % 2 == 0 })
	end

	local names: { [string]: Name } = {}
	local order: { TextButton } = {}
	for index, account in puzzle.accounts do
		local button, stroke = Kit.button(root, SIDE_X, TOP + (index - 1) * (NAME_H + NAME_GAP), SIDE_W, NAME_H, 15, function() end)
		button.Text = account
		button.AutoButtonColor = false
		corner(button, 4)
		names[account] = { button = button, stroke = stroke, cleared = false }
		table.insert(order, button)
	end
	local lockY = H - LOCK_H
	local lock, lockStroke = Kit.button(root, SIDE_X, lockY, SIDE_W, LOCK_H, 22, function() end)
	lock.Text = "LOCK"
	lock.AutoButtonColor = false
	lockStroke.Color = Kit.RED
	corner(lock, 5)
	for index, button in order do
		if index > 1 then
			button.NextSelectionUp = order[index - 1]
		end
		button.NextSelectionDown = if index < #order then order[index + 1] else lock
	end
	lock.NextSelectionUp = order[#order]

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	local function paint()
		for _, line in lines do
			local mine = selected == nil or line.account == selected
			local fade = if mine then 0 else 0.6
			if won and line.account == puzzle.stolen then
				line.button.BackgroundColor3 = Kit.GREEN
				line.button.BackgroundTransparency = 0.7
			elseif selected ~= nil and line.account == selected then
				line.button.BackgroundColor3 = Kit.CYAN
				line.button.BackgroundTransparency = 0.78
			else
				line.button.BackgroundColor3 = Kit.ROW
				line.button.BackgroundTransparency = if line.striped then 0.55 else 0.85
			end
			for _, label in line.cells do
				label.TextTransparency = fade
			end
		end
		for account, name in names do
			local picked = account == selected
			if won and account == puzzle.stolen then
				name.button.BackgroundColor3 = Kit.GREEN
				name.button.TextColor3 = Kit.INK
				name.stroke.Color = Kit.GREEN
			elseif name.cleared then
				name.button.BackgroundColor3 = Kit.ROW
				name.button.TextColor3 = Kit.DIM
				name.stroke.Color = Kit.DIM
				name.stroke.Transparency = 0.7
			else
				name.button.BackgroundColor3 = if picked then Kit.CYAN else Kit.ROW
				name.button.TextColor3 = if picked then Kit.INK else Kit.WHITE
				name.stroke.Color = Kit.CYAN
				name.stroke.Transparency = if picked then 0 else 0.45
			end
		end
		lock.TextTransparency = if selected and not won then 0 else 0.5
	end

	local function pick(account: string)
		if stopped or won then
			return
		end
		local name = names[account]
		if not name or name.cleared then
			return
		end
		selected = if selected == account then nil else account
		if selected then
			-- Bring the account's first row into view.
			for index, line in lines do
				if line.account == selected then
					scrollTo = math.max(0, (index - 2) * ROW_H)
					break
				end
			end
		end
		paint()
		sound("Tap")
	end

	local noteLeft = 0
	local flash = 0
	local flashColor = Kit.CYAN

	local function say(text: string, color: Color3)
		noteText.Text = text
		noteText.TextColor3 = color
		noteStroke.Color = color
		note.Visible = true
		noteLeft = NOTE_SECONDS
	end

	local function lockIt()
		if stopped or won then
			return
		end
		local account = selected
		if not account then
			sound("Tap")
			return
		end
		flash = 1
		if Puzzle.judge(puzzle, account) then
			won = true
			flashColor = Kit.GREEN
			say(`{account} LOCKED. EON IS OUT`, Kit.GREEN)
			noteLeft = math.huge
			paint()
			sound("Good")
			if not stopped then
				api.win()
			end
		else
			-- A wrong lock clears that account and costs time.
			flashColor = Kit.RED
			names[account].cleared = true
			selected = nil
			say(`{account} WAS CLEAN. KEEP LOOKING`, Kit.AMBER)
			paint()
			sound("Bad")
			if not stopped then
				api.slip()
			end
		end
	end

	for _, line in lines do
		local account = line.account
		table.insert(connections, line.button.Activated:Connect(function()
			pick(account)
		end))
	end
	for account, name in names do
		table.insert(connections, name.button.Activated:Connect(function()
			pick(account)
		end))
	end
	table.insert(connections, lock.Activated:Connect(lockIt))

	local revealed = 0
	local revealIn = 0.15
	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		-- The log streams in from the top.
		if revealed < #lines then
			revealIn -= dt
			while revealIn <= 0 and revealed < #lines do
				revealed += 1
				lines[revealed].button.Visible = true
				revealIn += REVEAL_SECONDS
			end
		end
		local target = scrollTo
		if target then
			local most = math.max(0, #lines * ROW_H - list.AbsoluteWindowSize.Y)
			local goal = math.min(target, most)
			local now = list.CanvasPosition.Y
			local step = (goal - now) * (1 - math.exp(-14 * dt))
			if math.abs(goal - now) < 1 then
				list.CanvasPosition = Vector2.new(0, goal)
				scrollTo = nil
			else
				list.CanvasPosition = Vector2.new(0, now + step)
			end
		end
		if noteLeft > 0 then
			noteLeft -= dt
			if noteLeft <= 0 then
				note.Visible = false
			end
		end
		flash = math.max(0, flash - dt * 2.5)
		local rest = if won then Kit.GREEN else Kit.CYAN
		listStroke.Color = rest:Lerp(flashColor, flash)
		listStroke.Transparency = 0.7 * (1 - flash)
		listStroke.Thickness = 1 + 2 * flash
		lockStroke.Color = (if won then Kit.GREEN else Kit.RED):Lerp(flashColor, flash)
	end))

	paint()
	if api.isGamepad then
		GuiService.SelectedObject = order[1]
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
		for _, line in lines do
			line.button.Visible = true
		end
		local current = GuiService.SelectedObject
		if current and current:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Logs: Types.Game = {
	goal = "Find the stolen login and lock it",
	start = start,
}

return Logs
