--!strict
-- What goes on in one of EON's walkers, so that no two do the same thing at the same time.
-- Samuel, Dec 25: "I want the ai in all the bots to feel real life and a little
-- unpredictable". server/Raid.luau asks it every step, client/Walkers.luau turns the head.
--
--   BOLD      walks quicker, comes straight on, and quicker still when it is nearly gone
--   WARY      stops to look, steps out of the way when it is hit
--   CURIOUS   leaves its work for every shot it hears, and looks where it came from
--   SLY       comes round the side
--
-- None of it touches how they attack: the line and the lifted arms warn as they always did.
-- No `game` in here.

export type Temper = "Bold" | "Wary" | "Curious" | "Sly"
export type Act = { kind: "Look" | "Dodge", left: number, at: Vector3 }
export type Mind = {
	temper: Temper,
	pace: number, -- times how fast it walks
	flank: number, -- how far round it comes, and to which side
	act: Act?,
	idle: number, -- seconds until it stops to look about by itself
	deaf: number, -- seconds until another shot makes it look
	calm: number, -- and until another hit makes it step aside
	eyes: number, -- and until it stops to size somebody up again
}
type Nature = { pace: number, flank: number, idle: { number }, hears: number, dodges: number, sizes: number, grudge: number }

local MindRules = {}

MindRules.TEMPERS = { "Bold", "Wary", "Curious", "Sly" } :: { Temper }
MindRules.NATURES = {
	Bold = { pace = 1.12, flank = 0.15, idle = { 14, 24 }, hears = 0.15, dodges = 0, sizes = 0.1, grudge = 0.8 },
	Wary = { pace = 0.92, flank = 0.4, idle = { 5, 11 }, hears = 0.6, dodges = 0.75, sizes = 0.8, grudge = 0.15 },
	Curious = { pace = 0.98, flank = 0.3, idle = { 6, 13 }, hears = 0.95, dodges = 0.3, sizes = 0.5, grudge = 0.45 },
	Sly = { pace = 1.04, flank = 0.9, idle = { 9, 17 }, hears = 0.35, dodges = 0.5, sizes = 0.4, grudge = 0.5 },
} :: { [Temper]: Nature }
MindRules.LOOKS = { 0.7, 1.6 } -- seconds
MindRules.HEARS = 75 -- studs
MindRules.DODGES = 0.55 -- seconds
MindRules.DODGE_SPEED = 11
MindRules.DEAF, MindRules.CALM, MindRules.EYES = 7, 5, 8
MindRules.GRUDGE = { 7, 15 } -- seconds that it goes after whoever shot it
MindRules.GRUDGE_FAR = 110 -- studs
MindRules.SIZES = { 10, 22 } -- studs off, where it stops to look somebody over
MindRules.CLOSE = 13 -- nearer than this it comes straight
MindRules.ROUND = 15 -- studs, the furthest it goes to the side
MindRules.RAGE, MindRules.RAGE_PACE = 0.3, 1.25

local function between(random: Random, range: { number }): number
	return random:NextNumber(range[1], range[2])
end

function MindRules.new(random: Random, temper: Temper?): Mind
	local kind = temper or MindRules.TEMPERS[random:NextInteger(1, #MindRules.TEMPERS)]
	local nature = MindRules.NATURES[kind]
	return {
		temper = kind,
		pace = nature.pace * random:NextNumber(0.95, 1.05),
		flank = nature.flank * (if random:NextNumber() < 0.5 then -1 else 1),
		act = nil,
		idle = between(random, nature.idle),
		deaf = 0,
		calm = 0,
		eyes = random:NextNumber(0, 3),
	}
end

-- Time goes by. `ahead` is a point in front of it, for when it only looks about.
function MindRules.step(mind: Mind, random: Random, dt: number, at: Vector3, ahead: Vector3, heard: Vector3?): Act?
	mind.deaf -= dt
	mind.calm -= dt
	mind.eyes -= dt
	mind.idle -= dt
	local act = mind.act
	if act then
		act.left -= dt
		if act.left > 0 then
			return act
		end
		mind.act = nil
	end
	local nature = MindRules.NATURES[mind.temper]
	if heard and mind.deaf <= 0 then
		-- Whether it cares or not, it has made up its mind about this one.
		mind.deaf = MindRules.DEAF * random:NextNumber(0.7, 1.3)
		if random:NextNumber() < nature.hears then
			mind.act = { kind = "Look", left = between(random, MindRules.LOOKS), at = heard }
		end
	elseif mind.idle <= 0 then
		mind.idle = between(random, nature.idle)
		local way = CFrame.Angles(0, random:NextNumber(-1.4, 1.4), 0) * (ahead - at)
		mind.act = { kind = "Look", left = between(random, MindRules.LOOKS), at = at + way }
	end
	return mind.act
end

-- It was hit, from there. Some step aside: `at` is then the way it steps.
function MindRules.hit(mind: Mind, random: Random, at: Vector3, from: Vector3)
	if mind.calm > 0 then
		return
	end
	mind.calm = MindRules.CALM * random:NextNumber(0.7, 1.3)
	local way = Vector3.new(from.X - at.X, 0, from.Z - at.Z)
	if way.Magnitude < 1 then
		return
	elseif random:NextNumber() < MindRules.NATURES[mind.temper].dodges then
		local side = Vector3.new(-way.Z, 0, way.X).Unit * (if random:NextNumber() < 0.5 then -1 else 1)
		mind.act = { kind = "Dodge", left = MindRules.DODGES, at = side }
	elseif not mind.act then
		mind.act = { kind = "Look", left = 0.6, at = from }
	end
end

-- Somebody shot it at its work. For how many seconds it drops that and goes after them; 0 is
-- not at all. It makes up its mind once for each time that it is `calm` again.
function MindRules.grudge(mind: Mind, random: Random): number
	if mind.calm > 0 or random:NextNumber() >= MindRules.NATURES[mind.temper].grudge then
		return 0
	end
	return between(random, MindRules.GRUDGE)
end

-- Coming for somebody that far off: true when it stops first to look them over.
function MindRules.sizes(mind: Mind, random: Random, away: number, to: Vector3): boolean
	if mind.act or mind.eyes > 0 or away < MindRules.SIZES[1] or away > MindRules.SIZES[2] then
		return false
	end
	mind.eyes = MindRules.EYES * random:NextNumber(0.7, 1.4)
	if random:NextNumber() >= MindRules.NATURES[mind.temper].sizes then
		return false
	end
	mind.act = { kind = "Look", left = random:NextNumber(0.4, 1.1), at = to }
	return true
end

-- Where it goes to get to them: round the side while it is far off, straight from close by.
function MindRules.goal(mind: Mind, at: Vector3, to: Vector3): Vector3
	local way = Vector3.new(to.X - at.X, 0, to.Z - at.Z)
	local far = way.Magnitude - MindRules.CLOSE
	if far <= 0 then
		return to
	end
	local side = Vector3.new(-way.Z, 0, way.X).Unit
	return to + side * mind.flank * math.min(far * 0.7, MindRules.ROUND)
end

function MindRules.speed(mind: Mind, health: number): number
	return mind.pace * (if mind.temper == "Bold" and health < MindRules.RAGE then MindRules.RAGE_PACE else 1)
end

return MindRules
