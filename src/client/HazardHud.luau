--!strict
-- Trouble in the room (server/Hazards.luau): where it is, what to do about it
-- in two or three words, the action button, and the sounds it makes. It has its
-- marker once it is the nearest thing to do and the player is close (Nearest.luau).
-- Until then it is in the line at the top (CrisisHud.luau).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local DutyHud = require(script.Parent.DutyHud)
local Kit = require(script.Parent.ScreenKit)
local More = require(script.Parent.MoreHazardsHud)
local Nearest = require(script.Parent.Nearest)
local Pack = require(script.Parent.Pack)
local PhaseHud = require(script.Parent.PhaseHud)
local Sounds = require(script.Parent.Sounds)

type Item = { id: number, kind: string, x: number, y: number, z: number, endsAt: number, level: number, what: string? }
type Marker = { frame: Frame, title: TextLabel, note: TextLabel, bar: Frame, stroke: UIStroke, scale: UIScale }

local LOOKS: { [string]: { title: string, note: string, color: Color3 } } = {
	Fire = { title = "FIRE", note = "SPRAY IT", color = Color3.fromRGB(255, 120, 40) },
	Bomber = { title = "BOMBER", note = "SHOOT IT DOWN", color = Color3.fromRGB(255, 70, 60) },
	Spy = { title = "SPY DRONE", note = "SHOOT IT DOWN", color = Color3.fromRGB(190, 225, 255) },
	Siege = { title = "THE DOOR", note = "LEAN ON IT", color = Color3.fromRGB(215, 222, 230) },
	Flood = { title = "FLOOD", note = "TURN BOTH WHEELS", color = Color3.fromRGB(70, 205, 215) },
	Eye = { title = "THE EYE", note = "CUT ITS POWER", color = Color3.fromRGB(255, 178, 70) },
	Cable = { title = "LIVE CABLE", note = "HOLD THE SWITCH", color = Color3.fromRGB(130, 200, 255) },
	Gale = { title = "GALE", note = "STOP THE FAN", color = Color3.fromRGB(214, 206, 184) },
	Cell = { title = "FUEL CELL", note = "GET IT OUTSIDE", color = Color3.fromRGB(255, 190, 70) },
}
-- Short names for the line at the top.
local NAMES: { [string]: string } = {
	Fire = "FIRE",
	Bomber = "BOMBER",
	Spy = "SPY",
	Siege = "DOOR",
	Flood = "FLOOD",
	Eye = "EYE",
	Cable = "CABLE",
	Gale = "FAN",
	Cell = "FUEL CELL",
}
-- From how far off each has its marker. A drone is shot at from further away.
local NEAR, NEAR_DRONE = 26, 60
local OUTSIDE = Vector3.new(0, 4, 43)
local BANGS = { "rbxassetid://9113432336", "rbxassetid://9113431774", "rbxassetid://9113431334" }
local CRACKLE = "rbxassetid://9112747580"
local ROAR = "rbxassetid://9119414082"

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
		local f = Kit.frame(over, 0, 0, 158, 46, Kit.INK, 0.2)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Visible = false
		corner(f, 5)
		local scale = Instance.new("UIScale")
		scale.Parent = f
		local title = Kit.text(f, 10, 3, 140, 20, 18, info.color)
		local note = Kit.text(f, 10, 22, 140, 16, 13, Kit.WHITE)
		note.Text = info.note
		markers[kind] = {
			frame = f,
			title = title,
			note = note,
			bar = Kit.frame(f, 0, 42, 158, 4, info.color),
			stroke = Kit.stroke(f, info.color, 0.2, 2),
			scale = scale,
		}
	end

	-- WHAT THE HANDS CAN DO
	local hands = layer("HazardHands", 7, Enum.ScreenInsets.DeviceSafeInsets)
	local hint = Kit.centered(hands, 0, 0, 340, 26, 18, Kit.WHITE)
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -128)
	hint.TextStrokeTransparency = 0.4
	hint.Visible = false
	local gauge = Kit.frame(hands, 0, 0, 220, 10, Kit.INK, 0.25)
	gauge.AnchorPoint = Vector2.new(0.5, 1)
	gauge.Position = UDim2.new(0.5, 0, 1, -114)
	gauge.Visible = false
	corner(gauge, 5)
	local gaugeFill = Kit.frame(gauge, 0, 0, 0, 0, Kit.CYAN)
	gaugeFill.Size = UDim2.fromScale(1, 1)
	corner(gaugeFill, 5)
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
	local fireLoops = { loop(CRACKLE, fireSpot, 0.8, 1.5), loop(ROAR, fireSpot, 0.6, 1.25) }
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
				-- Low and close by only: there can be six of them.
				local spot = emitter(body, 4)
				spot.DistanceAttenuationBounds = NumberRange.new(4, 45)
				Pack.loop("CarWhine", spot, 0.12, 1.1 + math.random() * 0.15)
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
		local isBlind = ((round:GetAttribute("Blind") or 0) :: number) > time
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
		local taken: { Vector2 } = {}
		local tags = player.PlayerGui:FindFirstChild("CrisisMarkers")
		if tags and #items > 0 then
			for _, tag in tags:GetChildren() do
				if tag:IsA("Frame") and tag.Visible then
					table.insert(taken, Vector2.new(tag.Position.X.Offset, tag.Position.Y.Offset))
				end
			end
		end
		local isHunt = PhaseHud.isHunt(round)
		local wrong: { Nearest.Hazard } = {}
		for _, item in items do
			local marker = markers[item.kind]
			local info = LOOKS[item.kind]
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
			local moreSpot, moreNote = More.mark(item.kind)
			spot = moreSpot or spot
			if not isHunt then
				table.insert(wrong, {
					id = item.id,
					kind = item.kind,
					name = NAMES[item.kind],
					at = spot,
					near = if isDrone then NEAR_DRONE else NEAR,
					isMine = (item.kind == "Cell" and held ~= nil) or moreNote ~= nil and (moreNote == "PLUG IT IN" or player:GetAttribute("Grip") == true),
					endsAt = item.endsAt,
					level = item.level,
					color = info.color,
				})
				if Nearest.hazard ~= item.id then
					continue
				end
			end
			seen[item.kind] = true
			marker.frame.Visible = not isBusy and not isBlind
			-- On a phone the note still comes out at 12 pixels or more.
			marker.scale.Scale = if isSmall then 0.85 else 1
			marker.note.TextSize = if isSmall then 15 else 13
			local at = camera:WorldToViewportPoint(spot)
			local away = Vector2.new(at.X, at.Y) - middle
			if at.Z < 0 then
				away = -away
				away = (if away.Magnitude < 1 then Vector2.yAxis else away.Unit) * view.Magnitude
			end
			local put = DutyHud.place(away, Vector2.new(162, 50) * marker.scale.Scale, view)
			-- Clear of the tags already there (CrisisHud.luau's, and ours).
			local tall = 52 * marker.scale.Scale
			local wide = 166 * marker.scale.Scale
			for _ = 1, 4 do
				local isClear = true
				for _, other in taken do
					if math.abs(other.X - put.X) < wide and math.abs(other.Y - put.Y) < tall then
						put = Vector2.new(put.X, other.Y + tall)
						isClear = false
					end
				end
				if isClear then
					break
				end
			end
			table.insert(taken, put)
			marker.frame.Position = UDim2.fromOffset(put.X, put.Y)
			-- What failed, while it only smokes. What a bomber is going for.
			local title = if item.kind == "Fire" and item.what then item.what else info.title
			marker.title.Text = if item.endsAt > 0 then `{title}  {math.max(0, math.ceil(item.endsAt - time))}` else title
			marker.note.Text = if item.kind == "Cell" and held
				then "THROUGH HERE"
				elseif item.kind == "Bomber" and item.what then `HEADS FOR {item.what}`
				else moreNote or info.note
			marker.bar.Size = UDim2.fromOffset(158 * math.clamp(item.level, 0, 1), 4)
		end
		Nearest.hazards = wrong
		for kind, marker in markers do
			if not seen[kind] then
				marker.frame.Visible = false
			end
		end

		-- Hands
		local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local press = if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then "RT" else "CLICK"
		local tool = player:GetAttribute("Tool")
		local burnt = ((player:GetAttribute("BurntUntil") or 0) :: number) - time
		local text, fill, color = "", nil :: number?, Kit.CYAN
		if held then
			fill = 1 - math.clamp((time - (held :: number)) / ((player:GetAttribute("HoldSeconds") or 4) :: number), 0, 1)
			color = Kit.AMBER:Lerp(Kit.RED, 1 - (fill :: number))
			text = if (fill :: number) < 0.45 then "TOO HOT! PASS IT ON" else "RUN"
		elseif burnt > 0 then
			text = `HANDS BURNT  {math.ceil(burnt)}`
			color = Kit.RED
		elseif tool then
			fill = (player:GetAttribute("Charge") or 1) :: number
			text = if isTouch then "" else `HOLD {press}: SPRAY`
		elseif not isTouch then
			text = (player:GetAttribute("GunHint") or "") :: string -- Sidearm.luau
		end
		local warning = More.warning()
		if warning and not held then
			text, color = warning, Kit.RED
		end
		hint.Visible = text ~= "" and not isBusy
		hint.Text = text
		hint.TextColor3 = if held or warning or burnt > 0 then color else Kit.WHITE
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
