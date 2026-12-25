--!strict
-- The depot, as a mission: a convoy to run down (shared/Hideouts.luau, CONVOY). The
-- machine is shut up in a trailer that waits beyond the train with two trucks. It rolls
-- as soon as somebody is over the river, round and round the yard. A car rams its
-- wheels, or whoever sits beside the driver shoots them. Without them it rolls on to one
-- of two stands, its side falls open, and from there it is a machine like any other.
--
-- Everything moves on the server. Each vehicle is one welded body that is pulled along
-- the road like a drone is (AlignPosition), so it goes smoothly on every screen. What
-- counts is where the rules say it is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Hideouts = require(ReplicatedStorage.Shared.Hideouts)
local NestRules = require(ReplicatedStorage.Shared.NestRules)
local Credits = require(script.Parent.Credits)
local Mission = require(script.Parent.Mission)
local Nest = require(script.Parent.Nest)
local Raid = require(script.Parent.Raid)
local Props = require(script.Parent.Props)
local Sidearm = require(script.Parent.Sidearm)

type Body = { model: Model, root: Part, align: AlignPosition, level: AlignOrientation }
type Wheel = { model: Model, hub: Part, x: number, side: number, hits: number, isGone: boolean }
type Truck = { body: Body, offset: number, hits: number, isGone: boolean, nextAt: number }

local RULES = Hideouts.CONVOY
local STEEL = Color3.fromRGB(74, 80, 86)
local PLATE = Color3.fromRGB(58, 64, 62)
local DARK = Color3.fromRGB(30, 32, 36)
local TYRE = Color3.fromRGB(24, 25, 27)
local CONCRETE = Color3.fromRGB(112, 114, 116)
local RED = Color3.fromRGB(255, 50, 30)
local SHADE = Color3.fromRGB(138, 146, 150) -- over the army's green: EON's are darker
local TALL = 13.2 -- of the trailer: the racks stand up in it
local WHEELS = { -9.6, 4.6 } -- where the axles are
local LEAD_SECONDS = 1 / 14 -- how far behind its place a body runs
-- The model of a truck looks to -Z. A convoy drives along x.
local AHEAD = CFrame.Angles(0, -math.pi / 2, 0)

local Convoy = {}

-- Walls to hide behind at both stands. Always there, once, with the ground.
function Convoy.build(parent: Instance)
	for _, stand in Hideouts.STANDS do
		for _, cover in stand.place.covers do
			local at = NestRules.coverFrame(cover)
			local block = Mission.solid(Mission.part(parent, "StandCover", Vector3.new(cover.wide, cover.tall, cover.deep), at, CONCRETE, Enum.Material.Concrete))
			block.CastShadow = true
			Mission.part(parent, "StandFoot", Vector3.new(cover.wide, 0.7, cover.deep + 0.8), at * CFrame.new(0, 0.35 - cover.tall / 2, 0), DARK, Enum.Material.Concrete)
		end
	end
end

-- MAKING ONE ----------------------------------------------------------------------

local function newBody(parent: Instance, name: string, at: CFrame, weight: Vector3): Body
	local model = Instance.new("Model")
	model.Name = name
	local root = Mission.part(model, "Root", weight, at * CFrame.new(0, 2, 0), DARK)
	root.Transparency = 1
	root.CustomPhysicalProperties = PhysicalProperties.new(20, 0.3, 0)
	model.PrimaryPart = root
	local hold = Instance.new("Attachment")
	hold.Parent = root
	local align = Instance.new("AlignPosition")
	align.Mode = Enum.PositionAlignmentMode.OneAttachment
	align.Attachment0 = hold
	align.ApplyAtCenterOfMass = true
	align.MaxForce = 1e9
	align.MaxVelocity = 90
	align.Responsiveness = 60
	align.Position = root.Position
	align.Parent = root
	local level = Instance.new("AlignOrientation")
	level.Mode = Enum.OrientationAlignmentMode.OneAttachment
	level.Attachment0 = hold
	level.MaxTorque = 1e9
	level.Responsiveness = 40
	level.CFrame = root.CFrame
	level.Parent = root
	model.Parent = parent
	return { model = model, root = root, align = align, level = level }
end

-- Everything in it holds on to its root.
local function weld(body: Body, items: { Instance })
	for _, item in items do
		if item:IsA("BasePart") and item ~= body.root then
			item.Massless = true
			item.Anchored = false
			local joint = Instance.new("WeldConstraint")
			joint.Part0 = body.root
			joint.Part1 = item
			joint.Parent = item
		end
	end
end

local function letRoll(body: Body)
	if body.root.Anchored then
		body.root.Anchored = false
		if body.root:CanSetNetworkOwnership() then
			body.root:SetNetworkOwner(nil)
		end
	end
end

local function follow(body: Body, frame: CFrame, speed: number)
	-- A little ahead of its place, or it would always be a little behind.
	body.align.Position = (frame * CFrame.new(speed * LEAD_SECONDS, 2, 0)).Position
	body.level.CFrame = frame.Rotation
end

local function truckOn(body: Body, at: CFrame, hasCanvas: boolean): Model?
	local prop = Props.place("ArmyTruck", body.model, at * AHEAD, RED)
	local hull = Mission.solid(Mission.part(body.model, "Hull", Vector3.new(17.6, 5.4, 7.4), at * CFrame.new(0, 3.9, 0), PLATE))
	if prop then
		hull.Transparency = 1
		hull:SetAttribute("Modelled", true)
		local canvas = Props.layer(prop, "Canvas")
		if canvas and not hasCanvas then
			canvas:Destroy()
		end
		for _, mesh in prop:GetChildren() do
			if mesh:FindFirstChildOfClass("SurfaceAppearance") then
				Props.paint(mesh :: BasePart, SHADE)
			end
		end
	end
	return prop
end

-- The baked trailer (assets/vehicles). Its meshes go in with the blocks and under their
-- names, so what comes off comes off. What you can bump into stays, unseen.
local TRAILER = { TrailerBody = "Frame", TrailerRoof = "Roof", TrailerSide = "SideRib" }
local BLOCKS = { Deck = true, Roof = true, Rib = true, SideRib = true, SideSlit = true, Slit = true, Beacon = true }
local function wearTrailer(model: Model, at: CFrame, front: number)
	if not (Props.has("TrailerBody") and Props.has("TrailerRoof") and Props.has("TrailerSide")) then
		return
	end
	for _, block in model:GetChildren() do
		if BLOCKS[block.Name] then
			block:Destroy()
		elseif block:IsA("BasePart") then
			block.Transparency = 1
			block.CastShadow = false
			block:SetAttribute("Modelled", true)
		end
	end
	for name, called in TRAILER do
		local prop = Props.place(name, model, at * AHEAD) :: Model
		for _, mesh in prop:GetChildren() do
			mesh.Name = called
			mesh.Parent = model
		end
		prop:Destroy()
	end
	local beacon = Mission.part(model, "Beacon", Vector3.new(1, 0.5, 1), at * CFrame.new(front - 2, TALL + 0.55, 0.5), RED)
	beacon.Transparency = 1
	Mission.light(beacon, RED, 45, 3)
end

function Convoy.start(strike: Mission.Strike): Mission.Mission
	local convoy: Hideouts.Convoy
	local hauler: Body
	local side: Part
	local hull: Part
	local wheels: { Wheel } = {}
	local trucks: { Truck } = {}
	local folder: Folder
	local ramAt, downed, sentAt = 0, 0, 0
	local crew = strike.crew()
	local isMoved = false -- the machine stands at its stand
	local walkers: Raid.Pack? = nil -- off the hauler, once it stands (Raid.luau)
	local function sendOff()
		if walkers then
			walkers.clear()
			walkers = nil
		end
	end

	local function frameAt(offset: number): CFrame
		return Hideouts.onRoad(convoy, convoy.along + offset)
	end

	-- THE HAULER, in the machine's own space: it drives to x, and looks to -z
	local function buildHauler()
		local at = frameAt(0)
		hauler = newBody(folder, "Hauler", at, Vector3.new(20, 2, 6))
		local model = hauler.model
		local back, front = RULES.BACK, RULES.FRONT
		local long, middle = front - back, (front + back) / 2
		-- The deck, and a box round the racks. The side that looks in falls open.
		Mission.part(model, "Deck", Vector3.new(long, 0.8, 7), at * CFrame.new(middle, 0.9, 1.1), DARK, Enum.Material.DiamondPlate)
		Mission.part(model, "BackWall", Vector3.new(long, TALL - 1.2, 0.5), at * CFrame.new(middle, TALL / 2 + 0.6, 4.3), PLATE)
		Mission.part(model, "Roof", Vector3.new(long, 0.5, 8), at * CFrame.new(middle, TALL, 0.55), STEEL)
		for _, x in { back + 0.25, front - 0.25 } do
			Mission.part(model, "EndWall", Vector3.new(0.5, TALL - 1.2, 7.6), at * CFrame.new(x, TALL / 2 + 0.6, 0.5), PLATE)
		end
		side = Mission.part(model, "Side", Vector3.new(long - 0.6, TALL - 1.5, 0.4), at * CFrame.new(middle, TALL / 2 + 0.6, -3.4), PLATE)
		for index = 0, 7 do
			local x = back + 1.2 + index * (long - 2.4) / 7
			Mission.part(model, "Rib", Vector3.new(0.5, TALL - 1.6, 0.4), at * CFrame.new(x, TALL / 2 + 0.6, 4.7), STEEL)
			Mission.part(model, "SideRib", Vector3.new(0.5, TALL - 1.6, 0.3), at * CFrame.new(x, TALL / 2 + 0.6, -3.7), STEEL)
		end
		-- What is in there shows through a slit on both sides.
		Mission.part(model, "SideSlit", Vector3.new(long - 4, 0.35, 0.2), at * CFrame.new(middle, 9.4, -3.85), RED, Enum.Material.Neon)
		Mission.part(model, "Slit", Vector3.new(long - 4, 0.35, 0.2), at * CFrame.new(middle, 9.4, 4.9), RED, Enum.Material.Neon)
		local beacon = Mission.part(model, "Beacon", Vector3.new(1.4, 0.9, 1.4), at * CFrame.new(front - 2, TALL + 0.7, 0.5), RED, Enum.Material.Neon)
		Mission.light(beacon, RED, 45, 3)
		-- One big box is what a car runs into.
		hull = Mission.solid(Mission.part(model, "Hull", Vector3.new(long, TALL - 0.6, 7.6), at * CFrame.new(middle, TALL / 2 + 0.3, 0.5), DARK))
		hull.Transparency = 1
		hull:SetAttribute("Modelled", true)
		wearTrailer(model, at, front)
		truckOn(hauler, at * CFrame.new(front + 7, 0, 0.5), false)
		weld(hauler, model:GetDescendants())

		for _, x in WHEELS do
			for _, z in { -1, 1 } do
				-- Something to shoot at has to be a model of its own.
				local wheel = Instance.new("Model")
				wheel.Name = "Wheel"
				local place = at * CFrame.new(x, 1.7, 0.5 + z * 3.9) * CFrame.Angles(0, math.rad(90), 0)
				local list: { Instance } = {}
				for _, shift in { -1.9, 1.9 } do
					local tyre = Mission.part(wheel, "Tyre", Vector3.new(1.5, 3.4, 3.4), place * CFrame.new(0, 0, shift), TYRE, Enum.Material.SmoothPlastic)
					tyre.Shape = Enum.PartType.Cylinder
					table.insert(list, tyre)
				end
				local hub = Mission.part(wheel, "Body", Vector3.new(1.9, 1.5, 1.5), place, RED, Enum.Material.Neon)
				hub.Shape = Enum.PartType.Cylinder
				table.insert(list, hub)
				-- Real tyres round the red hub, which stays what there is to shoot at.
				for _, tyre in if Props.has("TruckWheel") and Props.has("TrailerBody") then table.clone(list) else {} do
					if tyre == hub then
						continue
					end
					local block = tyre :: BasePart
					local prop = Props.place("TruckWheel", wheel, block.CFrame * CFrame.Angles(0, if z > 0 then math.pi else 0, 0)) :: Model
					for _, mesh in prop:GetChildren() do
						if mesh:IsA("BasePart") then
							mesh.Size = Vector3.new(1.5, 3.4, 3.4)
							table.insert(list, mesh)
						end
					end
					block.Transparency = 1
					block.CastShadow = false
				end
				wheel.PrimaryPart = hub
				wheel.Parent = strike.swarm
				weld(hauler, list)
				table.insert(wheels, { model = wheel, hub = hub, x = x, side = z, hits = 0, isGone = false })
			end
		end
	end

	local function buildTruck(offset: number)
		local at = frameAt(offset)
		local body = newBody(strike.swarm, "ConvoyTruck", at, Vector3.new(14, 2, 6))
		truckOn(body, at, true)
		-- What steers it: a mast behind the cab with a slit that looks ahead and back.
		Mission.part(body.model, "SensorMast", Vector3.new(0.5, 2.2, 0.5), at * CFrame.new(2.6, 8.4, 0), DARK)
		Mission.part(body.model, "Sensor", Vector3.new(1.5, 1, 3), at * CFrame.new(2.6, 9.7, 0), STEEL)
		local eye = Mission.part(body.model, "SensorSlit", Vector3.new(1.6, 0.22, 2.4), at * CFrame.new(2.6, 9.75, 0), RED, Enum.Material.Neon)
		Mission.light(eye, RED, 22, 1.4)
		if Props.place("SensorMast", body.model, at * AHEAD) then
			for _, block in body.model:GetChildren() do
				if block:IsA("BasePart") and string.sub(block.Name, 1, 6) == "Sensor" then
					block.Transparency = 1
					block.CastShadow = false
				end
			end
		end
		weld(body, body.model:GetDescendants())
		table.insert(trucks, { body = body, offset = offset, hits = 0, isGone = false, nextAt = 0 })
	end

	-- IT LOSES THINGS ----------------------------------------------------------------

	local function left(): number
		return if convoy.stage == "Parked" or convoy.stage == "Rolling" then convoy.wheels - convoy.lost else 0
	end

	local function loseWheel(wheel: Wheel)
		if wheel.isGone or convoy.stage ~= "Rolling" then
			return
		end
		wheel.isGone = true
		Sidearm.drop(wheel.model)
		wheel.hub.Color = DARK
		wheel.hub.Material = Enum.Material.Metal
		wheel.model:SetAttribute("Hits", 2)
		Mission.sparks(wheel.hub, 1.2)
		Mission.smoke(wheel.hub)
		strike.tell("Wheel", wheel.hub.Position)
		if Hideouts.breakWheel(convoy) then
			for _, other in wheels do
				Sidearm.drop(other.model)
			end
			strike.callOff()
			strike.say("It is going down. Stay with it.", "Good")
		end
	end

	local function loseTruck(truck: Truck)
		if truck.isGone then
			return
		end
		truck.isGone = true
		Sidearm.drop(truck.body.model)
		Mission.sparks(truck.body.root, 1.2)
		Mission.smoke(truck.body.root)
		strike.tell("Wheel", truck.body.root.Position)
		-- Off the road, and out of the way of everybody else.
		local frame = truck.body.root.CFrame
		truck.body.align.Position = (frame * CFrame.new(22, 0, 26)).Position
		truck.body.align.MaxVelocity = 30
		for _, item in truck.body.model:GetDescendants() do
			if item:IsA("BasePart") then
				item.CanCollide = false
				item.CanQuery = false
			elseif item:IsA("PointLight") then
				item.Enabled = false
			end
		end
		task.delay(6, function()
			truck.body.model:Destroy()
		end)
	end

	local function arm()
		for _, wheel in wheels do
			Sidearm.track(wheel.model, wheel.hub, function(player: Player)
				if wheel.isGone then
					return
				end
				Credits.add(player, "Swat", 1)
				wheel.hits += 1
				wheel.model:SetAttribute("Hits", wheel.hits / RULES.HITS)
				wheel.model:SetAttribute("Health", 1 - wheel.hits / RULES.HITS)
				if wheel.hits >= RULES.HITS then
					loseWheel(wheel)
				end
			end)
		end
		for _, truck in trucks do
			Sidearm.track(truck.body.model, truck.body.root, function(player: Player)
				Credits.add(player, "Swat", 1)
				truck.hits += 1
				truck.body.model:SetAttribute("Health", 1 - truck.hits / RULES.TRUCK_HITS)
				if truck.hits >= RULES.TRUCK_HITS then
					loseTruck(truck)
				end
			end)
		end
	end

	local function stopAll()
		for _, wheel in wheels do
			Sidearm.drop(wheel.model)
			wheel.model:Destroy()
		end
		for _, truck in trucks do
			Sidearm.drop(truck.body.model)
			truck.body.model:Destroy()
		end
		table.clear(wheels)
		table.clear(trucks)
		folder:Destroy()
	end

	local function ready()
		folder = Instance.new("Folder")
		folder.Name = "Convoy"
		folder.Parent = strike.folder
		convoy = Hideouts.newConvoy(crew, strike.level)
		downed, ramAt, sentAt = 0, 0, 0
		buildHauler()
		buildTruck(RULES.LEAD)
		buildTruck(RULES.TAIL)
	end

	local function settleBody(body: Body, offset: number)
		body.root.Anchored = true
		body.root.CFrame = frameAt(offset) * CFrame.new(0, 2, 0)
	end

	-- It stands: the side falls open, and the machine is in there.
	local function open()
		local frame = frameAt(0)
		-- The side comes off first, where it is.
		local loose: { { part: BasePart, from: CFrame } } = {}
		for _, item in hauler.model:GetChildren() do
			if item:IsA("BasePart") and (item == side or item.Name == "SideRib" or item.Name == "SideSlit") then
				local from = hauler.root.CFrame:ToObjectSpace(item.CFrame)
				table.insert(loose, { part = item, from = CFrame.new(0, 2, 0) * from })
				local joint = item:FindFirstChildOfClass("WeldConstraint")
				if joint then
					joint:Destroy()
				end
				item.Anchored = true
			elseif item.Name == "Roof" or item.Name == "Beacon" or (item.Name == "Hull" and item == hull) then
				item:Destroy() -- the eye comes up through it
			elseif item:IsA("BasePart") and (item.Name == "BackWall" or item.Name == "EndWall") then
				Mission.solid(item)
			end
		end
		settleBody(hauler, 0)
		for _, truck in trucks do
			if not truck.isGone then
				Sidearm.drop(truck.body.model)
				settleBody(truck.body, truck.offset)
			end
		end
		-- Down round its lower edge, flat on the ground before the racks.
		local hinge = CFrame.new(0, 1.2, -3.4)
		for _, piece in loose do
			piece.part.CFrame = frame * piece.from
			local goal = frame * CFrame.new(0, 0.2, -3.4) * CFrame.Angles(math.rad(-90), 0, 0) * hinge:Inverse() * piece.from
			TweenService:Create(piece.part, TweenInfo.new(0.9, Enum.EasingStyle.Bounce), { CFrame = goal }):Play()
		end
		-- Its engine is off.
		hauler.root:RemoveTag("ConvoyEngine")
		isMoved = true
		strike.callOff()
		strike.move(Hideouts.STANDS[convoy.stand].place)
		Nest.send(strike.nest(), math.max(1, strike.guards() - downed), 0.6)
		Nest.wake(strike.nest())
		walkers = Raid.hunt(strike.swarm, strike.nest().frame, strike.level, crew)
		strike.tell("Opens", frame.Position)
		strike.say("It is open. Get to the machine.", "Good")
	end

	-- THE CHASE -------------------------------------------------------------------------

	local function ram(frame: CFrame)
		local clock = os.clock()
		local car = strike.car()
		if clock - ramAt < RULES.RAM_GAP or car.Anchored then
			return
		end
		local at, fast = car.Position, car.AssemblyLinearVelocity
		local function hits(offset: number, back: number, front: number): boolean
			local here = if offset == 0 then frame else frameAt(offset)
			return Hideouts.isRam(here, back, front, here.RightVector * convoy.speed, at, fast)
		end
		for _, truck in trucks do
			if not truck.isGone and hits(truck.offset, -9, 9) then
				ramAt = clock
				strike.tell("Ram", at)
				strike.near()
				loseTruck(truck)
				return
			end
		end
		if hits(0, RULES.BACK, RULES.CAB) then
			ramAt = clock
			strike.tell("Ram", at)
			strike.near()
			-- The nearest wheel there still is.
			local here = frame:PointToObjectSpace(at)
			local best: Wheel?, least = nil, math.huge
			for _, wheel in wheels do
				local away = math.abs(wheel.x - here.X) + (if wheel.side * here.Z > 0 then 0 else 30)
				if not wheel.isGone and away < least then
					best, least = wheel, away
				end
			end
			if best then
				loseWheel(best)
			end
		end
	end

	local function harass(clock: number)
		local car = strike.car()
		local away = (car.Position - hauler.root.Position).Magnitude
		local lead, tail = trucks[1], trucks[2]
		if not lead.isGone and away < 260 then
			local most = RULES.DRONES + (if crew >= 3 then 1 else 0)
			if sentAt == 0 or (clock - sentAt >= RULES.SENDS and strike.chasers() < most) then
				for _ = 1, if sentAt == 0 then math.min(most, math.max(1, strike.guards() - 1)) else 1 do
					strike.chase()
				end
				sentAt = clock
			end
		end
		if not tail.isGone and away < 120 and clock >= tail.nextAt then
			tail.nextAt = clock + RULES.CHARGE
			-- Out of the back, now left and now right.
			strike.charge((frameAt(tail.offset - 15) * CFrame.new(0, 0, 4 * math.sin(clock * 7))).Position)
		end
	end

	ready()

	local mission: Mission.Mission
	mission = {
		leave = function()
			if convoy.stage == "Stopped" then
				Nest.send(strike.nest(), strike.guards(), 0)
			elseif convoy.stage == "Parked" then
				local now = strike.crew()
				if now ~= crew then
					crew = now
					convoy.wheels = Hideouts.newConvoy(crew, strike.level).wheels
				end
			end
		end,
		step = function(dt: number, now: Mission.Now)
			local clock = os.clock()
			if convoy.stage == "Stopped" then
				if now.isThere then
					Nest.wake(strike.nest())
				end
				if walkers then
					walkers.step(dt, now.people)
				end
				return
			elseif convoy.stage == "Gone" then
				return
			end
			if now.isThere and convoy.stage == "Parked" then
				Hideouts.hear(convoy)
				arm()
				letRoll(hauler)
				for _, truck in trucks do
					letRoll(truck.body)
				end
				hauler.root:AddTag("ConvoyEngine")
				strike.tell("Engines", hauler.root.Position)
			end
			if convoy.stage == "Parked" then
				return
			end
			local event = Hideouts.stepConvoy(convoy, dt)
			local frame = frameAt(0)
			if event == "Stops" then
				open()
				return
			elseif event == "Gone" then
				strike.say("It is over the hills. Gone.", "Bad")
				strike.gone()
				return
			elseif event == "Warns" then
				strike.say("It is making for the hills. Stop it now.", "Bad")
			end
			follow(hauler, frame, convoy.speed)
			for _, truck in trucks do
				if not truck.isGone then
					follow(truck.body, frameAt(truck.offset), convoy.speed)
				end
			end
			if convoy.stage == "Rolling" and convoy.speed > 0 then
				ram(frame)
				if convoy.stage == "Rolling" then
					harass(clock)
				end
			end
		end,
		mayPull = function()
			return convoy.stage == "Stopped" and (walkers == nil or walkers.count() == 0)
		end,
		called = function()
			return false
		end,
		posted = function() end, -- its waves and its drones ask `guards`
		isQuiet = function()
			return false
		end,
		pulled = function(count: number)
			if count < strike.allowed() then
				Nest.send(strike.nest(), if strike.crew() >= 3 then 2 else 1, NestRules.MORE_AFTER)
			end
		end,
		cut = function()
			if walkers then
				walkers.due = 0
			end
		end,
		headStart = function()
			return 0
		end,
		downed = function()
			downed += 1
		end,
		help = function()
			return walkers ~= nil and walkers.dropOne()
		end,
		wake = function()
			if convoy.stage == "Stopped" then
				return false
			end
			if convoy.stage == "Rolling" then
				strike.chase()
			end
			return true
		end,
		calm = function()
			-- What has been stopped stays where it is.
			sendOff()
			if not isMoved then
				stopAll()
				ready()
			end
		end,
		view = function(): Hideouts.View
			local at = hauler.root.Position
			return {
				kind = "Convoy",
				step = convoy.stage,
				n = left(),
				at = if convoy.stage == "Stopped" then nil else { x = math.round(at.X), y = math.round(at.Y), z = math.round(at.Z) },
			}
		end,
		close = function()
			sendOff()
			stopAll()
		end,
	}
	return mission
end

return Convoy
