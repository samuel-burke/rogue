--!strict
-- What a body is heard to do besides walking: pushing off, landing, going up a
-- ladder, and into the water. It is read from how the body is drawn (Gait.luau), so that
-- it sounds on the frame it is seen, on everyone. WorldSounds.luau plays it, from what
-- the game already has.
--
-- Roblox's own sounds for all of this are muted, by the names in MUTED. Falling and
-- getting up have nothing in their place: nothing we have fits.

local Gait = require(script.Parent.Gait)

local BodySounds = {}

BodySounds.MUTED = {
	Running = true,
	Climbing = true,
	Died = true,
	FreeFalling = true,
	GettingUp = true,
	Jumping = true,
	Landing = true,
	Splash = true,
	Swimming = true,
} :: { [string]: boolean }

local OFF = 12 -- studs a second up: that was a jump, not a step up
local SOFT, HARD = 38, 110 -- falling speeds: down from an ordinary jump, and the worst
local SLID = 14 -- down a ladder this fast, or the pole, hands do not go rung by rung

local STROKE = 1.2 -- seconds, swimming
local FLOATING = 3 -- studs a second: slower than this is no stroke

export type Heard = "Jump" | "Land" | "Rung" | "Splash" | "Stroke"
type Seen = { isUp: boolean, rung: number, steps: number }
local seen: { [Model]: Seen } = setmetatable({}, { __mode = "k" }) :: any
local strokes: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any -- when the last one was

-- 0 for the landing of any jump, 1 for a fall that should have broken something.
function BodySounds.hardness(speed: number): number
	return math.clamp((speed - SOFT) / (HARD - SOFT), 0, 1)
end

-- Once a frame for each body, with how it moves. Nil: nothing new. The second is how hard
-- a landing was.
function BodySounds.read(character: Model, humanoid: Humanoid, velocity: Vector3): (Heard?, number)
	local up = velocity.Y
	local state = Gait.stateOf(character)
	if not state then
		seen[character] = nil
		if humanoid:GetState() ~= Enum.HumanoidStateType.Swimming then
			strokes[character] = nil
			return nil, 0
		end
		local clock, last = os.clock(), strokes[character]
		if not last then
			strokes[character] = clock
			return "Splash", 0
		elseif clock - last > STROKE and velocity.Magnitude > FLOATING then
			strokes[character] = clock
			return "Stroke", 0
		end
		return nil, 0
	end
	local rung = math.floor(state.climbPhase * 2)
	local last = seen[character]
	if not last then
		seen[character] = { isUp = state.isUp, rung = rung, steps = state.steps }
		return nil, 0
	end
	local wasUp, before, steps = last.isUp, last.rung, last.steps
	last.isUp, last.rung, last.steps = state.isUp, rung, state.steps
	if state.isUp and not wasUp then
		return if up > OFF then "Jump" else nil, 0
	elseif wasUp and not state.isUp and state.steps > steps then
		return "Land", BodySounds.hardness(state.fall)
	elseif state.climb > 0.5 and rung ~= before and math.abs(up) < SLID then
		return "Rung", 0
	end
	return nil, 0
end

return BodySounds
