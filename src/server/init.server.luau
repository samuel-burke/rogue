--!strict
-- The server decides everything: the attack, the orders, the timer, and who
-- wins. It shares the round as attributes, so late joiners get it too.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Decline = require(ReplicatedStorage.Shared.Decline)
local RoundState = require(ReplicatedStorage.Shared.RoundState)
local Car = require(script.Car)
local Balance = require(script.Balance)
local Case = require(script.Case)
local DayFilms = require(script.DayFilms)
local Decor = require(script.Decor)
local SystemsDecor = require(script.SystemsDecor)
local WaterRoom = require(script.WaterRoom)
local Basement = require(script.Basement)
local CommsTower = require(script.CommsTower)
local ControlRoom = require(script.ControlRoom)
local DeadAir = require(script.DeadAir)
local Drones = require(script.Drones)
local DroneRules = require(ReplicatedStorage.Shared.DroneRules)
local TowerRules = require(ReplicatedStorage.Shared.DeadAir).RULES
local Credits = require(script.Credits)
local Crew = require(script.Crew)
local Crisis = require(script.Crisis)
local Doors = require(script.Doors)
local Duty = require(script.Duty)
local EonMind = require(script.EonMind)
local Errands = require(script.Errands)
local Finale = require(script.Finale)
local Break = require(script.Break)
local Comforts = require(script.Comforts)
local GunRack = require(script.GunRack)
local Hazards = require(script.Hazards)
local Hunt = require(script.Hunt)
local Lobby = require(script.Lobby)
local Items = require(script.Items)
local LaunchSite = require(script.LaunchSite)
local Moves = require(script.Moves) -- body moves
local Opening = require(script.Opening)
local Order = require(script.Order)
local Outage = require(script.Outage)
local Outside = require(script.Outside)
local PlantPuzzle = require(script.PlantPuzzle)
local PowerPlant = require(script.PowerPlant)
local Ranks = require(script.Ranks)
local Rocket = require(script.Rocket)
local SatellitePuzzle = require(script.SatellitePuzzle)
local Room = require(script.Room)
local Sidearm = require(script.Sidearm)
local Sortie = require(script.Sortie)
local Story = require(script.Story)
local Takeover = require(script.Takeover)
local Truck = require(script.Truck)
local Upgrades = require(script.Upgrades)

local REQUEST_COOLDOWN = 0.5

-- What the AI says when the hunt starts.
local EON_LINES = {
	"You blocked the front door. I was already inside.",
	"You are reading my work. Do you like it?",
	"Take your time. I have plenty of yours.",
	"One of those is mine. Are you sure which?",
	"Your lights are only on because I allow it.",
}

-- Before anything waits, so the first player gets a suit too.
Lobby.prepare()
Crew.start()

local random = Random.new()

local round = Instance.new("Folder")
round.Name = "Round"

local function share(values: { [string]: any })
	for name, value in values do
		round:SetAttribute(name, if type(value) == "table" then HttpService:JSONEncode(value) else value)
	end
end

-- What the base is worth between fights. It only heals part of the way after one,
-- so this is under 100 for the rest of a game (Decline.luau).
local standing = 100

local function clearRound()
	share({
		EndsAt = 0,
		Station = "",
		Integrity = standing,
		Phase = 0,
		StallUntil = 0,
		StallRest = 0,
		StallNext = 0,
		Located = "",
		Twist = "",
		Brief = "",
		Screens = {},
		Solution = "",
		Choices = {},
		Blocked = {},
		WrongBlocks = 0,
		Outcome = "",
		Answer = "",
		Cut = {},
		PlantData = "",
		PlantPulled = {},
		PlantUnplugged = "",
		SatelliteData = "",
		SatelliteLock = "",
		TrapData = "",
		TrapChoice = "",
		OrderTarget = "",
		OrderLine = "",
		OrderResult = "",
		Directory = {},
	})
end

local function newRequest(name: string): RemoteEvent
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = round
	return remote
end
local requestBlock = newRequest("RequestBlock")
local requestStall = newRequest("RequestStall")
local requestAntenna = newRequest("RequestAntenna")
local requestCut = newRequest("RequestCut")
local requestBreaker = newRequest("RequestBreaker")
local requestUnplug = newRequest("RequestUnplug")
local requestSatellite = newRequest("RequestSatellite")
local requestTrap = newRequest("RequestTrap")
Story.setup(round)
DayFilms.setup(round)
Opening.setup(round)
if Config.BiggerBase then
	DeadAir.setup(round)
end

-- What is happening now. The answers stay here until each part is over.
local case: Case.Case? = nil
local order: Order.Order? = nil
local finale: Finale.Finale? = nil
local cut: { string } = {}
local plant: PlantPuzzle.Puzzle? = nil
local pulled: { number } = {}
local unplugged = ""
local satellite: SatellitePuzzle.Puzzle? = nil
local locked: { contact: number, action: string }? = nil
local orderResult: string? = nil
local endsAt = 0
local wrongBlocks = 0
local blocked: { string } = {}
local outcome: string? = nil
local assaulting = false
local stalledSeconds = 0 -- time won at the table, so phases do not jump
local located: number? = nil -- the strike that shuts EON out of the open case
local lastRequest: { [Player]: number } = {}

-- This game's story, EON's clock, and the facts that decide the ending.
local story: Story.Story? = nil
local takeover: Takeover.Takeover? = nil
local lore: Model? = nil
local trap: Story.Trap? = nil
local trapBait = ""
local trapClosed: { string } = {}
local falseOrders = 0
local driveUse = "Unused"
local driveAt: string? = nil
local driveHolder: string? = nil

-- Tells EON what the team did, and moves its clock if that counts.
local function tell(kind: string, player: Player?)
	local clock = takeover
	if clock then
		clock:note(kind, player)
		clock:add((Takeover.Amounts :: { [string]: number })[kind] or 0)
	end
end

local function isNear(player: Player, point: Vector3, distance: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return false
	end
	return (root.Position - point).Magnitude <= distance
end

local function isTooSoon(player: Player): boolean
	local now = os.clock()
	if now - (lastRequest[player] or 0) < REQUEST_COOLDOWN then
		return true
	end
	lastRequest[player] = now
	return false
end

-- The cheap way: one big button at the table freezes EON for a few seconds,
-- fewer each time. Nothing is solved by it.
local stalls = 0
local function resetStalls()
	stalls = 0
	share({ StallUntil = 0, StallRest = 0, StallNext = Config.StallSeconds[1] })
end
requestStall.OnServerEvent:Connect(function(player: Player)
	local now = Workspace:GetServerTimeNow()
	if isTooSoon(player) or outcome or not (assaulting or case) or now >= endsAt then
		return
	end
	if now < (round:GetAttribute("StallRest") :: number) or not isNear(player, Config.TablePosition, Config.TableUseDistance) then
		return
	end
	stalls += 1
	local seconds = Config.StallSeconds[math.min(stalls, #Config.StallSeconds)]
	endsAt += seconds
	stalledSeconds += seconds
	Crisis.stall(seconds)
	share({
		EndsAt = endsAt,
		StallUntil = now + seconds,
		StallRest = now + seconds + Config.StallRestSeconds,
		StallNext = Config.StallSeconds[math.min(stalls + 1, #Config.StallSeconds)],
	})
end)

requestBlock.OnServerEvent:Connect(function(player: Player, id: unknown)
	local current = case
	if located then
		return
	end
	if isTooSoon(player) or not current or outcome or Workspace:GetServerTimeNow() >= endsAt then
		return
	end
	if type(id) ~= "string" or not table.find(current.choices, id) or table.find(blocked, id) then
		return
	end
	if not isNear(player, Config.TablePosition, Config.TableUseDistance) then
		return
	end

	table.insert(blocked, id)
	share({ Blocked = blocked })
	if id == current.answer then
		-- Found. Now somebody has to run to where it came in and shut it out.
		local seconds = math.max(Config.ShutOutSeconds, endsAt - Workspace:GetServerTimeNow())
		if seconds > endsAt - Workspace:GetServerTimeNow() then
			endsAt = Workspace:GetServerTimeNow() + seconds
		end
		located = Crisis.order(current.station, math.clamp(1 + (round:GetAttribute("Wins") :: number), 1, 4), seconds)
		share({ Located = current.station, EndsAt = endsAt })
		return
	end

	wrongBlocks += 1
	share({ WrongBlocks = wrongBlocks })
	tell("WrongBlock", player)
	if wrongBlocks >= Config.MaxWrongBlocks then
		outcome = "Lose"
	else
		endsAt -= Config.WrongBlockPenaltySeconds
		Crisis.seize()
		share({ EndsAt = endsAt })
	end
end)

requestAntenna.OnServerEvent:Connect(function(player: Player, action: unknown)
	local current = order
	if isTooSoon(player) or not current or orderResult or (action ~= "Plug" and action ~= "Cut") then
		return
	end
	if not isNear(player, Config.RoofPanelPosition, Config.RoofPanelUseDistance) then
		return
	end
	if action == "Plug" then
		orderResult = if current.isTrick then "Fooled" else "Connected"
	else
		orderResult = if current.isTrick then "Caught" else "CutFriend"
	end
end)

requestCut.OnServerEvent:Connect(function(player: Player, color: unknown)
	local current = finale
	if isTooSoon(player) or not current or outcome or Workspace:GetServerTimeNow() >= endsAt then
		return
	end
	if type(color) ~= "string" or not table.find(Finale.Colors, color) or table.find(cut, color) then
		return
	end
	if not isNear(player, Config.CorePanelPosition, Config.CorePanelUseDistance) then
		return
	end

	if color == current.order[#cut + 1] then
		table.insert(cut, color)
		if #cut == #current.order then
			outcome = "Win"
		end
	else
		-- One mistake joins every cable again, so trying them all is hopeless.
		cut = {}
		wrongBlocks += 1
		if wrongBlocks >= Config.MaxWrongCuts then
			outcome = "Lose"
		end
		endsAt -= Config.WrongCutPenaltySeconds
		share({ EndsAt = endsAt, WrongBlocks = wrongBlocks })
	end
	share({ Cut = cut })
end)

local function plantMistake()
	wrongBlocks += 1
	share({ WrongBlocks = wrongBlocks })
	tell("WrongBlock")
	if wrongBlocks >= Config.PlantMaxMistakes then
		outcome = "Lose"
	else
		endsAt -= Config.PlantPenaltySeconds
		share({ EndsAt = endsAt })
	end
end

local function checkPlantDone()
	if #pulled == 4 and unplugged ~= "" then
		outcome = "Win"
	end
end

requestBreaker.OnServerEvent:Connect(function(player: Player, index: unknown)
	local current = plant
	if isTooSoon(player) or not current or outcome or Workspace:GetServerTimeNow() >= endsAt then
		return
	end
	if type(index) ~= "number" or not PowerPlant.BreakerPositions[index] or table.find(pulled, index) then
		return
	end
	if not isNear(player, PowerPlant.BreakerPositions[index], PowerPlant.UseDistance) then
		return
	end
	if index == current.answer.order[#pulled + 1] then
		table.insert(pulled, index)
		checkPlantDone()
	else
		pulled = {}
		plantMistake()
	end
	share({ PlantPulled = pulled })
end)

requestUnplug.OnServerEvent:Connect(function(player: Player, box: unknown)
	local current = plant
	if isTooSoon(player) or not current or outcome or Workspace:GetServerTimeNow() >= endsAt then
		return
	end
	if type(box) ~= "string" or not PowerPlant.BoxPositions[box] or unplugged ~= "" then
		return
	end
	if not isNear(player, PowerPlant.BoxPositions[box], PowerPlant.UseDistance) then
		return
	end
	if box == current.answer.box then
		unplugged = box
		share({ PlantUnplugged = unplugged })
		checkPlantDone()
	else
		plantMistake()
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
end)

-- Joining is not enough: a player may still be loading or watching an ad.
local function isAnyoneReady(): boolean
	for _, player in Players:GetPlayers() do
		if player.Presence == Enum.PlayerPresence.Connected and player.Character then
			return true
		end
	end
	return false
end

local room = Room.build()
WaterRoom.build(room)
Decor.build(room)
SystemsDecor.build(room)
Outside.build()
PowerPlant.build()
LaunchSite.build()
if Config.BiggerBase then
	Basement.build(room)
	ControlRoom.build(room)
	CommsTower.build(Workspace)
end
local rocket = Rocket.new(Workspace, LaunchSite.Pad, LaunchSite.Landing)
Items.build()
Items.issue("Flashlight")
Items.issue("Sidearm")
GunRack.build(room)
Doors.build(room)
-- Items first: Doors.reset tucks two of them away inside.
local function hideThings()
	Items.reset(random)
	Doors.reset(random)
	GunRack.stock()
end
hideThings()

Crisis.build(room, round)
Hazards.build(room, round)
Upgrades.start(round)
Ranks.start(round, room)
Errands.build(room, round)
Duty.start(room, round)
Hunt.setup(round, room)
Comforts.build(room, round)

requestSatellite.OnServerEvent:Connect(function(player: Player, step: unknown, first: unknown, second: unknown)
	local current = satellite
	if isTooSoon(player) or not current or outcome or Workspace:GetServerTimeNow() >= endsAt then
		return
	end
	if not isNear(player, rocket:getConsolePosition(), Config.ConsoleUseDistance) then
		return
	end

	local held = locked
	if step == "Lock" then
		if held or type(first) ~= "number" or not current.ship.contacts[first] then
			return
		end
		if second ~= "PUSH" and second ~= "OFF" and second ~= "BLIND" then
			return
		end
		local new = { contact = first, action = second :: string }
		locked = new
		share({ SatelliteLock = new })
	elseif step == "Unlock" then
		locked = nil
		share({ SatelliteLock = "" })
	elseif step == "Key" and held then
		if type(first) ~= "string" or not table.find(current.ship.keys, first) then
			return
		end
		local answer = current.answer
		if held.contact == answer.contact and held.action == answer.action and first == answer.key then
			outcome = "Win"
			return
		end
		-- Never says which part was wrong.
		locked = nil
		wrongBlocks += 1
		share({ SatelliteLock = "", WrongBlocks = wrongBlocks })
		local _, mistakes = Sortie.flight(0, Config.SatelliteMaxMistakes)
		if wrongBlocks >= mistakes then
			outcome = "Lose"
		else
			endsAt -= Config.SatellitePenaltySeconds
			share({ EndsAt = endsAt })
		end
	end
end)

requestTrap.OnServerEvent:Connect(function(player: Player, step: unknown, name: unknown)
	local current = trap
	if isTooSoon(player) or not current or outcome or type(name) ~= "string" then
		return
	end
	if not isNear(player, Config.TablePosition, Config.TableUseDistance) then
		return
	end
	if step == "Bait" and table.find(current.panel.baits, name) then
		trapBait = name
	elseif step == "Line" and table.find(current.panel.lines, name) then
		local at = table.find(trapClosed, name)
		if at then
			table.remove(trapClosed, at)
		else
			table.insert(trapClosed, name)
		end
	end
	share({ TrapChoice = { bait = trapBait, closed = trapClosed } })
end)

-- Parked outside the garage, facing the road to the plant.
local carLimits = if Config.WideMap
	then { min = Vector3.new(MapPlan.LOW.x, MapPlan.LOW.y, MapPlan.LOW.z), max = Vector3.new(MapPlan.HIGH.x, MapPlan.HIGH.y, MapPlan.HIGH.z) }
	else nil
local car = Car.new(Workspace, CFrame.new(18, -0.1, 56) * CFrame.Angles(0, math.rad(-90), 0), carLimits)
Truck.start()
Sortie.build(round, car, rocket.model)
local stationNames: { string } = {}
for _, info in Config.Stations do
	table.insert(stationNames, info.name)
end
local door = room:FindFirstChild("Door", true) :: BasePart
local closedDoor = door.CFrame
local dish = room:FindFirstChild("Dish", true) :: BasePart

-- Stations EON has shut down. They stay off until somebody starts them again
-- (Outage.luau).
-- Falling for a trick jams one until the next case is over.
local brokenStations: { string } = {}
local jammed: string? = nil
local function shareBroken()
	local all = table.clone(brokenStations)
	if jammed then
		table.insert(all, jammed)
	end
	share({ Broken = all })
	Outage.set(brokenStations)
end

-- A takeover that builds: the wear each fight leaves, and the one number for how
-- dark the base feels, which only ever goes up, until a new game.
local wear = 0
local mood, moodAtRound = 0, 0
local function shareMood()
	local clock = takeover
	mood = Decline.mood(if clock then clock:getStage() else 0, (round:GetAttribute("Losses") or 0) :: number, wear, mood, moodAtRound)
	if round:GetAttribute("Mood") ~= mood then
		share({ Mood = mood })
	end
end
local function workingStation(): string
	local working = {}
	for _, name in stationNames do
		if not table.find(brokenStations, name) then
			table.insert(working, name)
		end
	end
	if #working == 0 then
		working = stationNames
	end
	return working[random:NextInteger(1, #working)]
end

-- Runs one antenna order. Gives back the seconds to add to the next attack.
local function runOrder(): number
	local new = Order.new(random, Config.TrickChance)
	orderResult = nil
	endsAt = Workspace:GetServerTimeNow() + Config.OrderSeconds
	share({
		EndsAt = endsAt,
		OrderTarget = new.target,
		OrderLine = new.line,
		Directory = new.directory,
		State = "Order",
	})
	order = new
	while not orderResult and Workspace:GetServerTimeNow() < endsAt do
		task.wait(0.1)
	end
	order = nil

	local result = orderResult or "Missed"
	share({ OrderResult = result })
	if result == "Connected" or result == "Fooled" then
		local turned = dish.CFrame * CFrame.Angles(math.rad(120), 0, 0)
		TweenService:Create(dish, TweenInfo.new(4, Enum.EasingStyle.Sine), { CFrame = turned }):Play()
	end
	task.wait(Config.OrderResultSeconds)

	if result == "Fooled" then
		jammed = workingStation()
		shareBroken()
		falseOrders += 1
		tell("TrickFooled")
	elseif result == "Caught" then
		tell("TrickCaught")
	end
	if result == "Connected" or result == "Caught" then
		return Config.AntennaSeconds
	elseif result == "Missed" then
		return 0
	end
	return -Config.AntennaSeconds
end

local function countReady(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if player.Presence == Enum.PlayerPresence.Connected and player.Character then
			count += 1
		end
	end
	return count
end

-- What the next fight would start with. Shared at once, unless one is on.
local function restBase()
	standing = math.ceil(Decline.start(wear, Config.DeadSystemCost * #brokenStations, countReady()))
	if not assaulting then
		share({ Integrity = standing })
	end
end

-- What is left of the base, 0 to 100, while EON is hitting all of it.
local integrity = 100
local function damage(amount: number)
	if amount > 0 then
		amount *= Ranks.threat().damage * Sortie.ease()
	end
	if amount > 0 and Upgrades.has("Armor") then
		amount *= 0.8
	end
	integrity = math.clamp(integrity - amount, 0, 100)
	if round:GetAttribute("Integrity") ~= math.ceil(integrity) then
		share({ Integrity = math.ceil(integrity) })
	end
	if integrity <= 0 and not outcome then
		outcome = "Lose"
	end
end

-- A dead system started by hand. In a fight that is worth something at once.
local RESTART_MENDS = 6
Outage.build(room)
Outage.Restored:Connect(function(name: string, player: Player)
	local at = table.find(brokenStations, name)
	if not at then
		return
	end
	table.remove(brokenStations, at)
	shareBroken()
	if assaulting and not outcome then
		Credits.add(player, "Kit", 1)
		damage(-RESTART_MENDS)
	elseif round:GetAttribute("Outcome") == "" then
		restBase() -- not while a result still shows how the base held
	end
end)

-- A repair kit goes in at the command table.
local KIT_MENDS = 20
local kitPoint = Instance.new("Part")
kitPoint.Name = "RepairPoint"
kitPoint.Anchored = true
kitPoint.CanCollide = false
kitPoint.CanQuery = false
kitPoint.CanTouch = false
kitPoint.Transparency = 1
kitPoint.Size = Vector3.one
kitPoint.Position = Vector3.new(Config.TablePosition.X, 4.4, Config.TablePosition.Z + 3)
kitPoint:SetAttribute("Kind", "RepairKit")
kitPoint:AddTag("ItemUse")
local kitPrompt = Instance.new("ProximityPrompt")
-- Shown only to whoever carries a kit (client/ItemsHud.luau).
kitPrompt:AddTag("KitPrompt")
kitPrompt.Enabled = false
kitPrompt.ActionText = "Fit it"
kitPrompt.ObjectText = "REPAIR KIT"
kitPrompt.HoldDuration = 1.2
kitPrompt.MaxActivationDistance = Config.TableUseDistance
kitPrompt.RequiresLineOfSight = false
kitPrompt.Parent = kitPoint
kitPoint.Parent = room
kitPrompt.Triggered:Connect(function(player: Player)
	if not isNear(player, Config.TablePosition, Config.TableUseDistance + 3) or not Items.has(player, "RepairKit") then
		return
	end
	if not assaulting or outcome or integrity >= 100 then
		Items.tell(player, "Nothing to mend yet. Keep it.")
	elseif Items.use(player, "RepairKit") then
		Credits.add(player, "Kit", 1)
		integrity = math.min(100, integrity + KIT_MENDS)
		share({ Integrity = math.ceil(integrity) })
		Items.tell(player, `The base is back to {math.ceil(integrity)}%.`)
	end
end)

-- At a dead desk with a live alarm, both ends of it, the alarm's prompt comes
-- before the one that starts the system again.
local function quietOutages()
	local busy: { [string]: boolean } = {}
	for _, item in Crisis.peek() do
		busy[item.site.name] = true
		if item.partner then
			busy[item.partner.name] = true
		end
	end
	Outage.setBusy(busy)
end

-- The phase only ever climbs.
local function sharePhase(length: number)
	local ran = length - (endsAt - Workspace:GetServerTimeNow()) + stalledSeconds
	local phase = RoundState.phase(math.clamp(ran / length, 0, 1))
	if phase > (round:GetAttribute("Phase") :: number) then
		share({ Phase = phase })
	end
end

-- How fast EON strikes, by crew size: seconds between strikes at the start and
-- at the end, and how many can be live at once. The room itself is the other
-- half of the trouble (HAZARDS below).
local ASSAULT = {
	{ from = 24, to = 17, first = 1, last = 1 },
	{ from = 15, to = 10, first = 1, last = 2 },
	{ from = 11, to = 7.5, first = 2, last = 3 },
	{ from = 9, to = 6, first = 2, last = 4 },
	{ from = 8, to = 5.2, first = 3, last = 5 },
	{ from = 7.2, to = 4.6, first = 3, last = 6 },
	{ from = 6.6, to = 4.1, first = 4, last = 6 },
	{ from = 6, to = 3.7, first = 4, last = 7 },
}

-- How much slower the first assaults of a game are.
local EASE = { 1.5, 1.25, 1.1 }
local assaultsRun = 0

-- Trouble in the room, by crew size.
local HAZARDS = {
	{ gap = 24, atOnce = 1 },
	{ gap = 17, atOnce = 2 },
	{ gap = 13, atOnce = 2 },
	{ gap = 10, atOnce = 3 },
	{ gap = 9, atOnce = 3 },
	{ gap = 8, atOnce = 3 },
	{ gap = 7.5, atOnce = 4 },
	{ gap = 7, atOnce = 4 },
}
-- What an assault is about. Each comes up once before any comes back.
type Twist = { name: string, line: string, favourite: Hazards.Favourite?, first: number?, dark: boolean? }
local TWISTS: { Twist } = {
	{ name = "FIRESTORM", line = "It is overloading the power.", favourite = "Fire" },
	{ name = "THE SWARM", line = "Listen. Something is flying.", favourite = { "Bomber", "Spy" } },
	{ name = "SIEGE", line = "Something wants in.", favourite = "Siege" },
	{ name = "MELTDOWN", line = "Do not hold it for long.", favourite = "Cell" },
	{ name = "HIGH WATER", line = "Two wheels. Far apart. How sad.", favourite = "Flood" },
	{ name = "POLTERGEIST", line = "Your building likes me better.", favourite = { "Gale", "Cable", "Eye" } },
	{ name = "LIGHTS OUT", line = "It can see in the dark. Can you?", dark = true },
}
local twistBag: { Twist } = {}
local function nextTwist(): Twist
	-- The first assault of a game is the day's own, the same for everyone.
	local isFirst = round:GetAttribute("Wins") == 0 and round:GetAttribute("Losses") == 0
	local wanted = (if RunService:IsStudio() then Workspace:GetAttribute("Twist") else nil)
		or (if isFirst then Ranks.daily().twist else nil)
	for _, twist in TWISTS do
		if twist.name == wanted then
			return twist
		end
	end
	if #twistBag == 0 then
		twistBag = table.clone(TWISTS)
		random:Shuffle(twistBag)
	end
	return table.remove(twistBag) :: Twist
end

-- EON hits many places at once. Hold out, then beat one last wave together.
-- Gives back true if the players win.
-- The crew in a row at the edge of the platform, backs to the wall screen, for
-- the picture at the end of a win (Cinema.luau).
local LINE_Z, LINE_GAP = 7, 3.4
local function lineUp()
	-- Moving someone in a seat moves the car with them.
	if #car:getSeated() + #Truck.getSeated() > 0 then
		car:reset()
		Truck.reset()
		-- Letting go of a seat takes a moment, more on a slow server.
		local giveUp = os.clock() + 1.5
		repeat
			task.wait(0.1)
		until #car:getSeated() + #Truck.getSeated() == 0 or os.clock() > giveUp
		task.wait(0.15)
	end
	local here = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local human = character and character:FindFirstChildOfClass("Humanoid")
		if character and human and human.Health > 0 and not human.SeatPart then
			table.insert(here, character)
		end
	end
	for index, character in here do
		-- A big crew stands in two rows, the back one in the gaps.
		local row = (index - 1) // 4
		local inRow = math.min(#here - row * 4, 4)
		local x = ((index - 1) % 4 - (inRow - 1) / 2) * LINE_GAP + (if row > 0 and inRow % 2 == 0 then LINE_GAP / 2 else 0)
		local at = Vector3.new(x, 4, LINE_Z + (if #here > 4 then 3.5 else 0) - row * 3.5)
		character:PivotTo(CFrame.lookAt(at, at + Vector3.zAxis))
	end
end

-- The two-player test needs longer fights and the puzzle for two.
local function tuned(name: string, usual: number): number
	local set = if RunService:IsStudio() then Workspace:GetAttribute(name) else nil
	return if type(set) == "number" then set else usual
end

-- What Dead air left behind for the next assault, and whether it has been played.
local strikeSooner, isTwoAhead, towerDone = 0, false, false

local function runAssault(level: number): boolean
	local crew = math.clamp(countReady(), 1, #ASSAULT)
	local threat = Ranks.threat()
	local own = ASSAULT[crew]
	-- A game starts gently: one thing at a time, and room to see what it is.
	local ease = EASE[assaultsRun] or 1
	local pace = {
		from = own.from * threat.gap * ease,
		to = own.to * threat.gap * ease,
		first = math.max(1, if ease > 1.3 then own.first - 1 else own.first),
		last = math.max(1, (if ease > 1 then own.last - 1 else own.last) + threat.extra),
	}
	local length = tuned("AssaultSeconds", Config.AssaultSeconds)
	outcome = nil
	wrongBlocks = 0
	-- The base goes into a fight without what it has not got back.
	restBase()
	integrity = standing
	assaulting = true
	Credits.reset()
	stalledSeconds = 0
	resetStalls()
	endsAt = Workspace:GetServerTimeNow() + length
	local twist = nextTwist()
	share({
		Twist = { name = twist.name, line = twist.line },
		EndsAt = endsAt,
		Station = "BASE",
		Integrity = integrity,
		LastWave = false,
		Brief = "It is hitting everything at once. Split up.",
		State = "Assault",
	})
	Crisis.start({
		level = level,
		gap = pace.from,
		atOnce = pace.first,
		onFail = function(kind)
			-- What bursts or goes off costs more. The desk games (Manifest, Patch,
			-- Flood) cost the usual: a new player loses those most.
			local isShock = kind == "Pressure" or kind == "Override" or kind == "OverrideTwo" or kind == "Keys" or kind == "Disarm"
				or kind == "Faces" or kind == "Shaft"
			damage(if isShock then Config.ShockDamage else Config.StrikeDamage)
		end,
		onClear = function(_kind, player)
			if player then
				Credits.add(player, "Alarm", 1)
			end
		end,
		onDrain = damage,
		onAllTaken = function()
			outcome = outcome or "Lose"
		end,
	}, math.max(3, Config.AssaultFirstSeconds + 6 + Errands.takeWarning() - strikeSooner))
	if isTwoAhead then
		Crisis.foresee()
	end
	strikeSooner, isTwoAhead = 0, false
	-- The room goes first: the twist should be seen before any screen.
	local trouble = HAZARDS[crew]
	Hazards.start({
		gap = trouble.gap * threat.gap * ease * ease,
		atOnce = math.max(1, if ease > 1 then trouble.atOnce - 1 else trouble.atOnce),
		favourite = twist.favourite,
		crew = crew,
		isEasy = level <= 1,
		onDamage = damage,
	}, math.huge)
	Sortie.start(length, damage)
	local openAt = Workspace:GetServerTimeNow() + Config.AssaultFirstSeconds
	local darkAt = openAt

	local isLastWave = false
	while not outcome do
		local skipCase = if RunService:IsStudio() then Workspace:GetAttribute("SkipCase") else nil
		if skipCase then
			Workspace:SetAttribute("SkipCase", nil)
			outcome = skipCase
			break
		end
		local left = endsAt - Workspace:GetServerTimeNow()
		if not isLastWave then
			sharePhase(length)
			local done = math.clamp(1 - left / length, 0, 1)
			local most = if done > 0.4 then pace.last else pace.first
			-- One or two people: a run outside is on top of one other thing, not of
			-- everything. Nothing new at home while the only one is out.
			local isSmallCrew = crew <= 2
			if isSmallCrew and Sortie.isOn() then
				most = if Sortie.isOutAlone() or Hazards.count() > 0 then 0 else 1
				Hazards.rest(6)
			end
			Crisis.setPace(math.min(5, level + (if done > 0.6 then 1 else 0)), pace.from + (pace.to - pace.from) * done, most)
			if not isSmallCrew or Sortie.isOn() or Hazards.count() + Crisis.count() <= 2 then
				Sortie.step(left)
			end
			if left <= 0 then
				-- One each, all at the same moment.
				isLastWave = true
				Crisis.setPace(level, math.huge, 0)
				Hazards.hold()
				Crisis.surge(level, math.max(2, countReady()), if crew == 1 then 25 else 5)
				endsAt = Crisis.lastEnd()
				share({ EndsAt = endsAt, LastWave = true, Phase = 4, Brief = "This is all it has left. Stop every one." })
			end
		end
		Crisis.step()
		quietOutages()
		local clockNow = Workspace:GetServerTimeNow()
		if openAt and clockNow >= openAt then
			openAt = nil :: any
			Hazards.open()
		end
		if Upgrades.has("Medic") and Hazards.count() == 0 and Crisis.count() == 0 and integrity > 0 then
			damage(-0.06)
		end
		-- Mostly dark, with a moment of light now and then.
		if twist.dark and clockNow >= darkAt and not isLastWave then
			darkAt = clockNow + 26
			share({ Blackout = clockNow + 18 })
		end
		Hazards.step()
		if isLastWave and not outcome and Crisis.count() == 0 then
			outcome = "Win"
		end
		task.wait(0.1)
	end
	assaulting = false
	-- What EON still holds does not come back by itself.
	local taken = HttpService:JSONDecode((round:GetAttribute("Owned") or "[]") :: string) :: { string }
	for _, name in taken do
		if not table.find(brokenStations, name) then
			table.insert(brokenStations, name)
		end
	end
	Outage.setBusy({})
	shareBroken()
	Crisis.stop()
	Hazards.stop()
	Sortie.stop(outcome == "Win")
	wear = Decline.wear(integrity, crew)
	Balance.record(outcome == "Win", integrity / 100 * 0.7, 0)
	share({
		Solution = if outcome == "Win" then `The base held at {math.ceil(integrity)} percent.` else "Too much of the base went down at once.",
		Outcome = outcome,
		Blackout = 0,
	})
	if outcome == "Win" then
		lineUp()
	end
	round:SetAttribute("Credits", Credits.share())
	share({ State = "Result" })
	task.wait(Config.ResultSeconds)
	round:SetAttribute("Credits", "[]")
	return outcome == "Win"
end

-- Gives back true if the players win.
local function runAttack(kind: string, seconds: number, strikeLevel: number): boolean
	local new = Case.new(random, kind, stationNames)
	outcome = nil
	wrongBlocks = 0
	blocked = {}
	endsAt = Workspace:GetServerTimeNow() + seconds
	share({
		EndsAt = endsAt,
		Station = new.station,
		Brief = new.brief,
		Screens = new.screens,
		Choices = new.choices,
	})
	case = new
	located = nil
	Credits.reset()
	if RunService:IsStudio() then
		Workspace:SetAttribute("TestAnswer", new.answer) -- for the two-player test
	end
	stalledSeconds = 0
	resetStalls()
	-- EON does not wait while the crew thinks.
	do
		Crisis.start({
			level = math.max(1, strikeLevel),
			gap = if countReady() > 1 then Config.CaseStrikeGap else Config.CaseStrikeGapAlone,
			atOnce = 1,
			onFail = function()
				endsAt -= Config.CaseStrikePenaltySeconds
				share({ EndsAt = endsAt })
			end,
			onClear = function(_kind, player)
				if player then
					Credits.add(player, "Alarm", 1)
				end
			end,
		}, 40)
	end
	-- In a quiet case, drones eat the clock instead of the base. Told to everyone
	-- only when it adds up to something.
	local toldEnd = endsAt
	Hazards.start({
		gap = math.huge,
		atOnce = 1,
		crew = countReady(),
		onDamage = function(amount)
			endsAt -= amount / 2
			if math.abs(toldEnd - endsAt) >= 0.5 then
				toldEnd = endsAt
				share({ EndsAt = endsAt })
			end
		end,
	}, math.huge)

	while not outcome do
		local secondsLeft = endsAt - Workspace:GetServerTimeNow()
		if secondsLeft <= 0 then
			outcome = "Lose"
			break
		end
		-- In Studio, setting SkipCase to "Win" or "Lose" ends the case at once.
		local skipCase = if RunService:IsStudio() then Workspace:GetAttribute("SkipCase") else nil
		if skipCase then
			Workspace:SetAttribute("SkipCase", nil)
			outcome = skipCase
			break
		end
		share({ State = RoundState.fromSecondsLeft(secondsLeft) })
		Crisis.step()
		quietOutages()
		Hazards.step()
		sharePhase(seconds)
		if located and not Crisis.isLive(located) then
			outcome = outcome or (if Crisis.wasCleared(located) then "Win" else "Lose")
			break
		end
		task.wait(0.1)
	end

	case = nil
	Crisis.stop()
	Outage.setBusy({})
	Hazards.stop()
	local spare = math.clamp((endsAt - Workspace:GetServerTimeNow()) / seconds, 0, 1)
	Balance.record(outcome == "Win", spare, wrongBlocks)
	if outcome == "Win" and spare > 0.5 then
		tell("FastSolve")
	elseif spare < 0.15 then
		tell("SlowSolve")
	end
	if outcome == "Win" then
		lineUp()
	end
	round:SetAttribute("Credits", Credits.share())
	share({ Answer = new.answer, Solution = new.solution, Outcome = outcome })
	share({ State = "Result" })
	task.wait(Config.ResultSeconds)
	round:SetAttribute("Credits", "[]")
	return outcome == "Win"
end

local function moveDoor(isOpen: boolean)
	local lift = if isOpen then door.Size.Y - 0.5 else 0
	TweenService:Create(door, TweenInfo.new(3), { CFrame = closedDoor + Vector3.new(0, lift, 0) }):Play()
end

-- One player cannot be in both places.
local function canRunPlant(): boolean
	return countReady() >= Config.PlantMinPlayers
end

-- Part of the team drives out. The rest hold the other half of the clues.
-- Gives back true if the players win.
local function runPlant(): boolean
	local new = PlantPuzzle.new(random)
	outcome = nil
	wrongBlocks = 0
	pulled = {}
	unplugged = ""
	endsAt = Workspace:GetServerTimeNow() + Config.PlantSeconds
	share({
		EndsAt = endsAt,
		Station = "PLANT",
		Brief = new.brief,
		Screens = new.screens,
		PlantData = new.plant,
		State = "Plant",
	})
	plant = new

	local isShort = false
	while not outcome and Workspace:GetServerTimeNow() < endsAt do
		-- Whoever is left alone gets a last dash, not the whole wait.
		if not isShort and not canRunPlant() then
			isShort = true
			endsAt = math.min(endsAt, Workspace:GetServerTimeNow() + 90)
			share({ EndsAt = endsAt })
		end
		task.wait(0.1)
	end
	plant = nil
	outcome = outcome or "Lose"
	share({ Solution = new.solution, Outcome = outcome })
	share({ State = "Result" })
	task.wait(Config.ResultSeconds)

	-- Bring the crew home for the next part.
	car:reset()
	Truck.reset()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and character:GetPivot().Position.X > 150 then
			task.spawn(function()
				player:LoadCharacterAsync()
			end)
		end
	end
	return outcome == "Win"
end

-- The end of the game. Gives back true if the players shut the core down.
-- Dead air: comms are out, one goes to the roof's desk and one to the tower.
-- Once a game, after the first win. It costs no loss; what it leaves behind is a
-- better or a worse start to the next assault.
local EASY = { "SILOS", "WATER", "FOOD" } -- not where the mission itself is played
local function runDeadAir()
	share({ State = "Tower", Brief = "Comms are out. One to the roof desk, one to the tower." })
	-- Nothing strikes by itself while it runs.
	Crisis.start({
		level = 1,
		gap = math.huge,
		atOnce = 0,
		onFail = function() end,
		onClear = function() end,
	}, math.huge)
	-- The same for accidents. The two drones only come when the mission sends them.
	Hazards.start({ gap = math.huge, atOnce = 0, crew = math.max(1, countReady()), onDamage = function() end }, math.huge)
	Drones.goFor(DroneRules.TOWER, DeadAir.bombed)
	DeadAir.start({
		works = CommsTower.works(),
		desk = ControlRoom.desk(),
		drone = function(kind)
			Hazards.force(kind)
		end,
		strike = function()
			if Crisis.count() == 0 then
				Crisis.order(EASY[random:NextInteger(1, #EASY)], 1, 45)
			end
		end,
		onEnd = function(isWin)
			isTwoAhead = isWin
			strikeSooner = if isWin then 0 else TowerRules.FIRST_STRIKE_SOONER
		end,
	})
	while DeadAir.result() == "" do
		DeadAir.step()
		Crisis.step()
		Hazards.step()
		task.wait(0.1)
	end
	Crisis.stop()
	Hazards.stop()
	Drones.goFor()
	task.wait(Config.ResultSeconds / 2)
	DeadAir.stop()
	clearRound()
	share({ State = "Quiet" })
end

local function runFinale(): boolean
	local new = Finale.new(random)
	local screens = {}
	for index, name in stationNames do
		screens[name] = {
			title = "CORE NOTES",
			note = new.clues[index],
			headers = { "", "", "", "" },
			rows = {},
		}
	end
	outcome = nil
	wrongBlocks = 0
	cut = {}
	endsAt = Workspace:GetServerTimeNow() + Config.FinaleSeconds
	share({
		EndsAt = endsAt,
		Station = "CORE",
		Brief = "Cut the five core cables in the right order.",
		Screens = screens,
		State = "Finale",
	})
	finale = new
	moveDoor(true)
	while not outcome and Workspace:GetServerTimeNow() < endsAt do
		task.wait(0.1)
	end
	finale = nil
	outcome = outcome or "Lose"
	share({ Solution = `The order was {table.concat(new.order, ", ")}.`, Outcome = outcome })
	share({ State = "Result" })
	task.wait(Config.ResultSeconds)
	return outcome == "Win"
end

local function waitForPhase(phase: string, seconds: number)
	local giveUp = os.clock() + seconds
	while rocket:getPhase() ~= phase and os.clock() < giveUp do
		task.wait(0.25)
	end
end

-- The mystery in orbit. The crew reads the console, the base reads the books.
local function runSatellite(): boolean
	local new = SatellitePuzzle.new(random)
	outcome = nil
	wrongBlocks = 0
	locked = nil
	endsAt = Workspace:GetServerTimeNow() + Sortie.flight(Config.SatelliteSeconds, 0)
	share({
		EndsAt = endsAt,
		Station = "CORE",
		Brief = new.brief,
		Screens = new.screens,
		SatelliteData = new.ship,
		WrongBlocks = 0,
		State = "Satellite",
	})
	satellite = new
	local emptySince: number? = nil
	while not outcome and Workspace:GetServerTimeNow() < endsAt do
		-- Nobody left up there to turn a key.
		if #rocket:getSeated() > 0 then
			emptySince = nil
		else
			local since = emptySince or os.clock()
			emptySince = since
			if os.clock() - since > 5 then
				outcome = "Lose"
			end
		end
		task.wait(0.1)
	end
	satellite = nil
	outcome = outcome or "Lose"
	share({ Solution = new.solution, Outcome = outcome, SatelliteData = "", SatelliteLock = "" })
	share({ State = "Result" })
	return outcome == "Win"
end

-- The last act: EON left a copy in orbit, and part of the team flies up to
-- it. Alone, there is nobody to read the books, so it is just the flight.
-- Gives back true if the players win.
local function runLaunch(isForced: boolean): boolean
	local isMission = isForced or countReady() >= Config.SatelliteMinPlayers
	-- With too few parts aboard, it shakes all the way.
	local _, _, isRough = Sortie.flight(0, 0)
	share({ FlightRough = isRough })
	endsAt = Workspace:GetServerTimeNow() + Config.LaunchSeconds
	share({
		EndsAt = endsAt,
		Brief = if isMission
			then "Some of you must be aboard when the rocket leaves. Someone has to stay."
			else "There is a rocket at the launch site, and it will not wait.",
		State = "Launch",
	})
	task.wait(Config.LaunchSeconds - 10)
	if not rocket:launch(10, isMission) then
		return true
	end
	if not isMission then
		waitForPhase("ShipLanded", 90)
		task.wait(10)
		return true
	end

	task.wait(10)
	local isManned = #rocket:getSeated() > 0
	local isWin = false
	if isManned then
		share({ EndsAt = Workspace:GetServerTimeNow() + Config.ClimbSeconds, Brief = "The crew is on the way up." })
		waitForPhase("Orbit", 60)
		isWin = runSatellite()
	else
		share({ Solution = "The rocket left with nobody aboard.", Outcome = "Lose", Station = "CORE" })
		share({ State = "Result" })
	end
	task.wait(Config.ResultSeconds)
	rocket:comeHome()
	if isManned then
		waitForPhase("ShipLanded", 60)
		task.wait(12)
	end
	return isWin
end

-- The best ending. Somebody has the drive, and EON is in one of the stations.
-- It can be tried once. Sets driveUse, driveAt and driveHolder.
local function runTrap(isForced: boolean)
	local current = story
	if not current then
		return
	end
	local new = current.trap
	if isForced then
		Items.place("BlankDrive", CFrame.new(0, 0.7, -9))
		print("Trap:", new.solution)
	end
	outcome = nil
	wrongBlocks = 0
	trapBait = ""
	trapClosed = {}
	endsAt = Workspace:GetServerTimeNow() + Config.TrapSeconds
	share({
		EndsAt = endsAt,
		Station = "DRIVE",
		Brief = new.brief,
		Screens = new.screens,
		TrapData = new.panel,
		TrapChoice = { bait = "", closed = {} },
		State = "Trap",
	})
	trap = new

	local prompts: { ProximityPrompt } = {}
	local stations = room:FindFirstChild("Stations") :: Instance
	for _, name in stationNames do
		local screen = (stations:FindFirstChild(name) :: Instance):FindFirstChild("LeftScreen")
		local prompt = Instance.new("ProximityPrompt")
		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt.ActionText = "Put the drive in"
		prompt.ObjectText = name
		prompt.HoldDuration = 1.5
		prompt.MaxActivationDistance = 7
		prompt.RequiresLineOfSight = false
		prompt.Parent = screen
		prompt.Triggered:Connect(function(player: Player)
			if trap ~= new or outcome or not Items.use(player, "BlankDrive") then
				return
			end
			driveAt = name
			driveHolder = player.DisplayName
			if Story.Trap.check(new, name, trapBait, trapClosed) then
				driveUse = "Trapped"
				outcome = "Win"
			else
				driveUse = "Wrong"
				outcome = "Lose"
			end
		end)
		table.insert(prompts, prompt)
	end

	while not outcome and Workspace:GetServerTimeNow() < endsAt do
		task.wait(0.1)
	end
	trap = nil
	for _, prompt in prompts do
		prompt:Destroy()
	end
	outcome = outcome or "Lose"
	if driveUse == "Wrong" then
		tell("DriveWasted")
		table.insert(brokenStations, workingStation())
		shareBroken()
	end
	share({ Solution = new.solution, Outcome = outcome, TrapData = "", TrapChoice = "" })
	share({ State = "Result" })
	task.wait(if driveUse == "Trapped" then 5 else Config.ResultSeconds)
end

local function hasDrive(): boolean
	for _, player in Players:GetPlayers() do
		if Items.has(player, "BlankDrive") then
			return true
		end
	end
	return false
end

-- A new storyline, the opening, and EON's clock at zero. The main loop starts
-- it once the first quiet is over.
local function startGame()
	if takeover then
		takeover:stop()
	end
	if lore then
		lore:Destroy()
	end
	falseOrders = 0
	driveUse = "Unused"
	driveAt = nil
	driveHolder = nil
	DayFilms.newGame()
	local newStory = Story.new(random)
	story = newStory
	lore = newStory.put(room, round)
	-- Made before the opening, so the last game's grip is gone.
	local clock = Takeover.new(round, random, Balance.takeoverSpeed(countReady()))
	takeover = clock
	-- What EON takes stays taken, so key cards never work again.
	clock.StageTaken:Connect(function(stage: number)
		if stage >= 3 then
			Doors.setDenied(true)
		end
		shareMood()
	end)
	clock.Moment:Connect(function(kind: string, data: { [string]: any })
		if kind == "Drones" then
			Hazards.force("Drones")
		end
	end)
	Story.play(round, newStory.opening)
end

-- Shows how it ended. Gives back true if that counts as a win.
local function showEnding(coreCut: boolean, copyDestroyed: boolean): boolean
	local current, clock = story, takeover
	if not current or not clock then
		return false
	end
	local ending = current.ending({
		drive = driveUse,
		driveAt = driveAt,
		holder = driveHolder,
		coreCut = coreCut,
		copyDestroyed = copyDestroyed,
		stage = clock:getStage(),
		wins = round:GetAttribute("Wins") :: number,
		losses = round:GetAttribute("Losses") :: number,
		falseOrders = falseOrders,
		loreFound = current.found(),
		knowsTruth = current.knowsTruth(),
	})
	for _, player in Players:GetPlayers() do
		player:SetAttribute("EndingsFound", Story.unlock(player.UserId, ending.id))
	end
	Ranks.ending(ending.id, ending.isWin)
	Story.play(round, ending)
	return ending.isWin
end

-- In Studio, setting SkipTo on Workspace to "Plant", "Tower", "Trap", "Finale" or "Launch"
-- jumps there after the quiet part ("Case" and "Assault" pick the next round), so each can be tested on its own.
local function takeSkip(): string?
	local skip = if RunService:IsStudio() then Workspace:GetAttribute("SkipTo") else nil
	Workspace:SetAttribute("SkipTo", nil)
	return skip :: string?
end


-- Brings everyone back to the start, so nobody is shut in the server room.
local function resetGame()
	Errands.reset()
	hideThings()
	car:reset()
	Truck.reset()
	rocket:reset()
	Sortie.reset()
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			player:LoadCharacterAsync()
		end)
	end
	moveDoor(false)
end

clearRound()
share({ State = "Quiet", EonLine = "", Wins = 0, Losses = 0, LastGame = "", Broken = {}, Mood = 0 })
Moves.start(round) -- body moves: after every remote is there
Lobby.start(round)
Sidearm.start(round)
Break.start(round)
if Lobby.mode == "Menu" or Lobby.mode == "Here" then
	Crew.buildLooks(ReplicatedStorage)
end
round.Parent = ReplicatedStorage

-- Goes through every kind of case once in a random order before any repeats.
local upcoming: { string } = {}
-- On the main menu until a crew goes. A menu server stays in here.
Lobby.wait()
local attacksRun, wins, losses = 0, 0, 0
local plantDone = false
local assaultNext = true -- a game opens with everything going wrong
local casesRun = 0
local lastWin = false
while true do
	clearRound()
	share({ State = "Quiet" })
	-- A crew that chose HUNT EON plays that day, over and over (Hunt.luau).
	-- Nothing of the usual game runs beside it.
	if Lobby.isHunt() then
		while not isAnyoneReady() do
			task.wait(0.5)
		end
		task.wait(2)
		share({ Day = 1 })
		local isWin = Hunt.run(countReady)
		share({ Day = 0 })
		resetGame()
		clearRound()
		share({ State = "Quiet" })
		Lobby.over(if isWin then "Won" else "Lost")
		Hunt.clear()
		continue
	end
	DayFilms.night() -- how the day ended, before the card with READY on it
	local spareLine = EON_LINES[random:NextInteger(1, #EON_LINES)]
	if attacksRun == 0 then
		share({ EonLine = spareLine, EonLive = false })
	else
		local facts = {
			if lastWin then "They just stopped one of your attacks." else "They just lost something to you.",
			if #brokenStations > 0 then "Part of their base is already dark." else "Their base is still whole.",
		}
		-- Shared once, when it is ready. Every new line costs a spoken one.
		task.spawn(function()
			local line, isLive = EonMind.line(random, facts, spareLine)
			share({ EonLine = line, EonLive = isLive })
		end)
	end
	while not isAnyoneReady() do
		task.wait(0.5)
	end
	if attacksRun == 0 then
		-- Chosen on the menu, unless there was none.
		if Lobby.mode == "Skip" then
			Ranks.chooseThreat(room, Config.OfferSeconds)
		end
		startGame()
	end
	-- A win earns something, and a breath.
	if attacksRun > 0 then
		Break.run({
			number = attacksRun,
			isWin = lastWin,
			wins = wins,
			losses = losses,
			need = Config.WinsNeeded,
			allowed = Config.LossesAllowed,
		}, if lastWin then Config.BreakSeconds / 2 else Config.BreakSeconds, if lastWin
			then function()
				Upgrades.offer(room, Config.OfferSeconds)
			end
			else nil)
		-- "DAY 3". Everybody was ready, so it may end as soon as they skip it.
		DayFilms.morning()
	elseif not Workspace:GetAttribute("SkipTo") then
		-- A new game: command, one easy console, and then the first assault.
		Opening.run(round, brokenStations)
	else
		task.wait(Config.QuietSeconds)
	end
	if attacksRun == 0 then
		-- EON takes nothing while the crew is still finding its feet.
		(takeover :: Takeover.Takeover):start()
	end
	Errands.rest()

	local skip = takeSkip()
	local isTowerDue = not towerDone and attacksRun > 0 and wins >= TowerRules.AFTER_WINS and not skip
	if Config.BiggerBase and (isTowerDue or skip == "Tower") then
		towerDone = true
		runDeadAir()
		skip = nil
	end
	local isPlantNext = skip == "Plant" or (not plantDone and wins == Config.PlantAfterWins and canRunPlant())

	-- The case is a talking puzzle, so it needs people to talk to.
	assaultNext = assaultNext or countReady() < tuned("CaseMinPlayers", Config.CaseMinPlayers)
	local isAssault = skip == "Assault" or (assaultNext and not isPlantNext and not skip)

	local extraSeconds = 0
	if not isAssault and not isPlantNext and not skip then
		extraSeconds = runOrder()
	end

	local isWin
	if skip == "Trap" or skip == "Finale" or skip == "Launch" then
		wins = Config.WinsNeeded - 1
		isWin = true
	elseif isPlantNext then
		plantDone = true
		assaultNext = true
		isWin = runPlant()
	elseif isAssault then
		-- One quiet puzzle to a game. The rest is hands on.
		assaultNext = casesRun > 0 or countReady() < tuned("CaseMinPlayers", Config.CaseMinPlayers)
		assaultsRun += 1
		local skill = if Balance.getSkill() > 0.6 then 1 else 0
		isWin = runAssault(math.clamp(assaultsRun + skill, 1, 4))
	else
		assaultNext = true
		casesRun += 1
		if #upcoming == 0 then
			upcoming = table.clone(Case.Kinds)
			random:Shuffle(upcoming)
		end
		local seconds = Ranks.threat().seconds * math.max(Config.ShortestAttackSeconds, Balance.seconds(Config.AttackSeconds, countReady()))
		isWin = runAttack(table.remove(upcoming) :: string, seconds + extraSeconds, assaultsRun)
	end
	tell(if isWin then "WonCase" else "LostCase")
	if isWin then
		wins += 1
	else
		losses += 1
		-- The plant is no station, so losing it takes a random one down.
		local hit = round:GetAttribute("Station") :: string
		if not table.find(stationNames, hit) or table.find(brokenStations, hit) then
			hit = workingStation()
		end
		-- A lost fight has its own losses already.
		if not table.find(brokenStations, hit) and not (isAssault and #brokenStations > 0) then
			table.insert(brokenStations, hit)
		end
	end
	jammed = nil
	shareBroken()
	attacksRun += 1
	lastWin = isWin
	share({ Wins = wins, Losses = losses })
	-- One step darker than the round before, whoever won it.
	moodAtRound = math.min(1, moodAtRound + Decline.ROUND_STEP)
	shareMood()
	moodAtRound = mood
	restBase()

	local lastGame = nil
	local clock = takeover :: Takeover.Takeover
	DayFilms.finish({ isWin = isWin, wins = wins, losses = losses, stage = clock:getStage(), dead = brokenStations })
	if losses >= Config.LossesAllowed then
		clock:stop()
		clearRound()
		lastGame = if showEnding(false, false) then "Won" else "Lost"
	elseif wins >= Config.WinsNeeded or clock:getStage() >= 6 then
		-- Won enough, or EON has everything and this is the last chance.
		local isLastChance = clock:getStage() >= 6
		clock:stop()
		if skip == "Trap" or (not skip and hasDrive()) then
			clearRound()
			runTrap(skip == "Trap")
		end
		local coreCut = driveUse == "Trapped"
		local copyDestroyed = coreCut
		if not coreCut then
			clearRound()
			coreCut = skip == "Launch" or runFinale()
			-- With everything in EON's hands, the rocket stays where it is.
			if coreCut and not isLastChance then
				clearRound()
				copyDestroyed = runLaunch(skip == "Launch")
			end
		end
		clearRound()
		lastGame = if showEnding(coreCut, copyDestroyed) then "Won" else "Lost"
	end
	if lastGame then
		DayFilms.stop()
		attacksRun, wins, losses = 0, 0, 0
		plantDone = false
		towerDone, strikeSooner, isTwoAhead = false, 0, false
		assaultNext = true
		assaultsRun = 0
		casesRun = 0
		Balance.reset()
		Upgrades.reset()
		lastWin = false
		brokenStations = {}
		shareBroken()
		wear, mood, moodAtRound = 0, 0, 0
		restBase()
		share({ Wins = 0, Losses = 0, LastGame = lastGame, Mood = 0 })
		resetGame()
		clearRound()
		share({ State = "Quiet" })
		Lobby.over(lastGame)
	end
end
