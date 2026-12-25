--!strict
-- The short films on the big wall screen, with a small copy in a corner of this
-- player's own screen. The camera stays with the player. Five for now: the first
-- time each system falls in a game (docs/CUTSCENES.md, "A system falls").
--
-- Their sound is SceneSounds' job. This listens for the same thing in the same
-- way (followTakeover there), so the two start together.
--
-- To add one: put it in SCENES. `build` draws it on a page and returns what
-- moves it to a given second. That must depend on the time and nothing else, as
-- both copies share one clock and a still picture is one call. Then call
-- WallScenes.play(name) when it is due.
--
-- Nothing is made until one plays, and all of it is destroyed when it ends.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.ScreenKit)
local MapWall = require(script.Parent.MapWall)
local PhaseHud = require(script.Parent.PhaseHud)

local WallScenes = {}
WallScenes.ENABLED = true

-- Every picture is drawn at this size, then to the scale of its page.
local W, H = MapWall.FeedSize.X, MapWall.FeedSize.Y
local BLACK = Color3.new(0, 0, 0)
local PALE = Color3.fromRGB(206, 220, 228)
local OPEN, CLOSE = 0.15, 0.2 -- seconds out of black and back
local TURNS_AT, TURNS_FOR = 1.1, 0.9 -- when the system's color goes red
local TORN_AT, TORN_FOR = 1.3, 0.12 -- the one break in the picture

type Page = {
	root: Frame,
	k: number, -- screen pixels for each one of the drawing's
	isSmall: boolean, -- fewer and larger pieces, and no small print
	color: Color3,
}
type Step = (t: number) -> string -- returns what the reading at the bottom says
type Scene = {
	name: string,
	from: string, -- whose camera it is
	color: Color3,
	seconds: number,
	still: number, -- the moment shown with reduced motion
	build: (page: Page) -> Step,
}

-- DRAWING --------------------------------------------------------------------------

local function box(page: Page, parent: Instance, x: number, y: number, w: number, h: number, color: Color3, clear: number?): Frame
	local k = page.k
	-- Nothing gets so thin on the small copy that it comes and goes.
	return Kit.frame(parent, x * k, y * k, math.max(1, w * k), math.max(1, h * k), color, clear)
end

local function put(page: Page, target: GuiObject, x: number, y: number)
	target.Position = UDim2.fromOffset(x * page.k, y * page.k)
end

local function resize(page: Page, target: GuiObject, w: number, h: number)
	target.Size = UDim2.fromOffset(w * page.k, h * page.k)
end

local function rounded(target: Instance, scale: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(scale, 0)
	c.Parent = target
end

-- By its middle.
local function disc(page: Page, parent: Instance, x: number, y: number, radius: number, color: Color3, clear: number?): Frame
	local f = box(page, parent, x, y, radius * 2, radius * 2, color, clear)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	rounded(f, 0.5)
	return f
end

local function line(page: Page, parent: Instance, x1: number, y1: number, x2: number, y2: number, thick: number, color: Color3, clear: number?): Frame
	local f = box(page, parent, (x1 + x2) / 2, (y1 + y2) / 2, math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2), thick, color, clear)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Rotation = math.deg(math.atan2(y2 - y1, x2 - x1))
	return f
end

local function outline(page: Page, target: GuiObject, color: Color3, clear: number, thick: number): UIStroke
	return Kit.stroke(target, color, clear, math.max(1, thick * page.k))
end

-- Down the page, or along it with a turn of 0.
local function fade(target: Instance, from: number, to: number, turn: number?)
	local g = Instance.new("UIGradient")
	g.Rotation = turn or 90
	g.Transparency = NumberSequence.new(from, to)
	g.Parent = target
end

local function shade(target: GuiObject, from: Color3, to: Color3, turn: number?)
	target.BackgroundColor3 = Color3.new(1, 1, 1)
	local g = Instance.new("UIGradient")
	g.Rotation = turn or 90
	g.Color = ColorSequence.new(from, to)
	g.Parent = target
end

-- 0 before `at`, 1 once `long` has gone by, easing at both ends.
local function ramp(t: number, at: number, long: number): number
	local x = math.clamp((t - at) / long, 0, 1)
	return x * x * (3 - 2 * x)
end

local function heat(color: Color3, t: number): Color3
	return color:Lerp(Kit.RED, ramp(t, TURNS_AT, TURNS_FOR))
end

-- POWER: a city goes out, block by block ------------------------------------------

local CITY_BLOCKS = 8

local function buildCity(page: Page): Step
	local root = page.root
	local random = Random.new(7)
	local night = Color3.fromRGB(4, 7, 12)
	local sky = box(page, root, 0, 0, W, H, night)
	shade(sky, Color3.fromRGB(3, 5, 10), Color3.fromRGB(15, 19, 28))
	local glow = box(page, root, 0, 90, W, 250, page.color)
	glow.BackgroundTransparency = 0.62
	fade(glow, 1, 0)

	type Block = { x: number, at: number, lights: { GuiObject } }
	local blocks: { Block } = {}
	for index = 1, CITY_BLOCKS do
		blocks[index] = { x = (index - 1) * W / CITY_BLOCKS, at = 0.3 + (CITY_BLOCKS - index) * 0.29, lights = {} }
	end
	local bodies: { { frame: Frame, lit: Color3, dark: Color3 } } = {}
	local masts: { Frame } = {}

	-- Three rows, the far one first: how wide and tall its buildings are, where
	-- they stand, and the size of a floor.
	local rows = {
		{ low = 34, high = 58, least = 80, most = 170, base = 318, floor = 13, lamp = 4, dim = 0.45, tone = Color3.fromRGB(13, 18, 27) },
		{ low = 50, high = 80, least = 90, most = 236, base = 346, floor = 14, lamp = 5, dim = 0.12, tone = Color3.fromRGB(9, 13, 20) },
		{ low = 72, high = 112, least = 40, most = 104, base = 402, floor = 17, lamp = 7, dim = 0, tone = Color3.fromRGB(5, 8, 13) },
	}
	for depth, row in rows do
		local layer = Kit.layer(root, W * page.k, H * page.k, 1 + depth)
		local x = -10
		while x < W do
			local w = random:NextNumber(row.low, row.high)
			local h = random:NextNumber(row.least, row.most)
			local top = row.base - h
			local body = box(page, layer, x, top, w, H - top, row.tone)
			table.insert(bodies, { frame = body, lit = row.tone, dark = Color3.fromRGB(8 + 11 * (3 - depth), 7 + 3 * (3 - depth), 10 + 4 * (3 - depth)) })
			-- A plant room or a mast on the roof.
			if random:NextNumber() < 0.5 then
				box(page, layer, x + w * 0.25, top - 7, w * 0.4, 7, row.tone)
			end
			if depth == 2 and h > 175 then
				box(page, layer, x + w / 2 - 1, top - 30, 2, 30, row.tone)
				table.insert(masts, disc(page, layer, x + w / 2, top - 31, if page.isSmall then 5 else 3, Kit.RED))
			end
			local block = blocks[math.clamp(math.floor((x + w / 2) / W * CITY_BLOCKS) + 1, 1, CITY_BLOCKS)]
			local lights = Kit.layer(layer, W * page.k, H * page.k)
			table.insert(block.lights, lights)
			local floor = if page.isSmall then row.floor * 1.9 else row.floor
			local lamp = if page.isSmall then row.lamp * 1.7 else row.lamp
			local warm = random:NextNumber() < 0.7
			local bright = if warm then Color3.fromRGB(255, 206, 130) else Color3.fromRGB(196, 222, 240)
			-- Floors are lit in runs of windows, some rooms and not others.
			for y = top + 8, row.base - 6, floor do
				local at = x + 5
				while at < x + w - 8 do
					local run = math.min(random:NextInteger(1, 4) * lamp * 1.6, x + w - 5 - at)
					if random:NextNumber() < 0.6 then
						box(page, lights, at, y, run, lamp, bright, row.dim + random:NextNumber(0, 0.4))
					end
					at += run + lamp * 0.8 + (if page.isSmall then 4 else 0)
				end
			end
			x += w + random:NextNumber(1, 7)
		end
	end
	-- The streets light the fronts from below.
	local streets = Kit.layer(root, W * page.k, H * page.k, 3)
	for _, block in blocks do
		local street = box(page, streets, block.x, 268, W / CITY_BLOCKS, 78, Color3.fromRGB(255, 170, 70), 0.55)
		fade(street, 1, 0.2)
		table.insert(block.lights, street)
	end

	return function(t)
		local out = 0
		for _, block in blocks do
			local isOut = t >= block.at
			out += if isOut then 1 else 0
			for _, light in block.lights do
				light.Visible = not isOut
			end
		end
		local gone = out / CITY_BLOCKS
		glow.BackgroundColor3 = page.color:Lerp(Color3.fromRGB(176, 26, 18), gone)
		glow.BackgroundTransparency = 0.6 - 0.15 * gone
		for _, body in bodies do
			body.frame.BackgroundColor3 = body.lit:Lerp(body.dark, gone)
		end
		for _, mast in masts do
			mast.BackgroundTransparency = 0.7 - 0.7 * gone
		end
		return `LOAD {math.floor(94 * (1 - gone) + 0.5)}%`
	end
end

-- WATER: the gates of a dam open by themselves -------------------------------------

local GATES = 5
local FOAM = 9 -- puffs at the foot of each

local function buildDam(page: Page): Step
	local root = page.root
	local random = Random.new(11)
	local sky = box(page, root, 0, 0, W, 130, BLACK)
	shade(sky, Color3.fromRGB(4, 8, 12), Color3.fromRGB(14, 26, 32))
	-- Hills, then the dam between its two banks.
	for index = 1, 9 do
		local f = box(page, root, (index - 1) * 96 - 30, 52 + (index * 37) % 25, 150, 90, Color3.fromRGB(8, 15, 19))
		rounded(f, 0.3)
	end
	local face = box(page, root, 0, 82, W, 250, BLACK)
	shade(face, Color3.fromRGB(62, 76, 82), Color3.fromRGB(24, 32, 37))
	for y = 112, 310, if page.isSmall then 50 else 25 do
		box(page, root, 0, y, W, 1.5, BLACK, 0.72)
	end
	if not page.isSmall then
		-- Years of water down the concrete.
		for _ = 1, 26 do
			local stain = box(page, root, random:NextNumber(60, 720), random:NextNumber(96, 170), random:NextNumber(3, 11), random:NextNumber(60, 130), BLACK, 0.8)
			fade(stain, 0, 1)
		end
	end
	for side = 0, 1 do
		for index = 0, 4 do
			local w = 74 - index * 9
			box(page, root, if side == 0 then 0 else W - w, 96 + index * 46, w + 0.5, 60, Color3.fromRGB(11 + index, 17 + index, 20 + index)).ZIndex = 4
		end
	end
	local road = box(page, root, 0, 74, W, 12, Color3.fromRGB(84, 98, 104))
	road.ZIndex = 3
	box(page, root, 0, 86, W, 5, BLACK, 0.45).ZIndex = 3
	for index = 0, 13 do
		box(page, root, 26 + index * 56, 58, 2, 16, Color3.fromRGB(70, 82, 88)).ZIndex = 3
		disc(page, root, 27 + index * 56, 57, if page.isSmall then 4 else 2.5, PALE).ZIndex = 3
	end

	local river = box(page, root, 0, 318, W, 84, BLACK)
	shade(river, Color3.fromRGB(18, 62, 70), Color3.fromRGB(4, 18, 23))
	river.ZIndex = 4
	local ripples: { { frame: Frame, x: number, y: number, speed: number } } = {}
	for index = 1, if page.isSmall then 10 else 26 do
		local y = 326 + index * 71 % 70
		local f = box(page, river, 0, y - 318, random:NextNumber(24, 90), 2, Color3.fromRGB(110, 190, 196), 0.6)
		table.insert(ripples, { frame = f, x = random:NextNumber(0, W), y = y - 318, speed = random:NextNumber(-50, 50) })
	end

	type Gate = { at: number, x: number, plate: Frame, lamp: Frame, sheet: Frame, streaks: { { frame: Frame, y: number } }, foam: { Frame }, mist: Frame }
	local gates: { Gate } = {}
	local wide, gap = 82, 36
	local left = (W - GATES * wide - (GATES - 1) * gap) / 2
	local TOP, SILL = 116, 196
	for index = 1, GATES do
		local x = left + (index - 1) * (wide + gap)
		-- The slot, with the lake behind it.
		local slot = box(page, root, x, TOP, wide, SILL - TOP, Color3.fromRGB(4, 9, 12))
		slot.ClipsDescendants = true
		slot.ZIndex = 2
		local lake = box(page, slot, 0, 22, wide, SILL - TOP, Color3.fromRGB(120, 205, 208))
		fade(lake, 0.35, 0)
		local plate = box(page, slot, 0, 0, wide, SILL - TOP, BLACK)
		shade(plate, Color3.fromRGB(96, 112, 118), Color3.fromRGB(56, 70, 76))
		plate.ZIndex = 2
		for rib = 1, 3 do
			box(page, plate, 0, rib * 20 - 3, wide, 4, Color3.fromRGB(30, 40, 45))
		end
		box(page, plate, 0, SILL - TOP - 6, wide, 6, Color3.fromRGB(212, 170, 60))
		-- What comes out under it.
		local sheet = box(page, root, x + 2, SILL, wide - 4, 1, Color3.fromRGB(176, 226, 228), 0.05)
		fade(sheet, 0.1, 0.35)
		sheet.ClipsDescendants = true
		sheet.ZIndex = 3
		local streaks = {}
		for n = 1, if page.isSmall then 4 else 11 do
			local f = box(page, sheet, random:NextNumber(0, wide - 10), 0, random:NextNumber(2, 6), random:NextNumber(26, 70), if n % 3 == 0 then Color3.fromRGB(58, 128, 136) else Color3.new(1, 1, 1), 0.35)
			table.insert(streaks, { frame = f, y = random:NextNumber(0, 200) })
		end
		-- The piers stand out in front, each with its winch and its lamp.
		for _, pier in if index == GATES then { x - gap, x + wide } else { x - gap } do
			local f = box(page, root, pier + 6, 88, gap - 12, 236, BLACK)
			shade(f, Color3.fromRGB(104, 119, 125), Color3.fromRGB(38, 48, 54))
			f.ZIndex = 5
			box(page, root, pier + 6, 88, 4, 236, PALE, 0.82).ZIndex = 5
		end
		box(page, root, x + wide / 2 - 20, 60, 40, 18, Color3.fromRGB(40, 50, 56)).ZIndex = 4
		local lamp = disc(page, root, x + wide / 2, 69, if page.isSmall then 8 else 4.5, Kit.GREEN)
		lamp.ZIndex = 5
		local foam = {}
		for n = 1, FOAM do
			local f = disc(page, root, x - 4 + (n - 0.5) * (wide + 8) / FOAM, 320 + n * 5 % 9, 10 + n * 7 % 9, Color3.fromRGB(214, 238, 238), 1)
			f.ZIndex = 5
			foam[n] = f
		end
		local mist = box(page, root, x - 14, 232, wide + 28, 96, Color3.fromRGB(190, 224, 226), 1)
		fade(mist, 1, 0.35)
		mist.ZIndex = 6
		gates[index] = { at = 0.4 + (index - 1) * 0.36, x = x, plate = plate, lamp = lamp, sheet = sheet, streaks = streaks, foam = foam, mist = mist }
	end

	return function(t)
		local open = 0
		for _, gate in gates do
			local lift = ramp(t, gate.at, 0.75)
			local fall = math.clamp((t - gate.at - 0.12) / 0.38, 0, 1)
			open += if lift > 0.4 then 1 else 0
			put(page, gate.plate, 0, -62 * lift)
			gate.lamp.BackgroundColor3 = if lift > 0 then Kit.RED else Kit.GREEN
			gate.sheet.Visible = fall > 0
			resize(page, gate.sheet, 78, 130 * fall * fall)
			for _, streak in gate.streaks do
				put(page, streak.frame, streak.frame.Position.X.Offset / page.k, (streak.y + t * 330) % 200 - 70)
			end
			local splash = ramp(t, gate.at + 0.45, 0.5)
			for n, f in gate.foam do
				f.Visible = splash > 0
				f.BackgroundTransparency = 1 - 0.42 * splash
				local size = (20 + n * 7 % 9 * 2) * (0.5 + 0.5 * splash) + math.sin(t * 9 + n * 2) * 2.5
				resize(page, f, size, size * 0.5)
			end
			gate.mist.BackgroundTransparency = 1 - 0.55 * splash
		end
		local flood = ramp(t, 1, 2)
		put(page, river, 0, 318 - 12 * flood)
		for _, ripple in ripples do
			put(page, ripple.frame, (ripple.x + t * ripple.speed * (1 + 3 * flood)) % (W + 90) - 90, ripple.y)
		end
		return `GATES OPEN {open} OF {GATES}`
	end
end

-- FOOD: a cold store warms up, on a heat camera ------------------------------------

local HEAT: { Color3 } = {
	Color3.fromRGB(10, 18, 58),
	Color3.fromRGB(28, 46, 138),
	Color3.fromRGB(92, 36, 150),
	Color3.fromRGB(188, 44, 104),
	Color3.fromRGB(242, 112, 38),
	Color3.fromRGB(255, 214, 112),
}

local function warmth(x: number): Color3
	local at = math.clamp(x, 0, 1) * (#HEAT - 1)
	local index = math.min(math.floor(at) + 1, #HEAT - 1)
	return HEAT[index]:Lerp(HEAT[index + 1], at - index + 1)
end

local function buildStore(page: Page): Step
	local root = page.root
	local random = Random.new(23)
	type Piece = { frame: Frame, x: number, own: number }
	local pieces: { Piece } = {}
	local function piece(parent: Instance, x: number, y: number, w: number, h: number, own: number): Frame
		local f = box(page, parent, x, y, w, h, HEAT[1])
		table.insert(pieces, { frame = f, x = x + w / 2, own = own })
		return f
	end
	-- The back wall is panels, so the warmth can cross it.
	for index = 0, 11 do
		piece(root, index * 65, 0, 65.5, H, -0.09)
	end
	if not page.isSmall then
		for index = 1, 11 do
			box(page, root, index * 65, 0, 1.5, H, BLACK, 0.7)
		end
	end
	-- Three shelves of crates, with their posts.
	for shelf = 1, 3 do
		local floor = 122 + shelf * 82
		local x = 30
		while x < 600 do
			local count = if page.isSmall then 2 else random:NextInteger(2, 3)
			local wide = 122 / count
			for n = 1, count do
				local h = random:NextNumber(36, 62)
				local own = random:NextNumber(-0.02, 0.1)
				local cx = x + (n - 1) * wide + 3
				local crate = piece(root, cx, floor - h, wide - 6, h, own)
				outline(page, crate, BLACK, 0.45, 1.5)
				if not page.isSmall then
					piece(crate, 0, 0, wide - 6, 7, own + 0.06)
					pieces[#pieces].x = cx + wide / 2
					box(page, crate, 0, h * 0.55, wide - 6, 2, BLACK, 0.65)
					box(page, crate, (wide - 6) / 2 - 7, h * 0.3, 14, 8, BLACK, 0.7)
				end
			end
			x += 128
		end
		box(page, root, 22, floor, 646, 7, Color3.fromRGB(6, 8, 22))
		box(page, root, 22, floor, 646, 1.5, PALE, 0.7)
	end
	for index = 0, 5 do
		local post = 22 + index * 128
		box(page, root, post, 132, 6, 270, Color3.fromRGB(6, 8, 22))
	end
	-- The door it comes in by.
	local door = box(page, root, 690, 120, 62, 282, HEAT[1])
	outline(page, door, BLACK, 0.2, 4)

	-- The coolers under the roof. Their fans run down with the sound.
	local fans: { Frame } = {}
	local plumes: { Frame } = {}
	for index = 0, 1 do
		local x = 92 + index * 300
		local case = box(page, root, x, 24, 214, 74, Color3.fromRGB(20, 30, 84))
		outline(page, case, BLACK, 0.3, 3)
		for n = 0, 1 do
			local ring = disc(page, case, 56 + n * 102, 37, 31, Color3.fromRGB(5, 9, 30))
			outline(page, ring, Color3.fromRGB(96, 128, 220), 0.35, 2)
			local hub = box(page, ring, 31, 31, 58, 58, BLACK, 1)
			hub.AnchorPoint = Vector2.new(0.5, 0.5)
			for blade = 0, 1 do
				local f = box(page, hub, 29, 29, 54, 9, Color3.fromRGB(112, 146, 232))
				f.AnchorPoint = Vector2.new(0.5, 0.5)
				f.Rotation = blade * 90
				rounded(f, 0.5)
			end
			disc(page, ring, 31, 31, 7, Color3.fromRGB(150, 176, 240)).ZIndex = 2
			table.insert(fans, hub)
			local plume = box(page, root, x + 14 + n * 102, 98, 84, 118, Color3.fromRGB(70, 130, 255), 0.45)
			fade(plume, 0, 1)
			table.insert(plumes, plume)
		end
	end
	-- Then it starts to drip.
	local drips: { { frame: Frame, x: number, y: number, at: number } } = {}
	for index = 1, if page.isSmall then 0 else 14 do
		local f = box(page, root, 0, 0, 2.5, 11, Color3.fromRGB(150, 190, 255), 0.15)
		table.insert(drips, { frame = f, x = 40 + index * 97 % 610, y = 129 + (index % 3) * 82, at = 1.9 + index * 0.067 })
	end

	return function(t)
		local run = ramp(t, 0.5, 2.3)
		-- It comes from the door, and reaches the far wall last.
		for _, each in pieces do
			local near = each.x / W
			local rise = ramp(t, 0.35 + (1 - near) * 0.9, 1.7)
			each.frame.BackgroundColor3 = warmth(0.14 + each.own + rise * (0.5 + 0.2 * near))
		end
		door.BackgroundColor3 = warmth(0.3 + 0.7 * ramp(t, 0.2, 1.2))
		-- Turns so far, at a speed that falls away to nothing at 2.4 seconds.
		local left = math.max(0, 1 - t / 2.4)
		local turned = 620 * (1 - left ^ 3)
		for index, fan in fans do
			fan.Rotation = (turned + index * 31) % 360
		end
		for _, plume in plumes do
			plume.BackgroundTransparency = 0.45 + 0.55 * ramp(t, 0.4, 1.4)
		end
		for _, drip in drips do
			local fell = t - drip.at
			drip.frame.Visible = fell > 0 and fell < 0.32
			put(page, drip.frame, drip.x, drip.y + 700 * math.max(fell, 0) ^ 2)
		end
		return string.format("%+d°C", math.floor(-21 + 29 * run + 0.5))
	end
end

-- AVIATION: every plane turns the same way -----------------------------------------

local COMMON = 128 -- the heading they all take, clockwise from right
local PLANES: { { any } } = {
	-- x, y, heading, callsign
	{ 96, 110, 20, "FLT 641" },
	{ 214, 246, -64, "FLT 88" },
	{ 330, 88, 158, "FLT 402" },
	{ 402, 196, -18, "FLT 177" },
	{ 505, 92, 62, "FLT 006" },
	{ 610, 178, 204, "FLT 5" },
	{ 700, 84, 176, "FLT 11" },
	{ 648, 288, -110, "FLT 26" },
	{ 480, 286, 248, "FLT 430" },
	{ 122, 318, -30, "FLT 500" },
}
local FLY = 27 -- a second
local SAMPLE = 1 / 30

local function buildSky(page: Page): Step
	local root = page.root
	box(page, root, 0, 0, W, H, Color3.fromRGB(5, 7, 13))
	local grid = Color3.fromRGB(126, 116, 176)
	for x = 60, W, 110 do
		box(page, root, x, 0, 1, H, grid, 0.86)
	end
	for y = 46, H, 88 do
		box(page, root, 0, y, W, 1, grid, 0.86)
	end
	for index, radius in { 90, 178, 266 } do
		local ring = disc(page, root, W / 2, H / 2, radius, BLACK, 1)
		outline(page, ring, grid, 0.62 + index * 0.06, 1.5)
	end
	-- A coast, so that it is somewhere.
	local coast = { 0, 214, 58, 196, 92, 226, 148, 204, 190, 168, 252, 172, 288, 140, 344, 150, 372, 118, 430, 130, 470, 160, 528, 148, 566, 196, 640, 210, 668, 244, 724, 236, 780, 268 }
	for index = 1, #coast - 3, 2 do
		line(page, root, coast[index], coast[index + 1], coast[index + 2], coast[index + 3], 2, Color3.fromRGB(94, 96, 134), 0.35)
	end

	type Plane = { holder: Frame, path: { Vector3 }, parts: { Frame }, trail: { Frame }, tag: TextLabel?, way: Frame }
	local planes: { Plane } = {}
	local size = if page.isSmall then 1.9 else 1.15
	for index, spec in PLANES do
		if page.isSmall and index % 3 == 0 then
			continue
		end
		-- Where it is and which way it points, all the way through.
		local path: { Vector3 } = {}
		local x, y, from = spec[1], spec[2], spec[3]
		local turn = (COMMON - from + 180) % 360 - 180
		for n = 0, math.ceil(3.2 / SAMPLE) do
			local heading = from + turn * ramp(n * SAMPLE, 0.6 + index * 0.02, 1.2)
			table.insert(path, Vector3.new(x, y, heading))
			x += math.cos(math.rad(heading)) * FLY * SAMPLE
			y += math.sin(math.rad(heading)) * FLY * SAMPLE
		end
		local trail = {}
		for n = 1, if page.isSmall then 0 else 5 do
			trail[n] = disc(page, root, 0, 0, 1.8, page.color, 0.25 + n * 0.12)
		end
		-- It points right, and turns about its middle.
		local holder = box(page, root, 0, 0, 110, 110, BLACK, 1)
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		local way = box(page, holder, 55 + 17 * size, 54.5, 26, 1.5, page.color, 0.3)
		local parts = {}
		local function part(cx: number, cy: number, w: number, h: number, turned: number, isRound: boolean)
			local f = box(page, holder, 55 + cx * size, 55 + cy * size, w * size, h * size, PALE)
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Rotation = turned
			if isRound then
				rounded(f, 0.5)
			end
			table.insert(parts, f)
		end
		part(0, 0, 36, 5, 0, true)
		for side = -1, 1, 2 do
			part(1, side * 7, 15, 6.5, -side * 58, false) -- the root of the wing, then its tip
			part(-4, side * 14, 13, 3.6, -side * 58, false)
			part(-15, side * 3.5, 8, 3, -side * 58, false)
		end
		local tag: TextLabel? = nil
		if not page.isSmall then
			tag = Kit.text(root, 0, 0, 90 * page.k, 14 * page.k, 14 * page.k, PALE);
			(tag :: TextLabel).Text = spec[4]
		end
		table.insert(planes, { holder = holder, path = path, parts = parts, trail = trail, tag = tag, way = way })
	end

	return function(t)
		local color = heat(page.color, t)
		local at = t / SAMPLE + 1
		for _, plane in planes do
			local index = math.clamp(math.floor(at), 1, #plane.path - 1)
			local now = plane.path[index]:Lerp(plane.path[index + 1], math.clamp(at - index, 0, 1))
			put(page, plane.holder, now.X, now.Y)
			plane.holder.Rotation = now.Z
			for _, f in plane.parts do
				f.BackgroundColor3 = color:Lerp(PALE, 0.35)
			end
			plane.way.BackgroundColor3 = color
			for n, dot in plane.trail do
				-- Before the picture began it flew straight.
				local back = at - 12 - n * 12
				local was = plane.path[math.max(1, math.floor(back))]
				local short = math.max(0, 1 - back) * SAMPLE * FLY
				put(page, dot, was.X - math.cos(math.rad(was.Z)) * short, was.Y - math.sin(math.rad(was.Z)) * short)
				dot.BackgroundColor3 = color
			end
			local tag = plane.tag
			if tag then
				put(page, tag, now.X + 22, now.Y - 26)
				tag.TextColor3 = color:Lerp(PALE, 0.5)
			end
		end
		return if t > 1.75 then `ALL ON {COMMON + 90}` else `{#PLANES} HEADINGS`
	end
end

-- SILOS: a silo opens, from above --------------------------------------------------

local function buildSilo(page: Page): Step
	local root = page.root
	local random = Random.new(5)
	local ground = box(page, root, 0, 0, W, H, BLACK)
	shade(ground, Color3.fromRGB(38, 41, 43), Color3.fromRGB(22, 24, 26), 20)
	for _ = 1, if page.isSmall then 14 else 70 do
		local r = random:NextNumber(2, 7)
		disc(page, root, random:NextNumber(0, W), random:NextNumber(0, H), r, if random:NextNumber() < 0.5 then BLACK else PALE, 0.86)
	end
	-- The whole yard shakes when the lid stops.
	local yard = Kit.layer(root, W * page.k, H * page.k, 2)
	local CX, CY = 292, 190
	box(page, yard, 0, CY - 24, CX, 48, Color3.fromRGB(52, 55, 57))
	box(page, yard, 0, CY - 1, CX - 120, 2, PALE, 0.7)
	local fence = box(page, yard, 82, 26, 616, 328, BLACK, 1)
	outline(page, fence, PALE, 0.72, 1.5)
	for index = 0, 8 do
		for side = 0, 1 do
			box(page, yard, 80 + index * 77, 24 + side * 328, 4, 4, PALE, 0.4)
		end
	end
	disc(page, yard, CX, CY, 146, Color3.fromRGB(64, 68, 70))
	local apron = disc(page, yard, CX, CY, 138, Color3.fromRGB(76, 80, 82))
	outline(page, apron, BLACK, 0.6, 2)
	-- The track the lid runs on.
	box(page, yard, CX, CY - 96, 388, 192, Color3.fromRGB(58, 62, 64))
	for side = -1, 1, 2 do
		box(page, yard, CX - 80, CY + side * 78 - 5, 466, 10, Color3.fromRGB(28, 30, 32))
		box(page, yard, CX - 80, CY + side * 78 - 1.5, 466, 3, Color3.fromRGB(150, 158, 162))
	end
	for index = 0, if page.isSmall then 4 else 9 do
		box(page, yard, CX + 130 + index * (if page.isSmall then 50 else 25), CY - 66, 3, 132, BLACK, 0.7)
	end

	-- Down the hole: rings of wall, then what stands in it.
	local hole = disc(page, yard, CX, CY, 86, Color3.fromRGB(20, 22, 24))
	outline(page, hole, Color3.fromRGB(196, 160, 60), 0.15, 5)
	local walls: { { frame: Frame, base: Color3, share: number } } = {}
	for index, radius in { 82, 74, 66, 57 } do
		local base = Color3.fromRGB(36 - index * 8, 38 - index * 8, 41 - index * 8)
		table.insert(walls, { frame = disc(page, hole, 86, 86, radius, base), base = base, share = 0.2 + index * 0.14 })
	end
	for index = 0, 7 do
		local a = math.rad(index * 45 + 22)
		disc(page, hole, 86 + math.cos(a) * 70, 86 + math.sin(a) * 70, if page.isSmall then 5 else 3.5, Kit.RED)
	end
	local body = disc(page, hole, 86, 86, 42, Color3.fromRGB(148, 156, 160))
	disc(page, body, 42, 42, 38, Color3.fromRGB(186, 193, 196))
	disc(page, body, 42, 42, 27, Color3.fromRGB(170, 34, 26))
	disc(page, body, 42, 42, 22, Color3.fromRGB(206, 212, 214))
	disc(page, body, 40, 40, 11, Color3.fromRGB(236, 240, 241))
	disc(page, body, 42, 42, 4, Color3.fromRGB(60, 64, 66))

	local shadow = box(page, yard, 0, 0, 212, 212, BLACK, 0.5)
	rounded(shadow, 0.16)
	local lid = box(page, yard, 0, 0, 204, 204, BLACK)
	shade(lid, Color3.fromRGB(142, 150, 154), Color3.fromRGB(96, 103, 107), 35)
	rounded(lid, 0.15)
	outline(page, lid, Color3.fromRGB(34, 37, 39), 0, 3)
	local plate = box(page, lid, 20, 20, 164, 164, BLACK, 1)
	rounded(plate, 0.12)
	outline(page, plate, Color3.fromRGB(52, 57, 60), 0.2, 3)
	for index = 0, 3 do
		disc(page, lid, 13 + index % 2 * 178, 13 + index // 2 * 178, 5, Color3.fromRGB(48, 52, 55))
	end
	for index = 0, 6 do
		box(page, lid, 3, 28 + index * 22, 11, 14, if index % 2 == 0 then Color3.fromRGB(206, 166, 56) else Color3.fromRGB(26, 28, 30))
	end
	local mark = Kit.centered(lid, 0, 0, 204 * page.k, 204 * page.k, 92 * page.k, Color3.fromRGB(58, 63, 66))
	mark.Text = "07"

	-- Lamps on the corners of the fence, and what the hole breathes out.
	local lamps: { Frame } = {}
	for index = 0, 3 do
		local x, y = 110 + index % 2 * 560, 52 + index // 2 * 276
		local pool = disc(page, yard, x, y, 40, PALE, 0.9)
		disc(page, pool, 40, 40, 22, PALE, 0.86)
		table.insert(lamps, disc(page, pool, 40, 40, if page.isSmall then 8 else 5, PALE))
	end
	local steam: { Frame } = {}
	for index = 1, 5 do
		steam[index] = disc(page, yard, CX, CY, 40, PALE, 1)
	end

	return function(t)
		-- The motor takes it at an even pace. Then it meets the stop.
		local gone = math.clamp((t - 0.4) / 1.9, 0, 1)
		gone = gone * 0.85 + gone * gone * 0.15
		local x = CX - 102 + 262 * gone
		put(page, lid, x, CY - 102)
		put(page, shadow, x + 6, CY - 98)
		local since = t - 2.3
		local jolt = if since > 0 and since < 0.4 then math.sin(since * 60) * 5 * (1 - since / 0.4) else 0
		put(page, yard, jolt, 0)
		local red = ramp(t, 0.7, 1.4)
		for _, wall in walls do
			wall.frame.BackgroundColor3 = wall.base:Lerp(Color3.fromRGB(190, 24, 14), wall.share * red)
		end
		for _, lamp in lamps do
			lamp.BackgroundColor3 = heat(PALE, t)
		end
		for index, puff in steam do
			local age = t - 0.75 - index * 0.28
			local life = math.clamp(age / 1.5, 0, 1)
			local size = 30 + 130 * life
			puff.Visible = age > 0 and life < 1
			puff.BackgroundTransparency = 1 - 0.17 * math.sin(life * math.pi)
			resize(page, puff, size, size)
			put(page, puff, CX + math.cos(index * 2.4) * 54 - 40 * life, CY + math.sin(index * 2.4) * 54 - 30 * life)
		end
		return if t < 0.4 then "SHUT" elseif gone < 1 then `OPENING {math.floor(gone * 100)}%` else "OPEN"
	end
end

-- THE LIST -------------------------------------------------------------------------

local SCENES: { [string]: Scene } = {
	FallPOWER = { name = "POWER", from = "CAM 14   CITY GRID", color = Color3.fromRGB(255, 160, 45), seconds = 3, still = 1.5, build = buildCity },
	FallWATER = { name = "WATER", from = "CAM 03   UPPER DAM", color = Color3.fromRGB(40, 205, 205), seconds = 3, still = 2.6, build = buildDam },
	FallFOOD = { name = "FOOD", from = "HEAT 22   COLD STORE", color = Color3.fromRGB(110, 235, 150), seconds = 3, still = 1.8, build = buildStore },
	FallAVIATION = { name = "AVIATION", from = "RADAR 1   ALL FLIGHTS", color = Color3.fromRGB(190, 150, 255), seconds = 3, still = 2.4, build = buildSky },
	FallSILOS = { name = "SILOS", from = "SAT 9   SILO 07", color = Color3.fromRGB(210, 216, 224), seconds = 3, still = 2.6, build = buildSilo },
	-- Stage3, Stage4 and Stage5 go here, 4 seconds each (CC11, after CC4).
}
WallScenes.SCENES = SCENES

-- What every picture has over it: scan lines, the camera's name, the time, whose
-- system it is, and the reading.
local function dress(root: Frame, scene: Scene, isSmall: boolean, isStill: boolean): (t: number) -> ()
	local page: Page = { root = root, k = root.Size.X.Offset / W, isSmall = isSmall, color = scene.color }
	local k = page.k
	local picture = Kit.layer(root, root.Size.X.Offset, root.Size.Y.Offset, 1)
	local step = scene.build({ root = picture, k = k, isSmall = isSmall, color = scene.color })

	local over = Kit.layer(root, root.Size.X.Offset, root.Size.Y.Offset, 2)
	local pitch = if isSmall then 3 else 5
	for y = 0, root.Size.Y.Offset - 1, pitch do
		Kit.frame(over, 0, y, root.Size.X.Offset, if isSmall then 1 else 2, BLACK, 0.78)
	end
	fade(box(page, over, 0, 0, W, 80, BLACK, 0.25), 0, 1)
	-- Dark enough under the words, whatever is behind them.
	local ground = Instance.new("UIGradient")
	ground.Rotation = 90
	ground.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 0.3),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	ground.Parent = box(page, over, 0, H - 130, W, 130, BLACK)
	local sweep = box(page, over, 0, 0, W, 60, PALE, 0.93)
	fade(sweep, 1, 0)
	sweep.Visible = not isStill

	-- Corners, like a viewfinder's.
	local marks: { Frame } = {}
	local long, thick, inset = 26, if isSmall then 5 else 2.5, if isSmall then 8 else 12
	for index = 0, 3 do
		local isRight, isLow = index % 2 == 1, index >= 2
		local x, y = if isRight then W - inset else inset, if isLow then H - inset else inset
		table.insert(marks, box(page, over, if isRight then x - long else x, if isLow then y - thick else y, long, thick, scene.color))
		table.insert(marks, box(page, over, if isRight then x - thick else x, if isLow then y - long else y, thick, long, scene.color))
	end

	-- On the small copy the letters are as large as they are on a phone's HUD.
	local big = if isSmall then math.clamp(root.Size.Y.Offset * 0.15, 13, 20) / k else 46
	local less = if isSmall then math.clamp(root.Size.Y.Offset * 0.12, 11, 15) / k else 28
	local edge = if isSmall then 24 else 28
	local foot = H - edge - big
	local bar = box(page, over, edge, foot + big * 0.08, if isSmall then 10 else 7, big * 0.84, scene.color)
	local name = Kit.text(over, (edge + (if isSmall then 24 else 20)) * k, foot * k, 420 * k, big * k, big * k, PALE)
	name.TextWrapped = false
	name.Text = scene.name
	local reading = Kit.text(over, (W - edge - 420) * k, foot * k, 420 * k, big * k, less * k, scene.color)
	reading.TextWrapped = false
	reading.TextXAlignment = Enum.TextXAlignment.Right
	local stamp: TextLabel? = nil
	if not isSmall then
		local from = Kit.text(over, edge * k, 22 * k, 400 * k, 22 * k, 20 * k, PALE)
		from.FontFace = Kit.MEDIUM
		from.TextTransparency = 0.15
		from.Text = scene.from
		local new = Kit.text(over, (W - edge - 260) * k, 22 * k, 260 * k, 22 * k, 20 * k, PALE)
		new.FontFace = Kit.MEDIUM
		new.TextTransparency = 0.15
		new.TextXAlignment = Enum.TextXAlignment.Right
		stamp = new
	end
	local tears: { Frame } = {}
	for index, spec in { { 60, 92, 300, 9 }, { 380, 150, 420, 5 }, { 0, 206, 240, 13 }, { 250, 268, 460, 7 } } do
		local f = box(page, over, spec[1], spec[2], spec[3], spec[4], if index % 2 == 0 then Kit.RED else PALE, 0.55)
		f.Visible = false
		tears[index] = f
	end
	local cover = Kit.frame(root, 0, 0, root.Size.X.Offset, root.Size.Y.Offset, BLACK, 1)
	cover.ZIndex = 3

	local began = os.time()
	local said, stamped = "", -1
	local wasTorn = false
	return function(t: number)
		local text = step(t)
		if text ~= said then
			said = text
			reading.Text = text
		end
		local color = heat(scene.color, t)
		for _, mark in marks do
			mark.BackgroundColor3 = color
		end
		bar.BackgroundColor3 = color
		name.TextColor3 = PALE:Lerp(Kit.RED, ramp(t, TURNS_AT, TURNS_FOR))
		reading.TextColor3 = color
		local tenth = math.floor(t * 10)
		if stamp and tenth ~= stamped then
			stamped = tenth
			stamp.Text = `{os.date("%H:%M:%S", began + tenth // 10)}.{tenth % 10}`
		end
		if isStill then
			return
		end
		put(page, sweep, 0, t / scene.seconds * (H + 60) - 60)
		local isTorn = t >= TORN_AT and t < TORN_AT + TORN_FOR
		if isTorn ~= wasTorn then
			wasTorn = isTorn
			for _, tear in tears do
				tear.Visible = isTorn
			end
		end
		cover.BackgroundTransparency = math.min(math.clamp(t / OPEN, 0, 1), math.clamp((scene.seconds - t) / CLOSE, 0, 1))
	end
end
WallScenes.dress = dress

-- WHERE THE SMALL COPY GOES --------------------------------------------------------

local player = Players.LocalPlayer
local MARGIN = 12
local AIR = 6 -- between it and anything else
local LOOK_AGAIN = 0.15
-- These slide about, and are drawn over the small copy. A dot in the middle.
local LOOSE: { [string]: boolean } = { CrisisMarkers = true, HazardMarkers = true, SortieMarker = true, ViewGui = true, WallSceneCopy = true }
-- The block the thumb buttons and Roblox's jump button are in, from the bottom
-- right corner (View.luau, HazardHud.luau). Free for them even when they are off.
local THUMBS_SMALL, THUMBS_LARGE = Vector2.new(178, 230), Vector2.new(270, 280)

-- Everything this player has on the screen, as places on the whole picture.
local function taken(view: Vector2): { Rect }
	local found: { Rect } = {}
	local origin = PhaseHud.origin()
	local function look(parent: Instance)
		for _, child in parent:GetChildren() do
			if not child:IsA("GuiObject") then
				if child:IsA("Folder") then
					look(child)
				end
				continue
			elseif not child.Visible then
				continue
			end
			local isSeen = child.BackgroundTransparency < 1
				or ((child:IsA("TextLabel") or child:IsA("TextButton") or child:IsA("TextBox")) and child.Text ~= "" and child.TextTransparency < 1)
				or ((child:IsA("ImageLabel") or child:IsA("ImageButton")) and child.Image ~= "" and child.ImageTransparency < 1)
				or child:IsA("ViewportFrame")
			local size = child.AbsoluteSize
			-- A veil over the whole picture hides nothing in particular.
			if isSeen and size.X > 0 and size.Y > 0 and not (size.X >= view.X * 0.97 and size.Y >= view.Y * 0.9) then
				local at = child.AbsolutePosition - origin
				table.insert(found, Rect.new(at, at + size))
			else
				look(child)
			end
		end
	end
	local camera = Workspace.CurrentCamera
	for _, gui in player:WaitForChild("PlayerGui"):GetChildren() do
		if gui:IsA("ScreenGui") then
			-- What is under zero only colors the edges of the picture.
			if gui.Enabled and gui.DisplayOrder >= 0 and not LOOSE[gui.Name] then
				look(gui)
			end
		elseif gui:IsA("BillboardGui") and gui.Name == "Prompt" and camera then
			-- A prompt (Hud.luau) hangs on a thing in the world.
			local on = gui.Adornee
			local spot = if not on
				then nil
				elseif on:IsA("BasePart") then on.Position
				elseif on:IsA("Attachment") then on.WorldPosition
				elseif on:IsA("Model") then on:GetPivot().Position
				else nil
			if spot then
				local at = camera:WorldToViewportPoint(spot)
				if at.Z > 0 then
					local size = Vector2.new(gui.Size.X.Offset, gui.Size.Y.Offset)
					local middle = Vector2.new(at.X + gui.SizeOffset.X * size.X, at.Y - gui.SizeOffset.Y * size.Y)
					-- Room for it to move while the player does.
					table.insert(found, Rect.new(middle - size / 2 - Vector2.new(20, 20), middle + size / 2 + Vector2.new(20, 20)))
				end
			end
		end
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		local thumbs = if math.min(view.X, view.Y) <= 500 then THUMBS_SMALL else THUMBS_LARGE
		table.insert(found, Rect.new(view - thumbs, view))
	end
	return found
end

local function meets(a: Rect, b: Rect): boolean
	return a.Min.X < b.Max.X + AIR and a.Max.X > b.Min.X - AIR and a.Min.Y < b.Max.Y + AIR and a.Max.Y > b.Min.Y - AIR
end

local function isClear(at: Rect, others: { Rect }): boolean
	for _, other in others do
		if meets(at, other) then
			return false
		end
	end
	return true
end

-- The first free one of: bottom right, down the right side from the top, and
-- bottom left where no thumb is walking. Nil when there is no room.
local function findSpot(safe: Rect, size: Vector2, others: { Rect }, isTouch: boolean): Rect?
	local right, low = safe.Max.X - MARGIN - size.X, safe.Max.Y - MARGIN - size.Y
	local function at(x: number, y: number): Rect
		return Rect.new(x, y, x + size.X, y + size.Y)
	end
	local first = at(right, low)
	if isClear(first, others) then
		return first
	end
	-- Under whatever is in the way, until there is nothing.
	local y = safe.Min.Y + MARGIN
	for _ = 1, 24 do
		local spot = at(right, y)
		local under = y
		for _, other in others do
			if meets(spot, other) then
				under = math.max(under, other.Max.Y + AIR + 1)
			end
		end
		if under == y then
			return spot
		end
		y = under
		if y > low then
			break
		end
	end
	local last = at(safe.Min.X + MARGIN, low)
	return if not isTouch and isClear(last, others) then last else nil
end
WallScenes.findSpot = findSpot

local function isAway(): boolean
	return player:GetAttribute("InScene") == true or player:GetAttribute("InCar") == true
end

-- An empty layer that stays, so that its size is known by the time it is needed.
local layer: ScreenGui? = nil
local function getLayer(): ScreenGui
	if layer then
		return layer
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "WallSceneCopy"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = 0 -- under all of the HUD
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	layer = gui
	return gui
end

type Copy = { root: Frame, step: (t: number) -> (), at: Rect }
local function makeCopy(scene: Scene, isStill: boolean): Copy?
	local camera = Workspace.CurrentCamera
	if not camera or isAway() then
		return nil
	end
	local view = camera.ViewportSize
	local gui = getLayer()
	local from = gui.AbsolutePosition - PhaseHud.origin()
	local safe = Rect.new(from, from + gui.AbsoluteSize)
	local wide = if view.Y < 500 then 156 else math.floor(math.clamp(view.X * 0.16, 240, 320))
	local size = Vector2.new(wide, math.floor(wide * H / W))
	local spot = findSpot(safe, size, taken(view), UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	if not spot then
		return nil
	end
	local root = Kit.frame(gui, spot.Min.X - from.X, spot.Min.Y - from.Y, size.X, size.Y, Kit.BACK)
	root.ClipsDescendants = true
	Kit.stroke(root, BLACK, 0.35, 2)
	return { root = root, step = dress(root, scene, true, isStill), at = spot }
end

-- PLAYING --------------------------------------------------------------------------

local LATE = 3.5 -- a picture that has waited longer than this is old news
type Waiting = { name: string, since: number }
local waiting: Waiting? = nil
local playing: string? = nil
local ends: (() -> ())? = nil

-- Takes it all down, and drops the one that waits.
function WallScenes.stop()
	waiting = nil
	if ends then
		ends()
	end
end

local function show(name: string)
	local scene = SCENES[name]
	playing = name
	local isStill = GuiService.ReducedMotionEnabled
	local steps: { (t: number) -> () } = {}
	local page = MapWall.openFeed()
	if page then
		table.insert(steps, dress(page, scene, false, isStill))
	end
	local copy = makeCopy(scene, isStill)
	if copy then
		table.insert(steps, copy.step)
	end
	local function dropCopy()
		if copy then
			table.remove(steps, table.find(steps, copy.step))
			copy.root:Destroy()
			copy = nil
		end
	end

	local beat: RBXScriptConnection? = nil
	ends = function()
		ends = nil
		playing = nil
		if beat then
			beat:Disconnect()
		end
		dropCopy()
		MapWall.closeFeed()
	end

	local began, lookAt = os.clock(), os.clock() + LOOK_AGAIN
	for _, step in steps do
		step(if isStill then scene.still else 0)
	end
	beat = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local t = now - began
		if t >= scene.seconds then
			if ends then
				ends()
			end
			local after = waiting
			waiting = nil
			if after and now - after.since < LATE then
				show(after.name)
			end
			return
		end
		-- Something came up where the small copy is, so it goes, for good.
		if copy and now >= lookAt then
			lookAt = now + LOOK_AGAIN
			local camera = Workspace.CurrentCamera
			if isAway() or not camera or not isClear(copy.at, taken(camera.ViewportSize)) then
				dropCopy()
			end
		end
		if not isStill then
			for _, step in steps do
				step(t)
			end
		end
	end)
end

-- Two at once: the second has its turn right after. A third is dropped.
function WallScenes.play(name: string)
	if not WallScenes.ENABLED or not SCENES[name] or playing == name then
		return
	elseif playing then
		waiting = waiting or { name = name, since = os.clock() }
		return
	end
	show(name)
end

local started = false
function WallScenes.start(round: Instance)
	if started or not WallScenes.ENABLED then
		return
	end
	started = true
	getLayer()

	local function isBusy(): boolean
		local scene = round:GetAttribute("Scene")
		return round:GetAttribute("State") == "Result" or (type(scene) == "string" and scene ~= "")
	end
	-- As in SceneSounds.luau: each system once a game, and stage 0 is a new game.
	local fallen: { [string]: boolean } = {}
	round:GetAttributeChangedSignal("Owned"):Connect(function()
		local ok, list = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Owned") or "[]") :: string)
		end)
		for _, name in if ok and type(list) == "table" then list else {} do
			if type(name) == "string" and not fallen[name] then
				fallen[name] = true
				if not isBusy() then
					WallScenes.play(`Fall{name}`)
				end
			end
		end
	end)
	-- The missiles are never EON's like the others are (shared/Silo.luau). The wall shows
	-- it when their doors open.
	local wasOpen = false
	round:GetAttributeChangedSignal("Silo"):Connect(function()
		local isOpen = string.find((round:GetAttribute("Silo") or "") :: string, '"Open"', 1, true) ~= nil
		if isOpen and not wasOpen and not isBusy() then
			WallScenes.play("FallSILOS")
		end
		wasOpen = isOpen
	end)
	round:GetAttributeChangedSignal("TakeoverStage"):Connect(function()
		if round:GetAttribute("TakeoverStage") == 0 then
			table.clear(fallen)
		end
	end)
	-- The wall is the round's again as soon as anything else begins.
	round:GetAttributeChangedSignal("State"):Connect(WallScenes.stop)
	round:GetAttributeChangedSignal("Scene"):Connect(function()
		if isBusy() then
			WallScenes.stop()
		end
	end)
end

return WallScenes
