--!strict
-- This player's duty (server/Duty.luau): one very small chip that says what and
-- where, and the building's own hints at the way. There is no trail. The lamps
-- by the right doorway swell twice with a clank from that side, once when the
-- duty is new and once at each doorway after that. Somebody who has stood
-- still or gone the wrong way for a while gets that again, and a few faint marks
-- on the floor for a second. Then nothing.
--
-- Also the voice of command: a line of text, warm where EON's are red.
--
-- One thing at a time: while the line of alarms is up, or what this player was
-- sent to has its marker (CrisisHud.luau), the chip is away. DutyHud.mark() says
-- which alarm is this player's.
-- DutyHud.place(...) puts a floating marker on the screen, or on its edge, clear
-- of everything that has a fixed place there.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Base = require(ReplicatedStorage.Shared.Base)
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.ScreenKit)
local PhaseHud = require(script.Parent.PhaseHud)
local Places = require(ReplicatedStorage.Shared.Places)
local Regions = require(script.Parent.PackRegions)

type Duty = {
	kind: string,
	title: string,
	place: string,
	mark: string,
	x: number,
	y: number,
	z: number,
	near: number,
	urgency: number,
}
type Lamp = { part: BasePart, light: PointLight }

local TICK = 0.25
local TALL = 24
local LOST_SECONDS = 8
local REST_SECONDS = 20 -- between two hints
local MOST_HINTS = 3 -- for one duty
local CLOSER = 4 -- studs that count as getting somewhere
local MARKS = 5
local LINE_SECONDS = 4.5

local JOB = Color3.fromRGB(130, 225, 150)
local WARM = Color3.fromRGB(255, 226, 178)
local OFF = Color3.fromRGB(16, 16, 17)
-- As in HazardHud.luau.
local HAZARDS: { [string]: Color3 } = {
	Fire = Color3.fromRGB(255, 120, 40),
	Bomber = Color3.fromRGB(255, 70, 60),
	Spy = Color3.fromRGB(190, 225, 255),
	Siege = Color3.fromRGB(215, 222, 230),
	Flood = Color3.fromRGB(70, 205, 215),
	Cell = Color3.fromRGB(255, 190, 70),
}

-- Two small lamps on each side of a doorway: where, and which way they look.
type Spots = { toward: Vector3, at: { Vector3 } }
local LAMPS: { [Places.Gate]: { hall: Spots, far: Spots? } } = {
	Garage = {
		hall = { toward = -Vector3.zAxis, at = { Vector3.new(-6.75, 8.4, 32.2), Vector3.new(6.75, 8.4, 32.2) } },
		far = { toward = Vector3.zAxis, at = { Vector3.new(-6.8, 5.6, 34.6), Vector3.new(6.8, 5.6, 34.6) } },
	},
	Water = {
		hall = { toward = -Vector3.xAxis, at = { Vector3.new(41, 7.4, 1.4), Vector3.new(41, 7.4, 8.1) } },
		far = { toward = Vector3.xAxis, at = { Vector3.new(43, 7.4, 1.4), Vector3.new(43, 7.4, 8.1) } },
	},
	Server = {
		hall = { toward = -Vector3.xAxis, at = { Vector3.new(40.6, 8.2, -19.6), Vector3.new(40.6, 8.2, -8.4) } },
		far = { toward = Vector3.xAxis, at = { Vector3.new(42.65, 7.5, -18.8), Vector3.new(42.65, 7.5, -9.2) } },
	},
	-- Set in the floor at the foot of the ladder, and at its top.
	Ladder = {
		hall = { toward = Vector3.yAxis, at = { Vector3.new(37.4, 0.08, 18), Vector3.new(37.4, 0.08, 22.4) } },
		far = { toward = Vector3.yAxis, at = { Vector3.new(30.8, 27.08, 17.4), Vector3.new(30.8, 27.08, 22.6) } },
	},
}

-- The bigger base's doorways, from its list. Lamps go over the opening, where
-- there is always a wall, whatever stands beside it. On a small arm, so that
-- plate on the wall does not swallow them.
local OVER, IN = 0.6, 1 -- up from the opening, and in from its ends
local ARM = 0.75
local EYE = 3 -- a character's middle, up from the floor

local function lampsOver(door: Base.Door, place: Base.Place, spot: Vector3): Spots
	local hole = door.hole
	local isAlongZ = hole.x1 - hole.x0 < hole.z1 - hole.z0
	local axis = if isAlongZ then Vector3.xAxis else Vector3.zAxis
	local middle = Vector3.new((hole.x0 + hole.x1) / 2, 0, (hole.z0 + hole.z1) / 2)
	local side = if (spot - middle):Dot(axis) > 0 then 1 else -1
	-- The room's own wall. Outside there is only the hole to go by.
	local box = hole
	local isRoom = false
	for _, room in Base.Rooms do
		if room.place == place then
			box, isRoom = room.box, true
		end
	end
	local low, high = if isAlongZ then box.x0 else box.z0, if isAlongZ then box.x1 else box.z1
	local face = if (side > 0) == isRoom then low else high
	local y = hole.y1 + OVER
	local at: { Vector3 } = {}
	for _, along in if isAlongZ then { hole.z0 + IN, hole.z1 - IN } else { hole.x0 + IN, hole.x1 - IN } do
		local off = face + side * ARM
		table.insert(at, if isAlongZ then Vector3.new(off, y, along) else Vector3.new(along, y, off))
	end
	return { toward = axis * side, at = at }
end

if Config.BiggerBase then
	-- That doorway is somewhere else now, and has its place in the list.
	LAMPS.Water = nil
	for _, door in Base.Doors do
		local gate = door.name :: Places.Gate
		if LAMPS[gate] then
			continue
		elseif door.isOneWay then
			-- The pole's opening: set in the floor before it, and only at the top.
			local hole = door.hole
			local y, z = hole.y1 + 0.08, hole.z0 - 0.4
			LAMPS[gate] = { hall = { toward = Vector3.yAxis, at = { Vector3.new(hole.x0 + 0.5, y, z), Vector3.new(hole.x1 - 0.5, y, z) } } }
		else
			LAMPS[gate] = { hall = lampsOver(door, door.from, door.near), far = lampsOver(door, door.to, door.far) }
		end
	end
end

local player = Players.LocalPlayer
local current: Duty? = nil
local isLineUp = false
local marked: string? = nil -- what has the one marker

local DutyHud = {}

-- The console or the hazard this player was sent to, if it is one of those.
function DutyHud.mark(): string?
	local duty = current
	return if duty and (duty.kind == "Alarm" or duty.kind == "Hazard") then duty.mark else nil
end

-- Sent to something that is no alarm.
function DutyHud.hasJob(): boolean
	return current ~= nil and DutyHud.mark() == nil
end

-- Whether the line of alarms is up, and what has the marker (CrisisHud.luau).
function DutyHud.setShown(isLine: boolean, mark: string?)
	isLineUp, marked = isLine, mark
end

-- WHERE A MARKER MAY GO, on the whole picture. Read ten times a second at most.
local SPEECH = 70 -- down from the box at the top (StoryScreens.luau)
local HOTBAR = 76 -- up from the bottom (ItemsHud.luau)
-- The thumb buttons' block, from the bottom right corner (View.luau, HazardHud.luau).
local THUMBS_SMALL, THUMBS_LARGE = Vector2.new(178, 230), Vector2.new(270, 280)
local chipGui: ScreenGui? = nil
local chipBox: Frame? = nil
local keep = { left = 0, top = 48, right = 0, bottom = 0, thumbs = nil :: Vector2? }
local keepAt = 0
local NO_BOX = 72
local under = NO_BOX -- the first free line below the box
PhaseHud.follow(function(y)
	under = y
end)

local function isOn(name: string): boolean
	local gui = player:WaitForChild("PlayerGui"):FindFirstChild(name)
	return gui ~= nil and gui:IsA("ScreenGui") and gui.Enabled
end

-- What the camera draws starts inside a phone's notch, and the markers' screen
-- does not: this far apart. Nothing on a screen without one.
local shift = Vector2.zero
local function readKeep(view: Vector2)
	local origin = PhaseHud.origin()
	local from, to = Vector2.zero, view
	if chipGui then
		from = chipGui.AbsolutePosition - origin
		to = from + chipGui.AbsoluteSize
	end
	local bar = PhaseHud.rect()
	keep.left, keep.right = from.X + 10, to.X - 10
	shift = from
	-- The line of alarms can be up without the box.
	keep.top = math.max(48, if bar then bar.Max.Y + 6 elseif under > NO_BOX then under else 0)
	if chipGui and chipGui.Enabled and chipBox then
		keep.top = math.max(keep.top, chipBox.AbsolutePosition.Y - origin.Y + chipBox.AbsoluteSize.Y + 6)
	end
	-- What is being said has the place under the box while it lasts.
	if isOn("StoryMessage") or isOn("CommandVoice") then
		keep.top = math.max(keep.top, under + SPEECH)
	end
	keep.bottom = to.Y - HOTBAR
	keep.thumbs = if UserInputService.PreferredInput == Enum.PreferredInput.Touch
		then to - (if math.min(view.X, view.Y) <= 500 then THUMBS_SMALL else THUMBS_LARGE)
		else nil
end

-- The markers of this frame so far. Emptied before anybody places one.
type Placed = { at: Vector2, half: Vector2 }
local placed: { Placed } = {}
RunService:BindToRenderStep("MarkersClear", Enum.RenderPriority.First.Value, function()
	table.clear(placed)
end)

-- `away` is from the middle of the picture to the thing, `size` the marker's.
function DutyHud.place(away: Vector2, size: Vector2, view: Vector2): Vector2
	if os.clock() - keepAt > 0.1 then
		keepAt = os.clock()
		readKeep(view)
	end
	local middle, half = shift + view / 2, size / 2
	local side = if away.X < 0 then middle.X - keep.left else keep.right - middle.X
	local rise = if away.Y < 0 then middle.Y - keep.top else keep.bottom - middle.Y
	local past = math.max(
		math.abs(away.X) / math.max(20, side - half.X),
		math.abs(away.Y) / math.max(20, rise - half.Y),
		1
	)
	local put = middle + away / past
	local thumbs = keep.thumbs
	if thumbs and put.X + half.X > thumbs.X and put.Y + half.Y > thumbs.Y then
		put = Vector2.new(thumbs.X - half.X - 6, put.Y)
	end
	-- Not on top of one that is already there: under it, or over it at the bottom.
	local step = 1
	for _ = 1, 6 do
		local hit: Placed? = nil
		for _, other in placed do
			if math.abs(other.at.X - put.X) < other.half.X + half.X and math.abs(other.at.Y - put.Y) < other.half.Y + half.Y then
				hit = other
				break
			end
		end
		if not hit then
			break
		end
		local y = hit.at.Y + step * (hit.half.Y + half.Y + 3)
		if step == 1 and y + half.Y > keep.bottom then
			step = -1
			y = hit.at.Y - (hit.half.Y + half.Y + 3)
		end
		put = Vector2.new(put.X, y)
	end
	table.insert(placed, { at = put, half = half })
	return put
end

local function corner(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function layer(name: string, order: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

local function colorOf(duty: Duty): Color3
	if duty.kind == "Hazard" then
		return HAZARDS[duty.mark] or Kit.AMBER
	elseif duty.kind == "Alarm" then
		return if duty.urgency >= 3 then Kit.RED else Kit.AMBER
	elseif duty.kind == "Mission" then
		return Kit.CYAN
	end
	return JOB
end

local function rootPart(): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and not humanoid.SeatPart and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function isBusy(): boolean
	return player:GetAttribute("InPanel") == true or player:GetAttribute("InScene") == true
end

local function plain(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Parent = parent
	return p
end

-- THE BUILDING ---------------------------------------------------------------------

local folder: Folder
local lamps: { [string]: { Lamp } } = {}
local marks: { Part } = {}
local clank: AudioPlayer? = nil
local clankSpot: Attachment

local function buildCues()
	folder = Instance.new("Folder")
	folder.Name = "DutyCues"
	for gate, sides in LAMPS do
		for side, spots in { hall = sides.hall, far = sides.far } do
			local pair: { Lamp } = {}
			local isInFloor = spots.toward.Y > 0.9
			for _, at in spots.at do
				local up = if isInFloor then Vector3.xAxis else Vector3.yAxis
				-- Black glass until it is wanted.
				local p = plain(folder, "WayLamp", Vector3.new(0.34, 0.8, 0.14), CFrame.lookAlong(at, spots.toward, up), OFF)
				local light = Instance.new("PointLight")
				light.Range = 11
				light.Brightness = 0
				light.Shadows = false
				light.Parent = p
				table.insert(pair, { part = p, light = light })
				if Config.BiggerBase and not isInFloor and gate ~= "Garage" and gate ~= "Server" then
					local arm = CFrame.lookAlong(at - spots.toward * (ARM / 2 + 0.07), spots.toward)
					plain(folder, "WayArm", Vector3.new(0.5, 0.96, ARM), arm, Kit.INK).Material = Enum.Material.Metal
				end
			end
			lamps[gate .. side] = pair
		end
	end
	for index = 1, MARKS do
		local p = plain(folder, "WayMark", Vector3.new(0.05, 0.8, 0.8), CFrame.new(0, -20, 0), Kit.WHITE)
		p.Shape = Enum.PartType.Cylinder
		p.Transparency = 1
		marks[index] = p
	end
	folder.Parent = Workspace

	clankSpot = Instance.new("Attachment")
	clankSpot.Name = "WayClank"
	clankSpot.Parent = Workspace.Terrain
	if Regions.asset == "" then
		return
	end
	local emitter = Instance.new("AudioEmitter")
	emitter.AudioInteractionGroup = "Rogue"
	emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
	emitter.DistanceAttenuationBounds = NumberRange.new(14, 120)
	emitter.Parent = clankSpot
	local sounds = Instance.new("AudioPlayer")
	sounds.Name = "WayClank"
	sounds.Volume = 0.5
	sounds.PlaybackSpeed = 0.85
	sounds.PlaybackRegion = Regions.sounds.Breaker
	sounds.Asset = Regions.asset
	sounds.Parent = SoundService
	local wire = Instance.new("Wire")
	wire.SourceInstance = sounds
	wire.TargetInstance = emitter
	wire.Parent = emitter
	clank = sounds
end

local function sound(at: Vector3)
	local p = clank
	if p and p.IsReady then
		clankSpot.WorldPosition = at
		p:Stop()
		p.TimePosition = Regions.sounds.Breaker.Min
		p:Play()
	end
end

-- The lamps by a doorway swell twice, or once and slower with reduced motion.
local function swell(step: Places.Step, color: Color3)
	local pair = lamps[step.gate .. (if step.isLeaving then "hall" else "far")]
	if not pair then
		return
	end
	local isReduced = GuiService.ReducedMotionEnabled
	local info = TweenInfo.new(if isReduced then 1.1 else 0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, if isReduced then 0 else 1, true)
	for _, lamp in pair do
		lamp.part.Color = OFF
		lamp.light.Brightness = 0
		lamp.light.Color = color
		TweenService:Create(lamp.part, info, { Color = color }):Play()
		TweenService:Create(lamp.light, info, { Brightness = 1.6 }):Play()
	end
	sound(step.near + Vector3.new(0, 4, 0))
end

-- The middle of a stair from top to bottom, as high as somebody walking it, with
-- a step out on to the landing between two flights.
local STEP_OUT = 2
local function stairway(place: string): { Vector3 }
	local points: { Vector3 } = {}
	local last: Vector3? = nil
	for _, flight in Base.Flights do
		if flight.place == place then
			local up = Vector3.new(0, EYE, 0)
			local along = ((flight.to - flight.from) * Vector3.new(1, 0, 1)).Unit * STEP_OUT
			if last then
				table.insert(points, last)
				table.insert(points, flight.from + up - along)
			end
			table.insert(points, flight.from + up)
			table.insert(points, flight.to + up)
			last = flight.to + up + along
		end
	end
	return points
end

-- The nearest place on such a line, counted in its points: 1.5 is halfway from
-- the first to the second.
local function nearestOn(points: { Vector3 }, at: Vector3): number
	local best, nearest = 1, math.huge
	for index = 1, #points - 1 do
		local from, along = points[index], points[index + 1] - points[index]
		local share = math.clamp((at - from):Dot(along) / along:Dot(along), 0, 1)
		local away = (from + along * share - at).Magnitude
		if away < nearest - 0.01 then
			best, nearest = index + share, away
		end
	end
	return best
end

-- The corners from here to a point in the same place, the point last. It is one
-- straight line on the level. On a stair it follows the flights, down or up.
function DutyHud.path(from: Vector3, goal: Vector3): { Vector3 }
	local points = if Config.BiggerBase then stairway(Places.zone(from)) else {}
	if #points == 0 then
		return { Vector3.new(goal.X, from.Y, goal.Z) }
	end
	local start, stop = nearestOn(points, from), nearestOn(points, goal)
	local list: { Vector3 } = {}
	if stop > start then
		for index = math.ceil(start), math.floor(stop) do
			table.insert(list, points[index])
		end
	else
		for index = math.floor(start), math.ceil(stop), -1 do
			table.insert(list, points[index])
		end
	end
	table.insert(list, goal)
	return list
end

-- Flat on the floor, or on the slope of a stair.
local function onFloor(at: Vector3, normal: Vector3): CFrame
	if not Config.BiggerBase or normal.Y > 0.999 then
		return CFrame.new(at + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, 0, math.rad(90))
	end
	-- A disc's flat sides are at the ends of its X.
	return CFrame.lookAlong(at + normal * 0.04, normal) * CFrame.Angles(0, math.rad(90), 0)
end

-- A few marks on the floor ahead, faint, for a second. Never past a wall.
local function shimmer(root: BasePart, goal: Vector3, color: Color3)
	local path = DutyHud.path(root.Position, goal)
	local whole = 0
	for index, point in path do
		whole += (point - (path[index - 1] or root.Position)).Magnitude
	end
	if whole < 6 then
		return
	end
	local ignore: { Instance } = { folder }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	-- As far as nothing is in the way.
	local reach = -2
	for index, point in path do
		local before = path[index - 1] or root.Position
		local hit = if point == before then nil else Workspace:Raycast(before, point - before, params)
		reach += if hit then hit.Distance else (point - before).Magnitude
		if hit then
			break
		end
	end
	local function pointAt(along: number): Vector3
		local before = root.Position
		for _, point in path do
			local length = (point - before).Magnitude
			if along <= length then
				return before + (point - before).Unit * along
			end
			along -= length
			before = point
		end
		return before
	end
	local isReduced = GuiService.ReducedMotionEnabled
	for index, mark in marks do
		local along = 1 + index * 3.5
		if along > reach then
			break
		end
		local floor = Workspace:Raycast(pointAt(along), Vector3.new(0, -8, 0), params)
		if floor then
			mark.CFrame = onFloor(floor.Position, floor.Normal)
			mark.Color = color
			mark.Transparency = 1
			local info = TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true, if isReduced then 0 else index * 0.07)
			TweenService:Create(mark, info, { Transparency = 0.72 }):Play()
		end
	end
end

-- THE VOICE OF COMMAND ---------------------------------------------------------------

local function startVoice(round: Instance)
	local remote = round:WaitForChild("CommandVoice") :: RemoteEvent
	local gui = layer("CommandVoice", 41)
	-- The message line's own place (StoryScreens.luau). They take turns.
	local line = Kit.centered(gui, 0, 0, 340, 50, 19, WARM)
	line.AnchorPoint = Vector2.new(0.5, 0)
	PhaseHud.follow(function(y)
		line.Position = UDim2.new(0.5, 0, 0, y + 6)
	end)
	line.Size = UDim2.new(0.86, 0, 0, 50)
	line.FontFace = Kit.MEDIUM
	line.TextYAlignment = Enum.TextYAlignment.Top
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(340, 50)
	limit.Parent = line
	local edge = Instance.new("UIStroke")
	edge.Color = Kit.INK
	edge.Thickness = 1.5
	edge.Parent = line
	local version = 0
	remote.OnClientEvent:Connect(function(text: unknown)
		if type(text) ~= "string" then
			return
		end
		version += 1
		local mine = version
		local giveUp = os.clock() + 6
		while isBusy() or isOn("StoryMessage") do
			task.wait(0.25)
			-- By now the moment has passed.
			if mine ~= version or os.clock() > giveUp then
				return
			end
		end
		line.Text = `“{text}”`
		line.TextTransparency = 1
		edge.Transparency = 1
		gui.Enabled = true
		TweenService:Create(line, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
		TweenService:Create(edge, TweenInfo.new(0.4), { Transparency = 0.35 }):Play()
		-- It gives way to a message, a scene or a mini game.
		local ends = os.clock() + LINE_SECONDS
		while os.clock() < ends do
			task.wait(0.1)
			if mine ~= version then
				return
			elseif isBusy() or isOn("StoryMessage") then
				gui.Enabled = false
				return
			end
		end
		TweenService:Create(line, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		TweenService:Create(edge, TweenInfo.new(0.6), { Transparency = 1 }):Play()
		task.wait(0.65)
		if mine == version then
			gui.Enabled = false
		end
	end)
end

-- THE CHIP -----------------------------------------------------------------------------

local started = false
function DutyHud.start(round: Instance)
	if started then
		return
	end
	started = true
	buildCues()
	task.spawn(startVoice, round)

	local gui = layer("DutyHud", 6)
	local chip = Kit.frame(gui, 0, 6, 100, TALL, Kit.INK, 0.3)
	corner(chip, 5)
	chipGui, chipBox = gui, chip
	-- A square for an alarm, a dot for a hazard, a diamond for a job outside,
	-- a ring for the mission.
	local icon = Kit.frame(chip, 8, 7, 10, 10, Kit.WHITE)
	local round_ = Instance.new("UICorner")
	round_.Parent = icon
	local ring = Kit.stroke(icon, Kit.WHITE, 0, 2)
	local label = Kit.text(chip, 26, 0, 200, TALL, 14, Kit.WHITE)
	label.TextWrapped = false

	-- The order the player is under, and how they are getting on with it.
	local goal = Vector3.zero
	local lastKey = ""
	local lastZone = ""
	local lastGate = ""
	local closest = math.huge
	local movedAt = 0
	local hintAt = 0
	local hints = 0

	local function dress(duty: Duty)
		local color = colorOf(duty)
		local isRing = duty.kind == "Mission"
		icon.BackgroundColor3 = color
		icon.BackgroundTransparency = if isRing then 1 else 0
		icon.Rotation = if duty.kind == "Job" or duty.kind == "Fetch" then 45 else 0
		round_.CornerRadius = UDim.new(0, if isRing or duty.kind == "Hazard" then 5 else 1)
		ring.Color = color
		ring.Enabled = isRing
	end

	-- On the row of the phase bar: to its right on a phone, to its left on
	-- anything bigger. With no room there it goes under the bar, and gives way to
	-- messages.
	local function put(wide: number): boolean
		chip.Size = UDim2.fromOffset(wide, TALL)
		local all = gui.AbsoluteSize.X
		local phase = player:WaitForChild("PlayerGui"):FindFirstChild("PhaseHud")
		local bar = if phase and phase:IsA("ScreenGui") and phase.Enabled then phase:FindFirstChildOfClass("Frame") else nil
		if not bar then
			chip.Position = UDim2.fromOffset((all - wide) / 2, 6)
			return true
		end
		local left = bar.AbsolutePosition.X - gui.AbsolutePosition.X
		local right = left + bar.AbsoluteSize.X
		local camera = Workspace.CurrentCamera
		local isSmall = camera ~= nil and camera.ViewportSize.Y < 500
		if isSmall and all - right >= wide + 12 then
			chip.Position = UDim2.fromOffset(right + 8, 6)
			return true
		elseif not isSmall and left >= wide + 120 then
			chip.Position = UDim2.fromOffset(left - 8 - wide, 6)
			return true
		end
		chip.Position = UDim2.fromOffset((all - wide) / 2, bar.AbsolutePosition.Y - gui.AbsolutePosition.Y + bar.AbsoluteSize.Y + 6)
		return not isOn("StoryMessage") and not isOn("CommandVoice")
	end

	-- `isLost` adds the marks on the floor.
	local function hint(root: BasePart, duty: Duty, isLost: boolean)
		local color = colorOf(duty)
		local step = Places.route(root.Position, goal)[1]
		lastGate = if step then step.gate else ""
		if step then
			swell(step, color)
		elseif duty.kind ~= "Alarm" and duty.kind ~= "Hazard" then
			-- An alarm makes its own noise.
			sound(goal)
		end
		if isLost then
			shimmer(root, if step then step.near else goal, color)
		end
		hintAt = os.clock()
	end

	local function read()
		local text = player:GetAttribute("Duty")
		local duty: Duty? = nil
		if type(text) == "string" and text ~= "" then
			local ok, result = pcall(function()
				return HttpService:JSONDecode(text)
			end)
			if ok and type(result) == "table" then
				duty = result :: any
			end
		end
		current = duty
		if not duty then
			lastKey = ""
			return
		end
		goal = Vector3.new(duty.x, duty.y, duty.z)
		dress(duty)
		-- The same job with its place moved a little is not a new one.
		local key = `{duty.kind}{duty.title}{duty.place}`
		if key ~= lastKey then
			lastKey = key
			lastZone = ""
			closest = math.huge
			movedAt = os.clock()
			hintAt = 0
			hints = 0
			if not GuiService.ReducedMotionEnabled then
				chip.BackgroundTransparency = 1
				label.TextTransparency = 1
				TweenService:Create(chip, TweenInfo.new(0.35), { BackgroundTransparency = 0.3 }):Play()
				TweenService:Create(label, TweenInfo.new(0.35), { TextTransparency = 0 }):Play()
			end
		end
	end
	player:GetAttributeChangedSignal("Duty"):Connect(read)
	read()

	local function update()
		local duty = current
		if not duty or isBusy() or round:GetAttribute("State") == "Result" then
			gui.Enabled = false
			-- Time spent with the hands full is not time lost.
			movedAt = os.clock()
			return
		end
		local character = player.Character
		local body = character and character:FindFirstChild("HumanoidRootPart")
		local from = if body and body:IsA("BasePart") then body.Position else goal
		local away = Places.distance(from, goal)
		-- Something wide, like the plant, is reached from any height.
		local flat = ((goal - from) * Vector3.new(1, 0, 1)).Magnitude
		local zone = Places.zone(from)
		local isThere = if duty.near >= 25 then flat <= duty.near else away <= duty.near
		local isHere = duty.place == "HALL"
		if Config.BiggerBase then
			-- The car is not reached from the basement under it.
			isThere = isThere and (duty.near < 25 or zone == Places.zone(goal))
			-- Seen from another floor the hall is a way off too.
			isHere = duty.place == "COMMAND" and zone == "HALL"
		end
		-- Inside the hall a name is enough.
		label.Text = if not isHere and not isThere then `{duty.title}  {math.round(away / 5) * 5}` else duty.title
		local hasRoom = put(26 + math.ceil(label.TextBounds.X) + 9)
		local mark = DutyHud.mark()
		gui.Enabled = hasRoom and not isLineUp and (mark == nil or mark ~= marked)

		local root = rootPart()
		local clock = os.clock()
		if not root or isThere or player:GetAttribute("InCar") then
			movedAt = clock
			closest = away
			return
		end
		-- Closer than ever is on the way. Anything else is not.
		if away < closest - CLOSER then
			closest = away
			movedAt = clock
		end
		if zone ~= lastZone then
			lastZone = zone
			closest = away
			movedAt = clock
			-- Not for somebody going back and forth in a doorway. Down in the
			-- basement the next doorway can come sooner than that.
			local isNext = false
			if Config.BiggerBase then
				local step = Places.route(from, goal)[1]
				isNext = step ~= nil and step.gate ~= lastGate
			end
			if isNext or clock - hintAt > 4 then
				hint(root, duty, false)
			end
		elseif clock - movedAt > LOST_SECONDS and hints < MOST_HINTS and clock - hintAt > REST_SECONDS then
			hints += 1
			movedAt = clock
			closest = away
			hint(root, duty, true)
		end
	end
	task.spawn(function()
		while true do
			task.wait(TICK)
			update()
		end
	end)
end

return DutyHud
