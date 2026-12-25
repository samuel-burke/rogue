--!strict
-- What the crew's drone sends home (server/Kite.luau, shared/KiteRules.luau). Whoever is at
-- the stick sees through its camera and flies it, here and now: the server is told where it
-- is and holds it to what it can do.
--
--   mouse     looks. Left fires. W goes where it looks, A and D aside, Space and C up and
--             down, Shift is full throttle, Q lets go
--   gamepad   sticks, right trigger fires, left trigger full throttle, bumpers up and
--             down, B lets go
--   touch     the left half of the screen flies, the right half looks. It fires by itself at
--             what is in the middle
--
-- On the picture there is a sight, its battery, a mark on the car while somebody is in it,
-- and nothing else. All others see its shots, and the red line of whatever shoots back.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local KiteRules = require(ReplicatedStorage.Shared.KiteRules)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local GunFx = require(script.Parent.GunFx)
local GunSound = require(script.Parent.GunSound)
local Kit = require(script.Parent.ScreenKit)
local Sounds = require(script.Parent.Sounds)

local STEP = "RogueKite"
local TELL = 1 / 20
local LENS = 78
local ROOM = 1.7 -- studs it keeps from a wall
local TURNS = 0.0042 -- radians for a pixel of the mouse
local STICK = 2.6 -- radians a second
local THUMB = 0.0065
local RED = Color3.fromRGB(255, 58, 40)
local EYE = Vector3.new(0, -0.35, -1.1)
local LOW = if Config.WideMap then MapPlan.LOW else { x = -330, y = -15, z = -330 }
local HIGH = if Config.WideMap then MapPlan.HIGH else { x = 330, y = 120, z = 330 }
local MIN, MAX = Vector3.new(LOW.x, LOW.y, LOW.z), Vector3.new(HIGH.x, HIGH.y, HIGH.z)

type Screen = {
	gui: ScreenGui,
	sight: Frame,
	marks: { Frame },
	battery: Frame,
	car: Frame,
	noise: { Frame },
	edge: UIStroke,
}
type Flight = {
	model: Model,
	body: BasePart,
	screen: Screen,
	at: Vector3,
	velocity: Vector3,
	yaw: number,
	pitch: number,
	roll: number,
	clip: Gunplay.Clip,
	bloom: number,
	isHeld: boolean,
	aimed: Model?,
	toldAt: number,
	pull: Vector3?,
	pullTill: number,
	hurtAt: number,
	hitAt: number,
	links: { RBXScriptConnection },
	view: number, -- as the camera was
}
type Target = { model: Model, body: BasePart, at: Vector3, radius: number, weak: Vector3?, weakRadius: number?, isWeakRound: boolean? }

local player = Players.LocalPlayer
local Kite = {}
local flight: Flight? = nil
local link: RemoteEvent
local pose: UnreliableRemoteEvent
local shots: RemoteEvent
local thumbFly: InputObject?, thumbLook: InputObject? = nil, nil
local thumbFrom = Vector3.zero
local random = Random.new()

-- As in Watch.luau: nobody walks off while they fly.
local function setBusy(isBusy: boolean)
	player:SetAttribute("InPanel", if isBusy then true else nil)
	ProximityPromptService.Enabled = not isBusy
	task.spawn(function()
		local scripts = player:FindFirstChild("PlayerScripts")
		local module = scripts and scripts:FindFirstChild("PlayerModule")
		if module and module:IsA("ModuleScript") then
			local controls = (require(module) :: any):GetControls()
			if isBusy then
				controls:Disable()
			else
				controls:Enable()
			end
		end
	end)
end

local function makeScreen(leave: () -> ()): Screen
	local gui = Instance.new("ScreenGui")
	gui.Name = "KiteView"
	gui.DisplayOrder = 45
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local rim = Kit.frame(gui, 0, 0, 0, 0, Kit.INK, 1)
	rim.Position = UDim2.fromOffset(4, 4)
	rim.Size = UDim2.new(1, -8, 1, -8)
	local edge = Kit.stroke(rim, RED, 1, 8)
	local noise = {}
	for _ = 1, 9 do
		local line = Kit.frame(gui, 0, 0, 0, 0, Kit.WHITE, 1)
		line.Size = UDim2.new(1, 0, 0, 3)
		table.insert(noise, line)
	end
	local sight = Kit.frame(gui, 0, 0, 0, 0, Kit.WHITE, 1)
	sight.AnchorPoint = Vector2.new(0.5, 0.5)
	sight.Position = UDim2.fromScale(0.5, 0.5)
	local function bar(x: number, y: number, w: number, h: number)
		local item = Kit.frame(sight, x, y, w, h, Kit.WHITE, 0.15)
		item.AnchorPoint = Vector2.new(0.5, 0.5)
	end
	bar(0, 0, 3, 3)
	bar(-20, 0, 14, 2)
	bar(20, 0, 14, 2)
	bar(0, 18, 2, 10)
	local marks = {}
	for index = 1, 4 do
		local mark = Kit.frame(sight, 0, 0, 3, 14, Kit.WHITE, 1)
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Rotation = 45 + index * 90
		mark.Position = UDim2.fromOffset(if index <= 2 then -9 else 9, if index % 2 == 0 then -9 else 9)
		table.insert(marks, mark)
	end
	local back = Kit.frame(gui, 0, 0, 132, 5, Kit.INK, 0.45)
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.new(0.5, 0, 1, -34)
	local battery = Kit.frame(back, 0, 0, 0, 0, Kit.WHITE, 0.1)
	battery.Size = UDim2.fromScale(1, 1)
	local car = Kit.frame(gui, 0, 0, 11, 11, Kit.CYAN, 0.15)
	car.AnchorPoint = Vector2.new(0.5, 0.5)
	car.Rotation = 45
	car.Visible = false
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		local out = Kit.button(gui, 0, 0, 96, 40, 16, leave)
		out.Text = "LEAVE"
		out.AnchorPoint = Vector2.new(1, 0)
		out.Position = UDim2.new(1, -24, 0, 60)
	end
	gui.Parent = player:WaitForChild("PlayerGui")
	return { gui = gui, sight = sight, marks = marks, battery = battery, car = car, noise = noise, edge = edge }
end

-- WHERE IT CAN GO -----------------------------------------------------------------------------

local solid = RaycastParams.new()
solid.FilterType = Enum.RaycastFilterType.Exclude
solid.RespectCanCollide = true
solid.IgnoreWater = false

-- Along a wall, not into it.
local function move(f: Flight, dt: number)
	local ignore: { Instance } = { f.model }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	solid.FilterDescendantsInstances = ignore
	for _ = 1, 3 do
		local way = f.velocity * dt
		if way.Magnitude < 1e-3 then
			return
		end
		local hit = Workspace:Raycast(f.at, way + way.Unit * ROOM, solid)
		if not hit then
			f.at = KiteRules.inside(f.at + way, MIN, MAX)
			return
		end
		f.at = hit.Position + hit.Normal * ROOM
		f.velocity -= hit.Normal * math.min(0, f.velocity:Dot(hit.Normal))
	end
end

-- SHOOTING ------------------------------------------------------------------------------------

local function look(f: Flight): { Target }
	local list: { Target } = {}
	for _, model in CollectionService:GetTagged("Shootable") do
		local body = if model:IsA("Model") then model:FindFirstChild("Body") else nil
		if body and body:IsA("BasePart") and model:GetAttribute("Hits") ~= 2 and (body.Position - f.at).Magnitude < Gunplay.RANGE then
			local name = model:GetAttribute("Weak")
			local weak = if type(name) == "string" then model:FindFirstChild(name, true) else nil
			local isPart = weak ~= nil and weak:IsA("BasePart")
			table.insert(list, {
				model = model :: Model,
				body = body,
				at = body.Position,
				radius = math.max(body.Size.X, body.Size.Z) * 0.8,
				weak = if isPart then (weak :: BasePart).Position else nil,
				weakRadius = if isPart then math.max(0.5, math.max((weak :: BasePart).Size.X, (weak :: BasePart).Size.Y) * 0.55) else nil,
				isWeakRound = name == "Turret",
			})
		end
	end
	return list
end

local function fire(f: Flight, at: CFrame, target: Target?)
	local way = at.LookVector
	if target then
		local to = (target.at - at.Position).Unit
		-- As far as the help goes, and no further.
		if Gunplay.land(at.Position, way, target) == nil then
			way = to
		end
	end
	way = Gunplay.spread(way, f.bloom, random:NextNumber(), random:NextNumber())
	f.bloom = math.min(KiteRules.GUN.bloomMost, f.bloom + KiteRules.GUN.bloomEach)
	local hits = {}
	local far = KiteRules.GUN.range
	solid.FilterDescendantsInstances = { f.model }
	local wall = Workspace:Raycast(at.Position, way * far, solid)
	local stop = if wall then wall.Position else at.Position + way * far
	local spot = if target then Gunplay.land(at.Position, way, target) else nil
	if target and spot then
		stop = target.at
		table.insert(hits, { target.model, spot == "Weak" })
		GunFx.strike(target.at, at.Position, spot == "Weak", 1)
		GunSound.hit((target.model:GetAttribute("Health") or 1) :: number, spot == "Weak")
		f.hitAt = os.clock()
	elseif wall then
		GunFx.land(wall.Position, wall.Normal, wall.Instance :: BasePart, wall.Material)
	end
	local side = if f.clip.left % 2 == 0 then 0.5 else -0.5
	local muzzle = (at * CFrame.new(side, -0.45, -1.4)).Position
	GunFx.flash(muzzle, way, "Sidearm")
	GunFx.trace(muzzle, stop)
	GunSound.play("Sidearm", 0.8, 0.82)
	shots:FireServer(at.Position, way, hits)
end

-- EACH FRAME ----------------------------------------------------------------------------------

local function stick(code: Enum.KeyCode): Vector3
	for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if input.KeyCode == code then
			return if input.Position.Magnitude > 0.15 then input.Position else Vector3.zero
		end
	end
	return Vector3.zero
end

-- Aside, up and ahead, and whether it is full throttle.
local function push(): (Vector3, boolean)
	local function down(key: Enum.KeyCode): number
		return if UserInputService:IsKeyDown(key) then 1 else 0
	end
	local x = down(Enum.KeyCode.D) - down(Enum.KeyCode.A)
	local y = down(Enum.KeyCode.Space) - down(Enum.KeyCode.C)
	local z = down(Enum.KeyCode.W) - down(Enum.KeyCode.S)
	local isBoost = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
	if UserInputService.GamepadEnabled then
		local left = stick(Enum.KeyCode.Thumbstick1)
		x += left.X
		z += left.Y
		local pad = Enum.UserInputType.Gamepad1
		y += (if UserInputService:IsGamepadButtonDown(pad, Enum.KeyCode.ButtonR1) then 1 else 0) - (if UserInputService:IsGamepadButtonDown(pad, Enum.KeyCode.ButtonL1) then 1 else 0)
		isBoost = isBoost or UserInputService:IsGamepadButtonDown(pad, Enum.KeyCode.ButtonL2)
	end
	if thumbFly then
		local off = (thumbFly.Position - thumbFrom) / 70
		x += math.clamp(off.X, -1, 1)
		z -= math.clamp(off.Y, -1, 1)
		isBoost = isBoost or off.Magnitude > 1.7
	end
	return Vector3.new(x, y, z), isBoost
end

local function carAt(): Vector3?
	local car = Workspace:FindFirstChild("Car")
	local seat = car and car:FindFirstChildWhichIsA("VehicleSeat", true)
	return if seat and seat.Occupant then seat.Position else nil
end

local function draw(f: Flight, camera: Camera, clock: number)
	local s = f.screen
	local battery = (f.model:GetAttribute("Battery") or 1) :: number
	s.battery.Size = UDim2.fromScale(battery, 1)
	s.battery.BackgroundColor3 = if battery < 0.2 then RED else Kit.WHITE
	local hit = math.clamp(1 - (clock - f.hitAt) / 0.18, 0, 1)
	for _, mark in s.marks do
		mark.BackgroundTransparency = 1 - hit
	end
	local hurt = math.clamp(1 - (clock - f.hurtAt) / 0.5, 0, 1)
	s.edge.Transparency = 1 - hurt * 0.8
	-- The picture goes as it is hit, as EON has hold of it, and as its hull goes.
	local hull = (f.model:GetAttribute("Hull") or 1) :: number
	local bad = math.max(hurt, if f.pull then 0.85 else 0, if hull < 0.35 and clock % 1.7 < 0.16 then 0.5 else 0)
	for _, line in s.noise do
		if random:NextNumber() < bad then
			line.Position = UDim2.fromScale(0, random:NextNumber())
			line.Size = UDim2.new(1, 0, 0, random:NextInteger(1, 9))
			line.BackgroundTransparency = random:NextNumber(0.5, 0.85)
		else
			line.BackgroundTransparency = 1
		end
	end
	local car = carAt()
	s.car.Visible = car ~= nil
	if car then
		-- At the edge of the picture while it is not on it.
		local size = camera.ViewportSize
		local middle = size / 2
		local on = camera:WorldToViewportPoint(car + Vector3.new(0, 4, 0))
		local off = Vector2.new(on.X, on.Y) - middle
		if on.Z < 0 then
			off = -off
			off = if off.Magnitude < 1 then Vector2.new(0, 1e4) else off.Unit * 1e4
		end
		local share = math.max(math.abs(off.X) / (middle.X - 46), math.abs(off.Y) / (middle.Y - 46), 1)
		local at = middle + off / share
		s.car.Position = UDim2.fromOffset(at.X, at.Y)
	end
end

local function step(dt: number)
	local f = flight
	local camera = Workspace.CurrentCamera
	if not f or not camera then
		return
	end
	local clock = os.clock()
	dt = math.min(dt, 0.1)
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = false
	local mouse = UserInputService:GetMouseDelta() * TURNS * UserSettings():GetService("UserGameSettings").MouseSensitivity
	local right = if UserInputService.GamepadEnabled then stick(Enum.KeyCode.Thumbstick2) else Vector3.zero
	f.yaw -= mouse.X + right.X * STICK * dt
	local most = math.rad(KiteRules.PITCH)
	f.pitch = math.clamp(f.pitch - mouse.Y + right.Y * STICK * 0.7 * dt, -most, most)

	local wants, isBoost = push()
	local turn = CFrame.fromEulerAnglesYXZ(f.pitch, f.yaw, 0)
	local way = turn.RightVector * wants.X + turn.LookVector * wants.Z + Vector3.yAxis * wants.Y
	if f.pull and clock > f.pullTill then
		f.pull = nil
	end
	f.velocity = KiteRules.steer(f.velocity, way, isBoost, dt, f.pull)
	move(f, dt)
	f.roll += (-wants.X * math.rad(9) - f.roll) * (1 - math.exp(-6 * dt))

	local at = CFrame.new(f.at) * turn * CFrame.Angles(0, 0, f.roll) * CFrame.new(EYE)
	local fast = math.clamp(f.velocity.Magnitude / KiteRules.BOOST, 0, 1)
	local shake = if GuiService.ReducedMotionEnabled then 0 else math.max(0, fast - 0.6) * 0.004
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = LENS + fast * 9
	camera.CFrame = at * CFrame.Angles(random:NextNumber(-shake, shake), random:NextNumber(-shake, shake), 0)
	for _, item in f.model:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 1
		end
	end

	local targets = look(f)
	local last: number? = nil
	for index, target in targets do
		if target.model == f.aimed then
			last = index
		end
	end
	local preferred = UserInputService.PreferredInput
	local isTouch = preferred == Enum.PreferredInput.Touch
	local kind: Gunplay.Input = if isTouch then "Touch" elseif preferred == Enum.PreferredInput.Gamepad then "Gamepad" else "Mouse"
	local chosen = Gunplay.choose(at.Position, at.LookVector, targets :: any, kind, last)
	local target = if chosen then targets[chosen] else nil
	f.aimed = if target then target.model else nil
	Gunplay.refill(f.clip, clock)
	f.bloom = math.max(0, f.bloom - KiteRules.GUN.bloomBack * dt)
	if (f.isHeld or (isTouch and target ~= nil)) and Gunplay.shoot(f.clip, clock, true) then
		fire(f, at, target)
	end
	if clock - f.toldAt >= TELL then
		f.toldAt = clock
		pose:FireServer(f.at, turn.LookVector, isBoost and wants.Magnitude > 0.1)
	end
	draw(f, camera, clock)
end

-- IN AND OUT ----------------------------------------------------------------------------------

local function close(isAsked: boolean)
	local f = flight
	if not f then
		return
	end
	flight = nil
	thumbFly, thumbLook = nil, nil
	RunService:UnbindFromRenderStep(STEP)
	for _, connection in f.links do
		connection:Disconnect()
	end
	f.screen.gui:Destroy()
	for _, item in f.model:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 0
		end
	end
	local camera = Workspace.CurrentCamera
	if camera and not player:GetAttribute("InScene") then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = f.view
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	setBusy(false)
	if isAsked then
		link:FireServer("Leave")
	end
end

local function leave()
	close(true)
end

local function open(model: Model)
	local body = model:FindFirstChild("Body")
	local camera = Workspace.CurrentCamera
	if flight or not body or not body:IsA("BasePart") or not camera or player:GetAttribute("InPanel") or player:GetAttribute("InScene") then
		link:FireServer("Leave")
		return
	end
	local nose = body.CFrame.LookVector
	local f: Flight = {
		model = model,
		body = body,
		screen = makeScreen(leave),
		at = body.Position,
		velocity = Vector3.new(0, 22, 0), -- off the stand
		yaw = math.atan2(-nose.X, -nose.Z),
		pitch = 0,
		roll = 0,
		clip = Gunplay.newClip(KiteRules.GUN),
		bloom = 0,
		isHeld = false,
		aimed = nil,
		toldAt = 0,
		pull = nil,
		pullTill = 0,
		hurtAt = -10,
		hitAt = -10,
		links = {},
		view = camera.FieldOfView,
	}
	flight = f
	setBusy(true)
	Sounds.play("Open")
	local function isFire(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2
	end
	table.insert(f.links, UserInputService.InputBegan:Connect(function(input: InputObject, isTaken: boolean)
		if UserInputService:GetFocusedTextBox() then
			return
		elseif isFire(input) then
			f.isHeld = true
		elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonB then
			leave()
		elseif input.UserInputType == Enum.UserInputType.Touch and not isTaken then
			if input.Position.X < camera.ViewportSize.X / 2 then
				if not thumbFly then
					thumbFly, thumbFrom = input, input.Position
				end
			elseif not thumbLook then
				thumbLook = input
			end
		end
	end))
	table.insert(f.links, UserInputService.InputChanged:Connect(function(input: InputObject)
		if input == thumbLook then
			f.yaw -= input.Delta.X * THUMB
			f.pitch = math.clamp(f.pitch - input.Delta.Y * THUMB, -math.rad(KiteRules.PITCH), math.rad(KiteRules.PITCH))
		end
	end))
	table.insert(f.links, UserInputService.InputEnded:Connect(function(input: InputObject)
		if isFire(input) then
			f.isHeld = false
		elseif input == thumbFly then
			thumbFly = nil
		elseif input == thumbLook then
			thumbLook = nil
		end
	end))
	table.insert(f.links, player.CharacterRemoving:Connect(leave))
	table.insert(f.links, player:GetAttributeChangedSignal("InScene"):Connect(function()
		if player:GetAttribute("InScene") then
			leave()
		end
	end))
	-- After every other camera.
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 5, step)
end

-- WHAT ALL OF THEM SEE ------------------------------------------------------------------------

local function line(from: Vector3, to: Vector3)
	local far = (to - from).Magnitude
	if far < 1 then
		return
	end
	local beam = Instance.new("Part")
	beam.Name = "KiteAim"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = RED
	beam.Transparency = 0.45
	beam.Size = Vector3.new(0.09, 0.09, far)
	beam.CFrame = CFrame.lookAt((from + to) / 2, to)
	beam.Parent = Workspace
	task.delay(KiteRules.WARNS, beam.Destroy, beam)
end

function Kite.start(round: Instance)
	link = round:WaitForChild("KiteLink") :: RemoteEvent
	pose = round:WaitForChild("KitePose") :: UnreliableRemoteEvent
	shots = round:WaitForChild("KiteShoot") :: RemoteEvent
	link.OnClientEvent:Connect(function(what: string, first: any, second: any)
		local f = flight
		if what == "Open" then
			open(first)
		elseif what == "Close" then
			close(false)
		elseif f and what == "Grab" then
			f.pull = first
			f.pullTill = os.clock() + second
		elseif f and what == "Hurt" then
			f.hurtAt = os.clock()
		end
	end);
	(round:WaitForChild("KiteFx") :: UnreliableRemoteEvent).OnClientEvent:Connect(function(what: string, from: Vector3, to: Vector3, isOurs: boolean?)
		local camera = Workspace.CurrentCamera
		if not camera or (camera.CFrame.Position - from).Magnitude > 400 then
			return
		elseif what == "Aim" then
			line(from, to)
		elseif not isOurs or not flight then
			GunFx.flash(from, to - from, "Sidearm")
			GunFx.trace(from, to)
		end
	end)
end

return Kite
