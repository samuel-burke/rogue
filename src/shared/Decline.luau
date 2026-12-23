--!strict
-- A takeover that builds: how dark the base has got, how much of the last fight
-- it carries into the next, and what that does to the light. Round flow
-- (server/init.server.luau) works out the first two, the lights (client/Lights.luau)
-- ask for the last. No Roblox in here, so it can be tested outside Studio.

local Decline = {}

-- The takeover does most of it. Lost rounds and the state of the base add to it.
local STAGES = 6
local FROM_STAGE = 0.8 -- at the last stage
local FROM_LOSS = 0.07 -- each
local FROM_WEAR = 0.06 -- when it is as worn as it can be
-- Every round leaves it at least this much darker than the round before did, won
-- or lost. About the size of one stage, and even a game with no loss in it gets to
-- the darkest sound (Mood.luau, 0.6) in time for the finale.
Decline.ROUND_STEP = 0.15

-- Between rounds this share of what the base lost comes back. The rest is wear.
Decline.HEALS = 0.8
-- By crew size: the most wear there can be, and what a fight never starts under,
-- however much of the base is dead. A crew of one has nobody to make up for it.
local MOST_WEAR = { 6, 9, 12 }
local LEAST_START = { 70, 65, 60 }

-- `ended` is what was left of the base after the fight, 0 to 100. Gives back the
-- wear. It is worked out afresh each time, so a bad run never adds up.
function Decline.wear(ended: number, crew: number): number
	local lost = 100 - math.clamp(ended, 0, 100)
	return math.min(MOST_WEAR[math.clamp(crew, 1, #MOST_WEAR)], lost * (1 - Decline.HEALS))
end

-- What a fight starts with. `deadCost` is what the systems that are still dead
-- take off it.
function Decline.start(wear: number, deadCost: number, crew: number): number
	return math.max(LEAST_START[math.clamp(crew, 1, #LEAST_START)], 100 - wear - deadCost)
end

-- `last` is the mood now and `least` the lowest it may be. It never gets lighter
-- before a new game.
function Decline.mood(stage: number, losses: number, wear: number, last: number, least: number): number
	local mood = FROM_STAGE * stage / STAGES + FROM_LOSS * losses + FROM_WEAR * math.clamp(wear / MOST_WEAR[#MOST_WEAR], 0, 1)
	return math.round(math.clamp(math.max(mood, last, least), 0, 1) * 100) / 100
end

export type Look = {
	power: number, -- how bright the ceiling lamps burn, 1 is all of it
	lone: number, -- the same while only the middle row is on
	red: number, -- how far every white light has gone to red
	out: number, -- how many lamps in the back corners have given up
	strips: number, -- the emergency lines along the floor in a quiet hall
	lift: number, -- keeps the shadows readable while the rest sinks
	contrast: number, -- of the picture, in calm
	fight: number, -- and in a fight
	outside: number, -- off the exposure under the open sky
	inside: number, -- onto it in the hall: eyes get used to the dark
}

-- Darker by colour and by which lamps burn. The shadows stay where they are: the
-- picture loses contrast here, because the takeover's own grade
-- (client/StoryScreens.luau) adds some with every stage.
-- `down` is how many systems have taken their lamp with them already.
function Decline.look(mood: number, down: number): Look
	local out = if mood >= 0.6 then 2 elseif mood >= 0.3 then 1 else 0
	return {
		power = 1 - 0.32 * mood,
		lone = 1 - 0.1 * mood,
		red = mood,
		out = if down > 2 then 0 else out,
		strips = if mood >= 0.6 then 0.6 else 0,
		lift = 0.03 * mood,
		contrast = 0.12 - 0.02 * mood,
		fight = 0.15 - 0.1 * mood,
		outside = 0.12 * mood,
		inside = 0.5 * mood,
	}
end

return Decline
