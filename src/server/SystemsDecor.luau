--!strict
-- The machinery around POWER, WATER and SILOS, so each can be told apart from
-- across the room without reading its sign. Only shapes here: the client moves
-- and lights them (client/Machines.luau).
--
-- Everything is placed in the station's own frame: +Z is where the player
-- stands, -Z is behind the monitors, and the desk is 11.6 wide and 4 deep.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Base = require(ReplicatedStorage.Shared.Base)
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)
local WaterRoom = require(script.Parent.WaterRoom)

local DARK, BLACK, METAL = Kit.DARK, Kit.BLACK, Kit.METAL
local CABLE = Kit.CABLE
local solid, neon, metal = Kit.solid, Kit.neon, Kit.metal

local AMBER = Color3.fromRGB(255, 160, 50)
local COPPER = Color3.fromRGB(196, 112, 56)
local CASING = Color3.fromRGB(112, 104, 92)
local TEAL = Color3.fromRGB(20, 165, 160)
local WHEEL_RED = Color3.fromRGB(205, 40, 30)
local STEEL = Color3.fromRGB(150, 158, 168)
local LAMP_OFF = Color3.fromRGB(58, 26, 24)
local PAINTED = Color3.fromRGB(104, 110, 106)
local DRAWER = Color3.fromRGB(126, 130, 126)
local PRINT = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
local BOARD_LEFT = { "ALERT", "WARHEAD ALARM", "LF DOWN", "SECURITY OUTER", "KEY OUT", "GUIDANCE FAULT", "FIRE", "SECURITY INNER", "AC POWER", "BATTERY", "BLAST DOOR", "TEST" }
local BOARD_RIGHT = { "AC POWER", "MISSILE AWAY", "RADIO FAULT", "CABLE PRESSURE", "KEY OUT", "ENABLE", "FLOOD", "AIR", "ALERT", "INHIBIT", "TARGET CASE", "TEST" }

local SystemsDecor = {}

-- Adds parts to one machine, with places given in the station's frame.
local function kitFor(model: Model, base: CFrame)
	local kit = {}

	function kit.piece(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		return Kit.part(model, name, size, base * offset, color)
	end

	function kit.rod(name: string, from: Vector3, to: Vector3, diameter: number, color: Color3): Part
		return Kit.rod(model, name, base * from, base * to, diameter, color)
	end

	-- A round slab standing on a point. Its X axis points up.
	function kit.disc(name: string, diameter: number, height: number, bottom: Vector3, color: Color3): Part
		return Kit.disc(model, name, diameter, height, base * bottom, color)
	end

	-- Thick pipe through a list of points. The pieces run on a little so the
	-- bends close.
	function kit.pipe(name: string, points: { Vector3 }, diameter: number, color: Color3)
		for index = 1, #points - 1 do
			local from, to = points[index], points[index + 1]
			local extra = (to - from).Unit * diameter * 0.18
			metal(kit.rod(name, from - extra, to + extra, diameter, color))
		end
	end

	return kit
end

-- The one light of a machine. The client changes its colour and strength.
local function systemLight(parent: Instance, range: number, brightness: number, color: Color3)
	local light = Instance.new("PointLight")
	light.Name = "SystemLight"
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	-- Those below have walls to stop at. In the hall it is not worth what it costs: the
	-- lamps under the floor are out from up here anyway (client/LightRooms.luau).
	light.Shadows = Config.BiggerBase and parent:IsA("BasePart") and parent.Position.Y < 0
	light.Parent = parent
end

local function unseen(p: Part): Part
	p.Transparency = 1
	p.CastShadow = false
	return p
end

-- One mesh of a placed prop, by its layer's name.
local function layer(prop: Model?, name: string): BasePart?
	return prop and prop:FindFirstChild(name) :: BasePart?
end

-- The models face -Z, the player is at +Z.
local ROUND = CFrame.Angles(0, math.pi, 0)

-- Insulator columns joined by copper bars, and a finned transformer.
local function buildPower(model: Model, base: CFrame)
	local kit = kitFor(model, base)
	local back = -4.2

	for index, x in { -6.5, -2, 2.5 } do
		local column = Props.place("PowerColumn", model, base * CFrame.new(x, 0, back) * ROUND)
		unseen(solid(kit.disc("ColumnBody", 2.2, 12.8, Vector3.new(x, 0, back), DARK)))
		local core = layer(column, "Core")
		if core then
			core:SetAttribute("Index", index)
			if index == 2 then
				systemLight(core, 26, 1.2, AMBER)
			end
		end
	end

	-- A pair of bars along the tops, and one down to the transformer.
	local bars = layer(Props.place("PowerBus", model, base * CFrame.new(-2, 12.8, back)), "Copper")
	if bars then
		bars.Name = "Bus"
	end
	metal(kit.rod("Bus", Vector3.new(-6.5, 12.8, back), Vector3.new(-9.9, 8.8, -1.2), 0.4, COPPER)).Name = "Bus"

	Props.place("PowerTransformer", model, base * CFrame.new(-10.9, 0, -1.2) * ROUND, AMBER)
	unseen(solid(kit.piece("TransformerBody", Vector3.new(5, 7, 4.4), CFrame.new(-10.9, 3.5, -1.2), CASING)))

	if Config.BiggerBase then
		-- No desk down there for the cables to end at, so a junction box.
		local case = metal(solid(kit.piece("CableBox", Vector3.new(1.4, 3, 2.6), CFrame.new(-5.1, 1.5, -0.85), CASING)))
		Props.stand("CableBox", model, base * CFrame.new(-5.1, 0, -0.85), { case })
	end
	-- Cables sag from the transformer to the end of the desk.
	for index = 0, 2 do
		local z = -1.6 + index * 0.75
		local low = Vector3.new(-7.2, 0.9 + index * 0.25, z)
		kit.rod("PowerCable", Vector3.new(-8.8, 2.8, z), low, 0.26, if index == 1 then CABLE else BLACK)
		kit.rod("PowerCable", low, Vector3.new(-5.7, 2.3, z), 0.26, if index == 1 then CABLE else BLACK)
	end
end

-- The tank with its sight tube, the pump, and the pipe between them with the
-- main's hand wheel. In the water room, where the console stands at the origin.
-- The client works "Water", "HandWheel", "Needle", "Flange" and the lid.
local function buildWater(model: Model, base: CFrame)
	local kit = kitFor(model, base)
	local round = ROUND
	local tank, pump = Vector3.new(-7.1, 0, -2.4), Vector3.new(8.8, 0, -3.8)
	local tankProp = Props.place("WaterTank", model, base * CFrame.new(tank) * round, TEAL)
	local old = tankProp and tankProp:FindFirstChild("Water")
	if old then
		old:Destroy()
	end
	unseen(solid(kit.disc("TankBody", 8.6, 16, tank, DARK)))
	unseen(kit.disc("TankLid", 4, 0.4, tank + Vector3.new(0, 15.6, 0), DARK))
	local inner = 9.8
	local water = neon(kit.disc("Water", 1.8, inner / 2, tank + Vector3.new(0, 3.3, 3.1), TEAL))
	water.Name = "Water"
	water:SetAttribute("Inner", inner)
	systemLight(water, 20, 1, TEAL)

	Props.place("PumpUnit", model, base * CFrame.new(pump) * round, TEAL)
	unseen(solid(kit.piece("PumpBody", Vector3.new(8.4, 5, 4.4), CFrame.new(pump + Vector3.new(0, 2.5, 0)), DARK)))

	-- Up from the pump, over the console and into the tank.
	local over = pump + Vector3.new(1.9, 0, 0.95)
	local corner = Vector3.new(over.X, 11.5, over.Z)
	WaterRoom.pipe(model, base * Vector3.new(over.X, 6, over.Z), base * (corner - Vector3.new(0, 2, 0)))
	Props.place("PipeElbow", model, base * CFrame.new(corner) * CFrame.Angles(math.pi, 0, 0))
	WaterRoom.pipe(model, base * (corner - Vector3.new(2, 0, 0)), base * Vector3.new(-3, corner.Y, corner.Z))
	-- Joints, where the spray gets out under pressure.
	for _, at in { corner, Vector3.new(4.4, 11.5, corner.Z), Vector3.new(over.X, 6.1, over.Z) } do
		unseen(kit.piece("Flange", Vector3.one, CFrame.new(at), METAL)).Name = "Flange"
	end

	local gauges = Props.place("GaugePanel", model, base * CFrame.new(5.6, 7, -6.95) * round, TEAL)
	for _, mesh in if gauges then gauges:GetChildren() else {} do
		if mesh:IsA("BasePart") and string.find(mesh.Name, "Needle") then
			mesh.Name = "Needle"
			-- It turns about the middle of the dial, a little under its own.
			mesh.PivotOffset = CFrame.new(0, -0.22, 0)
		end
	end

	-- The wheel turns about its hub.
	local wheel = Instance.new("Model")
	wheel.Name = "HandWheel"
	local valve = Props.place("ValveWheel", model, base * CFrame.new(over.X, 7.8, over.Z + 0.8) * round)
	local rim = valve and valve:FindFirstChild("Wheel")
	if rim and rim:IsA("BasePart") then
		rim.Parent = wheel
		wheel.PrimaryPart = rim
	else
		wheel.PrimaryPart = Kit.part(wheel, "Hub", Vector3.new(3, 0.4, 0.4), base * CFrame.new(over.X, 7.8, over.Z + 2), WHEEL_RED)
	end
	wheel.Parent = model
end

-- One of the two launch cabinets. A launch takes both keys, too far apart for one
-- person, as in a real control centre. Plain steel, small lamps, printed plates.
-- The client works "WarnLamp", "Beacon", "Key" and "KeyMetal" (client/Machines.luau).
local function buildCabinet(model: Model, base: CFrame, side: number)
	local cabinet = Instance.new("Model")
	cabinet.Name = "Cabinet"
	cabinet:SetAttribute("Side", side)
	-- Beside the desk, turned a little to whoever sits there.
	local at = base * CFrame.new(side * 8.9, 0, -1.3) * CFrame.Angles(0, -side * 0.42, 0)
	local function piece(name: string, size: Vector3, x: number, y: number, z: number, color: Color3): Part
		return metal(Kit.part(cabinet, name, size, at * CFrame.new(x, y, z), color))
	end
	local case = solid(piece("CabinetCase", Vector3.new(4.4, 7, 2), 0, 3.7, 0, PAINTED))
	case.MaterialVariant = "ArmorPaint"
	piece("CabinetFoot", Vector3.new(4.2, 0.3, 1.8), 0, 0.15, 0, BLACK)
	piece("CabinetCap", Vector3.new(4.56, 0.16, 2.16), 0, 7.24, 0, DARK)
	for _, x in { -2.06, 2.06 } do
		piece("CabinetRail", Vector3.new(0.2, 6.7, 0.14), x, 3.7, 1.03, DARK)
	end

	-- Lamps with words on them, as on any plant's alarm board. All but two are dark.
	local board = Kit.part(cabinet, "AlarmBoard", Vector3.new(3.8, 1.6, 0.12), at * CFrame.new(0, 6.15, 1.04), Color3.fromRGB(20, 22, 24))
	local face = Kit.face(board, Enum.NormalId.Back, 60, 0.15)
	for index, words in if side < 0 then BOARD_LEFT else BOARD_RIGHT do
		local column, row = (index - 1) % 4, (index - 1) // 4
		local isLit = words == "ALERT" or words == "AC POWER"
		local tile = Kit.rect(face, 5 + column * 55, 5 + row * 29, 51, 26, if isLit then Color3.fromRGB(196, 190, 160) else Color3.fromRGB(46, 49, 50))
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.FontFace = PRINT
		label.TextSize = 9
		label.TextWrapped = true
		label.TextColor3 = if isLit then Color3.fromRGB(24, 24, 22) else Color3.fromRGB(128, 130, 126)
		label.Text = words
		label.Parent = tile
	end

	-- A drawer of electronics: two handles and a row of small lamps.
	for _, y in { 4.78, 1.68 } do
		piece("Drawer", Vector3.new(3.8, 0.84, 0.12), 0, y, 1.04, DRAWER)
		for _, x in { -1.6, 1.6 } do
			piece("DrawerGrip", Vector3.new(0.12, 0.6, 0.12), x, y, 1.24, METAL)
		end
		piece("DrawerSlot", Vector3.new(1.1, 0.34, 0.02), 0.72, y, 1.11, BLACK)
	end
	for index = 0, 5 do
		local lamp = Kit.part(cabinet, "WarnLamp", Vector3.new(0.06, 0.17, 0.17), at * CFrame.new(-1.2 + index * 0.26, 4.86, 1.12) * CFrame.Angles(0, math.rad(90), 0), LAMP_OFF)
		lamp.Shape = Enum.PartType.Cylinder
		lamp.Name = "WarnLamp"
	end
	-- Air out at the bottom.
	for index = 0, 4 do
		piece("Louvre", Vector3.new(3.4, 0.07, 0.1), 0, 0.62 + index * 0.17, 1.02, BLACK)
	end

	-- The key, and a printed plate beside it.
	local lock = Props.place("KeyBox", cabinet, at * CFrame.new(0, 3.24, 1) * ROUND)
	for _, mesh in if lock then lock:GetChildren() else {} do
		if mesh.Name == "Key" or mesh.Name == "KeyMetal" then
			mesh:SetAttribute("Turns", true)
		end
	end
	local plate = piece("KeyPlate", Vector3.new(0.9, 0.62, 0.04), -1.5, 3.86, 1.02, BLACK)
	local print = Kit.face(plate, Enum.NormalId.Back, 80, 0.4)
	Kit.lettering(print, "LAUNCH", 0.06, 0.42, Kit.PALE)
	Kit.lettering(print, if side < 0 then "KEY 1" else "KEY 2", 0.5, 0.42, Kit.PALE)

	-- Two cables out of the side, down to the desk.
	for index = 0, 1 do
		local from = at * Vector3.new(-side * 2.1, 1.2 + index * 0.4, -0.3 - index * 0.3)
		local low = base * Vector3.new(side * 6.3, 0.14, -1.2 - index * 0.3)
		Kit.rod(cabinet, "Cable", from, low, 0.2, BLACK)
	end

	local lamp = Props.place("WarnBeacon", cabinet, at * CFrame.new(side * 1.5, 7.32, -0.3), LAMP_OFF)
	Props.stretch(lamp, at * CFrame.new(side * 1.5, 7.32, -0.3), Vector3.one * 0.62)
	local glow = layer(lamp, "Glow")
	if glow then
		glow.Name = "Beacon"
	end
	cabinet.PrimaryPart = case
	cabinet.Parent = model
end

-- The launch desk. Samuel, Dec 24: "The silo computer in the office" looked like
-- Roblox. It had toy missiles with red noses standing round it, and two blast doors
-- that opened on nothing.
local function buildSilos(model: Model, base: CFrame)
	local kit = kitFor(model, base)
	buildCabinet(model, base, -1)
	buildCabinet(model, base, 1)
	-- Over the desk, so its colour falls on whoever works there.
	local above = unseen(kit.piece("LightHolder", Vector3.one * 0.2, CFrame.new(0, 7.2, 1.4), BLACK))
	systemLight(above, 20, 0.35, STEEL)
end

local BUILDERS: { [string]: (Model, CFrame) -> () } = {
	POWER = buildPower,
	WATER = buildWater,
	SILOS = buildSilos,
}

function SystemsDecor.build(room: Model)
	local folder = Instance.new("Folder")
	folder.Name = "Machines"
	for _, info in Config.Stations do
		local build = BUILDERS[info.name]
		if not build then
			continue
		end
		local model = Instance.new("Model")
		model.Name = info.name
		-- The water works have a room of their own.
		local base = CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)
		if info.name == "WATER" then
			base = WaterRoom.MACHINE
		elseif info.name == "POWER" and Config.BiggerBase then
			base = Base.POWER_MACHINE
		end
		build(model, base)
		model.Parent = folder
	end
	folder.Parent = room
end

return SystemsDecor
