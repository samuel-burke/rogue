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
local RaidRules = require(ReplicatedStorage.Shared.RaidRules)
local Rules = require(ReplicatedStorage.Shared.HordeRules)
local TurncoatRules = require(ReplicatedStorage.Shared.TurncoatRules)
local Credits = require(script.Parent.Credits)
local Hazards = require(script.Parent.Hazards)
local HuntNews = require(script.Parent.HuntNews)
local Raid = require(script.Parent.Raid)

local FLAT = Vector3.new(1, 0, 1)
local HOME = 190 -- studs from the middle that still count as being here

local Horde = {}

local random = Random.new()
local round: Instance
local folder: Folder
local state: Rules.State? = nil
local packs: { [Rules.Role]: Raid.Pack } = {}
local places: { [any]: Vector3 } = {} -- where each breaker works, or each guard stands
local relay: { mast: any, at: Vector3, left: number }? = nil
local lastRelay = 0
local working = 0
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
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 and not humanoid.SeatPart and ((root.Position - Rules.MIDDLE) * FLAT).Magnitude < HOME then
			table.insert(list, { player = player, root = root })
		end
	end
	return list
end

local function standing(): number
	local count = 0
	for _, pack in packs do
		count += pack.count()
	end
	return count
end

local function goTo(pack: Raid.Pack, walker: any, goal: Vector3, dt: number): boolean
	if ((goal - walker.at) * FLAT).Magnitude < 2.2 then
		return true
	end
	Raid.stalk(walker, pack, goal, dt)
	return false
end

local function makePacks()
	local function make(role: Rules.Role, middle: Vector3, radius: number, sees: number): Raid.Pack
		local pack = Raid.pack(folder, middle, radius)
		pack.sees = sees
		packs[role] = pack
		return pack
	end
	local breakers = make("Breaker", Rules.MIDDLE, Rules.RADIUS, Rules.BREAK_SEES)
	breakers.after = function(walker: any, isBusy: boolean, dt: number): string?
		local goal = places[walker]
		if isBusy or not goal then
			return nil
		elseif not goTo(breakers, walker, goal, dt) then
			return "Walk"
		end
		walker.look = -Vector3.zAxis
		working += 1
		return "Work"
	end
	local hunters = make("Hunter", Rules.MIDDLE, Rules.RADIUS, Rules.HUNT_SEES)
	-- Into the hall by the garage door, as the turned guard goes.
	hunters.via = function(at: Vector3, to: Vector3): Vector3
		return TurncoatRules.via(at, to)
	end
	hunters.after = function(walker: any, isBusy: boolean, dt: number): string?
		if isBusy then
			return nil
		end
		-- Nobody to be seen: to the yard, and look about.
		return if goTo(hunters, walker, Vector3.new(walker.slot % 3 * 8 - 8, 0, 56), dt) then "Stand" else "Walk"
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
		own.left -= 1
		own.mast.model:SetAttribute("Hits", math.min(1 - own.left / Rules.RELAY_HITS, 0.99))
		if own.left <= 0 then
			relay = nil
			drop(own.mast)
			Credits.add(player, "Drone", 1)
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
	pack.send(from, crew, isHeavy)
	local walker = pack.list[#pack.list]
	walker.hull.most = math.ceil(walker.hull.most * Rules.tough(current.push, crew))
	walker.hull.left = walker.hull.most
	if role == "Guard" then
		places[walker] = from
	elseif role == "Breaker" then
		places[walker] = Rules.WORKS[(number - 1) % #Rules.WORKS + 1]
	end
end

local function clearAll()
	for _, pack in packs do
		pack.clear()
	end
	table.clear(packs)
	table.clear(places)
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
	return state ~= nil and state.isDue
end

local function finish(current: Rules.State, isBeaten: boolean, isSilent: boolean?)
	-- Whatever is still up falls where it stands: EON has let go of them.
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
		and Hazards.count() == 0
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
		current = Rules.new(day, random:NextNumber())
		state = current
	end
	assert(current)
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
	local crowd = {}
	for _, near in people() do
		if os.clock() - (firstSeen[near.player.Character] or 0) >= Rules.GRACE then
			table.insert(crowd, near)
		end
	end
	working = 0
	for _, pack in packs do
		pack.step(dt * Rules.quick(current.push), crowd)
	end
	local all = {}
	for _, pack in packs do
		table.move(pack.list, 1, #pack.list, #all + 1, all)
	end
	Raid.guard(all)
	if working > 0 then
		local harm = Rules.tear(current, dt, working)
		if harm > 0 then
			Raid.harm(harm)
			if not Raid.day() then
				return nil -- that was the end of it
			end
		end
	end
	if standing() == 0 and Rules.isAllSent(current, crew) then
		finish(current, true)
		return "Beaten"
	elseif current.ran >= Rules.LASTS then
		finish(current, false)
	end
	return nil
end

function Horde.stop()
	clearAll()
	state = nil
end

function Horde.build(newRound: Instance, room: Instance)
	round = newRound
	round:SetAttribute("Horde", 0)
	folder = Instance.new("Folder")
	folder.Name = "Horde"
	folder.Parent = room
end

return Horde
