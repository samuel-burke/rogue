--!strict
-- What stands around the box for the ways of shared/PlugMore.luau: breakers and their meter,
-- a laser and its mirrors, a core behind shutters. Built once, as the box unfolds.
-- client/PlugMoreFx.luau moves all of it, on every screen by itself.
--
-- Each thing is a model of its own (Props, from assets/eon). Until that is uploaded, parts
-- of the same size stand there in its place.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlugMore = require(ReplicatedStorage.Shared.PlugMore)
local Props = require(script.Parent.Props)

local PlugMoreGear = {}

-- What a prompt says it is for.
PlugMoreGear.ABOUT = { Breakers = "BREAKER", Mirrors = "MIRROR" } :: { [string]: string }

local STEEL = Color3.fromRGB(96, 102, 110)
local DARK = Color3.fromRGB(38, 40, 44)
local PAINT = Color3.fromRGB(88, 96, 78)
local DEAD = Color3.fromRGB(20, 21, 24)
local STENCIL = Color3.fromRGB(214, 206, 186)
local RED = Color3.fromRGB(255, 52, 34)
local PALE = Color3.fromRGB(226, 238, 255)
local GLASS = Color3.fromRGB(176, 206, 226)
local FONT = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local OUT = CFrame.Angles(0, math.rad(90), 0)
local ROOF = 8.72

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or Enum.Material.Metal
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function round(p: Part): Part
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function solid(p: Part): Part
	p.CanCollide = true
	p.CanQuery = true
	return p
end

local function write(plate: BasePart, name: string, text: string, size: number, color: Color3, glow: number): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 1 - glow
	gui.Parent = plate
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = FONT
	label.TextSize = size
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	return label
end

-- BREAKERS ------------------------------------------------------------------------------------

PlugMoreGear.FACE = Vector3.new(3.5, 2.1, 0.12) -- of the meter
local function buildMeter(parent: Instance, frame: CFrame)
	local at = frame * CFrame.new(PlugMore.METER_AT)
	local face = PlugMoreGear.FACE
	local case = part(parent, "MeterCase", Vector3.new(face.X + 0.4, face.Y + 0.4, 0.8), at * CFrame.new(0, 0, 0.3), DARK)
	local feet = part(parent, "MeterFeet", Vector3.new(2.2, 0.5, 0.9), at * CFrame.new(0, -face.Y / 2 - 0.25, 0.4), STEEL)
	Props.stand("EonMeter", parent, at, { case, feet })
	local plate = part(parent, "MeterFace", face, at * CFrame.new(0, 0, -0.06), Color3.fromRGB(24, 25, 27), Enum.Material.SmoothPlastic)
	plate.CastShadow = false
	-- Ticks along the arc. client/PlugMoreFx.luau has the needle and the red line.
	local pivot = Vector3.new(0, -face.Y * 0.3, -0.19)
	for index = 0, 10 do
		local turn = CFrame.Angles(0, 0, math.rad(PlugMore.NEEDLE * (1 - index / 5)))
		local isBig = index % 5 == 0
		part(parent, "Tick", Vector3.new(0.05, if isBig then 0.26 else 0.15, 0.03), at * CFrame.new(pivot) * turn * CFrame.new(0, PlugMore.NEEDLE_LONG + 0.12, 0), STENCIL, Enum.Material.SmoothPlastic)
	end
	part(parent, "Mark", Vector3.new(0.1, 0.5, 0.05), at, RED, Enum.Material.Neon)
	part(parent, "Needle", Vector3.new(0.07, PlugMore.NEEDLE_LONG, 0.05), at, PALE, Enum.Material.Neon)
	round(part(parent, "Pin", Vector3.new(0.12, 0.26, 0.26), at * CFrame.new(pivot) * OUT, STEEL))
	local now = part(parent, "Reads", Vector3.new(1.1, 0.5, 0.05), at * CFrame.new(1.05, -face.Y * 0.3, -0.2), DEAD, Enum.Material.SmoothPlastic)
	write(now, "Gui", "0", 26, PALE, 1)
	local goal = part(parent, "Rated", Vector3.new(1.1, 0.5, 0.05), at * CFrame.new(-1.05, -face.Y * 0.3, -0.2), DEAD, Enum.Material.SmoothPlastic)
	write(goal, "Gui", "0", 26, RED, 1)
end

-- One breaker in a bay of its own. Two or three next to each other make a switchboard.
local BAY = 1.7
local function buildBreaker(parent: Instance, frame: CFrame, gear: any, index: number, amps: number): BasePart
	local at = frame * CFrame.new(gear.at)
	local ground = -gear.at.Y
	local bay = solid(part(parent, "Panel", Vector3.new(BAY, 3.5, 0.5), at * CFrame.new(0, -0.2, 0.35), PAINT))
	local hood = part(parent, "PanelHood", Vector3.new(BAY, 0.16, 0.9), at * CFrame.new(0, 1.6, 0.2), DARK)
	local foot = part(parent, "PanelFoot", Vector3.new(BAY, 0.2, 1.1), at * CFrame.new(0, ground + 0.1, 0.35), STEEL, Enum.Material.DiamondPlate)
	local leg = part(parent, "PanelLeg", Vector3.new(1.3, 1.3, 0.3), at * CFrame.new(0, ground + 0.7, 0.35), DARK)
	local case = part(parent, "BreakerCase", Vector3.new(1.15, 1.6, 0.35), at * CFrame.new(0, 0.3, 0), DARK, Enum.Material.SmoothPlastic)
	local slot = part(parent, "BreakerSlot", Vector3.new(0.5, 1.1, 0.05), at * CFrame.new(0, 0.33, -0.19), DEAD, Enum.Material.SmoothPlastic)
	Props.stand("EonBreaker", parent, at, { bay, hood, foot, leg, case, slot })
	local lamp = part(parent, `Lamp{index}`, Vector3.new(0.84, 0.11, 0.06), at * CFrame.new(0, 1.36, -0.17), DEAD, Enum.Material.SmoothPlastic)
	lamp.CastShadow = false
	local plate = part(parent, "BreakerPlate", Vector3.new(1.22, 0.76, 0.05), at * CFrame.new(0, -1.05, -0.055), STENCIL, Enum.Material.SmoothPlastic)
	write(plate, "Gui", tostring(amps), 40, DEAD, 0.35)
	if math.abs(gear.at.X) < 4 then
		-- And over to the box.
		local side = math.sign(gear.at.X)
		round(part(parent, "PanelPipe", Vector3.new(0.7, 0.4, 0.4), frame * CFrame.new(side * 2.6, 3.9, -1.3), STEEL))
	end
	-- The client throws it up and down. It is what the prompt hangs on.
	return Props.swap("EonHandle", part(parent, `Handle{index}`, Vector3.new(0.42, 0.55, 0.62), at * CFrame.new(0, 0, -0.42), STEEL))
end

-- MIRRORS ------------------------------------------------------------------------------------

local function buildLaser(parent: Instance, frame: CFrame, more: any)
	local at = frame * CFrame.new(more.from * more.gap, PlugMore.BEAM_HIGH, -1.4)
	local foot = part(parent, "LaserFoot", Vector3.new(1.8, 0.2, 1.8), at * CFrame.new(0, -2.9, 0.4), STEEL, Enum.Material.DiamondPlate)
	local post = solid(part(parent, "LaserPost", Vector3.new(0.9, 2.3, 0.9), at * CFrame.new(0, -1.7, 0.4), DARK))
	local case = solid(part(parent, "LaserCase", Vector3.new(1.3, 1.3, 2.2), at * CFrame.new(0, 0, 0.5), PAINT))
	local nose = round(part(parent, "LaserNose", Vector3.new(0.7, 0.95, 0.95), at * CFrame.new(0, 0, -0.8) * OUT, DARK))
	Props.stand("EonLaser", parent, at, { foot, post, case, nose })
	round(part(parent, "LaserLens", Vector3.new(0.16, 0.6, 0.6), at * CFrame.new(0, 0, -1.14) * OUT, DEAD, Enum.Material.SmoothPlastic))
	-- Its power comes out of the box.
	local a, b = at * Vector3.new(0, -0.4, 1.2), frame * Vector3.new(more.from * 2.3, 2, 0.4)
	round(part(parent, "LaserPipe", Vector3.new((b - a).Magnitude, 0.36, 0.36), CFrame.lookAt((a + b) / 2, b) * OUT, DEAD, Enum.Material.SmoothPlastic))
end

local function buildMirror(parent: Instance, frame: CFrame, gear: any, index: number): BasePart
	local at = frame * CFrame.new(gear.at)
	local foot = round(part(parent, "MirrorFoot", Vector3.new(0.2, 2, 2), at * CFrame.new(0, 0.1, 0) * UPRIGHT, STEEL, Enum.Material.DiamondPlate))
	local post = solid(round(part(parent, "MirrorPost", Vector3.new(1.9, 0.7, 0.7), at * CFrame.new(0, 1.1, 0) * UPRIGHT, DARK)))
	Props.stand("EonMirror", parent, at, { foot, post })
	-- What turns: a frame, and glass on both sides of it. The client turns both.
	Props.swap("EonMirrorHead", part(parent, `Head{index}`, Vector3.new(2.7, 2.3, 0.44), at * CFrame.new(0, PlugMore.BEAM_HIGH - 0.2, 0), DARK))
	local glass = part(parent, `Glass{index}`, Vector3.new(2.28, 1.48, 0.47), at * CFrame.new(0, PlugMore.BEAM_HIGH, 0), GLASS, Enum.Material.Glass)
	glass.Reflectance = 0.45
	return glass
end

-- THE CORE --------------------------------------------------------------------------------------

PlugMoreGear.PLATES = 9 -- for each shutter
local function buildCore(parent: Instance, frame: CFrame, more: any): (Model, BasePart)
	local at = frame * CFrame.new(PlugMore.CORE_AT)
	local foot = round(part(parent, "CoreFoot", Vector3.new(0.3, 4.7, 4.7), at * CFrame.new(0, ROOF + 0.1 - PlugMore.CORE_AT.Y, 0) * UPRIGHT, DARK, Enum.Material.DiamondPlate))
	local cap = round(part(parent, "CoreCap", Vector3.new(0.3, 4.5, 4.5), at * CFrame.new(0, 1.62, 0) * UPRIGHT, PAINT))
	local knob = round(part(parent, "CoreKnob", Vector3.new(0.5, 1.6, 1.6), at * CFrame.new(0, 1.95, 0) * UPRIGHT, DARK))
	local rod = round(part(parent, "CoreRod", Vector3.new(3.2, 0.5, 0.5), at * CFrame.new(0, 0.1, 0) * UPRIGHT, STEEL))
	Props.stand("EonShutter", parent, at, { foot, cap, knob, rod })
	local model = Instance.new("Model")
	model.Name = "CoreTarget"
	local body = part(model, "Core", Vector3.new(1.7, 1.7, 1.7), at, RED, Enum.Material.Neon)
	body.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Name = "CoreLight"
	light.Color = RED
	light.Range = 14
	light.Brightness = 2
	light.Shadows = true -- it comes out of the slit
	light.Parent = body
	model.PrimaryPart = body
	model.Parent = parent
	for ring in more.slits do
		for index = 1, PlugMoreGear.PLATES do
			Props.swap("EonShutterPlate", part(parent, `Shut{ring}_{index}`, Vector3.new(1.24, 2.7, 0.24), at, if ring == 1 then PAINT else STEEL))
		end
	end
	return model, body
end

-- The model and the part of one piece of gear, as PlugBoxes.luau wants it. Nil for a way
-- that is not one of these.
function PlugMoreGear.build(parent: Instance, frame: CFrame, fight: any, gear: any, order: number): (Model?, BasePart?)
	local more = fight.more
	if fight.way == "Breakers" then
		if order == 1 then
			buildMeter(parent, frame)
		end
		return nil, buildBreaker(parent, frame, gear, order, more.amps[order])
	elseif fight.way == "Mirrors" then
		if order == 1 then
			buildLaser(parent, frame, more)
		end
		return nil, buildMirror(parent, frame, gear, order)
	elseif fight.way == "Shutters" then
		return buildCore(parent, frame, more)
	end
	return nil, nil
end

return PlugMoreGear
