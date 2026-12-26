--!strict
-- A whole game, from START to the ending, as rules only:
--
--   three hunting days won   the rocket goes up, and the last night begins
--                            (LastNight.luau)
--   two of them lost         EON has the base
--   the missiles launched    that is the end, on any day (Silo.luau)
--
-- So a game is two to four days. The first is always the plain hunt. After it
-- come the other three kinds (HuntDay.luau) in an order nobody knows beforehand,
-- each once, so no two days of a game are alike and no two games either.
--
-- What goes from one day to the next: the systems EON still has, how worn the base
-- is, and the parts of the rocket, one for each day that was won. Systems won back
-- stay weak for the whole game (server/Crisis.luau). And what EON has learned from the
-- trips that worked (Habits.luau), until they lose a day.
--
-- server/Game.luau plays it. No Roblox in here, so it can be tested outside Studio.

local Days = require("./Days")
local Decline = require("./Decline")
local Habits = require("./Habits")
local HuntDay = require("./HuntDay")
local Nerve = require("./Nerve")

export type Game = {
	random: Random,
	kinds: { HuntDay.Kind }, -- still to come
	kind: HuntDay.Kind,
	day: number, -- 0 before the first
	wins: number,
	losses: number,
	isLaunched: boolean, -- the missiles went up
	stage: number, -- how far the takeover is, 0 to 5
	stageBefore: number,
	fooled: number, -- lies believed, all days together
	held: { string }, -- systems EON has
	been: { [number]: number }, -- how often EON has hidden at each place (HuntDay.luau)
	wear: number,
	mood: number,
	mind: Habits.Mind, -- what EON has learned from the trips so far
	nerve: Nerve.Nerve, -- and how seriously it takes them
}

local Campaign = {}

Campaign.PARTS = { "FUEL", "GUIDANCE", "KEYS" } -- one for each day won, in this order
local HELD_COST = 8 -- off the base in the morning, for each system EON has
local STAGES = 5

-- What the day is called, and the one line that says what is different.
Campaign.NAMES = {
	First = { name = "THE HUNT", line = "It is out there, near the base." },
	Silence = { name = "DEAD AIR", line = "It has cut our line. No line, no trace." },
	Runner = { name = "IT KEEPS MOVING", line = "It will not wait for you." },
	Siege = { name = "IT COMES TO YOU", line = "Today it wants the building." },
} :: { [HuntDay.Kind]: { name: string, line: string } }

-- `known` is how well EON knows them from other games (Nerve.known).
-- `turn` is how many games they have played: the second day is another kind than in their last
-- one, every time (Samuel, Dec 26: "Day 2 seems to always start the same way").
function Campaign.new(random: Random, known: number?, turn: number?): Game
	local kinds: { HuntDay.Kind } = { "Silence", "Runner", "Siege" }
	random:Shuffle(kinds)
	if turn then
		local all: { HuntDay.Kind } = { "Runner", "Siege", "Silence" }
		local second = all[turn % #all + 1]
		table.remove(kinds, table.find(kinds, second) :: number)
		table.insert(kinds, 1, second)
	end
	return {
		random = random,
		kinds = kinds,
		kind = "First",
		day = 0,
		wins = 0,
		losses = 0,
		isLaunched = false,
		stage = 0,
		stageBefore = 0,
		fooled = 0,
		held = {},
		been = {},
		wear = 0,
		mood = 0,
		mind = Habits.new(),
		nerve = Nerve.new(known),
	}
end

-- The next day begins. `wanted` is for trying one in Studio.
function Campaign.nextDay(game: Game, wanted: HuntDay.Kind?): HuntDay.Kind
	game.day += 1
	game.stageBefore = game.stage
	if wanted then
		local at = table.find(game.kinds, wanted)
		if at then
			table.remove(game.kinds, at)
		end
		game.kind = wanted
	elseif game.day == 1 then
		game.kind = "First"
	else
		game.kind = table.remove(game.kinds, 1) or "First"
	end
	return game.kind
end

-- What the base has in the morning.
function Campaign.base(game: Game, crew: number): number
	return math.ceil(Decline.start(game.wear, HELD_COST * #game.held, crew))
end

-- The day is over. `base` is what was left of it, 0 to 100. `caught` is how often they
-- walked into what EON had learned (HuntDay's stats).
function Campaign.finish(game: Game, isWin: boolean, base: number, held: { string }, fooled: number, crew: number, caught: number?)
	if isWin then
		game.wins += 1
	else
		game.losses += 1
		Nerve.dayLost(game.nerve)
		-- It is sure of itself again, unless it won by knowing how they come.
		if (caught or 0) == 0 then
			table.clear(game.mind)
		end
	end
	game.held = table.clone(held)
	game.fooled += fooled
	game.wear = Decline.wear(base, crew)
	-- It never goes back, and a lost day is a day EON has gained.
	game.stage = math.clamp(2 * game.day - 1 + game.losses, game.stage, STAGES)
	game.mood = Decline.mood(game.stage, game.losses, game.wear, game.mood, math.min(1, game.mood + Decline.ROUND_STEP))
end

function Campaign.isLost(game: Game): boolean
	return game.isLaunched or game.losses >= Days.LOSSES_ALLOWED
end

-- Three days won: the rocket has everything it needs.
function Campaign.isReady(game: Game): boolean
	return game.wins >= Days.WINS_NEEDED
end

function Campaign.facts(game: Game, isWin: boolean): Days.Facts
	return {
		day = game.day,
		isWin = isWin,
		wins = game.wins,
		losses = game.losses,
		stage = game.stage,
		stageBefore = game.stageBefore,
		dead = game.held,
	}
end

return Campaign
