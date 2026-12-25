--!strict
-- EON gets into one of the two white guards by the garage. Its eye flickers for a while,
-- and who is there by then can still pull its battery. After that it is EON's, and comes in
-- after the crew: shot down it is gone for the day, but from behind it can be had back
-- (server/Turncoat.luau). No `game` in here: tests_pure/turncoat.spec.luau.

export type Mood = "Quiet" | "Flicker" | "Turned" | "Home"
export type State = { mood: Mood, left: number, times: number, day: number }

local TurncoatRules = {}

TurncoatRules.FIRST = { 110, 190 } -- seconds into the day
TurncoatRules.AGAIN = { 130, 220 } -- after one is dealt with, from the second day on
TurncoatRules.ASKS = 6 -- so much later, when it does not suit
TurncoatRules.WARNS = 11 -- seconds that it flickers
TurncoatRules.GUN_FROM = 2 -- the day from which it still knows how to use its gun
TurncoatRules.NEAR_HOME = 75 -- somebody has to be this near to the garage, to see any of it

-- With its hands. It lifts both arms before a blow, and stands bent for a moment after it:
-- time to get round behind it.
TurncoatRules.REST = 2.8
TurncoatRules.HOLD = 1 -- seconds with a hand on the battery
TurncoatRules.REACH = 7.5
TurncoatRules.BEHIND = -0.2
TurncoatRules.SEES = 48 -- further off than this it goes to the door motor instead
TurncoatRules.RADIUS = 72
TurncoatRules.WORK = 14 -- seconds for each piece it breaks out of that
TurncoatRules.HARM = 7
TurncoatRules.LIMP = 1.8 -- before it goes back to its post
TurncoatRules.MIDDLE = Vector3.new(0, 0, 20)

local WALL = 34 -- the front of the hall
local OUT, IN = Vector3.new(0, 0, 42), Vector3.new(0, 0, 28.5) -- both sides of the garage door

local function between(range: { number }, roll: number): number
	return range[1] + (range[2] - range[1]) * roll
end

function TurncoatRules.new(day: number, roll: number): State
	return { mood = "Quiet", left = between(TurncoatRules.FIRST, roll), times = 0, day = day }
end

-- How many in one day. Two guards, and one of them always stays.
function TurncoatRules.most(day: number): number
	return if day >= 2 then 2 else 1
end

-- What happens now. `mayBegin`: somebody is at home, no raid is on, and there is one to take.
function TurncoatRules.step(state: State, dt: number, mayBegin: boolean): ("Flicker" | "Turn")?
	if state.mood ~= "Quiet" and state.mood ~= "Flicker" then
		return nil
	end
	state.left -= dt
	if state.left > 0 then
		return nil
	elseif state.mood == "Flicker" then
		state.mood = "Turned"
		return "Turn"
	elseif state.times >= TurncoatRules.most(state.day) then
		state.left = math.huge
	elseif mayBegin then
		state.mood, state.left = "Flicker", TurncoatRules.WARNS
		state.times += 1
		return "Flicker"
	else
		state.left = TurncoatRules.ASKS
	end
	return nil
end

-- It is over with this one: shot, or ours again.
function TurncoatRules.over(state: State, roll: number)
	state.mood, state.left = "Quiet", between(TurncoatRules.AGAIN, roll)
end

-- Whether somebody there gets at the battery. While it only flickers it holds still for that.
function TurncoatRules.mayPull(mood: Mood, at: Vector3, look: Vector3, person: Vector3): boolean
	local way = Vector3.new(person.X - at.X, 0, person.Z - at.Z)
	if (mood ~= "Flicker" and mood ~= "Turned") or way.Magnitude > TurncoatRules.REACH then
		return false
	end
	return mood == "Flicker" or (way.Magnitude > 0.1 and way.Unit:Dot(look) < TurncoatRules.BEHIND)
end

-- Where to go first on the way there: there is one door.
function TurncoatRules.via(at: Vector3, to: Vector3): Vector3
	local isOut, isGoalOut = at.Z > WALL, to.Z > WALL
	if isOut == isGoalOut then
		return to
	end
	local isAtDoor = math.abs(at.X) < 2.5
	if isOut then
		return if isAtDoor and at.Z < 43.5 then IN else OUT
	end
	return if isAtDoor and at.Z > 27 then OUT else IN
end

return TurncoatRules
