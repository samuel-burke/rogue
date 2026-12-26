-- Test build only (newparts.project.json). Two players try the newest parts together:
-- RELAY for two, lights out, a drive with a passenger, the siege walker. From Edit:
--   game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "NewParts")
-- It gives back a report.
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

if StudioTestService:GetTestArgs() ~= "NewParts" then
	return
end
local ask = Instance.new("RemoteFunction")
ask.Name = "TwoPlayerTest"
ask.Parent = ReplicatedStorage

local report: { string } = {}
local began = os.clock()
local passes, fails = 0, 0
local function say(text: string)
	table.insert(report, `{math.floor(os.clock() - began)}s {text}`)
	print("NEW", text)
end
local function check(name: string, ok: boolean, more: any?)
	passes += if ok then 1 else 0
	fails += if ok then 0 else 1
	say(`{if ok then "PASS" else "FAIL"} {name} {if more ~= nil then tostring(more) else ""}`)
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
task.delay(620, function()
	check("finished in time", false)
	finish()
end)

local round = ReplicatedStorage:WaitForChild("Round")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Server = game:GetService("ServerScriptService"):WaitForChild("Server")
local HuntDay = require(Shared:WaitForChild("HuntDay")) :: any
local Base = require(Shared:WaitForChild("Base")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
-- The day stands still while something is tried.
local isHeld = false
local step = HuntDay.step
HuntDay.step = function(day: any, dt: number, isEmpty: boolean?): any
	if isHeld then
		day.base = math.max(day.base, 60)
		return {}
	end
	return step(day, dt, isEmpty)
end
Workspace:SetAttribute("HuntKind", "First")

local function waitFor(what: () -> any, seconds: number): any
	local giveUp = os.clock() + seconds
	repeat
		local got = what()
		if got then
			return got
		end
		task.wait(0.05)
	until os.clock() > giveUp
	return nil
end
local function section(name: string, body: () -> ())
	local ok, message = pcall(body)
	if not ok then
		check(`{name} stopped: {message}`, false)
	end
end

local function run()
	waitFor(function()
		local ready = 0
		for _, player in Players:GetPlayers() do
			ready += if player.Character then 1 else 0
		end
		return ready == 2
	end, 240)
	local all = Players:GetPlayers()
	check("two players in", #all == 2)
	if #all < 2 then
		return
	end
	for _, player in all do
		ask:InvokeClient(player, "Problems")
	end
	local one, two = all[1], all[2]
	-- In case it opens on the menu.
	if round:GetAttribute("State") ~= "Assault" then
		say(`state {round:GetAttribute("State")}`)
	end
	check("a day begins", waitFor(function()
		return round:GetAttribute("State") == "Assault"
	end, 120) ~= nil, round:GetAttribute("State"))
	task.wait(1)
	isHeld = true
	local function human(player: Player): Humanoid
		return (player.Character :: Model):WaitForChild("Humanoid") :: Humanoid
	end
	task.spawn(function()
		while not isDone do
			for _, player in Players:GetPlayers() do
				local body = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if body and body.Health > 0 then
					body.Health = 100
				end
			end
			task.wait(0.1)
		end
	end)
	local consoles = Workspace:WaitForChild("CommandRoom"):WaitForChild("Consoles")

	section("relay", function()
		local Crisis = require(Server.Crisis) :: any
		local Puzzle = require(Shared.Cyber.RelayPuzzle) :: any
		local Rules = require(Shared.Cyber.RelayDuo) :: any
		Workspace:SetAttribute("StrikeLevel", 2)
		Workspace:SetAttribute("Strike", "None")
		task.wait(0.3)
		Workspace:SetAttribute("Strike", "RelayTwo")
		local item = waitFor(function()
			return Crisis.peek()[1]
		end, 3)
		check("the alarm has two consoles", item ~= nil and item.partner ~= nil, item and item.partner and `{item.site.name} + {item.partner.name}`)
		if not item or not item.partner then
			return
		end
		local places = { item.site.name, item.partner.name }
		local opened, took, asked = {}, {}, os.clock()
		for side, player in { one, two } do
			task.spawn(function()
				local spot = if Config.BiggerBase then Base.standAt(Base.Consoles[places[side]]) else (consoles:FindFirstChild(places[side]) :: BasePart).Position + Vector3.new(0, 0, 2)
				ask:InvokeClient(player, "Move", nil, CFrame.new(spot))
				task.wait(0.8)
				opened[side] = ask:InvokeClient(player, "Open", places[side]) == true
				took[side] = math.floor((os.clock() - asked) * 10) / 10
			end)
		end
		waitFor(function()
			return opened[1] ~= nil and opened[2] ~= nil
		end, 30)
		check("both open their panel", opened[1] == true and opened[2] == true, `{places[1]} {opened[1]}, {places[2]} {opened[2]}, after {took[1]} and {took[2]} s`)
		local duo = item.duo
		local from, seenRight, seenWrong = os.clock(), 0, 0
		local lastGrip = nil
		while not Crisis.wasCleared(item.id) and os.clock() - from < 80 do
			local grip = duo.grip
			if grip and grip ~= lastGrip then
				lastGrip = grip
				task.wait(0.35)
				local owner = Rules.owner(grip.index)
				if duo.grip == grip then
					local crew = { one, two }
					local theirs = ask:InvokeClient(crew[3 - owner], "Panel")
					local own = ask:InvokeClient(crew[owner], "Panel")
					if duo.grip == grip then
						seenRight += if table.find(theirs, grip.index) then 1 else 0
						seenWrong += #own
						ask:InvokeClient(crew[owner], "Fire", "RequestCrisis", "Turn", item.id, grip.index)
					end
				end
			end
			local call = duo.call
			if not (if call then Puzzle.route(duo.board, call.index, call.side) else nil) then
				local best = nil
				for _, line in Puzzle.lines(duo.board, 12, call and call.index, call and call.side) do
					best = if not best or line.taps < best.taps then line else best
				end
				for _, tile in if best then best.steps else {} do
					if tile.taps > 0 then
						ask:InvokeClient(if Rules.owner(tile.index) == 1 then one else two, "Fire", "RequestCrisis", "Turn", item.id, tile.index)
						task.wait(0.25)
						break
					end
				end
			end
			task.wait(0.05)
		end
		check("beaten together", Crisis.wasCleared(item.id), `{math.floor(os.clock() - from)} s, {duo.held} held, {duo.kicks} turned, {duo.lost} cut off`)
		check("EON's hand shows on the partner's screen", seenRight > 0, seenRight)
		check("and not on one's own", seenWrong == 0, seenWrong)
		Workspace:SetAttribute("Strike", "None")
	end)

	section("lights out", function()
		task.wait(1)
		for index, player in { one, two } do
			ask:InvokeClient(player, "Move", nil, CFrame.new(index * 6 - 9, 3.5, 6))
		end
		task.wait(0.5)
		Workspace:SetAttribute("HuntProwl", true)
		check("it goes dark", waitFor(function()
			return (round:GetAttribute("Prowl") or 0) > 0
		end, 8) ~= nil)
		local folder = (Workspace:WaitForChild("CommandRoom") :: Instance):FindFirstChild("Prowlers")
		check("something comes in", waitFor(function()
			return folder and #folder:GetChildren() > 0
		end, 4) ~= nil, folder and #folder:GetChildren())
		local prompt: ProximityPrompt? = nil
		for _, item in Workspace.CommandRoom:GetDescendants() do
			if item.Name == "LightsPrompt" and item:IsA("ProximityPrompt") then
				prompt = item
				break
			end
		end
		check("the main switch is there", prompt ~= nil and prompt.Enabled)
		if not prompt then
			return
		end
		task.wait(3)
		local at = (prompt.Parent :: Attachment).WorldPosition
		local inward = (Vector3.new(0, at.Y, 0) - at) * Vector3.new(1, 0, 1)
		for try = 1, 3 do
			ask:InvokeClient(two, "Move", nil, CFrame.new(at.X + inward.Unit.X * 4, 3.5, at.Z + inward.Unit.Z * 4))
			task.wait(0.3)
			ask:InvokeClient(two, "Hold", nil, prompt)
			if round:GetAttribute("Prowl") == 0 then
				say(`     thrown at try {try}`)
				break
			end
		end
		check("one draws it off, the other throws the switch", round:GetAttribute("Prowl") == 0)
	end)

	section("drive", function()
		local car = Workspace:WaitForChild("Car", 5) :: any
		car:PivotTo(CFrame.lookAt(Vector3.new(-20, 2.5, 73), Vector3.new(-300, 2.5, 73)))
		task.wait(0.3)
		car.DriverSeat:Sit(human(one))
		car.PassengerSeat:Sit(human(two))
		task.wait(1.5)
		check("driver and passenger", car:GetAttribute("DriverId") == one.UserId and car:GetAttribute("PassengerId") == two.UserId)
		ask:InvokeClient(one, "Drive", "50", 110)
		task.wait(2)
		check("it drives", car.Chassis.AssemblyLinearVelocity.Magnitude > 60, math.floor(car.Chassis.AssemblyLinearVelocity.Magnitude))
		car.Chassis.AssemblyLinearVelocity = Vector3.zero
	end)

	section("siege walker", function()
		for _, player in { one, two } do
			human(player).Sit = false
		end
		task.wait(0.5)
		Workspace:SetAttribute("HuntSiege", true)
		local siege = waitFor(function()
			return Workspace.Sieges:FindFirstChild("Siege")
		end, 5)
		check("the siege walker comes", siege ~= nil)
		if not siege then
			return
		end
		-- One in front, one at its side, and it stands there by now.
		local Items = require(Server.Items) :: any
		for _, player in { one, two } do
			say(`     {player.Name} draws: {Items.brandish(player, "Sidearm")}`)
		end
		task.wait(26)
		local went = os.clock()
		local spots = { CFrame.new(-6, 3.5, 62), CFrame.new(20, 3.5, 118) }
		local shots, chokes = 0, 0
		while siege.Parent and siege:GetAttribute("Mode") ~= "Down" and os.clock() - went < 80 do
			for index, player in { one, two } do
				human(player).Health = 100
				ask:InvokeClient(player, "Move", nil, spots[index])
				Items.brandish(player, "Sidearm")
				local root = (player.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
				local eye = root.Position + Vector3.new(0, 1.8, 0)
				for _, part in siege:GetChildren() do
					local body = part:FindFirstChild("Body")
					if body and part:HasTag("Shootable") and (not part:GetAttribute("Faces") or body.CFrame.LookVector:Dot(eye - body.Position) > 0) then
						ask:InvokeClient(player, "Fire", "Shoot", eye, (body.Position - eye).Unit, { { part, false } })
						shots += 1
						break
					end
				end
			end
			chokes = siege:GetAttribute("Choked") or 0
			task.wait(0.16)
		end
		check("two of them bring it down", siege:GetAttribute("Mode") == "Down", `{shots} shots, {math.floor(os.clock() - went)} s, {chokes} of its shots stopped, {siege:GetAttribute("Shots") or 0} landed`)
		task.wait(3)
		check("its wreck can be stood behind", siege:FindFirstChild("Wreck") ~= nil)
	end)

	for index, player in { one, two } do
		for _, problem in ask:InvokeClient(player, "Problems") do
			say(`client {index} error: {problem}`)
		end
	end
end
local ok, message = pcall(run)
if not ok then
	check("STOPPED: " .. tostring(message), false)
end
finish()
