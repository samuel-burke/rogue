--!strict
-- The strike out of the base. EON's machine stands at one of three places far down
-- the road, and only the car can get there. A driver and a passenger go, the rest
-- hold the base. They shoot the guards, pull the plugs (Nest.luau), lift the core
-- into the car by hand, and EON's drones follow it home. Everything it leads to is
-- up to whoever opened it (Hunt.luau).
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
-- What it takes to get at the machine is a mission of its own at each place
-- (Mission.luau): Sneak.luau, HoldOut.luau and Convoy.luau, and Catch.luau at the small
-- places of HideSites.luau. Only on the wide map, and only if the one who opens the
-- strike asks for it.
--
-- Alone it is gentler: fewer drones, one blow each, and the base mostly waits.
-- The ground, the trenches and the ramps are in SortieSites.luau, and what becomes of
-- whoever falls into the water there in River.luau. The truck can
-- take a case over from the car on the home side: slow, but it is armoured.
--
-- Shared as "Sortie" on the round, "" or JSON (client/SortieHud.luau).
--
-- In Studio, on Workspace: RocketParts = 0 to 3 puts that many aboard the rocket.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CarHurt = require(ReplicatedStorage.Shared.CarHurt)
local Config = require(ReplicatedStorage.Shared.Config)
local Habits = require(ReplicatedStorage.Shared.Habits)
local HeliRules = require(ReplicatedStorage.Shared.HeliRules)
local HidePlaces = require(ReplicatedStorage.Shared.HidePlaces)
local FlyRules = require(ReplicatedStorage.Shared.FlyRules)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local NestRules = require(ReplicatedStorage.Shared.NestRules)
local PlugHide = require(ReplicatedStorage.Shared.PlugHide)
local RiverRules = require(ReplicatedStorage.Shared.River)
local RoadBlocks = require(ReplicatedStorage.Shared.RoadBlocks)
local Car = require(script.Parent.Car)
local CarDamage = require(script.Parent.CarDamage)
local Catch = require(script.Parent.Catch)
local Credits = require(script.Parent.Credits)
local Crisis = require(script.Parent.Crisis)
local EonReady = require(script.Parent.EonReady)
local Hands = require(script.Parent.Hands)
local Hazards = require(script.Parent.Hazards)
local Helicopter = require(script.Parent.Helicopter)
local Convoy = require(script.Parent.Convoy)
local HideSites = require(script.Parent.HideSites)
local HoldOut = require(script.Parent.HoldOut)
local Mission = require(script.Parent.Mission)
local Nest = require(script.Parent.Nest)
local Ride = require(script.Parent.Ride)
local Props = require(script.Parent.Props)
local RoadTraps = require(script.Parent.RoadTraps)
local RoadWalkers = require(script.Parent.RoadWalkers)
local River = require(script.Parent.River)
local RocketParts = require(script.Parent.RocketParts)
local Sidearm = require(script.Parent.Sidearm)
local Sites = require(script.Parent.SortieSites)
local Sneak = require(script.Parent.Sneak)
local TownCars = require(script.Parent.TownCars)
local VehicleHull = require(script.Parent.VehicleHull)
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
	hounds: (() -> number)?, -- and on the way out
	sky: (() -> Helicopter.Sky)?, -- the day, for the helicopter. Without it none comes
	fury: (() -> number)?, -- how much harder the plugs are to get, 0 or more. Read after onLeave
	onLeave: () -> boolean, -- somebody drove out. False: it is not a strike
	onPull: (plug: string, player: Player) -> boolean, -- true if it came out
	onHome: () -> (), -- the core is home, or they came back with nothing pulled
	onLost: () -> (), -- the core is gone, or everybody who went is
	level: number?, -- how hard that is, 0 to 3
	mission: string?, -- "Sneak", "Hold" or "Convoy" (shared/Hideouts.luau)
	say: ((text: string, tone: string) -> ())?,
	onGone: (() -> ())?, -- the machine has got away
	-- What EON has ready for them (Habits.luau), if it has learned anything.
	shut: Habits.Way?, -- this way over the water is blocked
	locked: string?, -- this plug is not the first to come out
	-- Over the water by this way, or seen by the block on it. Gives back how many more
	-- guards that brings
	onRoad: ((way: Habits.Way, isSeen: boolean) -> number)?,
	-- On the wide map EON moves about (docs/EON_MOVES.md).
	small: number?, -- it is in this one of HidePlaces.LIST. `part` is the way there, or "NEAR"
	runs: number?, -- how often it has got away from there on this trip
	far: { index: number, seconds: number }?, -- its mast stands at that one of LIST (Tricks.luau)
	onRan: (() -> ())?, -- and once more. What follows is Sortie.follow
	isKnown: (() -> boolean)?, -- false while they have only a circle to go by
	middle: (() -> { x: number, z: number }?)?, -- of that circle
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
	mission: Mission.Mission?,
	riders: { Vector3 },
	road: EonReady.Road,
	clamp: Model?, -- on the plug that is locked
	hooks: Nest.Hooks,
	hasBegun: boolean, -- the mission runs: not before they know where they are
}

type Site = Sites.Site
-- What can take the core besides the roadster.
type Hauler = { root: BasePart, seated: () -> { Player }, isSunk: () -> boolean, spot: Vector3, isTruck: boolean }
type Place = "Stand" | "Ground" | "Hand" | "Car" | "Truck"
type Mood = "Chase" | "Latched" | "Above" | "Beside" | "Charge" | "Behind"
type Chaser = { drone: Hazards.Drone, mood: Mood, since: number, slot: number, joint: Weld?, nextAt: number, aim: Vector3, nearest: number, gun: Gun?, blowAt: number, mind: FlyRules.Mind }
-- `way`: how the car went when the line locked.
type Gun = { line: Beam, far: Attachment, mood: "Rest" | "Follow" | "Lock", way: Vector3 }
type Mark = { part: Part, at: Vector3, blowAt: number }
type Run = {
	id: number,
	site: Site,
	isAlone: boolean,
	hasLeft: boolean, -- somebody went
	case: Part,
	stand: Vector3, -- where the core is while it is in the machine
	prompt: ProximityPrompt,
	place: Place, -- "Truck" is the truck or one of the town's: `hauler`
	hauler: Hauler?,
	carrier: Player?,
	charge: ("near" | "far")?, -- EON has one under the bridge, and for whom: on the way out or back
	grip: Weld?,
	from: BasePart?, -- what it was just lifted off, so it does not go straight back
	fromAt: number,
	condition: number, -- 100 down to 0
	chasers: { Chaser },
	marks: { Mark },
	nextWave: number,
	outLeft: number, -- how many more may come on the way out
	dragUntil: number,
	isHopping: boolean,
	outAt: number, -- the next of those
	closeAt: number, -- the last near miss
	homeFor: number,
	emptyFor: number,
	safeAt: number, -- not delivered before this
	dryBank: HidePlaces.Bank?, -- where the core last was on land
	hunt: HuntState,
}

local TOP = -0.1
local HOME = Vector3.new(0, 0, 50)
local HOME_REACH = 26
local FAST = 60 -- studs a second, past the front door
local AWAY = 70
local REACH = 14 -- to lift the case
local PLUG_FAR = 70 -- a box further from the machine than this is no box of its
local LOAD_REACH = 11
local HEAVY = 0.62 -- how fast its carrier moves
local EMPTY_SECONDS = 5
local FETCH_SECONDS = 25 -- more, for whoever has just climbed out and walks to it
local WAVE_SECONDS = 7
local LEAK = 2.2 -- a second, for each drone hanging on
local CHARGE_REACH, CHARGE_FUSE = 10, 1.1
local RAM_REACH = 6.5
local CLOSE = 13 -- studs past the edge of a hit that still count as a near miss
local CLOSE_SPEED = 55 -- standing still there is nothing to it
local CLOSE_GAP = 0.8
local OUT_AFTER = 8 -- seconds on the road until they have seen the car
local CLEAR_OF = 210 -- this near to where they are going the hounds turn away
local ALONE_DAMAGE = 0.25
local GONE_SECONDS = 3 -- with nobody left out there a strike is over
local CHASERS_MOST = 5
local OPENS = 200 -- one of the others with people in it, this near to the place, has gone for it
local AT_SMALL = 110 -- nearer than this to a small place is there
local UNDER_ROOF = 8 -- how high the drones fly through the tunnel

local RED = Color3.fromRGB(255, 50, 30)
-- Where they hang on, from the chassis.
local SLOTS = { Vector3.new(-2, 3.4, -1.4), Vector3.new(2, 3.4, -1.4), Vector3.new(-2.6, 3, 2.6), Vector3.new(2.6, 3, 2.6) }

-- What the computer at home knows of it (Watch.luau).
export type Scene = {
	id: number,
	vehicle: BasePart,
	out: { [Player]: boolean }, -- who went
	place: Vector3?, -- the machine, once they know
	plugs: { string }, -- still in EON
	day: number,
	drones: { { model: Model, at: Vector3 } },
}

local Sortie = {
	-- Set by Watch.luau: where a drone at the first of these goes instead of after the
	-- second, if anything out there has it.
	lead = nil :: ((drone: Vector3, target: Vector3) -> Vector3?)?,
}

local round: Instance
local car: Car.Car
local sites: { Site } = {}
local nearSite: Site -- for a small place on this side of the water
local swarm: Folder
local signal: RemoteEvent
local random = Random.new()
local run: Run? = nil
local nextId = 0
local carWas = Vector3.zero
local vehicles: { River.Vehicle } = {}
local tellAt = 0 -- when the helicopter next hears how it stands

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

-- Whether they know where it is, or only have a circle.
local function isKnown(hunt: HuntState): boolean
	return hunt.options.isKnown == nil or hunt.options.isKnown()
end

-- At the place, or at least on its side of the water.
local function isAtPlace(current: Run, at: Vector3): boolean
	if current.hunt.options.small then
		return flat(at, current.hunt.nest.frame.Position) < AT_SMALL
	end
	return Sites.isIn(current.site.island, at)
end

-- Where a car starts again that has been lost near a small place: on the road by it.
local function roadBy(at: Vector3): CFrame
	local best, least = CFrame.new(HOME), math.huge
	for _, road in MapPlan.ROADS do
		local points = MapPlan.smooth(road.points, road.bend or 0, 20)
		for index = 2, #points do
			local a, b = points[index - 1], points[index]
			local spot = Vector3.new(b.x, TOP, b.z)
			local away = math.abs(flat(spot, at) - 60)
			if away < least and not MapPlan.isWater(a.x, a.z) and not MapPlan.isWater(b.x, b.z) and not MapPlan.isCovered(b.x, b.z) then
				best, least = CFrame.lookAt(spot, Vector3.new(2 * b.x - a.x, TOP, 2 * b.z - a.z)), away
			end
		end
	end
	return best
end

local function carrierOf(current: Run): BasePart?
	return if current.place == "Car" then carRoot() elseif current.place == "Truck" and current.hauler then current.hauler.root else nil
end

-- The truck and what stands in the town.
local function haulers(): { Hauler }
	local list: { Hauler } = {}
	local truckRoot = Truck.root()
	if truckRoot then
		local spot = Truck.CargoSpots and Truck.CargoSpots[2]
		table.insert(list, { root = truckRoot, seated = Truck.getSeated, isSunk = Truck.isSunk, spot = if spot then spot.Position else Vector3.new(0, 4, 6), isTruck = true })
	end
	for _, one in TownCars.all() do
		table.insert(list, { root = one.root(), seated = one.seated, isSunk = one.isSunk, spot = one.cargo, isTruck = false })
	end
	return list
end

-- The one of them that is out with somebody in it. The one with the core first.
local function hauling(current: Run): Hauler?
	local own = if current.place == "Truck" then current.hauler else nil
	if own and #own.seated() > 0 then
		return own
	end
	for _, one in haulers() do
		if #one.seated() > 0 and flat(one.root.Position, HOME) > AWAY then
			return one
		end
	end
	return nil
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

local function putAway(chaser: Chaser)
	if chaser.gun then
		chaser.gun.line:Destroy()
		chaser.gun.far:Destroy()
		chaser.gun = nil
		chaser.drone.model:SetAttribute("Aim", nil)
	end
end

-- THE CASE ---------------------------------------------------------------------

local function makeCase(): (Part, ProximityPrompt)
	local tall = 2.4
	local body = Instance.new("Part")
	body.Name = "SortieCase"
	body.Size = Vector3.new(2, tall, 2)
	body.Transparency = 1
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.Massless = true
	Props.fit(if Props.has("EonCore") then "EonCore" else "FuelCell", body, CFrame.new(0, -tall / 2, 0), RED)
	local light = Instance.new("PointLight")
	light.Color = RED
	light.Range = 24
	light.Brightness = 5
	light.Shadows = false
	light.Parent = body
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take the core"
	prompt.ObjectText = "EON"
	prompt.HoldDuration = 1
	-- Lifting the core ends the pulling, and it stands next to the last plug: only
	-- somebody who walked over to it is asked.
	prompt.MaxActivationDistance = 4.5
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = body
	-- Without a parent: the core is inside the machine until the first plug is out.
	return body, prompt
end

local function letGo(current: Run)
	if current.grip then
		current.grip:Destroy()
		current.grip = nil
	end
	if current.hauler then
		(current.hauler.root.Parent :: Instance):SetAttribute("Loaded", nil)
		current.hauler = nil
	end
	if current.carrier then
		current.carrier:SetAttribute("Burden", nil)
		current.carrier = nil
	end
	current.case.Anchored = true
end

local function setDown(current: Run, at: Vector3?)
	letGo(current)
	local spot = at or current.stand
	current.place = if at then "Ground" else "Stand"
	current.case.CFrame = CFrame.new(spot.X, TOP + current.case.Size.Y / 2, spot.Z)
end

-- Out of the carrier's hands, where they are. Over a pit it goes back to its stand.
-- On the wide map there is water in it, and it drifts to the foot of a ladder on the bank
-- it came from: it is no way to carry a case across.
local function drop(current: Run)
	local at = current.case.Position
	if Config.WideMap then
		local isDry = RiverRules.isOnBridge(at.X, at.Z)
		for _, site in sites do
			isDry = isDry or (site.bridge ~= nil and site.bridge.isUp and Sites.isIn({ site.bridge.lane }, at))
		end
		local isWet = MapPlan.isWater(at.X, at.Z) and not (at.Y > -1 and isDry)
		setDown(current, if isWet then River.shore(at, current.dryBank) elseif at.Y > -1 then at else nil)
		return
	end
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

-- One more plug: some left to pull, and the core still there. Nest.luau sees to the
-- guards and to the boxes.
local function mayPull(current: Run, hunt: HuntState): boolean
	if hunt.mission and not (hunt.hasBegun and hunt.mission.mayPull(#hunt.pulled)) then
		return false
	end
	return current.hasLeft and not hunt.isCut and #hunt.pulled < hunt.allowed
end

-- Or run with what is out. Once it has been lifted it can be picked up again
-- under fire.
local function mayTake(current: Run, hunt: HuntState): boolean
	local isFree = Nest.count(hunt.nest) == 0 or (hunt.mission ~= nil and hunt.mission.isQuiet())
	return current.hasLeft and #hunt.pulled > 0 and (hunt.isCut or isFree)
end

local function lift(current: Run, player: Player)
	local root, humanoid = rootOf(player)
	local torso = player.Character and (player.Character :: Model):FindFirstChild("UpperTorso")
	if run ~= current or current.place == "Hand" or (current.place == "Car" and car:isSunk()) or not root or not humanoid or humanoid.SeatPart then
		return
	end
	if not torso or not torso:IsA("BasePart") or (root.Position - current.case.Position).Magnitude > REACH then
		return
	end
	local vehicle = carrierOf(current)
	if vehicle and vehicle.AssemblyLinearVelocity.Magnitude > 4 then
		return
	end
	local hunt = current.hunt
	if not mayTake(current, hunt) then
		return
	end
	local from = carrierOf(current)
	for _, chaser in current.chasers do
		if chaser.joint then
			unlatch(chaser)
		end
	end
	letGo(current)
	current.from = from
	current.fromAt = os.clock()
	if not hunt.isCut then
		hunt.isCut = true
		Nest.blind(hunt.nest)
		if hunt.mission then
			hunt.mission.cut()
		end
	end
	Hands.load(player, "EON'S CORE", function()
		if current.carrier == player then
			drop(current)
		end
	end)
	current.place = "Hand"
	current.carrier = player
	player:SetAttribute("Burden", HEAVY)
	hold(current, torso, CFrame.new(0, -0.1, -1.9))
end

local function load(current: Run, place: Place, target: BasePart, hauler: Hauler?)
	letGo(current)
	current.place = place
	local tall = current.case.Size.Y / 2
	local offset = Vector3.new(0, 1.75 + tall, 5.4)
	if hauler then
		current.hauler = hauler
		offset = hauler.spot + Vector3.new(0, tall, 0);
		(target.Parent :: Instance):SetAttribute("Loaded", true)
	end
	hold(current, target, CFrame.new(offset))
	current.homeFor = 0
	if current.nextWave == math.huge then
		current.nextWave = os.clock() + 1 + (if current.hunt.mission then current.hunt.mission.headStart() else 0)
	end
end

-- THE PURSUIT -------------------------------------------------------------------

local MARKED_SECONDS = 1 -- the help it stands for comes with the next step (Hunt.luau)
local markedAt = -math.huge
local function kill(current: Run, chaser: Chaser)
	local at = table.find(current.chasers, chaser)
	if at then
		table.remove(current.chasers, at)
	end
	if chaser.joint then
		unlatch(chaser)
	end
	putAway(chaser)
	Hazards.dropDrone(chaser.drone) -- also takes it off the list to shoot at
	-- Not solid until the car is out from under it.
	local body = chaser.drone.body
	body.CanCollide = false
	task.delay(0.5, function()
		body.CanCollide = true
	end)
end

-- They turn away: nothing is left of what was after the car.
local function callOff(current: Run)
	for _, chaser in table.clone(current.chasers) do
		if chaser.joint then
			unlatch(chaser)
		end
		putAway(chaser)
		Sidearm.drop(chaser.drone.model)
		chaser.drone.model:Destroy()
	end
	table.clear(current.chasers)
	for _, mark in current.marks do
		mark.part:Destroy()
	end
	table.clear(current.marks)
end

-- Shot (Sidearm.luau).
local function hit(current: Run, chaser: Chaser, player: Player)
	Credits.add(player, "Swat", 1)
	local drone = chaser.drone
	drone.hits += 1
	local needed = if current.site.mode ~= "Swarm" or current.isAlone then 4 else 6
	if drone.hits >= needed or Upgrades.has("Shock") then
		drone.model:SetAttribute("Hits", 2)
		kill(current, chaser)
		for _, other in current.chasers do
			if other.mood ~= "Latched" and other.mood ~= "Charge" and FlyRules.saw(other.mind, os.clock(), random) then
				other.nextAt = math.max(other.nextAt, os.clock() + FlyRules.BACKS)
			end
		end
		if current.hunt.mission then
			current.hunt.mission.downed()
		end
	else
		drone.model:SetAttribute("Hits", drone.hits / needed)
		drone.model:SetAttribute("Health", 1 - drone.hits / needed)
		FlyRules.struck(chaser.mind, os.clock(), random)
		if chaser.joint then
			unlatch(chaser)
		end
	end
end

local function makeGun(body: BasePart): Gun
	local eye = Instance.new("Attachment")
	eye.Position = Vector3.new(0, -0.1, -0.9)
	eye.Parent = body
	local far = Instance.new("Attachment")
	far.Parent = Workspace.Terrain
	local line = Instance.new("Beam")
	line.Attachment0 = eye
	line.Attachment1 = far
	line.FaceCamera = true
	line.LightEmission = 1
	line.LightInfluence = 0
	line.Segments = 1
	line.Color = ColorSequence.new(RED)
	line.Enabled = false
	line.Parent = body
	return { line = line, far = far, mood = "Rest", way = Vector3.zero }
end

-- `wanted` is what it does, where that is not up to the road.
local function launch(current: Run, target: BasePart, wanted: Sites.Mode?)
	local taken: { [number]: boolean } = {}
	for _, chaser in current.chasers do
		taken[chaser.slot] = true
	end
	local slot = 1
	while taken[slot] do
		slot += 1
	end
	local turn = random:NextNumber(0, math.pi * 2)
	local mode: CarHurt.Kind = wanted or (if current.place == "Truck" then current.site.mode else CarHurt.kind(current.site.mode, slot))
	local drone = Hazards.makeDrone(target.Position + Vector3.new(math.cos(turn) * 75, 26, math.sin(turn) * 75), swarm, mode)
	drone.align.MaxVelocity = 140
	drone.align.Responsiveness = 28
	local chaser: Chaser = {
		drone = drone,
		mood = if mode == "Swarm" then "Chase" elseif mode == "Bombs" then "Above" elseif mode == "Guns" then "Behind" else "Beside",
		since = os.clock(),
		slot = slot,
		joint = nil,
		nextAt = os.clock() + 2 + slot,
		aim = Vector3.zero,
		nearest = math.huge,
		gun = if mode == "Guns" then makeGun(drone.body) else nil,
		blowAt = math.huge,
		mind = FlyRules.new(random),
	}
	drone.model:SetAttribute("Kind", mode) -- what it is up to, for whoever looks at it
	table.insert(current.chasers, chaser)
	Sidearm.track(drone.model, drone.body, function(player: Player)
		if run == current and table.find(current.chasers, chaser) then
			hit(current, chaser, player)
		end
	end)
end

-- What hits the car takes from its hull first, and from the core only once that is gone.
local function hurt(current: Run, amount: number, at: Vector3)
	if current.isAlone then
		amount *= CarHurt.ALONE
	end
	if current.place ~= "Truck" then
		local wasBroken = CarDamage.isBroken()
		amount = CarDamage.hit(amount, at)
		if not wasBroken and CarDamage.isBroken() then
			signal:FireAllClients("Broken", at)
			-- Time to get out and mend it.
			current.nextWave = math.max(current.nextWave, os.clock() + CarHurt.BREATHER)
			for _, chaser in current.chasers do
				chaser.nextAt = math.max(chaser.nextAt, os.clock() + CarHurt.BREATHER / 2)
			end
		end
	else
		amount *= 0.5
		if current.hauler then
			VehicleHull.hit(current.hauler.root.Parent :: Instance, amount)
		end
	end
	if current.place == "Car" or current.place == "Truck" then
		current.condition = math.max(0, current.condition - amount)
	end
	current.dragUntil = os.clock() + 0.8
	signal:FireAllClients("Hit", at)
end

-- It was close. Only for the car: the truck has no tank to fill.
local function nearMiss(current: Run, target: BasePart)
	local clock = os.clock()
	if (current.place ~= "Car" and current.place ~= "Stand") or clock - current.closeAt < CLOSE_GAP then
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

local function fuse(current: Run): number
	return if current.isAlone then CarHurt.FUSE_ALONE else CarHurt.FUSE
end

-- It hangs behind the car and shoots along the way that the car was going.
local function stepGun(current: Run, chaser: Chaser, target: BasePart)
	local gun = chaser.gun :: Gun
	local clock = os.clock()
	local model, body = chaser.drone.model, chaser.drone.body
	local here = target.Position
	local speed = target.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local back = if speed.Magnitude > 12 then -speed.Unit else -(target.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local side = Vector3.new(-back.Z, 0, back.X) * (if chaser.slot % 2 == 0 then 9 else -9)
	local spot = Vector3.new(here.X, math.min(here.Y, 8), here.Z) + back * 30 + side + Vector3.new(0, 9, 0)
	chaser.drone.align.Position = spot + speed * 0.12 + FlyRules.sway(chaser.mind, clock)
	local function setLine(mood: "Rest" | "Follow" | "Lock")
		gun.mood = mood
		chaser.since = clock
		gun.line.Enabled = mood ~= "Rest"
		gun.line.Width0, gun.line.Width1 = if mood == "Lock" then 0.34 else 0.1, if mood == "Lock" then 0.34 else 0.16
		gun.line.Transparency = NumberSequence.new(if mood == "Lock" then 0 else 0.35)
		-- The client reads Target when Aim changes (client/SortieHud.luau).
		model:SetAttribute("Target", if mood ~= "Rest" then car.model:GetAttribute("DriverId") else nil)
		model:SetAttribute("Aim", if mood == "Rest" then nil else mood)
	end
	if gun.mood == "Rest" then
		if (body.Position - spot).Magnitude > 22 then
			chaser.nextAt = math.max(chaser.nextAt, clock + 0.6)
		elseif clock >= chaser.nextAt then
			setLine("Follow")
		end
	elseif gun.mood == "Follow" then
		gun.far.WorldPosition = here
		if clock - chaser.since >= CarHurt.FOLLOW then
			chaser.aim, gun.way = here, speed
			setLine("Lock")
		end
	else
		local since = clock - chaser.since
		gun.far.WorldPosition = chaser.aim + gun.way * math.min(since, CarHurt.LOCK)
		if since >= CarHurt.LOCK then
			model:SetAttribute("Aim", "Fire")
			local isHit = CarHurt.isHit(chaser.aim.X, chaser.aim.Z, gun.way.X, gun.way.Z, here.X, here.Z) and here.Y < 8
			setLine("Rest")
			chaser.nextAt = clock + FlyRules.wait(chaser.mind, CarHurt.REST * (if current.isAlone then 1.3 else 1), random)
			signal:FireAllClients("Tracer", body.Position, gun.far.WorldPosition)
			if isHit then
				hurt(current, CarHurt.SHOT, here)
			else
				nearMiss(current, target)
			end
		end
	end
end

local function stepChaser(current: Run, chaser: Chaser, target: BasePart, dt: number)
	local clock = os.clock()
	local body = chaser.drone.body
	local align = chaser.drone.align
	local here, speed = target.Position, target.AssemblyLinearVelocity
	local extra = if current.place == "Truck" then Vector3.new(0, 5.5, 0) else Vector3.zero

	local led = if Sortie.lead and chaser.mood ~= "Latched" then Sortie.lead(body.Position, here) else nil
	if led then
		if chaser.mood == "Charge" then
			backBeside(chaser)
		end
		if chaser.gun then
			chaser.gun.mood = "Rest"
			chaser.gun.line.Enabled = false
			chaser.drone.model:SetAttribute("Target", nil)
			chaser.drone.model:SetAttribute("Aim", nil)
		end
		chaser.since = clock
		chaser.nextAt = math.max(chaser.nextAt, clock + 1)
		align.Position = led
		return
	end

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
		if current.place == "Truck" then
			-- That cannot be rolled. They only gnaw at it.
			current.condition = math.max(0, current.condition - LEAK * dt * 0.5)
		elseif clock >= chaser.blowAt then
			blast(body.Position)
			hurt(current, CarHurt.MAGNET, here)
			kill(current, chaser)
		else
			chaser.drone.model:SetAttribute("Blink", math.round(CarHurt.blink(chaser.blowAt - clock, fuse(current)) * 2) / 2)
		end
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
			chaser.blowAt = clock + fuse(current)
			signal:FireAllClients("Latch", here)
		end
	elseif chaser.mood == "Above" then
		local side = if chaser.slot % 2 == 0 then 7 else -7
		align.Position = here + speed * 0.5 + Vector3.new(side, 17, 0) + FlyRules.sway(chaser.mind, clock)
		if clock >= chaser.nextAt and flat(body.Position, here) < 45 then
			chaser.nextAt = clock + FlyRules.wait(chaser.mind, if current.isAlone then 3.4 else 2.3, random)
			local at = here + speed * CHARGE_FUSE
			at = Vector3.new(at.X, TOP + 0.12, at.Z)
			if not Sites.isIn(current.site.pits, at) and not isUnderRoof(at) then
				dropCharge(current, at)
			end
		end
	elseif chaser.mood == "Behind" then
		stepGun(current, chaser, target)
	elseif chaser.mood == "Beside" then
		local side = if chaser.slot % 2 == 0 then 15 else -15
		local spot = target.CFrame:PointToWorldSpace(Vector3.new(side, 5, -3))
		align.Position = spot + speed * 0.15 + FlyRules.sway(chaser.mind, clock)
		if (body.Position - spot).Magnitude > 20 then
			chaser.nextAt = math.max(chaser.nextAt, clock + (if current.isAlone then 2.6 else 1.7))
		elseif clock >= chaser.nextAt then
			-- Straight at where it will be. A change of speed or a hop beats it.
			chaser.mood = "Charge"
			chaser.since = clock
			chaser.nearest = math.huge
			chaser.aim = here + speed * 0.7 + extra * 0.5
			if FlyRules.feints(chaser.mind, random) then
				chaser.aim += Vector3.new(0, FlyRules.LUFT, 0)
			end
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
			hurt(current, CarHurt.RAM, here)
			kill(current, chaser)
		elseif clock - chaser.since > 1.2 then
			if chaser.nearest < RAM_REACH + CLOSE then
				nearMiss(current, target)
			end
			backBeside(chaser)
			chaser.slot = if chaser.slot % 2 == 0 then chaser.slot - 1 else chaser.slot + 1
			chaser.nextAt = clock + (if chaser.mind.hasFeinted then FlyRules.FEINT_REST else FlyRules.wait(chaser.mind, 2, random))
		end
	end
end

-- Those in the air, and the charges on the ground.
local function stepChasers(current: Run, target: BasePart, dt: number)
	local clock = os.clock()
	-- Over it goes, and off they fly.
	if current.place ~= "Truck" and target.CFrame.UpVector.Y < CarHurt.OVER then
		local count = 0
		for _, chaser in table.clone(current.chasers) do
			if chaser.mood == "Latched" then
				count += 1
				kill(current, chaser)
			end
		end
		if count > 0 then
			signal:FireAllClients("Rolled", target.Position)
			car.model:SetAttribute("Close", ((car.model:GetAttribute("Close") or 0) :: number) + 1)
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
				hurt(current, CarHurt.CHARGE, mark.at)
			elseif flat(target.Position, mark.at) < CHARGE_REACH + CLOSE then
				nearMiss(current, target)
			end
		end
	end
end

local function stepPursuit(current: Run, target: BasePart, dt: number)
	local clock = os.clock()
	local most = Helicopter.share(math.min(current.hunt.options.chasers(), CHASERS_MOST))
	-- No new ones under a roof: they would start inside the hill.
	if clock >= current.nextWave and not isUnderRoof(target.Position) then
		current.nextWave = clock + WAVE_SECONDS
		for _ = #current.chasers + 1, most do
			launch(current, target)
		end
	end
	stepChasers(current, target, dt)

	-- The truck cannot roll. A bump shakes one off.
	if current.place == "Truck" then
		local isUp = target.Position.Y > 7
		if isUp and not current.isHopping then
			for _, chaser in table.clone(current.chasers) do
				if chaser.mood == "Latched" then
					kill(current, chaser)
					break
				end
			end
		end
		current.isHopping = isUp
	end
end

-- On the way out, before there is anything on the car: a few see it and come after it.
-- They leave it alone where it is going, there are others there.
local function stepHounds(current: Run, chassis: BasePart)
	local clock = os.clock()
	local hunt = current.hunt
	local isOn = current.hasLeft and #car:getSeated() > 0 and hunt.options.hounds ~= nil and #hunt.pulled == 0
	local isThere = isKnown(hunt) and flat(chassis.Position, hunt.nest.frame.Position) < CLEAR_OF
	if not isOn or isThere or flat(chassis.Position, HOME) < AWAY then
		if current.outAt ~= math.huge and #current.chasers > 0 and (isThere or not isOn) then
			callOff(current)
		end
		current.outAt = if isThere then math.huge else clock + OUT_AFTER
		return
	end
	if current.outAt == math.huge then
		-- It has moved on, or they have turned round: on the road again.
		current.outAt = clock + OUT_AFTER
	end
	if current.outLeft > 0 and clock >= current.outAt and not Helicopter.isUp() and not isUnderRoof(chassis.Position) then
		current.outLeft -= 1
		current.outAt = clock + WAVE_SECONDS
		launch(current, chassis)
	end
end

-- Everybody who is away from the base, on foot or not, and every vehicle with somebody in it
-- but that one: the helicopter is after all of them.
local function wanderers(but: BasePart?): ({ [Player]: boolean }, { Helicopter.Ride })
	local out: { [Player]: boolean } = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and flat(root.Position, HOME) > AWAY then
			out[player] = true
		end
	end
	local more: { Helicopter.Ride } = {}
	local ease = if #Players:GetPlayers() <= 1 then CarHurt.ALONE else 1
	local function add(root: BasePart, hit: (amount: number, at: Vector3) -> ())
		if root ~= but and flat(root.Position, HOME) > AWAY then
			table.insert(more, {
				root = root,
				hurt = function(amount: number, at: Vector3)
					hit(amount * ease, at)
					signal:FireAllClients("Hit", at)
				end,
			})
		end
	end
	if #car:getSeated() > 0 and not car:isSunk() then
		add(carRoot(), function(amount: number, at: Vector3)
			CarDamage.hit(amount, at)
		end)
	end
	for _, one in haulers() do
		if #one.seated() > 0 and not one.isSunk() then
			add(one.root, function(amount: number)
				VehicleHull.hit(one.root.Parent :: Instance, amount)
			end)
		end
	end
	return out, more
end

-- What it goes by all day long, strike or no strike. Nil with everybody at home.
function Sortie.roaming(): Helicopter.Info?
	local out, more = wanderers(nil)
	if next(out) == nil then
		return nil
	end
	local first = more[1]
	local isCar = first ~= nil and first.root == carRoot()
	return {
		isOn = true,
		isRoaming = true,
		isHomeward = true,
		isAlone = #Players:GetPlayers() <= 1,
		isBroken = first ~= nil and (if isCar then CarDamage.isBroken() else VehicleHull.isBroken(first.root.Parent :: Instance)),
		vehicle = if first then first.root else nil,
		more = table.move(more, 2, #more, 1, {}),
		out = out,
		place = nil,
		hurt = if first then first.hurt else function() end,
		near = function()
			if isCar then
				car.model:SetAttribute("Close", ((car.model:GetAttribute("Close") or 0) :: number) + 1)
			end
		end,
		jam = function()
			if isCar then
				CarDamage.jam(HeliRules.JAM_SECONDS)
			end
		end,
		shot = function(player: Player)
			signal:FireClient(player, "Shot")
		end,
	}
end

-- EON's walkers on the road for whoever is out driving with no strike on. Ten times a second.
function Sortie.prowl(number: number)
	if run or not Config.WideMap then
		return
	end
	local info = Sortie.roaming()
	local vehicle = info and info.vehicle
	if not info or not vehicle or info.isBroken then
		return
	end
	local riders = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		if seat and seat:IsDescendantOf(vehicle.Parent :: Instance) then
			table.insert(riders, player)
		end
	end
	RoadWalkers.roam(number, { car = vehicle, riders = riders, isHomeward = true, hurt = info.hurt, near = info.near })
end

-- What the helicopter goes by on a strike (Helicopter.luau). It sees to itself.
local function tellHelicopter(current: Run)
	local other = if #car:getSeated() == 0 then hauling(current) else nil
	local vehicle = if #car:getSeated() > 0 then carRoot() elseif other then other.root else nil
	local out, more = wanderers(vehicle)
	Helicopter.tell({
		jam = function()
			if not other then
				CarDamage.jam(HeliRules.JAM_SECONDS)
			end
		end,
		isOn = current.hasLeft,
		isHomeward = current.place ~= "Stand",
		isAlone = current.isAlone,
		isBroken = if other then VehicleHull.isBroken(other.root.Parent :: Instance) else CarDamage.isBroken(),
		vehicle = vehicle,
		more = more,
		out = out,
		place = if isKnown(current.hunt) then current.hunt.nest.frame.Position else nil,
		hurt = function(amount: number, at: Vector3)
			if other and not (current.place == "Truck" and current.hauler and current.hauler.root == other.root) then
				-- Only what they sit in: the core is somewhere else.
				VehicleHull.hit(other.root.Parent :: Instance, amount * (if current.isAlone then CarHurt.ALONE else 1))
				signal:FireAllClients("Hit", at)
			else
				hurt(current, amount, at)
			end
		end,
		near = function()
			if not other then
				nearMiss(current, carRoot())
			end
		end,
		shot = function(player: Player)
			signal:FireClient(player, "Shot")
		end,
	})
end

-- What EON has along the road (RoadTraps.luau): for the roadster, or one of the town's with
-- somebody in it. It never bothers the truck.
local function tellRoad(current: Run)
	local riders = car:getSeated()
	local root = if #riders > 0 and current.place ~= "Truck" and not CarDamage.isBroken() then carRoot() else nil
	if #riders == 0 then
		local other = hauling(current)
		if other and not other.isTruck and not VehicleHull.isBroken(other.root.Parent :: Instance) then
			root, riders = other.root, other.seated()
		end
	end
	local road: RoadTraps.Info = {
		car = if current.hasLeft then root else nil,
		riders = riders,
		isHomeward = current.place ~= "Stand",
		isChased = #current.chasers > 0,
		hurt = function(amount: number, at: Vector3)
			if root and root ~= carRoot() and not (current.place == "Truck" and current.hauler and current.hauler.root == root) then
				VehicleHull.hit(root.Parent :: Instance, amount * (if current.isAlone then CarHurt.ALONE else 1))
				signal:FireAllClients("Hit", at)
			else
				hurt(current, amount, at)
			end
		end,
		near = function()
			if root == carRoot() then
				nearMiss(current, carRoot())
			end
		end,
		drop = function(at: Vector3, reach: number)
			for _, chaser in table.clone(current.chasers) do
				if flat(chaser.drone.body.Position, at) < reach then
					kill(current, chaser)
				end
			end
		end,
	}
	RoadTraps.tell(road)
	RoadWalkers.tell(road)
end

-- The same with no strike on, for HuntChase in Studio.
local function practiceChase(): Helicopter.Info?
	if #car:getSeated() == 0 then
		return nil
	end
	local function hit(amount: number, at: Vector3)
		CarDamage.hit(amount * CarHurt.ALONE, at)
		signal:FireAllClients("Hit", at)
	end
	local function near()
		car.model:SetAttribute("Close", ((car.model:GetAttribute("Close") or 0) :: number) + 1)
	end
	local road: RoadTraps.Info = {
		car = carRoot(),
		riders = car:getSeated(),
		isHomeward = false,
		isChased = true,
		hurt = hit,
		near = near,
		drop = function() end,
	}
	RoadTraps.tell(road)
	RoadWalkers.tell(road)
	return {
		isOn = true,
		isHomeward = true,
		isAlone = #Players:GetPlayers() <= 1,
		isBroken = CarDamage.isBroken(),
		vehicle = carRoot(),
		out = {},
		place = nil,
		hurt = hit,
		near = near,
		jam = function()
			CarDamage.jam(HeliRules.JAM_SECONDS)
		end,
		shot = function() end,
	}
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
	local isLost = isAtSite and not isKnown(hunt)
	local view = if hunt.mission and hunt.hasBegun and not isLost then hunt.mission.view() else nil
	if isAtSite then
		-- It may have been dropped on the way, on either side.
		isWrongSide = Sites.isIn(site.island, at) ~= isFar
		if #hunt.pulled == 0 then
			at = hunt.nest.frame.Position
			if view and view.at and view.kind == "Convoy" then
				at = Vector3.new(view.at.x, view.at.y, view.at.z)
			end
		end
	end
	local over = site
	if Config.WideMap then
		-- The west bank is one piece, and so is this side.
		local here = carRoot().Position
		local bank = HidePlaces.bank(here.X, here.Z)
		isWrongSide = bank ~= HidePlaces.bank(at.X, at.Z)
		isFar = bank ~= "Near"
		for _, other in sites do
			if isFar and other ~= site and Sites.isIn(other.island, here) then
				over = other
			end
		end
	end
	local shut = if isLost then nil else hunt.road.shut
	local ramp: Vector3? = nil
	if isWrongSide and not isLost and over.part ~= "NEAR" then
		ramp = (if isFar then over.farRamp else over.nearRamp).spot
		if shut == "JUMP" then
			local bridge = RoadBlocks.SPOTS[over.part].ROUND
			local mouth = if isFar then bridge.far else bridge.near
			ramp = Vector3.new(mouth.x, 4, mouth.z)
		end
	end
	if isLost then
		local middle = if hunt.options.middle then hunt.options.middle() else nil
		at = if middle then Vector3.new(middle.x, 0, middle.z) else HOME
	end
	local latched, blowsIn = 0, math.huge
	for _, chaser in current.chasers do
		if chaser.mood == "Latched" then
			latched += 1
			blowsIn = math.min(blowsIn, chaser.blowAt - os.clock())
		end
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
	local fight, box, isFree = Nest.fighting(hunt.nest)
	local text = HttpService:JSONEncode({
		id = current.id,
		part = if isLost then "NEAR" else site.part,
		mode = if isLost then nil else site.mode,
		isLost = if isLost then true else nil,
		stage = if isAtSite then "Fetch" elseif current.place == "Hand" then "Carry" else "Home",
		condition = math.ceil(current.condition),
		at = vector(at),
		ramp = if ramp then vector(ramp) else nil,
		shut = shut,
		riders = riders,
		carrier = if current.carrier then current.carrier.UserId else 0,
		place = current.place,
		drones = #current.chasers,
		latched = latched,
		blowsIn = if latched > 0 and current.place ~= "Truck" then math.max(0, math.ceil(blowsIn)) else nil,
		hasLeft = current.hasLeft,
		guards = (Nest.count(hunt.nest)),
		allowed = hunt.allowed,
		pulled = #hunt.pulled,
		mission = view,
		fight = fight,
		isFree = if isFree then true else nil,
		box = if box then vector(box) else nil,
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
			putAway(chaser)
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
	for _, site in sites do
		if site.bridge then
			Sites.setBridge(site.bridge, true)
		end
	end
	if current.hunt.mission then
		current.hunt.mission.close()
	end
	EonReady.close(current.hunt.road)
	Nest.close(current.hunt.nest)
end

-- Called off. Nobody is told.
local function finish()
	local current = run
	if current then
		clear(current, false, false)
		publish()
	end
end

-- The car goes back to the side it jumped from.
local function putBack(site: Site)
	local current = run
	if current and current.site == site and current.hunt.options.small and (site == nearSite or site.side == "far") then
		car:placeAt(roadBy(current.hunt.nest.frame.Position))
	else
		car:placeAt(if site.side == "far" then site.far else site.near)
	end
	if current and current.site == site then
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

-- And whoever is on foot over there. `out`: those who went, wherever that is.
local function recallPeople(out: { [Player]: boolean }?)
	for index, player in Players:GetPlayers() do
		local root, humanoid = rootOf(player)
		if not root or not humanoid or humanoid.SeatPart then
			continue
		end
		local isLeft = out ~= nil and out[player] == true and flat(root.Position, HOME) > AWAY
		for _, site in sites do
			isLeft = isLeft or Sites.isIn(site.island, root.Position) or Sites.isIn(site.pits, root.Position)
		end
		if isLeft then
			(player.Character :: Model):PivotTo(CFrame.new((index - 4) * 3, 3.2, 46))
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
		if not isAtPlace(current, carRoot().Position) then
			recallPeople(if hunt.options.small then hunt.out else nil)
		end
		hunt.options.onHome()
	else
		hunt.options.onLost()
	end
end

local function arrive(current: Run)
	settle(current, current.hunt, true)
end

local function takePlug(current: Run, hunt: HuntState, plug: string, player: Player)
	local root, humanoid = rootOf(player)
	if run ~= current or not mayPull(current, hunt) or table.find(hunt.pulled, plug) or not root or not humanoid or humanoid.SeatPart then
		return
	end
	if flat(root.Position, hunt.nest.frame.Position) > PLUG_FAR or not hunt.options.onPull(plug, player) or run ~= current then
		return
	end
	table.insert(hunt.pulled, plug)
	Nest.pull(hunt.nest, plug)
	if hunt.clamp then
		hunt.clamp:Destroy()
		hunt.clamp = nil
		hunt.nest.model:SetAttribute("Locked", nil)
	end
	current.case.Parent = swarm.Parent
	if hunt.mission then
		hunt.mission.pulled(#hunt.pulled)
	elseif #hunt.pulled < hunt.allowed then
		Nest.send(hunt.nest, hunt.options.wakes(), NestRules.MORE_AFTER)
	end
end

-- The mission starts once they know where they are.
local function begin(hunt: HuntState)
	if hunt.mission and not hunt.hasBegun and isKnown(hunt) then
		hunt.hasBegun = true
		hunt.mission.leave()
	end
end

-- Somebody in one of the others, or on foot, is nearly there. In the roadster it is enough
-- to leave: the others are driven about for fun as well.
local function isBesidePlace(current: Run): boolean
	local at = current.hunt.nest.frame.Position
	for _, one in haulers() do
		if #one.seated() > 0 and flat(one.root.Position, HOME) > AWAY and (flat(one.root.Position, at) < OPENS or isAtPlace(current, one.root.Position)) then
			return true
		end
	end
	return false
end

local function leave(current: Run, hunt: HuntState, isBy: boolean)
	local clock = os.clock()
	-- Somebody who was already driving about when this opened has not left for it.
	if clock < hunt.askAt or not (hunt.isArmed or isBy or isAtPlace(current, carRoot().Position)) then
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
	current.outLeft = if hunt.options.hounds then hunt.options.hounds() else 0
	current.outAt = clock + OUT_AFTER
	current.isAlone = #Players:GetPlayers() <= 1
	if Config.WideMap then
		tellAt = 0
		local sky = if hunt.options.sky then hunt.options.sky() else nil
		local number, trip = if sky then sky.number else 1, Helicopter.leave(sky)
		RoadTraps.leave(number, trip)
		RoadWalkers.leave(number, trip)
	end
	hunt.allowed = hunt.options.allowed()
	hunt.goneFor = 0
	Nest.allow(hunt.nest, hunt.allowed)
	hunt.nest.fury = if hunt.options.fury then hunt.options.fury() else 0
	if hunt.mission then
		hunt.hasBegun = false
		begin(hunt)
	else
		Nest.send(hunt.nest, hunt.options.guards(), 0)
	end
end

local function stepHunt(current: Run, hunt: HuntState, dt: number)
	if not current.hasLeft then
		return
	end
	for _, player in car:getSeated() do
		local root = rootOf(player)
		if root and isFarOff(root.Position) then
			hunt.out[player] = true
		end
	end
	if current.carrier then
		hunt.out[current.carrier] = true
	end
	for _, one in haulers() do
		if flat(one.root.Position, HOME) > AWAY or one.root == carrierOf(current) then
			for _, player in one.seated() do
				hunt.out[player] = true
			end
		end
	end
	-- However they got there.
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and isFarOff(root.Position) and isAtPlace(current, root.Position) then
			hunt.out[player] = true
		end
	end
	local people: { Nest.Person } = {}
	local seated: { Nest.Person } = {}
	local isAnyoneOut, isThere = false, false
	table.clear(hunt.riders)
	for player in hunt.out do
		local root, humanoid = rootOf(player)
		if not root or not humanoid then
			hunt.out[player] = nil -- back at base, if at all
			continue
		end
		isAnyoneOut = isAnyoneOut or isFarOff(root.Position)
		if isAtPlace(current, root.Position) then
			isThere = true
			if not hunt.mission then
				Nest.wake(hunt.nest)
			end
		end
		if not humanoid.SeatPart then
			table.insert(people, { player = player, root = root, humanoid = humanoid })
		else
			table.insert(hunt.riders, root.Position)
			if Ride.of(humanoid) then
				table.insert(seated, { player = player, root = root, humanoid = humanoid })
			end
		end
	end
	begin(hunt)
	if hunt.mission and hunt.hasBegun then
		hunt.mission.step(dt, { people = people, riders = hunt.riders, isThere = isThere })
		if run ~= current then
			return
		end
	end
	-- A convoy has its boxes on board until it stands.
	Nest.offer(hunt.nest, mayPull(current, hunt), hunt.mission ~= nil and hunt.mission.isQuiet(), hunt.options.mission == "Convoy" and not mayPull(current, hunt))
	Nest.step(hunt.nest, dt, people, #Players:GetPlayers(), seated)
	if run ~= current then
		return
	end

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
	EonReady.rest(hunt.road)
	Nest.calm(hunt.nest)
	if hunt.mission then
		callOff(current)
		hunt.mission.calm()
	end
	Nest.allow(hunt.nest, 0)
	Nest.offer(hunt.nest, false)
	recallCar(isCarOut)
	publish()
	hunt.options.onHome()
end

local function stepCase(current: Run)
	local clock = os.clock()
	local player = current.carrier
	-- It can change hands from one of them to another that stands next to it.
	local under = carrierOf(current)
	local isStill = under ~= nil and under.AssemblyLinearVelocity.Magnitude < 4 and not (if current.hauler then current.hauler.isSunk() else car:isSunk())
	local isBeside = false
	if under and isStill then
		isBeside = current.place == "Truck" and flat(carRoot().Position, under.Position) < 40
		for _, one in haulers() do
			isBeside = isBeside or (one.root ~= under and flat(one.root.Position, under.Position) < 40)
		end
	end
	local isLoose = current.place == "Stand" or current.place == "Ground"
	isLoose = isLoose and mayTake(current, current.hunt)
	current.prompt.Enabled = isLoose or isBeside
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
	if Config.WideMap then
		if River.isIn(root.Position) then
			drop(current)
			return
		elseif not MapPlan.isWater(root.Position.X, root.Position.Z) then
			current.dryBank = HidePlaces.bank(root.Position.X, root.Position.Z)
		end
	end
	local function mayLoad(target: BasePart): boolean
		return target.AssemblyLinearVelocity.Magnitude < 8 and (current.from ~= target or clock - current.fromAt > 5)
	end
	local chassis = carRoot()
	if mayLoad(chassis) and not car:isSunk() and (root.Position - chassis.Position).Magnitude < LOAD_REACH then
		load(current, "Car", chassis)
		return
	end
	for _, one in haulers() do
		local tail = one.root.CFrame:PointToWorldSpace(one.spot)
		if mayLoad(one.root) and not one.isSunk() and (root.Position - tail).Magnitude < LOAD_REACH then
			if one.isTruck then
				Truck.setDoor("Tailgate", true)
			end
			load(current, "Truck", one.root, one)
			return
		end
	end
end

-- Neither a car, the truck nor anybody within that far.
local function isFree(at: Vector3, room: number): boolean
	if flat(carRoot().Position, at) < room then
		return false
	end
	for _, one in haulers() do
		if flat(one.root.Position, at) < room then
			return false
		end
	end
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and flat(root.Position, at) < room / 2 then
			return false
		end
	end
	return true
end

local function stepRun(current: Run, dt: number)
	local clock = os.clock()
	local chassis = carRoot()
	local isAway = flat(chassis.Position, HOME) > AWAY
	local hunt = current.hunt
	hunt.isArmed = hunt.isArmed or not isAway
	local isBy = not current.hasLeft and isBesidePlace(current)
	if not current.hasLeft and (isBy or (isAway and isRidden())) then
		leave(current, hunt, isBy)
		if run ~= current then
			return
		end
	end

	local way, isSeen = EonReady.step(hunt.road, chassis.Position, current.hasLeft and isRidden(), Sites.isIn(current.site.island, chassis.Position), isFree)
	if way and hunt.options.onRoad then
		local more = hunt.options.onRoad(way, isSeen)
		if hunt.mission then
			-- Before it has begun, `guards` counts them already.
			if hunt.hasBegun then
				hunt.mission.posted(more, isSeen)
			end
		else
			Nest.send(hunt.nest, more, 0)
		end
	end

	-- Left somewhere by itself: home it goes, without the case.
	local isEmpty = isAway and not isRidden() and not car:isSunk()
	if isEmpty then
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			if root and ((root.Position - chassis.Position).Magnitude < 60 or isAtPlace(current, root.Position)) then
				isEmpty = false
				break
			end
		end
	end
	-- Under 0 it has just been washed up, and they are on their way to it.
	current.emptyFor = if isEmpty or current.emptyFor < 0 then current.emptyFor + dt else 0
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
	stepHunt(current, hunt, dt)
	if run ~= current then
		return
	end
	if Config.WideMap and clock >= tellAt then
		tellAt = clock + 0.1
		tellHelicopter(current)
		tellRoad(current)
	end
	local vehicle = carrierOf(current)
	-- Nothing can be done to it in the river. They wait overhead until it is out.
	local isSunk = if current.hauler then current.hauler.isSunk() else car:isSunk()
	if current.place == "Stand" and Config.WideMap and not isSunk then
		stepHounds(current, chassis)
	end
	-- In Studio, on Workspace while it runs: HuntDrone = "Bombs", "Guns", "Swarm" or "Ram".
	local wanted = if RunService:IsStudio() then Workspace:GetAttribute("HuntDrone") else nil
	if type(wanted) == "string" then
		Workspace:SetAttribute("HuntDrone", nil)
		launch(current, chassis, wanted :: any)
	end
	if isSunk then
		vehicle = nil
	end
	if current.place == "Stand" and #current.chasers + #current.marks > 0 and not isSunk then
		-- What a convoy sends after the car, before there is a core on it.
		stepChasers(current, chassis, dt)
	elseif vehicle then
		stepPursuit(current, vehicle, dt)
		local isHome = flat(vehicle.Position, HOME) < HOME_REACH and vehicle.Position.Y < 12 and clock > current.safeAt
		current.homeFor = if isHome then current.homeFor + dt else 0
		-- With EON's core on it, going past at full speed is home as well.
		if current.homeFor > 0.4 or (isHome and vehicle.AssemblyLinearVelocity.Magnitude > FAST) then
			arrive(current)
			return
		end
	else
		-- They wait overhead while it is out of the car.
		local over = if isSunk and current.place == "Stand" then chassis.Position else current.case.Position
		for _, chaser in current.chasers do
			if chaser.mood ~= "Latched" then
				chaser.drone.align.Position = over + Vector3.new((chaser.slot - 2) * 5, if isUnderRoof(over) then 8 else 16, 0)
			end
		end
	end

	local latched = 0
	for _, chaser in current.chasers do
		latched += if chaser.mood == "Latched" and current.place ~= "Truck" then 1 else 0
	end
	local drag = math.max(0.6, 1 - latched * 0.06 - (if clock < current.dragUntil then 0.25 else 0))
	local shown = if drag < 1 then drag else nil
	if car.model:GetAttribute("Drag") ~= shown then
		car.model:SetAttribute("Drag", shown)
	end

	if current.condition <= 0 then
		settle(current, hunt, false)
	end
end

-- THE RIVER ----------------------------------------------------------------------------

-- What was after it lets go: nothing goes off under water. The core on board gets wet.
local function plunged(current: Run, place: Place)
	for _, chaser in table.clone(current.chasers) do
		if chaser.mood == "Latched" then
			kill(current, chaser)
		elseif chaser.mood == "Charge" then
			backBeside(chaser)
		end
		if chaser.gun then
			chaser.gun.mood = "Rest"
			chaser.gun.line.Enabled = false
			chaser.drone.model:SetAttribute("Aim", nil)
			chaser.drone.model:SetAttribute("Target", nil)
		end
	end
	if current.place == place then
		current.condition = math.min(current.condition, math.max(RiverRules.CORE_KEEPS, current.condition - RiverRules.CORE_LOSES))
	end
end

local function isFreeOf(other: BasePart?, at: Vector3): boolean
	return other == nil or flat(other.Position, at) > 22
end

-- What River.luau has to know of the car and the truck.
local function watchRiver()
	local ofCar: River.Vehicle = {
		root = carRoot,
		level = RiverRules.CAR_IN,
		seated = function()
			return car:getSeated()
		end,
		sink = function()
			car:sink()
			CarDamage.drown()
		end,
		isSunk = function()
			return car:isSunk()
		end,
		onIn = function(riders: { Player })
			for _, player in riders do
				signal:FireClient(player, "Missed")
			end
			if run and run.place ~= "Truck" then
				plunged(run, "Car")
			end
		end,
		wash = function(at: CFrame, isAnybodyLeft: boolean)
			local current = run
			if not isAnybodyLeft and not (current and current.hasLeft) then
				car:reset() -- nobody is out there to fetch it
				return
			end
			car:placeAt(at)
			if current then
				current.safeAt = os.clock() + 0.6
				current.emptyFor = if isAnybodyLeft then -FETCH_SECONDS else 0
				if current.nextWave ~= math.huge then
					current.nextWave = math.max(current.nextWave, os.clock() + CarHurt.BREATHER)
				end
				for _, chaser in current.chasers do
					chaser.nextAt = math.max(chaser.nextAt, os.clock() + CarHurt.BREATHER)
				end
			end
		end,
		isFree = function(at: Vector3)
			return isFreeOf(Truck.root(), at)
		end,
	}
	local ofTruck: River.Vehicle = {
		root = Truck.root,
		level = RiverRules.TRUCK_IN,
		seated = Truck.getSeated,
		sink = Truck.sink,
		isSunk = Truck.isSunk,
		onIn = function()
			if run and run.hauler and run.hauler.isTruck then
				plunged(run, "Truck")
			end
		end,
		wash = function(at: CFrame, isAnybodyLeft: boolean)
			if isAnybodyLeft or (run and run.hauler and run.hauler.isTruck) then
				Truck.placeAt(at)
			else
				Truck.reset()
			end
		end,
		isFree = function(at: Vector3)
			return isFreeOf(carRoot(), at)
		end,
	}
	vehicles = { ofCar, ofTruck }
	for _, one in TownCars.all() do
		table.insert(vehicles, {
			root = one.root,
			level = RiverRules.TRUCK_IN - 0.3,
			seated = one.seated,
			sink = one.sink,
			isSunk = one.isSunk,
			onIn = function()
				if run and run.hauler and run.hauler.root == one.root() then
					plunged(run, "Truck")
				end
			end,
			wash = function(at: CFrame, isAnybodyLeft: boolean)
				if isAnybodyLeft or (run and run.hauler and run.hauler.root == one.root()) then
					one.placeAt(at)
				else
					one.reset()
				end
			end,
			isFree = function(at: Vector3)
				return isFreeOf(carRoot(), at) and isFreeOf(Truck.root(), at)
			end,
		} :: River.Vehicle)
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
		elseif at.Y < -2.5 and not Config.WideMap then
			putBack(site)
		end
		-- What follows is for the old map, whose trenches are dry and have no way up.
		if Config.WideMap then
			continue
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

-- Whatever somebody is driving.
local function driven(): { BasePart }
	local list: { BasePart } = {}
	if #car:getSeated() > 0 then
		table.insert(list, carRoot())
	end
	for _, tag in { "ArmyTruck", "TownCar" } do
		for _, model in CollectionService:GetTagged(tag) do
			local root = if model:IsA("Model") then model.PrimaryPart else nil
			if root and (model:GetAttribute("Seat1") or 0) ~= 0 then
				table.insert(list, root)
			end
		end
	end
	return list
end

-- Somebody in the truck or one of the town's vehicles on this side of it. The roadster may
-- be anywhere: theirs have to get over as well (shared/Leap.luau).
local COMING = 240
local function isComing(site: Site, side: "near" | "far"): boolean
	local from, other = if side == "near" then site.nearRamp.spot else site.farRamp.spot, if side == "near" then site.farRamp.spot else site.nearRamp.spot
	for _, tag in { "ArmyTruck", "TownCar" } do
		for _, model in CollectionService:GetTagged(tag) do
			local root = if model:IsA("Model") then model.PrimaryPart else nil
			if root and (model:GetAttribute("Seat1") or 0) ~= 0 and flat(root.Position, from) < COMING and flat(root.Position, from) < flat(root.Position, other) then
				return true
			end
		end
	end
	return false
end

local function stepRamps()
	local function isClear(ramp: Sites.Ramp): boolean
		return isFree(ramp.middle, 30)
	end
	for _, site in sites do
		local isOpen = not site.bridge or not site.bridge.isUp
		-- While they are looking for it every way over is open: a ramp gives nothing away.
		local isLive = run ~= nil and (run.site == site or not isKnown((run :: Run).hunt))
		-- Where EON has blocked the jump there is none, from either side.
		local isShut = isLive and (run :: Run).site == site and (run :: Run).hunt.road.shut == "JUMP"
		local wantsNear = isOpen and not isShut and ((isLive and site.side == "near") or isComing(site, "near"))
		local wantsFar = isOpen and not isShut and (site.side == "far" or isComing(site, "far"))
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
	-- Everybody who is up is out there, however many they are.
	local out = 0
	for _, player in Players:GetPlayers() do
		local body = rootOf(player)
		if body and flat(body.Position, HOME) <= HOME_REACH + 10 then
			return false
		end
		out += if body then 1 else 0
	end
	return out > 0
end

Sortie.isOutAlone = isOutAlone

-- How much of the damage to the base counts right now.
function Sortie.ease(): number
	return if isOutAlone() then ALONE_DAMAGE else 1
end

local MISSIONS: { [string]: (strike: Mission.Strike) -> Mission.Mission } = {
	Sneak = Sneak.start,
	Hold = HoldOut.start,
	Convoy = Convoy.start,
}

-- The plug that is not to come out first, on the machine as it stands now.
local function lock(hunt: HuntState)
	local plug = hunt.options.locked
	if plug and #hunt.pulled == 0 then
		hunt.nest.model:SetAttribute("Locked", plug)
		hunt.clamp = EonReady.clamp(hunt.nest.model, hunt.nest.frame, plug)
	end
end

-- What a mission may do with this strike.
local function strikeOf(current: Run, hunt: HuntState, hooks: Nest.Hooks): Mission.Strike
	local folder = swarm.Parent :: Instance
	return {
		folder = folder,
		swarm = swarm,
		car = carRoot,
		crew = function()
			return #Players:GetPlayers()
		end,
		level = hunt.options.level or 0,
		shut = hunt.road.shut,
		nest = function()
			return hunt.nest
		end,
		move = function(place: MapPlan.Place)
			local isAllowed, fury = hunt.allowed, hunt.nest.fury
			Nest.close(hunt.nest)
			-- Its walls are there already.
			hunt.nest = Nest.build(folder, swarm, hunt.options.part, hunt.options.plugs(), hooks, { x = place.x, z = place.z, degrees = place.degrees, covers = {}, core = NestRules.CORE_ROAD })
			Nest.allow(hunt.nest, isAllowed)
			hunt.nest.fury = fury
			lock(hunt)
			current.stand = hunt.nest.frame * NestRules.CORE_ROAD
			setDown(current, nil)
		end,
		guards = hunt.options.guards,
		allowed = function()
			return hunt.allowed
		end,
		chase = function()
			if #current.chasers < CHASERS_MOST then
				launch(current, carRoot(), "Ram")
			end
		end,
		chasers = function()
			return #current.chasers
		end,
		callOff = function()
			callOff(current)
		end,
		charge = function(at: Vector3)
			dropCharge(current, Vector3.new(at.X, TOP + 0.12, at.Z))
		end,
		near = function()
			car.model:SetAttribute("Close", ((car.model:GetAttribute("Close") or 0) :: number) + 1)
		end,
		tell = function(what: string, at: Vector3?)
			signal:FireAllClients(what, at)
		end,
		say = function(text: string, tone: string)
			if hunt.options.say then
				hunt.options.say(text, tone)
			end
		end,
		gone = function()
			clear(current, false, false)
			publish()
			if hunt.options.onGone then
				hunt.options.onGone()
			else
				hunt.options.onLost()
			end
		end,
	}
end

local function siteOf(part: string): Site?
	for _, site in sites do
		if site.part == part then
			return site
		end
	end
	return if part == "NEAR" then nearSite else nil
end

-- The machine where the options say, with its mission and the block on the road.
local function buildPlace(options: Hunt, hooks: Nest.Hooks): (Nest.Nest, EonReady.Road)
	local folder = swarm.Parent :: Instance
	local small = if options.small then HidePlaces.LIST[options.small] else nil
	local nest = if small
		-- Its low walls are there already.
		then Nest.build(folder, swarm, options.part, options.plugs(), hooks, { x = small.x, z = small.z, degrees = small.degrees, covers = {} }, PlugHide.SMALL)
		else Nest.build(folder, swarm, options.part, options.plugs(), hooks)
	return nest, EonReady.open(folder, options.part, if options.part == "NEAR" then nil else options.shut)
end

local function startMission(current: Run, hunt: HuntState)
	local options = hunt.options
	hunt.hasBegun = false
	hunt.mission = nil
	if not Config.WideMap then
		return
	end
	local small = options.small
	if small then
		hunt.mission = Catch.start(strikeOf(current, hunt, hunt.hooks), small, options.runs or 0, function()
			if options.onRan then
				options.onRan()
			end
		end, options.far)
		return
	end
	local start = if options.mission then MISSIONS[options.mission] else nil
	if start then
		if options.mission == "Convoy" then
			hunt.nest.model.Parent = nil -- it is on the road, shut up in a trailer
		end
		hunt.mission = start(strikeOf(current, hunt, hunt.hooks))
	end
end

-- THE BRIDGES. They stand. Now and then EON has a charge under the one they are coming to,
-- and sets it off in front of them: the ramp is up a moment later, and they jump or go
-- round. At most one a strike. HuntBlow on Workspace: true is all of them from the start,
-- false is none, a number is the chance.
local BLOWS = 0.3
local FUSE = 2.1 -- seconds of the road that are left
local function charge(current: Run)
	local test = Workspace:GetAttribute("HuntBlow")
	if test == true then
		for _, site in sites do
			if site.bridge and (site == current.site or not isKnown(current.hunt)) then
				Sites.setBridge(site.bridge, false)
			end
		end
	end
	current.charge = nil
	if test ~= true and random:NextNumber() < (if type(test) == "number" then test elseif test == false then 0 else BLOWS) then
		current.charge = if random:NextNumber() < 0.6 then "near" else "far"
	end
end

local function stepBridges(current: Run)
	if not current.charge then
		return
	end
	for _, site in sites do
		local bridge = site.bridge
		if not bridge or not bridge.isUp or (isKnown(current.hunt) and site ~= current.site) then
			continue
		end
		local isNear = current.charge == "near"
		local from = (if isNear then site.nearRamp else site.farRamp).spot
		local to = (if isNear then site.farRamp else site.nearRamp).spot
		local way = ((to - from) * Vector3.new(1, 0, 1)).Unit
		-- Nobody goes down with it.
		local lane, isEmpty = bridge.lane, true
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			local at = if root then root.Position else nil
			if at and at.X > lane.x0 - 16 and at.X < lane.x1 + 16 and at.Z > lane.z0 - 10 and at.Z < lane.z1 + 10 then
				isEmpty = false
			end
		end
		for _, root in if isEmpty then driven() else {} do
			local off = (from - root.Position) * Vector3.new(1, 0, 1)
			local left, pace = off:Dot(way), root.AssemblyLinearVelocity:Dot(way)
			if pace > 34 and left > 58 and left < math.max(90, pace * FUSE) and math.abs(off.Z) < 14 then
				current.charge = nil
				Sites.setBridge(bridge, false)
				blast((from + to) / 2 * Vector3.new(1, 0, 1) + Vector3.new(0, 1, 0))
				return
			end
		end
	end
end

-- It is somewhere else, and they are out there already: they go straight on. Without a
-- strike that is on, or with a plug in hand, the same as Sortie.hunt.
function Sortie.follow(options: Hunt)
	local current = run
	local site = siteOf(options.part)
	if not current or not current.hasLeft or #current.hunt.pulled > 0 or not site then
		Sortie.hunt(options)
		return
	end
	local hunt = current.hunt
	callOff(current)
	if hunt.mission then
		hunt.mission.close()
	end
	EonReady.close(hunt.road)
	Nest.close(hunt.nest)
	hunt.options = options
	hunt.clamp = nil
	current.site = site
	hunt.nest, hunt.road = buildPlace(options, hunt.hooks)
	Nest.allow(hunt.nest, hunt.allowed)
	hunt.nest.fury = if options.fury then options.fury() else 0
	lock(hunt)
	current.stand = hunt.nest.frame * NestRules.CORE
	setDown(current, nil)
	startMission(current, hunt)
	charge(current)
	publish()
end

-- Opens the way to the machine. It stays open until the core is home or lost, or
-- Sortie.endHunt. A run that is on is over.
function Sortie.hunt(options: Hunt)
	finish()
	local site = siteOf(options.part)
	if not site then
		return
	end
	nextId += 1
	local case, prompt = makeCase()
	local current: Run
	local hunt: HuntState
	local hooks: Nest.Hooks = {
		onPull = function(plug: string, player: Player)
			takePlug(current, hunt, plug, player)
		end,
		onShot = function(player: Player)
			signal:FireClient(player, "Shot")
		end,
		onKnock = function(player: Player, way: Vector3)
			signal:FireClient(player, "Knock", way)
		end,
		onCall = function(count: number)
			return hunt.mission ~= nil and hunt.mission.called(count)
		end,
		car = function(): BasePart?
			return car.model.PrimaryPart
		end,
	}
	local nest, road = buildPlace(options, hooks)
	hunt = {
		options = options,
		nest = nest,
		pulled = {},
		allowed = 0,
		isCut = false,
		out = {},
		goneFor = 0,
		isArmed = false,
		askAt = 0,
		mission = nil,
		riders = {},
		road = road,
		clamp = nil,
		hooks = hooks,
		hasBegun = false,
	}
	lock(hunt)
	current = {
		id = nextId,
		site = site,
		isAlone = #Players:GetPlayers() <= 1,
		hasLeft = false,
		case = case,
		stand = if options.small then nest.frame * NestRules.CORE else site.case,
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
		outLeft = 0,
		dragUntil = 0,
		isHopping = false,
		outAt = math.huge,
		closeAt = 0,
		homeFor = 0,
		emptyFor = 0,
		safeAt = 0,
		dryBank = nil,
		hunt = hunt,
	}
	run = current
	setDown(current, nil)
	prompt.Triggered:Connect(function(player: Player)
		lift(current, player)
	end)
	startMission(current, hunt)
	charge(current)
	publish()
end

-- Shuts it without a word to anybody, and brings back whoever is out there. Safe
-- at any time. `isKept`: a car on this side of the water stays where it is.
function Sortie.endHunt(isKept: boolean?)
	local current = run
	local out = if current and current.hunt.options.small and not isKept then current.hunt.out else nil
	finish()
	if recallCar(not isKept and current ~= nil and flat(carRoot().Position, HOME) > AWAY) then
		task.delay(0.3, recallPeople, out) -- letting go of a seat takes a moment
	else
		recallPeople(out)
	end
end

-- As long as somebody is out there.
function Sortie.scene(): Scene?
	local current = run
	if not current or not current.hasLeft then
		return nil
	end
	local hunt = current.hunt
	local drones = {}
	for _, chaser in current.chasers do
		table.insert(drones, { model = chaser.drone.model, at = chaser.drone.body.Position })
	end
	local plugs = {}
	for _, plug in hunt.options.plugs() do
		if not table.find(hunt.pulled, plug) then
			table.insert(plugs, plug)
		end
	end
	local other = if #car:getSeated() == 0 then hauling(current) else nil
	return {
		id = current.id,
		vehicle = if other then other.root else carRoot(),
		out = hunt.out,
		place = if isKnown(hunt) then hunt.nest.frame.Position else nil,
		plugs = plugs,
		day = if hunt.options.sky then hunt.options.sky().number else 1,
		drones = drones,
	}
end

-- The gun at the base (AirDefence.luau) has the drone on the car's tail. That is the
-- help that comes with this alarm, so there is no second one a moment later.
function Sortie.mark(): Model?
	local current = run
	local chaser = if current and current.hasLeft then current.chasers[#current.chasers] else nil
	if chaser then
		markedAt = os.clock()
		return chaser.drone.model
	end
	return nil
end

-- And now it is hit, if nobody else was quicker.
function Sortie.fell(model: Model): BasePart?
	local current = run
	for _, chaser in if current then current.chasers else {} do
		if chaser.drone.model == model then
			model:SetAttribute("Hits", 2)
			kill(current :: Run, chaser)
			return chaser.drone.body
		end
	end
	return nil
end

-- The crew at home beat an alarm: one drone less out there.
function Sortie.help()
	local current = run
	if not current or not current.hasLeft then
		return
	elseif os.clock() - markedAt < MARKED_SECONDS then
		markedAt = -math.huge
		return
	end
	local hunt = current.hunt
	local chaser = current.chasers[#current.chasers]
	if carrierOf(current) then
		if chaser then
			kill(current, chaser)
		else
			current.nextWave += WAVE_SECONDS
		end
	elseif hunt.mission and hunt.mission.help() then
		return
	elseif not Nest.dropOne(hunt.nest) and chaser then
		kill(current, chaser)
	end
end

-- They lost one: one more.
function Sortie.wake()
	local current = run
	if not current or not current.hasLeft then
		return
	end
	local hunt = current.hunt
	local vehicle = carrierOf(current)
	if not vehicle then
		if not (hunt.mission and hunt.mission.wake()) then
			Nest.send(hunt.nest, 1, 0)
		end
	elseif #current.chasers < CHASERS_MOST then
		launch(current, vehicle)
	end
end

-- A new game. After the rocket is back on its pad.
function Sortie.reset()
	finish()
	CarDamage.reset()
	Nest.newGame()
	RocketParts.set(0)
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
	if Config.WideMap then
		River.build(folder)
		watchRiver()
		Sneak.build(folder)
		Convoy.build(folder)
		HideSites.build(folder)
		Helicopter.build(round, folder, practiceChase)
		RoadTraps.build(folder)
		RoadWalkers.build()
	end
	nearSite = {
		part = "NEAR",
		mode = "Swarm" :: Sites.Mode,
		pits = {},
		island = {},
		near = CFrame.new(HOME),
		far = CFrame.new(HOME),
		nearRamp = nil :: any, -- no water on the way
		farRamp = nil :: any,
		case = HOME,
		bridge = nil,
		side = "near" :: Sites.Side,
	}
	CarDamage.build(car.model)
	RocketParts.build(rocket, round)
	round:SetAttribute("Sortie", "")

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
		if Config.WideMap then
			River.step(dt, vehicles)
		end
		if run then
			stepRun(run, dt)
		end
		if run then
			stepBridges(run)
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
		local function readParts()
			local count = Workspace:GetAttribute("RocketParts")
			if type(count) == "number" then
				RocketParts.set(count)
			end
		end
		Workspace:GetAttributeChangedSignal("RocketParts"):Connect(readParts)
		readParts()
	end
end

return Sortie
