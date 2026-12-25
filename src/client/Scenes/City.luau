--!strict
-- A city at night, seen from between its towers, that goes out block by block.
-- It stands far from the map, only for this player. Built once, and kept out of
-- the world while nobody looks at it.
--
--   local city = City.get()       builds it the first time, and stands it up
--   city.at                       its middle front, at street level. It runs
--                                 away from there along -Z, 450 studs deep
--   city.setOut(0.5)              how much of it is dark, nearest blocks first
--   City.window(city, spot)       the middle of the nearest window on a front
--   City.park()                   out of the world again. City.drop() frees it
--
-- The towers and the street lamps are models from Blender (assets/city), which the
-- server hands over (Props.share). Without them it is plain blocks. No shadows, and
-- one picture of the lit rooms on a tower's face.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CONCRETE = Color3.fromRGB(58, 64, 78)
local STREET = Color3.fromRGB(34, 37, 44)
local PAVED = Color3.fromRGB(62, 64, 70)
local LINE = Color3.fromRGB(150, 140, 96)
local WARM = Color3.fromRGB(255, 208, 140)
local COOL = Color3.fromRGB(186, 212, 240)
local SODIUM = Color3.fromRGB(255, 170, 84)
local OUT = Color3.fromRGB(26, 28, 34)
local BEACON = Color3.fromRGB(255, 52, 38)

local AT = CFrame.new(0, 0, -12000)
local COLUMNS = { -141, -47, 47, 141 } -- a street runs between the middle two
local ROWS, DEPTH = 5, 90
local LIT_ROWS = 3 -- only the near streets throw light on the walls
local PIXELS = 4 -- to a stud, on the faces
local FLOOR, BAY = 6, 4.5

-- The models as they were made: a ground floor of 8, floors of 6, a top of 4.
local WIDE, DEEP = 30, 50
local TOWERS = { { name = "CityLow", floors = 8 }, { name = "CityMid", floors = 13 }, { name = "CityHigh", floors = 18 } }
local LAMP_POSTS = { -24, 0, 24 } -- along a line of street lamps

type Block = { guis: { SurfaceGui }, lamps: { BasePart }, light: PointLight? }
export type City = { model: Model, at: CFrame, setOut: (share: number) -> () }

local City = {}
local made: City? = nil

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3): Part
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
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

-- A model pulled to size about its foot. Its front is turned to +Z, where we look from.
local function stand(parent: Instance, name: string, foot: CFrame, by: Vector3): boolean
	local folder = ReplicatedStorage:FindFirstChild("HandModels")
	local made = folder and folder:FindFirstChild(name .. "Prop")
	local mesh = made and made:FindFirstChildWhichIsA("BasePart", true)
	if not mesh then
		return false
	end
	local copy = mesh:Clone()
	copy.Name = name
	copy.Anchored = true
	copy.CanCollide, copy.CanQuery, copy.CanTouch, copy.CastShadow = false, false, false, false
	copy.Size = mesh.Size * by
	copy.CFrame = foot * (mesh.CFrame.Rotation + mesh.CFrame.Position * by)
	copy.Parent = parent
	return true
end

-- The model whose floors have to be pulled least.
local function kindFor(tall: number): { name: string, floors: number }
	local best = TOWERS[1]
	for _, kind in TOWERS do
		if math.abs(math.log(tall / (12 + kind.floors * 6))) < math.abs(math.log(tall / (12 + best.floors * 6))) then
			best = kind
		end
	end
	return best
end

local function dress(model: Instance, tower: BasePart): number?
	local size = tower.Size
	local kind = kindFor(size.Y)
	local foot = tower.CFrame * CFrame.new(0, -size.Y / 2, 0) * CFrame.Angles(0, math.pi, 0)
	if not stand(model, kind.name, foot, Vector3.new(size.X / WIDE, size.Y / (12 + kind.floors * 6), size.Z / DEEP)) then
		return nil
	end
	tower.Transparency = 1
	tower:SetAttribute("Floors", kind.floors)
	return kind.floors
end

-- Lit rooms, in runs of one to three windows on the same floor. `modelled` is how many
-- floors the model over it has: then each sits in a window of it.
local function windows(tower: BasePart, face: Enum.NormalId, wide: number, count: number, random: Random, modelled: number?): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PIXELS
	gui.LightInfluence = 0
	gui.MaxDistance = 2000
	local tall = tower.Size.Y
	local bays, floors = math.floor(wide / BAY), math.floor(tall / FLOOR) - 1
	local bay, edge, storey, top, high, gap = BAY, 1.2, FLOOR, 2, 3, 1.2
	if modelled then
		local isFront = face == Enum.NormalId.Back
		local by = wide / (if isFront then WIDE else DEEP)
		local up = tall / (12 + modelled * 6)
		bays, floors = if isFront then 6 else 10, modelled
		bay = (wide - 1.6 * by) / bays
		edge, gap = 0.8 * by + 0.65, 1.3
		storey, top, high = 6 * up, 4.15 * up, 3.6 * up
	end
	for _ = 1, count do
		local run = random:NextInteger(1, 3)
		local first = random:NextInteger(0, math.max(0, bays - run))
		local floor = random:NextInteger(0, floors - 1)
		local color = (if random:NextNumber() < 0.75 then WARM else COOL):Lerp(OUT, random:NextNumber(0, 0.45))
		-- One picture for the run, or one for each window where there are piers between.
		for index = 0, if modelled then run - 1 else 0 do
			local f = Instance.new("Frame")
			f.BorderSizePixel = 0
			f.BackgroundColor3 = color
			f.Position = UDim2.fromOffset(((first + index) * bay + edge) * PIXELS, (floor * storey + top) * PIXELS)
			f.Size = UDim2.fromOffset(((if modelled then 1 else run) * bay - gap) * PIXELS, high * PIXELS)
			f.Parent = gui
		end
	end
	gui.Parent = tower
	return gui
end

local function build(): City
	local random = Random.new(23)
	local model = Instance.new("Model")
	model.Name = "SceneCity"
	part(model, "Street", Vector3.new(1400, 2, 1400), AT * CFrame.new(0, -1, -420), STREET).Material = Enum.Material.Asphalt
	for _, x in COLUMNS do
		part(model, "Pavement", Vector3.new(72, 0.5, ROWS * DEPTH + 10), AT * CFrame.new(x, 0, -ROWS * DEPTH / 2 + 8), PAVED).Material = Enum.Material.Pavement
	end
	for index = 0, 22 do
		part(model, "Line", Vector3.new(0.5, 0.06, 9), AT * CFrame.new(0, 0.02, 40 - index * 22), LINE)
	end
	-- What closes the end of the street, always dark.
	for index = -3, 3 do
		local tall = random:NextNumber(70, 150)
		local far = part(model, "Far", Vector3.new(70, tall, 30), AT * CFrame.new(index * 92 + 20, tall / 2, -ROWS * DEPTH - 60), CONCRETE)
		dress(model, far)
	end

	local blocks: { Block } = {}
	for row = 1, ROWS do
		local order = table.clone(COLUMNS)
		random:Shuffle(order)
		for _, x in order do
			local z = -(row - 1) * DEPTH - 32
			local guis = {}
			for side = -1, 1, 2 do
				local wide, deep = random:NextNumber(27, 32), random:NextNumber(44, 58)
				local tall = 30 + row * 13 + random:NextNumber(0, 46)
				local tower = part(model, "Tower", Vector3.new(wide, tall, deep), AT * CFrame.new(x + side * 17, tall / 2, z + (58 - deep) / 2), CONCRETE)
				local floors = dress(model, tower)
				table.insert(guis, windows(tower, Enum.NormalId.Back, wide, 13, random, floors))
				-- The walls along the middle street are seen from the side too.
				if row <= LIT_ROWS and math.abs(x) < 50 and side * x < 0 then
					table.insert(guis, windows(tower, if x < 0 then Enum.NormalId.Right else Enum.NormalId.Left, deep, 14, random, floors))
				end
				if tall > 118 then
					-- The aircraft lights stay on. Something wants them on.
					part(model, "Beacon", Vector3.new(1.6, 1.6, 1.6), AT * CFrame.new(x + side * 17, tall + 1, z), BEACON).Material = Enum.Material.Neon
				end
			end
			-- Its street lamps, as one line along the kerb.
			local inner = x - math.sign(x) * 37
			local lamp = part(model, "StreetLamps", Vector3.new(0.7, 0.5, 60), AT * CFrame.new(inner, 6, z), SODIUM)
			local lamps = { lamp }
			for _, along in LAMP_POSTS do
				-- The arm reaches over the street, away from the block.
				local out = math.sign(inner - x)
				local post = AT * CFrame.new(inner - out * 2, 0, z + along) * CFrame.Angles(0, -out * math.pi / 2, 0)
				if stand(model, "CityLamp", post, Vector3.one) then
					lamp.Transparency = 1
					table.insert(lamps, part(model, "LampGlass", Vector3.new(0.42, 0.12, 1.1), post * CFrame.new(0, 8.78, -2.95), SODIUM))
				end
			end
			local light: PointLight? = nil
			if row <= LIT_ROWS then
				local new = Instance.new("PointLight")
				new.Range = 48
				new.Brightness = 1.6
				new.Color = SODIUM
				new.Shadows = false
				new.Parent = lamp
				light = new
			end
			table.insert(blocks, { guis = guis, lamps = lamps, light = light })
		end
	end

	local shownOut = -1
	local function setOut(share: number)
		local out = math.floor(math.clamp(share, 0, 1) * #blocks + 0.001)
		if out == shownOut then
			return
		end
		shownOut = out
		for index, block in blocks do
			local isLit = index > out
			for _, gui in block.guis do
				gui.Enabled = isLit
			end
			for _, lamp in block.lamps do
				lamp.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
				lamp.Color = if isLit then SODIUM else OUT
			end
			if block.light then
				block.light.Enabled = isLit
			end
		end
	end
	setOut(0)
	return { model = model, at = AT, setOut = setOut }
end

function City.get(): City
	local city = made or build()
	made = city
	city.model.Parent = Workspace
	return city
end

-- The middle of the window nearest to a spot on the front of a tower, both from the
-- city's middle front. The spot itself where the towers are plain.
function City.window(city: City, spot: Vector3): Vector3
	for _, tower in city.model:GetChildren() do
		local floors = tower:GetAttribute("Floors")
		if tower:IsA("BasePart") and type(floors) == "number" then
			local size = tower.Size
			local foot = city.at:PointToObjectSpace(tower.Position) - Vector3.new(0, size.Y / 2, 0)
			local x, y = spot.X - foot.X + size.X / 2, spot.Y
			if x > 0 and x < size.X and y < size.Y and math.abs(foot.Z + size.Z / 2 - spot.Z) < 2 then
				local by, up = size.X / WIDE, size.Y / (12 + floors * 6)
				local bay = (size.X - 1.6 * by) / 6
				local column = math.clamp(math.floor((x - 0.8 * by) / bay), 0, 5)
				local floor = math.clamp(math.floor((y / up - 8) / 6), 0, floors - 1)
				return Vector3.new(foot.X - size.X / 2 + 0.8 * by + (column + 0.5) * bay, (8 + floor * 6 + 3.6) * up, spot.Z)
			end
		end
	end
	return spot
end

function City.park()
	if made then
		made.model.Parent = nil
	end
end

function City.drop()
	if made then
		made.model:Destroy()
		made = nil
	end
end

return City
