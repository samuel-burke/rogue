--!strict
-- One thing to do for each player, picked from what is live: where to go and
-- who goes, never how it is done. Two-person jobs get two people, one-person
-- jobs get one, the nearest free person first. A duty sticks until it is
-- solved, somebody else is there first, or something much worse turns up.
--
-- Published as the player attribute "Duty": "" or JSON { kind, title, place,
-- mark, x, y, z, near, urgency }. client/DutyHud.luau shows it. `mark` is the
-- console or the hazard it is about, `near` how close counts as there.
--
-- Also the voice of command (the CommandVoice event): a few short lines in a
-- player's first assault, each about a place that matters right then.
--
-- In Studio, setting Duty on Workspace to "Off" stops all of it.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Base = require(ReplicatedStorage.Shared.Base)
local Config = require(ReplicatedStorage.Shared.Config)
local Places = require(ReplicatedStorage.Shared.Places)
local Crisis = require(script.Parent.Crisis)
local Doors = require(script.Parent.Doors)
local Errands = require(script.Parent.Errands)
local Items = require(script.Parent.Items)
local LaunchSite = require(script.Parent.LaunchSite)
local Outage = require(script.Parent.Outage)
local PowerPlant = require(script.Parent.PowerPlant)
local WaterRoom = require(script.Parent.WaterRoom)

type Kind = "Alarm" | "Hazard" | "Mission" | "Job" | "Fetch"
type Job = {
	key: string,
	kind: Kind,
	title: string, -- two words at most
	place: string,
	mark: string,
	at: Vector3,
	near: number,
	need: number,
	rank: number, -- the highest is handed out first
	urgency: number, -- 1 to 3
	isVisit: boolean, -- over once somebody has been there
	canRide: boolean, -- someone in a seat may have it
	only: Player?,
	furthest: number, -- nobody further off than this is sent
	users: { [Player]: number }?, -- whoever is working on it now
	spot: ((player: Player, at: Vector3) -> Vector3)?, -- if it differs from one to the next
}
type Held = { key: string, since: number, rank: number }
type Voice = { count: number, at: number, said: { [string]: boolean } }

local TICK = 0.5
local HOLD_SECONDS = 6 -- before a worse thing may take someone off a duty
local WORSE = 15 -- how much worse, in rank
local THERE = 9
local THERE_SECONDS = 1.5 -- passing by does not count
local VISIT_SECONDS = 3
local FAR = 20
local BUMP_COST = 25
local SHUT_COST = 300
local HURRY_SECONDS = 12

local OUTSIDE_DOOR = Vector3.new(0, 3, 44)
local PLANT = PowerPlant.ArrivalPosition
local LIFT = (LaunchSite.Pad * CFrame.new(-15, -6.4, 10)).Position
local CAR_HOME = Vector3.new(18, 0, 56)
local CAR_REACH = 45
-- In front of each locked store's door.
local STORES: { { name: string, at: Vector3 } } = {
	{ name = "Storage", at = Vector3.new(-46, 3, 14) },
	{ name = "Comms", at = Vector3.new(-45.5, 3, -12) },
	{ name = "Locker", at = Vector3.new(36.5, 3, 23.7) },
	{ name = "GuardHut", at = Vector3.new(89, 3, 31) },
}
-- States with something to read at every station.
local READING: { [string]: string } = {
	Alert = "Case",
	Hunt = "Case",
	Losing = "Case",
	Plant = "Plant",
	Finale = "Finale",
	Satellite = "Satellite",
	Trap = "Trap",
	Order = "Order",
}
local ZONE_NAMES: { [Places.Zone]: string } = {
	HALL = "HALL",
	WATER = "WATER ROOM",
	SERVER = "SERVER ROOM",
	ROOF = "ROOF",
	OUTSIDE = "YARD",
}
-- Down in the basement, by the names above.
local BELOW: { [string]: boolean } = {}
if Config.BiggerBase then
	ZONE_NAMES.HALL = "COMMAND"
	ZONE_NAMES.CONTROL = "CONTROL ROOM"
	ZONE_NAMES.POWER = "POWER HOUSE"
	ZONE_NAMES.COOLING = "COOLING HALL"
	ZONE_NAMES.FOOD = "FOOD STORE"
	ZONE_NAMES.STAIRS = "STAIRS"
	ZONE_NAMES.BACKSTAIRS = "STAIRS"
	BELOW = { ["POWER HOUSE"] = true, ["COOLING HALL"] = true, ["WATER ROOM"] = true, ["FOOD STORE"] = true }
end

local VOICE_MOST = 5
local VOICE_GAP = 12
local VOICE_FIRST = 9 -- after the opening scene of the assault

local Duty = {}

local round: Instance
local consoles: Instance?
local voice: RemoteEvent
local duties: { [Player]: Held } = {}
local standing: { [Player]: { key: string, since: number } } = {}
local visited: { [string]: boolean } = {}
local mission = ""
local voices: { [Player]: Voice } = {}
-- By user, so leaving and coming back does not start it again.
local trained: { [number]: boolean } = {}
local assaultAt = 0
local wasAssault = false

local function rootOf(player: Player): (BasePart?, boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root, humanoid.SeatPart ~= nil
	end
	return nil, false
end

local function number(name: string): number
	local value = round:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function decode(name: string): any
	local value = round:GetAttribute(name)
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local ok, result = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	return if ok and type(result) == "table" then result else nil
end

local function placeOf(at: Vector3): string
	return ZONE_NAMES[Places.zone(at)]
end

-- With rooms side by side and one over the other, near is not always with. The
-- garage door is one place, inside and out.
local function isWallBetween(a: Vector3, b: Vector3): boolean
	if not Config.BiggerBase then
		return false
	end
	local one, other = Places.zone(a), Places.zone(b)
	return one ~= other and not ((one == "HALL" and other == "OUTSIDE") or (one == "OUTSIDE" and other == "HALL"))
end

-- Where to stand for a drone. In the bigger base they stay outside: on the ground
-- under it, or on the roof.
local function underDrone(at: Vector3): Vector3
	if not Config.BiggerBase or Places.zone(at) == "HALL" then
		return Vector3.new(at.X, 3, math.min(at.Z, 30))
	end
	local ground, roof = Vector3.new(at.X, 3, at.Z), Vector3.new(at.X, Base.UP + 3, at.Z)
	if Places.zone(ground) == "OUTSIDE" then
		return ground
	end
	return if Places.zone(roof) == "ROOF" then roof else OUTSIDE_DOOR
end

local function newJob(key: string, kind: Kind, title: string, at: Vector3, rank: number): Job
	return {
		key = key,
		kind = kind,
		title = title,
		place = placeOf(at),
		mark = "",
		at = at,
		near = 12,
		need = 1,
		rank = rank,
		urgency = 1,
		isVisit = false,
		canRide = false,
		only = nil,
		furthest = math.huge,
		users = nil,
		spot = nil,
	}
end

local function carAt(): Vector3?
	local car = Workspace:FindFirstChild("Car")
	return if car and car:IsA("Model") then car:GetPivot().Position else nil
end

local rocketY = 0
local function isRocketHere(): boolean
	local rocket = Workspace:FindFirstChild("Rocket")
	return rocket ~= nil and rocket:IsA("Model") and math.abs(rocket:GetPivot().Position.Y - rocketY) < 5
end

-- WHAT IS LIVE ---------------------------------------------------------------------

local function addAlarms(jobs: { Job }, crew: number)
	local time = Workspace:GetServerTimeNow()
	for _, item in Crisis.peek() do
		local sides = { item.site }
		if item.partner and crew >= 2 then
			table.insert(sides, item.partner)
		end
		for index, site in sides do
			local rank = if item.isFinal then 100 elseif item.isRetake then 50 else 80
			local job = newJob(`Strike{item.id}.{index}`, "Alarm", site.name, site.part.Position, rank)
			job.mark = site.name
			-- The one at the other key is on another job.
			job.users = if #sides == 1 then item.users else nil
			job.urgency = if item.isRetake then 1 elseif item.isFinal or item.endsAt - time < HURRY_SECONDS then 3 else 2
			table.insert(jobs, job)
		end
	end
end

-- Gives back whether the garage door is shut.
local function addHazards(jobs: { Job }, crew: number): boolean
	local time = Workspace:GetServerTimeNow()
	local isShut = false
	for _, item in decode("Hazards") or {} do
		local kind = item.kind
		local at = Vector3.new(item.x, item.y, item.z)
		local list: { Job } = {}
		if kind == "Flood" then
			for index, wheel in WaterRoom.works().wheels do
				table.insert(list, newJob(`Flood{item.id}.{index}`, "Hazard", "FLOOD", wheel.at, 82))
			end
		elseif kind == "Siege" then
			isShut = true
			local job = newJob(`Siege{item.id}`, "Hazard", "THE DOOR", Vector3.new(0, 3, 30.5), 81)
			job.place = "GARAGE"
			job.need = if crew >= 3 then 2 else 1
			table.insert(list, job)
		elseif kind == "Cell" then
			local job = newJob(`Cell{item.id}`, "Hazard", "FUEL CELL", at, 78)
			job.need = if crew >= 3 then 2 else 1
			-- Whoever has it in hand is going out with it.
			job.spot = function(player: Player, where: Vector3): Vector3
				return if player:GetAttribute("HeldSince") ~= nil then OUTSIDE_DOOR else where
			end
			table.insert(list, job)
		elseif kind == "Fire" then
			local job = newJob(`Fire{item.id}`, "Hazard", "FIRE", at, 70)
			job.need = if crew >= 6 then 2 else 1
			table.insert(list, job)
		elseif kind == "Bomber" or kind == "Spy" then
			-- Out in front, where it can be seen. It never comes in. In Dead air it is
			-- after the tower.
			local isBomb = kind == "Bomber"
			local spot = if round:GetAttribute("State") == "Tower" then underDrone(at) else OUTSIDE_DOOR
			local job = newJob(`{kind}{item.id}`, "Hazard", if isBomb then "BOMBER" else "SPY", spot, if isBomb then 76 else 58)
			job.need = if isBomb and crew >= 4 then 2 else 1
			table.insert(list, job)
		end
		for _, job in list do
			job.mark = kind
			job.urgency = if item.endsAt > 0 and item.endsAt - time < HURRY_SECONDS then 3 else 2
			table.insert(jobs, job)
		end
	end
	return isShut
end

local function addMission(jobs: { Job }, state: string, crew: number, away: number)
	-- Every station has a part of it. Each needs one pair of eyes.
	if READING[state] and state ~= "Order" then
		local isAllRead = true
		for _, info in Config.Stations do
			local key = "Read" .. info.name
			if not visited[key] then
				isAllRead = false
				-- Alone, everything is read before the hands get to work.
				local job = newJob(key, "Mission", info.name, info.position, if crew == 1 then 60 else 40)
				job.isVisit = true
				job.furthest = 160
				table.insert(jobs, job)
			end
		end
		if isAllRead and (READING[state] == "Case" or state == "Trap") and not visited.Table then
			local job = newJob("Table", "Mission", "THE TABLE", Config.TablePosition, 40)
			job.isVisit = true
			table.insert(jobs, job)
		end
	end

	if state == "Order" then
		if not visited.Directory then
			local job = newJob("Directory", "Mission", "DIRECTORY", Config.DirectoryPosition, 76)
			job.isVisit = true
			table.insert(jobs, job)
		end
		if (round:GetAttribute("OrderResult") or "") == "" then
			table.insert(jobs, newJob("Antenna", "Mission", "THE ROOF", Config.RoofPanelPosition, 75))
		end
	elseif state == "Plant" then
		local job = newJob("Plant", "Mission", "THE PLANT", PLANT, 75)
		job.place = "PLANT"
		job.near = 60
		job.need = math.clamp(crew // 2, 1, 3)
		job.urgency = 2
		job.canRide = true
		-- By car, while there is a seat in it.
		job.spot = function(player: Player, where: Vector3): Vector3
			local car = carAt()
			local root, isSeated = rootOf(player)
			local isHome = root ~= nil and root.Position.Magnitude < 110
			if car and isHome and not isSeated and away < 2 and (car - CAR_HOME).Magnitude < CAR_REACH then
				return car
			end
			return where
		end
		table.insert(jobs, job)
	elseif state == "Finale" then
		local job = newJob("Core", "Mission", "THE CORE", Config.CorePanelPosition, if crew == 1 then 55 else 75)
		job.need = if crew >= 4 then 2 else 1
		job.urgency = 2
		table.insert(jobs, job)
	elseif state == "Launch" and isRocketHere() then
		local job = newJob("Rocket", "Mission", "THE ROCKET", LIFT, 75)
		job.place = "LAUNCH SITE"
		job.near = 30
		job.need = math.max(1, crew - 1)
		job.urgency = 2
		job.canRide = true
		table.insert(jobs, job)
		if crew >= 2 then
			table.insert(jobs, newJob("Stay", "Mission", "STAY BEHIND", Config.TablePosition, 70))
		end
	end
end

-- A drive out in the car (Sortie.luau), if there is such a thing.
local function addSortie(jobs: { Job }, crew: number)
	local sortie = decode("Sortie")
	if not sortie then
		return
	end
	local spot = if type(sortie.at) == "table" then sortie.at elseif type(sortie.position) == "table" then sortie.position else sortie
	local x, z = tonumber(spot.x or spot[1]), tonumber(spot.z or spot[3])
	local car = carAt()
	local at = if x and z then Vector3.new(x, tonumber(spot.y or spot[2]) or 3, z) else car
	if not at then
		return
	end
	local job = newJob("Sortie", "Mission", "THE CAR", at, 74)
	job.need = math.min(2, crew)
	job.near = 25
	job.urgency = 2
	job.canRide = true
	-- Once they are away it is theirs, and the rest stay.
	if type(sortie.riders) == "table" and #sortie.riders > 0 then
		local users: { [Player]: number } = {}
		for _, id in sortie.riders do
			local rider = Players:GetPlayerByUserId(id)
			if rider then
				users[rider] = 1
			end
		end
		job.users = users
		job.need = #sortie.riders
	end
	job.spot = function(player: Player, where: Vector3): Vector3
		local _, isSeated = rootOf(player)
		return if car and not isSeated then car else where
	end
	table.insert(jobs, job)
end

local function isShutIn(at: Vector3): boolean
	for name, spots in Doors.Spots :: { [string]: { CFrame } } do
		if not Doors.isOpen(name) then
			for _, spot in spots do
				if (spot.Position - at).Magnitude < 2.5 then
					return true
				end
			end
		end
	end
	return false
end

local function addSmall(jobs: { Job }, state: string, crew: { Player })
	for _, errand in Errands.list() do
		local job = newJob(errand.key, "Job", errand.title, errand.at, if errand.holder then 70 else 30)
		job.place = errand.place
		job.near = 8
		job.only = errand.holder
		table.insert(jobs, job)
	end

	local isAssault = state == "Assault"
	-- A dead system is worth starting again, first of all between rounds.
	if isAssault or state == "Quiet" then
		for _, dead in Outage.list() do
			local job = newJob("Dead" .. dead.name, "Job", `{dead.name} IS DEAD`, dead.at, if isAssault then 27 else 60)
			job.near = 7
			table.insert(jobs, job)
		end
	end
	-- One person can be where it strikes next. The bar at the top says so too.
	local target = round:GetAttribute("NextTarget")
	if isAssault and type(target) == "string" and target ~= "" and number("Blind") <= Workspace:GetServerTimeNow() then
		local marker = consoles and consoles:FindFirstChild(target)
		if marker and marker:IsA("BasePart") then
			local job = newJob("Next" .. target, "Alarm", target, marker.Position, 28)
			job.mark = target
			table.insert(jobs, job)
		end
	end
	local integrity = if isAssault then number("Integrity") else 100
	local isAnyShut = false
	for _, store in STORES do
		isAnyShut = isAnyShut or not Doors.isOpen(store.name)
	end
	local hasKit = false
	-- From here on EON holds the card readers.
	local isDenied = number("TakeoverStage") >= 3
	for _, player in crew do
		if Items.has(player, "RepairKit") then
			hasKit = true
			if isAssault and integrity <= 80 then
				local job = newJob(`Mend{player.UserId}`, "Job", "THE TABLE", Config.TablePosition, if integrity < 50 then 79 else 55)
				job.only = player
				job.urgency = 2
				table.insert(jobs, job)
			end
		end
		if Items.has(player, "Crowbar") or Items.has(player, "Screwdriver") or (Items.has(player, "KeyCard") and not isDenied) then
			local root = rootOf(player)
			local best, nearest = nil, math.huge
			for _, store in STORES do
				local distance = if root and not Doors.isOpen(store.name) then Places.distance(root.Position, store.at) else math.huge
				if distance < nearest then
					best, nearest = store, distance
				end
			end
			if best then
				local job = newJob(`Store{best.name}.{player.UserId}`, "Job", "LOCKED STORE", best.at, 25)
				job.only = player
				table.insert(jobs, job)
			end
		end
	end

	-- Things worth finding. The very first quiet is for looking round.
	local isStart = not isAssault and number("Wins") + number("Losses") == 0
	local isShort = isAssault and integrity <= 75 and not hasKit
	if isStart or (isAssault and not isShort) or not (isAssault or state == "Quiet" or READING[state] == "Case") then
		return
	end
	for _, item in Items.lying() do
		local isKit = item.kind == "RepairKit"
		local isTool = item.kind == "Crowbar" or item.kind == "Screwdriver" or (item.kind == "KeyCard" and not isDenied)
		if (isKit and not hasKit) or (isTool and isAnyShut and not isAssault) then
			-- The plant is too far to send anyone for a tool.
			if item.at.X < 150 and not isShutIn(item.at) then
				local job = newJob(`{item.kind}{math.round(item.at.X)},{math.round(item.at.Z)}`, "Fetch", "SUPPLIES", item.at, if isShort then 45 else 20)
				job.near = 14
				table.insert(jobs, job)
			end
		end
	end
end

local function collect(state: string, crew: { Player }, away: number): ({ Job }, boolean)
	local jobs: { Job } = {}
	-- Nothing during a scene, a result, or while the crew picks its reward.
	if state == "Result" or state == "Silence" or (round:GetAttribute("Scene") or "") ~= "" or number("OfferEndsAt") > Workspace:GetServerTimeNow() then
		return jobs, false
	end
	local isShut = false
	-- With the links cut nobody is told of an alarm, by us either.
	if number("Blind") <= Workspace:GetServerTimeNow() then
		addAlarms(jobs, #crew)
		isShut = addHazards(jobs, #crew)
	end
	addMission(jobs, state, #crew, away)
	addSortie(jobs, #crew)
	addSmall(jobs, state, crew)
	return jobs, isShut
end

-- WHO DOES WHAT ----------------------------------------------------------------------

local function spotFor(job: Job, player: Player): Vector3
	return if job.spot then job.spot(player, job.at) else job.at
end

-- Gives back the jobs by key.
local function assign(jobs: { Job }, crew: { Player }, isShut: boolean): { [string]: Job }
	local clock = os.clock()
	local byKey: { [string]: Job } = {}
	local count: { [string]: number } = {}
	local fetching = 0
	local fetchMost = math.max(1, #crew // 3)
	for _, job in jobs do
		byKey[job.key] = job
		count[job.key] = 0
	end

	local places: { [Player]: Vector3 } = {}
	local seated: { [Player]: boolean } = {}
	for _, player in crew do
		local root, isSeated = rootOf(player)
		if root then
			places[player] = root.Position
			seated[player] = isSeated
		end
	end

	local function may(player: Player, job: Job): boolean
		return places[player] ~= nil and (job.only == nil or job.only == player) and (job.canRide or not seated[player])
	end
	local function drop(player: Player)
		local held = duties[player]
		duties[player] = nil
		if held and count[held.key] then
			count[held.key] -= 1
			if byKey[held.key].kind == "Fetch" then
				fetching -= 1
			end
		end
	end
	local function give(player: Player, job: Job)
		drop(player)
		duties[player] = { key = job.key, since = clock, rank = job.rank }
		count[job.key] += 1
		if job.kind == "Fetch" then
			fetching += 1
		end
	end
	local function cost(player: Player, job: Job): number
		local from = places[player]
		local extra = 0
		-- Nobody gets through the garage while it is shut.
		if isShut and (Places.zone(from) == "OUTSIDE") ~= (Places.zone(job.at) == "OUTSIDE") then
			extra = SHUT_COST
		end
		return Places.distance(from, job.at) + extra
	end

	-- What is over, and what no longer needs so many.
	for player, held in table.clone(duties) do
		local job = byKey[held.key]
		if not job or not may(player, job) or count[held.key] >= job.need then
			duties[player] = nil
		else
			held.rank = job.rank
			count[held.key] += 1
			if job.kind == "Fetch" then
				fetching += 1
			end
		end
	end

	-- Whoever is already there has it, whoever was sent.
	local working: { [Player]: boolean } = {}
	for _, player in crew do
		local from = places[player]
		if not from then
			standing[player] = nil
			continue
		end
		local here: Job? = nil
		local nearest = THERE
		for _, job in jobs do
			if not may(player, job) then
				continue
			end
			if job.users and job.users[player] then
				here = job
				working[player] = true
				break
			end
			local distance = (job.at - from).Magnitude
			if distance < nearest and not isWallBetween(from, job.at) then
				here, nearest = job, distance
			end
		end
		if not here then
			standing[player] = nil
			continue
		end
		local stood = standing[player]
		if not stood or stood.key ~= here.key then
			stood = { key = here.key, since = clock }
			standing[player] = stood
		end
		local seconds = clock - stood.since
		if here.isVisit and seconds >= VISIT_SECONDS then
			visited[here.key] = true
		end
		local held = duties[player]
		local isWorking = working[player] == true
		if (held and held.key == here.key) or (not isWorking and seconds < THERE_SECONDS) then
			continue
		end
		-- Resting next to something small is no reason to leave a fire.
		if held and not isWorking and held.rank > here.rank then
			continue
		end
		if count[here.key] < here.need then
			give(player, here)
		else
			for other, theirs in duties do
				local where = places[other]
				if other ~= player and theirs.key == here.key and where and (where - here.at).Magnitude > FAR then
					drop(other)
					give(player, here)
					break
				end
			end
		end
	end

	-- The rest, worst first, to the nearest person.
	table.sort(jobs, function(a, b)
		if a.rank ~= b.rank then
			return a.rank > b.rank
		end
		return a.key < b.key
	end)
	for _, job in jobs do
		while count[job.key] < job.need do
			if job.kind == "Fetch" and fetching >= fetchMost then
				break
			end
			local best: Player? = nil
			local lowest = math.huge
			for _, player in crew do
				if working[player] or not may(player, job) then
					continue
				end
				local held = duties[player]
				if held and (held.key == job.key or job.rank - held.rank < WORSE or clock - held.since < HOLD_SECONDS) then
					continue
				end
				local way = cost(player, job)
				if way > job.furthest or (way >= SHUT_COST and job.rank < 60) then
					continue
				end
				way += if held then BUMP_COST else 0
				if way < lowest then
					best, lowest = player, way
				end
			end
			if not best then
				break
			end
			give(best, job)
		end
	end

	-- Told once each, and only when it changes.
	for _, player in Players:GetPlayers() do
		local held = duties[player]
		local job = held and byKey[held.key]
		local text = ""
		if job then
			local at = spotFor(job, player)
			local isElsewhere = at ~= job.at
			text = HttpService:JSONEncode({
				kind = job.kind,
				title = job.title,
				place = if isElsewhere then placeOf(at) else job.place,
				mark = job.mark,
				x = math.round(at.X),
				y = math.round(at.Y),
				z = math.round(at.Z),
				near = if isElsewhere then 12 else job.near,
				urgency = job.urgency,
			})
		end
		if player:GetAttribute("Duty") ~= text then
			player:SetAttribute("Duty", text)
		end
	end
	return byKey
end

-- THE VOICE OF COMMAND -----------------------------------------------------------------

-- A name for the moment, and at most eight words.
local function lineFor(job: Job, from: Vector3?): (string?, string)
	if Config.BiggerBase and job.urgency >= 2 and from then
		if BELOW[job.place] and from.Y > Base.LID then
			return "Down", "That is downstairs. Take the pole or stairs."
		elseif job.place == "WATER ROOM" then
			return "Water", "The water room. Through the cooling hall."
		elseif job.place == "CONTROL ROOM" and Places.zone(from) ~= "CONTROL" then
			return "Up", "Up the ladder. The glass room."
		end
	end
	if job.place == "WATER ROOM" and job.urgency >= 2 then
		return "Water", "The water room. Door on the right wall."
	elseif job.place == "GARAGE" and job.kind == "Hazard" then
		return "Garage", "That noise is the garage. Get over there."
	elseif job.kind == "Alarm" and job.urgency >= 2 then
		return "Alarm", `Command here. {job.title} needs you. Go.`
	elseif job.place == "YARD" or job.place == "ROOF" then
		return "Out", if job.place == "ROOF" then "Take the ladder. Look around up there." else "What we need is outside. Take the garage."
	end
	return nil, ""
end

local function speak(state: string, byKey: { [string]: Job })
	local clock = os.clock()
	local isAssault = state == "Assault"
	if isAssault and not wasAssault then
		assaultAt = clock
		for _, player in Players:GetPlayers() do
			if not trained[player.UserId] then
				voices[player] = { count = 0, at = 0, said = {} }
			end
		end
	elseif wasAssault and not isAssault then
		for player in voices do
			trained[player.UserId] = true
		end
		table.clear(voices)
	end
	wasAssault = isAssault
	if not isAssault or clock - assaultAt < VOICE_FIRST then
		return
	end
	local isLast = round:GetAttribute("LastWave") == true
	for player, own in voices do
		local held = duties[player]
		local job = held and byKey[held.key]
		local name: string? = nil
		local text = ""
		if isLast then
			name, text = "Last", "Last push. Pick a console and stand there."
		elseif job then
			local root = rootOf(player)
			name, text = lineFor(job, root and root.Position)
		end
		-- One is kept back for the end.
		local most = if isLast then VOICE_MOST else VOICE_MOST - 1
		if name and not own.said[name] and own.count < most and (clock - own.at > VOICE_GAP or isLast) then
			own.said[name] = true
			own.count += 1
			own.at = clock
			voice:FireClient(player, text)
		end
	end
end

local function clearAll()
	table.clear(duties)
	table.clear(standing)
	for _, player in Players:GetPlayers() do
		if (player:GetAttribute("Duty") or "") ~= "" then
			player:SetAttribute("Duty", "")
		end
	end
end

local function step()
	-- A hunting day says what to do in one place of its own (Hunt.luau).
	local isHunt = (round:GetAttribute("Hunt") or "") ~= ""
	if isHunt or (RunService:IsStudio() and Workspace:GetAttribute("Duty") == "Off") then
		clearAll()
		return
	end
	local state = (round:GetAttribute("State") or "") :: string
	-- What was read in one mission says nothing about the next.
	local now = READING[state] or ""
	if state ~= "Silence" and now ~= mission then
		mission = now
		table.clear(visited)
	end
	local crew: { Player } = {}
	local away = 0
	for _, player in Players:GetPlayers() do
		local root, isSeated = rootOf(player)
		if root then
			table.insert(crew, player)
			away += if isSeated or root.Position.X > 150 then 1 else 0
		end
	end
	local jobs, isShut = collect(state, crew, away)
	speak(state, assign(jobs, crew, isShut))
end

-- Once, after everything it looks at has been built.
function Duty.start(room: Instance, newRound: Instance)
	round = newRound
	consoles = room:FindFirstChild("Consoles")
	local rocket = Workspace:FindFirstChild("Rocket")
	if rocket and rocket:IsA("Model") then
		rocketY = rocket:GetPivot().Position.Y
	end
	voice = Instance.new("RemoteEvent")
	voice.Name = "CommandVoice"
	voice.Parent = round
	Players.PlayerRemoving:Connect(function(player: Player)
		duties[player] = nil
		standing[player] = nil
		voices[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			step()
		end
	end)
end

return Duty
