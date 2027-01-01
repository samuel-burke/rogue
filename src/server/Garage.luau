--!strict
-- The garage by the base. Walk in or drive in, pick one of the vehicles you have earned
-- (shared/Salvage.luau), and it stands in a bay with your paint on it. What stands still in
-- a bay is mended in a few seconds, whoever it belongs to.
--
--   - One vehicle out for each player. Picking another one puts the first away
--   - It comes back with the hull it went away with. Only the mending helps
--   - A wreck that is left out there, or that the river has, is gone until the next day
--   - The army truck, the town's cars and the roadster stand where they always did
--
-- It is there when the test lot is not: `Config.TestLot` true brings back the lot with one of
-- everything and takes this away (server/TestLot.luau).
--
--   Garage.build(round)   once, before Surfaces.dress
--
-- On each player: Garage (JSON: out, isHere, hull, lost) and GarageSays (JSON: a word why
-- not). On the round: the remote GarageAsk ("Take", kind).
--
-- A vehicle that is put away is kept, out of the world, for the next who asks for one of its
-- kind. Nothing in Truck.luau ever has to take one apart.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Rules = require(ReplicatedStorage.Shared.GarageRules)
local Salvage = require(ReplicatedStorage.Shared.Salvage)
local Skins = require(ReplicatedStorage.Shared.Skins)
local CarDamage = require(script.Parent.CarDamage)
local GarageHall = require(script.Parent.GarageHall)
local TownCars = require(script.Parent.TownCars)
local Truck = require(script.Parent.Truck)
local VehicleHull = require(script.Parent.VehicleHull)

local STEP = 0.25
local ASK_GAP = 0.4
local SEAT_AFTER = 0.6 -- seconds: Truck.reset holds on to whoever was aboard for half a one
local AWAY = CFrame.new(0, 900, 0) -- where one stands that is put away. Far from every check
local FULL = 100

-- `home` is new on the handle (Truck.add): where it goes back to by itself.
type Out = {
	kind: string,
	handle: Truck.Handle,
	model: Model,
	emptyFor: number,
	wasSunk: boolean,
	isLeft: boolean, -- its player is gone
	bay: number, -- its own, where it goes when it has to go back
}

local Garage = {}

local round: Instance
local hall: GarageHall.Hall
local kinds: { [string]: string } = {} -- what there is, and its title
local spare: { [string]: { Out } } = {}
local out: { [number]: Out } = {} -- by UserId
local hurt: { [number]: { [string]: number } } = {} -- what is left of each, if not all
local lost: { [number]: { [string]: boolean } } = {} -- until the next day
local askedAt: { [number]: number } = {}
local isBusy: { [number]: boolean } = {}
local shown: { [number]: string } = {}
local saysNumber = 0
local wasHull: { [Instance]: number } = {}
local pausedFor: { [Instance]: number } = {}

for _, step in Salvage.ORDER do
	if step.kind ~= "Roadster" then -- there is only one of it (Car.luau), by the base
		kinds[step.kind] = step.title
	end
end

-- WHO AND WHERE ---------------------------------------------------------------------

local function living(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	return humanoid, root
end

local function isAnybodyNear(at: Vector3, reach: number): boolean
	for _, player in Players:GetPlayers() do
		local _, root = living(player)
		if root and (root.Position - at).Magnitude < reach then
			return true
		end
	end
	return false
end

local function hullOf(model: Instance): number
	return (model:GetAttribute("Hull") or FULL) :: number
end

local function isLoaded(own: Out): boolean
	return own.model:GetAttribute("Loaded") == true
end

local function roadster(): Model?
	local model = CollectionService:GetTagged("ThrusterCar")[1]
	return if model and model:IsA("Model") then model else nil
end

-- Everything with wheels that is in the world, its middle, and what mends it.
local function everything(visit: (model: Instance, root: BasePart, mend: (number) -> ()) -> ())
	local function town(root: BasePart?)
		local model = root and root.Parent
		if root and model and model:IsDescendantOf(Workspace) then
			visit(model, root, function(amount: number)
				VehicleHull.mend(model, amount)
			end)
		end
	end
	for _, handle in TownCars.all() do
		town(handle.root())
	end
	town(Truck.root())
	local car = roadster()
	if car and car.PrimaryPart then
		visit(car, car.PrimaryPart, CarDamage.mend)
	end
end

local function bayFrame(bay: number): CFrame
	local x, z = Rules.middle(bay)
	return CFrame.new(x, MapPlan.TOP, z) * CFrame.Angles(0, math.pi, 0) -- its nose to the road
end

-- Nothing in it, nobody in it and nothing across its way out. `except` is a vehicle that is
-- about to go, and whoever sits in it goes with it.
local function isFree(bay: number, except: Instance?): boolean
	local free = true
	everything(function(model, root)
		if model ~= except and Rules.blocks(bay, root.Position.X, root.Position.Z) then
			free = false
		end
	end)
	if not free then
		return false
	end
	local ignored: { Instance } = { hall.folder, except }
	local x, z = Rules.middle(bay)
	for _, player in Players:GetPlayers() do
		local humanoid, root = living(player)
		if humanoid and except and humanoid.SeatPart and humanoid.SeatPart:IsDescendantOf(except) then
			table.insert(ignored, player.Character :: Model)
		elseif root and math.abs(root.Position.X - x) < Rules.WIDE / 2 - 0.5 and math.abs(root.Position.Z - z) < Rules.LONG / 2 then
			return false
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true -- one of EON's, or what is left of it
	return #Workspace:GetPartBoundsInBox(CFrame.new(x, 4.5, z), Vector3.new(Rules.WIDE - 4, 6, Rules.LONG - 3), params) == 0
end

local function freeBay(x: number, except: Instance?): number?
	for _, bay in Rules.nearest(x) do
		if isFree(bay, except) then
			return bay
		end
	end
	return nil
end

-- TELLING ------------------------------------------------------------------------------

local function publish(player: Player)
	local own = out[player.UserId]
	local text = HttpService:JSONEncode({
		out = if own then own.kind else "",
		isHere = own ~= nil and Rules.isIn(own.handle.root().Position.X, own.handle.root().Position.Z),
		hull = hurt[player.UserId] or {},
		now = if own then hullOf(own.model) else FULL,
		lost = lost[player.UserId] or {},
	})
	if shown[player.UserId] ~= text then
		shown[player.UserId] = text
		player:SetAttribute("Garage", text)
	end
end

local function say(player: Player, text: string)
	saysNumber += 1
	player:SetAttribute("GarageSays", HttpService:JSONEncode({ number = saysNumber, text = text }))
end

-- OUT AND AWAY -----------------------------------------------------------------------------

-- Off the road and out of the world. What is left of it is written down.
local function putAway(user: number)
	local own = out[user]
	if not own then
		return
	end
	local left = hullOf(own.model)
	local hulls, gone = hurt[user] or {}, lost[user] or {}
	hurt[user], lost[user] = hulls, gone
	if own.wasSunk or left <= 0 then
		gone[own.kind] = true
		hulls[own.kind] = Rules.TOWED
	else
		hulls[own.kind] = if left < FULL then left else nil
	end
	out[user] = nil
	local at = own.handle.root().Position
	if #own.handle.seated() > 0 then
		-- They get out where it stands now, and not where its bay is.
		own.handle.home(CFrame.new(at.X, MapPlan.TOP, at.Z) * (own.handle.root().CFrame - at))
	end
	own.handle.reset() -- doors shut, lamps off, guns cold, nobody aboard
	own.handle.home(AWAY)
	own.handle.placeAt(AWAY)
	own.model.Parent = nil -- it is held by `spare`, and by Truck.luau
	wasHull[own.model], pausedFor[own.model] = nil, nil
	table.insert(spare[own.kind], own)
end

local function bringOut(player: Player, kind: string, bay: number): Out?
	local own = table.remove(spare[kind])
	if not own then
		local make = (TownCars :: any).addKind
		local handle = make and make(kind, hall.folder, bayFrame(bay)) :: Truck.Handle?
		local model = handle and handle.root().Parent
		if not handle or not model then
			return nil -- its model is not in this place
		end
		(TownCars :: any).join(handle) -- a core can go on it, and the river knows it
		-- This file says when it is left behind, not Truck.luau.
		model:SetAttribute("Nearby", 1e6)
		own = { kind = kind, handle = handle, model = model :: Model, emptyFor = 0, wasSunk = false, isLeft = false, bay = bay }
	end
	local new = own :: Out
	new.emptyFor, new.wasSunk, new.isLeft, new.bay = 0, false, false, bay
	out[player.UserId] = new
	new.model.Parent = hall.folder
	new.handle.home(bayFrame(bay))
	new.handle.placeAt(bayFrame(bay))
	VehicleHull.reset(new.model)
	local left = (hurt[player.UserId] or {})[kind]
	if left then
		VehicleHull.hit(new.model, FULL - left)
	end
	new.model:SetAttribute("Paint", player:GetAttribute(Skins.attribute("Vehicle")))
	return new
end

-- Everybody who was in the old one sits in the new one, as far as it has seats.
local function takeSeats(own: Out, crew: { Player })
	local seats: { Seat } = {}
	for _, item in own.model:GetChildren() do
		if item:IsA("Seat") or item:IsA("VehicleSeat") then
			if item.Name == "DriverSeat" then
				table.insert(seats, 1, item :: any)
			else
				table.insert(seats, item :: any)
			end
		end
	end
	for index, player in crew do
		local seat = seats[index]
		local humanoid = living(player)
		if seat and humanoid and not humanoid.SeatPart and not seat.Occupant and player.Character then
			-- To the seat first, or the vehicle can jump to them (Truck.luau).
			player.Character:PivotTo(seat.CFrame * CFrame.new(0, 2, 0))
			task.wait(0.1)
			if humanoid.Health > 0 and not humanoid.SeatPart and not seat.Occupant then
				seat:Sit(humanoid)
			end
		end
	end
end

-- Who is in it, the driver first.
local function aboard(own: Out): { Player }
	local crew: { Player } = {}
	for _, item in own.model:GetChildren() do
		if item:IsA("Seat") or item:IsA("VehicleSeat") then
			local humanoid = item.Occupant
			local player = humanoid and humanoid.Parent and Players:GetPlayerFromCharacter(humanoid.Parent :: Model)
			if player then
				if item.Name == "DriverSeat" then
					table.insert(crew, 1, player)
				else
					table.insert(crew, player)
				end
			end
		end
	end
	return crew
end

local function take(player: Player, kind: string)
	local humanoid, root = living(player)
	if not humanoid or not root or not Rules.isIn(root.Position.X, root.Position.Z) or round:GetAttribute("State") == "Result" then
		return
	end
	local seat = humanoid.SeatPart
	if seat and seat.Name ~= "DriverSeat" then
		return
	end
	local user = player.UserId
	if not Salvage.mayDrive(player:GetAttribute("DriveTier"), kind) then
		return
	end
	if lost[user] and lost[user][kind] then
		say(player, "GONE UNTIL TOMORROW")
		return
	end
	local own = out[user]
	local isDriving = own ~= nil and seat ~= nil and seat:IsDescendantOf(own.model)
	if own then
		local at = own.handle.root().Position
		if own.handle.isSunk() then
			say(player, `THE RIVER HAS YOUR {kinds[own.kind]}`)
			return
		elseif isLoaded(own) then
			say(player, "EON'S CORE IS STILL ON IT")
			return
		elseif own.kind == kind and Rules.isIn(at.X, at.Z) then
			say(player, "IT STANDS HERE")
			return
		elseif not isDriving and #own.handle.seated() > 0 then
			say(player, `SOMEBODY IS IN YOUR {kinds[own.kind]}`)
			return
		end
	end
	local bay: number? = nil
	if own and isDriving then
		bay = Rules.bayAt(own.handle.root().Position.X, own.handle.root().Position.Z)
		bay = if bay and isFree(bay, own.model) then bay else nil
	end
	bay = bay or freeBay(root.Position.X, if own then own.model else nil)
	if not bay then
		say(player, "NO BAY IS FREE")
		return
	end
	local crew = if own and isDriving then aboard(own) else {}
	if own then
		putAway(user)
		if lost[user][kind] then
			say(player, "A WRECK. BACK TOMORROW")
			publish(player)
			return
		end
	end
	local new = bringOut(player, kind, bay)
	publish(player)
	if not new then
		say(player, "NOT HERE YET")
		return
	end
	if #crew > 0 then
		task.wait(SEAT_AFTER)
		if out[user] == new then
			takeSeats(new, crew)
		end
	end
end

local function onAsk(player: Player, action: unknown, kind: unknown)
	local user, clock = player.UserId, os.clock()
	if action ~= "Take" or type(kind) ~= "string" or not kinds[kind] then
		return
	elseif isBusy[user] or clock - (askedAt[user] or -ASK_GAP) < ASK_GAP then
		return
	end
	askedAt[user], isBusy[user] = clock, true
	local ok, why = pcall(take, player, kind)
	isBusy[user] = nil
	if not ok then
		warn(`Garage: {why}`)
	end
end

-- ALL THE TIME --------------------------------------------------------------------------------

-- What stands still in a bay gets better, whoever's it is.
local function mendAll(dt: number)
	local looks: { [number]: string } = {}
	everything(function(model, root, mend)
		local bay = Rules.bayAt(root.Position.X, root.Position.Z)
		if not bay then
			wasHull[model] = nil
			return
		end
		looks[bay] = looks[bay] or "Taken"
		local hull = hullOf(model)
		if hull < (wasHull[model] or hull) then
			pausedFor[model] = Rules.HIT_PAUSE
		end
		local pause = math.max(0, (pausedFor[model] or 0) - dt)
		pausedFor[model] = if pause > 0 then pause else nil
		local isStill = root.Anchored or root.AssemblyLinearVelocity.Magnitude < Rules.MEND_SPEED
		if hull < FULL and pause == 0 and isStill and model:GetAttribute("Sunk") ~= true then
			mend(Rules.mend(dt))
			looks[bay] = "Mend"
		end
		wasHull[model] = hullOf(model)
	end)
	for bay = 1, Rules.BAYS do
		hall.show(bay, looks[bay] or "Free")
	end
end

-- Left behind: it makes its bay free, or is brought home from out there.
local function watchOut(dt: number)
	for user, own in table.clone(out) do
		local root = own.handle.root()
		if own.handle.isSunk() then
			own.wasSunk = true
			continue
		end
		local isEmpty = #own.handle.seated() == 0
		if own.wasSunk then
			-- The river gave it back with somebody by it, or sent it home as new.
			local x, z = Rules.middle(own.bay)
			local isHome = math.abs(root.Position.X - x) < 3 and math.abs(root.Position.Z - z) < 3
			if isHome and isEmpty then
				putAway(user)
				continue
			end
			own.wasSunk = false
		end
		if not isEmpty or isLoaded(own) then
			own.emptyFor = 0
			continue
		elseif own.isLeft then
			putAway(user)
			continue
		end
		local isHere = Rules.isIn(root.Position.X, root.Position.Z)
		if isAnybodyNear(root.Position, if isHere then Rules.NEAR_BAY else Rules.NEAR_OUTSIDE) then
			own.emptyFor = 0
			continue
		end
		own.emptyFor += dt
		if own.emptyFor >= (if isHere then Rules.LEFT_IN_BAY else Rules.LEFT_OUTSIDE) then
			putAway(user)
		end
	end
end

-- One that was on its roof goes back to its bay by itself (Truck.luau), and somebody else can
-- stand there by then.
local function moveApart()
	for user, own in table.clone(out) do
		local root = own.handle.root()
		local x, z = Rules.middle(own.bay)
		if math.abs(root.Position.X - x) > 1 or math.abs(root.Position.Z - z) > 1 then
			continue
		end
		local isShared = false
		everything(function(model, other)
			if model ~= own.model and (other.Position - root.Position).Magnitude < 9 then
				isShared = true
			end
		end)
		if isShared and not own.handle.isSunk() then
			local bay = freeBay(x, own.model)
			if bay then
				own.bay = bay
				own.handle.home(bayFrame(bay))
				own.handle.placeAt(bayFrame(bay))
			elseif #own.handle.seated() == 0 and not isLoaded(own) then
				putAway(user)
			end
		end
	end
end

-- THE DAYS ------------------------------------------------------------------------------------

-- For the picture at the end everybody is stood in a row, and out of whatever they sit in. It
-- is also when what was lost comes back.
local function endDay()
	for user in table.clone(out) do
		putAway(user)
	end
	table.clear(lost)
end

local function watchRound()
	local before = round:GetAttribute("State")
	round:GetAttributeChangedSignal("State"):Connect(function()
		local state = round:GetAttribute("State")
		if state == "Result" or (state == "Quiet" and before ~= "Result") then
			endDay()
		end
		before = state
	end)
	local wasOver = (round:GetAttribute("GameEnd") or "") ~= ""
	round:GetAttributeChangedSignal("GameEnd"):Connect(function()
		local isOver = (round:GetAttribute("GameEnd") or "") ~= ""
		if wasOver and not isOver then
			-- A new game: everything is as new.
			endDay()
			table.clear(hurt)
		end
		wasOver = isOver
	end)
end

function Garage.build(newRound: Instance)
	if Config.TestLot or not Config.WideMap then
		return
	end
	round = newRound
	hall = GarageHall.build()
	for kind in kinds do
		spare[kind] = {}
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = "GarageAsk"
	remote.Parent = round
	remote.OnServerEvent:Connect(onAsk)
	watchRound()
	Players.PlayerAdded:Connect(function(player: Player)
		local own = out[player.UserId]
		if own then
			own.isLeft = false
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local own = out[player.UserId]
		if own then
			own.isLeft = true -- somebody else may be in it
		end
		shown[player.UserId], askedAt[player.UserId], isBusy[player.UserId] = nil, nil, nil
	end)
	task.spawn(function()
		local passed = 0
		while true do
			local dt = task.wait(STEP)
			mendAll(dt)
			passed += dt
			if passed >= 1 then
				watchOut(passed)
				moveApart()
				passed = 0
			end
			for _, player in Players:GetPlayers() do
				publish(player)
			end
		end
	end)
end

return Garage
