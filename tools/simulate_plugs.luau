--!nocheck
-- Plays every way to get a plug out of its box hundreds of times with pretend players
-- (tools/plug_players.luau): can it be won, how long does it take, what does it cost, and
-- does it pay to skip it?
--
--   lune run tools/simulate_plugs              all of them, somebody alone and a crew of 3
--   lune run tools/simulate_plugs Bolts Tow    only those
--   lune run tools/simulate_plugs cheat        people who press everything at once
--   lune run tools/simulate_plugs table 3 out.json   seconds for a plug by level, all ways
--                                              together, for a crew of 3: what
--                                              tools/simulate_hunt.luau takes (ROGUE_PULLS)
--
-- What it feels like is for Studio.

local process = require("@lune/process")
local Players = require("./plug_players")

if process.args[1] == "table" then
	local crew, all = tonumber(process.args[2]) or 1, {}
	for _, who in Players.WHO do
		local list = {}
		for level = 1, 5 do
			local sum, count = 0, 0
			for _, way in Players.Ways.ALL do
				for run = 1, 24 do
					local r = Players.play(way, level, crew, who, run * 7907 + level * 131 + crew, 16)
					-- Those who go down there have lost that much time as well.
					sum += r.seconds
					count += 1
				end
			end
			list[level] = math.round(sum / count * 10) / 10
		end
		all[who.name] = list
		print(crew, who.name, table.concat(list, " "))
	end
	if process.args[3] then
		require("@lune/fs").writeFile(process.args[3], require("@lune/serde").encode("json", all))
	end
	return
end

local isCheat, ways = false, {}
for _, word in process.args do
	if word == "cheat" then
		isCheat = true
	else
		table.insert(ways, word)
	end
end
if #ways == 0 then
	ways = Players.Ways.ALL
end
local RUNS = 80
print(string.format("%-10s %-11s %4s %5s %6s %7s %7s %6s %6s %6s %6s", "way", "player", "crew", "level", "won", "middle", "slow", "hurt", "calls", "down", "waited"))
for _, way in ways do
	for _, who in Players.WHO do
		for _, crew in { 1, 3, 6 } do
			for _, level in { 1, 3, 5 } do
				local r = Players.many(way, level, crew, who, if crew > 3 then RUNS // 2 else RUNS, 16, isCheat)
				print(string.format("%-10s %-11s %4d %5d %5.0f%% %6.1fs %6.1fs %6.0f %6.1f %6.2f %5.0f%%", way, who.name, crew, level, r.won * 100, r.middle, r.slow, r.hurt, r.calls, r.down, r.burnt * 100))
			end
		end
	end
end
