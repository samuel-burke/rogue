--!strict
-- The main screen's numbers, in one short row at the top: how long to hold on,
-- what is left of the base, the day, and how many systems EON holds once it
-- holds any. The rest is on the wall in the control room (Screens.luau). Each
-- step of an assault also closes in on the picture.
--
-- Everything else near the top keeps clear of the box through PhaseHud.follow
-- and PhaseHud.rect.
--
-- Up to three thin rows hang under the box: the alarms that are far off, and on
-- a hunting day (shared/HuntDay.luau) also the trace and what has just happened.
-- Whoever draws one asks for its place with PhaseHud.reserve and reads it with
-- PhaseHud.row. On a hunting day the clock is the daylight that is left.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.ScreenKit)
local RoundState = require(ReplicatedStorage.Shared.RoundState)
local Sounds = require(script.Parent.Sounds)

local COLORS = {
	Color3.fromRGB(90, 217, 255),
	Color3.fromRGB(255, 200, 80),
	Color3.fromRGB(255, 125, 45),
	Color3.fromRGB(255, 45, 32),
}
local CARDS = { "IT IS LOOKING", "IT IS IN", "IT IS TAKING OVER", "LAST CHANCE" }
local HEAT = Color3.fromRGB(255, 110, 20)
local LOSE_AT = math.min(Config.SystemsToLose, if Config.FiveSystems then 5 else 3)

-- Where things go in the box: x, y, width, height and letter size.
type Spot = { number }
type Look = {
	w: number,
	h: number,
	phase: Spot,
	clock: Spot,
	base: Spot,
	percent: Spot,
	bar: Spot,
	day: Spot,
	held: Spot,
}
local WIDE: Look = {
	w = 420, h = 50,
	phase = { 10, 4, 400, 3 },
	clock = { 12, 12, 96, 32, 31 },
	base = { 116, 11, 80, 20, 17 },
	percent = { 196, 9, 104, 24, 25 },
	bar = { 116, 36, 184, 8 },
	day = { 316, 10, 94, 18, 17 },
	held = { 316, 29, 94, 16, 14 },
}
-- A phone on its side, or a very narrow window.
local TIGHT: Look = {
	w = 330, h = 38,
	phase = { 8, 3, 314, 2 },
	clock = { 8, 9, 74, 24, 23 },
	base = { 88, 8, 60, 14, 13 },
	percent = { 150, 7, 84, 17, 18 },
	bar = { 88, 27, 146, 5 },
	day = { 246, 8, 78, 14, 14 },
	held = { 246, 22, 78, 13, 12 },
}
-- On a hunting day the words come before the clock, and nothing after the base.
local HUNT_WIDE: Look = {
	w = 420, h = 50,
	phase = { 10, 4, 400, 3 },
	clock = { 88, 12, 84, 32, 31 },
	base = { 190, 11, 80, 20, 17 },
	percent = { 300, 9, 108, 24, 25 },
	bar = { 190, 36, 218, 8 },
	day = { 12, 19, 74, 18, 17 },
	held = { 0, 0, 1, 1, 14 },
}
local HUNT_TIGHT: Look = {
	w = 330, h = 38,
	phase = { 8, 3, 314, 2 },
	clock = { 68, 9, 66, 24, 23 },
	base = { 148, 8, 60, 14, 13 },
	percent = { 238, 7, 84, 17, 18 },
	bar = { 148, 27, 174, 5 },
	day = { 8, 14, 58, 14, 13 },
	held = { 0, 0, 1, 1, 12 },
}
local TOP = 4 -- from the edge of the screen
local FREE_BELOW = 72 -- where the next thing hangs while the box is away
local CARD_BELOW = 72 -- the step card leaves room for a message above it
-- The tallest mini game panel at its largest (CrisisHud.luau).
local PANEL_TALL = 540
-- How far in from the edge the picture darkens, and how solid it gets.
local EDGE = { 0, 0.07, 0.1, 0.14 }
local EDGE_CLEAR = { 1, 0.8, 0.68, 0.55 }
local HIT_SECONDS = 0.8 -- into the phase sound
local TEAR_GAP = { 0, 11, 6, 3.2 } -- seconds between breaks in the picture

local player = Players.LocalPlayer
local PhaseHud = {}
local started = false
local below = FREE_BELOW
-- The rows under the box, top to bottom, and how tall each one is just now.
local ROWS = { "Trace", "Alarms", "Say" }
local ROW_GAP = 4
local rowTall: { [string]: number } = {}
local boxBelow = FREE_BELOW -- the first free line without the rows
local rowScale = 1
local areRowsUp = false
local followers: { (y: number) -> () } = {}
local barGui: ScreenGui? = nil
local barBox: Frame? = nil
local fullGui: ScreenGui? = nil

-- Calls back now, and whenever the first free line under the box moves, counted
-- from the top of the screen's safe area.
function PhaseHud.follow(put: (y: number) -> ())
	table.insert(followers, put)
	put(below)
end

-- Works out the first free line again, and tells everybody if it has moved.
local function tell(isForced: boolean?)
	local y = boxBelow
	if areRowsUp then
		for _, name in ROWS do
			local tall = rowTall[name] or 0
			if tall > 0 then
				y += math.ceil(tall * rowScale) + ROW_GAP
			end
		end
	end
	if y ~= below or isForced then
		below = y
		for _, put in followers do
			put(y)
		end
	end
end

-- Asks for a row of this height under the box, as drawn for a phone. 0 gives it
-- back.
function PhaseHud.reserve(name: string, height: number)
	if (rowTall[name] or 0) ~= height then
		rowTall[name] = height
		tell(true)
	end
end

-- Where that row starts, from the top of the screen's safe area, how much bigger
-- than on a phone it is drawn, and if there is room for the rows at all.
function PhaseHud.row(name: string): (number, number, boolean)
	local y = boxBelow
	for _, other in ROWS do
		if other == name then
			break
		end
		local tall = rowTall[other] or 0
		if tall > 0 then
			y += math.ceil(tall * rowScale) + ROW_GAP
		end
	end
	return y, rowScale, areRowsUp
end

-- The true corner of the screen, for turning an AbsolutePosition into a place on
-- the whole picture.
function PhaseHud.origin(): Vector2
	return if fullGui then fullGui.AbsolutePosition else Vector2.zero
end

-- Where the box is on the whole picture, with the rows under it, or nil while it
-- is away.
function PhaseHud.rect(): Rect?
	local box = barBox
	if not box or not barGui or not barGui.Enabled then
		return nil
	end
	local at = box.AbsolutePosition - PhaseHud.origin()
	return Rect.new(at, at + box.AbsoluteSize + Vector2.new(0, below - boxBelow))
end

-- True on a hunting day.
function PhaseHud.isHunt(round: Instance): boolean
	local hunt = round:GetAttribute("Hunt")
	return type(hunt) == "string" and hunt ~= ""
end

local function names(value: unknown): { [string]: boolean }
	local found: { [string]: boolean } = {}
	local ok, list = pcall(function()
		return HttpService:JSONDecode(value :: string)
	end)
	if ok and type(list) == "table" then
		for _, name in list do
			found[name] = true
		end
	end
	return found
end

local function lay(target: GuiObject, spot: Spot)
	target.Position = UDim2.fromOffset(spot[1], spot[2])
	target.Size = UDim2.fromOffset(spot[3], spot[4])
	if target:IsA("TextLabel") and spot[5] then
		local limit = target:FindFirstChildOfClass("UITextSizeConstraint")
		if limit then
			limit.MaxTextSize = spot[5]
		else
			target.TextSize = spot[5]
		end
	end
end

local function round_(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function layer(name: string, order: number, insets: Enum.ScreenInsets): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = insets
	gui.DisplayOrder = order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

function PhaseHud.start(round: Instance)
	if started then
		return
	end
	started = true

	local gui = layer("PhaseHud", 6, Enum.ScreenInsets.DeviceSafeInsets)
	local box = Kit.frame(gui, 0, 0, WIDE.w, WIDE.h, Kit.INK, 0.2)
	box.AnchorPoint = Vector2.new(0.5, 0)
	box.Position = UDim2.new(0.5, 0, 0, TOP)
	box.ClipsDescendants = true
	round_(box, 5)
	local scale = Instance.new("UIScale")
	scale.Parent = box
	barGui, barBox = gui, box

	local steps: { Frame } = {}
	for index in RoundState.Phases do
		steps[index] = Kit.frame(box, 0, 0, 1, 1, Kit.ROW)
	end
	local function label(size: number, color: Color3, isFit: boolean?): TextLabel
		local new = Kit.text(box, 0, 0, 1, 1, size, color)
		new.TextWrapped = false
		if isFit then
			Kit.fit(new)
		end
		return new
	end
	local clockLabel = label(31, Kit.WHITE)
	local baseLabel = label(19, Kit.WHITE)
	baseLabel.Text = "BASE"
	local percentLabel = label(33, Kit.GREEN)
	percentLabel.TextXAlignment = Enum.TextXAlignment.Right
	local baseBack = Kit.frame(box, 0, 0, 1, 1, Kit.ROW)
	round_(baseBack, 3)
	local baseFill = Kit.frame(baseBack, 0, 0, 0, 0, Kit.GREEN)
	baseFill.Size = UDim2.fromScale(1, 1)
	round_(baseFill, 3)
	local dayLabel = label(17, Kit.WHITE, true)
	local heldLabel = label(14, Kit.AMBER, true)

	local look = WIDE
	local held = 0
	-- The day sits in the middle of the row until EON holds something.
	local function layDay()
		local day = look.day
		if look == HUNT_WIDE or look == HUNT_TIGHT then
			lay(dayLabel, day)
			heldLabel.Visible = false
			return
		end
		lay(dayLabel, if held > 0 then day else { day[1], (look.h - day[4]) / 2 + 2, day[3], day[4], day[5] })
		lay(heldLabel, look.held)
		heldLabel.Visible = held > 0
	end

	local function arrange(new: Look)
		look = new
		local wide = (new.phase[3] - 9) / #steps
		for index, f in steps do
			lay(f, { new.phase[1] + (index - 1) * (wide + 3), new.phase[2], wide, new.phase[4] })
		end
		lay(clockLabel, new.clock)
		lay(baseLabel, new.base)
		lay(percentLabel, new.percent)
		lay(baseBack, new.bar)
		layDay()
	end
	arrange(WIDE)

	local function drawHeld()
		held = 0
		for _ in names(round:GetAttribute("Owned")) do
			held += 1
		end
		heldLabel.Text = `EON HAS {held}/{LOSE_AT}`
		heldLabel.TextColor3 = if held >= LOSE_AT - 1 then Kit.RED else Kit.AMBER
		layDay()
	end

	local function drawBase()
		local left = math.clamp((round:GetAttribute("Integrity") or 100) :: number, 0, 100)
		local color = if left > 50 then Kit.GREEN elseif left > 25 then Kit.AMBER else Kit.RED
		percentLabel.Text = `{left}%`
		percentLabel.TextColor3 = color
		baseFill.BackgroundColor3 = color
		TweenService:Create(baseFill, TweenInfo.new(0.3), { Size = UDim2.fromScale(left / 100, 1) }):Play()
	end

	local function drawDay()
		if PhaseHud.isHunt(round) then
			dayLabel.Text = "DARK IN"
			return
		end
		local day = (round:GetAttribute("Day") or 0) :: number
		dayLabel.Text = if day > 0 then `DAY {day}` else `HELD {round:GetAttribute("Wins") or 0}/{Config.WinsNeeded}`
	end

	-- The edges of the picture close in.
	local over = layer("PhaseEdges", -4, Enum.ScreenInsets.None)
	fullGui = over
	local edges: { Frame } = {}
	for index = 1, 4 do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundTransparency = 1
		f.BackgroundColor3 = COLORS[4]
		local fade = Instance.new("UIGradient")
		fade.Rotation = ({ 90, 270, 0, 180 })[index]
		fade.Transparency = NumberSequence.new(0, 1)
		fade.Parent = f
		f.Parent = over
		edges[index] = f
	end
	local tears: { Frame } = {}
	for index = 1, 5 do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.Visible = false
		f.Parent = over
		tears[index] = f
	end

	-- The card that announces a step.
	local cardGui = layer("PhaseCard", 45, Enum.ScreenInsets.DeviceSafeInsets)
	local card = Kit.frame(cardGui, 0, 0, 10, 104, Kit.INK, 0.2)
	card.AnchorPoint = Vector2.new(0.5, 0)
	PhaseHud.follow(function(y)
		card.Position = UDim2.new(0.5, 0, 0, y + CARD_BELOW) -- under a message (StoryScreens.luau)
	end)
	local cardLine = Kit.frame(card, 0, 0, 10, 3, COLORS[1])
	cardLine.Size = UDim2.new(1, 0, 0, 3)
	local cardTitle = Kit.text(card, 0, 8, 10, 58, 56, COLORS[1])
	cardTitle.Size = UDim2.new(1, 0, 0, 58)
	cardTitle.TextXAlignment = Enum.TextXAlignment.Center
	local cardNote = Kit.text(card, 0, 66, 10, 26, 21, Kit.WHITE)
	cardNote.Size = UDim2.new(1, 0, 0, 26)
	cardNote.TextXAlignment = Enum.TextXAlignment.Center

	-- Clear of the thumb buttons. Returns its full size.
	local function fitCard(): UDim2
		local camera = Workspace.CurrentCamera
		local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		local isSmall = view.Y < 500
		cardTitle.Position = UDim2.fromOffset(0, if isSmall then 5 else 8)
		cardTitle.Size = UDim2.new(1, 0, 0, if isSmall then 42 else 58)
		cardTitle.TextSize = if isSmall then 42 else 56
		cardNote.Position = UDim2.fromOffset(0, if isSmall then 46 else 68)
		cardNote.Size = UDim2.new(1, 0, 0, if isSmall then 20 else 26)
		cardNote.TextSize = if isSmall then 17 else 21
		return UDim2.fromOffset(math.clamp(view.X - 552, 300, 640), if isSmall then 72 else 104)
	end

	local shown = 0
	local cards = 0
	local function announce(phase: number)
		cards += 1
		local mine = cards
		local color = COLORS[phase]
		Sounds.play("Phase")
		-- The sound rises first. The card lands on its hit.
		task.delay(HIT_SECONDS, function()
			if mine ~= cards or round:GetAttribute("State") == "Result" or player:GetAttribute("InPanel") then
				return
			end
			cardTitle.Text = RoundState.Phases[phase]
			cardTitle.TextColor3 = color
			cardLine.BackgroundColor3 = color
			cardNote.Text = CARDS[phase]
			local full = fitCard()
			local flat = UDim2.fromOffset(full.X.Offset, 0)
			card.Size = flat
			card.ClipsDescendants = true
			cardGui.Enabled = true
			TweenService:Create(card, TweenInfo.new(0.12), { Size = full }):Play()
			task.wait(2)
			if mine ~= cards then
				return
			end
			TweenService:Create(card, TweenInfo.new(0.2), { Size = flat }):Play()
			task.wait(0.22)
			if mine == cards then
				cardGui.Enabled = false
			end
		end)
	end

	local function setEdges(phase: number)
		local reach = EDGE[phase] or 0
		local isHot = ((round:GetAttribute("Heat") or 0) :: number) > Workspace:GetServerTimeNow()
		if isHot then
			reach = math.max(reach, 0.16)
		end
		local info = TweenInfo.new(1.2)
		local sizes = {
			{ UDim2.fromScale(0, 0), UDim2.fromScale(1, reach) },
			{ UDim2.fromScale(0, 1 - reach), UDim2.fromScale(1, reach) },
			{ UDim2.fromScale(0, 0), UDim2.fromScale(reach * 0.7, 1) },
			{ UDim2.fromScale(1 - reach * 0.7, 0), UDim2.fromScale(reach * 0.7, 1) },
		}
		for index, f in edges do
			f.Position = sizes[index][1]
			f.Size = sizes[index][2]
			TweenService:Create(f, info, {
				BackgroundTransparency = if isHot then 0.45 else EDGE_CLEAR[phase] or 1,
				BackgroundColor3 = if isHot then HEAT else COLORS[math.max(phase, 3)] or COLORS[4],
			}):Play()
		end
	end

	-- The box steps aside for a scene and for the result. Over a mini game it
	-- stays if it fits above the panel.
	local function place(phase: number)
		local isFree = round:GetAttribute("State") ~= "Result" and not player:GetAttribute("InScene")
		local isUp = phase > 0 and isFree
		local camera = Workspace.CurrentCamera
		local tall = look.h
		local free = math.huge
		if camera then
			local view = camera.ViewportSize
			local room = gui.AbsoluteSize.X - 16
			local isTight = view.Y < 500 or room < WIDE.w
			local new = if PhaseHud.isHunt(round)
				then (if isTight then HUNT_TIGHT else HUNT_WIDE)
				else (if isTight then TIGHT else WIDE)
			if new ~= look then
				arrange(new)
			end
			-- Never smaller than drawn, or the letters get too small, unless the
			-- screen is narrower than the box. A big screen gets a bigger one.
			local size = math.clamp(math.min(view.Y / 900, view.X / 1100), 1, 1.2)
			size = math.max(0.5, math.min(size, room / new.w))
			scale.Scale = size
			tall = new.h
			if player:GetAttribute("InPanel") then
				free = (view.Y - math.min(PANEL_TALL, view.Y - 12)) / 2 - TOP - 4
				isUp = isUp and tall * size <= free
			end
		end
		box.Size = UDim2.fromOffset(look.w, tall)
		if player:GetAttribute("InPanel") then
			cardGui.Enabled = false
		end
		gui.Enabled = isUp
		-- The rows go with the box, and never down to an open mini game.
		local rows = 0
		for _, height in rowTall do
			rows += if height > 0 then math.ceil(height * scale.Scale) + ROW_GAP else 0
		end
		local y = if isUp then math.ceil(TOP + tall * scale.Scale + 6) else FREE_BELOW
		-- An alarm can come while there is no assault, and no box.
		local isAlone = isFree and phase == 0 and not player:GetAttribute("InPanel") and not PhaseHud.isHunt(round)
		local hasRows = isAlone or (isUp and y + rows <= free + TOP + 4)
		local isNew = y ~= boxBelow or hasRows ~= areRowsUp or rowScale ~= scale.Scale
		boxBelow, areRowsUp, rowScale = y, hasRows, scale.Scale
		tell(isNew)
	end

	local function draw()
		local phase = (round:GetAttribute("Phase") or 0) :: number
		place(phase)
		over.Enabled = phase > 0
		for index, step in steps do
			step.BackgroundColor3 = if index <= phase then COLORS[phase] else Kit.ROW
			step.BackgroundTransparency = if index < phase then 0.45 else 0
		end
		setEdges(math.max(phase, 1))
		-- The first step has the opening scene to itself (Cinema.luau).
		-- On a hunting day the news line says it (HuntHud.luau).
		if phase > shown and phase > 1 and not PhaseHud.isHunt(round) then
			announce(phase)
		end
		shown = phase
	end

	local tickAt, tearAt = 0, 0
	RunService.Heartbeat:Connect(function()
		if os.clock() < tickAt then
			return
		end
		tickAt = os.clock() + 0.1
		if shown > 0 or next(rowTall) ~= nil then
			place(shown)
		end
		if shown == 0 then
			return
		end
		local time = Workspace:GetServerTimeNow()
		local left = math.max(0, (round:GetAttribute("EndsAt") :: number) - time)
		local frozen = ((round:GetAttribute("StallUntil") or 0) :: number) - time
		clockLabel.Text = string.format("%d:%02d", left // 60, left % 60)
		clockLabel.TextColor3 = if frozen > 0 then Kit.CYAN else COLORS[shown]

		-- Now and then the picture breaks for a moment, more as it goes on.
		local gap = TEAR_GAP[shown] or 0
		if gap > 0 and not GuiService.ReducedMotionEnabled and os.clock() > tearAt then
			tearAt = os.clock() + gap * (0.6 + math.random() * 0.8)
			for _, f in tears do
				f.Visible = true
				f.Position = UDim2.fromScale(math.random() * 0.6 - 0.1, math.random())
				f.Size = UDim2.new(0.2 + math.random() * 0.6, 0, 0, math.random(2, 9))
				f.BackgroundColor3 = if math.random() < 0.5 then COLORS[shown] else Kit.BACK
				f.BackgroundTransparency = 0.35 + math.random() * 0.4
			end
			task.delay(0.13, function()
				for _, f in tears do
					f.Visible = false
				end
			end)
		end
	end)

	for _, name in { "Phase", "Heat" } do
		round:GetAttributeChangedSignal(name):Connect(draw)
	end
	round:GetAttributeChangedSignal("Owned"):Connect(drawHeld)
	round:GetAttributeChangedSignal("Integrity"):Connect(drawBase)
	round:GetAttributeChangedSignal("Wins"):Connect(drawDay)
	round:GetAttributeChangedSignal("Day"):Connect(drawDay)
	round:GetAttributeChangedSignal("Hunt"):Connect(function()
		drawDay()
		place(shown)
	end)
	drawHeld()
	drawBase()
	drawDay()
	round:GetAttributeChangedSignal("Heat"):Connect(function()
		task.delay(math.max(0, (round:GetAttribute("Heat") :: number) - Workspace:GetServerTimeNow()) + 0.1, draw)
	end)
	draw()
end

return PhaseHud
