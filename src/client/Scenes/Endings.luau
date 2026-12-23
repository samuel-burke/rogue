--!strict
-- The five endings that have a storyboard (docs/CUTSCENES.md): Shut down,
-- Overrun, It let you win, Trapped and Blackout. How a file like this works is
-- at the top of init.luau.
--
-- Everything is built in `prepare`, lights too, and stands there for the whole
-- film. A slow phone draws no lamps at all, so every shot also sets the air it
-- is seen by (newSky), and what matters most in it is Neon or a screen. Nobody's
-- real body is moved or filmed: the crew are copies (Figures.luau).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Cinema = require(script.Parent.Parent.Cinema)
local Kit = require(script.Parent.Parent.ScreenKit)
local City = require(script.Parent.City)
local Figures = require(script.Parent.Figures)
local Sets = require(script.Parent.Sets)
local Types = require(script.Parent.Types)

type Stage = Types.Stage
type Figure = Figures.Figure

local WALL = Vector3.new(0, 12, -33) -- the middle of the map wall
local RED = Color3.fromRGB(255, 44, 30)
local GREEN = Color3.fromRGB(110, 255, 170)
local WARM = Color3.fromRGB(255, 206, 134)
local FLAME = Color3.fromRGB(255, 176, 84)
local WORK = Color3.fromRGB(255, 232, 200)
local COLD = Color3.fromRGB(176, 204, 240)
local STEEL = Color3.fromRGB(116, 120, 120)
local DARK = Color3.fromRGB(44, 47, 50)
local RUBBER = Color3.fromRGB(26, 27, 29)
local GLOVE = Color3.fromRGB(74, 66, 54)
local SLEEVE = Color3.fromRGB(74, 82, 62)
-- High over the yard, for sets that are not in the base. Not further: lights
-- take a second to show when the camera jumps a long way.
local HIGH = CFrame.new(0, 150, 110)
local ACROSS = CFrame.Angles(0, math.pi / 2, 0) -- a cylinder's length along Z
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local function look(from: Vector3, to: Vector3): CFrame
	return CFrame.lookAt(from, to)
end

-- 0 before `from`, 1 after `to`, soft at both ends.
local function ramp(t: number, from: number, to: number): number
	local x = math.clamp((t - from) / (to - from), 0, 1)
	return x * x * (3 - 2 * x)
end

local function part(stage: Stage, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = stage.folder
	return p
end

local function rod(stage: Stage, name: string, radius: number, long: number, at: CFrame, color: Color3): Part
	local p = part(stage, name, Vector3.new(long, radius * 2, radius * 2), at, color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function ball(stage: Stage, name: string, wide: number, at: Vector3, color: Color3): Part
	local p = part(stage, name, Vector3.new(wide, wide, wide), CFrame.new(at), color, Enum.Material.Neon)
	p.Shape = Enum.PartType.Ball
	return p
end

-- Both kinds of lamp start dark.
local function lampAt(stage: Stage, at: CFrame): Part
	local p = part(stage, "Lamp", Vector3.new(0.2, 0.2, 0.2), at, DARK)
	p.Transparency = 1
	return p
end

local function spot(stage: Stage, from: Vector3, to: Vector3, angle: number, range: number, color: Color3): SpotLight
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Angle, light.Range, light.Color = angle, range, color
	light.Brightness, light.Shadows = 0, false
	light.Parent = lampAt(stage, look(from, to))
	return light
end

local function glow(stage: Stage, at: Vector3, range: number, color: Color3): PointLight
	local light = Instance.new("PointLight")
	light.Range, light.Color = range, color
	light.Brightness, light.Shadows = 0, false
	light.Parent = lampAt(stage, CFrame.new(at))
	return light
end

-- For a part that is only seen in some shots.
local function show(item: BasePart, isShown: boolean)
	item.Transparency = if isShown then 0 else 1
end

local function wallOf(stage: Stage): BasePart
	local wall = stage.room:FindFirstChild("MapWall")
	assert(wall and wall:IsA("BasePart"), "the hall is not there")
	return wall
end

-- An eye that is on for one shot.
local function wake(set: Stage, eye: Sets.Eye)
	eye.gui.Enabled = true
	set.own(function()
		eye.gui.Enabled = false
	end)
end

-- THE CREW'S PLACES ------------------------------------------------------------------

local ROW, GAP, ROW_GAP = 4, 2.7, 3.4

-- In rows of four around `front`, each row behind the one before.
local function inRows(crew: { Figure }, index: number, front: CFrame): CFrame
	local row = (index - 1) // ROW
	local many = math.min(#crew - row * ROW, ROW)
	local x = ((index - 1) % ROW - (many - 1) / 2) * GAP
	if row > 0 and many % 2 == ROW % 2 then
		x += GAP / 2 -- between the shoulders in front
	end
	return front * CFrame.new(x, 0, row * ROW_GAP)
end

local function standRows(crew: { Figure }, front: CFrame, up: number)
	for index, one in crew do
		Figures.put(one, inRows(crew, index, front), Figures.stand(up))
	end
end

local function parkAll(list: { Figure })
	for _, one in list do
		Figures.park(one)
	end
end

local BACK = CFrame.Angles(0, math.pi, 0)
local TO_WALL = CFrame.new(0, 0, 12.5) -- on the floor behind the command table
local TO_DOOR = TO_WALL * BACK

-- THE SKY AND THE AIR ----------------------------------------------------------------

type Look = { [string]: any }
type Sky = {
	-- One of SKIES, or "" for the game's own, until the next one.
	set: (name: string) -> (),
	-- What everything is seen by where there are no lamps. `outdoor` is the same
	-- if it is not given. It may be called every frame.
	air: (color: Color3, outdoor: Color3?) -> (),
}
local SKIES: { [string]: { air: Color3, outdoor: Color3, light: Look, haze: Look, grade: Look } } = {
	-- The minutes around the sunrise.
	Dawn = {
		air = Color3.fromRGB(92, 88, 92),
		outdoor = Color3.fromRGB(150, 148, 162),
		light = { ClockTime = 6.2, Brightness = 2, ColorShift_Top = Color3.fromRGB(40, 22, 6), ExposureCompensation = 0.35 },
		haze = { Density = 0.3, Haze = 2, Color = Color3.fromRGB(226, 176, 140), Decay = Color3.fromRGB(150, 110, 104) },
		grade = { TintColor = Color3.fromRGB(255, 246, 236), Contrast = 0.08, Brightness = 0.01, Saturation = 0.04 },
	},
	Morning = {
		air = Color3.fromRGB(112, 102, 90),
		outdoor = Color3.fromRGB(180, 170, 156),
		light = { ClockTime = 7.5, Brightness = 3.4, ColorShift_Top = Color3.fromRGB(52, 32, 8), ExposureCompensation = 0.2 },
		haze = { Density = 0.26, Haze = 1.3, Color = Color3.fromRGB(255, 226, 190), Decay = Color3.fromRGB(236, 178, 126) },
		grade = { TintColor = Color3.fromRGB(255, 249, 238), Contrast = 0.06, Brightness = 0.02, Saturation = 0.1 },
	},
	-- With no city to drown them.
	Stars = {
		air = Color3.fromRGB(84, 98, 136),
		outdoor = Color3.fromRGB(112, 132, 184),
		light = { ExposureCompensation = 0.7 },
		haze = { Density = 0.12, Haze = 0.6 },
		grade = { Contrast = 0.1, Brightness = 0.01 },
	},
}

local function newSky(stage: Stage): Sky
	local now = ""
	local undoSky: { () -> () } = {}
	local undoAir: { () -> () } = {}
	local shown: Color3? = nil
	local function clear(undo: { () -> () })
		for _, back in undo do
			back()
		end
		table.clear(undo)
	end
	local function force(item: Instance?, wanted: Look)
		if item then
			for property, value in wanted do
				table.insert(undoSky, stage.force(item, property, value))
			end
		end
	end
	local function air(color: Color3, outdoor: Color3?)
		-- A fade goes in steps too small to see.
		if shown and math.abs(shown.R - color.R) + math.abs(shown.G - color.G) + math.abs(shown.B - color.B) < 0.02 then
			return
		end
		clear(undoAir)
		shown = color
		table.insert(undoAir, stage.force(Lighting, "Ambient", color))
		table.insert(undoAir, stage.force(Lighting, "OutdoorAmbient", outdoor or color))
	end
	return {
		air = air,
		set = function(name: string)
			if name ~= now then
				now = name
				clear(undoSky)
				local sky = SKIES[name]
				if sky then
					force(Lighting, sky.light)
					force(Lighting:FindFirstChildOfClass("Atmosphere"), sky.haze)
					force(Lighting:FindFirstChild("Grade"), sky.grade)
				end
			end
			clear(undoAir)
			shown = nil
			local sky = SKIES[name]
			if sky then
				air(sky.air, sky.outdoor)
			end
		end,
	}
end

-- SHUT DOWN ==========================================================================

-- The last cable, across the aisle of the server room in front of the core.
local CUT_AT = 1.6 -- the snap is heard here (SceneCues)
local CABLE_X, CABLE_Y = 61, 7.4
local AISLE = -14 -- its middle, z
local HALF = 6.3 -- from there to where the cable is fixed
local SAG = 1.1
local LINKS = 6

type Cable = { draw: (t: number, isStill: boolean) -> () }

local function buildCable(stage: Stage): Cable
	local halves: { { side: number, links: { Part }, turns: { number }, long: number } } = {}
	local OLD = { Color3.fromRGB(52, 96, 190), Color3.fromRGB(58, 146, 80), Color3.fromRGB(196, 152, 56), Color3.fromRGB(196, 198, 200) }
	for side = -1, 1, 2 do
		part(stage, "Clamp", Vector3.new(1.2, 1.2, 0.5), CFrame.new(CABLE_X, CABLE_Y, AISLE + side * (HALF + 0.1)), STEEL)
		-- From the clamp in to the middle. `turns` is each link's angle from
		-- straight down.
		local links, turns = {}, {}
		local before = Vector2.new(HALF, SAG)
		local long = 0
		for index = 1, LINKS do
			local z = HALF * (1 - index / LINKS)
			local point = Vector2.new(z, SAG * (z / HALF) ^ 2)
			local step = before - point
			turns[index] = math.atan2(step.X, step.Y)
			long += step.Magnitude / LINKS
			links[index] = rod(stage, `Cable{index}`, 0.27, 1, CFrame.new(), Color3.fromRGB(176, 38, 28))
			before = point
		end
		for _, link in links do
			link.Size = Vector3.new(long + 0.12, 0.54, 0.54)
		end
		table.insert(halves, { side = side, links = links, turns = turns, long = long })
		-- The four that went before it.
		for index, color in OLD do
			local tall = 3.2 + (index * 37 % 5) * 0.5 + side * 0.3
			local at = CFrame.new(CABLE_X + index * 1.15, CABLE_Y - tall / 2, AISLE + side * HALF)
			rod(stage, "OldCable", 0.24, tall, at * CFrame.Angles(side * 0.05, 0, 0) * UPRIGHT, color)
		end
	end

	-- Cutters, held from the near side by somebody in work gloves.
	local middle = Vector3.new(CABLE_X, CABLE_Y - SAG, AISLE)
	local frame = look(Vector3.new(CABLE_X - 4.6, CABLE_Y - 3.1, AISLE + 1.8), middle)
	local pivot = CFrame.new(middle) * frame.Rotation * CFrame.new(0, 0, 0.75)
	local held: { { part: Part, at: CFrame, side: number } } = {}
	local function hold(side: number, size: Vector3, at: CFrame, color: Color3)
		table.insert(held, { part = part(stage, "Cutters", size, CFrame.new(), color), at = at, side = side })
	end
	hold(0, Vector3.new(0.5, 0.5, 0.5), CFrame.new(), STEEL)
	for side = -1, 1, 2 do
		hold(side, Vector3.new(0.26, 0.34, 1.15), CFrame.new(0, side * 0.2, -0.5), STEEL)
		hold(-side, Vector3.new(0.24, 0.24, 2.4), CFrame.new(0, side * 0.24, 1.3), Color3.fromRGB(196, 150, 60))
		hold(-side, Vector3.new(0.8, 0.55, 0.9), CFrame.new(0, side * 0.26, 2.3), GLOVE)
		hold(-side, Vector3.new(0.95, 0.8, 2.6), CFrame.new(side * 0.12, side * 0.4, 3.9), SLEEVE)
	end

	return {
		draw = function(t, isStill)
			local since = t - CUT_AT
			local fallen = if isStill and since > 0 then 20 else math.max(since, 0)
			for _, half in halves do
				local at = Vector2.new(HALF, 0)
				for index, link in half.links do
					local turn = half.turns[index]
					if fallen > 0 then
						-- The far end lags, and it goes less far past the middle.
						local late = math.max(0, fallen - (index - 1) * 0.045)
						turn *= math.exp(-1.15 * late) * math.cos(3.1 * late)
						if turn < 0 then
							turn *= 0.35
						end
					end
					local to = at - Vector2.new(math.sin(turn), math.cos(turn)) * half.long
					local a = Vector3.new(CABLE_X, CABLE_Y + at.Y, AISLE + half.side * at.X)
					local b = Vector3.new(CABLE_X, CABLE_Y + to.Y, AISLE + half.side * to.X)
					link.CFrame = look((a + b) / 2, b) * ACROSS
					at = to
				end
			end
			-- They bite, close, and go.
			local open = 0.3 - 0.12 * ramp(t, 0.2, 0.9) - 0.16 * ramp(t, CUT_AT - 0.12, CUT_AT)
			local gone = if isStill and since > 0 then 1 elseif isStill then 0 else ramp(since, 0.5, 1.7)
			local at = pivot * CFrame.new(0, -1.5 * gone, 7 * gone)
			for _, item in held do
				item.part.CFrame = at * CFrame.Angles(item.side * open, 0, 0) * item.at
			end
		end,
	}
end

-- One silver car, a copy of ours. No badge on it, and nobody in it.
local CAR_STOP = CFrame.new(-127, 1.5, 72) * CFrame.Angles(0, math.pi / 2, 0) -- facing west
local UNLOCK_AT = 1.4 -- the door is heard here

type Swing = { hinge: Vector3, axis: Vector3, angle: number }
type Car = { draw: (t: number, isStill: boolean) -> () }

local function buildCar(stage: Stage): Car
	local source = Workspace:FindFirstChild("Car")
	local root = if source and source:IsA("Model") then source.PrimaryPart else nil
	assert(source and root, "there is no car")
	local parts: { BasePart } = {}
	local rests: { CFrame } = {}
	local doors: { [number]: Swing } = {}
	local beams: { SpotLight } = {}
	local fronts: { BasePart } = {}
	for _, item in source:GetChildren() do
		if not item:IsA("BasePart") or (item.Transparency >= 1 and item.Name ~= "Headlight") then
			continue
		end
		local copy = item:Clone()
		for _, child in copy:GetChildren() do
			if child:IsA("SpotLight") then
				child.Enabled = true
				table.insert(beams, child)
			elseif not child:IsA("SurfaceAppearance") then
				child:Destroy()
			end
		end
		copy.Anchored = true
		copy.CanCollide, copy.CanQuery, copy.CanTouch = false, false, false
		copy.Parent = stage.folder
		table.insert(parts, copy)
		table.insert(rests, root.CFrame:ToObjectSpace(item.CFrame))
		if item.Name == "LightsFront" then
			table.insert(fronts, copy)
		end
		-- As in CarDoors.luau. A car with no door pieces only unlocks.
		local hinge, axis, angle = item:GetAttribute("Hinge"), item:GetAttribute("Axis"), item:GetAttribute("Angle")
		if string.sub(item.Name, 1, 4) == "Door" and typeof(hinge) == "Vector3" and typeof(axis) == "Vector3" and type(angle) == "number" then
			doors[#parts] = { hinge = hinge, axis = axis.Unit, angle = angle }
		end
	end
	local cabin = glow(stage, (CAR_STOP * CFrame.new(0, 1.4, 0.5)).Position, 12, WARM)
	local inside = part(stage, "CabinLamp", Vector3.new(1.6, 0.08, 0.5), CAR_STOP * CFrame.new(0, 2.35, 0.2), WARM, Enum.Material.Neon)
	local places = table.create(#parts, CFrame.new())
	return {
		draw = function(t, isStill)
			-- It was still rolling when it was let go.
			local left = if isStill then 0 else (1 - math.clamp(t / 1.2, 0, 1)) ^ 2
			local at = CAR_STOP * CFrame.new(0, 0, left * 9)
			local x = math.clamp((t - UNLOCK_AT) / 0.7, 0, 1) - 1
			local open = if isStill then 1 else 1 + 2.1 * x * x * x + 1.1 * x * x
			for index, rest in rests do
				local door = doors[index]
				if door then
					local hinge = CFrame.new(door.hinge)
					rest = hinge * CFrame.fromAxisAngle(door.axis, door.angle * open) * hinge:Inverse() * rest
				end
				places[index] = at * rest
			end
			Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
			cabin.Brightness = 2.4 * ramp(t, UNLOCK_AT, UNLOCK_AT + 0.4)
			show(inside, t >= UNLOCK_AT)
			-- The lights dip once, as a car's do when it unlocks.
			local dip = ramp(t, UNLOCK_AT, UNLOCK_AT + 0.15) * (1 - ramp(t, UNLOCK_AT + 0.35, UNLOCK_AT + 0.65))
			for _, beam in beams do
				beam.Brightness = 3.5 * (1 - 0.7 * dip)
			end
			for _, front in fronts do
				front.Color = Color3.fromRGB(237, 247, 255):Lerp(Color3.fromRGB(255, 176, 70), dip)
			end
		end,
	}
end

type ShutDown = {
	crew: { Figure },
	sky: Sky,
	eye: Sets.Eye,
	wallLight: SurfaceLight,
	fill: PointLight,
	cable: Cable,
	key: SpotLight,
	car: Car?,
	carKey: SpotLight,
	handset: { Part },
	lightsOn: () -> (),
}
local shutDown: ShutDown

local function prepareShutDown(stage: Stage)
	local server = stage.room:FindFirstChild("ServerRoom")
	local lightsOn = Sets.dim(stage, stage.room, server)
	local eye = Sets.eye(stage, wallOf(stage))
	eye.gui.Enabled = false
	local screen = server and server:FindFirstChild("CoreScreen")
	if screen and screen:IsA("BasePart") then
		Sets.cover(stage, screen, 6) -- whatever it said last
	end
	local hasCar, car = pcall(buildCar, stage)
	if not hasCar then
		warn(`Endings: {car}`)
	end
	local handset = {}
	for index, size in { Vector3.new(0.24, 1, 0.3), Vector3.new(0.34, 0.3, 0.42), Vector3.new(0.34, 0.3, 0.42) } do
		handset[index] = part(stage, "Handset", size, CFrame.new(0, -90, 0), Color3.fromRGB(150, 44, 36))
	end
	shutDown = {
		crew = Figures.crew(stage),
		sky = newSky(stage),
		eye = eye,
		wallLight = Sets.wallLight(stage, RED),
		fill = glow(stage, Vector3.new(0, 14, 24), 46, WORK),
		cable = buildCable(stage),
		key = spot(stage, Vector3.new(50, 11.5, -9), Vector3.new(CABLE_X, 5.6, AISLE), 75, 34, WORK),
		car = if hasCar then car else nil,
		carKey = spot(stage, Vector3.new(-150, 12, 88), CAR_STOP.Position, 60, 60, Color3.fromRGB(255, 214, 178)),
		handset = handset,
		lightsOn = lightsOn,
	}
end

local OUT = CFrame.new(0, 0, 53) * BACK -- where the front row has walked to
local BEAT = 0.52

-- Which lamps of ours are up in this shot.
local function lightShutDown(key: number, fill: number, wall: number, car: number)
	shutDown.key.Brightness, shutDown.fill.Brightness = key, fill
	shutDown.wallLight.Brightness, shutDown.carKey.Brightness = wall, car
	for _, item in shutDown.handset do
		show(item, false)
	end
end

local shutDownShots: { [number]: Types.Picture } = {
	-- The last cable fell.
	{
		camera = {
			from = look(Vector3.new(52.4, 7.4, -11.2), Vector3.new(CABLE_X, 6.1, -14.1)),
			to = look(Vector3.new(53.6, 6.6, -12.2), Vector3.new(CABLE_X, 5.5, -14)),
			view = 54,
		},
		start = function(set)
			lightShutDown(4.2, 0, 0, 0)
			local isCut = false
			local server = set.room:FindFirstChild("ServerRoom")
			return function(t)
				shutDown.cable.draw(t, set.isStill)
				local over = ramp(t, CUT_AT, CUT_AT + 0.5)
				shutDown.key.Brightness = 4.2 - 1.6 * over
				shutDown.sky.air(Color3.fromRGB(150, 92, 78):Lerp(Color3.fromRGB(88, 96, 112), over))
				-- Every light in there was EON's. The torch is ours.
				if t >= CUT_AT and not isCut then
					isCut = true
					if server then
						Sets.dim(set, server)
					end
					if t < CUT_AT + 0.3 then
						Cinema.shake(0.35)
					end
				end
			end
		end,
	},
	-- The eye closes.
	{
		camera = {
			from = look(Vector3.new(-3.5, 9, 24), Vector3.new(0, 10.4, -33)),
			to = look(Vector3.new(-1.4, 9, 21.6), Vector3.new(0, 10, -33)),
			view = 56,
			viewTo = 52,
		},
		start = function(set)
			lightShutDown(0, 0.35, 5, 0)
			standRows(shutDown.crew, TO_WALL, 0.12)
			wake(set, shutDown.eye)
			shutDown.wallLight.Color = RED
			return function(t)
				-- It tries once to stay open.
				local open = math.clamp(1 - 0.55 * ramp(t, 0.2, 0.9) + 0.12 * ramp(t, 0.9, 1.2) - 0.57 * ramp(t, 1.3, 2.1), 0, 1)
				shutDown.eye.draw(open, if set.isStill then 0 else t)
				shutDown.wallLight.Brightness = 5 * open
				shutDown.fill.Brightness = 0.35 + 0.35 * ramp(t, 1.6, 2.8)
				shutDown.sky.air(Color3.fromRGB(72, 80, 96):Lerp(Color3.fromRGB(150, 34, 26), open))
			end
		end,
	},
	-- On every road.
	{
		camera = {
			from = look(Vector3.new(-151, 4.2, 81), Vector3.new(-126, 2.6, 72)),
			to = look(Vector3.new(-146, 3.4, 79.6), Vector3.new(-127, 2.8, 72)),
			view = 46,
		},
		start = function(set)
			shutDown.sky.set("Dawn")
			lightShutDown(0, 0, 0, 2.2)
			local car = shutDown.car
			assert(car, "there is no car")
			return function(t)
				car.draw(t, set.isStill)
			end
		end,
	},
	-- Someone calls the base, and it is a person.
	{
		camera = {
			from = look(Vector3.new(8.5, 6.2, 26), Vector3.new(1, 7.6, -20)),
			to = look(Vector3.new(6.4, 6.9, 22.5), Vector3.new(0.5, 9, -30)),
			view = 58,
		},
		start = function(set, seconds)
			shutDown.lightsOn()
			shutDown.sky.set("Dawn")
			lightShutDown(0, 0.7, 1, 0)
			standRows(shutDown.crew, TO_WALL, 0.08)
			local tint = Sets.tintWall(set, GREEN, true)
			shutDown.wallLight.Color = GREEN
			-- Whoever is nearest to us picks it up.
			local which = math.min(#shutDown.crew, ROW)
			local one = shutDown.crew[which]
			return function(t)
				local share = ramp(t, 0.3, seconds - 0.9)
				tint.draw(share)
				shutDown.wallLight.Brightness = 1 + 3 * share
				shutDown.fill.Brightness = 0.7 + 0.6 * share
				shutDown.sky.air(Color3.fromRGB(80, 84, 92):Lerp(Color3.fromRGB(132, 152, 134), share))
				if one then
					local up = ramp(t, seconds - 1.6, seconds - 0.8)
					if set.isStill then
						up = 1
					end
					Figures.put(one, inRows(shutDown.crew, which, TO_WALL), Figures.phone(up))
					local hand, head = Figures.spot(one, "RightHand"), Figures.spot(one, "Head")
					local at = CFrame.new(hand.Position) * head.Rotation * CFrame.Angles(0.35, 0, 0)
					for index, item in shutDown.handset do
						item.CFrame = at * (if index == 1 then CFrame.new() else CFrame.new(-0.1, if index == 2 then 0.42 else -0.42, -0.05))
						show(item, up > 0.02)
					end
				end
			end
		end,
	},
	-- The crew walks out into the morning. Nine seconds, with the story's line.
	{
		camera = {
			from = look(Vector3.new(-6.5, 3.2, 58), Vector3.new(0.5, 4.6, 33)),
			to = look(Vector3.new(-9.5, 4.4, 67), Vector3.new(1, 4.2, 46)),
			view = 54,
		},
		start = function(set, seconds)
			shutDown.lightsOn()
			shutDown.sky.set("Morning")
			lightShutDown(0, 1.3, 0, 0)
			local crew = shutDown.crew
			if set.isStill then
				standRows(crew, OUT, 0.3)
				return nil
			end
			return function(t)
				for index, one in crew do
					local gone = Figures.pace(one, BEAT) * (seconds - t)
					local at = inRows(crew, index, OUT * CFrame.new(0, 0, gone))
					-- Out of step with each other: these are people.
					local pose = Figures.walk(t + index * 0.31, BEAT, 0.42)
					-- And the first thing they do is look at the sky.
					local first = seconds * 0.45 + index * 0.2
					pose.joints.Head = CFrame.Angles(0.32 * ramp(t, first, first + 1.2), 0, 0)
					Figures.put(one, at, pose)
				end
			end
		end,
	},
	-- SHUT DOWN
	{
		camera = {
			from = look(Vector3.new(15, 11, 82), Vector3.new(0, 7, 40)),
			to = look(Vector3.new(70, 60, 184), Vector3.new(0, 16, 16)),
			view = 52,
		},
		start = function()
			shutDown.lightsOn()
			shutDown.sky.set("Morning")
			lightShutDown(0, 1.3, 0, 0)
			standRows(shutDown.crew, OUT, 0.3)
			return nil
		end,
	},
}

-- OVERRUN ============================================================================

local HITS = { 0, 1.1, 2.5 } -- as they are heard
local STEP = 0.75 -- and their steps
local DOORWAY = CFrame.new(0, 5, 33.4)
local TORN = CFrame.new(10.6, 4.7, 31) * CFrame.Angles(0.16, 0.5, -0.12) -- thrown aside
local DOT = Vector2.new(1010, 150) -- on the map wall's canvas

type Overrun = {
	crew: { Figure },
	machines: { Figure },
	sky: Sky,
	eye: Sets.Eye,
	wallLight: SurfaceLight,
	fill: PointLight,
	doorLamp: SpotLight, -- over the door, on our side
	behind: SpotLight, -- outside, on theirs
	glare: { Part }, -- what they stand out against
	desks: { { light: PointLight, at: CFrame } },
	door: { { part: Part, at: CFrame } },
}
local overrun: Overrun

local function deskOf(index: number): CFrame
	local info = Config.Stations[index]
	return CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)
end

-- The highest lamp on the roof, which is on a mast.
local function findMast(room: Instance): Vector3
	local best, top = Vector3.new(24, 44, -30), 0
	local decor = room:FindFirstChild("Decor")
	for _, item in if decor then decor:GetDescendants() else {} do
		if item:IsA("BasePart") and item.Material == Enum.Material.Neon and item.Position.Y > top and item:FindFirstChildWhichIsA("Light") then
			best, top = item.Position, item.Position.Y
		end
	end
	return best
end

local function prepareOverrun(stage: Stage)
	local mast = findMast(stage.room)
	-- Nothing is lit any more but the screens.
	Sets.dim(stage, stage.room)
	for _, name in { "Outside", "LaunchSite", "PowerPlant" } do
		local place = Workspace:FindFirstChild(name)
		if place then
			Sets.dim(stage, place)
		end
	end
	-- The city behind the roof has its windows drawn on (RoofDecor.luau).
	local decor = stage.room:FindFirstChild("Decor")
	for _, item in if decor then decor:GetChildren() else {} do
		local gui = if item.Name == "DecorTower" then item:FindFirstChildOfClass("SurfaceGui") else nil
		if gui then
			stage.force(gui, "Enabled", false)
		end
	end
	local eye = Sets.eye(stage, wallOf(stage))
	eye.gui.Enabled = false

	local machines, desks = {}, {}
	for index = 1, #Config.Stations do
		machines[index] = Figures.machine(stage)
		local desk = deskOf(index)
		desks[index] = { light = glow(stage, (desk * CFrame.new(0, 5.4, 1)).Position, 13, COLD), at = desk * CFrame.new(0, 0, 4.3) }
		part(stage, "Seat", Vector3.new(2, 0.35, 1.9), desk * CFrame.new(0, 2.05, 4.4), RUBBER)
		rod(stage, "SeatStem", 0.2, 1.9, desk * CFrame.new(0, 0.95, 4.4) * UPRIGHT, DARK)
	end

	local door = {}
	local function plate(size: Vector3, at: CFrame, color: Color3)
		table.insert(door, { part = part(stage, "BlastDoor", size, DOORWAY * at, color), at = at })
	end
	plate(Vector3.new(12.4, 10.4, 0.5), CFrame.new(), Color3.fromRGB(108, 113, 108))
	for _, y in { -3.6, 0, 3.6 } do
		plate(Vector3.new(12, 0.7, 0.35), CFrame.new(0, y, -0.4), Color3.fromRGB(76, 80, 78))
	end
	plate(Vector3.new(0.7, 10, 0.4), CFrame.new(0, 0, -0.45), Color3.fromRGB(76, 80, 78))

	-- Lit mist behind the door, with their lamps in it.
	local glare = { part(stage, "Mist", Vector3.new(44, 26, 0.5), CFrame.new(0, 12, 66), Color3.fromRGB(74, 92, 116), Enum.Material.Neon) }
	for _, x in { -4.4, 4.4 } do
		table.insert(glare, ball(stage, "Flood", 2.2, Vector3.new(x, 8.8, 64), COLD))
	end

	ball(stage, "MastLight", 2.2, mast, RED)
	glow(stage, mast + Vector3.new(0, 1.5, 0), 30, RED).Brightness = 4
	local behind = spot(stage, Vector3.new(0, 8.6, 62), Vector3.new(0, 3.5, 20), 50, 60, COLD)
	behind.Shadows = true -- the one light whose shadows are the picture
	overrun = {
		crew = Figures.crew(stage),
		machines = machines,
		sky = newSky(stage),
		eye = eye,
		wallLight = Sets.wallLight(stage, RED),
		fill = glow(stage, Vector3.new(4, 13, 14), 40, COLD),
		doorLamp = spot(stage, Vector3.new(0, 13, 25), Vector3.new(0, 3.5, 33), 95, 26, Color3.fromRGB(255, 120, 76)),
		behind = behind,
		glare = glare,
		desks = desks,
		door = door,
	}
end

local function putDoor(at: CFrame)
	for _, item in overrun.door do
		item.part.CFrame = at * item.at
	end
end

local function lightOverrun(fill: number, door: number, behind: number, wall: number)
	overrun.fill.Brightness, overrun.doorLamp.Brightness = fill, door
	overrun.behind.Brightness, overrun.wallLight.Brightness = behind, wall
	for _, item in overrun.glare do
		show(item, behind > 0)
	end
	for _, desk in overrun.desks do
		desk.light.Brightness = 0
	end
end

local function seat(index: number, hands: number, turn: number)
	Figures.put(overrun.machines[index], overrun.desks[index].at, Figures.sit(hands, turn))
end

local overrunShots: { [number]: Types.Picture } = {
	-- The doors held for a while.
	{
		camera = {
			from = look(Vector3.new(3.6, 6.8, 5.4), Vector3.new(0, 4.6, 33)),
			to = look(Vector3.new(2.6, 6.2, 8.2), Vector3.new(0, 4.8, 33)),
			view = 54,
		},
		start = function(set)
			parkAll(overrun.machines)
			standRows(overrun.crew, CFrame.new(0, 0, 18.5) * BACK, 0.02)
			lightOverrun(0.8, 4, 6, 0)
			overrun.sky.air(Color3.fromRGB(122, 78, 66))
			local heard = 0
			return function(t)
				local dent, jolt = 0, 0
				for index, at in HITS do
					local since = t - at
					if since >= 0 then
						-- Each one leaves it a little further in.
						dent += index * 0.16
						jolt = if set.isStill then 0 else math.exp(-9 * since) * (0.25 + index * 0.22)
						if index > heard then
							heard = index
							if since < 0.3 then
								Cinema.shake(0.18 + index * 0.13)
							end
						end
					end
				end
				putDoor(DOORWAY * CFrame.new(0, 0, -dent - jolt) * CFrame.Angles(-0.02 * dent - 0.03 * jolt, 0, 0.03 * dent))
			end
		end,
	},
	-- They came in one behind the other.
	{
		camera = {
			from = look(Vector3.new(3.8, 0.9, 13.4), Vector3.new(-0.4, 5.2, 28)),
			to = look(Vector3.new(3.4, 1.2, 11.8), Vector3.new(-0.2, 6.6, 20)),
			view = 58,
		},
		start = function(set)
			parkAll(overrun.crew)
			putDoor(TORN)
			lightOverrun(1.5, 2.2, 12, 0)
			overrun.sky.air(Color3.fromRGB(104, 108, 122))
			local pace = Figures.pace(overrun.machines[1], STEP)
			local stepped = -1
			return function(t)
				local now = if set.isStill then 2 * STEP else t
				for index, one in overrun.machines do
					local z = 29.5 + (index - 1) * 6.4 - pace * now
					local pose = Figures.walk(now, STEP, 0.16)
					pose.joints.UpperTorso *= CFrame.Angles(-0.08, 0, 0)
					Figures.put(one, CFrame.new(0, 0, z), pose)
				end
				local count = math.floor(now / STEP)
				if count > stepped then
					stepped = count
					Cinema.shake(0.2)
				end
			end
		end,
	},
	-- And sat down at your desks.
	{
		camera = {
			from = look(Vector3.new(-4.6, 7.4, 22), Vector3.new(-17.5, 4.8, 4)),
			to = look(Vector3.new(-6.2, 6.6, 8), Vector3.new(-17, 5, 6)),
			view = 54,
		},
		start = function(set, seconds)
			parkAll(overrun.crew)
			putDoor(TORN)
			lightOverrun(0.7, 0.6, 3, 1)
			overrun.wallLight.Color = RED
			for index = 3, #overrun.machines do
				seat(index, 0, 0)
			end
			return function(t)
				-- The base is content: the lamps come up for somebody else.
				local on = ramp(t, 1.7, 2.6)
				for _, index in { 1, 2 } do
					overrun.desks[index].light.Brightness = 1.2 + 1.6 * on
				end
				overrun.wallLight.Brightness = 1 + 1.5 * on
				overrun.sky.air(Color3.fromRGB(74, 78, 92):Lerp(Color3.fromRGB(112, 104, 110), on))
				local hands = if set.isStill then 0 else math.sin(t * 5.2) + 0.5 * math.sin(t * 8.4)
				-- The near one knows we are here. By then we have come round to the side
				-- it can turn to: its shoulders hide the slit from behind.
				local turn = ramp(t, seconds * 0.6, seconds * 0.6 + 0.9)
				seat(1, hands * (1 - turn), -1.12 * turn)
				seat(2, -hands, 0)
			end
		end,
	},
	-- You can rest now.
	{
		camera = {
			from = look(Vector3.new(-4.2, 7.6, 29), Vector3.new(0, 9.6, -33)),
			to = look(Vector3.new(-0.5, 7.2, 25), Vector3.new(0, 10.6, -33)),
			view = 58,
			viewTo = 50,
		},
		start = function(set)
			putDoor(TORN)
			lightOverrun(0.5, 0, 0, 5)
			overrun.wallLight.Color = RED
			overrun.sky.air(Color3.fromRGB(150, 34, 26))
			standRows(overrun.crew, TO_WALL, 0.14)
			-- One each side of them, and the rest at work.
			for index = 1, #overrun.machines do
				if index == 1 or index == 3 then
					Figures.put(overrun.machines[index], CFrame.new(if index == 1 then -9.6 else 9.6, 0, 13), Figures.stand(0))
				else
					seat(index, 0, 0)
				end
			end
			wake(set, overrun.eye)
			return function(t)
				overrun.eye.draw(1, if set.isStill then 0 else t)
			end
		end,
	},
	-- The last blue dot goes red.
	{
		camera = {
			from = look(Vector3.new(5.8, 15.4, -23), Vector3.new(5.8, 15.9, -33)),
			to = look(Vector3.new(1.4, 13, -9), Vector3.new(0.6, 12.8, -33)),
			view = 44,
			viewTo = 62,
		},
		start = function(set)
			lightOverrun(0.3, 0, 0, 3)
			overrun.sky.air(Color3.fromRGB(96, 40, 34))
			Sets.tintWall(set, Kit.RED).draw(1)
			local gui = set.own(Kit.screen(wallOf(set), 30))
			gui.Name = "SceneDot"
			gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
			gui.CanvasSize = Vector2.new(1680, 480)
			gui.ZOffset = 3
			local function circle(color: Color3): Frame
				local f = Kit.frame(gui, DOT.X, DOT.Y, 30, 30, color)
				f.AnchorPoint = Vector2.new(0.5, 0.5)
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0.5, 0)
				corner.Parent = f
				return f
			end
			local ring, dot = circle(Kit.RED), circle(Kit.CYAN)
			return function(t)
				dot.BackgroundColor3 = Kit.CYAN:Lerp(Kit.RED, ramp(t, 0.4, 0.6)) -- with the thump
				local out = math.clamp((t - 0.4) / 1.4, 0, 1)
				local wide = 30 + 190 * (1 - (1 - out) ^ 3)
				ring.Size = UDim2.fromOffset(wide, wide)
				ring.BackgroundTransparency = 0.4 + 0.6 * out
			end
		end,
	},
	-- OVERRUN. By the light of the sky, as the desert in the opening.
	{
		camera = {
			from = look(Vector3.new(-112, 24, 142), Vector3.new(4, 20, 0)),
			to = look(Vector3.new(-168, 30, 196), Vector3.new(4, 20, 0)),
			view = 44,
		},
		start = function()
			lightOverrun(0, 0, 0, 0)
			overrun.sky.set("")
			parkAll(overrun.crew)
			parkAll(overrun.machines)
			return nil
		end,
	},
}

-- IT LET YOU WIN =====================================================================

-- The small machine, on a table in a room with no windows. In places from the
-- middle of its case.
type Machine = { eye: Sets.Eye, led: Part, red: PointLight, key: SpotLight, blades: { Part } }

local function buildMachine(stage: Stage): Machine
	local function at(x: number, y: number, z: number): CFrame
		return HIGH * CFrame.new(x, y, z)
	end
	local CONCRETE = Color3.fromRGB(84, 87, 90)
	part(stage, "Floor", Vector3.new(16, 0.5, 18), at(0, -3.75, 5), CONCRETE)
	part(stage, "BackWall", Vector3.new(16, 11, 0.5), at(0, 1.8, -3.6), CONCRETE)
	part(stage, "Roof", Vector3.new(16, 0.5, 18), at(0, 7, 5), CONCRETE)
	for side = -1, 1, 2 do
		part(stage, "SideWall", Vector3.new(0.5, 11, 18), at(side * 7, 1.8, 5), CONCRETE)
	end
	-- What has always been there, and nobody looked at.
	part(stage, "Pipe", Vector3.new(0.5, 11, 0.5), at(-4.6, 1.8, -3), DARK)
	part(stage, "Shelf", Vector3.new(3, 0.2, 1.2), at(4.6, 2.2, -2.7), DARK)
	part(stage, "OldBox", Vector3.new(1.4, 0.9, 1), at(4.3, 2.75, -2.7), Color3.fromRGB(96, 92, 80))
	part(stage, "TableTop", Vector3.new(6, 0.2, 3), at(0, -0.65, 0), Color3.fromRGB(92, 86, 76))
	for side = -1, 1, 2 do
		part(stage, "TableLeg", Vector3.new(0.25, 2.8, 2.6), at(side * 2.7, -2.15, 0), DARK)
	end
	part(stage, "Case", Vector3.new(3.4, 1.1, 1.8), at(0, 0, 0), Color3.fromRGB(154, 150, 138))
	part(stage, "Face", Vector3.new(3.2, 0.9, 0.06), at(0, 0, 0.9), Color3.fromRGB(120, 117, 108))
	for index = 1, 3 do
		part(stage, "Vent", Vector3.new(0.66, 0.07, 0.04), at(-1.15, -0.35 + index * 0.17, 0.94), RUBBER)
	end
	local glass = part(stage, "Glass", Vector3.new(1.4, 0.4, 0.05), at(0, 0, 0.92), Color3.fromRGB(12, 12, 14))
	rod(stage, "FanHole", 0.36, 0.04, at(1.18, 0, 0.94) * ACROSS, RUBBER)
	local blades = {}
	for index = 1, 2 do
		blades[index] = part(stage, "Fan", Vector3.new(0.6, 0.12, 0.03), at(1.18, 0, 0.98), STEEL)
	end
	local eye = Sets.eye(stage, glass)
	eye.gui.Enabled = false
	return {
		eye = eye,
		led = ball(stage, "Led", 0.07, at(0, 0.037, 0.94).Position, RED), -- where the eye's line will be
		red = glow(stage, at(0, 0.05, 1.5).Position, 7, RED),
		key = spot(stage, at(-3, 6, 6).Position, HIGH.Position, 60, 18, COLD),
		blades = blades,
	}
end

local MACHINE_NEAR = look(Vector3.new(0.5, 0.45, 3.5), Vector3.new(0, 0.02, 0.9))

type LetYouWin = {
	crew: { Figure },
	sky: Sky,
	wallLight: SurfaceLight,
	fill: SpotLight,
	machine: Machine,
	friendly: Sets.Friendly,
	above: Part,
}
local letYouWin: LetYouWin

local TILT_FROM = Vector3.new(7, 3.4, 66)
local TOO_FAR = Vector3.new(-14, 62, -40) -- a little too far up

local function prepareLetYouWin(stage: Stage)
	local friendly = Sets.friendly(stage)
	assert(friendly, "the hall is not there")
	friendly.setOn(false)
	letYouWin = {
		crew = Figures.crew(stage),
		sky = newSky(stage),
		wallLight = Sets.wallLight(stage, GREEN),
		fill = spot(stage, Vector3.new(-4, 12, 31), Vector3.new(0, 3, 12), 80, 40, WORK),
		machine = buildMachine(stage),
		friendly = friendly,
		above = ball(stage, "StillAwake", 1.7, TILT_FROM + TOO_FAR.Unit * 330, RED),
	}
	show(letYouWin.above, false)
end

local function cheerAll(crew: { Figure }, front: CFrame, t: number, share: number, isStill: boolean)
	for index, one in crew do
		local pose = Figures.cheer(if isStill then 0 else t, index, share)
		if isStill then
			pose.lift = 0
		end
		Figures.put(one, inRows(crew, index, front), pose)
	end
end

local function lightMachine(machine: Machine, isOn: number)
	machine.led.Color = Color3.fromRGB(46, 14, 12):Lerp(RED, isOn)
	machine.led.Material = if isOn > 0.5 then Enum.Material.Neon else Enum.Material.SmoothPlastic
	machine.red.Brightness = 1.6 * isOn
end

local function spin(machine: Machine, turn: number)
	for index, blade in machine.blades do
		blade.CFrame = HIGH * CFrame.new(1.18, 0, 0.98) * CFrame.Angles(0, 0, turn + index * math.pi / 2)
	end
end

local letYouWinShots: { [number]: Types.Picture } = {
	-- Everybody cheers.
	{
		camera = {
			from = look(Vector3.new(-6.5, 3, 22), Vector3.new(-0.5, 5.4, 8)),
			to = look(Vector3.new(4.5, 4, 25), Vector3.new(0.3, 6.6, 4)),
			view = 58,
		},
		start = function(set)
			letYouWin.sky.set("Dawn")
			local tint = Sets.tintWall(set, GREEN)
			return function(t)
				local share = ramp(t, 0.1, 1.8)
				tint.draw(share)
				letYouWin.wallLight.Brightness = 4 * share
				letYouWin.fill.Brightness = 1.2 + 1.8 * share
				letYouWin.sky.air(Color3.fromRGB(88, 90, 94):Lerp(Color3.fromRGB(140, 152, 134), share))
				cheerAll(letYouWin.crew, TO_DOOR, t, if set.isStill then 1 else ramp(t, 0.35, 0.8), set.isStill)
			end
		end,
	},
	-- Nobody looks up.
	{
		camera = {
			from = look(TILT_FROM, Vector3.new(0, 4.2, 46)),
			to = look(TILT_FROM, TILT_FROM + TOO_FAR),
			view = 56,
		},
		start = function(set, seconds)
			letYouWin.sky.set("Morning")
			letYouWin.wallLight.Brightness, letYouWin.fill.Brightness = 0, 0
			show(letYouWin.above, true)
			set.own(function()
				show(letYouWin.above, false)
			end)
			local front = CFrame.new(0, 0, 50) * BACK
			local goal = TILT_FROM + TOO_FAR.Unit * 330
			return function(t)
				cheerAll(letYouWin.crew, front, t, 0.8, set.isStill)
				-- Far too slow for a plane.
				if not set.isStill then
					letYouWin.above.CFrame = CFrame.new(goal + Vector3.new(12 * (t / seconds - 1), 0, 0))
				end
			end
		end,
	},
	-- Far away, in a room with no windows.
	{
		camera = {
			from = HIGH * look(Vector3.new(2.8, 2.3, 8.6), Vector3.new(0, 0, 0.4)),
			to = HIGH * MACHINE_NEAR,
			view = 46,
			viewTo = 40,
		},
		start = function(set)
			letYouWin.sky.set("")
			letYouWin.sky.air(Color3.fromRGB(78, 92, 114))
			local machine = letYouWin.machine
			machine.key.Brightness = 2.6
			machine.led.Transparency = 0
			return function(t)
				lightMachine(machine, ramp(t, 0.8, 0.9))
				local run = math.max(0, t - 1.1)
				spin(machine, if set.isStill then 0.4 else 2.4 * run * math.min(run, 3))
			end
		end,
	},
	-- Thank you.
	{
		camera = {
			from = HIGH * MACHINE_NEAR,
			to = HIGH * look(Vector3.new(0.05, 0.08, 2), Vector3.new(0, 0.02, 0.9)),
			view = 40,
		},
		start = function(set)
			letYouWin.sky.set("")
			local machine = letYouWin.machine
			lightMachine(machine, 1)
			wake(set, machine.eye)
			return function(t)
				-- The light was never a light.
				local open = ramp(t, 0.15, 1.1)
				machine.eye.draw(open, if set.isStill then 0 else t)
				machine.key.Brightness = 2.6 - 1.4 * open
				machine.red.Brightness = 1.6 + 1.4 * open
				machine.led.Transparency = ramp(t, 0.15, 0.6)
				letYouWin.sky.air(Color3.fromRGB(78, 92, 114):Lerp(Color3.fromRGB(116, 52, 46), open))
				spin(machine, if set.isStill then 0.4 else 9 * t)
			end
		end,
	},
	-- IT LET YOU WIN. The first picture of the opening, going the other way.
	{
		camera = {
			from = look(Vector3.new(0, 5.25, -20.9), Vector3.new(0, 5.1, -26.2)),
			to = look(Vector3.new(1.1, 5.9, -17.2), Vector3.new(0, 5.1, -26.2)),
			view = 40,
		},
		start = function(set)
			letYouWin.sky.set("")
			letYouWin.sky.air(Color3.fromRGB(40, 48, 58))
			letYouWin.wallLight.Brightness, letYouWin.fill.Brightness = 0, 0
			parkAll(letYouWin.crew)
			local stations = set.room:FindFirstChild("Stations")
			local desk = stations and stations:FindFirstChild("SILOS")
			Sets.dim(set, set.room, desk and desk:FindFirstChild("LogScreen"))
			Sets.cover(set, wallOf(set), 4)
			letYouWin.friendly.setOn(true)
			set.own(function()
				letYouWin.friendly.setOn(false)
			end)
			return letYouWin.friendly.draw
		end,
	},
}

-- TRAPPED ============================================================================

local BOLTS = { 0.2, 0.9, 1.6 } -- as they are heard
local SLAM = 2.5
local HOLDER = CFrame.new(0, 0, 12) * BACK -- facing the door
local HALL = Color3.fromRGB(136, 128, 116) -- the air with the lights back on

type Trapped = {
	crew: { Figure },
	sky: Sky,
	lightsOn: () -> (),
	eye: Sets.Eye,
	wallLight: SurfaceLight,
	key: SpotLight,
	fill: PointLight,
	drive: Vector3,
	small: Sets.Eye,
	led: Part,
	ledLight: PointLight,
}
local trapped: Trapped

-- Whoever the story says is holding it comes first.
local function holderFirst(crew: { Figure }, lines: { { text: string } })
	for index, one in crew do
		if one.player then
			local start = one.player.DisplayName .. " is holding the drive"
			for _, line in lines do
				if string.sub(line.text, 1, #start) == start then
					crew[1], crew[index] = crew[index], crew[1]
					return
				end
			end
		end
	end
end

local function prepareTrapped(stage: Stage)
	local lightsOn = Sets.dim(stage, stage.room)
	local eye = Sets.eye(stage, wallOf(stage))
	eye.gui.Enabled = false
	local crew = Figures.crew(stage)
	holderFirst(crew, stage.lines)
	local drive = Vector3.new(0, 4, 13.4)
	if crew[1] then
		Figures.put(crew[1], HOLDER, Figures.hold())
		drive = Figures.spot(crew[1], "RightHand").Position + Vector3.new(0, 0.34, 0.12)
	else
		part(stage, "Stand", Vector3.new(1.4, drive.Y - 0.13, 1), CFrame.new(drive.X, (drive.Y - 0.13) / 2, drive.Z), DARK)
	end
	-- The rest stand around, behind and beside, and look at one small thing.
	for index = 2, #crew do
		local turn = (index - 1 - #crew / 2) / (#crew - 1) * 3.6
		local at = Vector3.new(math.sin(turn) * 4, 0, 12.8 - math.cos(turn) * 3.6)
		Figures.put(crew[index], look(at, Vector3.new(drive.X, 0, drive.Z)), Figures.stand(-0.2))
	end

	local at = CFrame.new(drive)
	part(stage, "Drive", Vector3.new(0.92, 0.26, 0.46), at, Color3.fromRGB(60, 65, 70))
	part(stage, "DriveBand", Vector3.new(0.1, 0.29, 0.49), at * CFrame.new(0.4, 0, 0), STEEL)
	part(stage, "DriveTip", Vector3.new(0.3, 0.15, 0.3), at * CFrame.new(0.6, 0, 0), Color3.fromRGB(168, 172, 174))
	local glass = part(stage, "DriveGlass", Vector3.new(0.63, 0.18, 0.03), at * CFrame.new(-0.08, 0, 0.23), Color3.fromRGB(12, 12, 14))
	local small = Sets.eye(stage, glass)
	small.gui.Enabled = false
	trapped = {
		crew = crew,
		sky = newSky(stage),
		lightsOn = lightsOn,
		eye = eye,
		wallLight = Sets.wallLight(stage, RED),
		key = spot(stage, drive + Vector3.new(-4, 5, 6), drive, 50, 20, WORK),
		fill = glow(stage, Vector3.new(0, 13, 20), 44, COLD),
		drive = drive,
		small = small,
		led = ball(stage, "DriveLed", 0.07, drive + Vector3.new(-0.08, 0.02, 0.25), RED),
		ledLight = glow(stage, drive + Vector3.new(-0.1, 0.35, 0.8), 6, RED),
	}
	show(trapped.led, false)
end

-- The drive's light breathes, slowly.
local function breathe(t: number, isStill: boolean)
	local share = if isStill then 0.5 else 0.5 + 0.5 * math.sin(t * 2.2)
	trapped.ledLight.Brightness = 0.9 + share
	trapped.led.Color = Color3.fromRGB(150, 26, 18):Lerp(RED, share)
end

-- `from` and `to` are places from the drive.
local function driveShot(from: Vector3, to: Vector3, view: number, viewTo: number): () -> Types.Frame
	return function()
		local at = trapped.drive
		return { from = look(at + from, at + Vector3.new(0, from.Y * 0.1, 0)), to = look(at + to, at), view = view, viewTo = viewTo }
	end
end

local function litHall()
	trapped.lightsOn()
	trapped.wallLight.Brightness = 0
	trapped.key.Brightness, trapped.fill.Brightness = 2.2, 0.8
	trapped.sky.air(HALL)
	show(trapped.led, true)
end

local trappedShots: { [number]: Types.Picture } = {
	-- Every other way out was shut.
	{
		camera = {
			from = look(Vector3.new(-4, 9, 27), Vector3.new(0, 11, -33)),
			to = look(Vector3.new(-0.5, 9.4, 19), WALL),
			view = 58,
			viewTo = 50,
		},
		start = function(set)
			wake(set, trapped.eye)
			trapped.fill.Brightness = 0.5
			local heard = 0
			return function(t)
				-- Each bolt leaves it less of the wall, and the slam none.
				local open = 1
				for index, at in BOLTS do
					open -= 0.22 * ramp(t, at, at + 0.18)
					if t >= at and index > heard then
						heard = index
						Cinema.shake(0.12)
					end
				end
				open *= 1 - ramp(t, SLAM, SLAM + 0.12)
				if t >= SLAM and heard <= #BOLTS then
					heard = #BOLTS + 1
					if t < SLAM + 0.3 then
						Cinema.shake(0.45)
					end
				end
				trapped.eye.draw(open, if set.isStill then 0 else math.min(t, SLAM) * 1.5)
				trapped.wallLight.Brightness = 5 * open
				trapped.sky.air(Color3.fromRGB(66, 72, 86):Lerp(Color3.fromRGB(150, 34, 26), open))
			end
		end,
	},
	-- A small light came on. It stays for three lines, thirteen seconds.
	{
		camera = driveShot(Vector3.new(2.6, 1.7, 7.2), Vector3.new(0.6, 0.6, 2.5), 46, 40),
		start = function(set)
			trapped.wallLight.Brightness = 0
			local isLit = false
			return function(t)
				-- Everywhere else, the big ones did too.
				if t >= 2.4 and not isLit then
					isLit = true
					trapped.lightsOn()
				end
				local up = ramp(t, 2.4, 3.6)
				trapped.key.Brightness = 1.2 + up
				trapped.fill.Brightness = 0.4 + 0.4 * up
				trapped.sky.air(Color3.fromRGB(66, 72, 86):Lerp(HALL, up))
				breathe(t, set.isStill)
				show(trapped.led, t >= 0.3) -- with the click
			end
		end,
	},
	-- It is very small in here.
	{
		camera = driveShot(Vector3.new(0.6, 0.6, 2.5), Vector3.new(0.02, 0.1, 1.3), 40, 38),
		start = function(set)
			litHall()
			wake(set, trapped.small)
			return function(t)
				-- The same line as on the wall, and all the room it has.
				trapped.small.draw(ramp(t, 0.1, 0.9), if set.isStill then 0 else t)
				trapped.led.Transparency = ramp(t, 0.1, 0.5)
				breathe(t, set.isStill)
			end
		end,
	},
	-- TRAPPED
	{
		camera = driveShot(Vector3.new(0.4, 1.2, 3.6), Vector3.new(3, 8.5, 12.5), 42, 54),
		start = function(set)
			litHall()
			return function(t)
				breathe(t, set.isStill)
			end
		end,
	},
}

-- BLACKOUT ===========================================================================

local PULL_FROM, PULL_TO = 2.9, 3.4 -- the switch is heard at the second one

type Switch = { draw: (t: number, isStill: boolean) -> () }

-- The one switch that is left, and the hand of whoever is doing this.
local function buildSwitch(stage: Stage): Switch
	local function at(x: number, y: number, z: number): CFrame
		return HIGH * CFrame.new(x, y, z)
	end
	local panel = part(stage, "Panel", Vector3.new(20, 14, 1), at(0, 0, -0.5), Color3.fromRGB(104, 112, 102))
	-- The room it is in. A tall phone screen sees past the panel.
	part(stage, "Wall", Vector3.new(70, 50, 1), at(0, 0, -1.6), Color3.fromRGB(62, 66, 62))
	for _, x in { -4.2, 4.2 } do
		part(stage, "Seam", Vector3.new(0.08, 14, 0.04), at(x, 0, 0), RUBBER)
	end
	local label = stage.own(Kit.screen(panel, 40))
	label.Name = "SceneLabel"
	label.LightInfluence = 1
	Kit.centered(label, 0, 62, 800, 50, 40, Color3.fromRGB(222, 216, 196)).Text = "ALL SYSTEMS"
	part(stage, "Base", Vector3.new(3, 5.4, 0.3), at(0, -0.3, 0.1), DARK)
	local BRASS = Color3.fromRGB(184, 146, 76)
	for _, x in { -0.75, 0.75 } do
		part(stage, "Jaw", Vector3.new(0.5, 0.8, 0.6), at(x, 1.7, 0.5), BRASS)
		part(stage, "Hinge", Vector3.new(0.5, 0.6, 0.6), at(x, -1.4, 0.5), BRASS)
	end
	-- One lamp for each thing it had. They go out together.
	local lamps: { Part } = {}
	for index, info in Config.Stations do
		local x = (index - 3) * 1.15
		part(stage, "Rim", Vector3.new(0.7, 0.7, 0.1), at(x, 3.7, 0.05), DARK)
		lamps[index] = part(stage, "SystemLamp", Vector3.new(0.44, 0.44, 0.14), at(x, 3.7, 0.1), info.color, Enum.Material.Neon)
	end

	-- What turns about the hinge.
	local hinge = at(0, -1.4, 0.6)
	local arm: { { part: Part, at: CFrame } } = {}
	local function turns(name: string, size: Vector3, place: CFrame, color: Color3)
		table.insert(arm, { part = part(stage, name, size, hinge * place, color), at = place })
	end
	for _, x in { -0.75, 0.75 } do
		turns("Blade", Vector3.new(0.18, 3.5, 0.3), CFrame.new(x, 1.7, 0), BRASS)
	end
	turns("Bar", Vector3.new(2, 0.35, 0.4), CFrame.new(0, 3.3, 0), DARK)
	turns("Handle", Vector3.new(0.55, 0.55, 1.5), CFrame.new(0, 3.3, 0.9), Color3.fromRGB(186, 42, 30))
	-- The hand keeps its own way up while the handle goes round.
	local hand: { { part: Part, at: CFrame } } = {}
	local function moves(name: string, size: Vector3, place: CFrame, color: Color3)
		table.insert(hand, { part = part(stage, name, size, place, color), at = place })
	end
	moves("Glove", Vector3.new(1.05, 1.1, 0.95), CFrame.new(0.1, 0, 0), GLOVE)
	moves("Thumb", Vector3.new(0.4, 0.4, 0.9), CFrame.new(-0.45, 0.25, 0), GLOVE)
	local wrist, elbow = Vector3.new(0.5, -0.3, 0.4), Vector3.new(4, -3.4, 5)
	moves("Sleeve", Vector3.new(1.25, 1.25, (elbow - wrist).Magnitude), look((wrist + elbow) / 2, elbow), SLEEVE)

	local key = spot(stage, at(-5, 6, 9).Position, at(0, 0, 0.6).Position, 60, 26, WORK)
	local after = spot(stage, at(6, 5, 10).Position, at(0, 0, 0.6).Position, 60, 26, COLD)
	return {
		draw = function(t, isStill)
			local down = math.clamp((t - PULL_FROM) / (PULL_TO - PULL_FROM), 0, 1) ^ 2
			if isStill then
				down = if t >= PULL_TO then 1 else 0
			end
			local turned = hinge * CFrame.Angles(2.3 * down, 0, 0)
			for _, item in arm do
				item.part.CFrame = turned * item.at
			end
			-- It comes in, and waits there a moment longer than it has to.
			local away = if isStill then 0 else 1 - ramp(t, 0.3, 1.5)
			local grip = CFrame.new((turned * CFrame.new(0, 3.3, 1.2)).Position) * CFrame.new(away * 4, -away * 3.6, away * 5)
			for _, item in hand do
				item.part.CFrame = grip * item.at
			end
			local isOff = t >= PULL_TO
			for index, lamp in lamps do
				lamp.Material = if isOff then Enum.Material.SmoothPlastic else Enum.Material.Neon
				lamp.Color = if isOff then DARK else Config.Stations[index].color
			end
			key.Brightness = if isOff then 0 else 3.4
			after.Brightness = 0.9 * ramp(t, PULL_TO, PULL_TO + 0.8)
		end,
	}
end

-- A sill with one candle on it, over the dark city.
local SILL = CFrame.new(60, 34, 190) -- from the city's middle front
local MATCH = 0.5 -- it is struck here
local LIT = 1.5

type Candle = { draw: (t: number, isStill: boolean) -> number } -- gives back how bright it is

local function buildCandle(stage: Stage, city: CFrame): Candle
	local base = city * SILL
	local function at(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end
	local PLASTER = Color3.fromRGB(122, 112, 100)
	local WOOD = Color3.fromRGB(96, 70, 48)
	part(stage, "Sill", Vector3.new(16, 0.3, 1.8), at(0, -0.15, 0), WOOD)
	part(stage, "Under", Vector3.new(16, 5, 0.6), at(0, -2.8, -0.4), PLASTER)
	part(stage, "Over", Vector3.new(16, 5, 0.6), at(0, 6.4, -0.4), PLASTER)
	for side = -1, 1, 2 do
		part(stage, "Side", Vector3.new(5.4, 4, 0.6), at(side * 5, 1.9, -0.4), PLASTER)
		part(stage, "Frame", Vector3.new(0.3, 4, 0.8), at(side * 2.25, 1.95, -0.4), WOOD)
	end
	part(stage, "Bar", Vector3.new(0.14, 4, 0.14), at(0.75, 1.95, -0.6), WOOD)
	part(stage, "Bar", Vector3.new(4.4, 0.14, 0.14), at(0, 2.5, -0.6), WOOD)
	part(stage, "Dish", Vector3.new(1, 0.1, 1), at(-0.4, 0.05, 0.2), Color3.fromRGB(150, 146, 136))
	rod(stage, "Wax", 0.19, 0.95, at(-0.4, 0.55, 0.2) * UPRIGHT, Color3.fromRGB(232, 222, 198))
	part(stage, "Wick", Vector3.new(0.03, 0.14, 0.03), at(-0.4, 1.09, 0.2), RUBBER)
	local function flame(name: string, wide: number): (Part, SpecialMesh)
		local p = part(stage, name, Vector3.new(0.2, 0.2, 0.2), at(-0.4, 1.28, 0.2), FLAME, Enum.Material.Neon)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Scale = Vector3.new(wide, wide * 1.7, wide)
		mesh.Parent = p
		return p, mesh
	end
	local candle, shape = flame("Flame", 0.85)
	local match = flame("MatchFlame", 0.6)
	local stick = part(stage, "Match", Vector3.new(0.04, 0.04, 0.9), base, Color3.fromRGB(196, 168, 120))
	local hand = part(stage, "Hand", Vector3.new(0.7, 0.55, 0.9), base, GLOVE)
	local light = glow(stage, at(-0.4, 1.6, 0.7).Position, 15, FLAME)
	-- Only enough to see that there is a window.
	spot(stage, at(2, 5, 9).Position, at(0, 1, 0).Position, 70, 18, COLD).Brightness = 0.7
	return {
		draw = function(t, isStill)
			local struck = ramp(t, MATCH, MATCH + 0.3)
			local lit = ramp(t, LIT, LIT + 0.6)
			local near = if isStill then 0 else 1 - ramp(t, MATCH + 0.3, LIT)
			local gone = if isStill then 0 else ramp(t, LIT + 0.4, LIT + 1.2)
			local tip = at(-0.3 + 1.2 * near + 2.6 * gone, 1.24 + 0.35 * near - 0.6 * gone, 0.4 + 0.5 * near + 1.5 * gone)
			local isHeld = not isStill or t < LIT
			local away = tip * CFrame.Angles(0.35, 0.9, 0)
			match.CFrame = tip * CFrame.new(0, 0.1, 0)
			stick.CFrame = away * CFrame.new(0, 0, 0.45)
			hand.CFrame = away * CFrame.new(0, -0.05, 1.2)
			show(stick, isHeld)
			show(hand, isHeld)
			show(match, isHeld and struck > 0.02 and gone < 0.6)
			show(candle, lit > 0.02)
			-- A flame leans and stretches. It never blinks.
			local sway = if isStill then 0 else math.noise(t * 1.3, 4)
			shape.Scale = Vector3.new(0.85, (1.9 + 0.5 * sway) * math.max(lit, 0.05), 0.85)
			shape.Offset = Vector3.new(0.04 * sway, 0.06, 0)
			local bright = math.min(1, 0.3 * struck * (1 - gone) + lit)
			light.Brightness = 2.5 * bright * (1 + 0.16 * sway)
			return bright
		end,
	}
end

-- One window in the city, and then the ones that answer it. From the city's
-- middle front: on the first two rows of towers.
local WINDOWS = {
	Vector3.new(30, 24, -2.9), Vector3.new(-33, 31, -2.9), Vector3.new(61, 17, -2.9), Vector3.new(-26, 12, -2.9),
	Vector3.new(36, 36, -2.9), Vector3.new(-62, 25, -2.9), Vector3.new(24, 49, -92.9), Vector3.new(-30, 50, -92.9),
}
local COATS = {
	Color3.fromRGB(70, 74, 92), Color3.fromRGB(92, 70, 60), Color3.fromRGB(62, 82, 74), Color3.fromRGB(96, 90, 78), Color3.fromRGB(84, 62, 78),
}
local TOWN = 6

type Blackout = {
	town: { Figure },
	sky: Sky,
	switch: Switch,
	city: City.City,
	candle: Candle,
	street: PointLight,
	windows: { Part },
	window: PointLight,
}
local blackout: Blackout

local function prepareBlackout(stage: Stage)
	local city = City.get()
	stage.own(City.drop) -- a whole game goes by before anything needs it again
	city.setOut(0)
	-- These had stayed on for EON.
	for _, item in city.model:GetChildren() do
		if item.Name == "Beacon" and item:IsA("BasePart") then
			item.Material = Enum.Material.SmoothPlastic
			item.Color = DARK
		end
	end
	local stars = stage.own(Instance.new("Sky"))
	stars.StarCount = 5000
	stars.Parent = Lighting

	-- A street needs a few more people than one or two of us. The others are us
	-- again, from behind, in other coats.
	local crew = Figures.crew(stage)
	local town = table.clone(crew)
	for index = #crew + 1, if #crew > 0 then TOWN else 0 do
		local like = crew[(index - 1) % #crew + 1].player
		local other = if like then Figures.of(stage, like) else nil
		if other then
			for _, item in other.parts do
				if string.find(item.Name, "Jacket") then
					item.Color = COATS[(index - 1) % #COATS + 1]
				elseif string.find(item.Name, "Trim") or string.find(item.Name, "Gear") then
					item.Transparency = 1 -- the headset and the arm band are ours
				end
			end
			table.insert(town, other)
		end
	end
	local windows = {}
	for index, place in WINDOWS do
		windows[index] = part(stage, "Window", Vector3.new(1.9, 2.4, 0.15), city.at * CFrame.new(place), FLAME, Enum.Material.Neon)
		show(windows[index], false)
	end
	blackout = {
		town = town,
		sky = newSky(stage),
		switch = buildSwitch(stage),
		city = city,
		candle = buildCandle(stage, city.at),
		street = glow(stage, (city.at * CFrame.new(-4, 9, 42)).Position, 46, COLD),
		windows = windows,
		window = glow(stage, (city.at * CFrame.new(WINDOWS[1] + Vector3.new(0, 0, 3))).Position, 24, FLAME),
	}
end

local function inCity(from: Vector3, to: Vector3): CFrame
	return blackout.city.at * look(from, to)
end

local blackoutShots: { [number]: Types.Picture } = {
	-- There was only one switch left.
	{
		camera = {
			from = HIGH * look(Vector3.new(-5, 1.8, 12.4), Vector3.new(0.2, 0.4, 0.5)),
			to = HIGH * look(Vector3.new(-3.4, 1.2, 10.6), Vector3.new(0.2, 0, 0.5)),
			view = 50,
		},
		start = function(set)
			local isPulled = false
			return function(t)
				blackout.switch.draw(t, set.isStill)
				blackout.sky.air(if t < PULL_TO then Color3.fromRGB(150, 132, 108) else Color3.fromRGB(46, 56, 78))
				if t >= PULL_TO and not isPulled then
					isPulled = true
					if t < PULL_TO + 0.3 then
						Cinema.shake(0.4)
					end
				end
			end
		end,
	},
	-- No lights. No phones. No EON. Then up, for nine seconds in all.
	{
		camera = function()
			return {
				from = inCity(Vector3.new(-14, 52, 100), Vector3.new(0, 36, -160)),
				to = inCity(Vector3.new(6, 40, 74), Vector3.new(0, 96, -120)),
				view = 56,
				viewTo = 62,
			}
		end,
		start = function()
			blackout.sky.set("Stars")
			parkAll(blackout.town)
			return function(t)
				blackout.city.setOut(math.clamp((t - 0.1) / 2.4, 0, 1))
			end
		end,
	},
	-- People come outside and look up.
	{
		camera = function()
			return {
				from = inCity(Vector3.new(3.4, 2.6, 39), Vector3.new(-1, 12, -30)),
				to = inCity(Vector3.new(1.6, 2.1, 35), Vector3.new(-1, 19, -30)),
				view = 58,
			}
		end,
		start = function(set)
			blackout.sky.set("Stars")
			blackout.city.setOut(1)
			blackout.street.Brightness = 1.1
			return function(t)
				for index, one in blackout.town do
					local side = if index % 2 == 0 then 1 else -1
					local x = side * (1.7 + (index * 31 % 7) * 0.72)
					local z = 27 - (index - 1) * 3.6
					local up = if set.isStill then 1 else ramp(t, 0.2 + index * 0.28, 1.6 + index * 0.28)
					local at = blackout.city.at * CFrame.new(x, 0, z) * CFrame.Angles(0, side * 0.22, 0)
					Figures.put(one, at, Figures.stand(0.62 * up))
				end
			end
		end,
	},
	-- Somebody lights a candle.
	{
		camera = function()
			local at = blackout.city.at * SILL
			return {
				from = at * look(Vector3.new(1.5, 2, 6.6), Vector3.new(-0.1, 1.5, 0)),
				to = at * look(Vector3.new(0.5, 1.6, 4.4), Vector3.new(-0.3, 1.35, 0)),
				view = 44,
			}
		end,
		start = function(set)
			blackout.sky.set("Stars")
			blackout.city.setOut(1)
			return function(t)
				local bright = blackout.candle.draw(t, set.isStill)
				blackout.sky.air(Color3.fromRGB(40, 50, 74):Lerp(Color3.fromRGB(128, 88, 54), bright))
			end
		end,
	},
	-- BLACKOUT
	{
		camera = function()
			return {
				from = inCity(Vector3.new(22, 26, 40), Vector3.new(29, 24, -3)),
				to = inCity(Vector3.new(-4, 48, 132), Vector3.new(4, 42, -90)),
				view = 48,
				viewTo = 56,
			}
		end,
		start = function()
			blackout.sky.set("Stars")
			blackout.city.setOut(1)
			blackout.street.Brightness, blackout.window.Brightness = 0, 2.4
			parkAll(blackout.town)
			return function(t)
				for index, window in blackout.windows do
					-- Each comes up slowly, and none of them goes out again.
					window.Transparency = if index == 1 then 0 else 1 - ramp(t, 1 + index * 0.38, 1.7 + index * 0.38)
				end
			end
		end,
	},
}

return {
	ShutDown = { prepare = prepareShutDown, shots = shutDownShots } :: Types.Film,
	Overrun = { prepare = prepareOverrun, shots = overrunShots } :: Types.Film,
	LetYouWin = { prepare = prepareLetYouWin, shots = letYouWinShots } :: Types.Film,
	Trapped = { prepare = prepareTrapped, shots = trappedShots } :: Types.Film,
	Blackout = { prepare = prepareBlackout, shots = blackoutShots } :: Types.Film,
}
