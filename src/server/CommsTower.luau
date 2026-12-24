--!strict
-- The comms tower: a lattice mast with a big dish that really turns and tilts, on
-- a fenced pad south of the yard, with a side road from the south road. Dead air
-- (DeadAir.luau) is played here, through what CommsTower.works() gives back.
--
-- Everything to work with is on one board at the mast's foot, which looks west,
-- at whoever comes in by the gate. From left to right: the breaker, the wheel
-- that turns the dish, the wheel that tilts it, and the plate over the key.
--
-- `turn` is a compass: 0 is north (-Z, where the base is), 90 is east (+X).
-- `tilt` is up from level: 0 looks at the horizon, 90 straight up.
--
-- Its red warning lamps have a battery and never go out, so it can be found in
-- the dark. All the white ones follow setPower.

local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)

export type Control = { at: Vector3, prompt: ProximityPrompt }
export type Works = {
	standAt: Vector3,
	reach: number,
	breaker: Control & { set: (isOn: boolean) -> () },
	turn: Control & { set: (degrees: number) -> () },
	tilt: Control & { set: (degrees: number) -> () },
	key: Control & { set: (isTurned: boolean) -> () },
	plate: { at: Vector3, set: (name: string) -> () },
	knock: () -> (),
	setPower: (isOn: boolean) -> (),
}
export type Rect = { x0: number, x1: number, z0: number, z1: number }

local GROUND = -0.1 -- as in LaunchSite.luau, whose flat ground this stands on
local PAD = 0.2 -- the top of the concrete: low enough to walk onto

local ROAD = Color3.fromRGB(74, 76, 80)
local EDGE = Color3.fromRGB(160, 168, 174)
local CONCRETE = Color3.fromRGB(102, 108, 114)
local STEEL = Color3.fromRGB(120, 128, 138)
local DARK = Color3.fromRGB(58, 64, 72)
local OLIVE = Color3.fromRGB(88, 102, 80)
local PALE = Color3.fromRGB(196, 202, 208)
local LAMP = Color3.fromRGB(206, 228, 255)
local AMBER = Color3.fromRGB(255, 176, 74)
local BEACON = Color3.fromRGB(255, 58, 44)
local REFLECT = Color3.fromRGB(190, 130, 50)
local WHEEL_RED = Color3.fromRGB(176, 44, 34)
local GREEN = Color3.fromRGB(112, 214, 130)
local UNLIT = Color3.fromRGB(52, 56, 60)

local CommsTower = {}

-- The middle of the mast, on the pad.
CommsTower.MAST = Vector3.new(80, PAD, 135)
-- Inside the fence.
CommsTower.LOT = { x0 = 62, x1 = 102, z0 = 115, z1 = 155 } :: Rect
-- From the edge of the south road to the gate, and a place to leave the car or
-- the truck beside it.
CommsTower.ROAD = { x0 = 11, x1 = 61, z0 = 122, z1 = 134 } :: Rect
CommsTower.LAYBY = { x0 = 40, x1 = 61, z0 = 112, z1 = 144 } :: Rect
-- The way through the fence, on its west side.
CommsTower.GATE = { x0 = 61, x1 = 63, z0 = 123, z1 = 131 } :: Rect

local MAST = CommsTower.MAST
-- Heights above the pad, and how far the legs stand from the middle there.
local LEVELS = { 0, 12, 23, 33, 41, 47 }
local FOOT, HEAD = 4.5, 1.8
local DECK = 47
-- Where the dish turns and tilts. Its rim stays clear of the deck all the way.
local HINGE = MAST + Vector3.new(0, 62, 0)
local DISH = 1.35 -- the roof's dish, larger: 21 studs across

-- The board. Its -Z looks west, so its +X is on the left of whoever stands there.
local BOARD = CFrame.new(73, PAD, 135) * CFrame.Angles(0, math.rad(90), 0)
local BREAKER_X, TURN_X, TILT_X, KEY_X = 6.4, 1, -3, -7.2
local WHEEL_Y = 3.9

local made: Works? = nil

function CommsTower.works(): Works
	return assert(made, "CommsTower.build has not run")
end

-- LAMPS ------------------------------------------------------------------------

-- Everything that goes out with the breaker.
type Lamp = { part: BasePart, color: Color3, light: Light? }

local function lit(list: { Lamp }, p: BasePart, color: Color3, light: Light?)
	p.Material = Enum.Material.Neon
	p.Color = color
	table.insert(list, { part = p, color = color, light = light })
end

local function pointLight(parent: Instance, range: number, brightness: number, color: Color3): PointLight
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	light.Shadows = false
	light.Parent = parent
	return light
end

local function spotLight(parent: Instance, face: Enum.NormalId, angle: number, range: number, brightness: number): SpotLight
	local light = Instance.new("SpotLight")
	light.Face = face
	light.Angle = angle
	light.Range = range
	light.Brightness = brightness
	light.Color = LAMP
	light.Shadows = false
	light.Parent = parent
	return light
end

-- THINGS THAT MOVE ---------------------------------------------------------------

type Piece = { part: BasePart, from: CFrame }

local function carry(pieces: { Piece }, p: BasePart, pivot: CFrame)
	table.insert(pieces, { part = p, from = pivot:ToObjectSpace(p.CFrame) })
end

local function move(pieces: { Piece }, pivot: CFrame)
	for _, piece in pieces do
		piece.part.CFrame = pivot * piece.from
	end
end

local function layer(prop: Model?, name: string): BasePart?
	local mesh = prop and prop:FindFirstChild(name)
	return if mesh and mesh:IsA("BasePart") then mesh else nil
end

local function unseen(p: Part): Part
	p.Transparency = 1
	p.CastShadow = false
	return p
end

local function promptOn(hub: BasePart, action: string, object: string, seconds: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = seconds
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = hub
	return prompt
end

-- THE GROUND -----------------------------------------------------------------------

local function flat(parent: Instance, name: string, r: Rect, lift: number, color: Color3): Part
	return Kit.box(parent, name, (r.x0 + r.x1) / 2, GROUND - 0.05 + lift, (r.z0 + r.z1) / 2, r.x1 - r.x0, 0.1, r.z1 - r.z0, color)
end

local function rect(x0: number, x1: number, z0: number, z1: number): Rect
	return { x0 = x0, x1 = x1, z0 = z0, z1 = z1 }
end

local function buildRoad(parent: Instance)
	local road, by = CommsTower.ROAD, CommsTower.LAYBY
	flat(parent, "Road", road, 0.02, ROAD).Material = Enum.Material.Asphalt
	flat(parent, "Road", rect(by.x0, by.x1, by.z0, road.z0), 0.02, ROAD).Material = Enum.Material.Asphalt
	flat(parent, "Road", rect(by.x0, by.x1, road.z1, by.z1), 0.02, ROAD).Material = Enum.Material.Asphalt
	for _, z in { road.z0 + 0.8, road.z1 - 0.8 } do
		flat(parent, "EdgeLine", rect(road.x0 + 1, by.x0, z - 0.2, z + 0.2), 0.05, EDGE)
	end
	for x = 16, 34, 9 do
		flat(parent, "RoadLine", rect(x, x + 4, 127.8, 128.2), 0.05, REFLECT)
	end
	-- Two bays each side of the way in.
	for _, z in { by.z0 + 0.3, road.z0 - 0.2, road.z1 + 0.2, by.z1 - 0.3 } do
		flat(parent, "BayLine", rect(by.x0 + 3, by.x1 - 3, z - 0.15, z + 0.15), 0.05, EDGE)
	end
	for x = 15, 35, 10 do
		for _, z in { road.z0 - 1, road.z1 + 1 } do
			Kit.neon(Kit.box(parent, "Reflector", x, 0.8, z, 0.3, 1.8, 0.3, REFLECT))
		end
	end

	-- For whoever drives south from the base: the turn is on their left.
	local at = Vector3.new(19, 6.9, 118)
	for _, dx in { -3.6, 3.6 } do
		Kit.box(parent, "SignPost", at.X + dx, 3.4, at.Z + 0.3, 0.4, 7, 0.4, STEEL)
	end
	local board = Kit.box(parent, "RoadSign", at.X, at.Y, at.Z, 10, 2.1, 0.4, OLIVE)
	Kit.lettering(Kit.face(board, Enum.NormalId.Front, 30, 0.3), "< COMMS TOWER", 0.12, 0.76, PALE)

	-- One road lamp half way, on the town's power like the others.
	local post = Kit.solid(Kit.box(parent, "LampPost", 37, 7, 119.8, 0.6, 14, 0.6, DARK))
	post.CastShadow = false
	local lamp: BasePart = Kit.neon(Kit.box(parent, "RoadLamp", 37, 14, 120.6, 1.8, 0.3, 2.2, LAMP))
	lamp = layer(Props.stand("RoadLamp", parent, CFrame.new(37, 0, 119.8) * CFrame.Angles(0, math.pi, 0), { post, lamp }, LAMP), "Glow") or lamp
	pointLight(lamp, 34, 1.2, LAMP)
end

-- Rods and razor wire along a line, facing out, with one unseen wall to bump into,
-- as around the yard (Outside.luau).
local function fence(parent: Instance, from: Vector3, to: Vector3, turn: number)
	local length = (to - from).Magnitude
	local facing = CFrame.Angles(0, turn, 0)
	local wall = unseen(Kit.solid(Kit.part(parent, "FenceWall", Vector3.new(length, 9, 0.4), CFrame.new((from + to) / 2 + Vector3.new(0, 4.5, 0)) * facing, STEEL)))
	-- Seen and shot through.
	wall.CanQuery = false
	local count = math.round(length / 8)
	for index = 1, count do
		local prop = Props.place("FenceSection", parent, CFrame.new(from:Lerp(to, (index - 0.5) / count)) * facing)
		for _, mesh in if prop then prop:GetChildren() else {} do
			(mesh :: BasePart).CastShadow = false
		end
	end
end

local function buildLot(parent: Instance, lamps: { Lamp })
	local lot, gate = CommsTower.LOT, CommsTower.GATE
	local pad = Kit.solid(Kit.box(parent, "Pad", (lot.x0 + lot.x1) / 2, PAD - 0.4, (lot.z0 + lot.z1) / 2, lot.x1 - lot.x0 + 2, 0.8, lot.z1 - lot.z0 + 2, CONCRETE))
	pad.Material = Enum.Material.Concrete
	pad.CastShadow = false
	-- A painted line at the last step up from the road.
	flat(parent, "GateLine", rect(gate.x0 - 0.5, gate.x0 - 0.1, gate.z0, gate.z1), 0.05, AMBER)

	local function at(x: number, z: number): Vector3
		return Vector3.new(x, PAD, z)
	end
	fence(parent, at(lot.x0, lot.z0), at(lot.x1, lot.z0), 0)
	fence(parent, at(lot.x0, lot.z1), at(lot.x1, lot.z1), math.pi)
	fence(parent, at(lot.x1, lot.z0), at(lot.x1, lot.z1), -math.pi / 2)
	fence(parent, at(lot.x0, lot.z0), at(lot.x0, gate.z0), math.pi / 2)
	fence(parent, at(lot.x0, gate.z1), at(lot.x0, lot.z1), math.pi / 2)

	-- A gate for people. The post in the middle keeps the car and the truck out,
	-- so nobody drives into the board.
	local frame = { Kit.metal(Kit.box(parent, "GateBeam", lot.x0, PAD + 10.2, (gate.z0 + gate.z1) / 2, 0.8, 0.7, gate.z1 - gate.z0 + 0.8, DARK)) }
	for _, z in { gate.z0, gate.z1 } do
		table.insert(frame, Kit.metal(Kit.solid(Kit.box(parent, "GatePost", lot.x0, PAD + 5, z, 0.8, 10, 0.8, STEEL))))
	end
	Props.stand("PersonGate", parent, CFrame.new(lot.x0, PAD, (gate.z0 + gate.z1) / 2) * CFrame.Angles(0, math.pi / 2, 0), frame)
	local strip = Kit.box(parent, "GateLamp", lot.x0 - 0.45, PAD + 10.2, (gate.z0 + gate.z1) / 2, 0.12, 0.25, 6, AMBER)
	lit(lamps, strip, AMBER, pointLight(strip, 18, 1.2, AMBER))
	local middle = at(lot.x0, (gate.z0 + gate.z1) / 2)
	Props.place("Bollard", parent, CFrame.new(middle), AMBER)
	local bollard = Kit.solid(Kit.box(parent, "GateBollard", middle.X, PAD + 1.5, middle.Z, 0.8, 3, 0.8, DARK))
	if Props.has("Bollard") then
		unseen(bollard)
	end

	-- A mast that lights the ground in front of the board.
	local spot = Vector3.new(65, PAD, 151)
	unseen(Kit.solid(Kit.box(parent, "FloodMast", spot.X, PAD + 13, spot.Z, 1.4, 26, 1.4, STEEL)))
	local prop = Props.place("FloodlightMast", parent, CFrame.new(spot), LAMP)
	local head = layer(prop, "Glow")
	if head then
		lit(lamps, head, LAMP, spotLight(head, Enum.NormalId.Bottom, 110, 44, 2))
	end
end

-- THE MAST -----------------------------------------------------------------------------

local CORNERS = { Vector3.new(1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1), Vector3.new(-1, 0, 1) }

-- A lamp's block, or the lit glass of its model, standing on `foot`. It keeps the
-- block's name, so whatever looks for it finds it.
local function modelled(parent: Instance, block: Part, name: string, foot: Vector3, color: Color3, scale: number?): BasePart
	local at = CFrame.new(foot)
	local prop = Props.stand(name, parent, at, { block }, color)
	Props.stretch(prop, at, Vector3.one * (scale or 1))
	local glass = layer(prop, "Glow")
	if glass then
		glass.Name = block.Name
	end
	return glass or block
end

local function warnLamp(parent: Instance, block: Part, foot: Vector3, scale: number?): BasePart
	return modelled(parent, Kit.neon(block), "WarnBeacon", foot, BEACON, scale)
end

local function whiteLamp(parent: Instance, block: Part, foot: Vector3): BasePart
	return modelled(parent, block, "MastLamp", foot, LAMP)
end

local function buildMast(parent: Instance, lamps: { Lamp })
	local function halfAt(height: number): number
		return FOOT + (HEAD - FOOT) * height / LEVELS[#LEVELS]
	end
	local function corner(index: number, height: number): Vector3
		return MAST + CORNERS[(index - 1) % 4 + 1] * halfAt(height) + Vector3.new(0, height, 0)
	end
	-- What the models of the mast, the deck, the cabinet and the lamps stand in for.
	local lattice: { BasePart }, top: { BasePart } = {}, {}
	local function add(list: { BasePart }, p: Part): Part
		table.insert(list, p)
		return p
	end
	for index = 1, 4 do
		local foot = corner(index, 0)
		local base = add(lattice, Kit.solid(Kit.box(parent, "Footing", foot.X, PAD + 0.5, foot.Z, 2.2, 1, 2.2, CONCRETE)))
		base.Material = Enum.Material.Concrete
		-- The legs are one bar each, and thinner higher up.
		add(lattice, Kit.solid(Kit.metal(Kit.rod(parent, "Leg", foot, corner(index, LEVELS[3]), 0.8, STEEL))))
		add(lattice, Kit.metal(Kit.rod(parent, "Leg", corner(index, LEVELS[3]), corner(index, DECK), 0.6, STEEL)))
		for bay = 1, #LEVELS - 1 do
			local low, high = LEVELS[bay], LEVELS[bay + 1]
			add(lattice, Kit.metal(Kit.rod(parent, "Brace", corner(index, low), corner(index + 1, high), 0.3, STEEL)))
			add(lattice, Kit.metal(Kit.rod(parent, "Brace", corner(index + 1, low), corner(index, high), 0.3, STEEL)))
			add(lattice, Kit.metal(Kit.rod(parent, "Girt", corner(index, high), corner(index + 1, high), 0.36, DARK)))
		end
	end

	-- A ladder up the east face, and the cables beside it, from a box at the foot.
	for _, dz in { -0.7, 0.7 } do
		add(lattice, Kit.rod(parent, "LadderSide", MAST + Vector3.new(FOOT - 0.4, 1, dz), MAST + Vector3.new(HEAD - 0.3, DECK, dz), 0.18, PALE))
	end
	for index = 1, 22 do
		local height = 1 + index * 2
		local x = halfAt(height) - 0.36
		add(lattice, Kit.rod(parent, "Rung", MAST + Vector3.new(x, height, -0.7), MAST + Vector3.new(x, height, 0.7), 0.14, PALE))
	end
	local riser = Kit.solid(Kit.metal(Kit.box(parent, "Riser", MAST.X + 1, PAD + 2, MAST.Z, 2.4, 4, 3, OLIVE)))
	Props.stand("MastCabinet", parent, CFrame.new(MAST + Vector3.new(1, 0, 0)), { riser })
	for _, dz in { -0.5, 0, 0.5 } do
		add(lattice, Kit.rod(parent, "Cable", MAST + Vector3.new(1, 4, dz), MAST + Vector3.new(0.3, DECK + 14, dz * 0.6), 0.24, if dz == 0 then Kit.CABLE else Kit.BLACK))
	end
	local isModelled = Props.stand("TowerMast", parent, CFrame.new(MAST), lattice) ~= nil

	-- The deck under the dish, with a rail around it.
	local wide = 9
	local deck = add(top, Kit.metal(Kit.box(parent, "Deck", MAST.X, PAD + DECK + 0.2, MAST.Z, wide, 0.4, wide, DARK)))
	deck.Material = Enum.Material.DiamondPlate
	for index = 1, 4 do
		local from = MAST + CORNERS[index] * (wide / 2 - 0.15) + Vector3.new(0, DECK + 0.4, 0)
		local to = MAST + CORNERS[index % 4 + 1] * (wide / 2 - 0.15) + Vector3.new(0, DECK + 0.4, 0)
		for _, height in { 1.3, 2.6 } do
			add(top, Kit.rod(parent, "DeckRail", from + Vector3.new(0, height, 0), to + Vector3.new(0, height, 0), 0.16, STEEL))
		end
		add(top, Kit.rod(parent, "DeckPost", from, from + Vector3.new(0, 3.2, 0), 0.24, STEEL))
		-- The warning lamps, on their battery: at the deck's corners. Low enough for
		-- the dish's rim to pass over them.
		local red = warnLamp(parent, Kit.box(parent, "WarnLamp", from.X, from.Y + 3.7, from.Z, 1.2, 1.2, 1.2, BEACON), MAST + CORNERS[index] * 4.18 + Vector3.new(0, DECK + 3.66, 0), 0.75)
		if index % 2 == 1 then
			pointLight(red, 30, 2, BEACON)
		end
	end
	-- And half way down, one on each side.
	for index = 1, 4 do
		local at = (corner(index, 23) + corner(index + 1, 23)) / 2
		local out = (at - MAST) * Vector3.new(1, 0, 1)
		-- The model has a shelf for each. The one beside the ladder is moved along.
		local shelf = MAST + out.Unit * 4.18 + Vector3.new(0, 23.42, if out.Unit.X > 0.5 then 2 else 0)
		warnLamp(parent, Kit.box(parent, "WarnLamp", at.X + out.Unit.X * 0.5, at.Y, at.Z + out.Unit.Z * 0.5, 0.9, 0.9, 0.9, BEACON), if isModelled then shelf else at + out.Unit * 0.5 - Vector3.new(0, 0.6, 0))
	end

	-- White lamps on the legs, so the lattice can be made out from the base.
	for index = 1, 4 do
		local at = corner(index, 33)
		local white: BasePart = Kit.box(parent, "MastLamp", at.X, at.Y, at.Z, 1, 0.7, 1, LAMP)
		if isModelled then
			white = whiteLamp(parent, white, MAST + CORNERS[index] * 3.454 + Vector3.new(0, 33.35, 0))
		end
		lit(lamps, white, LAMP, if index % 2 == 0 then pointLight(white, 26, 1.4, LAMP) else nil)
	end
	for _, side in { -1, 1 } do
		-- Two lamps on the deck, aimed up at the dish.
		local spot = MAST + Vector3.new(side * 3.2, DECK + 0.42, -side * 3.2)
		local uplight = whiteLamp(parent, Kit.box(parent, "DishLamp", spot.X, PAD + DECK + 0.65, spot.Z, 1.1, 0.5, 1.1, LAMP), spot)
		lit(lamps, uplight, LAMP, spotLight(uplight, Enum.NormalId.Top, 120, 36, 3))
	end

	-- The neck the dish sits on.
	add(top, Kit.metal(Kit.box(parent, "Neck", MAST.X, PAD + (DECK + 61.6) / 2, MAST.Z, 1.7, 61.6 - DECK, 1.7, STEEL)))
	for index = 1, 4 do
		local at = CORNERS[index] * 2.6
		add(top, Kit.metal(Kit.rod(parent, "NeckStay", MAST + at + Vector3.new(0, DECK + 0.4, 0), MAST + at * 0.25 + Vector3.new(0, 55, 0), 0.4, DARK)))
	end
	-- Its neck ends in the dish's drive, so it needs that one too.
	if Props.has("DishDrive") then
		Props.stand("TowerDeck", parent, CFrame.new(MAST + Vector3.new(0, DECK, 0)), top)
	end
end

-- Gives back what points it, in degrees.
local function buildDish(parent: Instance): (turn: number, tilt: number) -> ()
	local model = Instance.new("Model")
	model.Name = "TowerDish"
	model.Parent = parent
	local level = CFrame.new(HINGE)
	local turning: { Piece } = {}
	local tilting: { Piece } = {}

	-- The motor housing goes round with it.
	local drive = {
		Kit.metal(Kit.box(model, "Turntable", HINGE.X, HINGE.Y - 3.4, HINGE.Z, 3, 0.8, 3, DARK)),
		Kit.metal(Kit.box(model, "Motor", HINGE.X, HINGE.Y - 2.2, HINGE.Z + 2.6, 1.8, 2.4, 2, OLIVE)),
	}
	local made = Props.stand("DishDrive", model, level, drive)
	for _, p in if made then made:GetChildren() else drive do
		if p:IsA("BasePart") then
			carry(turning, p, level)
		end
	end

	local prop = Props.place("DishHead", model, level, BEACON)
	if prop then
		for _, mesh in prop:GetChildren() do
			if mesh:IsA("BasePart") then
				local from = level:ToObjectSpace(mesh.CFrame)
				mesh.Size *= DISH
				mesh.CFrame = level * (from.Rotation + from.Position * DISH)
				carry(tilting, mesh, level)
			end
		end
	else
		local bowl = Kit.disc(model, "Bowl", 21, 1, Vector3.zero, PALE)
		bowl.CFrame = level * CFrame.new(0, 0, -1) * CFrame.Angles(0, math.rad(90), 0)
		carry(tilting, bowl, level)
		carry(tilting, Kit.rod(model, "Feed", HINGE, HINGE - Vector3.zAxis * 9, 0.6, DARK), level)
	end
	-- A lamp at the tip of the feed, on the battery too: it shows which way the
	-- dish looks.
	local tip = Kit.neon(Kit.box(model, "Feed", HINGE.X, HINGE.Y, HINGE.Z - 9.9, 0.9, 0.9, 0.9, BEACON))
	carry(tilting, tip, level)

	return function(turn: number, tilt: number)
		local yaw = level * CFrame.Angles(0, -math.rad(turn), 0)
		move(turning, yaw)
		move(tilting, yaw * CFrame.Angles(math.rad(tilt), 0, 0))
	end
end

-- THE BOARD ------------------------------------------------------------------------------

local function sign(parent: Instance, text: string, at: CFrame, wide: number, high: number): SurfaceGui
	local plate = Kit.part(parent, "Sign", Vector3.new(wide, high, 0.12), at, Kit.BLACK)
	local gui = Kit.face(plate, Enum.NormalId.Front, 40, 0.3)
	Kit.lettering(gui, text, 0.1, 0.8, AMBER)
	return gui
end

type Wheel = { at: Vector3, prompt: ProximityPrompt, spin: (degrees: number) -> () }

local function buildWheel(parent: Instance, name: string, x: number, text: string, action: string): Wheel
	local model = Instance.new("Model")
	model.Name = name
	local at = BOARD * CFrame.new(x, WHEEL_Y, 0)
	local middle = at * CFrame.new(0, 0, -1.5)
	local hub = Kit.part(model, "Hub", Vector3.new(0.5, 0.5, 0.5), middle, WHEEL_RED)
	local pieces: { Piece } = {}
	local rim = layer(Props.place("ValveWheel", model, at), "Wheel")
	if rim then
		hub.Transparency = 1
		carry(pieces, rim, middle)
	else
		for index = 0, 2 do
			carry(pieces, Kit.part(model, "Spoke", Vector3.new(3, 0.3, 0.25), middle * CFrame.Angles(0, 0, index / 3 * math.pi), WHEEL_RED), middle)
		end
	end
	-- Painted on the rim, so it can be seen to go round.
	carry(pieces, Kit.part(model, "Mark", Vector3.new(0.4, 0.5, 0.4), middle * CFrame.new(0, 1.3, 0), PALE), middle)
	sign(model, text, BOARD * CFrame.new(x, 6.7, -0.1), 3.2, 0.9)
	model.Parent = parent
	return {
		at = middle.Position,
		prompt = promptOn(hub, action, text, 60),
		spin = function(degrees: number)
			-- Geared: a few degrees of the dish are a good pull on the wheel.
			-- More degrees go clockwise for whoever stands in front of it.
			move(pieces, middle * CFrame.Angles(0, 0, math.rad(degrees * 6)))
		end,
	}
end

type Breaker = { at: Vector3, prompt: ProximityPrompt, set: (isOn: boolean) -> () }

local function buildBreaker(parent: Instance): Breaker
	local model = Instance.new("Model")
	model.Name = "TowerBreaker"
	local base = BOARD * CFrame.new(BREAKER_X, 0, 0.3)
	local case = Kit.solid(Kit.metal(Kit.part(model, "Case", Vector3.new(6.2, 8.6, 1.9), base * CFrame.new(0, 4.3, -0.95), OLIVE)))
	local prop = Props.place("BreakerUnit", model, base)
	local pivot = base * CFrame.new(0, 2.6, -2.05)
	local lever: { Piece } = {}
	if prop then
		unseen(case)
		for _, name in { "Handle", "HandleMetal" } do
			local mesh = layer(prop, name)
			if mesh then
				carry(lever, mesh, pivot)
			end
		end
	else
		carry(lever, Kit.part(model, "Lever", Vector3.new(0.5, 1.6, 0.4), pivot * CFrame.new(0, 0.8, -0.4), WHEEL_RED), pivot)
	end
	sign(model, "BREAKER", base * CFrame.new(0, 6.5, -2.26), 4.6, 1.4)
	-- Red or green, whether the tower has power or not: it is wired in before it.
	local light = layer(prop, "Glow") or Kit.part(model, "BreakerLamp", Vector3.new(1.2, 0.4, 0.6), base * CFrame.new(0, 9, -1), BEACON)
	light.Material = Enum.Material.Neon
	local glow = pointLight(light, 10, 1.2, BEACON)
	local hub = Kit.part(model, "Hub", Vector3.one * 0.4, base * CFrame.new(0, 3.6, -2.8), WHEEL_RED)
	hub.Transparency = 1
	model.Parent = parent
	return {
		at = hub.Position,
		prompt = promptOn(hub, "Hold it up", "BREAKER", 60),
		set = function(isOn: boolean)
			-- Up is on.
			move(lever, pivot * CFrame.Angles(math.rad(if isOn then 0 else -70), 0, 0))
			light.Color = if isOn then GREEN else BEACON
			glow.Color = light.Color
		end,
	}
end

local function buildKey(parent: Instance): Breaker
	local model = Instance.new("Model")
	model.Name = "TowerKey"
	local base = BOARD * CFrame.new(KEY_X, 3.9, 0)
	local box = Kit.metal(Kit.part(model, "Box", Vector3.new(2, 2.2, 0.8), base * CFrame.new(0, 0, -0.4), OLIVE))
	local face = base * CFrame.new(0, -0.2, -0.85)
	local lock = Kit.metal(Kit.part(model, "Lock", Vector3.new(0.9, 0.9, 0.12), face, STEEL))
	local pieces: { Piece } = {}
	local blade = Kit.metal(Kit.part(model, "Blade", Vector3.new(0.12, 0.3, 0.5), face * CFrame.new(0, 0, -0.25), PALE))
	local grip = Kit.metal(Kit.part(model, "Grip", Vector3.new(0.14, 0.9, 0.5), face * CFrame.new(0, 0, -0.7), Kit.PAINT))
	local prop = Props.stand("KeyBox", model, base, { box, lock, blade, grip })
	for _, p in if prop then { layer(prop, "Key"), layer(prop, "KeyMetal") } else { blade, grip } do
		carry(pieces, p :: BasePart, face)
	end
	local lamp = Kit.neon(Kit.part(model, "KeyLamp", Vector3.new(0.4, 0.4, 0.2), base * CFrame.new(0, 0.75, -0.85), BEACON))
	local hub = Kit.part(model, "Hub", Vector3.one * 0.4, face, STEEL)
	hub.Transparency = 1
	model.Parent = parent
	return {
		at = hub.Position,
		prompt = promptOn(hub, "Turn the key", "SEND KEY", 60),
		set = function(isTurned: boolean)
			move(pieces, face * CFrame.Angles(0, 0, math.rad(if isTurned then 90 else 0)))
			lamp.Color = if isTurned then GREEN else BEACON
		end,
	}
end

local function buildPlate(parent: Instance): { at: Vector3, set: (name: string) -> () }
	local at = BOARD * CFrame.new(KEY_X, 6.6, -0.12)
	local plate = Kit.metal(Kit.part(parent, "NamePlate", Vector3.new(4.8, 1.7, 0.14), at, PALE))
	for _, x in { -2.2, 2.2 } do
		Kit.part(parent, "Rivet", Vector3.new(0.18, 0.18, 0.1), at * CFrame.new(x, 0.65, -0.08), DARK)
	end
	local gui = Kit.face(plate, Enum.NormalId.Front, 40, 0.6)
	-- To be read here, and by nobody far away.
	gui.MaxDistance = 40
	Kit.lettering(gui, "", 0.14, 0.72, Color3.fromRGB(30, 34, 38))
	local label = gui:FindFirstChildOfClass("TextLabel") :: TextLabel
	return {
		at = at.Position,
		set = function(name: string)
			label.Text = name
		end,
	}
end

-- What the controls hang on, with a small roof and a lamp over them.
local function buildBoard(parent: Instance, lamps: { Lamp })
	local function piece(name: string, size: Vector3, at: Vector3, color: Color3): Part
		return Kit.metal(Kit.part(parent, name, size, BOARD * CFrame.new(at), color))
	end
	local blocks: { BasePart } = { Kit.solid(piece("Board", Vector3.new(20, 8, 0.4), Vector3.new(0, 4.3, 0.2), DARK)) }
	for _, x in { -9.8, -5, 3, 9.9 } do
		table.insert(blocks, piece("BoardPost", Vector3.new(0.5, 10.4, 0.5), Vector3.new(x, 5.2, 0.6), STEEL))
	end
	table.insert(blocks, piece("BoardRoof", Vector3.new(21, 0.3, 3.4), Vector3.new(0, 10.6, -0.7), STEEL))
	local strip: BasePart = piece("BoardLamp", Vector3.new(18, 0.16, 0.4), Vector3.new(0, 10.36, -1.9), LAMP)
	table.insert(blocks, strip)
	local prop = Props.stand("ControlBoard", parent, BOARD, blocks, LAMP)
	strip = layer(prop, "Glow") or strip
	-- Two lights, so both ends of the board can be read.
	lit(lamps, strip, LAMP, nil)
	for _, x in { -5, 5 } do
		local holder = piece("BoardLight", Vector3.new(0.6, 0.12, 0.4), Vector3.new(x, 10.2, -1.9), LAMP)
		holder.Transparency = if prop then 1 else 0
		lit(lamps, holder, LAMP, pointLight(holder, 14, 1.4, LAMP))
	end
	-- Where to stand.
	local line = Kit.part(parent, "StandLine", Vector3.new(19, 0.04, 0.25), BOARD * CFrame.new(0, 0.02, -7), Kit.PAINT)
	line.CastShadow = false
end

-- THE HUT ---------------------------------------------------------------------------------

local function buildHut(parent: Instance, lamps: { Lamp })
	local x0, x1, z0, z1, tall = 87, 99, 118, 127, 8.6
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local body = Kit.solid(Kit.box(parent, "Hut", cx, PAD + tall / 2, cz, x1 - x0, tall, z1 - z0, CONCRETE))
	body.Material = Enum.Material.Concrete
	local blocks = {
		body,
		Kit.metal(Kit.solid(Kit.box(parent, "HutRoof", cx, PAD + tall + 0.25, cz, x1 - x0 + 1, 0.5, z1 - z0 + 1, DARK))),
		Kit.box(parent, "HutPlinth", cx, PAD + 0.3, cz, x1 - x0 + 0.3, 0.6, z1 - z0 + 0.3, DARK),
		-- A shut door and slats on the west side, which looks at the gate.
		Kit.metal(Kit.box(parent, "HutDoor", x0 - 0.06, PAD + 3.9, 121, 0.2, 7, 3.6, OLIVE)),
		Kit.box(parent, "HutGrip", x0 - 0.25, PAD + 3.8, 122.3, 0.2, 0.9, 0.16, PALE),
		Kit.metal(Kit.box(parent, "HutCooler", cx + 2, PAD + tall + 1.3, cz, 3.4, 1.6, 3, STEEL)),
	}
	for row = 0, 5 do
		table.insert(blocks, Kit.box(parent, "HutSlat", x0 - 0.06, PAD + 4.2 + row * 0.45, 124.8, 0.16, 0.2, 2.6, DARK))
	end
	Props.stand("RadioHut", parent, CFrame.new(cx, PAD, cz) * CFrame.Angles(0, math.pi / 2, 0), blocks)
	local lamp = Kit.box(parent, "HutLamp", x0 - 0.25, PAD + 8, 121, 0.4, 0.3, 1.6, AMBER)
	lit(lamps, lamp, AMBER, pointLight(lamp, 16, 1.2, AMBER))

	-- Power in, and the run of cable to the mast.
	Props.place("PowerTransformer", parent, CFrame.new(94, PAD, 146) * CFrame.Angles(0, math.rad(90), 0))
	unseen(Kit.solid(Kit.box(parent, "Transformer", 94, PAD + 3, 146, 4.6, 6, 5, STEEL)))
	local runs = {
		{ Vector3.new(89, PAD + 0.25, 127), Vector3.new(89, PAD + 0.25, 135) },
		{ Vector3.new(94, PAD + 0.25, 143.5), Vector3.new(94, PAD + 0.25, 135) },
		{ Vector3.new(94, PAD + 0.25, 135), Vector3.new(82, PAD + 0.25, 135) },
	}
	for _, run in runs do
		Kit.rod(parent, "Cable", run[1], run[2], 0.4, Kit.CABLE)
	end
	Props.place("SupplyCrateLarge", parent, CFrame.new(84, PAD, 119.5) * CFrame.Angles(0, math.rad(8), 0))
	unseen(Kit.solid(Kit.box(parent, "Crate", 84, PAD + 1.05, 119.5, 4.2, 2.1, 2.6, OLIVE)))
end

-- ALL OF IT --------------------------------------------------------------------------------

function CommsTower.build(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "CommsTower"
	-- It is watched from the base, so it is never streamed out.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local lamps: { Lamp } = {}
	buildRoad(model)
	buildLot(model, lamps)
	buildMast(model, lamps)
	buildHut(model, lamps)
	buildBoard(model, lamps)
	local breaker = buildBreaker(model)
	local turnWheel = buildWheel(model, "TurnWheel", TURN_X, "TURN", "Turn the dish")
	local tiltWheel = buildWheel(model, "TiltWheel", TILT_X, "TILT", "Tilt the dish")
	local key = buildKey(model)
	local plate = buildPlate(model)
	local point = buildDish(model)

	local turn, tilt = 0, 0
	-- A knock dies out in half a second, on top of wherever it points by then.
	local shake = 0
	local jolts = 0
	local function aim()
		point(turn + shake, tilt - shake * 0.6)
	end
	local function setPower(isOn: boolean)
		for _, lamp in lamps do
			lamp.part.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
			lamp.part.Color = if isOn then lamp.color else UNLIT
			if lamp.light then
				lamp.light.Enabled = isOn
			end
		end
	end

	made = {
		standAt = (BOARD * CFrame.new(0, 3, -5)).Position,
		reach = 14,
		breaker = breaker,
		turn = {
			at = turnWheel.at,
			prompt = turnWheel.prompt,
			set = function(degrees: number)
				turn = degrees
				turnWheel.spin(degrees)
				aim()
			end,
		},
		tilt = {
			at = tiltWheel.at,
			prompt = tiltWheel.prompt,
			set = function(degrees: number)
				tilt = degrees
				tiltWheel.spin(degrees)
				aim()
			end,
		},
		key = key,
		plate = plate,
		knock = function()
			jolts += 1
			local mine = jolts
			task.spawn(function()
				for step = 1, 10 do
					shake = 7 * (1 - step / 10) * (if step % 2 == 0 then -1 else 1)
					aim()
					task.wait(0.05)
					if mine ~= jolts then
						return
					end
				end
			end)
		end,
		setPower = setPower,
	}
	-- As it stands on an ordinary day: running, and looking away over the hills.
	breaker.set(true)
	key.set(false)
	CommsTower.works().turn.set(135)
	CommsTower.works().tilt.set(30)
	setPower(true)
	model.Parent = parent
end

return CommsTower
