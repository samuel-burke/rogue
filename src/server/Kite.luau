--!strict
-- The crew's own drone (shared/KiteRules.luau): it stands outside the garage, and whoever
-- is at the stick beside it flies it from there. What they see is in client/Kite.luau.
--
--   Kite.build(round)   once, after Sortie.build
--
-- The pilot's client flies it and says where it is, twenty times a second. Here it is held
-- to what it can do, and every shot is checked like any other (Sidearm.from). The pilot
-- stands at the base all the while and can be hurt there.
--
-- Shared: a model "Kite" with Battery and Hull (0 to 1), Mood (KiteRules.Mood) and Pilot (a
-- UserId). The remote KiteLink, from a client: "Leave"; to the pilot: "Open" with the
-- model, "Close", "Grab" with a way and seconds, "Hurt". KitePose is where the client has
-- it, KiteShoot a shot. KiteFx tells everybody: "Aim" from and to, "Shot" from, to and
-- whether it was the drone's own.
--
-- In Studio, on Workspace: KiteGrab = true has EON take hold of it now.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local KiteRules = require(ReplicatedStorage.Shared.KiteRules)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local WatchRules = require(ReplicatedStorage.Shared.WatchRules)
local Hazards = require(script.Parent.Hazards)
local Helicopter = require(script.Parent.Helicopter)
local Props = require(script.Parent.Props)
local Sidearm = require(script.Parent.Sidearm)
local Sortie = require(script.Parent.Sortie)

local STEP = 1 / 20
local SEAT = CFrame.new(KiteRules.PAD + Vector3.new(0, KiteRules.SEAT, 0)) * CFrame.Angles(0, math.pi, 0) -- its nose to the yard
local LOW = if Config.WideMap then MapPlan.LOW else { x = -330, y = -15, z = -330 }
local HIGH = if Config.WideMap then MapPlan.HIGH else { x = 330, y = 120, z = 330 }
local MIN, MAX = Vector3.new(LOW.x, LOW.y, LOW.z), Vector3.new(HIGH.x, HIGH.y, HIGH.z)
local HELI = { HeliHull = true, HeliEngine = true, HeliTail = true }
local WHITE = Color3.fromRGB(206, 209, 206)
local STEEL = Color3.fromRGB(70, 75, 80)
local ORANGE = Color3.fromRGB(214, 112, 40)
local BLUE = Color3.fromRGB(110, 205, 255)

local Kite = {}

local kite = KiteRules.new()
local drone: Hazards.Drone
local level: AlignOrientation
local prompt: ProximityPrompt
local link: RemoteEvent
local fx: UnreliableRemoteEvent
local random = Random.new()
local pilot: Player? = nil
local wanted = SEAT.Position -- where the pilot has it
local turn = SEAT.Rotation
local isBoost = false
local rate = Gunplay.newRate(KiteRules.GUN, 0)
local foes: { [Model]: KiteRules.Foe } = {}
local grabAt = math.huge
local sting = KiteRules.newSting()
local wall = RaycastParams.new()
wall.FilterType = Enum.RaycastFilterType.Exclude
wall.RespectCanCollide = true

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = Enum.Material.Metal
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function buildStand(): Part
	local model = Instance.new("Model")
	model.Name = "KiteStand"
	model.Parent = Workspace
	local foot = CFrame.new(KiteRules.PAD)
	local pad = part(model, "Pad", Vector3.new(4.4, 1, 4.4), foot * CFrame.new(0, 0.5, 0), STEEL)
	local desk = part(model, "Desk", Vector3.new(1.5, 3.4, 0.9), foot * CFrame.new(0, 1.7, -3.1), WHITE)
	local look = Props.stand("KiteStand", model, foot, { pad, desk }, BLUE)
	if not look then
		part(model, "Edge", Vector3.new(4.5, 0.1, 4.5), foot * CFrame.new(0, 0.9, 0), ORANGE).CanCollide = false
	end
	return desk
end

-- WHO FLIES -------------------------------------------------------------------------------

local function isThere(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return humanoid ~= nil
		and humanoid.Health > 0
		and humanoid.SeatPart == nil
		and root ~= nil
		and root:IsA("BasePart")
		and (root.Position - KiteRules.PAD).Magnitude < KiteRules.STAY
end

local function share()
	local model = drone.model
	model:SetAttribute("Mood", kite.mood)
	model:SetAttribute("Battery", math.floor(kite.battery * 100 + 0.5) / 100)
	model:SetAttribute("Hull", kite.hull / KiteRules.HULL)
	model:SetAttribute("Pilot", if pilot then pilot.UserId else nil)
	prompt.Enabled = pilot == nil and KiteRules.mayFly(kite)
end

local function rest()
	local body = drone.body
	drone.align.MaxForce = 1e6
	drone.align.Position = SEAT.Position
	level.MaxTorque = 1e6
	level.CFrame = SEAT.Rotation
	body.CanCollide = false
	body.Anchored = true
	body.CFrame = SEAT
end

local function letGo(isAsked: boolean)
	local who = pilot
	if not who then
		return
	end
	pilot = nil
	table.clear(foes)
	if kite.mood == "Up" then
		kite.mood = "Home"
	end
	if not isAsked and who.Parent then
		link:FireClient(who, "Close")
	end
end

local function take(player: Player)
	if pilot or not isThere(player) or not KiteRules.mayFly(kite) then
		return
	end
	pilot = player
	kite.mood = "Up"
	kite.hull = math.max(kite.hull, KiteRules.HULL * 0.4)
	drone.body.Anchored = false
	if drone.body:CanSetNetworkOwnership() then
		drone.body:SetNetworkOwner(nil)
	end
	wanted = drone.body.Position
	isBoost = false
	grabAt = os.clock() + random:NextNumber(KiteRules.GRAB_EVERY[1], KiteRules.GRAB_EVERY[2])
	link:FireClient(player, "Open", drone.model)
end

-- SHOTS -----------------------------------------------------------------------------------

local function boom(at: Vector3)
	local blast = Instance.new("Explosion")
	blast.BlastPressure = 0
	blast.BlastRadius = 0
	blast.DestroyJointRadiusPercent = 0
	blast.ExplosionType = Enum.ExplosionType.NoCraters
	blast.Position = at
	blast.Parent = Workspace
end

local function fall()
	boom(drone.body.Position)
	drone.align.MaxForce = 0
	level.MaxTorque = 0
	-- A drone passes through things. This one has to stay on the ground, or it falls out of
	-- the world and there is never another.
	drone.body.CanCollide = true
	drone.body.AssemblyAngularVelocity = Vector3.new(random:NextNumber(-6, 6), random:NextNumber(-3, 3), random:NextNumber(-6, 6))
	letGo(false)
end

local function bodyOf(model: Model): BasePart?
	local body = model:FindFirstChild("Body")
	return if model.Parent and model:GetAttribute("Hits") ~= 2 and body and body:IsA("BasePart") then body else nil
end

local function shoot(player: Player, eye: unknown, way: unknown, hits: unknown)
	if player ~= pilot or kite.mood ~= "Up" then
		return
	end
	local landed = Sidearm.from(player, drone.body, KiteRules.GUN, rate, eye, way, hits)
	if not landed then
		return
	end
	fx:FireAllClients("Shot", drone.body.Position, (eye :: Vector3) + (way :: Vector3).Unit * KiteRules.GUN.range, true)
	local clock = os.clock()
	for _, model in landed do
		local isHeli = HELI[model.Name] == true
		if isHeli then
			-- It turns on what stings it.
			Helicopter.lure(drone.body.Position, KiteRules.DECOY)
			if KiteRules.sting(sting, clock) and Helicopter.turnOn(drone.body.Position, KiteRules.TURNS_FOR) then
				KiteRules.turned(sting, clock)
			end
		end
		local count = 0
		for _ in foes do
			count += 1
		end
		if foes[model] or count < KiteRules.MOST_FOES then
			foes[model] = KiteRules.anger(foes[model], clock, isHeli)
		end
	end
end

local function stepFoes(clock: number)
	local at, velocity = drone.body.Position, drone.body.AssemblyLinearVelocity
	for model, foe in foes do
		local body = bodyOf(model)
		if not body then
			foes[model] = nil
			continue
		end
		local from = body.Position
		local isClear = false
		if not foe.aim and clock >= foe.nextAt then
			wall.FilterDescendantsInstances = { drone.model, model.Parent or model }
			isClear = Workspace:Raycast(from, at - from, wall) == nil
		end
		local aim = foe.aim
		local what = KiteRules.answer(foe, clock, from, at, velocity, isClear, random:NextNumber())
		if what == "Over" then
			foes[model] = nil
		elseif what == "Aim" then
			fx:FireAllClients("Aim", from, foe.aim)
		elseif what then
			fx:FireAllClients("Shot", from, aim, false)
			if what == "Hit" then
				local who = pilot
				local down = KiteRules.hurt(kite, if foe.isHeli then KiteRules.HARM_HELI else KiteRules.HARM, clock)
				if who then
					link:FireClient(who, "Hurt", from)
				end
				if down then
					fall()
					return
				end
			end
		end
	end
end

-- EVERY STEP --------------------------------------------------------------------------------

local function stepGrab(player: Player, clock: number)
	local isAsked = RunService:IsStudio() and Workspace:GetAttribute("KiteGrab") == true
	if isAsked then
		Workspace:SetAttribute("KiteGrab", nil)
	elseif clock < grabAt then
		return
	end
	grabAt = clock + random:NextNumber(KiteRules.GRAB_EVERY[1], KiteRules.GRAB_EVERY[2])
	local scene = Sortie.scene()
	if isAsked or (scene and WatchRules.mayLie(scene.day, scene.plugs)) then
		local angle = random:NextNumber(0, math.pi * 2)
		link:FireClient(player, "Grab", Vector3.new(math.cos(angle), -0.35, math.sin(angle)).Unit * KiteRules.GRAB_PULL, KiteRules.GRAB_LASTS)
	end
end

local function step(dt: number)
	local clock = os.clock()
	local who = pilot
	if who and not isThere(who) then
		letGo(false)
		who = nil
	end
	local event = KiteRules.step(kite, clock, dt, isBoost)
	if event == "Down" then
		fall()
	elseif event == "New" then
		rest()
	end
	if kite.mood == "Up" and who then
		local at = KiteRules.inside(KiteRules.follow(drone.align.Position, wanted, dt), MIN, MAX)
		drone.align.Position = at
		level.CFrame = turn
		stepFoes(clock)
		stepGrab(who, clock)
	elseif kite.mood == "Home" then
		local before = drone.align.Position
		local at, isDown = KiteRules.home(before, SEAT.Position, dt)
		drone.align.Position = at
		local way = (at - before) * Vector3.new(1, 0, 1)
		level.CFrame = if way.Magnitude > 0.5 then CFrame.lookAt(Vector3.zero, way) else SEAT.Rotation
		if isDown and (drone.body.Position - SEAT.Position).Magnitude < 1.5 then
			kite.mood = "Rest"
			rest()
		end
	elseif kite.mood == "Wreck" and not drone.body.Anchored and drone.body.Position.Y < MIN.Y - 12 then
		drone.body.Anchored = true -- into the sea, or a hole
	end
	share()
end

function Kite.build(round: Instance)
	local desk = buildStand()
	drone = Hazards.makeDrone(SEAT.Position, Workspace, "Kite")
	drone.model.Name = "Kite"
	drone.align.MaxVelocity = KiteRules.BOOST + KiteRules.GRAB_PULL
	drone.align.Responsiveness = 60
	level = drone.body:FindFirstChildOfClass("AlignOrientation") :: AlignOrientation
	level.Responsiveness = 30
	local eye = drone.model:FindFirstChild("Eye")
	local light = eye and eye:FindFirstChildOfClass("PointLight")
	if eye and eye:IsA("BasePart") then
		eye.Color = BLUE
	end
	if light then
		light.Color = BLUE
		light.Brightness = 1
	end

	prompt = Instance.new("ProximityPrompt")
	prompt.Name = "KitePrompt"
	prompt.ActionText = "Fly"
	prompt.ObjectText = "DRONE"
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = desk
	prompt.Triggered:Connect(take)

	link = Instance.new("RemoteEvent")
	link.Name = "KiteLink"
	link.Parent = round
	link.OnServerEvent:Connect(function(player: Player, what: unknown)
		if player == pilot and what == "Leave" then
			letGo(true)
		end
	end)
	local pose = Instance.new("UnreliableRemoteEvent")
	pose.Name = "KitePose"
	pose.Parent = round
	pose.OnServerEvent:Connect(function(player: Player, at: unknown, way: unknown, boosts: unknown)
		if player ~= pilot or typeof(at) ~= "Vector3" or typeof(way) ~= "Vector3" or not Gunplay.isNumber(at) or not Gunplay.isNumber(way) then
			return
		end
		wanted = at
		isBoost = boosts == true
		local flat = way * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.05 then
			-- Its nose dips with it, a little.
			turn = CFrame.lookAt(Vector3.zero, flat.Unit + Vector3.new(0, math.clamp(way.Y, -0.5, 0.5) * 0.7, 0))
		end
	end)
	local shots = Instance.new("RemoteEvent")
	shots.Name = "KiteShoot"
	shots.Parent = round
	shots.OnServerEvent:Connect(shoot)
	fx = Instance.new("UnreliableRemoteEvent")
	fx.Name = "KiteFx"
	fx.Parent = round

	rest()
	share()
	Players.PlayerRemoving:Connect(function(player: Player)
		if player == pilot then
			letGo(true)
		end
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt: number)
		waited += dt
		if waited >= STEP then
			local passed = math.min(waited, 0.25)
			waited = 0
			step(passed)
		end
	end)
end

return Kite
