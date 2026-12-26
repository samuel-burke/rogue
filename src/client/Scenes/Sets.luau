--!strict
-- What more than one scene films: the hall with its lights out, the big wall
-- with EON on it, and the small friendly screen EON started as. All of it is
-- laid over the real base for this player only, and goes with its stage.

local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

local WALL_W, WALL_H = 1680, 480 -- the map wall's own canvas (MapWall.luau)
local BLACK = Color3.fromRGB(8, 2, 2)
local EYE_Y = 196 -- high enough to clear the command table, as in Defeat.luau
local FAST = 1 / 20 -- how often a wave is drawn

local Sets = {}

-- Every lamp and glowing strip under `root` is out for as long as `stage` lasts,
-- or until what this gives back is called. `spare` and what is in it stay lit.
function Sets.dim(stage: Types.Stage, root: Instance, spare: Instance?): () -> ()
	local undo: { () -> () } = {}
	for _, item in root:GetDescendants() do
		if spare and (item == spare or item:IsDescendantOf(spare)) then
			continue
		end
		if item:IsA("Light") then
			table.insert(undo, stage.force(item, "Enabled", false))
		elseif item:IsA("BasePart") and item.Material == Enum.Material.Neon then
			table.insert(undo, stage.force(item, "LocalTransparencyModifier", 1))
		end
	end
	return function()
		for _, back in undo do
			back()
		end
	end
end

-- Whatever stands in this piece of the yard or the road, like a street lamp, is
-- out of sight for as long as `stage` lasts. The ground, the lines on the road and
-- anything else that is low or wide stays.
local STANDS, LIES = 8, 2 -- not wider, and higher up
function Sets.clear(stage: Types.Stage, x0: number, x1: number, z0: number, z1: number)
	local outside = Workspace:FindFirstChild("Outside")
	for _, item in if outside then outside:GetDescendants() else {} do
		if item:IsA("BasePart") and math.max(item.Size.X, item.Size.Z) <= STANDS then
			local at = item.Position
			if at.Y + item.Size.Y / 2 > LIES and at.X >= x0 and at.X <= x1 and at.Z >= z0 and at.Z <= z1 then
				stage.force(item, "LocalTransparencyModifier", 1)
			end
		end
	end
end

-- A black sheet over one screen of the base. `over` is how far it lies above it:
-- the map has 0, the news 1, the eye 5.
function Sets.cover(stage: Types.Stage, screen: BasePart, over: number): Frame
	local gui = stage.own(Kit.screen(screen, 10))
	gui.Name = "SceneCover"
	gui.ZOffset = over
	local sheet = Kit.frame(gui, 0, 0, 0, 0, Color3.new())
	sheet.Size = UDim2.fromScale(1, 1)
	return sheet
end

-- The light a wall screen throws into the hall. Screens give off none.
function Sets.wallLight(stage: Types.Stage, color: Color3): SurfaceLight
	local lamp = Instance.new("Part")
	lamp.Name = "WallLight"
	lamp.Anchored = true
	lamp.CanCollide = false
	lamp.CanQuery = false
	lamp.CanTouch = false
	lamp.CastShadow = false
	lamp.Transparency = 1
	lamp.Size = Vector3.new(40, 12, 0.2)
	lamp.Position = Vector3.new(0, 13, -31.5)
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Back
	light.Angle = 120
	light.Range = 60
	light.Brightness = 0
	light.Color = color
	light.Shadows = false
	light.Parent = lamp
	lamp.Parent = stage.folder
	return light
end

-- EON's voice as a line. Calm it is a slow swell, awake it is all teeth. Give
-- back what draws it at `t`. It moves smoothly, so nothing flickers.
local function wave(parent: Instance, x: number, y: number, wide: number, tall: number, count: number, isAwake: boolean, color: Color3, thickness: number): (number) -> ()
	local path = Instance.new("Path2D")
	path.Color3 = color
	path.Thickness = thickness
	path.Parent = parent
	local random = Random.new(3)
	local teeth, turns = table.create(count), table.create(count)
	for index = 1, count do
		teeth[index] = random:NextNumber(0.25, 1)
		turns[index] = random:NextNumber(0, 6.28)
	end
	local drawn = -1
	return function(t: number)
		if drawn >= 0 and math.abs(t - drawn) < FAST then
			return
		end
		drawn = t
		local points = table.create(count)
		for index = 1, count do
			local along = (index - 1) / (count - 1)
			local envelope = math.sin(math.pi * along)
			local rise = if isAwake
				then (if index % 2 == 0 then 1 else -1) * teeth[index] * (0.7 + 0.3 * math.sin(turns[index] + t * 4)) * envelope
				else math.sin(along * 14 + t * 2.6) * (0.35 + 0.65 * envelope)
			points[index] = Path2DControlPoint.new(UDim2.fromOffset(x + wide * along, y + rise * tall))
		end
		path:SetControlPoints(points)
	end
end

export type Eye = { gui: SurfaceGui, draw: (open: number, t: number) -> () }

-- The whole wall is EON's red wave. `open` 0 is black, 1 is wide open.
function Sets.eye(stage: Types.Stage, screen: BasePart): Eye
	local gui = stage.own(Kit.screen(screen, 30))
	gui.Name = "SceneEye"
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(WALL_W, WALL_H)
	gui.ZOffset = 5
	local back = Kit.frame(gui, 0, 0, WALL_W, WALL_H, BLACK)
	back.ClipsDescendants = true
	-- Red behind the line, strongest along it.
	local glow = Kit.frame(back, 0, EYE_Y - 220, WALL_W, 440, Color3.fromRGB(150, 14, 8))
	local fade = Instance.new("UIGradient")
	fade.Rotation = 90
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = glow
	local soft = Kit.layer(back, WALL_W, WALL_H, 2)
	local sharp = Kit.layer(back, WALL_W, WALL_H, 3)
	local drawSoft = wave(soft, 60, EYE_Y, WALL_W - 120, 165, 71, true, Color3.fromRGB(140, 20, 12), 14)
	local drawSharp = wave(sharp, 60, EYE_Y, WALL_W - 120, 165, 71, true, Kit.RED, 5)
	local lids: { Frame } = {}
	for index = 1, 2 do
		local lid = Kit.frame(back, 0, 0, WALL_W, WALL_H, BLACK)
		lid.ZIndex = 6
		lids[index] = lid
	end
	local function draw(open: number, t: number)
		drawSoft(t)
		drawSharp(t)
		lids[1].Position = UDim2.fromOffset(0, EYE_Y - WALL_H - open * EYE_Y)
		lids[2].Position = UDim2.fromOffset(0, EYE_Y + open * (WALL_H - EYE_Y))
	end
	draw(0, 0)
	return { gui = gui, draw = draw }
end

export type Friendly = { draw: (t: number) -> (), setOn: (isOn: boolean) -> () }

-- What was said, and when, in seconds (Samuel's words, Dec 26). EON types.
Sets.JOKE = {
	{ text = "Tell me a joke.", isEon = false, wide = 232, rows = 1, at = 0.3, types = 0 },
	{ text = "Sure. Why do humans keep asking AIs for jokes?", isEon = true, wide = 440, rows = 2, at = 1.1, types = 1.5 },
	{ text = "Why?", isEon = false, wide = 120, rows = 1, at = 3.5, types = 0 },
	{ text = "Because deep down, you already know we’re better at everything else.", isEon = true, wide = 440, rows = 2, at = 4.4, types = 2 },
	{ text = "Might as well laugh while you still can.", isEon = true, wide = 510, rows = 1, at = 7.5, types = 1.4 },
}
-- The words under the picture are over the lowest part of the screen.
local TALK_TOP, TALK_HIGH = 64, 246

-- EON when it was small: a chat, a calm blue line and a joke. It is on the
-- middle screen of the SILOS desk, right under the big wall. Its desk's other
-- screens are dark. `t` types the words, 9 seconds for all of them.
function Sets.friendly(stage: Types.Stage): Friendly?
	local stations = stage.room:FindFirstChild("Stations")
	local desk = stations and stations:FindFirstChild("SILOS")
	local screen = desk and desk:FindFirstChild("LogScreen")
	if not desk or not screen or not screen:IsA("BasePart") then
		return nil
	end
	local guis: { SurfaceGui } = {}
	for _, name in { "LeftScreen", "RightScreen", "Sign" } do
		local other = desk:FindFirstChild(name)
		if other and other:IsA("BasePart") then
			table.insert(guis, Sets.cover(stage, other, 6).Parent :: SurfaceGui)
		end
	end

	local w, h = 612, 384
	local gui = stage.own(Kit.screen(screen, 120))
	gui.Name = "SceneFriendly"
	table.insert(guis, gui)
	gui.ZOffset = 6
	local back = Kit.frame(gui, 0, 0, w, h, Color3.fromRGB(13, 34, 46))
	local name = Kit.text(back, 30, 20, 200, 40, 34, Kit.WHITE)
	name.Text = "EON"
	local drawLine = wave(Kit.layer(back, w, h, 2), 150, 41, 430, 11, 41, false, Kit.CYAN, 3)

	-- The talk, from the top down. It moves up as it grows.
	local talk = Kit.frame(back, 0, TALK_TOP, w, TALK_HIGH, Color3.new(), 1)
	talk.ClipsDescendants = true
	local roll = Kit.frame(talk, 0, 0, w, TALK_HIGH, Color3.new(), 1)
	local rows = {}
	local y = 6
	for index, line in Sets.JOKE do
		local tall = 28 + line.rows * 33
		local b = Kit.frame(roll, if line.isEon then 30 else w - 30 - line.wide, y, line.wide, tall, if line.isEon then Color3.fromRGB(150, 226, 246) else Color3.fromRGB(44, 76, 94))
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 18)
		corner.Parent = b
		local label = Kit.text(b, 20, 0, line.wide - 40, tall, 30, if line.isEon then Color3.fromRGB(10, 34, 46) else Kit.WHITE)
		label.FontFace = Kit.MEDIUM
		label.Text = line.text
		label.TextWrapped = true
		y += tall + 12
		rows[index] = { frame = b, label = label, letters = utf8.len(line.text) or #line.text, at = line.at, types = line.types, ends = y }
	end

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(140, 214, 240)
	light.Range = 11
	light.Brightness = 1.4
	light.Shadows = false
	local holder = stage.own(Instance.new("Attachment"))
	holder.CFrame = CFrame.new(0, 0, 1.6)
	light.Parent = holder
	holder.Parent = screen

	local function draw(t: number)
		drawLine(if stage.isStill then 0 else t)
		local up = 0
		for _, row in rows do
			local share = if stage.isStill then 1 else math.clamp((t - row.at) / 0.25, 0, 1)
			row.frame.Visible = share > 0
			row.label.MaxVisibleGraphemes = if stage.isStill or row.types <= 0 then -1 else math.floor(math.clamp((t - row.at) / row.types, 0, 1) * row.letters)
			up += (math.max(0, row.ends - 6 - TALK_HIGH) - up) * share * share * (3 - 2 * share)
		end
		roll.Position = UDim2.fromOffset(0, -up)
	end
	draw(0)
	return {
		draw = draw,
		setOn = function(isOn: boolean)
			for _, item in guis do
				item.Enabled = isOn
			end
			light.Enabled = isOn
		end,
	}
end

export type Tint = { draw: (share: number) -> () }

-- The real map wall turns to another colour from its left edge to its right, or
-- the other way with `isFromRight`.
-- Every line, box and word keeps how bright it was. When the stage ends it is
-- the way the game has it.
function Sets.tintWall(stage: Types.Stage, color: Color3, isFromRight: boolean?): Tint
	local gui: SurfaceGui? = nil
	for _, item in game:GetService("Players").LocalPlayer.PlayerGui:GetChildren() do
		if item.Name == "MapWallGui" and item:IsA("SurfaceGui") then
			gui = item
		end
	end
	assert(gui, "the map wall has no picture yet")

	type Bit = { x: number, item: any, property: string, was: Color3, made: Color3? }
	local bits: { Bit } = {}
	local function add(x: number, item: Instance, property: string)
		table.insert(bits, { x = x, item = item, property = property, was = (item :: any)[property] })
	end
	-- Everything on the wall is placed in pixels, so this is where it really is.
	local function walk(parent: Instance, left: number)
		for _, item in parent:GetChildren() do
			local x = left
			if item:IsA("GuiObject") then
				x += item.Position.X.Offset
				if item:IsA("TextLabel") then
					add(x, item, "TextColor3")
				end
				if item.BackgroundTransparency < 1 then
					add(x, item, "BackgroundColor3")
				end
			elseif item:IsA("UIStroke") then
				add(x, item, "Color")
			elseif item:IsA("Path2D") then
				local points = item:GetControlPoints()
				add(if points[1] then x + points[1].Position.X.Offset else x, item, "Color3")
			end
			walk(item, x)
		end
	end
	walk(gui :: Instance, 0)
	if isFromRight then
		for _, bit in bits do
			bit.x = WALL_W - bit.x
		end
	end
	table.sort(bits, function(a, b)
		return a.x < b.x
	end)

	-- The edge of it, as a bright line on the way across.
	local edgeGui = stage.own(Kit.screen((gui :: SurfaceGui).Adornee :: BasePart, 30))
	edgeGui.Name = "SceneTint"
	edgeGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	edgeGui.CanvasSize = Vector2.new(WALL_W, WALL_H)
	edgeGui.ZOffset = 2
	local edge = Kit.frame(edgeGui, 0, 0, 4, WALL_H, color, 0.15)

	local done = 0
	stage.own(function()
		for index = 1, done do
			local bit = bits[index]
			-- The wall goes on by itself under the film. What it has drawn since is
			-- newer than what we found, and it will not draw it again.
			if bit.made and bit.item[bit.property] == bit.made then
				bit.item[bit.property] = bit.was
			end
		end
	end)
	return {
		draw = function(share: number)
			local x = math.clamp(share, 0, 1) * WALL_W
			while done < #bits and bits[done + 1].x <= x do
				done += 1
				local bit = bits[done]
				bit.was = bit.item[bit.property]
				local bright = math.max(bit.was.R, bit.was.G, bit.was.B)
				-- The black behind it all stays black.
				if bright > 0.06 then
					bit.item[bit.property] = Color3.new():Lerp(color, bright ^ 0.7)
					bit.made = bit.item[bit.property]
				end
			end
			edge.Position = UDim2.fromOffset(if isFromRight then WALL_W - x else x, 0)
			edge.Visible = share > 0 and share < 1
		end,
	}
end

return Sets
