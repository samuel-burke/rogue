--!strict
-- The crew's own drone: a white one on a stand outside the garage. Whoever is at the stand
-- flies it, over the yard or out to the car on a strike, and shoots. Rules and numbers
-- only, no `game`: server/Kite.luau runs them, client/Kite.luau is the picture it sends.
--
--   BATTERY   it lasts for so long, less at full throttle, and loads again on the stand.
--             Empty, it falls
--   HULL      what it hits shoots back. A red line is drawn to where it was going, and half
--             a second later the shot comes: whoever turns away in time is not hit
--   DECOY     hits on the helicopter bring it after the drone instead of the car
--   GRAB      from the second day on, while EON has RADAR and somebody is out on a strike,
--             it takes hold of the stick now and then. It can be flown against
--
-- Left alone up there it comes home by itself.

local Gunplay = require("./Gunplay")

export type Mood = "Rest" | "Up" | "Home" | "Wreck"
export type Kite = { mood: Mood, battery: number, hull: number, since: number }
export type Foe = { till: number, nextAt: number, fireAt: number, aim: Vector3?, isHeli: boolean }

local KiteRules = {}

-- NUMBERS ---------------------------------------------------------------------------------

KiteRules.PAD = Vector3.new(29, 0, 44) -- on the apron, right of the garage as you come out
KiteRules.SEAT = 1.62 -- its middle, on the stand
KiteRules.DESK = Vector3.new(0, 3.4, -3.1) -- the stick, from the foot of the stand
KiteRules.STAY = 11 -- studs from the stand, and the link holds

KiteRules.SPEED, KiteRules.BOOST = 105, 165 -- the car does 120 and 185
KiteRules.ANSWERS = 3.4 -- how fast it takes up a new way
KiteRules.LOW, KiteRules.HIGH = -13, 116
KiteRules.PITCH = 80 -- degrees up and down

KiteRules.LASTS = 85 -- seconds in the air
KiteRules.BOOST_COSTS = 2.4
KiteRules.LOADS = 26 -- seconds from empty to full
KiteRules.NEEDS = 0.2 -- to take it up
KiteRules.HULL = 100
KiteRules.WRECK = 38 -- seconds until the next one stands there

KiteRules.GUN = {
	kind = "Sidearm", clip = 30, gap = 0.16, heldGap = 0.16, reload = 1.8, emptyReload = 2.1, isByShell = false, range = 170,
	kickUp = 0, kickSide = 0, bloomEach = 0.12, bloomMost = 1.1, bloomBack = 1.6, cone = 0, view = 48, walk = 0, burst = 5,
} :: Gunplay.Gun

-- What shoots back.
KiteRules.REMEMBERS = 5 -- seconds after it was hit
KiteRules.WARNS = 0.55 -- seconds of the red line
KiteRules.WAITS = { 1.2, 2 }
KiteRules.SHOTS_REACH = 150
KiteRules.WIDE = 7 -- this near to where the line ends is a hit
KiteRules.HARM, KiteRules.HARM_HELI = 13, 24
KiteRules.MOST_FOES = 3
KiteRules.DECOY = 3 -- seconds that a hit keeps the helicopter's ear on it
-- So many hits, no two further apart than that, and it lets go of the car for so long.
KiteRules.STINGS, KiteRules.STING_GAP = 5, 1.4
KiteRules.TURNS_FOR, KiteRules.TURNS_AGAIN = 5, 14

KiteRules.GRABS_FROM = 2 -- the day
KiteRules.GRAB_EVERY = { 13, 22 }
KiteRules.GRAB_LASTS = 2.2
KiteRules.GRAB_PULL = 72

-- FLYING ----------------------------------------------------------------------------------

local function clamp(v: Vector3, most: number): Vector3
	return if v.Magnitude > most then v.Unit * most else v
end

-- `push` is where the pilot wants to go, up to 1 long.
function KiteRules.steer(velocity: Vector3, push: Vector3, isBoost: boolean, dt: number, pull: Vector3?): Vector3
	local wanted = clamp(push, 1) * (if isBoost then KiteRules.BOOST else KiteRules.SPEED) + (pull or Vector3.zero)
	return velocity:Lerp(wanted, 1 - math.exp(-KiteRules.ANSWERS * dt))
end

-- Inside the country, and not under the ground or over the clouds.
function KiteRules.inside(at: Vector3, low: Vector3, high: Vector3): Vector3
	return Vector3.new(
		math.clamp(at.X, low.X, high.X),
		math.clamp(at.Y, KiteRules.LOW, KiteRules.HIGH),
		math.clamp(at.Z, low.Z, high.Z)
	)
end

-- What the server makes of where a client says it is: never further than it can fly.
function KiteRules.follow(last: Vector3, wanted: Vector3, dt: number): Vector3
	return last + clamp(wanted - last, (KiteRules.BOOST + KiteRules.GRAB_PULL) * 1.25 * dt + 5)
end

-- The way home by itself: up, across, and down on to the stand. True once it is there.
local CRUISE, HOMING = 62, 78
function KiteRules.home(at: Vector3, seat: Vector3, dt: number): (Vector3, boolean)
	local across = (seat - at) * Vector3.new(1, 0, 1)
	local step = HOMING * dt
	if across.Magnitude <= 1.5 then
		local down = seat.Y - at.Y
		if math.abs(down) <= math.max(0.3, step * 0.35) then
			return seat, true
		end
		-- Slower for the last of it.
		return Vector3.new(seat.X, at.Y + math.sign(down) * math.min(math.abs(down), math.min(step, step * (0.16 + math.abs(down) / 20))), seat.Z), false
	end
	local height = math.min(CRUISE, seat.Y + 8 + across.Magnitude * 0.6)
	local up = math.clamp(height - at.Y, -step, step)
	-- Not through a roof: first up, then across.
	local share = if at.Y < height - 12 then 0.25 else 1
	return at + clamp(across, step * share) + Vector3.new(0, up, 0), false
end

-- WHAT IT HAS LEFT ------------------------------------------------------------------------

function KiteRules.new(): Kite
	return { mood = "Rest", battery = 1, hull = KiteRules.HULL, since = 0 }
end

function KiteRules.mayFly(kite: Kite): boolean
	return (kite.mood == "Rest" or kite.mood == "Home") and kite.battery >= KiteRules.NEEDS
end

-- "Down" as it falls, "New" when there is one on the stand again.
function KiteRules.step(kite: Kite, clock: number, dt: number, isBoost: boolean): ("Down" | "New")?
	if kite.mood == "Up" or kite.mood == "Home" then
		-- By itself it takes it easy, and always gets home.
		local cost = if kite.mood == "Home" then 0 elseif isBoost then KiteRules.BOOST_COSTS else 1
		kite.battery = math.max(0, kite.battery - cost * dt / KiteRules.LASTS)
		if kite.battery <= 0 and kite.mood == "Up" then
			return KiteRules.down(kite, clock)
		end
	elseif kite.mood == "Rest" then
		kite.battery = math.min(1, kite.battery + dt / KiteRules.LOADS)
		kite.hull = math.min(KiteRules.HULL, kite.hull + KiteRules.HULL * dt / KiteRules.LOADS)
	elseif clock - kite.since >= KiteRules.WRECK then
		kite.mood, kite.battery, kite.hull = "Rest", 1, KiteRules.HULL
		return "New"
	end
	return nil
end

function KiteRules.down(kite: Kite, clock: number): "Down"
	kite.mood, kite.since, kite.battery, kite.hull = "Wreck", clock, 0, 0
	return "Down"
end

function KiteRules.hurt(kite: Kite, amount: number, clock: number): "Down"?
	if kite.mood ~= "Up" then
		return nil
	end
	kite.hull = math.max(0, kite.hull - amount)
	return if kite.hull <= 0 then KiteRules.down(kite, clock) else nil
end

export type Sting = { count: number, at: number, againAt: number }
function KiteRules.newSting(): Sting
	return { count = 0, at = -math.huge, againAt = -math.huge }
end

-- One more hit on the helicopter. True: now it turns on the drone.
function KiteRules.sting(sting: Sting, clock: number): boolean
	sting.count = if clock - sting.at > KiteRules.STING_GAP then 1 else sting.count + 1
	sting.at = clock
	return sting.count >= KiteRules.STINGS and clock >= sting.againAt
end

function KiteRules.turned(sting: Sting, clock: number)
	sting.count, sting.againAt = 0, clock + KiteRules.TURNS_AGAIN
end

-- WHAT SHOOTS BACK ------------------------------------------------------------------------

function KiteRules.anger(foe: Foe?, clock: number, isHeli: boolean): Foe
	if foe then
		foe.till = clock + KiteRules.REMEMBERS
		return foe
	end
	return { till = clock + KiteRules.REMEMBERS, nextAt = clock + 0.7, fireAt = math.huge, aim = nil, isHeli = isHeli }
end

-- "Aim": the line is there now, at `foe.aim`. "Miss" and "Hit": the shot. "Over": it has
-- forgotten about it.
function KiteRules.answer(foe: Foe, clock: number, from: Vector3, at: Vector3, velocity: Vector3, isClear: boolean, roll: number): ("Aim" | "Miss" | "Hit" | "Over")?
	local aim = foe.aim
	if aim then
		if clock < foe.fireAt then
			return nil
		end
		foe.aim, foe.fireAt = nil, math.huge
		foe.nextAt = clock + KiteRules.WAITS[1] + (KiteRules.WAITS[2] - KiteRules.WAITS[1]) * roll
		return if (at - aim).Magnitude <= KiteRules.WIDE then "Hit" else "Miss"
	elseif clock >= foe.till then
		return "Over"
	elseif clock >= foe.nextAt and isClear and (at - from).Magnitude <= KiteRules.SHOTS_REACH then
		-- Where it will be if nothing is done about it.
		foe.aim = at + velocity * KiteRules.WARNS
		foe.fireAt = clock + KiteRules.WARNS
		return "Aim"
	end
	return nil
end

return KiteRules
