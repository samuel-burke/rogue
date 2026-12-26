--!strict
-- What EON's helicopter is made of on this screen: the meshes from Blender
-- (assets/helicopter) if the server has them, and otherwise the same machine out of
-- plain parts, with the same sections and the same joints. client/Helicopter.luau flies
-- it. tools/show_helicopter.luau draws it without Studio.
--
-- Its front is -Z, and its zero is the hull's joint.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HeliRules = require(ReplicatedStorage.Shared.HeliRules)

type Bit = { part: BasePart, bone: string, at: CFrame }
export type Figure = {
	model: Model,
	bits: { Bit },
	parts: { BasePart },
	places: { CFrame },
	blades: { BasePart }, -- of both rotors
	discs: { BasePart }, -- what is seen of them at full speed
	slit: { BasePart },
	lens: { BasePart },
	heat: { BasePart },
}

local HeliFigure = {}

local ARMOR = Color3.fromRGB(58, 63, 55)
local FRAME = Color3.fromRGB(34, 36, 38)
local STEEL = Color3.fromRGB(128, 130, 132)
local RUBBER = Color3.fromRGB(29, 29, 30)
HeliFigure.SLIT = Color3.fromRGB(255, 40, 26)
HeliFigure.LENS = Color3.fromRGB(226, 238, 255)
HeliFigure.HEAT = Color3.fromRGB(255, 120, 40)
HeliFigure.SPAN = 12.6 -- of the rotor, from the middle
HeliFigure.TAIL_SPAN = 2.6

local LOOKS: { [string]: { any } } = {
	Armor = { ARMOR, Enum.Material.SmoothPlastic },
	Frame = { FRAME, Enum.Material.Metal },
	Steel = { STEEL, Enum.Material.Metal },
	Rubber = { RUBBER, Enum.Material.SmoothPlastic },
}

-- The body, section by section: z, then half as wide low, in the middle and on top, then
-- how high each of those is. As SHAPE in build_helicopter.py.
local SHAPE = {
	{ -11.3, 0.26, 0.46, 0.26, -1.30, -0.86, -0.48 },
	{ -9.2, 0.78, 1.16, 0.66, -1.74, -0.50, 0.42 },
	{ -6.6, 1.14, 1.72, 1.02, -2.02, -0.22, 1.42 },
	{ -3.2, 1.30, 2.02, 1.20, -2.18, 0.02, 2.05 },
	{ 1.2, 1.28, 2.00, 1.22, -2.08, 0.14, 2.16 },
	{ 4.8, 0.92, 1.46, 0.96, -1.34, 0.40, 1.92 },
	{ 6.8, 0.52, 0.86, 0.56, -0.42, 0.56, 1.56 },
	{ 12.0, 0.38, 0.62, 0.42, 0.22, 0.86, 1.44 },
	{ 17.2, 0.28, 0.44, 0.30, 0.66, 1.08, 1.46 },
}
local SEAM = 0.1 -- of the dark frame that shows between two plates

local function newFigure(): Figure
	local model = Instance.new("Model")
	model.Name = "HeliFigure"
	return { model = model, bits = {}, parts = {}, places = {}, blades = {}, discs = {}, slit = {}, lens = {}, heat = {} }
end

local function hang(figure: Figure, part: BasePart, bone: string, at: CFrame)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	table.insert(figure.bits, { part = part, bone = bone, at = at })
	table.insert(figure.parts, part)
	table.insert(figure.places, at)
	part.Parent = figure.model
end

local function add(figure: Figure, bone: string, look: string, size: Vector3, at: CFrame, shape: string?): BasePart
	local p: BasePart
	if shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		local block = Instance.new("Part")
		if shape == "Cylinder" then
			block.Shape = Enum.PartType.Cylinder
		end
		p = block
	end
	p.Name = look
	p.Size = size
	local with = LOOKS[look]
	if with then
		p.Color, p.Material = with[1], with[2]
	else
		p.Material = Enum.Material.Neon
	end
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CastShadow = look == "Armor" or look == "Frame"
	hang(figure, p, bone, at)
	return p
end

local function turned(x: number, y: number, z: number, rx: number?, ry: number?, rz: number?): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
end

-- A flat piece over four corners, `a` and `b` in front, `d` and `c` behind them.
local function plate(figure: Figure, look: string, a: Vector3, b: Vector3, c: Vector3, d: Vector3, thick: number, seam: number)
	local along = (c + d) / 2 - (a + b) / 2
	local across = (b + c) / 2 - (a + d) / 2
	local z = along.Unit
	local x = (across - z * across:Dot(z)).Unit
	add(figure, "Hull", look, Vector3.new(math.max(0.1, across.Magnitude - seam), thick, along.Magnitude - seam), CFrame.fromMatrix((a + b + c + d) / 4, x, z:Cross(x), z))
end

-- A rod from one point to another.
local function rod(figure: Figure, bone: string, look: string, a: Vector3, b: Vector3, wide: number)
	local way = b - a
	local side = if math.abs(way.Unit.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	local x = way.Unit
	local z = x:Cross(side).Unit
	add(figure, bone, look, Vector3.new(way.Magnitude, wide, wide), CFrame.fromMatrix((a + b) / 2, x, z:Cross(x), z), "Cylinder")
end

local function hull(figure: Figure)
	for index = 1, #SHAPE - 1 do
		local p, q = SHAPE[index], SHAPE[index + 1]
		local isTail = index >= 7
		local long = q[1] - p[1]
		local middle = (p[1] + q[1]) / 2
		-- The dark inside, small enough to stay behind the plates at both ends.
		local low, high = math.max(p[5], q[5]) + 0.1, math.min(p[7], q[7]) - 0.1
		if high - low > 0.3 then
			add(figure, "Hull", "Frame", Vector3.new(math.min(p[4], q[4]) * 1.9, high - low, long), turned(0, (low + high) / 2, middle))
		end
		add(figure, "Hull", "Frame", Vector3.new(math.min(p[3], q[3]) * 2 - 0.05, math.max(0.3, (high - low) * 0.3), long), turned(0, (p[6] + q[6]) / 2, middle, math.deg(math.atan((p[6] - q[6]) / long))))
		for _, side in { -1, 1 } do
			local function corner(s: { number }, level: number): Vector3
				return Vector3.new(s[1 + level] * side, s[4 + level], s[1])
			end
			plate(figure, "Armor", corner(p, 2), corner(p, 3), corner(q, 3), corner(q, 2), 0.18, SEAM)
			plate(figure, "Armor", corner(p, 1), corner(p, 2), corner(q, 2), corner(q, 1), 0.18, if isTail then SEAM else SEAM + 0.12)
		end
		plate(figure, "Armor", Vector3.new(-p[4], p[7], p[1]), Vector3.new(p[4], p[7], p[1]), Vector3.new(q[4], q[7], q[1]), Vector3.new(-q[4], q[7], q[1]), 0.18, SEAM)
		if not isTail then
			plate(figure, "Frame", Vector3.new(-p[2], p[5], p[1]), Vector3.new(p[2], p[5], p[1]), Vector3.new(q[2], q[5], q[1]), Vector3.new(-q[2], q[5], q[1]), 0.16, 0)
		end
	end
	-- Its eye: one thin line round the nose, and nothing behind it.
	for _, side in { -1, 1 } do
		for index = 1, 2 do
			local p, q = SHAPE[index], SHAPE[index + 1]
			local a = Vector3.new((p[3] + 0.1) * side, p[6] + 0.02, p[1])
			local b = Vector3.new((q[3] + 0.1) * side, q[6] + 0.02, q[1])
			if index == 2 then
				b = a:Lerp(b, 0.62)
			end
			local way = b - a
			table.insert(figure.slit, add(figure, "Hull", "Slit", Vector3.new(0.14, 0.1, way.Magnitude + 0.04), CFrame.lookAt((a + b) / 2, a)))
		end
	end
	table.insert(figure.slit, add(figure, "Hull", "Slit", Vector3.new(1.1, 0.1, 0.12), turned(0, -0.84, -11.36)))
	add(figure, "Hull", "Frame", Vector3.new(0.86, 0.62, 0.2), turned(0, -0.88, -11.28))
	rod(figure, "Hull", "Steel", Vector3.new(0.2, -1.2, -11.2), Vector3.new(0.2, -1.24, -12.9), 0.07)

	-- What carries the rotor.
	add(figure, "Hull", "Armor", Vector3.new(1.6, 0.7, 4.6), turned(0, 2.42, -0.4))
	add(figure, "Hull", "Armor", Vector3.new(1.4, 0.7, 1.6), turned(0, 2.42, -3.45), "Wedge")
	add(figure, "Hull", "Frame", Vector3.new(1, 0.8, 1.9), turned(0, 2.98, -0.4))
	rod(figure, "Hull", "Frame", Vector3.new(0, 3, -0.4), Vector3.new(0, 4.15, -0.4), 0.7)
	rod(figure, "Hull", "Steel", Vector3.new(0, 3.55, -0.4), Vector3.new(0, 3.68, -0.4), 1.44)
	rod(figure, "Hull", "Steel", Vector3.new(-0.45, 2.2, 3.4), Vector3.new(-0.45, 3.6, 3.9), 0.06)

	-- The tail: a fin up, one down, and the small wing with its two ends.
	add(figure, "Hull", "Armor", Vector3.new(0.34, 4.2, 1.7), turned(0, 3.2, 17.1, 24))
	add(figure, "Hull", "Frame", Vector3.new(0.42, 1.3, 1.5), turned(0, 1.4, 16.3, 24))
	add(figure, "Hull", "Armor", Vector3.new(0.26, 2, 1.1), turned(0, -0.1, 17.2, -28))
	add(figure, "Hull", "Frame", Vector3.new(0.9, 0.7, 0.9), turned(0.3, 3.5, 17.1))
	add(figure, "Hull", "Armor", Vector3.new(5.8, 0.14, 1.15), turned(0, 1.1, 14))
	for _, side in { -1, 1 } do
		add(figure, "Hull", "Armor", Vector3.new(0.13, 1.4, 1.2), turned(2.95 * side, 1.35, 14.15, 0, 0, -9 * side))
		-- The stub wings, and what hangs under them.
		add(figure, "Hull", "Armor", Vector3.new(3.9, 0.26, 2.3), turned(3.8 * side, 0.12, -0.25, 0, 0, -6 * side))
		add(figure, "Hull", "Frame", Vector3.new(1, 0.55, 2.4), turned(2.2 * side, 0.16, -0.4, 0, 0, -6 * side))
		add(figure, "Hull", "Frame", Vector3.new(0.2, 0.42, 2.4), turned(5.75 * side, -0.1, -0.2))
		add(figure, "Hull", "Frame", Vector3.new(0.22, 0.6, 1.5), turned(4.85 * side, -0.4, 0.15))
		add(figure, "Hull", "Frame", Vector3.new(0.22, 0.6, 1.3), turned(3.35 * side, -0.35, 0.15))
		rod(figure, "Hull", "Armor", Vector3.new(4.85 * side, -1.08, -1.4), Vector3.new(4.85 * side, -1.08, 1.9), 1.12)
		rod(figure, "Hull", "Frame", Vector3.new(4.85 * side, -1.08, -1.46), Vector3.new(4.85 * side, -1.08, -1.3), 0.92)
		for turn = 0, 5 do
			local angle = turn / 6 * math.pi * 2
			local x, y = 4.85 * side + math.cos(angle) * 0.29, -1.08 + math.sin(angle) * 0.29
			rod(figure, "Hull", "Steel", Vector3.new(x, y, -1.52), Vector3.new(x, y, -1.4), 0.2)
		end
		for _, off in { -0.33, 0.33 } do
			for _, y in { -0.78, -1.45 } do
				rod(figure, "Hull", "Armor", Vector3.new(3.35 * side + off, y, -1.4), Vector3.new(3.35 * side + off, y, 1.5), 0.32)
				rod(figure, "Hull", "Frame", Vector3.new(3.35 * side + off, y, -1.75), Vector3.new(3.35 * side + off, y, -1.38), 0.22)
			end
		end
		-- Legs and wheels.
		rod(figure, "Hull", "Frame", Vector3.new(1.4 * side, -1.8, -1.8), Vector3.new(2.05 * side, -2.5, -0.35), 0.3)
		rod(figure, "Hull", "Steel", Vector3.new(1.5 * side, -1.5, 0.3), Vector3.new(2 * side, -2.4, -0.45), 0.16)
		rod(figure, "Hull", "Rubber", Vector3.new(1.98 * side, -2.6, -0.25), Vector3.new(2.38 * side, -2.6, -0.25), 1.3)
		rod(figure, "Hull", "Steel", Vector3.new(2.3 * side, -2.6, -0.25), Vector3.new(2.42 * side, -2.6, -0.25), 0.6)
		-- Where it is bolted together.
		add(figure, "Hull", "Armor", Vector3.new(0.12, 0.95, 1.5), turned(1.86 * side, 1.02, -4.65, 0, 4.6 * side, 21 * side))
	end
	rod(figure, "Hull", "Frame", Vector3.new(0, 0.3, 13.2), Vector3.new(0, -0.55, 12.6), 0.14)
	rod(figure, "Hull", "Rubber", Vector3.new(-0.14, -0.6, 12.6), Vector3.new(0.14, -0.6, 12.6), 0.72)
	-- What holds the lamp.
	rod(figure, "Hull", "Frame", Vector3.new(0, -1.95, -4.2), Vector3.new(0, -2.3, -4.2), 1.2)
	for _, x in { -0.62, 0.62 } do
		add(figure, "Hull", "Frame", Vector3.new(0.13, 0.62, 0.42), turned(x, -2.55, -4.2))
	end
end

local function engines(figure: Figure)
	for _, side in { -1, 1 } do
		add(figure, "Engine", "Frame", Vector3.new(1.3, 1.25, 4.9), turned(1.35 * side, 0.12, -0.4))
		add(figure, "Engine", "Armor", Vector3.new(1.3, 0.22, 2.6), turned(1.36 * side, 0.8, -1.15))
		add(figure, "Engine", "Armor", Vector3.new(0.2, 0.95, 2.5), turned(2.04 * side, 0.14, -1.2, 0, 0, -6 * side))
		add(figure, "Engine", "Armor", Vector3.new(1.3, 0.2, 1.5), turned(1.36 * side, 0.74, 1.3, -9))
		local front = Vector3.new(1.38 * side, 0.12, -2.8)
		rod(figure, "Engine", "Armor", front, front - Vector3.new(0, 0, 0.5), 1.36)
		rod(figure, "Engine", "Frame", front - Vector3.new(0, 0, 0.42), front - Vector3.new(0, 0, 0.53), 1.08)
		rod(figure, "Engine", "Steel", front - Vector3.new(0, 0, 0.5), front - Vector3.new(0, 0, 0.62), 0.4)
		add(figure, "Engine", "Frame", Vector3.new(0.5, 0.86, 1.9), turned(2.1 * side, 0.1, 1.05, 0, 10 * side))
		for slot = 0, 3 do
			table.insert(figure.heat, add(figure, "Engine", "Heat", Vector3.new(0.08, 0.5, 0.14), turned((2.42 - 0.06 * slot) * side, 0.1, 0.5 + 0.36 * slot, 0, 10 * side)))
		end
		add(figure, "Engine", "Armor", Vector3.new(0.5, 0.14, 2.05), turned(2.2 * side, 0.58, 1.05, 0, 10 * side, -12 * side))
		rod(figure, "Engine", "Frame", Vector3.new(1.3 * side, 0.08, 1.95), Vector3.new(1.24 * side, 0, 2.75), 0.86)
	end
end

local function rotors(figure: Figure)
	local span = HeliFigure.SPAN
	rod(figure, "Rotor", "Frame", Vector3.new(0, -0.2, 0), Vector3.new(0, 0.35, 0), 1.1)
	rod(figure, "Rotor", "Armor", Vector3.new(0, 0.35, 0), Vector3.new(0, 0.55, 0), 0.85)
	for blade = 0, 4 do
		local turn = CFrame.Angles(0, blade / 5 * math.pi * 2, 0)
		add(figure, "Rotor", "Frame", Vector3.new(0.5, 0.2, 2.2), turn * CFrame.new(0, 0.05, -1.4))
		table.insert(figure.blades, add(figure, "Rotor", "Frame", Vector3.new(0.86, 0.09, span - 3), turn * CFrame.new(0, 0.05, -(2.4 + (span - 3) / 2)) * CFrame.Angles(math.rad(-0.8), 0, math.rad(6))))
	end
	rod(figure, "TailRotor", "Steel", Vector3.new(-0.2, 0, 0), Vector3.new(0.16, 0, 0), 0.5)
	for blade = 0, 1 do
		-- Two long ones through the middle are four.
		table.insert(figure.blades, add(figure, "TailRotor", "Frame", Vector3.new(0.08, HeliFigure.TAIL_SPAN * 2, 0.46), CFrame.Angles(blade * math.pi / 2 + 0.6, 0, 0)))
	end
end

local function chin(figure: Figure)
	rod(figure, "Lamp", "Frame", Vector3.new(0, 0, 0.5), Vector3.new(0, 0, -0.62), 1.02)
	rod(figure, "Lamp", "Frame", Vector3.new(0, 0, -0.5), Vector3.new(0, 0, -0.74), 1.16)
	local lens = add(figure, "Lamp", "Lens", Vector3.new(0.08, 0.96, 0.96), CFrame.new(0, 0, -0.75) * CFrame.Angles(0, math.rad(90), 0), "Cylinder")
	lens.Color = HeliFigure.LENS
	table.insert(figure.lens, lens)
	add(figure, "Lamp", "Armor", Vector3.new(0.98, 0.1, 0.62), turned(0, 0.62, -0.62, -6))
	-- And the gun in front of it.
	add(figure, "Cannon", "Frame", Vector3.new(0.72, 0.62, 1.5), turned(0, -0.42, 0.1))
	for _, side in { -1, 1 } do
		add(figure, "Cannon", "Armor", Vector3.new(0.16, 0.56, 1.25), turned(0.42 * side, -0.4, 0.05))
	end
	rod(figure, "Cannon", "Frame", Vector3.new(0, -0.42, -0.6), Vector3.new(0, -0.42, -1.7), 0.38)
	rod(figure, "Cannon", "Steel", Vector3.new(0, -0.42, -1.6), Vector3.new(0, -0.42, -3.6), 0.2)
	rod(figure, "Cannon", "Frame", Vector3.new(0, -0.42, -3.45), Vector3.new(0, -0.42, -4.1), 0.33)
end

-- A cylinder's edge has corners. Three in one another, each turned a little from the last and
-- a little smaller, and the edge is round and fades out.
local RINGS = { 1, 0.95, 0.88 }
local function ring(figure: Figure, bone: string, span: number, at: CFrame)
	local p = Instance.new("Part")
	p.Name = "Disc"
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(0.05, span * 2, span * 2)
	p.Color = Color3.fromRGB(40, 42, 46)
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = 0.94
	p.CastShadow = false
	hang(figure, p, bone, at)
	table.insert(figure.discs, p)
end

local function disc(figure: Figure, bone: string, span: number, at: CFrame)
	for index, share in RINGS do
		-- Not quite in one plane, or they flicker through one another.
		ring(figure, bone, span * share, at * CFrame.new(0.02 * index, 0, 0) * CFrame.Angles(math.rad(5 * index), 0, 0))
	end
end

function HeliFigure.new(parent: Instance): Figure
	local figure = newFigure()
	local source = ReplicatedStorage:FindFirstChild("HelicopterModel")
	if source then
		for _, mesh in source:GetChildren() do
			local named = string.split(mesh.Name, "_")
			local bone, look = named[1], named[2]
			if not mesh:IsA("BasePart") or not HeliRules.JOINTS[bone] then
				continue
			end
			local p = mesh:Clone() :: BasePart
			p.CastShadow = look == "Armor" or look == "Frame"
			hang(figure, p, bone, mesh.CFrame)
			if p:FindFirstChildOfClass("SurfaceAppearance") then
				p.Color = Color3.new(1, 1, 1) -- its paint is in the picture: a colour under it would tint that
			end
			if look == "Glow" then
				p.Color = if bone == "Lamp" then HeliFigure.LENS elseif bone == "Engine" then HeliFigure.HEAT else HeliFigure.SLIT
				table.insert(if bone == "Lamp" then figure.lens elseif bone == "Engine" then figure.heat else figure.slit, p)
			elseif (bone == "Rotor" or bone == "TailRotor") and (look == "Frame" or look == "Rubber") then
				table.insert(figure.blades, p) -- Rubber: the blades. Frame: what holds them
			end
		end
	else
		hull(figure)
		engines(figure)
		rotors(figure)
		chin(figure)
		for _, p in figure.slit do
			p.Color = HeliFigure.SLIT
		end
		for _, p in figure.heat do
			p.Color = HeliFigure.HEAT
		end
	end
	disc(figure, "Rotor", HeliFigure.SPAN, CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)))
	disc(figure, "TailRotor", HeliFigure.TAIL_SPAN, CFrame.identity)
	figure.model.Parent = parent
	return figure
end

-- Where a joint is, with what it is turned by.
function HeliFigure.joint(base: CFrame, bone: string, turn: CFrame?): CFrame
	return base * CFrame.new(HeliRules.JOINTS[bone]) * (turn or CFrame.identity)
end

-- All of it, `turns` for each joint that is not as it was built.
function HeliFigure.put(figure: Figure, base: CFrame, turns: { [string]: CFrame })
	local joints: { [string]: CFrame } = {}
	for bone in HeliRules.JOINTS do
		joints[bone] = HeliFigure.joint(base, bone, turns[bone])
	end
	for index, bit in figure.bits do
		figure.places[index] = joints[bit.bone] * bit.at
	end
	Workspace:BulkMoveTo(figure.parts, figure.places, Enum.BulkMoveMode.FireCFrameChanged)
end

return HeliFigure
