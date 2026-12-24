--!strict
-- Draws every screen in the base from the round attributes. Text changes when an
-- attribute does; the heartbeat only handles countdowns, range and the waveform.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Days = require(ReplicatedStorage.Shared.Days)
local RoundState = require(ReplicatedStorage.Shared.RoundState)

local Kit = require(script.Parent.ScreenKit)
local MapWall = require(script.Parent.MapWall)
local WorldMap = require(ReplicatedStorage.Shared.WorldMap)

local WHITE, DIM, CYAN = Kit.WHITE, Kit.DIM, Kit.CYAN
local AMBER, RED, GREEN = Kit.AMBER, Kit.RED, Kit.GREEN
local screen, text, centered = Kit.screen, Kit.text, Kit.centered

-- Seconds between checks of countdowns and range, and between waveform poses.
local TICK = 0.1
local WAVE_TICK = 1 / 12

-- What draw() reads. The rest changes many times a second in a fight, and
-- refresh() looks at it on every tick anyway.
local DRAWN: { [string]: boolean } = {}
for _, name in {
	"State", "Station", "Owned", "Outcome", "Solution", "LastGame", "Wins", "Losses", "Day", "Integrity", "Hunt", "LastNight",
} do
	DRAWN[name] = true
end

local player = Players.LocalPlayer

local Screens = {}

local function clock(seconds: number): string
	local whole = math.max(0, math.ceil(seconds))
	return string.format("%02d:%02d", whole // 60, whole % 60)
end

-- What the monitors show.
type Idle = {
	guis: { SurfaceGui },
	paint: (color: Color3) -> (),
}

type StationScreens = { info: Config.Station, idle: Idle, sign: SurfaceGui }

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

-- A graph, a list of bars and a grid of blocks, big and simple enough to read as
-- glowing monitors from far off.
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
	return {
		info = info,
		sign = sign(model:WaitForChild("Sign") :: BasePart, 315, 60, 50, info.color, info.name),
		idle = buildIdle(
			model:WaitForChild("LeftScreen") :: BasePart,
			model:WaitForChild("LogScreen") :: BasePart,
			model:WaitForChild("RightScreen") :: BasePart,
			info,
			number
		),
	}
end

function Screens.start(room: Instance, round: Instance)
	local roof = room:WaitForChild("Roof")
	local stationModels = room:WaitForChild("Stations")
	local stations: { StationScreens } = {}
	for number, info in Config.Stations do
		table.insert(stations, buildStation(stationModels:WaitForChild(info.name), info, number))
	end

	-- Command table: the world, small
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

	local ladderGui = sign(roof:WaitForChild("LadderSign") :: BasePart, 250, 70, 38, AMBER, "ROOF >")

	-- Roof panel: whether anybody can hear us
	local panelGui = screen(roof:WaitForChild("PanelScreen") :: BasePart, 80)
	local panelBack = Kit.backing(panelGui, 480, 400)
	local panelBar = Kit.header(panelBack, 480, 46, 29)
	panelBar.title.Text = "THE LINE TO COMMAND"
	local panelLine = centered(panelBack, 0, 150, 480, 80, 60, GREEN)

	-- Server room: the last switch
	local serverRoom = room:WaitForChild("ServerRoom")
	local doorGui = sign(serverRoom:WaitForChild("DoorSign") :: BasePart, 400, 70, 44, WHITE, "SERVER ROOM")
	local coreGui = screen(serverRoom:WaitForChild("CoreScreen") :: BasePart, 60)
	local coreBack = Kit.backing(coreGui, 540, 360)
	local coreBar = Kit.header(coreBack, 540, 50, 31)
	coreBar.title.Text = "MAIN SWITCH"
	local coreText = centered(coreBack, 20, 110, 500, 160, 44, DIM)

	-- Map wall: everyone can see it
	local wall = MapWall.new(room:WaitForChild("MapWall") :: BasePart)
	local wallTitle, wallClock, wallNote = wall.title, wall.clock, wall.note

	local function get(name: string): any
		return round:GetAttribute(name)
	end
	local function read(name: string): any
		local ok, value = pcall(function()
			return HttpService:JSONDecode(get(name))
		end)
		return if ok and type(value) == "table" then value else nil
	end

	-- Systems that EON has.
	local owned: { [string]: boolean } = {}
	local ownedCount = 0

	-- A player who is leaving is still in the list, so they are not counted.
	local function drawCrew(leaving: Player?)
		local crew = #Players:GetPlayers()
		if leaving and leaving.Parent == Players then
			crew -= 1
		end
		wall.crew.Text = `Crew on shift: {crew}\nSystems down: {ownedCount}`
	end

	local function drawWall(state: string, accent: Color3)
		local isFight = RoundState.isFight(state)
		-- It never says all clear again once the base has not healed.
		local base = (get("Integrity") or 100) :: number
		local isWorn = base < 100 or ownedCount > 0
		wall:setStatus(if state == "Quiet" then (if isWorn then AMBER else GREEN) else accent, isFight and state ~= "Assault")
		wall.crew.Text = ""
		wall.eon.Text = ""
		if state == "Quiet" then
			wallTitle.Text = "STATUS"
			drawCrew()
			wallClock.Text = if isWorn then `BASE AT {base}%` else "ALL CLEAR"
			local last = get("LastGame")
			wallNote.Text = if last ~= "" and get("Wins") + get("Losses") == 0
				then (if last == "Won" then "You shut EON down. It will try again." else "EON won. Try to take it back.")
				else `Days won: {get("Wins")} of {Days.WINS_NEEDED}. Days lost: {get("Losses")} of {Days.LOSSES_ALLOWED}.`
		elseif state == "Result" then
			local won = get("Outcome") == "Win"
			wallTitle.Text = if won then "IT HELD" else "BLACKOUT"
			wallClock.Text = if get("Station") == "CORE" then "THE LAST NIGHT" else `DAY {get("Day")} {if won then "WON" else "LOST"}`
			wallNote.Text = get("Solution")
		else
			local night = read("LastNight")
			wallTitle.Text = if state == "Launch"
				then "THE ROCKET IS LEAVING"
				elseif state == "Satellite" then "EON IS IN ORBIT"
				elseif state == "Switch" then "THE MAIN SWITCH. NOW."
				else "HUNTING EON"
			wallNote.Text = if night and (state == "Launch" or state == "Satellite")
				then `ONE OF {night.left} SATELLITES\nBASE: {base}%`
				else `BASE: {base}%`
		end
		wallNote.Position = UDim2.fromOffset(1260, 184)
		wallNote.Size = UDim2.fromOffset(385, if state == "Quiet" then 76 else 146)
	end

	local function draw()
		local state = get("State")
		table.clear(owned)
		ownedCount = 0
		for _, name in read("Owned") or {} do
			owned[name] = true
			ownedCount += 1
		end
		local accent = if RoundState.isFight(state)
			then RED
			elseif state == "Result" then (if get("Outcome") == "Win" then GREEN else RED)
			else DIM
		drawWall(state, accent)
		tableBar.bar.BackgroundColor3 = accent
		tableBar.title.Text = if RoundState.isFight(state) then "HUNTING EON" else "ALL QUIET"
		local color = if RoundState.isFight(state) then Color3.fromRGB(165, 40, 30) else Color3.fromRGB(45, 130, 165)
		for _, path in tablePaths do
			path.Color3 = color
		end
		local hunt = read("Hunt")
		local isDead = hunt ~= nil and hunt.silent == true
		panelBar.bar.BackgroundColor3 = if isDead then RED else GREEN
		panelLine.Text = if isDead then "NO SIGNAL" else "LINE OPEN"
		panelLine.TextColor3 = if isDead then RED else GREEN
		local isSwitch = state == "Switch"
		coreBar.bar.BackgroundColor3 = if isSwitch then RED else DIM
		coreText.Text = if isSwitch then "HOLD IT DOWN.\nEVERYTHING GOES OFF." else "LOCKED"
		coreText.TextColor3 = if isSwitch then WHITE else DIM
	end

	-- The wall's bars and map follow the clock of the fight in progress.
	local fightLength = 0
	local function drawSystems(state: string, seconds: number)
		local progress: number? = nil
		if RoundState.isFight(state) then
			fightLength = math.max(fightLength, seconds, 1)
			progress = math.clamp(1 - seconds / fightLength, 0, 1)
		else
			fightLength = 0
			if state == "Result" and get("Outcome") ~= "Win" then
				progress = 1
			end
		end
		local strikes = (get("Crises") or "") :: string
		local integrity = (get("Integrity") or 100) :: number
		for index, info in Config.Stations do
			local percent = if info.name == "AVIATION" then 98 elseif info.name == "WATER" then 99 else 100
			if owned[info.name] then
				percent = if progress then -1 else 12
			elseif progress then
				-- Each one slips at its own speed, faster while it is being hit.
				local struck = string.find(strikes, `"site":"{info.name}"`, 1, true) ~= nil
				percent = 100 - progress * (24 + index * 47 % 5 * 7) - (100 - integrity) * 0.25 - (if struck then 22 else 0)
				percent = math.max(5, math.floor(percent))
			end
			wall:setSystem(index, percent)
		end
		local dark = wall:setAttack(progress)
		wall.caption.Text = if progress
			then `{dark} REGIONS DARK`
			elseif ownedCount > 0 then `SYSTEMS DOWN: {ownedCount}`
			else "GRID LOAD NORMAL"
		wall.caption.TextColor3 = if progress or ownedCount > 0 then RED else CYAN
	end

	-- Countdowns, and which screens are lit. A screen that is out of reach or
	-- behind a wall is switched off, so it costs nothing to draw.
	local function refresh()
		local state = get("State")
		local isFight = RoundState.isFight(state)
		local seconds = get("EndsAt") - Workspace:GetServerTimeNow()
		if isFight then
			wallClock.Text = clock(seconds)
		end
		coreBar.time.Text = if state == "Switch" then clock(seconds) else ""
		local camera = Workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else Vector3.zero
		local size = Config.RoomSize
		-- The front reaches out past the garage door, which stands open.
		local inBase = eye.Y < size.Y + 1 and math.abs(eye.X) < size.X / 2 + 1 and eye.Z > -size.Z / 2 and eye.Z < size.Z
		wall.gui.Enabled = inBase
		-- On a hunting day the table has no screen: it would stand in front of the wall.
		local isHunt = (get("Hunt") or "") ~= ""
		tableGui.Enabled = inBase and not isHunt
		ladderGui.Enabled = inBase
		doorGui.Enabled = inBase
		panelGui.Enabled = eye.Y > size.Y - 2 and (eye - Config.RoofPanelPosition).Magnitude < 60
		coreGui.Enabled = eye.X > size.X / 2 - 2 and (eye - Config.CorePanelPosition).Magnitude < 70
		for _, s in stations do
			s.sign.Enabled = inBase
			for _, gui in s.idle.guis do
				gui.Enabled = inBase
			end
			s.idle.paint(if owned[s.info.name] and not isFight then RED else s.info.color)
		end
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
