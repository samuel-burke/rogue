--!nocheck
-- How EON fights back: the wheels it turns back (WATER), the line it breaks and burns
-- (RELAY), the worm that welds links (FUSES), the cables whose signal jumps (SILOS), the
-- papers it goes on writing in (FOOD) and the vents it jams (COOLANT). Each
-- must stay solvable whatever it does, over many seeds, and must not be won by
-- somebody who only presses everything. Played by support/hand.luau.

local Hand = require("./support/hand")
local HuntDay = require("../src/shared/HuntDay")
local Relay = require("../src/shared/Cyber/RelayPuzzle")
local ManifestPuzzle = require("../src/shared/Cyber/ManifestPuzzle")

local setup, Players, Careless = Hand.setup, Hand.Players, Hand.Careless
local MANY = 60

local function count(set)
	local many = 0
	for _, on in set do
		many += if on then 1 else 0
	end
	return many
end

local function sheetOf(s)
	for _, button in s.all("TextButton") do
		if button.ZIndex == 10 then
			return button
		end
	end
	error("no sheet")
end

local function cutLink(s, index)
	local _, knobs = Hand.readWorm(s)
	local at = knobs[index].Position
	s.press(sheetOf(s), at.X.Offset, at.Y.Offset)
end

-- How many of `seeds` goes the best careless way wins before its clock is out.
local function mashed(name, site, level, seeds)
	local clock = 21 -- the missiles have their own (Silo.luau): the last try, once there
	for _, info in HuntDay.GAMES do
		clock = if info.site == site then HuntDay.seconds(info, level, 1) - 5.7 else clock
	end
	local best = 0
	for _, way in Careless[name] do
		local won = 0
		for seed = 1, seeds do
			local s = setup(name, level, seed * 911 + level)
			way(s, clock)
			won += if s.wins > 0 and s.wonAt + s.slips * 2 <= clock then 1 else 0
			s.stop()
		end
		best = math.max(best, won)
	end
	return best
end

return function(t)
	t.test("pressing everything does not do at the harder levels", function()
		for _, info in { { "Isolate", "SERVERS" }, { "Lockout", "SILOS" }, { "Manifest", "FOOD" } } do
			-- Before EON fought back here, it won nearly every go at the fourth level.
			for _, one in { { level = 4, goes = 40, most = 28 }, { level = 5, goes = 16, most = 4 } } do
				local won = mashed(info[1], info[2], one.level, one.goes)
				t.ok(won <= one.most, `{info[1]} {one.level}: won {won} of {one.goes} without a look`)
			end
		end
	end)

	t.test("the launch is not stopped by somebody who only hangs on", function()
		for _, level in { 3, 4, 5 } do
			local won = mashed("Abort", "SERVERS", level, 20)
			t.ok(won <= 5, `Abort {level}: won {won} of 20 without a look`)
		end
	end)

	t.test("water and the relay are not won without a thought at any level", function()
		for _, info in { { "Valves", "WATER" }, { "Firewall", "RELAY" } } do
			for _, level in { 1, 3, 5 } do
				local won = mashed(info[1], info[2], level, 20)
				t.ok(won <= (if level == 1 then 8 else 5), `{info[1]} {level}: won {won} of 20 without a look`)
			end
		end
	end)

	-- WATER ----------------------------------------------------------------------------

	t.test("wheels: EON turns one back, a hand on it stops that, and all shut is a burst", function()
		for level = 1, 5 do
			local turned, stopped = 0, 0
			for seed = 1, 12 do
				for _, isStopping in { false, true } do
					local s = setup("Valves", level, seed * 7717)
					local function hot()
						local wheels = Hand.readWater(s)
						for index, wheel in wheels do
							local color = wheel:FindFirstChildOfClass("UIStroke").Color
							if color.R > 0.9 then
								return index, wheels, color.G < 0.5
							end
						end
						return nil, wheels, false
					end
					local index, wheels, isRed
					for _ = 1, 400 do
						s.wait(1 / 30)
						index, wheels, isRed = hot()
						if index then
							break
						end
					end
					t.ok(index, `level {level}, seed {seed}: it never comes`)
					t.ok(not isRed, "no warning")
					local touch = if isStopping then Hand.windWheel(s, wheels[index], 0) else nil
					local before = wheels[index].Rotation
					s.wait(1.6)
					local moved = math.abs(wheels[index].Rotation - before) > 60
					turned += if moved and not isStopping then 1 else 0
					stopped += if not moved and isStopping then 1 else 0
					t.eq(s.slips, 0)
					if touch then
						s.release(touch)
					end
					s.stop()
				end
			end
			t.eq(turned, 12, `level {level}: turned back`)
			t.eq(stopped, 12, `level {level}: stopped`)
		end
		local bursts = 0
		for seed = 1, 12 do
			local s = setup("Valves", 1, seed * 911)
			local wheels = Hand.readWater(s)
			for round = 1, 8 do
				s.release(Hand.windWheel(s, wheels[round % 2 + 1], 1.5))
			end
			bursts += if s.slips > 0 then 1 else 0
			t.eq(s.wins, 0)
			s.stop()
		end
		t.ok(bursts >= 6, `only {bursts} of 12 burst`)
	end)

	-- RELAY ----------------------------------------------------------------------------

	t.test("line: every board has a way, as long as it should be, and so has every one EON leaves", function()
		local further = 0
		for seed = 1, 150 do
			local random = Relay.rng(seed * 7919)
			local least, most = 3 + seed % 3, 5 + seed % 4
			local board = Relay.new(random, least, most)
			local burns, struck = {}, 0
			for _ = 1, 4 do
				local fewest = Relay.fewest(board, most + 4)
				t.ok(fewest and fewest >= 1, `seed {seed}: {fewest} presses`)
				t.ok(not Relay.route(board), "joined already")
				-- Laid by the shortest way there is, the ends are joined.
				local best
				further += if fewest > most or fewest < least then 1 else 0
				for _, line in Relay.lines(board, most + 4) do
					best = if not best or line.taps < best.taps then line else best
				end
				for _, step in best.steps do
					t.ok(not board.burnt[step.index], "over a burnt piece")
					board.tiles[step.index].turn = step.turn
				end
				local route = Relay.route(board)
				t.ok(route, `seed {seed}: laid, and not joined`)
				local live = Relay.live(board)
				for _, index in route do
					t.ok(live[index], "a dead piece in the line")
				end
				local hit = Relay.strike(board, route, burns, random, least, most, 2)
				struck += if hit then 1 else 0
				t.ok(table.find(route, hit) and board.burnt[hit], "it burns a piece of that line")
				t.ok(#burns <= 2)
			end
			t.eq(struck, 4, `seed {seed}: {struck} strikes`)
		end
		t.ok(further <= 60, `{further} of 600 not as long as asked`)
	end)

	t.test("line: EON turns a piece ahead of the call, a press holds it, and a broken line loses it", function()
		local broken, held, lost = 0, 0, 0
		for level = 1, 5 do
			for seed = 1, 10 do
				for _, isHolding in { false, true } do
					local s = setup("Firewall", level, seed * 7717)
					local best
					for _, line in Relay.lines(s.board, 9) do
						best = if not best or line.taps < best.taps then line else best
					end
					for _, step in best.steps do
						for _ = 1, step.taps do
							s.press(s.area:FindFirstChild("Piece" .. step.index, true))
						end
					end
					local at, turn
					for _ = 1, 90 do
						s.wait(1 / 30)
						local board, pieces, grip, dot = Hand.readLine(s)
						if grip then
							t.ok(dot.Visible, "nothing is on its way")
							at, turn = grip, board.tiles[grip].turn
							if isHolding then
								s.press(pieces[grip])
							end
							break
						end
					end
					if at then
						local tile = s.board.tiles[at]
						s.wait(0.97)
						if isHolding then
							held += if tile.turn == turn then 1 else 0
						else
							broken += if tile.turn ~= turn then 1 else 0
							s.wait(5)
							lost += s.slips
						end
					end
					s.stop()
				end
			end
		end
		t.ok(broken >= 35, `{broken} broken`)
		t.ok(held >= 35, `{held} held`)
		t.ok(lost >= 8, `{lost} calls lost`)
	end)

	-- FUSES ----------------------------------------------------------------------------

	t.test("worm: the links at the amber box do not do", function()
		for level = 1, 5 do
			for seed = 1, MANY do
				local s = setup("Isolate", level, seed * 7717)
				local puzzle, _, steel = Hand.readWorm(s)
				local beside = 0
				for index, edge in puzzle.edges do
					if edge.a == puzzle.target or edge.b == puzzle.target then
						beside += if steel[index] then 1 else 0
					end
				end
				t.ok(beside >= 1, `level {level}, seed {seed}: no steel at the box`)
				local plan = Hand.wormAnswer(s, puzzle, steel)
				t.ok(plan and #plan <= puzzle.minCut, `level {level}, seed {seed}: no way`)
				s.stop()
			end
		end
	end)

	t.test("worm: it welds the link that would do, and there is always another way", function()
		local welds = 0
		for level = 2, 5 do
			for seed = 1, MANY do
				local s = setup("Isolate", level, seed * 7717)
				-- To the last worm, where it welds.
				local plan
				for _ = 1, 3 do
					local puzzle, _, steel = Hand.readWorm(s)
					plan = Hand.wormAnswer(s, puzzle, steel)
					if #s.puzzles == (if level == 5 then 3 else 2) then
						break
					end
					for _, index in plan do
						cutLink(s, index)
					end
					s.wait(0.4)
				end
				cutLink(s, plan[1])
				s.wait(1.5)
				local puzzle, _, steel = Hand.readWorm(s)
				if s.heard.Bolt then
					welds += 1
					t.ok(not steel[plan[1]], "it welds what is cut")
				end
				local other = Hand.wormAnswer(s, puzzle, steel, s.infected, s.cut)
				t.ok(other and #other <= puzzle.minCut + (if level == 2 then 1 else 0), `level {level}, seed {seed}: no way left`)
				-- And it can be done with the cuts there are.
				for index in table.clone(s.cut) do
					if not table.find(other, index) then
						cutLink(s, index)
					end
				end
				for _, index in other do
					if not s.cut[index] then
						cutLink(s, index)
					end
				end
				s.wait(0.1)
				t.eq(s.wins, 1, `level {level}, seed {seed}: not stopped`)
				t.eq(s.slips, 0, `level {level}, seed {seed}: slips`)
				s.stop()
			end
		end
		t.ok(welds >= MANY * 4 * 0.6, `only {welds} welds`)
	end)

	t.test("worm: hitting steel brings it on, and it can be stopped after it starts over", function()
		for level = 3, 5 do
			for seed = 1, 20 do
				local s = setup("Isolate", level, seed * 7717)
				local _, _, steel = Hand.readWorm(s)
				local hard = next(steel)
				cutLink(s, hard)
				s.wait(0.1)
				t.eq(count(s.infected), 2, `level {level}: it does not hop`)
				-- A second press at once is the same mistake.
				cutLink(s, hard)
				s.wait(0.1)
				t.eq(count(s.infected), 2, `level {level}: hops twice`)
				for _ = 1, 4 do
					s.wait(0.9)
					cutLink(s, hard)
				end
				t.ok(s.slips >= 1, `level {level}, seed {seed}: it never broke in`)
				Players.Isolate(s)
				t.eq(s.wins, 1, `level {level}, seed {seed}: not stopped after`)
				s.stop()
			end
		end
	end)

	-- SILOS ----------------------------------------------------------------------------

	t.test("cables: the signal jumps, and there are never more of them to pull", function()
		for level = 1, 5 do
			local jumps = 0
			for seed = 1, MANY do
				local s = setup("Lockout", level, seed * 7717)
				local buttons, slam, ropes, before = Hand.readCables(s)
				local much = count(before)
				for _ = 1, 60 do
					local _, _, _, hot = Hand.readCables(s)
					t.eq(count(hot), much, `level {level}, seed {seed}`)
					for index in hot do
						if hot[index] ~= before[index] then
							jumps += 0.5
						end
					end
					before = hot
					if slam.TextSize == 38 then
						break
					end
					for index, button in buttons do
						if hot[index] and ropes[index].Size.Y.Offset > 105 then
							s.press(button)
							break
						end
					end
					s.wait(0.2)
				end
				t.eq(slam.TextSize, 38, `level {level}, seed {seed}: never all out`)
				t.eq(s.slips, 0)
				s.stop()
			end
			if level == 1 then
				t.eq(jumps, 0, "none on the first level")
			else
				t.ok(jumps >= MANY * 0.9, `level {level}: {jumps} jumps`)
			end
		end
	end)

	t.test("cables: a hand already on its way costs nothing, a safety line lets one back in", function()
		local forgiven = 0
		for seed = 1, 20 do
			local s = setup("Lockout", 3, seed * 7717)
			local buttons, _, ropes, before = Hand.readCables(s)
			local first = table.find(before, true)
			s.press(buttons[first])
			s.press(buttons[first])
			local _, _, _, now = Hand.readCables(s)
			for index in now do
				if before[index] and not now[index] then
					forgiven += 1
					s.press(buttons[index])
					t.eq(s.slips, 0, "the one it has just left")
					s.wait(1)
					s.press(buttons[index])
					t.eq(s.slips, 1, "a safety line by now")
					s.wait(0.6)
					t.ok(ropes[first].Size.Y.Offset > 105, "nothing goes back in")
				end
			end
			s.stop()
		end
		t.eq(forgiven, 20)
	end)

	-- FOOD -----------------------------------------------------------------------------

	t.test("papers: whatever EON writes, the ledger says what to hold back", function()
		for level = 1, 5 do
			for seed = 1, 300 do
				local puzzle = ManifestPuzzle.generate(seed * 7919, level)
				local ledger = #puzzle.ledger
				for turn = 1, 12 do
					local index = (seed + turn * 3) % #puzzle.rows + 1
					local wasBad = ManifestPuzzle.isTampered(puzzle, index)
					local isDone = ManifestPuzzle.rewrite(puzzle, index, seed * 31 + turn)
					t.ok(not (wasBad and isDone), "a bad one again")
					t.eq(ManifestPuzzle.isTampered(puzzle, index), wasBad or isDone, `level {level}, seed {seed}`)
				end
				local good, held, prints = 0, {}, {}
				for index, row in puzzle.rows do
					t.eq(row.print, ManifestPuzzle.printOf(row), "the print shown")
					t.eq(row.tampered, ManifestPuzzle.isTampered(puzzle, index))
					t.ok(not prints[row.print], "two the same")
					prints[row.print] = true
					if row.tampered then
						held[index] = true
					else
						good += 1
					end
				end
				t.eq(#puzzle.ledger, ledger)
				t.ok(good >= ManifestPuzzle.FEWEST_GOOD, `level {level}, seed {seed}: {good} good left`)
				t.ok(ManifestPuzzle.canRelease(puzzle, held))
			end
		end
	end)

	t.test("papers: can always be done, no slip for one who reads them, and longer each level", function()
		local last = 0
		for level = 1, 5 do
			local sum = 0
			for seed = 1, Hand.SEEDS do
				local s = setup("Manifest", level, seed * 7717)
				Players.Manifest(s)
				t.eq(s.wins, 1, `level {level}, seed {seed}: not done after {s.at} s`)
				t.eq(s.slips, 0, `level {level}, seed {seed}`)
				sum += s.wonAt
				s.stop()
			end
			t.ok(sum / Hand.SEEDS > last, `level {level} takes {sum / Hand.SEEDS}, the one before {last}`)
			last = sum / Hand.SEEDS
		end
		t.ok(last >= 9 and last <= 15, `level 5 takes {last}`)
	end)

	t.test("papers: a second press lets a row go, all of them held is not it, and EON writes", function()
		for level = 1, 5 do
			local s = setup("Manifest", level, 77 + level)
			local puzzle, rows, release = Hand.readPapers(s)
			local before = puzzle.tampered
			s.press(rows[1])
			s.wait(0.6)
			t.ok(Hand.isHeldRow(rows[1]), "held")
			s.press(rows[1])
			s.wait(0.6)
			t.ok(not Hand.isHeldRow(rows[1]), "let go")
			t.eq(s.slips, 0)
			for _, row in rows do
				s.press(row)
			end
			s.press(release)
			t.eq(s.wins, 0)
			t.eq(s.slips, 1)
			for _, row in rows do
				s.press(row)
			end
			s.wait(30)
			t.eq(puzzle.tampered - before, math.min(ManifestPuzzle.REWRITES[level], #rows - before - 2), `level {level}`)
			for index, row in puzzle.rows do
				local labels = {}
				for _, label in rows[index]:GetChildren() do
					if label:IsA("TextLabel") then
						labels[label.Text] = true
					end
				end
				t.ok(labels[row.print] and labels[row.route], `level {level}, row {index}: the screen says something else`)
			end
			Players.Manifest(s)
			t.eq(s.wins, 1, `level {level}: not done`)
			s.stop()
		end
	end)

	-- COOLANT --------------------------------------------------------------------------

	t.test("vents: EON jams one after a warning, and holding it does nothing until it gives", function()
		for level = 1, 5 do
			local s = setup("Pressure", level, 31)
			local gauges, value = Hand.readGauges(s)
			local function plate(gauge)
				for _, part in gauge:GetChildren() do
					if part:IsA("Frame") and Hand.isSize(part, 102, 48) then
						return part, part:FindFirstChildOfClass("TextLabel").Text
					end
				end
				error("no vent")
			end
			local first = s.press(gauges[1])
			s.wait(0.6)
			s.release(first)
			local jammed
			for _ = 1, 240 do
				s.wait(1 / 30)
				for _, gauge in gauges do
					local _, text = plate(gauge)
					jammed = if text == "JAMMED" then gauge else jammed
				end
				if jammed then
					break
				end
			end
			t.ok(jammed, `level {level}: none jammed`)
			t.ok((s.heard.Thunk or 0) >= 1, "no warning")
			local before = value(jammed)
			s.release(s.press(jammed))
			local touch = s.press(jammed)
			s.wait(0.8)
			t.ok(value(jammed) >= before - 0.01 or s.slips > 0, "it vents all the same")
			s.wait(1.8)
			local _, text = plate(jammed)
			t.ok(text ~= "JAMMED", "it never gives")
			s.release(touch)
			s.stop()
		end
	end)
end
