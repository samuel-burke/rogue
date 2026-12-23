--!strict
-- Keeps the game hard but winnable for whoever is playing. It watches how each
-- case went and changes how much time the next one gets. It never touches the
-- clues, so a case is always fair, and players are never told.

local Balance = {}

-- How well this team is doing: 0 is struggling, 1 is flying.
local START = 0.35
local skill = START

-- Fewer people have fewer eyes and more walking to do.
local TEAM = { 1.4, 1.15, 1, 0.92, 0.88, 0.85, 0.82, 0.8 }

function Balance.reset()
	skill = START
end

-- `spare` is the share of the clock that was left, 0 to 1.
function Balance.record(isWin: boolean, spare: number, mistakes: number)
	local change
	if not isWin then
		change = -0.2
	elseif mistakes > 0 then
		change = 0
	else
		-- Winning with half the clock left means it was too easy.
		change = math.clamp((spare - 0.2) * 0.6, 0, 0.25)
	end
	skill = math.clamp(skill + change, 0, 1)
end

function Balance.seconds(base: number, players: number): number
	local team = TEAM[math.clamp(players, 1, #TEAM)]
	return math.floor(base * team * (1.25 - 0.5 * skill) + 0.5)
end

-- EON moves slower against a small team, to match its longer cases.
function Balance.takeoverSpeed(players: number): number
	return 1 / TEAM[math.clamp(players, 1, #TEAM)]
end

function Balance.getSkill(): number
	return skill
end

return Balance
