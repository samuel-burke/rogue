--!strict
-- The alarms. The hunt (server/Hunt.luau) says which console is hit, with what and
-- for how long; this side raises it, keeps its clock and decides what counts. Each
-- alarm is fought with a mini game at its console (client/CrisisHud.luau).
--
-- Shared on the round folder:
--   Crises   JSON list of what is live now (see `publish`)
--   Struck   what the last failure did: { kind, site, at }
--   Owned    JSON list of the systems EON holds
--   Scarred  JSON list of the systems that are weak: they had to be won back. Weak
--            until a new game. Their alarms have less time
-- A game for two with rules of its own (shared/Cyber, see DUO_RULES) keeps its
-- picture in "Duo" on the marker of its first console (see `shareDuo`), so the
-- list stays still. "Call1" and "Call2" beside it are the last word each side sent
-- with a callout button (shared/Callouts.luau): { id, n, word }.
--
-- POWER, WATER, FOOD, AVIATION and SILOS are systems. Lost once, a system is
-- EON's, and its console offers the same game without a clock until somebody has
-- taken it back.
--
-- With Config.BiggerBase on, the consoles stand on three levels where Base says,
-- and each clock has the run to the console in it.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Base = require(ReplicatedStorage.Shared.Base)
local Callouts = require(ReplicatedStorage.Shared.Callouts)
local Config = require(ReplicatedStorage.Shared.Config)
local AbortDuo = require(ReplicatedStorage.Shared.Cyber.AbortDuo)
local IsolateDuo = require(ReplicatedStorage.Shared.Cyber.IsolateDuo)
local RadarDuo = require(ReplicatedStorage.Shared.Cyber.RadarDuo)
local RelayDuo = require(ReplicatedStorage.Shared.Cyber.RelayDuo)
local ValvesDuo = require(ReplicatedStorage.Shared.Cyber.ValvesDuo)
local Props = require(script.Parent.Props)
local Ranks = require(script.Parent.Ranks)
local Upgrades = require(script.Parent.Upgrades)
local WaterRoom = require(script.Parent.WaterRoom)

local USE_DISTANCE = 13
local SLIP_SECONDS = 2
-- A missile at an airliner, or a drone that comes down on the base, is worse.
local SLIPS: { [string]: number } = { Radar = 4 }
local HOLD_SECONDS = 3 -- both keys together
local HOLD_LAPSE = 0.7 -- a key counts as let go after this long unheard
local QUICKEST = 1 -- nobody finishes a mini game faster than this
local OPEN_REST = 0.15 -- between two panels opened by one player
local PUBLISH_REST = 0.1 -- panels opened and closed are told together
local CLOCK_SECONDS = 4 -- more, with that upgrade
-- The bigger base.
local RUN_MOST = 7 -- seconds of running, added to a clock
local HALL_RUN = 1.5 -- a run inside the hall, which the hunt's seconds already have

local KINDS: { [string]: { title: string } } = {
	Breakers = { title = "OVERLOAD" },
	Valves = { title = "PRESSURE" },
	Lockout = { title = "REMOTE LAUNCH" },
	Radar = { title = "HIDDEN DRONES" },
	Firewall = { title = "BROKEN LINE" },
	Isolate = { title = "WORM" },
	Manifest = { title = "TAMPERED FOOD" },
	Pressure = { title = "COOLANT SURGE" },
	Abort = { title = "LAUNCH" }, -- at the core, while the missiles count (Silo.luau)
	-- These need two people.
	Keys = { title = "TWO KEYS" },
	RadarTwo = { title = "HIDDEN DRONES" }, -- one spots, one fires
	IsolateTwo = { title = "WORM" }, -- half the network each
	ValvesTwo = { title = "PRESSURE" }, -- each has the other's gauge
	RelayTwo = { title = "BROKEN LINE" }, -- every other piece each
	AbortTwo = { title = "LAUNCH" }, -- an arm each, at the core and at the silo desk
}
-- The game a system is won back with.
local SYSTEMS: { [string]: string } = { POWER = "Breakers", WATER = "Valves", SILOS = "Lockout", FOOD = "Manifest", AVIATION = "Radar" }
-- A system the crew had to win back never quite recovers: until a new game its
-- alarms have this share of the usual time.
local SCAR_CLOCK = 0.85
-- The two-person games with rules of their own.
type DuoRules = {
	new: (seed: number, level: number, clock: number) -> any,
	act: (game: any, side: number, action: string, extra: unknown, clock: number) -> boolean,
	step: (game: any, clock: number, isFirst: boolean, isSecond: boolean) -> boolean,
	share: (game: any) -> { [string]: any },
}
local DUO_RULES: { [string]: DuoRules } = {
	RadarTwo = RadarDuo :: any,
	IsolateTwo = IsolateDuo :: any,
	ValvesTwo = ValvesDuo :: any,
	RelayTwo = RelayDuo :: any,
	AbortTwo = AbortDuo :: any,
}
-- What the prompt says at the second console.
local PARTNER_TEXT: { [string]: string } = {
	RadarTwo = "Man the launcher",
	IsolateTwo = "Cut from this side",
	ValvesTwo = "Man the second valve",
	RelayTwo = "Take the other pieces",
	AbortTwo = "Take the second arm",
}

type Site = { name: string, area: Base.Place, part: BasePart, prompt: ProximityPrompt }
type Live = {
	id: number,
	kind: string,
	site: Site,
	partner: Site?, -- the other end of one for two
	level: number,
	seed: number,
	endsAt: number,
	seconds: number,
	way: number, -- of its seconds, those only for the run there
	quick: number, -- this share of the rest left counts as quick
	users: { [Player]: number }, -- when each opened it
	held: { [string]: number }, -- when each key was last heard from, by console
	turnedAt: number, -- when both keys went in, or 0
	holding: string, -- the consoles whose key is held now
	duo: any, -- a game from DUO_RULES, or nil
	calls: number, -- words sent with the callout buttons
	isRetake: boolean, -- no clock: EON has it, and the crew wants it back
}

export type Rules = {
	onFail: (kind: string, site: string) -> (),
	-- `left` is the share of its time that was left, `players` who beat it.
	onClear: (kind: string, players: { Player }, site: string, left: number) -> (),
	-- One for two, and there are not two any more. It costs nothing.
	onDrop: ((site: string) -> ())?,
	-- A system is the crew's again.
	onRetake: ((site: string, player: Player?) -> ())?,
}

local Crisis = {}

-- For Crisis.strikeAt, where there is nothing to trace and quick pays nothing.
Crisis.NEVER_QUICK = 2

local round: Instance
local random = Random.new()
local sites: { Site } = {}
local live: { Live } = {}
local rules: Rules? = nil
local nextId = 0
local lastSlip: { [Player]: number } = {}
local lastOpen: { [Player]: number } = {}
local lastCall: { [Player]: number } = {}
local isPublishDue = false
local owned: { [string]: boolean } = {}
local scars: { [string]: boolean } = {}
local isPromptAlone = false -- what the prompts were last written for
local clearedId = 0

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function isAlive(player: Player): boolean
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function ready(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if isAlive(player) then
			table.insert(list, player)
		end
	end
	return list
end

-- Standing there and able to use it. A body on the floor works nothing.
local function isAt(player: Player, site: Site): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil
		and isAlive(player)
		and root:IsA("BasePart")
		and (root.Position - site.part.Position).Magnitude <= USE_DISTANCE
end

-- Someone has this strike's panel open and stands at this end of it.
local function isManned(item: Live, site: Site?): boolean
	if site then
		for player in item.users do
			if isAt(player, site) then
				return true
			end
		end
	end
	return false
end

-- The picture of a two-person game, for both of its panels.
local function shareDuo(item: Live)
	if item.duo then
		local info = DUO_RULES[item.kind].share(item.duo)
		info.id = item.id
		item.site.part:SetAttribute("Duo", HttpService:JSONEncode(info))
	end
end

local function clearDuo(site: Site)
	for _, name in { "Duo", "Call1", "Call2" } do
		site.part:SetAttribute(name, nil)
	end
end

-- A word from one side to the other, for players without a voice. `extra` is the
-- word on the button they pressed. It is passed on only if it is in the list for
-- that console right now, so nothing else can be sent. In some games the list
-- changes: a word that is no longer true is dropped, never swapped for another.
local function call(item: Live, side: number, extra: unknown, player: Player)
	local clock = os.clock()
	if type(extra) ~= "string" or clock - (lastCall[player] or 0) < Callouts.REST then
		return
	end
	local rulesFor = DUO_RULES[item.kind]
	local words = Callouts.words(item.kind, side, if item.duo and rulesFor then rulesFor.share(item.duo) else nil)
	if not table.find(words, extra) then
		return
	end
	lastCall[player] = clock
	item.calls += 1
	item.site.part:SetAttribute("Call" .. side, HttpService:JSONEncode({ id = item.id, n = item.calls, word = extra }))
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
			quickAt = if item.isRetake then nil else item.endsAt - (item.seconds - item.way) * item.quick,
		}
		if item.kind == "Keys" then
			info.holding = item.holding
			info.turnedAt = item.turnedAt
			info.holdSeconds = HOLD_SECONDS
		end
		table.insert(list, info)
	end
	round:SetAttribute("Crises", HttpService:JSONEncode(list))
end

-- For what can wait a moment, so many at once are sent as one.
local function publishSoon()
	if isPublishDue then
		return
	end
	isPublishDue = true
	task.delay(PUBLISH_REST, function()
		isPublishDue = false
		publish()
	end)
end

local function setPrompts()
	local busy: { [Site]: Live } = {}
	for _, item in live do
		busy[item.site] = item
		if item.partner then
			busy[item.partner] = item
		end
	end
	isPromptAlone = #ready() <= 1
	for _, site in sites do
		local item = busy[site]
		site.prompt.Enabled = item ~= nil
		if item then
			site.prompt.ObjectText = site.name
			-- With one player left, either end of these games plays the whole of
			-- it, so the second one does not ask for a partner.
			local second = if isPromptAlone and DUO_RULES[item.kind] then nil else PARTNER_TEXT[item.kind]
			site.prompt.ActionText = if second and site == item.partner
				then second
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
	clearDuo(item.site)
	publish()
	setPrompts()
end

local function shareSet(name: string, set: { [string]: boolean })
	local list = {}
	for key in set do
		table.insert(list, key)
	end
	table.sort(list)
	round:SetAttribute(name, HttpService:JSONEncode(list))
end

local addStrike: (site: Site, kind: string, level: number, seconds: number, quick: number, isRetake: boolean, partner: Site?) -> Live

local function clear(item: Live, player: Player?)
	clearedId = item.id
	drop(item)
	if item.isRetake then
		owned[item.site.name] = nil
		-- It comes back, but not as it was. Told first, so that whoever hears
		-- it is free also knows it is weak.
		scars[item.site.name] = true
		shareSet("Scarred", scars)
		shareSet("Owned", owned)
	end
	local current = rules
	if not current then
		return
	end
	local players: { Player } = {}
	if item.partner and next(item.users) then
		-- It took both of them, so both are thanked.
		for user in item.users do
			table.insert(players, user)
		end
	elseif player then
		table.insert(players, player)
	end
	Ranks.cleared({
		kind = item.kind,
		player = player,
		users = item.users,
		left = if item.isRetake then math.huge else item.endsAt - now(),
		isRetake = item.isRetake,
	})
	if item.isRetake then
		if current.onRetake then
			current.onRetake(item.site.name, player)
		end
	else
		current.onClear(item.kind, players, item.site.name, math.clamp((item.endsAt - now()) / (item.seconds - item.way), 0, 1))
	end
end

-- EON has a system, and its console offers it back.
local function take(site: Site, level: number)
	owned[site.name] = true
	shareSet("Owned", owned)
	addStrike(site, SYSTEMS[site.name], level, 0, 0, true)
	publish()
	setPrompts()
end

local function fail(item: Live)
	drop(item)
	-- Never the missiles: Silo.luau says what becomes of those.
	if SYSTEMS[item.site.name] and item.site.name ~= "SILOS" then
		take(item.site, math.min(item.level, 2))
	end
	round:SetAttribute("Struck", HttpService:JSONEncode({ kind = item.kind, hits = "Shock", site = item.site.name, at = now() }))
	if rules then
		rules.onFail(item.kind, item.site.name)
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

-- Seconds until somebody can be there, or a different person at each end of a
-- game for two. Whoever is busy at another console counts only if there is
-- nobody else.
local function runTo(site: Site, partner: Site?): number
	local busy: { [Player]: boolean } = {}
	for _, item in live do
		for player in item.users do
			busy[player] = true
		end
	end
	local spots: { Vector3 }, free: { Vector3 } = {}, {}
	for _, player in ready() do
		local root = (player.Character :: Model):FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(spots, root.Position)
			if not busy[player] then
				table.insert(free, root.Position)
			end
		end
	end
	if #free >= (if partner then 2 else 1) then
		spots = free
	end
	local goal = Base.standAt(Base.Consoles[site.name])
	local second = if partner then Base.standAt(Base.Consoles[partner.name]) else nil
	local best = RUN_MOST
	for index, spot in spots do
		local run = Base.seconds(spot, goal)
		if second and run < best then
			local other = math.huge
			for otherIndex, otherSpot in spots do
				if otherIndex ~= index or #spots == 1 then
					other = math.min(other, Base.seconds(otherSpot, second))
				end
			end
			run = math.max(run, other)
		end
		best = math.min(best, run)
	end
	return best
end

function addStrike(site: Site, kind: string, level: number, seconds: number, quick: number, isRetake: boolean, partner: Site?): Live
	if scars[site.name] then
		seconds *= SCAR_CLOCK
	end
	if Upgrades.has("Clock") then
		seconds += CLOCK_SECONDS
	end
	-- The seconds were picked for one hall. Further away, the rest of the run comes
	-- on top, and a quick win stays as hard as it was.
	local way = if Config.BiggerBase and not isRetake then math.max(0, runTo(site, partner) - HALL_RUN) else 0
	nextId += 1
	local item: Live = {
		id = nextId,
		kind = kind,
		site = site,
		partner = partner,
		level = level,
		seed = random:NextInteger(1, 2 ^ 30),
		endsAt = if isRetake then 0 else now() + seconds + way,
		seconds = seconds + way,
		way = way,
		quick = quick,
		users = {},
		held = {},
		turnedAt = 0,
		holding = "",
		duo = nil,
		calls = 0,
		isRetake = isRetake,
	}
	table.insert(live, item)
	return item
end

local function isForTwo(kind: string): boolean
	return kind == "Keys" or DUO_RULES[kind] ~= nil
end

-- The other end of a strike for two: the keys as far apart as it gets, the rest
-- anywhere out of reach of each other. In the bigger base never in one room.
local function partnerFor(site: Site, kind: string, free: { Site }): Site?
	if kind == "AbortTwo" then
		-- The missiles have a desk of their own.
		for _, other in free do
			if other.name == "SILOS" then
				return other
			end
		end
	end
	local far: Site?, best = nil, USE_DISTANCE * 2
	for _, other in free do
		local distance = (other.part.Position - site.part.Position).Magnitude
		local isApart = not Config.BiggerBase or other.area ~= site.area
		if other ~= site and other.name ~= "SERVERS" and isApart and distance > best then
			far, best = other, distance
			if kind ~= "Keys" then
				break -- `free` is shuffled
			end
		end
	end
	return far
end

local function find(id: unknown): Live?
	for _, item in live do
		if item.id == id then
			return item
		end
	end
	return nil
end

-- After anything happened in a game from DUO_RULES: what it cost, whether it is
-- won, and the new picture.
local function settleDuo(item: Live, isChanged: boolean, player: Player?)
	local game_ = item.duo
	if game_.cost > 0 then
		item.endsAt -= game_.cost
		game_.cost = 0
		publish()
	end
	if game_.isWon then
		clear(item, player)
	elseif isChanged then
		shareDuo(item)
	end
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
			publishSoon()
		end
		return
	elseif not atSite and not atPartner then
		return
	end

	if action == "Open" then
		local clock = os.clock()
		if not item.users[player] and clock - (lastOpen[player] or 0) >= OPEN_REST then
			lastOpen[player] = clock
			item.users[player] = clock
			publishSoon()
		end
		return
	end
	local opened = item.users[player]
	if not opened then
		return
	end

	if action == "Slip" then
		if item.isRetake or item.partner then
			return
		end
		if os.clock() - (lastSlip[player] or 0) > 0.3 then
			lastSlip[player] = os.clock()
			item.endsAt -= SLIPS[item.kind] or SLIP_SECONDS
			publish()
		end
	elseif action == "Win" then
		if item.partner or os.clock() - opened < QUICKEST then
			return
		end
		clear(item, player)
	elseif action == "Call" and item.partner then
		call(item, if atSite then 1 else 2, extra, player)
	elseif item.duo then
		settleDuo(item, DUO_RULES[item.kind].act(item.duo, if atSite then 1 else 2, action, extra, now()), player)
	elseif action == "Hold" and item.kind == "Keys" then
		local site = if atSite then item.site else item.partner
		if site then
			item.held[site.name] = os.clock()
		end
	end
end

-- Call often while there can be alarms.
function Crisis.step()
	local current = rules
	if not current then
		return
	end
	local crew = #ready()
	local isAlone = crew <= 1
	if isAlone ~= isPromptAlone then
		setPrompts()
	end
	for _, item in table.clone(live) do
		-- Their own screen closes the panel when they die. This is for when that
		-- word never gets here.
		for player in table.clone(item.users) do
			if not isAlive(player) then
				item.users[player] = nil
				publishSoon()
			end
		end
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
			-- Somebody has left the game. Nobody can be in two places.
			if #Players:GetPlayers() < 2 then
				drop(item)
				if current.onDrop then
					current.onDrop(item.site.name)
				end
				continue
			end
		elseif item.duo then
			local isChanged = DUO_RULES[item.kind].step(item.duo, now(), isManned(item, item.site), isManned(item, item.partner))
			settleDuo(item, isChanged, nil)
		end
		-- Won a moment ago.
		if not table.find(live, item) then
			continue
		end
		if not item.isRetake and now() >= item.endsAt then
			fail(item)
		end
	end
end

-- From now on there can be alarms. `held` are the systems EON has already.
function Crisis.start(new: Rules, held: { string }?)
	rules = new
	for _, name in held or {} do
		for _, site in freeSites() do
			if site.name == name and SYSTEMS[name] then
				take(site, 1)
			end
		end
	end
end

-- While the missiles count down no clock is held for anybody.
local isFirm = false
function Crisis.setFirm(is: boolean)
	isFirm = is
end

-- Holds everything for a while: every clock.
function Crisis.stall(seconds: number)
	if isFirm then
		return
	end
	for _, item in live do
		if not item.isRetake then
			item.endsAt += seconds
		end
	end
	publish()
end

-- One alarm of this kind at this console. Nil if it is busy, or if it takes two
-- and there is nowhere for the second. `quick` is the share of its time left that
-- counts as quick.
function Crisis.strikeAt(siteName: string, kind: string, level: number, seconds: number, quick: number): number?
	local free = freeSites()
	for _, site in free do
		if site.name == siteName then
			local partner = nil
			if isForTwo(kind) then
				partner = partnerFor(site, kind, free)
				if not partner then
					return nil
				end
			end
			local item = addStrike(site, kind, level, seconds, quick, false, partner)
			if DUO_RULES[kind] then
				item.duo = DUO_RULES[kind].new(item.seed, level, now())
			end
			shareDuo(item)
			publish()
			setPrompts()
			return item.id
		end
	end
	return nil
end

-- These alarms are over, and nobody has won or lost them.
function Crisis.release(sites: { string })
	for index = #live, 1, -1 do
		local item = live[index]
		if item and not item.isRetake and table.find(sites, item.site.name) then
			drop(item)
		end
	end
end

function Crisis.count(): number
	local count = 0
	for _, item in live do
		count += if item.isRetake then 0 else 1
	end
	return count
end

-- When the alarm at this console runs out, or nil.
function Crisis.endsAt(siteName: string): number?
	for _, item in live do
		if item.site.name == siteName and not item.isRetake then
			return item.endsAt
		end
	end
	return nil
end

function Crisis.wasCleared(id: number): boolean
	return clearedId == id
end

function Crisis.isLive(id: number): boolean
	return find(id) ~= nil
end

function Crisis.isRunning(): boolean
	return rules ~= nil
end

function Crisis.stop()
	rules = nil
	for _, item in live do
		clearDuo(item.site)
	end
	table.clear(live)
	table.clear(owned)
	shareSet("Owned", owned)
	publish()
	setPrompts()
end

-- A new game makes the base whole again.
function Crisis.heal()
	table.clear(scars)
	shareSet("Scarred", scars)
end

-- In Studio: the live alarms, with their answers, for the tests.
function Crisis.peek(): { Live }
	return live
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

-- A desk like the hall's (Room.luau's buildStation), with screens low enough to
-- see out over. `base` stands on the floor, and the player at +Z.
local function lowDesk(parent: Instance, name: string, base: CFrame, color: Color3)
	local model = Instance.new("Model")
	model.Name = name
	part(model, "Desk", Vector3.new(11.6, 2.8, 3.6), base * CFrame.new(0, 1.4, 0), STEEL)
	part(model, "Top", Vector3.new(11.9, 0.2, 4), base * CFrame.new(0, 2.9, 0), DARK)
	part(model, "Keys", Vector3.new(3.4, 0.14, 1), base * CFrame.new(0, 3.05, 0.9), BLACK)
	for _, info in { { "LeftScreen", -4, 0.35, 3.2 }, { "LogScreen", 0, 0, 4.4 }, { "RightScreen", 4, -0.35, 3.2 } } :: { { any } } do
		local at = base * CFrame.new(info[2], 3.85, if info[2] == 0 then -1.1 else -0.6) * CFrame.Angles(0, info[3], 0)
		part(model, info[1], Vector3.new(info[4], 1.5, 0.2), at * CFrame.Angles(math.rad(-14), 0, 0), BLACK)
		part(model, "Foot", Vector3.new(1.2, 0.3, 0.5), at * CFrame.new(0, -0.8, -0.1), DARK)
	end
	local lamp = part(model, "Lamp", Vector3.new(11.6, 0.15, 0.1), base * CFrame.new(0, 2.6, 1.85), color)
	lamp.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Range = 12
	light.Brightness = 0.8
	light.Color = color
	light.Shadows = true -- or it lights the hall below
	light.Parent = lamp
	model.Parent = parent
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
		table.insert(sites, { name = name, area = Base.Consoles[name].area, part = marker, prompt = prompt })
	end
	-- In the bigger base the desks in the hall are only read. SILOS is the one
	-- that is still fought at its desk.
	local function place(name: string, color: Color3)
		local console = Base.Consoles[name]
		if console.kind == "Wall" then
			wallConsole(folder, name .. "Console", console.base)
		elseif console.area ~= "COMMAND" then
			lowDesk(folder, name .. "Console", console.base, color)
		end
		add(name, Base.markerOf(console))
	end
	for _, info in Config.Stations do
		if Config.BiggerBase then
			place(info.name, info.color)
			continue
		end
		local base = CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)
		if info.name == "WATER" then
			-- Fought where the pumps are, not at the desk that reads them.
			add("WATER", wallConsole(folder, "WATERConsole", WaterRoom.CONSOLE))
		else
			add(info.name, base * CFrame.new(0, 4.4, 1.4))
		end
	end
	local function wall(name: string, x: number, z: number, turn: number)
		if Config.BiggerBase then
			place(name, STEEL)
			return
		end
		add(name, wallConsole(folder, name .. "Console", CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(turn), 0)))
	end
	-- Turned so that -Z looks into the room.
	wall("COOLANT", -40.6, -4, -90)
	wall("FUSES", 40.6, 14, 90)
	wall("RELAY", 40.6, -4, 90)
	wall("AIR", -27, 32.6, 0)
	wall("DOORS", 27, 32.6, 0)
	-- The core has its own screen and cabinet already (Room.luau, LastNight.luau).
	if Config.BiggerBase then
		add("SERVERS", Base.markerOf(Base.Consoles.SERVERS))
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = "RequestCrisis"
	remote.Parent = round
	remote.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player)
		lastSlip[player] = nil
		lastOpen[player] = nil
		lastCall[player] = nil
		for _, item in live do
			if item.users[player] then
				item.users[player] = nil
				publish()
			end
		end
	end)
	round:SetAttribute("Struck", "")
	shareSet("Scarred", scars)
	shareSet("Owned", owned)
	-- In Studio, setting Strike on Workspace to a kind starts that one now, and "None"
	-- takes away what is there.
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("Strike"):Connect(function()
			local kind = Workspace:GetAttribute("Strike")
			if kind == "None" then
				for _, item in live do
					clearDuo(item.site)
				end
				table.clear(live)
				publish()
				setPrompts()
			elseif type(kind) == "string" and KINDS[kind] then
				local wanted: string? = nil
				for name, own in SYSTEMS do
					wanted = if own == kind then name else wanted
				end
				wanted = if kind == "Abort" or kind == "AbortTwo" or kind == "Isolate" then "SERVERS" else wanted
				for _, site in freeSites() do
					if (not wanted and site.name ~= "SERVERS") or site.name == wanted then
						Crisis.strikeAt(site.name, kind, Workspace:GetAttribute("StrikeLevel") or 1, 90, 0.5)
						return
					end
				end
			end
		end)
	end
	publish()
end

return Crisis
