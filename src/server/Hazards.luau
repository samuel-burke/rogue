--!strict
-- Trouble in the room itself. No panel, no reading: run, spray, swat, brace
-- and carry. The server owns all of it. client/HazardHud.luau shows where it
-- is and sends the action button.
--
--   Fire    something has failed: a lost strike, a power surge or a blast
--           (shared/FireCauses.luau). It sparks and smokes first, and foam on it
--           then is the end of it. After that it burns, and spreads until
--           someone sprays it with an extinguisher
--   Bomber, Spy   EON's drones, all of them outside (Drones.luau)
--   Siege   something is breaking down the garage door. Lean on it
--   Flood   a pipe bursts in the water room. Two wheels, one at each end, have
--           to be turned shut before it fills
--   Cell    a fuel cell about to blow. Too hot to hold for long: pass it on,
--           and get it out of the garage
--   Eye, Cable, Gale   in MoreHazards.luau
--
-- Hazards.build(room, round)   once
-- Hazards.start(rules)         begin, for an assault
-- Hazards.step()               call often
-- Hazards.force(kind)          one, now, whatever else is going on
-- Hazards.burn(cause, at)      something there has failed, and will burn
-- Hazards.stop()               clears everything

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local FireCauses = require(ReplicatedStorage.Shared.FireCauses)
local Credits = require(script.Parent.Credits)
local Drones = require(script.Parent.Drones)
local Hands = require(script.Parent.Hands)
local MoreHazards = require(script.Parent.MoreHazards)
local Moves = require(script.Parent.Moves)
local Props = require(script.Parent.Props)
local Sidearm = require(script.Parent.Sidearm)
local Upgrades = require(script.Parent.Upgrades)
local WaterRoom = require(script.Parent.WaterRoom)

export type Kind = "Fire" | "Bomber" | "Spy" | "Siege" | "Cell" | "Flood" | "Eye" | "Cable" | "Gale"
export type Favourite = Kind | { Kind }
export type Rules = {
	gap: number, -- seconds between hazards
	atOnce: number,
	favourite: Favourite?, -- what this round is about, one kind or a few
	crew: number,
	isEasy: boolean?, -- the first one of a game
	onDamage: (amount: number, kind: string) -> (),
	onClear: ((kind: string) -> ())?,
}
type Flame = { part: Part, heat: number, fire: ParticleEmitter, smoke: ParticleEmitter, light: PointLight }
export type Drone = { model: Model, body: Part, align: AlignPosition, hits: number }
-- Something that has failed and does not burn yet.
type Source = { cause: FireCauses.Cause, site: string?, at: Vector3, state: FireCauses.Smoulder, part: Part }
type Hazard = {
	id: number,
	kind: Kind,
	endsAt: number, -- 0 if it has no clock
	at: Vector3,
	level: number, -- 0 to 1, how far along the crew is
	what: string?, -- a name for the marker, if it has one of its own
	step: (dt: number) -> boolean, -- true once it is over
	finish: () -> (),
}

-- What can turn up by itself. Not a fire: that needs a reason.
local KINDS: { Kind } = { "Bomber", "Spy", "Siege", "Cell", "Flood", "Eye", "Cable", "Gale" }

local FLAMES_MAX = 9 -- for a big crew, all fires together
local SPREAD_SECONDS = 7
local FLAME_DRAIN = 0.22 -- percent of the base a second, each
local SPRAY_REACH = 15
local SPRAY_WIDTH = math.cos(math.rad(38))
local SPRAY_POWER = 1.1 -- a full flame takes about a second
local SPRAY_GAP = 0.1 -- between turning it on
local CHARGE_SECONDS = 14
local SIEGE_SECONDS = 24
local BANG_SECONDS = 2.4
local BANG_DAMAGE = { 17, 8, 4, 2, 1 } -- by how many are leaning on it
local BRACE_DEPTH = 6
local CELL_SECONDS = 34
local HOLD_SECONDS = 4 -- before it burns
local BURNT_SECONDS = 3
local CELL_WEIGHT = 0.62 -- how fast its carrier moves
local BREACH_DAMAGE = 20
local BLAST_DAMAGE = 30

local FLOOD_SECONDS = 36
local FLOOD_DAMAGE = 25
local FLOOD_CURRENT = 46 -- studs a second, on the way out through the door
local TURN_SECONDS = 5 -- to turn one wheel shut
local UNWIND_SECONDS = 26 -- for it to creep open again. Alone, you can just make it

local GARAGE_Z = 34
local LINE_SECONDS, DISH_SECONDS = 12, 22 -- what a bomb puts out, and for how long
local CELL_SPOTS = { Vector3.new(36, 0, 14), Vector3.new(36, 0, -4), Vector3.new(-36, 0, -4), Vector3.new(-13, 0, -19) }
-- Where the extinguishers hang, and which way they face.
local STANDS = {
	CFrame.new(-10.5, 3.6, 32.6), CFrame.new(10.5, 3.6, 32.6),
	CFrame.new(-20, 3.6, -31.6) * CFrame.Angles(0, math.pi, 0), CFrame.new(20, 3.6, -31.6) * CFrame.Angles(0, math.pi, 0),
}

local RED = Color3.fromRGB(170, 30, 24)
local STEEL = Color3.fromRGB(96, 100, 104)
local BLACK = Color3.fromRGB(18, 19, 21)

local Hazards = {}

local round: Instance
local folder: Folder
local push: RemoteEvent
local random = Random.new()
local rules: Rules? = nil
local live: { Hazard } = {}
local nextId = 0
local nextAt = 0
local lastStep = 0
local sharedAt = 0
local lastKind: Kind? = nil
local flames: { Flame } = {}
local sources: { Source } = {}
local machines: { [string]: { at: Vector3, floor: Vector3 } } = {} -- what can burn, by its console
local lastSurge: string? = nil
local lastDrone: Kind? = nil
local hurriedAt = 0
local lastSpray: { [Player]: number } = {}

type Tool = { model: Model, spraying: boolean, charge: number, isOut: boolean }
local tools: { [Player]: Tool } = {}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and not humanoid.SeatPart and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.Metal
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function rod(parent: Instance, name: string, length: number, wide: number, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local p = part(parent, name, Vector3.new(length, wide, wide), cframe * CFrame.Angles(0, 0, math.rad(90)), color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Everyone within reach is thrown back, away from the point.
local function shove(from: Vector3, reach: number, strength: number)
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and (root.Position - from).Magnitude < reach then
			push:FireClient(player, from, strength)
			Moves.hit(player, from, strength)
		end
	end
end

local function publish()
	sharedAt = os.clock()
	local list = {}
	for _, item in live do
		table.insert(list, {
			id = item.id,
			kind = item.kind,
			x = math.round(item.at.X * 10) / 10,
			y = math.round(item.at.Y * 10) / 10,
			z = math.round(item.at.Z * 10) / 10,
			endsAt = item.endsAt,
			level = math.round(item.level * 100) / 100,
			what = item.what,
		})
	end
	round:SetAttribute("Hazards", HttpService:JSONEncode(list))
end

-- THE EXTINGUISHER -----------------------------------------------------------

local function buildCan(parent: Instance, at: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "Extinguisher"
	local body = rod(model, "Body", 1.7, 0.75, at, RED)
	if Props.has("Extinguisher") then
		body.Transparency = 1
		model.PrimaryPart = body
		model.Parent = parent
		local prop = Props.place("Extinguisher", model, at * CFrame.new(0, -0.95, 0)) :: Model
		for _, mesh in prop:GetChildren() do
			mesh.Parent = model
		end
		prop:Destroy()
		return model
	end
	rod(model, "Neck", 0.25, 0.35, at * CFrame.new(0, 0.95, 0), STEEL)
	part(model, "Handle", Vector3.new(0.16, 0.14, 0.7), at * CFrame.new(0, 1.12, -0.1), BLACK)
	part(model, "Hose", Vector3.new(0.14, 1.1, 0.14), at * CFrame.new(0.42, 0.45, -0.1), BLACK)
	part(model, "Band", Vector3.new(0.78, 0.4, 0.5), at * CFrame.new(0, 0.1, -0.14), Color3.fromRGB(210, 206, 190), Enum.Material.SmoothPlastic)
	model.PrimaryPart = body
	model.Parent = parent
	return model
end

-- `Tool` is what is in the hand. `Can` is how full the extinguisher is, for as
-- long as the player has one, in the hand or on their back.

-- Gone for good. There is always another on the wall.
local function putAway(player: Player)
	local tool = tools[player]
	if tool then
		tools[player] = nil
		tool.model:Destroy()
	end
	player:SetAttribute("Tool", nil)
	player:SetAttribute("Spraying", nil)
	player:SetAttribute("Can", nil)
	Hands.free(player, "Extinguisher")
end

local function wearCan(character: Model, torso: BasePart, isOut: boolean): Model
	-- Held low at the right side, where the camera can see it, or slung across
	-- the back, clear of what hangs from the belt.
	local at = if isOut
		then torso.CFrame * CFrame.new(1.15, -0.75, -0.7) * CFrame.Angles(math.rad(-18), 0, 0)
		else torso.CFrame * CFrame.new(0, 0.15, 0.85) * CFrame.Angles(0, math.pi, math.rad(28))
	local model = buildCan(character, at)
	model:ScaleTo(0.7)
	if isOut then
		local nozzle = part(model, "Nozzle", Vector3.new(0.2, 0.2, 0.7), torso.CFrame * CFrame.new(1.15, 0.35, -1.4), BLACK)
		if Props.wear("ExtinguisherNozzle", nozzle, CFrame.identity) then
			nozzle.Transparency = 1
		end
		local foam = Instance.new("ParticleEmitter")
		foam.Name = "Foam"
		foam.Enabled = false
		foam.EmissionDirection = Enum.NormalId.Front
		foam.Texture = "rbxasset://textures/particles/smoke_main.dds"
		foam.Rate = 70
		foam.Lifetime = NumberRange.new(0.5, 0.8)
		foam.Speed = NumberRange.new(18, 24)
		foam.Drag = 2
		foam.SpreadAngle = Vector2.new(11, 11)
		foam.Size = NumberSequence.new(0.5, 4.5)
		foam.Transparency = NumberSequence.new(0.35, 1)
		foam.Color = ColorSequence.new(Color3.fromRGB(232, 238, 240))
		foam.Parent = nozzle
	end
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.Massless = true
			local joint = Instance.new("WeldConstraint")
			joint.Part0 = torso
			joint.Part1 = p
			joint.Parent = p
		end
	end
	return model
end

-- Moves the extinguisher between the hand and the back.
local function sling(player: Player, isOut: boolean)
	local tool = tools[player]
	local character = player.Character
	local torso = character and character:FindFirstChild("UpperTorso")
	if not tool or tool.isOut == isOut or not character or not torso or not torso:IsA("BasePart") then
		return
	end
	tool.isOut = isOut
	tool.spraying = false
	tool.model:Destroy()
	tool.model = wearCan(character, torso, isOut)
	player:SetAttribute("Spraying", nil)
	player:SetAttribute("Tool", if isOut then "Extinguisher" else nil)
end

local function takeOut(player: Player)
	local tool = tools[player]
	if tool and not tool.isOut and Hands.take(player, "Extinguisher", function()
		sling(player, false)
	end) then
		sling(player, true)
	end
end

local function take(player: Player)
	local character = player.Character
	local torso = character and character:FindFirstChild("UpperTorso")
	if tools[player] or not character or not rootOf(player) or not torso or not torso:IsA("BasePart") then
		return
	end
	tools[player] = { model = wearCan(character, torso, false), spraying = false, charge = CHARGE_SECONDS, isOut = false }
	player:SetAttribute("Charge", 1)
	player:SetAttribute("Can", 1)
	takeOut(player)
end

local function setSpray(player: Player, value: boolean)
	local tool = tools[player]
	if not tool or not tool.isOut or tool.spraying == value then
		return
	end
	tool.spraying = value and tool.charge > 0
	player:SetAttribute("Spraying", if tool.spraying then true else nil)
	local foam = tool.model:FindFirstChild("Foam", true)
	if foam and foam:IsA("ParticleEmitter") then
		foam.Enabled = tool.spraying
	end
end

local function isSprayed(root: BasePart, at: Vector3): boolean
	-- Not through a floor.
	if math.abs(at.Y - root.Position.Y) > 9 then
		return false
	end
	local way = (at - root.Position) * Vector3.new(1, 0, 1)
	if way.Magnitude < 3.5 then
		return true
	end
	return way.Magnitude < SPRAY_REACH and way.Unit:Dot(root.CFrame.LookVector) > SPRAY_WIDTH
end

-- FIRE -------------------------------------------------------------------------

local floorRay = RaycastParams.new()
floorRay.FilterType = Enum.RaycastFilterType.Exclude

-- The room a flame has to stay in.
local function roomOf(at: Vector3): FireCauses.Box
	if (Config :: any).BiggerBase then
		local Base = require(ReplicatedStorage.Shared:FindFirstChild("Base") :: any) :: any
		local place = Base.placeOf(at + Vector3.new(0, 3, 0))
		for _, area in Base.Rooms do
			if area.place == place then
				local box = area.box
				return { x0 = box.x0 + 2, x1 = box.x1 - 2, z0 = box.z0 + 2, z1 = box.z1 - 2 }
			end
		end
	end
	return FireCauses.HALL
end

local function lightFlame(at: Vector3): boolean
	if #flames >= FLAMES_MAX + 3 or not folder then
		return false
	end
	local x, z = FireCauses.within(roomOf(at), at.X, at.Z)
	local spot = Vector3.new(x, at.Y, z)
	for _, other in flames do
		if ((other.part.Position - spot) * Vector3.new(1, 0, 1)).Magnitude < 3.5 then
			return false
		end
	end
	local floor = Workspace:Raycast(spot + Vector3.new(0, 5, 0), Vector3.new(0, -7, 0), floorRay)
	local ground = if floor then floor.Position else spot
	local p = part(folder, "Flame", Vector3.new(3, 0.4, 3), CFrame.new(ground + Vector3.new(0, 0.2, 0)), BLACK)
	p.Transparency = 1
	local fire = Instance.new("ParticleEmitter")
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.Rate = 34
	fire.Lifetime = NumberRange.new(0.5, 1)
	fire.Speed = NumberRange.new(5, 9)
	fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.4), NumberSequenceKeypoint.new(0.4, 3), NumberSequenceKeypoint.new(1, 0.3) })
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 190, 80), Color3.fromRGB(230, 60, 16))
	fire.LightEmission = 0.8
	fire.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(0.2, 0.1), NumberSequenceKeypoint.new(1, 1) })
	fire.RotSpeed = NumberRange.new(-60, 60)
	fire.Rotation = NumberRange.new(0, 360)
	fire.Parent = p
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Rate = 6
	smoke.Lifetime = NumberRange.new(2, 3)
	smoke.Speed = NumberRange.new(5, 8)
	smoke.SpreadAngle = Vector2.new(14, 14)
	smoke.Size = NumberSequence.new(2, 7)
	smoke.Transparency = NumberSequence.new(0.65, 1)
	smoke.Color = ColorSequence.new(Color3.fromRGB(38, 36, 36))
	smoke.Parent = p
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 130, 50)
	light.Range = 16
	light.Brightness = 2
	light.Shadows = false
	light.Parent = p
	table.insert(flames, { part = p, heat = 0.5, fire = fire, smoke = smoke, light = light })
	return true
end

local function putOut(flame: Flame)
	local at = table.find(flames, flame)
	if at then
		table.remove(flames, at)
	end
	flame.fire.Enabled = false
	flame.smoke.Rate = 14
	flame.light:Destroy()
	task.delay(1.2, function()
		flame.smoke.Enabled = false
	end)
	task.delay(4.5, function()
		flame.part:Destroy()
	end)
end

-- Sparks and smoke at whatever has failed, so everybody can see why.
local function fail(cause: FireCauses.Cause, at: Vector3, floor: Vector3, site: string?, crew: number)
	local p = part(folder, "Failing", Vector3.new(2, 1.4, 1), CFrame.new(at), BLACK)
	p.Transparency = 1
	p:SetAttribute("Cause", cause)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Rate = 26
	sparks.Lifetime = NumberRange.new(0.25, 0.7)
	sparks.Speed = NumberRange.new(9, 20)
	sparks.SpreadAngle = Vector2.new(75, 75)
	sparks.Acceleration = Vector3.new(0, -45, 0)
	sparks.Size = NumberSequence.new(0.3, 0)
	sparks.LightEmission = 1
	sparks.Color = ColorSequence.new(Color3.fromRGB(190, 225, 255), Color3.fromRGB(255, 180, 90))
	sparks.Parent = p
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Rate = 0
	smoke.Lifetime = NumberRange.new(1.6, 2.6)
	smoke.Speed = NumberRange.new(3, 6)
	smoke.SpreadAngle = Vector2.new(16, 16)
	smoke.Size = NumberSequence.new(1, 5)
	smoke.Transparency = NumberSequence.new(0.55, 1)
	smoke.Color = ColorSequence.new(Color3.fromRGB(52, 50, 50))
	smoke.Parent = p
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(170, 215, 255)
	light.Range = 15
	light.Brightness = 3
	light.Shadows = false
	light.Parent = p
	sparks:Emit(30)
	table.insert(sources, { cause = cause, site = site, at = floor, state = FireCauses.smoulder(cause, crew), part = p })
end

local function endSource(source: Source)
	local at = table.find(sources, source)
	if at then
		table.remove(sources, at)
	end
	for _, child in source.part:GetChildren() do
		if child:IsA("ParticleEmitter") then
			child.Enabled = false
		else
			child:Destroy()
		end
	end
	task.delay(3, function()
		source.part:Destroy()
	end)
end

-- One fire as far as the crew is told, however many things have failed.
local function startFire(item: Hazard, crew: number)
	local starting, limit = FireCauses.size(crew)
	local spread = SPREAD_SECONDS
	local most = 1
	local namedUntil = 0
	local first = sources[1]
	if first then
		item.at = first.at
	end
	item.step = function(dt)
		local current = rules
		local soonest: Source? = nil
		for _, source in table.clone(sources) do
			local cans = 0
			for player, tool in tools do
				local root = if tool.spraying then rootOf(player) else nil
				if root and isSprayed(root, source.at) then
					cans += 1
				end
			end
			local turn = FireCauses.step(source.state, dt, cans)
			if turn == "Smoking" then
				if not soonest or source.state.left < soonest.state.left then
					soonest = source
				end
				-- Sparks at first, more and more smoke after that.
				local done = 1 - source.state.left / math.max(FireCauses.warning(source.cause, crew), 0.1)
				local smoke = source.part:FindFirstChild("Smoke")
				if smoke and smoke:IsA("ParticleEmitter") then
					smoke.Rate = 4 + 22 * done
				end
				local light = source.part:FindFirstChildOfClass("PointLight")
				if light then
					light.Brightness = random:NextNumber(0.3, 3.4)
				end
				continue
			end
			if turn == "Burning" then
				local wide = 1.5 + starting
				for index = 1, starting do
					lightFlame(source.at + Vector3.new(random:NextNumber(-wide, wide), 0, random:NextNumber(-wide, wide)) * (if index == 1 then 0 else 1))
				end
				item.what = FireCauses.title(source.cause)
				namedUntil = os.clock() + 6
			end
			endSource(source)
		end

		if #flames > 0 then
			spread -= dt
			if spread <= 0 then
				spread = SPREAD_SECONDS
				if #flames < limit then
					local from = flames[random:NextInteger(1, #flames)].part.Position
					local turn = random:NextNumber(0, math.pi * 2)
					lightFlame(from + Vector3.new(math.cos(turn), 0, math.sin(turn)) * 5.5)
				end
			end
		end
		for _, flame in table.clone(flames) do
			flame.heat = math.min(1, flame.heat + dt * 0.08)
			for player, tool in tools do
				local root = if tool.spraying then rootOf(player) else nil
				if root and isSprayed(root, flame.part.Position) then
					flame.heat -= dt * SPRAY_POWER
				end
			end
			if flame.heat <= 0 then
				putOut(flame)
			else
				flame.fire.Rate = 14 + 30 * flame.heat
				flame.light.Brightness = 0.8 + 1.8 * flame.heat
				if current then
					current.onDamage(FLAME_DRAIN * dt, "Burn")
				end
			end
		end
		most = math.max(most, #flames)

		-- What burns comes before what only smokes. The clock is the time until
		-- it catches.
		if #flames > 0 then
			local middle = Vector3.zero
			for _, flame in flames do
				middle += flame.part.Position
			end
			item.at = middle / #flames
			item.endsAt = 0
			item.level = 1 - #flames / most
			if os.clock() > namedUntil then
				item.what = nil
			end
		elseif soonest then
			item.at = soonest.at
			item.endsAt = now() + soonest.state.left
			item.level = soonest.state.foam / soonest.state.need
			item.what = FireCauses.title(soonest.cause)
		end
		return #flames == 0 and #sources == 0
	end
	item.finish = function()
		for _, source in table.clone(sources) do
			endSource(source)
		end
		for _, flame in table.clone(flames) do
			putOut(flame)
		end
	end
end

-- DRONES -----------------------------------------------------------------------

-- Also flown by the ones that chase the car (Sortie.luau).
-- `look` is the model of its own that a kind has (Drones.luau).
local function makeDrone(start: Vector3, parent: Instance, look: string?): Drone
	local model = Instance.new("Model")
	model.Name = "Drone"
	local at = CFrame.new(start)
	local body = part(model, "Body", Vector3.new(1.3, 0.5, 1.7), at, BLACK)
	local seat = CFrame.new(0, -0.82, 0)
	local modelled = (look and Props.fit(look, body, seat)) or Props.fit("Drone", body, seat)
	if modelled then
		body.Transparency = 1
		local blades = modelled:FindFirstChild("Blades") :: BasePart
		blades.Transparency = 1
	end
	if not modelled then
	part(model, "Belly", Vector3.new(0.8, 0.4, 0.8), at * CFrame.new(0, -0.4, 0), STEEL)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			part(model, "Arm", Vector3.new(1.5, 0.12, 0.14), at * CFrame.new(x * 0.8, 0.1, z * 0.8) * CFrame.Angles(0, -x * z * math.rad(45), 0), STEEL)
			local blade = rod(model, "Rotor", 0.05, 1.5, at * CFrame.new(x * 1.3, 0.25, z * 1.3), Color3.fromRGB(120, 124, 130), Enum.Material.SmoothPlastic)
			blade.Transparency = 0.6
		end
	end
	end
	local eye = part(model, "Eye", Vector3.new(0.5, 0.3, 0.2), at * CFrame.new(0, -0.1, -0.9), Color3.fromRGB(255, 40, 25), Enum.Material.Neon)
	eye.Transparency = if modelled then 1 else 0
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 40, 25)
	light.Range = 13
	light.Brightness = 2
	light.Shadows = false
	light.Parent = eye
	model.PrimaryPart = body
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.Massless = p ~= body
			if p ~= body then
				local joint = Instance.new("WeldConstraint")
				joint.Part0 = body
				joint.Part1 = p
				joint.Parent = p
			end
		end
	end
	local hold = Instance.new("Attachment")
	hold.Parent = body
	local align = Instance.new("AlignPosition")
	align.Mode = Enum.PositionAlignmentMode.OneAttachment
	align.Attachment0 = hold
	align.ApplyAtCenterOfMass = true
	align.MaxForce = 1e6
	align.MaxVelocity = 24
	align.Responsiveness = 9
	align.Position = start
	align.Parent = body
	local level = Instance.new("AlignOrientation")
	level.Mode = Enum.OrientationAlignmentMode.OneAttachment
	level.Attachment0 = hold
	level.MaxTorque = 1e6
	level.Responsiveness = 9
	level.Parent = body
	model.Parent = parent
	body:SetNetworkOwner(nil)
	return { model = model, body = body, align = align, hits = 0 }
end

local function dropDrone(drone: Drone)
	Sidearm.drop(drone.model)
	-- Falls, smoking.
	drone.align:Destroy()
	for _, p in drone.model:GetDescendants() do
		if p:IsA("AlignOrientation") or p:IsA("PointLight") then
			p:Destroy()
		elseif p:IsA("BasePart") then
			p.CanCollide = p == drone.body
			if p.Name == "Glow" then
				p.Color = BLACK
				p.Material = Enum.Material.SmoothPlastic
			elseif p.Name == "Rotor" then
				p.Transparency = 1
			elseif p.Name == "Blades" then
				p.Transparency = 0
			end
		end
	end
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Rate = 16
	smoke.Lifetime = NumberRange.new(1, 2)
	smoke.Speed = NumberRange.new(2, 4)
	smoke.Size = NumberSequence.new(0.8, 3)
	smoke.Transparency = NumberSequence.new(0.5, 1)
	smoke.Color = ColorSequence.new(Color3.fromRGB(45, 44, 46))
	smoke.Parent = drone.body
	drone.body.AssemblyAngularVelocity = Vector3.new(random:NextNumber(-9, 9), random:NextNumber(-9, 9), random:NextNumber(-9, 9))
	task.delay(5, function()
		drone.model:Destroy()
	end)
end

-- THE SIEGE --------------------------------------------------------------------

local function startSiege(item: Hazard)
	local shut = CFrame.new(0, 5, GARAGE_Z - 0.6)
	local model = Instance.new("Model")
	model.Name = "Shutter"
	local base = part(model, "Shutter", Vector3.new(12, 10, 0.5), shut + Vector3.new(0, 10, 0), STEEL, Enum.Material.DiamondPlate)
	base.CanCollide = true
	base.CanQuery = true
	if Props.fit("BlastShutter", base, CFrame.new(0, -5, 0)) then
		base.Transparency = 1
	end
	-- Lit from inside, or nobody sees it in the dark. It throws sparks when hit.
	local lamps: { BasePart } = {}
	for _, x in { -4.6, 4.6 } do
		local lamp = part(model, "Lamp", Vector3.new(1.2, 0.5, 0.3), CFrame.new(x, 9.2, GARAGE_Z - 1.4), Color3.fromRGB(255, 70, 40), Enum.Material.Neon)
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 130
		light.Range = 20
		light.Brightness = 4
		light.Color = Color3.fromRGB(255, 96, 60)
		light.Shadows = false
		light.Parent = lamp
		table.insert(lamps, lamp)
	end
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Enabled = false
	sparks.Lifetime = NumberRange.new(0.3, 0.8)
	sparks.Speed = NumberRange.new(12, 26)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.EmissionDirection = Enum.NormalId.Front
	sparks.Acceleration = Vector3.new(0, -50, 0)
	sparks.Size = NumberSequence.new(0.35, 0)
	sparks.LightEmission = 1
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 190, 90))
	sparks.Parent = base
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Enabled = false
	dust.Lifetime = NumberRange.new(1, 2)
	dust.Speed = NumberRange.new(4, 10)
	dust.Drag = 3
	dust.SpreadAngle = Vector2.new(60, 60)
	dust.EmissionDirection = Enum.NormalId.Front
	dust.Size = NumberSequence.new(1.5, 5)
	dust.Transparency = NumberSequence.new(0.75, 1)
	dust.Color = ColorSequence.new(Color3.fromRGB(150, 140, 126))
	dust.Parent = base
	model.PrimaryPart = base
	model.Parent = folder
	TweenService:Create(base, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = shut }):Play()
	item.at = Vector3.new(0, 5, GARAGE_Z - 2)
	item.endsAt = now() + SIEGE_SECONDS
	local strength = 100
	local bang = BANG_SECONDS + 1
	local isBroken = false
	item.step = function(dt)
		bang -= dt
		if bang <= 0 then
			bang = BANG_SECONDS * random:NextNumber(0.8, 1.15)
			local braced = 0
			for _, player in Players:GetPlayers() do
				local root = rootOf(player)
				if root and math.abs(root.Position.X) < 7 and root.Position.Z < GARAGE_Z and root.Position.Z > GARAGE_Z - BRACE_DEPTH then
					braced += 1
					Credits.add(player, "Brace", 1)
				end
			end
			strength -= BANG_DAMAGE[math.min(braced + 1, #BANG_DAMAGE)] * (if Upgrades.has("Door") then 0.5 else 1)
			round:SetAttribute("Bang", now())
			sparks:Emit(45)
			dust:Emit(16)
			shove(Vector3.new(0, 3, GARAGE_Z + 3), 11, 34)
			-- The door buckles further in with every blow.
			local bend = (1 - math.max(strength, 0) / 100) * 1.6
			base.CFrame = shut * CFrame.new(0, 0, -bend - 0.5) * CFrame.Angles(math.rad(-bend * 2), 0, random:NextNumber(-0.02, 0.02))
			TweenService:Create(base, TweenInfo.new(0.25), { CFrame = shut * CFrame.new(0, 0, -bend) * CFrame.Angles(math.rad(-bend * 2), 0, 0) }):Play()
		end
		item.level = math.clamp(strength / 100, 0, 1)
		if strength <= 0 then
			isBroken = true
			return true
		end
		return now() >= item.endsAt
	end
	item.finish = function()
		base.CanCollide = false
		for _, lamp in lamps do
			lamp:Destroy()
		end
		if isBroken then
			shove(Vector3.new(0, 3, GARAGE_Z), 24, 60)
			base.Anchored = false
			base.AssemblyLinearVelocity = Vector3.new(0, 12, -46)
			base.AssemblyAngularVelocity = Vector3.new(-5, 1, 2)
			base.CanCollide = true
			task.delay(4, function()
				model:Destroy()
			end)
			if rules then
				rules.onDamage(BREACH_DAMAGE, "Siege")
				Hazards.force("Drones")
			end
		else
			TweenService:Create(base, TweenInfo.new(1.2), { CFrame = shut + Vector3.new(0, 10, 0) }):Play()
			task.delay(1.3, function()
				model:Destroy()
			end)
		end
	end
end

-- THE FUEL CELL ------------------------------------------------------------------

local function startCell(item: Hazard)
	local spot = CELL_SPOTS[random:NextInteger(1, #CELL_SPOTS)]
	local model = Instance.new("Model")
	model.Name = "Cell"
	local at = CFrame.new(spot + Vector3.new(0, 1.3, 0))
	local core = rod(model, "Core", 1.9, 1.1, at, Color3.fromRGB(255, 130, 40), Enum.Material.Neon)
	-- `core` lies on its side: a cylinder's length is its X.
	local shell = Props.fit("FuelCell", core, CFrame.Angles(0, 0, math.rad(-90)) * CFrame.new(0, -1.2, 0))
	local glow = shell and shell:FindFirstChild("Glow") :: BasePart?
	if glow then
		core.Transparency = 1
	end
	for _, y in if shell then {} else { -1.05, 1.05 } do
		rod(model, "Cap", 0.35, 1.5, at * CFrame.new(0, y, 0), STEEL)
	end
	for index = 0, if shell then -1 else 2 do
		part(model, "Cage", Vector3.new(0.14, 2, 0.14), at * CFrame.Angles(0, index * math.pi * 2 / 3, 0) * CFrame.new(0, 0, 0.72), BLACK)
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 120, 40)
	light.Range = 14
	light.Brightness = 1.1
	light.Shadows = false
	light.Parent = core
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take it"
	prompt.ObjectText = "FUEL CELL"
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = core
	model.PrimaryPart = core
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p ~= core then
			p.Anchored = false
			p.Massless = true
			local joint = Instance.new("WeldConstraint")
			joint.Part0 = core
			joint.Part1 = p
			joint.Parent = p
		end
	end
	model.Parent = folder
	item.at = spot
	item.endsAt = now() + CELL_SECONDS

	local holder: Player? = nil
	local grip: Weld? = nil
	local heldFor = 0
	local burnt: { [Player]: number } = {}
	local isOut = false
	local holdSeconds = HOLD_SECONDS * (if Upgrades.has("Gloves") then 2 else 1)
	local function letGo()
		local player = holder
		holder = nil
		if grip then
			grip:Destroy()
			grip = nil
		end
		if player then
			player:SetAttribute("Burden", nil)
			player:SetAttribute("HeldSince", nil)
		end
		core.Massless = false
		core.Anchored = true
	end
	-- On the floor in front of whoever had it.
	local function putDown(root: BasePart?)
		local rest = if root
			then root.Position + root.CFrame.LookVector * 3
			else core.Position
		letGo()
		-- Never past a wall, or nobody could reach it.
		local z = if math.abs(rest.X) < 6 then rest.Z else math.min(rest.Z, 31)
		core.CFrame = CFrame.new(math.clamp(rest.X, -38, 38), 1.3, math.max(z, -31)) * CFrame.Angles(0, 0, math.rad(90))
	end
	prompt.Triggered:Connect(function(player: Player)
		local character = player.Character
		local torso = character and character:FindFirstChild("UpperTorso")
		if holder == player or (burnt[player] or 0) > os.clock() or not rootOf(player) or not torso or not torso:IsA("BasePart") then
			return
		end
		letGo()
		-- It takes both hands. Setting it down cools nothing: the same hands have
		-- to wait before they take it again, or nobody would need a second pair.
		Hands.load(player, "FUEL CELL", function()
			local root = rootOf(player)
			if holder == player then
				putDown(root)
				burnt[player] = os.clock() + BURNT_SECONDS
			end
		end)
		holder = player
		heldFor = 0
		core.CFrame = torso.CFrame * CFrame.new(0, 0, -1.6)
		core.Massless = true
		local joint = Instance.new("Weld")
		joint.Part0 = torso
		joint.Part1 = core
		joint.C0 = CFrame.new(0, 0, -1.6) * CFrame.Angles(0, 0, math.rad(90))
		joint.Parent = core
		grip = joint
		core.Anchored = false
		player:SetAttribute("Burden", CELL_WEIGHT)
		player:SetAttribute("HoldSeconds", holdSeconds)
		player:SetAttribute("HeldSince", now())
	end)
	item.step = function(dt)
		local player = holder
		if player then
			local root = rootOf(player)
			heldFor += dt
			Credits.add(player, "Cell", dt)
			if not root or heldFor > holdSeconds then
				putDown(root)
				burnt[player] = os.clock() + BURNT_SECONDS
				player:SetAttribute("BurntUntil", now() + BURNT_SECONDS)
			end
		end
		item.at = core.Position
		local left = item.endsAt - now()
		item.level = math.clamp(left / CELL_SECONDS, 0, 1)
		core.Color = Color3.fromRGB(255, 130, 40):Lerp(Color3.fromRGB(255, 245, 225), (1 - item.level) * (0.6 + 0.4 * math.sin(os.clock() * (6 + 14 * (1 - item.level)))))
		if glow then
			glow.Color = core.Color
		end
		if core.Position.Z > GARAGE_Z + 7 then
			isOut = true
			return true
		end
		return left <= 0
	end
	item.finish = function()
		letGo()
		local from = core.Position
		if rules or isOut then
			local blast = Instance.new("Explosion")
			blast.BlastPressure = 0
			blast.BlastRadius = 0
			blast.DestroyJointRadiusPercent = 0
			blast.ExplosionType = Enum.ExplosionType.NoCraters
			blast.Position = if isOut then from + Vector3.new(0, 4, 12) else from
			blast.Parent = Workspace
			shove(from, if isOut then 14 else 30, if isOut then 30 else 65)
			round:SetAttribute("Bang", now())
		end
		if not isOut and rules then
			rules.onDamage(BLAST_DAMAGE, "Cell")
			Hazards.burn("Blast", from)
		end
		model:Destroy()
	end
end

-- THE FLOOD --------------------------------------------------------------------

local function startFlood(item: Hazard)
	local works = WaterRoom.works()
	local turned = { 0, 0 }
	local turning: { { [Player]: boolean } } = { {}, {} }
	local links: { RBXScriptConnection } = {}
	local isFull = false
	local depth = 0.05
	works.setBurst(true)
	shove(works.burstAt, 12, 45)
	for index, wheel in works.wheels do
		wheel.prompt.Enabled = true
		table.insert(links, wheel.prompt.PromptButtonHoldBegan:Connect(function(player)
			turning[index][player] = true
		end))
		table.insert(links, wheel.prompt.PromptButtonHoldEnded:Connect(function(player)
			turning[index][player] = nil
		end))
	end
	item.at = works.burstAt
	item.endsAt = now() + FLOOD_SECONDS
	item.step = function(dt)
		-- One pair of hands has to run between the wheels, so they hold longer.
		-- Asked every time, as a partner can leave.
		local isAlone = #Players:GetPlayers() < 2
		local unwind = if isAlone then UNWIND_SECONDS * 3 else UNWIND_SECONDS
		local enough = if isAlone then 0.85 else 0.93
		for index, wheel in works.wheels do
			local hands = 0
			for player in turning[index] do
				local root = if player.Parent then rootOf(player) else nil
				if root and (root.Position - wheel.at).Magnitude < 11 then
					hands += 1
					Credits.add(player, "Wheel", dt)
				else
					turning[index][player] = nil
				end
			end
			local before = turned[index]
			if hands > 0 then
				turned[index] = math.min(1, before + dt / TURN_SECONDS * (if hands > 1 then 1.5 else 1))
			else
				turned[index] = math.max(0, before - dt / unwind)
			end
			wheel.turn(turned[index])
		end
		local shut = (turned[1] + turned[2]) / 2
		item.level = shut
		-- It slows as the wheels go round.
		depth += dt * WaterRoom.FULL / FLOOD_SECONDS * (1.1 - shut * 0.8)
		works.setDepth(depth)
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			local isIn = root ~= nil and WaterRoom.contains(root.Position)
			player:SetAttribute("Wade", if isIn and depth > 1 then math.max(0.55, 1 - depth * 0.09) else nil)
		end
		if turned[1] > enough and turned[2] > enough then
			return true
		end
		isFull = now() >= item.endsAt
		return isFull
	end
	item.finish = function()
		for _, link in links do
			link:Disconnect()
		end
		for _, wheel in works.wheels do
			wheel.prompt.Enabled = false
			wheel.turn(0)
		end
		works.setBurst(false)
		works.drain()
		for _, player in Players:GetPlayers() do
			player:SetAttribute("Wade", nil)
		end
		if isFull then
			-- It goes out through the door, and takes people with it: whoever is in
			-- the room is pushed from behind, whoever is outside is pushed away.
			for _, player in Players:GetPlayers() do
				local root = rootOf(player)
				if root and WaterRoom.contains(root.Position) then
					local out = (WaterRoom.DOORWAY - root.Position) * Vector3.new(1, 0, 1)
					local way = if out.Magnitude > 3 then out.Unit else WaterRoom.OUT
					local behind = root.Position - way * 6
					push:FireClient(player, behind, FLOOD_CURRENT, math.clamp((out.Magnitude + 8) / FLOOD_CURRENT, 0.3, 0.9))
					Moves.hit(player, behind, 90)
				elseif root and (root.Position - WaterRoom.DOORWAY).Magnitude < 20 then
					push:FireClient(player, WaterRoom.DOORWAY, 60)
					Moves.hit(player, WaterRoom.DOORWAY, 60)
				end
			end
			if rules then
				rules.onDamage(FLOOD_DAMAGE, "Flood")
			end
		end
	end
end

-- RUNNING IT ---------------------------------------------------------------------

local function isLive(kind: Kind): boolean
	for _, item in live do
		if item.kind == kind then
			return true
		end
	end
	return false
end

-- Two that would make each other impossible.
local function isBlocked(kind: Kind): boolean
	-- The cell has to leave by the door the siege shuts.
	if (kind == "Siege" and isLive("Cell")) or (kind == "Cell" and isLive("Siege")) then
		return true
	end
	for _, item in live do
		if MoreHazards.clash(kind, item.kind) then
			return true
		end
	end
	for _, item in live do
		if Drones.clash(kind, item.kind) then
			return true
		end
	end
	return false
end

local function crewSize(): number
	return if rules then rules.crew else math.max(#Players:GetPlayers(), 1)
end

-- The next machine that a power surge blows.
local function surge(): boolean
	local busy: { [string]: boolean } = {}
	for name in machines do
		for _, source in sources do
			busy[name] = busy[name] or source.site == name
		end
		for _, flame in flames do
			busy[name] = busy[name] or (flame.part.Position - machines[name].floor).Magnitude < 10
		end
	end
	local name = FireCauses.pickSite(random:NextNumber(), busy, lastSurge)
	local machine = if name then machines[name] else nil
	if not name or not machine then
		return false
	end
	lastSurge = name
	fail("Surge", machine.at, machine.floor, name, crewSize())
	-- The lights dip with it, unless they are out already.
	round:SetAttribute("Surge", now())
	return true
end

local function begin(kind: Kind)
	if isLive(kind) or isBlocked(kind) then
		return
	end
	-- Nothing has failed yet, so something does now.
	if kind == "Fire" and #sources == 0 and not surge() then
		return
	end
	nextId += 1
	local item: Hazard = {
		id = nextId,
		kind = kind,
		endsAt = 0,
		at = Vector3.zero,
		level = 0,
		step = function()
			return true
		end,
		finish = function() end,
	}
	local crew = crewSize()
	if kind == "Fire" then
		startFire(item, crew)
	elseif kind == "Siege" then
		startSiege(item)
	elseif kind == "Flood" then
		startFlood(item)
	elseif not Drones.begin(kind, item, crew) and not MoreHazards.begin(kind, item, crew) then
		startCell(item)
	end
	lastKind = kind
	if kind == "Bomber" or kind == "Spy" then
		lastDrone = kind
	end
	table.insert(live, item)
	publish()
end

local function pickFavourite(favourite: Favourite?): Kind?
	if type(favourite) == "table" then
		return favourite[random:NextInteger(1, #favourite)]
	end
	return favourite
end

local function choose(): Kind?
	local current = rules
	if not current then
		return nil
	end
	local favourite = pickFavourite(current.favourite)
	if favourite and favourite ~= lastKind and not isLive(favourite) and not isBlocked(favourite) and random:NextNumber() < 0.75 then
		return favourite
	end
	local free: { Kind } = {}
	for _, kind in KINDS do
		if not isLive(kind) and not isBlocked(kind) and kind ~= lastKind and kind ~= favourite then
			table.insert(free, kind)
		end
	end
	return if #free > 0 then free[random:NextInteger(1, #free)] else nil
end

Hazards.makeDrone = makeDrone
Hazards.dropDrone = dropDrone

-- Does nothing unless a round is running. "Drones" is whichever of the two was
-- not sent last.
function Hazards.force(kind: Kind | "Drones")
	if not rules then
		return
	end
	if kind == "Drones" then
		local first: Kind = if lastDrone == "Bomber" then "Spy" else "Bomber"
		begin(if isLive(first) then (if first == "Spy" then "Bomber" else "Spy") else first)
	else
		begin(kind :: Kind)
	end
end

-- Seconds that a drone watching the crew has saved EON since the last call.
-- Crisis.luau takes them off the wait for its next strike.
function Hazards.hurry(): number
	local clock = os.clock()
	local dt = math.min(clock - hurriedAt, 0.5)
	hurriedAt = clock
	return Drones.hurry(dt)
end

-- Something at this place has failed: it smokes, and then it burns, unless
-- somebody gets to it first. `site` is the console it belongs to, if any.
function Hazards.burn(cause: FireCauses.Cause, at: Vector3, site: string?)
	if not rules then
		return
	end
	for _, source in sources do
		if (source.at - at).Magnitude < 4 then
			return -- failing already
		end
	end
	local machine = if site then machines[site] else nil
	fail(cause, if machine then machine.at else at + Vector3.new(0, 1.5, 0), if machine then machine.floor else at, site, crewSize())
	begin("Fire")
end

-- What a bomb breaks, besides the wall it hits.
local function bombed(name: string, at: Vector3)
	if name == "POWER" then
		-- The lights go, and the surge that follows is what burns.
		round:SetAttribute("Blackout", math.max((round:GetAttribute("Blackout") or 0) :: number, now() + LINE_SECONDS))
		round:SetAttribute("Surge", now())
		local machine = machines.POWER
		if machine then
			Hazards.burn("Surge", machine.floor, "POWER")
		end
	elseif name == "DISH" then
		-- Nobody can tell where EON goes next.
		round:SetAttribute("Grounded", math.max((round:GetAttribute("Grounded") or 0) :: number, now() + DISH_SECONDS))
	else
		round:SetAttribute("Bang", now())
		Hazards.burn("Blast", Vector3.new(at.X, 0, GARAGE_Z - 4))
	end
end

function Hazards.count(): number
	return #live
end

function Hazards.start(new: Rules, first: number)
	rules = new
	lastStep = os.clock()
	lastKind = nil
	nextAt = now() + first
end

-- The first one, which is what the round is about.
function Hazards.open()
	local current = rules
	if current then
		begin(pickFavourite(current.favourite) or KINDS[random:NextInteger(1, #KINDS)])
		nextAt = now() + current.gap
	end
end

-- Not another one for this many seconds.
function Hazards.rest(seconds: number)
	if nextAt < math.huge then
		nextAt = math.max(nextAt, now() + seconds)
	end
end

-- No more new ones. What is burning goes on burning.
function Hazards.hold()
	nextAt = math.huge
end

function Hazards.step()
	local current = rules
	local clock = os.clock()
	local dt = math.min(clock - lastStep, 0.5)
	lastStep = clock
	if not current then
		return
	end
	for player, tool in tools do
		if tool.spraying then
			if #flames + #sources > 0 then
				Credits.add(player, "Foam", dt)
			end
			tool.charge -= dt * (if Upgrades.has("Foam") then 0.5 else 1)
			local left = math.round(math.max(0, tool.charge / CHARGE_SECONDS) * 20) / 20
			player:SetAttribute("Charge", left)
			player:SetAttribute("Can", left)
			if tool.charge <= 0 then
				putAway(player)
			end
		end
	end
	local isChanged = false
	for _, item in table.clone(live) do
		if item.step(dt) then
			local at = table.find(live, item)
			if at then
				table.remove(live, at)
			end
			item.finish()
			-- Finishing can end the round, and with it these rules.
			if rules and rules.onClear then
				rules.onClear(item.kind)
			end
			isChanged = true
		end
		if rules ~= current then
			return
		end
	end
	local wanted = if RunService:IsStudio() then Workspace:GetAttribute("Hazard") else nil
	if wanted then
		Workspace:SetAttribute("Hazard", nil)
		if wanted == "Hold" then
			Hazards.hold()
		else
			begin(wanted :: Kind)
		end
	end
	if now() >= nextAt and #live < current.atOnce then
		local kind = choose()
		if kind then
			begin(kind)
		end
		nextAt = now() + current.gap * random:NextNumber(0.8, 1.2)
	end
	if isChanged or clock - sharedAt > 0.4 and #live > 0 then
		publish()
	end
end

function Hazards.stop()
	rules = nil
	local list = table.clone(live)
	table.clear(live)
	for _, item in list do
		item.finish()
	end
	for _, source in table.clone(sources) do
		endSource(source)
	end
	for _, flame in table.clone(flames) do
		putOut(flame)
	end
	for _, player in Players:GetPlayers() do
		putAway(player)
	end
	publish()
end

function Hazards.build(room: Model, newRound: Instance)
	round = newRound
	folder = Instance.new("Folder")
	folder.Name = "Hazards"
	folder.Parent = room
	floorRay.FilterDescendantsInstances = { folder }

	-- What a lost strike or a surge can set fire to: the machine at each console,
	-- and the floor in front of it.
	local Base = if (Config :: any).BiggerBase then require(ReplicatedStorage.Shared:FindFirstChild("Base") :: any) :: any else nil
	for _, marker in (room:FindFirstChild("Consoles") :: Instance):GetChildren() do
		if marker:IsA("BasePart") and FireCauses.canBurn(marker.Name) then
			local at = marker.Position
			local inward = (Vector3.new(0, 0, -4) - at) * Vector3.new(1, 0, 1)
			local spot = Base and Base.Burns[marker.Name]
			machines[marker.Name] = {
				at = at,
				floor = if spot then spot.at else Vector3.new(at.X, 0, at.Z) + inward.Unit * 3.4,
			}
		end
	end
	-- What a lost strike did (Crisis.luau).
	round:GetAttributeChangedSignal("Struck"):Connect(function()
		if (round:GetAttribute("Hunt") or "") ~= "" then
			return -- on a hunting day only a bomb starts one (Hunt.luau)
		end
		local ok, struck = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Struck") or "") :: string)
		end)
		if not ok or type(struck) ~= "table" then
			return
		end
		local cause = FireCauses.ofStrike(tostring(struck.kind))
		local machine = machines[tostring(struck.site)]
		if cause and machine then
			Hazards.burn(cause, machine.floor, tostring(struck.site))
		end
	end)

	for _, at in STANDS do
		local stand = Instance.new("Model")
		stand.Name = "ExtinguisherStand"
		if not Props.place("ExtinguisherBracket", stand, at * CFrame.new(0, -3.6, 0.65)) then
		part(stand, "Plate", Vector3.new(1.9, 3.4, 0.2), at * CFrame.new(0, 0.1, 0.55), Color3.fromRGB(196, 190, 172), Enum.Material.SmoothPlastic)
		part(stand, "Bracket", Vector3.new(1.1, 0.2, 0.9), at * CFrame.new(0, -0.95, 0.1), BLACK)
		end
		local can = buildCan(stand, at)
		stand.Parent = room
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Take it"
		prompt.ObjectText = "EXTINGUISHER"
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.Parent = can.PrimaryPart
		prompt.Triggered:Connect(function(player: Player)
			-- Not with both hands full.
			if player:GetAttribute("Burden") then
				return
			end
			-- A fresh one for anybody whose own is running low.
			putAway(player)
			take(player)
		end)
	end

	push = Instance.new("RemoteEvent")
	push.Name = "HazardPush"
	push.Parent = round
	local remote = Instance.new("RemoteEvent")
	remote.Name = "HazardAction"
	remote.Parent = round
	remote.OnServerEvent:Connect(function(player: Player, action: unknown, value: unknown)
		if action == "Spray" then
			-- Letting go always counts.
			local clock = os.clock()
			if value ~= true then
				setSpray(player, false)
			elseif clock - (lastSpray[player] or 0) >= SPRAY_GAP then
				lastSpray[player] = clock
				setSpray(player, true)
			end
		elseif action == "PutBack" then
			putAway(player)
		elseif action == "TakeOut" then
			takeOut(player)
		end
	end)
	MoreHazards.build(room, {
		folder = folder,
		round = round,
		push = function(player: Player, from: Vector3, strength: number)
			push:FireClient(player, from, strength)
			Moves.hit(player, from, strength)
		end,
		rootOf = rootOf,
		damage = function(amount: number, kind: string)
			if rules then
				rules.onDamage(amount, kind)
			end
		end,
		isOn = function()
			return rules ~= nil
		end,
	})
	Drones.build({
		folder = folder,
		round = round,
		make = makeDrone,
		drop = dropDrone,
		aimed = function(drone, onHit, weak)
			Sidearm.track(drone.model, drone.body, onHit, { weak = weak, takesBlow = true })
		end,
		lost = function(drone)
			Sidearm.drop(drone.model)
		end,
		push = function(from, player, strength)
			push:FireClient(player, from, strength)
			Moves.hit(player, from, strength)
		end,
		rootOf = rootOf,
		damage = function(amount, kind)
			if rules then
				rules.onDamage(amount, kind)
			end
		end,
		isOn = function()
			return rules ~= nil
		end,
		oneShot = function()
			return Upgrades.has("Shock")
		end,
		struck = bombed,
		isEasy = function()
			return rules ~= nil and rules.isEasy == true
		end,
		reward = function(player, amount)
			Credits.add(player, "Swat", amount)
		end,
	})
	local function watch(player: Player)
		player.CharacterRemoving:Connect(function()
			putAway(player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		tools[player] = nil
		lastSpray[player] = nil
	end)
	round:SetAttribute("Bang", 0)
	round:SetAttribute("Surge", 0)
	publish()
end

return Hazards
