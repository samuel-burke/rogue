--!strict
-- How a body stands, walks, runs, jumps, falls and lands: the game's own, in
-- place of Roblox's. Only sums, no `game`: client/Gait.luau feeds it what a body
-- does and client/Moves.luau writes the result to the joints, under its own moves.
--
--   local state = GaitPose.new(seed)       one for each body, kept
--   GaitPose.step(state, rig, dt, x, z, yaw, vx, vz, vy, mode)
--   state.pose                             the 15 joints, named as in MoveData
--   state.steps                            feet put down so far, for the sound
--
-- The feet come first. Each is given a place on the ground and the leg is bent to
-- reach it, so a foot that carries weight stays where it was put. Walking, a foot
-- on the ground goes back under the body exactly as fast as the body goes forward.
-- Standing, the feet are kept in the world, and only step when the body has turned
-- or moved away from them.
--
-- Everything is in the body's own space, as Roblox has it: -Z ahead, +X to the
-- right, and turned to the left is +. Angles are in degrees until the end.

export type Rig = {
	pelvis: Vector3, -- the root joint, from the middle of the root part
	hip: Vector3, -- the right hip, from the root joint
	thigh: number,
	shin: number,
	sole: number, -- from the ankle down
	toe: number, -- from the ankle to the tip of the boot
	heel: number,
	floor: number, -- from the middle of the root part down to the ground
}
export type Mode = "Ground" | "Air" | "Climb"
export type Pose = { [string]: CFrame }
type Shape = { [string]: number }
type Foot = {
	-- Where it is, in the world.
	x: number,
	z: number,
	yaw: number,
	lift: number,
	pitch: number,
	-- Where a step began. No step while `t` is 1.
	fromX: number,
	fromZ: number,
	fromYaw: number,
	fromLift: number,
	fromPitch: number,
	t: number,
	seconds: number,
	far: number,
}
export type State = {
	seed: number,
	time: number,
	isNew: boolean,
	isMoving: boolean,
	isBack: boolean,
	speed: number,
	phase: number, -- 0 the right foot lands, 0.5 the left
	legs: number, -- how much of the walk the feet have
	body: number, -- and the rest of the body, which takes longer
	wayX: number, -- where it goes, in its own space
	wayZ: number,
	hipYaw: number,
	push: number, -- speeding up or slowing down, lagging behind
	bank: number,
	lastYaw: number,
	isUp: boolean,
	air: number,
	airTime: number,
	airSpeed: number, -- up or down, as last seen in the air
	fall: number, -- the fastest it came down
	climb: number,
	climbPhase: number,
	landed: number, -- seconds since
	depth: number, -- of the knees' bend after a fall
	weight: number, -- on the left leg -1, on the right 1
	right: Foot,
	left: Foot,
	shape: Shape,
	pose: Pose,
	steps: number,
}

local GaitPose = {}

-- Roblox's own R15 block figure in the crew's boots (assets/boxy2/parts.json).
GaitPose.RIG = {
	pelvis = Vector3.new(0, -1, 0),
	hip = Vector3.new(0.5, 0, 0),
	thigh = 0.822,
	shin = 0.926,
	sole = 0.252,
	toe = 0.62,
	heel = 0.46,
	floor = 3,
} :: Rig

local TAU = math.pi * 2
local SET_OFF, STOP = 1, 0.6 -- studs a second
local FASTEST = 40
local HOME_X = 0.6 -- a standing foot from the middle
local STEP_AWAY, STEP_TURN = 0.3, 26 -- how far off, or turned, before a foot moves
local STEP_SECONDS = 0.3
local LOST = 2.5 -- it was put somewhere else
local TWIST = 50 -- the hips turn this far toward where it goes
local LAND_FROM, LAND_TO = 14, 95 -- falling speeds: nothing, and as deep as it goes
local DEEPEST = 0.85
local DIP = 0.07 -- seconds to the bottom of a landing

-- What a shape is made of. P the hips, C the chest, H the head (each turned as the
-- body sees it), the arms from the chest, and the feet on the ground.
local PARTS = {
	"PX", "PY", "PZ", "PPitch", "PYaw", "PRoll",
	"CPitch", "CYaw", "CRoll", "HPitch", "HYaw", "HRoll",
	"RSX", "RSY", "RSZ", "RE", "RW", "LSX", "LSY", "LSZ", "LE", "LW",
	"RX", "RZ", "RLift", "RPitch", "RYaw", "LX", "LZ", "LLift", "LPitch", "LYaw",
}

local function newShape(): Shape
	local shape: Shape = {}
	for _, name in PARTS do
		shape[name] = 0
	end
	return shape
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function ramp(x: number, from: number, to: number): number
	return smooth((x - from) / (to - from))
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function toward(value: number, goal: number, most: number): number
	return value + math.clamp(goal - value, -most, most)
end

-- The same angle, between -180 and 180.
local function wrap(angle: number): number
	return (angle + 180) % 360 - 180
end

local function mix(into: Shape, other: Shape, share: number)
	if share <= 0 then
		return
	end
	for _, name in PARTS do
		into[name] += (other[name] - into[name]) * share
	end
end

-- THE STEP ------------------------------------------------------------------------

-- How far one foot lands in front of the other. A leg is two studs long, so at the
-- game's speeds a body is in the air for part of each step, as a runner is.
function GaitPose.stepLength(speed: number): number
	speed = math.min(speed, FASTEST)
	return 0.9 + 0.28 * speed - 0.003 * speed * speed
end

-- How far the body travels over a foot that is down, and which part of the cycle
-- that is. `share` makes the steps shorter: backwards and sideways.
local LONGEST = 2.5
function GaitPose.stance(speed: number, share: number): (number, number, number)
	local length = GaitPose.stepLength(speed) * share
	local want = 1.24 * length
	local travel = want / (1 + (want / (LONGEST * share)) ^ 4) ^ 0.25
	return length, travel, travel / (2 * length)
end

-- Early in the swing the foot is highest.
local function bump(t: number): number
	return if t <= 0 or t >= 1 then 0 else 3.45 * t ^ 1.2 * (1 - t) ^ 2
end

-- One foot at `u` of its cycle: how far ahead, how high, and how it is tipped.
local function footAt(u: number, length: number, travel: number, duty: number, quick: number, run: number): (number, number, number)
	local front = travel * lerp(0.47, 0.38, quick)
	local back = travel - front
	local strike = lerp(17, 7, run) * ramp(length, 0.9, 2.2)
	local off = lerp(lerp(38, 47, quick), 54, run) * ramp(length, 0.9, 2.6)
	if u < duty then
		-- Heel, flat, toe.
		local r = u / duty
		local down = 1 - smooth(r / 0.25)
		local up = math.clamp((r - 0.42) / 0.58, 0, 1) ^ 1.6
		return front - travel * r, 0, strike * down - off * up
	end
	local t = (u - duty) / (1 - duty)
	local pace = -2 * length * (1 - duty)
	local t2, t3 = t * t, t * t * t
	-- It leaves going back with the ground, and is on its way back again as it lands.
	local ahead = (2 * t3 - 3 * t2 + 1) * -back
		+ (t3 - 2 * t2 + t) * pace * lerp(0.35, 0.6, quick)
		+ (3 * t2 - 2 * t3) * front
		+ (t3 - t2) * pace * lerp(0.3, 0.1, run)
	local lift = lerp(0.2, 0.34, quick) + 0.5 * run
	local tip = -off * (1 - smooth(t / 0.8)) + strike * smooth((t - 0.45) / 0.55) - lerp(8, 46, run) * bump(t)
	return ahead, lift * ramp(length, 0.9, 2) * bump(t), tip
end

-- STANDING --------------------------------------------------------------------------

local function newFoot(): Foot
	return { x = 0, z = 0, yaw = 0, lift = 0, pitch = 0, fromX = 0, fromZ = 0, fromYaw = 0, fromLift = 0, fromPitch = 0, t = 1, seconds = STEP_SECONDS, far = 0 }
end

function GaitPose.new(seed: number): State
	local pose: Pose = {}
	for _, name in { "R", "W", "N", "RS", "RE", "RW", "LS", "LE", "LW", "RH", "RK", "RA", "LH", "LK", "LA" } do
		pose[name] = CFrame.identity
	end
	return {
		-- Close seeds, like the numbers of two players, must not look alike.
		seed = (seed * 0.61803) % 1,
		time = ((seed * 0.61803) % 1) * 60,
		isNew = true,
		isMoving = false,
		isBack = false,
		speed = 0,
		phase = 0,
		legs = 0,
		body = 0,
		wayX = 0,
		wayZ = -1,
		hipYaw = 0,
		push = 0,
		bank = 0,
		lastYaw = 0,
		isUp = false,
		air = 0,
		airTime = 0,
		airSpeed = 0,
		fall = 0,
		climb = 0,
		climbPhase = 0,
		landed = 10,
		depth = 0,
		weight = 1,
		right = newFoot(),
		left = newFoot(),
		shape = newShape(),
		pose = pose,
		steps = 0,
	}
end

-- Where a foot wants to be, in the body's own space: a little apart, turned out,
-- one ahead of the other. Which one, and how much, is the person's own.
local function homeOf(state: State, side: number): (number, number, number)
	local lead = if state.seed > 0.5 then 1 else -1
	local ahead = if side == lead then 0.1 + state.seed * 0.12 else -0.14
	return side * HOME_X, -ahead, -side * (8 + ((state.seed * 7) % 1) * 9 + (if side == lead then 0 else 7))
end

local function toWorld(x: number, z: number, atX: number, atZ: number, cos: number, sin: number): (number, number)
	return atX + x * cos + z * sin, atZ - x * sin + z * cos
end

local function toBody(x: number, z: number, atX: number, atZ: number, cos: number, sin: number): (number, number)
	local dx, dz = x - atX, z - atZ
	return dx * cos - dz * sin, dx * sin + dz * cos
end

local function beginStep(foot: Foot, far: number)
	foot.fromX, foot.fromZ, foot.fromYaw = foot.x, foot.z, foot.yaw
	foot.fromLift, foot.fromPitch = foot.lift, foot.pitch
	foot.t = 0
	foot.far = far
	-- One that is nearly there takes less time.
	foot.seconds = STEP_SECONDS * lerp(0.7, 1, math.min(1, far))
end

local function standFeet(state: State, dt: number, x: number, z: number, yaw: number)
	local cos, sin = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
	local worst, worstBy = nil :: Foot?, 1
	local isStepping = false
	for _, side in { 1, -1 } do
		local foot = if side == 1 then state.right else state.left
		local homeX, homeZ, homeYaw = homeOf(state, side)
		local wantX, wantZ = toWorld(homeX, homeZ, x, z, cos, sin)
		local wantYaw = yaw + homeYaw
		local far = math.sqrt((wantX - foot.x) ^ 2 + (wantZ - foot.z) ^ 2)
		if state.isNew or far > LOST then
			foot.x, foot.z, foot.yaw, foot.lift, foot.pitch, foot.t = wantX, wantZ, wantYaw, 0, 0, 1
			continue
		end
		if foot.t < 1 then
			isStepping = true
			foot.t = math.min(1, foot.t + dt / foot.seconds)
			local share = smooth(foot.t)
			foot.x, foot.z = lerp(foot.fromX, wantX, share), lerp(foot.fromZ, wantZ, share)
			foot.yaw = foot.fromYaw + wrap(wantYaw - foot.fromYaw) * share
			local high = 0.08 + 0.2 * math.min(1, foot.far)
			foot.lift = foot.fromLift * (1 - share) + high * math.sin(math.pi * foot.t) ^ 1.5
			foot.pitch = foot.fromPitch * (1 - share) - 12 * math.sin(math.pi * math.min(1, foot.t * 1.3))
			if foot.t >= 1 then
				foot.lift, foot.pitch = 0, 0
			end
		else
			-- Never so far off that the leg could not reach.
			if far > 1.1 then
				local pull = 1 - 1.1 / far
				foot.x += (wantX - foot.x) * pull
				foot.z += (wantZ - foot.z) * pull
			end
			local turned = wrap(wantYaw - foot.yaw)
			if math.abs(turned) > 65 then
				foot.yaw = wantYaw - math.clamp(turned, -65, 65)
			end
			local by = math.max(far / STEP_AWAY, math.abs(turned) / STEP_TURN)
			if foot.lift > 0.02 or math.abs(foot.pitch) > 6 then
				by += 10 -- it is in the air already
			end
			if by > worstBy then
				worst, worstBy = foot, by
			end
		end
	end
	if worst and not isStepping then
		local side = if worst == state.right then 1 else -1
		local homeX, homeZ = homeOf(state, side)
		local wantX, wantZ = toWorld(homeX, homeZ, x, z, cos, sin)
		beginStep(worst, math.sqrt((wantX - worst.x) ^ 2 + (wantZ - worst.z) ^ 2))
	end
	state.isNew = false
end

-- Scratch, so that nothing new is made for each frame.
local walk, flight, hold = newShape(), newShape(), newShape()

local function drawStand(state: State, s: Shape, dt: number, x: number, z: number, yaw: number)
	local time, seed = state.time, state.seed
	local cos, sin = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
	local right, left = state.right, state.left
	s.RX, s.RZ = toBody(right.x, right.z, x, z, cos, sin)
	s.LX, s.LZ = toBody(left.x, left.z, x, z, cos, sin)
	s.RYaw, s.LYaw = wrap(right.yaw - yaw), wrap(left.yaw - yaw)
	s.RLift, s.RPitch, s.LLift, s.LPitch = right.lift, right.pitch, left.lift, left.pitch

	-- On one leg, and now and then over to the other. A foot that steps has none.
	local goal = math.clamp(math.sin(time * lerp(0.3, 0.42, seed) + seed * TAU) * 3, -1, 1)
	if right.t < 1 then
		goal = -1
	elseif left.t < 1 then
		goal = 1
	end
	state.weight += (goal - state.weight) * (1 - math.exp(-(if right.t < 1 or left.t < 1 then 12 else 2.2) * dt))
	local w = state.weight
	local breath = math.sin(time * TAU / lerp(3.6, 4.4, seed))
	local drift = math.sin(time * 0.53 + seed * 9) * 0.6 + math.sin(time * 0.29 + seed * 4) * 0.4

	local feetX, feetZ = (s.RX + s.LX) / 2, (s.RZ + s.LZ) / 2
	s.PX = feetX * 0.8 + w * 0.13 + drift * 0.012
	s.PZ = feetZ * 0.8 + 0.02
	s.PY = -0.035 - 0.12 * math.min(1, math.max(math.abs(s.RX - HOME_X), math.abs(s.LX + HOME_X), math.abs(s.RZ - s.LZ) - 0.4))
	s.PPitch = -1
	s.PYaw = (s.RYaw + s.LYaw) * 0.25 - w * 3
	s.PRoll = w * 2.6
	s.CPitch = -1.5 + breath * 0.7
	s.CYaw = w * 2.5 + drift * 1.5
	s.CRoll = -w * 1.4
	-- The eyes go round the room, the head a little with them.
	local look = math.clamp(math.sin(time * 0.37 + seed * 20) * 2.4, -1, 1) * lerp(3, 9, (seed * 3) % 1)
	s.HPitch = -2 + breath * 0.3 + math.sin(time * 0.21 + seed * 3) * 1.5
	s.HYaw = look + drift
	s.HRoll = -w * 0.8
	-- Arms hang, one more bent than the other, hands turned in a little.
	local more = if seed > 0.4 then 1 else 0
	s.RSX, s.LSX = 3 + more * 4 + breath * 0.6 - w, 7 - more * 4 + breath * 0.6 + w
	s.RSZ, s.LSZ = 3.5 + breath * 0.5 + w * 1.2, -3.5 - breath * 0.5 + w * 1.2
	s.RSY, s.LSY = 8, -8
	s.RE, s.LE = 11 + more * 9 + drift, 20 - more * 8 - drift
	s.RW, s.LW = 5, 4
end

-- MOVING ------------------------------------------------------------------------------

local function drawMove(state: State, s: Shape)
	local speed, seed = state.speed, state.seed
	local quick = ramp(speed, 4, 13)
	local run = ramp(speed, 12, 23)
	local ahead = -state.wayZ -- 1 straight on, -1 backwards
	local share = lerp(0.74, 1, math.clamp(ahead, 0, 1))
	local length, travel, duty = GaitPose.stance(speed, share)
	local phase = state.phase

	-- The hips face where it goes, or straight away from it.
	local face = math.rad(state.hipYaw)
	local cos, sin = math.cos(face), math.sin(face)
	-- How far a foot points the way it goes.
	local along = state.wayX * -sin + state.wayZ * -cos
	local track = lerp(0.53, 0.5, run) + 0.08 * (1 - math.abs(along))
	for _, side in { 1, -1 } do
		local u = if side == 1 then phase else (phase + 0.5) % 1
		local far, lift, tip = footAt(u, length, travel, duty, quick, run)
		tip = if along >= 0 then tip * along else math.min(tip * along * 0.5, 14)
		local x = side * track * cos + state.wayX * far
		local z = side * track * -sin + state.wayZ * far
		local toeOut = -side * lerp(7, 3, run)
		if side == 1 then
			s.RX, s.RZ, s.RLift, s.RPitch, s.RYaw = x, z, lift, tip, state.hipYaw + toeOut
		else
			s.LX, s.LZ, s.LLift, s.LPitch, s.LYaw = x, z, lift, tip, state.hipYaw + toeOut
		end
	end

	-- `swing` is 1 with the right leg ahead, `over` with the weight on it.
	local swing = math.cos(TAU * (phase - 0.02)) * (if ahead < -0.3 then -1 else 1)
	local over = math.cos(TAU * (phase - duty / 2))
	local twice = math.cos(2 * TAU * (phase - duty / 2))
	local size = ramp(speed, 0.5, 6) -- of everything that sways
	local lean = -lerp(lerp(1.5, 5, quick), 13, run) * ahead - (seed - 0.5) * 2

	s.PX = over * 0.06 * size * (1 - run * 0.6)
	s.PY = -lerp(lerp(0.05, 0.16, ramp(speed, 1, 12)), 0.23, run) + twice * lerp(lerp(0.03, 0, quick), -0.045, run) * size
	s.PZ = 0.03
	s.PPitch = lean * 0.45
	s.PYaw = state.hipYaw + swing * lerp(5, 9, quick) * size
	s.PRoll = over * lerp(3, 2.2, run) * size
	s.CPitch = lean
	s.CYaw = state.hipYaw * 0.12 - swing * lerp(4, 8, quick) * size
	s.CRoll = -over * 1.6 * size
	s.HPitch = lean * 0.4 - 1
	s.HYaw = -swing * 1.2 * size
	s.HRoll = 0

	-- Elbows shut as it gets quicker, the hands stay low and close.
	local arm = lerp(lerp(9, 23, quick), 34, run) * size * lerp(0.9, 1.1, seed) * lerp(0.6, 1, math.abs(ahead))
	local elbow = lerp(lerp(14, 27, quick), 82, run)
	local beat = math.cos(TAU * (phase - 0.05)) * (if ahead < -0.3 then -1 else 1)
	local base = lerp(4, 3, quick) - run * 6 - lean * 0.6
	s.RSX, s.LSX = base - beat * arm, base + beat * arm
	s.RSZ, s.LSZ = lerp(3.5, 7, run), -lerp(3.5, 7, run)
	s.RSY, s.LSY = lerp(8, 16, run), -lerp(8, 16, run)
	s.RE, s.LE = elbow - beat * lerp(5, 13, quick), elbow + beat * lerp(5, 13, quick)
	s.RW, s.LW = 4, 4
end

-- IN THE AIR, AND ON A LADDER ------------------------------------------------------------

local function drawAir(state: State, s: Shape)
	local vy = state.airSpeed
	-- Off the ground: the legs reach down after it. Then one knee comes up a little, and
	-- goes down for the ground again. In a long fall the legs go apart as well.
	local tuck = ramp(state.airTime, 0.03, 0.2) * (1 - 0.7 * ramp(-vy, 6, 36))
	local long = ramp(-vy, 45, 90)
	local lead = if state.phase < 0.25 or state.phase >= 0.75 then 1 else -1
	local wave = math.sin(state.time * 9) * long
	for _, side in { 1, -1 } do
		local isLead = side == lead
		local x = side * lerp(0.52, 0.66, long)
		local z = if isLead then -lerp(0.2, 0.55, tuck) else lerp(0.3, 0.42, tuck)
		local lift = if isLead then lerp(0.06, 0.36, tuck) else lerp(0, 0.1, tuck)
		local tip = if isLead then lerp(-20, -8, tuck) else lerp(-44, -34, tuck)
		tip = lerp(tip, -12, long)
		if side == 1 then
			s.RX, s.RZ, s.RLift, s.RPitch, s.RYaw = x, z, lift, tip, -6
		else
			s.LX, s.LZ, s.LLift, s.LPitch, s.LYaw = x, z, lift, tip, 6
		end
	end
	s.PX, s.PY, s.PZ = 0, 0.02, 0
	s.PPitch, s.PYaw, s.PRoll = -4, lead * 4, 0
	s.CPitch, s.CYaw, s.CRoll = -7 - 6 * long, -lead * 4, wave * 1.5
	s.HPitch, s.HYaw, s.HRoll = -5 - 12 * long, 0, 0
	-- The arms come up and out for balance, not over the head.
	local out = lerp(12, 24, tuck) + 26 * long
	s.RSX, s.LSX = 14 - lead * 14 + 20 * long + wave * 6, 14 + lead * 14 + 20 * long - wave * 6
	s.RSY, s.LSY = 0, 0
	s.RSZ, s.LSZ = out, -out
	s.RE, s.LE = 44, 48
	s.RW, s.LW = 0, 0
end

-- Hand over hand. On the pole, which is much faster, both hands hold on.
local function drawClimb(state: State, s: Shape, vy: number)
	local swing = math.sin(TAU * state.climbPhase) * (1 - ramp(-vy, 14, 20))
	s.PX, s.PY, s.PZ = -swing * 0.05, -0.02, 0.06
	s.PPitch, s.PYaw, s.PRoll = -3, 0, swing * 3
	s.CPitch, s.CYaw, s.CRoll = -7, -swing * 4, -swing * 3
	s.HPitch, s.HYaw, s.HRoll = 12, 0, 0
	s.RSX, s.LSX = 122 + swing * 30, 122 - swing * 30
	s.RSY, s.LSY = 0, 0
	s.RSZ, s.LSZ = -10, 10
	s.RE, s.LE = 62 - swing * 34, 62 + swing * 34
	s.RW, s.LW = 0, 0
	-- The left foot goes up with the right hand.
	s.RX, s.RZ, s.RLift, s.RPitch, s.RYaw = 0.5, -0.5, 0.62 - swing * 0.38, -6, -4
	s.LX, s.LZ, s.LLift, s.LPitch, s.LYaw = -0.5, -0.5, 0.62 + swing * 0.38, -6, 4
end

-- FROM A SHAPE TO THE JOINTS ----------------------------------------------------------------

local function turned(pitch: number, yaw: number, roll: number): CFrame
	return CFrame.fromEulerAnglesYXZ(math.rad(pitch), math.rad(yaw), math.rad(roll))
end

-- Bends one leg so that its foot is where it was put. The knee goes ahead, between
-- where the hips and the foot point.
local function leg(rig: Rig, hips: CFrame, side: number, x: number, z: number, lift: number, pitch: number, yaw: number, knee: number): (CFrame, CFrame, CFrame)
	local hip = rig.pelvis + hips * Vector3.new(rig.hip.X * side, rig.hip.Y, rig.hip.Z)
	local foot = turned(pitch, yaw, 0)
	-- It tips over the toe or over the heel, whichever is on the ground.
	local from = if pitch < 0 then -rig.toe else rig.heel
	local ankle = Vector3.new(x, lift - rig.floor, z)
		+ turned(0, yaw, 0) * Vector3.new(0, 0, from)
		+ foot * Vector3.new(0, rig.sole, -from)
	local way = ankle - hip
	local a, b = rig.thigh, rig.shin
	local far = math.clamp(way.Magnitude, math.abs(a - b) + 0.35, (a + b) * 0.9985)
	local up = -way.Unit
	local pole = turned(0, knee, 0) * Vector3.new(0, 0, -1)
	local across = pole:Cross(up)
	across = if across.Magnitude > 1e-3 then across.Unit else hips.RightVector
	local straight = CFrame.fromMatrix(Vector3.zero, across, up, across:Cross(up))
	local open = math.acos(math.clamp((a * a + far * far - b * b) / (2 * a * far), -1, 1))
	local shut = math.pi - math.acos(math.clamp((a * a + b * b - far * far) / (2 * a * b), -1, 1))
	local thigh = straight * CFrame.Angles(open, 0, 0)
	local bend = CFrame.Angles(-shut, 0, 0)
	return hips.Rotation:Inverse() * thigh, bend, (thigh * bend):Inverse() * foot
end

function GaitPose.solve(rig: Rig, s: Shape, pose: Pose)
	local hips = CFrame.new(s.PX, s.PY, s.PZ) * turned(s.PPitch, s.PYaw, s.PRoll)
	local chest = turned(s.CPitch, s.CYaw, s.CRoll)
	pose.R = hips
	pose.W = hips.Rotation:Inverse() * chest
	pose.N = chest:Inverse() * turned(s.HPitch, s.HYaw, s.HRoll)
	pose.RS = CFrame.fromEulerAnglesXYZ(math.rad(s.RSX), math.rad(s.RSY), math.rad(s.RSZ))
	pose.LS = CFrame.fromEulerAnglesXYZ(math.rad(s.LSX), math.rad(s.LSY), math.rad(s.LSZ))
	pose.RE = CFrame.Angles(math.rad(s.RE), 0, 0)
	pose.LE = CFrame.Angles(math.rad(s.LE), 0, 0)
	pose.RW = CFrame.Angles(math.rad(s.RW), 0, 0)
	pose.LW = CFrame.Angles(math.rad(s.LW), 0, 0)
	pose.RH, pose.RK, pose.RA = leg(rig, hips, 1, s.RX, s.RZ, s.RLift, s.RPitch, s.RYaw, (s.PYaw + s.RYaw) / 2 - 2)
	pose.LH, pose.LK, pose.LA = leg(rig, hips, -1, s.LX, s.LZ, s.LLift, s.LPitch, s.LYaw, (s.PYaw + s.LYaw) / 2 + 2)
end

-- ONE FRAME ------------------------------------------------------------------------------------

-- The feet as they are now become the ones to stand on.
local function plant(state: State, x: number, z: number, yaw: number)
	local s = state.shape
	local cos, sin = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
	local right, left = state.right, state.left
	right.x, right.z = toWorld(s.RX, s.RZ, x, z, cos, sin)
	left.x, left.z = toWorld(s.LX, s.LZ, x, z, cos, sin)
	right.yaw, right.lift, right.pitch, right.t = yaw + s.RYaw, s.RLift, s.RPitch, 1
	left.yaw, left.lift, left.pitch, left.t = yaw + s.LYaw, s.LLift, s.LPitch, 1
end

function GaitPose.step(state: State, rig: Rig, dt: number, x: number, z: number, yaw: number, vx: number, vz: number, vy: number, mode: Mode)
	yaw = math.deg(yaw)
	state.time += dt
	local s = state.shape
	local quick = math.sqrt(vx * vx + vz * vz)
	local cos, sin = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
	local isUp = mode == "Air"
	local isClimbing = mode == "Climb"

	-- Leaning into it, and into a turn.
	local before = state.speed
	state.speed += (math.min(quick, FASTEST) - before) * (1 - math.exp(-14 * dt))
	local faster = if dt > 0 then (state.speed - before) / dt else 0
	local spin = if dt > 0 and not state.isNew then wrap(yaw - state.lastYaw) / dt else 0
	state.lastYaw = yaw
	state.push += (math.clamp(faster * 0.16, -11, 9) - state.push) * (1 - math.exp(-9 * dt))
	state.bank += (math.clamp(spin * state.speed * 0.0016, -8, 8) - state.bank) * (1 - math.exp(-7 * dt))

	if isUp then
		if not state.isUp then
			state.isUp = true
			state.airTime, state.fall = 0, 0
		end
		state.airTime += dt
		state.airSpeed = vy
		state.fall = math.max(state.fall, -vy)
	elseif state.isUp then
		-- Down again.
		state.isUp = false
		if not isClimbing then
			state.landed = 0
			state.depth = DEEPEST * math.clamp((state.fall - LAND_FROM) / (LAND_TO - LAND_FROM), 0, 1) ^ 0.75
			state.steps += 1
			if quick > SET_OFF then
				-- The foot that was ahead takes the weight, already under the body.
				local _, _, duty = GaitPose.stance(state.speed, 1)
				state.phase = (if state.phase < 0.25 or state.phase >= 0.75 then 0 else 0.5) + duty * 0.3
				state.isMoving = true
				state.legs = 1
			else
				s.RLift, s.LLift, s.RPitch, s.LPitch = 0, 0, 0, 0
				plant(state, x, z, yaw)
				state.isMoving = false
				state.legs = 0
			end
		end
	end
	state.landed += dt

	-- WHICH WAY
	if quick > SET_OFF then
		local toX, toZ = (vx * cos - vz * sin) / quick, (vx * sin + vz * cos) / quick
		if not state.isMoving and state.legs == 0 then
			state.wayX, state.wayZ = toX, toZ
			state.isBack = toZ > 0.2
		end
		local share = 1 - math.exp(-16 * dt)
		local wayX, wayZ = state.wayX + (toX - state.wayX) * share, state.wayZ + (toZ - state.wayZ) * share
		local size = math.sqrt(wayX * wayX + wayZ * wayZ)
		if size > 0.05 then
			state.wayX, state.wayZ = wayX / size, wayZ / size
		else
			state.wayX, state.wayZ = toX, toZ -- straight back
		end
		-- Side steps stay as they are until it is plain which way they go.
		if state.wayZ > 0.3 then
			state.isBack = true
		elseif state.wayZ < 0.15 then
			state.isBack = false
		end
	end
	local angle = math.deg(math.atan2(-state.wayX, -state.wayZ))
	if state.isBack then
		angle = wrap(angle - 180)
	end
	local hipGoal = if quick > SET_OFF then math.clamp(angle, -TWIST, TWIST) else 0
	state.hipYaw += (hipGoal - state.hipYaw) * (1 - math.exp(-10 * dt))

	-- SETTING OFF AND STOPPING
	if not isUp and not isClimbing then
		if not state.isMoving and quick > SET_OFF then
			state.isMoving = true
			-- The leg that carries no weight goes first.
			local _, _, duty = GaitPose.stance(state.speed, 1)
			state.phase = (duty / 2 + (if state.weight > 0 then 0 else 0.5)) % 1
		elseif state.isMoving and quick < STOP then
			state.isMoving = false
			plant(state, x, z, yaw)
			state.legs = 0
		end
	end
	local isWalking = state.isMoving and not isUp and not isClimbing
	if isWalking then
		state.legs = math.min(1, state.legs + dt / 0.16)
		local share = lerp(0.74, 1, math.clamp(-state.wayZ, 0, 1))
		local last = state.phase
		state.phase = (last + quick * dt / (2 * GaitPose.stepLength(state.speed) * share)) % 1
		if state.phase < last or (last < 0.5 and state.phase >= 0.5) then
			state.steps += 1
		end
	end
	state.body = toward(state.body, if state.isMoving then 1 else 0, dt / (if state.isMoving then 0.2 else 0.34))
	state.air = toward(state.air, if isUp then 1 else 0, dt / (if isUp or state.isMoving then 0.12 else 0.07))
	state.climb = toward(state.climb, if isClimbing then 1 else 0, dt / 0.15)
	if isClimbing then
		state.climbPhase = (state.climbPhase + vy * dt / 3.2) % 1
	end

	-- PUTTING IT TOGETHER
	if state.legs < 1 and not state.isMoving or state.isNew then
		standFeet(state, dt, x, z, yaw)
	end
	drawStand(state, s, dt, x, z, yaw)
	if state.body > 0 or state.legs > 0 then
		drawMove(state, walk)
		local feet, rest = smooth(state.legs), smooth(state.body)
		for index, name in PARTS do
			s[name] += (walk[name] - s[name]) * (if index > 22 then feet else rest)
		end
	end
	if state.air > 0 then
		drawAir(state, flight)
		mix(s, flight, smooth(state.air))
	end
	if state.climb > 0 then
		drawClimb(state, hold, vy)
		mix(s, hold, smooth(state.climb))
	end

	-- Speeding up it leans into it, stopping it sits back, and the chest follows.
	local grounded = 1 - math.max(state.air, state.climb)
	local ahead = -state.wayZ
	s.PPitch -= state.push * 0.4 * ahead * grounded
	s.CPitch -= state.push * ahead * grounded
	s.CRoll += (state.bank - state.push * 0.5 * state.wayX) * grounded
	s.PRoll += state.bank * 0.5 * grounded
	s.PZ -= state.push * 0.008 * ahead * grounded
	if state.push < 0 then
		s.PY += state.push * 0.012 * grounded
	end

	-- The knees take a landing, and give it back slowly.
	local depth = state.depth * (if state.isMoving then 0.5 else 1)
	local low = depth * smooth(state.landed / DIP) * (1 - smooth((state.landed - DIP) / (0.3 + 0.55 * state.depth)))
	if low > 0 and grounded > 0 then
		low *= grounded
		s.PY -= low
		s.PZ += low * 0.3
		s.PPitch -= low * 16
		s.CPitch -= low * 38
		s.HPitch -= low * 14
		s.RSX += low * 34
		s.LSX += low * 26
		s.RSZ += low * 14
		s.LSZ -= low * 14
		s.RE += low * 30
		s.LE += low * 38
	end
	GaitPose.solve(rig, s, state.pose)
end

-- Joints that are held by something else for a while (a seat, a scene) start afresh.
function GaitPose.reset(state: State)
	state.isNew = true
	state.isMoving = false
	state.legs, state.body, state.air, state.climb = 0, 0, 0, 0
	state.isUp = false
	state.airTime, state.fall, state.landed, state.depth = 0, 0, 10, 0
	state.speed, state.push, state.bank, state.hipYaw = 0, 0, 0, 0
end

return GaitPose
