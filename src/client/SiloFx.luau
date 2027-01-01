--!strict
-- The missile field on this screen: what is seen and heard of the silos, from anywhere
-- on the map. The field is built by server/SiloField.luau, and the rules are in
-- shared/Silo.luau. All of it follows one attribute of the round, `Silo`:
--
--   Shut    nothing. Not one thing in here runs, and there is not one light
--   Open    one long wail. The doors slide apart, light comes up out of the tubes, the
--           beacons turn, and a lift brings the noses out
--   Count   the wail again. Steam, the board counts, the lamps in the ground light up
--           round the clock, and a rumble that grows until the ground shakes
--   Gone    they leave one after the other, each on its own fire. Then it is dark and quiet
--
-- Back to Shut from Open: the steam dies, the noses sink and the doors close.
-- Back to Shut from Count is the crew stopping it, and that is the big moment (Samuel, Dec
-- 25: it was "anticlimactic"). The engines have caught already. They burn, held down, and
-- choke. The missiles drop, and the doors slam over them, one, two, three. Whoever is at
-- the base sees it from the field. Any key ends that.
-- Back from Gone, or when a game ends, it is all as before at once.
--
-- No alarm that goes on and on, and no beat: it wails, and then it is the rumble that
-- says how long there is. All recordings are ones the game has already.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local FireLook = require(game:GetService("ReplicatedStorage").Shared.FireLook)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)
local SoundSwap = require(script.Parent.SoundSwap)

local SiloFx = {}

-- As in server/SiloField.luau.
local SLIDE, LIFT, LAMPS = 8.4, 11, 12
SiloFx.DOOR_SECONDS, SiloFx.LIFT_SECONDS = 4, 3
SiloFx.CLOSE_SECONDS = 3
-- The launch: seconds between two, how long one waits in its own fire, how hard it
-- climbs, how long until it is out of sight, and when all of it is over.
SiloFx.BETWEEN, SiloFx.HOLD, SiloFx.CLIMB, SiloFx.FLIGHT, SiloFx.OVER = 1.4, 0.5, 60, 5, 8.5
-- Seconds before launch from which the camera shakes, and it is loud.
local SHAKES, GROWS = 16, 60
-- The stop, in seconds after it: the fire chokes, the noses are down, the first doors
-- slam, how long that takes, how long until the next ones, and when it is over.
SiloFx.CHOKE, SiloFx.DROPPED, SiloFx.SLAM, SiloFx.SLAMS, SiloFx.NEXT, SiloFx.STILL = 1.5, 2.05, 2.1, 0.32, 0.5, 4.6
local WATCH_REACH = 100 -- from the hall: whoever is further out keeps the wheel
local WAIL = 7 -- seconds of the siren, then it fades

-- Air Raid Siren Old Fashioned 1, as in SoundSwap.luau. Spaceship Interior Rocket Engine
-- Constant 2, the thunderous one, as in WorldSounds.luau. Water Wake Constant 2, a hiss.
local SIREN, RUMBLE, STEAM = 9113073742, 9112812233, 9120610374
local SMOKE_IMAGE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE_IMAGE = "rbxasset://textures/particles/fire_main.dds"

local WARM = Color3.fromRGB(255, 196, 124)
local HOT = Color3.fromRGB(255, 236, 214)
local AMBER = Color3.fromRGB(255, 160, 60)
local RED = Color3.fromRGB(255, 52, 34)
local FIRE = Color3.fromRGB(255, 156, 74)
local GLASS = Color3.fromRGB(150, 32, 26) -- as the server built them
local LAMP_OFF = Color3.fromRGB(58, 56, 50)

type State = { stage: string, try: number, launchAt: number }
type Fx = {
	light: PointLight, -- out of the tube
	shaft: Beam,
	steam: ParticleEmitter,
	burst: ParticleEmitter, -- out over the ground as it leaves
	turning: SpotLight,
	rays: { Beam },
	fire: ParticleEmitter,
	trail: ParticleEmitter,
	plume: Beam,
	blaze: PointLight,
}
type Silo = {
	model: Instance,
	middle: Vector3,
	leaves: { { model: Model, home: CFrame, way: number } },
	missile: Model,
	home: CFrame,
	rings: { BasePart },
	lamps: { BasePart },
	beacon: BasePart,
	head: BasePart,
	headHome: CFrame,
	fx: Fx?,
	isAway: boolean, -- its engine is lit
	lit: number, -- lamps in the ground
	glow: number, -- in the tube
}
type Loop = { player: AudioPlayer, emitter: AudioEmitter }

function SiloFx.read(value: unknown): State
	local none = { stage = "Shut", try = 0, launchAt = 0 }
	if type(value) ~= "string" or value == "" then
		return none
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	if not ok or type(data) ~= "table" or type(data.stage) ~= "string" then
		return none
	end
	return { stage = data.stage, try = tonumber(data.try) or 0, launchAt = tonumber(data.launchAt) or 0 }
end

-- How much of it reaches somebody this far away. It is never nothing.
function SiloFx.share(away: number): number
	return 1 - 0.7 * math.clamp((away - 140) / 560, 0, 1)
end

-- From 0 to 1 as the launch comes nearer.
function SiloFx.near(left: number): number
	return math.clamp(1 - left / GROWS, 0, 1)
end

-- How high one is, so long after its engine was lit.
function SiloFx.height(since: number): number
	return 0.5 * SiloFx.CLIMB * math.max(0, since - SiloFx.HOLD) ^ 2
end

local function smooth(t: number): number
	return t * t * (3 - 2 * t)
end

local function toward(now: number, goal: number, step: number): number
	return if now < goal then math.min(goal, now + step) else math.max(goal, now - step)
end

-- WHAT IS PUT ON THE FIELD, the first time it is needed ------------------------------

local function spot(parent: BasePart, at: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Parent = parent
	a.WorldPosition = at
	return a
end

local function light(parent: Instance, color: Color3, range: number): PointLight
	local made = Instance.new("PointLight")
	made.Color = color
	made.Range = range
	made.Brightness = 0
	made.Shadows = false
	made.Enabled = false
	made.Parent = parent
	return made
end

local function smoke(parent: Instance, name: string, from: Color3, to: Color3): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = SMOKE_IMAGE
	e.Color = ColorSequence.new(from, to)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-24, 24)
	e.LightInfluence = 0.6
	e.Rate = 0
	e.Enabled = false
	e.Parent = parent
	return e
end

local function beam(parent: Instance, a: Attachment, b: Attachment, wide: number, wideTo: number, color: ColorSequence, clear: NumberSequence): Beam
	local made = Instance.new("Beam")
	made.Attachment0 = a
	made.Attachment1 = b
	made.Width0 = wide
	made.Width1 = wideTo
	made.Color = color
	made.Transparency = clear
	made.FaceCamera = true
	made.Segments = 1
	made.LightEmission = 1
	made.LightInfluence = 0
	made.Enabled = false
	made.Parent = parent
	return made
end

local function dress(silo: Silo): Fx
	local floor = silo.model:FindFirstChild("Floor") :: BasePart
	local middle = silo.middle
	local mouth = spot(floor, middle + Vector3.new(0, 4.4, 0))
	local steam = smoke(mouth, "Steam", Color3.fromRGB(206, 210, 212), Color3.fromRGB(150, 156, 162))
	steam.Lifetime = NumberRange.new(2.6, 4.6)
	steam.LightInfluence = 0.2 -- the lamps in the tube burn it out to white otherwise
	steam.Speed = NumberRange.new(5, 11)
	steam.SpreadAngle = Vector2.new(34, 34)
	steam.Drag = 0.7
	steam.Acceleration = Vector3.new(1.4, 1.2, 0)
	steam.Size = NumberSequence.new(4, 15)
	steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.2, 0.66), NumberSequenceKeypoint.new(1, 1) })
	local burst = smoke(mouth, "Burst", Color3.fromRGB(214, 178, 142), Color3.fromRGB(96, 92, 90))
	burst.Lifetime = NumberRange.new(3, 6)
	burst.Speed = NumberRange.new(24, 58)
	burst.SpreadAngle = Vector2.new(86, 86)
	burst.Drag = 1.8
	burst.Acceleration = Vector3.new(0, 1.5, 0)
	burst.Size = NumberSequence.new(8, 30)
	burst.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.4, 0.5), NumberSequenceKeypoint.new(1, 1) })
	local shaft = beam(
		floor,
		spot(floor, middle + Vector3.new(0, 1, 0)),
		spot(floor, middle + Vector3.new(0, 62, 0)),
		11,
		19,
		ColorSequence.new(WARM),
		NumberSequence.new(0.7, 1)
	)

	-- The beacon: a lamp that turns, and what of its light hangs in the air.
	local head = silo.head
	local turning = Instance.new("SpotLight")
	turning.Face = Enum.NormalId.Front
	turning.Angle = 70
	turning.Range = 46
	turning.Brightness = 3.5
	turning.Color = RED
	turning.Shadows = false
	turning.Enabled = false
	turning.Parent = head
	local rays: { Beam } = {}
	for way = -1, 1, 2 do
		local from, to = Instance.new("Attachment"), Instance.new("Attachment")
		to.Position = Vector3.new(0, 0, way * 17)
		from.Parent, to.Parent = head, head
		table.insert(rays, beam(head, from, to, 0.6, 5, ColorSequence.new(RED), NumberSequence.new(0.55, 1)))
	end

	-- The engine.
	local bell = (silo.missile:FindFirstChild("DecorBell") or silo.missile.PrimaryPart) :: BasePart
	local tail = bell.Position - Vector3.new(0, 1, 0)
	local nozzle = spot(bell, tail)
	local plume = beam(
		bell,
		nozzle,
		spot(bell, tail - Vector3.new(0, 34, 0)),
		4.6,
		9,
		ColorSequence.new(Color3.fromRGB(255, 246, 224), FIRE),
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.35, 0.25), NumberSequenceKeypoint.new(1, 1) })
	)
	local fire = Instance.new("ParticleEmitter")
	fire.Name = "Fire"
	fire.Texture = FIRE_IMAGE
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 232, 178), Color3.fromRGB(230, 74, 20))
	fire.LightEmission = 0.9
	fire.EmissionDirection = Enum.NormalId.Bottom
	fire.Lifetime = NumberRange.new(0.3, 0.6)
	fire.Speed = NumberRange.new(34, 60)
	fire.SpreadAngle = Vector2.new(9, 9)
	fire.Rotation = NumberRange.new(0, 360)
	fire.Size = NumberSequence.new(6, 2)
	fire.Transparency = NumberSequence.new(0.1, 1)
	fire.Rate = 70
	FireLook.dress(fire, "Rolling", 1.2)
	fire.Enabled = false
	fire.Parent = nozzle
	local trail = smoke(nozzle, "Trail", Color3.fromRGB(236, 196, 158), Color3.fromRGB(120, 118, 118))
	trail.Lifetime = NumberRange.new(4, 7)
	trail.Speed = NumberRange.new(2, 9)
	trail.SpreadAngle = Vector2.new(180, 180)
	trail.Size = NumberSequence.new(7, 24)
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.5, 0.6), NumberSequenceKeypoint.new(1, 1) })
	trail.Rate = 38

	return {
		light = light(mouth, WARM, 28),
		shaft = shaft,
		steam = steam,
		burst = burst,
		turning = turning,
		rays = rays,
		fire = fire,
		trail = trail,
		plume = plume,
		blaze = light(nozzle, FIRE, 60),
	}
end

-- THE FIELD, as the server left it. Nil if a part of it is missing.
local function find(field: Instance): { Silo }
	local list: { Silo } = {}
	for _, model in field:GetChildren() do
		if not string.match(model.Name, "^Silo%d") then
			continue
		end
		local missile = model:WaitForChild("Missile") :: Model
		local floor = model:WaitForChild("Floor") :: BasePart
		local head = model:WaitForChild("BeaconHead") :: BasePart
		local leaves = {}
		for way, name in { [-1] = "LeafNorth", [1] = "LeafSouth" } do
			local leaf = model:WaitForChild(name) :: Model
			table.insert(leaves, { model = leaf, home = leaf:GetPivot(), way = way })
		end
		local lamps: { BasePart } = {}
		local lampModel = model:WaitForChild("Lamps")
		for index = 1, LAMPS do
			table.insert(lamps, lampModel:WaitForChild(tostring(index)) :: BasePart)
		end
		table.insert(list, {
			model = model,
			middle = floor.Position,
			leaves = leaves,
			missile = missile,
			home = missile:GetPivot(),
			rings = model:WaitForChild("TubeRing"):GetChildren() :: any,
			lamps = lamps,
			beacon = model:WaitForChild("Beacon") :: BasePart,
			head = head,
			headHome = head.CFrame,
			fx = nil,
			isAway = false,
			lit = -1,
			glow = 0,
		})
	end
	table.sort(list, function(a, b)
		return a.middle.X < b.middle.X
	end)
	return list
end

local function setLit(p: BasePart, isOn: boolean, color: Color3)
	p.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Color = color
end

local started = false
function SiloFx.start(round: Instance)
	if started then
		return
	end
	started = true

	local silos: { Silo } = {}
	local label: TextLabel? = nil
	local center = Vector3.zero
	local state: State = SiloFx.read(nil)
	local doors, lift = 0, 0 -- 0 shut and down, 1 open and up
	local goneAt = 0 -- os.clock() of the first engine
	local stoppedAt: number? = nil -- of the crew stopping it
	local slammed = 0
	local countFull = 1 -- seconds the ring of lamps stands for
	local held = 0 -- the shake there is now
	local turn = 0
	local isMoving, isLifting = false, false -- heard already
	local link: RBXScriptConnection? = nil

	-- SOUND. Each loop stands on the field, so it comes from there, and it carries far.
	local loops: { [string]: Loop } = {}
	local wails = 0
	local function loop(name: string, id: number, group: string, near: number, isLoop: boolean): Loop
		local known = loops[name]
		if known then
			return known
		end
		local emitter = Instance.new("AudioEmitter")
		emitter.AudioInteractionGroup = group
		emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
		emitter.DistanceAttenuationBounds = NumberRange.new(near, 4000)
		emitter.Parent = silos[math.ceil(#silos / 2)].head
		local p = Instance.new("AudioPlayer")
		p.Name = `Silo{name}`
		p.Looping = isLoop
		p.Volume = 0
		p.Parent = emitter
		local wire = Instance.new("Wire")
		wire.SourceInstance = p
		wire.TargetInstance = emitter
		wire.Parent = emitter
		local made: Loop = { player = p, emitter = emitter }
		loops[name] = made
		task.spawn(Loads.set, p, SoundSwap.asset(id), true)
		return made
	end
	local function setLoop(name: string, id: number, near: number, volume: number, speed: number)
		if volume <= 0 and not loops[name] then
			return
		end
		local it = loop(name, id, "Rogue", near, true)
		local p = it.player
		if it.emitter.DistanceAttenuationBounds.Min ~= near then
			it.emitter.DistanceAttenuationBounds = NumberRange.new(near, 4000)
		end
		p.Volume = volume
		p.PlaybackSpeed = speed
		if volume > 0 and not p.IsPlaying and p.IsReady then
			p:Play()
		elseif volume <= 0 and p.IsPlaying then
			p:Stop()
		end
	end
	-- It winds up once and dies away.
	local function wail(volume: number)
		wails += 1
		local mine = wails
		local p = loop("Siren", SIREN, "RogueAlarm", 170, false).player
		task.spawn(function()
			if not SoundSwap.waitReady(p, 4) or mine ~= wails then
				return
			end
			p:Stop()
			p.TimePosition = 0
			TweenService:Create(p, TweenInfo.new(0), { Volume = volume }):Play()
			p:Play()
			Mix.hold("Alarm", 3)
			task.wait(WAIL)
			if mine == wails then
				TweenService:Create(p, TweenInfo.new(2.5), { Volume = 0 }):Play()
				task.wait(2.5)
				if mine == wails then
					p:Stop()
				end
			end
		end)
	end
	local function hush(seconds: number)
		wails += 1
		local mine = wails
		local siren = loops.Siren
		if siren and siren.player.IsPlaying then
			TweenService:Create(siren.player, TweenInfo.new(seconds), { Volume = 0 }):Play()
			task.delay(seconds, function()
				if mine == wails then
					siren.player:Stop()
				end
			end)
		end
	end

	local function away(): number
		local camera = Workspace.CurrentCamera
		return if camera then (camera.CFrame.Position - center).Magnitude else 0
	end
	-- Those recordings are made for something close by, so it is played from nearer, on
	-- the way to where it is, and quieter.
	local function heard(name: string, volume: number)
		local camera = Workspace.CurrentCamera
		if camera and #silos > 0 then
			local from = camera.CFrame.Position
			local far = (center - from).Magnitude
			local at = if far > 40 then from + (center - from) / far * 40 else center
			Foley.at(name, at, volume * SiloFx.share(far) ^ 2)
		end
	end
	-- Keeps the shake at this level for as long as it is asked for.
	local function shakeAt(level: number, dt: number)
		held = math.max(0, held - dt * 1.3)
		if held < level then
			Cinema.shake(level - held)
			held = level
		end
	end

	local function placeMissile(silo: Silo, offset: Vector3, lean: number)
		local at = silo.home.Position
		silo.missile:PivotTo(CFrame.new(at + offset) * CFrame.Angles(lean, 0, 0) * CFrame.new(-at) * silo.home)
	end
	local function place()
		local slide, up = smooth(doors) * SLIDE, smooth(lift) * LIFT
		for _, silo in silos do
			for _, leaf in silo.leaves do
				leaf.model:PivotTo(CFrame.new(0, 0, leaf.way * slide) * leaf.home)
			end
			if not silo.isAway then
				placeMissile(silo, Vector3.new(0, up, 0), 0)
			end
		end
	end

	-- What only changes with the stage.
	local function setLook()
		local stage = state.stage
		local isAlert = stage ~= "Shut"
		for _, silo in silos do
			silo.lit = -1
			setLit(silo.beacon, isAlert and stage ~= "Gone", if isAlert and stage ~= "Gone" then RED else GLASS)
			local fx = silo.fx
			if fx then
				fx.turning.Enabled = isAlert and stage ~= "Gone"
				for _, ray in fx.rays do
					ray.Enabled = isAlert and stage ~= "Gone"
				end
				fx.steam.Enabled = stage == "Open" or stage == "Count"
				fx.steam.Rate = if stage == "Count" then 14 else 2
			end
		end
		if label and stage ~= "Count" then
			label.Text = ""
		end
	end

	local function lampsTo(silo: Silo, count: number, color: Color3)
		if silo.lit ~= count then
			silo.lit = count
			for index, lamp in silo.lamps do
				setLit(lamp, index <= count, if index <= count then color else LAMP_OFF)
			end
		end
	end

	-- The light in the tubes, 0 to 1 and over.
	local function glow(silo: Silo, level: number, color: Color3)
		local fx = silo.fx
		-- In small steps: most of the time it stands still.
		local rounded = math.ceil(level * 25 - 0.01) / 25
		if not fx or silo.glow == rounded then
			return
		end
		silo.glow = rounded
		local isOn = rounded > 0
		if fx.light.Enabled ~= isOn then
			fx.light.Enabled = isOn
			fx.shaft.Enabled = isOn
			for _, p in silo.rings do
				setLit(p, isOn, if isOn then color else LAMP_OFF)
			end
		end
		if isOn then
			fx.light.Color = color
			fx.light.Brightness = 0.9 * rounded -- the baked concrete is pale: more and it is all white
			fx.shaft.Color = ColorSequence.new(color)
			fx.shaft.Transparency = NumberSequence.new(math.clamp(1 - 0.15 * rounded, 0.35, 1), 1)
		end
	end

	-- One of them, so long after its own engine was lit. True once it is out of sight.
	local function fly(silo: Silo, since: number): boolean
		local fx = silo.fx
		if not fx or since < 0 then
			return false
		end
		local isOut = since >= SiloFx.FLIGHT
		if not silo.isAway then
			silo.isAway = true
			if not isOut then
				fx.burst.Enabled, fx.burst.Rate = true, 60
				fx.fire.Enabled, fx.trail.Enabled, fx.plume.Enabled, fx.blaze.Enabled = true, true, true, true
				heard("Blast", 1)
				Cinema.kick(3 * SiloFx.share(away()))
			end
		end
		if isOut then
			fx.fire.Enabled, fx.trail.Enabled, fx.plume.Enabled, fx.blaze.Enabled = false, false, false, false
			fx.burst.Enabled = false
			-- Under the ground again, where nobody sees it, until there is a new game.
			placeMissile(silo, Vector3.zero, 0)
			return true
		end
		local high = SiloFx.height(since)
		-- It leans to the south as it climbs, over the hills.
		local past = math.max(0, since - 1.6)
		placeMissile(silo, Vector3.new(0, LIFT + high, 6 * past * past), math.rad(math.min(9, 4 * past)))
		fx.blaze.Brightness = 10 * math.clamp(since / 0.3, 0, 1) * (0.9 + 0.1 * math.noise(since * 5, 3))
		fx.burst.Enabled = since < 1.7
		return false
	end

	local function rest()
		for _, silo in silos do
			silo.isAway = false
			local fx = silo.fx
			if fx then
				fx.fire.Enabled, fx.trail.Enabled, fx.plume.Enabled, fx.blaze.Enabled = false, false, false, false
				fx.burst.Enabled = false
				silo.head.CFrame = silo.headHome
			end
			glow(silo, 0, WARM)
			lampsTo(silo, 0, AMBER)
		end
		setLoop("Rumble", RUMBLE, 150, 0, 1)
		setLoop("Steam", STEAM, 60, 0, 1)
		held = 0
	end
	local function stop()
		rest()
		if link then
			link:Disconnect()
			link = nil
		end
	end

	-- The field, for whoever is at the base with nothing in their hands.
	local function watch()
		local me = Players.LocalPlayer
		local body = me and me.Character
		local root = body and body:FindFirstChild("HumanoidRootPart")
		local humanoid = body and body:FindFirstChildOfClass("Humanoid")
		if not (root and root:IsA("BasePart") and humanoid) or humanoid.Health <= 0 or humanoid.SeatPart or root.Position.Magnitude > WATCH_REACH then
			return
		end
		task.wait(0.15)
		local release = Cinema.hold()
		if not release then
			return
		end
		local began = os.clock()
		local isSkipped = false
		local link_ = UserInputService.InputBegan:Connect(function(input)
			if os.clock() - began > 0.7 and Cinema.isPress(input) then
				isSkipped = true
			end
		end)
		local function isLive(): boolean
			return stoppedAt ~= nil and not isSkipped and humanoid.Health > 0
		end
		-- Low over the ground, the three of them in a row. Then up, as they shut.
		local ok, err = pcall(Cinema.shoot, {
			from = CFrame.lookAt(center + Vector3.new(-58, 7, -46), center + Vector3.new(-6, 7, 0)),
			to = CFrame.lookAt(center + Vector3.new(-40, 21, -58), center + Vector3.new(4, 1, 0)),
			seconds = SiloFx.STILL - 0.5,
			view = 58,
		} :: any, began, isLive)
		link_:Disconnect()
		release()
		if not ok then
			warn("SiloFx: " .. tostring(err))
		end
	end

	-- They were nearly away. True once it is all over.
	local function choke(since: number, dt: number): boolean
		local share = SiloFx.share(away())
		local isBurning = since < SiloFx.CHOKE
		local drop = math.clamp((since - SiloFx.CHOKE) / (SiloFx.DROPPED - SiloFx.CHOKE), 0, 1) ^ 2
		for index, silo in silos do
			local fx = silo.fx
			if fx then
				fx.fire.Enabled, fx.burst.Enabled, fx.blaze.Enabled = isBurning, isBurning, isBurning
				fx.burst.Rate = 40
				fx.blaze.Brightness = 7 * math.clamp(since / 0.2, 0, 1) * (0.75 + 0.5 * math.noise(since * 14, index))
				fx.steam.Rate = if isBurning then 30 else 8
				if since >= SiloFx.SLAM + index * SiloFx.NEXT then
					fx.steam.Enabled = false
				end
			end
			-- It strains against the ground, and then it has nothing left.
			local strain = if isBurning then 0.5 * math.noise(since * 20, index) + 0.8 * math.clamp(since / SiloFx.CHOKE, 0, 1) else 0.8 * (1 - drop)
			placeMissile(silo, Vector3.new(0, smooth(lift) * LIFT * (1 - drop) + strain * lift, 0), 0)
			local shut = math.clamp((since - SiloFx.SLAM - (index - 1) * SiloFx.NEXT) / SiloFx.SLAMS, 0, 1)
			for _, leaf in silo.leaves do
				leaf.model:PivotTo(CFrame.new(0, 0, leaf.way * smooth(doors) * SLIDE * (1 - shut * shut)) * leaf.home)
			end
			glow(silo, if isBurning then 3 else math.max(0, 1 - drop) * (1 - shut), if isBurning then FIRE else WARM)
			if shut >= 1 and slammed < index then
				slammed = index
				setLit(silo.beacon, false, GLASS)
				if fx then
					fx.turning.Enabled = false
					for _, ray in fx.rays do
						ray.Enabled = false
					end
				end
				lampsTo(silo, 0, AMBER)
				heard("Slam", 1)
				Cinema.shake(0.5 * share)
			end
		end
		setLoop("Rumble", RUMBLE, 220, if isBurning then 0.48 else 0, 1)
		setLoop("Steam", STEAM, 60, if since < SiloFx.STILL - 1 then 0.5 else 0, 0.8)
		if isBurning then
			shakeAt(0.6 * share, dt)
		end
		return since >= SiloFx.STILL
	end

	local function step(dt: number)
		local stopped = stoppedAt
		if stopped then
			if choke(os.clock() - stopped, dt) then
				stoppedAt = nil
				doors, lift, isMoving, isLifting = 0, 0, false, false
				place()
				setLook()
				stop()
			end
			return
		end
		local stage = state.stage
		if stage == "Gone" then
			local since = os.clock() - goneAt
			local share = SiloFx.share(away())
			local isOver = true
			for index, silo in silos do
				local own = since - (index - 1) * SiloFx.BETWEEN
				isOver = fly(silo, own) and isOver
				-- The tube burns out behind it.
				glow(silo, if own < 0 then 1 else 3 * math.clamp(1 - (own - 1.5) / 3, 0, 1), if own < 0 then HOT else FIRE)
			end
			-- It swells with each engine, and goes away with the last one.
			local power = math.clamp(since / 0.6, 0, 1) * math.clamp((SiloFx.OVER - since) / 4, 0, 1)
			setLoop("Rumble", RUMBLE, 320, 0.55 * power, 1)
			shakeAt(0.72 * share * power, dt)
			if isOver and since >= SiloFx.OVER then
				stop()
			end
			return
		end

		-- Doors first, then the lift. The other way round when they shut.
		local isOpen = stage ~= "Shut"
		local doorsWere, liftWas = doors, lift
		if isOpen then
			doors = toward(doors, 1, dt / SiloFx.DOOR_SECONDS)
			if doors >= 1 then
				lift = toward(lift, 1, dt / SiloFx.LIFT_SECONDS)
			end
		else
			lift = toward(lift, 0, dt / 2)
			if lift <= 0 then
				doors = toward(doors, 0, dt / SiloFx.CLOSE_SECONDS)
			end
		end
		if doors ~= doorsWere or lift ~= liftWas then
			place()
		end
		-- They slam home in the very step they arrive, before the lift is heard.
		if (doors ~= doorsWere and doors > 0 and doors < 1) ~= isMoving then
			isMoving = not isMoving
			if isMoving then
				heard("MotorDish", 1)
			else
				heard("Slam", 1)
				Cinema.shake(0.25 * SiloFx.share(away()))
			end
		end
		if (lift ~= liftWas) ~= isLifting then
			isLifting = not isLifting
			if isLifting then
				heard("MotorDoor", 0.8)
			end
		end

		turn += dt * 2.1 -- once round in three seconds
		local left = state.launchAt - Workspace:GetServerTimeNow()
		local near = if stage == "Count" then SiloFx.near(left) else 0
		local lit = if stage == "Count" then math.clamp(math.ceil((1 - left / countFull) * LAMPS), 1, LAMPS) else 0
		for _, silo in silos do
			if isOpen then
				silo.head.CFrame = silo.headHome * CFrame.Angles(0, turn, 0)
			end
			glow(silo, doors * (1 + 0.5 * near), WARM:Lerp(HOT, near))
			lampsTo(silo, if stage == "Open" then LAMPS else lit, if stage == "Open" then AMBER else RED)
			local fx = silo.fx
			if fx and stage == "Count" then
				local rate = 14 + math.floor(near * 8) * 5
				if fx.steam.Rate ~= rate then
					fx.steam.Rate = rate
				end
			end
		end
		if stage == "Count" then
			local text = string.format("%d:%02d", math.max(0, math.ceil(left)) // 60, math.max(0, math.ceil(left)) % 60)
			if label and label.Text ~= text then
				label.Text = text
			end
			setLoop("Rumble", RUMBLE, 150, 0.04 + 0.31 * near * near, 0.7 + 0.25 * near)
			setLoop("Steam", STEAM, 60, 0.25 + 0.3 * near, 1.1)
			local last = math.clamp(1 - left / SHAKES, 0, 1)
			if last > 0 then
				shakeAt((0.12 + 0.3 * last * last) * SiloFx.share(away()), dt)
			end
		else
			-- It dies away, whether they shut or the board only fell back a step.
			for name, id in { Rumble = RUMBLE, Steam = STEAM } do
				local now = loops[name]
				if now and now.player.IsPlaying then
					setLoop(name, id, now.emitter.DistanceAttenuationBounds.Min, toward(now.player.Volume, 0, dt * 0.5), now.player.PlaybackSpeed)
				end
			end
			local isQuiet = not (loops.Rumble and loops.Rumble.player.IsPlaying) and not (loops.Steam and loops.Steam.player.IsPlaying)
			if not isOpen and doors <= 0 and not isMoving and isQuiet then
				stop()
			end
		end
	end

	-- `isFirst`: somebody who joins finds it as it is, with no doors moving.
	local function apply(isFirst: boolean)
		local before = state
		local value = round:GetAttribute("Silo")
		local now = SiloFx.read(value)
		state = now
		if now.stage == "Shut" and before.stage == "Shut" and not link then
			return
		end
		if now.stage ~= "Shut" then
			for _, silo in silos do
				silo.fx = silo.fx or dress(silo)
			end
		end
		local isEnd = value == nil or value == ""
		if stoppedAt and (now.stage ~= "Shut" or isEnd) then
			-- Something else is going on already.
			stoppedAt = nil
			doors, lift, isMoving, isLifting = 0, 0, false, false
			rest()
			place()
		end
		if now.stage == "Shut" and before.stage == "Count" and not isEnd and not isFirst then
			stoppedAt, slammed = os.clock(), 0
			hush(0.3)
			Cinema.flash(Color3.fromRGB(255, 214, 170), 1)
			heard("Blast", 0.8)
			task.spawn(watch)
			return
		end
		if now.stage == "Shut" and (isEnd or before.stage == "Gone") then
			-- A new game, or none.
			doors, lift, isMoving, isLifting = 0, 0, false, false
			stop()
			hush(1)
			place()
			setLook()
			return
		end
		if before.stage == "Gone" and now.stage ~= "Gone" then
			rest()
			doors, lift, isMoving, isLifting = 0, 0, false, false
		end
		if isFirst then
			doors, lift = if now.stage == "Shut" then 0 else 1, if now.stage == "Shut" then 0 else 1
			place()
		end
		if now.stage ~= before.stage then
			setLook()
			if now.stage == "Count" then
				countFull = math.max(1, now.launchAt - Workspace:GetServerTimeNow())
			end
			if now.stage == "Shut" then
				hush(1.5)
			elseif now.stage == "Gone" then
				hush(0.5)
				setLoop("Steam", STEAM, 60, 0, 1)
				goneAt = os.clock() - (if isFirst then SiloFx.OVER + 60 else 0)
				if not isFirst then
					-- The doors may not have been all the way open.
					doors, lift = 1, 1
					place()
					Cinema.flash(Color3.fromRGB(255, 214, 170), 1.6)
				end
			elseif not isFirst then
				wail(if now.stage == "Count" then 0.8 else 0.6)
			end
		elseif now.stage == "Count" and now.try > before.try and not isFirst then
			-- They lost another try: something heavy gives way out there.
			heard("Slam", 0.8)
			Cinema.shake(0.3 * SiloFx.share(away()))
		end
		if now.stage ~= "Shut" and not link then
			link = RunService.Heartbeat:Connect(step)
		end
	end

	task.spawn(function()
		local field = Workspace:WaitForChild("SiloField")
		silos = find(field)
		local board = field:WaitForChild("CountBoard")
		label = board:FindFirstChildWhichIsA("TextLabel", true) :: TextLabel?
		for _, silo in silos do
			center += silo.middle / #silos
		end
		round:GetAttributeChangedSignal("Silo"):Connect(function()
			apply(false)
		end)
		apply(true)
	end)
end

return SiloFx
