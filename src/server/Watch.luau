--!strict
-- The computer on the middle table, while somebody is out on a strike: one of those at home
-- uses it and helps them. What it does and when EON lies on it is in shared/WatchRules.luau,
-- what stands out there in WatchFixtures.luau, the screen in client/Watch.luau.
--
--   Watch.build(round, room)   once, after Sortie.build
--
-- Nothing here is needed for a strike, and while everybody is out there (always so for
-- somebody alone) there is no one to use it, and nothing here does anything.
--
-- The remote WatchDesk, from a client: "Use" with a site's id, "Leave". To one: "Open",
-- "Close", "Frame" with what is on the screen (everybody near the table), "Off" when there
-- is nothing on it any more. Which of what is in the air is not real is never sent. What
-- the beam finds (`echo`) is: that is how they can tell.
--
-- In Studio, on Workspace: HuntWatch = true is a strike that is not there, for the screen
-- (WatchDrill.luau). HuntWatch = "Horn", "Flood" or "Gate" sets off the nearest of those.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local WatchRules = require(ReplicatedStorage.Shared.WatchRules)
local Helicopter = require(script.Parent.Helicopter)
local Sortie = require(script.Parent.Sortie)
local Truck = require(script.Parent.Truck)
local WatchDrill = require(script.Parent.WatchDrill)
local WatchFixtures = require(script.Parent.WatchFixtures)

local STEP = 1 / 15
local FRAME = 1 / 8
local HOME = Vector3.new(0, 0, 50) -- as in Sortie.luau
local AWAY = 70 -- somebody has to be this far from it
local SEAT, NEAR = 13, 42 -- studs from the table: to use it, and to see what is on it
local ASK_GAP = 0.12

local Watch = {}

local remote: RemoteEvent
local prompt: ProximityPrompt
local fixtures: WatchFixtures.Fixtures
local random = Random.new()
local desk = WatchRules.desk()
local liar: WatchRules.Liar? = nil
local strikeId: number? = nil
local holder: Player? = nil
local askedAt = 0
local shown: { [Player]: boolean } = {} -- who has something on the table's screen
local wasDown: { [string]: boolean } = {}
local air: any = Helicopter -- or the drill's
local caught: { [string]: boolean } = {} -- a lamp that has blinded it

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

local function toTable(player: Player): number
	local root = rootOf(player)
	return if root then ((root.Position - Config.TablePosition) * Vector3.new(1, 0, 1)).Magnitude else math.huge
end

local function isDrill(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute("HuntWatch") == true
end

-- The strike, as long as anybody is far enough out for it.
local function sceneNow(dt: number): (Sortie.Scene?, boolean)
	local scene = Sortie.scene()
	if scene then
		for player in scene.out do
			local root = rootOf(player)
			if root and ((root.Position - HOME) * Vector3.new(1, 0, 1)).Magnitude > AWAY then
				return scene, false
			end
		end
	end
	if isDrill() then
		return WatchDrill.scene(dt), true
	end
	return nil, false
end

local function stand()
	local player = holder
	holder = nil
	if player and player.Parent then
		remote:FireClient(player, "Close")
	end
end

local function isRunning(): boolean
	return strikeId ~= nil
end

local function sit(player: Player)
	if not holder and isRunning() and toTable(player) <= SEAT then
		holder = player
		remote:FireClient(player, "Open")
	end
end

-- What one of them does the moment it goes on.
local function use(site: WatchRules.Site)
	caught[site.id] = nil
	if site.kind == "Horn" then
		local at = Vector3.new(site.x, 0, site.z)
		air.lure(at, WatchRules.LASTS.Horn)
	end
end

local function ask(player: Player, what: unknown, id: unknown)
	if player ~= holder then
		return
	elseif what == "Leave" then
		stand()
		return
	end
	local now = os.clock()
	if what ~= "Use" or not isRunning() or now - askedAt < ASK_GAP or toTable(player) > SEAT then
		return
	end
	askedAt = now
	local site = WatchRules.use(desk, id, now)
	if site then
		use(site)
	end
end

-- Whoever is on foot and whatever has wheels, for the shutters.
local function isInTheWay(site: WatchRules.Site, scene: Sortie.Scene?): boolean
	local parts: { BasePart } = {}
	local truck = Truck.root()
	if truck then
		table.insert(parts, truck)
	end
	if scene then
		table.insert(parts, scene.vehicle)
	end
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root then
			table.insert(parts, root)
		end
	end
	for _, part in parts do
		if WatchRules.trips(site, part.Position, part.AssemblyLinearVelocity) then
			return true
		end
	end
	return false
end

local function stepFixtures(scene: Sortie.Scene?, now: number)
	for _, site in WatchRules.SITES do
		local id = site.id
		local isOn = WatchRules.isOn(desk, id, now)
		if isOn and site.kind == "Gate" and isInTheWay(site, scene) then
			desk.on[id] = nil
			isOn = false
		elseif isOn and site.kind == "Flood" and not caught[id] then
			caught[id] = air.dazzle(Vector3.new(site.x, 0, site.z), WatchRules.REACH.Flood, WatchRules.BLIND) or nil
		end
		local isDown = isOn and site.kind == "Gate" and WatchRules.isDown(desk, id, now)
		if isDown and not wasDown[id] and scene then
			for _, drone in scene.drones do
				if WatchRules.isUnder(site, drone.at) then
					Sortie.fell(drone.model)
				end
			end
		end
		wasDown[id] = isDown or nil
		fixtures.set(id, isOn, isDown)
	end
end

local function short(list: { number }, at: Vector3)
	table.insert(list, math.round(at.X * 2) / 2)
	table.insert(list, math.round(at.Z * 2) / 2)
end

-- What is on the screen now. `before` is when the last one was made.
local function frameOf(scene: Sortie.Scene, now: number, before: number): any
	local people, sky, drones, echo = {}, {}, {}, {}
	local function real(at: Vector3)
		if WatchRules.hasPassed(before, now, at) then
			short(echo, at)
		end
	end
	local car = scene.vehicle
	real(car.Position)
	for player in scene.out do
		local root = rootOf(player)
		local humanoid = root and (player.Character :: Model):FindFirstChildOfClass("Humanoid")
		if root and humanoid and not humanoid.SeatPart then
			short(people, root.Position)
			real(root.Position)
		end
	end
	for _, drone in scene.drones do
		short(drones, drone.at)
		real(drone.at)
	end
	local state = air.state()
	local heli: WatchRules.Air? = nil
	if state then
		heli = { at = state.at, isHot = state.mode == "Lock" or state.mode == "Pulse" or state.mode == "Fire" }
		real(state.at)
	end
	local mind = liar or WatchRules.liar(random, now)
	liar = mind
	local mayLie = holder ~= nil and WatchRules.mayLie(scene.day, scene.plugs)
	for _, it in WatchRules.air(mind, now, now - before, mayLie, heli, car.Position) do
		short(sky, it.at)
		table.insert(sky, if it.isHot then 1 else 0)
	end
	local ready, on = {}, {}
	for kind in WatchRules.REST do
		ready[kind] = WatchRules.left(desk, kind, now)
	end
	for id in desk.on do
		on[id] = if caught[id] then 2 else 1
	end
	local look = car.CFrame.LookVector
	return {
		car = { car.Position.X, car.Position.Z, math.deg(math.atan2(look.Z, look.X)) },
		people = people,
		air = sky,
		drones = drones,
		echo = echo,
		place = if scene.place then { scene.place.X, scene.place.Z } else nil,
		beam = WatchRules.beam(now),
		ready = ready,
		on = on,
	}
end

local function show(scene: Sortie.Scene?, now: number, before: number)
	local frame = if scene then frameOf(scene, now, before) else nil
	for _, player in Players:GetPlayers() do
		if frame and (player == holder or toTable(player) <= NEAR) then
			shown[player] = true
			remote:FireClient(player, "Frame", frame)
		elseif shown[player] then
			shown[player] = nil
			remote:FireClient(player, "Off")
		end
	end
end

local function step(dt: number, now: number): Sortie.Scene?
	local scene, isPretend = sceneNow(dt)
	air = if isPretend then WatchDrill else Helicopter
	local id = if scene then scene.id else nil
	if id ~= strikeId then
		strikeId = id
		stand()
		desk, liar = WatchRules.desk(), nil
	end
	if holder and (toTable(holder) > SEAT or not holder.Parent) then
		stand()
	end
	local isFree = scene ~= nil and holder == nil
	if prompt.Enabled ~= isFree then
		prompt.Enabled = isFree
	end
	stepFixtures(scene, now)
	return scene
end

-- One of that kind, near whoever is in Studio.
local function preview(kind: string)
	local player = Players:GetPlayers()[1]
	local root = player and rootOf(player)
	local best: WatchRules.Site?, least = nil, math.huge
	for _, site in WatchRules.SITES do
		local far = if root then (root.Position - Vector3.new(site.x, 0, site.z)).Magnitude else 0
		if site.kind == kind and far < least then
			best, least = site, far
		end
	end
	if best then
		desk.on[best.id] = os.clock()
		use(best)
	end
end

function Watch.build(round: Instance, room: Instance)
	if not Config.WideMap then
		return
	end
	fixtures = WatchFixtures.build()
	remote = Instance.new("RemoteEvent")
	remote.Name = "WatchDesk"
	remote.Parent = round
	prompt = Instance.new("ProximityPrompt")
	prompt.Name = "WatchPrompt"
	prompt.ActionText = "USE"
	prompt.ObjectText = "COMPUTER"
	-- E is the code book, on the same table.
	prompt.KeyboardKeyCode = Enum.KeyCode.V
	prompt.GamepadKeyCode = Enum.KeyCode.DPadDown
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = room:WaitForChild("TableScreen")
	prompt.Triggered:Connect(sit)
	remote.OnServerEvent:Connect(ask)
	Players.PlayerRemoving:Connect(function(player: Player)
		shown[player] = nil
		if holder == player then
			holder = nil
		end
	end)
	Sortie.lead = function(drone: Vector3, target: Vector3): Vector3?
		return if next(desk.on) then WatchRules.lead(desk, drone, target, os.clock()) else nil
	end

	local left, framedAt = 0, os.clock()
	RunService.Heartbeat:Connect(function(dt: number)
		left += dt
		if left < STEP then
			return
		end
		local now = os.clock()
		local scene = step(left, now)
		left = 0
		if now - framedAt >= FRAME then
			show(scene, now, framedAt)
			framedAt = now
		end
	end)
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("HuntWatch"):Connect(function()
			local kind = Workspace:GetAttribute("HuntWatch")
			if type(kind) == "string" then
				preview(kind)
			end
		end)
	end
end

return Watch
