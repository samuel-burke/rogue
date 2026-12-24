--!nocheck
-- Plays the three missions of the hunting day (src/shared/Hideouts.luau) hundreds of
-- times with pretend players, on the real rules and the real map numbers:
--
--   lune run tools/simulate_hideouts            alone
--   lune run tools/simulate_hideouts 3          a crew of three
--   lune run tools/simulate_hideouts 1 sneak    only one of them, and a 4th word is the level, 0 to 2
--
-- The players are a guess, so read it for the shape. What comes out, seconds and how
-- often it goes wrong, is what tools/simulate_hunt.luau uses for a whole day.

local process = require("@lune/process")
local Sim = require("./hideout_players")

local crew = tonumber(process.args[1] or "1") or 1
local only = process.args[2]
local level = tonumber(process.args[3] or "0") or 0
local RUNS = 100
print(`A crew of {crew}, {RUNS} runs each`)
if not only or only == "sneak" then
	for _, way in { "jump", "round" } do
		for _, who in Sim.PLAYERS do
			local line = string.format("sneak %-6s %-11s", way, who.name)
			for plugs = 1, 3 do
				local seen, late, seconds, before = 0, 0, 0, 0
				for run = 1, RUNS do
					local r = Sim.sneak(run * 31 + plugs, who, way, plugs, level)
					seen += if r.isSeen then 1 else 0
					late += if r.isLate then 1 else 0
					before += if r.isSeen and r.pulled == 0 then 1 else 0
					seconds += r.seconds
				end
				line ..= string.format("  %d: seen %3d%% (before a plug %3d%%) late %2d%% %4.0fs", plugs, seen * 100 // RUNS, before * 100 // RUNS, late * 100 // RUNS, seconds / RUNS)
			end
			print(line)
		end
	end
end
if not only or only == "hold" then
	for _, who in Sim.PLAYERS do
		local line = string.format("hold         %-11s", who.name)
		for plugs = 1, 3 do
			local lost, seconds = 0, 0
			for run = 1, RUNS do
				local r = Sim.hold(run * 31 + plugs, who, plugs, plugs + 1 + (if level > 1 then 1 else 0), crew)
				lost += if r.isLost then 1 else 0
				seconds += r.seconds
			end
			line ..= string.format("  %d: down %3d%% %4.0fs", plugs, lost * 100 // RUNS, seconds / RUNS)
		end
		print(line)
	end
end
if not only or only == "convoy" then
	for _, who in Sim.PLAYERS do
		local gone, seconds = 0, 0
		for run = 1, RUNS do
			local r = Sim.convoy(run * 31, who, crew, level)
			gone += if r.isGone then 1 else 0
			seconds += r.seconds
		end
		print(string.format("convoy       %-11s  gone %3d%% %4.0fs", who.name, gone * 100 // RUNS, seconds / RUNS))
	end
end

