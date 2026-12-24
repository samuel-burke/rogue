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

return { setup = setup, isSize = isSize, readBreakers = readBreakers, toThrow = toThrow, readCables = readCables, skyOf = skyOf, readWorm = readWorm, wormAnswer = wormAnswer, Enum = Enum, TAP = TAP, FIND = FIND, THINK = THINK, TURN = TURN, PHONE = PHONE, THUMB = THUMB, SEEDS = SEEDS, Players = Players, always = always }
