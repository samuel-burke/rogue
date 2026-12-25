--!nocheck
-- Six games of a hunting day (docs/HUNT_DAY.md), played by a hand at a set pace
-- (support/hand.luau): can each one be done, every time? In two files, so that
-- they can run side by side.

local Hand = require("./support/hand")

return function(t)
	Hand.always(t, { "Breakers", "Valves", "Lockout", "Abort" })
end
