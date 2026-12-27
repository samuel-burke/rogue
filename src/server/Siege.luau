--!strict
-- EON's siege walker comes over the field for the base (shared/SiegeRules.luau has the numbers).
--
--   Siege.build(round)   once, after Hazards.build
--   Siege.isOn()         it is out there now
--
-- A model "Siege" (tag Siege) with Began and Leaves (server times, Leaves 0 until it goes),
-- Charge (when the shot comes, 0 for none), Aim (where), Mode "Walk" or "Down", DownAt, From.
-- In it a model for each thing to be shot at: Site, State "Plate", "Vent" or "Burst", and
-- Faces, for what cannot be hit from behind. The clients draw it (client/SiegeFx.luau).
-- On the round: Siege, true while it is there. The remote SiegeShell: from, to, when.
-- In Studio, on Workspace: HuntSiege = true has it come now.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.SiegeRules)
local Credits = require(script.Parent.Credits)
local Hazards = require(script.Parent.Hazards)
local HuntNews = require(script.Parent.HuntNews)
local Raid = require(script.Parent.Raid)
local Ride = require(script.Parent.Ride)
local Sidearm = require(script.Parent.Sidearm)
local Storm = require(script.Parent.Storm)
local Today = require(script.Parent.Today)

local STEP = 1 / 20
local HALL = Vector3.new(41.5, 20, 34)
local HOME = Vector3.new(0, 0, 60)
local NEAR, OUT_THERE = 170, 190
-- Where on the front of the building a shot lands.
local WALLS = { Vector3.new(-22, 9, 36), Vector3.new(20, 9, 36), Vector3.new(-9, 13, 36), Vector3.new(9, 13, 36) }

type Machine = {
	model: Model,
	fight: Rules.Fight,
	parts: { [Rules.SiteName]: Model },
	muzzle: Model,
	began: number,
	leaves: number,
	fires: number, -- when it begins to charge next
	charge: number,
	aim: Vector3,
	shots: number,
	shells: number,
	steps: { number },
	helped: { [Player]: number },
	isDown: boolean,
}

local Siege = {}

local random = Random.new()
local round: Instance
local folder: Folder
local shell: RemoteEvent
local state: Rules.State? = nil
local clock = 0 -- of the day
local machine: Machine? = nil
local falling: { { at: Vector3, when: number } } = {}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function people(): { { player: Player, root: BasePart, human: Humanoid, isOut: boolean } }
	local list = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local human = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if human and human.Health > 0 and root and root:IsA("BasePart") then
			local at = root.Position
			local isIn = math.abs(at.X) < HALL.X and math.abs(at.Z) < HALL.Z and at.Y < HALL.Y
			table.insert(list, { player = player, root = root, human = human, isOut = not isIn })
		end
	end
	return list
end

local function hurt(at: Vector3, reach: number, much: number)
	for _, one in people() do
		local away = ((one.root.Position - at) * Vector3.new(1, 0.5, 1)).Magnitude
		if one.isOut and away < reach then
			Ride.harm(one.human, much * (1 - 0.5 * away / reach), one.root.Position, 0.5)
		end
	end
end

local function target(name: string, size: Vector3, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "SiegePart"
	model:SetAttribute("Site", name)
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = size
	body.Transparency = 1
	body.Anchored = true
	body.CanCollide, body.CanTouch, body.CanQuery = false, false, false
	body.Parent = model
	model.PrimaryPart = body
	model.Parent = parent
	return model
end

local function put(it: Machine)
	local time = now()
	local along = Rules.along(time - it.began, if it.leaves > 0 then time - it.leaves else nil)
	local hull = Rules.hull(along)
	for name, model in it.parts do
		(model.PrimaryPart :: BasePart).CFrame = hull * Rules.SITES[name]
	end
	local pivot = hull * Rules.PIVOT
	local to = if it.charge > 0 then CFrame.lookAt(pivot, it.aim) else CFrame.lookAt(pivot, pivot + hull.LookVector);
	(it.muzzle.PrimaryPart :: BasePart).CFrame = to * CFrame.new(0, 0, -Rules.BARREL)
	return hull, along
end

local function hush(it: Machine)
	it.charge = 0
	it.model:SetAttribute("Charge", 0)
	Sidearm.drop(it.muzzle)
end

local function down(it: Machine)
	it.isDown = true
	hush(it)
	for _, model in it.parts do
		Sidearm.drop(model)
	end
	local hull = put(it)
	it.model:SetAttribute("From", hull)
	it.model:SetAttribute("DownAt", now())
	it.model:SetAttribute("Mode", "Down")
	round:SetAttribute("Siege", false)
	for player, much in it.helped do
		if player.Parent then
			Credits.add(player, "Swat", math.clamp(math.ceil(much / 6), 1, 8))
		end
	end
	HuntNews.say("The siege walker is down. That was the biggest thing EON had out here.", "Good")
	-- What is left can be stood behind, once it has stopped moving.
	task.delay(Rules.FALLS + 0.6, function()
		if it.model.Parent then
			local block = Instance.new("Part")
			block.Name = "Wreck"
			block.Size = Vector3.new(10.5, 6.4, 15)
			block.Transparency = 1
			block.Anchored = true
			block.CFrame = Rules.fallen(hull, 99)
			block.Parent = it.model
		end
	end)
end

local function onHit(it: Machine, name: Rules.SiteName, player: Player, much: number)
	local struck = if it.isDown then nil else Rules.hit(it.fight, name, much)
	if not struck then
		return
	end
	it.helped[player] = (it.helped[player] or 0) + much
	local model = it.parts[name]
	model:SetAttribute("Health", Rules.health(it.fight, name))
	if struck == "Off" then
		model:SetAttribute("State", "Vent")
		model:SetAttribute("Health", 1)
		if it.fight.burst == 0 then
			HuntNews.say("There goes some of its armour.", "Good")
		end
	elseif struck == "Burst" or struck == "Down" then
		model:SetAttribute("State", "Burst")
		model:SetAttribute("Hits", 2)
		Sidearm.drop(model)
		if struck == "Down" then
			down(it)
		elseif it.charge > 0 then
			hush(it) -- it staggers, and that shot goes nowhere
			it.fires = now() + Rules.FIRES * 0.6
		end
	end
end

local function begin(day: number)
	local model = Instance.new("Model")
	model.Name = "Siege"
	model:SetAttribute("Began", now())
	model:SetAttribute("Leaves", 0)
	model:SetAttribute("Charge", 0)
	model:SetAttribute("Aim", WALLS[1])
	model:SetAttribute("Mode", "Walk")
	local it: Machine = {
		model = model,
		fight = Rules.fight(#Players:GetPlayers(), day),
		parts = {} :: { [Rules.SiteName]: Model },
		muzzle = target("Muzzle", Vector3.new(3.4, 3.4, 3.4), model),
		began = now(),
		leaves = 0,
		fires = now() + Rules.OPENS,
		charge = 0,
		aim = WALLS[1],
		shots = 0,
		shells = now() + Rules.OPENS + 4,
		steps = {},
		helped = {},
		isDown = false,
	}
	for name in Rules.SITES do
		local isSide = name == "Left" or name == "Right"
		local part = target(name, if isSide then Vector3.new(5.4, 5.4, 1) else Vector3.new(3.8, 4.4, 1), model)
		part:SetAttribute("State", "Plate")
		part:SetAttribute("Faces", true)
		it.parts[name] = part
	end
	put(it)
	model.Parent = folder
	CollectionService:AddTag(model, "Siege")
	for name, part in it.parts do
		Sidearm.track(part, part.PrimaryPart :: BasePart, function(player, blow)
			onHit(it, name, player, blow.much)
		end, { takesBlow = true })
	end
	machine = it
	round:SetAttribute("Siege", true)
	HuntNews.say("Something very big is coming over the field. EON has built a siege walker.", "Bad")
end

local function clear()
	local it = machine
	if it then
		for _, model in it.parts do
			Sidearm.drop(model)
		end
		Sidearm.drop(it.muzzle)
		it.model:Destroy()
		machine = nil
		round:SetAttribute("Siege", false)
	end
	table.clear(falling)
	state = nil
	clock = 0
end

local function charge(it: Machine)
	it.aim = WALLS[random:NextInteger(1, #WALLS)]
	it.charge = now() + Rules.CHARGES
	it.fight.charge = it.fight.chargeMost
	it.model:SetAttribute("Aim", it.aim)
	it.model:SetAttribute("Charge", it.charge)
	Sidearm.track(it.muzzle, it.muzzle.PrimaryPart :: BasePart, function(player, blow)
		if it.charge <= 0 or it.isDown then
			return
		end
		it.helped[player] = (it.helped[player] or 0) + blow.much
		local isLost = Rules.choke(it.fight, blow.much)
		it.muzzle:SetAttribute("Health", math.clamp(it.fight.charge / it.fight.chargeMost, 0, 1))
		if isLost then
			it.model:SetAttribute("Choked", ((it.model:GetAttribute("Choked") or 0) :: number) + 1)
			hush(it)
			it.fires = now() + Rules.FIRES
		end
	end, { takesBlow = true })
end

local function fight(it: Machine, day: number)
	local time = now()
	local hull, along = put(it)
	if it.leaves > 0 then
		if Rules.isAway(along) then
			it.model:Destroy()
			machine = nil
			round:SetAttribute("Siege", false)
		end
		return
	end
	if it.charge > 0 and time >= it.charge then
		it.shots += 1
		it.model:SetAttribute("Shots", it.shots)
		hush(it)
		Raid.harm(Rules.harm(day))
		hurt(it.aim * Vector3.new(1, 0, 1) + Vector3.new(0, 3, 3), Rules.NEAR_BLAST, Rules.BLAST_HURTS)
		it.fires = time + Rules.FIRES - Rules.CHARGES
		if it.shots >= Rules.SHOTS then
			it.leaves = time + 2
			it.model:SetAttribute("Leaves", it.leaves)
			HuntNews.say("It has fired all it had, and it is walking away from here.", "Bad")
			return
		end
	elseif it.charge <= 0 and time >= it.fires then
		charge(it)
	end
	local list = people()
	if time >= it.shells then
		it.shells = time + Rules.SHELLS
		local near = {}
		for _, one in list do
			if one.isOut and (one.root.Position - hull.Position).Magnitude < OUT_THERE then
				table.insert(near, one)
			end
		end
		random:Shuffle(near)
		for index = 1, math.min(#near, Rules.shells(#list)) do
			local root = near[index].root
			local lead = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1) * random:NextNumber(0, 0.9)
			if lead.Magnitude > 16 then
				lead = lead.Unit * 16
			end
			local at = Vector3.new(root.Position.X, 0, root.Position.Z) + lead
			-- Not through the roof of the hall.
			if math.abs(at.X) > HALL.X or math.abs(at.Z) > HALL.Z then
				table.insert(falling, { at = at, when = time + Rules.FLIES })
				shell:FireAllClients(hull * Vector3.new(0, 5.6, 1.4), at, time + Rules.FLIES)
			end
		end
	end
	for index = 1, 4 do
		local foot, air, number = Rules.foot(index, along)
		if air == 0 and it.steps[index] ~= number then
			if it.steps[index] then
				hurt(foot + Vector3.new(0, 3, 0), Rules.STAMPS, Rules.STAMP_HURTS)
			end
			it.steps[index] = number
		end
	end
end

-- Until version 61 it also wanted both guards on their feet. One of them is mostly down after
-- the first wave, and then it did not come at all.
local function mayBegin(isLate: boolean): boolean
	if ((round:GetAttribute("Horde") or 0) :: number) > 0 or Hazards.pressing(isLate) > 0 or Storm.thick() > 0 or ((round:GetAttribute("Blackout") or 0) :: number) > now() then
		return false
	end
	for _, one in people() do
		if (one.root.Position - HOME).Magnitude < NEAR then
			return true
		end
	end
	return false
end

local function step(dt: number)
	local day = Raid.day()
	if not day then
		if state then
			clear()
		end
		return
	end
	local current = state
	if not current or current.day ~= day then
		clear()
		current = Rules.new(day, random:NextNumber(), Today.span("Siege"))
		state = current
	end
	assert(current)
	clock += dt
	if RunService:IsStudio() and Workspace:GetAttribute("HuntSiege") == true and not machine then
		Workspace:SetAttribute("HuntSiege", nil)
		current.isDone = true
		begin(day)
	elseif Rules.step(current, dt, clock, current.left <= dt and mayBegin(current.waited >= Rules.HOLDS)) then
		begin(day)
	end
	local time = now()
	for index = #falling, 1, -1 do
		if time >= falling[index].when then
			hurt(falling[index].at + Vector3.new(0, 3, 0), Rules.SHELL_REACH, Rules.SHELL_HURTS)
			table.remove(falling, index)
		end
	end
	local it = machine
	if it and not it.isDown then
		fight(it, day)
	end
end

function Siege.isOn(): boolean
	return machine ~= nil and not (machine :: Machine).isDown
end

function Siege.build(newRound: Instance)
	round = newRound
	round:SetAttribute("Siege", false)
	folder = Instance.new("Folder")
	folder.Name = "Sieges"
	folder.Parent = Workspace
	shell = Instance.new("RemoteEvent")
	shell.Name = "SiegeShell"
	shell.Parent = round
	local left = 0
	RunService.Heartbeat:Connect(function(dt: number)
		left += dt
		if left >= STEP then
			local passed = math.min(left, 0.2)
			left = 0
			step(passed)
		end
	end)
end

return Siege
