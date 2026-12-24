--!strict
-- How the army truck sits on the ground and rolls. The driver's client runs it
-- while driving (client/TruckControls.luau). The server runs it to bring the
-- truck to a stop when the driver is gone (server/Truck.luau).
--
-- Positions are from the root's centre, front -Z. Speeds are studs a second.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)

local TruckRide = {}

TruckRide.RIDE_HEIGHT = 2.4 -- root centre above the ground
TruckRide.TOP_SPEED = 52
TruckRide.REVERSE_SPEED = 14
TruckRide.WHEELBASE = 10.9
TruckRide.TURN_RADIUS = 22 -- at walking pace; wider with speed
TruckRide.LIMIT_MIN = Vector3.new(-235, -15, -75)
TruckRide.LIMIT_MAX = Vector3.new(395, 120, 445)
if Config.WideMap then
	TruckRide.LIMIT_MIN = Vector3.new(MapPlan.LOW.x, MapPlan.LOW.y, MapPlan.LOW.z)
	TruckRide.LIMIT_MAX = Vector3.new(MapPlan.HIGH.x, MapPlan.HIGH.y, MapPlan.HIGH.z)
end

local ACCELERATION = 22 -- from a stand; a quarter of it is left at top speed
local PULL_SECONDS = 0.9 -- for the engine to take up the load
local BRAKING = 70
local COASTING = 9
local HILL = 18
local GRIP = 8
local SIDE_PULL = 40 -- the hardest it corners
local STEER_SPEED = 2.2 -- lock to straight in under half a second
local REAR_AXLE = 5.2 -- behind the root; the truck turns about it

local SPRING, DAMPING = 140, 16
local LEVEL_RATE = 9
local TURN_EASE = 14
local MOST_LEAN = 0.035

local STEP_UP = 1.7 -- just over the chassis' clearance, so taller things block it
local REACH = 0.9 -- how far a wheel drops before it hangs
local WHEEL_X, FRONT_Z, REAR_Z = 3.2, -5.7, 5.9

export type Ground = {
	up: Vector3,
	height: number, -- how far above its proper height, along Y
	touching: boolean, -- any wheel
	supported: boolean, -- wheels at both ends, or ground under the middle
}

export type Motion = {
	power: number,
	steer: number,
	pitch: number,
	roll: number,
	clock: number,
}

export type Input = {
	go: boolean,
	back: boolean,
	stop: boolean, -- brakes only, for a truck with no driver
	steer: number, -- right is positive
}

function TruckRide.newMotion(): Motion
	return { power = 0, steer = 0, pitch = 0, roll = 0, clock = 0 }
end

-- Rays that miss the truck and everyone on foot.
function TruckRide.rayParams(truck: Instance): RaycastParams
	local ignore: { Instance } = { truck }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

function TruckRide.ground(root: BasePart, params: RaycastParams): Ground
	local cframe = root.CFrame
	local total = 0

	-- Ground under one point of the truck, or as low as a wheel can hang.
	local function look(x: number, z: number): (Vector3, boolean)
		local foot = cframe * Vector3.new(x, -TruckRide.RIDE_HEIGHT, z)
		local hit = Workspace:Raycast(
			foot + Vector3.new(0, STEP_UP, 0),
			Vector3.new(0, -STEP_UP - REACH, 0),
			params
		)
		local y = if hit then hit.Position.Y else foot.Y - REACH
		total += foot.Y - y
		return Vector3.new(foot.X, y, foot.Z), hit ~= nil
	end

	local frontLeft, a = look(-WHEEL_X, FRONT_Z)
	local frontRight, b = look(WHEEL_X, FRONT_Z)
	local rearLeft, c = look(-WHEEL_X, REAR_Z)
	local rearRight, d = look(WHEEL_X, REAR_Z)
	local height = total / 4
	local _, middle = look(0, 0)

	local up = Vector3.yAxis
	local normal = (rearLeft - frontRight):Cross(rearRight - frontLeft)
	if cframe.UpVector.Y > 0.5 and normal.Magnitude > 1 then
		up = normal.Unit
		if up.Y < 0 then
			up = -up
		end
	end
	return {
		up = up,
		height = height,
		touching = a or b or c or d,
		supported = middle or ((a or b) and (c or d)),
	}
end

local function approach(value: number, goal: number, step: number): number
	if value < goal then
		return math.min(value + step, goal)
	end
	return math.max(value - step, goal)
end

-- The turn that brings `from` round to `to`.
local function align(cframe: CFrame, to: Vector3): Vector3
	local from = cframe.UpVector
	local around = from:Cross(to)
	local angle = math.acos(math.clamp(from:Dot(to), -1, 1))
	if around.Magnitude < 0.0001 then
		-- Exactly upside down: roll over.
		return if angle > 1 then cframe.LookVector * math.pi else Vector3.zero
	end
	return around.Unit * angle
end

-- One frame of driving. Sets the root's velocities. Gives back true while the
-- brakes are on.
function TruckRide.step(root: BasePart, params: RaycastParams, motion: Motion, input: Input, frame: number): boolean
	local dt = math.clamp(frame, 1 / 1000, 1 / 20)
	local cframe = root.CFrame
	local position = root.Position
	local velocity = root.AssemblyLinearVelocity
	local ease = 1 - math.exp(-TURN_EASE * dt)
	motion.clock += dt

	-- On its side or its roof: up a little, and over.
	if cframe.UpVector.Y < 0.5 then
		local low = Workspace:Raycast(position, Vector3.new(0, -6, 0), params) ~= nil
		local slow = math.exp(-2 * dt)
		local y = if low then math.max(velocity.Y, 8) + Workspace.Gravity * dt else velocity.Y
		root.AssemblyLinearVelocity = Vector3.new(velocity.X * slow, y, velocity.Z * slow)
		root.AssemblyAngularVelocity = root.AssemblyAngularVelocity:Lerp(align(cframe, Vector3.yAxis) * 3, ease)
		motion.power = 0
		return false
	end

	local ground = TruckRide.ground(root, params)
	motion.steer = approach(motion.steer, input.steer, STEER_SPEED * dt)
	if not ground.touching then
		-- Falling. It only drops: no push and no steering.
		motion.power = 0
		root.AssemblyAngularVelocity =
			root.AssemblyAngularVelocity:Lerp(align(cframe, Vector3.yAxis) * 1.5, 1 - math.exp(-2 * dt))
		return false
	end

	local heading = (cframe.LookVector * Vector3.new(1, 0, 1)).Unit
	local side = heading:Cross(Vector3.yAxis)
	local before = velocity:Dot(heading)
	local forward = before
	local braking = false

	local going = input.go and not input.stop
	local backing = input.back and not input.go and not input.stop
	motion.power = approach(motion.power, if going or backing then 1 else 0, dt / PULL_SECONDS)
	forward += ground.up:Dot(heading) / ground.up.Y * HILL * dt
	if input.stop or (going and forward < -1) or (backing and forward > 1) then
		braking = true
		forward = approach(forward, 0, BRAKING * dt)
	elseif going then
		local share = math.clamp(forward / TruckRide.TOP_SPEED, 0, 1)
		forward = approach(forward, TruckRide.TOP_SPEED, ACCELERATION * (1 - 0.75 * share) * motion.power * dt)
	elseif backing then
		forward = approach(forward, -TruckRide.REVERSE_SPEED, ACCELERATION * 0.5 * motion.power * dt)
	else
		forward = approach(forward, 0, COASTING * dt)
	end

	local quick = math.abs(forward)
	local rate = -motion.steer * math.sign(forward) * math.min(quick / TruckRide.TURN_RADIUS, SIDE_PULL / math.max(quick, 1))
	-- The back wheels hold the road, so the middle swings out a little.
	local swing = -rate * REAR_AXLE
	local slide = swing + (velocity:Dot(side) - swing) * math.exp(-GRIP * dt)
	local flat = heading * forward + side * slide

	-- Stop at the edges of the site.
	local x, z = flat.X, flat.Z
	local low, high = TruckRide.LIMIT_MIN, TruckRide.LIMIT_MAX
	if (position.X < low.X + 12 and x < 0) or (position.X > high.X - 12 and x > 0) then
		x = 0
	end
	if (position.Z < low.Z + 12 and z < 0) or (position.Z > high.Z - 12 and z > 0) then
		z = 0
	end

	local y = velocity.Y
	if ground.supported then
		-- Follow the slope, with springs on top.
		local climb = -(ground.up.X * x + ground.up.Z * z) / ground.up.Y
		local bounce = y - climb
		bounce += (-ground.height * SPRING - bounce * DAMPING) * dt
		-- The engine takes gravity off during this step, so add it back first.
		y = climb + bounce + Workspace.Gravity * dt
	end
	root.AssemblyLinearVelocity = Vector3.new(x, y, z)

	-- Nose up as it pulls, down as it brakes, leaning out of turns, and never
	-- quite still on a rough road.
	local push = (forward - before) / dt
	local shake = math.min(quick / 30, 1)
	local settle = 1 - math.exp(-5 * dt)
	motion.pitch += (math.clamp(push * 0.0009, -MOST_LEAN, MOST_LEAN) - motion.pitch) * settle
	motion.roll += (math.clamp(forward * rate * 0.0009, -MOST_LEAN, MOST_LEAN) - motion.roll) * settle
	local pitch = motion.pitch + math.sin(motion.clock * 5.3 + 1) * 0.003 * shake
	local roll = motion.roll + math.sin(motion.clock * 7) * 0.004 * shake
	local goal = (ground.up - heading * pitch + side * roll).Unit

	if ground.supported then
		local turn = align(cframe, goal) * LEVEL_RATE + Vector3.new(0, rate, 0)
		root.AssemblyAngularVelocity = root.AssemblyAngularVelocity:Lerp(turn, ease)
	end
	return braking
end

return TruckRide
