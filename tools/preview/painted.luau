--!nocheck
-- Every SurfaceGui in the pretend world as a flat list of boxes and words, for
-- board.py to paint and rooms.py to hang on its part. Used by board.luau and world.luau.

local roblox = require("@lune/roblox")
local Enum = roblox.Enum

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
				item.text, item.size, item.ink = inst.Text, inst.TextSize or 14, rgb255(inst.TextColor3)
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

return function(all)
	local guis = {}
	for _, item in all do
		local on = item.Adornee or item.Parent
		if item.ClassName == "SurfaceGui" and item.Enabled ~= false and on and on.Size then
			local face = if item.Face then item.Face.Name else "Front"
			local w, h = on.Size[ACROSS[face]] * (item.PixelsPerStud or 50), on.Size[UPWARD[face]] * (item.PixelsPerStud or 50)
			if item.CanvasSize and item.SizingMode == Enum.SurfaceGuiSizingMode.FixedSize then
				w, h = item.CanvasSize.X, item.CanvasSize.Y
			end
			table.insert(guis, { name = item.Name, face = face, w = w, h = h, size = { on.Size.X, on.Size.Y, on.Size.Z }, at = { on.CFrame:GetComponents() }, items = flatten(item, w, h) })
		end
	end
	return guis
end
