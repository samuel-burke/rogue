--!strict
-- What EON's hold on the road looks and sounds like from here (server/RoadTraps.luau).
--
--   A trap is heard as it wakes, before it moves, and a pole crackles and throws sparks as
--   long as it can be brought down.
--   With the helicopter hunting (Stage 2 and up) the street lamps ahead of the car go red,
--   and each goes dark as the car has passed it. They come back by themselves.
--
-- Nothing here changes the round: the lamps are only this client's own.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local WalkerFx = require(script.Parent.WalkerFx)

local RoadTrapFx = {}

local RED = Color3.fromRGB(255, 40, 26)
local ARC = Color3.fromRGB(150, 200, 255)
local FLAT = Vector3.new(1, 0, 1)
local AHEAD, BEHIND, BESIDE = 170, 120, 40 -- studs
local LOOK_EVERY = 0.1
local FROM_STAGE = 2
local SPARKS_AGAIN = 0.7
local SHAKES = 90 -- studs from a blast

type Lamp = { light: PointLight, at: Vector3, color: Color3, head: Color3, isOurs: boolean }
local lamps: { Lamp } = {}
local player = Players.LocalPlayer
local started = false

local function partOf(model: Instance, name: string): Vector3?
	local p = model:FindFirstChild(name, true)
	return if p and p:IsA("BasePart") then p.Position else nil
end

local function add(model: Instance)
	if not model:IsA("Model") then
		return
	end
	model:GetAttributeChangedSignal("State"):Connect(function()
		local state = model:GetAttribute("State")
		local lampAt = partOf(model, "TrapLamp") or model:GetPivot().Position
		if model.Name == "RoadArm" then
			if state == "Tell" then
				Foley.at("ArmMotor", lampAt)
			end
		elseif model.Name == "RoadHauler" then
			if state == "Tell" then
				Foley.at("HaulerWakes", lampAt)
			elseif state == "Hit" then
				Foley.at("CarCrash", lampAt)
				WalkerFx.sparks(lampAt, 40)
			end
		elseif model.Name == "RoadPole" then
			local at = partOf(model, "Transformer") or lampAt
			if state == "Falls" then
				Foley.at("PoleCreak", at)
				WalkerFx.sparks(at, 26)
			elseif state == "Blown" then
				Foley.at("PoleBlast", at)
				WalkerFx.flash(at, ARC)
				WalkerFx.sparks(at, 60)
				for _ = 1, 6 do
					WalkerFx.arc(at, at + Vector3.new(math.random(-14, 14), math.random(2, 12), math.random(-14, 14)), ARC)
				end
				local camera = Workspace.CurrentCamera
				local far = if camera then (camera.CFrame.Position - at).Magnitude else math.huge
				if far < SHAKES then
					Cinema.shake(0.6 * (1 - far / SHAKES))
				end
			end
		end
	end)
end

local function findLamps()
	for _, item in Workspace:GetDescendants() do
		local head = if item:IsA("PointLight") and item.Enabled then item.Parent else nil
		-- The block itself, or the glass of the model that took its place.
		if head and head:IsA("BasePart") and (head.Name == "RoadLamp" or (head.Parent and head.Parent.Name == "RoadLamp")) then
			table.insert(lamps, { light = item :: PointLight, at = head.Position * FLAT, color = (item :: PointLight).Color, head = head.Color, isOurs = true })
		end
	end
end

-- The car this player is in, while it is being hunted.
local function hunted(): BasePart?
	local isHunt = false
	for _, hull in CollectionService:GetTagged("Helicopter") do
		isHunt = isHunt or ((hull:GetAttribute("Stage") or 0) :: number) >= FROM_STAGE
	end
	if not isHunt then
		return nil
	end
	for _, model in CollectionService:GetTagged("ThrusterCar") do
		if model:IsA("Model") and (model:GetAttribute("DriverId") == player.UserId or model:GetAttribute("PassengerId") == player.UserId) then
			return model.PrimaryPart
		end
	end
	return nil
end

local function light(root: BasePart?, clock: number)
	for index, lamp in lamps do
		local color, isOn = lamp.color, true
		if root then
			local way = root.CFrame:VectorToObjectSpace(lamp.at - root.Position * FLAT)
			if math.abs(way.X) < BESIDE then
				if way.Z < 0 and -way.Z < AHEAD then
					color = RED
				elseif way.Z >= 0 and way.Z < BEHIND then
					-- One flicker, and out.
					isOn = way.Z < 14 and math.noise(clock * 13, index) > 0
				end
			end
		end
		if lamp.light.Color ~= color then
			lamp.light.Color = color
			local head = lamp.light.Parent
			if head and head:IsA("BasePart") then
				head.Color = if color == RED then RED else lamp.head
			end
		end
		-- A post that has been driven down has its light off by itself.
		if lamp.isOurs ~= isOn then
			lamp.isOurs = isOn
			lamp.light.Enabled = isOn
		end
	end
end

function RoadTrapFx.start()
	if started or not Config.RoadTraps or not Config.WideMap then
		return
	end
	started = true
	for _, model in CollectionService:GetTagged("RoadTrap") do
		add(model)
	end
	CollectionService:GetInstanceAddedSignal("RoadTrap"):Connect(add)
	local wasHunted = false
	local lookAt, sparksAt = 0, 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock >= lookAt then
			lookAt = clock + LOOK_EVERY
			local root = hunted()
			if root and not wasHunted then
				-- All were put right when the last hunt ended.
				table.clear(lamps)
				findLamps()
			end
			if root or wasHunted then
				light(root, clock)
			end
			wasHunted = root ~= nil
		end
		if clock >= sparksAt then
			sparksAt = clock + SPARKS_AGAIN * (0.6 + math.random())
			local camera = Workspace.CurrentCamera
			for _, model in CollectionService:GetTagged("RoadTrap") do
				local at = if model:GetAttribute("State") == "Live" then partOf(model, "Transformer") else nil
				if at and camera and (camera.CFrame.Position - at).Magnitude < 260 then
					WalkerFx.sparks(at, math.random(6, 14))
					WalkerFx.arc(at, at + Vector3.new(math.random(-3, 3), 3.5, math.random(-3, 3)), ARC)
				end
			end
		end
	end)
end

return RoadTrapFx
