--!strict
-- What flies off a walker: dust under its feet, sparks, smoke when it is hurt, the flash
-- of its gun, and current jumping between two points. Walkers.luau says when. Only
-- pictures: nothing here changes the round. No pictures of our own, so nothing to upload.

local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local WalkerFx = {}

local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local HOT = ColorSequence.new(Color3.fromRGB(255, 200, 110), Color3.fromRGB(255, 90, 30))

local function spotAt(at: Vector3, seconds: number): Attachment
	local spot = Instance.new("Attachment")
	spot.WorldPosition = at
	spot.Parent = Workspace.Terrain
	Debris:AddItem(spot, seconds)
	return spot
end

function WalkerFx.sparks(at: Vector3, count: number)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARK
	e.Enabled = false
	e.Lifetime = NumberRange.new(0.3, 0.9)
	e.Speed = NumberRange.new(10, 30)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -55, 0)
	e.Size = NumberSequence.new(0.4, 0)
	e.LightEmission = 1
	e.Color = HOT
	e.Parent = spotAt(at, 2)
	e:Emit(count)
end

-- Along the ground, from a foot or from all of it coming down.
function WalkerFx.dust(at: Vector3, count: number, size: number)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SMOKE
	e.Enabled = false
	e.Lifetime = NumberRange.new(0.5, 1.1)
	e.Speed = NumberRange.new(2, 4 + size)
	e.SpreadAngle = Vector2.new(80, 80)
	e.Drag = 3
	e.Rotation = NumberRange.new(0, 360)
	e.Size = NumberSequence.new(size * 0.5, size * 1.6)
	e.Transparency = NumberSequence.new(0.72, 1)
	e.Color = ColorSequence.new(Color3.fromRGB(132, 122, 106))
	e.Parent = spotAt(at, 2)
	e:Emit(count)
end

-- Goes on until it is destroyed. Off to begin with.
function WalkerFx.smoke(part: BasePart): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Smoke"
	e.Texture = SMOKE
	e.Enabled = false
	e.Rate = 7
	e.Lifetime = NumberRange.new(1.2, 2.2)
	e.Speed = NumberRange.new(1.5, 3)
	e.SpreadAngle = Vector2.new(20, 20)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.new(1, 2, 0)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-40, 40)
	e.Size = NumberSequence.new(0.7, 3)
	e.Transparency = NumberSequence.new(0.45, 1)
	e.Color = ColorSequence.new(Color3.fromRGB(52, 50, 48), Color3.fromRGB(96, 94, 92))
	e.Parent = part
	return e
end

function WalkerFx.flash(at: Vector3, color: Color3)
	local spot = spotAt(at, 0.3)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = 5
	light.Range = 14
	light.Parent = spot
	Debris:AddItem(light, 0.07)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARK
	e.Enabled = false
	e.Lifetime = NumberRange.new(0.05, 0.09)
	e.Speed = NumberRange.new(0, 3)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new(1.6, 0.4)
	e.LightEmission = 1
	e.Color = ColorSequence.new(color)
	e.Parent = spot
	e:Emit(4)
end

-- A quick crooked line of current from one point to the other.
function WalkerFx.arc(from: Vector3, to: Vector3, color: Color3)
	local a, b = spotAt(from, 0.12), spotAt(to, 0.12)
	local line = Instance.new("Beam")
	line.Attachment0, line.Attachment1 = a, b
	line.FaceCamera = true
	line.Color = ColorSequence.new(color)
	line.LightEmission = 1
	line.LightInfluence = 0
	line.Transparency = NumberSequence.new(0.1)
	line.Width0, line.Width1 = 0.12, 0.05
	line.Segments = 8
	line.CurveSize0, line.CurveSize1 = math.random(-20, 20) / 10, math.random(-20, 20) / 10
	line.Parent = a
end

-- How bright its visor is, 0 to 1, `since` seconds after it went out or came on.
-- It stutters both ways, and then it is steady.
function WalkerFx.visor(isOut: boolean, since: number): number
	local span = if isOut then 0.9 else 0.6
	if since >= span then
		return if isOut then 0 else 1
	end
	local share = since / span
	local isLit = math.sin(since * 61) + math.sin(since * 37) > (if isOut then share * 3 - 1.5 else 1.2 - share * 3)
	return if isLit then 1 else 0.12
end

-- Its gun kicks back and comes forward again, `since` seconds after a shot.
function WalkerFx.kick(since: number): CFrame
	if since >= 0.35 then
		return CFrame.identity
	end
	local back = if since < 0.04 then since / 0.04 else 1 - (since - 0.04) / 0.31
	return CFrame.new(0, 0, 0.32 * back) * CFrame.Angles(0.16 * back, 0, 0)
end

return WalkerFx
