--!strict
-- What speed and the pursuit feel like from inside the car, and what its thrusters show.
--
--   For everybody: the nozzles glow with what is left in the tank, stutter while the
--   helicopter's dart has them out, and smoke once they are shot out. Sparks along a wall,
--   dust off the wheels at speed.
--   For whoever is in the car: a low rumble that follows the speed, specks of dust that fly
--   at the glass, a rush of air at each post, tree and sign that goes by, the wash of the
--   helicopter overhead, and a quiet moment when it has lost them.
--   EON says something over the radio, seldom, and never what to do.
--
-- It goes by what the server shares: Tank, Jammed, ThrustOut, Scraping, DriverId and
-- PassengerId on the car (server/Car.luau, CarDamage.luau), Slips, Learned and Dart on the
-- helicopter (server/Helicopter.luau). Nothing here changes the round. With reduced motion
-- there is no dust at the glass and no shaking.
--
-- Off switch: ChaseFx.ENABLED = false.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local EonLines = require(ReplicatedStorage.Shared.EonLines)
local Cinema = require(script.Parent.Cinema)
local EonVoice = require(script.Parent.EonVoice)
local Foley = require(script.Parent.Foley)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)
local SoundSwap = require(script.Parent.SoundSwap)
local WalkerFx = require(script.Parent.WalkerFx)

local ChaseFx = { ENABLED = true }

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FLAT = Vector3.new(1, 0, 1)
local GLOW = Color3.fromRGB(150, 195, 255)
local LOW = Color3.fromRGB(255, 150, 70) -- the last of it
local DEAD = Color3.fromRGB(34, 34, 36)
local FAR = 350 -- studs from the camera

-- Spaceship Interior Rocket Engine Constant 2, a thunderous one: slowed down
local RUMBLE, RUMBLE_VOLUME = 9119413402, 0.32
local RUMBLE_FROM, RUMBLE_FULL = 60, 185 -- studs a second
local DUST_FROM = 80
local SPECKS_FROM, SPECKS = 85, 46 -- and so many a second at the top
-- What rushes past, by its name in the world. Whatever breaks when it is driven into does too.
local POSTS = { LampPost = true, Pole = true, CrossingPost = true, Trunk = true, RoadSign = true, GateBollard = true }
local PASS_FROM, PASS_REACH, PASS_AGAIN = 70, 13, 0.16
local LOOK_EVERY = 0.12
local WASH_REACH, WASH_AGAIN = 34, 0.9
local HUSH = 2.6 -- seconds
local WORDS_AGAIN = 45 -- seconds between two things it says over the radio

type Car = {
	model: Model,
	root: BasePart,
	rear: { BasePart },
	smoke: { ParticleEmitter },
	dust: { ParticleEmitter },
	sparks: ParticleEmitter,
	wasJammed: boolean,
	wasOut: boolean,
	sparksAt: number,
}

local player = Players.LocalPlayer
local cars: { [Model]: Car } = {}
local started = false
local saidAt = -100
local mine: Car? = nil -- the one this player is in
local rumble: AudioPlayer
local rumbleLevel = 0
local specks: ParticleEmitter
local glass: Part
local lookAt = 0
local passAt = 0
local washAt = 0
local near: { { part: BasePart, was: number } } = {}

local function emitterOn(root: BasePart, name: string, at: Vector3, texture: string, set: { [string]: any }): ParticleEmitter
	local spot = Instance.new("Attachment")
	spot.Name = name
	spot.Position = at
	spot.Parent = root
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = texture
	e.Enabled = false
	for key, value in set do
		(e :: any)[key] = value
	end
	e.Parent = spot
	return e
end

local function make(model: Model): Car?
	local root = model.PrimaryPart
	if not root then
		return nil
	end
	local rear: { BasePart } = {}
	for _, item in model:GetDescendants() do
		if item.Name == "Thruster" and item:IsA("BasePart") and root.CFrame:VectorToObjectSpace(item.CFrame.RightVector).Y > -0.5 then
			table.insert(rear, item)
		end
	end
	if #rear == 0 then
		return nil -- they come a moment after the car
	end
	local smoke: { ParticleEmitter }, dust: { ParticleEmitter } = {}, {}
	for _, x in { -1.6, 1.6 } do
		table.insert(smoke, emitterOn(root, "ThrustSmoke", Vector3.new(x, 0.2, 7.3), SMOKE, {
			Rate = 9,
			Color = ColorSequence.new(Color3.fromRGB(70, 68, 66), Color3.fromRGB(104, 102, 100)),
			Size = NumberSequence.new(0.7, 4),
			Transparency = NumberSequence.new(0.5, 1),
			Lifetime = NumberRange.new(0.8, 1.6),
			Speed = NumberRange.new(2, 5),
			SpreadAngle = Vector2.new(20, 20),
			Rotation = NumberRange.new(0, 360),
			Acceleration = Vector3.new(0, 3, 0),
		}))
		table.insert(dust, emitterOn(root, "SpeedDust", Vector3.new(x * 2, -1.35, 5.6), SMOKE, {
			Rate = 0,
			Color = ColorSequence.new(Color3.fromRGB(150, 145, 132)),
			Size = NumberSequence.new(0.8, 5),
			Transparency = NumberSequence.new(0.78, 1),
			Lifetime = NumberRange.new(0.6, 1.2),
			Speed = NumberRange.new(2, 6),
			SpreadAngle = Vector2.new(50, 50),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-40, 40),
			Drag = 1.5,
		}))
	end
	for _, part in rear do
		(part :: Part).Shape = Enum.PartType.Cylinder -- the inside of a nozzle
		part.Material = Enum.Material.Neon
	end
	return {
		model = model,
		root = root,
		rear = rear,
		smoke = smoke,
		dust = dust,
		sparks = emitterOn(root, "ScrapeSparks", Vector3.new(0, -0.3, -2), SPARK, {
			Color = ColorSequence.new(Color3.fromRGB(255, 196, 110)),
			LightEmission = 1,
			Size = NumberSequence.new(0.3, 0),
			Lifetime = NumberRange.new(0.25, 0.6),
			Speed = NumberRange.new(14, 30),
			SpreadAngle = Vector2.new(40, 60),
			Acceleration = Vector3.new(0, -60, 0),
		}),
		wasJammed = false,
		wasOut = false,
		sparksAt = 0,
	}
end

local function onOff(e: ParticleEmitter, isOn: boolean)
	if e.Enabled ~= isOn then
		e.Enabled = isOn
	end
end

-- A wall beside the car: which side of it, or nil.
local function wallSide(it: Car): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { it.model, player.Character :: Instance }
	params.RespectCanCollide = true
	for _, side in { -1, 1 } do
		if Workspace:Raycast(it.root.Position, it.root.CFrame.RightVector * side * 6, params) then
			return side
		end
	end
	return nil
end

-- WHAT THE CAR SHOWS -------------------------------------------------------------------------

local function show(it: Car, clock: number)
	local model, root = it.model, it.root
	local isOut = model:GetAttribute("ThrustOut") == true
	local isJammed = model:GetAttribute("Jammed") == true
	local tank = (model:GetAttribute("Tank") or 4) :: number
	local isBoosting = model:GetAttribute("Boosting") == true

	local color, clear = GLOW, 0.75 - 0.14 * tank
	if isOut then
		color, clear = DEAD, 0.2
	elseif isJammed then
		-- It tries, and does not get there.
		color, clear = LOW, if math.noise(clock * 9, 3) > 0.12 then 0.3 else 0.95
	elseif isBoosting then
		clear = 0.02
	elseif tank <= 1 then
		color = LOW
	end
	for _, part in it.rear do
		if part.Color ~= color then
			part.Color = color
		end
		if part.Transparency ~= clear then
			part.Transparency = clear
		end
	end
	for _, e in it.smoke do
		onOff(e, isOut)
	end
	if isOut ~= it.wasOut or isJammed ~= it.wasJammed then
		local behind = (root.CFrame * CFrame.new(0, 0.2, 7.3)).Position
		if (isOut and not it.wasOut) or (isJammed and not it.wasJammed) then
			Foley.at("BoostDies", behind)
			WalkerFx.sparks(behind, 26)
		elseif not isOut and not isJammed then
			Foley.at("BoostBack", behind)
		end
		it.wasOut, it.wasJammed = isOut, isJammed
	end
	if (isJammed or isOut) and clock > it.sparksAt then
		it.sparksAt = clock + 0.5 + math.random() * (if isJammed then 0.8 else 4)
		WalkerFx.sparks((root.CFrame * CFrame.new(math.random(-16, 16) / 10, 0.2, 7.3)).Position, math.random(3, 8))
	end

	local velocity = if root.Anchored or model:GetAttribute("Sunk") == true then Vector3.zero else root.AssemblyLinearVelocity
	local speed = (velocity * FLAT).Magnitude
	local isLow = math.abs(velocity.Y) < 8 and root.CFrame.UpVector.Y > 0.9
	local rate = if isLow and speed > DUST_FROM then math.min(26, (speed - DUST_FROM) * 0.3 + 4) else 0
	for _, e in it.dust do
		onOff(e, rate > 0)
		if rate > 0 and math.abs(e.Rate - rate) > 3 then
			e.Rate = rate
		end
	end
	local isScraping = model:GetAttribute("Scraping") == true and speed > 15
	if isScraping and not it.sparks.Enabled then
		local side = wallSide(it) or 0
		local spot = it.sparks.Parent :: Attachment
		spot.Position = Vector3.new(side * 3.5, -0.3, -2)
		it.sparks.Rate = 90
	end
	onOff(it.sparks, isScraping)
end

-- FROM INSIDE IT -------------------------------------------------------------------------------

local function passing(it: Car, speed: number, clock: number)
	local root = it.root
	if clock > lookAt then
		lookAt = clock + LOOK_EVERY
		local was = near
		near = {}
		if speed > PASS_FROM then
			local params = OverlapParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { it.model }
			params.MaxParts = 140
			-- Where it will be until the next look, and a bit.
			local box = root.CFrame * CFrame.new(0, 3, -speed * 0.12)
			for _, part in Workspace:GetPartBoundsInBox(box, Vector3.new(PASS_REACH * 2, 10, speed * 0.4), params) do
				local parent = part.Parent
				if POSTS[part.Name] or (parent and parent:HasTag("Breaks") and (parent :: Model).PrimaryPart == part) then
					local ahead = -root.CFrame:PointToObjectSpace(part.Position).Z
					for _, old in was do
						if old.part == part then
							ahead = old.was
						end
					end
					table.insert(near, { part = part, was = ahead })
				end
			end
		end
	end
	for _, item in near do
		local at = root.CFrame:PointToObjectSpace(item.part.Position)
		-- Level with the ears: that is when it is loudest.
		if item.was > 0 and -at.Z <= 0 and clock > passAt then
			passAt = clock + PASS_AGAIN
			local share = math.clamp((speed - PASS_FROM) / 90, 0.25, 1) * math.clamp(1.3 - math.abs(at.X) / PASS_REACH, 0.2, 1)
			Foley.at("PassBy", item.part.Position * FLAT + Vector3.new(0, root.Position.Y, 0), share)
		end
		item.was = -at.Z
	end
end

-- Low overhead it can be felt.
local function wash(it: Car, clock: number, isCalm: boolean)
	if clock < washAt then
		return
	end
	for _, hull in CollectionService:GetTagged("Helicopter") do
		local mode = hull:GetAttribute("Mode")
		local body = (hull :: Model).PrimaryPart or hull:FindFirstChild("Body")
		if body and body:IsA("BasePart") and mode ~= "Wreck" and (body.Position - it.root.Position).Magnitude < WASH_REACH then
			washAt = clock + WASH_AGAIN
			Foley.at("HeliWash", body.Position)
			if not isCalm then
				Cinema.shake(0.22)
			end
		end
	end
end

local function inside(it: Car?, dt: number, clock: number)
	local isCalm = GuiService.ReducedMotionEnabled
	local camera = Workspace.CurrentCamera
	local speed = 0
	if it and not it.root.Anchored then
		speed = (it.root.AssemblyLinearVelocity * FLAT).Magnitude
		passing(it, speed, clock)
		wash(it, clock, isCalm)
	end
	local goal = math.clamp((speed - RUMBLE_FROM) / (RUMBLE_FULL - RUMBLE_FROM), 0, 1) * RUMBLE_VOLUME
	rumbleLevel += (goal - rumbleLevel) * (1 - math.exp(-3 * dt))
	if rumbleLevel < 0.004 then
		if rumble.IsPlaying then
			rumble:Stop()
		end
	elseif rumble.IsReady and not rumble.IsPlaying then
		rumble:Play()
	end
	rumble.Volume = rumbleLevel
	rumble.PlaybackSpeed = 0.55 + 0.35 * math.clamp(speed / RUMBLE_FULL, 0, 1)

	local much = if it and not isCalm then math.clamp((speed - SPECKS_FROM) / 100, 0, 1) else 0
	onOff(specks, much > 0)
	if much > 0 and it and camera then
		-- Still air: they hang there, and the car goes through them.
		specks.Rate = SPECKS * much
		local way = it.root.AssemblyLinearVelocity.Unit
		glass.CFrame = CFrame.lookAlong(camera.CFrame.Position + way * (34 + speed * 0.25), way)
	end
end

-- THE HELICOPTER ---------------------------------------------------------------------------------

local function say(kind: string, odds: number)
	local clock = os.clock()
	if not mine or clock - saidAt < WORDS_AGAIN or math.random() > odds then
		return
	end
	local lines = EonLines.CHASE[kind]
	saidAt = clock
	EonVoice.say(lines[math.random(#lines)], { key = "Chase", within = 1.5, delay = 0.6 })
end

local function watch(hull: Instance)
	hull:GetAttributeChangedSignal("Slips"):Connect(function()
		if mine and hull:GetAttribute("Slips") then
			-- Everything steps back, and for a moment there is only the car.
			Mix.hold("Slip", HUSH)
			say("Slipped", 0.6)
		end
	end)
	hull:GetAttributeChangedSignal("Learned"):Connect(function()
		if hull:GetAttribute("Learned") then
			say("Learned", 1)
		end
	end)
end

function ChaseFx.start()
	if started or not ChaseFx.ENABLED then
		return
	end
	started = true
	rumble = Instance.new("AudioPlayer")
	rumble.Name = "CarRumble"
	rumble.Looping = true
	rumble.Volume = 0
	rumble.Parent = SoundService
	local wire = Instance.new("Wire")
	wire.SourceInstance = rumble
	wire.TargetInstance = Mix.bus("World")
	wire.Parent = rumble
	task.spawn(Loads.set, rumble, SoundSwap.asset(RUMBLE))

	glass = Instance.new("Part")
	glass.Name = "SpeedSpecks"
	glass.Size = Vector3.new(34, 16, 12)
	glass.Transparency = 1
	glass.Anchored = true
	glass.CanCollide = false
	glass.CanQuery = false
	glass.CanTouch = false
	glass.Parent = Workspace
	specks = Instance.new("ParticleEmitter")
	specks.Texture = SMOKE
	specks.Enabled = false
	specks.Color = ColorSequence.new(Color3.fromRGB(190, 186, 176))
	specks.Size = NumberSequence.new(0.09, 0.09)
	specks.Transparency = NumberSequence.new(0.45)
	specks.Lifetime = NumberRange.new(0.5, 0.8)
	specks.Speed = NumberRange.new(0, 1.5)
	specks.SpreadAngle = Vector2.new(180, 180)
	specks.Parent = glass

	for _, hull in CollectionService:GetTagged("Helicopter") do
		watch(hull)
	end
	CollectionService:GetInstanceAddedSignal("Helicopter"):Connect(watch)
	RunService.RenderStepped:Connect(function(dt: number)
		local clock = os.clock()
		local camera = Workspace.CurrentCamera
		mine = nil
		for _, model in CollectionService:GetTagged("ThrusterCar") do
			if not camera or not model:IsA("Model") or not model:IsDescendantOf(Workspace) then
				continue
			end
			local it = cars[model] or make(model)
			if not it then
				continue
			end
			if not cars[model] then
				cars[model] = it
				model.Destroying:Once(function()
					cars[model] = nil
				end)
			end
			if model:GetAttribute("DriverId") == player.UserId or model:GetAttribute("PassengerId") == player.UserId then
				mine = it
			end
			if (camera.CFrame.Position - it.root.Position).Magnitude < FAR then
				show(it, clock)
			end
		end
		inside(mine, dt, clock)
	end)
end

return ChaseFx
