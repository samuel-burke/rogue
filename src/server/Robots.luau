--!strict
-- EON's robots. They frighten by being there: no weapons, no damage.
--
-- Each game they have one hidden sense, "Sound", "Light" or "Signal". It stays
-- on the server. Players work it out from what the robots turn toward.
--
-- The server owns where each robot is and what it does. client/RobotsView.luau
-- moves the limbs, plays the sounds and draws the static.
--
-- Robots.build()                    once, after the world is built
-- Robots.reset(random)              new game: sleep and pick a new sense
-- Robots.wake(count)                have `count` robots about (0 to 3)
-- Robots.sleep()                    park them all
-- Robots.hear(position, loudness)   a noise. 0 to 1, where 1 carries 100
--                                   studs. Above 1 it is a range in studs.
-- Robots.getSense()                 server only
-- Robots.Caught:Connect(function(player, position) end)
--                                   someone was taken, from `position`
--
-- A carried radio or key card is asked of server/Items. What a taken player
-- carried is for the Caught handler to drop. Setting "PowerOut" on Workspace
-- puts out the room lights and screens as far as the robots are concerned.

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
-- Found by path, so that a copy of this module (tests/robots_check) works too.
local server = ServerScriptService:FindFirstChild("Server")
local itemsModule = server and server:FindFirstChild("Items")
local Items: any = if itemsModule then require(itemsModule :: ModuleScript) else nil

local SENSES = { "Sound", "Light", "Signal" }
local MAX_ACTIVE = 3

local AGENT = {
	AgentRadius = 2,
	AgentHeight = 9,
	AgentCanJump = false,
	AgentCanClimb = false,
	WaypointSpacing = 6,
}

-- Studs a second. A walking player (11) can always get away.
local CHASE_SPEED = 11.5
local FOLLOW_SPEED = 6 -- toward something it no longer senses
local WANDER_SPEED = 4
local TURN_RATE = 3 -- radians a second

local THINK_SECONDS = 0.2
local REPATH_SECONDS = 0.5
local ALERT_SECONDS = 0.9 -- stops and turns before it walks
local LISTEN_SECONDS = 4
local STUCK_SECONDS = 2
local SENSE_MEMORY = 2

local CATCH_RANGE = 3.5
local WARN_RANGE = 35
local WARN_FORGET_RANGE = 50
local WARN_SECONDS = 2.5 -- this long nearby, heard and seen, before a catch
local HOLD_SECONDS = 5
local FREE_RANGE = 8
local FREE_SECONDS = 2
local DOWN_SECONDS = 8
local RETREAT_SECONDS = 15
local TAKEN_GRACE = 30
local FREED_GRACE = 10
local SPAWN_GRACE = 15
local SPAWN_SAFE_RANGE = 10
local SAFE_AFTER_CATCH = 45
local WAKE_DISTANCE = 60 -- nobody this close to where a robot comes in

local RUNNING_SPEED = 17 -- walking is 13, running is 24
local CAR_NOISE_SPEED = 8
local CAR_HIT_SPEED = 15

local RANGE_RUNNING = 60
local RANGE_CAR = 120
local RANGE_NOISE = 100
local RANGE_FLASHLIGHT = 70
local RANGE_LIT_ROOM = 45
local RANGE_HEADLIGHTS = 100
local RANGE_SIGNAL = 60
local SCREEN_RANGE = 6

-- The room's ceiling lights are on in these round states (see client/Lights).
local LIT_STATES = { Quiet = true, Order = true, Alert = true, Plant = true, Launch = true }

local SPAWN_POINT = Vector3.new(0, 0, 29)
local PARK = Vector3.new(0, -200, 0)
-- Where they walk in from, and back out to.
local EDGES = {
	Vector3.new(-205, 0, 73),
	Vector3.new(-120, 0, 10),
	Vector3.new(175, 0, 0),
	Vector3.new(200, 0, 95),
	Vector3.new(0, 0, 106),
	Vector3.new(-70, 0, 104),
}
-- Somewhere near the base to head for on the way in.
local APPROACH_X, APPROACH_Z = NumberRange.new(-28, 28), NumberRange.new(42, 60)

local SHELL = Color3.fromRGB(176, 182, 190)
local JOINT = Color3.fromRGB(30, 32, 37)
local VISOR = Color3.fromRGB(10, 12, 16)
local FACE = Color3.fromRGB(120, 150, 170)

type Stimulus = {
	position: Vector3,
	range: number,
	needsSight: boolean,
	player: Player?,
}

type Robot = {
	model: Model,
	root: Part,
	state: string,
	position: Vector3, -- on the floor, under its feet
	yaw: number,
	goal: Vector3?,
	until_: number,
	sensedAt: number,
	sensedPlayer: Player?,
	elevated: boolean, -- what it wants is above it
	waypoints: { Vector3 },
	waypoint: number,
	pathGoal: Vector3?,
	lastPath: number,
	computing: boolean,
	stuck: number,
	searches: number,
	held: Player?,
	heldCharacter: Model?,
	freeing: { [Player]: number },
	near: { [Player]: number },
}

local Robots = {}

local caughtEvent = Instance.new("BindableEvent")
Robots.Caught = caughtEvent.Event
Robots.AGENT = AGENT

local random = Random.new()
local sense: string = SENSES[random:NextInteger(1, #SENSES)]
local robots: { Robot } = {}
local folder: Folder? = nil
local screens: { BasePart } = {}
local noises: { Stimulus } = {}
local flashlightOn: { [Player]: boolean } = {}
local graceUntil: { [Player]: number } = {}
local connection: RBXScriptConnection? = nil
local sinceThink = 0

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true

local function refreshParams()
	local ignore: { Instance } = {}
	if folder then
		table.insert(ignore, folder)
	end
	for _, car in CollectionService:GetTagged("ThrusterCar") do
		table.insert(ignore, car)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

---------------------------------------------------------------- the rig

-- "egg" is a sphere stretched to the part's size, "ball" a true sphere, "rod"
-- an upright round bar and "block" a plain box, kept to thin lines.
type Form = "egg" | "ball" | "rod" | "block"

local function newPart(model: Model, name: string, form: Form, size: Vector3, position: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	local cframe = CFrame.new(PARK + position)
	if form == "ball" then
		p.Shape = Enum.PartType.Ball
		p.Size = size
	elseif form == "rod" then
		-- A cylinder's length is its X axis, so it is stood on end.
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(size.Y, size.X, size.Z)
		cframe *= CFrame.Angles(0, 0, math.rad(90))
	else
		p.Size = size
	end
	if form == "egg" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Reflectance = if color == SHELL then 0.12 elseif color == VISOR then 0.3 else 0.04
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Massless = true
	p.Parent = model
	return p
end

local function connect(joint: JointInstance, parent: Part, child: Part, world: CFrame)
	joint.Part0 = parent
	joint.Part1 = child
	joint.C0 = parent.CFrame:ToObjectSpace(world)
	joint.C1 = child.CFrame:ToObjectSpace(world)
	joint.Parent = parent
end

-- `at` is where the two turn about, measured from the feet like every part.
local function join(name: string, parent: Part, child: Part, at: Vector3)
	local motor = Instance.new("Motor6D")
	motor.Name = name
	connect(motor, parent, child, CFrame.new(PARK + at))
end

-- 33 parts, 20 of them on moving joints. About 6.4 studs tall.
local function buildRig(index: number, parent: Instance): Robot
	local model = Instance.new("Model")
	model.Name = "Robot" .. index

	local root = newPart(model, "Root", "block", Vector3.new(1, 1, 1), Vector3.new(0, 0.5, 0), JOINT)
	root.Transparency = 1
	root.Anchored = true
	model.PrimaryPart = root

	local function limb(name: string, form: Form, size: Vector3, position: Vector3, color: Color3, base: Part, motor: string, at: Vector3): Part
		local p = newPart(model, name, form, size, position, color)
		join(motor, base, p, at)
		return p
	end
	-- Fixed to another part: shape only, it never moves by itself.
	local function fixed(name: string, form: Form, size: Vector3, position: Vector3, color: Color3, base: Part): Part
		local p = newPart(model, name, form, size, position, color)
		connect(Instance.new("Weld"), base, p, p.CFrame)
		return p
	end

	local pelvis = limb("Pelvis", "egg", Vector3.new(0.92, 0.5, 0.58), Vector3.new(0, 3.34, 0), SHELL, root, "Hips", Vector3.new(0, 3.25, 0))
	local waist = limb("Waist", "rod", Vector3.new(0.4, 0.75, 0.4), Vector3.new(0, 3.78, 0), JOINT, pelvis, "Spine", Vector3.new(0, 3.55, 0))
	-- A broad upper chest over a narrower midriff, with a dark waist below.
	local torso = limb("Torso", "egg", Vector3.new(1.3, 0.98, 0.68), Vector3.new(0, 4.72, 0), SHELL, waist, "Chest", Vector3.new(0, 4, 0))
	fixed("Midriff", "egg", Vector3.new(0.8, 0.72, 0.5), Vector3.new(0, 4.22, 0), SHELL, torso)
	fixed("Sternum", "block", Vector3.new(0.035, 0.44, 0.04), Vector3.new(0, 4.72, -0.328), JOINT, torso)
	fixed("Collar", "egg", Vector3.new(0.5, 0.14, 0.4), Vector3.new(0, 5.2, 0), JOINT, torso)
	local neck = limb("Neck", "rod", Vector3.new(0.23, 0.48, 0.23), Vector3.new(0, 5.4, 0.02), JOINT, torso, "NeckBase", Vector3.new(0, 5.2, 0))
	local head = limb("Head", "egg", Vector3.new(0.72, 0.9, 0.8), Vector3.new(0, 5.95, 0), SHELL, neck, "Neck", Vector3.new(0, 5.56, 0))
	fixed("Visor", "egg", Vector3.new(0.62, 0.64, 0.56), Vector3.new(0, 5.94, -0.165), VISOR, head)
	-- The light line, set into the dark face.
	local face = limb("Face", "block", Vector3.new(0.36, 0.045, 0.045), Vector3.new(0, 5.98, -0.43), FACE, head, "Face", Vector3.new(0, 5.98, -0.43))
	face.Material = Enum.Material.Neon
	face.Reflectance = 0
	local light = Instance.new("PointLight")
	light.Color = FACE
	light.Range = 7
	light.Brightness = 0.6
	light.Shadows = false
	light.Parent = face
	torso.CastShadow = true
	head.CastShadow = true

	for _, side in { -1, 1 } do
		local tag = if side < 0 then "Left" else "Right"
		local x = side * 0.8
		limb(tag .. "Shoulder", "egg", Vector3.new(0.46, 0.44, 0.48), Vector3.new(side * 0.72, 4.93, 0), SHELL, torso, tag .. "Cap", Vector3.new(side * 0.72, 4.93, 0))
		local upper = limb(tag .. "UpperArm", "egg", Vector3.new(0.29, 1.14, 0.31), Vector3.new(x, 4.36, 0), SHELL, torso, tag .. "Arm", Vector3.new(side * 0.77, 4.88, 0))
		local fore = limb(tag .. "ForeArm", "egg", Vector3.new(0.23, 1.04, 0.25), Vector3.new(x, 3.32, 0), SHELL, upper, tag .. "Elbow", Vector3.new(x, 3.83, 0))
		fixed(tag .. "ElbowBall", "ball", Vector3.one * 0.2, Vector3.new(x, 3.83, 0), JOINT, fore)
		-- The finger block, and a thumb on the inner side.
		local hand = limb(tag .. "Hand", "egg", Vector3.new(0.14, 0.44, 0.26), Vector3.new(x, 2.62, 0), JOINT, fore, tag .. "Wrist", Vector3.new(x, 2.82, 0))
		fixed(tag .. "Thumb", "egg", Vector3.new(0.09, 0.24, 0.1), Vector3.new(x - side * 0.04, 2.66, -0.14), JOINT, hand)

		local lx = side * 0.28
		local thigh = limb(tag .. "Thigh", "egg", Vector3.new(0.42, 1.56, 0.46), Vector3.new(lx, 2.44, 0), SHELL, pelvis, tag .. "Leg", Vector3.new(lx, 3.15, 0))
		fixed(tag .. "HipBall", "ball", Vector3.one * 0.34, Vector3.new(lx, 3.15, 0), JOINT, thigh)
		local shin = limb(tag .. "Shin", "egg", Vector3.new(0.3, 1.6, 0.34), Vector3.new(lx, 0.95, 0), SHELL, thigh, tag .. "Knee", Vector3.new(lx, 1.72, 0))
		fixed(tag .. "KneeBall", "ball", Vector3.one * 0.27, Vector3.new(lx, 1.72, 0), JOINT, shin)
		limb(tag .. "Foot", "egg", Vector3.new(0.32, 0.28, 0.88), Vector3.new(lx, 0.14, -0.2), SHELL, shin, tag .. "Ankle", Vector3.new(lx, 0.24, 0))
		thigh.CastShadow = true
		shin.CastShadow = true
	end

	model:SetAttribute("State", "Parked")
	model.Parent = parent
	return {
		model = model,
		root = root,
		state = "Parked",
		position = PARK,
		yaw = 0,
		goal = nil,
		until_ = 0,
		sensedAt = 0,
		sensedPlayer = nil,
		elevated = false,
		waypoints = {},
		waypoint = 1,
		pathGoal = nil,
		lastPath = 0,
		computing = false,
		stuck = 0,
		searches = 0,
		held = nil,
		heldCharacter = nil,
		freeing = {},
		near = {},
	}
end

---------------------------------------------------------------- players

local function parts(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, root, humanoid
end

local function flatSpeed(part: BasePart): number
	local v = part.AssemblyLinearVelocity
	return Vector2.new(v.X, v.Z).Magnitude
end

local function isCarrying(player: Player): boolean
	return Items ~= nil and (Items.has(player, "Radio") or Items.has(player, "KeyCard"))
end

local function isAtScreen(position: Vector3): boolean
	if Workspace:GetAttribute("PowerOut") == true then
		return false
	end
	for _, screen in screens do
		local at = screen.Position
		if screen:GetAttribute("Powered") ~= false and flatDistance(position, at) <= SCREEN_RANGE and math.abs(position.Y - at.Y) < 7 then
			return true
		end
	end
	return false
end

local function isInLitRoom(position: Vector3): boolean
	if Workspace:GetAttribute("PowerOut") == true then
		return false
	end
	local size = Config.RoomSize
	if math.abs(position.X) > size.X / 2 or math.abs(position.Z) > size.Z / 2 or position.Y > size.Y then
		return false
	end
	local round = ReplicatedStorage:FindFirstChild("Round")
	local state = round and round:GetAttribute("State")
	return type(state) == "string" and (LIT_STATES :: { [string]: boolean })[state] == true
end

local function isHeld(player: Player): boolean
	for _, robot in robots do
		if robot.held == player then
			return true
		end
	end
	return false
end

local function canCatch(player: Player, now: number): boolean
	local _, root, humanoid = parts(player)
	if not root or not humanoid or humanoid.SeatPart or root.Anchored then
		return false
	end
	if now < (graceUntil[player] or 0) or isHeld(player) then
		return false
	end
	return flatDistance(root.Position, SPAWN_POINT) > SPAWN_SAFE_RANGE or root.Position.Y > 12
end

local function theCar(): BasePart?
	local car = CollectionService:GetTagged("ThrusterCar")[1]
	return if car and car:IsA("Model") then car.PrimaryPart else nil
end

-- What gives players away right now, by the sense in play.
local function gather(): { Stimulus }
	local found: { Stimulus } = {}
	local function add(position: Vector3, range: number, needsSight: boolean, player: Player?)
		table.insert(found, { position = position, range = range, needsSight = needsSight, player = player })
	end

	for _, player in Players:GetPlayers() do
		local _, root, humanoid = parts(player)
		if not root or not humanoid or isHeld(player) or os.clock() < (graceUntil[player] or 0) then
			continue
		end
		local position = root.Position
		local seated = humanoid.SeatPart ~= nil
		if sense == "Sound" then
			if not seated and flatSpeed(root) > RUNNING_SPEED then
				add(position, RANGE_RUNNING, false, player)
			end
		elseif sense == "Light" then
			if flashlightOn[player] and not seated then
				add(position, RANGE_FLASHLIGHT, true, player)
			elseif isInLitRoom(position) then
				add(position, RANGE_LIT_ROOM, true, player)
			end
		else
			if isCarrying(player) or (not seated and flatSpeed(root) < 2 and isAtScreen(position)) then
				add(position, RANGE_SIGNAL, false, player)
			end
		end
	end

	local car = theCar()
	if car and car.Parent and sense ~= "Signal" then
		local model = car.Parent :: Instance
		local id = model:GetAttribute("DriverId")
		local driver = if type(id) == "number" and id ~= 0 then Players:GetPlayerByUserId(id) else nil
		if driver then
			if sense == "Sound" and flatSpeed(car) > CAR_NOISE_SPEED then
				add(car.Position, RANGE_CAR, false, driver)
			elseif sense == "Light" then
				add(car.Position, RANGE_HEADLIGHTS, true, driver)
			end
		end
	end

	for _, noise in noises do
		table.insert(found, noise)
	end
	table.clear(noises)
	return found
end

---------------------------------------------------------------- moving

local function setState(robot: Robot, state: string, seconds: number?)
	robot.state = state
	robot.until_ = os.clock() + (seconds or 0)
	robot.stuck = 0
	robot.model:SetAttribute("State", state)
end

local function look(robot: Robot, at: Vector3?)
	robot.model:SetAttribute("Look", at)
end

local function place(robot: Robot)
	robot.root.CFrame = CFrame.new(robot.position + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, robot.yaw, 0)
end

local function setGoal(robot: Robot, goal: Vector3?)
	robot.goal = goal
	if not goal then
		robot.pathGoal = nil
		table.clear(robot.waypoints)
	end
end

local function park(robot: Robot, index: number)
	robot.position = PARK + Vector3.new(index * 8, 0, 0)
	robot.sensedPlayer = nil
	robot.sensedAt = 0
	robot.elevated = false
	setGoal(robot, nil)
	table.clear(robot.near)
	table.clear(robot.freeing)
	setState(robot, "Parked")
	look(robot, nil)
	place(robot)
end

local function edgePoint(away: Vector3?): Vector3
	local good: { Vector3 } = {}
	local best, bestDistance = EDGES[1], -1
	for _, edge in EDGES do
		local nearest = if away then flatDistance(edge, away) else math.huge
		for _, player in Players:GetPlayers() do
			local _, root = parts(player)
			if root then
				nearest = math.min(nearest, flatDistance(edge, root.Position))
			end
		end
		-- Never on top of another robot.
		for _, other in robots do
			if other.state ~= "Parked" and flatDistance(edge, other.position) < 10 then
				nearest = 0
			end
		end
		if nearest >= WAKE_DISTANCE then
			table.insert(good, edge)
		end
		if nearest > bestDistance then
			best, bestDistance = edge, nearest
		end
	end
	return if #good > 0 then good[random:NextInteger(1, #good)] else best
end

local function enter(robot: Robot)
	robot.position = edgePoint(nil)
	local goal = Vector3.new(random:NextNumber(APPROACH_X.Min, APPROACH_X.Max), 0, random:NextNumber(APPROACH_Z.Min, APPROACH_Z.Max))
	local to = goal - robot.position
	robot.yaw = math.atan2(-to.X, -to.Z)
	robot.sensedPlayer = nil
	robot.sensedAt = 0
	robot.elevated = false
	table.clear(robot.near)
	setState(robot, "Wander")
	look(robot, nil)
	setGoal(robot, goal)
	place(robot)
end

-- Whether something solid is in the way, low down or high up. The high check
-- keeps it out of doorways only 7 studs high, so those rooms stay safe.
local function isBlocked(from: Vector3, way: Vector3): boolean
	return Workspace:Spherecast(from + Vector3.new(0, 3, 0), 1.2, way, params) ~= nil
		or Workspace:Spherecast(from + Vector3.new(0, 7.8, 0), 0.6, way, params) ~= nil
end

local function isClear(from: Vector3, to: Vector3): boolean
	local way = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	-- Stop short, so what stands behind a player does not count.
	local length = way.Magnitude - 2
	if length <= 0 then
		return true
	end
	if length > 200 then
		return false
	end
	return not isBlocked(from, way.Unit * length)
end

-- At most one path every half second for each robot.
local function findPath(robot: Robot, goal: Vector3)
	local now = os.clock()
	if robot.computing or now - robot.lastPath < REPATH_SECONDS then
		return
	end
	robot.lastPath = now
	robot.computing = true
	task.spawn(function()
		local path = PathfindingService:CreatePath(AGENT)
		local ok = pcall(function()
			path:ComputeAsync(robot.position + Vector3.new(0, 1, 0), goal + Vector3.new(0, 1, 0))
		end)
		robot.computing = false
		if robot.state == "Parked" then
			return
		end
		table.clear(robot.waypoints)
		robot.pathGoal = goal
		if ok and path.Status == Enum.PathStatus.Success then
			for _, waypoint in path:GetWaypoints() do
				table.insert(robot.waypoints, waypoint.Position)
			end
		end
		robot.waypoint = 2 -- the first is where it stood
	end)
end

local function turnToward(robot: Robot, at: Vector3, dt: number)
	local to = at - robot.position
	if Vector2.new(to.X, to.Z).Magnitude < 0.3 then
		return
	end
	local wanted = math.atan2(-to.X, -to.Z)
	local difference = (wanted - robot.yaw + math.pi) % (math.pi * 2) - math.pi
	robot.yaw += math.clamp(difference, -TURN_RATE * dt, TURN_RATE * dt)
end

-- Walks toward the goal. True once it is there.
local function walk(robot: Robot, speed: number, dt: number): boolean
	local goal = robot.goal
	if not goal then
		return true
	end
	if flatDistance(robot.position, goal) < 1.2 then
		return true
	end

	local target = goal
	if not isClear(robot.position, goal) then
		if not robot.pathGoal or flatDistance(robot.pathGoal, goal) > 3 or robot.stuck > 0.5 then
			findPath(robot, goal)
		end
		local waypoint = robot.waypoints[robot.waypoint]
		while waypoint and flatDistance(robot.position, waypoint) < 1 do
			robot.waypoint += 1
			waypoint = robot.waypoints[robot.waypoint]
		end
		-- With no way through, it walks up to whatever is shut and stops.
		target = waypoint or goal
	end

	local way = Vector3.new(target.X - robot.position.X, 0, target.Z - robot.position.Z)
	local length = way.Magnitude
	if length < 0.05 then
		return false
	end
	local direction = way / length
	local step = math.min(speed * dt, length)
	turnToward(robot, target, dt)

	-- Nothing solid is ever walked through, a shut garage least of all.
	if isBlocked(robot.position, direction * (step + 0.6)) then
		robot.stuck += dt
		return false
	end
	local moved = robot.position + direction * step
	local floor = Workspace:Raycast(moved + Vector3.new(0, 3, 0), Vector3.new(0, -10, 0), params)
	if floor and floor.Position.Y - robot.position.Y <= 1.5 then
		moved = Vector3.new(moved.X, floor.Position.Y, moved.Z)
	end
	robot.position = moved
	robot.stuck = 0
	return false
end

---------------------------------------------------------------- catching

local function letGo(robot: Robot)
	local player = robot.held
	if not player then
		return
	end
	robot.held = nil
	local root = robot.heldCharacter and robot.heldCharacter:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = false
	end
	robot.heldCharacter = nil
	table.clear(robot.freeing)
	player:SetAttribute("RobotHeld", nil)
end

local function retreat(robot: Robot, from: Vector3)
	robot.sensedPlayer = nil
	robot.elevated = false
	setState(robot, "Retreat", RETREAT_SECONDS)
	look(robot, nil)
	setGoal(robot, edgePoint(from))
end

local function grab(robot: Robot, player: Player)
	local character, root = parts(player)
	if not character or not root then
		return
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	robot.held = player
	robot.heldCharacter = character
	table.clear(robot.freeing)
	setGoal(robot, nil)
	setState(robot, "Holding", HOLD_SECONDS)
	look(robot, root.Position + Vector3.new(0, 1.5, 0))
	player:SetAttribute("RobotHeld", true)
end

-- Held too long: they wake at the base without what they carried.
local function take(robot: Robot)
	local player = robot.held :: Player
	local character = robot.heldCharacter
	local from = robot.position
	letGo(robot)
	graceUntil[player] = os.clock() + TAKEN_GRACE
	caughtEvent:Fire(player, from)
	local taken = player:GetAttribute("RobotTaken")
	player:SetAttribute("RobotTaken", (if type(taken) == "number" then taken else 0) + 1)
	if character and character.Parent then
		character:PivotTo(CFrame.new(SPAWN_POINT + Vector3.new(0, 4, 0)))
	end
	retreat(robot, SPAWN_POINT)
	for _, other in robots do
		if other ~= robot and other.state ~= "Parked" and not other.held then
			if flatDistance(other.position, SPAWN_POINT) < SAFE_AFTER_CATCH then
				retreat(other, SPAWN_POINT)
			end
		end
	end
end

-- A teammate does the opposite of what draws it: comes close and keeps still,
-- and stays dark, or comes without anything that signals.
local function isFreeing(robot: Robot, player: Player): boolean
	local _, root, humanoid = parts(player)
	if not root or not humanoid or humanoid.SeatPart or player == robot.held or isHeld(player) then
		return false
	end
	if flatDistance(root.Position, robot.position) > FREE_RANGE or math.abs(root.Position.Y - 3 - robot.position.Y) > 4 then
		return false
	end
	if flatSpeed(root) > 1.5 then
		return false
	end
	if sense == "Light" then
		return not flashlightOn[player]
	elseif sense == "Signal" then
		return not isCarrying(player) and not isAtScreen(root.Position)
	end
	return true
end

local function hold(robot: Robot, dt: number)
	local player = robot.held :: Player
	local character = parts(player)
	if player.Parent ~= Players or character ~= robot.heldCharacter then
		letGo(robot)
		retreat(robot, robot.position)
		return
	end
	for _, other in Players:GetPlayers() do
		if isFreeing(robot, other) then
			robot.freeing[other] = (robot.freeing[other] or 0) + dt
			if robot.freeing[other] >= FREE_SECONDS then
				graceUntil[player] = os.clock() + FREED_GRACE
				graceUntil[other] = os.clock() + FREED_GRACE
				letGo(robot)
				retreat(robot, robot.position)
				return
			end
		else
			robot.freeing[other] = nil
		end
	end
	if os.clock() >= robot.until_ then
		take(robot)
	end
end

local function knockDown(robot: Robot)
	letGo(robot)
	robot.sensedPlayer = nil
	setGoal(robot, nil)
	look(robot, nil)
	setState(robot, "Down", DOWN_SECONDS)
	Robots.hear(robot.position, 1)
end

local function hitByCar(robot: Robot, car: BasePart?): boolean
	if not car or car.Anchored or car.AssemblyLinearVelocity.Magnitude < CAR_HIT_SPEED then
		return false
	end
	local at = car.CFrame:PointToObjectSpace(robot.position + Vector3.new(0, 3, 0))
	return math.abs(at.X) < 5 and math.abs(at.Z) < 9 and math.abs(at.Y) < 5
end

---------------------------------------------------------------- deciding

local function canSee(robot: Robot, at: Vector3): boolean
	local eye = robot.position + Vector3.new(0, 6, 0)
	return Workspace:Raycast(eye, at + Vector3.new(0, 1, 0) - eye, params) == nil
end

local function notice(robot: Robot, stimuli: { Stimulus }, now: number)
	local state = robot.state
	if state == "Holding" or state == "Down" or state == "Retreat" then
		return
	end
	local best: Stimulus? = nil
	local bestDistance = math.huge
	for _, stimulus in stimuli do
		local distance = (stimulus.position - robot.position).Magnitude
		if distance <= stimulus.range and distance < bestDistance then
			if not stimulus.needsSight or canSee(robot, stimulus.position) then
				best, bestDistance = stimulus, distance
			end
		end
	end
	if not best then
		return
	end
	local at = best.position
	robot.sensedAt = now
	robot.sensedPlayer = best.player
	-- Above it: it can only come and stand underneath.
	robot.elevated = at.Y - 3 - robot.position.Y > 5
	setGoal(robot, Vector3.new(at.X, if robot.elevated then robot.position.Y else at.Y - 3, at.Z))
	look(robot, at)
	if state == "Wander" or state == "Still" or state == "Listen" or state == "Search" then
		setState(robot, "Alert", ALERT_SECONDS)
	end
end

local function listen(robot: Robot)
	setGoal(robot, nil)
	setState(robot, "Listen", LISTEN_SECONDS)
end

local function move(robot: Robot, dt: number, now: number)
	local state = robot.state
	if state == "Holding" then
		hold(robot, dt)
	elseif state == "Down" then
		if now >= robot.until_ then
			listen(robot)
		end
	elseif state == "Alert" then
		-- The head goes first, then the body.
		if robot.goal and robot.until_ - now < ALERT_SECONDS / 2 then
			turnToward(robot, robot.goal, dt)
		end
		if now >= robot.until_ then
			setState(robot, "Follow")
		end
	elseif state == "Follow" then
		local fresh = now - robot.sensedAt < SENSE_MEMORY
		local arrived = walk(robot, if fresh then CHASE_SPEED else FOLLOW_SPEED, dt)
		if arrived and robot.elevated and fresh then
			return -- waits below, looking up
		end
		if (arrived and not fresh) or robot.stuck > STUCK_SECONDS then
			robot.searches = 2
			look(robot, nil)
			listen(robot)
		end
	elseif state == "Listen" then
		if now >= robot.until_ then
			if robot.searches > 0 then
				robot.searches -= 1
				local offset = Vector3.new(random:NextNumber(-14, 14), 0, random:NextNumber(-14, 14))
				look(robot, nil)
				setState(robot, "Search", 6)
				setGoal(robot, robot.position + offset)
			else
				look(robot, nil)
				setState(robot, "Still", random:NextNumber(8, 18))
			end
		end
	elseif state == "Search" or state == "Wander" then
		local arrived = walk(robot, WANDER_SPEED, dt)
		if arrived or robot.stuck > STUCK_SECONDS or (state == "Search" and now >= robot.until_) then
			if state == "Search" then
				listen(robot)
			else
				setGoal(robot, nil)
				setState(robot, "Still", random:NextNumber(8, 18))
			end
		end
	elseif state == "Still" then
		if now >= robot.until_ then
			local offset = Vector3.new(random:NextNumber(-24, 24), 0, random:NextNumber(-24, 24))
			setState(robot, "Wander")
			setGoal(robot, robot.position + offset)
		end
	elseif state == "Retreat" then
		local arrived = walk(robot, FOLLOW_SPEED, dt)
		if arrived or now >= robot.until_ then
			setGoal(robot, nil)
			setState(robot, "Still", random:NextNumber(8, 18))
		end
	end
end

local function tryCatch(robot: Robot, now: number)
	local state = robot.state
	if state ~= "Follow" and state ~= "Alert" then
		return
	end
	-- Only what it has just sensed. A silent, dark player can stand beside it.
	local player = robot.sensedPlayer
	if not player or now - robot.sensedAt > SENSE_MEMORY or not canCatch(player, now) then
		return
	end
	local since = robot.near[player]
	if not since or now - since < WARN_SECONDS then
		return
	end
	local _, root = parts(player)
	if not root then
		return
	end
	local at = root.Position
	if flatDistance(at, robot.position) > CATCH_RANGE or math.abs(at.Y - 3 - robot.position.Y) > 3 then
		return
	end
	local chest = robot.position + Vector3.new(0, 4, 0)
	if Workspace:Raycast(chest, at - chest, params) then
		return
	end
	grab(robot, player)
end

local function noteNearby(robot: Robot, now: number)
	for _, player in Players:GetPlayers() do
		local _, root = parts(player)
		local distance = if root then (root.Position - robot.position).Magnitude else math.huge
		if distance <= WARN_RANGE and robot.state ~= "Down" then
			robot.near[player] = robot.near[player] or now
		elseif distance > WARN_FORGET_RANGE or robot.state == "Down" then
			robot.near[player] = nil
		end
	end
end

local function step(dt: number)
	dt = math.min(dt, 0.1)
	local now = os.clock()
	sinceThink += dt
	local stimuli: { Stimulus }? = nil
	if sinceThink >= THINK_SECONDS then
		sinceThink = 0
		refreshParams()
		stimuli = gather()
	end
	local car = theCar()
	for _, robot in robots do
		if robot.state == "Parked" then
			continue
		end
		if stimuli then
			noteNearby(robot, now)
			notice(robot, stimuli, now)
		end
		if robot.state ~= "Down" and hitByCar(robot, car) then
			knockDown(robot)
		end
		move(robot, dt, now)
		tryCatch(robot, now)
		if robot.state ~= "Parked" then
			place(robot)
		end
	end
end

---------------------------------------------------------------- API

function Robots.build()
	if folder then
		return
	end
	local new = Instance.new("Folder")
	new.Name = "Robots"
	folder = new
	for index = 1, MAX_ACTIVE do
		local robot = buildRig(index, new)
		table.insert(robots, robot)
		park(robot, index)
	end
	new.Parent = Workspace

	table.clear(screens)
	for _, name in { "CommandRoom", "PowerPlant" } do
		local model = Workspace:FindFirstChild(name)
		if model then
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") and string.sub(item.Name, -6) == "Screen" then
					table.insert(screens, item)
				end
			end
		end
	end

	local shared = ReplicatedStorage:FindFirstChild("RobotsShared")
	if not shared then
		local made = Instance.new("Folder")
		made.Name = "RobotsShared"
		local remote = Instance.new("RemoteEvent")
		remote.Name = "Flashlight"
		remote.Parent = made
		made.Parent = ReplicatedStorage
		shared = made
	end
	local remote = (shared :: Instance):FindFirstChild("Flashlight") :: RemoteEvent
	remote.OnServerEvent:Connect(function(player: Player, on: unknown)
		if type(on) == "boolean" then
			flashlightOn[player] = on
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		for _, robot in robots do
			if robot.held == player then
				letGo(robot)
				retreat(robot, robot.position)
			end
			robot.near[player] = nil
			robot.freeing[player] = nil
		end
		flashlightOn[player] = nil
		graceUntil[player] = nil
	end)

	-- A fresh character is left alone for a while.
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			graceUntil[player] = math.max(graceUntil[player] or 0, os.clock() + SPAWN_GRACE)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end

	-- In Studio, set these on Workspace to try them without playing up to
	-- it: "RobotSense" first, then "RobotCount" (0 to 3).
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("RobotSense"):Connect(function()
			local wanted = Workspace:GetAttribute("RobotSense")
			if type(wanted) == "string" and table.find(SENSES, wanted) then
				sense = wanted
			end
		end)
		Workspace:GetAttributeChangedSignal("RobotCount"):Connect(function()
			local count = Workspace:GetAttribute("RobotCount")
			if type(count) == "number" then
				Robots.wake(count)
			end
		end)
	end
end

function Robots.sleep()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for index, robot in robots do
		letGo(robot)
		park(robot, index)
	end
	table.clear(noises)
end

function Robots.reset(newRandom: Random)
	Robots.sleep()
	random = newRandom
	sense = SENSES[random:NextInteger(1, #SENSES)]
end

function Robots.wake(count: number)
	if not folder then
		return
	end
	count = math.clamp(math.floor(count), 0, MAX_ACTIVE)
	if count == 0 then
		Robots.sleep()
		return
	end
	refreshParams()
	for index, robot in robots do
		if index > count then
			letGo(robot)
			park(robot, index)
		elseif robot.state == "Parked" then
			enter(robot)
		end
	end
	if not connection then
		sinceThink = 0
		connection = RunService.Heartbeat:Connect(step)
	end
end

function Robots.hear(position: Vector3, loudness: number)
	if not connection or sense ~= "Sound" or loudness <= 0 then
		return
	end
	-- Whoever is standing at the noise made it.
	local maker: Player? = nil
	local nearest = 7
	for _, player in Players:GetPlayers() do
		local _, root = parts(player)
		if root and (root.Position - position).Magnitude < nearest then
			maker, nearest = player, (root.Position - position).Magnitude
		end
	end
	table.insert(noises, {
		-- Stimuli are given at body height, three studs off the floor.
		position = if maker then position else position + Vector3.new(0, 3, 0),
		range = if loudness <= 1 then loudness * RANGE_NOISE else loudness,
		needsSight = false,
		player = maker,
	})
end

function Robots.getSense(): string
	return sense
end

-- Takes the rigs away again. Only for tests/robots_check.
function Robots.destroy()
	Robots.sleep()
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(robots)
end

return Robots
