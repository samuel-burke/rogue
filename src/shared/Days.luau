--!strict
-- A game is a few hunting days (Campaign.luau). This picks the short film for the end of each day and the
-- start of the next: which pictures, in what order, and the words over them.
-- Storyboards: docs/CUTSCENES.md, "The days". What is heard with each picture is
-- in SceneCues.PICTURES.
--
-- The server asks once at the end of a round and shares what comes back, so the
-- whole crew sees the same film. No picture comes twice in a game.
--
-- Nothing here heals anything. A system won back stays weak until a new game,
-- however many nights go by.
--
-- No Roblox in here, so it can be tested outside Studio.

local SceneCues = require("./SceneCues")

export type Shot = {
	picture: string, -- a name in SceneCues.PICTURES
	seconds: number,
	title: string?, -- big, in the middle: DAY 2
	words: string?, -- under the title, or low on the screen
	eon: string?, -- EON says this one, and it is shown in EON's color
}
-- `dead` is for the wall in a night: the picture and its words count the same.
export type Film = { kind: "Night" | "Morning", day: number, shots: { Shot }, dead: { string }? }

-- How things stand at the end of a day, once the round is counted.
export type Facts = {
	day: number, -- the day that just ended, from 1
	isWin: boolean,
	wins: number,
	losses: number,
	stage: number, -- the takeover, 0 to 5 (Campaign.luau)
	stageBefore: number, -- the same when the day began
	dead: { string }, -- systems that are down, the newest last
	roll: number?, -- 0 to 1, so that two games do not have the same mornings
}
-- Pictures this game has shown already. The server keeps one, empty in a new game.
export type Shown = { [string]: boolean }

local Days = {}

Days.WINS_NEEDED = 3
Days.LOSSES_ALLOWED = 2

-- The first morning is the end of the opening, so there is no film for day 1.
local DAWN: { [number]: string } = {
	[2] = "The sun came up. Not everywhere.",
	[3] = "Fresh tracks on the road. Something drove past in the dark.",
	[4] = "The silver cars are parked in rows now. They all face the base.",
}
-- What the day is worth says more than the weather, once it matters.
local DECIDES = "Today decides it."
local ONE_MORE = { "Win today, and you can reach it.", "One more day like that, and it runs out of places." }
local ONE_LEFT = { "Lose today, and it is over.", "There is no third try.", "It only needs one more day." }

local NEWS = {
	"Every channel has the same face this morning.",
	"The phones rang all night. Every voice was one you knew.",
	"Every door in the base has a new owner.",
	"The lights were never yours.",
	"They are finished. They are walking.",
}
local DEAD: { [string]: string } = {
	POWER = "The city on the horizon did not come back on.",
	WATER = "The dam stood open all night. The river is almost gone.",
	FOOD = "The cold stores are warm. Nobody told the shops.",
	AVIATION = "The planes are still up there. They have been circling since yesterday.",
	SILOS = "One silo stood open all night.",
}
local CALM = {
	"Nothing new fell in the night. It is thinking.",
	"Six posts called in yesterday. This morning it was four.",
	"The road is empty. It was not empty yesterday.",
	"The map looks the same. Look again.",
}
Days.CALM = #CALM

local HELD = {
	"Somebody finds cocoa in the storage room. There is one cup.",
	"From the roof you can count the cities that still have lights.",
	"One more. Nobody says it out loud.",
}
local LOST = {
	"You sweep up the glass in the dark.",
	"You board up the door with what is left.",
}
local GOOD_NIGHT = {
	"Go to sleep. I will watch the door.",
	"You did your best. I measured it.",
}

local NUMBERS = { "One", "Two", "Three", "Four", "Five" }
local SYSTEMS = 5

-- "FOOD is dead. The other four are yours."
function Days.tally(dead: { string }): string
	local count = math.min(#dead, SYSTEMS)
	if count == 0 then
		return "All five systems are still yours."
	elseif count == 1 then
		return `{dead[1]} is dead. The other four are yours.`
	elseif count == 2 then
		return `{dead[1]} and {dead[2]} are dead. Three are yours.`
	elseif count >= SYSTEMS then
		return "All five are dead. The base is still yours."
	end
	local left = SYSTEMS - count
	return `{NUMBERS[count]} systems are dead. {NUMBERS[left]} {if left == 1 then "is" else "are"} yours.`
end

local function shot(shown: Shown, picture: string, words: string?, eon: string?, title: string?): Shot
	shown[picture] = true
	return { picture = picture, seconds = SceneCues.PICTURES[picture].seconds, title = title, words = words, eon = eon }
end

-- True if another day follows this one. If not, the finale or an ending does, and
-- there is no film.
function Days.hasNext(facts: Facts): boolean
	return facts.wins < Days.WINS_NEEDED and facts.losses < Days.LOSSES_ALLOWED
end

-- The end of the day, after IT HELD or IT GOT THROUGH: what is still standing,
-- then the crew, getting through the night.
function Days.night(facts: Facts, shown: Shown): Film
	-- The wall is in every one of them, but never says the same thing for long.
	local shots = { shot(shown, "Wall", Days.tally(facts.dead)) }
	if facts.isWin then
		-- The last one says "One more", so it waits for the night that is true.
		local index = if facts.wins >= Days.WINS_NEEDED - 1 then #HELD elseif facts.losses > 0 then 2 else 1
		table.insert(shots, shot(shown, `Held{index}`, HELD[index]))
	else
		local index = if facts.wins > 0 then 2 else 1
		table.insert(shots, shot(shown, `Lost{index}`, LOST[index]))
		table.insert(shots, shot(shown, `Lullaby{index}`, nil, GOOD_NIGHT[index]))
	end
	return { kind = "Night", day = facts.day, shots = shots, dead = table.clone(facts.dead) }
end

-- What EON took since yesterday: a new stage of the takeover first, then a
-- system, the newest first, then a morning when nothing fell.
local function news(facts: Facts, shown: Shown): Shot
	local stage = facts.stage
	if stage > facts.stageBefore and NEWS[stage] and not shown[`News{stage}`] then
		return shot(shown, `News{stage}`, NEWS[stage])
	end
	for index = #facts.dead, 1, -1 do
		local name = facts.dead[index]
		if DEAD[name] and not shown[`Dead{name}`] then
			return shot(shown, `Dead{name}`, DEAD[name])
		end
	end
	for index, words in CALM do
		if not shown[`Calm{index}`] then
			return shot(shown, `Calm{index}`, words)
		end
	end
	return shot(shown, "Calm1", CALM[1])
end

-- The start of the next day: its name over the base, then the news.
function Days.morning(facts: Facts, shown: Shown): Film
	local day = facts.day + 1
	-- Five sunrises, each worse than the one before. A lost day skips ahead.
	local dawn = math.clamp(day + 2 * facts.losses, 2, 6)
	local isLastWin, isLastLoss = facts.wins >= Days.WINS_NEEDED - 1, facts.losses >= Days.LOSSES_ALLOWED - 1
	-- One sunrise further, half the time, and other words under it.
	local roll = facts.roll or 0
	if roll >= 0.5 and dawn < 5 and not shown[`Dawn{dawn + 1}`] then
		dawn += 1
	end
	local function one(list: { string }): string
		return list[math.floor(roll * 97) % #list + 1]
	end
	local words = if isLastWin and isLastLoss
		then DECIDES
		elseif isLastWin then one(ONE_MORE)
		elseif isLastLoss then one(ONE_LEFT)
		else DAWN[dawn]
	return {
		kind = "Morning",
		day = day,
		shots = { shot(shown, `Dawn{dawn}`, words, nil, `DAY {day}`), news(facts, shown) },
	}
end

function Days.length(film: Film): number
	local seconds = 0
	for _, each in film.shots do
		seconds += each.seconds
	end
	return seconds
end

-- What time it is outside, 0 to 24, when `done` of the day's fight is over (0 to
-- 1). It gets light early in the day and dark in the last quarter. The last
-- line was pulled at night, so day 1 begins before the sun does.
function Days.hour(day: number, done: number): number
	local from = if day <= 1 then 5.2 else 6.4
	return from + (21.6 - from) * math.clamp(done, 0, 1)
end

return Days
