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
local Hands = require(script.Parent.Hands)
local Props = require(script.Parent.Props)

type Target = { model: Model, body: BasePart, radius: number, onHit: (player: Player) -> () }
type Shooter = { rate: Gunplay.Rate, gun: Model?, awayAt: number }

local TAG = "Shootable"
local AWAY_SECONDS = 5
local DARK = Color3.fromRGB(28, 30, 33)
local STEEL = Color3.fromRGB(74, 78, 84)

local Sidearm = {}
local targets: { [Model]: Target } = {}
local shooters: { [Player]: Shooter } = {}
local seen: UnreliableRemoteEvent
local wall = RaycastParams.new()
wall.FilterType = Enum.RaycastFilterType.Exclude

local function piece(parent: Instance, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, root: BasePart?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if root then
		local weld = Instance.new("Weld")
		weld.Part0 = root
		weld.Part1 = p
		weld.C0 = offset
		weld.Parent = p
	end
	p.Parent = parent
	return p
end

-- Pointing along -Z, held at the middle of the grip.
local function build(): Model
	local model = Instance.new("Model")
	model.Name = "Sidearm"
	local grip = piece(model, "Grip", Vector3.new(0.2, 0.62, 0.34), CFrame.new(), DARK, Enum.Material.SmoothPlastic)
	model.PrimaryPart = grip
	if Props.wear("Sidearm", grip, CFrame.identity) then
		-- The model, and the unseen end of its barrel for the flash and the line.
		grip.Transparency = 1
		local tip = Instance.new("Attachment")
		tip.Name = "Tip"
		tip.Position = Vector3.new(0, 0.47, -1.18)
		tip.Parent = grip
		return model
	end
	piece(model, "Slide", Vector3.new(0.24, 0.27, 1.32), CFrame.new(0, 0.45, -0.38), STEEL, Enum.Material.Metal, grip)
	piece(model, "Frame", Vector3.new(0.22, 0.14, 1.05), CFrame.new(0, 0.26, -0.33), DARK, Enum.Material.SmoothPlastic, grip)
	piece(model, "Guard", Vector3.new(0.08, 0.06, 0.36), CFrame.new(0, 0.02, -0.35), DARK, Enum.Material.SmoothPlastic, grip)
	piece(model, "GuardFront", Vector3.new(0.08, 0.2, 0.06), CFrame.new(0, 0.1, -0.52), DARK, Enum.Material.SmoothPlastic, grip)
	piece(model, "Magazine", Vector3.new(0.23, 0.08, 0.4), CFrame.new(0, -0.34, -0.02), STEEL, Enum.Material.Metal, grip)
	piece(model, "Light", Vector3.new(0.14, 0.13, 0.3), CFrame.new(0, 0.12, -0.72), STEEL, Enum.Material.Metal, grip)
	piece(model, "Sight", Vector3.new(0.05, 0.07, 0.07), CFrame.new(0, 0.62, -0.98), Color3.fromRGB(110, 255, 150), Enum.Material.Neon, grip)
	local muzzle = piece(model, "Muzzle", Vector3.new(0.13, 0.13, 0.12), CFrame.new(0, 0.47, -1.08), DARK, Enum.Material.Metal, grip)
	local at = Instance.new("Attachment")
	at.Name = "Tip"
	at.Position = Vector3.new(0, 0, -0.1)
	at.Parent = muzzle
	return model
end

-- Whoever can use their hands: not the driver, nobody with a heavy load, and
-- nobody spraying. Gives back the hand, the root and the seat.
local function handOf(player: Player): (BasePart?, BasePart?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hand = character and character:FindFirstChild("RightHand")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") or not hand or not hand:IsA("BasePart") then
		return nil, nil, nil
	end
	local seat = humanoid.SeatPart
	if seat and seat:IsA("VehicleSeat") then
		return nil, nil, nil
	elseif seat and seat.Name == "ChairSeat" then
		seat = nil -- as good as on foot: something can be in the hand there
	end
	if player:GetAttribute("Tool") or player:GetAttribute("Burden") or player:GetAttribute("HeldSince") then
		return nil, nil, nil
	end
	return hand, root, seat
end

local function removeGun(player: Player)
	local shooter = shooters[player]
	if shooter and shooter.gun then
		shooter.gun:Destroy()
		shooter.gun = nil
	end
	player:SetAttribute("Drawn", nil)
end

function Sidearm.holster(player: Player)
	removeGun(player)
	Hands.free(player, "Sidearm")
end

-- Firing takes it out, and whatever else was in the hand goes to the belt.
local function draw(player: Player, shooter: Shooter, hand: BasePart, seat: BasePart?): boolean
	shooter.awayAt = os.clock() + AWAY_SECONDS
	if shooter.gun and shooter.gun.Parent == player.Character then
		return true
	end
	removeGun(player)
	-- In a seat the hands are empty already (Hands.luau sees to it).
	if not seat and not Hands.take(player, "Sidearm", function()
		removeGun(player)
	end) then
		return false
	end
	local gun = build()
	local grip = gun.PrimaryPart :: BasePart
	local weld = Instance.new("Weld")
	weld.Name = "Hold"
	weld.Part0 = hand
	weld.Part1 = grip
	-- The arm is straight out when it aims, so along the hand's -Y is ahead.
	weld.C0 = CFrame.new(0, -hand.Size.Y * 0.35, -0.12) * CFrame.Angles(math.rad(-90), 0, 0)
	weld.Parent = grip
	gun.Parent = player.Character
	shooter.gun = gun
	player:SetAttribute("Drawn", true)
	return true
end

-- Only walls, roofs and floors stop a shot.
local function isClear(from: Vector3, to: Vector3): boolean
	local ignore: { Instance } = {}
	for model in targets do
		table.insert(ignore, model)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	for _ = 1, 6 do
		wall.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(from, to - from, wall)
		if not hit then
			return true
		elseif not hit.Instance:IsA("BasePart") or Gunplay.isWall(hit.Instance.Size, if hit.Instance:GetAttribute("Modelled") then 0 else hit.Instance.Transparency) then
			return false
		end
		table.insert(ignore, hit.Instance)
	end
	return true
end

local function shoot(player: Player, eye: unknown, way: unknown, at: unknown)
	local shooter = shooters[player]
	if not shooter or typeof(eye) ~= "Vector3" or typeof(way) ~= "Vector3" then
		return
	end
	if not Gunplay.isNumber(eye) or not Gunplay.isNumber(way) or way.Magnitude < 0.5 or not Gunplay.allow(shooter.rate, os.clock()) then
		return
	end
	local hand, root, seat = handOf(player)
	if not hand or not root then
		return
	end
	-- Nothing near to shoot at: nobody draws it on the rest of the crew.
	local isNear = false
	for _, target in targets do
		isNear = isNear or (target.body.Position - root.Position).Magnitude < Gunplay.RANGE + 30
	end
	if not isNear or not draw(player, shooter, hand, seat) then
		return
	end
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
	local ride = if seat then root.AssemblyLinearVelocity.Magnitude else nil
	if not Gunplay.isHit(root.Position, eye, way, spot, target.radius, target.body.AssemblyLinearVelocity.Magnitude, player:GetNetworkPing() + 0.1, ride) then
		return
	end
	-- From the body, or over whatever the body stands behind: the camera counts
	-- too, but only where it can really be.
	local from = root.Position + Vector3.new(0, 1.8, 0)
	if isClear(from, spot) or (isClear(from, eye) and isClear(eye, spot)) then
		target.onHit(player)
	end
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
