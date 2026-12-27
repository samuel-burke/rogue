--!strict
-- EON's war machines (shared/WarRules.luau says how each fights). Each is one unseen block, as
-- the walkers of Raid.luau are, and client/WarMachines.luau puts the machine there. Horde.luau
-- brings them with its waves.
--
--   War.build(room)
--   War.send(kind, from, crew, day, times)   times: so many times as tough
--   War.step(dt, crowd)      crowd: everybody they can go for, as { player, root }. Gives back
--                            how many times the front of the base was run into
--   War.list                 all that are on their feet
--   War.fall()               all of them, where they stand
--   War.clear()              and gone
--
-- Out in the country one can stand guard (Outposts.luau). Those are in no wave, and neither
-- War.list, War.fall nor War.clear has to do with them:
--   War.guard(kind, at, middle, crew, day)   it stands at `at` and keeps to the ground round `middle`
--   War.stepGuards(dt, crowd)
--   War.isOnGuard()         whether there are any
--   War.dismiss(machine)
--
-- War.onPulse(seconds): a Blackout has put the lights out (Horde.luau).
--
-- On a model, for the clients: War (which kind), Mode ("Walk", "Stand", "Limp", "Down", "Fall"), Phase,
-- Spot (what it aims at), Shots, Plated (shots its shield turned), Struck, Health.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DoorRules = require(ReplicatedStorage.Shared.DoorRules)
local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local NestRules = require(ReplicatedStorage.Shared.NestRules)
local RaidRules = require(ReplicatedStorage.Shared.RaidRules)
local ThrowRules = require(ReplicatedStorage.Shared.ThrowRules)
local Rules = require(ReplicatedStorage.Shared.WarRules)
local CarDamage = require(script.Parent.CarDamage)
local Drops = require(script.Parent.Drops)
local GarageDoor = require(script.Parent.GarageDoor)
local HuntNews = require(script.Parent.HuntNews)
local Raid = require(script.Parent.Raid)
local Ride = require(script.Parent.Ride)
local Sidearm = require(script.Parent.Sidearm)
local Storm = require(script.Parent.Storm)
local RoofTurret = require(script.Parent.RoofTurret)
local StormRules = require(ReplicatedStorage.Shared.StormRules)
local VehicleHull = require(script.Parent.VehicleHull)

type Near = { player: Player, root: BasePart }
export type Post = { at: Vector3, middle: Vector3, isRoused: boolean, sees: number, fell: () -> () }
export type Machine = {
	state: Rules.State,
	model: Model,
	body: BasePart,
	align: AlignPosition,
	level: AlignOrientation,
	at: Vector3,
	look: Vector3,
	lean: number,
	slot: number,
	hull: RaidRules.Hull,
	prey: Player?,
	spot: Vector3,
	lostFor: number,
	burstAt: number,
	struck: { [any]: boolean }, -- in this charge
	shovedAt: { [Player]: number },
	crew: number,
	left: number, -- rockets it still has to send
	poolAt: number,
	rammedAt: number,
	side: number, -- which way round a Sapper goes
	was: Vector3, -- where it was at the last look at whether it gets on
	wasFor: number,
	freeFor: number, -- so long it goes straight, to get out of somewhere
	falls: number, -- seconds until a Dropgun is on the ground
	stompIn: number?, -- an Overseer has its foot up
	stompAt: number, -- seconds before it lifts that again
	hasCalled: boolean,
	isGone: boolean,
	post: Post?, -- it stands guard somewhere
	onHurt: (player: Player?, much: number, isWeak: boolean, from: Vector3?) -> (),
}

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.new(0, RaidRules.MIDDLE, 0)
local MIDDLE, RADIUS = Vector3.new(0, 0, 60), 175
local WORKS = { Vector3.new(-23, 0, 44), Vector3.new(23, 0, 44) } -- the front it runs into with nobody about
local AGAIN = 2.5 -- seconds before a car costs the same one something again

local War = {}
War.list = {} :: { Machine }
local guards: { Machine } = {}
War.onPulse = nil :: ((seconds: number) -> ())?

type Pool = { at: Vector3, part: BasePart, left: number }
type Rocket = { at: Vector3, left: number }
type Mine = { at: Vector3, model: Model, flies: number, arms: number, left: number, fuse: number?, isGone: boolean }
local mines: { Mine } = {}
local pools: { Pool } = {} -- what burns on the ground
local rockets: { Rocket } = {} -- in the air
local burnt: Vector3? = nil -- where a tank of fuel went up, until the next step
local tick = 0

local random = Random.new()
local folder: Folder
local sent = 0
local walls = 0

local function set(model: Model, name: string, value: any)
	if model:GetAttribute(name) ~= value then
		model:SetAttribute(name, value)
	end
end

local function count(model: Model, name: string)
	model:SetAttribute(name, ((model:GetAttribute(name) or 0) :: number) + 1)
end

local function unseen(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Transparency = 1
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Parent = parent
	return p
end

local function drop(machine: Machine)
	machine.isGone = true
	local list = if machine.post then guards else War.list
	local at = table.find(list, machine)
	if at then
		table.remove(list, at)
	end
	Sidearm.drop(machine.model)
end

local function hurt(machine: Machine, player: Player?, much: number, isWeak: boolean, from: Vector3?, eye: Vector3?, way: Vector3?)
	if machine.isGone then
		return
	end
	local model, hull = machine.model, machine.hull
	if player then
		much *= Raid.credit(player, false) * (if Drops.isOn("Charge") then 1.5 else 1)
	end
	if from then
		local base = CFrame.lookAt(machine.at, machine.at + machine.look)
		local start = eye or from
		local line = way or (machine.body.Position - start)
		local zone, place = Rules.zone(machine.state, base:PointToObjectSpace(start), base:VectorToObjectSpace(line))
		if zone == "Shield" and model:GetAttribute("Mode") ~= "Limp" then
			much *= Rules.PLATE
			count(model, "Plated")
		elseif not way then
			much *= Rules.BLIND
		elseif isWeak then
			much *= Rules.WEAK
			model:SetAttribute("Soft", Rules.EYE[machine.state.kind])
			count(model, "SoftHits")
		elseif zone == "Soft" then
			model:SetAttribute("Soft", place)
			count(model, "SoftHits")
		else
			much *= Rules.ARMOR
			count(model, "Armored")
		end
	end
	if machine.post then
		machine.post.isRoused = true
	end
	hull.calm = 0
	hull.left = math.max(0, hull.left - much)
	model:SetAttribute("Health", hull.left / hull.most)
	if hull.left > 0 then
		model:SetAttribute("Hits", math.min(1 - hull.left / hull.most, 0.99))
		return
	end
	drop(machine)
	if machine.post then
		machine.post.fell()
	end
	if player then
		Raid.credit(player, true)
		Drops.fell(machine.at)
	end
	if machine.state.kind == "Scorcher" or machine.state.kind == "Sapper" then
		burnt = machine.at
	end
	if machine.state.kind == "Overseer" then
		-- Nobody tells the others what to do now.
		for _, other in War.list do
			if other.falls <= 0 and other.state.kind ~= "Overseer" then
				Rules.go(other.state, "Rest", Rules.CUT)
				count(other.model, "Cut")
			end
		end
	end
	set(model, "Phase", "Rest")
	set(model, "Mode", "Down")
	model:SetAttribute("Hits", 2)
	machine.body.CanCollide = false
	task.delay(Rules.DEAD_SECONDS, function()
		model:Destroy()
	end)
end

-- Whether its model is in the game.
function War.has(kind: Rules.Kind): boolean
	local all = ReplicatedStorage:FindFirstChild("WarModels")
	return all ~= nil and all:FindFirstChild(kind) ~= nil
end

function War.send(kind: Rules.Kind, from: Vector3, crew: number, day: number, times: number?): Machine
	Raid.look(folder)
	sent += 1
	local info = Rules.KINDS[kind]
	local ground = Workspace:Raycast(from + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0))
	local at = if ground then ground.Position else from
	local way = (MIDDLE - at) * FLAT
	local look = if way.Magnitude > 0.1 then way.Unit else Vector3.zAxis
	local middle = Vector3.new(0, Rules.MID[kind], 0)
	local cframe = CFrame.lookAt(at + middle, at + middle + look)
	local model = Instance.new("Model")
	model.Name = "WarMachine"
	local body = unseen(model, "Body", info.BODY * Rules.TALL[kind], cframe)
	local eye = unseen(model, "Eye", Vector3.new(1.2, 0.8, 0.6), cframe * CFrame.new(Rules.EYE[kind] * Rules.TALL[kind] - middle))
	eye.Massless = true
	local joint = Instance.new("WeldConstraint")
	joint.Part0, joint.Part1 = body, eye
	joint.Parent = eye
	model.PrimaryPart = body
	local hold = Instance.new("Attachment")
	hold.Parent = body
	local align = Instance.new("AlignPosition")
	align.Mode = Enum.PositionAlignmentMode.OneAttachment
	align.Attachment0 = hold
	align.ApplyAtCenterOfMass = true
	align.MaxForce = 1e6
	align.MaxVelocity = Rules.CHARGE * 1.4
	align.Responsiveness = 16
	align.Position = cframe.Position
	align.Parent = body
	local level = Instance.new("AlignOrientation")
	level.Mode = Enum.OrientationAlignmentMode.OneAttachment
	level.Attachment0 = hold
	level.MaxTorque = 1e6
	level.Responsiveness = 14
	level.CFrame = cframe.Rotation
	level.Parent = body
	model:SetAttribute("War", kind)
	model:SetAttribute("Mode", if kind == "Dropgun" then "Fall" else "Walk")
	model:SetAttribute("Phase", "Move")
	model.Parent = folder
	body:SetNetworkOwner(nil)
	body.CollisionGroup = "Machine" -- people are stopped by it (Raid.luau)
	body.CanCollide = kind ~= "Dropgun" -- not before it is there
	CollectionService:AddTag(model, "WarMachine")
	local hits = math.ceil(Rules.hits(kind, crew, day) * (times or 1))
	local machine: Machine
	machine = {
		state = Rules.new(kind),
		model = model,
		body = body,
		align = align,
		level = level,
		at = at,
		look = look,
		lean = if sent % 2 == 0 then 1 else -1,
		slot = 100 + sent,
		hull = { left = hits, most = hits, turret = 0, isHeavy = true },
		prey = nil,
		spot = at + look * 20,
		lostFor = 0,
		burstAt = 0,
		struck = {},
		shovedAt = {},
		crew = crew,
		left = 0,
		poolAt = 0,
		rammedAt = -100,
		side = if random:NextNumber() < 0.5 then 1 else -1,
		was = at,
		wasFor = 0,
		freeFor = 0,
		falls = if kind == "Dropgun" then math.huge else 0,
		stompIn = nil,
		stompAt = 0,
		hasCalled = false,
		isGone = false,
		onHurt = function(player: Player?, much: number, isWeak: boolean, where: Vector3?)
			hurt(machine, player, much, isWeak, where)
		end,
	}
	table.insert(War.list, machine)
	Sidearm.track(model, body, function(player: Player, blow: any)
		-- A weak place counts twice for anything else (Gunplay.WEAK). Not on these.
		hurt(machine, player, if blow.isWeak then blow.much / Gunplay.WEAK else blow.much, blow.isWeak, blow.from, blow.eye, blow.way)
	end, { weak = "Eye", takesBlow = true, reach = Rules.REACH[kind] })
	return machine
end

-- WHERE IT GOES -------------------------------------------------------------------------

local function around(machine: Machine): any
	local post = machine.post
	if post then
		return { list = guards, middle = post.middle, radius = Rules.POST_KEEPS }
	end
	return { list = War.list, middle = MIDDLE, radius = RADIUS }
end

-- Over the ground to there, but it turns no faster than so heavy a thing can.
local function walk(machine: Machine, to: Vector3, dt: number)
	local info = Rules.KINDS[machine.state.kind]
	if ((to - machine.at) * FLAT).Magnitude < 2 then
		return
	end
	local look, at = machine.look, machine.at
	-- It has to face that way first, more or less.
	local way = ((to - at) * FLAT).Unit
	local share = math.clamp(look:Dot(way) * 1.6 - 0.2, 0.15, 1)
	Raid.stalk(machine :: any, around(machine), to, dt * info.PACE / RaidRules.CHASE * share)
	local moved = (machine.at - at) * FLAT
	machine.look = Rules.turn(look, if moved.Magnitude > 0.01 then moved else way, info.TURN * dt)
	set(machine.model, "Mode", "Walk")
end

local function face(machine: Machine, to: Vector3, dt: number)
	machine.look = Rules.turn(machine.look, to - machine.at, Rules.KINDS[machine.state.kind].TURN * dt)
	set(machine.model, "Mode", "Stand")
end

local function spotOf(machine: Machine, place: Vector3): Vector3
	return (CFrame.lookAt(machine.at, machine.at + machine.look) * CFrame.new(place * Rules.TALL[machine.state.kind])).Position
end

-- The nearest, but it does not change its mind for a few steps.
local function choose(machine: Machine, crowd: { Near }, from: Vector3?): (Near?, number)
	local best: Near?, least = nil, math.huge
	for _, near in crowd do
		local far = ((near.root.Position - machine.at) * FLAT).Magnitude - (if near.player == machine.prey then 14 else 0)
		if from and not Raid.seenAt(from, near.player, near.root) then
			far += 60
		end
		if far < least then
			best, least = near, far
		end
	end
	machine.prey = best and best.player
	return best, if best then ((best.root.Position - machine.at) * FLAT).Magnitude else math.huge
end

-- How much faster its guns turn with somebody to tell it where.
local function led(machine: Machine): number
	return if machine.state.isLed then Rules.LED_SWEEP else 1
end

-- BREACHER --------------------------------------------------------------------------------

local function charge(machine: Machine, dt: number, crowd: { Near })
	local step = machine.look * Rules.CHARGE * dt
	local at = machine.at
	for _, near in crowd do
		local way = (near.root.Position - at) * FLAT
		local isAhead = way.Magnitude < 2 or way.Unit:Dot(machine.look) > 0.2
		if not machine.struck[near.player] and way.Magnitude < Rules.CHARGE_WIDE + step.Magnitude and isAhead and math.abs(near.root.Position.Y - at.Y) < 8 and Raid.clear(at + UP, near.root.Position) then
			machine.struck[near.player] = true
			count(machine.model, "Struck")
			Raid.strike(at, machine.look, near, Rules.KINDS.Breacher.HARM, Rules.KINDS.Breacher.RIDE)
		end
	end
	local ahead = machine.look * (step.Magnitude + 3)
	local low = Vector3.new(0, 1.6, 0)
	if Raid.clear(at + low, at + low + ahead) and Raid.clear(at + UP, at + UP + ahead) then
		local to = at + step
		local ground = Workspace:Raycast(to + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0))
		machine.at = if ground and ground.Position.Y < at.Y + 3 then Vector3.new(to.X, ground.Position.Y, to.Z) else to
		return
	end
	-- Into something: the door, the front of the base, or only a wall.
	count(machine.model, "Struck")
	local isDoor = DoorRules.isAt(at) or (math.abs(at.X) < DoorRules.HALF and math.abs(at.Z - DoorRules.Z) < 9)
	if isDoor and GarageDoor.isShut() then
		if GarageDoor.hit(Rules.DOOR) then
			HuntNews.say("The garage door is down. They are inside.", "Bad")
		end
	elseif at.Z > DoorRules.Z and at.Z < DoorRules.Z + 10 and math.abs(at.X) < 45 then
		walls += 1
	end
	Rules.go(machine.state, "Rest", Rules.KINDS.Breacher.REST + Rules.STUCK)
	set(machine.model, "Phase", "Rest")
end

local function breach(machine: Machine, dt: number, crowd: { Near })
	local state = machine.state
	if state.phase == "Act" then
		charge(machine, dt, crowd)
		if state.phase == "Act" then
			Rules.step(state, dt, false)
		end
		return
	elseif state.phase == "Rest" then
		Rules.step(state, dt, false)
		set(machine.model, "Mode", "Stand")
		return
	end
	local near, far = choose(machine, crowd)
	local goal: Vector3
	local isWall = false
	if near then
		goal = near.root.Position
		if DoorRules.isAcross(machine.at, goal) then
			far = math.huge
			if GarageDoor.isShut() then
				goal = Vector3.new(0, machine.at.Y, DoorRules.Z)
				far = ((goal - machine.at) * FLAT).Magnitude
				-- Straight before it, and then through.
				if math.abs(machine.at.X) > 2.5 or far < 9 then
					goal, far = Vector3.new(0, 0, DoorRules.Z + (18)), math.huge
				else
					isWall = true
				end
			else
				near = nil -- the others go in after them
			end
		elseif goal.Y - machine.at.Y > 8 then
			near = nil -- up on the roof: it cannot get at them, but it can get at what they stand on
		end
	end
	if not near and not isWall then
		local work = WORKS[machine.slot % 2 + 1]
		if ((work - machine.at) * FLAT).Magnitude > 4 and state.phase == "Move" then
			walk(machine, work, dt)
			Rules.step(state, dt, false)
			return
		end
		goal, far, isWall = Vector3.new(work.X, 0, DoorRules.Z), 10, true
	end
	local way = (goal - machine.at) * FLAT
	local isAimed = way.Magnitude > 0.1 and way.Unit:Dot(machine.look) > Rules.AIMED
	local isReady = far < Rules.KINDS.Breacher.RANGE and isAimed and (isWall or Raid.clear(machine.at + UP, Vector3.new(goal.X, machine.at.Y + 5, goal.Z)))
	if state.phase == "Warn" then
		face(machine, goal, dt * 0.6)
	elseif far > 13 and not isWall then
		walk(machine, goal, dt)
	else
		face(machine, goal, dt)
	end
	if Rules.step(state, dt, isReady) == "Act" then
		table.clear(machine.struck)
	end
end

-- LONGSHOT ------------------------------------------------------------------------------------

local function rail(machine: Machine, crowd: { Near })
	local info = Rules.KINDS.Longshot
	local from = spotOf(machine, Rules.EYES)
	local to = from + (machine.spot - from).Unit * info.RANGE
	local rides: { [Model]: boolean } = {}
	for _, near in crowd do
		local ride = Ride.of(near.root.Parent and near.root.Parent:FindFirstChildOfClass("Humanoid") :: any)
		if NestRules.isOnLine(near.root.Position, from, to, if ride then NestRules.RIDE_WIDTH else Rules.RAIL_WIDE) and Raid.seenAt(from, near.player, near.root) then
			if ride then
				if rides[ride.model] then
					continue -- one shot is one hole
				end
				rides[ride.model] = true
			end
			Raid.strike(near.root.Position - (to - from).Unit * 5, (to - from).Unit * FLAT, near, info.HARM, info.RIDE)
		end
	end
	count(machine.model, "Shots")
end

local function snipe(machine: Machine, dt: number, crowd: { Near })
	local state = machine.state
	local from = spotOf(machine, Rules.EYES)
	local near, far = choose(machine, crowd, from)
	local seen = near and Raid.seenAt(from, near.player, near.root)
	machine.lostFor = if seen then 0 else machine.lostFor + dt
	if state.phase == "Warn" then
		if near and seen then
			machine.spot = machine.spot:Lerp(seen, 1 - math.exp(-Rules.FINDS * led(machine) * dt))
		elseif machine.lostFor > 0.8 then
			-- Behind something: it looks for them from somewhere else.
			Rules.go(state, "Move")
			state.wait = 0.8
		end
		face(machine, machine.spot, dt)
	elseif state.phase == "Move" or state.phase == "Rest" then
		if not near then
			walk(machine, Vector3.new(0, 0, 95), dt)
		elseif far < Rules.NEAREST and Raid.clear(machine.at + UP, machine.at + UP + ((machine.at - near.root.Position) * FLAT).Unit * 6) then
			walk(machine, machine.at + ((machine.at - near.root.Position) * FLAT).Unit * 20, dt)
		elseif far > Rules.FARTHEST or (machine.lostFor > 1.5 and far > 22) then
			-- Not into the hall after them: it is far too tall for that.
			local to = near.root.Position
			walk(machine, if to.Z < DoorRules.Z then Vector3.new(math.clamp(to.X, -8, 8), 0, 62) else to, dt)
		else
			face(machine, near.root.Position, dt)
		end
	end
	local range = Rules.KINDS.Longshot.RANGE * StormRules.sight(Storm.thick())
	local what = Rules.step(state, dt, near ~= nil and seen ~= nil and far < range)
	if what == "Warn" and seen then
		-- It starts a good way off, and finds them.
		machine.spot = seen + Vector3.new(random:NextNumber(-9, 9), -2, random:NextNumber(-9, 9))
	elseif what == "Lock" and near then
		local ride = Ride.of(near.root.Parent and near.root.Parent:FindFirstChildOfClass("Humanoid") :: any)
		if ride and ride.root.AssemblyLinearVelocity.Magnitude > NestRules.RIDE_FROM then
			machine.spot = NestRules.lead(near.root.Position, ride.root.AssemblyLinearVelocity, ride.root.AssemblyAngularVelocity.Y, state.left)
		end
	elseif what == "Act" then
		rail(machine, crowd)
	end
end

-- TRACKER -----------------------------------------------------------------------------------------

-- A gun that fires along one line, round after round, at whoever is on it.
local function spray(machine: Machine, from: Vector3, dt: number, every: number, crowd: { Near })
	local info = Rules.KINDS[machine.state.kind]
	machine.burstAt -= dt
	while machine.burstAt <= 0 do
		machine.burstAt += every
		local to = from + (machine.spot - from).Unit * info.RANGE
		for _, other in crowd do
			local humanoid = other.root.Parent and other.root.Parent:FindFirstChildOfClass("Humanoid")
			local ride = Ride.of(humanoid)
			if humanoid and NestRules.isOnLine(other.root.Position, from, to, if ride then NestRules.RIDE_WIDTH else Rules.ROUND_WIDE) and Raid.seenAt(from, other.player, other.root) then
				Ride.harm(humanoid, info.HARM, other.root.Position, info.RIDE)
			end
		end
	end
end

local function track(machine: Machine, dt: number, crowd: { Near })
	local state = machine.state
	local info = Rules.KINDS.Tracker
	local from = spotOf(machine, Rules.GUNS)
	local near, far = choose(machine, crowd, from)
	local seen = near and Raid.seenAt(from, near.player, near.root)
	machine.lostFor = if seen then 0 else machine.lostFor + dt
	local isFiring = state.phase == "Act"
	if near then
		local goal = seen or near.root.Position
		machine.spot = Rules.sweep(from, machine.spot, goal, (if isFiring then Rules.SWEEP * led(machine) else Rules.SWEEP * 3) * dt)
		if not isFiring and (far > Rules.KEEPS + 12 or not seen) then
			walk(machine, if goal.Z < DoorRules.Z then Vector3.new(math.clamp(goal.X, -5, 5), 0, 52) else goal, dt)
		elseif far > Rules.KEEPS then
			walk(machine, goal, dt * 0.45) -- it rolls on slowly while it fires
		else
			face(machine, goal, dt * 0.6)
		end
	else
		walk(machine, Vector3.new(0, 0, 80), dt)
	end
	local what = Rules.step(state, dt, seen ~= nil and far < info.RANGE * StormRules.sight(Storm.thick()))
	if what == "Act" then
		machine.burstAt = 0
	end
	if state.phase ~= "Act" then
		return
	end
	spray(machine, from, dt, Rules.BURST, crowd)
end

-- SCORCHER ---------------------------------------------------------------------------------------

local function humanoidOf(near: Near): Humanoid?
	return near.root.Parent and near.root.Parent:FindFirstChildOfClass("Humanoid")
end

local function burnGround(at: Vector3)
	local ground = Workspace:Raycast(at + Vector3.new(0, 3, 0), Vector3.new(0, -14, 0))
	if not ground then
		return
	end
	for _, pool in pools do
		if (pool.at - ground.Position).Magnitude < Rules.POOL_WIDE * 0.8 then
			pool.left = Rules.POOL_SECONDS
			return
		end
	end
	if #pools >= Rules.POOL_MOST then
		(table.remove(pools, 1) :: Pool).part:Destroy()
	end
	local part = unseen(folder, "WarFire", Vector3.new(Rules.POOL_WIDE * 1.6, 0.4, Rules.POOL_WIDE * 1.6), CFrame.new(ground.Position + Vector3.new(0, 0.2, 0)))
	part.Anchored = true
	CollectionService:AddTag(part, "WarFire") -- client/WarMachines.luau sets it alight
	table.insert(pools, { at = ground.Position, part = part, left = Rules.POOL_SECONDS })
end

local function scorch(machine: Machine, dt: number, crowd: { Near })
	local state = machine.state
	local from = spotOf(machine, Rules.NOZZLE)
	local near, far = choose(machine, crowd, from)
	local seen = near and Raid.seenAt(from, near.player, near.root)
	local isFiring = state.phase == "Act"
	if near then
		local goal = seen or near.root.Position
		machine.spot = Rules.sweep(from, machine.spot, goal, (if isFiring then Rules.FLAME_SWEEP * led(machine) else 3) * dt)
		if state.phase == "Rest" then
			set(machine.model, "Mode", "Stand")
		elseif isFiring then
			-- It walks on into its own fire.
			machine.look = Rules.turn(machine.look, machine.spot - machine.at, Rules.KINDS.Scorcher.TURN * dt)
			if far > 13 then
				walk(machine, goal, dt * 0.45)
			else
				face(machine, machine.spot, dt)
			end
		elseif state.phase == "Warn" then
			face(machine, goal, dt)
		elseif far > 14 or not seen then
			walk(machine, if goal.Z < DoorRules.Z then Vector3.new(math.clamp(goal.X, -5, 5), 0, 48) else goal, dt)
		else
			face(machine, goal, dt)
		end
	else
		walk(machine, Vector3.new(0, 0, 66), dt)
	end
	if Rules.step(state, dt, seen ~= nil and far < Rules.KINDS.Scorcher.RANGE) == "Act" then
		machine.burstAt, machine.poolAt = 0, 0.3
	end
	if state.phase ~= "Act" then
		return
	end
	machine.burstAt -= dt
	while machine.burstAt <= 0 do
		machine.burstAt += Rules.FLAME_TICK
		for _, other in crowd do
			local humanoid = humanoidOf(other)
			if humanoid and Rules.isInFlame(from, machine.spot, other.root.Position) and Raid.seenAt(from, other.player, other.root) then
				Ride.harm(humanoid, Rules.KINDS.Scorcher.HARM, other.root.Position, Rules.KINDS.Scorcher.RIDE)
			end
		end
	end
	machine.poolAt -= dt
	if machine.poolAt <= 0 then
		machine.poolAt = Rules.POOL_EVERY
		local way = (machine.spot - from) * FLAT
		if way.Magnitude > 1 then
			local to = from + way.Unit * math.min(way.Magnitude + random:NextNumber(-3, 5), Rules.FLAME - 2)
			if Raid.clear(from, to) then
				burnGround(to)
			end
		end
	end
end

-- What goes on after them: fire on the ground, fuel, and rockets on their way.
local function aftermath(dt: number, crowd: { Near })
	tick += dt
	local isTick = tick >= Rules.FLAME_TICK
	if isTick then
		tick = 0
	end
	for index = #pools, 1, -1 do
		local pool = pools[index]
		pool.left -= dt
		if pool.left <= 0 then
			pool.part:Destroy()
			table.remove(pools, index)
		end
	end
	if isTick and #pools > 0 then
		for _, near in crowd do
			local humanoid = humanoidOf(near)
			for _, pool in pools do
				local way = near.root.Position - pool.at
				-- In a car they are over it.
				if humanoid and not Ride.of(humanoid) and (way * FLAT).Magnitude < Rules.POOL_WIDE and way.Y > 0 and way.Y < 5 then
					humanoid:TakeDamage(Rules.POOL_HARM)
					break -- two of them are no hotter
				end
			end
		end
	end
	local tank = burnt
	if tank then
		burnt = nil
		for _, near in crowd do
			local way = (near.root.Position - tank) * FLAT
			if way.Magnitude < Rules.TANK_WIDE and Raid.clear(tank + UP, near.root.Position) then
				Raid.strike(tank, if way.Magnitude > 0.1 then way.Unit else Vector3.zAxis, near, Rules.TANK_HARM, 0.6)
			end
		end
	end
	for index = #rockets, 1, -1 do
		local rocket = rockets[index]
		rocket.left -= dt
		if rocket.left > 0 then
			continue
		end
		table.remove(rockets, index)
		local rides: { [Model]: boolean } = {}
		for _, near in crowd do
			local much = Rules.rocket((near.root.Position - rocket.at).Magnitude)
			local humanoid = humanoidOf(near)
			if much > 0 and humanoid and Raid.clear(rocket.at + Vector3.new(0, 1.5, 0), near.root.Position) then
				local ride = Ride.of(humanoid)
				if ride then
					if rides[ride.model] then
						continue
					end
					rides[ride.model] = true
				end
				Ride.harm(humanoid, much, rocket.at, Rules.KINDS.Volley.RIDE)
			end
		end
	end
end

-- VOLLEY -----------------------------------------------------------------------------------------

local SKY = Vector3.new(0, 70, 0)

local function rocketTo(machine: Machine, crowd: { Near })
	local open = {}
	for _, near in crowd do
		if Raid.clear(near.root.Position + Vector3.new(0, 2, 0), near.root.Position + SKY) then
			table.insert(open, near)
		end
	end
	local to: Vector3
	if #open > 0 and machine.left % Rules.AIMED_EVERY == 0 then
		local near = open[random:NextInteger(1, #open)]
		-- Not quite where they will be: whoever keeps going is past it.
		to = near.root.Position + near.root.AssemblyLinearVelocity * FLAT * (Rules.FLIGHT * 0.35)
	else
		local turn, off = random:NextNumber(0, 2 * math.pi), Rules.SCATTER * math.sqrt(random:NextNumber())
		to = machine.spot + Vector3.new(math.cos(turn), 0, math.sin(turn)) * off
	end
	-- On whatever is under the sky there: a roof takes it for those inside.
	local ground = Workspace:Raycast(to + SKY, -SKY * 1.4)
	to = if ground then ground.Position else to
	table.insert(rockets, { at = to, left = Rules.FLIGHT })
	machine.model:SetAttribute("Rocket", to + Vector3.new(0, random:NextNumber(0, 0.01), 0)) -- never twice the same
end

local function bombard(machine: Machine, dt: number, crowd: { Near })
	local state = machine.state
	local info = Rules.KINDS.Volley
	local near, far = choose(machine, crowd)
	local isOpen = near ~= nil and Raid.clear(near.root.Position + Vector3.new(0, 2, 0), near.root.Position + SKY)
	if state.phase == "Warn" or state.phase == "Act" then
		face(machine, machine.spot, dt * 0.5)
	elseif not near then
		walk(machine, Vector3.new(0, 0, 105), dt)
	else
		local away = (machine.at - near.root.Position) * FLAT
		if far < Rules.STANDS[1] and Raid.clear(machine.at + UP, machine.at + UP + away.Unit * 7) then
			walk(machine, machine.at + away.Unit * 20, dt)
		elseif far > Rules.STANDS[2] then
			walk(machine, near.root.Position, dt)
		else
			face(machine, near.root.Position, dt)
		end
	end
	local what = Rules.step(state, dt, isOpen and far < info.RANGE and far > 20)
	if what == "Warn" and near then
		machine.spot = near.root.Position
	elseif what == "Act" then
		machine.left, machine.burstAt = Rules.rockets(machine.crew), 0
	end
	if state.phase == "Act" then
		machine.burstAt -= dt
		while machine.burstAt <= 0 and machine.left > 0 do
			machine.burstAt += info.ACT / Rules.rockets(machine.crew)
			machine.left -= 1
			rocketTo(machine, crowd)
		end
	end
end

-- CRUSHER ----------------------------------------------------------------------------------------

local function slam(machine: Machine, crowd: { Near })
	local info = Rules.KINDS.Crusher
	local at = machine.at + machine.look * Rules.HAMMER
	count(machine.model, "Struck")
	for _, near in crowd do
		local way = (near.root.Position - at) * FLAT
		if way.Magnitude < Rules.HAMMER_WIDE and math.abs(near.root.Position.Y - at.Y) < 7 and Raid.clear(machine.at + UP, near.root.Position) then
			Raid.strike(at, if way.Magnitude > 0.5 then way.Unit else machine.look, near, info.HARM * (1 - 0.45 * way.Magnitude / Rules.HAMMER_WIDE), info.RIDE)
		end
	end
	if math.abs(at.Z - DoorRules.Z) < 8 then
		if math.abs(at.X) < DoorRules.HALF + 3 and GarageDoor.isShut() then
			if GarageDoor.hit(Rules.HAMMER_DOOR) then
				HuntNews.say("The garage door is down. They are inside.", "Bad")
			end
		elseif math.abs(at.X) < 45 and machine.at.Z > DoorRules.Z then
			walls += 1
		end
	end
end

local function crush(machine: Machine, dt: number, crowd: { Near })
	local state = machine.state
	if state.phase == "Act" or state.phase == "Rest" then
		Rules.step(state, dt, false)
		set(machine.model, "Mode", "Stand")
		return
	end
	local near, far = choose(machine, crowd)
	local goal: Vector3?
	if near then
		local at = near.root.Position
		if DoorRules.isAcross(machine.at, at) then
			-- To the door, square before it. Once that is down the others go in after them.
			if GarageDoor.isShut() then
				goal = Vector3.new(0, 0, DoorRules.Z)
				far = if math.abs(machine.at.X) > 4 then math.huge else math.abs(machine.at.Z - DoorRules.Z)
				goal = if far == math.huge then Vector3.new(0, 0, DoorRules.Z + 20) else goal
			end
		elseif at.Y - machine.at.Y < 8 then
			goal = at
		end
	end
	if not goal then
		local work = WORKS[machine.slot % 2 + 1]
		goal, far = Vector3.new(work.X, 0, DoorRules.Z), ((machine.at - work) * FLAT).Magnitude + 9
	end
	local to = goal :: Vector3
	local way = (to - machine.at) * FLAT
	local isAimed = way.Magnitude > 0.1 and way.Unit:Dot(machine.look) > Rules.AIMED
	if state.phase == "Warn" then
		face(machine, to, dt * 0.5)
	elseif far > 11 then
		walk(machine, to, dt)
		for _, other in crowd do
			local off = (other.root.Position - machine.at) * FLAT
			local clock = os.clock()
			if off.Magnitude < Rules.SHOVE_WIDE and off.Magnitude > 0.1 and off.Unit:Dot(machine.look) > 0.5 and math.abs(other.root.Position.Y - machine.at.Y) < 6 and clock - (machine.shovedAt[other.player] or -100) > Rules.SHOVE_AGAIN then
				machine.shovedAt[other.player] = clock
				Raid.strike(machine.at, machine.look, other, Rules.SHOVE, 1)
			end
		end
	else
		face(machine, to, dt)
	end
	if Rules.step(state, dt, far < Rules.KINDS.Crusher.RANGE and isAimed) == "Act" then
		slam(machine, crowd)
	end
end

-- SAPPER -----------------------------------------------------------------------------------------

local function takeMine(mine: Mine, isBurst: boolean)
	if mine.isGone then
		return
	end
	mine.isGone = true
	local index = table.find(mines, mine)
	if index then
		table.remove(mines, index)
	end
	Sidearm.drop(mine.model)
	if isBurst then
		mine.model:SetAttribute("Burst", true) -- client/WarMachines.luau
	end
	task.delay(0.6, function()
		mine.model:Destroy()
	end)
end

-- Flat, and nothing on it: no car, no barrier, no lamp.
local function isEmpty(at: Vector3, wide: number): boolean
	for step = 0, 7 do
		local to = at + Vector3.new(math.cos(step * math.pi / 4), 0, math.sin(step * math.pi / 4)) * (if step % 2 == 0 then wide else wide * 0.56)
		local hit = Workspace:Raycast(to + Vector3.new(0, 45, 0), Vector3.new(0, -60, 0))
		if not hit or math.abs(hit.Position.Y - at.Y) > 0.8 then
			return false
		end
	end
	return true
end

local function throwMine(machine: Machine, to: Vector3)
	-- Never on a car or inside one, where nobody would see it.
	local ground: RaycastResult?
	for try = 0, 5 do
		local aside = if try == 0 then Vector3.zero else Vector3.new(math.cos(try * 1.3), 0, math.sin(try * 1.3)) * (2 + try * 1.4)
		local hit = Workspace:Raycast(to + aside + Vector3.new(0, 9, 0), Vector3.new(0, -26, 0))
		if hit and isEmpty(hit.Position, 2) then
			ground = hit
			break
		end
	end
	if not ground then
		return
	end
	while #mines >= Rules.MINE_MOST + machine.crew - 1 do
		takeMine(mines[1], false)
	end
	local model = Instance.new("Model")
	model.Name = "WarMine"
	local body = unseen(model, "Body", Vector3.new(1.9, 0.8, 1.9), CFrame.new(ground.Position + Vector3.new(0, 0.4, 0)))
	body.Anchored = true
	model.PrimaryPart = body
	model:SetAttribute("From", spotOf(machine, Rules.HAND))
	model.Parent = folder
	local mine: Mine = { at = ground.Position, model = model, flies = Rules.MINE_FLIGHT, arms = Rules.MINE_ARMS, left = Rules.MINE_SECONDS, fuse = nil, isGone = false }
	table.insert(mines, mine)
	Sidearm.track(model, body, function()
		if mine.flies <= 0 then
			mine.fuse = 0
		end
	end, { takesBlow = true })
	CollectionService:AddTag(model, "WarMine")
end

local function blow(mine: Mine, crowd: { Near })
	takeMine(mine, true)
	local at = mine.at + Vector3.new(0, 1.5, 0)
	local rides: { [Model]: boolean } = {}
	for _, near in crowd do
		local way = near.root.Position - mine.at
		local much = Rules.mine(way.Magnitude)
		if much > 0 and Raid.clear(at, near.root.Position) then
			local ride = Ride.of(humanoidOf(near))
			if ride then
				if rides[ride.model] then
					continue
				end
				rides[ride.model] = true
			end
			Raid.strike(mine.at, if (way * FLAT).Magnitude > 0.1 then (way * FLAT).Unit else Vector3.zAxis, near, much, Rules.KINDS.Sapper.RIDE)
		end
	end
	for _, machine in table.clone(War.list) do
		if machine.falls <= 0 and ((machine.at - mine.at) * FLAT).Magnitude < Rules.MINE_WIDE then
			hurt(machine, nil, Rules.MINE_OWN, false)
		end
	end
	for _, other in mines do
		if (other.at - mine.at).Magnitude < Rules.MINE_WIDE * 0.7 and other.flies <= 0 then
			other.fuse = math.min(other.fuse or 1, 0.15)
		end
	end
end

local function stepMines(dt: number, crowd: { Near })
	for _, mine in table.clone(mines) do
		if mine.isGone then
			continue
		elseif mine.flies > 0 then
			mine.flies -= dt
			continue
		end
		mine.arms -= dt
		mine.left -= dt
		local fuse = mine.fuse
		if fuse then
			mine.fuse = fuse - dt
			if fuse - dt <= 0 then
				blow(mine, crowd)
			end
		elseif mine.left <= 0 then
			takeMine(mine, false)
		elseif mine.arms <= 0 then
			for _, near in crowd do
				local way = near.root.Position - mine.at
				if (way * FLAT).Magnitude < Rules.MINE_NEAR and math.abs(way.Y) < 6 then
					mine.fuse = Rules.MINE_FUSE
					mine.model:SetAttribute("Hot", true)
					break
				end
			end
		end
	end
end

local function sap(machine: Machine, dt: number, crowd: { Near })
	local state = machine.state
	local near, far = choose(machine, crowd)
	local goal = if near then near.root.Position else Vector3.new(0, 0, 66)
	local isInside = goal.Z < DoorRules.Z
	if isInside then
		-- It makes sure that nobody comes out there.
		goal = Vector3.new(math.clamp(goal.X, -12, 12), 0, DoorRules.Z + 14)
		far = ((goal - machine.at) * FLAT).Magnitude
	end
	if state.phase == "Warn" or state.phase == "Act" then
		set(machine.model, "Mode", "Stand")
	else
		machine.wasFor += dt
		machine.freeFor -= dt
		if machine.wasFor > 0.9 then
			if ((machine.at - machine.was) * FLAT).Magnitude < 4 and machine.freeFor <= 0 then
				-- Between a fence and a hut, or up against something: out of there, and round the
				-- other way.
				machine.side, machine.freeFor = -machine.side, 2.2
			end
			machine.was, machine.wasFor = machine.at, 0
		end
		local out = (machine.at - goal) * FLAT
		if far > Rules.CIRCLE * 1.6 or (machine.freeFor > 0 and far > Rules.CIRCLE * 0.6) or out.Magnitude < 0.1 then
			walk(machine, goal, dt)
		else
			-- Round them, never straight at them. Nearer where there is something in the way.
			local angle = math.atan2(out.X, out.Z) + machine.side * 0.7
			local round = Vector3.new(math.sin(angle), 0, math.cos(angle))
			local up = goal * FLAT + Vector3.new(0, machine.at.Y, 0) + UP
			local wide = if Raid.clear(up, up + round * Rules.CIRCLE) then Rules.CIRCLE else Rules.CIRCLE * 0.7
			local to = goal + round * wide
			if to.Z < DoorRules.Z + 7 then
				machine.side = -machine.side
				to = Vector3.new(to.X, to.Y, DoorRules.Z + 9)
			end
			walk(machine, to, dt)
		end
	end
	local isReady = near ~= nil and far < Rules.KINDS.Sapper.RANGE and Raid.clear(machine.at + UP, Vector3.new(goal.X, machine.at.Y + 5, goal.Z))
	local what = Rules.step(state, dt, isReady)
	if near and state.phase == "Warn" then
		machine.spot = goal
	elseif what == "Act" then
		local drift = if near and not isInside then near.root.AssemblyLinearVelocity * FLAT else Vector3.zero
		local ahead = drift * (Rules.MINE_FLIGHT + 0.4)
		ahead = if ahead.Magnitude > 26 then ahead.Unit * 26 else ahead -- as far as somebody runs
		local first = random:NextNumber(0, 2 * math.pi)
		local count = Rules.mines(machine.crew)
		for index = 1, count do
			local angle = first + index / count * 2 * math.pi
			-- Never on them: around where they will be.
			throwMine(machine, machine.spot + ahead + Vector3.new(math.sin(angle), 0, math.cos(angle)) * random:NextNumber(6.5, 10))
		end
		machine.model:SetAttribute("Shots", ((machine.model:GetAttribute("Shots") or 0) :: number) + 1)
	end
end

-- BLACKOUT ---------------------------------------------------------------------------------------

local function pulse(machine: Machine, crowd: { Near })
	local info = Rules.KINDS.Blackout
	count(machine.model, "Shots")
	RoofTurret.cut(Rules.DARK)
	if War.onPulse then
		War.onPulse(Rules.DARK)
	end
	local from = spotOf(machine, Vector3.new(0, 8, -2))
	local rides: { [Model]: boolean } = {}
	for _, near in crowd do
		local far = ((near.root.Position - machine.at) * FLAT).Magnitude
		local humanoid = humanoidOf(near)
		if far < Rules.PULSE_WIDE and humanoid and Raid.seenAt(from, near.player, near.root) then
			local ride = Ride.of(humanoid)
			if ride then
				if rides[ride.model] then
					continue
				end
				rides[ride.model] = true
			end
			Ride.harm(humanoid, info.HARM * (1 - 0.5 * far / Rules.PULSE_WIDE), machine.at, info.RIDE)
		end
	end
end

local function blackout(machine: Machine, dt: number, crowd: { Near })
	local state = machine.state
	local near, far = choose(machine, crowd)
	local goal = if near then near.root.Position else Vector3.new(0, 0, DoorRules.Z)
	if state.phase == "Warn" or state.phase == "Act" then
		face(machine, goal, dt * 0.5)
	elseif goal.Z < DoorRules.Z then
		goal = Vector3.new(math.clamp(machine.at.X, -14, 14), 0, DoorRules.Z + 34)
		if ((goal - machine.at) * FLAT).Magnitude > 4 then
			walk(machine, goal, dt)
		else
			face(machine, Vector3.new(0, 0, DoorRules.Z), dt)
		end
	elseif far > Rules.BEHIND then
		walk(machine, goal, dt)
	elseif far < Rules.BEHIND * 0.6 and Raid.clear(machine.at + UP, machine.at + UP + ((machine.at - goal) * FLAT).Unit * 7) then
		walk(machine, machine.at + ((machine.at - goal) * FLAT).Unit * 20, dt)
	else
		face(machine, goal, dt)
	end
	machine.spot = goal
	if Rules.step(state, dt, near ~= nil and far < Rules.KINDS.Blackout.RANGE) == "Act" then
		pulse(machine, crowd)
	end
end

-- DROPGUN ----------------------------------------------------------------------------------------

-- Where it comes down: next to somebody, under the open sky, and on nobody.
local function landing(machine: Machine, crowd: { Near }): Vector3
	local near = choose(machine, crowd)
	local around = if near and near.root.Position.Z > DoorRules.Z + 4 then near.root.Position else Vector3.new(0, 0, DoorRules.Z + 26)
	local best = Vector3.new(0, 0, DoorRules.Z + 32) -- on the drive: nothing stands there
	local second: Vector3?
	for _ = 1, 24 do
		local angle = random:NextNumber(0, 2 * math.pi)
		local to = around + Vector3.new(math.sin(angle), 0, math.cos(angle)) * random:NextNumber(Rules.LANDS[1], Rules.LANDS[2])
		local top = Vector3.new(to.X, around.Y + 70, to.Z)
		local ground = Workspace:Raycast(top, Vector3.new(0, -100, 0))
		local isFree = ground ~= nil and to.Z > DoorRules.Z + 10 and math.abs(ground.Position.Y - around.Y) < 7
		for _, other in crowd do
			isFree = isFree and ((other.root.Position - to) * FLAT).Magnitude > Rules.LAND_WIDE + 1
		end
		for _, other in War.list do
			isFree = isFree and (other == machine or ((other.at - to) * FLAT).Magnitude > 9)
		end
		if isFree and ground and isEmpty(ground.Position, 4.6) then
			-- It never gets away from there: not behind a sign, where it sees nobody.
			if not near or around ~= near.root.Position or Raid.clear(ground.Position + Rules.TWINS, around) then
				return ground.Position
			end
			second = second or ground.Position
		end
	end
	if second then
		return second
	end
	local ground = Workspace:Raycast(best + Vector3.new(0, 70, 0), Vector3.new(0, -100, 0))
	return if ground then ground.Position else best
end

local function dropgun(machine: Machine, dt: number, crowd: { Near })
	local state = machine.state
	if machine.falls == math.huge then
		machine.falls = Rules.FALL
		machine.at = landing(machine, crowd)
		machine.spot = machine.at + machine.look * 20
		machine.body.CFrame = CFrame.lookAt(machine.at, machine.at + machine.look) + Vector3.new(0, Rules.MID.Dropgun, 0)
		machine.model:SetAttribute("Land", machine.at)
		return
	elseif machine.falls > 0 then
		machine.falls -= dt
		if machine.falls > 0 then
			return
		end
		machine.body.CanCollide = true
		set(machine.model, "Mode", "Stand")
		count(machine.model, "Struck")
		for _, near in crowd do
			local way = (near.root.Position - machine.at) * FLAT
			if way.Magnitude < Rules.LAND_WIDE and math.abs(near.root.Position.Y - machine.at.Y) < 9 then
				Raid.strike(machine.at, if way.Magnitude > 0.1 then way.Unit else machine.look, near, Rules.LAND_HARM, 1)
			end
		end
	end
	set(machine.model, "Mode", "Stand")
	local from = spotOf(machine, Rules.TWINS)
	local near, far = choose(machine, crowd, from)
	local seen = near and Raid.seenAt(from, near.player, near.root)
	local isFiring = state.phase == "Act"
	if near then
		machine.spot = Rules.sweep(from, machine.spot, seen or near.root.Position, (if isFiring then Rules.TWIN_SWEEP * led(machine) else 3) * dt)
	end
	if Rules.step(state, dt, seen ~= nil and far < Rules.KINDS.Dropgun.RANGE * StormRules.sight(Storm.thick())) == "Act" then
		machine.burstAt = 0
	end
	if state.phase == "Act" then
		spray(machine, from, dt, Rules.TWIN_BURST, crowd)
	end
end

-- OVERSEER ---------------------------------------------------------------------------------------

-- One round out of its cannon: whatever the line meets, and what stands near that.
local function shell(machine: Machine, from: Vector3, crowd: { Near })
	local info = Rules.KINDS.Overseer
	local way = (machine.spot - from).Unit * info.RANGE
	local hit = Workspace:Raycast(from, way)
	local at = if hit then hit.Position else from + way
	machine.model:SetAttribute("Shell", at) -- client/WarMachines.luau
	count(machine.model, "Shots")
	local over = at - way.Unit * 0.6 + Vector3.new(0, 1, 0)
	local rides: { [Model]: boolean } = {}
	for _, near in crowd do
		local to = near.root.Position
		local much = Rules.shell((to - at).Magnitude)
		if much > 0 and (Raid.clear(over, to) or (to - at).Magnitude < 3) then
			local ride = Ride.of(humanoidOf(near))
			if ride then
				if rides[ride.model] then
					continue
				end
				rides[ride.model] = true
			end
			Raid.strike(at, if ((to - at) * FLAT).Magnitude > 0.1 then ((to - at) * FLAT).Unit else way.Unit * FLAT, near, much, info.RIDE)
		end
	end
end

local function stomp(machine: Machine, crowd: { Near })
	count(machine.model, "Struck")
	for _, near in crowd do
		local way = (near.root.Position - machine.at) * FLAT
		if way.Magnitude < Rules.STOMP_WIDE and math.abs(near.root.Position.Y - machine.at.Y) < 7 and Raid.clear(machine.at + UP, near.root.Position) then
			Raid.strike(machine.at, if way.Magnitude > 0.1 then way.Unit else machine.look, near, Rules.STOMP_HARM * (1 - 0.5 * way.Magnitude / Rules.STOMP_WIDE), 1)
		end
	end
end

local function oversee(machine: Machine, dt: number, crowd: { Near })
	local state = machine.state
	local info = Rules.KINDS.Overseer
	local from = spotOf(machine, Rules.SHELLS)
	local near, far = choose(machine, crowd, from)
	local seen = near and Raid.seenAt(from, near.player, near.root)
	if not machine.hasCalled and machine.hull.left < machine.hull.most * Rules.CALLS_AT then
		machine.hasCalled = true
		count(machine.model, "Calls")
		if War.has("Dropgun") and near then
			for _ = 1, Rules.calls(machine.crew) do
				War.send("Dropgun", machine.at, machine.crew, 1, Rules.CALLED)
			end
		end
	end
	-- Its foot, for who thinks that it is safe right under it.
	machine.stompAt -= dt
	local isUp = machine.stompIn
	if isUp then
		machine.stompIn = isUp - dt
		if isUp - dt <= 0 then
			machine.stompIn = nil
			stomp(machine, crowd)
		end
	elseif machine.stompAt <= 0 and near and far < Rules.STOMP_NEAR and math.abs(near.root.Position.Y - machine.at.Y) < 7 then
		machine.stompIn, machine.stompAt = Rules.STOMP_WARN, Rules.STOMP_AGAIN
		count(machine.model, "Stomps")
	end
	local isFiring = state.phase == "Act"
	if near then
		local goal = seen or near.root.Position
		-- At their feet: that is where it goes up.
		machine.spot = Rules.sweep(from, machine.spot, goal - Vector3.new(0, 2, 0), (if isFiring then Rules.SHELL_SWEEP else 3) * dt)
		if machine.stompIn or state.phase == "Rest" then
			set(machine.model, "Mode", "Stand")
		elseif isFiring or state.phase == "Warn" then
			face(machine, goal, dt * 0.7)
		elseif far > Rules.STANDS_OFF[2] or (not seen and far > Rules.STANDS_OFF[1]) then
			walk(machine, if goal.Z < DoorRules.Z then Vector3.new(math.clamp(goal.X, -8, 8), 0, DoorRules.Z + 32) else goal, dt)
		else
			face(machine, goal, dt)
		end
	elseif not machine.stompIn then
		walk(machine, Vector3.new(0, 0, 90), dt)
	end
	if Rules.step(state, dt, seen ~= nil and far < info.RANGE * StormRules.sight(Storm.thick())) == "Act" then
		machine.burstAt = 0
	end
	if state.phase == "Act" then
		machine.burstAt -= dt
		if machine.burstAt <= 0 then
			machine.burstAt += Rules.SHELL_EVERY
			shell(machine, from, crowd)
		end
	end
end

local THINK: { [Rules.Kind]: (Machine, number, { Near }) -> () } = { Breacher = breach, Longshot = snipe, Tracker = track, Scorcher = scorch, Volley = bombard, Crusher = crush, Sapper = sap, Blackout = blackout, Dropgun = dropgun, Overseer = oversee }

-- A car at speed costs it something, and the car a good deal more. None of them falls over.
local function ram(list: { Machine })
	local cars: { Instance } = CollectionService:GetTagged("TownCar")
	for _, name in { "Car", "Truck" } do
		local car = Workspace:FindFirstChild(name)
		if car then
			table.insert(cars, car)
		end
	end
	local clock = os.clock()
	for _, car in cars do
		local chassis = car:FindFirstChild("Chassis")
		if not chassis or not chassis:IsA("BasePart") or chassis.AssemblyLinearVelocity.Magnitude < RaidRules.RAM_SPEED then
			continue
		end
		for _, machine in table.clone(list) do
			if machine.falls <= 0 and clock - machine.rammedAt > AGAIN and ((machine.at - chassis.Position) * FLAT).Magnitude < RaidRules.RAM_REACH and math.abs(chassis.Position.Y - machine.at.Y) < 8 then
				machine.rammedAt = clock
				local before = car:GetAttribute("Slam")
				car:SetAttribute("Slam", Vector2.new((if typeof(before) == "Vector2" then before.X else 0) + 1, ThrowRules.HEAVY_KEEPS))
				if car.Name == "Car" then
					CarDamage.hit(ThrowRules.HEAVY_DENT, chassis.Position:Lerp(machine.at + Vector3.new(0, 3, 0), 0.5))
				else
					VehicleHull.hit(car :: Model, ThrowRules.HEAVY_DENT)
				end
				count(machine.model, "Struck")
				hurt(machine, nil, machine.hull.most * Rules.KINDS[machine.state.kind].RAMMED, false)
			end
		end
	end
end

local function mend(machine: Machine, dt: number)
	if RaidRules.mend(machine.hull, dt) then
		local shown = math.floor(machine.hull.left / machine.hull.most * 20) / 20
		if shown > ((machine.model:GetAttribute("Health") or 1) :: number) then
			machine.model:SetAttribute("Health", shown)
		end
	end
end

local function show(machine: Machine)
	set(machine.model, "Phase", machine.state.phase)
	if machine.state.kind ~= "Breacher" then
		set(machine.model, "Spot", machine.spot)
	end
	machine.align.Position = machine.at + Vector3.new(0, Rules.MID[machine.state.kind], 0)
	machine.level.CFrame = CFrame.lookAt(Vector3.zero, machine.look)
end

-- Gives back how many times the front of the base was run into.
function War.step(dt: number, crowd: { Near }): number
	aftermath(dt, crowd)
	stepMines(dt, crowd)
	if #War.list == 0 then
		return 0
	end
	walls = 0
	Raid.look(folder)
	ram(War.list)
	local isLed = false
	for _, machine in War.list do
		isLed = isLed or machine.state.kind == "Overseer"
	end
	for _, machine in table.clone(War.list) do
		machine.state.isLed = isLed and machine.state.kind ~= "Overseer"
		if machine.isGone then
			continue
		end
		local model = machine.model
		mend(machine, dt)
		if Drops.isOn("Pulse") and machine.falls <= 0 then
			set(model, "Mode", "Limp")
			Rules.go(machine.state, "Move")
		else
			THINK[machine.state.kind](machine, dt, crowd)
		end
		show(machine)
	end
	return walls
end

-- STANDING GUARD ------------------------------------------------------------------------------

function War.guard(kind: Rules.Kind, at: Vector3, middle: Vector3, crew: number, day: number, fell: () -> (), sees: number?): Machine
	local machine = War.send(kind, at, crew, day)
	table.remove(War.list, table.find(War.list, machine))
	table.insert(guards, machine)
	machine.post = { at = machine.at, middle = middle, isRoused = false, sees = sees or Rules.POST_SEES, fell = fell }
	local out = (at - middle) * FLAT
	if out.Magnitude > 0.1 then
		machine.look = out.Unit
		machine.spot = machine.at + machine.look * 20
	end
	set(machine.model, "Mode", "Stand")
	return machine
end

-- It stands there until somebody comes near or shoots. Then it goes for them, as far as it keeps.
function War.stepGuards(dt: number, crowd: { Near })
	if #guards == 0 then
		return
	end
	Raid.look(folder)
	ram(guards)
	for _, machine in table.clone(guards) do
		local post = machine.post
		if machine.isGone or not post then
			continue
		end
		mend(machine, dt)
		local near = {}
		for _, one in crowd do
			if ((one.root.Position - post.middle) * FLAT).Magnitude < (if post.isRoused then Rules.POST_ROUSED else post.sees) then
				table.insert(near, one)
			end
		end
		local isBusy = machine.state.phase == "Act" -- a charge goes on to its end
		if Drops.isOn("Pulse") then
			set(machine.model, "Mode", "Limp")
			Rules.go(machine.state, "Move")
		elseif #near > 0 or isBusy then
			post.isRoused = true
			THINK[machine.state.kind](machine, dt, near)
		else
			post.isRoused = false
			machine.prey = nil
			if machine.state.phase ~= "Move" then
				Rules.go(machine.state, "Move")
			end
			if ((post.at - machine.at) * FLAT).Magnitude > 4 then
				walk(machine, post.at, dt)
			else
				face(machine, machine.at + (post.at - post.middle) * FLAT, dt)
			end
			machine.spot = machine.at + machine.look * 20 + UP
		end
		show(machine)
	end
end

function War.isOnGuard(): boolean
	return #guards > 0
end

function War.dismiss(machine: Machine)
	if not machine.isGone then
		drop(machine)
		machine.model:Destroy()
	end
end

function War.fall()
	for _, machine in table.clone(War.list) do
		hurt(machine, nil, machine.hull.most * 10, false)
	end
	for _, mine in table.clone(mines) do
		takeMine(mine, false)
	end
end

function War.clear()
	for _, pool in pools do
		pool.part:Destroy()
	end
	table.clear(pools)
	table.clear(rockets)
	for _, mine in table.clone(mines) do
		mine.isGone = true
		Sidearm.drop(mine.model)
		mine.model:Destroy()
	end
	table.clear(mines)
	burnt = nil
	for _, machine in table.clone(War.list) do
		drop(machine)
		machine.model:Destroy()
	end
end

function War.build(room: Instance)
	folder = Instance.new("Folder")
	folder.Name = "WarMachines"
	folder.Parent = room
end

return War
