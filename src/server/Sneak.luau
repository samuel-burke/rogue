--!strict
-- The station, as a mission: get in without being seen (shared/Hideouts.luau, SNEAK).
-- Three search lamps hang over the ground, dark until somebody drives out. Their light
-- goes round, stops on whoever it finds and goes after them. The guards sleep, with
-- their eyes shut, until EON is sure. Then a walker comes as well (Raid.luau).
--
-- A lamp is a model with the tag SearchLamp and the attributes Spot (the middle of its
-- light on the ground) and Look: "Off", "Sweep", "Watch" or "Alarm". The heads and the
-- light are turned by every client itself (client/HideoutFx.luau).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Hideouts = require(ReplicatedStorage.Shared.Hideouts)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local StormRules = require(ReplicatedStorage.Shared.StormRules)
local Mission = require(script.Parent.Mission)
local Nest = require(script.Parent.Nest)
local Props = require(script.Parent.Props)
local Raid = require(script.Parent.Raid)
local Sidearm = require(script.Parent.Sidearm)
local Storm = require(script.Parent.Storm)

local RULES = Hideouts.SNEAK
local TOP = MapPlan.TOP
local STEEL = Color3.fromRGB(86, 92, 100)
local DARK = Color3.fromRGB(38, 41, 46)
local ASLEEP = Color3.fromRGB(26, 20, 20)
local RED = Color3.fromRGB(255, 40, 25)
local SHARE = 0.1 -- seconds between two places of a light. The clients fill in the rest

local Sneak = {}
local heads: { Model } = {}

local wall = RaycastParams.new()
wall.FilterType = Enum.RaycastFilterType.Exclude
wall.RespectCanCollide = true

-- Once, with the rest of the ground.
function Sneak.build(parent: Instance)
	table.clear(heads)
	for index, info in MapPlan.LAMPS do
		local at = Vector3.new(info.x, info.y, info.z)
		-- It hangs from an arm: a mast in the ground, or a stub on the station's roof.
		local mast = MapPlan.LAMP_MASTS[index - 1]
		local foot = if mast then TOP else TOP + MapPlan.STATION_HOUSE.tall
		local out = if mast then Vector3.new(0, 0, if info.z > 400 then 3 else -3) else Vector3.new(3, 0, 0)
		local top = info.y + 5
		local pole = Mission.part(parent, "LampMast", Vector3.new(1.1, top - foot, 1.1), CFrame.new(at.X + out.X, (top + foot) / 2, at.Z + out.Z), STEEL)
		if mast then
			Mission.solid(pole)
			Mission.part(parent, "LampFoot", Vector3.new(3, 0.8, 3), CFrame.new(at.X + out.X, TOP + 0.4, at.Z + out.Z), Color3.fromRGB(112, 114, 116), Enum.Material.Concrete)
		end
		Mission.part(parent, "LampArm", Vector3.new(math.abs(out.X) + 1.6, 0.6, math.abs(out.Z) + 1.6), CFrame.new(at + out / 2 + Vector3.new(0, 5, 0)), STEEL)
		Props.place("SearchlightMount", parent, CFrame.new(at))

		local model = Instance.new("Model")
		model.Name = "SearchLamp"
		local body = Mission.part(model, "Body", Vector3.new(2.7, 2.7, 2.7), CFrame.new(at), DARK)
		if Props.place("Searchlight", model, CFrame.new(at)) then
			body.Transparency = 1
		else
			Mission.part(model, "Glow", Vector3.new(2.1, 2.1, 0.2), CFrame.new(at) * CFrame.new(0, 0, -1.4), DARK, Enum.Material.Neon)
		end
		model.PrimaryPart = body
		model:SetAttribute("Look", "Off")
		model:SetAttribute("Spot", Vector3.new(info.round[1].x, TOP, info.round[1].z))
		model:SetAttribute("Wide", RULES.WIDE)
		model:AddTag("SearchLamp")
		model.Parent = parent
		heads[index] = model
	end
end

function Sneak.start(strike: Mission.Strike): Mission.Mission
	local watch = Hideouts.newWatch(strike.level)
	local isOn, isCut, hasBeenSeen = false, false, false
	local sharedAt = -1
	local fired: { [Player]: number } = {}
	local walkers: Raid.Pack? = nil
	local function sendOff()
		if walkers then
			walkers.clear()
			walkers = nil
		end
	end

	local function show()
		for index, lamp in watch.lamps do
			local model = heads[index]
			local look = if not isOn or isCut or lamp.isOut then "Off" elseif watch.isAlarm then "Alarm" elseif lamp.isWatching then "Watch" else "Sweep"
			if model:GetAttribute("Look") ~= look then
				model:SetAttribute("Look", look)
			end
			if look ~= "Off" then
				model:SetAttribute("Spot", lamp.spot)
			end
		end
	end

	-- Shut eyes, or open ones.
	local function setEyes()
		local isAwake = watch.isAlarm
		for _, guard in strike.nest().guards do
			local model = guard.drone.model
			if model:GetAttribute("Asleep") == (not isAwake) then
				continue
			end
			model:SetAttribute("Asleep", not isAwake)
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") and (item.Name == "Eye" or item.Name == "Glow") then
					item.Color = if isAwake then RED else ASLEEP
				elseif item:IsA("PointLight") then
					item.Enabled = isAwake
				end
			end
		end
	end

	local function alarm()
		strike.tell("Alarm", strike.nest().frame.Position)
		strike.say("It knows you are there.", "Bad")
		Nest.send(strike.nest(), RULES.GUARDS + (if strike.crew() >= 3 then 1 else 0), 1)
		Nest.wake(strike.nest())
		sendOff()
		walkers = Raid.hunt(strike.swarm, strike.nest().frame, strike.level, strike.crew())
		show()
	end

	local function arm()
		for index, lamp in watch.lamps do
			local model = heads[index]
			Sidearm.track(model, model.PrimaryPart :: BasePart, function()
				if lamp.isOut then
					return
				end
				lamp.isOut = true
				Sidearm.drop(model)
				Mission.sparks(model.PrimaryPart :: BasePart, 0.5)
				strike.tell("LampOut", lamp.from)
				if Hideouts.noise(watch, 0, RULES.LAMP_STAYS) then
					alarm()
				end
				show()
			end)
		end
	end

	local function disarm()
		for _, model in heads do
			Sidearm.drop(model)
		end
	end

	local function leave()
		Nest.send(strike.nest(), strike.guards(), 0)
		if not isOn then
			isOn = true
			arm()
			show()
		end
	end

	local function clear(from: Vector3, to: Vector3): boolean
		return Workspace:Raycast(from, to - from, wall) == nil
	end

	local function step(dt: number, now: Mission.Now)
		if not isOn then
			return
		end
		setEyes()
		if walkers then
			walkers.step(dt, now.people)
		end
		if isCut then
			return
		end
		local nest = strike.nest()
		local seen: { Vector3 } = {}
		if now.isThere then
			for _, person in now.people do
				table.insert(seen, person.root.Position)
			end
			for _, at in now.riders do
				table.insert(seen, at)
			end
		end
		local car = strike.car()
		local ignore: { Instance } = { strike.swarm, car.Parent :: Instance }
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(ignore, player.Character)
			end
		end
		wall.FilterDescendantsInstances = ignore
		local event = Hideouts.stepWatch(watch, dt, seen, clear, StormRules.sure(Storm.thick()))
		if event == "Seen" and not watch.isAlarm then
			strike.tell("Seen", nest.frame.Position)
			if not hasBeenSeen then
				hasBeenSeen = true
				strike.say("A light has found you. Get out of it.", "Bad")
			end
		end
		local isSure = event == "Alarm"
		if not watch.isAlarm and now.isThere then
			-- What it hears: the car, and every shot.
			if (car.Position - nest.frame.Position).Magnitude < RULES.HEARD and #now.riders > 0 then
				local loud = Hideouts.carNoise((car.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude, strike.shut)
				if loud > 0 then
					isSure = Hideouts.noise(watch, loud * dt) or isSure
				end
			end
			for _, player in Players:GetPlayers() do
				local at = Sidearm.firedAt(player)
				if fired[player] and at > fired[player] then
					local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
					if root and root:IsA("BasePart") and (root.Position - nest.frame.Position).Magnitude < RULES.HEARD then
						isSure = Hideouts.noise(watch, RULES.SHOT) or isSure
					end
				end
				fired[player] = at
			end
		end
		if isSure then
			alarm()
		end
		local clock = os.clock()
		if clock - sharedAt >= SHARE then
			sharedAt = clock
			show()
		end
	end

	local mission: Mission.Mission = {
		leave = leave,
		step = step,
		mayPull = function()
			return walkers == nil or walkers.count() == 0
		end,
		posted = function(more: number, isSeen: boolean)
			Nest.send(strike.nest(), more, 0)
			if isSeen and Hideouts.noise(watch, 0, RULES.WARNED_STAYS) then
				alarm()
			end
		end,
		isQuiet = function()
			return not watch.isAlarm
		end,
		called = function()
			if watch.isAlarm then
				return false
			end
			-- Nobody is awake to come. But it is heard.
			if Hideouts.noise(watch, RULES.CALL, RULES.CALL_STAYS) then
				alarm()
			end
			return true
		end,
		pulled = function(count: number)
			watch.pulled = count
			if watch.isAlarm then
				if count < strike.allowed() then
					Nest.send(strike.nest(), if strike.crew() >= 3 then 2 else 1, 1.8)
				end
			elseif Hideouts.noise(watch, RULES.PLUG, RULES.PLUG_STAYS) then
				alarm()
			end
		end,
		cut = function()
			isCut = true
			if walkers then
				walkers.due = 0
			end
			disarm()
			show()
			if not watch.isAlarm then
				strike.say("It never knew.", "Good")
			end
		end,
		headStart = function()
			return if watch.isAlarm then 0 else RULES.HEAD_START
		end,
		downed = function() end,
		help = function()
			return walkers ~= nil and walkers.dropOne()
		end,
		wake = function()
			return false
		end,
		calm = function()
			watch = Hideouts.newWatch(strike.level)
			isOn, isCut, hasBeenSeen = false, false, false
			table.clear(fired)
			sendOff()
			disarm()
			show()
		end,
		view = function(): Hideouts.View
			local isWatched = false
			for _, lamp in watch.lamps do
				isWatched = isWatched or lamp.isWatching
			end
			return { kind = "Sneak", step = if watch.isAlarm then "Alarm" elseif isWatched then "Seen" else "Dark" }
		end,
		close = function()
			isOn = false
			sendOff()
			disarm()
			show()
		end,
	}
	return mission
end

return Sneak
