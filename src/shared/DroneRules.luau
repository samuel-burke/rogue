--!strict
-- EON's drones, all of them outside: nothing here ever comes in.
--
--   BOMBERS  a convoy of them comes out of the dark and flies straight over the base,
--            one behind the other. Each lets a bomb go as it passes. Shoot enough of them
--            down and the rest turn back. Nothing of it ever waits. (Samuel, Dec 25)
--            In Dead air it is one, straight at the tower, and it dives into it
--   SPY      hangs in front of the garage, or follows whoever is outside. While
--            it can see somebody EON knows what the crew is up to, and its next
--            strike comes sooner. Break its line of sight, or shoot it down
--
-- server/Drones.luau flies them by these numbers.
--
-- No `game` in here, so tests_pure/drones.spec.luau can check it all.

export type Phase = "In" | "Aim" | "Dive" | "Gone"
export type TargetName = "POWER" | "DISH" | "DOOR" | "TOWER"
export type Target = {
	name: TargetName,
	title: string, -- for the marker
	at: Vector3, -- where it hits
	hold: Vector3, -- where it lines up, in view of the yard
}
export type Watch = { level: number, isOn: boolean, seconds: number }

local CrewScale = require("./CrewScale")

local DroneRules = {}

-- THE BOMBER --------------------------------------------------------------------

DroneRules.BOMBER_SHOTS = 12 -- more, and one person alone has no time for two of them; its bomb counts double (shared/Gunplay.luau)
DroneRules.LOCKS = 4 -- so long before it dives its line is on
DroneRules.ALL_DAMAGE = 16 -- percent of the base, when every one of them gets through
DroneRules.BLAST_REACH = 18 -- people this near are thrown
DroneRules.IN_SECONDS = 4.5
DroneRules.DIVE_SECONDS = 1.7

-- The hold points are over the front yard, where anybody at the garage door can
-- see and hit them. The roof is 27 up, its wall 31.
DroneRules.TARGETS = {
	{ name = "POWER", title = "THE POWER LINE", at = Vector3.new(20, 5, -46), hold = Vector3.new(27, 40, 52) },
	{ name = "DISH", title = "THE DISH", at = Vector3.new(-6, 39, -8), hold = Vector3.new(-22, 36, 60) },
	{ name = "DOOR", title = "THE GARAGE", at = Vector3.new(0, 6, 37), hold = Vector3.new(4, 24, 78) },
} :: { Target }

-- Only in Dead air (server/DeadAir.luau): the comms tower's mast, over the heads of
-- whoever works at its foot, and lined up from the side they stand on.
DroneRules.TOWER = { name = "TOWER", title = "THE TOWER", at = Vector3.new(78, 22, 135), hold = Vector3.new(38, 30, 128) } :: Target

-- Where they come from: out of the dark, past the road.
DroneRules.FROM = { Vector3.new(-70, 60, 175), Vector3.new(0, 66, 190), Vector3.new(70, 60, 175) }

function DroneRules.bombers(crew: number): number
	return CrewScale.pick({ 4, 5, 7, 7, 9, 9, 10, 11, 12, 13, 13, 14 }, crew)
end

-- So many down, and the rest turn back.
function DroneRules.enough(crew: number): number
	return CrewScale.pick({ 2, 3, 4, 4, 6, 6, 7, 8, 8, 9, 9, 10 }, crew)
end

-- How long it lines up. Time to run out of the hall and still get shots in.
function DroneRules.aimSeconds(crew: number, isEasy: boolean?): number
	local seconds = if crew <= 1 then 15 elseif crew == 2 then 12 elseif crew <= 4 then 10 else 9
	return seconds + (if isEasy then 4 else 0)
end

-- Seconds the one after waits, so they never hit together.
DroneRules.STAGGER = 5

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- What it is doing `clock` seconds after it set out.
function DroneRules.phase(clock: number, aim: number): Phase
	if clock < DroneRules.IN_SECONDS then
		return "In"
	elseif clock < DroneRules.IN_SECONDS + aim then
		return "Aim"
	elseif clock < DroneRules.IN_SECONDS + aim + DroneRules.DIVE_SECONDS then
		return "Dive"
	end
	return "Gone"
end

-- The way down. Over the front wall first if it goes for something behind it, so
-- it never flies through the building.
local function dive(target: Target, t: number): Vector3
	local from, to = target.hold, target.at
	if target.name ~= "POWER" then
		-- Slow to start and faster all the way.
		return from:Lerp(to, t * t)
	end
	local over = Vector3.new(to.X + 1, 38, to.Z + 8)
	local split = 0.72
	return if t < split then from:Lerp(over, (t / split) ^ 1.6) else over:Lerp(to, (t - split) / (1 - split))
end

-- Where it should be then. `seed` keeps two of them from moving alike.
function DroneRules.bomberAt(target: Target, from: Vector3, clock: number, aim: number, seed: number): Vector3
	local phase = DroneRules.phase(clock, aim)
	if phase == "In" or phase == "Aim" then
		-- Straight on, all the way from far out, and it never stops.
		local way = (target.hold - from) * Vector3.new(1, 0, 1)
		local left = DroneRules.IN_SECONDS + aim - clock
		return target.hold - way.Unit * DroneRules.SPEED * left + Vector3.new(0, left * 0.8 + math.sin(clock * 0.9 + seed) * 1.2 * math.min(1, left / 3), 0)
	end
	return dive(target, math.clamp((clock - DroneRules.IN_SECONDS - aim) / DroneRules.DIVE_SECONDS, 0, 1))
end

-- THE CONVOY

DroneRules.SPEED = 27 -- studs a second
DroneRules.HIGH = 52 -- over the masts and the dish on the roof
DroneRules.GAP = 2.7 -- seconds between two of them
DroneRules.MIDDLE = Vector3.new(0, 0, 14) -- of the base, and all of them pass over it
-- Radians off straight in from the road. Between these stands the rocket, and past the last
-- the comms tower (measured in the built map).
DroneRules.LANES = { { -0.55, -0.1 }, { 0.35, 0.43 } }
DroneRules.BEYOND = 190 -- so far behind the base it is gone
DroneRules.FALLS = 1.4 -- seconds a bomb falls
DroneRules.BACK, DroneRules.BACK_SECONDS = 1.25, 9 -- how fast one swings round, and how long it is still seen
DroneRules.DROPS_ON = { Vector3.new(-14, 1, 50), Vector3.new(16, 27, 8), Vector3.new(11, 1, 52), Vector3.new(-20, 27, 2), Vector3.new(24, 27, 18), Vector3.new(-4, 1, 58), Vector3.new(4, 27, -22), Vector3.new(-26, 1, 46), Vector3.new(0, 27, 20) }

-- Which way they all fly. `roll` is 0 to 1.
function DroneRules.way(roll: number): Vector3
	local lane = DroneRules.LANES[if roll < 0.75 then 1 else 2]
	local part = if roll < 0.75 then roll / 0.75 else (roll - 0.75) / 0.25
	return CFrame.Angles(0, lane[1] + (lane[2] - lane[1]) * part, 0) * Vector3.new(0, 0, -1)
end

-- When number `index` lets go, from when they set out. The first after `aim` seconds.
function DroneRules.dropsAt(index: number, aim: number): number
	return DroneRules.IN_SECONDS + aim + (index - 1) * DroneRules.GAP
end

-- And where it is, any time.
function DroneRules.convoyAt(index: number, way: Vector3, clock: number, aim: number): Vector3
	local along = (clock - DroneRules.dropsAt(index, aim)) * DroneRules.SPEED
	local side = Vector3.new(-way.Z, 0, way.X)
	-- Not on a string: a little to the left and right of one another.
	local out = (if index == 1 then 0 elseif index % 2 == 0 then 6 else -6) + math.sin(clock * 0.7 + index * 2.1) * 1.4
	return DroneRules.MIDDLE - way * 22 + way * along + side * out + Vector3.new(0, DroneRules.HIGH + (index % 3) * 2 + math.sin(clock * 0.9 + index) * 0.8, 0)
end

function DroneRules.isPast(index: number, clock: number, aim: number): boolean
	return (clock - DroneRules.dropsAt(index, aim)) * DroneRules.SPEED > DroneRules.BEYOND
end

-- When the one of a mission hits, from when it set out.
function DroneRules.hitsAfter(aim: number): number
	return DroneRules.IN_SECONDS + aim + DroneRules.DIVE_SECONDS
end

-- How fast its lamp blinks, in blinks a second.
function DroneRules.blink(clock: number, aim: number): number
	local phase = DroneRules.phase(clock, aim)
	if phase == "In" then
		return 1
	elseif phase == "Dive" or phase == "Gone" then
		return 12
	end
	return 1.5 + 6.5 * math.clamp((clock - DroneRules.IN_SECONDS) / aim, 0, 1) ^ 2
end

-- A different target from the last ones while there are any. `roll` is 0 to 1.
function DroneRules.pickTarget(roll: number, used: { [string]: boolean }): Target
	local free = {}
	for _, target in DroneRules.TARGETS do
		if not used[target.name] then
			table.insert(free, target)
		end
	end
	if #free == 0 then
		free = DroneRules.TARGETS
	end
	return free[math.clamp(math.floor(roll * #free) + 1, 1, #free)]
end

-- How hard it throws somebody at this distance. 0 is not at all.
function DroneRules.push(distance: number): number
	return if distance >= DroneRules.BLAST_REACH then 0 else 25 + 45 * (1 - distance / DroneRules.BLAST_REACH)
end

-- THE SPY -----------------------------------------------------------------------

DroneRules.SPY_SHOTS = 9 -- and so does its eye
DroneRules.SPY_SECONDS = 45 -- then it has seen enough, and goes
DroneRules.SPY_SPEED = 15 -- slower than somebody running
DroneRules.SIGHT = 78
DroneRules.SIGHT_WIDTH = math.cos(math.rad(24)) -- half of its cone
-- While it watches, the wait for the next strike runs this much faster.
DroneRules.HURRY = 1.6

local RISE, FALL = 1.4, 2.2 -- seconds to be found, and to be lost again
local POST = Vector3.new(0, 7.5, 54) -- it looks in through the garage door
local BACK, HIGH = 26, 13

function DroneRules.spies(crew: number): number
	return if crew >= 6 then 2 else 1
end

-- Never into the building, or into its walls: outside both of these, always. The
-- hall, and the water room and server room on its east side. They overlap, so
-- there is no gap to hang in between them.
type Block = { x0: number, x1: number, z0: number, z1: number, top: number }
local BLOCKS: { Block } = {
	{ x0 = -47, x1 = 47, z0 = -42, z1 = 42, top = 34 },
	{ x0 = 40, x1 = 89, z0 = -29, z1 = 28, top = 23 },
}
local OVER = 44 -- clear of everything on the way across

local function isIn(b: Block, at: Vector3): boolean
	return at.X > b.x0 and at.X < b.x1 and at.Z > b.z0 and at.Z < b.z1 and at.Y < b.top
end

function DroneRules.isOutside(at: Vector3): boolean
	for _, b in BLOCKS do
		if isIn(b, at) then
			return false
		end
	end
	return true
end

-- The nearest point outside, for one that would be too close.
function DroneRules.keepOut(at: Vector3): Vector3
	-- Out of one can be into the other, so twice, and then up.
	for _ = 1, 2 do
		for _, b in BLOCKS do
			if isIn(b, at) then
				local ways = {
					Vector3.new(b.x0, at.Y, at.Z),
					Vector3.new(b.x1, at.Y, at.Z),
					Vector3.new(at.X, at.Y, b.z0),
					Vector3.new(at.X, at.Y, b.z1),
					Vector3.new(at.X, b.top, at.Z),
				}
				local best = ways[5]
				for _, way in ways do
					if (way - at).Magnitude < (best - at).Magnitude and DroneRules.isOutside(way) then
						best = way
					end
				end
				at = best
			end
		end
	end
	return if DroneRules.isOutside(at) then at else Vector3.new(at.X, OVER, at.Z)
end

local function crosses(from: Vector3, to: Vector3): boolean
	for step = 0, 20 do
		if not DroneRules.isOutside(from:Lerp(to, step / 20)) then
			return true
		end
	end
	return false
end

-- One step of its way there, `far` studs at most: over the roof if the building
-- is in between.
function DroneRules.spyStep(from: Vector3, goal: Vector3, far: number): Vector3
	local to = goal
	if crosses(from, goal) then
		to = if from.Y < OVER - 3 then Vector3.new(from.X, OVER, from.Z) else Vector3.new(goal.X, OVER, goal.Z)
	end
	local way = to - from
	return DroneRules.keepOut(if way.Magnitude > far then from + way.Unit * far else to)
end

-- Where it wants to hang. `follow` is somebody outside, if there is one.
function DroneRules.spyAt(follow: Vector3?, here: Vector3, clock: number, index: number): Vector3
	local side = if index % 2 == 0 then -1 else 1
	if not follow then
		-- Drifts across the doorway, so a hiding place does not last.
		return POST + Vector3.new(math.sin(clock * 0.45 + index * 2) * 11 * side, math.sin(clock * 0.8) * 0.8, (index - 1) * 9)
	end
	local away = (here - follow) * Vector3.new(1, 0, 1)
	if away.Magnitude < 1 then
		away = Vector3.new(side, 0, 1)
	end
	-- Round them slowly, so standing behind something is not for ever.
	local turn = 0.35 * side
	local unit = away.Unit
	local swung = Vector3.new(unit.X * math.cos(turn) - unit.Z * math.sin(turn), 0, unit.X * math.sin(turn) + unit.Z * math.cos(turn))
	return DroneRules.keepOut(follow + swung * BACK + Vector3.new(0, HIGH + math.sin(clock * 0.8), 0))
end

-- In its cone and near enough. Walls are the server's to check.
function DroneRules.isInCone(eye: Vector3, look: Vector3, at: Vector3): boolean
	local way = at - eye
	if way.Magnitude < 1 then
		return true
	end
	return way.Magnitude <= DroneRules.SIGHT and way.Unit:Dot(look.Unit) >= DroneRules.SIGHT_WIDTH
end

function DroneRules.newWatch(): Watch
	return { level = 0, isOn = false, seconds = 0 }
end

-- It takes a moment to be found, so running past the doorway costs nothing, and
-- a moment out of sight to be lost.
function DroneRules.stepWatch(watch: Watch, dt: number, sees: boolean): boolean
	watch.level = math.clamp(watch.level + (if sees then dt / RISE else -dt / FALL), 0, 1)
	if watch.level >= 1 then
		watch.isOn = true
	elseif watch.level <= 0 then
		watch.isOn = false
	end
	if watch.isOn then
		watch.seconds += dt
	end
	return watch.isOn
end

-- Seconds taken off the wait for EON's next strike, for `dt` seconds of being
-- watched. Two spies are no worse than one.
function DroneRules.hurry(dt: number, isWatched: boolean): number
	return if isWatched then dt * (DroneRules.HURRY - 1) else 0
end

return DroneRules
