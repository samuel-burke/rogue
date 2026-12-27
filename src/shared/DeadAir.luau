--!strict
-- DEAD AIR, the tower mission. The rules, with nothing from Roblox in them, so
-- they can be tested outside Studio. The server plays this (server/DeadAir.luau)
-- and the screens draw what `share` gives (client/DeadAirHud.luau).
--
-- Comms are out. One player at the control room's desk sees the signal and the
-- channels. Another at the comms tower has the breaker, the two wheels, the plate
-- and the key. Neither can do it alone, so they talk.
--
--   1 There   one at the desk, one at the tower
--   2 Power   hold the breaker at the tower
--   3 LineUp  the desk says which way, the tower turns. Hold it. EON knocks it off once
--   4 Name    the plate at the tower is the truth. EON marked a wrong channel "verified"
--   5 Send    both hold together while a bomber comes
--
-- With one player, or once a crew of two loses one, a handset at the tower shows
-- what the desk would, and one key is enough. It is never taken away again, so
-- somebody who joins in the middle cannot break it. From four players on, one keeps
-- the antenna powered from the power house.
--
-- THE ROUND ATTRIBUTE `Tower` is JSON, or "" while this is not on. For everyone:
--   id         a new number each time
--   step       "There" | "Power" | "LineUp" | "Name" | "Send"
--   number     the same, 1 to 5
--   endsAt     server time. A mistake brings it closer
--   result     "" | "Win" | "Lose"
--   handset    true: the tower sees the desk's half too, and one key is enough
--   manned     { desk: boolean, tower: boolean }
--   emptyAt    server time the antenna goes dark, or 0 if nobody has to feed it
--   isDark     it has gone dark: nothing works until the power house feeds it
--   knocks     how often the dish was knocked off
--   news       { n, kind }: the last thing that happened (`n` counts up)
--   said       { n, side, word }: a word sent with a button
--   holding    { desk: boolean, tower: boolean }: who holds their key
--   sendingAt  server time since which both hold, or 0
--   name       the antenna's name, once the desk has picked the right one, or ""
--   crew       { desk: { userId }, tower: { userId } }, from the server
--   places     { [name]: { x, y, z } }, from the server: desk, tower, breaker, turn,
--              tilt, key, plate, power
--   desk       only for the desk: signal (0 to 100), way { turn, tilt } (-1 left or
--              down, 0 good, 1 right or up), linedAt (server time or 0), channels,
--              fake (which one EON marked), tried
--   tower      only for the tower: turn, tilt (degrees), plate
-- A screen must go through `DeadAir.view`, which leaves the other half out.

export type Side = "Desk" | "Tower"
export type Step = "There" | "Power" | "LineUp" | "Name" | "Send"
export type Who = { crew: number, desk: boolean, tower: boolean }
export type Game = {
	step: Step,
	endsAt: number,
	at: number, -- when `step` last ran
	result: string,
	isHandset: boolean,
	isGuarded: boolean, -- three or more: more drones come
	isFed: boolean, -- four or more: somebody has to feed it
	emptyAt: number,
	manned: { desk: boolean, tower: boolean },
	turn: number,
	tilt: number,
	wantTurn: number,
	wantTilt: number,
	turning: { way: number, at: number },
	tilting: { way: number, at: number },
	kick: { turn: number, tilt: number }, -- how far EON knocks it
	linedAt: number,
	knocks: number,
	hasKicked: boolean,
	channels: { string },
	answer: number,
	fake: number,
	tried: { boolean },
	restUntil: number,
	held: { [Side]: number },
	sendingAt: number,
	bomberAt: number,
	bombedAt: number,
	news: { n: number, kind: string },
	said: { n: number, side: string, word: string },
	-- For the server: drones to send now. It empties the list.
	wants: { "Spy" | "Bomber" },
}

local DeadAir = {}

DeadAir.RULES = {
	-- For the whole mission, and when it comes: once a game, after this many wins.
	-- Two who are used to it take 65, two who are new 95, and a slow pair of those 120.
	SECONDS = 120,
	AFTER_WINS = 1,
	BREAKER_HOLD = 3,
	USE_DISTANCE = 11, -- studs, to a wheel, the key or the breaker

	-- The dish, in degrees. Turn is left and right, tilt is down and up.
	TURN_LEAST = -80,
	TURN_MOST = 80,
	TILT_LEAST = 5,
	TILT_MOST = 75,
	-- "Stop" takes most of a second to say, hear and do. These four go together: the
	-- dish needs longer than that to cross the good part.
	TURN_SPEED = 9, -- a second, while a wheel is held
	TILT_SPEED = 5,
	TURN_SLACK = 6, -- this close is lined up
	TILT_SLACK = 4,
	LINED_SECONDS = 3, -- hold it lined up this long
	KNOCK_AFTER = 1.5, -- EON knocks it off once, this long into the first hold

	WRONG_COST = 20, -- for the wrong channel
	WRONG_REST = 1.5, -- one mistake costs once, however often it is pressed
	SEND_SECONDS = 3,
	HOLD_BEAT = 0.45, -- a held button counts this long after it was last heard of

	-- Bigger crews.
	GUARD_FROM = 3, -- more bombers, so one player guards the tower
	FEED_FROM = 4, -- one feeds the antenna from the power house
	FEED_SECONDS = 30, -- how long one feed lasts
	FEED_HOLD = 1.5,
	STRIKES_FROM = 5, -- somebody is left at the base, so EON strikes there too
	STRIKE_FIRST = 20,
	STRIKE_GAP = 25, -- an easy one, one at a time

	BOMBER_EVERY = 25, -- another one if the sending takes that long
	BOMB_COST = 5,
	BOMB_REST = 3, -- two at once count as one

	-- What it is worth.
	TARGETS_SHOWN = 2, -- won: the next assault's first targets are shown early
	-- Lost: its first strike comes this many seconds sooner. Our pick, not yet
	-- Samuel's. His to change.
	FIRST_STRIKE_SOONER = 10,
}
local R = DeadAir.RULES

DeadAir.STEPS = { "There", "Power", "LineUp", "Name", "Send" } :: { Step }
DeadAir.CHANNELS = 4

-- Two words that are easy to mix up over a bad line.
local NAMES = {
	{ "HERON", "HARRIER" },
	{ "FALCON", "FULMAR" },
	{ "KESTREL", "KITE" },
	{ "RAVEN", "ROOK" },
	{ "OSPREY", "OWL" },
	{ "PLOVER", "PETREL" },
}

local function newRng(seed: number)
	local state = math.floor(seed) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	local rng = {}
	-- Park-Miller, as in the other two-player games.
	function rng.next(): number
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
	function rng.between(low: number, high: number): number
		return low + rng.next() * (high - low)
	end
	function rng.int(low: number, high: number): number
		return low + math.floor(rng.next() * (high - low + 1))
	end
	function rng.sign(): number
		return if rng.next() < 0.5 then -1 else 1
	end
	return rng
end

-- All four of two words and two numbers. So every word and every number is on the
-- list twice, and the list alone says nothing about which one is real.
local function makeChannels(rng: any): ({ string }, number, number)
	local pair = NAMES[rng.int(1, #NAMES)]
	local tens = rng.int(1, 9)
	local ones = (tens + rng.int(1, 8) - 1) % 9 + 1 -- never the same, or it reads the same backwards
	local list = {}
	for _, word in pair do
		table.insert(list, `{word} {tens}{ones}`)
		table.insert(list, `{word} {ones}{tens}`)
	end
	for index = #list, 2, -1 do
		local other = rng.int(1, index)
		list[index], list[other] = list[other], list[index]
	end
	local answer = rng.int(1, #list)
	local fake = (answer + rng.int(1, #list - 1) - 1) % #list + 1
	return list, answer, fake
end

function DeadAir.new(seed: number, crew: number, clock: number): Game
	local rng = newRng(seed + 7027)
	rng.next()
	-- Far enough from the ends that a knock either way stays on the dish.
	local wantTurn, wantTilt = rng.between(-50, 50), rng.between(25, 55)
	local turnOff, tiltOff = rng.between(38, 58), rng.between(16, 20)
	local channels, answer, fake = makeChannels(rng)
	return {
		step = "There",
		endsAt = clock + R.SECONDS,
		at = clock,
		result = "",
		isHandset = crew <= 1,
		isGuarded = crew >= R.GUARD_FROM,
		isFed = crew >= R.FEED_FROM,
		emptyAt = 0,
		manned = { desk = false, tower = false },
		turn = if wantTurn > 0 then wantTurn - turnOff else wantTurn + turnOff,
		tilt = wantTilt + tiltOff * rng.sign(),
		wantTurn = wantTurn,
		wantTilt = wantTilt,
		turning = { way = 0, at = 0 },
		tilting = { way = 0, at = 0 },
		kick = { turn = rng.between(16, 24) * rng.sign(), tilt = rng.between(9, 12) * rng.sign() },
		linedAt = 0,
		knocks = 0,
		hasKicked = false,
		channels = channels,
		answer = answer,
		fake = fake,
		tried = table.create(#channels, false),
		restUntil = 0,
		held = { Desk = 0, Tower = 0 },
		sendingAt = 0,
		bomberAt = 0,
		bombedAt = 0,
		news = { n = 0, kind = "" },
		said = { n = 0, side = "", word = "" },
		wants = {},
	}
end

-- The antenna's real name, for the metal plate at the tower and nothing else.
function DeadAir.plate(game: Game): string
	return game.channels[game.answer]
end

local function tell(game: Game, kind: string)
	game.news = { n = game.news.n + 1, kind = kind }
end

-- `emptyAt` is 0 until the power is on.
local function isDark(game: Game, clock: number): boolean
	return game.isFed and game.emptyAt > 0 and clock >= game.emptyAt
end

local function isLined(game: Game): boolean
	return math.abs(game.wantTurn - game.turn) <= R.TURN_SLACK and math.abs(game.wantTilt - game.tilt) <= R.TILT_SLACK
end

local function knock(game: Game, share: number)
	game.turn = math.clamp(game.turn + game.kick.turn * share, R.TURN_LEAST, R.TURN_MOST)
	game.tilt = math.clamp(game.tilt + game.kick.tilt * share, R.TILT_LEAST, R.TILT_MOST)
	game.linedAt = 0
	game.knocks += 1
end

local function enter(game: Game, step: Step, clock: number)
	game.step = step
	tell(game, step)
	if step == "LineUp" then
		if game.isFed then
			game.emptyAt = clock + R.FEED_SECONDS
		end
		if game.isGuarded then
			table.insert(game.wants, "Bomber")
		end
	elseif step == "Name" then
		if game.isGuarded then
			table.insert(game.wants, "Spy")
		end
	elseif step == "Send" then
		-- Alone nobody can shoot and hold the key, so it only watches.
		table.insert(game.wants, if game.isHandset then "Spy" else "Bomber")
		game.bomberAt = clock + R.BOMBER_EVERY
	end
end

local function wayOf(extra: unknown): number?
	return if extra == -1 or extra == 0 or extra == 1 then extra :: number else nil
end

-- What a player asked for. The server has checked that they stand there. True if
-- it changed anything.
function DeadAir.act(game: Game, side: Side, action: string, extra: unknown, clock: number): boolean
	if game.result ~= "" then
		return false
	elseif action == "Say" then
		if type(extra) ~= "string" or not table.find(DeadAir.words(DeadAir.view(DeadAir.share(game, clock), side), side), extra) then
			return false
		end
		game.said = { n = game.said.n + 1, side = side, word = extra }
		return true
	elseif action == "Breaker" then
		if side ~= "Tower" or game.step ~= "Power" then
			return false
		end
		enter(game, "LineUp", clock)
		return true
	elseif isDark(game, clock) then
		return false
	elseif action == "Turn" or action == "Tilt" then
		local way = wayOf(extra)
		if side ~= "Tower" or game.step ~= "LineUp" or not way then
			return false
		end
		local wheel = { way = way, at = clock }
		if action == "Turn" then
			game.turning = wheel
		else
			game.tilting = wheel
		end
		return true
	elseif action == "Pick" then
		local isTheirs = side == "Desk" or game.isHandset
		if not isTheirs or game.step ~= "Name" or type(extra) ~= "number" or not game.channels[extra] then
			return false
		elseif game.tried[extra] or clock < game.restUntil then
			return false
		end
		if extra == game.answer then
			enter(game, "Send", clock)
		else
			game.tried[extra] = true
			game.restUntil = clock + R.WRONG_REST
			game.endsAt -= R.WRONG_COST
			tell(game, if extra == game.fake then "Fake" else "Wrong")
		end
		return true
	elseif action == "Hold" then
		if game.step ~= "Send" then
			return false
		end
		game.held[side] = if extra == false then 0 else clock
		return true
	end
	return false
end

-- Somebody at the power house feeds the antenna.
function DeadAir.feed(game: Game, clock: number): boolean
	if game.result ~= "" or not game.isFed or game.emptyAt == 0 then
		return false
	end
	game.emptyAt = clock + R.FEED_SECONDS
	tell(game, "Fed")
	return true
end

-- A bomber got through to the tower.
function DeadAir.bomb(game: Game, clock: number): boolean
	local isOn = game.step == "LineUp" or game.step == "Name" or game.step == "Send"
	-- One that was on its way when the partner left must not end it for the other.
	if game.result ~= "" or not isOn or game.isHandset or clock - game.bombedAt < R.BOMB_REST then
		return false
	end
	game.bombedAt = clock
	game.endsAt -= R.BOMB_COST
	game.sendingAt = 0
	game.held = { Desk = 0, Tower = 0 }
	if game.step == "LineUp" then
		knock(game, 0.5)
	end
	tell(game, "Bomb")
	return true
end

local function moveDish(game: Game, clock: number, passed: number)
	local function by(wheel: { way: number, at: number }, speed: number): number
		return if clock - wheel.at <= R.HOLD_BEAT then wheel.way * speed * passed else 0
	end
	game.turn = math.clamp(game.turn + by(game.turning, R.TURN_SPEED), R.TURN_LEAST, R.TURN_MOST)
	game.tilt = math.clamp(game.tilt + by(game.tilting, R.TILT_SPEED), R.TILT_LEAST, R.TILT_MOST)
	if not isLined(game) then
		game.linedAt = 0
		return
	elseif game.linedAt == 0 then
		game.linedAt = clock
	end
	local held = clock - game.linedAt
	if not game.hasKicked and held >= R.KNOCK_AFTER then
		game.hasKicked = true
		knock(game, 1)
		tell(game, "Knock")
	elseif held >= R.LINED_SECONDS then
		enter(game, "Name", clock)
	end
end

local function hold(game: Game, clock: number)
	local function has(side: Side): boolean
		return clock - game.held[side] <= R.HOLD_BEAT
	end
	if not (has("Tower") and (has("Desk") or game.isHandset)) then
		game.sendingAt = 0
	elseif game.sendingAt == 0 then
		game.sendingAt = clock
	elseif clock - game.sendingAt >= R.SEND_SECONDS then
		game.result = "Win"
		tell(game, "Win")
	end
	if clock >= game.bomberAt and not game.isHandset and game.result == "" then
		game.bomberAt = clock + R.BOMBER_EVERY
		table.insert(game.wants, "Bomber")
	end
end

-- Call often. `who.crew` is everybody in the game, also somebody waiting to come
-- back after dying.
function DeadAir.step(game: Game, clock: number, who: Who)
	if game.result ~= "" then
		return
	end
	-- A server that hangs must not throw the dish past where they wanted it.
	local passed = math.clamp(clock - game.at, 0, 0.25)
	game.at = clock
	game.manned = { desk = who.desk, tower = who.tower }
	if who.crew <= 1 and not game.isHandset then
		game.isHandset = true
		tell(game, "Handset")
	end
	-- Fewer hands, less to do. It never gets more in the middle.
	game.isGuarded = game.isGuarded and who.crew >= R.GUARD_FROM
	if game.isFed and who.crew < R.FEED_FROM then
		game.isFed = false
		game.emptyAt = 0
	end
	-- Whoever is still sending when the clock runs out may finish it.
	if clock >= game.endsAt and game.sendingAt == 0 then
		game.result = "Lose"
		tell(game, "Lose")
		return
	end

	if game.step == "There" then
		if who.tower and (who.desk or game.isHandset) then
			enter(game, "Power", clock)
		end
	elseif isDark(game, clock) then
		game.linedAt = 0
		game.sendingAt = 0
	elseif game.step == "LineUp" then
		moveDish(game, clock, passed)
	elseif game.step == "Send" then
		hold(game, clock)
	end
end

-- PICTURES ----------------------------------------------------------------------

local function wayTo(off: number, slack: number): number
	return if math.abs(off) <= slack then 0 elseif off > 0 then 1 else -1
end

local function signal(game: Game): number
	local turn = math.min(1, math.abs(game.wantTurn - game.turn) / 70)
	local tilt = math.min(1, math.abs(game.wantTilt - game.tilt) / 40)
	return math.round(100 * (1 - 0.55 * turn - 0.45 * tilt))
end

-- The whole picture, for the round's attribute: what everyone may know, and under
-- `desk` and `tower` what only that side may.
function DeadAir.share(game: Game, clock: number): { [string]: any }
	local dark = isDark(game, clock)
	local isLive = game.step == "LineUp" and not dark
	local isNaming = game.step == "Name"
	local function holds(side: Side): boolean
		return game.step == "Send" and clock - game.held[side] <= R.HOLD_BEAT
	end
	return {
		step = game.step,
		number = table.find(DeadAir.STEPS, game.step),
		endsAt = game.endsAt,
		result = game.result,
		handset = game.isHandset,
		manned = game.manned,
		emptyAt = game.emptyAt,
		isDark = dark,
		knocks = game.knocks,
		news = game.news,
		said = game.said,
		holding = { desk = holds("Desk"), tower = holds("Tower") },
		sendingAt = game.sendingAt,
		name = if game.step == "Send" then DeadAir.plate(game) else "",
		desk = {
			signal = if isLive then signal(game) elseif isNaming and not dark then 100 else 0,
			way = if isLive
				then { turn = wayTo(game.wantTurn - game.turn, R.TURN_SLACK), tilt = wayTo(game.wantTilt - game.tilt, R.TILT_SLACK) }
				else { turn = 0, tilt = 0 },
			linedAt = game.linedAt,
			channels = if isNaming then game.channels else {},
			fake = if isNaming then game.fake else 0,
			tried = if isNaming then game.tried else {},
		},
		tower = {
			turn = math.round(game.turn),
			tilt = math.round(game.tilt),
			plate = if isNaming then DeadAir.plate(game) else "",
		},
	}
end

-- One side's half of what was shared, and what everyone knows. `side` "" for
-- somebody at neither place. With the handset the tower has both halves.
function DeadAir.view(shared: { [string]: any }, side: string): { [string]: any }
	local picture = {}
	for key, value in shared do
		if key ~= "desk" and key ~= "tower" then
			picture[key] = value
		end
	end
	local function add(half: { [string]: any })
		for key, value in half do
			picture[key] = value
		end
	end
	if side == "Desk" or (side == "Tower" and shared.handset) then
		add(shared.desk)
	end
	if side == "Tower" then
		add(shared.tower)
	end
	return picture
end

function DeadAir.picture(game: Game, side: string, clock: number): { [string]: any }
	return DeadAir.view(DeadAir.share(game, clock), side)
end

-- WORDS -------------------------------------------------------------------------

-- What a player without a voice can send with one press, from what is in front of
-- them. Only these are ever passed on, so there is nothing to filter.
function DeadAir.words(picture: { [string]: any }, side: string): { string }
	if picture.handset or picture.result ~= "" then
		return {}
	elseif picture.step == "LineUp" then
		return if side == "Desk" then { "LEFT", "RIGHT", "UP", "DOWN", "STOP" } else { "WHICH WAY", "READY" }
	elseif picture.step == "Name" then
		return if side == "Desk" then { "READ THE PLATE", "AGAIN" } else { picture.plate, "WAIT" }
	elseif picture.step == "Send" then
		return { "READY", "HOLD NOW", "WAIT" }
	end
	return {}
end

-- One short line: how it stands. Never what to do about it.
function DeadAir.goal(picture: { [string]: any }, side: string): string
	local step = picture.step
	if picture.isDark then
		return "The antenna is dead. It gets its power from the power house."
	elseif step == "There" then
		if picture.handset then
			return "Comms are out. The tower is not answering."
		elseif side == "Desk" then
			return "Nobody is at the tower."
		elseif side == "Tower" then
			return "Nobody is at the roof desk."
		end
		return "Comms are out. The roof desk and the tower are both empty."
	elseif step == "Power" then
		return if side == "Tower" then "The breaker will not stay on by itself." else "The tower has no power."
	elseif step == "LineUp" then
		if side == "Desk" then
			return "The tower cannot see this signal."
		elseif side == "Tower" then
			return if picture.handset then "The dish points at nothing." else "The dish points at nothing. Only the desk sees the signal."
		end
		return "The dish points at nothing."
	elseif step == "Name" then
		if side == "Desk" then
			return "EON made up all of these names but one."
		elseif side == "Tower" then
			return if picture.handset then "EON made up all of these names but one." else "The antenna's real name is on its plate."
		end
		return "Only one of the names is real."
	end
	if picture.handset then
		return "The key springs back."
	end
	return if side == "" then "A bomber is on its way to the tower." else "Both keys spring back."
end

return DeadAir
