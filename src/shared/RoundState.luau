--!strict
-- What the server is doing, shared as State on the round. Lights, sound and music
-- follow it.
--
--   Quiet      between days, and before a game
--   Assault    a hunting day (server/Hunt.luau)
--   Launch     the last night: the rocket counts down and climbs (server/LastNight.luau)
--   Satellite  the crew is in orbit, looking for the copy
--   Switch     it is getting away: the main switch
--   Result     how the day or the last night went

export type State = "Quiet" | "Assault" | "Launch" | "Satellite" | "Switch" | "Result"

local RoundState = {}

local FIGHTS: { [string]: boolean } = { Assault = true, Launch = true, Satellite = true, Switch = true }

-- The base can be hit in this one, and there is a clock.
function RoundState.isFight(state: unknown): boolean
	return type(state) == "string" and FIGHTS[state] == true
end

-- The last night, all of it.
function RoundState.isNight(state: unknown): boolean
	return state == "Launch" or state == "Satellite" or state == "Switch"
end

return RoundState
