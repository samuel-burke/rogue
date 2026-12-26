--!strict
-- EON's drones, outside the base (the rules are in shared/DroneRules.luau):
--
--   Bomber   a convoy of them, straight over the base, one bomb each. Or for a mission
--            one that lines up on its target with a red line,
--            then dives into it and blows up
--   Spy      hangs in front of the garage or follows whoever is outside. While it
--            sees somebody EON's strikes come sooner
--
-- Hazards.luau starts them, as it does the ones in MoreHazards.luau, and lends
-- them its drone. Shots come in through Drones.hit.
--
-- Shared: the player attribute Spied, on whoever is being watched, and Spied on
-- the round while anybody is. On a drone's model: Kind, Hits (2 once it is
-- down), Blink (blinks a second) and Watching.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local DroneRules = require(ReplicatedStorage.Shared.DroneRules)
local DroneBody = require(script.Parent.DroneBody)
local Places = require(ReplicatedStorage.Shared.Places)

export type Item = {
	endsAt: number,
	at: Vector3,
	level: number,
	what: string?, -- for the marker
	step: (dt: number) -> boolean,
	finish: () -> (),
}
export type Body = { model: Model, body: Part, align: AlignPosition, hits: number }
export type Hooks = {
	folder: Folder,
	round: Instance,
	make: (start: Vector3, parent: Instance, look: string?) -> Body,
	drop: (drone: Body) -> (), -- it falls, smoking
	-- It can be shot from now on. `weak` is the name of the part that counts double.
	aimed: (drone: Body, onHit: (player: Player, blow: Gunplay.Blow) -> (), weak: string) -> (),
	lost: (drone: Body) -> (), -- and now it cannot
	push: (from: Vector3, player: Player, strength: number) -> (),
	rootOf: (player: Player) -> BasePart?,
	damage: (amount: number, kind: string) -> (), -- nothing once the round is over
	isOn: () -> boolean, -- a round is still running
	oneShot: () -> boolean, -- the crew has bought heavy rounds
	struck: (target: DroneRules.TargetName, at: Vector3) -> (), -- what a bomb breaks
	isEasy: () -> boolean,
	reward: (player: Player, amount: number) -> (),
}
type Bomber = {
	drone: Body,
	target: DroneRules.Target,
	from: Vector3,
	clock: number, -- since it set out. Under 0 it has not yet
	steppedAt: number, -- when `clock` was last moved on
	aim: number,
	seed: number,
	line: Beam,
	mark: Part,
	onBomb: (() -> ())?, -- instead of the usual damage
}
type Spy = { drone: Body, look: Vector3, beam: Beam, lamp: SpotLight, far: Attachment, index: number }

local RED = Color3.fromRGB(255, 40, 25)
local PALE = Color3.fromRGB(190, 225, 255)
local SPY_BEAM = 44
local TURN_SPEED = 2.2 -- how fast the spy's cone swings
local FLAT = Vector3.new(1, 0, 1)

local Drones = {}

local hooks: Hooks
local random = Random.new()
local handlers: { [Body]: (player: Player, blow: Gunplay.Blow) -> () } = {}
local falls: { [Body]: () -> () } = {} -- brings one down, whoever hit it
local watches: { [Player]: DroneRules.Watch } = {}
local spies: { Spy } = {}
local isSpied = false
local goal: { target: DroneRules.Target, onBomb: () -> () }? = nil
local sight = RaycastParams.new()
sight.FilterType = Enum.RaycastFilterType.Exclude

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function levelOf(drone: Body): AlignOrientation?
	return drone.body:FindFirstChildOfClass("AlignOrientation")
end

local function face(drone: Body, way: Vector3)
	local level = levelOf(drone)
	if level and way.Magnitude > 0.01 then
		level.CFrame = CFrame.lookAt(Vector3.zero, way)
	end
end

local function attach(parent: Instance, at: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Position = at
	a.Parent = parent
	return a
end

local function ray(drone: Body, to: Attachment, color: Color3, wide: number, wider: number, faint: number): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = attach(drone.body, Vector3.new(0, -0.1, -0.9))
	beam.Attachment1 = to
	beam.Color = ColorSequence.new(color)
	beam.Width0 = wide
	beam.Width1 = wider
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Segments = 1
	beam.Transparency = NumberSequence.new(faint, 1 - (1 - faint) * 0.4)
	beam.Parent = drone.body
	return beam
end

-- Hits that do not bring it down knock it back a little, so a hit is felt.
local function onHit(drone: Body, shots: number, weak: string, onDown: () -> ())
	falls[drone] = function()
		drone.hits = math.max(drone.hits, shots)
		drone.model:SetAttribute("Hits", 2)
		drone.model:SetAttribute("Health", 0)
		falls[drone] = nil
		handlers[drone] = nil
		hooks.lost(drone)
		onDown()
	end
	handlers[drone] = function(player: Player, blow: Gunplay.Blow)
		if drone.hits >= shots then
			return
		end
		drone.hits += if hooks.oneShot() then shots else blow.much
		local isDown = drone.hits >= shots - 0.01
		hooks.reward(player, if isDown then 2 else 1)
		if isDown then
			falls[drone]()
		else
			drone.model:SetAttribute("Hits", math.min(drone.hits / shots, 0.99))
			drone.model:SetAttribute("Health", math.max(0, 1 - drone.hits / shots))
			local root = hooks.rootOf(player)
			local away = if root then drone.body.Position - root.Position else Vector3.yAxis
			drone.body.AssemblyLinearVelocity += (if away.Magnitude > 0.1 then away.Unit else Vector3.yAxis) * (15 + 7 * blow.much)
			drone.body.AssemblyAngularVelocity += Vector3.new(random:NextNumber(-6, 6), 0, random:NextNumber(-6, 6))
		end
	end
	hooks.aimed(drone, handlers[drone], weak)
end

local function forget(drone: Body)
	falls[drone] = nil
	if handlers[drone] then
		handlers[drone] = nil
		hooks.lost(drone)
	end
end

-- Every client hears an Explosion (client/Foley.luau) and dresses it up
-- (client/DroneFx.luau).
local function boom(at: Vector3)
	local e = Instance.new("Explosion")
	e.BlastPressure = 0
	e.BlastRadius = 0
	e.DestroyJointRadiusPercent = 0
	e.ExplosionType = Enum.ExplosionType.NoCraters
	e.Position = at
	e.Parent = Workspace
	for _, player in Players:GetPlayers() do
		local root = hooks.rootOf(player)
		local strength = if root then DroneRules.push((root.Position - at).Magnitude) else 0
		if strength > 0 then
			hooks.push(at, player, strength)
		end
	end
end

-- BOMBERS ------------------------------------------------------------------------

local function makeBomber(target: DroneRules.Target, delay: number, aim: number): Bomber
	local from = DroneRules.FROM[random:NextInteger(1, #DroneRules.FROM)]
	local drone = hooks.make(from, hooks.folder, "BomberDrone")
	drone.model:SetAttribute("Kind", "Bomber")
	drone.model:ScaleTo(1.7)
	drone.align.MaxVelocity = 260
	drone.align.Responsiveness = 45
	-- Something slung under it, or it is only a drone. Its own model has one.
	if not drone.model:FindFirstChild("Bomb", true) then
		local bomb = Instance.new("Part")
		bomb.Name = "Bomb"
		bomb.Shape = Enum.PartType.Cylinder
		bomb.Size = Vector3.new(2.6, 1, 1)
		bomb.Color = Color3.fromRGB(150, 40, 28)
		bomb.Material = Enum.Material.Metal
		bomb.CanCollide = false
		bomb.CanQuery = false
		bomb.CanTouch = false
		bomb.Massless = true
		bomb.CFrame = drone.body.CFrame * CFrame.new(0, -1.1, 0) * CFrame.Angles(0, math.rad(90), 0)
		bomb.Parent = drone.model
		local joint = Instance.new("WeldConstraint")
		joint.Part0 = drone.body
		joint.Part1 = bomb
		joint.Parent = bomb
	end

	-- What it is going for, seen from the yard and from the drone.
	local mark = Instance.new("Part")
	mark.Name = "BombMark"
	mark.Anchored = true
	mark.CanCollide = false
	mark.CanQuery = false
	mark.CanTouch = false
	mark.Transparency = 1
	mark.Size = Vector3.one
	mark.Position = target.at
	mark.Parent = hooks.folder
	local glow = Instance.new("PointLight")
	glow.Color = RED
	glow.Range = 18
	glow.Brightness = 0
	glow.Shadows = false
	glow.Parent = mark
	local line = ray(drone, attach(mark, Vector3.zero), RED, 0.18, 0.5, 0.25)
	line.Enabled = false
	return { drone = drone, target = target, from = from, clock = -delay, steppedAt = os.clock(), aim = aim, seed = random:NextNumber(0, 6), line = line, mark = mark }
end

-- THE CONVOY. Whether the last one was sent back.
local wasTurned = false
function Drones.wasTurned(): boolean
	return wasTurned
end

local function letGo(from: Vector3, to: Vector3, onLand: () -> ())
	local bomb = Instance.new("Part")
	bomb.Name = "FallingBomb"
	bomb.Shape = Enum.PartType.Cylinder
	bomb.Size = Vector3.new(3.4, 1.2, 1.2)
	bomb.Color = Color3.fromRGB(60, 26, 22)
	bomb.Material = Enum.Material.Metal
	bomb.Anchored = true
	bomb.CanCollide, bomb.CanQuery, bomb.CanTouch = false, false, false
	bomb.Position = from
	local lamp = Instance.new("PointLight")
	lamp.Color, lamp.Range, lamp.Brightness, lamp.Shadows = RED, 14, 4, false
	lamp.Parent = bomb
	bomb.Parent = hooks.folder
	local began, last = os.clock(), from
	local fall: RBXScriptConnection
	fall = RunService.Heartbeat:Connect(function()
		local t = math.min(1, (os.clock() - began) / DroneRules.FALLS)
		local at = Vector3.new(from.X + (to.X - from.X) * t, from.Y + (to.Y - from.Y) * t * t, from.Z + (to.Z - from.Z) * t)
		if (at - last).Magnitude > 0.01 then
			bomb.CFrame = CFrame.lookAt(at, at + (at - last)) * CFrame.Angles(0, math.rad(90), 0)
		end
		last = at
		if t >= 1 then
			fall:Disconnect()
			bomb:Destroy()
			if hooks.isOn() then
				boom(to)
				onLand()
			end
		end
	end)
end

type Flier = { drone: Body, index: number, at: Vector3, way: Vector3, state: "In" | "Dropped" | "Back", backFor: number, side: number }

local function startConvoy(item: Item, crew: number)
	local wanted, enough = DroneRules.bombers(crew), DroneRules.enough(crew)
	local aim = DroneRules.aimSeconds(crew, hooks.isEasy())
	local way = DroneRules.way(random:NextNumber())
	local list: { Flier } = {}
	local downed, landed, falling = 0, 0, 0
	local clock, steppedAt = 0, os.clock()
	wasTurned = false
	local function remove(flier: Flier)
		local at = table.find(list, flier)
		if at then
			table.remove(list, at)
		end
		forget(flier.drone)
	end
	for index = 1, wanted do
		local at = DroneRules.convoyAt(index, way, 0, aim)
		local drone = hooks.make(at, hooks.folder, "BomberDrone")
		drone.model:SetAttribute("Kind", "Bomber")
		drone.model:SetAttribute("Blink", 2)
		drone.model:ScaleTo(1.9)
		drone.align.MaxVelocity = 260
		drone.align.Responsiveness = 45
		local flier: Flier = { drone = drone, index = index, at = at, way = way, state = "In", backFor = 0, side = if index % 2 == 0 then 1 else -1 }
		table.insert(list, flier)
		onHit(drone, DroneRules.BOMBER_SHOTS, "Bomb", function()
			remove(flier)
			hooks.drop(drone)
			boom(drone.body.Position)
			-- One that has let go of its bomb is worth nothing to anybody.
			if flier.state ~= "In" then
				return
			end
			downed += 1
			if downed >= enough and not wasTurned then
				for _, other in list do
					if other.state == "In" then
						wasTurned = true
						other.state = "Back"
						other.drone.model:SetAttribute("Blink", 6)
						forget(other.drone)
					end
				end
				-- Nobody left to turn: they are all down, which is better still.
				wasTurned = true
			end
		end)
	end
	local function show()
		local first: Flier? = nil
		for _, flier in list do
			if flier.state == "In" and (not first or flier.index < first.index) then
				first = flier
			end
		end
		item.what = "THE BASE"
		if first then
			item.at = first.drone.body.Position
			item.endsAt = now() + DroneRules.dropsAt(first.index, aim) + DroneRules.FALLS - clock
		else
			item.endsAt = 0
		end
	end
	show()
	-- On every frame: the round only steps ten times a second.
	local seen = os.clock()
	local flight = RunService.Heartbeat:Connect(function()
		local at = os.clock()
		local dt = math.min(at - seen, 0.1)
		seen = at
		local ran = clock + math.min(at - steppedAt, 0.3)
		for _, flier in list do
			local before = flier.at
			if flier.state == "Back" then
				-- Round, and up, and off again.
				flier.backFor += dt
				local turned = math.min(1, flier.backFor * DroneRules.BACK / math.pi) * math.pi
				local out = CFrame.Angles(0, turned * flier.side, 0) * flier.way
				flier.at += (out * DroneRules.SPEED * 1.4 + Vector3.new(0, 7, 0)) * dt
			else
				flier.at = DroneRules.convoyAt(flier.index, way, ran, aim)
			end
			flier.drone.align.Position = flier.at
			local going = (flier.at - before) * FLAT
			face(flier.drone, if going.Magnitude > 0.02 then going else flier.way)
		end
	end)
	item.step = function(dt)
		clock += dt
		steppedAt = os.clock()
		for _, flier in table.clone(list) do
			if flier.state == "In" and clock >= DroneRules.dropsAt(flier.index, aim) then
				flier.state = "Dropped"
				falling += 1
				letGo(flier.drone.body.Position, DroneRules.DROPS_ON[(flier.index - 1) % #DroneRules.DROPS_ON + 1], function()
					falling -= 1
					landed += 1
					hooks.damage(DroneRules.ALL_DAMAGE / wanted, "Bomb")
					-- One of them breaks something. More would be a second day's work.
					if landed == 1 and hooks.isOn() then
						local target = DroneRules.pickTarget(random:NextNumber(), {})
						hooks.struck(target.name, target.at)
					end
				end)
			elseif (flier.state == "Dropped" and DroneRules.isPast(flier.index, clock, aim)) or (flier.state == "Back" and flier.backFor > DroneRules.BACK_SECONDS) then
				remove(flier)
				flier.drone.model:Destroy()
			end
		end
		show()
		item.level = downed / enough
		return #list == 0 and falling <= 0
	end
	item.finish = function()
		flight:Disconnect()
		for _, flier in table.clone(list) do
			remove(flier)
			flier.drone.model:Destroy()
		end
	end
end

local function startBombers(item: Item, crew: number)
	local mission = goal
	if not mission then
		startConvoy(item, crew)
		return
	end
	local wanted = 1
	local list: { Bomber } = {}
	local aim = DroneRules.aimSeconds(crew, hooks.isEasy())
	for index = 1, wanted do
		local target = mission.target
		local bomber = makeBomber(target, (index - 1) * DroneRules.STAGGER, aim)
		bomber.onBomb = mission.onBomb
		table.insert(list, bomber)
	end
	local function remove(bomber: Bomber)
		local at = table.find(list, bomber)
		if at then
			table.remove(list, at)
		end
		forget(bomber.drone)
		bomber.mark:Destroy()
	end
	for _, bomber in list do
		onHit(bomber.drone, DroneRules.BOMBER_SHOTS, "Bomb", function()
			-- What it carries goes off with it.
			local at = bomber.drone.body.Position
			remove(bomber)
			hooks.drop(bomber.drone)
			boom(at)
		end)
	end
	-- The marker is about whichever hits first.
	local function show()
		local first = list[1]
		if first then
			item.at = first.drone.body.Position
			item.what = first.target.title
			item.endsAt = now() + DroneRules.hitsAfter(first.aim) - first.clock
		end
	end
	show()
	-- The round steps ten times a second. It flies on every frame, or it would
	-- come down in jerks and nobody could lead it.
	local flight = RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		for _, bomber in list do
			local ran = math.max(bomber.clock + math.min(clock - bomber.steppedAt, 0.3), 0)
			local at = DroneRules.bomberAt(bomber.target, bomber.from, ran, bomber.aim, bomber.seed)
			bomber.drone.align.Position = at
			local way = bomber.target.at - at
			local phase = DroneRules.phase(ran, bomber.aim)
			if phase == "Aim" then
				-- Along the way it flies.
				local next = DroneRules.bomberAt(bomber.target, bomber.from, ran + 0.12, bomber.aim, bomber.seed) - at
				way = if next.Magnitude > 0.3 then next else way * FLAT
			end
			face(bomber.drone, if phase == "In" then way * FLAT else way)
		end
	end)
	item.step = function(dt)
		for _, bomber in table.clone(list) do
			bomber.clock += dt
			bomber.steppedAt = os.clock()
			local drone = bomber.drone
			local clock = math.max(bomber.clock, 0)
			local phase = DroneRules.phase(clock, bomber.aim)
			if phase == "Gone" then
				remove(bomber)
				drone.model:Destroy()
				boom(bomber.target.at)
				if bomber.onBomb then
					bomber.onBomb()
				end
				continue
			end
			local ran = clock - DroneRules.IN_SECONDS
			bomber.line.Enabled = phase == "Dive" or (phase == "Aim" and bomber.aim - ran < DroneRules.LOCKS)
			local glow = bomber.mark:FindFirstChildOfClass("PointLight")
			if glow then
				glow.Brightness = if bomber.line.Enabled then 3 else 0
			end
			local blink = math.round(DroneRules.blink(clock, bomber.aim) * 2) / 2
			if drone.model:GetAttribute("Blink") ~= blink then
				drone.model:SetAttribute("Blink", blink)
			end
			if drone.model:GetAttribute("Phase") ~= phase then
				drone.model:SetAttribute("Phase", phase)
			end
		end
		show()
		item.level = 1 - #list / wanted
		return #list == 0
	end
	item.finish = function()
		flight:Disconnect()
		for _, bomber in table.clone(list) do
			remove(bomber)
			bomber.drone.model:Destroy()
		end
	end
end

-- SPIES --------------------------------------------------------------------------

local function isClear(from: Vector3, character: Model, to: Vector3): boolean
	local hit = Workspace:Raycast(from, to - from, sight)
	return hit == nil or hit.Instance:IsDescendantOf(character)
end

-- The head or the chest is enough.
local function sees(spy: Spy, player: Player): boolean
	local root = hooks.rootOf(player)
	local character = player.Character
	if not root or not character then
		return false
	end
	local eye = spy.drone.body.Position
	if not DroneRules.isInCone(eye, spy.look, root.Position) then
		return false
	end
	return isClear(eye, character, root.Position + Vector3.new(0, 1.8, 0)) or isClear(eye, character, root.Position)
end

local function setSpied(player: Player, isOn: boolean)
	local value = if isOn then true else nil
	if player:GetAttribute("Spied") ~= value then
		player:SetAttribute("Spied", value)
	end
end

local function clearWatches()
	for player in watches do
		setSpied(player, false)
	end
	table.clear(watches)
	isSpied = false
	hooks.round:SetAttribute("Spied", false)
end

local function makeSpy(index: number): Spy
	local from = DroneRules.FROM[random:NextInteger(1, #DroneRules.FROM)]
	local drone = hooks.make(from, hooks.folder, "SpyDrone")
	drone.model:SetAttribute("Kind", "Spy")
	drone.align.MaxVelocity = 60
	drone.align.Responsiveness = 8
	local far = attach(drone.body, Vector3.new(0, 0, -SPY_BEAM))
	local beam = ray(drone, far, PALE, 0.5, 26, 0.82)
	local eye = drone.model:FindFirstChild("Eye")
	local lamp = Instance.new("SpotLight")
	lamp.Face = Enum.NormalId.Front
	lamp.Angle = 48
	lamp.Range = 60
	lamp.Brightness = 5
	lamp.Color = PALE
	lamp.Shadows = true
	lamp.Parent = if eye then eye else drone.body
	return { drone = drone, look = -Vector3.zAxis, beam = beam, lamp = lamp, far = far, index = index }
end

-- Somebody outside, the nearest to it.
local function outsider(spy: Spy): BasePart?
	local best: BasePart?, nearest = nil, 140
	for _, player in Players:GetPlayers() do
		local root = hooks.rootOf(player)
		if root and Places.zone(root.Position) == "OUTSIDE" and DroneRules.isOutside(root.Position) then
			local distance = (root.Position - spy.drone.body.Position).Magnitude
			if distance < nearest then
				best, nearest = root, distance
			end
		end
	end
	return best
end

local function startSpies(item: Item, crew: number)
	local wanted = DroneRules.spies(crew)
	local clock = 0
	table.clear(spies)
	for index = 1, wanted do
		local spy = makeSpy(index)
		table.insert(spies, spy)
		onHit(spy.drone, DroneRules.SPY_SHOTS, "Eye", function()
			local at = table.find(spies, spy)
			if at then
				table.remove(spies, at)
			end
			spy.beam:Destroy()
			spy.lamp:Destroy()
			hooks.drop(spy.drone)
		end)
	end
	item.at = spies[1].drone.body.Position
	item.endsAt = 0
	item.step = function(dt)
		clock += dt
		local seen: { [Player]: boolean } = {}
		local isLeaving = clock > DroneRules.SPY_SECONDS
		for _, spy in spies do
			local drone = spy.drone
			local here = drone.body.Position
			local follow = outsider(spy)
			local goal = if isLeaving
				then DroneRules.FROM[spy.index]
				else DroneRules.spyAt(if follow then follow.Position else nil, here, clock, spy.index)
			local pace = if isLeaving or here.Z > 95 then 45 else DroneRules.SPY_SPEED
			drone.align.Position = DroneRules.spyStep(drone.align.Position, goal, pace * dt)

			-- It turns to whoever it can see best.
			local wish = if follow then follow.Position - here else Vector3.new(math.sin(clock * 0.6) * 16, 3, 4) - here
			for _, player in Players:GetPlayers() do
				local root = hooks.rootOf(player)
				if root and watches[player] and watches[player].level > 0.3 and sees(spy, player) then
					wish = root.Position - here
				end
			end
			if wish.Magnitude > 0.1 then
				local turned = spy.look:Lerp(wish.Unit, math.min(1, TURN_SPEED * dt))
				spy.look = if turned.Magnitude > 0.05 then turned.Unit else wish.Unit
			end
			face(drone, spy.look)
			if not isLeaving then
				for _, player in Players:GetPlayers() do
					seen[player] = seen[player] or sees(spy, player)
				end
			end
		end
		isSpied = false
		for _, player in Players:GetPlayers() do
			local watch = watches[player]
			if not watch then
				watch = DroneRules.newWatch()
				watches[player] = watch
			end
			local isOn = DroneRules.stepWatch(watch, dt, seen[player] == true)
			setSpied(player, isOn)
			isSpied = isSpied or isOn
		end
		if hooks.round:GetAttribute("Spied") ~= isSpied then
			hooks.round:SetAttribute("Spied", isSpied)
		end
		for _, spy in spies do
			if spy.drone.model:GetAttribute("Watching") ~= isSpied then
				spy.drone.model:SetAttribute("Watching", isSpied)
				local color = if isSpied then RED else PALE
				spy.beam.Color = ColorSequence.new(color)
				spy.lamp.Color = color
				DroneBody.lens(spy.drone.model, color)
			end
		end
		local first = spies[1]
		if first then
			item.at = first.drone.body.Position
		end
		item.level = 1 - #spies / wanted
		return #spies == 0 or clock > DroneRules.SPY_SECONDS + 5
	end
	item.finish = function()
		for _, spy in spies do
			forget(spy.drone)
			spy.drone.model:Destroy()
		end
		table.clear(spies)
		clearWatches()
	end
end

-- FOR HAZARDS.LUAU ----------------------------------------------------------------

-- Seconds to take off the wait for the next strike.
function Drones.hurry(dt: number): number
	return DroneRules.hurry(dt, isSpied)
end

-- For the gun on the roof (AirDefence.luau): the drone at the base that matters most,
-- a bomber before a spy, or nothing. And later it is brought down, if it is still up.
function Drones.mark(): Model?
	local best: Model? = nil
	for drone in falls do
		if not best or drone.model:GetAttribute("Kind") == "Bomber" then
			best = drone.model
		end
	end
	return best
end

function Drones.fell(model: Model): BasePart?
	for drone, fall in falls do
		if drone.model == model then
			fall()
			return drone.body
		end
	end
	return nil
end

-- From now on bombers come one at a time and go for this, for a mission away from
-- the base. With nothing, they are back to the base.
function Drones.goFor(target: DroneRules.Target?, onBomb: (() -> ())?)
	goal = if target and onBomb then { target = target, onBomb = onBomb } else nil
end

function Drones.begin(kind: string, item: Item, crew: number): boolean
	if kind == "Bomber" then
		startBombers(item, crew)
	elseif kind == "Spy" then
		startSpies(item, crew)
	else
		return false
	end
	return true
end

-- Two bombs on the garage door while something is already at it, or two reasons
-- to be outside when the door is shut, would be no choice at all.
function Drones.clash(kind: string, other: string): boolean
	local isDrone = kind == "Bomber" or kind == "Spy"
	return (isDrone and other == "Siege") or (kind == "Siege" and (other == "Bomber" or other == "Spy"))
end

function Drones.build(new: Hooks)
	hooks = new
	sight.FilterDescendantsInstances = { new.folder }
	new.round:SetAttribute("Spied", false)
	Players.PlayerRemoving:Connect(function(player: Player)
		watches[player] = nil
	end)
end

return Drones
