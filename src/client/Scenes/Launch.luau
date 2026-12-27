--!strict
-- THE LAST WAY UP: the rocket. Ten shots over the real countdown, storyboard in
-- docs/CUTSCENES.md. Who sees it, and from when, is decided in Cinema.luau. How
-- a file like this works is at the top of init.luau.
--
-- It films the real rocket (server/Rocket.luau) wherever that is, and goes by
-- its real lights: the fire here starts when the engines do, and so does the
-- roar (WorldSounds.luau). Nothing in here plays a sound.
--
-- Riders and watchers see the same shots, but for the seventh: riders are in
-- the cabin, and watchers stand on the ground and look up.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local FireLook = require(ReplicatedStorage.Shared.FireLook)
local Cinema = require(script.Parent.Parent.Cinema)
local Types = require(script.Parent.Types)

local FIRE = Color3.fromRGB(255, 150, 66)
local COOL = Color3.fromRGB(196, 220, 255)
local WARM = Color3.fromRGB(255, 226, 196)
local EON_RED = Color3.fromRGB(255, 58, 40)
local WEBBING = Color3.fromRGB(34, 36, 40)
local HOT = Color3.fromRGB(255, 232, 208) -- the whole picture, right in the fire
local WHITE = Color3.new(1, 1, 1)
-- What is in the air when no lamp is drawn: by the fire, high up, and at night.
local HOT_AIR = Color3.fromRGB(176, 118, 78)
local NIGHT_AIR = Color3.fromRGB(112, 128, 158)
local AIR_STEPS = 12
-- The cabin's walls are white, so it takes very little to light them.
local CABIN_AIR = Color3.fromRGB(118, 112, 108)
local CABIN_HOT = Color3.fromRGB(88, 52, 34)
local CABIN_HIGH = Color3.fromRGB(50, 56, 70)
local INDOORS = -0.1 -- how far the picture opens up. Outside it is 0.55

local FIRE_IMAGE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE_IMAGE = "rbxasset://textures/particles/smoke_main.dds"

local HATCH_SHUTS = 2.1 -- in shot 2, and the arm stops in shot 5 (SceneCues)
local ARM_STOPS = 1.2
local FLASH = 0.25
local SHAKE_FADES = 1.3 -- a second, in Cinema

local function look(from: Vector3, to: Vector3): CFrame
	return CFrame.lookAt(from, to)
end

type World = { part: Part, at: CFrame }
type Made = {
	ship: BasePart, -- its root, at the cabin floor. The door is on its -X side
	nozzle: BasePart, -- under the booster
	glows: { BasePart }, -- the warm discs in the engine bells
	button: BasePart, -- the way out, a lit cube on the cabin wall
	lampLight: Light, -- the cabin's own
	yardLights: { Light }, -- on the outside of the ship. They come through its walls
	flames: { { part: Part, long: number, clear: number } },
	pad: CFrame, -- the top of the mount, under the engines. The base is at +Z
	door: BasePart,
	dust: ParticleEmitter,
	boosterFire: Light,
	shipFire: Light,
	anchor: Part, -- follows the ship, and never turns
	world: World,
	grade: ColorCorrectionEffect,
	-- Every light is made before the first shot, and waits at 0: a new one takes
	-- up to a second to show.
	cabin: SpotLight, -- the key on the front of the crew
	floor: PointLight,
	cabinFire: PointLight,
	hatch: PointLight,
	engines: PointLight,
	groundFire: PointLight,
	towerFire: PointLight,
	crowdFire: PointLight,
	joint: PointLight,
	jointKey: PointLight,
	shipKey: PointLight,
	shipRed: PointLight,
	steam: { ParticleEmitter },
	flood: { ParticleEmitter }, -- fire and smoke, out to both sides of the pad
	cloud: ParticleEmitter,
	plume: ParticleEmitter,
	trail: ParticleEmitter,
	gas: ParticleEmitter,
}
local made: Made

-- THE DARK SIDE OF THE WORLD -------------------------------------------------------

-- A painted sheet, one pixel to a stud, held behind the ship. A round thing this
-- big would show its corners.
local WORLD_W, WORLD_H = 2000, 520
local WORLD_TOP = 34 -- the edge of the world, under the top of the sheet
local WORLD_R = 1700
local CITIES = 26

local function buildWorld(parent: Instance): World
	local part = Instance.new("Part")
	part.Name = "DarkWorld"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(WORLD_W, WORLD_H, 0.2)
	part.CFrame = CFrame.new(0, 4000, 12000) -- out of sight until its shots
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(WORLD_W, WORLD_H)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.LightInfluence = 0
	gui.MaxDistance = 4000

	local function box(x: number, y: number, w: number, h: number, color: Color3, clear: number, z: number, isRound: boolean): Frame
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromOffset(x, y)
		f.Size = UDim2.fromOffset(w, h)
		f.BackgroundColor3 = color
		f.BackgroundTransparency = clear
		f.BorderSizePixel = 0
		f.ZIndex = z
		if isRound then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(1, 0)
			corner.Parent = f
		end
		f.Parent = gui
		return f
	end

	-- Air, in three thin skins, then the ground, which has no light of its own.
	for index, skin in { { 13, 0.9 }, { 6, 0.75 }, { 2, 0.25 } } do
		local size = (WORLD_R + skin[1]) * 2
		box(WORLD_W / 2, WORLD_TOP + WORLD_R, size, size, Color3.fromRGB(92, 152, 232), skin[2], index, true)
	end
	local ground = box(WORLD_W / 2, WORLD_TOP + WORLD_R, WORLD_R * 2, WORLD_R * 2, WHITE, 0, 4, true)
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(40, 68, 112)),
		ColorSequenceKeypoint.new(0.008, Color3.fromRGB(17, 31, 56)),
		ColorSequenceKeypoint.new(0.04, Color3.fromRGB(7, 11, 21)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(3, 4, 8)),
	})
	shade.Parent = ground

	-- Red where the cities were, smaller and flatter toward the edge, and thin
	-- lines from each to the nearest one: it is all one thing now.
	local random = Random.new(9)
	local places: { Vector2 } = {}
	for _ = 1, CITIES do
		local x = random:NextNumber(60, WORLD_W - 60)
		local near = random:NextNumber() ^ 0.8
		local off = x - WORLD_W / 2
		local edge = WORLD_TOP + WORLD_R - math.sqrt(WORLD_R ^ 2 - off ^ 2)
		local y = edge + 10 + near * 290
		if y > WORLD_H - 12 then
			continue
		end
		local size = 0.45 + 1.6 * near
		box(x, y, 64 * size, 17 * size, EON_RED, 0.86, 5, true)
		box(x, y, 8 * size, 2.4 * size, Color3.fromRGB(255, 120, 92), 0, 7, false)
		for _ = 1, 5 do
			box(
				x + random:NextNumber(-17, 17) * size,
				y + random:NextNumber(-5, 5) * size,
				random:NextNumber(2, 4.5) * size,
				1.5 * size,
				EON_RED,
				random:NextNumber(0, 0.45),
				6,
				false
			)
		end
		local here = Vector2.new(x, y)
		local nearest: Vector2? = nil
		for _, other in places do
			if not nearest or (other - here).Magnitude < (nearest - here).Magnitude then
				nearest = other
			end
		end
		if nearest then
			local between = nearest - here
			local middle = here + between * 0.5
			local line = box(middle.X, middle.Y, between.Magnitude, 1, EON_RED, 0.68, 5, false)
			line.Rotation = math.deg(math.atan2(between.Y, between.X))
		end
		table.insert(places, here)
	end
	gui.Parent = part
	part.Parent = parent
	return { part = part, at = CFrame.new(0, -WORLD_H / 2, 420) }
end

-- WHAT IS MADE BEFORE THE FIRST SHOT -----------------------------------------------

type Puff = {
	image: string,
	color: Color3,
	size: NumberSequence,
	life: NumberRange,
	speed: NumberRange,
	spread: number,
	rate: number,
	clear: number, -- how thin it starts
	glow: number,
	face: Enum.NormalId,
}
local function puff(stage: Types.Stage, parent: Instance, info: Puff): ParticleEmitter
	local e = stage.own(Instance.new("ParticleEmitter"))
	e.Texture = info.image
	e.Color = ColorSequence.new(info.color)
	e.Size = info.size
	e.Lifetime = info.life
	e.Speed = info.speed
	e.SpreadAngle = Vector2.new(info.spread, info.spread)
	e.Rate = info.rate
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.08, info.clear),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.LightEmission = info.glow
	e.LightInfluence = if info.glow > 0.5 then 0 else 0.6
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-20, 20)
	e.EmissionDirection = info.face
	e.Enabled = false
	e.Parent = parent
	return e
end

local function prepare(stage: Types.Stage)
	local rocket = Workspace:FindFirstChild("Rocket")
	assert(rocket, "there is no rocket")
	local function piece(name: string): BasePart
		local part = rocket:FindFirstChild(name)
		assert(part and part:IsA("BasePart"), `the rocket has no {name}`)
		return part
	end
	local function flame(part: BasePart): Light
		local light = part:FindFirstChildOfClass("PointLight")
		assert(light, `{part.Name} has no fire`)
		return light
	end
	local ship, padPart = piece("ShipRoot"), piece("PadDust")
	local boosterNozzle, shipNozzle = piece("BoosterExhaust"), piece("ShipExhaust")
	local dust = padPart:FindFirstChildOfClass("ParticleEmitter")
	assert(dust, "the pad has no dust")

	local function spot(parent: BasePart, x: number, y: number, z: number): Attachment
		local at = stage.own(Instance.new("Attachment"))
		at.Position = Vector3.new(x, y, z)
		at.Parent = parent
		return at
	end
	local function lamp(parent: BasePart, x: number, y: number, z: number, color: Color3, range: number): PointLight
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = range
		light.Brightness = 0
		light.Shadows = false
		light.Parent = spot(parent, x, y, z)
		return light
	end
	local function marker(name: string, at: Vector3): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(0.2, 0.2, 0.2)
		part.CFrame = CFrame.new(at)
		part.Parent = stage.folder
		return part
	end

	local grade = stage.own(Instance.new("ColorCorrectionEffect"))
	grade.Name = "LaunchFire"
	grade.Parent = Lighting

	-- The heart of the fire. It glows by itself, on phones that draw no lights.
	local flames = {}
	for _, info in { { wide = 9, long = 20, clear = 0.65, color = FIRE }, { wide = 5, long = 40, clear = 0.2, color = Color3.fromRGB(255, 196, 130) } } do
		local part = marker("Flame", Vector3.new(0, 4000, 12000))
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(info.long, info.wide, info.wide)
		part.Material = Enum.Material.Neon
		part.Color = info.color
		table.insert(flames, { part = part, long = info.long, clear = info.clear })
	end

	-- Never toward the camera of shot 6, which is on a third side.
	local flood = {}
	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		table.insert(flood, puff(stage, padPart, {
			image = FIRE_IMAGE,
			color = FIRE,
			size = NumberSequence.new(4, 8),
			life = NumberRange.new(0.3, 0.5),
			speed = NumberRange.new(30, 44),
			spread = 12,
			rate = 28,
			clear = 0.45,
			glow = 0.6,
			face = face,
		}))
		FireLook.dress(flood[#flood], "Rolling", 1.2)
		table.insert(flood, puff(stage, padPart, {
			image = SMOKE_IMAGE,
			color = Color3.fromRGB(150, 118, 96),
			size = NumberSequence.new(5, 20),
			life = NumberRange.new(1, 1.7),
			speed = NumberRange.new(22, 36),
			spread = 14,
			rate = 22,
			clear = 0.35,
			glow = 0.05,
			face = face,
		}))
	end
	local glows = {}
	for _, item in rocket:GetChildren() do
		if item.Name == "EngineGlow" and item:IsA("BasePart") then
			table.insert(glows, item)
		end
	end
	local key = Instance.new("SpotLight")
	key.Color = WARM
	key.Range = 11
	key.Angle = 75
	key.Brightness = 0
	key.Shadows = false
	key.Face = Enum.NormalId.Front
	local keyAt = spot(ship, 0, 0, 0)
	keyAt.CFrame = look(Vector3.new(1.6, 5.3, -4.7), Vector3.new(0, 3, 0.5))
	key.Parent = keyAt

	local steam = {}
	for _, x in { -7, 7 } do
		table.insert(steam, puff(stage, spot(padPart, x, 7, 2), {
			image = SMOKE_IMAGE,
			color = Color3.fromRGB(214, 226, 236),
			size = NumberSequence.new(0.8, 6),
			life = NumberRange.new(0.6, 1.1),
			speed = NumberRange.new(10, 16),
			spread = 22,
			rate = 45,
			clear = 0.5,
			glow = 0.1,
			face = Enum.NormalId.Bottom,
		}))
	end

	local yardLights: { Light } = {}
	local site = Workspace:FindFirstChild("LaunchSite")
	for _, item in if site then site:GetDescendants() else {} do
		if item:IsA("Light") then
			table.insert(yardLights, item)
		end
	end
	for _, item in (ship.Parent :: Instance):GetDescendants() do
		if item:IsA("Light") and item.Parent and item.Parent.Name == "RailPost" then
			table.insert(yardLights, item)
		end
	end

	local plume = puff(stage, boosterNozzle, {
		image = FIRE_IMAGE,
		color = Color3.fromRGB(255, 178, 96),
		size = NumberSequence.new(13, 25),
		life = NumberRange.new(0.5, 0.8),
		speed = NumberRange.new(70, 95),
		spread = 5,
		rate = 45,
		clear = 0.15,
		glow = 1,
		face = Enum.NormalId.Bottom,
	})
	FireLook.dress(plume, "Rolling", 1.2)

	made = {
		ship = ship,
		nozzle = boosterNozzle,
		glows = glows,
		button = piece("ExitButton"),
		lampLight = flame(piece("CabinLamp")),
		yardLights = yardLights,
		flames = flames,
		pad = padPart.CFrame * CFrame.new(0, 7, 0),
		door = piece("ShipDoor"),
		dust = dust,
		boosterFire = flame(boosterNozzle),
		shipFire = flame(shipNozzle),
		anchor = marker("ShipAnchor", ship.Position),
		world = buildWorld(stage.folder),
		grade = grade,
		cabin = key,
		floor = lamp(ship, -2, 1.9, 0, COOL, 9),
		cabinFire = lamp(ship, 1, 1.4, -4.2, FIRE, 17),
		hatch = lamp(ship, -11, 9, 8, COOL, 28),
		engines = lamp(padPart, -5, 2.5, 13, COOL, 28),
		groundFire = lamp(padPart, 0, 3, 0, FIRE, 60),
		towerFire = lamp(padPart, -6, 34, 26, FIRE, 60),
		crowdFire = lamp(marker("CrowdLight", Vector3.new(-17, 9, 162)), 0, 0, 0, FIRE, 42),
		joint = lamp(ship, 0, -49, -10, WARM, 45),
		jointKey = lamp(ship, 24, -30, -30, COOL, 60),
		shipKey = lamp(ship, 22, 4, 34, COOL, 60),
		shipRed = lamp(ship, -13, -44, 17, EON_RED, 52),
		steam = steam,
		flood = flood,
		cloud = puff(stage, padPart, {
			image = SMOKE_IMAGE,
			color = Color3.fromRGB(226, 176, 138),
			size = NumberSequence.new(14, 56),
			life = NumberRange.new(3.5, 5.5),
			speed = NumberRange.new(22, 34),
			spread = 82,
			rate = 14,
			clear = 0.35,
			glow = 0.25,
			face = Enum.NormalId.Top,
		}),
		plume = plume,
		trail = puff(stage, boosterNozzle, {
			image = SMOKE_IMAGE,
			color = Color3.fromRGB(206, 184, 168),
			size = NumberSequence.new(13, 48),
			life = NumberRange.new(3, 4.5),
			speed = NumberRange.new(18, 28),
			spread = 9,
			rate = 16,
			clear = 0.4,
			glow = 0.15,
			face = Enum.NormalId.Bottom,
		}),
		gas = puff(stage, spot(ship, 0, -47, 0), {
			image = SMOKE_IMAGE,
			color = Color3.fromRGB(226, 236, 246),
			size = NumberSequence.new(3, 22),
			life = NumberRange.new(0.8, 1.6),
			speed = NumberRange.new(16, 30),
			spread = 180,
			rate = 110,
			clear = 0.3,
			glow = 0.4,
			face = Enum.NormalId.Top,
		}),
	}
end

-- SMALL THINGS ---------------------------------------------------------------------

-- For this shot only.
local function burn(stage: Types.Stage, light: Light, brightness: number)
	light.Brightness = brightness
	stage.own(function()
		light.Brightness = 0
	end)
end

local function blow(stage: Types.Stage, emitter: ParticleEmitter)
	stage.own(function()
		emitter.Enabled = false
	end)
end

-- Just after joining, and on a slow phone, the picture has no lamps in it at all.
-- What a shot needs to be seen by is in the air as well. Gives back what changes
-- it: only now and then, not every frame.
local function air(stage: Types.Stage, color: Color3, exposure: number?): (Color3) -> ()
	if exposure then
		stage.force(Lighting, "ExposureCompensation", exposure)
	end
	local undo: { () -> () } = {}
	local now: Color3? = nil
	local function set(new: Color3)
		if new == now then
			return
		end
		now = new
		for _, back in undo do
			back()
		end
		undo = { stage.force(Lighting, "Ambient", new), stage.force(Lighting, "OutdoorAmbient", new) }
	end
	set(color)
	return set
end

local function hide(stage: Types.Stage, parts: { BasePart })
	for _, part in parts do
		stage.force(part, "LocalTransparencyModifier", 1)
	end
end

-- Inside, with the door shut.
local function goInside(stage: Types.Stage, color: Color3): (Color3) -> ()
	hide(stage, { made.button })
	for _, light in made.yardLights do
		stage.force(light, "Enabled", false)
	end
	stage.force(made.lampLight, "Brightness", 0.2)
	return air(stage, color, INDOORS)
end

-- The fire under the booster, for one shot. Call what it gives back every frame.
local function flare(stage: Types.Stage): () -> ()
	stage.own(function()
		for _, flame in made.flames do
			flame.part.Transparency = 1
		end
	end)
	return function()
		local isLit = made.boosterFire.Enabled
		for _, flame in made.flames do
			flame.part.Transparency = if isLit then flame.clear else 1
			flame.part.CFrame = made.nozzle.CFrame * CFrame.new(0, -flame.long / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
		end
	end
end

-- Clears the air for a shot, so the stars come out.
local function thin(stage: Types.Stage, density: number)
	local haze = Lighting:FindFirstChildOfClass("Atmosphere")
	if haze then
		stage.force(haze, "Density", density)
		stage.force(haze, "Haze", 0)
	end
end

-- Holds the shake of the camera at a level that can change.
local function rumbler(): (t: number, level: number) -> ()
	local before, held = 0, 0
	return function(t, level)
		held = math.max(0, held - (t - before) * SHAKE_FADES)
		before = t
		if held < level then
			Cinema.shake(level - held)
			held = level
		end
	end
end

-- A fire is never quite steady. Slow and shallow, so that it does not flash.
local function waver(stage: Types.Stage, t: number, depth: number?): number
	return if stage.isStill then 1 else 1 + math.noise(t * 1.6, 4) * (depth or 0.35)
end

local function humanoidOf(who: Player): Humanoid?
	local body = who.Character
	return if body then body:FindFirstChildOfClass("Humanoid") else nil
end

local function isRider(): boolean
	local humanoid = humanoidOf(Players.LocalPlayer)
	local seat = humanoid and humanoid.SeatPart
	return seat ~= nil and seat.Name == "CrewSeat"
end

-- Two straps and a buckle on everybody in a seat.
local function buckleUp(stage: Types.Stage)
	for _, who in Players:GetPlayers() do
		local humanoid = humanoidOf(who)
		local seat = humanoid and humanoid.SeatPart
		local body = who.Character
		local torso = body and body:FindFirstChild("UpperTorso")
		if not body or not seat or seat.Name ~= "CrewSeat" or not torso or not torso:IsA("BasePart") then
			continue
		end
		-- In front of whatever they wear.
		local front = -torso.Size.Z / 2
		local gear = body:FindFirstChild("CrewGear")
		for _, item in if gear then gear:GetChildren() else {} do
			if item:IsA("BasePart") and string.sub(item.Name, 1, 11) == "UpperTorso_" then
				front = math.min(front, torso.CFrame:PointToObjectSpace(item.Position).Z - item.Size.Z / 2)
			end
		end
		front = math.max(front, -torso.Size.Z / 2 - 0.6)
		local function strap(size: Vector3, at: CFrame, color: Color3)
			local part = Instance.new("Part")
			part.Name = "Belt"
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Massless = true
			part.Material = Enum.Material.SmoothPlastic
			part.Color = color
			part.Size = size
			part.CFrame = torso.CFrame * at
			local joint = Instance.new("Weld")
			joint.Part0 = torso
			joint.Part1 = part
			joint.C0 = at
			joint.Parent = part
			part.Parent = stage.folder
		end
		for side = -1, 1, 2 do
			local at = CFrame.new(side * torso.Size.X * 0.22, 0.05, front - 0.04) * CFrame.Angles(0, 0, side * math.rad(-14))
			strap(Vector3.new(0.2, torso.Size.Y * 1.05, 0.08), at, WEBBING)
		end
		strap(Vector3.new(0.4, 0.3, 0.12), CFrame.new(0, -torso.Size.Y * 0.3, front - 0.07), Color3.fromRGB(168, 172, 178))
	end
end

-- The ones who stay stand in the front of the picture and look up. Copies, for
-- this player only: nobody is moved. Three are enough for a crowd.
local CROWD = {
	CFrame.new(-31.6, 0, 147) * CFrame.Angles(0, math.rad(174), 0),
	CFrame.new(-20.4, 0, 148.5) * CFrame.Angles(0, math.rad(188), 0),
	CFrame.new(-28.9, 0, 151) * CFrame.Angles(0, math.rad(180), 0),
}
local GROUND_TOP = -0.1
local function standCrowd(stage: Types.Stage)
	local who = Players:GetPlayers()
	table.sort(who, function(a, b)
		-- Yourself first.
		if (a == Players.LocalPlayer) ~= (b == Players.LocalPlayer) then
			return a == Players.LocalPlayer
		end
		return a.UserId < b.UserId
	end)
	local count = 0
	for _, other in who do
		local body, humanoid = other.Character, humanoidOf(other)
		local root = body and body:FindFirstChild("HumanoidRootPart")
		if count == #CROWD then
			break
		elseif not body or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or not root or not root:IsA("BasePart") then
			continue
		end
		local was = body.Archivable
		body.Archivable = true
		local copy = body:Clone()
		body.Archivable = was
		if not copy then
			continue
		end
		count += 1
		copy.Name = "SceneCrew"
		for _, item in copy:GetDescendants() do
			if item:IsA("BasePart") then
				item.Anchored = true
				item.CanCollide = false
				item.CanQuery = false
				item.CanTouch = false
			elseif
				item:IsA("Humanoid")
				or item:IsA("JointInstance")
				or item:IsA("LuaSourceContainer")
				or item:IsA("Light")
				or item:IsA("ParticleEmitter")
				or item:IsA("BillboardGui")
			then
				item:Destroy()
			end
		end
		local copyRoot = copy:FindFirstChild("HumanoidRootPart")
		local tall = humanoid.HipHeight + root.Size.Y / 2
		if copyRoot and copyRoot:IsA("BasePart") then
			copy.PrimaryPart = copyRoot
		end
		copy:PivotTo(CROWD[count] + Vector3.new(0, GROUND_TOP + tall, 0))
		copy.Parent = stage.folder
	end
end

-- Keeps the world behind the ship, whichever way the ship leans on its way up.
local function overWorld(stage: Types.Stage): () -> ()
	thin(stage, 0)
	air(stage, Color3.fromRGB(104, 108, 132))
	burn(stage, made.shipKey, 4)
	burn(stage, made.shipRed, 3)
	local world = made.world
	stage.own(function()
		world.part.CFrame = CFrame.new(0, 4000, 12000)
	end)
	return function()
		local at = CFrame.new(made.ship.Position)
		made.anchor.CFrame = at
		world.part.CFrame = at * world.at
	end
end

-- THE SHOTS ------------------------------------------------------------------------

local shots: { [number]: Types.Picture } = {
	-- THE LAST WAY UP. Low and far, the tower against the stars.
	{
		camera = {
			from = look(Vector3.new(-122, 3.5, 188), Vector3.new(4, 92, 342)),
			to = look(Vector3.new(-113, 5, 196), Vector3.new(4, 101, 342)),
			view = 62,
		},
		start = function(stage)
			thin(stage, 0.16)
			return nil
		end,
	},
	-- It leaves with you or without you. Over the arm, in at the open hatch.
	{
		camera = function()
			return {
				on = made.ship,
				from = look(Vector3.new(-12, 8.2, 10.5), Vector3.new(-2.6, 3.6, -0.6)),
				to = look(Vector3.new(-10.6, 6.6, 7.6), Vector3.new(-2.2, 3.6, -0.6)),
				view = 58,
			}
		end,
		start = function(stage)
			air(stage, Color3.fromRGB(140, 140, 146))
			hide(stage, { made.button })
			burn(stage, made.cabin, 0.8)
			burn(stage, made.floor, 1)
			burn(stage, made.hatch, 2.4)
			local isShut = false
			return function(t)
				if t >= HATCH_SHUTS and not isShut then
					isShut = true
					-- Only in here. The real one waits for whoever is still running.
					stage.force(made.door, "Transparency", 0)
					if t < HATCH_SHUTS + 0.3 then
						Cinema.shake(0.3)
					end
				end
			end
		end,
	},
	-- Ten. Along the faces.
	{
		camera = function()
			return {
				on = made.ship,
				from = look(Vector3.new(3.5, 4.9, -4.6), Vector3.new(-0.8, 3.7, 1)),
				to = look(Vector3.new(-3.1, 4.7, -4.7), Vector3.new(0.9, 3.7, 1)),
				view = 64,
			}
		end,
		start = function(stage)
			-- Shut in this shot as well. It must be let go before the real door moves,
			-- or it would be put back open afterwards.
			stage.force(made.door, "Transparency", 0)
			goInside(stage, CABIN_AIR)
			burn(stage, made.cabin, 2.4)
			buckleUp(stage)
			return nil
		end,
	},
	-- Six. Under the engines, looking up.
	{
		camera = function()
			return {
				from = made.pad * look(Vector3.new(5.6, -6.5, 6.2), Vector3.new(-0.6, 3, -0.6)),
				to = made.pad * look(Vector3.new(3.6, -6.8, 3.6), Vector3.new(-0.3, 4, 0)),
				view = 72,
			}
		end,
		start = function(stage)
			air(stage, Color3.fromRGB(104, 120, 146))
			hide(stage, made.glows)
			burn(stage, made.engines, 4)
			for _, jet in made.steam do
				blow(stage, jet)
			end
			return function(t)
				-- With the two hisses.
				local isOut = (t >= 0.2 and t < 0.8) or (t >= 1.6 and t < 2.1)
				for _, jet in made.steam do
					jet.Enabled = isOut
				end
			end
		end,
	},
	-- Three. The arm swings away and the real door shuts.
	{
		camera = function()
			return {
				on = made.ship,
				from = look(Vector3.new(5, 10.5, 28), Vector3.new(-9, 2, 0)),
				to = look(Vector3.new(1.5, 8, 24), Vector3.new(-12, 2, 0)),
				view = 52,
			}
		end,
		start = function(stage)
			stage.force(made.dust, "Enabled", false)
			burn(stage, made.hatch, 4)
			local isDone = false
			return function(t)
				if t >= ARM_STOPS and not isDone then
					isDone = true
					if t < ARM_STOPS + 0.3 then
						Cinema.shake(0.4)
					end
				end
			end
		end,
	},
	-- Straight into the fire. One second of nothing first.
	{
		camera = function()
			return {
				from = made.pad * look(Vector3.new(4.6, -6.2, 28), Vector3.new(0, 5, 0)),
				to = made.pad * look(Vector3.new(3.6, -6.5, 23), Vector3.new(0, 6.5, 0)),
				view = 64,
			}
		end,
		start = function(stage)
			-- The pad's own dust would hide the engines before they light.
			stage.force(made.dust, "Enabled", false)
			local tone = air(stage, Color3.fromRGB(78, 92, 116), 0.2)
			hide(stage, made.glows)
			local flame = flare(stage)
			burn(stage, made.engines, 2)
			burn(stage, made.groundFire, 0)
			burn(stage, made.towerFire, 0)
			for _, emitter in made.flood do
				blow(stage, emitter)
			end
			stage.own(function()
				made.grade.TintColor = WHITE
				made.grade.Brightness = 0
			end)
			local litAt: number? = nil
			local shake = rumbler()
			return function(t)
				if not litAt and made.boosterFire.Enabled then
					litAt = t
				end
				if not litAt then
					return
				end
				flame()
				tone(Color3.fromRGB(126, 84, 56))
				local on = math.clamp((t - litAt) / 0.2, 0, 1)
				for _, emitter in made.flood do
					emitter.Enabled = true
				end
				made.groundFire.Brightness = 2.6 * on * waver(stage, t)
				made.towerFire.Brightness = 2 * on
				made.grade.TintColor = WHITE:Lerp(HOT, on)
				-- One flash, and it is over before the picture is.
				made.grade.Brightness = if stage.isStill then 0 else 0.14 * math.clamp(1 - (t - litAt) / FLASH, 0, 1)
				shake(t, 0.85 * on)
			end
		end,
	},
	-- It goes. Riders are inside, with the fire on their faces. The rest watch it
	-- from the ground until it is a spark.
	{
		camera = function(stage): Types.Frame
			if isRider() then
				return {
					on = made.ship,
					from = look(Vector3.new(-3.9, 4.6, -4.3), Vector3.new(0.7, 3.6, 0.8)),
					to = look(Vector3.new(3.5, 5.1, -4.6), Vector3.new(-0.6, 3.7, 1)),
					view = 66,
					viewTo = 60,
				}
			end
			local from = Vector3.new(-27, 3.4, 136)
			if stage.isStill then
				local wide = look(from, Vector3.new(0, 128, 340))
				return { from = wide, to = wide, view = 74 }
			end
			local wide = look(from, Vector3.new(0, 90, 340))
			return { from = wide, to = wide + Vector3.new(1.5, 0.5, 4), view = 66, viewTo = 48, follow = made.ship, under = 74 }
		end,
		start = function(stage)
			local shake = rumbler()
			if isRider() then
				buckleUp(stage)
				local tone = goInside(stage, CABIN_HOT)
				burn(stage, made.cabin, 0.3)
				burn(stage, made.cabinFire, 0)
				return function(t)
					-- The fire is left behind, and the light turns to that of the sky.
					local high = math.clamp(t / 14, 0, 1)
					made.cabinFire.Brightness = if made.boosterFire.Enabled then (1.7 - 0.9 * high) * waver(stage, t, 1.1) else 0
					made.cabinFire.Color = FIRE:Lerp(COOL, high * 0.6)
					tone(CABIN_HOT:Lerp(CABIN_HIGH, math.floor(high * AIR_STEPS) / AIR_STEPS))
					shake(t, 0.62 - 0.3 * high)
				end
			end
			thin(stage, 0.12)
			standCrowd(stage)
			local tone = air(stage, HOT_AIR)
			local flame = flare(stage)
			burn(stage, made.groundFire, 0)
			burn(stage, made.towerFire, 0)
			burn(stage, made.crowdFire, 0)
			for _, emitter in { made.plume, made.trail, made.cloud } do
				blow(stage, emitter)
			end
			return function(t)
				local isLit = made.boosterFire.Enabled
				-- It fades as the fire climbs away from the ground.
				local left = if isLit then 1 / (1 + (t / 5.5) ^ 2) else 0
				flame()
				tone(NIGHT_AIR:Lerp(HOT_AIR, math.ceil(left * AIR_STEPS) / AIR_STEPS))
				made.plume.Enabled = isLit
				made.trail.Enabled = isLit
				made.cloud.Enabled = isLit and t < 5
				made.groundFire.Brightness = 9 * left * waver(stage, t)
				made.towerFire.Brightness = 8 * left
				made.crowdFire.Brightness = 1 + 7 * left * waver(stage, t + 20)
				shake(t, 0.18 + 0.62 * left)
			end
		end,
	},
	-- The ship lets go of the booster.
	{
		camera = function()
			return {
				on = made.ship,
				from = look(Vector3.new(38, -27, -46), Vector3.new(0, -46, 0)),
				to = look(Vector3.new(45, -20, -38), Vector3.new(0, -56, 0)),
				view = 56,
			}
		end,
		start = function(stage)
			thin(stage, 0.05)
			air(stage, Color3.fromRGB(122, 138, 168))
			burn(stage, made.jointKey, 5)
			burn(stage, made.joint, 0)
			blow(stage, made.gas)
			local goneAt: number? = nil
			return function(t)
				-- The ship's own engines light as it lets go.
				if not goneAt and made.shipFire.Enabled then
					goneAt = t
					if t < 1.5 then
						Cinema.shake(0.75)
					end
				end
				if goneAt then
					local since = t - goneAt
					made.gas.Enabled = since < 0.35 and goneAt < 1.5
					made.joint.Brightness = 1.5 + 6 * math.clamp(1 - since / 1.2, 0, 1)
				end
			end
		end,
	},
	-- It is so quiet up here. The dark side of the world.
	{
		camera = function()
			return {
				on = made.anchor,
				from = look(Vector3.new(-70, 27, -236), Vector3.new(-30, -8, 0)),
				to = look(Vector3.new(-46, 20, -222), Vector3.new(-18, -10, 0)),
				view = 46,
			}
		end,
		start = overWorld,
	},
	-- FIND THE COPY. Past the ship, until the round moves on and the player has
	-- the console.
	{
		camera = function()
			return {
				on = made.anchor,
				from = look(Vector3.new(-32, -8, -50), Vector3.new(5, -3, 0)),
				to = look(Vector3.new(-8, 9, -60), Vector3.new(-2, 2, 0)),
				view = 58,
			}
		end,
		start = overWorld,
	},
}

return { Launch = { prepare = prepare, shots = shots } :: Types.Film }
