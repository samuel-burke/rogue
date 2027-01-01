--!strict
-- The thruster car. The server builds it and owns the rules. The driver's
-- client runs the physics (shared/CarRide.luau, by client/CarControls.luau), so
-- the server checks where it goes and how fast.
--
-- The whole car is one welded assembly. Parked, its root is anchored. Driven,
-- the root is unanchored and owned by the driver. If the driver leaves while it
-- is moving or in the air, the server takes it and sets it down gently.
--
-- `start` is a point on the ground. The car faces its LookVector.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local River = require(ReplicatedStorage.Shared.River)
local Salvage = require(ReplicatedStorage.Shared.Salvage)
local Props = require(script.Parent.Props)
local Sinking = require(script.Parent.Sinking)

export type Limits = { min: Vector3, max: Vector3 }
-- "fell", "flipped" or "limits"
export type Reason = string

-- The base drive area, the plant and the launch site, with some margin.
local DEFAULT_LIMITS: Limits = {
	min = Vector3.new(-235, -15, -75),
	max = Vector3.new(395, 120, 445),
}

local RIDE_HEIGHT = 1.6 -- root centre above the ground. CarControls reads it.
local SPEED_WINDOW = 0.5
local WINDOW_DISTANCE = 260 -- an honest boost covers about 95 in a window
local FLIPPED_SECONDS = 3
local PARKED_SPEED = 6
local RESEAT_SECONDS = 0.2
local OUT_SECONDS = 0.5 -- a seat can still name who left it for a moment
local REACH = 12 -- of the prompt, from the middle: beside, behind and in front
local BOARD_SPEED = 12 -- nobody jumps in faster than this
local SEAT_TRIES = 4 -- a seat does not always take somebody the first time
local AUTOLAND_FALL = 16
local AUTOLAND_BRAKE = 60

-- Bits sent by the driver. The others see them as its jets, and as the car's
-- attributes "Drifting", "Boosting", "Braking" and "Scraping" (client/CarFx.luau, Sortie.luau).
-- "Tank" is how much there is left to boost with, 0 to 4.
local BOOST, LIFT, DRIFT, BRAKE, SCRAPE = 1, 2, 4, 8, 16

local DARK = Color3.fromRGB(22, 24, 28)
local WHITE = Color3.fromRGB(215, 235, 255)

type Rider = {
	player: Player,
	humanoid: Humanoid,
	seat: BasePart,
	jumpPower: number,
	jumpHeight: number,
	locked: boolean,
	nextReseat: number,
}

type Data = {
	model: Model,
	-- Fires (reason: Reason, riders: { Player }) after an automatic reset.
	Recovered: RBXScriptSignal,
	_recovered: BindableEvent,
	_root: Part,
	_driverSeat: VehicleSeat,
	_passengerSeat: Seat,
	_start: CFrame,
	_limits: Limits,
	_riders: { [BasePart]: Rider },
	_driver: Player?,
	_position: AlignPosition,
	_orientation: AlignOrientation,
	_landing: { position: Vector3, yaw: number, velocity: Vector3 }?,
	_downJets: { ParticleEmitter },
	_rearJets: { ParticleEmitter },
	_windowStart: Vector3,
	_windowTime: number,
	_flipped: number,
	_holdUntil: number, -- ownership goes back to the driver after this
	_exiting: { [Player]: {} }, -- a new table for each time out
	_boarding: { [Player]: {} },
	_lamps: { [string]: PointLight },
	_sinking: Sinking.Sinking?, -- in the river
}

local Car = {}
Car.__index = Car

export type Car = typeof(setmetatable({} :: Data, Car))

local function setUp(p: BasePart, name: string, size: Vector3, cframe: CFrame, color: Color3)
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
end

local function attach(root: BasePart, p: BasePart)
	p.Massless = true
	p.CanCollide = false
	p.CanTouch = false
	local joint = Instance.new("Weld")
	joint.Part0 = root
	joint.Part1 = p
	joint.C0 = root.CFrame:ToObjectSpace(p.CFrame)
	joint.Parent = p
	p.Anchored = false
end

local function yawOf(cframe: CFrame): number
	local look = cframe.LookVector
	-- Nose straight up or down: use the roof to find the heading.
	if math.abs(look.Y) > 0.99 then
		look = cframe.UpVector * -math.sign(look.Y)
	end
	return math.atan2(-look.X, -look.Z)
end

local function livingPlayer(humanoid: Humanoid?): Player?
	if not humanoid or humanoid.Health <= 0 or not humanoid.Parent then
		return nil
	end
	return Players:GetPlayerFromCharacter(humanoid.Parent :: Model)
end

local function rayParams(model: Model): RaycastParams
	local ignore: { Instance } = { model }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

local function groundBelow(self: Car, position: Vector3): number?
	local hit = Workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -300, 0), rayParams(self.model))
	return if hit then hit.Position.Y else nil
end

-- Slow and near the ground is enough to get out, tilted or not. If the car is
-- still up a little, it sets itself down after.
local function mayLeave(self: Car): boolean
	local root = self._root
	if root.Anchored or self._sinking then
		return true
	end
	if root.AssemblyLinearVelocity.Magnitude > PARKED_SPEED then
		return false
	end
	local ground = groundBelow(self, root.Position)
	return ground ~= nil and root.Position.Y - ground < RIDE_HEIGHT + 4
end

local function isParked(self: Car): boolean
	local root = self._root
	if root.Anchored then
		return true
	end
	if root.AssemblyLinearVelocity.Magnitude > PARKED_SPEED or root.CFrame.UpVector.Y < 0.9 then
		return false
	end
	local ground = groundBelow(self, root.Position)
	return ground ~= nil and root.Position.Y - ground < RIDE_HEIGHT + 1.5
end

local function setThrust(self: Car, bits: number)
	for _, emitter in self._rearJets do
		emitter.Enabled = bit32.band(bits, BOOST) ~= 0
	end
	for _, emitter in self._downJets do
		emitter.Enabled = bit32.band(bits, LIFT) ~= 0
	end
	self.model:SetAttribute("Boosting", if bit32.band(bits, BOOST) ~= 0 then true else nil)
	self.model:SetAttribute("Drifting", if bit32.band(bits, DRIFT) ~= 0 then true else nil)
	self.model:SetAttribute("Braking", if bit32.band(bits, BRAKE) ~= 0 then true else nil)
	self.model:SetAttribute("Scraping", if bit32.band(bits, SCRAPE) ~= 0 then true else nil)
end

local function publishSeats(self: Car)
	local driver = self._riders[self._driverSeat]
	local passenger = self._riders[self._passengerSeat]
	self.model:SetAttribute("DriverId", if driver then driver.player.UserId else 0)
	self.model:SetAttribute("PassengerId", if passenger then passenger.player.UserId else 0)
end

-- Out of the river, whichever way that comes about.
local function surface(self: Car)
	if self._sinking then
		Sinking.stop(self._sinking)
		self._sinking = nil
		self.model:SetAttribute("Sunk", nil)
	end
end

local function park(self: Car, position: Vector3, yaw: number)
	surface(self)
	self._landing = nil
	self._position.Enabled = false
	self._orientation.Enabled = false
	self._root.Anchored = true
	self._root.CFrame = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	self._root.AssemblyLinearVelocity = Vector3.zero
	self._root.AssemblyAngularVelocity = Vector3.zero
	setThrust(self, 0)
end

-- Gives the unanchored car to the driver. A new seat weld can hand an assembly
-- to whoever sat down, so this is checked every frame.
local function keepOwner(self: Car, owner: Player?)
	local root = self._root
	if not root.Anchored and root:CanSetNetworkOwnership() and root:GetNetworkOwner() ~= owner then
		root:SetNetworkOwner(owner)
	end
end

local function resetWindow(self: Car)
	self._windowStart = self._root.Position
	self._windowTime = os.clock()
	self._flipped = 0
end

local function toStart(self: Car)
	local position = (self._start * CFrame.new(0, RIDE_HEIGHT, 0)).Position
	park(self, position, yawOf(self._start))
	resetWindow(self)
	-- If someone is still driving, stay anchored for a moment so that old
	-- physics from their client is thrown away.
	self._holdUntil = os.clock() + 0.4
end

local function recover(self: Car, reason: Reason)
	local riders = self:getSeated()
	toStart(self)
	self._recovered:Fire(reason, riders)
end

local function release(rider: Rider)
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
		release(rider)
		return
	end
	rider.locked = true
	rider.jumpPower = rider.humanoid.JumpPower
	rider.jumpHeight = rider.humanoid.JumpHeight
	rider.humanoid.JumpPower = 0
	rider.humanoid.JumpHeight = 0
end

-- They stay out: the seat may go on naming them for a moment.
local function keepOut(self: Car, player: Player)
	local mine = {}
	self._exiting[player] = mine
	task.delay(OUT_SECONDS, function()
		if self._exiting[player] == mine then
			self._exiting[player] = nil
		end
	end)
end

local function unweld(seat: BasePart)
	local joint = seat:FindFirstChild("SeatWeld")
	if joint then
		joint:Destroy()
	end
end

-- Keeps track of who sits where. The driver can only leave through "Exit"; a
-- passenger is also held whenever the car is not parked.
local function updateRiders(self: Car, parked: boolean)
	local now = os.clock()
	local changed = false
	for _, seat in { self._driverSeat :: BasePart, self._passengerSeat :: BasePart } do
		local occupant = (seat :: any).Occupant :: Humanoid?
		local rider = self._riders[seat]
		if rider then
			local humanoid = rider.humanoid
			local alive = rider.player.Parent == Players
				and rider.player.Character == humanoid.Parent
				and humanoid.Health > 0
			if not alive or (occupant ~= humanoid and not rider.locked) then
				release(rider)
				self._riders[seat] = nil
				changed = true
				-- Somebody who died at the wheel would keep the seat until they
				-- are back, and the prompt would do nothing for the others.
				if occupant == humanoid and humanoid.Health <= 0 then
					unweld(seat)
				end
			elseif occupant ~= humanoid and now >= rider.nextReseat then
				rider.nextReseat = now + RESEAT_SECONDS
				unweld(seat)
				local character = humanoid.Parent :: Model
				character:PivotTo(seat.CFrame * CFrame.new(0, 2, 0));
				(seat :: any):Sit(humanoid)
			end
		end
		rider = self._riders[seat]
		if not rider then
			local player = livingPlayer(occupant)
			if player and occupant and not self._exiting[player] then
				rider = {
					player = player,
					humanoid = occupant,
					seat = seat,
					jumpPower = 0,
					jumpHeight = 0,
					locked = false,
					nextReseat = 0,
				}
				self._riders[seat] = rider
				changed = true
			end
		end
		if rider then
			setLocked(rider, seat == self._driverSeat or not parked)
		end
	end
	if changed then
		publishSeats(self)
	end
end

-- Where to put someone who gets out: beside their seat, or the other side if a
-- wall is there.
local function exitSpot(self: Car, side: number): CFrame
	local root = self._root
	if self._sinking then
		return Sinking.beside(root, side * 5, 0)
	end
	local flat = CFrame.new(root.Position) * CFrame.Angles(0, yawOf(root.CFrame), 0)
	local params = rayParams(self.model)
	for _, direction in { side, -side } do
		if not Workspace:Raycast(flat.Position + Vector3.new(0, 2, 0), flat.RightVector * direction * 7, params) then
			return flat * CFrame.new(direction * 6, 2.5, 0)
		end
	end
	return flat * CFrame.new(0, 6, 0)
end

-- The door on this seat's side stands open for a moment (client/CarDoors.luau).
local DOOR_OPEN = 1.15
local shutAt: { [string]: number } = {}
local function openDoor(self: Car, seat: BasePart)
	local model = self.model
	local name = if seat.Name == "DriverSeat" then "DoorL" else "DoorR"
	local at = os.clock() + DOOR_OPEN
	local lamp = self._lamps[name]
	shutAt[name] = at
	model:SetAttribute(name, true)
	lamp.Enabled = true -- light falls out on the ground
	task.delay(DOOR_OPEN, function()
		if shutAt[name] == at then
			model:SetAttribute(name, false)
			lamp.Enabled = false
		end
	end)
end

-- The seat they asked for, or else the other one. Nil when both are taken.
local function freeSeat(self: Car, wanted: BasePart, mayDrive: boolean): BasePart?
	local other: BasePart = if wanted == self._driverSeat then self._passengerSeat else self._driverSeat
	for _, seat in { wanted, other } do
		-- It is the last one earned (server/Rewards.luau). Riding along is free.
		if seat == self._driverSeat and not mayDrive then
			continue
		end
		local occupant = (seat :: any).Occupant :: Humanoid?
		if self._riders[seat] == nil and (occupant == nil or occupant.Health <= 0) then
			return seat
		end
	end
	return nil
end

-- Into the car. A phone on a bad line can still be walking or falling when it
-- is told to sit, and then the seat lets go again, so this looks and tries once
-- more.
local function board(self: Car, player: Player, wanted: BasePart)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or self._boarding[player] or self._sinking then
		return
	end
	local mayDrive = Salvage.mayDrive(player:GetAttribute("DriveTier"), "Roadster")
	local seat = freeSeat(self, wanted, mayDrive)
	if not seat or self._root.AssemblyLinearVelocity.Magnitude > BOARD_SPEED then
		return
	end
	local mine = {}
	self._boarding[player] = mine
	self._exiting[player] = nil
	openDoor(self, seat)
	for _ = 1, SEAT_TRIES do
		local before = (seat :: any).Occupant :: Humanoid?
		if before and before.Health <= 0 then
			unweld(seat)
		end
		-- Bring them to the seat first, or the car can jump to them.
		character:PivotTo(seat.CFrame * CFrame.new(0, 2, 0))
		task.wait(0.1)
		-- Sent home, or gone, in the meantime.
		if self._boarding[player] ~= mine or not character.Parent or humanoid.Health <= 0 or humanoid.SeatPart then
			break
		end
		-- Seated for a moment: updateRiders has them, and sees to it.
		local driver, passenger = self._riders[self._driverSeat], self._riders[self._passengerSeat]
		if (driver and driver.player == player) or (passenger and passenger.player == player) then
			break
		end
		local free = freeSeat(self, seat, mayDrive)
		if not free then
			character:PivotTo(exitSpot(self, 1))
			break
		elseif free == seat then
			(seat :: any):Sit(humanoid)
			task.wait(0.15)
			if humanoid.SeatPart or self._boarding[player] ~= mine then
				break
			end
		end
		seat = free
	end
	if self._boarding[player] == mine then
		self._boarding[player] = nil
	end
end

local function exit(self: Car, player: Player)
	if not mayLeave(self) then
		return
	end
	for seat, rider in self._riders do
		if rider.player ~= player then
			continue
		end
		local spot = exitSpot(self, if seat == self._driverSeat then -1 else 1)
		openDoor(self, seat)
		keepOut(self, player)
		release(rider)
		self._riders[seat] = nil
		publishSeats(self)
		unweld(seat)
		rider.humanoid.Sit = false
		task.delay(0.1, function()
			local character = player.Character
			if character and rider.humanoid.Parent == character and rider.humanoid.Health > 0 then
				character:PivotTo(spot)
			end
		end)
		return
	end
end

local function beginLanding(self: Car)
	local root = self._root
	local yaw = yawOf(root.CFrame)
	local velocity = root.AssemblyLinearVelocity
	self._landing = {
		position = root.Position,
		yaw = yaw,
		velocity = Vector3.new(velocity.X, 0, velocity.Z),
	}
	self._position.Position = root.Position
	self._orientation.CFrame = CFrame.Angles(0, yaw, 0)
	self._position.Enabled = true
	self._orientation.Enabled = true
	setThrust(self, LIFT)
end

local function stepLanding(self: Car, dt: number)
	local landing = self._landing
	if not landing then
		return
	end
	keepOwner(self, nil)
	local ground = groundBelow(self, landing.position)
	if not ground then
		recover(self, "fell")
		return
	end
	local speed = landing.velocity.Magnitude
	if speed > 0 then
		local step = landing.velocity * dt
		local ahead = landing.velocity.Unit * (speed * dt + 7)
		if Workspace:Raycast(landing.position, ahead, rayParams(self.model)) then
			landing.velocity = Vector3.zero
		else
			landing.position += step
			landing.velocity = landing.velocity.Unit * math.max(speed - AUTOLAND_BRAKE * dt, 0)
		end
	end
	local goal = ground + RIDE_HEIGHT
	local y = landing.position.Y
	y = if y > goal then math.max(y - AUTOLAND_FALL * dt, goal) else goal
	landing.position = Vector3.new(landing.position.X, y, landing.position.Z)
	self._position.Position = landing.position

	local there = (self._root.Position - landing.position).Magnitude < 0.5
	if y == goal and landing.velocity.Magnitude < 1 and there then
		park(self, landing.position, landing.yaw)
	end
end

-- Position and speed checks while a client owns the car.
local function check(self: Car, dt: number)
	local root = self._root
	local position = root.Position
	local limits = self._limits

	if position.Y < limits.min.Y then
		recover(self, "fell")
		return
	end
	if
		position.X < limits.min.X
		or position.X > limits.max.X
		or position.Z < limits.min.Z
		or position.Z > limits.max.Z
		or position.Y > limits.max.Y
	then
		recover(self, "limits")
		return
	end
	-- Not a number: a broken or cheating client.
	if position ~= position then
		recover(self, "limits")
		return
	end
	if os.clock() - self._windowTime >= SPEED_WINDOW then
		if (position - self._windowStart).Magnitude > WINDOW_DISTANCE then
			recover(self, "limits")
			return
		end
		self._windowStart = position
		self._windowTime = os.clock()
	end
	if root.CFrame.UpVector.Y < 0.2 and root.AssemblyLinearVelocity.Magnitude < 8 then
		self._flipped += dt
		if self._flipped >= FLIPPED_SECONDS then
			recover(self, "flipped")
		end
	else
		self._flipped = 0
	end
end

-- In the river. Out is out at any time, and after a moment for everybody.
local function stepSinking(self: Car, sinking: Sinking.Sinking, dt: number)
	updateRiders(self, true)
	Sinking.step(sinking, dt)
	if os.clock() - sinking.at >= River.LET_OUT then
		for _, rider in table.clone(self._riders) do
			exit(self, rider.player)
		end
	end
end

local function step(self: Car, dt: number)
	if self._sinking then
		stepSinking(self, self._sinking, dt)
		return
	end
	local parked = isParked(self)
	updateRiders(self, parked)

	local rider = self._riders[self._driverSeat]
	local driver = if rider then rider.player else nil
	local root = self._root

	if driver ~= self._driver then
		self._driver = driver
		setThrust(self, 0)
		if driver then
			self._landing = nil
			self._position.Enabled = false
			self._orientation.Enabled = false
			resetWindow(self)
		elseif not root.Anchored then
			if parked then
				local ground = groundBelow(self, root.Position) :: number
				park(self, Vector3.new(root.Position.X, ground + RIDE_HEIGHT, root.Position.Z), yawOf(root.CFrame))
			else
				keepOwner(self, nil)
				beginLanding(self)
			end
		end
	end

	if driver then
		if os.clock() < self._holdUntil then
			return
		end
		if root.Anchored then
			root.Anchored = false
			resetWindow(self)
		end
		keepOwner(self, driver)
		check(self, dt)
	else
		stepLanding(self, dt)
	end
end

-- SIMPLE DOORS --------------------------------------------------------------------

-- The car's body has its doors drawn on. Until the shell with real ones is here
-- (CarShell), a door is two plates of the car's own paint and a pane, lying on
-- the drawn one. Shut, none of it shows, so the car looks as it always did. Open,
-- client/CarDoors.luau shows the plates, swings them up, and leaves a dark
-- opening behind them.
--
-- Measured on the mesh (assets/car): the side is flat to 0.07 between these
-- lines. x is from the middle of the car out, for the right side.
type Plate = { x0: number, y0: number, x1: number, y1: number, from: number, to0: number, to1: number }
local SIDE: { Plate } = {
	{ x0 = 3.81, y0 = -0.6, x1 = 3.81, y1 = 0.6, from = -2.95, to0 = 0.58, to1 = 0.93 },
	{ x0 = 3.81, y0 = 0.6, x1 = 3.62, y1 = 1.3, from = -2.95, to0 = 0.93, to1 = 1.13 },
}
local PANE: Plate = { x0 = 3.52, y0 = 1.4, x1 = 2.76, y1 = 2.3, from = -2.3, to0 = 0.9, to1 = 0.9 }
local PLATE_THICK = 0.06

-- The box of a plate, and the wedge that gives it the slant of the door's back
-- edge. `out` is how far off the car.
local function layPlate(plate: Plate, side: number, out: number, lay: (isWedge: boolean, size: Vector3, at: CFrame) -> ())
	local dx, dy = (plate.x1 - plate.x0) * side, plate.y1 - plate.y0
	local tall = math.sqrt(dx * dx + dy * dy)
	local plane = CFrame.new((plate.x0 + plate.x1) / 2 * side, (plate.y0 + plate.y1) / 2, 0)
		* CFrame.Angles(0, 0, math.atan2(-dx, dy))
		* CFrame.new(out * side, 0, 0)
	lay(false, Vector3.new(PLATE_THICK, tall, plate.to0 - plate.from), plane * CFrame.new(0, 0, (plate.from + plate.to0) / 2))
	local more = plate.to1 - plate.to0
	if more > 0 then
		-- A wedge is full at its bottom and back. Turned over: at its top and front.
		lay(true, Vector3.new(PLATE_THICK, tall, more), plane * CFrame.new(0, 0, plate.to0 + more / 2) * CFrame.Angles(math.pi, 0, 0))
	end
end

type Built = {
	root: Part,
	driverSeat: VehicleSeat,
	passengerSeat: Seat,
	down: { ParticleEmitter },
	rear: { ParticleEmitter },
	lamps: { [string]: PointLight },
}

local function build(model: Model, origin: CFrame): Built
	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end

	-- The only part that collides. No friction: the driver's code does the grip.
	local root = Instance.new("Part")
	setUp(root, "Chassis", Vector3.new(6.6, 0.8, 13), origin, DARK)
	root.RootPriority = 127
	root.CustomPhysicalProperties = PhysicalProperties.new(1, 0, 0, 100, 100)
	root.Transparency = 1
	root.Parent = model
	model.PrimaryPart = root

	local function add(p: BasePart, name: string, size: Vector3, cframe: CFrame, color: Color3)
		setUp(p, name, size, cframe, color)
		attach(root, p)
		p.Parent = model
	end
	-- The look of the car: meshes placed from the chassis centre, front -Z.
	-- No collisions, no raycast hits, no mass.
	local function wear(source: MeshPart, name: string)
		local mesh = source:Clone()
		mesh.Name = name
		mesh.CFrame = origin * source.CFrame
		local layer = string.match(name, "[^_]+$")
		mesh.CastShadow = layer == "Body" or layer == "Glass"
		attach(root, mesh)
		mesh.Parent = model
	end
	-- The shell with its doors cut out, and the two doors (assets/doors). It
	-- takes the place of the pieces that have the doors drawn on.
	local models = script.Parent.Models
	local shell = models:FindFirstChild("CarShell")
	local replaced: { [string]: boolean } = {}
	local doorPieces = 0
	for _, source in if shell then shell:GetChildren() else {} do
		local prop, layer = table.unpack(string.split(source.Name, "_"))
		if prop == "CarShell" then
			replaced[layer] = true
			wear(source :: MeshPart, layer)
		else
			-- "DoorL_Body" and so on. client/CarDoors.luau swings them, by the
			-- Hinge, Axis and Angle that each one carries.
			wear(source :: MeshPart, `{string.sub(prop, 4)}_{layer}`)
			if prop == "CarDoorL" then
				doorPieces += 1
			end
		end
	end
	-- Without a shell: two plates of two pieces, and a pane.
	local wheelPieces = 0
	for _, source in models.Car:GetChildren() do
		if string.sub(source.Name, 1, 7) == "WheelFL" then
			wheelPieces += 1
		end
	end
	model:SetAttribute("WheelPieces", wheelPieces) -- one mesh, or a tyre, a rim and a disc
	model:SetAttribute("DoorPieces", if doorPieces > 0 then doorPieces else #SIDE * 2 + 1) -- in each door
	for _, source in models.Car:GetChildren() do
		if not replaced[source.Name] then
			wear(source :: MeshPart, source.Name)
		end
	end
	-- The same shell beaten in, unseen until it is hurt (client/CarFx.luau).
	for _, state in { "CarHurt", "CarWreck" } do
		local worn = Props.fit(state, root, CFrame.new())
		for _, mesh in if worn then worn:GetChildren() else {} do
			if mesh:IsA("BasePart") then
				mesh:SetAttribute("Shown", mesh.Transparency)
				mesh.Transparency = 1
				mesh.CanCollide, mesh.CanQuery, mesh.CanTouch = false, false, false
			end
		end
	end
	local function hidden(name: string, size: Vector3, cframe: CFrame): Part
		local p = Instance.new("Part")
		add(p, name, size, cframe, DARK)
		p.CanQuery = false
		p.Transparency = 1
		p.CastShadow = false
		return p
	end

	-- One that shows only while its door is open (client/CarDoors.luau). The
	-- number is how clear it is then.
	local function veiled(name: string, color: Color3, clear: number)
		return function(isWedge: boolean, size: Vector3, at_: CFrame)
			local p: BasePart = if isWedge then Instance.new("WedgePart") else Instance.new("Part")
			add(p, name, size, origin * at_, color)
			p.CanQuery = false
			p.Transparency = 1
			p.CastShadow = false
			p:SetAttribute("Shown", clear)
		end
	end
	local lamps: { [string]: PointLight } = {}
	for name, side in { DoorL = -1, DoorR = 1 } do
		if doorPieces == 0 then
			local paint = (models.Car:FindFirstChild("Body") :: MeshPart).Color
			local glass = (models.Car:FindFirstChild("Glass") :: MeshPart).Color
			for _, plate in SIDE do
				layPlate(plate, side, 0, veiled("Doorway" .. string.sub(name, 5), Color3.fromRGB(12, 13, 15), 0))
				layPlate(plate, side, PLATE_THICK, veiled(name .. "_Plate", paint, 0))
			end
			layPlate(PANE, side, PLATE_THICK, veiled(name .. "_Pane", glass, 0.35))
		end
		local lamp = Instance.new("PointLight")
		lamp.Color = Color3.fromRGB(255, 226, 180)
		lamp.Range = 11
		lamp.Brightness = 2.5
		lamp.Shadows = false
		lamp.Enabled = false
		lamp.Parent = hidden("SillLamp", Vector3.new(0.2, 0.2, 0.2), at(side * 4.3, 0.3, -0.8))
		lamps[name] = lamp
	end

	for _, side in { -1, 1 } do
		local headlight = hidden("Headlight", Vector3.new(1, 0.1, 0.1), at(side * 2.4, 0.4, -7.9))
		local beam = Instance.new("SpotLight")
		beam.Face = Enum.NormalId.Front
		beam.Angle = 80
		beam.Range = 60
		beam.Brightness = 3.5
		beam.Color = WHITE
		beam.Shadows = false
		beam.Parent = headlight
	end

	-- Gas jets, each firing along its holder's X axis from a nozzle in the mesh.
	local function jet(cframe: CFrame): ParticleEmitter
		local nozzle = hidden("Thruster", Vector3.new(0.2, 0.5, 0.5), cframe)
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.EmissionDirection = Enum.NormalId.Right
		emitter.Color = ColorSequence.new(WHITE, Color3.fromRGB(130, 170, 220))
		emitter.LightEmission = 0.6
		emitter.Size = NumberSequence.new(0.6, 2.2)
		emitter.Transparency = NumberSequence.new(0.2, 1)
		emitter.Lifetime = NumberRange.new(0.12, 0.25)
		emitter.Speed = NumberRange.new(25, 35)
		emitter.SpreadAngle = Vector2.new(8, 8)
		emitter.Rate = 90
		emitter.LockedToPart = true
		emitter.Enabled = false
		emitter.Parent = nozzle
		return emitter
	end
	local rearward = CFrame.Angles(0, -math.pi / 2, 0) -- X to +Z
	local downward = CFrame.Angles(0, 0, -math.pi / 2) -- X to -Y
	local rear: { ParticleEmitter } = {}
	local down: { ParticleEmitter } = {}
	for _, x in { -1.6, 1.6 } do
		table.insert(rear, jet(at(x, 0.06, 7.2) * rearward))
		for _, z in { -2.4, 2.4 } do
			table.insert(down, jet(at(x * 1.4, -1.45, z) * downward))
		end
	end

	-- Both prompts are in one place, over the middle of the car and as high as a
	-- chest, so that they can be reached from any side and nothing hides them.
	-- Each player's client shows them one of the two (client/CarControls.luau).
	local wayIn = Instance.new("Attachment")
	wayIn.Name = "WayIn"
	wayIn.Position = Vector3.new(0, 1.5, 0.6)
	wayIn.Parent = root
	local function seat(p: BasePart, name: string, x: number, action: string)
		add(p, name, Vector3.new(1.9, 0.4, 2), at(x, -1.15, 1), DARK)
		p.Transparency = 1
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = action
		prompt.ActionText = action
		prompt.ObjectText = "Thruster car"
		prompt.MaxActivationDistance = REACH
		prompt.RequiresLineOfSight = false
		prompt.Parent = wayIn
	end
	local driverSeat = Instance.new("VehicleSeat")
	driverSeat.HeadsUpDisplay = false
	seat(driverSeat, "DriverSeat", -1.35, "Drive")
	local passengerSeat = Instance.new("Seat")
	seat(passengerSeat, "PassengerSeat", 1.35, "Ride")

	return { root = root, driverSeat = driverSeat, passengerSeat = passengerSeat, down = down, rear = rear, lamps = lamps }
end

-- `limits` is the box the car may be in. Going below min.Y counts as falling.
function Car.new(parent: Instance, start: CFrame, limits: Limits?): Car
	local bounds = limits or DEFAULT_LIMITS
	local model = Instance.new("Model")
	model.Name = "Car"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local origin = CFrame.new((start * CFrame.new(0, RIDE_HEIGHT, 0)).Position) * CFrame.Angles(0, yawOf(start), 0)
	local built = build(model, origin)
	local root, driverSeat, passengerSeat = built.root, built.driverSeat, built.passengerSeat

	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local position = Instance.new("AlignPosition")
	position.Mode = Enum.PositionAlignmentMode.OneAttachment
	position.Attachment0 = attachment
	position.RigidityEnabled = true
	position.Enabled = false
	position.Parent = root
	local orientation = Instance.new("AlignOrientation")
	orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orientation.Attachment0 = attachment
	orientation.RigidityEnabled = true
	orientation.Enabled = false
	orientation.Parent = root

	local remote = Instance.new("RemoteEvent")
	remote.Name = "Remote"
	remote.Parent = model

	model:SetAttribute("DriverId", 0)
	model:SetAttribute("PassengerId", 0)
	model:SetAttribute("RideHeight", RIDE_HEIGHT)
	model:SetAttribute("LimitMin", bounds.min)
	model:SetAttribute("LimitMax", bounds.max)

	local recovered = Instance.new("BindableEvent")

	local data: Data = {
		model = model,
		Recovered = recovered.Event,
		_recovered = recovered,
		_root = root,
		_driverSeat = driverSeat,
		_passengerSeat = passengerSeat,
		_start = start,
		_limits = bounds,
		_riders = {},
		_driver = nil,
		_position = position,
		_orientation = orientation,
		_landing = nil,
		_downJets = built.down,
		_rearJets = built.rear,
		_windowStart = root.Position,
		_windowTime = os.clock(),
		_flipped = 0,
		_holdUntil = 0,
		_exiting = {},
		_boarding = {},
		_lamps = built.lamps,
		_sinking = nil,
	}
	local self = setmetatable(data, Car)

	local wayIn = root:FindFirstChild("WayIn") :: Attachment
	for name, seat in { Drive = driverSeat :: BasePart, Ride = passengerSeat :: BasePart } do
		local prompt = wayIn:FindFirstChild(name) :: ProximityPrompt
		prompt.Triggered:Connect(function(player: Player)
			board(self, player, seat)
		end)
	end

	remote.OnServerEvent:Connect(function(player: Player, message: unknown, value: unknown)
		if message == "Exit" then
			exit(self, player)
		elseif message == "Thrust" and player == self._driver and type(value) == "number" then
			if value == value and value >= 0 and value <= BOOST + LIFT + DRIFT + BRAKE + SCRAPE then
				setThrust(self, math.floor(value))
			end
		elseif message == "Tank" and player == self._driver and type(value) == "number" then
			if value == value and value >= 0 and value <= 4 then
				self.model:SetAttribute("Tank", math.floor(value))
			end
		end
	end)

	model.Parent = parent
	CollectionService:AddTag(model, "ThrusterCar")

	local heartbeat = RunService.Heartbeat:Connect(function(dt: number)
		step(self, dt)
	end)
	model.Destroying:Connect(function()
		heartbeat:Disconnect()
		for _, rider in self._riders do
			release(rider)
		end
	end)

	return self
end

-- Living players in the car now, the driver first.
function Car.getSeated(self: Car): { Player }
	local seated: { Player } = {}
	for _, seat in { self._driverSeat :: BasePart, self._passengerSeat :: BasePart } do
		local player = livingPlayer((seat :: any).Occupant)
		if player then
			table.insert(seated, player)
		end
	end
	return seated
end

-- Into the river (server/River.luau). It is dead and goes down until it is put
-- somewhere: Car.placeAt or Car.reset.
function Car.sink(self: Car)
	if self._sinking then
		return
	end
	self._landing = nil
	self._driver = nil
	self._position.Enabled = false
	self._orientation.Enabled = false
	table.clear(self._boarding)
	setThrust(self, 0)
	self._sinking = Sinking.start(self.model, RIDE_HEIGHT)
	self.model:SetAttribute("Sunk", true) -- for the drivers' clients, and the splash
end

function Car.isSunk(self: Car): boolean
	return self._sinking ~= nil
end

-- Sets it down somewhere else on the ground, stopped, with everyone still
-- aboard. For a missed jump (Sortie.luau). Does not fire Recovered.
function Car.placeAt(self: Car, at: CFrame)
	park(self, (at * CFrame.new(0, RIDE_HEIGHT, 0)).Position, yawOf(at))
	resetWindow(self)
	self._holdUntil = os.clock() + 0.4
end

-- Puts it straight back at the start, for a new round. Anyone aboard is
-- unseated and set down beside it. Does not fire Recovered.
function Car.reset(self: Car)
	local aboard: { Model } = {}
	table.clear(self._boarding) -- nobody is on the way in any more
	for _, seat in { self._driverSeat :: BasePart, self._passengerSeat :: BasePart } do
		local occupant = (seat :: any).Occupant :: Humanoid?
		local rider = self._riders[seat]
		if rider then
			release(rider)
			self._riders[seat] = nil
		end
		unweld(seat)
		if occupant and occupant.Parent then
			occupant.Sit = false
			table.insert(aboard, occupant.Parent :: Model)
			-- The seat can still name them for a moment. Do not take them back.
			local player = Players:GetPlayerFromCharacter(occupant.Parent :: Model)
			if player then
				keepOut(self, player)
			end
		end
	end
	publishSeats(self)
	self._driver = nil
	toStart(self)
	for index, character in aboard do
		character:PivotTo(exitSpot(self, if index == 1 then -1 else 1))
	end
end

return Car
