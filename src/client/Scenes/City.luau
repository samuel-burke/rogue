--!strict
-- A city at night, seen from between its towers, that goes out block by block.
-- It stands far from the map, only for this player. Built once, and kept out of
-- the world while nobody looks at it.
--
--   local city = City.get()       builds it the first time, and stands it up
--   city.at                       its middle front, at street level. It runs
--                                 away from there along -Z, 450 studs deep
--   city.setOut(0.5)              how much of it is dark, nearest blocks first
--   City.park()                   out of the world again. City.drop() frees it
--
-- Cheap: about 75 parts, no shadows, one picture of windows on a tower's face.

local Workspace = game:GetService("Workspace")

local CONCRETE = Color3.fromRGB(58, 64, 78)
local STREET = Color3.fromRGB(34, 37, 44)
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

type Block = { guis: { SurfaceGui }, lamp: BasePart, light: PointLight? }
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

-- Lit rooms, in runs of one to three windows on the same floor.
local function windows(tower: BasePart, face: Enum.NormalId, wide: number, count: number, random: Random): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PIXELS
	gui.LightInfluence = 0
	gui.MaxDistance = 2000
	local bays, floors = math.floor(wide / BAY), math.floor(tower.Size.Y / FLOOR) - 1
	for _ = 1, count do
		local run = random:NextInteger(1, 3)
		local bay = random:NextInteger(0, math.max(0, bays - run))
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = (if random:NextNumber() < 0.75 then WARM else COOL):Lerp(OUT, random:NextNumber(0, 0.45))
		f.Position = UDim2.fromOffset((bay * BAY + 1.2) * PIXELS, (random:NextInteger(0, floors - 1) * FLOOR + 2) * PIXELS)
		f.Size = UDim2.fromOffset((run * BAY - 1.2) * PIXELS, 3 * PIXELS)
		f.Parent = gui
	end
	gui.Parent = tower
	return gui
end

local function build(): City
	local random = Random.new(23)
	local model = Instance.new("Model")
	model.Name = "SceneCity"
	part(model, "Street", Vector3.new(1400, 2, 1400), AT * CFrame.new(0, -1, -420), STREET)
	-- What closes the end of the street, always dark.
	for index = -3, 3 do
		local tall = random:NextNumber(70, 150)
		part(model, "Far", Vector3.new(70, tall, 30), AT * CFrame.new(index * 92 + 20, tall / 2, -ROWS * DEPTH - 60), CONCRETE)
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
				table.insert(guis, windows(tower, Enum.NormalId.Back, wide, 13, random))
				-- The walls along the middle street are seen from the side too.
				if row <= LIT_ROWS and math.abs(x) < 50 and side * x < 0 then
					table.insert(guis, windows(tower, if x < 0 then Enum.NormalId.Right else Enum.NormalId.Left, deep, 14, random))
				end
				if tall > 118 then
					-- The aircraft lights stay on. Something wants them on.
					part(model, "Beacon", Vector3.new(1.6, 1.6, 1.6), AT * CFrame.new(x + side * 17, tall + 1, z), BEACON).Material = Enum.Material.Neon
				end
			end
			-- Its street lamps, as one line along the kerb.
			local inner = x - math.sign(x) * 37
			local lamp = part(model, "StreetLamps", Vector3.new(0.7, 0.5, 60), AT * CFrame.new(inner, 6, z), SODIUM)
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
			table.insert(blocks, { guis = guis, lamp = lamp, light = light })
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
			block.lamp.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			block.lamp.Color = if isLit then SODIUM else OUT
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
