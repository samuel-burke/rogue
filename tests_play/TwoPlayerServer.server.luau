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
local function say(text: string)
	table.insert(report, `{math.floor(os.clock() - began)}s {text}`)
	print("TWO", text)
end
local function check(name: string, ok: boolean)
	say(`{if ok then "PASS" else "FAIL"} {name}`)
end

local round = ReplicatedStorage:WaitForChild("Round")
local function state(): string
	return round:GetAttribute("State") :: string
end
local function waitFor(wanted: { string }, seconds: number): boolean
	local giveUp = os.clock() + seconds
	while os.clock() < giveUp do
		if table.find(wanted, state()) then
			return true
		end
		task.wait(0.1)
	end
	say(`waited {seconds}s for {table.concat(wanted, "/")}, still {state()}`)
	return false
end
local CASE = { "Alert", "Hunt", "Losing", "Silence" }

local function solveCables(): { string }
	local clues = {}
	for _, screen in HttpService:JSONDecode(round:GetAttribute("Screens") :: string) do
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
	local one, two = all[1], all[2]
	local function human(player: Player): Humanoid
		return (player.Character :: Model):WaitForChild("Humanoid") :: Humanoid
	end

	for index = 1, 2 do
		waitFor(CASE, 60)
		task.wait(1)
		if index == 1 then
			check("different suits", one:GetAttribute("SuitName") ~= two:GetAttribute("SuitName"))
			-- The car, together.
			local car = Workspace:WaitForChild("Car") :: any
			car.DriverSeat:Sit(human(one))
			car.PassengerSeat:Sit(human(two))
			task.wait(1.5)
			check("driver and passenger", car:GetAttribute("DriverId") == one.UserId and car:GetAttribute("PassengerId") == two.UserId)
			check("driver runs the car", not car.Chassis.Anchored and car.Chassis:GetNetworkOwner() == one)
			ask:InvokeClient(one, "Exit")
			ask:InvokeClient(two, "Exit")
			task.wait(1)
			check("both can get out", not human(one).SeatPart and not human(two).SeatPart)
		end
		Workspace:SetAttribute("SkipCase", "Win")
		waitFor({ "Result" }, 10)
	end
	check("plant comes after two wins", waitFor({ "Plant" }, 40))
	local plant = HttpService:JSONDecode(round:GetAttribute("PlantData") :: string)
	check("plant data", plant ~= nil)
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
	waitFor(CASE, 60)
	check("one loss", round:GetAttribute("Losses") == 1)
	check("a station is dark", round:GetAttribute("Broken") ~= "[]")
	Workspace:SetAttribute("SkipCase", "Win")
	check("finale", waitFor({ "Finale" }, 40))
	task.wait(1)
	ask:InvokeClient(two, "Move", nil, CFrame.new(64, 4, -14))
	task.wait(1)
	for _, color in solveCables() do
		ask:InvokeClient(two, "Fire", "RequestCut", color)
		task.wait(0.8)
	end
	check("launch", waitFor({ "Launch" }, 30))
	local rocket = Workspace:WaitForChild("Rocket")
	local seat = rocket:FindFirstChildWhichIsA("Seat") :: Seat
	ask:InvokeClient(two, "Move", nil, CFrame.new(0, 4, 5))
	ask:InvokeClient(one, "Move", nil, seat.CFrame + Vector3.new(0, 3, 0))
	task.wait(1)
	seat:Sit(human(one))
	task.wait(1)
	check("one aboard", seat.Occupant == human(one))
	check("satellite", waitFor({ "Satellite" }, 100))
	check("still aboard in orbit", seat.Occupant == human(one))
	local ship = HttpService:JSONDecode(round:GetAttribute("SatelliteData") :: string)
	ask:InvokeClient(two, "Fire", "RequestSatellite", "Lock", 1, "OFF")
	task.wait(1)
	check("base cannot use the ship's console", round:GetAttribute("SatelliteLock") == "")
	for _ = 1, 3 do
		if state() ~= "Satellite" then
			break
		end
		ask:InvokeClient(one, "Fire", "RequestSatellite", "Lock", 1, "OFF")
		task.wait(0.8)
		ask:InvokeClient(one, "Fire", "RequestSatellite", "Key", ship.keys[1])
		task.wait(0.8)
	end
	check("satellite ends", waitFor({ "Result" }, 5))
	local home = os.clock() + 100
	while round:GetAttribute("LastGame") == "" and os.clock() < home do
		task.wait(0.5)
	end
	say(`ending: {round:GetAttribute("LastGame")}`)
	check("game ends", round:GetAttribute("LastGame") ~= "")
	check("next game starts", waitFor(CASE, 60))
	for index, player in Players:GetPlayers() do
		local problems = ask:InvokeClient(player, "Problems")
		say(`client {index} errors: {HttpService:JSONEncode(problems)}`)
	end
	ask:InvokeClient(two, "Leave")
	task.wait(4)
	check("one left", #Players:GetPlayers() == 1)
	Workspace:SetAttribute("SkipCase", "Win")
	waitFor({ "Result" }, 10)
	check("game goes on after someone leaves", waitFor({ "Quiet", "Order" }, 20))
end

local ok, message = pcall(run)
if not ok then
	say("STOPPED: " .. tostring(message))
end
for _, entry in LogService:GetLogHistory() do
	if entry.messageType == Enum.MessageType.MessageError and not string.find(entry.message, "TexturePack") then
		say("server error: " .. entry.message)
	end
end
StudioTestService:EndTest(table.concat(report, "\n"))
