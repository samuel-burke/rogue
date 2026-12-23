--!strict
-- SPOOFED. EON spoofs the crew's mail and the base's connections. One card at
-- a time: a message or a connection with two or three facts. Swipe it right
-- (or press TRUST) to keep it, left (or press BLOCK) to throw it out. A fake
-- has one tell among its facts and nothing marks it. A wrong call costs time,
-- says why for a moment, and the card goes the way it should have gone.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.SwipePuzzle)

local W, H = 520, 270
local CARD_X, CARD_Y, CARD_W, CARD_H = 30, 26, 460, 170
local BUTTON_Y, BUTTON_H = 204, 66
local BUTTON_W = 254
local LABEL_W = 104
local FACT_Y, FACT_H = 68, 32
local MONO = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold)
local READ_SECONDS = 0.25 -- a new card ignores calls this long
local IN_SECONDS = 0.14
local OUT_SECONDS = 0.2
local RIGHT_FLASH = 0.12 -- a right call holds the card this long before it goes
local WRONG_PAUSE = 1.1
local SWIPE_PX = 70 -- how far a drag must go to count
local OUT_PX = 560
local TILT = 0.04 -- degrees of tilt for each pixel of drag

-- Keys and pad buttons. True is BLOCK, false is TRUST.
local KEYS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.A] = true,
	[Enum.KeyCode.Left] = true,
	[Enum.KeyCode.One] = true,
	[Enum.KeyCode.KeypadOne] = true,
	[Enum.KeyCode.DPadLeft] = true,
	[Enum.KeyCode.ButtonL1] = true,
	[Enum.KeyCode.D] = false,
	[Enum.KeyCode.Right] = false,
	[Enum.KeyCode.Two] = false,
	[Enum.KeyCode.KeypadTwo] = false,
	[Enum.KeyCode.DPadRight] = false,
	[Enum.KeyCode.ButtonR1] = false,
}
-- The shoulder buttons never move the selection, so they always count.
local SHOULDERS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.ButtonL1] = true,
	[Enum.KeyCode.ButtonR1] = true,
}

type Phase = "In" | "Ready" | "Hold" | "Out" | "Done"

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function isPress(input: InputObject): boolean
	local kind = input.UserInputType
	return kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local puzzle = Puzzle.generate(seed, level)
	local count = #puzzle.cards
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false
	local reduced = GuiService.ReducedMotionEnabled

	-- What to check against, for the card in view.
	local reference = Kit.text(root, 4, 0, 400, 22, 15, Kit.CYAN)
	reference.TextWrapped = false
	Kit.fit(reference)
	local counter = Kit.text(root, 404, 0, 112, 22, 16, Kit.AMBER)
	counter.TextXAlignment = Enum.TextXAlignment.Right

	-- Faint arrows either side say which way is which.
	local leftHint = Kit.centered(root, 0, CARD_Y, CARD_X, CARD_H, 26, Kit.RED)
	leftHint.Text = "<"
	leftHint.TextTransparency = 0.6
	local rightHint = Kit.centered(root, CARD_X + CARD_W, CARD_Y, W - CARD_X - CARD_W, CARD_H, 26, Kit.GREEN)
	rightHint.Text = ">"
	rightHint.TextTransparency = 0.6

	-- The card slides off the edge of the play area, not over the panel.
	local deck = Kit.layer(root, W, H)
	deck.Name = "Deck"
	deck.ClipsDescendants = true
	local card = Kit.frame(deck, CARD_X, CARD_Y, CARD_W, CARD_H, Kit.ROW)
	card.Name = "Card"
	card.Active = true
	corner(card, 8)
	local cardStroke = Kit.stroke(card, Kit.CYAN, 0.5, 1)
	local tag = Kit.text(card, 14, 6, 300, 18, 14, Kit.DIM)
	local title = Kit.text(card, 14, 24, CARD_W - 28, 34, 26, Kit.WHITE)
	title.TextWrapped = false
	Kit.fit(title)
	Kit.frame(card, 14, 62, CARD_W - 28, 1, Kit.DIM, 0.6)

	local stamp = Kit.frame(card, CARD_W - 108, 6, 94, 22, Kit.INK)
	stamp.Rotation = -5
	corner(stamp, 3)
	Kit.stroke(stamp, Kit.GREEN, 0, 2)
	local stampText = Kit.centered(stamp, 0, 0, 94, 22, 14, Kit.GREEN)
	stampText.Text = "VERIFIED"

	local labels: { TextLabel } = {}
	local values: { TextLabel } = {}
	for index = 1, Puzzle.MAX_FACTS do
		local y = FACT_Y + (index - 1) * FACT_H
		local label = Kit.text(card, 14, y, LABEL_W, FACT_H, 15, Kit.DIM)
		local value = Kit.text(card, 14 + LABEL_W, y, CARD_W - 28 - LABEL_W, FACT_H, 22, Kit.WHITE)
		value.TextWrapped = false
		Kit.fit(value)
		labels[index] = label
		values[index] = value
	end

	-- Shown in the card's place once every card is done.
	local clear = Kit.centered(root, CARD_X, CARD_Y, CARD_W, CARD_H, 30, Kit.GREEN)
	clear.Text = "ALL CHECKED"
	clear.Visible = false

	-- After a wrong call the reason covers the buttons, so the card stays in view.
	local verdict = Kit.frame(root, 0, BUTTON_Y, W, BUTTON_H, Kit.INK)
	verdict.ZIndex = 4
	verdict.Visible = false
	corner(verdict, 5)
	local verdictStroke = Kit.stroke(verdict, Kit.RED, 0, 2)
	local verdictText = Kit.centered(verdict, 10, 0, W - 20, BUTTON_H, 22, Kit.RED)
	verdictText.ZIndex = 5
	Kit.fit(verdictText)

	local block, blockStroke = Kit.button(root, 0, BUTTON_Y, BUTTON_W, BUTTON_H, 26, function() end)
	block.Name = "Block"
	blockStroke.Color = Kit.RED
	local trust, trustStroke = Kit.button(root, W - BUTTON_W, BUTTON_Y, BUTTON_W, BUTTON_H, 26, function() end)
	trust.Name = "Trust"
	trustStroke.Color = Kit.GREEN
	if api.isGamepad then
		block.Text = "LB  BLOCK"
		trust.Text = "TRUST  RB"
	elseif api.isTouch then
		block.Text = "<  BLOCK"
		trust.Text = "TRUST  >"
	else
		block.Text = "A  BLOCK"
		trust.Text = "TRUST  D"
	end
	for _, b in { block, trust } do
		corner(b, 5)
	end
	block.NextSelectionRight = trust
	trust.NextSelectionLeft = block

	local at = 0
	local done = 0
	local phase: Phase = "In"
	local timer = 0 -- seconds into the current phase
	local shownFor = 0
	local dragX = 0 -- how far the card sits from the middle, in panel pixels
	local outFrom = 0
	local outDir = 0 -- -1 left, 1 right
	local hand: InputObject? = nil
	local handFrom = 0
	local flash = 0
	local flashColor = Kit.CYAN

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	local function scale(): number
		return math.max(area.AbsoluteSize.X / W, 0.1)
	end

	local function show(index: number)
		local data = puzzle.cards[index]
		tag.Text = data.tag
		title.Text = data.title
		stamp.Visible = data.stamp
		local facts = data.facts
		-- Two facts sit a little lower, so the card does not look half empty.
		local top = FACT_Y + (Puzzle.MAX_FACTS - #facts) * FACT_H // 2
		for row = 1, Puzzle.MAX_FACTS do
			local fact = facts[row]
			local label, value = labels[row], values[row]
			label.Visible = fact ~= nil
			value.Visible = fact ~= nil
			if fact then
				label.Text = fact.label
				value.Text = fact.value
				local isKey = fact.check == "Key" or fact.check == "Pinned"
				value.FontFace = if isKey then MONO else Kit.BOLD
				label.Position = UDim2.fromOffset(14, top + (row - 1) * FACT_H)
				value.Position = UDim2.fromOffset(14 + LABEL_W, top + (row - 1) * FACT_H)
			end
		end
		if data.kind == "Message" then
			reference.Text = "OURS:  " .. table.concat(puzzle.ours, "   ")
		else
			reference.Text = `TRUSTED:  {table.concat(puzzle.trusted, ",  ")}     TODAY  {puzzle.today}`
		end
		counter.Text = `{index} / {count}`
		verdict.Visible = false
		dragX = 0
		shownFor = 0
	end

	local function nextCard()
		at += 1
		if at > count then
			phase = "Done"
			card.Visible = false
			clear.Visible = true
			return
		end
		show(at)
		phase = "In"
		timer = 0
	end

	local function leave(direction: number)
		phase = "Out"
		timer = 0
		outFrom = dragX
		outDir = direction
	end

	local function call(isBlock: boolean)
		if stopped or won or (phase ~= "Ready" and phase ~= "In") or shownFor < READ_SECONDS then
			return
		end
		hand = nil
		done += 1
		flash = 1
		local isFake = Puzzle.isFake(puzzle, at)
		-- The card always leaves the way it should have gone.
		outDir = if isFake then -1 else 1
		if Puzzle.judge(puzzle, at, isBlock) then
			flashColor = Kit.GREEN
			sound("Good")
			if math.abs(dragX) >= SWIPE_PX then
				leave(outDir)
			else
				phase = "Hold"
				timer = WRONG_PAUSE - RIGHT_FLASH
			end
		else
			flashColor = Kit.RED
			phase = "Hold"
			timer = 0
			verdictText.Text = Puzzle.reason(puzzle, at)
			verdictText.TextColor3 = if isFake then Kit.RED else Kit.AMBER
			verdictStroke.Color = verdictText.TextColor3
			verdict.Visible = true
			sound("Bad")
			if not stopped then
				api.slip()
			end
		end
		if done >= count then
			won = true
			counter.Text = "ALL CLEAR"
			if not stopped then
				api.win()
			end
		end
	end

	table.insert(connections, block.Activated:Connect(function()
		call(true)
	end))
	table.insert(connections, trust.Activated:Connect(function()
		call(false)
	end))

	-- Drag the card with a finger or the mouse.
	table.insert(connections, card.InputBegan:Connect(function(input: InputObject)
		if isPress(input) and (phase == "Ready" or phase == "In") and not won then
			hand = input
			handFrom = input.Position.X - dragX * scale()
		end
	end))
	table.insert(connections, UserInputService.InputChanged:Connect(function(input: InputObject)
		local held = hand
		if not held then
			return
		end
		local isMouse = input.UserInputType == Enum.UserInputType.MouseMovement
			and held.UserInputType == Enum.UserInputType.MouseButton1
		if input ~= held and not isMouse then
			return
		end
		dragX = math.clamp((input.Position.X - handFrom) / scale(), -CARD_X - CARD_W, CARD_X + CARD_W)
	end))
	table.insert(connections, UserInputService.InputEnded:Connect(function(input: InputObject)
		local held = hand
		if not held then
			return
		end
		local isSame = input == held
			or (input.UserInputType == Enum.UserInputType.MouseButton1 and held.UserInputType == input.UserInputType)
		if not isSame then
			return
		end
		hand = nil
		if math.abs(dragX) >= SWIPE_PX then
			call(dragX < 0)
		end
		-- A short drag springs back by itself.
	end))

	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local isBlock = KEYS[input.KeyCode]
		if isBlock == nil then
			return
		end
		-- With a button selected, the D-pad moves between the two instead.
		if processed and not SHOULDERS[input.KeyCode] then
			return
		end
		call(isBlock)
	end))

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		shownFor += dt
		timer += dt
		local x, y, tilt = dragX, 0, dragX * TILT
		if phase == "In" then
			local t = math.min(timer / IN_SECONDS, 1)
			y = 16 * (1 - t) * (1 - t)
			if t >= 1 then
				phase = "Ready"
			end
		elseif phase == "Ready" then
			if not hand then
				-- Spring back to the middle.
				dragX *= math.exp(-18 * dt)
				if math.abs(dragX) < 0.5 then
					dragX = 0
				end
				x, tilt = dragX, dragX * TILT
			end
		elseif phase == "Hold" then
			dragX *= math.exp(-18 * dt)
			x, tilt = dragX, dragX * TILT
			if timer >= WRONG_PAUSE then
				leave(outDir)
			end
		elseif phase == "Out" then
			local t = math.min(timer / OUT_SECONDS, 1)
			x = outFrom + (outDir * OUT_PX - outFrom) * t * t
			tilt = x * TILT
			if t >= 1 then
				nextCard()
				x, tilt = 0, 0
				if phase == "In" then
					y = 16
				end
			end
		end
		if reduced then
			tilt = 0
		end
		card.Position = UDim2.fromOffset(CARD_X + x, CARD_Y + y)
		card.Rotation = tilt

		-- Leaning the card tints it toward the call it would make.
		local lean = if phase == "Ready" or phase == "In" then math.clamp(dragX / SWIPE_PX, -1, 1) else 0
		local leanColor = if lean < 0 then Kit.RED else Kit.GREEN
		flash = math.max(0, flash - dt * 2.5)
		local rest = if won then Kit.GREEN else Kit.CYAN
		local edge = rest:Lerp(leanColor, math.abs(lean))
		cardStroke.Color = edge:Lerp(flashColor, flash)
		cardStroke.Thickness = 1 + 2 * math.abs(lean) + 3 * flash
		cardStroke.Transparency = 0.5 * (1 - math.max(flash, math.abs(lean)))
		local back = Kit.ROW:Lerp(leanColor, math.abs(lean) * 0.18)
		card.BackgroundColor3 = back:Lerp(flashColor, flash * 0.3)
		blockStroke.Thickness = 1 + 2 * math.max(-lean, 0)
		trustStroke.Thickness = 1 + 2 * math.max(lean, 0)
		blockStroke.Transparency = 0.45 * (1 - math.max(-lean, 0))
		trustStroke.Transparency = 0.45 * (1 - math.max(lean, 0))

		local ready = (phase == "Ready" or phase == "In") and shownFor >= READ_SECONDS and not won
		block.TextTransparency = if ready then 0 else 0.5
		trust.TextTransparency = if ready then 0 else 0.5
	end))

	nextCard()
	if api.isGamepad then
		GuiService.SelectedObject = block
	end

	-- The last picture stays up; whoever owns the area clears it.
	return function()
		if stopped then
			return
		end
		stopped = true
		hand = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		if won then
			card.Visible = false
			clear.Visible = true
		end
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Swipe: Types.Game = {
	goal = "Swipe the fakes away, keep the real ones",
	start = start,
}

return Swipe
