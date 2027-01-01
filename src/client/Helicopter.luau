--!strict
-- What EON's helicopter looks and sounds like from here. The server moves one unseen block
-- and says what it is up to (server/Helicopter.luau). This puts the machine there
-- (HeliFigure.luau), leans it into its turns, turns its light and its gun, and draws the
-- rounds of a burst where the server says they land. Nothing here changes the round.
--
-- What it is about to do can be seen and heard: a white light looks, a red one has you,
-- and the tone that climbs with it ends in the first round. A blue one, with a tone that sinks,
-- ends in a dart that puts out the car's boost where it comes down.
--
-- All sounds are ones the game has already. The beat of the rotor is wind that swells and
-- sinks BEAT times a second.
--
-- Off switch: Helicopter.ENABLED = false.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FireLook = require(ReplicatedStorage.Shared.FireLook)
local HeliRules = require(ReplicatedStorage.Shared.HeliRules)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local HeliFigure = require(script.Parent.HeliFigure)
local Loads = require(script.Parent.Loads)
local SoundSwap = require(script.Parent.SoundSwap)
local WalkerFx = require(script.Parent.WalkerFx)

local Helicopter = { ENABLED = true }

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local WHITE = Color3.fromRGB(214, 232, 255)
local RED = Color3.fromRGB(255, 45, 30)
local COLD = Color3.fromRGB(70, 150, 255)
local DARK = Color3.fromRGB(38, 41, 46)
local TRACER = Color3.fromRGB(255, 196, 120)
local FLAT = Vector3.new(1, 0, 1)

-- Water Wake Constant 2: a deep hissing roar. Bell Huey Helicopter Hover 1, 0:46: blades and
-- turbine of a real one. Oil Refinery Ambience 2, 0:51: a turbine's whine.
local WIND, TURBINE, WHINE = 9120610374, 9113417360, 9112839511
local BEAT = 11 -- a second. Five blades: a flutter, not a drum
local HEARD = NumberRange.new(55, 460) -- it is heard behind the hills, before it is seen

local ROTOR, TAIL_ROTOR = 31, 58 -- radians a second
local GLIDE = 11 -- how fast its light goes to where the server says
local LEAN = 0.0026 -- radians of nose down for each stud a second
local BANK = 0.0042 -- and over on its side for each stud a second, every second
local ROUND_FLIES = 0.07 -- seconds from the muzzle to the ground
local MUZZLE = Vector3.new(0, -0.42, -4.3) -- from the cannon's joint

type Loop = { player: AudioPlayer, volume: number }
type Heli = {
	hull: Model,
	body: BasePart,
	figure: HeliFigure.Figure,
	at: Vector3,
	vel: Vector3,
	pull: Vector3,
	yaw: number,
	pitch: number,
	roll: number,
	spin: number, -- of the rotor
	pace: number, -- 1 at full speed, 0 standing
	turned: number, -- how far it has gone round on its way down
	mode: string,
	since: number,
	spot: Vector3,
	burst: number, -- which one: the rounds of an older one stop
	base: CFrame, -- as it is shown now
	gun: CFrame, -- how the cannon is turned now
	gunAt: Vector3?, -- what it shoots at, or nil: it goes with the light
	gunTill: number,
	pool: Part, -- where its light falls. Unseen: the lamp lights the ground by itself, and any disc has an edge
	poolLight: PointLight,
	eye: Attachment,
	beams: { Beam }, -- one in the other, the narrow bright one first
	dustAt: number, -- when they flicker next
	thread: Beam, -- instead of the light, when that is out
	light: SpotLight,
	lens: BasePart,
	smoke: ParticleEmitter,
	fire: ParticleEmitter,
	dust: ParticleEmitter,
	ground: Part,
	popsAt: number,
	isBroken: boolean, -- its rotor has gone to pieces
	wind: Loop,
	turbine: Loop,
	tone: Loop,
	emitter: AudioEmitter,
	links: { RBXScriptConnection },
}

local helis: { [Model]: Heli } = {}
local folder: Folder

local function pane(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Parent = folder
	return p
end

-- The searchlight, from the core out: how wide at the lamp and at the ground (1 is the whole
-- pool), and how much there is to see of it at both. Through the middle, all of them
-- together come to about a quarter at the lamp and a sixteenth at the ground.
local SHAFTS = {
	{ from = 0.35, to = 0.3, top = 0.1, low = 0.016 },
	{ from = 0.7, to = 0.55, top = 0.075, low = 0.018 },
	{ from = 1.1, to = 0.8, top = 0.05, low = 0.016 },
	{ from = 1.6, to = 1.08, top = 0.025, low = 0.009 },
}
local DUST_EVERY, DUST = 1 / 15, 0.16 -- of what is to be seen: motes going through it

-- `share` is 1 without any dust.
local function clearOf(shaft: { top: number, low: number }, share: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1 - shaft.top * share),
		NumberSequenceKeypoint.new(0.35, 1 - (shaft.top * 0.45 + shaft.low * 0.55) * share),
		NumberSequenceKeypoint.new(1, 1 - shaft.low * share),
	})
end

local function makeBeam(from: Attachment, to: Attachment, wide0: number, wide1: number, clear: NumberSequence): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = from
	beam.Attachment1 = to
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Width0 = wide0
	beam.Width1 = wide1
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Transparency = clear
	beam.Enabled = false
	beam.Parent = from
	return beam
end

local function emitterOf(texture: string, parent: Instance, set: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Enabled = false
	e.Rotation = NumberRange.new(0, 360)
	for key, value in set do
		(e :: any)[key] = value
	end
	if texture == FIRE then
		FireLook.dress(e, "Rolling", 1.2)
	end
	e.Parent = parent
	return e
end

local function makeLoop(emitter: AudioEmitter, id: number, volume: number, speed: number): Loop
	local p = Instance.new("AudioPlayer")
	p.Looping = true
	p.Volume = 0
	p.PlaybackSpeed = speed
	p.Parent = emitter
	local wire = Instance.new("Wire")
	wire.SourceInstance = p
	wire.TargetInstance = emitter
	wire.Parent = emitter
	task.spawn(function()
		Loads.set(p, SoundSwap.asset(id), true)
		if p.Parent then
			p:Play()
		end
	end)
	return { player = p, volume = volume }
end

local function groundAt(x: number, z: number): number
	return math.max(MapPlan.TOP, MapPlan.height(x, z))
end

local function setMode(heli: Heli, mode: string)
	local before = heli.mode
	heli.mode = mode
	heli.since = 0
	if mode == "Fire" then
		return
	end
	heli.burst += 1
	if mode == "Lock" then
		Foley.at("HeliSeen", heli.body.Position)
	elseif mode == "Pulse" then
		Foley.at("HeliCharge", heli.body.Position)
	elseif mode == "Down" then
		local at = heli.body.Position
		Foley.at("DroneSmash", at)
		WalkerFx.sparks(at + Vector3.new(0, 2, 0), 40)
	elseif mode == "Wreck" and before == "Down" then
		Foley.at("HeliWreck", heli.body.Position)
	end
end

-- Pieces of it, over the ground, for a while.
local function throw(parts: { BasePart }, count: number, force: number)
	for index = 1, math.min(count, #parts) do
		local part = parts[(index * 7) % #parts + 1]
		if part.Transparency > 0.6 then
			continue
		end
		local copy = part:Clone()
		copy.Anchored = false
		copy.CanCollide = true
		copy.CollisionGroup = "Default"
		copy.Parent = folder
		copy.AssemblyLinearVelocity = Vector3.new(math.random(-10, 10) / 10, math.random(6, 13) / 10, math.random(-10, 10) / 10) * force
		copy.AssemblyAngularVelocity = Vector3.new(math.random(-12, 12), math.random(-12, 12), math.random(-12, 12))
		Debris:AddItem(copy, 14)
	end
end

local function hide(parts: { BasePart })
	for _, part in parts do
		part.Transparency = 1
	end
end

-- Its dart: a blue spark that flies down for DART_FLIES, and where it goes off a ring runs
-- out over the ground as wide as it reaches.
local function dart(heli: Heli, at: Vector3)
	local goal = Vector3.new(at.X, groundAt(at.X, at.Z) + 0.3, at.Z)
	local base = CFrame.new(heli.at) * CFrame.Angles(0, heli.yaw, 0)
	local from = HeliFigure.joint(base, "Cannon").Position
	Foley.at("HeliDart", from)
	WalkerFx.flash(from, COLD)
	local p = pane("HeliDart", Vector3.new(0.5, 0.5, 5))
	p.Material = Enum.Material.Neon
	p.Color = COLD
	p.Transparency = 0
	local light = Instance.new("PointLight")
	light.Color = COLD
	light.Range = 26
	light.Brightness = 5
	light.Shadows = false
	light.Parent = p
	local ring = pane("HeliRing", Vector3.new(0.12, 1, 1))
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = COLD
	local began, isDown = os.clock(), false
	local link: RBXScriptConnection
	link = RunService.RenderStepped:Connect(function()
		local since = os.clock() - began
		local share = since / HeliRules.DART_FLIES
		if share < 1 then
			p.CFrame = CFrame.lookAt(from:Lerp(goal, share), goal)
			return
		end
		if not isDown then
			isDown = true
			p.Transparency = 1
			light.Enabled = false
			Foley.at("HeliPulse", goal)
			WalkerFx.flash(goal, COLD)
			WalkerFx.sparks(goal, 30)
			for _ = 1, 4 do
				WalkerFx.arc(goal, goal + Vector3.new(math.random(-8, 8), math.random(1, 4), math.random(-8, 8)), COLD)
			end
		end
		local out = (since - HeliRules.DART_FLIES) / 0.45
		if out >= 1 then
			link:Disconnect()
			p:Destroy()
			ring:Destroy()
			return
		end
		local wide = 2 * HeliRules.JAM_REACH * (1 - (1 - out) ^ 2)
		ring.Size = Vector3.new(0.12, wide, wide)
		ring.CFrame = CFrame.new(goal) * CFrame.Angles(0, 0, math.rad(90))
		ring.Transparency = 0.45 + 0.55 * out
	end)
end

local function add(hull: Instance)
	if not Helicopter.ENABLED or not hull:IsA("Model") or helis[hull] then
		return
	end
	local body = hull:WaitForChild("Body", 10)
	if not body or not body:IsA("BasePart") or not hull:IsDescendantOf(Workspace) or helis[hull] then
		return
	end
	local figure = HeliFigure.new(folder)
	local wide = HeliRules.WIDE
	local pool = pane("HeliLight", Vector3.new(0.06, wide * 2, wide * 2))
	local far = Instance.new("Attachment")
	far.Parent = pool
	local poolLight = Instance.new("PointLight")
	poolLight.Range = wide * 1.5
	poolLight.Brightness = 0.7
	poolLight.Shadows = false
	poolLight.Parent = pool
	local lens = figure.lens[1]
	local eye = Instance.new("Attachment")
	eye.Parent = Workspace.Terrain
	local muzzle = Instance.new("Attachment")
	muzzle.Parent = Workspace.Terrain
	local lampPart = pane("HeliLamp", Vector3.new(0.4, 0.4, 0.4))
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Range = 60
	light.Brightness = 10
	light.Shadows = true
	light.Parent = lampPart
	local ground = pane("HeliGround", Vector3.new(24, 0.2, 24))
	local spot = hull:GetAttribute("Spot")
	local emitter = Instance.new("AudioEmitter")
	emitter.AudioInteractionGroup = "Rogue"
	emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
	emitter.DistanceAttenuationBounds = HEARD
	emitter.Parent = body

	local back = Instance.new("Attachment")
	back.Name = "HeliBack"
	back.Position = Vector3.new(0, 1.8, 6.4) -- behind its engines
	back.Parent = body
	local beams: { Beam } = {}
	for _, shaft in SHAFTS do
		table.insert(beams, makeBeam(eye, far, shaft.from, wide * 2 * shaft.to, clearOf(shaft, 1)))
	end
	local heli: Heli = {
		hull = hull,
		body = body,
		figure = figure,
		at = body.Position,
		vel = Vector3.zero,
		pull = Vector3.zero,
		yaw = select(2, body.CFrame:ToOrientation()),
		pitch = 0,
		roll = 0,
		spin = 0,
		pace = 1,
		turned = 0,
		mode = (hull:GetAttribute("Mode") or "Come") :: string,
		since = 0,
		spot = if typeof(spot) == "Vector3" then spot else body.Position * FLAT,
		burst = 0,
		base = CFrame.identity,
		gun = CFrame.identity,
		gunAt = nil,
		gunTill = 0,
		pool = pool,
		poolLight = poolLight,
		eye = eye,
		beams = beams,
		dustAt = 0,
		thread = makeBeam(muzzle, far, 0.12, 0.16, NumberSequence.new(0.25)),
		light = light,
		lens = lens,
		smoke = emitterOf(SMOKE, back, {
			Rate = 26,
			Lifetime = NumberRange.new(1.6, 3),
			Speed = NumberRange.new(2, 6),
			SpreadAngle = Vector2.new(25, 25),
			RotSpeed = NumberRange.new(-40, 40),
			Size = NumberSequence.new(2, 9),
			Transparency = NumberSequence.new(0.35, 1),
			Color = ColorSequence.new(Color3.fromRGB(40, 38, 37), Color3.fromRGB(92, 90, 88)),
		}),
		fire = emitterOf(FIRE, back, {
			Rate = 24,
			Lifetime = NumberRange.new(0.4, 0.9),
			Speed = NumberRange.new(3, 8),
			SpreadAngle = Vector2.new(35, 35),
			Acceleration = Vector3.new(0, 9, 0),
			Size = NumberSequence.new(3.4, 0.6),
			LightEmission = 0.8,
			Color = ColorSequence.new(Color3.fromRGB(255, 200, 110), Color3.fromRGB(220, 60, 16)),
			Transparency = NumberSequence.new(0.1, 1),
		}),
		dust = emitterOf(SMOKE, ground, {
			Rate = 16,
			Lifetime = NumberRange.new(0.8, 1.7),
			Speed = NumberRange.new(16, 30),
			SpreadAngle = Vector2.new(12, 180),
			EmissionDirection = Enum.NormalId.Front,
			Drag = 1.6,
			RotSpeed = NumberRange.new(-60, 60),
			Size = NumberSequence.new(2, 9),
			Transparency = NumberSequence.new(0.8, 1),
			Color = ColorSequence.new(Color3.fromRGB(132, 124, 104), Color3.fromRGB(108, 104, 92)),
		}),
		ground = ground,
		popsAt = 0,
		isBroken = false,
		wind = makeLoop(emitter, WIND, 0.8, 1.15),
		turbine = makeLoop(emitter, TURBINE, 0.45, 1.5),
		tone = makeLoop(emitter, WHINE, 0.5, 0.9),
		emitter = emitter,
		links = {},
	}
	helis[hull] = heli
	local function on(name: string, fn: () -> ())
		table.insert(heli.links, hull:GetAttributeChangedSignal(name):Connect(fn))
	end
	on("Mode", function()
		setMode(heli, (hull:GetAttribute("Mode") or "Search") :: string)
	end)
	on("Dart", function()
		local at = hull:GetAttribute("Dart")
		if typeof(at) == "Vector3" then
			dart(heli, at)
		end
	end)
	on("Overshoots", function()
		if hull:GetAttribute("Overshoots") then
			Foley.at("HeliOver", heli.body.Position)
		end
	end)
	on("LampOut", function()
		if hull:GetAttribute("LampOut") then
			local at = HeliFigure.joint(heli.body.CFrame, "Lamp").Position
			Foley.at("EyeDark", at)
			WalkerFx.sparks(at, 34)
		end
	end)
	on("EngineOut", function()
		if hull:GetAttribute("EngineOut") then
			local at = HeliFigure.joint(heli.body.CFrame, "Engine").Position
			Foley.at("ArmLimp", at)
			WalkerFx.sparks(at, 34)
		end
	end)
	on("TailOut", function()
		if hull:GetAttribute("TailOut") then
			local parts: { BasePart } = {}
			for _, bit in figure.bits do
				if bit.bone == "TailRotor" then
					table.insert(parts, bit.part)
				end
			end
			throw(parts, 3, 22)
			hide(parts)
		end
	end)
end

local function remove(hull: Instance)
	local heli = helis[hull :: Model]
	if not heli then
		return
	end
	helis[hull :: Model] = nil
	for _, link in heli.links do
		link:Disconnect()
	end
	heli.figure.model:Destroy()
	heli.pool:Destroy()
	heli.ground:Destroy()
	local muzzle = heli.thread.Attachment0
	if muzzle then
		muzzle:Destroy()
	end
	heli.eye:Destroy()
	local lamp = heli.light.Parent
	if lamp then
		lamp:Destroy()
	end
	heli.emitter:Destroy()
end

-- WHERE IT IS --------------------------------------------------------------------------------

local function turnTo(from: number, to: number, share: number): number
	return from + ((to - from + math.pi) % (2 * math.pi) - math.pi) * share
end

-- Its base on this frame.
local function carry(heli: Heli, dt: number): CFrame
	local seat = heli.body.CFrame
	local nose = HeliRules.BOXES.Hull.at
	if heli.mode == "Wreck" then
		return seat * CFrame.new(-nose)
	end
	local at = (seat * CFrame.new(-nose)).Position
	local soft = 1 - math.exp(-14 * dt)
	local before = heli.at
	heli.at = if (at - before).Magnitude > 60 then at else before:Lerp(at, soft)
	local vel = if dt > 0 then (heli.at - before) / dt else heli.vel
	local was = heli.vel
	heli.vel = was:Lerp(vel, 1 - math.exp(-6 * dt))
	if dt > 0 then
		heli.pull = heli.pull:Lerp((heli.vel - was) / dt, 1 - math.exp(-4 * dt))
	end
	local _, yaw = seat:ToOrientation()
	heli.yaw = turnTo(heli.yaw, yaw, 1 - math.exp(-8 * dt))
	local facing = CFrame.Angles(0, heli.yaw, 0)
	local way = facing:VectorToObjectSpace(heli.vel)
	local pull = facing:VectorToObjectSpace(heli.pull)
	-- Nose down to go, nose up to stop, and over into every turn.
	local pitch = math.clamp(way.Z * LEAN + pull.Z * 0.0022, -0.42, 0.32)
	local roll = math.clamp(-pull.X * BANK - way.X * 0.0016, -0.5, 0.5)
	if heli.mode == "Down" then
		pitch = -0.28
		roll = 0.3 * math.sin(heli.since * 2.4)
		heli.turned += dt * (if heli.hull:GetAttribute("TailOut") then 6.5 else 2.2) * math.min(1, heli.since * 1.5)
	end
	local ease = 1 - math.exp(-5 * dt)
	heli.pitch += (pitch - heli.pitch) * ease
	heli.roll += (roll - heli.roll) * ease
	return CFrame.new(heli.at) * facing * CFrame.Angles(0, heli.turned, 0) * CFrame.Angles(heli.pitch, 0, heli.roll)
end

-- `beside`: how far the barrel is from the line through its joint.
local function aimed(base: CFrame, bone: string, at: Vector3, most: number, beside: Vector3?): CFrame
	local joint = HeliFigure.joint(base, bone)
	local way = joint:PointToObjectSpace(at)
	if way.Magnitude < 1 then
		return CFrame.identity
	end
	local unit = way.Unit
	-- It has no neck to look behind itself with.
	local function turn(): CFrame
		local yaw = math.clamp(math.atan2(-unit.X, -unit.Z), -most, most)
		local pitch = math.clamp(math.asin(unit.Y), -1.5, 0.15)
		return CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	end
	if beside then
		unit = (way - turn() * beside).Unit
	end
	return turn()
end

-- The cannon hangs on a ring under the nose: nearly all the way round.
local GUN_MOST = 2.7
local GUN_SPEED = 22 -- it is there in a fifth of a second (the first shot is HeliRules.LEAD away)

local function show(heli: Heli, dt: number, clock: number)
	heli.since += dt
	local mode = heli.mode
	local isUp = mode ~= "Down" and mode ~= "Wreck"
	local base = carry(heli, dt)
	local goal = heli.hull:GetAttribute("Spot")
	if typeof(goal) == "Vector3" then
		heli.spot = if (goal - heli.spot).Magnitude > 60 then goal else heli.spot:Lerp(goal, 1 - math.exp(-GLIDE * dt))
	end
	local spot = Vector3.new(heli.spot.X, groundAt(heli.spot.X, heli.spot.Z) + 0.14, heli.spot.Z)

	-- THE ROTORS. At full speed a disc is all there is to see of them.
	heli.pace = math.clamp(heli.pace + dt * (if mode == "Wreck" then -1.6 elseif mode == "Down" then -0.16 else 1), 0, 1)
	heli.spin += dt * ROTOR * heli.pace
	local isBlur = heli.pace > 0.55
	for _, disc in heli.figure.discs do
		local isTail = disc.Size.Y < 10
		disc.Transparency = if isBlur and not (isTail and heli.hull:GetAttribute("TailOut")) then 0.94 + 0.02 * math.sin(clock * 47) else 1
	end

	-- Where it shoots, not where the light is.
	local target = if heli.gunAt and clock < heli.gunTill then heli.gunAt else spot
	heli.gun = heli.gun:Lerp(aimed(base, "Cannon", target, GUN_MOST, MUZZLE * Vector3.new(1, 1, 0)), 1 - math.exp(-GUN_SPEED * dt))
	heli.base = base

	local look = aimed(base, "Lamp", spot, 1.9)
	HeliFigure.put(heli.figure, base, {
		Rotor = CFrame.Angles(0, heli.spin, 0),
		TailRotor = CFrame.Angles(heli.spin * TAIL_ROTOR / ROTOR, 0, 0),
		Lamp = look,
		Cannon = heli.gun,
	})

	-- THE LIGHT: white while it looks. On you it goes red at once, and then it burns.
	local isLampOut = heli.hull:GetAttribute("LampOut") == true
	local isOnYou = mode == "Lock" or mode == "Fire" or mode == "Pulse"
	local isLit = isUp and not isLampOut and mode ~= "Leave"
	local color = if mode == "Pulse" then COLD elseif isOnYou then RED else WHITE
	local lamp = HeliFigure.joint(base, "Lamp", look)
	for _, beam in heli.beams do
		beam.Enabled = isLit
	end
	heli.light.Enabled = isLit
	heli.poolLight.Enabled = isLit
	heli.lens.Color = if isLit then color else DARK
	heli.lens.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
	heli.pool.CFrame = CFrame.new(spot) * CFrame.Angles(0, 0, math.rad(90))
	heli.eye.WorldPosition = lamp * Vector3.new(0, 0, -0.8)
	if isLit then
		local isDue = clock >= heli.dustAt
		if isDue then
			heli.dustAt = clock + DUST_EVERY
		end
		for index, beam in heli.beams do
			beam.Color = ColorSequence.new(color)
			if isDue then
				beam.Transparency = clearOf(SHAFTS[index], 1 + DUST * math.noise(clock * 2.3, index * 7.1))
			end
		end
		heli.light.Color = color
		heli.light.Brightness = if isOnYou then 4 else 10 -- red at full strength leaves nothing else to see
		heli.poolLight.Color = color
		local from = lamp.Position
		local long = (spot - from).Magnitude
		if long > 1 then
			(heli.light.Parent :: BasePart).CFrame = CFrame.lookAt(from + (spot - from).Unit * math.max(1.4, long - 56), spot)
			heli.light.Angle = math.clamp(math.deg(2 * math.atan(HeliRules.WIDE / math.min(long, 56))) + 3, 5, 90)
		end
	end
	-- Without it there is only a thread, and only when it means it.
	local cannon = HeliFigure.joint(base, "Cannon", heli.gun)
	heli.thread.Enabled = isUp and isLampOut and isOnYou
	if heli.thread.Attachment0 then
		(heli.thread.Attachment0 :: Attachment).WorldPosition = cannon * MUZZLE
	end
	heli.thread.Color = ColorSequence.new(if mode == "Pulse" then COLD else RED)

	-- WHAT COMES OFF IT
	local health = (heli.hull:GetAttribute("Health") or 1) :: number
	heli.smoke.Enabled = health < HeliRules.HURT or heli.hull:GetAttribute("EngineOut") == true or not isUp
	heli.fire.Enabled = not isUp
	local floor = groundAt(base.Position.X, base.Position.Z)
	heli.ground.CFrame = CFrame.new(base.Position.X, floor + 0.6, base.Position.Z)
	heli.dust.Enabled = mode ~= "Wreck" and base.Position.Y - floor < 48
	if clock > heli.popsAt and (health < 0.3 or not isUp) then
		heli.popsAt = clock + 0.35 + math.random() * (if mode == "Wreck" then 4 else 1)
		WalkerFx.sparks((base * CFrame.new(0, 2.4, 3)).Position, math.random(5, 12))
	end

	-- WHAT IT SOUNDS LIKE
	local swell = 0.5 + 0.5 * math.sin(clock * BEAT * heli.pace * math.pi * 2)
	heli.wind.player.Volume = heli.wind.volume * heli.pace * (0.3 + 0.7 * swell * swell)
	heli.turbine.player.Volume = heli.turbine.volume * heli.pace
	heli.turbine.player.PlaybackSpeed = 0.7 + 0.8 * heli.pace
	local climb = math.clamp(heli.since / HeliRules.TELL_ALONE, 0, 1)
	heli.tone.player.Volume = if mode == "Lock" then heli.tone.volume * (0.5 + 0.5 * climb) elseif mode == "Pulse" then heli.tone.volume elseif mode == "Down" then 0.4 else 0
	heli.tone.player.PlaybackSpeed = if mode == "Down" then math.max(0.35, 1.5 - heli.since * 0.3) elseif mode == "Pulse" then 1.5 - 0.9 * climb else 0.9 + 1.1 * climb

	if mode == "Wreck" and not heli.isBroken then
		heli.isBroken = true
		-- Its rotor goes to pieces on the ground.
		throw(heli.figure.blades, 5, 46)
		throw(heli.figure.parts, 9, 30)
		hide(heli.figure.blades)
		for _, part in heli.figure.slit do
			part.Color = DARK
			part.Material = Enum.Material.SmoothPlastic
		end
	end
end

-- THE BURST ----------------------------------------------------------------------------------

local function trace(from: Vector3, to: Vector3)
	local way = to - from
	local p = pane("HeliRound", Vector3.new(0.16, 0.16, math.min(16, way.Magnitude)))
	p.Material = Enum.Material.Neon
	p.Color = TRACER
	p.Transparency = 0.15
	local began = os.clock()
	local link: RBXScriptConnection
	link = RunService.RenderStepped:Connect(function()
		local share = (os.clock() - began) / ROUND_FLIES
		if share >= 1 then
			link:Disconnect()
			p:Destroy()
			return
		end
		p.CFrame = CFrame.lookAt(from + way * share, to)
	end)
end

local function land(at: Vector3)
	WalkerFx.dust(at, 7, 3.2)
	WalkerFx.sparks(at, 9)
	Foley.at("HeliRound", at)
	local camera = Workspace.CurrentCamera
	local far = if camera then (camera.CFrame.Position - at).Magnitude else math.huge
	if far < 60 then
		Cinema.shake(0.16 * (1 - far / 60))
	end
end

local function burst(points: { Vector3 })
	-- There is only ever one of them.
	local heli: Heli? = nil
	for _, it in helis do
		heli = it
	end
	if not heli then
		return
	end
	local it = heli
	it.burst += 1
	local own = it.burst
	local places = {}
	for index, point in points do
		places[index] = Vector3.new(point.X, math.max(groundAt(point.X, point.Z), point.Y), point.Z) -- or a roof
	end
	it.gunAt, it.gunTill = places[1], os.clock() + HeliRules.LEAD + #places * HeliRules.GAP + 0.3
	for index, at in places do
		task.delay(math.max(0, HeliRules.LEAD + (index - 1) * HeliRules.GAP - ROUND_FLIES), function()
			if it.burst ~= own or helis[it.hull] ~= it then
				return
			end
			-- Out of the barrel as it is seen, and on to the next one.
			it.gunAt = places[index + 1] or at
			-- On the very place, not nearly there.
			it.gun = aimed(it.base, "Cannon", at, GUN_MOST, MUZZLE * Vector3.new(1, 1, 0))
			local muzzle = HeliFigure.joint(it.base, "Cannon", it.gun) * MUZZLE
			WalkerFx.flash(muzzle, TRACER)
			Foley.at("HeliShot", muzzle)
			trace(muzzle, at)
			task.wait(ROUND_FLIES)
			land(at)
		end)
	end
end

local started = false
function Helicopter.start(round: Instance)
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "HelicopterFx"
	folder.Parent = Workspace
	CollectionService:GetInstanceAddedSignal("Helicopter"):Connect(function(hull: Instance)
		add(hull)
	end)
	CollectionService:GetInstanceRemovedSignal("Helicopter"):Connect(remove)
	for _, hull in CollectionService:GetTagged("Helicopter") do
		task.spawn(add, hull)
	end
	RunService.RenderStepped:Connect(function(dt: number)
		local clock = os.clock()
		for hull, heli in helis do
			if hull.Parent == nil or heli.body.Parent == nil then
				remove(hull)
			else
				show(heli, dt, clock)
			end
		end
	end)
	-- Only on the wide map is there one at all.
	task.spawn(function()
		local fire = round:WaitForChild("HeliFire", 30)
		if fire and fire:IsA("RemoteEvent") then
			fire.OnClientEvent:Connect(function(points: unknown)
				if type(points) == "table" then
					burst(points :: any)
				end
			end)
		end
	end)
end

return Helicopter
