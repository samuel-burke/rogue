--!strict
-- ZERO DAY. One or two warning cards at the top, like "WEBMAIL older than 4.2",
-- and the base's services as big tiles below, each with a name and a version.
-- Tap every tile a card hits. From level 3 the tiles say inside or outside, the
-- ones outside and under attack go first, and one tile only looks like a hit.
-- A patch on a safe tile takes it down for a moment.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local PatchPuzzle = require(ReplicatedStorage.Shared.Cyber.PatchPuzzle)

type Tile = {
	button: TextButton,
	stroke: UIStroke,
	name: TextLabel,
	version: TextLabel,
	tag: Frame,
	tagStroke: UIStroke,
	tagText: TextLabel,
	outside: boolean,
	down: number, -- seconds it stays down after a wrong patch
	hint: number, -- glows to show it should have gone first
	flash: number,
	flashColor: Color3,
}

local W, H = 520, 270
local CARD_H = 62
local GAP = 8
local RULE_Y, RULE_H = 68, 22
local TILES_Y = 96
local TAG_W, TAG_H = 84, 18
local DOWN_SECONDS = 1.2
local HINT_SECONDS = 1.4
local STATUS_SECONDS = 2.6
local OUTSIDE = Color3.fromRGB(255, 180, 70)
local PATCHED_BACK = Color3.fromRGB(10, 52, 34)
local DOWN_BACK = Color3.fromRGB(80, 14, 12)

local function round(target: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = target
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local tier = math.clamp(math.floor(level), 1, 5)
	local puzzle = PatchPuzzle.generate(tier, seed)
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false
	local patched: PatchPuzzle.Set = {}
	local total = PatchPuzzle.total(puzzle)
	local dots: { Frame } = {}

	-- The warning cards.
	local cards = #puzzle.cards
	local cardW = if cards == 1 then 330 else (W - GAP * (cards - 1)) / cards
	local cardX = if cards == 1 then (W - cardW) / 2 else 0
	for index, card in puzzle.cards do
		local x = cardX + (index - 1) * (cardW + GAP)
		local color = if card.attack then Kit.RED else Kit.AMBER
		local box = Kit.frame(root, x, 0, cardW, CARD_H, Kit.INK)
		round(box, 6)
		Kit.stroke(box, color, 0.2, 2)
		local dot = Kit.frame(box, 10, 8, 8, 8, color)
		round(dot, 4)
		if card.attack then
			table.insert(dots, dot)
		end
		local state = Kit.text(box, 22, 4, cardW - 130, 16, 12, color)
		state.Text = if card.attack then "UNDER ATTACK" else "BUG FOUND"
		local product = Kit.text(box, 10, 22, cardW - 124, 34, 24, Kit.WHITE)
		product.Text = card.product
		Kit.fit(product)
		local older = Kit.centered(box, cardW - 106, 4, 98, 14, 12, Kit.DIM)
		older.Text = "OLDER THAN"
		local fixed = Kit.centered(box, cardW - 106, 17, 98, 42, 38, color)
		fixed.Text = card.fixed
	end

	-- The rule line and the count.
	local baseRule = if puzzle.ordered then "OUTSIDE + UNDER ATTACK GOES FIRST" else "TAP EVERY TILE A CARD HITS"
	local rule = Kit.text(root, 4, RULE_Y, W - 128, RULE_H, 14, Kit.DIM)
	rule.Text = baseRule
	Kit.fit(rule)
	local countText = Kit.text(root, W - 124, RULE_Y, 122, RULE_H, 14, Kit.WHITE)
	countText.TextXAlignment = Enum.TextXAlignment.Right
	local statusLeft = 0

	-- The tiles: one row up to four, then rows of three.
	local count = #puzzle.services
	local cols = if count <= 4 then count else 3
	local lines = math.ceil(count / cols)
	local tileW = (W - GAP * (cols - 1)) / cols
	local tileH = math.min(150, (H - TILES_Y - GAP * (lines - 1)) / lines)
	local big = math.clamp(math.floor(tileH * 0.36), 30, 50)
	local tiles: { Tile } = {}
	for index, service in puzzle.services do
		local line = (index - 1) // cols
		local column = (index - 1) % cols
		local inLine = math.min(cols, count - line * cols)
		local offset = (W - (inLine * tileW + (inLine - 1) * GAP)) / 2
		local x = offset + column * (tileW + GAP)
		local y = TILES_Y + line * (tileH + GAP)

		local button = Instance.new("TextButton")
		button.Name = `{service.name} {service.version}`
		button.Position = UDim2.fromOffset(x, y)
		button.Size = UDim2.fromOffset(tileW, tileH)
		button.BackgroundColor3 = Kit.ROW
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = root
		round(button, 6)

		local name = Kit.centered(button, 8, 6, tileW - 16, 22, 18, Kit.WHITE)
		name.Text = service.name
		Kit.fit(name)
		local versionTop = 28
		local versionH = tileH - versionTop - (if puzzle.ordered then TAG_H + 8 else 8)
		local version = Kit.centered(button, 4, versionTop, tileW - 8, versionH, big, Kit.WHITE)
		version.Text = service.version

		local tag = Kit.frame(button, (tileW - TAG_W) / 2, tileH - TAG_H - 6, TAG_W, TAG_H, Kit.INK)
		round(tag, 4)
		local tagStroke = Kit.stroke(tag, if service.outside then OUTSIDE else Kit.DIM, 0.2)
		local tagText = Kit.centered(tag, 0, 0, TAG_W, TAG_H, 12, if service.outside then OUTSIDE else Kit.DIM)
		tagText.Text = if service.outside then "OUTSIDE" else "INSIDE"
		tag.Visible = puzzle.ordered

		tiles[index] = {
			button = button,
			stroke = Kit.stroke(button, Kit.CYAN, 0.6),
			name = name,
			version = version,
			tag = tag,
			tagStroke = tagStroke,
			tagText = tagText,
			outside = service.outside,
			down = 0,
			hint = 0,
			flash = 0,
			flashColor = Kit.WHITE,
		}
	end

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	local function drawCount()
		local done = total - PatchPuzzle.remaining(puzzle, patched)
		countText.Text = if won then "ALL PATCHED" else `PATCHED {done} / {total}`
		countText.TextColor3 = if won then Kit.GREEN else Kit.WHITE
	end

	local function say(text: string, color: Color3)
		rule.Text = text
		rule.TextColor3 = color
		statusLeft = STATUS_SECONDS
	end

	local function setTag(tile: Tile, text: string, color: Color3)
		tile.tag.Visible = true
		tile.tagText.Text = text
		tile.tagText.TextColor3 = color
		tile.tagStroke.Color = color
	end

	local function restTag(tile: Tile)
		if puzzle.ordered then
			setTag(tile, if tile.outside then "OUTSIDE" else "INSIDE", if tile.outside then OUTSIDE else Kit.DIM)
		else
			tile.tag.Visible = false
		end
	end

	-- After a patch the gamepad moves on to the next open tile.
	local function focusNext(from: number)
		if not api.isGamepad or stopped or won then
			return
		end
		for step = 1, count do
			local index = (from - 1 + step) % count + 1
			if not patched[index] then
				GuiService.SelectedObject = tiles[index].button
				return
			end
		end
	end

	local function press(index: number)
		if stopped or won then
			return
		end
		local tile = tiles[index]
		if tile.down > 0 then
			return
		end
		local why = PatchPuzzle.why(puzzle, patched, index)
		local card = PatchPuzzle.cardFor(puzzle, index)
		local result = PatchPuzzle.press(puzzle, patched, index)
		if result == "Already" then
			return
		elseif result == "Patched" then
			tile.flash = 1
			tile.flashColor = Kit.GREEN
			tile.button.Selectable = false
			if card then
				-- It now runs the fixed version.
				tile.version.Text = card.fixed
			end
			setTag(tile, "PATCHED", Kit.GREEN)
			if PatchPuzzle.done(puzzle, patched) then
				won = true
				say("EVERY HIT TILE IS PATCHED", Kit.GREEN)
				statusLeft = math.huge
			end
			drawCount()
			focusNext(index)
			sound("Good")
			if won and not stopped then
				api.win()
			end
			return
		end
		if result == "NotAffected" then
			-- It was safe, and now it is down for a moment.
			tile.down = DOWN_SECONDS
			tile.flash = 1
			tile.flashColor = Kit.RED
			setTag(tile, "DOWN", Kit.RED)
			say(why, Kit.RED)
		else
			tile.flash = 1
			tile.flashColor = Kit.AMBER
			for other, each in tiles do
				if not patched[other] and PatchPuzzle.urgent(puzzle, other) then
					each.hint = HINT_SECONDS
				end
			end
			say(why, Kit.AMBER)
		end
		sound("Bad")
		if not stopped then
			api.slip()
		end
	end

	for index, tile in tiles do
		table.insert(connections, tile.button.Activated:Connect(function()
			press(index)
		end))
	end

	local clock = 0

	local function paint(dt: number)
		for index, tile in tiles do
			tile.flash = math.max(0, tile.flash - dt * 2.5)
			local wasDown = tile.down > 0
			tile.down = math.max(0, tile.down - dt)
			tile.hint = math.max(0, tile.hint - dt)
			local back, edge, edgeClear = Kit.ROW, Kit.CYAN, 0.6
			if patched[index] then
				back, edge, edgeClear = PATCHED_BACK, Kit.GREEN, 0.2
				tile.version.TextColor3 = Kit.GREEN
				tile.name.TextColor3 = Kit.GREEN
			elseif tile.down > 0 then
				back, edge, edgeClear = DOWN_BACK, Kit.RED, 0
				tile.version.TextColor3 = Kit.DIM
			else
				if wasDown then
					restTag(tile)
					tile.version.TextColor3 = Kit.WHITE
				end
				if tile.hint > 0 then
					local pulse = 0.5 + 0.5 * math.sin(clock * 14)
					edge, edgeClear = Kit.AMBER, 0.6 * (1 - pulse)
				end
			end
			tile.button.BackgroundColor3 = back:Lerp(tile.flashColor, tile.flash * 0.35)
			tile.stroke.Color = edge:Lerp(tile.flashColor, tile.flash)
			tile.stroke.Transparency = edgeClear * (1 - tile.flash)
			tile.stroke.Thickness = if tile.hint > 0 or tile.flash > 0.3 then 3 else 1
		end
		-- The under attack dots blink.
		local blink = if won then 0.6 else 0.5 - 0.5 * math.cos(clock * 6)
		for _, dot in dots do
			dot.BackgroundTransparency = blink * 0.8
		end
		if statusLeft > 0 then
			statusLeft -= dt
			if statusLeft <= 0 then
				rule.Text = baseRule
				rule.TextColor3 = Kit.DIM
			end
		end
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt
		paint(dt)
	end))

	drawCount()
	if api.isGamepad then
		GuiService.SelectedObject = tiles[1].button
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
				tile.flash = 0
				tile.hint = 0
			end
			paint(0)
		end
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Patch: Types.Game = {
	goal = "Patch every tile the cards warn about",
	start = start,
}

return Patch
