--!nocheck
-- The games of a hunting day (docs/HUNT_DAY.md), played in the pretend Roblox by
-- a hand at a set pace (support/hand.luau). Are the targets big enough for a
-- thumb, do mistakes cost, and does EON fight back? How they feel needs Studio.

local roblox = require("@lune/roblox")
local Hand = require("./support/hand")

local Enum = roblox.Enum
local setup, readCables, skyOf, readWorm, PHONE, THUMB, SEEDS, Players = Hand.setup, Hand.readCables, Hand.skyOf, Hand.readWorm, Hand.PHONE, Hand.THUMB, Hand.SEEDS, Hand.Players

return function(t)
	t.test("a thumb can hit it on the smallest phone", function()
		local least = THUMB / PHONE
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local s = setup("Breakers", level, seed * 7717)
				for _, plate in s.all("TextButton") do
					t.ok(plate.Size.X.Offset >= least and plate.Size.Y.Offset >= least, "breaker")
				end
				s.stop()
				s = setup("Lockout", level, seed * 7717)
				for _, button in readCables(s) do
					t.ok(button.Size.X.Offset >= least and button.Size.Y.Offset >= least, `cable {button.Size.X.Offset}`)
				end
				s.stop()
				s = setup("Firewall", level, seed)
				for _, button in s.all("TextButton") do
					t.ok(button.Size.X.Offset >= least and button.Size.Y.Offset >= least, "tile")
				end
				s.stop()
				-- Here a thumb takes the nearest one, so what counts is how far apart
				-- they are.
				s = setup("Isolate", level, seed * 7717)
				local _, knobs = readWorm(s)
				for index, one in knobs do
					for other = index + 1, #knobs do
						local dx, dy = one.Position.X.Offset - knobs[other].Position.X.Offset, one.Position.Y.Offset - knobs[other].Position.Y.Offset
						local gap = math.sqrt(dx * dx + dy * dy)
						t.ok(gap >= least - 6, `cut marks {gap} apart`)
					end
				end
				s.stop()
			end
		end
	end)

	t.test("hidden drones: the skies leave room for a thumb", function()
		for level = 1, 5 do
			local sum, least = 0, math.huge
			for seed = 1, SEEDS do
				local s = setup("Radar", level, seed * 7717)
				local marks = {}
				for _, button in s.all("TextButton") do
					if button.Name ~= "Sheet" then
						local mark = button:GetChildren()[1]
						table.insert(marks, { button.Position.X.Offset + mark.Position.X.Offset, button.Position.Y.Offset + mark.Position.Y.Offset })
					end
				end
				local gap = math.huge
				for index, one in marks do
					for other = index + 1, #marks do
						gap = math.min(gap, math.sqrt((one[1] - marks[other][1]) ^ 2 + (one[2] - marks[other][2]) ^ 2))
					end
				end
				sum += gap
				least = math.min(least, gap)
				s.stop()
			end
			t.ok(sum / SEEDS >= THUMB / PHONE - 1, `level {level}: {sum / SEEDS} apart on average`)
			t.ok(least >= 55, `level {level}: only {least} apart`)
		end
	end)

	t.test("the lock is as big as a hand once the cables are out", function()
		local s = setup("Lockout", 3, 9)
		local _, slam = readCables(s)
		t.eq(slam.Size.Y.Offset, 46)
		s.pace = 1
		local hold = s.press
		s.press = function(button, ...)
			if button == slam then
				t.ok(slam.Size.Y.Offset * PHONE >= THUMB)
				s.saw = true
			end
			return hold(button, ...)
		end
		Players.Lockout(s)
		t.ok(s.saw and s.wins == 1)
	end)

	t.test("mistakes still cost: a safety line, a civilian, a blue tile, one cut too many", function()
		local s = setup("Lockout", 1, 4)
		local buttons, _, _, hot = readCables(s)
		s.press(buttons[table.find(hot, false)])
		t.eq(s.slips, 1)
		s.stop()

		s = setup("Radar", 1, 4)
		local puzzle
		for _, each in s.puzzles do
			puzzle = if s.area:FindFirstChild(each.flights[1].callsign, true) then each else puzzle
		end
		for _, flight in puzzle.flights do
			if not flight.isGhost then
				local button = s.area:FindFirstChild(flight.callsign, true)
				local mark = button:GetChildren()[1]
				s.press(s.area:FindFirstChild("Sheet", true), button.Position.X.Offset + mark.Position.X.Offset, button.Position.Y.Offset + mark.Position.Y.Offset)
				break
			end
		end
		s.wait(1)
		t.eq(s.slips, 1)
		t.eq(s.wins, 0)
		s.stop()

		s = setup("Isolate", 5, 5)
		local _, knobs, steel = readWorm(s)
		local sheet
		for _, button in s.all("TextButton") do
			sheet = if button.ZIndex == 10 then button else sheet
		end
		local soft, hard = {}, {}
		for index in knobs do
			table.insert(if steel[index] then hard else soft, index)
		end
		t.eq(#hard, 3, "steel links")
		local at = knobs[hard[1]].Position
		s.press(sheet, at.X.Offset, at.Y.Offset)
		t.eq(s.slips, 0, "steel only says no")
		local tried = 0
		for _, index in soft do
			at = knobs[index].Position
			if s.slips == 0 and not s.heard.Good then
				tried += 1
				s.press(sheet, at.X.Offset, at.Y.Offset)
			end
		end
		t.ok(tried <= 3, "more cuts than there are")
		s.stop()
	end)

	t.test("the worm: left alone it breaks in, and it can still be stopped after each hop", function()
		for level = 1, 5 do
			for seed = 1, 6 do
				local s = setup("Isolate", level, seed * 57)
				s.wait(40)
				t.ok(s.slips >= 1, "never broke in")
				-- Whatever it has done since, there is a way out from here.
				Players.Isolate(s)
				s.wait(0.5)
				s.stop()
			end
		end
	end)

	t.test("rounds: leaving between two of them starts nothing new", function()
		local s = setup("Radar", 1, 77)
		local first = #s.puzzles
		for _ = 1, 20 do
			if (s.heard.Good or 0) > 0 then
				break
			end
			Players.Radar(setmetatable({ wait = function(seconds)
				if (s.heard.Good or 0) == 0 then
					s.wait(seconds)
				end
			end }, { __index = s }))
			break
		end
		s.stop()
		local then_ = #s.puzzles
		s.world.run(2, 1 / 30)
		t.eq(#s.puzzles, then_, "a new sky after leaving")
		t.ok(then_ >= first)
	end)

	t.test("hidden drones: EON jams the shot and hides the drone in a real plane's place", function()
		for level = 1, 5 do
			do
				local s = setup("Radar", level, 21)
				local static = s.all("Frame", function(part)
					return part.Name == "Static"
				end)[1]
				local puzzle = skyOf(s)
				-- The short game has several skies, and it fights over the last.
				for _ = 1, 400 do
					if static.Visible or s.wins > 0 then
						break
					end
					for _, flight in puzzle.flights do
						local button = flight.isGhost and s.area:FindFirstChild(flight.callsign, true)
						if button and button.Visible and not static.Visible then
							s.where = s.where or {}
							s.where[flight.callsign] = button.Position
							local mark = button:GetChildren()[1]
							local sheet = s.area:FindFirstChild("Sheet", true)
							if sheet then
								s.press(sheet, button.Position.X.Offset + mark.Position.X.Offset + 6, button.Position.Y.Offset + mark.Position.Y.Offset - 5)
							else
								button.Activated:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
							end
							break
						end
					end
					s.wait(0.05)
					static = s.all("Frame", function(part)
						return part.Name == "Static"
					end)[1]
					puzzle = skyOf(s)
				end
				t.ok(static.Visible, `level {level}: it never jams`)
				t.eq(s.wins, 0)
				t.eq(s.slips, 0, "a dodge is not a mistake")
				s.wait(0.6)
				t.ok(not static.Visible, "the static clears")
				s.stop()
			end
		end
	end)

	t.test("hidden drones: wait, and another real callsign is stolen, but never all of them", function()
		for level = 1, 5 do
			do
				local s = setup("Radar", level, 5)
				local puzzle = skyOf(s)
				local before = s.RadarPuzzle.left(puzzle, {})
				s.wait(40)
				local after = s.RadarPuzzle.left(puzzle, {})
				t.ok(after > before, `level {level}: nothing taken`)
				t.ok(#puzzle.flights - after >= 2, `level {level}: only {#puzzle.flights - after} real ones left`)
				s.stop()
			end
		end
	end)

	local function tap(s, button)
		local mark = button:GetChildren()[1]
		s.press(s.area:FindFirstChild("Sheet", true), button.Position.X.Offset + mark.Position.X.Offset, button.Position.Y.Offset + mark.Position.Y.Offset)
	end
	local function diver(s)
		for _, flight in skyOf(s).flights do
			local button = s.area:FindFirstChild(flight.callsign, true)
			if button and button.Visible and button.DroneMark.Visible then
				return button, flight
			end
		end
		return nil
	end
	local function off(button)
		local mark = button:GetChildren()[1]
		local x, y = button.Position.X.Offset + mark.Position.X.Offset - 260, button.Position.Y.Offset + mark.Position.Y.Offset - 135
		return math.sqrt(x * x + y * y)
	end

	t.test("hidden drones: left alone, one drops its callsign, dives at the base, and costs time", function()
		for level = 1, 5 do
			local s = setup("Radar", level, 5)
			for _ = 1, 100 do
				s.wait(0.1)
				if diver(s) then
					break
				end
			end
			local button, flight = diver(s)
			t.ok(button, `level {level}: none came`)
			t.ok(flight.isGhost)
			t.ok(s.at >= 5.5, "time to look first")
			t.eq(s.slips, 0)
			local from = off(button)
			s.wait(2.5)
			t.ok(off(button) < from * 0.85, "it comes nearer")
			s.wait(4)
			t.eq(s.slips, 1, `level {level}`)
			t.ok(not button.DroneMark.Visible, "the next one flies under that callsign")
			t.eq(s.wins, 0, "waiting wins nothing")
			s.stop()
		end
	end)

	t.test("hidden drones: one that dives can be shot down, and falls", function()
		local s = setup("Radar", 1, 5)
		for _ = 1, 100 do
			s.wait(0.1)
			if diver(s) then
				break
			end
		end
		local button = diver(s)
		s.wait(3)
		tap(s, button)
		s.wait(0.5)
		t.ok(not button.Visible)
		t.ok(s.area:FindFirstChild("Wreck", true), "nothing falls")
		t.eq(s.heard.Launch, 1)
		t.eq(s.slips, 0)
		s.stop()
	end)

	t.test("hidden drones: a real plane calls mayday, and the launcher is held", function()
		local s = setup("Radar", 3, 21)
		local real, drone = {}, nil
		for _, flight in skyOf(s).flights do
			local button = s.area:FindFirstChild(flight.callsign, true)
			if flight.isGhost then
				drone = button
			else
				table.insert(real, button)
			end
		end
		tap(s, real[1])
		s.wait(0.5)
		t.eq(s.slips, 1)
		t.ok(real[1].Visible, "it does not go down")
		tap(s, drone)
		t.eq(s.heard.Launch, 1, "held")
		s.wait(1.5)
		tap(s, real[1])
		t.eq(s.heard.Launch, 1, "nobody shoots at that one again")
		tap(s, drone)
		t.eq(s.heard.Launch, 2)
		s.stop()
	end)

	t.test("hidden drones: nothing on the screen says what to do", function()
		for level = 1, 5 do
			local s = setup("Radar", level, 21)
			for _, label in s.all("TextLabel") do
				for _, word in { "GHOST", "TAP", "SHOOT", "FIND" } do
					t.ok(not string.find(string.upper(label.Text), word, 1, true), label.Text)
				end
			end
			s.stop()
		end
	end)
end
