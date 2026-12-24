--!strict
-- Small things in the base that work and have no use: mugs, a coffee urn, a radio,
-- the chairs, two light switches and four lockers. This is where they are and how
-- they behave. server/Comforts.luau builds and runs them, client/Comforts.luau shows
-- their prompts and plays the radio.
--
-- They are for the quiet moments only (`Comforts.isQuiet`). An alarm puts every mug
-- down, gets everybody out of their chair and turns the lamps back on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type Kind = "Mug" | "Urn" | "Radio" | "Chair" | "Switch" | "Locker"
export type Switch = { bank: string, name: string, at: CFrame }
export type Locker = { name: string, holds: "Coat" | "Blanket" | "Helmet" | "Empty", at: CFrame }

local Comforts = {}

Comforts.SIPS = 5 -- in a full mug
Comforts.SIP_SECONDS = 2 -- as long as the move
Comforts.CALM_AFTER = 2 -- seconds without trouble before anything can be used
Comforts.PROMPT_DISTANCE = 5.5
Comforts.REACH = 9 -- the server's limit, a little more than the prompt's
Comforts.LEFT_SECONDS = 40 -- a mug left somewhere is back in its place after this
-- The models are made to the size of a real mug, which is lost in a blocky hand.
Comforts.MUG_SCALE = 1.5
Comforts.SEAT_TOP = 1.85 -- the chair's cushion

local WALL = -41.2 -- the face of the armour plate on the left wall
local FRONT = 33.2 -- and on the front wall
local INTO_X = CFrame.Angles(0, -math.pi / 2, 0) -- turns a front from -Z to +X
local TOP = 2.82 -- of a cupboard

-- Between two ribs of the left wall, behind WATER. The way past stays 8 studs wide.
Comforts.CUPBOARDS = {
	CFrame.new(WALL + 0.92, 0, -13.95) * INTO_X,
	CFrame.new(WALL + 0.92, 0, -11.55) * INTO_X,
}
Comforts.URN = CFrame.new(WALL + 0.7, TOP, -14.45) * INTO_X
Comforts.RADIO = CFrame.new(WALL + 0.85, TOP, -11.35) * INTO_X

local LOCKER_DEEP = 1.7
Comforts.LOCKER_SIZE = Vector3.new(1.5, 6.3, LOCKER_DEEP)
Comforts.LOCKERS = {
	{ name = "VANCE", holds = "Coat", at = CFrame.new(WALL + LOCKER_DEEP / 2, 0, -17.5) * INTO_X },
	{ name = "LINDQVIST", holds = "Blanket", at = CFrame.new(WALL + LOCKER_DEEP / 2, 0, -16) * INTO_X },
	{ name = "MERCER", holds = "Helmet", at = CFrame.new(-31.95, 0, FRONT - LOCKER_DEEP / 2) },
	{ name = "", holds = "Empty", at = CFrame.new(-33.45, 0, FRONT - LOCKER_DEEP / 2) },
} :: { Locker }

-- Bank 1 of the ceiling lights is the row by the garage, bank 3 the one by the map.
-- The middle row has no switch, so the hall never goes dark.
Comforts.SWITCHES = {
	{ bank = "3", name = "MAP ROW", at = CFrame.new(WALL + 0.08, 4.6, -7.75) * INTO_X },
	{ bank = "1", name = "GARAGE ROW", at = CFrame.new(-30.45, 4.6, FRONT - 0.08) },
} :: { Switch }

local function station(name: string): CFrame
	for _, info in Config.Stations do
		if info.name == name then
			return CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)
		end
	end
	error(`No station {name}`)
end

-- As Decor.luau places them, and with the front the same way.
function Comforts.chairs(): { CFrame }
	local list = {}
	for _, info in Config.Stations do
		table.insert(list, station(info.name) * CFrame.new(4.2, 0, 4.1) * CFrame.Angles(0, -0.5, 0))
	end
	return list
end

-- Where a mug can stand: `homes` is where each of them starts. `desk` is how high the
-- top of a station's desk is.
function Comforts.mugs(desk: number): { homes: { CFrame }, rests: { CFrame } }
	local homes = {
		CFrame.new(WALL + 1.35, TOP, -13.75) * CFrame.Angles(0, 0.6, 0),
		CFrame.new(WALL + 1.3, TOP, -13.05) * CFrame.Angles(0, -0.4, 0),
		station("POWER") * CFrame.new(2.6, desk, 0.1) * CFrame.Angles(0, 2.4, 0),
		station("AVIATION") * CFrame.new(2.6, desk, 0.1) * CFrame.Angles(0, 2, 0),
	}
	local rests = table.clone(homes)
	table.insert(rests, CFrame.new(WALL + 1.4, TOP, -14.5))
	for _, info in Config.Stations do
		if info.name ~= "POWER" and info.name ~= "AVIATION" then
			table.insert(rests, station(info.name) * CFrame.new(2.6, desk, 0.1) * CFrame.Angles(0, 2.2, 0))
		end
		table.insert(rests, station(info.name) * CFrame.new(-2.6, desk, 0.1) * CFrame.Angles(0, 0.8, 0))
	end
	return { homes = homes, rests = rests }
end

-- What the radio does next, and what the prompt says about it. 0 is off.
Comforts.CHANNELS = 2
-- Music, then voices on short wave that nobody can make out.
Comforts.RADIO_WORDS = { [0] = "Turn it on", [1] = "Turn the dial", [2] = "Turn it off" } :: { [number]: string }

local function isEmpty(value: unknown): boolean
	return value == nil or value == "" or value == "[]"
end

-- True when nothing at all is asked of the crew. `get` reads one of the round's
-- attributes. A hunting day is one long "Assault", so there it is the gap between two
-- alarms, and not while the phone rings. `time` is the server's. Whatever puts a line
-- at the top of the screen (client/CrisisHud.luau) ends the quiet.
function Comforts.isQuiet(get: (name: string) -> unknown, time: number): boolean
	local blind = get("Blind")
	if not isEmpty(get("Crises")) or not isEmpty(get("Hazards")) or not isEmpty(get("Outcome")) then
		return false
	elseif type(blind) == "number" and blind > time then
		return false
	elseif not isEmpty(get("Hunt")) then
		return isEmpty(get("HuntOrder"))
	end
	return get("State") == "Quiet"
end

return Comforts
