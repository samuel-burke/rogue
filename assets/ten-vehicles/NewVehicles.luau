--!strict
-- GENERATED from the ten models (rogue-vehicles, blender/specs.py): sizes, wheels, seats and doors are measured, in studs,
-- from the floor under the middle, front -Z, as TownCars.luau has them. The feel (handling, gearbox) is a first guess to be
-- tuned by driving. Nobody has driven these numbers in Roblox yet.
--
-- Two things TownCars does not know yet: `walls` (a list where it has one `cabin`) and `alsoProp`.
-- `soft`: how much of the loss off the road it takes, 1 like the roadster, 0 none. `steerIn`: to full lock, a second.

return {
	Packer = {
		title = "Packer",
		doors = {
			DoorL = { prop = "PackerDoorL", handle = Vector3.new(-4.2, 4.27, -0.39) },
			DoorR = { prop = "PackerDoorR", handle = Vector3.new(4.2, 4.27, -0.39) },
			Tailgate = { prop = "PackerGate", handle = Vector3.new(0, 3.23, 7.78) },
		},
		seats = {
			{ name = "DriverSeat", at = Vector3.new(-1.45, 2.32, -0.09), turn = 0, door = "DoorL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.45, 2.32, -0.09), turn = 0, door = "DoorR", lean = 6 },
		},
		half = Vector3.new(3.87, 5.34, 8.3), -- from the root: side, roof, end
		size = Vector3.new(6.66, 1.6, 15.6), -- the chassis box, its middle 2.4 up
		walls = { { Vector3.new(6.2, 0.69, 15.27), Vector3.new(0, 3.55, 0.09) }, { Vector3.new(5.58, 3.11, 3.3), Vector3.new(0, 5.45, -0.15) } }, -- size and middle: hood height, then the cab
		wheels = { x = 2.95, y = 1.5, z = { -4.75, 4.75 } },
		lamp = Vector3.new(2.4, 3.3, -8.31),
		hood = Vector3.new(0, 1.59, -5.61), -- where smoke and fire come out, from the root
		cargo = Vector3.new(0, 2.6, 6.19), -- where EON's core stands
		handling = {
			top = 92, most = 108, reverse = 26, launch = 80, braking = 125, yaw = 2.7, pull = 165, grip = 7.2,
			driftFrom = 42, driftTo = 29, driftGrip = 2.1, lean = 1.2, soft = 0.9, steerIn = 7,
			ride = 2.4, x = 2.95, front = -4.75, back = 4.75, step = 2.75,
		},
		gearbox = { motor = "Electric", tops = { 110 }, idle = 0, red = 12000, upHalf = 0, upFull = 0, down = 0, shift = 0, spin = 14 },
	},
	Ridgeback = {
		title = "Ridgeback",
		doors = {
			DoorL = { prop = "RidgebackDoorL", handle = Vector3.new(-3.29, 3.85, 0.07) },
			DoorR = { prop = "RidgebackDoorR", handle = Vector3.new(3.29, 3.85, 0.07) },
			Tailgate = { prop = "RidgebackGate", handle = Vector3.new(0, 4.13, 7.32) },
		},
		seats = {
			{ name = "DriverSeat", at = Vector3.new(-1.4, 3.06, -0.14), turn = 0, door = "DoorL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.4, 3.06, -0.14), turn = 0, door = "DoorR", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(-1.4, 3.06, 2.57), turn = 0, door = "DoorL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.4, 3.06, 2.57), turn = 0, door = "DoorR", lean = 6 },
		},
		half = Vector3.new(3.95, 4.51, 7.53), -- from the root: side, roof, end
		size = Vector3.new(6.79, 1.6, 14.16), -- the chassis box, its middle 2.68 up
		walls = { { Vector3.new(6.32, 0.57, 13.86), Vector3.new(0, 3.77, -0.19) }, { Vector3.new(5.69, 2.85, 5.2), Vector3.new(0, 5.48, 0.8) } }, -- size and middle: hood height, then the cab
		wheels = { x = 3.1, y = 1.78, z = { -4.15, 4.15 } },
		lamp = Vector3.new(2.45, 3.3, -7.82),
		hood = Vector3.new(0, 1.47, -5.12), -- where smoke and fire come out, from the root
		exhaust = Vector3.new(-2.17, 1.5, 6.74), -- under the tail; move it to where it looks right on the model
		cargo = Vector3.new(0, 4.6, 5.14), -- where EON's core stands
		handling = {
			top = 90, most = 106, reverse = 26, launch = 42, braking = 118, yaw = 2.45, pull = 142, grip = 6.2,
			driftFrom = 38, driftTo = 27, driftGrip = 2.4, lean = 1.7, soft = 0.35, steerIn = 6,
			ride = 2.68, x = 3.1, front = -4.15, back = 4.15, step = 3.03,
		},
		gearbox = { motor = "Petrol", tops = { 20, 36, 54, 74, 100 }, idle = 750, red = 5200, upHalf = 3300, upFull = 4800, down = 1700, shift = 0.28, spin = 7 },
	},
	Bulwark = {
		title = "Bulwark",
		doors = {
			DoorL = { prop = "BulwarkDoorL", handle = Vector3.new(-4.97, 5.8, -4.38) },
			DoorR = { prop = "BulwarkDoorR", handle = Vector3.new(4.97, 5.8, -4.38) },
			Ramp = { prop = "BulwarkRamp", handle = Vector3.new(0, 3.84, 12.05) },
		},
		seats = {
			{ name = "DriverSeat", at = Vector3.new(-1.55, 3.65, -3.8), turn = 0, door = "DoorL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.55, 3.65, -3.8), turn = 0, door = "DoorR", lean = 6 },
			{ name = "BenchSeat", at = Vector3.new(-1.47, 2.75, 8.78), turn = -90, door = "Ramp", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(1.47, 2.75, 8.78), turn = 90, door = "Ramp", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(-1.47, 2.75, 6.36), turn = -90, door = "Ramp", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(1.47, 2.75, 6.36), turn = 90, door = "Ramp", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(-1.47, 2.75, 3.94), turn = -90, door = "Ramp", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(1.47, 2.75, 3.94), turn = 90, door = "Ramp", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(-1.47, 2.75, 1.52), turn = -90, door = "Ramp", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(1.47, 2.75, 1.52), turn = 90, door = "Ramp", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(-1.47, 2.75, -0.9), turn = -90, door = "Ramp", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(1.47, 2.75, -0.9), turn = 90, door = "Ramp", lean = 0 },
		},
		half = Vector3.new(4.67, 6.38, 12.28), -- from the root: side, roof, end
		size = Vector3.new(8.03, 1.6, 23.1), -- the chassis box, its middle 2.75 up
		walls = { { Vector3.new(7.47, 0.98, 22.6), Vector3.new(0, 4.04, -0.1) }, { Vector3.new(6.72, 4.07, 18.2), Vector3.new(0, 6.57, 2.5) } }, -- size and middle: hood height, then the cab
		wheels = { x = 3.78, y = 1.85, z = { -8.15, -4.05, 3.05, 7.25 } },
		lamp = Vector3.new(2.89, 3.3, -12.48),
		hood = Vector3.new(0, 1.88, -9.78), -- where smoke and fire come out, from the root
		exhaust = Vector3.new(-2.57, 1.5, 11.59), -- under the tail; move it to where it looks right on the model
		cargo = Vector3.new(0, 9.03, 9.99), -- where EON's core stands
		handling = {
			top = 64, most = 82, reverse = 16, launch = 20, braking = 78, yaw = 1.25, pull = 80, grip = 7,
			driftFrom = 50, driftTo = 36, driftGrip = 3.2, lean = 1.5, soft = 0.5, steerIn = 3.4,
			ride = 2.75, x = 3.78, front = -8.15, back = 7.25, step = 3.1,
		},
		gearbox = { motor = "Diesel", tops = { 10, 20, 32, 44, 57, 73 }, idle = 600, red = 2400, upHalf = 1700, upFull = 2200, down = 1100, shift = 0.45, spin = 3.5 },
	},
	Longhaul = {
		title = "Longhaul",
		doors = {
			DoorL = { prop = "LonghaulDoorL", handle = Vector3.new(-4.67, 6.24, -6.67) },
			DoorR = { prop = "LonghaulDoorR", handle = Vector3.new(4.67, 6.24, -6.67) },
			RearL = { prop = "LonghaulGateL", handle = Vector3.new(0, 5.94, 10.34), also = "RearR", alsoProp = "LonghaulGateR" },
		},
		seats = {
			{ name = "DriverSeat", at = Vector3.new(-1.75, 4.5, -6.25), turn = 0, door = "DoorL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.75, 4.5, -6.25), turn = 0, door = "DoorR", lean = 6 },
			{ name = "BenchSeat", at = Vector3.new(-1.14, 4.92, 7.7), turn = 90, door = "RearL", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(1.14, 4.92, 7.7), turn = -90, door = "RearL", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(-1.14, 4.92, 5.55), turn = 90, door = "RearL", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(1.14, 4.92, 5.55), turn = -90, door = "RearL", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(-1.14, 4.92, 3.4), turn = 90, door = "RearL", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(1.14, 4.92, 3.4), turn = -90, door = "RearL", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(-1.14, 4.92, 1.25), turn = 90, door = "RearL", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(1.14, 4.92, 1.25), turn = -90, door = "RearL", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(-1.14, 4.92, -0.9), turn = 90, door = "RearL", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(1.14, 4.92, -0.9), turn = -90, door = "RearL", lean = 0 },
		},
		half = Vector3.new(4.24, 6.96, 11.11), -- from the root: side, roof, end
		size = Vector3.new(7.29, 1.6, 20.88), -- the chassis box, its middle 2.75 up
		walls = { { Vector3.new(6.78, 1.35, 20.43), Vector3.new(0, 4.22, 0.16) }, { Vector3.new(6.1, 4.4, 19.4), Vector3.new(0, 7.1, 0.3) } }, -- size and middle: hood height, then the cab
		wheels = { x = 3.35, y = 1.85, z = { -6.9, 3.4, 7.3 } },
		lamp = Vector3.new(2.63, 3.3, -11.05),
		hood = Vector3.new(0, 2.25, -8.35), -- where smoke and fire come out, from the root
		exhaust = Vector3.new(-2.33, 1.5, 10.66), -- under the tail; move it to where it looks right on the model
		cargo = Vector3.new(0, 9.61, 9.06), -- where EON's core stands
		handling = {
			top = 68, most = 84, reverse = 16, launch = 18, braking = 72, yaw = 1.2, pull = 74, grip = 6.4,
			driftFrom = 46, driftTo = 33, driftGrip = 2.9, lean = 1.9, soft = 0.8, steerIn = 3,
			ride = 2.75, x = 3.35, front = -6.9, back = 7.3, step = 3.1,
		},
		gearbox = { motor = "Diesel", tops = { 9, 18, 29, 42, 57, 76 }, idle = 600, red = 2300, upHalf = 1600, upFull = 2100, down = 1050, shift = 0.5, spin = 3.2 },
	},
	Anvil = {
		title = "Anvil",
		doors = {
			DoorL = { prop = "AnvilDoorL", handle = Vector3.new(-4.65, 4.38, -1) },
			DoorR = { prop = "AnvilDoorR", handle = Vector3.new(4.65, 4.38, -1) },
			Tailgate = { prop = "AnvilGate", handle = Vector3.new(0, 4.07, 9.19) },
			BackL = { prop = "AnvilRearDoorL", handle = Vector3.new(-4.14, 4.44, 2.17) },
			BackR = { prop = "AnvilRearDoorR", handle = Vector3.new(4.14, 4.44, 2.17) },
		},
		seats = {
			{ name = "DriverSeat", at = Vector3.new(-1.6, 2.55, -0.7), turn = 0, door = "DoorL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.6, 2.55, -0.7), turn = 0, door = "DoorR", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(-1.6, 2.55, 1.8), turn = 0, door = "BackL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.6, 2.55, 1.8), turn = 0, door = "BackR", lean = 6 },
		},
		half = Vector3.new(4.35, 5.23, 9.38), -- from the root: side, roof, end
		size = Vector3.new(7.48, 1.6, 17.62), -- the chassis box, its middle 2.75 up
		walls = { { Vector3.new(6.96, 0.47, 17.25), Vector3.new(0, 3.78, 0.16) }, { Vector3.new(6.26, 3.68, 6.2), Vector3.new(0, 5.86, 0.3) } }, -- size and middle: hood height, then the cab
		wheels = { x = 3.55, y = 1.85, z = { -5.4, 5.3 } },
		lamp = Vector3.new(2.7, 3.3, -9.31),
		hood = Vector3.new(0, 1.37, -6.61), -- where smoke and fire come out, from the root
		cargo = Vector3.new(0, 2.95, 7.34), -- where EON's core stands
		handling = {
			top = 108, most = 124, reverse = 28, launch = 84, braking = 135, yaw = 2.2, pull = 165, grip = 8.2,
			driftFrom = 52, driftTo = 37, driftGrip = 2.6, lean = 0.9, soft = 0.8, steerIn = 5.6,
			ride = 2.75, x = 3.55, front = -5.4, back = 5.3, step = 3.1,
		},
		gearbox = { motor = "Electric", tops = { 62, 126 }, idle = 0, red = 14000, upHalf = 11000, upFull = 13400, down = 4200, shift = 0.14, spin = 12 },
	},
	Unit07 = {
		title = "Unit 07",
		doors = {
			DoorL = { prop = "Unit07DoorL", handle = Vector3.new(-3.3, 3.2, 0.41) },
			DoorR = { prop = "Unit07DoorR", handle = Vector3.new(3.3, 3.2, 0.41) },
		},
		seats = {
			{ name = "DriverSeat", at = Vector3.new(-1.15, 2.32, 0.87), turn = 0, door = "DoorL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.15, 2.32, 0.87), turn = 0, door = "DoorR", lean = 6 },
		},
		half = Vector3.new(4.24, 3.49, 7.62), -- from the root: side, roof, end
		size = Vector3.new(7.3, 1.6, 14.33), -- the chassis box, its middle 2.62 up
		walls = { { Vector3.new(6.79, 0.4, 14.02), Vector3.new(0, 3.38, 0.08) }, { Vector3.new(6.11, 2.55, 5.3), Vector3.new(0, 4.62, 0.75) } }, -- size and middle: hood height, then the cab
		wheels = { x = 3.25, y = 1.72, z = { -4.75, 4.6 } },
		lamp = Vector3.new(2.63, 3.05, -7.64),
		hood = Vector3.new(0, 0.83, -4.94), -- where smoke and fire come out, from the root
		cargo = Vector3.new(0, 4.1, 5.5), -- where EON's core stands
		handling = {
			top = 102, most = 118, reverse = 34, launch = 95, braking = 160, yaw = 3, pull = 200, grip = 9.2,
			driftFrom = 48, driftTo = 34, driftGrip = 2.6, lean = 0.45, soft = 0.6, steerIn = 9,
			ride = 2.62, x = 3.25, front = -4.75, back = 4.6, step = 2.97,
		},
		gearbox = { motor = "Electric", tops = { 120 }, idle = 0, red = 16000, upHalf = 0, upFull = 0, down = 0, shift = 0, spin = 18 },
	},
	Goliath = {
		title = "Goliath",
		doors = {
			DoorL = { prop = "GoliathDoorL", handle = Vector3.new(-4.43, 5.4, -2.25) },
			DoorR = { prop = "GoliathDoorR", handle = Vector3.new(4.43, 5.4, -2.25) },
			Hatch = { prop = "GoliathHatch", handle = Vector3.new(0, 5.07, 9.87) },
		},
		seats = {
			{ name = "DriverSeat", at = Vector3.new(-1.2, 5.55, -1.49), turn = 0, door = "DoorL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.2, 5.55, -1.49), turn = 0, door = "DoorR", lean = 6 },
			{ name = "BenchSeat", at = Vector3.new(-2.05, 3.5, 5), turn = -90, door = "Hatch", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(2.05, 3.5, 5), turn = 90, door = "Hatch", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(-2.05, 3.5, 2.6), turn = -90, door = "Hatch", lean = 0 },
			{ name = "BenchSeat", at = Vector3.new(2.05, 3.5, 2.6), turn = 90, door = "Hatch", lean = 0 },
		},
		half = Vector3.new(5.05, 5.8, 10.83), -- from the root: side, roof, end
		size = Vector3.new(8.69, 1.6, 20.37), -- the chassis box, its middle 3.2 up
		walls = { { Vector3.new(8.08, 1.2, 19.93), Vector3.new(0, 4.6, -0.19) }, { Vector3.new(7.27, 3.6, 13.4), Vector3.new(0, 7, 2.3) } }, -- size and middle: hood height, then the cab
		wheels = { x = 4.6, y = 2.3, z = { -6.6, -0.3, 5.7 } },
		lamp = Vector3.new(3.13, 3.3, -11.13),
		hood = Vector3.new(0, 2.1, -8.43), -- where smoke and fire come out, from the root
		exhaust = Vector3.new(-1.9, 9.4, 7.4), -- the left stack, the right one is at x 1.9
		cargo = Vector3.new(0, 8.9, 8.44), -- where EON's core stands
		handling = {
			top = 58, most = 82, reverse = 15, launch = 25, braking = 80, yaw = 1.15, pull = 72, grip = 7.5,
			driftFrom = 48, driftTo = 35, driftGrip = 3.4, lean = 1.2, soft = 0.15, steerIn = 2.8,
			ride = 3.2, x = 4.6, front = -6.6, back = 5.7, step = 3.55,
		},
		gearbox = { motor = "Diesel", tops = { 15, 29, 45, 66 }, idle = 500, red = 2000, upHalf = 1450, upFull = 1850, down = 900, shift = 0.55, spin = 2.6 },
	},
	Outrider = {
		title = "Outrider",
		doors = {
			DoorL = { prop = "OutriderDoorL", handle = Vector3.new(-4.59, 4.53, -1.82) },
			DoorR = { prop = "OutriderDoorR", handle = Vector3.new(4.6, 4.53, -1.82) },
			Tailgate = { prop = "OutriderGate", handle = Vector3.new(0, 4.07, 7.45) },
			GateTop = { prop = "OutriderGateTop" }, -- opens with the tailgate, see the guide
			BackL = { prop = "OutriderRearDoorL", handle = Vector3.new(-3.98, 4.53, 1.7) },
			BackR = { prop = "OutriderRearDoorR", handle = Vector3.new(3.98, 4.53, 1.7) },
			SpareArm = { prop = "OutriderSpareArm" }, -- opens with the tailgate, see the guide
		},
		seats = {
			{ name = "DriverSeat", at = Vector3.new(-1.5, 2.62, -0.65), turn = 0, door = "DoorL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.5, 2.62, -0.65), turn = 0, door = "DoorR", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(-1.44, 2.73, 1.22), turn = 0, door = "BackL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.44, 2.73, 1.22), turn = 0, door = "BackR", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(0, 2.73, 1.22), turn = 0, door = "BackR", lean = 6 },
		},
		half = Vector3.new(4.18, 6.19, 8.5), -- from the root: side, roof, end
		size = Vector3.new(7.19, 1.6, 15.98), -- the chassis box, its middle 2.68 up
		walls = { { Vector3.new(6.69, 1.2, 15.64), Vector3.new(0, 4.08, -0.31) }, { Vector3.new(6.02, 3.22, 10.4), Vector3.new(0, 6.29, 2.2) } }, -- size and middle: hood height, then the cab
		wheels = { x = 3.42, y = 1.78, z = { -5.15, 3.95 } },
		lamp = Vector3.new(2.59, 3.3, -8.91),
		hood = Vector3.new(0, 2.1, -6.21), -- where smoke and fire come out, from the root
		exhaust = Vector3.new(-2.3, 1.5, 7.59), -- under the tail; move it to where it looks right on the model
		cargo = Vector3.new(0, 8.77, 5.99), -- where EON's core stands
		handling = {
			top = 98, most = 114, reverse = 26, launch = 44, braking = 125, yaw = 2.35, pull = 158, grip = 7.4,
			driftFrom = 46, driftTo = 32, driftGrip = 2.4, lean = 1.4, soft = 0.45, steerIn = 5.6,
			ride = 2.68, x = 3.42, front = -5.15, back = 3.95, step = 3.03,
		},
		gearbox = { motor = "Petrol", tops = { 24, 45, 66, 88, 112 }, idle = 650, red = 5800, upHalf = 3100, upFull = 5300, down = 1700, shift = 0.2, spin = 8 },
	},
	Drover = {
		title = "Drover",
		doors = {
			DoorL = { prop = "DroverDoorL", handle = Vector3.new(-4.6, 4.53, -2.52) },
			DoorR = { prop = "DroverDoorR", handle = Vector3.new(4.6, 4.53, -2.52) },
			Tailgate = { prop = "DroverGate", handle = Vector3.new(0, 3.94, 9) },
			BackL = { prop = "DroverRearDoorL", handle = Vector3.new(-3.98, 4.53, 0.71) },
			BackR = { prop = "DroverRearDoorR", handle = Vector3.new(3.98, 4.53, 0.71) },
		},
		seats = {
			{ name = "DriverSeat", at = Vector3.new(-1.5, 2.62, -1.35), turn = 0, door = "DoorL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.5, 2.62, -1.35), turn = 0, door = "DoorR", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(-1.85, 2.57, 1.01), turn = 0, door = "BackL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.85, 2.57, 1.01), turn = 0, door = "BackR", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(0, 2.57, 1.01), turn = 0, door = "BackR", lean = 6 },
		},
		half = Vector3.new(4.18, 5.29, 9.62), -- from the root: side, roof, end
		size = Vector3.new(7.19, 1.6, 18.09), -- the chassis box, its middle 2.68 up
		walls = { { Vector3.new(6.69, 1.2, 17.71), Vector3.new(0, 4.08, 0.11) }, { Vector3.new(6.02, 3.02, 6.6), Vector3.new(0, 6.19, -0.1) } }, -- size and middle: hood height, then the cab
		wheels = { x = 3.42, y = 1.78, z = { -5.85, 5.05 } },
		lamp = Vector3.new(2.59, 3.3, -9.61),
		hood = Vector3.new(0, 2.1, -6.91), -- where smoke and fire come out, from the root
		exhaust = Vector3.new(-2.3, 1.5, 9.14), -- under the tail; move it to where it looks right on the model
		cargo = Vector3.new(0, 2.9, 7.54), -- where EON's core stands
		handling = {
			top = 96, most = 112, reverse = 25, launch = 48, braking = 120, yaw = 2.15, pull = 148, grip = 6.8,
			driftFrom = 42, driftTo = 30, driftGrip = 2.1, lean = 1.3, soft = 0.55, steerIn = 5,
			ride = 2.68, x = 3.42, front = -5.85, back = 5.05, step = 3.03,
		},
		gearbox = { motor = "Diesel", tops = { 22, 42, 64, 86, 108 }, idle = 700, red = 3800, upHalf = 2300, upFull = 3450, down = 1400, shift = 0.25, spin = 6 },
	},
	Bandit = {
		title = "Bandit",
		doors = {
			DoorL = { prop = "BanditDoorL", handle = Vector3.new(-4.49, 3.88, -1.74) },
			DoorR = { prop = "BanditDoorR", handle = Vector3.new(4.49, 3.88, -1.74) },
			Tailgate = { prop = "BanditGate", handle = Vector3.new(0, 4.33, 8.42) },
			BackL = { prop = "BanditRearDoorL", handle = Vector3.new(-3.75, 3.44, 1.41) },
			BackR = { prop = "BanditRearDoorR", handle = Vector3.new(3.75, 3.44, 1.41) },
		},
		seats = {
			{ name = "DriverSeat", at = Vector3.new(-1.5, 2.96, -1), turn = 0, door = "DoorL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.5, 2.96, -1), turn = 0, door = "DoorR", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(-1.42, 2.89, 1.32), turn = 0, door = "BackL", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(1.42, 2.89, 1.32), turn = 0, door = "BackR", lean = 6 },
			{ name = "PassengerSeat", at = Vector3.new(0, 2.89, 1.32), turn = 0, door = "BackR", lean = 6 },
		},
		half = Vector3.new(4.15, 4.84, 8.35), -- from the root: side, roof, end
		size = Vector3.new(7.14, 1.6, 15.7), -- the chassis box, its middle 2.65 up
		walls = { { Vector3.new(6.64, 1.13, 15.36), Vector3.new(0, 4.02, -0.31) }, { Vector3.new(5.98, 2.62, 10.1), Vector3.new(0, 5.89, 1.85) } }, -- size and middle: hood height, then the cab
		wheels = { x = 3.42, y = 1.75, z = { -5.2, 4.65 } },
		lamp = Vector3.new(2.57, 3.3, -8.76),
		hood = Vector3.new(0, 2.03, -6.06), -- where smoke and fire come out, from the root
		exhaust = Vector3.new(-2.28, 1.5, 7.44), -- under the tail; move it to where it looks right on the model
		cargo = Vector3.new(0, 7.39, 5.84), -- where EON's core stands
		handling = {
			top = 106, most = 122, reverse = 28, launch = 60, braking = 122, yaw = 2.6, pull = 170, grip = 6.4,
			driftFrom = 38, driftTo = 26, driftGrip = 1.9, lean = 1.55, soft = 0.4, steerIn = 6.6,
			ride = 2.65, x = 3.42, front = -5.2, back = 4.65, step = 3,
		},
		gearbox = { motor = "Petrol", tops = { 28, 50, 72, 95, 120 }, idle = 800, red = 6600, upHalf = 3600, upFull = 6200, down = 2100, shift = 0.16, spin = 10 },
	},
} :: { [string]: any }
