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
-- Under ten minutes, whatever happens.
local BUDGET = 560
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
Workspace:SetAttribute("AssaultSeconds", 240)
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
local function section(name: string, body: () -> ())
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
		ask:InvokeClient(player, "Move", nil, CFrame.new(marker.Position + Vector3.new(0, 0, 2)))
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
			for _ = 1, 16 do
				crisis(one, "Hold", keys.id)
				crisis(two, "Hold", keys.id)
				task.wait(0.25)
			end
			check("both keys stop it", #strikes() == 0)
		end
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
