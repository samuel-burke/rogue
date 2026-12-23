--!strict
-- How far EON has come, where nobody can miss it: four steps at the top of the
-- screen, the clock, the console it wants next, and which systems it holds.
-- Each step also closes in on the picture itself.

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
-- Five icons fit in the room of three when each is narrower.
local ICON_STEP = if #SYSTEMS > 3 then 20 else 34
local ICON_W = ICON_STEP - 6
-- How far in from the edge the picture darkens, and how solid it gets.
local EDGE = { 0, 0.07, 0.1, 0.14 }
local EDGE_CLEAR = { 1, 0.8, 0.68, 0.55 }
local HIT_SECONDS = 0.8 -- into the phase sound
local TEAR_GAP = { 0, 11, 6, 3.2 } -- seconds between breaks in the picture

local player = Players.LocalPlayer
local PhaseHud = {}
local started = false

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
	local box = Kit.frame(gui, 0, 0, 372, 52, Kit.INK, 0.25)
	box.AnchorPoint = Vector2.new(0.5, 0)
	box.Position = UDim2.new(0.5, 0, 0, 4)
	round_(box, 5)
	local scale = Instance.new("UIScale")
	scale.Parent = box
	local steps: { { frame: Frame, label: TextLabel } } = {}
	for index, name in RoundState.Phases do
		local f = Kit.frame(box, 6 + (index - 1) * 91, 6, 87, 18, Kit.ROW)
		round_(f, 3)
		local label = Kit.centered(f, 0, 0, 87, 18, 13, Kit.DIM)
		label.Text = name
		label.Visible = false -- only the step it is on has its name up
		steps[index] = { frame = f, label = label }
	end
	local clockLabel = Kit.text(box, 8, 26, 80, 24, 20, Kit.WHITE)
	local nextLabel = Kit.text(box, 90, 26, 176, 24, 15, Kit.WHITE)
	nextLabel.TextXAlignment = Enum.TextXAlignment.Center
	-- The systems: lit while they are ours, red and crossed when not.
	local icons: { [string]: { frame: Frame, cross: Frame, color: Color3 } } = {}
	for index, system in SYSTEMS do
		local f = Kit.frame(box, 266 + (index - 1) * ICON_STEP, 28, ICON_W, 18, system.color)
		round_(f, 3)
		Kit.centered(f, 0, 0, ICON_W, 18, 14, Kit.INK).Text = string.sub(system.name, 1, 1)
		local cross = Kit.frame(f, ICON_W / 2, 9, ICON_W + 4, 3, Kit.WHITE)
		cross.AnchorPoint = Vector2.new(0.5, 0.5)
		cross.Rotation = -28
		cross.Visible = false
		icons[system.name] = { frame = f, cross = cross, color = system.color }
	end

	-- The edges of the picture close in.
	local over = layer("PhaseEdges", -4, Enum.ScreenInsets.None)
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
	card.Position = UDim2.new(0.5, 0, 0, 146) -- under a message (StoryScreens.luau)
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
			if mine ~= cards or round:GetAttribute("State") == "Result" then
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

	-- The bar steps aside for a scene, for the result, and on a phone for a
	-- mini game, which has a clock of its own.
	local function isBarUp(phase: number): boolean
		local camera = Workspace.CurrentCamera
		local isSmall = camera ~= nil and camera.ViewportSize.Y < 500
		return phase > 0
			and round:GetAttribute("State") ~= "Result"
			and not player:GetAttribute("InScene")
			and not (isSmall and player:GetAttribute("InPanel"))
	end

	local function draw()
		local phase = (round:GetAttribute("Phase") or 0) :: number
		gui.Enabled = isBarUp(phase)
		over.Enabled = phase > 0
		for index, step in steps do
			local isOn = index <= phase
			step.frame.BackgroundColor3 = if isOn then COLORS[phase] else Kit.ROW
			step.frame.BackgroundTransparency = if index < phase then 0.55 else 0
			step.label.Visible = index == phase
			step.label.TextColor3 = Kit.INK
		end
		local ok, owned = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Owned") or "[]") :: string)
		end)
		local isRead, dead = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Broken") or "[]") :: string)
		end)
		for name, icon in icons do
			local isDead = isRead and table.find(dead, name) ~= nil
			local isLost = ok and table.find(owned, name) ~= nil
			icon.frame.BackgroundTransparency = 0
			icon.frame.BackgroundColor3 = if isLost then COLORS[4] elseif isDead then Color3.fromRGB(74, 78, 86) else icon.color
			icon.cross.Visible = isLost or isDead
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
		local camera = Workspace.CurrentCamera
		gui.Enabled = isBarUp(shown)
		-- Full size even on a phone, or the letters get too small. A big screen
		-- gets a bigger bar, a narrow one does not.
		if camera then
			local view = camera.ViewportSize
			scale.Scale = math.clamp(math.min(view.Y / 900, view.X / 1100), 1, 1.2)
		end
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
			nextLabel.Text = `NEXT  {target}`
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

	for _, name in { "Phase", "Owned", "Broken", "Heat" } do
		round:GetAttributeChangedSignal(name):Connect(draw)
	end
	round:GetAttributeChangedSignal("Heat"):Connect(function()
		task.delay(math.max(0, (round:GetAttribute("Heat") :: number) - Workspace:GetServerTimeNow()) + 0.1, draw)
	end)
	draw()
end

return PhaseHud
