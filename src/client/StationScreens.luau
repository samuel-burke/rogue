--!strict
-- What the three monitors of a desk show while nothing is wrong. Working screens, as on
-- a real one: thin lines, small print, numbers that belong to the place, and most of the
-- glass dark. Samuel, Dec 24: "The silo computer in the office" looked like Roblox. It
-- had six targets, a striped gate and the word SAFE.
--
-- Drawn once. What stands for the state of the system takes the colour the game gives it
-- (`paint`): its own, or red when EON has it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.ScreenKit)

export type Idle = {
	guis: { SurfaceGui },
	paint: (color: Color3) -> (),
}

local WHITE, DIM = Kit.WHITE, Kit.DIM
local FAINT = Color3.fromRGB(44, 58, 68)
local AMBER = Color3.fromRGB(214, 160, 74)
local GLASS = Color3.fromRGB(5, 9, 12)
local CENTRE, RIGHT = Enum.TextXAlignment.Center, Enum.TextXAlignment.Right

local StationScreens = {}

type Page = {
	back: Frame,
	w: number,
	-- Text. `tone` nil is the system's own colour, which changes with it.
	say: (x: number, y: number, w: number, size: number, words: string, tone: Color3?, side: Enum.TextXAlignment?) -> TextLabel,
	box: (x: number, y: number, w: number, h: number, tone: Color3?, clear: number?) -> Frame,
	line: (points: { number }, wide: number, tone: Color3?) -> Path2D,
	ring: (x: number, y: number, radius: number, tone: Color3?, wide: number) -> Frame,
}

type Draw = (page: Page) -> ()
type Three = { left: Draw, middle: Draw, right: Draw, names: { string } }

-- A wandering line, the same each time for the same seed.
local function wander(seed: number, x: number, y: number, w: number, h: number, steps: number, jump: number): { number }
	local random = Random.new(seed)
	local points = {}
	local at = 0.5
	for index = 0, steps do
		at = math.clamp(at + random:NextNumber(-jump, jump), 0.06, 0.94)
		table.insert(points, x + index * w / steps)
		table.insert(points, y + at * h)
	end
	return points
end

-- Rows of name, number and a word, with a hairline between.
local function rows(page: Page, top: number, tall: number, size: number, list: { { string } }, odd: number?)
	for index, row in list do
		local y = top + (index - 1) * tall
		local isOdd = index == odd
		page.say(16, y, page.w * 0.5, size, row[1], if isOdd then AMBER else WHITE)
		page.say(page.w * 0.42, y, page.w * 0.3, size, row[2], if isOdd then AMBER else DIM, RIGHT)
		page.say(page.w * 0.72, y, page.w * 0.28 - 16, size, row[3], if isOdd then AMBER else nil, RIGHT)
		if index < #list then
			page.box(16, y + tall - 4, page.w - 32, 1, FAINT)
		end
	end
end

local DESKS: { [string]: Three } = {}

-- SILOS: ten launch sites in a table, one of them cut open, and the count of keys.
DESKS.SILOS = {
	names = { "FLIGHT STATUS", "LF 07  CLOSED, ON ALERT", "LAUNCH CONTROL" },
	left = function(page)
		page.say(16, 50, 60, 15, "SITE", DIM)
		page.say(84, 50, 70, 15, "DOOR", DIM)
		page.say(164, 50, 70, 15, "TEMP F", DIM, RIGHT)
		page.say(244, 50, 80, 15, "STATE", DIM, RIGHT)
		for index = 1, 10 do
			local y = 70 + (index - 1) * 24
			local isDown = index == 4
			local tone = if isDown then AMBER else WHITE
			page.say(16, y, 60, 18, string.format("LF %02d", index), tone)
			page.say(84, y, 70, 18, "SHUT", tone)
			page.say(164, y, 70, 18, string.format("%.1f", 68.2 + (index * 37 % 11) / 10), tone, RIGHT)
			page.say(244, y, 80, 18, if isDown then "SERVICE" else "ALERT", if isDown then AMBER else nil, RIGHT)
		end
	end,
	middle = function(page)
		-- The silo from the side, in lines only.
		local x, top, floor = 196, 92, 366
		page.line({ 20, top, x - 62, top }, 2, DIM)
		page.line({ x + 62, top, 372, top }, 2, DIM)
		page.line({ x - 50, top, x - 50, floor, x + 50, floor, x + 50, top }, 3, WHITE)
		page.line({ x - 40, top + 14, x - 40, floor - 10, x + 40, floor - 10, x + 40, top + 14 }, 1, DIM)
		-- The door that rolls over it.
		page.box(x - 66, top - 16, 132, 14, nil, 0.15)
		page.line({ x - 130, top - 1, x + 130, top - 1 }, 1, FAINT)
		-- What stands in it.
		page.line({ x, top + 26, x - 9, top + 44, x - 15, top + 66, x - 15, top + 118, x - 22, top + 130, x - 22, floor - 40, x + 22, floor - 40, x + 22, top + 130, x + 15, top + 118, x + 15, top + 66, x + 9, top + 44, x, top + 26 }, 2, nil)
		for _, y in { 66, 118, 130, 176 } do
			page.line({ x - (if y > 120 then 22 else 15), top + y, x + (if y > 120 then 22 else 15), top + y }, 1, nil)
		end
		-- The cable that feeds it, and the room beside it.
		page.line({ x + 22, top + 150, x + 40, top + 156 }, 2, AMBER)
		page.line({ x + 50, top + 60, x + 116, top + 60, x + 116, top + 130, x + 50, top + 130 }, 1, DIM)
		page.say(x + 56, top + 84, 58, 14, "EQUIP", DIM, CENTRE)
		for index = 0, 6 do
			local y = top + index * 40
			page.line({ x - 62, y, x - 54, y }, 1, DIM)
			page.say(x - 116, y - 9, 48, 13, string.format("%d ft", index * 15), DIM, RIGHT)
		end
		-- And what the desk reads from it.
		page.box(388, 60, 1, 306, FAINT)
		local facts = { { "DOOR", "LOCKED" }, { "GUIDANCE", "ALIGNED" }, { "POWER", "GRID" }, { "BATTERY", "98 %" }, { "AIR", "68.9 F" }, { "WATER IN SUMP", "0.9 ft" }, { "LAST CHECK", "02:10 Z" } }
		for index, fact in facts do
			local y = 64 + (index - 1) * 43
			page.say(402, y, 200, 14, fact[1], DIM)
			page.say(402, y + 14, 200, 22, fact[2], if index <= 2 then nil else WHITE)
		end
	end,
	right = function(page)
		page.say(16, 54, 200, 15, "KEYS IN", DIM)
		page.say(16, 68, 200, 52, "0 / 2", WHITE)
		page.say(190, 54, 134, 15, "RELEASE CODE", DIM, RIGHT)
		page.say(190, 74, 134, 26, "NOT HELD", nil, RIGHT)
		page.box(16, 130, 308, 1, FAINT)
		local steps = { "Order received", "Code checked by both", "Keys in, both desks", "Doors clear", "Turn, and hold 5 s" }
		for index, step in steps do
			local y = 142 + (index - 1) * 27
			Kit.stroke(page.box(18, y + 4, 13, 13, GLASS), DIM, 0.2, 1)
			page.say(42, y, 280, 18, step, DIM)
		end
		page.box(16, 284, 308, 1, FAINT)
		page.say(16, 291, 200, 17, "INHIBIT  ON", nil)
		page.say(190, 291, 134, 17, "02:14:07 Z", DIM, RIGHT)
	end,
}

-- POWER: the feeders, a one-line drawing of the switchyard, and how steady the grid is.
DESKS.POWER = {
	names = { "FEEDER LOAD", "SWITCHYARD  138 kV", "FREQUENCY" },
	left = function(page)
		for index, load in { 71, 64, 38, 82, 55, 47, 12 } do
			local y = 58 + (index - 1) * 36
			page.say(16, y, 70, 18, `F{index}`, WHITE)
			page.box(60, y + 8, 200, 5, FAINT)
			page.box(60, y + 8, load * 2, 5, if load > 80 then AMBER else nil)
			page.say(264, y, 60, 18, `{load} %`, if load > 80 then AMBER else DIM, RIGHT)
		end
	end,
	middle = function(page)
		for index, y in { 112, 262 } do
			page.line({ 30, y, 582, y }, 4, nil)
			page.say(30, y - 24, 120, 15, `BUS {index}`, DIM)
		end
		for index = 0, 6 do
			local x = 66 + index * 80
			page.line({ x, 112, x, 176 }, 2, WHITE)
			page.line({ x, 198, x, 330 }, 2, WHITE)
			-- A square is a breaker. A hollow one is open.
			local breaker = page.box(x - 11, 176, 22, 22, if index == 5 then GLASS else nil)
			Kit.stroke(breaker, if index == 5 then AMBER else WHITE, 0, 2)
			page.ring(x, 296, 12, DIM, 2)
			page.ring(x, 310, 12, DIM, 2)
			page.say(x - 38, 338, 76, 15, `F{index + 1}`, WHITE, CENTRE)
			page.say(x - 38, 355, 76, 14, if index == 5 then "OPEN" else `{31 + index * 7} MW`, if index == 5 then AMBER else DIM, CENTRE)
		end
	end,
	right = function(page)
		page.say(16, 56, 308, 66, "59.98", nil)
		page.say(240, 88, 84, 22, "Hz", DIM, RIGHT)
		for index = 0, 4 do
			page.box(16, 146 + index * 32, 308, 1, FAINT)
		end
		page.line(wander(5, 16, 146, 308, 128, 60, 0.12), 2, nil)
		page.say(16, 286, 200, 16, "LAST 10 MIN", DIM)
		page.say(200, 286, 124, 16, "RESERVE 340 MW", DIM, RIGHT)
	end,
}

-- WATER: the tank, the way the water goes, and what the gauges read.
DESKS.WATER = {
	names = { "TANK LEVEL", "MAIN 1 AND 2", "PRESSURE" },
	left = function(page)
		page.line({ 60, 60, 60, 292, 190, 292, 190, 60 }, 3, WHITE)
		page.box(63, 114, 125, 176, nil, 0.7)
		page.line({ 63, 114, 188, 114 }, 2, nil)
		for index = 0, 8 do
			local y = 64 + index * 28
			page.line({ 48, y, 58, y }, 1, DIM)
			if index % 2 == 0 then
				page.say(8, y - 10, 36, 15, `{(8 - index) * 3}`, DIM, RIGHT)
			end
		end
		page.say(210, 112, 114, 44, "18.6", nil)
		page.say(210, 156, 114, 17, "FEET", DIM)
		page.say(210, 214, 114, 15, "IN", DIM)
		page.say(210, 230, 114, 22, "3,360 gpm", WHITE)
		page.say(210, 258, 114, 15, "OUT", DIM)
		page.say(210, 274, 114, 22, "3,300 gpm", WHITE)
	end,
	middle = function(page)
		-- Tank, two pumps, a valve in each main.
		Kit.stroke(page.box(28, 150, 92, 118, GLASS), WHITE, 0, 2)
		page.box(29, 196, 90, 71, nil, 0.6)
		page.say(28, 274, 92, 16, "TANK", DIM, CENTRE)
		for index, y in { 130, 280 } do
			page.line({ 120, 209, 170, 209, 170, y, 226, y }, 3, nil)
			page.ring(248, y, 22, WHITE, 2)
			page.line({ 240, y - 12, 264, y, 240, y + 12, 240, y - 12 }, 2, WHITE)
			page.say(204, y + 26, 90, 15, `PUMP {index}`, DIM, CENTRE)
			page.line({ 270, y, 372, y }, 3, nil)
			page.line({ 372, y - 13, 404, y + 13, 404, y - 13, 372, y + 13, 372, y - 13 }, 2, WHITE)
			page.say(340, y + 26, 96, 15, "OPEN 62 %", DIM, CENTRE)
			page.line({ 404, y, 594, y }, 3, nil)
			page.say(470, y - 28, 124, 17, if index == 1 then "TO THE TOWN" else "TO THE BASE", WHITE, RIGHT)
		end
	end,
	right = function(page)
		rows(page, 58, 42, 20, { { "Main 1", "61", "psi" }, { "Main 2", "60", "psi" }, { "Pump 1", "73", "psi" }, { "Pump 2", "71", "psi" }, { "Filter", "9", "psi" }, { "Chlorine", "0.4", "mg/l" } })
	end,
}

-- FOOD: cold stores, how warm they have been, and what goes out next.
DESKS.FOOD = {
	names = { "STORE 3, 24 H", "COLD STORES", "NEXT OUT" },
	left = function(page)
		for index = 0, 4 do
			local y = 70 + index * 46
			page.box(52, y, 272, 1, FAINT)
			page.say(8, y - 10, 40, 15, `{4 - index * 4}`, DIM, RIGHT)
		end
		page.line(wander(9, 52, 120, 272, 70, 48, 0.14), 2, nil)
		for index = 0, 4 do
			page.say(38 + index * 66, 284, 28, 15, string.format("%02d", index * 6), DIM, CENTRE)
		end
	end,
	middle = function(page)
		page.say(16, 52, 200, 15, "STORE", DIM)
		page.say(257, 52, 184, 15, "TEMP F", DIM, RIGHT)
		page.say(420, 52, 176, 15, "STATE", DIM, RIGHT)
		rows(page, 74, 43, 24, { { "1  Grain", "57", "SEALED" }, { "2  Dry goods", "59", "SEALED" }, { "3  Meat", "-3", "COOLING" }, { "4  Milk", "39", "COOLING" }, { "5  Bread", "61", "OPEN" }, { "6  Rations", "55", "SEALED" }, { "7  Medical", "39", "SEALED" } }, 5)
	end,
	right = function(page)
		rows(page, 60, 48, 20, { { "HOLLIS", "18 t", "06:00" }, { "DEPOT", "6 t", "06:40" }, { "VARROW", "11 t", "07:15" }, { "NORTH", "9 t", "HELD" }, { "BASE", "1 t", "08:00" } }, 4)
	end,
}

-- AVIATION: the strips of who is up there, the sector, and the wind.
DESKS.AVIATION = {
	names = { "FLIGHTS", "SECTOR 4", "FIELD" },
	left = function(page)
		rows(page, 58, 42, 19, { { "CGR 118", "FL 330", "EAST" }, { "NOR 72", "FL 290", "EAST" }, { "TKL 906", "FL 350", "NORTH" }, { "MED 3", "FL 080", "LAND" }, { "CGR 41", "FL 310", "WEST" }, { "ASK 550", "FL 370", "SOUTH" } }, 4)
	end,
	middle = function(page)
		for _, radius in { 52, 104, 152 } do
			page.ring(306, 214, radius, FAINT, 2)
		end
		page.line({ 154, 214, 458, 214 }, 1, FAINT)
		page.line({ 306, 62, 306, 366 }, 1, FAINT)
		page.line({ 40, 320, 190, 262, 420, 120, 590, 70 }, 1, DIM)
		page.line({ 70, 90, 260, 190, 560, 330 }, 1, DIM)
		for index, spot in { { 236, 234 }, { 392, 138 }, { 210, 164 }, { 470, 288 }, { 318, 262 } } do
			page.box(spot[1] - 4, spot[2] - 4, 8, 8, nil)
			page.line({ spot[1], spot[2], spot[1] + 20, spot[2] - 12 }, 1, nil)
			page.say(spot[1] + 24, spot[2] - 24, 90, 15, ({ "CGR 118", "NOR 72", "TKL 906", "MED 3", "CGR 41" })[index], WHITE)
		end
	end,
	right = function(page)
		rows(page, 58, 48, 20, { { "Wind", "240", "12 kt" }, { "Altimeter", "29.79", "in" }, { "Runway", "24", "OPEN" }, { "Cloud", "BKN", "1800 ft" }, { "Lights", "", "ON" } })
	end,
}

function StationScreens.build(left: BasePart, log: BasePart, right: BasePart, info: Config.Station, number: number): Idle
	local guis: { SurfaceGui } = {}
	local frames: { Frame } = {}
	local labels: { TextLabel } = {}
	local paths: { Path2D } = {}
	local rings: { UIStroke } = {}

	local function page(target: BasePart, pixelsPerStud: number, w: number, h: number, title: string): Page
		local gui = Kit.screen(target, pixelsPerStud)
		gui.Enabled = false
		table.insert(guis, gui)
		local back = Kit.frame(gui, 0, 0, w, h, GLASS)
		back.ClipsDescendants = true
		local self = { back = back, w = w } :: Page
		function self.say(x, y, wide, size, words, tone, side)
			local label = Kit.text(back, x, y, wide, size + 5, size, tone or info.color)
			label.FontFace = Kit.PRINT
			label.TextWrapped = false
			label.Text = words
			label.TextXAlignment = side or Enum.TextXAlignment.Left
			if not tone then
				table.insert(labels, label)
			end
			return label
		end
		function self.box(x, y, wide, tall, tone, clear)
			local f = Kit.frame(back, x, y, wide, tall, tone or info.color, clear)
			if not tone then
				table.insert(frames, f)
			end
			return f
		end
		function self.line(points, wide, tone)
			local path = Kit.path(back, points, tone or info.color, wide)
			if not tone then
				table.insert(paths, path)
			end
			return path
		end
		function self.ring(x, y, radius, tone, wide)
			local f = Kit.frame(back, x - radius, y - radius, radius * 2, radius * 2, GLASS, 1)
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = f
			local stroke = Kit.stroke(f, tone or info.color, 0, wide)
			if not tone then
				table.insert(rings, stroke)
			end
			return f
		end
		-- The name of the page, and one line in the colour of the system.
		self.say(16, 10, w - 130, 21, title, WHITE)
		self.say(w - 130, 14, 114, 14, `{info.name}  {number}`, DIM, RIGHT)
		self.box(0, 40, w, 2)
		return self
	end

	local desk = DESKS[info.name] or DESKS.FOOD
	desk.left(page(left, 100, 340, 320, desk.names[1]))
	desk.middle(page(log, 120, 612, 384, desk.names[2]))
	desk.right(page(right, 100, 340, 320, desk.names[3]))

	local current = info.color
	return {
		guis = guis,
		paint = function(color: Color3)
			if color == current then
				return
			end
			current = color
			for _, f in frames do
				f.BackgroundColor3 = color
			end
			for _, label in labels do
				label.TextColor3 = color
			end
			for _, path in paths do
				path.Color3 = color
			end
			for _, stroke in rings do
				stroke.Color = color
			end
		end,
	}
end

return StationScreens
