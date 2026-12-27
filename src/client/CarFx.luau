--!strict
-- What the thruster car throws up: dust and tyre marks when it slides, a cloud
-- when it comes down, brake lights, and the light of the boost on the road.
--
-- It is only for looks, like CarWheels.luau. Every client works it out from how
-- the car moves, and from the attributes "Boosting" and "Braking" that the
-- server sets (server/Car.luau). All of it hangs on the chassis of this client's
-- own copy.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FireLook = require(ReplicatedStorage.Shared.FireLook)
local CarHurt = require(ReplicatedStorage.Shared.CarHurt)

local FAR = 350 -- studs from the camera
local WHEEL_X, REAR_Z, ROAD = 3.4, 4.6, -1.52 -- the road is 1.6 below the middle
local TREAD = 0.42 -- half a tyre
local MARK_FROM, DUST_FROM = 16, 9 -- studs a second, sideways
local HARD_FALL = 22

local DUST = Color3.fromRGB(150, 145, 132)
local MARK = Color3.fromRGB(26, 26, 28)
local BRAKE = Color3.fromRGB(255, 48, 32)
local SOOT = Color3.fromRGB(92, 84, 78) -- over the paint when there is nothing left of it
local FIRE_FROM = 22 -- of the hull
local SCORCH_FROM = 70 -- of the hull
local JET = Color3.fromRGB(150, 195, 255)

type Fx = {
	root: BasePart,
	dust: { ParticleEmitter },
	marks: { Trail },
	brake: PointLight,
	jet: PointLight,
	tail: BasePart?,
	tailColor: Color3,
	isLit: boolean,
	fall: number,
	smoke: ParticleEmitter, -- out of the hood when it has had enough
	sparks: ParticleEmitter,
	hull: number,
	scorch: number, -- 0 to 6
	state: number, -- of its sheet metal
	fire: ParticleEmitter,
	glow: PointLight,
}

local CarFx = {}

local function spot(root: BasePart, name: string, at: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = at
	a.Parent = root
	return a
end

local function light(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local made = Instance.new("PointLight")
	made.Color = color
	made.Range = range
	made.Brightness = brightness
	made.Shadows = false
	made.Enabled = false
	made.Parent = parent
	return made
end

local function make(model: Model): Fx?
	local root = model.PrimaryPart
	if not root then
		return nil
	end
	local dust: { ParticleEmitter }, marks: { Trail } = {}, {}
	for _, x in { -WHEEL_X, WHEEL_X } do
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "TyreDust"
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.Color = ColorSequence.new(DUST)
		emitter.Size = NumberSequence.new(1.2, 6)
		emitter.Transparency = NumberSequence.new(0.55, 1)
		emitter.Lifetime = NumberRange.new(0.7, 1.4)
		emitter.Speed = NumberRange.new(2, 5)
		emitter.SpreadAngle = Vector2.new(45, 45)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-40, 40)
		emitter.VelocityInheritance = 0.12
		emitter.Drag = 1.5
		emitter.Rate = 0
		emitter.Enabled = false
		emitter.Parent = spot(root, "TyreDust", Vector3.new(x, ROAD + 0.3, REAR_Z))
		table.insert(dust, emitter)

		local mark = Instance.new("Trail")
		mark.Name = "TyreMark"
		mark.Attachment0 = spot(root, "TyreMark", Vector3.new(x - TREAD, ROAD, REAR_Z))
		mark.Attachment1 = spot(root, "TyreMark", Vector3.new(x + TREAD, ROAD, REAR_Z))
		mark.FaceCamera = false
		mark.Color = ColorSequence.new(MARK)
		mark.Transparency = NumberSequence.new(0.35, 1)
		mark.LightInfluence = 1
		mark.Lifetime = 7
		mark.MinLength = 0.6
		mark.Enabled = false
		mark.Parent = root
		table.insert(marks, mark)
	end
	local hood = spot(root, "HoodSmoke", Vector3.new(0, 1, -5))
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(92, 92, 94), Color3.fromRGB(44, 44, 46))
	smoke.Size = NumberSequence.new(1.4, 6.5)
	smoke.Transparency = NumberSequence.new(0.45, 1)
	smoke.Lifetime = NumberRange.new(1.2, 2.2)
	smoke.Speed = NumberRange.new(5, 9)
	smoke.SpreadAngle = Vector2.new(14, 14)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-30, 30)
	smoke.Acceleration = Vector3.new(0, 3, 0)
	smoke.Rate = 0
	smoke.Enabled = false
	smoke.Parent = hood
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 196, 110))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.35, 0)
	sparks.Lifetime = NumberRange.new(0.3, 0.7)
	sparks.Speed = NumberRange.new(12, 26)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.Acceleration = Vector3.new(0, -60, 0)
	sparks.Rate = 0
	sparks.Enabled = false
	sparks.Parent = hood
	local fire = Instance.new("ParticleEmitter")
	fire.Name = "HoodFire"
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.LightEmission = 0.9
	fire.LightInfluence = 0
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 205, 110), Color3.fromRGB(230, 70, 20))
	fire.Size = NumberSequence.new(2.2, 0.4)
	fire.Transparency = NumberSequence.new(0.1, 1)
	fire.Lifetime = NumberRange.new(0.4, 0.8)
	fire.Speed = NumberRange.new(3, 7)
	fire.SpreadAngle = Vector2.new(35, 35)
	fire.Rate = 14
	FireLook.dress(fire, "Flames", 1.8)
	fire.Enabled = false
	fire.Parent = hood
	local tail = model:FindFirstChild("LightsRear")
	local made: Fx = {
		root = root,
		dust = dust,
		marks = marks,
		brake = light(spot(root, "BrakeLight", Vector3.new(0, 1, 8.6)), BRAKE, 16, 2.5),
		jet = light(spot(root, "JetLight", Vector3.new(0, 0.2, 9)), JET, 26, 4),
		tail = nil,
		tailColor = BRAKE,
		isLit = false,
		fall = 0,
		smoke = smoke,
		sparks = sparks,
		hull = 100,
		scorch = 0,
		state = 0,
		fire = fire,
		glow = light(hood, Color3.fromRGB(255, 140, 50), 18, 2),
	}
	if tail and tail:IsA("BasePart") then
		made.tail = tail
		made.tailColor = tail.Color
	end
	return made
end

-- The outside goes black with soot as it is hurt, over its baked surface. In steps, and
-- only here on the client. A car without baked surfaces stays as it is.
local function scorch(model: Model, fx: Fx, hull: number)
	local step = math.clamp(math.ceil((SCORCH_FROM - hull) / SCORCH_FROM * 6), 0, 6)
	if step == fx.scorch then
		return
	end
	fx.scorch = step
	local color = Color3.new(1, 1, 1):Lerp(SOOT, step / 6)
	for _, name in { "Body", "Trim", "DoorL_Body", "DoorR_Body" } do
		local mesh = model:FindFirstChild(name)
		local skin = mesh and mesh:FindFirstChildOfClass("SurfaceAppearance")
		if skin then
			(skin :: any).Color = color
		end
	end
	for _, name in { "CarHurtProp", "CarWreckProp" } do
		for _, mesh in if fx.root:FindFirstChild(name) then (fx.root:FindFirstChild(name) :: Instance):GetChildren() else {} do
			local skin = mesh:FindFirstChildOfClass("SurfaceAppearance")
			if skin then
				(skin :: any).Color = color
			end
		end
	end
end

-- Its sheet metal: whole, beaten in, or a wreck that still drives. The whole one and the two
-- others are all on the car (server/Car.luau), and one is seen.
local SHELL = { "Body", "Trim", "Glass", "LightsFront", "LightsRear" }
local STATES = { "CarHurtProp", "CarWreckProp" }
local HURT_FROM, WRECK_FROM = 78, 40 -- of the hull

local function dent(model: Model, fx: Fx, hull: number)
	local state = if hull < WRECK_FROM then 2 elseif hull < HURT_FROM then 1 else 0
	if state == fx.state then
		return
	end
	local worn = {}
	for index, name in STATES do
		worn[index] = fx.root:FindFirstChild(name)
	end
	if not worn[1] or not worn[2] then
		return
	end
	fx.state = state
	for _, name in SHELL do
		local mesh = model:FindFirstChild(name)
		if mesh and mesh:IsA("BasePart") then
			local own = (mesh:GetAttribute("Shown") or mesh.Transparency) :: number
			mesh:SetAttribute("Shown", own)
			mesh.Transparency = if state == 0 then own else 1
		end
	end
	for index, set in worn do
		for _, mesh in (set :: Instance):GetChildren() do
			if mesh:IsA("BasePart") then
				mesh.Transparency = if index == state then (mesh:GetAttribute("Shown") or 0) :: number else 1
			end
		end
	end
end

local function show(model: Model, fx: Fx, isNear: boolean)
	local root = fx.root
	local velocity = if root.Anchored or model:GetAttribute("Sunk") == true then Vector3.zero else root.AssemblyLinearVelocity
	local speed = (velocity * Vector3.new(1, 0, 1)).Magnitude
	local across = math.abs(velocity:Dot(root.CFrame.RightVector))

	local isDown = false
	if isNear and not root.Anchored and model:GetAttribute("Sunk") ~= true then
		local ignore: { Instance } = { model }
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(ignore, player.Character)
			end
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = ignore
		params.RespectCanCollide = true
		isDown = root.CFrame.UpVector.Y > 0.7 and Workspace:Raycast(root.Position, Vector3.new(0, -2.9, 0), params) ~= nil
	end

	local isSliding = isDown and speed > 20 and across > MARK_FROM
	for _, mark in fx.marks do
		if mark.Enabled ~= isSliding then
			mark.Enabled = isSliding
		end
	end
	local rate = if isDown and speed > 20 and across > DUST_FROM then math.min((across - DUST_FROM) * 1.6 + 6, 60) else 0
	for _, emitter in fx.dust do
		if emitter.Enabled ~= (rate > 0) then
			emitter.Enabled = rate > 0
		end
		if rate > 0 and math.abs(emitter.Rate - rate) > 4 then
			emitter.Rate = rate
		end
	end

	-- Down hard: a cloud from both sides.
	if isDown then
		if fx.fall > HARD_FALL then
			for _, emitter in fx.dust do
				emitter:Emit(math.floor(math.clamp(fx.fall * 0.4, 8, 24)))
			end
		end
		fx.fall = 0
	elseif not root.Anchored then
		fx.fall = math.max(fx.fall, -velocity.Y)
	else
		fx.fall = 0
	end

	-- Hurt: sparks when something hits it, smoke once it is bad.
	local hull = (model:GetAttribute("Hull") or CarHurt.FULL) :: number
	if hull < fx.hull and isNear then
		fx.sparks:Emit(math.clamp(math.floor(fx.hull - hull), 6, 24))
	end
	fx.hull = hull
	scorch(model, fx, hull)
	dent(model, fx, hull)
	-- One headlamp left, and that one flickers. Broken down it burns under the hood.
	local isBurning = isNear and hull < FIRE_FROM and model:GetAttribute("Sunk") ~= true
	if fx.fire.Enabled ~= isBurning then
		fx.fire.Enabled = isBurning
		fx.glow.Enabled = isBurning
	end
	if isBurning then
		fx.fire.Rate = if hull <= 0 then 34 else 14
		fx.glow.Brightness = 2 + math.noise(os.clock() * 9) * 1.5
	end
	if hull < WRECK_FROM and isNear and math.random() < 0.03 then
		fx.sparks:Emit(math.random(3, 7)) -- something loose drags and arcs
	end
	local isBad = isNear and hull < CarHurt.SMOKES
	if fx.smoke.Enabled ~= isBad then
		fx.smoke.Enabled = isBad
	end
	if isBad then
		fx.smoke.Rate = if hull <= 0 then 26 else 5 + 14 * (1 - hull / CarHurt.SMOKES)
	end

	-- The boost lights the road behind it. The jets themselves are the server's.
	fx.jet.Enabled = model:GetAttribute("Boosting") == true
	local isLit = model:GetAttribute("Braking") == true
	if isLit ~= fx.isLit then
		fx.isLit = isLit
		fx.brake.Enabled = isLit
		if fx.tail then
			fx.tail.Color = if isLit then BRAKE else fx.tailColor
		end
	end
end

local started = false

function CarFx.start()
	if started then
		return
	end
	started = true
	local cars: { [Model]: Fx } = {}
	RunService.RenderStepped:Connect(function()
		local camera = Workspace.CurrentCamera
		for _, model in CollectionService:GetTagged("ThrusterCar") do
			if not camera or not model:IsA("Model") or not model:IsDescendantOf(Workspace) then
				continue
			end
			local fx = cars[model]
			if not fx then
				local made = make(model)
				if not made then
					continue
				end
				fx = made
				cars[model] = made
				model.Destroying:Once(function()
					cars[model] = nil
				end)
			end
			show(model, fx :: Fx, (camera.CFrame.Position - (fx :: Fx).root.Position).Magnitude < FAR)
		end
	end)
end

return CarFx
