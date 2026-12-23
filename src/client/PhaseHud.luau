--!strict
-- The main screen's numbers, in one box at the top: how long to hold on, what is
-- left of the base, the assaults won, who has each system, and how much of the
-- world EON has taken. Each step of an assault also closes in on the picture.
--
-- Everything else near the top keeps clear of the box through PhaseHud.follow
-- and PhaseHud.rect.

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
local SYSTEMS = {
	{ name = "POWER", color = Color3.fromRGB(255, 160, 45) },
	{ name = "WATER", color = Color3.fromRGB(40, 205, 205) },
	{ name = "SILOS", color = Color3.fromRGB(210, 216, 224) },
}
if Config.FiveSystems then
	table.insert(SYSTEMS, 3, { name = "FOOD", color = Color3.fromRGB(110, 235, 150) })
	table.insert(SYSTEMS, 4, { name = "AVIATION", color = Color3.fromRGB(190, 150, 255) })
end
local STAGES = { "NEWS", "MESSAGES", "LOCKS", "POWER", "MACHINES", "EVERYTHING" }
local LOSE_AT = math.min(Config.SystemsToLose, #SYSTEMS)
local DEAD = Color3.fromRGB(74, 78, 86)
local DEAD_TEXT = Color3.fromRGB(190, 195, 202)
local CHIP = Color3.fromRGB(22, 42, 56)

-- Where things go in the box: x, y, width, height and letter size. `row` is how
-- much of it still shows when a mini game leaves no room for the rest.
type Spot = { number }
type Look = {
	w: number,
	h: number,
	row: number,
	pad: number,
	gap: number,
	phase: Spot,
	hold: Spot,
	clock: Spot,
	base: Spot,
	percent: Spot,
	bar: Spot,
	won: Spot,
	next: Spot,
	systems: Spot,
	held: Spot,
	meterWord: Spot,
	meter: Spot, -- of the first step
	step: number, -- from one to the next
}
local WIDE: Look = {
	w = 600, h = 127, row = 58, pad = 12, gap = 4,
	phase = { 12, 4, 576, 4 },
	hold = { 12, 11, 100, 17, 14 },
	clock = { 12, 28, 100, 28, 31 },
	base = { 120, 17, 130, 26, 19 },
	percent = { 300, 10, 140, 34, 33 },
	bar = { 120, 45, 320, 10 },
	won = { 458, 10, 132, 26, 20 },
	next = { 458, 36, 132, 20, 15 },
	systems = { 12, 60, 576, 22, 15 },
	held = { 12, 84, 576, 20, 15 },
	meterWord = { 12, 106, 76, 16, 12 },
	meter = { 92, 106, 80, 16, 12 },
	step = 83.2,
}
-- A phone on its side, or a very narrow window. The meter has room for one name.
local TIGHT: Look = {
	w = 460, h = 80, row = 41, pad = 8, gap = 4,
	phase = { 8, 3, 444, 3 },
	hold = { 8, 8, 72, 14, 12 },
	clock = { 8, 21, 72, 18, 22 },
	base = { 86, 11, 100, 18, 14 },
	percent = { 230, 7, 100, 24, 25 },
	bar = { 86, 32, 244, 6 },
	won = { 344, 6, 110, 18, 15 },
	next = { 344, 23, 110, 17, 13 },
	systems = { 8, 42, 444, 17, 12 },
	held = { 8, 61, 262, 17, 13 },
	meterWord = { 364, 61, 90, 17, 12 },
	meter = { 276, 65, 12, 9, 12 },
	step = 14,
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

-- The true corner of the screen, for turning an AbsolutePosition into a place on
-- the whole picture.
function PhaseHud.origin(): Vector2
	return if fullGui then fullGui.AbsolutePosition else Vector2.zero
end

-- Where the box is on the whole picture, or nil while it is away.
function PhaseHud.rect(): Rect?
	local box = barBox
	if not box or not barGui or not barGui.Enabled then
		return nil
	end
	local at = box.AbsolutePosition - PhaseHud.origin()
	return Rect.new(at, at + box.AbsoluteSize)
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
	local holdLabel = label(14, Kit.WHITE)
	holdLabel.Text = "HOLD ON"
	local clockLabel = label(31, Kit.WHITE)
	local baseLabel = label(19, Kit.WHITE)
	baseLabel.Text = "THE BASE"
	local percentLabel = label(33, Kit.GREEN)
	percentLabel.TextXAlignment = Enum.TextXAlignment.Right
	local baseBack = Kit.frame(box, 0, 0, 1, 1, Kit.ROW)
	round_(baseBack, 3)
	local baseFill = Kit.frame(baseBack, 0, 0, 0, 0, Kit.GREEN)
	baseFill.Size = UDim2.fromScale(1, 1)
	round_(baseFill, 3)
	local wonLabel = label(20, Kit.WHITE, true)
	local nextLabel = label(15, Kit.WHITE, true)

	-- Everything under the first row, which goes when a mini game needs the room.
	local lower = Kit.frame(box, 0, 0, 0, 0, Kit.INK, 1)
	lower.Size = UDim2.fromScale(1, 1)

	-- The systems by name: in their own color while they are ours, solid red when
	-- EON has them, grey and struck out when dead, dim and cracked when weak.
	type Chip = { frame: Frame, label: TextLabel, strike: Frame, crack: Frame, color: Color3 }
	local chips: { [string]: Chip } = {}
	for _, system in SYSTEMS do
		local f = Kit.frame(lower, 0, 0, 1, 1, CHIP)
		round_(f, 3)
		local name = Kit.centered(f, 0, 0, 1, 1, 15, system.color)
		name.Position = UDim2.fromOffset(3, 0)
		name.Size = UDim2.new(1, -6, 1, 0)
		Kit.fit(name)
		local strike = Kit.frame(f, 0, 0, 0, 0, Kit.WHITE, 0.25)
		strike.AnchorPoint = Vector2.new(0.5, 0.5)
		strike.Position = UDim2.fromScale(0.5, 0.5)
		strike.Size = UDim2.new(1, -10, 0, 2)
		strike.ZIndex = 2
		strike.Visible = false
		-- A break from top to bottom, near the right end.
		local crack = Kit.frame(f, 0, 0, 0, 0, Kit.INK, 1)
		crack.AnchorPoint = Vector2.new(1, 0)
		crack.Position = UDim2.new(1, -4, 0, 0)
		crack.Size = UDim2.new(0, 8, 1, 0)
		crack.ZIndex = 2
		crack.Visible = false
		for index, turn in { 28, -34, 28 } do
			local piece = Kit.frame(crack, 0, 0, 0, 0, Kit.WHITE, 0.25)
			piece.AnchorPoint = Vector2.new(0.5, 0.5)
			piece.Position = UDim2.fromScale(0.5, (index - 0.5) / 3)
			piece.Size = UDim2.new(0, 2, 0.42, 0)
			piece.Rotation = turn
		end
		chips[system.name] = { frame = f, label = name, strike = strike, crack = crack, color = system.color }
	end
	local heldLabel = label(15, Kit.DIM, true)
	heldLabel.Parent = lower

	-- What EON has taken of the world, which it never gives back.
	local meterWord = label(12, Kit.DIM, true)
	meterWord.Parent = lower
	local meter: { { frame: Frame, label: TextLabel } } = {}
	for index, name in STAGES do
		local f = Kit.frame(lower, 0, 0, 1, 1, CHIP)
		round_(f, 2)
		local word = Kit.centered(f, 0, 0, 1, 1, 12, Kit.DIM)
		word.Size = UDim2.fromScale(1, 1)
		word.Text = name
		meter[index] = { frame = f, label = word }
	end

	local look = WIDE
	local function drawMeter()
		local stage = math.clamp((round:GetAttribute("TakeoverStage") or 0) :: number, 0, #STAGES)
		for index, step in meter do
			local isTaken = index <= stage
			step.frame.BackgroundColor3 = if isTaken then COLORS[4] else CHIP
			step.label.TextColor3 = if isTaken then Kit.WHITE else Kit.DIM
			step.label.Visible = look == WIDE
		end
		meterWord.Text = if look == WIDE or stage == 0 then "TAKEOVER" else STAGES[stage]
		meterWord.TextColor3 = if stage > 0 then COLORS[4] else Kit.DIM
	end

	local function arrange(new: Look)
		look = new
		local wide = (new.phase[3] - 9) / #steps
		for index, f in steps do
			lay(f, { new.phase[1] + (index - 1) * (wide + 3), new.phase[2], wide, new.phase[4] })
		end
		lay(holdLabel, new.hold)
		lay(clockLabel, new.clock)
		lay(baseLabel, new.base)
		lay(percentLabel, new.percent)
		lay(baseBack, new.bar)
		lay(wonLabel, new.won)
		lay(nextLabel, new.next)
		lay(heldLabel, new.held)
		-- Each is as wide as its name with EON's beside it.
		local all = 0
		for _, system in SYSTEMS do
			all += #system.name + 5.5
		end
		local room = new.systems[3] - new.gap * (#SYSTEMS - 1)
		local x = new.systems[1]
		for _, system in SYSTEMS do
			local w = math.floor(room * (#system.name + 5.5) / all)
			local chip = chips[system.name]
			lay(chip.frame, { x, new.systems[2], w, new.systems[4] })
			local limit = chip.label:FindFirstChildOfClass("UITextSizeConstraint")
			if limit then
				limit.MaxTextSize = new.systems[5]
			end
			x += w + new.gap
		end
		lay(meterWord, new.meterWord)
		for index, step in meter do
			lay(step.frame, { new.meter[1] + (index - 1) * new.step, new.meter[2], new.meter[3], new.meter[4] })
		end
		drawMeter()
	end
	arrange(WIDE)

	local function drawSystems()
		local owned = names(round:GetAttribute("Owned"))
		local dead = names(round:GetAttribute("Broken"))
		local weak = names(round:GetAttribute("Scarred"))
		local count = 0
		for name, chip in chips do
			local isHeld = owned[name] == true
			local isDead = not isHeld and dead[name] == true
			local isWeak = not isHeld and not isDead and weak[name] == true
			count += if isHeld then 1 else 0
			chip.label.Text = if isHeld then `{name} · EON` else name
			chip.label.TextColor3 = if isHeld
				then Kit.WHITE
				elseif isDead then DEAD_TEXT
				elseif isWeak then chip.color:Lerp(Kit.INK, 0.32)
				else chip.color
			chip.frame.BackgroundColor3 = if isHeld then Color3.fromRGB(205, 28, 20) elseif isDead then DEAD else CHIP
			chip.strike.Visible = isDead
			chip.crack.Visible = isWeak
		end
		heldLabel.Text = `EON HOLDS {count}. LOSE {LOSE_AT} AND IT IS OVER`
		heldLabel.TextColor3 = if count >= LOSE_AT - 1 then Kit.RED elseif count > 0 then Kit.AMBER else Kit.WHITE
	end

	local function drawBase()
		local left = math.clamp((round:GetAttribute("Integrity") or 100) :: number, 0, 100)
		local color = if left > 50 then Kit.GREEN elseif left > 25 then Kit.AMBER else Kit.RED
		percentLabel.Text = `{left}%`
		percentLabel.TextColor3 = color
		baseFill.BackgroundColor3 = color
		TweenService:Create(baseFill, TweenInfo.new(0.3), { Size = UDim2.fromScale(left / 100, 1) }):Play()
	end

	local function drawWon()
		local day = (round:GetAttribute("Day") or 0) :: number
		local won = `{round:GetAttribute("Wins") or 0}/{Config.WinsNeeded}`
		wonLabel.Text = if day > 0 then `DAY {day} · HELD {won}` else `HELD {won}`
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

	-- Between the alarm list and the thumb buttons. Returns its full size.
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
	-- keeps what fits above the panel: all of it, its first row, or nothing.
	local function place(phase: number)
		local isUp = phase > 0 and round:GetAttribute("State") ~= "Result" and not player:GetAttribute("InScene")
		local camera = Workspace.CurrentCamera
		local tall = look.h
		if camera then
			local view = camera.ViewportSize
			local room = gui.AbsoluteSize.X - 16
			local new = if view.Y < 500 or room < WIDE.w then TIGHT else WIDE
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
				local free = (view.Y - math.min(PANEL_TALL, view.Y - 12)) / 2 - TOP - 4
				if tall * size > free then
					tall = new.row
				end
				isUp = isUp and tall * size <= free
			end
		end
		box.Size = UDim2.fromOffset(look.w, tall)
		lower.Visible = tall == look.h
		if player:GetAttribute("InPanel") then
			cardGui.Enabled = false
		end
		gui.Enabled = isUp
		local y = if isUp then math.ceil(TOP + tall * scale.Scale + 6) else FREE_BELOW
		if y ~= below then
			below = y
			for _, put in followers do
				put(y)
			end
		end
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
		if phase > shown and phase > 1 then
			announce(phase)
		end
		shown = phase
	end

	local tickAt, tearAt = 0, 0
	RunService.Heartbeat:Connect(function()
		if shown == 0 or os.clock() < tickAt then
			return
		end
		tickAt = os.clock() + 0.1
		place(shown)
		local time = Workspace:GetServerTimeNow()
		local left = math.max(0, (round:GetAttribute("EndsAt") :: number) - time)
		local held = ((round:GetAttribute("StallUntil") or 0) :: number) - time
		clockLabel.Text = string.format("%d:%02d", left // 60, left % 60)
		clockLabel.TextColor3 = if held > 0 then Kit.CYAN else COLORS[shown]
		local target = round:GetAttribute("NextTarget")
		local isBlind = ((round:GetAttribute("Blind") or 0) :: number) > time
			or ((round:GetAttribute("Grounded") or 0) :: number) > time
		if held > 0 then
			nextLabel.Text = `HELD  {math.ceil(held)}`
			nextLabel.TextColor3 = Kit.CYAN
		elseif isBlind then
			nextLabel.Text = "NEXT  ???"
			nextLabel.TextColor3 = Kit.DIM
		elseif type(target) == "string" and target ~= "" then
			local later = round:GetAttribute("LaterTarget")
			nextLabel.Text = if type(later) == "string" and later ~= "" then `NEXT  {target}, {later}` else `NEXT  {target}`
			nextLabel.TextColor3 = Kit.WHITE
		else
			nextLabel.Text = ""
		end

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
	for _, name in { "Owned", "Broken", "Scarred" } do
		round:GetAttributeChangedSignal(name):Connect(drawSystems)
	end
	round:GetAttributeChangedSignal("Integrity"):Connect(drawBase)
	round:GetAttributeChangedSignal("Wins"):Connect(drawWon)
	round:GetAttributeChangedSignal("Day"):Connect(drawWon)
	round:GetAttributeChangedSignal("TakeoverStage"):Connect(drawMeter)
	drawSystems()
	drawBase()
	drawWon()
	round:GetAttributeChangedSignal("Heat"):Connect(function()
		task.delay(math.max(0, (round:GetAttribute("Heat") :: number) - Workspace:GetServerTimeNow()) + 0.1, draw)
	end)
	draw()
end

return PhaseHud
