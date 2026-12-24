--!strict
-- What the three missions look and sound like from here (shared/Hideouts.luau). The
-- station's search lamps are turned on every screen by itself, so their light glides:
-- the server only says where its middle is (server/Sneak.luau). And what the strike
-- tells every screen about the breaker, the screen and the convoy.
--
-- All sounds are ones the game has already.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Hideouts = require(ReplicatedStorage.Shared.Hideouts)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local Loads = require(script.Parent.Loads)
local Sounds = require(script.Parent.Sounds)
local SoundSwap = require(script.Parent.SoundSwap)

type Lamp = { model: Model, glow: BasePart?, beam: Beam, far: Attachment, pool: Part, light: SpotLight, spot: Vector3, look: string }

local COLORS: { [string]: Color3 } = {
	Sweep = Color3.fromRGB(214, 232, 255),
	Watch = Color3.fromRGB(255, 176, 70),
	Alarm = Color3.fromRGB(255, 45, 30),
}
local DARK = Color3.fromRGB(38, 41, 46)
local GLIDE = 9 -- how fast a light goes to where the server says
local SEEN_FAR = 420 -- further away nothing of them is turned
local ENGINE = 9112736299 -- the recording the army truck has (TruckControls.luau)
local FAR = 170 -- and nothing of the convoy is felt
-- What is heard for what the server tells, and what is played until that is there.
local HEARD: { [string]: { foley: string?, sound: string?, shake: number? } } = {
	Seen = { sound = "Alert" },
	Alarm = { sound = "Klaxon", shake = 0.3 },
	LampOut = { foley = "Smash" },
	Breaker = { foley = "Lever", sound = "Breaker" },
	Screen = { foley = "MotorDoor" },
	Wave = {},
	Engines = { foley = "TruckDoor" },
	Ram = { foley = "CarCrash", sound = "Strike", shake = 0.7 },
	Wheel = { foley = "PryBreak", shake = 0.25 },
	Opens = { foley = "Slam", shake = 0.35 },
}

local HideoutFx = {}
HideoutFx.HEARD = HEARD

local function makeLamp(model: Model): Lamp?
	local body = model:WaitForChild("Body", 10)
	if not body or not body:IsA("BasePart") then
		return nil
	end
	local wide = Hideouts.SNEAK.WIDE
	-- The front of the lamp is its -Z.
	local eye = Instance.new("Attachment")
	eye.Position = Vector3.new(0, 0, -1.4)
	eye.Parent = body
	local pool = Instance.new("Part")
	pool.Name = "LampLight"
	pool.Shape = Enum.PartType.Cylinder
	pool.Anchored = true
	pool.CanCollide = false
	pool.CanQuery = false
	pool.CanTouch = false
	pool.CastShadow = false
	pool.Size = Vector3.new(0.06, wide * 2, wide * 2)
	pool.Material = Enum.Material.Neon
	pool.Transparency = 1
	pool.Parent = Workspace
	local far = Instance.new("Attachment")
	far.Parent = pool
	local beam = Instance.new("Beam")
	beam.Attachment0 = eye
	beam.Attachment1 = far
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Width0 = 2
	beam.Width1 = wide * 2
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Transparency = NumberSequence.new(0.78, 0.94)
	beam.Enabled = false
	beam.Parent = body
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Range = 60
	light.Brightness = 9
	light.Shadows = true
	light.Enabled = false
	light.Parent = body
	local glow = model:FindFirstChild("Glow", true)
	return {
		model = model,
		glow = if glow and glow:IsA("BasePart") then glow else nil,
		beam = beam,
		far = far,
		pool = pool,
		light = light,
		spot = (model:GetAttribute("Spot") or Vector3.zero) :: Vector3,
		look = "Off",
	}
end

local function setLook(lamp: Lamp, look: string)
	lamp.look = look
	local isOn = look ~= "Off"
	local color = COLORS[look] or DARK
	lamp.beam.Enabled = isOn
	lamp.beam.Color = ColorSequence.new(color)
	lamp.light.Enabled = isOn
	lamp.light.Color = color
	lamp.pool.Color = color
	lamp.pool.Transparency = if isOn then 0.72 else 1
	if lamp.glow then
		lamp.glow.Color = color
		lamp.glow.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

local function turn(lamp: Lamp, dt: number)
	local goal = lamp.model:GetAttribute("Spot")
	if typeof(goal) == "Vector3" then
		lamp.spot = if (goal - lamp.spot).Magnitude > 40 then goal else lamp.spot:Lerp(goal, 1 - math.exp(-GLIDE * dt))
	end
	local body = lamp.model.PrimaryPart
	if not body then
		return
	end
	local from = body.Position
	lamp.model:PivotTo(CFrame.lookAt(from, lamp.spot))
	lamp.pool.CFrame = CFrame.new(lamp.spot + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local long = (lamp.spot - from).Magnitude
	lamp.light.Angle = math.deg(2 * math.atan(Hideouts.SNEAK.WIDE / long)) + 3
end

local started = false
function HideoutFx.start(round: Instance)
	if started then
		return
	end
	started = true

	-- THE LAMPS
	local lamps: { Lamp } = {}
	local function add(model: Instance)
		if model:IsA("Model") then
			local lamp = makeLamp(model)
			if lamp then
				table.insert(lamps, lamp)
				local function read()
					setLook(lamp, (model:GetAttribute("Look") or "Off") :: string)
				end
				model:GetAttributeChangedSignal("Look"):Connect(read)
				read()
			end
		end
	end
	CollectionService:GetInstanceAddedSignal("SearchLamp"):Connect(add)
	for _, model in CollectionService:GetTagged("SearchLamp") do
		task.spawn(add, model)
	end
	RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		for _, lamp in lamps do
			if lamp.look ~= "Off" and camera and (camera.CFrame.Position - lamp.spot).Magnitude < SEEN_FAR then
				turn(lamp, dt)
			end
		end
	end)

	-- THE CONVOY is heard from far off.
	local engines: { [Instance]: AudioEmitter } = {}
	CollectionService:GetInstanceAddedSignal("ConvoyEngine"):Connect(function(part: Instance)
		local emitter = Instance.new("AudioEmitter")
		emitter.AudioInteractionGroup = "Rogue"
		emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
		emitter.DistanceAttenuationBounds = NumberRange.new(14, 190)
		emitter.Parent = part
		local p = Instance.new("AudioPlayer")
		p.Looping = true
		p.Volume = 0.9
		p.PlaybackSpeed = 0.9
		p.Parent = emitter
		local wire = Instance.new("Wire")
		wire.SourceInstance = p
		wire.TargetInstance = emitter
		wire.Parent = emitter
		engines[part] = emitter
		task.spawn(function()
			Loads.set(p, SoundSwap.asset(ENGINE))
			if p.Parent then
				p:Play()
			end
		end)
	end)
	CollectionService:GetInstanceRemovedSignal("ConvoyEngine"):Connect(function(part: Instance)
		local emitter = engines[part]
		engines[part] = nil
		if emitter then
			emitter:Destroy()
		end
	end)

	-- WHAT HAPPENS
	task.spawn(function()
		local signal = round:WaitForChild("SortieAction") :: RemoteEvent
		signal.OnClientEvent:Connect(function(what: unknown, at: unknown)
			local entry = if type(what) == "string" then HEARD[what] else nil
			local camera = Workspace.CurrentCamera
			if not entry or typeof(at) ~= "Vector3" or not camera then
				return
			end
			local away = (camera.CFrame.Position - at).Magnitude
			if away > FAR then
				return
			end
			local isHeard = entry.foley ~= nil and Foley.at(entry.foley, at)
			if entry.sound and (not isHeard or what == "Ram") then
				Sounds.play(entry.sound)
			end
			if entry.shake then
				Cinema.shake(entry.shake * (1 - away / FAR))
			end
		end)
	end)
end

return HideoutFx
