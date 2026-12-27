--!strict
-- The guns on the roof (shared/TurretRules.luau). Samuel, Dec 25: "The turrets
-- on the roof can be used to defend."
--
--   RoofTurret.build(round, room)   once
--
-- On the player: Turret, the number of the one they are at, and Tool, so that no other gun
-- is out. The remote Turret: "Fire" with what Sidearm.from wants, or "Leave". TurretSeen
-- tells everybody else where the rounds went.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local Rules = require(ReplicatedStorage.Shared.TurretRules)
local Kit = require(script.Parent.DecorKit)
local Hands = require(script.Parent.Hands)
local Moves = require(script.Parent.Moves)
local Props = require(script.Parent.Props)
local Sidearm = require(script.Parent.Sidearm)

type Turret = { model: Model, body: BasePart, prompt: ProximityPrompt, user: Player?, heat: Rules.Heat, rate: Gunplay.Rate }

local RoofTurret = {}

local turrets: { Turret } = {}
local seen: UnreliableRemoteEvent
local deadTill = 0

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

local function leave(turret: Turret)
	local player = turret.user
	turret.user = nil
	turret.prompt.Enabled = true
	if player then
		player:SetAttribute("Turret", nil)
		turret.model:SetAttribute("Manned", nil)
		if player:GetAttribute("Tool") == "Turret" then
			player:SetAttribute("Tool", nil)
		end
		Moves.stop(player)
		local root = rootOf(player)
		if root then
			root.Anchored = false
		end
	end
end

local function enter(index: number, player: Player)
	local turret = turrets[index]
	local root = rootOf(player)
	if turret.user or not root or player:GetAttribute("Turret") then
		return
	end
	-- Whatever is in the hands goes down or back on the belt first. It used to say nothing and
	-- do nothing, as if the gun were broken (Samuel, Dec 26).
	if player:GetAttribute("Load") then
		Hands.away(player)
	end
	Hands.stow(player)
	if player:GetAttribute("Tool") or player:GetAttribute("Burden") or player:GetAttribute("HeldSince") then
		return
	end
	turret.user = player
	turret.prompt.Enabled = false
	turret.model:SetAttribute("Manned", true)
	local pivot = Rules.PIVOTS[index]
	local at = pivot + Rules.STANDS[index]
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	;(player.Character :: Model):PivotTo(CFrame.lookAt(at, at + Vector3.zAxis))
	player:SetAttribute("Tool", "Turret")
	player:SetAttribute("Turret", index)
	Moves.play(player, "HoldDown", pivot + Vector3.new(0, 0, -1.6))
end

-- No current for them so long (War.luau): whoever stands at one steps off.
function RoofTurret.cut(seconds: number)
	local till = os.clock() + seconds
	deadTill = math.max(deadTill, till)
	for _, turret in turrets do
		leave(turret)
		turret.prompt.Enabled = false
	end
	task.delay(seconds, function()
		if os.clock() < deadTill - 0.05 then
			return
		end
		for _, turret in turrets do
			turret.prompt.Enabled = turret.user == nil
		end
	end)
end

local function turretOf(player: Player): (Turret?, number)
	for index, turret in turrets do
		if turret.user == player then
			return turret, index
		end
	end
	return nil, 0
end

local function onAsk(player: Player, what: unknown, eye: unknown, way: unknown, hits: unknown)
	local turret, index = turretOf(player)
	if not turret then
		return
	elseif what == "Leave" then
		leave(turret)
	elseif what == "Fire" and typeof(way) == "Vector3" and Gunplay.isNumber(way) and way.Magnitude > 0.5 and Rules.isInReach(way, index) then
		if os.clock() < deadTill or not Rules.fire(turret.heat, os.clock()) then
			return
		end
		if Sidearm.from(player, turret.body, Rules.GUNS[index] :: any, turret.rate, eye, way, hits) then
			for _, other in Players:GetPlayers() do
				if other ~= player then
					seen:FireClient(other, index, way.Unit)
				end
			end
		end
	end
end

-- What a shot is measured from, and the prompt. It never turns.
local function fit(model: Model, index: number): Turret
	local body = Kit.part(model, "GunHeart", Vector3.one * 0.5, CFrame.new(Rules.PIVOTS[index]), Kit.DARK)
	body.Transparency = 1
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Man"
	prompt.ActionText = "Use"
	prompt.ObjectText = "Turret"
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	prompt.Triggered:Connect(function(player: Player)
		enter(index, player)
	end)
	local clock = os.clock()
	return { model = model, body = body, prompt = prompt, user = nil, heat = Rules.newHeat(clock), rate = Gunplay.newRate(Rules.GUNS[index] :: any, clock) }
end

local function make(room: Instance, index: number): Turret
	local pivot = Rules.PIVOTS[index]
	local model = Instance.new("Model")
	model.Name = Rules.NAMES[index]
	local ahead = CFrame.lookAt(pivot, pivot + Vector3.zAxis)
	local post = Kit.metal(Kit.solid(Kit.box(model, "GunPost", pivot.X, pivot.Y - 1.9, pivot.Z, 1.1, 1.8, 1.1, Kit.TRIM)))
	post.CanQuery = false -- its own shots go through it
	local yoke = Instance.new("Model")
	yoke.Name = "Yoke"
	local axis = Kit.part(yoke, "GunAxis", Vector3.one, ahead, Kit.DARK)
	axis.Transparency = 1
	yoke.PrimaryPart = axis
	yoke.Parent = model
	local head = Instance.new("Model")
	head.Name = "Head"
	local block = Kit.metal(Kit.part(head, "GunBlock", Vector3.new(1.9, 1.2, 2.4), ahead, Kit.DARK))
	head.PrimaryPart = block
	if Props.has("RoofGunYoke") and Props.has("RoofGunHead") and Props.has("RoofGunBarrel") then
		Props.place("RoofGunYoke", yoke, ahead)
		Props.place("RoofGunHead", head, ahead)
		block.Transparency = 1
		for _, x in { -0.5, 0.5 } do
			Props.place("RoofGunBarrel", head, ahead * CFrame.new(x, 0.1, 0))
		end
	else
		for _, x in { -0.5, 0.5 } do
			Kit.metal(Kit.part(head, "GunBarrel", Vector3.new(0.34, 0.34, Rules.BARREL), ahead * CFrame.new(x, 0.1, -Rules.BARREL / 2), Kit.BLACK))
		end
	end
	head.Parent = model
	model.Parent = room
	return fit(model, index)
end

function RoofTurret.build(round: Instance, room: Instance)
	local ask = Instance.new("RemoteEvent")
	ask.Name = "Turret"
	ask.Parent = round
	ask.OnServerEvent:Connect(onAsk)
	seen = Instance.new("UnreliableRemoteEvent")
	seen.Name = "TurretSeen"
	seen.Parent = round
	for index, name in Rules.NAMES do
		if index ~= Rules.SKY then
			turrets[index] = make(room, index)
			continue
		end
		-- It is there already (AirDefence.luau), and fires by itself when AVIATION is beaten.
		task.spawn(function()
			local gun = room:WaitForChild(name) :: Model
			for _, piece in gun:GetDescendants() do
				if piece:IsA("BasePart") then
					piece.CanQuery = false -- its own shots go through it
				end
			end
			turrets[index] = fit(gun, index)
		end)
	end
	-- Killed there, sent somewhere else, or gone.
	RunService.Heartbeat:Connect(function()
		for index, turret in turrets do
			local user = turret.user
			if user then
				local root = if user.Parent == Players then rootOf(user) else nil
				if not root or (root.Position - Rules.PIVOTS[index]).Magnitude > 9 then
					leave(turret)
				end
			end
		end
	end)
end

return RoofTurret
