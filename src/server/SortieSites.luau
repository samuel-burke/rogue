--!strict
-- The three places a sortie goes to (Sortie.luau), and what cuts each one off:
-- a trench that no one can cross on foot, with a steel ramp on the side the car
-- is on. The ground is cut open here, so Outside and LaunchSite stay as they
-- are. All of it is flat where a car takes off and lands.
--
--   FUEL      the depot on the west road. A 44 stud trench
--   GUIDANCE  the tracking station past the far corner of the launch site. A
--             washed out road, 64 studs
--   KEYS      the plant. A canal, 56
--
-- On the wide map there is a bridge over each. A ramp comes up only where EON has blown it,
-- and only on the side the car is on, so it is never in the way of a landing.

-- With Config.WideMap they stand further out, and there is a second way to each
-- (shared/MapPlan.luau). The machine and its walls come from there as well.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local NestRules = require(ReplicatedStorage.Shared.NestRules)
local River = require(ReplicatedStorage.Shared.River)
local BrokenRoad = require(script.Parent.BrokenRoad)
local Props = require(script.Parent.Props)

export type Rect = { x0: number, x1: number, z0: number, z1: number }
export type Side = "near" | "far"
export type Ramp = { wedge: WedgePart, lip: Part, up: CFrame, lipUp: CFrame, height: number, spot: Vector3, middle: Vector3, isUp: boolean, pieces: { BrokenRoad.Piece } }
-- `whole` is the model over the deck, if there is one: then the deck is not seen.
export type Bridge = { deck: Part, whole: { BasePart }, broken: { BasePart }, lane: Rect, isUp: boolean }
export type Mode = "Swarm" | "Bombs" | "Ram"
export type Site = {
	part: string,
	mode: Mode,
	pits: { Rect },
	island: { Rect }, -- the ground past the trench
	near: CFrame, -- where a car that missed the jump starts again
	far: CFrame,
	nearRamp: Ramp,
	farRamp: Ramp,
	case: Vector3,
	bridge: Bridge?,
	side: Side, -- which side the car was last on
}

local TOP = -0.1
-- Shallow enough that a hovering car stays level with the road. On the wide map there is
-- water in it, and it hovers over that.
local DEPTH = if Config.WideMap then -River.FLOOR else 12
local RAMP_WIDTH, RAMP_LENGTH = 16, 24
local RUN_UP = 64 -- full speed takes 60

local ROAD = Color3.fromRGB(74, 76, 80)
local DARK = Color3.fromRGB(46, 50, 56)
local EARTH = Color3.fromRGB(74, 76, 78)
local STEEL = Color3.fromRGB(120, 128, 138)
local LAMP = Color3.fromRGB(206, 228, 255)
local AMBER = Color3.fromRGB(255, 165, 70)

local Sites = {}

local function rect(x0: number, x1: number, z0: number, z1: number): Rect
	return { x0 = x0, x1 = x1, z0 = z0, z1 = z1 }
end

function Sites.isIn(rects: { Rect }, at: Vector3): boolean
	for _, r in rects do
		if at.X > r.x0 and at.X < r.x1 and at.Z > r.z0 and at.Z < r.z1 then
			return true
		end
	end
	return false
end

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, isSolid: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = isSolid
	p.CanQuery = isSolid
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.Concrete
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- CUTTING THE GROUND -----------------------------------------------------------

-- Takes a hole out of every flat part here: the ground, and the paint on it.
-- Anything standing in the hole goes.
local function cutOut(parent: Instance, hole: Rect)
	for _, item in parent:GetChildren() do
		if not item:IsA("Part") or item.Name == "Barrier" then
			continue
		end
		local at, size = item.Position, item.Size
		local isSquare = item.Shape == Enum.PartType.Block
			and item.CFrame.UpVector.Y > 0.999
			and item.CFrame.LookVector.Z < -0.999
		if not isSquare or at.Y + size.Y / 2 > 0.5 then
			if at.X > hole.x0 - 1 and at.X < hole.x1 + 1 and at.Z > hole.z0 - 1 and at.Z < hole.z1 + 1 then
				item:Destroy()
			end
			continue
		end
		local x0, x1 = at.X - size.X / 2, at.X + size.X / 2
		local z0, z1 = at.Z - size.Z / 2, at.Z + size.Z / 2
		if x1 <= hole.x0 or x0 >= hole.x1 or z1 <= hole.z0 or z0 >= hole.z1 then
			continue
		end
		local inX0, inX1 = math.max(x0, hole.x0), math.min(x1, hole.x1)
		for _, r in {
			rect(x0, hole.x0, z0, z1),
			rect(hole.x1, x1, z0, z1),
			rect(inX0, inX1, z0, hole.z0),
			rect(inX0, inX1, hole.z1, z1),
		} do
			if r.x1 - r.x0 > 0.05 and r.z1 - r.z0 > 0.05 then
				local piece = item:Clone()
				piece.Size = Vector3.new(r.x1 - r.x0, size.Y, r.z1 - r.z0)
				piece.CFrame = CFrame.new((r.x0 + r.x1) / 2, at.Y, (r.z0 + r.z1) / 2)
				piece.Parent = parent
			end
		end
		item:Destroy()
	end
end

-- The sides stand a hair inside the hole, clear of the cut edge of the ground.
local function wall(folder: Instance, x0: number, x1: number, z0: number, z1: number)
	local height = DEPTH - 0.05
	local size = Vector3.new(math.max(x1 - x0, 1), height, math.max(z1 - z0, 1))
	part(folder, "TrenchWall", size, CFrame.new((x0 + x1) / 2, TOP - 0.05 - height / 2, (z0 + z1) / 2), EARTH, true)
end

local function floor(folder: Instance, r: Rect)
	local size = Vector3.new(r.x1 - r.x0 + 2, 1, r.z1 - r.z0 + 2)
	part(folder, "TrenchFloor", size, CFrame.new((r.x0 + r.x1) / 2, TOP - DEPTH - 0.5, (r.z0 + r.z1) / 2), DARK, true)
end

-- RAMPS -------------------------------------------------------------------------

-- `edge` is the lip of the trench, and `way` is where the car is going.
local function ramp(folder: Instance, edge: Vector3, way: Vector3, height: number): Ramp
	local middle = Vector3.new(edge.X, TOP + height / 2, edge.Z) - way * RAMP_LENGTH / 2
	local up = CFrame.new(middle) * CFrame.Angles(0, math.atan2(way.X, way.Z), 0)
	local wedge = Instance.new("WedgePart")
	wedge.Name = "SortieRamp"
	wedge.Anchored = true
	wedge.CanTouch = false
	wedge.CastShadow = false
	wedge.Size = Vector3.new(RAMP_WIDTH, height, RAMP_LENGTH)
	wedge.CFrame = up
	-- What the car drives on. What is seen is the engineers' ramp (BrokenRoad.luau).
	wedge.Transparency = 1
	wedge.Parent = folder
	local lipUp = up * CFrame.new(0, height / 2, RAMP_LENGTH / 2 - 0.2)
	-- Only carries the light of the two marker lamps.
	local lip = part(folder, "SortieLip", Vector3.new(RAMP_WIDTH, 0.25, 0.4), lipUp, DARK, false)
	lip.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = AMBER
	light.Range = 26
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = lip
	local made: Ramp = {
		wedge = wedge,
		lip = lip,
		up = up,
		lipUp = lipUp,
		height = height,
		spot = lipUp.Position,
		middle = middle,
		isUp = true,
		pieces = BrokenRoad.ramp(folder, up, RAMP_WIDTH, height, RAMP_LENGTH),
	}
	return made
end

function Sites.setRamp(it: Ramp, isUp: boolean)
	if it.isUp == isUp then
		return
	end
	it.isUp = isUp
	local sunk = CFrame.new(0, -it.height - 0.4, 0)
	local info = TweenInfo.new(0.7, Enum.EasingStyle.Quad)
	-- Nothing to hit from the moment it starts down.
	it.wedge.CanCollide = isUp
	it.wedge.CanQuery = isUp
	TweenService:Create(it.wedge, info, { CFrame = if isUp then it.up else it.up * sunk }):Play()
	TweenService:Create(it.lip, info, { CFrame = if isUp then it.lipUp else it.lipUp * sunk }):Play()
	for _, piece in it.pieces do
		TweenService:Create(piece.part, info, { CFrame = if isUp then piece.up else piece.down }):Play()
	end
end

function Sites.setBridge(it: Bridge, isUp: boolean)
	if it.isUp == isUp then
		return
	end
	it.isUp = isUp
	it.deck.CanCollide = isUp
	it.deck.CanQuery = isUp
	it.deck.Transparency = if isUp and #it.whole == 0 then 0 else 1
	for _, p in it.whole do
		p.Transparency = if isUp then 0 else 1
	end
	for _, p in it.broken do
		p.Transparency = if isUp then 1 else 0
	end
	if not isUp then
		for _, dx in { -18, 0, 18 } do
			local blast = Instance.new("Explosion")
			blast.BlastPressure = 0
			blast.BlastRadius = 0
			blast.DestroyJointRadiusPercent = 0
			blast.ExplosionType = Enum.ExplosionType.NoCraters
			blast.Position = it.deck.Position + Vector3.new(dx, 2, 0)
			blast.Parent = Workspace
		end
	end
end

-- THE PLACES --------------------------------------------------------------------

type Put = (name: string, x: number, z: number, degrees: number, glow: Color3?) -> Model?
type Block = (x: number, z: number, sx: number, sy: number, sz: number, degrees: number?) -> ()

-- What stands at the far end, and unseen blocks to bump into.
local function dresser(folder: Instance): (Put, Block)
	local function put(name: string, x: number, z: number, degrees: number, glow: Color3?): Model?
		return Props.place(name, folder, CFrame.new(x, TOP, z) * CFrame.Angles(0, math.rad(degrees), 0), glow)
	end
	local function block(x: number, z: number, sx: number, sy: number, sz: number, degrees: number?)
		local at = CFrame.new(x, TOP + sy / 2, z) * CFrame.Angles(0, math.rad(degrees or 0), 0)
		part(folder, "Block", Vector3.new(sx, sy, sz), at, DARK, true).Transparency = 1
	end
	return put, block
end

-- A mast that lights the case. Its lamps look down.
local function mast(put: Put, block: Block, x: number, z: number, degrees: number)
	local prop = put("FloodlightMast", x, z, degrees, LAMP)
	local lamp = prop and prop:FindFirstChild("Glow")
	if lamp then
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 100
		light.Range = 44
		light.Brightness = 2.5
		light.Color = LAMP
		light.Shadows = false
		light.Parent = lamp
	end
	block(x, z, 1.4, 26, 1.4)
end

-- Two road blocks beside a crossing.
local function closed(put: Put, block: Block, x: number, z: number, isAcross: boolean)
	for _, side in { -15, 15 } do
		local bx, bz = if isAcross then x else x + side, if isAcross then z + side else z
		local turn = if isAcross then 90 else 0
		put("Barrier", bx, bz, turn)
		block(bx, bz, 7.9, 3.6, 2, turn)
	end
end

local function start(at: Vector3, way: Vector3): CFrame
	return CFrame.lookAt(at, at + way)
end

local X, Z = Vector3.xAxis, Vector3.zAxis

local function depot(folder: Instance): Site
	local pits = { rect(-124, -80, -60, 120), rect(-220, -124, 104, 120) }
	wall(folder, -81, -80, -60, 120)
	wall(folder, -124, -123, -60, 105)
	wall(folder, -220, -124, 104, 105)
	wall(folder, -220, -80, 119, 120)
	wall(folder, -220, -219, 104, 120)
	wall(folder, -124, -80, -60, -59)
	local put, block = dresser(folder)
	closed(put, block, -76, 73, true)
	put("WaterTank", -184, 12, 90, AMBER)
	block(-184, 12, 9, 16, 9.6)
	put("PumpUnit", -183, 25, 90, AMBER)
	block(-183, 25, 5, 6, 9)
	put("SupplyCrateLarge", -150, 13, 12, AMBER)
	put("SupplyCrateLarge", -145.6, 14.4, -20, AMBER)
	block(-148, 13.6, 8.6, 2.1, 2.6)
	put("GuardBooth", -138, 28, -90, AMBER)
	block(-138, 28, 10, 12, 10)
	mast(put, block, -160, 9, 180)
	return {
		part = "FUEL",
		mode = "Swarm",
		pits = pits,
		island = { rect(-222, -124, -62, 104) },
		near = start(Vector3.new(-56 + RUN_UP, TOP, 73), -X),
		far = start(Vector3.new(-148 - RUN_UP + 1, TOP, 73), X),
		nearRamp = ramp(folder, Vector3.new(-80, 0, 73), -X, 4),
		farRamp = ramp(folder, Vector3.new(-124, 0, 73), X, 4),
		case = Vector3.new(-160, TOP, 22),
		side = "near",
	}
end

local function station(folder: Instance): Site
	local pits = { rect(-220, -120, 256, 320), rect(-120, -96, 256, 430) }
	wall(folder, -220, -96, 256, 257)
	wall(folder, -220, -120, 319, 320)
	wall(folder, -120, -119, 319, 430)
	wall(folder, -97, -96, 256, 430)
	wall(folder, -220, -219, 256, 320)
	wall(folder, -120, -96, 429, 430)
	local put, block = dresser(folder)
	closed(put, block, -170, 252, false)
	put("DishMount", -197, 388, 0)
	block(-197, 388, 6, 13, 6)
	Props.place("DishHead", folder, CFrame.new(-197, TOP + 13, 388) * CFrame.Angles(0, math.rad(200), 0) * CFrame.Angles(math.rad(35), 0, 0))
	put("AntennaMast", -198, 362, 0, LAMP)
	block(-198, 362, 2.4, 20, 2.4)
	put(if Props.has("EonStack") then "EonStack" else "ServerRack", -143, 392, 0, LAMP)
	block(-143, 392, 4, 12, 3)
	mast(put, block, -150, 397, 180)
	return {
		part = "GUIDANCE",
		mode = "Bombs",
		pits = pits,
		island = { rect(-222, -120, 320, 432) },
		near = start(Vector3.new(-170, TOP, 232 - RUN_UP), Z),
		far = start(Vector3.new(-170, TOP, 344 + RUN_UP), -Z),
		nearRamp = ramp(folder, Vector3.new(-170, 0, 256), Z, 6),
		farRamp = ramp(folder, Vector3.new(-170, 0, 320), -Z, 6),
		case = Vector3.new(-150, TOP, 384),
		side = "near",
	}
end

-- The bridge over it. EON blows one up now and then, with somebody on the way to it
-- (Sortie.luau). Samuel, Dec 26: "I don't really like the map jumps. Maybe only this is
-- sometimes used by EON to blow up the road in front of you."
local SPAN, WIDE_AS = 56, 18 -- what the model is made for
local function buildBridge(folder: Instance, name: string, near: Vector3, far: Vector3, wide: number): Bridge
	local long = (far - near).Magnitude
	local x, z = (near.X + far.X) / 2, (near.Z + far.Z) / 2
	local lane = rect(math.min(near.X, far.X), math.max(near.X, far.X), z - wide / 2, z + wide / 2)
	local deck = part(folder, name, Vector3.new(long, 1.5, wide), CFrame.new(x, TOP - 0.72, z), ROAD, true)
	local broken: { BasePart } = {}
	-- The span with its girders and kerbs, and the pier it lies on. Its ends lie on the
	-- abutments (BrokenRoad.shore).
	local whole: { BasePart } = {}
	local middle = CFrame.new(x, TOP + 0.03, z) * CFrame.Angles(0, math.rad(90), 0)
	local span = Props.place("BridgeSpan", folder, middle)
	if span then
		Props.stretch(span, middle, Vector3.new(wide / WIDE_AS, 1, long / SPAN))
	end
	for _, prop in { span, Props.place("BridgePier", folder, CFrame.new(x, TOP - 2.4, z)) } do
		for _, mesh in (prop :: Model):GetChildren() do
			table.insert(whole, mesh :: BasePart)
		end
	end
	if #whole > 0 then
		deck.Transparency = 1
	end
	for _, info in if #whole > 0 then {} else { { lane.x0 + 0.2, 1 }, { lane.x1 - 0.2, -1 } } do
		local at = CFrame.new(info[1], TOP - 0.9, z) * CFrame.Angles(0, 0, math.rad(-55 * info[2])) * CFrame.new(6.5 * info[2], 0, 0)
		local p = part(folder, "BrokenDeck", Vector3.new(13, 1.4, wide - 1), at, ROAD, false)
		p.Transparency = 1
		table.insert(broken, p)
	end
	return { deck = deck, whole = whole, broken = broken, lane = lane, isUp = true }
end

local function plant(folder: Instance): Site
	local pits = { rect(148, 204, -60, 114), rect(204, 220, 98, 114) }
	wall(folder, 148, 149, -60, 114)
	wall(folder, 203, 204, -60, 99)
	wall(folder, 203, 220, 98, 99)
	wall(folder, 219, 220, 98, 114)
	wall(folder, 148, 220, 113, 114)
	wall(folder, 148, 204, -60, -59)
	local bridge = buildBridge(folder, "PlantBridge", Vector3.new(148, 0, 73), Vector3.new(204, 0, 73), 18)
	local put, block = dresser(folder)
	put("GuardBooth", 257, 38, 180, AMBER)
	block(257, 38, 10, 12, 10)
	put("WeaponLocker", 246, 31, 0, AMBER)
	block(246, 30, 5, 7.4, 2)
	put("SupplyCrateSmall", 241, 26, 25, AMBER)
	mast(put, block, 250, 34, 0)
	return {
		part = "KEYS",
		mode = "Ram",
		pits = pits,
		island = { rect(204, 382, -62, 98), rect(220, 382, 97, 112) },
		near = start(Vector3.new(124 - RUN_UP, TOP, 73), X),
		far = start(Vector3.new(228 + RUN_UP, TOP, 73), -X),
		nearRamp = ramp(folder, Vector3.new(148, 0, 73), X, 6),
		farRamp = ramp(folder, Vector3.new(204, 0, 73), -X, 6),
		case = Vector3.new(250, TOP, 24),
		bridge = bridge,
		side = "near",
	}
end

-- THE SAME THREE ON THE WIDE MAP ----------------------------------------------------

-- What a gap looks like: both torn ends, what lies in it, and the banks beside it. With
-- a bridge that still stands, the ends are not torn yet.
local function tear(folder: Instance, near: Vector3, far: Vector3, bridge: Bridge?, seed: number)
	local ground = Vector3.new(0, TOP, 0)
	local way = (far - near).Unit
	near, far = near * Vector3.new(1, 0, 1) + ground, far * Vector3.new(1, 0, 1) + ground
	local function isClear(at: Vector3, wide: number): boolean
		return not (Config.WideMap and River.isAtLadder(at.X, at.Z, wide / 2 + 0.5))
	end
	BrokenRoad.bank(folder, near, way, 36, seed + 1, isClear)
	BrokenRoad.bank(folder, far, -way, 36, seed + 2, isClear)
	local torn = Instance.new("Folder")
	torn.Name = "BrokenBridge"
	torn.Parent = folder
	BrokenRoad.shore(folder, near, way)
	BrokenRoad.shore(folder, far, -way)
	BrokenRoad.edge(torn, near, way, seed + 3)
	BrokenRoad.edge(torn, far, -way, seed + 4)
	BrokenRoad.pit(torn, near, far, TOP - DEPTH, seed + 5)
	if bridge then
		for _, item in torn:GetDescendants() do
			if item:IsA("BasePart") then
				item.Transparency = if bridge.isUp then 1 else 0
				table.insert(bridge.broken, item)
			end
		end
	end
end

local WIDE: { { part: string, mode: Mode } } = {
	{ part = "FUEL", mode = "Swarm" },
	{ part = "GUIDANCE", mode = "Bombs" },
	{ part = "KEYS", mode = "Ram" },
}

local function wideSites(folder: Instance): { Site }
	for _, bank in MapPlan.banks() do
		wall(folder, bank.x0, bank.x1, bank.z0, bank.z1)
	end
	local put, block = dresser(folder)
	local list: { Site } = {}
	for index, info in WIDE do
		local name = info.part
		local jump = MapPlan.JUMPS[name]
		local near, far = Vector3.new(jump.near.x, 0, jump.near.z), Vector3.new(jump.far.x, 0, jump.far.z)
		local way = (far - near).Unit
		local nest = MapPlan.PLACES[name]
		-- Two road blocks beside the way over, where the bank is.
		closed(put, block, near.X - way.X * 4, near.Z, true)
		-- What it is guarded with: a lamp over the machine, a stand of crates and a hut.
		local frame = NestRules.frame(nest)
		local lamp = frame * Vector3.new(11, 0, 5)
		mast(put, block, lamp.X, lamp.Z, nest.degrees)
		local bridge = buildBridge(folder, if name == "KEYS" then "PlantBridge" else `{name}Bridge`, near, far, if name == "GUIDANCE" then 24 else 18)
		tear(folder, near, far, bridge, index * 10)
		table.insert(list, {
			part = name,
			mode = info.mode,
			pits = MapPlan.PITS[name],
			island = MapPlan.ISLANDS[name],
			near = start(Vector3.new(near.X, TOP, near.Z) - way * MapPlan.RUN, way),
			far = start(Vector3.new(far.X, TOP, far.Z) + way * MapPlan.RUN, -way),
			nearRamp = ramp(folder, near, way, jump.tall),
			farRamp = ramp(folder, far, -way, jump.tall),
			case = frame * NestRules.CORE,
			bridge = bridge,
			side = "near" :: Side,
		})
	end
	return list
end

function Sites.build(): (Folder, { Site })
	local folder = Instance.new("Folder")
	folder.Name = "Sorties"
	local isWide = Config.WideMap
	local sites = if isWide then wideSites(folder) else { depot(folder), station(folder), plant(folder) }
	for index, site in if isWide then {} else sites do
		tear(folder, site.nearRamp.spot, site.farRamp.spot, site.bridge, index * 10)
	end

	-- The sign to the west stood where the trench is now.
	local outside = Workspace:FindFirstChild("Outside")
	for _, item in if outside and not isWide then outside:GetChildren() else {} do
		-- And the old checkpoint stood where the new road blocks go.
		local isOld = item.Name == "Roadblock" or item.Name == "RoadblockStripe" or item.Name == "RoadblockLamp" or item.Name == "Cone"
		-- Its models too (Props.luau), or they stand in the way of the jump.
		local body: Instance? = item
		if item.Name == "SawhorseProp" or item.Name == "TrafficConeProp" then
			isOld = true
			body = item:FindFirstChildWhichIsA("BasePart")
		end
		if isOld and body and body:IsA("BasePart") and body.Position.X < -70 then
			item:Destroy()
		elseif (item.Name == "SignPost" or item.Name == "RoadSign") and item:IsA("BasePart") and math.abs(item.Position.X + 92) < 1 then
			item.CFrame += Vector3.new(40, 0, 4)
		end
	end
	for _, site in sites do
		for _, pit in site.pits do
			floor(folder, pit)
			for _, name in { "Outside", "LaunchSite" } do
				local ground = Workspace:FindFirstChild(name)
				if ground then
					cutOut(ground, pit)
				end
			end
		end
		Sites.setRamp(site.nearRamp, false)
		Sites.setRamp(site.farRamp, false)
	end
	folder.Parent = Workspace
	return folder, sites
end

return Sites
