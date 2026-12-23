--!strict
-- EON hits several parts of the base at once. Each strike has a short clock and
-- is fought with a mini game at its console (client/CrisisHud.luau). This side
-- picks what is hit, keeps the clocks and decides what counts.
--
-- Shared on the round folder:
--   Crises   JSON list of what is live now (see `publish`)
--   Struck   what the last failure did: { kind, site, at }
--   Blackout, Heat, Blind   server times until which the lights are out, the
--            cooling is off, or the alarms cannot be seen
--   Owned    JSON list of the systems EON holds
--   NextTarget  the console it goes for next
--
-- POWER, WATER and SILOS are systems. Each is fought in its own way, can be
-- given up quickly at a price ("Dump"), and is EON's once lost, until the crew
-- takes it back. What EON holds, it uses.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Disarm = require(script.Parent.Disarm)
local Hazards = require(script.Parent.Hazards)
local Props = require(script.Parent.Props)
local Upgrades = require(script.Parent.Upgrades)
local WaterRoom = require(script.Parent.WaterRoom)

local USE_DISTANCE = 13
local SLIP_SECONDS = 2
local WRONG_CUT_SECONDS = 12
local HOLD_SECONDS = 3 -- both keys together
local HOLD_LAPSE = 0.7 -- a key counts as let go after this long unheard
local BLACKOUT_SECONDS = 14
-- Nobody finishes a mini game faster than this.
local QUICKEST = 2.5

type Kind = { title: string, seconds: number, hits: "Dark" | "Drones" | "Shock" }
local KINDS: { [string]: Kind } = {
	Splice = { title = "WIRES CUT", seconds = 34, hits = "Dark" },
	Pressure = { title = "COOLANT SURGE", seconds = 40, hits = "Shock" },
	Firewall = { title = "BREACH", seconds = 36, hits = "Drones" },
	Router = { title = "POWER LOSS", seconds = 40, hits = "Dark" },
	Signal = { title = "SIGNAL HIJACK", seconds = 38, hits = "Drones" },
	Override = { title = "OVERRIDE", seconds = 42, hits = "Shock" },
	Reboot = { title = "SYSTEM CRASH", seconds = 32, hits = "Dark" },
	Decrypt = { title = "CODE LOCK", seconds = 38, hits = "Drones" },
	-- The three systems, each with a way of its own.
	Breakers = { title = "OVERLOAD", seconds = 38, hits = "Dark" },
	Valves = { title = "PRESSURE", seconds = 38, hits = "Shock" },
	Lockout = { title = "REMOTE LAUNCH", seconds = 40, hits = "Drones" },
	-- These need two people.
	Keys = { title = "TWO KEYS", seconds = 36, hits = "Shock" },
	Disarm = { title = "DEVICE FOUND", seconds = 70, hits = "Shock" },
}
local SOLO = { "Splice", "Pressure", "Firewall", "Router", "Signal", "Override", "Reboot", "Decrypt" }
-- Which console is which system, and what giving it up quickly costs.
local SYSTEMS: { [string]: { kind: string, price: string, seconds: number } } = {
	POWER = { kind = "Breakers", price = "Blackout", seconds = 16 }, -- shed the load: no lights
	WATER = { kind = "Valves", price = "Heat", seconds = 16 }, -- shut the main: no cooling
	SILOS = { kind = "Lockout", price = "Blind", seconds = 18 }, -- cut the links: no telemetry
}
local SYSTEM_COUNT = 3
local HEAT_DRAIN = 1 -- percent of the base a second
local HELD_DRAIN = 0.4 -- while EON holds the water
local GHOST_GAP = 11 -- while EON holds the silos
local GHOST_SECONDS = 14
local STOLEN_POWER = 0.8 -- how long clocks last while EON holds the power
local TEAM = { "Keys", "Disarm" }

type Site = { name: string, part: BasePart, prompt: ProximityPrompt }
type Live = {
	id: number,
	kind: string,
	site: Site,
	partner: Site?, -- the second key, or the console with the page
	level: number,
	seed: number,
	endsAt: number,
	seconds: number,
	users: { [Player]: number }, -- when each opened it
	held: { [string]: number }, -- when each key was last heard from, by console
	turnedAt: number, -- when both keys went in, or 0
	holding: string, -- the consoles whose key is held now
	puzzle: Disarm.Puzzle?,
	cut: { number },
	isRetake: boolean, -- no clock: EON has it, and the crew wants it back
	isGhost: boolean, -- a false alarm made by EON
	isFinal: boolean, -- EON was found: this shuts it out, and cannot be dumped
}

export type Rules = {
	level: number, -- 1 to 5
	gap: number, -- seconds between strikes
	atOnce: number,
	onFail: (kind: string) -> (),
	onClear: (kind: string, player: Player?) -> (),
	onDrain: ((percent: number) -> ())?,
	onAllTaken: (() -> ())?,
}

local Crisis = {}

local round: Instance
local random = Random.new()
local sites: { Site } = {}
local live: { Live } = {}
local rules: Rules? = nil
local nextId = 0
local nextAt = 0
local bag: { string } = {}
local lastTeam = false
local lastSlip: { [Player]: number } = {}
local isHeldForTest = false
local owned: { [string]: boolean } = {}
local nextSite: Site? = nil
local ghostAt = 0
local clearedId = 0
local drained = 0

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function ready(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			table.insert(list, player)
		end
	end
	return list
end

local function isAt(player: Player, site: Site): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil
		and root:IsA("BasePart")
		and (root.Position - site.part.Position).Magnitude <= USE_DISTANCE
end

local function publish()
	local list = {}
	for _, item in live do
		local names = {}
		for player in item.users do
			table.insert(names, player.UserId)
		end
		local info: { [string]: any } = {
			id = item.id,
			kind = item.kind,
			title = KINDS[item.kind].title,
			site = item.site.name,
			partner = if item.partner then item.partner.name else nil,
			level = item.level,
			seed = item.seed,
			endsAt = item.endsAt,
			seconds = item.seconds,
			users = names,
			retake = if item.isRetake then true else nil,
			final = if item.isFinal then true else nil,
			ghost = if item.isGhost then true else nil,
		}
		if item.kind == "Keys" then
			info.holding = item.holding
			info.turnedAt = item.turnedAt
			info.holdSeconds = HOLD_SECONDS
		end
		local puzzle = item.puzzle
		if puzzle then
			info.device = puzzle.device
			info.page = puzzle.page
			info.cut = item.cut
		end
		table.insert(list, info)
	end
	round:SetAttribute("Crises", HttpService:JSONEncode(list))
end

local function setPrompts()
	local busy: { [Site]: Live } = {}
	for _, item in live do
		busy[item.site] = item
		if item.partner then
			busy[item.partner] = item
		end
	end
	for _, site in sites do
		local item = busy[site]
		site.prompt.Enabled = item ~= nil
		if item then
			site.prompt.ObjectText = site.name
			site.prompt.ActionText = if item.kind == "Disarm" and site == item.partner
				then "Read the page"
				elseif item.isRetake then "Take it back"
				else KINDS[item.kind].title
		end
	end
end

local function drop(item: Live)
	local at = table.find(live, item)
	if at then
		table.remove(live, at)
	end
	publish()
	setPrompts()
end

local function shareOwned()
	local list = {}
	for name in owned do
		table.insert(list, name)
	end
	table.sort(list)
	round:SetAttribute("Owned", HttpService:JSONEncode(list))
end

local addStrike: (site: Site, kind: string, level: number, extra: number, isRetake: boolean, isGhost: boolean) -> Live

local function clear(item: Live, player: Player?)
	clearedId = item.id
	drop(item)
	if item.isRetake then
		owned[item.site.name] = nil
		shareOwned()
	end
	if item.isGhost then
		return
	end
	if rules then
		rules.onClear(item.kind, player)
		Ranks.cleared({
			kind = item.kind,
			player = player,
			users = item.users,
			left = if item.isRetake then math.huge else item.endsAt - now(),
			isRetake = item.isRetake,
		})
	end
end

local function fail(item: Live)
	drop(item)
	if item.isGhost or item.isFinal then
		return
	end
	if SYSTEMS[item.site.name] and SYSTEMS[item.site.name].kind == item.kind then
		owned[item.site.name] = true
		shareOwned()
		addStrike(item.site, item.kind, item.level, 0, true, false)
		publish()
		setPrompts()
	end
	local hits = KINDS[item.kind].hits
	if hits == "Dark" then
		round:SetAttribute("Blackout", now() + BLACKOUT_SECONDS)
	elseif hits == "Drones" then
		-- EON opened a way in for something that flies.
		Hazards.force("Drones")
	end
	round:SetAttribute("Struck", HttpService:JSONEncode({ kind = item.kind, hits = hits, site = item.site.name, at = now() }))
	local current = rules
	if current then
		current.onFail(item.kind)
		local count = 0
		for _ in owned do
			count += 1
		end
		if count >= SYSTEM_COUNT and current.onAllTaken then
			current.onAllTaken()
		end
	end
end

local function freeSites(): { Site }
	local free = {}
	for _, site in sites do
		local isBusy = false
		for _, item in live do
			isBusy = isBusy or item.site == site or item.partner == site
		end
		if not isBusy then
			table.insert(free, site)
		end
	end
	random:Shuffle(free)
	return free
end

function addStrike(site: Site, kind: string, level: number, extra: number, isRetake: boolean, isGhost: boolean): Live
	local seconds = KINDS[kind].seconds * (1.12 - 0.06 * level) + extra
	-- One person has everything to run to.
	if #ready() <= 1 then
		seconds += 8
	end
	if Upgrades.has("Clock") then
		seconds += 6
	end
	if owned.POWER then
		seconds *= STOLEN_POWER
	end
	if isGhost then
		seconds = GHOST_SECONDS
	end
	nextId += 1
	local item: Live = {
		id = nextId,
		kind = kind,
		site = site,
		partner = nil,
		level = level,
		seed = random:NextInteger(1, 2 ^ 30),
		endsAt = if isRetake then 0 else now() + seconds,
		seconds = seconds,
		users = {},
		held = {},
		turnedAt = 0,
		holding = "",
		puzzle = nil,
		cut = {},
		isRetake = isRetake,
		isGhost = isGhost,
		isFinal = false,
	}
	table.insert(live, item)
	return item
end

local function soloKind(): string
	if #bag == 0 then
		bag = table.clone(SOLO)
		random:Shuffle(bag)
	end
	return table.remove(bag) :: string
end

-- The console EON goes for next. Players are shown it, so they can be there first.
local function aim()
	local free = freeSites()
	local pick: Site? = free[1]
	-- It wants the three systems more than the rest.
	if random:NextNumber() < 0.55 then
		for _, site in free do
			if SYSTEMS[site.name] then
				pick = site
				break
			end
		end
	end
	nextSite = pick
	round:SetAttribute("NextTarget", if pick then pick.name else "")
end

local function strike(level: number, wanted: string?, extra: number?): Live?
	local free = freeSites()
	local site = free[1]
	if not site then
		return nil
	end
	if wanted then
		for name, system in SYSTEMS do
			if system.kind == wanted then
				for _, other in free do
					if other.name == name then
						site = other
					end
				end
			end
		end
	elseif nextSite and table.find(free, nextSite) then
		site = nextSite
	end
	local kind = wanted
	if not kind then
		local system = SYSTEMS[site.name]
		-- Every so often one that takes two, if there are two.
		if system then
			kind = system.kind
		elseif #ready() >= 2 and not lastTeam and #free >= 2 and random:NextNumber() < 0.5 then
			kind = TEAM[random:NextInteger(1, #TEAM)]
			lastTeam = true
		else
			kind = soloKind()
			lastTeam = false
		end
	end
	local chosen = kind :: string
	local item = addStrike(site, chosen, level, extra or 0, false, false)
	if chosen == "Keys" or chosen == "Disarm" then
		-- The other half is as far away as it gets.
		local far, best = nil, 0
		for _, other in free do
			local distance = (other.part.Position - site.part.Position).Magnitude
			if other ~= site and distance > best then
				far, best = other, distance
			end
		end
		item.partner = far
		if chosen == "Disarm" then
			item.puzzle = Disarm.new(random, level)
		end
	end
	publish()
	setPrompts()
	return item
end

local function find(id: unknown): Live?
	for _, item in live do
		if item.id == id then
			return item
		end
	end
	return nil
end

local function onRequest(player: Player, action: unknown, id: unknown, extra: unknown)
	local item = find(id)
	if not item or type(action) ~= "string" then
		return
	end
	local atSite = isAt(player, item.site)
	local atPartner = item.partner ~= nil and isAt(player, item.partner)
	if action == "Close" then
		if item.users[player] then
			item.users[player] = nil
			publish()
		end
		return
	elseif not atSite and not atPartner then
		return
	end

	if action == "Open" then
		if not item.users[player] then
			item.users[player] = os.clock()
			publish()
		end
		return
	end
	local opened = item.users[player]
	if not opened then
		return
	end

	if item.isGhost then
		-- Opening it was enough to see that nothing is wrong.
		return
	elseif action == "Dump" then
		local system = SYSTEMS[item.site.name]
		if system and system.kind == item.kind and not item.isRetake and not item.isFinal then
			round:SetAttribute(system.price, now() + system.seconds)
			round:SetAttribute("Dumped", HttpService:JSONEncode({ site = item.site.name, at = now() }))
			clear(item, player)
		end
	elseif action == "Slip" then
		if item.isRetake then
			return
		end
		if os.clock() - (lastSlip[player] or 0) > 0.3 then
			lastSlip[player] = os.clock()
			item.endsAt -= SLIP_SECONDS
			publish()
		end
	elseif action == "Win" then
		if item.partner or os.clock() - opened < QUICKEST then
			return
		end
		clear(item, player)
	elseif action == "Hold" and item.kind == "Keys" then
		local site = if atSite then item.site else item.partner
		if site then
			item.held[site.name] = os.clock()
		end
	elseif action == "Cut" and item.puzzle and atSite then
		local puzzle = item.puzzle
		if type(extra) ~= "number" or not puzzle.device.wires[extra] or table.find(item.cut, extra) then
			return
		end
		table.insert(item.cut, extra)
		if extra == puzzle.answer then
			clear(item, player)
		elseif #item.cut >= 2 then
			fail(item)
		else
			item.endsAt -= WRONG_CUT_SECONDS
			publish()
		end
	end
end

-- Call often while EON is attacking.
function Crisis.step()
	local current = rules
	if not current then
		return
	end
	local clockNow = now()
	-- Heat eats the base slowly.
	local passed = math.min(clockNow - drained, 1)
	if passed >= 0.5 then
		drained = clockNow
		local rate = (if (round:GetAttribute("Heat") :: number) > clockNow then HEAT_DRAIN else 0)
			+ (if owned.WATER then HELD_DRAIN else 0)
		if rate > 0 and current.onDrain then
			current.onDrain(rate * passed)
		end
	end
	-- Whoever holds the silos holds the alarms.
	if owned.SILOS and clockNow >= ghostAt then
		ghostAt = clockNow + GHOST_GAP
		local site = freeSites()[1]
		if site then
			addStrike(site, soloKind(), current.level, 0, false, true)
			publish()
			setPrompts()
		end
	end
	for _, item in table.clone(live) do
		if item.kind == "Keys" and item.partner then
			local a, b = item.held[item.site.name] or -10, item.held[item.partner.name] or -10
			local clock = os.clock()
			local isA, isB = clock - a < HOLD_LAPSE, clock - b < HOLD_LAPSE
			local holding = (if isA then item.site.name else "") .. "," .. (if isB then item.partner.name else "")
			if holding ~= item.holding then
				item.holding = holding
				item.turnedAt = if isA and isB then now() else 0
				publish()
			end
			if item.turnedAt > 0 and now() - item.turnedAt >= HOLD_SECONDS then
				clear(item, nil)
				continue
			end
			-- Someone left. Nobody can be in two places.
			if #ready() < 2 then
				drop(item)
				continue
			end
		end
		if not item.isRetake and now() >= item.endsAt then
			fail(item)
		end
	end
	if not isHeldForTest and current.gap < math.huge and now() >= nextAt and Crisis.count() < current.atOnce then
		strike(current.level)
		aim()
		nextAt = now() + current.gap * (0.8 + 0.4 * random:NextNumber())
	end
end

-- EON starts hitting the base. The first strike comes after `first` seconds.
function Crisis.start(new: Rules, first: number)
	rules = new
	nextAt = now() + first
	drained = now()
	aim()
end

function Crisis.setPace(level: number, gap: number, atOnce: number)
	local current = rules
	if current then
		current.level, current.gap, current.atOnce = level, gap, atOnce
	end
end

-- One strike for everybody, all at the same moment.
function Crisis.surge(level: number, count: number, extra: number)
	round:SetAttribute("NextTarget", "")
	for index = 1, count do
		nextSite = nil
		strike(level, if index == 1 then nil else soloKind(), extra)
	end
end

-- Holds everything for a while: every clock, and the next strike.
function Crisis.stall(seconds: number)
	for _, item in live do
		if not item.isRetake and not item.isGhost then
			item.endsAt += seconds
		end
	end
	nextAt = math.max(nextAt, now()) + seconds
	publish()
end

-- A strike the crew has to answer: used to shut EON out once it is found.
-- Gives back its number.
function Crisis.order(siteName: string, level: number, seconds: number): number?
	for _, site in sites do
		if site.name == siteName then
			for _, item in table.clone(live) do
				if item.site == site or item.partner == site then
					drop(item)
				end
			end
			local system = SYSTEMS[siteName]
			local item = addStrike(site, if system then system.kind else soloKind(), level, 0, false, false)
			item.endsAt = now() + seconds
			item.seconds = seconds
			item.isFinal = true
			publish()
			setPrompts()
			return item.id
		end
	end
	return nil
end

-- When the last of the live strikes runs out.
function Crisis.lastEnd(): number
	local last = now()
	for _, item in live do
		if not item.isGhost then
			last = math.max(last, item.endsAt)
		end
	end
	return last
end

function Crisis.count(): number
	local count = 0
	for _, item in live do
		count += if item.isRetake or item.isGhost then 0 else 1
	end
	return count
end

function Crisis.wasCleared(id: number): boolean
	return clearedId == id
end

-- EON takes one of the three systems outright.
function Crisis.seize()
	for _, site in freeSites() do
		local system = SYSTEMS[site.name]
		if system then
			local item = addStrike(site, system.kind, if rules then rules.level else 1, 0, false, false)
			fail(item)
			return
		end
	end
end

function Crisis.isLive(id: number): boolean
	return find(id) ~= nil
end

function Crisis.stop()
	rules = nil
	table.clear(live)
	table.clear(owned)
	nextSite = nil
	for _, name in { "Blackout", "Heat", "Blind" } do
		round:SetAttribute(name, 0)
	end
	round:SetAttribute("NextTarget", "")
	shareOwned()
	publish()
	setPrompts()
end

-- In Studio: the live strikes, with their answers, for the tests.
function Crisis.peek(): { Live }
	return live
end
function Crisis.isRunning(): boolean
	return rules ~= nil
end
function Crisis.force(kind: string, level: number): Live?
	return strike(level, kind)
end

-- BUILDING -------------------------------------------------------------------

local STEEL = Color3.fromRGB(58, 65, 76)
local DARK = Color3.fromRGB(20, 23, 28)
local BLACK = Color3.fromRGB(5, 7, 10)

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A wall console. `base` stands on the floor and looks into the room (-Z).
local function wallConsole(parent: Instance, name: string, base: CFrame): CFrame
	local model = Instance.new("Model")
	model.Name = name
	part(model, "Cabinet", Vector3.new(5.4, 7.6, 0.8), base * CFrame.new(0, 3.8, 0.4), STEEL)
	part(model, "Face", Vector3.new(4.8, 3, 0.2), base * CFrame.new(0, 5.6, -0.05), BLACK)
	if Props.place("WallConsole", model, base * CFrame.new(0, 0, 0.8)) then
		(model :: any).Cabinet.Transparency = 1
		model.Parent = parent
		return base * CFrame.new(0, 5.6, -0.2)
	end
	part(model, "Shelf", Vector3.new(5, 0.35, 1.5), base * CFrame.new(0, 3.5, -0.6) * CFrame.Angles(math.rad(12), 0, 0), DARK)
	for _, x in { -2.45, 2.45 } do
		part(model, "Pipe", Vector3.new(0.35, 5, 0.35), base * CFrame.new(x, 10, 0.4), DARK)
	end
	for row = 0, 2 do
		part(model, "Vent", Vector3.new(4.2, 0.18, 0.1), base * CFrame.new(0, 1 + row * 0.5, -0.03), DARK)
	end
	model.Parent = parent
	return base * CFrame.new(0, 5.6, -0.2)
end

function Crisis.build(room: Model, newRound: Instance)
	round = newRound
	local folder = Instance.new("Folder")
	folder.Name = "Consoles"
	folder.Parent = room

	local function add(name: string, spot: CFrame)
		-- An unseen marker at each console. The client hangs its alarm on it.
		local marker = part(folder, name, Vector3.new(0.4, 0.4, 0.4), spot, BLACK)
		marker.Transparency = 1
		marker.CanCollide = false
		marker.CanQuery = false
		marker.CanTouch = false
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "CrisisPrompt"
		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt.MaxActivationDistance = 11
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0
		prompt.Enabled = false
		prompt.Parent = marker
		table.insert(sites, { name = name, part = marker, prompt = prompt })
	end
	for _, info in Config.Stations do
		local base = CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)
		if info.name == "WATER" then
			-- Fought where the pumps are, not at the desk that reads them.
			add("WATER", wallConsole(folder, "WATERConsole", WaterRoom.CONSOLE))
		else
			add(info.name, base * CFrame.new(0, 4.4, 1.4))
		end
	end
	local function wall(name: string, x: number, z: number, turn: number)
		add(name, wallConsole(folder, name .. "Console", CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(turn), 0)))
	end
	-- Turned so that -Z looks into the room.
	wall("COOLANT", -40.6, -4, -90)
	wall("FUSES", 40.6, 14, 90)
	wall("RELAY", 40.6, -4, 90)
	wall("AIR", -27, 32.6, 0)
	wall("DOORS", 27, 32.6, 0)

	local remote = Instance.new("RemoteEvent")
	remote.Name = "RequestCrisis"
	remote.Parent = round
	remote.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player)
		lastSlip[player] = nil
		for _, item in live do
			if item.users[player] then
				item.users[player] = nil
				publish()
			end
		end
	end)
	round:SetAttribute("Blackout", 0)
	round:SetAttribute("Heat", 0)
	round:SetAttribute("Blind", 0)
	round:SetAttribute("Dumped", "")
	round:SetAttribute("NextTarget", "")
	shareOwned()
	round:SetAttribute("Struck", "")
	-- In Studio, setting Strike on Workspace to a kind starts that one now, and
	-- "Hold" stops new ones from coming by themselves.
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("Strike"):Connect(function()
			local kind = Workspace:GetAttribute("Strike")
			if kind == "Hold" then
				isHeldForTest = true
				table.clear(live)
				publish()
				setPrompts()
			elseif type(kind) == "string" and KINDS[kind] then
				strike(Workspace:GetAttribute("StrikeLevel") or 1, kind, 60)
			end
		end)
	end
	publish()
end

return Crisis
