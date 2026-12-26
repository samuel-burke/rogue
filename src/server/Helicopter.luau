--!strict
-- The helicopter EON sends after the car on a strike. How it hunts and what it takes to
-- bring it down is all in shared/HeliRules.luau: this gives that brain its eyes and ears,
-- moves one unseen block, and does the harm. client/Helicopter.luau draws it.
--
--   Helicopter.build(round, folder)   once
--   Helicopter.leave(sky)             somebody has driven out: does it come this time?
--   Helicopter.tell(info)             on every step of a strike (Sortie.luau). When nobody
--                                     tells it anything any more the strike is over, and it
--                                     flies off by itself
--   Helicopter.roam(info, sky)        the same all day long, strike or no strike (Hunt.luau):
--                                     who is out there. It comes after a while by itself
--   Helicopter.share(count)           how many drones may be after the car with it there
--   Helicopter.isUp()
--   Helicopter.stun(at, reach)        a blast on the road: it is blind for a while
--   Helicopter.look()                 what it is doing: mode, stage, where, or nil
--   Helicopter.lure(), dazzle(), state()   for whoever is at the computer at home (Watch.luau)
--
-- It is after people, or what they sit in, and only away from the base: it knows what the
-- guns on that roof do. Whoever is near home does not count, and with nobody else it leaves.
--
-- Shot down it stays down for that day.
--
-- Shared: a model "HeliHull" with the tag Helicopter. On it Mode (HeliRules.Mode), Spot
-- (the middle of its light), Stage (HeliRules.stage),
-- LampOut, EngineOut and TailOut. Dart is where its dart comes down, Slips and Overshoots
-- count what they got away with, Learned is the way out it counts on. "HeliEngine" and "HeliTail"
-- are only there to be shot at. The remote HeliFire says where the rounds of a burst land.
--
-- In Studio, on Workspace: HuntHeli = true sends it on every drive, whatever the day, and
-- at once if somebody is out there as it is set. HuntChase = true does that too, whatever
-- the state of the day, strike or no strike, one after the other, and bold from the start:
-- it is enough to drive the car away from the base.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local HeliRules = require(ReplicatedStorage.Shared.HeliRules)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Credits = require(script.Parent.Credits)
local Sidearm = require(script.Parent.Sidearm)
local Storm = require(script.Parent.Storm)
local Upgrades = require(script.Parent.Upgrades)

-- `key` is the day: the same one all day long.
export type Sky = { key: any, number: number, nerve: number }
export type Info = {
	isBusy: boolean?, -- something else is after them, so it waits
	isOn: boolean, -- somebody is out there
	isHomeward: boolean, -- with the core
	isAlone: boolean,
	isBroken: boolean, -- the car has stopped
	vehicle: BasePart?, -- with somebody in it
	out: { [Player]: boolean }, -- who went
	more: { Ride }?, -- what else has somebody in it
	isRoaming: boolean?, -- no strike
	place: Vector3?, -- where the guards are, once that is known
	hurt: (amount: number, at: Vector3) -> (), -- the car
	near: () -> (), -- it was close
	jam: (() -> ())?, -- its dart has hit the car
	shot: (player: Player) -> (), -- somebody on foot was hit
}
export type Ride = { root: BasePart, hurt: (amount: number, at: Vector3) -> () }
type Machine = { folder: Folder, hull: Model, engine: Model, tail: Model, body: Part, align: AlignPosition, level: AlignOrientation, wreck: Part? }
type Plan = { at: number, isHomeward: boolean, was: HeliRules.Heli? }

local STEP = 1 / 20
local LOOK_EVERY = 0.2 -- whether something is in between
local NOSE = HeliRules.BOXES.Hull.at -- the middle of the hull that is shot at, from its joint
local HOME, HOME_CLEAR = Vector3.new(0, 0, 50), 130 -- this near to the base it turns back
local LOUD_CAR = 10 -- studs a second
local HEARS_AFTER = 12 -- seconds somebody on foot who keeps quiet has before it comes
local LOUD_SHOT = 2.5 -- seconds a shot is heard
local TRUNK = 8 -- studs from a tree that are under it
local BREATHER = 8 -- seconds of peace for a car that has just stopped
local TOLD_AFTER = 3 -- seconds without them
local FRESH = 0.5 -- told nothing for this long: it is over

local Helicopter = {}

local folder: Instance
local fire: RemoteEvent
local random = Random.new()
local heli: HeliRules.Heli? = nil
local machine: Machine? = nil
local info: Info? = nil
local toldAt = -math.huge
local roaming: Info?, roamAt = nil, -math.huge
local toldNext = 0
local comesAt: number? = nil -- without a strike, once somebody is out there
local plan: Plan? = nil
-- The day, how many strikes it has had, and what it did on them.
local day: { key: any, strikes: number, hadLast: boolean, isShot: boolean, habit: HeliRules.Habit } = { key = nil, strikes = 0, hadLast = false, isShot = false, habit = {} }
local practice: (() -> Info?)? = nil -- for HuntChase, with no strike on
local wasBroken = false
local LURE = "Lure"
local lured: { at: Vector3, till: number }? = nil -- something louder than any car
local hidden: { [any]: { at: number, isHidden: boolean } } = {}

local function isChase(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute("HuntChase") == true
end
local function isForced(): boolean
	return isChase() or (RunService:IsStudio() and Workspace:GetAttribute("HuntHeli") == true)
end

-- WHAT IS MOVED ------------------------------------------------------------------------------

local function unseen(parent: Instance, name: string, size: Vector3, at: CFrame): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = at
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function rotation(it: HeliRules.Heli): CFrame
	return CFrame.Angles(0, it.face, 0)
end

local function make(it: HeliRules.Heli): Machine
	local own = Instance.new("Folder")
	own.Name = "Helicopter"
	local at = CFrame.new(it.at) * rotation(it)
	local boxes = HeliRules.BOXES
	local function model(name: string): Model
		local m = Instance.new("Model")
		m.Name = name
		m.Parent = own
		return m
	end
	local hull, engine, tail = model("HeliHull"), model("HeliEngine"), model("HeliTail")
	local body = unseen(hull, "Body", boxes.Hull.size, at * CFrame.new(NOSE))
	hull.PrimaryPart = body
	for _, box in { { hull, "Lamp", boxes.Lamp }, { engine, "Body", boxes.Engine }, { tail, "Body", boxes.Tail } } :: { { any } } do
		local p = unseen(box[1], box[2], box[3].size, at * CFrame.new(box[3].at))
		p.Massless = true
		local joint = Instance.new("WeldConstraint")
		joint.Part0 = body
		joint.Part1 = p
		joint.Parent = p
	end
	local hold = Instance.new("Attachment")
	hold.Parent = body
	local align = Instance.new("AlignPosition")
	align.Mode = Enum.PositionAlignmentMode.OneAttachment
	align.Attachment0 = hold
	align.ApplyAtCenterOfMass = true
	align.MaxForce = math.huge
	align.MaxVelocity = HeliRules.SPEED * 1.5
	align.Responsiveness = 30
	align.Position = body.Position
	align.Parent = body
	local level = Instance.new("AlignOrientation")
	level.Mode = Enum.OrientationAlignmentMode.OneAttachment
	level.Attachment0 = hold
	level.MaxTorque = math.huge
	level.Responsiveness = 18
	level.CFrame = rotation(it)
	level.Parent = body
	hull:SetAttribute("Mode", it.mode)
	hull:SetAttribute("Spot", it.spot)
	own.Parent = folder
	body:SetNetworkOwner(nil)
	return { folder = own, hull = hull, engine = engine, tail = tail, body = body, align = align, level = level, wreck = nil }
end

local function setMode(it: HeliRules.Heli, m: Machine)
	if m.hull:GetAttribute("Mode") ~= it.mode then
		m.hull:SetAttribute("Mode", it.mode)
	end
end

local function untrack(m: Machine)
	for _, target in { m.hull, m.engine, m.tail } do
		target:SetAttribute("Hits", 2) -- the brackets let go of it
		Sidearm.drop(target)
	end
end

local function remove()
	local m = machine
	heli, machine = nil, nil
	table.clear(hidden)
	if m then
		untrack(m)
		m.folder:Destroy()
	end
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

-- WHAT IT SEES AND HEARS ----------------------------------------------------------------------

local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Exclude

-- A wall or a roof between them. Fences, poles and panes are not.
-- Who it is after now: those on the strike, or else whoever is out there.
local function current(): Info?
	local clock = os.clock()
	if info and info.isOn and clock - toldAt < FRESH then
		return info
	end
	return if roaming and clock - roamAt < FRESH then roaming else nil
end

local function isBlocked(from: Vector3, to: Vector3): boolean
	local ignore: { Instance } = { folder }
	local told = current()
	if told and told.vehicle and told.vehicle.Parent then
		table.insert(ignore, told.vehicle.Parent)
	end
	for _, ride in told and told.more or {} do
		table.insert(ignore, ride.root.Parent :: Instance)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	for _ = 1, 5 do
		ray.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(from, to - from, ray)
		if not hit then
			return false
		elseif not hit.Instance:IsA("BasePart") then
			return true
		elseif Gunplay.isWall(hit.Instance.Size, hit.Instance.Transparency) then
			return true
		end
		table.insert(ignore, hit.Instance)
	end
	return false
end

local function isUnder(it: HeliRules.Heli, key: any, at: Vector3): boolean
	if MapPlan.isCovered(at.X, at.Z) or HeliRules.isByTree(at.X, at.Z, TRUNK) then
		return true
	elseif ((at - it.spot) * Vector3.new(1, 0, 1)).Magnitude > 60 then
		return false -- nowhere near the light: it makes no difference
	end
	local clock = os.clock()
	local last = hidden[key]
	if not last or clock - last.at > LOOK_EVERY then
		last = { at = clock, isHidden = isBlocked(it.at - Vector3.new(0, 3, 0), at + Vector3.new(0, 1.5, 0)) }
		hidden[key] = last
	end
	return last.isHidden
end

local function isNearHome(at: Vector3): boolean
	return ((at - HOME) * Vector3.new(1, 0, 1)).Magnitude <= HOME_CLEAR
end

-- Whoever is out there, and whether there were only some near home.
local function preysOf(told: Info, it: HeliRules.Heli?): ({ HeliRules.Prey }, boolean)
	local list: { HeliRules.Prey } = {}
	local isAnyHome = false
	local function add(key: any, part: BasePart, isCar: boolean, isLoud: boolean)
		if isNearHome(part.Position) then
			isAnyHome = true
			return
		end
		table.insert(list, {
			key = key,
			at = part.Position,
			vel = part.AssemblyLinearVelocity,
			isCar = isCar,
			isHidden = it ~= nil and isUnder(it, key, part.Position),
			isLoud = isLoud,
			isBoosting = isCar and part.Parent ~= nil and part.Parent:GetAttribute("Boosting") == true,
		})
	end
	local vehicle = told.vehicle
	if vehicle then
		add(vehicle, vehicle, true, vehicle.AssemblyLinearVelocity.Magnitude > LOUD_CAR)
	end
	for _, ride in told.more or {} do
		add(ride.root, ride.root, true, ride.root.AssemblyLinearVelocity.Magnitude > LOUD_CAR)
	end
	local clock = os.clock()
	for player in told.out do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and not humanoid.SeatPart and root and root:IsA("BasePart") then
			add(player, root, false, clock - Sidearm.firedAt(player) < LOUD_SHOT)
		end
	end
	return list, isAnyHome and #list == 0
end

-- SHOT AT ---------------------------------------------------------------------------------------

local function track(it: HeliRules.Heli, m: Machine)
	local function onHit(spot: HeliRules.Spot)
		return function(player: Player, blow: Gunplay.Blow)
			if heli ~= it or HeliRules.isDown(it) then
				return
			end
			Credits.add(player, "Swat", 1)
			local much = blow.much * (if blow.kind == "Shotgun" then HeliRules.BLAST else 1) * (if Upgrades.has("Shock") then 2 else 1)
			-- The lamp is part of the hull's model, as the eye is of a guard's.
			local where: HeliRules.Spot = if spot == "Hull" and blow.isWeak then "Lamp" else spot
			local told = current()
			local broke = HeliRules.hit(it, where, much, blow.from, if told then (preysOf(told, nil)) else {})
			if broke == "Lamp" then
				m.hull:SetAttribute("LampOut", true)
				m.hull:SetAttribute("Weak", nil)
			elseif broke == "Engine" then
				m.engine:SetAttribute("Hits", 2)
				Sidearm.drop(m.engine)
			end
			if it.engine <= 0 and m.hull:GetAttribute("EngineOut") ~= true then
				m.hull:SetAttribute("EngineOut", true)
			end
			m.hull:SetAttribute("Health", HeliRules.health(it))
			m.engine:SetAttribute("Health", math.clamp(it.engine / HeliRules.ENGINE, 0, 1))
			m.tail:SetAttribute("Health", math.clamp(it.tail / HeliRules.TAIL, 0, 1))
			if HeliRules.isDown(it) then
				-- For the road there is no other one that day.
				day.isShot = true
				plan = nil
				if it.tail <= 0 then
					m.hull:SetAttribute("TailOut", true)
				end
				untrack(m)
				blast(it.at)
			end
			setMode(it, m)
		end
	end
	Sidearm.track(m.hull, m.body, onHit("Hull"), { weak = "Lamp", takesBlow = true })
	Sidearm.track(m.engine, m.engine:FindFirstChild("Body") :: BasePart, onHit("Engine"), { takesBlow = true })
	Sidearm.track(m.tail, m.tail:FindFirstChild("Body") :: BasePart, onHit("Tail"), { takesBlow = true })
	if it.lamp <= 0 then
		m.hull:SetAttribute("LampOut", true)
		m.hull:SetAttribute("Weak", nil)
	end
	if it.engine <= 0 then
		m.hull:SetAttribute("EngineOut", true)
		m.engine:SetAttribute("Hits", 2)
		Sidearm.drop(m.engine)
	end
	m.hull:SetAttribute("Health", HeliRules.health(it))
end

-- WHAT IT DOES ------------------------------------------------------------------------------------

local function launch(told: Info, prey: HeliRules.Prey, was: HeliRules.Heli?)
	local people = 0
	for _ in told.out do
		people += 1
	end
	local it = HeliRules.new(random, prey.at, people, day.habit, prey.vel)
	if was then
		-- The same one, as it was when it left.
		it.hull, it.hullMost, it.lamp, it.engine, it.tail = was.hull, was.hullMost, was.lamp, was.engine, was.tail
	end
	remove()
	heli = it
	local m = make(it)
	machine = m
	track(it, m)
	CollectionService:AddTag(m.hull, "Helicopter")
	day.hadLast = true
end

local function harm(told: Info, prey: HeliRules.Prey, at: Vector3)
	if prey.key == LURE then
		return
	end
	if prey.isCar then
		for _, ride in told.more or {} do
			if ride.root == prey.key then
				ride.hurt(HeliRules.HARM_CAR, at)
				return
			end
		end
		told.hurt(HeliRules.HARM_CAR, at)
		return
	end
	local player = prey.key :: Player
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:TakeDamage(HeliRules.HARM_PERSON * (if told.isAlone then HeliRules.ALONE else 1))
		told.shot(player)
	end
end

local function crash(m: Machine, at: Vector3)
	-- On its belly and over on one side. Two smaller ones follow the big one.
	local lies = CFrame.new(at + Vector3.new(0, 2.1, 0)) * m.level.CFrame.Rotation * CFrame.Angles(math.rad(-5), 0, math.rad(17))
	m.body.Anchored = true
	m.body.CFrame = lies * CFrame.new(NOSE)
	local block = Instance.new("Part")
	block.Name = "HeliWreck"
	block.Size = Vector3.new(5, 4.4, 15)
	block.CFrame = lies * CFrame.new(0, 0, -1.5)
	block.Transparency = 1
	block.Anchored = true
	block.Parent = m.folder
	m.wreck = block
	blast(at + Vector3.new(0, 2, 0))
	for index, wait in { 0.35, 1.1 } do
		task.delay(wait, function()
			if machine == m then
				blast((lies * CFrame.new(if index == 1 then 2 else -1, 1, if index == 1 then 4 else 11)).Position)
			end
		end)
	end
end

local function act(it: HeliRules.Heli, m: Machine, told: Info?, events: { HeliRules.Event })
	for _, event in events do
		if event.kind == "Burst" then
			fire:FireAllClients(event.points)
		elseif event.kind == "Land" and told then
			for _, prey in event.hits do
				harm(told, prey, event.at)
			end
		elseif event.kind == "Missed" and told then
			local vehicle = told.vehicle
			if vehicle and event.key == vehicle and vehicle.AssemblyLinearVelocity.Magnitude > HeliRules.CLOSE_SPEED then
				told.near()
			end
		elseif event.kind == "Dart" then
			m.hull:SetAttribute("Dart", event.at)
		elseif event.kind == "Jam" then
			m.hull:SetAttribute("Dart", nil)
			local isHit = false
			for _, prey in event.hits do
				isHit = isHit or (told ~= nil and prey.key == told.vehicle)
			end
			if told and isHit and told.jam then
				told.jam()
			elseif told then
				told.near()
			end
		elseif event.kind == "Slipped" or event.kind == "Overshot" then
			local name = if event.kind == "Slipped" then "Slips" else "Overshoots"
			m.hull:SetAttribute(name, ((m.hull:GetAttribute(name) or 0) :: number) + 1)
		elseif event.kind == "Learned" then
			m.hull:SetAttribute("Learned", event.dodge)
		elseif event.kind == "Crash" then
			crash(m, event.at)
		end
	end
end

-- What it hears while something drowns out everything else near it.
local function heard(it: HeliRules.Heli, preys: { HeliRules.Prey }): { HeliRules.Prey }
	local lure = lured
	if not lure or os.clock() >= lure.till or #preys == 0 or it.mode == "Wait" then
		return preys
	elseif ((lure.at - it.at) * Vector3.new(1, 0, 1)).Magnitude > HeliRules.HEARS then
		return preys
	end
	local list: { HeliRules.Prey } = { { key = LURE, at = lure.at, vel = Vector3.zero, isCar = false, isHidden = false, isLoud = true, isDecoy = true } }
	for _, prey in preys do
		local quiet = table.clone(prey)
		quiet.isLoud = false
		table.insert(list, quiet)
	end
	return list
end

local function step(dt: number)
	local clock = os.clock()
	local told = current()
	if isChase() then
		if not told and practice then
			told = practice()
			info, toldAt = told, clock
		end
		if told and told.vehicle and not heli and not plan then
			plan = { at = clock, isHomeward = false, was = nil }
		end
	end
	local it, m = heli, machine
	local preys: { HeliRules.Prey }, isHome = {}, false
	if told then
		preys, isHome = preysOf(told, it)
	end
	local isGrounded = Storm.isGrounding() and not isForced()

	-- With no strike on it comes by itself for whoever stays out there.
	if not told or not told.isRoaming or #preys == 0 then
		comesAt = nil
	elseif it then
		comesAt = clock + random:NextNumber(HeliRules.ROAM_AGAIN[1], HeliRules.ROAM_AGAIN[2])
	elseif not comesAt then
		comesAt = clock + random:NextNumber(HeliRules.ROAM_AFTER[1], HeliRules.ROAM_AFTER[2])
	elseif clock >= comesAt and not plan and not day.isShot then
		plan = { at = clock, isHomeward = false, was = nil }
	end

	-- Time to come?
	if told and plan and (not it or it.mode == "Gone") then
		local coming = plan
		if clock >= coming.at and not isGrounded and not told.isBusy and (told.isHomeward or not coming.isHomeward) then
			-- Whoever can be heard, or after a while anybody.
			local isLate = clock >= coming.at + HEARS_AFTER
			local list = {}
			for _, prey in preys do
				if (prey.isLoud or isLate) and not MapPlan.isCovered(prey.at.X, prey.at.Z) then
					table.insert(list, prey)
				end
			end
			if #list > 0 then
				plan = nil
				launch(told, list[random:NextInteger(1, #list)], coming.was)
				return
			end
		end
	elseif not told then
		plan = nil
	end
	if not it or not m then
		return
	end

	local isBroken = told ~= nil and told.isBroken
	if isBroken and not wasBroken then
		HeliRules.breathe(it, BREATHER)
	end
	wasBroken = isBroken
	if isChase() and it.clock >= it.deafUntil then
		it.heat = math.max(it.heat, HeliRules.HUNTED) -- slipping it still works
	end
	-- It is out for them: the roads are long, and now and then it learns where they went.
	if told and told.isRoaming and it.mode == "Search" and it.lostFor > TOLD_AFTER and clock >= toldNext and #preys > 0 then
		toldNext = clock + TOLD_AFTER
		local near, least = preys[1], math.huge
		for _, prey in preys do
			local far = ((prey.at - it.at) * Vector3.new(1, 0, 1)).Magnitude
			if far < least then
				near, least = prey, far
			end
		end
		if least > HeliRules.REACH and not near.isHidden then
			it.guess = near.at * Vector3.new(1, 0, 1)
			it.heardAt, it.silentFor = it.guess, 0
			it.guessVel = near.vel * Vector3.new(1, 0, 1)
		end
	end
	local events = HeliRules.step(it, dt, {
		preys = heard(it, preys),
		isAlone = told ~= nil and told.isAlone,
		isOver = told == nil or isHome or isGrounded,
		place = if told then told.place else nil,
	})
	act(it, m, told, events)
	if heli ~= it then
		return
	elseif it.mode == "Gone" then
		if (it.hasWaited or isGrounded) and told then
			plan = { at = clock, isHomeward = it.hasWaited, was = it }
		end
		remove()
		return
	elseif it.mode == "Wreck" then
		-- It lies there as long as the strike lasts, at the most.
		if not told and it.since > 10 then
			remove()
			return
		end
	else
		local turn = rotation(it)
		m.level.CFrame = turn
		m.align.Position = it.at + turn:VectorToWorldSpace(NOSE) + it.vel * dt
	end
	setMode(it, m)
	-- It mends itself: told in steps of a twentieth.
	local health = math.floor(HeliRules.health(it) * 20) / 20
	if health > ((m.hull:GetAttribute("Health") or 1) :: number) then
		m.hull:SetAttribute("Health", health)
	end
	local stage = HeliRules.stage(it)
	if m.hull:GetAttribute("Stage") ~= stage then
		m.hull:SetAttribute("Stage", stage)
	end
	if not it.dart and m.hull:GetAttribute("Dart") ~= nil then
		m.hull:SetAttribute("Dart", nil)
	end
	local shown = Vector3.new(math.round(it.spot.X * 4) / 4, 0, math.round(it.spot.Z * 4) / 4)
	if m.hull:GetAttribute("Spot") ~= shown then
		m.hull:SetAttribute("Spot", shown)
	end
end

-- FOR THE STRIKE ------------------------------------------------------------------------------------

-- Whether it comes on this one. Without a sky there is none to come from. Gives back which
-- trip of the day it is.
function Helicopter.leave(sky: Sky?): number
	plan = nil
	if not sky and not isForced() then
		return 1
	end
	if sky and sky.key ~= day.key then
		day = { key = sky.key, strikes = 0, hadLast = false, isShot = false, habit = day.habit }
	end
	day.strikes += 1
	local hadLast = day.hadLast
	day.hadLast = false
	local odds = if isForced() then 1 elseif day.isShot or not sky then 0 else HeliRules.chance(sky.number, day.strikes, sky.nerve, hadLast)
	if random:NextNumber() < odds then
		plan = {
			at = os.clock() + random:NextNumber(HeliRules.AFTER[1], HeliRules.AFTER[2]),
			isHomeward = not isForced() and ((sky ~= nil and HeliRules.isFirst(sky.number, day.strikes)) or random:NextNumber() < HeliRules.HOMEWARD),
			was = nil,
		}
	end
	return day.strikes
end

function Helicopter.tell(new: Info)
	info = new
	toldAt = os.clock()
end

function Helicopter.roam(new: Info?, sky: Sky)
	roaming, roamAt = new, os.clock()
	if sky.key ~= day.key then
		day = { key = sky.key, strikes = 0, hadLast = false, isShot = false, habit = day.habit }
	end
end

function Helicopter.isUp(): boolean
	local it = heli
	return it ~= nil and it.mode ~= "Leave" and not HeliRules.isDown(it)
end

-- For what else EON has out there (RoadTraps.luau).
function Helicopter.look(): { mode: HeliRules.Mode, stage: number, at: Vector3 }?
	local it = heli
	return if it then { mode = it.mode, stage = HeliRules.stage(it), at = it.at } else nil
end

-- A blast there: blind for a while, if it is that near.
function Helicopter.stun(at: Vector3, reach: number)
	local it, m = heli, machine
	if it and m and ((it.at - at) * Vector3.new(1, 0, 1)).Magnitude < reach and HeliRules.stun(it) then
		m.hull:SetAttribute("Slips", ((m.hull:GetAttribute("Slips") or 0) :: number) + 1)
		m.hull:SetAttribute("Health", HeliRules.health(it))
	end
end

-- For so long it goes for that, if it is near enough to hear it. Not once it has somebody.
function Helicopter.lure(at: Vector3, seconds: number)
	lured = { at = at, till = os.clock() + seconds }
end

-- It leaves the car alone for so long, and turns on what is there.
function Helicopter.turnOn(at: Vector3, seconds: number): boolean
	local it = heli
	if not it or not Helicopter.isUp() or not HeliRules.turnOn(it, at, seconds) then
		return false
	end
	if machine then
		machine.hull:SetAttribute("Slips", ((machine.hull:GetAttribute("Slips") or 0) :: number) + 1)
	end
	return true
end

-- Its camera sees nothing for so long, if it is that near. True if it was.
function Helicopter.dazzle(at: Vector3, reach: number, seconds: number): boolean
	local it = heli
	if not it or not Helicopter.isUp() or it.mode == "Come" or it.mode == "Wait" or ((at - it.at) * Vector3.new(1, 0, 1)).Magnitude > reach then
		return false
	end
	if HeliRules.blind(it, seconds) and machine then
		machine.hull:SetAttribute("Slips", ((machine.hull:GetAttribute("Slips") or 0) :: number) + 1)
	end
	return true
end

function Helicopter.state(): { at: Vector3, mode: HeliRules.Mode }?
	local it = heli
	return if it and not HeliRules.isDown(it) then { at = it.at, mode = it.mode } else nil
end

function Helicopter.share(count: number): number
	return if Helicopter.isUp() then HeliRules.share(count) else count
end

function Helicopter.build(round: Instance, parent: Instance, newPractice: (() -> Info?)?)
	folder = parent
	practice = newPractice
	-- The meshes, once they are uploaded, for client/HeliFigure.luau. Until then it makes
	-- one of parts.
	local source = script.Parent.Models:FindFirstChild("Helicopter")
	if source then
		local shared = source:Clone()
		shared.Name = "HelicopterModel"
		for _, mesh in shared:GetChildren() do
			if mesh:IsA("BasePart") then
				mesh.Anchored = true
			end
		end
		shared.Parent = ReplicatedStorage
	end
	fire = Instance.new("RemoteEvent")
	fire.Name = "HeliFire"
	fire.Parent = round
	local left = 0
	RunService.Heartbeat:Connect(function(dt: number)
		left += dt
		if left >= STEP then
			-- After a hiccup it does not jump: it has only been slow.
			step(math.min(left, 0.1))
			left = 0
		end
	end)
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("HuntHeli"):Connect(function()
			if isForced() and not Helicopter.isUp() then
				plan = { at = 0, isHomeward = false, was = nil }
			end
		end)
	end
end

return Helicopter
