--!strict
-- How seriously EON takes this crew, as rules only (docs/HUNT_DAY.md). It is what makes
-- the game harder for people who are good at it, and only for them.
--
-- Every plug that comes home counts up, for as long as nothing goes wrong: a core that
-- took them long, or came home to a base in ruins, counts nothing. A lost core and a
-- lost day count down. So a crew that has just won a clean day meets another EON the next
-- morning, and one that keeps losing meets one that has grown careless.
--
--   step   1 to MOST harder: guards, fights for the plugs, alarms and the missions, and
--            the day is shorter by DAYLIGHT for each. From CROWDED on one more alarm at once and no second dot for a quick answer
--          0     as it was made
--         -1     careless: a guard less, longer alarms, and hits that cost less
--         -2     and alone, a clearer trail: one more dot for every alarm beaten
--
-- HuntDay.luau, Hunt.luau and LastNight.luau ask this. No `game` in here.

export type Nerve = { run: number } -- plugs in a row, or below zero what went wrong

local Nerve = {}

-- NUMBERS ----------------------------------------------------------------------------
Nerve.PLUGS = 2 -- in a row, for each step
Nerve.MOST = 3
Nerve.SLIPS = 2 -- this far below zero, for each step down
Nerve.LEAST = -2
Nerve.LEAST_BASE = 55 -- with less than this left nobody is having it easy
Nerve.QUICK = 135 -- seconds for a plug, from hiding place to home
Nerve.CORE = 3 -- what a lost core takes off, below zero
Nerve.DAY = 4 -- and a lost day
Nerve.ALARM = { [-2] = 1.12, [-1] = 1.06, [0] = 1, 0.94, 0.88, 0.82 } -- times the seconds of an alarm
Nerve.HARM = { [-2] = 0.82, [-1] = 0.9, [0] = 1, 1.15, 1.3, 1.5 } -- times what a hit costs
Nerve.CROWDED = 2
Nerve.DAYLIGHT = 40 -- seconds less of the day, for each step it is up in the morning
Nerve.TRAIL = -2
Nerve.COVERED = 2 -- from here on a quick answer shows no more of it than a slow one

function Nerve.new(): Nerve
	return { run = 0 }
end

function Nerve.step(nerve: Nerve): number
	return if nerve.run < 0 then math.max(Nerve.LEAST, -(-nerve.run // Nerve.SLIPS)) else math.min(Nerve.MOST, nerve.run // Nerve.PLUGS)
end

local function down(nerve: Nerve, much: number)
	-- One slip does not make it forget a good crew: a step at most, until there are none.
	nerve.run = if nerve.run > 0 then math.max(0, nerve.run - Nerve.PLUGS) else math.max(Nerve.LEAST * Nerve.SLIPS, nerve.run - much)
end

-- A core is home with so many plugs.
function Nerve.home(nerve: Nerve, plugs: number, base: number, seconds: number)
	if nerve.run < 0 then
		nerve.run = math.min(0, nerve.run + plugs)
	elseif base >= Nerve.LEAST_BASE and seconds <= Nerve.QUICK * plugs then
		nerve.run = math.min(Nerve.PLUGS * Nerve.MOST, nerve.run + plugs)
	end
end

function Nerve.failed(nerve: Nerve)
	-- An alarm that got through. Those who are ahead only lose time by it.
	if nerve.run <= 0 then
		down(nerve, 1)
	end
end

function Nerve.coreLost(nerve: Nerve)
	down(nerve, Nerve.CORE)
end

function Nerve.dayLost(nerve: Nerve)
	down(nerve, Nerve.DAY)
end

-- What EON says about it in the morning, once for each step up.
local LINES = {
	"You are better than I thought. I will stop holding back.",
	"You again. I will not need the whole day this time.",
	"Nobody has come this far. I have kept something for you.",
}
function Nerve.line(step: number): string?
	return LINES[step]
end

return Nerve
