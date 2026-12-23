--!strict
-- PHISHING. EON mails fake orders to the crew. Each message comes up on its
-- own: check the sender, the SPF/DKIM badge, the reply-to and where the link
-- really goes, then TRUST it or REPORT it. A wrong call lets one more in.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.PhishPuzzle)

local W, H = 520, 270
local CARD_Y, CARD_H = 26, 172
local BUTTON_Y, BUTTON_H = 206, 62
local LABEL_W = 78
local READ_SECONDS = 0.4 -- a new message ignores presses this long
local RIGHT_PAUSE = 0.35
local WRONG_PAUSE = 1.5

local DIGITS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.One] = false,
	[Enum.KeyCode.KeypadOne] = false,
	[Enum.KeyCode.Two] = true,
	[Enum.KeyCode.KeypadTwo] = true,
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

	-- Reading with a gamepad is slower, so the inbox is one shorter.
	local queue: { Puzzle.Message } = table.clone(puzzle.messages)
	if api.isGamepad and #queue > 4 then
		table.remove(queue)
	end
	local sparesUsed = 0

	-- The crew's own domains, always in view.
	local ours = Kit.text(root, 4, 0, 400, 22, 16, Kit.CYAN)
	ours.Text = "OURS:  " .. table.concat(puzzle.ours, "   ")
	local count = Kit.text(root, 400, 0, 116, 22, 16, Kit.AMBER)
	count.TextXAlignment = Enum.TextXAlignment.Right

	local card = Kit.frame(root, 0, CARD_Y, W, CARD_H, Kit.ROW)
	corner(card, 5)
	local cardStroke = Kit.stroke(card, Kit.CYAN, 0.5, 1)

	local function label(y: number, text: string)
		local l = Kit.text(card, 12, y, LABEL_W, 26, 14, Kit.DIM)
		l.Text = text
	end
	label(8, "FROM")
	label(38, "REPLY-TO")
	label(108, "LINK")

	local from = Kit.text(card, 12 + LABEL_W, 6, 270, 30, 21, Kit.WHITE)
	from.TextWrapped = false
	Kit.fit(from)
	local badge = Kit.frame(card, W - 150, 8, 138, 26, Kit.INK)
	corner(badge, 4)
	local badgeStroke = Kit.stroke(badge, Kit.GREEN, 0, 2)
	local badgeText = Kit.centered(badge, 0, 0, 138, 26, 14, Kit.GREEN)

	local replyTo = Kit.text(card, 12 + LABEL_W, 36, W - 24 - LABEL_W, 28, 18, Kit.WHITE)
	replyTo.TextWrapped = false
	Kit.fit(replyTo)

	local chip = Kit.frame(card, 12, 70, 76, 28, Kit.RED)
	corner(chip, 4)
	local chipText = Kit.centered(chip, 0, 0, 76, 28, 14, Kit.WHITE)
	chipText.Text = "URGENT"
	local subject = Kit.text(card, 96, 68, W - 108, 32, 22, Kit.WHITE)
	subject.TextWrapped = false
	Kit.fit(subject)

	local link, linkStroke = Kit.button(card, 12 + LABEL_W, 106, W - 24 - LABEL_W, 30, 18, function() end)
	link.TextXAlignment = Enum.TextXAlignment.Left
	link.TextColor3 = Kit.CYAN
	link.AutoButtonColor = false
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.Parent = link
	local goesTo = Kit.text(card, 12, 140, W - 24, 28, 17, Kit.DIM)
	goesTo.TextWrapped = false
	Kit.fit(goesTo)

	-- After a wrong call the reason covers the idle buttons, so the whole
	-- card (and where the link went) stays in view.
	local verdict = Kit.frame(root, 0, BUTTON_Y, W, BUTTON_H, Kit.INK)
	verdict.ZIndex = 4
	verdict.Visible = false
	corner(verdict, 5)
	local verdictStroke = Kit.stroke(verdict, Kit.RED, 0, 2)
	local verdictText = Kit.centered(verdict, 10, 0, W - 20, BUTTON_H, 20, Kit.RED)
	verdictText.ZIndex = 5
	Kit.fit(verdictText)

	local desk = not api.isTouch and not api.isGamepad
	local trust, trustStroke = Kit.button(root, 0, BUTTON_Y, 254, BUTTON_H, 26, function() end)
	trust.Text = if desk then "TRUST  1" else "TRUST"
	trustStroke.Color = Kit.GREEN
	local report, reportStroke = Kit.button(root, 266, BUTTON_Y, 254, BUTTON_H, 26, function() end)
	report.Text = if desk then "REPORT  2" else "REPORT"
	reportStroke.Color = Kit.RED
	for _, b in { trust, report } do
		corner(b, 5)
	end

	link.NextSelectionDown = trust
	trust.NextSelectionUp = link
	report.NextSelectionUp = link
	trust.NextSelectionRight = report
	report.NextSelectionLeft = trust

	local at = 0
	local done = 0
	local shownFor = 0
	local waiting = 0 -- seconds until the next message, after a call
	local slide = 0
	local flash = 0
	local flashColor = Kit.CYAN
	local checked = false

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	local function drawCount()
		count.Text = if won then "INBOX CLEAR" else `{math.min(done + 1, #queue)} / {#queue}`
	end

	local function show(message: Puzzle.Message)
		from.Text = `{message.fromUser}@{message.fromDomain}`
		badgeText.Text = if message.authPass then "SPF/DKIM PASS" else "SPF/DKIM FAIL"
		local badgeColor = if message.authPass then Kit.GREEN else Kit.RED
		badgeText.TextColor3 = badgeColor
		badgeStroke.Color = badgeColor
		local reply = message.replyTo
		replyTo.Text = if reply then reply else "same as sender"
		replyTo.TextColor3 = if reply then Kit.WHITE else Kit.DIM
		chip.Visible = message.urgent
		subject.Position = UDim2.fromOffset(if message.urgent then 96 else 12, 68)
		subject.Text = message.subject
		link.Text = message.linkText
		checked = false
		goesTo.TextColor3 = Kit.DIM
		goesTo.Text = if api.isTouch
			then "Tap the link to see where it goes"
			elseif api.isGamepad then "Select the link to see where it goes"
			else "Click the link to see where it goes"
		verdict.Visible = false
		shownFor = 0
		slide = 1
		drawCount()
	end

	local function nextMessage()
		at += 1
		local message = queue[at]
		if message then
			show(message)
			if api.isGamepad then
				GuiService.SelectedObject = link
			end
		end
	end

	local function check()
		if stopped or won or waiting > 0 or checked then
			return
		end
		local message = queue[at]
		if not message then
			return
		end
		checked = true
		goesTo.Text = `GOES TO   {message.linkReal}`
		goesTo.TextColor3 = Kit.WHITE
		linkStroke.Transparency = 0
		sound("Tap")
	end

	local function call(isReport: boolean)
		if stopped or won or waiting > 0 or shownFor < READ_SECONDS then
			return
		end
		local message = queue[at]
		if not message then
			return
		end
		done += 1
		flash = 1
		if Puzzle.judge(message, isReport) then
			flashColor = Kit.GREEN
			waiting = RIGHT_PAUSE
			sound("Good")
		else
			flashColor = Kit.RED
			waiting = WRONG_PAUSE
			verdictText.Text = Puzzle.reason(puzzle, message)
			verdictText.TextColor3 = if message.fake then Kit.RED else Kit.AMBER
			verdictStroke.Color = verdictText.TextColor3
			verdict.Visible = true
			-- Show where the link went, even if it was never checked.
			checked = true
			goesTo.Text = `GOES TO   {message.linkReal}`
			goesTo.TextColor3 = Kit.WHITE
			linkStroke.Transparency = 0
			-- A wrong call lets EON slip one more into the inbox.
			sparesUsed += 1
			local spare = puzzle.spares[sparesUsed]
			if spare then
				table.insert(queue, spare)
			end
			sound("Bad")
			if not stopped then
				api.slip()
			end
		end
		if done >= #queue then
			won = true
			drawCount()
			if not stopped then
				api.win()
			end
		else
			count.Text = `{done} / {#queue}`
		end
	end

	table.insert(connections, link.Activated:Connect(check))
	table.insert(connections, trust.Activated:Connect(function()
		call(false)
	end))
	table.insert(connections, report.Activated:Connect(function()
		call(true)
	end))

	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local isReport = DIGITS[input.KeyCode]
		if isReport ~= nil and not processed then
			call(isReport)
		end
	end))

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		shownFor += dt
		if waiting > 0 and not won then
			waiting -= dt
			if waiting <= 0 then
				waiting = 0
				nextMessage()
			end
		end
		-- Each message slides in from the right.
		slide = math.max(0, slide - dt * 6)
		local ease = slide * slide
		card.Position = UDim2.fromOffset(40 * ease, CARD_Y)
		flash = math.max(0, flash - dt * 2.5)
		local rest = if won then Kit.GREEN else Kit.CYAN
		cardStroke.Color = rest:Lerp(flashColor, flash)
		cardStroke.Thickness = 1 + 3 * flash
		cardStroke.Transparency = 0.5 * (1 - flash)
		card.BackgroundColor3 = Kit.ROW:Lerp(flashColor, flash * 0.25)
		if not checked then
			linkStroke.Transparency = 0.45
		end
		local ready = shownFor >= READ_SECONDS and waiting <= 0 and not won
		trust.TextTransparency = if ready then 0 else 0.5
		report.TextTransparency = if ready then 0 else 0.5
	end))

	nextMessage()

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
			card.Position = UDim2.fromOffset(0, CARD_Y)
			cardStroke.Color = Kit.GREEN
			cardStroke.Transparency = 0
		end
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Phish: Types.Game = {
	goal = "Report the fakes, trust the rest",
	start = start,
}

return Phish
