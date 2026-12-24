--!strict
-- The shared look of the base's screens: colours, type and small building blocks.
-- Nothing here runs every frame.

local Players = game:GetService("Players")

local Kit = {}

Kit.WHITE = Color3.fromRGB(225, 242, 255)
Kit.DIM = Color3.fromRGB(100, 140, 170)
Kit.CYAN = Color3.fromRGB(90, 217, 255)
Kit.AMBER = Color3.fromRGB(255, 180, 70)
Kit.RED = Color3.fromRGB(255, 60, 45)
Kit.GREEN = Color3.fromRGB(90, 255, 155)
Kit.INK = Color3.fromRGB(10, 10, 12)
Kit.ROW = Color3.fromRGB(14, 30, 42)
Kit.BACK = Color3.fromRGB(3, 8, 12)

-- Change it here for every screen. Not Builder Sans or Gotham: those are the letters of
-- Roblox's own menus, and a screen written in them reads as Roblox. This one is on
-- instrument panels and road works everywhere. It is a little narrower, so whatever
-- fitted still fits.
local FAMILY = "rbxasset://fonts/families/RobotoCondensed.json"
Kit.BOLD = Font.new(FAMILY, Enum.FontWeight.Bold)
Kit.MEDIUM = Font.new(FAMILY, Enum.FontWeight.Medium)
Kit.PRINT = Kit.MEDIUM -- small print on a working screen
-- The big wall keeps the letters Samuel picked it with (Dec 24).
Kit.WALL = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

-- One flat screen. Positions and sizes inside it are in pixels.
function Kit.screen(target: BasePart, pixelsPerStud: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = target.Name .. "Gui"
	gui.Adornee = target
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixelsPerStud
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

function Kit.frame(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

-- An invisible holder, for showing and hiding or layering a group.
function Kit.layer(parent: Instance, w: number, h: number, zindex: number?): Frame
	local f = Kit.frame(parent, 0, 0, w, h, Kit.BACK, 1)
	f.ZIndex = zindex or 1
	return f
end

-- The screen's backing, with a soft top to bottom fade.
function Kit.backing(parent: Instance, w: number, h: number): Frame
	local f = Kit.frame(parent, 0, 0, w, h, Color3.new(1, 1, 1))
	local fade = Instance.new("UIGradient")
	fade.Rotation = 90
	fade.Color = ColorSequence.new(Color3.fromRGB(8, 20, 30), Color3.fromRGB(2, 5, 8))
	fade.Parent = f
	return f
end

function Kit.grid(parent: Instance, w: number, h: number, pitch: number, color: Color3)
	for x = pitch, w - 1, pitch do
		Kit.frame(parent, x, 0, 1, h, color, 0.9)
	end
	for y = pitch, h - 1, pitch do
		Kit.frame(parent, 0, y, w, 1, color, 0.9)
	end
end

function Kit.text(parent: Instance, x: number, y: number, w: number, h: number, size: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromOffset(x, y)
	label.Size = UDim2.fromOffset(w, h)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.FontFace = Kit.BOLD
	label.TextSize = size
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.Text = ""
	label.Parent = parent
	return label
end

function Kit.centered(parent: Instance, x: number, y: number, w: number, h: number, size: number, color: Color3): TextLabel
	local label = Kit.text(parent, x, y, w, h, size, color)
	label.TextXAlignment = Enum.TextXAlignment.Center
	return label
end

-- Shrinks long messages until the whole text fits its box.
function Kit.fit(label: TextLabel)
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = label.TextSize
	limit.MinTextSize = 8
	limit.Parent = label
	label.TextScaled = true
end

function Kit.stroke(target: GuiObject, color: Color3, transparency: number?, thickness: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color
	s.Transparency = transparency or 0
	s.Thickness = thickness or 1
	s.Parent = target
	return s
end

export type Header = { bar: Frame, title: TextLabel, time: TextLabel }

-- A solid title bar with room for a countdown on the right.
function Kit.header(parent: Instance, w: number, h: number, size: number): Header
	local bar = Kit.frame(parent, 0, 0, w, h, Kit.DIM)
	local fade = Instance.new("UIGradient")
	fade.Rotation = 90
	fade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(215, 215, 215))
	fade.Parent = bar
	local title = Kit.text(bar, 14, 0, w - 130, h, size, Kit.INK)
	Kit.fit(title)
	local time = Kit.text(bar, w - 114, 0, 100, h, size + 2, Kit.INK)
	time.TextXAlignment = Enum.TextXAlignment.Right
	return { bar = bar, title = title, time = time }
end

function Kit.button(parent: Instance, x: number, y: number, w: number, h: number, size: number, onPress: () -> ()): (TextButton, UIStroke)
	local b = Instance.new("TextButton")
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = Kit.ROW
	b.BackgroundTransparency = 0.2
	b.BorderSizePixel = 0
	b.FontFace = Kit.BOLD
	b.TextSize = size
	b.TextColor3 = Kit.WHITE
	b.Text = ""
	b.ZIndex = 3
	b.Parent = parent
	b.Activated:Connect(onPress)
	return b, Kit.stroke(b, Kit.CYAN, 0.45)
end

local PATH_MOST = 100 -- points: Roblox draws nothing at all of a longer Path2D

-- A thin line through x, y pairs. A long one is more than one Path2D, end to end; the
-- first is given back.
function Kit.path(parent: Instance, points: { number }, color: Color3, thickness: number): Path2D
	if #points > PATH_MOST * 2 then
		local first = Kit.path(parent, table.move(points, 1, PATH_MOST * 2, 1, {}), color, thickness)
		Kit.path(parent, table.move(points, PATH_MOST * 2 - 1, #points, 1, {}), color, thickness)
		return first
	end
	local controls = table.create(#points // 2)
	for index = 1, #points, 2 do
		table.insert(controls, Path2DControlPoint.new(UDim2.fromOffset(points[index], points[index + 1])))
	end
	local path = Instance.new("Path2D")
	path.Color3 = color
	path.Thickness = thickness
	path:SetControlPoints(controls)
	path.Parent = parent
	return path
end

return Kit
