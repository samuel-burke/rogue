--!strict
-- The water works: a room off the right wall with the tank, the pumps' console,
-- two settling pools and the two wheels that shut a burst main. The tank and
-- its pipes come from SystemsDecor.luau, and the flood from Hazards.luau.

local TweenService = game:GetService("TweenService")
local Kit = require(script.Parent.DecorKit)

local X0, X1 = 42.5, 68
local Z0, Z1 = -3, 21
local HEIGHT = 14
local MIDDLE = Vector3.new((X0 + X1) / 2, 0, (Z0 + Z1) / 2)

local CONCRETE = Color3.fromRGB(122, 128, 126)
local FLOOR = Color3.fromRGB(94, 100, 100)
local WATER = Color3.fromRGB(28, 84, 90)
local LAMP = Color3.fromRGB(196, 236, 236)
local WHEEL_RED = Color3.fromRGB(176, 44, 34)
local PIPE = Color3.fromRGB(62, 104, 108)

local WaterRoom = {}

-- The doorway in the command room's wall, between two consoles.
WaterRoom.DOOR_Z = NumberRange.new(1.2, 8.3)
WaterRoom.DOOR_HEIGHT = 9
-- How deep it gets before it bursts out.
WaterRoom.FULL = 5.5
-- The machinery looks back at the doorway (+Z is where the player stands).
WaterRoom.MACHINE = CFrame.new(61, 0, 9) * CFrame.Angles(0, math.rad(-90), 0)
-- A wall console looks along its -Z.
WaterRoom.CONSOLE = WaterRoom.MACHINE * CFrame.new(0, 0, -0.6) * CFrame.Angles(0, math.pi, 0)

type Wheel = { at: Vector3, prompt: ProximityPrompt, turn: (share: number) -> () }
type Works = {
	wheels: { Wheel },
	burstAt: Vector3,
	setBurst: (isOn: boolean) -> (),
	setDepth: (depth: number) -> (),
	drain: () -> (),
}
local made: Works? = nil

function WaterRoom.contains(at: Vector3): boolean
	return at.X > X0 and at.X < X1 and at.Z > Z0 and at.Z < Z1 and at.Y < HEIGHT
end

function WaterRoom.works(): Works
	return assert(made, "WaterRoom.build has not run")
end

local function slab(parent: Instance, name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3): Part
	local p = Kit.solid(Kit.part(parent, name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color))
	p.Material = Enum.Material.Concrete
	return p
end

-- A hand wheel on a side wall. `at` looks out of the wall (-Z).
local function buildWheel(parent: Instance, at: CFrame): Wheel
	local model = Instance.new("Model")
	model.Name = "FloodWheel"
	Kit.metal(Kit.rod(model, "Flange", (at * CFrame.new(0, 0, 1)).Position, (at * CFrame.new(0, 0, 0.5)).Position, 2.4, Kit.TRIM))
	Kit.metal(Kit.rod(model, "Stem", (at * CFrame.new(0, 0, 0.6)).Position, (at * CFrame.new(0, 0, -0.2)).Position, 0.5, Kit.METAL))
	local wheel = Instance.new("Model")
	wheel.Name = "Turns"
	local hub = Kit.part(wheel, "Hub", Vector3.new(0.7, 0.7, 0.45), at, WHEEL_RED)
	local count, radius = 14, 1.6
	for index = 1, count do
		local length = 2 * radius * math.tan(math.pi / count) + 0.08
		Kit.part(wheel, "Rim", Vector3.new(length, 0.28, 0.28), at * CFrame.Angles(0, 0, index / count * math.pi * 2) * CFrame.new(0, radius, 0), WHEEL_RED)
	end
	for index = 0, 2 do
		Kit.part(wheel, "Spoke", Vector3.new(radius * 2, 0.24, 0.2), at * CFrame.Angles(0, 0, index / 3 * math.pi), WHEEL_RED)
	end
	wheel.PrimaryPart = hub
	wheel.Parent = model
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 150, 90)
	light.Range = 9
	light.Brightness = 0
	light.Shadows = false
	light.Parent = hub

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Turn it"
	prompt.ObjectText = "SHUT-OFF WHEEL"
	-- It never triggers: the server counts how long it is held.
	prompt.HoldDuration = 60
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = hub
	prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
		light.Brightness = if prompt.Enabled then 2 else 0
	end)
	model.Parent = parent
	return {
		at = at.Position,
		prompt = prompt,
		turn = function(share: number)
			wheel:PivotTo(at * CFrame.Angles(0, 0, -share * math.pi * 5))
		end,
	}
end

function WaterRoom.build(room: Model)
	local model = Instance.new("Model")
	model.Name = "WaterRoom"

	slab(model, "Floor", X0 - 0.5, X1 + 1, -1, 0.02, Z0 - 1, Z1 + 1, FLOOR)
	slab(model, "Ceiling", X0, X1 + 1, HEIGHT, HEIGHT + 1, Z0 - 1, Z1 + 1, CONCRETE)
	slab(model, "Wall", X1, X1 + 1, 0, HEIGHT, Z0 - 1, Z1 + 1, CONCRETE)
	slab(model, "Wall", X0, X1, 0, HEIGHT, Z0 - 1, Z0, CONCRETE)
	slab(model, "Wall", X0, X1, 0, HEIGHT, Z1, Z1 + 1, CONCRETE)

	-- The way in: a heavy steel frame, lit from the lintel.
	local door = WaterRoom.DOOR_Z
	for _, z in { door.Min + 0.2, door.Max - 0.2 } do
		Kit.metal(Kit.solid(Kit.box(model, "Jamb", 42, WaterRoom.DOOR_HEIGHT / 2, z, 1.8, WaterRoom.DOOR_HEIGHT, 0.6, Kit.TRIM)))
	end
	Kit.metal(Kit.box(model, "Lintel", 42, WaterRoom.DOOR_HEIGHT - 0.3, (door.Min + door.Max) / 2, 1.9, 0.6, door.Max - door.Min, Kit.TRIM))
	Kit.neon(Kit.box(model, "LintelLight", 41.02, WaterRoom.DOOR_HEIGHT - 0.3, (door.Min + door.Max) / 2, 0.08, 0.14, 5, Color3.fromRGB(40, 160, 165)))

	-- Beams, and two long lamps between them.
	for _, x in { 48, 56.5, 65 } do
		Kit.metal(Kit.box(model, "Beam", x, HEIGHT - 0.5, MIDDLE.Z, 0.9, 1, Z1 - Z0, Kit.DARK))
	end
	for _, x in { 52.2, 60 } do
		local lamp = Kit.neon(Kit.box(model, "Lamp", x, HEIGHT - 0.25, MIDDLE.Z, 0.7, 0.2, 14, LAMP))
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 130
		light.Range = 24
		light.Brightness = 0.75
		light.Color = LAMP
		light.Shadows = x > 55
		light.Parent = lamp
	end

	-- Two settling pools either side of the way to the console, lit from below.
	for _, z in { { -1.4, 1.2 }, { 14.6, 18 } } do
		for _, edge in { { 47, 57, z[1] - 0.5, z[1] }, { 47, 57, z[2], z[2] + 0.5 }, { 46.5, 47, z[1] - 0.5, z[2] + 0.5 }, { 57, 57.5, z[1] - 0.5, z[2] + 0.5 } } do
			slab(model, "PoolEdge", edge[1], edge[2], 0, 1.5, edge[3], edge[4], CONCRETE)
		end
		local pool = Kit.box(model, "Pool", 52, 0.6, (z[1] + z[2]) / 2, 10, 1.2, z[2] - z[1], WATER)
		pool.Transparency = 0.2
		pool.Reflectance = 0.15
		Kit.light(pool, 12, 0.8, Color3.fromRGB(70, 200, 205))
	end

	-- Mains along both side walls, which is what the wheels shut.
	for _, z in { Z0 + 0.7, Z1 - 0.7 } do
		Kit.metal(Kit.rod(model, "Main", Vector3.new(X0 + 0.5, 8.6, z), Vector3.new(X1, 8.6, z), 1.1, PIPE))
		Kit.metal(Kit.rod(model, "Drop", Vector3.new(60.2, 8.6, z), Vector3.new(60.2, 0, z), 1.1, PIPE))
		for _, x in { 47, 54, 65 } do
			Kit.metal(Kit.box(model, "Clamp", x, 8.6, z, 0.4, 1.5, 1.4, Kit.TRIM))
		end
	end

	-- The flood itself, unseen until it comes.
	local flood = Kit.box(model, "Flood", (X0 + X1) / 2 + 0.2, 0.05, MIDDLE.Z, X1 - X0 - 0.4, 0.1, Z1 - Z0, Color3.fromRGB(26, 62, 66))
	flood.Reflectance = 0.12
	flood.Transparency = 1
	local burstAt = Vector3.new(63, 10.3, 11)
	local burst = Kit.part(model, "Burst", Vector3.new(1, 1, 1), CFrame.lookAt(burstAt, Vector3.new(50, 1, 7)), PIPE)
	burst.Transparency = 1
	local jet = Instance.new("ParticleEmitter")
	jet.Texture = "rbxasset://textures/particles/smoke_main.dds"
	jet.EmissionDirection = Enum.NormalId.Front
	jet.Color = ColorSequence.new(Color3.fromRGB(206, 236, 240))
	jet.Size = NumberSequence.new(0.7, 3.4)
	jet.Transparency = NumberSequence.new(0.35, 1)
	jet.Speed = NumberRange.new(20, 30)
	jet.Lifetime = NumberRange.new(0.6, 0.9)
	jet.SpreadAngle = Vector2.new(13, 13)
	jet.Acceleration = Vector3.new(0, -36, 0)
	jet.Rate = 130
	jet.LightEmission = 0.25
	jet.Enabled = false
	jet.Parent = burst
	local mist = jet:Clone()
	mist.Size = NumberSequence.new(3, 8)
	mist.Transparency = NumberSequence.new(0.86, 1)
	mist.Speed = NumberRange.new(4, 9)
	mist.Lifetime = NumberRange.new(1.5, 2.5)
	mist.SpreadAngle = Vector2.new(70, 70)
	mist.Acceleration = Vector3.zero
	mist.Rate = 14
	mist.Parent = burst

	local wheels = {
		buildWheel(model, CFrame.lookAt(Vector3.new(60.2, 4.2, Z0 + 1.6), Vector3.new(60.2, 4.2, 10))),
		buildWheel(model, CFrame.lookAt(Vector3.new(60.2, 4.2, Z1 - 1.6), Vector3.new(60.2, 4.2, 10))),
	}

	local function setDepth(depth: number)
		local d = math.clamp(depth, 0.05, WaterRoom.FULL)
		flood.Transparency = 0.25
		flood.Size = Vector3.new(flood.Size.X, d, flood.Size.Z)
		flood.Position = Vector3.new(flood.Position.X, d / 2, flood.Position.Z)
	end
	made = {
		wheels = wheels,
		burstAt = burstAt,
		setBurst = function(isOn: boolean)
			jet.Enabled = isOn
			mist.Enabled = isOn
			flood:SetAttribute("Bursting", isOn)
		end,
		setDepth = setDepth,
		drain = function()
			TweenService:Create(flood, TweenInfo.new(3), {
				Size = Vector3.new(flood.Size.X, 0.05, flood.Size.Z),
				Position = Vector3.new(flood.Position.X, 0.02, flood.Position.Z),
				Transparency = 1,
			}):Play()
		end,
	}
	model.Parent = room
end

return WaterRoom
