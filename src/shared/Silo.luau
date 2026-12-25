--!strict
-- The missiles, as rules only. Samuel, Dec 24: the silos are the biggest thing EON can
-- get, the hardest for it to get into, and it comes late. When they go up, the game is over.
--
--   Shut    EON does not touch them until it has enough of the rest (NEED). Then it goes
--           for the doors. That is one long alarm at SILOS
--   Open    it got them: the doors over the silo stand open. The next one is for the launch
--   Count   it got that too, and the missiles leave when the count is out. The crew can
--           stop it to the last second, but each time their clock runs out EON changes
--           the locks, and the next try is harder. The desk in the hall is locked out by
--           then: this is done at the core, in the server room (Cyber/AbortPuzzle.luau), and
--           with a crew at the desk as well (Cyber/AbortDuo.luau)
--   Gone    they are away
--
-- Beating EON at any step shuts the doors again. Stopped in the count it has shown its
-- hand, and does not come back for them that day.
--
-- Everybody is told with the round attribute `Silo`, JSON: { stage = Stage, try = number,
-- launchAt = server time it is over (only in Count) }. Empty when there is no game.
--
-- HuntDay.luau and LastNight.luau both use this. The last night begins with the doors
-- open. No `game` in here.

export type Stage = "Shut" | "Open" | "Count" | "Gone"
export type Silo = {
	stage: Stage,
	try: number, -- in the count, from 1
	rest: number, -- waves until it may come for them again
	isSpent: boolean, -- not again
}
export type Attempt = { site: string, game: string, level: number, seconds: number }

local Silo = {}

Silo.SITE = "SILOS" -- the desk, for the doors and the code
Silo.CORE = "SERVERS" -- and the server room, once they count
-- Systems EON has to hold before it goes for the doors, by the day of the game. On the
-- fourth it does not wait any more.
Silo.NEED = { 4, 2, 1, 0 }
Silo.DOORS_SECONDS, Silo.CODE_SECONDS = 36, 30
-- The count: what each try gets. All of them together are the time until launch.
Silo.TRIES = { 32, 27, 24 }
Silo.ALONE = 6 -- and for somebody alone, who has to come back from outside for it
Silo.REST = 3
Silo.STOPPED_DOTS = 2
local HARD = 3 -- once the doors are open no try is easier than this

-- Whether what is on at this console is about the missiles. The core has the worm on any
-- other day (HuntDay.GAMES), so there it is only while they count.
function Silo.isAt(silo: Silo, site: string): boolean
	return site == Silo.SITE or (site == Silo.CORE and silo.stage == "Count")
end

function Silo.new(isOpen: boolean?): Silo
	return { stage = if isOpen then "Open" else "Shut", try = 0, rest = if isOpen then 0 else 1, isSpent = false }
end

-- Whether the next wave is this. `held` is how many systems EON has.
function Silo.isNext(silo: Silo, held: number, day: number): boolean
	if silo.stage == "Count" then
		return true
	elseif silo.isSpent or silo.stage == "Gone" or silo.rest > 0 then
		return false
	end
	return silo.stage == "Open" or held >= Silo.NEED[math.clamp(day, 1, #Silo.NEED)]
end

-- A wave of something else has come.
function Silo.waited(silo: Silo)
	silo.rest = math.max(0, silo.rest - 1)
end

function Silo.seconds(try: number, crew: number): number
	return Silo.TRIES[math.clamp(try, 1, #Silo.TRIES)] + (if crew == 1 then Silo.ALONE else 0)
end

-- What the crew has to beat now.
function Silo.attempt(silo: Silo, level: number, crew: number): Attempt
	if silo.stage == "Count" then
		return {
			site = Silo.CORE,
			-- With a crew there is an arm for each of two: one here, one at the desk.
			game = if crew >= 2 then "AbortTwo" else "Abort",
			level = math.clamp(math.max(level, if crew == 1 then HARD - 1 else HARD) + silo.try - 1, 1, 5),
			seconds = Silo.seconds(silo.try, crew),
		}
	end
	return {
		site = Silo.SITE,
		game = "Lockout",
		level = math.clamp(if silo.stage == "Open" then math.max(level, HARD) else level, 1, 5),
		seconds = if silo.stage == "Open" then Silo.CODE_SECONDS else Silo.DOORS_SECONDS,
	}
end

-- Seconds of the count that are left after this try.
function Silo.after(silo: Silo, crew: number): number
	local seconds = 0
	for index = silo.try + 1, if silo.stage == "Count" then #Silo.TRIES else 0 do
		seconds += Silo.seconds(index, crew)
	end
	return seconds
end

-- The crew's clock ran out. Gives back the stage it is in now.
function Silo.lost(silo: Silo): Stage
	if silo.stage == "Shut" then
		silo.stage, silo.rest = "Open", 1
	elseif silo.stage == "Open" then
		silo.stage, silo.try = "Count", 1
	elseif silo.stage == "Count" then
		if silo.try >= #Silo.TRIES then
			silo.stage = "Gone"
		else
			silo.try += 1
		end
	end
	return silo.stage
end

-- The crew beat it. True if that stopped the count.
function Silo.won(silo: Silo): boolean
	if silo.stage == "Gone" then
		return false
	end
	local wasCount = silo.stage == "Count"
	silo.stage, silo.try, silo.rest = "Shut", 0, Silo.REST
	silo.isSpent = silo.isSpent or wasCount
	return wasCount
end

return Silo
