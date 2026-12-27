--!strict
-- Behind one of the guns on the roof (server/RoofTurret.luau): the mouse, a
-- stick or a thumb turns it, the trigger held fires it, and a step away or E leaves it. On a
-- touch screen there is a button for each, and a thumb anywhere else only aims. The
-- barrels glow as they get hot, and glowing white it has to cool.
--
--   RoofTurret.start(room, round)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local Rules = require(ReplicatedStorage.Shared.TurretRules)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local GunFx = require(script.Parent.GunFx)
local GunSound = require(script.Parent.GunSound)
local Kit = require(script.Parent.ScreenKit)
local Walkers = require(script.Parent.Walkers)
local WarMachines = require(script.Parent.WarMachines)

local HOT = Color3.fromRGB(255, 96, 30)
local LEAVES = { [Enum.KeyCode.W] = true, [Enum.KeyCode.A] = true, [Enum.KeyCode.S] = true, [Enum.KeyCode.D] = true, [Enum.KeyCode.Space] = true, [Enum.KeyCode.E] = true, [Enum.KeyCode.ButtonB] = true }
local MOUSE, STICK, THUMB = 0.0032, 2.6, 0.006
local SETTLES = 0.35 -- seconds before a key leaves it again

local RoofTurret = {}

local function makeButton(parent: Instance, name: string, text: string, size: number, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Size = UDim2.fromOffset(size, size)
	button.BackgroundColor3 = color
	button.BackgroundTransparency = 0.25
	button.AutoButtonColor = false
	button.TextColor3 = Kit.WHITE
	button.TextSize = if size > 80 then 18 else 14
	button.FontFace = Kit.BOLD
	button.Text = text
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button
	Kit.stroke(button, Kit.WHITE, 0.4, 2)
	button.Parent = parent
	return button
end

function RoofTurret.start(room: Instance, round: Instance)
	local me = Players.LocalPlayer :: Player
	local ask = round:WaitForChild("Turret") :: RemoteEvent
	local seen = round:WaitForChild("TurretSeen") :: UnreliableRemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "Turret"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	-- Four short lines and nothing in the middle.
	for _, side in { Vector2.new(-1, 0), Vector2.new(1, 0), Vector2.new(0, -1), Vector2.new(0, 1) } do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Color3.new(1, 1, 1)
		line.BackgroundTransparency = 0.25
		line.Size = if side.X ~= 0 then UDim2.fromOffset(12, 2) else UDim2.fromOffset(2, 12)
		line.Position = UDim2.new(0.5, side.X * 16, 0.5, side.Y * 16)
		line.Parent = gui
	end
	gui.Parent = me:WaitForChild("PlayerGui")
	-- For thumbs. In the places of the sidearm's trigger and the car's way out.
	local thumbs = Instance.new("ScreenGui")
	thumbs.Name = "TurretThumbs"
	thumbs.ResetOnSpawn = false
	thumbs.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	thumbs.DisplayOrder = 8
	thumbs.Enabled = false
	thumbs.Parent = me:WaitForChild("PlayerGui")
	local trigger = makeButton(thumbs, "Trigger", "FIRE", 88, Color3.fromRGB(190, 48, 32))
	local wayOut = makeButton(thumbs, "Leave", "LEAVE", 66, Kit.INK)

	local index: number? = nil
	local turn, tilt = 0, 0
	local isHeld = false
	local stick = Vector2.zero
	local thumb: InputObject? = nil -- it aims
	local finger: InputObject? = nil -- on the trigger, and it aims as well
	local since, nextShot = 0, 0
	local heat = Rules.newHeat(os.clock())
	local shots = 0
	local glow: PointLight? = nil

	local function aimAt(number: number, way: Vector3)
		local gun = room:FindFirstChild(Rules.NAMES[number])
		local head, yoke = gun and gun:FindFirstChild("Head"), gun and gun:FindFirstChild("Yoke")
		local pivot = Rules.PIVOTS[number]
		if head and head:IsA("Model") and yoke and yoke:IsA("Model") then
			head:PivotTo(CFrame.lookAt(pivot, pivot + way))
			local flat = way * Vector3.new(1, 0, 1)
			if flat.Magnitude > 0.05 then
				yoke:PivotTo(CFrame.lookAt(pivot, pivot + flat))
			end
		end
	end
	local function muzzleOf(number: number, way: Vector3): Vector3
		local side = way:Cross(Vector3.yAxis)
		shots += 1
		return Rules.PIVOTS[number] + way * Rules.BARREL + (if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis) * (if shots % 2 == 0 then 0.5 else -0.5)
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local function wallAt(eye: Vector3, way: Vector3): RaycastResult?
		local ignore: { Instance } = { GunFx.unseen() }
		local gun = room:FindFirstChild(Rules.NAMES[index or 1])
		if gun then
			table.insert(ignore, gun)
		end
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(ignore, player.Character)
			end
		end
		for _, model in CollectionService:GetTagged("Shootable") do
			table.insert(ignore, model)
		end
		params.FilterDescendantsInstances = ignore
		return Workspace:Raycast(eye, way * Rules.GUNS[index or 1].range, params)
	end

	local function fire(number: number)
		local way = Rules.way(turn, tilt)
		local eye = Rules.eye(Rules.PIVOTS[number], way)
		local wall = wallAt(eye, way)
		local best: Model?, least = nil, if wall then wall.Distance else Rules.GUNS[number].range
		for _, model in CollectionService:GetTagged("Shootable") do
			local body = if model:IsA("Model") then model:FindFirstChild("Body") or model.PrimaryPart else nil
			if body and body:IsA("BasePart") then
				local size = (model :: Model):GetExtentsSize()
				local radius = math.max(1.4, math.max(size.X, size.Z) / 2)
				local along = (body.Position - eye):Dot(way)
				local off = (body.Position - eye - way * along).Magnitude
				local shape = WarMachines.shape(model) or Walkers.shape(model)
				if shape then
					local met = shape(eye, way)
					if met and met < least then
						best, least = model :: Model, met
					end
				-- A tall one can be hit higher and lower than its middle.
				elseif along > 0 and along - radius < least and (off < radius or (off < size.Y / 2 and ((body.Position - eye - way * along) * Vector3.new(1, 0, 1)).Magnitude < radius)) then
					best, least = model :: Model, along
				end
			end
		end
		local muzzle = muzzleOf(number, way)
		local to = eye + way * least
		GunFx.flash(muzzle, way, "Shotgun")
		GunFx.trace(muzzle, to)
		Foley.at("ShotgunFar", muzzle, 0.55)
		Cinema.kick(0.35)
		if best then
			GunFx.strike(to, eye, false, 2)
			GunSound.hit((best:GetAttribute("Health") or 1) :: number, false)
			ask:FireServer("Fire", eye, way, { { best, false } })
		else
			if wall then
				GunFx.land(wall.Position, wall.Normal, wall.Instance :: BasePart, wall.Material)
			end
			ask:FireServer("Fire", eye, way, {})
		end
	end

	local function setOn(number: number?)
		if number == index then
			return
		end
		local camera = Workspace.CurrentCamera
		index = number
		gui.Enabled = number ~= nil
		thumbs.Enabled = false
		isHeld, stick, thumb, finger = false, Vector2.zero, nil, nil
		if number then
			since = os.clock()
			turn, tilt = 0, if number == Rules.SKY then 0.3 else -0.35
			camera.CameraType = Enum.CameraType.Scriptable
			glow = Instance.new("PointLight")
			local light = glow :: PointLight
			light.Color, light.Range, light.Brightness, light.Shadows = HOT, 9, 0, false
			local gun = room:FindFirstChild(Rules.NAMES[number])
			light.Parent = gun and gun:FindFirstChild("DecorGunHeart") or nil
		else
			if glow then
				glow:Destroy()
				glow = nil
			end
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			camera.FieldOfView = 70
			camera.CameraType = Enum.CameraType.Custom
		end
	end
	local function read()
		local number = me:GetAttribute("Turret")
		setOn(if type(number) == "number" and Rules.PIVOTS[number] then number else nil)
	end
	me:GetAttributeChangedSignal("Turret"):Connect(read)
	read()

	UserInputService.InputBegan:Connect(function(input: InputObject, isTaken: boolean)
		if not index then
			return
		elseif LEAVES[input.KeyCode] and os.clock() - since > SETTLES then
			ask:FireServer("Leave")
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			isHeld = true
		elseif input.UserInputType == Enum.UserInputType.Touch and not isTaken and not thumb and input ~= finger then
			thumb = input
		end
	end)
	trigger.InputBegan:Connect(function(input: InputObject)
		if index and input.UserInputType == Enum.UserInputType.Touch then
			finger, isHeld = input, true
			if thumb == input then
				thumb = nil
			end
		end
	end)
	wayOut.Activated:Connect(function()
		if index then
			ask:FireServer("Leave")
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input == thumb then
			thumb = nil
		elseif input == finger or input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			isHeld = false
			finger = nil
		elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
			stick = Vector2.zero
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if not index then
			return
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			turn -= input.Delta.X * MOUSE
			tilt -= input.Delta.Y * MOUSE
		elseif input == thumb or input == finger then
			turn -= input.Delta.X * THUMB
			tilt -= input.Delta.Y * THUMB
		elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
			stick = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)

	seen.OnClientEvent:Connect(function(number: number, way: Vector3)
		if not Rules.PIVOTS[number] or number == index then
			return
		end
		aimAt(number, way)
		local muzzle = muzzleOf(number, way)
		GunFx.flash(muzzle, way, "Shotgun")
		GunFx.trace(muzzle, muzzle + way * 120)
		Foley.at("ShotgunFar", muzzle, 0.45)
	end)

	RunService:BindToRenderStep("RoofTurret", Enum.RenderPriority.Camera.Value + 5, function(dt: number)
		local number = index
		local camera = Workspace.CurrentCamera
		if not number or not camera then
			return
		end
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		thumbs.Enabled = isTouch
		if isTouch then
			local view = camera.ViewportSize
			local isBig = math.min(view.X, view.Y) > 500
			trigger.Position = if isBig then UDim2.new(1, -230, 1, -150) else UDim2.new(1, -138, 1, -120)
			wayOut.Position = trigger.Position + UDim2.fromOffset(-20, -98)
			trigger.BackgroundTransparency = if isHeld then 0 else 0.25
		end
		if stick.Magnitude > 0.15 then
			turn -= stick.X * STICK * dt
			tilt += stick.Y * STICK * 0.7 * dt
		end
		turn = math.clamp(turn, -Rules.SIDE[number], Rules.SIDE[number])
		tilt = math.clamp(tilt, Rules.DOWN[number], Rules.UP[number])
		local way = Rules.way(turn, tilt)
		local eye = Rules.eye(Rules.PIVOTS[number], way)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = Rules.GUN.view
		camera.CFrame = CFrame.lookAt(eye, eye + way)
		aimAt(number, way)
		local clock = os.clock()
		if isHeld and clock >= nextShot and clock - since > SETTLES then
			nextShot = clock + Rules.GUN.gap
			if Rules.fire(heat, clock) then
				fire(number)
			else
				nextShot = clock + 0.3
				GunSound.play("Click")
			end
		else
			Rules.cool(heat, clock)
		end
		if glow then
			glow.Brightness = heat.much ^ 2 * (if heat.isOut then 9 else 5)
		end
	end)
end

return RoofTurret
