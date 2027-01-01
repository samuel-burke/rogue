--!strict
-- One case for each game won. What is in it is rolled when it is opened. Never sold, not for
-- Robux and not for salvage: a case is only ever won.
--
-- First how rare it is, and those odds never move. Then one of that kind they do not have
-- yet. Samuel, Jan 1: "each tier stays the same odds, for example legendary 3%, but once you
-- roll a tier ... you don't get the duplicate legendary or duplicate epic. It removes it
-- from the pool."
--
--   Cases.pool(rarity, owned, tier)    what could still come
--   Cases.roll(random, owned, tier)    { rarity, skin, salvage }. Nothing is given here
--                                      (server/Rewards.luau)

local Salvage = require(script.Parent.Salvage)
local Skins = require(script.Parent.Skins)

local Cases = {}

-- In a hundred. Samuel, Jan 1. What is in the same row is as likely as each other.
Cases.ODDS = { Standard = 60, Rare = 27, Epic = 10, Legendary = 3 } :: { [string]: number }
-- With nothing new left of that kind, it is this much salvage in its place.
Cases.AGAIN = { Standard = 40, Rare = 80, Epic = 120, Legendary = 200 } :: { [string]: number }

-- Only for vehicles they may drive already, so that it can be put on at once.
Cases.ONLY_UNLOCKED = true

export type Result = { rarity: Skins.Rarity, skin: Skins.Skin?, salvage: number }

function Cases.rarity(roll: number): Skins.Rarity
	local left = roll * 100
	for _, rarity in Skins.RARITIES do
		left -= Cases.ODDS[rarity]
		if left < 0 then
			return rarity
		end
	end
	return "Standard"
end

-- `owned` is what the save has, `tier` how many vehicles they may drive (Salvage.standing).
function Cases.pool(rarity: Skins.Rarity, owned: { [string]: boolean }, tier: number): { Skins.Skin }
	local pool: { Skins.Skin } = {}
	for _, skin in Skins.LIST do
		-- A gun is in no order of vehicles, so that one is for everybody.
		if skin.rarity == rarity and not Skins.has(owned, skin) and (not Cases.ONLY_UNLOCKED or Salvage.mayDrive(tier, skin.slot)) then
			table.insert(pool, skin)
		end
	end
	return pool
end

function Cases.roll(random: Random, owned: { [string]: boolean }, tier: number): Result
	local rarity = Cases.rarity(random:NextNumber())
	local pool = Cases.pool(rarity, owned, tier)
	if #pool == 0 then
		return { rarity = rarity, skin = nil, salvage = Cases.AGAIN[rarity] }
	end
	return { rarity = rarity, skin = pool[random:NextInteger(1, #pool)], salvage = 0 }
end

return Cases
