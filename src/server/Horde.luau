--!strict
-- EON's pushes (shared/HordeRules.luau has the rules). The machines are walkers of
-- Raid.luau's without a gun, in three packs: each does one of the three jobs.
--
--   Horde.build(round, room)   once, after Hazards.build
--   Horde.isOn()               one is on: EON leaves the consoles alone (Hunt.luau)
--   Horde.isDue()              one waits for the trouble there is to be over: nothing new then
--   Horde.step(dt, clock, isAway, mayCome)   by Hunt.luau. isAway: nobody is at home.
--                              Gives back "Bombers" when they come too, "Beaten" when it is won
--   Horde.stop()               the day is over
--
-- On the round: Horde, the number of the push that is on, or 0.
-- In Studio, on Workspace: HuntHorde = a number begins that push now.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local CrewScale = require(ReplicatedStorage.Shared.CrewScale)
local RaidRules = require(ReplicatedStorage.Shared.RaidRules)
local Rules = require(ReplicatedStorage.Shared.HordeRules)
local TurncoatRules = require(ReplicatedStorage.Shared.TurncoatRules)
local Credits = require(script.Parent.Credits)
local DoorRules = require(ReplicatedStorage.Shared.DoorRules)
local DropRules = require(ReplicatedStorage.Shared.DropRules)
local GarageDoor = require(script.Parent.GarageDoor)
local Drops = require(script.Parent.Drops)
local Hazards = require(script.Parent.Hazards)
local HuntNews = require(script.Parent.HuntNews)
local Raid = require(script.Parent.Raid)
local Ride = require(script.Parent.Ride)
local Smash = require(script.Parent.Smash)
local War = require(script.Parent.War)
local WarRules = require(ReplicatedStorage.Shared.WarRules)

local FLAT = Vector3.new(1, 0, 1)
local HOME = 190 -- studs from the middle that still count as being here

local Horde = {}
Horde.onPatch = nil :: ((amount: number) -> ())? -- Hunt.luau: some of the base is mended

local random = Random.new()
local round: Instance
local folder: Folder
local state: Rules.State? = nil
local packs: { [Rules.Role]: Raid.Pack } = {}
local places: { [any]: Vector3 } = {} -- where each breaker works, or each guard stands
local relay: { mast: any, at: Vector3, left: number }? = nil
local lastRelay = 0
local after: { [any]: any } = {} -- whom each hunter is after
local hasSaid = false
local working = 0
local coming: { WarRules.Kind } = {} -- war machines that this wave still has
local comesIn = 0
local firstSeen: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function people(): { any }
	local list, clock = {}, os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
			firstSeen[character :: Model] = firstSeen[character :: Model] or clock
		end
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 and (not humanoid.SeatPart or Ride.of(humanoid)) and ((root.Position - Rules.MIDDLE) * FLAT).Magnitude < HOME then
			table.insert(list, { player = player, root = root })
		end
	end
	return list
end

local function standing(): number
	local count = #War.list
	for _, pack in packs do
		count += pack.count()
	end
	return count
end

local atDoor: { [boolean]: { [number]: any } } = { [true] = {}, [false] = {} }
local function isAbout(walker: any): boolean
	for _, pack in packs do
		if table.find(pack.list, walker) then
			return true
		end
	end
	return false
end

-- Where it stands before the shut door, and whether that is in the front row.
local function doorSpot(walker: any): (Vector3, boolean)
	local place = DoorRules.claim(atDoor[walker.at.Z > DoorRules.Z], walker, walker.at, isAbout)
	return DoorRules.spot(place, walker.slot, walker.at), place ~= nil
end

local function leaveDoor(walker: any)
	for _, places in atDoor do
		for index, who in places do
			if who == walker then
				places[index] = nil
			end
		end
	end
end

-- With the door shut in the way: to a place before it.
local function via(walker: any, to: Vector3): Vector3
	if DoorRules.isAcross(walker.at, to) and GarageDoor.isShut() then
		return (doorSpot(walker))
	end
	return TurncoatRules.via(walker.at, to)
end

-- Beats on the shut door if it stands at it and wants to be on the other side.
local function beats(walker: any, dt: number): string?
	if not GarageDoor.isShut() or not DoorRules.isAt(walker.at) then
		return nil
	end
	local spot, isFront = doorSpot(walker)
	local gap = (spot - walker.at) * FLAT
	if not isFront or gap.Magnitude > 2.8 then
		return nil
	end
	walker.at += gap * math.min(1, 4 * dt)
	walker.look = Vector3.new(0, 0, if walker.at.Z > DoorRules.Z then -1 else 1)
	if GarageDoor.hit(DoorRules.BLOW * dt) then
		HuntNews.say("The garage door is down. They are inside.", "Bad")
	end
	return "Pound"
end

local goTo: (pack: Raid.Pack, walker: any, goal: Vector3, dt: number) -> boolean

local atDesk: { [any]: { who: any, till: number } } = {}

-- Something to wreck, with nobody near: a desk in the hall. A car with nobody in it is nothing to them.
local function wreck(pack: Raid.Pack, walker: any, dt: number): string?
	-- One machine to a desk, so that they spread over the hall.
	local clock = os.clock()
	local thing = Smash.near(walker.at, function(it: any): boolean
		local has = atDesk[it]
		return has == nil or has.who == walker or clock > has.till
	end)
	if not thing then
		return nil
	end
	atDesk[thing] = { who = walker, till = clock + 0.6 }
	if DoorRules.isAcross(walker.at, thing.stands) then
		local doing = beats(walker, dt)
		if doing then
			return doing
		end
	end
	if ((thing.stands - walker.at) * FLAT).Magnitude > 3 then
		goTo(pack, walker, via(walker, thing.stands), dt)
		return "Walk"
	end
	local way = (thing.at - walker.at) * FLAT
	walker.look = if way.Magnitude > 0.1 then way.Unit else walker.look
	if Smash.hit(thing, dt) then
		Raid.harm(DoorRules.SMASH_HARM)
		if not hasSaid then
			hasSaid = true
			HuntNews.say("They are smashing the computers in the hall.", "Bad")
		end
	end
	return "Pound"
end

goTo = function(pack: Raid.Pack, walker: any, goal: Vector3, dt: number): boolean
	if ((goal - walker.at) * FLAT).Magnitude < 2.2 then
		return true
	end
	Raid.stalk(walker, pack, goal, dt)
	return false
end

-- Whom each of them goes for: the nearest, but not all for the same one.
local function choose(list: { any }, crowd: { any })
	local counts: { [Player]: number } = {}
	local new = {}
	for _, walker in list do
		local best, least = nil, math.huge
		for _, near in crowd do
			local old = after[walker]
			local far = ((near.root.Position - walker.at) * FLAT).Magnitude + (counts[near.player] or 0) * Rules.CROWDS - (if old and old.player == near.player then 12 else 0)
			if far < least then
				best, least = near, far
			end
		end
		if best then
			new[walker] = best
			counts[best.player] = (counts[best.player] or 0) + 1
		end
	end
	after = new
end

local function makePacks()
	local function make(role: Rules.Role, middle: Vector3, radius: number, sees: number): Raid.Pack
		local pack = Raid.pack(folder, middle, radius)
		pack.sees = sees
		pack.fell = Drops.fell
		pack.harder = function(): number
			return if Drops.isOn("Charge") then DropRules.TIMES else 1
		end
		pack.isStunned = function(): boolean
			return Drops.isOn("Pulse")
		end
		packs[role] = pack
		return pack
	end
	local breakers = make("Breaker", Rules.MIDDLE, Rules.RADIUS, Rules.BREAK_SEES)
	breakers.holds = true
	breakers.after = function(walker: any, isBusy: boolean, dt: number): string?
		local goal = places[walker]
		if isBusy or not goal then
			leaveDoor(walker) -- the next one may have its place
			return nil
		elseif GarageDoor.isShut() then
			-- The door first, as many as there is room for.
			local doing = beats(walker, dt)
			if doing then
				return doing
			end
			return if goTo(breakers, walker, (doorSpot(walker)), dt) then "Stand" else "Walk"
		elseif walker.slot % 2 == 0 or walker.at.Z < DoorRules.Z then
			local doing = wreck(breakers, walker, dt)
			if doing then
				return doing
			end
		end
		if not goTo(breakers, walker, goal, dt) then
			return "Walk"
		end
		walker.look = -Vector3.zAxis
		working += 1
		return "Pound"
	end
	local hunters = make("Hunter", Rules.MIDDLE, Rules.RADIUS, Rules.HUNT_SEES)
	-- Into the hall by the garage door, as the turned guard goes.
	hunters.via = function(at: Vector3, to: Vector3, walker: any): Vector3
		if DoorRules.isAcross(at, to) then
			return via(walker, to)
		end
		-- They close in from all sides, not in a row.
		local way = (to - at) * FLAT
		if way.Magnitude > Rules.CLOSES and at.Z > DoorRules.Z then
			local turn = walker.slot * 2.4
			return to + Vector3.new(math.cos(turn), 0, math.sin(turn)) * Rules.ROUND
		end
		return to
	end
	-- Each has somebody of its own, unless another is a good deal nearer.
	hunters.crowds = function(walker: any, near: any): number
		return if after[walker] == near then 0 else Rules.CROWDS
	end
	hunters.after = function(walker: any, isBusy: boolean, dt: number): string?
		if isBusy then
			local prey = after[walker]
			if prey and DoorRules.isAcross(walker.at, prey.root.Position) then
				return beats(walker, dt)
			end
			leaveDoor(walker)
			return nil
		end
		-- Nobody to be seen: then whatever can be broken.
		local doing = wreck(hunters, walker, dt)
		if doing then
			return doing
		end
		return if goTo(hunters, walker, via(walker, Vector3.new(walker.slot % 5 * 9 - 18, 0, 56)), dt) then "Stand" else "Walk"
	end
end

local function drop(model: any)
	Raid.mastDown(model)
end

local function placeRelay()
	lastRelay = lastRelay % #Rules.RELAYS + 1
	local spot = Rules.RELAYS[lastRelay]
	local own: any = { at = spot.at, left = Rules.RELAY_HITS }
	own.mast = Raid.mast(spot.at, function(player: Player)
		if relay ~= own then
			return
		end
		own.left -= 1 / CrewScale.tough(#Players:GetPlayers())
		own.mast.model:SetAttribute("Hits", math.min(1 - own.left / Rules.RELAY_HITS, 0.99))
		if own.left <= 0.01 then
			relay = nil
			drop(own.mast)
			Credits.add(player, "Swat", 1)
			local current = state
			if current then
				current.isCut = true
			end
			HuntNews.say("Its relay is down. No more of them are coming.", "Good")
		end
	end)
	relay = own
	local guards = Raid.pack(folder, spot.at, Rules.GUARD_KEEPS)
	guards.sees = Rules.GUARD_SEES
	guards.after = function(walker: any, isBusy: boolean, dt: number): string?
		if isBusy then
			return nil
		end
		return if goTo(guards, walker, places[walker] or spot.at, dt) then "Stand" else "Walk"
	end
	packs.Guard = guards
	HuntNews.say(`They have put up a relay {spot.name}. More will come while it stands.`, "Bad")
end

local function send(current: Rules.State, role: Rules.Role, crew: number)
	if role == "Guard" and not relay then
		placeRelay()
	end
	local pack = packs[role]
	local number = current.sent[role]
	local from
	if role == "Guard" then
		local turn = number * 2.2
		from = (relay :: any).at + Vector3.new(math.cos(turn), 0, math.sin(turn)) * 9
	else
		from = Rules.FROM[random:NextInteger(1, #Rules.FROM)] + Vector3.new(random:NextNumber(-4, 4), 0, random:NextNumber(-5, 5))
	end
	local isHeavy = role == "Breaker" and Rules.hasHeavy(current.push, current.day) and number == Rules.counts(current.push, crew, current.day).Breaker
	pack.send(from, crew, isHeavy, role == "Hunter" and Rules.isRunner(current.push, current.day, number))
	local walker = pack.list[#pack.list]
	walker.hull.most = math.ceil(walker.hull.most * Rules.tough(current.push, crew))
	walker.hull.left = walker.hull.most
	if walker.isQuick then
		-- Later waves are faster, but somebody who runs stays just ahead of these.
		walker.mind.pace /= Rules.quick(current.push)
	end
	if role == "Guard" then
		places[walker] = from
	elseif role == "Breaker" then
		places[walker] = Rules.WORKS[(number - 1) % #Rules.WORKS + 1]
	end
end

-- One of its war machines comes in from the end of the road, some way behind the first walkers.
local function sendWar(current: Rules.State, dt: number, crew: number)
	if #coming == 0 or current.isCut or standing() >= Rules.room(crew) then
		return
	end
	comesIn -= dt
	if comesIn > 0 then
		return
	end
	comesIn = WarRules.APART * (if crew >= 5 then 0.6 else 1)
	local kind = table.remove(coming, 1) :: WarRules.Kind
	if not War.has(kind) then
		return
	end
	local from = Rules.FROM[random:NextInteger(1, #Rules.FROM)]
	if kind == "Overseer" then
		HuntNews.say("Something big is out there, and it gives the others their orders.", "Bad")
	end
	War.send(kind, from, crew, current.day, 1 + (current.push - 1) * Rules.TOUGHER)
end

local function clearAll()
	War.clear()
	table.clear(coming)
	for _, pack in packs do
		pack.clear()
	end
	table.clear(packs)
	table.clear(places)
	table.clear(atDesk)
	table.clear(atDoor[true])
	table.clear(atDoor[false])
	if relay then
		drop(relay.mast)
		relay = nil
	end
	if round:GetAttribute("Horde") ~= 0 then
		round:SetAttribute("Horde", 0)
	end
end

function Horde.isOn(): boolean
	return state ~= nil and state.isOn
end

function Horde.isDue(): boolean
	return state ~= nil and Rules.isClose(state)
end

local function finish(current: Rules.State, isBeaten: boolean, isSilent: boolean?)
	-- Whatever is still up falls where it stands: EON has let go of them.
	War.fall()
	for _, pack in packs do
		while pack.count() > 0 and pack.dropOne() do
		end
	end
	clearAll()
	Rules.over(current, random:NextNumber())
	if isSilent then
		return
	elseif isBeaten then
		HuntNews.say(if current.push == 1 then "That was all of them. For now." else "All down. It will send more next time.", "Good")
	else
		HuntNews.say("It has called them back.", "Plain")
	end
end

local function mayBegin(isAway: boolean): boolean
	return not isAway
		and Hazards.pressing(state ~= nil and state.dueFor >= Rules.HOLDS) == 0
		and round:GetAttribute("Siege") ~= true
		and ((round:GetAttribute("Blackout") or 0) :: number) < Workspace:GetServerTimeNow()
		and #people() > 0
end

function Horde.step(dt: number, clock: number, isAway: boolean, mayCome: boolean?): ("Bombers" | "Beaten")?
	local day = Raid.day()
	if not day or not Config.Horde then
		return nil
	end
	local current = state
	if not current or current.day ~= day then
		clearAll()
		Drops.clear()
		current = Rules.new(day, random:NextNumber())
		state = current
	end
	assert(current)
	Drops.step()
	local crew = #Players:GetPlayers()
	local forced = if RunService:IsStudio() then Workspace:GetAttribute("HuntHorde") else nil
	if type(forced) == "number" and not current.isOn then
		Workspace:SetAttribute("HuntHorde", nil)
		current.push, current.left = forced - 1, 0
	end
	if not current.isOn then
		Raid.guard({}) -- the line of the last shot goes out
		if Rules.wait(current, dt, clock, type(forced) == "number" or (current.left <= dt and mayCome ~= false and mayBegin(isAway))) then
			makePacks()
			hasSaid = false
			coming = WarRules.wave(current.push, current.day, crew, random:NextNumber())
			comesIn = WarRules.AFTER
			round:SetAttribute("Horde", current.push)
			HuntNews.say(if current.push == 1 then "Movement out on the road. They are walking in." else `They are coming again, and more of them.`, "Bad")
			return if Rules.hasBombers(current.push) then "Bombers" else nil
		end
		return nil
	end
	-- Everybody has driven off: they lose interest.
	if isAway then
		finish(current, false, true)
		return nil
	end
	local role = Rules.send(current, dt, crew, standing())
	if role then
		send(current, role, crew)
	end
	sendWar(current, dt, crew)
	local crowd = {}
	for _, near in people() do
		if os.clock() - (firstSeen[near.player.Character] or 0) >= Rules.GRACE then
			table.insert(crowd, near)
		end
	end
	choose(packs.Hunter.list, crowd)
	working = 0
	-- Nobody has to go and look for the last of them.
	local isWild = current.push >= 2 and Rules.isAllSent(current, crew) and standing() <= Rules.LAST
	packs.Breaker.isWild = isWild
	for _, pack in packs do
		pack.step(dt * Rules.quick(current.push) * (if isWild and pack ~= packs.Guard then Rules.WILD else 1), crowd)
	end
	local all = {}
	for _, pack in packs do
		table.move(pack.list, 1, #pack.list, #all + 1, all)
	end
	local walls = War.step(dt, crowd)
	if walls > 0 then
		-- As much as tearing at it for a while, and with the same end to it.
		Raid.harm(Rules.tear(current, WarRules.WALL / Rules.WORK, walls, crew))
	end
	table.move(War.list, 1, #War.list, #all + 1, all)
	Raid.guard(all)
	if working > 0 then
		local harm = Rules.tear(current, dt, working, crew)
		if harm > 0 then
			Raid.harm(harm)
			if not Raid.day() then
				return nil -- that was the end of it
			end
		end
	end
	if standing() == 0 and Rules.isAllSent(current, crew) and (#coming == 0 or current.isCut) then
		finish(current, true)
		return "Beaten"
	elseif current.ran >= Rules.LASTS then
		finish(current, false)
	end
	return nil
end

function Horde.stop()
	clearAll()
	Drops.clear()
	state = nil
end

function Horde.build(newRound: Instance, room: Instance)
	round = newRound
	round:SetAttribute("Horde", 0)
	folder = Instance.new("Folder")
	folder.Name = "Horde"
	folder.Parent = room
	War.build(folder)
	War.onPulse = function(seconds: number)
		local till = Workspace:GetServerTimeNow() + seconds
		round:SetAttribute("Blackout", math.max((round:GetAttribute("Blackout") or 0) :: number, till))
	end
	Drops.build(round, room, function()
		GarageDoor.patch()
		if Horde.onPatch then
			Horde.onPatch(DropRules.MENDS)
		end
	end)
end

return Horde
