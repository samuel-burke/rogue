--!strict
-- The gun in first person: the same gun, and the player's own two arms, in front of
-- the camera. Roblox hides a body from the inside, so without this there would be
-- nothing there. Where it all goes is in shared/GunPose.luau.
--
-- GunView.show(gun, character)   the model of the gun that is in their hand, or nil
--                                to put it away
-- GunView.step(camera, kind, state, isEmpty)   each frame while it is shown
-- GunView.tip()                  the end of the barrel, for the flash
-- GunView.port()                 where the empty case comes out
-- GunView.counter()              the part with the number on it

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GunPose = require(ReplicatedStorage.Shared.GunPose)
local ItemKinds = require(ReplicatedStorage.Shared.ItemKinds)
local LegendaryGuns = require(ReplicatedStorage.Shared.LegendaryGuns)

type Copy = { part: BasePart, at: CFrame, isSlide: boolean }
type Arm = { side: number, upper: BasePart, lower: BasePart, hand: BasePart }

local GunView = {}

local folder: Folder? = nil
local shown: Model? = nil
local copies: { Copy } = {}
local arms: { Arm } = {}
local counter: BasePart? = nil
local grip = CFrame.identity
local gunInfo: ItemKinds.Gun? = nil
local look: LegendaryGuns.Look? = nil -- if it is one with a model of its own

local function loose(part: BasePart, parent: Instance): BasePart
	local copy = part:Clone()
	for _, child in copy:GetChildren() do
		if not child:IsA("SurfaceAppearance") and not child:IsA("SpecialMesh") and not child:IsA("Decal") then
			child:Destroy()
		end
	end
	copy.Anchored = true
	copy.CanCollide = false
	copy.CanQuery = false
	copy.CanTouch = false
	copy.CastShadow = false
	copy.LocalTransparencyModifier = 0
	copy.Parent = parent
	return copy
end

local function clear()
	if folder then
		folder:Destroy()
	end
	folder = nil
	shown = nil
	counter = nil
	table.clear(copies)
	table.clear(arms)
end

function GunView.show(gun: Model?, character: Model?)
	if gun == shown and (gun == nil or folder ~= nil) then
		return
	end
	clear()
	local kind = gun and gun:GetAttribute("Gun")
	local info = if type(kind) == "string" then ItemKinds.Kinds[kind] else nil
	local body = gun and gun.PrimaryPart
	if not gun or not character or not info or not info.gun or not body then
		return
	end
	local plan = LegendaryGuns.gun(gun, kind :: string) or info.gun
	gunInfo = plan
	look = LegendaryGuns.of(gun)
	local made = Instance.new("Folder")
	made.Name = "GunView"
	-- Everything from the grip, whatever the hand is doing.
	local from = body.CFrame * info.pieces[1].at:Inverse()
	for _, part in gun:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 0.95 then
			local isSlide = false
			for _, start in plan.slides do
				isSlide = isSlide or string.sub(part.Name, 1, #start) == start
			end
			local copy = loose(part, made)
			if part.Name == "Counter" then
				counter = copy
			end
			table.insert(copies, { part = copy, at = from:ToObjectSpace(part.CFrame), isSlide = isSlide })
		end
	end
	for _, side in { "Right", "Left" } do
		local upper, lower, hand = character:FindFirstChild(side .. "UpperArm"), character:FindFirstChild(side .. "LowerArm"), character:FindFirstChild(side .. "Hand")
		if upper and lower and hand and upper:IsA("BasePart") and lower:IsA("BasePart") and hand:IsA("BasePart") then
			table.insert(arms, { side = if side == "Right" then 1 else -1, upper = loose(upper, made), lower = loose(lower, made), hand = loose(hand, made) })
		end
	end
	made.Parent = Workspace.CurrentCamera or Workspace
	folder = made
	shown = gun
end

function GunView.isShown(): boolean
	return folder ~= nil
end

-- One arm from a shoulder that is out of sight to a hand that is here.
local function reach(arm: Arm, eye: CFrame, hand: CFrame)
	arm.hand.CFrame = hand
	local wrist = hand * Vector3.new(0, arm.hand.Size.Y / 2, 0)
	local shoulder = eye * Vector3.new(1.05 * arm.side, -1.55, 0.25)
	local a, b = arm.upper.Size.Y * 0.85, arm.lower.Size.Y * 0.95
	-- Never too far away to be joined to it: the shoulder comes along.
	local way = wrist - shoulder
	local far = a + b - 0.05
	if way.Magnitude > far then
		shoulder = wrist - way.Unit * far
	end
	local up, down = GunPose.bend(shoulder, wrist, a, b, eye:VectorToWorldSpace(Vector3.new(0.6 * arm.side, -1, 0.2)))
	arm.upper.CFrame = CFrame.new(shoulder + up * a / 2) * GunPose.limb(up)
	arm.lower.CFrame = CFrame.new(wrist - down * b / 2) * GunPose.limb(down)
end

function GunView.step(camera: Camera, kind: string, state: GunPose.State, isEmpty: boolean)
	local gun = gunInfo
	if not folder or not gun then
		return
	end
	local eye = camera.CFrame
	grip = eye * GunPose.view(kind, gun.sight, state, if look then look.hip else nil)
	local slide = GunPose.slide(kind, state.since, isEmpty, state.reload)
	local pose = if look then LegendaryGuns.pose(look, slide, state.since, isEmpty, state.reload) else nil
	for _, copy in copies do
		local moved = if pose then pose.at[copy.part.Name] or Vector3.zero else Vector3.new(0, 0, if copy.isSlide then gun.run * slide else 0)
		copy.part.CFrame = grip * CFrame.new(moved) * copy.at
	end
	for _, arm in arms do
		if arm.side == 1 then
			reach(arm, eye, grip * ItemKinds.hold(arm.hand.Size):Inverse())
		else
			local at = if look
				then LegendaryGuns.support(look, slide, isEmpty, state.reload)
				else GunPose.support(kind, gun.support, gun.run, slide, state.reload)
			reach(arm, eye, grip * CFrame.new(at) * GunPose.palm(kind))
		end
	end
end

function GunView.tip(): Vector3
	return if gunInfo then grip * gunInfo.tip else grip.Position
end

function GunView.port(): CFrame
	return if gunInfo then grip * CFrame.new(gunInfo.port) else grip
end

function GunView.counter(): BasePart?
	return counter
end

return GunView
