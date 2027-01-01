--!strict
-- The strike (server/Sortie.luau), for whoever is on it: one marker, a small strip
-- with the state of the core once it is on its way, and the sounds of the guards.
-- Where the marker goes is in shared/NestRules.luau. Also the lights up the launch
-- tower, once the rocket has its last part.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Hideouts = require(ReplicatedStorage.Shared.Hideouts)
local NestRules = require(ReplicatedStorage.Shared.NestRules)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local Hurt = require(script.Parent.Hurt)
local Kit = require(script.Parent.ScreenKit)
local Markers = require(script.Parent.Markers)
local Pack = require(script.Parent.Pack)
local Sounds = require(script.Parent.Sounds)

type Spot = { x: number, y: number, z: number }
type Data = {
	id: number,
	part: string,
	stage: string,
	condition: number,
	at: Spot,
	ramp: Spot?, -- where to go over the water
	shut: string?, -- the way that EON has blocked, "JUMP" or "ROUND"
	carrier: number,
	place: string,
	drones: number,
	hasLeft: boolean,
	guards: number?,
	allowed: number?,
	pulled: number?,
	mission: Hideouts.View?,
	fight: string?,
	isFree: boolean?,
	isLost: boolean?, -- `at` is only the middle of the circle on the wall
	box: Spot?,
	blowsIn: number?, -- seconds until what sticks to the car goes off
}

local HOME = Vector3.new(0, 0, 50)
local AWAY = 70
local DOOR = Vector3.new(0, 3, 34) -- the garage
local BY_DOOR = 30
local BY_BOX, BY_MACHINE, BY_MIDDLE = 24, 46, 70
local WIDE = 176 -- the marker
local NARROW = 64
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

-- In the hall, or in the water room and the server room beside it.
local function isIndoors(at: Vector3): boolean
	return (math.abs(at.X) < 42.5 and math.abs(at.Z) < 34.5) or (at.X > 42 and at.X < 85 and at.Z > -25 and at.Z < 24 and at.Y < 19)
end

-- THE LAUNCH TOWER -----------------------------------------------------------------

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
	end)
	task.spawn(function()
		local signal = round:WaitForChild("SortieAction") :: RemoteEvent
		local swarm = Workspace:WaitForChild("Sorties"):WaitForChild("Swarm")
		local car = Workspace:WaitForChild("Car") :: Model
		local data: Data? = nil

		-- THE STRIP: on the left, and on a phone on the right.
		local gui = layer("SortieHud", 6, Enum.ScreenInsets.DeviceSafeInsets)
		gui.Enabled = false
		local strip = Kit.frame(gui, 0, 0, 150, 42, Kit.INK, 0.25)
		strip.AnchorPoint = Vector2.new(0, 0.5)
		strip.Position = UDim2.new(0, 10, 0.3, 0)
		corner(strip, 5)
		local stripScale = Instance.new("UIScale")
		stripScale.Parent = strip
		local title = Kit.text(strip, 10, 4, 110, 20, 17, Kit.RED)
		local bar = Kit.frame(strip, 10, 28, 130, 6, Kit.ROW)
		local fill = Kit.frame(bar, 0, 0, 0, 6, Kit.GREEN)

		-- THE MARKER
		local over = layer("SortieMarker", 4, Enum.ScreenInsets.None)
		local marker = Kit.frame(over, 0, 0, NARROW, 26, Kit.INK, 0.35)
		marker.AnchorPoint = Vector2.new(0.5, 0.5)
		marker.Visible = false
		corner(marker, 5)
		Kit.stroke(marker, Kit.CYAN, 0.4, 1)
		local markerScale = Instance.new("UIScale")
		markerScale.Parent = marker
		-- Only how far. What to do there is for them to see: no "take the jump", no "go
		-- round" (Samuel, Dec 24).
		local distance = Kit.centered(marker, 4, 4, NARROW - 8, 18, 16, Kit.WHITE)
		distance.TextWrapped = false

		local function isBusy(): boolean
			return player:GetAttribute("InPanel") == true or player:GetAttribute("InScene") == true
		end

		-- What flies has a sound, and so does hitting it. Each comes from where the
		-- guard is, and the old one plays until the recording has loaded.
		local shotAt = -100
		local function from(core: Instance, name: string, spare: string)
			if core:IsA("BasePart") and not Foley.at(name, core.Position) then
				Sounds.play(spare)
			end
		end
		swarm.ChildAdded:Connect(function(child: Instance)
			local core = if child.Name == "Drone" then child:WaitForChild("Body", 5) else nil
			if not core then
				return
			end
			-- A guard with its line on you (server/Nest.luau).
			local wasMine = false
			child:GetAttributeChangedSignal("Aim"):Connect(function()
				local how = child:GetAttribute("Aim")
				local isMine = child:GetAttribute("Target") == player.UserId
				if how == "Follow" and isMine then
					from(core, "GuardAim", "Tick")
				elseif how == "Lock" and isMine then
					wasMine = true
					from(core, "GuardLock", "Alert")
				elseif how == "Fire" then
					local root = body()
					if root and core:IsA("BasePart") and (core.Position - root.Position).Magnitude < 90 then
						from(core, "GuardShot", "Bolt")
						if wasMine then
							-- Meant for you, and it hit something else.
							task.delay(0.15, function()
								if os.clock() - shotAt > 0.5 then
									Foley.at("GuardMiss", root.Position)
								end
							end)
						end
					end
					wasMine = false
				end
			end)
			local emitter = Instance.new("AudioEmitter")
			emitter.AudioInteractionGroup = "Rogue"
			emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
			emitter.DistanceAttenuationBounds = NumberRange.new(10, 80)
			emitter.Parent = core
			Pack.loop("CarWhine", emitter, 0.18, 1.1 + math.random() * 0.15)
			child:GetAttributeChangedSignal("Hits"):Connect(function()
				local root = body()
				if root and core:IsA("BasePart") and (core.Position - root.Position).Magnitude < 60 then
					from(core, if child:GetAttribute("Hits") == 2 then "DroneSmash" else "DroneHit", "Thunk")
				end
			end)
		end)
		-- The shot itself: there and gone.
		local function tracer(at: Vector3, to: Vector3)
			local p = Instance.new("Part")
			p.Anchored = true
			p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
			p.Material = Enum.Material.Neon
			p.Color = Color3.fromRGB(255, 214, 190)
			p.Size = Vector3.new(0.16, 0.16, math.max(0.1, (to - at).Magnitude))
			p.CFrame = CFrame.lookAt((at + to) / 2, to)
			p.Parent = Workspace
			Debris:AddItem(p, 0.09)
		end
		local hasRolled = 0
		signal.OnClientEvent:Connect(function(what: unknown, at: unknown, to: unknown)
			if what == "Missed" then
				-- Into the river, sitting in it: the splash is in the world (WorldSounds.luau).
				if car:GetAttribute("Sunk") ~= true then
					Sounds.play("Bad")
				end
				Cinema.flash(Color3.fromRGB(150, 160, 175), 0.7)
				Cinema.shake(0.5)
				return
			end
			if what == "Tracer" then
				if typeof(at) == "Vector3" and typeof(to) == "Vector3" then
					-- Out of the gun under it, not out of its middle.
					local gun = at - Vector3.new(0, 0.4, 0)
					tracer(gun + (to - gun).Unit * 1.3, to)
				end
				return
			end
			if what == "Shot" then
				shotAt = os.clock()
				Sounds.play("Shot")
				Cinema.shake(0.6)
				if not Hurt.ENABLED then -- that shows it, and from which side
					Cinema.flash(ALARM, 0.45)
				end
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
			elseif what == "Broken" then
				Sounds.play("Bad")
				Cinema.shake(0.9)
			elseif what == "Rolled" then
				hasRolled += 1
				Sounds.play("Good")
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
			if current.id ~= lastId then
				lastId = current.id
				lastPlace = current.place
			elseif current.place ~= lastPlace then
				lastPlace = current.place
				Sounds.play(if current.place == "Hand" then "PickUp" elseif current.place == "Car" or current.place == "Truck" then "Good" else "Drop")
			end
		end
		round:GetAttributeChangedSignal("Sortie"):Connect(read)
		read()

		local function rollKeys(): string
			local kind = UserInputService.PreferredInput
			return if kind == Enum.PreferredInput.Touch then "HOP, THEN ROLL" elseif kind == Enum.PreferredInput.Gamepad then "A, THEN LB OR RB" else "SPACE, THEN Q OR E"
		end

		-- Where this player should go.
		local function goal(current: Data, root: BasePart, humanoid: Humanoid): Vector3?
			-- The car first: without it nobody gets anywhere.
			local isDriving = car:GetAttribute("DriverId") == player.UserId
			if current.blowsIn and isDriving then
				return car:GetPivot().Position
			elseif car:GetAttribute("Broken") == true and current.hasLeft and flat(car:GetPivot().Position, root.Position) < 60 then
				return car:GetPivot().Position
			end
			-- The truck or one of the town's: the one with the core on it, or the one they sit in.
			local seat = humanoid.SeatPart
			local truck: Instance? = nil
			for _, tag in { "ArmyTruck", "TownCar" } do
				for _, model in CollectionService:GetTagged(tag) do
					if model:GetAttribute("Loaded") or (current.place ~= "Truck" and seat and seat:IsDescendantOf(model)) then
						truck = model
					end
				end
			end
			local isInCar = car:GetAttribute("DriverId") == player.UserId or car:GetAttribute("PassengerId") == player.UserId
			local isInTruck = seat ~= nil and truck ~= nil and seat:IsDescendantOf(truck)
			local isRiding = isInCar or isInTruck
			local ramp = current.ramp
			local mission = current.mission
			local isFar = flat(root.Position, HOME) > AWAY and not isIndoors(root.Position)
			-- What this place asks for comes first, for whoever is on it.
			if mission and not current.fight and current.hasLeft and current.stage == "Fetch" and current.place == "Stand" and (isRiding or (isFar and humanoid.SeatPart == nil)) then
				local machine = Vector3.new(current.at.x, current.at.y, current.at.z)
				local way = Hideouts.where(mission, {
					isRiding = isRiding,
					isPassenger = car:GetAttribute("PassengerId") == player.UserId,
					isIn = flat(root.Position, machine) < Hideouts.HOLD.RING + 8,
					hasJump = ramp ~= nil and isInCar,
					shut = current.shut,
					guards = current.guards or 0,
					pulled = current.pulled or 0,
					allowed = current.allowed or 0,
				})
				if way == "At" and mission.at then
					return Vector3.new(mission.at.x, mission.at.y, mission.at.z)
				elseif way == "Jump" and ramp then
					return Vector3.new(ramp.x, ramp.y, ramp.z)
				elseif way == "Car" then
					return car:GetPivot().Position
				elseif way then
					return machine
				end
			end
			local where = NestRules.where({
				hasLeft = current.hasLeft,
				stage = current.stage,
				isLoose = current.place == "Ground",
				guards = current.guards or 0,
				pulled = current.pulled or 0,
				allowed = current.allowed or 0,
				hasJump = ramp ~= nil and isInCar and current.stage ~= "Carry",
				isCarrier = current.carrier == player.UserId,
				isRiding = isRiding,
				isSeated = humanoid.SeatPart ~= nil and not isRiding,
				isOut = isFar,
				fight = current.fight,
				isFree = current.isFree,
				isLost = current.isLost,
				isClose = flat(root.Position, Vector3.new((current.box or current.at).x, 0, (current.box or current.at).z)) < (if current.isLost then BY_MIDDLE elseif current.box then BY_BOX else BY_MACHINE),
				isByDoor = not isIndoors(root.Position) or (root.Position - DOOR).Magnitude < BY_DOOR,
			})
			if where == "Car" then
				local isOnTruck = current.place == "Truck" and truck ~= nil and truck:IsA("PVInstance")
				return if isOnTruck then (truck :: PVInstance):GetPivot().Position else car:GetPivot().Position
			elseif where == "Jump" and ramp then
				return Vector3.new(ramp.x, ramp.y, ramp.z)
			elseif where == "Machine" then
				return Vector3.new(current.at.x, current.at.y, current.at.z)
			elseif where == "Box" then
				local box = current.box or current.at
				return Vector3.new(box.x, box.y, box.z)
			elseif where == "Home" then
				return HOME
			end
			return nil
		end

		RunService.RenderStepped:Connect(function()
			local current = data
			local camera = Workspace.CurrentCamera
			local root, humanoid = body()
			local isShown = current ~= nil and not isBusy() and round:GetAttribute("State") ~= "Result"
			-- Not before there is a core to look after.
			-- In the car it is the car's own state, for as long as that is what gets hit.
			local isAboard = car:GetAttribute("DriverId") == player.UserId or car:GetAttribute("PassengerId") == player.UserId
			local hull = (car:GetAttribute("Hull") or 100) :: number
			local hasCore = current ~= nil and current.stage ~= "Fetch"
			local isCar = hull > 0 and (isAboard or (hull < 100 and not hasCore and humanoid ~= nil and flat((root :: BasePart).Position, car:GetPivot().Position) < 25))
			gui.Enabled = isShown and (hasCore or (isCar and hull < 100))
			if not current or not isShown or not camera then
				marker.Visible = false
				return
			end
			local view = camera.ViewportSize
			local isSmall = view.Y < 500
			stripScale.Scale = if isSmall then 0.8 else 1
			strip.AnchorPoint = Vector2.new(if isSmall then 1 else 0, 0.5)
			strip.Position = UDim2.new(if isSmall then 1 else 0, if isSmall then -10 else 10, 0.3, 0)
			markerScale.Scale = if isSmall then 0.75 else 1

			title.Text = if isCar then "CAR" else "CORE"
			title.TextColor3 = if isCar then Kit.WHITE else Kit.RED
			local share = math.clamp((if isCar then hull else current.condition) / 100, 0, 1)
			fill.Size = UDim2.new(share, 0, 1, 0)
			fill.BackgroundColor3 = if share > 0.6 then Kit.GREEN elseif share > 0.3 then Kit.AMBER else Kit.RED

			local at: Vector3? = nil
			if root and humanoid then
				at = goal(current, root, humanoid)
			end
			marker.Visible = at ~= nil
			if at and root then
				-- A charge on the car is the one thing there are only seconds for, and the keys
				-- for it are shown until it has worked once.
				local charge = if car:GetAttribute("DriverId") == player.UserId then current.blowsIn else nil
				local keys = if charge and hasRolled < 1 then `  {rollKeys()}` else ""
				distance.Text = if charge then `{charge}{keys}` else tostring(math.round(flat(root.Position, at)))
				local wide = if keys ~= "" then WIDE else NARROW
				local high = 26
				marker.Size = UDim2.fromOffset(wide, high)
				distance.Size = UDim2.fromOffset(wide - 8, 18)
				local middle = view / 2
				local seen = camera:WorldToViewportPoint(Markers.toward(root.Position, at) + Vector3.new(0, 6, 0))
				local way = Vector2.new(seen.X, seen.Y) - middle
				if seen.Z < 0 then
					way = -way
					way = (if way.Magnitude < 1 then Vector2.yAxis else way.Unit) * view.Magnitude
				end
				local put = Markers.place(way, Vector2.new(wide + 4, high + 4) * markerScale.Scale, view)
				-- Not behind the strip. It goes under it.
				local size = Vector2.new(wide, high) * markerScale.Scale / 2
				local from, to = strip.AbsolutePosition, strip.AbsolutePosition + strip.AbsoluteSize
				local at0 = marker.AbsolutePosition - Vector2.new(marker.Position.X.Offset, marker.Position.Y.Offset) + size
				local spot = put + at0
				if strip.Visible and spot.X - size.X < to.X and spot.X + size.X > from.X and spot.Y - size.Y < to.Y and spot.Y + size.Y > from.Y then
					put += Vector2.new(0, to.Y + size.Y + 8 - spot.Y)
				end
				marker.Position = UDim2.fromOffset(put.X, put.Y)
			end
		end)
	end)
end

return SortieHud
