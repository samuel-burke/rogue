--!strict
-- One case for each game won. What is in it is rolled when it is opened. Never sold, not for
-- Robux and not for salvage: a case is only ever won.
--
--   Cases.roll(random, owned)   { skin, isNew, salvage }. Nothing is given here
--                               (server/Rewards.luau)

local Skins = require(script.Parent.Skins)

local Cases = {}

-- In a hundred. What is in the same row is as likely as each other.
Cases.ODDS = { Standard = 60, Rare = 30, Legendary = 10 } :: { [string]: number }
-- One they have already turns into this much salvage.
Cases.AGAIN = { Standard = 40, Rare = 80, Legendary = 200 } :: { [string]: number }

export type Result = { skin: Skins.Skin, isNew: boolean, salvage: number }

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

function Cases.roll(random: Random, owned: { [string]: boolean }): Result
	local rarity = Cases.rarity(random:NextNumber())
	local pool: { Skins.Skin } = {}
	for _, skin in Skins.LIST do
		if skin.rarity == rarity then
			table.insert(pool, skin)
		end
	end
	local skin = pool[random:NextInteger(1, #pool)]
	local isNew = owned[skin.id] ~= true
	return { skin = skin, isNew = isNew, salvage = if isNew then 0 else Cases.AGAIN[rarity] }
end

return Cases
