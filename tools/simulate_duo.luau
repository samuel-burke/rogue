--!nocheck
-- Plays WATER for two (src/shared/Cyber/ValvesDuo.luau) with pretend pairs: how often is it
-- won before its clock is out, and how long does it take?
--
--   lune run tools/simulate_duo
--
-- The pairs are guesses (tests_pure/support/pair.luau), most of all how long it takes to
-- see something, say it and be heard. Read it for the shape.

local process = require("@lune/process")
local HuntDay = require("../src/shared/HuntDay")
local Pair = require("../tests_pure/support/pair")

local RUNS = tonumber(process.env.RUNS) or 100
-- With `walk`, the seconds until both are there.
local PAIRS = {
	{ name = "new", who = Pair.NEW, walk = 11 },
	{ name = "used to it", who = Pair.USED, walk = 9 },
	{ name = "good", who = Pair.GOOD, walk = 8 },
	{ name = "do not talk", who = Pair.QUIET, walk = 9 },
	{ name = "one left alone", who = Pair.ALONE, walk = 6 },
}

print(string.format("%-15s %s", "pair", "won and seconds, by level 1 to 5"))
for _, pair in PAIRS do
	local line = string.format("%-15s", pair.name)
	for level = 1, 5 do
		local clock = HuntDay.DUO_SECONDS[level] - pair.walk
		local won, sum, bursts, kicks = 0, 0, 0, 0
		for run = 1, RUNS do
			local seconds, game = Pair.play(run * 7919, level, pair.who, clock)
			if seconds and seconds <= clock then
				won += 1
				sum += seconds
			end
			bursts += game.bursts
			kicks += game.kicks
		end
		line ..= string.format(" | %3d%% %4.1f s %3.1f burst %3.1f back", won * 100 // RUNS, if won > 0 then sum / won else 0, bursts / RUNS, kicks / RUNS)
	end
	print(line)
end
