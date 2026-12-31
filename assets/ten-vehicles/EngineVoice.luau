--!strict
-- How a motor with gears sounds, from Gearbox.luau. Goes into client/TruckControls.luau next to `newSound` and `setLoop`,
-- in place of one recording that only gets faster. NOT RUN YET, and nobody has listened to it: every number is a guess.
--
-- Each recording says which revs it was made at (`at`) and which seconds of it are a steady loop (`from`, `to`).
-- BOTH HAVE TO BE FOUND BY EAR in Studio: listen, find 2 to 5 seconds that stay the same, and set them.

local EngineVoice = {}

export type Take = { id: number, at: number, from: number, to: number, volume: number }
export type Kind = {
	idle: Take?, pull: Take, -- standing, and under load
	whine: Take?, -- an electric motor, or a turbo that comes in with the load
	start: { id: number, from: number, to: number }?, stop: { id: number, from: number, to: number }?,
	shift: string, -- "Clunk", "Click" or "Air"
	pops: boolean, -- out of the exhaust when the foot comes off
	pulse: number, -- 0 to 1: how much one hears it turn over at idle
}
export type Mix = { idle: number, idleSpeed: number, pull: number, pullSpeed: number, whine: number, whineSpeed: number, bright: number }

local LOWEST, HIGHEST = 0.55, 2.1 -- further than that a recording sounds like a toy

-- What plays, how loud and how fast. `share` of its top speed, `time` for the pulse. No `game` in here, so it can be tested.
function EngineVoice.mix(kind: Kind, motor: string, rpm: number, idleRpm: number, red: number, load: number, isShifting: boolean, share: number, time: number): Mix
	local at = math.clamp((rpm - idleRpm) / math.max(red - idleRpm, 1), 0, 1)
	local cut = if isShifting then 0.45 else 1
	local function speedOf(take: Take?): number
		return if take then math.clamp(rpm / take.at, LOWEST, HIGHEST) else 1
	end
	if motor == "Electric" then
		-- One long note that climbs, quiet at a stand, singing under load, and a soft falling one when it slows itself.
		local whine = 0.10 + 0.55 * at + 0.35 * load
		return { idle = 0, idleSpeed = 1, pull = (0.25 + 0.5 * load) * math.min(at * 3, 1) * cut, pullSpeed = speedOf(kind.pull), whine = whine * cut, whineSpeed = 0.6 + 1.5 * at + 0.12 * load, bright = -10 + 10 * load }
	end
	local low = 1 - math.clamp((at - 0.10) / 0.25, 0, 1) -- the idle fades out as it picks up
	local beat = 1 + kind.pulse * 0.12 * low * math.sin(time * rpm / 60 * math.pi) -- lumpy at a stand
	return {
		idle = low * (0.7 + 0.3 * load) * beat, idleSpeed = speedOf(kind.idle),
		pull = (1 - low) * (0.42 + 0.58 * load) * cut, pullSpeed = speedOf(kind.pull),
		whine = if kind.whine then load * at * 0.5 else 0, whineSpeed = 0.8 + 1.1 * at,
		bright = -14 + 14 * load - (if isShifting then 6 else 0), -- HighGain of an AudioEqualizer: muffled off the gas, open on it
	}
end

-- Where the wires go, per vehicle, once somebody drives it:
--   AudioPlayer (idle, pull, whine) -> AudioEqualizer (HighGain = mix.bright) -> the AudioEmitter that TruckControls has already.
--   Every frame: setLoop(sound, take.volume * mix.x, mix.xSpeed, dt).  LoopRegion and PlaybackRegion = NumberRange.new(from, to).
--   Quicker than setLoop's 5 a second for the cut in a shift: use 18 for these three.
-- On box.events: "Up" and "Down" play the shift sound; "LiftOff" plays 1 to 3 quiet pops 0.06 to 0.14 s apart if `pops`,
-- and the turbo's sigh for a Diesel.

return EngineVoice
