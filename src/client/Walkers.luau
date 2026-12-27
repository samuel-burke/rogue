--!strict
-- What EON's walkers, ours, and the mast on the roof look and sound like from here. The
-- server moves one unseen block for each (server/Raid.luau, which says what is on it).
-- This puts the machine there (Scenes/Figures.luau) and makes it walk, pry, hit, hang and
-- fall. Nothing here changes the round.
--
-- Off switch: Walkers.ENABLED = false, and there is nothing to see of them.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RaidRules = require(ReplicatedStorage.Shared.RaidRules)
local DuelRules = require(ReplicatedStorage.Shared.DuelRules)
local ThrowRules = require(ReplicatedStorage.Shared.ThrowRules)
local Cinema = require(script.Parent.Cinema)
local Figures = require(script.Parent.Scenes.Figures)
local Foley = require(script.Parent.Foley)
local WalkerFx = require(script.Parent.WalkerFx)

local Walkers = { ENABLED = true }

local SEEN = 330 -- studs from the camera: further off nobody misses them
local EASE = 16 -- how fast a pose follows
local STEP = 3.4 -- studs from one foot to the other
local BLOW_SECONDS = 0.16
local FALL_SECONDS = 0.7
local DARK = Color3.fromRGB(26, 8, 7)
local MIDDLE = Vector3.new(0, RaidRules.MIDDLE, 0)
local FLAT = Vector3.new(1, 0, 1)
local MUZZLE = CFrame.new(0, 0.24, -1.45) -- of its gun, from the joint
local BACK = CFrame.new(0, 2.2, 1.1) -- where it smokes, from the waist
local TIP = CFrame.new(0, -2.9, 0) -- its fingers, from the elbow
local SMOKES, FLICKERS = 0.55, 0.3 -- when this much of it is left
local CURRENT = Color3.fromRGB(150, 210, 255)

type Walker = {
	model: Model,
	body: BasePart,
	line: Beam?,
	figure: Figures.Figure,
	slit: BasePart?,
	light: PointLight,
	color: Color3,
	isOurs: boolean,
	turned: string?,
	seed: number,
	shown: { [string]: CFrame },
	lift: number,
	last: Vector3,
	walked: number, -- in steps
	pace: number,
	mode: string,
	since: number, -- when it began with that
	swungAt: number,
	hasHit: boolean,
	isQuick: boolean, -- a runner
	pounds: number, -- how many blows on a door or a desk have landed
	knock: number,
	tall: number, -- times the size of a plain one
	hold: number, -- how much of its aim is in its gun
	shotAt: number,
	smoke: ParticleEmitter?,
	health: number,
	pops: number, -- when sparks next fly off it
	landed: boolean,
	thrown: Vector3?, -- a car went through it: how it flew off
	from: CFrame?, -- and out of what
	thrownAt: number,
	up: number, -- 0 it lies there, 1 it stands again
	base: CFrame,
	slidAt: number,
	isParked: boolean,
	links: { RBXScriptConnection },
}

local walkers: { [Model]: Walker } = {}
local glare = 1 -- how much light each of EON's gives, 1 with a few of them near
local folder: Folder
local me = Players.LocalPlayer

-- On me, or on whoever sits in the same car: the driver has to hear it too.
local function isAtMe(id: any): boolean
	if id == me.UserId then
		return true
	end
	local other = if type(id) == "number" then Players:GetPlayerByUserId(id) else nil
	local function seatOf(player: Player?): BasePart?
		local human = player and player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		return human and human.SeatPart
	end
	local mine, theirs = seatOf(me), seatOf(other)
	return mine ~= nil and theirs ~= nil and mine.AssemblyRootPart == theirs.AssemblyRootPart
end

local function bitsOf(figure: Figures.Figure, bone: string): { BasePart }
	local list = {}
	for _, bit in figure.bits do
		if figure.bones[bit.bone].name == bone then
			table.insert(list, bit.part)
		end
	end
	return list
end

local sparks = WalkerFx.sparks

-- It comes off its shoulder in pieces, and lies in the yard for a while.
local function throwTurret(walker: Walker)
	local at = Figures.spot(walker.figure, "Turret").Position
	for _, part in bitsOf(walker.figure, "Turret") do
		if not walker.isParked then
			local copy = part:Clone()
			copy.Anchored = false
			copy.CanCollide = true
			copy.CollisionGroup = "Default"
			copy.AssemblyLinearVelocity = Vector3.new(math.random(-14, 14), math.random(16, 30), math.random(-14, 14))
			copy.AssemblyAngularVelocity = Vector3.new(math.random(-14, 14), math.random(-14, 14), math.random(-14, 14))
			copy.Parent = folder
			Debris:AddItem(copy, 5)
		end
		part.Transparency = 1
	end
	sparks(at, 30)
	Foley.at("PryBreak", at)
end

local function add(model: Instance)
	if not model:IsA("Model") or walkers[model] then
		return
	end
	local body = model:WaitForChild("Body", 10)
	if not body or not body:IsA("BasePart") or not model:IsDescendantOf(Workspace) or walkers[model] then
		return
	end
	local isOurs = model:GetAttribute("Ours") == true
	local isQuick = model:GetAttribute("Quick") == true
	local tall = if model:GetAttribute("Heavy") == true then RaidRules.HEAVY.TALL elseif isQuick then RaidRules.QUICK.TALL else nil
	local figure = Figures.machine({ folder = folder }, { isOurs = isOurs, isArmed = model:GetAttribute("Turret") ~= false, tall = tall })
	local slit: BasePart? = nil
	for _, part in figure.parts do
		if part.Name == "Slit" then
			slit = part
		end
	end
	local color = if isOurs then Figures.OUR_SLIT else Figures.SLIT
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = if isOurs then 8 else 12
	light.Brightness = if isOurs then 1 else 2
	light.Shadows = false
	light.Parent = slit
	local walker: Walker = {
		model = model,
		body = body,
		line = body:FindFirstChildOfClass("Beam"),
		figure = figure,
		slit = slit,
		light = light,
		color = color,
		isOurs = isOurs,
		turned = nil,
		seed = math.random() * 10,
		shown = {},
		lift = 0,
		last = body.Position,
		walked = 0,
		pace = 0,
		mode = (model:GetAttribute("Mode") or "Stand") :: string,
		since = os.clock(),
		swungAt = -10,
		hasHit = true,
		pounds = -1,
		isQuick = isQuick,
		knock = 0,
		tall = tall or 1,
		hold = 0,
		shotAt = -10,
		smoke = nil,
		health = (model:GetAttribute("Health") or 1) :: number,
		pops = 0,
		landed = model:GetAttribute("Mode") == "Down",
		thrown = nil,
		from = nil,
		thrownAt = 0,
		up = 0,
		base = body.CFrame,
		slidAt = 0,
		isParked = false,
		links = {},
	}
	walkers[model] = walker
	local function on(name: string, fn: () -> ())
		table.insert(walker.links, model:GetAttributeChangedSignal(name):Connect(fn))
	end
	-- Limp, or shot: its eye is out.
	local function glow()
		local isOut = walker.mode == "Limp" or walker.mode == "Down"
		if slit then
			slit.Color = if isOut then DARK else walker.color
		end
		light.Enabled = not isOut
	end
	for _, part in bitsOf(figure, "UpperTorso") do
		if not walker.smoke then
			walker.smoke = WalkerFx.smoke(part)
			part.Name = "Back"
		end
	end
	glow() -- somebody who comes in later finds it as it is
	on("Mode", function()
		local before = walker.mode
		walker.mode = (model:GetAttribute("Mode") or "Stand") :: string
		walker.since = os.clock()
		if walker.mode == "Limp" then
			Foley.at("ArmLimp", body.Position)
		elseif walker.mode == "Cling" then
			Foley.at("ArmSlam", body.Position)
			sparks(body.Position, 24)
		elseif walker.mode == "Down" then
			Foley.at("DroneSmash", body.Position)
			sparks(body.Position + Vector3.new(0, 1.5, 0), 36)
			task.delay(if walker.thrown then math.max(0, walker.thrownAt + ThrowRules.airTime(walker.thrown) - os.clock()) else FALL_SECONDS, function()
				Foley.at("DroneCrash", body.Position)
			end)
		elseif walker.mode == "Grapple" then
			Foley.at("ArmSlam", body.Position)
			sparks(body.Position + body.CFrame.LookVector * 2, 14)
		elseif walker.mode == "Slam" then
			Foley.at("ArmSlam", body.Position)
			local near = 1 - math.clamp((body.Position - (Workspace.CurrentCamera :: Camera).CFrame.Position).Magnitude / 50, 0, 1)
			if near > 0 then
				Cinema.shake(0.4 * near)
			end
		elseif walker.mode == "Rise" then
			Foley.at("WalkerWake", body.Position)
			Foley.at("ArmWind", body.Position)
		elseif before == "Limp" then
			Foley.at("ArmWind", body.Position)
			Foley.at("WalkerWake", body.Position)
		end
	end)
	-- Comes before what it does to it.
	on("Thrown", function()
		local v = model:GetAttribute("Thrown")
		if typeof(v) == "Vector3" then
			walker.thrown, walker.from, walker.thrownAt = v, walker.base, os.clock()
			walker.up, walker.landed = 0, false
			Foley.at("DroneSmash", body.Position)
			sparks(body.Position + Vector3.new(0, 1.5, 0), 30)
			task.delay(ThrowRules.airTime(v), function()
				if walker.thrown == v then
					Foley.at("DroneCrash", body.Position)
				end
			end)
		elseif walker.mode ~= "Down" then
			walker.thrown, walker.from = nil, nil
			walker.landed = false
		end
	end)
	on("Turret", function()
		if model:GetAttribute("Turret") == false then
			throwTurret(walker)
		end
	end)
	on("Swing", function()
		walker.swungAt = os.clock()
		walker.hasHit = false
		Foley.at("ArmWind", body.Position)
	end)
	on("Health", function()
		local health = (model:GetAttribute("Health") or 1) :: number
		if health < walker.health then
			walker.knock = 1 -- and not when it mends itself
		end
		walker.health = health
	end)
	on("Armored", function()
		Foley.at("WarPlate", body.Position, 0.35)
	end)
	on("SoftHits", function()
		local place = model:GetAttribute("Soft")
		local camera = Workspace.CurrentCamera
		if typeof(place) == "Vector3" and camera and (camera.CFrame.Position - body.Position).Magnitude < 160 then
			sparks((body.CFrame * CFrame.new(place - Vector3.new(0, RaidRules.MIDDLE, 0))).Position, 7)
		end
	end)
	-- EON has got into one of ours, or is about to (server/Turncoat.luau).
	on("Turned", function()
		local how = model:GetAttribute("Turned")
		walker.turned = if type(how) == "string" then how else nil
		walker.color = if how == "Red" then Figures.SLIT else color
		light.Color = walker.color
		light.Range = if isOurs and how ~= "Red" then 8 else 12
		if how == "Flicker" then
			Foley.at("ArmLimp", body.Position)
		elseif how == "Red" then
			sparks(body.Position + Vector3.new(0, 3, 0), 26)
			Foley.at("WalkerWake", body.Position)
		else
			Foley.at("ArmWind", body.Position)
		end
	end)
	on("Knock", function()
		walker.knock = 1
		sparks(body.Position + Vector3.new(0, 1.5, 0), 14)
		Foley.at("DroneHit", body.Position)
	end)
	local function shoots()
		walker.shotAt = os.clock()
		if not walker.isParked then
			WalkerFx.flash(Figures.spot(figure, "Turret") * (MUZZLE.Position * walker.tall), walker.color)
		end
	end
	on("Shots", function()
		shoots()
		Foley.at("GuardShot", body.Position, 0.45)
	end)
	on("Aim", function()
		local how = model:GetAttribute("Aim")
		local isMine = isAtMe(model:GetAttribute("Target"))
		if how == "Follow" and isMine then
			Foley.at("GuardAim", body.Position)
		elseif how == "Lock" and isMine then
			Foley.at("GuardLock", body.Position)
		elseif how == "Fire" then
			shoots()
			Foley.at("GuardShot", body.Position)
		end
	end)
end

local function remove(model: Instance)
	local walker = walkers[model :: Model]
	if not walker then
		return
	end
	walkers[model :: Model] = nil
	for _, link in walker.links do
		link:Disconnect()
	end
	local first = walker.figure.parts[1]
	if first and first.Parent then
		first.Parent:Destroy()
	end
end

-- WHAT IT DOES NOW ----------------------------------------------------------------------

local function poseOf(walker: Walker, clock: number): Figures.Pose
	local mode = walker.mode
	local swing = clock - walker.swungAt
	if mode == "Down" then
		return if walker.isOurs and not walker.thrown then Figures.slump() else Figures.sprawl(walker.seed)
	elseif mode == "Floored" then
		return Figures.sprawl(walker.seed)
	elseif mode == "Rise" then
		-- Onto one knee, and up.
		return if walker.up < 0.65 then Figures.cling(clock, walker.seed, 0, 0, 1) else Figures.stand(0)
	elseif mode == "Cling" then
		local share = math.clamp(swing / (RaidRules.WIND * 0.8), 0, 1)
		local down = math.clamp((swing - RaidRules.WIND) / BLOW_SECONDS, 0, 1)
		local rest = 1 - math.clamp((swing - RaidRules.WIND - 0.3) / 0.35, 0, 1)
		local lifted = share * share * (3 - 2 * share) * rest
		return Figures.cling(clock, walker.seed, lifted, down * rest, if walker.seed % 2 < 1 then 1 else -1)
	elseif mode == "Limp" then
		return Figures.hang(clock, walker.seed)
	elseif mode == "Grapple" then
		return Figures.grapple(clock - walker.since, walker.seed, if walker.isOurs then 1 else -1)
	elseif mode == "Slam" then
		return Figures.slam(clock - walker.since)
	elseif swing < RaidRules.WIND + 0.5 then
		local share = math.clamp(swing / (RaidRules.WIND * 0.8), 0, 1)
		return Figures.blow(share * share * (3 - 2 * share), math.clamp((swing - RaidRules.WIND) / BLOW_SECONDS, 0, 1))
	elseif walker.pace > 1.5 then
		local pose = Figures.walk(walker.walked, 1, if walker.isQuick then 0.9 else 0.34)
		if walker.isQuick then
			-- Bent far forward, and its arms with it.
			pose.joints.UpperTorso = CFrame.Angles(-0.42, 0, 0) * (pose.joints.UpperTorso or CFrame.identity)
			pose.joints.Head = CFrame.Angles(0.36, 0, 0)
			pose.joints.LeftLowerArm = CFrame.Angles(1.25, 0, 0)
			pose.joints.RightLowerArm = CFrame.Angles(1.25, 0, 0)
		end
		return pose
	elseif mode == "Pound" then
		return (Figures.pound(clock, walker.seed))
	elseif mode == "Work" then
		return Figures.pry(clock + walker.seed)
	end
	-- Standing: it breathes no air, but it shifts its weight and its head keeps looking.
	-- Ours look at whoever comes near.
	local pose = Figures.stand(0)
	local sway = math.sin(clock * 0.8 + walker.seed)
	local turn = math.sin(clock * 0.5 + walker.seed) * 0.5
	local root = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
	if walker.isOurs and not walker.turned and root and root:IsA("BasePart") then
		local way = walker.body.CFrame:PointToObjectSpace(root.Position)
		if way.Magnitude < 16 and way.Z < 0 then
			turn = math.clamp(math.atan2(-way.X, -way.Z), -0.9, 0.9)
		end
	end
	local goal = walker.model:GetAttribute("LookAt")
	if typeof(goal) == "Vector3" then
		-- It has heard or seen something.
		local way = walker.body.CFrame:PointToObjectSpace(goal)
		turn = math.clamp(math.atan2(-way.X, -way.Z), -1.3, 1.3)
	end
	pose.joints.UpperTorso = CFrame.Angles(0.02 * sway, 0.05 * sway, 0) * (pose.joints.UpperTorso or CFrame.identity)
	pose.joints.Head = CFrame.Angles(0, turn, 0)
	if walker.turned == "Flicker" then
		-- Something in there pulls at it.
		local function jerk(index: number): number
			return math.max(-0.5, math.min(0.5, math.noise(clock * 6, index * 7.7, walker.seed) * 1.5))
		end
		pose.joints.Head = CFrame.Angles(jerk(1) * 0.5, jerk(2) * 1.6, jerk(3) * 0.6)
		pose.joints.RightUpperArm = CFrame.Angles(jerk(4), 0, 0) * (pose.joints.RightUpperArm or CFrame.identity)
		pose.joints.UpperTorso = CFrame.Angles(jerk(5) * 0.3, jerk(6) * 0.4, 0)
	end
	return pose
end

-- What it has its gun on: the end of its line, or what one of ours has in sight.
local function aimOf(walker: Walker): Vector3?
	local line = walker.line
	if line and line.Enabled and line.Attachment1 then
		return line.Attachment1.WorldPosition
	end
	local eyes = walker.model:GetAttribute("Eyes")
	return if typeof(eyes) == "Vector3" then eyes else nil
end

-- Where its gun points: along its line, or ahead.
local function gunTurn(walker: Walker): CFrame
	local far = aimOf(walker)
	if not far or walker.mode == "Limp" or walker.mode == "Down" then
		return walker.shown.Turret or CFrame.identity
	end
	local torso = Figures.spot(walker.figure, "UpperTorso")
	local way = torso:PointToObjectSpace(far) - RaidRules.TURRET.Position + Vector3.new(0, 0.45, 0)
	return if way.Magnitude > 1 then CFrame.lookAt(Vector3.zero, way) else CFrame.identity
end

-- What is lit on it, and what smokes and sparks. `far` is how far off the camera is.
local function show(walker: Walker, clock: number, far: number)
	local since = clock - walker.since
	local isOut = walker.mode == "Limp" or walker.mode == "Down"
	local lit = WalkerFx.visor(isOut, since)
	if not isOut and walker.health < FLICKERS and math.noise(clock * 9, walker.seed) > 0.25 then
		lit = 0.12
	end
	if walker.turned == "Flicker" then
		-- Its own light, EON's, and nothing, over and over, faster to the end.
		local beat = math.noise(clock * 5, walker.seed)
		walker.color = if beat > 0.08 then Figures.SLIT else Figures.OUR_SLIT
		walker.light.Color = walker.color
		lit = if math.noise(clock * 13, walker.seed + 4) > 0.2 then 0.1 else 1
	end
	if walker.slit then
		walker.slit.Color = DARK:Lerp(walker.color, lit)
	end
	walker.light.Enabled = lit > 0.5
	local aim = walker.model:GetAttribute("Aim")
	-- A crowd of them would paint everything red, so each gives less of it.
	walker.light.Brightness = (if walker.isOurs then 1 else 1.5 * glare) * (if aim == "Lock" then 2 else 1)

	local isHurt = walker.health < SMOKES or walker.mode == "Down"
	if walker.smoke then
		walker.smoke.Enabled = isHurt and far < 200
	end
	if clock < walker.pops or far > 90 then
		return
	end
	local isWorking = walker.mode == "Work" and walker.pace < 1.5
	if isWorking then
		-- It has the wires in its hands.
		walker.pops = clock + 0.35 + math.random() * 0.9
		local left = (Figures.spot(walker.figure, "LeftLowerArm") * TIP).Position
		local right = (Figures.spot(walker.figure, "RightLowerArm") * TIP).Position
		WalkerFx.arc(left, right, CURRENT)
		sparks(if math.random() < 0.5 then left else right, math.random(4, 9))
	elseif walker.mode == "Limp" or (walker.mode == "Down" and since < 9) or walker.health < FLICKERS then
		walker.pops = clock + 0.4 + math.random() * 1.6
		local at = (Figures.spot(walker.figure, "UpperTorso") * BACK).Position
		sparks(at, math.random(3, 8))
		WalkerFx.arc(at, at + Vector3.new(math.random(-12, 12), math.random(-14, 6), math.random(-12, 12)) / 10, CURRENT)
	end
end

-- Where one is that a car went through: over and over, down on its back, and along the
-- ground with sparks under it. `floor` is where the server has it.
local HIPS = Vector3.new(0, 3.2, 0)
local function tumble(walker: Walker, v: Vector3, from: CFrame, floor: Vector3, clock: number, eye: Vector3): CFrame
	local since = clock - walker.thrownAt
	local air = ThrowRules.airTime(v)
	local t = math.clamp(since / air, 0, 1)
	local way = v * FLAT
	local along = if way.Magnitude > 0.1 then way.Unit else Vector3.xAxis
	local start = from * HIPS
	-- From where its hips were, to just over the ground where it ends.
	local over = ThrowRules.at(v, since)
	local low = floor.Y + 1.3
	local at = Vector3.new(start.X, start.Y + (low - start.Y) * t, start.Z) + over
	if t >= 1 then
		at = Vector3.new(at.X, low, at.Z)
	end
	-- Head first, round the axis across its way. It ends flat on its back.
	local across = Vector3.yAxis:Cross(along)
	local flat = CFrame.lookAlong(Vector3.zero, along) * CFrame.Angles(math.pi / 2, 0, 0)
	local turns = if v.Y > 18 then 2 else 1
	local left = (1 - t) * math.pi * 2 * turns
	local spun = CFrame.fromAxisAngle(across, -left) * flat
	local turned = from.Rotation:Lerp(spun, math.clamp(since / 0.18, 0, 1))
	if t >= 1 then
		-- It slews round as it slides.
		local slid = math.clamp((since - air) / ThrowRules.SLIDE, 0, 1)
		turned = CFrame.Angles(0, (1 - (1 - slid) ^ 2) * (0.5 + walker.seed * 0.08), 0) * flat
		if not walker.landed then
			walker.landed = true
			WalkerFx.dust(at - Vector3.new(0, 1, 0), 22, 2.6)
			sparks(at, 30)
			local near = 1 - math.clamp((at - eye).Magnitude / 60, 0, 1)
			if near > 0 then
				Cinema.shake(0.35 * near)
			end
		elseif slid < 0.8 and clock >= walker.slidAt then
			walker.slidAt = clock + 0.07
			WalkerFx.dust(at - Vector3.new(0, 1, 0), 3, 1.4)
			sparks(at - Vector3.new(0, 1, 0), 5)
		end
	end
	return CFrame.new(at) * turned * CFrame.new(-HIPS)
end

local function step(walker: Walker, dt: number, eye: Vector3)
	local clock = os.clock()
	local body = walker.body
	local at = body.Position
	if (at - eye).Magnitude > SEEN then
		if not walker.isParked then
			walker.isParked = true
			Figures.park(walker.figure)
			walker.light.Enabled = false
		end
		walker.last = at
		return
	elseif walker.isParked then
		walker.isParked = false
	end

	local moved = if walker.mode == "Cling" or walker.thrown then 0 else ((at - walker.last) * FLAT).Magnitude
	walker.last = at
	if dt > 0 then
		walker.pace += (moved / dt - walker.pace) * math.min(1, 8 * dt)
	end
	local steps = walker.walked + math.min(moved, 3) / (if walker.isQuick then STEP * 1.15 else STEP)
	if math.floor(steps) > math.floor(walker.walked) and walker.pace > 1.5 then
		Foley.at("WalkerStep", at - MIDDLE)
		local foot = Figures.spot(walker.figure, if math.floor(steps) % 2 == 0 then "LeftFoot" else "RightFoot").Position
		local far = (at - eye).Magnitude
		if far < 90 then
			WalkerFx.dust(Vector3.new(foot.X, at.Y - RaidRules.MIDDLE + 0.2, foot.Z), 3, 0.7)
		end
		if math.floor(steps) % 2 == 0 then
			Foley.at("WalkerServo", at)
		end
		if far < 22 then
			Cinema.shake(0.07 * (1 - far / 22))
		end
	end
	walker.walked = steps
	if not walker.hasHit and clock - walker.swungAt >= RaidRules.WIND then
		walker.hasHit = true
		Foley.at("ArmSlam", at)
		local near = 1 - math.clamp((at - eye).Magnitude / 50, 0, 1)
		if near > 0 then
			Cinema.shake(0.35 * near)
		end
	end
	if walker.mode == "Pound" and walker.pace < 1.5 then
		local _, landed = Figures.pound(clock, walker.seed)
		if landed ~= walker.pounds then
			local isNew = walker.pounds >= 0
			walker.pounds = landed
			local far = (at - eye).Magnitude
			if isNew and far < 120 then
				local fist = Figures.spot(walker.figure, if landed % 3 == 2 then "LeftLowerArm" else "RightLowerArm") * CFrame.new(0, -2.6, 0)
				Foley.at("ArmSlam", fist.Position)
				WalkerFx.sparks(fist.Position, 7)
				Cinema.shake(0.12 * math.clamp(1 - far / 45, 0, 1))
			end
		end
	else
		walker.pounds = -1
	end
	-- Metal on metal, once for the two of them.
	if walker.mode == "Grapple" and walker.isOurs and clock >= walker.pops then
		walker.pops = clock + 0.45 + math.random() * 0.35
		local between = at + body.CFrame.LookVector * (DuelRules.GAP / 2) + Vector3.new(0, 2 + math.random(), 0)
		Foley.at(if math.random() < 0.5 then "ArmSlam" else "DroneHit", between, 0.6)
		sparks(between, math.random(3, 7))
	end
	if walker.mode == "Work" and walker.pace < 1.5 and math.random() < dt * 0.5 then
		Foley.at("Pry", at)
	end

	show(walker, clock, (at - eye).Magnitude)

	-- One pose runs into the next.
	local pose = poseOf(walker, clock)
	local turned = gunTurn(walker)
	if walker.mode ~= "Limp" and walker.mode ~= "Down" then
		pose.joints.Turret = turned
	end
	local share = 1 - math.exp(-EASE * dt)
	local isWalking = walker.pace > 1.5
	for _, bone in walker.figure.bones do
		local name = bone.name
		local goal = pose.joints[name] or CFrame.identity
		local was = walker.shown[name] or goal
		walker.shown[name] = was:Lerp(goal, if isWalking then math.min(1, share * 2) else share)
	end
	walker.lift += (pose.lift - walker.lift) * share
	local joints = walker.shown
	walker.knock *= math.exp(-9 * dt)
	if walker.knock > 0.02 then
		joints = table.clone(joints)
		joints.UpperTorso = joints.UpperTorso * CFrame.Angles(0.22 * walker.knock, 0.1 * walker.knock, 0)
	end

	if walker.mode == "Down" and clock - walker.since < 2.6 and clock - walker.since > FALL_SECONDS then
		-- The last of the current.
		joints = if joints == walker.shown then table.clone(joints) else joints
		local left = 1 - (clock - walker.since) / 2.6
		for index, name in { "Head", "RightLowerArm", "LeftUpperArm", "RightLowerLeg" } do
			local jerk = math.max(0, math.noise(clock * 7, index * 9.3, walker.seed) - 0.15) * 1.6 * left
			joints[name] = (joints[name] or CFrame.identity) * CFrame.Angles(jerk, 0, jerk * 0.4)
		end
	end

	local look = body.CFrame.LookVector * FLAT
	local floor = at - MIDDLE
	local base = if look.Magnitude > 0.05 then CFrame.lookAt(floor, floor + look) else CFrame.new(floor)
	if walker.mode == "Cling" then
		base = body.CFrame * CFrame.new(-MIDDLE)
	elseif walker.thrown and walker.from then
		walker.up = math.clamp(walker.up + (if walker.mode == "Rise" or walker.mode == "Stand" then dt / ThrowRules.RISES else -dt / 0.4), 0, 1)
		local lies = tumble(walker, walker.thrown, walker.from, floor, clock, eye)
		local share = walker.up * walker.up * (3 - 2 * walker.up)
		base = if share > 0 then lies:Lerp(base, share) else lies
	elseif walker.mode == "Down" and not walker.isOurs then
		-- Over on its back, slowly at first, and it bounces once.
		local t = math.clamp((clock - walker.since) / FALL_SECONDS, 0, 1)
		local fall = t * t
		local bounce = math.clamp((clock - walker.since - FALL_SECONDS) / 0.25, 0, 1)
		fall -= math.sin(bounce * math.pi) * 0.04
		if t == 1 and not walker.landed then
			walker.landed = true
			local down = floor - look * 3 + Vector3.new(0, 0.3, 0)
			WalkerFx.dust(down, 18, 2.4)
			sparks(down, 22)
			local near = 1 - math.clamp((at - eye).Magnitude / 60, 0, 1)
			if near > 0 then
				Cinema.shake(0.4 * near)
			end
		end
		base *= CFrame.new(0, 1.2 * t, 0) * CFrame.Angles(math.rad(86) * fall, 0, 0)
	end
	walker.base = base
	Figures.put(walker.figure, base, { joints = joints, lift = walker.lift })
	-- However it leans and sways, its gun is on whoever it aims at. Then what the shot does to it.
	local target = aimOf(walker)
	local isAiming = target ~= nil and walker.mode ~= "Limp" and walker.mode ~= "Down"
	walker.hold = math.clamp(walker.hold + (if isAiming then dt / 0.1 else -dt / 0.4), 0, 1)
	local kick = WalkerFx.kick(clock - walker.shotAt)
	if isAiming or kick ~= CFrame.identity then
		joints = if joints == walker.shown then table.clone(joints) else joints
		if isAiming then
			Figures.aim(walker.figure, joints, "Turret", MUZZLE.Position * walker.tall, -Vector3.zAxis, target :: Vector3, 1.2, walker.hold)
		end
		joints.Turret = (joints.Turret or CFrame.identity) * kick
		Figures.put(walker.figure, base, { joints = joints, lift = walker.lift })
	end
end

-- THE MAST AND THE BOXES ------------------------------------------------------------------

local function watchMast(model: Instance)
	local body = model:WaitForChild("Body", 5)
	if not body or not body:IsA("BasePart") then
		return
	end
	Foley.at("ArmWind", body.Position)
	model:GetAttributeChangedSignal("Knock"):Connect(function()
		if model:GetAttribute("Hits") == 2 then
			return
		end
		sparks(body.Position + Vector3.new(0, 1, 0), 12)
		Foley.at("PryBreak", body.Position, 0.6)
		local camera = Workspace.CurrentCamera
		if camera and (camera.CFrame.Position - body.Position).Magnitude < 25 then
			Cinema.shake(0.12)
		end
	end)
	model:GetAttributeChangedSignal("Hits"):Connect(function()
		sparks(body.Position + Vector3.new(0, 1, 0), 40)
		Foley.at("EyeDark", body.Position)
		Foley.at("DroneCrash", body.Position)
	end)
end

local function watchBox(model: Instance)
	model:GetAttributeChangedSignal("Broken"):Connect(function()
		local case = model:FindFirstChild("DecorCase")
		if model:GetAttribute("Broken") == true and case and case:IsA("BasePart") then
			sparks(case.Position, 40)
			Foley.at("Shock", case.Position)
			Foley.at("PanelFall", case.Position)
		end
	end)
end

local function each(tag: string, came: (Instance) -> (), gone: ((Instance) -> ())?)
	CollectionService:GetInstanceAddedSignal(tag):Connect(came)
	if gone then
		CollectionService:GetInstanceRemovedSignal(tag):Connect(gone)
	end
	for _, item in CollectionService:GetTagged(tag) do
		task.spawn(came, item)
	end
end

local started = false
function Walkers.start()
	if started or not Walkers.ENABLED then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "WalkerFigures"
	folder.Parent = Workspace
	each("Walker", add, remove)
	each("ControlMast", watchMast)
	each("WallBox", watchBox)
	RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local near = 0
		for _, walker in walkers do
			step(walker, math.min(dt, 0.1), eye)
			if not walker.isOurs and walker.mode ~= "Down" and (walker.last - eye).Magnitude < 60 then
				near += 1
			end
		end
		glare += (math.min(1, 3 / math.max(1, near)) - glare) * math.min(1, 2 * dt)
	end)
end

-- For a shot (client/Sidearm.luau): each piece of it where it is drawn. Nil for anything else,
-- and for one that is too far off to be drawn.
function Walkers.shape(model: Instance): ((Vector3, Vector3) -> number?)?
	local walker = walkers[model :: Model]
	return if walker and not walker.isParked then Figures.shape(walker.figure) else nil
end

return Walkers
