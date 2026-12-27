--!strict
-- EON's walkers, in numbers: machines that come up the road, break what is on the front
-- of the base, and then go in at the garage. server/Raid.luau moves them by this and
-- client/Walkers.luau draws them.
--
--   THE JOB      each goes for a power box on the front wall and pries at it. A box that
--                gives costs the base. Then it walks in and goes for the motor of the garage door
--   THE TURRET   on its shoulder, so the hands are free: it works and shoots at once. A
--                thin red line follows you, stands still, and then it fires along it, as
--                the drones do (NestRules.luau). Shoot the turret off and it can only hit
--                with its hands, and comes after whoever is near
--   THE HEAVY    a bigger, darker one, from the second day on or with a crew. Its plates turn
--                half of every shot that is not in the turret or the eye, it fires twice, and
--                hits harder. It is too tall for the garage, so it holds the yard
--   THE MAST     on the roof, with a red line up from it. That is what steers them. Smash
--                it and all of them hang limp for a while, and take twice as much. Then
--                EON puts up another, somewhere else on the roof
--   OURS         two white ones by the garage door. Their line is blue, they shoot at the
--                walkers, and get shot at. One that is down gets up again after the raid
--
-- No `game` in here, so tests_pure/raid.spec.luau can check it all.

export type JobName = "WEST" | "EAST" | "DOORS"
export type Job = {
	name: JobName,
	title: string,
	at: Vector3, -- what is being broken
	stand: Vector3, -- where a walker stands for it, on the floor
	way: { Vector3 }, -- there, from the corner of the yard on that side
	seconds: number, -- of prying by one of them
	damage: number, -- to the base, once it gives
}

local CrewScale = require("./CrewScale")

local RaidRules = {}

local V = Vector3.new

-- THE WAY -------------------------------------------------------------------------

RaidRules.MIDDLE = 5 -- the middle of a walker over the floor
RaidRules.BODY = V(4, 6, 2.2) -- what a shot can hit
RaidRules.TURRET = CFrame.new(2, 3.75, -0.1) -- from the middle, on the right shoulder
RaidRules.EYE = CFrame.new(0, 3.05, -1.75)

-- The heavy one stands this much taller. `place` is from the middle of a usual one, and
-- both have their middle at the same height, so what is up on it is further up.
RaidRules.HEAVY = { TALL = 1.4, HITS = 5, TURRET = 20, PLATES = 0.4, BLOW = 42, SHOTS = 2, FOLLOW = 0.55 }
function RaidRules.onBody(place: CFrame, isHeavy: boolean?, isQuick: boolean?): CFrame
	local tall = if isHeavy then RaidRules.HEAVY.TALL elseif isQuick then RaidRules.QUICK.TALL else 1
	if tall == 1 then
		return place
	end
	local up = V(0, RaidRules.MIDDLE, 0)
	return place.Rotation + ((place.Position + up) * tall - up)
end
-- The runner: small, and gone with a few shots, but it is faster than you run (Samuel, Dec 26).
RaidRules.QUICK = { TALL = 0.76, HITS = 0.45, PACE = 2, BLOW = 16 }
RaidRules.SPEED = 9
RaidRules.CHASE = 13 -- as fast as people walk. They run at 24
RaidRules.APART = 5 -- two of them never closer than this

-- Up the road, from both sides, where the lamps do not reach.
RaidRules.FROM = { V(-112, 0, 73), V(122, 0, 73) }

RaidRules.JOBS = {
	WEST = { name = "WEST", title = "THE WEST BOX", at = V(-18.6, 4.4, 35.4), stand = V(-18.6, 0, 38.6), way = { V(-6.5, 0, 71), V(-6.5, 0, 41.5), V(-13, 0, 41.2) }, seconds = 15, damage = 7 },
	EAST = { name = "EAST", title = "THE EAST BOX", at = V(18.6, 4.4, 35.4), stand = V(18.6, 0, 38.6), way = { V(6.5, 0, 71), V(6.5, 0, 41.5), V(13, 0, 41.2) }, seconds = 15, damage = 7 },
	-- Beside the garage door, on the inside.
	DOORS = { name = "DOORS", title = "THE DOOR MOTOR", at = V(11.4, 4.4, 33), stand = V(11.4, 0, 29.4), way = { V(0, 0, 43.5), V(0, 0, 29.4) }, seconds = 16, damage = 9 },
} :: { [string]: Job }

-- The way from where it is to the job, points on the floor. `side` is -1 or 1. `slot`
-- keeps those at one job from standing in one another: three side by side, and in
-- the garage the next three behind them.
function RaidRules.route(job: Job, isOnRoad: boolean, slot: number): { Vector3 }
	local list = {}
	if isOnRoad or job.name == "DOORS" then
		for _, point in job.way do
			table.insert(list, point)
		end
	end
	local place = (slot - 1) % 3
	-- The third at a box stands on its other side: past the second there are crates.
	local aside = (if place == 2 and job.name ~= "DOORS" then -1 else place) * RaidRules.APART
	local back = (slot - 1) // 3 * RaidRules.APART * (if job.name == "DOORS" then -1 else 1)
	-- Away from the garage outside, and back towards it inside.
	local out = if job.name == "DOORS" then -1 else math.sign(job.stand.X)
	table.insert(list, job.stand + V(out * aside, 0, back + (if aside ~= 0 then 0.6 else 0)))
	return list
end

-- And out again, when it is over.
function RaidRules.leave(at: Vector3, side: number): { Vector3 }
	local list = {}
	if at.Z < 35 then
		table.insert(list, V(0, 0, 29.4))
		table.insert(list, V(0, 0, 43.5))
	end
	-- Between the two parked cars' places.
	local lane = if side < 0 then -6.5 else 6.5
	table.insert(list, V(lane, 0, 41.5))
	table.insert(list, V(lane, 0, 71))
	table.insert(list, RaidRules.FROM[if side < 0 then 1 else 2])
	return list
end

-- One step towards a point on the floor. True once it is there.
function RaidRules.walk(at: Vector3, to: Vector3, studs: number): (Vector3, boolean)
	local way = V(to.X - at.X, 0, to.Z - at.Z)
	if way.Magnitude <= math.max(studs, 0.05) then
		return V(to.X, at.Y, to.Z), true
	end
	return at + way.Unit * studs, false
end

-- Where one that comes after somebody may go: the front yard, clear of the wall, and not
-- off down the road. Inside it stays by its job.
function RaidRules.mayStand(at: Vector3, isInside: boolean): boolean
	if isInside then
		local stand = RaidRules.JOBS.DOORS.stand
		return V(at.X - stand.X, 0, at.Z - stand.Z).Magnitude < 12 and at.Z < 31.5
	end
	return at.X > -66 and at.X < 92 and at.Z > 37.5 and at.Z < 100
end

-- HOW MANY ------------------------------------------------------------------------

RaidRules.SECONDS = 85 -- then what is left of them goes home
RaidRules.LEAVE_SECONDS = 14
RaidRules.STAGGER = 3.5 -- between two of them

RaidRules.MOST = 10
RaidRules.INSIDE = 6 -- places at the motor. The others are heavy ones, that stay out

-- Samuel, Dec 25: "I think we need more bots and stronger bots". One more from the second
-- day on.
local COUNT = { 3, 4, 5, 6, 7, 7, 8, 8, 9, 9, 10, 10 }
function RaidRules.count(crew: number, isEasy: boolean?, day: number?): number
	local count = CrewScale.pick(COUNT, crew)
	if isEasy then
		return math.clamp(count - 1, 3, RaidRules.INSIDE + 1)
	end
	return math.min(RaidRules.MOST, count + (if (day or 1) >= 2 then 1 else 0))
end

-- How many of those are heavy ones. They come last.
function RaidRules.heavies(crew: number, isEasy: boolean?, day: number?): number
	-- One on the first day too: what only comes later is never seen.
	if isEasy then
		return 1
	elseif crew >= 5 then
		return if crew >= 9 then 4 elseif crew >= 7 then 3 else 2
	end
	return if crew >= 2 or (day or 1) >= 2 then 1 else 0
end

-- Which job each is sent to first: turn and turn about, so both sides are under attack.
function RaidRules.first(slot: number): JobName
	return if slot % 2 == 1 then "WEST" else "EAST"
end

-- And after that one gave: inside.
RaidRules.LAST = "DOORS" :: JobName

-- WHAT THEY TAKE ------------------------------------------------------------------

RaidRules.TURRET_HITS = 8 -- shots in the turret, and it flies off
RaidRules.TURRET_BLAST = 3 -- a blast this hard tears at it as well, wherever it lands
RaidRules.LIMP_TIMES = 2 -- while they hang limp
RaidRules.RAM_SPEED = 32 -- studs a second: this fast and the car goes through one
RaidRules.RAM_REACH = 7.5
RaidRules.ON_BONNET = 0.75 -- its soles over the top of the chassis block, when it hangs on

-- Samuel, Dec 26: "Every single AI should be hard to take down", and "make sure the large ai
-- bot is really hard to take down". A large one takes about three magazines from the rifle in its eye,
-- and most of what somebody carries anywhere else.
function RaidRules.hits(crew: number, day: number?, isHeavy: boolean?): number
	local hits = math.round(30 * CrewScale.tough(crew)) + 7 * (math.clamp(day or 1, 1, 3) - 1)
	return if isHeavy then math.ceil(hits * RaidRules.HEAVY.HITS) else hits
end

-- They mend themselves, slowly (Samuel, Dec 26: "Do bots have slow regen? they probably need
-- it"). Left alone this long they win back this share of it all a second. A gun shot off
-- stays off.
RaidRules.MEND_AFTER, RaidRules.MENDS = 8, 0.015

export type Hull = { left: number, most: number, turret: number, isHeavy: boolean, calm: number? }

-- Gives back whether it won something back.
function RaidRules.mend(hull: Hull, dt: number): boolean
	if hull.left <= 0 or hull.left >= hull.most then
		return false
	end
	local calm = (hull.calm or 0) + dt
	hull.calm = calm
	if calm < RaidRules.MEND_AFTER then
		return false
	end
	hull.left = math.min(hull.most, hull.left + hull.most * RaidRules.MENDS * dt)
	return true
end

function RaidRules.newHull(crew: number, day: number?, isHeavy: boolean?): Hull
	local hits = RaidRules.hits(crew, day, isHeavy)
	return { left = hits, most = hits, turret = if isHeavy then RaidRules.HEAVY.TURRET else RaidRules.TURRET_HITS, isHeavy = isHeavy == true }
end

-- Samuel, Dec 26: "Shooting Armor should do significantly less damage." An ordinary one has it
-- too, everywhere but in these: its waist, its elbows and its knees. Studs from the ground under
-- it, right, up and back, and how wide. A runner is too light to carry any.
RaidRules.ARMOR = 0.5
RaidRules.SOFT = { { 0, 5.7, 0, 1.1 }, { 1.95, 5.9, -0.3, 0.9 }, { -1.95, 5.9, -0.3, 0.9 }, { 0.75, 2.9, -0.3, 0.95 }, { -0.75, 2.9, -0.3, 0.95 } }

export type Zone = "Armor" | "Soft"

-- What a shot from `eye` along `way` meets, both as the walker sees them (from the ground under
-- it, -z is where it looks), and the place if it is one of those.
function RaidRules.zone(eye: Vector3, way: Vector3, isHeavy: boolean?): (Zone, Vector3?)
	local tall = if isHeavy then RaidRules.HEAVY.TALL else 1
	local unit = way.Unit
	local best: Vector3?, least = nil, 1
	for _, soft in RaidRules.SOFT do
		local place = Vector3.new(soft[1], soft[2], soft[3]) * tall
		local along = (place - eye):Dot(unit)
		local off = (eye + unit * along - place).Magnitude / (soft[4] * tall)
		if along > 0 and off < least then
			best, least = place, off
		end
	end
	return if best then "Soft" else "Armor", best
end

-- One hit. Gives back whether it is down, and whether that took the turret off. `zone` is for
-- what a person shot at it.
function RaidRules.hit(hull: Hull, much: number, isWeak: boolean, isLimp: boolean, zone: Zone?): (boolean, boolean)
	if hull.left <= 0 then
		return true, false
	end
	hull.calm = 0
	local isOff = false
	if hull.turret > 0 then
		hull.turret -= if much >= RaidRules.TURRET_BLAST then 3 elseif isWeak then 1 else 0
		isOff = hull.turret <= 0
	end
	-- Hanging limp its plates stand open.
	local isPlated = (hull.isHeavy or zone == "Armor") and zone ~= "Soft" and not isWeak and not isLimp and much < RaidRules.TURRET_BLAST
	local plates = if hull.isHeavy then RaidRules.HEAVY.PLATES else RaidRules.ARMOR
	hull.left = math.max(0, hull.left - much * (if isLimp then RaidRules.LIMP_TIMES elseif isPlated then plates else 1))
	return hull.left <= 0, isOff
end

-- WITH ITS HANDS ------------------------------------------------------------------

RaidRules.ANGRY = 30 -- without a turret it comes after whoever is this near
RaidRules.REACH = 6.5
RaidRules.WIND = 0.55 -- it lifts both arms before it hits: time to step back
RaidRules.TURNS = 0.75 -- seconds between two swings at the same person, however many are around
-- One of them needs five seconds for somebody, the first swing to the fourth blow
-- (Samuel, Dec 26). Two or more need about three.
RaidRules.BLOW_REST = 0.9
RaidRules.BLOW = 26 -- of somebody's hundred
RaidRules.THROW = 46

-- AT THE HIDEOUTS (HoldOut.luau) ----------------------------------------------------

-- There it has no gun, only its hands, and comes for whoever is nearest.
RaidRules.HUNT_FROM = 2 -- from this wave on
RaidRules.HUNT_EVERY = 2
RaidRules.HUNT_FEEL = 3.2 -- it feels this far ahead for what is in the way
-- And tries to get round it: degrees to one side, and only when all of that is shut to
-- the other. Turn and turn about, it stood before a wall and stepped to and fro.
RaidRules.HUNT_TURNS = { 0, 35, 70, 105, 140, -35, -70, -105, -140 }

function RaidRules.isHunt(wave: number): boolean
	return wave >= RaidRules.HUNT_FROM and (wave - RaidRules.HUNT_FROM) % RaidRules.HUNT_EVERY == 0
end

-- At the station once it knows, and at the depot once the hauler stands: not alone on
-- the first day out. Seconds until it is there.
RaidRules.HUNT_AFTER = 5
RaidRules.HUNT_REACH = 60 -- studs from the middle that it goes
-- With nobody who can see it for this long it gives up and is gone. No plug comes out while
-- one stands, so one that is stuck behind something must not stand there for good.
RaidRules.HUNT_LOST = 20
RaidRules.HUNT_AT = { Vector3.new(-34, 0, -32), Vector3.new(34, 0, -32) } -- in the machine's own space

function RaidRules.isHunted(level: number, crew: number): boolean
	return level >= 1 or crew >= 2
end

-- At once.
function RaidRules.hunters(crew: number, level: number?): number
	local more = level or 0
	if crew <= 1 then
		return if more >= 2 then 2 else 1
	end
	return (if crew >= 7 then 4 elseif crew >= 4 then 3 else 2) + (if more >= 1 then 1 else 0)
end

-- The first one there is a heavy one, once EON has moved twice.
function RaidRules.isHeavyHunt(level: number?): boolean
	return (level or 0) >= 2
end

-- THE MAST ------------------------------------------------------------------------

RaidRules.LIMP = 14 -- seconds they hang there
RaidRules.MAST_HITS = 5 -- presses, or shots from up there
RaidRules.MAST_GAP = 0.28 -- between two presses that count
RaidRules.MAST_UP = 6 -- after the first of them comes
RaidRules.MAST_AGAIN = 24 -- after one is smashed

-- On the deck, off the painted way and clear of what stands there (RoofDecor.luau). Low
-- enough that the wall round the roof hides it: it has to be done up there.
RaidRules.MASTS = { V(-20, 27, 6), V(-6, 27, 22), V(30, 27, 4), V(6, 27, -24) }
RaidRules.MAST_TALL = 3.4

function RaidRules.mastAt(turn: number, roll: number): Vector3
	-- Another place than the one before.
	return RaidRules.MASTS[(math.floor(roll * #RaidRules.MASTS) + turn - 1) % #RaidRules.MASTS + 1]
end

-- OURS ----------------------------------------------------------------------------

RaidRules.POSTS = { V(-9.5, 0, 37.6), V(9.5, 0, 37.6) }
RaidRules.OUR_REST = 5 -- between two shots of one of ours: two of them need 20 seconds for one, nearly as long as it needs
RaidRules.OUR_MUCH = 2 -- they help. They do not do it for you
RaidRules.OUR_HITS = 4 -- and then it sits down
RaidRules.OUR_RANGE = 55
RaidRules.BACK_UP = 12 -- after the raid

-- One of them can be taken along (server/Escort.luau). One at a time: the other stays by
-- the boxes. EON can still get into it, right behind whoever it follows.
RaidRules.ESCORT = {
	GAP = 7, -- it stops this far from them
	GO = 10, -- and starts again
	QUICK = 1.5, -- times CHASE: slower than somebody who runs
	RANGE = 45,
	REST = 3.2, -- between two shots
	LEVEL = 9, -- a floor above or below them it waits
	LOST = 20, -- seconds of that, or of somebody who left the base, and it goes home
	RADIUS = 80,
}

-- Whether it walks now. `isWalking`: it did a moment ago.
function RaidRules.escortGoes(away: number, up: number, isWalking: boolean): boolean
	return math.abs(up) < RaidRules.ESCORT.LEVEL and away > (if isWalking then RaidRules.ESCORT.GAP else RaidRules.ESCORT.GO)
end

return RaidRules
