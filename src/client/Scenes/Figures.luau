--!strict
-- Who is in the pictures: the crew, and EON's machines. A figure is only what
-- can be seen of somebody: anchored parts with no joints, no Humanoid and no
-- scripts, put in place by hand. So eight of them cost about as much as one
-- real character, and nobody's own body has to be moved for a film.
--
--   local crew = Figures.crew(stage)      one for each of us, in our own clothes.
--                                         The real ones are out of sight until
--                                         the stage ends
--   local machine = Figures.machine(stage)
--   Figures.put(crew[1], floorPoint, Figures.stand(0.2))
--   Figures.park(crew[1])                 out of the picture
--
-- `floorPoint` is where the feet are. The figure looks along its -Z. The lowest
-- foot always stands on it, so a walk or a seat needs no heights.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Types = require(script.Parent.Types)

local MOST = 8
local AWAY = CFrame.new(0, -90, 0) -- under the ground
local NONE = CFrame.new()

export type Pose = { joints: { [string]: CFrame }, lift: number }
type Bone = { name: string, parent: number, c0: CFrame, c1: CFrame }
type Bit = { part: BasePart, bone: number, at: CFrame }
export type Figure = {
	player: Player?,
	bones: { Bone },
	bits: { Bit },
	parts: { BasePart },
	places: { CFrame },
	frames: { CFrame },
	base: CFrame,
	feet: { number },
	sole: number, -- from the middle of a foot down to the floor
	leg: number, -- from the hip to the floor
}

local Figures = {}

-- PUTTING THEM IN PLACE --------------------------------------------------------------

local function chain(figure: Figure, joints: { [string]: CFrame })
	local frames = figure.frames
	for index, bone in figure.bones do
		local turn = joints[bone.name] or NONE
		frames[index] = if index == 1 then turn else frames[bone.parent] * bone.c0 * turn * bone.c1
	end
end

function Figures.put(figure: Figure, floor: CFrame, pose: Pose)
	chain(figure, pose.joints)
	local low = math.huge
	for _, foot in figure.feet do
		low = math.min(low, figure.frames[foot].Position.Y - figure.sole)
	end
	figure.base = floor * CFrame.new(0, pose.lift - low, 0)
	for index, bit in figure.bits do
		figure.places[index] = figure.base * figure.frames[bit.bone] * bit.at
	end
	Workspace:BulkMoveTo(figure.parts, figure.places, Enum.BulkMoveMode.FireCFrameChanged)
end

function Figures.park(figure: Figure)
	Figures.put(figure, AWAY, { joints = {}, lift = 0 })
end

-- Where a part of the body is now, as it was last put.
function Figures.spot(figure: Figure, name: string): CFrame
	for index, bone in figure.bones do
		if bone.name == name then
			return figure.base * figure.frames[index]
		end
	end
	return figure.base
end

local function measure(figure: Figure)
	chain(figure, {})
	local foot = figure.feet[1]
	local low = math.huge
	for _, bit in figure.bits do
		if bit.bone == foot then
			low = math.min(low, (figure.frames[foot] * bit.at).Position.Y - bit.part.Size.Y / 2)
		end
	end
	if low == math.huge then
		low = figure.frames[foot].Position.Y
	end
	figure.sole = figure.frames[foot].Position.Y - low
	for index, bone in figure.bones do
		if bone.name == "LeftUpperLeg" then
			figure.leg = (figure.frames[bone.parent] * bone.c0).Position.Y - low
			break
		end
		figure.leg = index
	end
end

-- THE CREW ---------------------------------------------------------------------------

-- What hangs on what, by the attachments every one of these bodies has.
local BODY: { { string } } = {
	{ "LowerTorso", "", "" },
	{ "UpperTorso", "LowerTorso", "Waist" },
	{ "Head", "UpperTorso", "Neck" },
	{ "LeftUpperArm", "UpperTorso", "LeftShoulder" },
	{ "LeftLowerArm", "LeftUpperArm", "LeftElbow" },
	{ "LeftHand", "LeftLowerArm", "LeftWrist" },
	{ "RightUpperArm", "UpperTorso", "RightShoulder" },
	{ "RightLowerArm", "RightUpperArm", "RightElbow" },
	{ "RightHand", "RightLowerArm", "RightWrist" },
	{ "LeftUpperLeg", "LowerTorso", "LeftHip" },
	{ "LeftLowerLeg", "LeftUpperLeg", "LeftKnee" },
	{ "LeftFoot", "LeftLowerLeg", "LeftAnkle" },
	{ "RightUpperLeg", "LowerTorso", "RightHip" },
	{ "RightLowerLeg", "RightUpperLeg", "RightKnee" },
	{ "RightFoot", "RightLowerLeg", "RightAnkle" },
}
-- Of what is worn, only how it looks is wanted.
local LOOKS = { SurfaceAppearance = true, Decal = true, Texture = true, SpecialMesh = true, SurfaceGui = true }

local function place(part: Instance?, name: string): CFrame?
	local spot = part and part:FindFirstChild(name .. "RigAttachment")
	return if spot and spot:IsA("Attachment") then spot.CFrame else nil
end

-- One of a player, or nil while that player has no clothes on yet.
function Figures.of(stage: Types.Stage, player: Player): Figure?
	local character = player.Character
	local gear = character and character:FindFirstChild("CrewGear")
	if not character or not gear then
		return nil
	end
	local bones: { Bone } = {}
	local index: { [string]: number } = {}
	local bodies: { [Instance]: number } = {}
	for number, info in BODY do
		local part = character:FindFirstChild(info[1])
		if not part then
			return nil
		end
		local c0, c1: CFrame = NONE, NONE
		if number > 1 then
			local a, b = place(character:FindFirstChild(info[2]), info[3]), place(part, info[3])
			if not a or not b then
				return nil
			end
			c0, c1 = a, b:Inverse()
		end
		bones[number] = { name = info[1], parent = index[info[2]] or 0, c0 = c0, c1 = c1 }
		index[info[1]] = number
		bodies[part] = number
	end

	local model = Instance.new("Model")
	model.Name = "SceneCrew"
	local bits: { Bit } = {}
	for _, item in gear:GetDescendants() do
		if not item:IsA("BasePart") then
			continue
		end
		-- Down the welds to the part of the body it is worn on.
		local at, on = NONE, item :: BasePart
		for _ = 1, 4 do
			local weld = on:FindFirstChildOfClass("Weld")
			if bodies[on] or not weld or not weld.Part0 then
				break
			end
			at = weld.C0 * weld.C1:Inverse() * at
			on = weld.Part0
		end
		local bone = bodies[on]
		local copy = if bone then item:Clone() else nil
		if not bone or not copy then
			continue
		end
		for _, child in copy:GetChildren() do
			if not LOOKS[child.ClassName] then
				child:Destroy()
			end
		end
		for _, tag in copy:GetTags() do
			copy:RemoveTag(tag)
		end
		copy.Anchored = true
		copy.CanCollide, copy.CanQuery, copy.CanTouch = false, false, false
		copy.LocalTransparencyModifier = 0
		copy.Parent = model
		table.insert(bits, { part = copy, bone = bone, at = at })
	end
	if #bits == 0 then
		model:Destroy()
		return nil
	end
	local parts = {}
	for number, bit in bits do
		parts[number] = bit.part
	end
	local figure: Figure = {
		player = player,
		bones = bones,
		bits = bits,
		parts = parts,
		places = table.create(#parts, NONE),
		frames = table.create(#bones, NONE),
		base = NONE,
		feet = { index.LeftFoot, index.RightFoot },
		sole = 0,
		leg = 2,
	}
	measure(figure)
	Figures.park(figure)
	model.Parent = stage.folder
	return figure
end

-- The real bodies are wherever the game left them, so nobody sees those.
local function hideReal(stage: Types.Stage, character: Instance)
	for _, item in character:GetDescendants() do
		if item:IsA("BasePart") then
			if item.Transparency < 1 then
				stage.force(item, "LocalTransparencyModifier", 1)
			end
		elseif item:IsA("Light") or item:IsA("BillboardGui") or item:IsA("SurfaceGui") then
			stage.force(item, "Enabled", false)
		end
	end
end

-- Everybody who is here, in an order all of us agree on.
function Figures.crew(stage: Types.Stage): { Figure }
	local list = Players:GetPlayers()
	table.sort(list, function(a, b)
		return a.UserId < b.UserId
	end)
	local crew: { Figure } = {}
	for _, player in list do
		local figure = if #crew < MOST then Figures.of(stage, player) else nil
		if figure then
			table.insert(crew, figure)
		end
	end
	for _, player in list do
		if player.Character then
			hideReal(stage, player.Character)
		end
	end
	return crew
end

-- EON'S MACHINES ---------------------------------------------------------------------

-- Built for carrying and for doors: a hull with no face, set forward, and one
-- slit of light in it. About eight and a half studs tall, some 60 parts.
local HULL = Color3.fromRGB(62, 67, 70)
local LIMB = Color3.fromRGB(44, 47, 50)
local JOINT = Color3.fromRGB(30, 32, 34)
Figures.SLIT = Color3.fromRGB(255, 40, 26)
-- The ones on our side: the same machine in white, and a blue eye.
Figures.OUR_SLIT = Color3.fromRGB(96, 178, 255)
local OURS: { [Color3]: Color3 } = {
	[HULL] = Color3.fromRGB(222, 226, 226),
	[LIMB] = Color3.fromRGB(158, 164, 168),
	[JOINT] = Color3.fromRGB(74, 80, 86),
}

type Block = { bone: string, size: Vector3, at: CFrame, color: Color3 }
local FRAME: { { any } } = {
	{ "LowerTorso", "", NONE },
	{ "UpperTorso", "LowerTorso", CFrame.new(0, 0.4, 0) },
	{ "Head", "UpperTorso", CFrame.new(0, 2.5, -0.9) },
	{ "Turret", "UpperTorso", CFrame.new(1.9, 3.3, -0.35) }, -- as RaidRules.TURRET has it
	{ "LeftUpperArm", "UpperTorso", CFrame.new(-1.95, 2.2, 0) },
	{ "LeftLowerArm", "LeftUpperArm", CFrame.new(0, -2, 0) },
	{ "RightUpperArm", "UpperTorso", CFrame.new(1.95, 2.2, 0) },
	{ "RightLowerArm", "RightUpperArm", CFrame.new(0, -2, 0) },
	{ "LeftUpperLeg", "LowerTorso", CFrame.new(-0.75, -0.2, 0) },
	{ "LeftLowerLeg", "LeftUpperLeg", CFrame.new(0, -2.2, 0) },
	{ "LeftFoot", "LeftLowerLeg", CFrame.new(0, -2.2, 0) },
	{ "RightUpperLeg", "LowerTorso", CFrame.new(0.75, -0.2, 0) },
	{ "RightLowerLeg", "RightUpperLeg", CFrame.new(0, -2.2, 0) },
	{ "RightFoot", "RightLowerLeg", CFrame.new(0, -2.2, 0) },
}
local BLOCKS: { Block } = {
	{ bone = "LowerTorso", size = Vector3.new(1.9, 0.8, 1.3), at = NONE, color = JOINT },
	{ bone = "UpperTorso", size = Vector3.new(3, 2.3, 2), at = CFrame.new(0, 1.35, 0), color = LIMB },
	{ bone = "UpperTorso", size = Vector3.new(3.3, 1, 2.3), at = CFrame.new(0, 2.5, -0.05) * CFrame.Angles(-0.12, 0, 0), color = HULL },
	{ bone = "UpperTorso", size = Vector3.new(2.2, 2, 0.8), at = CFrame.new(0, 1.6, 1.3), color = JOINT },
	{ bone = "UpperTorso", size = Vector3.new(0.12, 1.2, 0.12), at = CFrame.new(0.9, 3.2, 1.3), color = JOINT },
	{ bone = "Head", size = Vector3.new(1.5, 0.6, 1), at = CFrame.new(0, 0.1, -0.35), color = HULL },
	-- What makes it a machine that was built and not a block: seams, vents, a brow, cables.
	{ bone = "Head", size = Vector3.new(1.66, 0.16, 1.1), at = CFrame.new(0, 0.42, -0.38) * CFrame.Angles(-0.1, 0, 0), color = LIMB },
	{ bone = "Head", size = Vector3.new(1.1, 0.24, 0.7), at = CFrame.new(0, -0.3, -0.3), color = JOINT },
	{ bone = "Head", size = Vector3.new(0.12, 0.4, 0.8), at = CFrame.new(-0.8, 0.1, -0.3), color = JOINT },
	{ bone = "Head", size = Vector3.new(0.12, 0.4, 0.8), at = CFrame.new(0.8, 0.1, -0.3), color = JOINT },
	{ bone = "UpperTorso", size = Vector3.new(1.5, 0.5, 1.2), at = CFrame.new(0, 3, -0.3), color = JOINT }, -- collar
	{ bone = "UpperTorso", size = Vector3.new(1.3, 1.1, 0.16), at = CFrame.new(0, 1.35, -1.06), color = HULL },
	{ bone = "UpperTorso", size = Vector3.new(0.9, 0.08, 0.06), at = CFrame.new(0, 1.6, -1.16), color = JOINT },
	{ bone = "UpperTorso", size = Vector3.new(0.9, 0.08, 0.06), at = CFrame.new(0, 1.35, -1.16), color = JOINT },
	{ bone = "UpperTorso", size = Vector3.new(0.9, 0.08, 0.06), at = CFrame.new(0, 1.1, -1.16), color = JOINT },
	{ bone = "UpperTorso", size = Vector3.new(3.36, 0.1, 2.34), at = CFrame.new(0, 2.02, -0.02) * CFrame.Angles(-0.12, 0, 0), color = JOINT },
	{ bone = "UpperTorso", size = Vector3.new(0.7, 1.5, 0.3), at = CFrame.new(-0.55, 1.6, 1.75), color = LIMB },
	{ bone = "UpperTorso", size = Vector3.new(0.7, 1.5, 0.3), at = CFrame.new(0.55, 1.6, 1.75), color = LIMB },
	{ bone = "LowerTorso", size = Vector3.new(0.9, 0.7, 0.2), at = CFrame.new(0, -0.1, -0.7), color = HULL },
	{ bone = "LowerTorso", size = Vector3.new(1.3, 0.7, 0.9), at = CFrame.new(0, 0.55, 0), color = JOINT },
}
-- Only on those that carry one.
local GUN: { Block } = {
	{ bone = "Turret", size = Vector3.new(0.5, 0.7, 0.5), at = CFrame.new(0, -0.45, 0), color = JOINT },
	{ bone = "Turret", size = Vector3.new(0.8, 0.62, 1), at = NONE, color = HULL },
	{ bone = "Turret", size = Vector3.new(0.94, 0.3, 0.6), at = CFrame.new(0, 0, 0.1), color = LIMB },
	{ bone = "Turret", size = Vector3.new(0.2, 0.2, 0.9), at = CFrame.new(-0.2, 0.05, -0.85), color = JOINT },
	{ bone = "Turret", size = Vector3.new(0.2, 0.2, 0.9), at = CFrame.new(0.2, 0.05, -0.85), color = JOINT },
	{ bone = "Turret", size = Vector3.new(0.5, 0.3, 0.4), at = CFrame.new(0, 0.42, 0.15), color = JOINT },
}
for side = -1, 1, 2 do
	local name = if side < 0 then "Left" else "Right"
	for _, block in
		{
			{ bone = "UpperTorso", size = Vector3.new(1, 1.2, 1.6), at = CFrame.new(side * 1.95, 2.45, 0), color = HULL },
			{ bone = name .. "UpperArm", size = Vector3.new(0.7, 2.1, 0.8), at = CFrame.new(0, -1, 0), color = LIMB },
			{ bone = name .. "LowerArm", size = Vector3.new(0.85, 2.2, 0.95), at = CFrame.new(0, -1.1, 0), color = HULL },
			{ bone = name .. "LowerArm", size = Vector3.new(0.18, 0.7, 0.24), at = CFrame.new(-0.24, -2.5, 0), color = JOINT },
			{ bone = name .. "LowerArm", size = Vector3.new(0.18, 0.7, 0.24), at = CFrame.new(0.24, -2.5, 0), color = JOINT },
			{ bone = name .. "UpperLeg", size = Vector3.new(0.9, 2.3, 1.1), at = CFrame.new(0, -1.1, 0), color = HULL },
			{ bone = name .. "LowerLeg", size = Vector3.new(0.75, 2.3, 0.9), at = CFrame.new(0, -1.1, 0.05), color = LIMB },
			{ bone = name .. "Foot", size = Vector3.new(1.1, 0.45, 2), at = CFrame.new(0, -0.2, -0.3), color = JOINT },
			-- An edge to the shoulder, elbows and knees that are joints, a piston down the shin.
			{ bone = "UpperTorso", size = Vector3.new(1.08, 0.14, 1.7), at = CFrame.new(side * 1.98, 3, 0), color = LIMB },
			{ bone = "UpperTorso", size = Vector3.new(0.08, 0.5, 1), at = CFrame.new(side * 2.48, 2.4, 0), color = JOINT },
			{ bone = name .. "LowerArm", size = Vector3.new(0.95, 0.5, 0.6), at = CFrame.new(0, 0, 0), color = JOINT },
			{ bone = name .. "LowerArm", size = Vector3.new(0.1, 1.5, 0.6), at = CFrame.new(side * 0.46, -1.15, 0), color = LIMB },
			{ bone = name .. "LowerArm", size = Vector3.new(0.9, 0.14, 1), at = CFrame.new(0, -1.95, 0), color = JOINT },
			{ bone = name .. "UpperLeg", size = Vector3.new(0.6, 1.2, 0.14), at = CFrame.new(0, -1, -0.6), color = LIMB },
			{ bone = name .. "LowerLeg", size = Vector3.new(0.85, 0.7, 0.4), at = CFrame.new(0, 0, -0.42), color = HULL },
			{ bone = name .. "LowerLeg", size = Vector3.new(0.55, 1.4, 0.14), at = CFrame.new(0, -1.2, -0.46), color = HULL },
			{ bone = name .. "LowerLeg", size = Vector3.new(0.16, 1.6, 0.16), at = CFrame.new(side * 0.42, -1.1, 0.35), color = JOINT },
			{ bone = name .. "Foot", size = Vector3.new(0.9, 0.3, 0.7), at = CFrame.new(0, 0.05, -0.85), color = LIMB },
		} :: { Block }
	do
		table.insert(BLOCKS, block)
	end
end

export type Look = { isOurs: boolean?, isArmed: boolean? }
function Figures.machine(stage: { folder: Instance }, look: Look?): Figure
	local isOurs = look ~= nil and look.isOurs == true
	local model = Instance.new("Model")
	model.Name = "SceneMachine"
	local bones: { Bone } = {}
	local index: { [string]: number } = {}
	for number, info in FRAME do
		bones[number] = { name = info[1], parent = index[info[2]] or 0, c0 = info[3], c1 = NONE }
		index[info[1]] = number
	end
	local bits: { Bit } = {}
	local parts: { BasePart } = {}
	local function add(bone: string, size: Vector3, at: CFrame, color: Color3): Part
		local p = Instance.new("Part")
		p.Name = bone
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Reflectance = 0.04
		p.Parent = model
		table.insert(bits, { part = p, bone = index[bone], at = at })
		table.insert(parts, p)
		return p
	end
	for _, list in if look and look.isArmed then { BLOCKS, GUN } else { BLOCKS } do
		for _, block in list do
			local p = add(block.bone, block.size, block.at, if isOurs then OURS[block.color] else block.color)
			-- The small ones throw no shadow of their own.
			p.CastShadow = block.size.X * block.size.Y * block.size.Z > 0.5
		end
	end
	local slit = add("Head", Vector3.new(1.1, 0.12, 0.06), CFrame.new(0, 0.1, -0.86), if isOurs then Figures.OUR_SLIT else Figures.SLIT)
	slit.Name = "Slit"
	slit.Material = Enum.Material.Neon
	slit.CastShadow = false
	local figure: Figure = {
		bones = bones,
		bits = bits,
		parts = parts,
		places = table.create(#parts, NONE),
		frames = table.create(#bones, NONE),
		base = NONE,
		feet = { index.LeftFoot, index.RightFoot },
		sole = 0,
		leg = 4,
	}
	measure(figure)
	Figures.park(figure)
	model.Parent = stage.folder
	return figure
end

-- POSES ------------------------------------------------------------------------------
-- A positive turn lifts what hangs forward, and lifts the eyes.

local function lean(x: number): CFrame
	return CFrame.Angles(x, 0, 0)
end

-- The foot stays flat whatever the leg does.
local function leg(joints: { [string]: CFrame }, side: string, thigh: number, knee: number)
	joints[side .. "UpperLeg"] = lean(thigh)
	joints[side .. "LowerLeg"] = lean(-knee)
	joints[side .. "Foot"] = lean(knee - thigh)
end

-- `up` is where they look: 0 ahead, 0.5 at the sky.
function Figures.stand(up: number): Pose
	return {
		joints = {
			Head = lean(up),
			UpperTorso = lean(up * 0.12),
			LeftUpperArm = CFrame.Angles(0.04, 0, -0.07),
			RightUpperArm = CFrame.Angles(0.04, 0, 0.07),
			LeftLowerArm = lean(0.12),
			RightLowerArm = lean(0.12),
		},
		lift = 0,
	}
end

-- A foot comes down every `beat` seconds, from t 0 on.
local STRIDE = 0.36
function Figures.walk(t: number, beat: number, arms: number): Pose
	local turn = t / beat * math.pi
	local swing, rise = math.cos(turn), math.sin(turn)
	local joints: { [string]: CFrame } = {
		UpperTorso = CFrame.Angles(-0.07, swing * 0.05, 0),
		LeftUpperArm = CFrame.Angles(swing * arms, 0, -0.06),
		RightUpperArm = CFrame.Angles(-swing * arms, 0, 0.06),
		LeftLowerArm = lean(0.3),
		RightLowerArm = lean(0.3),
	}
	leg(joints, "Right", STRIDE * swing + 0.35 * math.max(0, -rise), 0.75 * math.max(0, -rise))
	leg(joints, "Left", -STRIDE * swing + 0.35 * math.max(0, rise), 0.75 * math.max(0, rise))
	return { joints = joints, lift = 0 }
end

-- Studs a second that go with that walk, so no foot slides far.
function Figures.pace(figure: Figure, beat: number): number
	return 2 * figure.leg * math.sin(STRIDE) / beat
end

-- `share` 0 is standing still. `seed` keeps two of them from being in step.
function Figures.cheer(t: number, seed: number, share: number): Pose
	local bounce = math.abs(math.sin(t * 4.6 + seed * 1.7))
	local up = 2.65 * share
	local wave = math.sin(t * 7 + seed * 2.1) * 0.22 * share
	-- Some have both arms up, some one.
	local other = if seed % 3 == 0 then up * 0.3 else up
	return {
		joints = {
			Head = lean(0.18 * share),
			LeftUpperArm = CFrame.Angles(other + wave, 0, -0.16),
			RightUpperArm = CFrame.Angles(up - wave, 0, 0.16),
			LeftLowerArm = lean(0.3 + wave),
			RightLowerArm = lean(0.3 - wave),
		},
		lift = bounce * 0.55 * share,
	}
end

-- WHAT THE WALKERS DO (client/Walkers.luau) --------------------------------------------

-- At a box on the wall, both hands in it. `t` in seconds.
function Figures.pry(t: number): Pose
	-- A long pull, and then it lets go for a moment.
	local turn = t % 1.7 / 1.7
	local pull = if turn < 0.75 then math.sin(turn / 0.75 * math.pi / 2) else (1 - turn) / 0.25
	local shake = if turn > 0.35 and turn < 0.75 then math.sin(t * 46) * 0.025 else 0
	local pose = Figures.stand(-0.15)
	pose.joints.UpperTorso = CFrame.Angles(-0.32 + 0.4 * pull, shake, 0)
	pose.joints.LeftUpperArm = CFrame.Angles(1.15 - 0.25 * pull + shake, 0, 0.12)
	pose.joints.RightUpperArm = CFrame.Angles(1.15 - 0.25 * pull - shake, 0, -0.12)
	pose.joints.LeftLowerArm = lean(0.35 + 0.75 * pull)
	pose.joints.RightLowerArm = lean(0.35 + 0.75 * pull)
	leg(pose.joints, "Left", 0.42, 0.5)
	leg(pose.joints, "Right", -0.3, 0.2)
	return pose
end

-- Both arms up, `share` 0 to 1, and then down on somebody: `down` 0 to 1.
function Figures.blow(share: number, down: number): Pose
	local pose = Figures.stand(0.1 * share - 0.25 * down)
	local up = 2.9 * share * (1 - down) + 0.75 * down
	pose.joints.UpperTorso = lean(0.3 * share * (1 - down) - 0.55 * down)
	pose.joints.LeftUpperArm = CFrame.Angles(up, 0, 0.08)
	pose.joints.RightUpperArm = CFrame.Angles(up, 0, -0.08)
	pose.joints.LeftLowerArm = lean(0.25)
	pose.joints.RightLowerArm = lean(0.25)
	leg(pose.joints, "Left", 0.45 * math.max(share * 0.5, down), 0.5 * down)
	leg(pose.joints, "Right", -0.35 * down, 0.15 * down)
	return pose
end

-- Nobody steers it: it hangs in its own joints.
function Figures.hang(t: number, seed: number): Pose
	local sway = math.sin(t * 1.1 + seed) * 0.03
	local joints: { [string]: CFrame } = {
		UpperTorso = CFrame.Angles(-0.62, sway, sway),
		Head = CFrame.Angles(-0.5, 0, sway * 2),
		LeftUpperArm = lean(0.6 + sway),
		RightUpperArm = lean(0.6 - sway),
		LeftLowerArm = lean(0.08),
		RightLowerArm = lean(0.08),
		Turret = lean(-0.5),
	}
	leg(joints, "Left", 0.42, 0.75)
	leg(joints, "Right", 0.36, 0.68)
	return { joints = joints, lift = 0 }
end

-- On the ground with its back straight, legs out: one of ours that has had enough.
function Figures.slump(): Pose
	local joints: { [string]: CFrame } = {
		UpperTorso = lean(-0.3),
		Head = lean(-0.55),
		LeftUpperArm = CFrame.Angles(0.25, 0, -0.12),
		RightUpperArm = CFrame.Angles(0.25, 0, 0.12),
		LeftLowerArm = lean(0.35),
		RightLowerArm = lean(0.35),
		Turret = lean(-0.45),
	}
	leg(joints, "Left", 1.5, 0.12)
	leg(joints, "Right", 1.42, 0.05)
	return { joints = joints, lift = 0.55 }
end

-- At a desk. `hands` lifts one hand and lowers the other, `turn` is the head's.
function Figures.sit(hands: number, turn: number): Pose
	local joints: { [string]: CFrame } = {
		UpperTorso = lean(-0.1),
		Head = CFrame.Angles(0, turn, 0),
		LeftUpperArm = CFrame.Angles(0.62, 0, 0),
		RightUpperArm = CFrame.Angles(0.62, 0, 0),
		LeftLowerArm = lean(0.75 + hands * 0.12),
		RightLowerArm = lean(0.75 - hands * 0.12),
	}
	leg(joints, "Left", 1.5, 1.5)
	leg(joints, "Right", 1.5, 1.5)
	return { joints = joints, lift = 0 }
end

-- Something small on the right hand, held out to be looked at.
function Figures.hold(): Pose
	local pose = Figures.stand(-0.34)
	pose.joints.RightUpperArm = CFrame.Angles(0.5, 0, -0.1)
	pose.joints.RightLowerArm = CFrame.Angles(0, 0.35, 0) * lean(1.05)
	return pose
end

-- A handset to the ear. `share` 0 is the arm still down.
function Figures.phone(share: number): Pose
	local pose = Figures.stand(0.05 * share)
	pose.joints.RightUpperArm = CFrame.Angles(0.04 + 1.05 * share, 0, 0.07 - 0.3 * share)
	pose.joints.RightLowerArm = lean(0.12 + 2 * share)
	return pose
end

return Figures
