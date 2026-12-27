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
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WarFrames = require(ReplicatedStorage.Shared.WarFrames)
local Aim = require(ReplicatedStorage.Shared.Aim)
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

-- Turns that joint until the barrel points at `target` (shared/Aim.luau). The figure has to be
-- in its pose already, and is put in place again afterwards. `share`: how much of the way.
function Figures.aim(figure: Figure, joints: { [string]: CFrame }, name: string, muzzle: Vector3, way: Vector3, target: Vector3, most: number, share: number)
	for index, bone in figure.bones do
		if bone.name == name then
			local above = if index == 1 then figure.base else figure.base * figure.frames[bone.parent] * bone.c0
			local was = joints[name] or NONE
			local new = Aim.turn(above, was, if index == 1 then NONE else bone.c1, muzzle, way, target, most)
			joints[name] = if share < 1 then was:Lerp(new, share) else new
			return
		end
	end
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
	-- There is room for eight. Whoever is watching is one of them.
	local own = table.find(list, Players.LocalPlayer)
	if own and own > MOST then
		list[own], list[MOST] = list[MOST], list[own]
	end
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

-- The model is assets/machine (Blender), one mesh for each bone and material, about nine
-- studs tall. Models/Machine has them, named "<Bone>_<Material>", each with its place from
-- its own joint. Props.luau puts it in ReplicatedStorage. The grey one with a red visor
-- is EON's. The ones on our side have another head, white armour and a blue visor.
Figures.SLIT = Color3.fromRGB(255, 40, 26)
Figures.OUR_SLIT = Color3.fromRGB(96, 200, 255)
local OURS: { [string]: Color3 } = {
	Armor = Color3.fromRGB(128, 131, 134), -- 170 was blown out in the sun once it had its baked surface
	Frame = Color3.fromRGB(62, 66, 73),
	Glow = Figures.OUR_SLIT,
}
-- The heavy one: dark, burnt steel.
local HEAVY: { [string]: Color3 } = {
	Armor = Color3.fromRGB(38, 34, 33),
	Frame = Color3.fromRGB(34, 34, 36),
}
local FRAME: { { any } } = {
	{ "LowerTorso", "", NONE },
	{ "UpperTorso", "LowerTorso", CFrame.new(0, 0.4, 0) },
	{ "Head", "UpperTorso", CFrame.new(0, 2.5, -0.9) },
	{ "Turret", "UpperTorso", CFrame.new(2, 3.08, 0) }, -- as RaidRules.TURRET has it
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

-- `tall` is how much taller than the usual one (a heavy one).
export type Look = { isOurs: boolean?, isArmed: boolean?, tall: number? }
function Figures.machine(stage: { folder: Instance }, look: Look?): Figure
	local isOurs = look ~= nil and look.isOurs == true
	local isArmed = look ~= nil and look.isArmed == true
	local tall = if look then look.tall or 1 else 1
	local model = Instance.new("Model")
	model.Name = "SceneMachine"
	local bones: { Bone } = {}
	local index: { [string]: number } = {}
	for number, info in FRAME do
		bones[number] = { name = info[1], parent = index[info[2]] or 0, c0 = info[3].Rotation + info[3].Position * tall, c1 = NONE }
		index[info[1]] = number
	end
	local bits: { Bit } = {}
	local parts: { BasePart } = {}
	for _, mesh in ReplicatedStorage:WaitForChild("MachineModel"):GetChildren() do
		local named = string.split(mesh.Name, "_")
		local bone, material = named[1], named[2]
		if bone == (if isOurs then "Head" else "Ally") or (bone == "Turret" and not isArmed) then
			continue
		end
		local p = mesh:Clone() :: BasePart
		bone = if bone == "Ally" then "Head" else bone
		-- What lights up goes by "Slit".
		p.Name = if bone == "Head" and material == "Glow" then "Slit" else bone
		p.Color = isOurs and OURS[material] or (tall > 1 and HEAVY[material]) or p.Color
		if tall ~= 1 then
			p.Size *= tall
		end
		p.CastShadow = material == "Armor" or material == "Frame"
		p.Parent = model
		table.insert(bits, { part = p, bone = index[bone], at = (mesh :: BasePart).CFrame.Rotation + (mesh :: BasePart).CFrame.Position * tall })
		table.insert(parts, p)
	end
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

-- One of the war machines (assets/warmachines), `tall` times its own size. Its meshes are
-- named "<Bone>_<Body, Glow, Lamp or Hot>", and what lights up keeps that second name.
function Figures.war(stage: { folder: Instance }, kind: string, tall: number): Figure
	local source = ReplicatedStorage:WaitForChild("WarModels"):WaitForChild(kind)
	local model = Instance.new("Model")
	model.Name = "War" .. kind
	local bones: { Bone } = {}
	local index: { [string]: number } = {}
	local feet = {}
	for number, info in WarFrames[kind].FRAME do
		bones[number] = { name = info[1], parent = index[info[2]] or 0, c0 = info[3].Rotation + info[3].Position * tall, c1 = NONE }
		index[info[1]] = number
		if string.find(info[1], "Foot") or string.find(info[1], "Tread") or string.find(info[1], "Wheel") or info[1] == "Pod" then
			table.insert(feet, number)
		end
	end
	local bits: { Bit } = {}
	local parts: { BasePart } = {}
	for _, mesh in source:GetChildren() do
		local named = string.split(mesh.Name, "_")
		if not mesh:IsA("BasePart") or not index[named[1]] then
			continue
		end
		local p = mesh:Clone() :: BasePart
		p.Anchored = true
		p.Name = named[2]
		p.Size *= tall
		p.CastShadow = named[2] == "Body"
		p.Parent = model
		table.insert(bits, { part = p, bone = index[named[1]], at = mesh.CFrame.Rotation + mesh.CFrame.Position * tall })
		table.insert(parts, p)
	end
	local figure: Figure = {
		bones = bones,
		bits = bits,
		parts = parts,
		places = table.create(#parts, NONE),
		frames = table.create(#bones, NONE),
		base = NONE,
		feet = feet,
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
	-- The back does the pulling. The hands stay on the two edges of the lid, about three
	-- studs ahead and five up (server/Raid.luau, makeBox).
	pose.joints.UpperTorso = CFrame.Angles(-0.3 + 0.35 * pull, shake, 0)
	pose.joints.LeftUpperArm = CFrame.Angles(0.19 - 0.22 * pull + shake, 0, 0.06)
	pose.joints.RightUpperArm = CFrame.Angles(0.19 - 0.22 * pull - shake, 0, -0.06)
	pose.joints.LeftLowerArm = CFrame.Angles(0, -0.24, 0) * lean(1.52 - 0.12 * pull)
	pose.joints.RightLowerArm = CFrame.Angles(0, 0.24, 0) * lean(1.52 - 0.12 * pull)
	leg(pose.joints, "Left", 0.42, 0.5)
	leg(pose.joints, "Right", -0.26, 0.06)
	return pose
end

-- Both arms up, `share` 0 to 1, and then down on somebody: `down` 0 to 1.
function Figures.blow(share: number, down: number): Pose
	local pose = Figures.stand(0.1 * share - 0.25 * down)
	local crouch = share * (1 - down)
	local up = 2.9 * crouch + 0.75 * down
	pose.joints.UpperTorso = lean(0.3 * crouch - 0.55 * down)
	-- Elbows out on the way up, so the right one goes past the turret and not through it.
	local out = 0.8 * crouch - 0.08 * down
	pose.joints.LeftUpperArm = CFrame.Angles(up, 0, -out)
	pose.joints.RightUpperArm = CFrame.Angles(up, 0, out)
	pose.joints.LeftLowerArm = CFrame.Angles(0.25, 0, 1.25 * crouch)
	pose.joints.RightLowerArm = CFrame.Angles(0.25, 0, -1.25 * crouch)
	-- It sinks in the knees first, and steps into the blow. Both feet stay down.
	leg(pose.joints, "Left", 0.22 * crouch + 0.45 * down, 0.44 * crouch + 0.5 * down)
	leg(pose.joints, "Right", 0.2 * crouch - 0.28 * down, 0.4 * crouch + 0.03 * down)
	return pose
end

-- Beating on something in front of it: one arm, the other, and then both. Every one of them
-- at its own pace. The number goes up by one with each blow that lands.
function Figures.pound(t: number, seed: number): (Pose, number)
	local each = 1.05 + (seed * 7.3) % 1 * 0.45
	local count = math.floor(t / each)
	local turn = t / each - count
	local wind = math.clamp(turn / 0.6, 0, 1)
	wind = wind * wind * (3 - 2 * wind)
	local down = math.clamp((turn - 0.6) / 0.1, 0, 1)
	-- It stays there for a moment, and comes back up out of it.
	local rest = math.clamp((turn - 0.82) / 0.18, 0, 1)
	local landed = count + (if turn >= 0.7 then 1 else 0)
	if count % 3 == 2 then
		return Figures.blow(wind * (1 - rest), down * (1 - rest)), landed
	end
	local side = if count % 3 == 0 then 1 else -1
	local lift, hit = wind * (1 - down), down * (1 - rest)
	local pose = Figures.stand(-0.1 - 0.12 * hit)
	pose.joints.UpperTorso = CFrame.Angles(0.12 * lift - 0.34 * hit, side * (-0.42 * lift + 0.5 * hit), 0)
	local arm, other = if side == 1 then "Right" else "Left", if side == 1 then "Left" else "Right"
	pose.joints[arm .. "UpperArm"] = CFrame.Angles(0.3 + 2.1 * lift + 1.0 * hit, 0, side * 0.5 * lift)
	pose.joints[arm .. "LowerArm"] = lean(0.5 + 1.0 * lift - 0.35 * hit)
	pose.joints[other .. "UpperArm"] = CFrame.Angles(0.5 - 0.2 * hit, 0, -side * 0.12)
	pose.joints[other .. "LowerArm"] = lean(1.1)
	leg(pose.joints, other, 0.36 + 0.1 * hit, 0.42)
	leg(pose.joints, arm, -0.24, 0.06)
	return pose, landed
end

-- Two of them with their arms locked, shoving each other to and fro. `lead` is +1 or -1: while
-- one gives way the other leans in.
function Figures.grapple(t: number, seed: number, lead: number): Pose
	local push = math.sin(t * 4.2) * lead
	local shake = math.noise(t * 11, seed) * 0.06
	local pose = Figures.stand(-0.1)
	pose.joints.UpperTorso = CFrame.Angles(-0.34 - 0.16 * push + shake, 0.22 * math.sin(t * 2.6) * lead, shake)
	pose.joints.Head = CFrame.Angles(0.3, 0.3 * math.sin(t * 2.6) * lead, 0)
	-- One hand high on the shoulder, one low at the arm.
	pose.joints.LeftUpperArm = CFrame.Angles(1.75 + 0.12 * push + shake, 0, -0.22)
	pose.joints.RightUpperArm = CFrame.Angles(1.3 + 0.12 * push - shake, 0, 0.2)
	pose.joints.LeftLowerArm = lean(0.3 - 0.22 * push)
	pose.joints.RightLowerArm = lean(0.55 - 0.3 * push)
	-- Braced: one leg far behind, and it steps when it is pushed back.
	local step = math.clamp(push * 1.6, -1, 1)
	leg(pose.joints, "Left", 0.42 + 0.14 * step, 0.62)
	leg(pose.joints, "Right", -0.42 + 0.14 * step, 0.12)
	return pose
end

-- It has thrown the other down, and its arms go down after it. `t` in seconds.
function Figures.slam(t: number): Pose
	local down = math.clamp(t / 0.16, 0, 1)
	local rest = math.clamp((t - 0.45) / 0.3, 0, 1)
	return Figures.blow((1 - down) * (1 - rest), down * (1 - rest))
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

-- On a car's bonnet: down on its knees, one hand holds on, the other beats on the glass.
-- `share` and `down` as in Figures.blow, `side` the arm that holds.
function Figures.cling(t: number, seed: number, share: number, down: number, side: number): Pose
	local shudder = math.noise(t * 9, seed) * 0.07
	local lift = share * (1 - down)
	local own, other = if side > 0 then "Left" else "Right", if side > 0 then "Right" else "Left"
	local joints: { [string]: CFrame } = {
		UpperTorso = CFrame.Angles(-0.75 + 0.42 * lift - 0.12 * down + shudder, side * (0.35 * lift - 0.2 * down), shudder),
		Head = CFrame.Angles(0.5 - 0.2 * lift, 0, shudder * 2),
		[own .. "UpperArm"] = CFrame.Angles(1.15 + shudder, 0, -side * 0.35),
		[own .. "LowerArm"] = lean(0.35),
		[other .. "UpperArm"] = CFrame.Angles(0.9 + 1.9 * lift + 0.5 * down, 0, side * 0.35 * lift),
		[other .. "LowerArm"] = lean(0.5 + 0.7 * lift - 0.3 * down),
	}
	leg(joints, "Left", 1.35, 2.3)
	leg(joints, "Right", 1.1, 2.2)
	return { joints = joints, lift = 0 }
end

-- Sat down on the ground, one knee up, hands beside it: one of ours that has had enough.
function Figures.slump(): Pose
	local joints: { [string]: CFrame } = {
		UpperTorso = lean(-0.2),
		Head = CFrame.Angles(-0.5, 0, 0.12),
		LeftUpperArm = CFrame.Angles(-0.05, 0, -0.14),
		RightUpperArm = CFrame.Angles(-0.05, 0, 0.14),
		LeftLowerArm = lean(1.3),
		RightLowerArm = lean(1.3),
		Turret = lean(-0.45),
	}
	-- The foot of the bent leg is what it is measured by. The other has its toes up.
	leg(joints, "Right", 2.25, 1.53)
	leg(joints, "Left", 1.6, 0.1)
	joints.LeftFoot = lean(-0.15)
	return { joints = joints, lift = 0 }
end

-- For one that lies on its back (Walkers.luau turns it over): nothing holds it up any more.
-- One leg is straight, so the feet stay where the turn is.
function Figures.sprawl(seed: number): Pose
	local side = if seed % 2 < 1 then 1 else -1
	local near, far = if side > 0 then "Right" else "Left", if side > 0 then "Left" else "Right"
	local joints: { [string]: CFrame } = {
		UpperTorso = CFrame.Angles(-0.1, 0, side * 0.08),
		Head = CFrame.Angles(0.1, side * 0.6, 0),
		[near .. "UpperArm"] = CFrame.Angles(-0.2, 0, side * 0.75),
		[near .. "LowerArm"] = lean(0.35),
		[far .. "UpperArm"] = CFrame.Angles(-0.2, 0, -side * 0.35),
		[far .. "LowerArm"] = lean(0.2),
		Turret = CFrame.Angles(0.3, side * 0.7, 0),
	}
	leg(joints, near, 0.3, 0.95)
	joints[near .. "Foot"] = lean(-0.3)
	joints[far .. "UpperLeg"] = CFrame.Angles(-0.12, 0, -side * 0.1)
	joints[far .. "Foot"] = lean(-0.35)
	return { joints = joints, lift = 0 }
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

-- What a shot from `eye` along `way` meets of what is drawn: how far off that is, or nil.
function Figures.shape(figure: Figure): (Vector3, Vector3) -> number?
	return function(eye: Vector3, way: Vector3): number?
		local unit = way.Unit
		local met: number? = nil
		for _, part in figure.parts do
			if part.Transparency >= 1 then
				continue -- it has been shot off
			end
			local half = part.Size / 2
			local o, d = part.CFrame:PointToObjectSpace(eye), part.CFrame:VectorToObjectSpace(unit)
			-- In at the last of the three nearer sides, out at the first of the farther ones.
			local into, out = 0, math.huge
			for _, axis in { "X", "Y", "Z" } do
				local from, along, side = (o :: any)[axis], (d :: any)[axis], (half :: any)[axis]
				if math.abs(along) < 1e-6 then
					if math.abs(from) > side then
						out = -1
					end
				else
					local a, b = (-side - from) / along, (side - from) / along
					into, out = math.max(into, math.min(a, b)), math.min(out, math.max(a, b))
				end
			end
			if into <= out and (not met or into < met) then
				met = into
			end
		end
		return met
	end
end

return Figures
