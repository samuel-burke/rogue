--!strict
-- What goes on in one of EON's drones that goes after the car, so that no two fly alike.
-- Samuel, Dec 25: "I want the ai in all the bots to feel real life and a little
-- unpredictable". server/Sortie.luau asks it. The walkers' is MindRules.luau.
--
--   EAGER   strikes sooner, holds steady
--   NERVOUS weaves a lot, jumps aside when it is hit, hangs back after one near it falls
--   CUNNING goes for the car and pulls up, and means it the next time
--
-- What warns of a strike stays as it was: the line, the lamps, the marks on the road.
-- No `game` in here.

export type Temper = "Eager" | "Nervous" | "Cunning"
export type Mind = { temper: Temper, phase: number, quick: number, jinkTill: number, jink: Vector3, hasFeinted: boolean, backTill: number }
type Nature = { sway: number, wait: number, jink: number, feint: number, shy: number }

local FlyRules = {}

FlyRules.TEMPERS = { "Eager", "Nervous", "Cunning" } :: { Temper }
FlyRules.NATURES = {
	Eager = { sway = 0.6, wait = 0.8, jink = 0.35, feint = 0.05, shy = 0.1 },
	Nervous = { sway = 1.5, wait = 1.15, jink = 1, feint = 0.1, shy = 0.8 },
	Cunning = { sway = 1, wait = 1, jink = 0.6, feint = 0.55, shy = 0.3 },
} :: { [Temper]: Nature }
FlyRules.WIDE = Vector3.new(2.4, 1.5, 2.4) -- studs it weaves, times its sway
FlyRules.JINK, FlyRules.JINKS = 9, 0.55 -- studs aside, for so many seconds
FlyRules.BACK, FlyRules.BACKS = 11, 1.6 -- studs higher, for so long, when one near it falls
FlyRules.LUFT = 11 -- a feint passes this far over the roof
FlyRules.FEINT_REST = 0.9 -- and the real one comes so soon after it

function FlyRules.new(random: Random, temper: Temper?): Mind
	return {
		temper = temper or FlyRules.TEMPERS[random:NextInteger(1, #FlyRules.TEMPERS)],
		phase = random:NextNumber(0, 60),
		quick = random:NextNumber(0.8, 1.25),
		jinkTill = 0,
		jink = Vector3.zero,
		hasFeinted = false,
		backTill = 0,
	}
end

-- Where it is besides where it wants to be. Never the same twice, and never a jump.
function FlyRules.sway(mind: Mind, clock: number): Vector3
	local t = clock * mind.quick + mind.phase
	local much = FlyRules.NATURES[mind.temper].sway
	local at = Vector3.new(math.sin(t * 1.3) + math.sin(t * 2.9 + 1) * 0.5, math.sin(t * 1.9 + 2) + math.sin(t * 0.7) * 0.5, math.sin(t * 1.1 + 4) + math.sin(t * 2.3) * 0.5) / 1.5
	at = at * FlyRules.WIDE * much
	if clock < mind.jinkTill then
		at += mind.jink
	end
	if clock < mind.backTill then
		at += Vector3.new(0, FlyRules.BACK, 0)
	end
	return at
end

-- It is hit, and not down yet. Whether it jumps aside.
function FlyRules.struck(mind: Mind, clock: number, random: Random): boolean
	if random:NextNumber() >= FlyRules.NATURES[mind.temper].jink then
		return false
	end
	local turn = random:NextNumber(0, math.pi * 2)
	mind.jink = Vector3.new(math.cos(turn), 0.35, math.sin(turn)) * FlyRules.JINK
	mind.jinkTill = clock + FlyRules.JINKS
	return true
end

-- Another one has just been shot down. Whether it hangs back for a moment.
function FlyRules.saw(mind: Mind, clock: number, random: Random): boolean
	if random:NextNumber() >= FlyRules.NATURES[mind.temper].shy then
		return false
	end
	mind.backTill = clock + FlyRules.BACKS
	return true
end

-- So long until it strikes again, where all of them used to wait `base`.
function FlyRules.wait(mind: Mind, base: number, random: Random): number
	return base * FlyRules.NATURES[mind.temper].wait * random:NextNumber(0.75, 1.35)
end

-- Whether this dive is only for show. Never two in a row.
function FlyRules.feints(mind: Mind, random: Random): boolean
	mind.hasFeinted = not mind.hasFeinted and random:NextNumber() < FlyRules.NATURES[mind.temper].feint
	return mind.hasFeinted
end

return FlyRules
