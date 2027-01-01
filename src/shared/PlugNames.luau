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

-- What command says the first time a crew meets something: what is odd about it, never what to
-- do (Samuel, Dec 24: no instructions). One short line each.
PlugNames.TRAIL_TIPS = {
	Cables = "Three systems, and it has hidden them. Something still has to feed the real ones.",
	Courier = "That small drone keeps going back to something.",
	Blackout = "Everything there hangs on one fuse. The real ones have power of their own.",
} :: { [string]: string }
PlugNames.WAY_TIPS = {
	Bolts = "Those bolts do not light up at random.",
	Tow = "That door is not going to open. There is a hook on it.",
	Crossfire = "Our rounds do nothing to that door. Theirs are heavier.",
	Liar = "Every word it says is a lie, and it needs power to talk.",
	Arms = "Those arms are folded into armor until they strike.",
	Light = "That light is looking for somebody.",
	Battery = "No power in that lock. Not every battery out there is a good one.",
	Breakers = "That lock was built for one load. It does not take an amp more.",
	Mirrors = "That laser is its own. So are the mirrors, and they only move in the dark.",
	Shutters = "That core has to look out to hurt anybody.",
} :: { [string]: string }
PlugNames.SAY = {
	decoy = "Not that one. It was a trap.",
	shuffle = "It has moved the others.",
	free = "It is open. Take it.",
	burnt = "It has burnt out its own lock. Take it.",
	closer = "The rope is too short.",
	faster = "It moved. Not hard enough.",
}

return PlugNames
