--!strict
-- The machine EON runs from on a hunting day (docs/HUNT_DAY.md), at one of the
-- three places of SortieSites.luau: three racks with a plug in each, the core in
-- its cradle, a red eye over it all, a few walls to hide behind, and the drones
-- that guard it. Sortie.luau opens it with the way there and says who is out,
-- what may be pulled and when more guards come. Every number is in
-- shared/NestRules.luau.
--
-- The guards hang in front of the machine and swing about. They sleep, and
-- cannot be shot at, until somebody is over the trench. A hit can spoil the aim of
-- one, and its eye counts double (Sidearm.luau, NestRules.flinch).
--
-- The plugs are not in it. PlugBoxes.luau hides them in boxes about the place, at other
-- spots on every trip, and says when one has come out. The racks only show which of the
-- three EON still has.
--
-- Shared: the model has the tag Nest and the attributes Guards (in the air),
-- Allowed and Pulled (JSON, the plugs that are out). A guard has Aim ("Follow",
-- "Lock" or "Fire") and Target (a UserId) while it has a line on somebody.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local NestRules = require(ReplicatedStorage.Shared.NestRules)
local StormRules = require(ReplicatedStorage.Shared.StormRules)
local PlugHide = require(ReplicatedStorage.Shared.PlugHide)
local PlugNames = require(ReplicatedStorage.Shared.PlugNames)
local Credits = require(script.Parent.Credits)
local Hazards = require(script.Parent.Hazards)
local PlugBoxes = require(script.Parent.PlugBoxes)
local Props = require(script.Parent.Props)
local Ride = require(script.Parent.Ride)
local Sidearm = require(script.Parent.Sidearm)
local Storm = require(script.Parent.Storm)
local Upgrades = require(script.Parent.Upgrades)

export type Person = { player: Player, root: BasePart, humanoid: Humanoid }
export type Hooks = {
	onPull: (plug: string, player: Player) -> (), -- it is out of its box, in their hands
	onShot: (player: Player) -> (), -- a guard got them, or the machine did
	onKnock: ((player: Player, way: Vector3) -> ())?, -- and they fly that way
	onCall: ((count: number) -> boolean)?, -- the machine wants guards. True: that has been seen to
	car: (() -> BasePart?)?, -- there may be a rope tied to it
}
type Plug = { name: string, socket: Part, core: Part, cable: { BasePart }, light: PointLight, glow: { BasePart }, isOut: boolean }
type Half = { mesh: BasePart, open: CFrame } -- a piece of what is over the core, and where it goes
type Guard = {
	drone: Hazards.Drone,
	slot: number,
	aim: NestRules.Aim,
	target: Player?,
	spot: Vector3, -- the end of its line
	line: Beam,
	far: Attachment,
	level: AlignOrientation?,
	offAt: number, -- when the flash of its shot is over
}
export type Nest = {
	model: Model,
	swarm: Instance,
	frame: CFrame,
	plugs: { [string]: Plug },
	pulled: { string },
	guards: { Guard },
	coming: { number }, -- when each that is on its way sets out, os.clock
	turn: number,
	clock: number,
	near: Vector3?, -- the nearest of the crew, in the machine's own space
	side: Vector3, -- which way from them the guards hang
	isAwake: boolean,
	aimAt: number, -- nobody takes aim before this
	holder: Part,
	shell: { Part },
	halves: { Half },
	eye: Part,
	eyeGlass: BasePart?, -- the same, of the model
	eyeLight: PointLight,
	hooks: Hooks,
	crew: number,
	people: number, -- those out there, on foot
	boxes: PlugBoxes.Boxes,
	mayGoOn: boolean, -- one more plug may come out
	isSet: boolean, -- it stays where it is
	isQuiet: boolean, -- and a box may be opened with guards about
	fury: number, -- how much harder than usual they are to get, below 0 easier
}

local DARK = Color3.fromRGB(30, 32, 36)
local STEEL = Color3.fromRGB(86, 92, 100)
local CONCRETE = Color3.fromRGB(112, 114, 116)
local DEAD = Color3.fromRGB(20, 21, 24)
local RED = Color3.fromRGB(255, 40, 25)
local BRIGHT = Color3.fromRGB(255, 150, 120)
local FONT = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)

-- What has come up in this game, so that nothing comes twice before all of it has.
local bag = PlugHide.newBag()
local CABLE = 4 -- how long a piece of it is (assets/eon)
local FUSE = Vector3.new(7.3, 5, -1.7) -- on the side of the first rack

local Nest = {}

local wall = RaycastParams.new()
wall.FilterType = Enum.RaycastFilterType.Exclude
wall.RespectCanCollide = true

-- BUILDING IT -----------------------------------------------------------------------

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function solid(p: Part): Part
	p.CanCollide = true
	p.CanQuery = true
	return p
end

local function glowing(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
end

-- What is lit of a model, on the list.
local function keep(list: { BasePart }, model: Model?, name: string)
	local mesh = Props.layer(model, name)
	if mesh then
		table.insert(list, mesh)
	end
end

-- A thick cable between two points. Gives what is lit of it.
local function cable(into: { BasePart }, parent: Instance, from: Vector3, to: Vector3, color: Color3)
	local run = Props.run("EonCable", parent, from, to, CABLE, color)
	if run then
		for _, piece in run do
			keep(into, piece, "Glow")
		end
		return
	end
	local way = to - from
	local at = CFrame.lookAt((from + to) / 2, to, if math.abs(way.Unit.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis)
	local p = part(parent, "Cable", Vector3.new(way.Magnitude, 0.5, 0.5), at * CFrame.Angles(0, math.rad(90), 0), color, Enum.Material.Neon)
	p.Shape = Enum.PartType.Cylinder
	table.insert(into, p)
end

local function sign(parent: Instance, text: string, at: CFrame, color: Color3)
	local plate = part(parent, "Name", Vector3.new(3.4, 1.1, 0.15), at, DEAD)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = plate
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = FONT
	label.TextSize = 36
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
end

local function buildPlug(model: Model, frame: CFrame, index: number, name: string, stand: Vector3): Plug
	local x, high = NestRules.PLUG_X[name], NestRules.PLUG_HIGH
	local face = NestRules.FACE
	local color = PlugNames.BY[name].color
	local rack = frame * CFrame.new(x, 0, 0)
	local size = NestRules.RACK
	local block = solid(part(model, "Rack", size, rack * CFrame.new(0, size.Y / 2, 0), DARK, Enum.Material.Metal))
	local stack = Props.place("EonStack", model, rack, color)
	local prop = stack or Props.place("ServerRack", model, rack, color)
	local glow: { BasePart } = {}
	if prop then
		block.Transparency = 1
		for _, name in { "Glow", "Port", "Ember" } do
			keep(glow, prop, name)
		end
	else
		table.insert(glow, part(model, "RackGlow", Vector3.new(0.4, 9, 0.1), rack * CFrame.new(1.5, 6.4, face - 0.05), color, Enum.Material.Neon))
	end
	-- Lying down, its round end to whoever comes. Nothing is in it: the plug itself is
	-- somewhere else.
	local out = CFrame.Angles(0, math.rad(90), 0)
	local socket = part(model, "Socket", Vector3.new(0.5, 2.3, 2.3), rack * CFrame.new(0, high, face - 0.2) * out, STEEL, Enum.Material.Metal)
	socket.Shape = Enum.PartType.Cylinder
	local core = part(model, "SocketGlow", Vector3.new(0.56, 1.5, 1.5), rack * CFrame.new(0, high, face - 0.2) * out, color, Enum.Material.Neon)
	core.Shape = Enum.PartType.Cylinder
	if stack then
		-- It has a socket of its own. These two only carry the light and the sparks.
		socket.Transparency, core.Transparency = 1, 1
		local port = Props.layer(stack, "Port")
		if port then
			port.Color = color
		end
		-- Over the head of whoever goes round it: there is nothing to bump into.
		Props.place("EonCooler", model, rack * CFrame.new(0, 8.6, size.Z / 2))
	end
	sign(model, PlugNames.BY[name].sign, rack * CFrame.new(0, high + 2.3, face - 0.25), color)

	-- Down to the floor, and along it to the core.
	local floor = 0.3
	local ahead = face - 2.1 - index * 0.7
	local from = rack * Vector3.new(0, high - 0.6, face - 1)
	local foot = rack * Vector3.new(0, floor, ahead)
	local last = frame * Vector3.new(stand.X + 1.2, floor, ahead)
	local cradle = frame * (stand + Vector3.new(1.2, floor, 0))
	local lit: { BasePart } = {}
	cable(lit, model, from, foot, color)
	cable(lit, model, foot, last, color)
	cable(lit, model, last, cradle, color)
	return {
		name = name,
		socket = socket,
		core = core,
		cable = lit,
		light = glowing(core, color, 12, 1.6),
		glow = glow,
		isOut = false,
	}
end

local function darken(plug: Plug)
	plug.isOut = true
	plug.light.Enabled = false
	plug.core.Color = DEAD
	plug.core.Material = Enum.Material.SmoothPlastic
	plug.socket.Color = DEAD
	for _, p in plug.cable do
		p.Color = DEAD
		p.Material = Enum.Material.SmoothPlastic
	end
	for _, p in plug.glow do
		p.Color = DEAD
		p.Material = Enum.Material.SmoothPlastic
	end
end

local function share(nest: Nest)
	nest.model:SetAttribute("Guards", #nest.guards)
	nest.model:SetAttribute("Pulled", HttpService:JSONEncode(nest.pulled))
end

-- What is over the core: two halves, back to back. They lean outwards when it opens.
local LEAN = CFrame.new(1.7, 0.3, 0) * CFrame.Angles(0, 0, math.rad(-18)) * CFrame.new(-1.45, -0.3, 0)
local function buildShell(model: Model, core: CFrame, blocks: { BasePart }): { Half }
	local halves: { Half } = {}
	for _, degrees in { 0, 180 } do
		local at = core * CFrame.Angles(0, math.rad(degrees), 0)
		local prop = Props.place("EonShell", model, at, RED)
		for _, mesh in if prop then prop:GetChildren() else {} do
			if mesh:IsA("BasePart") then
				table.insert(halves, { mesh = mesh, open = at * LEAN * at:ToObjectSpace(mesh.CFrame) })
			end
		end
	end
	if #halves > 0 then
		Props.hide(blocks)
	end
	return halves
end

-- `plugs` are the ones still in. `stand` is where it is if it is not at its usual
-- place (Convoy.luau). `site` is for a place that is not like the ground before a
-- machine (PlugHide.Site).
function Nest.build(parent: Instance, swarm: Instance, name: string, plugs: { string }, hooks: Hooks, stand: NestRules.Place?, site: PlugHide.Site?): Nest
	local place = stand or (if Config.WideMap then MapPlan.PLACES else NestRules.PLACES)[name]
	local frame = NestRules.frame(place)
	local coreAt = NestRules.coreOf(place)
	local model = Instance.new("Model")
	model.Name = "Nest"
	model:SetAttribute("Allowed", 0)
	model:AddTag("Nest")

	local made: { [string]: Plug } = {}
	for index, plug in NestRules.PLUGS do
		made[plug] = buildPlug(model, frame, index, plug, coreAt)
		if not table.find(plugs, plug) then
			darken(made[plug])
		end
	end
	local eyeAt = frame * CFrame.new(0, NestRules.RACK.Y + 2, -0.4)
	local stalk = part(model, "Stalk", Vector3.new(0.6, 2, 0.6), eyeAt * CFrame.new(0, -1.4, 0.4), DARK, Enum.Material.Metal)
	local rim = part(model, "EyeRim", Vector3.new(3, 3, 1), eyeAt * CFrame.new(0, 0, 0.6), DARK, Enum.Material.Metal)
	local eye = part(model, "Eye", Vector3.new(2.3, 2.3, 2.3), eyeAt, RED, Enum.Material.Neon)
	eye.Shape = Enum.PartType.Ball
	local head = Props.stand("EonEye", model, eyeAt, { stalk, rim }, RED)
	if head then
		eye.Transparency = 1
	end

	-- The cradle: a shut box until the first plug is out.
	local size = NestRules.CRADLE
	local core = frame * CFrame.new(coreAt)
	local shell = {
		solid(part(model, "Cradle", size, core * CFrame.new(0, size.Y / 2, 0), DARK, Enum.Material.Metal)),
		part(model, "CradleSeam", Vector3.new(size.X + 0.1, 0.2, size.Z + 0.1), core * CFrame.new(0, size.Y * 0.7, 0), RED, Enum.Material.Neon),
	}
	local base = part(model, "CradleBase", Vector3.new(size.X + 0.8, 0.15, size.Z + 0.8), core * CFrame.new(0, 0.08, 0), STEEL, Enum.Material.DiamondPlate)
	Props.stand("EonCradle", model, core, { base }, RED)
	local halves = buildShell(model, core, shell)

	for _, cover in place.covers do
		local at = NestRules.coverFrame(cover)
		local block = solid(part(model, "Cover", Vector3.new(cover.wide, cover.tall, cover.deep), at, CONCRETE, Enum.Material.Concrete))
		block.CastShadow = true
		local foot = part(model, "CoverFoot", Vector3.new(cover.wide, 0.7, cover.deep + 0.8), at * CFrame.new(0, 0.35 - cover.tall / 2, 0), DARK, Enum.Material.Concrete)
		local ground = at * CFrame.new(0, -cover.tall / 2, 0)
		local wall = Props.place("CoverBlock", model, ground)
		if wall then
			Props.stretch(wall, ground, Vector3.new(cover.wide / 8, cover.tall / 5, cover.deep / 1.6))
			Props.hide({ block, foot })
		end
	end

	-- What the far ends of the lines are fixed to.
	local holder = part(model, "Lines", Vector3.one, frame, DARK)
	holder.Transparency = 1
	local nest: Nest = {
		model = model,
		swarm = swarm,
		frame = frame,
		plugs = made,
		pulled = {},
		guards = {},
		coming = {},
		turn = 0,
		clock = 0,
		near = nil,
		side = Vector3.new(0, 0, 1),
		isAwake = false,
		aimAt = 0,
		holder = holder,
		shell = shell,
		halves = halves,
		eye = eye,
		eyeGlass = Props.layer(head, "Glow"),
		eyeLight = glowing(eye, RED, 50, 3),
		hooks = hooks,
		crew = 1,
		people = 0,
		mayGoOn = false,
		isSet = false,
		isQuiet = false,
		fury = 0,
	} :: any
	nest.boxes = PlugBoxes.build({
		model = model,
		at = function()
			return nest.frame
		end,
		site = site or PlugHide.YARD,
		bag = bag,
		fuse = FUSE,
		hooks = {
			onOut = function(plug: string, player: Player)
				hooks.onPull(plug, player)
			end,
			onCall = function(count: number)
				if not (hooks.onCall and hooks.onCall(count)) then
					Nest.call(nest, count)
				end
			end,
			onHurt = function(player: Player, way: Vector3)
				hooks.onShot(player)
				if hooks.onKnock then
					hooks.onKnock(player, way)
				end
			end,
			isBlocked = function(from: Vector3, to: Vector3): boolean
				return Workspace:Raycast(from, to - from, wall) ~= nil
			end,
			car = hooks.car,
			ignore = function(): { Instance }
				local list: { Instance } = { nest.swarm }
				for _, player in Players:GetPlayers() do
					if player.Character then
						table.insert(list, player.Character)
					end
				end
				local car = if hooks.car then hooks.car() else nil
				if car and car.Parent then
					table.insert(list, car.Parent)
				end
				return list
			end,
		},
	})
	share(nest)
	model.Parent = parent
	return nest
end

-- What it looks like from here on ------------------------------------------------------

-- Whether one more plug may come out. The first time, the boxes go up. One is opened only
-- with no guards in the air, and what comes after goes on with whatever it calls in.
-- `isQuiet`: those in the air are no reason to wait, as where nobody has seen the crew
-- yet, and nothing in it asks for a shot. `isMoving`: no box can stand there yet.
function Nest.offer(nest: Nest, isOn: boolean, isQuiet: boolean?, isMoving: boolean?)
	if nest.mayGoOn and not isOn then
		PlugBoxes.stop(nest.boxes)
	end
	nest.mayGoOn = isOn
	nest.isSet = not isMoving
	nest.isQuiet = isQuiet == true
end

-- The plug whose box is being opened, and where that stands.
function Nest.fighting(nest: Nest): (string?, Vector3?, boolean)
	return PlugBoxes.current(nest.boxes), PlugBoxes.at(nest.boxes), PlugBoxes.isFree(nest.boxes)
end

-- A new game: every way to hide and to open is new again.
function Nest.newGame()
	table.clear(bag.ways)
	table.clear(bag.trails)
	bag.form = 0
	PlugBoxes.forget()
end

-- The first plug opens the cradle.
function Nest.open(nest: Nest)
	for _, p in nest.shell do
		p.Transparency = 1
		p.CanCollide = false
		p.CanQuery = false
	end
	for _, half in nest.halves do
		TweenService:Create(half.mesh, TweenInfo.new(1.1, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = half.open }):Play()
	end
	table.clear(nest.halves)
end

-- This one is out: dark, with sparks.
function Nest.pull(nest: Nest, name: string)
	local plug = nest.plugs[name]
	if not plug or plug.isOut then
		return
	end
	darken(plug)
	table.insert(nest.pulled, name)
	PlugBoxes.took(nest.boxes, name)
	local spark = Instance.new("ParticleEmitter")
	spark.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spark.Rate = 140
	spark.Lifetime = NumberRange.new(0.25, 0.7)
	spark.Speed = NumberRange.new(9, 22)
	spark.SpreadAngle = Vector2.new(70, 70)
	spark.EmissionDirection = Enum.NormalId.Right
	spark.Acceleration = Vector3.new(0, -50, 0)
	spark.Size = NumberSequence.new(0.4, 0)
	spark.LightEmission = 1
	spark.Color = ColorSequence.new(Color3.fromRGB(255, 240, 210), PlugNames.BY[name].color)
	spark.Parent = plug.socket
	local flash = glowing(plug.socket, PlugNames.BY[name].color, 26, 7)
	task.delay(0.35, function()
		spark.Enabled = false
		flash:Destroy()
		task.wait(1)
		spark:Destroy()
	end)
	Nest.open(nest)
	share(nest)
end

-- The core has left: nothing looks out of it any more.
function Nest.blind(nest: Nest)
	nest.eye.Color = DEAD
	nest.eye.Material = Enum.Material.SmoothPlastic
	if nest.eyeGlass then
		nest.eyeGlass.Color = DEAD
		nest.eyeGlass.Material = Enum.Material.SmoothPlastic
	end
	nest.eyeLight.Enabled = false
end

function Nest.allow(nest: Nest, count: number)
	nest.model:SetAttribute("Allowed", count)
end

-- THE GUARDS -----------------------------------------------------------------------------

local FAINT, FULL = NumberSequence.new(0.35), NumberSequence.new(0)

local function setLine(guard: Guard, how: string?)
	local line = guard.line
	line.Enabled = how ~= nil
	-- The client reads Target when Aim changes.
	guard.drone.model:SetAttribute("Target", if how and guard.target then guard.target.UserId else nil)
	guard.drone.model:SetAttribute("Aim", how)
	if how == "Follow" then
		line.Color = ColorSequence.new(RED)
		line.Transparency = FAINT
		line.Width0, line.Width1 = 0.1, 0.16
	elseif how == "Lock" then
		line.Color = ColorSequence.new(BRIGHT)
		line.Transparency = FULL
		line.Width0, line.Width1 = 0.34, 0.34
	elseif how == "Fire" then
		line.Color = ColorSequence.new(Color3.fromRGB(255, 235, 225))
		-- Thin where it ends: that is right before the eyes of whoever it is for.
		line.Width0, line.Width1 = 0.55, 0.2
	end
end

local function remove(nest: Nest, guard: Guard): boolean
	local at = table.find(nest.guards, guard)
	if not at then
		return false
	end
	table.remove(nest.guards, at)
	guard.line:Destroy()
	guard.far:Destroy()
	guard.drone.model:SetAttribute("Aim", nil)
	share(nest)
	return true
end

-- It falls the way the shot went.
local function fell(nest: Nest, guard: Guard, blow: Gunplay.Blow?)
	if remove(nest, guard) then
		local body = guard.drone.body
		guard.drone.model:SetAttribute("Hits", 2)
		Hazards.dropDrone(guard.drone) -- also takes it off the list to shoot at
		if blow then
			local way = (body.Position - blow.from) * Vector3.new(1, 0, 1)
			if way.Magnitude > 0.1 then
				body.AssemblyLinearVelocity += way.Unit * (10 + 5 * math.min(blow.much, 4)) + Vector3.new(0, 9, 0)
			end
		end
	end
end

local function hit(nest: Nest, guard: Guard, player: Player, blow: Gunplay.Blow)
	if not table.find(nest.guards, guard) then
		return
	end
	Credits.add(player, "Swat", 1)
	local drone = guard.drone
	local needed = NestRules.hits(nest.crew)
	drone.hits += if Upgrades.has("Shock") then needed else blow.much
	if drone.hits >= needed - 0.01 then
		fell(nest, guard, blow)
		return
	end
	drone.model:SetAttribute("Hits", math.min(drone.hits / needed, 0.99))
	drone.model:SetAttribute("Health", 1 - drone.hits / needed)
	if NestRules.flinch(guard.aim, blow.much, blow.isWeak) then
		guard.target = nil
		setLine(guard, nil)
		nest.aimAt = math.max(nest.aimAt, os.clock() + NestRules.BREATH)
	elseif guard.aim.mood == "Follow" then
		-- Its line swings wide, and has to find them again.
		local across = (guard.spot - drone.body.Position):Cross(Vector3.yAxis)
		if across.Magnitude > 0.1 then
			guard.spot += across.Unit * (if drone.hits % 2 < 1 then 4 else -4)
		end
	end
	-- Knocked back, and off its balance, so a hit is seen.
	local way = drone.body.Position - blow.from
	if way.Magnitude > 0.1 then
		drone.body.AssemblyLinearVelocity += way.Unit * (11 + 7 * blow.much)
		drone.body.AssemblyAngularVelocity += Vector3.new(-6, 0, 5) * math.min(blow.much, 3)
	end
end

local function track(nest: Nest, guard: Guard)
	Sidearm.track(guard.drone.model, guard.drone.body, function(player: Player, blow: Gunplay.Blow)
		hit(nest, guard, player, blow)
	end, { weak = "Eye", takesBlow = true })
end

local function add(nest: Nest)
	local taken: { [number]: boolean } = {}
	for _, guard in nest.guards do
		taken[guard.slot] = true
	end
	local slot = 1
	while taken[slot] do
		slot += 1
	end
	nest.turn += 1
	local drone = Hazards.makeDrone(nest.frame * NestRules.from(nest.turn), nest.swarm, "Guns")
	drone.align.MaxVelocity = 34
	drone.align.Responsiveness = 14
	local eye = Instance.new("Attachment")
	eye.Position = Vector3.new(0, -0.1, -0.9)
	eye.Parent = drone.body
	local far = Instance.new("Attachment")
	far.Parent = nest.holder
	local line = Instance.new("Beam")
	line.Attachment0 = eye
	line.Attachment1 = far
	line.FaceCamera = true
	line.LightEmission = 1
	line.LightInfluence = 0
	line.Segments = 1
	line.Enabled = false
	line.Parent = drone.body
	local guard: Guard = {
		drone = drone,
		slot = slot,
		aim = NestRules.newAim(NestRules.ARRIVE),
		target = nil,
		spot = Vector3.zero,
		line = line,
		far = far,
		level = drone.body:FindFirstChildOfClass("AlignOrientation"),
		offAt = 0,
	}
	table.insert(nest.guards, guard)
	if nest.isAwake then
		track(nest, guard)
	end
	share(nest)
end

-- In the air now, and on their way.
function Nest.count(nest: Nest): (number, number)
	return #nest.guards, #nest.coming
end

-- This many come, a moment apart.
function Nest.send(nest: Nest, count: number, after: number)
	for index = 1, count do
		if #nest.guards + #nest.coming >= NestRules.MOST then
			return
		end
		table.insert(nest.coming, os.clock() + after + (index - 1) * 0.3)
	end
end

-- The machine calls for them itself. Never more at once than those who fight it can
-- take: two for somebody alone.
function Nest.call(nest: Nest, count: number)
	local room = 1 + math.max(1, nest.people) - #nest.guards - #nest.coming
	if room > 0 then
		Nest.send(nest, math.min(count, room), 0.5)
	end
end

-- One less, wherever it is. False if there was none.
function Nest.dropOne(nest: Nest): boolean
	local guard = nest.guards[#nest.guards]
	if guard then
		fell(nest, guard)
		return true
	end
	return table.remove(nest.coming) ~= nil
end

-- Somebody is over the trench.
function Nest.wake(nest: Nest)
	if nest.isAwake then
		return
	end
	nest.isAwake = true
	nest.aimAt = os.clock() + NestRules.WAKE
	for _, guard in nest.guards do
		track(nest, guard)
	end
end

-- No guards at all, and asleep.
function Nest.calm(nest: Nest)
	table.clear(nest.coming)
	PlugBoxes.clear(nest.boxes)
	nest.isAwake = false
	for _, guard in table.clone(nest.guards) do
		remove(nest, guard)
		Sidearm.drop(guard.drone.model)
		guard.drone.model:Destroy()
	end
end

local function hitAt(from: Vector3, to: Vector3): Vector3?
	local found = Workspace:Raycast(from, to - from, wall)
	return if found then found.Position else nil
end

-- What can be seen of somebody from there: their body, or only their head over a
-- wall, for a moment after they have shot over it. Nil if they are hidden.
local function seenAt(from: Vector3, person: Person): Vector3?
	local at = person.root.Position
	if not hitAt(from, at) then
		return at
	end
	local head = at + Vector3.new(0, NestRules.HEAD, 0)
	if os.clock() - Sidearm.firedAt(person.player) < NestRules.PEEK and not hitAt(from, head) then
		return head
	end
	return nil
end

local function fire(nest: Nest, guard: Guard, people: { Person })
	local from, to = guard.drone.body.Position, guard.spot
	PlugBoxes.guardShot(nest.boxes, from, to)
	for _, person in people do
		local at = seenAt(from, person)
		if at and NestRules.isOnLine(at, from, to) then
			Ride.harm(person.humanoid, NestRules.DAMAGE, person.root.Position, 0.5)
			nest.hooks.onShot(person.player)
		end
	end
end

-- Whoever is nearest to it and in plain sight, and has no line on them yet.
local function pick(nest: Nest, guard: Guard, people: { Person }): (Person?, Vector3?)
	local here = guard.drone.body.Position
	local best: Person?, spot: Vector3?, least = nil, nil, NestRules.RANGE * StormRules.sight(Storm.thick())
	for _, person in people do
		local away = (person.root.Position - here).Magnitude
		for _, other in nest.guards do
			if other.target == person.player then
				away += NestRules.RANGE / 2
			end
		end
		local seen = if away < least then seenAt(here, person) else nil
		if seen then
			best, spot, least = person, seen, away
		end
	end
	return best, spot
end

local function stepGuard(nest: Nest, guard: Guard, dt: number, person: Person?): boolean
	local clock = os.clock()
	local body = guard.drone.body
	local wasAiming = guard.aim.mood ~= "Rest"
	local block: Vector3? = nil
	local isSeen = false
	if guard.aim.mood == "Follow" and person then
		local seen = seenAt(body.Position, person)
		guard.spot = NestRules.chase(guard.spot, seen or person.root.Position, dt)
		block = hitAt(body.Position, guard.spot)
		guard.far.WorldPosition = block or guard.spot
		isSeen = seen ~= nil
	end
	local ping = if person and guard.aim.mood == "Follow" then person.player:GetNetworkPing() else 0
	local what = NestRules.step(guard.aim, dt, isSeen and block == nil, ping)
	if what == "Lock" then
		-- It stands still from here on, and so does its line.
		guard.drone.align.Position = body.Position
		-- A little further, so the line can be seen to go past.
		local past = guard.spot + (guard.spot - body.Position).Unit * 3
		guard.far.WorldPosition = hitAt(body.Position, past) or past
		setLine(guard, "Lock")
	elseif what == "Fire" then
		setLine(guard, "Fire")
		guard.offAt = clock + 0.14
		guard.target = nil
		nest.aimAt = clock + NestRules.BREATH
	elseif what == "Lost" then
		guard.target = nil
		setLine(guard, nil)
	end
	if guard.offAt > 0 and clock >= guard.offAt then
		guard.offAt = 0
		if guard.aim.mood == "Rest" then
			setLine(guard, nil)
		end
	end
	if guard.aim.mood ~= "Lock" then
		guard.drone.align.Position = nest.frame * NestRules.pose(guard.slot, nest.clock, nest.near, nest.side)
	end
	if guard.level then
		-- Its eye is on somebody all the time, so it can be shot at.
		local look = if wasAiming
			then guard.spot - body.Position
			elseif nest.near then nest.frame * nest.near - body.Position
			else nest.frame.LookVector
		look *= Vector3.new(1, 0, 1)
		if look.Magnitude > 0.5 then
			guard.level.CFrame = CFrame.lookAt(Vector3.zero, look)
		end
	end
	return what == "Fire"
end

-- Every frame while somebody is out. `people` are those out there, alive and on
-- foot: nobody in a seat is shot at.
-- `riders`: who sits in something. The guards shoot at that as well.
function Nest.step(nest: Nest, dt: number, onFoot: { Person }, crew: number, riders: { Person }?)
	local people = onFoot
	local clock = os.clock()
	nest.clock += dt
	nest.crew = crew
	for index = #nest.coming, 1, -1 do
		if clock >= nest.coming[index] then
			table.remove(nest.coming, index)
			add(nest)
		end
	end
	nest.people = #people
	if nest.isAwake then
		local ignore: { Instance } = { nest.swarm }
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(ignore, player.Character)
				local ride = Ride.of(player.Character:FindFirstChildOfClass("Humanoid"))
				if ride then
					table.insert(ignore, ride.model)
				end
			end
		end
		wall.FilterDescendantsInstances = ignore
	end
	-- In Studio, on Workspace: PlugLevel = 1 to 5 makes every box that hard, PlugWay and
	-- PlugTrail are the name of the one that comes up (PlugWays.ALL, PlugHide.TRAILS).
	local forced = if RunService:IsStudio() then Workspace:GetAttribute("PlugLevel") else nil
	local left: { string } = {}
	for name, plug in nest.plugs do
		if not plug.isOut then
			table.insert(left, name)
		end
	end
	table.sort(left)
	PlugBoxes.step(nest.boxes, dt, {
		people = people,
		plugs = left,
		goOn = nest.mayGoOn,
		isSet = nest.isSet,
		locked = nest.model:GetAttribute("Locked") :: any, -- not the first to come out (Sortie.luau)
		start = nest.isQuiet or (#nest.guards == 0 and #nest.coming == 0),
		isQuiet = nest.isQuiet,
		guards = #nest.guards + #nest.coming,
		pulled = #nest.pulled,
		fury = nest.fury - (if nest.isQuiet then 1 else 0),
		level = if type(forced) == "number" then math.clamp(math.floor(forced), 1, PlugHide.LEVELS) else nil,
	})
	if #nest.guards == 0 then
		return
	end
	if riders and #riders > 0 then
		people = table.clone(people)
		table.move(riders, 1, #riders, #people + 1, people)
	end
	local byPlayer: { [Player]: Person } = {}
	local least = math.huge
	nest.near = nil
	for _, person in people do
		byPlayer[person.player] = person
		local away = (person.root.Position - nest.frame.Position).Magnitude
		if away < least then
			nest.near, least = nest.frame:PointToObjectSpace(person.root.Position), away
		end
	end
	nest.side = NestRules.turn(nest.side, NestRules.side(nest.near, nest.side), dt)
	local aiming = 0
	for _, guard in table.clone(nest.guards) do
		if stepGuard(nest, guard, dt, if guard.target then byPlayer[guard.target] else nil) then
			fire(nest, guard, people)
		end
		aiming += if guard.aim.mood ~= "Rest" then 1 else 0
	end
	if not nest.isAwake or #people == 0 or clock < nest.aimAt or aiming >= NestRules.aimers(#people) then
		return
	end
	-- The one that has waited longest.
	local ready: Guard? = nil
	for _, guard in nest.guards do
		if guard.aim.mood == "Rest" and guard.aim.left <= 0 and (not ready or guard.aim.left < ready.aim.left) then
			ready = guard
		end
	end
	if not ready then
		return
	end
	local person, spot = pick(nest, ready, people)
	if person and spot then
		ready.target = person.player
		ready.spot = spot
		ready.far.WorldPosition = spot
		nest.aimAt = clock + NestRules.BREATH
		NestRules.follow(ready.aim)
		setLine(ready, "Follow")
	else
		-- Nobody in sight from there: let another one look.
		ready.aim.left = 0.3
	end
end

function Nest.close(nest: Nest)
	nest.mayGoOn = false
	Nest.calm(nest)
	nest.model:Destroy()
end

return Nest
