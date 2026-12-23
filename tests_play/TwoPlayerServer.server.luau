-- Test build only. Two players go through a whole game. Start it from Edit:
--   game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "TwoPlayers")
-- It gives back a report.
local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

if StudioTestService:GetTestArgs() ~= "TwoPlayers" then
	return
end
local ask = Instance.new("RemoteFunction")
ask.Name = "TwoPlayerTest"
ask.Parent = ReplicatedStorage

local report: { string } = {}
local began = os.clock()
-- Under twelve minutes, whatever happens. The six games for two take about 90
-- seconds of it, and the assault the last player waits for about 30.
local BUDGET = 680
local deadline = began + BUDGET
local passes, fails = 0, 0
local function say(text: string)
	table.insert(report, `{math.floor(os.clock() - began)}s {text}`)
	print("TWO", text)
end
local function check(name: string, ok: boolean)
	if ok then
		passes += 1
	else
		fails += 1
	end
	say(`{if ok then "PASS" else "FAIL"} {name}`)
	if not ok then
		-- Where everybody was, as most checks need somebody in the right place.
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			say(`     {player.Name} at {character and character:GetPivot().Position}, health {humanoid and humanoid.Health}`)
		end
	end
end

local round = ReplicatedStorage:WaitForChild("Round")
local function state(): string
	return round:GetAttribute("State") :: string
end
local function waitFor(wanted: { string }, seconds: number): boolean
	local giveUp = math.min(os.clock() + seconds, deadline)
	while os.clock() < giveUp do
		if table.find(wanted, state()) then
			return true
		end
		task.wait(0.1)
	end
	say(`waited {seconds}s for {table.concat(wanted, "/")}, still {state()}`)
	return false
end
round:GetAttributeChangedSignal("State"):Connect(function()
	say(`  now {state()}, base {round:GetAttribute("Integrity")}, {round:GetAttribute("Outcome")}`)
end)
-- EON must not end a round the test is in the middle of. The server's modules
-- are shared with this script, so no hazard opens by itself (the one five
-- seconds in, or one a strike or EON's clock forces), and the assault's own
-- damage function mends the base. The flood check asks by attribute, which
-- still works.
local Hazards = require(game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Hazards")) :: any
local hazardRules: any = nil
local startHazards = Hazards.start
Hazards.start = function(rules: any, first: number)
	hazardRules = rules
	startHazards(rules, first)
end
Hazards.open = function() end
Hazards.force = function(_kind: string) end
Workspace:SetAttribute("TakeoverSpeed", 0)
-- A client can take most of a minute to load, with the fight already running.
Workspace:SetAttribute("AssaultSeconds", 300)
Workspace:SetAttribute("CaseMinPlayers", 2)

local assaults = 0
local function holdAtAssault()
	if state() ~= "Assault" then
		return
	end
	assaults += 1
	local mine = assaults
	Workspace:SetAttribute("Strike", "Hold")
	-- In case the above did not take: they open five seconds in.
	task.delay(6, function()
		if mine == assaults and state() == "Assault" then
			Workspace:SetAttribute("Hazard", "Hold")
		end
	end)
end
round:GetAttributeChangedSignal("State"):Connect(holdAtAssault)
holdAtAssault()
task.spawn(function()
	while true do
		-- Only in an assault: in a case, damage is time on the clock.
		if hazardRules and state() == "Assault" then
			pcall(hazardRules.onDamage, -100, "Test")
		end
		task.wait(0.2)
	end
end)

-- Empty, not an error, when there is nothing to read yet.
local function decode(name: string): any
	local ok, value = pcall(function()
		return HttpService:JSONDecode(round:GetAttribute(name) :: string)
	end)
	return if ok and type(value) == "table" then value else {}
end
-- An error fails this part only.
-- Only some parts: set the Workspace attribute TwoPlayerOnly to their names,
-- with commas, before the test.
local only = Workspace:GetAttribute("TwoPlayerOnly")
local function section(name: string, body: () -> ())
	if type(only) == "string" and not table.find(string.split(only, ","), name) then
		return
	end
	if os.clock() >= deadline then
		check(`{name} (out of time)`, false)
		return
	end
	local ok, message = pcall(body)
	if not ok then
		check(`{name} stopped: {message}`, false)
	end
end

local CASE = { "Alert", "Hunt", "Losing", "Silence" }
local ROUND = { "Alert", "Hunt", "Losing", "Silence", "Assault" }

local function solveCables(): { string }
	local clues = {}
	for _, screen in decode("Screens") do
		table.insert(clues, screen.note)
	end
	local solution: { string } = {}
	local function fits(order: { string }): boolean
		local p: { [string]: number } = {}
		for i, c in order do
			p[c] = i
		end
		for _, clue in clues do
			local n = {}
			for word in string.gmatch(clue, "%u%u%u+") do
				table.insert(n, word)
			end
			local a, b = p[n[1]], p[n[2] or ""]
			local ok = true
			if string.find(clue, "not first and not last") then
				ok = a ~= 1 and a ~= 5
			elseif string.find(clue, "before") then
				ok = a < b
			elseif string.find(clue, "right after") then
				ok = math.abs(a - b) == 1
			elseif string.find(clue, "Exactly one") then
				ok = math.abs(a - b) == 2
			else
				ok = math.abs(a - b) > 1
			end
			if not ok then
				return false
			end
		end
		return true
	end
	local function try(order: { string }, left: { string })
		if #left == 0 and fits(order) then
			solution = order
		end
		for i, c in left do
			local a, b = table.clone(order), table.clone(left)
			table.insert(a, c)
			table.remove(b, i)
			try(a, b)
		end
	end
	try({}, { "RED", "BLUE", "GREEN", "GOLD", "WHITE" })
	return solution
end

local function run()
	local giveUp = os.clock() + 60
	repeat
		task.wait(0.5)
		local ready = 0
		for _, player in Players:GetPlayers() do
			ready += if player.Character then 1 else 0
		end
	until ready == 2 or os.clock() > giveUp
	local all = Players:GetPlayers()
	check("two players in", #all == 2)
	if #all < 2 then
		say("the second player never got in: run it again")
		return
	end
	for _, player in all do
		ask:InvokeClient(player, "Problems") -- comes back once that client has loaded
	end
	say("both clients answer")
	local one, two = all[1], all[2]
	local function human(player: Player): Humanoid
		return (player.Character :: Model):WaitForChild("Humanoid") :: Humanoid
	end

	local consoles = Workspace:WaitForChild("CommandRoom"):WaitForChild("Consoles")
	local function strikes(): { any }
		return decode("Crises")
	end
	local function crisis(player: Player, action: string, id: number, extra: any?)
		ask:InvokeClient(player, "Fire", "RequestCrisis", action, id, extra)
	end
	local function goTo(player: Player, site: string)
		local marker = consoles:FindFirstChild(site) :: BasePart
		local Shared = ReplicatedStorage:WaitForChild("Shared")
		local spot = marker.Position + Vector3.new(0, 0, 2)
		if (require(Shared:WaitForChild("Config")) :: any).BiggerBase then
			-- The other one is inside a wall for half of them.
			local Base = require(Shared:WaitForChild("Base")) :: any
			spot = Base.standAt(Base.Consoles[site])
		end
		ask:InvokeClient(player, "Move", nil, CFrame.new(spot))
		task.wait(0.6)
	end
	-- Starts one kind alone and gives it back.
	local function strike(kind: string): any
		Workspace:SetAttribute("Strike", "Hold")
		task.wait(0.2)
		Workspace:SetAttribute("Strike", kind)
		task.wait(0.3)
		return strikes()[1]
	end
	local function isUntil(name: string): boolean
		return ((round:GetAttribute(name) or 0) :: number) > Workspace:GetServerTimeNow()
	end

	local Crisis = require(game:GetService("ServerScriptService").Server.Crisis) :: any
	section("opening", function()
		-- What goes wrong in the base has its own check, further down.
		check("opens with an assault", waitFor({ "Assault" }, 60))
		task.wait(1)
		check("the test holds the base", hazardRules ~= nil)
		check("different suits", one:GetAttribute("SuitName") ~= two:GetAttribute("SuitName"))
		check("phase starts at one", round:GetAttribute("Phase") == 1)
		check("next target is shown", round:GetAttribute("NextTarget") ~= "")
	end)
	section("giving up", function()
		-- Giving a system up is quick and costs something.
		local prices: { [string]: string } = { Breakers = "Blackout", Valves = "Heat", Lockout = "Blind" }
		if (require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config")) :: any).FiveSystems then
			prices.Manifest = "Ration"
			prices.Radar = "Grounded"
		end
		for kind, price in prices do
			local item = strike(kind)
			if not item then
				check(`{kind} given up`, false)
				continue
			end
			goTo(one, item.site)
			crisis(one, "Open", item.id)
			task.wait(0.4)
			crisis(one, "Dump", item.id)
			local giveUpBy = os.clock() + 3
			while os.clock() < giveUpBy and not (#strikes() == 0 and isUntil(price)) do
				task.wait(0.1)
			end
			check(`{kind} given up`, #strikes() == 0 and isUntil(price))
			if kind == "Radar" then
				check("grounded hides the next target", round:GetAttribute("NextTarget") == "")
			end
		end
	end)
	section("lost system", function()
		-- Losing one hands it over, and it can be taken back.
		local lost = strike("Breakers")
		if not lost then
			check("a lost system is held", false)
			return
		end
		goTo(one, lost.site)
		crisis(one, "Open", lost.id)
		task.wait(0.3)
		local tries = 0
		while round:GetAttribute("Owned") == "[]" and tries < 80 do
			tries += 1
			crisis(one, "Slip", lost.id)
			task.wait(0.35)
		end
		check("a lost system is held", round:GetAttribute("Owned") == '["POWER"]')
		local back = nil
		for _, item in strikes() do
			back = if item.retake then item else back
		end
		check("it can be taken back", back ~= nil)
		if back then
			crisis(one, "Open", back.id)
			task.wait(3)
			crisis(one, "Win", back.id)
			task.wait(0.5)
			check("taken back", round:GetAttribute("Owned") == "[]")
		end
	end)
	section("keys", function()
		-- Two keys, two people.
		local keys = strike("Keys")
		check("keys need two places", keys ~= nil and keys.partner ~= nil)
		if keys and keys.partner then
			goTo(one, keys.site)
			goTo(two, keys.partner)
			crisis(one, "Open", keys.id)
			crisis(two, "Open", keys.id)
			local from = os.clock()
			for _ = 1, 16 do
				crisis(one, "Hold", keys.id)
				crisis(two, "Hold", keys.id)
				task.wait(0.25)
			end
			local left = Crisis.peek()[1]
			if left then
				local users = 0
				for _ in left.users do
					users += 1
				end
				say(`     {left.kind} at {left.site.name} + {left.partner and left.partner.name}, {users} panels open, holding "{left.holding}", the turns took {math.floor((os.clock() - from) * 10) / 10}s`)
			end
			check("both keys stop it", #strikes() == 0)
		end
	end)
	-- THE SIX GAMES FOR TWO. Each is opened by its prompts and beaten through the
	-- real remote, by two players here and by one after the other has left.
	local Cyber = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Cyber")
	local function rulesOf(name: string): any
		return require(Cyber:WaitForChild(name) :: ModuleScript) :: any
	end
	-- The words that say who is who: the first console, the second, and alone.
	local DUOS = {
		{ kind = "RadarTwo", "SPOTTER", "GUNNER", "NO GUNNER" },
		{ kind = "IsolateTwo", "TOP HALF", "BOTTOM HALF", "TOP HALF: TURN OVER" },
		{ kind = "OverrideTwo", "CALL THE NUMBERS", "PRESS WHAT THEY CALL", "WATCH, THEN PRESS" },
		{ kind = "DecryptTwo", "READ THESE TO YOUR PARTNER", "READ THESE TO YOUR PARTNER", "NOBODY IS THERE. YOUR LETTERS" },
		{ kind = "BackupTwo", "YOU HAVE THE SCANNER", "YOU HAVE THE VAULT", "SCANNER AND VAULT" },
		{ kind = "ValvesTwo", "YOUR PARTNER'S PRESSURE", "YOUR PARTNER'S PRESSURE", "THIS PIPE'S PRESSURE" },
	}
	type Fire = (side: number, action: string, extra: any) -> ()
	-- Each gives back whether it went as it should. A lone player only does the
	-- part of the slow ones that needs the other end to be empty.
	local SOLVE: { [string]: (item: any, fire: Fire, isAlone: boolean, isDone: () -> boolean) -> boolean } = {
		RadarTwo = function(item, fire, isAlone, isDone)
			local Puzzle = rulesOf("RadarPuzzle")
			local duo = item.duo
			for index in duo.puzzle.flights do
				if not Puzzle.isGhost(duo.puzzle, index) then
					continue
				end
				fire(1, "Lock", index)
				task.wait(0.2)
				local giveUp = os.clock() + 8
				while not duo.down[index] and os.clock() < giveUp do
					-- Alone, it goes up by itself.
					if not isAlone and #duo.shots == 0 then
						fire(2, "Fire", index)
					end
					task.wait(0.3)
				end
			end
			return isDone()
		end,
		IsolateTwo = function(item, fire, _, isDone)
			local net = item.duo.net
			for index, link in net.links do
				if link.gap == net.gate and link.half > 0 then
					fire(link.half, "Link", index)
				end
			end
			return isDone()
		end,
		OverrideTwo = function(item, fire, _, isDone)
			local Rules = rulesOf("OverrideDuo")
			for turn = 1, Rules.ROUNDS do
				-- No key counts until the row has started to flash.
				while Workspace:GetServerTimeNow() < item.duo.showAt do
					task.wait(0.05)
				end
				for _, key in Rules.code(item.duo.seed, item.duo.level, turn) do
					fire(3 - Rules.watcher(turn), "Key", key)
				end
			end
			return isDone()
		end,
		DecryptTwo = function(item, fire, isAlone, isDone)
			local Rules = rulesOf("DecryptDuo")
			local duo = item.duo
			local giveUp = os.clock() + 14
			while not isDone() and os.clock() < giveUp do
				local clock = Workspace:GetServerTimeNow()
				for index, wheel in duo.wheels do
					-- Early in a letter's time, so it is still good when it lands.
					local part = Rules.turned(wheel, duo.began, clock) % 1
					if wheel.stopped == 0 and part < 0.5 and Rules.inWindow(wheel, duo.began, clock) == wheel.target then
						fire(Rules.sideOf(index), "Stop", index * 100 + wheel.target)
						break
					end
				end
				if isAlone and duo.wheels[3].stopped + duo.wheels[4].stopped > 0 then
					return true
				end
				task.wait(0.05)
			end
			return isDone()
		end,
		BackupTwo = function(item, fire, isAlone, isDone)
			for turn, server in item.duo.servers do
				fire(1, "Sign", server.answer)
				if not isAlone then
					fire(2, "Sign", server.answer)
				end
				local giveUp = os.clock() + 3
				while not isDone() and item.duo.round == turn and os.clock() < giveUp do
					task.wait(0.05)
				end
			end
			return isDone()
		end,
		ValvesTwo = function(item, fire, isAlone, isDone)
			local duo = item.duo
			local giveUp = os.clock() + 16
			while not isDone() and os.clock() < giveUp do
				local clock = Workspace:GetServerTimeNow()
				for side, wheel in duo.wheels do
					-- Hands off in a surge, and just before one.
					local isSafe = wheel.mode == "Calm" or (wheel.mode == "Warn" and wheel.modeEnds - clock > 0.5)
					if isSafe then
						fire(side, if isAlone and side == 2 then "WindOther" else "Wind", 0.5)
					end
				end
				if isAlone and duo.wheels[2].turned > 0.5 then
					return true
				end
				task.wait(0.15)
			end
			return isDone()
		end,
	}
	local function playDuo(info: any, crew: { Player })
		local kind: string = info.kind
		local isAlone = #crew == 1
		local name = if isAlone then `{kind} alone` else kind
		Workspace:SetAttribute("Strike", "Hold")
		for _, player in crew do
			ask:InvokeClient(player, "Closed")
		end
		local told = strike(kind)
		local item = Crisis.peek()[1]
		if not told or not told.partner or not item or item.kind ~= kind then
			check(`{name} starts at two consoles`, false)
			return
		end
		local places = { told.site, told.partner }
		local opened: { boolean? } = {}
		for side, player in crew do
			task.spawn(function()
				goTo(player, places[side])
				opened[side] = ask:InvokeClient(player, "Open", places[side]) == true
			end)
		end
		local giveUp = os.clock() + 6
		while (opened[1] == nil or (not isAlone and opened[2] == nil)) and os.clock() < giveUp do
			task.wait(0.05)
		end
		local isRight = true
		for side, player in crew do
			isRight = isRight and opened[side] == true and ask:InvokeClient(player, "Sees", info[if isAlone then 3 else side]) == true
		end
		check(`{name}: {if isAlone then "opens for one" else "both sides open, each with its own part"}`, isRight)
		if kind == "RadarTwo" and not isAlone then
			crisis(two, "Call", item.id, "FIRED")
			check("a callout shows on the partner's panel", ask:InvokeClient(one, "Sees", "FIRED") == true)
		end
		local function isDone(): boolean
			return Crisis.wasCleared(item.id)
		end
		local isBeaten = SOLVE[kind](item, function(side, action, extra)
			crisis(crew[side] or crew[1], action, item.id, extra)
		end, isAlone, isDone)
		if not isBeaten then
			-- The last press may still be on its way.
			task.wait(0.5)
			isBeaten = isDone()
		end
		check(`{name}: {if isAlone then "one can do both ends" else "beaten together"}`, isBeaten)
	end
	section("duos", function()
		for _, info in DUOS do
			playDuo(info, { one, two })
		end
	end)
	-- Both at one of these, with their panels open.
	local function sitDown(kind: string): any
		for _, player in { one, two } do
			ask:InvokeClient(player, "Closed")
		end
		local told = strike(kind)
		local item = Crisis.peek()[1]
		if not told or not item or item.kind ~= kind then
			return nil
		end
		for side, player in { one, two } do
			local place = if side == 1 then told.site else told.partner
			goTo(player, place)
			ask:InvokeClient(player, "Open", place)
		end
		local giveUp = os.clock() + 3
		while not (item.duo.manned[1] and item.duo.manned[2]) and os.clock() < giveUp do
			task.wait(0.05)
		end
		return item
	end
	section("wrong keys", function()
		local item = sitDown("OverrideTwo")
		local Rules = rulesOf("OverrideDuo")
		local duo = item.duo
		local presser = 3 - Rules.watcher(duo.round)
		local wrong = Rules.code(duo.seed, duo.level, duo.round)[1] % 9 + 1
		while Workspace:GetServerTimeNow() < duo.showAt do
			task.wait(0.05)
		end
		for _ = 1, 4 do
			crisis(if presser == 1 then one else two, "Key", item.id, wrong)
			task.wait(0.08)
		end
		check("hammering a wrong key costs once", duo.wrong == 1)
	end)
	section("a death at a console", function()
		local item = sitDown("BackupTwo")
		local duo = item.duo
		crisis(two, "Sign", item.id, duo.servers[1].answer)
		task.wait(0.3)
		check("a signature stands while its player does", duo.picks[2] ~= 0)
		local humanoid = two.Character and two.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Health = 0
		end
		task.wait(0.8)
		check("the dead work nothing", duo.manned[1] == true and duo.manned[2] == false)
		check("their signature goes with them", duo.picks[2] == 0)
		check("the other panel says so", ask:InvokeClient(one, "Sees", "SCANNER AND VAULT") == true)
		local back = os.clock() + 15
		while os.clock() < back do
			local body = two.Character and two.Character:FindFirstChildOfClass("Humanoid")
			if body and body.Health > 0 then
				break
			end
			task.wait(0.2)
		end
		task.wait(1)
	end)
	section("device", function()
		-- The device and its page are in two places.
		local bomb = strike("Disarm")
		check("device and page", bomb ~= nil and bomb.partner ~= nil and bomb.device ~= nil and bomb.page ~= nil)
	end)
	section("flood", function()
		-- A burst main: a wheel each, at the same time.
		Workspace:SetAttribute("Strike", "Hold")
		Workspace:SetAttribute("Hazard", "Flood")
		task.wait(0.8)
		local function isFlooding(): boolean
			return string.find((round:GetAttribute("Hazards") or "") :: string, "Flood") ~= nil
		end
		check("the main bursts", isFlooding())
		say(`  base {round:GetAttribute("Integrity")}, {round:GetAttribute("Hazards")}, {round:GetAttribute("Crises")}`)
		local WaterRoom = require(game.ServerScriptService.Server.WaterRoom) :: any
		for index, player in { one, two } do
			local at = WaterRoom.works().wheels[index].at
			local inward = if at.Z < 9 then 4 else -4
			local spot = Vector3.new(at.X, 3.5, at.Z + inward)
			ask:InvokeClient(player, "Move", nil, CFrame.lookAt(spot, Vector3.new(at.X, 3.5, at.Z)))
		end
		task.wait(0.6)
		ask:InvokeClient(one, "Turn", nil, 1)
		task.wait(2)
		check("one wheel is not enough", isFlooding())
		ask:InvokeClient(two, "Turn", nil, 2)
		task.wait(7)
		check("two wheels stop the flood", not isFlooding())
	end)
	Workspace:SetAttribute("Hazard", "Hold")
	section("stall", function()
		-- Buying time at the table.
		Workspace:SetAttribute("Strike", "Hold")
		ask:InvokeClient(two, "Move", nil, CFrame.new(0, 4, 3))
		task.wait(0.6)
		local ends = round:GetAttribute("EndsAt") :: number
		ask:InvokeClient(two, "Fire", "RequestStall")
		task.wait(0.5)
		check("blocking buys time", (round:GetAttribute("EndsAt") :: number) > ends + 5 and isUntil("StallUntil"))
	end)
	section("car", function()
		-- The car, together.
		local car = Workspace:WaitForChild("Car", 5) :: any
		car.DriverSeat:Sit(human(one))
		car.PassengerSeat:Sit(human(two))
		task.wait(1.5)
		check("driver and passenger", car:GetAttribute("DriverId") == one.UserId and car:GetAttribute("PassengerId") == two.UserId)
		check("driver runs the car", not car.Chassis.Anchored and car.Chassis:GetNetworkOwner() == one)
		-- Only a parked car lets anyone out.
		for _ = 1, 8 do
			ask:InvokeClient(one, "Exit")
			ask:InvokeClient(two, "Exit")
			task.wait(0.6)
			if not human(one).SeatPart and not human(two).SeatPart then
				break
			end
		end
		check("both can get out", not human(one).SeatPart and not human(two).SeatPart)
	end)
	section("line-up", function()
		-- A win with someone still in the car must not bring the car along.
		local car = Workspace:WaitForChild("Car", 5) :: any
		car.DriverSeat:Sit(human(one))
		task.wait(0.6)
		Workspace:SetAttribute("SkipCase", "Win")
		waitFor({ "Result" }, 10)
		task.wait(1)
		local spots = {}
		for _, player in { one, two } do
			table.insert(spots, ((player.Character :: Model):GetPivot().Position))
		end
		check("the crew lines up", math.abs(spots[1].Z - 7) < 4 and math.abs(spots[2].Z - 7) < 4 and (spots[1] - spots[2]).Magnitude < 8)
		check("the car stays outside", car.Chassis.Position.Z > 40)
	end)
	section("puzzle", function()
		-- The puzzle: find it at the table, then shut it out where it came in.
		check("then a puzzle", waitFor(CASE, 60))
		Workspace:SetAttribute("Strike", "Hold")
		task.wait(1)
		ask:InvokeClient(two, "Move", nil, CFrame.new(0, 4, 3))
		task.wait(0.8)
		ask:InvokeClient(two, "Fire", "RequestBlock", Workspace:GetAttribute("TestAnswer"))
		task.wait(0.6)
		local where = round:GetAttribute("Located") :: string
		check("right answer shows where", where ~= "" and state() ~= "Result")
		for _, item in strikes() do
			if item.final then
				goTo(one, item.site)
				crisis(one, "Open", item.id)
				task.wait(3)
				crisis(one, "Win", item.id)
			end
		end
		check("shutting it out wins", waitFor({ "Result" }, 5) and round:GetAttribute("Outcome") == "Win")
		check("phase clears", waitFor({ "Plant", "Quiet" }, 40) and round:GetAttribute("Phase") == 0)
		check("plant comes after two wins", waitFor({ "Plant" }, 40))
	end)
	section("plant", function()
		local plant = decode("PlantData")
		check("plant data", next(plant) ~= nil)
		-- Fail it on purpose: wrong breakers until it is lost.
		local PowerPlant = require(game.ServerScriptService.Server.PowerPlant) :: any
		for _ = 1, 12 do
			if state() ~= "Plant" then
				break
			end
			for breaker = 1, 4 do
				ask:InvokeClient(two, "Move", nil, CFrame.new(PowerPlant.BreakerPositions[breaker] + Vector3.new(0, 1, 3)))
				task.wait(0.7)
				ask:InvokeClient(two, "Fire", "RequestBreaker", breaker)
				task.wait(0.3)
				if state() ~= "Plant" then
					break
				end
			end
		end
		check("plant can be lost", waitFor({ "Result", "Quiet", "Order" }, 5))
	end)
	section("after the plant", function()
		waitFor(ROUND, 60)
		check("one loss", round:GetAttribute("Losses") == 1)
		check("a station is dark", round:GetAttribute("Broken") ~= "[]")
		for _ = 1, 2 do
			waitFor(ROUND, 60)
			task.wait(1)
			Workspace:SetAttribute("SkipCase", "Win")
			waitFor({ "Result" }, 10)
		end
	end)
	section("finale", function()
		check("finale", waitFor({ "Finale" }, 40))
		task.wait(1)
		ask:InvokeClient(two, "Move", nil, CFrame.new(64, 4, -14))
		task.wait(1)
		for _, color in solveCables() do
			ask:InvokeClient(two, "Fire", "RequestCut", color)
			task.wait(0.8)
		end
	end)
	section("launch", function()
		check("launch", waitFor({ "Launch" }, 30))
		local rocket = Workspace:WaitForChild("Rocket", 5) :: Instance
		local seat = rocket:FindFirstChildWhichIsA("Seat") :: Seat
		ask:InvokeClient(two, "Move", nil, CFrame.new(0, 4, 5))
		ask:InvokeClient(one, "Move", nil, seat.CFrame + Vector3.new(0, 3, 0))
		task.wait(1)
		seat:Sit(human(one))
		task.wait(1)
		check("one aboard", seat.Occupant == human(one))
		check("satellite", waitFor({ "Satellite" }, 100))
		check("still aboard in orbit", seat.Occupant == human(one))
		local ship = decode("SatelliteData")
		ask:InvokeClient(two, "Fire", "RequestSatellite", "Lock", 1, "OFF")
		task.wait(1)
		check("base cannot use the ship's console", round:GetAttribute("SatelliteLock") == "")
		for _ = 1, 3 do
			if state() ~= "Satellite" then
				break
			end
			ask:InvokeClient(one, "Fire", "RequestSatellite", "Lock", 1, "OFF")
			task.wait(0.8)
			ask:InvokeClient(one, "Fire", "RequestSatellite", "Key", (ship.keys or {})[1])
			task.wait(0.8)
		end
		check("satellite ends", waitFor({ "Result" }, 5))
	end)
	section("ending", function()
		local home = math.min(os.clock() + 100, deadline)
		while round:GetAttribute("LastGame") == "" and os.clock() < home do
			task.wait(0.5)
		end
		say(`ending: {round:GetAttribute("LastGame")}`)
		check("game ends", round:GetAttribute("LastGame") ~= "")
		check("next game starts", waitFor(ROUND, 60))
		for index, player in Players:GetPlayers() do
			local problems = ask:InvokeClient(player, "Problems")
			say(`client {index} errors: {HttpService:JSONEncode(problems)}`)
		end
	end)
	section("leaving", function()
		ask:InvokeClient(two, "Leave")
		local leaveBy = os.clock() + 20
		while os.clock() < leaveBy and #Players:GetPlayers() > 1 do
			task.wait(0.5)
		end
		check("one left", #Players:GetPlayers() == 1)
		Workspace:SetAttribute("SkipCase", "Win")
		waitFor({ "Result" }, 10)
		check("game goes on after someone leaves", waitFor({ "Quiet", "Order" }, 20))
	end)
	section("duos alone", function()
		check("an assault for one", waitFor({ "Assault" }, 60))
		task.wait(1)
		for _, info in DUOS do
			playDuo(info, { one })
		end
	end)
end

local isDone = false
local function finish()
	if isDone then
		return
	end
	isDone = true
	for _, entry in LogService:GetLogHistory() do
		if entry.messageType == Enum.MessageType.MessageError and not string.find(entry.message, "TexturePack") then
			say("server error: " .. entry.message)
		end
	end
	say(`SUMMARY {passes} passed, {fails} failed`)
	StudioTestService:EndTest(table.concat(report, "\n"))
end
task.delay(BUDGET, function()
	check("finished in time", false)
	finish()
end)

local ok, message = pcall(run)
if not ok then
	check("STOPPED: " .. tostring(message), false)
end
finish()
