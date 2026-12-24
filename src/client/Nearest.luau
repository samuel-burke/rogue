--!strict
-- One thing to do is marked at a time: the nearest, once the player is close to
-- it. Alarms (CrisisHud.luau) and trouble in the rooms (HazardHud.luau) share
-- that one mark. HazardHud says here what is wrong and where. CrisisHud picks,
-- and puts everything that is further off in the line at the top.
--
-- Not on a hunting day, which has rules of its own.

export type Hazard = {
	id: number,
	kind: string,
	name: string, -- short, for the line
	at: Vector3,
	near: number, -- from how far off it has its mark
	isMine: boolean, -- in this player's hands, so it always has it
	endsAt: number, -- 0 without a clock
	level: number, -- 0 to 1
	color: Color3,
}

return {
	hazards = {} :: { Hazard },
	hazard = nil :: number?, -- the id of the one that has the mark
}
