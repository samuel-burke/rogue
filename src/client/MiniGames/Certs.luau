--!strict
-- FAKE CERTIFICATE. EON sits between the base's systems and their servers.
-- Pick a connection on the left to read the certificate it got, then ALLOW or
-- BLOCK it. Check who it was issued to, who issued it, the date and, where we
-- pinned one, the key. The padlock only means encrypted. EON has one too.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.CertsPuzzle)

local W, H = 520, 270
local TOP = 24
local LIST_W = 226
local GAP = 4
local CARD_X = 234
local CARD_W = W - CARD_X
local CARD_H = 184
local BUTTON_Y = 214
local LABEL_W = 84
local LINE_Y = { 30, 56, 82, 108, 134, 158 }
local LINE_H = 24
local MONO = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold)
local ALLOWED_BACK = Color3.fromRGB(10, 52, 34)
local BLOCKED_BACK = Color3.fromRGB(70, 14, 12)
local READ_SECONDS = 0.4 -- a new certificate ignores presses this long
local RIGHT_PAUSE = 0.3
local WRONG_PAUSE = 1.6

local DIGITS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.One] = false,
	[Enum.KeyCode.KeypadOne] = false,
	[Enum.KeyCode.Two] = true,
	[Enum.KeyCode.KeypadTwo] = true,
}

type Row = {
	button: TextButton,
	stroke: UIStroke,
	host: TextLabel,
	state: TextLabel,
	call: boolean?, -- true blocked, false allowed, nil not yet
	flash: number,
	flashColor: Color3,
}

local function round(target: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

-- A small closed padlock.
local function padlock(parent: Instance, x: number, y: number, color: Color3)
	local shackle = Kit.frame(parent, x + 2, y, 10, 10, color, 1)
	round(shackle, 5)
	Kit.stroke(shackle, color, 0, 2)
	local body = Kit.frame(parent, x, y + 6, 14, 10, color)
	round(body, 2)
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
	local count = #puzzle.connections
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false
	local rows: { Row } = {}
	local at = 1
	local done = 0
	local shownFor = 0
	local waiting = 0 -- seconds until the next certificate, after a call
	local cardFlash, cardColor = 0, Kit.CYAN

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	-- What we trust, and the date, always in view.
	local trust = Kit.text(root, 4, 0, 330, 20, 13, Kit.CYAN)
	trust.TextWrapped = false
	trust.Text = "TRUSTED:  " .. table.concat(puzzle.trusted, "   ")
	Kit.fit(trust)
	local today = Kit.text(root, 340, 0, W - 344, 20, 13, Kit.AMBER)
	today.TextXAlignment = Enum.TextXAlignment.Right
	today.Text = "TODAY  " .. puzzle.today

	-- The connections.
	local rowH = math.min(44, math.floor((H - TOP - (count - 1) * GAP) / count))
	for index, data in puzzle.connections do
		local button = Instance.new("TextButton")
		button.Name = "Row" .. index
		button.Position = UDim2.fromOffset(0, TOP + (index - 1) * (rowH + GAP))
		button.Size = UDim2.fromOffset(LIST_W, rowH)
		button.BackgroundColor3 = Kit.ROW
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = root
		round(button, 4)
		local system = Kit.text(button, 8, 0, 58, rowH, 12, Kit.DIM)
		system.Text = data.system
		Kit.fit(system)
		local host = Kit.text(button, 66, 0, 116, rowH, 15, Kit.WHITE)
		host.TextWrapped = false
		host.Text = data.host
		Kit.fit(host)
		local state = Kit.text(button, 184, 0, 38, rowH, 11, Kit.DIM)
		state.TextXAlignment = Enum.TextXAlignment.Right
		state.Text = ""
		rows[index] = {
			button = button,
			stroke = Kit.stroke(button, Kit.CYAN, 0.7),
			host = host,
			state = state,
			call = nil,
			flash = 0,
			flashColor = Kit.CYAN,
		}
	end

	-- The certificate.
	local card = Kit.frame(root, CARD_X, TOP, CARD_W, CARD_H, Kit.INK)
	round(card, 5)
	local cardStroke = Kit.stroke(card, Kit.CYAN, 0.5, 1)
	padlock(card, 10, 5, Kit.GREEN)
	local lockText = Kit.text(card, 30, 2, 120, 22, 13, Kit.GREEN)
	lockText.Text = "ENCRYPTED"
	local stamp = Kit.frame(card, CARD_W - 104, 4, 94, 22, Kit.INK)
	stamp.Rotation = -5
	round(stamp, 3)
	Kit.stroke(stamp, Kit.GREEN, 0, 2)
	local stampText = Kit.centered(stamp, 0, 0, 94, 22, 14, Kit.GREEN)
	stampText.Text = "VERIFIED"

	local labels = { "CONNECTS TO", "ISSUED TO", "ISSUER", "VALID UNTIL", "KEY", "PINNED KEY" }
	local values: { TextLabel } = {}
	for index, name in labels do
		local label = Kit.text(card, 10, LINE_Y[index], LABEL_W, LINE_H, 11, Kit.DIM)
		label.Text = name
		local value = Kit.text(card, 10 + LABEL_W, LINE_Y[index], CARD_W - 20 - LABEL_W, LINE_H, 16, Kit.WHITE)
		value.TextWrapped = false
		Kit.fit(value)
		if index >= 5 then
			value.FontFace = MONO
		end
		values[index] = value
	end
	-- A thin rule between what it meant to reach and what came back.
	Kit.frame(card, 10, LINE_Y[2] - 2, CARD_W - 20, 1, Kit.DIM, 0.6)

	-- Covers the top of the card after a wrong call, with the reason.
	local verdict = Kit.frame(card, 0, 0, CARD_W, 28, Kit.INK)
	verdict.ZIndex = 4
	verdict.Visible = false
	round(verdict, 5)
	local verdictText = Kit.centered(verdict, 6, 0, CARD_W - 12, 28, 15, Kit.RED)
	verdictText.ZIndex = 5
	Kit.fit(verdictText)

	local desk = not api.isTouch and not api.isGamepad
	local allow, allowStroke = Kit.button(root, CARD_X, BUTTON_Y, 138, H - BUTTON_Y, 24, function() end)
	allow.Text = if desk then "ALLOW  1" else "ALLOW"
	allowStroke.Color = Kit.GREEN
	local block, blockStroke = Kit.button(root, CARD_X + 148, BUTTON_Y, 138, H - BUTTON_Y, 24, function() end)
	block.Text = if desk then "BLOCK  2" else "BLOCK"
	blockStroke.Color = Kit.RED
	round(allow, 5)
	round(block, 5)
	allow.NextSelectionRight = block
	block.NextSelectionLeft = allow

	local function show(index: number)
		at = index
		local data = puzzle.connections[index]
		stamp.Visible = data.stamp
		values[1].Text = data.host
		values[1].TextColor3 = Kit.CYAN
		values[2].Text = data.subject
		values[3].Text = data.issuer
		values[4].Text = data.validUntil
		values[5].Text = data.pin
		local pinned = data.pinned
		values[6].Text = if pinned then pinned else "not pinned"
		values[6].TextColor3 = if pinned then Kit.WHITE else Kit.DIM
		verdict.Visible = false
		shownFor = 0
		-- Up from the buttons goes back to the row being read.
		allow.NextSelectionUp = rows[index].button
		block.NextSelectionUp = rows[index].button
		allow.NextSelectionLeft = rows[index].button
	end

	local function nextOpen(): number?
		for offset = 1, count do
			local index = (at - 1 + offset) % count + 1
			if rows[index].call == nil then
				return index
			end
		end
		return nil
	end

	local function call(isBlock: boolean)
		if stopped or won or waiting > 0 or shownFor < READ_SECONDS then
			return
		end
		local row = rows[at]
		local data = puzzle.connections[at]
		if not row or row.call ~= nil then
			return
		end
		-- Either way the row ends up as it should be.
		row.call = data.bad
		row.flash = 1
		row.state.Text = if data.bad then "BLOCK" else "ALLOW"
		row.state.TextColor3 = if data.bad then Kit.RED else Kit.GREEN
		done += 1
		cardFlash = 1
		if Puzzle.judge(data, isBlock) then
			row.flashColor = if data.bad then Kit.AMBER else Kit.GREEN
			cardColor = Kit.GREEN
			waiting = RIGHT_PAUSE
			sound("Good")
		else
			row.flashColor = Kit.RED
			cardColor = Kit.RED
			waiting = WRONG_PAUSE
			verdictText.Text = Puzzle.reason(puzzle, data)
			verdictText.TextColor3 = if data.bad then Kit.RED else Kit.AMBER
			verdict.Visible = true
			sound("Bad")
			if not stopped then
				api.slip()
			end
		end
		if done >= count then
			won = true
			if not stopped then
				api.win()
			end
		end
	end

	-- Picking a row shows its certificate. A row already called can be read again.
	local function pick(index: number)
		if stopped or won or index == at and shownFor > 0 then
			if api.isGamepad and not stopped and not won then
				GuiService.SelectedObject = allow
			end
			return
		end
		if waiting > 0 then
			return
		end
		sound("Tap")
		show(index)
		if api.isGamepad then
			GuiService.SelectedObject = allow
		end
	end

	for index, row in rows do
		table.insert(connections, row.button.Activated:Connect(function()
			pick(index)
		end))
		row.button.NextSelectionRight = allow
		if index > 1 then
			row.button.NextSelectionUp = rows[index - 1].button
		end
		if index < count then
			row.button.NextSelectionDown = rows[index + 1].button
		end
	end
	table.insert(connections, allow.Activated:Connect(function()
		call(false)
	end))
	table.insert(connections, block.Activated:Connect(function()
		call(true)
	end))
	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local isBlock = DIGITS[input.KeyCode]
		if isBlock ~= nil and not processed then
			call(isBlock)
		end
	end))

	local function paint(dt: number)
		for index, row in rows do
			row.flash = math.max(0, row.flash - dt * 2.5)
			local back, edge, edgeClear, thickness = Kit.ROW, Kit.CYAN, 0.7, 1
			if row.call == true then
				back, edge, edgeClear = BLOCKED_BACK, Kit.RED, 0.3
			elseif row.call == false then
				back, edge, edgeClear = ALLOWED_BACK, Kit.GREEN, 0.4
			end
			if index == at and not won then
				edge, edgeClear, thickness = Kit.WHITE, 0, 2
			end
			row.button.BackgroundColor3 = back:Lerp(row.flashColor, row.flash * 0.5)
			row.stroke.Color = edge:Lerp(row.flashColor, row.flash)
			row.stroke.Transparency = edgeClear * (1 - row.flash)
			row.stroke.Thickness = thickness
			row.host.TextColor3 = if row.call == true then Color3.fromRGB(255, 150, 140) else Kit.WHITE
		end
		cardFlash = math.max(0, cardFlash - dt * 2.5)
		local rest = if won then Kit.GREEN else Kit.CYAN
		cardStroke.Color = rest:Lerp(cardColor, cardFlash)
		cardStroke.Thickness = 1 + 2 * cardFlash
		cardStroke.Transparency = 0.5 * (1 - cardFlash)
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		shownFor += dt
		if waiting > 0 and not won then
			waiting -= dt
			if waiting <= 0 then
				waiting = 0
				local index = nextOpen()
				if index then
					show(index)
				end
			end
		end
		paint(dt)
		local ready = shownFor >= READ_SECONDS and waiting <= 0 and not won and rows[at].call == nil
		allow.TextTransparency = if ready then 0 else 0.5
		block.TextTransparency = if ready then 0 else 0.5
	end))

	show(1)
	if api.isGamepad then
		GuiService.SelectedObject = allow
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
		cardFlash = 0
		paint(0)
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Certs: Types.Game = {
	goal = "Block the fake certificates, allow the rest",
	start = start,
}

return Certs
