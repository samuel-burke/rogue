--!strict
-- Plays the moves of shared/MoveData.luau on everyone's body: smashing,
-- prying, turning, plugging in, climbing in and all the rest.
--
-- Each client works out every body by itself. What someone does comes from one
-- attribute on their character ("Move", set by server/Moves.luau), and what
-- they go on doing (carrying, spraying, driving, working a console) from what
-- the game shares already. Your own prompts start at once, without waiting for
-- the server. Nothing here holds a player back or changes when things happen.
--
-- Under the moves is the game's own standing, walking and running (Gait.luau).
-- Roblox's own animations are written to the joints before PreSimulation, so
-- this comes after them. They still show where Gait leaves a body alone: in a
-- seat, in a scene and far away.
--
-- Moves.play(name, target?)   your own body, now, for a move the server will
--                             also hear about
-- Moves.stop()
--
-- Set the Workspace attribute "Move" to a name in Studio to see it on everyone.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BodyOrder = require(script.Parent.BodyOrder)
local Cinema = require(script.Parent.Cinema)
local Fallen = require(script.Parent.Fallen)
local Gait = require(script.Parent.Gait)
local Knockdown = require(script.Parent.Knockdown)
local MoveData = require(ReplicatedStorage.Shared.MoveData)
local MoveProps = require(script.Parent.MoveProps)

local FAR = 150 -- studs from the camera
local BLEND = 0.12
local HAND_OVER = 0.15 -- between Roblox's own and Gait's
local LOOK_GAP = 0.2 -- between two looks at what everyone is busy with
local ECHO = 1.5 -- the server's word for a move already begun here
local WALKING = 1.5 -- studs a second
local GONE = 11 -- from the target: they have walked off
local REACH_FULL, REACH_NONE = 5, 9 -- studs from the shoulder
local HAND = 0.25 -- from the wrist to the palm
local FOOT = 0.4 -- from the ankle, or a bent knee, to the ground
local TURN_SECONDS, TURN_SPEED = 0.35, 14
local DRIVEN_OFF = 4
local HOT = 6.5
local BRACE_WIDE, BRACE_FROM, BRACE_TO = 7, 28, 34
local FAN = Vector3.new(-41, 3, 4.75)
local CAR_WHEEL = CFrame.new(-1.35, 0.62, -1.42) -- from the middle of the chassis
local TRUCK_WHEEL = CFrame.new(0, 0.2, -1.75) -- from the driver
local LEVEL = Vector3.new(1, 0, 1)

-- These stay with the walk while someone is walking.
local BELOW: { [string]: boolean } = { R = true, RH = true, RK = true, RA = true, LH = true, LK = true, LA = true }

-- A Motor6D, or an AnimationConstraint on newer characters. Both have
-- Transform, C0 and C1.
type Joint = { motor: any, base: CFrame, wrote: CFrame? }
type Play = {
	name: string,
	move: MoveData.Move,
	tracks: MoveData.Tracks,
	startedAt: number,
	target: Vector3?,
	-- What the hands are measured from, if it is something that moves.
	follow: BasePart?,
	offset: CFrame,
	weight: number,
	isEnding: boolean,
	phase: number,
	isStance: boolean,
	isHeld: boolean, -- goes on until it is stopped
	isMine: boolean, -- began here, before the server said so
	prompt: ProximityPrompt?,
	tool: Instance?,
}
type Body = {
	character: Model,
	player: Player?,
	isOwn: boolean,
	humanoid: Humanoid,
	root: BasePart,
	joints: { [string]: Joint },
	plays: { Play },
	walker: Gait.Walker,
	ours: number, -- how much of the body is Gait's, 1 all of it
	base: { [string]: CFrame }, -- kept, so that no table is made for a frame
	pose: { [string]: CFrame },
	legs: number, -- 1 standing still, 0 walking
	steer: number,
	isTouched: boolean,
	links: { RBXScriptConnection },
}
type Work = { stance: string, at: Vector3 }

local own = Players.LocalPlayer
local Moves = {}
local bodies: { [Model]: Body } = {}
local works: { [number]: Work } = {} -- who is at which console, by UserId
local drivers: { [number]: { model: Model, isTruck: boolean } } = {}
local flames: { Vector3 } = {}
local hazards: Instance? = nil
local fan: Instance? = nil
local isBraced = false -- a siege is on
local saidName, saidAt = "", 0

-- BODIES ------------------------------------------------------------------------

local function readJoints(motors: Gait.Motors): { [string]: Joint }
	local joints: { [string]: Joint } = {}
	for short, motor in motors do
		joints[short] = { motor = motor, base = motor.Transform, wrote = nil }
	end
	return joints
end

local function removePlay(body: Body, index: number)
	local play = body.plays[index]
	if play.tool then
		play.tool:Destroy()
		play.tool = nil
	end
	table.remove(body.plays, index)
end

-- Back to what Roblox's own animation last said.
local function letGo(body: Body)
	for index = #body.plays, 1, -1 do
		removePlay(body, index)
	end
	if not body.isTouched then
		return
	end
	body.isTouched = false
	for _, joint in body.joints do
		local wrote = joint.wrote
		if wrote and joint.motor.Transform:FuzzyEq(wrote, 1e-4) then
			joint.motor.Transform = joint.base
		end
		joint.wrote = nil
	end
end

local function add(body: Body, name: string, target: Vector3?, age: number, isStance: boolean): Play
	local move = MoveData.moves[name]
	local play: Play = {
		name = name,
		move = move,
		tracks = MoveData.tracks(name),
		startedAt = os.clock() - age,
		target = target,
		follow = nil,
		offset = CFrame.identity,
		weight = 0,
		isEnding = false,
		phase = -1,
		isStance = isStance,
		isHeld = move.loop ~= nil,
		isMine = false,
		prompt = nil,
		tool = nil,
	}
	if isStance then
		-- Under whatever else they do.
		local at = 1
		while body.plays[at] and body.plays[at].isStance do
			at += 1
		end
		table.insert(body.plays, at, play)
	else
		for _, other in body.plays do
			if not other.isStance then
				other.isEnding = true
			end
		end
		table.insert(body.plays, play)
	end
	-- Hands that carry something already have no room for a tool.
	local out = body.player and (body.player:GetAttribute("InHand") or body.player:GetAttribute("Load"))
	if move.tool and out == nil then
		play.tool = MoveProps.hold(body.character, move.tool)
	end
	return play
end

local function heard(body: Body)
	local name, startedAt, target = MoveData.read(body.character:GetAttribute("Move"))
	if not name then
		-- Stopped. What began here ends with the prompt here.
		for _, play in body.plays do
			if not play.isStance and play.isHeld and not play.isMine then
				play.isEnding = true
			end
		end
		return
	end
	if body.isOwn and name == saidName and os.clock() - saidAt < ECHO then
		return
	end
	local move = MoveData.moves[name]
	local age = math.max(0, Workspace:GetServerTimeNow() - startedAt)
	if age > (if move.loop then 65 else 1.5) then
		return
	end
	-- A late one catches up a little, but never loses its start.
	add(body, name, target, math.min(age, 0.15), false)
end

local function removeBody(character: Model)
	local body = bodies[character]
	if body then
		bodies[character] = nil
		for _, link in body.links do
			link:Disconnect()
		end
		letGo(body)
		Gait.remove(character)
	end
end

local function addBody(character: Model, player: Player?): Body?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return nil
	end
	local motors = Gait.motorsOf(character)
	if not motors then
		return nil -- still arriving, or not a blocky R15 one
	end
	local body: Body = {
		character = character,
		player = player,
		isOwn = player == own,
		humanoid = humanoid,
		root = root,
		joints = readJoints(motors),
		plays = {},
		walker = Gait.add(character, humanoid, root, motors, if player then player.UserId else 0),
		ours = 0,
		base = {},
		pose = {},
		legs = 1,
		steer = 0,
		isTouched = false,
		links = {},
	}
	bodies[character] = body
	table.insert(body.links, character:GetAttributeChangedSignal("Move"):Connect(function()
		heard(body)
	end))
	heard(body)
	return body
end

-- WHAT EVERYONE IS BUSY WITH -----------------------------------------------------

local STANCES: { [string]: string } = {
	Valves = "TurnDial", ValvesTwo = "TurnDial", Pressure = "TurnDial",
	Breakers = "WorkLevers", Lockout = "WorkPlugs", Abort = "WorkLevers", AbortTwo = "WorkLevers", Keys = "HoldKey",
}

local function rootOf(userId: number): BasePart?
	local player = Players:GetPlayerByUserId(userId)
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function watchConsoles(room: Instance, round: Instance)
	local consoles = room:WaitForChild("Consoles")
	local function place(name: unknown): Vector3?
		local part = if type(name) == "string" then consoles:FindFirstChild(name) else nil
		return if part and part:IsA("BasePart") then part.Position else nil
	end
	local function read()
		local text = round:GetAttribute("Crises")
		local ok, list = pcall(function()
			return HttpService:JSONDecode(if type(text) == "string" and text ~= "" then text else "[]")
		end)
		table.clear(works)
		if not ok or type(list) ~= "table" then
			return
		end
		for _, item in list :: { any } do
			local at, second = place(item.site), place(item.partner)
			if not at or type(item.users) ~= "table" then
				continue
			end
			for _, id in item.users :: { number } do
				local root = rootOf(id)
				if not root then
					continue
				end
				local isSecond = second ~= nil and (root.Position - second).Magnitude < (root.Position - at).Magnitude
				works[id] = { stance = STANCES[item.kind] or "Type", at = if isSecond and second then second else at }
			end
		end
	end
	round:GetAttributeChangedSignal("Crises"):Connect(read)
	read()
end

-- Whoever is at a wheel. Only their own client is told which seat they are in.
local function findDrivers()
	table.clear(drivers)
	for _, tag in { "ThrusterCar", "ArmyTruck", "TownCar" } do
		for _, model in CollectionService:GetTagged(tag) do
			local isTruck = tag ~= "ThrusterCar"
			local id = model:GetAttribute(if isTruck then "Seat1" else "DriverId")
			if model:IsA("Model") and type(id) == "number" and id ~= 0 then
				drivers[id] = { model = model, isTruck = isTruck }
			end
		end
	end
end

local function findHazards()
	table.clear(flames)
	isBraced = false
	local world = hazards
	for _, item in if world then world:GetChildren() else {} do
		if item.Name == "Flame" and item:IsA("BasePart") then
			table.insert(flames, item.Position)
		elseif item.Name == "Shutter" then
			isBraced = true
		end
	end
end

local function isWalking(body: Body): boolean
	if body.humanoid.Sit then
		return false
	end
	local velocity = body.root.AssemblyLinearVelocity
	return (velocity * LEVEL).Magnitude > WALKING
		or math.abs(velocity.Y) > 8
		or (body.isOwn and body.humanoid.MoveDirection.Magnitude > 0.1)
end

local function stanceOf(body: Body): (string?, Vector3?)
	local player = body.player
	if not player then
		return nil, nil
	end
	local at = body.root.Position
	if body.humanoid.Sit then
		if drivers[player.UserId] then
			return "Drive", nil
		end
		return if player:GetAttribute("InHand") == "Mug" then "HoldMug" else nil, nil
	elseif player:GetAttribute("HeldSince") ~= nil or player:GetAttribute("Burden") ~= nil then
		return "CarryHeavy", nil
	elseif player:GetAttribute("Tool") == "Extinguisher" then
		return if player:GetAttribute("Spraying") then "Spray" else "HoldCan", nil
	end
	local work = works[player.UserId]
	if work and (work.at - at).Magnitude < 16 then
		return work.stance, work.at
	elseif isBraced and math.abs(at.X) < BRACE_WIDE and at.Z > BRACE_FROM and at.Z < BRACE_TO and at.Y < 8 then
		return if isWalking(body) then nil else "BraceDoor", Vector3.new(at.X, at.Y, BRACE_TO)
	end
	local machine = fan
	if machine and machine:GetAttribute("Since") and not player:GetAttribute("Grip") then
		if at.X > -41.5 and at.X < 40 and math.abs(at.Z) < 33 and at.Y < 18 then
			return "LeanWind", FAN
		end
	end
	for _, flame in flames do
		if (flame - at).Magnitude < HOT then
			return "HotFace", nil
		end
	end
	if player:GetAttribute("InHand") == "Mug" then
		return "HoldMug", nil
	end
	return nil, nil
end

local function setStance(body: Body)
	local name, target = stanceOf(body)
	local current: Play? = nil
	for _, play in body.plays do
		if play.isStance and not play.isEnding then
			current = play
		end
	end
	if current and current.name == name then
		current.target = target
		return
	end
	if current then
		current.isEnding = true
	end
	if not name then
		return
	end
	local play = add(body, name, target, 0, true)
	local driving = if name == "Drive" and body.player then drivers[body.player.UserId] else nil
	if driving then
		local chassis = driving.model.PrimaryPart
		if driving.isTruck or not chassis then
			play.follow, play.offset = body.root, TRUCK_WHEEL
		else
			play.follow, play.offset = chassis, CAR_WHEEL
		end
	end
end

local function look()
	findDrivers()
	findHazards()
	if hazards and not fan and hazards.Parent then
		fan = hazards.Parent:FindFirstChild("IntakeFan")
	end
	for character, body in bodies do
		local player = body.player
		if not character:IsDescendantOf(Workspace) or (player and player.Character ~= character) then
			removeBody(character)
			continue
		end
		-- A change of clothes can bring new parts.
		for _, joint in body.joints do
			if not joint.motor:IsDescendantOf(character) then
				removeBody(character)
				break
			end
		end
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and character:IsDescendantOf(Workspace) then
			local body = bodies[character] or addBody(character, player)
			if body and body.humanoid.Health > 0 then
				setStance(body)
			end
		end
	end
end

-- ONE BODY, ONE FRAME ------------------------------------------------------------

local function turned(value: Vector3): CFrame
	return CFrame.fromEulerAnglesXYZ(math.rad(value.X), math.rad(value.Y), math.rad(value.Z))
end

-- Where a joint puts the part it moves.
local function through(from: CFrame, joint: Joint, transform: CFrame): CFrame
	return from * joint.motor.C0 * transform * joint.motor.C1:Inverse()
end

-- The least turn that takes one direction to another.
local function swing(from: Vector3, to: Vector3): CFrame
	local a, b = from.Unit, to.Unit
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-4 then
		return if a:Dot(b) > 0 then CFrame.identity else CFrame.Angles(math.pi, 0, 0)
	end
	return CFrame.fromAxisAngle(axis.Unit, math.atan2(axis.Magnitude, a:Dot(b)))
end

-- Bends one arm so that its palm is at `goal`, by `share`.
local function reach(body: Body, pose: { [string]: CFrame }, side: string, torso: CFrame, goal: Vector3, share: number)
	local shoulder, elbow, wrist = body.joints[side .. "S"], body.joints[side .. "E"], body.joints[side .. "W"]
	local d = (torso * shoulder.motor.C0):PointToObjectSpace(goal)
	share *= math.clamp((REACH_NONE - d.Magnitude) / (REACH_NONE - REACH_FULL), 0, 1)
	if share <= 0.001 or d.Magnitude < 0.05 then
		return
	end
	-- The upper arm, and the lower one down to the palm.
	local u: Vector3 = elbow.motor.C0.Position - shoulder.motor.C1.Position
	local v: Vector3 = wrist.motor.C0.Position - elbow.motor.C1.Position - Vector3.new(0, HAND, 0)
	local long = math.clamp(d.Magnitude, 0.4, u.Magnitude + v.Magnitude - 0.03)
	local a = u.Y * v.Y + u.Z * v.Z
	local b = u.Z * v.Y - u.Y * v.Z
	local size = math.sqrt(a * a + b * b)
	if size < 1e-4 then
		return
	end
	local k = (long * long - u:Dot(u) - v:Dot(v)) / 2 - u.X * v.X
	local bend = CFrame.Angles(math.atan2(b, a) + math.acos(math.clamp(k / size, -1, 1)), 0, 0)
	local hand = u + bend * v
	local before = pose[side .. "S"].Rotation
	local after = swing(before * hand, d) * before
	pose[side .. "S"] = pose[side .. "S"]:Lerp(after, share)
	pose[side .. "E"] = pose[side .. "E"]:Lerp(bend, share)
end

-- How far below the hips the lower foot is. A bent knee can be lower.
local function lowest(body: Body, pose: { [string]: CFrame }): number
	local joints = body.joints
	local hips = through(CFrame.identity, joints.R, pose.R)
	local low = math.huge
	for _, side in { "R", "L" } do
		local hip, knee, ankle = joints[side .. "H"], joints[side .. "K"], joints[side .. "A"]
		local thigh = through(hips, hip, pose[side .. "H"])
		local bend = thigh * knee.motor.C0
		local shin = through(thigh, knee, pose[side .. "K"])
		low = math.min(low, bend.Position.Y - FOOT, (shin * ankle.motor.C0).Position.Y - FOOT)
	end
	return low
end

-- Where a play's hands are measured from.
local function frameOf(body: Body, play: Play, torso: CFrame): CFrame?
	local root = body.root.CFrame
	if play.follow then
		return play.follow.CFrame * play.offset
	elseif play.move.frame == "Torso" then
		return torso
	elseif play.move.frame == "Root" then
		return root
	end
	local target = play.target
	if not target then
		-- Nothing named: something at arm's length.
		return root * CFrame.new(0, 0.6, -1.9)
	end
	local level = play.move.level
	local at = if level then Vector3.new(target.X, root.Position.Y + level, target.Z) else target
	local way = (at - root.Position) * LEVEL
	if way.Magnitude < 0.3 then
		way = root.LookVector * LEVEL
	end
	if way.Magnitude < 0.01 then
		return nil
	end
	return CFrame.lookAt(at, at + way)
end

local function sample(play: Play, channel: string): Vector3?
	local track = play.tracks[channel]
	return if track then MoveData.sample(track, play.phase) else nil
end

local function smooth(x: number): number
	return x * x * (3 - 2 * x)
end

-- Moves the clock of each play on, and says what is over.
local function advance(body: Body, dt: number, clock: number, walking: boolean)
	local seated = body.humanoid.Sit
	local speed = body.root.AssemblyLinearVelocity.Magnitude
	for index = #body.plays, 1, -1 do
		local play = body.plays[index]
		local move = play.move
		local time = clock - play.startedAt
		local before = play.phase
		local loop = move.loop
		local isOver = false
		if loop and time > loop.Max then
			play.phase = loop.Min + (time - loop.Min) % (loop.Max - loop.Min)
		else
			play.phase = math.min(time, move.seconds)
			isOver = not loop and time > move.seconds - BLEND
		end

		local prompt = play.prompt
		local target = play.target
		if seated then
			isOver = isOver or not move.sits or (not play.isStance and speed > DRIVEN_OFF)
		elseif move.sits and not move.walks and time > 0.4 then
			isOver = true -- out of the seat again, or never in it
		end
		if prompt and (not prompt.Enabled or not prompt.Parent) then
			isOver = true
		elseif target and not play.isStance and (target - body.root.Position).Magnitude > GONE + 5 then
			isOver = true
		end
		play.isEnding = play.isEnding or isOver

		local goal = if play.isEnding or (walking and not move.walks and not move.sits) then 0 else 1
		play.weight += math.clamp(goal - play.weight, -dt / BLEND, dt / BLEND)

		if not play.isEnding then
			for _, cue in move.cues or {} do
				local at = cue[1] :: number
				local isDue = if play.phase >= before then at > before and at <= play.phase else at > before or (at <= play.phase and loop ~= nil and at >= loop.Min)
				if isDue and play.weight > 0.2 then
					MoveProps.cue(cue[2] :: string, target, body.character, body.isOwn)
				end
			end
		end
		if play.isEnding and play.weight <= 0 then
			removePlay(body, index)
		end
	end
end

-- Turns your own body to what it works on. It is never moved.
local function face(body: Body, dt: number, clock: number, walking: boolean)
	local root, humanoid = body.root, body.humanoid
	if walking or humanoid.Sit or humanoid.PlatformStand or root.Anchored then
		return
	end
	local camera = Workspace.CurrentCamera
	if own:GetAttribute("Firing") or (camera and camera.Focus and (camera.CFrame.Position - camera.Focus.Position).Magnitude < 1) then
		return -- a gun or first person turns it
	end
	local play = body.plays[#body.plays]
	local target = play and play.target
	if not play or not target or not play.move.faces or play.isEnding or clock - play.startedAt > TURN_SECONDS then
		return
	end
	local way = (target - root.Position) * LEVEL
	local ahead = root.CFrame.LookVector * LEVEL
	if way.Magnitude < 0.5 or ahead.Magnitude < 0.1 then
		return
	end
	local angle = math.atan2(ahead:Cross(way).Y, ahead:Dot(way))
	if math.abs(angle) > 0.03 then
		root.CFrame *= CFrame.Angles(0, angle * (1 - math.exp(-TURN_SPEED * dt)), 0)
	end
end

local function draw(body: Body, dt: number, walking: boolean)
	local joints = body.joints
	local seated = body.humanoid.Sit
	body.legs += math.clamp((if walking then 0 else 1) - body.legs, -dt / BLEND, dt / BLEND)
	local legs = smooth(body.legs)

	local base, pose = body.base, body.pose
	local gait, ours = body.walker.state.pose, smooth(body.ours)
	for short, joint in joints do
		local now: CFrame = joint.motor.Transform
		-- Roblox does not write every joint on every frame.
		if not joint.wrote or not now:FuzzyEq(joint.wrote, 1e-4) then
			joint.base = now
		end
		local under = joint.base
		if ours > 0 then
			under = if ours >= 1 then gait[short] else under:Lerp(gait[short], ours)
		end
		base[short] = under
		pose[short] = under
	end

	for _, play in body.plays do
		local weight = smooth(play.weight)
		for short in joints do
			local value = sample(play, short)
			local place = if short == "R" then sample(play, "RP") else nil
			if value or place then
				local goal = turned(value or Vector3.zero)
				if place then
					goal = CFrame.new(place) * goal
				end
				pose[short] = pose[short]:Lerp(goal, if BELOW[short] then weight * legs else weight)
			end
		end
		local lean, target = play.move.leans, play.target
		if lean and target then
			local way = body.root.CFrame:VectorToObjectSpace((target - body.root.Position) * LEVEL)
			local axis = Vector3.yAxis:Cross(way)
			if axis.Magnitude > 0.1 then
				pose.R = CFrame.fromAxisAngle(axis.Unit, math.rad(lean) * weight) * pose.R
			end
		end
	end

	-- Bent legs bring the body down, so the feet stay where they were.
	if not seated and #body.plays > 0 then
		local drop = lowest(body, pose) - lowest(body, base)
		pose.R = CFrame.new(0, math.clamp(-drop, -2, 0.5), 0) * pose.R
	end

	local yaw = if seated then math.clamp(body.root.AssemblyAngularVelocity.Y * 0.6, -0.7, 0.7) else 0
	body.steer += (yaw - body.steer) * (1 - math.exp(-8 * dt))

	local hips = through(body.root.CFrame, joints.R, pose.R)
	local torso = through(hips, joints.W, pose.W)
	for index, play in body.plays do
		if not play.tracks.RI and not play.tracks.LI then
			continue
		end
		local from = frameOf(body, play, torso)
		if not from then
			continue
		end
		if play.name == "Drive" then
			from *= CFrame.Angles(0, 0, body.steer)
		end
		for _, side in { "R", "L" } do
			local share = sample(play, side .. "I")
			if not share then
				continue
			end
			-- What is laid over this one has the arm.
			local weight = smooth(play.weight) * share.X
			for later = index + 1, #body.plays do
				local other = body.plays[later]
				if other.tracks[side .. "S"] then
					weight *= 1 - smooth(other.weight)
				end
			end
			local offset = sample(play, side .. "O") or Vector3.zero
			reach(body, pose, side, torso, from * offset, weight)
		end
	end

	for short, joint in joints do
		joint.motor.Transform = pose[short]
		joint.wrote = pose[short]
	end
	body.isTouched = true
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local clock = os.clock()
	-- A scene has its own figures, and its own way with everyone's bodies.
	-- The short ones in the hall show the crew as it is.
	local isScene = (own:GetAttribute("InScene") == true or Cinema.isPlaying()) and not Cinema.isShort()
	for _, body in bodies do
		-- The dead go down whole, wherever they are looked at from.
		if
			body.humanoid.Health <= 0
			and body.root:IsDescendantOf(Workspace)
			and Fallen.step(body.character, body.humanoid, body.root, body.joints, body.walker.rig.floor, if body.isTouched then body.pose else nil)
		then
			for index = #body.plays, 1, -1 do
				removePlay(body, index)
			end
			continue
		end
		local isOut = body.humanoid.Health <= 0
			or not body.root:IsDescendantOf(Workspace)
			or (body.root.Position - eye).Magnitude > FAR
			or (body.isOwn and isScene)
		if not isOut and not isScene and Knockdown.pose(body.character, body.joints) then
			body.isTouched = true
			Gait.pause(body.walker)
			body.ours = 0
			continue
		end
		if isOut then
			letGo(body)
			Gait.pause(body.walker)
			body.ours = 0
			continue
		end
		if isScene then
			Gait.pause(body.walker)
			body.ours = 0
		else
			local isGaits = Gait.step(body.walker, dt) ~= nil
			body.ours += math.clamp((if isGaits then 1 else 0) - body.ours, -dt / HAND_OVER, dt / HAND_OVER)
		end
		if #body.plays > 0 then
			local walking = isWalking(body)
			advance(body, dt, clock, walking)
			if body.isOwn then
				face(body, dt, clock, walking)
			end
		end
		if #body.plays > 0 or body.ours > 0 then
			draw(body, dt, isWalking(body))
		elseif body.isTouched then
			letGo(body)
		end
	end
end

-- YOUR OWN ----------------------------------------------------------------------

local function mine(): Body?
	local character = own.Character
	return if character then bodies[character] else nil
end

local function say(name: string, target: Vector3?): Play?
	local body = mine()
	if not body or body.humanoid.Health <= 0 then
		return nil
	end
	saidName, saidAt = name, os.clock()
	local play = add(body, name, target, 0, false)
	play.isMine = true
	return play
end

function Moves.play(name: string, target: Vector3?)
	if MoveData.moves[name] then
		say(name, target)
	end
end

function Moves.stop()
	local body = mine()
	for _, play in if body then body.plays else {} do
		if not play.isStance then
			play.isEnding = true
		end
	end
end

local function watchPrompts()
	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt: ProximityPrompt, player: Player)
		if player ~= own then
			return
		end
		local name = MoveData.ofPrompt(prompt, player)
		local play = if name then say(name, MoveData.placeOf(prompt)) else nil
		if play then
			play.prompt = prompt
		end
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt: ProximityPrompt, player: Player)
		local body = if player == own then mine() else nil
		for _, play in if body then body.plays else {} do
			if play.prompt == prompt then
				play.isEnding = true
			end
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if player ~= own then
			return
		end
		local _, name = MoveData.ofPrompt(prompt, player)
		if name then
			say(name, MoveData.placeOf(prompt))
		end
	end)
end

-- A day is won: everyone lets go, each in their own way, and not all at once. Every
-- client gives the same person the same one.
local function easeUp()
	local list: { Body } = {}
	for _, body in bodies do
		if body.player and body.humanoid.Health > 0 and not body.humanoid.Sit then
			table.insert(list, body)
		end
	end
	table.sort(list, function(a, b)
		return (a.player :: Player).UserId < (b.player :: Player).UserId
	end)
	for index, body in list do
		task.delay(0.3 + (index * 0.37) % 0.9, function()
			if bodies[body.character] == body and body.humanoid.Health > 0 then
				add(body, MoveData.RELIEF[(index - 1) % #MoveData.RELIEF + 1], nil, 0, false)
			end
		end)
	end
end

local function watchTest()
	Workspace:GetAttributeChangedSignal("Move"):Connect(function()
		local name = Workspace:GetAttribute("Move")
		if type(name) ~= "string" then
			return
		end
		for _, body in bodies do
			for _, play in body.plays do
				play.isEnding = true
			end
			if MoveData.moves[name] then
				local play = add(body, name, (body.root.CFrame * CFrame.new(0, 0.7, -2.3)).Position, 0, false)
				task.delay(4, function()
					play.isEnding = true
				end)
			end
		end
	end)
end

local started = false
function Moves.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true
	watchPrompts()
	Cinema.onWin = easeUp
	if RunService:IsStudio() then
		watchTest()
	end
	task.spawn(watchConsoles, room, round)
	task.spawn(function()
		hazards = room:WaitForChild("Hazards")
	end)
	local lookAt = 0
	BodyOrder.add(BodyOrder.MOVES, function(dt: number)
		local clock = os.clock()
		if clock >= lookAt then
			lookAt = clock + LOOK_GAP
			look()
		end
		step(dt)
	end)
end

return Moves
