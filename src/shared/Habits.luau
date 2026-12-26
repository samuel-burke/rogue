--!strict
-- What EON learns from the crew's trips, and what it has ready for the next one
-- (docs/EON_LEARNS.md). Rules only, no `game` in here: shared/HuntDay.luau asks this,
-- so tools/simulate_hunt.luau plays the same rules.
--
-- A trip is a few habits, each a name and a value:
--   road    "JUMP" or "ROUND", the way they drove out
--   count   how many plugs were in reach when they left: 1, 2 or 3
--   first   the plug they pulled first, while all three were still in
-- It learns only from what worked: a core that came home quickly, to a base that still
-- holds. The same thing again is a step more, something else starts it at one. A lost
-- core takes a step off everything, and a lost day clears it, so nobody who is losing
-- gets more of it. Only a crew that has walked into what it had ready, and lost the day
-- for it, finds it no less ready the next morning.
--
--            once                          twice in a row, or more
--   road     it watches that road: one     the road is blocked. Whoever drives up to
--            more guard if they take it    the block has warned it: two more guards
--   count    come with as many and one     come with as many and it is gone as soon as
--            plug is sealed. With one, two  the car leaves the yard
--            more guards
--   first    that plug is locked until another one is out
--
-- There is always a way round: the other road, another number, another plug. Nothing
-- is held against a crew that has no choice (the last plug). And it is all said
-- before anybody drives out: on the big wall, by command, and by EON.
--
-- A new kind of hideout can have habits of its own: HuntDay.note(day, "name", value)
-- on the way, and Habits.times(day.mind, "name", value) to ask.

export type Way = "JUMP" | "ROUND"
export type Habit = { value: any, times: number }
export type Mind = { [string]: Habit }
export type Trip = { [string]: any }
export type Prep = {
	watched: Way?,
	shut: Way?,
	count: number?, -- it expects them with so many in reach
	how: "Guards" | "Sealed" | "Gone" | nil, -- and that is what it does then
	locked: string?, -- not the first to come out
}

local Habits = {}

-- NUMBERS --------------------------------------------------------------------------
Habits.TWICE = 2 -- from here on it does more than watch
Habits.WATCHED_GUARDS = 1
Habits.WARNED_GUARDS = 2
Habits.RUSH_GUARDS = 2
-- It does not trouble with a crew that has less than this left of the base, or that
-- takes longer than this for a plug, from hiding place to home, in seconds.
Habits.LEAST_BASE = 50
Habits.SLOW = 115
Habits.MOST_GUARDS = { 2, 3, 3, 4 } -- by crew, everything it has learned together

function Habits.new(): Mind
	return {}
end

-- For trying things in Studio: "JUMP JUMP 3 STRIKE" is the jump twice in a row, three
-- plugs once and STRIKE first once. "" forgets everything.
function Habits.read(mind: Mind, text: string)
	table.clear(mind)
	for word in string.gmatch(string.upper(text), "%w+") do
		local count = tonumber(word)
		Habits.learn(mind, if count then { count = count } elseif word == "JUMP" or word == "ROUND" then { road = word } else { first = word })
	end
end

-- How often in a row they have done just that.
function Habits.times(mind: Mind, name: string, value: any): number
	local habit = mind[name]
	return if habit and habit.value == value then habit.times else 0
end

function Habits.isWorthIt(base: number, seconds: number, plugs: number): boolean
	return base >= Habits.LEAST_BASE and seconds <= Habits.SLOW * plugs
end

-- The core is home: what they did worked.
function Habits.learn(mind: Mind, trip: Trip)
	for name, value in trip do
		mind[name] = { value = value, times = Habits.times(mind, name, value) + 1 }
	end
end

-- It was stopped, so EON is a little surer of itself.
function Habits.forget(mind: Mind)
	for name, habit in table.clone(mind) do
		mind[name] = if habit.times > 1 then { value = habit.value, times = habit.times - 1 } else nil :: any
	end
end

-- What it has ready, with these plugs still in. `hasRoads`: there are two ways to go.
function Habits.prepare(mind: Mind, plugs: { string }, hasRoads: boolean): Prep
	local prep: Prep = {}
	local road, count, first = mind.road, mind.count, mind.first
	if road and hasRoads then
		if road.times >= Habits.TWICE then
			prep.shut = road.value
		else
			prep.watched = road.value
		end
	end
	if #plugs >= 2 then
		if count and count.value <= #plugs then
			prep.count = count.value
			prep.how = if count.times >= Habits.TWICE then "Gone" elseif count.value >= 2 then "Sealed" else "Guards"
		end
		if first and table.find(plugs, first.value) then
			prep.locked = first.value
		end
	end
	return prep
end

function Habits.most(crew: number): number
	return Habits.MOST_GUARDS[math.clamp(crew, 1, #Habits.MOST_GUARDS)]
end

-- WORDS ----------------------------------------------------------------------------

local SHUT: { [string]: { plain: string, eon: string } } = {
	JUMP = { plain = "The short bridge is blocked, go round.", eon = "You take the short bridge too often. I closed it." },
	ROUND = { plain = "The long way is blocked, go straight.", eon = "You came the long way too often. It is closed." },
}
local WATCHED: { [string]: string } = {
	JUMP = "You like the short bridge. I am watching it now.",
	ROUND = "I know about the long way now. I am watching it.",
}
-- By how many they always come with.
local ONCE = { "You came at once last time. My guards are waiting.", "Two again? I have sealed one of them.", "All three again? I have sealed one of them." }
local AGAIN = { "You never wait. Start the car and I am gone.", "Always two. Start the car and I am gone.", "Always all three. Start the car and I am gone." }
local GONE = "I told you. I know when you come."
local FIRST: { [string]: string } = {
	STRIKE = "You will not have my strike system first this time.",
	RADAR = "You will not have my radar first this time.",
	COMMS = "You will not have my comms first this time.",
}

-- Said by command as the place is found. Nothing if the road is free.
function Habits.plain(prep: Prep): string?
	return if prep.shut then SHUT[prep.shut].plain else nil
end

-- And by EON, the one thing that matters most: it says one line, never a list.
function Habits.taunt(prep: Prep): string?
	if prep.shut then
		return SHUT[prep.shut].eon
	elseif prep.watched then
		return WATCHED[prep.watched]
	elseif prep.locked then
		return FIRST[prep.locked]
	end
	return nil
end

-- As the trace gets to the number it expects.
function Habits.expect(prep: Prep, count: number): string?
	if prep.count ~= count then
		return nil
	end
	return (if prep.how == "Gone" then AGAIN else ONCE)[count]
end
Habits.GONE = GONE

return Habits
