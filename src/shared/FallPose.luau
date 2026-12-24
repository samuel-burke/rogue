--!strict
-- How a body goes down when it is shot dead: whole, by its own weight, and then it
-- lies still. Only sums, no `game`: client/Fallen.luau finds the floor and writes the
-- result to the joints. The tables are ours, nothing is uploaded.
--
--   FallPose.pose(kind, seconds, from)      the 15 joints, named as in MoveData
--   FallPose.lowest(places, pose)           how far down that reaches, so that it lies on
--                                           the floor and never in it
--
-- Angles as in MoveData: X + leans back, lifts a limb forward or shuts an elbow.
-- - shuts a knee. A limb turns outward by Z (+ on the right), and Y turns it round its
-- own length, which decides which way an elbow shuts.

export type Pose = { [string]: CFrame }
-- A joint: the part it hangs from, the part it moves, and its place on both.
export type Place = { joint: string, on: string, part: string, at: Vector3, own: Vector3 }
type Key = { any }
export type Kind = {
	seconds: number,
	thud: number, -- when the weight of it reaches the floor
	keys: { Key },
	isSeated: boolean?, -- keeps the legs and the height it has
}

local FallPose = {}
-- Off, and Roblox lets the body fall to pieces, as it did. The server and the clients
-- both read this.
FallPose.ENABLED = true

local BLEND = 0.2 -- seconds from what it was doing into the fall
local GRAVITY = 196.2

local function v(x: number, y: number?, z: number?): Vector3
	return Vector3.new(x, y or 0, z or 0)
end

local kinds: { [string]: Kind } = {}
FallPose.kinds = kinds

-- The knees go, it stands on them for a moment, and tips over on its face. While it
-- tips the shins stay on the floor: hips, thigh and knee add up to -90.
kinds.Front = {
	seconds = 1.5,
	thud = 0.98,
	keys = {
		{ 0, { R = v(4), W = v(10), N = v(14), RS = v(16, 0, 14), RE = v(30), LS = v(26, 0, -16), LE = v(44), RH = v(8), RK = v(-14), RA = v(6), LH = v(12), LK = v(-22), LA = v(10) } },
		{ 0.24, { R = v(2, 0, -2), W = v(-12, 6), N = v(-16), RS = v(18, 0, 10), RE = v(24), LS = v(34, 0, -10), LE = v(62), RH = v(42), RK = v(-88), RA = v(42), LH = v(50), LK = v(-104), LA = v(48) }, "in" },
		{ 0.34, { RA = v(28), LA = v(30) } },
		{ 0.46, { R = v(-10, 0, -3), W = v(-22, 8), N = v(-30, 6), RS = v(26, 0, 8), RE = v(14), LS = v(40, 0, -6), LE = v(58), RH = v(6), RK = v(-86), RA = v(-50), LH = v(12), LK = v(-92), LA = v(-50) } },
		{ 0.62, { R = v(-20, 0, -3), W = v(-24, 8), N = v(-26, 10), RH = v(4), RK = v(-74), LH = v(10), LK = v(-80) }, "in" },
		{ 0.98, { R = v(-88, 7), W = v(-2, 3), N = v(20, 34), RS = v(4, -70, 58), RE = v(40), LS = v(2, 40, -20), LE = v(16), RH = v(2, 0, 5), RK = v(-6), RA = v(-62), LH = v(3, 0, -9), LK = v(-7), LA = v(-62) }, "in" },
		{ 1.1, { R = v(-87, 7), W = v(1, 3), N = v(16, 48), RK = v(-10), LK = v(-12) }, "out" },
		{ 1.5, { R = v(-90, 6), W = v(0, 2), N = v(15, 56), RS = v(0, -80, 74), RE = v(58), LS = v(0, 50, -26), LE = v(12), RH = v(1, 8, 7), RK = v(-3), RA = v(-66), LH = v(2, -14, -12), LK = v(-4), LA = v(-66) } },
	},
}

-- The legs go from under it: it sits down hard and drops on its back.
kinds.Back = {
	seconds = 1.6,
	thud = 0.86,
	keys = {
		{ 0, { R = v(-4), W = v(-14, -8), N = v(-20), RS = v(30, 0, 12), RE = v(30), LS = v(38, 0, -16), LE = v(40), RH = v(14), RK = v(-20), RA = v(6), LH = v(8), LK = v(-12), LA = v(4) } },
		{ 0.22, { R = v(10, 4), W = v(-8, -10), N = v(-10), RS = v(44, 0, 30), RE = v(34), LS = v(52, 0, -28), LE = v(44), RH = v(34), RK = v(-62), RA = v(18), LH = v(52), LK = v(-84), LA = v(22) }, "in" },
		{ 0.52, { R = v(30, 6), W = v(-20, -8), N = v(-26), RS = v(30, 0, 44), RE = v(26), LS = v(36, 0, -46), LE = v(30), RH = v(58), RK = v(-88), RA = v(0), LH = v(72), LK = v(-106), LA = v(4) }, "in" },
		{ 0.86, { R = v(90, 4), W = v(-6, -4), N = v(-18, -10), RS = v(10, 60, 62), RE = v(16), LS = v(12, -60, -50), LE = v(26), RH = v(12, -6, 6), RK = v(-14), RA = v(-24), LH = v(44, 8, -10), LK = v(-84), LA = v(-20) }, "in" },
		{ 0.98, { R = v(88, 4), W = v(2, -3), N = v(-6, -18), RH = v(8, -8, 7), RK = v(-10) }, "out" },
		{ 1.6, { R = v(90, 4), W = v(0, -2), N = v(-9, -34), RS = v(2, 80, 66), RE = v(30), LS = v(4, -70, -44), LE = v(20), RH = v(1, -14, 8), RK = v(-3), RA = v(-34), LH = v(20, 40, -32), LK = v(-52), LA = v(-24) } },
	},
}

-- No room to lie down: behind a crate, on the stairs. It goes down on its knees, sits
-- back on its heels and stays there, bowed.
kinds.Fold = {
	seconds = 1.5,
	thud = 0.5,
	keys = {
		{ 0, { R = v(3), W = v(6), N = v(10), RS = v(14, 0, 12), RE = v(26), LS = v(20, 0, -12), LE = v(34), RH = v(8), RK = v(-14), RA = v(6), LH = v(12), LK = v(-22), LA = v(10) } },
		{ 0.24, { R = v(2), W = v(-12, 5), N = v(-16), RS = v(18, 0, 8), RE = v(20), LS = v(28, 0, -8), LE = v(40), RH = v(42), RK = v(-88), RA = v(42), LH = v(50), LK = v(-104), LA = v(48) }, "in" },
		{ 0.37, { RA = v(28), LA = v(30) } },
		{ 0.5, { R = v(-6), W = v(-14, 5), N = v(-22), RS = v(18, 0, 6), RE = v(16), LS = v(24, 0, -5), LE = v(26), RH = v(10), RK = v(-94), RA = v(-50), LH = v(14), LK = v(-98), LA = v(-50) }, "in" },
		{ 1, { R = v(-2, 0, 2), W = v(-24, 6, 2), N = v(-34, 8), RS = v(22, 0, 5), RE = v(12), LS = v(26, 0, -5), LE = v(14), RH = v(48, 0, 6), RK = v(-136), RA = v(-58), LH = v(50, 0, -7), LK = v(-138), LA = v(-58) } },
		{ 1.5, { R = v(-1, 0, 3), W = v(-29, 6, 3), N = v(-42, 12), RS = v(28, 0, 4), RE = v(8), LS = v(32, 0, -4), LE = v(10), RH = v(47, 0, 6), RK = v(-136), LH = v(49, 0, -7), LK = v(-138) } },
	},
}

-- In a seat only the upper half lets go.
kinds.Seat = {
	seconds = 1.1,
	thud = 0.5,
	isSeated = true,
	keys = {
		{ 0, { W = v(6), N = v(12), RS = v(30, 0, 10), RE = v(40), LS = v(34, 0, -10), LE = v(44), RW = v(0), LW = v(0) } },
		{ 0.5, { W = v(-24, 6, -5), N = v(-34, 8, -8), RS = v(20, 0, 8), RE = v(24), LS = v(26, 0, -4), LE = v(28) }, "in" },
		{ 1.1, { W = v(-20, 7, -9), N = v(-38, 14, -12), RS = v(12, 0, 10), RE = v(16), LS = v(18, 0, -3), LE = v(22) }, "out" },
	},
}

-- WHERE IT IS --------------------------------------------------------------------------

local TRUNK: { [string]: boolean } = { R = true, W = true, N = true }

local function turned(joint: string, a: Vector3): CFrame
	local x, y, z = math.rad(a.X), math.rad(a.Y), math.rad(a.Z)
	if TRUNK[joint] then
		return CFrame.fromEulerAnglesXYZ(x, y, z)
	end
	return CFrame.Angles(x, 0, 0) * CFrame.Angles(0, 0, z) * CFrame.Angles(0, y, 0)
end

local function eased(share: number, ease: string?): number
	if ease == "in" then
		return share * share
	elseif ease == "out" then
		return 1 - (1 - share) * (1 - share)
	end
	return share * share * (3 - 2 * share)
end

-- Each joint's own list of keys, made once.
type Track = { { at: number, turn: CFrame, ease: string? } }
local tracks: { [string]: { [string]: Track } } = {}
local function tracksOf(name: string): { [string]: Track }
	local done = tracks[name]
	if not done then
		done = {}
		for _, key in kinds[name].keys do
			for joint, angles in key[2] :: { [string]: Vector3 } do
				done[joint] = done[joint] or {}
				table.insert(done[joint], { at = key[1], turn = turned(joint, angles), ease = key[3] })
			end
		end
		tracks[name] = done
	end
	return done
end

local function sample(track: Track, seconds: number): CFrame
	if seconds <= track[1].at then
		return track[1].turn
	end
	for index = 2, #track do
		local key = track[index]
		if seconds < key.at then
			local before = track[index - 1]
			return before.turn:Lerp(key.turn, eased((seconds - before.at) / (key.at - before.at), key.ease))
		end
	end
	return track[#track].turn
end

-- `from` is what the body was doing when it was hit. A joint that no key names stays
-- as it was, and so does the height of a body in a seat. `into` is used again.
function FallPose.pose(name: string, seconds: number, from: Pose, into: Pose?): Pose
	local pose: Pose = into or {}
	local list = tracksOf(name)
	local share = eased(math.clamp(seconds / BLEND, 0, 1))
	for joint, was in from do
		local track = list[joint]
		pose[joint] = if track then was:Lerp(sample(track, seconds), share) elseif kinds[name].isSeated then was else was:Lerp(CFrame.identity, share)
	end
	return pose
end

-- THE FLOOR -----------------------------------------------------------------------------

-- What each part takes up with its clothes on, from its own middle: a little less than
-- the widest of them, so that a pocket and not the body goes into the floor.
local BOXES: { [string]: { Vector3 } } = {
	LowerTorso = { v(-0.92, -0.25, -0.52), v(0.92, 0.25, 0.52) },
	UpperTorso = { v(-0.96, -0.8, -0.55), v(0.96, 0.85, 0.58) },
	Head = { v(-0.6, -0.6, -0.62), v(0.6, 0.62, 0.62) },
	UpperArm = { v(-0.44, -0.5, -0.44), v(0.44, 0.5, 0.44) },
	LowerArm = { v(-0.44, -0.5, -0.44), v(0.44, 0.5, 0.44) },
	Hand = { v(-0.4, -0.14, -0.4), v(0.4, 0.14, 0.4) },
	UpperLeg = { v(-0.46, -0.6, -0.46), v(0.46, 0.6, 0.46) },
	LowerLeg = { v(-0.46, -0.6, -0.46), v(0.46, 0.6, 0.46) },
	Foot = { v(-0.45, -0.15, -0.6), v(0.45, 0.16, 0.45) },
}
FallPose.BOXES = BOXES

function FallPose.boxOf(part: string): { Vector3 }?
	return BOXES[part] or BOXES[(string.gsub(string.gsub(part, "^Left", ""), "^Right", ""))]
end

-- What it lies on. A hand, an elbow or the head may press on the floor without lifting
-- the rest of the body off it.
local CARRIES: { [string]: boolean } = { LowerTorso = true, UpperTorso = true, UpperLeg = true, LowerLeg = true, Foot = true }

-- The lowest point of the body, from the middle of the root part. `places` goes from the
-- root outward. The root part itself is upright.
function FallPose.lowest(places: { Place }, pose: Pose): number
	local parts: { [string]: CFrame } = {}
	local low = math.huge
	for _, place in places do
		local on = parts[place.on] or CFrame.identity
		local at = on * CFrame.new(place.at) * pose[place.joint] * CFrame.new(-place.own)
		parts[place.part] = at
		local box = FallPose.boxOf(place.part)
		if not box or not CARRIES[place.part] and not CARRIES[string.gsub(string.gsub(place.part, "^Left", ""), "^Right", "")] then
			continue
		end
		local least, most = box[1], box[2]
		-- How much of each of its own ways is up decides which corner is lowest.
		local x, y, z = at.XVector.Y, at.YVector.Y, at.ZVector.Y
		low = math.min(low, at.Position.Y
			+ x * (if x > 0 then least.X else most.X)
			+ y * (if y > 0 then least.Y else most.Y)
			+ z * (if z > 0 then least.Z else most.Z))
	end
	return low
end

-- How far the body is lifted, given what it takes to have its lowest point on the floor
-- and what it was a frame ago. Dead weight does not rise: while the legs fold under it, a
-- heel goes a little into the floor instead of pushing it up.
local RISE = 0.25 -- studs a second
function FallPose.settle(last: number?, lift: number, dt: number): number
	return if last then math.min(lift, last + RISE * dt) else lift
end

-- How far a body that was `high` over the floor has still to go, `seconds` later, going up
-- or down at `speed` to begin with.
function FallPose.above(high: number, speed: number, seconds: number): number
	return math.max(0, high + speed * seconds - GRAVITY / 2 * seconds * seconds)
end

-- Which way it goes: on the way it was moving, either one from standing still, and only
-- where there is room to lie. `ahead` is its speed forward.
function FallPose.choose(ahead: number, isFrontFree: boolean, isBackFree: boolean, seed: number): string
	local wantsFront = if math.abs(ahead) > 4 then ahead > 0 else seed % 2 == 0
	if wantsFront and isFrontFree or not isBackFree and isFrontFree then
		return "Front"
	end
	return if isBackFree then "Back" else "Fold"
end

return FallPose
