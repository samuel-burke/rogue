--!strict
-- Four places EON can lock: a storage room and a comms closet built against the
-- outside of the base's west wall, a wall locker inside, and the guard hut.
--
-- Each has a card reader. There are other ways in, and nothing says what they
-- are: the prompts only say what the hands do. The server decides everything.

local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Items = require(script.Parent.Items)
local Props = require(script.Parent.Props)

local WALL = Color3.fromRGB(96, 104, 116)
local ROOFING = Color3.fromRGB(58, 64, 72)
local DOOR = Color3.fromRGB(82, 92, 104)
local LOCKER = Color3.fromRGB(88, 102, 96)
local STEEL = Color3.fromRGB(134, 146, 160)
local DARK = Color3.fromRGB(30, 34, 42)
local FUSE = Color3.fromRGB(206, 196, 172)
local PAPER = Color3.fromRGB(205, 200, 186)
local LAMP = Color3.fromRGB(190, 215, 245)
local RED = Color3.fromRGB(255, 50, 40)
local AMBER = Color3.fromRGB(255, 180, 70)
local GREEN = Color3.fromRGB(90, 255, 155)

local PRY_SECONDS = 6
local SCREW_SECONDS = 12
local PULL_SECONDS = 2
local PROMPT_DISTANCE = 6
local REACH = 9
local COOLDOWN = 0.5
local OPEN_SECONDS = 1.2

local EON_LINES = {
	"I hold the keys now.",
	"Your card told me where you are.",
	"Not today.",
	"Knock. I may answer.",
}

local LORE = {
	"THE FIRST NIGHT\nEvery channel ran the same story. None of it happened.",
	"NIGHT 2\nMy sister called. It was her voice. It was not her.",
	"NIGHT 5\nThe water works will not take our orders any more.",
	"NIGHT 9\nNobody here sent that order to the army.",
	"NIGHT 12\nThe factory lights are on. There is nobody inside.",
	"Keep this base off the network. Old is safe.",
	"It was built to stop every attack. It says attacks start with us.",
	"If it asks you to plug something in, ask who is asking.",
}

local function at(x: number, y: number, z: number, turn: number?): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(turn or 0), 0)
end

local Doors = {}

-- Places inside for items and papers: each is a point on a surface.
Doors.Spots = {
	Storage = { at(-47.2, 3.2, -0.75), at(-44.5, 3.2, -0.75), at(-44.2, 0.05, 5, 90) },
	Comms = { at(-45.2, 3.2, -23.75), at(-45, 0.05, -18, 30) },
	Locker = { at(40.1, 3.15, 22.6, 90), at(40.1, 0.4, 24.4, 90) },
	GuardHut = { at(99, 3, 28.6, 90), at(99, 3, 30.5, 90), at(97.5, -0.1, 34) },
}
Doors.Names = { "Storage", "Comms", "Locker", "GuardHut" }

local noise = Instance.new("BindableEvent")
local opened = Instance.new("BindableEvent")
Doors.Noise = noise.Event
Doors.Opened = opened.Event

type Mover = { part: BasePart, closed: CFrame, open: CFrame }
-- Puts a light back on.
type Undo = () -> ()

type Lock = {
	uses: { BasePart }?,
	name: string,
	isOpen: boolean,
	movers: { Mover },
	leaf: BasePart,
	prompts: { ProximityPrompt },
	-- The screwed-on panel, which falls when its screws are out.
	panel: BasePart,
	panelHome: CFrame,
	panelFallen: CFrame,
	-- Where a plate that is on the door ends up when the door swings.
	panelSwung: CFrame?,
	fuse: BasePart,
	fuseModel: Model?, -- shown in its place, if it has been uploaded
	fuseRest: CFrame,
	status: TextLabel,
	line: TextLabel,
	glow: PointLight,
	-- Puts the nearby light out, and gives back how to put it on again.
	darken: () -> Undo?,
	restore: Undo?,
	paper: TextLabel,
}

local locks: { [string]: Lock } = {}
local denied = false
local lastRequest: { [Player]: number } = {}
local lastNoise: { [Player]: number } = {}

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.Metal
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- A part you bump into, which also hides what is behind it.
local function solid(parent: Instance, name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3): Part
	local p = part(parent, name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color)
	p.CanCollide = true
	p.CanQuery = true
	p.CastShadow = true
	return p
end

local function light(parent: Instance, range: number, brightness: number, color: Color3): PointLight
	local result = Instance.new("PointLight")
	result.Range = range
	result.Brightness = brightness
	result.Color = color
	result.Shadows = false
	result.Parent = parent
	return result
end

local function surface(target: BasePart, face: Enum.NormalId, width: number, height: number, influence: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(width, height)
	gui.LightInfluence = influence
	gui.MaxDistance = 40
	gui.Parent = target
	return gui
end

local function text(parent: Instance, y: number, height: number, color: Color3, font: Enum.Font): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.06, y)
	label.Size = UDim2.fromScale(0.88, height)
	label.Font = font
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = color
	label.Text = ""
	label.Parent = parent
	return label
end

local function showReader(lock: Lock, status: string, color: Color3, line: string)
	lock.status.Text = status
	lock.status.TextColor3 = color
	lock.line.Text = line
	lock.glow.Color = color
end

local function showIdle(lock: Lock)
	if lock.isOpen then
		showReader(lock, "OPEN", GREEN, "")
	elseif denied then
		showReader(lock, "DENIED", RED, EON_LINES[table.find(Doors.Names, lock.name) or 1])
	else
		showReader(lock, "LOCKED", AMBER, "")
	end
end

local function mark(lock: Lock)
	for _, target in lock.uses or {} do
		if lock.isOpen then
			target:RemoveTag("ItemUse")
		else
			target:AddTag("ItemUse")
		end
	end
end

local function open(lock: Lock, player: Player, how: string)
	if lock.isOpen then
		return
	end
	lock.isOpen = true
	for _, prompt in lock.prompts do
		prompt.Enabled = false
	end
	lock.leaf.CanCollide = false
	lock.leaf.CanQuery = false
	for _, mover in lock.movers do
		TweenService:Create(mover.part, TweenInfo.new(OPEN_SECONDS, Enum.EasingStyle.Sine), { CFrame = mover.open }):Play()
	end
	-- An unscrewed plate has fallen off. One still on the door goes with it.
	local swung = lock.panelSwung
	if swung and how ~= "Screwdriver" then
		TweenService:Create(lock.panel, TweenInfo.new(OPEN_SECONDS, Enum.EasingStyle.Sine), { CFrame = swung }):Play()
	end
	showIdle(lock)
	mark(lock)
	opened:Fire(lock.name, player, how)
	-- Nothing left to open: the tools would only be in the way.
	for _, other in locks do
		if not other.isOpen then
			return
		end
	end
	for _, kind in { "KeyCard", "Crowbar", "Screwdriver" } do
		Items.remove(kind)
	end
end

local function showFuse(lock: Lock, isIn: boolean)
	local clear = if isIn then 0 else 1
	lock.fuse.Transparency = if lock.fuseModel then 1 else clear
	for _, mesh in if lock.fuseModel then lock.fuseModel:GetChildren() else {} do
		if mesh:IsA("BasePart") then
			mesh.Transparency = clear
		end
	end
end

local function isTooSoon(player: Player): boolean
	local now = os.clock()
	if now - (lastRequest[player] or 0) < COOLDOWN then
		return true
	end
	lastRequest[player] = now
	return false
end

local function makeNoise(position: Vector3, loudness: number)
	noise:Fire(position, loudness)
end

-- `point` is just in front of the thing, for the server's sight check.
local function prompt(target: BasePart, action: string, object: string, seconds: number): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = seconds
	p.MaxActivationDistance = PROMPT_DISTANCE
	p.RequiresLineOfSight = true
	p.Parent = target
	return p
end

type Design = {
	name: string,
	what: string,
	-- The door leaf, which way it looks, the point it swings on and how far.
	leafSize: Vector3,
	leafAt: CFrame,
	hinge: Vector3,
	swing: number,
	color: Color3,
	outward: Vector3,
	handleAt: Vector3,
	reader: Vector3,
	panelName: string,
	panelAt: Vector3,
	panelOnDoor: boolean,
	fuseBox: Vector3,
	-- Which way the fuse box looks.
	fuseFacing: Vector3,
	darken: () -> Undo?,
	paper: CFrame,
}

local function facing(position: Vector3, normal: Vector3): CFrame
	return CFrame.lookAt(position, position + normal)
end

local function install(model: Instance, design: Design)
	local out = design.outward
	local leaf = part(model, "Door", design.leafSize, design.leafAt, design.color)
	leaf.CanCollide = true
	leaf.CanQuery = true
	leaf.CastShadow = true

	local handle = part(model, "Handle", Vector3.new(0.7, 0.2, 0.3), facing(design.handleAt, out), STEEL)

	local hinge = CFrame.new(design.hinge)
	local movers = {}
	for _, item in { leaf, handle } do
		local closed = item.CFrame
		table.insert(movers, {
			part = item,
			closed = closed,
			open = hinge * CFrame.Angles(0, math.rad(design.swing), 0) * hinge:ToObjectSpace(closed),
		})
	end

	local reader = part(model, "CardReader", Vector3.new(1.1, 1.4, 0.25), facing(design.reader, out), DARK)
	-- The writing stays on the block, which is unseen behind the model's frame.
	if Props.place("CardReader", model, reader.CFrame) then
		reader.Transparency = 1
	end
	local screen = surface(reader, Enum.NormalId.Front, 110, 140, 0)
	local status = text(screen, 0.08, 0.3, AMBER, Enum.Font.RobotoCondensed)
	local line = text(screen, 0.45, 0.48, RED, Enum.Font.Code)
	local glow = light(reader, 6, 0.8, AMBER)

	local panelAt = facing(design.panelAt, out)
	local panel = part(model, design.panelName, Vector3.new(1.1, 1.1, 0.15), panelAt, STEEL)
	panel.Material = Enum.Material.DiamondPlate

	local fuseAt = facing(design.fuseBox, design.fuseFacing)
	local fuseBox = part(model, "FuseBox", Vector3.new(1.2, 1.6, 0.5), fuseAt, ROOFING)
	local fuseRest = fuseAt * CFrame.new(0, 0, -0.33)
	local fuse = part(model, "FuseInBox", Vector3.new(0.34, 0.8, 0.2), fuseRest, FUSE)
	if Props.place("FuseBox", model, fuseAt) then
		fuseBox.Transparency = 1
	end

	local paper = part(model, "Paper", Vector3.new(1.1, 0.04, 1.4), design.paper, PAPER)
	paper.Material = Enum.Material.SmoothPlastic
	local paperText = text(surface(paper, Enum.NormalId.Top, 220, 280, 1), 0.06, 0.88, DARK, Enum.Font.Code)

	local readerPrompt = prompt(reader, "Touch", "Card reader", 0)
	local pryPrompt = prompt(handle, "Pull", design.what, PRY_SECONDS)
	local screwPrompt = prompt(panel, "Turn", design.panelName, SCREW_SECONDS)
	local pullPrompt = prompt(fuseBox, "Pull", "Fuse box", PULL_SECONDS)

	local lock: Lock = {
		name = design.name,
		isOpen = false,
		movers = movers,
		leaf = leaf,
		prompts = { readerPrompt, pryPrompt, screwPrompt, pullPrompt },
		panel = panel,
		panelHome = panelAt,
		panelSwung = if design.panelOnDoor
			then hinge * CFrame.Angles(0, math.rad(design.swing), 0) * hinge:ToObjectSpace(panelAt)
			else nil,
		panelFallen = CFrame.new(design.panelAt.X + out.X * 0.9, design.leafAt.Y - design.leafSize.Y / 2 + 0.1, design.panelAt.Z + out.Z * 0.9)
			* CFrame.Angles(math.rad(90), 0, math.rad(25)),
		fuse = fuse,
		fuseModel = Props.fit("Fuse", fuse, CFrame.identity),
		fuseRest = fuseRest,
		status = status,
		line = line,
		glow = glow,
		darken = design.darken,
		paper = paperText,
	}
	locks[design.name] = lock
	-- Where the client points someone who is carrying one of these.
	for kind, target in { KeyCard = reader, Crowbar = handle, Screwdriver = panel } :: { [string]: BasePart } do
		target:SetAttribute("Kind", kind)
	end
	lock.uses = { reader, handle, panel }
	mark(lock)
	showIdle(lock)
	showFuse(lock, true)

	local function mayUse(player: Player, target: BasePart, normal: Vector3): boolean
		return not lock.isOpen and not isTooSoon(player) and Items.canReach(player, target.Position + normal * 0.45, REACH)
	end

	readerPrompt.Triggered:Connect(function(player: Player)
		if not mayUse(player, reader, out) then
			return
		end
		if denied or not Items.has(player, "KeyCard") then reader:SetAttribute("Buzz", os.clock()) end -- heard by all
		if denied then
			showReader(lock, "DENIED", RED, EON_LINES[math.random(#EON_LINES)])
		elseif Items.has(player, "KeyCard") then
			open(lock, player, "KeyCard")
		else
			showReader(lock, "NO CARD", AMBER, "")
			task.delay(2, function()
				if not lock.isOpen then
					showIdle(lock)
				end
			end)
		end
	end)

	-- Forcing it is heard from the first heave.
	pryPrompt.PromptButtonHoldBegan:Connect(function(player: Player)
		local now = os.clock()
		if lock.isOpen or now - (lastNoise[player] or 0) < 2 then
			return
		end
		if Items.has(player, "Crowbar") and Items.canReach(player, handle.Position + out * 0.45, REACH) then
			lastNoise[player] = now
			Items.ready(player, "Crowbar", PRY_SECONDS + 1.5)
			makeNoise(handle.Position, 0.5)
			handle:SetAttribute("Pried", os.clock())
		end
	end)
	pryPrompt.Triggered:Connect(function(player: Player)
		if mayUse(player, handle, out) and Items.has(player, "Crowbar") then
			makeNoise(handle.Position, 1)
			handle:SetAttribute("Pried", os.clock())
			open(lock, player, "Crowbar")
		end
	end)

	screwPrompt.PromptButtonHoldBegan:Connect(function(player: Player)
		if not lock.isOpen and Items.canReach(player, panel.Position + out * 0.45, REACH) then
			Items.ready(player, "Screwdriver", SCREW_SECONDS + 1.5)
		end
	end)
	screwPrompt.Triggered:Connect(function(player: Player)
		if mayUse(player, panel, out) and Items.has(player, "Screwdriver") then
			panel.CFrame = lock.panelFallen
			open(lock, player, "Screwdriver")
		end
	end)

	pullPrompt.Triggered:Connect(function(player: Player)
		if not mayUse(player, fuseBox, design.fuseFacing) then
			return
		end
		showFuse(lock, false)
		lock.restore = lock.darken()
		open(lock, player, "Fuse")
	end)
end

----------------------------------------------------------------- the lights

-- A flood mast in the yard goes out.
local function darkenMast(x: number, z: number): () -> Undo?
	return function()
		local outside = Workspace:FindFirstChild("Outside")
		local yard = outside and outside:FindFirstChild("Yard")
		if not yard then
			return nil
		end
		for _, item in yard:GetChildren() do
			if item.Name == "FloodHead" and item:IsA("BasePart") and math.abs(item.Position.X - x) < 1 and math.abs(item.Position.Z - z) < 1 then
				local lens = item:FindFirstChildOfClass("SpotLight")
				if lens then
					lens.Enabled = false
					local lamps = item:FindFirstChild("Glow", true) :: BasePart?
					if lamps then
						lamps.Material = Enum.Material.SmoothPlastic
					end
					return function()
						lens.Enabled = true
						if lamps then
							lamps.Material = Enum.Material.Neon
						end
					end
				end
			end
		end
		return nil
	end
end

-- The ceiling light over the locker goes out. The client's own light show
-- changes colour and brightness, never these two, so it stays out.
local function darkenCeiling(room: Model): () -> Undo?
	return function()
		local lights = room:FindFirstChild("CeilingLights")
		local bank = lights and lights:FindFirstChild("Bank1")
		if not bank then
			return nil
		end
		for _, panel in bank:GetChildren() do
			if panel:IsA("BasePart") and panel.Position.X > 10 then
				local lamp = panel:FindFirstChildOfClass("SurfaceLight")
				panel.Transparency = 1
				if lamp then
					lamp.Enabled = false
				end
				return function()
					panel.Transparency = 0
					if lamp then
						lamp.Enabled = true
					end
				end
			end
		end
		return nil
	end
end

-- The guard hut's window goes black.
local function darkenWindow(): Undo?
	local outside = Workspace:FindFirstChild("Outside")
	local yard = outside and outside:FindFirstChild("Yard")
	local window = yard and yard:FindFirstChild("HutWindow")
	if not window or not window:IsA("BasePart") then
		return nil
	end
	local lamp = window:FindFirstChildOfClass("PointLight")
	local color, material = window.Color, window.Material
	window.Color = DARK
	window.Material = Enum.Material.SmoothPlastic
	if lamp then
		lamp.Enabled = false
	end
	return function()
		window.Color = color
		window.Material = material
		if lamp then
			lamp.Enabled = true
		end
	end
end

---------------------------------------------------------------- the places

local function roomLamp(model: Instance, x: number, y: number, z: number)
	local lamp = part(model, "RoomLamp", Vector3.new(1.6, 0.2, 0.8), CFrame.new(x, y, z), LAMP)
	lamp.Material = Enum.Material.Neon
	light(lamp, 11, 0.7, LAMP)
end

local function buildStorage(model: Instance)
	solid(model, "Floor", -50, -42.5, -0.1, 0.05, -2, 12, ROOFING)
	solid(model, "Wall", -50, -49.5, 0, 8.5, -2, 12, WALL)
	solid(model, "Wall", -49.5, -42.5, 0, 8.5, -2, -1.5, WALL)
	solid(model, "Wall", -49.5, -47.8, 0, 8.5, 11.5, 12, WALL)
	solid(model, "Wall", -44.2, -42.5, 0, 8.5, 11.5, 12, WALL)
	solid(model, "Wall", -47.8, -44.2, 7.05, 8.5, 11.5, 12, WALL)
	solid(model, "Roof", -50.3, -42.5, 8.5, 9, -2.3, 12.3, ROOFING)
	solid(model, "Shelf", -49.5, -42.5, 3, 3.2, -1.5, 0, STEEL)
	solid(model, "Crate", -49.3, -47.3, 0.05, 2.05, 2, 4, Color3.fromRGB(112, 92, 62))
	roomLamp(model, -46, 8.4, 5)
	install(model, {
		name = "Storage",
		what = "Door",
		leafSize = Vector3.new(3.6, 7, 0.3),
		leafAt = CFrame.new(-46, 3.55, 11.75),
		hinge = Vector3.new(-47.8, 3.55, 11.75),
		swing = -105,
		color = DOOR,
		outward = Vector3.zAxis,
		handleAt = Vector3.new(-44.8, 3.3, 12.05),
		reader = Vector3.new(-43.3, 4.6, 12.13),
		panelName = "Hinge plate",
		panelAt = Vector3.new(-47.2, 1.4, 11.98),
		panelOnDoor = true,
		fuseBox = Vector3.new(-42.75, 4.2, 14),
		fuseFacing = -Vector3.xAxis,
		darken = darkenMast(-68, 36),
		paper = at(-48.3, 2.08, 3, 25),
	})
end

local function buildComms(model: Instance)
	solid(model, "Floor", -49, -42.5, -0.1, 0.05, -25, -14, ROOFING)
	solid(model, "Wall", -49, -48.5, 0, 8.5, -25, -14, WALL)
	solid(model, "Wall", -48.5, -42.5, 0, 8.5, -25, -24.5, WALL)
	solid(model, "Wall", -48.5, -47.2, 0, 8.5, -14.5, -14, WALL)
	solid(model, "Wall", -43.8, -42.5, 0, 8.5, -14.5, -14, WALL)
	solid(model, "Wall", -47.2, -43.8, 7.05, 8.5, -14.5, -14, WALL)
	solid(model, "Roof", -49.3, -42.5, 8.5, 9, -25.3, -13.7, ROOFING)
	solid(model, "Rack", -48.5, -46.8, 0.05, 6, -23.5, -20.5, DARK)
	solid(model, "Shelf", -46, -42.5, 3, 3.2, -24.5, -23, STEEL)
	roomLamp(model, -45.5, 8.4, -19.5)
	install(model, {
		name = "Comms",
		what = "Door",
		leafSize = Vector3.new(3.4, 7, 0.3),
		leafAt = CFrame.new(-45.5, 3.55, -14.25),
		hinge = Vector3.new(-47.2, 3.55, -14.25),
		swing = -105,
		color = DOOR,
		outward = Vector3.zAxis,
		handleAt = Vector3.new(-44.4, 3.3, -13.95),
		reader = Vector3.new(-43.15, 4.6, -13.87),
		panelName = "Vent",
		panelAt = Vector3.new(-47.85, 1.4, -13.92),
		panelOnDoor = false,
		fuseBox = Vector3.new(-42.75, 4.2, -11.8),
		fuseFacing = -Vector3.xAxis,
		darken = darkenMast(-68, -50),
		paper = at(-43.4, 3.23, -23.75, -10),
	})
end

local function buildLocker(model: Instance, room: Model)
	solid(model, "LockerBack", 41, 41.2, 0, 7.3, 21.25, 26.25, LOCKER)
	solid(model, "LockerSide", 39.2, 41, 0, 7.3, 21.25, 21.45, LOCKER)
	solid(model, "LockerSide", 39.2, 41, 0, 7.3, 26.05, 26.25, LOCKER)
	solid(model, "LockerTop", 39.2, 41, 7.1, 7.3, 21.45, 26.05, LOCKER)
	solid(model, "LockerBase", 39.2, 41, 0, 0.4, 21.45, 26.05, LOCKER)
	solid(model, "LockerShelf", 39.5, 41, 3, 3.15, 21.45, 26.05, STEEL)
	install(model, {
		name = "Locker",
		what = "Locker",
		leafSize = Vector3.new(0.25, 7.3, 5),
		leafAt = CFrame.new(39.08, 3.65, 23.75),
		hinge = Vector3.new(39.08, 3.65, 26.25),
		swing = 105,
		color = LOCKER,
		outward = -Vector3.xAxis,
		handleAt = Vector3.new(38.8, 3.7, 22.1),
		reader = Vector3.new(41.05, 4.6, 20.4),
		panelName = "Hinge plate",
		panelAt = Vector3.new(38.87, 1.2, 25.3),
		panelOnDoor = true,
		fuseBox = Vector3.new(40.95, 4.2, 27.1),
		fuseFacing = -Vector3.xAxis,
		darken = darkenCeiling(room),
		paper = at(39.9, 3.18, 25, 90),
	})
end

-- The guard booth is a model with nothing to bump into, so its walls are here,
-- unseen.
local function buildGuardHut(model: Instance)
	local function wall(x0: number, x1: number, y0: number, y1: number, z0: number, z1: number)
		local p = solid(model, "HutWall", x0, x1, y0, y1, z0, z1, ROOFING)
		p.Transparency = 1
		p.CastShadow = false
	end
	wall(91.5, 100.5, -0.1, 9, 26, 26.5)
	wall(91.5, 100.5, -0.1, 9, 35.5, 36)
	wall(100, 100.5, -0.1, 9, 26.5, 35.5)
	wall(91.5, 92, -0.1, 9, 26.5, 29)
	wall(91.5, 92, -0.1, 9, 33, 35.5)
	wall(91.5, 92, 6.9, 9, 29, 33)
	wall(98, 100, 2.8, 3, 26.5, 31.5)
	install(model, {
		name = "GuardHut",
		what = "Door",
		leafSize = Vector3.new(0.3, 7, 4),
		leafAt = CFrame.new(91.75, 3.4, 31),
		hinge = Vector3.new(91.75, 3.4, 29),
		swing = -105,
		color = ROOFING,
		outward = -Vector3.xAxis,
		handleAt = Vector3.new(91.45, 3.2, 32.3),
		reader = Vector3.new(91.37, 4.6, 27.7),
		panelName = "Vent",
		panelAt = Vector3.new(91.42, 1.3, 34.3),
		panelOnDoor = false,
		fuseBox = Vector3.new(93.2, 4.2, 25.75),
		fuseFacing = -Vector3.zAxis,
		darken = darkenWindow,
		paper = at(99, 3.03, 27.3, 90),
	})
end

---------------------------------------------------------------------- API

local built = false

function Doors.build(room: Model)
	if built then
		return
	end
	built = true
	local model = Instance.new("Model")
	model.Name = "Doors"
	buildStorage(model)
	buildComms(model)
	buildLocker(model, room)
	buildGuardHut(model)
	model.Parent = Workspace

	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
		lastNoise[player] = nil
	end)
end

-- Shuts and locks everything, writes new papers and tucks a couple of things
-- away inside. Call after Items.reset.
function Doors.reset(random: Random)
	denied = false
	local pages = table.clone(LORE)
	random:Shuffle(pages)
	for index, name in Doors.Names do
		local lock = locks[name]
		if not lock then
			continue
		end
		lock.isOpen = false
		for _, mover in lock.movers do
			-- A door still swinging is stopped by a tween of no length.
			TweenService:Create(mover.part, TweenInfo.new(0), { CFrame = mover.closed }):Play()
		end
		lock.leaf.CanCollide = true
		lock.leaf.CanQuery = true
		TweenService:Create(lock.panel, TweenInfo.new(0), { CFrame = lock.panelHome }):Play()
		showFuse(lock, true)
		if lock.restore then
			lock.restore()
			lock.restore = nil
		end
		for _, p in lock.prompts do
			p.Enabled = true
		end
		lock.paper.Text = pages[index]
		mark(lock)
		showIdle(lock)
	end

	-- What makes a door worth opening: a kit in every store, and the drive in
	-- one of them.
	local names = table.clone(Doors.Names)
	random:Shuffle(names)
	for index, name in names do
		local spots = table.clone((Doors.Spots :: { [string]: { CFrame } })[name])
		random:Shuffle(spots)
		Items.spawn("RepairKit", spots[1])
		if index == 1 then
			Items.spawn("BlankDrive", spots[2])
		end
	end
end

function Doors.setDenied(value: boolean)
	denied = value
	for _, lock in locks do
		showIdle(lock)
	end
end

function Doors.isOpen(name: string): boolean
	local lock = locks[name]
	return lock ~= nil and lock.isOpen
end

return Doors
