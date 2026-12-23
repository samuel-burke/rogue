--!strict
-- The machinery around POWER, WATER and SILOS, so each can be told apart from
-- across the room without reading its sign. Only shapes here: the client moves
-- and lights them (client/Machines.luau).
--
-- Everything is placed in the station's own frame: +Z is where the player
-- stands, -Z is behind the monitors, and the desk is 11.6 wide and 4 deep.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)
local WaterRoom = require(script.Parent.WaterRoom)

local TRIM, DARK, BLACK, METAL = Kit.TRIM, Kit.DARK, Kit.BLACK, Kit.METAL
local PALE, CABLE, HAZARD = Kit.PALE, Kit.CABLE, Kit.HAZARD
local solid, neon, metal = Kit.solid, Kit.neon, Kit.metal

local AMBER = Color3.fromRGB(255, 160, 50)
local COPPER = Color3.fromRGB(196, 112, 56)
local CERAMIC = Color3.fromRGB(132, 78, 50)
local CASING = Color3.fromRGB(112, 104, 92)
local TEAL = Color3.fromRGB(20, 165, 160)
local PIPE = Color3.fromRGB(44, 128, 134)
local GLASS = Color3.fromRGB(170, 225, 225)
local WHEEL_RED = Color3.fromRGB(205, 40, 30)
local STEEL = Color3.fromRGB(150, 158, 168)
local LAMP_OFF = Color3.fromRGB(72, 24, 22)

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
	light.Shadows = false
	light.Parent = parent
end

-- Insulator columns joined by copper bars, and a finned transformer.
local function buildPower(model: Model, base: CFrame)
	local kit = kitFor(model, base)
	local columns = { -6.5, -2, 2.5 }
	local back = -4.2

	for index, x in columns do
		metal(solid(kit.disc("ColumnFoot", 2.4, 1.2, Vector3.new(x, 0, back), DARK)))
		local core = neon(solid(kit.disc("Core", 1.2, 11.2, Vector3.new(x, 1.2, back), AMBER)))
		core.Name = "Core"
		core.CastShadow = false
		core:SetAttribute("Index", index)
		if index == 2 then
			systemLight(core, 26, 1.2, AMBER)
		end
		for _, y in { 3.4, 5.8, 7.7, 9.6, 11.4 } do
			kit.disc("Insulator", 2.4, 0.4, Vector3.new(x, y, back), CERAMIC)
		end
		metal(kit.disc("ColumnCap", 1.6, 0.8, Vector3.new(x, 12.4, back), COPPER))
	end

	-- Two bars along the tops, and one down to the transformer.
	local function bus(from: Vector3, to: Vector3, diameter: number)
		metal(kit.rod("Bus", from, to, diameter, COPPER)).Name = "Bus"
	end
	bus(Vector3.new(-7.5, 12.8, back - 0.5), Vector3.new(3.5, 12.8, back - 0.5), 0.5)
	bus(Vector3.new(-7.5, 12.8, back + 0.5), Vector3.new(3.5, 12.8, back + 0.5), 0.5)
	bus(Vector3.new(-6.5, 12.8, back), Vector3.new(-9.8, 9.2, -1.2), 0.5)

	metal(solid(kit.piece("TransformerFoot", Vector3.new(5, 0.5, 4.2), CFrame.new(-10.9, 0.25, -1.2), BLACK)))
	metal(solid(kit.piece("Transformer", Vector3.new(4.6, 6.2, 3.8), CFrame.new(-10.9, 3.6, -1.2), CASING)))
	metal(kit.piece("TransformerLid", Vector3.new(5, 0.4, 4.2), CFrame.new(-10.9, 6.9, -1.2), COPPER))
	for index = 0, 5 do
		local x = -12.9 + index * 0.8
		metal(kit.piece("Fin", Vector3.new(0.26, 5, 0.9), CFrame.new(x, 3.5, 1.1), CASING))
	end
	for _, x in { -12, -9.8 } do
		kit.disc("Bushing", 0.9, 1.7, Vector3.new(x, 7.1, -1.2), CERAMIC)
		metal(kit.disc("BushingCap", 0.6, 0.4, Vector3.new(x, 8.8, -1.2), COPPER))
	end

	-- Cables sag from the transformer to the end of the desk.
	for index = 0, 2 do
		local z = -1.6 + index * 0.75
		local low = Vector3.new(-7.2, 0.9 + index * 0.25, z)
		kit.rod("PowerCable", Vector3.new(-8.8, 2.8, z), low, 0.5, if index == 1 then CABLE else BLACK)
		kit.rod("PowerCable", low, Vector3.new(-5.7, 2.3, z), 0.5, if index == 1 then CABLE else BLACK)
	end
end

-- A tank, a pipe arching over the desk, and a big red wheel at its end.
local function buildWater(model: Model, base: CFrame)
	local kit = kitFor(model, base)
	local tank = Vector3.new(-9, 0, -3)
	local bottom, inner = 1, 10

	metal(solid(kit.disc("TankFoot", 5.4, bottom, tank, DARK)))
	local glass = solid(kit.disc("TankGlass", 4.7, inner, tank + Vector3.new(0, bottom, 0), GLASS))
	glass.Transparency = 0.78
	glass.CastShadow = false
	metal(kit.disc("TankLid", 5.4, 0.8, tank + Vector3.new(0, bottom + inner, 0), DARK))
	-- The client changes how high this stands, up to "Inner" studs.
	local water = neon(kit.disc("Water", 4.3, inner / 2, tank + Vector3.new(0, bottom, 0), TEAL))
	water.Name = "Water"
	water:SetAttribute("Inner", inner)
	systemLight(water, 24, 1.2, TEAL)
	for index = 0, 3 do
		local turn = CFrame.Angles(0, math.rad(45 + index * 90), 0)
		metal(kit.piece("TankStrap", Vector3.new(0.35, inner, 0.25), CFrame.new(tank + Vector3.new(0, bottom + inner / 2, 0)) * turn * CFrame.new(0, 0, 2.4), METAL))
	end

	kit.pipe("MainPipe", {
		Vector3.new(-9, 11.5, -3),
		Vector3.new(-8.7, 12.7, -3),
		Vector3.new(-7.6, 13.2, -2.9),
		Vector3.new(-6.2, 12.7, -2.8),
		Vector3.new(-4.6, 10.9, -2.7),
		Vector3.new(-3.4, 10.3, -2.6),
		Vector3.new(6.8, 10.3, -2.1),
		Vector3.new(8, 9.8, -2),
		Vector3.new(8.6, 8.6, -2),
		Vector3.new(8.6, 0.3, -2),
	}, 1.3, PIPE)
	kit.pipe("SidePipe", {
		Vector3.new(-6.9, 9.1, -3.6),
		Vector3.new(6.2, 9.1, -3.2),
		Vector3.new(7.1, 8.2, -3.2),
		Vector3.new(7.1, 0.3, -3.2),
	}, 0.8, PIPE)
	-- Collars, where the spray gets out under pressure.
	for _, along in { { Vector3.new(-3.1, 10.3, -2.6), Vector3.new(-2.7, 10.3, -2.58) }, { Vector3.new(5.6, 10.3, -2.16), Vector3.new(6, 10.3, -2.14) }, { Vector3.new(8.6, 7.4, -2), Vector3.new(8.6, 7.8, -2) } } do
		metal(kit.rod("Flange", along[1], along[2], 1.9, METAL)).Name = "Flange"
	end

	-- Round gauges on the pipe, clear of the sign below.
	for _, x in { -1, 3.4 } do
		metal(kit.rod("GaugeRim", Vector3.new(x, 10.3, -2.4), Vector3.new(x, 10.3, -1.4), 2.5, METAL))
		kit.rod("GaugeFace", Vector3.new(x, 10.3, -1.5), Vector3.new(x, 10.3, -1.35), 2.1, PALE)
		local needle = kit.piece("Needle", Vector3.new(0.18, 1.1, 0.08), CFrame.new(x, 10.65, -1.28), WHEEL_RED)
		needle.Name = "Needle"
		-- It turns about the middle of the dial.
		needle.PivotOffset = CFrame.new(0, -0.35, 0)
	end

	-- The wheel faces the player and turns about its hub.
	local hubAt = CFrame.new(8.6, 4, -0.4)
	metal(kit.rod("Valve", Vector3.new(8.6, 4, -2.9), Vector3.new(8.6, 4, -1.2), 2, PIPE))
	metal(kit.rod("ValveStem", Vector3.new(8.6, 4, -1.2), Vector3.new(8.6, 4, -0.4), 0.5, METAL))
	local wheel = Instance.new("Model")
	wheel.Name = "HandWheel"
	local hub = Kit.part(wheel, "Hub", Vector3.new(0.8, 0.8, 0.5), base * hubAt, WHEEL_RED)
	local radius, count = 2, 8
	for index = 1, count do
		local turn = CFrame.Angles(0, 0, index / count * math.pi * 2)
		local length = 2 * radius * math.tan(math.pi / count) + 0.15
		Kit.part(wheel, "WheelRim", Vector3.new(length, 0.4, 0.4), base * hubAt * turn * CFrame.new(0, radius, 0), WHEEL_RED)
	end
	for index = 0, 2 do
		local turn = CFrame.Angles(0, 0, index / 3 * math.pi)
		Kit.part(wheel, "WheelSpoke", Vector3.new(radius * 2, 0.3, 0.25), base * hubAt * turn, WHEEL_RED)
	end
	wheel.PrimaryPart = hub
	wheel.Parent = model
end

-- Yellow and black blocks painted on the face towards the player.
local function hazard(target: BasePart)
	local gui = Kit.face(target, Enum.NormalId.Back, 20, 1)
	local width, height = target.Size.X * 20, target.Size.Y * 20
	local isUpright = height > width
	local length = if isUpright then height else width
	for at = 0, length - 1, 28 do
		local run = math.min(14, length - at)
		if isUpright then
			Kit.rect(gui, 0, at, width, run, BLACK)
		else
			Kit.rect(gui, at, 0, run, height, BLACK)
		end
	end
end

-- Half of a blast door. It is one model, so the client can slide it along its
-- own X axis. The slab is the part it turns about.
local function buildJaw(model: Model, base: CFrame, side: number)
	local jaw = Instance.new("Model")
	jaw.Name = "Jaw"
	jaw:SetAttribute("Side", side)
	-- The outer end comes forward, as the side monitors do.
	local at = base * CFrame.new(side * 10.4, 2.8, -1.95) * CFrame.Angles(0, -side * 0.35, 0)

	local function piece(name: string, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3): Part
		return Kit.part(jaw, name, Vector3.new(sx, sy, sz), at * CFrame.new(side * x, y, z), color)
	end

	local slab = metal(solid(piece("Slab", 0, 0, 0, 4.7, 5, 1.6, STEEL)))
	-- The top slopes down towards the desk.
	local slope = Instance.new("WedgePart")
	slope.Name = "DecorSlope"
	slope.Anchored = true
	slope.CanTouch = false
	slope.Size = Vector3.new(1.6, 2.6, 4.7)
	slope.CFrame = at * CFrame.new(0, 3.8, 0) * CFrame.Angles(0, side * math.pi / 2, 0)
	slope.Color = STEEL
	slope.Material = Enum.Material.Metal
	slope.Parent = jaw

	hazard(piece("JawStripe", 0, -1.8, 0.85, 4.7, 1, 0.12, HAZARD))
	hazard(piece("JawStripe", -1.95, 0.6, 0.85, 0.8, 3.8, 0.12, HAZARD))
	local edge = Kit.part(
		jaw,
		"JawStripe",
		Vector3.new(5.3, 0.7, 0.12),
		at * CFrame.new(0, 3.5, 0.89) * CFrame.Angles(0, 0, side * math.atan(2.6 / 4.7)),
		HAZARD
	)
	hazard(edge)
	-- Teeth on the inner edge. The two sides are set to mesh.
	for index = 0, 1 do
		local y = (if side < 0 then -1.7 else -0.4) + index * 2.6
		metal(piece("Tooth", -2.6, y, 0, 0.7, 1.2, 1.3, TRIM))
	end

	for index = 0, 2 do
		local lamp = piece("WarnLamp", -0.5 + index * 1.1, 0.6, 0.86, 0.7, 0.7, 0.25, LAMP_OFF)
		lamp.Name = "WarnLamp"
	end
	metal(piece("BeaconFoot", 1.9, 5, 0, 1.1, 0.7, 1.1, BLACK))
	local beacon = piece("Beacon", 1.9, 5.8, 0, 0.5, 0.9, 1, LAMP_OFF)
	beacon.Name = "Beacon"

	jaw.PrimaryPart = slab
	jaw.Parent = model
end

-- Two blast door jaws beside the desk, with missiles showing behind them.
local function buildSilos(model: Model, base: CFrame)
	local kit = kitFor(model, base)
	for side = -1, 1, 2 do
		buildJaw(model, base, side)
		-- The ram that pushes the jaw. It slides into the slab.
		metal(solid(kit.piece("RamPost", Vector3.new(1.2, 4, 1.6), CFrame.new(side * 15.7, 2, -0.03), DARK)))
		metal(kit.rod("Ram", Vector3.new(side * 15.4, 2.8, -0.12), Vector3.new(side * 9.6, 2.8, -2.24), 0.6, PALE))
		-- Not solid: this is the way in to the floor behind the desk.
		for _, x in { 7.2, 11 } do
			local foot = Vector3.new(side * x, 0, -5)
			kit.disc("Missile", 1.6, 6.4, foot, PALE)
			kit.disc("Missile", 1.2, 0.9, foot + Vector3.new(0, 6.4, 0), PALE)
			kit.disc("Missile", 0.8, 0.8, foot + Vector3.new(0, 7.3, 0), WHEEL_RED)
			local tip = kit.piece("MissileTip", Vector3.one * 0.6, CFrame.new(foot + Vector3.new(0, 8.15, 0)), WHEEL_RED)
			tip.Shape = Enum.PartType.Ball
		end
	end

	-- A slit in the floor behind the jaws, for the red light and the smoke.
	local pit = kit.piece("Pit", Vector3.new(25, 0.16, 1.2), CFrame.new(0, 0.08, -5), BLACK)
	pit.Name = "Pit"
	-- Higher than the slit, so the light reaches over the desk.
	local above = Instance.new("Attachment")
	above.Name = "LightPoint"
	above.Position = Vector3.new(0, 4.5, 0)
	above.Parent = pit
	systemLight(above, 28, 0.5, STEEL)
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
		build(model, if info.name == "WATER" then WaterRoom.MACHINE else base)
		model.Parent = folder
	end
	folder.Parent = room
end

return SystemsDecor
