--!nocheck
-- What is in a pretend Workspace, as rows for board.py and rooms.py: every part, every
-- light and every picture painted on a part. Used by gear.luau.

local roblox = require("@lune/roblox")
local Enum = roblox.Enum

local Collect = {}

local function rgb255(color)
	return { math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255) }
end
local function flatten(top, w0, h0)
	local list = {}
	local function walk(inst, x, y, w, h, clip)
		if inst:IsA("GuiObject") then
			if inst.Visible == false then
				return
			end
			local size, position, anchor = inst.Size, inst.Position, inst.AnchorPoint
			local iw, ih = size.X.Scale * w + size.X.Offset, size.Y.Scale * h + size.Y.Offset
			x += (if position then position.X.Scale * w + position.X.Offset else 0) - (if anchor then anchor.X * iw else 0)
			y += (if position then position.Y.Scale * h + position.Y.Offset else 0) - (if anchor then anchor.Y * ih else 0)
			w, h = iw, ih
			local item = { x = x, y = y, w = w, h = h, rot = inst.Rotation or 0, a = 1 - (inst.BackgroundTransparency or 0), clip = clip }
			item.color = rgb255(inst.BackgroundColor3 or roblox.Color3.new(1, 1, 1))
			local corner = inst:FindFirstChildOfClass("UICorner")
			item.radius = if corner then corner.CornerRadius.Offset + corner.CornerRadius.Scale * math.min(w, h) else 0
			local stroke = inst:FindFirstChildOfClass("UIStroke")
			if stroke and stroke.Transparency < 1 and stroke.Enabled ~= false then
				item.stroke = { color = rgb255(stroke.Color), a = 1 - stroke.Transparency, w = stroke.Thickness }
			end
			local fade = inst:FindFirstChildOfClass("UIGradient")
			if fade then
				item.turn = fade.Rotation or 0
				if fade.Transparency then
					item.fade = {}
					for _, key in fade.Transparency.Keypoints do
						table.insert(item.fade, { key.Time, 1 - key.Value })
					end
				end
				if fade.Color then
					item.tint = {}
					for _, key in fade.Color.Keypoints do
						table.insert(item.tint, { key.Time, rgb255(key.Value) })
					end
				end
			end
			if inst.Text and inst.Text ~= "" then
				item.text, item.size, item.ink = inst.Text, if inst.TextScaled then math.min(100, math.floor(h)) else inst.TextSize or 14, rgb255(inst.TextColor3)
				item.ta = 1 - (inst.TextTransparency or 0)
				item.alignX = if inst.TextXAlignment then inst.TextXAlignment.Name else "Center"
				item.alignY = if inst.TextYAlignment then inst.TextYAlignment.Name else "Center"
				item.wrap, item.fit = inst.TextWrapped == true, inst.TextScaled == true
				item.isWall = inst.FontFace ~= nil and string.find(tostring(inst.FontFace.Family), "BuilderSans") ~= nil
				item.isMedium = inst.FontFace ~= nil and string.find(tostring(inst.FontFace.Weight), "Medium") ~= nil
			end
			table.insert(list, item)
			if inst.ClipsDescendants then
				clip = { x, y, x + w, y + h }
			end
		end
		local children = {}
		for index, child in inst:GetChildren() do
			if child:IsA("GuiObject") or child.ClassName == "Path2D" then
				table.insert(children, { child, index })
			end
		end
		table.sort(children, function(a, b)
			local za, zb = a[1].ZIndex or 1, b[1].ZIndex or 1
			return if za ~= zb then za < zb else a[2] < b[2]
		end)
		for _, pair in children do
			local child = pair[1]
			if child.ClassName ~= "Path2D" then
				walk(child, x, y, w, h, clip)
			elseif child.Visible ~= false then
				local points = {}
				for _, point in child:GetControlPoints() do
					table.insert(points, x + point.Position.X.Offset)
					table.insert(points, y + point.Position.Y.Offset)
				end
				table.insert(list, { path = points, wide = child.Thickness or 1, ink = rgb255(child.Color3), pa = 1 - (child.Transparency or 0), clip = clip })
			end
		end
	end
	walk(top, 0, 0, w0, h0, nil)
	return list
end

local ACROSS = { Front = "X", Back = "X", Left = "Z", Right = "Z", Top = "X", Bottom = "X" }
local UPWARD = { Front = "Y", Back = "Y", Left = "Y", Right = "Y", Top = "Z", Bottom = "Z" }

local function rgb(color)
	return { color.R, color.G, color.B }
end

-- `extra` are screens that are not on their part, `skip` says what to leave out.
function Collect.all(root, extra, skip)
	local guis, parts, lights = {}, {}, {}
	local function paint(item)
		local on = item.Adornee or item.Parent
		if item.Enabled ~= false and on and on.Size and not (skip and skip(on)) then
			local face = if item.Face then item.Face.Name else "Front"
			local w, h = on.Size[ACROSS[face]] * (item.PixelsPerStud or 50), on.Size[UPWARD[face]] * (item.PixelsPerStud or 50)
			if item.CanvasSize and item.SizingMode == Enum.SurfaceGuiSizingMode.FixedSize then
				w, h = item.CanvasSize.X, item.CanvasSize.Y
			end
			table.insert(guis, { name = item.Name, face = face, w = w, h = h, size = { on.Size.X, on.Size.Y, on.Size.Z }, at = { on.CFrame:GetComponents() }, items = flatten(item, w, h) })
		end
	end
	for _, item in extra or {} do
		if item.ClassName == "SurfaceGui" then
			paint(item)
		end
	end
	for _, item in root:GetDescendants() do
		if item.ClassName == "SurfaceGui" then
			paint(item)
		elseif item:IsA("BasePart") and (item.Transparency or 0) < 0.99 and item.Size and not (skip and skip(item)) then
			table.insert(parts, {
				name = item.Name, class = item.ClassName, shape = if item.Shape then item.Shape.Name else nil, mesh = item.MeshId,
				size = { item.Size.X, item.Size.Y, item.Size.Z }, at = { item.CFrame:GetComponents() }, color = rgb(item.Color or roblox.Color3.new(0.6, 0.6, 0.6)),
				material = if item.Material then item.Material.Name else "SmoothPlastic", clear = item.Transparency or 0,
			})
		elseif item:IsA("Light") and item.Enabled ~= false and item.Parent and item.Parent:IsA("BasePart") and not (skip and skip(item.Parent)) then
			table.insert(lights, {
				class = item.ClassName, face = if item.Face then item.Face.Name else nil, angle = item.Angle, range = item.Range or 8, brightness = item.Brightness or 1,
				color = rgb(item.Color or roblox.Color3.new(1, 1, 1)), size = { item.Parent.Size.X, item.Parent.Size.Y, item.Parent.Size.Z }, at = { item.Parent.CFrame:GetComponents() },
			})
		end
	end
	return { parts = parts, lights = lights, guis = guis }
end

return Collect
