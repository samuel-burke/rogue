--!strict
-- Everybody on the crew wears a sidearm. It is in their hand while there is
-- something to shoot, and gone again after. The one aiming picks the target
-- (client/Sidearm.luau); here is what counts as a hit, and what the rest see.
--
-- Sidearm.track(model, body, onHit)   something that can be shot
-- On each player: Armed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local REACH = 130
local GAP = 0.12 -- the client waits .21, and a bad line bunches them up
local PUT_AWAY = 2.5 -- seconds after the last one is down
local WALL = 7 -- anything bigger than this both ways stops a shot
local DARK = Color3.fromRGB(28, 30, 33)
local STEEL = Color3.fromRGB(74, 78, 84)

type Target = { body: BasePart, onHit: (player: Player) -> () }
local targets: { [Model]: Target } = {}
local guns: { [Player]: Model } = {}
local shotAt: { [Player]: number } = {}
local neededAt = -100
local others: UnreliableRemoteEvent

local Sidearm = {}

function Sidearm.track(model: Model, body: BasePart, onHit: (player: Player) -> ())
	targets[model] = { body = body, onHit = onHit }
	model:AddTag("Shootable")
end

-- It is down, or gone.
function Sidearm.drop(model: Model)
	targets[model] = nil
	model:RemoveTag("Shootable")
end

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

local function living(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return character, humanoid, root
	end
	return nil, nil, nil
end

-- Not with their hands full, and not at the wheel.
local function isFree(player: Player, humanoid: Humanoid): boolean
	local seat = humanoid.SeatPart
	return player:GetAttribute("Tool") == nil
		and player:GetAttribute("Burden") == nil
		and player:GetAttribute("HeldSince") == nil
		and not (seat ~= nil and seat:IsA("VehicleSeat"))
end

local function putAway(player: Player)
	local gun = guns[player]
	guns[player] = nil
	if gun then
		gun:Destroy()
	end
	player:SetAttribute("Armed", nil)
end

local function draw(player: Player, character: Model)
	local hand = character:FindFirstChild("RightHand")
	if not hand or not hand:IsA("BasePart") then
		return
	end
	local gun = build()
	local weld = Instance.new("Weld")
	weld.Name = "Hold"
	weld.Part0 = hand
	weld.Part1 = gun.PrimaryPart
	-- The arm is straight out when it aims, so along the hand's -Y is ahead.
	weld.C0 = CFrame.new(0, -hand.Size.Y * 0.35, -0.12) * CFrame.Angles(math.rad(-90), 0, 0)
	weld.Parent = gun.PrimaryPart
	gun.Parent = character
	guns[player] = gun
	player:SetAttribute("Armed", true)
end

local function look()
	local clock = os.clock()
	for model in targets do
		if model.Parent then
			neededAt = clock
		else
			targets[model] = nil
		end
	end
	local isNeeded = clock - neededAt < PUT_AWAY
	for _, player in Players:GetPlayers() do
		local character, humanoid = living(player)
		local should = isNeeded and character ~= nil and humanoid ~= nil and isFree(player, humanoid)
		local gun = guns[player]
		if gun and (not should or gun.Parent ~= character) then
			putAway(player)
			gun = nil
		end
		if should and not gun then
			draw(player, character :: Model)
		end
	end
end

local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Exclude

-- Desks and chairs do not stop it. Walls and floors do.
local function isClear(from: Vector3, target: Target, model: Model): boolean
	local ignore: { Instance } = { model }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	for _ = 1, 6 do
		ray.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(from, target.body.Position - from, ray)
		if not hit then
			return true
		end
		local size = if hit.Instance:IsA("BasePart") then hit.Instance.Size else Vector3.one * 100
		local sides = { size.X, size.Y, size.Z }
		table.sort(sides)
		if sides[2] > WALL and (hit.Instance :: BasePart).Transparency < 0.9 then
			return false
		end
		table.insert(ignore, hit.Instance)
	end
	return true
end

local function onShoot(player: Player, model: unknown, at: unknown)
	local clock = os.clock()
	local _, _, root = living(player)
	if not root or player:GetAttribute("Armed") ~= true or clock - (shotAt[player] or 0) < GAP then
		return
	end
	shotAt[player] = clock
	local target = if typeof(model) == "Instance" and model:IsA("Model") then targets[model] else nil
	local to = if target
		then target.body.Position
		elseif typeof(at) == "Vector3" and at == at then root.Position + (at - root.Position).Unit * math.min((at - root.Position).Magnitude, REACH)
		else nil
	if not to or to ~= to then
		return
	end
	for _, other in Players:GetPlayers() do
		if other ~= player then
			others:FireClient(other, player, to, target ~= nil)
		end
	end
	if target and (to - root.Position).Magnitude < REACH and isClear(root.Position + Vector3.new(0, 1.8, 0), target, model :: Model) then
		target.onHit(player)
	end
end

function Sidearm.start(round: Instance)
	local shoot = Instance.new("RemoteEvent")
	shoot.Name = "Shoot"
	shoot.Parent = round
	shoot.OnServerEvent:Connect(onShoot)
	others = Instance.new("UnreliableRemoteEvent")
	others.Name = "ShotSeen"
	others.Parent = round
	Players.PlayerRemoving:Connect(function(player: Player)
		guns[player], shotAt[player] = nil, nil
	end)
	task.spawn(function()
		while true do
			look()
			task.wait(0.2)
		end
	end)
end

return Sidearm
