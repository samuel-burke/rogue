--!strict
-- The map wall: system levels on the left, the world in the middle, status on
-- the right. The map is built once and only recoloured after that. How far EON has
-- each region is worked out in shared/WorldWar.luau, as on the command table.
--
-- On a hunting day another page lies over all of it (HuntWall.luau). When the missiles
-- are counting down that is all there is on the wall, whatever was on it before.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WorldMap = require(ReplicatedStorage.Shared.WorldMap)
local WorldWar = require(ReplicatedStorage.Shared.WorldWar)
local Kit = require(script.Parent.ScreenKit)
local WarMap = require(script.Parent.WarMap)

-- The design is 1680 x 480, stretched over the wall.
local W, H = 1680, 480

-- The lines round the land. The colour in it is WarMap.luau's.
local SHORE, SHORE_EON = Color3.fromRGB(58, 150, 184), Color3.fromRGB(255, 92, 74)
local WIRE, WIRE_EON = Color3.fromRGB(45, 130, 165), Color3.fromRGB(150, 40, 30)
local PITCH = 8

-- With a light on them.
local CITIES = {
	"New York", "Los Angeles", "Sao Paulo", "London", "Lagos", "Cairo",
	"Moscow", "Delhi", "Beijing", "Tokyo", "Sydney", "Cape Town",
}
local LINKS = {
	{ 1, 2 }, { 1, 4 }, { 1, 3 }, { 4, 7 }, { 4, 6 }, { 6, 8 }, { 5, 6 },
	{ 5, 12 }, { 3, 5 }, { 7, 9 }, { 8, 9 }, { 9, 10 }, { 10, 11 }, { 8, 11 },
}

local WAVE_X, WAVE_Y, WAVE_POINTS, WAVE_FRAMES = 1262, 378, 49, 24

-- Where a picture goes when one is shown (WallScenes.luau): over the world, and
-- clear of the columns, the clock and the news line (StoryScreens.luau).
local FEED_X, FEED_Y, FEED_W, FEED_H = 455, 14, 780, 402

-- The missiles: over the page of the hunt (6) and a picture (8). The world moves to the
-- right, and the time is as big as the wall is high, to be read from the far end.
local LAUNCH_LAYER, LAUNCH_SHIFT = 10, 424

local MapWall = {}
MapWall.FeedSize = Vector2.new(FEED_W, FEED_H)

-- Set by the wall once it is up.
local openFeed: (() -> Frame)? = nil
local closeFeed: (() -> ())? = nil
local huntPage: Frame? = nil

-- Puts the world away and returns an empty frame in its place, or nil when there
-- is no wall yet. One at a time: a second call throws the first one out.
function MapWall.openFeed(): Frame?
	return if openFeed then openFeed() else nil
end

-- Brings the world back, with whatever it has changed to since.
function MapWall.closeFeed()
	if closeFeed then
		closeFeed()
	end
end

-- An empty page as big as the wall, over everything but a picture. Nil until the
-- wall is up. Whoever draws on it says when it shows.
function MapWall.huntPage(): Frame?
	return huntPage
end

export type Wall = {
	gui: SurfaceGui,
	title: TextLabel,
	clock: TextLabel,
	note: TextLabel,
	eon: TextLabel,
	crew: TextLabel,
	caption: TextLabel,
	setStatus: (self: Wall, color: Color3, isAlarm: boolean) -> (),
	setSystem: (self: Wall, index: number, percent: number) -> (),
	setWorld: (self: Wall, world: WorldWar.World, isFight: boolean) -> (),
	-- The attacks move. Only while the world is seen.
	moveAttacks: (self: Wall, attacks: { WorldWar.Attack }, now: number) -> (),
	-- The missiles. `left` is until they leave, and below zero since they left.
	setLaunch: (self: Wall, stage: string?, left: number) -> (),
	animate: (self: Wall) -> (),
}

-- Every waveform pose is made once, so animating it creates nothing.
local function waveFrames(isJagged: boolean): { { Path2DControlPoint } }
	local random = Random.new(3)
	local frames = {}
	for frame = 1, WAVE_FRAMES do
		local points = {}
		for index = 0, WAVE_POINTS - 1 do
			local x = WAVE_X + index * 8
			local y
			if isJagged then
				local envelope = math.sin(math.pi * index / (WAVE_POINTS - 1))
				y = WAVE_Y + (if index % 2 == 0 then 1 else -1) * random:NextNumber(5, 42) * envelope
			else
				y = WAVE_Y + math.sin(index * 0.7 + frame / WAVE_FRAMES * math.pi * 2) * 14
			end
			table.insert(points, Path2DControlPoint.new(UDim2.fromOffset(x, y)))
		end
		frames[frame] = points
	end
	return frames
end

-- Minutes and seconds in lit bars, 280 high. Roblox draws no letter higher than 100, and
-- this has to be read from the far end of the hall.
--
-- The bars of a number: top, two on the left, two on the right, middle, bottom.
local BARS = { [0] = "1111101", "0001100", "1011011", "1001111", "0101110", "1100111", "1110111", "1001100", "1111111", "1101111" }
local function bigClock(parent: Instance, x: number, y: number): (seconds: number) -> ()
	local wide, high, thick, gap = 150, 280, 32, 4
	local half = high / 2
	local holder = Kit.frame(parent, x, y, 760, high, Kit.BACK, 1)
	holder.Name = "LaunchTime"
	local spots = {
		{ thick, 0, wide - thick * 2, thick },
		{ 0, thick / 2, thick, half - thick / 2 - gap / 2 },
		{ 0, half + gap / 2, thick, half - thick / 2 - gap / 2 },
		{ wide - thick, thick / 2, thick, half - thick / 2 - gap / 2 },
		{ wide - thick, half + gap / 2, thick, half - thick / 2 - gap / 2 },
		{ thick, half - thick / 2, wide - thick * 2, thick },
		{ thick, high - thick, wide - thick * 2, thick },
	}
	local digits: { { Frame } } = {}
	for index, left in { 0, 184, 412, 596 } do
		local bars = {}
		for bar, spot in spots do
			bars[bar] = Kit.frame(holder, left + spot[1] + (if spot[3] > thick then gap else 0), spot[2], spot[3] - (if spot[3] > thick then gap * 2 else 0), spot[4], Kit.WHITE)
		end
		digits[index] = bars
	end
	for _, share in { 0.3, 0.7 } do
		Kit.frame(holder, 357, high * share - 16, 32, 32, Kit.WHITE)
	end
	local shown = -1
	return function(seconds: number)
		if seconds == shown then
			return
		end
		shown = seconds
		local minutes, rest = math.min(seconds // 60, 99), seconds % 60
		for index, digit in { minutes // 10, minutes % 10, rest // 10, rest % 10 } do
			for bar, item in digits[index] do
				item.BackgroundTransparency = if string.sub(BARS[digit], bar, bar) == "1" then 0 else 0.94
			end
		end
	end
end

function MapWall.new(target: BasePart): Wall
	local gui = Kit.screen(target, 30)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(W, H)

	local back = Kit.frame(gui, 0, 0, W, H, Kit.BACK)
	Kit.grid(back, W, H, 120, Kit.CYAN)

	-- Left column
	Kit.text(back, 35, 24, 420, 42, 40, Kit.WHITE).Text = "WORLD SYSTEMS"
	local systems = {}
	for index, info in Config.Stations do
		local y = 102 + (index - 1) * 73
		local name = Kit.text(back, 35, y, 260, 30, 32, info.color)
		name.Text = info.name
		local value = Kit.text(back, 295, y, 130, 30, 32, info.color)
		value.TextXAlignment = Enum.TextXAlignment.Right
		local track = Kit.frame(back, 35, y + 34, 390, 11, info.color, 0.82)
		local fill = Kit.frame(track, 0, 0, 390, 11, info.color)
		systems[index] = { info = info, name = name, value = value, track = track, fill = fill, percent = -1 }
	end

	-- The world
	local fillLayer = Kit.layer(back, W, H, 2)
	local lineLayer = Kit.layer(back, W, H, 3)
	local linkLayer = Kit.layer(back, W, H, 4)
	local nodeLayer = Kit.layer(back, W, H, 5)
	local warLayer = Kit.layer(back, W, H, 5)
	local world = { fillLayer, lineLayer, linkLayer, nodeLayer, warLayer }
	local here: WarMap.Place = { left = 0, top = 0, scale = 1 }
	local land = WarMap.land(fillLayer, here, PITCH, 1)
	local shores: { [string]: { paths: { Path2D }, isEon: boolean } } = {}
	for _, region in WorldMap do
		local paths = {}
		for _, points in region.paths do
			table.insert(paths, Kit.path(lineLayer, points, SHORE, 1.5))
		end
		shores[region.name] = { paths = paths, isEon = false }
	end

	local function disc(x: number, y: number, radius: number, color: Color3, transparency: number): Frame
		local f = Kit.frame(nodeLayer, x - radius, y - radius, radius * 2, radius * 2, color, transparency)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = f
		return f
	end
	local nodes = {}
	for index, name in CITIES do
		local city = WorldWar.city(name)
		local ring = disc(city.x, city.y, 7, Kit.BACK, 0.3)
		nodes[index] = {
			city = city,
			isEon = false,
			ring = Kit.stroke(ring, Kit.CYAN, 0, 2),
			dot = disc(city.x, city.y, 3.5, Kit.WHITE, 0),
		}
	end
	local links = {}
	for index, link in LINKS do
		local a, b = nodes[link[1]].city, nodes[link[2]].city
		links[index] = Kit.path(linkLayer, { a.x, a.y, b.x, b.y }, WIRE, 1.5)
	end
	-- This place: the one square on the map.
	local home = Kit.frame(nodeLayer, WorldWar.BASE.x - 6, WorldWar.BASE.y - 6, 12, 12, Kit.WHITE)
	Kit.stroke(home, Kit.INK, 0, 3)
	local attacks = WarMap.attacks(warLayer, here, 26, 1236)
	local missiles = WarMap.missiles(warLayer, here, 4)

	-- Room for a picture.
	local feed: Frame? = nil
	local isLaunch = false
	local function showWorld()
		for index, layer in world do
			-- The wires between the cities would be in the way of the missiles.
			layer.Visible = if layer == linkLayer then not isLaunch and not feed else isLaunch or not feed
			layer.Position = UDim2.fromOffset(if isLaunch then LAUNCH_SHIFT else 0, 0)
			layer.ZIndex = math.min(index + 1, 5) + (if isLaunch then LAUNCH_LAYER else 0)
		end
	end
	showWorld()
	local function clearFeed()
		if feed then
			feed:Destroy()
			feed = nil
		end
		showWorld()
	end
	closeFeed = clearFeed
	openFeed = function(): Frame
		clearFeed()
		local new = Kit.frame(back, FEED_X, FEED_Y, FEED_W, FEED_H, Kit.BACK)
		new.Name = "Feed"
		new.ZIndex = 8
		new.ClipsDescendants = true
		feed = new
		showWorld()
		return new
	end

	-- Right column
	local box = Kit.frame(back, 1260, 30, 385, 138, Kit.CYAN, 0.88)
	local boxLine = Kit.stroke(box, Kit.CYAN, 0.6)
	local title = Kit.centered(box, 10, 10, 365, 40, 30, Kit.DIM)
	Kit.fit(title)
	local clock = Kit.centered(box, 10, 56, 365, 72, 54, Kit.GREEN)
	Kit.fit(clock)
	local eon = Kit.text(back, 1260, 182, 385, 34, 32, Kit.RED)
	local note = Kit.text(back, 1260, 184, 385, 146, 30, Kit.WHITE)
	note.FontFace = Kit.MEDIUM
	note.TextYAlignment = Enum.TextYAlignment.Top
	Kit.fit(note)
	local crew = Kit.text(back, 1260, 266, 385, 62, 28, Kit.DIM)
	crew.FontFace = Kit.MEDIUM
	local caption = Kit.text(back, 1260, 430, 385, 34, 30, Kit.CYAN)

	local calm, jagged = waveFrames(false), waveFrames(true)
	local wave = Instance.new("Path2D")
	wave.Color3 = Kit.CYAN
	wave.Thickness = 2.5
	wave:SetControlPoints(calm[1])
	local waveLayer = Kit.layer(back, W, H, 3)
	wave.Parent = waveLayer

	local page = Kit.frame(back, 0, 0, W, H, Kit.BACK)
	page.Name = "Hunt"
	page.ZIndex = 6
	page.Visible = false
	page.ClipsDescendants = true
	huntPage = page

	-- The missiles.
	local open = Kit.frame(back, 30, 443, 226, 34, Kit.RED)
	open.Name = "SiloOpen"
	open.ZIndex = 9
	open.Visible = false
	local openText = Kit.centered(open, 0, 0, 226, 34, 30, Kit.INK)
	openText.FontFace = Kit.WALL
	openText.Text = "SILO 07 OPEN"
	local launch = Kit.frame(back, 0, 0, W, H, Kit.BACK)
	launch.Name = "Launch"
	launch.ZIndex = LAUNCH_LAYER
	launch.Visible = false
	Kit.frame(launch, 0, 0, W, 10, Kit.RED)
	Kit.frame(launch, 0, H - 10, W, 10, Kit.RED)
	local launchTitle = Kit.text(launch, 48, 30, 780, 100, 100, Kit.RED)
	launchTitle.FontFace = Kit.WALL
	Kit.fit(launchTitle)
	local launchTime = bigClock(launch, 52, 152)

	local isDark = false
	local pose = 0
	local statusKey = ""

	local wall = {
		gui = gui,
		title = title,
		clock = clock,
		note = note,
		eon = eon,
		crew = crew,
		caption = caption,
	}

	function wall.setStatus(_: any, color: Color3, isAlarm: boolean)
		local key = `{color:ToHex()}{isAlarm}`
		if key == statusKey then
			return
		end
		statusKey = key
		box.BackgroundColor3 = if isAlarm then color else Kit.CYAN
		box.BackgroundTransparency = if isAlarm then 0 else 0.88
		boxLine.Color = if isAlarm then color else Kit.CYAN
		title.TextColor3 = if isAlarm then Kit.INK else Kit.DIM
		clock.TextColor3 = if isAlarm then Kit.INK else color
	end

	-- Below zero means EON has it.
	function wall.setSystem(_: any, index: number, percent: number)
		local s = systems[index]
		if s.percent == percent then
			return
		end
		s.percent = percent
		local color = if percent < 60 then Kit.RED else s.info.color
		s.name.TextColor3 = color
		s.value.TextColor3 = color
		s.value.Text = if percent < 0 then "EON" else `{percent}%`
		s.track.BackgroundColor3 = color
		s.fill.BackgroundColor3 = color
		s.fill.Size = UDim2.fromOffset(if percent < 0 then 390 else 390 * percent / 100, 11)
	end

	function wall.setWorld(_: any, now: WorldWar.World, isFight: boolean)
		if isDark ~= isFight then
			isDark = isFight
			wave.Color3 = if isDark then Kit.RED else Kit.CYAN
			wave:SetControlPoints((if isDark then jagged else calm)[1])
		end
		if page.Visible and not isLaunch then
			return
		end
		land.paint(now)
		for name, shore in shores do
			local isEon = now.regions[name].state == "Eon"
			if shore.isEon ~= isEon then
				shore.isEon = isEon
				for _, path in shore.paths do
					path.Color3 = if isEon then SHORE_EON else SHORE
					path.ZIndex = if isEon then 2 else 1
				end
			end
		end
		for _, node in nodes do
			local isEon = now.regions[node.city.region].state == "Eon"
			if node.isEon ~= isEon then
				node.isEon = isEon
				node.ring.Color = if isEon then Kit.RED else Kit.CYAN
			end
		end
		for index, link in LINKS do
			local color = if nodes[link[1]].isEon or nodes[link[2]].isEon then WIRE_EON else WIRE
			if links[index].Color3 ~= color then
				links[index].Color3 = color
			end
		end
	end

	function wall.moveAttacks(_: any, list: { WorldWar.Attack }, now: number)
		if not page.Visible and not isLaunch and not feed then
			attacks.move(list, now)
		end
	end

	function wall.setLaunch(_: any, stage: string?, left: number)
		open.Visible = stage == "Open"
		local isNow = stage == "Count" or stage == "Gone"
		if isNow ~= isLaunch then
			isLaunch = isNow
			launch.Visible = isNow
			attacks.move({}, 0)
			if not isNow then
				missiles.hide()
			end
			showWorld()
		end
		if isNow then
			launchTitle.Text = if stage == "Gone" then "MISSILES AWAY" else "MISSILE LAUNCH"
			launchTime(math.max(0, math.ceil(left)))
			if stage == "Gone" then
				missiles.move(WorldWar.launch(0), -left)
			else
				missiles.move(WorldWar.launch(left))
			end
		end
	end

	function wall.animate(_: any)
		if page.Visible or isLaunch then
			return
		end
		pose = pose % WAVE_FRAMES + 1
		wave:SetControlPoints((if isDark then jagged else calm)[pose])
	end

	return wall :: any
end

return MapWall
