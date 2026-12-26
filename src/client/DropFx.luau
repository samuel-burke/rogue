--!strict
-- The light and the sound of what felled machines leave lying (server/Drops.luau).
--
--   DropFx.start(round)

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.DropRules)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local WalkerFx = require(script.Parent.WalkerFx)

local TAKEN = { Charge = "HeliCharge", Pulse = "HeliPulse", Patch = "PanelFall" }

local DropFx = {}
local lights: { [Instance]: PointLight } = {}

local function add(model: Instance)
	local spot = model:WaitForChild("Spot", 5)
	local color = Rules.COLORS[model:GetAttribute("Kind") :: Rules.Kind]
	if not spot or not color or lights[model] then
		return
	end
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 14
	light.Shadows = false
	light.Parent = spot
	local embers = Instance.new("ParticleEmitter")
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.Color = ColorSequence.new(color)
	embers.LightEmission = 1
	embers.Rate = 9
	embers.Lifetime = NumberRange.new(0.6, 1.4)
	embers.Speed = NumberRange.new(1.5, 4)
	embers.SpreadAngle = Vector2.new(28, 28)
	embers.Size = NumberSequence.new(0.28, 0)
	embers.Parent = spot
	lights[model] = light
end

function DropFx.start(round: Instance)
	CollectionService:GetInstanceAddedSignal("Drop"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Drop"):Connect(function(model)
		lights[model] = nil
	end)
	for _, model in CollectionService:GetTagged("Drop") do
		task.spawn(add, model)
	end
	RunService.Heartbeat:Connect(function()
		if next(lights) == nil then
			return
		end
		local now = Workspace:GetServerTimeNow()
		for model, light in lights do
			local left = ((model:GetAttribute("Till") or 0) :: number) - now
			-- It breathes, and stutters when it is nearly gone.
			light.Brightness = if left < Rules.FADES and math.noise(now * 7, 3.3) > 0.05 then 0.3 else 3 + 1.4 * math.sin(now * 4)
		end
	end)
	round:GetAttributeChangedSignal("DropTaken"):Connect(function()
		local at = round:GetAttribute("DropTaken")
		local kind = round:GetAttribute("DropKind")
		if typeof(at) ~= "Vector3" or type(kind) ~= "string" then
			return
		end
		Foley.at(TAKEN[kind] or "PanelFall", at)
		WalkerFx.sparks(at + Vector3.new(0, 1, 0), 30)
		local camera = Workspace.CurrentCamera
		if camera and kind == "Pulse" then
			Cinema.shake(0.5 * math.clamp(1 - (camera.CFrame.Position - at).Magnitude / 80, 0, 1))
		end
	end)
end

return DropFx
