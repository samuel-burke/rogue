--!strict
-- The shooting range in the yard, as rules only (server/Range.luau, client/Range.luau).
-- Something to do together while it is quiet, and a place to learn the guns.
--
-- Six steel plates. Hit, one rings, falls over and stands up again. Hit the gong, and it
-- is a run: they all lie down and come up one at a time, wherever they like, each for a
-- moment. The board says how many were hit and how fast, and keeps the best of the day.
-- No `game` in here.

export type Stage = "Free" | "Ready" | "Up" | "Between"
export type Range = {
	stage: Stage,
	left: number, -- seconds of this stage
	up: { boolean }, -- the plates
	risesIn: { number }, -- while it is free
	at: number, -- which one of the run is up
	shown: number,
	hits: number,
	seconds: number, -- from up to hit, all of them together
	most: number,
}
export type Event = { kind: "Move" } | { kind: "Over", hits: number, seconds: number }

local RangeRules = {}

-- Between the server room and the fence. The lane runs north, and whoever shoots stands at the bench.
RangeRules.BENCH = Vector3.new(84, 0, 22)
RangeRules.WIDE = 18
RangeRules.PLATES = {
	Vector3.new(78, 0, 11.4), Vector3.new(90, 0, 9.4), Vector3.new(84, 0, 5.4),
	Vector3.new(76.5, 0, 1.4), Vector3.new(89.2, 0, 0.8), Vector3.new(81, 0, 0),
}
RangeRules.PLATE = Vector3.new(1.7, 2.4, 0.2)
RangeRules.FOOT = 1.1 -- the hinge is this high
RangeRules.GONG = Vector3.new(94, 6.2, 12)
RangeRules.BOARD = Vector3.new(74.5, 6.6, 14)
RangeRules.WALL = -2 -- sandbags behind it all

RangeRules.RISES = 2.6 -- seconds down while it is free
RangeRules.READY = 1.6 -- from the gong to the first
RangeRules.SHOWN = 10 -- plates in a run
RangeRules.STAYS = 2 -- seconds each is up, at first
RangeRules.LESS = 0.1 -- and shorter with every one
RangeRules.GAP = { 0.25, 0.9 }

function RangeRules.new(): Range
	local count = #RangeRules.PLATES
	return { stage = "Free", left = 0, up = table.create(count, true), risesIn = table.create(count, 0), at = 0, shown = 0, hits = 0, seconds = 0, most = 0 }
end

function RangeRules.stays(shown: number): number
	return RangeRules.STAYS - (shown - 1) * RangeRules.LESS
end

-- True if that started a run.
function RangeRules.gong(range: Range): boolean
	if range.stage ~= "Free" then
		return false
	end
	range.stage, range.left = "Ready", RangeRules.READY
	range.shown, range.hits, range.seconds, range.at = 0, 0, 0, 0
	for index in range.up do
		range.up[index] = false
		range.risesIn[index] = 0
	end
	return true
end

local function between(range: Range, random: Random)
	range.up[range.at] = false
	range.stage = "Between"
	range.left = random:NextNumber(RangeRules.GAP[1], RangeRules.GAP[2])
end

-- True if it fell.
function RangeRules.hit(range: Range, index: number, random: Random): boolean
	if not range.up[index] then
		return false
	end
	if range.stage == "Up" then
		range.hits += 1
		range.seconds += range.most - range.left
		between(range, random)
	else
		range.up[index] = false
		range.risesIn[index] = RangeRules.RISES
	end
	return true
end

-- Whether there is anything to wait for.
function RangeRules.isStill(range: Range): boolean
	if range.stage ~= "Free" then
		return false
	end
	for _, left in range.risesIn do
		if left > 0 then
			return false
		end
	end
	return true
end

function RangeRules.step(range: Range, dt: number, random: Random): Event?
	if range.stage == "Free" then
		local hasRisen = false
		for index, left in range.risesIn do
			if left > 0 then
				range.risesIn[index] = math.max(0, left - dt)
				if range.risesIn[index] == 0 then
					range.up[index] = true
					hasRisen = true
				end
			end
		end
		return if hasRisen then { kind = "Move" } else nil
	end
	range.left -= dt
	if range.left > 0 then
		return nil
	end
	if range.stage == "Up" then
		-- Too slow. It costs the time it was up.
		range.seconds += range.most
		between(range, random)
		return { kind = "Move" }
	end
	if range.shown >= RangeRules.SHOWN then
		range.stage = "Free"
		for index in range.up do
			range.risesIn[index] = RangeRules.RISES
		end
		return { kind = "Over", hits = range.hits, seconds = range.seconds }
	end
	-- Another one than the last.
	local next = random:NextInteger(1, #range.up - 1)
	if next >= range.at and range.at > 0 then
		next += 1
	end
	range.at = next
	range.shown += 1
	range.up[next] = true
	range.stage = "Up"
	range.most = RangeRules.stays(range.shown)
	range.left = range.most
	return { kind = "Move" }
end

-- More hits first, then the time.
function RangeRules.isBetter(hits: number, seconds: number, bestHits: number, bestSeconds: number): boolean
	return hits > bestHits or (hits == bestHits and hits > 0 and seconds < bestSeconds)
end

return RangeRules
