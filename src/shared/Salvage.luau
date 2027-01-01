--!strict
-- The grind: what a crew brings home is salvage, and salvage opens the vehicles, one after
-- another in a set order. Nothing is picked and nothing is bought. Only rules and numbers
-- here: server/Rewards.luau pays it out, client/Rewards.luau shows it.
--
-- Samuel, Dec 31: "a default car", then the next vehicle by itself, those with a turret near
-- the end, and the Roadster last.

local Salvage = {}

-- THE ORDER ------------------------------------------------------------------------

-- What everybody has from the start. Change it here, and it goes to the front by itself.
Salvage.DEFAULT = "Packer"

export type Step = { kind: string, title: string, cost: number, gun: boolean? }
-- `kind` is the name in shared/NewVehicles.luau. `cost` is for this one alone.
local LIST: { Step } = {
	{ kind = "Packer", title = "PACKER", cost = 100 },
	{ kind = "Bandit", title = "BANDIT", cost = 150 },
	{ kind = "Drover", title = "DROVER", cost = 300 },
	{ kind = "Outrider", title = "OUTRIDER", cost = 450 },
	{ kind = "Unit07", title = "UNIT 07", cost = 650 },
	{ kind = "Longhaul", title = "LONGHAUL", cost = 850 },
	{ kind = "Anvil", title = "ANVIL", cost = 1100 },
	{ kind = "Ridgeback", title = "RIDGEBACK", cost = 1400, gun = true },
	{ kind = "Bulwark", title = "BULWARK", cost = 1800, gun = true },
	{ kind = "Goliath", title = "GOLIATH", cost = 2300, gun = true },
	{ kind = "Roadster", title = "ROADSTER", cost = 3000 },
}

local function arrange(default: string): { Step }
	local order: { Step } = {}
	for _, step in LIST do
		if step.kind == default then
			table.insert(order, 1, { kind = step.kind, title = step.title, cost = 0, gun = step.gun })
		else
			table.insert(order, step)
		end
	end
	return order
end
Salvage.ORDER = arrange(Salvage.DEFAULT)
Salvage.arrange = arrange -- for the tests

local places: { [string]: number } = {}
for index, step in Salvage.ORDER do
	places[step.kind] = index
end

-- How far all of somebody's salvage reaches. `tier` is how many they may drive, at least 1.
-- `best` is the furthest they ever were: a change of the costs takes nothing away again.
export type Standing = { tier: number, next: Step?, got: number, need: number }
function Salvage.standing(earned: number, best: number?): Standing
	local left, tier = math.max(0, math.floor(earned)), 1
	while tier < #Salvage.ORDER and left >= Salvage.ORDER[tier + 1].cost do
		tier += 1
		left -= Salvage.ORDER[tier].cost
	end
	if best and best > tier then
		tier, left = math.min(best, #Salvage.ORDER), 0
	end
	local step = Salvage.ORDER[tier + 1]
	return { tier = tier, next = step, got = if step then left else 0, need = if step then step.cost else 0 }
end

-- May somebody with this tier take the wheel of it? Anybody may ride along, and what is not
-- in the order (the army truck, the town's cars) is for everybody. Without a tier nothing is
-- shut: while Roblox cannot give back somebody's save, they lose nothing they had earned.
function Salvage.mayDrive(tier: unknown, kind: string): boolean
	local place = places[kind]
	return place == nil or type(tier) ~= "number" or place <= math.max(1, tier)
end

-- WHAT IT PAYS -----------------------------------------------------------------------

Salvage.PAY = {
	day = 10, -- a day was played to its end, held or lost
	held = 25, -- and it was held
	plug = 12, -- for each of EON's plugs that came home. For the whole crew
	night = 30, -- they got as far as the last night
	won = 100, -- and shut it down
	revive = 3, -- at once, for whoever did it
	today = 50, -- the first day played to its end on each date
	order = 15, -- each of the day's three orders
	newcomer = 50, -- a whole game with somebody in the crew whose first it was
}
Salvage.REVIVES = 5 -- that are paid in one day
Salvage.FRIEND = 1.2 -- with a friend in the crew

-- What one of each deed is worth (the kinds are those of server/Credits.luau). No more than
-- WORK_MOST of it in one day, so that standing at one thing all day is no way to do it.
local WORK: { [string]: number } = { Swat = 1, Alarm = 2, Mend = 3, Kit = 4, Plug = 3, Switch = 1, Brace = 1, Foam = 0.25, Cell = 0.5, Wheel = 0.5, Gale = 0.5 }
Salvage.WORK_MOST = 15
function Salvage.work(deeds: { [string]: number }): number
	local sum = 0
	for kind, amount in deeds do
		sum += (WORK[kind] or 0) * amount
	end
	return math.min(Salvage.WORK_MOST, math.floor(sum))
end

function Salvage.withFriend(amount: number, isWithFriend: boolean): number
	return math.round(amount * (if isWithFriend then Salvage.FRIEND else 1))
end

return Salvage
