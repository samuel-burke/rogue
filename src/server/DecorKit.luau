--!strict
-- Building blocks for the set dressing. Every part is named "Decor..." so it
-- cannot shadow a part that the game looks up.

local Kit = {}

-- Mid greys and blue-greys only: anything near black disappears, above all
-- under the red of an attack.
Kit.TRIM = Color3.fromRGB(100, 115, 136)
Kit.DARK = Color3.fromRGB(74, 85, 104)
Kit.BLACK = Color3.fromRGB(48, 55, 70)
Kit.METAL = Color3.fromRGB(134, 150, 170)
Kit.PALE = Color3.fromRGB(165, 180, 198)
-- Neon gives off no light in the world. These are kept dim so the client's
-- blackouts still read as dark.
Kit.GLOW = Color3.fromRGB(48, 98, 128)
Kit.RED_GLOW = Color3.fromRGB(150, 32, 24)
Kit.CABLE = Color3.fromRGB(205, 115, 25)
Kit.HAZARD = Color3.fromRGB(215, 160, 30)

-- Walk-through and shadowless unless made solid.
function Kit.part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = "Decor" .. name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function Kit.box(parent: Instance, name: string, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3): Part
	return Kit.part(parent, name, Vector3.new(sx, sy, sz), CFrame.new(x, y, z), color)
end

function Kit.solid(p: Part): Part
	p.CanCollide = true
	p.CanQuery = true
	p.CanTouch = true
	p.CastShadow = true
	return p
end

function Kit.neon(p: Part): Part
	p.Material = Enum.Material.Neon
	return p
end

function Kit.metal(p: Part): Part
	p.Material = Enum.Material.Metal
	return p
end

-- A round bar running from one point to another.
function Kit.rod(parent: Instance, name: string, from: Vector3, to: Vector3, diameter: number, color: Color3): Part
	local along = to - from
	-- A cylinder's length is its X axis.
	local cframe = CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.rad(90), 0)
	local p = Kit.part(parent, name, Vector3.new(along.Magnitude, diameter, diameter), cframe, color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- A flat-topped round slab standing on a point.
function Kit.disc(parent: Instance, name: string, diameter: number, height: number, bottom: Vector3, color: Color3): Part
	local cframe = CFrame.new(bottom + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local p = Kit.part(parent, name, Vector3.new(height, diameter, diameter), cframe, color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Straight pieces laid around a circle.
function Kit.ring(parent: Instance, name: string, center: Vector3, radius: number, count: number, height: number, width: number, color: Color3)
	-- A little longer than each side, so the corners close.
	local length = 2 * radius * math.tan(math.pi / count) + 0.1
	for index = 1, count do
		local angle = (index - 1) / count * math.pi * 2
		local cframe = CFrame.new(center) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, radius)
		Kit.part(parent, name, Vector3.new(length, height, width), cframe, color)
	end
end

function Kit.light(parent: Instance, range: number, brightness: number, color: Color3)
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	light.Shadows = false
	light.Parent = parent
end

-- A picture painted on one face, for detail that would cost many parts.
function Kit.face(target: BasePart, face: Enum.NormalId, pixelsPerStud: number, lightInfluence: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixelsPerStud
	gui.LightInfluence = lightInfluence
	gui.MaxDistance = 600
	gui.Parent = target
	return gui
end

function Kit.rect(parent: Instance, x: number, y: number, w: number, h: number, color: Color3)
	local f = Instance.new("Frame")
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = parent
end

return Kit
