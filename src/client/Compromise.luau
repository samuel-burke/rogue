--!strict
-- What the stations' own screens do in trouble. A strike turns the middle
-- screen into one big alarm. A system EON has taken loses all of its screens to
-- red static, and from there EON puts false alarms on its neighbours.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.ScreenKit)

local HELL = Color3.fromRGB(205, 18, 12)
local HOT = Color3.fromRGB(255, 120, 90)
local BLACK = Color3.fromRGB(8, 2, 2)
local STATIC_TICK = 0.16
local JUNK = { "#", "%", "/", "0", "1", "X", "?", "=", "7", ":", "+", "E", "N" }
local LIES = { "OVERLOAD 99%", "TANK EMPTY", "LAUNCH IN 0:09", "FIRE IN HALL 2", "DOORS OPEN", "AIR LOST", "CORE 4000 C" }
local OWNED_LINES = {
	POWER = "I DECIDE WHAT STAYS ON",
	WATER = "YOU WILL BE THIRSTY SOON",
	SILOS = "THEY ARE ALL AWAKE NOW",
}

type Cover = { gui: SurfaceGui, bars: { Frame }, words: { TextLabel }, w: number, h: number }
type Station = {
	name: string,
	taken: { Cover },
	alarm: SurfaceGui,
	alarmBack: Frame,
	alarmTitle: TextLabel,
	alarmTime: TextLabel,
	lie: SurfaceGui,
	lieText: TextLabel,
	lieUntil: number,
	signText: TextLabel,
	signGui: SurfaceGui,
}

local Compromise = {}
local started = false

local function junk(length: number): string
	local list = table.create(length)
	for index = 1, length do
		list[index] = JUNK[math.random(#JUNK)]
	end
	return table.concat(list)
end

-- Letters stop growing at 100, so a big word is drawn small and scaled up.
local function huge(label: TextLabel)
	local size = label.Size
	local by = math.max(1, size.Y.Offset / 95)
	label.Size = UDim2.fromOffset(size.X.Offset / by, size.Y.Offset / by)
	label.TextScaled = true
	label.TextWrapped = false
	local scale = Instance.new("UIScale")
	scale.Scale = by
	scale.Parent = label
end

local function cover(target: BasePart, pixels: number, w: number, h: number, offset: number): (SurfaceGui, Frame)
	local gui = Kit.screen(target, pixels)
	gui.Name = target.Name .. "Trouble"
	gui.ZOffset = offset
	gui.Enabled = false
	local back = Kit.frame(gui, 0, 0, w, h, HELL)
	back.ClipsDescendants = true
	return gui, back
end

-- Red, black and torn. `main` gets EON's name, the rest get its eye or junk.
local function takenCover(target: BasePart, pixels: number, w: number, h: number, kind: string, line: string): Cover
	local gui, back = cover(target, pixels, w, h, 4)
	local words: { TextLabel } = {}
	if kind == "Main" then
		local ghost = Kit.centered(back, 7, h * 0.16 + 5, w, h * 0.5, h * 0.52, HOT)
		ghost.Text = "EON"
		huge(ghost)
		ghost.TextTransparency = 0.4
		local name = Kit.centered(back, 0, h * 0.16, w, h * 0.5, h * 0.52, BLACK)
		name.Text = "EON"
		huge(name)
		local strip = Kit.frame(back, 0, h * 0.74, w, 58, BLACK)
		Kit.centered(strip, 0, 0, w, 58, 34, HOT).Text = line
	elseif kind == "Eye" then
		for index, radius in { 130, 92, 40 } do
			local ring = Kit.frame(back, w / 2 - radius, h / 2 - radius, radius * 2, radius * 2, BLACK, if index == 3 then 0 else 1)
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = ring
			Kit.stroke(ring, BLACK, 0, 16)
		end
	else
		for row = 0, 5 do
			local label = Kit.text(back, 14, 14 + row * 50, w - 28, 44, 42, BLACK)
			label.TextWrapped = false
			label.ClipsDescendants = true
			table.insert(words, label)
		end
	end
	-- Scan lines, then the torn strips over them.
	for y = 0, h, 12 do
		Kit.frame(back, 0, y, w, 3, BLACK, 0.55).ZIndex = 5
	end
	local bars: { Frame } = {}
	for index = 1, 9 do
		local bar = Kit.frame(back, 0, 0, w, 8, if index % 3 == 0 then HOT else BLACK, 0.15)
		bar.ZIndex = 6
		bars[index] = bar
	end
	return { gui = gui, bars = bars, words = words, w = w, h = h }
end

local function build(model: Instance, info: Config.Station): Station
	local left = model:WaitForChild("LeftScreen") :: BasePart
	local log = model:WaitForChild("LogScreen") :: BasePart
	local right = model:WaitForChild("RightScreen") :: BasePart
	local signPart = model:WaitForChild("Sign") :: BasePart
	local taken: { Cover } = {}
	local line = OWNED_LINES[info.name]
	if line then
		taken = {
			takenCover(left, 100, 340, 320, "Junk", ""),
			takenCover(log, 120, 612, 384, "Main", line),
			takenCover(right, 100, 340, 320, "Eye", ""),
		}
	end
	local signGui, signBack = cover(signPart, 50, 315, 60, 4)
	local signText = Kit.centered(signBack, 0, 0, 315, 60, 50, BLACK)

	local alarm, alarmBack = cover(log, 120, 612, 384, 2)
	alarmBack.BackgroundColor3 = Kit.INK
	for index = 0, 13 do
		for _, y in { 0, 352 } do
			local stripe = Kit.frame(alarmBack, index * 48 - 10, y - 6, 26, 46, info.color)
			stripe.Rotation = 24
		end
	end
	local alarmTitle = Kit.centered(alarmBack, 10, 52, 592, 76, 72, info.color)
	Kit.fit(alarmTitle)
	local alarmTime = Kit.centered(alarmBack, 0, 126, 612, 214, 210, Kit.WHITE)
	huge(alarmTime)

	local lie, lieBack = cover(log, 120, 612, 384, 3)
	lieBack.BackgroundColor3 = Kit.AMBER
	local lieText = Kit.centered(lieBack, 20, 80, 572, 160, 110, Kit.INK)
	huge(lieText)
	-- Its handwriting shows, for anyone who looks twice.
	Kit.centered(lieBack, 0, 280, 612, 50, 36, HELL).Text = junk(16)

	return {
		name = info.name,
		taken = taken,
		alarm = alarm,
		alarmBack = alarmBack,
		alarmTitle = alarmTitle,
		alarmTime = alarmTime,
		lie = lie,
		lieText = lieText,
		lieUntil = 0,
		signText = signText,
		signGui = signGui,
	}
end

function Compromise.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true
	local folder = room:WaitForChild("Stations")
	local stations: { Station } = {}
	for _, info in Config.Stations do
		table.insert(stations, build(folder:WaitForChild(info.name), info))
	end

	local owned: { [string]: boolean } = {}
	local ownedCount = 0
	local strikes: { [string]: any } = {}

	local function read(name: string): any
		local ok, value = pcall(function()
			return HttpService:JSONDecode(round:GetAttribute(name) :: string)
		end)
		return if ok and type(value) == "table" then value else {}
	end

	local function draw()
		table.clear(owned)
		table.clear(strikes)
		ownedCount = 0
		for _, name in read("Owned") do
			owned[name] = true
			ownedCount += 1
		end
		for _, item in read("Crises") do
			if not item.retake then
				strikes[item.site] = item
				if item.partner then
					strikes[item.partner] = item
				end
			end
		end
		for _, s in stations do
			local isTaken = owned[s.name] == true
			for _, c in s.taken do
				c.gui.Enabled = isTaken
			end
			s.signGui.Enabled = isTaken
			local item = strikes[s.name]
			s.alarm.Enabled = item ~= nil and not isTaken
			if item then
				s.alarmTitle.Text = item.title
			end
		end
	end

	local tickAt, lieAt = 0, 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock < tickAt or (ownedCount == 0 and next(strikes) == nil) then
			return
		end
		tickAt = clock + STATIC_TICK
		local isReduced = GuiService.ReducedMotionEnabled
		for _, s in stations do
			if owned[s.name] and not isReduced then
				for _, c in s.taken do
					for _, bar in c.bars do
						-- A few move each time, so it crawls and does not flash.
						if math.random() < 0.4 then
							bar.Position = UDim2.fromOffset(math.random(-60, 60), math.random(0, c.h))
							bar.Size = UDim2.fromOffset(c.w, math.random(3, 22))
						end
					end
					for _, label in c.words do
						if math.random() < 0.3 then
							label.Text = junk(16)
						end
					end
				end
			end
			if owned[s.name] and (s.signText.Text == "" or math.random() < 0.15) then
				s.signText.Text = if math.random() < 0.6 then "EON" else junk(6)
			end
			local item = strikes[s.name]
			if item then
				local left = math.max(0, math.ceil(item.endsAt - Workspace:GetServerTimeNow()))
				s.alarmTime.Text = tostring(left)
				s.alarmTime.TextColor3 = if left <= 10 then Kit.RED else Kit.WHITE
			end
			s.lie.Enabled = clock < s.lieUntil
		end
		-- The neighbours of a taken station start to lie.
		if ownedCount > 0 and clock > lieAt then
			lieAt = clock + (4 + math.random() * 3) / ownedCount
			local s = stations[math.random(#stations)]
			if not owned[s.name] and not strikes[s.name] then
				s.lieText.Text = LIES[math.random(#LIES)]
				s.lieUntil = clock + 1.8
			end
		end
	end)

	local function drawAll()
		draw()
		if ownedCount == 0 then
			for _, s in stations do
				s.lieUntil = 0
				s.lie.Enabled = false
			end
		end
	end
	round:GetAttributeChangedSignal("Owned"):Connect(drawAll)
	round:GetAttributeChangedSignal("Crises"):Connect(drawAll)
	drawAll()
end

return Compromise
