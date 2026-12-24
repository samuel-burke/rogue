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
--   Ration, Grounded   the same for FOOD and AVIATION given up: mistakes cost
--            more, and nobody is told where EON goes next
--   Owned    JSON list of the systems EON holds
--   NextTarget  the console it goes for next
--   LaterTarget the one after that, for a crew that won Dead air (`foresee`)
--   Fronts   JSON list of the areas it goes for now (shared/Base.luau). Empty
--            outside a fight, and always while Config.BiggerBase is off
--   Scarred  JSON list of the systems that are weak: won back, or still held
--            when a round ended. Weak until a new game. Its strikes have less time.
-- A two-person game that moves (Faces, Pump, Shaft, and the ones with rules of
-- their own in shared/Cyber, see DUO_RULES) keeps its picture in "Duo" on the
-- marker of its first console (see `shareDuo`), so the list stays still. "Call1"
-- and "Call2" beside it are the last word each side sent with a callout button
-- (shared/Callouts.luau): { id, n, word }.
--
-- POWER, WATER and SILOS are systems, and FOOD and AVIATION too when
-- Config.FiveSystems is on. Each is fought in its own way, can be given up
-- quickly at a price ("Dump"), and is EON's once lost, until the crew takes it
-- back. What EON holds, it uses.
--
-- With Config.BiggerBase on, the consoles stand on three levels where Base says.
-- EON then goes for a few areas at a time, keeps to a few things in a room, and
-- each clock has the run to the console in it. All of that is under WHERE EON IS.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Base = require(ReplicatedStorage.Shared.Base)
local Callouts = require(ReplicatedStorage.Shared.Callouts)
local Config = require(ReplicatedStorage.Shared.Config)
local BackupDuo = require(ReplicatedStorage.Shared.Cyber.BackupDuo)
local DecryptDuo = require(ReplicatedStorage.Shared.Cyber.DecryptDuo)
local IsolateDuo = require(ReplicatedStorage.Shared.Cyber.IsolateDuo)
local OverrideDuo = require(ReplicatedStorage.Shared.Cyber.OverrideDuo)
local RadarDuo = require(ReplicatedStorage.Shared.Cyber.RadarDuo)
local ValvesDuo = require(ReplicatedStorage.Shared.Cyber.ValvesDuo)
local Disarm = require(script.Parent.Disarm)
local Hazards = require(script.Parent.Hazards)
local Props = require(script.Parent.Props)
local Ranks = require(script.Parent.Ranks)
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
local QUICKEST_SHORT = 1 -- on a hunting day the games are short
local OPEN_REST = 0.15 -- between two panels opened by one player
local PUBLISH_REST = 0.1 -- panels opened and closed are told together
-- The bomb with a face.
local WRONG_PAD_SECONDS = 8
local WRONG_PADS = 3 -- the last one sets it off
local PAD_REST = 0.5
-- The hand pump: a beam with a player at each end.
local SWING_SECONDS = 0.35 -- pull before it has swung over and it jams
local RETURN_SECONDS = 1.1 -- an end with nobody at it comes down by itself
local LEAK_AFTER, LEAK_GAP = 1.6, 0.6
local JAM_STROKES, JAM_SECONDS = 3, 2
local PUMP_ALONE = 10 -- strokes, for a crew of one
-- The rod: one steers it blind, the other sees the shaft and lets it down.
local STEER_SPEED = 0.25 -- shaft widths a second. Faster, and a shout comes too late to stop it
local STEER_LAPSE, FEED_LAPSE = 0.6, 0.45
local FALL_SPEED = 0.7 -- bends a second
local FALL_ALONE = 0.4
local KNOCK_SECONDS, KNOCK_BACK, KNOCK_REST = 4, 0.8, 0.9
-- From this many people on, most trouble takes two, and counts for two.
local BIG_CREW, BIGGER_CREW = 5, 6
local ALONE_SECONDS = 8 -- more on every clock, for a crew of one
-- The bigger base.
local RUN_MOST = 7 -- seconds of running, added to a clock
local HALL_RUN = 1.5 -- a run inside the hall, which a hunting day's seconds already have
local ALONE_RUN = 2 -- of a lone player's extra seconds, the part that was for running
local CREW_SETTLES = 8 -- longer than it takes to come back from a death
local FULL_REST = 1 -- before it tries again, when no area had room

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
	Manifest = { title = "TAMPERED FOOD", seconds = 40, hits = "Shock" },
	Radar = { title = "GHOST FLIGHTS", seconds = 38, hits = "Drones" },
	-- Cyber attacks, fought like a security desk would.
	Phish = { title = "PHISHING", seconds = 38, hits = "Drones" },
	Logs = { title = "STOLEN LOGIN", seconds = 40, hits = "Dark" },
	Isolate = { title = "WORM", seconds = 40, hits = "Drones" },
	Patch = { title = "ZERO DAY", seconds = 38, hits = "Shock" },
	Certs = { title = "FAKE CERTIFICATE", seconds = 38, hits = "Drones" },
	-- Phishing and certificates in one quick swipe game. They are no longer picked.
	Swipe = { title = "SPOOFED", seconds = 36, hits = "Drones" },
	Backup = { title = "RANSOMWARE", seconds = 40, hits = "Dark" },
	Flood = { title = "DDOS", seconds = 38, hits = "Shock" },
	-- These need two people.
	Keys = { title = "TWO KEYS", seconds = 36, hits = "Shock" },
	Disarm = { title = "DEVICE FOUND", seconds = 70, hits = "Shock" },
	Faces = { title = "BOMB", seconds = 36, hits = "Shock" },
	Pump = { title = "HAND PUMP", seconds = 32, hits = "Dark" },
	Shaft = { title = "ROD LOOSE", seconds = 36, hits = "Shock" },
	RadarTwo = { title = "GHOST FLIGHTS", seconds = 50, hits = "Drones" }, -- one spots, one fires
	IsolateTwo = { title = "WORM", seconds = 50, hits = "Drones" }, -- half the network each
	OverrideTwo = { title = "OVERRIDE", seconds = 54, hits = "Shock" }, -- one sees the keys, one presses them
	DecryptTwo = { title = "CODE LOCK", seconds = 50, hits = "Drones" }, -- each has the other's letters
	BackupTwo = { title = "RANSOMWARE", seconds = 54, hits = "Dark" }, -- one scans, one checks, both sign
	ValvesTwo = { title = "PRESSURE", seconds = 50, hits = "Shock" }, -- each has the other's gauge
}
local SOLO = {
	"Splice", "Pressure", "Firewall", "Router", "Signal", "Override", "Reboot", "Decrypt",
	"Swipe", "Logs", "Isolate", "Patch", "Backup", "Flood",
}
-- Which console is which system, and what giving it up quickly costs.
-- `duo` is the game it is fought with when there are two to fight it.
local SYSTEMS: { [string]: { kind: string, price: string, seconds: number, duo: string? } } = {
	POWER = { kind = "Breakers", price = "Blackout", seconds = 16 }, -- shed the load: no lights
	WATER = { kind = "Valves", duo = "ValvesTwo", price = "Heat", seconds = 16 }, -- shut the main: no cooling
	SILOS = { kind = "Lockout", price = "Blind", seconds = 18 }, -- cut the links: no telemetry
}
if Config.FiveSystems then
	SYSTEMS.FOOD = { kind = "Manifest", price = "Ration", seconds = 20 } -- short rations: shaky hands
	SYSTEMS.AVIATION = { kind = "Radar", duo = "RadarTwo", price = "Grounded", seconds = 20 } -- ground all flights: no warning
end
local SYSTEM_COUNT = 0
for _ in SYSTEMS do
	SYSTEM_COUNT += 1
end
-- The round is lost at this many held, never more than there are.
local LOSE_AT = math.min(Config.SystemsToLose, SYSTEM_COUNT)
local HEAT_DRAIN = 1 -- percent of the base a second
local HELD_DRAIN = 0.4 -- while EON holds the water
local GHOST_GAP = 11 -- while EON holds the silos
local GHOST_SECONDS = 14
local STOLEN_POWER = 0.8 -- how long clocks last while EON holds the power
local SPOILED_FOOD = 8 -- more off the base for each lost strike, while EON holds the food
local FLIGHT_GAP = 24 -- a swarm this often, while EON holds the skies
local RATION_SLIP = 3 -- on short rations a mistake costs this many times more
-- A system the crew had to win back never quite recovers: until a new game its
-- strikes have this share of the usual time.
local SCAR_CLOCK = 0.85
local TEAM = { "Keys", "Disarm", "Faces", "Pump", "Shaft", "IsolateTwo", "OverrideTwo", "DecryptTwo", "BackupTwo" }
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
	OverrideTwo = OverrideDuo :: any,
	DecryptTwo = DecryptDuo :: any,
	BackupTwo = BackupDuo :: any,
	ValvesTwo = ValvesDuo :: any,
}
-- What the prompt says at the second console.
local PARTNER_TEXT: { [string]: string } = {
	Disarm = "Read the page",
	Faces = "Open the book",
	Shaft = "Watch the shaft",
	RadarTwo = "Man the launcher",
	IsolateTwo = "Cut from this side",
	OverrideTwo = "Man the other pad",
	DecryptTwo = "Read them their letters",
	BackupTwo = "Open the vault",
	ValvesTwo = "Man the second valve",
}

type Site = { name: string, area: Base.Area, part: BasePart, prompt: ProximityPrompt }
type Pump = {
	up: number, -- whose end is up: 1 at the first console, 2 at the second
	at: number,
	leakAt: number,
	strokes: number,
	need: number,
	full: number,
	jams: number,
	jammedAt: number,
}
type Shaft = {
	track: { number }, -- where the middle of the shaft is at each bend, 0 to 1
	half: number,
	x: number,
	depth: number, -- in bends
	steer: number,
	steerAt: number,
	feedAt: number,
	stuckUntil: number,
	steppedAt: number,
	knocks: number,
	side: number, -- of the last knock: -1 left, 1 right
	isFalling: boolean,
}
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
	faces: Disarm.Faces?,
	pump: Pump?,
	shaft: Shaft?,
	duo: any, -- a game from DUO_RULES, or nil
	calls: number, -- words sent with the callout buttons
	cut: { number },
	isRetake: boolean, -- no clock: EON has it, and the crew wants it back
	isGhost: boolean, -- a false alarm made by EON
	quick: number?, -- on a hunting day: this share left counts as quick
	way: number?, -- and of its seconds, those only for the run there
	isFinal: boolean, -- EON was found: this shuts it out, and cannot be dumped
}

export type Rules = {
	level: number, -- 1 to 5
	gap: number, -- seconds between strikes
	atOnce: number,
	onFail: (kind: string, site: string) -> (),
	-- `left` is the share of its time that was left.
	onClear: (kind: string, player: Player?, site: string, left: number) -> (),
	onDrain: ((percent: number) -> ())?,
	onAllTaken: (() -> ())?,
	-- A hunting day (Hunt.luau): it names every strike itself, and a lost one is
	-- over with. Nothing is taken, nothing is dumped, nobody is ranked.
	isHunt: boolean?,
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
local teamBag: { string } = {}
local lastTeam = false
local lastSlip: { [Player]: number } = {}
local lastOpen: { [Player]: number } = {}
local lastCall: { [Player]: number } = {}
local isPublishDue = false
local isHeldForTest = false
local owned: { [string]: boolean } = {}
local nextSite: Site? = nil
local laterSite: Site? = nil -- the one after, once the crew has earned a look at it
local isForeseen = false
local ghostAt = 0
local flightAt = 0
local wasGrounded = false
local clearedId = 0
local drained = 0
local scars: { [string]: boolean } = {}
local isPromptAlone = false -- what the prompts were last written for
local fronts: { Base.Area } = {} -- where EON is now
local lastFronts: { Base.Area }? = nil -- kept from fight to fight, so it moves on
local frontPhase, frontCrew = 0, 0 -- what they were picked for
local crewSteadyAt = 0 -- when the crew last had the size they were picked for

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

local function trim(value: number): number
	return math.round(value * 1000) / 1000
end

-- The picture of a two-person game, for both of its panels.
local function shareDuo(item: Live)
	local faces, pump, shaft = item.faces, item.pump, item.shaft
	local info: { [string]: any }
	if faces then
		info = {
			page = faces.page,
			face = faces.page[faces.order[faces.at]].face,
			at = faces.at,
			done = faces.done,
			need = faces.need,
			wrong = faces.wrong,
			most = WRONG_PADS,
		}
	elseif pump then
		info = {
			up = pump.up,
			at = trim(pump.at), -- only to tell one swing from the next
			swing = SWING_SECONDS,
			strokes = pump.strokes,
			need = pump.need,
			jams = pump.jams,
			manned = { isManned(item, item.site), isManned(item, item.partner) },
		}
	elseif shaft then
		info = {
			track = shaft.track,
			half = shaft.half,
			x = trim(shaft.x),
			depth = trim(shaft.depth),
			knocks = shaft.knocks,
			side = shaft.side,
			falling = shaft.isFalling,
			watched = isManned(item, item.partner),
		}
	elseif item.duo then
		info = DUO_RULES[item.kind].share(item.duo)
	else
		return
	end
	info.id = item.id
	item.site.part:SetAttribute("Duo", HttpService:JSONEncode(info))
end

local function clearDuo(site: Site)
	for _, name in { "Duo", "Call1", "Call2" } do
		site.part:SetAttribute(name, nil)
	end
end

local function clearDuos()
	for _, site in sites do
		clearDuo(site)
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
			final = if item.isFinal then true else nil,
			ghost = if item.isGhost then true else nil,
			hunt = if item.quick then true else nil,
			quickAt = if item.quick then item.endsAt - (item.seconds - (item.way or 0)) * item.quick else nil,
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

local function shareOwned()
	local list = {}
	for name in owned do
		table.insert(list, name)
	end
	table.sort(list)
	round:SetAttribute("Owned", HttpService:JSONEncode(list))
end

local function shareScars()
	local list = {}
	for name in scars do
		table.insert(list, name)
	end
	table.sort(list)
	round:SetAttribute("Scarred", HttpService:JSONEncode(list))
end

-- The system this strike is on, if losing it loses the system.
local function systemOf(item: Live): { kind: string, price: string, seconds: number, duo: string? }?
	local system = SYSTEMS[item.site.name]
	return if system and (system.kind == item.kind or system.duo == item.kind) then system else nil
end

local addStrike: (site: Site, kind: string, level: number, extra: number, isRetake: boolean, isGhost: boolean, partner: Site?) -> Live

local function clear(item: Live, player: Player?)
	clearedId = item.id
	drop(item)
	if item.isRetake then
		owned[item.site.name] = nil
		-- It comes back, but not as it was. Told first, so that whoever hears
		-- it is free also knows it is weak.
		scars[item.site.name] = true
		shareScars()
		shareOwned()
	end
	if item.isGhost then
		return
	end
	local current = rules
	if not current then
		return
	end
	local left = if item.isRetake then 1 else math.clamp((item.endsAt - now()) / (item.seconds - (item.way or 0)), 0, 1)
	if item.partner and next(item.users) then
		-- It took both of them, so both are thanked.
		for user in item.users do
			current.onClear(item.kind, user, item.site.name, left)
		end
	else
		current.onClear(item.kind, player, item.site.name, left)
	end
	if current.isHunt then
		return
	end
	Ranks.cleared({
		kind = item.kind,
		player = player,
		users = item.users,
		left = if item.isRetake then math.huge else item.endsAt - now(),
		isRetake = item.isRetake,
	})
end

local function fail(item: Live)
	drop(item)
	if item.isGhost or item.isFinal then
		return
	end
	local before = rules
	if before and before.isHunt then
		round:SetAttribute("Struck", HttpService:JSONEncode({ kind = item.kind, hits = "Shock", site = item.site.name, at = now() }))
		before.onFail(item.kind, item.site.name)
		return
	end
	-- Spoiled stores: while EON holds the food, every loss hurts the base more.
	local isFoodHeld = owned.FOOD == true
	local system = systemOf(item)
	if system then
		owned[item.site.name] = true
		shareOwned()
		-- Taking it back is always one person's work.
		addStrike(item.site, system.kind, item.level, 0, true, false)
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
		current.onFail(item.kind, item.site.name)
		if isFoodHeld and current.onDrain then
			current.onDrain(SPOILED_FOOD)
		end
		local count = 0
		for _ in owned do
			count += 1
		end
		if count >= LOSE_AT and current.onAllTaken then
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

-- WHERE EON IS (only with Config.BiggerBase) ------------------------------------

local function shareFronts()
	round:SetAttribute("Fronts", HttpService:JSONEncode(fronts))
end

-- How much goes on in each area: strikes, false alarms, which look the same, and
-- accidents. What EON holds has no clock and does not count.
local function troubleIn(): { [Base.Area]: number }
	local trouble: { [Base.Area]: number } = {}
	local function add(area: Base.Area?)
		if area then
			trouble[area] = (trouble[area] or 0) + 1
		end
	end
	for _, item in live do
		if not item.isRetake then
			add(item.site.area)
			add(if item.partner then item.partner.area else nil)
		end
	end
	local ok, accidents = pcall(function()
		return HttpService:JSONDecode(round:GetAttribute("Hazards") :: string)
	end)
	if ok and type(accidents) == "table" then
		for _, item in accidents :: { any } do
			-- Drones outside are in no area.
			add(Base.areaOf(Vector3.new(item.x, item.y, item.z)))
		end
	end
	return trouble
end

-- The consoles EON may strike now, and every free one. `isForced` is for a
-- strike that has to happen: a full room will do, and then any room at all.
local function openSites(isForced: boolean): ({ Site }, { Site })
	local all = freeSites()
	if not Config.BiggerBase then
		return all, all
	end
	local open: { Site }, near: { Site } = {}, {}
	local trouble, crew = troubleIn(), #ready()
	for _, site in all do
		if table.find(fronts, site.area) then
			table.insert(near, site)
			if (trouble[site.area] or 0) < Base.mostIn(site.area, crew) then
				table.insert(open, site)
			end
		end
	end
	if #open > 0 or not isForced then
		return open, all
	end
	return if #near > 0 then near else all, all
end

-- How many more strikes fit at these consoles, all of them open.
local function roomAt(open: { Site }): number
	if not Config.BiggerBase then
		return #open
	end
	local trouble, crew = troubleIn(), #ready()
	local room = 0
	for _, site in open do
		if (trouble[site.area] or 0) < Base.mostIn(site.area, crew) then
			trouble[site.area] = (trouble[site.area] or 0) + 1
			room += 1
		end
	end
	return room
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

function addStrike(site: Site, kind: string, level: number, extra: number, isRetake: boolean, isGhost: boolean, partner: Site?): Live
	local seconds = KINDS[kind].seconds * (1.12 - 0.06 * level) + extra
	-- One person has everything to run to.
	local isAlone = #ready() <= 1
	if isAlone then
		seconds += ALONE_SECONDS
	end
	if Upgrades.has("Clock") then
		seconds += 6
	end
	if owned.POWER then
		seconds *= STOLEN_POWER
	end
	if scars[site.name] then
		seconds *= SCAR_CLOCK
	end
	-- Last, because nothing EON does makes the way shorter.
	if Config.BiggerBase and not isRetake then
		local run = runTo(site, partner)
		seconds += if isAlone then math.max(0, run - ALONE_RUN) else run
	end
	if isGhost then
		seconds = GHOST_SECONDS
	end
	nextId += 1
	local item: Live = {
		id = nextId,
		kind = kind,
		site = site,
		partner = partner,
		level = level,
		seed = random:NextInteger(1, 2 ^ 30),
		endsAt = if isRetake then 0 else now() + seconds,
		seconds = seconds,
		users = {},
		held = {},
		turnedAt = 0,
		holding = "",
		puzzle = nil,
		faces = nil,
		pump = nil,
		shaft = nil,
		duo = nil,
		calls = 0,
		cut = {},
		isRetake = isRetake,
		isGhost = isGhost,
		isFinal = false,
		quick = nil,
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

local function teamKind(): string
	if #teamBag == 0 then
		teamBag = table.clone(TEAM)
		random:Shuffle(teamBag)
	end
	return table.remove(teamBag) :: string
end

-- The other half of a two-person strike. The keys, the wires and their page are
-- as far apart as it gets. The rest are anywhere out of reach of each other.
-- In the bigger base the two are never in one room.
local function partnerFor(site: Site, kind: string, free: { Site }): Site?
	local far: Site?, best = nil, USE_DISTANCE * 2
	for _, other in free do
		local distance = (other.part.Position - site.part.Position).Magnitude
		local isApart = not Config.BiggerBase or other.area ~= site.area
		if other ~= site and isApart and distance > best then
			far, best = other, distance
			if kind ~= "Keys" and kind ~= "Disarm" then
				break -- `free` is shuffled
			end
		end
	end
	return far
end

local function newPump(level: number): Pump
	local full = 14 + level * 2
	return { up = 1, at = os.clock(), leakAt = 0, strokes = 0, need = full, full = full, jams = 0, jammedAt = 0 }
end

local function newShaft(level: number): Shaft
	local track = { 0.5, 0.5 }
	local bend = 0.12 + level * 0.02
	for index = 3, 8 do
		local last = track[index - 1]
		local side = if random:NextNumber() < 0.5 then -1 else 1
		local put = last + side * bend * random:NextNumber(0.6, 1)
		-- Back towards the middle before it runs out of room.
		if put < 0.24 or put > 0.76 then
			put = last - (put - last)
		end
		track[index] = trim(put)
	end
	return {
		track = track,
		half = 0.18 - level * 0.01,
		x = 0.5,
		depth = 0,
		steer = 0,
		steerAt = 0,
		feedAt = 0,
		stuckUntil = 0,
		steppedAt = os.clock(),
		knocks = 0,
		side = 0,
		isFalling = false,
	}
end

-- Tells everyone the console EON goes for next, unless the flights are grounded.
local function showTarget()
	local isGrounded = ((round:GetAttribute("Grounded") or 0) :: number) > now()
	round:SetAttribute("NextTarget", if nextSite and not isGrounded then nextSite.name else "")
	round:SetAttribute("LaterTarget", if laterSite and not isGrounded then laterSite.name else "")
end

-- The console EON goes for next. Players are shown it, so they can be there first.
local function aim()
	local free = openSites(false)
	if isForeseen then
		-- What was shown as the one after is next now, if it still can be.
		local kept = laterSite
		laterSite = nil
		if kept and table.find(free, kept) then
			nextSite = kept
		else
			nextSite = free[1]
		end
		for _, site in free do
			if site ~= nextSite then
				laterSite = site
				break
			end
		end
		showTarget()
		return
	end
	local pick: Site? = free[1]
	-- It wants the systems more than the rest. A big crew gets more of the
	-- others, because those can take two people.
	if random:NextNumber() < (if #ready() >= BIGGER_CREW then 0.3 else 0.55) then
		for _, site in free do
			if SYSTEMS[site.name] then
				pick = site
				break
			end
		end
	end
	nextSite = pick
	showTarget()
end

-- `kept` is how many consoles must stay free for the strikes that follow, so a
-- two-person one is only picked when there is room for both its halves.
-- `isForced` is for one that must happen: the last wave, the first easy console
-- of a game, and tests (see openSites).
local function strike(level: number, wanted: string?, extra: number?, kept: number?, isForced: boolean?): Live?
	local free, all = openSites(isForced == true)
	local site = free[1]
	if not site then
		return nil
	end
	if wanted then
		for name, system in SYSTEMS do
			if system.kind == wanted or system.duo == wanted then
				for _, other in all do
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
		local crew = #ready()
		local isBig = crew >= BIGGER_CREW
		local hasRoom = crew >= 2 and (if isForced then #all else roomAt(free)) - 2 >= (kept or 0)
		-- Every so often one that takes two, if there are two. Mostly, if there
		-- are many.
		if system then
			kind = if system.duo and hasRoom then system.duo else system.kind
		elseif hasRoom and (isBig or not lastTeam) and random:NextNumber() < (if isBig then 0.75 else 0.5) then
			kind = teamKind()
			lastTeam = true
		else
			kind = soloKind()
			lastTeam = false
		end
	end
	local chosen = kind :: string
	local partner: Site? = nil
	local own = SYSTEMS[site.name]
	local isSystemDuo = own ~= nil and own.duo == chosen
	if isSystemDuo or table.find(TEAM, chosen) then
		partner = partnerFor(site, chosen, free) or (if wanted then partnerFor(site, chosen, all) else nil)
		if not partner then
			chosen = if own and isSystemDuo then own.kind else soloKind()
		end
	end
	local item = addStrike(site, chosen, level, extra or 0, false, false, partner)
	if chosen == "Disarm" then
		item.puzzle = Disarm.new(random, level)
	elseif chosen == "Faces" then
		item.faces = Disarm.newFaces(random, level)
	elseif chosen == "Pump" then
		item.pump = newPump(level)
	elseif chosen == "Shaft" then
		item.shaft = newShaft(level)
	elseif DUO_RULES[chosen] then
		item.duo = DUO_RULES[chosen].new(item.seed, level, now())
	end
	shareDuo(item)
	publish()
	setPrompts()
	return item
end

local function pickFronts(phase: number, crew: number)
	frontPhase, frontCrew, crewSteadyAt = phase, crew, now()
	fronts = Base.pickAreas(crew, random, lastFronts)
	lastFronts = fronts
	shareFronts()
	-- It said it would go somewhere it has just left.
	if nextSite and not table.find(fronts, nextSite.area) then
		aim()
	end
end

-- EON moves on with each phase of a fight, and when there are more or fewer to
-- fight it. One who died is back in a moment: that moves nothing.
local function watchFronts(current: Rules)
	local crew = #ready()
	local phase = math.max(1, (round:GetAttribute("Phase") or 1) :: number)
	if #fronts == 0 then
		-- No strikes of its own, no fight: the first easy console of a game.
		if current.gap < math.huge then
			pickFronts(phase, crew)
		end
		return
	end
	if Base.areaCount(crew) == Base.areaCount(frontCrew) then
		crewSteadyAt = now()
	end
	local isSettled = now() - crewSteadyAt >= CREW_SETTLES
	if phase ~= frontPhase or isSettled then
		pickFronts(phase, if isSettled then crew else frontCrew)
	end
end

local function find(id: unknown): Live?
	for _, item in live do
		if item.id == id then
			return item
		end
	end
	return nil
end

-- THE TWO-PERSON GAMES THAT MOVE ----------------------------------------------

local function pressPad(item: Live, faces: Disarm.Faces, pad: unknown, player: Player)
	local clock = os.clock()
	if type(pad) ~= "number" or clock - faces.pressedAt < PAD_REST then
		return
	end
	faces.pressedAt = clock
	local isRight = faces.page[faces.order[faces.at]].pad == pad
	-- Right or wrong, a new face comes up, so trying every pad is no use.
	faces.at = faces.at % #faces.order + 1
	if isRight then
		faces.done += 1
		if faces.done >= faces.need then
			clear(item, player)
			return
		end
	else
		faces.wrong += 1
		if faces.wrong >= WRONG_PADS then
			fail(item)
			return
		end
		item.endsAt -= WRONG_PAD_SECONDS
	end
	shareDuo(item)
	publish()
end

local function pullPump(item: Live, pump: Pump, side: number, player: Player)
	-- Their end is already down.
	if pump.up ~= side then
		return
	end
	local clock = os.clock()
	-- Still shaking from the last jam: hammering at it does nothing more.
	if clock - pump.jammedAt < SWING_SECONDS then
		return
	end
	local isJam = clock - pump.at < SWING_SECONDS
	pump.at = clock
	if isJam then
		pump.jammedAt = clock
		pump.jams += 1
		pump.strokes = math.max(0, pump.strokes - JAM_STROKES)
		item.endsAt -= JAM_SECONDS
		publish()
	else
		pump.up = 3 - side
		pump.strokes += 1
		if pump.strokes >= pump.need then
			clear(item, player)
			return
		end
	end
	shareDuo(item)
end

local function stepPump(item: Live, pump: Pump, isAlone: boolean)
	pump.need = if isAlone then PUMP_ALONE else pump.full
	if pump.strokes >= pump.need then
		clear(item, nil)
		return
	end
	local clock = os.clock()
	local raised = if pump.up == 1 then item.site else item.partner
	local lowered = if pump.up == 1 then item.partner else item.site
	local rest = clock - pump.at
	if rest >= RETURN_SECONDS and not isManned(item, raised) and isManned(item, lowered) then
		-- One pair of hands. It works, at half the speed.
		pump.up = 3 - pump.up
		pump.at = clock
	elseif rest >= LEAK_AFTER and clock >= pump.leakAt then
		pump.leakAt = clock + LEAK_GAP
		pump.strokes = math.max(0, pump.strokes - 1)
	end
	shareDuo(item)
end

-- The middle of the shaft at a depth.
local function middleAt(track: { number }, depth: number): number
	local index = math.clamp(math.floor(depth), 0, #track - 2)
	local part = math.clamp(depth - index, 0, 1)
	return track[index + 1] + (track[index + 2] - track[index + 1]) * part
end

local function stepShaft(item: Live, shaft: Shaft)
	local clock = os.clock()
	local dt = math.min(clock - shaft.steppedAt, 0.3)
	shaft.steppedAt = clock
	shaft.isFalling = false
	if clock >= shaft.stuckUntil then
		if clock - shaft.steerAt < STEER_LAPSE then
			shaft.x = math.clamp(shaft.x + shaft.steer * STEER_SPEED * dt, 0, 1)
		end
		local speed = 0
		if isManned(item, item.partner) then
			speed = if clock - shaft.feedAt < FEED_LAPSE then FALL_SPEED else 0
		elseif isManned(item, item.site) then
			-- Nobody at the picture: it creeps down, and the one steering gets
			-- a poor picture (client/MiniGames/Shaft.luau).
			speed = FALL_ALONE
		end
		shaft.isFalling = speed > 0
		shaft.depth += speed * dt
		if shaft.depth >= #shaft.track - 1 then
			clear(item, nil)
			return
		end
		local off = shaft.x - middleAt(shaft.track, shaft.depth)
		if math.abs(off) > shaft.half then
			shaft.knocks += 1
			shaft.side = if off < 0 then -1 else 1
			shaft.depth = math.max(0, shaft.depth - KNOCK_BACK)
			shaft.x = middleAt(shaft.track, shaft.depth)
			shaft.stuckUntil = clock + KNOCK_REST
			shaft.isFalling = false
			item.endsAt -= KNOCK_SECONDS
			publish()
		end
	end
	shareDuo(item)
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

	if item.isGhost then
		-- Opening it was enough to see that nothing is wrong.
		return
	elseif action == "Dump" then
		local system = systemOf(item)
		if system and not item.isRetake and not item.isFinal then
			round:SetAttribute(system.price, now() + system.seconds)
			round:SetAttribute("Dumped", HttpService:JSONEncode({ site = item.site.name, at = now() }))
			showTarget()
			clear(item, player)
		end
	elseif action == "Slip" then
		if item.isRetake or item.partner then
			return
		end
		if os.clock() - (lastSlip[player] or 0) > 0.3 then
			lastSlip[player] = os.clock()
			local isRationed = ((round:GetAttribute("Ration") or 0) :: number) > now()
			item.endsAt -= SLIP_SECONDS * (if isRationed then RATION_SLIP else 1)
			publish()
		end
	elseif action == "Win" then
		if item.partner or os.clock() - opened < (if rules and rules.isHunt then QUICKEST_SHORT else QUICKEST) then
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
	elseif action == "Pad" and item.faces and atSite then
		pressPad(item, item.faces, extra, player)
	elseif action == "Pull" and item.pump then
		pullPump(item, item.pump, if atSite then 1 else 2, player)
	elseif action == "Steer" and item.shaft and atSite then
		-- The last test is for a number that is not one.
		if type(extra) == "number" and extra == extra then
			item.shaft.steer = math.clamp(extra, -1, 1)
			item.shaft.steerAt = os.clock()
		end
	elseif action == "Feed" and item.shaft and atPartner then
		item.shaft.feedAt = if extra == true then os.clock() else 0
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
	if Config.BiggerBase then
		watchFronts(current)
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
		local free = openSites(false)
		local site = free[1]
		-- Never in the way of a real one.
		if site and roomAt(free) > current.atOnce - Crisis.count() then
			addStrike(site, soloKind(), current.level, 0, false, true)
			publish()
			setPrompts()
		end
	end
	-- Whoever holds the skies sends drones in, though not in a lull or the last wave.
	if owned.AVIATION and clockNow >= flightAt and current.gap < math.huge and not isHeldForTest then
		flightAt = clockNow + FLIGHT_GAP
		Hazards.force("Drones")
	end
	-- The flights are back up: show the next target again.
	local isGrounded = ((round:GetAttribute("Grounded") or 0) :: number) > clockNow
	if isGrounded ~= wasGrounded then
		wasGrounded = isGrounded
		showTarget()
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
			-- Someone left. Nobody can be in two places.
			if crew < 2 then
				drop(item)
				continue
			end
		elseif item.faces then
			if isAlone and item.faces.need > 1 then
				item.faces.need = 1
				if item.faces.done >= 1 then
					clear(item, nil)
					continue
				end
				shareDuo(item)
			end
		elseif item.pump then
			stepPump(item, item.pump, isAlone)
		elseif item.shaft then
			stepShaft(item, item.shaft)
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
	-- In a big crew a strike for two counts as two, or there would be more to do
	-- than there are hands.
	local load = Crisis.count()
	if crew >= BIG_CREW then
		for _, item in live do
			load += if item.partner then 1 else 0
		end
	end
	-- A drone that sees what the crew is doing lets EON move sooner.
	nextAt -= Hazards.hurry()
	if not isHeldForTest and current.gap < math.huge and now() >= nextAt and load < current.atOnce then
		local item = strike(current.level, nil, nil, current.atOnce - load - 1)
		aim()
		nextAt = now() + current.gap * (0.8 + 0.4 * random:NextNumber())
		if not item and Config.BiggerBase then
			nextAt = now() + FULL_REST
		end
	end
end

-- EON starts hitting the base. The first strike comes after `first` seconds.
function Crisis.start(new: Rules, first: number)
	rules = new
	nextAt = now() + first
	drained = now()
	if new.isHunt then
		return
	end
	if Config.BiggerBase then
		fronts = {}
		watchFronts(new)
	end
	aim()
end

function Crisis.setPace(level: number, gap: number, atOnce: number)
	local current = rules
	if current then
		current.level, current.gap, current.atOnce = level, gap, atOnce
	end
end

-- One strike for everybody, all at the same moment, as far as there are consoles.
-- In a big crew some of them pair up.
function Crisis.surge(level: number, count: number, extra: number)
	round:SetAttribute("NextTarget", "")
	round:SetAttribute("LaterTarget", "")
	local isBig = count >= BIG_CREW
	local left = count
	while left > 0 do
		nextSite = nil
		local kind = if (isBig and left >= 2) or left == count then nil else soloKind()
		local item = strike(level, kind, extra, if isBig then left - 2 else 0, true)
		if not item then
			break
		end
		left -= if isBig and item.partner then 2 else 1
	end
end

-- The crew won Dead air: through the next assault it sees two targets ahead. Call
-- it after `start`. It ends with `stop`.
function Crisis.foresee()
	isForeseen = true
	aim()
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

-- One strike of this kind at this console, for a hunting day. Nil if it is busy.
function Crisis.strikeAt(siteName: string, kind: string, level: number, seconds: number, quick: number): number?
	for _, site in freeSites() do
		if site.name == siteName then
			local item = addStrike(site, kind, level, 0, false, false)
			-- Its seconds were picked for one hall. Further away, the rest of the
			-- run comes on top, and a quick win stays as hard as it was.
			local way = if Config.BiggerBase then math.max(0, runTo(site) - HALL_RUN) else 0
			item.way = way
			item.seconds = seconds + way
			item.endsAt = now() + item.seconds
			item.quick = quick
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

-- EON takes one of the systems outright.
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
	-- What EON still held is given back broken, not as good as new.
	for name in owned do
		scars[name] = true
	end
	shareScars()
	table.clear(owned)
	clearDuos()
	nextSite, laterSite, isForeseen = nil, nil, false
	for _, name in { "Blackout", "Heat", "Blind", "Ration", "Grounded" } do
		round:SetAttribute(name, 0)
	end
	wasGrounded = false
	round:SetAttribute("NextTarget", "")
	round:SetAttribute("LaterTarget", "")
	fronts = {}
	shareFronts()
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
	return strike(level, kind, nil, nil, true)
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
	round:SetAttribute("Blackout", 0)
	round:SetAttribute("Heat", 0)
	round:SetAttribute("Blind", 0)
	round:SetAttribute("Ration", 0)
	round:SetAttribute("Grounded", 0)
	round:SetAttribute("Dumped", "")
	round:SetAttribute("NextTarget", "")
	round:SetAttribute("LaterTarget", "")
	shareFronts()
	shareScars()
	-- Only a new game makes the base whole again.
	for _, name in { "Wins", "Losses" } do
		round:GetAttributeChangedSignal(name):Connect(function()
			if round:GetAttribute("Wins") == 0 and round:GetAttribute("Losses") == 0 then
				table.clear(scars)
				shareScars()
			end
		end)
	end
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
				clearDuos()
				publish()
				setPrompts()
			elseif type(kind) == "string" and KINDS[kind] then
				strike(Workspace:GetAttribute("StrikeLevel") or 1, kind, 60, nil, true)
			end
		end)
	end
	publish()
end

return Crisis
