--!strict
-- What a felled machine sometimes leaves lying: a part of it that still has some life in it.
-- Whoever walks (or drives) over it takes it for the whole crew. Samuel, Dec 25: the game may
-- feel like a zombie game "but evil bots helis drones etc instead of zombies". server/Drops
-- puts them down, client/DropFx.luau lights them. No `game` in here.
--
--   Charge   its battery: every gun hits twice as hard for a while
--   Pulse    its power cell bursts: the machines of this wave hang limp for some seconds
--   Patch    a repair kit: the garage door is mended, and some of the base

export type Kind = "Charge" | "Pulse" | "Patch"
export type Luck = { without: number, last: Kind? }

local DropRules = {}

DropRules.KINDS = { "Charge", "Pulse", "Patch" } :: { Kind }
DropRules.CHANCE = 0.1 -- for each one felled by somebody
DropRules.SURE = 12 -- and never more than so many without one
DropRules.MOST = 2 -- lying about at once
DropRules.LIES, DropRules.FADES = 24, 6 -- seconds, and for the last of them its light stutters
DropRules.REACH = 6 -- studs
DropRules.SECONDS = { Charge = 15, Pulse = 6, Patch = 0 } :: { [Kind]: number }
DropRules.TIMES = 2 -- how much harder with the charge
DropRules.MENDS = 6 -- percent of the base
DropRules.PROPS = { Charge = "EonBattery", Pulse = "FuelCell", Patch = "RepairKit" } :: { [Kind]: string }
DropRules.COLORS = { Charge = Color3.fromRGB(255, 176, 60), Pulse = Color3.fromRGB(90, 200, 255), Patch = Color3.fromRGB(110, 255, 140) } :: { [Kind]: Color3 }
DropRules.SAYS = { Charge = "Guns overcharged.", Pulse = "They have gone limp.", Patch = "Patched up." } :: { [Kind]: string }

function DropRules.new(): Luck
	return { without = 0, last = nil }
end

-- One was felled. What it leaves, if anything. Never the same twice running.
function DropRules.roll(luck: Luck, chance: number, which: number, lying: number): Kind?
	luck.without += 1
	if lying >= DropRules.MOST or (chance >= DropRules.CHANCE and luck.without < DropRules.SURE) then
		return nil
	end
	luck.without = 0
	local choice: { Kind } = {}
	for _, kind in DropRules.KINDS do
		if kind ~= luck.last then
			table.insert(choice, kind)
		end
	end
	local kind = choice[math.min(#choice, math.floor(which * #choice) + 1)]
	luck.last = kind
	return kind
end

return DropRules
