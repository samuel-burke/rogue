--!strict
-- The map wall: system levels on the left, the world in the middle, status on
-- the right. The map is built once and only recoloured after that.
--
-- In the bigger base the wave at the bottom right gives way, in an assault, to
-- the base itself seen from the side: the rooms EON is going for are lit.
--
-- On a hunting day another page lies over all of it (HuntWall.luau).

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Base = require(ReplicatedStorage.Shared.Base)
local Config = require(ReplicatedStorage.Shared.Config)
local WorldMap = require(ReplicatedStorage.Shared.WorldMap)
local Kit = require(script.Parent.ScreenKit)

-- The design is 1680 x 480, stretched over the wall.
local W, H = 1680, 480

local FILL = Color3.fromRGB(8, 43, 61)
local FILL_DIM = Color3.fromRGB(82, 18, 10)
local FILL_DARK = Color3.fromRGB(150, 12, 8)

-- The order regions go out in as an attack goes on. The rest hold out.
local DARK_ORDER = {
	"Western Europe", "Eastern Asia", "Northern Europe", "United States", "Southern Europe", "Western Asia",
	"India", "Northern Africa", "Eastern Europe", "South-Eastern Asia", "Brazil", "Western Africa",
	"China", "Russia", "Central America", "Middle Africa",
}
local DIM_ORDER = { "Southern Asia", "South America", "Central Asia", "Eastern Africa", "Caribbean", "Canada", "Southern Africa" }

-- name = x, y, and whether it stays up during an attack.
local CITIES: { { any } } = {
	{ "New York", 683, 189, false },
	{ "Los Angeles", 587, 206, false },
	{ "Sao Paulo", 743, 335, true },
	{ "London", 844, 160, false },
	{ "Lagos", 851, 269, true },
	{ "Cairo", 912, 216, false },
	{ "Moscow", 926, 147, false },
	{ "Delhi", 1012, 219, false },
	{ "Beijing", 1097, 191, false },
	{ "Tokyo", 1148, 202, false },
	{ "Sydney", 1173, 360, true },
	{ "Cape Town", 884, 360, true },
}
local LINKS = {
	{ 1, 2 }, { 1, 4 }, { 1, 3 }, { 4, 7 }, { 4, 6 }, { 6, 8 }, { 5, 6 },
	{ 5, 12 }, { 3, 5 }, { 7, 9 }, { 8, 9 }, { 9, 10 }, { 10, 11 }, { 8, 11 },
}

local WAVE_X, WAVE_Y, WAVE_POINTS, WAVE_FRAMES = 1262, 378, 49, 24

-- Where a picture goes when one is shown (WallScenes.luau): over the world, and
-- clear of the columns, the clock and the news line (StoryScreens.luau).
local FEED_X, FEED_Y, FEED_W, FEED_H = 455, 14, 780, 402

-- The base in three rows, as it stands: x, y, width and height, letter size.
-- Under the one line of the note, over the caption.
local ROOMS: { [Base.Area]: { number } } = {
	CONTROL = { 1454, 260, 191, 48, 28 },
	COMMAND = { 1260, 312, 385, 48, 28 },
	FOOD = { 1260, 364, 93, 56, 21 },
	COOLING = { 1357, 364, 94, 56, 21 },
	WATER = { 1455, 364, 93, 56, 21 },
	POWER = { 1552, 364, 93, 56, 21 },
}
local LIT = Color3.fromRGB(205, 28, 20)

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
	-- progress is nil when the world is fine, else 0 to 1 through an attack.
	setAttack: (self: Wall, progress: number?) -> number,
	animate: (self: Wall) -> (),
	-- The rooms EON is going for. None puts the picture away.
	setFronts: (self: Wall, areas: { string }) -> (),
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
	local regions: { [string]: { fills: { Frame }, paths: { Path2D }, level: number } } = {}
	for _, region in WorldMap do
		local fills, paths = {}, {}
		for _, box in region.fills do
			table.insert(fills, Kit.frame(fillLayer, box[1], box[2], box[3], box[4], FILL))
		end
		for _, points in region.paths do
			table.insert(paths, Kit.path(lineLayer, points, Kit.CYAN, 1.5))
		end
		regions[region.name] = { fills = fills, paths = paths, level = 0 }
	end

	local linkLayer = Kit.layer(back, W, H, 4)
	local links = {}
	for index, link in LINKS do
		local a, b = CITIES[link[1]], CITIES[link[2]]
		links[index] = Kit.path(linkLayer, { a[2], a[3], b[2], b[3] }, Color3.fromRGB(45, 130, 165), 1.5)
	end
	local nodeLayer = Kit.layer(back, W, H, 5)
	local function disc(x: number, y: number, radius: number, color: Color3, transparency: number): Frame
		local f = Kit.frame(nodeLayer, x - radius, y - radius, radius * 2, radius * 2, color, transparency)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = f
		return f
	end
	local nodes = {}
	for index, city in CITIES do
		local halo = disc(city[2], city[3], 15, Kit.RED, 1)
		local haloLine = Kit.stroke(halo, Kit.RED, 0.5, 2)
		haloLine.Enabled = false
		local ring = disc(city[2], city[3], 8, Kit.BACK, 0.3)
		nodes[index] = {
			stays = city[4],
			halo = haloLine,
			ring = Kit.stroke(ring, Kit.GREEN, 0, 2),
			dot = disc(city[2], city[3], 3.5, Kit.GREEN, 0),
		}
	end

	-- Room for a picture.
	local feed: Frame? = nil
	local world = { fillLayer, lineLayer, linkLayer, nodeLayer }
	local function clearFeed()
		if feed then
			feed:Destroy()
			feed = nil
		end
		for _, layer in world do
			layer.Visible = true
		end
	end
	closeFeed = clearFeed
	openFeed = function(): Frame
		clearFeed()
		for _, layer in world do
			layer.Visible = false
		end
		local new = Kit.frame(back, FEED_X, FEED_Y, FEED_W, FEED_H, Kit.BACK)
		new.Name = "Feed"
		new.ZIndex = 8
		new.ClipsDescendants = true
		feed = new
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

	local isDark = false
	local darkCount, dimCount = -1, -1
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

	local function paint(name: string, level: number)
		local region = regions[name]
		if not region or region.level == level then
			return
		end
		region.level = level
		for _, f in region.fills do
			f.BackgroundColor3 = if level == 2 then FILL_DARK elseif level == 1 then FILL_DIM else FILL
		end
		for _, path in region.paths do
			path.Color3 = if level > 0 or isDark then Kit.RED else Kit.CYAN
			path.ZIndex = 1 + level
		end
	end

	function wall.setAttack(_: any, progress: number?): number
		local dark = if progress then math.min(#DARK_ORDER, 3 + math.floor(progress * 18)) else 0
		local dim = if progress then math.min(#DIM_ORDER, 2 + math.floor(progress * 9)) else 0
		if dark == darkCount and dim == dimCount then
			return dark
		end
		darkCount, dimCount = dark, dim

		local nowDark = progress ~= nil
		if nowDark ~= isDark then
			isDark = nowDark
			for _, region in regions do
				for _, path in region.paths do
					path.Color3 = if isDark then Kit.RED else Kit.CYAN
				end
			end
			for _, link in links do
				link.Color3 = if isDark then Color3.fromRGB(150, 40, 30) else Color3.fromRGB(45, 130, 165)
			end
			for _, node in nodes do
				local isBad = isDark and not node.stays
				local color = if isBad then Kit.RED else Kit.GREEN
				node.ring.Color = color
				node.dot.BackgroundColor3 = if isBad then Color3.fromRGB(255, 210, 195) else color
				node.halo.Enabled = isBad
			end
			wave.Color3 = if isDark then Kit.RED else Kit.CYAN
			wave:SetControlPoints((if isDark then jagged else calm)[1])
		end
		for index, name in DARK_ORDER do
			paint(name, if index <= dark then 2 else 0)
		end
		for index, name in DIM_ORDER do
			paint(name, if index <= dim then 1 else 0)
		end
		return dark
	end

	function wall.animate(_: any)
		if page.Visible then
			return
		end
		pose = pose % WAVE_FRAMES + 1
		wave:SetControlPoints((if isDark then jagged else calm)[pose])
	end

	local plan: Frame? = nil
	local rooms: { [string]: { frame: Frame, label: TextLabel } } = {}
	if Config.BiggerBase then
		local layer = Kit.layer(back, W, H, 3)
		layer.Name = "Fronts"
		layer.Visible = false
		Kit.text(layer, 1260, 222, 385, 34, 28, Kit.WHITE).Text = "EON IS GOING FOR"
		for area, spot in ROOMS do
			local f = Kit.frame(layer, spot[1], spot[2], spot[3], spot[4], Kit.ROW)
			f.Name = area
			local label = Kit.centered(f, 3, 0, spot[3] - 6, spot[4], spot[5], Kit.DIM)
			label.Text = area
			label.TextWrapped = false
			Kit.fit(label)
			rooms[area] = { frame = f, label = label }
		end
		plan = layer
	end

	function wall.setFronts(_: any, areas: { string })
		local count = 0
		for area, one in rooms do
			local isLit = table.find(areas, area) ~= nil
			count += if isLit then 1 else 0
			one.frame.BackgroundColor3 = if isLit then LIT else Kit.ROW
			one.label.TextColor3 = if isLit then Kit.WHITE else Kit.DIM
		end
		if plan then
			plan.Visible = count > 0
			waveLayer.Visible = count == 0
		end
	end

	if Config.BiggerBase then
		local round = ReplicatedStorage:WaitForChild("Round")
		local function read()
			local areas: { string } = {}
			-- In a case the note above it needs the room.
			if round:GetAttribute("State") == "Assault" then
				local ok, list = pcall(function()
					return HttpService:JSONDecode(round:GetAttribute("Fronts") :: string)
				end)
				if ok and type(list) == "table" then
					areas = list :: any
				end
			end
			wall:setFronts(areas)
		end
		round:GetAttributeChangedSignal("Fronts"):Connect(read)
		round:GetAttributeChangedSignal("State"):Connect(read)
		read()
	end

	return wall :: any
end

return MapWall
