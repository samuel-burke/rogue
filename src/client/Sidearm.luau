--!strict
-- Firing the guns, from this side. All of it happens on the frame of the press: the
-- kick, the flash, the line, the mark on what was hit. The server
-- (server/Sidearm.luau) hears about it and has the last word on what counts. The
-- numbers are in shared/Gunplay.luau, what a shot looks like in GunFx.luau, what it
-- sounds like in GunSound.luau and the gun in first person in GunView.luau.
--
--   mouse     with a gun in the hand the mouse is the aim: it turns the view, as in
--             any shooter. Left fires, a tap is quicker than holding it. Right aims:
--             over the shoulder, or down the sights in first person. R loads
--   gamepad   the right trigger fires, the left one aims, X loads. At the wheel Y fires
--   touch     its slot on the bar takes it out and puts it away. FIRE is under the
--             right thumb: tap it, or hold it to aim closer and go on firing, and
--             slide the thumb to go on aiming. A target near the middle is helped
--             most. It loads by itself, when empty and in a quiet moment
--
-- A gun is a thing on the belt (ItemsHud.luau): its number takes it out and puts it
-- away. With nothing in the hand and a drone near, a press draws the sidearm. A
-- passenger has no hands free, so theirs is out only while they fire, and the mouse
-- is only locked while they aim. A driver with nobody beside them can do the same with
-- the mouse, one-handed: slower, and without aiming.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BodyOrder = require(script.Parent.BodyOrder)
local Knockdown = require(script.Parent.Knockdown)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local GunFx = require(script.Parent.GunFx)
local GunPose = require(ReplicatedStorage.Shared.GunPose)
local GunSound = require(script.Parent.GunSound)
local GunView = require(script.Parent.GunView)
local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local ItemKinds = require(ReplicatedStorage.Shared.ItemKinds)
local Kit = require(script.Parent.ScreenKit)
local Mix = require(script.Parent.Mix)
local Pointer = require(script.Parent.Pointer)
local WarMachines = require(script.Parent.WarMachines)

type Target = { model: Model, body: BasePart, at: Vector3, radius: number, weak: Vector3?, weakRadius: number?, weakPart: BasePart?, isWeakRound: boolean?, shape: Gunplay.Shape? }
type Aim = { way: Vector3, at: number }

local TAG = "Shootable"
local FIRING = 0.7 -- the body faces the aim for this long after a shot
local DRAG = 0.32 -- degrees of view for each pixel of a sliding thumb
local PULL = 26 -- degrees a second at most, that a held trigger turns to its target
local AIM_SPEED = 11 -- how fast it comes up to the eye and goes down again
local THUMB_AIM = 0.22 -- seconds on FIRE before it aims closer
local QUIET = 2 -- without a shot, and a thumb's gun loads itself
local AIM_HELP = 0.5 -- what is left of the help when aimed
local AIM_SLOW = 0.4 -- how much slower the mouse turns the view when aimed
local CLOSE = 3.4 -- the camera never comes nearer than this over the shoulder
local RUNNING = 15 -- studs a second. Faster than this and the gun is down
local DRAW_SECONDS = 0.28
local NEAR_ENOUGH = 120 -- a press with an empty hand draws only for something this near
local LOW = 4 -- this few left and the number goes red
local RED = Color3.fromRGB(255, 64, 44)
local WARM = Color3.fromRGB(255, 196, 140)
local AMBER = Color3.fromRGB(255, 196, 90)
local FLAT = Vector3.new(1, 0, 1)

local player = Players.LocalPlayer
local Sidearm = {}

local recoil = Gunplay.newRecoil()
local clips: { [string]: Gunplay.Clip } = {
	Sidearm = Gunplay.newClip(Gunplay.GUNS.Sidearm),
	Shotgun = Gunplay.newClip(Gunplay.GUNS.Shotgun),
	Rifle = Gunplay.newClip(Gunplay.GUNS.Rifle),
}
local random = Random.new()
local targets: { Target } = {}
local aimed: Model? = nil
local firedAt = -10
local drawnAt = -10
local isHeld = false
local wants = false -- pressed since the last frame, even if it is let go by now
local wantsAim = false
local heldAt = 0 -- when the thumb came down on FIRE
local aim = 0 -- 0 to 1
local drag = Vector2.zero
local aims: { [Player]: Aim } = {} -- where each one's gun points
local pending: { [Model]: number } = {} -- hit a moment ago by this player

local function inputKind(): Gunplay.Input
	local preferred = UserInputService.PreferredInput
	return if preferred == Enum.PreferredInput.Touch then "Touch" elseif preferred == Enum.PreferredInput.Gamepad then "Gamepad" else "Mouse"
end

local function humanoidOf(who: Player): Humanoid?
	local character = who.Character
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

-- In a seat with nothing to hold on to. A desk chair is as good as standing.
local function isPassenger(): boolean
	local humanoid = humanoidOf(player)
	local seat = humanoid and humanoid.SeatPart
	return seat ~= nil and seat.Name ~= "ChairSeat"
end

local function isAtWheel(): boolean
	local humanoid = humanoidOf(player)
	return humanoid ~= nil and Gunplay.isAtWheel(humanoid.SeatPart)
end

-- On a gamepad or a phone the same fingers drive: they only pull the trigger.
local function isThumbDriving(): boolean
	return inputKind() ~= "Mouse" and isAtWheel()
end

-- How far off the gun still finds what it points at, as a share of what the input gets.
local function helpFor(kind: Gunplay.Input): number
	if kind ~= "Mouse" and isAtWheel() then
		return Gunplay.WHEEL_HELP / Gunplay.ASSIST[kind]
	end
	return 1 - (1 - AIM_HELP) * (if kind == "Touch" then 0 else aim)
end

-- Free to use their hands at all.
local function isFree(): boolean
	local humanoid = humanoidOf(player)
	if not humanoid or humanoid.Health <= 0 or Knockdown.since(player.Character) then
		return false
	end
	local seat = humanoid.SeatPart
	if seat and Gunplay.isAtWheel(seat) and not Gunplay.hasHandFree(seat) then
		return false
	end
	for _, name in { "InPanel", "InScene", "InMenu", "Tool", "Burden", "HeldSince" } do
		if player:GetAttribute(name) then
			return false
		end
	end
	return true
end

-- The slot on the belt with this in it.
local function slotOf(kind: string): number?
	local shared = player:GetAttribute("Carrying")
	if type(shared) ~= "string" then
		return nil
	end
	local ok, list = pcall(function()
		return HttpService:JSONDecode(shared)
	end)
	for _, thing in if ok and type(list) == "table" then list else {} do
		if thing.kind == kind then
			return thing.slot
		end
	end
	return nil
end

-- What a press fires now, or nil.
local function gunNow(): Gunplay.Gun?
	if not isFree() then
		return nil
	elseif isPassenger() then
		if #targets == 0 then
			return nil
		end
		local humanoid = humanoidOf(player)
		local clip = clips.Rifle
		local rounds = if slotOf("Rifle") then clip.left + clip.spare else 0
		local kind = Gunplay.fromSeat(humanoid and humanoid.SeatPart, rounds)
		return if slotOf(kind) then Gunplay.GUNS[kind] else nil
	end
	local inHand = player:GetAttribute("InHand")
	return if type(inHand) == "string" then Gunplay.GUNS[inHand] else nil
end

-- Only what is near enough: a drone after the car on the far road is no business
-- of anybody at the base.
local SEEN_FROM = Gunplay.RANGE + 20

local function look(camera: Camera)
	table.clear(targets)
	for _, model in CollectionService:GetTagged(TAG) do
		local body = if model:IsA("Model") then model:FindFirstChild("Body") else nil
		if body and body:IsA("BasePart") and model:GetAttribute("Hits") ~= 2 and (not model:GetAttribute("Faces") or body.CFrame.LookVector:Dot(camera.CFrame.Position - body.Position) > 0) and (body.Position - camera.CFrame.Position).Magnitude < SEEN_FROM then
			local name = model:GetAttribute("Weak")
			local weak = if type(name) == "string" then model:FindFirstChild(name, true) else nil
			local isPart = weak ~= nil and weak:IsA("BasePart")
			table.insert(targets, {
				model = model :: Model,
				body = body,
				at = body.Position,
				radius = math.max(body.Size.X, body.Size.Z) * 0.8,
				weakPart = if isPart then weak :: BasePart else nil,
				isWeakRound = name == "Turret", -- on a walker's shoulder (server/Raid.luau)
				shape = WarMachines.shape(model),
				-- A small eye gets a little more than its size.
				weakRadius = if isPart then math.max(0.5, math.max((weak :: BasePart).Size.X, (weak :: BasePart).Size.Y) * 0.55) else nil,
			})
		end
	end
end

-- Where all of them are on this frame, and which is the one it was on before.
local function follow(): number?
	local last: number? = nil
	for index, target in targets do
		target.at = target.body.Position
		target.weak = if target.weakPart then target.weakPart.Position else nil
		if target.model == aimed then
			last = index
		end
	end
	return last
end

-- The mouse turns the view (Pointer.luau).
local isLocked = false
local isTyping = false

-- Where the shot starts and where it points, before any help.
local function sight(camera: Camera, kind: Gunplay.Input): (Vector3, Vector3)
	if kind == "Mouse" and not isLocked and UserInputService.MouseIconEnabled then
		local at = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(at.X, at.Y)
		return ray.Origin, ray.Direction
	end
	return camera.CFrame.Position, camera.CFrame.LookVector
end

-- WHAT IS IN THE HAND ------------------------------------------------------------------

-- A tap in the hand, on whatever can give one.
local tapSmall: Instance? = nil
local tapBig: Instance? = nil
local function makeTaps()
	pcall(function()
		local function make(kind: string): Instance
			local e = Instance.new("HapticEffect" :: any) :: any
			e.Type = (Enum :: any).HapticEffectType[kind]
			e.Parent = Workspace
			return e
		end
		tapSmall = make("UIClick")
		tapBig = make("GameplayExplosion")
	end)
end
local function tap(effect: Instance?)
	if effect then
		pcall(function()
			(effect :: any):Play()
		end)
	end
end


-- The gun that is in somebody's hand, not the one on their belt.
local function modelOf(character: Model?, kind: unknown): Model?
	local hand = character and character:FindFirstChild("RightHand")
	if not character or not hand or type(kind) ~= "string" then
		return nil
	end
	for _, item in character:GetChildren() do
		if item:IsA("Model") and item:GetAttribute("Gun") == kind then
			local grip = item.PrimaryPart
			local joint = grip and grip:FindFirstChildOfClass("Weld")
			if joint and joint.Part0 == hand then
				return item
			end
		end
	end
	return nil
end

-- Its grip, as the hand holds it.
local function gripOf(model: Model, kind: string): CFrame
	local grip = model.PrimaryPart
	return if grip then grip.CFrame * ItemKinds.Kinds[kind].pieces[1].at:Inverse() else CFrame.identity
end

local function muzzleOf(who: Player, kind: unknown): Vector3?
	if who == player and GunView.isShown() then
		return GunView.tip()
	end
	local character = who.Character
	local model = modelOf(character, kind)
	local info = if type(kind) == "string" then ItemKinds.Kinds[kind] else nil
	if model and info and info.gun then
		return gripOf(model, kind :: string) * info.gun.tip
	end
	local hand = character and character:FindFirstChild("RightHand")
	return if hand and hand:IsA("BasePart") then hand.Position else nil
end

-- THE SCREEN -------------------------------------------------------------------------

type Screen = {
	gui: ScreenGui,
	centre: Frame,
	dot: Frame,
	ticks: { Frame },
	marks: { Frame },
	bracket: Frame,
	corners: { Frame },
	reload: Frame,
	reloadFill: Frame,
	button: TextButton,
	thumbs: ScreenGui,
}

local function makeScreen(): Screen
	local gui = Instance.new("ScreenGui")
	gui.Name = "SidearmAim"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = 6
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local centre = Kit.frame(gui, 0, 0, 0, 0, Kit.WHITE, 1)
	local dot = Kit.frame(centre, 0, 0, 3, 3, Kit.WHITE, 0.1)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	Kit.stroke(dot, Kit.INK, 0.55, 1)
	local ticks = {}
	for index = 1, 4 do
		local tick = Kit.frame(centre, 0, 0, if index <= 2 then 6 else 2, if index <= 2 then 2 else 6, Kit.WHITE, 0.3)
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		table.insert(ticks, tick)
	end
	-- An X that jumps out when a shot lands.
	local marks = {}
	for index = 1, 4 do
		local mark = Kit.frame(centre, 0, 0, 3, 13, Kit.WHITE, 1)
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Rotation = 45 + index * 90
		table.insert(marks, mark)
	end
	local bracket = Kit.frame(gui, 0, 0, 40, 40, Kit.WHITE, 1)
	bracket.AnchorPoint = Vector2.new(0.5, 0.5)
	bracket.Visible = false
	local corners = {}
	for x = 0, 1 do
		for y = 0, 1 do
			for _, isFlat in { true, false } do
				local c = Kit.frame(bracket, 0, 0, if isFlat then 9 else 2, if isFlat then 2 else 9, Kit.WHITE, 0.05)
				c.AnchorPoint = Vector2.new(x, y)
				c.Position = UDim2.fromScale(x, y)
				table.insert(corners, c)
			end
		end
	end
	local reload = Kit.frame(centre, 0, 24, 40, 3, Kit.INK, 0.45)
	reload.AnchorPoint = Vector2.new(0.5, 0)
	reload.Visible = false
	local reloadFill = Kit.frame(reload, 0, 0, 0, 0, Kit.WHITE)
	reloadFill.Size = UDim2.fromScale(0, 1)

	local thumbs = Instance.new("ScreenGui")
	thumbs.Name = "SidearmFire"
	thumbs.ResetOnSpawn = false
	thumbs.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	thumbs.DisplayOrder = 7
	thumbs.Parent = player:WaitForChild("PlayerGui")
	local button = Instance.new("TextButton")
	button.Name = "Trigger"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.new(1, -138, 1, -120)
	button.Size = UDim2.fromOffset(84, 84)
	button.BackgroundColor3 = Color3.fromRGB(190, 48, 32)
	button.BackgroundTransparency = 0.2
	button.AutoButtonColor = false
	button.TextColor3 = Kit.WHITE
	button.TextSize = 18
	button.FontFace = Kit.BOLD
	button.Text = "FIRE"
	button.Visible = false
	local round_ = Instance.new("UICorner")
	round_.CornerRadius = UDim.new(0.5, 0)
	round_.Parent = button
	Kit.stroke(button, Kit.WHITE, 0.4, 2)
	button.Parent = thumbs
	return {
		gui = gui, centre = centre, dot = dot, ticks = ticks, marks = marks, bracket = bracket, corners = corners,
		reload = reload, reloadFill = reloadFill, button = button, thumbs = thumbs,
	}
end

-- What the X is for: a hit, the weak spot, or down.
local markAt, markKind = -10, "Hit"
local function showMark(kind: string)
	markAt, markKind = os.clock(), kind
end

-- FIRING -------------------------------------------------------------------------------

local wall = RaycastParams.new()
wall.FilterType = Enum.RaycastFilterType.Exclude

-- What stops a shot. The server's rule: only walls, roofs and floors do. `ignore`
-- grows with what is flown through, so the next one costs less.
local function blockedBy(eye: Vector3, way: Vector3, far: number, ignore: { Instance }): RaycastResult?
	for _ = 1, 6 do
		wall.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(eye, way * far, wall)
		if not hit or not hit.Instance:IsA("BasePart") or Gunplay.isWall(hit.Instance.Size, if hit.Instance:GetAttribute("Modelled") then 0 else hit.Instance.Transparency) then
			return hit
		end
		table.insert(ignore, hit.Instance)
	end
	return nil
end

local function ignored(): { Instance }
	local ignore: { Instance } = { player.Character :: Model, GunFx.unseen() }
	for _, other in targets do
		table.insert(ignore, other.model)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	return ignore
end

local function landed(hit: RaycastResult, isSmall: boolean?)
	GunFx.land(hit.Position, hit.Normal, if hit.Instance:IsA("BasePart") then hit.Instance else nil, hit.Material, isSmall)
end

-- One bullet. Gives back what to tell the server, and where its line ends.
local function bullet(gun: Gunplay.Gun, eye: Vector3, way: Vector3, kind: Gunplay.Input): ({ any }, Vector3, Vector3)
	local index = Gunplay.choose(eye, way, targets :: any, kind, follow(), helpFor(kind))
	local target = if index then targets[index] else nil
	local straight = way.Unit
	-- Dead on already: then it goes where it points, and may find the eye. Otherwise
	-- it is helped onto the middle.
	if target and Gunplay.land(eye, way, target) == nil then
		local near: Vector3? = nil
		if target.shape then
			-- Onto what was nearest to it: not to the middle, that may be another plate or a joint.
			local _, _, place = target.shape(eye, way)
			near = place
		end
		straight = ((near or target.at) - eye).Unit
	end
	local off = Gunplay.kick(recoil, gun, aim, if GuiService.ReducedMotionEnabled then 0.35 else 1)
	if target and isThumbDriving() and random:NextNumber() < Gunplay.WHEEL_MISS then
		straight = Gunplay.past(eye, target, random:NextNumber(), random:NextNumber())
	end
	local shot = Gunplay.spread(straight, off, random:NextNumber(), random:NextNumber())
	local blocked = blockedBy(eye, shot, gun.range, ignored())
	if target then
		local how = Gunplay.land(eye, shot, target)
		local along = (target.at - eye):Dot(shot)
		local front = along - target.radius
		local met: number? = if target.shape then (target.shape(eye, shot)) else nil
		if met then
			front = met - 0.5
		end
		if how and (not blocked or blocked.Distance > front) then
			local at = if how == "Weak" and target.weak then target.weak else eye + shot * math.max(met or along - target.radius * 0.6, 1)
			local isWeak = how == "Weak"
			pending[target.model] = os.clock()
			GunFx.strike(at, eye, isWeak, 1)
			GunSound.hit((target.model:GetAttribute("Health") or 1) :: number, isWeak)
			showMark(if isWeak then "Weak" else "Hit")
			return { { target.model, isWeak } }, at, shot
		end
	end
	if blocked then
		landed(blocked)
		return {}, blocked.Position, shot
	end
	return {}, eye + shot * gun.range, shot
end

-- A blast: everything in the cone, the nearest to its middle first.
local function blast(gun: Gunplay.Gun, eye: Vector3, way: Vector3, kind: Gunplay.Input, muzzle: Vector3): ({ any }, Vector3)
	local index = Gunplay.choose(eye, way, targets :: any, kind, follow(), helpFor(kind))
	local target = if index then targets[index] else nil
	local shot = if target and Gunplay.land(eye, way, target) == nil then (target.at - eye).Unit else way.Unit
	Gunplay.kick(recoil, gun, aim, if GuiService.ReducedMotionEnabled then 0.35 else 1)
	local ignore = ignored()
	local hits: { any } = {}
	local found: { { target: Target, much: number } } = {}
	for _, other in targets do
		local much = Gunplay.spray(eye, shot, other)
		if much > 0 then
			table.insert(found, { target = other, much = much })
		end
	end
	table.sort(found, function(a: { much: number }, b: { much: number })
		return a.much > b.much
	end)
	for _, item in found do
		if #hits >= 4 then
			break
		end
		local to = item.target.at - eye
		if blockedBy(eye, to.Unit, math.max(to.Magnitude - item.target.radius, 1), ignore) then
			continue
		end
		table.insert(hits, { item.target.model, false })
		pending[item.target.model] = os.clock()
		GunFx.strike(item.target.at, eye, false, item.much)
		if #hits == 1 then
			GunSound.hit((item.target.model:GetAttribute("Health") or 1) :: number, item.much >= 3)
			showMark(if item.much >= 3 then "Weak" else "Hit")
		end
	end
	for pellet = 1, Gunplay.PELLETS do
		local line = Gunplay.pellet(shot, pellet, random:NextNumber())
		local blocked = blockedBy(eye, line, gun.range, ignore)
		if blocked then
			-- One of them is heard.
			landed(blocked, pellet > 1)
		end
		if pellet % 2 == 1 then
			GunFx.trace(muzzle, if blocked then blocked.Position else eye + line * gun.range, true)
		end
	end
	return hits, shot
end

local lastPress = -10 -- a dry click for each press, not for each frame of one

local function fire(remote: RemoteEvent, camera: Camera, gun: Gunplay.Gun, isFresh: boolean)
	local clock = os.clock()
	local clip = clips[gun.kind]
	if clock - drawnAt < DRAW_SECONDS or (isAtWheel() and clock - firedAt < Gunplay.WHEEL_GAP) then
		return
	elseif not Gunplay.shoot(clip, clock, not isFresh) then
		if isFresh and clip.left <= 0 and clock - lastPress > 0.2 then
			lastPress = clock
			GunSound.play("Click")
		end
		return
	end
	local kind = inputKind()
	local eye, way = sight(camera, kind)
	local muzzle = muzzleOf(player, gun.kind) or eye + way * 3
	local hits, shot
	if gun.cone > 0 then
		hits, shot = blast(gun, eye, way, kind, muzzle)
		Cinema.kick(if aim > 0.5 then 1.5 else 3.5)
		Cinema.shake(0.24)
		Mix.hold("Impact", 0.3)
	else
		local ends
		hits, ends, shot = bullet(gun, eye, way, kind)
		GunFx.trace(muzzle, ends)
		Cinema.kick(if aim > 0.5 then 0.3 else 0.9)
	end
	firedAt = clock
	aims[player] = { way = shot, at = clock }
	remote:FireServer(eye, shot, hits)
	GunFx.flash(muzzle, shot, gun.kind)
	GunSound.play(gun.kind)
	tap(if gun.cone > 0 then tapBig else tapSmall)

	-- The empty case: at once from a pistol, with the pump from a shotgun.
	local function eject()
		local port: CFrame? = nil
		if GunView.isShown() then
			port = GunView.port()
		else
			local model = modelOf(player.Character, gun.kind)
			local info = ItemKinds.Kinds[gun.kind].gun
			port = if model and info then gripOf(model, gun.kind) * CFrame.new(info.port) else nil
		end
		local root = player.Character and (player.Character :: Model):FindFirstChild("HumanoidRootPart")
		if port and root and root:IsA("BasePart") then
			GunFx.case(port, root.AssemblyLinearVelocity, gun.kind)
		end
	end
	if gun.cone > 0 then
		task.delay(0.22, function()
			GunSound.play("Pump", 1, 0.94)
			eject()
		end)
		task.delay(0.42, GunSound.play, "Pump", 0.9, 1.1)
	else
		eject()
	end
end

-- The sounds of loading, as they come.
local wasReloading = false
local slideAt = math.huge
local function hearReload(clip: Gunplay.Clip, what: ("Full" | "Shell")?, clock: number)
	if clip.gun.isByShell then
		if what then
			GunSound.play("Shell", 1, if what == "Full" then 1.12 else 1)
		end
		wasReloading = clip.isReloading
		return
	end
	if clip.isReloading and not wasReloading then
		GunSound.play("MagOut")
		slideAt = if clip.left <= 0 then clip.fullAt - 0.14 else math.huge
		task.delay(0.72, function()
			if clip.isReloading then
				GunSound.play("MagIn")
			end
		end)
	end
	if clock >= slideAt then
		slideAt = math.huge
		GunSound.play("Rack")
	end
	wasReloading = clip.isReloading
end

-- THE BODY ---------------------------------------------------------------------------------

type Bone = { motor: any, c0: CFrame, c1: CFrame }
local function boneOf(character: Model, name: string): Bone?
	local limb = character:FindFirstChild(name)
	local motor: any = limb and (limb:FindFirstChildOfClass("Motor6D") or limb:FindFirstChildOfClass("AnimationConstraint"))
	if not motor then
		return nil
	elseif motor:IsA("Motor6D") then
		return { motor = motor, c0 = motor.C0 or CFrame.identity, c1 = motor.C1 or CFrame.identity }
	elseif motor.Attachment0 and motor.Attachment1 then
		return { motor = motor, c0 = motor.Attachment0.CFrame, c1 = motor.Attachment1.CFrame }
	end
	return nil
end

-- What a joint has to do so that the part on it is turned like `to`, on one that is
-- turned like `from`.
local function turn(bone: Bone, from: CFrame, to: CFrame)
	bone.motor.Transform = (from.Rotation * bone.c0.Rotation):Inverse() * to.Rotation * bone.c1.Rotation
end

-- One arm: from the shoulder to `hand`, which is where and how the hand is to be. The
-- joints are written after Roblox's own animations and after client/Moves.luau.
local function setArm(character: Model, side: string, torso: CFrame, hand: CFrame, pole: Vector3)
	local upper, lower, wrist = boneOf(character, side .. "UpperArm"), boneOf(character, side .. "LowerArm"), boneOf(character, side .. "Hand")
	if not upper or not lower or not wrist then
		return
	end
	local first, second = lower.c0.Position - upper.c1.Position, wrist.c0.Position - lower.c1.Position
	local up, down = GunPose.bend(torso * upper.c0.Position, hand * wrist.c1.Position, first.Magnitude, second.Magnitude, pole)
	local a, b = GunPose.limb(up, first), GunPose.limb(down, second)
	turn(upper, torso, a)
	turn(lower, a, b)
	turn(wrist, b, hand)
end

-- Both hands on it, pointing along `way`, the chest and the head turned to it.
local function holdGun(who: Player, kind: string, way: Vector3, since: number, reload: number, isEmpty: boolean)
	local character = who.Character
	local hips = character and character:FindFirstChild("LowerTorso")
	local right = character and character:FindFirstChild("RightHand")
	local left = character and character:FindFirstChild("LeftHand")
	local info = ItemKinds.Kinds[kind].gun
	if not character or not hips or not hips:IsA("BasePart") or not right or not right:IsA("BasePart") or not info then
		return
	end
	local waist, shoulderR, shoulderL = boneOf(character, "UpperTorso"), boneOf(character, "RightUpperArm"), boneOf(character, "LeftUpperArm")
	if not waist or not shoulderR or not shoulderL then
		return
	end
	local pitch = math.asin(math.clamp(way.Unit.Y, -1, 1))
	-- The hips turn to where the legs go (Gait.luau). The chest stays with the gun.
	local under = boneOf(character, "LowerTorso")
	local chest = GunPose.chest(kind, pitch, since)
	if under and under.motor.Transform then
		chest = GunPose.over(under.motor.Transform, chest)
	end
	waist.motor.Transform = chest
	local torso = hips.CFrame * waist.c0 * waist.motor.Transform * waist.c1:Inverse()
	local middle = (torso * shoulderR.c0.Position + torso * shoulderL.c0.Position) / 2
	local eye = CFrame.lookAt(middle, middle + way, if math.abs(way.Unit.Y) > 0.97 then hips.CFrame.LookVector else Vector3.yAxis)
	local neck = boneOf(character, "Head")
	if neck then
		turn(neck, torso, CFrame.lookAt(Vector3.zero, way) * CFrame.Angles(0, 0, math.rad(if kind ~= "Sidearm" then -6 else 0)))
	end
	local grip = eye * GunPose.held(kind, since)
	if reload < 1 then
		grip *= CFrame.Angles(math.rad(12), 0, math.rad(if kind == "Shotgun" then 25 else -22) * math.sin(math.pi * reload))
	end
	setArm(character, "Right", torso, grip * ItemKinds.hold(right.Size):Inverse(), eye:VectorToWorldSpace(Vector3.new(0.7, -1, 0.3)))
	local slide = GunPose.slide(kind, since, isEmpty, reload)
	if left and left:IsA("BasePart") then
		local at = GunPose.support(kind, info.support, info.run, slide, reload)
		setArm(character, "Left", torso, grip * CFrame.new(at) * GunPose.palm(kind), eye:VectorToWorldSpace(Vector3.new(-0.7, -1, 0.2)))
	end
	local model = modelOf(character, kind)
	if model then
		GunFx.slide(model, kind, slide)
	end
end

-- Only that the magazine is empty. Everybody knows how a gun works, and that it is time
-- to draw it is for them to notice.
local function hintFor(gun: Gunplay.Gun?, kind: Gunplay.Input): string?
	if gun and not isAtWheel() and clips[gun.kind].left <= 0 and not clips[gun.kind].isReloading then
		return if clips[gun.kind].spare <= 0 then "OUT OF AMMO" else `{if kind == "Gamepad" then "X" else "R"}  RELOAD`
	end
	return nil
end

-- There is a gun on the belt and something to shoot at: its slot lights up a little
-- (ItemsHud.luau). No words.
local function isGunWanted(gun: Gunplay.Gun?): boolean
	if gun or #targets == 0 or not isFree() or isPassenger() or not slotOf("Sidearm") then
		return false
	end
	local body = player.Character and (player.Character :: Model):FindFirstChild("HumanoidRootPart")
	for _, target in if body and body:IsA("BasePart") then targets else {} do
		if (target.at - (body :: BasePart).Position).Magnitude < NEAR_ENOUGH then
			return true
		end
	end
	return false
end

local started = false
function Sidearm.start(round: Instance)
	if started then
		return
	end
	started = true
	Pointer.start()
	local remote = round:WaitForChild("Shoot") :: RemoteEvent
	local seen = round:WaitForChild("ShotSeen") :: UnreliableRemoteEvent
	GunSound.start()
	GunFx.start(TAG)
	makeTaps()
	local screen = makeScreen()

	-- INPUT
	local thumb: InputObject? = nil
	local thumbAt = Vector2.zero
	screen.button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			thumb = input
			thumbAt = Vector2.new(input.Position.X, input.Position.Y)
			heldAt = os.clock()
			isHeld, wants = true, true
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			isHeld, wants = true, true
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		-- The thumb that fires can go on aiming.
		if input == thumb then
			local at = Vector2.new(input.Position.X, input.Position.Y)
			drag += at - thumbAt
			thumbAt = at
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == thumb then
			thumb = nil
			isHeld = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == (if isThumbDriving() then Enum.KeyCode.ButtonY else Enum.KeyCode.ButtonR2) then
			isHeld = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.ButtonL2 then
			wantsAim = false
		end
	end)

	-- An empty hand, and something in the air: out it comes. False if there is no
	-- reason to.
	local function drawFirst(): boolean
		local root = player.Character and (player.Character :: Model):FindFirstChild("HumanoidRootPart")
		local drop = ReplicatedStorage:FindFirstChild("ItemsDrop")
		local slot = if isFree() and not isPassenger() and player:GetAttribute("InHand") == nil then slotOf("Rifle") or slotOf("Sidearm") else nil
		if not slot or not drop or not drop:IsA("RemoteEvent") or not root or not root:IsA("BasePart") then
			return false
		end
		for _, target in targets do
			if (target.body.Position - root.Position).Magnitude < NEAR_ENOUGH then
				drop:FireServer(slot)
				return true
			end
		end
		return false
	end

	UserInputService.InputBegan:Connect(function(input, isHandled)
		if input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.ButtonL2 then
			-- Roblox's own camera takes this one as well, so it always counts.
			wantsAim = true
			return
		elseif isHandled then
			return
		end
		-- At the wheel the right trigger is the gas, and Y fires.
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == (if isThumbDriving() then Enum.KeyCode.ButtonY else Enum.KeyCode.ButtonR2) then
			if gunNow() or not drawFirst() then
				isHeld, wants = true, true
			end
		elseif input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonX then
			-- In a car R is the boost, and an empty one loads by itself.
			local gun = if isAtWheel() then nil else gunNow()
			if gun then
				Gunplay.reload(clips[gun.kind], os.clock())
			end
		end
	end)
	UserInputService.TextBoxFocused:Connect(function()
		isTyping = true
	end)
	UserInputService.TextBoxFocusReleased:Connect(function()
		isTyping = false
	end)
	player:GetAttributeChangedSignal("InHand"):Connect(function()
		drawnAt = os.clock()
		isHeld, wants = false, false
		for _, clip in clips do
			Gunplay.stopReload(clip)
		end
		if Gunplay.GUNS[player:GetAttribute("InHand") :: any] then
			GunSound.play("Rack", 0.7)
		end
	end)

	player:GetAttributeChangedSignal("AmmoFills"):Connect(function()
		local isMore = false
		for _, clip in clips do
			isMore = isMore or clip.left + clip.spare < Gunplay.carries(clip.gun)
			Gunplay.fill(clip)
		end
		if isMore then
			GunSound.play("MagIn")
			task.delay(0.25, GunSound.play, "Rack")
		end
	end)

	seen.OnClientEvent:Connect(function(who: Player, to: Vector3, kind: string)
		local gun = Gunplay.GUNS[kind]
		local from = if gun then muzzleOf(who, kind) else nil
		if not from then
			return
		end
		local way = (to - from).Unit
		aims[who] = { way = way, at = os.clock() }
		if gun.cone > 0 then
			for pellet = 1, Gunplay.PELLETS, 2 do
				GunFx.trace(from, from + Gunplay.pellet(way, pellet, random:NextNumber()) * gun.range, true)
			end
		else
			GunFx.trace(from, to)
		end
		GunFx.flash(from, way, kind)
		Foley.at(if kind == "Shotgun" then "ShotgunFar" elseif kind == "Rifle" then "RifleFar" else "SidearmFar", from)
	end)

	-- What is left in it, on the back of the gun itself and nowhere else.
	local number = Instance.new("SurfaceGui")
	number.Name = "GunCounter"
	number.Face = Enum.NormalId.Back
	number.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	number.PixelsPerStud = 500
	number.LightInfluence = 0
	number.ResetOnSpawn = false
	number.Enabled = false
	number.Parent = player:WaitForChild("PlayerGui")
	local digits = Kit.centered(number, 0, 0, 85, 65, 62, Kit.CYAN)

	local lookAt = 0
	local wideView = 70
	local walkPhase, stepAmount, runAmount = 0, 0, 0
	local lastLook = Vector3.new(0, 0, -1)
	local isSlowed = false
	RunService:BindToRenderStep("RogueSidearm", Enum.RenderPriority.Camera.Value + 2, function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local clock = os.clock()
		if clock >= lookAt then
			lookAt = clock + 0.1
			look(camera)
		end
		local gun = gunNow()
		-- What is left besides, on its slot (ItemsHud.luau). Only on this screen.
		for name, clip in clips do
			if player:GetAttribute("Spare" .. name) ~= clip.spare then
				player:SetAttribute("Spare" .. name, clip.spare)
			end
		end
		local kind = inputKind()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = humanoidOf(player)
		local isRiding = isPassenger()
		if not gun then
			drag = Vector2.zero
			if thumb and not screen.button.Visible then
				thumb = nil
				isHeld = false
			end
		end
		local clip = if gun then clips[gun.kind] else nil

		-- AIMING. Not while it is being loaded: both hands are busy.
		-- A thumb has no button for it: holding FIRE does it.
		local wantsNow = if kind == "Touch" then thumb ~= nil and isHeld and clock - heldAt > THUMB_AIM else wantsAim
		local isAiming = gun ~= nil and wantsNow and not isTyping and not isAtWheel() and not (clip and clip.isReloading and not gun.isByShell)
		aim = math.clamp(aim + (if isAiming then dt else -dt) * AIM_SPEED / 1.6, 0, 1)
		local eased = GunPose.smooth(aim)

		-- THE MOUSE
		local isMenu = GuiService.MenuIsOpen == true
		-- Whatever else has the mouse, a gun needs the view to follow it.
		Pointer.look("Gun", gun ~= nil and not isTyping and not isMenu and (not isRiding or isAiming))
		isLocked = Pointer.isLooking()
		local slow = isLocked and aim > 0
		if slow or isSlowed then
			UserInputService.MouseDeltaSensitivity = if slow then 1 - AIM_SLOW * eased else 1
			isSlowed = slow
		end

		-- THE CLIP
		local isFirst = false
		local focus = camera.Focus
		local away = if focus then (camera.CFrame.Position - focus.Position).Magnitude else 10
		if gun and clip then
			-- No button to load it with a thumb, so it does so when nothing is going on.
			if kind == "Touch" and not isHeld and clock - firedAt > QUIET and (#targets == 0 or clip.left <= clip.gun.clip / 2) then
				Gunplay.reload(clip, clock)
			end
			hearReload(clip, Gunplay.refill(clip, clock), clock)
			isFirst = away < 1 and not isRiding
		end

		-- OVER THE SHOULDER. The eye of the shot is where the camera is, so first.
		if player:GetAttribute("InScene") ~= true then
			if aim > 0 and gun then
				camera.FieldOfView = wideView + (gun.view - wideView) * eased
				if away > CLOSE then
					camera.CFrame *= CFrame.new(0.45 * eased, 0.1 * eased, -math.min(away * 0.52, away - CLOSE) * eased)
				end
			else
				wideView = math.clamp(camera.FieldOfView, 60, 90)
			end
		end

		if gun and (isHeld or wants) and not isMenu then
			fire(remote, camera, gun, wants)
		end
		wants = false

		local hint = hintFor(gun, kind)
		if player:GetAttribute("GunHint") ~= hint then
			player:SetAttribute("GunHint", hint) -- shown by HazardHud.luau
		end
		local isWanted = if isGunWanted(gun) then true else nil
		if player:GetAttribute("GunWanted") ~= isWanted then
			player:SetAttribute("GunWanted", isWanted)
		end

		-- THE VIEW: the kick, a sliding thumb, and a slow pull to the target.
		local up, side = Gunplay.settle(recoil, gun or Gunplay.GUNS.Sidearm, dt)
		local isThumbs = isThumbDriving()
		if gun and not isThumbs then
			up -= drag.Y * DRAG
			side += drag.X * DRAG
			drag = Vector2.zero
		end
		local eye, way = sight(camera, kind)
		local last = follow()
		local index = if gun then Gunplay.choose(eye, way, targets :: any, kind, last, helpFor(kind)) else nil
		local target = if index then targets[index] else nil
		if target and gun and (target.at - eye).Magnitude > gun.range then
			target = nil
		end
		aimed = if target then target.model else nil
		if target and isHeld and kind ~= "Mouse" and not isThumbs then
			local want = camera.CFrame:VectorToObjectSpace((target.at - eye).Unit)
			local most = PULL * dt
			up += math.clamp(math.deg(math.asin(math.clamp(want.Y, -1, 1))), -most, most)
			side += math.clamp(math.deg(math.atan2(want.X, -want.Z)), -most, most)
		end
		if math.abs(up) + math.abs(side) > 1e-4 and player:GetAttribute("InScene") ~= true then
			local cf = camera.CFrame
			local pitch = math.deg(math.asin(math.clamp(cf.LookVector.Y, -1, 1)))
			up = math.clamp(up, -75 - pitch, 75 - pitch)
			camera.CFrame = CFrame.new(cf.Position) * CFrame.Angles(0, math.rad(-side), 0) * cf.Rotation * CFrame.Angles(math.rad(up), 0, 0)
		end

		-- The body turns to where it shoots, and walks sideways with the gun up. Only a
		-- run is free of it.
		local velocity = if root and root:IsA("BasePart") and root.AssemblyLinearVelocity then root.AssemblyLinearVelocity * FLAT else Vector3.zero
		local speed = velocity.Magnitude
		local isFiring = clock - firedAt < FIRING
		local isRunning = speed > RUNNING and not isAiming and not isFiring
		local isFacing = gun ~= nil and not isRiding and (isFiring or isAiming or (isLocked and not isRunning))
		player:SetAttribute("Firing", if isFacing then true else nil)
		if gun and not isRiding and (isFacing or isAiming) then
			local old = aims[player]
			aims[player] = { way = if isFiring and old and not isAiming and kind ~= "Mouse" then old.way else camera.CFrame.LookVector, at = clock }
		end
		if isFacing and root and root:IsA("BasePart") then
			local flat = ((aims[player] :: Aim).way) * FLAT
			if flat.Magnitude > 0.05 then
				root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, root.Position + flat), 1 - math.exp(-18 * dt))
			end
		end
		if isAiming and gun and humanoid and not isRiding and kind ~= "Touch" and (humanoid.WalkSpeed or 0) > gun.walk then
			humanoid.WalkSpeed = gun.walk -- View.luau sets its own again next frame
		end

		-- IN FIRST PERSON
		GunView.show(if isFirst and gun then modelOf(character, gun.kind) else nil, character)
		local reload = if clip then Gunplay.reloaded(clip, clock) else 1
		if GunView.isShown() and gun and clip then
			local forward = camera.CFrame.LookVector
			stepAmount += ((if speed > 2 then math.min(1, speed / 14) else 0) - stepAmount) * (1 - math.exp(-8 * dt))
			runAmount += ((if isRunning then 1 else 0) - runAmount) * (1 - math.exp(-9 * dt))
			walkPhase = (walkPhase + dt * speed * 0.55) % (math.pi * 2)
			local swayX = math.atan2(lastLook:Cross(forward).Y, lastLook:Dot(forward))
			local swayY = math.asin(math.clamp(forward.Y, -1, 1)) - math.asin(math.clamp(lastLook.Y, -1, 1))
			lastLook = lastLook:Lerp(forward, 1 - math.exp(-14 * dt)).Unit
			local still = GuiService.ReducedMotionEnabled
			GunView.step(camera, gun.kind, {
				aim = aim,
				since = clock - firedAt,
				draw = math.clamp((clock - drawnAt) / DRAW_SECONDS, 0, 1),
				run = runAmount,
				step = if still then 0 else stepAmount,
				phase = walkPhase,
				swayX = if still then 0 else -swayX,
				swayY = if still then 0 else -swayY,
				reload = reload,
			}, clip.left <= 0)
		else
			lastLook = camera.CFrame.LookVector
		end

		-- THE NUMBER ON IT
		local model = if gun then modelOf(character, gun.kind) else nil
		local counter = GunView.counter() or (model and model:FindFirstChild("Counter"))
		number.Enabled = clip ~= nil and counter ~= nil
		if clip and counter and counter:IsA("BasePart") then
			number.Adornee = counter
			-- The rifle's sits in the foot of its sight, smaller, and as warm as the dot in it.
			local isRifle = clip.gun.kind == "Rifle"
			number.PixelsPerStud = if isRifle then 85 / counter.Size.X else 500

			digits.Size = UDim2.fromOffset(85, if isRifle then 53 else 65)
			digits.TextSize = if isRifle then 48 else 62
			digits.Text = if clip.isReloading and not clip.gun.isByShell then "--" else tostring(clip.left)
			digits.TextColor3 = if clip.left <= LOW and clip.left < clip.gun.clip / 2 then RED elseif isRifle then WARM else Kit.CYAN
		end

		-- THE SCREEN
		local isPointed = kind == "Mouse" and not isLocked and UserInputService.MouseIconEnabled
		screen.gui.Enabled = gun ~= nil and not isMenu
		screen.button.Visible = gun ~= nil and kind == "Touch"
		screen.button.Position = if isThumbs then UDim2.new(1, -86, 1, -206) elseif math.min(camera.ViewportSize.X, camera.ViewportSize.Y) > 500 then UDim2.new(1, -230, 1, -150) else UDim2.new(1, -138, 1, -120)
		screen.button.BackgroundTransparency = if isHeld then 0 else 0.25
		if gun and clip then
			-- A layer with DeviceSafeInsets is as big as the camera's picture, so a
			-- place in one is the same place in the other.
			local view = camera.ViewportSize
			local centre = if isPointed then UserInputService:GetMouseLocation() else view / 2
			screen.centre.Position = UDim2.fromOffset(centre.X, centre.Y)
			-- The ticks show how far off a shot may go. Aimed there is only the dot, and
			-- down the sights not even that.
			local pixels = view.Y / 2 / math.tan(math.rad(camera.FieldOfView / 2))
			local spread = if gun.cone > 0 then math.tan(math.rad(gun.cone * 0.8)) * pixels else 6 + math.tan(math.rad(recoil.bloom)) * pixels * 0.6
			local faint = math.clamp((if gun.cone > 0 then 0.35 else 0.3) + eased * (if gun.cone > 0 then 0.3 else 0.7), 0, 1)
			if isRunning then
				faint = 1
			end
			for i, tick in screen.ticks do
				local way2 = if i == 1 then Vector2.new(-1, 0) elseif i == 2 then Vector2.new(1, 0) elseif i == 3 then Vector2.new(0, -1) else Vector2.new(0, 1)
				tick.Position = UDim2.fromOffset(way2.X * spread, way2.Y * spread)
				tick.BackgroundTransparency = faint
				tick.BackgroundColor3 = if target then RED else Kit.WHITE
			end
			screen.dot.BackgroundTransparency = if isFirst then 1 elseif isRunning then 0.6 else 0.1
			screen.dot.BackgroundColor3 = if target then RED else Kit.WHITE
			local age = clock - markAt
			local length = if markKind == "Down" then 0.42 else 0.17
			for i, mark in screen.marks do
				local turn = math.rad(45 + i * 90)
				local out = (if markKind == "Down" then 15 else 10) + 7 * math.max(0, 1 - age / 0.07)
				mark.Position = UDim2.fromOffset(math.sin(turn) * out, -math.cos(turn) * out)
				mark.Size = UDim2.fromOffset(2, if markKind == "Hit" then 8 else 12)
				mark.BackgroundColor3 = if markKind == "Down" then RED elseif markKind == "Weak" then AMBER else Kit.WHITE
				mark.BackgroundTransparency = math.clamp(age / length, 0, 1)
			end
			screen.reload.Visible = clip.isReloading
			screen.reloadFill.Size = UDim2.fromScale(if clip.gun.isByShell then (clip.left + reload) / clip.gun.clip else reload, 1)
			-- Whoever is helped onto a target sees which one. A mouse does its own aiming.
			local spot = if target and kind ~= "Mouse" then camera:WorldToViewportPoint(target.at) else nil
			screen.bracket.Visible = spot ~= nil and spot.Z > 0
			-- Thumbs that drive do not aim at the middle: the marks are where it shoots.
			screen.centre.Visible = not isThumbs or screen.bracket.Visible
			if isThumbs and spot and spot.Z > 0 then
				screen.centre.Position = UDim2.fromOffset(spot.X, spot.Y)
			end
			if target and spot and spot.Z > 0 then
				local wide = math.clamp(target.radius / spot.Z * pixels * 1.5, 30, 150)
				screen.bracket.Position = UDim2.fromOffset(spot.X, spot.Y)
				screen.bracket.Size = UDim2.fromOffset(wide, wide)
			end
		end

		-- Down, and it was yours.
		for model2, at in pending do
			if model2:GetAttribute("Hits") == 2 then
				pending[model2] = nil
				showMark("Down")
				GunSound.play("Down")
				tap(tapBig)
			elseif clock - at > 0.6 or model2.Parent == nil then
				pending[model2] = nil
			end
		end
		GunFx.step(dt)
	end)

	BodyOrder.add(BodyOrder.GUN, function()
		local clock = os.clock()
		for _, other in Players:GetPlayers() do
			local kind = other:GetAttribute("Drawn")
			local character = other.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local human = humanoidOf(other)
			if human and human.Health <= 0 then
				continue -- the arms let go with the rest (Fallen.luau)
			elseif Knockdown.since(character) then
				continue
			end
			if type(kind) ~= "string" or not Gunplay.GUNS[kind] or not root or not root:IsA("BasePart") then
				continue
			end
			local mine = aims[other]
			local age = if mine then clock - mine.at else 10
			local isUp = age < 1.2
			-- Ready but low when nothing has been fired for a moment.
			local way = if mine and isUp then mine.way else (root.CFrame.LookVector + Vector3.new(0, -0.75, 0)).Unit
			local clip = if other == player then clips[kind] else nil
			local since = if other == player then clock - firedAt elseif mine then age else 10
			holdGun(other, kind, way, since, if clip then Gunplay.reloaded(clip, clock) else 1, clip ~= nil and clip.left <= 0)
		end
	end)
	Players.PlayerRemoving:Connect(function(other: Player)
		aims[other] = nil
	end)
end

return Sidearm
