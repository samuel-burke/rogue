--!strict
-- How the thruster car drives, slides, jumps and lands. The driver's client runs
-- it (client/CarControls.luau). It only works out speeds: rays come in through
-- `cast` and nothing here touches the world, so the tests and
-- tools/simulate_car.luau drive the same car.
--
-- What it is for: the car should feel heavy and quick at once. It squats, dives
-- and leans, takes a moment to turn in, lets go at the back when asked to, leaves
-- a ramp along the ramp and comes down hard.
--
-- The numbers are written out for whoever builds roads and jumps in
-- docs/DRIVING.md. Change one here, run the tool, and change it there.
--
-- Positions are from the chassis' centre, front -Z. Speeds are studs a second.

local CarRide = {}

CarRide.TOP_SPEED = 120
CarRide.BOOST_SPEED = 185
CarRide.REVERSE_SPEED = 35
CarRide.LIFT_SPEED = 48 -- off the ground, when the hover starts
CarRide.GRAVITY = 100
CarRide.GAS_FULL = 100
CarRide.CLOSE_GAS = 20 -- what a near miss is worth (server/Sortie.luau)
CarRide.RESERVE = 15 -- the boost leaves this much, so it can always lift off
CarRide.START = 6
CarRide.HOME_REFILL = 28 -- a second more, at the base
CarRide.TANKS = 4 -- steps that everybody can see on its nozzles

local TOP_SPEED, BOOST_SPEED, REVERSE_SPEED = CarRide.TOP_SPEED, CarRide.BOOST_SPEED, CarRide.REVERSE_SPEED

-- PULLING AND STOPPING. Electric: everything at once, and less as it goes.
local LAUNCH = 135
local BOOST_PUSH = 210
local BOOST_KICK = 16 -- at once, on the press
local KICK_AGAIN = 1.2 -- seconds between two of those
local BRAKING = 165
local COASTING, DRAG = 14, 0.1 -- and this much of its speed, a second
local FALL_BACK = 1.1 -- how fast it loses what a boost gave it

-- TURNING
local STEER_IN, STEER_OUT = 6.5, 9 -- to full lock and back, a second
local MOST_YAW = 2.7 -- radians a second, when slow
local SIDE_PULL = 215 -- the hardest it corners
local BRAKE_TURN = 1.25 -- the nose bites while it brakes
local GRIP = 8.5
local KEEP = 0.6 -- of the speed that a slide would cost

-- WEIGHT. Samuel, Dec 26: "Is there any way to make the driving mechanics feel a little bit
-- more realistic?" The faster, the slower the wheel comes round. Foot down in a bend the nose
-- runs wide, off the gas it tucks in. Off the road there is less of everything: of grip, of
-- speed, of brakes, and it is shaken.
local STEER_HEAVY = 0.42 -- of STEER_IN is gone at the top
local POWER_WIDE, LIFT_TUCK = 0.9, 1.08 -- times what it corners
local SOFT_GRIP, SOFT_PULL, SOFT_TOP, SOFT_LAUNCH, SOFT_BRAKES = 0.6, 0.74, 0.86, 0.8, 0.7
local SOFT_IN = 5 -- a second, from one to the other
local SHAKES = 9 -- radians a second, a second

-- DRIFTING. Brake while steering, and the back lets go. It slides for as long as
-- you steer into it. Let go of the wheel, or steer against it, and it catches.
local DRIFT_FROM, DRIFT_TO = 55, 38
local DRIFT_GRIP = 2.3
local DRIFT_KEEP = 0.96
local DRIFT_YAW, DRIFT_REACH = 1.15, 0.95
local DRIFT_LOSS = 10 -- a second, with the foot down
local DRIFT_LET_GO = 0.2
local GRIP_BACK = 4 -- a second

-- THE THRUSTERS
local BOOST_COST = 30 -- a second: not three seconds of it in a full tank
local HOVER_COST = 20
local LIFT_COST = 8 -- to get off the ground
local LIFT_SECONDS = 0.25
local REFILL, DRIFT_REFILL = 4.5, 13 -- a second, on the ground. Near misses are worth more

-- BODY AND WHEELS
CarRide.RIDE_HEIGHT = 1.6
local WHEEL_X, FRONT_Z, REAR_Z = 3.4, -5.1, 4.6
local LEAD = 0.03 -- seconds: it looks a little ahead, or a ramp is a wall
local STEP_UP, REACH = 2.6, 0.8
local LEDGE = 0.9 -- a step this high with a flat top is in the way, not a road
local SPRING, DAMPING = 300, 23
local HANG = 160 -- the hardest it is pulled down to the road
local PITCH, ROLL = 0.0005, 0.00046
local MOST_PITCH, MOST_ROLL = 0.075, 0.1
local BODY_SPRING, BODY_DAMPING = 98, 9
local LEVEL_RATE = 15

-- IN THE AIR
local AIR_PUSH = 30
local AIR_YAW = 2.4
local PITCH_RATE, ROLL_RATE = 6.5, 7
local NOSE_FOLLOWS = 0.7 -- of the arc it flies
local HOVER_HEIGHT = 14
local BOOST_IN_AIR = 0.3 -- of its push
local MOST_CLIMB = 34 -- off a ramp, or a boost would clear the map

-- HITTING THINGS
local CRASH = 26 -- studs a second lost in one frame
local SCRAPE = 0.015 -- radians that something turned it by
local CRASH_SECONDS = 0.35 -- without power after it

-- OTHER VEHICLES ON THE SAME ROAD. Samuel, Dec 26, of the ones in the town: "The roadster
-- driving mechanics are great. Do they use the same driving engine?" They do, each with its
-- own numbers for what is above, and no thrusters (client/TruckControls.luau hands in no
-- boost and no hover). `lean`: how much more than the roadster it dips and rolls.
export type Handling = {
	top: number, most: number, reverse: number, launch: number, braking: number,
	yaw: number, pull: number, grip: number,
	driftFrom: number, driftTo: number, driftGrip: number,
	ride: number, x: number, front: number, back: number, step: number,
	lean: number,
}
local ROADSTER: Handling = {
	top = TOP_SPEED, most = BOOST_SPEED, reverse = REVERSE_SPEED, launch = LAUNCH, braking = BRAKING,
	yaw = MOST_YAW, pull = SIDE_PULL, grip = GRIP,
	driftFrom = DRIFT_FROM, driftTo = DRIFT_TO, driftGrip = DRIFT_GRIP,
	ride = CarRide.RIDE_HEIGHT, x = WHEEL_X, front = FRONT_Z, back = REAR_Z, step = STEP_UP,
	lean = 1,
}
CarRide.HANDLING = {
	-- The army truck, long and heavy (Samuel, Dec 26: "Can the big truck use the same
	-- driving too?"). It rolls into a bend and wants room to stop.
	Truck = {
		top = 60, most = 82, reverse = 16, launch = 38, braking = 80,
		yaw = 1.4, pull = 82, grip = 6.5, driftFrom = 46, driftTo = 33, driftGrip = 3,
		ride = 2.4, x = 3.2, front = -5.7, back = 5.9, step = 2.8, lean = 1.6,
	},
	-- Low, quick, and it lets go at the back when asked.
	Interceptor = {
		top = 108, most = 125, reverse = 30, launch = 105, braking = 150,
		yaw = 2.6, pull = 195, grip = 8, driftFrom = 48, driftTo = 34, driftGrip = 2.2,
		ride = 1.95, x = 2.5, front = -4.15, back = 4.15, step = 2.4, lean = 1.2,
	},
	-- Tall and soft: it leans, and slides on gravel tyres.
	Scout = {
		top = 82, most = 100, reverse = 24, launch = 72, braking = 115,
		yaw = 2.3, pull = 135, grip = 6.2, driftFrom = 40, driftTo = 28, driftGrip = 2.5,
		ride = 2.45, x = 2.55, front = -4.05, back = 4.05, step = 2.8, lean = 1.6,
	},
	-- Heavy. It takes its time and does not like to turn.
	Carrier = {
		top = 64, most = 85, reverse = 18, launch = 42, braking = 85,
		yaw = 1.7, pull = 92, grip = 7, driftFrom = 48, driftTo = 34, driftGrip = 3,
		ride = 2.3, x = 2.6, front = -4.35, back = 4.75, step = 2.8, lean = 1.4,
	},
	-- Four doors and wide tyres: planted, quick enough, easy to hold in a slide.
	Warden = {
		top = 94, most = 112, reverse = 26, launch = 84, braking = 125,
		yaw = 2.4, pull = 160, grip = 7, driftFrom = 44, driftTo = 31, driftGrip = 2.4,
		ride = 2.4, x = 2.6, front = -4.15, back = 4.15, step = 2.7, lean = 1.35,
	},
} :: { [string]: Handling }

-- What a ray down found: how high, and which way it faces.
export type Hit = { y: number, normal: Vector3 }
export type Cast = (from: Vector3, down: number) -> Hit?

export type Body = { cframe: CFrame, velocity: Vector3, spin: Vector3 }

export type Input = {
	go: boolean,
	brake: boolean,
	boost: boolean,
	-- Samuel, Dec 25: hop and hover "don't really need to be different controls". A tap is a
	-- jump, held it stays up.
	hover: boolean,
	stop: boolean, -- somebody wants out: brakes only
	steer: number, -- right is positive
	pitch: number, -- nose down is positive
	roll: number, -- right is positive
	drag: number, -- 1, or less with drones on it
	soft: number?, -- 1 in the grass, 0 on the road
}

-- What happened this frame, for the camera, the sounds and the dust.
export type Event = { what: string, much: number }

export type Motion = {
	gas: number,
	steer: number,
	grip: number, -- 1 holds, 0 slides
	drift: number, -- which way it is sliding: -1, 0 or 1
	driftFor: number,
	letGoFor: number,
	pitch: number,
	pitchRate: number,
	roll: number,
	rollRate: number,
	up: Vector3, -- of the road under it
	isGrounded: boolean,
	airFor: number,
	fall: number, -- the fastest it came down
	liftFor: number,
	tumble: number, -- thrown: how fast it rolls over by itself, right is positive
	isDry: boolean, -- hovered until the tank was empty: let go first
	kickIn: number,
	stunFor: number,
	wasBoosting: boolean,
	last: Vector3?, -- the speed it was given a frame ago
	isBoosting: boolean,
	isLifting: boolean,
	slip: number, -- radians between where it points and where it goes
	push: number, -- how hard it speeds up or brakes
	height: number, -- above where it should ride
	soft: number,
	events: { Event },
}

-- How full it looks, 0 to TANKS. Nothing left to boost with is 0.
function CarRide.tank(gas: number): number
	return math.clamp(math.ceil((gas - CarRide.RESERVE - CarRide.START) / (CarRide.GAS_FULL - CarRide.RESERVE - CarRide.START) * CarRide.TANKS), 0, CarRide.TANKS)
end

-- Something threw it (server/Raid.luau): off the ground, and rolling.
function CarRide.toss(motion: Motion, roll: number)
	motion.liftFor = math.max(motion.liftFor, LIFT_SECONDS)
	motion.tumble = roll
	motion.drift = 0
end

function CarRide.newMotion(gas: number?): Motion
	return {
		gas = gas or CarRide.GAS_FULL,
		steer = 0,
		grip = 1,
		drift = 0,
		driftFor = 0,
		letGoFor = 0,
		pitch = 0,
		pitchRate = 0,
		roll = 0,
		rollRate = 0,
		up = Vector3.yAxis,
		isGrounded = true,
		airFor = 0,
		fall = 0,
		liftFor = 0,
		tumble = 0,
		isDry = false,
		kickIn = 0,
		stunFor = 0,
		wasBoosting = false,
		last = nil,
		isBoosting = false,
		isLifting = false,
		slip = 0,
		push = 0,
		height = 0,
		soft = 0,
		events = {},
	}
end

local FLAT = Vector3.new(1, 0, 1)

local function approach(value: number, goal: number, step: number): number
	if value < goal then
		return math.min(value + step, goal)
	end
	return math.max(value - step, goal)
end

-- The turn that brings the roof round to `to`.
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

type Ground = { up: Vector3?, height: number, wheels: number, rear: number }

-- The road under the four wheels. `up` is nil when it cannot be told.
local function feel(cframe: CFrame, velocity: Vector3, cast: Cast, of: Handling): Ground
	local lead = velocity * FLAT * LEAD
	local feet: { Vector3 }, hits: { Hit? } = {}, {}
	for index, spot in { { -of.x, of.front }, { of.x, of.front }, { -of.x, of.back }, { of.x, of.back } } do
		local foot = cframe * Vector3.new(spot[1], -of.ride, spot[2])
		feet[index] = foot + lead
		hits[index] = cast(feet[index] + Vector3.new(0, of.step, 0), of.step + REACH)
	end
	local total, count, rear = 0, 0, 0
	local gaps: { number? } = {}
	for index = 1, 4 do
		local hit = hits[index]
		local behind = hits[if index <= 2 then index + 2 else index]
		if hit and behind and index <= 2 and hit.normal.Y > 0.995 and behind.normal.Y > 0.995 and hit.y - behind.y > LEDGE then
			hit = behind -- a crate, or the edge of a slab. It runs into it
		end
		if hit then
			gaps[index] = feet[index].Y - hit.y
			total += feet[index].Y - hit.y
			count += 1
			rear += if index > 2 then 1 else 0
		end
	end
	local ground: Ground = { up = nil, height = if count > 0 then total / count else math.huge, wheels = count, rear = rear }
	if count == 4 then
		local at: { Vector3 } = {}
		for index = 1, 4 do
			at[index] = feet[index] - Vector3.new(0, gaps[index] :: number, 0)
		end
		local normal = (at[3] - at[2]):Cross(at[4] - at[1])
		if normal.Magnitude > 1 then
			ground.up = if normal.Y < 0 then -normal.Unit else normal.Unit
		end
	end
	return ground
end

-- One frame. Gives back the speed and the turn the chassis should have. The
-- engine takes gravity off during its own step, so the caller adds that.
function CarRide.step(motion: Motion, body: Body, input: Input, cast: Cast, frame: number, handling: Handling?): (Vector3, Vector3)
	local of = handling or ROADSTER
	local dt = math.clamp(frame, 1 / 1000, 1 / 20)
	local cframe, velocity = body.cframe, body.velocity
	table.clear(motion.events)
	local function note(what: string, much: number)
		table.insert(motion.events, { what = what, much = much })
	end
	motion.liftFor = math.max(motion.liftFor - dt, 0)
	if not input.hover then
		motion.isDry = false
	end
	motion.kickIn = math.max(motion.kickIn - dt, 0)
	motion.stunFor = math.max(motion.stunFor - dt, 0)

	-- What it ran into since the last frame took this much away.
	local scraping = 0
	local last = motion.last
	if last then
		local before, now = last * FLAT, velocity * FLAT
		local lost = before.Magnitude - now.Magnitude
		if before.Magnitude > 30 and lost > CRASH then
			note("Crash", lost)
			motion.stunFor = CRASH_SECONDS
			motion.drift = 0
			motion.pitchRate -= math.min(lost * 0.02, 1.6)
			-- Off it again, so that it does not sit with its nose in the wall.
			velocity -= before.Unit * math.min(lost * 0.12, 14)
		elseif before.Magnitude > 20 and now.Magnitude > 20 then
			-- Along a wall: something turned it, and the nose goes the same way, or
			-- it would grind along pointing into it.
			local by = math.atan2(before:Cross(now).Y, before:Dot(now))
			if math.abs(by) > SCRAPE then
				scraping = by
				note("Scrape", math.abs(by))
			end
		end
	end

	local heading = cframe.LookVector * FLAT
	heading = if heading.Magnitude > 0.05 then heading.Unit else cframe.UpVector * FLAT
	heading = if heading.Magnitude > 0.05 then heading.Unit else -Vector3.zAxis
	local side = heading:Cross(Vector3.yAxis)

	local wantsUp = input.hover and motion.gas > 0 and not input.stop and not motion.isDry
	local hovering = wantsUp and (not motion.isGrounded or motion.liftFor > 0)
	-- Once it is down to the reserve it wants a little more than that to start again.
	local least = CarRide.RESERVE + (if motion.wasBoosting then 0 else CarRide.START)
	local boosting = input.boost and motion.gas > least and not input.stop and motion.stunFor == 0
	local go = input.go and not input.stop and motion.stunFor == 0
	local brake = input.brake and not input.stop
	local wanted = math.clamp(input.steer, -1, 1)
	local isReturning = math.abs(wanted) < math.abs(motion.steer) or wanted * motion.steer < 0
	motion.soft = approach(motion.soft, input.soft or 0, SOFT_IN * dt)
	local soft = motion.soft
	local function on(share: number): number
		return 1 + (share - 1) * soft
	end
	local hurry = math.clamp((velocity * FLAT).Magnitude / of.most, 0, 1)
	motion.steer = approach(motion.steer, wanted, (if isReturning then STEER_OUT else STEER_IN * (1 - STEER_HEAVY * hurry)) * dt)
	local steer = motion.steer

	local ground = feel(cframe, velocity, cast, of)
	-- Off the end of a ramp the front hangs over nothing while the back still rolls.
	local isHeld = ground.wheels >= 3 or (motion.isGrounded and ground.rear == 2)
	local climbing = velocity.Y + (motion.up.X * velocity.X + motion.up.Z * velocity.Z) / math.max(motion.up.Y, 0.5)
	local grounded = isHeld
		and cframe.UpVector.Y > 0.6
		and motion.liftFor == 0
		and not hovering
		and ground.height < (if motion.isGrounded then REACH else 0.25)
		and climbing < 14

	local turn: Vector3
	motion.isLifting = hovering or motion.liftFor > 0
	if grounded then
		if ground.up then
			motion.up = ground.up
		end
		local up = motion.up
		local slope = -(up:Dot(heading)) / up.Y -- how much it rises for each stud ahead

		if not motion.isGrounded then
			local hard = -(velocity.Y - slope * velocity:Dot(heading))
			if hard > 14 then
				note("Land", hard)
				motion.pitchRate -= math.min(hard * 0.018, 1.1)
			end
			motion.airFor = 0
			motion.fall = 0
			-- Sideways or in a spin it comes down sliding, not on rails.
			motion.grip = math.min(motion.grip, 0.35)
		end

		local forward, slide = velocity:Dot(heading), velocity:Dot(side)
		local before = forward

		-- SLIDING
		if motion.drift == 0 and brake and forward > of.driftFrom and math.abs(wanted) > 0.5 then
			motion.drift = math.sign(wanted)
			motion.driftFor = 0
			motion.letGoFor = 0
			note("Drift", forward)
		end
		if motion.drift ~= 0 then
			motion.driftFor += dt
			local isOut = wanted * motion.drift <= 0.05
			motion.letGoFor = if isOut then motion.letGoFor + dt else 0
			if motion.letGoFor > DRIFT_LET_GO or forward < of.driftTo or input.stop then
				motion.drift = 0
			end
		end
		local isDrifting = motion.drift ~= 0
		motion.grip = if isDrifting then approach(motion.grip, 0, 9 * dt) else approach(motion.grip, 1, GRIP_BACK * dt)
		local grip = (of.driftGrip + (of.grip - of.driftGrip) * motion.grip) * on(SOFT_GRIP)
		local keep = DRIFT_KEEP + (KEEP - DRIFT_KEEP) * motion.grip
		local held = slide * math.exp(-grip * dt)
		if forward > 5 then
			forward = math.sqrt(forward * forward + keep * (slide * slide - held * held))
		end
		slide = held

		-- PULLING AND STOPPING
		local top = of.top * math.clamp(input.drag, 0.5, 1) * on(SOFT_TOP)
		if boosting then
			local most = of.most * (0.5 + 0.5 * math.clamp(input.drag, 0.5, 1))
			if not motion.wasBoosting and motion.kickIn == 0 then
				motion.kickIn = KICK_AGAIN
				forward = math.min(forward + BOOST_KICK, math.max(most, forward))
				note("Kick", 1)
			end
			forward = approach(forward, most, BOOST_PUSH * (1 - 0.55 * math.clamp(forward / most, 0, 1)) * dt)
		elseif isDrifting then
			forward -= (if go then DRIFT_LOSS else 45) * dt
		elseif brake or input.stop then
			forward = if forward > 2 or input.stop
				then approach(forward, 0, of.braking * on(SOFT_BRAKES) * dt)
				else approach(forward, -of.reverse, of.launch * 0.5 * dt)
		elseif go and forward < 0 then
			forward = approach(forward, 0, of.braking * dt)
		elseif forward > top then
			forward = math.max(top, forward - ((forward - top) * FALL_BACK + 12) * dt)
		elseif go then
			local share = math.clamp(forward / top, 0, 1)
			forward = approach(forward, top, (of.launch * on(SOFT_LAUNCH) * (1 - share ^ 1.8) + 8) * dt)
		else
			forward = approach(forward, 0, (COASTING + math.abs(forward) * DRAG) * dt)
		end

		-- TURNING
		local quick = math.abs(forward)
		local rate: number
		if isDrifting then
			rate = -motion.drift * (DRIFT_YAW + DRIFT_REACH * steer * motion.drift)
		else
			local pull = of.pull * (if brake and forward > 2 then BRAKE_TURN elseif go or boosting then POWER_WIDE else LIFT_TUCK) * on(SOFT_PULL)
			rate = -steer * math.sign(forward) * math.min(of.yaw, pull / math.max(quick, 1)) * math.min(quick / 18, 1)
		end
		rate += math.clamp(scraping * 40, -2.5, 2.5)

		-- THE ROAD
		local flat = heading * forward + side * slide
		local climb = -(up.X * flat.X + up.Z * flat.Z) / up.Y
		local bounce = velocity.Y - climb
		bounce += math.max(-ground.height * SPRING - bounce * DAMPING, -HANG) * dt
		motion.height = ground.height
		velocity = Vector3.new(flat.X, climb + bounce, flat.Z)

		-- THE BODY: it squats, dives and leans, and swings a little past.
		motion.push = (forward - before) / dt
		local pitchTo = math.clamp(motion.push * PITCH * of.lean, -MOST_PITCH, MOST_PITCH)
		local rollTo = math.clamp(forward * rate * ROLL * of.lean, -MOST_ROLL, MOST_ROLL)
		motion.pitchRate += ((pitchTo - motion.pitch) * BODY_SPRING - motion.pitchRate * BODY_DAMPING) * dt
		motion.rollRate += ((rollTo - motion.roll) * BODY_SPRING - motion.rollRate * BODY_DAMPING) * dt
		if soft > 0 and quick > 8 then
			-- What it runs over lies where it lies: the same bump for the same place.
			local at = cframe.Position
			local much = SHAKES * soft * hurry * of.lean
			motion.pitchRate += math.noise(at.X * 0.11, at.Z * 0.11, 3.7) * much * dt
			motion.rollRate += math.noise(at.X * 0.13, at.Z * 0.13, 9.2) * much * 0.8 * dt
		end
		motion.pitch = math.clamp(motion.pitch + motion.pitchRate * dt, -0.14, 0.14)
		motion.roll = math.clamp(motion.roll + motion.rollRate * dt, -0.14, 0.14)
		local goal = (up - heading * motion.pitch + side * motion.roll).Unit
		turn = align(cframe, goal) * LEVEL_RATE + Vector3.new(0, rate, 0)
		motion.slip = if forward > 12 then math.atan2(slide, forward) else 0

		if wantsUp and motion.gas >= LIFT_COST then
			motion.gas -= LIFT_COST
			motion.liftFor = LIFT_SECONDS
			motion.isLifting = true
			motion.drift = 0
			grounded = false
			velocity = Vector3.new(velocity.X, math.max(velocity.Y, 0) * 0.5 + CarRide.LIFT_SPEED, velocity.Z)
			note("Lift", 1)
		end
	else
		if motion.isGrounded and motion.liftFor == 0 then
			velocity = Vector3.new(velocity.X, math.min(velocity.Y, MOST_CLIMB), velocity.Z)
		end
		motion.airFor += dt
		motion.drift = 0
		motion.push = 0
		motion.slip = 0
		motion.height = REACH
		motion.pitch *= math.exp(-6 * dt)
		motion.roll *= math.exp(-6 * dt)
		motion.pitchRate *= math.exp(-10 * dt)
		motion.rollRate *= math.exp(-10 * dt)
		local flat, vertical = velocity * FLAT, velocity.Y
		local below = cast(cframe.Position, 300)
		local height = if below then cframe.Position.Y - below.y - of.ride else math.huge
		if go then
			flat += heading * math.clamp(of.top - flat:Dot(heading), 0, AIR_PUSH * dt)
		elseif brake or input.stop then
			flat -= heading * math.min(AIR_PUSH * dt, math.max(flat:Dot(heading), 0))
		end
		if hovering and below then
			vertical = approach(vertical, math.clamp((HOVER_HEIGHT - height) * 3, -15, 30), 150 * dt)
			flat *= math.exp(-0.3 * dt)
		else
			vertical -= CarRide.GRAVITY * dt
		end
		velocity = flat + Vector3.new(0, vertical, 0)
		-- Boost pushes wherever the nose points.
		if boosting then
			velocity += cframe.LookVector * BOOST_PUSH * BOOST_IN_AIR * dt
		end
		motion.fall = math.max(motion.fall, -velocity.Y)

		local landsIn = if velocity.Y < 0 then height / -velocity.Y else math.huge
		local nearGround = landsIn < 0.22 or (height < 2 and motion.liftFor == 0)
		if height < 3 and cframe.UpVector.Y < 0.5 and motion.liftFor == 0 then
			-- On its side or its roof: up a little, and over.
			velocity = Vector3.new(velocity.X * math.exp(-2 * dt), math.max(velocity.Y, 14), velocity.Z * math.exp(-2 * dt))
			motion.isLifting = true
			nearGround = true
		end
		local yaw = Vector3.new(0, -steer * AIR_YAW, 0)
		if nearGround then
			motion.up = if below and below.normal.Y > 0.7 then below.normal else Vector3.yAxis
			turn = align(cframe, motion.up) * 11 + yaw
		elseif motion.tumble ~= 0 then
			-- Whoever drives can roll against it.
			turn = cframe:VectorToWorldSpace(Vector3.new(-input.pitch * PITCH_RATE, -steer * AIR_YAW, -motion.tumble - input.roll * ROLL_RATE))
		elseif input.pitch ~= 0 or input.roll ~= 0 then
			turn = cframe:VectorToWorldSpace(Vector3.new(-input.pitch * PITCH_RATE, -steer * AIR_YAW, -input.roll * ROLL_RATE))
		elseif hovering then
			turn = align(cframe, Vector3.yAxis) * 5 + yaw
		else
			-- The nose follows the arc, up and then down to meet the road.
			local ahead = math.max(flat:Dot(heading), 20)
			local tilt = math.clamp(math.atan2(velocity.Y, ahead) * NOSE_FOLLOWS, -0.45, 0.45)
			turn = align(cframe, (Vector3.yAxis - heading * math.tan(tilt)).Unit) * 5 + yaw
		end
	end
	motion.isGrounded = grounded
	if grounded and motion.liftFor == 0 then
		motion.tumble = 0
	end

	-- No faster than the server lets it go.
	local along = velocity * FLAT
	if along.Magnitude > of.most then
		along = along.Unit * of.most
	end
	velocity = Vector3.new(along.X, math.min(velocity.Y, CarRide.LIFT_SPEED + 18), along.Z)

	if boosting then
		motion.gas -= BOOST_COST * dt
	elseif grounded then
		motion.gas += (if motion.drift ~= 0 then DRIFT_REFILL else REFILL) * dt
	end
	if hovering then
		motion.gas -= HOVER_COST * dt
		motion.isDry = motion.gas <= 0
	end
	motion.gas = math.clamp(motion.gas, 0, CarRide.GAS_FULL)
	motion.isBoosting = boosting
	motion.wasBoosting = boosting
	motion.last = velocity
	return velocity, body.spin:Lerp(turn, 1 - math.exp(-(if grounded then 22 else 14) * dt))
end

-- It was put somewhere else, or it stood still. Keeps the tank.
function CarRide.rest(motion: Motion)
	local gas = motion.gas
	for key, value in CarRide.newMotion(gas) :: any do
		(motion :: any)[key] = value
	end
	motion.last = nil
end

return CarRide
