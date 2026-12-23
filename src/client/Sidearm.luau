--!strict
-- Shooting (server/Sidearm.luau): aiming, the shot, and what it looks like.
-- On a phone it is one button to hold, and it takes the nearest thing in view.
--
-- Also what a drone is doing to a console, on a bar over the drone.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local Kit = require(script.Parent.ScreenKit)

local GAP = 0.21
local REACH = 125
local WALL = 7 -- as in server/Sidearm.luau
local HOLD_AIM = 0.7 -- the arm stays up this long after a shot
-- How far off the aim still finds it, as a share of the screen's height.
local HELP = { mouse = 0.075, pad = 0.2, touch = 1.2 }
local AIM = "rbxassetid://507768375" -- Roblox's own arm straight out
-- Audioscape, silenced pistol 1 to 3: a soft shot, as there are many of them.
local SHOTS = { 138728682241099, 83499239189264, 128372311890958 }
local SHOT_VOLUME = 0.16
local OTHERS_SHARE = 0.5
local TRACER = Color3.fromRGB(255, 214, 140)
local RED = Color3.fromRGB(255, 60, 44)

local player = Players.LocalPlayer
local Sidearm = {}

local function layer(name: string, order: number, insets: Enum.ScreenInsets): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = insets
	gui.DisplayOrder = order
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

-- SOUND ---------------------------------------------------------------------------

local voices: { AudioPlayer } = {}
local fader: AudioFader
local turn = 0
local function makeSound()
	local folder = Instance.new("Folder")
	folder.Name = "SidearmSounds"
	folder.Parent = SoundService
	fader = Instance.new("AudioFader")
	fader.Parent = folder
	local out = Instance.new("AudioDeviceOutput")
	out.Parent = folder
	local function wire(from: Instance, to: Instance)
		local w = Instance.new("Wire")
		w.SourceInstance, w.TargetInstance = from, to
		w.Parent = to
	end
	wire(fader, out)
	for index = 1, 6 do
		local p = Instance.new("AudioPlayer")
		p.Asset = `rbxassetid://{SHOTS[(index - 1) % #SHOTS + 1]}`
		p.Parent = folder
		wire(p, fader)
		table.insert(voices, p)
	end
end
local function bang(share: number)
	turn = turn % #voices + 1
	local p = voices[turn]
	p.Volume = SHOT_VOLUME * share
	p.PlaybackSpeed = 0.95 + math.random() * 0.1
	p.TimePosition = 0
	p:Play()
end

-- WHAT A SHOT LOOKS LIKE ------------------------------------------------------------

local effects: Folder
local function glow(size: Vector3, at: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.CFrame = at
	p.Parent = effects
	return p
end

local function tipOf(character: Model?): Vector3?
	local gun = character and character:FindFirstChild("Sidearm")
	local tip = gun and gun:FindFirstChild("Tip", true)
	return if tip and tip:IsA("Attachment") then tip.WorldPosition else nil
end

local function draw(from: Vector3, to: Vector3, isHit: boolean)
	local way = to - from
	if way.Magnitude < 1 then
		return
	end
	local line = glow(Vector3.new(0.07, 0.07, way.Magnitude), CFrame.lookAt(from + way / 2, to), TRACER)
	TweenService:Create(line, TweenInfo.new(0.09), { Transparency = 1, Size = Vector3.new(0.01, 0.01, way.Magnitude) }):Play()
	local flash = glow(Vector3.new(0.5, 0.5, 0.7), CFrame.lookAt(from, to) * CFrame.Angles(0, 0, math.random() * 3), TRACER)
	local light = Instance.new("PointLight")
	light.Color = TRACER
	light.Range = 10
	light.Brightness = 2.5
	light.Shadows = false
	light.Parent = flash
	task.delay(0.045, function()
		flash:Destroy()
	end)
	task.delay(0.1, function()
		line:Destroy()
	end)
	if isHit then
		local spot = glow(Vector3.one * 0.3, CFrame.new(to), TRACER)
		spot.Transparency = 1
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparks.Enabled = false
		sparks.Lifetime = NumberRange.new(0.15, 0.45)
		sparks.Speed = NumberRange.new(9, 22)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Acceleration = Vector3.new(0, -40, 0)
		sparks.Size = NumberSequence.new(0.3, 0)
		sparks.LightEmission = 1
		sparks.Color = ColorSequence.new(TRACER)
		sparks.Parent = spot
		sparks:Emit(14)
		task.delay(0.6, function()
			spot:Destroy()
		end)
	end
end

-- STARTING ------------------------------------------------------------------------

local started = false
function Sidearm.start(shared: Instance)
	if started then
		return
	end
	started = true
	local shoot = shared:WaitForChild("Shoot") :: RemoteEvent
	local seen = shared:WaitForChild("ShotSeen") :: UnreliableRemoteEvent
	effects = Instance.new("Folder")
	effects.Name = "Shots"
	effects.Parent = Workspace
	makeSound()

	-- The one it would hit, in brackets.
	local over = layer("SidearmAim", 6, Enum.ScreenInsets.DeviceSafeInsets)
	local mark = Kit.frame(over, 0, 0, 54, 54, Kit.INK, 1)
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	mark.Visible = false
	for _, x in { 0, 1 } do
		for _, y in { 0, 1 } do
			for _, size in { UDim2.fromOffset(14, 3), UDim2.fromOffset(3, 14) } do
				local bit = Kit.frame(mark, 0, 0, 0, 0, RED)
				bit.Size = size
				bit.AnchorPoint = Vector2.new(x, y)
				bit.Position = UDim2.fromScale(x, y)
			end
		end
	end
	local dot = Kit.frame(over, 0, 0, 5, 5, Kit.WHITE, 0.1)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	round(dot, 3)
	Kit.stroke(dot, Kit.INK, 0.4)
	dot.Visible = false

	local hands = layer("SidearmHands", 8, Enum.ScreenInsets.DeviceSafeInsets)
	local button = Instance.new("TextButton")
	button.Name = "Fire"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Size = UDim2.fromOffset(84, 84)
	button.BackgroundColor3 = Color3.fromRGB(190, 48, 32)
	button.BackgroundTransparency = 0.2
	button.TextColor3 = Kit.WHITE
	button.TextSize = 19
	button.FontFace = Kit.BOLD
	button.Text = "FIRE"
	button.Visible = false
	round(button, 42)
	Kit.stroke(button, Kit.WHITE, 0.4, 2)
	button.Parent = hands

	local isDown = false
	local firedAt = -10
	local aimedAt: Vector3? = nil
	local track: AnimationTrack? = nil
	local trackFor: Humanoid? = nil

	local function body(): (BasePart?, Humanoid?)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			return root, humanoid
		end
		return nil, nil
	end
	local function isAble(): boolean
		return player:GetAttribute("Armed") == true
			and player:GetAttribute("InPanel") ~= true
			and player:GetAttribute("InScene") ~= true
			and player:GetAttribute("InMenu") ~= true
	end

	-- Where it points on the screen, and how much help it gets.
	local function aim(camera: Camera): (Vector2, number)
		local preferred = UserInputService.PreferredInput
		if preferred == Enum.PreferredInput.Touch then
			return camera.ViewportSize / 2, HELP.touch
		elseif preferred == Enum.PreferredInput.Gamepad then
			return camera.ViewportSize / 2, HELP.pad
		end
		return UserInputService:GetMouseLocation(), HELP.mouse
	end
	-- The server's rule (server/Sidearm.luau): a large solid thing stops a shot.
	local clearAt: { [Instance]: { at: number, isClear: boolean } } = setmetatable({}, { __mode = "k" }) :: any
	local function isClear(item: Instance, core: BasePart, root: BasePart): boolean
		local last = clearAt[item]
		if last and os.clock() - last.at < 0.12 then
			return last.isClear
		end
		local from = root.Position + Vector3.new(0, 1.8, 0)
		local rule = RaycastParams.new()
		local ignore: { Instance } = { item, effects }
		for _, other in Players:GetPlayers() do
			if other.Character then
				table.insert(ignore, other.Character)
			end
		end
		local result = true
		for _ = 1, 6 do
			rule.FilterDescendantsInstances = ignore
			local hit = Workspace:Raycast(from, core.Position - from, rule)
			if not hit then
				break
			end
			local part = hit.Instance
			local size = if part:IsA("Terrain") then Vector3.one * 100 else part.Size
			local sides = { size.X, size.Y, size.Z }
			table.sort(sides)
			if sides[2] > WALL and part.Transparency < 0.9 then
				result = false
				break
			end
			table.insert(ignore, part)
		end
		clearAt[item] = { at = os.clock(), isClear = result }
		return result
	end
	local function find(camera: Camera, root: BasePart): (Model?, BasePart?)
		local from, help = aim(camera)
		local best: Model?, bestBody: BasePart? = nil, nil
		local nearest = help * camera.ViewportSize.Y
		for _, item in CollectionService:GetTagged("Shootable") do
			local core = item:FindFirstChild("Body")
			if not core or not core:IsA("BasePart") or (core.Position - root.Position).Magnitude > REACH then
				continue
			end
			local at, isSeen = camera:WorldToViewportPoint(core.Position)
			if not isSeen then
				continue
			end
			-- Close up it is bigger than the help is.
			local size = 70 / math.max(at.Z, 5) * camera.ViewportSize.Y / 60
			local off = math.max(0, (Vector2.new(at.X, at.Y) - from).Magnitude - size)
			if off < nearest and isClear(item, core, root) then
				best, bestBody, nearest = item :: Model, core, off
			end
		end
		return best, bestBody
	end

	local function fire(camera: Camera, root: BasePart, humanoid: Humanoid, target: Model?, core: BasePart?)
		firedAt = os.clock()
		local to: Vector3
		if core then
			to = core.Position
		else
			local at = aim(camera)
			local line = camera:ViewportPointToRay(at.X, at.Y)
			local rule = RaycastParams.new()
			rule.FilterDescendantsInstances = { player.Character :: Instance, effects }
			local hit = Workspace:Raycast(line.Origin, line.Direction * REACH, rule)
			to = if hit then hit.Position else line.Origin + line.Direction * REACH
		end
		aimedAt = to
		if trackFor ~= humanoid then
			trackFor = humanoid
			local animator = humanoid:FindFirstChildOfClass("Animator")
			local animation = Instance.new("Animation")
			animation.AnimationId = AIM
			track = if animator then animator:LoadAnimation(animation) else nil
			if track then
				track.Priority = Enum.AnimationPriority.Action2
				track.Looped = true
			end
		end
		if track and not track.IsPlaying then
			track:Play(0.06)
		end
		shoot:FireServer(target, to)
		bang(1)
		Cinema.kick(-0.7)
		draw(tipOf(player.Character) or root.Position + Vector3.new(0, 1, 0) + root.CFrame.LookVector * 2, to, core ~= nil)
	end

	local function isAct(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2
	end
	UserInputService.InputBegan:Connect(function(input, isHandled)
		if isAct(input) and not isHandled then
			isDown = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if isAct(input) then
			isDown = false
		end
	end)
	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
	end
	button.InputBegan:Connect(function(input)
		if isPress(input) then
			isDown = true
		end
	end)
	button.InputEnded:Connect(function(input)
		if isPress(input) then
			isDown = false
		end
	end)

	seen.OnClientEvent:Connect(function(other: Player?, to: Vector3, isHit: boolean)
		if not other then
			return -- they have just left
		end
		local from = tipOf(other.Character)
		local root = body()
		if from then
			draw(from, to, isHit)
			if root and (root.Position - from).Magnitude < 60 then
				bang(OTHERS_SHARE)
			end
		end
	end)

	-- WHAT THE DRONES ARE DOING
	local function watch(item: Instance)
		local core = item:WaitForChild("Body", 5)
		if not core then
			return
		end
		local board = Instance.new("BillboardGui")
		board.Name = "CutBar"
		board.Adornee = core :: BasePart
		board.Size = UDim2.fromOffset(92, 26)
		board.StudsOffsetWorldSpace = Vector3.new(0, 1.7, 0)
		board.LightInfluence = 0
		board.MaxDistance = 90
		board.ResetOnSpawn = false
		board.Enabled = false
		local word = Kit.centered(board, 0, 0, 92, 16, 13, Kit.WHITE)
		word.Text = "CUTTING"
		word.TextStrokeTransparency = 0.3
		local back = Kit.frame(board, 6, 18, 80, 6, Kit.INK, 0.2)
		round(back, 3)
		local fill = Kit.frame(back, 0, 0, 0, 6, RED)
		round(fill, 3)
		board.Parent = player.PlayerGui
		local function update()
			local cut = item:GetAttribute("Cut")
			board.Enabled = type(cut) == "number" and item:HasTag("Shootable")
			if type(cut) == "number" then
				fill.Size = UDim2.new(math.clamp(cut, 0, 1), 0, 1, 0)
				word.TextColor3 = if cut > 0.65 then RED else Kit.WHITE
			end
		end
		item:GetAttributeChangedSignal("Cut"):Connect(update)
		item.Destroying:Connect(function()
			board:Destroy()
		end)
		update()
	end
	CollectionService:GetInstanceAddedSignal("Shootable"):Connect(watch)
	CollectionService:GetInstanceRemovedSignal("Shootable"):Connect(function(item: Instance)
		for _, board in player.PlayerGui:GetChildren() do
			if board:IsA("BillboardGui") and board.Name == "CutBar" and board.Adornee and board.Adornee:IsDescendantOf(item) then
				board:Destroy()
			end
		end
	end)
	for _, item in CollectionService:GetTagged("Shootable") do
		task.spawn(watch, item)
	end

	RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		local root, humanoid = body()
		local able = camera ~= nil and root ~= nil and humanoid ~= nil and isAble()
		local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		button.Visible = able and isTouch
		local clock = os.clock()
		if not able or not camera or not root or not humanoid then
			mark.Visible, dot.Visible = false, false
			isDown = false
			if track and track.IsPlaying then
				track:Stop(0.15)
			end
			return
		end
		local view = camera.ViewportSize
		-- Where the hazard button is: never both at once.
		button.Position = if math.min(view.X, view.Y) > 500 then UDim2.new(1, -230, 1, -150) else UDim2.new(1, -138, 1, -120)
		local target, core = find(camera, root)
		mark.Visible = core ~= nil
		if core then
			local at = camera:WorldToViewportPoint(core.Position)
			local size = math.clamp(150 / math.max(at.Z, 4) * view.Y / 60, 30, 130)
			mark.Size = UDim2.fromOffset(size, size)
			mark.Position = UDim2.fromOffset(at.X, at.Y)
		end
		dot.Visible = not isTouch
		local at = aim(camera)
		dot.Position = UDim2.fromOffset(at.X, at.Y)

		if isDown and clock - firedAt >= GAP then
			fire(camera, root, humanoid, target, core)
		end
		local isAiming = clock - firedAt < HOLD_AIM
		if isAiming and aimedAt and not humanoid.SeatPart then
			local way = (aimedAt - root.Position) * Vector3.new(1, 0, 1)
			if way.Magnitude > 1 then
				root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, root.Position + way), 1 - math.exp(-22 * dt))
			end
		elseif not isAiming and track and track.IsPlaying then
			track:Stop(0.25)
		end
	end)
end

return Sidearm
