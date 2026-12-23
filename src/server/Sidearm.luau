--!strict
-- Everybody's sidearm, for whatever flies outside. It is on the hip until it is
-- fired: the first shot draws it, and it goes back by itself a few seconds after
-- the last one. So it is never in the hand for no reason.
--
-- The client says what it fired at, and every shot is checked here against
-- shared/Gunplay.luau before it counts: how fast they come, from where, in what
-- direction, and whether there is a wall in between.
--
-- Sidearm.track(model, body, onHit)   this can be shot from now on
-- Sidearm.drop(model)                 and now it cannot
-- Sidearm.holster(player)             puts it away now
-- Sidearm.start(round)
--
-- Shared: the tag Shootable on what can be shot, the player attribute Drawn
-- while it is in the hand, and Health (0 to 1) on a target. The remote Shoot
-- comes from a client, ShotSeen goes to all the others.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Gunplay = require(ReplicatedStorage.Shared.Gunplay)

type Target = { model: Model, body: BasePart, radius: number, onHit: (player: Player) -> () }
type Shooter = { rate: Gunplay.Rate, gun: Model?, awayAt: number }

local TAG = "Shootable"
local AWAY_SECONDS = 5
local BODY = Color3.fromRGB(34, 36, 40)
local GRIP = Color3.fromRGB(22, 22, 24)
local STRIP = Color3.fromRGB(90, 217, 255)

local Sidearm = {}
local targets: { [Model]: Target } = {}
local shooters: { [Player]: Shooter } = {}
local seen: UnreliableRemoteEvent
local wall = RaycastParams.new()
wall.FilterType = Enum.RaycastFilterType.Exclude

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- It points along the hand, so a straight arm points it.
local function buildGun(hand: BasePart): Model
	local model = Instance.new("Model")
	model.Name = "Sidearm"
	local at = hand.CFrame * CFrame.new(0, -0.3, 0) * CFrame.Angles(math.rad(-90), 0, 0)
	part(model, "Slide", Vector3.new(0.26, 0.32, 1.35), at * CFrame.new(0, 0.3, -0.35), BODY, Enum.Material.Metal)
	part(model, "Barrel", Vector3.new(0.17, 0.17, 0.4), at * CFrame.new(0, 0.32, -1.15), GRIP, Enum.Material.Metal)
	part(model, "Grip", Vector3.new(0.24, 0.62, 0.34), at * CFrame.new(0, -0.12, 0.12) * CFrame.Angles(math.rad(12), 0, 0), GRIP, Enum.Material.SmoothPlastic)
	part(model, "Guard", Vector3.new(0.1, 0.1, 0.42), at * CFrame.new(0, 0, -0.3), GRIP, Enum.Material.Metal)
	part(model, "Strip", Vector3.new(0.28, 0.05, 0.7), at * CFrame.new(0, 0.36, -0.35), STRIP, Enum.Material.Neon)
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.CFrame = CFrame.new(0, 0, -0.22)
	muzzle.Parent = model:FindFirstChild("Barrel")
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			local joint = Instance.new("WeldConstraint")
			joint.Part0 = hand
			joint.Part1 = p
			joint.Parent = p
		end
	end
	return model
end

-- Whoever can use their hands: not the driver, nobody carrying something, and
-- nobody with an extinguisher.
local function handOf(player: Player): (BasePart?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hand = character and character:FindFirstChild("RightHand")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") or not hand or not hand:IsA("BasePart") then
		return nil, nil
	end
	if humanoid.SeatPart and humanoid.SeatPart:IsA("VehicleSeat") then
		return nil, nil
	end
	if player:GetAttribute("Tool") or player:GetAttribute("Burden") or player:GetAttribute("HeldSince") then
		return nil, nil
	end
	return hand, root
end

function Sidearm.holster(player: Player)
	local shooter = shooters[player]
	if shooter and shooter.gun then
		shooter.gun:Destroy()
		shooter.gun = nil
	end
	if player:GetAttribute("Drawn") then
		player:SetAttribute("Drawn", nil)
	end
end

local function draw(player: Player, shooter: Shooter, hand: BasePart)
	shooter.awayAt = os.clock() + AWAY_SECONDS
	if shooter.gun and shooter.gun.Parent == player.Character then
		return
	end
	if shooter.gun then
		shooter.gun:Destroy()
	end
	local gun = buildGun(hand)
	gun.Parent = player.Character
	shooter.gun = gun
	player:SetAttribute("Drawn", true)
end

local function filter(): { Instance }
	local list: { Instance } = {}
	for model in targets do
		table.insert(list, model)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

local function shoot(player: Player, eye: unknown, way: unknown, at: unknown)
	local shooter = shooters[player]
	if not shooter or typeof(eye) ~= "Vector3" or typeof(way) ~= "Vector3" then
		return
	end
	if not Gunplay.isNumber(eye) or not Gunplay.isNumber(way) or way.Magnitude < 0.5 or not Gunplay.allow(shooter.rate, os.clock()) then
		return
	end
	local hand, root = handOf(player)
	-- Nothing to shoot at, so nobody can draw it on the rest of the crew.
	if not hand or not root or next(targets) == nil then
		return
	end
	draw(player, shooter, hand)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			seen:FireClient(other, player, eye + way.Unit * Gunplay.RANGE)
		end
	end
	local target = if typeof(at) == "Instance" and at:IsA("Model") then targets[at] else nil
	if not target then
		return
	end
	local spot = target.body.Position
	if not Gunplay.isHit(root.Position, eye, way, spot, target.radius, target.body.AssemblyLinearVelocity.Magnitude, player:GetNetworkPing() + 0.1) then
		return
	end
	-- From the body, not from the camera, which can be round a corner.
	wall.FilterDescendantsInstances = filter()
	local from = root.Position + Vector3.new(0, 1.5, 0)
	if Workspace:Raycast(from, spot - from, wall) and Workspace:Raycast(eye, spot - eye, wall) then
		return
	end
	target.onHit(player)
end

function Sidearm.track(model: Model, body: BasePart, onHit: (player: Player) -> ())
	local size = model:GetExtentsSize()
	targets[model] = { model = model, body = body, radius = math.max(1, math.max(size.X, size.Z) / 2), onHit = onHit }
	model:SetAttribute("Health", 1)
	model:AddTag(TAG)
end

function Sidearm.drop(model: Model)
	targets[model] = nil
	model:RemoveTag(TAG)
end

function Sidearm.start(round: Instance)
	local remote = Instance.new("RemoteEvent")
	remote.Name = "Shoot"
	remote.Parent = round
	seen = Instance.new("UnreliableRemoteEvent")
	seen.Name = "ShotSeen"
	seen.Parent = round
	remote.OnServerEvent:Connect(shoot)

	local function add(player: Player)
		shooters[player] = { rate = Gunplay.newRate(os.clock()), gun = nil, awayAt = 0 }
		player.CharacterRemoving:Connect(function()
			Sidearm.holster(player)
		end)
	end
	Players.PlayerAdded:Connect(add)
	for _, player in Players:GetPlayers() do
		if not shooters[player] then
			add(player)
		end
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		Sidearm.holster(player)
		shooters[player] = nil
	end)
	local checkAt = 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock < checkAt then
			return
		end
		checkAt = clock + 0.25
		for model, target in targets do
			if model.Parent == nil or target.body.Parent == nil then
				targets[model] = nil
			end
		end
		for player, shooter in shooters do
			if shooter.gun and (clock > shooter.awayAt or not handOf(player)) then
				Sidearm.holster(player)
			end
		end
	end)
end

return Sidearm
