--!strict
-- The missile field: three silos behind a low fence, inside the loop of the launch
-- site (MapPlan.SILOS). The rules are in shared/Silo.luau, and everything that moves,
-- glows or is heard is done by each client (client/SiloFx.luau). Here it is only built,
-- shut and dark, and the server never changes it again.
--
-- The ground is one flat slab with nothing under it, so the tube cannot be dug. It
-- stands in a collar of concrete, chest high, with a black floor. The missile is under
-- the ground until the doors are open, and then a lift brings its nose out.
--
-- Nobody can fall in: an unseen lid lies over the tube, as high as the doors, and it is
-- there whether they are open or not. The doors themselves are never bumped into.
--
-- The look is from Blender (assets/silo). Everything is built of plain parts first and
-- the model is put in their place, so what one bumps into is the same with it and
-- without it, and so are the names below.
--
-- For the client, in each model "Silo07", "Silo08", "Silo09":
--   LeafNorth, LeafSouth   the doors, as models. They slide out along z by SLIDE
--   Missile                a model. It stands LIFT higher when the doors are open
--   Lamps                  the lamps in the apron, 1 to 12 round the clock
--   TubeRing               the lamps round the inside of the tube
--   Floor, Beacon, BeaconHead   single parts
-- and beside them "CountBoard", with one line of text.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)

local M = Enum.Material
local TOP = MapPlan.TOP
local CONCRETE = Color3.fromRGB(122, 124, 120)
local OLD_CONCRETE = Color3.fromRGB(100, 103, 100)
local GRAVEL = Color3.fromRGB(104, 100, 90)
local STEEL = Color3.fromRGB(118, 123, 124)
local DOOR = Color3.fromRGB(96, 104, 98)
local YELLOW = Color3.fromRGB(186, 142, 38)
local BLACK = Color3.fromRGB(34, 35, 36)
local HOLE = Color3.fromRGB(10, 11, 13)
local WHITE = Color3.fromRGB(206, 208, 202)
local WARHEAD = Color3.fromRGB(62, 66, 66)
local RED = Color3.fromRGB(150, 32, 26)
local LAMP_OFF = Color3.fromRGB(58, 56, 50)
local FLOOD = Color3.fromRGB(206, 228, 255)

local COLLAR = 4.2 -- how high the concrete is
local INNER = 6.8 -- from the middle of the tube to its wall
local LEAF = Vector3.new(15.4, 1.4, 7.8)
local FENCE = 3.8
local FLOOR = 0.14 -- the black floor of the tube, above the ground

local SiloField = {}
SiloField.SLIDE, SiloField.LIFT = 8.4, 11
SiloField.LAMPS = 12

local function steel(p: Part): Part
	p.Material = M.Metal
	return p
end

local function painted(p: Part): Part
	p.Material = M.Metal
	p.MaterialVariant = "ArmorPaint"
	return p
end

local function concrete(p: Part): Part
	p.Material = M.Concrete
	return p
end

local function named(p: Part, name: string): Part
	p.Name = name
	return p
end

local function group(parent: Instance, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

-- Builds something out of parts, and then puts its model where they are, if there is
-- one: the solid parts stay, unseen, and the rest goes.
local function dressed(name: string, parent: Instance, at: CFrame, build: () -> ()): Model?
	local before: { [Instance]: boolean } = {}
	for _, item in parent:GetChildren() do
		before[item] = true
	end
	build()
	local blocks: { BasePart } = {}
	for _, item in parent:GetChildren() do
		if not before[item] and item:IsA("BasePart") then
			table.insert(blocks, item)
		end
	end
	local model = Props.stand(name, parent, at, blocks)
	for _, mesh in if model then model:GetChildren() else {} do
		if mesh:IsA("BasePart") then
			mesh.CastShadow = mesh.Name ~= "Glow" and mesh.Name ~= "Ring"
		end
	end
	return model
end

-- A lamp out of a model, where the client looks for it. Dark until the client lights it.
local function lamp(model: Model, layer: string, parent: Instance, name: string, color: Color3)
	local glass = Props.layer(model, layer)
	if glass then
		glass.Name = name
		glass.Color = color
		glass.Material = M.SmoothPlastic
		glass.Parent = parent
	end
end

-- Eight thick pieces round a circle, long enough that they meet on the outside. Every
-- other one is a hair higher, so no two tops fight.
local function ring(parent: Instance, name: string, center: Vector3, radius: number, tall: number, wide: number, color: Color3)
	local long = 2 * (radius + wide / 2) * math.tan(math.pi / 8)
	for index = 1, 8 do
		local at = CFrame.new(center) * CFrame.Angles(0, (index - 1) * math.pi / 4, 0) * CFrame.new(0, index % 2 * 0.03, radius)
		concrete(Kit.solid(Kit.part(parent, name, Vector3.new(long, tall, wide), at, color)))
	end
end

-- Yellow paint with black slashes, on a face that looks along z (`way`) or up (0).
local function hazard(parent: Instance, at: Vector3, wide: number, tall: number, way: number)
	local isFlat = way == 0
	local function strip(name: string, x: number, long: number, thick: number, color: Color3)
		local size = if isFlat then Vector3.new(long, thick, tall) else Vector3.new(long, tall, thick)
		Kit.part(parent, name, size, CFrame.new(at + Vector3.new(x, 0, 0)), color).Material = M.Concrete
	end
	strip("Hazard", 0, wide, 0.06, YELLOW)
	local count = math.floor(wide / 2.2)
	for index = 1, count do
		strip("HazardDark", (index - (count + 1) / 2) * wide / count, wide / count / 2, 0.1, BLACK)
	end
end

local function buildLeaf(silo: Model, x: number, z: number, way: number, number: string)
	local leaf = group(silo, if way < 0 then "LeafNorth" else "LeafSouth")
	local at = Vector3.new(x, TOP + COLLAR + 0.15 + LEAF.Y / 2, z + way * (LEAF.Z / 2 + 0.03))
	local slab = named(painted(Kit.part(leaf, "Slab", LEAF, CFrame.new(at), DOOR)), "Slab")
	slab.CanQuery = true -- a shot stops at it
	slab.CastShadow = true
	leaf.PrimaryPart = slab
	-- The model is of the south one. The slab stays in it, unseen, for shots.
	if dressed("SiloDoor", leaf, CFrame.new(x, TOP, z) * CFrame.Angles(0, if way < 0 then math.pi else 0, 0), function() end) then
		slab.Transparency = 1
		slab.CastShadow = false
		return
	end
	-- Two heavy ribs, the lip where the leaves meet, and the paint.
	for side = -1, 1, 2 do
		steel(Kit.part(leaf, "Rib", Vector3.new(0.8, 0.4, LEAF.Z - 2.2), CFrame.new(at + Vector3.new(side * 5.4, LEAF.Y / 2 + 0.2, way * 0.6)), STEEL))
	end
	hazard(leaf, at + Vector3.new(0, LEAF.Y / 2 + 0.03, -way * (LEAF.Z / 2 - 0.6)), LEAF.X - 0.4, 1, 0)
	hazard(leaf, at + Vector3.new(0, 0, way * (LEAF.Z / 2 + 0.03)), LEAF.X - 0.4, 0.8, way)
	-- What the edge looks like once they are apart: raw steel, as thick as a safe.
	steel(Kit.part(leaf, "Edge", Vector3.new(LEAF.X - 0.6, LEAF.Y - 0.3, 0.1), CFrame.new(at - Vector3.new(0, 0, way * LEAF.Z / 2)), Kit.METAL))
	if way < 0 then
		Kit.lettering(Kit.face(slab, Enum.NormalId.Top, 24, 0.8), number, 0.24, 0.62, WHITE)
	end
end

local function buildMissile(silo: Model, x: number, z: number)
	local missile = group(silo, "Missile")
	local top = TOP + COLLAR - 0.5 -- the tip, right under the doors
	-- Every piece by how far it is under the tip, where it ends, and how thick it is.
	local function piece(name: string, from: number, to: number, wide: number, color: Color3): Part
		return painted(Kit.disc(missile, name, wide, to - from, Vector3.new(x, top - to, z), color))
	end
	local body = piece("Body", 15, 33, 6, WHITE)
	missile.PrimaryPart = body
	piece("Bell", 33, 35, 4.2, BLACK)
	-- The client flies it by its body, and its fire is at the bell.
	if dressed("SiloMissile", missile, CFrame.new(x, TOP, z), function() end) then
		for _, p in missile:GetChildren() do
			if p:IsA("BasePart") then
				p.Transparency = 1
			end
		end
		return
	end
	piece("Stage", 13.6, 15, 6.05, BLACK)
	piece("Upper", 7, 13.6, 5.2, WHITE)
	piece("Collar", 6.4, 7, 5.3, RED)
	piece("Roll", 20, 22.4, 6.06, BLACK)
	piece("Ring", 31, 31.6, 6.3, STEEL)
	-- The nose: a long round one, its lower half inside the stage under it.
	local nose = Kit.part(missile, "Nose", Vector3.new(5.1, 13, 5.1), CFrame.new(x, top - 6.5, z), WARHEAD)
	local shape = Instance.new("SpecialMesh")
	shape.MeshType = Enum.MeshType.Sphere
	shape.Parent = nose
	for side = -1, 1, 2 do
		steel(Kit.part(missile, "Tip", Vector3.new(0.3, 26, 0.5), CFrame.new(x + side * 3.05, top - 20, z), STEEL))
	end
end

local function buildVent(silo: Model, x: number, z: number)
	dressed("SiloVent", silo, CFrame.new(x, TOP, z), function()
		concrete(Kit.solid(Kit.box(silo, "VentBase", x, TOP + 0.9, z, 3.4, 1.8, 3.4, OLD_CONCRETE)))
		steel(Kit.disc(silo, "VentPipe", 2, 1, Vector3.new(x, TOP + 1.8, z), Kit.DARK))
		painted(Kit.disc(silo, "VentCap", 3, 0.5, Vector3.new(x, TOP + 2.8, z), STEEL))
		for row = 0, 2 do
			steel(Kit.box(silo, "VentSlat", x, TOP + 0.6 + row * 0.4, z - 1.72, 2.6, 0.18, 0.1, Kit.DARK))
		end
	end)
end

-- Where the cables of a silo end. Only with its model: there was none before.
local function buildCabinet(silo: Model, x: number, z: number)
	if Props.has("SiloCabinet") then
		dressed("SiloCabinet", silo, CFrame.new(x, TOP, z), function()
			painted(Kit.solid(Kit.box(silo, "Cabinet", x, TOP + 2, z, 2.6, 4, 1.5, DOOR)))
		end)
	end
end

local function buildBeacon(silo: Model, x: number, z: number)
	local model = dressed("SiloBeacon", silo, CFrame.new(x, TOP, z), function()
		steel(Kit.solid(Kit.box(silo, "BeaconPost", x, TOP + 3.6, z, 0.5, 7.2, 0.5, STEEL)))
		steel(Kit.box(silo, "BeaconFoot", x, TOP + 0.2, z, 1.3, 0.4, 1.3, Kit.DARK))
		steel(Kit.disc(silo, "BeaconSeat", 1.3, 0.3, Vector3.new(x, TOP + 7.2, z), Kit.DARK))
		steel(Kit.disc(silo, "BeaconCap", 1.2, 0.2, Vector3.new(x, TOP + 8.6, z), Kit.DARK))
	end)
	-- Dark red glass while all is well. The head inside it is what the client turns.
	if model then
		lamp(model, "Glow", silo, "Beacon", RED)
	else
		named(Kit.disc(silo, "Beacon", 1, 1.1, Vector3.new(x, TOP + 7.5, z), RED), "Beacon").Transparency = 0.15
	end
	local head = named(Kit.box(silo, "BeaconHead", x, TOP + 8.05, z, 0.4, 0.5, 0.4, Kit.DARK), "BeaconHead")
	head.Transparency = 1
end

local function buildSilo(field: Model, spot: { name: string, x: number, z: number })
	local x, z = spot.x, spot.z
	local silo = group(field, "Silo" .. spot.name)
	local middle = Vector3.new(x, TOP, z)
	local mouth = dressed("SiloMouth", silo, CFrame.new(middle), function()
		concrete(Kit.disc(silo, "Apron", 27, 0.1, middle, CONCRETE))
		concrete(Kit.disc(silo, "ApronInner", 23, 0.12, middle, OLD_CONCRETE))
		-- The collar, on a wider foot.
		ring(silo, "Foot", middle + Vector3.new(0, 0.55, 0), INNER + 2.2, 1.1, 2.6, OLD_CONCRETE)
		ring(silo, "Collar", middle + Vector3.new(0, COLLAR / 2, 0), INNER + 1, COLLAR, 2, CONCRETE)
		-- What the doors run on.
		for side = -1, 1, 2 do
			steel(Kit.box(silo, "DoorRail", x + side * 6.6, TOP + COLLAR - 0.1, z, 0.7, 0.5, 33, STEEL))
			for way = -1, 1, 2 do
				concrete(Kit.solid(Kit.box(silo, "RailFoot", x + side * 6.6, TOP + (COLLAR - 0.35) / 2, z + way * 15.4, 1.6, COLLAR - 0.35, 1.6, OLD_CONCRETE)))
				painted(Kit.box(silo, "RailStop", x + side * 6.6, TOP + COLLAR + 0.5, z + way * 16.3, 0.9, 1, 0.4, YELLOW))
			end
		end
	end)
	dressed("SiloNumber" .. spot.name, silo, CFrame.new(middle), function()
		local north = z - INNER - 2.03
		hazard(silo, Vector3.new(x, TOP + COLLAR - 0.5, north), 7, 0.6, -1)
		local plate = painted(Kit.box(silo, "Number", x, TOP + 2.35, north, 4.4, 2, 0.08, BLACK))
		Kit.lettering(Kit.face(plate, Enum.NormalId.Front, 40, 0.5), spot.name, 0.04, 0.92, WHITE)
	end)

	-- Down the tube.
	named(Kit.disc(silo, "Floor", INNER * 2, 0.06, middle + Vector3.new(0, FLOOR, 0), HOLE), "Floor")
	local glow = group(silo, "TubeRing")
	if mouth then
		lamp(mouth, "Ring", glow, "Ring", LAMP_OFF)
	else
		Kit.ring(glow, "TubeRing", middle + Vector3.new(0, COLLAR - 1.2, 0), INNER - 0.1, 8, 0.35, 0.16, LAMP_OFF)
	end

	buildLeaf(silo, x, z, -1, spot.name)
	buildLeaf(silo, x, z, 1, spot.name)
	local lid = named(Kit.solid(Kit.box(silo, "Lid", x, TOP + COLLAR + 0.15 + LEAF.Y / 2, z, LEAF.X, LEAF.Y, LEAF.Z * 2, CONCRETE)), "Lid")
	lid.Transparency = 1
	lid.CastShadow = false

	buildMissile(silo, x, z)
	buildVent(silo, x - 11.6, z + 11.4)
	buildVent(silo, x + 11.6, z + 11.4)
	buildBeacon(silo, x + 11, z - 10.4)
	buildCabinet(silo, x - 11, z - 10.9)

	local lamps = group(silo, "Lamps")
	for index = 1, SiloField.LAMPS do
		-- The first is north, where the base is, and on from there with the clock.
		local angle = (index - 1) / SiloField.LAMPS * math.pi * 2
		local at = middle + Vector3.new(math.sin(angle) * 12.4, 0.1, -math.cos(angle) * 12.4)
		local model = Props.place("SiloLamp", lamps, CFrame.new(at + Vector3.new(0, 0.12, 0)))
		if model then
			lamp(model, "Glow", lamps, tostring(index), LAMP_OFF)
			model:Destroy()
		else
			named(Kit.disc(lamps, "Lamp", 0.9, 0.3, at, LAMP_OFF), tostring(index))
		end
	end
end

local function sign(field: Model, prop: string, x: number, z: number, wide: number, tall: number, high: number, lines: { string }, color: Color3, back: Color3)
	dressed(prop, field, CFrame.new(x, TOP, z), function()
		for side = -1, 1, 2 do
			steel(Kit.solid(Kit.box(field, "SignPost", x + side * (wide / 2 - 0.5), TOP + (high + tall) / 2, z + 0.2, 0.3, high + tall, 0.3, STEEL)))
		end
		local board = painted(Kit.box(field, "FieldSign", x, TOP + high + tall / 2, z, wide, tall, 0.16, back))
		local face = Kit.face(board, Enum.NormalId.Front, 36, 0.35)
		for index, text in lines do
			Kit.lettering(face, text, (index - 1) / #lines + 0.06, 1 / #lines - 0.12, color)
		end
	end)
end

-- The count, on a board of its own. Black until there is one. The glass is a part with
-- both, and the model is what it hangs in.
local function countBoard(field: Model, x: number, z: number)
	dressed("SiloBoard", field, CFrame.new(x, TOP, z), function()
		for side = -1, 1, 2 do
			steel(Kit.solid(Kit.box(field, "SignPost", x + side * 7, TOP + 6.3, z + 0.2, 0.3, 12.6, 0.3, STEEL)))
		end
	end)
	local board = named(painted(Kit.box(field, "CountBoard", x, TOP + 9.8, z, 15, 5.6, 0.16, BLACK)), "CountBoard")
	local gui = Kit.face(board, Enum.NormalId.Front, 36, 0)
	gui.MaxDistance = 1200
	Kit.lettering(gui, "", 0.06, 0.88, Color3.fromRGB(255, 92, 48))
end

-- Posts and two bars, and a low wall that is not seen. It has a gate that stands open.
local function buildFence(field: Model)
	local r, gate = MapPlan.SILOS.area, MapPlan.SILOS.gate
	local function run(x0: number, z0: number, x1: number, z1: number)
		local from, to = Vector3.new(x0, TOP, z0), Vector3.new(x1, TOP, z1)
		local long = (to - from).Magnitude
		local count = math.ceil(long / 9)
		if Props.has("SiloFence") then
			-- The model is 9 long, along its x, and has its post where it begins.
			local along = (to - from).Unit
			for index = 1, count do
				local at = CFrame.fromMatrix(from:Lerp(to, (index - 0.5) / count), along, Vector3.yAxis)
				Props.stretch(dressed("SiloFence", field, at, function() end), at, Vector3.new(long / count / 9, 1, 1))
			end
		else
			for index = 0, count - 1 do -- the next run, or the gate, has the last one
				local at = from:Lerp(to, index / count)
				steel(Kit.box(field, "FencePost", at.X, TOP + FENCE / 2, at.Z, 0.35, FENCE, 0.35, STEEL))
			end
			for _, high in { 1.3, 2.5, FENCE - 0.1 } do
				steel(Kit.rod(field, "FenceBar", from + Vector3.new(0, high, 0), to + Vector3.new(0, high, 0), 0.14, Kit.METAL))
			end
		end
		local wall = Kit.solid(Kit.part(field, "FenceWall", Vector3.new(0.4, FENCE, long), CFrame.lookAt((from + to) / 2 + Vector3.new(0, FENCE / 2, 0), to + Vector3.new(0, FENCE / 2, 0)), STEEL))
		wall.Transparency = 1
		wall.CastShadow = false
		wall.CanQuery = false -- a shot goes between the bars
	end
	local left, right = gate.x - gate.wide / 2, gate.x + gate.wide / 2
	run(r.x0, r.z0, left, r.z0)
	run(right, r.z0, r.x1, r.z0)
	run(r.x1, r.z0, r.x1, r.z1)
	run(r.x1, r.z1, r.x0, r.z1)
	run(r.x0, r.z1, r.x0, r.z0)
	for side, x in { [-1] = left, [1] = right } do
		dressed("SiloPost", field, CFrame.new(x, TOP, r.z0), function()
			painted(Kit.solid(Kit.box(field, "GatePost", x, TOP + 2.6, r.z0, 0.9, 5.2, 0.9, YELLOW)))
		end)
		-- Its two wings stand open for good, back against the fence.
		dressed("SiloGate", field, CFrame.new(x + side * 0.3, TOP, r.z0 + 0.6) * CFrame.Angles(0, if side < 0 then math.pi else 0, 0), function() end)
	end
	-- Slabs from the gate in between the silos, and between the other two.
	for _, spot in { { gate.x, 0, 5 }, { 85.5, 1, 4 } } do
		for index = 0, spot[3] - 1 do
			dressed("SiloSlab", field, CFrame.new(spot[1], TOP, r.z0 + 4.4 + (index + spot[2]) * 8), function() end)
		end
	end
	-- Gravel, from the loop in through the gate and along the silos.
	Kit.box(field, "Track", gate.x, TOP + 0.02, r.z0 + 1, 9, 0.06, 8, GRAVEL).Material = M.Ground
	Kit.box(field, "Yard", (r.x0 + r.x1) / 2, TOP + 0.01, (r.z0 + r.z1) / 2, r.x1 - r.x0 - 1, 0.05, r.z1 - r.z0 - 1, GRAVEL).Material = M.Ground
end

-- White light over the field, so it can be found in the dark from the garage.
local function floodMast(field: Model, x: number, z: number)
	local prop = Props.place("FloodlightMast", field, CFrame.new(x, TOP, z), FLOOD)
	local post = Kit.solid(steel(Kit.box(field, "FloodPost", x, TOP + 13, z, 1.2, 26, 1.2, STEEL)))
	if prop then
		Props.hide({ post })
	end
	local lamp = Kit.box(field, "FloodLight", x, TOP + 25, z - 1.4, 1, 0.3, 1, FLOOD)
	lamp.CFrame = CFrame.lookAt(lamp.Position, Vector3.new(x, TOP, z - 12))
	lamp.Transparency = if prop then 1 else 0
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Angle = 110
	light.Range = 56
	light.Brightness = 0.8
	light.Color = FLOOD
	light.Shadows = false
	light.Parent = lamp
end

function SiloField.build(): Model
	local field = Instance.new("Model")
	field.Name = "SiloField"
	-- It is watched from anywhere on the map.
	field.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	buildFence(field)
	for _, spot in MapPlan.SILOS.list do
		buildSilo(field, spot)
	end
	local r, gate = MapPlan.SILOS.area, MapPlan.SILOS.gate
	floodMast(field, 52.5, r.z1 - 2.4)
	floodMast(field, 85.5, r.z1 - 2.4)
	sign(field, "SiloSignField", gate.x - 12.5, r.z0 - 0.4, 8, 3.4, 3.9, { "MISSILE FIELD", "SILOS 07  08  09" }, WHITE, Color3.fromRGB(46, 62, 52))
	sign(field, "SiloSignArea", 107, r.z0 - 0.4, 7, 2.6, 3.9, { "RESTRICTED AREA" }, WHITE, RED)
	-- From the garage the count stands between two silos and hides neither.
	countBoard(field, 75.5, r.z0 + 1.2)
	field.Parent = Workspace
	return field
end

return SiloField
