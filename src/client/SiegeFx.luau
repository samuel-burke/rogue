--!strict
-- EON's siege walker as this player sees it (server/Siege.luau). The way it goes is the same
-- on both sides, so it is drawn from the clock and nothing jumps on a slow line.
--
--   SiegeFx.start(round)

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.SiegeRules)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local WalkerFx = require(script.Parent.WalkerFx)

local SiegeFx = {}

local RED, HOT, COLD = Color3.fromRGB(255, 58, 34), Color3.fromRGB(255, 176, 90), Color3.fromRGB(46, 14, 10)
local FELT = 150 -- how far off the ground still shakes

local LAMPS = {
	{ at = CFrame.new(-2.6, 2.4, -8.6) * CFrame.Angles(math.rad(-24), math.rad(10), 0), isBeam = true },
	{ at = CFrame.new(2.6, 2.4, -8.6) * CFrame.Angles(math.rad(-24), math.rad(-10), 0), isBeam = true },
	{ at = CFrame.new(0, -7, -11), isBeam = false },
	{ at = CFrame.new(-11, -5, 3), isBeam = false },
	{ at = CFrame.new(11, -5, 3), isBeam = false },
}

type Bit = { part: BasePart, rest: CFrame, isGlow: boolean }
type Site = { model: Model, plate: { Bit }, vent: { Bit }, light: PointLight, smoke: ParticleEmitter, at: CFrame, offAt: number?, from: CFrame?, way: Vector3, landed: boolean, state: string }
type One = {
	model: Model,
	look: Model,
	hull: { Bit },
	cannon: { Bit },
	thighs: { { Bit } },
	shins: { { Bit } },
	sites: { [string]: Site },
	steps: { number },
	barrel: CFrame,
	laser: Part,
	muzzle: PointLight,
	lamps: { Light },
	kick: number,
	shots: number,
	choked: number,
	charge: number,
	bursts: number,
	isLying: boolean,
}

local ones: { [Model]: One } = {}
local parts: { BasePart } = {}
local places: { CFrame } = {}

-- A copy of one of the models, or a plain block until it is there.
local function copy(name: string, parent: Instance, size: Vector3, middle: Vector3): { Bit }
	local list: { Bit } = {}
	local models = ReplicatedStorage:FindFirstChild("HandModels")
	local source = models and models:FindFirstChild(name .. "Prop")
	if source then
		for _, item in source:GetChildren() do
			if item:IsA("BasePart") then
				local part = item:Clone()
				local isGlow = string.sub(part.Name, -4) == "Glow"
				part.Anchored = true
				part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
				if isGlow then
					part.Color = RED
					part.CastShadow = false
				end
				part.Parent = parent
				table.insert(list, { part = part, rest = item.CFrame, isGlow = isGlow })
			end
		end
	else
		local part = Instance.new("Part")
		part.Size = size
		part.Color = Color3.fromRGB(46, 48, 52)
		part.Material = Enum.Material.Metal
		part.Anchored = true
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		part.Parent = parent
		table.insert(list, { part = part, rest = CFrame.new(middle), isGlow = false })
	end
	return list
end

local function put(bits: { Bit }, at: CFrame)
	for _, bit in bits do
		table.insert(parts, bit.part)
		table.insert(places, at * bit.rest)
	end
end

local function glow(bits: { Bit }, color: Color3)
	for _, bit in bits do
		if bit.isGlow then
			bit.part.Color = color
		end
	end
end

local function lamp(parent: Instance, range: number, bright: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = RED
	light.Range = range
	light.Brightness = bright
	light.Shadows = false
	light.Parent = parent
	return light
end

local function neon(size: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function shake(at: Vector3, much: number)
	local camera = Workspace.CurrentCamera
	local away = if camera then (camera.CFrame.Position - at).Magnitude else FELT
	if away < FELT then
		Cinema.shake(much * (1 - away / FELT))
	end
end

local function blast(at: Vector3, size: number)
	WalkerFx.flash(at, Color3.fromRGB(255, 150, 70))
	WalkerFx.sparks(at, 14 + size * 3)
	WalkerFx.dust(at, 10 + size, size)
end

local function setState(site: Site)
	local state = (site.model:GetAttribute("State") or "Plate") :: string
	if state == site.state then
		return
	end
	local old = site.state
	site.state = state
	local at = site.at
	if old == "Plate" then
		site.offAt = os.clock()
		site.from = at
		site.way = at.LookVector * 15 + Vector3.new(0, 11, 0)
		WalkerFx.sparks(at.Position, 40)
		WalkerFx.flash(at.Position, HOT)
		Foley.at("SiegePlate", at.Position)
		site.light.Enabled = true
	end
	if state == "Burst" then
		site.light.Enabled = false
		site.smoke.Enabled = true
		glow(site.vent, COLD)
		blast(at.Position, 4)
		Foley.at("SiegeBurst", at.Position)
		shake(at.Position, 0.5)
	end
end

local function add(model: Instance)
	if not model:IsA("Model") or ones[model] then
		return
	end
	local look = Instance.new("Model")
	look.Name = "SiegeLook"
	local hull = copy("SiegeHull", look, Vector3.new(10, 7, 17), Vector3.zero)
	local cannon = copy("SiegeCannon", look, Vector3.new(3, 3, 12), Vector3.new(0, 0, -5))
	local new: One = {
		model = model,
		look = look,
		hull = hull,
		cannon = cannon,
		thighs = {},
		shins = {},
		sites = {},
		steps = {},
		barrel = CFrame.identity,
		laser = neon(Vector3.new(0.12, 0.12, 1), RED, look),
		muzzle = lamp(cannon[1].part, 0, 0),
		lamps = {},
		kick = 0,
		shots = 0,
		choked = 0,
		charge = 0,
		bursts = 0,
		isLying = false,
	}
	new.laser.Transparency = 1
	-- What it lights the field with, and itself: on the first part of its hull.
	local on = hull[1]
	for _, spot in LAMPS do
		local at = Instance.new("Attachment")
		at.CFrame = on.rest:Inverse() * spot.at
		at.Parent = on.part
		if spot.isBeam then
			local light = Instance.new("SpotLight")
			light.Face = Enum.NormalId.Front
			light.Angle = 46
			light.Range = 60
			light.Brightness = 5
			light.Color = Color3.fromRGB(255, 226, 200)
			light.Shadows = false
			light.Parent = at
			table.insert(new.lamps, light)
		else
			table.insert(new.lamps, lamp(at, 18, 1.3))
		end
	end
	for index = 1, 4 do
		new.thighs[index] = copy("SiegeThigh", look, Vector3.new(2, 10, 2), Vector3.new(0, -5, 0))
		new.shins[index] = copy("SiegeShin", look, Vector3.new(1.6, 16, 1.8), Vector3.new(0, -8, 0))
	end
	local function site(item: Instance)
		local name = item:GetAttribute("Site")
		local rest = if type(name) == "string" then (Rules.SITES :: any)[name] else nil
		if not rest or not item:IsA("Model") or new.sites[name :: string] then
			return
		end
		local isSide = name == "Left" or name == "Right"
		local vent = copy("SiegeVent", look, Vector3.new(4, 4, 0.7), Vector3.zero)
		local one: Site = {
			model = item,
			plate = copy(if isSide then "SiegePlateSide" else "SiegePlateFront", look, if isSide then Vector3.new(10, 6, 0.9) else Vector3.new(4.6, 5.4, 0.9), Vector3.new(0, 0, -0.4)),
			vent = vent,
			light = lamp(vent[1].part, 15, 3),
			smoke = WalkerFx.smoke(vent[1].part),
			at = CFrame.identity,
			offAt = nil,
			from = nil,
			way = Vector3.zero,
			landed = false,
			state = "Plate",
		}
		one.light.Enabled = false
		new.sites[name :: string] = one
	end
	for _, item in model:GetChildren() do
		site(item)
	end
	model.ChildAdded:Connect(site)
	look.Parent = Workspace
	ones[model] = new
	Foley.at("SiegeHorn", Rules.hull(0).Position)
	model.Destroying:Once(function()
		ones[model] = nil
		look:Destroy()
	end)
end

local function fire(it: One, muzzle: Vector3, aim: Vector3)
	local long = (aim - muzzle).Magnitude
	local beam = neon(Vector3.new(1.5, 1.5, long), Color3.fromRGB(255, 214, 170), Workspace)
	beam.CFrame = CFrame.lookAt(muzzle, aim) * CFrame.new(0, 0, -long / 2)
	Debris:AddItem(beam, 0.4)
	task.spawn(function()
		for step = 1, 8 do
			task.wait()
			beam.Size = Vector3.new(1.5 - step * 0.16, 1.5 - step * 0.16, long)
			beam.Transparency = step / 9
		end
	end)
	blast(aim, 7)
	WalkerFx.flash(muzzle, HOT)
	Foley.at("SiegeShot", muzzle)
	Foley.at("SiegeHit", aim)
	shake(aim, 0.9)
	it.kick = 1
end

local function show(it: One, time: number, dt: number)
	local model = it.model
	local began, leaves = (model:GetAttribute("Began") or time) :: number, (model:GetAttribute("Leaves") or 0) :: number
	local along = Rules.along(time - began, if leaves > 0 then math.max(0, time - leaves) else nil)
	local hull = Rules.hull(along)
	local isDown = model:GetAttribute("Mode") == "Down"
	local since = 0
	if isDown then
		since = time - ((model:GetAttribute("DownAt") or time) :: number)
		local from = model:GetAttribute("From")
		hull = Rules.fallen(if typeof(from) == "CFrame" then from else hull, since)
		-- The feet stay where they were.
		along = Rules.along(((model:GetAttribute("DownAt") or time) :: number) - began, nil)
		if it.bursts < 5 and since > it.bursts * 0.42 then
			it.bursts += 1
			local spot = hull * Vector3.new(math.random(-4, 4), math.random(-2, 3), math.random(-7, 7))
			blast(spot, 4)
			Foley.at("SiegeBurst", spot)
		end
		if not it.isLying and since > Rules.FALLS then
			it.isLying = true
			WalkerFx.dust(hull.Position - Vector3.new(0, 4, 0), 40, 11)
			Foley.at("SiegeFall", hull.Position)
			shake(hull.Position, 1)
			for _, light in it.lamps do
				light.Enabled = false
			end
			glow(it.hull, COLD)
			glow(it.cannon, COLD)
			for index = 1, 4 do
				glow(it.shins[index], COLD)
			end
			WalkerFx.smoke(it.hull[1].part).Enabled = true
		end
	end
	put(it.hull, hull)

	-- Its legs, and each time one of them comes down.
	for index = 1, 4 do
		local foot, air, number = Rules.foot(index, along)
		foot = if isDown then foot * Vector3.new(1, 0, 1) else foot
		local thigh, shin = Rules.leg(hull * Rules.HIPS[index], foot, hull.Position)
		put(it.thighs[index], thigh)
		put(it.shins[index], shin)
		if air == 0 and it.steps[index] ~= number then
			if it.steps[index] and not isDown then
				Foley.at("SiegeStep", foot)
				WalkerFx.dust(foot, 7, 3.5)
				shake(foot, 0.3)
			end
			it.steps[index] = number
		end
	end

	-- The gun: it turns to where it means to fire, and glows.
	local charge = (model:GetAttribute("Charge") or 0) :: number
	local aim = model:GetAttribute("Aim")
	local pivot = hull * Rules.PIVOT
	local wants = hull.Rotation
	local isCharging = charge > 0 and not isDown and typeof(aim) == "Vector3"
	if isCharging then
		wants = CFrame.lookAt(pivot, aim :: Vector3).Rotation
	elseif isDown then
		wants = hull.Rotation * CFrame.Angles(math.rad(-14) * math.min(1, since), 0, 0)
	end
	it.barrel = it.barrel:Lerp(wants, 1 - math.exp(-(if isCharging then 9 else 5) * dt))
	it.kick = math.max(0, it.kick - dt * 1.6)
	local gun = CFrame.new(pivot) * it.barrel * CFrame.new(0, 0, it.kick * it.kick * 2.6)
	put(it.cannon, gun)
	local muzzle = gun * Vector3.new(0, 0, -Rules.BARREL)
	if charge ~= it.charge then
		if charge > 0 then
			Foley.at("SiegeCharge", muzzle)
		end
		it.charge = charge
	end
	local shots, choked = (model:GetAttribute("Shots") or 0) :: number, (model:GetAttribute("Choked") or 0) :: number
	if shots > it.shots then
		it.shots = shots
		if typeof(aim) == "Vector3" then
			fire(it, muzzle, aim)
		end
	end
	if choked > it.choked then
		it.choked = choked
		blast(muzzle, 3)
		Foley.at("SiegeBurst", muzzle)
	end
	if isCharging then
		local full = math.clamp(1 - (charge - time) / Rules.CHARGES, 0, 1)
		glow(it.cannon, RED:Lerp(Color3.fromRGB(255, 232, 200), full))
		it.muzzle.Range, it.muzzle.Brightness = 12 + 16 * full, 0.6 + 2.2 * full
		local long = ((aim :: Vector3) - muzzle).Magnitude
		it.laser.Transparency = 0.75 - 0.55 * full
		it.laser.Size = Vector3.new(0.1 + 0.12 * full, 0.1 + 0.12 * full, long)
		it.laser.CFrame = CFrame.lookAt(muzzle, aim :: Vector3) * CFrame.new(0, 0, -long / 2)
	elseif it.laser.Transparency < 1 then
		it.laser.Transparency = 1
		it.muzzle.Range, it.muzzle.Brightness = 0, 0
		glow(it.cannon, COLD)
	end

	for name, site in it.sites do
		site.at = hull * (Rules.SITES :: any)[name]
		setState(site)
		put(site.vent, site.at * CFrame.new(0, 0, 0.15))
		local offAt, from = site.offAt, site.from
		if not offAt or not from then
			-- It gives a little with every hit.
			put(site.plate, site.at)
		elseif not site.landed then
			local t = os.clock() - offAt
			local at = from.Position + site.way * t - Vector3.new(0, 32 * t * t, 0)
			if at.Y < 0.6 then
				at = Vector3.new(at.X, 0.6, at.Z)
				site.landed = true
				WalkerFx.dust(at, 12, 4)
				Foley.at("SiegePlate", at)
				-- Flat on its back.
				put(site.plate, CFrame.new(at) * CFrame.Angles(math.rad(90), 0, 0) * CFrame.Angles(0, 0, t))
			else
				put(site.plate, CFrame.new(at) * from.Rotation * CFrame.Angles(t * 3.1, t * 0.8, t * 1.2))
			end
		end
		if site.state == "Vent" then
			glow(site.vent, RED:Lerp(HOT, 0.5 + 0.5 * math.sin(os.clock() * 9)))
		end
	end
end

-- A shell from its back: up, over, and down where the light is on the ground.
local function shell(from: unknown, to: unknown, when: unknown)
	if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" or type(when) ~= "number" then
		return
	end
	local start = Workspace:GetServerTimeNow()
	local body = neon(Vector3.new(0.9, 0.9, 2), HOT, Workspace)
	lamp(body, 16, 3)
	local ring = neon(Vector3.new(0.12, Rules.SHELL_REACH * 2, Rules.SHELL_REACH * 2), RED, Workspace)
	ring.Shape = Enum.PartType.Cylinder
	ring.CFrame = CFrame.new(to + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Transparency = 0.9
	WalkerFx.flash(from, HOT)
	Foley.at("SiegeMortar", from)
	local late = math.max(0.4, when - start)
	local step: RBXScriptConnection
	step = RunService.RenderStepped:Connect(function()
		local t = math.clamp((Workspace:GetServerTimeNow() - start) / late, 0, 1)
		local function at(u: number): Vector3
			return from:Lerp(to, u) + Vector3.new(0, 4 * 46 * u * (1 - u), 0)
		end
		if t < 1 then
			body.CFrame = CFrame.lookAt(at(t), at(math.min(1, t + 0.02)))
			ring.Transparency = 0.9 - 0.45 * t
			return
		end
		step:Disconnect()
		body:Destroy()
		ring:Destroy()
		blast(to + Vector3.new(0, 1, 0), 6)
		Foley.at("SiegeHit", to)
		shake(to, 0.6)
	end)
end

function SiegeFx.start(round: Instance)
	CollectionService:GetInstanceAddedSignal("Siege"):Connect(add)
	for _, model in CollectionService:GetTagged("Siege") do
		add(model)
	end
	task.spawn(function()
		(round:WaitForChild("SiegeShell") :: RemoteEvent).OnClientEvent:Connect(shell)
	end)
	RunService.RenderStepped:Connect(function(dt: number)
		if next(ones) == nil then
			return
		end
		table.clear(parts)
		table.clear(places)
		local time = Workspace:GetServerTimeNow()
		for _, it in ones do
			show(it, time, dt)
		end
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

return SiegeFx
