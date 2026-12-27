-- Test build only (newparts.project.json). Two players try the newest parts together:
-- the garage door, getting somebody up again, a roof gun, and everybody down. From Edit:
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
task.delay(800, function()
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
	local room = Workspace:WaitForChild("CommandRoom")
	local function where(player: Player): Vector3
		return ((player.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart).Position
	end

	section("the door", function()
		ask:InvokeClient(one, "Move", nil, CFrame.new(-30, 3.5, -20))
		ask:InvokeClient(two, "Move", nil, CFrame.new(30, 3.5, -20))
		check("shuts with nobody near", waitFor(function()
			return round:GetAttribute("GarageDoor") == "Down"
		end, 8) ~= nil, round:GetAttribute("GarageDoor"))
		ask:InvokeClient(one, "Move", nil, CFrame.new(0, 3.5, 27))
		check("opens for somebody", waitFor(function()
			return round:GetAttribute("GarageDoor") == "Up"
		end, 3) ~= nil)
	end)

	section("one goes down", function()
		ask:InvokeClient(one, "Move", nil, CFrame.new(-8, 3.5, 10))
		ask:InvokeClient(two, "Move", nil, CFrame.new(20, 3.5, 20))
		task.wait(1)
		human(one).Health = 0
		check("is down", waitFor(function()
			return one:GetAttribute("Down") ~= nil
		end, 3) ~= nil)
		task.wait(7)
		check("stays down", one:GetAttribute("Down") ~= nil and round:GetAttribute("State") == "Assault", round:GetAttribute("State"))
		local prompt: ProximityPrompt? = nil
		for _, item in Workspace:GetDescendants() do
			if item:IsA("ProximityPrompt") and item.ActionText == "Get up" or item:IsA("ProximityPrompt") and item:GetAttribute("MoveHold") == "HelpUp" then
				prompt = item
			end
		end
		check("can be helped", prompt ~= nil and prompt.Enabled, prompt and prompt:GetFullName())
		if not prompt then
			return
		end
		local body = prompt.Parent :: any
		local at = if body:IsA("Attachment") then body.WorldPosition else body.Position
		say(`     lies at {math.floor(at.X)}, {math.floor(at.Y)}, {math.floor(at.Z)}`)
		prompt.PromptButtonHoldBegan:Connect(function(by) say(`     held by {by.Name}`) end)
		prompt.PromptButtonHoldEnded:Connect(function(by) say(`     let go by {by.Name}`) end)
		prompt.Triggered:Connect(function(by) say(`     done by {by.Name}`) end)
		ask:InvokeClient(two, "Move", nil, CFrame.new(at.X + 3, 3.5, at.Z))
		task.wait(0.5)
		ask:InvokeClient(two, "Hold", nil, prompt)
		check("is up again", waitFor(function()
			return one:GetAttribute("Down") == nil and one.Character and human(one).Health > 0
		end, 6) ~= nil)
		task.wait(1)
		check("beside the other", (where(one) - where(two)).Magnitude < 14, `{math.floor((where(one) - where(two)).Magnitude)} studs, health {math.floor(human(one).Health)}`)
	end)

	section("the roof gun", function()
		local gun = room:FindFirstChild("EdgeGun2") :: any
		ask:InvokeClient(two, "Move", nil, CFrame.new(23, 30, 29))
		task.wait(0.6)
		ask:InvokeClient(two, "Hold", nil, gun:FindFirstChild("Man", true))
		check("somebody is at it", waitFor(function()
			return two:GetAttribute("Turret") == 2
		end, 3) ~= nil)
		Workspace:SetAttribute("HuntHorde", 1)
		isHeld = false
		local shots, went = 0, os.clock()
		local fell = 0
		local horde = room:FindFirstChild("Horde")
		ask:InvokeClient(one, "Move", nil, CFrame.new(-34, 30, 0))
		while os.clock() - went < 70 do
			human(one).Health, human(two).Health = 100, 100
			local eye = Vector3.new(23, 35.1, 34.2)
			local best = nil
			for _, model in horde:GetChildren() do
				local body = model:FindFirstChild("Body")
				if body and model:HasTag("Shootable") and (body.Position - eye).Magnitude < 160 and body.Position.Z > 45 then
					best = { model, body.Position }
					break
				end
			end
			if best then
				ask:InvokeClient(two, "Fire", "Turret", "Fire", eye, (best[2] - eye).Unit, { { best[1], false } })
				shots += 1
				if not best[1]:HasTag("Shootable") then
					fell += 1
				end
			end
			task.wait(0.12)
		end
		check("it brings them down", fell > 0, `{fell} fell to {shots} shots; door {round:GetAttribute("GarageDoor")} {round:GetAttribute("DoorLeft")}`)
		ask:InvokeClient(two, "Fire", "Turret", "Leave")
		task.wait(0.5)
		check("and leaves it", two:GetAttribute("Turret") == nil and two:GetAttribute("Tool") == nil)
	end)

	section("in the middle of a wave", function()
		local Drops = require(Server:WaitForChild("Drops")) :: any
		local Sidearm = require(Server:WaitForChild("Sidearm")) :: any
		local function shoot()
			human(one).Health, human(two).Health = 100, 100
			for _, player in { one, two } do
				Sidearm.help(player, where(player) + Vector3.new(0, 1.5, 0), 200, true)
			end
			return (round:GetAttribute("Horde") or 0) == 0
		end
		ask:InvokeClient(one, "Move", nil, CFrame.new(-6, 3.5, 62))
		ask:InvokeClient(two, "Move", nil, CFrame.new(6, 3.5, 62))
		check("the wave before is over", waitFor(shoot, 60) ~= nil and one:GetAttribute("Down") == nil)
		Workspace:SetAttribute("HuntBase", 100)
		human(one).Health, human(two).Health = 100, 100
		ask:InvokeClient(one, "Move", nil, CFrame.new(0, 3.5, 62))
		ask:InvokeClient(two, "Move", nil, CFrame.new(28, 3.5, 20))
		Workspace:SetAttribute("HuntHorde", 2)
		local went = os.clock()
		local isDown = waitFor(function()
			human(two).Health = 100
			return one:GetAttribute("Down") ~= nil
		end, 90)
		check("the machines bring somebody down", isDown ~= nil, `after {math.floor(os.clock() - went)} s, at {where(one)}`)
		if not isDown then return end
		local prompt = waitFor(function()
			for _, item in Workspace:GetDescendants() do
				if item:IsA("ProximityPrompt") and item.Name == "Revive" and item.Enabled then return item end
			end
			return nil
		end, 8)
		check("can be helped", prompt ~= nil)
		if not prompt then return end
		local body = prompt.Parent :: any
		local at = if body:IsA("Attachment") then body.WorldPosition else body.Position
		local lost, last, isUp = 0, human(two).Health, false
		ask:InvokeClient(two, "Move", nil, CFrame.new(at.X + 3, at.Y + 1.9, at.Z))
		-- With two clients on one Mac it can take a while until the server sees them there.
		local came = os.clock()
		waitFor(function()
			human(two).Health = 100
			return (where(two) - at).Magnitude < 8
		end, 6)
		say(`     there after {math.floor((os.clock() - came) * 10) / 10} s`)
		say(`     {math.floor((where(two) - at).Magnitude * 10) / 10} studs from the prompt`)
		prompt.PromptButtonHoldBegan:Connect(function() say("     held") end)
		prompt.PromptButtonHoldEnded:Connect(function() say("     let go") end)
		task.spawn(function() ask:InvokeClient(two, "Hold", nil, prompt) end)
		went = os.clock()
		while os.clock() - went < 12 do
			task.wait(0.05)
			local now = human(two).Health
			if now < last then lost += last - now end
			human(two).Health = 100
			last = 100
			if one:GetAttribute("Down") == nil and one.Character and one.Character.Parent and human(one).Health > 0 then isUp = true break end
		end
		check("is got up under attack", isUp, `{math.floor((os.clock() - went) * 10) / 10} s, the helper lost {math.floor(lost)} of 100; prompt {prompt.HoldDuration} s`)
		if isUp then
			task.wait(2)
			check("and is not down again at once", one:GetAttribute("Down") == nil and human(one).Health > 0, `health {math.floor(human(one).Health)}`)
		end
		-- A drop, walked over by the other one.
		ask:InvokeClient(two, "Move", nil, CFrame.new(-34, 3.5, 60))
		task.wait(0.5)
		local shown = round:GetAttribute("DropTaken")
		local tries = 0
		repeat
			tries += 1
			Drops.fell(Vector3.new(-34, 0, 66))
		until tries >= 14
		task.wait(1)
		ask:InvokeClient(two, "Move", nil, CFrame.new(-34, 3.5, 66))
		check("a drop is taken", waitFor(function()
			human(one).Health, human(two).Health = 100, 100
			return round:GetAttribute("DropTaken") ~= shown
		end, 5) ~= nil, round:GetAttribute("DropKind"))
		went = os.clock()
		local steps, slowest, told = 0, 0, os.clock()
		local beat = game:GetService("RunService").Heartbeat:Connect(function(dt)
			steps += 1
			slowest = math.max(slowest, dt)
		end)
		while (round:GetAttribute("Horde") or 0) ~= 0 and os.clock() - went < 100 do
			if os.clock() - told > 8 then
				local where_ = {}
				for _, tag in { "Walker", "WarMachine" } do
					for _, model in game:GetService("CollectionService"):GetTagged(tag) do
						local body = model:FindFirstChild("Body") :: any
						if body then table.insert(where_, `{model:GetAttribute("War") or "w"}/{model:GetAttribute("Mode")} {math.floor(body.Position.X)},{math.floor(body.Position.Z)}`) end
					end
				end
				say(`     {math.floor(steps / (os.clock() - told))} steps a second, slowest {math.floor(slowest * 1000)} ms: {table.concat(where_, " | ")}`)
				steps, slowest, told = 0, 0, os.clock()
			end
			human(one).Health, human(two).Health = 100, 100
			for _, player in { one, two } do
				if player.Character and player.Character.PrimaryPart then
					Sidearm.help(player, player.Character.PrimaryPart.Position + Vector3.new(0, 1.5, 0), 120, true)
				end
			end
			task.wait(0.28)
		end
		for _, tag in { "Walker", "WarMachine" } do
			for _, model in game:GetService("CollectionService"):GetTagged(tag) do
				local body = model:FindFirstChild("Body") :: any
				say(`     left: {tag} {model:GetAttribute("War") or ""} {model:GetAttribute("Mode") or model:GetAttribute("Phase")} health {model:GetAttribute("Health")} at {body and body.Position}`)
			end
		end
		beat:Disconnect()
		check("two shooters beat it", (round:GetAttribute("Horde") or 0) == 0, `{math.floor(os.clock() - went)} s`)
	end)

	section("everybody down", function()
		human(one).Health = 0
		human(two).Health = 0
		check("the day is over", waitFor(function()
			return round:GetAttribute("State") ~= "Assault"
		end, 14) ~= nil, round:GetAttribute("State"))
		check("both are back", waitFor(function()
			return one:GetAttribute("Down") == nil and two:GetAttribute("Down") == nil and one.Character and two.Character and human(one).Health > 0 and human(two).Health > 0
		end, 40) ~= nil)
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
