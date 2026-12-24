--!strict
-- The silver car's butterfly doors. They swing up and forward from the front
-- pillars while the car's attributes "DoorL" and "DoorR" say so, and shut by
-- themselves once it drives.
--
-- It is only for looks, like CarWheels.luau: every client turns its own copy
-- of the door's welds.
--
-- A door is every part of the car whose name begins with DoorL or DoorR. They
-- may carry the attributes Hinge (Vector3, from the middle of the chassis),
-- Axis (Vector3) and Angle (radians), as the truck's do. If not, those below
-- are used. The car's attribute DoorPieces says how many parts are in a door.
--
-- Pieces with the attribute Shown are there only while the door is open, and it
-- is how clear they are then. So are the parts called DoorwayL and DoorwayR, the
-- dark opening behind such a door (server/Car.luau, SIMPLE DOORS).

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Foley = require(script.Parent.Foley)

local FAR = 200 -- studs from the camera
local LOOK_GAP = 1 -- between two looks for doors that have not arrived
local UP_SECONDS, DOWN_SECONDS = 0.55, 0.45
local OVERSHOOT = 1.1
local DRIVEN_OFF = 4 -- studs a second

type Info = { hinge: Vector3, axis: Vector3, angle: number }
local DEFAULTS: { [string]: Info } = {
	DoorL = { hinge = Vector3.new(-3.42, 1.37, -3.04), axis = Vector3.new(-0.874, -0.483, 0.054), angle = math.rad(70) },
	DoorR = { hinge = Vector3.new(3.42, 1.37, -3.04), axis = Vector3.new(-0.874, 0.483, -0.054), angle = math.rad(70) },
}

type Piece = { joint: Weld, rest: CFrame }
type Veil = { part: BasePart, shown: number }
type Door = { name: string, pieces: { Piece }, veils: { Veil }, hinge: CFrame, axis: Vector3, angle: number, share: number, isOpening: boolean }
type Car = { doors: { Door }, lookAt: number }

local CarDoors = {}

local function readDoor(model: Model, name: string): Door?
	local info = DEFAULTS[name]
	local hinge, axis, angle = info.hinge, info.axis, info.angle
	local pieces: { Piece } = {}
	local veils: { Veil } = {}
	local opening = "Doorway" .. string.sub(name, 5)
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		local isDoor = string.sub(part.Name, 1, #name) == name
		local shown = part:GetAttribute("Shown")
		if type(shown) == "number" and (isDoor or part.Name == opening) then
			table.insert(veils, { part = part, shown = shown })
		end
		if not isDoor then
			continue
		end
		local joint = part:FindFirstChildOfClass("Weld")
		-- What hangs on another part of the door goes with it.
		if not joint or joint.Part0 ~= model.PrimaryPart then
			continue
		end
		local newAxis, newAngle, newHinge = part:GetAttribute("Axis"), part:GetAttribute("Angle"), part:GetAttribute("Hinge")
		if typeof(newAxis) == "Vector3" and type(newAngle) == "number" then
			axis, angle = newAxis, newAngle
			hinge = if typeof(newHinge) == "Vector3" then newHinge else joint.C0.Position
		end
		part.CanCollide = false
		table.insert(pieces, { joint = joint, rest = joint.C0 })
	end
	-- A door is read only once, so not before all of it has arrived.
	local whole = model:GetAttribute("DoorPieces")
	if #pieces < (if type(whole) == "number" then whole else 1) or axis.Magnitude < 0.01 then
		return nil
	end
	return {
		name = name,
		pieces = pieces,
		veils = veils,
		hinge = CFrame.new(hinge),
		axis = axis.Unit,
		angle = angle,
		share = 0,
		isOpening = false,
	}
end

-- Goes a little past, and settles.
local function backOut(x: number): number
	local y = x - 1
	return 1 + (OVERSHOOT + 1) * y * y * y + OVERSHOOT * y * y
end

local function moveDoor(model: Model, root: BasePart, door: Door, dt: number)
	local isOpen = model:GetAttribute(door.name) == true and root.AssemblyLinearVelocity.Magnitude < DRIVEN_OFF
	if (isOpen and door.share >= 1) or (not isOpen and door.share <= 0) then
		return
	end
	if isOpen and not door.isOpening then
		-- The seal lets go. Foley.luau plays the door itself when someone gets
		-- in or out, so there is no second thud here.
		Foley.at("Air", (root.CFrame * door.hinge).Position)
	end
	if door.share <= 0 then
		for _, veil in door.veils do
			veil.part.Transparency = veil.shown
		end
	end
	door.isOpening = isOpen
	door.share = math.clamp(door.share + (if isOpen then dt / UP_SECONDS else -dt / DOWN_SECONDS), 0, 1)
	-- Up with a spring in it. The same back again falls faster and faster, and
	-- stops dead.
	local turn = backOut(door.share)
	local swing = door.hinge * CFrame.fromAxisAngle(door.axis, door.angle * turn) * door.hinge:Inverse()
	for _, item in door.pieces do
		item.joint.C0 = swing * item.rest
	end
	if door.share <= 0 then
		for _, veil in door.veils do
			veil.part.Transparency = 1
		end
	end
end

local started = false

function CarDoors.start()
	if started then
		return
	end
	started = true
	-- Kept: reading a car again with its doors up would take that as shut.
	local cars: { [Model]: Car } = {}

	RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		for _, model in CollectionService:GetTagged("ThrusterCar") do
			if not model:IsA("Model") or not model:IsDescendantOf(Workspace) then
				continue
			end
			local root = model.PrimaryPart
			if not root or (root.Position - camera.CFrame.Position).Magnitude > FAR then
				continue
			end
			local car = cars[model]
			if not car then
				car = { doors = {}, lookAt = 0 }
				cars[model] = car
				model.Destroying:Once(function()
					cars[model] = nil
				end)
			end
			local first = car.doors[1]
			if first and not first.pieces[1].joint:IsDescendantOf(model) then
				table.clear(car.doors) -- sent anew
			end
			if #car.doors < 2 and os.clock() >= car.lookAt then
				car.lookAt = os.clock() + LOOK_GAP
				for name in DEFAULTS do
					local isKnown = false
					for _, door in car.doors do
						isKnown = isKnown or door.name == name
					end
					local door = if isKnown then nil else readDoor(model, name)
					if door then
						table.insert(car.doors, door)
					end
				end
			end
			for _, door in car.doors do
				moveDoor(model, root, door, dt)
			end
		end
	end)
end

return CarDoors
