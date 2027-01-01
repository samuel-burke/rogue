--!strict
-- The small places EON hides in (shared/HidePlaces.luau), and what can be seen of it from
-- the road, at those and at the big ones (docs/EON_MOVES.md).
--
--   HideSites.build(parent)     all of them, once, with the ground. Dark and shut
--   HideSites.show(site)        EON is at that one of Search.SITES: red windows, a red
--                               lamp that blinks high up and smoke, but the shutter is
--                               down. Nil: all of them dark
--   HideSites.open(isOpen)      the shutter there: the machine stands behind it (Nest.luau)
--   HideSites.beam(from, to)    it moves: a red line across the sky, for some seconds
--   HideSites.isSeen(site)      somebody out there is near enough to see it
--   HideSites.mast(index)       the mast it gets out by (Catch.luau), standing again
--   HideSites.fell(index, way)  and that one goes down
--
-- Every place is a bay for the machine with a building round it. In the bay's own space
-- the front is -Z, as with every prop. All of it is Parts and models that are uploaded
-- already, but for the mast and the lamps (assets/eon), and each look has its landmark (assets/industry/hides.py). TO ADD A LOOK: a function in LOOKS, named as in HidePlaces.LIST.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HidePlaces = require(ReplicatedStorage.Shared.HidePlaces)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Search = require(ReplicatedStorage.Shared.Search)
local Facade = require(script.Parent.Facade)
local Props = require(script.Parent.Props)

export type Mast = { model: Model, head: BasePart, foot: Vector3 }
type Piece = { part: BasePart, at: CFrame }
export type Made = {
	windows: { BasePart }, -- red while EON is there
	shutter: Part?,
	skin: { mesh: BasePart, size: Vector3, at: CFrame }?, -- what is seen of it, and where on it
	lamp: BasePart,
	light: PointLight,
	glow: PointLight?, -- under the shutter
	smoke: ParticleEmitter?,
	mast: Mast?,
	pieces: { Piece },
	top: Vector3, -- where the line in the sky begins
	isDark: boolean?, -- it is there and nothing is lit (TrickSites.luau)
}
type Kit = {
	folder: Instance,
	frame: CFrame,
	windows: { BasePart },
	box: (name: string, x: number, low: number, z: number, wide: number, tall: number, deep: number, color: Color3, material: Enum.Material?) -> Part,
	-- A block that is a building: with bays on its front and on `also`, if there are any.
	house: (name: string, x: number, low: number, z: number, wide: number, tall: number, deep: number, color: Color3, material: Enum.Material, also: { [number]: Facade.Bay }) -> Part,
	drum: (name: string, x: number, low: number, z: number, wide: number, tall: number, color: Color3, material: Enum.Material?) -> Part,
	rod: (name: string, from: Vector3, to: Vector3, wide: number, color: Color3) -> Part,
	-- `isBare`: the wall it is in has no bays on it that it must come out of.
	pane: (x: number, low: number, z: number, wide: number, tall: number, deep: number, isBare: boolean?) -> Part,
	prop: (name: string, x: number, z: number, degrees: number, size: Vector3) -> Model?,
	words: (target: Part, text: string) -> (),
	-- A model in place of these blocks (assets/industry/hides.py). They stay if it is not there.
	stand: (name: string, at: CFrame, blocks: { BasePart }) -> Model?,
}

local TOP = MapPlan.TOP
local M = Enum.Material
local CONCRETE = Color3.fromRGB(112, 116, 118)
local PALE = Color3.fromRGB(176, 180, 182)
local DARK = Color3.fromRGB(44, 48, 54)
local STEEL = Color3.fromRGB(104, 112, 120)
local BRICK = Color3.fromRGB(122, 86, 70)
local OLIVE = Color3.fromRGB(84, 96, 78)
local RUST = Color3.fromRGB(86, 72, 64) -- dull paint: CorrodedMetal glows orange in the sun
local WOOD = Color3.fromRGB(84, 68, 54)
local WHITE = Color3.fromRGB(196, 200, 202)
local GLASS = Color3.fromRGB(24, 30, 38)
local RED = Color3.fromRGB(255, 40, 25)
local DULL = Color3.fromRGB(58, 20, 18)

local TALL = 16.5 -- of the bay: the racks and the eye over them stand in it
local SHUT = Vector3.new(21, 15.4, 0.5)
local SHUTTER_SECONDS = 1.1
local BLINK = 0.6
local BEAM_SECONDS = 9
local MAST_TALL = 21

local HideSites = {}
local made: { [number]: Made } = {}
local shown: number? = nil
local look = ""
local sky: Instance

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

local function solid(p: Part): Part
	p.CanCollide = true
	p.CanQuery = true
	return p
end

local function shaded(p: Part): Part
	p.CastShadow = true
	return solid(p)
end

local function lampOn(p: BasePart, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = RED
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Enabled = false
	light.Parent = p
	return light
end

local KINDS: { [Enum.Material]: Facade.Kind } = { [M.Brick] = "Brick", [M.Concrete] = "Stone", [M.Metal] = "Sheet", [M.WoodPlanks] = "Timber" }

local function newKit(folder: Instance, frame: CFrame): Kit
	local windows: { BasePart } = {}
	local function box(name: string, x: number, low: number, z: number, wide: number, tall: number, deep: number, color: Color3, material: Enum.Material?): Part
		return part(folder, name, Vector3.new(wide, tall, deep), frame * CFrame.new(x, low + tall / 2, z), color, material)
	end
	return {
		folder = folder,
		frame = frame,
		windows = windows,
		box = box,
		house = function(name: string, x: number, low: number, z: number, wide: number, tall: number, deep: number, color: Color3, material: Enum.Material, also: { [number]: Facade.Bay }): Part
			local p = shaded(box(name, x, low, z, wide, tall, deep, color, material))
			local on: { [number]: Facade.Bay } = table.clone(also)
			on[0] = "Blind" -- its windows are the ones that turn red
			Facade.box(folder, p, KINDS[material] or "Stone", on)
			return p
		end,
		drum = function(name: string, x: number, low: number, z: number, wide: number, tall: number, color: Color3, material: Enum.Material?): Part
			local p = part(folder, name, Vector3.new(tall, wide, wide), frame * CFrame.new(x, low + tall / 2, z) * CFrame.Angles(0, 0, math.rad(90)), color, material or M.Metal)
			p.Shape = Enum.PartType.Cylinder
			return p
		end,
		rod = function(name: string, from: Vector3, to: Vector3, wide: number, color: Color3): Part
			local a, b = frame * from, frame * to
			local up = if math.abs((b - a).Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
			return part(folder, name, Vector3.new(wide, wide, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b, up), color, M.Metal)
		end,
		pane = function(x: number, low: number, z: number, wide: number, tall: number, deep: number, isBare: boolean?): Part
			-- Deep enough to come out of the bays.
			local p = box("HideWindow", x, low, z, wide, tall, if Facade.has() and not isBare then deep + 1 else deep, GLASS)
			table.insert(windows, p)
			if Facade.has() and not isBare and tall >= 1.4 then
				-- Its bars are just before the pane.
				Facade.put("HideFrame", folder, p.CFrame * CFrame.new(0, 0, 0.62 - p.Size.Z / 2), Vector3.new(wide / 3, tall / 5, 1))
			end
			return p
		end,
		-- A model with the plain block it is bumped into by.
		prop = function(name: string, x: number, z: number, degrees: number, size: Vector3): Model?
			local at = frame * CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(degrees), 0)
			local block = solid(part(folder, name, size, at * CFrame.new(0, size.Y / 2, 0), STEEL, M.Metal))
			local model = Props.place(name, folder, at, DULL)
			block.Transparency = if model then 1 else 0
			return model
		end,
		stand = function(name: string, at: CFrame, blocks: { BasePart }): Model?
			return Props.stand(name, folder, frame * at, blocks)
		end,
		words = function(target: Part, text: string)
			local gui = Instance.new("SurfaceGui")
			gui.Face = Enum.NormalId.Front
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 24
			gui.LightInfluence = 0.4
			gui.MaxDistance = 500
			gui.Parent = target
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromScale(0.04, 0.1)
			label.Size = UDim2.fromScale(0.92, 0.8)
			label.FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
			label.TextScaled = true
			label.TextColor3 = WHITE
			label.Text = text
			label.Parent = gui
		end,
	}
end

-- WHAT STANDS ROUND THE BAY ------------------------------------------------------------

-- Each gives back where its red lamp is, in the bay's own space. The bay itself reaches
-- from x -13 to 10, and from z -4 to 5.5.
local LOOKS: { [string]: { wall: Color3, material: Enum.Material, build: (kit: Kit) -> Vector3 } } = {
	-- Brick, two wings and a clock tower that shows the wrong time.
	Hall = {
		wall = BRICK,
		material = M.Brick,
		build = function(kit: Kit): Vector3
			kit.house("HideWing", -16.5, 0, 1.6, 7, 13, 8, BRICK, M.Brick, { [90] = "Window", [180] = "Blind" })
			kit.box("HideTrim", -16.5, 13, 1.6, 7.8, 0.8, 8.8, PALE, M.Concrete)
			kit.pane(-16.5, 4, -2.45, 3, 5, 0.3)
			kit.house("HideTower", 13.9, 0, 1.6, 7.6, 27, 7.6, BRICK, M.Brick, { [90] = "Blind", [180] = "Blind", [270] = "Window" })
			kit.stand("HideClockTop", CFrame.new(13.9, 27, 1.6), {
				kit.box("HideTrim", 13.9, 27, 1.6, 8.8, 1, 8.8, PALE, M.Concrete),
				kit.box("HideBelfry", 13.9, 28, 1.6, 6.4, 5, 6.4, PALE, M.Concrete),
				kit.box("HideTrim", 13.9, 33, 1.6, 8, 0.9, 8, DARK, M.Concrete),
			})
			local face = part(kit.folder, "HideClock", Vector3.new(0.4, 5.4, 5.4), kit.frame * CFrame.new(13.9, 23, -2.35) * CFrame.Angles(0, math.rad(90), 0), PALE)
			face.Shape = Enum.PartType.Cylinder
			kit.stand("HideClock", CFrame.new(13.9, 23, -2.6), {
				face,
				kit.rod("HideHand", Vector3.new(13.9, 23, -2.7), Vector3.new(13.9, 25.1, -2.7), 0.35, DARK),
				kit.rod("HideHand", Vector3.new(13.9, 23, -2.7), Vector3.new(15.3, 22.2, -2.7), 0.35, DARK),
			})
			kit.pane(13.9, 9, -2.3, 2.4, 6, 0.3)
			kit.pane(13.9, 28.8, 1.6, 3, 3.4, if Props.has("HideClockTop") then 6 else 6.7, true)
			return Vector3.new(13.9, 35, 1.6)
		end,
	},
	-- Beside the canal: two pipes go down into it.
	Pumps = {
		wall = CONCRETE,
		material = M.Concrete,
		build = function(kit: Kit): Vector3
			for _, x in { -7, 3 } do
				kit.stand("HidePumpPipe", CFrame.new(x, 7, 5.5), {
					kit.rod("HidePipe", Vector3.new(x, 7, 5), Vector3.new(x, 7, 10), 3, OLIVE),
					kit.rod("HidePipe", Vector3.new(x, 7, 9.4), Vector3.new(x, -0.4, 10.6), 3, OLIVE),
				})
			end
			kit.prop("WaterTank", 15, 1, 180, Vector3.new(9.6, 16, 9))
			kit.prop("PumpUnit", -16, -1, 0, Vector3.new(5, 6, 9))
			kit.house("HideWing", -16, 0, 5.4, 6, 9, 4, CONCRETE, M.Concrete, { [180] = "Window" })
			kit.pane(-16, 6.2, 3.3, 4, 1.6, 0.3)
			for index = -1, 1 do
				kit.pane(-1.5 + index * 7, 17.4, -3.2, 4, 1, 0.3)
			end
			return Vector3.new(8, 24, 3)
		end,
	},
	-- A fire lookout, over the tops of the trees.
	Lookout = {
		wall = WOOD,
		material = M.WoodPlanks,
		build = function(kit: Kit): Vector3
			local x, z, high = 15.5, 3, 33
			local blocks: { BasePart } = {}
			for _, dx in { -1, 1 } do
				for _, dz in { -1, 1 } do
					local foot, head = Vector3.new(x + dx * 4.6, 0, z + dz * 4.6), Vector3.new(x + dx * 3.4, high, z + dz * 3.4)
					table.insert(blocks, solid(kit.rod("HideLeg", foot, head, 0.9, WOOD)))
				end
				for _, low in { 1, 12, 22 } do
					table.insert(blocks, kit.rod("HideBrace", Vector3.new(x + dx * 4.5, low, z - 4.4), Vector3.new(x + dx * 3.8, low + 10, z + 3.9), 0.45, WOOD))
					table.insert(blocks, kit.rod("HideBrace", Vector3.new(x - 4.4, low, z + dx * 4.4), Vector3.new(x + 3.9, low + 10, z + dx * 3.9), 0.45, WOOD))
				end
			end
			table.insert(blocks, kit.box("HideDeck", x, high, z, 12, 0.6, 12, WOOD, M.WoodPlanks))
			table.insert(blocks, kit.box("HideCabin", x, high + 0.6, z, 8.4, 2.6, 8.4, WOOD, M.WoodPlanks))
			kit.pane(x, high + 3.2, z, 8, 3.2, 8, true)
			table.insert(blocks, kit.box("HideCap", x, high + 6.4, z, 11, 0.9, 11, DARK, M.Metal))
			kit.stand("HideLookout", CFrame.new(x, 0, z), blocks)
			return Vector3.new(x, high + 9.6, z)
		end,
	},
	-- What blows the air through the ridge.
	Tunnel = {
		wall = CONCRETE,
		material = M.Concrete,
		build = function(kit: Kit): Vector3
			kit.house("HideWing", -19, 0, 1.6, 12, 15, 8, CONCRETE, M.Concrete, { [90] = "Blind", [180] = "Blind", [270] = "Blind" })
			local out = if Facade.has() then Facade.OUT.Stone else 0
			local function disc(name: string, wide: number, z: number, color: Color3): Part
				local p = part(kit.folder, name, Vector3.new(0.5, wide, wide), kit.frame * CFrame.new(-19, 7.4, z - out) * CFrame.Angles(0, math.rad(90), 0), color, M.Metal)
				p.Shape = Enum.PartType.Cylinder
				return p
			end
			local blocks: { BasePart } = { disc("HideFanRim", 11.4, -2.5, STEEL) }
			table.insert(kit.windows, disc("HideFan", 9.8, -2.65, GLASS))
			table.insert(blocks, disc("HideHub", 2.6, -3.1, STEEL))
			for index = 0, 5 do
				local at = kit.frame * CFrame.new(-19, 7.4, -3 - out) * CFrame.Angles(0, 0, math.rad(index * 60)) * CFrame.new(0, 2.9, 0) * CFrame.Angles(0, math.rad(28), 0)
				table.insert(blocks, part(kit.folder, "HideBlade", Vector3.new(1.9, 4, 0.2), at, DARK, M.Metal))
			end
			kit.stand("HideFan", CFrame.new(-19, 7.4, -2.4 - out), blocks)
			for _, x in { -21.6, -16.6 } do
				kit.stand("HideStack", CFrame.new(x, 15, 2), { kit.drum("HideStack", x, 15, 2, 3.4, 8, STEEL) })
			end
			return Vector3.new(7, 23, 3)
		end,
	},
	-- Where the panels come together.
	Solar = {
		wall = PALE,
		material = M.Metal,
		build = function(kit: Kit): Vector3
			for index, x in { -16.5, -20.5 } do
				kit.prop("UplinkCabinet", x, 0.5, 0, Vector3.new(3, 7, 2.6))
				kit.pane(x, 7.6, 0.5 + index * 0.01, 2.2, 0.5, 2)
			end
			kit.prop("PowerTransformer", 15.5, 1, 0, Vector3.new(5, 6, 4))
			for _, x in { -9, -1.5, 6 } do
				kit.pane(x, 17.3, -3.4, 5, 0.9, 0.3)
			end
			kit.prop("Pylon", 14, 8.6, 0, Vector3.new(2, 20, 2))
			return Vector3.new(8, 25, 3)
		end,
	},
	-- The signal box of the railway, with glass all round.
	Signals = {
		wall = BRICK,
		material = M.Brick,
		build = function(kit: Kit): Vector3
			kit.house("HideWing", 15, 0, 1.4, 9, 11, 8.4, BRICK, M.Brick, { [180] = "Blind", [270] = "Window" })
			local blocks: { BasePart } = { kit.box("HideDeck", 15, 11, 1.4, 10.6, 0.6, 10, WOOD, M.WoodPlanks) }
			kit.pane(15, 11.6, 1.4, 8.6, 4.6, 8, true)
			for _, x in { 10.7, 13.6, 16.4, 19.3 } do
				table.insert(blocks, kit.box("HideFrame", x, 11.6, 1.4, 0.4, 4.7, 8.3, WHITE))
			end
			table.insert(blocks, kit.box("HideCap", 15, 16.3, 1.4, 11, 1, 10.4, DARK, M.Slate))
			for step = 1, 5 do
				table.insert(blocks, kit.box("HideStep", 20.6, step * 2, 6.6 - step * 1.7, 2.2, 0.4, 1.9, WOOD, M.WoodPlanks))
			end
			kit.stand("HideSignalTop", CFrame.new(15, 11, 1.4), blocks)
			-- A signal that says stop.
			kit.stand("HideSemaphore", CFrame.new(-16, 0, -3), {
				solid(kit.box("HidePost", -16, 0, -3, 0.8, 19, 0.8, WHITE, M.Metal)),
				kit.box("HideArm", -18.4, 16.6, -3.5, 5.4, 1.4, 0.3, RUST, M.Metal),
			})
			return Vector3.new(8, 24, 3)
		end,
	},
	-- Nobody has crossed for a year.
	Ferry = {
		wall = WOOD,
		material = M.WoodPlanks,
		build = function(kit: Kit): Vector3
			local roof: { BasePart } = {}
			for _, side in { -1, 1 } do
				local slope = Instance.new("WedgePart")
				slope.Name = "HideGable"
				slope.Anchored = true
				slope.CanCollide = false
				slope.CanQuery = false
				slope.CanTouch = false
				slope.CastShadow = false
				slope.Size = Vector3.new(10.4, 6, 11.8)
				slope.CFrame = kit.frame * CFrame.new(-1.5 + side * 5.9, TALL + 3.8, 0.6) * CFrame.Angles(0, math.rad(-90 * side), 0)
				slope.Color = RUST
				slope.Material = M.Metal
				slope.Parent = kit.folder
				table.insert(roof, slope)
			end
			if kit.stand("HideFerryRoof", CFrame.new(-1.5, TALL + 0.8, 0.6), roof) then
				kit.pane(-1.5, TALL + 4, -4.2, 3, 1.5, 0.6, true) -- over the sign
			else
				kit.pane(-1.5, TALL + 1.6, -4.7, 4, 2.6, 0.3)
			end
			-- A jetty that ends in the air, and the boat beside it.
			local jetty: { BasePart } = { kit.box("HideJetty", -16.5, 2.5, -2.5, 4, 0.4, 17, WOOD, M.WoodPlanks) }
			for index = 0, 3 do
				table.insert(jetty, solid(kit.box("HidePile", -16.5, 0, -10 + index * 5, 1, 3.4, 1, WOOD, M.Wood)))
			end
			kit.stand("HideJetty", CFrame.new(-16.5, 0, -2.5), jetty)
			kit.stand("HideBoat", CFrame.new(15.6, 0, 1), {
				solid(kit.box("HideHull", 15.6, 1, 1, 5, 2.6, 13, WHITE, M.Metal)),
				kit.box("HideDeck", 15.6, 3.6, 1, 5.6, 0.4, 13.6, RUST, M.WoodPlanks),
				solid(kit.box("HideCabin", 15.6, 4, 3.4, 4, 3.6, 5, WHITE, M.Metal)),
			})
			kit.pane(15.6, 5.4, 3.4, if Props.has("HideBoat") then 3.7 else 4.2, 1.5, 4.3, true)
			return Vector3.new(8, 27, 3)
		end,
	},
	-- The largest: a hall as long as a street, full of machines.
	Data = {
		wall = PALE,
		material = M.Metal,
		build = function(kit: Kit): Vector3
			kit.house("HideHall", 14, 0, 16, 58, 17, 21, PALE, M.Metal, { [90] = "Blind", [180] = "Window", [270] = "Blind" })
			kit.box("HideTrim", 14, 17, 16, 59, 1, 22, DARK, M.Metal)
			kit.box("HideBand", 14, 0, 16, 58.4, 2.2, 21.4, DARK, M.Concrete)
			for index = 0, 3 do
				kit.pane(15 + index * 8, 10.4, 5.4, 6, 2, 0.4)
			end
			for index = 0, 4 do
				local x = -8 + index * 11
				kit.prop("RoofVent", x, 16, 0, Vector3.new(0.4, 0.4, 0.4))
				shaded(kit.box("HideCooler", x, 18, 16, 6.6, 3.4, 9, STEEL, M.Metal))
				kit.drum("HideCoolerFan", x, 21.4, 16, 5, 0.4, DARK)
			end
			kit.prop("PowerTransformer", 20, 0, 0, Vector3.new(5, 6, 4))
			kit.prop("PowerTransformer", 28, 0, 0, Vector3.new(5, 6, 4))
			return Vector3.new(8, 27, 8)
		end,
	},
	-- The control house over the gates.
	Dam = {
		wall = CONCRETE,
		material = M.Concrete,
		build = function(kit: Kit): Vector3
			kit.house("HideWing", 14.6, 0, 2, 9, 15, 9, CONCRETE, M.Concrete, { [180] = "Blind", [270] = "Window" })
			kit.pane(14.6, 15, 2, 8.4, 4.2, 8.4, true)
			local blocks: { BasePart } = { kit.box("HideCap", 14.6, 19.2, 2, 11, 1, 11, DARK, M.Concrete) }
			for _, x in { 10.4, 14.6, 18.8 } do
				table.insert(blocks, kit.box("HideFrame", x, 15, 2, 0.4, 4.3, 8.7, DARK))
			end
			kit.stand("HideDamTop", CFrame.new(14.6, 15, 2), blocks)
			kit.pane(14.6, 2.6, -2.6, 5, 3.4, 0.3)
			return Vector3.new(14.6, 25, 2)
		end,
	},
}

local function puffs(parent: BasePart): ParticleEmitter
	local puff = Instance.new("ParticleEmitter")
	puff.Texture = "rbxasset://textures/particles/smoke_main.dds"
	puff.Rate = 5
	puff.Lifetime = NumberRange.new(5, 8)
	puff.Speed = NumberRange.new(5, 8)
	puff.SpreadAngle = Vector2.new(9, 9)
	puff.EmissionDirection = Enum.NormalId.Top
	puff.Acceleration = Vector3.new(1.2, 0, 0.5)
	puff.Size = NumberSequence.new(3, 11)
	puff.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.72), NumberSequenceKeypoint.new(1, 1) })
	puff.Color = ColorSequence.new(Color3.fromRGB(150, 70, 62))
	puff.LightInfluence = 0.3
	puff.Enabled = false
	puff.Parent = parent
	return puff
end

-- The red lamp on its pole.
local function beacon(folder: Instance, at: Vector3, low: number): (BasePart, PointLight)
	if at.Y - 0.6 > low + 0.5 then
		part(folder, "HidePole", Vector3.new(0.6, at.Y - 0.6 - low, 0.6), CFrame.new(at.X, (at.Y - 0.6 + low) / 2, at.Z), STEEL, M.Metal)
	end
	local lamp = Props.swap("EonMastHead", part(folder, "HideLamp", Vector3.new(1.8, 1.8, 1.8), CFrame.new(at), DULL))
	return lamp, lampOn(lamp, 60, 5)
end

-- The mast: thin, with a dish that is easy to hit.
local function buildMast(folder: Instance, foot: Vector3, toward: Vector3): (Mast, { Piece })
	local model = Instance.new("Model")
	model.Name = "HideMast"
	local at = CFrame.lookAt(foot, Vector3.new(toward.X, foot.Y, toward.Z))
	-- Nothing to bump into: a car goes through it, and down it comes.
	local blocks: { BasePart } = {}
	part(model, "MastFoot", Vector3.new(3.4, 0.5, 3.4), at * CFrame.new(0, 0.25, 0), CONCRETE, M.Concrete)
	for _, x in { -0.8, 0.8 } do
		table.insert(blocks, part(model, "MastLeg", Vector3.new(0.35, MAST_TALL, 0.35), at * CFrame.new(x, MAST_TALL / 2, 0), STEEL, M.Metal))
	end
	for index = 1, 6 do
		table.insert(blocks, part(model, "MastRung", Vector3.new(1.9, 0.25, 0.25), at * CFrame.new(0, index * 3, 0) * CFrame.Angles(0, 0, math.rad(if index % 2 == 0 then 22 else -22)), STEEL, M.Metal))
	end
	local dish = part(model, "MastDish", Vector3.new(0.8, 5, 5), at * CFrame.new(0, MAST_TALL - 2.4, -0.9) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(12)), PALE, M.Metal)
	dish.Shape = Enum.PartType.Cylinder
	table.insert(blocks, dish)
	Props.stand("EonMast", model, at, blocks)
	local ball = part(model, "Body", Vector3.new(2, 2, 2), at * CFrame.new(0, MAST_TALL - 2.2, -1.9), DULL)
	ball.Shape = Enum.PartType.Ball
	local head = Props.swap("EonMastHead", ball)
	lampOn(head, 34, 4)
	model.PrimaryPart = head
	model.Parent = folder
	local pieces: { Piece } = {}
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "MastFoot" then
			table.insert(pieces, { part = p, at = p.CFrame })
		end
	end
	return { model = model, head = head, foot = foot }, pieces
end

local function buildSmall(parent: Instance, info: HidePlaces.Place): Made
	local folder = Instance.new("Folder")
	folder.Name = `Hide{info.look}`
	local frame = CFrame.new(info.x, TOP, info.z) * CFrame.Angles(0, math.rad(info.degrees), 0)
	local kit = newKit(folder, frame)
	local style = LOOKS[info.look]

	kit.box("HidePad", 0, -0.02, -12, 32, 0.12, 49, CONCRETE, M.Concrete)
	-- The bay.
	local walls = { shaded(kit.box("HideBack", -1.5, 0, 5, 23, TALL, 1, style.wall, style.material)) }
	for _, x in { -12.5, 9.5 } do
		table.insert(walls, shaded(kit.box("HideSide", x, 0, 0.45, 1, TALL, 8.1, style.wall, style.material)))
	end
	local kind = KINDS[style.material]
	if kind then
		for index, wall in walls do
			-- Only round the outside: the machine stands in it.
			Facade.box(folder, wall, kind, { [if index == 1 then 180 elseif index == 2 then 90 else 270] = "Blind" })
		end
	end
	kit.box("HideRoof", -1.5, TALL, 0.4, 24, 0.8, 10.6, DARK, M.Metal)
	kit.box("HideFloor", -1.5, 0.02, 0.4, 21, 0.1, 9, DARK, M.DiamondPlate)
	local board = kit.box("HideSign", -1.5, TALL + 0.9, -4.6, math.min(20, 3 + 1.55 * #info.name), 2.8, 0.4, DARK, M.Metal)
	kit.words(board, info.name)
	local shutter = shaded(kit.box("HideShutter", -1.5, 0.2, -4.1, SHUT.X, SHUT.Y, SHUT.Z, STEEL, M.Metal))
	local skin: { mesh: BasePart, size: Vector3, at: CFrame }? = nil
	local mesh = Facade.put("HideGate", folder, shutter.CFrame, Vector3.one)
	if mesh then
		shutter.Transparency = 1
		skin = { mesh = mesh, size = mesh.Size, at = shutter.CFrame:ToObjectSpace(mesh.CFrame) }
	end
	-- Red light comes out from under it.
	local gap = kit.box("HideGap", -1.5, 0.12, -4.5, SHUT.X - 1, 0.3, 0.3, GLASS)
	table.insert(kit.windows, gap)
	local glow = lampOn(gap, 26, 4)

	local at = style.build(kit)
	local lamp, light = beacon(folder, frame * at, (frame * Vector3.new(0, TALL + 0.8, 0)).Y)
	local vent = kit.box("HideVent", -8, TALL + 0.8, 2, 3.4, 1.2, 3.4, STEEL, M.Metal)
	for _, cover in info.covers do
		local place = CFrame.new(cover.x, TOP + cover.tall / 2, cover.z) * CFrame.Angles(0, math.rad(cover.degrees), 0)
		local ground = place * CFrame.new(0, -cover.tall / 2, 0)
		local block = shaded(part(folder, "HideCover", Vector3.new(cover.wide, cover.tall, cover.deep), place, CONCRETE, M.Concrete))
		local model = Props.place("CoverBlock", folder, ground)
		if model then
			Props.stretch(model, ground, Vector3.new(cover.wide / 8, cover.tall / 5, cover.deep / 1.6))
			Props.hide({ block })
		else
			part(folder, "HideCoverFoot", Vector3.new(cover.wide, 0.7, cover.deep + 0.8), place * CFrame.new(0, 0.35 - cover.tall / 2, 0), DARK, M.Concrete)
		end
	end
	local mast, pieces = buildMast(folder, Vector3.new(info.mast.x, TOP, info.mast.z), frame.Position)
	folder.Parent = parent
	return { windows = kit.windows, shutter = shutter, skin = skin, lamp = lamp, light = light, glow = glow, smoke = puffs(vent), mast = mast, pieces = pieces, top = lamp.Position }
end

-- At a big one there is the machine itself to see, and the same lamp over it.
local function buildBig(parent: Instance, name: string): Made
	local place = MapPlan.PLACES[name]
	local frame = CFrame.new(place.x, TOP, place.z) * CFrame.Angles(0, math.rad(place.degrees), 0)
	local lamp, light = beacon(parent, frame * Vector3.new(14, 30, 9), TOP)
	return { windows = {}, shutter = nil, skin = nil, lamp = lamp, light = light, glow = nil, smoke = nil, mast = nil, pieces = {}, top = lamp.Position }
end

function HideSites.build(parent: Instance)
	table.clear(made)
	shown = nil
	local folder = Instance.new("Folder")
	folder.Name = "HidePlaces"
	folder.Parent = parent
	sky = folder
	for index, site in Search.SITES do
		made[index] = if site.small then buildSmall(folder, HidePlaces.LIST[site.small]) else buildBig(folder, site.part)
	end
	task.spawn(function()
		local isLit = false
		while folder.Parent do
			task.wait(BLINK)
			local one = if shown then made[shown] else nil
			if one and not one.isDark then
				isLit = not isLit
				one.lamp.Color = if isLit then RED else DULL
				one.lamp.Material = if isLit then M.Neon else M.SmoothPlastic
				one.light.Enabled = isLit
			end
		end
	end)
end

local function dress(one: Made, isThere: boolean, isOpen: boolean)
	local isHere = isThere and not one.isDark
	for _, p in one.windows do
		p.Color = if isHere then RED else GLASS
		p.Material = if isHere then M.Neon else M.SmoothPlastic
	end
	if one.glow then
		one.glow.Enabled = isHere
	end
	if one.smoke then
		one.smoke.Enabled = isHere
	end
	if not isHere then
		one.lamp.Color, one.lamp.Material = DULL, M.SmoothPlastic
		one.light.Enabled = false
	end
	local shutter = one.shutter
	if shutter and shutter.CanCollide == isOpen then
		shutter.CanCollide = not isOpen
		shutter.CanQuery = not isOpen
		-- Rolled up under the roof, or down to the floor.
		local tall = if isOpen then 1 else SHUT.Y
		local foot = shutter.CFrame * CFrame.new(0, -shutter.Size.Y / 2, 0)
		if not isOpen then
			foot *= CFrame.new(0, 1 - SHUT.Y, 0)
		end
		local goal = foot * CFrame.new(0, if isOpen then SHUT.Y - 0.5 else SHUT.Y / 2, 0)
		local how = TweenInfo.new(SHUTTER_SECONDS, Enum.EasingStyle.Quad)
		TweenService:Create(shutter, how, { Size = Vector3.new(SHUT.X, tall, SHUT.Z), CFrame = goal }):Play()
		local skin = one.skin
		if skin then
			local by = Vector3.new(1, tall / SHUT.Y, 1)
			TweenService:Create(skin.mesh, how, { Size = skin.size * by, CFrame = goal * (skin.at.Rotation + skin.at.Position * by) }):Play()
		end
	end
end

function HideSites.show(site: number?)
	if #made == 0 or site == shown then
		return
	end
	if shown then
		dress(made[shown], false, false)
	end
	shown = site
	if site then
		dress(made[site], true, false)
	end
end

function HideSites.open(isOpen: boolean)
	if shown and made[shown] then
		dress(made[shown], true, isOpen)
	end
end

function HideSites.beam(from: number, to: number)
	local a, b = made[from], made[to]
	if not a or not b then
		return
	end
	-- Over the roofs and the hills.
	local ends: { Attachment } = {}
	local pieces: { Instance } = {}
	for index, one in { a, b } do
		local p = part(sky, "HideBeam", Vector3.one, CFrame.new(one.top + Vector3.new(0, 1, 0)), RED)
		p.Transparency = 1
		local attachment = Instance.new("Attachment")
		attachment.Position = Vector3.new(0, if index == 1 then 0 else 1, 0)
		attachment.Parent = p
		ends[index] = attachment
		lampOn(p, 60, 8).Enabled = true
		table.insert(pieces, p)
	end
	for index, wide in { 0.8, 4 } do
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = ends[1], ends[2]
		beam.FaceCamera = true
		beam.Segments = 1
		beam.Width0, beam.Width1 = wide, wide
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(if index == 1 then Color3.fromRGB(255, 190, 180) else RED)
		beam.Transparency = NumberSequence.new(if index == 1 then 0 else 0.6)
		beam.Parent = pieces[1]
	end
	task.delay(BEAM_SECONDS, function()
		for _, p in pieces do
			p:Destroy()
		end
	end)
end

-- For TrickSites.luau: what there is of that one of Search.SITES, and dressed again after a
-- change of `isDark`.
function HideSites.of(site: number): Made?
	return made[site]
end
function HideSites.again()
	local one = if shown then made[shown] else nil
	if one then
		dress(one, true, one.shutter ~= nil and not one.shutter.CanCollide)
	end
end

-- `near`: only from there on, in place of what is usual.
function HideSites.isSeen(site: number, near: number?): boolean
	local info = Search.SITES[site]
	local reach = near or (if info.small then Search.SEE_SMALL else Search.SEE_BIG)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			-- Whoever is at home only sees the roofs of it.
			if not MapPlan.isIn({ MapPlan.YARD }, root.Position.X, root.Position.Z) and (root.Position.X - info.x) ^ 2 + (root.Position.Z - info.z) ^ 2 < reach * reach then
				return true
			end
		end
	end
	return false
end

-- THE MAST -------------------------------------------------------------------------------

local function ofSmall(index: number): Made?
	for number, site in Search.SITES do
		if site.small == index then
			return made[number]
		end
	end
	return nil
end

function HideSites.mast(index: number): Mast?
	local one = ofSmall(index)
	if one then
		for _, piece in one.pieces do
			piece.part.CFrame = piece.at
		end
	end
	return if one then one.mast else nil
end

-- `way` is where it falls to.
function HideSites.fell(index: number, way: Vector3)
	local one = ofSmall(index)
	local mast = if one then one.mast else nil
	if not one or not mast then
		return
	end
	local flat = way * Vector3.new(1, 0, 1)
	local to = if flat.Magnitude > 0.1 then flat.Unit else Vector3.xAxis
	local hinge = CFrame.lookAlong(mast.foot, to)
	for _, piece in one.pieces do
		local goal = hinge * CFrame.Angles(math.rad(-84), 0, 0) * hinge:ToObjectSpace(piece.at)
		TweenService:Create(piece.part, TweenInfo.new(1, Enum.EasingStyle.Bounce), { CFrame = goal }):Play()
	end
end

return HideSites
