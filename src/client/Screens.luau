--!strict
-- Draws every screen in the base from the round attributes. Text changes when an
-- attribute does; the heartbeat only handles countdowns, range and the waveform.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Kit = require(script.Parent.ScreenKit)
local MapWall = require(script.Parent.MapWall)
local WorldMap = require(ReplicatedStorage.Shared.WorldMap)

local WHITE, DIM, CYAN = Kit.WHITE, Kit.DIM, Kit.CYAN
local AMBER, RED, GREEN = Kit.AMBER, Kit.RED, Kit.GREEN
local screen, text, centered = Kit.screen, Kit.text, Kit.centered

-- Seconds between checks of countdowns and range, and between waveform poses.
-- What EON has taken of the world, a step at a time.
local STAGES = { "NEWS", "MESSAGES", "LOCKS", "POWER", "MACHINES", "EVERYTHING" }
local TICK = 0.1
local WAVE_TICK = 1 / 12

-- What draw() reads. The rest changes many times a second in an attack, and
-- refresh() looks at it on every tick anyway.
local DRAWN: { [string]: boolean } = {}
for _, name in {
	"State", "Station", "Brief", "Screens", "Answer", "Broken", "WrongBlocks", "Choices", "Blocked",
	"Directory", "OrderResult", "OrderTarget", "OrderLine", "Cut", "Outcome", "Solution", "EonLine",
	"EonLive", "LastGame", "Wins", "Losses", "LastWave", "Phase", "Integrity",
} do
	DRAWN[name] = true
end

local LOG_ROWS = 7
local CHOICES = 6
local DIRECTORY_ROWS = 4
local CABLES = {
	{ name = "RED", color = Color3.fromRGB(255, 75, 55) },
	{ name = "BLUE", color = Color3.fromRGB(90, 165, 255) },
	{ name = "GREEN", color = Color3.fromRGB(110, 235, 150) },
	{ name = "GOLD", color = Color3.fromRGB(255, 205, 70) },
	{ name = "WHITE", color = Color3.fromRGB(225, 240, 250) },
}

type Line = { name: string, number: string, status: string }

local player = Players.LocalPlayer

local Screens = {}

local function isNear(point: Vector3, distance: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and root:IsA("BasePart") and (root.Position - point).Magnitude <= distance
end

local function clock(seconds: number): string
	local whole = math.max(0, math.ceil(seconds))
	return string.format("%02d:%02d", whole // 60, whole % 60)
end

local function isAttacking(state: string): boolean
	return state ~= "Quiet" and state ~= "Order" and state ~= "Assault" and state ~= "Plant" and state ~= "Launch" and state ~= "Finale" and state ~= "Satellite" and state ~= "Trap" and state ~= "Tower" and state ~= "Result"
end

type Level = { value: TextLabel, fill: Frame }

-- What the monitors show from across the room. Nothing in it comes from a case.
type Idle = {
	guis: { SurfaceGui },
	paint: (color: Color3) -> (),
}

type StationScreens = {
	info: Config.Station,
	guis: { SurfaceGui },
	idle: Idle,
	sign: SurfaceGui,
	logBar: Kit.Header,
	leftBar: Kit.Header,
	rightBar: Kit.Header,
	help: TextLabel,
	levelsGroup: Frame,
	levels: { Level },
	brief: TextLabel,
	graphs: Frame,
	cells: Frame,
	heads: { TextLabel },
	rows: { { TextLabel } },
	noteBox: Frame,
	note: TextLabel,
	wrongBox: Frame,
	wrong: TextLabel,
}

local function sign(target: BasePart, w: number, h: number, size: number, color: Color3, words: string): SurfaceGui
	local gui = screen(target, 50)
	local back = Kit.frame(gui, 0, 0, w, h, Kit.BACK)
	Kit.stroke(back, color, 0.6, 2)
	centered(back, 0, 0, w, h, size, color).Text = words
	return gui
end

-- Two wandering lines for a screen with nothing to report. Drawn once.
local function idleGraph(parent: Instance, seed: number, color: Color3, w: number, h: number): Path2D
	local random = Random.new(seed)
	local lines = {}
	for line = 1, 2 do
		local points = {}
		local y = h * (0.29 + line * 0.19)
		for index = 0, 36 do
			y = math.clamp(y + random:NextNumber(-18, 18), h * 0.22, h * 0.8)
			table.insert(points, 20 + index * (w - 40) / 36)
			table.insert(points, y)
		end
		lines[line] = Kit.path(parent, points, if line == 1 then color else DIM, if line == 1 then 5 else 3)
	end
	return lines[1]
end

-- A second set of screens: a graph, a list of bars and a grid of blocks, big
-- and simple enough to read as glowing monitors from far off.
local function buildIdle(left: BasePart, log: BasePart, right: BasePart, info: Config.Station, number: number): Idle
	local guis: { SurfaceGui } = {}
	local frames: { Frame } = {}

	local function page(target: BasePart, pixelsPerStud: number, w: number, h: number): Frame
		local gui = screen(target, pixelsPerStud)
		gui.Enabled = false
		table.insert(guis, gui)
		local back = Kit.backing(gui, w, h)
		back.ClipsDescendants = true
		table.insert(frames, Kit.frame(back, 0, 0, w, 48, info.color))
		local title = text(back, 14, 0, w - 28, 48, 34, Kit.INK)
		title.Text = info.name
		return back
	end

	-- The three systems have pictures of their own. No two share a shape.
	local current = info.color
	local function finish(also: ((color: Color3) -> ())?): Idle
		return {
			guis = guis,
			paint = function(color: Color3)
				if color == current then
					return
				end
				current = color
				if also then
					also(color)
				end
				for _, f in frames do
					f.BackgroundColor3 = color
				end
			end,
		}
	end
	local function circle(parent: Instance, x: number, y: number, radius: number, color: Color3, clear: number): Frame
		local f = Kit.frame(parent, x - radius, y - radius, radius * 2, radius * 2, color, clear)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
		return f
	end
	if info.name == "POWER" then
		-- Upright bars, all straight lines.
		local a = page(left, 100, 340, 320)
		for column, high in { 190, 130, 220, 160 } do
			table.insert(frames, Kit.frame(a, 34 + (column - 1) * 74, 300 - high, 46, high, info.color))
		end
		local b = page(log, 120, 612, 384)
		for _, y in { 76, 326 } do
			table.insert(frames, Kit.frame(b, 20, y, 572, 26, info.color))
		end
		for column = 0, 6 do
			local isUp = column % 3 ~= 1
			table.insert(frames, Kit.frame(b, 46 + column * 82, 102, 12, 224, info.color, 0.55))
			Kit.frame(b, 30 + column * 82, 150, 44, 128, Color3.fromRGB(40, 28, 14))
			table.insert(frames, Kit.frame(b, 34 + column * 82, if isUp then 154 else 216, 36, 58, info.color))
		end
		local c = page(right, 100, 340, 320)
		for row = 0, 4 do
			table.insert(frames, Kit.frame(c, 20, 70 + row * 48, 90 + (row * 67) % 200, 34, info.color, 0.1 + row * 0.1))
		end
		return finish()
	elseif info.name == "WATER" then
		-- Round gauges and a waterline, nothing straight.
		local function gauge(parent: Instance, x: number, y: number, radius: number, turn: number)
			Kit.stroke(circle(parent, x, y, radius, Kit.BACK, 0), info.color, 0.1, 10)
			local needle = Kit.frame(parent, x, y, radius * 1.3, 8, Kit.WHITE)
			needle.AnchorPoint = Vector2.new(0.5, 0.5)
			needle.Rotation = turn
			table.insert(frames, circle(parent, x, y, radius * 0.2, info.color, 0))
		end
		gauge(page(left, 100, 340, 320), 170, 184, 100, -40)
		local b = page(log, 120, 612, 384)
		local points = {}
		for index = 0, 40 do
			table.insert(points, index * 15.3)
			table.insert(points, 190 + math.sin(index * 0.5) * 24)
		end
		table.insert(frames, Kit.frame(b, 0, 214, 612, 170, info.color, 0.45))
		local wave = Kit.path(b, points, info.color, 12)
		for index = 1, 9 do
			circle(b, 40 + (index * 137) % 540, 250 + (index * 53) % 110, 8 + index % 4 * 5, Kit.WHITE, 0.6)
		end
		local c = page(right, 100, 340, 320)
		gauge(c, 96, 130, 56, 30)
		gauge(c, 244, 130, 56, -70)
		gauge(c, 170, 252, 48, 10)
		return finish(function(color)
			wave.Color3 = color
		end)
	elseif info.name == "SILOS" then
		-- Hatches seen from above, and a barred steel door.
		local red, hazard = Color3.fromRGB(230, 40, 28), Color3.fromRGB(240, 190, 30)
		local a = page(left, 100, 340, 320)
		for index = 0, 5 do
			local x, y = 66 + index % 3 * 104, 118 + index // 3 * 118
			Kit.stroke(circle(a, x, y, 40, Kit.BACK, 0), info.color, 0, 8)
			circle(a, x, y, 14, red, 0)
		end
		local b = page(log, 120, 612, 384)
		table.insert(frames, Kit.frame(b, 30, 70, 262, 296, info.color, 0.25))
		table.insert(frames, Kit.frame(b, 320, 70, 262, 296, info.color, 0.25))
		for index = 0, 5 do
			Kit.frame(b, 262, 72 + index * 50, 88, 24, if index % 2 == 0 then hazard else red)
		end
		for _, y in { 130, 280 } do
			Kit.frame(b, 100, y, 412, 26, Color3.fromRGB(30, 32, 36))
		end
		local c = page(right, 100, 340, 320)
		-- Straight stripes: turned ones would hang over the edge.
		local band = Kit.layer(c, 340, 320)
		for index = 0, 6 do
			local stripe = Kit.frame(band, 10 + index * 50, 40, 24, 200, if index % 2 == 0 then hazard else Color3.fromRGB(30, 32, 36))
			stripe.Position += UDim2.fromOffset(-8, 28)
		end
		Kit.centered(Kit.frame(c, 60, 130, 220, 100, red), 0, 0, 220, 100, 70, WHITE).Text = "SAFE"
		return finish()
	end

	local graph = page(left, 100, 340, 320)
	for y = 110, 290, 60 do
		Kit.frame(graph, 14, y, 312, 2, DIM, 0.75)
	end
	local path = idleGraph(graph, number * 11 + 3, info.color, 340, 320)

	local list = page(log, 120, 612, 384)
	local random = Random.new(number * 31)
	for row = 0, 6 do
		local y = 74 + row * 42
		table.insert(frames, Kit.frame(list, 24, y, 12, 18, info.color))
		Kit.frame(list, 52, y, random:NextInteger(150, 300), 18, WHITE, 0.35)
		table.insert(frames, Kit.frame(list, 390, y, random:NextInteger(60, 190), 18, info.color, 0.3))
	end

	local grid = page(right, 100, 340, 320)
	for column = 0, 4 do
		for row = 0, 3 do
			local shade = if (column + row * 2 + number) % 4 == 0 then 0.15 else 0.6
			table.insert(frames, Kit.frame(grid, 18 + column * 62, 66 + row * 62, 54, 54, info.color, shade))
		end
	end

	return finish(function(color)
		path.Color3 = color
	end)
end

local function buildStation(model: Instance, info: Config.Station, number: number): StationScreens
	local signGui = sign(model:WaitForChild("Sign") :: BasePart, 315, 60, 50, info.color, info.name)

	local leftPart = model:WaitForChild("LeftScreen") :: BasePart
	local logPart = model:WaitForChild("LogScreen") :: BasePart
	local rightPart = model:WaitForChild("RightScreen") :: BasePart
	local left = screen(leftPart, 100)
	local leftBack = Kit.backing(left, 340, 320)
	local leftBar = Kit.header(leftBack, 340, 44, 27)
	local help = text(leftBack, 18, 60, 304, 240, 28, WHITE)
	help.TextYAlignment = Enum.TextYAlignment.Top
	Kit.fit(help)
	-- Ambient readouts, only up while there is no case. They name nothing that
	-- any case uses.
	local levelsGroup = Kit.layer(leftBack, 340, 320)
	local levels = {}
	for index = 1, 3 do
		local y = -18 + index * 82
		text(levelsGroup, 18, y, 200, 34, 28, WHITE).Text = `SECTOR {index}`
		local value = text(levelsGroup, 202, y, 120, 34, 28, GREEN)
		value.TextXAlignment = Enum.TextXAlignment.Right
		local track = Kit.frame(levelsGroup, 18, y + 40, 304, 10, DIM, 0.8)
		levels[index] = { value = value, fill = Kit.frame(track, 0, 0, 304, 10, GREEN) }
	end

	local log = screen(logPart, 120)
	local logBack = Kit.backing(log, 612, 384)
	local logBar = Kit.header(logBack, 612, 48, 30)
	local graphs = Kit.layer(logBack, 612, 384)
	for y = 110, 290, 60 do
		Kit.frame(graphs, 14, y, 584, 1, info.color, 0.82)
	end
	idleGraph(graphs, number * 11, info.color, 612, 384)
	local columns = { { 14, 84 }, { 100, 142 }, { 244, 214 }, { 462, 146 } }
	local heads = {}
	for index, column in columns do
		heads[index] = text(logBack, column[1], 52, column[2], 26, 19, DIM)
	end
	local rows = {}
	for row = 1, LOG_ROWS do
		rows[row] = {}
		for index, column in columns do
			local cell = text(logBack, column[1], 46 + row * 34, column[2], 34, 23, WHITE)
			cell.FontFace = Kit.MEDIUM
			rows[row][index] = cell
		end
	end
	local noteBox = Kit.frame(logBack, 8, 326, 596, 50, AMBER, 0.88)
	local note = text(noteBox, 12, 0, 572, 50, 26, AMBER)

	local right = screen(rightPart, 100)
	local rightBack = Kit.backing(right, 340, 320)
	local rightBar = Kit.header(rightBack, 340, 44, 27)
	rightBar.title.Text = "THE CASE"
	local brief = text(rightBack, 18, 56, 304, 184, 28, WHITE)
	brief.TextYAlignment = Enum.TextYAlignment.Top
	Kit.fit(brief)
	local cells = Kit.layer(rightBack, 340, 320)
	for column = 0, 3 do
		for row = 0, 2 do
			local cell = Kit.frame(cells, 18 + column * 78, 104 + row * 68, 70, 60, info.color, 0.78)
			Kit.stroke(cell, info.color, 0.6)
		end
	end
	local wrongBox = Kit.frame(rightBack, 12, 250, 316, 56, RED, 0.82)
	local wrong = centered(wrongBox, 6, 0, 304, 56, 27, RED)

	return {
		info = info,
		guis = { left, log, right },
		idle = buildIdle(leftPart, logPart, rightPart, info, number),
		sign = signGui,
		logBar = logBar,
		leftBar = leftBar,
		rightBar = rightBar,
		help = help,
		levelsGroup = levelsGroup,
		levels = levels,
		brief = brief,
		graphs = graphs,
		cells = cells,
		heads = heads,
		rows = rows,
		noteBox = noteBox,
		note = note,
		wrongBox = wrongBox,
		wrong = wrong,
	}
end

function Screens.start(room: Instance, round: Instance)
	local requestBlock = round:WaitForChild("RequestBlock") :: RemoteEvent
	local requestAntenna = round:WaitForChild("RequestAntenna") :: RemoteEvent
	local requestCut = round:WaitForChild("RequestCut") :: RemoteEvent
	local roof = room:WaitForChild("Roof")

	local stationModels = room:WaitForChild("Stations")
	local stations: { StationScreens } = {}
	for number, info in Config.Stations do
		table.insert(stations, buildStation(stationModels:WaitForChild(info.name), info, number))
	end

	-- Command table: what to block, over a tactical map
	local tableGui = screen(room:WaitForChild("TableScreen") :: BasePart, 80)
	local tableBack = Kit.backing(tableGui, 560, 320)
	Kit.grid(tableBack, 560, 320, 80, CYAN)
	local tableMap = Kit.layer(tableBack, 560, 320)
	for index, radius in { 70, 140, 215 } do
		local ring = Kit.frame(tableMap, 280 - radius, 183 - radius, radius * 2, radius * 2, CYAN, 1)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = ring
		Kit.stroke(ring, CYAN, 0.6 + index * 0.08)
	end
	local tablePaths: { Path2D } = {}
	for _, region in WorldMap do
		for _, points in region.paths do
			-- The same outline as the wall, shrunk to the table.
			local small = table.create(#points)
			for index = 1, #points, 2 do
				small[index] = 48 + (points[index] - 448) * 0.635
				small[index + 1] = 46 + (points[index + 1] - 36) * 0.635
			end
			table.insert(tablePaths, Kit.path(tableMap, small, Color3.fromRGB(45, 130, 165), 1))
		end
	end
	local tableBar = Kit.header(tableBack, 560, 46, 29)
	local blockButtons: { TextButton } = {}
	local blockLines: { UIStroke } = {}
	for index = 1, CHOICES do
		local b: TextButton
		b, blockLines[index] = Kit.button(tableBack, 50, 4 + index * 45, 460, 42, 29, function()
			local id = b:GetAttribute("Id")
			if id then
				requestBlock:FireServer(id)
			end
		end)
		b.BackgroundTransparency = 0.35
		blockButtons[index] = b
	end

	-- In an assault the table can hold EON for a moment.
	local stallButton, stallLine = Kit.button(tableBack, 40, 110, 480, 120, 46, function()
		(round:WaitForChild("RequestStall") :: RemoteEvent):FireServer()
	end)
	stallButton.BackgroundColor3 = Color3.fromRGB(10, 60, 80)
	stallButton.Visible = false

	-- Line directory: real line numbers for the antenna orders
	local directoryGui = screen(room:WaitForChild("Directory") :: BasePart, 50)
	local directoryBack = Kit.backing(directoryGui, 600, 350)
	Kit.stroke(directoryBack, CYAN, 0.6, 2)
	local directoryBar = Kit.header(directoryBack, 600, 50, 33)
	directoryBar.bar.BackgroundColor3 = CYAN
	directoryBar.title.Text = "LINE DIRECTORY"
	local directoryRows: { { TextLabel } } = {}
	for index = 1, DIRECTORY_ROWS do
		directoryRows[index] = {
			text(directoryBack, 20, 14 + index * 52, 260, 48, 31, WHITE),
			text(directoryBack, 284, 14 + index * 52, 170, 48, 33, AMBER),
			text(directoryBack, 466, 14 + index * 52, 130, 48, 27, DIM),
		}
		Kit.frame(directoryBack, 16, 63 + index * 52, 568, 1, CYAN, 0.85)
	end
	local directoryNote = centered(directoryBack, 10, 284, 580, 60, 29, DIM)

	local ladderGui = sign(roof:WaitForChild("LadderSign") :: BasePart, 250, 70, 38, AMBER, "ROOF >")

	-- Roof panel: plug in the antenna, or cut the line
	local panelGui = screen(roof:WaitForChild("PanelScreen") :: BasePart, 80)
	local panelBack = Kit.backing(panelGui, 480, 400)
	local panelBar = Kit.header(panelBack, 480, 46, 29)
	panelBar.title.Text = "ANTENNA PANEL"
	local panelSays = centered(panelBack, 0, 54, 480, 30, 25, DIM)
	local panelLabel = centered(panelBack, 0, 84, 480, 44, 38, WHITE)
	local panelGoes = centered(panelBack, 0, 138, 480, 30, 25, DIM)
	local panelLine = centered(panelBack, 0, 168, 480, 64, 60, AMBER)
	local plugButton, plugLine = Kit.button(panelBack, 20, 250, 440, 62, 35, function()
		requestAntenna:FireServer("Plug")
	end)
	plugButton.Text = "PLUG IN"
	plugLine.Color = GREEN
	local cutButton, cutLine = Kit.button(panelBack, 20, 322, 440, 62, 35, function()
		requestAntenna:FireServer("Cut")
	end)
	cutButton.Text = "CUT THE LINE"
	cutLine.Color = RED

	-- Server room: the five core cables
	local serverRoom = room:WaitForChild("ServerRoom")
	local doorGui = sign(serverRoom:WaitForChild("DoorSign") :: BasePart, 400, 70, 44, WHITE, "SERVER ROOM")
	local coreGui = screen(serverRoom:WaitForChild("CoreScreen") :: BasePart, 60)
	local coreBack = Kit.backing(coreGui, 540, 360)
	local coreBar = Kit.header(coreBack, 540, 50, 31)
	coreBar.title.Text = "CORE"
	local cableButtons: { TextButton } = {}
	for index, cable in CABLES do
		local b, line = Kit.button(coreBack, 20, 4 + index * 58, 500, 50, 33, function()
			requestCut:FireServer(cable.name)
		end)
		line.Color = cable.color
		Kit.frame(b, 0, 0, 10, 50, cable.color)
		cableButtons[index] = b
	end

	-- Map wall: everyone can see it
	local wall = MapWall.new(room:WaitForChild("MapWall") :: BasePart)
	local wallTitle, wallClock, wallNote = wall.title, wall.clock, wall.note

	local function get(name: string): any
		return round:GetAttribute(name)
	end
	local function list(name: string): any
		return HttpService:JSONDecode(get(name))
	end

	-- What each station's log is called in this case.
	local titles: { [string]: string } = {}
	-- Stations that EON has damaged.
	local broken: { [string]: boolean } = {}
	local brokenCount = 0

	local function drawStations(state: string, accent: Color3)
		local screens, answer, hit = list("Screens"), get("Answer"), get("Station")
		table.clear(titles)
		table.clear(broken)
		brokenCount = 0
		for _, name in list("Broken") do
			broken[name] = true
			brokenCount += 1
		end
		for _, s in stations do
			local content = screens[s.info.name]
			if content then
				titles[s.info.name] = content.title
			end
			s.logBar.bar.BackgroundColor3 = if s.info.name == hit then accent else s.info.color
			s.leftBar.bar.BackgroundColor3 = s.info.color
			s.rightBar.bar.BackgroundColor3 = if content then accent else DIM
			s.leftBar.title.Text = if content then "NOTES" else "SYSTEM LEVELS"
			s.help.Text = if content then content.note else ""
			s.brief.Text = if content then get("Brief") else "No open case."
			s.levelsGroup.Visible = not content
			s.graphs.Visible = not content
			s.cells.Visible = not content
			local isDown = broken[s.info.name]
			for index, level in s.levels do
				local percent = if isDown then 4 * index else 90 + (index * 7 + #s.info.name * 3) % 10
				level.value.Text = `{percent}%`
				level.value.TextColor3 = if isDown then RED else GREEN
				level.fill.BackgroundColor3 = if isDown then RED else GREEN
				level.fill.Size = UDim2.fromOffset(304 * percent / 100, 10)
			end
			for index, head in s.heads do
				head.Text = if content then content.headers[index] else ""
			end
			for row, labels in s.rows do
				local values = if content then content.rows[row] else nil
				for index, label in labels do
					label.Text = if values then values[index] else ""
					label.TextColor3 = if values and values[3] == answer then GREEN else WHITE
				end
			end
			s.note.Text = if not content then "> All normal." else ""
			s.noteBox.Visible = not content
			s.wrong.Text = if content and hit ~= "CORE" and hit ~= "PLANT" and hit ~= "DRIVE" and hit ~= "BASE"
				then `WRONG GUESSES LEFT: {math.max(0, Config.MaxWrongBlocks - 1 - get("WrongBlocks"))}`
				else ""
			s.wrongBox.Visible = s.wrong.Text ~= ""
		end
	end

	local function drawTable(state: string)
		local attacking = isAttacking(state)
		local choices, blocked, answer = list("Choices"), list("Blocked"), get("Answer")
		for index, b in blockButtons do
			local id = choices[index]
			local isBlocked = id ~= nil and table.find(blocked, id) ~= nil
			b.Visible = id ~= nil
			b:SetAttribute("Id", if attacking and not isBlocked then id else nil)
			b.Text = if isBlocked then `{id}  NOT THIS ONE` else (id or "")
			b.TextColor3 = if id == answer then GREEN elseif isBlocked then RED else WHITE
			blockLines[index].Color = if id == answer then GREEN elseif isBlocked then RED else CYAN
		end
		local color = if attacking then Color3.fromRGB(165, 40, 30) else Color3.fromRGB(45, 130, 165)
		for _, path in tablePaths do
			path.Color3 = color
		end
	end

	local function drawOrder(state: string)
		local isOrder, result = state == "Order", get("OrderResult")
		local directory: { Line } = list("Directory")
		for index, labels in directoryRows do
			local line = directory[index]
			labels[1].Text = if line then line.name else ""
			labels[2].Text = if line then line.number else ""
			labels[3].Text = if line then line.status else ""
		end
		directoryNote.Text = if isOrder then "Today's lines." else "No lines open."

		local open = isOrder and result == ""
		panelBar.bar.BackgroundColor3 = if open then AMBER else DIM
		panelSays.Text = if isOrder then "Label says" else ""
		panelLabel.Text = get("OrderTarget")
		panelGoes.Text = if isOrder then "Line goes to" else ""
		panelLine.Text = if isOrder then get("OrderLine") else "NO SIGNAL"
		plugButton.Visible = open
		cutButton.Visible = open
	end

	local function drawCore(state: string)
		local cut = list("Cut")
		coreBar.bar.BackgroundColor3 = if state == "Finale" then RED else DIM
		for index, cable in CABLES do
			local isCut = table.find(cut, cable.name) ~= nil
			local b = cableButtons[index]
			b.Text = if isCut then `{cable.name} IS CUT` else `CUT {cable.name}`
			b.TextColor3 = if isCut then DIM else cable.color
			b.Visible = state == "Finale"
		end
	end

	-- A player who is leaving is still in the list, so they are not counted.
	local function drawCrew(leaving: Player?)
		local crew = #Players:GetPlayers()
		if leaving and leaving.Parent == Players then
			crew -= 1
		end
		wall.crew.Text = `Crew on shift: {crew}\nSystems down: {brokenCount}`
	end

	local function drawWall(state: string, accent: Color3)
		local isAlarm = isAttacking(state) or state == "Plant" or state == "Finale" or state == "Satellite" or state == "Trap"
		-- It never says all clear again once the base has not healed.
		local base = (round:GetAttribute("Integrity") or 100) :: number
		local isWorn = base < 100 or brokenCount > 0
		wall:setStatus(
			if state == "Quiet" then (if isWorn then AMBER else GREEN) elseif isAlarm then RED else accent,
			isAlarm
		)
		local isEon = false
		wall.crew.Text = ""
		if state == "Quiet" then
			wallTitle.Text = "STATUS"
			drawCrew()
			wallClock.Text = if isWorn then `BASE AT {base}%` else "ALL CLEAR"
			local last = get("LastGame")
			wallNote.Text = if last ~= "" and get("Wins") + get("Losses") == 0
				then (if last == "Won" then "You shut EON down. It will try again." else "EON won. Try to take it back.")
				else `Cases solved: {get("Wins")} of {Config.WinsNeeded}. Systems lost: {get("Losses")} of {Config.LossesAllowed}.`
		elseif state == "Assault" then
			wallTitle.Text = if (get("Hunt") or "") ~= "" then "HUNTING EON" elseif get("LastWave") then "LAST WAVE" else (({ "IT IS LOOKING FOR A WAY IN", "IT IS INSIDE", "IT IS TAKING CONTROL", "LAST CHANCE" })[(round:GetAttribute("Phase") or 1) :: number] or "EON IS BREAKING IN")
			-- What it wants next, and how far it has got (refresh).
		elseif state == "Launch" then
			wallTitle.Text = "EON LEFT A COPY IN ORBIT"
			wallNote.Text = get("Brief")
		elseif state == "Plant" then
			wallTitle.Text = "THE POWER PLANT WENT DARK"
			wallNote.Text = if get("WrongBlocks") > 0
				then `EON felt that. You lost {Config.PlantPenaltySeconds} seconds.`
				else get("Brief")
		elseif state == "Satellite" then
			wallTitle.Text = "EON IS IN ORBIT"
			wallNote.Text = if get("WrongBlocks") > 0
				then `EON is still up there. You lost {Config.SatellitePenaltySeconds} seconds.`
				else get("Brief")
		elseif state == "Trap" then
			wallTitle.Text = "EON IS IN THIS ROOM"
			wallNote.Text = get("Brief")
		elseif state == "Finale" then
			wallTitle.Text = "THE SERVER ROOM IS OPEN"
			wallNote.Text = get("Brief")
		elseif state == "Order" then
			local result = get("OrderResult")
			local bonus = Config.AntennaSeconds
			wallTitle.Text = "ORDER FROM COMMAND"
			if result == "" then
				wallNote.Text = `Connect the {get("OrderTarget")} antenna on the roof. We can signal for help.`
			else
				wallClock.Text = if result == "Connected"
					then "CONNECTED"
					elseif result == "Caught" then "TRICK CAUGHT"
					elseif result == "Missed" then "NO ANSWER"
					elseif result == "Fooled" then "IT WAS A TRICK"
					else "LINE LOST"
				wallNote.Text = if result == "Connected"
					then `That line was real. {bonus} more seconds next attack.`
					elseif result == "Caught" then `EON sent that order. The line was wrong or off air. {bonus} more seconds next attack.`
					elseif result == "Missed" then "The order ran out. Nothing changes."
					elseif result == "Fooled" then `EON has a satellite now. It is jamming one of your stations.`
					else `That line was real. {bonus} fewer seconds next attack.`
			end
		elseif state == "Result" then
			local won = get("Outcome") == "Win"
			local isCore = get("Station") == "CORE"
			wallTitle.Text = if won then "ATTACK BLOCKED" else "BLACKOUT"
			wallClock.Text = if isCore
				then (if won then "EON IS DOWN" else "EON WINS")
				else `{get("Station")} {if won then "SAVED" else "LOST"}`
			wallNote.Text = if get("Answer") ~= "" then `{get("Solution")} Answer: {get("Answer")}` else get("Solution")
		else
			wallTitle.Text = `{get("Station")} UNDER ATTACK`
			isEon = get("WrongBlocks") == 0 and state ~= "Alert"
			wallNote.Text = if get("WrongBlocks") > 0
				then "Wrong. It used the time to take a system."
				elseif isEon then get("EonLine")
				else get("Brief")
		end
		wall.eon.Text = if not isEon then "" elseif round:GetAttribute("EonLive") then "EON (AI-generated)" else "EON"
		wallNote.Position = UDim2.fromOffset(1260, if isEon then 220 else 184)
		wallNote.Size = UDim2.fromOffset(385, if isEon then 110 elseif state == "Quiet" then 76 else 146)
	end

	local function draw()
		local state = get("State")
		local accent = DIM
		if state == "Assault" or state == "Losing" or state == "Silence" or state == "Finale" or state == "Satellite" or state == "Trap" then
			accent = RED
		elseif state == "Result" then
			accent = if get("Outcome") == "Win" then GREEN else RED
		elseif state == "Order" then
			local result = get("OrderResult")
			accent = if result == "Connected" or result == "Caught"
				then GREEN
				elseif result == "Fooled" or result == "CutFriend" then RED
				else AMBER
		elseif state ~= "Quiet" then
			accent = AMBER
		end
		drawStations(state, accent)
		drawTable(state)
		drawOrder(state)
		drawCore(state)
		drawWall(state, accent)
		tableBar.bar.BackgroundColor3 = accent
	end

	-- The wall's bars and map follow the clock of the attack in progress.
	local attackLength = 0
	local function drawSystems(state: string, seconds: number)
		local hit = get("Station")
		local isAlarm = isAttacking(state) or state == "Plant" or state == "Finale" or state == "Satellite" or state == "Trap" or state == "Assault"
		local progress: number? = nil
		if isAlarm then
			attackLength = math.max(attackLength, seconds, 1)
			progress = math.clamp(1 - seconds / attackLength, 0, 1)
		else
			attackLength = 0
			if state == "Result" and get("Outcome") ~= "Win" then
				progress = 1
			end
		end
		local owned = (round:GetAttribute("Owned") or "") :: string
		local strikes = (round:GetAttribute("Crises") or "") :: string
		local integrity = (round:GetAttribute("Integrity") or 100) :: number
		for index, info in Config.Stations do
			local percent = if info.name == "AVIATION" then 98 elseif info.name == "WATER" then 99 else 100
			local isHit = hit == info.name or hit == "CORE" or hit == "BASE" or (hit == "PLANT" and info.name == "POWER")
			if state == "Assault" and string.find(owned, `"{info.name}"`, 1, true) then
				percent = -1
			elseif broken[info.name] then
				percent = 12
			elseif hit == "BASE" and progress then
				-- Each one slips at its own speed, faster while it is being hit.
				local struck = string.find(strikes, `"site":"{info.name}"`, 1, true) ~= nil
				percent = 100 - progress * (24 + index * 47 % 5 * 7) - (100 - integrity) * 0.25 - (if struck then 22 else 0)
				percent = math.max(5, math.floor(percent))
			elseif isHit and progress then
				percent = math.floor(72 - 60 * progress)
			end
			wall:setSystem(index, percent)
		end
		local dark = wall:setAttack(progress)
		wall.caption.Text = if progress
			then `{dark} REGIONS DARK`
			elseif brokenCount > 0 then `SYSTEMS DOWN: {brokenCount}`
			else "GRID LOAD NORMAL"
		wall.caption.TextColor3 = if progress or brokenCount > 0 then RED else CYAN
	end

	-- Countdowns, and which screens are lit. A screen that is out of reach or
	-- behind a wall is switched off, so it costs nothing to draw.
	local function refresh()
		local state = get("State")
		local attacking = isAttacking(state)
		local isOrder = state == "Order" and get("OrderResult") == ""
		local seconds = get("EndsAt") - Workspace:GetServerTimeNow()
		local left = clock(seconds)
		local isFinale = state == "Finale"
		local isPlant = state == "Plant"
		local isSatellite = state == "Satellite" or state == "Trap"
		if attacking or state == "Assault" or isOrder or isFinale or isPlant or isSatellite or state == "Launch" then
			wallClock.Text = left
		end
		if state == "Assault" and (get("Hunt") or "") ~= "" then
			wallNote.Text = `BASE: {get("Integrity") or 100}%`
		elseif state == "Assault" then
			-- These used to be over everyone's picture. Now somebody has to look.
			local time = Workspace:GetServerTimeNow()
			local target = get("NextTarget")
			local isBlind = (get("Blind") or 0) > time or (get("Grounded") or 0) > time
			local goal = if isBlind then "???" elseif type(target) == "string" and target ~= "" then target else "NOTHING YET"
			local stage = math.clamp(get("TakeoverStage") or 0, 0, #STAGES)
			wallNote.Text = `NEXT: {goal}\nWORLD LOST: {if stage > 0 then STAGES[stage] else "NOTHING"}\nROUNDS HELD: {get("Wins") or 0} OF {Config.WinsNeeded}\nBASE: {get("Integrity") or 100}%`
		end

		local camera = Workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else Vector3.zero
		local size = Config.RoomSize
		-- The front reaches out past the garage door, which stands open.
		local inBase = eye.Y < size.Y + 1 and math.abs(eye.X) < size.X / 2 + 1 and eye.Z > -size.Z / 2 and eye.Z < size.Z
		wall.gui.Enabled = inBase
		tableGui.Enabled = inBase
		ladderGui.Enabled = inBase
		doorGui.Enabled = inBase
		panelGui.Enabled = eye.Y > size.Y - 2 and (eye - Config.RoofPanelPosition).Magnitude < 60
		coreGui.Enabled = eye.X > size.X / 2 - 2 and (eye - Config.CorePanelPosition).Magnitude < 70

		-- Step away from a screen and its case is replaced by idle readouts, so
		-- players have to talk. Only one of the two sets is ever on.
		for index, s in stations do
			s.sign.Enabled = inBase
			-- With nothing to read, a station keeps its own picture up.
			local canRead = isNear(s.info.position, Config.StationReadDistance)
				and (attacking or isFinale or isPlant or isSatellite)
			local isPowered = true
			if broken[s.info.name] then
				-- Each broken station comes and goes at its own moment.
				local at = (Workspace:GetServerTimeNow() + index * 2.3) % Config.BrokenCycleSeconds
				isPowered = attacking and at < Config.BrokenShowSeconds
			end
			if get("DarkStation") == s.info.name then
				isPowered = false
			end
			for _, gui in s.guis do
				gui.Enabled = canRead and isPowered
			end
			for _, gui in s.idle.guis do
				gui.Enabled = inBase and isPowered and not canRead
			end
			-- Red only for the station the map wall already names.
			s.idle.paint(if attacking and get("Station") == s.info.name then RED else s.info.color)
			local isLive = (attacking or isFinale or isPlant or isSatellite) and titles[s.info.name] ~= nil
			s.logBar.title.Text = if isLive then titles[s.info.name] else `{s.info.name}: NORMAL`
			s.logBar.time.Text = if isLive then left else ""
		end
		directoryGui.Enabled = isNear(Config.DirectoryPosition, Config.DirectoryReadDistance)

		local atTable = isNear(Config.TablePosition, Config.TableUseDistance)
		tableBar.title.Text = if not atTable
			then "STEP UP TO THE TABLE"
			elseif get("Located") ~= "" then `SHUT IT OUT AT {get("Located")}`
			elseif attacking then "WHERE IS IT HIDING?"
			else "ALL QUIET"
		tableBar.time.Text = if atTable and attacking then left else ""
		-- On a hunting day the table freezes nothing.
		local isHunt = (get("Hunt") or "") ~= ""
		stallButton.Visible = state == "Assault" and not isHunt
		if state == "Assault" and isHunt then
			tableBar.title.Text = "LOOK UP: THE BOARD"
		elseif state == "Assault" then
			local time = Workspace:GetServerTimeNow()
			local held = ((round:GetAttribute("StallUntil") or 0) :: number) - time
			local rest = ((round:GetAttribute("StallRest") or 0) :: number) - time
			stallButton.Active = atTable and rest <= 0
			stallButton.Text = if held > 0
				then `HELD  {math.ceil(held)}`
				elseif rest > 0 then `READY IN {math.ceil(rest)}`
				else `FREEZE EON  {round:GetAttribute("StallNext") or 0}s`
			stallButton.TextColor3 = if held > 0 then CYAN elseif rest > 0 then DIM else WHITE
			stallLine.Color = if rest > 0 then DIM else CYAN
			tableBar.title.Text = if held > 0 then "EON IS FROZEN" else "BUY SOME TIME"
		end
		for _, b in blockButtons do
			b.Active = atTable
			b.TextTransparency = if atTable then 0 else 1
		end
		coreBar.time.Text = if isFinale then left else ""
		panelBar.time.Text = if isOrder then left else ""

		drawSystems(state, seconds)
	end

	-- A new round changes many values at once. Draw once for all of them.
	local isWaiting = false
	round.AttributeChanged:Connect(function(name: string)
		if DRAWN[name] and not isWaiting then
			isWaiting = true
			task.defer(function()
				isWaiting = false
				draw()
				refresh()
			end)
		end
	end)
	draw()
	refresh()

	local function recount(leaving: Player?)
		if get("State") == "Quiet" then
			drawCrew(leaving)
		end
	end
	Players.PlayerAdded:Connect(function()
		recount()
	end)
	Players.PlayerRemoving:Connect(recount)

	local sinceTick, sinceWave = 0, 0
	RunService.Heartbeat:Connect(function(delta)
		sinceTick += delta
		sinceWave += delta
		if sinceTick >= TICK then
			sinceTick = 0
			refresh()
		end
		if sinceWave >= WAVE_TICK then
			sinceWave = 0
			if wall.gui.Enabled then
				wall:animate()
			end
		end
	end)
end

return Screens
