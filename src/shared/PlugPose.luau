--!strict
-- How the two machine arms of the HANDS plug stand (PlugRules.luau), as three points
-- each: shoulder, elbow, claw. In the machine's own space. The server builds them at
-- rest, the client moves them (client/PlugFx.luau). No `game` in here.

local PlugRules = require("./PlugRules")

export type Pose = { shoulder: Vector3, elbow: Vector3, claw: Vector3 }
-- What a screen knows of an arm. `from` and `ends` are on the clock `now` is on.
export type State = { mood: string, from: number, ends: number, x: number, z: number }

local PlugPose = {}

PlugPose.LOW_SHOULDER = PlugRules.LOW_ARM + Vector3.new(0, 1.5, 0)
PlugPose.HIGH_SHOULDER = PlugRules.HIGH_ARM

local function pose(shoulder: Vector3, elbow: Vector3, claw: Vector3): Pose
	return { shoulder = shoulder, elbow = elbow, claw = claw }
end

local function dir(angle: number): Vector3
	return Vector3.new(math.sin(angle), 0, -math.cos(angle))
end

-- Flat over the ground, all of it at the height of a shin.
local function reachLow(angle: number): Pose
	local from, way = PlugPose.LOW_SHOULDER, dir(angle)
	return pose(from, from + way * 5 + Vector3.new(0, -0.6, 0), from + way * PlugRules.LOW_REACH + Vector3.new(0, -0.6, 0))
end

local function overSpot(x: number, z: number, high: number): Pose
	local from = PlugPose.HIGH_SHOULDER
	local claw = Vector3.new(x, high, z)
	local out = (claw - from) * Vector3.new(1, 0, 1)
	local way = if out.Magnitude < 0.5 then Vector3.new(0, 0, -1) else out.Unit
	return pose(from, (from + claw) / 2 + way * 2.6 + Vector3.new(0, 1.8, 0), claw)
end

function PlugPose.rest(name: string): Pose
	if name == "Low" then
		local from, way = PlugPose.LOW_SHOULDER, dir(math.rad(100))
		return pose(from, from + way * 0.9 + Vector3.new(0, 4.6, 0), from + way * 3 + Vector3.new(0, 0.9, 0))
	end
	local from = PlugPose.HIGH_SHOULDER
	return pose(from, from + Vector3.new(1.2, 1.6, -3.6), from + Vector3.new(0.6, -1.4, -4.6))
end

local function limp(name: string): Pose
	if name == "Low" then
		local from, way = PlugPose.LOW_SHOULDER, dir(math.rad(70))
		return pose(from, from + way * 4 + Vector3.new(0, 0.6, 0), from + way * 7.4 + Vector3.new(0, -1.1, 0))
	end
	local from = PlugPose.HIGH_SHOULDER
	return pose(from, from + Vector3.new(2, -3.6, -1), from + Vector3.new(2.6, -7.6, -1.2))
end

local function mix(a: Pose, b: Pose, share: number, lift: number): Pose
	local s = math.clamp(share, 0, 1)
	s = s * s * (3 - 2 * s)
	local up = Vector3.new(0, math.sin(s * math.pi) * lift, 0)
	return pose(a.shoulder:Lerp(b.shoulder, s), a.elbow:Lerp(b.elbow, s) + up, a.claw:Lerp(b.claw, s) + up)
end

-- Where it is at `now`. `last` is how it stood when this mood began.
function PlugPose.at(name: string, state: State, last: Pose, now: number): Pose
	local long = math.max(0.01, state.ends - state.from)
	local gone = now - state.from
	if state.mood == "Tell" then
		if name == "Low" then
			-- It lies down first, in good time, and trembles.
			local shake = if gone > long * 0.6 then math.sin(now * 70) * 0.02 else 0
			return mix(last, reachLow(PlugRules.sweepAngle(0) + shake), gone / (long * 0.6), 0)
		end
		-- Up, over whoever it is for. It draws back a little before it drops.
		local high = 8.4 + 1.6 * math.clamp((gone / long - 0.6) / 0.4, 0, 1)
		return mix(last, overSpot(state.x, state.z, high), gone / (long * 0.45), 0)
	elseif state.mood == "Swing" then
		local share = math.clamp(gone / long, 0, 1)
		if name == "Low" then
			return reachLow(PlugRules.sweepAngle(share))
		end
		return overSpot(state.x, state.z, 10 - 9.2 * share * share)
	elseif state.mood == "Limp" then
		return mix(last, limp(name), gone / 0.45, 0)
	end
	return mix(last, PlugPose.rest(name), gone / 0.6, if name == "Low" then 3 else 0)
end

return PlugPose
