--!strict
-- The army truck: slow, heavy and big enough for the whole crew. Two sit in the
-- cab and six on benches in the back. There is one. The vehicles of the
-- town (TownCars.luau) are run by the same code.
--
-- It works like the car (Car.luau). The whole truck is one welded assembly,
-- anchored while parked. Driven, it belongs to the driver's client, which runs
-- shared/TruckRide.luau; the server checks where it goes. If the driver leaves
-- while it is rolling, the server brakes it with the same code.
--
-- Truck.start()             builds it, once
-- Truck.reset()             empties it and puts it back
-- Truck.getSeated()         living players aboard, the driver first
-- Truck.root()              the part that everything is welded to
-- Truck.CargoSpots          three attachments on the bed, at the tail. Weld a
--                           case to Truck.root(), Massless and not colliding.
-- Truck.setDoor(name, on)   "DoorL", "DoorR" or "Tailgate". An opened one stays
--                           open until it is shut here or the truck drives off.
-- Truck.sink()              into the river (server/River.luau), until it is put back or
-- Truck.placeAt(at)         down somewhere: a point on the ground, facing its look
-- Truck.isSunk()
-- Truck.add(spec, parent)   one of the town's; gives back the same for that one

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Props = require(script.Parent.Props)
local River = require(ReplicatedStorage.Shared.River)
local Salvage = require(ReplicatedStorage.Shared.Salvage)
local Sinking = require(script.Parent.Sinking)
local VehicleHull = require(script.Parent.VehicleHull)
local TruckRide = require(ReplicatedStorage.Shared.TruckRide)

-- On the ground in the yard, nose to the south road.
local START = CFrame.new(-58, -0.1, 25) * CFrame.Angles(0, math.pi, 0)
local RIDE = TruckRide.RIDE_HEIGHT

local WEDGED_SPEED = 10 -- it can shake
local PARKED_SPEED = 3
local BOARD_SPEED = 6 -- nobody climbs onto a truck going faster than this
local BOARD_SECONDS = 0.4 -- the door is most of the way open
local DOOR_SECONDS = 1.3
local RESEAT_SECONDS = 0.2
local GHOST_SPEED = 4 -- faster than this it goes through people, not into them
local CHECK_SECONDS = 0.25

local SPEED_WINDOW = 0.5
local WINDOW_DISTANCE = 130 -- honest top speed covers about 26 in a window
local FLIPPED_SECONDS = 5 -- it rolls back over by itself well before this
local STOPPING_SECONDS = 6
local STUCK_SECONDS = 9
local STUCK_DISTANCE = 3
local EMPTY_SECONDS = 60
local FAR = 40 -- from its place
local NEARBY = 80 -- someone this close may be coming back to it

local GO, BACK, BRAKE = 1, 2, 4 -- pedal bits sent by the driver

-- On foot, aboard, parked and rolling. People aboard, or getting in or out,
-- never touch the truck. Rolling, it touches nobody.
local ON_FOOT, ABOARD, PARKED, ROLLING = "TruckOnFoot", "TruckAboard", "TruckParked", "TruckRolling"

local DARK = Color3.fromRGB(38, 40, 43)
local WOOD = Color3.fromRGB(94, 78, 56)
local LAMP = Color3.fromRGB(255, 236, 200)
local LAMP_OFF = Color3.fromRGB(196, 202, 208)
local TAIL = Color3.fromRGB(150, 30, 24)
local TAIL_BRAKE = Color3.fromRGB(255, 60, 40)
local TAIL_OFF = Color3.fromRGB(92, 22, 18)
local PAINT = Color3.fromRGB(82, 88, 66)
local RUBBER = Color3.fromRGB(22, 23, 24)
local BOLT = Color3.fromRGB(118, 120, 120)
local PANE = Color3.fromRGB(44, 58, 64)

---------------------------------------------------------------- the model's parts

-- Everything here is from the truck's own origin: the floor under its middle,
-- front -Z. The body, doors and wheels come from assets/doors. Without them the
-- truck is the one from the yard, all in one piece, and its wheels and doors are
-- put on it here from plain parts (PLAIN WHEELS and PLAIN DOORS).
local HAS_OWN_BODY = Props.has("TruckBody")
local BODY = if HAS_OWN_BODY then "TruckBody" else "ArmyTruck"
local FITTINGS = { "TruckCab", "TruckBenches", "TruckBench" }
type DoorInfo = { prop: string, pivot: Vector3?, axis: Vector3?, degrees: number?, handle: Vector3?, also: string? }
local DOORS: { [string]: DoorInfo } = {
	DoorL = {
		prop = "TruckDoorL",
		pivot = Vector3.new(-3.55, 4.9, -8.2),
		axis = Vector3.yAxis,
		degrees = -65,
		handle = Vector3.new(-3.9, 4, -5.6),
	},
	DoorR = {
		prop = "TruckDoorR",
		pivot = Vector3.new(3.55, 4.9, -8.2),
		axis = Vector3.yAxis,
		degrees = 65,
		handle = Vector3.new(3.9, 4, -5.6),
	},
	Tailgate = {
		prop = "TruckTailgate",
		pivot = Vector3.new(0, 3.3, 8.85),
		axis = Vector3.xAxis,
		degrees = 95,
		handle = Vector3.new(0, 3.8, 9.3),
	},
}
local WHEELS = {
	{ name = "FL", at = Vector3.new(-3.2, 1.5, -5.7) },
	{ name = "FR", at = Vector3.new(3.2, 1.5, -5.7) },
	{ name = "ML", at = Vector3.new(-3.2, 1.5, 3.5) },
	{ name = "MR", at = Vector3.new(3.2, 1.5, 3.5) },
	{ name = "RL", at = Vector3.new(-3.2, 1.5, 6.9) },
	{ name = "RR", at = Vector3.new(3.2, 1.5, 6.9) },
}

-- The driver is first. `turn` is in degrees: the benches face each other.
type SeatInfo = { name: string, at: Vector3, turn: number, door: string, lean: number? }
local SEATS: { SeatInfo } = {
	{ name = "DriverSeat", at = Vector3.new(-1.6, 3.6, -5.1), turn = 0, door = "DoorL" },
	{ name = "PassengerSeat", at = Vector3.new(1.6, 3.6, -5.1), turn = 0, door = "DoorR" },
	-- From the tail forward, left and right in turn.
	{ name = "BenchSeat", at = Vector3.new(-2.5, 3.6, 4.6), turn = -90, door = "Tailgate" },
	{ name = "BenchSeat", at = Vector3.new(2.5, 3.6, 4.6), turn = 90, door = "Tailgate" },
	{ name = "BenchSeat", at = Vector3.new(-2.5, 3.6, 1.8), turn = -90, door = "Tailgate" },
	{ name = "BenchSeat", at = Vector3.new(2.5, 3.6, 1.8), turn = 90, door = "Tailgate" },
	{ name = "BenchSeat", at = Vector3.new(-2.5, 3.6, -1), turn = -90, door = "Tailgate" },
	{ name = "BenchSeat", at = Vector3.new(2.5, 3.6, -1), turn = 90, door = "Tailgate" },
}

-- What one of them is: the truck, or one of the town's (server/TownCars.luau).
export type Spec = {
	kind: string,
	title: string,
	start: CFrame, -- on the ground
	shape: TruckRide.Shape,
	doors: { [string]: DoorInfo },
	seats: { SeatInfo },
	half: Vector3, -- to its side, its roof (from the root) and its end
}
local TRUCK: Spec = { kind = "Truck", title = "Army truck", start = START, shape = TruckRide.SHAPES.Truck, doors = DOORS, seats = SEATS, half = Vector3.new(3.7, 5.2, 8.9) }
local BED_TOP = 3.35
local CARGO_Z = 7.2

type Rider = {
	player: Player,
	humanoid: Humanoid,
	jumpHeight: number,
	jumpPower: number,
	locked: boolean,
	nextReseat: number,
}

type Data = {
	spec: Spec,
	model: Model,
	root: Part,
	seats: { Seat | VehicleSeat },
	solids: { BasePart },
	lamps: { BasePart },
	tails: { BasePart },
	beams: { SpotLight },
	riders: { [number]: Rider }, -- by seat
	reserved: { [number]: Player },
	busy: { [Player]: boolean }, -- getting in or out
	leaving: { [Player]: boolean }, -- the seat may still name them
	shutAt: { [string]: number },
	driver: Player?,
	pedal: number,
	turn: number, -- goes up at each reset
	group: string,
	motion: TruckRide.Motion,
	stopping: number?, -- since when the server has been braking it
	windowStart: Vector3,
	windowTime: number,
	flipped: number,
	holdUntil: number, -- ownership goes back to the driver after this
	stuckAt: Vector3,
	stuckFor: number,
	triedGo: boolean,
	triedBack: boolean,
	emptyFor: number,
	nextCheck: number,
	sinking: Sinking.Sinking?, -- in the river
}

local Truck = {}
local cargoSpots: { Attachment } = {}
Truck.CargoSpots = cargoSpots

local truck: Data? = nil
local others: { Data } = {} -- the town's

---------------------------------------------------------------- people

local function living(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if player.Parent ~= Players or not character or not humanoid or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	if not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function setGroup(character: Model?, group: string)
	for _, item in if character then character:GetDescendants() else {} do
		if item:IsA("BasePart") then
			item.CollisionGroup = group
		end
	end
end

local isWatching = false
local function watchPeople()
	if isWatching then
		return
	end
	isWatching = true
	for _, name in { ON_FOOT, ABOARD, PARKED, ROLLING } do
		if not PhysicsService:IsCollisionGroupRegistered(name) then -- Raid.luau may have been first
			PhysicsService:RegisterCollisionGroup(name)
		end
	end
	PhysicsService:CollisionGroupSetCollidable(ON_FOOT, ROLLING, false)
	PhysicsService:CollisionGroupSetCollidable(ABOARD, ROLLING, false)
	PhysicsService:CollisionGroupSetCollidable(ABOARD, PARKED, false)

	local function dress(character: Model)
		character.DescendantAdded:Connect(function(item)
			if item:IsA("BasePart") then
				item.CollisionGroup = ON_FOOT
			end
		end)
		setGroup(character, ON_FOOT)
	end
	local function welcome(player: Player)
		player.CharacterAdded:Connect(dress)
		if player.Character then
			dress(player.Character)
		end
	end
	Players.PlayerAdded:Connect(welcome)
	for _, player in Players:GetPlayers() do
		welcome(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		for _, self in if truck then { truck, table.unpack(others) } else others do
			self.busy[player] = nil
			self.leaving[player] = nil
		end
	end)
end

---------------------------------------------------------------- doors and lights

local function setDoor(self: Data, name: string, isOpen: boolean, seconds: number?)
	local info = self.spec.doors[name]
	if not info then
		return
	end
	if isOpen then
		local untilWhen = if seconds then os.clock() + seconds else math.huge
		self.shutAt[name] = math.max(self.shutAt[name] or 0, untilWhen)
	else
		self.shutAt[name] = nil
	end
	self.model:SetAttribute(name, isOpen)
	if info.also then
		self.model:SetAttribute(info.also, isOpen) -- the other leaf
	end
end

local function shutDoors(self: Data, isRolling: boolean)
	local now = os.clock()
	for name in self.spec.doors do
		local at = self.shutAt[name]
		if at and (now >= at or (at == math.huge and isRolling)) then
			setDoor(self, name, false)
		end
	end
end

local function setLights(self: Data)
	local on = self.driver ~= nil
	local braking = on and bit32.band(self.pedal, BRAKE) ~= 0
	local neon, plain = Enum.Material.Neon, Enum.Material.SmoothPlastic
	for _, lamp in self.lamps do
		lamp.Material = if on then neon else plain
		lamp.Color = if on then LAMP else LAMP_OFF
	end
	for _, tail in self.tails do
		tail.Material = if on then neon else plain
		tail.Color = if braking then TAIL_BRAKE elseif on then TAIL else TAIL_OFF
	end
	for _, beam in self.beams do
		beam.Enabled = on
	end
end

---------------------------------------------------------------- where it is

local function yawOf(cframe: CFrame): number
	local look = cframe.LookVector
	-- Nose straight up or down: use the roof to find the heading.
	if math.abs(look.Y) > 0.99 then
		look = cframe.UpVector * -math.sign(look.Y)
	end
	return math.atan2(-look.X, -look.Z)
end

local function isParked(self: Data): boolean
	local root = self.root
	if root.Anchored or self.sinking then
		return true
	end
	if root.AssemblyLinearVelocity.Magnitude > PARKED_SPEED or root.CFrame.UpVector.Y < 0.85 then
		return false
	end
	return TruckRide.ground(root, TruckRide.rayParams(self.model), self.spec.shape).supported
end

-- Inside the walls of the truck, with `margin` around it.
local function isInside(self: Data, position: Vector3, margin: number): boolean
	local at = self.root.CFrame:PointToObjectSpace(position)
	local half = self.spec.half
	return math.abs(at.X) < half.X + margin and math.abs(at.Z) < half.Z + margin and at.Y > -1 and at.Y < half.Y
end

local function halt(self: Data)
	local root = self.root
	if self.sinking then
		Sinking.stop(self.sinking)
		self.sinking = nil
		self.model:SetAttribute("Sunk", nil)
	end
	root.Anchored = true
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	self.stopping = nil
end

-- A new seat weld can hand an assembly to whoever sat down, so this is checked
-- every frame.
local function keepOwner(self: Data, owner: Player?)
	local root = self.root
	if not root.Anchored and root:CanSetNetworkOwnership() and root:GetNetworkOwner() ~= owner then
		root:SetNetworkOwner(owner)
	end
end

local function restartChecks(self: Data)
	self.windowStart = self.root.Position
	self.windowTime = os.clock()
	self.flipped = 0
	self.stuckAt = self.root.Position
	self.stuckFor = 0
	self.triedGo = false
	self.triedBack = false
	self.emptyFor = 0
end

local function toStart(self: Data)
	halt(self)
	self.root.CFrame = self.spec.start * CFrame.new(0, self.spec.shape.ride, 0)
	self.motion = TruckRide.newMotion()
	restartChecks(self)
	-- If someone is still driving, stay anchored for a moment so that old
	-- physics from their client is thrown away.
	self.holdUntil = os.clock() + 0.4
end

---------------------------------------------------------------- getting out

-- Beside the seat's own door, or wherever there is room to stand. Never on the
-- far side of a wall.
local function exitSpot(self: Data, index: number): CFrame
	local root = self.root
	local info = self.spec.seats[index]
	local half = self.spec.half
	local aside, behind = half.X + 2.5, half.Z + 2.6
	local flat = CFrame.new(root.Position) * CFrame.Angles(0, yawOf(root.CFrame), 0)
	local side = math.sign(info.at.X)
	local z = info.at.Z
	if self.sinking then
		return Sinking.beside(root, side * (half.X + 2.3), z)
	end
	local spots: { Vector3 } = {}
	if info.door == "Tailgate" or info.door == "RearL" then
		local row = (index - 3) // 2
		table.insert(spots, Vector3.new(side * 1.8, 0, behind + row * 2))
	end
	for _, direction in { side, -side } do
		for _, along in { z, 0, half.Z * 0.7, -half.Z * 0.7 } do
			table.insert(spots, Vector3.new(direction * aside, 0, along))
		end
	end
	table.insert(spots, Vector3.new(side * 1.8, 0, behind))
	table.insert(spots, Vector3.new(side * 1.8, 0, -behind))

	local rays = TruckRide.rayParams(self.model)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = rays.FilterDescendantsInstances
	overlap.RespectCanCollide = true
	for _, spot in spots do
		local from = flat * Vector3.new(0, 1.2, math.clamp(spot.Z, -half.Z + 0.9, half.Z - 0.9))
		local to = flat * Vector3.new(spot.X, 1.2, spot.Z)
		if Workspace:Raycast(from, to - from, rays) then
			continue
		end
		local ground = Workspace:Raycast(to, Vector3.new(0, -8, 0), rays)
		if not ground then
			continue
		end
		local stand = ground.Position + Vector3.new(0, 3.1, 0)
		if #Workspace:GetPartBoundsInBox(CFrame.new(stand), Vector3.new(2.6, 4.6, 2.6), overlap) == 0 then
			-- Looking away from the truck.
			local away = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
			return CFrame.lookAt(stand, stand + away)
		end
	end
	return flat * CFrame.new(0, half.Y + 3.3, 0)
end

local function unlock(rider: Rider)
	if rider.locked then
		rider.locked = false
		rider.humanoid.JumpPower = rider.jumpPower
		rider.humanoid.JumpHeight = rider.jumpHeight
	end
end

local function setLocked(rider: Rider, locked: boolean)
	if locked == rider.locked then
		return
	end
	if not locked then
		unlock(rider)
		return
	end
	rider.locked = true
	rider.jumpPower = rider.humanoid.JumpPower
	rider.jumpHeight = rider.humanoid.JumpHeight
	rider.humanoid.JumpPower = 0
	rider.humanoid.JumpHeight = 0
end

local function publishSeats(self: Data)
	for index in self.spec.seats do
		local rider = self.riders[index]
		self.model:SetAttribute(`Seat{index}`, if rider then rider.player.UserId else 0)
	end
	if self ~= truck then
		-- A driver alone in one of these has a hand free (shared/Gunplay.luau).
		local beside = self.riders[2]
		self.model:SetAttribute("PassengerId", if beside then beside.player.UserId else 0)
	end
end

local function emptySeat(self: Data, index: number)
	local joint = self.seats[index]:FindFirstChild("SeatWeld")
	if joint then
		joint:Destroy()
	end
end

-- Out of the seat and onto the ground.
local function putOut(self: Data, index: number, rider: Rider)
	local player, humanoid = rider.player, rider.humanoid
	self.busy[player] = true
	self.leaving[player] = true
	unlock(rider)
	self.riders[index] = nil
	publishSeats(self)
	emptySeat(self, index)
	humanoid.Sit = false
	setDoor(self, self.spec.seats[index].door, true, DOOR_SECONDS)
	local turn = self.turn
	task.delay(0.1, function()
		local character, current = living(player)
		-- After a reset they have been moved already.
		if character and current == humanoid and turn == self.turn then
			character:PivotTo(exitSpot(self, index))
		end
		task.wait(0.4)
		self.leaving[player] = nil
		self.busy[player] = nil
		if character and character.Parent and not humanoid.SeatPart then
			setGroup(character, ON_FOOT)
		end
	end)
end

local function exit(self: Data, player: Player)
	-- On its side or up against something counts too, or they would be shut in.
	local root = self.root
	local isWedged = root.CFrame.UpVector.Y < 0.85 and root.AssemblyLinearVelocity.Magnitude < WEDGED_SPEED
	if not isParked(self) and not isWedged then
		return
	end
	for index, rider in self.riders do
		if rider.player == player then
			putOut(self, index, rider)
			return
		end
	end
end

---------------------------------------------------------------- getting in

local function board(self: Data, door: string, player: Player)
	local _, humanoid = living(player)
	if not humanoid or humanoid.SeatPart or self.busy[player] or self.sinking then
		return
	end
	if self.root.AssemblyLinearVelocity.Magnitude > BOARD_SPEED then
		return
	end
	local index: number? = nil
	for number, info in self.spec.seats do
		if info.door == door and not self.seats[number].Occupant and not self.riders[number] and not self.reserved[number] then
			index = number
			break
		end
	end
	if not index then
		return
	end
	-- The wheel of one they have not earned yet (server/Rewards.luau). Riding along is free.
	if self.spec.seats[index].name == "DriverSeat" and not Salvage.mayDrive(player:GetAttribute("DriveTier"), self.spec.kind) then
		return
	end

	local seat = self.seats[index]
	local turn = self.turn
	self.busy[player] = true
	self.reserved[index] = player
	setDoor(self, door, true, BOARD_SECONDS + DOOR_SECONDS)
	task.wait(BOARD_SECONDS)

	local function isReady(): boolean
		local _, current = living(player)
		return turn == self.turn and not self.sinking and current == humanoid and not humanoid.SeatPart and not seat.Occupant
	end
	local character, _, body = living(player)
	local isNear = body ~= nil and (body.Position - self.root.Position).Magnitude < 22
	if character and isNear and isReady() and self.root.AssemblyLinearVelocity.Magnitude < BOARD_SPEED * 2 then
		setGroup(character, ABOARD)
		-- Bring them to the seat first, or the truck can jump to them.
		character:PivotTo(seat.CFrame * CFrame.new(0, 2, 0))
		task.wait(0.1)
		if isReady() then
			seat:Sit(humanoid)
		end
		task.wait(0.3)
		if not humanoid.SeatPart and character.Parent then
			setGroup(character, ON_FOOT)
		end
	end
	if self.reserved[index] == player then
		self.reserved[index] = nil
	end
	self.busy[player] = nil
end

-- Keeps track of who sits where. The driver can only leave through "Exit"; the
-- others are also held whenever the truck is not parked.
local function updateRiders(self: Data, parked: boolean)
	local now = os.clock()
	local changed = false
	for index, seat in self.seats do
		local occupant = seat.Occupant
		local rider = self.riders[index]
		if rider then
			local humanoid = rider.humanoid
			local character, current = living(rider.player)
			if not character or current ~= humanoid then
				unlock(rider)
				self.riders[index] = nil
				emptySeat(self, index)
				changed = true
			elseif occupant ~= humanoid and not rider.locked then
				-- Jumped up. Not into the canvas: down to the ground.
				putOut(self, index, rider)
			elseif occupant ~= humanoid and now >= rider.nextReseat then
				rider.nextReseat = now + RESEAT_SECONDS
				emptySeat(self, index)
				character:PivotTo(seat.CFrame * CFrame.new(0, 2, 0))
				seat:Sit(humanoid)
			end
		elseif occupant and occupant.Health > 0 and occupant.Parent then
			local player = Players:GetPlayerFromCharacter(occupant.Parent :: Model)
			if player and not self.leaving[player] then
				self.riders[index] = {
					player = player,
					humanoid = occupant,
					jumpHeight = 0,
					jumpPower = 0,
					locked = false,
					nextReseat = 0,
				}
				setGroup(player.Character, ABOARD)
				changed = true
			end
		end
		local seated = self.riders[index]
		if seated then
			setLocked(seated, index == 1 or not parked)
		end
	end
	if changed then
		publishSeats(self)
	end
end

---------------------------------------------------------------- checks

-- Moves out anyone left standing inside, and lets the truck be solid to people
-- only while it is slow and nobody would be caught in it.
local function clearPeople(self: Data)
	local isSlow = self.root.Anchored or self.root.AssemblyLinearVelocity.Magnitude < GHOST_SPEED
	local isClear = true
	for _, player in Players:GetPlayers() do
		local character, humanoid, body = living(player)
		if not character or not humanoid or not body or humanoid.SeatPart or self.busy[player] then
			continue
		end
		if isSlow and isInside(self, body.Position, 0) then
			local at = self.root.CFrame:PointToObjectSpace(body.Position)
			character:PivotTo(exitSpot(self, if at.X < 0 then 1 else 2))
			isClear = false
		elseif isInside(self, body.Position, 0.8) then
			isClear = false
		end
	end
	local group = if not isSlow then ROLLING elseif isClear then PARKED else self.group
	if group ~= self.group then
		self.group = group
		for _, solid in self.solids do
			solid.CollisionGroup = group
		end
	end
end

-- Back to its place once everyone has left it far away.
local function checkEmpty(self: Data, dt: number)
	local position = self.root.Position
	-- Nor with EON's core on it.
	if next(self.riders) or next(self.reserved) or self.model:GetAttribute("Loaded") or (position - self.spec.start.Position).Magnitude < FAR then
		self.emptyFor = 0
		return
	end
	-- One out of the lot waits for a crew that is further off (TestLot.luau).
	local reach = (self.model:GetAttribute("Nearby") or NEARBY) :: number
	for _, player in Players:GetPlayers() do
		local _, _, body = living(player)
		if body and (body.Position - position).Magnitude < reach then
			self.emptyFor = 0
			return
		end
	end
	self.emptyFor += dt
	if self.emptyFor < EMPTY_SECONDS then
		return
	end
	-- Not on top of a parked car. It tries again until there is room.
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { self.model :: Instance }
	overlap.RespectCanCollide = true
	local spec = self.spec
	local box = spec.start * CFrame.new(0, spec.shape.ride + 1.5, 0)
	if #Workspace:GetPartBoundsInBox(box, Vector3.new(spec.half.X * 2 + 0.2, 5, spec.half.Z * 2 - 0.2), overlap) == 0 then
		toStart(self)
	end
end

-- Where it is and how fast, while it is loose. True if it had to go back.
local function checkPlace(self: Data, dt: number): boolean
	local root = self.root
	local position = root.Position
	local low, high = TruckRide.LIMIT_MIN, TruckRide.LIMIT_MAX
	local isBroken = position ~= position -- not a number
	local isOut = position.X < low.X
		or position.Y < low.Y
		or position.Z < low.Z
		or position.X > high.X
		or position.Y > high.Y
		or position.Z > high.Z
	if isBroken or isOut then
		toStart(self)
		return true
	end
	if os.clock() - self.windowTime >= SPEED_WINDOW then
		if (position - self.windowStart).Magnitude > WINDOW_DISTANCE then
			toStart(self)
			return true
		end
		self.windowStart = position
		self.windowTime = os.clock()
	end
	self.flipped = if root.CFrame.UpVector.Y < 0.4 then self.flipped + dt else 0
	if self.flipped > FLIPPED_SECONDS then
		toStart(self)
		return true
	end

	-- Stuck: both pedals tried, and it has gone nowhere.
	if (position - self.stuckAt).Magnitude > STUCK_DISTANCE then
		self.stuckAt = position
		self.stuckFor = 0
		self.triedGo = false
		self.triedBack = false
	elseif bit32.band(self.pedal, GO + BACK) ~= 0 then
		self.stuckFor += dt
		self.triedGo = self.triedGo or bit32.band(self.pedal, GO) ~= 0
		self.triedBack = self.triedBack or bit32.band(self.pedal, BACK) ~= 0
		if self.stuckFor > STUCK_SECONDS and self.triedGo and self.triedBack then
			toStart(self)
			return true
		end
	end
	return false
end

-- Nobody at the wheel: brakes on until it stands still.
local function stepStopping(self: Data, dt: number)
	local root = self.root
	if root.Anchored then
		return
	end
	local since = self.stopping or os.clock()
	self.stopping = since
	keepOwner(self, nil)
	if os.clock() - since > STOPPING_SECONDS then
		toStart(self)
		return
	end
	if checkPlace(self, dt) then
		return
	end
	local params = TruckRide.rayParams(self.model)
	TruckRide.step(root, params, self.motion, { go = false, back = false, stop = true, steer = 0 }, dt, self.spec.shape)
	-- The step's own push against gravity is in the velocity, so look only at
	-- how fast it goes along the ground, and give it a moment to level.
	local flat = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local ground = TruckRide.ground(root, params, self.spec.shape)
	if flat.Magnitude < 0.5 and ground.supported and math.abs(ground.height) < 0.15 and root.CFrame.UpVector.Y > 0.85 then
		halt(self)
	end
end

-- In the river. Out is out at any time, and after a moment for everybody.
local function stepSinking(self: Data, sinking: Sinking.Sinking, dt: number)
	updateRiders(self, true)
	shutDoors(self, false)
	Sinking.step(sinking, dt)
	if os.clock() - sinking.at >= River.LET_OUT then
		for index, rider in table.clone(self.riders) do
			putOut(self, index, rider)
		end
	end
end

local function step(self: Data, dt: number)
	local root = self.root
	if self.sinking then
		stepSinking(self, self.sinking, dt)
		return
	end
	local parked = isParked(self)
	updateRiders(self, parked)
	shutDoors(self, not parked)

	local rider = self.riders[1]
	local driver = if rider then rider.player else nil
	if driver ~= self.driver then
		self.driver = driver
		self.pedal = 0
		self.stopping = nil
		self.motion = TruckRide.newMotion()
		restartChecks(self)
		setLights(self)
		if not driver and parked then
			halt(self)
		end
	end

	if not driver then
		stepStopping(self, dt)
	elseif os.clock() >= self.holdUntil then
		if root.Anchored then
			root.Anchored = false
			restartChecks(self)
		end
		keepOwner(self, driver)
		checkPlace(self, dt)
	end
	checkEmpty(self, dt)

	local now = os.clock()
	if now >= self.nextCheck then
		self.nextCheck = now + CHECK_SECONDS
		clearPeople(self)
	end
end

---------------------------------------------------------------- building

local function setUp(p: BasePart, name: string, size: Vector3, cframe: CFrame, color: Color3)
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanTouch = false
end

local function attach(root: BasePart, p: BasePart)
	p.Massless = true
	local joint = Instance.new("Weld")
	joint.Name = "Joint"
	joint.Part0 = root
	joint.Part1 = p
	joint.C0 = root.CFrame:ToObjectSpace(p.CFrame)
	joint.Parent = p
	p.Anchored = false
end

-- An unseen part that turns at its pivot, with nothing on it yet.
local function newPivot(self: Data, floor: CFrame, name: string, pivot: Vector3): Part
	local hinge = Instance.new("Part")
	setUp(hinge, name, Vector3.new(0.2, 0.2, 0.2), floor * CFrame.new(pivot), DARK)
	hinge.Transparency = 1
	hinge.CanCollide = false
	hinge.CanQuery = false
	hinge.CastShadow = false
	attach(self.root, hinge)
	hinge.Parent = self.model
	return hinge
end

-- Puts a door or a wheel on an unseen part that turns at its pivot. Each client
-- turns its own copy of the joint (client/TruckControls.luau).
local function hang(self: Data, floor: CFrame, name: string, prop: string, pivot: Vector3, placed: CFrame): (Part?, Model?)
	local model = Props.place(prop, self.model, floor * placed)
	if not model then
		return nil, nil
	end
	return newPivot(self, floor, name, pivot), model
end

local function meshesOf(model: Model): { BasePart }
	local found: { BasePart } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			table.insert(found, item)
		end
	end
	return found
end

local function middleOf(meshes: { BasePart }, floor: CFrame): Vector3
	local total = Vector3.zero
	for _, mesh in meshes do
		total += floor:PointToObjectSpace(mesh.Position)
	end
	return total / math.max(#meshes, 1)
end

local function tieAll(meshes: { BasePart }, floor: CFrame, shift: Vector3, target: BasePart)
	for _, mesh in meshes do
		mesh.CFrame += floor:VectorToWorldSpace(shift)
		mesh.CanCollide = false
		mesh.CanTouch = false
		mesh.CanQuery = false
		Props.tie(mesh, target)
	end
end

-- One plain part on a hinge or a hub, placed from the truck's own origin.
type Put = (name: string, size: Vector3, at: CFrame, color: Color3) -> Part
local function putter(floor: CFrame, target: BasePart, parent: Instance): Put
	return function(name: string, size: Vector3, at: CFrame, color: Color3): Part
		local p = Instance.new("Part")
		setUp(p, name, size, floor * at, color)
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = false
		Props.tie(p, target)
		p.Parent = parent
		return p
	end
end

-- PLAIN DOORS. The yard truck has its doors drawn on. These lie on the drawn ones
-- and show only while they are open, over a dark opening, like the car's
-- (Car.luau, SIMPLE DOORS). `Shown` is how clear a part is then, `Door` which door
-- it goes with. client/TruckControls.luau shows them.
local function plainDoor(self: Data, floor: CFrame, name: string, info: DoorInfo): Part
	local hinge = newPivot(self, floor, name, info.pivot)
	local folder = Instance.new("Folder")
	folder.Name = name .. "Plain"
	folder.Parent = self.model
	local onDoor, onTruck = putter(floor, hinge, folder), putter(floor, self.root, folder)
	local function veil(p: Part, clear: number)
		p.Transparency = 1
		p:SetAttribute("Shown", clear)
		p:SetAttribute("Door", name)
	end
	if name == "Tailgate" then
		veil(onTruck("Opening", Vector3.new(7.1, 1.2, 0.04), CFrame.new(0, 3.92, 9.08), DARK), 0)
		veil(onDoor("Gate", Vector3.new(7.2, 1.25, 0.14), CFrame.new(0, 3.925, 9.18), PAINT), 0)
		for _, x in { -2.4, 0, 2.4 } do
			veil(onDoor("Rib", Vector3.new(0.16, 1.2, 0.1), CFrame.new(x, 3.9, 9.3), DARK), 0)
		end
		return hinge
	end
	local side = if name == "DoorL" then -1 else 1
	veil(onTruck("Opening", Vector3.new(0.05, 3.5, 3.6), CFrame.new(side * 3.7, 5.2, -6.35), DARK), 0)
	local function plate(size: Vector3, y: number, z: number, color: Color3, clear: number)
		veil(onDoor("Plate", size, CFrame.new(side * 3.79, y, z), color), clear)
	end
	plate(Vector3.new(0.1, 1.65, 3.7), 4.26, -6.35, PAINT, 0)
	plate(Vector3.new(0.1, 1.86, 0.28), 6.02, -8.06, PAINT, 0)
	plate(Vector3.new(0.1, 1.86, 0.28), 6.02, -4.64, PAINT, 0)
	plate(Vector3.new(0.1, 0.24, 3.14), 6.83, -6.35, PAINT, 0)
	plate(Vector3.new(0.04, 1.62, 3.14), 5.9, -6.35, PANE, 0.35)
	return hinge
end

-- PLAIN WHEELS. The yard truck's tyres are one mesh with its window seals and mud
-- flaps, so that one goes (dressPlain) and these stand in its place: a tyre with
-- lugs, and a rim with holes and nuts, so that you can see it turn. The hubs are
-- in the mesh of the body and cannot go. The rims cover them.
local WHEEL_RADIUS, WHEEL_WIDTH = 1.5, 1.18
local RIM = WHEEL_WIDTH / 2 + 0.05 -- its face, from the middle of the tyre
local LUGS, HOLES = 10, 6
local PLAIN_STEER = math.rad(20) -- more, and the hub of the body comes through
local PLAIN_OUT = 0.16 -- and this far out at full lock

local function plainWheel(self: Data, floor: CFrame, name: string, at: Vector3): Part
	local hub = newPivot(self, floor, name, at)
	local folder = Instance.new("Folder")
	folder.Name = name .. "Plain"
	folder.Parent = self.model
	local put = putter(floor, hub, folder)
	local side = math.sign(at.X)
	local middle = CFrame.new(at)
	local function disc(part: string, radius: number, face: number, thick: number, y: number, z: number, color: Color3): Part
		local p = put(part, Vector3.new(thick, radius * 2, radius * 2), middle * CFrame.new(side * (face - thick / 2), y, z), color)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	disc("Tyre", WHEEL_RADIUS - 0.04, WHEEL_WIDTH / 2, WHEEL_WIDTH, 0, 0, RUBBER).CastShadow = true
	for index = 1, LUGS do
		local turn = CFrame.Angles(index / LUGS * math.pi * 2, 0, 0)
		put("Lug", Vector3.new(WHEEL_WIDTH + 0.02, 0.14, 0.4), middle * turn * CFrame.new(0, WHEEL_RADIUS - 0.07, 0), RUBBER)
	end
	disc("Rim", 0.94, RIM, 0.2, 0, 0, PAINT).Material = Enum.Material.Metal
	disc("Cap", 0.3, RIM + 0.1, 0.12, 0, 0, DARK)
	for index = 1, HOLES do
		local turn = index / HOLES * math.pi * 2
		local y, z = math.cos(turn), math.sin(turn)
		disc("Hole", 0.13, RIM + 0.01, 0.05, y * 0.7, z * 0.7, RUBBER)
		local between = turn + math.pi / HOLES
		disc("Nut", 0.06, RIM + 0.05, 0.06, math.cos(between) * 0.45, math.sin(between) * 0.45, BOLT)
	end
	hub:SetAttribute("Most", PLAIN_STEER)
	hub:SetAttribute("Out", side * PLAIN_OUT)
	return hub
end

-- What went with the yard truck's rubber, put back.
local function dressPlain(self: Data, floor: CFrame, body: Model)
	local rubber = body:FindFirstChild("Rubber")
	if not rubber then
		return
	end
	rubber:Destroy()
	local put = putter(floor, self.root, body)
	for _, side in { -1, 1 } do
		put("Seal", Vector3.new(0.02, 1.62, 3.1), CFrame.new(side * 3.588, 5.9, -6.33), RUBBER)
		put("MudFlap", Vector3.new(1.1, 1.3, 0.06), CFrame.new(side * 3.2, 1.55, 8.65), RUBBER)
	end
	local rake = CFrame.new(0, 4.75, -8.85) * CFrame.Angles(math.atan(0.5 / 2.25), 0, 0)
	put("Seal", Vector3.new(6.3, 1.8, 0.03), rake * CFrame.new(0, 1.125, -0.015), RUBBER)
end

local function buildDoors(self: Data, floor: CFrame)
	for name, info in DOORS do
		local hinge, model = hang(self, floor, name, info.prop, info.pivot, CFrame.identity)
		if not hinge or not model then
			if HAS_OWN_BODY then
				continue -- it has an opening there already, and no door drawn on
			end
			hinge = plainDoor(self, floor, name, info)
		else
			local meshes = meshesOf(model)
			-- A door can be drawn about its hinge or about the truck. Whichever it
			-- is nearer to is the one.
			local middle = middleOf(meshes, floor)
			local shift = if middle.Magnitude < (middle - info.pivot).Magnitude then info.pivot else Vector3.zero
			tieAll(meshes, floor, shift, hinge)
		end
		hinge:SetAttribute("Axis", info.axis)
		hinge:SetAttribute("Angle", math.rad(info.degrees))
	end
end

local function buildWheels(self: Data, floor: CFrame)
	for _, wheel in WHEELS do
		local prop, placed = `TruckWheel{wheel.name}`, CFrame.identity
		if not Props.has(prop) then
			-- One for each side, or one for all, turned round for the right.
			prop = `TruckWheel{string.sub(wheel.name, 2, 2)}`
			if not Props.has(prop) then
				prop = "TruckWheel"
				placed = if wheel.at.X > 0 then CFrame.Angles(0, math.pi, 0) else CFrame.identity
			end
		end
		local hub, model = hang(self, floor, `Wheel{wheel.name}`, prop, wheel.at, placed)
		if not hub or not model then
			hub = plainWheel(self, floor, `Wheel{wheel.name}`, wheel.at)
			hub:SetAttribute("Radius", WHEEL_RADIUS)
			hub:SetAttribute("Steers", string.sub(wheel.name, 1, 1) == "F")
			continue
		end
		local meshes = meshesOf(model)
		-- The tyre's middle is the hub.
		local tyre = model:FindFirstChild("Rubber")
		local middle = middleOf(if tyre and tyre:IsA("BasePart") then { tyre } else meshes, floor)
		local shift = if (middle - wheel.at).Magnitude > 0.5 then wheel.at - middle else Vector3.zero
		tieAll(meshes, floor, shift, hub)
		hub:SetAttribute("Radius", if tyre and tyre:IsA("BasePart") then tyre.Size.Y / 2 else 1.5)
		hub:SetAttribute("Steers", string.sub(wheel.name, 1, 1) == "F")
	end
end

-- One with nothing in it yet but its chassis: the only part with weight. No friction:
-- TruckRide does the grip.
local function newData(spec: Spec, name: string, size: Vector3): Data
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	setUp(root, "Chassis", size, spec.start * CFrame.new(0, spec.shape.ride, 0), DARK)
	root.Anchored = true
	root.RootPriority = 127
	root.CustomPhysicalProperties = PhysicalProperties.new(8, 0, 0, 100, 100)
	root.Transparency = 1
	root.CastShadow = false
	root.Parent = model
	model.PrimaryPart = root
	model:SetAttribute("Kind", spec.kind)
	model:SetAttribute("Seats", #spec.seats)
	for index, info in spec.seats do
		model:SetAttribute(`Door{index}`, info.door)
	end
	return {
		spec = spec,
		model = model,
		root = root,
		seats = {},
		solids = { root },
		lamps = {},
		tails = {},
		beams = {},
		riders = {},
		reserved = {},
		busy = {},
		leaving = {},
		shutAt = {},
		driver = nil,
		pedal = 0,
		turn = 0,
		group = PARKED,
		motion = TruckRide.newMotion(),
		stopping = nil,
		windowStart = root.Position,
		windowTime = os.clock(),
		flipped = 0,
		holdUntil = 0,
		stuckAt = root.Position,
		stuckFor = 0,
		triedGo = false,
		triedBack = false,
		emptyFor = 0,
		nextCheck = 0,
	}
end

local function newPlain(self: Data, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	setUp(p, name, size, cframe, color)
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	attach(self.root, p)
	p.Parent = self.model
	return p
end
local function newHidden(self: Data, name: string, size: Vector3, cframe: CFrame): Part
	local p = newPlain(self, name, size, cframe, DARK)
	p.Transparency = 1
	return p
end

-- Unseen, so that people bump into it.
local function addWall(self: Data, size: Vector3, cframe: CFrame)
	local wall = newHidden(self, "Wall", size, cframe)
	wall.CanCollide = true
	wall.CanQuery = true
	wall.CustomPhysicalProperties = PhysicalProperties.new(1, 0, 0, 100, 100)
	wall.CollisionGroup = PARKED
	table.insert(self.solids, wall)
end

local function addSeats(self: Data, floor: CFrame)
	for index, info in self.spec.seats do
		local seat: Seat | VehicleSeat
		if index == 1 then
			local wheel = Instance.new("VehicleSeat")
			wheel.HeadsUpDisplay = false
			seat = wheel
		else
			seat = Instance.new("Seat")
		end
		setUp(seat, info.name, Vector3.new(1.8, 0.4, 1.8), floor * CFrame.new(info.at) * CFrame.Angles(math.rad(info.lean or 0), math.rad(info.turn), 0), DARK)
		seat.Transparency = 1
		seat.CanCollide = false
		seat.CanQuery = false
		seat.CastShadow = false
		attach(self.root, seat)
		seat.Parent = self.model
		self.seats[index] = seat
	end
end

local function addPrompts(self: Data, floor: CFrame)
	for name, info in self.spec.doors do
		self.model:SetAttribute(name, false)
		if info.also then
			self.model:SetAttribute(info.also, false)
		end
		if not info.handle then
			continue
		end
		local handle = newHidden(self, name .. "Handle", Vector3.new(0.4, 0.4, 0.4), floor * CFrame.new(info.handle))
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = if name == "DoorL" then "Drive" elseif name == "DoorR" then "Ride" else "Climb in"
		prompt.ObjectText = self.spec.title
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = handle
		prompt.Triggered:Connect(function(player: Player)
			board(self, name, player)
		end)
	end
end

local function addBeams(self: Data, floor: CFrame, x: number, y: number, z: number)
	for side = -1, 1, 2 do
		local holder = newHidden(self, "Headlight", Vector3.new(1, 0.1, 0.1), floor * CFrame.new(side * x, y, z))
		local beam = Instance.new("SpotLight")
		beam.Face = Enum.NormalId.Front
		beam.Angle = 65
		beam.Range = 60
		beam.Brightness = 3.5
		beam.Color = LAMP
		beam.Shadows = false
		beam.Enabled = false
		beam.Parent = holder
		table.insert(self.beams, beam)
	end
end

-- Each client turns these on and off by how it moves.
local function addSmoke(self: Data, name: string, cframe: CFrame, color: Color3, from: number, to: number, seconds: number)
	local holder = newHidden(self, name, Vector3.new(0.4, 0.2, 0.4), cframe)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new(from, to)
	emitter.Transparency = NumberSequence.new(0.65, 1)
	emitter.Lifetime = NumberRange.new(seconds * 0.7, seconds)
	emitter.Speed = NumberRange.new(1.5, 3)
	emitter.SpreadAngle = Vector2.new(30, 30)
	emitter.Rate = 0
	emitter.Enabled = false
	emitter.Parent = holder
end
local DUST = Color3.fromRGB(150, 145, 130)

local function build(): Data
	local floor = START
	local function at(x: number, y: number, z: number): CFrame
		return floor * CFrame.new(x, y, z)
	end

	-- Its underside is 1.55 up, so it rolls over kerbs but not walls.
	local self = newData(TRUCK, "Truck", Vector3.new(7.4, 1.7, 17.4))
	local model, root = self.model, self.root
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local function plain(name: string, size: Vector3, cframe: CFrame, color: Color3): Part
		return newPlain(self, name, size, cframe, color)
	end

	-- Unseen walls and a roof, so that people bump into it.
	for _, info in {
		{ Vector3.new(0.3, 4.2, 17.4), Vector3.new(-3.6, 5.3, 0) },
		{ Vector3.new(0.3, 4.2, 17.4), Vector3.new(3.6, 5.3, 0) },
		{ Vector3.new(7.2, 4.2, 0.3), Vector3.new(0, 5.3, -8.5) },
		{ Vector3.new(7.2, 4.2, 0.3), Vector3.new(0, 5.3, 8.75) },
		{ Vector3.new(7.2, 0.3, 17.4), Vector3.new(0, 7.45, 0) },
	} do
		addWall(self, info[1], floor * CFrame.new(info[2]))
	end
	root.CollisionGroup = PARKED

	-- The look of it.
	local down = CFrame.new(0, -RIDE, 0)
	local body = Props.fit(BODY, root, down)
	for _, name in FITTINGS do
		if Props.has(name) then
			Props.fit(name, root, down)
		end
	end
	for _, mesh in if body then meshesOf(body) else {} do
		if mesh.Name == "Glow" then
			table.insert(self.lamps, mesh)
		elseif mesh.Name == "Tail" then
			table.insert(self.tails, mesh)
		end
	end
	if body and not HAS_OWN_BODY then
		dressPlain(self, floor, body)
	end
	buildDoors(self, floor)
	buildWheels(self, floor)

	-- The yard truck's canvas is shut at both ends. This one is open at the back,
	-- so the crew can be seen and can see out. TruckBody's is open already.
	local canvas = body and body:FindFirstChild("Canvas")
	if canvas and canvas:IsA("BasePart") and HAS_OWN_BODY then
		canvas.CastShadow = true
	elseif canvas and canvas:IsA("BasePart") then
		local color = canvas.Color
		canvas:Destroy()
		local line = { Vector2.new(3.5, 4.45), Vector2.new(3.4, 6.6), Vector2.new(2.6, 7.45), Vector2.new(0, 7.68) }
		local function strips(name: string, z: number, thick: number, long: number, lift: number, paint: Color3, cloth: boolean)
			for side = -1, 1, 2 do
				for index = 1, #line - 1 do
					local from, to = line[index], line[index + 1]
					local middle, along = (from + to) / 2, to - from
					local cframe = at(side * middle.X, middle.Y + lift, z)
						* CFrame.Angles(0, 0, math.atan2(along.Y, along.X * side))
					local p = plain(name, Vector3.new(along.Magnitude + 0.06, thick, long), cframe, paint)
					if cloth then
						p.Material = Enum.Material.Fabric
						p.CastShadow = true
					end
				end
			end
		end
		strips("Canvas", 3, 0.08, 11.8, 0, color, true)
		for _, z in { -2.7, 3, 8.75 } do
			strips("Hoop", z, 0.16, 0.2, -0.06, DARK, false)
		end
		for _, info in { { 6.8, 2.1, 5.55 }, { 5.6, 0.85, 7 } } do
			plain("Canvas", Vector3.new(info[1], info[2], 0.08), at(0, info[3], -2.86), color).Material = Enum.Material.Fabric
		end
	end

	if not (Props.has("TruckBenches") or Props.has("TruckBench")) then
		for _, x in { -2.65, 2.65 } do
			plain("Bench", Vector3.new(1.3, 0.16, 8.6), at(x, 3.72, 1.8), WOOD).Material = Enum.Material.Wood
			for _, z in { -2, 1.8, 5.6 } do
				plain("BenchLeg", Vector3.new(1, 0.36, 0.16), at(x, 3.48, z), DARK)
			end
		end
	end

	addSeats(self, floor)
	addPrompts(self, floor)
	addBeams(self, floor, 2.75, 3.35, -9.1)
	addSmoke(self, "Exhaust", at(2.6, 7.6, -2.95), Color3.fromRGB(70, 70, 72), 0.4, 2, 1.2)
	for _, x in { -3.2, 3.2 } do
		addSmoke(self, "Dust", at(x, 0.3, 7.8), DUST, 1, 4.5, 1.6)
	end

	for index, x in { -2, 0, 2 } do
		local spot = Instance.new("Attachment")
		spot.Name = `Cargo{index}`
		spot.Position = Vector3.new(x, BED_TOP - RIDE, CARGO_Z)
		spot.Parent = root
		cargoSpots[index] = spot
	end
	return self
end

---------------------------------------------------------------- the town's

-- Where the wheels are, from the floor under the middle, and the hood lamps.
export type Town = Spec & { prop: string, wheels: { Vector3 }, radius: number, size: Vector3, cabin: { Vector3 }, lamp: Vector3, exhaust: Vector3?, cargo: Vector3? }

-- One of the town's, from the props of assets/patrol: `prop` .. "Body", "Wheel" and the doors.
local function buildTown(spec: Town, parent: Instance): Data
	local floor = spec.start
	local self = newData(spec, spec.kind, spec.size)
	self.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	self.root.CollisionGroup = PARKED
	addWall(self, spec.cabin[1], floor * CFrame.new(spec.cabin[2]))
	local body = Props.fit(spec.prop .. "Body", self.root, CFrame.new(0, -spec.shape.ride, 0))
	for _, mesh in if body then meshesOf(body) else {} do
		mesh.CanCollide, mesh.CanQuery, mesh.CanTouch = false, false, false
		if mesh.Name == "Glow" then
			table.insert(self.lamps, mesh)
		elseif mesh.Name == "Tail" then
			table.insert(self.tails, mesh)
		end
	end
	local function hinged(name: string, prop: string)
		local model = Props.place(prop, self.model, floor)
		if not model then
			return
		end
		local meshes = meshesOf(model)
		local pivot = meshes[1]:GetAttribute("Hinge") :: Vector3
		local hinge = newPivot(self, floor, name, pivot)
		hinge:SetAttribute("Axis", (meshes[1]:GetAttribute("Axis") :: Vector3).Unit)
		hinge:SetAttribute("Angle", meshes[1]:GetAttribute("Angle"))
		tieAll(meshes, floor, Vector3.zero, hinge)
	end
	for name, info in spec.doors do
		hinged(name, info.prop)
		if info.also then
			hinged(info.also, spec.prop .. info.also)
		end
	end
	for index, at in spec.wheels do
		local name = `Wheel{index}{if at.X < 0 then "L" else "R"}`
		-- It is drawn for the left.
		local model = Props.place(spec.prop .. "Wheel", self.model, floor * CFrame.new(at) * CFrame.Angles(0, if at.X > 0 then math.pi else 0, 0))
		local hub = newPivot(self, floor, name, at)
		hub:SetAttribute("Radius", spec.radius)
		hub:SetAttribute("Steers", at.Z < -2)
		if model then
			tieAll(meshesOf(model), floor, Vector3.zero, hub)
		end
	end
	addSeats(self, floor)
	addPrompts(self, floor)
	addBeams(self, floor, spec.lamp.X, spec.lamp.Y, spec.lamp.Z)
	if spec.exhaust then
		addSmoke(self, "Exhaust", floor * CFrame.new(spec.exhaust), Color3.fromRGB(70, 70, 72), 0.3, 1.5, 1)
	end
	for side = -1, 1, 2 do
		addSmoke(self, "Dust", floor * CFrame.new(side * spec.shape.x, 0.3, spec.shape.back + 1), DUST, 0.8, 3.6, 1.4)
	end
	self.model.Parent = parent
	return self
end

---------------------------------------------------------------- for other code

local function bring(self: Data, tag: string)
	publishSeats(self)
	setLights(self)

	local remote = Instance.new("RemoteEvent")
	remote.Name = "Remote"
	remote.Parent = self.model
	remote.OnServerEvent:Connect(function(player: Player, message: unknown, value: unknown)
		if message == "Exit" then
			exit(self, player)
		elseif message == "Pedal" and player == self.driver and type(value) == "number" then
			if value == value and value >= 0 and value <= GO + BACK + BRAKE then
				self.pedal = math.floor(value)
				setLights(self)
			end
		end
	end)
	if self == truck then
		self.model.Parent = Workspace
	end
	CollectionService:AddTag(self.model, tag)
	RunService.Heartbeat:Connect(function(dt: number)
		step(self, dt)
	end)
end

local function seatedIn(self: Data): { Player }
	local seated: { Player } = {}
	for _, seat in self.seats do
		local occupant = seat.Occupant
		local player = occupant and occupant.Parent and Players:GetPlayerFromCharacter(occupant.Parent :: Model)
		if player and occupant and occupant.Health > 0 then
			table.insert(seated, player)
		end
	end
	return seated
end

local function sinkIt(self: Data)
	if self.sinking then
		return
	end
	self.driver = nil
	self.pedal = 0
	self.stopping = nil
	setLights(self)
	self.sinking = Sinking.start(self.model, self.spec.shape.ride)
	self.model:SetAttribute("Sunk", true)
end

local function placeIt(self: Data, at: CFrame)
	halt(self)
	self.root.CFrame = CFrame.new(at.Position + Vector3.new(0, self.spec.shape.ride, 0)) * CFrame.Angles(0, yawOf(at), 0)
	self.motion = TruckRide.newMotion()
	restartChecks(self)
	self.holdUntil = os.clock() + 0.4
end

local function resetIt(self: Data)
	VehicleHull.reset(self.model)
	self.turn += 1
	table.clear(self.reserved)
	local aboard: { [number]: Player } = {}
	for index, seat in self.seats do
		local occupant = seat.Occupant
		local rider = self.riders[index]
		if rider then
			unlock(rider)
			self.riders[index] = nil
		end
		emptySeat(self, index)
		if occupant and occupant.Parent then
			occupant.Sit = false
			local player = Players:GetPlayerFromCharacter(occupant.Parent :: Model)
			if player then
				aboard[index] = player
				-- The seat can still name them for a moment. Do not take them
				-- back.
				self.busy[player] = true
				self.leaving[player] = true
			end
		end
	end
	publishSeats(self)
	self.driver = nil
	self.pedal = 0
	toStart(self)
	setLights(self)
	for name in self.spec.doors do
		setDoor(self, name, false)
	end
	for index, player in aboard do
		local character = player.Character
		if character then
			character:PivotTo(exitSpot(self, index))
		end
		task.delay(0.5, function()
			self.busy[player] = nil
			self.leaving[player] = nil
			local _, humanoid = living(player)
			if humanoid and not humanoid.SeatPart then
				setGroup(player.Character, ON_FOOT)
			end
		end)
	end
end

function Truck.start()
	if truck then
		return
	end
	watchPeople()
	local self = build()
	truck = self
	bring(self, "ArmyTruck")
	VehicleHull.build(self.model, self.root.Size)
end

export type Handle = {
	root: () -> BasePart,
	seated: () -> { Player },
	sink: () -> (),
	isSunk: () -> boolean,
	placeAt: (at: CFrame) -> (),
	reset: () -> (),
	home: (at: CFrame) -> (), -- where it goes back to, from now on
	cargo: Vector3, -- where a core stands on it, from its root
}

-- One more, for the town. It may come before Truck.start().
function Truck.add(spec: Town, parent: Instance): Handle
	watchPeople()
	local self = buildTown(spec, parent)
	table.insert(others, self)
	bring(self, "TownCar")
	VehicleHull.build(self.model, self.root.Size)
	return {
		root = function()
			return self.root
		end,
		seated = function()
			return seatedIn(self)
		end,
		sink = function()
			sinkIt(self)
		end,
		isSunk = function()
			return self.sinking ~= nil
		end,
		placeAt = function(at: CFrame)
			placeIt(self, at)
		end,
		reset = function()
			resetIt(self)
		end,
		home = function(at: CFrame)
			self.spec.start = at
		end,
		cargo = (spec.cargo or Vector3.new(0, 4, 4)) - Vector3.new(0, spec.shape.ride, 0),
	}
end

function Truck.root(): Part?
	return if truck then truck.root else nil
end

function Truck.getSeated(): { Player }
	return if truck then seatedIn(truck) else {}
end

function Truck.setDoor(name: string, isOpen: boolean)
	if truck then
		setDoor(truck, name, isOpen)
	end
end

function Truck.sink()
	if truck then
		sinkIt(truck)
	end
end

function Truck.isSunk(): boolean
	return truck ~= nil and truck.sinking ~= nil
end

function Truck.placeAt(at: CFrame)
	if truck then
		placeIt(truck, at)
	end
end

-- Straight back to its place, for a new round. Anyone aboard is set down
-- beside it. What is welded to it goes with it.
function Truck.reset()
	if truck then
		resetIt(truck)
	end
end

return Truck
