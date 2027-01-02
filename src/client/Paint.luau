--!strict
-- Puts the skins on (shared/Skins.luau): on the guns each player carries, and on a vehicle
-- whose driver brought one. Only for looks, so every client does it for itself, and nothing
-- the server built is changed.
--
-- A painted part wears another surface, from ReplicatedStorage.Shared.Paints (made by
-- tools/make_paints.py). There the paint is left clear, so the part's own Color is seen
-- through it, with all the scratches, bolts and letters still over it. One such surface does
-- for every colour. Without it (nothing uploaded yet) the old surface is only tinted.
--
-- A skin of shared/RealSkins.luau comes with another mesh as well: the same gun, laid out on a
-- picture of its own. The two go on together and come off together.
--
--   Paint.start()
--   Paint.put(model, skin?)    one model now. Nil takes the paint off again

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local EpicSkins = require(Shared.EpicSkins)
local MoreSkins = require(Shared.MoreSkins)
local RealSkins = require(Shared.RealSkins)
local Salvage = require(Shared.Salvage)
local Skins = require(Shared.Skins)

type Was = { surface: Instance?, color: Color3, tint: Color3?, mesh: MeshPart? }

local Paint = {}
local was: { [BasePart]: Was } = {}
local linked: { [BasePart]: boolean } = {}
local WHITE = Color3.new(1, 1, 1)

-- Inside, or rubber, or cracks in the glass: no paint there.
local BARE: { [string]: boolean } = { Cabin = true, Deck = true, Cracks = true, Interior = true, Glass = true, Trim = true, Counter = true }
local LAMPS: { [string]: boolean } = { Glow = true, SlideGlow = true }

local function sheets(): Instance?
	return Shared:FindFirstChild("Paints")
end

-- The surface for this part: "AirRifle", "Packer", "PackerDented" and so on. The props are
-- called "<Name><Piece>Prop" (server/Props.luau). The longest name that fits is the one.
function Paint.sheetOf(part: Instance, model: Instance): string?
	local folder = sheets()
	if not folder then
		return nil
	end
	local best: string? = nil
	local at: Instance? = part.Parent
	while at do
		for _, sheet in folder:GetChildren() do
			if string.sub(at.Name, 1, #sheet.Name) == sheet.Name and (not best or #sheet.Name > #best) then
				best = sheet.Name
			end
		end
		if at == model then
			break
		end
		at = at.Parent
	end
	-- The roadster's own pieces lie in the car itself (server/Car.luau).
	return best or if model:HasTag("ThrusterCar") and folder:FindFirstChild("Car") then "Car" else nil
end

local function isBare(part: BasePart, model: Instance): boolean
	if BARE[part.Name] or string.sub(part.Name, 1, 5) == "Wheel" then
		return true
	end
	local at: Instance? = part.Parent
	while at and at ~= model do
		if string.find(at.Name, "Wheel") or string.find(at.Name, "Steer") then
			return true
		end
		at = at.Parent
	end
	return false
end

-- What it was, for as long as there is such a part. (A weak table would forget parts that
-- are still there: nothing else in Lua holds on to them.)
local function keep(part: BasePart, old: Was)
	was[part] = old
	if not linked[part] then
		linked[part] = true
		part.Destroying:Once(function()
			was[part], linked[part] = nil, nil
			if old.surface and old.surface.Parent == nil then
				old.surface:Destroy()
			end
			if old.mesh then
				old.mesh:Destroy()
			end
		end)
	end
end

-- Gives a part the shape of another one. It is the same gun, so its size and its place stay.
local function shape(part: MeshPart, as: MeshPart): boolean
	local size = part.Size
	local isDone = pcall(function()
		part:ApplyMesh(as)
	end)
	part.Size = size
	return isDone
end

local function strip(part: BasePart)
	local old = was[part]
	if not old then
		return
	end
	was[part] = nil
	part.Color = old.color
	if old.mesh then
		shape(part :: MeshPart, old.mesh)
		old.mesh:Destroy()
	end
	local own = old.surface
	if own then
		local painted = part:FindFirstChild("Painted")
		if painted then
			painted:Destroy()
			own.Parent = part
		end
		if old.tint then
			(own :: SurfaceAppearance).Color = old.tint
		end
	end
end

local function cover(part: BasePart, model: Instance, skin: Skins.Skin)
	strip(part)
	if LAMPS[part.Name] then
		if skin.glow then
			keep(part, { surface = nil, color = part.Color })
			part.Color = skin.glow
		end
		return
	elseif skin.model or part.Material == Enum.Material.Neon or isBare(part, model) then
		return
	end
	local own = part:FindFirstChildOfClass("SurfaceAppearance")
	local folder = sheets()
	local plain: MeshPart? = nil -- the mesh it had, if it gets another
	local name = nil
	if RealSkins.isOurs(skin.sheet) then
		local fine = if own then RealSkins.mesh(skin.sheet, part, model, folder, ReplicatedStorage:FindFirstChild("HandModels")) else nil
		if fine then
			local copy = part:Clone() :: MeshPart
			copy:ClearAllChildren()
			if shape(part :: MeshPart, fine) then
				plain, name = copy, skin.sheet
			else
				copy:Destroy()
			end
		end
	else
		name = EpicSkins.sheet(skin.sheet, part, model, folder)
	end
	name = name or MoreSkins.sheet(skin.pattern, Paint.sheetOf(part, model), folder)
	local color = MoreSkins.color(skin.color, skin.accent, part)
	local sheet = if name and folder then folder:FindFirstChild(name) else nil
	if own and sheet then
		keep(part, { surface = own, color = part.Color, mesh = plain })
		local painted = sheet:Clone()
		painted.Name = "Painted"
		own.Parent = nil
		painted.Parent = part
		part.Color = color
	elseif own then
		keep(part, { surface = own, color = part.Color, tint = (own :: SurfaceAppearance).Color or WHITE })
		-- It can only get darker this way, so half of it is left out.
		local most = math.max(color.R, color.G, color.B)
		local full = Color3.new(color.R / most, color.G / most, color.B / most);
		(own :: SurfaceAppearance).Color = WHITE:Lerp(full:Lerp(color, 0.5), 0.8)
	elseif model:GetAttribute("Gun") and not part:IsA("MeshPart") then
		-- The plain blocks of a gun that has no model yet.
		keep(part, { surface = nil, color = part.Color })
		part.Color = part.Color:Lerp(skin.color, 0.8)
	end
end

function Paint.put(model: Instance, skin: Skins.Skin?)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			if skin then
				cover(part, model, skin)
			else
				strip(part)
			end
		end
	end
end

-- GUNS ------------------------------------------------------------------------------

local function gunSkin(player: Player, model: Instance): (Skins.Skin?, boolean)
	local kind = model:GetAttribute("Gun")
	if type(kind) ~= "string" then
		return nil, false
	end
	return Skins.get(player:GetAttribute(Skins.attribute(kind))), true
end

local function watchPlayer(player: Player)
	local function dress(model: Instance)
		local skin, isGun = gunSkin(player, model)
		if isGun then
			Paint.put(model, skin)
		end
	end
	local function onCharacter(character: Model)
		-- A gun is a new model each time it goes from the hip to the hand (server/Items.luau),
		-- and the one before the eyes is a copy of that (GunView.luau).
		character.ChildAdded:Connect(dress)
		for _, model in character:GetChildren() do
			dress(model)
		end
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
	for _, slot in Skins.GUNS do
		player:GetAttributeChangedSignal(Skins.attribute(slot)):Connect(function()
			for _, model in if player.Character then player.Character:GetChildren() else {} do
				dress(model)
			end
		end)
	end
end

-- VEHICLES ----------------------------------------------------------------------------

local function watchVehicle(model: Instance)
	local function skinOf(): Skins.Skin?
		local skin = Skins.get(model:GetAttribute("Paint"))
		return if skin and not table.find(Skins.GUNS, skin.slot) then skin else nil
	end
	model:GetAttributeChangedSignal("Paint"):Connect(function()
		Paint.put(model, skinOf())
	end)
	-- Dented or smashed it gets other pieces.
	model.DescendantAdded:Connect(function(part: Instance)
		if part:IsA("BasePart") and not was[part] then
			-- Its surface and its place come with it, a moment later.
			task.defer(function()
				local skin = skinOf()
				if skin and part.Parent then
					cover(part, model, skin)
				end
			end)
		end
	end)
	local skin = skinOf()
	if skin then
		Paint.put(model, skin)
	end
end

-- THE HANDLE ---------------------------------------------------------------------------

-- "Drive" on the driver's door of one that is still locked says so, and how far it is.
-- It opens nothing and shuts nothing: the server asks for itself (Salvage.mayDrive).
function Paint.label(model: Instance, tier: unknown, own: any)
	local kind = if model:HasTag("ThrusterCar") then "Roadster" else model:GetAttribute("Kind")
	if type(kind) ~= "string" then
		return
	end
	local mayDrive = Salvage.mayDrive(tier, kind)
	for _, prompt in model:GetDescendants() do
		if not prompt:IsA("ProximityPrompt") then
			continue
		end
		local action, title = prompt:GetAttribute("WasAction") or prompt.ActionText, prompt:GetAttribute("WasObject") or prompt.ObjectText
		if action ~= "Drive" then
			continue
		end
		prompt:SetAttribute("WasAction", action)
		prompt:SetAttribute("WasObject", title)
		local step = if type(own) == "table" and type(own.tier) == "number" then Salvage.ORDER[own.tier + 1] else nil
		prompt.ActionText = if mayDrive then action :: string elseif step and step.kind == kind then `Locked  {own.got} of {own.need}` else "Locked"
	end
end

local isStarted = false
function Paint.start(decode: (unknown) -> any)
	if isStarted then
		return
	end
	isStarted = true
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	local me = Players.LocalPlayer
	local vehicles: { Instance } = {}
	local function label()
		for index = #vehicles, 1, -1 do
			if vehicles[index].Parent == nil then
				table.remove(vehicles, index)
			else
				Paint.label(vehicles[index], me:GetAttribute("DriveTier"), decode(me:GetAttribute("Rewards")))
			end
		end
	end
	for _, tag in { "TownCar", "ThrusterCar" } do
		local function add(model: Instance)
			table.insert(vehicles, model)
			watchVehicle(model)
			task.delay(1, label) -- its handles may come after it
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
		for _, model in CollectionService:GetTagged(tag) do
			add(model)
		end
	end
	me:GetAttributeChangedSignal("DriveTier"):Connect(label)
	me:GetAttributeChangedSignal("Rewards"):Connect(label)
	label()
end

return Paint
