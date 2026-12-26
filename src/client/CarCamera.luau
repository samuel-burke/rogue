--!strict
-- The driver's camera. Roblox's own sits at one distance with one lens, so 30
-- and 180 look the same. This one says how fast it is and how heavy:
--
--   - it falls back when the car pulls away, and comes up close when it brakes
--   - the lens opens with speed, and more on the boost
--   - it swings round a moment after the car, and in a slide it looks where the
--     car is going, not where it points
--   - it tips up a little for the helicopter that is after the car
--   - it drops on a landing, tips into a corner, and trembles only near the top
--
-- The mouse, or the right stick, looks round, and C looks back. It comes back by itself once the car is moving.
--
-- Cinema.luau calls `step` each frame, just before it adds its own shakes. With
-- reduced motion there is no tremble, no tipping and a calmer lens.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CarRide = require(ReplicatedStorage.Shared.CarRide)
local HeliRules = require(ReplicatedStorage.Shared.HeliRules)
local Pointer = require(script.Parent.Pointer)

local BLEND = 0.6 -- seconds from the camera on foot to this one
local NEAR, FAR = 17, 21.5 -- behind the car, standing and at full boost
local HIGH, LOW = 7, 5.6 -- above it
local IN_AIR = Vector3.new(0, 1.8, 3.2) -- up and back, to see where it lands
local LOOK_UP = 2.6 -- the point it looks at, above the car
local LOOK_AHEAD = 7
local LENS, LENS_FAST, LENS_BOOST = 68, 82, 95
local SWING = 6.5 -- how fast it comes round, a second
local SLIDE_SHARE = 0.65 -- of the way from where it points to where it goes
local FALL_BACK = 0.017 -- studs for each stud a second, a second
local TIP = 0.85 -- of the body's lean
local TREMBLE_FROM = 135
local DIP_SPRING, DIP_DAMPING = 150, 15
local LOOK_BACK_AFTER, LOOK_BACK_ARMED = 1.1, 2.4 -- the second with the sidearm out
local WALL = 0.8 -- off a wall behind it
local NUDGE = 2.5 * 0.005 -- a hand resting on the mouse does not hold the view aside

local player = Players.LocalPlayer
local FLAT = Vector3.new(1, 0, 1)

local CarCamera = {}

local car: Model? = nil
local motion: CarRide.Motion? = nil
local blend = 0
local size = 1
local from = CFrame.identity
local yaw = 0
local back, up, high = NEAR, 0, 0
local lens = LENS
local tip = 0
local nod = 0 -- up, for the helicopter
local dip, dipSpeed = 0, 0
local aside, over = 0, 0 -- where the player looks, away from ahead
local lookedAt = -100
local isBack = false
local time = 0

local function wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function yawOf(way: Vector3): number
	return math.atan2(-way.X, -way.Z)
end

-- `size`: 1 for the roadster, more for something taller.
function CarCamera.follow(model: Model, newMotion: CarRide.Motion, newSize: number?)
	size = newSize or 1
	car, motion = model, newMotion
	blend = 0
	dip, dipSpeed, aside, over, tip, nod = 0, 0, 0, 0, 0, 0
	isBack = false
	back, up = NEAR, 0
	local root = model.PrimaryPart
	if root then
		yaw = yawOf(root.CFrame.LookVector)
		high = root.Position.Y
	end
	local camera = Workspace.CurrentCamera
	lens = if camera then camera.FieldOfView else LENS
end

function CarCamera.release()
	car, motion = nil, nil
end

-- True while it has the picture.
function CarCamera.isOn(): boolean
	return car ~= nil
end

function CarCamera.lookBack(isOn: boolean)
	isBack = isOn
end

-- The car came down, or ran into something, this hard.
function CarCamera.bump(hard: number)
	dipSpeed -= math.min(hard * 0.22, 14)
end

local function look(dt: number, isMoving: boolean)
	local moved = Vector2.zero
	local isMeant = true
	if Pointer.isLooking() then
		moved = UserInputService:GetMouseDelta() * 0.005
		isMeant = moved.Magnitude > NUDGE
	elseif UserInputService.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition then
		moved = UserInputService:GetMouseDelta() * 0.005
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
			if input.KeyCode == Enum.KeyCode.Thumbstick2 and input.Position.Magnitude > 0.2 then
				moved += Vector2.new(input.Position.X, -input.Position.Y) * 2.6 * dt
				isMeant = true
			end
		end
	end
	if moved.Magnitude > 0 then
		if isMeant then
			lookedAt = os.clock()
		end
		aside = math.clamp(aside - moved.X, -math.pi, math.pi)
		over = math.clamp(over + moved.Y, -0.35, 0.9)
	end
	if isMoving and os.clock() - lookedAt > (if player:GetAttribute("Drawn") then LOOK_BACK_ARMED else LOOK_BACK_AFTER) then
		local ease = math.exp(-4 * dt)
		aside *= ease
		over *= ease
	end
end

-- As far back as there is room, so it never stands behind a wall.
local function room(model: Model, focus: Vector3, goal: Vector3): Vector3
	local way = goal - focus
	local ignore: { Instance } = { model }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	for _ = 1, 3 do
		params.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(focus, way, params)
		if not hit then
			return goal
		end
		local part = hit.Instance :: BasePart
		if part.Transparency < 0.9 or part:GetAttribute("Modelled") == true then
			local length = (hit.Position - focus).Magnitude
			return focus + way.Unit * math.max(length - WALL, 2)
		end
		table.insert(ignore, part) -- an unseen edge of the map
	end
	return goal
end

-- `kick` is a jolt of the lens from Cinema.
function CarCamera.step(dt: number, kick: number)
	local model, now = car, motion
	local root = model and model.PrimaryPart
	local camera = Workspace.CurrentCamera
	if not model or not now or not root or not camera then
		return
	end
	if camera.CameraType == Enum.CameraType.Scriptable or player:GetAttribute("InScene") then
		blend = 0
		return
	end
	dt = math.clamp(dt, 1 / 1000, 1 / 15)
	time += dt
	local isCalm = GuiService.ReducedMotionEnabled
	local velocity = if root.Anchored then Vector3.zero else root.AssemblyLinearVelocity
	local flat = velocity * FLAT
	local speed = flat.Magnitude
	local share = math.clamp(speed / CarRide.BOOST_SPEED, 0, 1)
	local isFlying = not root.Anchored and not now.isGrounded and now.airFor > 0.12

	-- Which way: ahead, or toward where it slides. In the air it may be turning
	-- over, so only the way it flies counts.
	local ahead = root.CFrame.LookVector * FLAT
	local goal = yaw
	if ahead.Magnitude > 0.3 and not isFlying then
		goal = yawOf(ahead)
	end
	local isForward = speed > 20 and flat:Dot(root.CFrame.LookVector) > 0
	if isForward or (isFlying and speed > 20) then
		goal = if isFlying then yawOf(flat) else goal + wrap(yawOf(flat) - goal) * SLIDE_SHARE
	end
	yaw = wrap(yaw + wrap(goal - yaw) * (1 - math.exp(-SWING * dt)))
	look(dt, speed > 10)

	-- How far, how high, and through which lens.
	local pull = math.clamp(now.push * FALL_BACK, -2, 3)
	local far = (NEAR + (FAR - NEAR) * share) * size + pull + (if isFlying then IN_AIR.Z else 0)
	back += (far - back) * (1 - math.exp(-4.5 * dt))
	local rise = (HIGH + (LOW - HIGH) * share) * size + (if isFlying then IN_AIR.Y else 0)
	up += (rise - up) * (1 - math.exp((if up == 0 then -1000 else -3.5) * dt))
	-- It follows the road's height, not every bump in it.
	local tall = root.Position.Y
	high += (tall - high) * (1 - math.exp(-11 * dt))
	high = math.clamp(high, tall - 5, tall + 5)
	local wide = LENS + (LENS_FAST - LENS) * math.clamp(speed / CarRide.TOP_SPEED, 0, 1) ^ 1.4
	if now.isBoosting then
		wide = math.max(wide, LENS_BOOST - 6) + 6 * share
	end
	if isCalm then
		wide = LENS + (wide - LENS) * 0.35
	end
	lens += (wide - lens) * (1 - math.exp((if wide > lens then -5 else -2.6) * dt))

	dipSpeed += (-dip * DIP_SPRING - dipSpeed * DIP_DAMPING) * dt
	dip = math.clamp(dip + dipSpeed * dt, -2.2, 1)
	tip += ((if isCalm then 0 else now.roll * TIP) - tip) * (1 - math.exp(-6 * dt))

	local turned = yaw + aside + (if isBack then math.pi else 0)
	local way = CFrame.Angles(0, turned, 0)
	local middle = Vector3.new(root.Position.X, high + LOOK_UP, root.Position.Z)
	local lift = over * back
	local eye = middle + way:VectorToWorldSpace(Vector3.new(0, up - LOOK_UP + lift + dip, back))
	eye = room(model, middle, eye)
	local target = middle + way.LookVector * LOOK_AHEAD
	local place = CFrame.lookAt(eye, target)
	-- Whoever looks round by hand has it stay where it was: it does not pull at their aim.
	local isByHand = math.abs(over) + math.abs(aside) > 0.05
	local nods = if isByHand then nod else 0
	if not isByHand then
		for _, hull in CollectionService:GetTagged("Helicopter") do
			local mode = hull:GetAttribute("Mode")
			local body = hull:IsA("Model") and hull.PrimaryPart
			if body and (mode == "Lock" or mode == "Pulse" or mode == "Fire" or mode == "Rest" or mode == "Search") then
				local ray = place.LookVector
				nods = math.max(nods, HeliRules.tipUp(eye, ray, math.asin(math.clamp(ray.Y, -1, 1)), lens, body.Position))
			end
		end
	end
	nod += (nods - nod) * (1 - math.exp(-3 * dt))
	place *= CFrame.Angles(nod, 0, tip)
	if speed > TREMBLE_FROM and not isCalm and not isFlying then
		local much = (speed - TREMBLE_FROM) / (CarRide.BOOST_SPEED - TREMBLE_FROM) * 0.05
		local t = time * 23
		place *= CFrame.new(math.noise(t, 7) * much * 2, math.noise(t, 8) * much * 2, 0)
	end

	if blend < 1 then
		if blend == 0 then
			from = camera.CFrame
		end
		blend = math.min(blend + dt / BLEND, 1)
		local eased = blend * blend * (3 - 2 * blend)
		place = from:Lerp(place, eased)
	end
	camera.CFrame = place
	camera.Focus = CFrame.new(middle)
	camera.FieldOfView = lens + (if isCalm then 0 else kick * 0.9)
end

return CarCamera
