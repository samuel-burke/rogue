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
local HuntOrder = require(ReplicatedStorage.Shared.HuntOrder)
local RoundState = require(ReplicatedStorage.Shared.RoundState)

local Kit = require(script.Parent.ScreenKit)
local MapWall = require(script.Parent.MapWall)
local StationScreens = require(script.Parent.StationScreens)
local WarMap = require(script.Parent.WarMap)
local WorldWar = require(ReplicatedStorage.Shared.WorldWar)

local WHITE, DIM, CYAN = Kit.WHITE, Kit.DIM, Kit.CYAN
local AMBER, RED, GREEN = Kit.AMBER, Kit.RED, Kit.GREEN
local screen, text, centered = Kit.screen, Kit.text, Kit.centered

-- Seconds between checks of countdowns and range, and between waveform poses.
local TICK = 0.1
local WAVE_TICK = 1 / 12
-- Seconds between looks at how far EON has the world, and how long the missiles that have
-- left stay on the screens.
local WORLD_TICK = 0.5
local GONE_SECONDS = 9

-- What draw() reads. The rest changes many times a second in a fight, and
-- refresh() looks at it on every tick anyway.
local DRAWN: { [string]: boolean } = {}
for _, name in {
	"State", "Station", "Owned", "Outcome", "Solution", "LastGame", "Wins", "Losses", "Day", "Integrity", "Hunt", "LastNight", "Silo", "OnShift",
} do
	DRAWN[name] = true
end


local Screens = {}

local function clock(seconds: number): string
	local whole = math.max(0, math.ceil(seconds))
	return string.format("%02d:%02d", whole // 60, whole % 60)
end

type Desk = { info: Config.Station, idle: StationScreens.Idle, sign: SurfaceGui }

local function sign(target: BasePart, w: number, h: number, size: number, color: Color3, words: string): SurfaceGui
	local gui = screen(target, 50)
	local back = Kit.frame(gui, 0, 0, w, h, Kit.BACK)
	centered(back, 0, 0, w, h, size, color).Text = words
	return gui
end

local function buildStation(model: Instance, info: Config.Station, number: number): Desk
	return {
		info = info,
		sign = sign(model:WaitForChild("Sign") :: BasePart, 315, 60, 34, info.color:Lerp(WHITE, 0.35), info.name),
		idle = StationScreens.build(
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
	local stations: { Desk } = {}
	for number, info in Config.Stations do
		table.insert(stations, buildStation(stationModels:WaitForChild(info.name), info, number))
	end

	-- Command table: the world, and where EON comes from (WarMap.luau)
	local tableGui = screen(room:WaitForChild("TableScreen") :: BasePart, 80)
	local tableBack = Kit.backing(tableGui, 560, 320)
	tableBack.ClipsDescendants = true
	Kit.grid(tableBack, 560, 320, 80, CYAN)
	-- The map wall's own, made smaller. Only the squares: lines round the land are too fine
	-- to be seen from across the hall.
	local place: WarMap.Place = { left = -312, top = 12, scale = 0.7 }
	local tableLand = WarMap.land(Kit.layer(tableBack, 560, 320), place, 10, 1)
	local tableWar = Kit.layer(tableBack, 560, 320, 3)
	local tableAttacks = WarMap.attacks(tableWar, place, 22, 554)
	local tableMissiles = WarMap.missiles(tableWar, place, 3)
	local baseX, baseY = place.left + WorldWar.BASE.x * place.scale, place.top + WorldWar.BASE.y * place.scale
	local home = Kit.frame(tableBack, baseX - 5, baseY - 5, 10, 10, WHITE)
	home.ZIndex = 4
	Kit.stroke(home, Kit.INK, 0, 2)
	local homeName = Kit.text(tableBack, 0, baseY - 13, baseX - 10, 26, 22, WHITE)
	homeName.TextXAlignment = Enum.TextXAlignment.Right
	homeName.ZIndex = 4
	homeName.Text = "BASE"
	local tableBar = Kit.header(tableBack, 560, 38, 28)
	tableBar.bar.ZIndex = 5
	tableBar.time.Position, tableBar.time.Size = UDim2.fromOffset(386, 0), UDim2.fromOffset(160, 38)
	-- Along the bottom, when there is something that everybody in the hall has to know.
	local tableNews = Kit.frame(tableBack, 0, 274, 560, 46, Kit.INK, 0.08)
	tableNews.Name = "News"
	tableNews.ZIndex = 5
	tableNews.Visible = false
	local newsTitle = text(tableNews, 14, 0, 330, 46, 32, WHITE)
	local newsText = text(tableNews, 316, 0, 230, 46, 40, RED)
	newsText.TextXAlignment = Enum.TextXAlignment.Right
	-- And the missiles take all of it.
	local tableTime = text(tableBack, 12, 228, 220, 86, 86, WHITE)
	tableTime.Name = "LaunchTime"
	tableTime.ZIndex = 5
	tableTime.Visible = false

	local ladderGui = sign(roof:WaitForChild("LadderSign") :: BasePart, 250, 70, 30, AMBER, "ROOF >")

	-- Roof panel: whether anybody can hear us
	local panelGui = screen(roof:WaitForChild("PanelScreen") :: BasePart, 80)
	local panelBack = Kit.backing(panelGui, 480, 400)
	local panelBar = Kit.header(panelBack, 480, 46, 29)
	panelBar.title.Text = "THE LINE TO COMMAND"
	local panelLine = centered(panelBack, 0, 150, 480, 80, 60, GREEN)

	-- Server room: the last switch
	local serverRoom = room:WaitForChild("ServerRoom")
	local doorGui = sign(serverRoom:WaitForChild("DoorSign") :: BasePart, 400, 70, 34, WHITE, "SERVER ROOM")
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
		local hunt = read("Hunt")
		local isDead = hunt ~= nil and hunt.silent == true
		panelBar.bar.BackgroundColor3 = if isDead then RED else GREEN
		panelLine.Text = if isDead then "NO SIGNAL" else "LINE OPEN"
		panelLine.TextColor3 = if isDead then RED else GREEN
	end

	-- How far EON has the world. The table and the wall are given the same.
	local readWorld = WarMap.reader(round)
	local world, silo = readWorld()
	local worldAt = -math.huge
	local goneAt: number? = nil
	-- What of the missiles is on the screens, and the seconds until they leave: below zero
	-- once they have.
	local function readSilo(now: number): (string?, number)
		if not silo or silo.stage ~= "Gone" then
			goneAt = nil
			return if silo then silo.stage else nil, if silo then (tonumber(silo.launchAt) or now) - now else 0
		end
		local since = now - (goneAt or now)
		goneAt = goneAt or now
		return if since < GONE_SECONDS then "Gone" else nil, -since
	end

	local function drawTable(state: string, stage: string?, left: number, now: number)
		local isFight, isLaunch = RoundState.isFight(state), stage == "Count" or stage == "Gone"
		local percent = math.round(world.held / #WorldWar.ORDER * 100)
		local isLost = state == "Result" and round:GetAttribute("Outcome") ~= "Win"
		tableBar.bar.BackgroundColor3 = if isFight or isLaunch or isLost then RED else DIM
		tableBar.title.Text = if stage == "Gone" then "MISSILES AWAY" elseif isLaunch then "MISSILE LAUNCH" elseif isFight then "HUNTING EON" elseif isLost then "NO CONTACT" else "ALL QUIET"
		tableBar.time.Text = if isLaunch then "" else `EON {percent}%`
		tableLand.paint(world)
		tableTime.Visible = isLaunch
		if isLaunch then
			tableTime.Text = clock(left)
			tableAttacks.move({}, now)
			if stage == "Gone" then
				tableMissiles.move(WorldWar.launch(0), -left)
			else
				tableMissiles.move(WorldWar.launch(left))
			end
		else
			tableMissiles.hide()
			tableAttacks.move(world.attacks, now)
		end
		-- The phone first: it does not wait.
		local call = read("HuntOrder")
		local isCall = call ~= nil and call.line ~= nil
		if isCall then
			newsTitle.Text, newsText.Text, newsText.TextColor3 = `INCOMING   {HuntOrder.time(call.hour)}`, `LINE {call.line}`, AMBER
		elseif stage == "Open" then
			newsTitle.Text, newsText.Text, newsText.TextColor3 = "SILO 07", "OPEN", RED
		end
		tableNews.Visible = not isLaunch and (isCall or stage == "Open")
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
		wall:setWorld(world, progress ~= nil)
		wall.caption.Text = if ownedCount > 0 and not progress
			then `SYSTEMS DOWN: {ownedCount}`
			elseif strikes ~= "" and strikes ~= "[]" then "SYSTEM UNDER ATTACK"
			elseif world.held > 0 then `EON: {world.held} OF {#WorldWar.ORDER} REGIONS`
			else "GRID LOAD NORMAL"
		wall.caption.TextColor3 = if world.held > 0 or ownedCount > 0 or (strikes ~= "" and strikes ~= "[]") then RED else CYAN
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
		-- The core: the main switch on the last night, and the launch while it counts.
		local isSwitch = state == "Switch"
		local launch = if isSwitch then nil else read("Silo")
		local isCount = launch ~= nil and launch.stage == "Count" and type(launch.launchAt) == "number"
		coreBar.bar.BackgroundColor3 = if isSwitch or isCount then RED else DIM
		coreBar.title.Text = if isCount then "LAUNCH" else "MAIN SWITCH"
		coreBar.time.Text = if isSwitch then clock(seconds) else ""
		coreText.Text = if isSwitch
			then "HOLD IT DOWN.\nEVERYTHING GOES OFF."
			elseif isCount then clock(launch.launchAt - Workspace:GetServerTimeNow())
			else "LOCKED"
		coreText.TextSize = if isCount then 130 else 44
		coreText.TextColor3 = if isCount then RED elseif isSwitch then WHITE else DIM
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
		for _, s in stations do
			s.sign.Enabled = inBase
			for _, gui in s.idle.guis do
				gui.Enabled = inBase
			end
			s.idle.paint(if owned[s.info.name] and not isFight then RED else s.info.color)
		end
		if inBase then
			local now = Workspace:GetServerTimeNow()
			if os.clock() - worldAt >= WORLD_TICK then
				worldAt = os.clock()
				world, silo = readWorld()
			end
			local stage, left = readSilo(now)
			wall:setLaunch(stage, left)
			drawTable(state, stage, left, now)
			wall:moveAttacks(world.attacks, now)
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
				worldAt = -math.huge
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
