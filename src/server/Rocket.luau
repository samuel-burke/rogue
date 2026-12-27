--!strict
-- A two-stage steel rocket. The booster flies back and the launch tower's arms
-- catch it. The upper ship, with the crew, can wait in orbit, then comes down
-- belly first, flips upright and is caught by a second tower's arms.
--
-- How riders are carried: the rocket is welded into one assembly (two after
-- separation). Parked, the root is anchored. Flying, it is unanchored, owned by
-- the server, and pulled along the path by a rigid AlignPosition and
-- AlignOrientation. A seated character is welded to its Seat, so it moves with
-- the assembly on every client.
--
-- The pad CFrame is the top of the launch mount, with the ground 8 studs below.
-- The landing CFrame is on the ground. Each has its tower 25 studs to its -X
-- side.
--
-- What you see is meshes from Models/Rocket, placed from the pad. What you bump
-- into is a few plain invisible parts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local FireLook = require(ReplicatedStorage.Shared.FireLook)

export type Phase =
	"Idle"
	| "Countdown"
	| "Liftoff"
	| "Separation"
	| "Orbit"
	| "BellyDescent"
	| "Flip"
	| "LandingBurn"
	| "ShipLanded"

local COUNTDOWN_SECONDS = 10
local LOCK_AT = 3 -- the door shuts and riders are held this long before liftoff
local ASCENT_SECONDS = 18
local COAST_SECONDS = 6
local CLIMB_SECONDS = 12 -- separation to orbit
local BELLY_SECONDS = 14 -- the shortest belly-first fall
local LONGEST_FALL_SECONDS = 22
local FALL_SPEED = 110
local ARM_SECONDS = 2.5 -- catch arms close over the last stretch of a landing
-- Above the pad. Much higher and the ship cannot keep up with its path down.
local ORBIT_HEIGHT = 900
local FLIP_SECONDS = 4
local BURN_SECONDS = 8
local BOOSTBACK_SECONDS = 8
local BOOSTER_FALL_SECONDS = 12
local BOOSTER_BURN_SECONDS = 8
local RESEAT_SECONDS = 0.2

-- Heights above the pad, in studs.
local MOUNT_HEIGHT = 8 -- pad above ground
local CABIN = 158.5 -- the upper ship's root, at the cabin floor
local BOOSTER_MIDDLE = 30 -- the booster's root
local CATCH_LIFT = 10 -- the caught booster hangs this far above the mount
local BOOSTER_ARMS = 100.4 + CATCH_LIFT -- above the pad, just under the grid fins
local HANG = 62 -- the caught ship's cabin floor above the ground
local SHIP_ARMS = HANG + 12 -- just under the ship's catch pins

local ARM_PIVOT = Vector3.new(-18, 170.5, 8.6) -- where the arm meshes hinge

local DARK = Color3.fromRGB(40, 44, 50)
local AMBER = Color3.fromRGB(255, 165, 70)
local FIRE = Color3.fromRGB(255, 150, 60)

type Rider = {
	player: Player,
	humanoid: Humanoid,
	seat: Seat,
	jumpPower: number,
	jumpHeight: number,
	nextReseat: number,
}

type Leg = {
	duration: number,
	elapsed: number,
	step: (alpha: number) -> CFrame,
	done: () -> (),
}

type Engines = {
	glow: BasePart,
	emitters: { ParticleEmitter },
	light: PointLight,
}

type Stage = {
	root: Part,
	parts: { BasePart },
	collide: { [BasePart]: boolean },
	position: AlignPosition,
	orientation: AlignOrientation,
	engines: Engines,
}

type Flap = {
	joint: Weld,
	side: number,
	hinge: CFrame,
	axis: Vector3,
	rest: CFrame, -- the flap from its hinge, lying flat
	forward: boolean,
}

type Movable = { part: BasePart, closed: CFrame, open: CFrame }

type Data = {
	model: Model,
	_pad: CFrame,
	_landing: CFrame,
	_ship: Stage,
	_booster: Stage,
	_stageJoint: Weld?,
	_seats: { Seat },
	_door: { BasePart },
	_doorMesh: BasePart,
	_flaps: { Flap },
	_arm: { Movable },
	_boosterArms: { Movable },
	_shipArms: { Movable },
	_catchWalk: { Movable },
	_catchPrompt: ProximityPrompt,
	_console: Part,
	_hold: boolean,
	_tweens: { Tween },
	_dust: ParticleEmitter,
	_liftPrompts: { ProximityPrompt },
	_exitPrompt: ProximityPrompt,
	_phase: Phase,
	_flight: number, -- goes up to cancel whatever is in progress
	_riders: { Rider },
	_shipLeg: Leg?,
	_boosterLeg: Leg?,
	_boosterReturned: boolean,
	_heartbeat: RBXScriptConnection?,
	_phaseEvent: BindableEvent,
	_countdownEvent: BindableEvent,
	_boosterEvent: BindableEvent,
	-- (phase: Phase, riders: { Player })
	PhaseChanged: RBXScriptSignal,
	-- (secondsLeft: number)
	Countdown: RBXScriptSignal,
	-- ()
	BoosterLanded: RBXScriptSignal,
}

local Rocket = {}
Rocket.__index = Rocket

export type Rocket = typeof(setmetatable({} :: Data, Rocket))

---------------------------------------------------------------- building

local function setUp(p: BasePart, name: string, size: Vector3, cframe: CFrame, color: Color3)
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = false
end

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	setUp(p, name, size, cframe, color)
	p.Anchored = true
	p.Parent = parent
	return p
end

-- An upright cylinder, centred on `cframe`.
local function tube(parent: Instance, name: string, diameter: number, height: number, cframe: CFrame, color: Color3): Part
	local p = part(parent, name, Vector3.new(height, diameter, diameter), cframe * CFrame.Angles(0, 0, math.rad(90)), color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- A copy of one of the rocket meshes. `frame` is where the pad would be.
local function mesh(parent: Instance, name: string, frame: CFrame): MeshPart
	local source = script.Parent.Models.Rocket:FindFirstChild(name) :: MeshPart
	local copy = source:Clone()
	copy.CFrame = frame * source.CFrame
	copy.Parent = parent
	return copy
end

local function hide(p: BasePart): BasePart
	p.Transparency = 1
	return p
end

local function weld(a: BasePart, b: BasePart): Weld
	local joint = Instance.new("Weld")
	joint.Part0 = a
	joint.Part1 = b
	joint.C0 = a.CFrame:ToObjectSpace(b.CFrame)
	joint.Parent = b
	return joint
end

local function emitter(parent: BasePart, texture: string, color: Color3, size: number, speed: number, life: number, rate: number, glowing: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture -- ships with Roblox
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new(size * 0.6, size)
	e.Transparency = NumberSequence.new(0.2, 1)
	e.Speed = NumberRange.new(speed * 0.8, speed)
	e.Lifetime = NumberRange.new(life * 0.7, life)
	e.Rate = rate
	e.LightEmission = glowing
	e.EmissionDirection = Enum.NormalId.Bottom
	e.SpreadAngle = Vector2.new(8, 8)
	e.Enabled = false
	e.Parent = parent
	return e
end

local function prompt(parent: BasePart, name: string, action: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action
	p.ObjectText = "Lift"
	p.HoldDuration = 0.3
	p.MaxActivationDistance = 14
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

local function makeStage(model: Model, name: string, cframe: CFrame, priority: number): (Part, AlignPosition, AlignOrientation)
	local root = part(model, name, Vector3.new(1, 0.4, 1), cframe, DARK)
	root.Transparency = 1
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.RootPriority = priority

	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local position = Instance.new("AlignPosition")
	position.Mode = Enum.PositionAlignmentMode.OneAttachment
	position.Attachment0 = attachment
	position.RigidityEnabled = true
	position.Position = root.Position
	position.Enabled = false
	position.Parent = root
	local orientation = Instance.new("AlignOrientation")
	orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orientation.Attachment0 = attachment
	orientation.RigidityEnabled = true
	orientation.CFrame = root.CFrame.Rotation
	orientation.Enabled = false
	orientation.Parent = root
	return root, position, orientation
end

local function makeEngines(holder: BasePart, glow: BasePart, size: number): Engines
	local light = Instance.new("PointLight")
	light.Color = FIRE
	light.Range = 60
	light.Brightness = 5
	light.Enabled = false
	light.Parent = holder
	local fire = emitter(holder, "rbxasset://textures/particles/fire_main.dds", FIRE, size, 60, 0.45, 80, 1)
	FireLook.dress(fire, "Rolling", 1.2)
	return {
		glow = glow,
		emitters = {
			fire,
			emitter(holder, "rbxasset://textures/particles/smoke_main.dds", Color3.fromRGB(120, 118, 115), size * 1.5, 35, 2.2, 25, 0),
		},
		light = light,
	}
end

local function buildBooster(model: Model, pad: CFrame): Stage
	local root, position, orientation = makeStage(model, "BoosterRoot", pad * CFrame.new(0, BOOSTER_MIDDLE, 0), 100)
	local parts: { BasePart } = {}
	local function at(x: number, y: number, z: number): CFrame
		return pad * CFrame.new(x, y, z)
	end
	local function add(p: BasePart): BasePart
		table.insert(parts, p)
		return p
	end

	hide(add(tube(model, "BoosterHull", 14, 107, at(0, 59, 0), DARK)))
	for _, name in { "BoosterSteel", "BoosterEngines", "StagingRing", "GridFinF", "GridFinL", "GridFinR" } do
		add(mesh(model, name, pad)).CastShadow = name == "BoosterSteel"
	end
	-- White-hot light in the engine bells while they burn.
	local glow = hide(add(tube(model, "EngineGlow", 12.6, 0.3, at(0, 0.5, 0), FIRE)))
	glow.Material = Enum.Material.Neon
	glow.CanCollide = false

	local nozzle = add(part(model, "BoosterExhaust", Vector3.new(10, 0.2, 10), at(0, 0, 0), DARK))
	nozzle.Transparency = 1

	for _, p in parts do
		if p == nozzle then
			p.CanCollide = false
		end
		p.Massless = true
		weld(root, p)
		p.Anchored = false
	end
	table.insert(parts, root)
	return {
		root = root,
		parts = parts,
		collide = {},
		position = position,
		orientation = orientation,
		engines = makeEngines(nozzle, glow, 13),
	}
end

local function buildShip(model: Model, pad: CFrame): (Stage, { Seat }, { BasePart }, BasePart, { Flap }, ProximityPrompt, Part)
	local home = pad * CFrame.new(0, CABIN, 0)
	local root, position, orientation = makeStage(model, "ShipRoot", home, 127)
	local parts: { BasePart } = {}
	-- Positions here are from the cabin floor.
	local function at(x: number, y: number, z: number): CFrame
		return home * CFrame.new(x, y, z)
	end
	local function add(p: BasePart): BasePart
		table.insert(parts, p)
		return p
	end

	for _, name in { "ShipSteel", "ShipTiles", "ShipEngines", "ShipCabin", "CatchPins" } do
		local p = add(mesh(model, name, pad))
		p.CastShadow = name == "ShipSteel" or name == "ShipTiles"
	end
	local doorMesh = add(mesh(model, "ShipDoor", pad))
	hide(add(tube(model, "CabinFloor", 13.4, 0.6, at(0, -0.3, 0), DARK)))

	-- The cabin: twelve invisible wall panels. Panels 5 to 7 face the tower (-X)
	-- and are the doorway.
	local door: { BasePart } = {}
	for index = 0, 11 do
		local angle = math.rad(index * 30)
		local centre = Vector3.new(math.cos(angle) * 6.8, 6, math.sin(angle) * 6.8)
		local cframe = home * CFrame.lookAt(centre, Vector3.new(0, 6, 0))
		local panel = hide(add(part(model, "CabinWall", Vector3.new(3.75, 12, 0.4), cframe, DARK)))
		if index >= 5 and index <= 7 then
			table.insert(door, panel)
		end
	end
	hide(add(tube(model, "CabinRoof", 13.4, 0.6, at(0, 12.3, 0), DARK)))

	local glow = hide(add(tube(model, "EngineGlow", 7.5, 0.3, at(0, -44.6, 0), FIRE)))
	glow.Material = Enum.Material.Neon
	glow.CanCollide = false

	local lamp = add(part(model, "CabinLamp", Vector3.new(3, 0.2, 3), at(0, 11.9, 0), Color3.fromRGB(206, 228, 255)))
	lamp.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Range = 18
	light.Brightness = 1.4
	light.Color = Color3.fromRGB(206, 228, 255)
	light.Parent = lamp
	-- Both screens face the crew (their Back face). Above head height, so the
	-- front seats do not block the back seats.
	local console = part(model, "Console", Vector3.new(7, 3.8, 0.3), at(0, 7.4, -5.5), Color3.fromRGB(10, 14, 20))
	add(console)
	add(part(model, "Window", Vector3.new(7, 2, 0.3), at(0, 10.5, -5.5), Color3.fromRGB(3, 5, 12)))
	local exit = add(part(model, "ExitButton", Vector3.new(0.8, 0.8, 0.8), at(-3.5, 2, 4.6), AMBER))
	exit.Material = Enum.Material.Neon
	local exitPrompt = prompt(exit, "HatchPrompt", "Go down to the ground")
	exitPrompt.ObjectText = "Hatch"
	exitPrompt.Enabled = false

	local seats: { Seat } = {}
	-- Eight, in two rows.
	for _, x in { -1.5, 1.5, -4.5, 4.5 } do
		for _, z in { -2, 2 } do
			local seat = Instance.new("Seat")
			setUp(seat, "CrewSeat", Vector3.new(2, 0.5, 2), at(x, 0.75, z), DARK)
			seat.Anchored = true
			seat.Parent = model
			add(seat)
			table.insert(seats, seat)
		end
	end

	local nozzle = add(part(model, "ShipExhaust", Vector3.new(6, 0.2, 6), at(0, -46.2, 0), DARK))
	nozzle.Transparency = 1

	for _, p in parts do
		if p == nozzle then
			p.CanCollide = false
		end
		p.Massless = true
		weld(root, p)
		p.Anchored = false
	end

	-- Two pairs of flaps. Each is held by a weld that the server swings. The
	-- forward pair hinges along the slope of the nose.
	local flaps: { Flap } = {}
	for _, info in {
		{ name = "FlapAL", side = -1, hinge = Vector3.new(-7.29, -35.45, 0.766), axis = Vector3.yAxis, forward = false },
		{ name = "FlapAR", side = 1, hinge = Vector3.new(7.29, -35.45, 0.766), axis = Vector3.yAxis, forward = false },
		{ name = "FlapFL", side = -1, hinge = Vector3.new(-5.587, 22.7, 2.033), axis = Vector3.new(0.2122, 0.9742, -0.0773), forward = true },
		{ name = "FlapFR", side = 1, hinge = Vector3.new(5.587, 22.7, 2.033), axis = Vector3.new(-0.2122, 0.9742, -0.0773), forward = true },
	} do
		local hinge = CFrame.new(info.hinge)
		local flap = mesh(model, info.name, pad)
		flap.Massless = true
		local joint = weld(root, flap)
		flap.Anchored = false
		table.insert(parts, flap)
		table.insert(flaps, {
			joint = joint,
			side = info.side,
			hinge = hinge,
			axis = info.axis.Unit,
			rest = (home * hinge):ToObjectSpace(flap.CFrame),
			forward = info.forward,
		})
	end

	table.insert(parts, root)
	local stage: Stage = {
		root = root,
		parts = parts,
		collide = {},
		position = position,
		orientation = orientation,
		engines = makeEngines(nozzle, glow, 9),
	}
	return stage, seats, door, doorMesh, flaps, exitPrompt, console
end

-- A crew walkway from a tower to the cabin door. `frame` is under the ship's
-- axis and `height` is the cabin floor above it. It retracts into the tower.
local function buildWalkway(model: Model, frame: CFrame, height: number): { Movable }
	local pieces: { Movable } = {}
	local function piece(name: string, size: Vector3, x: number, y: number, z: number, color: Color3)
		local p = part(model, name, size, frame * CFrame.new(x, y, z), color)
		table.insert(pieces, { part = p, closed = p.CFrame, open = frame * CFrame.new(x - 13, y, z) })
	end
	piece("Walkway", Vector3.new(19, 0.6, 6), -15.5, height - 0.3, 0, DARK)
	for _, z in { -2.9, 2.9 } do
		piece("Rail", Vector3.new(16, 0.3, 0.2), -16, height + 3, z, AMBER)
		piece("RailPost", Vector3.new(0.3, 3, 0.2), -8.2, height + 1.5, z, AMBER)
		piece("Guard", Vector3.new(18, 8, 0.4), -16, height + 4, z * 1.03, DARK)
	end
	piece("Guard", Vector3.new(0.4, 8, 6), -24.8, height + 4, 0, DARK)
	for _, item in pieces do
		if item.part.Name == "Guard" then
			hide(item.part)
		end
	end
	return pieces
end

-- Two arms that swing shut on either side of a stage. They start open.
local function buildArms(model: Model, frame: CFrame, height: number): { Movable }
	local arms: { Movable } = {}
	-- The meshes are drawn shut, at the height of ARM_PIVOT.
	local drawn = frame * CFrame.new(0, height - ARM_PIVOT.Y, 0)
	mesh(model, "TowerCarriage", drawn)
	for _, side in { -1, 1 } do
		local pivot = drawn * CFrame.new(ARM_PIVOT.X, ARM_PIVOT.Y, side * ARM_PIVOT.Z)
		local arm = mesh(model, if side < 0 then "TowerArmL" else "TowerArmR", drawn)
		local closed = arm.CFrame
		local open = pivot * CFrame.Angles(0, -side * math.rad(50), 0) * pivot:ToObjectSpace(closed)
		arm.CFrame = open
		table.insert(arms, { part = arm, closed = closed, open = open })
	end
	return arms
end

-- A button on a post, with its prompt.
local function liftButton(model: Model, cframe: CFrame, name: string, action: string): ProximityPrompt
	local post = part(model, "LiftButton", Vector3.new(0.8, 3, 0.8), cframe, AMBER)
	post.CanCollide = false
	return prompt(post, name, action)
end

---------------------------------------------------------------- helpers

local function livingCharacter(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function unseat(seat: Seat)
	local occupant = seat.Occupant
	local joint = seat:FindFirstChild("SeatWeld")
	if joint then
		joint:Destroy()
	end
	if occupant then
		occupant.Sit = false
	end
end

local function ease(alpha: number): number
	local t = math.clamp(alpha, 0, 1)
	return t * t * (3 - 2 * t)
end

local function riderPlayers(riders: { Rider }): { Player }
	local players: { Player } = {}
	for _, rider in riders do
		table.insert(players, rider.player)
	end
	return players
end

local function release(rider: Rider)
	rider.humanoid.JumpPower = rider.jumpPower
	rider.humanoid.JumpHeight = rider.jumpHeight
	rider.player:SetAttribute("RocketLocked", nil)
end

local function lockRiders(self: Rocket)
	for _, seat in self._seats do
		local humanoid = seat.Occupant
		local player = humanoid and humanoid.Parent and Players:GetPlayerFromCharacter(humanoid.Parent :: Model)
		if humanoid and player and humanoid.Health > 0 then
			table.insert(self._riders, {
				player = player,
				humanoid = humanoid,
				seat = seat,
				jumpPower = humanoid.JumpPower,
				jumpHeight = humanoid.JumpHeight,
				nextReseat = 0,
			})
			humanoid.JumpPower = 0
			humanoid.JumpHeight = 0
			player:SetAttribute("RocketLocked", true)
		else
			seat.Disabled = true
		end
	end
end

local function unlockRiders(self: Rocket)
	for _, rider in self._riders do
		release(rider)
	end
	table.clear(self._riders)
	for _, seat in self._seats do
		seat.Disabled = false
	end
end

-- Drops riders who died, reset or left, and puts back any who got out.
local function holdRiders(self: Rocket)
	local now = os.clock()
	for index = #self._riders, 1, -1 do
		local rider = self._riders[index]
		local character, humanoid = livingCharacter(rider.player)
		if rider.player.Parent ~= Players or not character or humanoid ~= rider.humanoid then
			release(rider)
			table.remove(self._riders, index)
		elseif rider.seat.Occupant ~= rider.humanoid and now >= rider.nextReseat then
			rider.nextReseat = now + RESEAT_SECONDS
			local stale = rider.seat:FindFirstChild("SeatWeld")
			if stale then
				stale:Destroy()
			end
			character:PivotTo(rider.seat.CFrame * CFrame.new(0, 2, 0))
			rider.seat:Sit(rider.humanoid)
		end
	end
end

local function setPhase(self: Rocket, phase: Phase)
	self._phase = phase
	self._phaseEvent:Fire(phase, riderPlayers(self._riders))
end

local function setDoor(self: Rocket, open: boolean)
	self._doorMesh.Transparency = if open then 1 else 0
	for _, panel in self._door do
		panel.CanCollide = not open
	end
end

local function move(self: Rocket, pieces: { Movable }, open: boolean, seconds: number)
	for _, piece in pieces do
		local goal = if open then piece.open else piece.closed
		if seconds <= 0 then
			piece.part.CFrame = goal
		else
			local tween = TweenService:Create(piece.part, TweenInfo.new(seconds), { CFrame = goal })
			table.insert(self._tweens, tween)
			tween:Play()
		end
	end
end

local function setEngines(engines: Engines, on: boolean)
	engines.glow.Transparency = if on then 0.1 else 1
	for _, e in engines.emitters do
		e.Enabled = on
	end
	engines.light.Enabled = on
end

-- `fold` is how far each pair swings back from flat, in radians.
local function setFlaps(self: Rocket, forward: number, aft: number)
	for _, flap in self._flaps do
		local fold = if flap.forward then forward else aft
		flap.joint.C0 = flap.hinge
			* CFrame.fromAxisAngle(flap.axis, -flap.side * fold)
			* flap.rest
	end
end

local function fly(stage: Stage)
	stage.position.Position = stage.root.Position
	stage.orientation.CFrame = stage.root.CFrame.Rotation
	stage.position.Enabled = true
	stage.orientation.Enabled = true
	for _, p in stage.parts do
		if stage.collide[p] == nil then
			stage.collide[p] = p.CanCollide
		end
		p.CanCollide = false
	end
end

local function park(stage: Stage, cframe: CFrame)
	stage.position.Enabled = false
	stage.orientation.Enabled = false
	stage.root.Anchored = true
	stage.root.AssemblyLinearVelocity = Vector3.zero
	stage.root.AssemblyAngularVelocity = Vector3.zero
	stage.root.CFrame = cframe
	for p, collides in stage.collide do
		p.CanCollide = collides
	end
	table.clear(stage.collide)
	setEngines(stage.engines, false)
end

local function keepServerOwned(root: BasePart)
	-- A new seat weld can hand the assembly back to a client.
	if not root.Anchored and root:GetNetworkOwner() ~= nil then
		root:SetNetworkOwner(nil)
	end
end

local function drive(stage: Stage, goal: CFrame)
	stage.position.Position = goal.Position
	stage.orientation.CFrame = goal.Rotation
	keepServerOwned(stage.root)
end

-- A stretch of flight that starts from wherever the stage is being held now.
local function makeLeg(duration: number, step: (alpha: number) -> CFrame, done: () -> ()): Leg
	return { duration = duration, elapsed = 0, step = step, done = done }
end

local function held(stage: Stage): (Vector3, CFrame)
	return stage.position.Position, stage.orientation.CFrame
end

local function stopHeartbeat(self: Rocket)
	if self._heartbeat then
		self._heartbeat:Disconnect()
		self._heartbeat = nil
	end
end

local function startHeartbeat(self: Rocket)
	stopHeartbeat(self)
	self._heartbeat = RunService.Heartbeat:Connect(function(delta: number)
		local ship = self._shipLeg
		if ship then
			ship.elapsed += delta
			drive(self._ship, ship.step(math.min(ship.elapsed / ship.duration, 1)))
			if ship.elapsed >= ship.duration and self._shipLeg == ship then
				self._shipLeg = nil
				ship.done()
			end
		end
		local booster = self._boosterLeg
		if booster then
			booster.elapsed += delta
			drive(self._booster, booster.step(math.min(booster.elapsed / booster.duration, 1)))
			if booster.elapsed >= booster.duration and self._boosterLeg == booster then
				self._boosterLeg = nil
				booster.done()
			end
		end
		holdRiders(self)
	end)
end

-- Moves living, unseated players who are inside a box around `frame`. They line
-- up away from the tower's foot, which the other way would put them inside.
local function moveStanding(frame: CFrame, low: Vector3, high: Vector3, destination: CFrame)
	for index, player in Players:GetPlayers() do
		local character, humanoid, root = livingCharacter(player)
		if character and humanoid and root and not humanoid.SeatPart then
			local p = frame:PointToObjectSpace(root.Position)
			if p.X > low.X and p.X < high.X and p.Y > low.Y and p.Y < high.Y and p.Z > low.Z and p.Z < high.Z then
				character:PivotTo(destination * CFrame.new(0, 0, (index - 1) * 3))
			end
		end
	end
end

local function groundSpot(self: Rocket): CFrame
	return self._pad * CFrame.new(-22, 4 - MOUNT_HEIGHT, 14)
end

local function catchGroundSpot(self: Rocket): CFrame
	return self._landing * CFrame.new(-22, 4, 12)
end

local function setLift(self: Rocket, enabled: boolean)
	for _, p in self._liftPrompts do
		p.Enabled = enabled
	end
end

local function ride(player: Player, destination: CFrame)
	local character, humanoid = livingCharacter(player)
	if character and humanoid and not humanoid.SeatPart then
		character:PivotTo(destination)
	end
end

local function liftOff(self: Rocket)
	setPhase(self, "Liftoff")
	local ship = self._ship
	fly(ship)
	-- The booster rides on the ship's weld until separation.
	for _, p in self._booster.parts do
		self._booster.collide[p] = p.CanCollide
		p.CanCollide = false
	end
	ship.root.Anchored = false
	ship.root:SetNetworkOwner(nil)
	setEngines(self._booster.engines, true)

	local pad = self._pad
	local start = ship.root.Position
	local finish = (pad * CFrame.new(25, CABIN + 480, 0)).Position
	self._shipLeg = makeLeg(ASCENT_SECONDS, function(alpha)
		local rise = alpha * alpha
		local drift = alpha * alpha * alpha
		local position = Vector3.new(
			start.X + (finish.X - start.X) * drift,
			start.Y + (finish.Y - start.Y) * rise,
			start.Z + (finish.Z - start.Z) * drift
		)
		setFlaps(self, 0.15, 0.15)
		return CFrame.new(position) * pad.Rotation * CFrame.Angles(0, 0, -math.rad(10) * rise)
	end, function()
		self:separate()
	end)
	startHeartbeat(self)

	local flight = self._flight
	task.delay(4, function()
		if self._flight == flight then
			self._dust.Enabled = false
		end
	end)
end

---------------------------------------------------------------- public

function Rocket.new(parent: Instance, pad: CFrame, landing: CFrame?): Rocket
	local model = Instance.new("Model")
	model.Name = "Rocket"
	-- Keep every part on every client, even if streaming is turned on later.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local ground = landing or pad * CFrame.new(90, -MOUNT_HEIGHT, 30)
	local ship, seats, door, doorMesh, flaps, exitPrompt, console = buildShip(model, pad)
	local booster = buildBooster(model, pad)
	model.PrimaryPart = ship.root

	local arm = buildWalkway(model, pad, CABIN)
	local boosterArms = buildArms(model, pad, BOOSTER_ARMS)
	local shipArms = buildArms(model, ground, SHIP_ARMS)
	local catchWalk = buildWalkway(model, ground, HANG)

	-- The launch lift: its button is on the corner of the tower nearest the road.
	local up = liftButton(model, pad * CFrame.new(-15, 1.6 - MOUNT_HEIGHT, 10), "LiftUpPrompt", "Ride up to the ship")
	local down = liftButton(model, pad * CFrame.new(-21, CABIN + 1.5, 2.4), "LiftDownPrompt", "Ride down")
	local catchDown = liftButton(model, ground * CFrame.new(-14, HANG + 1.5, 2.4), "LiftDownPrompt", "Ride down")
	catchDown.Enabled = false
	local liftPrompts = { up, down }

	local dustPart = part(model, "PadDust", Vector3.new(12, 0.2, 12), pad * CFrame.new(0, 1 - MOUNT_HEIGHT, 0), DARK)
	dustPart.Transparency = 1
	dustPart.CanCollide = false
	dustPart.CanQuery = false
	local dust = emitter(dustPart, "rbxasset://textures/particles/smoke_main.dds", Color3.fromRGB(150, 145, 138), 10, 30, 3, 60, 0)
	dust.EmissionDirection = Enum.NormalId.Top
	dust.SpreadAngle = Vector2.new(85, 85)

	local phaseEvent = Instance.new("BindableEvent")
	local countdownEvent = Instance.new("BindableEvent")
	local boosterEvent = Instance.new("BindableEvent")

	local data: Data = {
		model = model,
		_pad = pad,
		_landing = ground,
		_ship = ship,
		_booster = booster,
		_stageJoint = weld(ship.root, booster.root),
		_seats = seats,
		_door = door,
		_doorMesh = doorMesh,
		_flaps = flaps,
		_arm = arm,
		_boosterArms = boosterArms,
		_shipArms = shipArms,
		_catchWalk = catchWalk,
		_catchPrompt = catchDown,
		_console = console,
		_hold = false,
		_tweens = {},
		_dust = dust,
		_liftPrompts = liftPrompts,
		_exitPrompt = exitPrompt,
		_phase = "Idle",
		_flight = 0,
		_riders = {},
		_shipLeg = nil,
		_boosterLeg = nil,
		_boosterReturned = false,
		_heartbeat = nil,
		_phaseEvent = phaseEvent,
		_countdownEvent = countdownEvent,
		_boosterEvent = boosterEvent,
		PhaseChanged = phaseEvent.Event,
		Countdown = countdownEvent.Event,
		BoosterLanded = boosterEvent.Event,
	}
	booster.root.Anchored = false -- now held by the stage joint
	local self: Rocket = setmetatable(data, Rocket)
	setDoor(self, true)
	setFlaps(self, 0.3, 0.3)
	move(self, catchWalk, true, 0)

	liftPrompts[1].Triggered:Connect(function(player)
		ride(player, pad * CFrame.new(-18, CABIN + 3.5, 0))
	end)
	liftPrompts[2].Triggered:Connect(function(player)
		ride(player, groundSpot(self))
	end)
	exitPrompt.Triggered:Connect(function(player)
		ride(player, catchGroundSpot(self))
	end)
	catchDown.Triggered:Connect(function(player)
		ride(player, catchGroundSpot(self))
	end)

	model.Parent = parent
	return self
end

function Rocket.getPhase(self: Rocket): Phase
	return self._phase
end

-- Living players sitting in the crew seats right now.
function Rocket.getSeated(self: Rocket): { Player }
	local seated: { Player } = {}
	for _, seat in self._seats do
		local occupant = seat.Occupant
		if occupant and occupant.Health > 0 and occupant.Parent then
			local player = Players:GetPlayerFromCharacter(occupant.Parent :: Model)
			if player then
				table.insert(seated, player)
			end
		end
	end
	return seated
end

-- Starts the countdown and then the whole flight. With `holdInOrbit` the ship
-- waits in orbit until comeHome. Gives back false, and does nothing, unless the
-- rocket is idle on the pad.
function Rocket.launch(self: Rocket, seconds: number?, holdInOrbit: boolean?): boolean
	if self._phase ~= "Idle" then
		return false
	end
	self._hold = holdInOrbit == true
	self._flight += 1
	local flight = self._flight
	local count = math.max(math.floor(seconds or COUNTDOWN_SECONDS), LOCK_AT)
	setPhase(self, "Countdown")

	task.spawn(function()
		for left = count, 1, -1 do
			if self._flight ~= flight then
				return
			end
			self._countdownEvent:Fire(left)
			if left == LOCK_AT then
				local home = self._ship.root.CFrame
				setLift(self, false)
				-- Nobody may be left standing in the cabin or on the walkway.
				moveStanding(home, Vector3.new(-25, -2, -7.5), Vector3.new(7.5, 12, 7.5), groundSpot(self))
				setDoor(self, false)
				lockRiders(self)
				move(self, self._arm, true, 2)
				self._dust.Enabled = true
				-- Holds riders through the last seconds too.
				startHeartbeat(self)
			end
			task.wait(1)
		end
		if self._flight == flight then
			self._countdownEvent:Fire(0)
			liftOff(self)
		end
	end)
	return true
end

-- Drops the booster. Happens by itself at the top of the ascent.
function Rocket.separate(self: Rocket): boolean
	local joint = self._stageJoint
	if self._phase ~= "Liftoff" or not joint then
		return false
	end
	local ship, booster = self._ship, self._booster
	local position, rotation = held(ship)

	-- Pull the booster where it already is before letting go.
	booster.position.Position = booster.root.Position
	booster.orientation.CFrame = booster.root.CFrame.Rotation
	booster.position.Enabled = true
	booster.orientation.Enabled = true
	joint:Destroy()
	self._stageJoint = nil
	booster.root:SetNetworkOwner(nil)

	setEngines(booster.engines, false)
	setEngines(ship.engines, true)
	if self._hold then
		local upright = self._pad.Rotation
		local orbit = (self._pad * CFrame.new(40, ORBIT_HEIGHT, 0)).Position
		self._shipLeg = makeLeg(CLIMB_SECONDS, function(alpha)
			setFlaps(self, 0.15 + alpha, 0.15 + alpha)
			return CFrame.new(position:Lerp(orbit, ease(alpha))) * rotation:Lerp(upright, ease(alpha * 2))
		end, function()
			-- comeHome may have been called on the way up.
			if not self._hold then
				self:descend()
				return
			end
			-- Anchored, so the crew sit perfectly still for as long as it takes.
			local goal = CFrame.new(orbit) * upright
			ship.root.Anchored = true
			ship.root.CFrame = goal
			setEngines(ship.engines, false)
			setPhase(self, "Orbit")
		end)
	else
		local apogee = (self._landing * CFrame.new(-15, 860, 0)).Position
		self._shipLeg = makeLeg(COAST_SECONDS, function(alpha)
			local out = 1 - (1 - alpha) * (1 - alpha)
			setFlaps(self, 0.15 + alpha, 0.15 + alpha)
			if alpha > 0.6 then
				setEngines(ship.engines, false)
			end
			return CFrame.new(position:Lerp(apogee, out)) * rotation
		end, function()
			self:descend()
		end)
	end
	setPhase(self, "Separation")
	self:returnBooster()
	return true
end

-- Brings a ship that was launched to hold in orbit back down. Called early, it
-- simply stops the ship waiting there. Gives back false if there is no hold.
function Rocket.comeHome(self: Rocket): boolean
	if not self._hold or self._phase == "Idle" then
		return false
	end
	self._hold = false
	if self._phase == "Orbit" then
		self:descend()
	end
	return true
end

-- Flies the loose booster back to the launch tower, whose arms close under its
-- grid fins as it arrives above the mount.
function Rocket.returnBooster(self: Rocket): boolean
	if self._stageJoint or self._boosterLeg or self._boosterReturned or not self._booster.position.Enabled then
		return false
	end
	local booster = self._booster
	local pad = self._pad
	local upright = pad.Rotation
	local start, rotation = held(booster)
	local caught = pad * CFrame.new(0, BOOSTER_MIDDLE + CATCH_LIFT, 0)
	local high = (pad * CFrame.new(70, BOOSTER_MIDDLE + 500, 0)).Position
	local low = (caught * CFrame.new(8, 110, 0)).Position
	-- Leaning back toward the tower for the turnaround burn.
	local leaning = upright * CFrame.Angles(0, 0, math.rad(65))

	local function burn()
		setEngines(booster.engines, true)
		local closing = false
		self._boosterLeg = makeLeg(BOOSTER_BURN_SECONDS, function(alpha)
			if not closing and (1 - alpha) * BOOSTER_BURN_SECONDS <= ARM_SECONDS then
				closing = true
				move(self, self._boosterArms, false, ARM_SECONDS)
			end
			-- Down beside the arms, then sideways into them.
			local out = 1 - (1 - alpha) * (1 - alpha)
			local above = caught:PointToObjectSpace(low)
			local aside = above.X * (1 - ease((alpha - 0.45) / 0.45))
			return caught * CFrame.new(aside, above.Y * (1 - out), 0)
		end, function()
			self._boosterReturned = true
			park(booster, caught)
			self._boosterEvent:Fire()
		end)
	end

	local function fall()
		setEngines(booster.engines, false)
		self._boosterLeg = makeLeg(BOOSTER_FALL_SECONDS, function(alpha)
			local x = high:Lerp(low, ease(alpha))
			local y = high.Y + (low.Y - high.Y) * alpha
			return CFrame.new(x.X, y, x.Z) * upright
		end, burn)
	end

	self._boosterLeg = makeLeg(BOOSTBACK_SECONDS, function(alpha)
		setEngines(booster.engines, alpha > 0.25 and alpha < 0.65)
		local turned = if alpha < 0.3
			then rotation:Lerp(leaning, ease(alpha / 0.3))
			else leaning:Lerp(upright, ease((alpha - 0.6) / 0.4))
		return CFrame.new(start:Lerp(high, ease(alpha))) * turned
	end, fall)
	return true
end

-- Belly first, flip, landing burn into the catch arms. Happens by itself after
-- the coast, or from orbit through comeHome.
function Rocket.descend(self: Rocket): boolean
	if self._phase ~= "Separation" and self._phase ~= "Orbit" then
		return false
	end
	local ship = self._ship
	local landing = self._landing
	local upright = landing.Rotation
	local belly = upright * CFrame.Angles(-math.pi / 2, 0, 0)
	-- From orbit the ship is anchored, with its pull still set to where it is.
	if self._phase == "Orbit" then
		ship.position.Position = ship.root.Position
		ship.orientation.CFrame = ship.root.CFrame.Rotation
		ship.root.Anchored = false
		ship.root:SetNetworkOwner(nil)
	end
	self._hold = false
	local start, rotation = held(ship)
	local final = landing * CFrame.new(0, HANG, 0)
	local flipAt = (final * CFrame.new(14, 200, 0)).Position
	local burnAt = (final * CFrame.new(10, 90, 0)).Position
	local fallSeconds = math.clamp((start.Y - flipAt.Y) / FALL_SPEED, BELLY_SECONDS, LONGEST_FALL_SECONDS)

	local function caught()
		self._shipLeg = nil
		park(ship, final)
		setFlaps(self, 0.3, 0.3)
		local riders = riderPlayers(self._riders)
		unlockRiders(self)
		move(self, self._catchWalk, false, 2)
		self._phase = "ShipLanded"
		self._phaseEvent:Fire("ShipLanded", riders)
		-- The door opens once the walkway is there.
		local flight = self._flight
		task.delay(2, function()
			if self._flight == flight then
				setDoor(self, true)
				self._exitPrompt.Enabled = true
				self._catchPrompt.Enabled = true
			end
		end)
	end

	local function landingBurn()
		setPhase(self, "LandingBurn")
		setEngines(ship.engines, true)
		local closing = false
		self._shipLeg = makeLeg(BURN_SECONDS, function(alpha)
			if not closing and (1 - alpha) * BURN_SECONDS <= ARM_SECONDS then
				closing = true
				move(self, self._shipArms, false, ARM_SECONDS)
			end
			setFlaps(self, 0.9, 0.9)
			local out = 1 - (1 - alpha) * (1 - alpha)
			local above = final:PointToObjectSpace(burnAt)
			local aside = above.X * (1 - ease((alpha - 0.45) / 0.45))
			return final * CFrame.new(aside, above.Y * (1 - out), 0)
		end, caught)
	end

	local function flip()
		setPhase(self, "Flip")
		setEngines(ship.engines, true)
		self._shipLeg = makeLeg(FLIP_SECONDS, function(alpha)
			setFlaps(self, 0.35 + 0.85 * ease(alpha), 0.35 - 0.2 * ease(alpha))
			return CFrame.new(flipAt:Lerp(burnAt, alpha)) * belly:Lerp(upright, ease(alpha))
		end, landingBurn)
	end

	setPhase(self, "BellyDescent")
	self._shipLeg = makeLeg(fallSeconds, function(alpha)
		-- A short burn to start the fall.
		setEngines(ship.engines, alpha < 0.1)
		local wobble = math.sin(alpha * fallSeconds * 3) * 0.2
		setFlaps(self, 0.35 + wobble, 0.35 - wobble)
		local across = start:Lerp(flipAt, ease(alpha))
		local y = start.Y + (flipAt.Y - start.Y) * alpha
		return CFrame.new(across.X, y, across.Z) * rotation:Lerp(belly, ease(alpha * 4))
	end, flip)
	return true
end

-- The middle of the crew's screen, wherever the ship is now.
function Rocket.getConsolePosition(self: Rocket): Vector3
	return self._console.Position
end

-- Puts everything straight back on the pad. Anyone aboard is set down at the
-- foot of the tower. Fires no signals.
function Rocket.reset(self: Rocket)
	self._flight += 1
	stopHeartbeat(self)
	self._shipLeg = nil
	self._boosterLeg = nil
	self._boosterReturned = false
	self._hold = false

	local ship, booster = self._ship, self._booster
	local aboard = self:getSeated()
	for _, rider in self._riders do
		if not table.find(aboard, rider.player) then
			table.insert(aboard, rider.player)
		end
	end
	-- People standing inside would be left in mid air.
	moveStanding(ship.root.CFrame, Vector3.new(-7.5, -2, -7.5), Vector3.new(7.5, 12, 7.5), groundSpot(self))
	unlockRiders(self)
	for _, seat in self._seats do
		unseat(seat)
	end

	if self._stageJoint then
		self._stageJoint:Destroy()
		self._stageJoint = nil
	end
	-- Park both apart, then join them again.
	park(ship, self._pad * CFrame.new(0, CABIN, 0))
	park(booster, self._pad * CFrame.new(0, BOOSTER_MIDDLE, 0))
	self._stageJoint = weld(ship.root, booster.root)
	booster.root.Anchored = false

	for _, tween in self._tweens do
		tween:Cancel()
	end
	table.clear(self._tweens)
	move(self, self._arm, false, 0)
	move(self, self._boosterArms, true, 0)
	move(self, self._shipArms, true, 0)
	move(self, self._catchWalk, true, 0)
	self._catchPrompt.Enabled = false
	setDoor(self, true)
	setFlaps(self, 0.3, 0.3)
	self._dust.Enabled = false
	self._exitPrompt.Enabled = false
	setLift(self, true)
	self._phase = "Idle"

	local spot = groundSpot(self)
	for index, player in aboard do
		local character = player.Character
		if character then
			character:PivotTo(spot * CFrame.new(0, 0, (index - 1) * 3))
		end
	end
end

return Rocket
