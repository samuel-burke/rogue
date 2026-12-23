--!strict
-- 3D sound for the world: feet, the car, the rocket, doors, items, wind and
-- clicks. Every client works it out from what it can already see, so everyone
-- hears it. Music, alarms and EON are in Sounds.luau.
--
-- Assets are from the Pro Sound Effects library on Roblox, or ship with Roblox.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local ASSETS = {
	StepConcrete = "rbxasset://sounds/action_jump_land.mp3", -- Roblox's own landing thud
	StepMetal = "rbxassetid://9120324899", -- "Underwater Impact 1001" (muted clunk, light ring), 0.4 s
	StepGround = "rbxassetid://9114458042", -- "Fist Hit Sofa 3" (soft thud), 0.7 s
	Whine = "rbxassetid://9118773142", -- "San Francisco Bart Train 1" (ride whine), 46 s
	Jet = "rbxassetid://9119414082", -- "Spaceship Interior Rocket Engine Constant 2", 37.6 s
	Rumble = "rbxassetid://9119414091", -- "Spaceship Interior Rocket Engine Constant 1", 36 s
	Hiss = "rbxassetid://9116496074", -- "Medium Pressure Air Release 6", 5 s
	Buzz = "rbxassetid://9113085623", -- "Alarm Buzzer 2", 1.6 s
	Thunk = "rbxassetid://9125681618", -- "Metal Pole Grabs Big Single Smacking Thunks 18", 1.8 s
	PickUp = "rbxassetid://9120880564", -- "Wood Grab Muted Thuds 19", 1 s
	Drop = "rbxassetid://9116524438", -- "Metal Box Hits Bumps Second Has Clang 2", 1.5 s
	Wind = "rbxassetid://9112777914", -- "Farmland Presence 2" (wind, insects), 36 s
	Click = "rbxassetid://9117029280", -- "Moviola Toggle Switch Single Clicks Sharp 16", 1 s
	Torch = "rbxassetid://9120100153", -- "Toggle Switch Metal Industrial Equipment 90", 0.5 s
}
-- The order they load in.
local ORDER = {
	"Wind", "StepConcrete", "StepMetal", "StepGround", "Whine", "Jet", "Rumble",
	"Hiss", "Buzz", "Thunk", "Click", "Torch", "PickUp", "Drop",
}

local STEP_VOLUME = 0.35
local CAR_VOLUME = 0.5
local JET_VOLUME = 0.8
local ROCKET_VOLUME = 2
local CABIN_VOLUME = 1.2
local WIND_VOLUME = 0.15
local WIND_INSIDE = 0.03

local LOAD_DELAY = 6
local LOAD_GAP = 0.4
local LOAD_WAIT = 10
local LOAD_TRIES = 3

local GROUP = "Rogue" -- the listener on the camera is made by Sounds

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
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = folder

	---------------------------------------------------------------- players

	local users: { [string]: { AudioPlayer } } = {}
	local released: { [string]: boolean } = {}

	local function newPlayer(name: string, target: Instance): AudioPlayer
		local p = Instance.new("AudioPlayer")
		p.Name = name
		p.Volume = 0
		p.Parent = folder
		wire(p, target)
		users[name] = users[name] or {}
		table.insert(users[name], p)
		if released[name] then
			p.Asset = (ASSETS :: { [string]: string })[name]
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
		voice.player.TimePosition = 0
		voice.player.Volume = volume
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
		local p = newPlayer(name, output)
		return function()
			if p.IsReady then
				p:Stop()
				p.TimePosition = 0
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
			item.player:Play()
		end
		item.player.Volume = item.volume
	end

	local concrete = pool("StepConcrete", 4, 8, 90)
	local metal = pool("StepMetal", 4, 8, 90)
	local ground = pool("StepGround", 4, 8, 90)
	local hiss = pool("Hiss", 3, 10, 120)
	local buzz = pool("Buzz", 2, 8, 80)
	local thunk = pool("Thunk", 4, 14, 250)
	local pickUp = pool("PickUp", 2, 8, 60)
	local drop = pool("Drop", 2, 8, 80)
	local click = flat("Click", 0.25)
	local torch = flat("Torch", 0.3)
	local wind = loop("Wind", output)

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

	-- Roblox's own running sound would play on top of ours.
	local function mute(item: Instance)
		if item.Name ~= "Running" then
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

	local function step(character: Model, root: BasePart, speed: number)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return
		end
		local reach = root.Size.Y / 2 + humanoid.HipHeight + 1.2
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
		local pitch = if surface == concrete then 1.5 elseif surface == metal then 1.1 else 1
		local loud = if speed > 15 then STEP_VOLUME * 1.3 else STEP_VOLUME
		playAt(surface, hit.Position, loud, pitch * (0.92 + math.random() * 0.16), 0.25)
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

	type CarState = {
		root: BasePart,
		whine: Loop,
		boost: Loop,
		lift: Loop,
		rear: { ParticleEmitter },
		down: { ParticleEmitter },
		slow: number, -- upward speed, lagging behind
		fall: number, -- fastest fall since last level
		hopped: number,
	}
	local cars: { [Model]: CarState } = {}

	local function addCar(model: Model): CarState?
		local root = model.PrimaryPart
		if not root then
			return nil
		end
		local emitter = emitterOn(root, 14, 300)
		local state: CarState = {
			root = root,
			whine = loop("Whine", emitter),
			boost = loop("Jet", emitter),
			lift = loop("Jet", emitter),
			rear = {},
			down = {},
			slow = 0,
			fall = 0,
			hopped = 0,
		}
		-- The two jets share a file, so start them apart.
		state.boost.player.PlaybackSpeed = 1.9
		state.lift.player.PlaybackSpeed = 2.5
		cars[model] = state
		model.Destroying:Once(function()
			for _, item in { state.whine, state.boost, state.lift } do
				local index = table.find(users[item.player.Name], item.player)
				if index then
					table.remove(users[item.player.Name], index)
				end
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
			local velocity = if root.Anchored then Vector3.zero else root.AssemblyLinearVelocity
			local driven = model:GetAttribute("DriverId") ~= 0
			local quick = math.clamp(velocity.Magnitude / 150, 0, 1)
			local goal = if driven or quick > 0.05 then CAR_VOLUME * (0.35 + 0.65 * quick) else 0
			setLoop(state.whine, goal, dt)
			state.whine.player.PlaybackSpeed = 0.8 + 1.4 * quick
			setLoop(state.boost, if isOn(state.rear) then JET_VOLUME else 0, dt)
			setLoop(state.lift, if isOn(state.down) then JET_VOLUME * 0.75 else 0, dt)

			local up = velocity.Y
			local now = os.clock()
			if driven and up > 35 and up - state.slow > 30 and now - state.hopped > 0.5 then
				state.hopped = now
				playAt(hiss, root.Position, JET_VOLUME, 2.2, 0.4)
			end
			state.slow += (up - state.slow) * math.min(dt * 6, 1)
			if root.Anchored then
				state.fall = 0
			elseif up > -6 then
				if state.fall < -25 then
					playAt(thunk, root.Position, math.clamp(-state.fall / 50, 0.5, 1.2), 0.65)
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
		inside.player.PlaybackSpeed = 0.6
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
					playAt(thunk, arm.part.Position, 2, 0.45)
				end
				arm.moving = 0
			end
			arm.last = now
		end
	end

	---------------------------------------------------------------- doors

	local function watchDoorPart(item: Instance)
		if item:IsA("TextLabel") then
			local gui = item.Parent
			local reader = gui and gui.Parent
			if reader and reader.Name == "CardReader" and reader:IsA("BasePart") then
				item:GetPropertyChangedSignal("Text"):Connect(function()
					if item.Text == "OPEN" then
						playAt(hiss, reader.Position, 0.7, 1.1, 1.6)
						playAt(thunk, reader.Position, 0.35, 1.3, 0.5)
					end
				end)
			end
		elseif item:IsA("BasePart") and item.Name == "CardReader" then
			item:GetAttributeChangedSignal("Buzz"):Connect(function()
				playAt(buzz, item.Position, 0.4, 1.3, 0.45)
			end)
		elseif item:IsA("BasePart") and item.Name == "Handle" then
			item:GetAttributeChangedSignal("Pried"):Connect(function()
				playAt(thunk, item.Position, 0.8, 0.9 + math.random() * 0.2, 0.8)
			end)
		end
	end

	task.spawn(function()
		local doors = Workspace:WaitForChild("Doors")
		doors.DescendantAdded:Connect(watchDoorPart)
		for _, item in doors:GetDescendants() do
			watchDoorPart(item)
		end
	end)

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
					playAt(pickUp, root.Position, 0.5, 1.1, 0.6)
				else
					playAt(drop, root.Position - Vector3.new(0, 2.5, 0), 0.3, 1.3, 0.6)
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
			beam:GetPropertyChangedSignal("Enabled"):Connect(torch)
		end
	end)

	local playerGui = me:WaitForChild("PlayerGui")
	local heard: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local function watchButton(item: Instance)
		if item:IsA("GuiButton") and not heard[item] and item:FindFirstAncestorOfClass("SurfaceGui") then
			heard[item] = true
			item.Activated:Connect(function()
				click()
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
		local asset = (ASSETS :: { [string]: string })[name]
		released[name] = true
		for _ = 1, LOAD_TRIES do
			for _, p in users[name] or {} do
				if not p.IsReady then
					p.Asset = ""
					p.Asset = asset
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
		setLoop(wind, if outside then WIND_VOLUME else WIND_INSIDE, dt * 0.25)
	end)
end

return WorldSounds
