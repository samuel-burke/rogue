--!strict
-- Firing the sidearm, from this side. All of it happens on the frame of the
-- press: the kick, the flash, the line, the mark on what was hit. The server
-- (server/Sidearm.luau) hears about it and has the last word on what counts.
-- The numbers are in shared/Gunplay.luau.
--
--   touch     FIRE under the right thumb. Hold it to go on firing, and slide the
--             thumb to go on aiming. A target near the middle is helped most
--   gamepad   the right trigger, with a little help
--   mouse     where it points, with next to none
--
-- It is there only while something can be shot (the tag Shootable).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Foley = require(script.Parent.Foley)
local Loads = require(script.Parent.Loads)
local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local Kit = require(script.Parent.ScreenKit)
local Mix = require(script.Parent.Mix)

type Target = { model: Model, body: BasePart, at: Vector3, radius: number }

-- Soft, silenced shots (Creator Store). Quiet: they come six to the second.
local SHOTS = { 138728682241099, 83499239189264, 128372311890958 }
local SHOT_VOLUME = 0.16
-- Robot Debris Metal Parts Target Drone 2, the same as the drone's own, cut short
-- and high: the answer to a hit.
local HIT, HIT_VOLUME, HIT_CUT = 9118201324, 0.22, 0.12
local FIRING = 0.7 -- the body faces the aim for this long after a shot
local DRAG = 0.32 -- degrees of view for each pixel of a sliding thumb
local PULL = 26 -- degrees a second at most, that a held trigger turns to its target
local TRACER_SPEED = 900
local RED = Color3.fromRGB(255, 64, 44)

local player = Players.LocalPlayer
local Sidearm = {}

local recoil = Gunplay.newRecoil()
local clip = Gunplay.newClip()
local random = Random.new()
local targets: { Target } = {}
local aimed: Model? = nil
local firedAt = -10
local isHeld = false
local wants = false -- pressed since the last frame, even if it is let go by now
local drag = Vector2.zero
local aims: { [Player]: { way: Vector3, at: number } } = {} -- where each one's arm points
local pending: { [Model]: number } = {} -- hit a moment ago by this player

local function inputKind(): Gunplay.Input
	local preferred = UserInputService.PreferredInput
	return if preferred == Enum.PreferredInput.Touch then "Touch" elseif preferred == Enum.PreferredInput.Gamepad then "Gamepad" else "Mouse"
end

local function canFire(): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or (humanoid.SeatPart and humanoid.SeatPart:IsA("VehicleSeat")) then
		return false
	end
	for _, name in { "InPanel", "InScene", "InMenu", "Tool", "Burden", "HeldSince" } do
		if player:GetAttribute(name) then
			return false
		end
	end
	return #targets > 0
end

-- Only what is near enough: a drone after the car on the far road gives nobody
-- at the base a gun.
local SEEN_FROM = Gunplay.RANGE + 20

local function look(camera: Camera)
	table.clear(targets)
	for _, model in CollectionService:GetTagged("Shootable") do
		local body = if model:IsA("Model") then model:FindFirstChild("Body") else nil
		if body and body:IsA("BasePart") and model:GetAttribute("Hits") ~= 2 and (body.Position - camera.CFrame.Position).Magnitude < SEEN_FROM then
			table.insert(targets, { model = model :: Model, body = body, at = body.Position, radius = math.max(body.Size.X, body.Size.Z) * 0.8 })
		end
	end
end

-- Where the shot starts and where it points, before any help.
local function sight(camera: Camera, kind: Gunplay.Input): (Vector3, Vector3)
	if kind == "Mouse" and UserInputService.MouseIconEnabled then
		local at = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(at.X, at.Y)
		return ray.Origin, ray.Direction
	end
	return camera.CFrame.Position, camera.CFrame.LookVector
end

-- WHAT IT LOOKS AND SOUNDS LIKE ------------------------------------------------------

local shotPlayers: { AudioPlayer } = {}
local hitPlayer: AudioPlayer
local shotTurn, hitTurn = 0, 0

local function makeSounds()
	local folder = Instance.new("Folder")
	folder.Name = "SidearmSounds"
	folder.Parent = SoundService
	local function voice(id: number, bus: "Effect" | "Small"): AudioPlayer
		local p = Instance.new("AudioPlayer")
		task.spawn(Loads.set, p, `rbxassetid://{id}`)
		p.Parent = folder
		local w = Instance.new("Wire")
		w.SourceInstance = p
		w.TargetInstance = Mix.bus(bus)
		w.Parent = p
		return p
	end
	-- Two of each, so a shot never cuts off the one before.
	for _ = 1, 2 do
		for _, id in SHOTS do
			table.insert(shotPlayers, voice(id, "Effect"))
		end
	end
	hitPlayer = voice(HIT, "Small")
end

local function playShot(share: number)
	shotTurn = shotTurn % #shotPlayers + 1
	local p = shotPlayers[shotTurn]
	p.Volume = SHOT_VOLUME * share
	p.PlaybackSpeed = 0.95 + math.random() * 0.1
	p.TimePosition = 0
	p:Play()
end

local function playHit(health: number)
	hitTurn += 1
	local turn = hitTurn
	hitPlayer.Volume = HIT_VOLUME
	hitPlayer.PlaybackSpeed = 1.5 * Gunplay.pitch(health)
	hitPlayer.TimePosition = 0
	hitPlayer:Play()
	task.delay(HIT_CUT, function()
		if hitTurn == turn then
			hitPlayer:Stop()
		end
	end)
end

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

local function muzzleOf(character: Model?): Vector3?
	local gun = character and character:FindFirstChild("Sidearm")
	local muzzle = gun and gun:FindFirstChild("Tip", true)
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	local hand = character and character:FindFirstChild("RightHand")
	return if hand and hand:IsA("BasePart") then hand.Position else nil
end

local flash: Part
local function makeFlash()
	flash = Instance.new("Part")
	flash.Name = "MuzzleFlash"
	flash.Shape = Enum.PartType.Ball
	flash.Size = Vector3.one * 0.55
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.fromRGB(255, 226, 170)
	flash.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 130)
	light.Range = 14
	light.Brightness = 0
	light.Shadows = false
	light.Parent = flash
	flash.Parent = Workspace
end

local flashUntil = 0
local function showFlash(at: Vector3)
	flash.CFrame = CFrame.new(at)
	flash.Size = Vector3.one * (0.4 + math.random() * 0.35)
	flash.Transparency = 0.1;
	(flash:FindFirstChildOfClass("PointLight") :: PointLight).Brightness = 4
	flashUntil = os.clock() + 0.045
end

-- One bright dash that flies there.
type Tracer = { part: Part, from: Vector3, way: Vector3, far: number, ran: number }
local tracers: { Tracer } = {}
local spare: { Part } = {}
local function trace(from: Vector3, to: Vector3)
	local far = (to - from).Magnitude
	if far < 4 or #tracers > 24 then
		return
	end
	local p = table.remove(spare)
	if not p then
		p = Instance.new("Part")
		p.Name = "Tracer"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(255, 214, 140)
		p.Size = Vector3.new(0.09, 0.09, 7)
		p.Parent = Workspace
	end
	(p :: Part).Transparency = 0.15
	table.insert(tracers, { part = p :: Part, from = from, way = (to - from).Unit, far = far, ran = 0 })
end

local function sparksAt(at: Vector3, isHit: boolean)
	local spot = Instance.new("Attachment")
	spot.WorldPosition = at
	spot.Parent = Workspace.Terrain
	Debris:AddItem(spot, 1)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Enabled = false
	e.Lifetime = NumberRange.new(0.15, 0.45)
	e.Speed = NumberRange.new(10, 26)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -50, 0)
	e.Size = NumberSequence.new(if isHit then 0.5 else 0.25, 0)
	e.LightEmission = 1
	e.Color = ColorSequence.new(Color3.fromRGB(255, 220, 150), Color3.fromRGB(255, 120, 50))
	e.Parent = spot
	e:Emit(if isHit then 14 else 5)
end

-- THE SCREEN -------------------------------------------------------------------------

type Screen = {
	gui: ScreenGui,
	centre: Frame,
	ticks: { Frame },
	marks: { Frame },
	bracket: Frame,
	corners: { Frame },
	health: Frame,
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
	local ticks = {}
	for index = 1, 4 do
		local tick = Kit.frame(centre, 0, 0, if index <= 2 then 8 else 2, if index <= 2 then 2 else 8, Kit.WHITE, 0.15)
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		Kit.stroke(tick, Kit.INK, 0.6, 1)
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
	local back = Kit.frame(bracket, 0, 0, 0, 3, Kit.INK, 0.35)
	back.Position = UDim2.new(0, 0, 1, 5)
	back.Size = UDim2.new(1, 0, 0, 3)
	local health = Kit.frame(back, 0, 0, 0, 0, RED)
	health.Size = UDim2.fromScale(1, 1)
	local reload = Kit.frame(centre, 0, 26, 54, 4, Kit.INK, 0.35)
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
		gui = gui, centre = centre, ticks = ticks, marks = marks, bracket = bracket, corners = corners, health = health,
		reload = reload, reloadFill = reloadFill, button = button, thumbs = thumbs,
	}
end

local markAt, markBig = -10, false
local function showMark(isBig: boolean)
	markAt, markBig = os.clock(), isBig
end

-- FIRING -------------------------------------------------------------------------------

local wall = RaycastParams.new()
wall.FilterType = Enum.RaycastFilterType.Exclude

local function fire(remote: RemoteEvent, camera: Camera)
	local clock = os.clock()
	if not Gunplay.shoot(clip, clock) then
		return
	end
	local kind = inputKind()
	local eye, way = sight(camera, kind)
	local list, last = {}, nil
	for index, target in targets do
		target.at = target.body.Position
		table.insert(list, { at = target.at, radius = target.radius })
		if target.model == aimed then
			last = index
		end
	end
	local index = Gunplay.choose(eye, way, list, kind, last)
	local target = if index then targets[index] else nil
	-- With a target it goes there, and only a long burst misses it.
	local off = Gunplay.kick(recoil, if GuiService.ReducedMotionEnabled then 0.35 else 1)
	local straight = if target then target.at - eye else way
	local shot = Gunplay.spread(straight, off, random:NextNumber(), random:NextNumber())

	local ignore: { Instance } = { player.Character :: Model, flash }
	for _, other in targets do
		table.insert(ignore, other.model)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local ends = eye + shot * Gunplay.RANGE
	-- The server's rule: only walls, roofs and floors stop it.
	local blocked: RaycastResult? = nil
	for _ = 1, 6 do
		wall.FilterDescendantsInstances = ignore
		blocked = Workspace:Raycast(eye, shot * Gunplay.RANGE, wall)
		if not blocked or not blocked.Instance:IsA("BasePart") or Gunplay.isWall(blocked.Instance.Size, if blocked.Instance:GetAttribute("Modelled") then 0 else blocked.Instance.Transparency) then
			break
		end
		table.insert(ignore, blocked.Instance)
		blocked = nil
	end
	if blocked then
		ends = blocked.Position
	end
	local isHit = false
	if target then
		local along = (target.at - eye):Dot(shot)
		local miss = (eye + shot * along - target.at).Magnitude
		if miss <= target.radius + 0.6 and (not blocked or blocked.Distance > along - target.radius) then
			isHit = true
			ends = target.at
		end
	end

	firedAt = clock
	aims[player] = { way = shot, at = clock }
	remote:FireServer(eye, shot, if isHit and target then target.model else nil)

	-- Everything you feel, now.
	local muzzle = muzzleOf(player.Character) or eye + shot * 3
	showFlash(muzzle)
	trace(muzzle, ends)
	playShot(1)
	tap(tapSmall)
	if isHit and target then
		pending[target.model] = clock
		sparksAt(ends, true)
		playHit((target.model:GetAttribute("Health") or 1) :: number)
		showMark(false)
	elseif blocked then
		sparksAt(ends, false)
	end
	if clip.isReloading then
		local root = player.Character and (player.Character :: Model):FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			Foley.at("FusePull", root.Position, 0.35)
		end
	end
end

-- The arm points where the shot went. A joint is written after Roblox's own
-- animations and after client/Moves.luau.
local function pointArm(character: Model, way: Vector3, up: number)
	local function set(name: string, turn: (motor: any, from: BasePart) -> CFrame)
		local limb = character:FindFirstChild(name)
		local motor: any = limb and (limb:FindFirstChildOfClass("Motor6D") or limb:FindFirstChildOfClass("AnimationConstraint"))
		local from = motor and (if motor:IsA("Motor6D") then motor.Part0 else motor.Attachment0 and motor.Attachment0.Parent)
		if motor and from and from:IsA("BasePart") then
			motor.Transform = turn(motor, from)
		end
	end
	set("RightUpperArm", function(motor, from)
		local c0: CFrame = if motor:IsA("Motor6D") then motor.C0 else motor.Attachment0.CFrame
		local goal = CFrame.lookAt(Vector3.zero, way) * CFrame.Angles(math.rad(90 + up), 0, 0)
		return (from.CFrame.Rotation * c0.Rotation):Inverse() * goal
	end)
	set("RightLowerArm", function()
		return CFrame.identity
	end)
	set("RightHand", function()
		return CFrame.identity
	end)
end

local started = false
function Sidearm.start(round: Instance)
	if started then
		return
	end
	started = true
	local remote = round:WaitForChild("Shoot") :: RemoteEvent
	local seen = round:WaitForChild("ShotSeen") :: UnreliableRemoteEvent
	makeSounds()
	makeTaps()
	makeFlash()
	local screen = makeScreen()

	-- INPUT
	local thumb: InputObject? = nil
	local thumbAt = Vector2.zero
	screen.button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			thumb = input
			thumbAt = Vector2.new(input.Position.X, input.Position.Y)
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
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			isHeld = false
		end
	end)
	UserInputService.InputBegan:Connect(function(input, isHandled)
		if isHandled then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			isHeld, wants = true, true
		elseif input.KeyCode == Enum.KeyCode.R and canFire() then
			Gunplay.reload(clip, os.clock())
		end
	end)

	seen.OnClientEvent:Connect(function(who: Player, to: Vector3)
		local character = who.Character
		local from = muzzleOf(character)
		if not from then
			return
		end
		aims[who] = { way = (to - from).Unit, at = os.clock() }
		trace(from, to)
		local camera = Workspace.CurrentCamera
		local far = if camera then (camera.CFrame.Position - from).Magnitude else 100
		if far < 90 then
			playShot(0.5 * (1 - far / 90))
		end
	end)

	local lookAt = 0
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
		local can = canFire()
		local kind = inputKind()
		if not can then
			drag = Vector2.zero
			if thumb and not screen.button.Visible then
				thumb = nil
				isHeld = false
			end
		end
		if Gunplay.refill(clip, clock) then
			local root = player.Character and (player.Character :: Model):FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and can then
				Foley.at("FusePull", root.Position, 0.5)
			end
		end
		if can and (isHeld or wants) then
			fire(remote, camera)
		end
		wants = false
		local shown = if can then true else nil
		if player:GetAttribute("CanShoot") ~= shown then
			player:SetAttribute("CanShoot", shown) -- for the hint (HazardHud.luau)
		end
		player:SetAttribute("Firing", if clock - firedAt < FIRING and can then true else nil)

		-- THE VIEW: the kick, a sliding thumb, and a slow pull to the target.
		local up, side = Gunplay.settle(recoil, dt)
		if can then
			up -= drag.Y * DRAG
			side += drag.X * DRAG
			drag = Vector2.zero
		end
		local eye, way = sight(camera, kind)
		local list, last = {}, nil
		for index, target in targets do
			target.at = target.body.Position
			table.insert(list, { at = target.at, radius = target.radius })
			if target.model == aimed then
				last = index
			end
		end
		local index = if can then Gunplay.choose(eye, way, list, kind, last) else nil
		local target = if index then targets[index] else nil
		aimed = if target then target.model else nil
		if target and isHeld and kind ~= "Mouse" then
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

		-- The body turns to where it shoots.
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local mine = aims[player]
		if mine and clock - firedAt < FIRING and can and root and root:IsA("BasePart") and humanoid and not humanoid.SeatPart then
			local flat = mine.way * Vector3.new(1, 0, 1)
			if flat.Magnitude > 0.05 then
				root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, root.Position + flat), 1 - math.exp(-18 * dt))
			end
		end

		-- THE SCREEN
		screen.gui.Enabled = can
		screen.button.Visible = can and kind == "Touch"
		screen.button.Position = if math.min(camera.ViewportSize.X, camera.ViewportSize.Y) > 500 then UDim2.new(1, -230, 1, -150) else UDim2.new(1, -138, 1, -120)
		screen.button.BackgroundTransparency = if isHeld then 0 else 0.25
		if can then
			-- A layer with DeviceSafeInsets is as big as the camera's picture, so a
			-- place in one is the same place in the other.
			local view = camera.ViewportSize
			local centre = if kind == "Mouse" and UserInputService.MouseIconEnabled then UserInputService:GetMouseLocation() else view / 2
			screen.centre.Position = UDim2.fromOffset(centre.X, centre.Y)
			local gap = 8 + recoil.bloom * 7
			for i, tick in screen.ticks do
				local way2 = if i == 1 then Vector2.new(-1, 0) elseif i == 2 then Vector2.new(1, 0) elseif i == 3 then Vector2.new(0, -1) else Vector2.new(0, 1)
				tick.Position = UDim2.fromOffset(way2.X * gap, way2.Y * gap)
				tick.BackgroundColor3 = if target then RED else Kit.WHITE
			end
			local age = clock - markAt
			local length = if markBig then 0.4 else 0.16
			for i, mark in screen.marks do
				local turn = math.rad(45 + i * 90)
				local out = (if markBig then 17 else 12) + 6 * math.max(0, 1 - age / 0.06)
				mark.Position = UDim2.fromOffset(math.sin(turn) * out, -math.cos(turn) * out)
				mark.BackgroundColor3 = if markBig then RED else Kit.WHITE
				mark.BackgroundTransparency = math.clamp(age / length, 0, 1)
			end
			screen.reload.Visible = clip.isReloading
			screen.reloadFill.Size = UDim2.fromScale(1 - math.clamp((clip.readyAt - clock) / Gunplay.RELOAD_SECONDS, 0, 1), 1)
			local spot = if target then camera:WorldToViewportPoint(target.at) else nil
			screen.bracket.Visible = spot ~= nil and spot.Z > 0
			if target and spot and spot.Z > 0 then
				local pixels = target.radius / spot.Z * view.Y / math.tan(math.rad(camera.FieldOfView / 2))
				local wide = math.clamp(pixels * 1.5, 30, 150)
				screen.bracket.Position = UDim2.fromOffset(spot.X, spot.Y)
				screen.bracket.Size = UDim2.fromOffset(wide, wide)
				screen.health.Size = UDim2.fromScale((target.model:GetAttribute("Health") or 1) :: number, 1)
			end
		end

		-- Down, and it was yours.
		for model, at in pending do
			if model:GetAttribute("Hits") == 2 then
				pending[model] = nil
				showMark(true)
				tap(tapBig)
			elseif clock - at > 0.6 or model.Parent == nil then
				pending[model] = nil
			end
		end

		-- FLASH AND LINES
		if flash.Transparency < 1 and clock > flashUntil then
			flash.Transparency = 1;
			(flash:FindFirstChildOfClass("PointLight") :: PointLight).Brightness = 0
		end
		for i = #tracers, 1, -1 do
			local t = tracers[i]
			t.ran += TRACER_SPEED * dt
			if t.ran >= t.far then
				t.part.Transparency = 1
				table.insert(spare, t.part)
				table.remove(tracers, i)
			else
				local at = t.from + t.way * t.ran
				t.part.CFrame = CFrame.lookAt(at, at + t.way)
			end
		end
	end)

	RunService.PreSimulation:Connect(function()
		local clock = os.clock()
		for _, other in Players:GetPlayers() do
			local character = other.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not character or not root or not root:IsA("BasePart") or not other:GetAttribute("Drawn") then
				continue
			end
			local aim = aims[other]
			local age = if aim then clock - aim.at else 10
			local isUp = age < 1.2
			-- Ready but low when nothing has been fired for a moment.
			local way = if aim and isUp then aim.way else (root.CFrame.LookVector + Vector3.new(0, -0.9, 0)).Unit
			pointArm(character, way, if age < 0.12 then 14 * (1 - age / 0.12) else 0)
		end
	end)
	Players.PlayerRemoving:Connect(function(other: Player)
		aims[other] = nil
	end)
end

return Sidearm
