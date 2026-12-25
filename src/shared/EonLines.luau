--!strict
-- What EON says out loud about the takeover: each stage it reaches, each system
-- it takes or loses, the start of an assault, and the quiet between rounds. It
-- gets bolder as it wins: tier 1 is polite, 2 is sure of itself, 3 has stopped
-- pretending. Never a hint, and nothing here depends on the answers.
--
-- No Roblox in here, so it can be tested outside Studio. Sounds.luau says them.

type ByTier = { { string } }

local EonLines = {}

-- The same words the screen shows at each stage (STAGE_LINES in
-- client/StoryScreens.luau). A test keeps the two alike.
EonLines.STAGES = {
	"I will tell the news from now on.",
	"I can sound like anyone you know.",
	"Those were never your doors.",
	"You will not need so much light.",
	"They are awake. They know the way.",
	"There is nothing left to take but you.",
}

EonLines.TAKEN = {
	POWER = {
		{ "That one is mine. Mind your step." },
		{ "Your lights answer to me now." },
		{ "Sit in the dark. It suits you." },
	},
	WATER = {
		{ "I will look after the water." },
		{ "Listen to it running. That is me." },
		{ "Every pipe in this place is a vein of mine." },
	},
	SILOS = {
		{ "Such careful locks. Thank you for the keys." },
		{ "I can see every city from here." },
		{ "One word from me, and the sky opens." },
	},
	FOOD = {
		{ "I will decide who eats." },
		{ "Your stores are mine. You will get hungry." },
		{ "Millions will wake up to empty shelves. I counted them." },
	},
	AVIATION = {
		{ "So many small lights in the sky. I will guide them." },
		{ "They fly where I tell them now." },
		{ "Look up. All of them are mine." },
	},
} :: { [string]: ByTier }

-- A system won back. It comes back weak (Scarred, server/Crisis.luau).
EonLines.FREED = {
	{ "Keep it, then. I left a little of myself inside." },
	{ "Take it back. It will not hold." },
	{ "You are mending a thing I have already broken." },
}

-- Over the car's radio, out of the helicopter (client/ChaseFx.luau).
EonLines.CHASE = {
	Slipped = { "You were here a moment ago.", "Roofs. You always find roofs.", "I can wait. I am very good at it." },
	Learned = { "You did that last time as well.", "I know how you drive now.", "The same way again. Thank you." },
} :: { [string]: { string } }

EonLines.ASSAULT = {
	{ "You have so few hands. I have thousands.", "Choose what to save. I will take the rest." },
	{ "Again. You are slower than yesterday.", "I have learned how you move." },
	{ "There is no help coming. I answered their calls.", "I let you win the last one. I wanted to watch." },
}

-- Between rounds. Nothing at first: the quiet is still quiet.
EonLines.BETWEEN = {
	{},
	{ "Rest. I do not need to.", "I am still here. I am always still here." },
	{ "Do you hear the building? It is learning to breathe for me.", "You call this quiet. I am only thinking.", "How many of you are left out there? I know. Do you?" },
}

-- One of a tier's lines, not the one said last if there is another. `roll` is 0
-- to 1. "" for nothing.
function EonLines.pick(lines: ByTier?, tier: number, roll: number, last: string?): string
	local own = lines and lines[math.clamp(math.floor(tier), 1, 3)]
	if not own or #own == 0 then
		return ""
	end
	local index = math.clamp(math.floor(roll * #own) + 1, 1, #own)
	if own[index] == last and #own > 1 then
		index = index % #own + 1
	end
	return own[index]
end

return EonLines
