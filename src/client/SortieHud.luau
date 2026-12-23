--!strict
-- The drive out for a rocket part (server/Sortie.luau): a small strip with its
-- clock and the state of the case, one marker for whoever is on it, the swing at
-- the drones, and a card once it is over. Also the lights up the launch tower,
-- and what a flight with too few parts feels like from inside.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local DutyHud = require(script.Parent.DutyHud)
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

		-- THE STRIP: at the side the list of strikes is not on.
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

		local function isBusy(): boolean
			return player:GetAttribute("InPanel") == true or player:GetAttribute("InScene") == true
		end

		-- What flies has a sound, and so does hitting it.
		swarm.ChildAdded:Connect(function(child: Instance)
			local core = if child.Name == "Drone" then child:WaitForChild("Body", 5) else nil
			if not core then
				return
			end
			local emitter = Instance.new("AudioEmitter")
			emitter.AudioInteractionGroup = "Rogue"
			emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
			emitter.DistanceAttenuationBounds = NumberRange.new(6, 70)
			emitter.Parent = core
			Pack.loop("CarWhine", emitter, 0.16, 1.1 + math.random() * 0.15)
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
				return
			end
			local view = camera.ViewportSize
			local isSmall = view.Y < 500
			stripScale.Scale = if isSmall then 0.8 else 1
			-- On a phone the list of strikes has the left side.
			strip.AnchorPoint = Vector2.new(if isSmall then 1 else 0, 0.5)
			strip.Position = UDim2.new(if isSmall then 1 else 0, if isSmall then -10 else 10, 0.3, 0)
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
				local seen = camera:WorldToViewportPoint(at + Vector3.new(0, 6, 0))
				local way = Vector2.new(seen.X, seen.Y) - middle
				if seen.Z < 0 then
					way = -way
					way = (if way.Magnitude < 1 then Vector2.yAxis else way.Unit) * view.Magnitude
				end
				local put = DutyHud.place(way, Vector2.new(154, 46) * markerScale.Scale, view)
				marker.Position = UDim2.fromOffset(put.X, put.Y)
			end

		end)
	end)
end

return SortieHud
