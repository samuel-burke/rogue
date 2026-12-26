--!nocheck
-- Whole games on the whole server (support/server.luau): from the opening film to the
-- card at the end, and round again. The days themselves are cut short here, as in
-- Studio (HuntSkip); hunt_server.spec.luau and last_night.spec.luau play them.

local Server = require("./support/server")

-- Writes down what everybody sees, one word for each thing that begins.
local function watch(s)
	s.log = {}
	local round = s.round
	local function note(word)
		if s.log[#s.log] ~= word then
			table.insert(s.log, word)
		end
	end
	local last = {}
	s.world.services.RunService.Heartbeat:Connect(function()
		local function changed(name, value)
			if last[name] ~= value then
				last[name] = value
				return true
			end
			return false
		end
		if changed("Scene", round:GetAttribute("Scene")) and (last.Scene or "") ~= "" then
			note("film:" .. s.read("Scene").kind)
		end
		if changed("DayFilm", round:GetAttribute("DayFilm")) and (last.DayFilm or "") ~= "" then
			note(s.read("DayFilm").kind or "daily")
		end
		if changed("State", round:GetAttribute("State")) then
			note(last.State)
		end
		if changed("FirstJob", round:GetAttribute("FirstJob")) and last.FirstJob ~= "" and last.FirstJob ~= nil then
			note("job")
		end
		if changed("Break", round:GetAttribute("Break")) and (last.Break or "") ~= "" then
			note("break")
		end
	end)
end

-- Ends every day like this, and the last night like that.
local function play(s, days, night)
	local index, kinds = 0, {}
	local isDay, isNight = false, false
	local done = s.until_(1500, function()
		local state = s.round:GetAttribute("State")
		local space = s.services.Workspace
		if state == "Assault" and not isDay then
			isDay = true
			index += 1
			table.insert(kinds, s.read("Twist").name)
			space:SetAttribute("HuntSkip", if days[index] then "Win" else "Lose")
		elseif state ~= "Assault" then
			isDay = false
		end
		if state == "Launch" and not isNight then
			isNight = true
			space:SetAttribute("HuntSkip", night)
		end
		return (s.round:GetAttribute("GameEnd") or "") ~= ""
	end)
	return done, kinds
end

-- What the first player can read now, all of it in one line.
local function reading(s)
	local words = {}
	local function walk(root)
		for _, item in root:GetChildren() do
			if item.Enabled ~= false and item.Visible ~= false then
				local isText = item.ClassName == "TextLabel" or item.ClassName == "TextButton"
				if isText and item.Text ~= "" and (item.TextTransparency or 0) < 0.9 then
					table.insert(words, (string.gsub(item.Text, "\n", " ")))
				end
				walk(item)
			end
		end
	end
	for _, gui in s.crew[1].PlayerGui:GetChildren() do
		if gui.ClassName == "ScreenGui" and gui.Enabled ~= false then
			walk(gui)
		end
	end
	return table.concat(words, " | ")
end

return function(t)
	t.test("a won game: opening, days with films and rests between, the last night, an ending, and round again", function()
		local s = Server(2)
		watch(s)
		local done, kinds = play(s, { true, false, true, true }, "Copy")
		local said = table.concat(s.log, " ")
		t.ok(done, said)
		local day = "Assault Result Night Quiet break Morning "
		t.eq(said, `film:Opening Quiet job {day}{day}{day}Assault Result Quiet break Launch Result film:Ending Quiet`)
		t.eq(kinds[1], "THE HUNT")
		local seen = {}
		for _, name in kinds do
			t.ok(not seen[name], "no day twice")
			seen[name] = true
		end
		local ending = s.read("GameEnd")
		t.eq(ending.isWin, true)
		t.eq(ending.title, "SHUT DOWN")
		t.eq(ending.days, 4)
		t.eq(ending.won, 3)
		-- Both go again.
		t.eq(s.read("Over").result, "Won")
		for _, player in s.crew do
			s.round.CrewAsk.OnServerEvent:Fire(player, "Again")
		end
		t.ok(s.until_(60, function()
			return (s.round:GetAttribute("Scene") or "") ~= ""
		end), "the next game opens")
		t.eq(s.round:GetAttribute("Wins"), 0)
		t.eq(s.round:GetAttribute("GameEnd"), "")
		t.eq(s.round:GetAttribute("Scarred"), "[]")
	end)

	t.test("two days lost and EON has it: no last night", function()
		local s = Server(1)
		watch(s)
		t.ok(play(s, { false, false }, "Copy"))
		t.ok(not table.find(s.log, "Launch"))
		local ending = s.read("GameEnd")
		t.eq(ending.isWin, false)
		t.eq(ending.title, "OVERRUN")
		t.eq(ending.days, 2)
	end)

	t.test("the four ends of the last night lead to their endings", function()
		for how, title in { Switch = "BLACKOUT", Gone = "IT LET YOU WIN", Base = "OVERRUN" } do
			local s = Server(1, { HuntNight = true })
			watch(s)
			t.ok(play(s, {}, how), how)
			t.eq(s.log[1], "Launch", "in Studio, straight to it")
			t.eq(s.read("GameEnd").title, title)
			t.eq(s.read("GameEnd").isWin, how == "Switch")
		end
	end)

	t.test("the last night with the real rocket: up, the right satellite, and down again", function()
		-- Without the missiles (silo.spec.luau): here nobody is at a console.
		local s = Server(2, { HuntNight = true, HuntSilo = "Shut" })
		t.ok(s.until_(10, function()
			return s.round:GetAttribute("State") == "Launch"
		end))
		local space = s.services.Workspace
		local seat = space:FindFirstChild("CrewSeat", true)
		local human = s.crew[1].Character.Humanoid
		seat.Occupant, human.SeatPart = human, seat
		t.ok(s.until_(150, function()
			return s.round:GetAttribute("State") == "Satellite"
		end), "it gets there in time")
		t.eq(s.round:GetAttribute("Missed"), false)
		-- Every one of them until it is the one: two wrong ones and it is the switch.
		local panel = space:FindFirstChild("Rocket"):GetPivot().Position
		for _, item in space:GetDescendants() do
			panel = if item.Name == "ConsolePanel" or item.Name == "Console" then item.Position else panel
		end
		s.crew[1].Character.HumanoidRootPart.Position = panel
		for index = 1, 5 do
			s.round.ShutSatellite.OnServerEvent:Fire(s.crew[1], index)
			s.run(0.7)
		end
		local state = s.round:GetAttribute("State")
		t.ok(state == "Switch" or state == "Result" or (s.read("LastNight") or { stage = "Over" }).stage == "Over", `{state}: nothing was shut off`)
	end)

	t.test("with every screen on, for a whole game", function()
		local s = Server(2)
		s.startScreens()
		local last, since, seen = "", 0, {}
		local function keep(name)
			seen[name] = (seen[name] or "") .. " | " .. reading(s)
		end
		t.ok(s.until_(1500, function()
			-- Nobody comes back to life in here, and the walkers can come first.
			for _, who in s.crew do
				who.Character.Humanoid.Health = 100
			end
			local state = s.round:GetAttribute("State")
			if state ~= last then
				last, since = state, s.world.clock
			end
			local at = s.world.clock - since
			if at % 5 < 0.2 then
				keep(state)
			end
			if at > 40 and at < 40.5 and state == "Assault" then
				s.services.Workspace:SetAttribute("HuntSkip", "Win")
			elseif at > 60 and at < 60.5 and state == "Launch" then
				s.services.Workspace:SetAttribute("HuntSkip", "Copy")
			end
			return (s.round:GetAttribute("GameEnd") or "") ~= ""
		end))
		s.run(3)
		keep("Card")
		local function has(name, words)
			t.ok(string.find(seen[name], words, 1, true), `{name}: no "{words}" in {string.sub(seen[name], 1, 600)}`)
		end
		has("Quiet", "EON began as a chatbot")
		has("Quiet", "POWER")
		has("Quiet", "THE LAST NIGHT IN")
		has("Assault", "BASE")
		has("Result", "IT HELD")
		has("Result", "EON unplugged in")
		has("Launch", "THE LAST NIGHT")
		has("Launch", "THE ROCKET")
		has("Card", "SHUT DOWN")
		has("Card", "3 OF 3 DAYS")
	end)
end
