-- Test build only. Two players meet on the main menu, go in as one crew, and
-- come out at the other end of a game. Start it from Edit, with the Workspace
-- attribute Menu set to true:
--   game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "Crews")
-- It gives back a report. The trip to another server cannot be tried in Studio.
local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

if StudioTestService:GetTestArgs() ~= "Crews" then
	return
end
local ask = Instance.new("RemoteFunction")
ask.Name = "TwoPlayerTest"
ask.Parent = ReplicatedStorage

local report: { string } = {}
local began = os.clock()
local passes, fails = 0, 0
local function check(name: string, ok: boolean, more: string?)
	if ok then
		passes += 1
	else
		fails += 1
	end
	table.insert(report, `{math.floor(os.clock() - began)}s {if ok then "PASS" else "FAIL"} {name} {more or ""}`)
end
local isDone = false
local function finish()
	if isDone then
		return
	end
	isDone = true
	for _, player in Players:GetPlayers() do
		-- One who never got in never answers.
		local list: any = nil
		task.spawn(function()
			pcall(function()
				list = ask:InvokeClient(player, "Problems")
			end)
		end)
		local giveUp = os.clock() + 5
		while list == nil and os.clock() < giveUp do
			task.wait(0.1)
		end
		if list then
			table.insert(report, `{player.Name}: {if type(list) == "table" then table.concat(list, " | ") else tostring(list)}`)
		end
	end
	for _, entry in LogService:GetLogHistory() do
		if entry.messageType == Enum.MessageType.MessageError and not string.find(entry.message, "TexturePack") then
			table.insert(report, "server error: " .. entry.message)
		end
	end
	table.insert(report, `SUMMARY {passes} passed, {fails} failed`)
	StudioTestService:EndTest(table.concat(report, "\n"))
end
task.delay(200, function()
	check("finished in time", false)
	finish()
end)

local round = ReplicatedStorage:WaitForChild("Round")
-- Straight to the first day, without the film and the easy job before it.
Workspace:SetAttribute("HuntKind", "First")
local function waitUntil(seconds: number, test: () -> boolean): boolean
	local giveUp = os.clock() + seconds
	while os.clock() < giveUp do
		if test() then
			return true
		end
		task.wait(0.1)
	end
	return test()
end
local function info(player: Player): any
	local text = player:GetAttribute("CrewInfo")
	return if type(text) == "string" then HttpService:JSONDecode(text) else { members = {} }
end
local Lobby = require(game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Lobby")) :: any
local function codeOf(player: Player): string
	return Lobby.codeOf(player)
end
local function fire(player: Player, name: string, ...: any)
	ask:InvokeClient(player, "Fire", name, ...)
	task.wait(0.5)
end

local ok, message = pcall(function()
	check("two players", waitUntil(40, function()
		return #Players:GetPlayers() == 2
	end))
	if #Players:GetPlayers() < 2 then
		error("the second player never got in: run it again")
	end
	local one, two = Players:GetPlayers()[1], Players:GetPlayers()[2]
	check("both on the menu, each in a crew of one", waitUntil(15, function()
		return #info(one).members == 1 and #info(two).members == 1
	end))
	check("nobody has a character yet", one.Character == nil and two.Character == nil)
	check("the list gives no codes", #codeOf(one) == 4 and string.find(round:GetAttribute("OpenCrews") :: string, codeOf(one), 1, true) == nil and info(one).code == nil)
	fire(two, "CrewAsk", "Join", info(one).id)
	task.wait(1)
	-- Test players are not friends, so a closed crew stays closed.
	check("a stranger cannot walk in", #info(one).members == 1)
	fire(two, "CrewAsk", "Code", "zzzz")
	check("a wrong code does nothing", #info(two).members == 1)
	task.wait(0.8)
	fire(two, "CrewAsk", "Code", string.lower(codeOf(one)))
	check("in by the code", waitUntil(3, function()
		return #info(one).members == 2 and info(two).id == info(one).id
	end))
	-- No two in a crew wear the same, so the second one lets go of theirs first.
	fire(two, "CrewAsk", "Look", 6)
	fire(one, "CrewAsk", "Look", 3)
	check("looks chosen", one:GetAttribute("Look") == 3 and two:GetAttribute("Look") == 6)
	fire(two, "CrewAsk", "Start")
	check("only the leader starts", info(one).leavesAt == 0)
	fire(two, "CrewAsk", "Ready", true)
	check("ready", info(one).members[2].ready == true)
	fire(one, "CrewAsk", "Start")
	check("counting down", info(two).leavesAt > 0)
	check("both in the game", waitUntil(12, function()
		return one.Character ~= nil and two.Character ~= nil and one:GetAttribute("InMenu") == false and two:GetAttribute("InMenu") == false
	end))
	check("a hunting day", waitUntil(60, function()
		return round:GetAttribute("State") == "Assault"
	end))
	task.wait(2)

	local function lose()
		waitUntil(60, function()
			return round:GetAttribute("State") == "Assault"
		end)
		task.wait(1)
		Workspace:SetAttribute("HuntSkip", "Lose")
	end
	lose()
	check("a break after the first day", waitUntil(35, function()
		return round:GetAttribute("Break") ~= ""
	end))
	local text = HttpService:JSONDecode(round:GetAttribute("Break") :: string)
	check("it says how it went", text.number == 1 and text.isWin == false and text.losses == 1 and text.wins == 0)
	fire(one, "BreakReady")
	check("one alone is not enough", round:GetAttribute("Break") ~= "")
	fire(two, "BreakReady")
	check("both ready: on it goes", waitUntil(1.5, function()
		return round:GetAttribute("Break") == ""
	end))
	lose()
	check("the end, with a choice", waitUntil(60, function()
		return round:GetAttribute("Over") ~= ""
	end))
	Workspace:SetAttribute("HuntKind", "First")
	fire(one, "CrewAsk", "Again")
	check("it waits for the other", round:GetAttribute("Over") ~= "")
	fire(two, "CrewAsk", "Again")
	check("both go again", waitUntil(2, function()
		return round:GetAttribute("Over") == "" and round:GetAttribute("Losses") == 0
	end))
	check("a new game starts", waitUntil(60, function()
		return round:GetAttribute("State") == "Assault"
	end))
end)
if not ok then
	check("STOPPED: " .. tostring(message), false)
end
finish()
