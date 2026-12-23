--!strict
-- EON hits several parts of the base at once. Each strike has a short clock and
-- is fought with a mini game at its console (client/CrisisHud.luau). This side
-- picks what is hit, keeps the clocks and decides what counts.
--
-- Shared on the round folder:
--   Crises   JSON list of what is live now (see `publish`)
--   Struck   what the last failure did: { kind, site, at }
--   Blackout server time until which the lights are out

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Disarm = require(script.Parent.Disarm)
local Robots = require(script.Parent.Robots)

local USE_DISTANCE = 13
local SLIP_SECONDS = 2
local WRONG_CUT_SECONDS = 12
local HOLD_SECONDS = 3 -- both keys together
local HOLD_LAPSE = 0.7 -- a key counts as let go after this long unheard
local BLACKOUT_SECONDS = 14
-- Nobody finishes a mini game faster than this.
local QUICKEST = 2.5

type Kind = { title: string, seconds: number, hits: "Dark" | "Robots" | "Shock" }
local KINDS: { [string]: Kind } = {
	Splice = { title = "WIRES CUT", seconds = 34, hits = "Dark" },
	Pressure = { title = "COOLANT SURGE", seconds = 40, hits = "Shock" },
	Firewall = { title = "BREACH", seconds = 36, hits = "Robots" },
	Router = { title = "POWER LOSS", seconds = 40, hits = "Dark" },
	Signal = { title = "SIGNAL HIJACK", seconds = 38, hits = "Robots" },
	Override = { title = "OVERRIDE", seconds = 42, hits = "Shock" },
	Reboot = { title = "SYSTEM CRASH", seconds = 32, hits = "Dark" },
	Decrypt = { title = "CODE LOCK", seconds = 38, hits = "Robots" },
	-- These need two people.
	Keys = { title = "TWO KEYS", seconds = 36, hits = "Shock" },
	Disarm = { title = "DEVICE FOUND", seconds = 70, hits = "Shock" },
}
local SOLO = { "Splice", "Pressure", "Firewall", "Router", "Signal", "Override", "Reboot", "Decrypt" }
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
}

export type Rules = {
	level: number, -- 1 to 5
	gap: number, -- seconds between strikes
	atOnce: number,
	onFail: (kind: string) -> (),
	onClear: (kind: string, player: Player?) -> (),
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
local robotsOut = false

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
		and player:GetAttribute("RobotHeld") == nil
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

local function clear(item: Live, player: Player?)
	drop(item)
	if rules then
		rules.onClear(item.kind, player)
	end
end

local function fail(item: Live)
	drop(item)
	local hits = KINDS[item.kind].hits
	if hits == "Dark" then
		round:SetAttribute("Blackout", now() + BLACKOUT_SECONDS)
	elseif hits == "Robots" and not robotsOut then
		robotsOut = true
		Robots.wake(1)
	end
	round:SetAttribute("Struck", HttpService:JSONEncode({ kind = item.kind, hits = hits, site = item.site.name, at = now() }))
	if rules then
		rules.onFail(item.kind)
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

local function strike(level: number, kind: string?, extra: number?): Live?
	local free = freeSites()
	local crew = #ready()
	if #free == 0 then
		return nil
	end
	if not kind then
		-- Every so often one that takes two, if there are two.
		if crew >= 2 and not lastTeam and #free >= 2 and random:NextNumber() < 0.4 then
			kind = TEAM[random:NextInteger(1, #TEAM)]
			lastTeam = true
		else
			lastTeam = false
			if #bag == 0 then
				bag = table.clone(SOLO)
				random:Shuffle(bag)
			end
			kind = table.remove(bag) :: string
		end
	end
	local chosen = kind :: string
	local seconds = KINDS[chosen].seconds * (1.12 - 0.06 * level) + (extra or 0)
	-- One person has everything to run to.
	if crew <= 1 then
		seconds += 8
	end
	nextId += 1
	local item: Live = {
		id = nextId,
		kind = chosen,
		site = free[1],
		partner = nil,
		level = level,
		seed = random:NextInteger(1, 2 ^ 30),
		endsAt = now() + seconds,
		seconds = seconds,
		users = {},
		held = {},
		turnedAt = 0,
		holding = "",
		puzzle = nil,
		cut = {},
	}
	if chosen == "Keys" or chosen == "Disarm" then
		-- The other half is as far away as it gets.
		local far, best = free[2], 0
		for index = 2, #free do
			local distance = (free[index].part.Position - free[1].part.Position).Magnitude
			if distance > best then
				far, best = free[index], distance
			end
		end
		item.partner = far
		if chosen == "Disarm" then
			item.puzzle = Disarm.new(random, level)
		end
	end
	table.insert(live, item)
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

	if action == "Slip" then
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
		if now() >= item.endsAt then
			fail(item)
		end
	end
	if current.gap < math.huge and now() >= nextAt and #live < current.atOnce then
		strike(current.level)
		nextAt = now() + current.gap * (0.8 + 0.4 * random:NextNumber())
	end
end

-- EON starts hitting the base. The first strike comes after `first` seconds.
function Crisis.start(new: Rules, first: number)
	rules = new
	nextAt = now() + first
end

function Crisis.setPace(level: number, gap: number, atOnce: number)
	local current = rules
	if current then
		current.level, current.gap, current.atOnce = level, gap, atOnce
	end
end

-- One strike for everybody, all at the same moment.
function Crisis.surge(level: number, count: number, extra: number)
	for _ = 1, count do
		local kind = SOLO[random:NextInteger(1, #SOLO)]
		strike(level, kind, extra)
	end
end

-- When the last of the live strikes runs out.
function Crisis.lastEnd(): number
	local last = now()
	for _, item in live do
		last = math.max(last, item.endsAt)
	end
	return last
end

function Crisis.count(): number
	return #live
end

function Crisis.stop()
	rules = nil
	table.clear(live)
	if robotsOut then
		robotsOut = false
		Robots.sleep()
	end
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
		add(info.name, base * CFrame.new(0, 4.4, 1.4))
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
	round:SetAttribute("Struck", "")
	publish()
end

return Crisis
