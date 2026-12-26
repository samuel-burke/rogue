--!strict
-- The country around the base (Config.WideMap), from the numbers in
-- shared/MapPlan.luau: roads, the town of Hollis, two bridges, the tunnel, the three
-- hideouts, the solar field and the woods. The hills and the water are in Land.luau,
-- the trenches, ramps and lamps of a strike in SortieSites.luau.
--
-- Everything is Parts and models that are uploaded already. The large things of steel and
-- concrete have models of their own (assets/industry); until those are uploaded they are
-- built of parts. With them, what is solid stays as it was, only unseen. What is not solid cannot
-- be hit by a ray either. Few lamps are real lights: each one costs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local River = require(ReplicatedStorage.Shared.River)
local Facade = require(script.Parent.Facade)
local Props = require(script.Parent.Props)
local TownCars = require(script.Parent.TownCars)

local TOP = MapPlan.TOP
local BED = River.FLOOR -- of the river
local POST = Color3.fromRGB(104, 110, 120)
local ROAD = Color3.fromRGB(74, 76, 80)
local DIRT = Color3.fromRGB(116, 104, 88)
local EDGE = Color3.fromRGB(160, 168, 174)
local LINE = Color3.fromRGB(190, 145, 70)
local CONCRETE = Color3.fromRGB(112, 116, 118)
local DARK = Color3.fromRGB(52, 56, 62)
local STEEL = Color3.fromRGB(104, 109, 113)
local RUST = Color3.fromRGB(86, 72, 64) -- dull paint: CorrodedMetal glows orange in the sun
local OLIVE = Color3.fromRGB(70, 80, 64)
local PALE = Color3.fromRGB(182, 184, 180)
local GLASS = Color3.fromRGB(26, 32, 40)
local PANEL = Color3.fromRGB(24, 38, 70)
local TRUNK = Color3.fromRGB(62, 52, 44)
local PINE = Color3.fromRGB(34, 50, 40)
local DEAD = Color3.fromRGB(84, 78, 72)
local PLY = Color3.fromRGB(116, 98, 74)
local TAR = Color3.fromRGB(38, 40, 44)
local CRANE = Color3.fromRGB(150, 116, 58)
local TANK = Color3.fromRGB(132, 132, 124)
local HIGHWAY = Color3.fromRGB(32, 70, 52)
local SIGN = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
local ROAD_SIGN = Font.new("rbxasset://fonts/families/HighwayGothic.json")
local LAMP = Color3.fromRGB(206, 228, 255)
local WARM = Color3.fromRGB(255, 205, 130)
local AMBER = Color3.fromRGB(255, 165, 70)
local RED = Color3.fromRGB(190, 45, 35)
local M = Enum.Material

local Country = {}

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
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
	p.Material = material or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Standing on the ground, or `low` above it.
local function box(parent: Instance, name: string, x: number, low: number, z: number, wide: number, tall: number, deep: number, color: Color3, material: Enum.Material?): Part
	return part(parent, name, Vector3.new(wide, tall, deep), CFrame.new(x, TOP + low + tall / 2, z), color, material)
end

local function solid(p: Part): Part
	p.CanCollide = true
	p.CanQuery = true
	return p
end

local function shaded(p: Part): Part
	p.CastShadow = true
	return solid(p)
end

local function unseen(p: Part): Part
	p.Transparency = 1
	return solid(p)
end

-- Steel under old paint, with the surface the props have.
local function painted(p: Part): Part
	p.Material = M.Metal
	p.MaterialVariant = "ArmorPaint"
	return p
end

-- A ramp, high at the back (+Z).
local function wedge(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or M.Metal
	p.Parent = parent
	return p
end

-- Upright and round.
local function drum(parent: Instance, name: string, x: number, low: number, z: number, wide: number, tall: number, color: Color3, material: Enum.Material?): Part
	local at = CFrame.new(x, TOP + low + tall / 2, z) * CFrame.Angles(0, 0, math.rad(90))
	local p = part(parent, name, Vector3.new(tall, wide, wide), at, color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function rod(parent: Instance, name: string, from: Vector3, to: Vector3, wide: number, color: Color3, material: Enum.Material?): Part
	local size = Vector3.new(wide, wide, (to - from).Magnitude)
	local up = if math.abs((to - from).Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
	return part(parent, name, size, CFrame.lookAt((from + to) / 2, to, up), color, material or M.Metal)
end

local function glow(p: Part, color: Color3, range: number?, brightness: number?): Part
	p.Material = M.Neon
	p.Color = color
	if range then
		local light = Instance.new("PointLight")
		light.Range = range
		light.Brightness = brightness or 1
		light.Color = color
		light.Shadows = false
		light.Parent = p
	end
	return p
end

local function ladder(parent: Instance, x: number, z: number, tall: number)
	local p = Instance.new("TrussPart")
	p.Name = "Ladder"
	p.Anchored = true
	p.CastShadow = false
	p.Size = Vector3.new(2, math.ceil(tall / 2) * 2, 2)
	p.CFrame = CFrame.new(x, TOP + p.Size.Y / 2, z)
	p.Color = STEEL
	p.Material = M.Metal
	p.Parent = parent
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function words(target: Part, face: Enum.NormalId, text: string, color: Color3, isLit: boolean, font: Font?): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = if isLit then 0 else 0.6
	gui.MaxDistance = 700
	gui.Parent = target
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.04, 0.08)
	label.Size = UDim2.fromScale(0.92, 0.84)
	label.FontFace = font or SIGN
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	return gui
end

-- The base's own street lamp. `toward` is the side its arm reaches out to.
local function streetLamp(parent: Instance, x: number, z: number, toward: Vector3, isLit: boolean)
	local post = solid(box(parent, "LampPost", x, 0, z, 0.6, 14, 0.6, POST, M.Metal))
	local head: BasePart = box(parent, "RoadLamp", x, 13.9, z, 2, 0.3, 2, DARK)
	local prop = Props.stand("RoadLamp", parent, CFrame.lookAlong(Vector3.new(x, 0, z), toward), { post, head }, if isLit then LAMP else DARK)
	head = Props.layer(prop, "Glow") or head
	if isLit then
		glow(head :: any, LAMP, 38, 1.4)
	else
		head.Material = M.SmoothPlastic
	end
end

local function floodMast(parent: Instance, x: number, z: number, degrees: number)
	local prop = Props.place("FloodlightMast", parent, CFrame.new(x, TOP, z) * CFrame.Angles(0, math.rad(degrees), 0), LAMP)
	local lamp = Props.layer(prop, "Glow")
	if lamp then
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 100
		light.Range = 50
		light.Brightness = 2.5
		light.Color = LAMP
		light.Shadows = false
		light.Parent = lamp
	end
	unseen(box(parent, "MastFoot", x, 0, z, 1.4, 26, 1.4, STEEL))
end

-- A model of assets/industry where these solid blocks are. True if it is there: then what
-- was only to look at need not be built. `by` pulls it to size.
local function stood(name: string, parent: Instance, at: CFrame, blocks: { BasePart }, by: Vector3?): boolean
	local model = Props.stand(name, parent, at, blocks)
	if model and by then
		Props.stretch(model, at, by)
	end
	return model ~= nil
end

-- ROADS ---------------------------------------------------------------------------------

-- Everything lies a hair higher than what it crosses, so no two surfaces fight.
local function buildRoads(country: Instance)
	local roads = folder(country, "Roads")
	for index, road in MapPlan.ROADS do
		local points = MapPlan.smooth(road.points, road.bend or 0, 60)
		local color = if road.isDirt then DIRT else ROAD
		local lift = 0.02 + index * 0.008
		local along = 0
		for step = 2, #points do
			local a, b = points[step - 1], points[step]
			local from, to = Vector3.new(a.x, TOP + lift - 0.05, a.z), Vector3.new(b.x, TOP + lift - 0.05, b.z)
			local long = (to - from).Magnitude
			-- Every other piece a hair higher: the ends of two lie over each other.
			local at = CFrame.lookAt((from + to) / 2, to) * CFrame.new(0, if step % 2 == 0 then 0.006 else 0, 0)
			local isBend = long < 16
			-- A little longer in a bend, so the outside has no gaps.
			part(roads, "Road", Vector3.new(road.wide, 0.1, long + (if isBend then road.wide * 0.16 else 0)), at, color, if road.isDirt then M.Ground else M.Asphalt)
			if not road.isDirt then
				for side = -1, 1, 2 do
					-- Not across the mouth of another road.
					local off, start = side * (road.wide / 2 - 0.8), nil :: number?
					local whole = long + (if isBend then 0.1 + road.wide * long / (road.bend or 60) / 2 else 0.1)
					local count = math.max(math.ceil(whole / 2), 1)
					for bit = 0, count do
						local spot = at * Vector3.new(off, 0, whole / 2 - (bit + 0.5) * whole / count)
						local isShown = bit < count and not MapPlan.isPaved(spot.X, spot.Z, index, 1, 1.2)
						if isShown then
							start = start or bit
						elseif start then
							local size = (bit - start) * whole / count
							part(roads, "EdgeLine", Vector3.new(0.4, 0.1, size), at * CFrame.new(off, 0.04, whole / 2 - start * whole / count - size / 2), EDGE)
							start = nil
						end
					end
				end
				-- Dashes, 8 long and 14 apart, all the way through the bends.
				local mark = (22 - along % 22) % 22
				while mark < long do
					local size = math.min(8, long - mark)
					local spot = at * CFrame.new(0, 0.04, long / 2 - mark - size / 2)
					if not MapPlan.isPaved(spot.X, spot.Z, index, index + 1, 0) then
						part(roads, "RoadLine", Vector3.new(0.4, 0.1, size), spot, LINE)
					end
					mark += 22
				end
			end
			along += long
		end
	end
	-- One lamp where the ways part, and dark ones between.
	for _, info in {
		{ -134, 87, 0, -1, 1 }, { -248, 86, 0, -1, 1 }, { -196, 60, 0, 1, 0 }, { -330, 60, 0, 1, 1 }, { -278, 138, 1, 0, 0 },
		{ -126, 124, -1, 0, 0 }, { -188, 250, -1, 0, 1 }, { -192, 346, -1, 0, 1 }, { 196, 316, 0, -1, 1 }, { 364, 316, 0, -1, 0 },
		{ 524, 212, -1, 0, 1 }, { 262, 59.5, 0, 1, 1 }, { 356, 59.5, 0, 1, 0 }, { -560, 59.5, 0, 1, 1 }, { -560, 316, 0, 1, 1 },
	} do
		streetLamp(roads, info[1], info[2], Vector3.new(info[3], 0, info[4]), info[5] == 1)
	end
end

-- `lines` begin with <, ^ or >, which become arrows. Arimo has them for certain.
local ARROWS = { ["<"] = "\u{2190}", ["^"] = "\u{2191}", [">"] = "\u{2192}" }
local function sign(parent: Instance, x: number, z: number, toward: Vector3, lines: { string })
	local posts: { BasePart } = {}
	for side = -1, 1, 2 do
		local across = toward:Cross(Vector3.yAxis) * side * 4
		table.insert(posts, box(parent, "SignPost", x + across.X, 0, z + across.Z, 0.35, 6 + 1.6 * #lines, 0.35, STEEL, M.Metal))
	end
	stood("SignFrame", parent, CFrame.lookAlong(Vector3.new(x, TOP, z), toward), posts, Vector3.new(1, (6 + 1.6 * #lines) / 10.8, 1))
	local tall = 1.6 * #lines + 0.4
	local middle = Vector3.new(x, TOP + 6 + tall / 2, z)
	local at = CFrame.lookAt(middle, middle + toward) * CFrame.new(0, 0, -0.35)
	local board = part(parent, "RoadSign", Vector3.new(11, tall, 0.2), at, HIGHWAY, M.Metal)
	local text = table.concat(lines, "\n"):gsub("[<^>]", function(way)
		return `<font face="Arimo">{ARROWS[way]}</font>`
	end)
	local gui = words(board, Enum.NormalId.Front, text, PALE, false, ROAD_SIGN)
	local label = gui:FindFirstChildOfClass("TextLabel")
	if label then
		label.RichText = true
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Position = UDim2.fromScale(0.07, 0.09)
		label.Size = UDim2.fromScale(0.86, 0.82)
	end
	-- The white line round the edge that every highway sign has.
	local rim = Instance.new("Frame")
	rim.BackgroundTransparency = 1
	rim.Position = UDim2.new(0, 7, 0, 7)
	rim.Size = UDim2.new(1, -14, 1, -14)
	rim.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = PALE
	stroke.Thickness = 3
	stroke.Parent = rim
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = rim
end

local function buildSigns(country: Instance)
	local signs = folder(country, "Signs")
	sign(signs, -124, 90, Vector3.xAxis, { "< DISH STATION", "^ HOLLIS  DEPOT" })
	sign(signs, -240, 90, Vector3.xAxis, { "< MILL BRIDGE", "^ RAIL DEPOT" })
	sign(signs, -276, 196, -Vector3.zAxis, { "MILL BRIDGE >" })
	sign(signs, 146, 192, -Vector3.xAxis, { "TUNNEL >", "DAM ROAD" })
	-- Into the open country, and out of it.
	sign(signs, 528, 300, Vector3.zAxis, { "^ DAM ROAD", "< TUNNEL" })
	sign(signs, 489, 214, -Vector3.zAxis, { "^ FREIGHT", "TUNNEL >" })
	sign(signs, 160, 440, -Vector3.zAxis, { "^ FREIGHT" })
	sign(signs, 162, 1206, -Vector3.zAxis, { "< DAM ROAD", "RIVER >" })
	sign(signs, -284, 836, Vector3.xAxis, { "^ DISH STATION" })
	sign(signs, -446, 230, Vector3.xAxis, { "> RAIL DEPOT", "< DISH STATION" })
end

-- THE TOWN -----------------------------------------------------------------------------------

-- Weathered brick, render and sheet steel. Each kind has a few, so no two neighbours match.
local LOOKS: { [string]: { material: Enum.Material, coats: { Color3 } } } = {
	Shop = { material = M.Brick, coats = { Color3.fromRGB(116, 82, 66), Color3.fromRGB(104, 92, 80), Color3.fromRGB(92, 62, 54) } },
	Flats = { material = M.Concrete, coats = { Color3.fromRGB(112, 112, 108), Color3.fromRGB(94, 102, 104), Color3.fromRGB(122, 112, 96) } },
	Hotel = { material = M.Brick, coats = { Color3.fromRGB(124, 104, 86) } },
	Hall = { material = M.Metal, coats = { Color3.fromRGB(88, 98, 98), Color3.fromRGB(110, 104, 92), Color3.fromRGB(78, 88, 96) } },
	Mill = { material = M.Brick, coats = { Color3.fromRGB(94, 58, 48) } },
}
local NAMES = { "DINER", "", "PHARMACY", "HOTEL HOLLIS", "", "SCHOOL HALL", "BUS GARAGE", "", "FIRE HOUSE", "MARKET", "", "LAUNDRY", "PUMP WORKS", "", "HOLLIS MILL" }
-- What is painted: window frames, shop fronts, doors.
local TRIMS = { Color3.fromRGB(134, 130, 118), Color3.fromRGB(66, 76, 70), Color3.fromRGB(104, 98, 88), Color3.fromRGB(72, 64, 58) }
local FASCIAS = { Color3.fromRGB(40, 58, 50), Color3.fromRGB(78, 40, 36), Color3.fromRGB(38, 48, 62), Color3.fromRGB(94, 84, 66) }
local PANES = { Color3.fromRGB(20, 26, 32), Color3.fromRGB(28, 34, 38), Color3.fromRGB(16, 20, 26) }
local BLIND = Color3.fromRGB(104, 100, 88)
local STONE = Color3.fromRGB(116, 112, 102)
local LEFT_ON = Color3.fromRGB(196, 146, 84)

-- `face` is the middle of a wall on the ground, looking out along -Z. The back of
-- each piece is sunk in the wall, and it stands `out` from it.
local function fixed(model: Instance, name: string, face: CFrame, x: number, y: number, wide: number, tall: number, out: number, color: Color3, material: Enum.Material?): Part
	return part(model, name, Vector3.new(wide, tall, out + 0.2), face * CFrame.new(x, y, 0.1 - out / 2), color, material)
end

-- A model that was made `wide` by `tall`, pulled to size. Its origin is the middle of its foot.
local function fitted(name: string, parent: Instance, at: CFrame, by: Vector3): Model?
	local prop = Props.place(name, parent, at)
	Props.stretch(prop, at, by)
	for _, mesh in if prop then prop:GetChildren() else {} do
		(mesh :: BasePart).CastShadow = false
	end
	return prop
end

local function tint(prop: Model?, layer: string, color: Color3)
	local mesh = Props.layer(prop, layer)
	if mesh then
		mesh.Color = color
	end
end

-- Planks nailed over a broken window. `at` is its middle, on what they are nailed to.
local function boards(model: Instance, at: CFrame, wide: number, tall: number): boolean
	return Facade.put("NailedBoards", model, at, Vector3.new(wide / 4, tall / 4.5, 1)) ~= nil
end

-- An old sash window: a painted frame, and in it two panes with the rail between them.
-- `kind`, from 0 to 1, says what became of it.
local function window(model: Instance, face: CFrame, x: number, y: number, wide: number, tall: number, trim: Color3, kind: number, isPlain: boolean)
	local glass = PANES[math.floor(kind * 97) % #PANES + 1]
	local isBoarded, isLit = kind < 0.13, kind > 0.965
	if Props.has("HouseWindow") then
		local at = face * CFrame.new(x, y - tall / 2, 0)
		local prop = fitted("HouseWindow", model, at, Vector3.new(wide / 3.2, tall / 4, 1))
		tint(prop, "Body", trim)
		tint(prop, "Glass", glass)
		if isBoarded and boards(model, face * CFrame.new(x, y, -0.12), wide + 0.4, tall * 0.94) then
			return
		elseif isBoarded then
			fixed(model, "Board", face, x, y, wide + 0.4, tall * 0.9, 0.34, PLY, M.WoodPlanks).CFrame *= CFrame.Angles(0, 0, math.rad(kind * 40 - 2))
		elseif isLit then
			glow(fixed(model, "HousePane", face, x, y - tall / 4, wide * 0.84, tall * 0.42, 0.06, LEFT_ON), LEFT_ON)
		elseif kind > 0.6 then
			-- A blind behind the bars of the upper sash, let down as far as it goes or not.
			local high = tall * (0.2 + (kind * 7 % 1) * 0.24)
			fixed(model, "Blind", face, x, y + tall * 0.46 - high / 2, wide * 0.84, high, 0.17, BLIND, M.Fabric)
		end
		return
	end
	if isBoarded and boards(model, face * CFrame.new(x, y, 0), wide + 0.5, tall + 0.4) then
		return
	elseif isBoarded then
		fixed(model, "Board", face, x, y, wide + 0.5, tall + 0.4, 0.2, PLY, M.WoodPlanks).CFrame *= CFrame.Angles(0, 0, math.rad(kind * 30 - 2))
		return
	end
	fixed(model, "WindowFrame", face, x, y, wide + 0.5, tall + 0.5, 0.1, trim, M.Wood)
	local function pane(at: number, high: number, out: number, color: Color3, material: Enum.Material): Part
		local p = fixed(model, "HousePane", face, x, at, wide - 0.1, high, out, color, material)
		p.Reflectance = if material == M.Glass then 0.1 else 0
		return p
	end
	if isPlain then
		pane(y, tall, 0.14, glass, M.Glass)
		return
	end
	local high = tall / 2 - 0.12
	if kind > 0.6 then
		pane(y + tall / 4, high, 0.18, BLIND, M.Fabric)
	else
		pane(y + tall / 4, high, 0.18, glass, M.Glass)
	end
	local low = pane(y - tall / 4, high, 0.14, glass, M.Glass)
	if isLit then
		glow(low, LEFT_ON)
	end
end

-- A shop front: one long dark window between painted posts, over a low wall.
local function shopFront(model: Instance, face: CFrame, across: number, trim: Color3, door: number, random: Random)
	local wide = across - 2.6
	local bays = math.max(2, math.round(wide / 5.6))
	local step = wide / bays
	local doorBay = math.clamp(math.floor((door + wide / 2) / step) + 1, 1, bays)
	local doorAt = (doorBay - (bays + 1) / 2) * step
	fixed(model, "ShopGlass", face, 0, 4.2, wide, 6.8, 0.06, PANES[3], M.Glass).Reflectance = 0.08
	if Props.has("ShopWindow") then
		for bay = 1, bays do
			if bay ~= doorBay then
				local prop = fitted("ShopWindow", model, face * CFrame.new((bay - (bays + 1) / 2) * step, 0.4, 0), Vector3.new(step / 5.6, 1, 1))
				tint(prop, "Body", trim)
			end
		end
		tint(fitted("HouseDoor", model, face * CFrame.new(doorAt, 0, 0), Vector3.new(step / 4, 1, 1)), "Body", trim)
	else
		for side = -1, 1, 2 do
			-- The low wall left and right of the door.
			local from, to = if side < 0 then -wide / 2 else doorAt + step / 2, if side < 0 then doorAt - step / 2 else wide / 2
			if to - from > 1 then
				fixed(model, "ShopWall", face, (from + to) / 2, 1.1, to - from, 1.5, 0.4, trim, M.WoodPlanks)
			end
		end
		fixed(model, "ShopRail", face, 0, 6.3, wide, 0.3, 0.3, trim, M.Wood)
		for bay = 0, bays do
			fixed(model, "ShopPost", face, (bay - bays / 2) * step, 3.9, 0.45, 7.4, 0.42, trim, M.Wood)
			if bay > 0 and bay ~= doorBay then
				fixed(model, "ShopBar", face, (bay - (bays + 1) / 2) * step, 4.1, 0.14, 4.6, 0.22, trim, M.Wood)
			end
		end
		fixed(model, "Door", face, doorAt, 3.2, 2.9, 6, 0.16, trim, M.Wood)
		fixed(model, "DoorGlass", face, doorAt, 3.9, 2, 3.6, 0.2, PANES[1], M.Glass)
	end
	-- One bay is gone, and somebody nailed boards over it.
	local broken = random:NextInteger(1, bays)
	if broken ~= doorBay then
		for index = 0, 1 do
			fixed(model, "Board", face, (broken - (bays + 1) / 2) * step, 2.9 + index * 2.3, step * 0.98, 2.2, 0.5 + index * 0.06, PLY, M.WoodPlanks).CFrame *= CFrame.Angles(0, 0, math.rad(index * 3 - 1))
		end
	end
end

-- A big steel shutter between its rails, and one of them stuck half way.
local function shutter(model: Instance, face: CFrame, x: number, color: Color3, isOpen: boolean)
	local low = if isOpen then 2.6 else 0
	if isOpen then
		fixed(model, "ShutterDark", face, x, 1.5, 9, 3, 0.05, Color3.fromRGB(12, 14, 16))
	end
	painted(fixed(model, "Shutter", face, x, (8.6 + low) / 2, 9, 8.6 - low, 0.16, color))
	for rib = 1, 4 do
		local y = low + (8.6 - low) * rib / 5
		fixed(model, "ShutterRib", face, x, y, 9, 0.16, 0.26, DARK, M.Metal)
	end
	fixed(model, "ShutterBox", face, x, 9.1, 10, 1, 0.7, STEEL, M.Metal)
	for side = -1, 1, 2 do
		fixed(model, "ShutterRail", face, x + side * 4.7, 4.3, 0.5, 8.6, 0.4, STEEL, M.Metal)
	end
end

local function roofUnit(model: Instance, at: CFrame)
	if fitted("RoofUnit", model, at, Vector3.one) then
		return
	end
	part(model, "RoofBox", Vector3.new(5, 2.6, 3.6), at * CFrame.new(0, 1.7, 0), STEEL, M.Metal)
	part(model, "RoofFan", Vector3.new(0.3, 2.4, 2.4), at * CFrame.new(-1, 3.05, 0) * CFrame.Angles(0, 0, math.rad(90)), DARK, M.Metal).Shape = Enum.PartType.Cylinder
end

-- The low roof of a shed.
local function gable(model: Instance, at: CFrame, across: number, back: number, tall: number)
	for side = -1, 1, 2 do
		local slope = at * CFrame.new(side * (across + 1.4) / 4, tall + 1.5, 0) * CFrame.Angles(0, math.rad(-90 * side), 0)
		wedge(model, "Roof", Vector3.new(back + 1.4, 3, (across + 1.4) / 2), slope, TAR, M.Metal)
	end
end

-- The steps, the posts and the door. It opens (Fixtures.luau): that moves the part called
-- Door, which is not seen, and what is called DoorGlass with it.
local function entry(model: Instance, at: CFrame, by: Vector3)
	Facade.put("HouseEntry", model, at, by)
	local middle = at * CFrame.new(0, 3.5 * by.Y, -0.18)
	local size = Vector3.new(3.4 * by.X, 6 * by.Y, 0.24)
	local door = part(model, "Door", size, middle, DARK, M.Wood)
	door.Transparency = 1
	local leaf = Facade.put("HouseLeaf", model, middle, Vector3.new(by.X, by.Y, 1))
	if leaf then
		leaf.Name = "DoorGlass"
	end
end

-- The same houses with the bays of assets/industry on them: real brick, deep windows, a
-- cornice, a doorway. Gives back how far they stand out from the box.
local function cladHouse(model: Instance, look: string, tall: number, size: { number }, wall: (side: number) -> CFrame, index: number, random: Random): number
	local isHall, isShop = look == "Hall", look == "Shop"
	local kind: Facade.Kind = if isHall then "Sheet" elseif look == "Flats" then "Stone" else "Brick"
	local out = Facade.OUT[kind]
	local high = if isHall then tall else tall - Facade.TOP
	local floors = if isHall then 1 else math.max(1, math.round(high / 9))
	for side = 1, 4 do
		local face = wall(side)
		-- The front and the back go over the ends of the other two.
		local long = if side < 3 then size[1] + out * 2 else size[2]
		Facade.wall(model, face, {
			kind = kind,
			long = long,
			tall = high,
			floors = floors,
			pick = function(floor: number, bay: number, bays: number): Facade.Bay?
				local isDoor = side == 1 and floor == 1
				if isDoor and isShop then
					return nil -- the shop's own front
				elseif isDoor and (isHall or bay == (bays + 1) // 2) then
					return "Blind"
				elseif side > 2 and (bay + floor + side) % 2 == 0 or isHall and bay % 2 == 0 then
					return "Blind" -- other houses stood there once
				end
				return "Window"
			end,
			each = function(at: CFrame, wide: number, tall: number)
				local fate = random:NextNumber()
				if fate < 0.13 and boards(model, at * CFrame.new(0, 0, -out), wide + 0.5, tall * 0.94) then
					return
				elseif fate < 0.13 then
					fixed(model, "Board", at * CFrame.new(0, 0, -out), 0, 0, wide + 0.5, tall * 0.92, 0.12, PLY, M.WoodPlanks).CFrame *= CFrame.Angles(0, 0, math.rad(fate * 40 - 2))
				elseif fate < 0.4 and not isHall then
					-- Not every window is black.
					Facade.put(if fate < 0.28 then "WindowSlats" else "WindowCloth", model, at * CFrame.new(0, 0, -0.09), Vector3.new(wide / 3.5, tall / 4.5, 1))
				elseif fate > 0.965 then
					-- Somebody left a lamp on.
					glow(fixed(model, "HousePane", at, 0, -tall * 0.24, wide * 0.84, tall * 0.4, 0.12, LEFT_ON), LEFT_ON)
				end
			end,
		})
		if not isHall then
			Facade.top(model, face, long, tall)
		end
	end
	local front = wall(1)
	local across, back = size[1], size[2]
	if isHall then
		local before = front * CFrame.new(0, 0, -out)
		Facade.put("SheetShutter", model, before * CFrame.new(-across * 0.24, 0, 0), Vector3.new(1, math.min(1, (tall - 1.8) / 10), 1))
		if across > 34 then
			Facade.put("SheetShutter", model, before * CFrame.new(across * 0.06, 0, 0), Vector3.new(1, math.min(1, (tall - 1.8) / 10), 1))
		end
		local x = if across > 28 then across * 0.36 else across * 0.3
		if Facade.put("HallFrame", model, before * CFrame.new(x, 0, 0), Vector3.new(1, 1, 1.5)) then
			-- What opens is the part called Door, which is not seen, and the leaf with it.
			-- The concrete foot of the wall stands 0.2 out, and the door before it.
			local middle = before * CFrame.new(x, 3.63, -0.19)
			local door = part(model, "Door", Vector3.new(3.24, 7.14, 0.17), middle, DARK, M.Metal)
			door.Transparency = 1
			door:SetAttribute("HasGrip", true)
			local leaf = Facade.put("HallLeaf", model, middle, Vector3.one)
			if leaf then
				leaf.Name = "DoorGlass"
			end
		else
			painted(fixed(model, "Door", before, x, 3.6, 3.4, 7.2, 0.2, DARK))
		end
	elseif isShop then
		local bays = math.max(2, math.round((across + out * 2) / 5.6))
		local step = (across + out * 2) / bays
		local door = (bays + 1) // 2
		local broken = random:NextInteger(1, bays)
		for bay = 1, bays do
			local at = front * CFrame.new((bay - (bays + 1) / 2) * step, 0, 0)
			if bay == door then
				entry(model, at, Vector3.new(step / 5.4, 0.95, 1))
			else
				Facade.put("ShopBay", model, at, Vector3.new(step / 5.6, 1, 1))
				if bay == broken and boards(model, at * CFrame.new(0, 4.25, -0.32), step * 0.92, 4.3) then
					continue
				elseif bay == broken then
					-- One pane is gone, and somebody nailed boards over it.
					for plank = 0, 1 do
						fixed(model, "Board", at, 0, 3.2 + plank * 2.1, step * 0.92, 2, 0.6 + plank * 0.06, PLY, M.WoodPlanks).CFrame *= CFrame.Angles(0, 0, math.rad(plank * 3 - 1))
					end
				end
			end
		end
	else
		-- In the bay without a window.
		local bays = math.max(1, math.round((across + out * 2) / 7))
		local step = (across + out * 2) / bays
		entry(model, front * CFrame.new(((bays + 1) // 2 - (bays + 1) / 2) * step, 0, -out), Vector3.one)
	end
	Facade.put("Downpipe", model, front * CFrame.new(across / 2 - 0.3, 0, 0), Vector3.new(1, high / 9, 1))
	if not isHall then
		local roof = front * CFrame.new(0, tall, back / 2)
		part(model, "Roof", Vector3.new(across - 0.6, 0.1, back - 0.6), roof * CFrame.new(0, 0.05, 0), TAR:Lerp(STONE, 0.25), M.Slate)
		Facade.put("RoofStack", model, roof * CFrame.new(across * 0.2, 0.1, back * 0.15) * CFrame.Angles(0, index * math.pi / 2, 0), Vector3.one)
	end
	return out
end

local function buildHouse(town: Instance, house: MapPlan.House, index: number, random: Random)
	local look, name = LOOKS[house.look], NAMES[index] or ""
	local coat, trim = look.coats[index % #look.coats + 1], TRIMS[index % #TRIMS + 1]
	local wide, deep, tall = house.wide, house.deep, house.tall
	-- Its own space: the front is at -Z, and `wide` runs along x of the map.
	local at = CFrame.new(house.x, TOP, house.z) * CFrame.Angles(0, math.rad(-house.face), 0)
	local across, back = wide, deep
	if house.face % 180 ~= 0 then
		across, back = deep, wide
	end
	local model = Instance.new("Model")
	model.Name = "House"
	model.Parent = town
	local walls = shaded(part(model, "Walls", Vector3.new(across, tall, back), at * CFrame.new(0, tall / 2, 0), coat, look.material))
	-- One box round the whole house makes a course on all four sides.
	local function course(name: string, y: number, high: number, out: number, color: Color3, material: Enum.Material?): Part
		return part(model, name, Vector3.new(across + out * 2, high, back + out * 2), at * CFrame.new(0, y, 0), color, material)
	end
	local faces = { { 0, back / 2, across }, { 180, back / 2, across }, { 90, across / 2, back }, { 270, across / 2, back } }
	local function wall(side: number): CFrame
		return at * CFrame.Angles(0, math.rad(faces[side][1]), 0) * CFrame.new(0, 0, -faces[side][2])
	end
	local front = wall(1)
	local isHall, isShop, isMill = house.look == "Hall", house.look == "Shop", house.look == "Mill"
	local floors = math.max(1, math.floor((tall - 2) / 9))
	local out = 0 -- how far the wall that is seen stands before the box
	if Facade.has() then
		walls:SetAttribute("Clad", Facade.OUT[if isHall then "Sheet" else "Brick"])
		out = cladHouse(model, house.look, tall, { across, back }, wall, index, random)
		if isHall then
			gable(model, at, across, back, tall)
		end
	else
		-- Splashed and mossy at the foot.
		course("Foot", 0.6, 1.2, 0.22, if isHall then CONCRETE else coat:Lerp(TAR, 0.55), M.Concrete)

		-- THE TOP. Sheds have a low gable, the rest a parapet with a stone on it.
		if isHall then
			painted(walls)
			gable(model, at, across, back, tall)
			course("Eaves", tall - 0.1, 0.5, 0.45, STEEL, M.Metal)
			for rib = 1, 5 do
				fixed(model, "Seam", front, (rib / 6 - 0.5) * across, tall / 2 + 0.6, 0.25, tall - 1.4, 0.12, coat:Lerp(TAR, 0.3), M.Metal)
			end
		else
			course("Cornice", tall - 1, 0.7, 0.55, STONE, M.Concrete)
			course("Parapet", tall + 0.4, 1.8, 0.08, coat, look.material)
			course("Roof", tall + 1.45, 0.35, 0.35, TAR:Lerp(STONE, 0.4), M.Slate)
			if isShop then
				-- The shops carry their heads a little higher in the middle.
				part(model, "Gable", Vector3.new(across * 0.42, 1.6, 0.9), front * CFrame.new(0, tall + 2.1, 0.4), coat, look.material)
				part(model, "GableCap", Vector3.new(across * 0.42 + 0.6, 0.3, 1.4), front * CFrame.new(0, tall + 3, 0.4), STONE, M.Slate)
			else
				part(model, "Chimney", Vector3.new(2.2, 5, 1.8), at * CFrame.new(-across * 0.32, tall + 3, back * 0.3), coat:Lerp(TAR, 0.35), M.Brick)
			end
			roofUnit(model, at * CFrame.new(across * 0.2, tall + 1.5, back * 0.15))
		end

		-- THE FRONT
		local count = math.floor(across / 7)
		local function spot(index: number, count: number): number
			return (index - (count + 1) / 2) * 6.4
		end
		local doorAt = spot((count + 1) // 2, count)
		if isShop then
			shopFront(model, front, across, trim, doorAt, random)
		elseif isHall then
			local door = if across > 28 then across * 0.36 else across * 0.3
			shutter(model, front, -across * 0.24, coat:Lerp(RUST, 0.25), index % 2 == 0)
			if across > 34 then
				shutter(model, front, across * 0.06, coat:Lerp(RUST, 0.1), false)
			end
			painted(fixed(model, "Door", front, door, 3.6, 3.4, 7.2, 0.2, DARK))
			window(model, front, door - 4.4, 6, 2.6, 2.4, trim, random:NextNumber() * 0.9, false)
		else
			-- Brick or concrete piers from the ground to the cornice, so the windows lie back.
			for pier = 0, count do
				local x = if pier == 0 then -across / 2 + 0.7 elseif pier == count then across / 2 - 0.7 else spot(pier + 0.5, count)
				if isMill or pier == 0 or pier == count or house.look == "Hotel" then
					fixed(model, "Pier", front, x, tall / 2 - 0.6, 1.4, tall - 1.4, 0.42, coat:Lerp(TAR, 0.08), look.material)
				end
			end
			for floor = 1, floors do
				for index = 1, count do
					local x = spot(index, count)
					if floor > 1 or math.abs(x - doorAt) > 1 then
						window(model, front, x, (floor - 1) * 9 + 5.6, 3.2, if isMill then 5 else 4, trim, random:NextNumber(), false)
					end
				end
			end
			-- Two steps, a dark doorway and a slab over it.
			fixed(model, "Step", front, doorAt, 0.35, 5.4, 0.7, 1.4, STONE, M.Concrete)
			if fitted("HouseDoor", model, front * CFrame.new(doorAt, 0, 0), Vector3.one) then
				tint(model:FindFirstChild("HouseDoorProp") :: Model, "Body", trim)
			else
				fixed(model, "DoorFrame", front, doorAt, 4.1, 4.4, 8, 0.24, trim, M.Wood)
				fixed(model, "Door", front, doorAt, 3.7, 3.4, 6.4, 0.3, DARK, M.Wood)
				fixed(model, "DoorGlass", front, doorAt, 7.5, 3.4, 0.8, 0.3, PANES[1], M.Glass)
			end
			fixed(model, "DoorSlab", front, doorAt, 8.4, 5.6, 0.4, 1.8, STONE, M.Concrete)
		end
		if not isHall then
			for floor = 1, floors do
				-- Shops have none on the ground, where the glass is.
				if floor > 1 or not isShop then
					local sill = (floor - 1) * 9 + (if isMill then 2.95 else 3.4)
					course("Sill", sill, 0.35, 0.3, STONE, M.Concrete)
				end
				if floor > 1 then
					course("Band", (floor - 1) * 9 - 0.2, 0.7, 0.2, coat:Lerp(STONE, 0.6), M.Concrete)
				end
			end
		end

		-- THE OTHER WALLS. Few windows on the ends: other houses stood there once.
		for side = 2, 4 do
			local face, long = wall(side), faces[side][3]
			local many = math.floor(long / 7)
			for floor = 1, floors do
				for index = 1, many do
					local kind = random:NextNumber()
					local isLeftOut = (side > 2 and (index + floor + side) % 2 == 0) or (isHall and index % 2 == 0)
					if not isLeftOut then
						window(model, face, spot(index, many), (floor - 1) * 9 + (if isHall then tall - 4 else 5.6), if isHall then 4.4 else 3, if isHall then 2 else 4, trim, kind, true)
					end
				end
			end
		end
		-- Rain water comes down at one corner, and has left its mark.
		local gutter = front * CFrame.new(across / 2 - 0.45, 0, 0)
		fixed(model, "DrainPipe", gutter, 0, tall / 2, 0.45, tall - 0.6, 0.7, TAR:Lerp(STEEL, 0.3), M.Metal)
	end

	if isShop and index % 5 ~= 0 then
		local cloth = if random:NextNumber() < 0.5 then Color3.fromRGB(88, 54, 44) else Color3.fromRGB(56, 66, 56)
		local awning = front * CFrame.new(0, 7.8, -1.9) * CFrame.Angles(math.rad(-20), 0, 0)
		part(model, "Awning", Vector3.new(across - 3, 0.15, 4), awning, cloth, M.Fabric)
		part(model, "Awning", Vector3.new(across - 3, 0.9, 0.12), awning * CFrame.new(0, -0.35, -2) * CFrame.Angles(math.rad(20), 0, 0), cloth:Lerp(TAR, 0.25), M.Fabric)
	elseif house.look == "Flats" or house.look == "Hotel" then
		-- The fire escape, on the end wall.
		for floor = 1, floors - 1 do
			local side = at * CFrame.new(across / 2 + 1.4, floor * 9 + 1.4, 0)
			local long = back * 0.6
			part(model, "Landing", Vector3.new(2.8, 0.2, long), side, DARK, M.DiamondPlate)
			for _, high in { 1.5, 3 } do
				part(model, "LandingRail", Vector3.new(0.14, 0.14, long), side * CFrame.new(1.3, high, 0), RUST, M.Metal)
			end
			for _, z in { -0.5, 0.5 } do
				part(model, "LandingRail", Vector3.new(0.14, 3, 0.14), side * CFrame.new(1.3, 1.5, long * z), RUST, M.Metal)
			end
			local stair = side * CFrame.new(-0.2, -4.4, 0) * CFrame.Angles(math.rad(50), 0, 0)
			part(model, "LandingStair", Vector3.new(1.6, 0.2, 11), stair, DARK, M.DiamondPlate)
			part(model, "LandingRail", Vector3.new(0.14, 0.14, 11), stair * CFrame.new(0.8, 2.4, 0), RUST, M.Metal)
		end
	end
	if name ~= "" or isShop then
		local isLit = name == "DINER" or name == "HOTEL HOLLIS"
		local long = if isShop then across - 2 else math.min(across * 0.7, 16)
		local y = if isHall then tall - 1.7 else 9.2
		local board = fixed(model, "ShopSign", front * CFrame.new(0, 0, -out), 0, y, long, 2.2, 0.6, if isShop then FASCIAS[index % #FASCIAS + 1] else DARK, if isShop then M.Wood else M.Metal)
		if name ~= "" then
			words(board, Enum.NormalId.Front, name, if isLit then AMBER else Color3.fromRGB(150, 146, 134), isLit)
		end
		if isShop then
			fixed(model, "ShopHead", front * CFrame.new(0, 0, -out), 0, y + 1.2, across - 1.6, 0.3, 0.9, trim, M.Wood)
		end
	end
	if house.look == "Hotel" then
		-- The tall sign that hangs out over the street, dark now.
		local blade = part(model, "BladeSign", Vector3.new(0.5, 13, 2.8), front * CFrame.new(-across / 2 + 1, tall - 10, -2), FASCIAS[2], M.Metal)
		for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
			words(blade, face, "H\nO\nT\nE\nL", Color3.fromRGB(150, 140, 120), false)
		end
	end
end

-- At the kerb, `degrees` from facing north: one that can be driven (TownCars.luau). Without
-- its model, one that was left there years ago. What you bump into is two
-- blocks; the car round them is a saloon, a pickup or a van.
local COATS = { Color3.fromRGB(88, 94, 98), Color3.fromRGB(84, 44, 38), Color3.fromRGB(118, 116, 108), Color3.fromRGB(46, 56, 66), Color3.fromRGB(92, 84, 64) }
local CAR_MODELS = { "ParkedSedan", "ParkedPickup", "ParkedVan" }
-- Where the cabin begins and ends, how high its roof is, and the slope of its screens.
local SHAPES = {
	{ from = -1.7, to = 3.3, roof = 4.75, screen = 2, rear = 1.7, tail = 0.16 },
	{ from = -1.9, to = 1, roof = 5, screen = 1.6, rear = 0.3, tail = 0 },
	{ from = -3.6, to = 6.1, roof = 6.3, screen = 1.7, rear = 0.2, tail = 0 },
}
local function leftCar(parent: Instance, x: number, z: number, degrees: number, index: number)
	local at = CFrame.new(x, TOP, z) * CFrame.Angles(0, math.rad(-degrees), 0)
	local coat = COATS[(index - 1) % #COATS + 1]
	if TownCars.add(parent, at, index) then
		return
	end
	local kind = ({ 1, 1, 2, 3, 1 })[(index - 1) % 5 + 1]
	unseen(part(parent, "CarBody", Vector3.new(6, 2.1, 13), at * CFrame.new(0, 1.9, 0), coat, M.Metal))
	unseen(part(parent, "CarCabin", Vector3.new(5.2, 1.7, 6.6), at * CFrame.new(0, 3.7, 0.7), GLASS, M.Glass))
	-- On two flat tyres it leans to one side.
	local rest = at * CFrame.Angles(0, 0, math.rad(if index % 2 == 0 then 1.4 else -1.1))
	local prop = Props.place(CAR_MODELS[kind], parent, rest)
	if prop then
		-- The baked coat is a pale grey, a little darker than white.
		local body = Props.layer(prop, "Body")
		if body and body:FindFirstChildOfClass("SurfaceAppearance") then
			Props.paint(body, Color3.new(math.min(1, coat.R * 1.3), math.min(1, coat.G * 1.3), math.min(1, coat.B * 1.3)))
		else
			tint(prop, "Body", coat)
		end
		return
	end
	local shape = SHAPES[kind]
	local function piece(name: string, x: number, y: number, z: number, wide: number, tall: number, long: number, color: Color3, material: Enum.Material?): Part
		return part(parent, name, Vector3.new(wide, tall, long), rest * CFrame.new(x, y, z), color, material)
	end
	local belt, middle = 2.95, (shape.from + shape.to) / 2
	painted(piece("CarSide", 0, 2.1, 0, 5.9, belt - 1.25, 12.6, coat)).CastShadow = true
	piece("CarSill", 0, 1.15, 0, 5.5, 0.6, 12.9, TAR, M.Metal)
	-- The bonnet falls towards the front, the boot a little to the back.
	local hood = shape.from - shape.screen + 6.3
	wedge(parent, "CarHood", Vector3.new(5.7, 0.35, hood), rest * CFrame.new(0, belt + 0.17, -6.3 + hood / 2), coat).MaterialVariant = "ArmorPaint"
	if kind == 1 then
		wedge(parent, "CarHood", Vector3.new(5.7, 0.2, 6.2 - shape.to), rest * CFrame.new(0, belt + 0.1, (6.2 + shape.to) / 2) * CFrame.Angles(0, math.pi, 0), coat).MaterialVariant = "ArmorPaint"
	elseif kind == 2 then
		-- The bed, empty but for leaves, between its two sides.
		piece("CarBed", 0, belt - 0.02, (shape.to + 6.2) / 2 + 0.2, 4.7, 0.1, 6 - shape.to - 0.4, TAR, M.Ground)
		for side = -1, 1, 2 do
			painted(piece("CarBedSide", side * 2.65, belt + 0.3, (shape.to + 6.3) / 2, 0.6, 0.6, 6.3 - shape.to, coat))
		end
	end
	local high = shape.roof - belt
	wedge(parent, "CarScreen", Vector3.new(4.9, high, shape.screen), rest * CFrame.new(0, belt + high / 2, shape.from - shape.screen / 2), PANES[1], M.Glass)
	wedge(parent, "CarScreen", Vector3.new(4.9, high, shape.rear), rest * CFrame.new(0, belt + high / 2, shape.to + shape.rear / 2) * CFrame.Angles(0, math.pi, 0), PANES[1], M.Glass)
	if kind == 3 then
		painted(piece("CarBox", 0, belt + high / 2, (shape.from + 1.9 + shape.to) / 2, 5.5, high, shape.to - shape.from - 1.9, coat))
		piece("CarGlass", 0, belt + high / 2, shape.from + 0.95, 5.2, high * 0.9, 1.9, PANES[1], M.Glass)
	else
		piece("CarGlass", 0, belt + high / 2, middle, 5, high, shape.to - shape.from, PANES[1], M.Glass)
		piece("CarPost", 0, belt + high / 2, middle + 0.2, 5.1, high, 0.4, coat, M.Metal)
	end
	painted(piece("CarRoof", 0, shape.roof + 0.05, middle, if kind == 3 then 5.5 else 5, 0.2, shape.to - shape.from + 0.3, coat))
	for index, dz in { -4, 4 } do
		piece("CarArch", 0, 1.25, dz, 5.93, 2.6, 2.6, Color3.fromRGB(12, 13, 15)).Shape = Enum.PartType.Cylinder
		-- The hub sits low in a tyre with no air in it.
		piece("CarWheel", 0, 1, dz, 5.96, 2.1 - index * 0.1, 2.1 - index * 0.1, Color3.fromRGB(26, 27, 29)).Shape = Enum.PartType.Cylinder
		piece("CarHub", 0, 1, dz, 6, 1.1, 1.1, STEEL, M.Metal).Shape = Enum.PartType.Cylinder
	end
	piece("CarBumper", 0, 1.55, 0, 5.8, 0.55, 13.2, Color3.fromRGB(48, 50, 52), M.Metal)
	piece("CarGrille", 0, 2.35, -6.33, 5.4, 0.5, 0.1, Color3.fromRGB(86, 90, 92), M.Glass)
	piece("CarGrille", 0, 2.35, -6.36, 2.9, 0.55, 0.1, TAR, M.Metal)
	piece("CarTail", 0, 2.35, 6.33, 5.5, 0.45, 0.1, Color3.fromRGB(62, 20, 18), M.Glass)
end

local function buildTown(country: Instance)
	local town = folder(country, "Hollis")
	local random = Random.new(12)
	for index, house in MapPlan.HOUSES do
		buildHouse(town, house, index, random)
	end
	-- Pavements either side of the main street.
	for _, info in { { -334, -276, 55, 63.4 }, { -334, -276, 82.6, 92 }, { -248, -94, 55, 63.4 }, { -248, -164, 82.6, 92 } } do
		local x, long = (info[1] + info[2]) / 2, info[2] - info[1]
		box(town, "Pavement", x, -0.12, (info[3] + info[4]) / 2, long, 0.18, info[4] - info[3], CONCRETE, M.Pavement)
		-- The kerb. Low, because nothing stops a car at it.
		box(town, "Kerb", x, -0.1, if info[3] < 73 then info[4] - 0.3 else info[3] + 0.3, long, 0.42, 0.6, STONE, M.Concrete)
	end
	-- Where the street was dug up and closed again.
	for _, info in { { -118, 68, 9, 3.2 }, { -139, 78.4, 5, 4 }, { -171, 70, 14, 1.4 }, { -199, 76, 6, 5 }, { -236, 69, 11, 2.2 }, { -290, 77, 8, 3 }, { -316, 69.6, 5, 4.4 } } do
		box(town, "Road", info[1], -0.045, info[2], info[3], 0.1, info[4], Color3.fromRGB(56, 58, 62), M.Asphalt)
	end
	for index, info in { { -128, 58.6, 90 }, { -166, 58.2, 90 }, { -206, 58.6, 270 }, { -288, 58.4, 90 }, { -212, 88, 270 }, { -310, 87.8, 270 }, { -276.6, 120, 0 }, { -246.6, 168, 180 }, { -146, 8, 70 }, { -250, 4, 105 } } do
		leftCar(town, info[1], info[2], info[3], index)
	end
	-- Poles with sagging wires down the street, and over the crossing the one lamp that
	-- still blinks.
	local poles: { Vector3 } = {}
	for index, x in { -100, -130, -178, -222, -282, -326 } do
		stood("LinePole", town, CFrame.new(x, TOP, 93.5), {
			solid(drum(town, "Pole", x, 0, 93.5, 0.9, 25, TRUNK, M.Wood)),
			box(town, "PoleArm", x, 22.5, 93.5, 0.6, 0.6, 7, TRUNK, M.Wood),
		})
		poles[index] = Vector3.new(x, 23.2, 93.5)
		if index > 1 then
			local before = poles[index - 1]
			for side = -1, 1, 2 do
				-- Hanging in a curve, three pieces of it.
				local last = before + Vector3.new(0, 0, side * 3)
				for piece = 1, 3 do
					local at = piece / 3
					local spot = before:Lerp(poles[index], at) + Vector3.new(0, -9 * at * (1 - at), side * 3)
					rod(town, "Wire", last, spot, 0.12, TAR)
					last = spot
				end
			end
		end
		if index % 3 == 2 then
			stood("PoleDrum", town, CFrame.new(x + 1.1, TOP + 17.5, 93.5), { drum(town, "PoleDrum", x + 1.1, 17.5, 93.5, 1.5, 3, STEEL, M.Metal) })
		end
	end
	rod(town, "Wire", Vector3.new(-276, 20, 93.5), Vector3.new(-248, 20, 54), 0.2, DARK)
	solid(drum(town, "Pole", -248, 0, 54, 0.7, 21, STEEL, M.Metal))
	local signal = box(town, "Signal", -262, 15.4, 73.7, 1.6, 4.2, 1.6, DARK, M.Metal)
	signal.CFrame *= CFrame.Angles(0, math.rad(35), 0)
	local lens = glow(part(town, "SignalLamp", Vector3.new(1, 1, 1.8), signal.CFrame, AMBER), AMBER, 28, 1.4)
	task.spawn(function()
		while lens.Parent do
			task.wait(0.9)
			local isOn = lens.Material ~= M.Neon
			lens.Material = if isOn then M.Neon else M.SmoothPlastic
			for _, light in lens:GetChildren() do
				(light :: any).Enabled = isOn
			end
		end
	end)
	-- The water tower, which can be seen from the garage.
	local tower = MapPlan.WATER_TOWER
	local legs: { BasePart } = {}
	for _, dx in { -1, 1 } do
		for _, dz in { -1, 1 } do
			local foot = Vector3.new(tower.x + dx * 8, TOP, tower.z + dz * 8)
			table.insert(legs, solid(rod(town, "TowerLeg", foot, Vector3.new(tower.x + dx * 6, TOP + tower.tall - 14, tower.z + dz * 6), 1.2, STEEL)))
		end
	end
	local isModel = stood("WaterTower", town, CFrame.new(tower.x, TOP, tower.z), legs, Vector3.new(tower.wide / 22, tower.tall / 40, tower.wide / 22))
	for _, high in if isModel then {} else { 9, 18 } do
		local reach = 8 - high / (tower.tall - 14) * 2
		for side = -1, 1, 2 do
			rod(town, "TowerBrace", Vector3.new(tower.x - reach, high, tower.z + side * reach), Vector3.new(tower.x + reach, high, tower.z + side * reach), 0.5, STEEL)
			rod(town, "TowerBrace", Vector3.new(tower.x + side * reach, high, tower.z - reach), Vector3.new(tower.x + side * reach, high, tower.z + reach), 0.5, STEEL)
		end
	end
	if not isModel then
		drum(town, "TowerPipe", tower.x, 0, tower.z, 2, tower.tall - 14, STEEL, M.Metal)
		drum(town, "TowerDeck", tower.x, tower.tall - 14.6, tower.z, tower.wide + 3, 0.6, DARK, M.Metal)
		painted(drum(town, "TowerTank", tower.x, tower.tall - 14, tower.z, tower.wide, 14, TANK))
		drum(town, "TowerCap", tower.x, tower.tall, tower.z, tower.wide * 0.7, 2, RUST, M.Metal)
	end
	glow(box(town, "TowerLight", tower.x, tower.tall + 2, tower.z, 1, 1, 1, RED), RED, 24, 1.5)
	for _, face in { 1, -1 } do
		local name = part(town, "TowerName", Vector3.new(15, 5, 0.3), CFrame.new(tower.x, TOP + tower.tall - 7, tower.z + face * (tower.wide / 2 + 0.2)) * CFrame.Angles(0, if face > 0 then math.pi else 0, 0), PALE)
		-- Only the letters show, as if painted on the tank.
		name.Transparency = 1
		words(name, Enum.NormalId.Front, "HOLLIS", Color3.fromRGB(70, 60, 54), false)
	end
end

-- BRIDGES AND THE TUNNEL ---------------------------------------------------------------------

-- The mill bridge, and the one of the highway in the south.
local function buildTrussBridge(country: Instance, name: string, lane: MapPlan.Rect)
	local bridge = folder(country, name)
	local x0, x1, z0, z1 = lane.x0 - 3, lane.x1 + 3, lane.z0, lane.z1
	local z = (z0 + z1) / 2
	solid(box(bridge, "Deck", (x0 + x1) / 2, -1.5, z, x1 - x0, 1.5, z1 - z0, ROAD, M.Concrete))
	for _, x in { x0 + 16, x1 - 16 } do
		local pier = solid(box(bridge, "Pier", x, BED, z, 4, -1.5 - BED, 14, CONCRETE, M.Concrete))
		stood("BridgePier", bridge, CFrame.new(x, TOP, z), { pier })
	end
	-- Two steel trusses with a roof of beams: a drone that hangs on goes no higher.
	local bays, high = 6, 15
	local long = (x1 - x0) / bays
	local isModel = Props.has("TrussBay")
	for _, side in { z0 - 0.6, z1 + 0.6 } do
		local blocks: { BasePart } = { solid(box(bridge, "Parapet", (x0 + x1) / 2, -1.5, side, x1 - x0, 5, 1, RUST, M.Metal)) }
		if not isModel then
			rod(bridge, "Chord", Vector3.new(x0, high, side), Vector3.new(x1, high, side), 1.2, RUST, M.Metal)
		end
		for bay = 0, bays do
			local x = x0 + bay * long
			table.insert(blocks, solid(rod(bridge, "Post", Vector3.new(x, 0, side), Vector3.new(x, high, side), 1, RUST, M.Metal)))
			if bay < bays then
				-- The braces lean to the middle of the bridge, so the other half stands turned round.
				local isUp = bay < bays / 2
				if isModel then
					local at = CFrame.new(if isUp then x else x + long, TOP, side) * CFrame.Angles(0, if isUp then 0 else math.pi, 0)
					Props.stretch(Props.place("TrussBay", bridge, at), at, Vector3.new(long / 11, 1, 1))
				else
					rod(bridge, "Brace", Vector3.new(x, if isUp then 0 else high, side), Vector3.new(x + long, if isUp then high else 0, side), 0.7, RUST, M.Metal)
				end
			end
		end
		if isModel then
			Props.hide(blocks)
		end
	end
	for bay = 0, bays do
		local x = x0 + bay * long
		if isModel then
			if bay < bays then
				local at = CFrame.new(x, TOP, z)
				Props.stretch(Props.place("TrussRoof", bridge, at), at, Vector3.new(long / 11, 1, 1))
			end
			if bay == 0 or bay == bays then
				Props.place("TrussPortal", bridge, CFrame.new(x, TOP, z) * CFrame.Angles(0, math.rad(if bay == 0 then 90 else -90), 0))
			end
			continue
		end
		rod(bridge, "RoofBeam", Vector3.new(x, high, z0 - 0.6), Vector3.new(x, high, z1 + 0.6), 0.9, RUST, M.Metal)
		if bay < bays then
			rod(bridge, "RoofBrace", Vector3.new(x, high, z0 - 0.6), Vector3.new(x + long, high, z1 + 0.6), 0.5, RUST, M.Metal)
		end
	end
	glow(box(bridge, "BridgeLamp", (x0 + x1) / 2, high - 1.4, z, 5, 0.4, 0.8, WARM), WARM, 36, 1.2)
end

local function buildDamRoad(country: Instance)
	local dam = folder(country, "DamRoad")
	local lane = MapPlan.BRIDGES[2].lane
	local z0, z1 = lane.z0 - 3, lane.z1 + 3
	local x, z = (lane.x0 + lane.x1) / 2, (z0 + z1) / 2
	solid(box(dam, "Deck", x, -1.5, z, lane.x1 - lane.x0, 1.5, z1 - z0, ROAD, M.Concrete))
	-- The dam itself, with its gates, going down into the water.
	solid(box(dam, "DamWall", x, BED, z, 10, -1.5 - BED, z1 - z0, CONCRETE, M.Concrete))
	for _, side in { lane.x0 - 0.7, lane.x1 + 0.7 } do
		local parapet = solid(box(dam, "Parapet", side, -1.5, z, 1.4, 4.7, z1 - z0, CONCRETE, M.Concrete))
		-- A bay each: a pier, half a sluice gate to either side of it, and the parapet over them.
		local isModel = Props.has("DamBay")
		if isModel then
			Props.hide({ parapet })
		end
		for index = 0, 4 do
			local at = z0 + 8 + index * (z1 - z0 - 16) / 4
			if isModel then
				Props.place("DamBay", dam, CFrame.new(side, TOP, at) * CFrame.Angles(0, if side < x then math.pi else 0, 0))
			else
				box(dam, "Pillar", side, -10, at, 2.4, 14, 3, STEEL, M.Concrete)
			end
			if index % 2 == 0 then
				glow(box(dam, "DamLamp", side, 4, at, 1, 0.6, 1, AMBER), AMBER, if side < x then 26 else nil, 1)
			end
		end
	end
end

local function buildTunnel(country: Instance)
	local tunnel = folder(country, "Tunnel")
	local lane, tall = MapPlan.TUNNEL.lane, MapPlan.TUNNEL.tall
	local x, z = (lane.x0 + lane.x1) / 2, (lane.z0 + lane.z1) / 2
	local long, wide = lane.x1 - lane.x0, lane.z1 - lane.z0
	for _, side in { lane.z0 - 1, lane.z1 + 1 } do
		solid(box(tunnel, "TunnelWall", x, -0.5, side, long, tall + 0.5, 2, CONCRETE, M.Concrete))
		if Props.has("TunnelBay") then
			continue
		end
		box(tunnel, "TunnelRail", x, 2.4, if side < z then lane.z0 + 0.2 else lane.z1 - 0.2, long, 0.8, 0.4, LINE, M.Metal)
	end
	solid(box(tunnel, "TunnelRoof", x, tall, z, long, 2.4, wide + 4, CONCRETE, M.Concrete))
	-- The lining: tiles, ribs, cables and a rail, a hair inside the concrete.
	local bays = 5
	for bay = 1, bays do
		local at = CFrame.new(lane.x0 + (bay - 0.5) * long / bays, TOP, z)
		Props.stretch(Props.place("TunnelBay", tunnel, at), at, Vector3.new(long / bays / 11.6, 1, 1))
	end
	-- The mouths: wide enough to hide where the hill has been cut.
	for _, info in { { lane.x0, -1 }, { lane.x1, 1 } } do
		local face = info[1] + info[2] * 1
		local blocks: { BasePart } = { solid(box(tunnel, "Mouth", face, tall, z, 3, 8, wide, CONCRETE, M.Concrete)) }
		for side = -1, 1, 2 do
			table.insert(blocks, solid(box(tunnel, "Mouth", face, -0.5, z + side * (wide / 2 + 8), 3, 25.5, 16, CONCRETE, M.Concrete)))
		end
		stood("TunnelMouth", tunnel, CFrame.new(face, TOP, z) * CFrame.Angles(0, math.rad(if info[2] < 0 then 90 else -90), 0), blocks)
		local board = part(tunnel, "MouthSign", Vector3.new(14, 3, 0.4), CFrame.new(face + info[2] * 1.7, TOP + tall + 4, z) * CFrame.Angles(0, math.rad(if info[2] < 0 then 90 else -90), 0), DARK)
		words(board, Enum.NormalId.Front, "RIDGE TUNNEL", PALE, false)
	end
	-- Every other lamp has gone.
	for index = 0, 5 do
		local lamp = box(tunnel, "TunnelLamp", lane.x0 + 6 + index * (long - 12) / 5, tall - 0.5, z, 5, 0.4, 1, DARK)
		if index % 2 == 0 then
			glow(lamp, AMBER, 30, 1.3)
		end
	end
end

-- THE DEPOT ---------------------------------------------------------------------------------------

-- Concrete under a place, in plates with dark seams, so it reads as one from afar.
local function hardstand(parent: Instance, x0: number, x1: number, z0: number, z1: number)
	box(parent, "Hardstand", (x0 + x1) / 2, -0.095, (z0 + z1) / 2, x1 - x0, 0.1, z1 - z0, CONCRETE, M.Concrete)
	for x = x0 + 18, x1 - 6, 18 do
		box(parent, "Seam", x, -0.088, (z0 + z1) / 2, 0.35, 0.1, z1 - z0, DARK, M.Concrete)
	end
	for z = z0 + 18, z1 - 6, 18 do
		box(parent, "Seam", (x0 + x1) / 2, -0.088, z, x1 - x0, 0.1, 0.35, DARK, M.Concrete)
	end
end

local function buildDepot(country: Instance)
	local depot = folder(country, "Depot")
	hardstand(depot, -516, -404, -56, 63)
	for index, tank in MapPlan.TANKS do
		local shell = shaded(drum(depot, "Tank", tank.x, 0, tank.z, tank.wide, tank.tall, TANK, M.Metal))
		shell.MaterialVariant = "ArmorPaint"
		-- Its stair and its name look at the road, each from another side.
		local at = CFrame.new(tank.x, TOP, tank.z) * CFrame.Angles(0, math.rad(({ 10, -25, 20, 95 })[index] or 0), 0)
		if stood("OilTank", depot, at, { shell }, Vector3.new(tank.wide / 26, tank.tall / 14, tank.wide / 26)) then
			continue
		end
		drum(depot, "TankRim", tank.x, tank.tall - 0.6, tank.z, tank.wide + 0.8, 0.8, STEEL, M.Metal)
		-- Rust has come up from the ground.
		drum(depot, "TankBand", tank.x, 0, tank.z, tank.wide + 0.3, 1.4 + index % 3 * 0.6, RUST, M.Metal)
		drum(depot, "TankCap", tank.x, tank.tall, tank.z, tank.wide * 0.5, 1.4, TANK:Lerp(RUST, 0.4), M.Metal)
	end
	local lines = MapPlan.TANKS
	for index = 1, 2 do
		local a, b = lines[index], lines[index + 1]
		local from, to = Vector3.new(a.x, TOP, a.z), Vector3.new(b.x, TOP, b.z)
		if not stood("PipeRun", depot, CFrame.lookAt((from + to) / 2, to), {}, Vector3.new(1, 1, (to - from).Magnitude / 34)) then
			rod(depot, "Pipe", Vector3.new(a.x, 1.4, a.z), Vector3.new(b.x, 1.4, b.z), 1.2, RUST, M.Metal)
		end
	end

	-- The track, and the train that never left. You can walk through the gaps and
	-- along the roofs.
	local train = MapPlan.TRAIN
	local z0, z1 = -58, 206
	box(depot, "Ballast", train.x, -0.08, (z0 + z1) / 2, 12, 0.16, z1 - z0, Color3.fromRGB(88, 86, 84), M.Pebble)
	for side = -1, 1, 2 do
		box(depot, "Rail", train.x + side * 2.6, 0.05, (z0 + z1) / 2, 0.4, 0.5, z1 - z0, STEEL, M.Metal)
	end
	local coats = { RUST, OLIVE, STEEL }
	for index, from in train.starts do
		local z = from + train.long / 2
		local coat = coats[index % 3 + 1]
		local wagon = shaded(box(depot, "Wagon", train.x, 2.2, z, train.wide, train.tall - 2.2, train.long, coat))
		if not stood(if index % 2 == 0 then "WagonGreen" else "WagonRed", depot, CFrame.new(train.x, TOP, z), { wagon }) then
			painted(wagon)
			box(depot, "Bogie", train.x, 0.4, from + 5, 6.5, 2, 6, DARK, M.Metal)
			box(depot, "Bogie", train.x, 0.4, from + train.long - 5, 6.5, 2, 6, DARK, M.Metal)
			box(depot, "WagonRoof", train.x, train.tall - 0.1, z, train.wide + 0.4, 0.3, train.long + 0.4, DARK, M.Metal)
			for rib = 0, 4 do
				box(depot, "WagonRib", train.x, 2.2, from + 1 + rib * (train.long - 2) / 4, train.wide + 0.5, train.tall - 2.4, 0.35, coat:Lerp(TAR, 0.35), M.Metal)
			end
		end
		local door = box(depot, "WagonDoor", train.x, 2.6, z, train.wide + 0.3, train.tall - 3.4, 9, coat:Lerp(TAR, 0.5), M.Metal)
		for side = -1, 1, 2 do
			local face = if side < 0 then Enum.NormalId.Left else Enum.NormalId.Right
			local at = Vector3.new(train.x + side * (train.wide / 2 + 0.1), TOP + 2.6, z)
			local skin = Facade.put(if index % 2 == 0 then "WagonDoorGreen" else "WagonDoorRed", depot, CFrame.lookAlong(at, Vector3.new(side, 0, 0)), Vector3.new(1, (train.tall - 3.4) / 7.6, 1))
			if skin then
				skin.Name = "WagonSkin"
				door.Transparency = 1
				continue
			end
			words(door, face, `HOLLIS RAIL\n{4410 + index * 7}`, Color3.fromRGB(140, 136, 122), false)
		end
	end
	-- Up from the road behind it, onto the wagon that looks down on the machine.
	ladder(depot, train.x - train.wide / 2 - 1, train.starts[3] + 4, train.tall + 1)
	ladder(depot, train.x + train.wide / 2 + 1, train.starts[2] + train.long - 4, train.tall + 1)
	-- Something to crouch behind up there.
	for _, z in { train.starts[2] + 8, train.starts[2] + 25, train.starts[3] + 11, train.starts[3] + 27 } do
		local crate = solid(box(depot, "RoofCrate", train.x + 1.5, train.tall, z, 4.5, 3, 2.4, OLIVE, M.Metal))
		stood("WoodCrate", depot, CFrame.new(train.x + 1.5, TOP + train.tall, z), { crate })
	end
	-- The level crossing: planks, and two lamps that no longer blink.
	local planks = box(depot, "Planks", train.x, 0.06, 73, 9, 0.3, 24, TRUNK, M.WoodPlanks)
	stood("CrossingPlanks", depot, CFrame.new(train.x, TOP + 0.21, 73), { planks })
	for side = -1, 1, 2 do
		local x, z = train.x - side * 9, 73 + side * 13.5
		local signal: { BasePart } = { solid(box(depot, "CrossingPost", x, 0, z, 0.6, 9, 0.6, PALE, M.Metal)) }
		for _, turn in { 40, -40 } do
			table.insert(signal, part(depot, "CrossingBoard", Vector3.new(0.3, 0.8, 5), CFrame.new(x + side * 0.4, 8, z) * CFrame.Angles(math.rad(turn), 0, 0), PALE))
		end
		stood("CrossingSignal", depot, CFrame.lookAlong(Vector3.new(x, TOP, z), Vector3.new(side, 0, 0)), signal)
		glow(box(depot, "CrossingLamp", x + side * 0.4, 5, z, 0.4, 0.9, 0.9, RED), RED)
	end

	-- The crane over the track.
	local crane = MapPlan.CRANE
	local iron: { BasePart } = {}
	for _, x in { crane.x0, crane.x1 } do
		for side = -1, 1, 2 do
			table.insert(iron, solid(rod(depot, "CraneLeg", Vector3.new(x, TOP, crane.z + side * 6), Vector3.new(x, crane.tall, crane.z + side * 2), 1.4, CRANE, M.Metal)))
		end
	end
	if not stood("YardCrane", depot, CFrame.new((crane.x0 + crane.x1) / 2, TOP, crane.z), iron) then
		rod(depot, "CraneBeam", Vector3.new(crane.x0 - 5, crane.tall, crane.z), Vector3.new(crane.x1 + 5, crane.tall, crane.z), 2.6, CRANE, M.Metal)
		rod(depot, "CraneCable", Vector3.new(-516, crane.tall, crane.z), Vector3.new(-516, 18, crane.z), 0.3, DARK)
		box(depot, "CraneHook", -516, 16, crane.z, 5, 2, 5, DARK, M.Metal)
	end
	glow(box(depot, "CraneLight", crane.x1 + 4, crane.tall + 1.4, crane.z, 1, 1, 1, RED), RED, 26, 1.5)

	for _, info in { { -404, 108, 5, RUST }, { -414, 52, 90, STEEL }, { -500, 98, 80, OLIVE }, { -478, 100, 95, RUST }, { -446, 102, 88, STEEL } } :: { { any } } do
		local at = CFrame.new(info[1], TOP, info[2]) * CFrame.Angles(0, math.rad(info[3]), 0)
		local prop = Props.place("Container", depot, at)
		local body = Props.layer(prop, "Body")
		if body then
			body.Color = info[4]
		end
		local block = solid(part(depot, "Container", Vector3.new(9, 9, 22), at * CFrame.new(0, 4.5, 0), info[4], M.Metal))
		block.Transparency = if prop then 1 else 0
	end
	floodMast(depot, -448, -10, 180)
	floodMast(depot, -548, 30, 90)
end

-- THE STATION ----------------------------------------------------------------------------------------

local function buildStation(country: Instance)
	local station = folder(country, "Station")
	hardstand(station, -552, -424, 340, 436)
	for index, dish in MapPlan.DISHES do
		local size = dish.wide / 16
		local hinge = dish.tall - dish.wide * 0.32
		local foot = CFrame.new(dish.x, TOP, dish.z)
		local by = Vector3.new(size * 0.8, hinge / 13.4, size * 0.8)
		Props.stretch(Props.place("DishMount", station, foot), foot, by)
		-- All three listen to the same patch of sky.
		local at = CFrame.new(dish.x, TOP + hinge, dish.z) * CFrame.Angles(0, math.rad(-60), 0) * CFrame.Angles(math.rad(38), 0, 0)
		local head = Props.place("DishHead", station, at)
		Props.stretch(head, at, Vector3.one * size)
		if not head then
			part(station, "Dish", Vector3.new(2, dish.wide, dish.wide), at * CFrame.Angles(0, math.rad(90), 0), PALE, M.Metal).Shape = Enum.PartType.Cylinder
		end
		drum(station, "DishPad", dish.x, -0.05, dish.z, dish.wide * 0.7, 0.4, CONCRETE, M.Concrete)
		unseen(box(station, "DishFoot", dish.x, 0, dish.z, size * 5.4, hinge, size * 5.4, STEEL))
		glow(box(station, "DishLight", dish.x + 6, hinge * 0.6, dish.z + 6, 1, 1, 1, RED), RED, if index == 2 then 30 else nil, 1.5)
	end
	local house = MapPlan.STATION_HOUSE
	local at = CFrame.new(house.x, TOP, house.z)
	local block = shaded(part(station, "House", Vector3.new(house.wide, house.tall, house.deep), at * CFrame.new(0, house.tall / 2, 0), CONCRETE, M.Concrete))
	-- Not on the west wall: the ladder is there.
	local out = Facade.box(station, block, "Stone", { [0] = "Blind", [180] = "Window", [270] = "Window" })
	for _, info in { { 0, house.deep / 2, house.wide, 0.8 }, { 0, -house.deep / 2, house.wide, 0.8 }, { house.wide / 2, 0, 0.8, house.deep } } do
		solid(part(station, "HouseRim", Vector3.new(info[3], 2.8, info[4]), at * CFrame.new(info[1], house.tall + 1.4, info[2]), STEEL, M.Concrete))
	end
	for _, dz in { -6, 5 } do
		solid(part(station, "RoofUnit", Vector3.new(3, 3, 5), at * CFrame.new(-house.wide / 2 + 3, house.tall + 1.5, dz), STEEL, M.Metal))
	end
	local front = at * CFrame.new(0, 0, -house.deep / 2 - out)
	for index = -1, 1 do
		fixed(station, "HouseWindowFrame", front, index * 9, 8, 6.5, 3.5, 0.14, STEEL, M.Metal)
		local pane = fixed(station, "HousePane", front, index * 9, 8, 5.9, 2.9, 0.2, GLASS, M.Glass)
		if index == 0 then
			glow(pane, LEFT_ON)
		end
	end
	painted(fixed(station, "HouseDoor", front, -5, 3.8, 4, 7.6, 0.25, DARK))
	-- Up the west wall, on the side of the machine.
	ladder(station, house.x - house.wide / 2 - 1, house.z + 9, house.tall + 1)
	Props.place("AntennaMast", station, CFrame.new(house.x + 9, TOP + house.tall, house.z + 4), RED)

	local hut = CFrame.new(-550, TOP, 404) * CFrame.Angles(0, math.rad(-90), 0)
	if Props.place("RadioHut", station, hut, AMBER) then
		unseen(part(station, "Hut", Vector3.new(9, 9, 12), hut * CFrame.new(0, 4.5, 0), STEEL))
	end
	for _, info in { { -540, 362, 20 }, { -444, 372, 75 }, { -430, 356, -10 } } do
		local block = CFrame.new(info[1], TOP, info[2]) * CFrame.Angles(0, math.rad(info[3]), 0)
		Props.place("SupplyCrateLarge", station, block, AMBER)
		solid(part(station, "Crate", Vector3.new(4.2, 2.1, 2.5), block * CFrame.new(0, 1.05, 0), OLIVE)).Transparency = if Props.has("SupplyCrateLarge") then 1 else 0
	end
	floodMast(station, -524, 420, 0)
	floodMast(station, -430, 396, 90)
end

-- THE PLANT ------------------------------------------------------------------------------------------

-- As round and as narrow in the waist as the real ones, in slices.
local function coolingTower(parent: Instance, x: number, z: number, wide: number, tall: number)
	local slices = 15
	local isModel = Props.has("CoolTower")
	-- With the model only the foot of it, which is solid, is still made of slices.
	for index = 0, if isModel then 2 else slices - 1 do
		local up = (index + 0.5) / slices
		local waist = 0.62 + 0.38 * ((0.72 - up) / 0.72) ^ 2 + (if up > 0.72 then (up - 0.72) * 0.35 else 0)
		local p = drum(parent, "CoolingTower", x, tall * index / slices, z, wide * waist, tall / slices + 0.02, CONCRETE, M.Concrete)
		if index < 3 then
			shaded(p)
		end
		if isModel then
			Props.hide({ p })
		end
	end
	if not stood("CoolTower", parent, CFrame.new(x, TOP, z), {}, Vector3.new(wide / 40, tall / 62, wide / 40)) then
		drum(parent, "TowerMouth", x, tall, z, wide * 0.62, 0.2, Color3.fromRGB(20, 22, 26))
	end
	for index = 0, 2 do
		local turn = index / 3 * math.pi * 2 + 0.6
		glow(box(parent, "TowerLight", x + math.cos(turn) * wide * 0.35, tall - 1, z + math.sin(turn) * wide * 0.35, 1.2, 1.2, 1.2, RED), RED, if index == 0 then 40 else nil, 2)
	end
	local steam = part(parent, "Steam", Vector3.new(wide * 0.4, 1, wide * 0.4), CFrame.new(x, TOP + tall, z), PALE)
	steam.Transparency = 1
	local puff = Instance.new("ParticleEmitter")
	puff.Texture = "rbxasset://textures/particles/smoke_main.dds"
	puff.Rate = 3
	puff.Lifetime = NumberRange.new(9, 13)
	puff.Speed = NumberRange.new(5, 8)
	puff.SpreadAngle = Vector2.new(8, 8)
	puff.Acceleration = Vector3.new(1.4, 0, 0.6)
	puff.Size = NumberSequence.new(wide * 0.35, wide * 0.9)
	puff.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(0.3, 0.72), NumberSequenceKeypoint.new(1, 1) })
	puff.LightInfluence = 1
	puff.Color = ColorSequence.new(PALE)
	puff.Parent = steam
end

local function buildPlant(country: Instance)
	local plant = folder(country, "Switchyard")
	hardstand(plant, 440, 536, -46, 100)
	for _, tower in MapPlan.TOWERS do
		coolingTower(plant, tower.x, tower.z, tower.wide, tower.tall)
	end
	-- Transformers, half as big again as the one behind the base, each in its bay.
	for index, bay in MapPlan.YARDS do
		local at = CFrame.new(bay.x, TOP, bay.z) * CFrame.Angles(0, if index > 3 then math.rad(90) else 0, 0)
		Props.stretch(Props.place("PowerTransformer", plant, at), at, Vector3.one * 1.5)
		local block = solid(part(plant, "Transformer", Vector3.new(7.5, 9, 6), at * CFrame.new(0, 4.5, 0), STEEL, M.Metal))
		block.Transparency = if Props.has("PowerTransformer") then 1 else 0
		box(plant, "BayPad", bay.x, -0.05, bay.z, 11, 0.3, 11, CONCRETE, M.Concrete)
	end
	-- Steel portals with the lines between them, over everybody's heads.
	local xs = { 450, 473, 496, 526 }
	for index, x in xs do
		for _, z in { -46, 98 } do
			stood("SwitchMast", plant, CFrame.new(x, TOP, z), { solid(box(plant, "Portal", x, 0, z, 1.4, 24, 1.4, STEEL, M.Metal)) })
		end
		if index > 1 then
			for _, z in { -46, 98 } do
				local from = xs[index - 1]
				stood("SwitchBeam", plant, CFrame.new((from + x) / 2, 23.4, z), { rod(plant, "PortalBeam", Vector3.new(from, 23.4, z), Vector3.new(x, 23.4, z), 1.2, STEEL) }, Vector3.new((x - from) / 23, 1, 1))
				rod(plant, "Line", Vector3.new(xs[index - 1], 21.6, z), Vector3.new(x, 21.6, z), 0.25, DARK)
			end
		end
	end
	-- The walkway: up a ladder by the back road, and along to above the walls.
	local gantry = MapPlan.GANTRY
	local long, middle = gantry.x1 - gantry.x0, (gantry.x0 + gantry.x1) / 2
	local walk: { BasePart } = { shaded(box(plant, "Walkway", middle, gantry.tall - 0.5, gantry.z, long, 0.6, 5, DARK, M.DiamondPlate)) }
	for index = 0, 3 do
		table.insert(walk, solid(box(plant, "WalkLeg", gantry.x0 + 2 + index * (long - 4) / 3, 0, gantry.z + 1.9, 1, gantry.tall - 0.5, 1, STEEL, M.Metal)))
	end
	for _, side in { -2.4, 2.4 } do
		for _, high in { 1.6, 3.2 } do
			table.insert(walk, rod(plant, "WalkRail", Vector3.new(gantry.x0, gantry.tall + high, gantry.z + side), Vector3.new(gantry.x1, gantry.tall + high, gantry.z + side), 0.25, LINE))
		end
	end
	stood("PlantWalk", plant, CFrame.new(middle, TOP, gantry.z), walk, Vector3.new(long / 66, 1, 1))
	-- Steel plates on the rail, to duck behind.
	for _, x in { gantry.x0 + 10, gantry.x0 + 28, gantry.x0 + 46 } do
		solid(box(plant, "WalkPlate", x, gantry.tall, gantry.z - 2.4, 6, 3.4, 0.5, STEEL, M.DiamondPlate))
	end
	ladder(plant, gantry.ladder + 1, gantry.z, gantry.tall + 1)
	glow(box(plant, "WalkLamp", gantry.x0 + 1, gantry.tall + 3.6, gantry.z + 2.2, 1, 0.5, 1, AMBER), AMBER, 24, 1.2)

	for _, info in { { 403, 32, 0 }, { 404, 96, 90 }, { 372, 98, 90 }, { 580, 60, 0 } } do
		local at = CFrame.new(info[1], TOP, info[2]) * CFrame.Angles(0, math.rad(info[3]), 0)
		local prop = Props.place("Container", plant, at)
		local body = Props.layer(prop, "Body")
		if body then
			body.Color = STEEL
		end
		solid(part(plant, "Container", Vector3.new(9, 9, 22), at * CFrame.new(0, 4.5, 0), STEEL, M.Metal)).Transparency = if prop then 1 else 0
	end
	floodMast(plant, 508, -4, -90)
	floodMast(plant, 420, 10, 90)
end

-- THE SOLAR FIELD ------------------------------------------------------------------------------------------

local function buildSolar(country: Instance)
	local field = folder(country, "SolarField")
	for _, spot in MapPlan.panels() do
		local panel = solid(part(field, "SolarPanel", Vector3.new(16, 0.35, 9), CFrame.new(spot.x, TOP + 4.2, spot.z) * CFrame.Angles(math.rad(-28), 0, 0), PANEL, M.Glass))
		if not stood("SolarTable", field, CFrame.new(spot.x, TOP, spot.z), { panel }) then
			box(field, "SolarPost", spot.x, 0, spot.z + 0.6, 0.7, 3.6, 0.7, STEEL, M.Metal)
			box(field, "SolarRail", spot.x, 3.4, spot.z + 0.6, 18, 0.4, 0.4, STEEL, M.Metal)
		end
	end
end

-- THE WOODS --------------------------------------------------------------------------------------------------

-- One tier of boughs: a pyramid whose point is over one corner of its foot, stood up so
-- the point comes over the trunk. Its foot then hangs lower on one side, as boughs do.
-- `share` under 1 leaves the point a little off, for a crooked one.
local function boughs(parent: Instance, at: CFrame, wide: number, tall: number, share: number, color: Color3)
	local high = math.sqrt(math.max(tall ^ 2 - wide ^ 2 / 2, 1))
	local way = Vector3.new(wide / 2, high, -wide / 2)
	local turn = math.acos(high / way.Magnitude)
	local p = Instance.new("CornerWedgePart")
	p.Name = "Pine"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.new(wide, high, wide)
	p.CFrame = at * CFrame.fromAxisAngle(way:Cross(Vector3.yAxis).Unit, turn * share) * CFrame.new(0, high / 2, 0)
	p.Color = color
	p.Material = M.LeafyGrass
	p.Parent = parent
end

-- Tiers on a trunk, no two trees the same, and here and there one that
-- died and stands bare. With the models uploaded (docs/MAP.md) those stand here instead.
local function buildWoods(country: Instance)
	local woods = folder(country, "Woods")
	local random = Random.new(29)
	for index, tree in MapPlan.trees() do
		local foot = CFrame.new(tree.x, TOP + tree.foot - 0.5, tree.z) * CFrame.Angles(0, index * 2.4, 0)
		local pick, shade = random:NextNumber(), random:NextNumber()
		local isDead = pick < 0.11
		local trunk = solid(part(woods, "Trunk", Vector3.new(tree.tall * 0.42, 1.5, 1.5), foot * CFrame.new(0, tree.tall * 0.21, 0) * CFrame.Angles(0, 0, math.rad(90)), if isDead then DEAD else TRUNK, M.Wood))
		trunk.Shape = Enum.PartType.Cylinder
		local model = if isDead then "DeadTree" elseif pick < 0.45 then "PineB" else "PineTree"
		if Props.has(model) then
			trunk.Transparency = 1
			local girth = tree.tall / 26 * (0.86 + shade * 0.3)
			local prop = Props.place(model, woods, foot)
			Props.stretch(prop, foot, Vector3.new(girth, tree.tall / 26, girth))
			if not isDead then
				tint(prop, "Body", PINE:Lerp(Color3.fromRGB(46, 58, 42), shade))
			end
			-- A shadow each would cost too much. Those by a road have one.
			if MapPlan.toRoad(tree.x, tree.z) > 22 then
				for _, mesh in if prop then prop:GetChildren() else {} do
					(mesh :: BasePart).CastShadow = false
				end
			end
			continue
		end
		if isDead then
			-- The rest of the trunk, broken off at the top, and what is left of three boughs.
			local top = foot * CFrame.new(0, tree.tall * 0.4, 0) * CFrame.Angles(math.rad(shade * 8 - 4), 0, math.rad(90 + shade * 5))
			part(woods, "DeadTrunk", Vector3.new(tree.tall * 0.42, 0.8, 0.8), top * CFrame.new(tree.tall * 0.2, 0, 0), DEAD, M.Wood).Shape = Enum.PartType.Cylinder
			for bough = 1, 3 do
				local long = tree.tall * (0.24 - bough * 0.03)
				local from = foot * CFrame.new(0, tree.tall * (0.26 + bough * 0.13), 0) * CFrame.Angles(0, bough * 2.3 + shade, 0) * CFrame.Angles(math.rad(24), 0, 0)
				part(woods, "DeadBough", Vector3.new(0.35, 0.35, long), from * CFrame.new(0, 0, -long / 2), DEAD, M.Wood)
			end
			continue
		end
		local color = PINE:Lerp(Color3.fromRGB(44, 56, 42), shade)
		-- Many tiers where the road goes by, few up on the hill.
		local away = MapPlan.toRoad(tree.x, tree.z)
		local tiers = if away < 25 then 5 elseif away < 40 then 4 else 3
		local low, slim = 0.12 + shade * 0.1, 0.24 + random:NextNumber() * 0.1
		for tier = 1, tiers do
			-- Each begins inside the one below it, and the last ends in the tip.
			local from = low + (1 - low) * ((tier - 1) / tiers) * 0.94
			local wide = tree.tall * slim * ((1 - from) / (1 - low)) ^ 0.8 * random:NextNumber(0.86, 1.14)
			local tall = if tier == tiers then tree.tall * (1 - from) else math.max(tree.tall * (1 - low) / tiers * random:NextNumber(1.6, 2), wide * 0.9)
			local at = foot * CFrame.new(0, tree.tall * from, 0) * CFrame.Angles(0, tier * 2.2 + shade * 3, 0)
			boughs(woods, at, wide, tall, 0.5 + 0.5 * (tier / tiers) ^ 1.5 * random:NextNumber(0.85, 1), color:Lerp(TAR, 0.24 - tier / tiers * 0.24))
		end
	end
end

-- After Outside's own ground, and before SortieSites cuts the water out of it.
function Country.build(parent: Instance): Folder
	local country = folder(parent, "Country")
	buildRoads(country)
	buildSigns(country)
	buildTown(country)
	buildTrussBridge(country, "MillBridge", MapPlan.BRIDGES[1].lane)
	buildTrussBridge(country, "SouthBridge", MapPlan.BRIDGES[3].lane)
	buildDamRoad(country)
	buildTunnel(country)
	buildDepot(country)
	buildStation(country)
	buildPlant(country)
	buildSolar(country)
	buildWoods(country)
	return country
end

return Country
