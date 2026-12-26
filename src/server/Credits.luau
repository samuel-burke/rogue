--!strict
-- Who did what in an assault, for the end screen (client/CreditsHud.luau).
-- Everyone gets one title, and no two people the same one if it can be helped.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

-- `worth` is how much of it makes a good round, so kinds can be compared.
local TITLES: { [string]: { title: string, worth: number, say: (n: number) -> string } } = {
	Alarm = { title = "FAST HANDS", worth = 4, say = function(n) return `{n} alarms beaten` end },
	Foam = { title = "FIRE CHIEF", worth = 12, say = function(n) return `{n} seconds of foam` end },
	Swat = { title = "SHARPSHOOTER", worth = 5, say = function(n) return `{n} hits on drones` end },
	Brace = { title = "HUMAN DOORSTOP", worth = 6, say = function(n) return `took {n} blows at the door` end },
	Cell = { title = "HOT HANDS", worth = 6, say = function(n) return `carried the cell {n} seconds` end },
	Wheel = { title = "PLUMBER", worth = 8, say = function(n) return `{n} seconds on the wheels` end },
	Mend = { title = "ROADSIDE", worth = 2, say = function(n) return if n == 1 then "got the car going again" else `got the car going again {n} times` end },
	Revive = { title = "FIELD MEDIC", worth = 1, say = function(n) return if n == 1 then "got somebody up again" else `got somebody up {n} times` end },
	Kit = { title = "MECHANIC", worth = 1.5, say = function(n) return if n == 1 then "fitted a repair kit" else `fitted {n} repair kits` end },
	Switch = { title = "DEAD MAN'S SWITCH", worth = 8, say = function(n) return `{n} seconds on the switch` end },
	Plug = { title = "ELECTRICIAN", worth = 1, say = function(n) return `plugged in {n} live cables` end },
	Gale = { title = "WINDBREAKER", worth = 6, say = function(n) return `{n} seconds on the fan brake` end },
}

local Credits = {}

function Credits.has(kind: string): boolean
	return TITLES[kind] ~= nil
end

local scores: { [Player]: { [string]: number } } = {}

function Credits.reset()
	table.clear(scores)
end

function Credits.add(player: Player, kind: string, amount: number)
	local own = scores[player]
	if not own then
		own = {}
		scores[player] = own
	end
	own[kind] = (own[kind] or 0) + amount
end

-- JSON for the round folder: { name, title, line, r, g, b } for each player.
function Credits.share(): string
	type Claim = { player: Player, kind: string, share: number }
	local claims: { Claim } = {}
	for player, own in scores do
		for kind, amount in own do
			if amount >= 1 then
				table.insert(claims, { player = player, kind = kind, share = amount / TITLES[kind].worth })
			end
		end
	end
	table.sort(claims, function(a, b)
		return a.share > b.share
	end)
	local given: { [Player]: string } = {}
	local used: { [string]: boolean } = {}
	for _, claim in claims do
		if not given[claim.player] and not used[claim.kind] then
			given[claim.player] = claim.kind
			used[claim.kind] = true
		end
	end
	-- Whoever is left may share a title.
	for _, claim in claims do
		given[claim.player] = given[claim.player] or claim.kind
	end
	local list = {}
	for _, player in Players:GetPlayers() do
		local kind = given[player]
		local color = player:GetAttribute("CrewColor")
		local c = if typeof(color) == "Color3" then color else Color3.new(1, 1, 1)
		table.insert(list, {
			name = player.DisplayName,
			title = if kind then TITLES[kind].title else "MORAL SUPPORT",
			line = if kind then TITLES[kind].say(math.floor(scores[player][kind])) else "was there the whole time",
			r = math.round(c.R * 255),
			g = math.round(c.G * 255),
			b = math.round(c.B * 255),
		})
	end
	return HttpService:JSONEncode(list)
end

Players.PlayerRemoving:Connect(function(player)
	scores[player] = nil
end)

return Credits
