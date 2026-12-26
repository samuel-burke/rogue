--!strict
-- One of ours and one of EON's, hand to hand (server/Raid.luau, client/Walkers.luau), in
-- numbers. No `game` in here.
--
-- They run at each other, lock arms and shove each other to and fro. Then one of them is
-- slammed to the ground (Samuel, Dec 26: "pushing each other or slamming each other").

local DuelRules = {}

DuelRules.NEAR = 13 -- studs: this close they go for each other
DuelRules.CLOSE = 0.5 -- seconds until they have hold of each other
DuelRules.HOLDS = 2.4 -- and that they wrestle
DuelRules.SLAM = 0.75 -- the winner's arms come down
DuelRules.REST = 7 -- before one of ours goes for another
DuelRules.GAP = 3.7 -- from middle to middle
DuelRules.THROWN = 32 -- studs a second
DuelRules.COSTS = 0.35 -- of all that one of EON's can take
DuelRules.HURTS = 1 -- of RaidRules.OUR_HITS

-- How often ours wins. A large one is more than it can lift, most of the time.
function DuelRules.wins(isHeavy: boolean, isQuick: boolean, isTough: boolean, roll: number): boolean
	return roll < (if isHeavy then 0.2 elseif isQuick then 0.8 else 0.58) + (if isTough then 0.12 else 0)
end

-- Where the two of them are along their own line after `t` seconds of wrestling: above 0
-- towards EON's, so ours is winning. It ends on the side of whoever wins.
function DuelRules.shove(t: number, seed: number, wins: boolean): number
	local share = math.clamp(t / DuelRules.HOLDS, 0, 1)
	local sway = math.sin(t * 4.2 + seed) * 1.1 * (1 - share * share)
	return sway + (if wins then 1.6 else -1.6) * share * share * share
end

-- WHEN ONE OF THEM HITS SOMEBODY -------------------------------------------------------------
-- They go off their feet, limp, and get up again (client/Knockdown.luau).

DuelRules.DOWN = 1.25 -- seconds
DuelRules.RISE = 0.55
DuelRules.FREE = 4 -- and this long afterwards nobody knocks them down again
DuelRules.FLIES, DuelRules.HEAVY_FLIES = 30, 46 -- studs a second
DuelRules.UP = 22

function DuelRules.knocks(isHeavy: boolean, isQuick: boolean, since: number, roll: number): boolean
	if since < DuelRules.DOWN + DuelRules.RISE + DuelRules.FREE then
		return false
	end
	return isHeavy or roll < (if isQuick then 0.45 else 0.75)
end

-- How limp a body is, 0 to 1, that long after the blow.
function DuelRules.limp(since: number): number
	if since < 0 or since >= DuelRules.DOWN + DuelRules.RISE then
		return 0
	end
	local on = math.clamp(since / 0.1, 0, 1)
	local off = math.clamp((since - DuelRules.DOWN) / DuelRules.RISE, 0, 1)
	return on * (1 - off * off * (3 - 2 * off))
end

return DuelRules
