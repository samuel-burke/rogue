--!strict
-- How a gun is held, in numbers: in front of the camera in first person, and in the
-- hands of a body that everybody else sees. Also how its slide or pump runs, and
-- where the other hand is while it is loaded. Drawn by client/GunView.luau and
-- client/GunFx.luau.
--
-- A gun is measured from the middle of its grip and points along -Z
-- (shared/ItemKinds.luau). No `game` in here: tests_pure/gunpose.spec.luau.

local GunPose = {}

export type State = {
	aim: number, -- 0 from the hip, 1 down the sights
	since: number, -- seconds since the last shot
	draw: number, -- 0 out of sight, 1 up
	run: number, -- 0 to 1
	step: number, -- how much of a walk there is, 0 to 1
	phase: number, -- of that walk
	swayX: number, -- how fast the view turns, in radians
	swayY: number,
	reload: number, -- 0 to 1, and 1 when there is none
}
type Look = { hip: CFrame, aimed: Vector3, kick: number, rise: number }

-- Where the grip is, from the eye. `aimed` is before the sights are lifted to the
-- middle, so its Y is 0.
local LOOKS: { [string]: Look } = {
	Sidearm = { hip = CFrame.new(0.62, -0.92, -1.75) * CFrame.Angles(math.rad(1.5), math.rad(3), 0), aimed = Vector3.new(0, 0, -1.6), kick = 0.2, rise = 9 },
	Shotgun = { hip = CFrame.new(0.62, -1.02, -1.35) * CFrame.Angles(math.rad(1), math.rad(3.5), 0), aimed = Vector3.new(0, 0, -1.05), kick = 0.42, rise = 8 },
	Rifle = { hip = CFrame.new(0.6, -1.06, -1.3) * CFrame.Angles(math.rad(1), math.rad(3.5), 0), aimed = Vector3.new(0, 0, -0.95), kick = 0.13, rise = 2.2 },
}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
GunPose.smooth = smooth

-- How far the kick has thrown it back, 1 at the shot and gone soon after.
function GunPose.kick(since: number, seconds: number): number
	return if since < 0 then 0 else math.exp(-since / seconds)
end

-- The grip, from the camera. `sight` is how high the sights are over it. `hip`: where it is
-- held when it is not aimed, for a gun of another shape (LegendaryGuns.luau).
function GunPose.view(kind: string, sight: number, s: State, hip: CFrame?): CFrame
	local look = LOOKS[kind]
	local aim = smooth(s.aim)
	local at = (hip or look.hip):Lerp(CFrame.new(look.aimed - Vector3.new(0, sight, 0)), aim)
	-- Down and across while running, up from below when it is drawn.
	local run = smooth(s.run) * (1 - aim)
	at *= CFrame.new(-0.15 * run, -0.12 * run, 0.1 * run) * CFrame.Angles(math.rad(-18) * run, math.rad(38) * run, 0)
	local down = 1 - smooth(s.draw)
	at = CFrame.new(0, -1.3 * down, 0.2 * down) * at * CFrame.Angles(math.rad(-45) * down, 0, 0)
	-- The walk and the turn of the head, hardly any of it when aimed.
	local loose = 1 - 0.85 * aim
	local walk = s.step * loose
	at = CFrame.new(math.sin(s.phase) * 0.035 * walk, -math.abs(math.cos(s.phase)) * 0.03 * walk, 0) * at
	at *= CFrame.Angles(math.clamp(s.swayY, -0.12, 0.12) * 0.7 * loose, math.clamp(s.swayX, -0.12, 0.12) * loose, 0)
	-- Loading it: tipped over to the other hand.
	local tip = math.sin(math.pi * math.clamp(s.reload, 0, 1))
	tip = if kind == "Shotgun" then math.min(1, tip * 2) else math.min(1, tip * 1.4)
	at *= CFrame.new(-0.12 * tip, 0.1 * tip * (1 - aim), 0.05 * tip) * CFrame.Angles(math.rad(14) * tip, math.rad(-12) * tip, math.rad(if kind == "Shotgun" then 38 else -26) * tip)
	-- The shot.
	local back = GunPose.kick(s.since, 0.055) * (1 - 0.35 * aim)
	local rise = GunPose.kick(s.since, 0.09) * (1 - 0.55 * aim)
	return at * CFrame.new(0, 0, look.kick * back) * CFrame.Angles(math.rad(look.rise) * rise, 0, 0)
end

-- How far back the slide or the pump is, 0 to 1. `isEmpty`: nothing left in it.
function GunPose.slide(kind: string, since: number, isEmpty: boolean, reload: number): number
	if kind == "Shotgun" then
		-- Back after the kick, and home before the next shot can go.
		local t = since - 0.2
		return if t < 0 then 0 elseif t < 0.16 then smooth(t / 0.16) else 1 - smooth((t - 0.2) / 0.18)
	elseif isEmpty then
		return if reload > 0.88 then 1 - smooth((reload - 0.88) / 0.08) elseif since < 0.03 then since / 0.03 else 1
	end
	return if since < 0 then 0 elseif since < 0.025 then since / 0.025 else 1 - smooth((since - 0.025) / 0.07)
end

-- Where the other hand is, from the grip: on its hold, or loading.
function GunPose.support(kind: string, hold: Vector3, run: number, slide: number, reload: number): Vector3
	if kind == "Shotgun" then
		local at = hold + Vector3.new(0, 0, run * slide)
		-- To the port under it and back for every shell.
		local there = math.sin(math.pi * math.clamp(reload, 0, 1))
		return at:Lerp(Vector3.new(-0.08, 0.08, -0.5), smooth(there * 1.3))
	end
	if reload >= 1 or reload <= 0 then
		return hold
	end
	-- Down with the empty one, up with a full one.
	local away = if kind == "Rifle" then Vector3.new(-0.3, -1.1, -0.45) else Vector3.new(-0.55, -1.5, 0.35)
	return if reload < 0.35 then hold:Lerp(away, smooth(reload / 0.35)) else away:Lerp(hold, smooth((reload - 0.45) / 0.35))
end

-- And how it is turned there: palm up under the pump, or wrapped round the other one.
function GunPose.palm(kind: string): CFrame
	return if kind ~= "Sidearm" then CFrame.Angles(math.rad(100), 0, math.rad(-24)) else CFrame.Angles(math.rad(82), 0, math.rad(-34))
end

-- ON A BODY -------------------------------------------------------------------------

-- The grip from the point between the shoulders, for a gun that points along -Z. A
-- long gun is held side on: `twist` is how far the chest turns away from the aim, in
-- degrees, or the front hand would not reach.
type Held = { at: Vector3, twist: number, back: number, rise: number }
local HELD: { [string]: Held } = {
	Sidearm = { at = Vector3.new(0.12, -0.02, -1.34), twist = 4, back = 0.16, rise = 10 },
	Shotgun = { at = Vector3.new(0.36, -0.42, -0.72), twist = 36, back = 0.26, rise = 6 },
	Rifle = { at = Vector3.new(0.36, -0.42, -0.72), twist = 36, back = 0.09, rise = 1.6 },
}
function GunPose.held(kind: string, since: number): CFrame
	local held = HELD[kind]
	local back = GunPose.kick(since, 0.07)
	return CFrame.new(held.at + Vector3.new(0, 0.05 * back, held.back * back)) * CFrame.Angles(math.rad(held.rise) * back, 0, 0)
end

-- How the chest turns on the hips for it: `pitch` is how far up the aim is, in
-- radians. The arms do the rest.
function GunPose.chest(kind: string, pitch: number, since: number): CFrame
	local back = GunPose.kick(since, 0.1)
	return CFrame.Angles(pitch * 0.4 + math.rad(3) * back, math.rad(-HELD[kind].twist), 0)
end

-- What the waist has to do for that when the hips are turned to where the legs go
-- (GaitPose.luau): the turn is taken out, their lean is not.
function GunPose.over(hips: CFrame, chest: CFrame): CFrame
	local turn = hips.Rotation
	local ahead = turn.LookVector
	return turn:Inverse() * CFrame.Angles(0, -math.atan2(-ahead.X, -ahead.Z), 0) * turn * chest
end

-- Two bones from `from` to `to`, the elbow towards `pole`. Gives back which way each
-- of them points. Out of reach they are straight.
function GunPose.bend(from: Vector3, to: Vector3, upper: number, lower: number, pole: Vector3): (Vector3, Vector3)
	local way = to - from
	local far = math.clamp(way.Magnitude, math.abs(upper - lower) + 0.01, upper + lower - 0.001)
	local unit = if way.Magnitude > 1e-3 then way.Unit else -Vector3.zAxis
	local side = pole - unit * pole:Dot(unit)
	side = if side.Magnitude > 1e-3 then side.Unit else unit:Cross(Vector3.xAxis).Unit
	local along = (upper * upper - lower * lower + far * far) / (2 * far)
	local out = math.sqrt(math.max(0, upper * upper - along * along))
	local elbow = unit * along + side * out
	return elbow.Unit, (unit * far - elbow).Unit
end

-- How a limb is turned so that `along`, the way from one of its joints to the next in
-- its own space, points this way in the world. It hangs down along its own -Y, and an
-- upper arm's joint is a little to the side of it.
function GunPose.limb(way: Vector3, along: Vector3?): CFrame
	local top = Vector3.yAxis
	if math.abs(way.Unit:Dot(top)) > 0.98 then
		top = Vector3.zAxis
	end
	local turned = CFrame.lookAt(Vector3.zero, way, top) * CFrame.Angles(math.rad(90), 0, 0)
	if along and along.Magnitude > 1e-3 then
		turned *= CFrame.Angles(0, 0, -math.pi / 2 - math.atan2(along.Y, along.X))
	end
	return turned
end

return GunPose
