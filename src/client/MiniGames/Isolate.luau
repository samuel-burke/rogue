--!strict
-- WORM. A worm is loose on a small network and heads for one critical node.
-- Tap links to cut them until it has no way through. It hops every few
-- seconds, and cutting a link it has already crossed does not help. There are
-- only so many cuts: tap a cut link to mend it and use the cut somewhere else.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local IsolatePuzzle = require(ReplicatedStorage.Shared.Cyber.IsolatePuzzle)

type Link = {
	a: number,
	b: number,
	ax: number,
	ay: number,
	bx: number,
	by: number,
	mx: number, -- middle of the part of the link that shows between plates
	my: number,
	halfA: Frame,
	halfB: Frame,
	knob: TextButton,
	mark: Frame,
	open: number, -- 0 joined, 1 cut wide open
	refused: number, -- seconds a refused cut still shows
	flash: number,
	flashColor: Color3,
}

type Node = {
	plate: Frame,
	stroke: UIStroke,
	x: number,
	y: number,
	flash: number,
}

local W, H = 520, 270
local MAP_X, MAP_W = 48, 412
local MAP_Y, MAP_H = 54, 194
local NODE = 30
local TARGET_W, TARGET_H = 84, 40
local THICK = 5
local CUT_GAP = 20
local KNOB, KNOB_TOUCH = 28, 36
local REACH, REACH_TOUCH = 18, 26 -- how near a press must be to a link
local GAMEPAD_SLOWER = 1.5
local BREACH_SECONDS = 1
local LINE = Color3.fromRGB(52, 128, 160)
local WORM = Color3.fromRGB(120, 14, 12)

-- A hunting day: a small network with its cut marks far apart, so a thumb takes
-- the right one. Some links are steel and cannot be cut, those by the worm
-- first, so the way to stop it has to be looked for. One worm comes after
-- another. Each level adds one thing: steel, a bigger network, no cut to spare,
-- then a third worm.
type Short = { worms: number, steel: number, shape: IsolatePuzzle.Shape }
local SMALL, BIG, GAP = { 2, 2 }, { 2, 2, 2 }, 0.36
local SHORT: { Short } = {
	{ worms = 2, steel = 0, shape = { columns = SMALL, gap = GAP, slack = 1, hop = 4.5 } },
	{ worms = 2, steel = 2, shape = { columns = SMALL, gap = GAP, slack = 1, hop = 4.2 } },
	{ worms = 2, steel = 2, shape = { columns = BIG, gap = GAP, slack = 1, hop = 4 } },
	{ worms = 2, steel = 4, shape = { columns = BIG, gap = GAP, slack = 0, hop = 3.6 } },
	{ worms = 3, steel = 3, shape = { columns = BIG, gap = GAP, slack = 0, hop = 3 } },
}
local PRESS = 62 -- how near a thumb must come to a cut mark
local HINT_AFTER = 4 -- level 1 shows where to cut
local MARK, MARK_SHORT = 10, 20
local STEEL = Color3.fromRGB(150, 158, 168)

local function round(target: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = target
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
	return math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy))
end

-- The fewest links that stop the worm where it is now, leaving the steel ones.
-- Nil when more than three are needed, or steel is in the way.
local function answer(puzzle: IsolatePuzzle.Puzzle, steel: IsolatePuzzle.Set, infected: IsolatePuzzle.Set): { number }?
	local soft: { number } = {}
	for index in puzzle.edges do
		if not steel[index] then
			table.insert(soft, index)
		end
	end
	local function try(from: number, left: number, cut: IsolatePuzzle.Set): { number }?
		if left == 0 then
			if not IsolatePuzzle.isolated(puzzle, cut, infected) then
				return nil
			end
			local found: { number } = {}
			for index in cut do
				table.insert(found, index)
			end
			return found
		end
		for at = from, #soft - left + 1 do
			cut[soft[at]] = true
			local found = try(at + 1, left - 1, cut)
			if found then
				return found
			end
			cut[soft[at]] = nil
		end
		return nil
	end
	for many = 1, 3 do
		local found = try(1, many, {})
		if found then
			return found
		end
	end
	return nil
end

-- Makes this many links steel, those at the worm first, and always leaves a way
-- to stop it with the cuts there are.
local function forge(puzzle: IsolatePuzzle.Puzzle, many: number, seed: number): IsolatePuzzle.Set
	local steel: IsolatePuzzle.Set = {}
	local order: { number } = {}
	for index in puzzle.edges do
		order[index] = index
	end
	Random.new(seed):Shuffle(order)
	local function byWorm(index: number): boolean
		local edge = puzzle.edges[index]
		return edge.a == puzzle.start or edge.b == puzzle.start
	end
	local left = many
	for _, isFirst in { true, false } do
		for _, index in order do
			if left > 0 and byWorm(index) == isFirst then
				steel[index] = true
				local found = answer(puzzle, steel, { [puzzle.start] = true })
				if found and #found <= puzzle.minCut then
					left -= 1
				else
					steel[index] = nil
				end
			end
		end
	end
	return steel
end

local function play(area: Frame, level: number, seed: number, api: Types.Api, round_: number, rounds: number): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local tier = math.clamp(math.floor(level), 1, 5)
	local short = if api.isShort then SHORT[tier] else nil
	local puzzle = IsolatePuzzle.generate(tier, seed, if short then short.shape else nil)
	local steel: IsolatePuzzle.Set = if short then forge(puzzle, short.steel, seed) else {}
	local budget = puzzle.budget
	local markSize = if short then MARK_SHORT else MARK
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false

	local hopEvery = puzzle.hop
	-- Moving a highlight from link to link takes longer than pointing.
	if api.isGamepad then
		hopEvery *= GAMEPAD_SLOWER
	end
	local knobSize = if api.isTouch then KNOB_TOUCH else KNOB
	local reach = if api.isTouch then REACH_TOUCH else REACH

	local track = Kit.frame(root, 8, 6, W - 16, 26, Kit.ROW)
	local trackStroke = Kit.stroke(track, Kit.CYAN, 0.5)
	local cutsText = Kit.text(track, 10, 0, if short then 240 else 200, 26, 15, Kit.WHITE)
	local hopText = Kit.text(track, W - 16 - 250, 0, 240, 26, 15, Kit.AMBER)
	hopText.TextXAlignment = Enum.TextXAlignment.Right

	local function at(index: number): (number, number)
		local node = puzzle.nodes[index]
		return MAP_X + node.x * MAP_W, MAP_Y + node.y * MAP_H
	end

	-- How far a link runs under a node's plate before it shows.
	local function under(index: number, ux: number, uy: number): number
		if index ~= puzzle.target then
			return NODE / 2
		end
		local hw, hh = TARGET_W / 2, TARGET_H / 2
		return math.min(if ux ~= 0 then hw / math.abs(ux) else math.huge, if uy ~= 0 then hh / math.abs(uy) else math.huge)
	end

	local links: { Link } = {}
	for index, edge in puzzle.edges do
		local ax, ay = at(edge.a)
		local bx, by = at(edge.b)
		-- The cut mark sits in the middle of the visible part, clear of the
		-- wide target box.
		local length = math.max(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), 1)
		local ux, uy = (bx - ax) / length, (by - ay) / length
		local fromA, fromB = under(edge.a, ux, uy), length - under(edge.b, ux, uy)
		local along = if fromB > fromA then (fromA + fromB) / 2 else length / 2
		if edge.at then
			along = length * edge.at
		end
		local mx, my = ax + ux * along, ay + uy * along
		local function half(): Frame
			local bar = Kit.frame(root, 0, 0, 1, THICK, LINE)
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.ZIndex = 2
			return bar
		end
		local knob = Instance.new("TextButton")
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.Position = UDim2.fromOffset(mx, my)
		knob.Size = UDim2.fromOffset(knobSize, knobSize)
		knob.BackgroundTransparency = 1
		knob.BorderSizePixel = 0
		knob.AutoButtonColor = false
		knob.Text = ""
		knob.ZIndex = 4
		knob.Parent = root
		-- A small diamond marks where the link can be cut.
		local mark = Kit.frame(knob, knobSize / 2, knobSize / 2, markSize, markSize, LINE)
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Rotation = 45
		mark.ZIndex = 5
		links[index] = {
			a = edge.a,
			b = edge.b,
			ax = ax,
			ay = ay,
			bx = bx,
			by = by,
			mx = mx,
			my = my,
			halfA = half(),
			halfB = half(),
			knob = knob,
			mark = mark,
			open = 0,
			refused = 0,
			flash = 0,
			flashColor = Kit.WHITE,
		}
	end

	local nodes: { Node } = {}
	local targetText: TextLabel? = nil
	for index in puzzle.nodes do
		local x, y = at(index)
		local isTarget = index == puzzle.target
		local w = if isTarget then TARGET_W else NODE
		local h = if isTarget then TARGET_H else NODE
		local plate = Kit.frame(root, x, y, w, h, Kit.ROW)
		plate.AnchorPoint = Vector2.new(0.5, 0.5)
		plate.ZIndex = 3
		round(plate, if isTarget then 5 else NODE // 2)
		local stroke = Kit.stroke(plate, if isTarget then Kit.AMBER else Kit.CYAN, 0.4, if isTarget then 2 else 1)
		if isTarget then
			plate.BackgroundColor3 = Kit.INK
			local label = Kit.centered(plate, 2, 0, w - 4, h, 13, Kit.AMBER)
			label.ZIndex = 4
			label.Text = puzzle.targetName
			Kit.fit(label)
			targetText = label
		end
		if index == puzzle.start then
			local tag = Kit.centered(root, x - 30, y + NODE / 2 + 1, 60, 16, 12, Kit.RED)
			tag.Text = "WORM"
			tag.ZIndex = 3
		end
		nodes[index] = { plate = plate, stroke = stroke, x = x, y = y, flash = 0 }
	end

	-- Presses land on this clear sheet over everything, then go to the
	-- nearest link. The gamepad uses the cut marks underneath instead.
	local sheet = Instance.new("TextButton")
	sheet.Size = UDim2.fromOffset(W, H)
	sheet.BackgroundTransparency = 1
	sheet.BorderSizePixel = 0
	sheet.AutoButtonColor = false
	sheet.Selectable = false
	sheet.Text = ""
	sheet.ZIndex = 10
	sheet.Parent = root

	local cut: IsolatePuzzle.Set = {}
	local cuts = 0
	local infected: IsolatePuzzle.Set = { [puzzle.start] = true }
	local nextLink: number? = nil
	local hopIn = hopEvery * IsolatePuzzle.FIRST_HOP
	local breach = 0
	local barFlash = 0
	local barColor = Kit.CYAN
	local safe: IsolatePuzzle.Set = {}
	local clock = 0

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	local function refresh()
		nextLink = IsolatePuzzle.nextHop(puzzle, cut, infected)
	end

	local function drawBar()
		cutsText.Text = if rounds > 1 then `WORM {round_} / {rounds}    CUTS {cuts} / {budget}` else `CUTS  {cuts} / {budget}`
		if won then
			hopText.Text = "CONTAINED"
			hopText.TextColor3 = Kit.GREEN
		elseif breach > 0 then
			hopText.Text = "BREACH. STARTING OVER"
			hopText.TextColor3 = Kit.RED
		else
			hopText.Text = `WORM HOPS IN {math.max(1, math.ceil(hopIn))}`
			hopText.TextColor3 = Kit.AMBER
		end
	end

	local function toArea(position: Vector3): (number, number)
		local scale = math.max(root.AbsoluteSize.X / W, 0.01)
		local corner = root.AbsolutePosition
		return (position.X - corner.X) / scale, (position.Y - corner.Y) / scale
	end

	local function toggle(index: number)
		if stopped or won or breach > 0 then
			return
		end
		local link = links[index]
		if cut[index] then
			cut[index] = nil
			cuts -= 1
			link.flash = 0.6
			link.flashColor = Kit.CYAN
			refresh()
			drawBar()
			sound("Tap")
			return
		end
		if steel[index] then
			-- It does not give. That costs nothing: the look of it is new.
			link.flash = 1
			link.flashColor = Kit.WHITE
			sound("Bad")
			return
		end
		if cuts >= budget then
			-- Out of cuts: it opens for a moment and snaps back.
			link.refused = 0.3
			link.flash = 1
			link.flashColor = Kit.RED
			barFlash = 1
			barColor = Kit.RED
			sound("Bad")
			if not stopped then
				api.slip()
			end
			return
		end
		cut[index] = true
		cuts += 1
		link.flash = 0.8
		link.flashColor = Kit.WHITE
		refresh()
		if IsolatePuzzle.isolated(puzzle, cut, infected) then
			won = true
			safe = IsolatePuzzle.reach(puzzle, cut, puzzle.target)
			for node in safe do
				nodes[node].flash = 1
			end
			barFlash = 1
			barColor = Kit.GREEN
		end
		drawBar()
		sound(if won then "Good" else "Tap")
		if won and not stopped then
			api.win()
		end
	end

	local function reset()
		table.clear(cut)
		cuts = 0
		table.clear(infected)
		infected[puzzle.start] = true
		hopIn = hopEvery * IsolatePuzzle.FIRST_HOP
		budget = puzzle.budget
		for _, node in nodes do
			node.flash = 0.6
		end
		refresh()
		drawBar()
	end

	local hinted: IsolatePuzzle.Set = {}
	local function hint()
		table.clear(hinted)
		for _, index in answer(puzzle, steel, infected) or {} do
			hinted[index] = true
		end
	end

	local function hop()
		local node = IsolatePuzzle.spread(puzzle, cut, infected)
		hopIn = hopEvery
		if node == nil then
			return
		end
		nodes[node].flash = 1
		refresh()
		if node == puzzle.target then
			breach = if short then BREACH_SECONDS / 2 else BREACH_SECONDS
			barFlash = 1
			barColor = Kit.RED
			sound("Bad")
			if not stopped then
				api.slip()
			end
		else
			sound("Tick")
			if short then
				-- Past the place it could be stopped. There is always another: a
				-- cut more, and if it takes that, the steel gives.
				local found = answer(puzzle, steel, infected)
				if not found then
					steel = {}
					found = answer(puzzle, steel, infected)
				end
				budget = math.max(budget, if found then #found else budget)
				if next(hinted) then
					hint()
				end
			end
		end
	end

	table.insert(connections, sheet.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		local x, y = toArea(input.Position)
		local best, bestGap = 0, if short then PRESS else reach
		for index, link in links do
			local gap = if short then math.sqrt((x - link.mx) ^ 2 + (y - link.my) ^ 2) else toSegment(x, y, link)
			if gap < bestGap then
				best, bestGap = index, gap
			end
		end
		if best > 0 then
			toggle(best)
		end
	end))
	for index, link in links do
		table.insert(connections, link.knob.Activated:Connect(function(input: InputObject)
			local kind = input.UserInputType
			-- Mouse and touch go through the sheet on top.
			if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
				toggle(index)
			end
		end))
	end

	local function paintLink(index: number, link: Link, dt: number)
		link.flash = math.max(0, link.flash - dt * 3)
		link.refused = math.max(0, link.refused - dt)
		local isCut = cut[index] == true
		local wantOpen = if isCut or link.refused > 0 then 1 else 0
		link.open += (wantOpen - link.open) * (1 - math.exp(-22 * dt))

		local dx, dy = link.bx - link.ax, link.by - link.ay
		local length = math.max(math.sqrt(dx * dx + dy * dy), 1)
		local ux, uy = dx / length, dy / length
		local mx, my = link.mx, link.my
		local gap = CUT_GAP * link.open / 2
		span(link.halfA, link.ax, link.ay, mx - ux * gap, my - uy * gap)
		span(link.halfB, mx + ux * gap, my + uy * gap, link.bx, link.by)

		local color, clear = LINE, 0
		local crossed = infected[link.a] and infected[link.b]
		if won and safe[link.a] and safe[link.b] then
			color = Kit.GREEN
		elseif isCut then
			color, clear = Kit.DIM, 0.45
		elseif crossed then
			color = Kit.RED
		elseif index == nextLink and not won and breach <= 0 then
			-- The next link blinks faster as the hop comes near.
			local rate = if hopIn < hopEvery * 0.4 then 22 else 8
			color = LINE:Lerp(Kit.AMBER, 0.5 + 0.5 * math.sin(clock * rate))
		end
		if steel[index] and not crossed then
			color = if color == LINE then STEEL else color
		end
		color = color:Lerp(link.flashColor, link.flash)
		link.halfA.BackgroundColor3 = color
		link.halfB.BackgroundColor3 = color
		link.halfA.BackgroundTransparency = clear * (1 - link.flash)
		link.halfB.BackgroundTransparency = clear * (1 - link.flash)
		link.mark.BackgroundColor3 = if isCut then Kit.RED:Lerp(Kit.DIM, 0.4) else color
		link.mark.BackgroundTransparency = if isCut then 0.3 else 0
		link.mark.Size = UDim2.fromOffset(if isCut then markSize - 3 else markSize, if isCut then markSize - 3 else markSize)
		if short then
			-- Steel has a bar across it and no mark to cut.
			link.mark.Rotation = if steel[index] then link.halfA.Rotation else 45
			link.mark.Size = if steel[index] then UDim2.fromOffset(8, 18) else link.mark.Size
			if hinted[index] and not isCut and not won then
				link.mark.BackgroundColor3 = color:Lerp(Kit.WHITE, 0.5 + 0.5 * math.sin(clock * 9))
			end
		end
	end

	local function paint(dt: number)
		for index, link in links do
			paintLink(index, link, dt)
		end
		for index, node in nodes do
			node.flash = math.max(0, node.flash - dt * 2.5)
			local isTarget = index == puzzle.target
			local fill = if isTarget then Kit.INK else Kit.ROW
			local edge = if isTarget then Kit.AMBER else Kit.CYAN
			local edgeClear = 0.4
			if won and safe[index] then
				edge, edgeClear = Kit.GREEN, 0
			elseif infected[index] then
				local pulse = 0.5 + 0.5 * math.sin(clock * 9 + index)
				fill = WORM:Lerp(Kit.RED, pulse)
				edge, edgeClear = Kit.AMBER, 0
			elseif isTarget then
				edgeClear = 0.3 + 0.3 * math.sin(clock * 5)
			end
			local flashColor = if won then Kit.GREEN elseif infected[index] then Kit.WHITE else Kit.CYAN
			node.plate.BackgroundColor3 = fill:Lerp(flashColor, node.flash * 0.6)
			node.stroke.Color = edge
			node.stroke.Transparency = edgeClear * (1 - node.flash)
		end
		local label = targetText
		if label then
			label.TextColor3 = if won then Kit.GREEN elseif infected[puzzle.target] then Kit.WHITE else Kit.AMBER
		end
		barFlash = math.max(0, barFlash - dt * 3)
		trackStroke.Color = Kit.CYAN:Lerp(barColor, barFlash)
		track.BackgroundColor3 = Kit.ROW:Lerp(barColor, barFlash * 0.3)
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		local before = clock
		clock += dt
		if short and tier == 1 and before < HINT_AFTER and clock >= HINT_AFTER then
			hint()
		end
		if not won then
			if breach > 0 then
				breach -= dt
				if breach <= 0 then
					reset()
				end
			else
				hopIn -= dt
				if hopIn <= 0 then
					hop()
				end
			end
			drawBar()
		end
		paint(dt)
	end))

	refresh()
	drawBar()
	paint(0)
	if api.isGamepad then
		-- Start on the cut mark nearest the middle of the map.
		local best, bestGap = links[1], math.huge
		for _, link in links do
			local gap = math.abs(link.mx - W / 2)
			if gap < bestGap then
				best, bestGap = link, gap
			end
		end
		GuiService.SelectedObject = best.knob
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
			for _, link in links do
				link.flash = 0
			end
			for _, node in nodes do
				node.flash = 0
			end
			paint(1)
		end
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	if api.isShort then
		return Types.inRounds(play, SHORT[math.clamp(math.floor(level), 1, 5)].worms, area, level, seed, api)
	end
	return play(area, level, seed, api, 1, 1)
end

local Isolate: Types.Game = {
	goal = "Cut links until the worm cannot reach the amber node",
	start = start,
}

return Isolate
