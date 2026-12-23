--!strict
-- Gives every character the same crew suit and helmet. No avatar accessories,
-- clothing, name tags or spawn bubble. Each player gets their own accent colour.
--
-- Call `Crew.start()` before any character loads. The extra parts live in a
-- Model called "CrewGear" inside the character (12 parts). The helmet light is
-- a PointLight called "CrewLight"; client/View.luau turns it off at a distance.

local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")

local WALK_SPEED = 13
local JUMP_HEIGHT = 3

local SUIT = Color3.fromRGB(34, 39, 47)
local PANEL = Color3.fromRGB(50, 56, 66)
local GLOVE = Color3.fromRGB(19, 21, 25)
local BOOT = Color3.fromRGB(14, 15, 18)
local VISOR = Color3.fromRGB(70, 145, 165)

local ACCENTS = {
	Color3.fromRGB(70, 205, 225), -- cyan
	Color3.fromRGB(240, 165, 60), -- amber
	Color3.fromRGB(130, 220, 120), -- green
	Color3.fromRGB(190, 130, 245), -- violet
	Color3.fromRGB(240, 90, 95), -- red
	Color3.fromRGB(235, 235, 240), -- white
	-- The server can hold twelve, and no two should look or be named alike.
	Color3.fromRGB(65, 105, 245), -- blue
	Color3.fromRGB(245, 135, 200), -- pink
	Color3.fromRGB(240, 230, 80), -- yellow
	Color3.fromRGB(160, 105, 65), -- brown
	Color3.fromRGB(135, 35, 65), -- maroon
	Color3.fromRGB(120, 125, 135), -- grey
}

local SUIT_NAMES =
	{ "CYAN", "AMBER", "GREEN", "VIOLET", "RED", "WHITE", "BLUE", "PINK", "YELLOW", "BROWN", "MAROON", "GREY" }

local Crew = {}

local slots: { [Player]: number } = {}

local function takeSlot(player: Player): number
	local existing = slots[player]
	if existing then
		return existing
	end
	local used: { [number]: boolean } = {}
	for _, slot in slots do
		used[slot] = true
	end
	local slot = 1
	while used[slot] do
		slot += 1
	end
	slots[player] = slot
	-- What the crew can call each other, and what EON signs its fakes with.
	player:SetAttribute("SuitName", SUIT_NAMES[(slot - 1) % #SUIT_NAMES + 1])
	return slot
end

-- Removes whatever the avatar brought with it.
local function strip(item: Instance)
	if
		item:IsA("Accessory")
		or item:IsA("Shirt")
		or item:IsA("Pants")
		or item:IsA("ShirtGraphic")
		or item:IsA("CharacterMesh")
		or item:IsA("BodyColors")
		or item:IsA("ForceField")
	then
		-- Destroying during ChildAdded is not allowed, so wait a moment.
		task.defer(item.Destroy, item)
	end
end

local function paint(character: Model)
	for _, child in character:GetChildren() do
		if not child:IsA("BasePart") or child.Name == "HumanoidRootPart" then
			continue
		end
		local name = child.Name
		if name == "Head" then
			child.Transparency = 1
			for _, decal in child:GetChildren() do
				if decal:IsA("Decal") then
					decal:Destroy()
				end
			end
		elseif string.find(name, "Hand") then
			child.Color = GLOVE
			child.Material = Enum.Material.SmoothPlastic
		elseif string.find(name, "Foot") then
			child.Color = BOOT
			child.Material = Enum.Material.SmoothPlastic
		else
			child.Color = SUIT
			child.Material = Enum.Material.SmoothPlastic
		end
	end
end

local function limb(character: Model, name: string, fallback: string?): BasePart?
	local found = character:FindFirstChild(name)
	if not found and fallback then
		found = character:FindFirstChild(fallback)
	end
	return if found and found:IsA("BasePart") then found else nil
end

local function piece(
	gear: Model,
	base: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Massless = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.CFrame = base.CFrame * offset
	local joint = Instance.new("Weld")
	joint.Part0 = base
	joint.Part1 = p
	joint.C0 = offset
	joint.Parent = p
	p.Parent = gear
	return p
end

local function rounded(p: Part)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
end

local function buildGear(character: Model, accent: Color3)
	local head = limb(character, "Head")
	local torso = limb(character, "UpperTorso", "Torso")
	if not head or not torso then
		return
	end
	local gear = Instance.new("Model")
	gear.Name = "CrewGear"
	local plastic = Enum.Material.SmoothPlastic
	local neon = Enum.Material.Neon

	local shell = piece(gear, head, "Helmet", Vector3.new(1.34, 1.32, 1.4), CFrame.new(0, 0.06, 0.02), PANEL, plastic)
	rounded(shell)
	local visor = piece(gear, head, "Visor", Vector3.new(1.1, 0.6, 0.9), CFrame.new(0, 0.08, -0.32), VISOR, neon)
	visor.Transparency = 0.25
	rounded(visor)
	local light = Instance.new("PointLight")
	light.Name = "CrewLight"
	light.Color = VISOR:Lerp(accent, 0.3)
	light.Range = 8
	light.Brightness = 0.6
	light.Shadows = false
	light.Parent = visor

	local size = torso.Size
	piece(gear, torso, "Collar", Vector3.new(1.15, 0.22, 1), CFrame.new(0, size.Y / 2 + 0.04, 0), GLOVE, plastic)
	for _, side in { -1, 1 } do
		local offset = CFrame.new(side * (size.X / 2 - 0.22), size.Y / 2 + 0.05, 0)
		piece(gear, torso, "ShoulderLight", Vector3.new(0.42, 0.14, 0.55), offset, accent, neon)
	end
	local front = -size.Z / 2 - 0.03
	piece(gear, torso, "ChestStripe", Vector3.new(0.7, 0.09, 0.07), CFrame.new(-0.3, 0.2, front), accent, neon)
	local back = CFrame.new(0, 0, size.Z / 2 + 0.16)
	piece(gear, torso, "Pack", Vector3.new(1.05, size.Y * 0.8, 0.34), back, PANEL, plastic)

	local hips = limb(character, "LowerTorso")
	if hips then
		local belt = Vector3.new(hips.Size.X + 0.08, 0.2, hips.Size.Z + 0.08)
		piece(gear, hips, "Belt", belt, CFrame.new(0, hips.Size.Y / 2 - 0.1, 0), BOOT, plastic)
	end
	for _, side in { "Left", "Right" } do
		local shin = limb(character, side .. "LowerLeg")
		if shin then
			local cuff = Vector3.new(shin.Size.X + 0.09, 0.42, shin.Size.Z + 0.09)
			piece(gear, shin, "BootCuff", cuff, CFrame.new(0, -shin.Size.Y / 2 + 0.21, 0), BOOT, plastic)
		end
		local forearm = limb(character, side .. "LowerArm")
		if forearm then
			local cuff = Vector3.new(forearm.Size.X + 0.07, 0.16, forearm.Size.Z + 0.07)
			local offset = CFrame.new(0, -forearm.Size.Y / 2 + 0.12, 0)
			piece(gear, forearm, "GloveCuff", cuff, offset, accent, plastic)
		end
	end
	gear.Parent = character
end

local function dress(player: Player, character: Model)
	character.ChildAdded:Connect(strip)
	for _, child in character:GetChildren() do
		strip(child)
	end

	local humanoid = character:WaitForChild("Humanoid", 10)
	local head = character:WaitForChild("Head", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or not head or not root then
		return
	end

	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	-- Set here, not on the client: the car and rocket save and restore these.
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = JUMP_HEIGHT
	humanoid.WalkSpeed = WALK_SPEED

	-- Let the character reach the world before welding.
	task.wait()
	if player.Character ~= character or character:FindFirstChild("CrewGear") then
		return
	end
	paint(character)
	buildGear(character, ACCENTS[(takeSlot(player) - 1) % #ACCENTS + 1])
end

local function welcome(player: Player)
	player.CanLoadCharacterAppearance = false
	player.DevEnableMouseLock = false
	player:SetAttribute("CrewColor", ACCENTS[(takeSlot(player) - 1) % #ACCENTS + 1])
	player.CharacterAdded:Connect(function(character)
		dress(player, character)
	end)
	local character = player.Character
	if character then
		task.spawn(dress, player, character)
	end
end

local started = false

function Crew.start()
	if started then
		return
	end
	started = true
	StarterPlayer.LoadCharacterAppearance = false
	Players.PlayerAdded:Connect(welcome)
	for _, player in Players:GetPlayers() do
		welcome(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		slots[player] = nil
	end)
end

return Crew
