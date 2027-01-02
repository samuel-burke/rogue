--!strict
-- The things players find, carry and use. The server decides everything.
--
-- A player has six slots. The first three are for the sidearm, the rifle and the flashlight, which
-- everybody has and nobody can drop (Items.issue). A player can move things to other slots, and
-- what everybody has comes back there, also in the next game (Items.arrange, Items.Moved). At most one thing is in the hand and the rest hang
-- on the belt, where they work just as well. What is in the hand can be put away
-- at any time (Hands.luau, which also covers the extinguisher and heavy loads).
-- A thing keeps its slot until it is dropped or used up. Every kind has a use, and says so (client/ItemsHud.luau, which also
-- points to where it goes: parts tagged "ItemUse" with that kind in their
-- "Kinds" attribute). Models are rebuilt every time a thing
-- moves, so losing a character can never lose an item.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Hands = require(script.Parent.Hands)
local ItemKinds = require(ReplicatedStorage.Shared.ItemKinds)
local LegendaryGuns = require(ReplicatedStorage.Shared.LegendaryGuns)
local Props = require(script.Parent.Props)
local Skins = require(ReplicatedStorage.Shared.Skins)

local MAX_CARRIED = ItemKinds.Slots
local PROMPT_DISTANCE = 7
local REACH = 10 -- the server's limit, a little more than the prompt's
local COOLDOWN = 0.4
local SELECT_COOLDOWN = 0.08
-- Anything that would come to rest above this is in the sky, so it goes home.
local HIGHEST_REST = 80

type Piece = ItemKinds.Piece
local KINDS = ItemKinds.Kinds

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

	-- Half out from under it, or the truck is in the way of anybody close, and
	-- between its door and its tailgate, or E gets you a seat.
	{ name = "Under the west truck", zone = "yard", cframe = at(-62.2, GROUND, 21.7, 90) },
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
-- Doors.reset puts the drive and more kits inside the locked stores.
local GAME: { { kind: string, isNear: boolean?, isLong: boolean? } } = {
	{ kind = "Crowbar", isNear = true, isLong = true },
	{ kind = "Screwdriver", isNear = true },
	{ kind = "KeyCard", isNear = true },
	{ kind = "RepairKit", isNear = true },
}

type Item = {
	kind: string,
	home: CFrame,
	model: Model?,
	holder: Player?,
	slot: number?,
}

local Items = {}

Items.Spots = SPOTS

local picked = Instance.new("BindableEvent")
Items.Picked = picked.Event
local moved = Instance.new("BindableEvent")
Items.Moved = moved.Event -- the player, and the slot of each kind that everybody has

local all: { Item } = {}
-- Everything a player carries, last touched first.
local held: { [Player]: { Item } } = {}
-- The one of those that is in the hand, if any.
local inHand: { [Player]: Item } = {}
-- Out without being in the hand: a passenger's sidearm (Items.brandish).
local brandished: { [Player]: Item } = {}
local lastRequest: { [Player]: number } = {}
local lastSelect: { [Player]: number } = {}
local lastPlace: { [Player]: CFrame } = {}
local issued: { string } = {} -- what everybody always has one of, in the order of their slots
local belts: { [Player]: { [string]: number } } = {} -- where a player has put those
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
	return KINDS[item.kind].title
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

-- The model of its own that the skin somebody has on for a gun comes with, if it has one and
-- it has been uploaded (shared/LegendaryGuns.luau).
local function ownModel(player: Player?, kind: string): string?
	local skin = if player and table.find(Skins.GUNS, kind) then Skins.get(player:GetAttribute(Skins.attribute(kind))) else nil
	local name = skin and skin.model
	return if name and LegendaryGuns.get(name) and Props.has(name) then name else nil
end

-- With a model, the first block is there alone, unseen, and carries it.
local function build(item: Item, player: Player?): (Model, { Part })
	local model = Instance.new("Model")
	model.Name = item.kind
	local parts = {}
	local pieces = KINDS[item.kind].pieces
	local own = ownModel(player, item.kind)
	local look = LegendaryGuns.get(own)
	local name = own or ItemKinds.Models[item.kind] or item.kind
	if not Props.has(name) then
		name = item.kind -- the older one
	end
	local gun = KINDS[item.kind].gun
	if gun then
		-- So client/GunFx.luau knows it, whatever it is drawn with.
		model:SetAttribute("Gun", item.kind)
		model:SetAttribute("Look", own)
	end
	if Props.has(name) then
		local body = makePart(pieces[1])
		body.Name = "Body"
		body.Parent = model
		-- The kit's latches are at its front, and the blocks had them at the back.
		local turn = CFrame.Angles(0, if item.kind == "RepairKit" then math.pi else 0, 0)
		Props.wear(name, body, pieces[1].at:Inverse() * turn)
		body.Transparency = 1
		model.PrimaryPart = body
		for _, spec in if gun then pieces else {} do
			-- The number on the back of a gun is the game's, whatever it is drawn with.
			if spec.name == "Counter" then
				local counter = makePart(spec)
				counter.Name = "Counter"
				local place = if look then look.counter.at else spec.at
				if look then
					counter.Size = look.counter.size
				end
				counter.CFrame = body.CFrame * pieces[1].at:Inverse() * place
				local joint = Instance.new("Weld")
				joint.Part0 = body
				joint.Part1 = counter
				joint.C0 = pieces[1].at:Inverse() * place
				joint.Parent = counter
				counter.Parent = model
			end
		end
		return model, { body }
	end
	for index, spec in pieces do
		local p = makePart(spec)
		p.Name = if index == 1 then "Body" else spec.name or "Piece"
		p.Parent = model
		parts[index] = p
	end
	model.PrimaryPart = parts[1]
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
		table.insert(names, { kind = item.kind, title = title(item), slot = item.slot, hand = inHand[player] == item, own = table.find(issued, item.kind) ~= nil })
	end
	player:SetAttribute("Carrying", HttpService:JSONEncode(names))
end

local pickUp: (Player, Item) -> ()

local function isSlot(value: unknown): boolean
	return type(value) == "number" and value % 1 == 0 and value >= 1 and value <= MAX_CARRIED
end

local function inSlot(player: Player, slot: number): Item?
	for _, item in held[player] or {} do
		if item.slot == slot then
			return item
		end
	end
	return nil
end

-- The slot that is kept for one of the things everybody has.
local function homeOf(player: Player, kind: string): number?
	local belt = belts[player]
	return if belt and belt[kind] then belt[kind] else table.find(issued, kind)
end

local function isKept(player: Player, slot: number): boolean
	for _, kind in issued do
		if homeOf(player, kind) == slot then
			return true
		end
	end
	return false
end

-- The lowest slot with nothing in it. What everybody has keeps its own.
local function freeSlot(player: Player): number?
	for slot = 1, MAX_CARRIED do
		if not inSlot(player, slot) and not isKept(player, slot) then
			return slot
		end
	end
	return nil
end

-- Two slots change places. One of them may be empty.
local function move(player: Player, from: number, to: number)
	local item, other = inSlot(player, from), inSlot(player, to)
	if not item or from == to then
		return
	end
	-- An empty slot can be kept for something that is on its way with a new body.
	if not other and isKept(player, to) then
		return
	end
	local belt: { [string]: number } = {}
	for _, kind in issued do
		belt[kind] = homeOf(player, kind) :: number
	end
	item.slot = to
	if belt[item.kind] then
		belt[item.kind] = to
	end
	if other then
		other.slot = from
		if belt[other.kind] then
			belt[other.kind] = from
		end
	end
	belts[player] = belt
	share(player)
	moved:Fire(player, table.clone(belt))
end

-- Puts what everybody has where this player had it last time.
function Items.arrange(player: Player, saved: { [string]: number })
	local belt, taken = {}, {}
	for _, kind in issued do
		local slot = saved[kind]
		if not isSlot(slot) or taken[slot] then
			return -- not a whole belt: from another version, so the usual one stays
		end
		belt[kind], taken[slot] = slot, true
	end
	belts[player] = belt
	-- What was found goes to what is left.
	local list = held[player] or {}
	for _, item in list do
		item.slot = belt[item.kind]
	end
	for _, item in list do
		item.slot = item.slot or freeSlot(player)
	end
	share(player)
end

-- Lays a thing down in the world, with its prompt.
local function lay(item: Item, cframe: CFrame)
	clearModel(item)
	item.holder = nil
	local model, parts = build(item)
	local gun = KINDS[item.kind].gun
	local rest = if gun then cframe * gun.rest else cframe
	for index, p in parts do
		p.Anchored = true
		p.CFrame = rest * KINDS[item.kind].pieces[index].at
	end
	-- What the model is tied to has moved: the joint holds only while it is loose.
	for _, mesh in if gun then model:GetDescendants() else {} do
		local joint = if mesh:IsA("BasePart") then mesh:FindFirstChildOfClass("Weld") else nil
		if joint and joint.Part0 then
			mesh.CFrame = joint.Part0.CFrame * joint.C0
		end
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

-- Puts a carried thing in its holder's hand, or on the belt: at the right, the
-- left or the back.
local function wear(player: Player, item: Item, place: "Hand" | "Right" | "Left" | "Back" | "Holster" | "Sling")
	clearModel(item)
	local character = player.Character
	if not character then
		return
	end
	local isOut = place == "Hand"
	local limb = if isOut
		then character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
		else character:FindFirstChild("LowerTorso") or character:FindFirstChild("Torso")
	if not limb or not limb:IsA("BasePart") then
		return
	end
	local grip: CFrame
	if isOut then
		grip = CFrame.new(0, -0.2, -0.2)
		if item.kind == "RepairKit" then
			-- Hangs from its handle.
			grip = CFrame.new(0, -1.15, 0)
		end
		grip *= CFrame.Angles(0, math.rad(90), 0)
		if KINDS[item.kind].gun then
			-- The arm is straight out when it aims, so along the hand's -Y is ahead.
			grip = ItemKinds.hold(limb.Size)
		end
	elseif place == "Holster" then
		-- Barrel down along the right thigh, the grip at the belt.
		grip = CFrame.new(limb.Size.X / 2 + 0.17, 0.05, 0) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.new(0, -0.4, 0.2)
	elseif place == "Sling" then
		-- Across the back, the stock over the right shoulder.
		-- The rifle lies the other way, under it.
		local isRifle = item.kind == "Rifle"
		grip = CFrame.new(if isRifle then -0.3 else 0.25, 1.35, limb.Size.Z / 2 + (if isRifle then 0.2 else 0.48)) * CFrame.Angles(0, 0, math.rad(if isRifle then 34 else -32)) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.Angles(0, 0, math.rad(90))
	elseif place == "Back" then
		-- Flat across the small of the back.
		grip = CFrame.new(0, 0.05, limb.Size.Z / 2 + (if item.kind == "RepairKit" then 0.55 else 0.2))
	else
		local side = if place == "Left" then -1 else 1
		-- Against the hip, not beside it.
		grip = CFrame.new(side * (limb.Size.X / 2 + (if item.kind == "RepairKit" then 0.2 else 0.04)), 0, 0)
		if item.kind == "RepairKit" then
			grip *= CFrame.new(side * 0.4, -0.5, 0) * CFrame.Angles(0, math.rad(90), 0)
		else
			grip *= CFrame.Angles(0, 0, math.rad(90))
		end
	end

	local model, parts = build(item, player)
	for index, p in parts do
		local offset = grip * KINDS[item.kind].pieces[index].at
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
	local belt: { "Right" | "Left" | "Back" } = if Items.has(player, "Sidearm") then { "Left", "Back" } else { "Right", "Left", "Back" }
	local used = 0
	for _, item in held[player] or {} do
		if inHand[player] == item or brandished[player] == item then
			wear(player, item, "Hand")
		elseif item.kind == "Sidearm" then
			wear(player, item, "Holster")
		elseif item.kind == "Shotgun" or item.kind == "Rifle" then
			wear(player, item, "Sling")
		else
			used += 1
			wear(player, item, belt[math.min(used, #belt)])
		end
	end
	share(player)
end

-- The hand lets go of what is in it. It stays with the player.
local function release(player: Player, item: Item)
	if inHand[player] == item then
		inHand[player] = nil
		Hands.free(player, item.kind)
	end
end

-- Puts a carried thing in the hand. False, and on the belt, if the hands are not
-- free for it.
local function takeOut(player: Player, item: Item): boolean
	local list = held[player]
	local index = list and table.find(list, item)
	if not list or not index then
		return false
	end
	if inHand[player] == item then
		return true
	end
	local isOut = Hands.take(player, item.kind, function()
		if inHand[player] == item then
			inHand[player] = nil
			dress(player)
		end
	end)
	if isOut then
		table.remove(list, index)
		table.insert(list, 1, item)
		inHand[player] = item
	end
	dress(player)
	return isOut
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
	held[player] = list
	local free = freeSlot(player)
	-- With every slot full, what is in the hand is swapped for the new thing.
	-- Nothing leaves the belt unasked, and what everybody has never does.
	local wasOut = inHand[player]
	if free then
		item.slot = free
	elseif not wasOut or table.find(issued, wasOut.kind) then
		Items.tell(player, "Your slots are full. Take out what you want to swap.")
		return
	else
		local old = table.remove(list, table.find(list, wasOut) :: number) :: Item
		release(player, old)
		item.slot = old.slot
		old.slot = nil
		lay(old, body.CFrame * KINDS[item.kind].pieces[1].at:Inverse())
	end
	item.holder = player
	-- An empty hand takes it. Otherwise it goes on the belt.
	table.insert(list, 1, item)
	if Hands.holding(player) then
		dress(player)
	else
		takeOut(player, item)
	end
	picked:Fire(player, item.kind)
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
	local out = inHand[player]
	if out then
		release(player, out)
	end
	held[player] = nil
	brandished[player] = nil
	for index, item in list do
		item.slot = nil
		if table.find(issued, item.kind) then
			-- They get another with their next body, so none is left lying about.
			clearModel(item)
			table.remove(all, table.find(all, item) :: number)
			continue
		end
		lay(item, (from and landing(from, 0, (index - 1.5) * 1.4, player.Character)) or item.home)
	end
	share(player)
end

-- Gives this player the things everybody has, unless they have one or are full.
local function equip(player: Player)
	for _, kind in issued do
		if Items.has(player, kind) then
			continue
		end
		local list = held[player] or {}
		local slot = homeOf(player, kind)
		if not slot or inSlot(player, slot) then
			slot = freeSlot(player)
		end
		if slot then
			local item: Item = { kind = kind, home = CFrame.new(0, 0.7, -9), holder = player, slot = slot }
			table.insert(all, item)
			table.insert(list, item)
			held[player] = list
			share(player)
		end
	end
end

-- Lays down what is in the hand. The belt keeps the rest.
local function dropOne(player: Player)
	local list = held[player]
	local item = inHand[player]
	local root = rootOf(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not list or not item or not root or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return
	end
	if table.find(issued, item.kind) then
		Hands.away(player) -- theirs for good: it only goes back on the belt
		return
	end
	local rest = landing(root.CFrame, 2.2, 0)
	if not rest then
		return
	end
	release(player, item)
	table.remove(list, table.find(list, item) :: number)
	item.slot = nil
	lay(item, rest)
	dress(player)
end

-- Puts the thing in this slot in the hand.
local function choose(player: Player, slot: number)
	local list = held[player]
	local now = os.clock()
	if not list or now - (lastSelect[player] or 0) < SELECT_COOLDOWN then
		return
	end
	for _, item in list do
		if item.slot == slot then
			lastSelect[player] = now
			takeOut(player, item)
			return
		end
	end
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
			equip(player)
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
	-- For the hotbar's pictures and the cutters (client/ItemsHud.luau, MoveProps.luau).
	Props.shareMachine()
	Props.shareWar()
	Props.share({ "Crowbar", "Screwdriver", "KeyCard", "RepairKit", "TrapDrive", "Extinguisher", "Cutters", "Sidearm", "Shotgun", "AirSidearm", "AirShotgun", "AirRifle", "Vesper", "Halberd", "Breakwater", "FineSidearm", "FineRifle", "FineShotgun", "AirCharge", "CityLow", "CityMid", "CityHigh", "CityLamp", "SiegeHull", "SiegePlateSide", "SiegePlateFront", "SiegeVent", "SiegeCannon", "SiegeThigh", "SiegeShin" })
	if started then
		return
	end
	started = true
	container()
	Hands.start()

	local drop = Instance.new("RemoteEvent")
	drop.Name = "ItemsDrop"
	drop.Parent = ReplicatedStorage
	remote = drop
	drop.OnServerEvent:Connect(function(player: Player, slot: unknown, from: unknown, to: unknown)
		if type(slot) == "number" then
			choose(player, slot)
		elseif slot == "Move" then
			if isSlot(from) and isSlot(to) then
				move(player, from :: number, to :: number)
			end
		elseif slot == "Away" then
			local now = os.clock()
			if now - (lastSelect[player] or 0) >= SELECT_COOLDOWN then
				lastSelect[player] = now
				Hands.away(player)
			end
		elseif slot == nil and not isTooSoon(player) then
			dropOne(player)
		end
	end)

	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	-- Another skin on a gun can be another model: then it is made again, in the hand or on the
	-- back. Paint is put on by the client (Paint.luau).
	local function watchSkins(player: Player)
		for _, kind in Skins.GUNS do
			local was = ownModel(player, kind)
			player:GetAttributeChangedSignal(Skins.attribute(kind)):Connect(function()
				local now = ownModel(player, kind)
				if now ~= was then
					was = now
					if Items.has(player, kind) then
						dress(player)
					end
				end
			end)
		end
	end
	Players.PlayerAdded:Connect(watchSkins)
	for _, player in Players:GetPlayers() do
		watchSkins(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local root = rootOf(player)
		dropAll(player, if root then root.CFrame else lastPlace[player])
		lastRequest[player] = nil
		lastSelect[player] = nil
		belts[player] = nil
		lastPlace[player] = nil
	end)
end

-- Adds one more of a kind at a place. There is only ever one blank drive.
function Items.spawn(kind: string, cframe: CFrame): boolean
	assert(KINDS[kind], "No item " .. kind)
	if kind == "BlankDrive" then
		for _, item in all do
			if item.kind == kind then
				return false
			end
		end
	end
	local item: Item = { kind = kind, home = cframe }
	table.insert(all, item)
	lay(item, cframe)
	return true
end

-- Puts a thing of this kind here: one that is lying about if there is one,
-- otherwise a new one. A carried blank drive is left where it is.
function Items.place(kind: string, cframe: CFrame): boolean
	for _, item in all do
		if item.kind == kind and not item.holder then
			item.home = cframe
			lay(item, cframe)
			return true
		end
	end
	return Items.spawn(kind, cframe)
end

-- Takes everything back and hides it all again.
function Items.reset(random: Random)
	for player, item in table.clone(inHand) do
		release(player, item)
	end
	for _, item in all do
		clearModel(item)
	end
	table.clear(all)
	local holders = {}
	for player in held do
		table.insert(holders, player)
	end
	table.clear(held)
	table.clear(brandished)
	for _, player in holders do
		share(player)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			equip(player)
			dress(player)
		end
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
			Items.spawn(wanted.kind, spot.cframe)
			break
		end
	end
end

-- From now on everybody has one of these, and gets another with a new body.
function Items.issue(kind: string)
	assert(KINDS[kind], "No item " .. kind)
	if not table.find(issued, kind) then
		table.insert(issued, kind)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			equip(player)
			dress(player)
		end
	end
end

function Items.has(player: Player, kind: string): boolean
	for _, item in held[player] or {} do
		if item.kind == kind then
			return true
		end
	end
	return false
end

-- Shows a carried thing in the hand of somebody whose hands are not free for it, such
-- as a passenger who fires. False if they have none. `nil` puts it back.
function Items.brandish(player: Player, kind: string?): boolean
	local wanted: Item? = nil
	for _, item in if kind then held[player] or {} else {} do
		if item.kind == kind then
			wanted = item
			break
		end
	end
	if brandished[player] ~= wanted then
		brandished[player] = wanted
		dress(player)
	end
	return wanted ~= nil
end

-- One of this kind that has been left lying further than `reach` from `at`, with
-- nobody near it, goes back to where it belongs.
function Items.bringBack(kind: string, at: Vector3, reach: number)
	for _, item in all do
		local body = item.model and item.model.PrimaryPart
		if item.kind ~= kind or item.holder or not body or (body.Position - at).Magnitude < reach then
			continue
		end
		local isAlone = true
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			isAlone = isAlone and (root == nil or (root.Position - body.Position).Magnitude > 90)
		end
		if isAlone then
			lay(item, item.home)
		end
	end
end

-- What is lying about, and where (Comforts.luau).
function Items.lying(): { { kind: string, at: Vector3 } }
	local result = {}
	for _, item in all do
		local body = item.model and item.model.PrimaryPart
		if body and not item.holder then
			table.insert(result, { kind = item.kind, at = body.Position })
		end
	end
	return result
end

-- Uses up one carried thing of this kind. The one in the hand goes first.
function Items.use(player: Player, kind: string): boolean
	local list = held[player]
	if not list then
		return false
	end
	local item: Item? = inHand[player]
	if not item or item.kind ~= kind then
		item = nil
		for _, other in list do
			if other.kind == kind then
				item = other
				break
			end
		end
	end
	if not item then
		return false
	end
	release(player, item)
	table.remove(list, table.find(list, item) :: number)
	clearModel(item)
	table.remove(all, table.find(all, item) :: number)
	dress(player)
	return true
end

-- Brings a carried thing out for a job, such as the crowbar while it pries, and
-- puts it back `seconds` later if it was not out before.
function Items.ready(player: Player, kind: string, seconds: number)
	local out = inHand[player]
	if out and out.kind == kind then
		return
	end
	for _, item in held[player] or {} do
		if item.kind == kind then
			if takeOut(player, item) then
				task.delay(seconds, function()
					if inHand[player] == item then
						Hands.stow(player)
					end
				end)
			end
			return
		end
	end
end

-- What a player has, last touched first.
function Items.carried(player: Player): { { kind: string } }
	local result = {}
	for _, item in held[player] or {} do
		table.insert(result, { kind = item.kind })
	end
	return result
end

-- A note for one player's screen, such as why a thing cannot be used yet.
function Items.tell(player: Player, words: string)
	if remote then
		remote:FireClient(player, words)
	end
end

-- Takes every one of a kind out of the game, wherever it is.
function Items.remove(kind: string)
	for index = #all, 1, -1 do
		local item = all[index]
		if item.kind ~= kind then
			continue
		end
		local holder = item.holder
		if holder then
			Items.use(holder, kind)
		else
			clearModel(item)
			table.remove(all, index)
		end
	end
end

return Items
