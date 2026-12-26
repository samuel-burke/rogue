--!strict
-- Down for the day, and up again (server/Downed.luau). No `game` in here.

local DownRules = {}

-- Seconds of somebody's hands. In a wave whoever helps loses about 25 health a second (two
-- real clients, Dec 26): at 5 it killed them both, every time.
DownRules.HOLD = 3
DownRules.DAZED = 2.5 -- seconds in which nothing hurts whoever has just been got up
DownRules.REACH = 9
DownRules.HEALTH = 0.5 -- of what they had
DownRules.LOST_AFTER = 3 -- seconds with nobody standing, and the day is over
DownRules.FOUND = Vector3.new(0, 1.2, 50) -- where those lie that the river took
DownRules.SEES_AFTER = 2.4 -- seconds until they see the others

-- No place for anybody to get to.
function DownRules.isLost(at: Vector3): boolean
	return at.Y < -7 and (math.abs(at.X) > 90 or math.abs(at.Z) > 90)
end

-- Whom somebody who is down looks at next.
function DownRules.next(list: { any }, now: any?): any?
	if #list == 0 then
		return nil
	end
	local at = if now then table.find(list, now) else nil
	return list[(at or 0) % #list + 1]
end

return DownRules
