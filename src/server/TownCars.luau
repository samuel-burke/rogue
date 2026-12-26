--!strict
-- What stands at the kerbs of the town: military vehicles anybody can drive off in. Samuel,
-- Dec 26: "Can we also make all the model cars in the city driveable? It's not a headline
-- feature. It's just kinda for fun." Modelled in assets/patrol, run by Truck.luau, driven
-- by client/TruckControls.luau. One that is left far away goes back to its place.
--
--   TownCars.add(parent, at, index)   one at `at` (on the ground); false if it has no model
--   TownCars.all()                    each with root, seated, sink, isSunk, placeAt, reset
--   TownCars.reset()                  all home, for a new round

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Props = require(script.Parent.Props)
local Truck = require(script.Parent.Truck)
local TruckRide = require(ReplicatedStorage.Shared.TruckRide)

type Kind = {
	title: string,
	doors: { [string]: any },
	seats: { any },
	half: Vector3,
	size: Vector3, -- the chassis
	cabin: { Vector3 }, -- what you bump into above it: its size and middle
	wheels: { x: number, y: number, z: { number } },
	lamp: Vector3,
	exhaust: Vector3?,
	cargo: Vector3, -- where EON's core stands: on the tail, or on the roof
}

-- `lean`: how far back, in degrees. In the low ones that keeps their heads under the roof.
local function two(x: number, y: number, z: number, lean: number): { any }
	return {
		{ name = "DriverSeat", at = Vector3.new(-x, y, z), turn = 0, door = "DoorL", lean = lean },
		{ name = "PassengerSeat", at = Vector3.new(x, y, z), turn = 0, door = "DoorR", lean = lean },
	}
end
local function pair(prop: string, x: number, y: number, z: number): { [string]: any }
	return {
		DoorL = { prop = prop .. "DoorL", handle = Vector3.new(-x, y, z) },
		DoorR = { prop = prop .. "DoorR", handle = Vector3.new(x, y, z) },
	}
end

local KINDS: { [string]: Kind } = {
	Interceptor = {
		title = "Interceptor",
		doors = pair("Interceptor", 3.2, 2.6, 0),
		seats = two(1.05, 0.56, -0.1, 25),
		half = Vector3.new(3.2, 3, 6.7),
		size = Vector3.new(5.8, 1.4, 12.8),
		cabin = { Vector3.new(5, 2, 7), Vector3.new(0, 3.6, 0.8) },
		wheels = { x = 2.52, y = 1.22, z = { -4.15, 4.15 } },
		lamp = Vector3.new(1.55, 1.6, -6.7),
		cargo = Vector3.new(0, 3.36, 5.3),
	},
	Scout = {
		title = "Scout truck",
		doors = pair("Scout", 3.1, 3.4, -0.4),
		seats = two(0.95, 2.3, 0, 8),
		half = Vector3.new(3.3, 4.2, 6.9),
		size = Vector3.new(6, 1.5, 13.2),
		cabin = { Vector3.new(5.2, 3, 4.4), Vector3.new(0, 4.7, -0.6) },
		wheels = { x = 2.55, y = 1.55, z = { -4.05, 4.05 } },
		lamp = Vector3.new(2, 3.1, -6.6),
		exhaust = Vector3.new(-2.2, 1.7, 6.6),
		cargo = Vector3.new(0, 3, 4.9),
	},
	Carrier = {
		title = "Troop carrier",
		doors = pair("Carrier", 3.2, 3.4, -2),
		seats = two(0.9, 2.2, -0.9, 8),
		half = Vector3.new(3.3, 4.4, 6.8),
		size = Vector3.new(6.2, 1.5, 12.8),
		cabin = { Vector3.new(5.6, 3.2, 10.4), Vector3.new(0, 4.7, 0.9) },
		wheels = { x = 2.6, y = 1.4, z = { -4.35, 1.55, 4.75 } },
		lamp = Vector3.new(1.85, 3, -6.6),
		exhaust = Vector3.new(2.5, 2, 6.5),
		cargo = Vector3.new(0, 6.88, 4.5),
	},
	-- Four doors, four seats (Samuel, Dec 26: instead of the one with the canopy).
	Warden = {
		title = "Armored car",
		doors = pair("Warden", 3.2, 3.2, -0.5),
		seats = two(1, 1.8, -0.35, 12),
		half = Vector3.new(3.3, 4, 6.8),
		size = Vector3.new(6, 1.5, 13),
		cabin = { Vector3.new(5.2, 2.6, 8.6), Vector3.new(0, 4.4, 1.4) },
		wheels = { x = 2.6, y = 1.5, z = { -4.15, 4.15 } },
		lamp = Vector3.new(1.85, 2.9, -6.7),
		exhaust = Vector3.new(-1.75, 1.45, 6.5),
		cargo = Vector3.new(0, 6.5, 2.5),
	},
}
do
	local warden = KINDS.Warden
	for side, name in { [-1] = "BackL", [1] = "BackR" } do
		warden.doors[name] = { prop = if side < 0 then "WardenRearL" else "WardenRearR", handle = Vector3.new(side * 3.2, 3.2, 1.8) }
		table.insert(warden.seats, { name = "PassengerSeat", at = Vector3.new(side, 1.9, 2.4), turn = 0, door = name, lean = 12 })
	end
end
do
	local carrier = KINDS.Carrier
	carrier.doors.RearL = { prop = "CarrierRearL", handle = Vector3.new(0, 3.4, 6.7), also = "RearR" }
	for _, z in { 4, 1.6 } do
		for side = -1, 1, 2 do
			table.insert(carrier.seats, { name = "BenchSeat", at = Vector3.new(side * 1.3, 2.1, z), turn = side * 90, door = "RearL" })
		end
	end
end
local ORDER = { "Interceptor", "Scout", "Carrier", "Warden" }

local TownCars = {}
local cars: { Truck.Handle } = {}

function TownCars.add(parent: Instance, at: CFrame, index: number): boolean
	local name = ORDER[(index - 1) % #ORDER + 1]
	if not Props.has(name .. "Body") or not Props.has(name .. "Wheel") then
		return false
	end
	local kind = KINDS[name]
	local wheels: { Vector3 } = {}
	for _, z in kind.wheels.z do
		table.insert(wheels, Vector3.new(-kind.wheels.x, kind.wheels.y, z))
		table.insert(wheels, Vector3.new(kind.wheels.x, kind.wheels.y, z))
	end
	local spec: any = table.clone(kind :: any)
	spec.kind, spec.prop, spec.start, spec.shape = name, name, at, TruckRide.SHAPES[name]
	spec.wheels, spec.radius = wheels, kind.wheels.y
	table.insert(cars, Truck.add(spec, parent))
	return true
end

function TownCars.all(): { Truck.Handle }
	return cars
end

function TownCars.reset()
	for _, car in cars do
		car.reset()
	end
end

-- Whoever sits in one of them.
function TownCars.seated(): number
	local count = 0
	for _, car in cars do
		count += #car.seated()
	end
	return count
end

return TownCars
