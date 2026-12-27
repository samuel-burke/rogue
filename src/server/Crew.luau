--!strict
-- Dresses every character as one of the base's staff: jacket, cargo trousers,
-- boots and a headset, with their own face, hair and arm band. In the rocket's
-- seats they wear the space suit instead. No avatar accessories, clothing, name
-- tags or spawn bubble.
--
-- Call `Crew.start()` before any character loads. The extra parts live in a
-- Model called "CrewGear" inside the character. They are meshes, one set for
-- each body part, welded over the plain R15 parts, which are hidden.
--
-- Models/Staff (assets/boxy2) is eight whole people. Each mesh has an attribute
-- "Slot1" to "Slot8" for everyone who wears it, with its colour on them, and a
-- "Tone": "skin", "hair" or "own". Without Staff the older People set is worn,
-- which has three heads of hair, and its faces come from CrewFace.luau. The helmet light is
-- a PointLight called "CrewLight"; client/View.luau turns it off at a distance.

local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")

local CrewFace = require(script.Parent.CrewFace)
local Ranks = require(script.Parent.Ranks)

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

-- Everyone is somebody. Skin, hair and hair colour, by slot. For People only.
local FACES: { { skin: Color3, hair: string, tint: Color3 } } = {
	{ skin = Color3.fromRGB(198, 148, 118), hair = "HairShort", tint = Color3.fromRGB(52, 36, 27) },
	{ skin = Color3.fromRGB(122, 80, 56), hair = "HairCurly", tint = Color3.fromRGB(26, 21, 20) },
	{ skin = Color3.fromRGB(222, 176, 148), hair = "HairLong", tint = Color3.fromRGB(122, 70, 38) },
	{ skin = Color3.fromRGB(92, 60, 44), hair = "HairShort", tint = Color3.fromRGB(20, 18, 18) },
	{ skin = Color3.fromRGB(176, 126, 90), hair = "HairLong", tint = Color3.fromRGB(28, 22, 22) },
	{ skin = Color3.fromRGB(226, 184, 160), hair = "HairShort", tint = Color3.fromRGB(150, 118, 76) },
	{ skin = Color3.fromRGB(122, 80, 56), hair = "HairShort", tint = Color3.fromRGB(32, 26, 24) },
	{ skin = Color3.fromRGB(222, 176, 148), hair = "HairCurly", tint = Color3.fromRGB(150, 118, 76) },
}

-- What each of the eight has on, so that you know somebody from behind and from far off
-- (they all had the same green jacket and tan trousers until Dec 26). Worn work clothes:
-- nothing bright, the arm band has the bright colour.
type Clothes = { jacket: Color3, trousers: Color3, shirt: Color3 }
local CLOTHES: { Clothes } = {
	{ jacket = Color3.fromRGB(58, 64, 42), trousers = Color3.fromRGB(96, 86, 66), shirt = Color3.fromRGB(41, 41, 40) }, -- olive
	{ jacket = Color3.fromRGB(32, 44, 70), trousers = Color3.fromRGB(74, 77, 82), shirt = Color3.fromRGB(120, 118, 112) }, -- navy
	{ jacket = Color3.fromRGB(116, 62, 32), trousers = Color3.fromRGB(50, 54, 42), shirt = Color3.fromRGB(46, 42, 38) }, -- rust canvas
	{ jacket = Color3.fromRGB(142, 122, 88), trousers = Color3.fromRGB(58, 47, 38), shirt = Color3.fromRGB(34, 34, 36) }, -- sand
	{ jacket = Color3.fromRGB(92, 30, 34), trousers = Color3.fromRGB(44, 46, 52), shirt = Color3.fromRGB(110, 106, 100) }, -- dark red
	{ jacket = Color3.fromRGB(104, 111, 118), trousers = Color3.fromRGB(38, 46, 62), shirt = Color3.fromRGB(40, 42, 46) }, -- grey
	{ jacket = Color3.fromRGB(27, 28, 31), trousers = Color3.fromRGB(110, 100, 74), shirt = Color3.fromRGB(88, 40, 30) }, -- black
	{ jacket = Color3.fromRGB(30, 78, 78), trousers = Color3.fromRGB(118, 104, 80), shirt = Color3.fromRGB(36, 38, 40) }, -- teal
	-- For whoever has the face of somebody who was here first: a crew of up to twelve.
	{ jacket = Color3.fromRGB(70, 48, 84), trousers = Color3.fromRGB(62, 60, 58), shirt = Color3.fromRGB(116, 112, 104) }, -- plum
	{ jacket = Color3.fromRGB(148, 104, 34), trousers = Color3.fromRGB(48, 50, 56), shirt = Color3.fromRGB(38, 38, 40) }, -- mustard
	{ jacket = Color3.fromRGB(44, 66, 40), trousers = Color3.fromRGB(38, 38, 42), shirt = Color3.fromRGB(130, 122, 104) }, -- forest
	{ jacket = Color3.fromRGB(70, 82, 100), trousers = Color3.fromRGB(92, 72, 50), shirt = Color3.fromRGB(96, 40, 34) }, -- slate
}
local PIECES: { [string]: string } = {
	Jacket = "jacket", JacketLong = "jacket", Collar = "jacket", CollarHigh = "jacket",
	Trousers = "trousers", PatrolCap = "trousers", Shirt = "shirt",
}

local SUIT_NAMES =
	{ "CYAN", "AMBER", "GREEN", "VIOLET", "RED", "WHITE", "BLUE", "PINK", "YELLOW", "BROWN", "MAROON", "GREY" }

-- The hall's lamps wash out pale colours.
local function shade(color: Color3): Color3
	return color:Lerp(Color3.new(), 0.3)
end

-- What throws a shadow. The small things do not need one.
local SHADOWS = { Suit = true, Jacket = true, JacketLong = true, Trousers = true }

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

-- The space suit has narrower shoulders and hips than a block figure. The base
-- clothes are cut for the block figure, so its own joints go back for those.
local function fitJoints(character: Model, isSuit: boolean)
	for joint, places in JOINTS do
		for side, sign in { Left = -1, Right = 1 } do
			for name, place in places do
				local isLimb = place.X == 0
				local part = character:FindFirstChild(if isLimb then side .. name else name)
				local spot = part and part:FindFirstChild(`{side}{joint}RigAttachment`)
				if spot and spot:IsA("Attachment") then
					local own = spot:GetAttribute("Own")
					if typeof(own) ~= "Vector3" then
						own = spot.Position
						spot:SetAttribute("Own", own)
					end
					spot.Position = if isSuit then Vector3.new(place.X * sign, place.Y, place.Z) else own :: Vector3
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

-- `slot` is their colour, `look` who they are (chosen on the menu).
-- What somebody with this face has on: its own clothes, or others if it is here already.
local function clothesFor(slot: number, look: number): number
	for player, other in slots do
		if other < slot and (player:GetAttribute("Look") or other) == look then
			return #FACES + (slot - 1) % (#CLOTHES - #FACES) + 1
		end
	end
	return (look - 1) % #FACES + 1
end

local function buildGear(character: Model, slot: number, look: number, isSuit: boolean, isShown: boolean?)
	local clothes = if isShown then (look - 1) % #FACES + 1 else clothesFor(slot, look)
	local accent = ACCENTS[(slot - 1) % #ACCENTS + 1]
	local face = FACES[(look - 1) % #FACES + 1]
	local worn = character:FindFirstChild("CrewGear")
	if worn then
		worn:Destroy()
	end
	local gear = Instance.new("Model")
	gear.Name = "CrewGear"
	-- A mesh called "LowerLeg_Plate" goes on both lower legs.
	-- `own` is this person's colour for it, if the set has one.
	local function wear(source: MeshPart, base: Instance?, own: Color3?)
		if not base or not base:IsA("BasePart") then
			return
		end
		local mesh = source:Clone()
		mesh.Massless = true
		mesh.CFrame = base.CFrame * source.CFrame
		local layer = string.split(mesh.Name, "_")[2]
		mesh.CastShadow = SHADOWS[layer] == true
			or mesh.Name == "Head_Plate"
			or string.find(mesh.Name, "^Head_Skin") ~= nil
		if layer == "Trim" then
			mesh.Color = shade(accent)
		elseif own then
			mesh.Color = if source:GetAttribute("Tone") == "skin" then shade(own) else own
		elseif layer == "Skin" then
			mesh.Color = shade(face.skin)
		elseif layer == "Brow" or string.find(layer, "Hair") then
			mesh.Color = face.tint
		end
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
		-- Everyone else's colours are no use to the clients.
		for name in mesh:GetAttributes() do
			mesh:SetAttribute(name, nil)
		end
		local joint = Instance.new("Weld")
		joint.Part0 = base
		joint.Part1 = mesh
		joint.C0 = source.CFrame
		joint.Parent = mesh
		mesh.Parent = gear
	end
	local models = script.Parent.Models
	local staff = models:FindFirstChild("Staff")
	local people = staff or models:FindFirstChild("People")
	-- Without the clothes, the suit has to do.
	isSuit = isSuit or people == nil
	local set = if isSuit then models.Crew else people
	local count = staff and staff:GetAttribute("Slots")
	local who = if set == staff and type(count) == "number" then `Slot{(look - 1) % count + 1}` else nil
	for _, source in set:GetChildren() do
		local name, layer = table.unpack(string.split(source.Name, "_"))
		local own: Color3? = nil
		if who then
			own = source:GetAttribute(who) :: Color3?
			if not own then
				continue -- somebody else's
			end
			local piece = PIECES[layer]
			if piece then
				own = (CLOTHES[clothes] :: any)[piece]
			end
		elseif set == people and (CrewFace.REPLACES[layer] or string.find(layer, "Hair") and layer ~= face.hair) then
			continue
		end
		local base = character:FindFirstChild(name)
		if base then
			wear(source :: MeshPart, base, own)
		else
			wear(source :: MeshPart, character:FindFirstChild("Left" .. name), own)
			wear(source :: MeshPart, character:FindFirstChild("Right" .. name), own)
		end
	end
	local head = character:FindFirstChild("Head")
	if set == people and not who and head and head:IsA("BasePart") then
		for _, piece in CrewFace.pieces(slot) do
			local p = Instance.new("Part")
			p.Name = "Head_" .. piece.name
			p.Size = piece.size
			p.CFrame = head.CFrame * piece.at
			p.Color = CrewFace.color(piece.tone, slot, shade(face.skin), face.tint)
			p.Material = Enum.Material.SmoothPlastic
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.CastShadow = false
			p.Massless = true
			local joint = Instance.new("Weld")
			joint.Part0 = head
			joint.Part1 = p
			joint.C0 = piece.at
			joint.Parent = p
			p.Parent = gear
		end
	end
	fitJoints(character, isSuit)
	Ranks.dress(character, gear, isSuit)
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
	local slot = takeSlot(player)
	local function look(): number
		return (player:GetAttribute("Look") or slot) :: number
	end
	buildGear(character, slot, look(), false)
	-- Suited for the rocket only.
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		local seat = humanoid.SeatPart
		local isSuit = seat ~= nil and seat.Name == "CrewSeat"
		if isSuit ~= (character:GetAttribute("Suited") == true) then
			character:SetAttribute("Suited", isSuit)
			buildGear(character, slot, look(), isSuit)
		end
	end)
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

-- One of each of the eight, for the main menu to show (client/Menu.luau).
function Crew.buildLooks(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Looks"
	folder.Parent = parent
	task.spawn(function()
		for look = 1, 8 do
			local ok, body = pcall(function()
				return Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
			end)
			if not ok then
				warn("Looks:", body)
				return
			end
			body.Name = tostring(look)
			for _, item in body:GetChildren() do
				strip(item)
			end
			hide(body)
			local human = body:FindFirstChildOfClass("Humanoid")
			if human then
				human.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				human.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			end
			buildGear(body, look, look, false, true)
			local root = body:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				root.Anchored = true
			end
			body.Parent = folder
			task.wait()
		end
	end)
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
