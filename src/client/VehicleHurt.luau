--!strict
-- How the army truck and the town's vehicles look when they have had enough: soot over the
-- paint, sparks with every hit, windows that go one after the other, lamps that flicker and
-- die, and at last a fire under the hood. The roadster has its own (CarFx.luau).
--
-- Only for looks. Every client works it out from "Hull" (server/VehicleHull.luau), which also
-- makes the smoke. Repaired, everything is as it was.
--
--   VehicleHurt.start()   once

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FireLook = require(ReplicatedStorage.Shared.FireLook)
local CarHurt = require(ReplicatedStorage.Shared.CarHurt)

local TAGS = { "TownCar", "ArmyTruck" }
local FAR = 300 -- studs from the camera
local AGAIN = 1 -- seconds: parts can arrive late
local SOOT_FROM, STEPS = 80, 8 -- of the hull
local SOOT = Color3.fromRGB(128, 114, 104)
local SIDES_FROM, ALL_FROM = 55, 25 -- the doors' windows go, then the others
local FLICKER_FROM, FIRE_FROM = 40, 22
-- Where the fire comes out, from the middle of the chassis: on top of the hood, or it burns
-- inside where nobody sees it.
local HOODS: { [string]: Vector3 } = {
	Interceptor = Vector3.new(0, 0.8, -4.6),
	Scout = Vector3.new(0, 1.35, -4.6),
	Carrier = Vector3.new(0, 1.9, -5.5),
	Warden = Vector3.new(0, 1.55, -4.6),
	Truck = Vector3.new(0, 1, -9.6),
}
local DEAD = Color3.fromRGB(38, 40, 42)

type Was = { color: Color3, clear: number, material: Enum.Material }
type State = {
	hull: number,
	look: string, -- what is shown now
	checked: number,
	was: { [Instance]: Was },
	lamps: { BasePart },
	isLit: boolean,
	sparks: ParticleEmitter?,
	fire: ParticleEmitter?,
	glow: PointLight?,
}

local VehicleHurt = {}
local states: { [Model]: State } = {}

local function emitter(name: string, texture: string, parent: Instance): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Name = name
	made.Texture = texture
	made.LightInfluence = 0
	made.Enabled = false
	made.Parent = parent
	return made
end

-- Made with its first wound: most of them are never touched.
local function kindle(state: State, hood: Instance)
	local sparks = emitter("HurtSparks", "rbxasset://textures/particles/sparkles_main.dds", hood)
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 196, 110))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.35, 0)
	sparks.Lifetime = NumberRange.new(0.3, 0.7)
	sparks.Speed = NumberRange.new(12, 26)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.Acceleration = Vector3.new(0, -60, 0)
	sparks.Rate = 0
	local fire = emitter("HurtFire", "rbxasset://textures/particles/fire_main.dds", hood)
	fire.LightEmission = 0.9
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 205, 110), Color3.fromRGB(230, 70, 20))
	fire.Size = NumberSequence.new(2.4, 0.4)
	fire.Transparency = NumberSequence.new(0.1, 1)
	fire.Lifetime = NumberRange.new(0.4, 0.8)
	fire.Speed = NumberRange.new(3, 7)
	fire.SpreadAngle = Vector2.new(35, 35)
	fire.Rate = 14
	FireLook.dress(fire, "Flames", 1.8)
	local glow = Instance.new("PointLight")
	glow.Name = "HurtGlow"
	glow.Color = Color3.fromRGB(255, 140, 50)
	glow.Range = 18
	glow.Shadows = false
	glow.Enabled = false
	glow.Parent = hood
	state.sparks, state.fire, state.glow = sparks, fire, glow
end

local function lookOf(hull: number): string
	local soot = math.clamp(math.ceil((SOOT_FROM - hull) / SOOT_FROM * STEPS), 0, STEPS)
	local windows = if hull < ALL_FROM then 2 elseif hull < SIDES_FROM then 1 else 0
	return `{soot} {windows} {hull <= 0}`
end

local function dress(model: Model, state: State)
	local hull = state.hull
	local soot = math.clamp(math.ceil((SOOT_FROM - hull) / SOOT_FROM * STEPS), 0, STEPS) / STEPS
	local paint = Color3.new(1, 1, 1):Lerp(SOOT, soot)
	table.clear(state.lamps)
	for _, item in model:GetDescendants() do
		if item:IsA("SurfaceAppearance") then
			-- What the tyres are baked on is as black as it gets.
			if not string.find((item.Parent :: Instance).Name, "Rubber") then
				(item :: any).Color = paint
			end
		elseif item:IsA("MeshPart") and item:GetAttribute("Door") == nil then
			local name = item.Name
			if string.find(name, "Glass") then
				local was = state.was[item] or { color = item.Color, clear = item.Transparency, material = item.Material }
				state.was[item] = was
				local isDoor = string.find((item.Parent :: Instance).Name, "Body") == nil
				local isGone = hull < ALL_FROM or (isDoor and hull < SIDES_FROM)
				item.Transparency = if isGone then 1 else was.clear
			elseif string.find(name, "Glow") or string.find(name, "Tail") then
				local was = state.was[item] or { color = item.Color, clear = item.Transparency, material = item.Material }
				state.was[item] = was
				local isDead = hull <= 0
				item.Color = if isDead then DEAD else was.color
				item.Material = if isDead then Enum.Material.SmoothPlastic else was.material
				if string.find(name, "Glow") then
					table.insert(state.lamps, item)
				end
			end
		end
	end
	state.isLit = true
end

local function light(state: State, isLit: boolean)
	if state.isLit == isLit then
		return
	end
	state.isLit = isLit
	for _, lamp in state.lamps do
		local was = state.was[lamp]
		if was then
			lamp.Color = if isLit then was.color else DEAD
			lamp.Material = if isLit then was.material else Enum.Material.SmoothPlastic
		end
	end
end

local function show(model: Model, now: number, isNear: boolean)
	local hull = (model:GetAttribute("Hull") or CarHurt.FULL) :: number
	local state = states[model]
	if not state then
		if hull >= CarHurt.FULL then
			return
		end
		state = { hull = CarHurt.FULL, look = "", checked = 0, was = {}, lamps = {}, isLit = true, sparks = nil, fire = nil, glow = nil }
		states[model] = state
		model.Destroying:Once(function()
			states[model] = nil
		end)
	end
	local root = model.PrimaryPart
	if root and not state.sparks then
		local hood = Instance.new("Attachment")
		hood.Name = "Wound"
		hood.Position = HOODS[(model:GetAttribute("Kind") or "Truck") :: string] or HOODS.Truck
		hood.Parent = root
		kindle(state, hood)
	end
	local lost = state.hull - hull
	state.hull = hull
	if lost > 0 and isNear and state.sparks then
		state.sparks:Emit(math.clamp(math.floor(lost), 6, 24))
	end
	local look = lookOf(hull)
	if look ~= state.look or (isNear and hull < SOOT_FROM and now - state.checked > AGAIN) then
		state.look, state.checked = look, now
		dress(model, state)
	end
	if hull > 0 then
		light(state, not (isNear and hull < FLICKER_FROM and math.noise(now * 7, 3.3) > 0.12))
	end
	local isBurning = isNear and hull < FIRE_FROM and model:GetAttribute("Sunk") ~= true
	if state.fire and state.glow then
		if state.fire.Enabled ~= isBurning then
			state.fire.Enabled = isBurning
			state.glow.Enabled = isBurning
		end
		if isBurning then
			state.fire.Rate = if hull <= 0 then 34 else 14
			state.glow.Brightness = 2 + math.noise(now * 9) * 1.5
		end
	end
end

function VehicleHurt.start()
	RunService.RenderStepped:Connect(function()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local now = os.clock()
		for _, tag in TAGS do
			for _, model in CollectionService:GetTagged(tag) do
				if model:IsA("Model") and model.PrimaryPart and model:IsDescendantOf(Workspace) then
					show(model, now, (camera.CFrame.Position - model.PrimaryPart.Position).Magnitude < FAR)
				end
			end
		end
	end)
end

return VehicleHurt
