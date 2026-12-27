--!strict
-- What moves on a drone that wears a model of assets/air (server/DroneBody.luau): its
-- rotors turn, its gun looks along its line, its claws close when it has the car, the
-- lamps on its charge blink. And a charge that is dropped is seen on its way down to its
-- red ring. The server flies them and says what counts, all of this is only seen here.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DroneLook = require(ReplicatedStorage.Shared.DroneLook)

type Piece = { joint: Weld, base: CFrame, way: number, index: number }
type Figure = {
	model: Model,
	body: BasePart,
	look: DroneLook.Look,
	rotors: { Piece },
	guns: { Piece },
	claws: { Piece },
	fuses: { BasePart },
	turned: number, -- of the rotors, in radians
	pace: number, -- 1 at full speed
	open: number, -- of the claws, 0 to 1
	blink: number,
	pitch: number,
	yaw: number,
}
type Falling = { model: Model, mark: BasePart, from: Vector3, age: number }

local FAR = 260 -- further off than this nothing on it is turned
local SPIN = 38 -- radians a second
local STOPS = 0.8 -- seconds until the rotors of one that was hit stand still
local GLIDE = 20 -- how fast the gun turns to where it looks: there before it fires
local LIT, OUT = Color3.fromRGB(255, 40, 25), Color3.fromRGB(70, 14, 10)
local FALL_SECONDS = 1.1 -- the fuse of a charge (server/Sortie.luau)

local DroneFigure = {}

local figures: { [Model]: Figure } = {}
local falling: { Falling } = {}

local function find(model: Model): Figure?
	local body = model:WaitForChild("Body", 5)
	if not body or not body:IsA("BasePart") then
		return nil
	end
	local name = model:GetAttribute("Look")
	local figure: Figure = {
		model = model,
		body = body,
		look = DroneLook.of(if type(name) == "string" then name else nil),
		rotors = {},
		guns = {},
		claws = {},
		fuses = {},
		turned = math.random() * 6,
		pace = 1,
		open = 1,
		blink = 0,
		pitch = 0,
		yaw = 0,
	}
	for _, mesh in model:GetDescendants() do
		if not mesh:IsA("BasePart") then
			continue
		end
		if mesh.Name == "Fuse" then
			table.insert(figure.fuses, mesh)
		end
		local list = if mesh.Name == "Blades" then figure.rotors elseif mesh.Name == "Gun" then figure.guns elseif mesh.Name == "Claw" then figure.claws else nil
		local joint = if list then mesh:FindFirstChildOfClass("Weld") else nil
		if list and joint then
			table.insert(list, { joint = joint, base = joint.C0, way = (mesh:GetAttribute("Way") or 1) :: number, index = (mesh:GetAttribute("Index") or 1) :: number })
		end
	end
	return figure
end

local function add(model: Instance)
	if not model:IsA("Model") or figures[model] then
		return
	end
	local figure = find(model)
	if figure and model:IsDescendantOf(Workspace) then
		figures[model] = figure
	end
end

-- About a hinge, seen from the body.
local function about(hinge: CFrame, turn: CFrame, base: CFrame): CFrame
	return hinge * turn * hinge:Inverse() * base
end

-- The end of its line, if it has one out.
local function aimOf(figure: Figure): Vector3?
	for _, line in figure.body:GetChildren() do
		if line:IsA("Beam") and line.Enabled and line.Attachment1 then
			return line.Attachment1.WorldPosition
		end
	end
	return nil
end

local function step(figure: Figure, dt: number)
	local isDown = figure.model:GetAttribute("Hits") == 2
	figure.pace = if isDown then math.max(0, figure.pace - dt / STOPS) else 1
	if figure.pace > 0 then
		figure.turned = (figure.turned + SPIN * figure.pace * dt) % (math.pi * 2)
		for _, rotor in figure.rotors do
			rotor.joint.C0 = rotor.base * CFrame.Angles(0, figure.turned * rotor.way, 0)
		end
	end
	local hinge = figure.look.gun
	if hinge then
		-- Hit, it hangs.
		local pitch, yaw = if isDown then math.rad(-60) else math.rad(-8), 0
		local far = if isDown then nil else aimOf(figure)
		if far then
			pitch, yaw = DroneLook.aim(figure.body.CFrame:PointToObjectSpace(far) - hinge)
		end
		local part = 1 - math.exp(-GLIDE * dt)
		figure.pitch += (pitch - figure.pitch) * part
		figure.yaw += (yaw - figure.yaw) * part
		for _, gun in figure.guns do
			gun.joint.C0 = about(CFrame.new(hinge), CFrame.Angles(0, figure.yaw, 0) * CFrame.Angles(figure.pitch, 0, 0), gun.base)
		end
	end
	local rate = figure.model:GetAttribute("Blink")
	if #figure.claws > 0 then
		-- It blinks from when it has hold of the car.
		local open = if rate and not isDown then 0 else 1
		figure.open += (open - figure.open) * math.min(1, 14 * dt)
		for _, claw in figure.claws do
			claw.joint.C0 = about(DroneLook.claw(claw.index), CFrame.Angles(DroneLook.OPEN * figure.open, 0, 0), claw.base)
		end
	end
	if #figure.fuses > 0 and not isDown then
		figure.blink += dt * (if type(rate) == "number" then rate else 0.8)
		local color = if figure.blink % 1 < 0.5 then LIT else OUT
		for _, fuse in figure.fuses do
			if fuse.Color ~= color then
				fuse.Color = color
			end
		end
	end
end

-- A CHARGE ON ITS WAY DOWN --------------------------------------------------------------

local folder: Folder

-- The mark is there when it is let go. It comes from the nearest one that drops them.
local function drop(mark: Instance)
	if mark.Name ~= "ChargeMark" or not mark:IsA("BasePart") then
		return
	end
	local shared = ReplicatedStorage:FindFirstChild("HandModels")
	local made = shared and shared:FindFirstChild("AirChargeProp")
	if not made or #falling > 12 then
		return
	end
	local from: Vector3?, nearest = nil, 90
	for _, other in (mark.Parent :: Instance):GetChildren() do
		local body = if other:GetAttribute("Kind") == "Bombs" then other:FindFirstChild("Body") else nil
		if body and body:IsA("BasePart") then
			local far = (body.Position - mark.Position).Magnitude
			if far < nearest then
				from, nearest = body.Position, far
			end
		end
	end
	if from then
		local copy = made:Clone() :: Model
		copy.Parent = folder
		table.insert(falling, { model = copy, mark = mark, from = from - Vector3.new(0, 0.6, 0), age = 0 })
	end
end

-- Slow to start, as things fall, and a little across all the way.
local function fallAt(one: Falling): CFrame
	local part = math.clamp(one.age / FALL_SECONDS, 0, 1)
	local to = one.mark.Position + Vector3.new(0, 0.4, 0)
	local flat = one.from:Lerp(to, part)
	local lean = math.rad(24) * (1 - part)
	return CFrame.new(flat.X, one.from.Y + (to.Y - one.from.Y) * part * part, flat.Z) * CFrame.Angles(lean, one.age * 5, 0)
end

local started = false
function DroneFigure.start()
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "DroneFigures"
	folder.Parent = Workspace

	CollectionService:GetInstanceAddedSignal(DroneLook.TAG):Connect(add)
	for _, model in CollectionService:GetTagged(DroneLook.TAG) do
		task.spawn(add, model)
	end
	task.spawn(function()
		local swarm = Workspace:WaitForChild("Sorties"):WaitForChild("Swarm")
		swarm.ChildAdded:Connect(drop)
	end)
	RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else Vector3.zero
		for model, figure in figures do
			if not model:IsDescendantOf(Workspace) then
				figures[model] = nil
			elseif (figure.body.Position - eye).Magnitude < FAR then
				step(figure, dt)
			end
		end
		for index = #falling, 1, -1 do
			local one = falling[index]
			one.age += dt
			if one.mark.Parent == nil or one.age > FALL_SECONDS + 0.5 then
				one.model:Destroy()
				table.remove(falling, index)
			else
				one.model:PivotTo(fallAt(one))
			end
		end
	end)
end

return DroneFigure
