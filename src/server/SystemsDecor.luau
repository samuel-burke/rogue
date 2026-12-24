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
	light.Shadows = Config.BiggerBase -- there is a room under the floor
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

-- Half of a blast door. It is one model, so the client can slide it along its
-- own X axis. The slab is the part it turns about.
local function buildJaw(model: Model, base: CFrame, side: number): Model
	local jaw = Instance.new("Model")
	jaw.Name = "Jaw"
	jaw:SetAttribute("Side", side)
	-- The outer end comes forward, as the side monitors do.
	local at = base * CFrame.new(side * 10.4, 2.8, -1.95) * CFrame.Angles(0, -side * 0.35, 0)

	-- Unseen: the thing to bump into, and what the jaw turns about.
	local slab = unseen(solid(Kit.part(jaw, "Slab", Vector3.new(4.7, 5, 1.6), at, STEEL)))
	local name = if side < 0 then "BlastJawLeft" else "BlastJawRight"
	local prop = Props.place(name, jaw, at * CFrame.new(0, -2.8, 0) * ROUND)
	for _, letter in { "A", "B", "C" } do
		local lamp = layer(prop, "Warn" .. letter)
		if lamp then
			lamp.Name = "WarnLamp"
			lamp.Color = LAMP_OFF
		end
	end

	jaw.PrimaryPart = slab
	jaw.Parent = model
	return jaw
end

-- Two blast door jaws beside the desk, with missiles showing behind them.
local function buildSilos(model: Model, base: CFrame)
	local kit = kitFor(model, base)
	for side = -1, 1, 2 do
		local jaw = buildJaw(model, base, side)
		-- The ram that pushes the jaw. It slides into the slab.
		local towards = CFrame.Angles(0, math.atan2(2.12, -side * 5.8), 0)
		local ram = Props.place("JawRam", model, base * CFrame.new(side * 15.7, 0, -0.03) * towards)
		unseen(solid(kit.piece("RamPost", Vector3.new(1.6, 3.8, 1.8), CFrame.new(side * 15.7, 1.9, -0.03), DARK)))
		local rod = layer(ram, "RodMetal")
		if rod then
			rod.Parent = jaw
		end
		-- Not solid: this is the way in to the floor behind the desk.
		for _, x in { 7.2, 11 } do
			Props.place("Missile", model, base * CFrame.new(side * x, 0, -5) * ROUND)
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
