--!strict
-- The water works: a room off the right wall with the pumps' console, a pool
-- under a floodgate, and the two wheels that shut a burst main. The tank, the
-- pump and what joins them come from SystemsDecor.luau, the flood from
-- Hazards.luau, and the models from assets/props2.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Base = require(ReplicatedStorage.Shared.Base)
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)

local X0, X1 = 42.5, 68
local Z0, Z1 = -3, 23
local HEIGHT = 18
local MIDDLE = Vector3.new((X0 + X1) / 2, 0, (Z0 + Z1) / 2)

-- All of it is built beside the hall, and then moved to where it belongs.
local SHIFT = if Config.BiggerBase then Base.WATER_SHIFT else Vector3.zero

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
WaterRoom.MACHINE = CFrame.new(61, 0, 9) * CFrame.Angles(0, math.rad(-90), 0) + SHIFT
-- A wall console looks along its -Z.
WaterRoom.CONSOLE = WaterRoom.MACHINE * CFrame.new(0, 0, -0.6) * CFrame.Angles(0, math.pi, 0)

-- Just inside the door, where a flood goes out.
WaterRoom.DOORWAY = Vector3.new(50, 3, 5) + SHIFT
WaterRoom.OUT = Vector3.new(-1, 0, 0) -- through the door, from in here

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
	local own = at - SHIFT
	return own.X > X0 and own.X < X1 and own.Z > Z0 and own.Z < Z1 and own.Y > -2 and own.Y < HEIGHT
end

function WaterRoom.works(): Works
	return assert(made, "WaterRoom.build has not run")
end

local function slab(parent: Instance, name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3): Part
	local p = Kit.solid(Kit.part(parent, name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color))
	p.Material = Enum.Material.Concrete
	p.MaterialVariant = "WetConcrete"
	return p
end

-- A shut-off wheel on a main. `at` is on the pipe's face and looks out (-Z).
local function buildWheel(parent: Instance, at: CFrame): Wheel
	local model = Instance.new("Model")
	model.Name = "FloodWheel"
	local middle = at * CFrame.new(0, 0, -1.5)
	local hub = Kit.part(model, "Hub", Vector3.new(0.5, 0.5, 0.5), middle, WHEEL_RED)
	local wheel = Instance.new("Model")
	wheel.Name = "Turns"
	wheel.Parent = model
	local prop = Props.place("ValveWheel", model, at)
	local rim = prop and prop:FindFirstChild("Wheel")
	if rim then
		hub.Transparency = 1
		rim.Parent = wheel
	else
		for index = 0, 2 do
			Kit.part(wheel, "Spoke", Vector3.new(3, 0.3, 0.25), middle * CFrame.Angles(0, 0, index / 3 * math.pi), WHEEL_RED)
		end
	end
	wheel.WorldPivot = middle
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
		at = middle.Position + SHIFT,
		prompt = prompt,
		turn = function(share: number)
			wheel:PivotTo(middle * CFrame.Angles(0, 0, share * math.pi * 5) + SHIFT)
		end,
	}
end

-- Pipe from one point to another, in lengths of the modelled pipe.
function WaterRoom.pipe(parent: Instance, from: Vector3, to: Vector3)
	local along = to - from
	local count = math.max(1, math.round(along.Magnitude / 8))
	local length = along.Magnitude / count
	-- A length lies along its own X.
	local up = if math.abs(along.Unit.Y) > 0.9 then Vector3.zAxis else Vector3.yAxis
	local turn = CFrame.lookAlong(Vector3.zero, along, up) * CFrame.Angles(0, math.rad(90), 0)
	for index = 1, count do
		local middle = from + along.Unit * length * (index - 0.5)
		local prop = Props.place("PipeStraight", parent, CFrame.new(middle) * turn)
		if not prop then
			Kit.metal(Kit.rod(parent, "Main", from, to, 1.6, PIPE))
			return
		end
		for _, mesh in prop:GetChildren() do
			if mesh:IsA("BasePart") then
				mesh.Size *= Vector3.new(length / 8, 1, 1)
			end
		end
	end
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

	-- Beams, and two long lamps hung between them.
	for _, x in { 48, 56.5, 65 } do
		Kit.metal(Kit.box(model, "Beam", x, HEIGHT - 0.6, MIDDLE.Z, 0.9, 1.2, Z1 - Z0, Kit.DARK))
	end
	for _, x in { 52.2, 60.6 } do
		local tray = Kit.metal(Kit.box(model, "LampTray", x, HEIGHT - 2.3, MIDDLE.Z, 1.4, 0.3, 16.4, Kit.DARK))
		for _, z in { MIDDLE.Z - 7, MIDDLE.Z + 7 } do
			Kit.metal(Kit.box(model, "LampRod", x, HEIGHT - 1.2, z, 0.12, 2.2, 0.12, Kit.METAL))
		end
		local lamp = Kit.neon(Kit.box(model, "Lamp", x, HEIGHT - 2.5, MIDDLE.Z, 0.7, 0.14, 16, LAMP))
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 130
		light.Range = 28
		light.Brightness = 0.85
		light.Color = LAMP
		light.Shadows = x > 55
		light.Parent = lamp
		lamp:SetAttribute("RoomLamp", true) -- goes out with the power (client/Lights.luau)
		-- Two lengths of the model. The light stays on the long lamp, now unseen.
		for index = 0, 1 do
			local at = CFrame.new(x, HEIGHT - 0.95, MIDDLE.Z - 4.1 + index * 8.2) * CFrame.Angles(0, math.pi / 2, 0)
			local prop = Props.stand("BayLamp", model, at, if index == 0 then { tray } else {}, LAMP)
			Props.stretch(prop, at, Vector3.new(8.2 / 9, 1, 1))
			lamp.Transparency = if prop then 1 else 0
			local glow = Props.layer(prop, "Glow")
			if glow then
				glow:SetAttribute("RoomLamp", true)
			end
		end
	end

	-- The pool under the floodgate, lit from below.
	local px0, px1, pz0, pz1 = 45.4, 54, 12.6, 19.4
	for _, edge in { { px0, px1 + 0.5, pz0 - 0.5, pz0 }, { px0, px1 + 0.5, pz1, pz1 + 0.5 }, { px1, px1 + 0.5, pz0, pz1 } } do
		slab(model, "PoolEdge", edge[1], edge[2], 0, 1.4, edge[3], edge[4], CONCRETE)
	end
	local pool = Kit.box(model, "Pool", (X0 + px1) / 2, 0.55, (pz0 + pz1) / 2, px1 - X0, 1.1, pz1 - pz0, WATER)
	pool.Transparency = 0.15
	pool.Reflectance = 0.15
	Kit.light(pool, 13, 0.9, Color3.fromRGB(70, 200, 205))
	Props.place("Sluice", model, CFrame.new(X0 + 0.95, 0, (pz0 + pz1) / 2) * CFrame.Angles(0, math.rad(-90), 0), Color3.fromRGB(60, 205, 200))
	Props.place("Railing", model, CFrame.new(50.2, 1.4, pz0 - 0.25))
	Props.place("Railing", model, CFrame.new(px1 + 0.25, 1.4, 16) * CFrame.Angles(0, math.rad(90), 0))
	for index = 0, 2 do
		Props.place("FloorGrate", model, CFrame.new(45.2 + index * 4, 0.02, 4.75))
	end

	-- A main along each side wall. The wheels are on them.
	local mains = {
		{ z = Z0 + 1.3, corner = 55, wheel = 50.5, face = 1 },
		{ z = Z1 - 1.3, corner = 60, wheel = 57, face = -1 },
	}
	local wheels: { Wheel } = {}
	for _, main in mains do
		WaterRoom.pipe(model, Vector3.new(X0, 4.2, main.z), Vector3.new(main.corner - 2, 4.2, main.z))
		Props.place("PipeElbow", model, CFrame.new(main.corner, 4.2, main.z))
		WaterRoom.pipe(model, Vector3.new(main.corner, 6.2, main.z), Vector3.new(main.corner, HEIGHT, main.z))
		local on = Vector3.new(main.wheel, 4.2, main.z + main.face * 0.8)
		table.insert(wheels, buildWheel(model, CFrame.lookAt(on, on + Vector3.new(0, 0, main.face))))
	end

	-- The flood itself, unseen until it comes.
	local flood = Kit.box(model, "Flood", (X0 + X1) / 2 + 0.2, 0.05, MIDDLE.Z, X1 - X0 - 0.4, 0.1, Z1 - Z0, Color3.fromRGB(26, 62, 66))
	flood.Reflectance = 0.12
	flood.Transparency = 1
	local burstAt = Vector3.new(63.2, 11, 14.5)
	local burst = Kit.part(model, "Burst", Vector3.new(1, 1, 1), CFrame.lookAt(burstAt, Vector3.new(50, 2, 7)), PIPE)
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

	local function setDepth(depth: number)
		local d = math.clamp(depth, 0.05, WaterRoom.FULL)
		flood.Transparency = 0.25
		flood.Size = Vector3.new(flood.Size.X, d, flood.Size.Z)
		flood.Position = Vector3.new(flood.Position.X, SHIFT.Y + d / 2, flood.Position.Z)
	end
	made = {
		wheels = wheels,
		burstAt = burstAt + SHIFT,
		setBurst = function(isOn: boolean)
			jet.Enabled = isOn
			mist.Enabled = isOn
			flood:SetAttribute("Bursting", isOn)
		end,
		setDepth = setDepth,
		drain = function()
			TweenService:Create(flood, TweenInfo.new(3), {
				Size = Vector3.new(flood.Size.X, 0.05, flood.Size.Z),
				Position = Vector3.new(flood.Position.X, SHIFT.Y + 0.02, flood.Position.Z),
				Transparency = 1,
			}):Play()
		end,
	}
	if SHIFT ~= Vector3.zero then
		model:PivotTo(model:GetPivot() + SHIFT)
	end
	model.Parent = room
end

return WaterRoom
