--!strict
-- The states one attack moves through. Lights, sound and music follow these.

export type State = "Quiet" | "Order" | "Assault" | "Plant" | "Finale" | "Launch" | "Satellite" | "Trap" | "Tower" | "Alert" | "Hunt" | "Losing" | "Silence" | "Result"

local RoundState = {}

-- How far EON has come in this attack. Everyone can see it: the lights, the
-- hum, the screens and the bar at the top all follow it.
RoundState.Phases = table.freeze({ "PROBE", "PIVOT", "OVERRIDE", "LOCKOUT" })

-- `done` is the share of the clock that has run, 0 to 1.
function RoundState.phase(done: number): number
	return if done < 0.28 then 1 elseif done < 0.6 then 2 elseif done < 0.88 then 3 else 4
end

-- Which state a running attack is in, given the seconds left on the clock.
-- "Quiet" and "Order" come before an attack.
-- "Assault", "Plant", "Finale", "Launch", "Satellite", "Trap" and "Tower" have their own clocks, so the server sets those directly.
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
