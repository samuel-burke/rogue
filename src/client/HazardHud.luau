--!strict
-- Trouble in the room (server/Hazards.luau): where it is, what to do about it
-- in two or three words, the action button, and the sounds it makes.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local Kit = require(script.Parent.ScreenKit)
local Guide = require(script.Parent.Guide)
local Markers = require(script.Parent.Markers)
local More = require(script.Parent.MoreHazardsHud)
local Pack = require(script.Parent.Pack)
local Sounds = require(script.Parent.Sounds)

type Item = { id: number, kind: string, x: number, y: number, z: number, endsAt: number, level: number, what: string? }
type Marker = { dot: Frame, sees: boolean, lookAt: number }

-- What it is and where. Never what to do about it (Samuel, Dec 24: "I don't like all the
-- mission instructions on the screen. It seems to make it too easy").
local LOOKS: { [string]: { title: string, color: Color3 } } = {
	Fire = { title = "FIRE", color = Color3.fromRGB(255, 120, 40) },
	Bomber = { title = "BOMBERS", color = Color3.fromRGB(255, 70, 60) },
	Spy = { title = "SPY DRONE", color = Color3.fromRGB(190, 225, 255) },
	Siege = { title = "THE DOOR", color = Color3.fromRGB(215, 222, 230) },
	Flood = { title = "FLOOD", color = Color3.fromRGB(70, 205, 215) },
	Eye = { title = "THE EYE", color = Color3.fromRGB(255, 178, 70) },
	Cable = { title = "LIVE CABLE", color = Color3.fromRGB(130, 200, 255) },
	Gale = { title = "GALE", color = Color3.fromRGB(214, 206, 184) },
	Raid = { title = "WALKERS", color = Color3.fromRGB(255, 70, 60) },
	Cell = { title = "FUEL CELL", color = Color3.fromRGB(255, 190, 70) },
}
local DOT = 12
local OUTSIDE = Vector3.new(0, 4, 43)
local BANGS = { "rbxassetid://9113432336", "rbxassetid://9113431774", "rbxassetid://9113431334" }
local CRACKLE = "rbxassetid://9112747580"
local ROAR = "rbxassetid://9112780462" -- Fireplace Constant Burning Flame 4

local DRONE_VOLUME = 0.14 -- there can be six of them

local player = Players.LocalPlayer
local HazardHud = {}

local function corner(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function layer(name: string, order: number, insets: Enum.ScreenInsets): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = insets
	gui.DisplayOrder = order
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

-- Whether nothing stands between the eye and it. What it is part of does not count.
function HazardHud.isInSight(from: Vector3, to: Vector3, character: Instance?): boolean
	local how = RaycastParams.new()
	how.FilterType = Enum.RaycastFilterType.Exclude
	how.FilterDescendantsInstances = if character then { character } else {}
	local hit = Workspace:Raycast(from, to - from, how)
	return hit == nil or (hit.Position - to).Magnitude < 7
end

local started = false
function HazardHud.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true
	local action = round:WaitForChild("HazardAction") :: RemoteEvent
	local push = round:WaitForChild("HazardPush") :: RemoteEvent
	local world = room:WaitForChild("Hazards")
	local items: { Item } = {}
	More.start(room, world)

	-- MARKERS
	local over = layer("HazardMarkers", 4, Enum.ScreenInsets.None)
	local markers: { [string]: Marker } = {}
	for kind, info in LOOKS do
		-- No box and no words (Samuel, Dec 25: "I don't love tags on everything"). What is in
		-- sight has nothing on it at all. What is not is one dot, that way.
		local dot = Kit.frame(over, 0, 0, DOT, DOT, info.color)
		dot.Name = kind
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Visible = false
		corner(dot, DOT)
		Kit.stroke(dot, Kit.INK, 0.4, 2)
		markers[kind] = { dot = dot, sees = false, lookAt = 0 }
	end

	-- WHAT THE HANDS CAN DO
	local hands = layer("HazardHands", 7, Enum.ScreenInsets.DeviceSafeInsets)
	local hint = Kit.centered(hands, 0, 0, 340, 26, 18, Kit.WHITE)
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -128)
	hint.FontFace = Kit.MEDIUM
	hint.TextStrokeTransparency = 0.85
	hint.Visible = false
	local gauge = Kit.frame(hands, 0, 0, 220, 3, Kit.INK, 0.45)
	gauge.AnchorPoint = Vector2.new(0.5, 1)
	gauge.Position = UDim2.new(0.5, 0, 1, -114)
	gauge.Visible = false
	local gaugeFill = Kit.frame(gauge, 0, 0, 0, 0, Kit.WHITE)
	gaugeFill.Size = UDim2.fromScale(1, 1)
	local button = Instance.new("TextButton")
	button.Name = "Act"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.new(1, -138, 1, -120)
	button.Size = UDim2.fromOffset(78, 78)
	button.BackgroundColor3 = Color3.fromRGB(190, 48, 32)
	button.BackgroundTransparency = 0.2
	button.TextColor3 = Kit.WHITE
	button.TextSize = 17
	button.FontFace = Kit.BOLD
	button.Text = "SPRAY"
	button.Visible = false
	corner(button, 39)
	Kit.stroke(button, Kit.WHITE, 0.4, 2)
	button.Parent = hands

	-- SOUND
	local folder = Instance.new("Folder")
	folder.Name = "HazardSounds"
	folder.Parent = SoundService
	local function wire(from: Instance, to: Instance)
		local w = Instance.new("Wire")
		w.SourceInstance = from
		w.TargetInstance = to
		w.Parent = to
	end
	local function emitter(target: Instance, near: number): AudioEmitter
		local e = Instance.new("AudioEmitter")
		e.AudioInteractionGroup = "Rogue"
		e.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
		e.DistanceAttenuationBounds = NumberRange.new(near, 120)
		e.Parent = target
		return e
	end
	local function loop(asset: string, target: Instance, volume: number, speed: number): AudioPlayer
		local p = Instance.new("AudioPlayer")
		p.Looping = true
		p.Volume = volume
		p.PlaybackSpeed = speed
		p.Asset = asset
		p.Parent = folder
		wire(p, target)
		return p
	end
	-- The fire's sound moves with it. One is enough for all the flames.
	local hearth = Instance.new("Attachment")
	hearth.Parent = Workspace.Terrain
	local fireSpot = emitter(hearth, 9)
	local fireLoops = { loop(CRACKLE, fireSpot, 0.8, 1.5), loop(ROAR, fireSpot, 0.8, 0.6) }
	local door = Instance.new("Attachment")
	door.WorldPosition = Vector3.new(0, 5, 34)
	door.Parent = Workspace.Terrain
	local doorSpot = emitter(door, 18)
	local bangs: { AudioPlayer } = {}
	for _, asset in BANGS do
		local p = loop(asset, doorSpot, 2, 0.72)
		p.Looping = false
		table.insert(bangs, p)
	end
	local bangTurn = 0
	round:GetAttributeChangedSignal("Bang"):Connect(function()
		-- A fuel cell sets it too. The door bangs only while someone is at it.
		if round:GetAttribute("Bang") == 0 or not world:FindFirstChild("Shutter") then
			return
		end
		bangTurn = bangTurn % #bangs + 1
		local p = bangs[bangTurn]
		p.TimePosition = 0
		p:Play()
	end)
	world.ChildAdded:Connect(function(child: Instance)
		if child.Name == "Drone" then
			local body = child:WaitForChild("Body", 5)
			if body then
				-- Close by only.
				local spot = emitter(body, 4)
				spot.DistanceAttenuationBounds = NumberRange.new(8, 60)
				Pack.loop("CarWhine", spot, DRONE_VOLUME, 1.1 + math.random() * 0.15)
			end
		end
	end)

	-- INPUT
	local isDown = false
	local function rootPart(): (BasePart?, Humanoid?)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			return root, humanoid
		end
		return nil, nil
	end
	local function setDown(value: boolean)
		if player:GetAttribute("InPanel") or player:GetAttribute("InScene") then
			value = false
		end
		if value == isDown then
			return
		end
		isDown = value
		if player:GetAttribute("Tool") == "Extinguisher" then
			action:FireServer("Spray", value)
		end
	end
	local function isAct(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2
	end
	UserInputService.InputBegan:Connect(function(input, isHandled)
		if isAct(input) and not isHandled then
			setDown(true)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if isAct(input) then
			setDown(false)
		end
	end)
	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			setDown(true)
		end
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			setDown(false)
		end
	end)
	player:GetAttributeChangedSignal("Tool"):Connect(function()
		isDown = false
		Sounds.play(if player:GetAttribute("Tool") then "PickUp" else "Drop")
	end)
	player:GetAttributeChangedSignal("HeldSince"):Connect(function()
		if player:GetAttribute("HeldSince") then
			Sounds.play("PickUp")
		end
	end)
	player:GetAttributeChangedSignal("BurntUntil"):Connect(function()
		Sounds.play("Hiss")
		Cinema.flash(Color3.fromRGB(255, 170, 110), 0.8)
		Cinema.kick(6)
	end)
	-- `seconds` makes it a current that keeps hold of you, not one shove: feet
	-- on the floor stop a shove within a few steps.
	push.OnClientEvent:Connect(function(from: Vector3, strength: number, seconds: number?)
		local root = rootPart()
		if not root then
			return
		end
		local away = (root.Position - from) * Vector3.new(1, 0, 1)
		local way = if away.Magnitude > 0.5 then away.Unit else -root.CFrame.LookVector
		root.AssemblyLinearVelocity = way * strength + Vector3.new(0, strength * 0.35, 0)
		if seconds then
			local hold = Instance.new("Attachment")
			hold.Name = "Current"
			hold.Parent = root
			local current = Instance.new("LinearVelocity")
			current.Attachment0 = hold
			current.RelativeTo = Enum.ActuatorRelativeTo.World
			current.VectorVelocity = way * strength
			current.ForceLimitMode = Enum.ForceLimitMode.PerAxis
			current.MaxAxesForce = Vector3.new(1, 0, 1) * root.AssemblyMass * 1500
			current.Parent = hold
			task.delay(seconds, function()
				hold:Destroy()
			end)
		end
		Cinema.shake(math.clamp(strength / 90, 0.2, 0.8))
		if strength > 45 then
			Cinema.blur(20, 0.9)
		end
	end)

	-- STATE
	local known: { [number]: boolean } = {}
	local function read()
		local ok, list = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Hazards") or "[]") :: string)
		end)
		local before = #items
		items = if ok and type(list) == "table" then list else {}
		local burning = false
		for _, item in items do
			-- Only a smoke so far has no roar.
			burning = burning or (item.kind == "Fire" and item.endsAt == 0)
			if not known[item.id] then
				known[item.id] = true
				-- A spy says nothing. It is noticed, or it is not.
				if item.kind ~= "Spy" then
					Sounds.play("Klaxon")
				end
				More.announce(item.kind)
			end
		end
		if #items < before and round:GetAttribute("State") ~= "Result" then
			Sounds.play("Clear")
		end
		for _, p in fireLoops do
			if burning and not p.IsPlaying then
				p:Play()
			elseif not burning and p.IsPlaying then
				p:Stop()
			end
		end
	end
	round:GetAttributeChangedSignal("Hazards"):Connect(read)
	read()

	local sprayLoop: AudioPlayer? = nil
	RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local time = Workspace:GetServerTimeNow()
		local isBusy = player:GetAttribute("InPanel") == true or player:GetAttribute("InScene") == true
		local root, humanoid = rootPart()
		local held = player:GetAttribute("HeldSince")
		local isSmall = camera.ViewportSize.Y < 500

		-- Spraying turns the body to face where the camera looks.
		local isSpraying = player:GetAttribute("Spraying") == true
		if humanoid and root then
			-- Firing turns it too (Sidearm.luau).
			humanoid.AutoRotate = not isSpraying and player:GetAttribute("Firing") ~= true
			if isSpraying then
				local way = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
				if way.Magnitude > 0.05 then
					root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, root.Position + way), 1 - math.exp(-14 * dt))
				end
			end
		end
		if isSpraying and not sprayLoop then
			sprayLoop = Pack.loop("Spray", nil, 0.5, 1)
		elseif not isSpraying and sprayLoop then
			sprayLoop:Destroy()
			sprayLoop = nil
		end

		-- Markers slide along the edge when what they mark is off screen.
		local view = camera.ViewportSize
		local middle = view / 2
		local seen: { [string]: boolean } = {}
		local leads: Vector3? = nil
		for _, item in items do
			local marker = markers[item.kind]
			if not marker then
				continue
			end
			-- A drone has its brackets round it (Sidearm.luau).
			local isDrone = item.kind == "Bomber" or item.kind == "Spy"
			local spot = Vector3.new(item.x, item.y + (if isDrone then 6 else 3.5), item.z)
			if item.kind == "Fire" then
				hearth.WorldPosition = Vector3.new(item.x, item.y + 1, item.z)
			elseif item.kind == "Cell" and held then
				spot = OUTSIDE
			end
			-- Some move on as the job does, and differ for each player.
			local moreSpot = More.mark(item.kind)
			spot = moreSpot or spot
			-- The floor leads there (Guide.luau), while no console is ringing.
			leads = leads or (if isDrone or item.kind == "Cell" then nil else spot)
			local at = camera:WorldToViewportPoint(if isDrone then spot else Markers.toward(root and root.Position, spot))
			local isAhead = at.Z > 0 and at.X > 0 and at.X < view.X and at.Y > 0 and at.Y < view.Y
			if os.clock() >= marker.lookAt then
				marker.lookAt = os.clock() + 0.2
				marker.sees = HazardHud.isInSight(camera.CFrame.Position, spot, player.Character)
			end
			if isBusy or (isAhead and (isDrone or marker.sees)) then
				continue
			end
			seen[item.kind] = true
			local away = Vector2.new(at.X, at.Y) - middle
			if at.Z < 0 then
				away = -away
				away = (if away.Magnitude < 1 then Vector2.yAxis else away.Unit) * view.Magnitude
			end
			local put = Markers.place(away, Vector2.new(DOT + 4, DOT + 4), view)
			marker.dot.Position = UDim2.fromOffset(put.X, put.Y)
			marker.dot.Visible = true
			-- The less time there is, the quicker it blinks.
			local left = if item.endsAt > 0 then math.max(0, item.endsAt - time) else math.huge
			local rate = if left < 4 then 4 elseif left < 10 then 2 else 0
			marker.dot.BackgroundTransparency = if rate > 0 and (time * rate) % 1 > 0.5 then 0.65 else 0
		end
		Guide.to("Trouble", leads)
		for kind, marker in markers do
			if not seen[kind] then
				marker.dot.Visible = false
			end
		end

		-- Hands
		local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		-- A gun on the roof is a Tool as well, with a trigger and heat of its own.
		local tool = if player:GetAttribute("Tool") == "Extinguisher" then "Extinguisher" else nil
		local burnt = ((player:GetAttribute("BurntUntil") or 0) :: number) - time
		local text, fill, color = "", nil :: number?, Kit.CYAN
		if held then
			fill = 1 - math.clamp((time - (held :: number)) / ((player:GetAttribute("HoldSeconds") or 4) :: number), 0, 1)
			color = Kit.AMBER:Lerp(Kit.RED, 1 - (fill :: number))
		elseif burnt > 0 then
			text = `HANDS BURNT  {math.ceil(burnt)}`
			color = Kit.RED
		elseif tool then
			fill = (player:GetAttribute("Charge") or 1) :: number
		elseif not isTouch then
			text = (player:GetAttribute("GunHint") or "") :: string -- Sidearm.luau
		end
		hint.Visible = text ~= "" and not isBusy
		hint.Text = text
		hint.TextColor3 = if held or burnt > 0 then color else Kit.WHITE
		gauge.Visible = fill ~= nil and not isBusy
		if fill then
			gaugeFill.Size = UDim2.fromScale(fill, 1)
			gaugeFill.BackgroundColor3 = color
		end
		button.Visible = isTouch and not isBusy and held == nil and tool ~= nil
		-- Clear of Roblox's jump button, which is larger on a tablet.
		button.Position = if math.min(view.X, view.Y) > 500 then UDim2.new(1, -230, 1, -150) else UDim2.new(1, -138, 1, -120)
		if isBusy and isDown then
			setDown(false)
		end
	end)
end

return HazardHud
