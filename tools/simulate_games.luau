--!nocheck
-- Plays the consoles' mini games with pretend players: how often is each one won before
-- its clock is out, and how long does it take? The screens are the real ones
-- (src/client/MiniGames), in the pretend Roblox, with a hand at a set pace
-- (tests_pure/support/hand.luau).
--
--   lune run tools/simulate_games                    every game, alone
--   lune run tools/simulate_games all Radar Lockout  only these
--   lune run tools/simulate_games save               and keep every go, for
--       ROGUE_GAMES=build/games.json lune run tools/simulate_hunt
--
-- `left` is the share of its clock that is left when it is won half of the time, with the
-- way there. That is what HuntDay.GAMES was set by. What is kept was played with a clock of
-- LONG seconds, so one file does for any clocks: change them, and only the hunt has to be
-- played again.
--
-- DAY=1 for the clocks of the first day, RUNS=40 for more of each, OUT=some/file.json to keep it elsewhere. "Careless" has fast hands and does not look: it should win
-- the first level now and then, and nearly never the last. A pretend player is a guess,
-- so read it for the shape.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Hand = require("../tests_pure/support/hand")
local HuntDay = require("../src/shared/HuntDay")

-- `pace` is how much slower than somebody who knows it by heart, `err` how often a press
-- is the wrong one, `walk` the seconds until they are at the console.
local PLAYERS = {
	{ name = "new", pace = 2.1, err = 0.1, walk = 6.7 },
	{ name = "used to it", pace = 1.5, err = 0.04, walk = 5.7 },
	{ name = "good", pace = 1.1, err = 0.015, walk = 5.2 },
	-- Knows it, does nothing wrong, and is late with everything.
	{ name = "slow hands", pace = 2.4, err = 0.01, walk = 7.5 },
	{ name = "careless", walk = 5.7 },
}
local RUNS = tonumber(process.env.RUNS) or 20
local SLIPS = setmetatable({ Radar = 4 }, { __index = function() return 2 end }) -- seconds, as in server/Crisis.luau
local LONG = 60
local DAY = tonumber(process.env.DAY) -- the first one has more time

local wanted = {}
for index = 2, #process.args do
	wanted[process.args[index]] = true
end

-- One go. The seconds with what the mistakes cost, or nil when the clock was out.
local function go(name, level, seed, who, clock, way)
	local SLIP = SLIPS[name]
	local s = Hand.setup(name, level, seed, { pace = who.pace, err = who.err })
	-- It stops by itself when the clock is out, so a hopeless one takes no time.
	local wait = s.wait
	s.wait = function(seconds)
		wait(seconds)
		if s.wins == 0 and s.at + s.slips * SLIP > clock then
			error("out", 0)
		end
	end
	local ok, err = pcall(way, s, clock)
	s.stop()
	if not ok and err ~= "out" then
		error(`{name} {level} {seed}: {err}`)
	end
	local seconds = (s.wonAt or math.huge) + s.slips * SLIP
	return if s.wins > 0 and seconds <= clock then seconds else nil, s.slips
end

local kept = {} -- by console, player and level
print(string.format("%-9s %-11s %s", "game", "player", "won and seconds, by level 1 to 5"))
for _, info in HuntDay.GAMES do
	if next(wanted) and not wanted[info.game] then
		continue
	end
	kept[info.site] = {}
	for _, who in PLAYERS do
		local line = string.format("%-9s %-11s", info.game, who.name)
		kept[info.site][who.name] = {}
		local isKept = process.args[1] == "save" and who.pace ~= nil
		for level = 1, 5 do
			local clock = HuntDay.seconds(info, level, 1, false, DAY) - who.walk
			local best
			for _, way in if who.pace then { Hand.Players[info.game] } else Hand.Careless[info.game] do
				local won, sum, slips, goes = 0, 0, 0, {}
				for run = 1, RUNS do
					local seconds, bad = go(info.game, level, run * 7717 + level, who, if isKept then LONG else clock, way)
					table.insert(goes, seconds or 999)
					seconds = if seconds and seconds <= clock then seconds else nil
					won += if seconds then 1 else 0
					sum += seconds or 0
					slips += bad
				end
				if not best or won > best.won then
					best = { won = won, seconds = if won > 0 then sum / won else 0, slips = slips / RUNS, goes = goes }
				end
			end
			table.sort(best.goes)
			local left = 1 - (best.goes[(RUNS + 1) // 2] + who.walk) / (clock + who.walk)
			line ..= string.format(" | %3d%% %4.1f s %3d%% left %3.1f bad", best.won * 100 // RUNS, best.seconds, math.max(0, left * 100), best.slips)
			kept[info.site][who.name][level] = best.goes
		end
		print(line)
	end
end
if process.args[1] == "save" then
	fs.writeFile(process.env.OUT or "build/games.json", serde.encode("json", kept))
end
