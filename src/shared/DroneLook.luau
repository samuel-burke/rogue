--!strict
-- Which of the models of assets/air a drone wears, and where its rotors, its gun and
-- its claws are on it. The numbers are those of FIT, CLAW and `hinge` in
-- assets/air/build_air.py: tests_pure/air_models.spec.luau compares them. The server
-- (server/DroneBody.luau) puts them on, and each client turns them
-- (client/DroneFigure.luau).
--
-- No `game` in here.

-- The way a rotor turns is 1 or -1, `large` is how much larger than its mesh it is.
export type Rotor = { prop: "AirRotor" | "AirFan", at: Vector3, large: number, way: number }
export type Look = { prop: string, rotors: { Rotor }, gun: Vector3?, claws: number? }

local DroneLook = {}

DroneLook.TAG = "DroneFigure" -- on a drone that wears one of these
DroneLook.SPAN = { AirRotor = 1, AirFan = 0.74 } -- how wide a rotor is for a size of 1

local function square(across: number, high: number, large: number): { Rotor }
	local list: { Rotor } = {}
	for _, at in { { 1, 1 }, { 1, -1 }, { -1, -1 }, { -1, 1 } } do
		table.insert(list, { prop = "AirRotor", at = Vector3.new(at[1] * across, high, at[2] * across), large = large, way = at[1] * at[2] })
	end
	return list
end

local function around(count: number, across: number, high: number, large: number): { Rotor }
	local list: { Rotor } = {}
	for index = 0, count - 1 do
		local turn = index / count * math.pi * 2
		table.insert(list, { prop = "AirRotor", at = Vector3.new(math.sin(turn) * across, high, math.cos(turn) * across), large = large, way = if index % 2 == 0 then 1 else -1 })
	end
	return list
end

local function pair(prop: "AirRotor" | "AirFan", side: number, high: number, z: number, large: number, way: number): { Rotor }
	return {
		{ prop = prop, at = Vector3.new(side, high, z), large = large, way = way },
		{ prop = prop, at = Vector3.new(-side, high, z), large = large, way = -way },
	}
end

local ram = pair("AirRotor", 0.66, 0.195, -0.3, 0.96, 1)
for _, rotor in pair("AirRotor", 0.66, 0.195, 0.78, 0.96, -1) do
	table.insert(ram, rotor)
end

-- By what the drone is up to (its Kind, in server/Sortie.luau), or the name of the older
-- model that it wears without these (server/Drones.luau).
local LOOKS: { [string]: Look } = {
	Guns = { prop = "AirGun", rotors = square(0.88, 0.285, 1.28), gun = Vector3.new(0, -0.36, -0.3) },
	Swarm = { prop = "AirMagnet", rotors = square(0.94, 0.265, 1.16), claws = 4 },
	Bombs = { prop = "AirBombs", rotors = around(6, 1.03, 0.21, 0.98) },
	Ram = { prop = "AirRam", rotors = ram },
	BomberDrone = { prop = "AirBomber", rotors = pair("AirFan", 0.8, 0.02, 0.1, 1, 1) },
	SpyDrone = { prop = "AirSpy", rotors = pair("AirFan", 0.87, 0.1, 0.1, 1.06, 1) },
}
DroneLook.LOOKS = LOOKS

-- The crew's own (server/Kite.luau, assets/industry/kite.py): not one of EON's.
DroneLook.KITE = { prop = "KiteDrone", rotors = square(1.16, 0.34, 1.62) } :: Look

function DroneLook.of(look: string?): Look
	return if look == "Kite" then DroneLook.KITE else LOOKS[look or "Ram"] or LOOKS.Ram
end

-- The hinge of a claw, from the middle of the drone. It hangs down, its tip to the middle.
function DroneLook.claw(index: number): CFrame
	return CFrame.Angles(0, math.rad(45 + 90 * (index - 1)), 0) * CFrame.new(0, -0.13, -0.4)
end

DroneLook.OPEN = math.rad(32) -- a claw on the way to the car

-- Which way the gun looks, as pitch and yaw from the front, no further than its mount goes.
function DroneLook.aim(way: Vector3): (number, number)
	local flat = math.sqrt(way.X * way.X + way.Z * way.Z)
	return math.clamp(math.atan2(way.Y, flat), math.rad(-65), math.rad(12)), math.clamp(math.atan2(-way.X, -way.Z), math.rad(-170), math.rad(170)) -- it hangs on a ring
end

return DroneLook
