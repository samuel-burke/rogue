--!strict
-- The things players find, carry and use. The server decides everything.
--
-- A player carries at most two: the newest is in the hand, the other on the
-- belt. Nothing says what a thing is for. Models are rebuilt every time a thing
-- moves, so losing a character can never lose an item.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local MAX_CARRIED = 2
local PROMPT_DISTANCE = 7
local REACH = 10 -- the server's limit, a little more than the prompt's
local COOLDOWN = 0.4
-- Anything that would come to rest above this is in the sky, so it goes home.
local HIGHEST_REST = 80

local STEEL = Color3.fromRGB(128, 134, 142)
local DARK = Color3.fromRGB(36, 40, 48)
local PALE = Color3.fromRGB(196, 200, 204)
local BRASS = Color3.fromRGB(170, 140, 80)
local BOARD = Color3.fromRGB(38, 92, 62)
local OLIVE = Color3.fromRGB(78, 88, 66)

type Piece = { size: Vector3, at: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType? }

local function piece(sx: number, sy: number, sz: number, at: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Piece
	return { size = Vector3.new(sx, sy, sz), at = at, color = color, material = material, shape = shape }
end

local METAL = Enum.Material.Metal
local ROUND = Enum.PartType.Cylinder

-- Offsets are from the point the thing rests on. The first piece carries the
-- pick-up prompt.
local CIRCUIT: { Piece } = {
	piece(1.3, 0.1, 0.9, CFrame.new(0, 0.05, 0), BOARD),
	piece(0.4, 0.12, 0.4, CFrame.new(-0.25, 0.16, -0.12), DARK),
	piece(0.3, 0.2, 0.2, CFrame.new(0.3, 0.2, -0.2) * CFrame.Angles(0, 0, math.rad(90)), STEEL, METAL, ROUND),
	piece(0.9, 0.03, 0.1, CFrame.new(0, 0.115, -0.39), BRASS, METAL),
	-- The label with the printed code.
	piece(0.8, 0.02, 0.26, CFrame.new(0.1, 0.11, 0.24), PALE),
}

local KINDS: { [string]: { title: string, pieces: { Piece } } } = {
	Crowbar = {
		title = "Crowbar",
		pieces = {
			piece(2.8, 0.18, 0.18, CFrame.new(0, 0.09, 0), Color3.fromRGB(112, 46, 40), METAL),
			piece(0.5, 0.18, 0.18, CFrame.new(1.52, 0.09, 0.14) * CFrame.Angles(0, math.rad(-45), 0), Color3.fromRGB(112, 46, 40), METAL),
			piece(0.34, 0.14, 0.18, CFrame.new(1.55, 0.09, 0.38) * CFrame.Angles(0, math.rad(-115), 0), STEEL, METAL),
			piece(0.36, 0.08, 0.22, CFrame.new(-1.54, 0.05, 0), STEEL, METAL),
		},
	},
	Screwdriver = {
		title = "Screwdriver",
		pieces = {
			piece(0.7, 0.3, 0.3, CFrame.new(-0.4, 0.16, 0), Color3.fromRGB(176, 132, 44), nil, ROUND),
			piece(0.1, 0.32, 0.32, CFrame.new(0, 0.16, 0), DARK, nil, ROUND),
			piece(0.8, 0.1, 0.1, CFrame.new(0.45, 0.16, 0), STEEL, METAL, ROUND),
			piece(0.14, 0.05, 0.14, CFrame.new(0.9, 0.16, 0), STEEL, METAL),
		},
	},
	CircuitBoard = { title = "Circuit board", pieces = CIRCUIT },
	Fuse = {
		title = "Fuse",
		pieces = {
			piece(0.7, 0.34, 0.34, CFrame.new(0, 0.2, 0), Color3.fromRGB(206, 196, 172), nil, ROUND),
			piece(0.18, 0.4, 0.4, CFrame.new(-0.42, 0.2, 0), STEEL, METAL, ROUND),
			piece(0.18, 0.4, 0.4, CFrame.new(0.42, 0.2, 0), STEEL, METAL, ROUND),
			piece(0.16, 0.36, 0.36, CFrame.new(0.1, 0.2, 0), Color3.fromRGB(150, 60, 48), nil, ROUND),
		},
	},
	KeyCard = {
		title = "Key card",
		pieces = {
			piece(0.9, 0.05, 0.6, CFrame.new(0, 0.025, 0), PALE),
			piece(0.9, 0.01, 0.12, CFrame.new(0, 0.055, -0.17), DARK),
			piece(0.24, 0.01, 0.26, CFrame.new(-0.26, 0.055, 0.1), Color3.fromRGB(88, 120, 150)),
		},
	},
	Radio = {
		title = "Old radio",
		pieces = {
			piece(0.8, 1.2, 0.45, CFrame.new(0, 0.6, 0), OLIVE),
			piece(0.6, 0.5, 0.05, CFrame.new(0, 0.42, 0.24), DARK, Enum.Material.DiamondPlate),
			piece(0.56, 0.2, 0.05, CFrame.new(0, 0.9, 0.24), Color3.fromRGB(180, 164, 118)),
			piece(0.18, 0.2, 0.2, CFrame.new(-0.22, 1.29, 0) * CFrame.Angles(0, 0, math.rad(90)), DARK, nil, ROUND),
			piece(0.9, 0.08, 0.08, CFrame.new(0.26, 1.65, 0) * CFrame.Angles(0, 0, math.rad(90)), STEEL, METAL, ROUND),
			piece(0.08, 0.6, 0.3, CFrame.new(0.44, 0.65, -0.05), DARK),
		},
	},
	BlankDrive = {
		title = "Blank drive",
		pieces = {
			piece(0.62, 0.18, 0.32, CFrame.new(-0.1, 0.09, 0), DARK),
			piece(0.26, 0.11, 0.22, CFrame.new(0.34, 0.09, 0), STEEL, METAL),
			piece(0.06, 0.2, 0.34, CFrame.new(0.18, 0.1, 0), STEEL, METAL),
			piece(0.34, 0.02, 0.2, CFrame.new(-0.18, 0.19, 0), PALE),
		},
	},
}

-- Where things can turn up. `small` spots have no room for something long.
export type Spot = { name: string, zone: string, cframe: CFrame, small: boolean? }

local function at(x: number, y: number, z: number, turn: number?): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(turn or 0), 0)
end

local function station(name: string): CFrame
	for _, info in Config.Stations do
		if info.name == name then
			return CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)
		end
	end
	error("No station " .. name)
end

local ROOF = Config.RoomSize.Y + 1
local GROUND = -0.1

-- Every spot is in the open: none is behind a door that can be locked.
local SPOTS: { Spot } = {
	{ name = "Under the table edge", zone = "base", cframe = at(0, 0.7, -9) },
	{ name = "Behind the POWER screens", zone = "base", cframe = station("POWER") * CFrame.new(2.4, 3.15, -1.75) },
	{ name = "Floor behind SILOS", zone = "base", cframe = at(3.5, 0, -28.5, 20) },
	{ name = "FOOD chair", zone = "base", small = true, cframe = station("FOOD") * CFrame.new(4.2, 1.85, 4.1) },
	{ name = "Front left corner", zone = "base", cframe = at(-38.5, 0, 31.5, 35) },
	{ name = "Beside the garage", zone = "base", cframe = at(10, 0, 32) },
	{ name = "Back right corner", zone = "base", cframe = at(38.5, 0, -31, -40) },
	{ name = "Foot of the ladder", zone = "base", cframe = at(36, 0, 21.5, 90) },

	{ name = "Behind a roof vent", zone = "roof", cframe = at(18, ROOF, -23.2) },
	{ name = "On a roof vent", zone = "roof", cframe = at(27, ROOF + 3, -10) },
	{ name = "Under the west mast", zone = "roof", cframe = at(-36, ROOF, -28, 60) },
	{ name = "Behind the roof panel", zone = "roof", cframe = at(10, ROOF, -2.4) },
	{ name = "By the west vent", zone = "roof", cframe = at(-28, ROOF, 12.5, 15) },

	{ name = "Under the west truck", zone = "yard", cframe = at(-60.7, GROUND, 25, 90) },
	{ name = "Behind the containers", zone = "yard", cframe = at(-65, GROUND, -30, 70) },
	{ name = "Between the containers", zone = "yard", cframe = at(-57, GROUND, -16.8) },
	{ name = "Between the transformers", zone = "yard", small = true, cframe = at(20, 0.1, -46, 90) },
	{ name = "Behind the guard hut", zone = "yard", cframe = at(102, GROUND, 28, 90) },
	{ name = "Beside the east truck", zone = "yard", cframe = at(100, GROUND, -28, 90) },

	{ name = "Plant landing pad", zone = "plant", cframe = at(263, 0, 8, 30) },
	{ name = "Beside a turbine", zone = "plant", cframe = at(314, 0, 16) },
	{ name = "Behind the heat gauge", zone = "plant", cframe = at(324.5, 0, 1.5, 90) },
	{ name = "Plant back corner", zone = "plant", cframe = at(336, 0, 21, -30) },
}

-- What a new game hides. The things that open doors are never out at the plant.
local GAME: { { kind: string, variant: string?, isNear: boolean?, isLong: boolean? } } = {
	{ kind = "Crowbar", isNear = true, isLong = true },
	{ kind = "Screwdriver", isNear = true },
	{ kind = "KeyCard", isNear = true },
	{ kind = "Radio" },
	{ kind = "BlankDrive" },
	{ kind = "CircuitBoard", variant = "QX-17" },
	{ kind = "CircuitBoard", variant = "QX-71" },
	{ kind = "CircuitBoard", variant = "QX-11" },
	{ kind = "Fuse" },
	{ kind = "Fuse" },
}

type Item = {
	kind: string,
	variant: string?,
	home: CFrame,
	model: Model?,
	holder: Player?,
}

local Items = {}

Items.Spots = SPOTS
Items.Variants = { CircuitBoard = { "QX-17", "QX-71", "QX-11" } }

local picked = Instance.new("BindableEvent")
Items.Picked = picked.Event

local all: { Item } = {}
-- Newest first: [1] is in the hand, [2] on the belt.
local held: { [Player]: { Item } } = {}
local lastRequest: { [Player]: number } = {}
local lastPlace: { [Player]: CFrame } = {}
local folder: Folder? = nil
local remote: RemoteEvent? = nil

local function container(): Folder
	local current = folder
	if current then
		return current
	end
	local made = Instance.new("Folder")
	made.Name = "Items"
	made.Parent = Workspace
	folder = made
	return made
end

local function title(item: Item): string
	local words = KINDS[item.kind].title
	return if item.variant then `{words} {item.variant}` else words
end

local function makePart(spec: Piece): Part
	local p = Instance.new("Part")
	p.Size = spec.size
	p.Color = spec.color
	p.Material = spec.material or Enum.Material.SmoothPlastic
	if spec.shape then
		p.Shape = spec.shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	return p
end

local function printCode(label: BasePart, code: string)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 100
	gui.LightInfluence = 1
	gui.MaxDistance = 30
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.Code
	text.TextScaled = true
	text.TextColor3 = DARK
	text.Text = code
	text.Parent = gui
	gui.Parent = label
end

local function build(item: Item): (Model, { Part })
	local model = Instance.new("Model")
	model.Name = item.kind
	local parts = {}
	for index, spec in KINDS[item.kind].pieces do
		local p = makePart(spec)
		p.Name = if index == 1 then "Body" else "Piece"
		p.Parent = model
		parts[index] = p
	end
	model.PrimaryPart = parts[1]
	if item.variant then
		printCode(parts[#parts], item.variant)
	end
	return model, parts
end

local function clearModel(item: Item)
	local model = item.model
	item.model = nil
	if model then
		model:Destroy()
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

-- Rays go past people. `also` is for a body that is on its way out.
local function characterParams(also: Instance?): RaycastParams
	local ignore: { Instance } = {}
	if also then
		table.insert(ignore, also)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	return params
end

-- True if this player is alive, on foot, close to the point and can see it.
function Items.canReach(player: Player, point: Vector3, distance: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return false
	end
	if (root.Position - point).Magnitude > distance then
		return false
	end
	local eye = root.Position + Vector3.new(0, 1.8, 0)
	return Workspace:Raycast(eye, point - eye, characterParams()) == nil
end

local function share(player: Player)
	local names = {}
	for _, item in held[player] or {} do
		table.insert(names, title(item))
	end
	player:SetAttribute("Carrying", HttpService:JSONEncode(names))
end

local pickUp: (Player, Item) -> ()

-- Lays a thing down in the world, with its prompt.
local function lay(item: Item, cframe: CFrame)
	clearModel(item)
	item.holder = nil
	local model, parts = build(item)
	for index, spec in KINDS[item.kind].pieces do
		parts[index].Anchored = true
		parts[index].CFrame = cframe * spec.at
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt:AddTag("SmallPrompt")
	prompt.ActionText = "Pick up"
	prompt.ObjectText = title(item)
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = true
	prompt.Triggered:Connect(function(player: Player)
		if item.model == model then
			pickUp(player, item)
		end
	end)
	prompt.Parent = parts[1]
	item.model = model
	model.Parent = container()
end

-- Puts a carried thing on its holder's hand or belt.
local function wear(player: Player, item: Item, isInHand: boolean)
	clearModel(item)
	local character = player.Character
	if not character then
		return
	end
	local limb = if isInHand
		then character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
		else character:FindFirstChild("LowerTorso") or character:FindFirstChild("Torso")
	if not limb or not limb:IsA("BasePart") then
		return
	end
	local grip: CFrame
	if isInHand then
		grip = CFrame.new(0, -0.2, -0.2)
		if item.kind == "Radio" then
			grip *= CFrame.new(0, -0.6, 0) * CFrame.Angles(0, math.pi, 0)
		else
			grip *= CFrame.Angles(0, math.rad(90), 0)
		end
	else
		grip = CFrame.new(-limb.Size.X / 2 - 0.2, 0, 0)
		if item.kind == "Radio" then
			grip *= CFrame.new(0, -0.6, 0) * CFrame.Angles(0, math.rad(-90), 0)
		else
			grip *= CFrame.Angles(0, 0, math.rad(90))
		end
	end

	local model, parts = build(item)
	for index, spec in KINDS[item.kind].pieces do
		local p = parts[index]
		local offset = grip * spec.at
		p.Anchored = false
		p.CFrame = limb.CFrame * offset
		local joint = Instance.new("Weld")
		joint.Part0 = limb
		joint.Part1 = p
		joint.C0 = offset
		joint.Parent = p
	end
	item.model = model
	model.Parent = character
end

local function dress(player: Player)
	for index, item in held[player] or {} do
		wear(player, item, index == 1)
	end
	share(player)
end

pickUp = function(player: Player, item: Item)
	local model = item.model
	local body = model and model.PrimaryPart
	if not body or item.holder or isTooSoon(player) then
		return
	end
	if not Items.canReach(player, body.Position + Vector3.new(0, 0.3, 0), REACH) then
		return
	end
	local list = held[player] or {}
	if #list >= MAX_CARRIED then
		if remote then
			remote:FireClient(player, "Full")
		end
		return
	end
	held[player] = list
	item.holder = player
	table.insert(list, 1, item)
	dress(player)
	picked:Fire(player, item.kind, item.variant)
end

-- Where a thing would come to rest if let go here. Nil if there is no floor.
local function landing(from: CFrame, forward: number, side: number, body: Instance?): CFrame?
	local params = characterParams(body)
	params.RespectCanCollide = true
	local look = Vector3.new(from.LookVector.X, 0, from.LookVector.Z)
	look = if look.Magnitude > 0.05 then look.Unit else Vector3.new(0, 0, -1)
	local origin = from.Position
	local goal = origin + look * forward + look:Cross(Vector3.yAxis) * side

	-- Never through a wall.
	local way = goal - origin
	if way.Magnitude > 0.05 then
		local wall = Workspace:Raycast(origin, way + way.Unit * 0.6, params)
		if wall then
			goal = origin + way.Unit * math.max(wall.Distance - 0.6, 0)
		end
	end
	local floor = Workspace:Raycast(goal, Vector3.new(0, -40, 0), params)
	if not floor or not floor.Instance.Anchored or floor.Position.Y > HIGHEST_REST then
		return nil
	end
	return CFrame.lookAt(floor.Position, floor.Position + look)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function dropAll(player: Player, from: CFrame?)
	local list = held[player]
	if not list then
		return
	end
	held[player] = nil
	for index, item in list do
		lay(item, (from and landing(from, 0, (index - 1.5) * 1.4, player.Character)) or item.home)
	end
	share(player)
end

local function dropOne(player: Player)
	local list = held[player]
	local root = rootOf(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not list or #list == 0 or not root or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return
	end
	local rest = landing(root.CFrame, 2.2, 0)
	if not rest then
		return
	end
	local item = table.remove(list, 1) :: Item
	lay(item, rest)
	dress(player)
end

local function watch(player: Player)
	local function arrive(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if not humanoid or not humanoid:IsA("Humanoid") then
			return
		end
		humanoid.Died:Connect(function()
			local root = rootOf(player)
			dropAll(player, if root then root.CFrame else lastPlace[player])
		end)
		-- A respawn that was not a death keeps what was carried. Wait for the
		-- body first.
		character:WaitForChild("RightHand", 5)
		character:WaitForChild("LowerTorso", 5)
		task.wait()
		if player.Character == character then
			dress(player)
		end
	end
	player.CharacterAdded:Connect(arrive)
	player.CharacterRemoving:Connect(function()
		local root = rootOf(player)
		if root then
			lastPlace[player] = root.CFrame
		end
	end)
	if player.Character then
		task.spawn(arrive, player.Character)
	end
	share(player)
end

local started = false

function Items.build()
	if started then
		return
	end
	started = true
	container()

	local drop = Instance.new("RemoteEvent")
	drop.Name = "ItemsDrop"
	drop.Parent = ReplicatedStorage
	remote = drop
	drop.OnServerEvent:Connect(function(player: Player)
		if not isTooSoon(player) then
			dropOne(player)
		end
	end)

	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local root = rootOf(player)
		dropAll(player, if root then root.CFrame else lastPlace[player])
		lastRequest[player] = nil
		lastPlace[player] = nil
	end)
end

-- Adds one more of a kind at a place. There is only ever one blank drive.
function Items.spawn(kind: string, cframe: CFrame, variant: string?): boolean
	assert(KINDS[kind], "No item " .. kind)
	if kind == "BlankDrive" then
		for _, item in all do
			if item.kind == kind then
				return false
			end
		end
	end
	if kind == "CircuitBoard" then
		variant = variant or Items.Variants.CircuitBoard[1]
	end
	local item: Item = { kind = kind, variant = variant, home = cframe }
	table.insert(all, item)
	lay(item, cframe)
	return true
end

-- Puts a thing of this kind here: one that is lying about if there is one,
-- otherwise a new one. A carried blank drive is left where it is.
function Items.place(kind: string, cframe: CFrame, variant: string?): boolean
	for _, item in all do
		if item.kind == kind and not item.holder and (not variant or item.variant == variant) then
			item.home = cframe
			lay(item, cframe)
			return true
		end
	end
	return Items.spawn(kind, cframe, variant)
end

-- Takes everything back and hides it all again.
function Items.reset(random: Random)
	for _, item in all do
		clearModel(item)
	end
	table.clear(all)
	local holders = {}
	for player in held do
		table.insert(holders, player)
	end
	table.clear(held)
	for _, player in holders do
		share(player)
	end

	local free = table.clone(SPOTS)
	random:Shuffle(free)
	-- The pickiest things choose first, which GAME's order takes care of.
	for _, wanted in GAME do
		for index, spot in free do
			if (wanted.isNear and spot.zone == "plant") or (wanted.isLong and spot.small) then
				continue
			end
			table.remove(free, index)
			Items.spawn(wanted.kind, spot.cframe, wanted.variant)
			break
		end
	end
end

function Items.has(player: Player, kind: string, variant: string?): boolean
	for _, item in held[player] or {} do
		if item.kind == kind and (not variant or item.variant == variant) then
			return true
		end
	end
	return false
end

-- Uses up one carried thing of this kind. The one in the hand goes first.
function Items.use(player: Player, kind: string): boolean
	local list = held[player]
	if not list then
		return false
	end
	for index, item in list do
		if item.kind == kind then
			table.remove(list, index)
			clearModel(item)
			table.remove(all, table.find(all, item) :: number)
			dress(player)
			return true
		end
	end
	return false
end

-- What a player has, hand first.
function Items.carried(player: Player): { { kind: string, variant: string? } }
	local result = {}
	for _, item in held[player] or {} do
		table.insert(result, { kind = item.kind, variant = item.variant })
	end
	return result
end

-- Everything a player carries falls where they were taken.
function Items.dropEverything(player: Player, at: Vector3)
	dropAll(player, CFrame.new(at + Vector3.new(0, 3, 0)))
end

return Items
