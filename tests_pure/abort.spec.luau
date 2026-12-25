--!nocheck
-- Stopping the launch at the core (src/shared/Cyber/AbortPuzzle.luau). The screen of it is
-- played in games_a and games_fight.

local Abort = require("../src/shared/Cyber/AbortPuzzle")
local DT = 1 / 60

return function(t)
	-- `want(arm, index)` is whether there is a hand on it. Gives back what happened.
	local function play(game_, seconds, want)
		local seen = {}
		for _ = 1, seconds * 60 do
			local held = {}
			for index, arm in game_.arms do
				held[index] = want(arm, index)
			end
			for _, event in Abort.step(game_, DT, held) do
				seen[event.kind] = (seen[event.kind] or 0) + 1
			end
			if Abort.isWon(game_) then
				break
			end
		end
		return seen
	end

	t.test("three missiles, and the last one has two arms", function()
		local game_ = Abort.new(5, 3)
		t.eq(#game_.arms, 1)
		local seen = play(game_, 60, function(arm)
			return arm.mode == "Calm"
		end)
		t.eq(seen.Stopped, 2)
		t.eq(seen.Won, 1)
		t.eq(seen.Locked, 4)
		t.eq(seen.Torn, nil)
		t.eq(#Abort.step(game_, DT, { true, true }), 0, "nothing after it is won")
	end)

	t.test("red tears it away from whoever holds it, never without amber first, and never at once", function()
		for level = 1, 5 do
			for seed = 1, 10 do
				local game_ = Abort.new(seed, level)
				local mode, since, before = "Calm", 0, 0
				for _ = 1, 1200 do
					local arm = game_.arms[1]
					before = arm.pull
					for _, event in Abort.step(game_, DT, { true }) do
						if event.kind == "Surge" then
							t.eq(mode, "Warn")
							since = game_.clock
						elseif event.kind == "Torn" then
							t.ok(game_.clock - since >= Abort.GRACE - DT)
							t.ok(arm.pull < before * 0.2)
						end
					end
					if game_.missile > 1 then
						break
					end
					mode = arm.mode
				end
			end
		end
	end)

	t.test("there is always time for it on the clock it gets", function()
		local Silo = require("../src/shared/Silo")
		for crew = 1, 4 do
			for try = 1, #Silo.TRIES do
				local silo = Silo.new(true)
				silo.stage, silo.try = "Count", try
				local item = Silo.attempt(silo, 3, crew)
				for seed = 1, 30 do
					-- One hand, and it lets go at every amber.
					local game_ = Abort.new(seed, item.level)
					play(game_, item.seconds - 2, function(arm, index)
						local first = game_.arms[1]
						return arm.mode == "Calm" and (index == 1 or first.pull >= 1 or first.mode ~= "Calm")
					end)
					t.ok(Abort.isWon(game_), `crew {crew}, try {try}, seed {seed}`)
				end
			end
		end
	end)

	t.test("one of two works loose again, unless there is a hand on it in time", function()
		for level = 1, 5 do
			local game_ = Abort.new(4, level)
			local locked, slipped = nil, nil
			for _ = 1, 100 * 60 do
				local held = {}
				for index, arm in game_.arms do
					held[index] = arm.mode == "Calm" and (game_.missile < 3 or (index == 1 and arm.pull < 1))
				end
				local isLast = game_.missile == 3
				for _, event in Abort.step(game_, DT, held) do
					if event.kind == "Locked" and isLast then
						locked = locked or game_.clock
					elseif event.kind == "Slipped" then
						slipped = slipped or game_.clock
					end
				end
				if slipped then
					break
				end
			end
			t.ok(slipped and math.abs(slipped - locked - Abort.LOCK[level]) < 0.1, `level {level}`)
			t.eq(game_.arms[1].pull, Abort.SLIP)
			-- And with a hand on it.
			game_ = Abort.new(4, level)
			local seen = play(game_, 60, function(arm, index)
				return arm.mode == "Calm" and (game_.missile < 3 or index == 1)
			end)
			t.eq(seen.Slipped, nil)
			t.eq(game_.missile, 3)
		end
	end)
end
