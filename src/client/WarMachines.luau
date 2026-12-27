--!strict
-- What EON's war machines look and sound like from here (shared/WarRules.luau says how they
-- fight, server/War.luau moves one unseen block for each). Everything on them that can move
-- does: legs, tracks, rams, turrets, barrels, and what a gun does to the rest of it when it
-- goes off. Nothing here changes the round.
--
-- Off switch: WarMachines.ENABLED = false, and there is nothing to see of them.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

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
local STEPS: { [string]: number } = { Breacher = 4.6, Longshot = 5.6, Tracker = 5 } -- studs from one to the next
local MUZZLES: { [string]: { any } } = { -- bone, and where from there
	Longshot = { { "Cannon", Vector3.new(0, 0, -7.7) } },
	Tracker = { { "RightBarrels", Vector3.new(0, 0, -3.4) }, { "LeftBarrels", Vector3.new(0, 0, -3.4) } },
}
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
	links: { RBXScriptConnection },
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
		links = {},
	}
	machines[model] = machine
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
			local shield = Figures.spot(figure, "Shield") * CFrame.new(math.random(-14, 14) / 10, math.random(-20, 20) / 10, -2)
			WalkerFx.sparks(shield.Position, 5)
		end
	end)
	on("Struck", function()
		machine.struckAt = os.clock()
		Foley.at("WarRam", body.Position)
		shake(body.Position, 90, 0.6)
		local at = body.Position + body.CFrame.LookVector * 5
		WalkerFx.sparks(at, 34)
		WalkerFx.dust(body.Position - middle + body.CFrame.LookVector * 5, 16, 2.6)
	end)
	on("Shots", function()
		machine.shotAt = os.clock()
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

local MOVES: { [string]: (Machine, number, Joints, number) -> () } = { Breacher = breacher, Longshot = longshot, Tracker = tracker }

-- What is lit on it, the line it aims along, and what smokes.
local function show(machine: Machine, clock: number, eye: Vector3)
	local isOut = machine.mode == "Down" or machine.mode == "Limp"
	local share = WalkerFx.visor(isOut, clock - machine.since)
	if not isOut and machine.health < 0.3 and math.noise(clock * 9, machine.seed) > 0.25 then
		share = 0.12
	end
	for _, part in machine.lit do
		part.Color = DARK:Lerp(machine.colors[part], share)
	end
	machine.light.Enabled = share > 0.5
	local isHot = machine.phase == "Lock" or machine.phase == "Act"
	machine.light.Brightness = if isHot then 1 else 0.45
	machine.smoke.Enabled = machine.health < 0.5 or machine.mode == "Down"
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
		if machine.kind == "Tracker" then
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
	if machine.mode == "Down" then
		base = wreck(machine, t, base, joints)
		isStiff = true
	elseif machine.mode == "Limp" then
		joints.UpperTorso = turn(-0.5, 0, 0.06 * math.sin(clock * 1.4))
		joints.House = turn(-0.3, 0, 0.05 * math.sin(clock * 1.4))
		joints.Turret = turn(-0.12, 0.4)
		joints.Head = turn(-0.5)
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
		for _, name in { "UpperTorso", "House", "Turret" } do
			if out[name] then
				out[name] *= turn(0.05 * machine.knock, 0.03 * machine.knock * math.sin(clock * 40))
			end
		end
	end
	Figures.put(machine.figure, base, { joints = out, lift = machine.lift })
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
	RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		if camera then
			for _, machine in machines do
				step(machine, math.min(dt, 0.1), camera.CFrame.Position)
			end
		end
	end)
end

return WarMachines
