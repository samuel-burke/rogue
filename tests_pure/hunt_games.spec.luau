--!nocheck
-- The six games of a hunting day, in their short form (docs/HUNT_DAY.md), played
-- in the pretend Roblox by a hand that looks, thinks and taps at a set pace. Can
-- each one be done, every time? How long does it take somebody who knows it? Are
-- the targets big enough for a thumb? How they feel needs Studio and a phone.
--
-- The hand: 0.35 s for each tap. Before a tap it also has to find what to press,
-- and before the first one it has to read the panel. Those are guesses, below.

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")

local Enum = roblox.Enum
local TAP = 0.35
local FIND = 0.25 -- the next thing to press, when it is plain what that is
local THINK = 0.45 -- which breaker
local TURN = 1.2 -- turns a second, a thumb going round a wheel
local PHONE = 0.62 -- the panel on the smallest phone
local THUMB = 44
local SEEDS = 30

local function setup(name, level, seed, options)
	local world = Pretend.new(".")
	world.services.Players.LocalPlayer = world.addPlayer("P1", 1)
	local area = world.new("Frame", "Area")
	area.AbsoluteSize = roblox.Vector2.new(520, 270)
	local s = { world = world, area = area, slips = 0, wins = 0, taps = 0, at = 0, pace = if options and options.pace then options.pace else 1, heard = {} }
	local puzzles = {}
	for _, file in { "RadarPuzzle", "IsolatePuzzle" } do
		local Puzzle = world.load("src/shared/Cyber/" .. file)
		local generate = Puzzle.generate
		s[file] = Puzzle
		Puzzle.generate = function(...)
			local puzzle = generate(...)
			table.insert(puzzles, puzzle)
			return puzzle
		end
	end
	s.puzzles = puzzles
	s.stop = world.load("src/client/MiniGames/" .. name).start(area, level, seed, {
		win = function()
			s.wins += 1
			s.wonAt = s.at
		end,
		slip = function()
			s.slips += 1
		end,
		sound = function(sound)
			s.heard[sound] = (s.heard[sound] or 0) + 1
		end,
		isTouch = true,
		isGamepad = false,
		isShort = not (options and options.isLong),
	})
	-- Time goes by a frame at a time, so a win is seen when it comes.
	function s.wait(seconds)
		local left = seconds * s.pace
		while left > 0 and s.wins == 0 do
			world.run(1 / 30, 1 / 30)
			s.at += 1 / 30
			left -= 1 / 30
		end
	end
	function s.all(class, test)
		local list = {}
		for _, inst in area:GetDescendants() do
			if inst:IsA(class) and (not test or test(inst)) then
				table.insert(list, inst)
			end
		end
		return list
	end
	function s.press(button, x, y)
		s.taps += 1
		local input = { UserInputType = Enum.UserInputType.Touch, UserInputState = Enum.UserInputState.Begin, Position = roblox.Vector3.new(x or 0, y or 0, 0) }
		button.InputBegan:Fire(input)
		button.Activated:Fire(input)
		return input
	end
	function s.release(input)
		world.services.UserInputService.InputEnded:Fire(input)
	end
	return s
end

local function isSize(inst, x, y)
	return inst.Size.X.Offset == x and inst.Size.Y.Offset == y
end

-- HOW EACH ONE IS PLAYED ------------------------------------------------------------

local Players = {}

local function readBreakers(s)
	local plates = s.all("TextButton")
	local loads, isUp, total = {}, {}, 0
	for index, plate in plates do
		loads[index] = 0
		for _, part in plate:GetChildren() do
			if part:IsA("Frame") and isSize(part, 18, 19) and part.Visible then
				loads[index] += 1
			elseif part:IsA("Frame") and isSize(part, 32, 62) then
				isUp[index] = part.Position.Y.Offset < 37
			end
		end
		total += loads[index]
	end
	local mark = s.all("Frame", function(part)
		return isSize(part, 4, 36)
	end)[1]
	local limit = math.floor(mark.Position.X.Offset * total / 500 + 0.5)
	return plates, loads, isUp, total, limit
end

-- The breakers to throw, as few as can be.
local function toThrow(loads, isUp, total, limit)
	local best
	for mask = 0, 2 ^ #loads - 1 do
		local up, list = 0, {}
		for index, load in loads do
			local on = bit32.btest(mask, bit32.lshift(1, index - 1))
			up += if on then load else 0
			if on ~= isUp[index] then
				table.insert(list, index)
			end
		end
		if math.max(up, total - up) <= limit and (not best or #list < #best) then
			best = list
		end
	end
	return best
end

function Players.Breakers(s)
	s.wait(1)
	for _ = 1, 60 do
		if s.wins > 0 then
			return
		end
		local plates, loads, isUp, total, limit = readBreakers(s)
		local list = toThrow(loads, isUp, total, limit)
		assert(list, "no way to balance it")
		if #list == 0 then
			s.wait(0.1)
		else
			s.wait(THINK)
			s.wait(TAP)
			if s.wins == 0 then
				s.press(plates[list[1]])
				s.wait(0.12) -- the lever drops
			end
		end
	end
end

function Players.Valves(s)
	local input = s.world.services.UserInputService
	local wheels = s.all("Frame", function(part)
		return isSize(part, 132, 132)
	end)
	local function look(wheel)
		local color = wheel:FindFirstChildOfClass("UIStroke").Color
		if color.G > 0.95 and color.R < 0.5 then
			return "Shut"
		end
		return if color.R > 0.9 then "Hot" else "Calm"
	end
	s.wait(0.5)
	for _ = 1, 80 do
		local target
		for _, wheel in wheels do
			if look(wheel) == "Calm" and (not target or wheel.Rotation > target.Rotation) then
				target = wheel
			end
		end
		if s.wins > 0 then
			return
		elseif not target then
			s.wait(0.05)
			continue
		end
		s.wait(TAP)
		if look(target) ~= "Calm" then
			continue
		end
		local touch = s.press(target, 166, 66)
		target.AbsolutePosition, target.AbsoluteSize = roblox.Vector2.new(0, 0), roblox.Vector2.new(132, 132)
		local angle, warned = 0, 0
		while look(target) ~= "Shut" and warned < 0.3 and s.wins == 0 do
			angle += TURN / s.pace * math.pi * 2 / 30
			touch.Position = roblox.Vector3.new(66 + math.cos(angle) * 60, 66 + math.sin(angle) * 60, 0)
			input.InputChanged:Fire(touch)
			s.world.run(1 / 30, 1 / 30)
			s.at += 1 / 30
			warned = if look(target) == "Hot" then warned + 1 / 30 else 0
		end
		s.release(touch)
	end
end

local function readCables(s)
	local buttons = s.all("TextButton")
	local slam = table.remove(buttons)
	local ropes = s.all("Frame", function(part)
		return part.ClipsDescendants and part.Size.X.Offset == 14
	end)
	local hot = {}
	for index, rope in ropes do
		hot[index] = rope:GetChildren()[1].Size.Y.Offset == 34
	end
	return buttons, slam, ropes, hot
end

function Players.Lockout(s)
	s.wait(1)
	for _ = 1, 80 do
		local buttons, slam, ropes, hot = readCables(s)
		if s.wins > 0 then
			return
		elseif slam.TextSize == 38 then
			s.wait(TAP)
			s.press(slam)
			s.wait(1.5)
			return
		end
		for index, rope in ropes do
			if hot[index] and rope.Size.Y.Offset > 105 then
				s.wait(FIND)
				for _ = 1, 4 do
					s.wait(TAP)
					if slam.TextSize == 38 or rope.Size.Y.Offset < 100 then
						break
					end
					s.press(buttons[index])
					s.wait(0.04)
				end
			end
		end
		s.wait(0.05)
	end
end

-- The sky that is on the screen: the short game picks one of several.
local function skyOf(s)
	local shown
	for _, each in s.puzzles do
		if s.area:FindFirstChild(each.flights[1].callsign, true) and s.area:FindFirstChild(each.flights[2].callsign, true) then
			shown = each
		end
	end
	return shown
end

function Players.Radar(s)
	for _ = 1, 40 do
		if s.wins > 0 then
			return
		end
		local names = {}
		for _, button in s.all("TextButton") do
			names[button.Name] = button
		end
		local puzzle
		for _, each in s.puzzles do
			puzzle = if names[each.flights[1].callsign] and names[each.flights[2].callsign] then each else puzzle
		end
		s.wait(0.4 + 0.25 * #puzzle.flights)
		-- EON jammed it: wait for the sweep to go round once and show who is real.
		local static = s.all("Frame", function(part)
			return part.Name == "Static"
		end)[1]
		if s.jammed and s.jammed == static then
			s.jammed = nil
			s.wait(1)
		end
		for _, flight in puzzle.flights do
			if flight.isGhost and names[flight.callsign].Visible then
				s.wait(TAP)
				if static.Visible then
					break
				end
				local button = names[flight.callsign]
				local mark = button:GetChildren()[1]
				s.press(names.Sheet, button.Position.X.Offset + mark.Position.X.Offset + 6, button.Position.Y.Offset + mark.Position.Y.Offset - 5)
			end
		end
		for _ = 1, 6 do
			s.wait(0.1)
			if static.Visible then
				s.jammed = static
				s.dodged = (s.dodged or 0) + 1
				s.wait(0.5)
				break
			end
		end
	end
end

function Players.Firewall(s)
	local tiles = s.all("TextButton")
	for _ = 1, 400 do
		if s.wins > 0 then
			return
		end
		local target
		for _, tile in tiles do
			if tile.Text == "!" then
				target = tile
				break
			end
		end
		if not target then
			s.wait(1 / 30)
			continue
		end
		s.wait(FIND + TAP)
		if target.Text == "!" then
			s.press(target)
		end
	end
end

local function readWorm(s)
	local puzzle = s.puzzles[#s.puzzles]
	local knobs, steel = {}, {}
	for _, button in s.all("TextButton") do
		if button.ZIndex == 4 then
			table.insert(knobs, button)
			steel[#knobs] = isSize(button:GetChildren()[1], 8, 18) or nil
		end
	end
	return puzzle, knobs, steel
end

local function wormAnswer(s, puzzle, steel, infected)
	local Puzzle = s.IsolatePuzzle
	for one = 1, #puzzle.edges do
		for two = one + 1, #puzzle.edges do
			if not steel[one] and not steel[two] and Puzzle.isolated(puzzle, { [one] = true, [two] = true }, infected) then
				return { one, two }
			end
		end
	end
	return nil
end

function Players.Isolate(s)
	for _ = 1, 6 do
		if s.wins > 0 then
			return
		end
		local puzzle, knobs, steel = readWorm(s)
		local sheet
		for _, button in s.all("TextButton") do
			sheet = if button.ZIndex == 10 then button else sheet
		end
		local hard = 0
		for _ in steel do
			hard += 1
		end
		s.wait(0.6 + 0.25 * #puzzle.edges + 0.15 * hard)
		for _, index in assert(wormAnswer(s, puzzle, steel), "no way to stop it") do
			s.wait(FIND + TAP)
			local at = knobs[index].Position
			s.press(sheet, at.X.Offset + 7, at.Y.Offset - 7)
		end
		s.wait(0.4)
	end
end

-- What the coordinator's plan asks for: about 5 to 7 seconds at the first level,
-- 11 to 14 at the last, a second or so either way.
local ORDER = { "Breakers", "Valves", "Lockout", "Radar", "Firewall", "Isolate" }
local MODEL = {}

return function(t)
	for _, name in ORDER do
		t.test(`{name}: can always be done, takes longer each level, and never a slip for one who knows it`, function()
			local row = {}
			for level = 1, 5 do
				local sum, taps, longest = 0, 0, 0
				for seed = 1, SEEDS do
					local s = setup(name, level, seed * 7717)
					Players[name](s)
					t.eq(s.wins, 1, `level {level}, seed {seed}: not done after {s.at} s`)
					t.eq(s.slips, 0, `level {level}, seed {seed}: slips`)
					s.stop()
					sum += s.wonAt
					taps += s.taps
					longest = math.max(longest, s.wonAt)
				end
				row[level] = { seconds = sum / SEEDS, taps = taps / SEEDS, longest = longest }
			end
			MODEL[name] = row
			for level = 1, 4 do
				t.ok(row[level + 1].seconds > row[level].seconds, `level {level + 1} is over sooner than level {level}`)
			end
			t.ok(row[1].seconds >= 4 and row[1].seconds <= 7.5, `level 1 takes {row[1].seconds}`)
			t.ok(row[5].seconds >= 10 and row[5].seconds <= 14.5, `level 5 takes {row[5].seconds}`)
			t.ok(row[5].longest < 19, `level 5 can take {row[5].longest}`)
		end)

		t.test(`{name}: somebody slow gets there too`, function()
			for level = 1, 5 do
				for seed = 1, 8 do
					local s = setup(name, level, seed * 331, { pace = 1.6 })
					Players[name](s)
					t.eq(s.wins, 1, `level {level}, seed {seed}`)
					s.stop()
				end
			end
		end)
	end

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

	t.test("ghost flights: the skies leave room for a thumb", function()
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
			MODEL["room" .. level] = { least, sum / SEEDS }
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

	t.test("without isShort it is the long game, unchanged in size", function()
		local s = setup("Lockout", 5, 3, { isLong = true })
		t.eq(#readCables(s), 8)
		s.stop()
		s = setup("Radar", 5, 3, { isLong = true })
		t.eq(#s.all("TextButton"), 8)
		s.stop()
		s = setup("Breakers", 1, 3, { isLong = true })
		t.eq(#s.all("TextButton"), 4)
		s.stop()
	end)

	t.test("ghost flights: EON jams the shot and hides the ghost in a real plane's place", function()
		for level = 1, 5 do
			for _, isLong in { false, true } do
				local s = setup("Radar", level, 21, { isLong = isLong })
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

	t.test("ghost flights: wait, and EON takes another plane, but never all of them", function()
		for level = 1, 5 do
			for _, isLong in { false, true } do
				local s = setup("Radar", level, 5, { isLong = isLong })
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

	t.test("code lock: EON works a locked wheel loose, a few times and no more", function()
		local function letterOf(button)
			for _, frame in button:GetChildren() do
				if frame:IsA("Frame") and frame.ClipsDescendants then
					for _, label in frame:GetChildren() do
						if label:IsA("TextLabel") and math.abs(label.Position.Y.Offset - 45) < 12 then
							return label.Text
						end
					end
				end
			end
			return nil
		end
		for level = 1, 5 do
			local s = setup("Decrypt", level, 31, { isLong = true })
			local wheels = s.all("TextButton")
			local wants = {}
			for _, box in s.all("Frame", function(part)
				return isSize(part, 60, 48)
			end) do
				table.insert(wants, box:GetChildren()[1].Text == "" and "" or box:FindFirstChildOfClass("TextLabel").Text)
			end
			local function isLocked(wheel)
				return wheel:FindFirstChildOfClass("TextLabel").Text == "LOCKED"
			end
			local loose, was = 0, {}
			-- Holds the last wheel back, so that it cannot be over too soon.
			for _ = 1, 30 * 60 do
				local locked = 0
				for index, wheel in wheels do
					local now = isLocked(wheel)
					if was[index] and not now then
						loose += 1
						-- It cannot just be pressed again: it is still on its letter.
						s.press(wheel)
						t.ok(not isLocked(wheel), "locked again at once")
					end
					was[index] = now
					if index < #wheels and not now and letterOf(wheel) == wants[index] then
						s.press(wheel)
						was[index] = isLocked(wheel)
					end
					locked += if was[index] then 1 else 0
				end
				s.wait(1 / 30)
			end
			t.eq(loose, ({ 1, 1, 2, 2, 3 })[level], `level {level}`)
			for _ = 1, 30 * 20 do
				if s.wins == 0 and letterOf(wheels[#wheels]) == wants[#wheels] then
					s.press(wheels[#wheels])
				end
				s.wait(1 / 30)
			end
			t.eq(s.wins, 1, `level {level} can still be won`)
			s.stop()
		end
	end)

	t.test("system crash: from the second hit on the zone slides, and it can still be done", function()
		for level = 1, 5 do
			local s = setup("Reboot", level, 11, { isLong = true })
			local sheet = s.area:FindFirstChild("TapAnywhere", true)
			local marker = s.all("Frame", function(part)
				return isSize(part, 5, 80)
			end)[1]
			local zone = s.all("Frame", function(part)
				return part.ZIndex == 2 and part.Size.Y.Offset == 64
			end)[1]
			t.ok(marker and zone, "marker and zone")
			local hits, slid = 0, 0
			for _ = 1, 30 * 90 do
				if s.wins > 0 then
					break
				end
				local before, heard = zone.Position.X.Offset, s.heard.Good or 0
				if math.abs(marker.Position.X.Offset - before) < zone.Size.X.Offset * 0.3 then
					s.press(sheet)
				end
				if (s.heard.Good or 0) > heard then
					hits += 1
					s.wait(0.5)
				else
					s.wait(1 / 30)
					if hits >= 2 then
						slid = math.max(slid, math.abs(zone.Position.X.Offset - before))
					end
				end
			end
			t.eq(s.wins, 1, `level {level}`)
			t.ok(slid > 0.5, `level {level}: it stays put`)
			s.stop()
		end
	end)

	t.test("wires: two loose ends trade places from the first level on", function()
		for level = 1, 5 do
			local s = setup("Splice", level, 9, { isLong = true })
			local before = {}
			for index, button in s.all("TextButton") do
				before[index] = button.Position.Y.Offset
			end
			s.wait(9)
			local moved = 0
			for index, button in s.all("TextButton") do
				moved += if math.abs(button.Position.Y.Offset - before[index]) > 10 then 1 else 0
			end
			t.ok(moved >= 2, `level {level}: nothing moved`)
			s.stop()
		end
	end)

	-- HUNT_TABLE=1 lune run tests_pure/run hunt_games
	if process.env.HUNT_TABLE then
		print("game        level 1       level 2       level 3       level 4       level 5       (seconds, taps, longest)")
		for _, name in ORDER do
			local cells = {}
			for level, cell in MODEL[name] or {} do
				cells[level] = string.format("%4.1f %4.1f %4.1f", cell.seconds, cell.taps, cell.longest)
			end
			print(string.format("%-10s", name) .. table.concat(cells, " |"))
		end
		for level = 1, 5 do
			local gap = MODEL["room" .. level]
			print(`flights at level {level}: at least {gap and gap[1] // 1} px apart, {gap and gap[2] // 1} on average`)
		end
	end
end
