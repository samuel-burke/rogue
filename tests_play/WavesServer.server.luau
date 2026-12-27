-- Test build only (newparts.project.json). Two players against EON's waves, with the hits a
-- second that tools/simulate_hunt.luau gives them: one with the rifle in the yard, one at the
-- roof gun. What does each wave cost the base and the one below? From Edit:
--   game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "Waves")
-- "Waves used" is a pair that shoots as people do who have played a few times. In "Waves rifle"
-- and "Waves roof" the other one is out on the road, so one good shot is there alone.
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

local args = StudioTestService:GetTestArgs()
if type(args) ~= "string" or string.sub(args, 1, 5) ~= "Waves" then
	return
end
local RIFLE = if args == "Waves roof" then 0 elseif args == "Waves used" then 3.1 else 4.5
local ROOF = if args == "Waves rifle" then 0 elseif args == "Waves used" then 8.5 else 12
local ask = Instance.new("RemoteFunction")
ask.Name = "TwoPlayerTest"
ask.Parent = ReplicatedStorage
Workspace:SetAttribute("HuntKind", "First")

local report: { string } = {}
local began = os.clock()
local function say(text: string)
	table.insert(report, `{math.floor(os.clock() - began)}s {text}`)
	print("WAVES", text)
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
	StudioTestService:EndTest(table.concat(report, "\n"))
end
task.delay(870, finish)

local round = ReplicatedStorage:WaitForChild("Round")
local function base(): number
	return (round:GetAttribute("Integrity") or -1) :: number
end
-- The day stands still: no alarms, so what the base loses is the wave's own.
local Server = ServerScriptService:WaitForChild("Server")
local HuntDay = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HuntDay")) :: any
HuntDay.step = function(day: any): any
	day.nextAt = math.max(day.nextAt or 0, day.clock + 60)
	return {}
end
local Raid = require(Server:WaitForChild("Raid")) :: any
local torn, smashed, tears = 0, 0, Raid.harm
Raid.harm = function(amount: number)
	if amount >= 1 then
		smashed += amount
	else
		torn += amount
	end
	tears(amount)
end
local function human(player: Player): Humanoid?
	return player.Character and player.Character:FindFirstChildWhichIsA("Humanoid")
end

local ok, message = pcall(function()
	local giveUp = os.clock() + 420
	repeat
		task.wait(0.5)
		local ready = 0
		for _, player in Players:GetPlayers() do
			ready += if player.Character then 1 else 0
		end
	until (ready == 2 and round:GetAttribute("State") == "Assault") or os.clock() > giveUp
	local all = Players:GetPlayers()
	say(`{#all} players, {round:GetAttribute("State")}, day {round:GetAttribute("Day")}`)
	task.wait(2)
	local Sidearm = require(Server:WaitForChild("Sidearm")) :: any
	local below, above = all[1], all[2]
	for wave = 1, 5 do
		Workspace:SetAttribute("HuntBase", 100)
		for _, player in all do
			local body = human(player)
			if body then
				body.MaxHealth, body.Health = 1e6, 1e6
			end
		end
		ask:InvokeClient(below, "Move", nil, CFrame.new(0, 3.5, 52))
		ask:InvokeClient(above, "Move", nil, CFrame.new(23, 30, 29))
		Workspace:SetAttribute("HuntHorde", wave)
		local went = os.clock()
		while round:GetAttribute("Horde") ~= wave and os.clock() - went < 20 do
			task.wait(0.1)
		end
		went = os.clock()
		torn, smashed = 0, 0
		local before, atRifle, atRoof, least, lost = base(), 0, 0, 100, 0
		if args == "Waves roof" then
			-- Nobody in the yard: the one below is somewhere far off.
			ask:InvokeClient(below, "Move", nil, CFrame.new(-600, 8, 330))
		end
		while round:GetAttribute("Horde") == wave and os.clock() - went < 130 do
			local dt = task.wait(0.05)
			atRifle += RIFLE * dt
			atRoof += ROOF * dt
			local character = below.Character
			while atRifle >= 1 do
				atRifle -= 1
				if character and character.PrimaryPart then
					Sidearm.help(below, character.PrimaryPart.Position + Vector3.new(0, 1.5, 0), 120, true)
				end
			end
			while atRoof >= 1 do
				atRoof -= 1
				Sidearm.help(above, Vector3.new(23, 35.1, 35.6), 160, true)
			end
			least = math.min(least, base())
			for _, player in all do
				local body = human(player)
				if body then
					lost += if player == (if args == "Waves roof" then above else below) then body.MaxHealth - body.Health else 0
					body.Health = body.MaxHealth
				end
			end
		end
		local seconds = math.floor(os.clock() - went)
		say(`wave {wave}: {seconds} s, base {math.floor(before)} to {math.floor(least)} (torn {math.floor(torn)}, smashed {math.floor(smashed)}), whoever is there lost {math.floor(lost)}, door {round:GetAttribute("GarageDoor")} {round:GetAttribute("DoorLeft")}, state {round:GetAttribute("State")}`)
		if round:GetAttribute("State") ~= "Assault" then
			break
		end
		task.wait(3)
	end
end)
if not ok then
	say("STOPPED: " .. tostring(message))
end
finish()
