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
local LAMP_OFF = Color3.fromRGB(58, 26, 24)
local LOCKED = Color3.fromRGB(235, 170, 30)
local STEEL = Color3.fromRGB(150, 158, 168)
local ALIVE = Color3.fromRGB(150, 196, 120)

local SMOKE = "rbxasset://textures/particles/smoke_main.dds" -- ships with Roblox

-- "Cut" is the crew's own doing: the load shed, the main shut, the links cut.
type Mode = "Calm" | "Strike" | "Cut" | "Taken"
type Update = (mode: Mode, clock: number, dt: number, isReduced: boolean) -> ()
type Machine = { name: string, update: Update }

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

-- Two launch cabinets. Small lamps and two keys tell how it is: under a strike the lamps
-- run red, and when EON has it both keys turn with nobody near them.
local function silos(model: Instance): Update
	type Key = { mesh: BasePart, rest: CFrame, about: CFrame }
	local lamps = named(model, "WarnLamp")
	local beacons = named(model, "Beacon")
	local beams: { { tip: Attachment, shaft: Beam, middle: Vector3, way: number } } = {}
	for _, beacon in beacons do
		local middle = attach(beacon, beacon.Position)
		for way = 0, 1 do
			local tip = attach(beacon, beacon.Position + Vector3.new(0, 0, 10))
			local shaft = beam(middle, tip, RED, 0.3, 3.4)
			shaft.Transparency = NumberSequence.new(0.6, 1)
			table.insert(beams, { tip = tip, shaft = shaft, middle = beacon.Position, way = way * math.pi })
		end
	end
	local keys: { Key } = {}
	for _, cabinet in model:GetChildren() do
		local case = if cabinet:IsA("Model") then cabinet.PrimaryPart else nil
		for _, mesh in if case then cabinet:GetDescendants() else {} do
			if case and mesh:IsA("BasePart") and mesh:GetAttribute("Turns") then
				-- The lock is in the middle of the box, a little under it.
				local about = case.CFrame * CFrame.new(0, 3.04 - 3.7, 1)
				table.insert(keys, { mesh = mesh, rest = mesh.CFrame, about = about })
			end
		end
	end
	local light = lightOf(model)

	local lastMode: Mode? = nil
	local turn, drawn = 0, 0
	local angle = 0

	return function(mode, clock, dt, isReduced)
		local isTaken, isStruck = mode == "Taken", mode == "Strike"
		local isAlarm = isTaken or isStruck
		if mode ~= lastMode then
			lastMode = mode
			for _, beacon in beacons do
				tint(beacon, if isAlarm then RED else LAMP_OFF, isAlarm)
			end
			for _, item in beams do
				item.shaft.Enabled = isAlarm
			end
			if not isStruck then
				for index, lamp in lamps do
					-- One steady lamp in a row of six says it is alive.
					local isOn = mode ~= "Calm" or index % 6 == 1
					tint(lamp, if isTaken then RED elseif mode == "Cut" then LOCKED elseif isOn then ALIVE else LAMP_OFF, isOn)
				end
			end
		end

		turn = ease(turn, if isTaken then -math.pi / 2 else 0, 1.8, dt)
		if math.abs(turn - drawn) > 0.004 then
			drawn = turn
			for _, key in keys do
				key.mesh.CFrame = key.about * CFrame.Angles(0, 0, turn) * key.about:Inverse() * key.rest
			end
		end

		if isAlarm then
			-- Two shafts each, so the fast one passes a player 2.4 times a second.
			angle = (angle + dt * (if isReduced then 1 elseif isTaken then 7.5 else 3.5)) % (math.pi * 2)
			for _, item in beams do
				local at = angle + item.way
				item.tip.WorldPosition = item.middle + Vector3.new(math.sin(at), 0, math.cos(at)) * 10
			end
		end

		if isStruck then
			-- They run along the row, one after the other.
			local at = clock * (if isReduced then 0.4 else 1.2)
			for index, lamp in lamps do
				local pulse = math.max(0, math.cos((at - index / 6) * math.pi * 2))
				tint(lamp, LAMP_OFF:Lerp(RED, pulse), pulse > 0.15)
			end
			shine(light, RED, 0.7 + math.sin(clock * (if isReduced then 1.5 else 6)) * 0.25)
		elseif isTaken then
			shine(light, RED, 2.6)
		else
			shine(light, if mode == "Cut" then LOCKED else STEEL, 0.35)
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

local BUILDERS: { { name: string, build: (Instance) -> Update } } = {
	{ name = "POWER", build = power },
	{ name = "WATER", build = water },
	{ name = "SILOS", build = silos },
}

function Machines.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true

	local owned: { [string]: boolean } = {}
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

	local function readStrikes()
		table.clear(struck)
		for _, item in read("Crises") do
			if type(item) == "table" and item.site and not item.retake then
				struck[item.site] = true
			end
		end
	end

	local function modeOf(machine: Machine, now: number): Mode
		if owned[machine.name] then
			return "Taken"
		elseif machine.name == "POWER" and ((round:GetAttribute("Blackout") or 0) :: number) > now then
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
			table.insert(machines, { name = info.name, update = info.build(folder:WaitForChild(info.name)) })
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
		-- What burns in the middle of the core. Out, while it is cut off (server/CoreLever.luau).
		local flame = room:WaitForChild("ServerRoom"):FindFirstChild("Core") :: BasePart?
		local flameColor = if flame then flame.Color else Color3.new()
		local burns = 1

		round:GetAttributeChangedSignal("Owned"):Connect(readOwned)
		round:GetAttributeChangedSignal("Crises"):Connect(readStrikes)
		readOwned()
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
				local isOff = ((round:GetAttribute("CoreOff") or 0) :: number) > now
				local before = burns
				burns = ease(burns, if isOff then 0 else 1, if isOff then 7 else 1.5, step)
				if flame and math.abs(burns - before) > 0.001 then
					flame.Color = Color3.fromRGB(14, 12, 13):Lerp(flameColor, burns)
				end
				ringTurn = (ringTurn + (if next(owned) then 2.4 else 0.7) * burns * step) % (math.pi * 2)
				spinRing(ringTurn)
			end
		end)
	end)
end

return Machines
