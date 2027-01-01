--!strict
-- The guns, on the server. They are things on the belt like any other
-- (Items.luau): everybody has a sidearm, and the shotgun comes from the rack
-- (GunRack.luau). One is fired while it is in the hand, and stays there until it is
-- put away. A passenger's hands are not free for it, so theirs comes out with the
-- first shot and goes back by itself a few seconds after the last one.
--
-- The client says what it fired at, and every shot is checked here against
-- shared/Gunplay.luau before it counts: how fast they come, from where, in what
-- direction, and whether there is a wall in between.
--
-- Sidearm.track(model, body, onHit, how)   this can be shot from now on. onHit gets
--                                          the player, and with `takesBlow` how hard
--                                          it was hit. Without, it is called once for
--                                          each bullet's worth. `weak` is the name of
--                                          the part that counts double
-- Sidearm.drop(model)                      and now it cannot
-- Sidearm.firedAt(player)                  os.clock() of their last shot
-- Sidearm.from(player, body, gun, ...)     a shot from something they steer (Kite.luau).
--                                          Gives back what it hit
-- Sidearm.fill(player?)                    all the ammo they can carry
-- Sidearm.start(round)
--
-- Shared: the tag Shootable on what can be shot, Health (0 to 1) and Weak (that
-- name) on it, and the player attribute Drawn, the gun that is out. The remote
-- Shoot comes from a client, ShotSeen goes to all the others.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local Legendary = require(script.Parent.Legendary)
local Items = require(script.Parent.Items)

export type How = { weak: string?, takesBlow: boolean?, reach: number? } -- reach: as far from the middle as it goes
type OnHit = (player: Player, blow: Gunplay.Blow) -> ()
type Target = { model: Model, body: BasePart, radius: number, reach: number?, weak: BasePart?, onHit: OnHit, takesBlow: boolean }
type Shooter = { rates: { [string]: Gunplay.Rate }, awayAt: number, firedAt: number, rounds: { [string]: number } }

local TAG = "Shootable"
local AWAY_SECONDS = 5
local MOST_HIT = 4 -- by one blast
local HEARD = 260 -- further off than this nobody is told of a shot

local Sidearm = {}
local targets: { [Model]: Target } = {}
local shooters: { [Player]: Shooter } = {}
local kept: { [number]: { [string]: number } } = {} -- what somebody had left who dropped out: coming back is no refill
local seen: UnreliableRemoteEvent
local wall = RaycastParams.new()
wall.FilterType = Enum.RaycastFilterType.Exclude

-- Whoever can use their hands: no driver with somebody beside them, nobody with a heavy load, and
-- nobody spraying. Gives back the root and the seat.
local function bodyOf(player: Player): (BasePart?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	local seat = humanoid.SeatPart
	if seat and Gunplay.isAtWheel(seat) and not Gunplay.hasHandFree(seat) then
		return nil, nil
	elseif seat and seat.Name == "ChairSeat" then
		seat = nil -- as good as on foot: something can be in the hand there
	end
	if player:GetAttribute("Tool") or player:GetAttribute("Burden") or player:GetAttribute("HeldSince") then
		return nil, nil
	end
	return root, seat
end

-- What is out, for every screen.
local function share(player: Player, seated: string?)
	local inHand = player:GetAttribute("InHand")
	local out = seated or (if type(inHand) == "string" and Gunplay.GUNS[inHand] then inHand else nil)
	if player:GetAttribute("Drawn") ~= out then
		player:SetAttribute("Drawn", out)
	end
end

-- The gun this shot comes from, or nil if none is out. A passenger draws the
-- rifle by firing it, or the sidearm without one; a driver the sidearm.
local function gunOf(player: Player, shooter: Shooter, seat: BasePart?): Gunplay.Gun?
	if not seat then
		local inHand = player:GetAttribute("InHand")
		return if type(inHand) == "string" then Gunplay.GUNS[inHand] else nil
	end
	local kind: Gunplay.Kind = Gunplay.fromSeat(seat, shooter.rounds.Rifle or Gunplay.carries(Gunplay.GUNS.Rifle))
	if kind == "Rifle" and not Items.brandish(player, kind) then
		kind = "Sidearm" -- it is not on them
	end
	if not Items.brandish(player, kind) then
		return nil
	end
	shooter.awayAt = os.clock() + AWAY_SECONDS
	share(player, kind)
	return Gunplay.GUNS[kind]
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

-- From the body, or over whatever the body stands behind: the camera counts too, but
-- only where it can really be.
local function hasLine(root: BasePart, eye: Vector3, spot: Vector3): boolean
	local from = root.Position + Vector3.new(0, 1.8, 0)
	return isClear(from, spot) or (isClear(from, eye) and isClear(eye, spot))
end

local function strike(player: Player, target: Target, blow: Gunplay.Blow)
	if target.takesBlow then
		target.onHit(player, blow)
		return
	end
	for _ = 1, math.max(1, math.floor(blow.much + 0.5)) do
		if targets[target.model] == target then
			target.onHit(player, blow)
		end
	end
end

-- Which of what a client says it hit it can have hit. Those are hit now, and given back.
-- `ride` is how fast it moves that the shot comes from, or nil for somebody on foot.
local function judge(player: Player, gun: Gunplay.Gun, root: BasePart, ride: number?, eye: Vector3, way: Vector3, hits: unknown): { Model }
	local landed: { Model } = {}
	if type(hits) ~= "table" then
		return landed
	end
	local lag = player:GetNetworkPing() + 0.1
	local struck: { [Model]: boolean } = {}
	for index = 1, if gun.cone > 0 then MOST_HIT else 1 do
		local claim: any = (hits :: { any })[index]
		local model = if type(claim) == "table" then claim[1] else nil
		local target = if typeof(model) == "Instance" and model:IsA("Model") then targets[model] else nil
		if not target or struck[target.model] then
			continue
		end
		struck[target.model] = true
		local spot = target.body.Position
		local speed = target.body.AssemblyLinearVelocity.Magnitude
		if (target.model:GetAttribute("Faces") and target.body.CFrame.LookVector:Dot(root.Position - spot) < -2)
			or (spot - root.Position).Magnitude > gun.range + 12
			or not Gunplay.isHit(root.Position, eye, way, spot, target.reach or target.radius, speed, lag, ride, gun.cone)
			or not hasLine(root, eye, spot)
		then
			continue
		end
		local much, isWeak = gun.much or 1, false
		if gun.cone > 0 then
			much = Gunplay.spray(eye, way, { at = spot, radius = target.radius }, Gunplay.SLACK + speed * lag)
			if much <= 0 then
				continue
			end
		elseif claim[2] == true and target.weak then
			isWeak = Gunplay.isHit(root.Position, eye, way, target.weak.Position, 0.5, speed, lag, ride)
			much *= if isWeak then Gunplay.WEAK else 1
		end
		strike(player, target, { much = Legendary.hit(player, gun, much, target.takesBlow), isWeak = isWeak, kind = gun.kind, from = root.Position, eye = eye, way = way })
		table.insert(landed, target.model)
	end
	return landed
end

-- `hits` is a list of { model, isWeak }: one for a bullet, up to four for a blast.
local function shoot(player: Player, eye: unknown, way: unknown, hits: unknown)
	local shooter = shooters[player]
	if not shooter or typeof(eye) ~= "Vector3" or typeof(way) ~= "Vector3" then
		return
	end
	if not Gunplay.isNumber(eye) or not Gunplay.isNumber(way) or way.Magnitude < 0.5 then
		return
	end
	local root, seat = bodyOf(player)
	local gun = if root then gunOf(player, shooter, seat) else nil
	if not root or not gun then
		return
	end
	local clock = os.clock()
	local rate = shooter.rates[gun.kind]
	if not rate then
		rate = Gunplay.newRate(gun, clock)
		shooter.rates[gun.kind] = rate
	end
	if seat and Gunplay.isAtWheel(seat) and clock - shooter.firedAt < Gunplay.WHEEL_GAP * 0.75 then
		return
	end
	if not Gunplay.allow(rate, gun, clock) then
		return
	end
	-- None left: the armory (Armory.luau).
	local rounds = shooter.rounds[gun.kind] or Gunplay.carries(gun)
	if rounds <= 0 then
		return
	end
	shooter.rounds[gun.kind] = rounds - 1
	shooter.firedAt = clock
	for _, other in Players:GetPlayers() do
		local body = if other ~= player then bodyOf(other) else nil
		if body and (body.Position - root.Position).Magnitude < HEARD then
			seen:FireClient(other, player, eye + way.Unit * gun.range, gun.kind)
		end
	end
	judge(player, gun, root, if seat then root.AssemblyLinearVelocity.Magnitude else nil, eye, way, hits)
end

function Sidearm.track(model: Model, body: BasePart, onHit: OnHit, how: How?)
	local size = model:GetExtentsSize()
	local name = how and how.weak
	local weak = if name then model:FindFirstChild(name, true) else nil
	targets[model] = {
		model = model,
		body = body,
		radius = math.max(1, math.max(size.X, size.Z) / 2),
		reach = how and how.reach,
		weak = if weak and weak:IsA("BasePart") then weak else nil,
		onHit = onHit,
		takesBlow = how ~= nil and how.takesBlow == true,
	}
	model:SetAttribute("Health", 1)
	model:SetAttribute("Weak", name)
	model:AddTag(TAG)
end

function Sidearm.drop(model: Model)
	targets[model] = nil
	model:RemoveTag(TAG)
end

-- `rate` is the caller's own. The eye has to be where the thing is.
function Sidearm.from(player: Player, body: BasePart, gun: Gunplay.Gun, rate: Gunplay.Rate, eye: unknown, way: unknown, hits: unknown): { Model }?
	if typeof(eye) ~= "Vector3" or typeof(way) ~= "Vector3" or not Gunplay.isNumber(eye) or not Gunplay.isNumber(way) or way.Magnitude < 0.5 then
		return nil
	elseif not Gunplay.allow(rate, gun, os.clock()) then
		return nil
	end
	return judge(player, gun, body, body.AssemblyLinearVelocity.Magnitude, eye, way, hits)
end

-- Nobody practises on these for the crew.
local NOT_FOES: { [string]: boolean } = { RangePlate = true, RangeGong = true, ControlMast = true }

-- For a machine of ours: the nearest thing it can see, and one plain hit on it in the name
-- of `player`. `isHit` false only looks.
function Sidearm.help(player: Player, from: Vector3, range: number, isHit: boolean): Vector3?
	local best: Target?, least = nil, range
	for model, target in targets do
		local away = (target.body.Position - from).Magnitude
		if away < least and not NOT_FOES[model.Name] and isClear(from, target.body.Position) then
			best, least = target, away
		end
	end
	if not best then
		return nil
	end
	local at = best.body.Position
	if isHit then
		strike(player, best, { much = 1, isWeak = false, kind = "Sidearm", from = from })
	end
	return at
end

-- Every gun full again, for one of them or for all. AmmoFills on the player goes up, and
-- their screen does the same (client/Sidearm.luau).
function Sidearm.fill(player: Player?)
	if player == nil then
		table.clear(kept)
	end
	for one, shooter in shooters do
		if player == nil or one == player then
			table.clear(shooter.rounds)
			for kind in Gunplay.GUNS do
				one:SetAttribute("Kept" .. kind, nil)
			end
			one:SetAttribute("AmmoFills", ((one:GetAttribute("AmmoFills") or 0) :: number) + 1)
		end
	end
end

function Sidearm.firedAt(player: Player): number
	local shooter = shooters[player]
	return if shooter then shooter.firedAt else -math.huge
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
		shooters[player] = { rates = {}, awayAt = 0, firedAt = -math.huge, rounds = kept[player.UserId] or {} }
		kept[player.UserId] = nil
		-- Their screen starts from the same (client/Sidearm.luau).
		for kind, rounds in shooters[player].rounds do
			player:SetAttribute("Kept" .. kind, rounds)
		end
		player:GetAttributeChangedSignal("InHand"):Connect(function()
			share(player)
		end)
		share(player)
	end
	Players.PlayerAdded:Connect(add)
	for _, player in Players:GetPlayers() do
		if not shooters[player] then
			add(player)
		end
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local shooter = shooters[player]
		if shooter and next(shooter.rounds) then
			kept[player.UserId] = shooter.rounds
		end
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
			if shooter.awayAt > 0 then
				local _, seat = bodyOf(player)
				if clock > shooter.awayAt or not seat then
					shooter.awayAt = 0
					Items.brandish(player, nil)
					share(player)
				end
			end
		end
	end)
end

return Sidearm
