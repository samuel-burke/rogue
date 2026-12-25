--!strict
-- Three more kinds of trouble for Hazards.luau, all in the legs. No panels.
--
--   Eye    a searchlight comes down and hunts. Freeze in its light, or hide
--          behind something, while somebody else holds down its main switch
--   Cable  a live cable tears loose. One holds the main switch down, so that
--          another can carry the cable to its socket
--   Gale   the intake fan blows backwards and throws crates. Get across the
--          hall against the wind and wind its brake shut
--
-- The switches, sockets and the fan always stand in the hall, so the crew
-- learn where they are. The rest is made for one hazard and goes with it.
-- client/MoreHazardsHud.luau moves the lamps, the fan and the wind.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Credits = require(script.Parent.Credits)
local Hands = require(script.Parent.Hands)
local Kit = require(script.Parent.DecorKit)
local Moves = require(script.Parent.Moves)
local Props = require(script.Parent.Props)

-- What Hazards.luau runs. It has a few fields of its own as well.
export type Item = {
	endsAt: number,
	at: Vector3,
	level: number,
	step: (dt: number) -> boolean,
	finish: () -> (),
}
export type Hooks = {
	folder: Folder,
	round: Instance,
	push: (player: Player, from: Vector3, strength: number) -> (),
	rootOf: (player: Player) -> BasePart?,
	damage: (amount: number, kind: string) -> (), -- nothing once the round is over
	isOn: () -> boolean, -- a round is still running
}
type Fixture = {
	at: Vector3, -- where the hands go
	base: CFrame,
	prompt: ProximityPrompt,
	by: { [Player]: boolean },
	turn: (share: number) -> (),
}
type Socket = { at: Vector3, base: CFrame, light: PointLight, setPlug: (isIn: boolean) -> () }
type Cable = {
	model: Model,
	head: Part,
	align: AlignPosition,
	level: AlignOrientation,
	prompt: ProximityPrompt,
	sparks: ParticleEmitter,
	light: PointLight,
	switch: Fixture,
	socket: Socket,
	home: Vector3,
	isLive: boolean,
	isDone: boolean,
	offUntil: number,
	beat: number,
	carrier: Player?,
	grip: Weld?,
}
type Eye = {
	model: Model,
	switch: Fixture,
	from: Vector3,
	aim: Vector3,
	wander: Vector3,
	target: Player?,
	stillFor: number,
	awayFor: number,
	pulled: number,
	isDone: boolean,
}
type Crate = { body: Part, age: number }

local GRIP_REACH = 11
local BIG_CREW = 5 -- from here on there are two lights, or two cables
local HALL_X, HALL_Z = 38, 31

local EYE_SECONDS = 30 -- somebody used to it needs 19, with one stop in its light
local EYE_RADIUS = 7
local EYE_SPEED, EYE_SPEED_ALONE = 14, 11
local EYE_AWAY, EYE_AWAY_ALONE = 4, 6 -- how long it looks elsewhere
local EYE_BORED = 1.8 -- how long to stand still before it does
local EYE_NERVE = 0.45 -- moving in the light for this long gets you hit
local EYE_MOVING = 2.5 -- studs a second
local EYE_PULL, EYE_PULL_ALONE = 5, 3.5
local EYE_HIT, EYE_DAMAGE = 3, 18

local CABLE_SECONDS, CABLE_SECONDS_ALONE = 30, 40 -- one go takes 16. Alone there is time for a second
-- How long the power stays off once nobody holds the switch. Alone, you can
-- just make it. With company, somebody has to stay.
local LINGER, LINGER_ALONE = 0.8, 9
local CABLE_WEIGHT = 0.55
local CABLE_REACH = 5.5
local CABLE_HIT, CABLE_DAMAGE = 2, 20
local CABLE_DARK = 14

local GALE_SECONDS = 26 -- 16 for somebody used to it, 20 for somebody new
local GALE_DAMAGE = 20
local CRATE_HIT = 1.5
local CRATE_SECONDS = 6
local CRATE_REACH = 3.8
local CRATES: { [string]: Vector3 } = { SupplyCrateSmall = Vector3.new(2.1, 1.2, 2.4), SupplyCrateLarge = Vector3.new(4.1, 2.1, 2.4) }

local STEEL = Color3.fromRGB(96, 100, 104)
local BLACK = Color3.fromRGB(24, 25, 27)
local COPPER = Color3.fromRGB(176, 104, 58)
local SPARK = Color3.fromRGB(130, 200, 255)
local AMBER = Color3.fromRGB(255, 178, 70)
local RED = Color3.fromRGB(255, 60, 40)

local FAN = CFrame.lookAt(Vector3.new(-41.3, 12.6, 4.75), Vector3.new(0, 12.6, 4.75)) -- blows along -Z

-- Kinds that would not be fair together: the light punishes anyone who moves.
local CLASHES: { [string]: { [string]: boolean } } = {
	Eye = { Gale = true, Cable = true, Cell = true },
	Gale = { Eye = true },
	Cable = { Eye = true },
	Cell = { Eye = true },
}

local MoreHazards = {}

local hooks: Hooks
local random = Random.new()
-- The first switch and socket are one job, the second another.
local switches: { Fixture } = {}
local sockets: { Socket } = {}
local fan: Model
local brake: Fixture
local dust: ParticleEmitter
local beacon: PointLight

function MoreHazards.clash(kind: string, other: string): boolean
	local list = CLASHES[kind]
	return list ~= nil and list[other] == true
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function flat(way: Vector3): Vector3
	return way * Vector3.new(1, 0, 1)
end

-- Titles for these are optional: see Credits.luau.
local function credit(player: Player, kind: string, amount: number)
	local has = (Credits :: any).has
	if has and has(kind) then
		Credits.add(player, kind, amount)
	end
end

local function zap(player: Player, from: Vector3, strength: number)
	hooks.push(player, from, strength)
	player:SetAttribute("ZappedAt", now())
end

-- Everyone on their feet in the hall.
local function inHall(): { [Player]: BasePart }
	local list: { [Player]: BasePart } = {}
	for _, player in Players:GetPlayers() do
		local root = hooks.rootOf(player)
		if root and math.abs(root.Position.X) < 41.5 and math.abs(root.Position.Z) < 33.5 and root.Position.Y < 20 then
			list[player] = root
		end
	end
	return list
end

local function isAlone(): boolean
	local count = 0
	for _, player in Players:GetPlayers() do
		local root = hooks.rootOf(player)
		if root and root.Position.Magnitude < 75 then
			count += 1
		end
	end
	return count < 2
end

-- THINGS TO HOLD ---------------------------------------------------------------

local function fixture(hub: BasePart, base: CFrame, action: string, name: string, turn: (share: number) -> ()): Fixture
	local light = Instance.new("PointLight")
	light.Color = AMBER
	light.Range = 13
	light.Brightness = 0
	light.Shadows = false
	light.Parent = hub
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = name
	-- It never triggers: the server counts how long it is held.
	prompt.HoldDuration = 60
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = hub
	local new: Fixture = { at = hub.Position, base = base, prompt = prompt, by = {}, turn = turn }
	prompt.PromptButtonHoldBegan:Connect(function(player)
		if prompt.Enabled then
			new.by[player] = true
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player)
		new.by[player] = nil
		player:SetAttribute("Grip", nil)
	end)
	prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
		light.Brightness = if prompt.Enabled then 2.5 else 0
	end)
	return new
end

local function open(item: Fixture)
	table.clear(item.by)
	item.prompt.Enabled = true
end

local function close(item: Fixture)
	item.prompt.Enabled = false
	for player in item.by do
		player:SetAttribute("Grip", nil)
	end
	table.clear(item.by)
	item.turn(0)
end

-- Who has hold of it now.
local function hands(item: Fixture): { Player }
	local list: { Player } = {}
	for _, player in Players:GetPlayers() do
		if item.by[player] then
			local root = hooks.rootOf(player)
			if root and (root.Position - item.at).Magnitude < GRIP_REACH then
				player:SetAttribute("Grip", true)
				table.insert(list, player)
			else
				item.by[player] = nil
				player:SetAttribute("Grip", nil)
			end
		end
	end
	return list
end

-- Moves some meshes of a prop about a pivot.
local function mover(prop: Model?, names: { string }, pivot: CFrame, angle: (share: number) -> CFrame): (share: number) -> ()
	local pieces: { { part: BasePart, from: CFrame } } = {}
	for _, item in if prop then prop:GetChildren() else {} do
		if item:IsA("BasePart") and table.find(names, item.Name) then
			table.insert(pieces, { part = item, from = pivot:ToObjectSpace(item.CFrame) })
		end
	end
	local last = 0
	return function(share: number)
		if share ~= last then
			last = share
			for _, piece in pieces do
				piece.part.CFrame = pivot * angle(share) * piece.from
			end
		end
	end
end

local CABINET = 0.7 -- the plant's cabinets, cut down for the hall

-- A cabinet against the wall. `base` is on the floor and looks into the room.
local function cabinet(parent: Instance, name: string, propName: string, base: CFrame, words: string, screen: CFrame, size: Vector3): (Model, Model?)
	local model = Instance.new("Model")
	model.Name = name
	local case = Kit.solid(Kit.metal(Kit.part(model, "Case", Vector3.new(6.2, 8.6, 1.9), base * CFrame.new(0, 4.3, -0.95), STEEL)))
	local prop = Props.place(propName, model, base)
	if prop then
		case.Transparency = 1
		case.CastShadow = false
	end
	local face = Kit.part(model, "Face", size, base * screen, BLACK)
	local gui = Kit.face(face, Enum.NormalId.Front, 30, 0.4)
	for index, word in string.split(words, " ") do
		Kit.lettering(gui, word, 0.08 + (index - 1) * 0.44, 0.4, AMBER)
	end
	model.WorldPivot = base
	model:ScaleTo(CABINET)
	model.Parent = parent
	return model, prop
end

local function buildSwitch(parent: Instance, base: CFrame): Fixture
	local model, prop = cabinet(parent, "MainSwitch", "BreakerUnit", base, "MAIN SWITCH", CFrame.new(0, 6.5, -2.15), Vector3.new(5, 4.2, 0.3))
	local pivot = base * CFrame.new(0, 2.6 * CABINET, -2.05 * CABINET)
	local hub = Kit.part(model, "Hub", Vector3.one * 0.4, pivot * CFrame.new(0, 0.9, -0.6), STEEL)
	hub.Transparency = 1
	return fixture(hub, base, "Hold it down", "MAIN SWITCH", mover(prop, { "Handle", "HandleMetal" }, pivot, function(share)
		return CFrame.Angles(math.rad(-70) * share, 0, 0)
	end))
end

local function buildSocket(parent: Instance, base: CFrame): Socket
	local model, prop = cabinet(parent, "CableSocket", "JunctionUnit", base, "CABLE POINT", CFrame.new(0, 5.6, -2.15), Vector3.new(4.6, 3.6, 0.3))
	local hub = Kit.part(model, "Hub", Vector3.one * 0.4, base * CFrame.new(0, 1.4 * CABINET, -1.6 * CABINET), STEEL)
	hub.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = Kit.CABLE
	light.Range = 14
	light.Brightness = 0
	light.Shadows = false
	light.Parent = hub
	return {
		at = hub.Position,
		base = base,
		light = light,
		-- Its own plug stands in for the loose one while nothing is wrong.
		setPlug = function(isIn: boolean)
			for _, item in if prop then prop:GetChildren() else {} do
				if item:IsA("BasePart") and string.sub(item.Name, 1, 4) == "Plug" then
					item.Transparency = if isIn then 0 else 1
				end
			end
		end,
	}
end

-- THE EYE ------------------------------------------------------------------------

local sightRay = RaycastParams.new()
sightRay.FilterType = Enum.RaycastFilterType.Exclude

local function buildEye(x: number): (Model, Vector3)
	local from = Vector3.new(x, 21.2, 10.2)
	local model = Instance.new("Model")
	model.Name = "EonEye"
	Props.stand("SearchlightMount", model, CFrame.new(from), {
		Kit.metal(Kit.rod(model, "Mount", Vector3.new(x, 26, 10.2), from, 0.55, STEEL)),
		Kit.metal(Kit.box(model, "MountPlate", x, 25.8, 10.2, 2.4, 0.4, 2.4, BLACK)),
	})

	-- Looks along its -Z. The client turns the whole head about the middle.
	local head = Instance.new("Model")
	head.Name = "Head"
	local at = CFrame.lookAt(from, Vector3.new(x, 0, 10.3))
	local lie = CFrame.Angles(0, math.rad(90), 0)
	local function round(name: string, z: number, length: number, wide: number, color: Color3): Part
		local p = Kit.metal(Kit.part(head, name, Vector3.new(length, wide, wide), at * CFrame.new(0, 0, z) * lie, color))
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	local blocks = { round("Housing", 0, 2.4, 2.3, STEEL), round("Rim", -1.25, 0.5, 2.7, BLACK) }
	for index = 0, 2 do
		table.insert(blocks, round("Fin", 0.4 + index * 0.45, 0.14, 2.8, BLACK))
	end
	local lens = Kit.neon(round("Lens", -1.48, 0.1, 2.1, AMBER))
	table.insert(blocks, lens)
	for _, side in { -1.3, 1.3 } do
		table.insert(blocks, Kit.metal(Kit.part(head, "Yoke", Vector3.new(0.25, 0.7, 2), at * CFrame.new(side, 0, 0.2), BLACK)))
	end
	local glass = Props.layer(Props.stand("Searchlight", head, at, blocks, AMBER), "Glow")
	if glass then
		-- The client looks for it by this name, right under the head.
		glass.Name = lens.Name
		glass.Parent = head
	end
	local source = Kit.part(head, "Source", Vector3.one * 0.4, at, AMBER)
	source.Name = "Source"
	source.Transparency = 1
	head.PrimaryPart = source
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Angle = 40
	spot.Range = 60
	spot.Brightness = 9
	spot.Color = AMBER
	spot.Shadows = true
	spot.Parent = source
	local near = Instance.new("Attachment")
	near.Parent = source
	head.Parent = model

	-- The ring of light on the floor, and the shaft down to it.
	local pool = Kit.neon(Kit.disc(model, "Pool", EYE_RADIUS * 2, 0.06, Vector3.new(x, 0.08, 10.2), AMBER))
	pool.Name = "Pool"
	pool.Transparency = 0.75
	local far = Instance.new("Attachment")
	far.Parent = pool
	local shaft = Instance.new("Beam")
	shaft.Name = "Shaft"
	shaft.Attachment0 = near
	shaft.Attachment1 = far
	shaft.Width0 = 1.8
	shaft.Width1 = EYE_RADIUS * 2
	shaft.FaceCamera = true
	shaft.LightEmission = 1
	shaft.LightInfluence = 0
	shaft.Transparency = NumberSequence.new(0.82, 0.94)
	shaft.Color = ColorSequence.new(AMBER)
	shaft.Parent = model
	model:SetAttribute("Radius", EYE_RADIUS)
	model:SetAttribute("Aim", Vector3.new(x, 0, 10.2))
	model.Parent = hooks.folder
	return model, from
end

-- Not behind a tank, a console or somebody else.
local function isLit(eye: Eye, root: BasePart): boolean
	if flat(root.Position - eye.aim).Magnitude > EYE_RADIUS then
		return false
	end
	local hit = Workspace:Raycast(eye.from, root.Position - eye.from, sightRay)
	local character = root.Parent
	return hit == nil or (character ~= nil and hit.Instance:IsDescendantOf(character))
end

local function startEye(item: Item, crew: number)
	local eyes: { Eye } = {}
	local first = random:NextInteger(1, 2)
	local count = if crew >= BIG_CREW then 2 else 1
	for index = 1, count do
		local which = if index == 1 then first else 3 - first
		local x = if count == 1 then 0 elseif which == 1 then 11 else -11
		local model, from = buildEye(x)
		local switch = switches[which]
		open(switch)
		model:SetAttribute("Switch", switch.at)
		local aim = Vector3.new(x, 0, 10.2)
		table.insert(eyes, {
			model = model, switch = switch, from = from, aim = aim, wander = aim, target = nil,
			stillFor = 0, awayFor = 1.5, pulled = 0, isDone = false,
		})
	end
	sightRay.FilterDescendantsInstances = { hooks.folder }
	item.at = eyes[1].switch.at
	item.endsAt = now() + EYE_SECONDS
	local lastAt: { [Player]: Vector3 } = {}
	local shownFor: { [Player]: number } = {}
	local safeUntil: { [Player]: number } = {}
	local isMissed = false

	item.step = function(dt)
		local clock = os.clock()
		local alone = isAlone()
		local crowd = inHall()
		local moving: { [Player]: boolean } = {}
		local isShown: { [Player]: boolean } = {}
		for player, root in crowd do
			local before = lastAt[player]
			lastAt[player] = root.Position
			moving[player] = before ~= nil and dt > 0.02 and flat(root.Position - before).Magnitude / dt > EYE_MOVING
		end
		local done, share = 0, 0
		for _, eye in eyes do
			if eye.isDone then
				done += 1
				share += 1
				continue
			end
			local pullers = hands(eye.switch)
			local need = if alone then EYE_PULL_ALONE else EYE_PULL
			for _, player in pullers do
				-- It sees hands move as well as feet.
				moving[player] = true
				eye.pulled += dt / need
				credit(player, "Switch", dt)
			end
			eye.pulled = math.min(1, eye.pulled)
			eye.switch.turn(eye.pulled)
			share += eye.pulled
			if eye.pulled >= 1 then
				eye.isDone = true
				done += 1
				close(eye.switch)
				eye.model:SetAttribute("Off", true)
				continue
			end

			-- Where it wants to look. It gives up on whoever stands still.
			local target = eye.target
			local prey = if target then crowd[target] else nil
			if eye.awayFor > 0 then
				eye.awayFor -= dt
			elseif not prey then
				-- Runners and whoever is at the switch draw it most.
				local bag: { Player } = {}
				for player in crowd do
					for _ = 1, if moving[player] then 4 else 1 do
						table.insert(bag, player)
					end
				end
				eye.target = if #bag > 0 then bag[random:NextInteger(1, #bag)] else nil
				eye.stillFor = 0
			elseif target and not moving[target] and flat(prey.Position - eye.aim).Magnitude < EYE_RADIUS then
				eye.stillFor += dt
				if eye.stillFor > EYE_BORED then
					eye.target = nil
					eye.awayFor = if alone then EYE_AWAY_ALONE else EYE_AWAY
					-- Off to the other side of the hall.
					eye.wander = Vector3.new(
						-math.sign(eye.aim.X + 0.1) * random:NextNumber(8, HALL_X),
						0,
						-math.sign(eye.aim.Z + 0.1) * random:NextNumber(4, HALL_Z)
					)
				end
			else
				eye.stillFor = 0
			end
			local goal = if eye.awayFor <= 0 and prey then prey.Position else eye.wander
			goal = Vector3.new(math.clamp(goal.X, -HALL_X, HALL_X), 0, math.clamp(goal.Z, -HALL_Z, HALL_Z))
			local way = goal - eye.aim
			local reach = (if alone then EYE_SPEED_ALONE else EYE_SPEED) * dt
			eye.aim = if way.Magnitude <= reach then goal else eye.aim + way.Unit * reach
			eye.model:SetAttribute("Aim", eye.aim)

			local isHot = false
			for player, root in crowd do
				if isLit(eye, root) then
					isHot = true
					if moving[player] and (safeUntil[player] or 0) < clock then
						isShown[player] = true
						if (shownFor[player] or 0) + dt > EYE_NERVE then
							shownFor[player] = 0
							isShown[player] = nil
							safeUntil[player] = clock + 2.5
							zap(player, Vector3.new(eye.aim.X, root.Position.Y, eye.aim.Z), 50)
							eye.target = nil
							eye.awayFor = 1.5
							hooks.damage(EYE_HIT, "Eye")
						end
					end
				end
			end
			eye.model:SetAttribute("Hot", if isHot then true else nil)
		end
		for player in crowd do
			shownFor[player] = if isShown[player] then (shownFor[player] or 0) + dt else math.max(0, (shownFor[player] or 0) - dt * 2)
		end
		item.level = share / #eyes
		for _, eye in eyes do
			if not eye.isDone then
				item.at = eye.switch.at
				break
			end
		end
		if done == #eyes then
			return true
		end
		isMissed = now() >= item.endsAt
		return isMissed
	end
	item.finish = function()
		for _, eye in eyes do
			if not eye.isDone then
				close(eye.switch)
			end
		end
		local isOn = hooks.isOn()
		if isMissed and isOn then
			for player, root in inHall() do
				zap(player, root.Position + root.CFrame.LookVector, 55)
			end
			hooks.damage(EYE_DAMAGE, "Eye")
		end
		for _, eye in eyes do
			eye.model:SetAttribute("Off", true)
			local model = eye.model
			if isOn then
				task.delay(1.5, function()
					model:Destroy()
				end)
			else
				model:Destroy()
			end
		end
	end
end

-- THE CABLE ----------------------------------------------------------------------

local CABLE_HOMES = { Vector3.new(19.9, 24.4, 1), Vector3.new(-19.9, 24.4, -1) }

local function setLive(cable: Cable, isLive: boolean)
	cable.isLive = isLive
	cable.model:SetAttribute("Live", if isLive then true else nil)
	cable.sparks.Enabled = isLive
	cable.light.Enabled = isLive
	cable.align.MaxVelocity = if isLive then 42 else 16
	if not isLive and not cable.carrier then
		-- It drops where it is, clear of the platform's edge.
		local here = cable.head.Position
		cable.align.Position = Vector3.new(here.X, if flat(here - Vector3.new(0, 0, -4)).Magnitude < 12.5 then 1.3 else 0.6, here.Z)
		cable.level.CFrame = CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
	end
end

local function buildCable(index: number): Cable
	local home = CABLE_HOMES[index]
	local model = Instance.new("Model")
	model.Name = "LiveCable"
	-- The tray it tore out of.
	if not Props.place("CableTray", model, CFrame.new(home) * CFrame.Angles(0, 0, math.rad(9))) then
		Kit.metal(Kit.box(model, "Tray", home.X, home.Y, home.Z, 2.2, 0.3, 6, STEEL))
	end
	local mount = Kit.box(model, "Mount", home.X, home.Y - 0.4, home.Z, 0.7, 0.7, 0.7, BLACK)

	-- The plug. Its prongs point along +X and the cable leaves at the other end.
	local at = CFrame.new(home - Vector3.new(0, 6, 0)) * CFrame.Angles(0, 0, math.rad(-90))
	local function round(name: string, x: number, length: number, wide: number, color: Color3): Part
		local p = Kit.part(model, name, Vector3.new(length, wide, wide), at * CFrame.new(x, 0, 0), color)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	local head = round("Head", 0, 1.9, 0.95, BLACK)
	head.Name = "Head"
	if Props.fit("PowerPlug", head, CFrame.identity) then
		head.Transparency = 1
	else
		Kit.metal(round("Collar", 0.8, 0.5, 1.25, STEEL))
		round("Band", -0.4, 0.35, 1.05, Kit.CABLE)
		for prong = 0, 2 do
			local turn = CFrame.Angles(prong * math.pi * 2 / 3, 0, 0)
			Kit.metal(Kit.part(model, "Prong", Vector3.new(0.9, 0.16, 0.16), at * turn * CFrame.new(1.4, 0.32, 0), COPPER))
		end
	end
	for _, item in model:GetChildren() do
		if item:IsA("BasePart") and item ~= mount and item ~= head and item.Name ~= "DecorTray" then
			Props.tie(item, head)
		end
	end
	local light = Instance.new("PointLight")
	light.Color = SPARK
	light.Range = 16
	light.Brightness = 3
	light.Shadows = false
	light.Parent = head
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Rate = 60
	sparks.Lifetime = NumberRange.new(0.2, 0.6)
	sparks.Speed = NumberRange.new(10, 24)
	sparks.SpreadAngle = Vector2.new(50, 50)
	sparks.EmissionDirection = Enum.NormalId.Right
	sparks.Acceleration = Vector3.new(0, -50, 0)
	sparks.Size = NumberSequence.new(0.4, 0)
	sparks.LightEmission = 1
	sparks.Color = ColorSequence.new(SPARK, AMBER)
	sparks.Parent = head

	local top = Instance.new("Attachment")
	top.CFrame = CFrame.Angles(0, 0, math.rad(-90)) -- its X points down
	top.Parent = mount
	local tail = Instance.new("Attachment")
	tail.CFrame = CFrame.new(-0.95, 0, 0)
	tail.Parent = head
	local line = Instance.new("Beam")
	line.Name = "Line"
	line.Attachment0 = top
	line.Attachment1 = tail
	line.CurveSize0 = 9
	line.CurveSize1 = 6
	line.Segments = 26
	line.Width0 = 0.5
	line.Width1 = 0.5
	line.FaceCamera = true
	line.LightInfluence = 1
	line.Transparency = NumberSequence.new(0)
	line.Color = ColorSequence.new(BLACK)
	line.Parent = model

	local middle = Instance.new("Attachment")
	middle.Parent = head
	local align = Instance.new("AlignPosition")
	align.Mode = Enum.PositionAlignmentMode.OneAttachment
	align.Attachment0 = middle
	align.ApplyAtCenterOfMass = true
	align.MaxForce = 1e6
	align.MaxVelocity = 42
	align.Responsiveness = 14
	align.Position = head.Position
	align.Parent = head
	local level = Instance.new("AlignOrientation")
	level.Mode = Enum.OrientationAlignmentMode.OneAttachment
	level.Attachment0 = middle
	level.MaxTorque = 1e6
	level.Responsiveness = 16
	level.CFrame = at
	level.Parent = head
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take it"
	prompt.ObjectText = "CABLE"
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = head

	local switch, socket = switches[index], sockets[index]
	model:SetAttribute("Switch", switch.at)
	model:SetAttribute("Socket", socket.at)
	model.Parent = hooks.folder
	head.Anchored = false
	head:SetNetworkOwner(nil)
	open(switch)
	socket.setPlug(false)
	socket.light.Brightness = 2.5
	local cable: Cable = {
		model = model, head = head, align = align, level = level, prompt = prompt, sparks = sparks, light = light,
		switch = switch, socket = socket, home = home,
		isLive = false, isDone = false, offUntil = 0, beat = 0, carrier = nil, grip = nil,
	}
	setLive(cable, true)
	return cable
end

local function dropCable(cable: Cable)
	local player = cable.carrier
	cable.carrier = nil
	cable.model:SetAttribute("Carrier", nil)
	if cable.grip then
		cable.grip:Destroy()
		cable.grip = nil
	end
	if player and not player:GetAttribute("HeldSince") then
		player:SetAttribute("Burden", nil)
	end
	cable.head.Massless = false
	cable.align.Position = cable.head.Position
	cable.align.Enabled = true
	cable.level.Enabled = true
	if cable.head:IsDescendantOf(Workspace) and not cable.head.Anchored then
		cable.head:SetNetworkOwner(nil)
	end
end

local function takeCable(cable: Cable, player: Player)
	local character = player.Character
	local torso = character and character:FindFirstChild("UpperTorso")
	if cable.isLive or cable.isDone or cable.carrier or player:GetAttribute("Burden") or player:GetAttribute("Grip")
		or not hooks.rootOf(player) or not torso or not torso:IsA("BasePart")
	then
		return
	end
	-- It takes both hands.
	Hands.load(player, "CABLE", function()
		if cable.carrier == player then
			dropCable(cable)
		end
	end)
	cable.carrier = player
	cable.align.Enabled = false
	cable.level.Enabled = false
	cable.head.Massless = true
	-- Prongs forward, held against the chest.
	local hold = CFrame.new(0, -0.2, -1.4) * CFrame.Angles(0, math.rad(90), 0)
	cable.head.CFrame = torso.CFrame * hold
	local joint = Instance.new("Weld")
	joint.Part0 = torso
	joint.Part1 = cable.head
	joint.C0 = hold
	joint.Parent = cable.head
	cable.grip = joint
	player:SetAttribute("Burden", CABLE_WEIGHT)
	cable.model:SetAttribute("Carrier", player.UserId)
end

local function plugIn(cable: Cable)
	if cable.carrier then
		Moves.play(cable.carrier, "PlugIn", cable.socket.at)
	end
	dropCable(cable)
	cable.isDone = true
	cable.prompt.Enabled = false
	setLive(cable, false)
	cable.align.Enabled = false
	cable.level.Enabled = false
	cable.head.Anchored = true
	-- Prongs into the wall.
	cable.head.CFrame = CFrame.new(cable.socket.at) * cable.socket.base.Rotation * CFrame.new(0, 0, -1) * CFrame.Angles(0, math.rad(-90), 0)
	cable.model:SetAttribute("Done", true)
	close(cable.switch)
	cable.socket.light.Brightness = 0
end

-- Whips to somewhere new, as often as not at somebody.
local function whip(cable: Cable, crowd: { [Player]: BasePart })
	local here = cable.head.Position
	local goal = cable.home + Vector3.new(random:NextNumber(-13, 13), 0, random:NextNumber(-15, 15))
	if random:NextNumber() < 0.45 then
		local nearest = 20
		for _, root in crowd do
			local distance = flat(root.Position - here).Magnitude
			if distance < nearest and flat(root.Position - cable.home).Magnitude < 22 then
				nearest = distance
				goal = root.Position + Vector3.new(random:NextNumber(-4, 4), 0, random:NextNumber(-4, 4))
			end
		end
	end
	cable.align.Position = Vector3.new(math.clamp(goal.X, -36, 36), random:NextNumber(1.5, 7), math.clamp(goal.Z, -28, 28))
	-- Nose down, thrown over to one side.
	cable.level.CFrame = CFrame.Angles(random:NextNumber(-0.9, 0.9), random:NextNumber(0, math.pi * 2), math.rad(-90) + random:NextNumber(-0.9, 0.9))
	cable.beat = random:NextNumber(0.35, 0.8)
end

local function startCable(item: Item, crew: number)
	local cables: { Cable } = {}
	local first = random:NextInteger(1, 2)
	for index = 1, if crew >= BIG_CREW then 2 else 1 do
		local cable = buildCable(if index == 1 then first else 3 - first)
		cable.prompt.Triggered:Connect(function(player: Player)
			takeCable(cable, player)
		end)
		table.insert(cables, cable)
	end
	item.at = cables[1].switch.at
	item.endsAt = now() + (if isAlone() then CABLE_SECONDS_ALONE else CABLE_SECONDS)
	local safeUntil: { [Player]: number } = {}
	local isMissed = false

	item.step = function(dt)
		local clock = os.clock()
		local alone = isAlone()
		local crowd = inHall()
		local done, share = 0, 0
		local nextAt: Vector3? = nil
		for _, cable in cables do
			if cable.isDone then
				done += 1
				share += 1
				continue
			end
			local holders = hands(cable.switch)
			if #holders > 0 then
				cable.offUntil = clock + (if alone then LINGER_ALONE else LINGER)
				for _, player in holders do
					credit(player, "Switch", dt)
				end
			end
			local isLive = clock >= cable.offUntil
			local player = cable.carrier
			if player then
				local root = hooks.rootOf(player)
				if not root or isLive or player:GetAttribute("HeldSince") or player:GetAttribute("Tool") then
					dropCable(cable)
					if root and isLive then
						safeUntil[player] = clock + 1.6
						zap(player, cable.head.Position, 58)
						hooks.damage(CABLE_HIT, "Cable")
					end
				elseif flat(root.Position - cable.socket.at).Magnitude < 6.5 then
					credit(player, "Plug", 1)
					plugIn(cable)
					done += 1
					share += 1
					continue
				end
			end
			if isLive ~= cable.isLive then
				setLive(cable, isLive)
				cable.switch.turn(if isLive then 0 else 1)
				cable.beat = 0
			end
			cable.prompt.Enabled = not isLive and cable.carrier == nil
			if isLive then
				cable.beat -= dt
				if cable.beat <= 0 then
					whip(cable, crowd)
				end
				for near, root in crowd do
					if (safeUntil[near] or 0) < clock and (root.Position - cable.head.Position).Magnitude < CABLE_REACH then
						safeUntil[near] = clock + 1.6
						zap(near, cable.head.Position, 48)
						hooks.damage(CABLE_HIT, "Cable")
					end
				end
			end
			share += if cable.carrier then 0.7 elseif not isLive then 0.35 else 0
			nextAt = nextAt or (if isLive then cable.switch.at else cable.head.Position)
		end
		item.at = nextAt or item.at
		item.level = share / #cables
		if done == #cables then
			return true
		end
		isMissed = now() >= item.endsAt
		return isMissed
	end
	item.finish = function()
		local isOn = hooks.isOn()
		for _, cable in cables do
			if not cable.isDone then
				dropCable(cable)
				close(cable.switch)
			end
			cable.socket.light.Brightness = 0
			if isOn and isMissed and not cable.isDone then
				for player, root in inHall() do
					if (root.Position - cable.head.Position).Magnitude < 26 then
						zap(player, cable.head.Position, 60)
					end
				end
			end
			local model, socket = cable.model, cable.socket
			local function clear()
				model:Destroy()
				socket.setPlug(true)
			end
			if isOn and cable.isDone then
				task.delay(2.5, clear)
			else
				clear()
			end
		end
		if isMissed and isOn then
			hooks.damage(CABLE_DAMAGE, "Cable")
			-- It takes the lights with it.
			local dark = (hooks.round:GetAttribute("Blackout") or 0) :: number
			hooks.round:SetAttribute("Blackout", math.max(dark, now() + CABLE_DARK))
		end
	end
end

-- THE GALE -----------------------------------------------------------------------

local function buildFan(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "IntakeFan"
	local lie = CFrame.Angles(0, math.rad(90), 0)
	local back = Kit.part(model, "Duct", Vector3.new(0.2, 7.2, 7.2), FAN * CFrame.new(0, 0, 0.05) * lie, BLACK)
	back.Shape = Enum.PartType.Cylinder
	-- The model has no back plate, so the dark one stays. These go: still, turning.
	local still: { BasePart }, turning: { BasePart } = {}, {}
	for index = 0, 9 do
		local at = FAN * CFrame.Angles(0, 0, index * math.pi / 5) * CFrame.new(0, 3.6, -0.6)
		table.insert(still, Kit.metal(Kit.part(model, "Housing", Vector3.new(2.5, 0.45, 1.4), at, STEEL)))
	end
	local rotor = Instance.new("Model")
	rotor.Name = "Rotor"
	local middle = FAN * CFrame.new(0, 0, -0.6)
	local axle = Kit.part(rotor, "Axle", Vector3.one * 0.4, middle, STEEL)
	axle.Transparency = 1
	rotor.PrimaryPart = axle
	local hub = Kit.metal(Kit.part(rotor, "Boss", Vector3.new(0.8, 1.3, 1.3), middle * lie, BLACK))
	hub.Shape = Enum.PartType.Cylinder
	table.insert(turning, hub)
	for index = 0, 4 do
		local at = middle * CFrame.Angles(0, 0, index * math.pi * 2 / 5) * CFrame.new(0, 1.9, 0) * CFrame.Angles(0, math.rad(28), 0)
		table.insert(turning, Kit.metal(Kit.part(rotor, "Blade", Vector3.new(1.3, 2.7, 0.12), at, Kit.METAL)))
	end
	rotor.Parent = model
	for _, y in { -2, 0, 2 } do
		local wide = 2 * math.sqrt(3.5 ^ 2 - y ^ 2)
		table.insert(still, Kit.metal(Kit.part(model, "Guard", Vector3.new(wide, 0.14, 0.14), FAN * CFrame.new(0, y, -1.25), BLACK)))
	end
	local lamp: BasePart = Kit.neon(Kit.part(model, "Beacon", Vector3.new(1.4, 0.4, 0.4), FAN * CFrame.new(0, -4.3, -0.4), Kit.RED_GLOW))
	table.insert(still, lamp)
	local whole = Props.stand("GaleFan", model, FAN, still, Kit.RED_GLOW)
	if whole then
		Props.hide(turning)
		for _, name in { "RotorMetal", "RotorDark" } do
			local mesh = Props.layer(whole, name)
			if mesh then
				mesh.Parent = rotor
			end
		end
		lamp = Props.layer(whole, "Glow") or lamp
	end
	beacon = Instance.new("PointLight")
	beacon.Color = RED
	beacon.Range = 26
	beacon.Brightness = 3
	beacon.Shadows = false
	beacon.Enabled = false
	beacon.Parent = lamp

	local mouth = Kit.part(model, "Mouth", Vector3.new(6, 6, 0.2), FAN * CFrame.new(0, 0, -1.4), BLACK)
	mouth.Name = "Mouth"
	mouth.Transparency = 1
	dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.EmissionDirection = Enum.NormalId.Front
	dust.Rate = 55
	dust.Lifetime = NumberRange.new(1, 1.7)
	dust.Speed = NumberRange.new(36, 56)
	dust.SpreadAngle = Vector2.new(24, 24)
	dust.Acceleration = Vector3.new(0, -7, 0)
	dust.Size = NumberSequence.new(1, 6)
	dust.Transparency = NumberSequence.new(0.8, 1)
	dust.Color = ColorSequence.new(Color3.fromRGB(176, 168, 150))
	dust.Enabled = false
	dust.Parent = mouth

	-- The brake, straight under it at hand height.
	local wheelAt = FAN * CFrame.new(0, 3.7 - FAN.Position.Y, -0.1)
	local pivot = wheelAt * CFrame.new(0, 0, -1.5)
	local prop = Props.place("ValveWheel", model, wheelAt)
	local rim = prop and prop:FindFirstChild("Wheel")
	if rim and rim:IsA("BasePart") then
		rim.Color = Color3.fromRGB(206, 150, 40) -- the flood's wheels are red
	end
	local grip = Kit.metal(Kit.part(model, "BrakeHub", Vector3.one * 0.5, pivot, STEEL))
	grip.Transparency = if prop then 1 else 0
	local plate = Kit.metal(Kit.part(model, "BrakePlate", Vector3.new(3.2, 1, 0.12), wheelAt * CFrame.new(0, 2.3, -0.1), BLACK))
	Kit.lettering(Kit.face(plate, Enum.NormalId.Front, 30, 0.4), "FAN BRAKE", 0.08, 0.84, AMBER)
	brake = fixture(grip, wheelAt, "Wind it shut", "FAN BRAKE", mover(prop, { "Wheel" }, pivot, function(share)
		return CFrame.Angles(0, 0, -share * math.pi * 5)
	end))
	fan = model
	model.Parent = parent
end

local function throwCrate(crowd: { [Player]: BasePart }): Crate
	local isLarge = random:NextNumber() < 0.3
	local name = if isLarge then "SupplyCrateLarge" else "SupplyCrateSmall"
	local size = CRATES[name]
	local mouth = FAN * CFrame.new(random:NextNumber(-1, 1), random:NextNumber(-1, 0.5), -3.4)
	local body = Kit.metal(Kit.part(hooks.folder, "Crate", size, mouth, Color3.fromRGB(84, 92, 70)))
	body.Name = "Crate"
	-- Light, and slick enough to slide across the hall.
	body.CustomPhysicalProperties = PhysicalProperties.new(0.25, 0.06, 0.25, 100, 1)
	if Props.fit(name, body, CFrame.new(0, -size.Y / 2, 0)) then
		body.Transparency = 1
	end
	-- At somebody, or anywhere. Whoever has got to the brake is under it.
	local marks: { Vector3 } = {}
	for _, root in crowd do
		if flat(root.Position - mouth.Position).Magnitude > 11 then
			table.insert(marks, root.Position)
		end
	end
	local mark = if #marks > 0 and random:NextNumber() < 0.75
		then marks[random:NextInteger(1, #marks)]
		else Vector3.new(random:NextNumber(-22, 30), 1, random:NextNumber(-24, 28))
	local way = mark + Vector3.new(random:NextNumber(-3, 3), 0, random:NextNumber(-3, 3)) - mouth.Position
	local seconds = math.clamp(way.Magnitude / 38, 0.6, 1.9)
	body.CanCollide = true
	body.Anchored = false
	body:SetNetworkOwner(nil)
	body.AssemblyLinearVelocity = way / seconds + Vector3.new(0, Workspace.Gravity * seconds / 2, 0)
	body.AssemblyAngularVelocity = Vector3.new(random:NextNumber(-4, 4), random:NextNumber(-4, 4), random:NextNumber(-4, 4))
	return { body = body, age = 0 }
end

local function dropCrate(crate: Crate)
	-- Out through the floor, sooner than anyone can look.
	crate.body.CanCollide = false
	task.delay(0.8, function()
		crate.body:Destroy()
	end)
end

local function startGale(item: Item, crew: number)
	local crates: { Crate } = {}
	local most = math.clamp(3 + crew, 4, 8)
	local gap = math.max(1.1, 3 - crew * 0.25)
	local untilNext = 2.2
	local turned = 0
	local lastHit: { [Player]: number } = {}
	local isMissed = false
	open(brake)
	dust.Enabled = true
	beacon.Enabled = true
	fan:SetAttribute("Since", now())
	item.at = brake.at
	item.endsAt = now() + GALE_SECONDS

	item.step = function(dt)
		local clock = os.clock()
		local crowd = inHall()
		local holders = hands(brake)
		if #holders > 0 then
			-- A big crew has more hands to put on it.
			turned = math.min(1, turned + dt * math.min(#holders, 4) / (4.5 + crew * 0.8))
			for _, player in holders do
				credit(player, "Gale", dt)
			end
		else
			turned = math.max(0, turned - dt / 25)
		end
		brake.turn(turned)
		item.level = turned
		fan:SetAttribute("Braked", math.round(turned * 50) / 50)

		untilNext -= dt
		if untilNext <= 0 then
			untilNext = gap * random:NextNumber(0.7, 1.3)
			if #crates >= most then
				dropCrate(table.remove(crates, 1) :: Crate)
			end
			table.insert(crates, throwCrate(crowd))
		end
		for index = #crates, 1, -1 do
			local crate = crates[index]
			crate.age += dt
			if crate.age > CRATE_SECONDS or not crate.body.Parent then
				table.remove(crates, index)
				dropCrate(crate)
			elseif crate.body.AssemblyLinearVelocity.Magnitude > 14 then
				for player, root in crowd do
					if (lastHit[player] or 0) < clock - 1.5 and (root.Position - crate.body.Position).Magnitude < CRATE_REACH then
						lastHit[player] = clock
						hooks.push(player, crate.body.Position, 48)
						hooks.damage(CRATE_HIT, "Gale")
					end
				end
			end
		end
		if turned >= 1 then
			return true
		end
		isMissed = now() >= item.endsAt
		return isMissed
	end
	item.finish = function()
		close(brake)
		dust.Enabled = false
		beacon.Enabled = false
		fan:SetAttribute("Since", nil)
		fan:SetAttribute("Braked", nil)
		local isOn = hooks.isOn()
		for _, crate in crates do
			if isOn then
				task.delay(random:NextNumber(1.5, 3), dropCrate, crate)
			else
				crate.body:Destroy()
			end
		end
		table.clear(crates)
		if isMissed and isOn then
			-- One last blast down the hall.
			for player in inHall() do
				hooks.push(player, FAN.Position, 62)
			end
			hooks.damage(GALE_DAMAGE, "Gale")
		end
	end
end

-- Starts one, and gives back false if it is not one of these.
function MoreHazards.begin(kind: string, item: Item, crew: number): boolean
	if kind == "Eye" then
		startEye(item, crew)
	elseif kind == "Cable" then
		startCable(item, crew)
	elseif kind == "Gale" then
		startGale(item, crew)
	else
		return false
	end
	return true
end

function MoreHazards.build(room: Model, new: Hooks)
	hooks = new
	local function wall(at: Vector3, toward: Vector3): CFrame
		return CFrame.lookAt(at, at + toward)
	end
	-- Each switch is a good run from its socket, and they stand on all sides.
	switches = {
		buildSwitch(room, wall(Vector3.new(17.2, 0, 33.2), -Vector3.zAxis)),
		buildSwitch(room, wall(Vector3.new(-41.2, 0, -23.75), Vector3.xAxis)),
	}
	sockets = {
		buildSocket(room, wall(Vector3.new(41.2, 0, -24), -Vector3.xAxis)),
		buildSocket(room, wall(Vector3.new(-17.2, 0, 33.2), -Vector3.zAxis)),
	}
	buildFan(room)
end

return MoreHazards
