--!strict
-- 3D sound for the world: feet, the car, the rocket, doors, items, wind and
-- clicks. Every client works it out from what it can already see, so everyone
-- hears it. Music, alarms and EON are in Sounds.luau.
--
-- Recordings from Roblox's library (RECORDED) where there is a good one. The
-- rest, and anything that does not load, is our own, from the pack that
-- tools/render_effects.py makes. Doors, prying and smashing are in Foley.luau.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

-- Which parts of our own pack each sound uses. Several means a different one
-- each time.
local PARTS: { [string]: { string } } = {
	StepConcrete = { "StepConcrete1", "StepConcrete2", "StepConcrete3" },
	StepMetal = { "StepMetal1", "StepMetal2", "StepMetal3" },
	StepGround = { "StepGround1", "StepGround2" },
	Fall = { "Land" },
	Whine = { "CarWhine" },
	Click = { "Tap" },
	-- Only while the recordings are not here.
	Slide = { "Wind" },
	Rush = { "Wind" },
	Water = { "WaterFlow" },
}
-- The order they load in.
local SoundLevels = require(game:GetService("ReplicatedStorage").Shared.SoundLevels)
local Storm = require(script.Parent.Storm)
local BodySounds = require(script.Parent.BodySounds)
local Fallen = require(script.Parent.Fallen)
local Foley = require(script.Parent.Foley)
local Gait = require(script.Parent.Gait)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)
local Regions = require(script.Parent.PackRegions)
local SoundSwap = require(script.Parent.SoundSwap)

local ORDER = {
	"Wind", "StepConcrete", "StepMetal", "StepGround", "Whine", "Jet", "Rush", "Slide", "Rumble",
	"Hiss", "Thunk", "Click", "Torch", "PickUp", "Drop", "Fall", "Water",
}

-- Library recordings in place of ours. `gain` is times our volume, `cut` stops
-- a short one. A new take each time.
local RECORDED: { [string]: { ids: { number }, gain: number, cut: number? } } = {
	Wind = { ids = { 9114057128 }, gain = 2.5 }, -- Desert Wind Whistley Light Gusts 2
	Jet = { ids = { 9119414082 }, gain = 0.8 }, -- Spaceship Interior Rocket Engine Constant 2: a muffled roar
	Rumble = { ids = { 9119413402 }, gain = 0.8 }, -- Spaceship Interior Rocket Engine Constant 2: a thunderous one
	StepMetal = { ids = { 9116669528 }, gain = 0.6, cut = 0.3 }, -- Metal Impact 9: a step on a metal plate
	-- Pod Cruising Constant Whine 1, 0:18: a film sound designer's hovering
	-- craft, with burner blasts in it. No real electric car was in the library.
	Whine = { ids = { 9117726024 }, gain = 0.8 },
	-- Skids Tire Screeches On Dirt Pavement 2, 0:37: grinding, squeals, stones
	Slide = { ids = { 9119186021 }, gain = 0.8 },
	-- Water Wake Constant 2: a hissing roar and deep wind, the air past the car
	Rush = { ids = { 9120610374 }, gain = 0.7 },
	-- The same: a body or a car going into the water, and through it
	Water = { ids = { 9120610374 }, gain = 0.7 },
	StepGround = { ids = { 9118688017, 9118686201, 9118687051 }, gain = 1.3, cut = 0.35 }, -- Rocks Dirt Impacts In Ground 46, 23, 34
}
local STEP_FAR = 60 -- other people's steps are left out beyond this

local STEP_VOLUME = 0.35
local LANDING = 1.35 -- both feet at once, in steps
local PUSH_OFF = 0.55
local RUNG = 0.6
local SPLASH, STROKE = 0.4, 0.12
local PLUNGE = 1.1 -- a car into the river
local FALL_VOLUME = 0.7 -- a body's own weight on the floor
local CAR_VOLUME = 1.4 -- measured at 120 studs a second: at 0.5 it was a sixth of the music
local SLIDE_VOLUME = 0.55
local RUSH_VOLUME = 1.2
local RUSH_FROM = 60 -- studs a second. Slower, the air makes no sound
local JET_VOLUME = 0.8
local ROCKET_VOLUME = 2
local CABIN_VOLUME = 1.2
local WIND_VOLUME = 0.15
local WIND_INSIDE = 0.03
local STORM_WIND, STORM_INSIDE = 0.55, 0.14 -- on top, in the thick of a dust storm
local CLICK_SHARE = 0.5 -- a screen button's click, next to a console's tap

local LOAD_DELAY = 6
local LOAD_GAP = 0.4
local LOAD_WAIT = 10
local LOAD_TRIES = 3

local GROUP = "Rogue" -- the listener on the camera is made by Mix

type Voice = { player: AudioPlayer, part: Part, turn: number }
type Pool = { voices: { Voice }, next: number }
type Loop = { player: AudioPlayer, volume: number }

local WorldSounds = {}

local started = false

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

function WorldSounds.start(_room: Instance)
	if started then
		return
	end
	started = true
	local me = Players.LocalPlayer

	local folder = Instance.new("Folder")
	folder.Name = "RogueWorldSounds"
	folder.Parent = SoundService
	local spots = Instance.new("Folder")
	spots.Name = "RogueSoundSpots"
	spots.Parent = Workspace

	---------------------------------------------------------------- players

	local users: { [string]: { AudioPlayer } } = {}
	local released: { [string]: boolean } = {}
	local isRecorded: { [AudioPlayer]: boolean } = {}
	local takeOf: { [AudioPlayer]: number } = {}

	-- Points a player at its part of the pack, and at the start of it.
	local function setPart(p: AudioPlayer, name: string)
		if isRecorded[p] then
			p.TimePosition = 0
			return
		end
		local parts = PARTS[name] or { name }
		local region = Regions.sounds[parts[math.random(#parts)]]
		p.PlaybackRegion = region
		p.LoopRegion = region
		p.TimePosition = region.Min
	end

	local WHOLE = NumberRange.new(0, 60000)
	local takes = 0
	local function useRecording(p: AudioPlayer, name: string)
		local recording = RECORDED[name]
		takes += 1
		isRecorded[p] = true
		takeOf[p] = recording.ids[takes % #recording.ids + 1]
		p.PlaybackRegion = WHOLE
		p.LoopRegion = WHOLE
		task.spawn(Loads.set, p, SoundSwap.asset(takeOf[p]))
	end
	local function gainOf(p: AudioPlayer): number
		if not isRecorded[p] then
			return 1
		end
		local recording = RECORDED[p.Name]
		return SoundLevels.volume(recording.gain, recording.ids, takeOf[p] or 0)
	end

	local isFallback: { [string]: boolean } = {} -- the recording did not load
	local function newPlayer(name: string, target: Instance): AudioPlayer
		local p = Instance.new("AudioPlayer")
		p.Name = name
		p.Volume = 0
		p.Parent = folder
		wire(p, target)
		setPart(p, name)
		users[name] = users[name] or {}
		table.insert(users[name], p)
		if released[name] then
			if RECORDED[name] and SoundSwap.ENABLED and not isFallback[name] then
				useRecording(p, name)
			else
				p.Asset = Regions.asset
			end
		end
		return p
	end

	local function emitterOn(part: Instance, near: number, far: number): AudioEmitter
		local emitter = Instance.new("AudioEmitter")
		emitter.AudioInteractionGroup = GROUP
		emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
		emitter.DistanceAttenuationBounds = NumberRange.new(near, far)
		emitter.Parent = part
		return emitter
	end

	-- A few players for a short sound, each on its own spot that is moved to
	-- where the sound happens. The oldest is used again.
	local function pool(name: string, count: number, near: number, far: number): Pool
		local voices: { Voice } = {}
		for _ = 1, count do
			local part = Instance.new("Part")
			part.Name = name
			part.Size = Vector3.new(0.2, 0.2, 0.2)
			part.Transparency = 1
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Parent = spots
			table.insert(voices, { player = newPlayer(name, emitterOn(part, near, far)), part = part, turn = 0 })
		end
		return { voices = voices, next = 1 }
	end

	-- `cut` stops it early, for files with more in them than is wanted.
	local function playAt(from: Pool, position: Vector3, volume: number, speed: number, cut: number?)
		local voice = from.voices[from.next]
		from.next = from.next % #from.voices + 1
		if not voice.player.IsReady then
			return
		end
		voice.turn += 1
		local turn = voice.turn
		voice.part.Position = position
		voice.player:Stop()
		setPart(voice.player, voice.player.Name)
		voice.player.Volume = volume * gainOf(voice.player)
		voice.player.PlaybackSpeed = speed
		voice.player:Play()
		if cut then
			task.delay(cut, function()
				if voice.turn == turn then
					voice.player:Stop()
				end
			end)
		end
	end

	-- A sound with no place, for this player only.
	local function flat(name: string, volume: number): () -> ()
		local p = newPlayer(name, Mix.bus("Small"))
		return function()
			if p.IsReady and Mix.allow(name, "Small", 0.2) then
				p:Stop()
				p.TimePosition = p.PlaybackRegion.Min
				p.Volume = volume
				p:Play()
			end
		end
	end

	local function loop(name: string, target: Instance): Loop
		local p = newPlayer(name, target)
		p.Looping = true
		return { player = p, volume = 0 }
	end

	-- Moves toward `goal` and stops the file once it is silent.
	local function setLoop(item: Loop, goal: number, dt: number)
		item.volume += (goal - item.volume) * math.min(dt * 8, 1)
		if goal == 0 and item.volume < 0.01 then
			item.volume = 0
			if item.player.IsPlaying then
				item.player:Stop()
			end
		elseif item.player.IsReady and not item.player.IsPlaying then
			item.player.TimePosition = if isRecorded[item.player] then SoundLevels.starts(takeOf[item.player] or 0) + math.random() * 10 else item.player.PlaybackRegion.Min
			item.player:Play()
		end
		item.player.Volume = item.volume * gainOf(item.player)
	end

	local concrete = pool("StepConcrete", 4, 8, 90)
	local metal = pool("StepMetal", 4, 8, 90)
	local ground = pool("StepGround", 4, 8, 90)
	local hiss = pool("Hiss", 3, 10, 120)
	local thunk = pool("Thunk", 4, 14, 250)
	local pickUp = pool("PickUp", 2, 8, 60)
	local drop = pool("Drop", 2, 8, 80)
	local fall = pool("Fall", 3, 8, 90)
	local water = pool("Water", 2, 8, 70)
	local river = pool("Water", 2, 22, 260)
	local click = flat("Click", 0.25)
	local torch = flat("Torch", 0.3)
	local wind = loop("Wind", Mix.bus("Room"))

	---------------------------------------------------------------- where

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true

	local function cast(from: Vector3, direction: Vector3): RaycastResult?
		local ignore: { Instance } = { spots }
		for _, other in Players:GetPlayers() do
			if other.Character then
				table.insert(ignore, other.Character)
			end
		end
		for _, car in CollectionService:GetTagged("ThrusterCar") do
			table.insert(ignore, car)
		end
		params.FilterDescendantsInstances = ignore
		return Workspace:Raycast(from, direction, params)
	end

	local function isIndoors(position: Vector3): boolean
		return cast(position, Vector3.new(0, 40, 0)) ~= nil
	end

	---------------------------------------------------------------- feet

	-- Roblox's own sounds for a body would play on top of ours.
	local function mute(item: Instance)
		if not BodySounds.MUTED[item.Name] then
			return
		end
		if item:IsA("Sound") or item:IsA("AudioPlayer") then
			local sound = item :: any
			sound.Volume = 0
			sound:GetPropertyChangedSignal("Volume"):Connect(function()
				if sound.Volume ~= 0 then
					sound.Volume = 0
				end
			end)
		end
	end

	local function watchCharacter(character: Model)
		for _, item in character:GetDescendants() do
			mute(item)
		end
		character.DescendantAdded:Connect(mute)
	end

	local walked: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
	local footfalls: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

	-- `share` is times the volume of a step, `further` how much more there may be under
	-- the feet.
	local function step(character: Model, root: BasePart, speed: number, share: number?, pitch: number?, further: number?)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return
		end
		local reach = root.Size.Y / 2 + humanoid.HipHeight + 1.2 + (further or 0)
		local hit = cast(root.Position, Vector3.new(0, -reach, 0))
		if not hit then
			return -- in the air
		end
		local material = hit.Material
		local surface = concrete
		if
			material == Enum.Material.Metal
			or material == Enum.Material.DiamondPlate
			or material == Enum.Material.CorrodedMetal
		then
			surface = metal
		elseif
			material == Enum.Material.Grass
			or material == Enum.Material.LeafyGrass
			or material == Enum.Material.Ground
			or material == Enum.Material.Sand
			or material == Enum.Material.Mud
			or material == Enum.Material.Snow
			or not isIndoors(root.Position)
				and material ~= Enum.Material.Concrete
				and material ~= Enum.Material.Asphalt
				and material ~= Enum.Material.Pavement
		then
			surface = ground
		end
		if surface == concrete and not concrete.voices[1].player.IsReady then
			surface = ground
		end
		local camera = Workspace.CurrentCamera
		if camera and (camera.CFrame.Position - hit.Position).Magnitude > STEP_FAR then
			return
		end
		local loud = if speed > 15 then STEP_VOLUME * 1.3 else STEP_VOLUME
		playAt(surface, hit.Position, loud * (share or 1), (pitch or 1) * (0.92 + math.random() * 0.16), 0.25)
	end

	-- Everything but walking. True if it was heard in place of a step.
	local function act(character: Model, humanoid: Humanoid, root: BasePart): boolean
		local what, hard = BodySounds.read(character, humanoid, root.AssemblyLinearVelocity)
		if not what then
			return false
		end
		local camera = Workspace.CurrentCamera
		if camera and (camera.CFrame.Position - root.Position).Magnitude > STEP_FAR then
			return true
		end
		if what == "Jump" then
			step(character, root, 0, PUSH_OFF, 0.86, 1.5)
		elseif what == "Rung" then
			playAt(metal, root.Position, STEP_VOLUME * RUNG, 0.8 + math.random() * 0.12, 0.25)
		elseif what == "Splash" then
			playAt(water, root.Position, SPLASH, 1.15, 0.9)
		elseif what == "Stroke" then
			playAt(water, root.Position, STROKE, 1.25 + math.random() * 0.15, 0.6)
		else
			step(character, root, 0, LANDING, 0.9)
			if hard > 0 then
				playAt(fall, root.Position - Vector3.new(0, 2.5, 0), FALL_VOLUME * (0.35 + 0.65 * hard), 1.05 - 0.15 * hard)
			end
		end
		return true
	end

	-- A body comes down for good (Fallen.luau): the weight of it, and cloth.
	Fallen.onThud = function(position: Vector3, hard: number)
		playAt(fall, position, FALL_VOLUME * (0.6 + 0.4 * hard), 0.8 + math.random() * 0.06)
		Foley.at("Lift", position, 0.8)
	end

	local function feet(dt: number)
		for _, other in Players:GetPlayers() do
			local character = other.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if
				not character
				or not humanoid
				or humanoid.Health <= 0
				or humanoid.SeatPart
				or not root
				or not root:IsA("BasePart")
			then
				continue
			end
			local velocity = root.AssemblyLinearVelocity
			local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
			-- With the foot that lands, where the body walks by our own hand. After a
			-- while away from it, what was missed is not made up.
			local count = Gait.footfalls(character)
			local last = footfalls[character]
			footfalls[character] = count :: any
			if act(character, humanoid, root) then
				continue
			elseif not count and humanoid:GetState() == Enum.HumanoidStateType.Swimming then
				continue -- no feet on the bottom
			end
			if count then
				if last and count > last and speed < 40 then
					step(character, root, speed)
				end
				continue
			end
			if speed < 2 or speed > 40 then
				-- The first step after standing still comes quickly.
				walked[character] = 3
				continue
			end
			local distance = (walked[character] or 3) + speed * dt
			local stride = 4.5 + speed * 0.1
			if distance >= stride then
				distance = 0
				step(character, root, speed)
			end
			walked[character] = distance
		end
	end

	---------------------------------------------------------------- car

	-- Into the river, and out of it again (server/River.luau).
	local function watchSunk(model: Instance)
		if not model:IsA("Model") then
			return
		end
		model:GetAttributeChangedSignal("Sunk"):Connect(function()
			local at = model:GetPivot().Position
			if model:GetAttribute("Sunk") == true then
				playAt(river, at, PLUNGE, 0.72, 2.6)
				Foley.at("WaterBurst", at)
			else
				playAt(river, at, PLUNGE * 0.45, 0.95, 1.8)
			end
		end)
	end
	for _, tag in { "ThrusterCar", "ArmyTruck", "TownCar" } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(watchSunk)
		for _, model in CollectionService:GetTagged(tag) do
			watchSunk(model)
		end
	end

	type CarState = {
		root: BasePart,
		whine: Loop,
		boost: Loop,
		lift: Loop,
		slide: Loop,
		rush: Loop,
		rear: { ParticleEmitter },
		down: { ParticleEmitter },
		slow: number, -- upward speed, lagging behind
		fall: number, -- fastest fall since last level
		hopped: number,
		quick: number, -- speed, lagging behind
		pull: number, -- how hard it speeds up, 0 to 1
		wasSliding: boolean,
		close: number,
	}
	local cars: { [Model]: CarState } = {}

	local function addCar(model: Model): CarState?
		local root = model.PrimaryPart
		if not root then
			return nil
		end
		local emitter = emitterOn(root, 30, 300) -- the camera is 20 behind it
		local state: CarState = {
			root = root,
			whine = loop("Whine", emitter),
			boost = loop("Jet", emitter),
			lift = loop("Jet", emitter),
			slide = loop("Slide", emitter),
			rush = loop("Rush", emitter),
			rear = {},
			down = {},
			slow = 0,
			fall = 0,
			hopped = 0,
			quick = 0,
			pull = 0,
			wasSliding = false,
			close = (model:GetAttribute("Close") or 0) :: number,
		}
		-- The two jets share a file, so start them apart.
		state.boost.player.PlaybackSpeed = 1.1
		state.lift.player.PlaybackSpeed = 1.35
		cars[model] = state
		model.Destroying:Once(function()
			for _, item in { state.whine, state.boost, state.lift, state.slide, state.rush } do
				local index = table.find(users[item.player.Name], item.player)
				if index then
					table.remove(users[item.player.Name], index)
				end
				isRecorded[item.player] = nil
				item.player:Destroy()
			end
			cars[model] = nil
		end)
		return state
	end

	-- The nozzles can arrive after the car, so look until all six are here.
	local function findJets(model: Model, state: CarState)
		table.clear(state.rear)
		table.clear(state.down)
		for _, item in model:GetChildren() do
			local jet = item:FindFirstChildOfClass("ParticleEmitter")
			if item.Name == "Thruster" and item:IsA("BasePart") and jet then
				local aim = state.root.CFrame:VectorToObjectSpace(item.CFrame.RightVector)
				table.insert(if aim.Y < -0.5 then state.down else state.rear, jet)
			end
		end
	end

	local function isOn(jets: { ParticleEmitter }): boolean
		return jets[1] ~= nil and jets[1].Enabled
	end

	local function drive(dt: number)
		for _, model in CollectionService:GetTagged("ThrusterCar") do
			if not model:IsA("Model") or not model:IsDescendantOf(Workspace) then
				continue
			end
			local state = cars[model] or addCar(model)
			if not state then
				continue
			end
			if #state.rear + #state.down < 6 then
				findJets(model, state)
			end
			local root = state.root
			local isSunk = model:GetAttribute("Sunk") == true -- the motor is dead, and that was no landing
			local velocity = if root.Anchored or isSunk then Vector3.zero else root.AssemblyLinearVelocity
			local driven = not isSunk and model:GetAttribute("DriverId") ~= 0
			local quick = math.clamp(velocity.Magnitude / 150, 0, 1)
			-- The motor climbs with the speed, and sings a little while it pulls.
			local flatSpeed = (velocity * Vector3.new(1, 0, 1)).Magnitude
			local gain = math.clamp((flatSpeed - state.quick) / 14, 0, 1)
			state.pull += (gain - state.pull) * math.min(dt * 7, 1)
			local goal = if driven or quick > 0.05 then CAR_VOLUME * (0.3 + 0.45 * quick + 0.35 * state.pull) else 0
			setLoop(state.whine, goal, dt)
			state.whine.player.PlaybackSpeed = 0.7 + 1.5 * quick + 0.18 * state.pull

			-- The tyres, and the air.
			local across = velocity:Dot(root.CFrame.RightVector)
			local isLow = not root.Anchored and math.abs(velocity.Y) < 12 and root.CFrame.UpVector.Y > 0.8 and not isOn(state.down)
			local slide = if isLow and flatSpeed > 25 then math.clamp((math.abs(across) - 14) / 40, 0, 1) else 0
			setLoop(state.slide, SLIDE_VOLUME * slide, dt)
			state.slide.player.PlaybackSpeed = 0.85 + 0.25 * quick
			if slide > 0.35 and not state.wasSliding then
				state.wasSliding = true
				Foley.at("TyreChirp", root.Position)
			elseif slide < 0.05 then
				state.wasSliding = false
			end
			local rush = math.clamp((flatSpeed - RUSH_FROM) / 110, 0, 1)
			setLoop(state.rush, RUSH_VOLUME * rush * rush, dt)
			state.rush.player.PlaybackSpeed = 0.9 + 0.5 * rush

			-- Brakes take 165 a second, so a drop like this is a wall.
			local lost = state.quick - flatSpeed
			if not root.Anchored and not isSunk and lost > 34 then
				Foley.at("CarCrash", root.Position, math.clamp(lost / 80, 0.4, 1))
				state.quick = flatSpeed
			end
			state.quick = if root.Anchored or isSunk then 0 else state.quick + (flatSpeed - state.quick) * math.min(dt * 10, 1)
			local close = (model:GetAttribute("Close") or 0) :: number
			if close ~= state.close then
				state.close = close
				Foley.at("NearMiss", root.Position)
			end
			setLoop(state.boost, if isOn(state.rear) then JET_VOLUME else 0, dt)
			setLoop(state.lift, if isOn(state.down) then JET_VOLUME * 0.75 else 0, dt)

			local up = velocity.Y
			local now = os.clock()
			if driven and up > 35 and up - state.slow > 30 and now - state.hopped > 0.5 then
				state.hopped = now
				playAt(hiss, root.Position, JET_VOLUME, 1.1, 0.6)
			end
			state.slow += (up - state.slow) * math.min(dt * 6, 1)
			if root.Anchored or isSunk then
				state.fall = 0
			elseif up > -6 then
				if state.fall < -25 then
					local hard = math.clamp(-state.fall / 50, 0.5, 1.2)
					if not Foley.at("CarLand", root.Position, hard) then
						playAt(thunk, root.Position, hard, 0.65)
					end
				end
				state.fall = 0
			else
				state.fall = math.min(state.fall, up)
			end
		end
	end

	---------------------------------------------------------------- rocket

	type Stage = { light: PointLight, rumble: Loop }
	type Arm = { part: BasePart, last: CFrame, moving: number }
	local stages: { Stage } = {}
	local arms: { Arm } = {}
	local cabin: Loop? = nil
	local ship: BasePart? = nil
	local armClock = 0
	local clunked = 0

	task.spawn(function()
		local rocket = Workspace:WaitForChild("Rocket")
		for index, name in { "BoosterExhaust", "ShipExhaust" } do
			local nozzle = rocket:WaitForChild(name)
			local light = nozzle:WaitForChild("PointLight") :: PointLight
			local rumble = loop("Rumble", emitterOn(nozzle, 80, 3000))
			rumble.player.PlaybackSpeed = if index == 1 then 0.85 else 1
			table.insert(stages, { light = light, rumble = rumble })
		end
		local root = rocket:WaitForChild("ShipRoot") :: BasePart
		ship = root
		local inside = loop("Rumble", emitterOn(root, 15, 40))
		inside.player.PlaybackSpeed = 0.8
		cabin = inside
		for _, part in rocket:GetChildren() do
			if (part.Name == "TowerArmL" or part.Name == "TowerArmR") and part:IsA("BasePart") then
				table.insert(arms, { part = part, last = part.CFrame, moving = 0 })
			end
		end
	end)

	local function fly(dt: number)
		local camera = Workspace.CurrentCamera
		local aboard = false
		if camera and ship then
			local at = ship.CFrame:PointToObjectSpace(camera.CFrame.Position)
			aboard = math.abs(at.X) < 7 and math.abs(at.Z) < 7 and at.Y > -1 and at.Y < 13
		end
		local lit = false
		for _, stage in stages do
			local on = stage.light.Enabled
			lit = lit or on
			setLoop(stage.rumble, if on then ROCKET_VOLUME * (if aboard then 0.4 else 1) else 0, dt)
		end
		if cabin then
			setLoop(cabin, if lit and aboard then CABIN_VOLUME else 0, dt)
		end

		-- The catch arms clunk when they stop after swinging.
		armClock += dt
		if armClock < 0.1 then
			return
		end
		armClock = 0
		for _, arm in arms do
			local now = arm.part.CFrame
			if now ~= arm.last then
				arm.moving += 1
			else
				if arm.moving >= 5 and os.clock() - clunked > 0.5 then
					clunked = os.clock()
					if not Foley.at("Smash", arm.part.Position, 0.7) then
						playAt(thunk, arm.part.Position, 2, 0.45)
					end
				end
				arm.moving = 0
			end
			arm.last = now
		end
	end

	---------------------------------------------------------------- people

	local function carried(player: Player): number
		local text = player:GetAttribute("Carrying")
		if type(text) ~= "string" then
			return 0
		end
		return #(HttpService:JSONDecode(text) :: { string })
	end

	local function watchPlayer(player: Player)
		player.CharacterAdded:Connect(watchCharacter)
		if player.Character then
			watchCharacter(player.Character)
		end
		local count = carried(player)
		player:GetAttributeChangedSignal("Carrying"):Connect(function()
			local before = count
			count = carried(player)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if count ~= before and root and root:IsA("BasePart") then
				if count > before then
					if not Foley.at("Lift", root.Position, 0.7) then
						playAt(pickUp, root.Position, 0.5, 1.1, 0.6)
					end
				else
					local at = root.Position - Vector3.new(0, 2.5, 0)
					if not Foley.at("ToolDown", at, 0.8) then
						playAt(drop, at, 0.3, 1.3, 0.6)
					end
				end
			end
		end)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	---------------------------------------------------------------- clicks

	-- View makes the flashlight inside the camera.
	task.spawn(function()
		local camera = Workspace.CurrentCamera
		local lamp = camera and camera:WaitForChild("Flashlight", 30)
		local beam = lamp and lamp:FindFirstChildOfClass("SpotLight")
		if beam then
			beam:GetPropertyChangedSignal("Enabled"):Connect(function()
				if not SoundSwap.play("Torch") then
					torch()
				end
			end)
		end
	end)

	local playerGui = me:WaitForChild("PlayerGui")
	local heard: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local function watchButton(item: Instance)
		if item:IsA("GuiButton") and not heard[item] and item:FindFirstAncestorOfClass("SurfaceGui") then
			heard[item] = true
			item.Activated:Connect(function()
				-- The library switch, quieter, once it has loaded (SoundSwap.luau).
				if not SoundSwap.play("Tap", CLICK_SHARE) then
					click()
				end
			end)
		end
	end
	playerGui.DescendantAdded:Connect(watchButton)
	for _, item in playerGui:GetDescendants() do
		watchButton(item)
	end

	---------------------------------------------------------------- loading

	-- Roblox refuses sounds that all load at once, so one file at a time.
	local function load(name: string)
		local asset = Regions.asset
		released[name] = true
		if RECORDED[name] and SoundSwap.ENABLED then
			for _, p in users[name] or {} do
				useRecording(p, name)
			end
			task.wait(LOAD_WAIT)
			local first = users[name] and users[name][1]
			if not first or first.IsReady then
				return
			end
			-- The library file did not come, so our own.
			isFallback[name] = true
			for _, p in users[name] do
				isRecorded[p] = nil
				setPart(p, name)
			end
		end
		for _ = 1, LOAD_TRIES do
			for _, p in users[name] or {} do
				if not p.IsReady then
					p.Asset = ""
					Loads.set(p, asset)
				end
			end
			task.wait(LOAD_WAIT)
			local first = users[name] and users[name][1]
			if not first or first.IsReady then
				return
			end
		end
		warn(`WorldSounds: {name} did not load`)
	end
	for index, name in ORDER do
		task.delay(LOAD_DELAY + (index - 1) * LOAD_GAP, load, name)
	end

	---------------------------------------------------------------- each frame

	local outside = false
	local lookClock = 0
	RunService.Heartbeat:Connect(function(dt: number)
		feet(dt)
		drive(dt)
		fly(dt)

		lookClock -= dt
		local camera = Workspace.CurrentCamera
		if lookClock <= 0 and camera then
			lookClock = 0.25
			local at = camera.CFrame.Position
			local aboard = ship ~= nil and (ship.Position - at).Magnitude < 14
			outside = not aboard and not isIndoors(at)
		end
		local dust = Storm.thick()
		setLoop(wind, if outside then WIND_VOLUME + STORM_WIND * dust else WIND_INSIDE + STORM_INSIDE * dust, dt * 0.25)
	end)
end

return WorldSounds
