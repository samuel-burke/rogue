--!strict
-- Gives every character the same crew suit and helmet. No avatar accessories,
-- clothing, name tags or spawn bubble. Each player gets their own accent colour.
--
-- Call `Crew.start()` before any character loads. The extra parts live in a
-- Model called "CrewGear" inside the character. They are meshes, one set for
-- each body part, welded over the plain R15 parts, which are hidden. The helmet light is
-- a PointLight called "CrewLight"; client/View.luau turns it off at a distance.

local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")

local WALK_SPEED = 13
local JUMP_HEIGHT = 3

local VISOR_LIGHT = Color3.fromRGB(70, 145, 165)

-- Where the suit bends, from each part's own centre. The right side; the left
-- is the same with x the other way.
local JOINTS: { [string]: { [string]: Vector3 } } = {
	Shoulder = { UpperTorso = Vector3.new(0.78, 0.53, 0), UpperArm = Vector3.new(0, 0.2345, 0) },
	Hip = { LowerTorso = Vector3.new(0.3, -0.2, 0), UpperLeg = Vector3.new(0, 0.6085, 0) },
}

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

-- The plain body is only for moving and bumping into things.
local function hide(character: Model)
	for _, child in character:GetChildren() do
		if not child:IsA("BasePart") then
			continue
		end
		child.Transparency = 1
		child.CastShadow = false
		for _, decal in child:GetChildren() do
			if decal:IsA("Decal") then
				decal:Destroy()
			end
		end
	end
end

-- Narrower shoulders and hips than a block figure has.
local function fitJoints(character: Model)
	for joint, places in JOINTS do
		for side, sign in { Left = -1, Right = 1 } do
			for name, place in places do
				local isLimb = place.X == 0
				local part = character:FindFirstChild(if isLimb then side .. name else name)
				local spot = part and part:FindFirstChild(`{side}{joint}RigAttachment`)
				if spot and spot:IsA("Attachment") then
					spot.Position = Vector3.new(place.X * sign, place.Y, place.Z)
				end
			end
		end
	end
	-- Older rigs keep the same places in their motors.
	for _, motor in character:GetDescendants() do
		if motor:IsA("Motor6D") and motor.Part0 and motor.Part1 then
			local a = motor.Part0:FindFirstChild(motor.Name .. "RigAttachment")
			local b = motor.Part1:FindFirstChild(motor.Name .. "RigAttachment")
			if a and b and a:IsA("Attachment") and b:IsA("Attachment") then
				motor.C0, motor.C1 = a.CFrame, b.CFrame
			end
		end
	end
end

local function buildGear(character: Model, accent: Color3)
	local gear = Instance.new("Model")
	gear.Name = "CrewGear"
	-- A mesh called "LowerLeg_Plate" goes on both lower legs.
	local function wear(source: MeshPart, base: Instance?)
		if not base or not base:IsA("BasePart") then
			return
		end
		local mesh = source:Clone()
		mesh.Massless = true
		mesh.CFrame = base.CFrame * source.CFrame
		mesh.CastShadow = string.find(mesh.Name, "Suit") ~= nil or mesh.Name == "Head_Plate"
		if string.find(mesh.Name, "Glow") then
			mesh.Color = accent
		end
		if mesh.Name == "Head_Visor" then
			local light = Instance.new("PointLight")
			light.Name = "CrewLight"
			light.Color = VISOR_LIGHT:Lerp(accent, 0.3)
			light.Range = 8
			light.Brightness = 0.6
			light.Shadows = false
			light.Parent = mesh
		end
		local joint = Instance.new("Weld")
		joint.Part0 = base
		joint.Part1 = mesh
		joint.C0 = source.CFrame
		joint.Parent = mesh
		mesh.Parent = gear
	end
	for _, source in script.Parent.Models.Crew:GetChildren() do
		local name = string.split(source.Name, "_")[1]
		local base = character:FindFirstChild(name)
		if base then
			wear(source :: MeshPart, base)
		else
			wear(source :: MeshPart, character:FindFirstChild("Left" .. name))
			wear(source :: MeshPart, character:FindFirstChild("Right" .. name))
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
	hide(character)
	fitJoints(character)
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
