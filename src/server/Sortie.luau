--!strict
-- Sorties: in the middle of an assault something far down the road is worth
-- fetching, and only the car can get there. A driver and a passenger go, the
-- rest hold the base. Somebody lifts the case into the car by hand, and EON's
-- drones follow it home. Each case is a part of the rocket (RocketParts.luau),
-- and the last flight is as good as what was brought (Sortie.flight).
--
--   FUEL      drones cling to the car: slower, and the case leaks. Shoot them,
--             hop, or throw them off in a drift
--   GUIDANCE  drones above drop charges where the car is about to be
--   KEYS      drones pull up beside it and ram
--
-- Driving well pays. A charge or a drone that only just misses a fast car is a
-- near miss (the car's attribute "Close" goes up), and that fills its tank: the
-- closer you cut it, the more boost there is to get away with.
--
-- Alone it is gentler: fewer drones, one blow each, and the base mostly waits.
-- The ground, the trenches and the ramps are in SortieSites.luau. The truck can
-- take a case over from the car on the home side: slow, but it is armoured.
--
-- On a hunting day (docs/HUNT_DAY.md) the same places, trenches and drive home
-- serve a strike: Sortie.hunt opens the way to the machine EON runs from
-- (Nest.luau), and what is carried home is its core. It has no clock, gives no
-- rocket part, and everything it leads to is up to whoever opened it (Hunt).
--
-- Shared as "Sortie" on the round ("" or JSON; Duty.luau reads `at` and
-- `riders`), and "SortieEnd" once it is over.
--
-- In Studio, on Workspace: Sortie = 1, 2 or 3 starts that run now, and
-- RocketParts = 0 to 3 puts that many aboard.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local NestRules = require(ReplicatedStorage.Shared.NestRules)
local Car = require(script.Parent.Car)
local Credits = require(script.Parent.Credits)
local Crisis = require(script.Parent.Crisis)
local Hands = require(script.Parent.Hands)
local Hazards = require(script.Parent.Hazards)
local Nest = require(script.Parent.Nest)
local Props = require(script.Parent.Props)
local RocketParts = require(script.Parent.RocketParts)
local Sidearm = require(script.Parent.Sidearm)
local Sites = require(script.Parent.SortieSites)
local Truck = require(script.Parent.Truck)
local Upgrades = require(script.Parent.Upgrades)

-- What a strike asks of the one who opened it, and tells them.
export type Hunt = {
	part: string, -- "FUEL", "GUIDANCE" or "KEYS": which place
	plugs: () -> { string }, -- still in EON
	allowed: () -> number, -- how many may be pulled this time. Read after onLeave
	guards: () -> number, -- at the machine when they get there. Read after onLeave
	wakes: () -> number, -- more after each plug but the last
	chasers: () -> number, -- most drones on the car on the way home
	onLeave: () -> boolean, -- somebody drove out. False: it is not a strike
	onPull: (plug: string, player: Player) -> boolean, -- true if it came out
	onHome: () -> (), -- the core is home, or they came back with nothing pulled
	onLost: () -> (), -- the core is gone, or everybody who went is
}
type HuntState = {
	options: Hunt,
	nest: Nest.Nest,
	pulled: { string },
	allowed: number,
	isCut: boolean, -- the core has been lifted: no more plugs
	out: { [Player]: boolean }, -- who went, and is still alive
	goneFor: number, -- how long none of them is out there
	isArmed: boolean, -- the car has been home since this opened
	askAt: number,
}

type Site = Sites.Site
type Place = "Stand" | "Ground" | "Hand" | "Car" | "Truck"
type Mood = "Chase" | "Latched" | "Above" | "Beside" | "Charge"
type Chaser = { drone: Hazards.Drone, mood: Mood, since: number, slot: number, joint: Weld?, nextAt: number, aim: Vector3, nearest: number }
type Mark = { part: Part, at: Vector3, blowAt: number }
type Result = "ABOARD" | "LOST" | "LEFT" | "TIME"
type Run = {
	id: number,
	site: Site,
	startedAt: number, -- os.clock
	endsAt: number, -- server time
	isAlone: boolean,
	hasLeft: boolean, -- somebody went
	case: Part,
	prompt: ProximityPrompt,
	place: Place,
	carrier: Player?,
	grip: Weld?,
	from: Place?, -- what it was just lifted off, so it does not go straight back
	fromAt: number,
	condition: number, -- 100 down to 0
	chasers: { Chaser },
	marks: { Mark },
	nextWave: number,
	dragUntil: number,
	isHopping: boolean,
	driftFor: number,
	closeAt: number, -- the last near miss
	homeFor: number,
	emptyFor: number,
	safeAt: number, -- not delivered before this
	hunt: HuntState?, -- if it is a strike
}

local TOP = -0.1
local HOME = Vector3.new(0, 0, 50)
local HOME_REACH = 26
local FAST = 60 -- studs a second, past the front door
local AWAY = 70
local REACH = 14 -- to lift the case
local LOAD_REACH = 11
local HEAVY = 0.62 -- how fast its carrier moves
local MISS_SECONDS = 6 -- what a missed jump costs
local EMPTY_SECONDS = 5
local WAVE_SECONDS = 7
local LEAK = 2.2 -- a second, for each drone hanging on
local CHARGE_REACH, CHARGE_FUSE, CHARGE_COST = 10, 1.1, 20
local RAM_COST = 14
local RAM_REACH = 6.5
local CLOSE = 13 -- studs past the edge of a hit that still count as a near miss
local CLOSE_SPEED = 55 -- standing still there is nothing to it
local CLOSE_GAP = 0.8
local THROW_SECONDS = 0.7 -- of drifting, for each drone it throws off
local FIRST_AT, NEXT_AFTER, SHORTEST = 20, 12, 50 -- seconds
local LEFT_DAMAGE = 12
local ALONE_DAMAGE = 0.25
local FOREVER = 1e6 -- a strike has no clock of its own
local GONE_SECONDS = 3 -- with nobody left out there a strike is over
local CHASERS_MOST = 5
local UNDER_ROOF = 8 -- how high the drones fly through the tunnel

local RED = Color3.fromRGB(255, 50, 30)
local GLOW: { [string]: Color3 } = {
	FUEL = Color3.fromRGB(140, 215, 255),
	GUIDANCE = Color3.fromRGB(120, 255, 170),
	KEYS = Color3.fromRGB(255, 180, 70),
}
-- Where they hang on, from the chassis.
local SLOTS = { Vector3.new(-2, 3.4, -1.4), Vector3.new(2, 3.4, -1.4), Vector3.new(-2.6, 3, 2.6), Vector3.new(2.6, 3, 2.6) }

local Sortie = {}

local round: Instance
local car: Car.Car
local sites: { Site } = {}
local swarm: Folder
local signal: RemoteEvent
local random = Random.new()
local run: Run? = nil
local nextId = 0
local lastTried = ""
local carWas = Vector3.zero

-- The assault it is part of.
local onDamage: ((amount: number) -> ())? = nil
local assaults = 0
local opened = 0
local nextOpen = 0
local length = 0

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function rootOf(player: Player?): (BasePart?, Humanoid?)
	local character = player and player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root, humanoid
	end
	return nil, nil
end

local function flat(a: Vector3, b: Vector3): number
	return ((a - b) * Vector3.new(1, 0, 1)).Magnitude
end

local function carRoot(): BasePart
	return car.model.PrimaryPart :: BasePart
end

local function carrierOf(place: Place): BasePart?
	return if place == "Car" then carRoot() elseif place == "Truck" then Truck.root() else nil
end

local function isSiege(): boolean
	local list = round:GetAttribute("Hazards")
	return type(list) == "string" and string.find(list, '"Siege"', 1, true) ~= nil
end

-- LETTING GO ----------------------------------------------------------------

local function pull(chaser: Chaser, isOn: boolean)
	chaser.drone.align.Enabled = isOn
	local level = chaser.drone.body:FindFirstChildOfClass("AlignOrientation")
	if level then
		level.Enabled = isOn
	end
end

local function unlatch(chaser: Chaser)
	local body = chaser.drone.body
	if chaser.joint then
		chaser.joint:Destroy()
		chaser.joint = nil
		body.Massless = false
		if body:CanSetNetworkOwnership() then
			body:SetNetworkOwner(nil)
		end
	end
	pull(chaser, true)
	chaser.mood = "Chase"
	chaser.since = os.clock()
	body.AssemblyLinearVelocity = Vector3.new(random:NextNumber(-40, 40), 45, random:NextNumber(-40, 40))
end

-- THE CASE ---------------------------------------------------------------------

local function makeCase(site: Site, isCore: boolean): (Part, ProximityPrompt)
	local isTall = isCore or site.part == "FUEL"
	local glow = if isCore then RED else GLOW[site.part]
	local tall = if isTall then 2.4 else 1.25
	local body = Instance.new("Part")
	body.Name = "SortieCase"
	body.Size = Vector3.new(2, tall, 2)
	body.CFrame = CFrame.new(site.case + Vector3.new(0, tall / 2, 0))
	body.Transparency = 1
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.Massless = true
	Props.fit(if isTall then "FuelCell" else "SupplyCrateSmall", body, CFrame.new(0, -tall / 2, 0), glow)
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = if isCore then 24 else 18
	light.Brightness = if isCore then 5 else 3
	light.Shadows = false
	light.Parent = body
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = if isCore then "Take the core" else "Take it"
	prompt.ObjectText = if isCore then "EON" else site.part
	prompt.HoldDuration = 1
	-- Lifting the core ends the pulling, and it stands next to the last plug: only
	-- somebody who walked over to it is asked.
	prompt.MaxActivationDistance = if isCore then 4.5 else 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	-- The core is inside the machine until the first plug is out.
	body.Parent = if isCore then nil else swarm.Parent
	prompt.Enabled = not isCore
	return body, prompt
end

local function letGo(current: Run)
	if current.grip then
		current.grip:Destroy()
		current.grip = nil
	end
	if current.carrier then
		current.carrier:SetAttribute("Burden", nil)
		current.carrier = nil
	end
	current.case.Anchored = true
end

local function setDown(current: Run, at: Vector3?)
	letGo(current)
	local spot = at or current.site.case
	current.place = if at then "Ground" else "Stand"
	current.case.CFrame = CFrame.new(spot.X, TOP + current.case.Size.Y / 2, spot.Z)
end

-- Out of the carrier's hands, where they are. Over a pit it goes back to its stand.
local function drop(current: Run)
	local at = current.case.Position
	setDown(current, if at.Y > -1 and not Sites.isIn(current.site.pits, at) then at else nil)
end

local function hold(current: Run, target: BasePart, offset: CFrame)
	current.case.CFrame = target.CFrame * offset
	local joint = Instance.new("Weld")
	joint.Part0 = target
	joint.Part1 = current.case
	joint.C0 = offset
	joint.Parent = current.case
	current.grip = joint
	current.case.Anchored = false
end

-- One more plug: nobody shooting, some left to pull, and the core still there.
local function mayPull(current: Run, hunt: HuntState): boolean
	local guards, coming = Nest.count(hunt.nest)
	return current.hasLeft and not hunt.isCut and #hunt.pulled < hunt.allowed and guards == 0 and coming == 0
end

-- Or run with what is out. Once it has been lifted it can be picked up again
-- under fire.
local function mayTake(current: Run, hunt: HuntState): boolean
	return current.hasLeft and #hunt.pulled > 0 and (hunt.isCut or Nest.count(hunt.nest) == 0)
end

local function lift(current: Run, player: Player)
	local root, humanoid = rootOf(player)
	local torso = player.Character and (player.Character :: Model):FindFirstChild("UpperTorso")
	if run ~= current or current.place == "Hand" or not root or not humanoid or humanoid.SeatPart then
		return
	end
	if not torso or not torso:IsA("BasePart") or (root.Position - current.case.Position).Magnitude > REACH then
		return
	end
	local vehicle = carrierOf(current.place)
	if vehicle and vehicle.AssemblyLinearVelocity.Magnitude > 4 then
		return
	end
	local hunt = current.hunt
	if hunt and not mayTake(current, hunt) then
		return
	end
	-- Nobody gets to it without the car.
	if not hunt and current.place == "Stand" and (os.clock() - current.startedAt < 4 or flat(carRoot().Position, current.site.case) > 130) then
		return
	end
	local from = current.place
	for _, chaser in current.chasers do
		if chaser.joint then
			unlatch(chaser)
		end
	end
	letGo(current)
	current.from = from
	current.fromAt = os.clock()
	if hunt and not hunt.isCut then
		hunt.isCut = true
		Nest.blind(hunt.nest)
	end
	Hands.load(player, if hunt then "EON'S CORE" else "ROCKET PART", function()
		if current.carrier == player then
			drop(current)
		end
	end)
	current.place = "Hand"
	current.carrier = player
	player:SetAttribute("Burden", HEAVY)
	hold(current, torso, CFrame.new(0, -0.1, -1.9))
end

local function load(current: Run, place: Place, target: BasePart)
	letGo(current)
	current.place = place
	local tall = current.case.Size.Y / 2
	local offset = Vector3.new(0, 1.75 + tall, 5.4)
	if place == "Truck" then
		offset = Truck.CargoSpots[2].Position + Vector3.new(0, tall, 0)
	end
	hold(current, target, CFrame.new(offset))
	current.homeFor = 0
	if current.nextWave == math.huge then
		current.nextWave = os.clock() + 1
	end
end

-- THE PURSUIT -------------------------------------------------------------------

local function kill(current: Run, chaser: Chaser)
	local at = table.find(current.chasers, chaser)
	if at then
		table.remove(current.chasers, at)
	end
	if chaser.joint then
		unlatch(chaser)
	end
	Hazards.dropDrone(chaser.drone) -- also takes it off the list to shoot at
	-- Not solid until the car is out from under it.
	local body = chaser.drone.body
	body.CanCollide = false
	task.delay(0.5, function()
		body.CanCollide = true
	end)
end

-- Shot (Sidearm.luau).
local function hit(current: Run, chaser: Chaser, player: Player)
	Credits.add(player, "Swat", 1)
	local drone = chaser.drone
	drone.hits += 1
	local needed = if current.site.mode ~= "Swarm" or current.isAlone then 2 else 3
	if drone.hits >= needed or Upgrades.has("Shock") then
		drone.model:SetAttribute("Hits", 2)
		kill(current, chaser)
	else
		drone.model:SetAttribute("Hits", drone.hits / needed)
		drone.model:SetAttribute("Health", 1 - drone.hits / needed)
		if chaser.joint then
			unlatch(chaser)
		end
	end
end

local function launch(current: Run, target: BasePart)
	local taken: { [number]: boolean } = {}
	for _, chaser in current.chasers do
		taken[chaser.slot] = true
	end
	local slot = 1
	while taken[slot] do
		slot += 1
	end
	local turn = random:NextNumber(0, math.pi * 2)
	local drone = Hazards.makeDrone(target.Position + Vector3.new(math.cos(turn) * 75, 26, math.sin(turn) * 75), swarm)
	drone.align.MaxVelocity = 140
	drone.align.Responsiveness = 28
	-- Two of the kind this road has. In a strike there can be more, and those cling.
	local mode: Sites.Mode = if current.hunt and slot > 2 then "Swarm" else current.site.mode
	local chaser: Chaser = {
		drone = drone,
		mood = if mode == "Swarm" then "Chase" elseif mode == "Bombs" then "Above" else "Beside",
		since = os.clock(),
		slot = slot,
		joint = nil,
		nextAt = os.clock() + 2 + slot,
		aim = Vector3.zero,
		nearest = math.huge,
	}
	table.insert(current.chasers, chaser)
	Sidearm.track(drone.model, drone.body, function(player: Player)
		if run == current and table.find(current.chasers, chaser) then
			hit(current, chaser, player)
		end
	end)
end

local function hurt(current: Run, amount: number, at: Vector3)
	if current.isAlone then
		amount *= 0.65
	end
	if current.place == "Truck" then
		amount *= 0.5
	end
	current.condition = math.max(0, current.condition - amount)
	current.dragUntil = os.clock() + 1.2
	signal:FireAllClients("Hit", at)
end

-- It was close. Only for the car: the truck has no tank to fill.
local function nearMiss(current: Run, target: BasePart)
	local clock = os.clock()
	if current.place ~= "Car" or clock - current.closeAt < CLOSE_GAP then
		return
	end
	if (target.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude < CLOSE_SPEED then
		return
	end
	current.closeAt = clock
	car.model:SetAttribute("Close", ((car.model:GetAttribute("Close") or 0) :: number) + 1)
end

local function blast(at: Vector3)
	local boom = Instance.new("Explosion")
	boom.BlastPressure = 0
	boom.BlastRadius = 0
	boom.DestroyJointRadiusPercent = 0
	boom.ExplosionType = Enum.ExplosionType.NoCraters
	boom.Position = at
	boom.Parent = Workspace
end

local function dropCharge(current: Run, at: Vector3)
	local p = Instance.new("Part")
	p.Name = "ChargeMark"
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.new(0.15, CHARGE_REACH * 2, CHARGE_REACH * 2)
	p.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90))
	p.Color = RED
	p.Material = Enum.Material.Neon
	p.Transparency = 0.45
	p.Parent = swarm
	table.insert(current.marks, { part = p, at = at, blowAt = os.clock() + CHARGE_FUSE })
end

local function backBeside(chaser: Chaser)
	chaser.mood = "Beside"
	chaser.drone.align.MaxVelocity = 140
	chaser.drone.align.Responsiveness = 28
	chaser.drone.model:SetAttribute("Charging", nil)
end

local function isUnderRoof(at: Vector3): boolean
	return Config.WideMap and MapPlan.isCovered(at.X, at.Z)
end

local function stepChaser(current: Run, chaser: Chaser, target: BasePart, dt: number)
	local clock = os.clock()
	local body = chaser.drone.body
	local align = chaser.drone.align
	local here, speed = target.Position, target.AssemblyLinearVelocity
	local extra = if current.place == "Truck" then Vector3.new(0, 5.5, 0) else Vector3.zero

	-- The tunnel and the mill bridge: no room above it or beside it.
	local roofX: number?, roofZ: number?, isUnder = nil, nil, false
	if Config.WideMap and chaser.mood ~= "Latched" then
		roofX, roofZ, isUnder = MapPlan.through({ x = here.X, z = here.Z }, speed.X, { x = body.Position.X, z = body.Position.Z }, chaser.slot)
	end
	if roofX and roofZ and not (isUnder and chaser.mood == "Chase" and MapPlan.isCovered(here.X, here.Z)) then
		if chaser.mood == "Charge" then
			backBeside(chaser)
		end
		-- And a moment to get clear of it again before they strike.
		chaser.nextAt = math.max(chaser.nextAt, clock + 1)
		align.Position = Vector3.new(roofX + (if isUnder then speed.X * 0.15 else 0), UNDER_ROOF, roofZ)
	elseif chaser.mood == "Latched" then
		current.condition = math.max(0, current.condition - LEAK * dt * (if current.isAlone or current.place == "Truck" then 0.5 else 1))
	elseif chaser.mood == "Chase" then
		local slot = SLOTS[(chaser.slot - 1) % #SLOTS + 1] + extra
		align.Position = target.CFrame:PointToWorldSpace(slot) + speed * 0.15
		if clock - chaser.since > 1.2 and (body.Position - target.CFrame:PointToWorldSpace(slot)).Magnitude < 7 then
			pull(chaser, false)
			body.CFrame = target.CFrame * CFrame.new(slot)
			body.Massless = true
			local joint = Instance.new("Weld")
			joint.Part0 = target
			joint.Part1 = body
			joint.C0 = CFrame.new(slot)
			joint.Parent = body
			chaser.joint = joint
			chaser.mood = "Latched"
			signal:FireAllClients("Latch", here)
		end
	elseif chaser.mood == "Above" then
		local side = if chaser.slot % 2 == 0 then 7 else -7
		align.Position = here + speed * 0.5 + Vector3.new(side, 17, 0)
		if clock >= chaser.nextAt and flat(body.Position, here) < 45 then
			chaser.nextAt = clock + (if current.isAlone then 3.4 else 2.3)
			local at = here + speed * CHARGE_FUSE
			at = Vector3.new(at.X, TOP + 0.12, at.Z)
			if not Sites.isIn(current.site.pits, at) and not isUnderRoof(at) then
				dropCharge(current, at)
			end
		end
	elseif chaser.mood == "Beside" then
		local side = if chaser.slot % 2 == 0 then 15 else -15
		local spot = target.CFrame:PointToWorldSpace(Vector3.new(side, 5, -3))
		align.Position = spot + speed * 0.15
		if (body.Position - spot).Magnitude > 14 then
			chaser.nextAt = math.max(chaser.nextAt, clock + (if current.isAlone then 2.6 else 1.7))
		elseif clock >= chaser.nextAt then
			-- Straight at where it will be. A change of speed or a hop beats it.
			chaser.mood = "Charge"
			chaser.since = clock
			chaser.nearest = math.huge
			chaser.aim = here + speed * 0.7 + extra * 0.5
			align.MaxVelocity = 190
			align.Responsiveness = 60
			chaser.drone.model:SetAttribute("Charging", true)
		end
	elseif chaser.mood == "Charge" then
		align.Position = chaser.aim
		local gap = (body.Position - (here + extra * 0.5)).Magnitude
		chaser.nearest = math.min(chaser.nearest, gap)
		if gap < RAM_REACH then
			blast(body.Position)
			hurt(current, RAM_COST, here)
			kill(current, chaser)
		elseif clock - chaser.since > 1.2 then
			if chaser.nearest < RAM_REACH + CLOSE then
				nearMiss(current, target)
			end
			backBeside(chaser)
			chaser.slot = if chaser.slot % 2 == 0 then chaser.slot - 1 else chaser.slot + 1
			chaser.nextAt = clock + 2
		end
	end
end

local function stepPursuit(current: Run, target: BasePart, dt: number)
	local clock = os.clock()
	local crew = #Players:GetPlayers()
	local most = if current.site.mode == "Swarm"
		then (if current.isAlone then 2 elseif crew <= 3 then 3 else 4)
		else (if current.isAlone then 1 else 2)
	if current.hunt then
		most = math.min(current.hunt.options.chasers(), CHASERS_MOST)
	end
	-- No new ones under a roof: they would start inside the hill.
	if clock >= current.nextWave and not isUnderRoof(target.Position) then
		current.nextWave = clock + WAVE_SECONDS
		for _ = #current.chasers + 1, most do
			launch(current, target)
		end
	end
	for _, chaser in table.clone(current.chasers) do
		stepChaser(current, chaser, target, dt)
	end
	for index = #current.marks, 1, -1 do
		local mark = current.marks[index]
		-- Blinks faster as it falls.
		mark.part.Transparency = if (mark.blowAt - clock) * 7 % 1 > 0.5 then 0.35 else 0.7
		if clock >= mark.blowAt then
			table.remove(current.marks, index)
			mark.part:Destroy()
			blast(mark.at)
			if flat(target.Position, mark.at) < CHARGE_REACH and target.Position.Y < 7 then
				hurt(current, CHARGE_COST, mark.at)
			elseif flat(target.Position, mark.at) < CHARGE_REACH + CLOSE then
				nearMiss(current, target)
			end
		end
	end

	-- A hop shakes one off. Alone, all of them.
	local isUp = target.Position.Y > 7
	if isUp and not current.isHopping then
		for _, chaser in table.clone(current.chasers) do
			if chaser.mood == "Latched" then
				kill(current, chaser)
				if not current.isAlone then
					break
				end
			end
		end
	end
	current.isHopping = isUp

	-- And a drift throws them off, one after the other.
	current.driftFor = if current.place == "Car" and car.model:GetAttribute("Drifting") == true then current.driftFor + dt else 0
	if current.driftFor >= THROW_SECONDS then
		current.driftFor = 0
		for _, chaser in table.clone(current.chasers) do
			if chaser.mood == "Latched" then
				kill(current, chaser)
				break
			end
		end
	end
end

-- A RUN --------------------------------------------------------------------------

local function isRidden(): boolean
	return #car:getSeated() > 0
end

local function vector(at: Vector3): { x: number, y: number, z: number }
	return { x = math.round(at.X), y = math.round(at.Y), z = math.round(at.Z) }
end

local function publish()
	local current = run
	if not current then
		if round:GetAttribute("Sortie") ~= "" then
			round:SetAttribute("Sortie", "")
		end
		return
	end
	local site = current.site
	local isFar = site.side == "far"
	local isAtSite = current.place == "Stand" or current.place == "Ground"
	-- The ramp to take next, while the car is on the wrong side of the trench.
	local isWrongSide = if isAtSite then not isFar else isFar
	local hunt = current.hunt
	local at = if isAtSite then current.case.Position else HOME
	if hunt and isAtSite then
		-- It may have been dropped on the way, on either side.
		isWrongSide = Sites.isIn(site.island, at) ~= isFar
		if #hunt.pulled == 0 then
			at = hunt.nest.frame.Position
		end
	end
	local ramp = if isFar then site.farRamp else site.nearRamp
	local latched = 0
	for _, chaser in current.chasers do
		latched += if chaser.mood == "Latched" then 1 else 0
	end
	local riders = {}
	if flat(carRoot().Position, HOME) > AWAY then
		for _, player in car:getSeated() do
			table.insert(riders, player.UserId)
		end
	end
	if current.carrier and not table.find(riders, current.carrier.UserId) then
		table.insert(riders, current.carrier.UserId)
	end
	local text = HttpService:JSONEncode({
		id = current.id,
		part = site.part,
		title = if hunt then "STRIKE" else site.title,
		mode = site.mode,
		stage = if isAtSite then "Fetch" elseif current.place == "Hand" then "Carry" else "Home",
		endsAt = math.round(current.endsAt * 10) / 10,
		seconds = site.seconds,
		condition = math.ceil(current.condition),
		at = vector(at),
		ramp = if isWrongSide then vector(ramp.spot) else nil,
		riders = riders,
		carrier = if current.carrier then current.carrier.UserId else 0,
		place = current.place,
		drones = #current.chasers,
		latched = latched,
		hasLeft = current.hasLeft,
		hunt = if hunt then true else nil,
		guards = if hunt then (Nest.count(hunt.nest)) else nil,
		allowed = if hunt then hunt.allowed else nil,
		pulled = if hunt then #hunt.pulled else nil,
	})
	if text ~= round:GetAttribute("Sortie") then
		round:SetAttribute("Sortie", text)
	end
end

-- Everything there is of a run, gone. `isWon`: what still flies falls down.
local function clear(current: Run, isWon: boolean, isBlown: boolean)
	run = nil
	letGo(current)
	for _, chaser in table.clone(current.chasers) do
		if isWon then
			kill(current, chaser)
		else
			Sidearm.drop(chaser.drone.model)
			chaser.drone.model:Destroy()
		end
	end
	for _, mark in current.marks do
		mark.part:Destroy()
	end
	if isBlown then
		blast(current.case.Position)
	end
	current.case:Destroy()
	car.model:SetAttribute("Drag", nil)
	if current.site.bridge then
		Sites.setBridge(current.site.bridge, true)
	end
	if current.hunt then
		Nest.close(current.hunt.nest)
	end
end

local function finish(result: Result)
	local current = run
	if not current then
		return
	end
	clear(current, result == "ABOARD", result == "LOST" and current.condition <= 0)
	if current.hunt then
		publish()
		return -- called off. Nobody is told
	end
	if result == "ABOARD" then
		RocketParts.add(current.site.part)
	end
	round:SetAttribute("SortieEnd", HttpService:JSONEncode({
		id = current.id,
		part = current.site.part,
		result = result,
		count = RocketParts.count(),
	}))
	nextOpen = math.huge -- set again by Sortie.step
	publish()
	if result == "LEFT" and onDamage then
		onDamage(if current.isAlone then LEFT_DAMAGE / 2 else LEFT_DAMAGE)
	end
end

local function begin(site: Site, limit: number?, options: Hunt?): Run?
	if run then
		return nil
	end
	nextId += 1
	if not options then
		lastTried = site.part
	end
	local case, prompt = makeCase(site, options ~= nil)
	local clock = os.clock()
	local current: Run = {
		id = nextId,
		site = site,
		startedAt = clock,
		endsAt = now() + (if options then FOREVER else math.min(site.seconds, limit or math.huge)),
		isAlone = #Players:GetPlayers() <= 1,
		hasLeft = false,
		case = case,
		prompt = prompt,
		place = "Stand",
		carrier = nil,
		grip = nil,
		from = nil,
		fromAt = 0,
		condition = 100,
		chasers = {},
		marks = {},
		nextWave = math.huge,
		dragUntil = 0,
		isHopping = false,
		driftFor = 0,
		closeAt = 0,
		homeFor = 0,
		emptyFor = 0,
		safeAt = 0,
		hunt = nil,
	}
	run = current
	prompt.Triggered:Connect(function(player: Player)
		lift(current, player)
	end)
	if site.bridge then
		Sites.setBridge(site.bridge, false)
	end
	if not options then
		publish()
	end
	return current
end

-- The car goes back to the side it jumped from, and it costs time.
local function putBack(site: Site)
	car:placeAt(if site.side == "far" then site.far else site.near)
	local current = run
	if current and current.site == site then
		current.endsAt -= MISS_SECONDS
		current.safeAt = os.clock() + 0.6
	end
	for _, player in car:getSeated() do
		signal:FireClient(player, "Missed")
	end
end

-- THE WAY BACK ------------------------------------------------------------------------

-- The car, if it is beyond a trench, or wherever it is when `isForced`. True if
-- there was somebody in it.
local function recallCar(isForced: boolean): boolean
	local chassis = carRoot()
	local isStranded = isForced
	for _, site in sites do
		isStranded = isStranded or Sites.isIn(site.island, chassis.Position) or Sites.isIn(site.pits, chassis.Position)
	end
	if not isStranded then
		return false
	end
	local isEmpty = #car:getSeated() == 0
	car:reset()
	return not isEmpty
end

-- And whoever is on foot over there.
local function recallPeople()
	for index, player in Players:GetPlayers() do
		local root, humanoid = rootOf(player)
		if not root or not humanoid or humanoid.SeatPart then
			continue
		end
		for _, site in sites do
			if Sites.isIn(site.island, root.Position) or Sites.isIn(site.pits, root.Position) then
				(player.Character :: Model):PivotTo(CFrame.new((index - 4) * 3, 3.2, 46))
				break
			end
		end
	end
end

-- A STRIKE --------------------------------------------------------------------------------

local function isFarOff(at: Vector3): boolean
	-- The far end of the hall is no way out.
	return flat(at, HOME) > AWAY and not (math.abs(at.X) < 86 and math.abs(at.Z) < 35)
end

-- The core is home, or it is gone. The one who opened it hears about it last, so
-- they can open the next one at once.
local function settle(current: Run, hunt: HuntState, isHome: boolean)
	clear(current, isHome, not isHome)
	publish()
	if isHome then
		-- Somebody may have been left behind without a car.
		if not Sites.isIn(current.site.island, carRoot().Position) then
			recallPeople()
		end
		hunt.options.onHome()
	else
		hunt.options.onLost()
	end
end

local function arrive(current: Run)
	if current.hunt then
		settle(current, current.hunt, true)
	else
		finish("ABOARD")
	end
end

local function takePlug(current: Run, hunt: HuntState, plug: string, player: Player)
	local root, humanoid = rootOf(player)
	if run ~= current or not mayPull(current, hunt) or table.find(hunt.pulled, plug) or not root or not humanoid or humanoid.SeatPart then
		return
	end
	if flat(root.Position, hunt.nest.frame.Position) > 20 or not hunt.options.onPull(plug, player) or run ~= current then
		return
	end
	table.insert(hunt.pulled, plug)
	Nest.pull(hunt.nest, plug)
	current.case.Parent = swarm.Parent
	if #hunt.pulled < hunt.allowed then
		Nest.send(hunt.nest, hunt.options.wakes(), NestRules.MORE_AFTER)
	end
end

local function leave(current: Run, hunt: HuntState)
	local clock = os.clock()
	-- Somebody who was already driving about when this opened has not left for it.
	if clock < hunt.askAt or not (hunt.isArmed or Sites.isIn(current.site.island, carRoot().Position)) then
		return
	end
	if not hunt.options.onLeave() then
		hunt.askAt = clock + 1
		return
	end
	if run ~= current then
		return
	end
	current.hasLeft = true
	current.isAlone = #Players:GetPlayers() <= 1
	hunt.allowed = hunt.options.allowed()
	hunt.goneFor = 0
	Nest.allow(hunt.nest, hunt.allowed)
	Nest.send(hunt.nest, hunt.options.guards(), 0)
end

local function stepHunt(current: Run, hunt: HuntState, dt: number)
	if not current.hasLeft then
		return
	end
	local site = current.site
	for _, player in car:getSeated() do
		local root = rootOf(player)
		if root and isFarOff(root.Position) then
			hunt.out[player] = true
		end
	end
	if current.carrier then
		hunt.out[current.carrier] = true
	end
	for _, player in if current.place == "Truck" then Truck.getSeated() else {} do
		hunt.out[player] = true
	end
	local people: { Nest.Person } = {}
	local isAnyoneOut = false
	for player in hunt.out do
		local root, humanoid = rootOf(player)
		if not root or not humanoid then
			hunt.out[player] = nil -- back at base, if at all
			continue
		end
		isAnyoneOut = isAnyoneOut or isFarOff(root.Position)
		if Sites.isIn(site.island, root.Position) then
			Nest.wake(hunt.nest)
		end
		if not humanoid.SeatPart then
			table.insert(people, { player = player, root = root, humanoid = humanoid })
		end
	end
	Nest.step(hunt.nest, dt, people, #Players:GetPlayers())
	Nest.setPrompts(hunt.nest, mayPull(current, hunt))

	-- The core close to home is as good as somebody out there: it can be fetched.
	local isNear = current.place ~= "Stand" and not isFarOff(current.case.Position)
	hunt.goneFor = if isAnyoneOut or isNear then 0 else hunt.goneFor + dt
	if hunt.goneFor < GONE_SECONDS then
		return
	end
	local isCarOut = flat(carRoot().Position, HOME) > AWAY
	if #hunt.pulled > 0 then
		clear(current, false, false)
		recallCar(isCarOut)
		publish()
		hunt.options.onLost()
		return
	end
	-- They looked and came back. It is still there, and so is the way.
	current.hasLeft = false
	hunt.allowed = 0
	table.clear(hunt.out)
	Nest.calm(hunt.nest)
	Nest.allow(hunt.nest, 0)
	Nest.setPrompts(hunt.nest, false)
	recallCar(isCarOut)
	publish()
	hunt.options.onHome()
end

local function stepCase(current: Run)
	local clock = os.clock()
	local player = current.carrier
	-- It can change hands from the car to the truck, on the home side.
	local truckRoot = Truck.root()
	local isStill = current.place == "Car" and carRoot().AssemblyLinearVelocity.Magnitude < 4
	local isLoose = current.place == "Stand" or current.place == "Ground"
	if current.hunt then
		isLoose = isLoose and mayTake(current, current.hunt)
	end
	current.prompt.Enabled = isLoose
		or (isStill and truckRoot ~= nil and (truckRoot.Position - carRoot().Position).Magnitude < 40)
	if current.place ~= "Hand" then
		return
	end
	local root = rootOf(player)
	if not player or not root then
		drop(current)
		return
	end
	if flat(root.Position, HOME) < HOME_REACH then
		arrive(current)
		return
	end
	local function mayLoad(place: Place): boolean
		return current.from ~= place or clock - current.fromAt > 5
	end
	local chassis = carRoot()
	if mayLoad("Car") and (root.Position - chassis.Position).Magnitude < LOAD_REACH and chassis.AssemblyLinearVelocity.Magnitude < 8 then
		load(current, "Car", chassis)
	elseif truckRoot and mayLoad("Truck") and truckRoot.AssemblyLinearVelocity.Magnitude < 8 then
		local tail = truckRoot.CFrame:PointToWorldSpace(Truck.CargoSpots[2].Position)
		if (root.Position - tail).Magnitude < LOAD_REACH then
			Truck.setDoor("Tailgate", true)
			load(current, "Truck", truckRoot)
		end
	end
end

local function stepRun(current: Run, dt: number)
	local clock = os.clock()
	local chassis = carRoot()
	local isAway = flat(chassis.Position, HOME) > AWAY
	local hunt = current.hunt
	if hunt then
		hunt.isArmed = hunt.isArmed or not isAway
	end
	if isAway and isRidden() and not current.hasLeft then
		if hunt then
			leave(current, hunt)
		else
			current.hasLeft = true
		end
		if run ~= current then
			return
		end
	end
	-- Nobody can go while the garage is shut.
	if not current.hasLeft and isSiege() then
		current.endsAt += dt
	end

	-- Left somewhere by itself: home it goes, without the case.
	local isEmpty = isAway and not isRidden()
	if isEmpty then
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			if root and ((root.Position - chassis.Position).Magnitude < 60 or (hunt and Sites.isIn(current.site.island, root.Position))) then
				isEmpty = false
				break
			end
		end
	end
	current.emptyFor = if isEmpty then current.emptyFor + dt else 0
	if current.emptyFor > EMPTY_SECONDS then
		current.emptyFor = 0
		if current.place == "Car" then
			setDown(current, nil)
		end
		car:reset()
	end

	stepCase(current)
	if run ~= current then
		return
	end
	if hunt then
		stepHunt(current, hunt, dt)
		if run ~= current then
			return
		end
	end
	local vehicle = carrierOf(current.place)
	if vehicle then
		stepPursuit(current, vehicle, dt)
		local isHome = flat(vehicle.Position, HOME) < HOME_REACH and vehicle.Position.Y < 12 and clock > current.safeAt
		current.homeFor = if isHome then current.homeFor + dt else 0
		-- With EON's core on it, going past at full speed is home as well.
		if current.homeFor > 0.4 or (isHome and hunt and vehicle.AssemblyLinearVelocity.Magnitude > FAST) then
			arrive(current)
			return
		end
	else
		-- They wait overhead while it is out of the car.
		for _, chaser in current.chasers do
			if chaser.mood ~= "Latched" then
				chaser.drone.align.Position = current.case.Position + Vector3.new((chaser.slot - 2) * 5, if isUnderRoof(current.case.Position) then 8 else 16, 0)
			end
		end
	end

	local latched = 0
	for _, chaser in current.chasers do
		latched += if chaser.mood == "Latched" and current.place == "Car" then 1 else 0
	end
	local drag = math.max(0.6, 1 - latched * 0.12 - (if clock < current.dragUntil then 0.25 else 0))
	local shown = if drag < 1 then drag else nil
	if car.model:GetAttribute("Drag") ~= shown then
		car.model:SetAttribute("Drag", shown)
	end

	if hunt then
		if current.condition <= 0 then
			settle(current, hunt, false)
		end
	elseif current.condition <= 0 then
		finish("LOST")
	elseif now() >= current.endsAt then
		finish(if current.hasLeft then "TIME" else "LEFT")
	end
end

-- THE TRENCHES, ALWAYS --------------------------------------------------------------

local function stepPits()
	local chassis = carRoot()
	local truckRoot = Truck.root()
	local at = chassis.Position
	-- Just put back at home: the side it was on still counts (Recovered).
	local isMoved = (at - carWas).Magnitude > 40
	carWas = at
	for _, site in sites do
		if isMoved then
			-- Next time.
		elseif Sites.isIn(site.island, at) then
			site.side = "far"
		elseif not Sites.isIn(site.pits, at) then
			site.side = "near"
		elseif at.Y < -2.5 then
			putBack(site)
		end
		if truckRoot and truckRoot.Position.Y < 0 and Sites.isIn(site.pits, truckRoot.Position) then
			if run and run.place == "Truck" then
				setDown(run, nil)
			end
			Truck.reset()
		end
		for _, player in Players:GetPlayers() do
			local root, humanoid = rootOf(player)
			if root and humanoid and not humanoid.SeatPart and root.Position.Y < -5 and Sites.isIn(site.pits, root.Position) then
				-- It is no way to carry a case across.
				if run and run.carrier == player then
					setDown(run, nil)
				end
				local spot = if site.side == "far" then site.far else site.near;
				(player.Character :: Model):PivotTo(spot * CFrame.new(9, 3.2, 0))
			end
		end
	end
end

local function stepRamps()
	local function isClear(ramp: Sites.Ramp): boolean
		local truckRoot = Truck.root()
		if flat(carRoot().Position, ramp.middle) < 30 or (truckRoot and flat(truckRoot.Position, ramp.middle) < 30) then
			return false
		end
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			if root and flat(root.Position, ramp.middle) < 15 then
				return false
			end
		end
		return true
	end
	for _, site in sites do
		local isOpen = not site.bridge or not site.bridge.isUp
		local isLive = run ~= nil and run.site == site
		local wantsNear = isOpen and isLive and site.side == "near"
		local wantsFar = isOpen and site.side == "far"
		if not wantsNear or isClear(site.nearRamp) then
			Sites.setRamp(site.nearRamp, wantsNear)
		end
		if not wantsFar or isClear(site.farRamp) then
			Sites.setRamp(site.farRamp, wantsFar)
		end
	end
end

-- FOR THE ROUND ----------------------------------------------------------------------

local function isOutAlone(): boolean
	local current = run
	if not current or not current.hasLeft then
		return false
	end
	local list = Players:GetPlayers()
	if current.hunt then
		-- Everybody who is up is out there, however many they are.
		local out = 0
		for _, player in list do
			local body = rootOf(player)
			if body and flat(body.Position, HOME) <= HOME_REACH + 10 then
				return false
			end
			out += if body then 1 else 0
		end
		return out > 0
	end
	local root = if #list == 1 then rootOf(list[1]) else nil
	return root ~= nil and flat(root.Position, HOME) > HOME_REACH + 10
end

function Sortie.isOn(): boolean
	return run ~= nil
end
Sortie.isOutAlone = isOutAlone

-- How much of the damage to the base counts right now.
function Sortie.ease(): number
	return if isOutAlone() then ALONE_DAMAGE else 1
end

-- An assault begins.
function Sortie.start(seconds: number, hurtBase: (amount: number) -> ())
	onDamage = hurtBase
	length = seconds
	assaults += 1
	opened = 0
	-- The first assault is for finding your feet.
	nextOpen = if assaults == 1 then seconds / 2 else FIRST_AT
end

-- Every turn of the assault, until its last wave. `left` in seconds.
function Sortie.step(left: number)
	if run then
		return
	end
	local ran = length - left
	if nextOpen == math.huge then
		nextOpen = ran + NEXT_AFTER
	end
	if opened >= (if assaults == 1 then 1 else 2) or ran < nextOpen or left < SHORTEST or isSiege() then
		return
	end
	local missing: { Site } = {}
	local others: { Site } = {}
	for _, site in sites do
		if not RocketParts.has(site.part) then
			table.insert(missing, site)
			if site.part ~= lastTried then
				table.insert(others, site)
			end
		end
	end
	local from = if #others > 0 then others else missing
	if #from == 0 then
		return
	end
	opened += 1
	-- Alone, it is never out there for the last wave.
	begin(from[random:NextInteger(1, #from)], if #Players:GetPlayers() <= 1 then left - 4 else nil)
end

-- The assault is over. A case already on its way home counts if it was won.
function Sortie.stop(isWin: boolean)
	local current = run
	if current then
		local isLoaded = current.place == "Car" or current.place == "Truck"
		finish(if isWin and isLoaded then "ABOARD" else "LOST")
	end
	onDamage = nil
	if recallCar(current ~= nil and flat(carRoot().Position, HOME) > AWAY) then
		task.wait(0.3) -- letting go of a seat takes a moment
	end
	recallPeople()
end

-- FOR A HUNTING DAY ----------------------------------------------------------------------

-- Opens the way to the machine. It stays open until the core is home or lost, or
-- Sortie.endHunt. A run that is on is over.
function Sortie.hunt(options: Hunt)
	finish("LOST")
	local site: Site? = nil
	for _, other in sites do
		if other.part == options.part then
			site = other
		end
	end
	local current = if site then begin(site, nil, options) else nil
	if not current then
		return
	end
	local hunt: HuntState
	hunt = {
		options = options,
		nest = Nest.build(swarm.Parent :: Instance, swarm, options.part, options.plugs(), {
			onPull = function(plug: string, player: Player)
				takePlug(current, hunt, plug, player)
			end,
			onShot = function(player: Player)
				signal:FireClient(player, "Shot")
			end,
		}),
		pulled = {},
		allowed = 0,
		isCut = false,
		out = {},
		goneFor = 0,
		isArmed = false,
		askAt = 0,
	}
	current.hunt = hunt
	publish()
end

-- Shuts it without a word to anybody, and brings back whoever is out there. Safe
-- at any time.
function Sortie.endHunt()
	local current = run
	if current and not current.hunt then
		return
	end
	finish("LOST")
	if recallCar(current ~= nil and flat(carRoot().Position, HOME) > AWAY) then
		task.delay(0.3, recallPeople) -- letting go of a seat takes a moment
	else
		recallPeople()
	end
end

-- The crew at home beat an alarm: one drone less out there.
function Sortie.help()
	local current = run
	local hunt = current and current.hunt
	if not current or not hunt or not current.hasLeft then
		return
	end
	local chaser = current.chasers[#current.chasers]
	if carrierOf(current.place) then
		if chaser then
			kill(current, chaser)
		else
			current.nextWave += WAVE_SECONDS
		end
	elseif not Nest.dropOne(hunt.nest) and chaser then
		kill(current, chaser)
	end
end

-- They lost one: one more.
function Sortie.wake()
	local current = run
	local hunt = current and current.hunt
	if not current or not hunt or not current.hasLeft then
		return
	end
	local vehicle = carrierOf(current.place)
	if not vehicle then
		Nest.send(hunt.nest, 1, 0)
	elseif #current.chasers < CHASERS_MOST then
		launch(current, vehicle)
	end
end

-- What the last flight has: seconds in orbit, mistakes allowed, and whether it
-- shakes. Two parts are as the mission was made; three buy a mistake more.
function Sortie.flight(seconds: number, mistakes: number): (number, number, boolean)
	local count = RocketParts.count()
	if count >= 3 then
		return seconds, mistakes + 1, false
	elseif count == 2 then
		return seconds, mistakes, false
	end
	return math.round(seconds * (if count == 1 then 0.8 else 0.62)), mistakes, true
end

-- A new game. After the rocket is back on its pad.
function Sortie.reset()
	finish("LOST")
	assaults = 0
	opened = 0
	lastTried = ""
	RocketParts.set(0)
	round:SetAttribute("SortieEnd", "")
end

-- After the car, the truck, the rocket and all of the ground.
function Sortie.build(newRound: Instance, newCar: Car.Car, rocket: Model)
	round = newRound
	car = newCar
	local folder, made = Sites.build()
	sites = made
	swarm = Instance.new("Folder")
	swarm.Name = "Swarm"
	swarm.Parent = folder
	RocketParts.build(rocket, round)
	round:SetAttribute("Sortie", "")
	round:SetAttribute("SortieEnd", "")

	signal = Instance.new("RemoteEvent")
	signal.Name = "SortieAction"
	signal.Parent = round
	-- Off the map or on its roof: not all the way home in the middle of a run.
	car.Recovered:Connect(function()
		local current = run
		if current and current.hasLeft then
			putBack(current.site)
		end
	end)

	local slow, second = 0, 0
	RunService.Heartbeat:Connect(function(dt: number)
		stepPits()
		if run then
			stepRun(run, dt)
		end
		slow += dt
		if slow >= 0.15 then
			slow = 0
			stepRamps()
			publish()
		end
		second += dt
		if second >= 1 then
			second = 0
			if isOutAlone() and Crisis.isRunning() then
				Crisis.stall(1)
			end
		end
	end)

	if RunService:IsStudio() then
		local function readRun()
			local index = Workspace:GetAttribute("Sortie")
			local site = if type(index) == "number" then sites[index] else nil
			if site then
				Workspace:SetAttribute("Sortie", nil)
				finish("LOST")
				begin(site)
			end
		end
		local function readParts()
			local count = Workspace:GetAttribute("RocketParts")
			if type(count) == "number" then
				RocketParts.set(count)
			end
		end
		Workspace:GetAttributeChangedSignal("Sortie"):Connect(readRun)
		Workspace:GetAttributeChangedSignal("RocketParts"):Connect(readParts)
		readParts()
		task.delay(10, readRun)
	end
end

return Sortie
