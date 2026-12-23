--!strict
-- Spins the thruster car's wheels and steers the front pair. It is only for
-- looks: every client works it out from how the car is moving and changes its
-- own copy of the wheel welds (made in server/Car.luau). Nothing is sent.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FAR = 300 -- studs from the camera
local MAX_STEER = math.rad(22) -- more would poke through the body
local STEER_SHOW = 1.3 -- a little extra, so turns at speed can be seen
local STEER_SMOOTHING = 12
local CREEP = 2 -- studs a second; slower than this the front wheels sit straight
-- Radians a frame. The rims have six spokes, so much over half the gap between
-- two of them (0.52) makes a wheel seem to turn backwards.
local MAX_TURN = 0.45

local NAMES = { "WheelFL", "WheelFR", "WheelRL", "WheelRR" }
local SUFFIXES = { "", "_Rim", "_Disc" } -- tyre first: its centre is the hub

type Piece = { joint: Weld, offset: CFrame }
type Wheel = {
	pieces: { Piece },
	hub: Vector3, -- from the chassis centre
	radius: number,
	front: boolean,
	spin: number,
}
type State = { wheels: { Wheel }, wheelbase: number, steer: number }

local CarWheels = {}

-- Nil until all of the car has reached this client.
local function read(model: Model): State?
	local wheels: { Wheel } = {}
	for _, name in NAMES do
		local pieces: { Piece } = {}
		local hub = Vector3.zero
		local radius = 0
		for _, suffix in SUFFIXES do
			local part = model:FindFirstChild(name .. suffix)
			local joint = part and part:FindFirstChildOfClass("Weld")
			if not part or not part:IsA("BasePart") or not joint then
				return nil
			end
			local rest = joint.C0
			if suffix == "" then
				hub = rest.Position
				radius = part.Size.Y / 2
			end
			table.insert(pieces, { joint = joint, offset = rest - hub })
		end
		table.insert(wheels, {
			pieces = pieces,
			hub = hub,
			radius = radius,
			front = string.sub(name, 6, 6) == "F",
			spin = 0,
		})
	end
	-- NAMES goes front, front, rear, rear. Forward is -Z.
	return { wheels = wheels, wheelbase = wheels[3].hub.Z - wheels[1].hub.Z, steer = 0 }
end

local function turnWheels(state: State, root: BasePart, dt: number)
	local forward, yawRate = 0, 0
	local heading = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if not root.Anchored and heading.Magnitude > 0.05 then
		-- Only speed along the ground the way the car points: sliding, falling
		-- and hopping do not turn the wheels.
		forward = root.AssemblyLinearVelocity:Dot(heading.Unit)
		yawRate = root.AssemblyAngularVelocity.Y
	end
	if math.abs(forward) < 0.2 then
		forward = 0
	end

	local goal = 0
	if math.abs(forward) > CREEP then
		-- The angle that would drive this curve. Also right in reverse.
		local angle = math.atan(state.wheelbase * yawRate / forward)
		goal = math.clamp(angle * STEER_SHOW, -MAX_STEER, MAX_STEER)
	end
	local steer = state.steer + (goal - state.steer) * (1 - math.exp(-STEER_SMOOTHING * dt))
	if math.abs(steer - goal) < 0.001 then
		steer = goal
	end
	local steered = steer ~= state.steer
	state.steer = steer

	for _, wheel in state.wheels do
		local turned = math.clamp(forward / wheel.radius * dt, -MAX_TURN, MAX_TURN)
		if turned == 0 and not (steered and wheel.front) then
			continue
		end
		-- Negative about X rolls the top of the wheel forward.
		wheel.spin = (wheel.spin - turned) % (math.pi * 2)
		local axle = CFrame.new(wheel.hub)
			* CFrame.Angles(0, if wheel.front then steer else 0, 0)
			* CFrame.Angles(wheel.spin, 0, 0)
		for _, piece in wheel.pieces do
			piece.joint.C0 = axle * piece.offset
		end
	end
end

local started = false

function CarWheels.start()
	if started then
		return
	end
	started = true

	-- Kept strongly: reading a car again after turning its wheels would take the
	-- turned position as the resting one.
	local cars: { [Model]: State } = {}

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
			local state = cars[model]
			-- Read again if the parts were removed and sent anew.
			if not state or not state.wheels[1].pieces[1].joint:IsDescendantOf(model) then
				local fresh = read(model)
				if not fresh then
					continue
				end
				state = fresh
				if not cars[model] then
					model.Destroying:Once(function()
						cars[model] = nil
					end)
				end
				cars[model] = fresh
			end
			turnWheels(state :: State, root, dt)
		end
	end)
end

return CarWheels
