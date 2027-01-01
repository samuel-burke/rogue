--!strict
-- What a shot does to the world: the flash, the line of the bullet, the mark and
-- the dust where it lands, the empty case, the slide that runs back, and what a
-- drone looks like when it has been hit. All of it is this screen's own. Nothing
-- here decides anything (client/Sidearm.luau, server/Sidearm.luau).
--
-- Everything that comes often is used again: no shot makes a new part.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Foley = require(script.Parent.Foley)
local ItemKinds = require(ReplicatedStorage.Shared.ItemKinds)
local LegendaryGuns = require(ReplicatedStorage.Shared.LegendaryGuns)

local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FAR = 140 -- further off than this only the flash and the line are drawn
local TRACER_SPEED = 900
local MARKS, CASES, SPOTS = 48, 24, 14
local CASE_SECONDS = 6
local UP = Vector3.yAxis

local GunFx = {}

local folder: Folder
local function eyeFar(at: Vector3): number
	local camera = Workspace.CurrentCamera
	return if camera then (camera.CFrame.Position - at).Magnitude else math.huge
end

local function piece(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function emitter(parent: Instance, name: string, texture: string, set: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = texture
	e.Enabled = false
	e.Rotation = NumberRange.new(0, 360)
	for key, value in set do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

-- THE FLASH ---------------------------------------------------------------------

type Flash = { part: Part, fire: ParticleEmitter, smoke: ParticleEmitter, light: PointLight, untilAt: number }
local flashes: { Flash } = {}
local flashTurn = 0

local function makeFlash(): Flash
	local p = piece("MuzzleFlash", Vector3.one * 0.3, Color3.fromRGB(255, 236, 200), Enum.Material.Neon)
	p.Shape = Enum.PartType.Ball
	p.Transparency = 1
	local fire = emitter(p, "Fire", FIRE, {
		Lifetime = NumberRange.new(0.04, 0.07),
		Speed = NumberRange.new(10, 26),
		SpreadAngle = Vector2.new(10, 10),
		EmissionDirection = Enum.NormalId.Front,
		Size = NumberSequence.new(0.75, 0.15),
		LightEmission = 1,
		Color = ColorSequence.new(Color3.fromRGB(255, 226, 160), Color3.fromRGB(255, 140, 60)),
		Transparency = NumberSequence.new(0.1, 0.9),
	})
	local smoke = emitter(p, "Smoke", SMOKE, {
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(2, 5),
		Drag = 4,
		SpreadAngle = Vector2.new(16, 16),
		EmissionDirection = Enum.NormalId.Front,
		Acceleration = Vector3.new(0, 1.5, 0),
		Size = NumberSequence.new(0.2, 1.1),
		Color = ColorSequence.new(Color3.fromRGB(150, 146, 140)),
		Transparency = NumberSequence.new(0.8, 1),
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 130)
	light.Range = 16
	light.Brightness = 0
	light.Shadows = false
	light.Parent = p
	p.Parent = folder
	return { part = p, fire = fire, smoke = smoke, light = light, untilAt = 0 }
end

function GunFx.flash(at: Vector3, way: Vector3, kind: string, share: number?)
	local much = share or 1 -- a silencer keeps most of it in
	flashTurn = flashTurn % #flashes + 1
	local f = flashes[flashTurn]
	local isBig = kind == "Shotgun"
	local isRifle = kind == "Rifle"
	f.part.CFrame = CFrame.lookAt(at, at + way) * CFrame.Angles(0, 0, math.random() * math.pi)
	f.part.Size = Vector3.one * ((if isBig then 0.42 elseif isRifle then 0.3 else 0.2) + math.random() * 0.14) * much
	f.part.Transparency = 0.15
	f.light.Brightness = (if isBig then 6 elseif isRifle then 4.5 else 3.5) * much
	f.light.Range = if isBig then 24 else 16
	f.untilAt = os.clock() + 0.04
	f.fire:Emit(math.ceil((if isBig then 9 elseif isRifle then 5 else 4) * much))
	if eyeFar(at) < 60 then
		f.smoke:Emit(if isBig then 5 else 2)
	end
end

-- THE LINE ------------------------------------------------------------------------

type Tracer = { part: Part, from: Vector3, way: Vector3, far: number, ran: number }
local tracers: { Tracer } = {}
local spare: { Part } = {}
function GunFx.trace(from: Vector3, to: Vector3, isThin: boolean?)
	local far = (to - from).Magnitude
	if far < 4 or #tracers > 32 then
		return
	end
	local p = table.remove(spare)
	if not p then
		p = piece("Tracer", Vector3.new(0.06, 0.06, 7), Color3.fromRGB(255, 214, 140), Enum.Material.Neon)
		p.Parent = folder
	end
	local mine = p :: Part
	mine.Size = if isThin then Vector3.new(0.035, 0.035, 3.5) else Vector3.new(0.06, 0.06, 7)
	mine.Transparency = if isThin then 0.45 else 0.2
	table.insert(tracers, { part = mine, from = from, way = (to - from).Unit, far = far, ran = 0 })
end

-- WHERE IT LANDS --------------------------------------------------------------------

type Spot = { at: Attachment, sparks: ParticleEmitter, dust: ParticleEmitter }
local spots: { Spot } = {}
local spotTurn = 0
local marks: { Part } = {}
local markTurn = 0
local DUST: { [string]: Color3 } = {
	Ground = Color3.fromRGB(96, 84, 68),
	Grass = Color3.fromRGB(88, 82, 62),
	Concrete = Color3.fromRGB(150, 148, 144),
	Metal = Color3.fromRGB(92, 94, 98),
}
local HARD: { [Enum.Material]: boolean } = {
	[Enum.Material.Metal] = true, [Enum.Material.DiamondPlate] = true, [Enum.Material.CorrodedMetal] = true, [Enum.Material.Foil] = true,
}
local SOFT: { [Enum.Material]: boolean } = {
	[Enum.Material.Grass] = true, [Enum.Material.Ground] = true, [Enum.Material.Sand] = true, [Enum.Material.Mud] = true, [Enum.Material.LeafyGrass] = true,
}

local function makeSpot(): Spot
	local at = Instance.new("Attachment")
	at.Name = "BulletSpot"
	at.Parent = Workspace.Terrain
	return {
		at = at,
		sparks = emitter(at, "Sparks", SPARK, {
			Lifetime = NumberRange.new(0.12, 0.4),
			Speed = NumberRange.new(9, 28),
			SpreadAngle = Vector2.new(55, 55),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = Vector3.new(0, -55, 0),
			Size = NumberSequence.new(0.28, 0),
			LightEmission = 1,
			Color = ColorSequence.new(Color3.fromRGB(255, 224, 160), Color3.fromRGB(255, 120, 50)),
		}),
		dust = emitter(at, "Dust", SMOKE, {
			Lifetime = NumberRange.new(0.4, 1),
			Speed = NumberRange.new(3, 9),
			Drag = 5,
			SpreadAngle = Vector2.new(28, 28),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = Vector3.new(0, -2, 0),
			Size = NumberSequence.new(0.25, 1.7),
			Transparency = NumberSequence.new(0.35, 1),
		}),
	}
end

local function spotAt(at: Vector3, normal: Vector3): Spot
	spotTurn = spotTurn % #spots + 1
	local spot = spots[spotTurn]
	-- Its top along the normal.
	local side = if math.abs(normal.Y) > 0.95 then Vector3.xAxis else UP
	local right = side:Cross(normal).Unit
	spot.at.WorldCFrame = CFrame.fromMatrix(at, right, normal, right:Cross(normal).Unit)
	return spot
end

-- A bullet in a wall, a crate or the ground.
function GunFx.land(at: Vector3, normal: Vector3, part: BasePart?, material: Enum.Material, isSmall: boolean?)
	if eyeFar(at) > FAR then
		return
	end
	local spot = spotAt(at, normal)
	local isHard, isSoft = HARD[material] == true, SOFT[material] == true
	if not isSoft then
		spot.sparks.Size = NumberSequence.new(0.28, 0)
		spot.sparks:Emit(if isHard then (if isSmall then 5 else 11) else 3)
	end
	if not isHard then
		spot.dust.Color = ColorSequence.new(DUST[if isSoft then "Ground" else "Concrete"])
		spot.dust:Emit(if isSmall then 2 else 5)
	end
	if not isSoft and part and part.Anchored then
		markTurn = markTurn % MARKS + 1
		local mark = marks[markTurn]
		if not mark then
			mark = piece("BulletMark", Vector3.new(0.03, 0.2, 0.2), Color3.fromRGB(18, 17, 16), Enum.Material.Slate)
			mark.Shape = Enum.PartType.Cylinder
			mark.Parent = folder
			marks[markTurn] = mark
		end
		local wide = (if isSmall then 0.13 else 0.2) * (0.85 + math.random() * 0.4)
		mark.Size = Vector3.new(0.03, wide, wide)
		mark.CFrame = CFrame.lookAt(at, at + normal, if math.abs(normal.Y) > 0.95 then Vector3.xAxis else UP) * CFrame.Angles(0, math.rad(90), 0)
	end
	if not isSmall then
		Foley.at(if isHard then "BulletMetal" else "BulletStone", at)
	end
end

-- A bullet in a drone: sparks back at whoever fired, and more from the eye.
function GunFx.strike(at: Vector3, from: Vector3, isWeak: boolean, much: number)
	local way = from - at
	local spot = spotAt(at, if way.Magnitude > 0.1 then way.Unit else UP)
	spot.sparks.Size = NumberSequence.new(if isWeak then 0.65 else 0.42, 0)
	spot.sparks:Emit(math.round((if isWeak then 24 else 11) + 6 * math.min(much, 4)))
	spot.dust.Color = ColorSequence.new(DUST.Metal)
	spot.dust:Emit(if isWeak then 4 else 2)
end

-- THE EMPTY CASES --------------------------------------------------------------------

type Case = { part: Part, untilAt: number }
local cases: { Case } = {}
local caseTurn = 0
function GunFx.case(from: CFrame, speed: Vector3, kind: string)
	if eyeFar(from.Position) > 45 then
		return
	end
	caseTurn = caseTurn % CASES + 1
	local case = cases[caseTurn]
	if not case then
		local p = piece("Case", Vector3.new(0.2, 0.09, 0.09), Color3.fromRGB(196, 156, 74), Enum.Material.Metal)
		p.Shape = Enum.PartType.Cylinder
		p.CustomPhysicalProperties = PhysicalProperties.new(4, 0.5, 0.45)
		p.Parent = folder
		case = { part = p, untilAt = 0 }
		cases[caseTurn] = case
	end
	local isShell = kind == "Shotgun"
	local p = case.part
	p.Size = if isShell then Vector3.new(0.3, 0.13, 0.13) elseif kind == "Rifle" then Vector3.new(0.26, 0.08, 0.08) else Vector3.new(0.18, 0.08, 0.08)
	p.Color = if isShell then Color3.fromRGB(150, 44, 30) else Color3.fromRGB(196, 156, 74)
	p.Material = if isShell then Enum.Material.SmoothPlastic else Enum.Material.Metal
	p.Transparency = 0
	p.CFrame = from * CFrame.Angles(0, math.rad(90), 0)
	p.Anchored = false
	p.CanCollide = true
	p.CollisionGroup = "Default"
	p.AssemblyLinearVelocity = speed
		+ from.RightVector * (7 + math.random() * 4)
		+ from.UpVector * (6 + math.random() * 3)
		- from.LookVector * (1 + math.random() * 2)
	p.AssemblyAngularVelocity = Vector3.new(math.random(-30, 30), math.random(-30, 30), math.random(-30, 30))
	case.untilAt = os.clock() + CASE_SECONDS
	task.delay(0.5, function()
		if case.untilAt > os.clock() then
			Foley.at(if isShell then "ShellDrop" else "CaseDrop", p.Position)
		end
	end)
end

-- THE SLIDE, THE PUMP -------------------------------------------------------------------

type Runner = { joint: Weld, base: CFrame, name: string }
type Works = { runners: { Runner }, grip: BasePart, run: number, last: number }
local works: { [Model]: Works } = setmetatable({}, { __mode = "k" }) :: any

local function isRunner(name: string, list: { string }): boolean
	for _, start in list do
		if string.sub(name, 1, #start) == start then
			return true
		end
	end
	return false
end

-- Runs the slide of a gun that somebody holds. `amount` is 0 to 1. `pose`: where the pieces
-- are, for one with a model of its own (shared/LegendaryGuns.luau).
function GunFx.slide(model: Model, kind: string, amount: number, pose: LegendaryGuns.Pose?)
	local mine = works[model]
	if not mine then
		local info = ItemKinds.Kinds[kind]
		local gun = info and info.gun
		local grip = model.PrimaryPart or model:FindFirstChild("Body")
		if not gun or not grip or not grip:IsA("BasePart") then
			return
		end
		mine = { runners = {}, grip = grip, run = gun.run, last = 0 }
		for _, part in model:GetDescendants() do
			local joint = if part:IsA("BasePart") and (if pose then pose.at[part.Name] ~= nil else isRunner(part.Name, gun.slides)) then part:FindFirstChildOfClass("Weld") else nil
			if joint then
				table.insert(mine.runners, { joint = joint, base = joint.C0, name = part.Name })
			end
		end
		works[model] = mine
	end
	local now = if pose then pose.stamp else amount
	if math.abs(now - mine.last) < 0.004 then
		return
	end
	mine.last = now
	for _, runner in mine.runners do
		-- Backwards along the barrel. The joint hangs from the hand, or from the grip.
		local holder = runner.joint.Part0
		local way = if pose then pose.at[runner.name] or Vector3.zero else Vector3.zAxis * mine.run * amount
		local moved = if holder == mine.grip or not holder
			then ItemKinds.Kinds[kind].pieces[1].at:VectorToObjectSpace(way)
			else ItemKinds.hold(holder.Size):VectorToWorldSpace(way)
		runner.joint.C0 = runner.base + moved
	end
end

-- A DRONE THAT HAS BEEN HIT ----------------------------------------------------------------

-- Half gone it smokes, and it comes down with a bang and in pieces.
local function watch(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local body = model:WaitForChild("Body", 5)
	if not body or not body:IsA("BasePart") then
		return
	end
	local smoke: ParticleEmitter? = nil
	local isDown = false
	model:GetAttributeChangedSignal("Health"):Connect(function()
		local health = (model:GetAttribute("Health") or 1) :: number
		if not smoke and health <= 0.55 and not isDown then
			local made = emitter(body, "Hurt", SMOKE, {
				Rate = 14,
				Lifetime = NumberRange.new(0.5, 1.1),
				Speed = NumberRange.new(1, 3),
				Size = NumberSequence.new(0.35, 1.6),
				Transparency = NumberSequence.new(0.45, 1),
				Color = ColorSequence.new(Color3.fromRGB(40, 39, 41)),
			})
			made.Enabled = true
			smoke = made
		elseif smoke and not isDown then
			smoke.Enabled = health <= 0.55 -- it mends itself
		end
	end)
	model:GetAttributeChangedSignal("Hits"):Connect(function()
		if model:GetAttribute("Hits") ~= 2 or isDown then
			return
		end
		isDown = true
		local at = body.Position
		if eyeFar(at) > FAR + 60 then
			return
		end
		local spot = spotAt(at, UP)
		spot.sparks.Size = NumberSequence.new(0.8, 0)
		spot.sparks:Emit(34)
		spot.dust.Color = ColorSequence.new(DUST.Metal)
		spot.dust:Emit(8)
		if not GuiService.ReducedMotionEnabled then
			GunFx.flash(at, UP, "Shotgun")
		end
		-- And when it reaches the ground.
		task.spawn(function()
			local wasFalling = false
			for _ = 1, 40 do
				task.wait(0.1)
				if body.Parent == nil or not body:IsDescendantOf(Workspace) then
					return
				end
				local down = body.AssemblyLinearVelocity.Y
				if down < -8 then
					wasFalling = true
				elseif wasFalling and down > -3 then
					Foley.at("DroneCrash", body.Position)
					local ground = spotAt(body.Position, UP)
					ground.dust.Color = ColorSequence.new(DUST.Ground)
					ground.dust:Emit(9)
					ground.sparks.Size = NumberSequence.new(0.4, 0)
					ground.sparks:Emit(12)
					return
				end
			end
		end)
	end)
end

-- EACH FRAME ---------------------------------------------------------------------------------

function GunFx.step(dt: number)
	local clock = os.clock()
	for _, f in flashes do
		if f.part.Transparency < 1 and clock > f.untilAt then
			f.part.Transparency = 1
			f.light.Brightness = 0
		end
	end
	for i = #tracers, 1, -1 do
		local t = tracers[i]
		t.ran += TRACER_SPEED * dt
		if t.ran >= t.far then
			t.part.Transparency = 1
			table.insert(spare, t.part)
			table.remove(tracers, i)
		else
			local at = t.from + t.way * t.ran
			t.part.CFrame = CFrame.lookAt(at, at + t.way)
		end
	end
	for _, case in cases do
		if case.untilAt > 0 and clock > case.untilAt then
			case.untilAt = 0
			case.part.Anchored = true
			case.part.CanCollide = false
			case.part.Transparency = 1
		end
	end
end

local started = false
function GunFx.start(tag: string)
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "GunFx"
	folder.Parent = Workspace
	for _ = 1, 4 do
		table.insert(flashes, makeFlash())
	end
	for _ = 1, SPOTS do
		table.insert(spots, makeSpot())
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(watch)
	for _, model in CollectionService:GetTagged(tag) do
		task.spawn(watch, model)
	end
end

-- What a shot never stops at.
function GunFx.unseen(): Instance
	return folder
end

return GunFx
