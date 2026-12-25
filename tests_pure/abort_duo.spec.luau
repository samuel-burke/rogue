--!nocheck
-- Stopping the launch for two (src/shared/Cyber/AbortDuo.luau), with the way to the server
-- and back in between.
local Duo = require("../src/shared/Cyber/AbortDuo")
local Abort = require("../src/shared/Cyber/AbortPuzzle")
local Silo = require("../src/shared/Silo")
local BEAT = 0.1

-- `hands` are the players: { side = 1, sees = seconds late, wants = (view, own) -> { bool, bool } }
local function play(seed, level, seconds, hands)
	local game_ = Duo.new(seed, level, 100)
	local views, letters = {}, {}
	local clock, frame = 100, 0
	local sides = { false, false }
	for _, hand in hands do
		sides[hand.side] = true
	end
	while clock < 100 + seconds and not game_.isWon do
		frame += 1
		clock += 1 / 30
		for index = #letters, 1, -1 do
			local letter = letters[index]
			if clock >= letter.at then
				Duo.act(game_, letter.side, letter.action, letter.arm, clock)
				table.remove(letters, index)
			end
		end
		if frame % 3 == 0 then
			Duo.step(game_, clock, sides[1], sides[2])
			table.insert(views, { at = clock, view = Duo.share(game_) })
		end
		for _, hand in hands do
			local seen = nil
			for index = #views, math.max(1, #views - 12), -1 do
				if views[index].at <= clock - hand.late then
					seen = views[index].view
					break
				end
			end
			if seen then
				local want = hand.wants(seen, hand.side)
				hand.held = hand.held or {}
				for arm = 1, 2 do
					if want[arm] then
						table.insert(letters, { at = clock + 0.07, side = hand.side, action = "Grip", arm = arm })
					elseif hand.held[arm] then
						table.insert(letters, { at = clock + 0.07, side = hand.side, action = "Let", arm = arm })
					end
					hand.held[arm] = want[arm]
				end
			end
		end
	end
	return game_, clock - 100
end

-- Holds its own, lets go at red, and needs a moment to see anything.
local function careful(side)
	return { side = side, late = 0.07 + 0.2, wants = function(view, own)
		local want = { false, false }
		want[own] = view.arms[own].mode ~= "Surge"
		return want
	end }
end

return function(t)
	t.test("two who let go at red win every try, and are never torn away for the time it takes to get there", function()
		for level = 1, 5 do
			local slowest = 0
			for seed = 1, 40 do
				local game_, took = play(seed * 31, level, 60, { careful(1), careful(2) })
				t.ok(game_.isWon, `level {level}, seed {seed}`)
				t.eq(game_.torn, 0, `level {level}, seed {seed}`)
				slowest = math.max(slowest, took)
			end
			t.ok(slowest < Silo.seconds(#Silo.TRIES, 2) - 7, `level {level}: {slowest}`)
			t.ok(slowest > 5)
		end
	end)

	t.test("hanging on through everything does not do", function()
		for _, level in { 3, 4, 5 } do
			local won = 0
			for seed = 1, 40 do
				local function hang(side)
					return { side = side, late = 0.1, wants = function(_, own)
						return { own == 1, own == 2 }
					end }
				end
				local game_, took = play(seed * 17, level, 18, { hang(1), hang(2) })
				won += if game_.isWon and took + game_.cost <= 18 then 1 else 0
			end
			t.ok(won <= 6, `level {level}: {won} of 40`)
		end
	end)

	t.test("an arm is its own side's, until nobody is there", function()
		local game_ = Duo.new(3, 1, 0)
		Duo.step(game_, 0.1, true, true)
		Duo.act(game_, 1, "Grip", 2, 0.1)
		t.ok(game_.held[2] < 0)
		Duo.step(game_, 0.2, true, false)
		Duo.act(game_, 1, "Grip", 2, 0.2)
		t.eq(game_.held[2], 0.2)
		for _, bad in { "1", 3, 0, 1.5, {}, 0 / 0 } do
			t.eq(Duo.act(game_, 1, "Grip", bad, 0.3), false)
		end
	end)

	t.test("somebody whose partner is gone can still do it, one arm after the other", function()
		for level = 3, 5 do
			local won = 0
			for seed = 1, 40 do
				local game_, took = play(seed * 13, level, Silo.seconds(1, 2) - 4, { { side = 2, late = 0.27, wants = function(view)
					local want = { false, false }
					for arm = 1, 2 do
						local isDone = view.arms[arm].pull >= 1 or (not view.isLast and view.stopped[arm])
						if view.arms[arm].mode ~= "Surge" and (not isDone or view.arms[arm].isLoose) then
							want[arm] = true
							break
						end
					end
					return want
				end } })
				won += if game_.isWon and took + game_.cost <= Silo.seconds(1, 2) - 4 then 1 else 0
			end
			t.ok(won >= 36, `level {level}: {won} of 40`)
		end
	end)

	t.test("the last two are down together or not at all", function()
		local game_ = Duo.new(9, 2, 0)
		game_.stopped = { true, true, false }
		Duo.step(game_, 0.1, true, true)
		t.ok(game_.isLast)
		local slipped = false
		for clock = 0.2, 40, 0.1 do
			if game_.arms[1].mode == "Calm" and game_.arms[1].pull < 1 then
				Duo.act(game_, 1, "Grip", 1, clock)
			else
				Duo.act(game_, 1, "Let", 1, clock)
			end
			Duo.step(game_, clock, true, true)
			slipped = slipped or game_.slipped > 0
		end
		t.ok(slipped and not game_.isWon)
	end)
end
