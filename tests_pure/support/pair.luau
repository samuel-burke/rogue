--!nocheck
-- Two pretend players at the wheels of WATER (src/shared/Cyber/ValvesDuo.luau). Each reads
-- the other's needle, says what to do, and is heard a moment later. Used by the duos spec
-- and tools/simulate_duo.luau.

local Valves = require("../../src/shared/Cyber/ValvesDuo")
local Water = require("../../src/shared/Cyber/WaterBalance")

local Pair = {}

-- `say` is how long it takes to see something, say it and be heard, `rate` how fast they
-- wind, in turns a second. `isQuiet`: they do not talk, and wind as they like. `isAlone`:
-- one of them only, who sees it all and turns from one wheel to the other.
-- Gives back the seconds it took with what the bursts cost, or nil, and the game.
function Pair.play(seed, level, who, limit)
	local clock = 100
	local game = Valves.new(seed, level, clock)
	local paid = 0
	local dice = Water.rng(seed + 17)
	for _ = 1, 3 do
		dice()
	end
	local heard = { {}, {} } -- what each of them is told, and from when on
	local doing = { { way = 0, till = 0 }, { way = 0, till = 0 } }
	local at, movedAt = 1, clock -- for one alone
	while clock < 100 + limit do
		clock += 0.1
		Valves.step(game, clock, true, not who.isAlone)
		for side = 1, 2 do
			-- What the needle asks for. The middle one can only be put right with both.
			local off = Water.off(game.water, side)
			local want = if math.abs(off) <= game.water.half * 0.6 then 0 elseif off > 0 then 1 else -1
			local isBoth = math.abs(Water.off(game.water, 3)) > game.water.half
			if want == 0 and isBoth and math.abs(off) > game.water.half * 0.2 then
				want = if off > 0 then 1 else -1
			end
			want = if game.wheels[side].mode ~= "Calm" then "Hold" else want
			table.insert(heard[side], { from = clock + who.say * (0.8 + 0.4 * dice()), want = want })
			local now = doing[side]
			while heard[side][1] and heard[side][1].from <= clock do
				now.way = table.remove(heard[side], 1).want
			end
			if who.isAlone and side ~= at then
				continue
			elseif who.isQuiet then
				if clock > now.till then
					now.till, now.quiet = clock + 0.5 + dice(), ({ -1, 0, 1 })[1 + math.floor(dice() * 3)]
				end
				now.way = now.quiet
			end
			local action = if who.isAlone and side == 2 then "WindOther" else "Wind"
			if now.way == "Hold" then
				Valves.act(game, if who.isAlone then 1 else side, action, 0, clock)
			elseif now.way ~= 0 then
				-- Slower when it is nearly there, as they are told "a little".
				local near = if math.abs(off) < 0.12 then 0.45 else 1
				Valves.act(game, if who.isAlone then 1 else side, action, now.way * who.rate * near * 0.1, clock)
			end
		end
		if who.isAlone and clock - movedAt > 0.7 then
			-- To the wheel that is worse, or that EON has.
			local other = 3 - at
			local isWorse = math.abs(Water.off(game.water, other)) > math.abs(Water.off(game.water, at)) + 0.02
			if game.wheels[at].mode == "Calm" and (isWorse or game.wheels[other].mode ~= "Calm") then
				at, movedAt = other, clock
			end
		end
		paid += game.cost
		game.cost = 0
		if game.isWon then
			return clock - 100 + paid, game
		end
	end
	return nil, game
end

Pair.GOOD = { say = 0.7, rate = 1.1 }
Pair.USED = { say = 1, rate = 0.9 }
Pair.NEW = { say = 1.5, rate = 0.7 }
Pair.QUIET = { say = 1, rate = 0.9, isQuiet = true }
Pair.ALONE = { say = 0.35, rate = 1, isAlone = true }

return Pair
