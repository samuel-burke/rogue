--!strict
-- The door of the garage. It goes up for people and for the white guards, and stays shut for
-- EON's machines: those beat on it until it falls in (shared/DoorRules.luau).
--
--   GarageDoor.build(round, room)   once
--   GarageDoor.isShut()             in the way of a machine
--   GarageDoor.hit(amount)          true if that broke it
--   GarageDoor.warn()              machines are about: only for who walks to it
--   GarageDoor.pass(at)             one of ours is on its way through
--   GarageDoor.reset()              whole again, for a new day

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.DoorRules)
local Credits = require(script.Parent.Credits)
local Props = require(script.Parent.Props)
local Upgrades = require(script.Parent.Upgrades)

local SHUT = CFrame.new(0, 5, Rules.Z - 0.35)
local UP = Vector3.new(0, 10.2, 0)
local STEEL = Color3.fromRGB(96, 100, 104)
local FLAT = Vector3.new(1, 0, 1)
local MIDDLE = Vector3.new(0, 0, Rules.Z)
local LOOKS = { Whole = "BlastShutter", Hurt = "DoorHurt", Wreck = "DoorWreck" }

local GarageDoor = {}

local round: Instance
local folder: Folder? = nil
local leaf: Part? = nil
local prompt: ProximityPrompt? = nil
local sparks: ParticleEmitter? = nil
local looks: { [string]: Model } = {}
local look = ""
local left = Rules.FULL
local waryUntil = 0
local isOpen = false
local openUntil = 0
local bangAt = 0

local function wear(name: string)
	if name == look then
		return
	end
	look = name
	for own, model in looks do
		for _, mesh in model:GetChildren() do
			if mesh:IsA("BasePart") then
				mesh.Transparency = if own == name then 0 else 1
			end
		end
	end
end

local function move(isUp: boolean)
	local slab = leaf
	if not slab or isOpen == isUp then
		return
	end
	isOpen = isUp
	-- Never in anybody's way while it moves.
	slab.CanCollide, slab.CanQuery = not isUp, not isUp
	TweenService:Create(slab, TweenInfo.new(if isUp then 0.55 else 0.8, Enum.EasingStyle.Quad), { CFrame = if isUp then SHUT + UP else SHUT }):Play()
	round:SetAttribute("GarageDoor", if isUp then "Up" else "Down")
end

function GarageDoor.isShut(): boolean
	return leaf ~= nil and left > 0 and not isOpen
end

local function publish()
	round:SetAttribute("DoorLeft", math.ceil(left))
end

-- What is left of it, thrown into the hall.
local function fall()
	local slab = leaf :: Part
	local dead = Instance.new("Part")
	dead.Name = "FallenDoor"
	dead.Size = Vector3.new(11.5, 9.6, 0.5)
	dead.CFrame = SHUT + Vector3.new(0, 0, -0.6)
	dead.Transparency = 1
	dead.CanQuery = false
	dead.CustomPhysicalProperties = PhysicalProperties.new(2, 0.9, 0.05)
	if not Props.fit("DoorWreck", dead, CFrame.new(0, -5, 0)) then
		dead.Transparency, dead.Color, dead.Material = 0, STEEL, Enum.Material.DiamondPlate
	end
	dead.Parent = folder
	dead.AssemblyLinearVelocity = Vector3.new(0, 4, -26)
	dead.AssemblyAngularVelocity = Vector3.new(-2.6, 0.2, 0.3)
	Debris:AddItem(dead, 9)
	slab.CanCollide, slab.CanQuery = false, false
	wear("Open")
	round:SetAttribute("GarageDoor", "Broken")
end

function GarageDoor.hit(amount: number): boolean
	if not GarageDoor.isShut() then
		return false
	end
	left = math.max(0, left - amount * (if Upgrades.has("Door") then Rules.JACKS else 1))
	publish()
	local clock = os.clock()
	if clock >= bangAt and leaf then
		bangAt = clock + 0.45 + math.random() * 0.35
		round:SetAttribute("DoorBang", Workspace:GetServerTimeNow())
		if sparks then
			sparks:Emit(14)
		end
		-- It jumps in its rails.
		leaf.CFrame = SHUT * CFrame.new(0, 0, -0.3) * CFrame.Angles(math.rad(-1), 0, 0)
		TweenService:Create(leaf, TweenInfo.new(0.22), { CFrame = SHUT }):Play()
	end
	if left <= 0 then
		fall()
		return true
	end
	wear(Rules.look(left))
	return false
end

function GarageDoor.warn()
	waryUntil = os.clock() + 1
end

function GarageDoor.pass(at: Vector3)
	if ((at - MIDDLE) * FLAT).Magnitude < Rules.OPENS then
		openUntil = os.clock() + Rules.STAYS
	end
end

local function mendBy(amount: number)
	local wasBroken = left <= 0
	left = math.min(Rules.FULL, left + amount)
	publish()
	wear(Rules.look(left))
	if wasBroken and leaf then
		isOpen = false
		leaf.CFrame = SHUT + UP
		move(true)
		openUntil = os.clock() + Rules.STAYS
	end
end

local function mend(player: Player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or left >= Rules.FULL or ((root.Position - MIDDLE) * FLAT).Magnitude > 16 then
		return
	end
	Credits.add(player, "Mend", 1)
	mendBy(Rules.MENDS)
end

-- Whole at once (Drops.luau).
function GarageDoor.patch()
	if leaf and left < Rules.FULL then
		mendBy(Rules.FULL)
	end
end

function GarageDoor.reset()
	if not leaf then
		return
	end
	left = Rules.FULL
	publish()
	wear("Whole")
	isOpen = not isOpen
	move(not isOpen)
end

-- Somebody of ours near it. A drone that comes in has the code for it.
local function isWanted(room: Instance): boolean
	local isWary = os.clock() < waryUntil or (round:GetAttribute("Horde") or 0) ~= 0
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 and root.Position.Y < 14 then
			if Rules.isWanted(root.Position, root.AssemblyLinearVelocity, isWary) then
				return true
			end
		end
	end
	for _, model in CollectionService:GetTagged("Shootable") do
		local body = model:IsA("Model") and (model.PrimaryPart or model:FindFirstChild("Body"))
		if body and body:IsA("BasePart") and body.Position.Y > 3.5 and ((body.Position - MIDDLE) * FLAT).Magnitude < 12 and model:GetAttribute("Mode") == nil then
			return true
		end
	end
	-- The blast shutter of a siege comes down in its place.
	local hazards = room:FindFirstChild("Hazards")
	return hazards ~= nil and hazards:FindFirstChild("Shutter") ~= nil
end

function GarageDoor.build(newRound: Instance, room: Instance)
	round = newRound
	local made = Instance.new("Folder")
	made.Name = "GarageDoor"
	folder = made
	local slab = Instance.new("Part")
	slab.Name = "Leaf"
	slab.Anchored = true
	slab.Size = Vector3.new(12, 10, 0.5)
	slab.CFrame = SHUT
	slab.Color, slab.Material = STEEL, Enum.Material.DiamondPlate
	slab.Parent = made
	leaf = slab
	for name, prop in LOOKS do
		local model = Props.fit(prop, slab, CFrame.new(0, -5, 0))
		if model then
			looks[name] = model
			slab.Transparency = 1
		end
	end
	local bits = Instance.new("ParticleEmitter")
	bits.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	bits.Enabled = false
	bits.Lifetime = NumberRange.new(0.25, 0.7)
	bits.Speed = NumberRange.new(9, 20)
	bits.SpreadAngle = Vector2.new(70, 70)
	bits.EmissionDirection = Enum.NormalId.Front
	bits.Acceleration = Vector3.new(0, -50, 0)
	bits.Size = NumberSequence.new(0.3, 0)
	bits.LightEmission = 1
	bits.Color = ColorSequence.new(Color3.fromRGB(255, 190, 90))
	bits.Parent = slab
	sparks = bits
	-- By the frame, inside, so that it can be reached with the door up or gone.
	local spot = Instance.new("Part")
	spot.Name = "DoorMotor"
	spot.Anchored, spot.CanCollide, spot.CanQuery, spot.CanTouch = true, false, false, false
	spot.Transparency = 1
	spot.Size = Vector3.one
	spot.CFrame = CFrame.new(-7.6, 3.5, Rules.Z - 1.6)
	spot.Parent = made
	local ask = Instance.new("ProximityPrompt")
	ask.Name = "MendDoor"
	ask.ActionText = "Repair"
	ask.ObjectText = "Door"
	ask.HoldDuration = Rules.MEND_SECONDS
	ask.MaxActivationDistance = 9
	ask.RequiresLineOfSight = false
	ask.Enabled = false
	ask.Parent = spot
	ask.Triggered:Connect(mend)
	prompt = ask
	made.Parent = room
	round:SetAttribute("GarageDoor", "Down")
	publish()
	wear("Whole")
	local since = 0
	RunService.Heartbeat:Connect(function(dt: number)
		since += dt
		if since < 0.1 then
			return
		end
		since = 0
		ask.Enabled = left < Rules.FULL - 5
		if left <= 0 then
			return
		end
		local clock = os.clock()
		if isWanted(room) then
			openUntil = clock + Rules.STAYS
		end
		move(clock < openUntil)
	end)
end

return GarageDoor
