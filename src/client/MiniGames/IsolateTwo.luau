--!strict
-- WORM for two. The network is split across two consoles: this one shows and
-- cuts one half, the partner's the other. The worm moves on its own the whole
-- time. It takes a cut in each half, both in the same numbered gap, or it goes
-- round through a crossing. So each looks for a gap with one link in it and
-- they agree on a number out loud. Without a voice it still works: a gap the
-- partner has cut lights up amber along the bottom.
--
-- The server plays it (shared/Cyber/IsolateDuo.luau). This only draws and asks.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.IsolatePuzzle)
local Rules = require(ReplicatedStorage.Shared.Cyber.IsolateDuo)

local W, H = 520, 270
local BAR_H = 28
local FIRST_X, LAST_X = 118, 388
local START_X, TARGET_X = 32, 474
local NODE = 30
local TARGET_W, TARGET_H = 84, 42
local CHIP_Y, CHIP = 239, 28
local THICK = 6
local CUT_GAP = 22
local REACH = 26 -- how near a press must be to a link
local KNOB = 34
local BREACH_SECONDS = 1.1
local LINE = Color3.fromRGB(52, 128, 160)
local WORM = Color3.fromRGB(120, 14, 12)
-- Where each row is, by half: the outer row, the inner row, the end of the
-- crossings, and the two ends of the network.
type Rows = { outer: number, inner: number, edge: number, ends: number }
local ROWS: { Rows } = {
	{ outer = 80, inner = 146, edge = 206, ends = 113 },
	{ outer = 206, inner = 140, edge = 80, ends = 173 },
}
local NAMES = { "TOP HALF", "BOTTOM HALF" }

type Link = {
	index: number,
	a: number,
	b: number,
	gap: number,
	ax: number,
	ay: number,
	bx: number,
	by: number,
	mx: number,
	my: number,
	halfA: Frame,
	halfB: Frame,
	mark: Frame,
	knob: TextButton,
	open: number, -- 0 joined, 1 cut wide open
	flash: number,
	flashColor: Color3,
}
type Node = { plate: Frame, stroke: UIStroke, flash: number }

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

-- Lays a bar from one point to another.
local function span(bar: Frame, x1: number, y1: number, x2: number, y2: number)
	local dx, dy = x2 - x1, y2 - y1
	local length = math.sqrt(dx * dx + dy * dy)
	bar.Visible = length > 0.5
	bar.Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2)
	bar.Size = UDim2.fromOffset(length, THICK)
	bar.Rotation = math.deg(math.atan2(dy, dx))
end

local function toSegment(px: number, py: number, link: Link): number
	local dx, dy = link.bx - link.ax, link.by - link.ay
	local along = math.clamp(((px - link.ax) * dx + (py - link.ay) * dy) / math.max(dx * dx + dy * dy, 1), 0, 1)
	local cx, cy = link.ax + dx * along, link.ay + dy * along
	return math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
end

local function start(area: Frame, side: number, api: Types.DuoApi): Types.DuoView
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local state: any = nil
	local net: Rules.Net? = nil
	local half = side -- the half on the screen. A lone player can turn it over
	local map: Frame? = nil
	local links: { Link } = {}
	local nodes: { [number]: Node } = {}
	local isCut: Puzzle.Set = {}
	local isTaken: Puzzle.Set = {}
	local cuts = 0
	local nextLink = 0
	local breach = 0
	local clock = 0
	local barFlash, barColor = 0, Kit.RED
	local isStopped = false

	local bar = Kit.frame(root, 0, 0, W, BAR_H, Kit.ROW)
	local barStroke = Kit.stroke(bar, Kit.CYAN, 0.5)
	local cutsText = Kit.text(bar, 10, 0, 150, BAR_H, 17, Kit.WHITE)
	local halfText = Kit.centered(bar, 160, 0, 200, BAR_H, 17, Kit.CYAN)
	local hopText = Kit.text(bar, W - 180, 0, 170, BAR_H, 17, Kit.AMBER)
	hopText.TextXAlignment = Enum.TextXAlignment.Right
	local hopLine = Kit.frame(root, 0, BAR_H, W, 3, Kit.AMBER)
	local help = Kit.centered(root, 0, BAR_H + 4, W, 22, 15, Kit.WHITE)
	-- Only for a player with nobody at the other console.
	local turn, turnStroke = Kit.button(root, 160, 0, 200, BAR_H, 15, function() end)
	turn.TextColor3 = Kit.AMBER
	turnStroke.Color = Kit.AMBER
	turn.Visible = false
	turn.ZIndex = 12
	Kit.fit(turn :: any)

	-- The numbered gaps, along the bottom.
	local chips: { { frame: Frame, stroke: UIStroke, label: TextLabel } } = {}

	local function columnX(col: number): number
		local cols = (net :: Rules.Net).cols
		if col == 0 then
			return START_X
		elseif col > cols then
			return TARGET_X
		end
		return FIRST_X + (LAST_X - FIRST_X) * (col - 1) / (cols - 1)
	end

	local function spot(index: number): (number, number)
		local node = (net :: Rules.Net).nodes[index]
		local rows = ROWS[half]
		return columnX(node.col), if node.half == 0 then rows.ends elseif node.row == 1 then rows.outer else rows.inner
	end

	local function flashBar(color: Color3)
		barFlash, barColor = 1, color
	end

	local function press(link: Link)
		if isStopped or not state or breach > 0 then
			return
		end
		if not isCut[link.index] and cuts >= (net :: Rules.Net).budget then
			link.flash, link.flashColor = 1, Kit.RED
			flashBar(Kit.RED)
			api.sound("Bad")
			api.shake()
			return
		end
		link.flash, link.flashColor = 0.8, Kit.WHITE
		api.sound("Tap")
		api.send("Link", link.index)
	end

	-- Everything that depends on which half is showing.
	local function build()
		if map then
			map:Destroy()
		end
		local made = net :: Rules.Net
		local layer = Kit.layer(root, W, H)
		map = layer
		table.clear(links)
		table.clear(nodes)
		local rows = ROWS[half]

		for col = 1, made.cols do
			-- Where each crossing leaves for the other half.
			local tab = Kit.frame(layer, columnX(col), rows.edge, 26, 8, Kit.DIM, 0.3)
			tab.AnchorPoint = Vector2.new(0.5, 0.5)
			round(tab, 4)
		end
		for index, link in made.links do
			if link.half ~= half and link.half ~= 0 then
				continue
			end
			local ax, ay, bx, by
			if link.half == 0 then
				-- A crossing: from the inner row to the edge of the screen.
				local mine = if made.nodes[link.a].half == half then link.a else link.b
				ax, ay = spot(mine)
				bx, by = ax, rows.edge
			else
				ax, ay = spot(link.a)
				bx, by = spot(link.b)
			end
			local length = math.max(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), 1)
			local ux, uy = (bx - ax) / length, (by - ay) / length
			-- The mark is in the middle of what shows between the two plates.
			local from = NODE / 2
			local to = length - (if link.b == made.target then TARGET_W / 2 elseif link.half == 0 then 0 else NODE / 2)
			local middle = (from + to) / 2
			local mx, my = ax + ux * middle, ay + uy * middle
			local function piece(): Frame
				local f = Kit.frame(layer, 0, 0, 1, THICK, LINE)
				f.AnchorPoint = Vector2.new(0.5, 0.5)
				f.ZIndex = 2
				return f
			end
			local knob = Instance.new("TextButton")
			knob.AnchorPoint = Vector2.new(0.5, 0.5)
			knob.Position = UDim2.fromOffset(mx, my)
			knob.Size = UDim2.fromOffset(KNOB, KNOB)
			knob.BackgroundTransparency = 1
			knob.BorderSizePixel = 0
			knob.AutoButtonColor = false
			knob.Text = ""
			knob.ZIndex = 4
			knob.Parent = layer
			local mark = Kit.frame(knob, KNOB / 2, KNOB / 2, 11, 11, LINE)
			mark.AnchorPoint = Vector2.new(0.5, 0.5)
			mark.Rotation = 45
			mark.ZIndex = 5
			local made_: Link = {
				index = index,
				a = link.a,
				b = link.b,
				gap = link.gap,
				ax = ax,
				ay = ay,
				bx = bx,
				by = by,
				mx = mx,
				my = my,
				halfA = piece(),
				halfB = piece(),
				mark = mark,
				knob = knob,
				open = if isCut[index] then 1 else 0,
				flash = 0,
				flashColor = Kit.WHITE,
			}
			table.insert(links, made_)
			knob.Activated:Connect(function(input: InputObject)
				local kind = input and input.UserInputType
				-- Mouse and touch go through the sheet on top.
				if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
					press(made_)
				end
			end)
		end
		for index, node in made.nodes do
			if node.half ~= half and node.half ~= 0 then
				continue
			end
			local x, y = spot(index)
			local isTarget = index == made.target
			local plate = Kit.frame(layer, x, y, if isTarget then TARGET_W else NODE, if isTarget then TARGET_H else NODE, Kit.ROW)
			plate.AnchorPoint = Vector2.new(0.5, 0.5)
			plate.ZIndex = 3
			round(plate, if isTarget then 5 else NODE // 2)
			nodes[index] = {
				plate = plate,
				stroke = Kit.stroke(plate, if isTarget then Kit.AMBER else Kit.CYAN, 0.4, 2),
				flash = 0,
			}
			if isTarget then
				local label = Kit.centered(plate, 2, 0, TARGET_W - 4, TARGET_H, 14, Kit.AMBER)
				label.ZIndex = 4
				label.Text = made.targetName
				Kit.fit(label)
			elseif index == made.start then
				local tag = Kit.centered(layer, x - 32, y + NODE / 2 + 2, 64, 18, 14, Kit.RED)
				tag.Text = "WORM"
				tag.ZIndex = 3
			end
		end
		if api.isGamepad then
			-- The thin gaps are what matters, so start near the middle.
			local best, bestAway = links[1], math.huge
			for _, link in links do
				local away = math.abs(link.mx - W / 2) + math.abs(link.my - H / 2) * 0.2
				if away < bestAway then
					best, bestAway = link, away
				end
			end
			GuiService.SelectedObject = best.knob
		end
	end

	local function buildChips()
		local made = net :: Rules.Net
		for gap = 1, made.cols + 1 do
			local from, to = columnX(gap - 1), columnX(gap)
			-- The target's box is wide, so its gap is nearer the last column.
			local x = if gap > made.cols then (from + to - TARGET_W / 2) / 2 + 6 else (from + to) / 2
			local frame = Kit.frame(root, x, CHIP_Y + CHIP / 2, CHIP, CHIP, Kit.INK)
			frame.AnchorPoint = Vector2.new(0.5, 0.5)
			round(frame, 6)
			local label = Kit.centered(frame, 0, 0, CHIP, CHIP, 19, Kit.WHITE)
			label.Text = tostring(gap)
			chips[gap] = { frame = frame, stroke = Kit.stroke(frame, Kit.DIM, 0.4, 2), label = label }
		end
	end

	-- Presses land on this clear sheet over everything, then go to the
	-- nearest link. The gamepad uses the marks underneath instead.
	local sheet = Instance.new("TextButton")
	sheet.Position = UDim2.fromOffset(0, BAR_H)
	sheet.Size = UDim2.fromOffset(W, H - BAR_H)
	sheet.BackgroundTransparency = 1
	sheet.BorderSizePixel = 0
	sheet.AutoButtonColor = false
	sheet.Selectable = false
	sheet.Text = ""
	sheet.ZIndex = 10
	sheet.Parent = root
	sheet.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		local scale = math.max(root.AbsoluteSize.X / W, 0.01)
		local x = (input.Position.X - root.AbsolutePosition.X) / scale
		local y = (input.Position.Y - root.AbsolutePosition.Y) / scale
		local best: Link? = nil
		local bestAway = REACH
		for _, link in links do
			local away = toSegment(x, y, link)
			if away < bestAway then
				best, bestAway = link, away
			end
		end
		if best then
			press(best)
		end
	end)

	local function turnOver()
		if turn.Visible and state then
			half = 3 - half
			api.sound("Tap")
			build()
		end
	end
	turn.Activated:Connect(turnOver)
	local keys = UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.ButtonY then
			turnOver()
		end
	end)

	local function paintLink(link: Link, dt: number)
		link.flash = math.max(0, link.flash - dt * 3)
		local cut = isCut[link.index] == true
		link.open += ((if cut then 1 else 0) - link.open) * (1 - math.exp(-22 * dt))
		local length = math.max(math.sqrt((link.bx - link.ax) ^ 2 + (link.by - link.ay) ^ 2), 1)
		local ux, uy = (link.bx - link.ax) / length, (link.by - link.ay) / length
		local space = CUT_GAP * link.open / 2
		span(link.halfA, link.ax, link.ay, link.mx - ux * space, link.my - uy * space)
		span(link.halfB, link.mx + ux * space, link.my + uy * space, link.bx, link.by)
		local color, clear = LINE, 0
		if cut then
			color, clear = Kit.DIM, 0.4
		elseif isTaken[link.a] and isTaken[link.b] then
			color = Kit.RED
		elseif link.index == nextLink and breach <= 0 then
			-- Where it goes next, blinking faster as it comes near.
			local isNear = state.hopAt - Workspace:GetServerTimeNow() < state.hopFor * 0.4
			color = LINE:Lerp(Kit.AMBER, 0.5 + 0.5 * math.sin(clock * (if isNear then 20 else 8)))
		end
		color = color:Lerp(link.flashColor, link.flash)
		for _, piece in { link.halfA, link.halfB } do
			piece.BackgroundColor3 = color
			piece.BackgroundTransparency = clear * (1 - link.flash)
		end
		link.mark.BackgroundColor3 = if cut then Kit.RED else color
		link.mark.BackgroundTransparency = if cut then 0.2 else 0
	end

	local function paint(dt: number)
		local made = net :: Rules.Net
		local left = state.hopAt - Workspace:GetServerTimeNow()
		local isAlone = not state.manned[3 - side]
		breach = math.max(0, breach - dt)
		for _, link in links do
			paintLink(link, dt)
		end
		for index, node in nodes do
			node.flash = math.max(0, node.flash - dt * 2.5)
			local isTarget = index == made.target
			local fill, edge, edgeClear = Kit.ROW, Kit.CYAN, 0.4
			if isTarget then
				fill, edge, edgeClear = Kit.INK, Kit.AMBER, 0.2
			end
			if isTaken[index] or (breach > 0 and isTarget) then
				fill = WORM:Lerp(Kit.RED, 0.5 + 0.5 * math.sin(clock * 9 + index))
				edge, edgeClear = Kit.AMBER, 0
			end
			node.plate.BackgroundColor3 = fill:Lerp(Kit.WHITE, node.flash * 0.6)
			node.stroke.Color = edge
			node.stroke.Transparency = edgeClear * (1 - node.flash)
		end
		-- Which gaps have a cut: mine, the partner's, or both.
		local mine, theirs = {}, {}
		for index in isCut do
			local link = made.links[index]
			if link.gap > 0 then
				(if link.half == half then mine else theirs)[link.gap] = true
			end
		end
		for gap, chip in chips do
			local isBoth = mine[gap] and theirs[gap]
			local color = if isBoth then Kit.GREEN elseif theirs[gap] then Kit.AMBER elseif mine[gap] then Kit.CYAN else Kit.INK
			local isLit = mine[gap] or theirs[gap]
			chip.frame.BackgroundColor3 = color
			chip.label.TextColor3 = if isLit then Kit.INK else Kit.WHITE
			chip.stroke.Color = if isLit then color else Kit.DIM
		end
		cutsText.Text = `CUTS LEFT  {made.budget - cuts}`
		cutsText.TextColor3 = if cuts >= made.budget then Kit.RED else Kit.WHITE
		-- The button says which half it is too, and lies on top of the name.
		halfText.Text = NAMES[half]
		halfText.Visible = not isAlone
		turn.Visible = isAlone
		turn.Text = `{NAMES[half]}: TURN OVER`
		if not isAlone and half ~= side then
			half = side
			build()
		end
		if breach > 0 then
			hopText.Text, hopText.TextColor3 = "IT GOT THROUGH", Kit.RED
			help.Text = "Starting over. Cut sooner, and in the same gap."
		else
			hopText.Text = `WORM MOVES IN {math.max(0, math.ceil(left))}`
			hopText.TextColor3 = if left < 2 then Kit.RED else Kit.AMBER
			help.Text = if isAlone then "Cut the same numbered gap in both halves." else "Agree on a number. Both cut the same gap."
			for gap in theirs do
				if not isAlone and not mine[gap] then
					help.Text = `Your partner cut gap {gap}.`
				end
			end
		end
		hopLine.Size = UDim2.fromOffset(W * math.clamp(left / state.hopFor, 0, 1), 3)
		hopLine.BackgroundColor3 = hopText.TextColor3
		barFlash = math.max(0, barFlash - dt * 3)
		barStroke.Color = Kit.CYAN:Lerp(barColor, barFlash)
		bar.BackgroundColor3 = Kit.ROW:Lerp(barColor, barFlash * 0.4)
	end

	local step = RunService.RenderStepped:Connect(function(delta: number)
		if state then
			local dt = math.min(delta, 0.1)
			clock += dt
			paint(dt)
		end
	end)

	return {
		draw = function(new: any)
			local old = state
			state = new
			if not old then
				net = Rules.generate(new.seed, new.level)
			end
			local before, had = isCut, isTaken
			isCut, isTaken, cuts = {}, {}, #new.cut
			for _, index in new.cut do
				isCut[index] = true
			end
			for _, index in new.infected do
				isTaken[index] = true
			end
			nextLink = Puzzle.nextHop((net :: Rules.Net).puzzle, isCut, isTaken) or 0
			if not old then
				build()
				buildChips()
				return
			end
			if new.breaches > old.breaches then
				breach = BREACH_SECONDS
				flashBar(Kit.RED)
				api.sound("Bad")
				api.shake()
				return
			end
			for index in isTaken do
				if not had[index] then
					if nodes[index] then
						nodes[index].flash = 1
					end
					api.sound("Tick")
				end
			end
			-- The partner's cuts are heard too.
			for index in isCut do
				if not before[index] and (net :: Rules.Net).links[index].half ~= half then
					api.sound("Unplug")
					flashBar(Kit.AMBER)
				end
			end
		end,
		stop = function()
			isStopped = true
			step:Disconnect()
			keys:Disconnect()
			local selected = GuiService.SelectedObject
			if selected and selected:IsDescendantOf(root) then
				GuiService.SelectedObject = nil
			end
		end,
	}
end

local IsolateTwo: Types.Duo = {
	start = start,
}

return IsolateTwo
