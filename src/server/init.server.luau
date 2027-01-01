--!strict
-- Builds the base and what is around it, and starts the game (Game.luau). The
-- server decides everything. What the screens need of it is shared as attributes on
-- the Round folder, so late joiners get it too.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Car = require(script.Car)
local DayFilms = require(script.DayFilms)
local Decor = require(script.Decor)
local SystemsDecor = require(script.SystemsDecor)
local StationDecor = require(script.StationDecor)
local WaterRoom = require(script.WaterRoom)
local Breakables = require(script.Breakables)
local Basement = require(script.Basement)
local CommsTower = require(script.CommsTower)
local ControlRoom = require(script.ControlRoom)
local Credits = require(script.Credits)
local Crew = require(script.Crew)
local CoreLever = require(script.CoreLever)
local Crisis = require(script.Crisis)
local Doors = require(script.Doors)
local Fallen = require(script.Fallen)
local Downed = require(script.Downed)
local Break = require(script.Break)
local Comforts = require(script.Comforts)
local Fixtures = require(script.Fixtures)
local Garage = require(script.Garage)
local Range = require(script.Range)
local Game = require(script.Game)
local Armory = require(script.Armory)
local GunRack = require(script.GunRack)
local HallStairs = require(script.HallStairs)
local Kite = require(script.Kite)
local Turncoat = require(script.Turncoat)
local Escort = require(script.Escort)
local Prowler = require(script.Prowler)
local Siege = require(script.Siege)
local GarageDoor = require(script.GarageDoor)
local Horde = require(script.Horde)
local Outposts = require(script.Outposts)
local Smash = require(script.Smash)
local RoofTurret = require(script.RoofTurret)
local Hazards = require(script.Hazards)
local Hunt = require(script.Hunt)
local LastNight = require(script.LastNight)
local Lobby = require(script.Lobby)
local Items = require(script.Items)
local LaunchSite = require(script.LaunchSite)
local Moves = require(script.Moves) -- body moves
local Opening = require(script.Opening)
local Outside = require(script.Outside)
local PowerPlant = require(script.PowerPlant)
local Ranks = require(script.Ranks)
local Rewards = require(script.Rewards)
local Rocket = require(script.Rocket)
local Room = require(script.Room)
local Sidearm = require(script.Sidearm)
local SiloField = require(script.SiloField)
local Sortie = require(script.Sortie)
local Surfaces = require(script.Surfaces)
local Story = require(script.Story)
local TownCars = require(script.TownCars)
local Truck = require(script.Truck)
local Upgrades = require(script.Upgrades)
local Watch = require(script.Watch)

-- Before anything waits, so the first player gets a suit too.
Lobby.prepare()
Crew.start()
Fallen.start()
Downed.build()

local random = Random.new()

local round = Instance.new("Folder")
round.Name = "Round"
Story.setup(round)
DayFilms.setup(round)
Opening.setup(round)

local function isNear(player: Player, point: Vector3, distance: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return false
	end
	return (root.Position - point).Magnitude <= distance
end

local room = Room.build()
WaterRoom.build(room)
Decor.build(room)
SystemsDecor.build(room)
StationDecor.build(room)
Outside.build()
PowerPlant.build()
LaunchSite.build()
SiloField.build()
if Config.BiggerBase then
	Basement.build(room)
	ControlRoom.build(room)
	CommsTower.build(Workspace)
end
local rocket = Rocket.new(Workspace, LaunchSite.Pad, LaunchSite.Landing)
Items.build()
Items.issue("Sidearm")
Items.issue("Rifle")
Items.issue("Flashlight")
HallStairs.build(room)
GunRack.build(room)
Armory.build(room)
Doors.build(room)
-- Items first: Doors.reset tucks two of them away inside.
local function hideThings()
	Items.reset(random)
	Doors.reset(random)
	GunRack.stock()
	Sidearm.fill()
end
hideThings()

Crisis.build(room, round)
Hazards.build(room, round)
CoreLever.build(room)
Upgrades.start(round)
Ranks.start(round, room)
Rewards.start(round)
Hunt.setup(round, room)
LastNight.build(room, round, rocket :: any)
Comforts.build(room, round)

-- Parked outside the garage, facing the road to the plant.
local carLimits = if Config.WideMap
	then { min = Vector3.new(MapPlan.LOW.x, MapPlan.LOW.y, MapPlan.LOW.z), max = Vector3.new(MapPlan.HIGH.x, MapPlan.HIGH.y, MapPlan.HIGH.z) }
	else nil
local car = Car.new(Workspace, CFrame.new(18, -0.1, 56) * CFrame.Angles(0, math.rad(-90), 0), carLimits)
Truck.start()
Sortie.build(round, car, rocket.model)
Watch.build(round, room)
Kite.build(round)
Turncoat.build(round)
Escort.build()
Prowler.build(round, room)
Siege.build(round)
GarageDoor.build(round, room)
Smash.build(room)
Horde.build(round, room)
Outposts.build()
Horde.onPatch = function(amount: number)
	Hunt.mend(amount)
end
RoofTurret.build(round, room)
Range.build()
Garage.build(round)
Surfaces.dress(Workspace) -- after everything that builds
do
	local roots: { Instance } = {}
	for _, name in { "Outside", "CommsTower", "LaunchSite" } do
		table.insert(roots, Workspace:FindFirstChild(name))
	end
	task.spawn(function()
		Fixtures.build()
		Breakables.build(roots, car.model)
	end)
end
local door = room:FindFirstChild("Door", true) :: BasePart
local closedDoor = door.CFrame

local function countReady(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if player.Presence == Enum.PlayerPresence.Connected and player.Character then
			count += 1
		end
	end
	return count
end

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
	if not Hunt.mend(0) and not LastNight.mend(0) then
		Items.tell(player, "Nothing to mend yet. Keep it.")
	elseif Items.use(player, "RepairKit") then
		Credits.add(player, "Kit", 1)
		if not Hunt.mend(KIT_MENDS) then
			LastNight.mend(KIT_MENDS)
		end
		Items.tell(player, "The base is a little better for it.")
	end
end)

-- The server room. Nobody ever saw it (Samuel, Dec 25): it was shut until the very last
-- moment of a last night. Now it opens for whoever walks up to it, and stands open while
-- the missiles count down, which are stopped in there (Silo.luau).
local DOOR_REACH, DOOR_LEAVE = 13, 17
local isDoorOpen, isDoorHeld = false, false
local function moveDoor(isOpen: boolean)
	if isOpen == isDoorOpen then
		return
	end
	isDoorOpen = isOpen
	local lift = if isOpen then door.Size.Y - 0.5 else 0
	TweenService:Create(door, TweenInfo.new(if isOpen then 1.1 else 2), { CFrame = closedDoor + Vector3.new(0, lift, 0) }):Play()
end
task.spawn(function()
	while true do
		task.wait(0.2)
		local silo = round:GetAttribute("Silo")
		local isWanted = isDoorHeld or (type(silo) == "string" and string.find(silo, '"Count"', 1, true) ~= nil)
		local reach = if isDoorOpen then DOOR_LEAVE else DOOR_REACH
		for _, player in Players:GetPlayers() do
			if isWanted then
				break
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			isWanted = root ~= nil and root:IsA("BasePart") and (root.Position - Vector3.new(closedDoor.X, 3, closedDoor.Z)).Magnitude < reach
		end
		moveDoor(isWanted)
	end
end)

-- The crew in a row at the edge of the platform, backs to the wall screen, for
-- the picture at the end of a win (Cinema.luau).
local LINE_Z, LINE_GAP = 7, 3.4
local function lineUp()
	-- Moving someone in a seat moves the car with them.
	if #car:getSeated() + #Truck.getSeated() + TownCars.seated() > 0 then
		car:reset()
		Breakables.reset()
		Truck.reset()
		TownCars.reset()
		-- Letting go of a seat takes a moment, more on a slow server.
		local giveUp = os.clock() + 1.5
		repeat
			task.wait(0.1)
		until #car:getSeated() + #Truck.getSeated() + TownCars.seated() == 0 or os.clock() > giveUp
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

local function waitForPhase(phase: string, seconds: number)
	local giveUp = os.clock() + seconds
	while rocket:getPhase() ~= phase and os.clock() < giveUp do
		task.wait(0.25)
	end
end

-- Brings everyone back to the start, so nobody is shut in the server room.
local function resetGame()
	hideThings()
	car:reset()
	Breakables.reset()
	Truck.reset()
	TownCars.reset()
	rocket:reset()
	Sortie.reset()
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			player:LoadCharacterAsync()
		end)
	end
	isDoorHeld = false
end

Game.build({
	round = round,
	room = room,
	count = countReady,
	lineUp = lineUp,
	openServerRoom = function()
		isDoorHeld = true
		moveDoor(true)
	end,
	reset = resetGame,
	waitForShip = function(seconds: number)
		waitForPhase("ShipLanded", seconds)
	end,
})
Moves.start(round) -- body moves: after every remote is there
Lobby.start(round)
Sidearm.start(round)
Break.start(round)
if Lobby.mode == "Menu" or Lobby.mode == "Here" then
	Crew.buildLooks(ReplicatedStorage)
end
round.Parent = ReplicatedStorage

-- On the main menu until a crew goes. A menu server stays in here.
Lobby.wait()
Game.loop()
