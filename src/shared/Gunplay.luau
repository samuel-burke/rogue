--!strict
-- How the guns behave, in numbers. The client (client/Sidearm.luau) does all of
-- it at once, on the frame of the press, and the server (server/Sidearm.luau)
-- checks every shot against the same numbers before it counts.
--
--   SIDEARM   everybody has one. Exact, quick, and it reaches. A shot in the weak
--             spot counts double, so it is for whoever can aim
--   SHOTGUN   from the rack by the garage. Close up one blast is enough, and it
--             knocks a guard off its aim whatever that was doing. Slow, six
--             shells, and past fifty studs it only scratches
--   RIFLE     everybody has one on the back (Samuel, Dec 26). Held down it goes on firing,
--             and each round does more than the sidearm's. It climbs and opens up: short
--             bursts far off, and it takes its time to load
--
-- What makes it feel right:
--   it answers at once      no waiting for the server to see the flash
--   it kicks, and settles   the view jumps up a little and comes back by itself
--   steady beats spraying   the first shot goes where you point, a long burst
--                           opens up, and aiming closes it again
--   you know that you hit   a mark, a sound that climbs, and the drone jerks
--   thumbs are helped       aim is drawn to a target near the middle, most for
--                           touch, least for a mouse
--
-- No `game` in here, so tests_pure/gunplay.spec.luau can check it all.

export type Kind = "Sidearm" | "Shotgun" | "Rifle"
export type Input = "Touch" | "Gamepad" | "Mouse"
export type Recoil = { pitch: number, yaw: number, pitchSpeed: number, yawSpeed: number, bloom: number, count: number, idle: number }
export type Clip = { gun: Gun, left: number, spare: number, readyAt: number, isReloading: boolean, fullAt: number }
export type Rate = { tokens: number, at: number }
-- `isWeakRound`: the weak spot stands out of it and is there from every side, as the
-- turret on a walker's shoulder is. An eye is only in front.
-- `shape`: something big is no ball. That says how far off a line from there meets it (nil: it
-- goes past), how many degrees past, and the nearest place on it to that line.
export type Shape = (eye: Vector3, way: Vector3) -> (number?, number, Vector3?)
export type Target = { at: Vector3, radius: number, weak: Vector3?, weakRadius: number?, isWeakRound: boolean?, shape: Shape? }
export type Blow = { much: number, isWeak: boolean, kind: Kind, from: Vector3, eye: Vector3?, way: Vector3? }

export type Gun = {
	kind: Kind,
	clip: number,
	gap: number, -- seconds between shots for a finger that taps
	heldGap: number, -- and with the trigger held
	reload: number, -- seconds. For one shell if it goes shell by shell
	emptyReload: number, -- the first one from empty: the slide or the pump as well
	isByShell: boolean,
	range: number,
	kickUp: number, -- degrees a second given to the view by one shot
	kickSide: number,
	bloomEach: number, -- degrees
	bloomMost: number,
	bloomBack: number, -- a second
	cone: number, -- half of the blast's cone in degrees. 0 is a single bullet
	view: number, -- field of view when aimed
	walk: number, -- walking speed when aimed
	much: number?, -- what a hit takes, 1 if it does not say
	spare: number?, -- rounds carried besides, for one that runs out
	burst: number, -- shots the server lets arrive together after a hiccup
}

local Gunplay = {}

Gunplay.RANGE = 170 -- the furthest of them
Gunplay.GUNS = {
	Sidearm = {
		kind = "Sidearm", clip = 16, gap = 0.14, heldGap = 0.21, reload = 1.15, emptyReload = 1.45, isByShell = false, range = 170,
		kickUp = 32, kickSide = 9, bloomEach = 0.36, bloomMost = 2, bloomBack = 1.5, cone = 0, view = 48, walk = 10, burst = 4, spare = 80,
	},
	Rifle = {
		kind = "Rifle", clip = 30, gap = 0.1, heldGap = 0.1, reload = 1.9, emptyReload = 2.3, isByShell = false, range = 170,
		kickUp = 24, kickSide = 11, bloomEach = 0.24, bloomMost = 2.8, bloomBack = 2.4, cone = 0, view = 40, walk = 9, much = 1.15, burst = 5, spare = 150,
	},
	Shotgun = {
		kind = "Shotgun", clip = 6, gap = 0.95, heldGap = 0.95, reload = 0.46, emptyReload = 0.75, isByShell = true, range = 62,
		kickUp = 100, kickSide = 16, bloomEach = 0, bloomMost = 0, bloomBack = 5, cone = 3.4, view = 56, walk = 9, burst = 2, spare = 24,
	},
} :: { [string]: Gun }
local AIMED = 0.45 -- what is left of the spread when aimed
local AIMED_KICK = 0.8

-- KICK --------------------------------------------------------------------------

-- How the view comes back after a kick: a spring just short of bouncing.
local STIFF, DAMP = 190, 22
local STEADY = 0.32 -- a pause this long and the next shot counts as the first
-- Which way each shot of a burst pulls. The same every time, so it can be learnt.
local SIDES = { 0.2, 0.7, -0.4, -0.9, 0.5, 1, -0.6, -0.2, 0.8, -1 }

function Gunplay.newRecoil(): Recoil
	return { pitch = 0, yaw = 0, pitchSpeed = 0, yawSpeed = 0, bloom = 0, count = 0, idle = 1 }
end

-- Gives back how far off this shot may go, in degrees. `aim` is 0 from the hip to
-- 1 when aimed. `share` turns the kick of the view down.
function Gunplay.kick(r: Recoil, gun: Gun, aim: number?, share: number?): number
	if r.idle > STEADY then
		r.count = 0
	end
	local steady = 1 - (1 - AIMED) * (aim or 0)
	local spread = if r.count == 0 then 0 else r.bloom * steady
	r.count += 1
	r.idle = 0
	local much = (share or 1) * (1 - (1 - AIMED_KICK) * (aim or 0))
	r.pitchSpeed += gun.kickUp * much
	r.yawSpeed += gun.kickSide * SIDES[(r.count - 1) % #SIDES + 1] * much
	r.bloom = math.min(gun.bloomMost, r.bloom + gun.bloomEach)
	return spread
end

-- Moves it on. Gives back how much the view turns now, in degrees: up, and right.
function Gunplay.settle(r: Recoil, gun: Gun, dt: number): (number, number)
	local fromPitch, fromYaw = r.pitch, r.yaw
	-- Small steps, so a slow phone gets the same kick as a fast computer.
	local left = math.min(dt, 0.1)
	while left > 1e-6 do
		local step = math.min(left, 1 / 120)
		left -= step
		r.pitchSpeed += (-STIFF * r.pitch - DAMP * r.pitchSpeed) * step
		r.yawSpeed += (-STIFF * r.yaw - DAMP * r.yawSpeed) * step
		r.pitch += r.pitchSpeed * step
		r.yaw += r.yawSpeed * step
	end
	r.bloom = math.max(0, r.bloom - gun.bloomBack * dt)
	r.idle += dt
	return r.pitch - fromPitch, r.yaw - fromYaw
end

-- A direction turned by up to `degrees`. `turn` and `far` are from 0 to 1.
function Gunplay.spread(way: Vector3, degrees: number, turn: number, far: number): Vector3
	if degrees <= 0 then
		return way.Unit
	end
	local unit = way.Unit
	local side = unit:Cross(if math.abs(unit.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis).Unit
	local up = side:Cross(unit)
	local much = math.tan(math.rad(degrees)) * math.sqrt(far)
	local angle = turn * math.pi * 2
	return (unit + (side * math.cos(angle) + up * math.sin(angle)) * much).Unit
end

-- AIM ---------------------------------------------------------------------------

-- How far from the middle a target may be, in degrees, and still be hit.
Gunplay.ASSIST = { Touch = 7, Gamepad = 5, Mouse = 1.3 } :: { [Input]: number }

local function angle(a: Vector3, b: Vector3): number
	return math.deg(math.acos(math.clamp(a.Unit:Dot(b.Unit), -1, 1)))
end

-- Its weak spot, if that is on this side of it.
local function weakFrom(eye: Vector3, target: Target): Vector3?
	local weak = target.weak
	return if weak and (target.isWeakRound or (weak - target.at):Dot(eye - target.at) > 0) then weak else nil
end

-- The one the player means, by number, or nil. Near the middle counts for most,
-- and the one it was on before keeps a small lead, so it does not flutter
-- between two. A big one close by fills more of the screen, so its size counts.
-- `share` is less than 1 when aimed: whoever aims wants to do it themselves.
function Gunplay.choose(eye: Vector3, look: Vector3, targets: { Target }, input: Input, last: number?, share: number?): number?
	local best: number?, least = nil, math.huge
	for index, target in targets do
		local way = target.at - eye
		local far = way.Magnitude
		if far < 0.5 or far > Gunplay.RANGE then
			continue
		end
		local size = math.deg(math.atan(target.radius / far))
		local off = math.max(0, angle(way, look) - size)
		if target.shape then
			local _, past = target.shape(eye, look)
			off = past
		end
		-- A weak spot can stand out further than the rest is wide: whoever points at that
		-- means this one too.
		local weak = weakFrom(eye, target)
		if weak and (weak - eye).Magnitude > 0.5 then
			local wide = math.deg(math.atan((target.weakRadius or 0.5) / (weak - eye).Magnitude))
			off = math.min(off, math.max(0, angle(weak - eye, look) - wide))
		end
		if off > Gunplay.ASSIST[input] * (share or 1) then
			continue
		end
		local score = off + far * 0.01 - (if index == last then 1.2 else 0)
		if score < least then
			best, least = index, score
		end
	end
	return best
end

-- What a bullet along `way` from `eye` hits on this one: the weak spot, if that is
-- on this side of it, or the rest.
local EDGE = 0.35 -- a near miss by this much is a hit
function Gunplay.land(eye: Vector3, way: Vector3, target: Target): ("Weak" | "Body")?
	local unit = way.Unit
	local function off(at: Vector3): number
		local along = (at - eye):Dot(unit)
		return if along <= 0 then math.huge else (eye + unit * along - at).Magnitude
	end
	local weak = weakFrom(eye, target)
	if weak and off(weak) <= (target.weakRadius or 0.5) then
		return "Weak"
	end
	if target.shape then
		return if target.shape(eye, way) then "Body" else nil
	end
	return if off(target.at) <= target.radius + EDGE then "Body" else nil
end

-- THE BLAST ----------------------------------------------------------------------

local FULL_TO, SCRATCH_FROM, SCRATCH = 14, 50, 1
Gunplay.BLAST = 4 -- close up: what four bullets do
Gunplay.WEAK = 2 -- what a bullet in the weak spot counts for

-- What a blast does to something in the middle of it, this far away.
function Gunplay.blast(distance: number): number
	if distance > Gunplay.GUNS.Shotgun.range then
		return 0
	end
	local t = math.clamp((distance - FULL_TO) / (SCRATCH_FROM - FULL_TO), 0, 1)
	return Gunplay.BLAST + (SCRATCH - Gunplay.BLAST) * t
end

-- And to one target, wherever it is in the cone. `slack` is in studs, for the
-- server, which sees it a moment later.
function Gunplay.spray(eye: Vector3, way: Vector3, target: Target, slack: number?): number
	local to = target.at - eye
	local far = to.Magnitude
	if far < 0.5 then
		return Gunplay.BLAST
	end
	local size = math.deg(math.atan((target.radius + (slack or 0)) / far))
	local off = math.max(0, angle(way, to) - size)
	local cone = Gunplay.GUNS.Shotgun.cone
	return if off > cone then 0 elseif off > cone / 2 then Gunplay.blast(far) * 0.6 else Gunplay.blast(far)
end

-- Where the shot flies, for the eye only: one in the middle, a ring round it.
Gunplay.PELLETS = 8
function Gunplay.pellet(way: Vector3, index: number, roll: number): Vector3
	local cone = Gunplay.GUNS.Shotgun.cone
	if index <= 1 then
		return way.Unit
	end
	local ring = if index % 2 == 0 then 0.5 else 0.95
	return Gunplay.spread(way, cone * ring, ((index - 2) + roll * 0.7) / (Gunplay.PELLETS - 1), 1)
end

-- THE CLIP -----------------------------------------------------------------------

function Gunplay.newClip(gun: Gun): Clip
	return { gun = gun, left = gun.clip, spare = gun.spare or math.huge, readyAt = 0, isReloading = false, fullAt = 0 }
end

-- Call before anything else each frame. "Full" at the moment it is full again,
-- "Shell" each time one more goes in.
function Gunplay.refill(clip: Clip, clock: number): ("Full" | "Shell")?
	if not clip.isReloading or clock < clip.fullAt then
		return nil
	elseif clip.gun.isByShell and clip.left + 1 < clip.gun.clip and clip.spare > 1 then
		clip.left += 1
		clip.spare -= 1
		clip.fullAt = clock + clip.gun.reload
		return "Shell"
	end
	clip.isReloading = false
	local more = math.min(if clip.gun.isByShell then 1 else clip.gun.clip - clip.left, clip.spare)
	clip.left += more
	clip.spare -= more
	return "Full"
end

-- At the armory (server/Armory.luau): all of it, at once.
function Gunplay.fill(clip: Clip)
	clip.left, clip.spare, clip.isReloading = clip.gun.clip, clip.gun.spare or math.huge, false
end

-- All that somebody can carry for it.
function Gunplay.carries(gun: Gun): number
	return gun.clip + (gun.spare or math.huge)
end

-- True if it starts now.
function Gunplay.reload(clip: Clip, clock: number): boolean
	if clip.isReloading or clip.left >= clip.gun.clip or clip.spare <= 0 then
		return false
	end
	clip.isReloading = true
	-- Not before the last shot is over with.
	clip.fullAt = math.max(clock, clip.readyAt) + (if clip.left <= 0 then clip.gun.emptyReload else clip.gun.reload)
	return true
end

-- Stops filling it, for whatever takes the gun out of the hand.
function Gunplay.stopReload(clip: Clip)
	clip.isReloading = false
end

-- True if a shot goes off now. An empty one reloads by itself: nobody has to go
-- looking for a button in a fight. A shell that is on its way in does not keep
-- the others from being fired.
function Gunplay.shoot(clip: Clip, clock: number, isHeld: boolean?): boolean
	if clock < clip.readyAt + (if isHeld then clip.gun.heldGap - clip.gun.gap else 0) or clip.left <= 0 then
		return false
	elseif clip.isReloading then
		if not clip.gun.isByShell then
			return false
		end
		clip.isReloading = false
	end
	clip.left -= 1
	clip.readyAt = clock + clip.gun.gap
	if clip.left <= 0 then
		Gunplay.reload(clip, clock)
	end
	return true
end

-- How far along the reload is, 0 to 1, for the picture of it.
function Gunplay.reloaded(clip: Clip, clock: number): number
	if not clip.isReloading then
		return 1
	end
	local long = if clip.left <= 0 then clip.gun.emptyReload else clip.gun.reload
	return math.clamp(1 - (clip.fullAt - clock) / long, 0, 1)
end

-- THE SERVER'S CHECKS --------------------------------------------------------------

local SLACK = 4.5 -- studs a target may be off, for the assist and the lag
-- The camera is behind and above the body, and never further than this: on foot,
-- and in the car or the truck (client/TruckControls.luau).
local EYE_REACH, EYE_REACH_RIDING = 22, 36
local WALL = 7 -- anything wider than this both ways stops a shot

Gunplay.SLACK = SLACK

function Gunplay.newRate(gun: Gun, clock: number): Rate
	return { tokens = gun.burst, at = clock }
end

-- One shot from somebody. False if they come faster than the gun can fire.
function Gunplay.allow(rate: Rate, gun: Gun, clock: number): boolean
	rate.tokens = math.min(gun.burst, rate.tokens + math.max(0, clock - rate.at) / gun.gap * 1.08)
	rate.at = clock
	if rate.tokens < 1 then
		return false
	end
	rate.tokens -= 1
	return true
end

-- AT THE WHEEL. With nobody beside them a driver has one hand for the sidearm: slower, and
-- never down the sights. With a passenger it is the passenger's job.
Gunplay.WHEEL_GAP = 0.36 -- seconds between two shots
-- Thumbs that drive cannot aim as well. The gun goes for what is nearest to the middle of the
-- view, as wide as this, and about every other shot goes past it.
Gunplay.WHEEL_HELP = 32 -- degrees
Gunplay.WHEEL_MISS = 0.45
-- A shot that goes past: `roll` and `turn` are 0 to 1.
function Gunplay.past(eye: Vector3, target: Target, roll: number, turn: number): Vector3
	local to = target.at - eye
	local way = CFrame.lookAt(eye, target.at)
	local off = target.radius + 1 + 2.5 * roll
	local a = turn * math.pi * 2
	return (to + way.RightVector * math.cos(a) * off + way.UpVector * math.sin(a) * off).Unit
end
function Gunplay.isAtWheel(seat: BasePart?): boolean
	return seat ~= nil and seat:IsA("VehicleSeat")
end
-- What comes out in a seat. The wheel leaves one hand, so that is the sidearm; a passenger has
-- both, for the rifle, as long as it is on them and has rounds.
function Gunplay.fromSeat(seat: BasePart?, rifleRounds: number): Kind
	return if rifleRounds > 0 and not Gunplay.isAtWheel(seat) then "Rifle" else "Sidearm"
end
function Gunplay.hasHandFree(seat: BasePart): boolean
	local car: Instance? = seat.Parent
	while car do
		local beside = car:GetAttribute("PassengerId")
		if beside ~= nil then
			return beside == 0
		end
		car = car.Parent
	end
	return false -- the truck: no
end

function Gunplay.isNumber(v: Vector3): boolean
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
end

-- Whether a shot along `way` from `eye` can have hit something that is now at
-- `at`, moving at `speed`. `lag` is how old the shot is, in seconds. `ride` is how
-- fast the shooter's own seat moves, or nil for somebody on foot.
function Gunplay.isHit(body: Vector3, eye: Vector3, way: Vector3, at: Vector3, radius: number, speed: number, lag: number, ride: number?): boolean
	if not Gunplay.isNumber(eye) or not Gunplay.isNumber(way) or way.Magnitude < 0.5 then
		return false
	end
	local late = math.clamp(lag, 0, 0.4)
	-- The server's car is ahead of the one its passenger sees.
	local reach = if ride then EYE_REACH_RIDING + ride * late else EYE_REACH
	if (eye - body).Magnitude > reach or (at - body).Magnitude > Gunplay.RANGE + 10 then
		return false
	end
	local unit = way.Unit
	local along = (at - eye):Dot(unit)
	if along < 0 then
		return false
	end
	local off = (eye + unit * along - at).Magnitude
	-- The help a thumb gets is an angle, so it is worth more studs further out.
	local help = along * math.tan(math.rad(Gunplay.ASSIST.Touch))
	return off <= radius + SLACK + help + (speed + (ride or 0)) * late
end

-- Desks, chairs and pipes do not stop a shot. Walls, roofs and floors do.
function Gunplay.isWall(size: Vector3, transparency: number): boolean
	local x, y, z = size.X, size.Y, size.Z
	local middle = x + y + z - math.max(x, y, z) - math.min(x, y, z)
	return middle > WALL and transparency < 0.9
end

-- WHAT A HIT SOUNDS LIKE --------------------------------------------------------------

-- Each hit on the same one is a little higher. `health` is what it has left, 0 to 1.
function Gunplay.pitch(health: number): number
	return 1 + 0.35 * (1 - math.clamp(health, 0, 1))
end

return Gunplay
