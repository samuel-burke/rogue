--!strict
-- Dead air, the tower mission. The rules are in shared/DeadAir.luau. This checks
-- who stands where, moves what is at the tower, and shares the picture as the
-- round attribute `Tower` (its fields are at the top of the shared file).
--
-- The round calls `setup` once, then `start`, `step` often until `result` is not
-- "", and `stop`. What the rest of the base does about it (drones, easy strikes,
-- the reward) comes in as functions, so this file needs none of those.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Base = require(ReplicatedStorage.Shared.Base)
local Mission = require(ReplicatedStorage.Shared.DeadAir)

type Control = { at: Vector3, prompt: ProximityPrompt }
-- What CommsTower.works() gives.
export type Works = {
	standAt: Vector3,
	reach: number,
	breaker: Control & { set: (isOn: boolean) -> () },
	turn: Control & { set: (degrees: number) -> () },
	tilt: Control & { set: (degrees: number) -> () },
	key: Control & { set: (isTurned: boolean) -> () },
	plate: { at: Vector3, set: (name: string) -> () },
	knock: () -> (),
	setPower: (isOn: boolean) -> (),
}
export type Rules = {
	works: Works,
	desk: Vector3, -- ControlRoom.desk()
	seed: number?, -- for tests
	-- Send one to the tower. A bomber that gets there calls DeadAir.bombed().
	drone: ((kind: "Spy" | "Bomber", at: Vector3) -> ())?,
	-- With five or more, every so often: an easy strike at the base, if none is on.
	strike: (() -> ())?,
	-- Once, when it is over.
	onEnd: ((isWin: boolean) -> ())?,
}

local R = Mission.RULES
local DESK_REACH = 9
local FEED_REACH = 10
local ASK_REST = 0.04 -- between two of the same request from one player

local DeadAir = {}

local round: Instance? = nil
local remote: RemoteEvent? = nil
local rules: Rules? = nil
local mission: Mission.Game? = nil
local id = 0
local strikeAt = 0
local knocks = 0
local shown = { turn = 0, tilt = 0, isPowered = false, isKeyTurned = false } -- what the tower was last told
local deskPrompt: ProximityPrompt? = nil
local feedPrompt: ProximityPrompt? = nil
local made: { Instance } = {} -- the two spots above, for as long as this is on
local links: { RBXScriptConnection } = {}
local lastAsk: { [Player]: { [string]: number } } = setmetatable({}, { __mode = "k" }) :: any

local function now(): number
	return Workspace:GetServerTimeNow()
end

-- Where a living player is. A body on the floor works nothing.
local function placeOf(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return root.Position
	end
	return nil
end

local function isNear(player: Player, point: Vector3, reach: number): boolean
	local at = placeOf(player)
	return at ~= nil and (at - point).Magnitude <= reach
end

local function isAtDesk(player: Player, current: Rules): boolean
	return isNear(player, current.desk, DESK_REACH)
end

-- Under the tower, or at anything on it.
local function isAtTower(player: Player, works: Works): boolean
	if isNear(player, works.standAt, works.reach) then
		return true
	end
	for _, control in { works.breaker :: Control, works.turn :: Control, works.tilt :: Control, works.key :: Control } do
		if isNear(player, control.at, R.USE_DISTANCE) then
			return true
		end
	end
	return false
end

local function idsAt(isThere: (Player) -> boolean): { number }
	local list = {}
	for _, player in Players:GetPlayers() do
		if isThere(player) then
			table.insert(list, player.UserId)
		end
	end
	return list
end

local function spot(at: Vector3): { [string]: number }
	return { x = math.round(at.X * 10) / 10, y = math.round(at.Y * 10) / 10, z = math.round(at.Z * 10) / 10 }
end

local function powerHouse(): Vector3
	return Base.standAt(Base.Consoles.POWER)
end

local function publish(current: Rules, game_: Mission.Game, desk: { number }, tower: { number })
	local works = current.works
	local picture = Mission.share(game_, now())
	picture.id = id
	picture.crew = { desk = desk, tower = tower }
	picture.places = {
		desk = spot(current.desk),
		tower = spot(works.standAt),
		breaker = spot(works.breaker.at),
		turn = spot(works.turn.at),
		tilt = spot(works.tilt.at),
		key = spot(works.key.at),
		plate = spot(works.plate.at),
		power = spot(powerHouse()),
	}
	if round then
		round:SetAttribute("Tower", HttpService:JSONEncode(picture))
	end
end

local function setPrompts(game_: Mission.Game, works: Works)
	local step = if game_.result == "" then game_.step else ""
	works.breaker.prompt.Enabled = step == "Power"
	works.turn.prompt.Enabled = step == "LineUp"
	works.tilt.prompt.Enabled = step == "LineUp"
	-- The handset hangs at the key: the channels are picked there too.
	works.key.prompt.Enabled = step == "Name" or step == "Send"
	works.key.prompt.ActionText = if step == "Send" then "Turn the key" elseif game_.isHandset then "Pick up the handset" else "Read the plate"
	if deskPrompt then
		deskPrompt.Enabled = step == "LineUp" or step == "Name" or step == "Send"
	end
	if feedPrompt then
		feedPrompt.Enabled = step ~= "" and game_.isFed and game_.emptyAt > 0
	end
end

-- Moves what stands at the tower, but only what changed.
local function moveTower(game_: Mission.Game, works: Works, picture: { [string]: any })
	local turn, tilt = math.round(game_.turn), math.round(game_.tilt)
	if turn ~= shown.turn then
		shown.turn = turn
		works.turn.set(turn)
	end
	if tilt ~= shown.tilt then
		shown.tilt = tilt
		works.tilt.set(tilt)
	end
	local isPowered = game_.step ~= "There" and game_.step ~= "Power" and not picture.isDark
	if isPowered ~= shown.isPowered then
		shown.isPowered = isPowered
		works.setPower(isPowered)
	end
	local isKeyTurned = picture.holding.tower or game_.result == "Win"
	if isKeyTurned ~= shown.isKeyTurned then
		shown.isKeyTurned = isKeyTurned
		works.key.set(isKeyTurned)
	end
	if game_.knocks > knocks then
		works.knock()
	end
	knocks = game_.knocks
end

function DeadAir.step()
	local current, game_ = rules, mission
	if not current or not game_ or game_.result ~= "" then
		return
	end
	local works = current.works
	local desk = idsAt(function(player)
		return isAtDesk(player, current)
	end)
	local tower = idsAt(function(player)
		return isAtTower(player, works)
	end)
	local clock = now()
	local crew = #Players:GetPlayers()
	Mission.step(game_, clock, { crew = crew, desk = #desk > 0, tower = #tower > 0 })
	moveTower(game_, works, Mission.share(game_, clock))
	setPrompts(game_, works)
	publish(current, game_, desk, tower)

	local wants = game_.wants
	game_.wants = {}
	if game_.result ~= "" then
		if current.onEnd then
			current.onEnd(game_.result == "Win")
		end
		return
	end
	if current.drone then
		for _, kind in wants do
			current.drone(kind, works.standAt)
		end
	end
	if clock >= strikeAt then
		strikeAt = clock + R.STRIKE_GAP
		if current.strike and crew >= R.STRIKES_FROM then
			current.strike()
		end
	end
end

-- ASKING ------------------------------------------------------------------------

-- Which half of the crew a request counts for, or nil if they are not where it
-- is done.
local function sideFor(player: Player, action: string, current: Rules, game_: Mission.Game): Mission.Side?
	local works = current.works
	if action == "Turn" then
		return if isNear(player, works.turn.at, R.USE_DISTANCE) then "Tower" else nil
	elseif action == "Tilt" then
		return if isNear(player, works.tilt.at, R.USE_DISTANCE) then "Tower" else nil
	elseif action == "Hold" and isNear(player, works.key.at, R.USE_DISTANCE) then
		return "Tower"
	elseif isAtDesk(player, current) then
		return "Desk"
	elseif action == "Say" or (action == "Pick" and game_.isHandset) then
		return if isAtTower(player, works) then "Tower" else nil
	end
	return nil
end

local RESTS: { [string]: number } = { Turn = ASK_REST, Tilt = ASK_REST, Hold = ASK_REST, Pick = 0.2, Say = 0.4 }

local function onRequest(player: Player, action: unknown, extra: unknown)
	local current, game_ = rules, mission
	if not current or not game_ or type(action) ~= "string" then
		return
	end
	local rest = RESTS[action]
	if not rest then
		return
	end
	local side = sideFor(player, action, current, game_)
	if not side then
		return
	end
	-- Letting go is never too soon, or the dish would run on.
	local isLettingGo = extra == 0 or extra == false
	local asked = lastAsk[player] or {}
	lastAsk[player] = asked
	local clock = os.clock()
	if not isLettingGo and clock - (asked[action] or 0) < rest then
		return
	end
	asked[action] = clock
	Mission.act(game_, side, action, extra, now())
end

-- A bomber got through to the tower.
function DeadAir.bombed()
	if mission then
		Mission.bomb(mission, now())
	end
end

-- BEGINNING AND END ---------------------------------------------------------------

function DeadAir.setup(newRound: Instance)
	round = newRound
	newRound:SetAttribute("Tower", "")
	local new = Instance.new("RemoteEvent")
	new.Name = "DeadAirAction"
	new.Parent = newRound
	new.OnServerEvent:Connect(onRequest)
	remote = new
end

-- Something to press at a place that has nothing of its own for this.
local function makePrompt(name: string, at: Vector3, object: string, action: string): ProximityPrompt
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one
	p.CFrame = CFrame.new(at)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.ObjectText = object
	prompt.ActionText = action
	prompt.MaxActivationDistance = DESK_REACH
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = p
	p.Parent = Workspace
	table.insert(made, p)
	return prompt
end

local function opens(prompt: ProximityPrompt, side: string)
	table.insert(
		links,
		prompt.Triggered:Connect(function(player: Player)
			if remote then
				remote:FireClient(player, "Open", side)
			end
		end)
	)
end

function DeadAir.start(new: Rules)
	DeadAir.stop()
	local works = new.works
	local clock = now()
	local game_ = Mission.new(new.seed or math.random(1, 2 ^ 30), #Players:GetPlayers(), clock)
	rules, mission = new, game_
	id += 1
	knocks = 0
	strikeAt = clock + R.STRIKE_FIRST

	works.plate.set(Mission.plate(game_))
	works.breaker.set(false)
	works.key.set(false)
	works.setPower(false)
	shown = { turn = math.round(game_.turn), tilt = math.round(game_.tilt), isPowered = false, isKeyTurned = false }
	works.turn.set(shown.turn)
	works.tilt.set(shown.tilt)

	local breaker = works.breaker.prompt
	breaker.ObjectText, breaker.ActionText = "BREAKER", "Hold it on"
	breaker.HoldDuration = R.BREAKER_HOLD
	works.turn.prompt.ObjectText, works.turn.prompt.ActionText = "TURN WHEEL", "Take the wheel"
	works.tilt.prompt.ObjectText, works.tilt.prompt.ActionText = "TILT WHEEL", "Take the wheel"
	works.key.prompt.ObjectText = "KEY SWITCH"
	table.insert(
		links,
		breaker.Triggered:Connect(function(player: Player)
			if isNear(player, works.breaker.at, R.USE_DISTANCE) and Mission.act(game_, "Tower", "Breaker", nil, now()) then
				works.breaker.set(true)
			end
		end)
	)
	for _, control in { works.turn :: Control, works.tilt :: Control, works.key :: Control } do
		-- One press opens the panel. (They are built with a hold that never ends.)
		control.prompt.HoldDuration = 0
		opens(control.prompt, "Tower")
	end

	local desk = makePrompt("DeadAirDesk", Base.markerOf(Base.Consoles.AVIATION).Position, "RADIO DESK", "Find the signal")
	deskPrompt = desk
	opens(desk, "Desk")
	if game_.isFed then
		local feed = makePrompt("DeadAirFeed", Base.markerOf(Base.Consoles.POWER).Position, "ANTENNA FEED", "Hold to feed it")
		feed.HoldDuration = R.FEED_HOLD
		feedPrompt = feed
		table.insert(
			links,
			feed.Triggered:Connect(function(player: Player)
				if isNear(player, powerHouse(), FEED_REACH) then
					Mission.feed(game_, now())
				end
			end)
		)
	end
	DeadAir.step()
end

-- "" while it is on, then "Win" or "Lose". Also "" when there is none.
function DeadAir.result(): string
	return if mission then mission.result else ""
end

function DeadAir.isRunning(): boolean
	return mission ~= nil and mission.result == ""
end

-- When the clock runs out. A mistake brings it closer.
function DeadAir.endsAt(): number
	return if mission then mission.endsAt else 0
end

-- Takes it all away, whether it is over or not.
function DeadAir.stop()
	for _, link in links do
		link:Disconnect()
	end
	table.clear(links)
	for _, thing in made do
		thing:Destroy()
	end
	table.clear(made)
	deskPrompt, feedPrompt = nil, nil
	local current, game_ = rules, mission
	rules, mission = nil, nil
	if current then
		local works = current.works
		for _, control in { works.breaker :: Control, works.turn :: Control, works.tilt :: Control, works.key :: Control } do
			control.prompt.Enabled = false
		end
		-- Won, it stays lit: the base has its voice back.
		if not game_ or game_.result ~= "Win" then
			works.breaker.set(false)
			works.setPower(false)
		end
		works.key.set(false)
	end
	if round then
		round:SetAttribute("Tower", "")
	end
end

return DeadAir
