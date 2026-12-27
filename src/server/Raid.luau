--!strict
-- EON's walkers and the two white ones that are ours (the rules are in
-- shared/RaidRules.luau). Hazards.luau starts a raid as it does any other trouble.
--
--   Raid.build(room, hooks)     once: the boxes on the wall, and ours
--   Raid.begin(item, crew)      they come
--   Raid.clash(kind, other)     two that would not be fair together
--   Raid.pack(folder, middle, radius), Raid.hunt(...)
--                               somewhere else: ones without a gun, after whoever is near
--   Raid.flicker(), turnGuard(), stepGuard(), giveBack(), resetGuards()
--                               one of ours that goes over to EON (Turncoat.luau)
--
-- What is moved here is one block for each, that nobody sees. The machine itself is drawn
-- by every client (client/Walkers.luau), so its legs are smooth and cost the server
-- nothing. A client reads this off its model, tagged "Walker":
--   Ours       true on the white ones
--   Mode       "Walk", "Work", "Pound" (on a door or a desk), "Fight", "Limp", "Down", "Stand"
--   Turret     false once it is off
--   Heavy      true on the big ones, Quick on the runners
--   Swing      goes up by one as it lifts its arms for a blow
--   Aim, Target   as on a guard of the hideout (Nest.luau)
-- And on the round: RaidMast, how many masts have stood on the roof, while one does.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsService = game:GetService("PhysicsService")
local Workspace = game:GetService("Workspace")

local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local MindRules = require(ReplicatedStorage.Shared.MindRules)
local DoorRules = require(ReplicatedStorage.Shared.DoorRules)
local NestRules = require(ReplicatedStorage.Shared.NestRules)
local StormRules = require(ReplicatedStorage.Shared.StormRules)
local RaidRules = require(ReplicatedStorage.Shared.RaidRules)
local DuelRules = require(ReplicatedStorage.Shared.DuelRules)
local ThrowRules = require(ReplicatedStorage.Shared.ThrowRules)
local TurncoatRules = require(ReplicatedStorage.Shared.TurncoatRules)
local CarDamage = require(script.Parent.CarDamage)
local GarageDoor = require(script.Parent.GarageDoor)
local Kit = require(script.Parent.DecorKit)
local Ride = require(script.Parent.Ride)
local Sidearm = require(script.Parent.Sidearm)
local VehicleHull = require(script.Parent.VehicleHull)
local Storm = require(script.Parent.Storm)

export type Item = {
	endsAt: number,
	at: Vector3,
	level: number,
	what: string?,
	step: (dt: number) -> boolean,
	finish: () -> (),
}
export type Hooks = {
	folder: Folder,
	round: Instance,
	push: (from: Vector3, player: Player, strength: number) -> (),
	rootOf: (player: Player) -> BasePart?,
	damage: (amount: number, kind: string) -> (),
	burn: (at: Vector3) -> (),
	isOn: () -> boolean,
	isEasy: () -> boolean,
	oneShot: () -> boolean,
	reward: (player: Player, amount: number) -> (),
	say: (text: string, tone: "Good" | "Bad" | "Plain") -> (),
}
type Frame = { model: Model, body: Part, align: AlignPosition, level: AlignOrientation, line: Beam, far: Attachment }
type Walker = {
	frame: Frame,
	slot: number,
	side: number, -- -1 came from the west, 1 from the east
	at: Vector3, -- on the floor
	look: Vector3,
	job: RaidRules.JobName?,
	route: { Vector3 },
	hull: RaidRules.Hull,
	aim: NestRules.Aim,
	person: Player?, -- its line is on them
	friend: Friend?, -- or on one of ours
	spot: Vector3, -- the end of its line
	offAt: number,
	swings: number,
	blowAt: number, -- when lifted arms come down, or 0
	restAt: number,
	isGone: boolean,
	pack: Pack?, -- away from the base
	mind: MindRules.Mind,
	dodgedAt: Vector3?, -- where it left its way to step aside
	isHeavy: boolean,
	isQuick: boolean,
	shots: number, -- it has fired in a row
	lean: number, -- which side it went round the last thing on
	lostFor: number, -- seconds that it has seen nobody, away from the base
	foe: Player?, -- who shot it, and it goes after them
	foeTill: number,
	grip: Weld?, -- it hangs on a car
	safeTill: number, -- a car threw it: in the air until then
	riseAt: number, -- and on its back until then
	upAt: number, -- and on its feet from then on
	duel: Friend?, -- has hold of one of ours (DuelRules.luau)
	slamTill: number, -- it has just thrown that down
}
type Near = { player: Player, root: BasePart }
export type Pack = {
	list: { Walker },
	folder: Instance,
	middle: Vector3, -- it stays this near to
	radius: number,
	send: (from: Vector3, crew: number, isHeavy: boolean?, isQuick: boolean?, isArmed: boolean?) -> (),
	reach: number?, -- how far those with a turret shoot
	aimAt: number?, -- none of them takes aim before this
	step: (dt: number, crowd: { Near }) -> (),
	count: () -> number,
	clear: () -> (),
	dropOne: () -> boolean,
	due: number, -- still to come (Raid.hunt)
	-- What else they do, after each step of each (PadWalkers.luau). May say the mode.
	after: ((walker: Walker, isBusy: boolean, dt: number) -> string?)?,
	-- Where to go first on the way somewhere (indoors), and how far off it sees anybody.
	via: ((at: Vector3, to: Vector3, walker: Walker) -> Vector3)?,
	sees: number?,
	crowds: ((walker: Walker, near: Near) -> number)?, -- studs further off that somebody seems, when others are after them
	rest: number?, -- after a blow. It stands still for that long
	fell: ((at: Vector3) -> ())?, -- somebody felled one
	harder: (() -> number)?, -- times as much from every shot
	isStunned: (() -> boolean)?, -- all of them hang limp now
	holds: boolean?, -- one that is shot may leave its work for whoever did it
	isWild: boolean?, -- and now all of them come for anybody on their side of the front wall
	isHeld: ((walker: Walker) -> boolean)?, -- it cannot move at all now (Prowler.luau)
	-- A car goes through it. True: it has got hold of that (Raid.grab), and `rides` sees to
	-- it from then on, until Raid.letGo or Raid.throw.
	grabs: ((walker: Walker, chassis: BasePart) -> boolean)?,
	rides: ((walker: Walker, dt: number) -> ())?,
	struck: ((walker: Walker, chassis: BasePart) -> ())?, -- a car went through it, and it flew
}
type Friend = { frame: Frame, at: Vector3, look: Vector3, left: number, restAt: number, offAt: number, isDown: boolean, isTaken: boolean, isLost: boolean, isTough: boolean, coat: Pack?, limpTill: number, stands: Vector3, with: Player?, isWalking: boolean, lostFor: number, stuckFor: number, lean: number, duel: Duel?, duelAt: number, slamTill: number, riseAt: number, upAt: number }
-- `a` and `b`: where ours and EON's stood when it began, `way` from the one to the other.
type Duel = { walker: Walker, at: number, a: Vector3, b: Vector3, way: Vector3, seed: number, wins: boolean }
type Box = { model: Model, job: RaidRules.Job, left: number, lid: Part, lamp: Part, light: PointLight, sparks: ParticleEmitter, smoke: ParticleEmitter, shut: CFrame }
type Mast = { model: Model, at: Vector3, left: number, pressedAt: number }

local RED, BRIGHT, BLUE = Color3.fromRGB(255, 40, 25), Color3.fromRGB(255, 120, 90), Color3.fromRGB(90, 170, 255)
local FLASH = Color3.fromRGB(255, 235, 225)
local MIDDLE = Vector3.new(0, RaidRules.MIDDLE, 0)
local FLAT = Vector3.new(1, 0, 1)
local ANGRY = Color3.fromRGB(255, 70, 44)
local SOLID = "Machine"
local CALM = Color3.fromRGB(96, 190, 110)
local DEAD_SECONDS = 6 -- a wreck lies there this long

local Raid = {}

local hooks: Hooks
local random = Random.new()
local walkers: { Walker } = {}
local friends: { Friend } = {}
local posts: Folder -- what they are in
local boxes: { [string]: Box } = {}
local raids = 0 -- how many there have been, so that nothing late belongs to the next one
local tracked: { [Model]: Walker } = {} -- all of EON's that are on their feet, wherever
local knockedAt: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
local sight = RaycastParams.new()
sight.FilterType = Enum.RaycastFilterType.Exclude
sight.RespectCanCollide = true

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function set(model: Model, name: string, value: any)
	if model:GetAttribute(name) ~= value then
		model:SetAttribute(name, value)
	end
end

-- ONE OF THEM ------------------------------------------------------------------------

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

-- Which day it is: they get tougher.
local function today(): number
	local day = hooks.round and hooks.round:GetAttribute("Day")
	return if type(day) == "number" then day else 1
end

local function makeFrame(at: Vector3, look: Vector3, isOurs: boolean, parent: Instance, isHeavy: boolean?, isQuick: boolean?): Frame
	local cframe = CFrame.lookAt(at + MIDDLE, at + MIDDLE + look)
	local model = Instance.new("Model")
	model.Name = if isOurs then "OurWalker" else "Walker"
	local body = unseen(model, "Body", RaidRules.BODY * (if isHeavy then RaidRules.HEAVY.TALL elseif isQuick then RaidRules.QUICK.TALL else 1), cframe)
	for name, place in { Turret = RaidRules.TURRET, Eye = RaidRules.EYE } do
		local p = unseen(model, name, if name == "Turret" then Vector3.new(1.1, 0.9, 1.1) else Vector3.new(0.9, 0.5, 0.4), cframe * RaidRules.onBody(place, isHeavy, isQuick))
		p.Massless = true
		local joint = Instance.new("WeldConstraint")
		joint.Part0 = body
		joint.Part1 = p
		joint.Parent = p
	end
	model.PrimaryPart = body
	local hold = Instance.new("Attachment")
	hold.Parent = body
	local align = Instance.new("AlignPosition")
	align.Mode = Enum.PositionAlignmentMode.OneAttachment
	align.Attachment0 = hold
	align.ApplyAtCenterOfMass = true
	align.MaxForce = 1e6
	align.MaxVelocity = RaidRules.CHASE * (if isQuick then 3.4 else 1.6)
	align.Responsiveness = 14
	align.Position = cframe.Position
	align.Parent = body
	local level = Instance.new("AlignOrientation")
	level.Mode = Enum.OrientationAlignmentMode.OneAttachment
	level.Attachment0 = hold
	level.MaxTorque = 1e6
	level.Responsiveness = 9
	level.CFrame = cframe.Rotation
	level.Parent = body

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.CFrame = RaidRules.onBody(RaidRules.TURRET, isHeavy) * CFrame.new(0, 0, -1)
	muzzle.Parent = body
	local far = Instance.new("Attachment")
	far.Name = "LineEnd"
	far.Parent = Workspace.Terrain
	local line = Instance.new("Beam")
	line.Attachment0 = muzzle
	line.Attachment1 = far
	line.FaceCamera = true
	line.LightEmission = 1
	line.LightInfluence = 0
	line.Segments = 1
	line.Enabled = false
	line.Parent = body

	model:SetAttribute("Ours", isOurs)
	model:SetAttribute("Heavy", isHeavy == true)
	model:SetAttribute("Quick", isQuick == true)
	model:SetAttribute("Turret", true)
	model:SetAttribute("Swing", 0)
	model:SetAttribute("Mode", if isOurs then "Stand" else "Walk")
	model.Parent = parent
	body:SetNetworkOwner(nil)
	-- Nobody walks through one that is on its feet (Samuel, Dec 26). Only people are stopped by
	-- it: its own way round everything else is worked out, and a car goes through it.
	body.CollisionGroup = SOLID
	local function solid()
		local mode = model:GetAttribute("Mode")
		body.CanCollide = mode ~= "Down" and mode ~= "Floored" and mode ~= "Rise" and mode ~= "Cling"
	end
	model:GetAttributeChangedSignal("Mode"):Connect(solid)
	solid()
	CollectionService:AddTag(model, "Walker")
	return { model = model, body = body, align = align, level = level, line = line, far = far }
end

local function drawLine(frame: Frame, how: string?)
	local line = frame.line
	line.Enabled = how ~= nil
	if how == "Follow" then
		line.Color = ColorSequence.new(RED)
		line.Transparency = NumberSequence.new(0.35)
		line.Width0, line.Width1 = 0.06, 0.09
	elseif how == "Lock" then
		line.Color = ColorSequence.new(BRIGHT)
		line.Transparency = NumberSequence.new(0)
		line.Width0, line.Width1 = 0.16, 0.16
	elseif how == "Fire" or how == "Ours" then
		line.Color = ColorSequence.new(if how == "Ours" then BLUE else FLASH)
		line.Transparency = NumberSequence.new(0)
		line.Width0, line.Width1 = 0.2, 0.08
	end
end

local function setLine(walker: Walker, how: string?)
	drawLine(walker.frame, how)
	set(walker.frame.model, "Target", if how and walker.person then walker.person.UserId else nil)
	set(walker.frame.model, "Aim", how)
end

local function place(frame: Frame, at: Vector3, look: Vector3)
	frame.align.Position = at + MIDDLE
	frame.level.CFrame = CFrame.lookAt(Vector3.zero, look)
end

-- Where its shots come from. Worked out, not read off the block, which comes after.
local function muzzleOf(at: Vector3, look: Vector3, isHeavy: boolean?): Vector3
	return (CFrame.lookAt(at + MIDDLE, at + MIDDLE + look) * RaidRules.onBody(RaidRules.TURRET, isHeavy) * CFrame.new(0, 0, -1)).Position
end

local function clear(from: Vector3, to: Vector3): boolean
	return Workspace:Raycast(from, to - from, sight) == nil
end

-- What can be seen of somebody from there, or nil.
local function seenAt(from: Vector3, player: Player, root: BasePart): Vector3?
	if clear(from, root.Position) then
		return root.Position
	end
	local head = root.Position + Vector3.new(0, NestRules.HEAD, 0)
	return if os.clock() - Sidearm.firedAt(player) < NestRules.PEEK and clear(from, head) then head else nil
end

local function humanoidOf(root: BasePart): Humanoid?
	return (root.Parent :: Instance):FindFirstChildOfClass("Humanoid")
end

-- THE BOXES ON THE WALL ----------------------------------------------------------------

local function makeBox(parent: Instance, job: RaidRules.Job): Box
	-- Its front looks at whoever stands there.
	local at = CFrame.lookAt(job.at, job.at + Vector3.new(0, 0, job.stand.Z - job.at.Z))
	local model = Instance.new("Model")
	model.Name = "WallBox" .. job.name
	local function add(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		return Kit.metal(Kit.part(model, name, size, at * offset, color))
	end
	Kit.solid(add("Case", Vector3.new(3, 3.8, 0.8), CFrame.new(0, 0, 0.35), Color3.fromRGB(92, 98, 92)))
	add("Inside", Vector3.new(2.6, 3.4, 0.06), CFrame.new(0, 0, -0.06), Color3.fromRGB(28, 30, 31))
	for index = -1, 1 do
		add("Fuse", Vector3.new(0.4, 1.4, 0.16), CFrame.new(index * 0.7, 0.5, -0.12), Color3.fromRGB(176, 104, 58))
	end
	for _, x in { -0.9, 0.9 } do
		add("Pipe", Vector3.new(0.28, 9, 0.28), CFrame.new(x, 6.3, 0.35), Color3.fromRGB(74, 78, 78))
	end
	add("Hood", Vector3.new(3.3, 0.16, 1.2), CFrame.new(0, 1.98, 0.2), Color3.fromRGB(74, 78, 78))
	local shut = at * CFrame.new(0, 0, -0.2)
	local lid = add("Lid", Vector3.new(2.7, 3.5, 0.14), CFrame.new(0, 0, -0.2), Color3.fromRGB(118, 124, 112))
	-- A stripe across it, painted on the same sheet.
	local stripe = add("Stripe", Vector3.new(2.7, 0.35, 0.02), CFrame.new(0, -1.1, -0.28), Kit.HAZARD)
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = lid
	joint.Part1 = stripe
	joint.Parent = stripe
	stripe.Anchored = false
	stripe.Massless = true
	local lamp = Kit.neon(Kit.part(model, "Lamp", Vector3.new(0.36, 0.36, 0.3), at * CFrame.new(1.1, 2.3, -0.1), CALM))
	local light = Instance.new("PointLight")
	light.Color = CALM
	light.Range = 8
	light.Brightness = 0.5
	light.Shadows = false
	light.Parent = lamp
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Enabled = false
	sparks.Rate = 26
	sparks.Lifetime = NumberRange.new(0.3, 0.8)
	sparks.Speed = NumberRange.new(9, 22)
	sparks.SpreadAngle = Vector2.new(60, 60)
	sparks.EmissionDirection = Enum.NormalId.Front
	sparks.Acceleration = Vector3.new(0, -50, 0)
	sparks.Size = NumberSequence.new(0.3, 0)
	sparks.LightEmission = 1
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 190, 90))
	sparks.Parent = lid
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Enabled = false
	smoke.Rate = 9
	smoke.Lifetime = NumberRange.new(1.5, 3)
	smoke.Speed = NumberRange.new(2, 4)
	smoke.Acceleration = Vector3.new(0, 3, 0)
	smoke.Size = NumberSequence.new(0.8, 3.4)
	smoke.Transparency = NumberSequence.new(0.5, 1)
	smoke.Color = ColorSequence.new(Color3.fromRGB(45, 44, 46))
	smoke.Parent = lamp
	model.Parent = parent
	CollectionService:AddTag(model, "WallBox")
	return { model = model, job = job, left = job.seconds, lid = lid, lamp = lamp, light = light, sparks = sparks, smoke = smoke, shut = shut }
end

-- "Ajar": they have been at it, and nobody is now.
local function showBox(box: Box, how: "Calm" | "Pried" | "Ajar" | "Broken")
	local color = if how == "Calm" then CALM else ANGRY
	if box.lamp.Color ~= color then
		box.lamp.Color = color
		box.light.Color = color
	end
	set(box.model, "Broken", how == "Broken")
	box.sparks.Enabled = how == "Pried"
	box.smoke.Enabled = how == "Broken"
	-- The lid comes away at the top the further they are, and then hangs by a corner.
	local share = 1 - math.clamp(box.left / box.job.seconds, 0, 1)
	local shake = if how == "Pried" then random:NextNumber(-0.02, 0.02) else 0
	box.lid.CFrame = if how == "Broken"
		then box.shut * CFrame.new(0.5, -1.5, -0.5) * CFrame.Angles(math.rad(-16), 0, math.rad(-38))
		elseif how == "Pried" or how == "Ajar" then box.shut * CFrame.new(0, -1.7, 0) * CFrame.Angles(math.rad(24 * share) + shake, 0, 0) * CFrame.new(0, 1.7, 0)
		else box.shut
end

local function resetBoxes()
	for _, box in boxes do
		box.left = box.job.seconds
		showBox(box, "Calm")
	end
end

-- OURS ---------------------------------------------------------------------------------

local function friendDown(friend: Friend)
	friend.isDown = true
	friend.offAt = 0
	friend.with = nil
	friend.frame.model:SetAttribute("With", nil)
	drawLine(friend.frame, nil)
	set(friend.frame.model, "Mode", "Down")
end

local function friendsUp()
	for _, friend in friends do
		if friend.isTaken or friend.isLost then
			continue
		end
		friend.isDown = false
		friend.riseAt, friend.upAt = 0, 0
		friend.frame.model:SetAttribute("Thrown", nil)
		friend.left = RaidRules.OUR_HITS
		friend.look = Vector3.zAxis
		place(friend.frame, friend.stands, friend.look)
		set(friend.frame.model, "Mode", "Stand")
	end
end

local hurt: (walker: Walker, player: Player?, much: number, isWeak: boolean) -> ()

-- What one of ours has its gun on, for client/Walkers.luau. Gives back whether it had anything.
local OUR_TURN = 0.35
local function eyes(friend: Friend, on: Vector3?): boolean
	local model = friend.frame.model
	local was = model:GetAttribute("Eyes")
	if on == nil then
		set(model, "Eyes", nil)
	elseif typeof(was) ~= "Vector3" or (was - on).Magnitude > 0.4 then
		set(model, "Eyes", on)
	end
	return was ~= nil
end

local function stepFriends(isLimp: boolean, others: { Walker }?)
	local clock = os.clock()
	for _, friend in friends do
		if friend.isDown or friend.with or friend.stands ~= friend.at or friend.duel or friend.upAt > 0 then
			continue -- one that is taken along shoots for itself (Raid.stepEscort)
		end
		if friend.offAt > 0 and clock >= friend.offAt then
			friend.offAt = 0
			drawLine(friend.frame, nil)
		end
		local from = muzzleOf(friend.at, friend.look)
		local best: Walker?, least = nil, RaidRules.OUR_RANGE
		for _, walker in others or walkers do
			local away = (walker.at - friend.at).Magnitude
			if away < least and clear(from, walker.at + MIDDLE) then
				best, least = walker, away
			end
		end
		local had = eyes(friend, best and best.at + MIDDLE)
		if not best then
			continue
		elseif not had then
			-- First the gun comes round to it.
			friend.restAt = math.max(friend.restAt, clock + OUR_TURN)
		end
		local way = (best.at - friend.at) * FLAT
		if way.Magnitude > 0.5 then
			friend.look = way.Unit
			place(friend.frame, friend.at, friend.look)
		end
		if clock >= friend.restAt then
			friend.restAt = clock + RaidRules.OUR_REST * (if friend.isTough then 0.5 else 1) * random:NextNumber(0.85, 1.2)
			friend.offAt = clock + 0.15
			friend.frame.far.WorldPosition = best.at + MIDDLE
			drawLine(friend.frame, "Ours")
			set(friend.frame.model, "Shots", ((friend.frame.model:GetAttribute("Shots") or 0) :: number) + 1)
			hurt(best, nil, RaidRules.OUR_MUCH, false)
		end
	end
end

-- THEIRS -------------------------------------------------------------------------------

local function remove(walker: Walker)
	walker.isGone = true
	tracked[walker.frame.model] = nil
	local list = if walker.pack then walker.pack.list else walkers
	local at = table.find(list, walker)
	if at then
		table.remove(list, at)
	end
	Sidearm.drop(walker.frame.model)
	setLine(walker, nil)
	walker.frame.far:Destroy()
end

-- Where it lands is worked out here once, so that it is not inside a wall.
local function fling(walker: Walker, speed: Vector3, side: number): Vector3?
	local v = ThrowRules.away(speed, side, walker.isHeavy)
	if v == Vector3.zero then
		return nil
	end
	local flat = v * FLAT
	local far = ThrowRules.reach(v)
	local hit = Workspace:Raycast(walker.at + MIDDLE, flat.Unit * (far + 4), sight)
	if hit then
		local share = math.clamp((hit.Distance - 4) / far, 0, 1)
		v = Vector3.new(v.X * share, v.Y, v.Z * share)
	end
	walker.frame.model:SetAttribute("Thrown", v)
	return v
end

-- A car went through it. The first time it gets up again, where it came down.
-- Or one of ours has slammed it down, and then `share` is what that costs.
local function knock(walker: Walker, speed: Vector3, share: number?)
	local clock = os.clock()
	local v = fling(walker, speed, walker.side)
	local much = if share
		then math.ceil(walker.hull.most * share)
		else math.max(math.ceil(walker.hull.most * (if walker.isHeavy then ThrowRules.HEAVY_COSTS else ThrowRules.COSTS)), RaidRules.TURRET_BLAST)
	hurt(walker, nil, much, false)
	if walker.isGone or not v then
		return
	end
	local reach = ThrowRules.at(v, ThrowRules.landed(v))
	local to = walker.at + reach * FLAT
	local ground = Workspace:Raycast(to + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), sight)
	walker.at = Vector3.new(to.X, if ground and ground.Position.Y < walker.at.Y + 2.5 then ground.Position.Y else walker.at.Y, to.Z)
	walker.safeTill = clock + ThrowRules.landed(v)
	walker.riseAt = walker.safeTill + ThrowRules.LIES
	walker.upAt = walker.riseAt + ThrowRules.RISES
	walker.blowAt = 0
	walker.person, walker.friend = nil, nil
	setLine(walker, nil)
	set(walker.frame.model, "Mode", "Floored")
end

-- Whether it is still on the ground after that.
local function isFloored(walker: Walker): boolean
	if walker.upAt == 0 then
		return false
	end
	local clock = os.clock()
	local model = walker.frame.model
	place(walker.frame, walker.at, walker.look)
	if clock < walker.upAt then
		set(model, "Mode", if clock < walker.riseAt then "Floored" else "Rise")
		return true
	end
	walker.upAt = 0
	set(model, "Mode", "Stand")
	model:SetAttribute("Thrown", nil)
	return false
end

-- Whether one of ours has hold of it (Raid.stepEscort moves both), or it has just thrown that.
local function isDueling(walker: Walker): boolean
	if walker.duel then
		return true
	elseif os.clock() < walker.slamTill then
		place(walker.frame, walker.at, walker.look)
		return true
	end
	return false
end

-- In steps of a twentieth: everybody is told of each.
local function mend(walker: Walker, dt: number)
	if RaidRules.mend(walker.hull, dt) then
		local shown = math.floor(walker.hull.left / walker.hull.most * 20) / 20
		local model = walker.frame.model
		if shown > ((model:GetAttribute("Health") or 1) :: number) then
			model:SetAttribute("Health", shown)
			model:SetAttribute("Hits", if shown < 1 then 1 - shown else nil)
		end
	end
end

function hurt(walker: Walker, player: Player?, much: number, isWeak: boolean, zone: RaidRules.Zone?)
	local own = (walker :: any).onHurt
	if own then
		own(player, much, isWeak) -- a war machine (War.luau)
		return
	end
	if walker.isGone then
		return
	end
	local model = walker.frame.model
	local isLimp = model:GetAttribute("Mode") == "Limp"
	local pack = walker.pack
	if player and pack and pack.harder then
		much *= pack.harder()
	end
	local isDown, isOff = RaidRules.hit(walker.hull, if player and hooks.oneShot() then much * 2 else much, isWeak, isLimp, zone)
	if player then
		hooks.reward(player, if isDown then 3 else 1)
	end
	if isOff and not isDown then
		walker.aim = NestRules.newAim(0)
		walker.person, walker.friend = nil, nil
		setLine(walker, nil)
		set(model, "Turret", false)
		-- From now on it is the eye that counts double.
		Raid.track(walker)
	elseif walker.hull.turret > 0 and NestRules.flinch(walker.aim, much, isWeak) then
		walker.person, walker.friend = nil, nil
		setLine(walker, nil)
	end
	model:SetAttribute("Health", walker.hull.left / walker.hull.most)
	local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not isDown and not isLimp and not walker.isHeavy and walker.blowAt == 0 and root and root:IsA("BasePart") then
		if player and walker.pack and walker.pack.holds then
			local seconds = MindRules.grudge(walker.mind, random)
			if seconds > 0 then
				walker.foe, walker.foeTill = player, os.clock() + seconds
			end
		end
		MindRules.hit(walker.mind, random, walker.at, root.Position)
	end
	if isDown then
		if walker.grip then
			-- Off the car it was hanging on, and it goes on the way that went.
			local speed = walker.frame.body.AssemblyLinearVelocity
			Raid.letGo(walker)
			fling(walker, speed, walker.side)
		end
		remove(walker)
		if isOff then
			-- The shot that felled it took this off as well.
			set(model, "Turret", false)
		end
		set(model, "Mode", "Down")
		model:SetAttribute("Hits", 2)
		if player and pack and pack.fell then
			pack.fell(walker.at)
		end
		task.delay(DEAD_SECONDS, function()
			model:Destroy()
		end)
	else
		model:SetAttribute("Hits", math.min(1 - walker.hull.left / walker.hull.most, 0.99))
	end
end

function Raid.track(walker: Walker)
	tracked[walker.frame.model] = walker
	Sidearm.track(walker.frame.model, walker.frame.body, function(player: Player, blow: Gunplay.Blow)
		local zone: RaidRules.Zone?, place: Vector3? = nil, nil
		local model = walker.frame.model
		if blow.eye and blow.way and not blow.isWeak and not walker.isGone and model:GetAttribute("Quick") ~= true and model:GetAttribute("Mode") ~= "Limp" and not (walker :: any).onHurt then
			local base = walker.frame.body.CFrame * CFrame.new(0, -RaidRules.MIDDLE, 0)
			zone, place = RaidRules.zone(base:PointToObjectSpace(blow.eye), base:VectorToObjectSpace(blow.way), walker.isHeavy)
			-- Its plates ring, or something gives (client/Walkers.luau).
			local name = if zone == "Soft" then "SoftHits" else "Armored"
			model:SetAttribute("Soft", place)
			model:SetAttribute(name, ((model:GetAttribute(name) or 0) :: number) + 1)
		end
		hurt(walker, player, blow.much, blow.isWeak, zone)
	end, { weak = if walker.hull.turret > 0 then "Turret" else "Eye", takesBlow = true })
end

-- Its place at a job. Each side has its own box, but both sides go for the one motor.
local function placeAt(walker: Walker, name: RaidRules.JobName): number
	return if name == RaidRules.LAST then walker.slot else (walker.slot + 1) // 2
end

local function send(walker: Walker, name: RaidRules.JobName, isOnRoad: boolean)
	walker.job = name
	walker.route = RaidRules.route(RaidRules.JOBS[name], isOnRoad, placeAt(walker, name))
end

local function newWalker(slot: number, from: Vector3, look: Vector3, crew: number, folder: Instance, isHeavy: boolean?, frame: Frame?, isQuick: boolean?): Walker
	local hull = RaidRules.newHull(crew, today(), isHeavy)
	local mind = MindRules.new(random, if isQuick then "Bold" else nil)
	if isQuick then
		hull.most = math.max(1, math.ceil(hull.most * RaidRules.QUICK.HITS))
		hull.left = hull.most
		mind.pace *= RaidRules.QUICK.PACE
	end
	return {
		frame = frame or makeFrame(from, look, false, folder, isHeavy, isQuick),
		slot = slot,
		side = if slot % 2 == 1 then -1 else 1,
		at = from,
		look = look,
		job = nil,
		route = {},
		hull = hull,
		aim = NestRules.newAim(NestRules.ARRIVE),
		person = nil,
		friend = nil,
		spot = from,
		offAt = 0,
		swings = 0,
		blowAt = 0,
		restAt = 0,
		isGone = false,
		pack = nil,
		isHeavy = isHeavy == true,
		isQuick = isQuick == true,
		shots = 0,
		lean = 1,
		grip = nil,
		safeTill = 0,
		riseAt = 0,
		upAt = 0,
		lostFor = 0,
		foe = nil,
		foeTill = 0,
		mind = mind,
		duel = nil,
		slamTill = 0,
	}
end

local function add(slot: number, crew: number, isHeavy: boolean)
	local side = if slot % 2 == 1 then -1 else 1
	local from = RaidRules.FROM[if side < 0 then 1 else 2] + Vector3.new(0, 0, (slot % 3 - 1) * 3)
	local walker = newWalker(slot, from, Vector3.new(-side, 0, 0), crew, hooks.folder, isHeavy)
	table.insert(walkers, walker)
	Raid.track(walker)
	send(walker, RaidRules.first(slot), true)
end

local function people(): { Near }
	local list = {}
	for _, player in Players:GetPlayers() do
		local root = hooks.rootOf(player)
		if root then
			table.insert(list, { player = player, root = root })
		end
	end
	return list
end

local aimAt = 0

local function fire(walker: Walker, crowd: { Near })
	local from, to = muzzleOf(walker.at, walker.look, walker.isHeavy), walker.spot
	local struck: { [Model]: boolean } = {}
	for _, near in crowd do
		local humanoid = humanoidOf(near.root)
		local ride = Ride.of(humanoid)
		if NestRules.isOnLine(near.root.Position, from, to, if ride then NestRules.RIDE_WIDTH else nil) and seenAt(from, near.player, near.root) then
			-- One shot is one hole, however many sit in there.
			if humanoid and not (ride and struck[ride.model]) then
				if ride then
					struck[ride.model] = true
				end
				-- In a car the plates take it, until there is nothing left of them.
				Ride.harm(humanoid, NestRules.DAMAGE, near.root.Position, 0.5)
			end
			hooks.push(from, near.player, 20)
		end
	end
	for _, friend in friends do
		if not friend.isDown and NestRules.isOnLine(friend.stands + MIDDLE, from, to) then
			friend.left -= 1
			set(friend.frame.model, "Knock", ((friend.frame.model:GetAttribute("Knock") or 0) :: number) + 1)
			if friend.left <= 0 then
				friendDown(friend)
			end
		end
	end
end

-- Its line: on whoever is in sight, or else on one of ours.
local function shoot(walker: Walker, dt: number, crowd: { Near })
	local clock = os.clock()
	local pack = walker.pack
	if walker.offAt > 0 and clock >= walker.offAt then
		walker.offAt = 0
		if walker.aim.mood == "Rest" then
			setLine(walker, nil)
		elseif walker.aim.mood == "Follow" then
			setLine(walker, "Follow")
		end
	end
	if walker.hull.turret <= 0 then
		return
	end
	local from = muzzleOf(walker.at, walker.look, walker.isHeavy)
	local isSeen = false
	local ping = 0
	if walker.aim.mood == "Follow" then
		local goal: Vector3? = nil
		local friend = walker.friend
		if walker.person then
			for _, near in crowd do
				if near.player == walker.person then
					goal = seenAt(from, near.player, near.root)
					ping = near.player:GetNetworkPing()
				end
			end
		elseif friend and not friend.isDown and clear(from, friend.stands + MIDDLE) then
			goal = friend.stands + MIDDLE
		end
		if goal then
			isSeen = true
			walker.spot = NestRules.chase(walker.spot, goal, dt)
			walker.frame.far.WorldPosition = walker.spot
		end
	end
	local what = NestRules.step(walker.aim, dt, isSeen, ping)
	if what == "Lock" then
		for _, near in crowd do
			local ride = if near.player == walker.person then Ride.of(humanoidOf(near.root)) else nil
			if ride and ride.root.AssemblyLinearVelocity.Magnitude > NestRules.RIDE_FROM then
				walker.aim.left += NestRules.RIDE_LOCK
				-- What they do gets here late by as much as their connection takes.
				walker.spot = NestRules.lead(near.root.Position, ride.root.AssemblyLinearVelocity, ride.root.AssemblyAngularVelocity.Y, walker.aim.left + math.min(ping, NestRules.LAG_MOST))
			end
		end
		-- A little further, so it can be seen to go past.
		walker.frame.far.WorldPosition = walker.spot + (walker.spot - from).Unit * 3
		setLine(walker, "Lock")
	elseif what == "Fire" then
		setLine(walker, "Fire")
		walker.offAt = clock + 0.14
		fire(walker, crowd)
		walker.shots += 1
		if walker.isHeavy and walker.shots < RaidRules.HEAVY.SHOTS then
			-- At the same one again, and sooner.
			NestRules.follow(walker.aim)
			walker.aim.left = RaidRules.HEAVY.FOLLOW
			return
		end
		walker.shots = 0
		walker.person, walker.friend = nil, nil
		if pack then
			pack.aimAt = clock + NestRules.BREATH
		else
			aimAt = clock + NestRules.BREATH
		end
	elseif what == "Lost" then
		walker.shots = 0
		walker.person, walker.friend = nil, nil
		setLine(walker, nil)
	end
	if walker.aim.mood ~= "Rest" or walker.aim.left > 0 or clock < (if pack then pack.aimAt or 0 else aimAt) then
		return
	end
	local aiming = 0
	for _, other in if pack then pack.list else walkers do
		if other.aim.mood ~= "Rest" then
			aiming += 1
		end
	end
	if aiming >= NestRules.aimers(#crowd) then
		return
	end
	local least = (pack and pack.reach or NestRules.RANGE) * StormRules.sight(Storm.thick())
	local spot: Vector3? = nil
	for _, near in crowd do
		local away = (near.root.Position - from).Magnitude
		local seen = if away < least then seenAt(from, near.player, near.root) else nil
		if seen then
			walker.person, walker.friend, spot, least = near.player, nil, seen, away
		end
	end
	if not spot and not pack then
		for _, friend in friends do
			local away = (friend.stands - walker.at).Magnitude
			if not friend.isDown and away < least and clear(from, friend.stands + MIDDLE) then
				walker.friend, spot, least = friend, friend.stands + MIDDLE, away
			end
		end
	end
	if spot then
		-- It starts a little to the side, and finds them.
		walker.spot = spot + Vector3.new(random:NextNumber(-4, 4), -2, random:NextNumber(-4, 4))
		walker.frame.far.WorldPosition = walker.spot
		walker.shots = 0
		NestRules.follow(walker.aim)
		setLine(walker, "Follow")
	end
end

local function turn(walker: Walker, way: Vector3, dt: number)
	way *= FLAT
	if way.Magnitude < 0.05 then
		return
	end
	local new = walker.look:Lerp(way.Unit, math.min(1, 7 * dt))
	walker.look = if new.Magnitude > 0.05 then new.Unit else way.Unit
end

-- Whether a step to there would put it into one that came before it.
local function isCrowded(list: { Walker }, walker: Walker, to: Vector3): boolean
	for _, other in list do
		local gap = ((other.at - to) * FLAT).Magnitude
		-- And round one that has stopped to look at something, whichever came first.
		local isFirst = other.slot < walker.slot or (other ~= walker and other.mind ~= nil and other.mind.act ~= nil)
		if (isFirst or (other ~= walker and gap < RaidRules.APART * 0.7)) and gap < RaidRules.APART and gap < ((other.at - walker.at) * FLAT).Magnitude then
			return true
		end
	end
	return false
end

-- Where somebody has just shot, if it can hear that.
local function noise(walker: Walker, crowd: { Near }): Vector3?
	local best: Vector3?, least = nil, MindRules.HEARS
	for _, near in crowd do
		local away = (near.root.Position - walker.at).Magnitude
		if away < least and os.clock() - Sidearm.firedAt(near.player) < 0.4 then
			best, least = near.root.Position, away
		end
	end
	return best
end

-- What goes on in its head. True while that keeps it from its work. The one that is looked
-- at is told to every screen, for the head.
local function ponder(walker: Walker, dt: number, crowd: { Near }): boolean
	local act = MindRules.step(walker.mind, random, dt, walker.at, walker.at + walker.look * 20, noise(walker, crowd))
	set(walker.frame.model, "LookAt", if act and act.kind == "Look" then act.at else nil)
	if not act then
		return false
	elseif act.kind == "Look" then
		-- The head goes first, the body a little after it.
		turn(walker, act.at - walker.at, dt * 0.35)
		return true
	end
	-- Aside, if there is room, and not where it could not get back from.
	local to = walker.at + act.at * MindRules.DODGE_SPEED * dt
	local isFree = clear(walker.at + MIDDLE, walker.at + MIDDLE + act.at * 4) and clear(walker.at + Vector3.new(0, 1.6, 0), walker.at + Vector3.new(0, 1.6, 0) + act.at * 4)
	local pack = walker.pack
	if not isFree or isCrowded(if pack then pack.list else walkers, walker, to) then
		return false
	elseif pack then
		if ((to - pack.middle) * FLAT).Magnitude > pack.radius then
			return false
		end
		local ground = Workspace:Raycast(to + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), sight)
		walker.at = if ground then Vector3.new(to.X, ground.Position.Y, to.Z) else to
		return true
	elseif walker.at.Z < 38 or not RaidRules.mayStand(to, false) then
		return false
	end
	if walker.route[1] and walker.dodgedAt == nil then
		-- Back to where it left its way.
		table.insert(walker.route, 1, walker.at)
		walker.dodgedAt = walker.at
	end
	walker.at = to
	return true
end

-- Over open country: round what is in the way, and on the ground, whatever that does.
local function stalk(walker: Walker, pack: Pack, to: Vector3, dt: number)
	local way = (to - walker.at) * FLAT
	if way.Magnitude < 0.1 then
		return
	end
	way = way.Unit
	-- One of ours that was turned comes this way too, and has no mind of its own.
	local pace = if walker.mind then MindRules.speed(walker.mind, walker.hull.left / walker.hull.most) else 1
	for _, degrees in RaidRules.HUNT_TURNS do
		local turned = CFrame.Angles(0, math.rad(degrees * walker.lean), 0) * way
		local ahead = turned * RaidRules.HUNT_FEEL
		local at = walker.at + turned * RaidRules.CHASE * pace * dt
		if not isCrowded(pack.list, walker, at) and clear(walker.at + Vector3.new(0, 1.6, 0), walker.at + Vector3.new(0, 1.6, 0) + ahead) and clear(walker.at + MIDDLE, walker.at + MIDDLE + ahead) then
			if degrees < 0 then
				walker.lean = -walker.lean -- on round the same side
			end
			if ((at - pack.middle) * FLAT).Magnitude > pack.radius then
				return
			end
			local ground = Workspace:Raycast(at + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), sight)
			walker.at = if ground then Vector3.new(at.X, ground.Position.Y, at.Z) else at
			turn(walker, turned, dt)
			return
		end
	end
end

local IN_CAR = 3
local swungAt: { [BasePart]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Somebody in a car is that much further in.
local function wide(near: Near): number
	return if Ride.of(humanoidOf(near.root)) then IN_CAR else 0
end

-- Off their feet, limp, and away from it (client/Knockdown.luau). Nobody who sits or is down.
local function knockDown(walker: Walker, near: Near, humanoid: Humanoid): boolean
	local clock = os.clock()
	local character = near.player.Character
	if not character or humanoid.Health <= 0 or humanoid.SeatPart or near.root.Anchored then
		return false
	elseif not DuelRules.knocks(walker.isHeavy, walker.isQuick, clock - (knockedAt[near.player] or -100), random:NextNumber()) then
		return false
	end
	knockedAt[near.player] = clock
	local way = (near.root.Position - walker.at) * FLAT
	way = if way.Magnitude > 0.5 then way.Unit else walker.look
	character:SetAttribute("KnockedBy", way * (if walker.isHeavy then DuelRules.HEAVY_FLIES else DuelRules.FLIES) + Vector3.new(0, DuelRules.UP, 0))
	character:SetAttribute("Knocked", now())
	return true
end

-- Without a turret: after whoever is near. True while it is busy with somebody.
local function brawl(walker: Walker, dt: number, crowd: { Near }): boolean
	local clock = os.clock()
	local pack = walker.pack
	local isInside = pack == nil and walker.at.Z < 34
	local best: Near?, least = nil, if pack then pack.sees or pack.radius * 2 else RaidRules.ANGRY
	for _, near in crowd do
		local way = (near.root.Position - walker.at) * FLAT
		-- Not somebody on the roof over it.
		local isHere = pack ~= nil or ((near.root.Position.Z < 34) == isInside and clear(walker.at + MIDDLE, near.root.Position))
		local far = way.Magnitude + (if pack and pack.crowds then pack.crowds(walker, near) else 0)
		local isFoe = walker.foe == near.player and clock < walker.foeTill
		if pack and (isFoe or pack.isWild) and far < MindRules.GRUDGE_FAR and (near.root.Position.Z < 34) == (walker.at.Z < 34) then
			-- As if they were right in front of it. Somebody who really is comes first.
			far = math.min(far, 8 + far * 0.05)
		end
		if far < least and math.abs(near.root.Position.Y - walker.at.Y) < 9 and isHere then
			best, least = near, far
		end
	end
	if best then
		least = ((best.root.Position - walker.at) * FLAT).Magnitude
	end
	if walker.blowAt > 0 then
		if best then
			turn(walker, best.root.Position - walker.at, dt)
		end
		if clock >= walker.blowAt then
			walker.blowAt = 0
			walker.restAt = clock + (pack and pack.rest or RaidRules.BLOW_REST)
			for _, near in crowd do
				local way = (near.root.Position - walker.at) * FLAT
				local isAhead = way.Magnitude < 2 or way.Unit:Dot(walker.look) > 0.3
				if way.Magnitude < RaidRules.REACH + 1 + wide(near) and math.abs(near.root.Position.Y - walker.at.Y) < 8 and isAhead and clear(walker.at + MIDDLE, near.root.Position) then -- not through a wall
					local humanoid = humanoidOf(near.root)
					if humanoid then
						Ride.harm(humanoid, if walker.isHeavy then RaidRules.HEAVY.BLOW elseif walker.isQuick then RaidRules.QUICK.BLOW else RaidRules.BLOW, near.root.Position, 0.5)
					end
					if not humanoid or not knockDown(walker, near, humanoid) then
						hooks.push(walker.at + Vector3.new(0, 2, 0), near.player, RaidRules.THROW)
					end
				end
			end
		end
		return true
	end
	if not best then
		return false
	elseif pack and pack.rest and clock < walker.restAt then
		return true
	end
	turn(walker, best.root.Position - walker.at, dt)
	-- With a wall in between it has to come round first.
	if least <= RaidRules.REACH + wide(best) and (not pack or clear(walker.at + MIDDLE, best.root.Position)) then
		-- One at a time at the same person: several of them are no quicker than one.
		if clock >= walker.restAt and clock - (swungAt[best.root] or -10) >= RaidRules.TURNS then
			swungAt[best.root] = clock
			walker.swings += 1
			walker.blowAt = clock + RaidRules.WIND
			set(walker.frame.model, "Swing", walker.swings)
		end
		return true
	end
	if pack then
		local to = best.root.Position
		if MindRules.sizes(walker.mind, random, least, to) or ponder(walker, dt, crowd) then
			return true
		end
		stalk(walker, pack, if pack.via then pack.via(walker.at, to, walker) else MindRules.goal(walker.mind, walker.at, to), dt)
		return true
	end
	local to = RaidRules.walk(walker.at, best.root.Position, RaidRules.CHASE * dt)
	if not RaidRules.mayStand(to, isInside) then
		return false
	end
	if not isCrowded(walkers, walker, to) then
		walker.at = to
	end
	return true
end

-- On its way, or at work. `isLeaving`: only away.
local function go(walker: Walker, dt: number, isLeaving: boolean): string
	local next = walker.route[1]
	if next then
		for _, other in walkers do
			-- The one behind waits.
			local gap = (other.at - walker.at) * FLAT
			if other ~= walker and other.slot < walker.slot and other.route[1] and gap.Magnitude < RaidRules.APART and gap:Dot(next - walker.at) > 0 then
				return "Walk"
			end
		end
		-- A door in the way: theirs to break, on the way in.
		if DoorRules.isAt(walker.at) and DoorRules.isAcross(walker.at, next) and GarageDoor.isShut() then
			if isLeaving or walker.at.Z < DoorRules.Z then
				GarageDoor.pass(walker.at)
			else
				GarageDoor.hit(DoorRules.BLOW * dt)
				walker.look = -Vector3.zAxis
				return "Pound"
			end
		end
		turn(walker, next - walker.at, dt)
		local at, isThere = RaidRules.walk(walker.at, next, (if isLeaving then RaidRules.CHASE else RaidRules.SPEED) * MindRules.speed(walker.mind, walker.hull.left / walker.hull.most) * dt)
		walker.at = at
		if isThere then
			table.remove(walker.route, 1)
			walker.dodgedAt = nil
		end
		return "Walk"
	end
	local job = if walker.job then RaidRules.JOBS[walker.job] else nil
	if isLeaving or not job then
		return "Stand"
	end
	turn(walker, job.at - walker.at, dt)
	return "Work"
end

-- One that has been fighting may stand anywhere: from there straight to its own place.
local function backToWork(walker: Walker)
	if walker.job and #walker.route == 0 then
		local way = RaidRules.route(RaidRules.JOBS[walker.job], false, placeAt(walker, walker.job))
		local place = way[#way]
		if ((place - walker.at) * FLAT).Magnitude > 2 then
			walker.route = { place }
		end
	end
end

-- THE MAST ON THE ROOF --------------------------------------------------------------------

local function makeMast(at: Vector3, onHit: (player: Player) -> ()): Mast
	local tall = RaidRules.MAST_TALL
	local model = Instance.new("Model")
	model.Name = "ControlMast"
	local base = CFrame.new(at)
	local function add(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		local p = Kit.metal(Kit.part(model, name, size, base * offset, color))
		p.CastShadow = true
		return p
	end
	local body = add("Body", Vector3.new(0.9, tall, 0.9), CFrame.new(0, tall / 2, 0), Color3.fromRGB(50, 54, 57))
	body.Name = "Body" -- what a shot looks for
	add("Foot", Vector3.new(2.6, 0.3, 2.6), CFrame.new(0, 0.15, 0), Color3.fromRGB(34, 36, 38))
	for index = 0, 2 do
		local turned = CFrame.Angles(0, index / 3 * math.pi * 2, 0)
		add("Leg", Vector3.new(0.22, 2.3, 0.22), turned * CFrame.new(0, 0.95, -0.95) * CFrame.Angles(math.rad(38), 0, 0), Color3.fromRGB(62, 67, 70))
		add("Blade", Vector3.new(1.5, 0.5, 0.08), turned * CFrame.new(0, tall - 0.5, -0.65), Color3.fromRGB(62, 67, 70))
	end
	local eye = Kit.neon(Kit.part(model, "Glow", Vector3.new(0.96, 0.2, 0.96), base * CFrame.new(0, tall - 1.3, 0), RED))
	local light = Instance.new("PointLight")
	light.Color = RED
	light.Range = 18
	light.Brightness = 3
	light.Shadows = false
	light.Parent = eye
	-- Seen from the yard: something up there is on.
	local ray = Kit.neon(Kit.part(model, "Ray", Vector3.new(0.18, 60, 0.18), base * CFrame.new(0, tall + 30, 0), RED))
	ray.Transparency = 0.55
	model.PrimaryPart = body

	local mast: Mast = { model = model, at = at, left = RaidRules.MAST_HITS, pressedAt = 0 }
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Smash it"
	prompt.ObjectText = "CONTROL MAST"
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	prompt.Triggered:Connect(function(player: Player)
		local clock = os.clock()
		local root = hooks.rootOf(player)
		if root and (root.Position - body.Position).Magnitude < 14 and clock - mast.pressedAt >= RaidRules.MAST_GAP then
			mast.pressedAt = clock
			onHit(player)
		end
	end)
	model.Parent = hooks.folder
	CollectionService:AddTag(model, "ControlMast")
	Sidearm.track(model, body, function(player: Player)
		-- Only from up there.
		local root = hooks.rootOf(player)
		if root and root.Position.Y > at.Y - 1 then
			onHit(player)
		end
	end)
	return mast
end

local function mastDown(mast: Mast)
	Sidearm.drop(mast.model)
	for _, item in mast.model:GetDescendants() do
		if item:IsA("ProximityPrompt") or item:IsA("PointLight") then
			item:Destroy()
		elseif item:IsA("BasePart") and (item.Name == "DecorRay" or item.Name == "DecorGlow") then
			item.Transparency = 1
		end
	end
	local model = mast.model
	-- It lies there bent.
	model:PivotTo(CFrame.new(mast.at + Vector3.new(0, 0.7, 0)) * CFrame.Angles(math.rad(82), random:NextNumber(0, 6), 0))
	task.delay(DEAD_SECONDS, function()
		model:Destroy()
	end)
end

-- A CAR THROUGH ONE -------------------------------------------------------------------------

-- On the bonnet, its face to the glass.
function Raid.grab(walker: Walker, chassis: BasePart)
	local frame = walker.frame
	local body = frame.body
	local size = chassis.Size
	local seat = CFrame.new(walker.side * 1.2, size.Y / 2 + RaidRules.ON_BONNET + RaidRules.MIDDLE, -size.Z * 0.49) * CFrame.Angles(0, math.pi, 0)
	frame.align.Enabled, frame.level.Enabled = false, false
	body.CFrame = chassis.CFrame * seat
	body.Massless = true
	local grip = Instance.new("Weld")
	grip.Part0, grip.Part1 = chassis, body
	grip.C0 = seat
	grip.Parent = body
	walker.grip = grip
	walker.blowAt = 0
	set(frame.model, "Mode", "Cling")
end

-- Off it, and on its feet where it is.
function Raid.letGo(walker: Walker)
	local frame, grip = walker.frame, walker.grip
	if not grip then
		return
	end
	walker.grip = nil
	local chassis = grip.Part0
	local under = sight
	-- First of all: while it holds, whose it is is whose the car is.
	grip:Destroy()
	local body = frame.body
	body.Massless = false
	if body:CanSetNetworkOwnership() then
		body:SetNetworkOwner(nil)
	end
	-- Down beside the car, not on it.
	local from = body.Position
	if chassis then
		local right = chassis.CFrame.RightVector * FLAT
		if right.Magnitude > 0.3 then
			from = chassis.Position + right.Unit * walker.side * (chassis.Size.X / 2 + 3) + chassis.CFrame.LookVector * FLAT * 3
		end
		local rays = RaycastParams.new()
		rays.FilterType = Enum.RaycastFilterType.Exclude
		rays.FilterDescendantsInstances = { chassis.Parent :: Instance, frame.model.Parent :: Instance }
		under = rays
	end
	local ground = Workspace:Raycast(from + Vector3.new(0, 4, 0), Vector3.new(0, -60, 0), under)
	walker.at = Vector3.new(from.X, if ground then ground.Position.Y else from.Y - RaidRules.MIDDLE, from.Z)
	local look = body.CFrame.LookVector * FLAT
	walker.look = if look.Magnitude > 0.05 then look.Unit else walker.look
	body.CFrame = CFrame.lookAlong(walker.at + MIDDLE, walker.look)
	body.AssemblyLinearVelocity, body.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
	frame.align.Enabled, frame.level.Enabled = true, true
	place(frame, walker.at, walker.look)
end

-- Off the car, with the pace it still has.
function Raid.throw(walker: Walker, speed: Vector3)
	Raid.letGo(walker)
	knock(walker, speed)
end

-- A heavy one takes the car and throws it. The client that drives it does the flying
-- (client/CarControls.luau). Gives back whether it did.
local tossedAt = -math.huge
function Raid.toss(walker: Walker, chassis: BasePart): boolean
	local car = chassis.Parent
	local forced = Workspace:GetAttribute("HuntToss")
	local clock = os.clock()
	if not car or car.Name ~= "Car" or walker.isGone or walker.upAt > 0 or forced == false then
		return false
	elseif forced ~= true and not ThrowRules.tosses(walker.isHeavy, clock - tossedAt, random:NextNumber()) then
		return false
	end
	tossedAt = clock
	local speed = chassis.AssemblyLinearVelocity
	-- Past itself, on the side it is not on.
	local along = speed * FLAT
	local away = (chassis.Position - walker.at) * FLAT
	if along.Magnitude > 8 then
		away -= along.Unit * away:Dot(along.Unit)
	end
	if away.Magnitude < 0.5 then
		away = chassis.CFrame.RightVector * -walker.side
	end
	walker.safeTill = clock + 3
	walker.swings += 1
	walker.look = if along.Magnitude > 8 then -along.Unit else walker.look
	walker.frame.model:SetAttribute("Swing", walker.swings)
	car:SetAttribute("Toss", ThrowRules.toss(speed, away))
	return true
end

local function ram(list: { Walker }, pack: Pack?)
	-- What people drive in the town (server/TownCars.luau) goes through them as well. That
	-- is not what they are after, so nobody takes hold of it.
	local cars: { Instance } = CollectionService:GetTagged("TownCar")
	for _, name in { "Car", "Truck" } do
		local car = Workspace:FindFirstChild(name)
		if car then
			table.insert(cars, car)
		end
	end
	for _, car in cars do
		local isTown = car.Name ~= "Car" and car.Name ~= "Truck"
		local chassis = car:FindFirstChild("Chassis")
		if chassis and chassis:IsA("BasePart") and chassis.AssemblyLinearVelocity.Magnitude >= RaidRules.RAM_SPEED then
			for _, walker in table.clone(list) do
				if not walker.grip and os.clock() >= walker.safeTill and ((walker.at - chassis.Position) * FLAT).Magnitude < RaidRules.RAM_REACH and math.abs(chassis.Position.Y - walker.at.Y) < 8 then
					local speed = chassis.AssemblyLinearVelocity
					local off = (walker.at - chassis.Position) * FLAT
					walker.side = if off:Dot(Vector3.new(-speed.Z, 0, speed.X)) < 0 then -1 else 1
					local before = car:GetAttribute("Slam")
					local count = if typeof(before) == "Vector2" then before.X else 0
					car:SetAttribute("Slam", Vector2.new(count + 1, if walker.isHeavy then ThrowRules.HEAVY_KEEPS else ThrowRules.KEEPS))
					if car.Name ~= "Car" then
						VehicleHull.hit(car, if walker.isHeavy then ThrowRules.HEAVY_DENT else ThrowRules.DENT)
					end
					if isTown then
						knock(walker, speed)
					elseif not (pack and pack.grabs and pack.grabs(walker, chassis)) then
						if pack and pack.struck then
							pack.struck(walker, chassis)
						elseif car.Name == "Car" then
							CarDamage.hit(if walker.isHeavy then ThrowRules.HEAVY_DENT else ThrowRules.DENT, chassis.Position:Lerp(walker.at + Vector3.new(0, 3, 0), 0.5))
						end
						if not Raid.toss(walker, chassis) then
							knock(walker, speed)
						end
					end
				end
			end
		end
	end
end

-- Nothing that moves is in the way of a look.
local function look(more: Instance?)
	local ignore: { Instance } = { hooks.folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
			local ride = Ride.of(player.Character:FindFirstChildOfClass("Humanoid"))
			if ride then
				table.insert(ignore, ride.model)
			end
		end
	end
	for _, friend in friends do
		table.insert(ignore, friend.frame.model)
	end
	if more then
		table.insert(ignore, more)
	end
	sight.FilterDescendantsInstances = ignore
end

-- Whether any of them can see it. From them to it, as a shot goes: a ray that begins
-- inside something does not hit that, and one of these can be stuck in the machine.
local function isSeen(walker: Walker, crowd: { Near }): boolean
	for _, near in crowd do
		if clear(near.root.Position, walker.at + MIDDLE) then
			return true
		end
	end
	return false
end

-- SOMEWHERE ELSE ----------------------------------------------------------------------------

-- `folder` is out of the way of every shot and look. They stay within `radius` of `middle`.
function Raid.pack(folder: Instance, middle: Vector3, radius: number): Pack
	local list: { Walker } = {}
	local sent = 0
	local pack: Pack
	pack = {
		list = list,
		folder = folder,
		middle = middle,
		radius = radius,
		due = 0,
		send = function(from: Vector3, crew: number, isHeavy: boolean?, isQuick: boolean?, isArmed: boolean?)
			look(folder)
			sent += 1
			local ground = Workspace:Raycast(from + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), sight)
			local at = if ground then ground.Position else from
			local way = (middle - at) * FLAT
			local walker = newWalker(sent, at, if way.Magnitude > 0.1 then way.Unit else Vector3.zAxis, crew, folder, isHeavy, nil, isQuick)
			walker.pack = pack
			if not isArmed then
				walker.hull.turret = 0
				walker.frame.model:SetAttribute("Turret", false)
			end
			table.insert(list, walker)
			Raid.track(walker)
		end,
		step = function(dt: number, crowd: { Near })
			if #list == 0 then
				return
			end
			look(folder)
			ram(list, pack)
			for _, walker in table.clone(list) do
				mend(walker, dt)
				-- Nobody can shoot what nobody can see. With all of them in the car it waits.
				-- Those with something else to do (PadWalkers) stay.
				walker.lostFor = if #crowd == 0 then walker.lostFor elseif isSeen(walker, crowd) then 0 else walker.lostFor + dt
				if not pack.after and walker.lostFor >= RaidRules.HUNT_LOST then
					remove(walker)
					walker.frame.model:Destroy()
					continue
				end
				if walker.isGone then
					continue
				elseif walker.grip then
					if pack.rides then
						pack.rides(walker, dt)
					else
						Raid.letGo(walker)
					end
					continue
				elseif isFloored(walker) or isDueling(walker) then
					continue
				end
				if pack.isHeld and pack.isHeld(walker) then
					-- Not even arms that are up come down.
					if walker.blowAt > 0 then
						walker.blowAt += dt
					end
					set(walker.frame.model, "Mode", "Stand")
					place(walker.frame, walker.at, walker.look)
					continue
				end
				if pack.isStunned and pack.isStunned() then
					walker.blowAt = 0 -- the arms that were up come down on nobody
					if walker.aim.mood ~= "Rest" then
						walker.aim = NestRules.newAim(1)
						walker.person = nil
						setLine(walker, nil)
					end
					set(walker.frame.model, "Mode", "Limp")
					place(walker.frame, walker.at, walker.look)
					continue
				end
				local isArmed = pack.reach ~= nil and walker.hull.turret > 0
				local isBusy = not isArmed and brawl(walker, dt, crowd)
				local mode = if pack.after then pack.after(walker, isBusy, dt) else nil
				set(walker.frame.model, "Mode", mode or (if isBusy then "Fight" else "Stand"))
				if isArmed then
					if walker.aim.mood ~= "Rest" then
						turn(walker, walker.spot - walker.at, dt)
					end
					shoot(walker, dt, crowd)
				end
				place(walker.frame, walker.at, walker.look)
			end
		end,
		count = function()
			return #list
		end,
		clear = function()
			for _, walker in table.clone(list) do
				remove(walker)
				walker.frame.model:Destroy()
			end
		end,
		dropOne = function()
			local walker = list[#list]
			if walker then
				hurt(walker, nil, walker.hull.most, false)
			end
			return walker ~= nil
		end,
	}
	return pack
end

-- For a hideout that has been roused: a pack before the machine at `frame`, that comes a
-- little later. Nil where none come yet.
function Raid.hunt(folder: Instance, frame: CFrame, level: number, crew: number): Pack?
	if not RaidRules.isHunted(level, crew) then
		return nil
	end
	local pack = Raid.pack(folder, frame * Vector3.new(0, 0, -16), RaidRules.HUNT_REACH)
	pack.due = RaidRules.hunters(crew, level)
	local isHeavy = RaidRules.isHeavyHunt(level)
	local waits = RaidRules.HUNT_AFTER
	local step = pack.step
	pack.step = function(dt: number, crowd: { Near })
		if pack.due > 0 and #crowd > 0 then
			waits -= dt
			if waits <= 0 then
				waits = 1.5
				pack.send(frame * RaidRules.HUNT_AT[pack.due % 2 + 1], crew, isHeavy)
				isHeavy = false
				pack.due -= 1
			end
		end
		step(dt, crowd)
	end
	return pack
end

-- ONE OF OURS GOES OVER -----------------------------------------------------------------------

-- Which day is on, nil between two.
-- For the pushes (Horde.luau): over open country, and a mast that stands somewhere else.
-- FOR THE WAR MACHINES (War.luau), which think for themselves.
function Raid.look(folder: Instance)
	look(folder)
end
Raid.clear = clear
Raid.seenAt = seenAt

-- Somebody is hit by something as heavy as that: hurt, and off their feet.
function Raid.strike(at: Vector3, way: Vector3, near: Near, much: number, share: number)
	local humanoid = humanoidOf(near.root)
	if not humanoid then
		return
	end
	Ride.harm(humanoid, much, near.root.Position, share)
	local by: any = { at = at, look = way, isHeavy = true, isQuick = false }
	if not knockDown(by, near, humanoid) then
		hooks.push(at + Vector3.new(0, 2, 0), near.player, RaidRules.THROW)
	end
end

-- What somebody who hit one of them gets, and what their hit counts for.
function Raid.credit(player: Player, isDown: boolean): number
	hooks.reward(player, if isDown then 6 else 1)
	return if hooks.oneShot() then 2 else 1
end

function Raid.stalk(walker: Walker, pack: Pack, to: Vector3, dt: number)
	stalk(walker, pack, to, dt)
end

-- The white guards at the garage shoot at these too, unless they have a raid on their hands.
function Raid.guard(list: { Walker })
	if #walkers == 0 then
		look(hooks.folder)
		stepFriends(false, list)
	end
end

function Raid.mast(at: Vector3, onHit: (player: Player) -> ()): Mast
	return makeMast(at, onHit)
end

function Raid.mastDown(mast: Mast)
	mastDown(mast)
end

function Raid.day(): number?
	return if hooks.isOn() then today() else nil
end

-- Something else has gone wrong in the building.
function Raid.harm(amount: number)
	hooks.damage(amount, "Raid")
end

-- Those EON could take now: none while a raid is on, and never the last one.
function Raid.freeGuards(): { number }
	local list, standing = {}, 0
	for index, friend in friends do
		if not friend.isDown and not friend.isTaken and not friend.isLost then
			standing += 1
			if not friend.isTough then
				table.insert(list, index)
			end
		end
	end
	return if #walkers > 0 or standing < 2 then {} else list
end

function Raid.guardBody(index: number): BasePart
	return friends[index].frame.body
end

function Raid.guardAt(index: number): (Vector3, Vector3)
	local friend = friends[index]
	local walker = friend.coat and friend.coat.list[1]
	if walker then
		return walker.at, walker.look
	end
	return friend.stands, friend.look
end

function Raid.flicker(index: number)
	friends[index].with = nil -- it stops where it is
	friends[index].frame.model:SetAttribute("With", nil)
	friends[index].frame.model:SetAttribute("Turned", "Flicker")
end

-- It is EON's. False if it was shot down in the meantime.
function Raid.turnGuard(index: number, crew: number, isArmed: boolean): boolean
	local friend = friends[index]
	local model = friend.frame.model
	if friend.isDown then
		model:SetAttribute("Turned", nil)
		return false
	end
	friend.isDown, friend.isTaken, friend.offAt = true, true, 0
	drawLine(friend.frame, nil)
	local pack = Raid.pack(hooks.folder, TurncoatRules.MIDDLE, TurncoatRules.RADIUS)
	local walker = newWalker(1, friend.stands, friend.look, crew, hooks.folder, false, friend.frame)
	walker.pack = pack
	if not isArmed then
		walker.hull.turret = 0
	end
	pack.via, pack.sees, pack.rest = TurncoatRules.via, TurncoatRules.SEES, TurncoatRules.REST
	local job = RaidRules.JOBS[RaidRules.LAST]
	local worked = 0
	pack.after = function(it: Walker, isBusy: boolean, dt: number): string?
		shoot(it, dt, people())
		if isBusy then
			return nil
		elseif ((job.stand - it.at) * FLAT).Magnitude > 1.5 then
			stalk(it, pack, TurncoatRules.via(it.at, job.stand), dt)
			return "Walk"
		end
		turn(it, job.at - it.at, dt)
		worked += dt
		if worked >= TurncoatRules.WORK then
			worked = 0
			hooks.burn(Vector3.new(job.at.X, 0, job.at.Z - 3))
			hooks.damage(TurncoatRules.HARM, "Raid")
		end
		return "Work"
	end
	friend.coat = pack
	table.insert(pack.list, walker)
	model:SetAttribute("Turned", "Red")
	Raid.track(walker)
	return true
end

-- One step of it, away from its post. "Gone": it was shot. "Home": it stands there again.
function Raid.stepGuard(index: number, dt: number): ("Gone" | "Home")?
	local friend = friends[index]
	local model = friend.frame.model
	local pack = friend.coat
	GarageDoor.pass(if pack and pack.list[1] then pack.list[1].at else friend.stands) -- it has the code
	if pack then
		pack.step(dt, people())
		if #pack.list == 0 then
			friend.coat, friend.isLost = nil, true
			return "Gone"
		end
		return nil
	elseif os.clock() < friend.limpTill then
		return nil
	end
	local goal = TurncoatRules.via(friend.stands, friend.at)
	local way = (goal - friend.stands) * FLAT
	local at, isThere = RaidRules.walk(friend.stands, goal, RaidRules.SPEED * dt)
	friend.stands = at
	if isThere and goal == friend.at then
		friend.isTaken, friend.isDown = false, false
		friend.left, friend.look = RaidRules.OUR_HITS, Vector3.zAxis
		place(friend.frame, friend.at, friend.look)
		set(model, "Mode", "Stand")
		return "Home"
	end
	if way.Magnitude > 0.1 then
		friend.look = way.Unit
	end
	place(friend.frame, at, friend.look)
	set(model, "Mode", "Walk")
	return nil
end

-- Its battery is out, and in again.
function Raid.giveBack(index: number, player: Player)
	local friend = friends[index]
	local model = friend.frame.model
	friend.stands, friend.look = Raid.guardAt(index)
	local pack = friend.coat
	local walker = pack and pack.list[1]
	if walker then
		walker.isGone = true
		setLine(walker, nil)
		Sidearm.drop(model)
	end
	friend.coat = nil
	friend.isDown, friend.isTaken, friend.isTough = true, true, true
	friend.limpTill = os.clock() + TurncoatRules.LIMP
	model:SetAttribute("Health", 1)
	model:SetAttribute("Hits", nil)
	model:SetAttribute("Turned", nil)
	set(model, "Mode", "Limp")
	hooks.reward(player, 4)
end

local function newFriend(at: Vector3): Friend
	return {
		frame = makeFrame(at, Vector3.zAxis, true, posts),
		at = at,
		look = Vector3.zAxis,
		left = RaidRules.OUR_HITS,
		restAt = 0,
		offAt = 0,
		isDown = false,
		isTaken = false,
		isLost = false,
		isTough = false,
		coat = nil,
		limpTill = 0,
		stands = at,
		with = nil,
		isWalking = false,
		lostFor = 0,
		stuckFor = 0,
		lean = 1,
		duel = nil,
		duelAt = 0,
		slamTill = 0,
		riseAt = 0,
		upAt = 0,
	}
end

-- TAKEN ALONG ---------------------------------------------------------------------------------

function Raid.guardCount(): number
	return #friends
end

-- Whom it follows, and whether somebody may take it, or send it back.
function Raid.escortOf(index: number): (Player?, boolean)
	local friend = friends[index]
	if friend.isDown or friend.isTaken or friend.isLost or friend.frame.model:GetAttribute("Turned") then
		return nil, false
	end
	for other, one in friends do
		if other ~= index and (one.with or one.isTaken or one.isDown or one.isLost) then
			return friend.with, friend.with ~= nil -- somebody has to stay by the boxes
		end
	end
	return friend.with, true
end

function Raid.follow(index: number, player: Player?)
	local friend = friends[index]
	friend.with, friend.lostFor, friend.isWalking = player, 0, false
	friend.frame.model:SetAttribute("With", if player then player.UserId else nil)
end

-- Over the floor to there, round what is in the way. One that is stuck goes straight on.
local function stroll(friend: Friend, goal: Vector3, dt: number)
	local mover: any = { at = friend.stands, look = friend.look, lean = friend.lean, slot = 0 }
	local to = TurncoatRules.via(friend.stands, goal)
	GarageDoor.pass(friend.stands)
	local way = (to - friend.stands) * FLAT
	if way.Magnitude < 1.5 or friend.stuckFor > 1.5 then
		mover.at = RaidRules.walk(friend.stands, to, RaidRules.CHASE * dt)
		mover.look = if way.Magnitude > 0.1 then way.Unit else friend.look
	else
		stalk(mover, { list = {}, middle = TurncoatRules.MIDDLE, radius = RaidRules.ESCORT.RADIUS } :: any, to, dt * RaidRules.ESCORT.QUICK)
	end
	local closer = way.Magnitude - ((to - mover.at) * FLAT).Magnitude
	friend.stuckFor = if closer > RaidRules.CHASE * dt * 0.2 then math.max(0, friend.stuckFor - dt * 2) else friend.stuckFor + dt
	friend.stands, friend.look, friend.lean = mover.at, mover.look, mover.lean
end

-- HAND TO HAND --------------------------------------------------------------------------------

-- They let go of each other.
function Raid.part(friend: Friend)
	local duel = friend.duel
	friend.duel = nil
	if duel and duel.walker.duel == friend then
		duel.walker.duel = nil
	end
end

-- The nearest of EON's on its feet, with nothing in between.
local function rival(friend: Friend): Walker?
	local best: Walker?, least = nil, DuelRules.NEAR
	for model, walker in tracked do
		local away = walker.at - friend.stands
		local mode = model:GetAttribute("Mode")
		if
			not walker.isGone
			and not walker.duel
			and not walker.grip
			and walker.upAt == 0
			and walker.blowAt == 0
			and mode ~= "Limp"
			and mode ~= "Cling"
			and not model:GetAttribute("Ours")
			and math.abs(away.Y) < 2
			and away.Magnitude < least
			and away.Magnitude > 0.5
			and clear(friend.stands + MIDDLE, walker.at + MIDDLE)
		then
			best, least = walker, away.Magnitude
		end
	end
	return best
end

local function slammed(friend: Friend, way: Vector3)
	local model = friend.frame.model
	local clock = os.clock()
	local v = ThrowRules.away(way * DuelRules.THROWN, if random:NextNumber() < 0.5 then -1 else 1, false)
	local reach = ThrowRules.reach(v)
	local hit = Workspace:Raycast(friend.stands + MIDDLE, (v * FLAT).Unit * (reach + 4), sight)
	if hit then
		local share = math.clamp((hit.Distance - 4) / reach, 0, 1)
		v = Vector3.new(v.X * share, v.Y, v.Z * share)
	end
	model:SetAttribute("Thrown", v)
	friend.stands += ThrowRules.at(v, ThrowRules.landed(v)) * FLAT
	place(friend.frame, friend.stands, friend.look)
	friend.left -= DuelRules.HURTS
	if friend.left <= 0 then
		friendDown(friend)
		return
	end
	friend.riseAt = clock + ThrowRules.landed(v) + ThrowRules.LIES
	friend.upAt = friend.riseAt + ThrowRules.RISES
	set(model, "Mode", "Floored")
end

-- One of ours. True while it has hold of one of EON's, has just thrown it, or lies there itself.
local function wrestles(friend: Friend): boolean
	local clock = os.clock()
	local model = friend.frame.model
	if friend.isDown or friend.isTaken or friend.isLost or model:GetAttribute("Turned") then
		Raid.part(friend)
		friend.riseAt, friend.upAt = 0, 0
		return false
	end
	if friend.upAt > 0 then
		place(friend.frame, friend.stands, friend.look)
		if clock < friend.upAt then
			set(model, "Mode", if clock < friend.riseAt then "Floored" else "Rise")
			return true
		end
		friend.upAt = 0
		model:SetAttribute("Thrown", nil)
		set(model, "Mode", "Stand")
	end
	if clock < friend.slamTill then
		return true
	end
	local duel = friend.duel
	if not duel then
		local walker = if clock >= friend.duelAt then rival(friend) else nil
		if not walker then
			return false
		end
		local way = ((walker.at - friend.stands) * FLAT).Unit
		duel = {
			walker = walker,
			at = clock,
			a = friend.stands,
			b = walker.at,
			way = way,
			seed = random:NextNumber(0, 6),
			wins = DuelRules.wins(walker.isHeavy, walker.isQuick, friend.isTough, random:NextNumber()),
		}
		friend.duel, walker.duel = duel, friend
		friend.offAt = 0
		drawLine(friend.frame, nil)
		walker.person, walker.friend = nil, nil
		walker.aim = NestRules.newAim(1)
		setLine(walker, nil)
	end
	assert(duel)
	local walker = duel.walker
	local way = duel.way
	if walker.isGone or walker.upAt > 0 or walker.grip then
		-- Shot, or a car went through it.
		Raid.part(friend)
		friend.duelAt = clock + DuelRules.REST
		set(model, "Mode", "Stand")
		return false
	end
	local t = clock - duel.at
	local share = math.clamp(t / DuelRules.CLOSE, 0, 1)
	local shove = DuelRules.shove(math.max(0, t - DuelRules.CLOSE), duel.seed, duel.wins)
	local middle = (duel.a + duel.b) / 2 + way * shove * share
	local half = way * DuelRules.GAP / 2
	friend.stands = duel.a:Lerp(Vector3.new(middle.X, duel.a.Y, middle.Z) - half, share)
	walker.at = duel.b:Lerp(Vector3.new(middle.X, duel.b.Y, middle.Z) + half, share)
	friend.look, walker.look = way, -way
	place(friend.frame, friend.stands, friend.look)
	place(walker.frame, walker.at, walker.look)
	if t < DuelRules.CLOSE + DuelRules.HOLDS then
		local mode = if share < 1 then "Walk" else "Grapple"
		set(model, "Mode", mode)
		set(walker.frame.model, "Mode", mode)
		return true
	end
	Raid.part(friend)
	friend.duelAt = clock + DuelRules.REST * random:NextNumber(0.8, 1.3)
	if duel.wins then
		friend.slamTill = clock + DuelRules.SLAM
		set(model, "Mode", "Slam")
		knock(walker, way * DuelRules.THROWN, DuelRules.COSTS)
	else
		walker.slamTill = clock + DuelRules.SLAM
		set(walker.frame.model, "Mode", "Slam")
		slammed(friend, -way)
	end
	return true
end

local function stepOne(friend: Friend, dt: number)
	local clock = os.clock()
	local model = friend.frame.model
	local with = friend.with
	if friend.isDown or friend.isTaken or friend.isLost or (not with and friend.stands == friend.at) or model:GetAttribute("Turned") then
		return
	end
	if friend.offAt > 0 and clock >= friend.offAt then
		friend.offAt = 0
		drawLine(friend.frame, nil)
	end
	if not with then
		-- Back to its post.
		stroll(friend, friend.at, dt)
		if ((friend.stands - friend.at) * FLAT).Magnitude < 0.6 then
			friend.stands, friend.look, friend.stuckFor = friend.at, Vector3.zAxis, 0
		end
		set(model, "Mode", if friend.stands == friend.at then "Stand" else "Walk")
		place(friend.frame, friend.stands, friend.look)
		return
	end
	local root = hooks.rootOf(with)
	local to = if root then root.Position else friend.stands
	local away = ((to - friend.stands) * FLAT).Magnitude
	local isHere = root ~= nil and math.abs(to.Y - friend.stands.Y) < RaidRules.ESCORT.LEVEL and ((to - TurncoatRules.MIDDLE) * FLAT).Magnitude < RaidRules.ESCORT.RADIUS
	friend.lostFor = if isHere then 0 else friend.lostFor + dt
	if friend.lostFor > RaidRules.ESCORT.LOST or not with.Parent then
		Raid.follow(table.find(friends, friend) :: number, nil)
		return
	end
	friend.isWalking = isHere and RaidRules.escortGoes(away, to.Y - friend.stands.Y, friend.isWalking)
	if friend.isWalking then
		stroll(friend, to, dt)
	else
		friend.stuckFor = 0
	end
	local from = muzzleOf(friend.stands, friend.look)
	if clock >= friend.restAt then
		local isTough = friend.isTough
		local at = Sidearm.help(with, from, RaidRules.ESCORT.RANGE, true)
		friend.restAt = clock + (if at then RaidRules.ESCORT.REST * (if isTough then 0.6 else 1) * random:NextNumber(0.9, 1.15) else 0.4)
		eyes(friend, at)
		if at then
			local way = (at - friend.stands) * FLAT
			if way.Magnitude > 0.5 then
				friend.look = way.Unit
			end
			friend.offAt = clock + 0.15
			friend.frame.far.WorldPosition = at
			drawLine(friend.frame, "Ours")
			set(model, "Shots", ((model:GetAttribute("Shots") or 0) :: number) + 1)
		end
	end
	set(model, "Mode", if friend.isWalking then "Walk" else "Stand")
	place(friend.frame, friend.stands, friend.look)
end

function Raid.stepEscort(dt: number)
	look()
	for _, friend in friends do
		if not wrestles(friend) then
			stepOne(friend, dt)
		end
	end
end

-- A new day: both stand there, and are ours.
function Raid.resetGuards()
	for index, friend in friends do
		local model = friend.frame.model
		local pack = friend.coat
		if friend.isLost or pack then
			if pack then
				pack.clear()
			else
				model:Destroy()
			end
			friends[index] = newFriend(friend.at)
			continue
		end
		if friend.isTaken then
			friend.isDown, friend.isTaken = false, false
			model:SetAttribute("Thrown", nil)
			friend.left, friend.look = RaidRules.OUR_HITS, Vector3.zAxis
			place(friend.frame, friend.at, friend.look)
			set(model, "Mode", "Stand")
		end
		friend.isTough, friend.stands, friend.with = false, friend.at, nil
		Raid.part(friend)
		friend.riseAt, friend.upAt, friend.duelAt = 0, 0, 0
		if not friend.isDown then
			place(friend.frame, friend.at, friend.look)
		end
		set(model, "Turned", nil)
	end
end

-- FOR HAZARDS.LUAU --------------------------------------------------------------------------

function Raid.begin(item: Item, crew: number)
	raids += 1
	local id = raids
	local wanted = RaidRules.count(crew, hooks.isEasy(), today())
	local plain = wanted - RaidRules.heavies(crew, hooks.isEasy(), today())
	local sent, beaten = 0, 0
	local clock = 0
	local limpFor = 0
	local mast: Mast? = nil
	local mastIn = RaidRules.STAGGER + RaidRules.MAST_UP
	local mastTurn, mastRoll = 0, random:NextNumber(0, 0.999)
	local isLeaving = false
	aimAt = 0
	resetBoxes()
	friendsUp()
	item.endsAt = now() + RaidRules.SECONDS

	local function smash(player: Player)
		local current = mast
		if not current then
			return
		end
		current.left -= 1
		hooks.reward(player, 1)
		set(current.model, "Knock", ((current.model:GetAttribute("Knock") or 0) :: number) + 1)
		current.model:SetAttribute("Health", math.max(0, current.left / RaidRules.MAST_HITS))
		if current.left > 0 then
			return
		end
		current.model:SetAttribute("Hits", 2)
		mast = nil
		mastIn = RaidRules.MAST_AGAIN
		limpFor = RaidRules.LIMP
		mastDown(current)
		hooks.round:SetAttribute("RaidMast", nil)
		hooks.say("The mast is down. They cannot move. Now!", "Good")
	end

	local function show()
		-- The one nearest to breaking something, or the nearest to the door.
		local best: Walker?, least = nil, math.huge
		for _, walker in walkers do
			local far = (walker.at * FLAT - Vector3.new(0, 0, 36)).Magnitude + (if walker.frame.model:GetAttribute("Mode") == "Work" then -200 else 0)
			if far < least then
				best, least = walker, far
			end
		end
		if best then
			item.at = best.at + Vector3.new(0, 7, 0)
		end
		item.level = beaten / wanted
	end

	item.step = function(dt)
		clock += dt
		limpFor = math.max(0, limpFor - dt)
		local isLimp = limpFor > 0
		if sent < wanted and clock >= sent * RaidRules.STAGGER and not isLeaving then
			sent += 1
			add(sent, crew, sent > plain)
		end
		mastIn -= dt
		if not mast and mastIn <= 0 and not isLeaving then
			mastTurn += 1
			mast = makeMast(RaidRules.mastAt(mastTurn, mastRoll), smash)
			hooks.round:SetAttribute("RaidMast", mastTurn)
			if mastTurn == 1 then
				hooks.say("A mast on the roof steers them.", "Plain")
			end
		end

		look()

		local isAllBroken = true
		for _, box in boxes do
			isAllBroken = isAllBroken and box.left <= 0
		end
		if not isLeaving and (clock >= RaidRules.SECONDS or isAllBroken) then
			isLeaving = true
			item.endsAt = 0
			clock = RaidRules.SECONDS
			for _, walker in walkers do
				walker.job = nil
				walker.route = RaidRules.leave(walker.at, walker.side)
			end
		end

		if #walkers > 0 then
			GarageDoor.warn()
		end
		ram(walkers)
		local crowd = people()
		local pried: { [string]: boolean } = {}
		for _, walker in table.clone(walkers) do
			mend(walker, dt)
			if walker.isGone or isFloored(walker) or isDueling(walker) then
				continue
			end
			local model = walker.frame.model
			if isLimp then
				if model:GetAttribute("Mode") ~= "Limp" then
					walker.aim = NestRules.newAim(random:NextNumber(0.5, 1.5))
					walker.person, walker.friend = nil, nil
					walker.blowAt = 0
					setLine(walker, nil)
					set(model, "Mode", "Limp")
				end
				continue
			end
			if walker.hull.turret <= 0 and not isLeaving and brawl(walker, dt, crowd) then
				set(model, "Mode", "Fight")
			else
				if not isLeaving then
					backToWork(walker)
				end
				local mode = if not isLeaving and ponder(walker, dt, crowd) then "Stand" else go(walker, dt, isLeaving)
				local box = if walker.job then boxes[walker.job] else nil
				if mode == "Work" and box and walker.job then
					if box.left > 0 then
						pried[walker.job] = true
						box.left -= dt
						if box.left <= 0 then
							showBox(box, "Broken")
							hooks.damage(box.job.damage, "Raid")
							if not hooks.isOn() then
								return true
							end
							if walker.job == RaidRules.LAST then
								hooks.burn(Vector3.new(box.job.at.X, 0, box.job.at.Z - 3))
							else
								hooks.say(`{box.job.title} is gone. They are coming in.`, "Bad")
							end
						end
					elseif walker.isHeavy then
						walker.job = nil -- it holds the yard
					elseif walker.job ~= RaidRules.LAST then
						send(walker, RaidRules.LAST, false)
					end
				end
				set(model, "Mode", mode)
			end
			shoot(walker, dt, crowd)
			place(walker.frame, walker.at, walker.look)
		end
		stepFriends(isLimp)
		-- Those shot since the last step are gone from the list by now.
		beaten = sent - #walkers
		for name, box in boxes do
			if box.left > 0 then
				showBox(box, if pried[name] then "Pried" elseif box.left < box.job.seconds then "Ajar" else "Calm")
			end
		end
		show()
		if #walkers == 0 and sent >= wanted then
			return true
		end
		return isLeaving and clock > RaidRules.SECONDS + RaidRules.LEAVE_SECONDS
	end
	item.finish = function()
		for _, walker in table.clone(walkers) do
			local model = walker.frame.model
			remove(walker)
			model:Destroy()
		end
		if mast then
			Sidearm.drop(mast.model)
			mast.model:Destroy()
			mast = nil
		end
		hooks.round:SetAttribute("RaidMast", nil)
		for _, friend in friends do
			friend.offAt = 0
			drawLine(friend.frame, nil)
		end
		for _, box in boxes do
			box.sparks.Enabled = false
		end
		task.delay(RaidRules.BACK_UP, function()
			if raids == id then
				resetBoxes()
				friendsUp()
			end
		end)
	end
end

-- The siege shuts the door they go in by, the cell has to be carried out through it, and
-- nobody can stand still for the light while they are shot at.
local NOT_WITH: { [string]: boolean } = { Siege = true, Cell = true, Eye = true }
function Raid.clash(kind: string, other: string): boolean
	return (kind == "Raid" and NOT_WITH[other] == true) or (other == "Raid" and NOT_WITH[kind] == true)
end

function Raid.build(room: Instance, new: Hooks)
	hooks = new
	table.clear(tracked)
	-- Only people bump into a machine.
	for _, group in { SOLID, "Default", "TruckAboard", "TruckParked", "TruckRolling" } do
		if not PhysicsService:IsCollisionGroupRegistered(group) then
			PhysicsService:RegisterCollisionGroup(group)
		end
		PhysicsService:CollisionGroupSetCollidable(SOLID, group, false)
	end
	table.clear(walkers)
	table.clear(friends)
	table.clear(boxes)
	local folder = Instance.new("Folder")
	folder.Name = "Raid"
	folder.Parent = room
	for name, job in RaidRules.JOBS do
		boxes[name] = makeBox(folder, job)
	end
	posts = folder
	for _, at in RaidRules.POSTS do
		table.insert(friends, newFriend(at))
	end
end

return Raid
