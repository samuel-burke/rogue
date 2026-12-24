--!strict
-- What stands on and beside the machines of a real control room, in one place so all
-- the rooms match: steel cabinets, alarm boards, gauges, chart recorders, rows of
-- switches, telephones, binders, clipboards, notices and plates.
--
-- The standard is the SILOS desk, which Samuel likes (Dec 24): plain painted steel,
-- small print that says what a thing really is, two or three lit lamps at the most,
-- and no bright colours that do not mean something.
--
-- Every `at` is on the surface the thing is fixed to, or on the floor it stands on:
-- +Y up, +Z toward whoever looks at it. Nothing here can be walked into unless it
-- says so, and nothing casts a shadow but the cabinets.
--
-- Fine print is a picture on one part (SurfaceGui), never a part of its own, and is
-- only drawn from close by. A cabinet with a board and two drawers is about 20 parts.

local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)

local Fittings = {}

export type Cabinet = { model: Model, case: Part, at: CFrame, width: number, height: number, depth: number }

Fittings.PAINTED = Color3.fromRGB(104, 110, 106) -- a cabinet
Fittings.DRAWER = Color3.fromRGB(126, 130, 126)
Fittings.PAPER = Color3.fromRGB(206, 202, 188)
Fittings.INK = Color3.fromRGB(40, 42, 44)
Fittings.LIT = Color3.fromRGB(196, 190, 160) -- a lamp behind a printed tile
Fittings.LAMP_OFF = Color3.fromRGB(58, 26, 24)
Fittings.GREEN = Color3.fromRGB(96, 168, 104)
Fittings.AMBER = Color3.fromRGB(214, 160, 74)
Fittings.RED = Color3.fromRGB(196, 58, 44)
-- How near somebody has to be for the small print. All of it is off past this.
Fittings.READ = 45

local DARK, BLACK, METAL, PALE = Kit.DARK, Kit.BLACK, Kit.METAL, Kit.PALE
local TILE, TILE_INK = Color3.fromRGB(46, 49, 50), Color3.fromRGB(128, 130, 126)
local PRINT = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
local TYPED = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Regular)
Fittings.PRINT, Fittings.TYPED = PRINT, TYPED
local BACK = Enum.NormalId.Back

local function sheet(target: BasePart, pixels: number, influence: number): SurfaceGui
	local gui = Kit.face(target, BACK, pixels, influence)
	gui.MaxDistance = Fittings.READ
	return gui
end

local function words(parent: Instance, text: string, x: number, y: number, w: number, h: number, size: number, color: Color3, align: Enum.TextXAlignment?, font: Font?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(x, y)
	label.Size = UDim2.fromOffset(w, h)
	label.FontFace = font or PRINT
	label.TextSize = size
	label.TextWrapped = true
	label.TextColor3 = color
	label.TextXAlignment = align or Enum.TextXAlignment.Center
	label.Text = text
	label.Parent = parent
	return label
end
Fittings.words, Fittings.sheet = words, sheet

-- A steel cabinet standing on the floor at `at`, solid, with a dark foot, cap and
-- corner rails. Fix things to its front with Fittings.front.
function Fittings.cabinet(parent: Instance, at: CFrame, width: number, height: number, depth: number, color: Color3?): Cabinet
	local model = Instance.new("Model")
	model.Name = "Cabinet"
	local function piece(name: string, size: Vector3, x: number, y: number, z: number, tone: Color3): Part
		return Kit.metal(Kit.part(model, name, size, at * CFrame.new(x, y, z), tone))
	end
	local case = Kit.solid(piece("CabinetCase", Vector3.new(width, height - 0.2, depth), 0, height / 2 + 0.1, 0, color or Fittings.PAINTED))
	case.MaterialVariant = "ArmorPaint"
	piece("CabinetFoot", Vector3.new(width - 0.2, 0.3, depth - 0.2), 0, 0.15, 0, BLACK)
	piece("CabinetCap", Vector3.new(width + 0.16, 0.16, depth + 0.16), 0, height + 0.08, 0, DARK)
	for _, x in { -width / 2 + 0.14, width / 2 - 0.14 } do
		piece("CabinetRail", Vector3.new(0.2, height - 0.3, 0.14), x, height / 2 + 0.1, depth / 2 + 0.03, DARK)
	end
	model.PrimaryPart = case
	model.Parent = parent
	return { model = model, case = case, at = at, width = width, height = height, depth = depth }
end

-- A place on the front of a cabinet: x from its middle, y from the floor.
function Fittings.front(cabinet: Cabinet, x: number, y: number): CFrame
	return cabinet.at * CFrame.new(x, y, cabinet.depth / 2)
end

-- Rows of printed tiles with a lamp behind each. `lit` names the ones that are on.
function Fittings.alarmBoard(parent: Instance, at: CFrame, width: number, height: number, columns: number, tiles: { string }, lit: { [string]: Color3 }): Part
	local board = Kit.part(parent, "AlarmBoard", Vector3.new(width, height, 0.12), at * CFrame.new(0, 0, 0.06), Color3.fromRGB(20, 22, 24))
	local pixels = 60
	local gui = sheet(board, pixels, 0.15)
	local rows = math.ceil(#tiles / columns)
	local w, h = (width * pixels - 6) / columns, (height * pixels - 6) / rows
	for index, text in tiles do
		local column, row = (index - 1) % columns, (index - 1) // columns
		local on = lit[text]
		local tile = Kit.rect(gui, 4 + column * w, 4 + row * h, w - 3, h - 3, on or TILE)
		words(tile, text, 2, 0, w - 7, h - 3, 9, if on then Fittings.INK else TILE_INK)
	end
	return board
end

-- A drawer of electronics: a plate, two handles and a slot.
function Fittings.drawer(parent: Instance, at: CFrame, width: number, height: number?): Part
	local tall = height or 0.84
	local plate = Kit.metal(Kit.part(parent, "Drawer", Vector3.new(width, tall, 0.12), at * CFrame.new(0, 0, 0.06), Fittings.DRAWER))
	for side = -1, 1, 2 do
		Kit.metal(Kit.part(parent, "DrawerGrip", Vector3.new(0.12, tall * 0.7, 0.12), at * CFrame.new(side * (width / 2 - 0.3), 0, 0.24), METAL))
	end
	return plate
end

function Fittings.louvres(parent: Instance, at: CFrame, width: number, count: number)
	for index = 0, count - 1 do
		Kit.metal(Kit.part(parent, "Louvre", Vector3.new(width, 0.07, 0.1), at * CFrame.new(0, index * 0.17, 0.02), BLACK))
	end
end

-- A screwed-on plate with white letters: what the thing is called.
function Fittings.plate(parent: Instance, at: CFrame, width: number, height: number, lines: { string }, color: Color3?, ink: Color3?): Part
	local plate = Kit.part(parent, "Plate", Vector3.new(width, height, 0.04), at * CFrame.new(0, 0, 0.02), color or BLACK)
	local gui = sheet(plate, 80, 0.7)
	local h = height * 80 / #lines
	for index, text in lines do
		words(gui, text, 2, (index - 1) * h, width * 80 - 4, h, math.min(h * 0.72, 40), ink or PALE)
	end
	return plate
end

export type Dial = { title: string, unit: string, low: number, high: number, value: number, red: number? }

-- A round gauge with its scale drawn on. `red` is where the red part starts.
function Fittings.gauge(parent: Instance, at: CFrame, diameter: number, dial: Dial): Part
	local rim = Kit.metal(Kit.part(parent, "GaugeRim", Vector3.new(0.16, diameter + 0.14, diameter + 0.14), at * CFrame.new(0, 0, 0.08) * CFrame.Angles(0, math.rad(90), 0), DARK))
	rim.Shape = Enum.PartType.Cylinder
	local face = Kit.part(parent, "GaugeFace", Vector3.new(diameter, diameter, 0.02), at * CFrame.new(0, 0, 0.17), Fittings.PAPER)
	face.Transparency = 1
	local size = 200
	local gui = Instance.new("SurfaceGui")
	gui.Face = BACK
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(size, size)
	gui.LightInfluence = 0.8
	gui.MaxDistance = 90
	gui.Parent = face
	local disc = Kit.rect(gui, 0, 0, size, size, Fittings.PAPER)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = disc
	local function mark(share: number, from: number, long: number, wide: number, color: Color3)
		local angle = math.rad(-135 + share * 270)
		local r = size / 2 * from - long / 2
		local bar = Kit.rect(disc, size / 2 + math.sin(angle) * r, size / 2 - math.cos(angle) * r, wide, long, color)
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Rotation = math.deg(angle)
	end
	for index = 0, 20 do
		local share = index / 20
		local isRed = dial.red ~= nil and dial.low + (dial.high - dial.low) * share >= dial.red
		mark(share, 0.92, if index % 5 == 0 then 18 else 10, if index % 5 == 0 then 4 else 2, if isRed then Fittings.RED else Fittings.INK)
	end
	for index = 0, 4 do
		local angle = math.rad(-135 + index / 4 * 270)
		local number = dial.low + (dial.high - dial.low) * index / 4
		words(disc, if number % 1 == 0 then `{number}` else string.format("%.1f", number), size / 2 + math.sin(angle) * 58 - 20, size / 2 - math.cos(angle) * 58 - 10, 40, 20, 18, Fittings.INK)
	end
	words(disc, dial.title, 40, 128, 120, 20, 15, Fittings.INK)
	words(disc, dial.unit, 50, 146, 100, 18, 14, Fittings.INK)
	mark(math.clamp((dial.value - dial.low) / (dial.high - dial.low), 0, 1), 0.78, 86, 4, Color3.fromRGB(28, 28, 30))
	local hub = Kit.rect(disc, size / 2 - 7, size / 2 - 7, 14, 14, Color3.fromRGB(28, 28, 30))
	local cap = Instance.new("UICorner")
	cap.CornerRadius = UDim.new(0.5, 0)
	cap.Parent = hub
	return rim
end

-- A pen recorder: a strip of paper behind glass with a line on it. `seed` makes each
-- line its own.
function Fittings.recorder(parent: Instance, at: CFrame, width: number, height: number, title: string, seed: number): Part
	local case = Kit.metal(Kit.part(parent, "Recorder", Vector3.new(width, height, 0.3), at * CFrame.new(0, 0, 0.15), DARK))
	local paper = Kit.part(parent, "RecorderPaper", Vector3.new(width - 0.24, height - 0.24, 0.02), at * CFrame.new(0, 0, 0.31), Fittings.PAPER)
	local pixels = 60
	local gui = sheet(paper, pixels, 0.7)
	local w, h = (width - 0.24) * pixels, (height - 0.24) * pixels
	local grid = Color3.fromRGB(172, 186, 170)
	for x = 0, w, 9 do
		Kit.rect(gui, x, 0, 1, h, grid)
	end
	for y = 0, h, 9 do
		Kit.rect(gui, 0, y, w, 1, grid)
	end
	local random = Random.new(seed)
	local steps = 26
	local value = random:NextNumber(0.35, 0.65)
	local last = value
	for index = 1, steps do
		value = math.clamp(value + random:NextNumber(-0.09, 0.09), 0.18, 0.82)
		-- Down the paper: older at the top.
		local x0, x1, dy = last * w, value * w, h / steps
		local bar = Kit.rect(gui, (x0 + x1) / 2, (index - 0.5) * dy, 1.8, math.sqrt((x1 - x0) ^ 2 + dy ^ 2) + 1, Color3.fromRGB(150, 44, 36))
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Rotation = -math.deg(math.atan2(x1 - x0, dy))
		last = value
	end
	words(gui, title, 2, h - 13, w - 4, 12, 9, Fittings.INK)
	return case
end

-- A row of switches on a plate, with the word for each over it. `off` names the ones
-- that are down.
function Fittings.switches(parent: Instance, at: CFrame, names: { string }, off: { [string]: boolean }?): Part
	local width = #names * 0.42 + 0.16
	local plate = Kit.metal(Kit.part(parent, "SwitchPlate", Vector3.new(width, 0.72, 0.06), at * CFrame.new(0, 0, 0.03), DARK))
	local gui = sheet(plate, 80, 0.7)
	for index, name in names do
		local x = (index - 0.5 - #names / 2) * 0.42
		words(gui, name, width * 40 + x * 80 - 17, 3, 34, 14, 8, PALE)
		local isOff = off ~= nil and off[name] == true
		local lever = Kit.metal(Kit.part(parent, "Switch", Vector3.new(0.1, 0.26, 0.08), at * CFrame.new(x, -0.08, 0.12) * CFrame.Angles(math.rad(if isOff then -28 else 28), 0, 0), METAL))
		lever.Name = "DecorSwitch"
	end
	return plate
end

-- A telephone on a wall or, with `at` lying on its back, on a desk.
function Fittings.phone(parent: Instance, at: CFrame, color: Color3, name: string?)
	local body = Kit.part(parent, "Phone", Vector3.new(0.62, 0.86, 0.22), at * CFrame.new(0, 0, 0.11), color)
	body.Material = Enum.Material.Plastic
	local tone = color:Lerp(BLACK, 0.35)
	Kit.part(parent, "PhoneGrip", Vector3.new(0.16, 0.8, 0.16), at * CFrame.new(-0.19, 0, 0.34), tone)
	for _, y in { -0.33, 0.33 } do
		Kit.part(parent, "PhoneEar", Vector3.new(0.22, 0.2, 0.2), at * CFrame.new(-0.19, y, 0.29), tone)
	end
	local gui = sheet(body, 80, 0.8)
	for index = 0, 11 do
		Kit.rect(gui, 26 + index % 3 * 7, 30 + index // 3 * 7, 5, 5, Color3.fromRGB(200, 198, 188))
	end
	if name then
		Kit.rect(gui, 24, 8, 23, 12, Fittings.PAPER)
		words(gui, name, 24, 8, 23, 12, 7, Fittings.INK)
	end
end

-- Ring binders in a row, standing on `at`, each with the word on its back.
function Fittings.binders(parent: Instance, at: CFrame, titles: { string })
	local colors = { Color3.fromRGB(44, 52, 66), Color3.fromRGB(92, 40, 36), Color3.fromRGB(52, 58, 52), Color3.fromRGB(38, 38, 40) }
	for index, title in titles do
		local x = (index - 0.5 - #titles / 2) * 0.27
		local tilt = if index == #titles and #titles > 2 then math.rad(-7) else 0
		local back = Kit.part(parent, "Binder", Vector3.new(0.24, 1.1, 0.86), at * CFrame.new(x + tilt * -0.5, 0.55, -0.4) * CFrame.Angles(0, 0, tilt), colors[(index * 3 + #title) % 4 + 1])
		local gui = sheet(back, 80, 0.8)
		Kit.rect(gui, 3, 10, 13, 48, Fittings.PAPER)
		local label = words(gui, title, 9.5 - 24, 34 - 6.5, 48, 13, 9, Fittings.INK)
		label.Rotation = -90
	end
end

-- A sheet of typed paper, taped up or on a clipboard. The first line is its title.
function Fittings.notice(parent: Instance, at: CFrame, width: number, height: number, lines: { string }, onBoard: boolean?): Part
	local lift = 0.01
	if onBoard then
		local board = Kit.part(parent, "Clipboard", Vector3.new(width + 0.12, height + 0.2, 0.04), at * CFrame.new(0, 0.03, 0.02), Color3.fromRGB(92, 70, 48))
		board.Material = Enum.Material.Wood
		Kit.metal(Kit.part(parent, "ClipboardClip", Vector3.new(width * 0.4, 0.09, 0.08), at * CFrame.new(0, height / 2 + 0.03, 0.07), METAL))
		lift = 0.05
	end
	local paper = Kit.part(parent, "Paper", Vector3.new(width, height, 0.02), at * CFrame.new(0, 0, lift), Fittings.PAPER)
	local gui = sheet(paper, 90, 0.85)
	local w = width * 90
	for index, text in lines do
		if index == 1 then
			words(gui, text, 6, 5, w - 12, 16, 12, Fittings.INK, Enum.TextXAlignment.Left)
			Kit.rect(gui, 6, 22, w - 12, 1, Fittings.INK)
		else
			words(gui, text, 6, 26 + (index - 2) * 11, w - 12, 11, 8, Fittings.INK, Enum.TextXAlignment.Left, TYPED)
		end
	end
	return paper
end

-- Steel tube along a wall from point to point, with a box where it ends.
function Fittings.conduit(parent: Instance, points: { Vector3 }, diameter: number?)
	local wide = diameter or 0.16
	for index = 1, #points - 1 do
		local from, to = points[index], points[index + 1]
		local extra = (to - from).Unit * wide * 0.4
		Kit.metal(Kit.rod(parent, "Conduit", from - extra, to + extra, wide, METAL))
	end
end

-- Whether the real meshes are there, for whoever has a better one.
Fittings.has = Props.has

return Fittings
