--!strict
-- DDOS: every bot source alone pushes the load over the line, the real users
-- together always fit under it, the bots move and a loud real source shows up
-- from level 3, and the same seed always makes the same traffic.

local Flood = require("../src/shared/Cyber/FloodPuzzle")

local SEEDS = 400

local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not same(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- Every source of every wave blocked.
local function allBots(puzzle: any): { [number]: boolean }
	local blocked: { [number]: boolean } = {}
	for index, source in puzzle.sources do
		if not source.real then
			blocked[index] = true
		end
	end
	return blocked
end

return function(t)
	t.test("same seed, same puzzle", function()
		for level = 1, 5 do
			for seed = 1, 50 do
				t.ok(same(Flood.generate(seed * 7919, level), Flood.generate(seed * 7919, level)), `seed {seed} level {level} changed`)
			end
		end
	end)

	t.test("different seeds give different traffic", function()
		local differ = 0
		for seed = 1, 50 do
			if not same(Flood.generate(seed, 3), Flood.generate(seed + 1, 3)) then
				differ += 1
			end
		end
		t.ok(differ >= 48, `only {differ} of 50 differed`)
	end)

	t.test("sizes and waves follow the level", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Flood.generate(seed, level)
				local waves = Flood.WAVES[level]
				local reals, heavies = 0, 0
				local perWave: { number } = {}
				local blocks: { [string]: boolean } = {}
				for _, source in puzzle.sources do
					if source.real then
						reals += 1
						t.eq(source.wave, 0, "real users are there from the start")
						if source.heavy then
							heavies += 1
						end
					else
						t.ok(source.wave >= 1 and source.wave <= #waves, "a bot in a real wave")
						perWave[source.wave] = (perWave[source.wave] or 0) + 1
					end
					t.ok(not blocks[source.block], `block {source.block} used twice`)
					blocks[source.block] = true
					t.ok(string.match(source.block, "^%d+%.%d+%.0%.0/16$") ~= nil, source.block)
				end
				t.eq(reals, Flood.REALS[level], `reals at level {level}`)
				t.eq(heavies, if level >= Flood.HEAVY_FROM then 1 else 0, `heavy at level {level}`)
				for wave, size in waves do
					t.eq(perWave[wave], size, `wave {wave} at level {level}`)
				end
				t.eq(puzzle.waves, #waves, "wave count")
				t.eq(puzzle.hold, Flood.HOLD[level], "hold")
			end
		end
	end)

	t.test("levels outside 1 to 5 are clamped", function()
		t.eq(#Flood.generate(5, 0).sources, Flood.REALS[1] + 2, "level 0")
		t.eq(Flood.generate(5, 9).waves, #Flood.WAVES[5], "level 9")
	end)

	t.test("real users fit, any one bot breaks the line", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Flood.generate(seed, level)
				local realLow, realHigh = 0, 0
				for _, source in puzzle.sources do
					if source.real then
						realLow += source.rps * Flood.REAL_LOW
						realHigh += source.rps * Flood.REAL_HIGH
					end
				end
				local burstLow = math.min(table.unpack(Flood.BURST))
				t.ok(realHigh < puzzle.capacity * 0.92, `seed {seed} level {level}: real users {realHigh} near the line {puzzle.capacity}`)
				for _, source in puzzle.sources do
					if not source.real then
						t.ok(realLow + source.rps * burstLow > puzzle.capacity, `seed {seed} level {level}: a bot of {source.rps} fits under the line`)
					end
				end
			end
		end
	end)

	t.test("load: all bots blocked stays under at every beat", function()
		for level = 1, 5 do
			for seed = 1, 60 do
				local puzzle = Flood.generate(seed, level)
				local blocked = allBots(puzzle)
				for beat = 0, 40 do
					t.ok(Flood.load(puzzle, blocked, puzzle.waves, beat) <= puzzle.capacity, "under the line")
					t.ok(Flood.load(puzzle, {}, 1, beat) > puzzle.capacity, "over the line with the first wave open")
				end
			end
		end
	end)

	t.test("waves: cut one, the next comes, and ramps in", function()
		local puzzle = Flood.generate(77, 3)
		local blocked: { [number]: boolean } = {}
		t.ok(not Flood.waveCut(puzzle, blocked, 1), "nothing cut yet")
		for index, source in puzzle.sources do
			if source.wave == 1 then
				blocked[index] = true
			end
		end
		t.ok(Flood.waveCut(puzzle, blocked, 1), "wave 1 cut")
		t.ok(not Flood.waveCut(puzzle, blocked, 2), "wave 2 still open")
		t.ok(Flood.load(puzzle, blocked, 1, 3) <= puzzle.capacity, "quiet between waves")
		t.ok(Flood.load(puzzle, blocked, 2, 3, 1) > puzzle.capacity, "over again once wave 2 is in")
		t.ok(Flood.load(puzzle, blocked, 2, 3, 0) <= puzzle.capacity, "wave 2 starts from nothing")
	end)

	t.test("the trick: from level 3 a real source is as loud as any bot", function()
		local disguised = 0
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Flood.generate(seed, level)
				local loudest, heavy = 0, 0
				local loudestReal = 0
				for _, source in puzzle.sources do
					if source.heavy then
						heavy = source.rps
					end
					if source.real then
						loudestReal = math.max(loudestReal, source.rps)
					else
						loudest = math.max(loudest, source.rps)
						if level >= 4 and table.find({ "TOWN ISP", "NORTH ISP", "SCHOOL NET", "FARM CO-OP", "LIBRARY", "HOME ISP" }, source.owner) then
							disguised += 1
						end
					end
				end
				if level >= Flood.HEAVY_FROM then
					t.ok(heavy >= loudest, `seed {seed} level {level}: heavy {heavy} under a bot {loudest}`)
				else
					t.ok(loudest > loudestReal, "bots are the loudest at first")
				end
			end
		end
		t.ok(disguised > 0, "bots never hide behind home connections")
	end)

	t.test("patterns: bots burst in step, real users are ragged", function()
		for level = 1, 5 do
			for seed = 1, 60 do
				local puzzle = Flood.generate(seed, level)
				for beat = 0, 30 do
					local botValue: number? = nil
					for index, source in puzzle.sources do
						local value = Flood.sample(puzzle, index, beat)
						t.eq(value, Flood.sample(puzzle, index, beat), "same every time")
						if source.real then
							t.ok(value >= Flood.REAL_LOW and value <= Flood.REAL_HIGH, "real in range")
							t.ok(source.session >= 60, "real users stay a while")
						else
							if botValue then
								t.eq(value, botValue, "bots in step")
							end
							botValue = value
							t.ok(source.session <= 3, "bots never stay")
						end
					end
				end
			end
		end
		-- Ragged: a real source does not repeat one value.
		local puzzle = Flood.generate(5, 3)
		for index, source in puzzle.sources do
			if source.real then
				local seen: { [number]: boolean } = {}
				local kinds = 0
				for beat = 1, 12 do
					local value = Flood.sample(puzzle, index, beat)
					if not seen[value] then
						seen[value] = true
						kinds += 1
					end
				end
				t.ok(kinds >= 8, `only {kinds} values`)
			end
		end
	end)

	t.test("judge, reason and durations", function()
		local puzzle = Flood.generate(9, 3)
		for _, source in puzzle.sources do
			t.eq(Flood.judge(source), not source.real, "blocking is right only for bots")
			if source.real then
				local reason = Flood.reason(source)
				t.ok(#reason <= 44, `long reason {reason}`)
				if source.heavy then
					t.ok(string.find(reason, source.owner, 1, true) ~= nil, "names the owner")
				end
			end
		end
		t.eq(Flood.duration(0), "0s", "zero")
		t.eq(Flood.duration(45), "45s", "seconds")
		t.eq(Flood.duration(250), "4m", "minutes")
	end)

	t.test("text stays short enough for a phone", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				for _, source in Flood.generate(seed, level).sources do
					t.ok(#source.block <= 15, `long block {source.block}`)
					t.ok(#source.owner <= 13, `long owner {source.owner}`)
					t.ok(source.rps < 10000, "rate fits four digits")
				end
			end
		end
	end)
end
