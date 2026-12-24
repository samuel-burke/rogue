--!strict
-- What a player sees while EON hits the base: the alarms and their clocks,
-- markers that point to them, and the panel a mini game is played in. The
-- server (server/Crisis.luau) decides what is hit and what counts.
--
-- On a hunting day (shared/HuntDay.luau) every alarm is on the screen once: the
-- nearest one over its console when the player is close to it, and the others in
-- one thin line under the trace. There is no list then.

local GuiService = game:GetService("GuiService")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Callouts = require(script.Parent.Callouts)
local DutyHud = require(script.Parent.DutyHud)
local Kit = require(script.Parent.ScreenKit)
local PhaseHud = require(script.Parent.PhaseHud)
local Sounds = require(script.Parent.Sounds)
local Types = require(script.Parent.MiniGames.Types)

local GAMES: { [string]: Types.Game } = {}
for _, name in { "Splice", "Pressure", "Firewall", "Router", "Signal", "Override", "Reboot", "Decrypt", "Breakers", "Valves", "Lockout", "Manifest", "Radar", "Phish", "Logs", "Isolate", "Patch", "Certs", "Backup", "Flood", "Swipe" } do
	GAMES[name] = require((script.Parent.MiniGames :: any)[name]) :: any
end
-- The two-person games, which the server plays.
local DUOS: { [string]: Types.Duo } = {}
for _, name in { "Faces", "Pump", "Shaft", "RadarTwo", "IsolateTwo", "OverrideTwo", "DecryptTwo", "BackupTwo", "ValvesTwo" } do
	DUOS[name] = require((script.Parent.MiniGames :: any)[name]) :: any
end

local W, H = 548, 350
local BAR_H = 44
local DUMP_H = 50
local RED_LIGHT = Color3.fromRGB(255, 50, 35)
local DUMP_SECONDS = 0.8
-- Giving a system up is quick, and everyone pays for it.
local DUMPS: { [string]: { text: string, price: string, color: Color3 } } = {
	Breakers = { text = "SHED THE LOAD", price = "the lights go out", color = Color3.fromRGB(255, 160, 45) },
	Valves = { text = "SHUT THE MAIN", price = "the base overheats", color = Color3.fromRGB(40, 205, 205) },
	ValvesTwo = { text = "SHUT THE MAIN", price = "the base overheats", color = Color3.fromRGB(40, 205, 205) },
	Lockout = { text = "CUT ALL LINKS", price = "no more alarms", color = Color3.fromRGB(200, 206, 214) },
	Manifest = { text = "SHORT RATIONS", price = "mistakes cost triple", color = Color3.fromRGB(110, 235, 150) },
	Radar = { text = "GROUND ALL FLIGHTS", price = "no next target", color = Color3.fromRGB(190, 150, 255) },
	RadarTwo = { text = "GROUND ALL FLIGHTS", price = "no next target", color = Color3.fromRGB(190, 150, 255) },
}
local AREA_W, AREA_H = 520, 270
local HURRY_SECONDS = 10
local KEEP_OPEN_SECONDS = 0.7
-- What the callout buttons need (Callouts.luau): a column on each side of the
-- panel, or two rows under it. The panel is in the middle, so both sides count.
local CALL_COLUMN, CALL_ROWS = 97, 116
local HOLD_BEAT = 0.2
local HOME, AWAY = Vector3.new(0, 0, 20), 110 -- the hall and the yard. Further than this is not the base
-- One row for every console there is. Past this many live, the rows get thinner.
local ROWS = 10
local CROWDED = 5
-- On a phone the car's buttons start below the fourth.
local PHONE_ROWS = 4
-- On a hunting day: from where an alarm has its marker, how many the line holds,
-- how big the line is, and when a clock turns red.
local NEAR = 26
local LINE_MOST = 3
local LINE_W, LINE_H = 330, 22
local LINE_HURRY = 8

local WIRES: { [string]: Color3 } = {
	RED = Color3.fromRGB(235, 60, 50),
	BLUE = Color3.fromRGB(60, 130, 255),
	GREEN = Color3.fromRGB(60, 215, 120),
	GOLD = Color3.fromRGB(240, 185, 60),
	WHITE = Color3.fromRGB(232, 238, 242),
}

type Device = { wires: { string }, mark: string, number: number, lamp: string }
type Item = {
	id: number,
	kind: string,
	title: string,
	site: string,
	partner: string?,
	level: number,
	seed: number,
	endsAt: number,
	seconds: number,
	users: { number },
	holding: string?,
	turnedAt: number?,
	holdSeconds: number?,
	device: Device?,
	page: { string }?,
	cut: { number }?,
	retake: boolean?,
	ghost: boolean?,
	final: boolean?,
	hunt: boolean?,
	quickAt: number?,
}
type Bar = { back: Frame, slow: Frame, quick: Frame }
type Marker = { frame: Frame, title: TextLabel, time: TextLabel, arrow: TextLabel, stroke: UIStroke, scale: UIScale, bar: Bar }
type Panel = {
	id: number,
	kind: string,
	site: string,
	gui: ScreenGui,
	frame: Frame,
	area: Frame,
	bar: Frame,
	time: TextLabel,
	double: TextLabel?,
	scale: UIScale,
	height: number,
	hasCalls: boolean,
	stop: (() -> ())?,
	update: ((Item) -> ())?,
	isOver: boolean,
}

local player = Players.LocalPlayer
local CrisisHud = {}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function clock(seconds: number): string
	return tostring(math.max(0, math.ceil(seconds)))
end

local function isReduced(): boolean
	return GuiService.ReducedMotionEnabled
end

local function corner(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function layer(name: string, order: number, insets: Enum.ScreenInsets): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = insets
	gui.DisplayOrder = order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

-- A HUNTING DAY, AS PLAIN RULES (tests_pure/hunt_hud.spec.luau) -----------------

-- Which alarm has its marker, and which ones are in the line, the most urgent
-- first. An alarm is never in both. `spots` are the consoles, `from` is where the
-- player is, `playing` the id of the one whose panel is open: that is on the
-- screen already, and then there are no markers.
function CrisisHud.split(items: { Item }, spots: { [string]: Vector3 }, from: Vector3?, playing: number?): (Item?, string?, { Item })
	local near: Item?, name: string?, best = nil, nil, math.huge
	if from and not playing then
		for _, item in items do
			for _, site in { item.site, item.partner or item.site } do
				local spot = spots[site]
				local away = if item.hunt and spot then (spot - from).Magnitude else math.huge
				if away < best then
					near, name, best = item, site, away
				end
			end
		end
	end
	if best > NEAR then
		near, name = nil, nil
	end
	local far: { Item } = {}
	for _, item in items do
		if item.hunt and item ~= near and item.id ~= playing then
			table.insert(far, item)
		end
	end
	table.sort(far, function(a, b)
		if a.endsAt ~= b.endsAt then
			return a.endsAt < b.endsAt
		end
		return a.id < b.id
	end)
	return near, name, far
end

-- What is left of the clock as two shares of the whole bar, one after the other:
-- the slow part, and past it the part in which beating it still counts double.
function CrisisHud.bar(item: Item, time: number): (number, number)
	local whole = math.max(1, item.seconds or 1)
	local left = math.clamp((item.endsAt - time) / whole, 0, 1)
	local slow = math.clamp((item.endsAt - (item.quickAt or item.endsAt)) / whole, 0, 1)
	return math.min(left, slow), math.max(0, left - slow)
end

function CrisisHud.isQuick(item: Item, time: number): boolean
	return item.quickAt ~= nil and time <= item.quickAt
end

-- What a panel says when it is won. `hunt` is the round's Hunt, read.
function CrisisHud.won(item: Item, hunt: any, time: number): string
	-- While somebody is out there the trace stands still.
	if not item.hunt or (type(hunt) == "table" and hunt.stage == "Strike") then
		return "STOPPED"
	end
	local dots = if CrisisHud.isQuick(item, time) then 2 else 1
	if type(hunt) == "table" and type(hunt.most) == "number" and type(hunt.trace) == "number" then
		dots = math.min(dots, hunt.most - hunt.trace)
	end
	return if dots > 0 then `TRACED +{dots}` else "STOPPED"
end

function CrisisHud.lineClock(left: number): string
	local whole = math.max(0, math.ceil(left))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

-- The place of each entry in the line: x and width. What does not fit is counted
-- at the end.
function CrisisHud.slots(count: number): { { number } }
	local shown = math.min(count, LINE_MOST)
	local room = LINE_W - 12 - (if count > shown then 24 else 0)
	-- One or two are not spread out, so that each is read as one thing.
	local wide = math.min(150, room / math.max(1, shown))
	local from = if count > shown then 6 else (LINE_W - wide * shown) / 2
	local slots = {}
	for index = 1, shown do
		slots[index] = { from + (index - 1) * wide, wide }
	end
	return slots
end

-- How far to turn an arrow that points up: 0 is straight ahead, 90 to the right.
function CrisisHud.turn(view: CFrame, at: Vector3): number
	local flat = Vector3.new(1, 0, 1)
	local look, right = view.LookVector * flat, view.RightVector * flat
	local way = (at - view.Position) * flat
	return math.deg(math.atan2(way:Dot(right), way:Dot(look)))
end

-- A thin bar in two colours.
local function makeBar(parent: Instance, x: number, y: number, w: number, h: number): Bar
	local back = Kit.frame(parent, x, y, w, h, Kit.ROW)
	local slow = Kit.frame(back, 0, 0, 0, h, Kit.AMBER)
	local quick = Kit.frame(back, 0, 0, 0, h, Kit.CYAN)
	return { back = back, slow = slow, quick = quick }
end

local function drawBar(bar: Bar, item: Item, time: number, color: Color3)
	local slow, quick = CrisisHud.bar(item, time)
	bar.slow.BackgroundColor3 = color
	bar.slow.Size = UDim2.fromScale(slow, 1)
	bar.quick.Position = UDim2.fromScale(slow, 0)
	bar.quick.Size = UDim2.fromScale(quick, 1)
end

-- THE TWO KEYS --------------------------------------------------------------

local function startKeys(panel: Panel, send: (string, any?) -> ()): () -> ()
	local area = panel.area
	Kit.centered(area, 0, 8, AREA_W, 26, 20, Kit.WHITE).Text = "Hold both keys together. One of you at each console."
	local lamps: { [string]: Frame } = {}
	local function lamp(x: number, name: string)
		local f = Kit.frame(area, x, 54, 150, 74, Kit.ROW)
		corner(f, 6)
		Kit.stroke(f, Kit.CYAN, 0.6)
		Kit.centered(f, 0, 44, 150, 22, 17, Kit.DIM).Text = name
		local dot = Kit.frame(f, 64, 14, 22, 22, Kit.DIM)
		corner(dot, 11)
		lamps[name] = dot
	end
	local back = Kit.frame(area, 190, 84, 140, 12, Kit.ROW)
	corner(back, 6)
	local fill = Kit.frame(back, 0, 0, 0, 12, Kit.GREEN)
	corner(fill, 6)

	local isHeld, sentAt = false, 0
	local button, stroke = Kit.button(area, 110, 150, 300, 104, 26, function() end)
	button.Text = "HOLD THE KEY"
	corner(button, 8)
	local function hold(value: boolean)
		isHeld = value
		sentAt = 0
		button.BackgroundColor3 = if value then Kit.CYAN else Kit.ROW
		button.TextColor3 = if value then Kit.INK else Kit.WHITE
		stroke.Transparency = if value then 0 else 0.45
		if value then
			Sounds.play("Tap")
		end
	end
	button.MouseButton1Down:Connect(function()
		hold(true)
	end)
	local latest: Item? = nil
	panel.update = function(item: Item)
		latest = item
		if not lamps[item.site] then
			lamp(24, item.site)
			lamp(346, item.partner or "")
		end
		local holding = string.split(item.holding or "", ",")
		for name, dot in lamps do
			dot.BackgroundColor3 = if table.find(holding, name) then Kit.GREEN else Kit.DIM
		end
	end
	local ended = UserInputService.InputEnded:Connect(function(input)
		local isPress = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.Space
			or input.KeyCode == Enum.KeyCode.ButtonA
		if isPress and isHeld then
			hold(false)
		end
	end)
	local began = UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			hold(true)
		end
	end)
	local step = RunService.Heartbeat:Connect(function()
		if isHeld and os.clock() - sentAt > HOLD_BEAT then
			sentAt = os.clock()
			send("Hold")
		end
		local item = latest
		local turned = item and item.turnedAt or 0
		local done = if item and turned > 0 then math.clamp((now() - turned) / (item.holdSeconds or 3), 0, 1) else 0
		fill.Size = UDim2.fromOffset(140 * done, 12)
	end)
	return function()
		ended:Disconnect()
		began:Disconnect()
		step:Disconnect()
	end
end

-- THE DEVICE, AND ITS PAGE AT ANOTHER CONSOLE -------------------------------

local function startDevice(panel: Panel, device: Device, page: string, send: (string, any?) -> ()): () -> ()
	local area = panel.area
	Kit.centered(area, 0, 4, AREA_W, 24, 19, Kit.WHITE).Text = `Describe this. The page is at {page}.`

	local face = Kit.frame(area, 0, 36, AREA_W, 228, Color3.fromRGB(26, 29, 34))
	corner(face, 8)
	Kit.stroke(face, Color3.fromRGB(80, 88, 100), 0.2, 2)

	-- The left side has its mark, number and lamp.
	local plate = Kit.frame(face, 14, 14, 116, 200, Color3.fromRGB(12, 14, 17))
	corner(plate, 5)
	Kit.centered(plate, 0, 12, 116, 34, 26, Kit.AMBER).Text = device.mark
	Kit.centered(plate, 0, 58, 116, 52, 46, Kit.WHITE).Text = tostring(device.number)
	local lampDot = Kit.frame(plate, 42, 130, 32, 32, if device.lamp == "ON" then Kit.GREEN else Color3.fromRGB(38, 44, 50))
	corner(lampDot, 16)
	Kit.centered(plate, 0, 168, 116, 20, 15, Kit.DIM).Text = `LAMP {device.lamp}`

	-- The wires, top to bottom. Pressing one cuts it.
	local rows: { { button: TextButton, left: Frame, right: Frame } } = {}
	local pitch = 200 / #device.wires
	for index, name in device.wires do
		local y = 14 + (index - 1) * pitch
		local button, stroke = Kit.button(face, 144, y + 2, 362, pitch - 4, 16, function()
			Sounds.play("Tap")
			send("Cut", index)
		end)
		button.BackgroundTransparency = 0.65
		stroke.Transparency = 0.8
		corner(button, 4)
		local middle = (pitch - 4) / 2
		local color = WIRES[name] or Kit.WHITE
		local left = Kit.frame(button, 10, middle - 4, 140, 8, color)
		local right = Kit.frame(button, 150, middle - 4, 140, 8, color)
		corner(left, 4)
		corner(right, 4)
		local label = Kit.text(button, 300, 0, 60, pitch - 4, 14, color)
		label.Text = name
		rows[index] = { button = button, left = left, right = right }
	end

	panel.update = function(item: Item)
		for _, index in item.cut or {} do
			local row = rows[index]
			if row and row.button.Active then
				row.button.Active = false
				row.left.Size = UDim2.fromOffset(112, 8)
				row.left.Rotation = 5
				row.right.Position += UDim2.fromOffset(28, 0)
				row.right.Size = UDim2.fromOffset(112, 8)
				row.right.Rotation = -5
				-- It is still here, so that was the wrong one.
				Sounds.play("Bad")
			end
		end
	end
	return function() end
end

local function startPage(panel: Panel, page: { string }, device: string)
	local area = panel.area
	local paper = Kit.frame(area, 0, 0, AREA_W, AREA_H, Color3.fromRGB(222, 215, 196))
	corner(paper, 3)
	local ink = Color3.fromRGB(38, 34, 30)
	local face = Font.fromEnum(Enum.Font.SpecialElite)
	local title = Kit.text(paper, 22, 12, 476, 24, 19, ink)
	title.FontFace = face
	title.Text = `The device is at {device}. Read this out.`
	for index, line in page do
		local label = Kit.text(paper, 22, 44 + (index - 1) * 48, 476, 46, 21, ink)
		label.FontFace = face
		label.Text = `{index}. {line}`
		Kit.fit(label)
	end
	local foot = Kit.text(paper, 22, 240, 476, 20, 15, ink)
	foot.FontFace = face
	foot.Text = "Stop at the first that fits. Count from the top."
end

-- EVERYTHING ELSE -------------------------------------------------------------

local started = false

function CrisisHud.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true

	local remote = round:WaitForChild("RequestCrisis") :: RemoteEvent
	local consoles = room:WaitForChild("Consoles")
	local items: { Item } = {}
	local listing: { Item } = {} -- those that are in the list: not on a hunting day
	local markers: { [string]: Marker } = {}
	local beacons: { [string]: PointLight } = {}
	local panel: Panel? = nil

	-- The list. What is left of the base is in the box at the top (PhaseHud.luau).
	local hud = layer("CrisisList", 5, Enum.ScreenInsets.CoreUISafeInsets)
	hud.Enabled = false
	local holder = Kit.frame(hud, 0, 0, 256, 260, Kit.BACK, 1)
	holder.AnchorPoint = Vector2.new(1, 0)
	holder.Position = UDim2.new(1, -10, 0, 6)
	local holderScale = Instance.new("UIScale")
	holderScale.Parent = holder
	type Row = { frame: Frame, title: TextLabel, time: TextLabel, fill: Frame }
	local rows: { Row } = {}
	for index = 1, ROWS do
		local f = Kit.frame(holder, 0, (index - 1) * 36, 256, 32, Kit.INK, 0.25)
		corner(f, 4)
		f.Visible = false
		local title = Kit.text(f, 10, 0, 200, 28, 17, Kit.WHITE)
		title.TextWrapped = false
		title.TextTruncate = Enum.TextTruncate.AtEnd
		local time = Kit.text(f, 206, 0, 40, 28, 19, Kit.AMBER)
		time.TextXAlignment = Enum.TextXAlignment.Right
		rows[index] = { frame = f, title = title, time = time, fill = Kit.frame(f, 0, 29, 256, 3, Kit.AMBER) }
	end

	local function isPhone(): boolean
		local camera = Workspace.CurrentCamera
		return camera ~= nil and camera.ViewportSize.Y < 500
	end
	-- How many rows show a strike. When there are more, the last row counts them.
	local listed = 0
	local most = ROWS
	local function rowPitch(): number
		return if not isPhone() and #listing > CROWDED then 26 else 36
	end
	local function layRows()
		listed = if #listing > most then most - 1 else #listing
		local pitch = rowPitch()
		local tall = if pitch < 36 then 24 else 32
		for index, row in rows do
			row.frame.Position = UDim2.fromOffset(0, (index - 1) * pitch)
			row.frame.Size = UDim2.fromOffset(256, tall)
			row.title.Size = UDim2.fromOffset(200, tall - 3)
			row.time.Size = UDim2.fromOffset(40, tall - 3)
			row.fill.Position = UDim2.fromOffset(0, tall - 3)
			local item = if index <= listed then listing[index] else nil
			local isCount = index == listed + 1 and #listing > listed
			row.frame.Visible = item ~= nil or isCount
			row.fill.Visible = item ~= nil
			if item then
				row.title.Text = if item.retake
					then `EON HAS {item.site}`
					-- The places first: both do not fit after a long title.
					elseif item.partner then `{item.site} + {item.partner}  {item.title}`
					else `{item.title}  {item.site}`
			elseif isCount then
				row.title.Text = `+{#listing - listed} MORE`
				row.time.Text = ""
			end
		end
	end

	-- Beside the box at the top, or under it where the two would meet, and never
	-- down to an open mini game.
	local function putList()
		local isSmall = isPhone()
		local size = if isSmall then 0.72 else 1
		local origin = PhaseHud.origin()
		local from = hud.AbsolutePosition - origin
		local left = if isSmall then from.X + 6 else from.X + hud.AbsoluteSize.X - 10 - 256 * size
		local right = left + 256 * size
		local top = from.Y + 6
		local bar = PhaseHud.rect()
		if bar and bar.Min.X < right + 6 and bar.Max.X > left - 6 then
			top = math.max(top, bar.Max.Y + 6)
		end
		local pitch = rowPitch() * size
		local new = if isSmall then PHONE_ROWS else ROWS
		if panel then
			local taken: { Instance } = { panel.frame }
			local calls = panel.gui:FindFirstChild("Callouts")
			for _, button in if calls and calls:IsA("Frame") and calls.Visible then calls:GetChildren() else {} do
				table.insert(taken, button)
			end
			for _, box in taken do
				if box:IsA("GuiObject") then
					local at = box.AbsolutePosition - origin
					if at.X < right and at.X + box.AbsoluteSize.X > left then
						new = math.clamp(math.floor((at.Y - 4 - top) / pitch), 0, new)
					end
				end
			end
		end
		holderScale.Scale = size
		holder.AnchorPoint = Vector2.new(if isSmall then 0 else 1, 0)
		holder.Position = UDim2.new(if isSmall then 0 else 1, if isSmall then 6 else -10, 0, top - from.Y)
		if new ~= most then
			most = new
			layRows()
		end
		local count = math.min(#listing, listed + 1)
		DutyHud.setList(if count > 0 then Rect.new(left, top, right, top + count * pitch) else nil)
	end

	local blindNote = Kit.text(holder, 10, 4, 246, 24, 17, Kit.RED)
	blindNote.Text = "NO TELEMETRY. USE YOUR EYES"
	blindNote.Visible = false

	-- Markers over the consoles. Off screen, they slide along the edge.
	local over = layer("CrisisMarkers", 4, Enum.ScreenInsets.None)
	local function markerFor(name: string): Marker
		local found = markers[name]
		if found then
			return found
		end
		local f = Kit.frame(over, 0, 0, 164, 40, Kit.INK, 0.2)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		local markerScale = Instance.new("UIScale")
		markerScale.Parent = f
		f.Visible = false
		corner(f, 5)
		local stroke = Kit.stroke(f, Kit.AMBER, 0.2, 2)
		local title = Kit.text(f, 8, 2, 122, 20, 16, Kit.WHITE)
		title.TextWrapped = false
		title.TextTruncate = Enum.TextTruncate.AtEnd
		local arrow = Kit.text(f, 8, 21, 118, 17, 15, Kit.DIM)
		local time = Kit.text(f, 120, 0, 38, 40, 23, Kit.AMBER)
		time.TextXAlignment = Enum.TextXAlignment.Right
		local bar = makeBar(f, 8, 36, 148, 3)
		bar.back.Visible = false
		local new = { frame = f, title = title, time = time, arrow = arrow, stroke = stroke, scale = markerScale, bar = bar }
		markers[name] = new
		return new
	end

	-- THE LINE under the trace, on a hunting day.
	local spots: { [string]: Vector3 } = {}
	for _, marker in consoles:GetChildren() do
		if marker:IsA("BasePart") then
			spots[marker.Name] = marker.Position
		end
	end
	local lineGui = layer("HuntAlarms", 6, Enum.ScreenInsets.DeviceSafeInsets)
	lineGui.Enabled = false
	local line = Kit.frame(lineGui, 0, 0, LINE_W, LINE_H, Kit.INK, 1)
	line.AnchorPoint = Vector2.new(0.5, 0)
	-- As wide as what is in it.
	local plate = Kit.frame(line, 0, 0, LINE_W, LINE_H, Kit.INK, 0.2)
	corner(plate, 4)
	local lineScale = Instance.new("UIScale")
	lineScale.Parent = line
	type Entry = { frame: Frame, arrow: Frame, label: TextLabel, bar: Bar, dot: TextLabel, heads: { Frame } }
	local entries: { Entry } = {}
	for index = 1, LINE_MOST do
		local f = Kit.frame(line, 0, 0, 10, LINE_H, Kit.INK, 1)
		f.Name = `Alarm{index}`
		f.Visible = false
		-- An arrow head of two bars. It turns as one.
		local arrow = Kit.frame(f, 5, 3, 14, 14, Kit.INK, 1)
		local heads = {}
		for side = -1, 1, 2 do
			local head = Kit.frame(arrow, 0, 0, 3, 11, Kit.AMBER)
			head.AnchorPoint = Vector2.new(0.5, 0.5)
			head.Position = UDim2.fromOffset(7 + side * 3, 7)
			head.Rotation = -side * 40
			table.insert(heads, head)
		end
		local label = Kit.text(f, 23, 0, 10, 18, 16, Kit.WHITE)
		label.Name = "Words"
		label.TextWrapped = false
		Kit.fit(label)
		local dot = Kit.centered(f, -5, 0, 10, 18, 16, Kit.DIM)
		dot.Text = "·"
		entries[index] = { frame = f, arrow = arrow, label = label, bar = makeBar(f, 5, LINE_H - 4, 10, 2), dot = dot, heads = heads }
	end
	local moreLabel = Kit.centered(line, LINE_W - 28, 0, 24, LINE_H - 3, 14, Kit.WHITE)
	local nearName: string? = nil
	local far: { Item } = {}

	local function putLine()
		local y, size, isUp = PhaseHud.row("Alarms")
		line.Position = UDim2.new(0.5, 0, 0, y)
		lineScale.Scale = size
		lineGui.Enabled = isUp and #far > 0
	end
	PhaseHud.follow(putLine)

	-- Who has the marker and who is in the line. Ten times a second at most.
	local function sortOut()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local from = if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root.Position else nil
		local _, name, others = CrisisHud.split(items, spots, from, if panel then panel.id else nil)
		nearName, far = name, others
		if from and ((from - HOME) * Vector3.new(1, 0, 1)).Magnitude > AWAY then
			far = {} -- out on a strike there is enough to look at
		end
		PhaseHud.reserve("Alarms", if #far > 0 then LINE_H else 0)
		putLine()
		local time = now()
		local slots = CrisisHud.slots(#far)
		local first, last = slots[1], slots[#slots]
		if first and last then
			plate.Position = UDim2.fromOffset(first[1], 0)
			plate.Size = UDim2.fromOffset(last[1] + last[2] - first[1] + (if #far > #slots then 26 else 0), LINE_H)
		end
		for index, entry in entries do
			local item, slot = far[index], slots[index]
			entry.frame.Visible = item ~= nil
			if not item or not slot then
				continue
			end
			entry.frame.Position = UDim2.fromOffset(slot[1], 0)
			entry.frame.Size = UDim2.fromOffset(slot[2], LINE_H)
			entry.label.Size = UDim2.fromOffset(slot[2] - 28, 18)
			entry.bar.back.Size = UDim2.fromOffset(slot[2] - 10, 2)
			entry.dot.Visible = index > 1
			local left = item.endsAt - time
			local color = if left <= LINE_HURRY then Kit.RED else Kit.AMBER
			entry.label.Text = `{item.site} {CrisisHud.lineClock(left)}`
			entry.label.TextColor3 = if left <= LINE_HURRY then Kit.RED else Kit.WHITE
			for _, head in entry.heads do
				head.BackgroundColor3 = color
			end
			drawBar(entry.bar, item, time, color)
		end
		moreLabel.Visible = #far > LINE_MOST
		moreLabel.Text = `+{#far - LINE_MOST}`
	end

	-- Every wall console has a screen of its own.
	local faces: { [string]: { title: TextLabel, note: TextLabel, back: Frame } } = {}
	for _, marker in consoles:GetChildren() do
		if not marker:IsA("BasePart") then
			continue
		end
		local light = Instance.new("PointLight")
		light.Color = RED_LIGHT
		light.Range = 18
		light.Brightness = 0
		light.Shadows = Config.BiggerBase -- or an alarm shines through the floor
		light.Parent = marker
		beacons[marker.Name] = light
		local model = consoles:FindFirstChild(marker.Name .. "Console")
		local face = model and model:FindFirstChild("Face")
		if face and face:IsA("BasePart") then
			local gui = Kit.screen(face, 50)
			gui.Face = Enum.NormalId.Front
			local back = Kit.backing(gui, 240, 150)
			Kit.grid(back, 240, 150, 30, Kit.CYAN)
			local title = Kit.centered(back, 0, 34, 240, 40, 34, Kit.CYAN)
			local note = Kit.centered(back, 6, 82, 228, 34, 24, Kit.DIM)
			title.Text = marker.Name
			note.Text = "NORMAL"
			faces[marker.Name] = { title = title, note = note, back = back }
		end
	end

	local function find(id: number): Item?
		for _, item in items do
			if item.id == id then
				return item
			end
		end
		return nil
	end

	-- Walking, jumping and the prompts stop while a panel is open.
	local function setBusy(isBusy: boolean)
		player:SetAttribute("InPanel", if isBusy then true else nil)
		ProximityPromptService.Enabled = not isBusy
		task.spawn(function()
			local scripts = player:FindFirstChild("PlayerScripts")
			local module = scripts and scripts:FindFirstChild("PlayerModule")
			if module and module:IsA("ModuleScript") then
				local controls = (require(module) :: any):GetControls()
				if isBusy then
					controls:Disable()
				else
					controls:Enable()
				end
			end
		end)
	end

	local function stopGame(p: Panel)
		local stop = p.stop
		p.stop = nil
		if stop then
			stop()
		end
	end

	local function close(tellServer: boolean)
		local p = panel
		if not p then
			return
		end
		panel = nil
		stopGame(p)
		p.gui:Destroy()
		GuiService.SelectedObject = nil
		setBusy(false)
		if tellServer then
			remote:FireServer("Close", p.id)
		end
	end

	-- Shows how it went for a moment, then closes.
	local function finish(p: Panel, text: string, color: Color3)
		if p.isOver then
			return
		end
		p.isOver = true
		p.bar.BackgroundColor3 = color
		p.time.Text = ""
		local note = Kit.centered(p.frame, 14, 150, AREA_W, 60, 44, color)
		note.ZIndex = 20
		note.TextStrokeTransparency = 0.3
		note.Text = text
		task.delay(KEEP_OPEN_SECONDS, function()
			if panel == p then
				close(true)
			end
		end)
	end

	local function shake(p: Panel)
		if isReduced() then
			return
		end
		task.spawn(function()
			for step = 5, 0, -1 do
				if panel ~= p then
					return
				end
				local side = if step % 2 == 0 then 1 else -1
				p.frame.Position = UDim2.new(0.5, side * step * 2.5, 0.5, 0)
				task.wait(0.03)
			end
		end)
	end

	local function fit(p: Panel)
		local size = p.gui.AbsoluteSize
		local scale = math.min((size.Y - 12) / p.height, (size.X - 24) / W)
		if p.hasCalls then
			-- Small enough that the buttons are on the picture, one way or the other.
			local beside = (size.X - CALL_COLUMN * 2) / W
			local under = (size.Y - CALL_ROWS * 2) / p.height
			scale = math.min(scale, math.max(beside, under))
		end
		p.scale.Scale = math.clamp(scale, 0.5, 1.35)
	end

	local function open(item: Item, site: string)
		close(true)
		local dump = if item.retake or item.final or item.ghost or item.hunt then nil else DUMPS[item.kind]
		local height = if dump then H + DUMP_H else H
		local gui = layer("CrisisPanel", 50, Enum.ScreenInsets.DeviceSafeInsets)
		local frame = Kit.frame(gui, 0, 0, W, height, Kit.BACK, 0.04)
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.Active = true
		Kit.stroke(frame, Kit.CYAN, 0.3)
		local scale = Instance.new("UIScale")
		scale.Parent = frame
		local bar = Kit.frame(frame, 0, 0, W, BAR_H, Kit.AMBER)
		local title = Kit.text(bar, 14, 0, 340, BAR_H, 22, Kit.INK)
		title.Text = if item.retake then `TAKE BACK {site}` else `{item.title}  {site}`
		Kit.fit(title)
		local time = Kit.text(bar, 372, 0, 90, BAR_H, 26, Kit.INK)
		time.TextXAlignment = Enum.TextXAlignment.Right
		local double: TextLabel? = nil
		if item.hunt then
			-- Out once it does not pay double any more.
			local badge = Kit.centered(bar, 380, 9, 36, BAR_H - 18, 20, Kit.CYAN)
			badge.Name = "Double"
			badge.BackgroundColor3 = Kit.INK
			badge.BackgroundTransparency = 0
			badge.Text = "x2"
			badge.Visible = CrisisHud.isQuick(item, now())
			corner(badge, 4)
			double = badge
		end
		local leave = Kit.button(bar, W - 76, 0, 76, BAR_H, 16, function()
			close(true)
		end)
		leave.BackgroundColor3 = Kit.INK
		leave.Selectable = false
		leave.Modal = true -- frees the mouse, even in first person
		local preferred = UserInputService.PreferredInput
		leave.Text = if preferred == Enum.PreferredInput.Touch
			then "LEAVE"
			elseif preferred == Enum.PreferredInput.Gamepad then "B  EXIT"
			else "Q  EXIT"
		local goal = Kit.centered(frame, 14, 45, AREA_W, 24, 18, Kit.WHITE)
		local area = Kit.frame(frame, 14, 70, AREA_W, AREA_H, Kit.BACK, 1)
		area.Name = "Area"

		local p: Panel = {
			id = item.id,
			kind = item.kind,
			site = site,
			gui = gui,
			frame = frame,
			area = area,
			bar = bar,
			time = time,
			double = double,
			scale = scale,
			height = height,
			hasCalls = item.partner ~= nil and not item.ghost and not GAMES[item.kind],
			stop = nil,
			update = nil,
			isOver = false,
		}
		panel = p
		fit(p)
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			fit(p)
		end)
		setBusy(true)
		remote:FireServer("Open", item.id)
		Sounds.play("Open")

		local function send(action: string, extra: any?)
			remote:FireServer(action, item.id, extra)
		end
		if item.ghost then
			-- Nothing is wrong here. EON wanted the time.
			Sounds.play("Bad")
			goal.Text = "Nothing is wrong with this console."
			finish(p, "FALSE ALARM", Kit.RED)
			return
		end
		if dump then
			local held = 0
			local isDown = false
			local button, stroke = Kit.button(frame, 14, H - 2, AREA_W, DUMP_H - 8, 19, function() end)
			button.Text = `HOLD: {dump.text}  ({dump.price})`
			button.TextColor3 = dump.color
			button.ClipsDescendants = true
			stroke.Color = dump.color
			local fill = Kit.frame(button, 0, 0, 0, DUMP_H - 8, dump.color, 0.6)
			fill.ZIndex = 2
			button.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					isDown = true
				end
			end)
			button.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseMovement
				then
					isDown = false
				end
			end)
			task.spawn(function()
				while panel == p and not p.isOver do
					local dt = RunService.Heartbeat:Wait()
					local isPad = UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonX)
						or UserInputService:IsKeyDown(Enum.KeyCode.R)
					held = if isDown or isPad then held + dt / DUMP_SECONDS else math.max(0, held - dt * 3)
					fill.Size = UDim2.new(math.clamp(held, 0, 1), 0, 1, 0)
					if held >= 1 then
						send("Dump")
						stopGame(p)
						Sounds.play(if item.kind == "Breakers" then "Breaker" elseif item.kind == "Valves" or item.kind == "ValvesTwo" then "Valve" else "Bolt")
						finish(p, "GIVEN UP", dump.color)
					end
				end
			end)
		end
		local game_ = GAMES[item.kind]
		if game_ then
			goal.Text = game_.goal
			p.stop = game_.start(area, item.level, item.seed, {
				win = function()
					local words = "STOPPED"
					if item.hunt then
						local ok, hunt = pcall(function()
							return HttpService:JSONDecode(round:GetAttribute("Hunt") :: string)
						end)
						words = CrisisHud.won(item, if ok then hunt else nil, now())
					end
					send("Win")
					stopGame(p)
					finish(p, words, Kit.GREEN)
				end,
				slip = function()
					send("Slip")
					shake(p)
				end,
				sound = Sounds.play,
				isTouch = preferred == Enum.PreferredInput.Touch,
				isGamepad = preferred == Enum.PreferredInput.Gamepad,
				isShort = item.hunt == true,
			})
		elseif DUOS[item.kind] and item.partner then
			local isFirst = site == item.site
			goal.Text = `{site}  +  {if isFirst then item.partner else item.site}`
			local marker = consoles:FindFirstChild(item.site)
			local view = DUOS[item.kind].start(area, if isFirst then 1 else 2, {
				send = send,
				shake = function()
					shake(p)
				end,
				sound = Sounds.play,
				isGamepad = preferred == Enum.PreferredInput.Gamepad,
			})
			local function read()
				local text = if marker then marker:GetAttribute("Duo") else nil
				if type(text) == "string" and text ~= "" then
					local state = HttpService:JSONDecode(text)
					if state.id == item.id then
						view.draw(state)
					end
				end
			end
			local link = if marker then marker:GetAttributeChangedSignal("Duo"):Connect(read) else nil
			-- Green once there are two of them on it. When one goes, the game
			-- carries on for the other, who has to be told.
			local both = goal.Text
			local wasTogether = false
			p.update = function(latest: Item)
				local isTogether = #latest.users >= 2
				wasTogether = wasTogether or isTogether
				local isLeft = wasTogether and not isTogether
				goal.Text = if isLeft then "YOUR PARTNER LEFT. KEEP GOING" else both
				goal.TextColor3 = if isTogether then Kit.GREEN elseif isLeft then Kit.AMBER else Kit.WHITE
			end
			p.stop = function()
				if link then
					link:Disconnect()
				end
				view.stop()
			end
			read()
		elseif item.kind == "Keys" then
			p.stop = startKeys(p, send)
		elseif item.device and item.page then
			if site == item.site then
				p.stop = startDevice(p, item.device, item.partner or "", send)
				goal.Text = "One of these wires stops it"
			else
				startPage(p, item.page, item.site)
				goal.Text = "You cannot see the device. Ask"
			end
		end
		if item.partner and not game_ then
			-- Words for a player without a voice, beside the panel.
			local stopCalls = Callouts.start(gui, frame, consoles:FindFirstChild(item.site), item, if site == item.site then 1 else 2, send)
			local stop = p.stop
			p.stop = function()
				stopCalls()
				if stop then
					stop()
				end
			end
			-- Only while there is somebody to hear them.
			local calls = gui:FindFirstChild("Callouts")
			local update = p.update
			p.update = function(latest: Item)
				if calls and calls:IsA("Frame") then
					calls.Visible = #latest.users >= 2
				end
				if update then
					update(latest)
				end
			end
		end
		if p.update then
			p.update(item)
		end
	end

	for _, marker in consoles:GetChildren() do
		local prompt = marker:FindFirstChild("CrisisPrompt")
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.Triggered:Connect(function()
				for _, item in items do
					if (item.site == marker.Name or item.partner == marker.Name) and not panel then
						open(item, marker.Name)
						return
					end
				end
			end)
		end
	end
	UserInputService.InputBegan:Connect(function(input)
		if panel and (input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonB) then
			close(true)
		end
	end)
	-- A respawn takes a player away from the console. So does dying, some seconds
	-- before it: the partner must not wait for a body on the floor.
	player.CharacterRemoving:Connect(function()
		close(true)
	end)
	local function watchLife(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(function()
				close(true)
			end)
		end
	end
	player.CharacterAdded:Connect(watchLife)
	if player.Character then
		task.spawn(watchLife, player.Character)
	end

	-- Sparks and smoke where a strike got through, and a jolt for everyone near.
	local function burst(name: string)
		local marker = consoles:FindFirstChild(name)
		if not marker or not marker:IsA("BasePart") then
			return
		end
		local sparks = Instance.new("ParticleEmitter")
		sparks.Rate = 0
		sparks.Lifetime = NumberRange.new(0.4, 1)
		sparks.Speed = NumberRange.new(10, 22)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Acceleration = Vector3.new(0, -40, 0)
		sparks.Size = NumberSequence.new(0.18, 0)
		sparks.LightEmission = 1
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 220, 150), Color3.fromRGB(255, 90, 30))
		sparks.Parent = marker
		local smoke = Instance.new("ParticleEmitter")
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Rate = 9
		smoke.Lifetime = NumberRange.new(2, 3.5)
		smoke.Speed = NumberRange.new(1.5, 3)
		smoke.SpreadAngle = Vector2.new(25, 25)
		smoke.Size = NumberSequence.new(1, 4)
		smoke.Transparency = NumberSequence.new(0.6, 1)
		smoke.Color = ColorSequence.new(Color3.fromRGB(70, 72, 78))
		smoke.Parent = marker
		sparks:Emit(60)
		task.delay(6, function()
			smoke.Enabled = false
			task.wait(4)
			smoke:Destroy()
			sparks:Destroy()
		end)
		local camera = Workspace.CurrentCamera
		if camera and not isReduced() then
			local reach = 1 - math.clamp((camera.CFrame.Position - marker.Position).Magnitude / 90, 0, 0.8)
			task.spawn(function()
				for step = 14, 1, -1 do
					local size = reach * step / 14 * 0.012
					camera.CFrame *= CFrame.Angles((math.random() - 0.5) * size * 2, (math.random() - 0.5) * size * 2, 0)
					RunService.RenderStepped:Wait()
				end
			end)
		end
	end

	-- Anything lying near a console under attack gives up its prompt, or E
	-- would pick up a tablet while the base burns.
	local quieted: { [ProximityPrompt]: boolean } = {}
	local function quiet(touched: { [string]: any })
		for prompt in quieted do
			prompt.Enabled = true
		end
		table.clear(quieted)
		if next(touched) == nil then
			return
		end
		for _, prompt in CollectionService:GetTagged("SmallPrompt") do
			local spot = prompt.Parent
			if prompt:IsA("ProximityPrompt") and prompt.Enabled and spot and spot:IsA("BasePart") then
				for site in touched do
					local marker = consoles:FindFirstChild(site)
					if marker and marker:IsA("BasePart") and (marker.Position - spot.Position).Magnitude < 14 then
						quieted[prompt] = true
						prompt.Enabled = false
						break
					end
				end
			end
		end
	end

	-- What a marker says about who is on it already, so that two people do not run
	-- to one place, and the second end of a strike for two gets its second player.
	local function crewLine(item: Item, name: string): string
		local here, there = 0, 0
		for _, id in item.users do
			if id == player.UserId then
				continue
			end
			local other = Players:GetPlayerByUserId(id)
			local root = other and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
			local mine = consoles:FindFirstChild(name)
			local far = consoles:FindFirstChild(if name == item.site then item.partner or name else item.site)
			local isFar = root
				and root:IsA("BasePart")
				and mine
				and mine:IsA("BasePart")
				and far
				and far:IsA("BasePart")
				and (root.Position - far.Position).Magnitude < (root.Position - mine.Position).Magnitude
			if isFar then
				there += 1
			else
				here += 1
			end
		end
		if here > 0 then
			return "SOMEONE IS ON IT"
		elseif not item.partner or #Players:GetPlayers() < 2 then
			-- Alone, either end will do.
			return name
		end
		return if there > 0 then "NEEDS ONE MORE" else "NEEDS TWO"
	end

	-- Drawn when the list changes.
	local function draw()
		local ok, list = pcall(function()
			return HttpService:JSONDecode(round:GetAttribute("Crises") :: string)
		end)
		local before = items
		items = if ok and type(list) == "table" then list else {}
		local isNew = false
		for _, item in items do
			local isKnown = false
			for _, old in before do
				isKnown = isKnown or old.id == item.id
			end
			isNew = isNew or not isKnown
		end
		if isNew and (#items == 0 or not items[#items].retake) then
			Sounds.play("Alert")
		elseif #items < #before then
			-- "Struck" follows at once if this was a loss.
			local struckAt = 0
			local struck = round:GetAttribute("Struck")
			if type(struck) == "string" and struck ~= "" then
				struckAt = HttpService:JSONDecode(struck).at
			end
			task.delay(0.15, function()
				local latest = round:GetAttribute("Struck")
				local at = if type(latest) == "string" and latest ~= "" then HttpService:JSONDecode(latest).at else 0
				if at == struckAt and round:GetAttribute("State") ~= "Result" then
					Sounds.play("Clear")
				end
			end)
		end

		-- The one that runs out first is on top. What EON already has comes last.
		table.sort(items, function(a, b)
			local isA, isB = a.retake == true, b.retake == true
			if isA ~= isB then
				return isB
			elseif a.endsAt ~= b.endsAt then
				return a.endsAt < b.endsAt
			end
			return a.id < b.id
		end)

		listing = {}
		for _, item in items do
			if not item.hunt then
				table.insert(listing, item)
			end
		end
		local isAssault = round:GetAttribute("State") == "Assault"
		hud.Enabled = isAssault or #items > 0
		sortOut()

		local touched: { [string]: Item } = {}
		layRows()
		putList()
		for _, item in items do
			touched[item.site] = item
			if item.partner then
				touched[item.partner] = item
			end
		end
		quiet(touched)
		for name in beacons do
			local item = touched[name]
			local marker = markerFor(name)
			marker.frame.Visible = item ~= nil and (not item.hunt or name == nearName)
			if item then
				marker.bar.back.Visible = item.hunt == true
				marker.title.Text = if item.retake then "TAKE IT BACK" elseif item.final then "SHUT IT OUT" else item.title
				marker.arrow.Text = crewLine(item, name)
			end
			local face = faces[name]
			if face then
				-- A console never lies. That is how to tell a false alarm.
				local isReal = item ~= nil and not item.ghost
				face.title.TextColor3 = if isReal then Kit.RED else Kit.CYAN
				face.note.Text = if item and isReal then item.title else "NORMAL"
				face.note.TextColor3 = if isReal then Kit.WHITE else Kit.DIM
			end
		end

		local p = panel
		if p and not p.isOver then
			local item = find(p.id)
			if item then
				if p.update then
					p.update(item)
				end
			else
				-- Gone from the list: beaten by the crew, or lost.
				task.delay(0.1, function()
					if panel ~= p or p.isOver then
						return
					end
					local struck = round:GetAttribute("Struck")
					local isLost = false
					if type(struck) == "string" and struck ~= "" then
						local hit = HttpService:JSONDecode(struck)
						isLost = hit.kind == p.kind and now() - hit.at < 1.5
					end
					stopGame(p)
					if not isLost then
						Sounds.play("Good")
					end
					local loss = if p.kind == "Faces" then "BOOM" else "TOO LATE"
					finish(p, if isLost then loss else "STOPPED", if isLost then Kit.RED else Kit.GREEN)
				end)
			end
		end
	end

	-- The console EON wants next glows a faint amber, for whoever is looking.
	local function glowNext(lit: { [string]: boolean })
		local isOn = round:GetAttribute("State") == "Assault"
			and ((round:GetAttribute("Blind") or 0) :: number) < now()
		local wanted = if isOn then round:GetAttribute("NextTarget") else nil
		for name, light in beacons do
			if lit[name] then
				continue
			end
			if name == wanted then
				light.Color = Kit.AMBER
				light.Brightness = if isReduced() then 0.7 else 0.7 + math.sin(now() * 2) * 0.4
			elseif light.Brightness ~= 0 then
				light.Brightness = 0
			end
		end
	end

	-- The clocks, the lights and the markers.
	local textAt = 0
	local wasPhone = isPhone()
	RunService.RenderStepped:Connect(function()
		if #items == 0 and not panel then
			glowNext({})
			return
		end
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local time = now()
		local isTextDue = os.clock() - textAt > 0.1
		if isTextDue then
			textAt = os.clock()
			-- On a phone the right side belongs to the thumb buttons.
			local isSmall = isPhone()
			if isSmall ~= wasPhone then
				wasPhone = isSmall
				layRows()
			end
			putList()
			sortOut()
			for name, marker in markers do
				marker.scale.Scale = (if isSmall then 0.8 else 1) * DutyHud.size(name)
			end
		end
		local view = camera.ViewportSize
		local middle = view / 2
		local lit: { [string]: boolean } = {}
		local p = panel
		-- The links are cut: no list and no markers until they are back.
		local isBlind = ((round:GetAttribute("Blind") or 0) :: number) > time
		blindNote.Visible = isBlind
		for index, row in rows do
			row.frame.Visible = not isBlind and index <= math.min(#listing, listed + 1)
		end
		for index, entry in entries do
			local item = far[index]
			local spot = if item then spots[item.site] else nil
			if spot then
				entry.arrow.Rotation = CrisisHud.turn(camera.CFrame, spot)
			end
		end
		local index = 0
		for _, item in items do
			local left = item.endsAt - time
			local isHurry = left < (if item.hunt then LINE_HURRY else HURRY_SECONDS)
			local color = if isHurry or item.retake then Kit.RED else Kit.AMBER
			if not item.hunt then
				index += 1
			end
			local row = if not item.hunt and index <= listed then rows[index] else nil
			if row and isTextDue then
				row.time.Text = if item.retake then "" else clock(left)
				row.time.TextColor3 = color
				row.fill.BackgroundColor3 = color
				row.fill.Size = UDim2.fromOffset(if item.retake then 256 else 256 * math.clamp(left / item.seconds, 0, 1), 3)
			end
			for _, name in { item.site, item.partner or item.site } do
				if lit[name] then
					continue
				end
				lit[name] = true
				local spot = consoles:FindFirstChild(name) :: BasePart?
				local marker = markers[name]
				if not spot or not marker then
					continue
				end
				-- A slow swell, never a flash.
				beacons[name].Color = RED_LIGHT
				beacons[name].Brightness = if isReduced() then 1.6 else 1.6 + math.sin(time * 4) * 0.9
				if item.hunt and name ~= nearName then
					marker.frame.Visible = false
					continue
				end
				marker.frame.Visible = p == nil and not isBlind
				local at = camera:WorldToViewportPoint(spot.Position + Vector3.new(0, 3.2, 0))
				local away = Vector2.new(at.X, at.Y) - middle
				if at.Z < 0 then
					away = -away
					-- Behind us: keep it on the edge.
					if away.Magnitude < 1 then
						away = Vector2.new(0, 1)
					end
					away = away.Unit * view.Magnitude
				end
				local put = DutyHud.place(away, Vector2.new(168, 44) * marker.scale.Scale, view)
				marker.frame.Position = UDim2.fromOffset(put.X, put.Y)
				if isTextDue then
					marker.time.Text = if item.retake then "!" else clock(left)
					marker.time.TextColor3 = color
					marker.stroke.Color = color
					if item.hunt then
						drawBar(marker.bar, item, time, color)
					end
				end
			end
			if p and p.id == item.id and not p.isOver and isTextDue then
				p.time.Text = if item.retake then "" else clock(left)
				p.bar.BackgroundColor3 = color
				if p.double then
					p.double.Visible = CrisisHud.isQuick(item, time)
				end
			end
		end
		glowNext(lit)
	end)

	local isWaiting = false
	local function drawSoon()
		if not isWaiting then
			isWaiting = true
			task.defer(function()
				isWaiting = false
				draw()
			end)
		end
	end
	for _, name in { "Crises", "State" } do
		round:GetAttributeChangedSignal(name):Connect(drawSoon)
	end
	-- "NEEDS TWO" depends on how many there are.
	Players.PlayerAdded:Connect(drawSoon)
	Players.PlayerRemoving:Connect(function()
		task.delay(0.2, drawSoon)
	end)
	round:GetAttributeChangedSignal("Struck"):Connect(function()
		local struck = round:GetAttribute("Struck")
		if type(struck) == "string" and struck ~= "" then
			burst(HttpService:JSONDecode(struck).site)
			Sounds.play("Strike")
		end
	end)
	draw()
end

return CrisisHud
