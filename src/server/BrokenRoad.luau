--!strict
-- Where a bridge has gone down, and the engineers' ramp that takes the car over the
-- gap. Samuel, Dec 24: "The missing chunk of road" looked like Roblox: a square hole
-- in the ground, and a block with a glowing edge.
--
-- Only looks. Nothing in here can be bumped into, stood on or hit by a ray, so the
-- jump is the same one it was: SortieSites.luau has the holes, the walls and the
-- wedge the car drives up, which is not seen any more.
--
--   BrokenRoad.edge(folder, edge, way, seed)     the torn end of the road
--   BrokenRoad.pit(folder, near, far, floor, seed) what fell in, between two of them
--   BrokenRoad.ramp(folder, up, w, h, long)      the steel ramp, put on a wedge
--   BrokenRoad.shore(folder, edge, way)          what the bridge lay on, there or not
--
-- With the models uploaded (assets/industry) they stand here, else the parts.
--
-- `edge` is the middle of the edge at ground height and `way` points out over the gap.

local Props = require(script.Parent.Props)

local BrokenRoad = {}

local ASPHALT = Color3.fromRGB(62, 64, 67)
local CONCRETE = Color3.fromRGB(122, 120, 114)
local BROKEN = Color3.fromRGB(104, 101, 95) -- a fresh break is darker than a worn face
local CRACK = Color3.fromRGB(24, 25, 27)
local RUST = Color3.fromRGB(86, 72, 64) -- dull paint: CorrodedMetal glows orange in the sun
local RAIL = Color3.fromRGB(118, 122, 124)
local LINE = Color3.fromRGB(150, 122, 70)
local PLATE = Color3.fromRGB(86, 90, 90)
local FRAME = Color3.fromRGB(66, 72, 62) -- the olive of the engineers
local WORN = Color3.fromRGB(150, 118, 52)
local AMBER = Color3.fromRGB(255, 165, 70)
local M = Enum.Material

local WIDE = 26 -- the road and its shoulders

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function rod(parent: Instance, name: string, from: Vector3, to: Vector3, wide: number, color: Color3, material: Enum.Material): Part
	return part(parent, name, Vector3.new(wide, wide, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to), color, material)
end

-- Its own space at an edge: x across the road, y up, z out over the gap.
local function frameOf(edge: Vector3, way: Vector3): CFrame
	return CFrame.new(edge) * CFrame.Angles(0, math.atan2(way.X, way.Z), 0)
end

-- A torn piece of the deck: concrete, what is left of the asphalt on it, and the iron
-- that sticks out of the end. `at` is the middle of its top, at the end it hangs from.
local function slab(folder: Instance, at: CFrame, wide: number, long: number, random: Random, irons: number)
	local thick = random:NextNumber(1.2, 1.7)
	part(folder, "BrokenSlab", Vector3.new(wide, thick, long), at * CFrame.new(0, -thick / 2 - 0.12, long / 2), if random:NextNumber() < 0.5 then CONCRETE else BROKEN, M.Concrete)
	local cover = long * random:NextNumber(0.62, 0.92)
	part(folder, "BrokenRoad", Vector3.new(wide * random:NextNumber(0.86, 1), 0.26, cover), at * CFrame.new(0, -0.06, cover / 2), ASPHALT, M.Asphalt)
	for _ = 1, irons do
		local x, y = random:NextNumber(-0.42, 0.42) * wide, random:NextNumber(-0.7, -0.25) * thick - 0.12
		local from = at * Vector3.new(x, y, long - 0.4)
		-- Bent on the way down, so in two pieces.
		local middle = from + at:VectorToWorldSpace(Vector3.new(random:NextNumber(-0.3, 0.3), random:NextNumber(-0.2, 0.25), random:NextNumber(0.9, 1.7)))
		rod(folder, "Rebar", from, middle, 0.15, RUST, M.Metal)
		rod(folder, "Rebar", middle, middle + at:VectorToWorldSpace(Vector3.new(random:NextNumber(-0.5, 0.5), random:NextNumber(-1.3, -0.3), random:NextNumber(0.3, 1))), 0.13, RUST, M.Metal)
	end
end

function BrokenRoad.edge(folder: Instance, edge: Vector3, way: Vector3, seed: number)
	local random = Random.new(seed)
	local at = frameOf(edge, way)
	if Props.place(if seed % 2 == 0 then "BridgeTornA" else "BridgeTornB", folder, at) then
		return
	end
	-- No two ends in one line, and the further out, the further down it sags.
	local x = -WIDE / 2
	local index = 0
	while x < WIDE / 2 - 1 do
		index += 1
		local wide = math.min(random:NextNumber(3.6, 7), WIDE / 2 - x)
		local long = random:NextNumber(1.6, 4) + (if index % 2 == 0 then 2.6 else 0)
		local sag = math.rad(random:NextNumber(2, 7) + long * 1.6)
		slab(folder, at * CFrame.new(x + wide / 2, 0.1, -0.5) * CFrame.Angles(sag, math.rad(random:NextNumber(-7, 7)), math.rad(random:NextNumber(-4, 4))), wide + 0.5, long, random, if index % 2 == 0 then 3 else 1)
		x += wide
	end
	-- One that only its iron still holds.
	local side = if random:NextNumber() < 0.5 then -1 else 1
	slab(folder, at * CFrame.new(side * random:NextNumber(4, 8), -1.2, 0.9) * CFrame.Angles(math.rad(random:NextNumber(58, 70)), math.rad(random:NextNumber(-12, 12)), math.rad(6 * side)), 7.5, 7.5, random, 3)

	-- Cracks run back into the road, each in two pieces.
	for number = 1, 6 do
		local from = Vector3.new(-9 + number * 2.7 + random:NextNumber(-0.8, 0.8), 0.2, 0.2)
		for bit = 1, 2 do
			local to = from + Vector3.new(random:NextNumber(-2.2, 2.2), 0, -random:NextNumber(2.4, 5.5))
			local middle, long = (from + to) / 2, (to - from).Magnitude
			part(folder, "Crack", Vector3.new(if bit == 1 then 0.3 else 0.14, 0.03, long), at * CFrame.lookAt(middle, to), CRACK, M.Asphalt)
			from = to
		end
	end
	-- What came down on the shoulders. Never in the lane.
	for _ = 1, 7 do
		local size = Vector3.new(random:NextNumber(0.6, 2.2), random:NextNumber(0.4, 1.1), random:NextNumber(0.6, 1.8))
		local spot = Vector3.new((if random:NextNumber() < 0.5 then -1 else 1) * random:NextNumber(9.6, 13.5), size.Y * 0.3, -random:NextNumber(1, 15))
		part(folder, "Rubble", size, at * CFrame.new(spot) * CFrame.Angles(random:NextNumber(-0.5, 0.5), random:NextNumber(0, 6), random:NextNumber(-0.5, 0.5)), BROKEN, M.Concrete)
	end
	-- The guard rail, torn off with the bridge and bent over the edge.
	for _, across in { -11.4, 11.4 } do
		for _, z in { -17, -10.5, -4 } do
			part(folder, "RailPost", Vector3.new(0.4, 2.6, 0.5), at * CFrame.new(across, 1.3, z) * CFrame.Angles(math.rad(if z == -4 then 14 else 0), 0, 0), RAIL, M.Metal)
		end
		local inside = if across < 0 then 0.35 else -0.35
		local points = {
			Vector3.new(across + inside, 2.1, -18), Vector3.new(across + inside, 2.1, -4.4),
			Vector3.new(across + inside + random:NextNumber(-0.6, 0.6), 1.5, 0.8),
			Vector3.new(across + inside + random:NextNumber(-1.8, 1.8), -2.4, 3.6),
		}
		for step = 2, #points do
			local a, b = points[step - 1], points[step]
			part(folder, "GuardRail", Vector3.new(0.2, 0.95, (b - a).Magnitude + 0.15), at * CFrame.lookAt((a + b) / 2, b), RAIL, M.Metal)
		end
	end
end

-- The abutment under a torn end. It is there while the bridge still stands as well.
function BrokenRoad.shore(folder: Instance, edge: Vector3, way: Vector3)
	Props.place("BridgeAbutment", folder, frameOf(edge, way))
end

-- The pier that is left and the span that lies against it. `floor` is the bottom.
function BrokenRoad.pit(folder: Instance, near: Vector3, far: Vector3, floor: number, seed: number)
	local random = Random.new(seed)
	local way = (far - near).Unit
	local gap = (far - near).Magnitude
	local at = frameOf((near + far) / 2, way)
	local low = floor - near.Y
	-- Well under the road, so nobody hits it on the way over.
	local top = -4.5
	-- The span lies as high as ever, however deep the water is.
	local rest = math.max(low, -12) * 0.62
	if Props.has("BridgeSpanFallen") then
		Props.place("BridgePierBroken", folder, at * CFrame.new(0, top, 1) * CFrame.Angles(math.rad(3), 0, math.rad(1.5)))
		for side = -1, 1, 2 do
			local tilt = CFrame.Angles(math.rad(side * random:NextNumber(17, 24)), math.rad(random:NextNumber(-9, 9)), math.rad(side * 4))
			local span = at * CFrame.new(side * 1.5, rest, side * (gap * 0.25)) * tilt * CFrame.Angles(0, if side < 0 then math.pi else 0, 0)
			Props.stretch(Props.place("BridgeSpanFallen", folder, span), span, Vector3.new(1, 1, gap * 0.36 / 20))
		end
		return
	end
	part(folder, "BrokenPier", Vector3.new(15, top - low, 3), at * CFrame.new(0, (top + low) / 2, 1) * CFrame.Angles(math.rad(3), 0, math.rad(1.5)), CONCRETE, M.Concrete)
	part(folder, "BrokenPier", Vector3.new(8, 1.6, 3.4), at * CFrame.new(-4.4, top + 0.3, 1) * CFrame.Angles(math.rad(3), 0, math.rad(9)), BROKEN, M.Concrete)
	for index = 0, 6 do
		local foot = at * Vector3.new(-6.6 + index * 2.2, top - 0.3, 1 + random:NextNumber(-0.8, 0.8))
		rod(folder, "Rebar", foot, foot + at:VectorToWorldSpace(Vector3.new(random:NextNumber(-0.7, 0.7), random:NextNumber(1.2, 2.3), random:NextNumber(-0.7, 0.7))), 0.16, RUST, M.Metal)
	end
	-- Two halves of the span: one end on the pier, or in the water.
	for side = -1, 1, 2 do
		local long = gap * 0.36
		local tilt = CFrame.Angles(math.rad(side * random:NextNumber(17, 24)), math.rad(random:NextNumber(-9, 9)), math.rad(side * 4))
		local span = at * CFrame.new(side * 1.5, rest, side * (gap * 0.25)) * tilt
		part(folder, "FallenSpan", Vector3.new(17, 1.5, long), span, CONCRETE, M.Concrete)
		part(folder, "FallenRoad", Vector3.new(15.6, 0.24, long * 0.94), span * CFrame.new(0, 0.84, 0), ASPHALT, M.Asphalt)
		part(folder, "FallenLine", Vector3.new(0.4, 0.06, long * 0.4), span * CFrame.new(0, 0.98, long * 0.18), LINE, M.Asphalt)
	end
	for _ = 1, 8 do
		local size = Vector3.new(random:NextNumber(1.8, 5), random:NextNumber(1.4, 3.6), random:NextNumber(1.8, 4.6))
		local spot = Vector3.new(random:NextNumber(-15, 15), low + size.Y * 0.35 + random:NextNumber(0, 2.4), random:NextNumber(-0.44, 0.44) * gap)
		part(folder, "Rubble", size, at * CFrame.new(spot) * CFrame.Angles(random:NextNumber(-0.6, 0.6), random:NextNumber(0, 6), random:NextNumber(-0.6, 0.6)), BROKEN, M.Concrete)
	end
end

-- The bank beside the road: stones along the rim and loose ground under them, so the
-- cut is not one straight line. `long` is how far to each side, `isClear` where one may lie.
function BrokenRoad.bank(folder: Instance, edge: Vector3, way: Vector3, long: number, seed: number, isClear: ((at: Vector3, wide: number) -> boolean)?)
	local random = Random.new(seed)
	local at = frameOf(edge, way)
	local isModel = Props.has("BankRockA")
	for side = -1, 1, 2 do
		local x = WIDE / 2 + (if isModel then 2.6 else 1.5)
		while x < long do
			local wide = random:NextNumber(4, 9)
			local tall = random:NextNumber(3, 6)
			local rock = part(folder, "BankRock", Vector3.new(wide, tall, random:NextNumber(3, 5)), at * CFrame.new(side * (x + wide / 2), -tall / 2 + random:NextNumber(0.1, 0.9), random:NextNumber(-0.4, 1)) * CFrame.Angles(math.rad(random:NextNumber(-16, 22)), math.rad(random:NextNumber(-24, 24)), math.rad(random:NextNumber(-10, 10))), Color3.fromRGB(78, 78, 74), M.Slate)
			if isClear and not isClear(rock.Position, if isModel then wide * 1.2 else wide) then
				rock:Destroy()
			elseif isModel then
				-- A heap of boulders where the block is, as large as it.
				local heap = rock.CFrame * CFrame.new(0, tall / 2 - 1.7, 0) * CFrame.Angles(0, if way.X + way.Z < 0 then 0.2 else -0.2, 0)
				local name = if math.floor(wide * 10) % 2 == 0 then "BankRockA" else "BankRockB"
				local prop = Props.place(name, folder, heap)
				Props.stretch(prop, heap, Vector3.one * (wide / 8))
				for _, mesh in if prop then prop:GetChildren() else {} do
					(mesh :: BasePart).CastShadow = false
				end
				rock:Destroy()
			end
			x += wide * random:NextNumber(0.75, 1.25)
		end
	end
end

-- THE RAMP -----------------------------------------------------------------------------

export type Piece = { part: BasePart, up: CFrame, down: CFrame }

-- Steel of the engineers: a plate on two girders, on legs. Down, it lies in the road
-- like a cover. Up, it stands under the car's wheels where the wedge is. It turns about
-- its foot.
function BrokenRoad.ramp(folder: Instance, up: CFrame, wide: number, tall: number, long: number): { Piece }
	local angle = math.atan2(tall, long)
	local slope = math.sqrt(tall * tall + long * long)
	-- The middle of the slope: z runs up it, y stands off it.
	local face = up * CFrame.Angles(-angle, 0, 0)
	local foot = up * CFrame.new(0, -tall / 2, -long / 2)
	local shut = foot * CFrame.new(0, 0.16, 0) * CFrame.Angles(angle, 0, 0) * foot:Inverse()
	local pieces: { Piece } = {}
	-- Made 16 wide, 6 tall and 24 long about its middle.
	local model = Props.place("JumpRamp", folder, up, AMBER)
	if model then
		Props.stretch(model, up, Vector3.new(wide / 16, tall / 6, long / 24))
		for _, mesh in model:GetChildren() do
			table.insert(pieces, { part = mesh :: BasePart, up = (mesh :: BasePart).CFrame, down = shut * (mesh :: BasePart).CFrame })
		end
		return pieces
	end
	local function add(name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material): Part
		local p = part(folder, name, size, at, color, material)
		table.insert(pieces, { part = p, up = at, down = shut * at })
		return p
	end
	-- Three plates with a seam between them.
	for index = -1, 1 do
		add("RampPlate", Vector3.new(wide / 3 - 0.1, 0.3, slope), face * CFrame.new(index * wide / 3, -0.13, 0), PLATE, M.DiamondPlate)
	end
	for side = -1, 1, 2 do
		add("RampGirder", Vector3.new(0.5, 1.1, slope), face * CFrame.new(side * (wide / 2 + 0.2), -0.35, 0), FRAME, M.Metal)
		add("RampEdge", Vector3.new(0.42, 0.05, slope * 0.96), face * CFrame.new(side * (wide / 2 - 0.7), 0.03, 0), WORN, M.Metal)
	end
	-- Bars across it for grip.
	for index = 0, 6 do
		add("RampBar", Vector3.new(wide - 2.2, 0.09, 0.28), face * CFrame.new(0, 0.05, -slope / 2 + 2 + index * (slope - 4) / 6), FRAME, M.Metal)
	end
	-- Legs, a beam under the end and a brace each way.
	local high = tall / 2 - 0.5
	for _, x in { -wide / 2 + 0.5, wide / 2 - 0.5 } do
		add("RampLeg", Vector3.new(0.7, tall - 0.5, 0.7), up * CFrame.new(x, -0.25, long / 2 - 0.9), FRAME, M.Metal)
		add("RampLeg", Vector3.new(0.6, tall * 0.55, 0.6), up * CFrame.new(x, -tall * 0.225, long * 0.06), FRAME, M.Metal)
	end
	add("RampBeam", Vector3.new(wide, 0.7, 0.5), up * CFrame.new(0, high, long / 2 - 0.5), FRAME, M.Metal)
	for side = -1, 1, 2 do
		local a, b = Vector3.new(side * (wide / 2 - 0.6), -tall / 2 + 0.2, long / 2 - 0.7), Vector3.new(0, high, long / 2 - 0.7)
		add("RampBrace", Vector3.new(0.35, 0.35, (b - a).Magnitude), up * CFrame.lookAt((a + b) / 2, b), RUST, M.Metal)
	end
	-- Two marker lamps, as on a road works. Enough to find it in the dark.
	for side = -1, 1, 2 do
		add("RampLampBox", Vector3.new(0.7, 0.8, 0.5), up * CFrame.new(side * (wide / 2 + 0.25), tall / 2 + 0.45, long / 2 - 0.4), CRACK, M.Metal)
		add("RampLamp", Vector3.new(0.46, 0.46, 0.56), up * CFrame.new(side * (wide / 2 + 0.25), tall / 2 + 0.5, long / 2 - 0.44), AMBER, M.Neon)
	end
	return pieces
end

return BrokenRoad
