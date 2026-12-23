--!strict
-- The moving half of server/MoreHazards.luau: turns the searchlight, the fan
-- and the cable's sparks, makes their noise, and blows this player about. It
-- also tells HazardHud.luau where to point this player and what to say.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local Pack = require(script.Parent.Pack)
local Sounds = require(script.Parent.Sounds)

local AMBER = Color3.fromRGB(255, 178, 70)
local RED = Color3.fromRGB(255, 48, 34)
local DEAD = Color3.fromRGB(40, 38, 36)
local UP = Vector3.new(0, 3.5, 0)
local FLAT = Vector3.new(1, 0, 1)
local PLATFORM = Vector3.new(0, 0, -4) -- a step up, around the table

-- Studs a second at full blow. Walking is 13 and running is 24.
local WIND = 11
local WIND_RISE = 2
local SHELTER = 13 -- how close behind something you have to be

local SHAKES: { [string]: number } = { Eye = 0.45, Cable = 0.6, Gale = 0.7 }
local FLASHES: { [string]: Color3 } = {
	Eye = Color3.fromRGB(255, 214, 150),
	Cable = Color3.fromRGB(150, 205, 255),
	Gale = Color3.fromRGB(226, 220, 204),
}

local player = Players.LocalPlayer
local MoreHazardsHud = {}

local world: Instance? = nil
local fan: Instance? = nil
local aims: { [Instance]: Vector3 } = {}
local isLit = false
local isBlown = false

local function rootPart(): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and not humanoid.SeatPart and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function emitter(target: Instance, near: number): AudioEmitter
	local e = Instance.new("AudioEmitter")
	e.AudioInteractionGroup = "Rogue"
	e.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
	e.DistanceAttenuationBounds = NumberRange.new(near, 120)
	e.Parent = target
	return e
end

local function pointOf(model: Instance, name: string): Vector3?
	local value = model:GetAttribute(name)
	return if typeof(value) == "Vector3" then value else nil
end

local function numberOf(model: Instance, name: string, otherwise: number): number
	local value = model:GetAttribute(name)
	return if type(value) == "number" then value else otherwise
end

-- When one begins.
function MoreHazardsHud.announce(kind: string)
	local shake = SHAKES[kind]
	if shake then
		Cinema.shake(shake)
		Cinema.flash(FLASHES[kind], 0.7)
		Sounds.play("Strike")
	end
end

-- Where this player should go, and what for. Nothing for the other kinds.
function MoreHazardsHud.mark(kind: string): (Vector3?, string?)
	local isGripping = player:GetAttribute("Grip") == true
	if kind == "Gale" then
		return nil, if isGripping then "HANG ON" else nil
	elseif not world or (kind ~= "Eye" and kind ~= "Cable") then
		return nil, nil
	end
	local root = rootPart()
	local from = if root then root.Position else Vector3.zero
	local best: Vector3? = nil
	local note: string? = nil
	local nearest = math.huge
	for _, model in world:GetChildren() do
		local spot: Vector3? = nil
		local words: string? = nil
		if kind == "Eye" and model.Name == "EonEye" and not model:GetAttribute("Off") then
			spot = pointOf(model, "Switch")
			words = if isGripping then "KEEP HOLDING" else nil
		elseif kind == "Cable" and model.Name == "LiveCable" and not model:GetAttribute("Done") then
			local head = model:FindFirstChild("Head")
			local carrier = model:GetAttribute("Carrier")
			if carrier == player.UserId then
				return (pointOf(model, "Socket") or from) + UP, "PLUG IT IN"
			elseif model:GetAttribute("Live") or isGripping then
				spot = pointOf(model, "Switch")
				words = if isGripping then "KEEP HOLDING" else nil
			elseif head and head:IsA("BasePart") then
				spot = head.Position
				words = if carrier then "CLEAR THE WAY" else "GRAB THE CABLE"
			end
		end
		if spot then
			local distance = (spot - from).Magnitude
			if distance < nearest then
				best, note, nearest = spot + UP, words, distance
			end
		end
	end
	return best, note
end

-- Something this player has to know this second.
function MoreHazardsHud.warning(): string?
	return if isLit then "DO NOT MOVE" else nil
end

local function moveEye(model: Instance, root: BasePart?, dt: number)
	local head = model:FindFirstChild("Head")
	local pool = model:FindFirstChild("Pool")
	local source = head and head:FindFirstChild("Source")
	if not head or not head:IsA("Model") or not pool or not pool:IsA("BasePart") or not source or not source:IsA("BasePart") then
		return
	end
	local isOff = model:GetAttribute("Off") == true
	local goal = pointOf(model, "Aim") or Vector3.zero
	local before = aims[model]
	if not before then
		Pack.loop("RobotScan", emitter(source, 14), 0.5, 0.7)
		model.Destroying:Connect(function()
			aims[model] = nil
		end)
	end
	local aim = (before or goal):Lerp(goal, 1 - math.exp(-9 * dt))
	aims[model] = aim

	local at = source.Position
	-- Switched off, it sags on its mount.
	head:PivotTo(CFrame.lookAt(at, if isOff then at + Vector3.new(0.3, -1, 0.3) else aim))
	local isUp = ((aim - PLATFORM) * FLAT).Magnitude < 12
	local radius = numberOf(model, "Radius", 7)
	local color = if model:GetAttribute("Hot") then RED else AMBER
	pool.CFrame = CFrame.new(aim.X, if isUp then 0.8 else 0.1, aim.Z) * CFrame.Angles(0, 0, math.rad(90))
	pool.Transparency = if isOff then 1 else 0.75
	pool.Color = color
	local spot = source:FindFirstChildOfClass("SpotLight")
	if spot then
		spot.Enabled = not isOff
		spot.Color = color
		spot.Angle = math.clamp(math.deg(2 * math.atan(radius / (at - aim).Magnitude)), 14, 60)
	end
	local shaft = model:FindFirstChild("Shaft")
	if shaft and shaft:IsA("Beam") then
		shaft.Enabled = not isOff
		shaft.Color = ColorSequence.new(color)
	end
	local lens = head:FindFirstChild("DecorLens")
	if lens and lens:IsA("BasePart") then
		lens.Color = if isOff then DEAD else color
	end
	if root and not isOff and ((root.Position - aim) * FLAT).Magnitude < radius + 0.5 then
		isLit = true
	end
end

local function moveCable(model: Instance, time: number)
	local head = model:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local isLive = model:GetAttribute("Live") == true
	local light = head:FindFirstChildOfClass("PointLight")
	if light and isLive then
		light.Brightness = 2 + 3 * math.abs(math.noise(time * 14, 0.5))
	end
	-- The slack snakes while the power is on.
	local line = model:FindFirstChild("Line")
	if line and line:IsA("Beam") then
		line.CurveSize0 = 8 + (if isLive then math.sin(time * 9) * 5 else 0)
		line.CurveSize1 = 5 + (if isLive then math.cos(time * 11) * 5 else 0)
	end
	local crackle = head:FindFirstChildOfClass("AudioEmitter")
	if isLive and not crackle then
		Pack.loop("Static", emitter(head, 8), 0.7, 1.3)
	elseif not isLive and crackle then
		crackle:Destroy()
		Sounds.play("Breaker")
	end
end

local rays = RaycastParams.new()
rays.FilterType = Enum.RaycastFilterType.Exclude

function MoreHazardsHud.start(room: Instance, folder: Instance)
	world = folder
	local spin, angle = 0, 0
	local windLoop: AudioEmitter? = nil
	local shelterAt, isSheltered = 0, false
	local shakeAt = 0
	task.spawn(function()
		fan = room:WaitForChild("IntakeFan")
	end)

	player:GetAttributeChangedSignal("ZappedAt"):Connect(function()
		Sounds.play("Buzz")
		Cinema.flash(Color3.fromRGB(170, 215, 255), 0.6)
		Cinema.kick(8)
	end)
	player:GetAttributeChangedSignal("Grip"):Connect(function()
		if player:GetAttribute("Grip") then
			Sounds.play("Valve")
		end
	end)
	folder.ChildAdded:Connect(function(child: Instance)
		if child.Name == "Crate" then
			Sounds.play("Thunk")
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		local time = os.clock()
		local root = rootPart()
		local wasLit = isLit
		isLit = false
		for _, model in folder:GetChildren() do
			if model.Name == "EonEye" then
				moveEye(model, root, dt)
			elseif model.Name == "LiveCable" then
				moveCable(model, time)
			end
		end
		if isLit and not wasLit then
			Sounds.play("Alert")
		end

		-- The fan runs up, and down again.
		local machine = fan
		local rotor = machine and machine:FindFirstChild("Rotor")
		local mouth = machine and machine:FindFirstChild("Mouth")
		if not machine or not rotor or not rotor:IsA("Model") or not mouth or not mouth:IsA("BasePart") then
			return
		end
		local isBlowing = machine:GetAttribute("Since") ~= nil
		local full = if isBlowing then 22 - 12 * numberOf(machine, "Braked", 0) else 0
		spin += (full - spin) * (1 - math.exp(-1.6 * dt))
		if spin > 0.05 then
			angle = (angle + spin * dt) % (math.pi * 2)
			rotor:PivotTo(mouth.CFrame * CFrame.new(0, 0, 0.8) * CFrame.Angles(0, 0, angle))
		end
		if isBlowing and not windLoop then
			local e = emitter(mouth, 26)
			Pack.loop("Wind", e, 1, 1.25)
			Pack.loop("Jet", e, 0.35, 0.8)
			windLoop = e
		elseif not isBlowing and windLoop then
			windLoop:Destroy()
			windLoop = nil
		end
		if isBlown and time > shakeAt then
			shakeAt = time + 0.7
			Cinema.shake(0.22)
		end
	end)

	-- The wind moves the body itself: a push on it would be walked off.
	RunService.PreSimulation:Connect(function(dt: number)
		isBlown = false
		local machine = fan
		if not machine or not machine:GetAttribute("Since") then
			return
		end
		local root = rootPart()
		if not root or player:GetAttribute("Grip") or player:GetAttribute("InPanel") or player:GetAttribute("InScene") then
			return
		end
		local at = root.Position
		if at.X < -41.5 or at.X > 40 or math.abs(at.Z) > 33 or at.Y > 18 then
			return
		end
		local clock = os.clock()
		if clock > shelterAt then
			shelterAt = clock + 0.1
			rays.FilterDescendantsInstances = { root.Parent :: Instance, folder, machine }
			-- Anything solid close by on the fan's side will do.
			local back = Vector3.new(-41, at.Y, 4.75) - at
			isSheltered = back.Magnitude > SHELTER and Workspace:Raycast(at, back.Unit * SHELTER, rays) ~= nil
		end
		local now = Workspace:GetServerTimeNow()
		local rise = math.clamp((now - numberOf(machine, "Since", now)) / WIND_RISE, 0, 1)
		-- Comes in gusts, the same for everyone.
		local gust = 0.8 + 0.2 * math.sin(now * 1.7) + 0.15 * math.sin(now * 4.3)
		local speed = WIND * rise * gust * (1 - 0.5 * numberOf(machine, "Braked", 0)) * (if isSheltered then 0.12 else 1)
		isBlown = not isSheltered and rise > 0.5
		local way = Vector3.new(1, 0, math.clamp((at.Z - 4.75) / 60, -0.4, 0.4)).Unit
		local step = speed * dt
		-- Never through a wall or a desk.
		if not Workspace:Raycast(at - Vector3.new(0, 1.2, 0), way * (1.6 + step), rays) then
			root.CFrame += way * step
		end
	end)
end

return MoreHazardsHud
