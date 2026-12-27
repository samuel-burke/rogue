--!strict
-- EON puts the lights out, and something has come in with the dark. It walks while nobody
-- has a flashlight on it and stands still as long as somebody has. The main switch by the
-- garage brings the lights back, and it falls (server/Prowler.luau). No `game` in here.

export type Mood = "Quiet" | "Dark"
export type State = { mood: Mood, left: number, times: number, day: number }

local ProwlRules = {}

ProwlRules.FIRST = { 215, 275 } -- seconds into the first day: after the storm has had its turn
ProwlRules.LATER = { 100, 260 }
ProwlRules.AGAIN = { 150, 230 }
ProwlRules.ASKS = 5 -- so much later, when it does not suit
ProwlRules.LASTS = 48 -- seconds, and then the emergency power is up by itself
ProwlRules.HARM = 9 -- and what that costs the base
ProwlRules.HOLD = 2.6 -- seconds on the main switch
ProwlRules.QUICK = 1.4 -- times a walker's speed. People run faster, but not into furniture
ProwlRules.QUICK_FIRST = 1.15
ProwlRules.TOUGH = 2.2 -- times the hull of any other
ProwlRules.SEES = 95
ProwlRules.REST = 3.5 -- after a blow
ProwlRules.WAKES = 2.5 -- seconds that it stands there first
ProwlRules.RADIUS = 46
-- A flashlight: half its cone, and how far it still counts.
ProwlRules.WIDE = math.cos(math.rad(24))
ProwlRules.FAR = 62
-- Seconds it stays still after the light has gone off it: as long as it was lit, up to this.
-- Somebody alone has to light it well, turn round and get to the switch.
ProwlRules.HANGS, ProwlRules.HANGS_ALONE = 0.4, 3.6
ProwlRules.SOAKS = 2 -- so many seconds of that for each in the light
-- Where it stands when the lights go. The one furthest from everybody.
ProwlRules.SPOTS = { Vector3.new(-32, 0, -20), Vector3.new(32, 0, -20), Vector3.new(-33, 0, 25), Vector3.new(33, 0, 25), Vector3.new(0, 0, -24) }

local FLAT = Vector3.new(1, 0, 1)

local function between(range: { number }, roll: number): number
	return range[1] + (range[2] - range[1]) * roll
end

function ProwlRules.new(day: number, roll: number, when: { number }?): State
	return { mood = "Quiet", left = between(when or if day <= 1 then ProwlRules.FIRST else ProwlRules.LATER, roll), times = 0, day = day }
end

function ProwlRules.most(day: number): number
	return if day >= 3 then 2 else 1
end

-- How many come in.
function ProwlRules.count(crew: number, day: number): number
	return if crew >= 7 then 3 elseif crew >= 5 or (crew >= 3 and day >= 2) then 2 else 1
end

function ProwlRules.quick(day: number): number
	return if day <= 1 then ProwlRules.QUICK_FIRST else ProwlRules.QUICK
end

-- "Dark" when it begins, "Late" when nobody threw the switch in time.
function ProwlRules.step(state: State, dt: number, mayBegin: boolean): ("Dark" | "Late")?
	state.left -= dt
	if state.left > 0 then
		return nil
	elseif state.mood == "Dark" then
		return "Late"
	elseif state.times >= ProwlRules.most(state.day) then
		state.left = math.huge
	elseif mayBegin then
		state.mood, state.left = "Dark", ProwlRules.LASTS
		state.times += 1
		return "Dark"
	else
		state.left = ProwlRules.ASKS
	end
	return nil
end

function ProwlRules.over(state: State, roll: number)
	state.mood, state.left = "Quiet", between(ProwlRules.AGAIN, roll)
end

-- Whether a light at `from` that points along `way` falls on somebody at `at`.
function ProwlRules.isLit(from: Vector3, way: Vector3, at: Vector3): boolean
	local to = at - from
	if to.Magnitude > ProwlRules.FAR or way.Magnitude < 0.1 then
		return false
	elseif to.Magnitude < 3 then
		return true
	end
	return to.Unit:Dot(way.Unit) >= ProwlRules.WIDE
end

-- What is left of the dazzle.
function ProwlRules.dazzle(left: number, dt: number, isLit: boolean, isAlone: boolean): number
	if isLit then
		return math.clamp(left + dt * ProwlRules.SOAKS, 0.25, if isAlone then ProwlRules.HANGS_ALONE else ProwlRules.HANGS)
	end
	return math.max(0, left - dt)
end

-- The spots, best first: far from the one who is nearest to it.
function ProwlRules.spots(people: { Vector3 }): { Vector3 }
	local function least(spot: Vector3): number
		local near = math.huge
		for _, at in people do
			near = math.min(near, ((at - spot) * FLAT).Magnitude)
		end
		return near
	end
	local list = table.clone(ProwlRules.SPOTS)
	table.sort(list, function(a, b)
		return least(a) > least(b)
	end)
	return list
end

return ProwlRules
