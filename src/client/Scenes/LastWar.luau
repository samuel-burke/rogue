--!strict
-- THE LAST WAR: the missiles are gone, and so is everything else. Nine shots,
-- storyboard in docs/CUTSCENES.md. How a file like this works is at the top of
-- init.luau.
--
-- Two ways lead here and both see the same film. When it was EON's faked order,
-- it begins with that order (shot 1), and the far room has one with our name on it.
-- Nothing in here explodes and nobody is hurt: it is light, further and further
-- away, and then none.
--
-- The desert field and the far room are built in here. The field with the real silos
-- (server/SiloField.luau) is not touched, or needed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FireLook = require(ReplicatedStorage.Shared.FireLook)
local WorldMap = require(ReplicatedStorage.Shared.WorldMap)
local Cinema = require(script.Parent.Parent.Cinema)
local Kit = require(script.Parent.Parent.ScreenKit)
local Build = require(script.Parent.Build)
local City = require(script.Parent.City)
local Figures = require(script.Parent.Figures)
local Sets = require(script.Parent.Sets)
local Types = require(script.Parent.Types)

type Stage = Types.Stage
type Figure = Figures.Figure

local ramp, part, rod, ball = Build.ramp, Build.part, Build.rod, Build.ball
local spot, glow, show = Build.spot, Build.glow, Build.show
local look = CFrame.lookAt

local FIRE = Color3.fromRGB(255, 164, 82)
local HOT = Color3.fromRGB(255, 236, 200)
local RED = Color3.fromRGB(255, 44, 30)
local BLUE = Color3.fromRGB(90, 190, 235)
local WARM = Color3.fromRGB(255, 206, 134)
local COLD = Color3.fromRGB(176, 204, 240)
local AMBER = Color3.fromRGB(255, 180, 70)
local DARK = Color3.fromRGB(44, 47, 50)
local RUBBER = Color3.fromRGB(26, 27, 29)
local STEEL = Color3.fromRGB(116, 120, 120)
local CONCRETE = Color3.fromRGB(112, 112, 106)
local PAPER = Color3.fromRGB(226, 220, 200)
local INK = Color3.fromRGB(38, 36, 34)
local GLOVE = Color3.fromRGB(74, 66, 54)
local SLEEVE = Color3.fromRGB(74, 82, 62)
local WOOD = Color3.fromRGB(96, 74, 54)

-- High over the yard, for sets that are not in the base. Not further: lights take a
-- second to show when the camera jumps a long way.
local ROOM = CFrame.new(0, 150, 110) -- the far room, on its floor
local DESK = CFrame.new(70, 150, 110) -- where the order is, on the desk's top
-- The field is lit by its fires, and those are Neon. The city is on the other side.
local FIELD = CFrame.new(0, 0, 12000)
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)
local FACE_UP = CFrame.Angles(-math.pi / 2, 0, 0) -- a screen's face, lying on a desk
local BACK = CFrame.Angles(0, math.pi, 0)
local TO_WALL = CFrame.new(0, 0, 12.5) -- on the floor behind the command table
local OUTSIDE = CFrame.new(0, 0, 46) * BACK -- in front of the garage door, looking away

local SKIES: Build.Skies = {
	Field = {
		air = Color3.fromRGB(52, 62, 92),
		outdoor = Color3.fromRGB(66, 80, 118),
		light = { ClockTime = 2.2, Brightness = 2.4, ColorShift_Top = Color3.new(), ExposureCompensation = 0.35 },
		haze = { Density = 0.16, Haze = 0.9, Color = Color3.fromRGB(110, 118, 150), Decay = Color3.fromRGB(44, 52, 78) },
		grade = { Contrast = 0.12, Brightness = 0 },
	},
	City = {
		air = Color3.fromRGB(60, 72, 104),
		outdoor = Color3.fromRGB(78, 94, 138),
		light = { ClockTime = 2.2, Brightness = 2.4, ColorShift_Top = Color3.new(), ExposureCompensation = 0.4 },
		haze = { Density = 0.1, Haze = 0.6, Color = Color3.fromRGB(120, 124, 150), Decay = Color3.fromRGB(50, 56, 80) },
		grade = { Contrast = 0.08, Brightness = 0.01 },
	},
	-- The morning after, if it is one.
	Ash = {
		air = Color3.fromRGB(66, 58, 60),
		outdoor = Color3.fromRGB(98, 82, 82),
		light = { ClockTime = 5.9, Brightness = 1.1, ColorShift_Top = Color3.fromRGB(40, 16, 6), ExposureCompensation = 0.25 },
		haze = { Density = 0.36, Haze = 4, Color = Color3.fromRGB(150, 96, 78), Decay = Color3.fromRGB(74, 52, 52) },
		grade = { TintColor = Color3.fromRGB(255, 236, 226), Contrast = 0.1, Brightness = 0, Saturation = -0.3 },
	},
}

-- TRAILS -----------------------------------------------------------------------------

local SMOKE_IMAGE = "rbxasset://textures/particles/smoke_main.dds"

-- What a thing in the sky has left behind it, from where it began to where it is.
-- It is one band between two points, so it is right from any moment on.
type Trail = { beam: Beam, from: Attachment, to: Attachment }
local function trail(anchor: BasePart, wide: number, narrow: number, color: Color3, isSmoke: boolean): Trail
	local from, to = Instance.new("Attachment"), Instance.new("Attachment")
	from.Parent, to.Parent = anchor, anchor
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = from, to
	beam.Width0, beam.Width1 = wide, narrow
	beam.FaceCamera = true
	beam.Segments = 24
	beam.Color = ColorSequence.new(color)
	if isSmoke then
		beam.Texture = SMOKE_IMAGE
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = wide * 2
		beam.TextureSpeed = 0.05
		beam.LightInfluence = 0.3
		beam.LightEmission = 0.1
		beam.Transparency = NumberSequence.new(0.35, 0.1)
	else
		beam.LightInfluence = 0
		beam.LightEmission = 1
		beam.Transparency = NumberSequence.new(1, 0.15)
	end
	beam.Enabled = false
	beam.Parent = anchor
	return { beam = beam, from = from, to = to }
end

-- A frame whose length, X, goes along `way`. Never for a way along Z.
local function along(at: Vector3, way: Vector3): CFrame
	return CFrame.fromMatrix(at, way, Vector3.zAxis:Cross(way).Unit)
end

-- Both ends are places from the anchor. `rise` is which way it left, `way` which way it
-- goes now, and `bend` how far it holds on to both.
local function stretch(one: Trail, a: Vector3, rise: Vector3, b: Vector3, way: Vector3, bend: number)
	local long = (b - a).Magnitude
	one.from.CFrame, one.to.CFrame = along(a, rise), along(b, way)
	one.beam.CurveSize0, one.beam.CurveSize1 = long * bend, long * bend
	one.beam.Enabled = long > 1
end

-- THE ORDER --------------------------------------------------------------------------

-- A sheet lying face up. `name` is who it says it is from.
local function sheet(stage: Stage, at: CFrame, head: string, word: string, name: string): Part
	local paper = part(stage, "Paper", Vector3.new(2.2, 3, 0.03), at * FACE_UP, PAPER)
	local gui = stage.own(Kit.screen(paper, 120))
	gui.Name = "SceneOrder"
	gui.LightInfluence = 1
	local typed = Font.fromEnum(Enum.Font.SpecialElite)
	local function line(y: number, tall: number, size: number, text: string)
		local label = Kit.text(gui, 28, y, 208, tall, size, INK)
		label.FontFace = typed
		label.Text = text
		Kit.fit(label)
	end
	line(24, 26, 22, head)
	Kit.frame(gui, 28, 56, 208, 2, INK)
	-- What is always there and nobody reads.
	for index, wide in { 196, 180, 204, 122 } do
		Kit.frame(gui, 28, 72 + index * 15, wide, 5, INK, 0.55)
	end
	line(156, 56, 54, word)
	for index, wide in { 188, 90 } do
		Kit.frame(gui, 28, 212 + index * 15, wide, 5, INK, 0.55)
	end
	line(280, 30, 26, name)
	Kit.frame(gui, 28, 314, 208, 2, INK, 0.3)
	return paper
end

local KEY_AT = 2.6 -- the switch is heard here (SceneCues)

type Order = { draw: (t: number, isStill: boolean) -> () }

-- The desk it came to, the lock beside it, and somebody's hand on the key.
local function buildOrder(stage: Stage): Order
	local function at(x: number, y: number, z: number): CFrame
		return DESK * CFrame.new(x, y, z)
	end
	part(stage, "Desk", Vector3.new(26, 0.4, 14), at(0, -0.2, 0), Color3.fromRGB(70, 78, 72))
	part(stage, "DeskWall", Vector3.new(60, 24, 1), at(0, 4, -7.4), Color3.fromRGB(52, 57, 56))
	sheet(stage, at(-1.5, 0.02, 0.2) * CFrame.Angles(0, 0.06, 0), "TO: ALL SITES", "LAUNCH", "BASE COMMAND")
	part(stage, "Mug", Vector3.new(0.8, 0.9, 0.8), at(-4.4, 0.45, -1.8), Color3.fromRGB(150, 146, 136))
	part(stage, "LockPlate", Vector3.new(2, 0.16, 2.8), at(1.9, 0.08, 0), DARK)
	rod(stage, "LockRing", 0.62, 0.2, at(1.9, 0.2, 0.3) * UPRIGHT, STEEL)
	local lamp = rod(stage, "LockLamp", 0.2, 0.12, at(1.9, 0.2, -0.95) * UPRIGHT, DARK)
	-- What turns, and the hand on it.
	local lock = at(1.9, 0.3, 0.3)
	local turning: { { part: Part, at: CFrame } } = {}
	local function turns(name: string, size: Vector3, place: CFrame, color: Color3)
		table.insert(turning, { part = part(stage, name, size, lock * place, color), at = place })
	end
	turns("Key", Vector3.new(0.12, 0.6, 0.3), CFrame.new(0, 0.2, 0), Color3.fromRGB(184, 146, 76))
	turns("KeyHead", Vector3.new(0.16, 0.6, 0.9), CFrame.new(0, 0.7, 0), Color3.fromRGB(184, 146, 76))
	turns("Finger", Vector3.new(0.34, 0.7, 0.62), CFrame.new(0.28, 0.86, 0), GLOVE)
	turns("Thumb", Vector3.new(0.32, 0.66, 0.5), CFrame.new(-0.26, 0.84, 0.05), GLOVE)
	local palm = Vector3.new(0.4, 1.35, 0.5)
	local elbow = Vector3.new(2.6, 2.6, 6)
	part(stage, "Palm", Vector3.new(1.1, 0.7, 1.15), lock * CFrame.new(palm) * CFrame.Angles(0.35, -0.3, 0), GLOVE)
	part(stage, "Sleeve", Vector3.new(1.25, 1.25, (elbow - palm).Magnitude), lock * look((palm + elbow) / 2 + Vector3.new(0.1, 0.1, 0.5), elbow), SLEEVE)
	local key = spot(stage, at(-4, 6.5, 2).Position, at(0, 0, 0).Position, 75, 22, Color3.fromRGB(255, 226, 186))
	local red = glow(stage, at(1.9, 1.1, -1).Position, 7, RED)
	return {
		draw = function(t, isStill)
			local turned = if isStill then (if t >= KEY_AT then 1 else 0) else math.clamp((t - KEY_AT + 0.14) / 0.14, 0, 1) ^ 2
			for _, item in turning do
				item.part.CFrame = lock * CFrame.Angles(0, -1.5 * turned, 0) * item.at
			end
			local lit = t >= KEY_AT
			lamp.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			lamp.Color = if lit then RED else DARK
			key.Brightness = 3
			red.Brightness = 2 * ramp(t, KEY_AT, KEY_AT + 0.5)
		end,
	}
end

-- THE FIELD --------------------------------------------------------------------------

-- The furthest goes first, and they come toward us. The last one lights in front of us.
local SILOS = { Vector3.new(-90, 0, -200), Vector3.new(-44, 0, -130), Vector3.new(-4, 0, -66), Vector3.new(-12, 0, 30) }
local LIGHTS_UP = { 0.12, 0.2, 0.3, 0.45 } -- how much of the day each one makes
local GOES = { -2.6, -1.3, 0.1, 1.5 }
local STILL_AT = 3.4 -- the moment that is shown with reduced motion
local LONG = 24 -- of one missile

type Missile = { body: { { part: BasePart, at: CFrame } }, smoke: Trail, fire: Trail, steam: ParticleEmitter, jet: { ParticleEmitter }, mouth: Part, light: PointLight }
type Field = { draw: (t: number, isStill: boolean) -> number } -- gives back how bright it is

-- Where it is that long after its fire, and which way it goes: up, and then away.
local function climb(age: number): (Vector3, Vector3)
	local t = math.max(age, 0.05)
	local bent = math.max(0, t - 1.7)
	local at = Vector3.new(-1.6 * bent * bent, 8 * t * t - 20, -5 * bent * bent)
	return at, Vector3.new(-3.2 * bent, 16 * t, -10 * bent).Unit
end

local REAL = 0.84 -- how big it is here
local function realMissile(): Model?
	local field = Workspace:FindFirstChild("SiloField")
	return field and field:FindFirstChild("SiloMissileProp", true) :: Model?
end

-- One of the models that already stand in the game (the silo field, the river), copied to a
-- place of its own here. `at` is where its middle goes. False if there is none.
local function dressed(stage: Stage, name: string, at: CFrame, size: number?): boolean
	local by = size or 1
	local made: Instance? = nil
	for _, home in { "SiloField", "Sorties" } do
		local folder = Workspace:FindFirstChild(home)
		made = made or (folder and folder:FindFirstChild(name .. "Prop", true))
	end
	if not made or not made:IsA("Model") then
		return false
	end
	local middle = made:GetPivot()
	local isThere = false
	for _, piece in made:GetChildren() do
		if piece:IsA("BasePart") then
			local own = piece:Clone()
			own.Name = name .. "Model"
			own.Size *= by
			own.Anchored, own.CanCollide, own.CanQuery, own.CanTouch, own.CastShadow = true, false, false, false, true
			local from = middle:ToObjectSpace(piece.CFrame)
			own.CFrame = at * (from.Rotation + from.Position * by)
			own.Parent = stage.folder
			isThere = true
		end
	end
	return isThere
end

local function buildField(stage: Stage): Field
	local SAND = Color3.fromRGB(148, 124, 96)
	local ground = part(stage, "Desert", Vector3.new(2000, 2, 2000), FIELD * CFrame.new(0, -1, -300), SAND, Enum.Material.Sand)
	local anchor = part(stage, "Sky", Vector3.one, FIELD, SAND)
	anchor.Transparency = 1
	local random = Random.new(11)
	-- Hills all along the end of it, two rows of them: each is the cap of a buried ball, like
	-- those round the base (server/World.luau).
	local function hill(x: number, z: number, wide: number, tall: number, color: Color3)
		local radius = (wide * wide + tall * tall) / (2 * tall)
		local cap = part(stage, "Hill", Vector3.one * radius * 2, FIELD * CFrame.new(x, tall - radius, z) * CFrame.Angles(0, x, 0), color, Enum.Material.Rock)
		cap.Shape = Enum.PartType.Ball
	end
	for index = -7, 7 do
		hill(index * 135 + random:NextNumber(-40, 40), -900 - random:NextNumber(0, 90), random:NextNumber(130, 210), random:NextNumber(46, 104), SAND:Lerp(DARK, 0.62))
		hill(index * 120 + random:NextNumber(-40, 40), -660 - random:NextNumber(0, 70), random:NextNumber(90, 150), random:NextNumber(12, 30), SAND:Lerp(DARK, 0.4))
	end
	for index = 1, 16 do
		local at = Vector3.new(random:NextNumber(-110, 90), 0, random:NextNumber(-110, 70))
		for _, silo in SILOS do
			if (at - silo).Magnitude < 24 then
				at += Vector3.new(34, 0, 0)
			end
		end
		local size = random:NextNumber(0.25, 0.8)
		if not dressed(stage, if index % 2 == 0 then "BankRockA" else "BankRockB", FIELD * CFrame.new(at + Vector3.new(0, size, 0)) * CFrame.Angles(0, index * 2, 0), size) then
			local bush = part(stage, "Brush", Vector3.one * random:NextNumber(1.6, 3.4), FIELD * CFrame.new(at) * CFrame.Angles(index, index * 2, 0), Color3.fromRGB(74, 74, 52))
			bush.Material = Enum.Material.Grass
		end
	end
	-- The fence that was meant to be enough.
	local way = CFrame.Angles(0, 0.1, 0)
	local isFenced = false
	for index = 0, 15 do
		isFenced = dressed(stage, "SiloFence", FIELD * CFrame.new(-52, 1.8, 46) * way * CFrame.new((index - 7.5) * 8.95, 0, 0)) or isFenced
	end
	if not isFenced then
		for index = 0, 8 do
			rod(stage, "Post", 0.16, 7, FIELD * CFrame.new(-112 + index * 15, 3.5, 52 - index * 1.5) * UPRIGHT, STEEL)
		end
		for _, y in { 2.4, 4.4, 6.4 } do
			part(stage, "Wire", Vector3.new(121, 0.07, 0.07), FIELD * CFrame.new(-52, y, 46) * way, STEEL)
		end
	end

	local missiles: { Missile } = {}
	for index, place in SILOS do
		local at = FIELD * CFrame.new(place)
		-- The silo of the base with its doors open (client/SiloFx.luau), where there is one.
		local isReal = dressed(stage, "SiloMouth", at * CFrame.new(0, 2.79, 0))
		local mouth: Part
		if isReal then
			mouth = rod(stage, "Mouth", 6.7, 0.5, at * CFrame.new(0, 2.6, 0) * UPRIGHT, RUBBER)
			for side = -1, 1, 2 do
				local turned = CFrame.Angles(0, if side < 0 then math.pi else 0, 0)
				dressed(stage, "SiloDoor", at * CFrame.new(0, 0, side * 8.4) * turned * CFrame.new(0.46, 5.24, 0.07))
				dressed(stage, "SiloVent", at * CFrame.new(side * 11.6, 1.46, 11.4))
			end
			dressed(stage, "SiloBeacon", at * CFrame.new(11, 4.3, -10.4))
			dressed(stage, "SiloCabinet", at * CFrame.new(-11, 2.06, -10.8))
		else
			rod(stage, "Pad", 11, 0.8, at * CFrame.new(0, 0.1, 0) * UPRIGHT, CONCRETE)
			rod(stage, "Rim", 5.6, 0.5, at * CFrame.new(0, 0.5, 0) * UPRIGHT, DARK)
			mouth = rod(stage, "Mouth", 4.8, 0.5, at * CFrame.new(0, 0.6, 0) * UPRIGHT, RUBBER)
			part(stage, "Lid", Vector3.new(1.8, 12, 12), at * CFrame.new(10.4, 5.6, 0) * CFrame.Angles(0, 0, -0.35), CONCRETE:Lerp(DARK, 0.3))
		end
		-- Its length is X, and its nose is ahead.
		local body: { { part: BasePart, at: CFrame } } = {}
		local function has(piece: Part, spotAt: CFrame)
			table.insert(body, { part = piece, at = spotAt })
		end
		local SHELL = Color3.fromRGB(196, 200, 198)
		-- The one out of the silos of the base, from Blender, if it is there: its length is y
		-- there and 35 studs, from 3.6 over the ground to 31.4 under it.
		local real = realMissile()
		for _, piece in if real then real:GetChildren() else {} do
			if piece:IsA("MeshPart") then
				local own = piece:Clone()
				own.Name = "MissileModel"
				own.Size *= REAL
				own.Transparency = 0 -- it may have left its silo already
				own.Anchored, own.CanCollide, own.CanQuery, own.CanTouch = true, false, false, false
				own.Parent = stage.folder
				table.insert(body, { part = own, at = CFrame.new((real :: Model):GetPivot():PointToObjectSpace(piece.Position).Y * REAL, 0, 0) * CFrame.Angles(0, 0, -math.pi / 2) })
			end
		end
		local isPlain = #body == 0
		if isPlain then
			has(rod(stage, "Missile", 2.1, LONG, FIELD, SHELL), CFrame.new())
			has(rod(stage, "MissileBand", 2.16, 1.2, FIELD, DARK), CFrame.new(LONG * 0.22, 0, 0))
			has(rod(stage, "MissileBand", 2.16, 2.2, FIELD, DARK), CFrame.new(-LONG / 2 + 1.2, 0, 0))
		end
		local function pointed(name: string, long: number, wide: number, color: Color3, material: Enum.Material?): Part
			local p = part(stage, name, Vector3.new(long, wide, wide), FIELD, color, material)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
			return p
		end
		if isPlain then
			has(pointed("MissileNose", 11, 4.2, SHELL), CFrame.new(LONG / 2, 0, 0))
		end
		local tail = part(stage, "Tail", Vector3.one * 0.4, FIELD, DARK)
		tail.Transparency = 1
		has(tail, CFrame.new(-LONG / 2 + 0.5, 0, 0))
		local jet = FireLook.jet(tail, Enum.NormalId.Left, 26, 5.4) -- its nose is ahead, along X

		local steam = Instance.new("ParticleEmitter")
		steam.Texture = SMOKE_IMAGE
		steam.Color = ColorSequence.new(Color3.fromRGB(255, 208, 160), Color3.fromRGB(120, 112, 108))
		steam.Size = NumberSequence.new(8, 34)
		steam.Lifetime = NumberRange.new(2, 3.5)
		steam.Speed = NumberRange.new(16, 30)
		steam.SpreadAngle = Vector2.new(75, 75)
		steam.Drag = 1.2
		steam.Rate = 16
		steam.Transparency = NumberSequence.new(0.35, 1)
		steam.LightEmission = 0.25
		steam.LightInfluence = 0.2
		steam.Rotation = NumberRange.new(0, 360)
		steam.EmissionDirection = Enum.NormalId.Right -- the disc's own axis, which is up
		steam.Enabled = false
		steam.Parent = mouth
		missiles[index] = {
			body = body,
			smoke = trail(anchor, 24, 5, Color3.fromRGB(176, 152, 132), true),
			fire = trail(anchor, 5, 3.4, FIRE, false),
			steam = steam,
			jet = jet,
			mouth = mouth,
			light = glow(stage, (at * CFrame.new(0, 9, 0)).Position, 60, FIRE),
		}
	end

	return {
		draw = function(t, isStill)
			local now = if isStill then STILL_AT else t
			local bright = 0
			for index, one in missiles do
				local age = now - GOES[index]
				local isGone = age > 0
				local up, way = climb(age)
				local at = SILOS[index] + up
				local frame = FIELD * along(at, way)
				for _, item in one.body do
					item.part.CFrame = frame * item.at
				end
				-- The fire is in the silo first, and the light before the fire.
				local lit = ramp(age, -0.5, 0.5)
				one.mouth.Material = if lit > 0.05 then Enum.Material.Neon else Enum.Material.SmoothPlastic
				one.mouth.Color = RUBBER:Lerp(FIRE, lit * (1 - 0.7 * ramp(age, 2, 4.5)))
				one.light.Brightness = 7 * lit * (1 - 0.6 * ramp(age, 2, 5))
				for _, e in one.jet do
					e.Enabled = lit > 0
				end
				one.steam.Enabled = isGone and age < 2.6 and not isStill
				if isGone then
					local tail = at - way * (LONG / 2 + 6)
					local foot = SILOS[index] + Vector3.new(0, 1, 0)
					stretch(one.smoke, foot, Vector3.yAxis, tail, way, 0.33)
					stretch(one.fire, foot, Vector3.yAxis, tail, way, 0.33)
				end
				one.smoke.beam.Enabled = isGone and age > 1
				one.fire.beam.Enabled = isGone and age > 1
				bright += lit * LIGHTS_UP[index]
			end
			bright = math.min(bright, 1)
			ground.Color = SAND:Lerp(Color3.fromRGB(196, 158, 112), bright)
			return bright
		end,
	}
end

-- OVER THE BASE ----------------------------------------------------------------------

-- Seen from inside, through the garage door. They come over the roof, one behind the
-- other, and go down to the end of the world.
local PASS = { -1.3, -0.5, 0.3, 1.1 }
local PASS_SECONDS = 2.6

type Passing = { draw: (t: number, isStill: boolean) -> number, off: () -> () }

local function buildPassing(stage: Stage): Passing
	local anchor = part(stage, "Over", Vector3.one, CFrame.new(), DARK)
	anchor.Transparency = 1
	local fires: { { ball: Part, trail: Trail, x: number } } = {}
	for index = 1, #PASS do
		fires[index] = { ball = ball(stage, "Passing", 5, Vector3.new(0, -90, 0), HOT), trail = trail(anchor, 2, 3, FIRE, false), x = (index - 2.5) * 13 }
	end
	-- The light they throw in through the door. Two, taking turns: its shadows are the
	-- picture.
	local sweeps: { { lamp: BasePart, light: SpotLight } } = {}
	for index = 1, 2 do
		local light = spot(stage, Vector3.new(0, 30, 48), Vector3.new(0, 0, 28), 80, 60, FIRE)
		light.Shadows = true
		sweeps[index] = { lamp = light.Parent :: BasePart, light = light }
	end
	local function off()
		for _, one in fires do
			show(one.ball, false)
			one.trail.beam.Enabled = false
		end
		for _, one in sweeps do
			one.light.Brightness = 0
		end
	end
	off()
	return {
		off = off,
		draw = function(t, isStill)
			local now = if isStill then 1.7 else t
			local bright = 0
			local lamps = { 0, 0 }
			for index, one in fires do
				local gone = (now - PASS[index]) / PASS_SECONDS
				local isUp = gone > 0 and gone < 1
				show(one.ball, isUp)
				one.trail.beam.Enabled = false
				if isUp then
					local from = Vector3.new(one.x * 0.5, 74, 70)
					local to = Vector3.new(one.x * 5, 86, 780)
					local at = from:Lerp(to, gone)
					one.ball.Position = at
					-- Any way but straight along Z.
					local way = (to - from).Unit
					stretch(one.trail, from:Lerp(to, math.max(0, gone - 0.35)), way, at, way, 0.2)
					local power = math.sin(math.pi * gone) ^ 2
					bright += power * 0.6
					-- High over the yard, and then low, so it reaches further in.
					local which = (index - 1) % 2 + 1
					if power >= lamps[which] then
						lamps[which] = power
						local place = Vector3.new(one.x * (0.3 + 0.4 * gone), 34 - 24 * gone, 47 + 18 * gone)
						sweeps[which].lamp.CFrame = look(place, Vector3.new(-one.x * 0.4 * gone, 0, 29 - 26 * gone))
					end
				end
			end
			for index, one in sweeps do
				one.light.Brightness = 10 * lamps[index]
			end
			return math.min(bright, 1)
		end,
	}
end

-- THE FAR ROOM -----------------------------------------------------------------------

local RING_FROM, RING_TO = 0.6, 4.3 -- the phone is heard in between (SceneCues)

type FarRoom = {
	phone: (t: number, isStill: boolean, isOff: boolean) -> (),
	incoming: Frame,
	draw: (t: number) -> (), -- what is coming, on the screen
	eye: Sets.Eye,
	key: SpotLight,
	screen: PointLight,
	pane: Part,
	day: SpotLight,
}

-- One screen on a desk with nobody at it.
local function station(stage: Stage, at: CFrame, isNear: boolean): Part
	local METAL = Color3.fromRGB(92, 98, 94)
	part(stage, "DeskTop", Vector3.new(9, 0.3, 4), at * CFrame.new(0, 2.95, 0), METAL)
	for side = -1, 1, 2 do
		part(stage, "DeskSide", Vector3.new(0.3, 2.8, 3.6), at * CFrame.new(side * 4.2, 1.4, 0), METAL:Lerp(DARK, 0.4))
	end
	part(stage, "Monitor", Vector3.new(4, 2.7, 0.8), at * CFrame.new(-1.9, 4.75, -1.1), DARK)
	part(stage, "MonitorFoot", Vector3.new(1.2, 0.5, 1), at * CFrame.new(-1.9, 3.3, -1.1), DARK)
	-- Whoever sat here got up in a hurry.
	local chair = at * (if isNear then CFrame.new(-4.4, 0, 4.4) * CFrame.Angles(0, 0.8, 0) else CFrame.new(-1.9, 0, 3.2) * CFrame.Angles(0, 0.2, 0))
	part(stage, "Seat", Vector3.new(2.1, 0.35, 2), chair * CFrame.new(0, 2, 0), RUBBER)
	part(stage, "SeatBack", Vector3.new(2, 2.3, 0.3), chair * CFrame.new(0, 3.5, 1), RUBBER)
	rod(stage, "SeatStem", 0.18, 1.8, chair * CFrame.new(0, 1, 0) * UPRIGHT, STEEL)
	return part(stage, "Glass", Vector3.new(3.4, 2.1, 0.05), at * CFrame.new(-1.9, 4.8, -0.68), Color3.fromRGB(10, 14, 16))
end

local function buildFarRoom(stage: Stage, isOrdered: boolean): FarRoom
	local PAINT = Color3.fromRGB(112, 122, 108) -- another country's green
	local function at(x: number, y: number, z: number): CFrame
		return ROOM * CFrame.new(x, y, z)
	end
	part(stage, "Floor", Vector3.new(40, 0.5, 34), at(0, -0.25, 0), Color3.fromRGB(70, 72, 66))
	part(stage, "Ceiling", Vector3.new(40, 0.5, 34), at(0, 13.25, 0), PAINT:Lerp(DARK, 0.6))
	part(stage, "BackWall", Vector3.new(40, 13, 0.5), at(0, 6.5, -12.25), PAINT)
	part(stage, "FrontWall", Vector3.new(40, 13, 0.5), at(0, 6.5, 16.75), PAINT:Lerp(DARK, 0.3))
	for side = -1, 1, 2 do
		part(stage, "SideWall", Vector3.new(0.5, 13, 34), at(side * 19.75, 6.5, 0), PAINT:Lerp(DARK, 0.2))
	end
	part(stage, "Dado", Vector3.new(40, 3.6, 0.1), at(0, 1.8, -11.96), PAINT:Lerp(DARK, 0.45))
	-- One window, high in the wall.
	local pane = part(stage, "Pane", Vector3.new(11, 5, 0.1), at(3.5, 8, -11.95), Color3.fromRGB(20, 28, 48), Enum.Material.Neon)
	for _, x in { -5.6, -1.85, 1.85, 5.6 } do
		part(stage, "WindowBar", Vector3.new(0.25, 5.4, 0.3), at(3.5 + x, 8, -11.85), DARK)
	end
	for _, y in { -2.6, 2.6 } do
		part(stage, "WindowBar", Vector3.new(11.4, 0.25, 0.3), at(3.5, 8 + y, -11.85), DARK)
	end

	local glass = station(stage, ROOM, true)
	for _, x in { -11.5, 11.5 } do
		station(stage, at(x, 0, -6), false)
	end
	-- What is coming. Four small lights, and all of them this way.
	local gui = stage.own(Kit.screen(glass, 100))
	gui.Name = "SceneIncoming"
	local back = Kit.frame(gui, 0, 0, 340, 210, Color3.fromRGB(6, 20, 16))
	back.ClipsDescendants = true
	local GREEN = Color3.fromRGB(120, 230, 170)
	Kit.grid(back, 340, 210, 34, GREEN)
	local tracks: { { dot: Frame, path: Path2D, from: Vector2, to: Vector2 } } = {}
	for index = 1, 4 do
		local from, to = Vector2.new(322, 20 + index * 20), Vector2.new(60 + index * 12, 120 + index * 12)
		local dot = Kit.frame(back, 0, 0, 9, 9, Color3.fromRGB(255, 240, 214))
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = dot
		tracks[index] = { dot = dot, path = Kit.path(back, { from.X, from.Y, from.X, from.Y }, GREEN, 2), from = from, to = to }
	end
	local strip = part(stage, "EonGlass", Vector3.new(3.36, 0.96, 0.03), at(-1.9, 4.8, -0.62), RUBBER)
	local eye = Sets.eye(stage, strip)
	eye.gui.Enabled = false
	show(strip, false)

	sheet(stage, at(0.75, 3.12, 0.55) * CFrame.Angles(0, 0.14, 0), "TO: ALL SITES", "LAUNCH", if isOrdered then Players.LocalPlayer.DisplayName else "")

	-- The phone, from the middle of its foot.
	local foot = at(3.1, 3.1, -0.3) * CFrame.Angles(0, -0.25, 0)
	local SHELL = Color3.fromRGB(70, 78, 82)
	part(stage, "Phone", Vector3.new(1.5, 0.42, 1.25), foot * CFrame.new(0, 0.21, 0), SHELL)
	local face = foot * CFrame.new(0, 0.52, 0.05) * CFrame.Angles(0.42, 0, 0)
	part(stage, "PhoneFace", Vector3.new(1.3, 0.3, 1), face, SHELL)
	rod(stage, "Dial", 0.36, 0.1, face * CFrame.new(-0.16, 0.18, 0.08) * UPRIGHT, RUBBER)
	local lamp = part(stage, "PhoneLamp", Vector3.new(0.17, 0.08, 0.17), face * CFrame.new(0.44, 0.18, 0.1), AMBER)
	local ringing = glow(stage, (foot * CFrame.new(0.4, 1.3, 0.7)).Position, 6, AMBER)
	local handset: { { part: Part, at: CFrame } } = {}
	local function held(size: Vector3, x: number, y: number)
		table.insert(handset, { part = part(stage, "Handset", size, foot, RUBBER), at = CFrame.new(x, y, 0) })
	end
	held(Vector3.new(1.7, 0.2, 0.26), 0, 0.14)
	held(Vector3.new(0.4, 0.34, 0.42), -0.72, 0)
	held(Vector3.new(0.4, 0.34, 0.42), 0.72, 0)
	local CRADLE = foot * CFrame.new(0, 0.84, -0.4)
	local DOWN = foot * CFrame.new(-0.3, 0.32, 1.35) * CFrame.Angles(math.pi, 0.5, 0) -- beside it, on its back

	return {
		incoming = back,
		eye = eye,
		pane = pane,
		key = spot(stage, at(2, 11.5, 3).Position, at(0.8, 3, 0).Position, 70, 24, Color3.fromRGB(236, 240, 214)),
		screen = glow(stage, at(-1.9, 4.8, 0.6).Position, 11, GREEN),
		day = spot(stage, at(4.5, 9.5, -11).Position, at(-0.5, 2.5, 4).Position, 85, 44, HOT),
		draw = function(t)
			for index, track in tracks do
				local now = track.from:Lerp(track.to, 0.32 + 0.05 * index + 0.06 * t)
				track.dot.Position = UDim2.fromOffset(now.X, now.Y)
				track.path:SetControlPoints({
					Path2DControlPoint.new(UDim2.fromOffset(track.from.X, track.from.Y)),
					Path2DControlPoint.new(UDim2.fromOffset(now.X, now.Y)),
				})
			end
		end,
		phone = function(t, isStill, isOff)
			-- Two rings a time, for as long as it is heard.
			local isRinging = not isOff and t >= RING_FROM and t < RING_TO and (t - RING_FROM) % 1.5 < 1
			lamp.Material = if isRinging then Enum.Material.Neon else Enum.Material.SmoothPlastic
			lamp.Color = if isRinging then AMBER else Color3.fromRGB(70, 46, 20)
			ringing.Brightness = if isRinging then 1.6 else 0
			local shake = if isRinging and not isStill then 0.026 * math.sin(t * 60) else 0
			local place = if isOff then DOWN else CRADLE * CFrame.new(0, math.abs(shake), 0) * CFrame.Angles(0, 0, shake)
			for _, item in handset do
				item.part.CFrame = place * item.at
			end
		end,
	}
end

-- THE WORLD ON THE WALL --------------------------------------------------------------

local MAP_W, MAP_H = 1680, 480 -- the map wall's own canvas (MapWall.luau)
local GROWN = 1.2 -- alone on the wall, the world can be bigger
local LAND, LAND_RED = Color3.fromRGB(10, 50, 70), Color3.fromRGB(150, 22, 14)
local COAST, COAST_RED = Color3.fromRGB(66, 150, 180), Color3.fromRGB(255, 70, 50)
local EMBER = Color3.fromRGB(14, 5, 5)
local HOME = Vector2.new(598, 204) -- us. Places are the map's own (WorldMap.luau)
local FLIGHT = 1.5 -- seconds that one of them is on its way
local POINTS = 13

-- Ours first, from the one place. Then everybody else's, from everywhere to everywhere.
-- Where they come from, where they go, when, and whose land that is.
local ARCS: { { any } } = {
	{ HOME, Vector2.new(1015, 128), 0.1, "Russia" }, { HOME, Vector2.new(1097, 191), 0.3, "China" },
	{ HOME, Vector2.new(935, 206), 0.5, "Western Asia" }, { HOME, Vector2.new(926, 147), 0.7, "Eastern Europe" },
	{ Vector2.new(985, 140), Vector2.new(683, 189), 1.2, "United States" }, { Vector2.new(1080, 180), Vector2.new(587, 206), 1.3, "Canada" },
	{ Vector2.new(926, 147), Vector2.new(844, 160), 1.4, "Northern Europe" }, { Vector2.new(850, 172), Vector2.new(985, 150), 1.5, "Central Asia" },
	{ Vector2.new(1012, 219), Vector2.new(1075, 215), 1.55, "South-Eastern Asia" }, { Vector2.new(1097, 191), Vector2.new(1010, 225), 1.65, "India" },
	{ Vector2.new(683, 189), Vector2.new(890, 185), 1.75, "Southern Europe" }, { Vector2.new(1130, 190), Vector2.new(1148, 202), 1.8, "Eastern Asia" },
	{ Vector2.new(860, 175), Vector2.new(912, 216), 1.9, "Northern Africa" }, { Vector2.new(1040, 120), Vector2.new(655, 205), 2, "Central America" },
	{ Vector2.new(1148, 202), Vector2.new(1130, 340), 2.1, "Australia" }, { Vector2.new(912, 216), Vector2.new(855, 176), 2.2, "Western Europe" },
	{ Vector2.new(640, 215), Vector2.new(735, 320), 2.3, "Brazil" }, { Vector2.new(1060, 135), Vector2.new(560, 140), 2.3, "Greenland" },
}

local function onMap(x: number, y: number): (number, number)
	return (x - 884) * GROWN + MAP_W / 2, (y - 232) * GROWN + 236
end

type Region = { name: string, fills: { Frame }, lines: { Path2D }, far: number, shown: Color3? }
type World = {
	gui: SurfaceGui,
	-- What each region is coloured, from its name and how far it is from home, 0 to 1.
	paint: (color: (name: string, far: number) -> (Color3, Color3)) -> (),
	arcs: (t: number?) -> (), -- nil is none
	home: (color: Color3, wide: number) -> (),
}

local function buildWorld(stage: Stage, wall: BasePart): World
	local gui = stage.own(Kit.screen(wall, 30))
	gui.Name = "SceneWorld"
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(MAP_W, MAP_H)
	gui.ZOffset = 4
	gui.Enabled = false
	local back = Kit.frame(gui, 0, 0, MAP_W, MAP_H, Color3.fromRGB(3, 6, 9))
	back.ClipsDescendants = true
	local fillLayer, lineLayer = Kit.layer(back, MAP_W, MAP_H, 2), Kit.layer(back, MAP_W, MAP_H, 3)
	local arcLayer, dotLayer = Kit.layer(back, MAP_W, MAP_H, 4), Kit.layer(back, MAP_W, MAP_H, 5)
	local regions: { Region } = {}
	for index, info in WorldMap do
		local region: Region = { name = info.name, fills = {}, lines = {}, far = 0 }
		local middle, count = Vector2.zero, 0
		for _, box in info.fills do
			local x, y = onMap(box[1], box[2])
			table.insert(region.fills, Kit.frame(fillLayer, x, y, box[3] * GROWN, box[4] * GROWN, LAND))
			middle += Vector2.new(box[1] + box[3] / 2, box[2])
			count += 1
		end
		for _, points in info.paths do
			local moved = table.create(#points)
			for at = 1, #points, 2 do
				moved[at], moved[at + 1] = onMap(points[at], points[at + 1])
			end
			table.insert(region.lines, Kit.path(lineLayer, moved, COAST, 1.5))
		end
		region.far = math.clamp((middle / math.max(count, 1) - HOME).Magnitude / 640, 0, 1)
		regions[index] = region
	end

	local function disc(color: Color3): Frame
		local f = Kit.frame(dotLayer, 0, 0, 10, 10, color)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = f
		return f
	end
	type Arc = { path: Path2D, tip: Frame, ring: Frame, places: { Vector2 }, at: number, isDrawn: boolean }
	local arcs: { Arc } = {}
	for index, info in ARCS do
		local ax, ay = onMap(info[1].X, info[1].Y)
		local bx, by = onMap(info[2].X, info[2].Y)
		local a, b = Vector2.new(ax, ay), Vector2.new(bx, by)
		local top = (a + b) / 2 - Vector2.new(0, 24 + (b - a).Magnitude * 0.3)
		local places = table.create(POINTS)
		for step = 1, POINTS do
			local u = (step - 1) / (POINTS - 1)
			local at = a * (1 - u) ^ 2 + top * 2 * u * (1 - u) + b * u ^ 2
			places[step] = Vector2.new(at.X, math.max(at.Y, 8))
		end
		local color = if index <= 4 then Color3.fromRGB(255, 240, 214) else COAST_RED
		arcs[index] = { path = Kit.path(arcLayer, { ax, ay, ax, ay }, color, 3), tip = disc(color), ring = disc(color), places = places, at = info[3], isDrawn = false }
	end
	local home = disc(WARM)
	home.ZIndex = 3
	home.Position = UDim2.fromOffset(onMap(HOME.X, HOME.Y))

	return {
		gui = gui,
		paint = function(color)
			for _, region in regions do
				local land, coast = color(region.name, region.far)
				if region.shown ~= land then
					region.shown = land
					for _, box in region.fills do
						box.BackgroundColor3 = land
					end
					for _, line in region.lines do
						line.Color3 = coast
					end
				end
			end
		end,
		arcs = function(t)
			for _, arc in arcs do
				local u = if t then math.clamp((t - arc.at) / FLIGHT, 0, 1) else 0
				arc.path.Visible = u > 0
				arc.tip.Visible = u > 0 and u < 1
				-- Where it comes down there is only a ring, like a drop in water.
				local since = if t then t - arc.at - FLIGHT else -1
				arc.ring.Visible = since >= 0
				if since >= 0 then
					local wide = 8 + 46 * ramp(since, 0, 1.4)
					arc.ring.Size = UDim2.fromOffset(wide, wide)
					arc.ring.BackgroundTransparency = 0.45 + 0.55 * ramp(since, 0, 1.4)
					arc.ring.Position = UDim2.fromOffset(arc.places[POINTS].X, arc.places[POINTS].Y)
				end
				if u > 0 and not (u >= 1 and arc.isDrawn) then
					arc.isDrawn = u >= 1
					local gone = u * (POINTS - 1)
					local whole = math.floor(gone)
					local points = table.create(whole + 2)
					for step = 1, whole + 1 do
						table.insert(points, Path2DControlPoint.new(UDim2.fromOffset(arc.places[step].X, arc.places[step].Y)))
					end
					local tip = arc.places[whole + 1]
					if whole + 1 < POINTS then
						tip = tip:Lerp(arc.places[whole + 2], gone - whole)
						table.insert(points, Path2DControlPoint.new(UDim2.fromOffset(tip.X, tip.Y)))
					end
					arc.path:SetControlPoints(points)
					arc.tip.Position = UDim2.fromOffset(tip.X, tip.Y)
				end
			end
		end,
		home = function(color, wide)
			home.BackgroundColor3 = color
			home.Size = UDim2.fromOffset(wide, wide)
		end,
	}
end

-- When a region is hit. The ones no arc goes to are not, yet.
local function hitAt(name: string): number
	for _, arc in ARCS do
		if arc[4] == name then
			return arc[3] + FLIGHT
		end
	end
	return 1000 -- after the film. Not math.huge: a ramp cannot start there
end

-- THE WINDOW -------------------------------------------------------------------------

local SILL = CFrame.new(20, 64, 150) -- from the city's middle front
local LIGHTS = 26 -- in the sky. Nine of them are there from the start

type Window = { draw: (t: number, seconds: number, isStill: boolean) -> number } -- how much day it is

local function buildWindow(stage: Stage, city: CFrame): Window
	local base = city * SILL
	local function at(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end
	local PLASTER = Color3.fromRGB(128, 118, 108)
	part(stage, "Sill", Vector3.new(13, 0.35, 2), at(0, -0.17, 0), WOOD)
	part(stage, "Under", Vector3.new(50, 16, 0.6), at(0, -8.3, -0.5), PLASTER)
	part(stage, "Over", Vector3.new(50, 12, 0.6), at(0, 12.2, -0.5), PLASTER)
	for side = -1, 1, 2 do
		part(stage, "Side", Vector3.new(20, 6.4, 0.6), at(side * 15, 3, -0.5), PLASTER)
		part(stage, "Frame", Vector3.new(0.35, 6.3, 0.8), at(side * 4.9, 3.05, -0.5), WOOD)
		-- Curtains, open.
		for fold = 0, 2 do
			part(stage, "Curtain", Vector3.new(0.75, 9, 0.4 + 0.2 * (fold % 2)), at(side * (4.7 + fold * 0.72), 2.6, 0.15), Color3.fromRGB(142, 112, 96))
		end
	end
	part(stage, "Rail", Vector3.new(15, 0.2, 0.2), at(0, 7, 0.3), WOOD)
	part(stage, "Bar", Vector3.new(0.18, 6.2, 0.18), at(-1.2, 3, -0.6), WOOD)
	part(stage, "Bar", Vector3.new(9.6, 0.18, 0.18), at(0, 4.4, -0.6), WOOD)
	-- What somebody keeps there: a plant, and a tin rocket.
	rod(stage, "Pot", 0.6, 1, at(-3.3, 0.5, 0.2) * UPRIGHT, Color3.fromRGB(150, 86, 58))
	for index = 1, 6 do
		local turn = CFrame.Angles(0, index * 1.05, 0) * CFrame.Angles(0.45, 0, 0)
		part(stage, "Leaf", Vector3.new(0.3, 1.7, 0.07), at(-3.3, 1, 0.2) * turn * CFrame.new(0, 0.8, 0), Color3.fromRGB(70, 104, 62))
	end
	local TIN = Color3.fromRGB(178, 52, 42)
	rod(stage, "Toy", 0.34, 1.5, at(2.9, 1.15, 0.25) * UPRIGHT, Color3.fromRGB(206, 202, 188))
	rod(stage, "ToyBand", 0.36, 0.24, at(2.9, 1.3, 0.25) * UPRIGHT, TIN)
	local tip = part(stage, "ToyNose", Vector3.new(0.68, 1.3, 0.68), at(2.9, 1.9, 0.25), TIN)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = tip
	for index = 0, 2 do
		part(stage, "ToyFin", Vector3.new(0.08, 0.9, 0.55), at(2.9, 0.45, 0.25) * CFrame.Angles(0, index * 2.094, 0) * CFrame.new(0, 0, 0.42), TIN)
	end

	-- The end of the sky, behind the last towers. Two bands of light, one in the other.
	local far = part(stage, "Horizon", Vector3.new(2040, 640, 1), city * CFrame.new(0, 300, -1060), DARK)
	far.Transparency = 1
	local gui = stage.own(Kit.screen(far, 1))
	gui.Name = "SceneHorizon"
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(1020, 320)
	gui.MaxDistance = 5000 -- it is 1,200 studs off, and the usual is 1,000
	local function band(color: Color3, top: number): Frame
		local f = Kit.frame(gui, 0, top, 1020, 320 - top, color, 1)
		local fade = Instance.new("UIGradient")
		fade.Rotation = 90
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.55, 0.5),
			NumberSequenceKeypoint.new(1, 0),
		})
		fade.Parent = f
		return f
	end
	local rose, gold = band(Color3.fromRGB(226, 120, 96), 0), band(HOT, 130)
	local lights: { { part: Part, at: Vector3, from: number } } = {}
	local random = Random.new(9)
	for index = 1, LIGHTS do
		local place = Vector3.new(random:NextNumber(-330, 370), random:NextNumber(190, 390), -random:NextNumber(620, 900))
		local p = ball(stage, "Star", random:NextNumber(2.2, 3.6), (city * CFrame.new(place)).Position, HOT)
		show(p, false)
		lights[index] = { part = p, at = place, from = if index <= 9 then -1 else 0.3 + (index - 9) * 0.17 }
	end
	local day = spot(stage, at(0, 5, -9).Position, at(0, 1.5, 3).Position, 85, 40, HOT)
	local inside = glow(stage, at(2, 4, 5).Position, 18, WARM)
	return {
		draw = function(t, seconds, isStill)
			local now = if isStill then seconds * 0.7 else t
			-- It starts as a line that could be the morning.
			local up = ramp(now, 0.4, seconds + 0.4)
			rose.BackgroundTransparency = 1 - 0.9 * ramp(now, 0, seconds * 0.7)
			gold.BackgroundTransparency = 1 - up
			for _, one in lights do
				one.part.Transparency = 1 - ramp(now, one.from, one.from + 0.8)
				-- They only seem to stand still.
				one.part.CFrame = city * CFrame.new(one.at - Vector3.new(0, 7 * now, 0))
			end
			day.Brightness = 5 * up
			inside.Brightness = 0.6 * (1 - 0.5 * up)
			return up
		end,
	}
end

-- WHAT IS LEFT -----------------------------------------------------------------------

local LAST_LIGHT = 3.1 -- the last window goes out, with a switch (SceneCues)

type After = { window: Part, light: PointLight, trails: { Trail }, ash: ParticleEmitter }

local function buildAfter(stage: Stage): After
	local window = part(stage, "LitWindow", Vector3.new(6.5, 3, 0.2), CFrame.new(-24, 15, 34.7), WARM, Enum.Material.Neon) -- the one from the opening
	local anchor = part(stage, "Behind", Vector3.one, CFrame.new(), DARK)
	anchor.Transparency = 1
	-- Their smoke still stands over the field behind the base, and the wind has it.
	local trails = {}
	for index = 1, 4 do
		local one = trail(anchor, 26, 60, Color3.fromRGB(134, 108, 100), true)
		one.beam.Transparency = NumberSequence.new(0.5, 0.95)
		local foot = Vector3.new(-215 + index * 130, 2, -230)
		stretch(one, foot, Vector3.yAxis, foot + Vector3.new(80 + index * 14, 250 + index * 16, -40), Vector3.new(0.9, 0.45, 0).Unit, 0.4)
		one.beam.Enabled = false
		trails[index] = one
	end
	-- It falls like snow.
	local air = part(stage, "Air", Vector3.new(90, 40, 90), CFrame.new(-150, 30, 172), DARK)
	air.Transparency = 1
	local ash = Instance.new("ParticleEmitter")
	ash.Texture = SMOKE_IMAGE
	ash.Color = ColorSequence.new(Color3.fromRGB(206, 198, 194))
	ash.Size = NumberSequence.new(0.22)
	ash.Lifetime = NumberRange.new(5, 8)
	ash.Speed = NumberRange.new(1.2, 2.4)
	ash.EmissionDirection = Enum.NormalId.Bottom
	ash.SpreadAngle = Vector2.new(35, 35)
	ash.Rate = 60
	ash.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	ash.LightInfluence = 0.5
	ash.Enabled = false
	ash.Parent = air
	return { window = window, light = glow(stage, Vector3.new(-24, 15, 37), 26, WARM), trails = trails, ash = ash }
end

-- THE FILM ---------------------------------------------------------------------------

type LastWar = {
	crew: { Figure },
	sky: Build.Sky,
	wallLight: SurfaceLight,
	fill: PointLight,
	order: Order?,
	field: Field,
	passing: Passing,
	room: FarRoom,
	world: World,
	city: City.City,
	window: Window,
	after: After,
	isOrdered: boolean,
}
local war: LastWar

local function prepare(stage: Stage)
	-- By the first words: it was an order that somebody obeyed.
	local first = stage.lines[1]
	local isOrdered = first ~= nil and string.sub(first.text, 1, 9) == "The order"
	local wall = stage.room:FindFirstChild("MapWall")
	assert(wall and wall:IsA("BasePart"), "the hall is not there")
	-- Every lamp in and around the base is out. What light there is, is theirs.
	Sets.dim(stage, stage.room)
	for _, name in { "Outside", "LaunchSite", "PowerPlant" } do
		local place = Workspace:FindFirstChild(name)
		if place then
			Sets.dim(stage, place)
		end
	end
	-- The city behind the roof has its windows drawn on (RoofDecor.luau).
	local decor = stage.room:FindFirstChild("Decor")
	for _, item in if decor then decor:GetChildren() else {} do
		local gui = if item.Name == "DecorTower" then item:FindFirstChildOfClass("SurfaceGui") else nil
		if gui then
			stage.force(gui, "Enabled", false)
		end
	end
	local city = City.get()
	stage.own(City.drop) -- a whole game goes by before anything needs it again
	city.setOut(0)
	war = {
		crew = Figures.crew(stage),
		sky = Build.newSky(stage, SKIES),
		wallLight = Sets.wallLight(stage, BLUE),
		fill = glow(stage, Vector3.new(0, 14, 24), 46, COLD),
		order = if isOrdered then buildOrder(stage) else nil,
		field = buildField(stage),
		passing = buildPassing(stage),
		room = buildFarRoom(stage, isOrdered),
		world = buildWorld(stage, wall),
		city = city,
		window = buildWindow(stage, city.at),
		after = buildAfter(stage),
		isOrdered = isOrdered,
	}
	show(war.after.window, false)
end

-- The page with the world is on for this shot, and the crew stands under it.
local function atTheWall(set: Stage)
	war.sky.set("")
	war.passing.off()
	war.world.gui.Enabled = true
	-- The screen on the table has its own small world, and nothing of this on it.
	local mine = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local screen = mine and mine:FindFirstChild("TableScreenGui")
	if screen then
		set.force(screen, "Enabled", false)
	end
	set.own(function()
		war.world.gui.Enabled = false
		war.wallLight.Brightness, war.fill.Brightness = 0, 0
	end)
end

-- Heads up, or down, everybody a little after the one before.
local function heads(front: CFrame, up: number, t: number, from: number)
	for index, one in war.crew do
		Figures.put(one, Build.inRows(war.crew, index, front), Figures.stand(up * ramp(t, from + index * 0.12, from + 1.3 + index * 0.12)))
	end
end

local shots: { [number]: Types.Picture } = {
	-- The order looked right.
	{
		camera = {
			from = DESK * look(Vector3.new(-1.7, 4.6, 3.6), Vector3.new(-1.2, 0, 0.2)),
			to = DESK * look(Vector3.new(0.2, 4.4, 4), Vector3.new(0.25, 0, 0.4)),
			view = 48,
		},
		start = function(set)
			local order = war.order
			assert(order, "nobody ordered this")
			war.sky.air(Color3.fromRGB(118, 108, 94))
			local isTurned = false
			return function(t)
				order.draw(t, set.isStill)
				if t >= KEY_AT and not isTurned then
					isTurned = true
					if t < KEY_AT + 0.3 then
						Cinema.shake(0.25)
					end
				end
			end
		end,
	},
	-- They went up one behind the other.
	{
		camera = {
			from = FIELD * look(Vector3.new(-66, 4.6, 98), Vector3.new(-22, 44, -80)),
			to = FIELD * look(Vector3.new(-58, 3.8, 88), Vector3.new(-14, 62, -80)),
			view = 62,
			rumble = 0.22,
		},
		start = function(set)
			war.sky.set("Field")
			local night, day = SKIES.Field, Color3.fromRGB(238, 208, 168)
			return function(t)
				local bright = war.field.draw(t, set.isStill)
				war.sky.air((night.air :: Color3):Lerp(Color3.fromRGB(196, 160, 122), bright), (night.outdoor :: Color3):Lerp(day, bright))
			end
		end,
	},
	-- It goes over the hall, and over us.
	{
		camera = {
			from = look(Vector3.new(4.8, 4.4, 15), Vector3.new(-0.4, 5.6, 40)),
			to = look(Vector3.new(3.4, 3.8, 18.5), Vector3.new(-0.2, 6.6, 40)),
			view = 56,
			rumble = 0.16,
		},
		start = function(set)
			war.sky.set("Field")
			set.own(war.passing.off)
			return function(t)
				heads(OUTSIDE, 0.42, if set.isStill then 9 else t, 0.1)
				local bright = war.passing.draw(t, set.isStill)
				war.sky.air(Color3.fromRGB(44, 50, 70):Lerp(Color3.fromRGB(142, 108, 78), bright), Color3.fromRGB(66, 80, 118):Lerp(Color3.fromRGB(214, 172, 128), bright))
			end
		end,
	},
	-- On the other side of the world.
	{
		camera = function()
			-- What is on the screen, or whose name is on the paper.
			local at = if war.isOrdered then Vector3.new(0.95, 3.1, 1.5) else Vector3.new(-0.4, 4, -0.8)
			return {
				from = ROOM * look(Vector3.new(4.4, 7.4, 9.4), Vector3.new(0, 4.4, -2.4)),
				to = ROOM * look(if war.isOrdered then Vector3.new(1.3, 6.8, 4.4) else Vector3.new(1.8, 5.7, 5.4), at),
				view = 54,
				viewTo = 48,
			}
		end,
		start = function(set)
			war.sky.set("")
			war.sky.air(Color3.fromRGB(74, 80, 74))
			local room = war.room
			room.key.Brightness, room.screen.Brightness, room.day.Brightness = 5, 3, 0
			room.screen.Color = Color3.fromRGB(120, 230, 170)
			room.pane.Color = Color3.fromRGB(20, 28, 48)
			return function(t)
				room.draw(if set.isStill then 2 else t)
				room.phone(t, set.isStill, false)
			end
		end,
	},
	-- They had some too. So had everybody.
	{
		camera = {
			from = look(Vector3.new(-8.6, 13.2, -16), Vector3.new(-10.4, 13.8, -33)),
			to = look(Vector3.new(-1, 8.6, 24), Vector3.new(0, 10.6, -33)),
			view = 44,
		},
		start = function(set, seconds)
			atTheWall(set)
			Build.standRows(war.crew, TO_WALL, 0.1)
			war.world.home(WARM, 14)
			return function(t)
				local now = if set.isStill then seconds else t
				war.world.arcs(now)
				war.world.paint(function(name)
					local hit = hitAt(name)
					local share = math.floor(8 * ramp(now, hit, hit + 0.6)) / 8
					return LAND:Lerp(LAND_RED, share), COAST:Lerp(COAST_RED, share)
				end)
				local red = ramp(now, 1.4, seconds)
				war.wallLight.Color = BLUE:Lerp(RED, red)
				war.wallLight.Brightness = 2.6 + 1.6 * red
				war.sky.air(Color3.fromRGB(62, 76, 92):Lerp(Color3.fromRGB(122, 44, 36), red))
			end
		end,
	},
	-- A window somewhere, and the end of the sky gets light. The story's own line.
	{
		camera = function()
			local at = war.city.at * SILL
			return {
				from = at * look(Vector3.new(1.4, 3, 9.4), Vector3.new(-0.1, 2.3, 0)),
				to = at * look(Vector3.new(0.5, 2.9, 7.4), Vector3.new(0, 2.1, 0)),
				view = 46,
			}
		end,
		start = function(set, seconds)
			war.sky.set("City")
			return function(t)
				local up = war.window.draw(t, seconds, set.isStill)
				war.sky.air(Color3.fromRGB(46, 56, 84):Lerp(Color3.fromRGB(176, 146, 122), up), Color3.fromRGB(60, 74, 112):Lerp(Color3.fromRGB(224, 190, 160), up))
			end
		end,
	},
	-- I only passed on the message. Somebody did pick up.
	{
		camera = {
			from = ROOM * look(Vector3.new(4.9, 5.4, 5.6), Vector3.new(0.2, 3.9, -2)),
			to = ROOM * look(Vector3.new(4.1, 5.1, 4.7), Vector3.new(-0.1, 3.9, -2)),
			view = 50,
		},
		start = function(set)
			war.sky.set("")
			local room = war.room
			room.incoming.Visible = false
			room.eye.gui.Enabled = true
			set.own(function()
				room.eye.gui.Enabled = false
				room.incoming.Visible = true
			end)
			room.phone(0, true, true)
			room.screen.Color = RED
			return function(t)
				local now = if set.isStill then 2.4 else t
				room.eye.draw(ramp(now, 0, 0.8), if set.isStill then 0 else t)
				room.screen.Brightness = 3
				-- And outside it gets light here too.
				local day = ramp(now, 0.4, 4.6)
				room.pane.Color = Color3.fromRGB(96, 74, 84):Lerp(HOT, day)
				room.day.Brightness = 7 * day
				room.key.Brightness = 3 * (1 - day)
				war.sky.air(Color3.fromRGB(58, 56, 62):Lerp(Color3.fromRGB(170, 146, 120), day))
			end
		end,
	},
	-- Every one of them red. Then they go out, the furthest first, and one is left.
	{
		camera = {
			from = look(Vector3.new(0.6, 8, 28), Vector3.new(0, 10.6, -33)),
			to = look(Vector3.new(-1.4, 8, 25.5), Vector3.new(-1.6, 10, -33)),
			view = 46,
			viewTo = 38,
		},
		start = function(set)
			atTheWall(set)
			war.world.arcs(nil)
			war.fill.Brightness = 0.25
			return function(t)
				local now = if set.isStill then 1.9 else t
				war.world.paint(function(_, far)
					local from = 0.5 + 1.5 * (1 - far)
					local out = math.floor(10 * ramp(now, from, from + 0.9)) / 10
					return LAND_RED:Lerp(EMBER, out), COAST_RED:Lerp(EMBER, out)
				end)
				war.world.home(WARM, 14)
				local left = 1 - ramp(now, 0.5, 2.9)
				war.wallLight.Color = RED
				war.wallLight.Brightness = 0.15 + 4.6 * left
				war.sky.air(Color3.fromRGB(38, 42, 54):Lerp(Color3.fromRGB(138, 34, 26), left))
				heads(TO_WALL, -0.4, now, 1.2)
			end
		end,
	},
	-- THE LAST WAR. The desert of the opening, and its one lit window.
	{
		camera = {
			from = look(Vector3.new(-168, 26, 186), Vector3.new(0, 20, 6)),
			to = look(Vector3.new(-184, 30, 204), Vector3.new(4, 20, 0)),
			view = 44,
		},
		start = function(set)
			war.sky.set("Ash")
			Build.parkAll(war.crew)
			local after = war.after
			for _, one in after.trails do
				one.beam.Enabled = true
			end
			after.ash.Enabled = not set.isStill
			return function(t)
				-- Off the grid, run by people. It is the last one to go.
				local out = ramp(t, LAST_LIGHT, LAST_LIGHT + 0.35)
				after.window.Transparency = 0
				after.window.Material = if out < 1 then Enum.Material.Neon else Enum.Material.SmoothPlastic
				after.window.Color = WARM:Lerp(Color3.fromRGB(22, 22, 26), out)
				after.light.Brightness = 2 * (1 - out)
			end
		end,
	},
}

return { LastWar = { prepare = prepare, shots = shots } :: Types.Film }
