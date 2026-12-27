--!strict
-- The gun on the roof as everybody sees and hears it: the rounds that go up, the
-- flak round the drone, and one that burns all the way down behind the hills. The
-- server says what it fires at (AirDefence.luau) and brings down the real ones.

local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FireLook = require(ReplicatedStorage.Shared.FireLook)
local AirShots = require(ReplicatedStorage.Shared.AirShots)
local Foley = require(script.Parent.Foley)

local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local TRACER = Color3.fromRGB(255, 190, 90)
local ROUNDS = 5
local BETWEEN = 0.08 -- seconds from one round to the next
local LATE = 3 -- somebody who joins does not see an old one
local HEARD_FROM = 190 -- something far off is heard from this near, on the same side
local SOUND_SPEED = 420
local KICK, KICK_SECONDS = 0.45, 0.16 -- how far a barrel runs back, and how soon it is home

type Shot = { n: number, what: string, x: number, y: number, z: number, at: number, lands: number, fall: number? }
type Live = { shot: Shot, to: Vector3, target: BasePart?, parts: { Part }, isOver: boolean }
type Falling = { fall: AirShots.Fall, body: Part, age: number, fire: ParticleEmitter, smoke: ParticleEmitter }

local AirFx = {}

local function particles(parent: Instance, texture: string, set: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Enabled = false
	e.Rotation = NumberRange.new(0, 360)
	for key, value in set do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

local function spotAt(at: Vector3): Attachment
	local spot = Instance.new("Attachment")
	spot.Name = "Flak"
	spot.WorldPosition = at
	spot.Parent = Workspace.Terrain
	Debris:AddItem(spot, 5)
	return spot
end

-- A burst in the air: a flash, and a dark ball of smoke that hangs. `size` 1 is near.
local function flak(at: Vector3, size: number)
	local spot = spotAt(at)
	particles(spot, SPARK, {
		Lifetime = NumberRange.new(0.1, 0.14),
		Speed = NumberRange.new(0),
		Size = NumberSequence.new(9 * size, 13 * size),
		LightEmission = 1,
		Color = ColorSequence.new(Color3.fromRGB(255, 225, 170)),
		Transparency = NumberSequence.new(0.1, 1),
	}):Emit(2)
	particles(spot, SPARK, {
		Lifetime = NumberRange.new(0.4, 0.9),
		Speed = NumberRange.new(25 * size, 55 * size),
		Drag = 2,
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -40, 0),
		Size = NumberSequence.new(0.6 * size, 0),
		LightEmission = 1,
		Color = ColorSequence.new(TRACER),
	}):Emit(16)
	particles(spot, SMOKE, {
		Lifetime = NumberRange.new(1.6, 3),
		Speed = NumberRange.new(2, 7),
		Drag = 2,
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new(3 * size, 8 * size),
		Color = ColorSequence.new(Color3.fromRGB(46, 44, 46)),
		Transparency = NumberSequence.new(0.35, 1),
	}):Emit(8)
	local light = Instance.new("PointLight")
	light.Color = TRACER
	light.Range = 50
	light.Brightness = 6
	light.Shadows = false
	light.Parent = spot
	Debris:AddItem(light, 0.12)
end

-- Too far off for its own sound: from the same side, later, and quieter.
local function heardFar(at: Vector3, share: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local ear = camera.CFrame.Position
	local way = at - ear
	if way.Magnitude <= HEARD_FROM then
		Foley.at("Blast", at, share)
		return
	end
	task.delay(way.Magnitude / SOUND_SPEED, function()
		Foley.at("Blast", ear + way.Unit * HEARD_FROM, share)
	end)
end

function AirFx.start(room: Instance, round: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "AirFx"
	folder.Parent = Workspace

	local shots: { Live } = {}
	local falling: { Falling } = {}
	local lastN = 0

	local function piece(size: Vector3, color: Color3): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Size = size
		p.Transparency = 1
		p.Parent = folder
		return p
	end

	-- The drone that is meant: the server has put the number on it.
	local function find(n: number): BasePart?
		local sorties = Workspace:FindFirstChild("Sorties")
		for _, place in { room:FindFirstChild("Hazards"), if sorties then sorties:FindFirstChild("Swarm") else nil } :: { Instance? } do
			if place then
				for _, model in place:GetChildren() do
					if model:GetAttribute("AirShot") == n then
						return model:FindFirstChild("Body") :: BasePart?
					end
				end
			end
		end
		return nil
	end

	local function drop(index: number)
		local fall = AirShots.FALLS[index]
		if not fall then
			return
		end
		local body = piece(Vector3.new(3, 1.6, 4), Color3.fromRGB(255, 140, 50))
		body.Name = "FarWreck"
		body.Transparency = 0
		body.Position = fall.from
		local flames = particles(body, FIRE, {
			Rate = 60,
			Lifetime = NumberRange.new(0.7, 1.3),
			Speed = NumberRange.new(2, 7),
			SpreadAngle = Vector2.new(60, 60),
			Size = NumberSequence.new(9, 2),
			LightEmission = 0.9,
			LightInfluence = 0,
			Color = ColorSequence.new(Color3.fromRGB(255, 205, 110), Color3.fromRGB(230, 70, 20)),
			Transparency = NumberSequence.new(0.05, 1),
		})
		FireLook.dress(flames, "Rolling", 1.2)
		flames.Enabled = true
		local smoke = particles(body, SMOKE, {
			Rate = 26,
			Lifetime = NumberRange.new(3, 5),
			Speed = NumberRange.new(1, 4),
			Size = NumberSequence.new(5, 17),
			Color = ColorSequence.new(Color3.fromRGB(58, 54, 54)),
			Transparency = NumberSequence.new(0.45, 1),
		})
		smoke.Enabled = true
		table.insert(falling, { fall = fall, body = body, age = 0, fire = flames, smoke = smoke })
	end

	local function read()
		local text = round:GetAttribute("AirShot")
		if type(text) ~= "string" or text == "" then
			return
		end
		local shot = HttpService:JSONDecode(text) :: Shot
		if shot.n == lastN or Workspace:GetServerTimeNow() - shot.at > LATE then
			return
		end
		lastN = shot.n
		local parts = {}
		for index = 1, ROUNDS do
			parts[index] = piece(Vector3.new(0.35, 0.35, 11), TRACER)
			parts[index].Name = "FlakRound"
		end
		table.insert(shots, { shot = shot, to = Vector3.new(shot.x, shot.y, shot.z), target = nil, parts = parts, isOver = false })
		Foley.at("ShotgunFar", AirShots.PIVOT)
	end

	-- The barrels run back in turn, one for each round. `since` the first of them.
	local barrels: { { part: BasePart, at: CFrame } } = {}
	local function kick(head: Model, since: number)
		local block = head.PrimaryPart
		if not block then
			return
		end
		if #barrels == 0 then
			for _, made in head:GetChildren() do
				local mesh = if made.Name == "RoofGunBarrelProp" then made:FindFirstChildWhichIsA("BasePart") else nil
				if mesh then
					table.insert(barrels, { part = mesh, at = block.CFrame:ToObjectSpace(mesh.CFrame) })
				end
			end
		end
		for number, barrel in barrels do
			local back = 0
			for index = number, ROUNDS, 2 do
				local age = since - (index - 1) * BETWEEN
				if age >= 0 and age < KICK_SECONDS then
					back = math.max(back, KICK * (1 - age / KICK_SECONDS))
				end
			end
			barrel.part.CFrame = block.CFrame * CFrame.new(0, 0, back) * barrel.at
		end
	end

	local function stepShot(live: Live, clock: number)
		local shot = live.shot
		if shot.what ~= "Far" and not live.target then
			live.target = find(shot.n)
		end
		local target = live.target
		if target and target:IsDescendantOf(Workspace) then
			live.to = target.Position
		end
		local pivot = AirShots.PIVOT
		local gun = room:FindFirstChild("RoofGun")
		local head = gun and gun:FindFirstChild("Head")
		local flat = (live.to - pivot) * Vector3.new(1, 0, 1)
		if head and head:IsA("Model") and not (gun :: Instance):GetAttribute("Manned") and (live.to - pivot).Magnitude > 1 then
			head:PivotTo(CFrame.lookAt(pivot, live.to))
			local yoke = (gun :: Instance):FindFirstChild("Yoke")
			if yoke and yoke:IsA("Model") and flat.Magnitude > 0.5 then
				yoke:PivotTo(CFrame.lookAt(pivot, pivot + flat))
			end
			kick(head, clock - shot.at)
		end
		local muzzle = pivot + (live.to - pivot).Unit * AirShots.BARREL
		for index, part in live.parts do
			local from = shot.at + (index - 1) * BETWEEN
			local way = (clock - from) / math.max(shot.lands - shot.at, 0.05)
			local isUp = way >= 0 and way < 1
			part.Transparency = if isUp then 0.1 else 1
			if isUp then
				-- All but the middle one go past, a little to every side.
				local wide = Vector3.new(math.sin(index * 2.4), math.cos(index * 2.4), math.sin(index * 1.3)) * (if index == 1 then 0 else 5)
				local to = live.to + wide
				local at = muzzle:Lerp(to, way)
				part.CFrame = CFrame.lookAt(at, to + (to - muzzle).Unit)
			end
		end
		if clock >= shot.lands and not live.isOver then
			live.isOver = true
			local size = if shot.what == "Far" then 2.2 else 1
			flak(live.to, size)
			for index = 1, 2 do
				local turn = index * 2.1 + shot.n
				flak(live.to + Vector3.new(math.cos(turn) * 9, index * 3 - 4, math.sin(turn) * 9) * size, size * 0.8)
			end
			if shot.what == "Far" then
				heardFar(live.to, 0.35)
				drop(shot.fall or 1)
			elseif shot.what ~= "Bomber" then
				-- A bomber's own bomb is louder (Drones.luau).
				heardFar(live.to, 0.45)
			end
		end
	end

	round:GetAttributeChangedSignal("AirShot"):Connect(read)
	read()
	RunService.RenderStepped:Connect(function(dt: number)
		local clock = Workspace:GetServerTimeNow()
		for index = #shots, 1, -1 do
			local live = shots[index]
			stepShot(live, clock)
			if clock > live.shot.lands + ROUNDS * BETWEEN then
				for _, part in live.parts do
					part:Destroy()
				end
				table.remove(shots, index)
			end
		end
		for index = #falling, 1, -1 do
			local one = falling[index]
			one.age += dt
			local part = math.clamp(one.age / AirShots.FALL_SECONDS, 0, 1)
			one.body.CFrame = CFrame.new(AirShots.fallAt(one.fall, part)) * CFrame.Angles(one.age * 5, one.age * 2, one.age * 3)
			if part >= 1 then
				table.remove(falling, index)
				one.body.Transparency = 1
				one.fire.Enabled = false
				one.smoke.Enabled = false
				-- A glow behind the hill, and then the sound of it.
				flak(one.fall.to + Vector3.new(0, 14, 0), 3)
				heardFar(one.fall.to, 0.6)
				Debris:AddItem(one.body, 6)
			end
		end
	end)
end

return AirFx
