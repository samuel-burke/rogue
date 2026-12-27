--!strict
-- EON's walkers on the road, on a strike and off it (shared/RoadWalkerRules.luau has where, when and
-- how many). They are a pack of Raid.luau's: shots, wrecks, the car going through one and
-- blows at people on foot are all in there. In here is what they do about a car, and what
-- one does that has got hold of it (shared/ThrowRules.luau).
--
--   RoadWalkers.leave(day, trip)    a strike goes out
--   RoadWalkers.tell(info)          ten times a second while it lasts, as RoadTraps.tell
--   RoadWalkers.roam(day, info)     the same with no strike on: now and then, all day long
--   RoadWalkers.build()             once
--   RoadWalkers.isNear(x, z)        some stand there now: no trap of the road's as well
--
-- In Studio, on Workspace: HuntChase = true has them at every place, every time.
-- HuntRoadWar = "Tracker" and so on: that war machine next time, wherever it is.
-- HuntGrab = true: every one gets hold of the car. False: none does.
-- Off switch: Config.RoadWalkers = false.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local RaidRules = require(ReplicatedStorage.Shared.RaidRules)
local Rules = require(ReplicatedStorage.Shared.RoadWalkerRules)
local ThrowRules = require(ReplicatedStorage.Shared.ThrowRules)
local TrapRules = require(ReplicatedStorage.Shared.RoadTrapRules)
local Raid = require(script.Parent.Raid)
local Ride = require(script.Parent.Ride)
local War = require(script.Parent.War)

export type Info = {
	car: BasePart?, -- with somebody in it, or nil
	riders: { Player },
	isHomeward: boolean,
	hurt: (amount: number, at: Vector3) -> (),
	near: () -> (),
}
type One = { walker: any, index: number, blowAt: number, restAt: number, isPassed: boolean, gap: number, at: Vector3, goal: Vector3?, wasOn: boolean, left: number, pace: Vector3, top: number }
type Group = { spot: any, pack: Raid.Pack, ones: { One }, count: number, isOut: boolean, wasAhead: boolean }

local FLAT = Vector3.new(1, 0, 1)
local FRESH = 0.5
local SAME = 400 -- as if it were that much further off: rather not the same place twice running
local STAY = 4 -- seconds after the strike ended

local RoadWalkers = {}

local folder: Folder
local info: Info? = nil
local toldAt = -math.huge
local day = 1
local budget = { out = 0, home = 0 }
local spent: { [any]: boolean } = {}
local group: Group? = nil
local random = Random.new()
local big: { at: Vector3, machine: War.Machine }? = nil -- one war machine by the road (Outposts.luau steps it)
local met = 0 -- lots of them today with no strike on
local isRoaming, nextAt = false, 0 -- with no strike on, and when the next may come
local fastest, fastestAt = 0, 0 -- the car, in the last moment

local function isForced(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute("HuntChase") == true
end

local function grabs(walker: any, pace: number): boolean
	local forced = if RunService:IsStudio() then Workspace:GetAttribute("HuntGrab") else nil
	if forced ~= nil then
		return forced == true and not walker.isHeavy
	end
	return ThrowRules.grabs(pace, walker.isHeavy, random:NextNumber())
end

-- Whoever is on foot, or in something other than the car they are after as a car.
local function crowd(): { any }
	local list = {}
	local car = if info and os.clock() - toldAt < FRESH then info.car else nil
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
			local ride = Ride.of(humanoid)
			if not humanoid.SeatPart or (ride and ride.root ~= car) then
				table.insert(list, { player = player, root = root })
			end
		end
	end
	return list
end

local function clear()
	if group then
		group.pack.clear()
		group = nil
	end
end

local function face(walker: any, way: Vector3, dt: number)
	way *= FLAT
	if way.Magnitude > 0.05 then
		local turned = walker.look:Lerp(way.Unit, math.min(1, 7 * dt))
		walker.look = if turned.Magnitude > 0.05 then turned.Unit else way.Unit
	end
end

-- With nobody on foot to go for.
local function act(own: Group, one: One, dt: number): string
	local walker, clock = one.walker, os.clock()
	local told = if clock - toldAt < FRESH then info else nil
	local car = told and told.car
	local model = walker.frame.model
	if told and car then
		local way = (car.Position - walker.at) * FLAT
		local isBeside = way.Magnitude < Rules.REACH and math.abs(car.Position.Y - walker.at.Y) < 6
		if one.blowAt > 0 then
			face(walker, way, dt)
			if clock >= one.blowAt then
				one.blowAt, one.restAt = 0, clock + RaidRules.BLOW_REST
				if isBeside then
					told.hurt(if walker.isHeavy then Rules.HEAVY_BLOW else Rules.BLOW, car.Position:Lerp(walker.at + Vector3.new(0, 3, 0), 0.4))
					Raid.toss(walker, car)
				end
			end
			return "Fight"
		elseif isBeside and car.AssemblyLinearVelocity.Magnitude < RaidRules.RAM_SPEED then
			face(walker, way, dt)
			if clock >= one.restAt then
				one.blowAt = clock + RaidRules.WIND
				walker.swings += 1
				model:SetAttribute("Swing", walker.swings)
			end
			return "Fight"
		end
	end
	local goal
	if own.isOut and told and car and not one.isPassed then
		if not one.goal or Rules.isOpen(own.spot, walker.at, car.Position, car.AssemblyLinearVelocity.Magnitude) then
			one.goal = Rules.goal(own.spot, one.index, own.count, car.Position)
		end
		goal = one.goal
	elseif not own.isOut then
		goal = Rules.standAt(own.spot, one.index, own.count, Rules.WAIT)
	end
	if goal and ((goal - walker.at) * FLAT).Magnitude > 0.4 then
		goal = Vector3.new(goal.X, walker.at.Y, goal.Z)
		face(walker, goal - walker.at, dt)
		local at = RaidRules.walk(walker.at, goal, RaidRules.CHASE * dt)
		walker.at = Vector3.new(at.X, walker.at.Y, at.Z)
		return "Walk"
	end
	if car then
		face(walker, car.Position - walker.at, dt)
	end
	return "Stand"
end

-- On the bonnet. It beats on it until it is shaken off, shot, or the car stands.
local function ride(own: Group, one: One, dt: number)
	local walker, clock = one.walker, os.clock()
	local told = if clock - toldAt < FRESH * 2 then info else nil
	local car = told and told.car
	local body = walker.frame.body
	walker.at = body.Position - Vector3.new(0, RaidRules.MIDDLE, 0)
	local speed = if car then car.AssemblyLinearVelocity * FLAT else Vector3.zero
	if not told or not car or (speed.Magnitude < ThrowRules.STOPPED and one.pace.Magnitude < ThrowRules.STOPPED) then
		Raid.letGo(walker)
		-- What it stays near to is where it got off.
		own.pack.middle = walker.at
		one.blowAt, one.restAt = 0, clock + 0.8
		return
	end
	-- How hard the car pulls away from under it. Speeding up only presses it to the glass.
	local pull = (speed - one.pace) / ThrowRules.TIRED
	one.pace += (speed - one.pace) * math.min(1, dt / ThrowRules.TIRED)
	-- What it had a moment ago it still has when the car stops under it.
	one.top = math.max(one.pace.Magnitude, one.top - ThrowRules.FORGETS * dt)
	local ahead = pull:Dot(car.CFrame.LookVector)
	if ahead > 0 then
		pull -= car.CFrame.LookVector * ahead
	end
	one.left = ThrowRules.hold(one.left, pull.Magnitude, dt)
	if one.left <= 0 or car.CFrame.UpVector.Y < ThrowRules.OVER then
		walker.side = if pull:Dot(car.CFrame.RightVector) > 0 then -1 else 1
		Raid.throw(walker, if one.pace.Magnitude > 1 then one.pace.Unit * one.top else one.pace)
		told.near()
	elseif one.blowAt > 0 then
		if clock >= one.blowAt then
			one.blowAt, one.restAt = 0, clock + ThrowRules.EVERY - RaidRules.WIND
			told.hurt(ThrowRules.BLOW, body.Position)
		end
	elseif clock >= one.restAt then
		one.blowAt = clock + RaidRules.WIND
		walker.swings += 1
		walker.frame.model:SetAttribute("Swing", walker.swings)
	end
end

local function put(spot: any, isHomeward: boolean)
	local crew = #Players:GetPlayers()
	local count = Rules.count(day, crew)
	local pack = Raid.pack(folder, Vector3.new(spot.x, 0, spot.z), 45)
	local own: Group = { spot = spot, pack = pack, ones = {}, count = count, isOut = false, wasAhead = false }
	for index = 1, count do
		pack.send(Rules.standAt(spot, index, count, Rules.OFF), crew, index == count and Rules.hasHeavy(day, isHomeward))
		table.insert(own.ones, { walker = pack.list[#pack.list], index = index, blowAt = 0, restAt = 0, isPassed = false, gap = math.huge, at = Vector3.zero, goal = nil, wasOn = false, left = ThrowRules.HOLDS, pace = Vector3.zero, top = 0 })
	end
	pack.after = function(walker: any, isBusy: boolean, dt: number): string?
		if isBusy then
			return nil
		end
		for _, one in own.ones do
			if one.walker == walker then
				return act(own, one, dt)
			end
		end
		return nil
	end
	pack.grabs = function(walker: any, chassis: BasePart): boolean
		local speed = chassis.AssemblyLinearVelocity * FLAT
		for _, one in own.ones do
			-- One at a time.
			if one.walker.grip then
				return false
			end
		end
		for _, one in own.ones do
			local told = if os.clock() - toldAt < FRESH then info else nil
			if one.walker == walker and told and told.car == chassis and not one.wasOn and grabs(walker, speed.Magnitude) then
				one.wasOn, one.isPassed = true, true
				one.left, one.pace, one.top = ThrowRules.HOLDS, speed, speed.Magnitude
				one.blowAt, one.restAt = 0, os.clock() + 0.7
				Raid.grab(walker, chassis)
				told.hurt(Rules.DENT, chassis.Position:Lerp(walker.at + Vector3.new(0, 3, 0), 0.5))
				return true
			end
		end
		return false
	end
	pack.struck = function(walker: any, chassis: BasePart)
		local told = if os.clock() - toldAt < FRESH * 2 then info else nil
		for _, one in own.ones do
			if one.walker == walker then
				one.isPassed = true
				if told then
					told.hurt(if walker.isHeavy then Rules.HEAVY_DENT else Rules.DENT, chassis.Position:Lerp(walker.at + Vector3.new(0, 3, 0), 0.5))
				end
			end
		end
	end
	pack.rides = function(walker: any, dt: number)
		for _, one in own.ones do
			if one.walker == walker then
				ride(own, one, dt)
			end
		end
	end
	group = own
end

-- True if one stands there now in place of the walkers.
local function putBig(spot: any): boolean
	local forced = if RunService:IsStudio() then Workspace:GetAttribute("HuntRoadWar") else nil
	local kind: any = forced or Rules.WAR_KINDS[random:NextInteger(1, #Rules.WAR_KINDS)]
	if not Config.Outposts or not War.has(kind) or not (forced or Rules.hasWar(spot, met, random:NextNumber())) then
		return false
	end
	local middle = Vector3.new(spot.x, 0, spot.z)
	big = { at = middle, machine = War.guard(kind, Rules.standAt(spot, 1, 1, Rules.OFF), middle, #Players:GetPlayers(), day, function() end, Rules.WAR_SEES) }
	return true
end

local function stepBig()
	local own = big
	if not own then
		return
	end
	local least = math.huge
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			least = math.min(least, ((character:GetPivot().Position - own.at) * FLAT).Magnitude)
		end
	end
	if own.machine.isGone or least > Rules.WAR_LEFT then
		War.dismiss(own.machine)
		big = nil
		nextAt = os.clock() + random:NextNumber(Rules.ROAM_AGAIN[1], Rules.ROAM_AGAIN[2])
	end
end

local function step(dt: number)
	local clock = os.clock()
	stepBig()
	local told = if clock - toldAt < FRESH then info else nil
	local car = told and told.car
	local own = group
	-- Round the corner is only for when there is nothing on this road.
	if not own or (car and not own.isOut and not Rules.isOnLine(own.spot, car.Position)) then
		if not told or not car then
			return
		end
		local way = if told.isHomeward then "home" else "out"
		local isDue = if isRoaming then clock >= nextAt else (budget :: any)[way] > 0
		if not own and not isForced() and not isDue then
			return
		elseif isRoaming and big then
			return
		end
		local best, least = nil, math.huge
		for _, spot in Rules.SPOTS do
			local far = ((Vector3.new(spot.x, 0, spot.z) - car.Position) * FLAT)
			local isAhead = far:Dot(car.AssemblyLinearVelocity) > 0
			local score = far.Magnitude + (if Rules.isOnLine(spot, car.Position) then 0 else 1000) + (if isRoaming and spent[spot] then SAME else 0)
			local isFree = isForced() or isRoaming or not spent[spot]
			if isFree and isAhead and score < least and far.Magnitude < Rules.SEEN and far.Magnitude > (if isRoaming then Rules.ROAM_NEAREST else Rules.NEAREST) then
				best, least = spot, score
			end
		end
		if best and (not own or least < 1000) then
			clear()
			if isRoaming and putBig(best) then
				spent[best] = true
				return
			end
			put(best, told.isHomeward)
		end
		own = group
		if not own then
			return
		end
	end

	if car then
		local speed = (car.AssemblyLinearVelocity * FLAT).Magnitude
		if speed > fastest or clock - fastestAt > 0.4 then
			fastest, fastestAt = speed, clock
		end
		for _, one in own.ones do
			one.gap = ((one.walker.at - car.Position) * FLAT).Magnitude
			one.at = one.walker.at
		end
		if not own.isOut and Rules.isComing(own.spot, car.Position, car.AssemblyLinearVelocity) then
			own.isOut = true
			if told and not isForced() then
				if isRoaming then
					met += 1
					table.clear(spent)
					nextAt = clock + random:NextNumber(Rules.ROAM_AGAIN[1], Rules.ROAM_AGAIN[2])
				else
					local way = if told.isHomeward then "home" else "out"
					;(budget :: any)[way] -= 1
				end
				spent[own.spot] = true
			end
		end
	end

	own.pack.step(dt, crowd())

	for index = #own.ones, 1, -1 do
		local one = own.ones[index]
		if one.walker.isGone then
			table.remove(own.ones, index)
		elseif car and own.isOut and not one.isPassed then
			local along = TrapRules.along(own.spot)
			local past = (car.Position - one.walker.at):Dot(along) * math.sign(car.AssemblyLinearVelocity:Dot(along))
			if past > 3 and past < 60 then
				one.isPassed = true
				if told and fastest > Rules.CLOSE_SPEED and one.gap < Rules.CLOSE then
					told.near()
				end
			end
		end
	end

	-- Out of sight, or it is all over.
	for _, one in own.ones do
		if one.walker.grip and clock - toldAt <= STAY then
			return
		end
	end
	local middle = own.pack.middle
	local far = if car then ((car.Position - middle) * FLAT).Magnitude else 0
	local isAhead = car ~= nil and ((middle - car.Position) * FLAT):Dot(car.AssemblyLinearVelocity) > 0
	local isLeft = car ~= nil and ((own.isOut and far > Rules.GONE and not isAhead) or far > Rules.SEEN * 1.3 or (not own.isOut and far > Rules.NEAREST * 1.5 and not isAhead and car.AssemblyLinearVelocity.Magnitude > 20))
	if own.pack.count() == 0 or isLeft or clock - toldAt > STAY then
		clear()
	end
end

function RoadWalkers.isNear(x: number, z: number): boolean
	local own = group
	return own ~= nil and math.abs(own.spot.x - x) + math.abs(own.spot.z - z) < 110
end

function RoadWalkers.leave(number: number, trip: number)
	clear()
	isRoaming = false
	day = number
	table.clear(spent)
	budget = Rules.budget(number, trip)
end

function RoadWalkers.tell(new: Info)
	info = new
	toldAt = os.clock()
end

function RoadWalkers.roam(number: number, new: Info)
	local clock = os.clock()
	if not isRoaming then
		clear()
		isRoaming = true
		table.clear(spent)
		nextAt = clock + random:NextNumber(Rules.ROAM_FIRST[1], Rules.ROAM_FIRST[2])
	elseif clock - toldAt > STAY then
		nextAt = math.max(nextAt, clock + random:NextNumber(Rules.ROAM_FRESH[1], Rules.ROAM_FRESH[2]))
	end
	if day ~= number then
		met = 0
	end
	day = number
	RoadWalkers.tell(new)
end

function RoadWalkers.build()
	if not Config.RoadWalkers then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "RoadWalkers"
	folder.Parent = Workspace
	local left = 0
	RunService.Heartbeat:Connect(function(dt: number)
		left += dt
		if left >= 1 / 30 then
			step(math.min(left, 0.1))
			left = 0
		end
	end)
end

return RoadWalkers
