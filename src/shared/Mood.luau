--!strict
-- How dark it should sound, from how far EON's whole takeover has got. The
-- sound side reads this one number (0 to 1), so everything gets darker together
-- and nothing snaps back to clear after a round. No Roblox in here, so it can be
-- tested outside Studio.
--
-- Round flow may set `Mood` on the round folder. Until it does, the takeover's
-- own stage (0 to 6) stands in.

local Mood = {}

-- Tier 1 is calm, 2 is uneasy, 3 is dread.
Mood.TIER_AT = { 0, 0.3, 0.6 }
-- It only drops a tier once it is this far back under the line, so one win
-- does not turn the lights on again.
Mood.TIER_SLACK = 0.12

export type Voice = {
	pitch: number, -- semitones
	speed: number,
	radio: number, -- how loud in everyone's own ear
	edge: number, -- distortion
	room: number, -- the echo, in dB
}

function Mood.of(shared: unknown, stage: unknown): number
	if type(shared) == "number" and shared == shared then
		return math.clamp(shared, 0, 1)
	elseif type(stage) == "number" and stage == stage then
		return math.clamp(stage / 6, 0, 1)
	end
	return 0
end

function Mood.tier(mood: number, last: number): number
	local tier = 1
	for index, at in Mood.TIER_AT do
		local line = if index <= last then at - Mood.TIER_SLACK else at
		if mood >= line then
			tier = index
		end
	end
	return tier
end

local function mix(from: number, to: number, mood: number): number
	return from + (to - from) * mood
end

-- The bed of machinery under everything: silent at first, then always there.
function Mood.bed(mood: number): number
	return if mood <= 0 then 0 else mix(0.06, 0.3, mood)
end

-- Seconds between the groans of the building, or nil for none yet. Rare on
-- purpose: heard often, they are noise.
function Mood.groanEvery(mood: number): number?
	return if mood < Mood.TIER_AT[2] then nil else mix(130, 70, mood)
end

-- During an assault: when the music says EON is winning, and how long a system
-- won back lifts it. Later on it takes less to lose hope, and hope is shorter.
function Mood.doomBelow(mood: number): number
	return math.round(mix(40, 60, mood))
end

function Mood.doomSystems(mood: number): number
	return if mood >= Mood.TIER_AT[3] then 1 else 2
end

function Mood.heroSeconds(mood: number): number
	return mix(35, 20, mood)
end

-- EON starts far off and patient, and ends up slow, low and close to the ear.
-- The pitch goes in steps, because a new pitch means asking Roblox again.
function Mood.voice(mood: number, tier: number): Voice
	return {
		pitch = -3 - tier,
		speed = 0.92 - 0.04 * tier,
		radio = mix(0.3, 0.75, mood),
		edge = mix(0.08, 0.18, mood),
		room = mix(-10, -15, mood),
	}
end

return Mood
