--!strict
-- Everyone's own way of standing, walking, running, jumping and landing, in place
-- of Roblox's. The sums are in shared/GaitPose.luau. This tells them what a body
-- does, and client/Moves.luau writes what comes out, with its own moves on top.
--
--   local walker = Gait.add(character, humanoid, root, motors, seed)
--   local pose = Gait.step(walker, dt)     nil: Roblox's own, as in a seat
--   Gait.footfalls(character)              feet put down so far, nil if not walked here
--   Gait.stand(model, seed)                a figure that only stands (the menu)
--
-- What is left to Roblox: seats, swimming, scenes, the dead, whoever is anchored,
-- and anyone beyond FAR in Moves.luau. At most one short ray for each body, and
-- only while it goes up or down.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local GaitPose = require(ReplicatedStorage.Shared.GaitPose)
local PoleSlide = require(script.Parent.PoleSlide)

local Gait = {}
-- Off, and everyone moves as Roblox has it.
Gait.ENABLED = true

local MEASURE_GAP = 1 -- the space suit has other joints
local UP_OR_DOWN = 4 -- studs a second: slower than this is not a fall
local AT_REST = 0.12 -- seconds of neither: it stands on something, if only an edge
local SLOWEST = 1 / 15

-- The part each joint moves, and its short name.
local JOINTS: { [string]: string } = {
	LowerTorso = "R", UpperTorso = "W", Head = "N",
	RightUpperArm = "RS", RightLowerArm = "RE", RightHand = "RW",
	LeftUpperArm = "LS", LeftLowerArm = "LE", LeftHand = "LW",
	RightUpperLeg = "RH", RightLowerLeg = "RK", RightFoot = "RA",
	LeftUpperLeg = "LH", LeftLowerLeg = "LK", LeftFoot = "LA",
}
local JOINT_COUNT = 15

-- A Motor6D, or an AnimationConstraint on newer characters. Both have
-- Transform, C0 and C1.
export type Motors = { [string]: any }
export type Walker = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	motors: Motors,
	state: GaitPose.State,
	rig: GaitPose.Rig,
	measureIn: number,
	isInAir: boolean,
	restFor: number,
	isOn: boolean,
}

local walkers: { [Model]: Walker } = {}
local figures: { [Model]: Walker } = {}
local isStanding = false

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true

-- Nil if it is still arriving, or not a blocky R15 one.
function Gait.motorsOf(character: Model): Motors?
	local motors: Motors = {}
	local count = 0
	for partName, short in JOINTS do
		local part = character:FindFirstChild(partName)
		if not part then
			return nil
		end
		for _, item in part:GetChildren() do
			local moved: Instance? = nil
			if item:IsA("Motor6D") then
				moved = item.Part1
			elseif item:IsA("AnimationConstraint") then
				moved = item.Attachment1 and item.Attachment1.Parent
			end
			if moved == part then
				motors[short] = item :: any
				count += 1
				break
			end
		end
	end
	return if count == JOINT_COUNT then motors else nil
end

-- Where a joint is on the part it hangs from, and on the part it moves.
local function placesOf(motor: any): (Vector3, Vector3)
	if motor:IsA("AnimationConstraint") then
		return motor.Attachment0.Position, motor.Attachment1.Position
	end
	return motor.C0.Position, motor.C1.Position
end

-- The body's real sizes, so that the feet are on the ground whatever it wears.
local function measure(walker: Walker)
	local m, rig = walker.motors, walker.rig
	local root, hips = placesOf(m.R)
	local hip, thigh = placesOf(m.RH)
	local knee, shin = placesOf(m.RK)
	local ankle, sole = placesOf(m.RA)
	rig.pelvis = root
	rig.hip = hip - hips
	rig.thigh = (knee - thigh).Magnitude
	rig.shin = (ankle - shin).Magnitude
	local foot = walker.character:FindFirstChild("RightFoot")
	if foot and foot:IsA("BasePart") then
		rig.sole = sole.Y + foot.Size.Y / 2
	end
	rig.floor = walker.humanoid.HipHeight + walker.root.Size.Y / 2
	-- Longer than the legs, or none at all: a body that is not set up yet.
	local legs = rig.thigh + rig.shin + rig.sole - rig.pelvis.Y - rig.hip.Y
	if math.abs(rig.floor - legs) > 0.4 then
		rig.floor = legs
	end
end

local function make(character: Model, humanoid: Humanoid, root: BasePart, motors: Motors, seed: number): Walker
	return {
		character = character,
		humanoid = humanoid,
		root = root,
		motors = motors,
		state = GaitPose.new(seed),
		rig = table.clone(GaitPose.RIG),
		measureIn = 0,
		isInAir = false,
		restFor = 0,
		isOn = false,
	}
end

-- A ray looks for the floor, not for people.
local function refilter()
	local list: { Instance } = {}
	for character in walkers do
		table.insert(list, character)
	end
	params.FilterDescendantsInstances = list
end

function Gait.add(character: Model, humanoid: Humanoid, root: BasePart, motors: Motors, seed: number): Walker
	local walker = make(character, humanoid, root, motors, seed)
	walkers[character] = walker
	refilter()
	return walker
end

function Gait.remove(character: Model)
	if walkers[character] then
		walkers[character] = nil
		refilter()
	end
end

-- Others' bodies are only told where they are, so it is seen from how they move.
local function isInAir(walker: Walker, vy: number, dt: number): boolean
	walker.restFor = if math.abs(vy) < 1 then walker.restFor + dt else 0
	if not walker.isInAir and math.abs(vy) < UP_OR_DOWN or walker.restFor > AT_REST then
		return false
	end
	-- Up and down stairs the floor is a little further off.
	local slack = if walker.isInAir then 0.3 else 0.7
	return Workspace:Raycast(walker.root.Position, Vector3.new(0, -walker.rig.floor - slack, 0), params) == nil
end

local function modeOf(walker: Walker, dt: number): GaitPose.Mode?
	local humanoid, root = walker.humanoid, walker.root
	if humanoid.Sit or humanoid.PlatformStand or root.Anchored then
		return nil
	end
	local doing = humanoid:GetState()
	if doing == Enum.HumanoidStateType.Swimming then
		return nil
	elseif doing == Enum.HumanoidStateType.Climbing then
		return "Climb"
	end
	local vy = root.AssemblyLinearVelocity.Y
	walker.isInAir = isInAir(walker, vy, dt)
	if not walker.isInAir then
		return "Ground"
	elseif Config.BiggerBase and vy < -10 and PoleSlide.pull(root.Position, Vector3.zero) then
		return "Climb"
	elseif math.abs(vy) < 24 and walker.character ~= Players.LocalPlayer.Character then
		-- Someone else on a ladder.
		local hit = Workspace:Raycast(root.Position, root.CFrame.LookVector * 2.2, params)
		if hit and hit.Instance:IsA("TrussPart") then
			return "Climb"
		end
	end
	return "Air"
end

-- Something else has the body for now.
function Gait.pause(walker: Walker)
	if walker.isOn then
		walker.isOn = false
		walker.isInAir = false
		GaitPose.reset(walker.state)
	end
end

function Gait.step(walker: Walker, dt: number): GaitPose.Pose?
	local mode = if Gait.ENABLED then modeOf(walker, dt) else nil
	if not mode then
		Gait.pause(walker)
		return nil
	end
	dt = math.min(dt, SLOWEST)
	walker.isOn = true
	walker.measureIn -= dt
	if walker.measureIn <= 0 then
		walker.measureIn = MEASURE_GAP
		measure(walker)
	end
	local at, velocity = walker.root.CFrame, walker.root.AssemblyLinearVelocity
	local ahead, place = at.LookVector, at.Position
	local yaw = math.atan2(-ahead.X, -ahead.Z)
	GaitPose.step(walker.state, walker.rig, dt, place.X, place.Z, yaw, velocity.X, velocity.Z, velocity.Y, mode)
	return walker.state.pose
end

function Gait.footfalls(character: Model): number?
	local walker = walkers[character]
	return if walker and walker.isOn then walker.state.steps else nil
end

-- Whether it is up, how fast it came down and the rest, nil if not walked here. Only to
-- be read (BodySounds.luau).
function Gait.stateOf(character: Model): GaitPose.State?
	local walker = walkers[character]
	return if walker and walker.isOn then walker.state else nil
end

local function standAll(dt: number)
	dt = math.min(dt, SLOWEST)
	for model, figure in figures do
		if not model:IsDescendantOf(Workspace) then
			figures[model] = nil
			continue
		end
		local at = figure.root.CFrame
		local ahead = at.LookVector
		GaitPose.step(figure.state, figure.rig, dt, at.X, at.Z, math.atan2(-ahead.X, -ahead.Z), 0, 0, 0, "Ground")
		for short, motor in figure.motors do
			motor.Transform = figure.state.pose[short]
		end
	end
end

-- False if it has no joints to stand with.
function Gait.stand(model: Model, seed: number): boolean
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	local motors = Gait.motorsOf(model)
	if not Gait.ENABLED or not humanoid or not root or not root:IsA("BasePart") or not motors then
		return false
	end
	local figure = make(model, humanoid, root, motors, seed)
	measure(figure)
	figures[model] = figure
	if not isStanding then
		isStanding = true
		RunService.PreSimulation:Connect(standAll)
	end
	return true
end

return Gait
