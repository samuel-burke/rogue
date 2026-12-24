--!strict
-- What the car can go straight through: posts, fences, signs, crates, trees, cars left
-- at the kerb. Each takes a little speed and a little of the hull. Slower than `least`
-- it is as solid as ever. The server (server/Breakables.luau) stands them up again when
-- nobody is near. No `game` in here.

local Breaks = {}

export type Kind = {
	least: number, -- studs a second
	keep: number, -- of the speed
	hull: number,
	kick: number, -- the camera
	throw: number, -- how much of the car's speed the pieces get
	sound: string, -- Foley.luau
	reach: number?, -- how far out from its block the rest of it stands
}

Breaks.KINDS = {
	Post = { least = 26, keep = 0.9, hull = 3, kick = 3, throw = 0.45, sound = "SmashPole", reach = 2.6 },
	Fence = { least = 24, keep = 0.94, hull = 2, kick = 2, throw = 0.6, sound = "SmashFence" },
	Sign = { least = 24, keep = 0.93, hull = 2, kick = 2.5, throw = 0.55, sound = "SmashFence" },
	Panel = { least = 26, keep = 0.88, hull = 4, kick = 3, throw = 0.4, sound = "SmashPole", reach = 1 },
	Crate = { least = 22, keep = 0.93, hull = 2, kick = 2, throw = 0.7, sound = "SmashWood", reach = 0.6 },
	Light = { least = 10, keep = 0.99, hull = 0, kick = 0.5, throw = 0.8, sound = "SmashWood" },
	Tree = { least = 45, keep = 0.62, hull = 9, kick = 7, throw = 0.16, sound = "SmashWood", reach = 2 },
	Car = { least = 40, keep = 0.55, hull = 9, kick = 8, throw = 0.6, sound = "SmashPole", reach = 1 },
} :: { [string]: Kind }

-- The block that is bumped into, by its name.
Breaks.BLOCKS = {
	LampPost = "Post",
	DecorLampPost = "Post",
	CrossingPost = "Post",
	Fence = "Fence",
	FenceWall = "Fence",
	DecorFenceWall = "Fence",
	SolarPanel = "Panel",
	Crate = "Crate",
	DecorCrate = "Crate",
	Trunk = "Tree",
	CarBody = "Car",
} :: { [string]: string }
-- What has none, by the name of its model.
Breaks.LOOSE = { SawhorseProp = "Light", TrafficConeProp = "Light" } :: { [string]: string }

-- Scenery alone never stops the car. EON has to do that.
Breaks.FLOOR = 25
Breaks.BACK = 60 -- seconds until it stands again, if nobody is within
Breaks.CLEAR = 120 -- studs

function Breaks.hull(hull: number, kind: Kind): number
	return if hull <= Breaks.FLOOR then hull else math.max(Breaks.FLOOR, hull - kind.hull)
end

return Breaks
