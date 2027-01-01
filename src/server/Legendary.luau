--!strict
-- How much harder a legendary gun hits (shared/Skins.luau). Called from Sidearm.luau for each
-- shot that landed. Which skin is on is an attribute that only the server sets.

local Shared = game:GetService("ReplicatedStorage").Shared
local Gunplay = require(Shared.Gunplay)
local Skins = require(Shared.Skins)

local Legendary = {}
local carries: { [number]: number } = {} -- by UserId

-- `gun` is the gun as Gunplay.luau has it. Whatever else shoots for a player (the guns on
-- the roof and on the vehicles) has a table of its own, and gets none of this.
function Legendary.hit(player: Player, gun: Gunplay.Gun, much: number, takesBlow: boolean): number
	if Gunplay.GUNS[gun.kind] ~= gun then
		return much
	end
	local skin = Skins.get(player:GetAttribute(Skins.attribute(gun.kind)))
	if not skin or not skin.boost or skin.slot ~= gun.kind then
		return much
	end
	local more, carry = Skins.hit(much, skin.boost, takesBlow, carries[player.UserId] or 0)
	carries[player.UserId] = carry
	return more
end

return Legendary
