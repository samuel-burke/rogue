--!strict
-- STOLEN LOGIN. Each account's day is one row of icons on a shared clock: a
-- green tick for a sign-in, a red X for a wrong password, an orange pin for a
-- sign-in from far away, NEW for a device never used before, a crown for admin
-- rights. Icons minutes apart sit together in one capsule. Find the account
-- EON has taken, tap its row, then LOCK.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.LogsPuzzle)

local W, H = 520, 270
local BAR_H = 22
local AXIS_Y, AXIS_H = 25, 15
local ROWS_Y = 42
local ROWS_W = 432
local NAME_W = 84
local AXIS_X = 90
local SLOT_W = 28
local SIDE_X = 440
local SIDE_W = W - SIDE_X
local ROW_GAP = 4
local LABEL_H = 12
local REVEAL_SECONDS = 0.9 -- the scan sweeps across the rows
local NOTE_SECONDS = 2.2

local PIN = Color3.fromRGB(255, 140, 40)
local GOLD = Color3.fromRGB(255, 214, 70)
local NIGHT = Color3.fromRGB(26, 34, 84)
local MOON = Color3.fromRGB(235, 232, 200)
local PICKED_BACK = Color3.fromRGB(20, 62, 82)
local WON_BACK = Color3.fromRGB(10, 52, 34)

type Row = {
	button: TextButton,
	stroke: UIStroke,
	name: TextLabel,
	veil: Frame,
	veilText: TextLabel,
	account: string,
	cleared: boolean,
}

-- Something the scan reveals once it passes x.
type Shown = { item: GuiObject, x: number }

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

-- A circle centred on cx, cy.
local function disc(parent: Instance, cx: number, cy: number, size: number, color: Color3): Frame
	local f = Kit.frame(parent, cx - size / 2, cy - size / 2, size, size, color)
	corner(f, size / 2)
	return f
end

-- A rounded bar centred on cx, cy, turned by angle degrees.
local function bar(parent: Instance, cx: number, cy: number, length: number, thick: number, angle: number, color: Color3): Frame
	local f = Kit.frame(parent, cx - length / 2, cy - thick / 2, length, thick, color)
	f.Rotation = angle
	corner(f, thick / 2)
	return f
end

-- One event as a picture, in a size by size box.
local function icon(parent: Instance, x: number, y: number, size: number, event: Puzzle.Event): Frame
	local box = Kit.frame(parent, x, y, size, size, Kit.BACK, 1)
	box.ZIndex = 4
	local s, c = size, size / 2
	if event.kind == "Fail" then
		disc(box, c, c, s, Kit.RED)
		bar(box, c, c, s * 0.52, s * 0.14, 45, Kit.INK)
		bar(box, c, c, s * 0.52, s * 0.14, -45, Kit.INK)
	elseif event.kind == "Admin" then
		-- A crown: three points over a band.
		disc(box, c, c, s, GOLD)
		Kit.frame(box, c - s * 0.26, s * 0.5, s * 0.52, s * 0.2, Kit.INK)
		for _, offset in { -0.19, 0, 0.19 } do
			local spike = Kit.frame(box, c + s * offset - s * 0.09, s * 0.36, s * 0.18, s * 0.18, Kit.INK)
			spike.Rotation = 45
		end
	elseif event.far then
		-- A map pin: a round head over a point.
		local point = Kit.frame(box, c - s * 0.22, s * 0.42, s * 0.44, s * 0.44, PIN)
		point.Rotation = 45
		disc(box, c, s * 0.38, s * 0.66, PIN)
		disc(box, c, s * 0.38, s * 0.26, Kit.INK)
	elseif event.new then
		disc(box, c, c, s, Kit.CYAN)
		local text = Kit.centered(box, 0, 0, s, s, math.floor(s * 0.42), Kit.INK)
		text.Text = "NEW"
		Kit.fit(text)
	else
		disc(box, c, c, s, Kit.GREEN)
		bar(box, s * 0.38, s * 0.57, s * 0.27, s * 0.13, 45, Kit.INK)
		bar(box, s * 0.59, s * 0.49, s * 0.44, s * 0.13, -52, Kit.INK)
	end
	return box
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
	local shown: { Shown } = {}

	-- The hint at the gentle levels. Notes cover it for a moment.
	local hint = puzzle.hint
	if hint then
		local box = Kit.frame(root, 0, 0, W, BAR_H, Kit.INK)
		corner(box, 4)
		Kit.stroke(box, Kit.CYAN, 0.5)
		local text = Kit.centered(box, 6, 0, W - 12, BAR_H, 15, Kit.CYAN)
		text.Text = hint
		Kit.fit(text)
	end
	local note = Kit.frame(root, 0, 0, W, BAR_H, Kit.INK)
	note.ZIndex = 8
	note.Visible = false
	corner(note, 4)
	local noteStroke = Kit.stroke(note, Kit.AMBER, 0, 2)
	local noteText = Kit.centered(note, 6, 0, W - 12, BAR_H, 15, Kit.AMBER)
	noteText.ZIndex = 9
	Kit.fit(noteText)

	-- The shared clock over the rows.
	local function axisLabel(slot: number, text: string)
		local label = Kit.centered(root, AXIS_X + slot * SLOT_W - 24, AXIS_Y, 48, AXIS_H, 12, Kit.DIM)
		label.Text = text
	end
	local head = Kit.text(root, 10, AXIS_Y, NAME_W - 10, AXIS_H, 12, Kit.DIM)
	head.Text = "ACCOUNT"
	axisLabel(0.7, "6 AM")
	axisLabel(3, "NOON")
	axisLabel(6, "6 PM")
	local nightW = (Puzzle.SLOTS - Puzzle.NIGHT_SLOT) * SLOT_W
	local nightTag = Kit.frame(root, AXIS_X + Puzzle.NIGHT_SLOT * SLOT_W, AXIS_Y, nightW, AXIS_H, NIGHT)
	corner(nightTag, 4)
	disc(nightTag, 14, AXIS_H / 2, 10, MOON)
	disc(nightTag, 17, AXIS_H / 2 - 2, 9, NIGHT)
	local nightText = Kit.text(nightTag, 24, 0, nightW - 26, AXIS_H, 12, MOON)
	nightText.Text = "NIGHT"

	-- The rows.
	local count = #puzzle.accounts
	local rowH = math.min(72, math.floor((H - ROWS_Y + ROW_GAP) / count) - ROW_GAP)
	local size = math.min(26, rowH - LABEL_H - 6)
	local cy = math.floor((rowH - LABEL_H) / 2)
	local rows: { Row } = {}
	local selected: number? = nil

	for index, account in puzzle.accounts do
		local y = ROWS_Y + (index - 1) * (rowH + ROW_GAP)
		local button, stroke = Kit.button(root, 0, y, ROWS_W, rowH, 16, function() end)
		button.Name = account.name
		button.AutoButtonColor = false
		corner(button, 5)

		local name = Kit.text(button, 10, 0, NAME_W - 14, rowH, 16, Kit.WHITE)
		name.Text = account.name
		name.ZIndex = 2
		Kit.fit(name)

		local band = Kit.frame(button, AXIS_X + Puzzle.NIGHT_SLOT * SLOT_W, 3, nightW, rowH - 6, NIGHT, 0.15)
		corner(band, 4)
		for _, slot in { 3, 6 } do
			local line = Kit.frame(button, AXIS_X + slot * SLOT_W, 4, 1, rowH - 8, Kit.DIM, 0.8)
			line.ZIndex = 2
		end
		local axis = Kit.frame(button, AXIS_X + 4, cy, Puzzle.SLOTS * SLOT_W - 8, 1, Kit.DIM, 0.65)
		axis.ZIndex = 2

		local events = account.events
		for _, group in Puzzle.groups(account) do
			local first, last = events[group.first], events[group.last]
			local left = AXIS_X + first.slot * SLOT_W + (SLOT_W - size) / 2
			if group.last > group.first then
				-- Minutes apart: one capsule, with how long it took under it.
				local width = (last.slot - first.slot) * SLOT_W + size + 6
				local capsule = Kit.frame(button, left - 3, cy - size / 2 - 3, width, size + 6, Kit.INK)
				capsule.ZIndex = 3
				corner(capsule, (size + 6) / 2)
				Kit.stroke(capsule, Kit.WHITE, 0.55)
				local labelY = cy + size / 2 + 3
				local label = Kit.centered(button, left - 3, labelY, width, rowH - labelY, 12, Kit.WHITE)
				label.Text = `{math.max(1, group.minutes)} MIN`
				label.ZIndex = 3
				Kit.fit(label)
				table.insert(shown, { item = capsule, x = left })
				table.insert(shown, { item = label, x = left })
			end
			for at = group.first, group.last do
				local event = events[at]
				local x = AXIS_X + event.slot * SLOT_W + (SLOT_W - size) / 2
				table.insert(shown, { item = icon(button, x, cy - size / 2, size, event), x = x })
			end
		end

		-- Covers a row found safe, and says why it was.
		local veil = Kit.frame(button, NAME_W, 0, ROWS_W - NAME_W, rowH, Kit.BACK, 0.2)
		veil.ZIndex = 6
		veil.Visible = false
		corner(veil, 5)
		local veilText = Kit.centered(veil, 8, 0, ROWS_W - NAME_W - 16, rowH, 16, Kit.GREEN)
		veilText.ZIndex = 7
		Kit.fit(veilText)

		rows[index] = {
			button = button,
			stroke = stroke,
			name = name,
			veil = veil,
			veilText = veilText,
			account = account.name,
			cleared = false,
		}
	end
	for _, each in shown do
		each.item.Visible = false
	end

	-- The picked account and the LOCK button.
	local pickedHead = Kit.centered(root, SIDE_X, ROWS_Y, SIDE_W, 14, 12, Kit.DIM)
	pickedHead.Text = "PICKED"
	local pickedName = Kit.centered(root, SIDE_X, ROWS_Y + 14, SIDE_W, 22, 17, Kit.WHITE)
	Kit.fit(pickedName)
	local lockY = ROWS_Y + 42
	local lockH = H - lockY
	local lock, lockStroke = Kit.button(root, SIDE_X, lockY, SIDE_W, lockH, 22, function() end)
	lock.Name = "Lock"
	lock.Text = ""
	lock.AutoButtonColor = false
	lockStroke.Color = Kit.RED
	corner(lock, 6)
	-- A padlock over the word.
	local shackle = Kit.frame(lock, SIDE_W / 2 - 10, lockH / 2 - 44, 20, 26, Kit.BACK, 1)
	corner(shackle, 10)
	local shackleStroke = Kit.stroke(shackle, Kit.WHITE, 0, 4)
	local body = Kit.frame(lock, SIDE_W / 2 - 17, lockH / 2 - 26, 34, 26, Kit.WHITE)
	corner(body, 4)
	local keyhole = Kit.frame(body, 15, 8, 4, 10, Kit.INK)
	corner(keyhole, 2)
	local lockText = Kit.centered(lock, 0, lockH / 2 + 8, SIDE_W, 30, 24, Kit.WHITE)
	lockText.Text = "LOCK"

	for index, row in rows do
		row.button.NextSelectionRight = lock
		if index > 1 then
			row.button.NextSelectionUp = rows[index - 1].button
		end
		if index < #rows then
			row.button.NextSelectionDown = rows[index + 1].button
		end
	end
	lock.NextSelectionLeft = rows[1].button

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	local function paint()
		for index, row in rows do
			local picked = index == selected
			if won and row.account == puzzle.stolen then
				row.button.BackgroundColor3 = WON_BACK
				row.stroke.Color = Kit.GREEN
				row.stroke.Transparency = 0
				row.stroke.Thickness = 2
			elseif row.cleared then
				row.button.BackgroundColor3 = Kit.ROW
				row.name.TextColor3 = Kit.DIM
				row.stroke.Color = Kit.DIM
				row.stroke.Transparency = 0.7
				row.stroke.Thickness = 1
			else
				row.button.BackgroundColor3 = if picked then PICKED_BACK else Kit.ROW
				row.stroke.Color = Kit.CYAN
				row.stroke.Transparency = if picked then 0 else 0.6
				row.stroke.Thickness = if picked then 2 else 1
			end
		end
		local current = if selected then rows[selected].account else nil
		if won then
			pickedHead.Text = "LOCKED"
			pickedName.Text = puzzle.stolen
			pickedName.TextColor3 = Kit.GREEN
		else
			pickedName.Text = current or "TAP A ROW"
			pickedName.TextColor3 = if current then Kit.CYAN else Kit.DIM
		end
		local tint = if won then Kit.GREEN elseif current then Kit.WHITE else Kit.DIM
		lockText.Text = if won then "DONE" else "LOCK"
		lockText.TextColor3 = tint
		shackleStroke.Color = tint
		body.BackgroundColor3 = tint
	end

	local function pick(index: number)
		if stopped or won then
			return
		end
		local row = rows[index]
		if row.cleared then
			sound("Tap")
			return
		end
		selected = if selected == index then nil else index
		lock.NextSelectionLeft = row.button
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
		local index = selected
		if not index then
			say("TAP AN ACCOUNT'S ROW FIRST", Kit.CYAN)
			sound("Tap")
			return
		end
		local row = rows[index]
		flash = 1
		if Puzzle.judge(puzzle, row.account) then
			won = true
			flashColor = Kit.GREEN
			say(`{row.account} LOCKED. EON IS OUT`, Kit.GREEN)
			noteLeft = math.huge
			paint()
			sound("Good")
			if not stopped then
				api.win()
			end
		else
			-- A wrong lock marks that account safe, says why, and costs time.
			flashColor = Kit.RED
			row.cleared = true
			row.veil.Visible = true
			selected = nil
			local account = Puzzle.find(puzzle, row.account)
			row.veilText.Text = if account then `SAFE: {Puzzle.reason(account)}` else "SAFE"
			say(`{row.account} WAS SAFE. KEEP LOOKING`, Kit.AMBER)
			paint()
			sound("Bad")
			if not stopped then
				api.slip()
			end
		end
	end

	for index, row in rows do
		table.insert(connections, row.button.Activated:Connect(function()
			pick(index)
		end))
	end
	table.insert(connections, lock.Activated:Connect(lockIt))

	-- A scan line sweeps the day in, left to right.
	local rowsH = count * (rowH + ROW_GAP) - ROW_GAP
	local scan = Kit.frame(root, AXIS_X, ROWS_Y, 2, rowsH, Kit.CYAN, 0.2)
	scan.ZIndex = 8
	local sweep = 0
	local axisEnd = AXIS_X + Puzzle.SLOTS * SLOT_W
	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		if scan.Visible then
			sweep += dt
			local x = AXIS_X + (axisEnd - AXIS_X) * math.min(1, sweep / REVEAL_SECONDS)
			scan.Position = UDim2.fromOffset(x, ROWS_Y)
			for _, each in shown do
				if not each.item.Visible and each.x <= x then
					each.item.Visible = true
				end
			end
			if sweep >= REVEAL_SECONDS then
				scan.Visible = false
			end
		end
		if noteLeft > 0 then
			noteLeft -= dt
			if noteLeft <= 0 then
				note.Visible = false
			end
		end
		flash = math.max(0, flash - dt * 2.5)
		lockStroke.Color = (if won then Kit.GREEN else Kit.RED):Lerp(flashColor, flash)
		lockStroke.Thickness = 1 + 2 * flash
	end))

	paint()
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
		for _, each in shown do
			each.item.Visible = true
		end
		scan.Visible = false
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
