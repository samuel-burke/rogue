--!strict
-- The drive out for a rocket part (server/Sortie.luau): a small strip with its
-- clock and the state of the case, one marker for whoever is on it, the swing at
-- the drones, and a card once it is over. Also the lights up the launch tower,
-- and what a flight with too few parts feels like from inside.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local Kit = require(script.Parent.ScreenKit)
local Pack = require(script.Parent.Pack)
local Sounds = require(script.Parent.Sounds)

type Spot = { x: number, y: number, z: number }
type Data = {
	id: number,
	part: string,
	title: string,
	stage: string,
	endsAt: number,
	condition: number,
	at: Spot,
	ramp: Spot?,
	carrier: number,
	place: string,
	drones: number,
	hasLeft: boolean,
}

local HOME = Vector3.new(0, 0, 50)
local AWAY = 70
local SWAT_REACH = 20
local SWING = "rbxassetid://522635514"
local HURRY = 10
local CARD_SECONDS = 3.5
local COLD = Color3.fromRGB(190, 226, 255)
local DULL = Color3.fromRGB(34, 44, 56)
local ALARM = Color3.fromRGB(255, 45, 30)

local player = Players.LocalPlayer
local SortieHud = {}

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

local function decode(value: unknown): any
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local ok, result = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	return if ok and type(result) == "table" then result else nil
end

local function body(): (BasePart?, Humanoid?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root, humanoid
	end
	return nil, nil
end

local function flat(a: Vector3, b: Vector3): number
	return ((a - b) * Vector3.new(1, 0, 1)).Magnitude
end

-- THE LAST FLIGHT ---------------------------------------------------------------

local function startFlight(round: Instance, rocket: Instance)
	local lamp = rocket:WaitForChild("CabinLamp") :: BasePart
	local light = lamp:FindFirstChildOfClass("PointLight")
	local calm = lamp.Color
	local isRed = false
	local was = Vector3.zero
	local klaxonAt = 0
	RunService.RenderStepped:Connect(function(dt: number)
		local _, humanoid = body()
		local seat = humanoid and humanoid.SeatPart
		local isAboard = seat ~= nil and seat.Name == "CrewSeat" and round:GetAttribute("FlightRough") == true
		local isFlying = false
		if seat and isAboard and dt > 0 then
			isFlying = (seat.Position - was).Magnitude / dt > 12
			was = seat.Position
		end
		-- On the pad and in orbit the light alone says it. In flight it shakes.
		local isAlarm = isAboard and (isFlying or round:GetAttribute("State") == "Satellite")
		if isAlarm then
			isRed = true
			local share = 0.35 + 0.65 * math.abs(math.sin(os.clock() * (if isFlying then 5 else 2)))
			local color = DULL:Lerp(ALARM, share)
			lamp.Color = color
			if light then
				light.Color = ALARM
				light.Brightness = 0.6 + share * 1.6
			end
		elseif isRed then
			isRed = false
			lamp.Color = calm
			if light then
				light.Color = calm
				light.Brightness = 1.4
			end
		end
		if isFlying then
			if math.sin(os.clock() * 3.1) + math.sin(os.clock() * 7.3) > 0 then
				Cinema.shake(dt * 2.4)
			end
			if os.clock() > klaxonAt then
				klaxonAt = os.clock() + 4
				Sounds.play("Klaxon")
			end
		end
	end)
end

-- Runs up the tower once guidance is aboard.
local function startTower(round: Instance, rocket: Instance)
	local folder = rocket:WaitForChild("TowerRun")
	task.spawn(function()
		local step = 0
		while true do
			task.wait(0.16)
			local parts = round:GetAttribute("RocketParts")
			if type(parts) ~= "string" or not string.find(parts, "GUIDANCE", 1, true) then
				continue
			end
			step = step % 11 + 1
			for _, p in folder:GetChildren() do
				local index = tonumber(p.Name)
				if index and p:IsA("BasePart") then
					local behind = step - index
					p.Color = if behind >= 0 and behind < 3 then COLD:Lerp(DULL, behind / 3) else DULL
				end
			end
		end
	end)
end

local started = false
function SortieHud.start(round: Instance)
	if started then
		return
	end
	started = true
	task.spawn(function()
		local rocket = Workspace:WaitForChild("Rocket")
		startTower(round, rocket)
		startFlight(round, rocket)
	end)
	task.spawn(function()
		local signal = round:WaitForChild("SortieAction") :: RemoteEvent
		local swarm = Workspace:WaitForChild("Sorties"):WaitForChild("Swarm")
		local car = Workspace:WaitForChild("Car") :: Model
		local data: Data? = nil

		-- THE STRIP: at the left, where nothing else is.
		local gui = layer("SortieHud", 6, Enum.ScreenInsets.DeviceSafeInsets)
		gui.Enabled = false
		local strip = Kit.frame(gui, 0, 0, 176, 50, Kit.INK, 0.25)
		strip.AnchorPoint = Vector2.new(0, 0.5)
		strip.Position = UDim2.new(0, 10, 0.3, 0)
		corner(strip, 5)
		local stripScale = Instance.new("UIScale")
		stripScale.Parent = strip
		local title = Kit.text(strip, 10, 4, 110, 20, 17, Kit.CYAN)
		title.TextWrapped = false
		local clock = Kit.text(strip, 116, 4, 50, 20, 19, Kit.WHITE)
		clock.TextXAlignment = Enum.TextXAlignment.Right
		local caseLabel = Kit.text(strip, 10, 27, 44, 14, 13, Kit.DIM)
		caseLabel.Text = "CASE"
		local bar = Kit.frame(strip, 52, 31, 114, 6, Kit.ROW)
		local fill = Kit.frame(bar, 0, 0, 0, 6, Kit.GREEN)

		-- THE MARKER
		local over = layer("SortieMarker", 4, Enum.ScreenInsets.None)
		local marker = Kit.frame(over, 0, 0, 150, 42, Kit.INK, 0.2)
		marker.AnchorPoint = Vector2.new(0.5, 0.5)
		marker.Visible = false
		corner(marker, 5)
		Kit.stroke(marker, Kit.CYAN, 0.2, 2)
		local markerScale = Instance.new("UIScale")
		markerScale.Parent = marker
		local note = Kit.centered(marker, 4, 3, 142, 20, 17, Kit.WHITE)
		note.TextWrapped = false
		local distance = Kit.centered(marker, 4, 22, 142, 16, 14, Kit.CYAN)

		-- THE CARD
		local cardGui = layer("SortieCard", 44, Enum.ScreenInsets.DeviceSafeInsets)
		cardGui.Enabled = false
		local card = Kit.frame(cardGui, 0, 0, 280, 74, Kit.INK, 0.15)
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.Position = UDim2.fromScale(0.5, 0.36)
		corner(card, 6)
		local cardStroke = Kit.stroke(card, Kit.GREEN, 0.1, 2)
		local cardTitle = Kit.centered(card, 8, 8, 264, 34, 28, Kit.GREEN)
		Kit.fit(cardTitle)
		local cardNote = Kit.centered(card, 8, 44, 264, 20, 17, Kit.WHITE)

		-- SWATTING
		local hands = layer("SortieHands", 8, Enum.ScreenInsets.DeviceSafeInsets)
		local button = Instance.new("TextButton")
		button.Name = "Swat"
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Position = UDim2.new(1, -138, 1, -120)
		button.Size = UDim2.fromOffset(78, 78)
		button.BackgroundColor3 = Color3.fromRGB(190, 48, 32)
		button.BackgroundTransparency = 0.2
		button.TextColor3 = Kit.WHITE
		button.TextSize = 17
		button.FontFace = Kit.BOLD
		button.Text = "SWAT"
		button.Visible = false
		corner(button, 39)
		Kit.stroke(button, Kit.WHITE, 0.4, 2)
		button.Parent = hands
		local hint = Kit.centered(hands, 0, 0, 240, 24, 18, Kit.WHITE)
		hint.AnchorPoint = Vector2.new(0.5, 1)
		hint.Position = UDim2.new(0.5, 0, 1, -128)
		hint.TextStrokeTransparency = 0.4
		hint.Visible = false

		local function isBusy(): boolean
			return player:GetAttribute("InPanel") == true or player:GetAttribute("InScene") == true
		end
		local function canSwat(): boolean
			local root, humanoid = body()
			if not data or isBusy() or not root or not humanoid then
				return false
			end
			if humanoid.SeatPart and humanoid.SeatPart:IsA("VehicleSeat") then
				return false
			end
			for _, child in swarm:GetChildren() do
				local core = if child.Name == "Drone" and child:GetAttribute("Hits") ~= 2 then child:FindFirstChild("Body") else nil
				if core and core:IsA("BasePart") and (core.Position - root.Position).Magnitude < SWAT_REACH then
					return true
				end
			end
			return false
		end
		local swungAt = 0
		local track: AnimationTrack? = nil
		local trackFor: Humanoid? = nil
		local function swing()
			local _, humanoid = body()
			if not humanoid or os.clock() - swungAt < 0.32 or not canSwat() then
				return
			end
			swungAt = os.clock()
			if trackFor ~= humanoid then
				local animator = humanoid:FindFirstChildOfClass("Animator")
				if animator then
					local animation = Instance.new("Animation")
					animation.AnimationId = SWING
					track = animator:LoadAnimation(animation)
					trackFor = humanoid
				end
			end
			if track then
				track:Play(0.05, 1, 1.6)
			end
			Cinema.kick(-4)
			signal:FireServer("Swat")
		end
		UserInputService.InputBegan:Connect(function(input, isHandled)
			if not isHandled and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2) then
				swing()
			end
		end)
		button.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				swing()
			end
		end)

		-- What flies has a sound, and so does hitting it.
		swarm.ChildAdded:Connect(function(child: Instance)
			local core = if child.Name == "Drone" then child:WaitForChild("Body", 5) else nil
			if not core then
				return
			end
			local emitter = Instance.new("AudioEmitter")
			emitter.AudioInteractionGroup = "Rogue"
			emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
			emitter.DistanceAttenuationBounds = NumberRange.new(9, 140)
			emitter.Parent = core
			Pack.loop("CarWhine", emitter, 0.55, 1.7 + math.random() * 0.3)
			child:GetAttributeChangedSignal("Hits"):Connect(function()
				local root = body()
				if root and core:IsA("BasePart") and (core.Position - root.Position).Magnitude < 60 then
					Sounds.play("Thunk")
				end
			end)
		end)
		signal.OnClientEvent:Connect(function(what: unknown, at: unknown)
			if what == "Missed" then
				Sounds.play("Bad")
				Cinema.flash(Color3.fromRGB(150, 160, 175), 0.7)
				Cinema.shake(0.5)
				return
			end
			local root = body()
			local away = if root and typeof(at) == "Vector3" then (root.Position - at).Magnitude else math.huge
			if away > 90 then
				return
			end
			if what == "Hit" then
				Sounds.play("Strike")
				Cinema.shake(0.75)
				Cinema.flash(Color3.fromRGB(255, 150, 110), 0.5)
			elseif what == "Latch" then
				Sounds.play("Bolt")
				Cinema.shake(0.3)
			end
		end)

		-- STATE
		local lastId = 0
		local lastPlace = ""
		local function read()
			data = decode(round:GetAttribute("Sortie")) :: Data?
			local current = data
			if not current then
				lastPlace = ""
				return
			end
			title.Text = current.title
			if current.id ~= lastId then
				lastId = current.id
				lastPlace = current.place
				Sounds.play("Klaxon")
			elseif current.place ~= lastPlace then
				lastPlace = current.place
				Sounds.play(if current.place == "Hand" then "PickUp" elseif current.place == "Car" or current.place == "Truck" then "Good" else "Drop")
			end
		end
		round:GetAttributeChangedSignal("Sortie"):Connect(read)
		read()

		local cardVersion = 0
		round:GetAttributeChangedSignal("SortieEnd"):Connect(function()
			local ending = decode(round:GetAttribute("SortieEnd"))
			if not ending then
				return
			end
			cardVersion += 1
			local mine = cardVersion
			local isWin = ending.result == "ABOARD"
			local color = if isWin then Kit.GREEN else Kit.RED
			cardTitle.Text = if isWin
				then `{ending.part} ABOARD`
				elseif ending.result == "LEFT" then "NOBODY WENT"
				elseif ending.result == "TIME" then "TOO LATE"
				else `{ending.part} LOST`
			cardTitle.TextColor3 = color
			cardStroke.Color = color
			cardNote.Text = `ROCKET {ending.count}/3`
			Sounds.play(if isWin then "Phase" else "Bad")
			cardGui.Enabled = true
			task.delay(CARD_SECONDS, function()
				if mine == cardVersion then
					cardGui.Enabled = false
				end
			end)
		end)

		-- Where this player should go, and in three words why.
		local function goal(current: Data, root: BasePart, humanoid: Humanoid): (Vector3?, string)
			local carAt = car:GetPivot().Position
			local at = Vector3.new(current.at.x, current.at.y, current.at.z)
			local isDriver = car:GetAttribute("DriverId") == player.UserId
			local isInCar = isDriver or car:GetAttribute("PassengerId") == player.UserId
			local truck = Workspace:FindFirstChild("Truck")
			local isInTruck = humanoid.SeatPart ~= nil and truck ~= nil and humanoid.SeatPart:IsDescendantOf(truck)
			if current.carrier == player.UserId then
				return carAt, "LOAD IT"
			elseif isInCar and current.stage ~= "Carry" then
				local ramp = current.ramp
				if ramp then
					return Vector3.new(ramp.x, ramp.y, ramp.z), "JUMP"
				end
				return at, if current.stage == "Fetch" then "TAKE IT" else "BRING IT HOME"
			elseif isInTruck and current.place == "Truck" then
				return at, "BRING IT HOME"
			elseif humanoid.SeatPart then
				return nil, ""
			elseif not current.hasLeft then
				return carAt, if car:GetAttribute("DriverId") == 0 then "TAKE THE CAR" else "RIDE ALONG"
			elseif flat(root.Position, HOME) > AWAY then
				if current.stage == "Fetch" then
					return at, "TAKE IT"
				elseif current.stage == "Home" then
					return carAt, "GET IN"
				end
			end
			return nil, ""
		end

		local ticked = 0
		RunService.RenderStepped:Connect(function()
			local current = data
			local camera = Workspace.CurrentCamera
			local root, humanoid = body()
			local isShown = current ~= nil and not isBusy() and round:GetAttribute("State") ~= "Result"
			gui.Enabled = isShown
			if not current or not isShown or not camera then
				marker.Visible = false
				button.Visible = false
				hint.Visible = false
				return
			end
			local view = camera.ViewportSize
			local isSmall = view.Y < 500
			stripScale.Scale = if isSmall then 0.8 else 1
			markerScale.Scale = if isSmall then 0.75 else 1

			local left = math.max(0, math.ceil(current.endsAt - Workspace:GetServerTimeNow()))
			clock.Text = string.format("%d:%02d", left // 60, left % 60)
			local isHurry = left <= HURRY
			clock.TextColor3 = if isHurry then Kit.RED else Kit.WHITE
			local share = math.clamp(current.condition / 100, 0, 1)
			fill.Size = UDim2.new(share, 0, 1, 0)
			fill.BackgroundColor3 = if share > 0.6 then Kit.GREEN elseif share > 0.3 then Kit.AMBER else Kit.RED

			local at: Vector3?, words = nil, ""
			if root and humanoid then
				at, words = goal(current, root, humanoid)
				-- Only those out there hear it run down.
				if isHurry and left > 0 and left ~= ticked and flat(root.Position, HOME) > AWAY then
					Sounds.play("Tick")
				end
				ticked = left
			end
			marker.Visible = at ~= nil
			if at and root then
				note.Text = words
				distance.Text = tostring(math.round(flat(root.Position, at)))
				local middle = view / 2
				local reach = Vector2.new(math.max(middle.X - 96, 20), math.max(middle.Y - 78, 20))
				local seen = camera:WorldToViewportPoint(at + Vector3.new(0, 6, 0))
				local way = Vector2.new(seen.X, seen.Y) - middle
				if seen.Z < 0 then
					way = -way
					way = (if way.Magnitude < 1 then Vector2.yAxis else way.Unit) * view.Magnitude
				end
				local past = math.max(math.abs(way.X) / reach.X, math.abs(way.Y) / reach.Y, 1)
				local put = middle + way / past
				marker.Position = UDim2.fromOffset(put.X, put.Y)
			end

			local isReady = current.drones > 0 and canSwat()
			local preferred = UserInputService.PreferredInput
			local isTouch = preferred == Enum.PreferredInput.Touch
			button.Visible = isReady and isTouch
			hint.Visible = isReady and not isTouch
			hint.Text = if preferred == Enum.PreferredInput.Gamepad then "RT: SWAT IT" else "CLICK: SWAT IT"
		end)
	end)
end

return SortieHud
