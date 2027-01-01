--!strict
-- The small job at the small hiding places (docs/EON_MOVES.md), as rules only. EON has a
-- mast there, and the moment somebody comes near it begins to send itself out through it.
-- Break the mast and it is stuck: then it is one or two guards and one plug. Too late,
-- and it is in the next place on the same side of the water, in plain sight, and the
-- crew goes straight on after it. It can do that twice on one trip.
--
-- The mast can be rammed with the car, which is enough alone, or shot. Alone there is
-- more time. server/Catch.luau does this. No `game` in here.

local Catch = {}

Catch.STARTS = 95 -- somebody this near to the machine
Catch.SECONDS = 15 -- it begins 95 studs away: 4 to drive there, and one ram or five bullets
Catch.ALONE = 5 -- more
Catch.LATE = 2 -- fewer with each day, up to two
Catch.LONGER = 5 -- more each time it has run: it gets slower
Catch.RUNS = 2 -- on one trip
Catch.HITS = 5 -- bullets for the mast, and one more from three people on
Catch.RAM = 9 -- studs from its foot
Catch.SPEED = 24 -- studs a second

export type Stage = "Waits" | "Sends" | "Stuck" | "Gone"
-- `isFar`: the mast stands at another place, and can be broken before it sends.
export type Catch = { stage: Stage, left: number, hits: number, needed: number, isFar: boolean? }

-- `runs` is how often it has got away on this trip, `level` 0 to 2.
function Catch.new(crew: number, level: number, runs: number): Catch
	return {
		stage = "Waits",
		left = Catch.SECONDS + (if crew <= 1 then Catch.ALONE else 0) - Catch.LATE * level + Catch.LONGER * runs,
		hits = 0,
		needed = Catch.HITS + (if crew >= 3 then 1 else 0),
	}
end

function Catch.canRun(runs: number): boolean
	return runs < Catch.RUNS
end

-- `near` is how far the nearest of them is. "Sends" as it begins, "Gone" when it is out.
function Catch.step(it: Catch, dt: number, near: number, canRun: boolean): ("Sends" | "Stuck" | "Gone")?
	if it.stage == "Waits" and near <= Catch.STARTS then
		it.stage = if canRun then "Sends" else "Stuck"
		return it.stage :: any
	elseif it.stage == "Sends" then
		it.left -= dt
		if it.left <= 0 then
			it.stage = "Gone"
			return "Gone"
		end
	end
	return nil
end

local function isOpen(it: Catch): boolean
	return it.stage == "Sends" or (it.isFar == true and it.stage == "Waits")
end

-- One bullet. True if that was the last it needed.
function Catch.hit(it: Catch): boolean
	if not isOpen(it) then
		return false
	end
	it.hits += 1
	if it.hits >= it.needed then
		it.stage = "Stuck"
		return true
	end
	return false
end

-- The car, that far from the foot of it and that fast.
function Catch.ram(it: Catch, away: number, speed: number): boolean
	if isOpen(it) and away <= Catch.RAM and speed >= Catch.SPEED then
		it.stage = "Stuck"
		return true
	end
	return false
end

return Catch
