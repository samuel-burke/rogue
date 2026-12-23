--!strict
-- The puzzle behind DDOS. EON floods the base's front door with requests.
-- Each source is a block of network addresses with an owner, a live rate, a
-- pattern and how long its sessions last. Real users come and go in ragged,
-- uneven traffic and stay a few minutes. EON's bots fire identical bursts,
-- all in step, and never stay. Block the bots, keep the real users online,
-- and hold the load under the line.
--
-- Every flood source is big enough to push the load over the line on its own,
-- so each one has to go. The real users together always fit under it.
--
-- At levels 1 and 2 the floods are the loudest sources, a fair hint. From
-- level 3 EON moves the flood to new blocks once the first ones are cut, and
-- one real source is as loud as a flood: the town hospital, or our own crew.
--
-- Plain Luau only, so the tests can run it outside Roblox.

local function newRng(seed: number)
	local state = math.floor(seed) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	local rng = {}
	-- Park-Miller. Same numbers on every device for the same seed.
	function rng.next(): number
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
	function rng.int(low: number, high: number): number
		return low + math.floor(rng.next() * (high - low + 1))
	end
	return rng
end

type Rng = typeof(newRng(1))

export type Source = {
	block: string, -- like 41.208.0.0/16
	owner: string,
	rps: number, -- requests a second at full flow
	session: number, -- how long a visit lasts, in seconds
	real: boolean,
	heavy: boolean, -- real, and as loud as a flood
	wave: number, -- 0 for real users; 1, 2, 3 for EON's waves in order
}

export type Puzzle = {
	seed: number,
	capacity: number, -- the line
	sources: { Source }, -- in list order
	waves: number,
	hold: number, -- seconds under the line to win
}

local Flood = {}

Flood.REALS = { 3, 3, 3, 4, 4 } -- by level
Flood.WAVES = { { 2 }, { 3 }, { 2, 2 }, { 2, 2 }, { 2, 2, 1 } }
Flood.HOLD = { 2.5, 3, 3, 3.5, 4 }
Flood.HEAVY_FROM = 3
-- What a pattern can do to a source's rate, as a part of full flow.
Flood.REAL_LOW = 0.92
Flood.REAL_HIGH = 1.08
Flood.BURST = { 1, 1, 0.8, 0.8 } -- every bot, all in step
-- The range a sparkline shows.
Flood.SPARK_LOW = 0.7
Flood.SPARK_HIGH = 1.1

local OWNERS = { "TOWN ISP", "NORTH ISP", "SCHOOL NET", "FARM CO-OP", "LIBRARY", "HOME ISP" }
local HEAVY = { "CITY HOSPITAL", "BASE CREW VPN" }
local BOTS = { "RENTCLOUD", "X7 HOSTING", "VPS FARM", "QUICKHOST" }

local function shuffle<T>(rng: Rng, list: { T })
	for index = #list, 2, -1 do
		local other = rng.int(1, index)
		list[index], list[other] = list[other], list[index]
	end
end

local function pick<T>(rng: Rng, list: { T }): T
	return list[rng.int(1, #list)]
end

local function between(rng: Rng, low: number, high: number): number
	return low + (high - low) * rng.next()
end

function Flood.generate(seed: number, level: number): Puzzle
	local rng = newRng(seed)
	local tier = math.clamp(math.floor(level), 1, 5)
	local waves = Flood.WAVES[tier]

	-- Real users first: plain ones, then the loud one.
	local owners = table.clone(OWNERS)
	shuffle(rng, owners)
	local sources: { Source } = {}
	local plain = 0
	local reals = Flood.REALS[tier]
	local heavy = tier >= Flood.HEAVY_FROM
	for index = 1, (if heavy then reals - 1 else reals) do
		local rps = rng.int(60, 140)
		plain += rps
		table.insert(sources, {
			block = "",
			owner = owners[index],
			rps = rps,
			session = rng.int(90, 900),
			real = true,
			heavy = false,
			wave = 0,
		})
	end
	local total = plain
	local loud = 0
	if heavy then
		loud = math.floor(plain * between(rng, 1.4, 1.55) + 0.5)
		total += loud
		table.insert(sources, {
			block = "",
			owner = pick(rng, HEAVY),
			rps = loud,
			session = rng.int(300, 1500),
			real = true,
			heavy = true,
			wave = 0,
		})
	end
	-- The real users fill a bit over three quarters of the line.
	local capacity = math.floor(total / 0.78 / 10) * 10

	for wave, size in waves do
		for _ = 1, size do
			local share = if heavy then between(rng, 0.5, 0.56) else between(rng, 0.8, 1)
			local rps = math.floor(total * share + 0.5)
			if heavy then
				rps = math.min(rps, loud - 4)
			end
			-- From level 4 the bots can hide behind home connections too.
			local owner = if tier >= 4 and rng.next() < 0.5 then pick(rng, OWNERS) else pick(rng, BOTS)
			table.insert(sources, {
				block = "",
				owner = owner,
				rps = rps,
				session = rng.int(0, if tier >= 4 then 3 else 1),
				real = false,
				heavy = false,
				wave = wave,
			})
		end
	end

	-- Every source gets its own block of addresses, and a place on the list.
	local taken: { [string]: boolean } = {}
	for _, source in sources do
		local block: string
		repeat
			block = `{rng.int(11, 223)}.{rng.int(0, 255)}.0.0/16`
		until not taken[block]
		taken[block] = true
		source.block = block
	end
	shuffle(rng, sources)

	return {
		seed = math.floor(seed) % 2147483647,
		capacity = capacity,
		sources = sources,
		waves = #waves,
		hold = Flood.HOLD[tier],
	}
end

-- A small hash of three numbers, for ragged traffic that is the same on every
-- device. Gives 0 to 1.
local function noise(a: number, b: number, c: number): number
	local h = (a * 7919 + b * 104729 + c * 31337) % 2147483647
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = (h * 48271) % 2147483647
	h = bit32.bxor(h, bit32.rshift(h, 7))
	h = (h * 16807) % 2147483647
	return (h % 10007) / 10006
end

-- How hard a source is pushing at one beat, as a part of its full flow.
function Flood.sample(puzzle: Puzzle, index: number, beat: number): number
	local source = puzzle.sources[index]
	if source.real then
		return Flood.REAL_LOW + (Flood.REAL_HIGH - Flood.REAL_LOW) * noise(puzzle.seed, index, beat)
	end
	return Flood.BURST[beat % #Flood.BURST + 1]
end

-- True when every source of this wave has been blocked.
function Flood.waveCut(puzzle: Puzzle, blocked: { [number]: boolean }, wave: number): boolean
	for index, source in puzzle.sources do
		if source.wave == wave and not blocked[index] then
			return false
		end
	end
	return true
end

-- The load at one beat. `live` is the last wave that has started; `ramp`
-- scales that newest wave while it builds up.
function Flood.load(puzzle: Puzzle, blocked: { [number]: boolean }, live: number, beat: number, ramp: number?): number
	local sum = 0
	for index, source in puzzle.sources do
		if not blocked[index] and source.wave <= live then
			local scale = if source.wave == live and source.wave > 0 then ramp or 1 else 1
			sum += source.rps * Flood.sample(puzzle, index, beat) * scale
		end
	end
	return sum
end

-- True when blocking this source was right.
function Flood.judge(source: Source): boolean
	return not source.real
end

-- One short line on why, shown after blocking real users.
function Flood.reason(source: Source): string
	if source.heavy then
		return `REAL: {source.owner}. LOUD, BUT HUMAN`
	end
	return "REAL USERS: RAGGED TRAFFIC, LONG VISITS"
end

-- A session length the way the screen shows it.
function Flood.duration(seconds: number): string
	if seconds < 60 then
		return `{seconds}s`
	end
	return `{seconds // 60}m`
end

return Flood
