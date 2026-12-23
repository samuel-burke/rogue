--!strict
-- The states one attack moves through. Lights, sound and music follow these.

export type State = "Quiet" | "Order" | "Assault" | "Plant" | "Finale" | "Launch" | "Satellite" | "Trap" | "Alert" | "Hunt" | "Losing" | "Silence" | "Result"

local RoundState = {}

-- Which state a running attack is in, given the seconds left on the clock.
-- "Quiet" and "Order" come before an attack.
-- "Assault", "Plant", "Finale", "Launch", "Satellite" and "Trap" have their own clocks, so the server sets those directly.
function RoundState.fromSecondsLeft(secondsLeft: number): State
	if secondsLeft <= 0 then
		return "Result"
	elseif secondsLeft <= 3 then
		return "Silence"
	elseif secondsLeft <= 15 then
		return "Losing"
	elseif secondsLeft <= 45 then
		return "Hunt"
	end
	return "Alert"
end

return RoundState
