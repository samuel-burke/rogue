--!strict
-- EON's pushes: machines in waves, each harder than the last, with quiet in between to mend
-- things and get ready. Samuel, Dec 25: "The game can sometimes feel like a zombie game but
-- evil bots, helis, drones instead of zombies ... They can either come to the base or guard
-- critical points on the map or chase you." server/Horde.luau runs it. No `game` in here.
--
--   BREAKERS  come over the field and tear at the front of the base
--   HUNTERS   come for people, wherever they are around the base
--   GUARDS    stand round a relay EON has put down at one of the key points. While it stands
--             more of them keep coming. Smash it and the push has only those already here
--
-- While one is on EON leaves the consoles alone. After it there is a quiet it keeps to.

export type Role = "Breaker" | "Hunter" | "Guard"
export type State = { day: number, push: number, left: number, isOn: boolean, isDue: boolean, dueFor: number, ran: number, sent: { [Role]: number }, sendIn: number, isCut: boolean, harm: number }

local CrewScale = require("./CrewScale")

local HordeRules = {}

HordeRules.FIRST = { 34, 48 } -- seconds into the day
HordeRules.QUIET = { 34, 48 } -- from the end of one to the next
HordeRules.ASKS = 5
HordeRules.LASTS = 110 -- and then what is left of them is called back
HordeRules.LATEST = 600 -- no new one after this
HordeRules.MOST = 16 -- standing at once: for more than eight a few more
HordeRules.EVERY = { 3.2, 1 } -- seconds between two of them, in the first push and in later ones
HordeRules.WARNS = 5 -- from the words to the first of them
HordeRules.BREATH = 14 -- seconds after it before the next alarm

HordeRules.RADIUS = 165
HordeRules.MIDDLE = Vector3.new(0, 0, 60)
HordeRules.HUNT_SEES = 170
HordeRules.BREAK_SEES = 36 -- a breaker turns on whoever is this near
HordeRules.GUARD_SEES = 40
HordeRules.GRACE = 7 -- seconds that they leave somebody alone who has just got up again
HordeRules.GUARD_KEEPS = 34 -- it goes no further than this from what it guards
HordeRules.WORK = 0.5 -- percent of the base a second, for each that tears at it
-- The most one push takes, by how many they are. With 40 for everybody a crew did worse than
-- somebody alone (who gets no push while out) and never won: tools/simulate_hunt.luau with PUSH=1.
HordeRules.HARM_MOST = { 40, 20, 24, 22, 20, 18 }
HordeRules.RELAY_HITS = 18
HordeRules.LONGER = 60 -- seconds more to a day, for the time they take
HordeRules.TOUGHER = 0.15 -- so much more each of them takes, with every wave
HordeRules.ALONE = 1.8 -- times as much for somebody alone, who gets none while out
HordeRules.QUICKER = 0.05 -- and so much faster they are, up to
HordeRules.QUICKEST = 1.35
HordeRules.LAST, HordeRules.WILD = 2, 1.3 -- the last ones standing come for you, so much faster
HordeRules.CROWDS = 26 -- studs further off that somebody seems, for each hunter after them already
HordeRules.CLOSES, HordeRules.ROUND = 15, 9 -- up to this near they come from all sides
HordeRules.MENDS = 3 -- percent back when a push is beaten
HordeRules.DOTS = 1 -- and what their radios give away about where EON is

-- Out of the dark at the ends of the road, and over the field.
HordeRules.FROM = { Vector3.new(-112, 0, 73), Vector3.new(122, 0, 73), Vector3.new(-104, 0, 112), Vector3.new(-88, 0, 146) }
HordeRules.RELAYS = {
	{ name = "by the west road", at = Vector3.new(-62, 0, 92) },
	{ name = "at the comms tower", at = Vector3.new(60, 0, 118) },
	{ name = "at the crossing", at = Vector3.new(26, 0, 104) },
}
-- At the front wall (its face is at z = 34.5), each with an arm's length of it to itself.
HordeRules.WORKS = {}
for _, x in { 18.6, 28, 23.3, 37.4 } do
	table.insert(HordeRules.WORKS, Vector3.new(-x, 0, 38.2))
	table.insert(HordeRules.WORKS, Vector3.new(x, 0, 38.2))
end

local function between(range: { number }, roll: number): number
	return range[1] + (range[2] - range[1]) * roll
end

function HordeRules.new(day: number, roll: number): State
	return { day = day, push = 0, left = between(HordeRules.FIRST, roll), isOn = false, isDue = false, dueFor = 0, ran = 0, sent = { Breaker = 0, Hunter = 0, Guard = 0 }, sendIn = 0, isCut = false, harm = 0 }
end

-- How many of each a push has. The first one is short, so that everybody sees one.
function HordeRules.counts(push: number, crew: number, day: number): { [Role]: number }
	local hard = push - 1 + (math.min(day, 4) - 1)
	local more = math.max(crew, 1) - 1
	return {
		-- Somebody alone has every wave to themself but none while they are out. Two have
		-- them all day long, with one at home: no more of them than for one.
		Breaker = (if more == 0 then 3 else 2) + math.floor(hard * (if more == 0 then 2.4 else 1.5) + math.max(more - 1, 0) * 1.5),
		-- Two with a gun on the roof were done with the first two waves in 20 seconds (Dec 26).
		Hunter = 2 + math.floor(hard * (if more == 0 then 1.8 else 1.2) + math.max(more - 1, 0) * 1.3) + (if more > 0 then math.max(0, 3 - push) else 0),
		Guard = if push < 2 then 0 else 1 + math.floor((hard + more) / 2),
	}
end

-- And the last of the breakers is a heavy one, from here on.
function HordeRules.hasHeavy(push: number, day: number): boolean
	return push + day >= 4
end

-- Every other hunter is a runner, but for the very first wave of all.
function HordeRules.isRunner(push: number, day: number, number: number): boolean
	return push + day >= 3 and number % 2 == 0
end

-- Bombers as well.
function HordeRules.hasBombers(push: number): boolean
	return push >= 3 and push % 2 == 1
end

-- How much more one takes, and how much faster it is.
function HordeRules.tough(push: number, crew: number): number
	return (if crew <= 1 then HordeRules.ALONE else 1) + (push - 1) * HordeRules.TOUGHER
end

function HordeRules.quick(push: number): number
	return math.min(HordeRules.QUICKEST, 1 + (push - 1) * HordeRules.QUICKER)
end

-- Many more come for a big crew. One at a time, as for two, they would only be shot in turn.
function HordeRules.every(push: number, crew: number?): number
	return math.max(HordeRules.EVERY[2], HordeRules.EVERY[1] - (push - 1) * 0.8) / (1 + 0.12 * math.max(0, math.min(crew or 1, CrewScale.MOST) - 2))
end

-- "Begin" when the next one comes.
function HordeRules.wait(state: State, dt: number, clock: number, mayBegin: boolean): boolean
	state.left -= dt
	if state.left > 0 or clock > HordeRules.LATEST then
		return false
	elseif not mayBegin then
		state.left, state.isDue = HordeRules.ASKS, true
		state.dueFor += HordeRules.ASKS
		return false
	end
	state.push += 1
	state.isDue, state.dueFor = false, 0
	state.isOn, state.isCut, state.ran, state.harm = true, false, 0, 0
	state.sent = { Breaker = 0, Hunter = 0, Guard = 0 }
	state.sendIn = HordeRules.WARNS
	return true
end

-- It waits for the trouble there is to be over, and so long the consoles are left alone. Not
-- for good: whatever it is that stays, EON goes on with something else.
HordeRules.HOLDS = 30
function HordeRules.isClose(state: State): boolean
	return state.isDue and state.dueFor <= HordeRules.HOLDS
end

function HordeRules.room(crew: number): number
	return HordeRules.MOST + math.clamp(crew - 8, 0, 4)
end

-- Who comes next, or nil when nobody does now. Guards first: they come with the relay.
function HordeRules.send(state: State, dt: number, crew: number, standing: number): Role?
	state.ran += dt
	state.sendIn -= dt
	if state.isCut or state.sendIn > 0 or standing >= HordeRules.room(crew) then
		return nil
	end
	local counts = HordeRules.counts(state.push, crew, state.day)
	local best: Role?, least = nil, 1
	for _, role in { "Guard", "Breaker", "Hunter" } :: { Role } do
		local share = if counts[role] > 0 then state.sent[role] / counts[role] else 1
		if share < least then
			best, least = role, share
		end
	end
	if best then
		state.sent[best] += 1
		state.sendIn = if best == "Guard" then 0.1 else HordeRules.every(state.push, crew)
	end
	return best
end

function HordeRules.isAllSent(state: State, crew: number): boolean
	if state.isCut then
		return true
	end
	for role, count in HordeRules.counts(state.push, crew, state.day) do
		if state.sent[role] < count then
			return false
		end
	end
	return true
end

function HordeRules.harmMost(crew: number): number
	return HordeRules.HARM_MOST[math.clamp(crew, 1, #HordeRules.HARM_MOST)]
end

-- What tearing at it for that long costs now.
function HordeRules.tear(state: State, dt: number, hands: number, crew: number): number
	-- Somebody may leave in the middle of it: never less than nothing.
	local much = math.clamp(HordeRules.WORK * hands * dt, 0, math.max(0, HordeRules.harmMost(crew) - state.harm))
	state.harm += much
	return much
end

function HordeRules.over(state: State, roll: number)
	state.isOn = false
	state.left = between(HordeRules.QUIET, roll)
end

return HordeRules
