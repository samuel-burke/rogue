--!strict
-- What EON's three plugs are called, in one table: names, colours, and every line that
-- is said about them. Another set of names is one change, here.
--
-- They are real parts of a military network. STRIKE hits the consoles, RADAR guides
-- the drones, COMMS fakes the calls. The first word is also the id that the rest of the
-- code goes by (HuntDay.luau, Nest.luau). No `game` in here.

export type Name = {
	id: string,
	sign: string, -- on the wall, on its rack and on the box
	color: Color3,
	hurt: string, -- what EON says as it loses it
}

local PlugNames = {}

PlugNames.LIST = {
	{ id = "STRIKE", sign = "STRIKE", color = Color3.fromRGB(255, 150, 60), hurt = "You have my strike system. I do not need it to hurt you." },
	{ id = "RADAR", sign = "RADAR", color = Color3.fromRGB(150, 215, 255), hurt = "I cannot see you. I can still hear you." },
	{ id = "COMMS", sign = "COMMS", color = Color3.fromRGB(190, 120, 255), hurt = "..." },
} :: { Name }

PlugNames.BY = {} :: { [string]: Name }
for _, one in PlugNames.LIST do
	PlugNames.BY[one.id] = one
end

-- What command says the first time a crew meets something. One short line each.
PlugNames.TRAIL_TIPS = {
	Cables = "Three systems, and it has hidden them. Watch the cables: power runs out to the real boxes.",
	Courier = "That small drone looks after the real boxes. See where it stops.",
	Blackout = "Shoot the red fuse on the machine. The real boxes stay lit.",
} :: { [string]: string }
PlugNames.WAY_TIPS = {
	Bolts = "Watch the order the bolts light up. Shoot them in that order.",
	Tow = "That door has to be torn off. Take the hook to the car, then floor it.",
	Crossfire = "Our rounds do nothing to that door. Theirs will. Let a drone aim at you in front of it.",
	Liar = "Every word it says is a lie. The live cable is only lit while it talks.",
	Arms = "Shoot each arm while it strikes. Both have to hang.",
	Light = "Press every switch, and stay out of that light.",
	Battery = "No power in that lock. Bring it a full battery. Look at the gauge first.",
} :: { [string]: string }
PlugNames.SAY = {
	decoy = "Not that one. It was a trap.",
	shuffle = "It has moved the others.",
	free = "It is open. Take it.",
	burnt = "It has burnt out its own lock. Take it.",
	closer = "The rope is too short. Bring the car closer.",
	faster = "Not hard enough. Give the rope some slack and hit it faster.",
}

return PlugNames
