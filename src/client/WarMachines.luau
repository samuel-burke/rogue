--!strict
-- What EON's war machines look and sound like from here (shared/WarRules.luau says how they
-- fight, server/War.luau moves one unseen block for each). Everything on them that can move
-- does: legs, tracks, rams, turrets, barrels, and what a gun does to the rest of it when it
-- goes off. Nothing here changes the round.
--
-- Off switch: WarMachines.ENABLED = false, and there is nothing to see of them.

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local FireLook = require(ReplicatedStorage.Shared.FireLook)
local Rules = require(ReplicatedStorage.Shared.WarRules)
local WarFrames = require(ReplicatedStorage.Shared.WarFrames)
local Cinema = require(script.Parent.Cinema)
local Figures = require(script.Parent.Scenes.Figures)
local Foley = require(script.Parent.Foley)
local WalkerFx = require(script.Parent.WalkerFx)

local WarMachines = { ENABLED = true }

local SEEN = 420
local FLAT = Vector3.new(1, 0, 1)
local NONE = CFrame.identity
local DARK = Color3.fromRGB(26, 8, 7)
local RED, BRIGHT, WHITE = Color3.fromRGB(255, 40, 25), Color3.fromRGB(255, 120, 90), Color3.fromRGB(225, 240, 255)
local TRACER = Color3.fromRGB(255, 178, 92)
local STEPS: { [string]: number } = { Breacher = 4.6, Longshot = 5.6, Tracker = 5, Scorcher = 4.2, Volley = 3.4, Crusher = 5, Sapper = 7, Blackout = 4.4, Dropgun = 5, Overseer = 6.2 } -- studs from one to the next
local MUZZLES: { [string]: { any } } = { -- bone, and where from there
	Longshot = { { "Cannon", Vector3.new(0, 0, -7.7) } },
	Tracker = { { "RightBarrels", Vector3.new(0, 0, -3.4) }, { "LeftBarrels", Vector3.new(0, 0, -3.4) } },
	Scorcher = { { "RightLowerArm", Vector3.new(0, -5.6, -0.13) } },
	Volley = { { "Pods", Vector3.new(0, 0.07, -2.8) } },
	Dropgun = { { "RightGun", Vector3.new(0, 0, -4.35) }, { "LeftGun", Vector3.new(0, 0, -4.35) } },
	Overseer = { { "Cannon", Vector3.new(0, -5.85, -0.2) } },
}
-- The joint that brings a gun on to what it aims at, once the pose is made (shared/Aim.luau),
-- and which way its barrel points. The Tracker has two.
local AIMS: { [string]: { any } } = {
	Longshot = { { "Cannon", 1, -Vector3.zAxis } },
	Tracker = { { "RightBarrels", 1, -Vector3.zAxis }, { "LeftBarrels", 2, -Vector3.zAxis } },
	Scorcher = { { "RightLowerArm", 1, -Vector3.yAxis } },
	Dropgun = { { "RightGun", 1, -Vector3.zAxis }, { "LeftGun", 2, -Vector3.zAxis } },
	Overseer = { { "Cannon", 1, -Vector3.yAxis } },
}
local AIMS_IN = { Longshot = { Warn = true, Lock = true, Act = true }, Tracker = { Warn = true, Act = true }, Scorcher = { Warn = true, Act = true }, Dropgun = { Act = true }, Overseer = { Warn = true, Act = true } }
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local TRACKED = { Tracker = true, Crusher = true, Sapper = true } -- it rolls
local LINK = 0.363 -- studs from one link of a track to the next

type Machine = {
	model: Model,
	body: BasePart,
	middle: Vector3, -- from the ground to where the block is
	kind: string,
	tall: number,
	figure: Figures.Figure,
	lit: { BasePart },
	colors: { [BasePart]: Color3 },
	light: PointLight,
	smoke: ParticleEmitter,
	beam: Beam,
	near: Attachment,
	far: Attachment,
	shown: { [string]: CFrame },
	seed: number,
	mode: string,
	since: number,
	phase: string,
	phaseAt: number,
	shotAt: number,
	struckAt: number,
	steamed: boolean,
	hold: number, -- how much of its aim is in its gun
	last: Vector3,
	lastLook: Vector3,
	walked: number,
	pace: number,
	swing: number, -- how fast it turns
	spun: number,
	spin: number, -- of its barrels
	roundAt: number,
	rounds: number,
	aim: Vector3?,
	health: number,
	knock: number,
	lift: number,
	pops: number,
	isParked: boolean,
	hasLanded: boolean,
	stompAt: number,
	callAt: number,
	links: { RBXScriptConnection },
	flame: Attachment?, -- what a Scorcher burns with
	flamePoints: { ParticleEmitter },
	flameLight: PointLight?,
}

local machines: { [Model]: Machine } = {}
local folder: Folder
local sight = RaycastParams.new()
sight.FilterType = Enum.RaycastFilterType.Exclude
sight.RespectCanCollide = true

local function turn(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(x, y or 0, z or 0)
end

local function smooth(t: number): number
	local s = math.clamp(t, 0, 1)
	return s * s * (3 - 2 * s)
end

-- How near the camera is, 1 right at it.
local function nearness(at: Vector3, far: number): number
	return 1 - math.clamp((at - (Workspace.CurrentCamera :: Camera).CFrame.Position).Magnitude / far, 0, 1)
end

local function shake(at: Vector3, far: number, much: number)
	local near = nearness(at, far)
	if near > 0 then
		Cinema.shake(much * near)
	end
end

-- What the shot from there meets.
local function endOf(from: Vector3, to: Vector3, range: number): Vector3
	local way = to - from
	if way.Magnitude < 0.1 then
		return to
	end
	sight.FilterDescendantsInstances = { folder }
	local hit = Workspace:Raycast(from, way.Unit * range, sight)
	return if hit then hit.Position else from + way.Unit * range
end

local function streak(from: Vector3, to: Vector3, color: Color3, wide: number, seconds: number): Beam
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.WorldPosition, b.WorldPosition = from, to
	a.Parent, b.Parent = Workspace.Terrain, Workspace.Terrain
	local line = Instance.new("Beam")
	line.Attachment0, line.Attachment1 = a, b
	line.FaceCamera = true
	line.LightEmission, line.LightInfluence = 1, 0
	line.Segments = 1
	line.Color = ColorSequence.new(color)
	line.Transparency = NumberSequence.new(0.1)
	line.Width0, line.Width1 = wide, wide * 0.6
	line.Parent = a
	Debris:AddItem(a, seconds)
	Debris:AddItem(b, seconds)
	return line
end

-- White, out of a valve.
local function steam(at: Vector3, count: number)
	local spot = Instance.new("Attachment")
	spot.WorldPosition = at
	spot.Parent = Workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Enabled = false
	e.Lifetime = NumberRange.new(0.5, 1.2)
	e.Speed = NumberRange.new(5, 12)
	e.SpreadAngle = Vector2.new(50, 50)
	e.Drag = 3
	e.Rotation = NumberRange.new(0, 360)
	e.Size = NumberSequence.new(0.7, 3)
	e.Transparency = NumberSequence.new(0.55, 1)
	e.Color = ColorSequence.new(Color3.fromRGB(196, 200, 204))
	e.Parent = spot
	e:Emit(count)
	Debris:AddItem(spot, 2)
end

-- A ball of fire that is gone in a second.
local function burst(at: Vector3, count: number, size: number)
	local spot = Instance.new("Attachment")
	spot.WorldPosition = at
	spot.Parent = Workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Lifetime = NumberRange.new(0.25, 0.65)
	e.Speed = NumberRange.new(size * 1.5, size * 4)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 4
	e.Rotation = NumberRange.new(0, 360)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.5), NumberSequenceKeypoint.new(0.4, size), NumberSequenceKeypoint.new(1, size * 0.3) })
	e.Transparency = NumberSequence.new(0.15, 1)
	FireLook.dress(e, "Rolling", 1.2)
	e.Parent = spot
	e:Emit(count)
	-- What is left of it hangs there a while.
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = SMOKE
	smoke.Enabled = false
	smoke.Lifetime = NumberRange.new(0.9, 1.9)
	smoke.Speed = NumberRange.new(size * 0.8, size * 2)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Drag = 3
	smoke.Acceleration = Vector3.new(0, 5, 0)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.Size = NumberSequence.new(size * 0.7, size * 1.9)
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.45), NumberSequenceKeypoint.new(1, 1) })
	smoke.Color = ColorSequence.new(Color3.fromRGB(40, 38, 37))
	smoke.ZOffset = -1
	smoke.Parent = spot
	smoke:Emit(math.ceil(count * 0.5))
	local light = Instance.new("PointLight")
	light.Color = TRACER
	light.Brightness = 4
	light.Range = size * 6
	light.Parent = spot
	Debris:AddItem(light, 0.12)
	Debris:AddItem(spot, 2)
end

-- ROCKETS. The server says where each comes down and when; the way there is drawn here.
type Rocket = { part: BasePart, from: Vector3, over: Vector3, to: Vector3, at: number }
local rockets: { Rocket } = {}
local OVER, HIGH = 0.62, 95 -- the way there bends towards a point so much of the way along, so high up

-- The one that looks out of its tubes (assets/warmachines, rocket), a bit bigger so that it is
-- seen on its way.
local ROCKET = 1.35
local function makeRocket(at: CFrame): BasePart
	local models = ReplicatedStorage:FindFirstChild("WarModels")
	local source = models and models:FindFirstChild("Rocket")
	local hull = source and source:FindFirstChild("Hull_Body")
	local core = Instance.new("Part") -- what flies; the meshes hang on it
	core.Name = "Rocket"
	core.Size = Vector3.new(0.5, 0.5, 2.6) * ROCKET
	core.Transparency = if hull then 1 else 0
	core.Anchored, core.CanCollide, core.CanQuery, core.CanTouch, core.CastShadow = true, false, false, false, false
	core.CFrame = at
	if source and hull then
		for _, item in source:GetChildren() do
			if item:IsA("MeshPart") then
				local mesh = item:Clone()
				mesh.Size *= ROCKET
				mesh.Anchored, mesh.CanCollide, mesh.CanQuery, mesh.CanTouch, mesh.Massless = false, false, false, false, true
				mesh.CastShadow = mesh.Name == "Hull_Body"
				mesh.CFrame = at * CFrame.new(item.Position * ROCKET) * item.CFrame.Rotation
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1 = core, mesh
				weld.Parent = mesh
				mesh.Parent = core
			end
		end
	end
	local tail = Instance.new("Attachment")
	tail.Position = Vector3.new(0, 0, 1.25 * ROCKET)
	tail.Parent = core
	local fire = Instance.new("ParticleEmitter")
	fire.Name = "Motor"
	fire.EmissionDirection = Enum.NormalId.Back
	fire.LockedToPart = true -- it flies too fast to leave its flame behind
	fire.Rate = 70
	fire.Lifetime = NumberRange.new(0.1, 0.17)
	fire.Speed = NumberRange.new(16, 26)
	fire.SpreadAngle = Vector2.new(5, 5)
	fire.Size = NumberSequence.new(1.2, 0.35)
	fire.Transparency = NumberSequence.new(0, 0.8)
	FireLook.dress(fire, "Rolling", 1.2)
	fire.Parent = tail
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Texture = SMOKE
	smoke.Rate = 85
	smoke.Lifetime = NumberRange.new(0.8, 1.5)
	smoke.Speed = NumberRange.new(0.5, 2)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-30, 30)
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 4.6, 0.8) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.08, 0.3), NumberSequenceKeypoint.new(1, 1) })
	-- Lit from the motor where it is new.
	smoke.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 196, 140)), ColorSequenceKeypoint.new(0.12, Color3.fromRGB(176, 172, 168)), ColorSequenceKeypoint.new(1, Color3.fromRGB(112, 110, 110)) })
	smoke.ZOffset = -0.5
	smoke.Parent = tail
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 160, 80)
	glow.Range, glow.Brightness = 12, 2
	glow.Parent = tail
	return core
end

local function launch(from: Vector3, way: Vector3, to: Vector3)
	local part = makeRocket(CFrame.lookAt(from, from + way))
	part.Parent = folder
	-- Up the way the pods point, over the top, and down steeply.
	local over = Vector3.new(from.X + (to.X - from.X) * OVER, from.Y + HIGH * (0.94 + math.random() * 0.12), from.Z + (to.Z - from.Z) * OVER)
	if way.Y > 0.3 and way.Y < 0.99 then
		-- As the tube points, so it leaves.
		over = from + way.Unit * (over.Y - from.Y) / way.Unit.Y
	end
	table.insert(rockets, { part = part, from = from, over = over, to = to, at = os.clock() })
end

local function flyRockets(clock: number)
	for index = #rockets, 1, -1 do
		local rocket = rockets[index]
		local t = (clock - rocket.at) / Rules.FLIGHT
		if t >= 1 then
			table.remove(rockets, index)
			for _, item in rocket.part:GetDescendants() do
				if item:IsA("ParticleEmitter") or item:IsA("Light") then
					item.Enabled = false
				elseif item:IsA("MeshPart") then
					item.Transparency = 1
				end
			end
			rocket.part.Transparency = 1
			Debris:AddItem(rocket.part, 1.5)
			local at = rocket.to
			Foley.at("WarBurst", at)
			burst(at + Vector3.new(0, 1, 0), 12, 4.5)
			WalkerFx.dust(at, 8, 3)
			if nearness(at, 150) > 0 then
				WalkerFx.sparks(at + Vector3.new(0, 0.5, 0), 12)
			end
			shake(at, 55, 0.5)
			continue
		end
		-- Slow off the rail, then faster and faster.
		local s = t * (0.55 + 0.45 * t)
		local u = 1 - s
		local at = rocket.from * u * u + rocket.over * 2 * u * s + rocket.to * s * s
		local way = (rocket.over - rocket.from) * u + (rocket.to - rocket.over) * s
		rocket.part.CFrame = CFrame.lookAt(at, at + way, if math.abs(way.Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis)
	end
end

-- What a Scorcher leaves on the ground.
local function light(part: Instance)
	if not part:IsA("BasePart") or part:FindFirstChild("Fire") then
		return
	end
	local fire = Instance.new("ParticleEmitter")
	fire.Name = "Fire"
	fire.Rate = 22
	fire.Lifetime = NumberRange.new(0.5, 1)
	fire.Speed = NumberRange.new(3, 7)
	fire.SpreadAngle = Vector2.new(12, 12)
	fire.EmissionDirection = Enum.NormalId.Top
	fire.Rotation = NumberRange.new(0, 360)
	fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(0.3, 2.4), NumberSequenceKeypoint.new(1, 0.3) })
	fire.Transparency = NumberSequence.new(0.2, 1)
	FireLook.dress(fire, "Flames", 1.9)
	fire.Parent = part
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Texture = SMOKE
	smoke.Rate = 5
	smoke.Lifetime = NumberRange.new(1.6, 2.6)
	smoke.Speed = NumberRange.new(5, 8)
	smoke.SpreadAngle = Vector2.new(10, 10)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.Size = NumberSequence.new(1.6, 5.5)
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.6), NumberSequenceKeypoint.new(1, 1) })
	smoke.Color = ColorSequence.new(Color3.fromRGB(34, 32, 31))
	smoke.ZOffset = -0.5
	smoke.Parent = part
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 140, 60)
	glow.Range, glow.Brightness = 13, 1.4
	glow.Parent = part
	-- It dies down before it is out.
	task.delay(Rules.POOL_SECONDS - 1.5, function()
		if part.Parent then
			fire.Rate = 8
			smoke.Rate = 2
			glow.Brightness = 0.6
		end
	end)
end

-- MINES. The server says where each lies; the way there from the Sapper's arm is drawn here.
type Mine = { model: Model, parts: { [BasePart]: CFrame }, lamps: { BasePart }, colors: { [BasePart]: Color3 }, from: Vector3, to: Vector3, at: number, hasLanded: boolean, blinkAt: number, isLit: boolean }
local mines: { [Instance]: Mine } = {}

local function addMine(model: Instance)
	if not model:IsA("Model") or mines[model] then
		return
	end
	local body = model:WaitForChild("Body", 5)
	local models = ReplicatedStorage:FindFirstChild("WarModels")
	local source = models and models:FindFirstChild("Mine")
	local from = model:GetAttribute("From")
	if not body or not body:IsA("BasePart") or not source or typeof(from) ~= "Vector3" or not model:IsDescendantOf(Workspace) then
		return
	end
	local mine: Mine = { model = model, parts = {}, lamps = {}, colors = {}, from = from, to = body.Position - Vector3.new(0, body.Size.Y / 2, 0), at = os.clock(), hasLanded = false, blinkAt = 0, isLit = false }
	for _, item in source:GetChildren() do
		if item:IsA("BasePart") then
			local p = item:Clone()
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
			mine.parts[p] = item.CFrame
			if not string.find(item.Name, "_Body") then
				table.insert(mine.lamps, p)
				mine.colors[p] = p.Color
			end
			p.Parent = folder
		end
	end
	mines[model] = mine
	model:GetAttributeChangedSignal("Burst"):Connect(function()
		for p in mine.parts do
			p.Transparency = 1
		end
		local at = mine.to + Vector3.new(0, 1.2, 0)
		Foley.at("WarBurst", at)
		burst(at, 14, 5.5)
		WalkerFx.dust(mine.to, 12, 3.4)
		WalkerFx.sparks(at, 22)
		shake(at, 80, 0.8)
	end)
	model:GetAttributeChangedSignal("Hot"):Connect(function()
		Foley.at("WarLock", mine.to)
	end)
end

local function removeMine(model: Instance)
	local mine = mines[model]
	mines[model] = nil
	for p in if mine then mine.parts else {} do
		p:Destroy()
	end
end

local function stepMines(clock: number)
	for model, mine in mines do
		if model:GetAttribute("Burst") then
			continue
		end
		local t = (clock - mine.at) / Rules.MINE_FLIGHT
		if t < 1 then
			local at = mine.from:Lerp(mine.to, t) + Vector3.new(0, 9 * 4 * t * (1 - t), 0)
			local cframe = CFrame.new(at) * turn(t * 9, t * 4, 0)
			for p, place in mine.parts do
				p.CFrame = cframe * place
			end
			continue
		elseif not mine.hasLanded then
			mine.hasLanded = true
			for p, place in mine.parts do
				p.CFrame = CFrame.new(mine.to) * place
			end
			Foley.at("WarClank", mine.to)
			WalkerFx.dust(mine.to, 5, 1.4)
		end
		if clock >= mine.blinkAt then
			mine.isLit = not mine.isLit
			local isHot = model:GetAttribute("Hot") == true
			mine.blinkAt = clock + (if isHot then 0.05 elseif mine.isLit then 0.12 else 0.8)
			for _, lamp in mine.lamps do
				lamp.Color = if mine.isLit then mine.colors[lamp] else DARK
			end
		end
	end
end

local function makeFlame(machine: Machine)
	local spot = Instance.new("Attachment")
	spot.Parent = Workspace.Terrain
	local function jet(rate: number, seconds: number, size: number, wide: number): ParticleEmitter
		local e = Instance.new("ParticleEmitter")
		e.Enabled = false
		e.EmissionDirection = Enum.NormalId.Front
		e.LockedToPart = true -- one straight jet, also while it swings
		e.Rate = rate
		e.Lifetime = NumberRange.new(seconds * 0.8, seconds)
		e.Speed = NumberRange.new(Rules.FLAME / seconds * 0.85, Rules.FLAME / seconds * 1.1)
		e.SpreadAngle = Vector2.new(wide, wide)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-220, 220)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(0.5, size * 0.6), NumberSequenceKeypoint.new(1, size) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.6, 0.12), NumberSequenceKeypoint.new(1, 1) })
		FireLook.dress(e, "Rolling", 1.15)
		e.Parent = spot
		table.insert(machine.flamePoints, e)
		return e
	end
	jet(130, 0.6, 6.5, 6)
	jet(90, 0.45, 2.6, 2)
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 140, 50)
	glow.Range = 26
	glow.Brightness = 3
	glow.Enabled = false
	glow.Parent = spot
	machine.flame, machine.flameLight = spot, glow
end

-- What a Blackout sends out: a wave through the air, and current in everything it passes.
local function pulse(at: Vector3)
	Foley.at("WarRail", at)
	Foley.at("HeliCharge", at)
	WalkerFx.flash(at, WHITE)
	shake(at, 130, 0.9)
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Material = Enum.Material.ForceField
	ball.Color = Color3.fromRGB(150, 205, 255)
	ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch, ball.CastShadow = true, false, false, false, false
	ball.Size = Vector3.one * 4
	ball.CFrame = CFrame.new(at)
	ball.Parent = folder
	TweenService:Create(ball, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * Rules.PULSE_WIDE * 2, Transparency = 1 }):Play()
	Debris:AddItem(ball, 0.9)
	for _ = 1, 9 do
		local way = Vector3.new(math.random() - 0.5, math.random() * 0.4, math.random() - 0.5).Unit
		WalkerFx.arc(at + way * 3, at + way * math.random(8, 16), Color3.fromRGB(150, 210, 255))
	end
	local near = nearness(at, Rules.PULSE_WIDE * 1.6)
	if near > 0 then
		-- The eyes need a moment.
		local grey = Instance.new("ColorCorrectionEffect")
		grey.Saturation, grey.Contrast, grey.Brightness = -0.9, 0.5, -0.12
		grey.Parent = Workspace.CurrentCamera
		TweenService:Create(grey, TweenInfo.new(1.6 + near, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Saturation = 0, Contrast = 0, Brightness = 0 }):Play()
		Debris:AddItem(grey, 2.8)
		Cinema.blur(14 * near, 0.8)
	end
end

local function muzzle(machine: Machine, index: number): Vector3
	local of = MUZZLES[machine.kind][index]
	return (Figures.spot(machine.figure, of[1]) * CFrame.new(of[2] * machine.tall)).Position
end

local function add(model: Instance)
	if not model:IsA("Model") or machines[model] then
		return
	end
	local body = model:WaitForChild("Body", 10)
	local kind = model:GetAttribute("War")
	if not body or not body:IsA("BasePart") or type(kind) ~= "string" or not model:IsDescendantOf(Workspace) or machines[model] then
		return
	end
	local tall = (Rules.TALL :: any)[kind]
	local middle = Vector3.new(0, (Rules.MID :: any)[kind], 0)
	local figure = Figures.war({ folder = folder }, kind, tall)
	local lit, colors = {}, {}
	local biggest = figure.parts[1]
	for _, part in figure.parts do
		if part.Name ~= "Body" then
			table.insert(lit, part)
			colors[part] = part.Color
		elseif part.Size.Magnitude > biggest.Size.Magnitude then
			biggest = part
		end
	end
	local light = Instance.new("PointLight")
	light.Color = RED
	light.Range = 9
	light.Brightness = 0.5
	light.Shadows = false
	light.Parent = lit[1] or biggest
	local smoke = WalkerFx.smoke(biggest)
	smoke.Rate = 12
	local near, far = Instance.new("Attachment"), Instance.new("Attachment")
	near.Parent, far.Parent = Workspace.Terrain, Workspace.Terrain
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = near, far
	beam.FaceCamera = true
	beam.LightEmission, beam.LightInfluence = 1, 0
	beam.Segments = 1
	beam.Enabled = false
	beam.Parent = near
	local machine: Machine = {
		model = model,
		body = body,
		middle = middle,
		kind = kind,
		tall = tall,
		figure = figure,
		lit = lit,
		colors = colors,
		light = light,
		smoke = smoke,
		beam = beam,
		near = near,
		far = far,
		shown = {},
		seed = math.random() * 10,
		mode = (model:GetAttribute("Mode") or "Walk") :: string,
		since = os.clock(),
		phase = (model:GetAttribute("Phase") or "Move") :: string,
		phaseAt = os.clock(),
		shotAt = -10,
		struckAt = -10,
		steamed = true,
		hold = 0,
		last = body.Position,
		lastLook = body.CFrame.LookVector,
		walked = 0,
		pace = 0,
		swing = 0,
		spun = 0,
		spin = 0,
		roundAt = 0,
		rounds = 0,
		aim = nil,
		health = (model:GetAttribute("Health") or 1) :: number,
		knock = 0,
		lift = 0,
		pops = 0,
		isParked = false,
		hasLanded = model:GetAttribute("Mode") == "Down",
		stompAt = -10,
		callAt = -10,
		links = {},
		flame = nil,
		flamePoints = {},
		flameLight = nil,
	}
	machines[model] = machine
	if kind == "Scorcher" then
		makeFlame(machine)
	end
	local function on(name: string, fn: () -> ())
		table.insert(machine.links, model:GetAttributeChangedSignal(name):Connect(fn))
	end
	Foley.at("WarWind", body.Position)
	on("Mode", function()
		machine.mode = (model:GetAttribute("Mode") or "Stand") :: string
		if machine.mode == "Down" or machine.mode == "Limp" then
			machine.since = os.clock()
			Foley.at(if machine.mode == "Down" then "WarDown" else "ArmLimp", body.Position)
			WalkerFx.sparks(body.Position + Vector3.new(0, 2, 0), 40)
			if machine.mode == "Down" then
				WalkerFx.flash(body.Position + Vector3.new(0, 2, 0), TRACER)
				shake(body.Position, 110, 0.5)
				if machine.kind == "Scorcher" or machine.kind == "Sapper" then
					-- What it had on its back.
					Foley.at("WarBurst", body.Position)
					Foley.at("Blast", body.Position)
					for up = 0, 6, 3 do
						burst(body.Position + Vector3.new(math.random(-20, 20) / 10, up, math.random(-20, 20) / 10), 22, 8)
					end
					shake(body.Position, 140, 0.9)
				end
			end
		end
	end)
	on("Phase", function()
		machine.phase = (model:GetAttribute("Phase") or "Move") :: string
		machine.phaseAt = os.clock()
		machine.steamed = false
		if machine.mode == "Down" then
			return
		end
		local at = body.Position
		if machine.kind == "Breacher" then
			if machine.phase == "Warn" then
				Foley.at("WarWind", at)
				Foley.at("WarServo", at)
			elseif machine.phase == "Act" then
				Foley.at("WarSteam", at)
			end
		elseif machine.kind == "Longshot" then
			if machine.phase == "Warn" then
				Foley.at("WarFind", at)
			elseif machine.phase == "Lock" then
				Foley.at("WarLock", at)
				Foley.at("HeliCharge", at)
			end
		elseif machine.kind == "Scorcher" then
			if machine.phase == "Warn" then
				Foley.at("WarValve", at)
			elseif machine.phase == "Rest" then
				Foley.at("WarSteam", at)
			end
		elseif machine.kind == "Volley" then
			if machine.phase == "Warn" then
				Foley.at("WarWind", at)
				Foley.at("WarLock", at)
			elseif machine.phase == "Rest" then
				Foley.at("WarServo", at)
			end
		elseif machine.kind == "Sapper" then
			if machine.phase == "Warn" then
				Foley.at("WarServo", at)
			end
		elseif machine.kind == "Blackout" then
			if machine.phase == "Warn" then
				Foley.at("WarWind", at)
				Foley.at("WarSpin", at)
			elseif machine.phase == "Rest" then
				Foley.at("WarSteam", at)
			end
		elseif machine.kind == "Dropgun" then
			if machine.phase == "Warn" then
				Foley.at("WarSteam", at)
				Foley.at("WarSpin", at)
			elseif machine.phase == "Move" then
				-- Shut again.
				Foley.at("WarPlate", at)
				Foley.at("WarServo", at)
			end
		elseif machine.kind == "Overseer" then
			if machine.phase == "Warn" then
				Foley.at("WarWind", at)
				Foley.at("WarLock", at)
			elseif machine.phase == "Rest" then
				Foley.at("WarSteam", at)
				Foley.at("WarServo", at)
			end
		elseif machine.kind == "Crusher" then
			if machine.phase == "Warn" then
				Foley.at("WarWind", at)
				Foley.at("WarSteam", at)
			elseif machine.phase == "Rest" then
				Foley.at("WarServo", at)
			end
		elseif machine.phase == "Warn" then
			Foley.at("WarSpin", at)
		elseif machine.phase == "Rest" then
			Foley.at("WarSteam", at)
		end
	end)
	on("Health", function()
		local health = (model:GetAttribute("Health") or 1) :: number
		if health < machine.health then
			machine.knock = math.min(1, machine.knock + 0.35)
		end
		machine.health = health
	end)
	on("Plated", function()
		-- Off its shield, and gone.
		Foley.at("WarPlate", body.Position)
		if not machine.isParked and nearness(body.Position, 160) > 0 then
			local shield = Figures.spot(figure, if kind == "Crusher" then "Blade" elseif kind == "Dropgun" then "Column" else "Shield") * CFrame.new(math.random(-14, 14) / 10, math.random(-20, 20) / 10, -2)
			WalkerFx.sparks(shield.Position, 5)
		end
	end)
	on("Armored", function()
		-- It rings, and that is all.
		Foley.at("WarPlate", body.Position, 0.45)
	end)
	on("SoftHits", function()
		local place = model:GetAttribute("Soft")
		if machine.isParked or typeof(place) ~= "Vector3" or nearness(body.Position, 200) <= 0 then
			return
		end
		-- Something gives: sparks, and a bit of current.
		local at = CFrame.new(body.Position - middle) * body.CFrame.Rotation * place
		WalkerFx.sparks(at, 12)
		WalkerFx.arc(at, at + Vector3.new(math.random(-15, 15), math.random(-8, 15), math.random(-15, 15)) / 10, Color3.fromRGB(150, 210, 255))
		if math.random() < 0.3 then
			steam(at, 3)
		end
	end)
	on("Struck", function()
		machine.struckAt = os.clock()
		Foley.at("WarRam", body.Position)
		shake(body.Position, 90, 0.6)
		if kind == "Dropgun" and os.clock() - machine.since < Rules.FALL + 0.6 then
			local under = body.Position - middle
			Foley.at("SiegeStep", under)
			Foley.at("WarBurst", under)
			for way = 0, 7 do
				WalkerFx.dust(under + Vector3.new(math.cos(way * 0.785), 0, math.sin(way * 0.785)) * 5, 8, 4.5)
			end
			WalkerFx.sparks(under + Vector3.new(0, 0.5, 0), 50)
			shake(under, 130, 1.1)
			return
		end
		if kind == "Overseer" then
			local under = body.Position - middle + body.CFrame.LookVector * 3
			Foley.at("SiegeStep", under)
			for way = 0, 7 do
				WalkerFx.dust(under + Vector3.new(math.cos(way * 0.785), 0, math.sin(way * 0.785)) * 5, 8, 4)
			end
			shake(under, 120, 1.1)
			return
		end
		if kind == "Crusher" then
			local under = body.Position - middle + body.CFrame.LookVector * Rules.HAMMER
			Foley.at("SiegeStep", under)
			WalkerFx.sparks(under + Vector3.new(0, 0.5, 0), 50)
			for way = 0, 5 do
				WalkerFx.dust(under + Vector3.new(math.cos(way * 1.05), 0, math.sin(way * 1.05)) * 4, 7, 4)
			end
			shake(under, 110, 1)
			return
		end
		local at = body.Position + body.CFrame.LookVector * 5
		WalkerFx.sparks(at, 34)
		WalkerFx.dust(body.Position - middle + body.CFrame.LookVector * 5, 16, 2.6)
	end)
	on("Stomps", function()
		machine.stompAt = os.clock()
		Foley.at("WarServo", body.Position)
		Foley.at("WarWind", body.Position)
	end)
	on("Calls", function()
		-- Its arm goes up, and something answers.
		machine.callAt = os.clock()
		Foley.at("WarFind", body.Position)
		Foley.at("HeliCharge", body.Position)
		shake(body.Position, 150, 0.4)
	end)
	on("Cut", function()
		-- Nobody tells it anything now.
		Foley.at("ArmLimp", body.Position)
		WalkerFx.arc(body.Position, body.Position + Vector3.new(math.random(-20, 20), 25, math.random(-20, 20)) / 10, Color3.fromRGB(150, 210, 255))
		WalkerFx.sparks(body.Position + Vector3.new(0, 2, 0), 16)
	end)
	on("Rocket", function()
		local to = model:GetAttribute("Rocket")
		if typeof(to) ~= "Vector3" then
			return
		end
		machine.shotAt = os.clock()
		machine.rounds += 1
		local pods = Figures.spot(figure, "Pods")
		local from = if machine.isParked
			then body.Position + Vector3.new(0, 3, 0)
			else (pods * CFrame.new(math.random(-3, 3) * tall, math.random(-1, 1) * 0.8 * tall, -2.8 * tall)).Position
		launch(from, if machine.isParked then Vector3.yAxis else pods.LookVector, to)
		Foley.at("WarRocket", from)
		if not machine.isParked then
			WalkerFx.flash(from, TRACER)
			WalkerFx.dust((pods * CFrame.new(0, 0, 2.4 * tall)).Position, 2, 2.4)
			shake(from, 60, 0.12)
		end
	end)
	on("Land", function()
		-- Out of the sky: what is heard of it first.
		machine.since = os.clock()
		Foley.at("WarRocket", body.Position)
		Foley.at("WarFind", body.Position)
	end)
	on("Shots", function()
		machine.shotAt = os.clock()
		if machine.kind == "Sapper" then
			Foley.at("WarServo", body.Position)
			Foley.at("WarValve", body.Position)
			return
		elseif machine.kind == "Blackout" then
			pulse(body.Position)
			return
		elseif machine.kind == "Overseer" then
			local to = model:GetAttribute("Shell")
			if typeof(to) ~= "Vector3" then
				return
			end
			machine.rounds += 1
			local from = if machine.isParked then body.Position else muzzle(machine, 1)
			Foley.at("HeliShot", from)
			Foley.at("WarRam", from)
			streak(from, to, TRACER, 0.7, 0.09)
			burst(from, 3, 1.8)
			WalkerFx.flash(from, TRACER)
			shake(from, 90, 0.35)
			-- Where it comes down.
			Foley.at("WarBurst", to)
			burst(to + Vector3.new(0, 0.8, 0), 14, 4.2)
			WalkerFx.dust(to, 14, 3)
			WalkerFx.sparks(to + Vector3.new(0, 0.5, 0), 22)
			shake(to, 60, 0.7)
			return
		end
		Foley.at("WarRail", body.Position)
		if machine.isParked or not MUZZLES[machine.kind] then
			return
		end
		local from = muzzle(machine, 1)
		local to = endOf(from, machine.aim or from + body.CFrame.LookVector * 50, Rules.KINDS.Longshot.RANGE)
		local inner = streak(from, to, WHITE, 0.9, 0.4)
		local outer = streak(from, to, RED, 1.9, 0.4)
		outer.Transparency = NumberSequence.new(0.6)
		task.spawn(function()
			for step = 1, 8 do
				task.wait(0.045)
				inner.Width0, inner.Width1 = 0.9 * (1 - step / 8), 0.6 * (1 - step / 8)
				outer.Width0, outer.Width1 = 1.9 * (1 - step / 8), 1.2 * (1 - step / 8)
			end
		end)
		WalkerFx.flash(from, WHITE)
		WalkerFx.sparks(to, 40)
		WalkerFx.dust(to, 14, 2.4)
		WalkerFx.dust(body.Position - middle, 16, 2.4) -- it blows the ground clean under it
		shake(from, 120, 0.7)
		shake(to, 60, 0.6)
	end)
end

local function remove(model: Instance)
	local machine = machines[model :: Model]
	if not machine then
		return
	end
	machines[model :: Model] = nil
	for _, link in machine.links do
		link:Disconnect()
	end
	if machine.flame then
		machine.flame:Destroy()
	end
	machine.near:Destroy()
	machine.far:Destroy()
	local first = machine.figure.parts[1]
	if first and first.Parent then
		first.Parent:Destroy()
	end
end

-- HOW EACH OF THEM MOVES ------------------------------------------------------------------------

type Joints = { [string]: CFrame }

local function breacher(machine: Machine, clock: number, joints: Joints)
	local stance = WarFrames.Breacher.STANCE
	local t = clock - machine.phaseAt
	local phase = machine.phase
	local back = 0 -- 1: shield aside, ram drawn back
	if phase == "Warn" then
		back = smooth(t / 0.7)
	elseif phase == "Act" then
		back = 1
	elseif phase == "Rest" then
		back = 1 - smooth((t - 1.1) / 0.7)
	end
	if machine.pace > 1.5 then
		local walk = Figures.walk(machine.walked, if phase == "Act" then 1.25 else 0.9, 0)
		for name, joint in walk.joints do
			if string.find(name, "Leg") or string.find(name, "Foot") then
				joints[name] = joint
			end
		end
	end
	local sway = math.sin(machine.walked * math.pi) * math.min(1, machine.pace / 6)
	local lean = if phase == "Act" then -0.32 elseif phase == "Warn" then 0.14 * back else 0
	joints.LowerTorso = (stance.LowerTorso or NONE) * turn(0, 0.05 * sway, 0.03 * sway)
	joints.UpperTorso = turn(lean, -0.5 * back - 0.05 * sway, 0) * stance.UpperTorso
	joints.Head = turn(0, 0.45 * back + math.sin(clock * 0.7 + machine.seed) * 0.12, 0) * stance.Head
	joints.LeftUpperArm = turn(0, 1.15 * back, 0) * stance.LeftUpperArm
	joints.RightUpperArm = stance.RightUpperArm * turn(-0.5 * back, 0, 0)
	-- The ram itself is all but fired, and creeps back in.
	local hit = clock - machine.struckAt
	local out = if hit < 0.07 then hit / 0.07 elseif hit < 0.9 then 1 - smooth((hit - 0.25) / 0.65) else 0
	machine.shown.Ram = CFrame.new(0, (1.05 * back * (1 - out) - 1.7 * out) * machine.tall, 0)
	if phase == "Rest" and t > 0.5 and not machine.steamed then
		machine.steamed = true
		steam(Figures.spot(machine.figure, "RightLowerArm").Position, 14)
		Foley.at("WarSteam", machine.body.Position)
	end
end

local function longshot(machine: Machine, clock: number, joints: Joints)
	local rad = math.rad
	if machine.pace > 1.2 then
		for index, side in { "Right", "Left" } do
			local at = machine.walked * math.pi + (index - 1) * math.pi
			local lift = math.max(0, math.cos(at))
			local thigh, shin, hock = 33 + 22 * math.sin(at), -78 - 24 * lift, 62 + 15 * lift
			joints[side .. "Thigh"] = turn(rad(thigh), 0, rad(if index == 1 then 3 else -3))
			joints[side .. "Shin"] = turn(rad(shin))
			joints[side .. "Hock"] = turn(rad(hock))
			joints[side .. "Foot"] = turn(rad(-(thigh + shin + hock) + 18 * lift))
		end
	end
	-- What the shot does to it: the barrel runs back, the whole house rocks, the knees give.
	local shot = clock - machine.shotAt
	local kick = if shot < 0.05 then shot / 0.05 else math.exp(-(shot - 0.05) * 3.2)
	kick = if shot > 3 or shot < 0 then 0 else kick
	local sway = math.sin(machine.walked * math.pi) * math.min(1, machine.pace / 6)
	joints.Hips = turn(0, 0.05 * sway, 0.05 * sway)
	local yaw, pitch = 0, 0
	if machine.aim then
		local way = machine.figure.base:PointToObjectSpace(machine.aim) - Vector3.new(0, 8.5, 0) * machine.tall
		yaw = math.clamp(math.atan2(-way.X, -way.Z), -0.6, 0.6)
		pitch = math.clamp(math.atan2(way.Y, (way * FLAT).Magnitude), -0.6, 0.6)
	end
	joints.House = turn(0, yaw - 0.05 * sway, 0) * turn(0.16 * kick)
	joints.Cannon = turn(pitch)
	machine.shown.CannonKick = CFrame.new(0, 0, 2.3 * machine.tall * kick)
	machine.lift = -0.55 * kick * machine.tall
	if shot > 1.1 and shot < 2 and not machine.steamed then
		machine.steamed = true
		steam((Figures.spot(machine.figure, "Cannon") * CFrame.new(0, 0.6, -1)).Position, 16)
		Foley.at("WarSteam", machine.body.Position)
	end
end

local function tracker(machine: Machine, clock: number, joints: Joints, dt: number)
	local phase = machine.phase
	-- The links run by.
	local run = CFrame.new(0, 0, ((machine.spun % LINK) - LINK / 2) * machine.tall)
	machine.shown.RightTread, machine.shown.LeftTread = run, run
	local goal = if phase == "Warn" then 26 elseif phase == "Act" then 30 else 0
	machine.spin += (goal - machine.spin) * math.min(1, dt * (if goal > 0 then 3 else 1.1))
	machine.rounds += machine.spin * dt -- so many radians so far
	local yaw, pitch = 0, 0
	if machine.aim then
		local way = machine.figure.base:PointToObjectSpace(machine.aim) - Vector3.new(0, 4.4, 0)
		yaw = math.atan2(-way.X, -way.Z)
		pitch = math.clamp(math.atan2(way.Y, (way * FLAT).Magnitude), -0.4, 0.7)
	end
	local isFiring = phase == "Act"
	local buzz = if isFiring then math.sin(clock * 90) * 0.012 else 0
	joints.Turret = turn(buzz, yaw, 0)
	joints.Mast = turn(0, math.sin(clock * 0.9 + machine.seed) * (if isFiring then 0.05 else 0.7), buzz * 2)
	-- It dips when it brakes and when it sets off.
	joints.Hull = turn(math.sin(clock * 3 + machine.seed) * 0.008 * math.min(1, machine.pace / 4) + (if isFiring then 0.02 else 0), 0, 0)
	machine.shown.RightBarrels = turn(pitch) * turn(0, 0, machine.rounds) * CFrame.new(0, 0, if isFiring then math.random() * 0.12 else 0)
	machine.shown.LeftBarrels = turn(pitch) * turn(0, 0, -machine.rounds) * CFrame.new(0, 0, if isFiring then math.random() * 0.12 else 0)
	if isFiring and clock >= machine.roundAt and machine.aim then
		machine.roundAt = math.max(machine.roundAt + 0.055, clock - 0.05)
		local index = if math.random() < 0.5 then 1 else 2
		local from = muzzle(machine, index)
		local spread = Vector3.new(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10)) / 14
		local to = endOf(from, machine.aim + spread, Rules.KINDS.Tracker.RANGE)
		streak(from, to, TRACER, 0.14, 0.05)
		Foley.at("WarGun", from)
		if math.random() < 0.5 then
			WalkerFx.flash(from, TRACER)
			WalkerFx.sparks(to, 3)
		end
		if math.random() < 0.3 then
			WalkerFx.dust(to, 2, 1)
		end
		shake(from, 45, 0.05)
	end
end

local function scorcher(machine: Machine, clock: number, joints: Joints)
	local stance = WarFrames.Scorcher.STANCE
	local t = clock - machine.phaseAt
	local phase = machine.phase
	local up = if phase == "Warn" then smooth(t / 0.6) elseif phase == "Act" then 1 elseif phase == "Rest" then 1 - smooth((t - 0.5) / 0.8) else 0
	if machine.pace > 1.2 then
		local walk = Figures.walk(machine.walked, 0.95, 0)
		for name, joint in walk.joints do
			if string.find(name, "Leg") or string.find(name, "Foot") then
				joints[name] = joint
			end
		end
	end
	-- From the elbow to where it aims. The fire comes straight out of the barrel, so the barrel
	-- has to point there.
	local yaw, pitch = 0, -0.1
	if machine.aim then
		local way = machine.figure.base:PointToObjectSpace(machine.aim) - Vector3.new(2.4, 6, 0) * machine.tall
		yaw = math.clamp(math.atan2(-way.X, -way.Z), -0.75, 0.75)
		pitch = math.clamp(math.atan2(way.Y, (way * FLAT).Magnitude), -0.5, 0.35)
	end
	local isFiring = phase == "Act"
	local buzz = if isFiring then math.sin(clock * 70) * 0.006 else 0
	local sway = math.sin(machine.walked * math.pi) * math.min(1, machine.pace / 6)
	joints.LowerTorso = stance.LowerTorso * turn(0, 0.05 * sway, 0.04 * sway)
	-- It leans into it, and the arm comes up level.
	joints.UpperTorso = turn(-0.12 * up + buzz, yaw * up - 0.05 * sway, 0) * stance.UpperTorso:Lerp(NONE, up)
	joints.Head = turn(0, yaw * 0.3 + math.sin(clock * 0.8 + machine.seed) * 0.2 * (1 - up), 0) * stance.Head
	joints.RightUpperArm = stance.RightUpperArm * turn(0.12 * up)
	joints.RightLowerArm = stance.RightLowerArm:Lerp(turn(1.41 + pitch), up) * turn(buzz)
	-- The other hand comes across under it.
	joints.LeftUpperArm = turn(0.35 * up, 0, 0.12 * up) * stance.LeftUpperArm
	joints.LeftLowerArm = stance.LeftLowerArm * turn(0.3 * up)
	local spot = machine.flame
	if not spot then
		return
	end
	local from = muzzle(machine, 1)
	if phase == "Warn" and clock >= machine.roundAt then
		-- It clicks alight.
		machine.roundAt = clock + 0.22
		WalkerFx.sparks(from, 4)
		WalkerFx.flash(from, TRACER)
	elseif isFiring and clock >= machine.roundAt then
		machine.roundAt = clock + 0.3
		Foley.at("WarFlame", from)
		shake(from, 40, 0.12)
	end
	if phase == "Rest" and t > 0.8 and not machine.steamed then
		machine.steamed = true
		steam(from, 10)
	end
end

local function volley(machine: Machine, clock: number, joints: Joints)
	local rad = math.rad
	local isWalking = machine.pace > 1 or machine.swing > 0.3
	-- Two feet at a time, across from each other.
	for index, name in { "RightFront", "LeftBack", "LeftFront", "RightBack" } do
		if isWalking then
			local at = machine.walked * math.pi + (if index > 2 then math.pi else 0)
			local lift = math.max(0, math.cos(at))
			local front = if index % 2 == 1 then 1 else -1
			local thigh = 26 * front + 13 * math.sin(at)
			local shin = -46 * front - 22 * lift * front
			joints[name .. "Thigh"] = turn(rad(thigh + 10 * lift * front))
			joints[name .. "Shin"] = turn(rad(shin))
			joints[name .. "Foot"] = turn(rad(-(thigh + 10 * lift * front + shin)))
		end
	end
	local phase = machine.phase
	local t = clock - machine.phaseAt
	local up = if phase == "Warn" then smooth(t / 1.3) elseif phase == "Act" then 1 elseif phase == "Rest" then 1 - smooth((t - 1) / 1.4) else 0
	local kick = math.exp(-math.max(0, clock - machine.shotAt) * 14)
	-- The nearer they are to come down, the steeper they go up.
	local yaw, steep = 0, 1.07
	if machine.aim then
		local way = machine.figure.base:PointToObjectSpace(machine.aim)
		yaw = math.clamp(math.atan2(-way.X, -way.Z), -1.2, 1.2)
		steep = math.clamp(math.atan2(HIGH, (way * FLAT).Magnitude * OVER), 0.65, 1.25)
	end
	local look = math.sin(clock * 0.5 + machine.seed) * 0.5 * (1 - up)
	joints.Ring = turn(0, yaw * up + look, 0)
	machine.shown.Pods = turn(0.12 + (steep - 0.12) * up - 0.05 * kick)
	joints.Hull = turn(-0.03 * kick, 0, 0.02 * math.sin(machine.walked * math.pi))
	-- It sits down before it fires.
	machine.lift = (-0.22 * up - 0.1 * kick) * machine.tall
	if phase == "Rest" and t > 0.4 and not machine.steamed then
		machine.steamed = true
		steam((Figures.spot(machine.figure, "Pods") * CFrame.new(0, 0, 2.4)).Position, 20)
		Foley.at("WarSteam", machine.body.Position)
	end
end

local function crusher(machine: Machine, clock: number, joints: Joints)
	local run = CFrame.new(0, 0, ((machine.spun % LINK) - LINK / 2) * machine.tall)
	machine.shown.RightTread, machine.shown.LeftTread = run, run
	local rad = math.rad
	local t = clock - machine.phaseAt
	local phase = machine.phase
	-- Boom, arm, hammer, in degrees from upright: carried, up, and in the ground.
	local boom, arm, head = -6, -76, -58
	if phase == "Warn" then
		local up = smooth(t / 0.95)
		boom, arm, head = -6 + 30 * up, -76 + 58 * up, -58 + 24 * up
	elseif phase == "Act" then
		boom, arm, head = -54, -62, -58
	elseif phase == "Rest" then
		local back = smooth((t - 1.2) / 1.4)
		boom, arm, head = -54 + 48 * back, -62 - 14 * back, -58
	end
	-- Down in a fifth of a second; the server's hit is at the start of that.
	local fall = if phase == "Act" then math.clamp(t / 0.1, 0, 1) ^ 2 else 1
	local function drive(name: string, now: number, from: number)
		machine.shown[name] = turn(rad(from + (now - from) * fall))
	end
	drive("Boom", boom, 24)
	drive("Arm", arm, -18)
	drive("Hammer", head, -34)
	local hit = clock - machine.struckAt
	local jolt = if hit > 0 and hit < 2 then math.exp(-hit * 6) * math.sin(hit * 34) else 0
	local roll = math.min(1, machine.pace / 4)
	joints.Hull = turn(0.035 * jolt + math.sin(clock * 3.1 + machine.seed) * 0.01 * roll, 0, math.sin(clock * 2.3) * 0.006 * roll)
	joints.Cab = turn(0, math.sin(clock * 0.6 + machine.seed) * 0.22, 0)
	joints.Blade = turn(rad(3 + (if phase == "Warn" then 6 else 0)) + 0.02 * math.sin(clock * 11) * roll)
	if phase == "Rest" and t > 0.9 and not machine.steamed then
		machine.steamed = true
		steam((Figures.spot(machine.figure, "Arm")).Position, 20)
		Foley.at("WarSteam", machine.body.Position)
	end
end

local function sapper(machine: Machine, clock: number, joints: Joints)
	local rad = math.rad
	local roll = turn(machine.spun / (0.95 * machine.tall))
	for index = 1, 3 do
		machine.shown["RightWheel" .. index], machine.shown["LeftWheel" .. index] = roll, roll
	end
	local t = clock - machine.phaseAt
	local phase = machine.phase
	local yaw = 0
	if machine.aim then
		local way = machine.figure.base:PointToObjectSpace(machine.aim)
		yaw = math.atan2(-way.X, -way.Z)
	end
	-- Turn, boom, arm and grip, in degrees: carried, drawn back, and thrown.
	local side, boom, arm, grip = rad(-26), -22, -92, -66
	if phase == "Warn" then
		local up = smooth(t / 0.8)
		side = rad(-26) + (yaw - rad(-26)) * up
		boom, arm, grip = -22 + 48 * up, -92 + 60 * up, -66 + 40 * up
	elseif phase == "Act" or (phase == "Rest" and t < 0.25) then
		local go = if phase == "Act" then math.clamp(t / 0.16, 0, 1) else 1
		side = yaw
		boom, arm, grip = 26 - 74 * go, -32 - 8 * go, -26 - 20 * go
	elseif phase == "Rest" then
		local back = smooth((t - 0.25) / 0.6)
		side = yaw + (rad(-26) - yaw) * back
		boom, arm, grip = -48 + 26 * back, -40 - 52 * back, -46 - 20 * back
	end
	machine.shown.Turn = turn(0, side)
	machine.shown.Boom, machine.shown.Arm, machine.shown.Grip = turn(rad(boom)), turn(rad(arm)), turn(rad(grip))
	joints.Mast = turn(0, math.sin(clock * 1.3 + machine.seed) * 0.9)
	-- Over the ground on springs, and it leans out of a bend.
	local rough = math.min(1, machine.pace / 10)
	joints.Hull = turn(math.sin(clock * 9 + machine.seed) * 0.014 * rough, 0, math.sin(clock * 6.1) * 0.012 * rough + math.min(0.07, machine.swing * 0.04))
	machine.lift = 0.05 * math.sin(clock * 12) * rough
end

local function blackout(machine: Machine, clock: number, joints: Joints)
	local stance = WarFrames.Blackout.STANCE
	local t = clock - machine.phaseAt
	local phase = machine.phase
	local up = if phase == "Warn" then smooth(t / 1.4) elseif phase == "Act" then 1 elseif phase == "Rest" then 1 - smooth((t - 0.6) / 1.2) else 0
	if machine.pace > 1.2 then
		local walk = Figures.walk(machine.walked, 0.85, 0)
		for name, joint in walk.joints do
			if string.find(name, "Leg") or string.find(name, "Foot") then
				joints[name] = joint
			end
		end
	end
	local sway = math.sin(machine.walked * math.pi) * math.min(1, machine.pace / 6)
	local shot = clock - machine.shotAt
	local kick = if shot >= 0 and shot < 2 then math.exp(-shot * 5) else 0
	local hum = if phase == "Warn" then math.sin(clock * 60) * 0.008 * up else 0
	-- It draws itself in, and then opens: chest out, arms wide.
	joints.LowerTorso = stance.LowerTorso * turn(0, 0.05 * sway, 0.04 * sway)
	joints.UpperTorso = turn(-0.16 * up * (1 - kick) + 0.26 * kick + hum, -0.05 * sway, hum) * stance.UpperTorso
	joints.Head = turn(-0.1 * up, math.sin(clock * 0.6 + machine.seed) * 0.35 * (1 - up), 0) * stance.Head
	joints.RightUpperArm = stance.RightUpperArm * turn(0.5 * up, 0, 0.25 * up)
	joints.LeftUpperArm = stance.LeftUpperArm * turn(0.25 * up, 0, -0.45 * up)
	joints.LeftLowerArm = stance.LeftLowerArm * turn(0.7 * up)
	if phase == "Warn" and clock >= machine.roundAt then
		-- Faster and faster, all over its front.
		machine.roundAt = clock + 0.3 - 0.22 * up
		local chest = Figures.spot(machine.figure, "UpperTorso")
		local function spot(): Vector3
			return (chest * CFrame.new(Vector3.new(math.random(-18, 18) / 10, 2.2 + math.random(-15, 15) / 10, -1.7) * machine.tall)).Position
		end
		WalkerFx.arc(spot(), spot(), Color3.fromRGB(150, 210, 255))
	end
	if phase == "Rest" and t > 0.4 and not machine.steamed then
		machine.steamed = true
		steam((Figures.spot(machine.figure, "UpperTorso") * CFrame.new(Vector3.new(0, 3, 2.2) * machine.tall)).Position, 22)
	end
end

local function dropgun(machine: Machine, clock: number, joints: Joints)
	local t = clock - machine.phaseAt
	local phase = machine.phase
	local open = if phase == "Warn" then math.clamp(t / 0.55, 0, 1) ^ 2 elseif phase == "Act" then 1 elseif phase == "Rest" then 1 - smooth((t - Rules.KINDS.Dropgun.REST + 0.75) / 0.7) else 0
	if machine.mode == "Fall" then
		open = 0
	end
	for index = 1, 4 do
		machine.shown["Door" .. index] = turn(math.rad(-97) * open)
	end
	if phase == "Warn" and t > 0.55 and not machine.steamed then
		-- They hit the ground.
		machine.steamed = true
		local under = machine.body.Position - machine.middle
		Foley.at("WarRam", under)
		for way = 0, 3 do
			WalkerFx.dust(under + Vector3.new(math.cos(way * 1.57), 0, math.sin(way * 1.57)) * 6, 6, 2.6)
		end
		shake(under, 60, 0.35)
	end
	-- It sits low behind its doors, and comes up when they are open.
	joints.Column = CFrame.new(0, -1.3 * (1 - open) * machine.tall, 0)
	local yaw = 0
	if machine.aim then
		local way = machine.figure.base:PointToObjectSpace(machine.aim)
		yaw = math.atan2(-way.X, -way.Z)
	end
	local isFiring = phase == "Act"
	local buzz = if isFiring then math.sin(clock * 80) * 0.012 else 0
	machine.shown.Turret = turn(buzz, yaw, buzz)
	-- One barrel and then the other.
	local since = clock - machine.shotAt
	local back = if isFiring then 0.5 * math.exp(-since * 16) else 0
	local isRight = machine.rounds % 2 == 0
	joints.RightGun = CFrame.new(0, 0, if isRight then back else 0)
	joints.LeftGun = CFrame.new(0, 0, if isRight then 0 else back)
	if isFiring and clock >= machine.roundAt and machine.aim then
		machine.roundAt = math.max(machine.roundAt + Rules.TWIN_BURST, clock - 0.05)
		machine.rounds += 1
		machine.shotAt = clock
		local from = muzzle(machine, machine.rounds % 2 + 1)
		local spread = Vector3.new(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10)) / 14
		local to = endOf(from, machine.aim + spread, Rules.KINDS.Dropgun.RANGE)
		streak(from, to, TRACER, 0.24, 0.06)
		Foley.at("WarGun", from)
		WalkerFx.flash(from, TRACER)
		WalkerFx.sparks(to, 5)
		WalkerFx.dust(to, 2, 1.4)
		shake(from, 60, 0.09)
	end
end

local function overseer(machine: Machine, clock: number, joints: Joints)
	local stance = WarFrames.Overseer.STANCE
	local t = clock - machine.phaseAt
	local phase = machine.phase
	local isWalking = machine.pace > 1.2
	if isWalking then
		local walk = Figures.walk(machine.walked, 1, 0)
		for name, joint in walk.joints do
			if string.find(name, "Leg") or string.find(name, "Foot") then
				joints[name] = joint
			end
		end
	end
	local gait = math.min(1, machine.pace / 6)
	local sway = math.sin(machine.walked * math.pi) * gait
	-- The shot goes through all of it, from the hand to the heels.
	local shot = clock - machine.shotAt
	local kick = if shot < 0 or shot > 1.5 then 0 elseif shot < 0.04 then shot / 0.04 else math.exp(-(shot - 0.04) * 6)
	local up = if phase == "Warn" then smooth(t / 0.7) elseif phase == "Act" then 1 elseif phase == "Rest" then 1 - smooth((t - 0.5) / 0.9) else 0
	joints.LowerTorso = stance.LowerTorso or NONE
	joints.LowerTorso *= turn(0, 0.05 * sway, 0.035 * sway)
	joints.UpperTorso = turn(-0.05 * up + 0.12 * kick, -0.05 * sway + 0.1 * up - 0.09 * kick, 0) * stance.UpperTorso
	joints.Head = turn(0.04 * math.sin(clock * 0.9 + machine.seed), math.sin(clock * 0.5 + machine.seed) * 0.4 * (1 - up), 0) * stance.Head
	joints.RightUpperArm = stance.RightUpperArm * turn(0.28 * up - 0.3 * kick, 0, 0)
	joints.RightLowerArm = stance.RightLowerArm * turn(0.12 * up + 0.22 * kick)
	joints.LeftUpperArm = stance.LeftUpperArm * turn(-0.22 * sway, 0, 0)
	machine.shown.CannonKick = CFrame.new(0, 1.1 * kick * machine.tall, 0)
	-- Its foot: up slowly, held, and down with all of it.
	local lifted = clock - machine.stompAt
	local foot = 0
	if lifted < Rules.STOMP_WARN then
		foot = smooth(lifted / (Rules.STOMP_WARN * 0.7))
	elseif lifted < Rules.STOMP_WARN + 0.08 then
		foot = 1 - (lifted - Rules.STOMP_WARN) / 0.08
	end
	if foot > 0 then
		machine.shown.LeftUpperLeg = stance.LeftUpperLeg:Lerp(turn(1.35, 0, -0.08), foot)
		machine.shown.LeftLowerLeg = stance.LeftLowerLeg:Lerp(turn(-1.15), foot)
		machine.shown.LeftFoot = stance.LeftFoot:Lerp(turn(-0.1), foot)
		joints.LeftUpperLeg, joints.LeftLowerLeg, joints.LeftFoot = nil, nil, nil
		joints.UpperTorso *= turn(0.1 * foot, 0, 0.08 * foot)
	end
	-- It points at the sky, and they come out of that.
	local called = clock - machine.callAt
	if called < 2.4 then
		local arm = smooth(called / 0.5) * (1 - smooth((called - 1.8) / 0.6))
		joints.LeftUpperArm = stance.LeftUpperArm:Lerp(turn(2.7, 0, -0.25), arm)
		joints.LeftLowerArm = stance.LeftLowerArm:Lerp(turn(0.15), arm)
		joints.Head *= turn(0.35 * arm)
	end
	-- The plates on its hips go with its legs, and never through them.
	for _, side in { "Right", "Left" } do
		local leg = machine.shown[side .. "UpperLeg"] or stance[side .. "UpperLeg"]
		local ahead = math.atan2(leg.UpVector.Z, leg.UpVector.Y) -- over nought: forward
		joints[side .. "FrontSkirt"] = turn(math.max(0.06, ahead * 0.95) + 0.03 * math.abs(sway))
		joints[side .. "BackSkirt"] = turn(math.min(-0.06, ahead * 0.95) - 0.03 * math.abs(sway))
	end
	if phase == "Rest" and t > 0.35 and not machine.steamed then
		machine.steamed = true
		steam((Figures.spot(machine.figure, "Cannon") * CFrame.new(Vector3.new(0, -3, -0.4) * machine.tall)).Position, 20)
	end
end

local MOVES: { [string]: (Machine, number, Joints, number) -> () } = { Breacher = breacher, Longshot = longshot, Tracker = tracker, Scorcher = scorcher, Volley = volley, Crusher = crusher, Sapper = sapper, Blackout = blackout, Dropgun = dropgun, Overseer = overseer }

-- What is lit on it, the line it aims along, and what smokes.
local function show(machine: Machine, clock: number, eye: Vector3)
	local isOut = machine.mode == "Down" or machine.mode == "Limp"
	local share = WalkerFx.visor(isOut, clock - machine.since)
	if not isOut and machine.health < 0.3 and math.noise(clock * 9, machine.seed) > 0.25 then
		share = 0.12
	end
	for _, part in machine.lit do
		part.Color = DARK:Lerp(machine.colors[part], share)
		if machine.kind == "Blackout" and not isOut and machine.phase == "Warn" then
			part.Color = part.Color:Lerp(WHITE, smooth((clock - machine.phaseAt) / Rules.KINDS.Blackout.WARN))
		end
	end
	machine.light.Enabled = share > 0.5
	local isHot = machine.phase == "Lock" or machine.phase == "Act"
	machine.light.Brightness = if isHot then 1 else 0.45
	machine.smoke.Enabled = machine.health < 0.5 or machine.mode == "Down"
	local isBurning = not isOut and machine.kind == "Scorcher" and machine.phase == "Act"
	for _, jet in machine.flamePoints do
		jet.Enabled = isBurning
	end
	if machine.flameLight then
		machine.flameLight.Enabled = isBurning
		machine.flameLight.Brightness = 2.6 + math.random()
	end
	local line = machine.beam
	local isAiming = machine.kind == "Longshot" and not isOut and machine.aim ~= nil and (machine.phase == "Warn" or machine.phase == "Lock")
	line.Enabled = isAiming
	if isAiming then
		local from = muzzle(machine, 1)
		machine.near.WorldPosition = from
		machine.far.WorldPosition = endOf(from, machine.aim :: Vector3, Rules.KINDS.Longshot.RANGE)
		local isLocked = machine.phase == "Lock"
		line.Color = ColorSequence.new(if isLocked then BRIGHT else RED)
		line.Transparency = NumberSequence.new(if isLocked then 0 else 0.4)
		line.Width0 = if isLocked then 0.24 + 0.1 * math.sin(clock * 50) else 0.09
		line.Width1 = line.Width0
	end
	if clock >= machine.pops and (isOut or machine.health < 0.3) and (machine.last - eye).Magnitude < 130 then
		machine.pops = clock + 0.3 + math.random() * 1.1
		local at = machine.body.Position + Vector3.new(math.random(-20, 20) / 10, math.random(-10, 25) / 10, math.random(-20, 20) / 10)
		WalkerFx.sparks(at, math.random(4, 10))
		WalkerFx.arc(at, at + Vector3.new(math.random(-15, 15), math.random(-15, 8), math.random(-15, 15)) / 10, Color3.fromRGB(150, 210, 255))
	end
end

-- Down for good, each in its own way. `t` is seconds since.
local function wreck(machine: Machine, t: number, base: CFrame, joints: Joints): (CFrame, number)
	local fall = math.clamp(t / 0.95, 0, 1) ^ 2
	if fall == 1 and not machine.hasLanded then
		machine.hasLanded = true
		Foley.at("WarRam", base.Position)
		WalkerFx.dust(base.Position, 26, 3)
		WalkerFx.sparks(base.Position + Vector3.new(0, 1, 0), 30)
		shake(base.Position, 90, 0.7)
	end
	if machine.kind == "Longshot" then
		-- Its legs fold, and the gun digs into the ground.
		for _, side in { "Right", "Left" } do
			local more = if side == "Right" then 1 else 0.8
			joints[side .. "Thigh"] = turn(math.rad(33 + 52 * fall * more), 0, math.rad((if side == "Right" then 14 else -14) * fall))
			joints[side .. "Shin"] = turn(math.rad(-78 - 60 * fall * more))
			joints[side .. "Hock"] = turn(math.rad(62 + 20 * fall))
			joints[side .. "Foot"] = turn(math.rad(-20 * fall))
		end
		joints.House = turn(-0.42 * fall, 0.2 * fall, 0.24 * fall)
		joints.Cannon = turn(-0.2 * fall)
		return base, 0
	elseif machine.kind == "Tracker" then
		-- The turret is blown off its ring and comes down beside it.
		local s = math.min(t, 1.25)
		local up = math.max(-1.6, 24 * s - 22 * s * s)
		joints.Turret = CFrame.new(3.6 * math.min(1, t), up, 1.2 * math.min(1, t)) * turn(2.6 * math.min(1, t / 1.25), 1.4 * math.min(1, t / 1.25), 0.5 * math.min(1, t / 1.25))
		return base * turn(0, 0, 0.05 * fall), 0
	end
	if machine.kind == "Volley" then
		-- Its feet go from under it, and the pods drop open to one side.
		for index, name in { "RightFront", "LeftBack", "LeftFront", "RightBack" } do
			local front = if index % 2 == 1 then 1 else -1
			local side = if string.find(name, "Right") then 1 else -1
			joints[name .. "Thigh"] = turn(math.rad((26 + 48 * fall) * front), 0, math.rad(20 * fall * side))
			joints[name .. "Shin"] = turn(math.rad((-46 - 34 * fall) * front))
			joints[name .. "Foot"] = turn(math.rad((20 + 6 * fall) * front))
		end
		joints.Ring = turn(0, 0.5 * fall, 0.16 * fall)
		joints.Pods = turn(-0.5 * fall, 0, 0.3 * fall)
		return base * turn(0.05 * fall, 0, 0.12 * fall), 0
	elseif machine.kind == "Crusher" then
		-- One track gives, and the arm comes down before it for the last time.
		local drop = math.clamp(t / 0.7, 0, 1) ^ 3
		joints.Boom = turn(-0.1 - 0.95 * drop, 0, 0)
		joints.Arm = turn(-1.33 + 0.1 * drop)
		joints.Hammer = turn(-1 + 0.55 * drop)
		joints.Cab = turn(-0.16 * fall, 0.35 * fall, 0.1 * fall)
		joints.Blade = turn(-0.2 * fall)
		joints.LeftTrack = turn(0, 0.12 * fall, 0.18 * fall)
		return base * turn(0.02 * fall, 0, 0.07 * fall), 0
	end
	if machine.kind == "Sapper" then
		-- Its arm goes limp and the wheels on one side are gone.
		joints.Boom = turn(-0.4 - 0.75 * fall, 0, 0.1 * fall)
		joints.Arm = turn(-1.6 + 0.5 * fall)
		joints.Mast = turn(0.5 * fall, 0, 0.7 * fall)
		for index = 1, 3 do
			joints["RightWheel" .. index] = CFrame.new(1.1 * fall, 0.3 * fall, 0) * turn(0, 0, (0.5 + 0.2 * index) * fall)
		end
		return base * CFrame.new(0, -0.7 * fall, 0) * turn(0.04 * fall, 0, -0.15 * fall), 0
	elseif machine.kind == "Dropgun" then
		-- What is on the column breaks off it to one side.
		for index = 1, 4 do
			joints["Door" .. index] = turn(math.rad(-97 + (if index % 2 == 0 then 9 else 0)) * fall)
		end
		joints.Column = turn(0.16 * fall, 0, -0.12 * fall)
		joints.Turret = CFrame.new(0.5 * fall, -0.5 * fall, 0) * turn(-0.45 * fall, 0.7 * fall, -0.4 * fall)
		joints.RightGun, joints.LeftGun = turn(-0.3 * fall), turn(0.35 * fall)
		return base, 0
	end
	if machine.kind == "Overseer" then
		-- So much weight goes down on its knees and stays there, bent over its own cannon.
		local slump = smooth((t - 0.8) / 0.9)
		for _, side in { "Right", "Left" } do
			local more = if side == "Right" then 1 else 0.94
			joints[side .. "UpperLeg"] = turn(0.12 * fall, 0, (if side == "Right" then 0.1 else -0.1) * fall)
			joints[side .. "LowerLeg"] = turn(-1.62 * fall * more)
			joints[side .. "Foot"] = turn(-1.1 * fall)
			joints[side .. "FrontSkirt"] = turn(0.3 * fall)
			joints[side .. "BackSkirt"] = turn(-0.12 * fall)
		end
		joints.LowerTorso = turn(-0.12 * slump, 0, 0.05 * slump)
		joints.UpperTorso = turn(-0.2 * fall - 0.5 * slump, 0.12 * slump, 0.06 * slump)
		joints.Head = turn(-0.55 * slump, 0.15 * slump, 0)
		joints.RightUpperArm = turn(0.3 * fall + 0.55 * slump, 0, 0.12)
		joints.RightLowerArm = turn(0.35 * fall)
		joints.Cannon = turn(0.45 + 0.75 * fall)
		joints.LeftUpperArm = turn(0.2 * fall + 0.6 * slump, 0, -0.14)
		joints.LeftLowerArm = turn(0.2)
		return base, 0
	end
	-- Onto its knees first, then on its face, on top of its own shield.
	joints.LeftUpperArm = turn(0.3, 0.2, -0.3)
	joints.RightUpperArm = turn(0.9, 0, 0.4)
	joints.Head = turn(-0.5 * fall)
	return base * CFrame.new(0, 1.7 * machine.tall * fall, 0) * turn(-math.rad(78) * fall, 0, 0.1 * fall), 0
end

local function step(machine: Machine, dt: number, eye: Vector3)
	local clock = os.clock()
	local body = machine.body
	local at = body.Position
	if (at - eye).Magnitude > SEEN then
		if not machine.isParked then
			machine.isParked = true
			Figures.park(machine.figure)
			machine.beam.Enabled = false
			for _, jet in machine.flamePoints do
				jet.Enabled = false
			end
		end
		machine.last = at
		return
	end
	machine.isParked = false
	local spot = machine.model:GetAttribute("Spot")
	if typeof(spot) == "Vector3" then
		machine.aim = if machine.aim then machine.aim:Lerp(spot, 1 - math.exp(-18 * dt)) else spot
	end
	local moved = ((at - machine.last) * FLAT).Magnitude
	machine.last = at
	local look = (body.CFrame.LookVector * FLAT)
	look = if look.Magnitude > 0.05 then look.Unit else machine.lastLook
	local turned = math.acos(math.clamp(look:Dot(machine.lastLook), -1, 1))
	machine.lastLook = look
	if dt > 0 then
		machine.pace += (moved / dt - machine.pace) * math.min(1, 8 * dt)
		machine.swing += (turned / dt - machine.swing) * math.min(1, 6 * dt)
	end
	machine.spun -= moved + turned * 2 -- tracks run when it turns on the spot as well
	-- It steps round when it turns, too.
	local steps = machine.walked + math.min(moved + turned * 1.5, 4) / (STEPS[machine.kind] * machine.tall)
	local isUp = machine.mode ~= "Down" and machine.mode ~= "Limp"
	if isUp and math.floor(steps) > math.floor(machine.walked) and (machine.pace > 1.2 or machine.swing > 0.3) then
		if TRACKED[machine.kind] then
			Foley.at("WarEngine", at)
			Foley.at("WarClank", at, 0.6)
			WalkerFx.dust(at - machine.middle - look * 3, 4, 1.4)
		else
			Foley.at("WarStep", at - machine.middle)
			if math.floor(steps) % 2 == 0 then
				Foley.at("WarServo", at)
			end
			WalkerFx.dust(at - machine.middle, 5, 1.2)
			shake(at, 45, 0.14)
		end
	end
	machine.walked = steps
	show(machine, clock, eye)

	local joints: Joints = {}
	for name, joint in WarFrames[machine.kind].STANCE do
		joints[name] = joint
	end
	machine.lift = 0
	local floor = at - machine.middle
	local base = CFrame.lookAt(floor, floor + look)
	local t = clock - machine.since
	local isStiff = false
	if machine.mode == "Fall" then
		-- Out of the sky, faster and faster, with a flame under it at the end.
		local left = if machine.model:GetAttribute("Land") then 1 - math.clamp(t / Rules.FALL, 0, 1) else 1
		base += Vector3.new(0, 420 * left * (0.6 + 0.4 * left), 0)
		if left < 0.45 and left > 0 and clock >= machine.pops then
			machine.pops = clock + 0.04
			burst(base.Position, 2, 3.2)
			WalkerFx.dust(floor, 3, 3)
		end
	end
	if machine.mode == "Down" then
		base = wreck(machine, t, base, joints)
		isStiff = true
	elseif machine.mode == "Limp" then
		joints.UpperTorso = turn(-0.5, 0, 0.06 * math.sin(clock * 1.4))
		joints.House = turn(-0.3, 0, 0.05 * math.sin(clock * 1.4))
		joints.Turret = turn(-0.12, 0.4)
		joints.Head = turn(-0.5)
		joints.Pods = turn(-0.35)
		joints.Boom = turn(-0.5)
		for index = 1, 4 do
			joints["Door" .. index] = turn(-0.9)
		end
	else
		MOVES[machine.kind](machine, clock, joints, dt)
	end
	-- One pose runs into the next. What is driven directly is in `shown` already.
	local share = if isStiff then 1 - math.exp(-24 * dt) else 1 - math.exp(-(if machine.pace > 1.2 then 24 else 12) * dt)
	local out: Joints = {}
	for _, bone in machine.figure.bones do
		local name = bone.name
		local goal = joints[name]
		if goal then
			local was = machine.shown[name] or goal
			machine.shown[name] = was:Lerp(goal, share)
		end
		out[name] = machine.shown[name]
	end
	if machine.shown.CannonKick then
		out.Cannon = (out.Cannon or NONE) * machine.shown.CannonKick
	end
	machine.knock *= math.exp(-9 * dt)
	if machine.knock > 0.02 and isUp then
		for _, name in { "UpperTorso", "House", "Turret", "Ring", "Cab" } do
			if out[name] then
				out[name] *= turn(0.05 * machine.knock, 0.03 * machine.knock * math.sin(clock * 40))
			end
		end
	end
	Figures.put(machine.figure, base, { joints = out, lift = machine.lift })
	-- However it leans and sways and kicks: the barrel is on what it shoots at.
	local aims = AIMS[machine.kind]
	if not aims then
		return
	end
	local isAiming = isUp and machine.mode ~= "Limp" and machine.aim ~= nil and (AIMS_IN :: any)[machine.kind][machine.phase] == true
	machine.hold = math.clamp(machine.hold + (if isAiming then dt / 0.5 else -dt / 0.5), 0, 1)
	if machine.hold > 0 and isUp and machine.aim then
		for _, item in aims do
			local spot = MUZZLES[machine.kind][item[2]][2] * machine.tall
			Figures.aim(machine.figure, out, item[1], spot, item[3], machine.aim, 1.1, smooth(machine.hold))
		end
		Figures.put(machine.figure, base, { joints = out, lift = machine.lift })
	end
	if machine.flame then
		-- The fire comes out of where the barrel is now.
		local from = muzzle(machine, 1)
		machine.flame.WorldCFrame = CFrame.lookAt(from, from - Figures.spot(machine.figure, "RightLowerArm").UpVector)
	end
end

local started = false
function WarMachines.start()
	if started or not WarMachines.ENABLED then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "WarFigures"
	folder.Parent = Workspace
	CollectionService:GetInstanceAddedSignal("WarMachine"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("WarMachine"):Connect(remove)
	for _, item in CollectionService:GetTagged("WarMachine") do
		task.spawn(add, item)
	end
	-- Without this the first of each kind walks in white, until its surface is there.
	task.delay(6, function()
		local models = ReplicatedStorage:WaitForChild("WarModels", 30)
		if models then
			ContentProvider:PreloadAsync({ models })
		end
	end)
	CollectionService:GetInstanceAddedSignal("WarMine"):Connect(addMine)
	CollectionService:GetInstanceRemovedSignal("WarMine"):Connect(removeMine)
	for _, item in CollectionService:GetTagged("WarMine") do
		task.spawn(addMine, item)
	end
	CollectionService:GetInstanceAddedSignal("WarFire"):Connect(light)
	for _, item in CollectionService:GetTagged("WarFire") do
		light(item)
	end
	RunService.RenderStepped:Connect(function(dt: number)
		flyRockets(os.clock())
		stepMines(os.clock())
		local camera = Workspace.CurrentCamera
		if camera then
			for _, machine in machines do
				step(machine, math.min(dt, 0.1), camera.CFrame.Position)
			end
		end
	end)
end

-- What a line from `eye` meets of it, piece by piece as they are drawn (Gunplay.Shape). Nil for
-- everything that is not one of these.
function WarMachines.shape(model: Instance): ((Vector3, Vector3) -> (number?, number, Vector3?))?
	local machine = machines[model]
	if not machine then
		return nil
	end
	return function(eye: Vector3, way: Vector3): (number?, number, Vector3?)
		local unit = way.Unit
		local met: number?, least, place = nil, 180, nil :: Vector3?
		for _, part in machine.figure.parts do
			local half = part.Size / 2
			local o, d = part.CFrame:PointToObjectSpace(eye), part.CFrame:VectorToObjectSpace(unit)
			-- In at the last of the three nearer sides, out at the first of the farther ones.
			local into, out = 0, math.huge
			for _, axis in { "X", "Y", "Z" } do
				local from, along, side = (o :: any)[axis], (d :: any)[axis], (half :: any)[axis]
				if math.abs(along) < 1e-6 then
					if math.abs(from) > side then
						out = -1
					end
				else
					local a, b = (-side - from) / along, (side - from) / along
					into, out = math.max(into, math.min(a, b)), math.min(out, math.max(a, b))
				end
			end
			if into <= out then
				if not met or into < met then
					met = into
				end
			elseif not met then
				local along = -o:Dot(d)
				if along > 0 then
					local near = o + d * along
					local on = near:Max(-half):Min(half)
					local past = math.deg(math.atan((near - on).Magnitude / along))
					if past < least then
						least, place = past, part.CFrame * (on * 0.85)
					end
				end
			end
		end
		return met, if met then 0 else least, place
	end
end

return WarMachines
