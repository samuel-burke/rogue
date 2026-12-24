--!nocheck
-- The hall in the middle of a hunt with everything its screens show, drawn from
-- the game's own code in a pretend Roblox. board.py paints the screens and
-- rooms.py puts them in the room:
--
--   lune run tools/preview/board /tmp/b/found.json [start, found, strike or later]
--   python3 tools/preview/board.py /tmp/b/found.json
--   python tools/preview/rooms.py -- /tmp/b/found.json /tmp/b/found [shot,shot] plain
--
-- With ROGUE_WIDE=1 for the new map, as the joined version has it.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")

local V, CF, Enum = roblox.Vector3.new, roblox.CFrame, roblox.Enum
local out, moment = process.args[1], process.args[2] or "found"
local world = Pretend.new(".")

world.stubs["src/server/Hazards"] = { force = function() end }
world.stubs["src/server/Ranks"] = { cleared = function() end }
world.stubs["src/server/Upgrades"] = { has = function()
	return false
end }
local workspace = world.services.Workspace
local floor = world.new("Part", "Floor")
floor.Size, floor.CFrame, floor.Parent = V(84, 1, 68), CF.new(0, -0.5, 0), workspace
floor.Color, floor.Material, floor.Transparency = roblox.Color3.fromRGB(94, 95, 92), Enum.Material.Concrete, 0

world.useModels("Props")
local room = world.load("src/server/Room").build()
world.load("src/server/WaterRoom").build(room)
world.load("src/server/Decor").build(room)
world.load("src/server/SystemsDecor").build(room)
world.load("src/server/StationDecor").build(room)
local round = world.new("Folder", "Round")
round.Parent = world.services.ReplicatedStorage
world.load("src/server/Crisis").build(room, round)

-- THE ROUND ------------------------------------------------------------------

local me = world.addPlayer("Me", 1)
world.localPlayer = me
rawget(world.services.Players, "_").props.LocalPlayer = me
local camera = world.new("Camera", "Camera")
camera.CFrame = CF.new(0, 9, 24)
camera.ViewportSize = roblox.Vector2.new(1440, 810)
rawget(workspace, "_").props.CurrentCamera = camera
for _, name in { "RequestBlock", "RequestAntenna", "RequestCut", "RequestStall", "HuntAnswer" } do
	world.new("RemoteEvent", name).Parent = round
end
local HUNTS = {
	start = { stage = "Hold", trace = 2, most = 12, ready = 0, out = {}, plugs = { "HANDS", "EYES", "VOICE" }, pulled = {} },
	found = { stage = "Hold", trace = 9, most = 12, ready = 2, place = "DEPOT", out = { "STATION", "PLANT" }, plugs = { "HANDS", "EYES", "VOICE" }, pulled = {} },
	strike = { stage = "Strike", trace = 9, most = 12, ready = 2, place = "STATION", out = { "DEPOT" }, plugs = { "HANDS", "EYES", "VOICE" }, pulled = { "EYES" } },
	later = { stage = "Hold", trace = 5, most = 8, ready = 1, place = "PLANT", out = { "DEPOT" }, plugs = { "HANDS", "VOICE" }, pulled = {} },
}
local set = {
	State = "Assault", Phase = 2, EndsAt = world.clock + 402, Integrity = 87, Station = "BASE", Brief = "", Screens = "{}", Answer = "",
	Broken = "[]", WrongBlocks = 0, Choices = "[]", Blocked = "[]", Directory = "[]", OrderResult = "", OrderTarget = "", OrderLine = "", Cut = "[]",
	Outcome = "", Solution = "", EonLine = "", EonLive = false, LastGame = "", Wins = 0, Losses = 0, LastWave = false, Owned = "[]", Crises = "[]",
	Hunt = serde.encode("json", HUNTS[moment]),
	HuntBoard = serde.encode("json", { word = "HARBOR", names = { "REYES", "HOLT" }, shift = 1 }),
}
-- Any attribute, by name: the pretend one only has them one at a time.
rawget(round, "_").props.AttributeChanged = { Connect = function() end }
for name, value in set do
	round:SetAttribute(name, value)
end

local gui = me.PlayerGui
world.stubs["src/client/Sounds"] = { play = function() end }
world.stubs["src/client/PhaseHud"] = {
	follow = function() end,
	reserve = function() end,
	row = function()
		return 0, 1, false
	end,
	origin = function()
		return roblox.Vector2.new(0, 0)
	end,
	rect = function() end,
}
local ui = rawget(world.services.UserInputService, "_").props
ui.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
world.load("src/client/Screens").start(room, round)
local StarterGui = world.new("StarterGui", "StarterGui")
rawget(StarterGui, "_").props.SetCoreGuiEnabled = function() end
world.services.StarterGui = StarterGui
world.load("src/server/HuntTable").setup(room, round)
world.load("src/client/HuntHud").start(round)
world.run(3)

-- WHAT IS SEEN ------------------------------------------------------------------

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
local guis = {}
local all = gui:GetChildren()
-- And what the server painted straight onto a part.
for _, item in workspace:GetDescendants() do
	if item.ClassName == "SurfaceGui" then
		table.insert(all, item)
	end
end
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

local function rgb(color)
	return { color.R, color.G, color.B }
end
local parts, lights = {}, {}
for _, item in workspace:GetDescendants() do
	if item:IsA("BasePart") and (item.Transparency or 0) < 0.99 and item.Size then
		table.insert(parts, {
			name = item.Name, class = item.ClassName, shape = if item.Shape then item.Shape.Name else nil, mesh = item.MeshId,
			size = { item.Size.X, item.Size.Y, item.Size.Z }, at = { item.CFrame:GetComponents() }, color = rgb(item.Color or roblox.Color3.new(0.6, 0.6, 0.6)),
			material = if item.Material then item.Material.Name else "SmoothPlastic", clear = item.Transparency or 0,
		})
	elseif item:IsA("Light") and item.Enabled ~= false and item.Parent and item.Parent:IsA("BasePart") then
		table.insert(lights, {
			class = item.ClassName, face = if item.Face then item.Face.Name else nil, angle = item.Angle, range = item.Range or 8, brightness = item.Brightness or 1,
			color = rgb(item.Color or roblox.Color3.new(1, 1, 1)), size = { item.Parent.Size.X, item.Parent.Size.Y, item.Parent.Size.Z }, at = { item.Parent.CFrame:GetComponents() },
		})
	end
end
-- Eye height, from where people stand: at the door, at the table, at a console.
local shots = {
	power = { { -17, 7, 21 }, { -20, 4.6, 5 }, 21, 0.35, 0.7 },
	water = { { -22, 7, 4 }, { -29, 4.6, -11 }, 21, 0.35, 0.7 },
	food = { { 17, 7, 21 }, { 20, 4.6, 5 }, 21, 0.35, 0.7 },
	aviation = { { 15, 7, 3 }, { 21, 4.6, -13 }, 21, 0.35, 0.7 },
	silos = { { 4, 6.6, -10 }, { 0, 5, -27 }, 22, 0.35, 0.7 },
	door = { { 3, 7, 26 }, { 0, 8.6, -10 }, 19, 0.35, 0.7 },
	fuses = { { 34, 6.5, 12 }, { 2, 8.5, -14 }, 20, 0.35, 0.7 },
	near = { { 0, 10.5, -6.5 }, { 0, 11.5, -33 }, 17, 0.35, 0.7 },
	table = { { 0, 9, 11 }, { 0, 6, -6 }, 20, 0.35, 0.7 },
}
fs.writeFile(out, serde.encode("json", { parts = parts, lights = lights, guis = guis, shots = shots }))
print(#parts, "parts", #lights, "lights", #guis, "screens")
