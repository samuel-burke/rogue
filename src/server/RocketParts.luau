--!strict
-- What each part brought home does to the rocket, seen from the garage:
--
--   FUEL      frost on the tanks, and cold gas pouring off them
--   GUIDANCE  lights running up the launch tower (moved by SortieHud.luau)
--   KEYS      the arm lit to the ship's door, and the engines glowing
--
-- Rocket.luau knows nothing of this. The parts found aboard are shared as
-- "RocketParts" on the round, as names with commas between them.

local LaunchSite = require(script.Parent.LaunchSite)

local ORDER = { "FUEL", "GUIDANCE", "KEYS" }
local FROST = Color3.fromRGB(226, 240, 250)
local COLD = Color3.fromRGB(196, 226, 255)
local OFF = Color3.fromRGB(40, 44, 50)
local AMBER = Color3.fromRGB(255, 170, 60)
local FIRE = Color3.fromRGB(255, 130, 50)
local TOWER_FACE = 8.4 -- from the tower's middle to its side facing the base

local RocketParts = {}
RocketParts.Order = ORDER

local round: Instance
local rocketModel: Model
local aboard: { [string]: boolean } = {}
local frost: { BasePart } = {}
local vents: { ParticleEmitter } = {}
local lamps: { BasePart } = {}
local rails: { [BasePart]: { color: Color3, material: Enum.Material } } = {}
local glows: { BasePart } = {}
local armLights: { Light } = {}

local function band(root: BasePart, at: CFrame, height: number, wide: number)
	local p = Instance.new("Part")
	p.Name = "Frost"
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(height, wide, wide)
	p.CFrame = at * CFrame.Angles(0, 0, math.rad(90))
	p.Color = FROST
	p.Material = Enum.Material.Ice
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = root
	joint.Part1 = p
	joint.Parent = p
	p.Parent = rocketModel
	table.insert(frost, p)

	local spot = Instance.new("Attachment")
	spot.Position = Vector3.new(0, 0, -wide / 2) -- the side facing the base or away, both show
	spot.Parent = p
	local vent = Instance.new("ParticleEmitter")
	vent.Texture = "rbxasset://textures/particles/smoke_main.dds"
	vent.Rate = 9
	vent.Lifetime = NumberRange.new(4, 6)
	vent.Speed = NumberRange.new(3, 7)
	vent.SpreadAngle = Vector2.new(40, 40)
	vent.Acceleration = Vector3.new(3, -3, 0)
	vent.Size = NumberSequence.new(5, 22)
	vent.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.55), NumberSequenceKeypoint.new(1, 1) })
	vent.Color = ColorSequence.new(FROST)
	vent.LightEmission = 0.15
	vent.LightInfluence = 0.6
	vent.Enabled = false
	vent.Parent = spot
	table.insert(vents, vent)
end

local function show()
	local hasFuel, hasGuidance, hasKeys = aboard.FUEL == true, aboard.GUIDANCE == true, aboard.KEYS == true
	for _, p in frost do
		p.Transparency = if hasFuel then 0.35 else 1
	end
	for _, vent in vents do
		vent.Enabled = hasFuel
	end
	for _, p in lamps do
		p.Color = if hasGuidance then COLD else OFF
		p.Material = if hasGuidance then Enum.Material.Neon else Enum.Material.Metal
	end
	for p, was in rails do
		p.Color = if hasKeys then AMBER else was.color
		p.Material = if hasKeys then Enum.Material.Neon else was.material
	end
	for _, light in armLights do
		light.Enabled = hasKeys
	end
	for _, p in glows do
		p.Transparency = if hasKeys then 0.45 else 1
	end
	local names = {}
	for _, name in ORDER do
		if aboard[name] then
			table.insert(names, name)
		end
	end
	round:SetAttribute("RocketParts", table.concat(names, ","))
end

function RocketParts.has(name: string): boolean
	return aboard[name] == true
end

function RocketParts.count(): number
	local count = 0
	for _, name in ORDER do
		if aboard[name] then
			count += 1
		end
	end
	return count
end

function RocketParts.add(name: string)
	aboard[name] = true
	show()
end

-- The first `count` of them, and no others. Only while the rocket is parked.
function RocketParts.set(count: number)
	table.clear(aboard)
	for index, name in ORDER do
		if index <= count then
			aboard[name] = true
		end
	end
	show()
end

-- `model` is the rocket, standing on its pad.
function RocketParts.build(model: Model, newRound: Instance)
	round = newRound
	rocketModel = model
	local pad = LaunchSite.Pad
	local booster = model:FindFirstChild("BoosterRoot") :: BasePart
	local ship = model:FindFirstChild("ShipRoot") :: BasePart
	band(booster, pad * CFrame.new(0, 40, 0), 20, 15.6)
	band(booster, pad * CFrame.new(0, 86, 0), 22, 15.6)
	band(ship, pad * CFrame.new(0, 135, 0), 14, 15.8)

	local folder = Instance.new("Folder")
	folder.Name = "TowerRun"
	for index = 1, 8 do
		local p = Instance.new("Part")
		p.Name = tostring(index)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.new(9, 2.6, 0.6)
		-- The tower's own back is to the base, so its front is the far side.
		p.CFrame = LaunchSite.Tower * CFrame.new(0, 10 + index * 27, TOWER_FACE)
		p.Parent = folder
		table.insert(lamps, p)
	end
	folder.Parent = model

	for _, item in model:GetDescendants() do
		if not item:IsA("BasePart") then
			continue
		end
		if item.Name == "EngineGlow" then
			table.insert(glows, item)
		elseif item.Name == "Rail" or item.Name == "RailPost" then
			local from = (item.Position - pad.Position) * Vector3.new(1, 0, 1)
			if from.Magnitude < 40 then
				rails[item] = { color = item.Color, material = item.Material }
				if item.Name == "RailPost" then
					local light = Instance.new("PointLight")
					light.Color = AMBER
					light.Range = 26
					light.Brightness = 3
					light.Shadows = false
					light.Enabled = false
					light.Parent = item
					table.insert(armLights, light)
				end
			end
		end
	end
	-- Under the engines, as if they were being warmed.
	local heat = Instance.new("Attachment")
	heat.Position = booster.CFrame:PointToObjectSpace((pad * CFrame.new(0, 1, 0)).Position)
	heat.Parent = booster
	local light = Instance.new("PointLight")
	light.Color = FIRE
	light.Range = 48
	light.Brightness = 4
	light.Shadows = false
	light.Enabled = false
	light.Parent = heat
	table.insert(armLights, light)
	show()
end

return RocketParts
