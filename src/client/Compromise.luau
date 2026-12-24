--!strict
-- What the stations' own screens do in trouble. A strike turns the middle
-- screen into one big alarm. A system EON has taken loses all of its screens to
-- red static, and from there EON puts false alarms on its neighbours. Its name
-- runs through all of them as a system falls, and stays when a round is lost.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Base = require(ReplicatedStorage.Shared.Base)
local Config = require(ReplicatedStorage.Shared.Config)
local Defeat = require(script.Parent.Defeat)
local Kit = require(script.Parent.ScreenKit)
local Moments = require(script.Parent.Moments)

local HELL = Color3.fromRGB(205, 18, 12)
local HOT = Color3.fromRGB(255, 120, 90)
local BLACK = Color3.fromRGB(8, 2, 2)
local STATIC_TICK = 0.16
local SEEN_FROM = 80 -- studs outside the hall
local HALL = Config.RoomSize / 2
local JUNK = { "#", "%", "/", "0", "1", "X", "?", "=", "7", ":", "+", "E", "N" }
local LIES = { "OVERLOAD 99%", "TANK EMPTY", "LAUNCH IN 0:09", "FIRE IN HALL 2", "DOORS OPEN", "AIR LOST", "CORE 4000 C" }
local OWNED_LINES: { [string]: string } = {
	POWER = "I DECIDE WHAT STAYS ON",
	WATER = "YOU WILL BE THIRSTY SOON",
	SILOS = "THEY ARE ALL AWAKE NOW",
}
if Config.FiveSystems then
	OWNED_LINES.FOOD = "I DECIDE WHO EATS"
	OWNED_LINES.AVIATION = "THE SKY IS MINE NOW"
end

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
	lieFrom: number,
	lieUntil: number,
	spot: Vector3,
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
	-- In the bigger base most desks in the hall are only read, and the console is
	-- on another floor. So the desk says which way to run.
	local console = if Config.BiggerBase then Base.Consoles[info.name] else nil
	local way = if console and console.area ~= "COMMAND" then (if console.area == "CONTROL" then "UPSTAIRS" else "DOWNSTAIRS") else nil
	local alarmTime = Kit.centered(alarmBack, 0, 126, 612, if way then 150 else 214, if way then 150 else 210, Kit.WHITE)
	huge(alarmTime)
	if way then
		local wayText = Kit.centered(alarmBack, 10, 276, 592, 66, 66, info.color)
		wayText.Name = "Way"
		wayText.Text = way
	end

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
		lieFrom = 0,
		lieUntil = 0,
		spot = log.Position,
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
	local fallen: { [string]: boolean } = {} -- in a lost round, whoever it belonged to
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
			local isTaken = owned[s.name] == true or fallen[s.name] == true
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
		if clock < tickAt or (ownedCount == 0 and next(strikes) == nil and next(fallen) == nil) then
			return
		end
		tickAt = clock + STATIC_TICK
		-- Nobody out on the road or in orbit can read these.
		local camera = Workspace.CurrentCamera
		if camera then
			local at = camera.CFrame.Position
			local past = Vector3.new(math.max(math.abs(at.X) - HALL.X, 0), math.max(at.Y - HALL.Y * 2, 0), math.max(math.abs(at.Z) - HALL.Z, 0))
			if past.Magnitude > SEEN_FROM then
				return
			end
		end
		local isReduced = GuiService.ReducedMotionEnabled
		for _, s in stations do
			local isTaken = owned[s.name] or fallen[s.name]
			if isTaken and not isReduced then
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
			if isTaken and (s.signText.Text == "" or math.random() < 0.15) then
				s.signText.Text = if math.random() < 0.6 then "EON" else junk(6)
			end
			local item = strikes[s.name]
			if item then
				local left = math.max(0, math.ceil(item.endsAt - Workspace:GetServerTimeNow()))
				s.alarmTime.Text = tostring(left)
				s.alarmTime.TextColor3 = if left <= 10 then Kit.RED else Kit.WHITE
			end
			s.lie.Enabled = clock >= s.lieFrom and clock < s.lieUntil
		end
		-- The neighbours of a taken station start to lie.
		if ownedCount > 0 and clock > lieAt then
			lieAt = clock + (4 + math.random() * 3) / ownedCount
			local s = stations[math.random(#stations)]
			if not owned[s.name] and not strikes[s.name] then
				s.lieText.Text = LIES[math.random(#LIES)]
				s.lieFrom, s.lieUntil = clock, clock + 1.8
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

	-- Its name goes from the station that fell to the furthest one. A station
	-- with an alarm on keeps it: that clock matters more.
	local function ripple(from: string)
		local start: Station? = nil
		for _, s in stations do
			if s.name == from then
				start = s
			end
		end
		if not start then
			return
		end
		local clock = os.clock()
		for _, s in stations do
			if not owned[s.name] and not strikes[s.name] then
				s.lieText.Text = "EON"
				s.lieFrom = clock + (s.spot - start.spot).Magnitude * 0.012
				s.lieUntil = s.lieFrom + 0.9
			end
		end
		lieAt = clock + 3
	end

	local losses = 0
	Moments.start(round)
	Moments.Happened:Connect(function(name: string, value: any)
		if name == "Taken" then
			ripple(value)
		elseif name == "Lost" then
			losses += 1
			local mine = losses
			for index, s in stations do
				task.delay(Defeat.DARK_AT[1] + index * 0.35, function()
					if mine == losses then
						fallen[s.name] = true
						draw()
					end
				end)
			end
		end
	end)
	round:GetAttributeChangedSignal("State"):Connect(function()
		if round:GetAttribute("State") ~= "Result" then
			losses += 1
			table.clear(fallen)
			drawAll()
		end
	end)
end

return Compromise
