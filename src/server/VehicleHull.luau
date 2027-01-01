--!strict
-- What the army truck and the vehicles in the town can take. The car has more to it
-- (CarDamage.luau), but the numbers are the same (shared/CarHurt.luau).
--
--   VehicleHull.build(model, size)     once. `size` is that of its body, for where the hood is
--   VehicleHull.hit(model, amount)     what goes through it, shoots at it, falls on it
--   VehicleHull.scrape(model, kind)    a fence: that alone never breaks it
--   VehicleHull.mend(model, amount)    better by so much (Garage.luau)
--   VehicleHull.isBroken(model)
--   VehicleHull.reset(model)           as new
--
-- Shared, on the model: Hull (0 to 100), and Broken. Then it only rolls
-- (client/TruckControls.luau) until somebody has been under the hood.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Breaks = require(Shared.Breaks)
local CarHurt = require(Shared.CarHurt)
local Credits = require(script.Parent.Credits)

local REACH = 9

type Hull = { left: number, prompt: ProximityPrompt, smoke: ParticleEmitter, hood: Vector3 }

local VehicleHull = {}
local hulls: { [Model]: Hull } = {}

local function publish(model: Model, hull: Hull)
	local shown = math.ceil(hull.left)
	if model:GetAttribute("Hull") ~= shown then
		model:SetAttribute("Hull", shown)
	end
	local isBroken = if hull.left <= 0 then true else nil
	if model:GetAttribute("Broken") ~= isBroken then
		model:SetAttribute("Broken", isBroken)
	end
	hull.smoke.Enabled = hull.left < CarHurt.SMOKES
	hull.smoke.Rate = if hull.left <= 0 then 22 else 9
end

function VehicleHull.hit(model: Instance, amount: number)
	local hull = hulls[model :: Model]
	if hull then
		hull.left = CarHurt.take(hull.left, amount)
		publish(model :: Model, hull)
	end
end

function VehicleHull.scrape(model: Instance, kind: Breaks.Kind)
	local hull = hulls[model :: Model]
	if hull then
		hull.left = Breaks.hull(hull.left, kind)
		publish(model :: Model, hull)
	end
end

function VehicleHull.mend(model: Instance, amount: number)
	local hull = hulls[model :: Model]
	if hull then
		hull.left = math.min(CarHurt.FULL, hull.left + amount)
		publish(model :: Model, hull)
	end
end

function VehicleHull.isBroken(model: Instance): boolean
	local hull = hulls[model :: Model]
	return hull ~= nil and hull.left <= 0
end

function VehicleHull.reset(model: Instance)
	local hull = hulls[model :: Model]
	if hull then
		hull.left = CarHurt.FULL
		publish(model :: Model, hull)
	end
end

function VehicleHull.build(model: Model, size: Vector3)
	local root = model.PrimaryPart
	if not root or hulls[model] then
		return
	end
	local at = Vector3.new(0, size.Y * 0.3, -size.Z / 2 + 1)
	local spot = Instance.new("Attachment")
	spot.Name = "Hood"
	spot.Position = at
	spot.Parent = root
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "HullSmoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(46, 46, 48))
	smoke.Size = NumberSequence.new(1.4, 5.5)
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(1.4, 2.4)
	smoke.Speed = NumberRange.new(4, 7)
	smoke.SpreadAngle = Vector2.new(14, 14)
	smoke.Enabled = false
	smoke.Parent = spot
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Mend"
	prompt.ActionText = "Repair"
	prompt.ObjectText = "Vehicle"
	prompt.HoldDuration = CarHurt.MEND_SECONDS
	prompt.MaxActivationDistance = REACH
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = spot
	local hull: Hull = { left = CarHurt.FULL, prompt = prompt, smoke = smoke, hood = at }
	hulls[model] = hull
	prompt.Triggered:Connect(function(player: Player)
		local character = player.Character
		local body = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not body or not body:IsA("BasePart") or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
			return
		elseif hull.left >= CarHurt.MEND_BELOW or (body.Position - root.CFrame:PointToWorldSpace(at)).Magnitude > REACH + 4 then
			return
		end
		hull.left = math.min(CarHurt.FULL, hull.left + CarHurt.MENDS)
		Credits.add(player, "Mend", 1)
		publish(model, hull)
	end)
	publish(model, hull)
end

local left = 0
RunService.Heartbeat:Connect(function(dt: number)
	left += dt
	if left < 0.2 then
		return
	end
	left = 0
	for model, hull in hulls do
		local root = model.PrimaryPart
		local isWanted = root ~= nil and hull.left < CarHurt.MEND_BELOW and model:GetAttribute("Sunk") ~= true and root.AssemblyLinearVelocity.Magnitude < 4 and #Players:GetPlayers() > 0
		if hull.prompt.Enabled ~= isWanted then
			hull.prompt.Enabled = isWanted
		end
	end
end)

return VehicleHull
