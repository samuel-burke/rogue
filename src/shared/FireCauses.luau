--!strict
-- Why something is on fire. A fire never starts by itself: something the crew
-- can see has failed first. It sparks, then it smokes, and only then it burns,
-- and foam on it before that is the end of it.
--
--   a lost strike     its own console shorts out or its server fries
--   a power surge     FIRESTORM, or a drone hitting the transformers outside
--   a blast           a fuel cell or a drone's bomb, where it went off
--
-- server/Hazards.luau lights them, client/HazardHud.luau says which it is.
-- Places come from `Base.Burns` once the bigger base is on.
--
-- No `game` in here, so tests_pure/fires.spec.luau can check it all.

export type Cause = "Surge" | "Server" | "Short" | "Overheat" | "Blast"
export type Box = { x0: number, x1: number, z0: number, z1: number }
type Look = {
	title: string, -- two words at most, for the marker
	isSudden: boolean, -- burning at once, with no smoke first
}

local FireCauses = {}

FireCauses.LOOKS = {
	Surge = { title = "POWER SURGE", isSudden = false },
	Server = { title = "FRIED SERVER", isSudden = false },
	Short = { title = "SHORT CIRCUIT", isSudden = false },
	Overheat = { title = "OVERHEATED", isSudden = false },
	Blast = { title = "BLAST FIRE", isSudden = true },
} :: { [Cause]: Look }

-- What losing each strike does to the machine it was on. The rest cost what
-- they always did, and nothing burns: a phishing mail sets fire to nothing.
local STRIKES: { [string]: Cause } = {
	Breakers = "Surge",
	Router = "Surge",
	Splice = "Short",
	Override = "Server",
	OverrideTwo = "Server",
	Reboot = "Server",
	Flood = "Overheat", -- the DDOS, not the water
	Pressure = "Overheat", -- no coolant
	Faces = "Blast",
	Disarm = "Blast",
}

-- The consoles with something behind them that can burn. Not the water room,
-- and not the radar desk: the same list as Base.Burns.
FireCauses.SITES = { "POWER", "FUSES", "COOLANT", "FOOD", "AIR", "RELAY", "SILOS", "DOORS" }

function FireCauses.ofStrike(kind: string): Cause?
	return STRIKES[kind]
end

function FireCauses.canBurn(site: string): boolean
	return table.find(FireCauses.SITES, site) ~= nil
end

function FireCauses.title(cause: string?): string?
	local look = if cause then FireCauses.LOOKS[cause :: Cause] else nil
	return if look then look.title else nil
end

-- Seconds of sparks and smoke before it burns. One person has further to run.
function FireCauses.warning(cause: Cause, crew: number): number
	if FireCauses.LOOKS[cause].isSudden then
		return 0
	end
	return if crew <= 1 then 9 elseif crew <= 3 then 7 else 6
end

-- How many flames it starts with, and how many it can grow to.
function FireCauses.size(crew: number): (number, number)
	return math.clamp(crew, 1, 4), math.min(9, 3 + crew)
end

-- The next machine to go in a surge: never one that is burning or was last.
-- `roll` is from 0 to 1.
function FireCauses.pickSite(roll: number, busy: { [string]: boolean }, last: string?): string?
	local free = {}
	for _, name in FireCauses.SITES do
		if not busy[name] and name ~= last then
			table.insert(free, name)
		end
	end
	return if #free > 0 then free[math.clamp(math.floor(roll * #free) + 1, 1, #free)] else nil
end

-- FOAM ------------------------------------------------------------------------

export type Smoulder = {
	left: number, -- seconds until it burns
	foam: number, -- seconds of foam on it so far
	need: number,
}
export type Turn = "Smoking" | "Burning" | "Out"

local FOAM_SECONDS = 0.7

function FireCauses.smoulder(cause: Cause, crew: number): Smoulder
	return { left = FireCauses.warning(cause, crew), foam = 0, need = FOAM_SECONDS }
end

-- `cans` is how many are spraying it. Foam holds it back as well.
function FireCauses.step(state: Smoulder, dt: number, cans: number): Turn
	if cans > 0 then
		state.foam += dt * cans
		if state.foam >= state.need then
			return "Out"
		end
	else
		state.left -= dt
	end
	return if state.left <= 0 then "Burning" else "Smoking"
end

-- KEEPING IT IN ITS ROOM ---------------------------------------------------------

FireCauses.HALL = { x0 = -37, x1 = 37, z0 = -30, z1 = 30 } :: Box

-- The nearest point inside the box, at the same height.
function FireCauses.within(box: Box, x: number, z: number): (number, number)
	return math.clamp(x, box.x0, box.x1), math.clamp(z, box.z0, box.z1)
end

return FireCauses
