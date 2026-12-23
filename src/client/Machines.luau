--!strict
-- Brings the machinery at POWER, WATER and SILOS to life (built in
-- server/SystemsDecor.luau). It shows how each system is doing: calm, under a
-- strike, shut down by the crew, or taken by EON. Only for looks: every client
-- works it out from the round, and nothing is sent.
--
-- No light here goes on and off more than three times a second.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TICK = 1 / 20
local FAR = 160 -- studs from the room; nobody out there can see in

local OFF = Color3.fromRGB(26, 26, 30)
local AMBER = Color3.fromRGB(255, 150, 40)
local HOT = Color3.fromRGB(255, 215, 130)
local RED = Color3.fromRGB(255, 28, 14)
local COPPER = Color3.fromRGB(196, 112, 56)
local TEAL = Color3.fromRGB(20, 165, 160)
local FOAM = Color3.fromRGB(70, 215, 210)
local STILL = Color3.fromRGB(14, 84, 88)
local BLOOD = Color3.fromRGB(125, 8, 6)
local LAMP_OFF = Color3.fromRGB(72, 24, 22)
local LOCKED = Color3.fromRGB(235, 170, 30)
local STEEL = Color3.fromRGB(150, 158, 168)
local PIT_OFF = Color3.fromRGB(48, 55, 70)

local SMOKE = "rbxasset://textures/particles/smoke_main.dds" -- ships with Roblox

-- "Cut" is the crew's own doing: the load shed, the main shut, the links cut.
type Mode = "Calm" | "Strike" | "Cut" | "Taken"
type Update = (mode: Mode, clock: number, dt: number, isReduced: boolean) -> ()
type Machine = { name: string, price: string, update: Update }

local Machines = {}

local started = false

-- The part's last colour, so nothing is written twice.
local shown: { [BasePart]: Color3 } = {}

local function tint(part: BasePart, color: Color3, isLit: boolean)
	local material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
	if part.Material ~= material then
		part.Material = material
	end
	local last = shown[part]
	if last and math.abs(last.R - color.R) + math.abs(last.G - color.G) + math.abs(last.B - color.B) < 0.01 then
		return
	end
	shown[part] = color
	part.Color = color
end

local function shine(light: PointLight, color: Color3, brightness: number)
	light.Color = color
	light.Brightness = brightness
end

-- Moves part of the way to the goal, the same at any frame rate.
local function ease(from: number, goal: number, speed: number, dt: number): number
	return goal + (from - goal) * math.exp(-speed * dt)
end

local function named(model: Instance, name: string): { BasePart }
	local list: { BasePart } = {}
	for _, item in model:GetDescendants() do
		if item.Name == name and item:IsA("BasePart") then
			table.insert(list, item)
		end
	end
	return list
end

local function lightOf(model: Instance): PointLight
	return model:FindFirstChild("SystemLight", true) :: PointLight
end

local function attach(part: BasePart, at: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Parent = part
	a.WorldCFrame = CFrame.new(at) -- upright, however the part lies
	return a
end

local function emitter(color: Color3, rate: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Rate = rate
	e.Enabled = false
	e.EmissionDirection = Enum.NormalId.Top
	return e
end

local function sparks(parent: Instance): ParticleEmitter
	local e = emitter(HOT, 30)
	e.Size = NumberSequence.new(0.35, 0)
	e.Speed = NumberRange.new(6, 16)
	e.Lifetime = NumberRange.new(0.3, 0.8)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -40, 0)
	e.LightEmission = 1
	e.Parent = parent
	return e
end

local function spray(parent: Instance): ParticleEmitter
	local e = emitter(Color3.fromRGB(190, 245, 245), 40)
	e.Size = NumberSequence.new(0.2, 0.5)
	e.Transparency = NumberSequence.new(0.2, 1)
	e.Speed = NumberRange.new(6, 11)
	e.Lifetime = NumberRange.new(0.4, 0.8)
	e.SpreadAngle = Vector2.new(70, 70)
	e.Acceleration = Vector3.new(0, -30, 0)
	e.LightEmission = 0.3
	e.Parent = parent
	return e
end

local function smoke(parent: Instance, color: Color3, size: number, speed: number, life: number, rate: number): ParticleEmitter
	local e = emitter(color, rate)
	e.Texture = SMOKE
	e.Size = NumberSequence.new(size * 0.4, size)
	e.Transparency = NumberSequence.new(0.55, 1)
	e.Speed = NumberRange.new(speed * 0.7, speed)
	e.Lifetime = NumberRange.new(life * 0.7, life)
	e.SpreadAngle = Vector2.new(18, 18)
	e.RotSpeed = NumberRange.new(-30, 30)
	e.Rotation = NumberRange.new(0, 360)
	e.LightEmission = 0.15
	e.Parent = parent
	return e
end

local function beam(from: Attachment, to: Attachment, color: Color3, width0: number, width1: number): Beam
	local b = Instance.new("Beam")
	b.Attachment0 = from
	b.Attachment1 = to
	b.Color = ColorSequence.new(color)
	b.Width0 = width0
	b.Width1 = width1
	b.FaceCamera = true
	b.Segments = 1
	b.LightEmission = 1
	b.LightInfluence = 0
	b.Enabled = false
	b.Parent = from
	return b
end

-- Parts that move as one. Each is placed from where it began, so they never
-- drift apart.
local function rig(model: Model): (cframe: CFrame) -> ()
	local rest = model:GetPivot()
	local parts: { BasePart } = {}
	local offsets: { CFrame } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			table.insert(parts, item)
			table.insert(offsets, rest:ToObjectSpace(item.CFrame))
		end
	end
	local places: { CFrame } = table.create(#parts)
	return function(cframe: CFrame)
		for index, offset in offsets do
			places[index] = cframe * offset
		end
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local ARC_POINTS = 5
local ARC_GAP = 0.45 -- seconds between shapes

local function power(model: Instance): Update
	local cores = named(model, "Core")
	table.sort(cores, function(a, b)
		return (a:GetAttribute("Index") :: number) < (b:GetAttribute("Index") :: number)
	end)
	local bars = named(model, "Bus")
	local light = lightOf(model)

	local fires: { ParticleEmitter } = {}
	for _, core in cores do
		table.insert(fires, sparks(attach(core, core.Position + Vector3.new(0, 5, 0))))
	end

	-- A jagged line across each gap, above the monitors.
	type Arc = { points: { Attachment }, beams: { Beam }, from: Vector3, to: Vector3 }
	local arcs: { Arc } = {}
	for index = 1, #cores - 1 do
		local from = cores[index].Position + Vector3.new(0, 3.6, 0)
		local to = cores[index + 1].Position + Vector3.new(0, 3.6, 0)
		local points, beams = {}, {}
		for step = 1, ARC_POINTS do
			points[step] = attach(cores[index], from:Lerp(to, (step - 1) / (ARC_POINTS - 1)))
			if step > 1 then
				table.insert(beams, beam(points[step - 1], points[step], HOT, 0.28, 0.28))
			end
		end
		table.insert(arcs, { points = points, beams = beams, from = from, to = to })
	end

	local function bend(arc: Arc)
		for step, point in arc.points do
			local along = arc.from:Lerp(arc.to, (step - 1) / (ARC_POINTS - 1))
			local isEnd = step == 1 or step == ARC_POINTS
			local side = if isEnd then 0 else 0.5
			point.WorldPosition = along
				+ Vector3.new(math.random() * 2 - 1, 0, math.random() * 2 - 1) * side
				+ Vector3.new(0, (math.random() * 2 - 1) * (if isEnd then 0.8 else 1.1), 0)
		end
	end

	local lastMode: Mode? = nil
	local level = 0.6
	local arcAt, turn = 0, 0
	-- Each core stutters by itself when EON holds the power.
	local stutter = table.create(#cores, 0.8)
	local stutterAt = table.create(#cores, 0)

	return function(mode, clock, dt, isReduced)
		local isTaken, isStruck = mode == "Taken", mode == "Strike"
		if mode ~= lastMode then
			lastMode = mode
			arcAt = 0
			for _, fire in fires do
				fire.Enabled = isTaken or isStruck
				fire.Rate = if isTaken then 14 else 30
				fire.Color = ColorSequence.new(if isTaken then RED else HOT)
			end
			for _, bar in bars do
				if isTaken then
					tint(bar, RED, true)
				else
					tint(bar, COPPER, false)
					bar.Material = Enum.Material.Metal
				end
			end
			for _, arc in arcs do
				for _, b in arc.beams do
					b.Color = ColorSequence.new(if isTaken then RED else HOT)
					b.Enabled = isTaken
				end
			end
		end

		level = ease(level, if mode == "Cut" then 0 elseif isStruck then 1 else 0.6, 5, dt)
		if mode == "Cut" and level < 0.02 then
			level = 0
		end
		local color = if isTaken then RED elseif isStruck then HOT else AMBER
		local total = 0
		for index, core in cores do
			local own = level
			if isTaken then
				if isReduced then
					own = 0.8 + math.sin(clock * 1.5) * 0.12
				else
					if clock >= stutterAt[index] then
						stutterAt[index] = clock + 0.4 + math.random() * 0.4
						stutter[index] = 0.35 + math.random() * 0.65
					end
					own = stutter[index]
				end
			elseif isStruck and not isReduced then
				own = level - 0.12 + math.sin(clock * 8 + index) * 0.12
			elseif mode == "Calm" then
				own = level + math.sin(clock * 1.3 + index * 0.9) * 0.14
			end
			tint(core, OFF:Lerp(color, own), own > 0.04)
			total += own
		end
		shine(light, color, total / #cores * (if isTaken then 3 elseif isStruck then 2.6 else 1.8))

		if not (isTaken or isStruck) or clock < arcAt then
			return
		end
		arcAt = clock + (if isReduced then 1.5 else ARC_GAP)
		turn += 1
		for index, arc in arcs do
			bend(arc)
			if isStruck then
				-- One gap at a time, back and forth.
				local isOn = isReduced or (turn + index) % 2 == 0
				for _, b in arc.beams do
					b.Enabled = isOn
				end
			end
		end
	end
end

local function water(model: Instance): Update
	local column = named(model, "Water")[1]
	local inner = column:GetAttribute("Inner") :: number
	local width = column.Size.Y
	-- The foot of the column stays put. Its X axis points up.
	local foot = column.CFrame * CFrame.new(-column.Size.X / 2, 0, 0)
	local light = lightOf(model)

	local wheel = model:FindFirstChild("HandWheel") :: Model
	local wheelRest = wheel:GetPivot()
	local moveWheel = rig(wheel)
	local needles: { { part: BasePart, rest: CFrame } } = {}
	for _, part in named(model, "Needle") do
		table.insert(needles, { part = part, rest = part:GetPivot() })
	end

	local sprays: { ParticleEmitter } = {}
	for _, part in named(model, "Flange") do
		table.insert(sprays, spray(attach(part, part.Position)))
	end
	local up = foot.RightVector
	local lid = named(model, "DecorTankLid")[1]
	local steam = smoke(attach(lid, lid.Position + up * 0.5), Color3.fromRGB(225, 235, 235), 5, 7, 2.4, 6)
	-- Rides on top of the water.
	local surface = attach(column, column.Position + up * column.Size.X / 2)
	local bubbles = spray(surface)

	local lastMode: Mode? = nil
	local level, drawn = 0.5, -1
	local angle, wheelDrawn = 0, 0
	local dial = 0

	return function(mode, clock, dt, isReduced)
		local isTaken, isStruck, isCut = mode == "Taken", mode == "Strike", mode == "Cut"
		if mode ~= lastMode then
			if lastMode == "Taken" then
				angle %= math.pi * 2
			end
			lastMode = mode
			steam.Enabled = isTaken or isCut
			steam.Rate = if isTaken then 32 else 5
			steam.Color = ColorSequence.new(if isTaken then Color3.fromRGB(235, 150, 140) else Color3.fromRGB(225, 235, 235))
			for _, e in sprays do
				e.Enabled = isStruck
			end
			bubbles.Enabled = isTaken or isStruck
			bubbles.Rate = if isTaken then 60 else 25
			bubbles.Color = ColorSequence.new(if isTaken then Color3.fromRGB(255, 90, 60) else Color3.fromRGB(190, 245, 245))
		end

		level = ease(level, if isTaken then 0.86 elseif isStruck then 0.88 elseif isCut then 0.07 else 0.5, 1.4, dt)
		local bob = math.sin(clock * 1.1) * 0.012
		if (isTaken or isStruck) and not isReduced then
			bob = math.sin(clock * 13) * 0.008 + math.sin(clock * 21) * 0.007
		end
		local now = level + bob
		if math.abs(now - drawn) > 0.0015 then
			drawn = now
			local height = math.max(0.2, now * inner)
			column.Size = Vector3.new(height, width, width)
			column.CFrame = foot * CFrame.new(height / 2, 0, 0)
			surface.WorldPosition = foot.Position + up * height
		end

		local color = if isTaken then BLOOD elseif isStruck then FOAM elseif isCut then STILL else TEAL
		local last = shown[column] or TEAL
		tint(column, last:Lerp(color, 1 - math.exp(-4 * dt)), true)
		shine(light, if isTaken then RED else color, if isTaken then 2.6 elseif isStruck then 2 elseif isCut then 0.4 else 1.2)

		-- High pressure is to the right on the dials.
		local goal = math.sin(clock * 0.7) * 0.08
		if isTaken then
			goal = math.sin(clock * (if isReduced then 0.6 else 2.4)) * 2.1
		elseif isStruck then
			goal = -1.9 + (if isReduced then 0 else math.sin(clock * 19) * 0.12)
		elseif isCut then
			goal = 2.1
		end
		local before = dial
		dial = ease(dial, goal, 7, dt)
		if math.abs(dial - before) > 0.002 then
			for _, needle in needles do
				needle.part:PivotTo(needle.rest * CFrame.Angles(0, 0, dial))
			end
		end

		-- The crew shuts the main with two turns. EON just spins it.
		if isTaken then
			angle += dt * (if isReduced then 0.8 else 4.5)
		else
			angle = ease(angle, if isCut then -math.pi * 4 else 0, 1.6, dt)
		end
		if math.abs(angle - wheelDrawn) > 0.004 then
			wheelDrawn = angle
			moveWheel(wheelRest * CFrame.Angles(0, 0, angle))
		end
	end
end

local function silos(model: Instance): Update
	type Jaw = { side: number, rest: CFrame, move: (CFrame) -> (), lamps: { BasePart }, beacon: BasePart, offset: CFrame, beams: { Beam } }
	local jaws: { Jaw } = {}
	for _, item in model:GetChildren() do
		if item.Name ~= "Jaw" or not item:IsA("Model") then
			continue
		end
		local rest = item:GetPivot()
		local beacon = named(item, "Beacon")[1]
		-- Two shafts of red light, front and back, that sweep the room.
		local beams: { Beam } = {}
		local middle = attach(beacon, beacon.Position)
		for way = -1, 1, 2 do
			local tip = attach(beacon, beacon.CFrame * Vector3.new(0, 0, way * 10))
			local shaft = beam(middle, tip, RED, 0.6, 5)
			shaft.Transparency = NumberSequence.new(0.35, 1)
			table.insert(beams, shaft)
		end
		table.insert(jaws, {
			side = item:GetAttribute("Side") :: number,
			rest = rest,
			move = rig(item),
			lamps = named(item, "WarnLamp"),
			beacon = beacon,
			offset = rest:ToObjectSpace(beacon.CFrame),
			beams = beams,
		})
	end
	local pit = named(model, "Pit")[1]
	local light = lightOf(model)
	local fumes = smoke(pit, Color3.fromRGB(150, 62, 54), 5, 4.5, 2.2, 26)

	local lastMode: Mode? = nil
	local slide, drawn = 0, 0 -- studs away from the desk
	local angle = 0

	return function(mode, clock, dt, isReduced)
		local isTaken, isStruck = mode == "Taken", mode == "Strike"
		local isAlarm = isTaken or isStruck
		if mode ~= lastMode then
			lastMode = mode
			fumes.Enabled = isTaken
			tint(pit, if isTaken then RED else PIT_OFF, isTaken)
			for _, jaw in jaws do
				tint(jaw.beacon, if isAlarm then RED else LAMP_OFF, isAlarm)
				for _, b in jaw.beams do
					b.Enabled = isAlarm
				end
				if not isStruck then
					local color = if isTaken then RED elseif mode == "Cut" then LOCKED else LAMP_OFF
					for _, lamp in jaw.lamps do
						tint(lamp, color, mode ~= "Calm")
					end
				end
			end
		end

		-- Shut, they meet behind the monitors.
		slide = ease(slide, if isTaken then 1.4 elseif mode == "Cut" then -3.1 else 0, 2.6, dt)
		local place = slide
		if isStruck and not isReduced then
			place += math.sin(clock * 17) * 0.09 + math.sin(clock * 11) * 0.07
		end
		local hasMoved = math.abs(place - drawn) > 0.003
		if hasMoved then
			drawn = place
			for _, jaw in jaws do
				jaw.move(jaw.rest * CFrame.new(jaw.side * place, 0, 0))
			end
		end
		if isAlarm then
			-- Two shafts each, so the fast one passes a player 2.4 times a second.
			angle = (angle + dt * (if isReduced then 1 elseif isTaken then 7.5 else 3.5)) % (math.pi * 2)
		end
		if isAlarm or hasMoved then
			for _, jaw in jaws do
				jaw.beacon.CFrame = jaw.rest * CFrame.new(jaw.side * drawn, 0, 0) * jaw.offset * CFrame.Angles(0, jaw.side * angle, 0)
			end
		end

		if isStruck then
			local pulse = 0.65 + math.sin(clock * (if isReduced then 1.5 else 6)) * 0.35
			for _, jaw in jaws do
				for _, lamp in jaw.lamps do
					tint(lamp, LAMP_OFF:Lerp(RED, pulse), true)
				end
			end
			shine(light, RED, 0.6 + pulse)
		elseif isTaken then
			shine(light, RED, 3.2)
		else
			shine(light, if mode == "Cut" then LOCKED else STEEL, 0.5)
		end
	end
end

-- Meshes that turn about their middle: the pump's shaft and the core's ring.
local function spinner(prop: Instance, names: { string }, axis: Vector3): (turn: number) -> ()
	local parts: { BasePart }, rests: { CFrame } = {}, {}
	for _, name in names do
		local mesh = prop:WaitForChild(name, 10)
		if mesh and mesh:IsA("BasePart") then
			table.insert(parts, mesh)
			table.insert(rests, mesh.CFrame)
		end
	end
	local middle = if rests[1] then rests[1].Position else Vector3.zero
	local places: { CFrame } = table.create(#parts)
	return function(turn: number)
		local about = CFrame.new(middle) * CFrame.fromAxisAngle(axis, turn) * CFrame.new(-middle)
		for index, rest in rests do
			places[index] = about * rest
		end
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local BUILDERS: { { name: string, price: string, build: (Instance) -> Update } } = {
	{ name = "POWER", price = "Blackout", build = power },
	{ name = "WATER", price = "Heat", build = water },
	{ name = "SILOS", price = "Blind", build = silos },
}

function Machines.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true

	local owned: { [string]: boolean } = {}
	local dead: { [string]: boolean } = {}
	local struck: { [string]: boolean } = {}

	local function read(name: string): { any }
		local ok, value = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute(name) or "[]") :: string)
		end)
		return if ok and type(value) == "table" then value else {}
	end

	local function readOwned()
		table.clear(owned)
		for _, name in read("Owned") do
			owned[name] = true
		end
	end

	local function readDead()
		table.clear(dead)
		for _, name in read("Broken") do
			dead[name] = true
		end
	end

	local function readStrikes()
		table.clear(struck)
		for _, item in read("Crises") do
			-- EON's false alarms leave the machines calm. That is how to tell.
			if type(item) == "table" and item.site and not item.ghost and not item.retake then
				struck[item.site] = true
			end
		end
	end

	local function modeOf(machine: Machine, now: number): Mode
		if owned[machine.name] then
			return "Taken"
		elseif dead[machine.name] then
			return "Cut"
		elseif ((round:GetAttribute(machine.price) or 0) :: number) > now then
			return "Cut"
		elseif struck[machine.name] then
			return "Strike"
		end
		return "Calm"
	end

	-- Waits apart, so the rest of the client does not.
	task.spawn(function()
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		local folder = room:WaitForChild("Machines")
		local machines: { Machine } = {}
		for _, info in BUILDERS do
			table.insert(machines, { name = info.name, price = info.price, update = info.build(folder:WaitForChild(info.name)) })
		end

		local pumpProp = folder:WaitForChild("WATER"):WaitForChild("PumpUnitProp", 10)
		local coreProp = room:WaitForChild("ServerRoom"):WaitForChild("ServerCoreProp", 10)
		local spinShaft, spinRing
		if pumpProp then
			local shaft = pumpProp:WaitForChild("ShaftMetal", 10) :: BasePart?
			spinShaft = spinner(pumpProp, { "ShaftMetal", "ShaftAccent" }, if shaft then shaft.CFrame.RightVector else Vector3.xAxis)
		end
		if coreProp then
			spinRing = spinner(coreProp, { "Ring", "RingDark" }, Vector3.yAxis)
		end
		local shaftSpeed, shaftTurn, ringTurn = 0, 0, 0

		round:GetAttributeChangedSignal("Owned"):Connect(readOwned)
		round:GetAttributeChangedSignal("Crises"):Connect(readStrikes)
		round:GetAttributeChangedSignal("Broken"):Connect(readDead)
		readOwned()
		readDead()
		readStrikes()

		local waited = 0
		RunService.Heartbeat:Connect(function(dt: number)
			waited += dt
			if waited < TICK then
				return
			end
			local camera = Workspace.CurrentCamera
			if not camera or camera.CFrame.Position.Magnitude > FAR then
				return
			end
			local step = waited
			waited = 0
			local now, clock = Workspace:GetServerTimeNow(), os.clock()
			local isReduced = GuiService.ReducedMotionEnabled
			for _, machine in machines do
				local mode = modeOf(machine, now)
				machine.update(mode, clock, step, isReduced)
				if machine.name == "WATER" and spinShaft then
					-- It runs down when the water is cut, and races under attack.
					local goal = if mode == "Cut" then 0 elseif mode == "Calm" then 5 else 9
					shaftSpeed = ease(shaftSpeed, goal, 1.2, step)
					if shaftSpeed > 0.05 then
						shaftTurn = (shaftTurn + shaftSpeed * step) % (math.pi * 2)
						spinShaft(shaftTurn)
					end
				end
			end
			if spinRing then
				ringTurn = (ringTurn + (if next(owned) then 2.4 else 0.7) * step) % (math.pi * 2)
				spinRing(ringTurn)
			end
		end)
	end)
end

return Machines
