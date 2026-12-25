--!nocheck
-- A hand that plays the mini games in the pretend Roblox: it looks, thinks and
-- taps at a set pace. Used by the hunt_games specs.
--
-- 0.35 s for each tap. Before a tap it also has to find what to press, and before
-- the first one it has to read the panel. Those are guesses, below.

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Pretend = require("./roblox")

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
	options = options or {}
	-- `pace` is how slow the hand is, `err` how often it does the wrong thing.
	local s = { world = world, area = area, slips = 0, wins = 0, taps = 0, at = 0, pace = options.pace or 1, err = options.err or 0, heard = {} }
	-- Its own dice, so that its mistakes do not move the game's.
	local dice = seed % 2147483646 + 1
	for _ = 1, 3 do
		dice = dice * 48271 % 2147483647
	end
	function s.roll()
		dice = dice * 48271 % 2147483647
		return dice / 2147483647
	end
	function s.isWrong()
		return s.err > 0 and s.roll() < s.err
	end
	function s.pick(list)
		return list[1 + math.floor(s.roll() * #list)]
	end
	local puzzles = {}
	for _, file in { "RadarPuzzle", "IsolatePuzzle", "ManifestPuzzle" } do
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
	-- Where the worm has been and what is cut, as the screen has it.
	local nextHop = s.IsolatePuzzle.nextHop
	s.IsolatePuzzle.nextHop = function(puzzle, cut, infected)
		s.cut, s.infected = cut, infected
		return nextHop(puzzle, cut, infected)
	end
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
				s.press(if s.isWrong() then s.pick(plates) else plates[list[1]])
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
		while look(target) ~= "Shut" and warned < 0.3 * s.pace and s.wins == 0 do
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
		-- Its signal can jump, so it looks before each cable, and sees it a moment late.
		for index, rope in ropes do
			local _, _, _, hotNow = readCables(s)
			if hotNow[index] and rope.Size.Y.Offset > 105 then
				s.wait(FIND)
				if s.isWrong() then
					local wrong = s.pick(buttons)
					if not hot[table.find(buttons, wrong)] then
						s.wait(TAP)
						s.press(wrong)
					end
				end
				for _ = 1, 4 do
					local _, _, _, seen = readCables(s)
					s.wait(TAP)
					if slam.TextSize == 38 or rope.Size.Y.Offset < 100 or not seen[index] then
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
	for _ = 1, 400 do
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
		-- All down: the next sky is on its way.
		local isClear = true
		for _, flight in puzzle.flights do
			isClear = isClear and not (flight.isGhost and names[flight.callsign].Visible)
		end
		if isClear then
			s.wait(0.05)
			continue
		end
		-- One has jammed its own quarter.
		for _ = 1, 20 do
			if not s.area:FindFirstChild("Sector", true).Visible then
				break
			end
			s.wait(0.1)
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
				if s.isWrong() then
					button = names[s.pick(puzzle.flights).callsign]
				end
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
		if s.isWrong() then
			-- The blue one beside it, or thin air.
			for _, tile in tiles do
				if tile:FindFirstChildOfClass("Frame").Visible then
					target = tile
				end
			end
			s.press(target)
		elseif target.Text == "!" then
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

-- The fewest links to have cut, wherever the worm is. Those that are cut already come
-- first when there is a choice.
local function wormAnswer(s, puzzle, steel, infected, cut)
	local Puzzle = s.IsolatePuzzle
	local best, bestNew
	local function try(from, left, set, new)
		if left == 0 then
			if (not best or new < bestNew) and Puzzle.isolated(puzzle, set, infected) then
				best, bestNew = table.clone(set), new
			end
			return
		end
		for index = from, #puzzle.edges do
			if not steel[index] then
				set[index] = true
				try(index + 1, left - 1, set, new + (if cut and cut[index] then 0 else 1))
				set[index] = nil
			end
		end
	end
	for many = 1, 3 do
		try(1, many, {}, 0)
		if best then
			local list = {}
			for index in best do
				table.insert(list, index)
			end
			table.sort(list)
			return list
		end
	end
	return nil
end

function Players.Isolate(s)
	local seen
	for _ = 1, 14 do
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
		-- A look at the whole of a new one, and a shorter one when something changed.
		s.wait(if seen == puzzle then 0.6 else 0.6 + 0.25 * #puzzle.edges + 0.15 * hard)
		seen = puzzle
		if s.infected and s.infected[puzzle.target] then
			s.wait(0.2) -- it is in, and starts over
			continue
		end
		local _, _, now = readWorm(s)
		local plan = wormAnswer(s, puzzle, now, s.infected, s.cut)
		assert(plan, "no way to stop it")
		local function press(index)
			s.wait(FIND + TAP)
			if s.wins == 0 and s.puzzles[#s.puzzles] == puzzle then
				local at = (if s.isWrong() then s.pick(knobs) else knobs[index]).Position
				s.press(sheet, at.X.Offset + 7, at.Y.Offset - 7)
			end
		end
		-- Cuts of no use come back first.
		for index in table.clone(s.cut) do
			if not table.find(plan, index) then
				press(index)
			end
		end
		for _, index in plan do
			local _, _, hardNow = readWorm(s)
			if s.cut[index] then
				continue
			elseif hardNow[index] then
				break -- EON was quicker
			end
			press(index)
		end
		s.wait(0.4)
	end
end

-- The delivery papers that are up. The screen's own truth is in the puzzle.
local function readPapers(s)
	local puzzle = s.puzzles[#s.puzzles]
	local rows = {}
	for index in puzzle.rows do
		rows[index] = s.area:FindFirstChild("Row" .. index, true)
	end
	return puzzle, rows, s.area:FindFirstChild("Release", true)
end

-- A row that is held back is red.
local function isHeldRow(row)
	local color = row.BackgroundColor3
	return color.R > color.G * 2
end

function Players.Manifest(s)
	s.wait(1)
	local looked = {}
	for _ = 1, 30 do
		local puzzle, rows, release = readPapers(s)
		for index, row in rows do
			if s.wins > 0 then
				return
			end
			-- A fingerprint to find in the ledger, or not. Once read, a glance is
			-- enough unless it has changed.
			local print_ = puzzle.rows[index].print
			s.wait(if looked[index] == print_ then 0.05 else 0.5 + 0.02 * #puzzle.ledger)
			looked[index] = puzzle.rows[index].print
			if (s.ManifestPuzzle.isTampered(puzzle, index) ~= isHeldRow(row)) ~= s.isWrong() then
				s.wait(TAP)
				s.press(row)
				s.wait(0.1)
			end
		end
		s.wait(TAP)
		local isRight = true
		for index, row in rows do
			isRight = isRight and s.ManifestPuzzle.isTampered(puzzle, index) == isHeldRow(row)
		end
		-- Somebody who can be wrong does not always see that a row has changed.
		if isRight or (s.err > 0 and s.roll() < 0.25) then
			s.press(release)
			s.wait(0.4)
		end
	end
end

local function readGauges(s)
	local gauges = s.all("TextButton")
	local function value(gauge)
		for _, part in gauge:GetDescendants() do
			if part:IsA("Frame") and isSize(part, 58, 3) then
				return 1 - part.Position.Y.Scale
			end
		end
		error("no needle")
	end
	return gauges, value
end

-- Vents the fullest one that is too high, and lets go in the middle of the green.
function Players.Pressure(s)
	local gauges, value = readGauges(s)
	s.wait(0.6)
	for _ = 1, 200 do
		if s.wins > 0 then
			return
		end
		local worst, most = nil, 0.58
		for _, gauge in gauges do
			if value(gauge) > most then
				worst, most = gauge, value(gauge)
			end
		end
		if not worst then
			s.wait(1 / 30)
			continue
		end
		s.wait(TAP)
		local touch = s.press(if s.isWrong() then s.pick(gauges) else worst)
		for _ = 1, 60 do
			-- The eye is a little behind.
			if value(worst) < 0.4 + 0.12 * s.pace or s.wins > 0 then
				break
			end
			s.wait(1 / 30 / s.pace)
		end
		s.wait(0.2)
		s.release(touch)
	end
end

-- SOMEBODY WHO DOES NOT LOOK ----------------------------------------------------------

-- Fast hands and no thought, for the simulator and for the tests: a game that this wins
-- at the harder levels is too easy. Each has one or two lazy ways to go about it, and
-- the better one counts. They stop after `most` seconds.
local Careless = {}

local function mash(s, most, turn)
	s.wait(0.4)
	local count = 0
	while s.wins == 0 and s.at < most do
		count += 1
		s.wait(TAP)
		if s.wins == 0 then
			turn(count)
		end
	end
end

Careless.Breakers = {
	function(s, most)
		local plates = readBreakers(s)
		mash(s, most, function()
			s.press(s.pick(plates))
		end)
	end,
}
Careless.Lockout = {
	-- Down the row, over and over.
	function(s, most)
		mash(s, most, function(count)
			local buttons, slam = readCables(s)
			if slam.TextSize == 38 then
				s.press(slam)
				s.wait(1)
			else
				s.press(buttons[(count - 1) // 2 % #buttons + 1])
			end
		end)
	end,
}
Careless.Radar = {
	-- Every plane, one after the other.
	function(s, most)
		mash(s, most, function(count)
			local list = s.all("TextButton", function(button)
				return button.Name ~= "Sheet" and button.Visible
			end)
			local button = list[count % #list + 1]
			local mark = button:GetChildren()[1]
			s.press(s.area:FindFirstChild("Sheet", true), button.Position.X.Offset + mark.Position.X.Offset, button.Position.Y.Offset + mark.Position.Y.Offset)
		end)
	end,
}
Careless.Firewall = {
	-- Anything that lights up.
	function(s, most)
		local tiles = s.all("TextButton")
		mash(s, most, function()
			for _, tile in tiles do
				if tile.Text == "!" or tile:FindFirstChildOfClass("Frame").Visible then
					s.press(tile)
					return
				end
			end
		end)
	end,
}
local function cutter(s, most, pick)
	mash(s, most, function(count)
		local _, knobs = readWorm(s)
		local at = pick(knobs, count).Position
		local sheet
		for _, button in s.all("TextButton") do
			sheet = if button.ZIndex == 10 then button else sheet
		end
		s.press(sheet, at.X.Offset, at.Y.Offset)
	end)
end
Careless.Isolate = {
	function(s, most)
		cutter(s, most, function(knobs)
			return s.pick(knobs)
		end)
	end,
	-- Only those beside the amber box, on the right.
	function(s, most)
		cutter(s, most, function(knobs, count)
			local list = table.clone(knobs)
			table.sort(list, function(a, b)
				return a.Position.X.Offset > b.Position.X.Offset
			end)
			return list[count % 4 + 1]
		end)
	end,
	-- The same, but not the steel ones.
	function(s, most)
		cutter(s, most, function(knobs, count)
			local _, _, steel = readWorm(s)
			local list = {}
			for index, knob in knobs do
				if not steel[index] then
					table.insert(list, knob)
				end
			end
			table.sort(list, function(a, b)
				return a.Position.X.Offset > b.Position.X.Offset
			end)
			return list[count % 3 + 1]
		end)
	end,
}
Careless.Manifest = {
	-- All of them, then RELEASE.
	function(s, most)
		mash(s, most, function(count)
			local _, rows, release = readPapers(s)
			local turn = (count - 1) % (#rows + 1) + 1
			s.press(rows[turn] or release)
		end)
	end,
	-- One at random, then RELEASE.
	function(s, most)
		mash(s, most, function(count)
			local _, rows, release = readPapers(s)
			s.press(if count % 2 == 0 then release else s.pick(rows))
		end)
	end,
}
Careless.Pressure = {
	-- One after the other, for as long each.
	function(s, most)
		local gauges = readGauges(s)
		mash(s, most, function(count)
			local touch = s.press(gauges[count % #gauges + 1])
			s.wait(0.5)
			s.release(touch)
		end)
	end,
}
Careless.Valves = {
	-- Never lets go.
	function(s, most)
		local input = s.world.services.UserInputService
		local wheels = s.all("Frame", function(part)
			return isSize(part, 132, 132)
		end)
		mash(s, most, function()
			for _, wheel in wheels do
				local color = wheel:FindFirstChildOfClass("UIStroke").Color
				if color.G > 0.95 and color.R < 0.5 then
					continue
				end
				local slips, angle = s.slips, 0
				local touch = s.press(wheel, 166, 66)
				wheel.AbsolutePosition, wheel.AbsoluteSize = roblox.Vector2.new(0, 0), roblox.Vector2.new(132, 132)
				for _ = 1, 30 * 6 do
					color = wheel:FindFirstChildOfClass("UIStroke").Color
					if s.slips > slips or s.wins > 0 or (color.G > 0.95 and color.R < 0.5) then
						break
					end
					angle += TURN * math.pi * 2 / 30
					touch.Position = roblox.Vector3.new(66 + math.cos(angle) * 60, 66 + math.sin(angle) * 60, 0)
					input.InputChanged:Fire(touch)
					s.world.run(1 / 30, 1 / 30)
					s.at += 1 / 30
				end
				s.release(touch)
				return
			end
		end)
	end,
}

-- What the coordinator's plan asks for: about 5 to 7 seconds at the first level,
-- 11 to 14 at the last, a second or so either way.

-- Can each game be done, every time, and how long does it take somebody who knows
-- it? HUNT_TABLE=1 lune run tests_pure/run games_a games_b prints what it took.
local function always(t, names)
	for _, name in names do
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
			if process.env.HUNT_TABLE then
				local line = string.format("%-10s", name)
				for level = 1, 5 do
					line ..= string.format("%5.1f %4.1f %4.1f", row[level].seconds, row[level].taps, row[level].longest)
				end
				print(line .. "   (seconds, taps, longest, for each level)")
			end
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
end

return { setup = setup, isSize = isSize, readBreakers = readBreakers, toThrow = toThrow, readCables = readCables, skyOf = skyOf, readWorm = readWorm, wormAnswer = wormAnswer, Enum = Enum, TAP = TAP, FIND = FIND, THINK = THINK, TURN = TURN, PHONE = PHONE, THUMB = THUMB, SEEDS = SEEDS, Players = Players, Careless = Careless, readPapers = readPapers, isHeldRow = isHeldRow, readGauges = readGauges, always = always }
