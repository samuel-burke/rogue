--!strict
-- EON's siege walker: where it is at any time, where its feet are, what each hit does and
-- when it fires (server/Siege.luau, client/SiegeFx.luau). It goes the same way every time, so
-- both sides work out the same place from the same clock. No `game` in here.

export type State = { left: number, isDone: boolean, day: number, waited: number }
export type SiteName = "FrontLeft" | "FrontRight" | "Left" | "Right"
export type Site = { plate: number, vent: number }
export type Fight = { sites: { [SiteName]: Site }, plate: number, vent: number, burst: number, charge: number, chargeMost: number }
export type Struck = "Knock" | "Off" | "Burst" | "Down"

local SiegeRules = {}

SiegeRules.FIRST = { 325, 370 } -- seconds into the first day: storm and dark have had their turn
SiegeRules.LATER = { 190, 350 }
SiegeRules.ASKS = 6
SiegeRules.HOLDS = 30 -- after so long only another attack still holds it back, no fire
SiegeRules.LATEST = 500 -- there has to be time for it

SiegeRules.HIGH = 17
SiegeRules.SPEED = 6.6
SiegeRules.BACK = 9 -- and away again
SiegeRules.STEP = 9 -- how far a foot goes
SiegeRules.LIFT = 3.2
SiegeRules.THIGH, SiegeRules.SHIN = 10, 16
SiegeRules.HIPS = { Vector3.new(-6, -1.5, -5.5), Vector3.new(6, -1.5, -5.5), Vector3.new(-6, -1.5, 5.5), Vector3.new(6, -1.5, 5.5) }
SiegeRules.RESTS = { Vector3.new(-11, 0, -9), Vector3.new(11, 0, -9), Vector3.new(-11, 0, 9), Vector3.new(11, 0, 9) }
local PHASE = { 0, 0.5, 0.5, 0 }
local SWINGS = 0.6 -- of a step it stands, then it goes

-- Out of the dark past the town, over the open field, to before the door (docs/MAP.md).
local A, B, C = Vector3.new(-152, 0, 196), Vector3.new(-63, 0, 166), Vector3.new(-36, 0, 112)

SiegeRules.PIVOT = Vector3.new(0, -0.6, -9)
SiegeRules.BARREL = 11.6
SiegeRules.SITES = {
	FrontLeft = CFrame.new(-3.4, 0.8, -8),
	FrontRight = CFrame.new(3.4, 0.8, -8),
	Left = CFrame.new(-6, 0.2, 0) * CFrame.Angles(0, math.rad(90), 0),
	Right = CFrame.new(6, 0.2, 0) * CFrame.Angles(0, math.rad(-90), 0),
} :: { [SiteName]: CFrame }
SiegeRules.NEED = 3 -- vents burst, and it is over. One stays on

SiegeRules.PLATE, SiegeRules.VENT = 45, 38
SiegeRules.CHARGE = 15 -- hits in the open muzzle, and the shot is lost
SiegeRules.CHARGES = 4.2 -- seconds
SiegeRules.FIRES = 12 -- seconds between
SiegeRules.OPENS = 13 -- seconds after it is first seen
SiegeRules.SHOTS = 6
SiegeRules.HARM, SiegeRules.HARM_FIRST = 6, 5
SiegeRules.NEAR_BLAST, SiegeRules.BLAST_HURTS = 11, 45 -- to whoever stands where it lands
SiegeRules.SHELLS = 6.5
SiegeRules.FLIES = 2.5
SiegeRules.SHELL_REACH, SiegeRules.SHELL_HURTS = 8, 34
SiegeRules.STAMPS, SiegeRules.STAMP_HURTS = 4, 40
SiegeRules.FALLS = 1.5 -- seconds
SiegeRules.DOWN_HIGH = 5.2

local function between(range: { number }, roll: number): number
	return range[1] + (range[2] - range[1]) * roll
end

function SiegeRules.new(day: number, roll: number, when: { number }?): State
	return { left = between(when or if day <= 1 then SiegeRules.FIRST else SiegeRules.LATER, roll), isDone = false, day = day, waited = 0 }
end

-- True when it comes. Once a day.
function SiegeRules.step(state: State, dt: number, clock: number, mayBegin: boolean): boolean
	state.left -= dt
	if state.isDone or state.left > 0 then
		return false
	elseif clock > SiegeRules.LATEST then
		state.isDone = true
	elseif mayBegin then
		state.isDone = true
		return true
	else
		state.left = SiegeRules.ASKS
		state.waited += SiegeRules.ASKS
	end
	return false
end

-- WHERE IT IS ---------------------------------------------------------------------------

local function bend(t: number): Vector3
	local u = 1 - t
	return A * u * u + B * 2 * u * t + C * t * t
end

local PARTS = 60
local marks: { number } = { 0 }
for index = 1, PARTS do
	marks[index + 1] = marks[index] + (bend(index / PARTS) - bend((index - 1) / PARTS)).Magnitude
end
-- Whole steps, so that it stands on all four at the end.
SiegeRules.WAY = math.floor(marks[PARTS + 1] / SiegeRules.STEP) * SiegeRules.STEP
SiegeRules.MARCH = SiegeRules.WAY / SiegeRules.SPEED

-- On the ground, so far along its way. Straight on past either end.
function SiegeRules.place(along: number): CFrame
	local whole = marks[PARTS + 1]
	-- What is left over is left out at the start.
	local s = along + whole - SiegeRules.WAY
	local over = if s < 0 then s elseif s > whole then s - whole else 0
	s = math.clamp(s, 0, whole)
	local index = 1
	while index < PARTS and marks[index + 1] < s do
		index += 1
	end
	local t = (index - 1 + (s - marks[index]) / (marks[index + 1] - marks[index])) / PARTS
	local way = ((B - A) * (1 - t) + (C - B) * t).Unit
	local at = bend(t) + way * over
	return CFrame.lookAt(at, at + way)
end

-- So long after it was first seen, or after it had enough (`gone`, nil before that).
function SiegeRules.along(since: number, gone: number?): number
	local s = math.clamp(since * SiegeRules.SPEED, 0, SiegeRules.WAY)
	return if gone and gone > 0 then s - gone * SiegeRules.BACK else s
end

function SiegeRules.isAway(along: number): boolean
	return along < -30
end

-- Its body, with the sway of its walk.
function SiegeRules.hull(along: number): CFrame
	local turn = along / SiegeRules.STEP * math.pi * 2
	return SiegeRules.place(along) * CFrame.new(0, SiegeRules.HIGH + math.sin(turn * 2) * 0.35, 0) * CFrame.Angles(math.sin(turn * 2) * 0.012, 0, math.sin(turn) * 0.025)
end

-- A foot, and how far it is through the air: 0 while it stands. `step` counts its steps.
function SiegeRules.foot(index: number, along: number): (Vector3, number, number)
	local whole = along / SiegeRules.STEP + PHASE[index] + 1e-4
	local step = math.floor(whole)
	local part = whole - step
	local function stand(number: number): Vector3
		return SiegeRules.place((number - PHASE[index] + 0.5) * SiegeRules.STEP) * SiegeRules.RESTS[index]
	end
	if part <= SWINGS then
		return stand(step), 0, step
	end
	local air = (part - SWINGS) / (1 - SWINGS)
	local ease = air * air * (3 - 2 * air)
	return stand(step):Lerp(stand(step + 1), ease) + Vector3.new(0, math.sin(air * math.pi) * SiegeRules.LIFT, 0), air, step
end

-- Where a thigh begins and how it lies, and the same for the shin: along -Y, outwards at -Z.
function SiegeRules.leg(hip: Vector3, foot: Vector3, middle: Vector3): (CFrame, CFrame)
	local thigh, shin = SiegeRules.THIGH, SiegeRules.SHIN
	local to = foot - hip
	local long = math.clamp(to.Magnitude, math.abs(thigh - shin) + 0.2, thigh + shin - 0.05)
	local down = to.Unit
	local out = (hip - middle) * Vector3.new(1, 0, 1)
	out = if out.Magnitude > 0.1 then out.Unit else Vector3.xAxis
	local bent = math.acos(math.clamp((thigh * thigh + long * long - shin * shin) / (2 * thigh * long), -1, 1))
	local side = out - down * out:Dot(down)
	side = if side.Magnitude > 0.05 then side.Unit else Vector3.yAxis
	local knee = hip + down * thigh * math.cos(bent) + side * thigh * math.sin(bent)
	local function lie(from: Vector3, dest: Vector3): CFrame
		local y = (from - dest).Unit
		local x = y:Cross(-out)
		x = if x.Magnitude > 0.02 then x.Unit else y:Cross(Vector3.yAxis).Unit
		return CFrame.fromMatrix(from, x, y, x:Cross(y))
	end
	return lie(hip, knee), lie(knee, foot)
end

-- As it goes down, `since` seconds after the last vent went.
function SiegeRules.fallen(from: CFrame, since: number): CFrame
	local t = math.clamp(since / SiegeRules.FALLS, 0, 1)
	local ease = t * t
	local drop = (from.Position.Y - SiegeRules.DOWN_HIGH) * ease
	return CFrame.new(0, -drop, 0) * from * CFrame.Angles(math.rad(-5) * ease, 0, math.rad(8) * ease)
end

-- THE FIGHT -----------------------------------------------------------------------------

-- Each more in the crew brings a gun, but not all of them are out there.
function SiegeRules.tough(crew: number, day: number): number
	return (1 + 0.4 * (math.max(1, crew) - 1)) * (1 + 0.18 * math.clamp(day - 1, 0, 5))
end

function SiegeRules.fight(crew: number, day: number): Fight
	local by = SiegeRules.tough(crew, day)
	local plate, vent = SiegeRules.PLATE * by, SiegeRules.VENT * by
	local sites = {} :: { [SiteName]: Site }
	for name in SiegeRules.SITES do
		sites[name] = { plate = plate, vent = vent }
	end
	return { sites = sites, plate = plate, vent = vent, burst = 0, charge = 0, chargeMost = SiegeRules.CHARGE * (1 + 0.4 * (math.max(1, crew) - 1)) }
end

function SiegeRules.hit(fight: Fight, name: SiteName, much: number): Struck?
	local site = fight.sites[name]
	if fight.burst >= SiegeRules.NEED or site.vent <= 0 then
		return nil
	elseif site.plate > 0 then
		site.plate -= much
		return if site.plate <= 0 then "Off" else "Knock"
	end
	site.vent -= much
	if site.vent > 0 then
		return "Knock"
	end
	fight.burst += 1
	return if fight.burst >= SiegeRules.NEED then "Down" else "Burst"
end

-- How much there is left of what can be hit there now, 0 to 1.
function SiegeRules.health(fight: Fight, name: SiteName): number
	local site = fight.sites[name]
	return math.clamp(if site.plate > 0 then site.plate / fight.plate else site.vent / fight.vent, 0, 1)
end

-- Into the muzzle while it is open. True when that shot is lost.
function SiegeRules.choke(fight: Fight, much: number): boolean
	fight.charge -= much
	return fight.charge <= 0
end

function SiegeRules.harm(day: number): number
	return if day <= 1 then SiegeRules.HARM_FIRST else SiegeRules.HARM
end

-- At how many a volley goes.
function SiegeRules.shells(crew: number): number
	return math.clamp(math.ceil(crew / 2), 1, 3)
end

return SiegeRules
