--!strict
-- Written by tools/war_frames.py from assets/warmachines. FRAME: name, what it hangs on, where.
-- STANCE: how it stands (from a flat pose, in turns of each joint).

local WarFrames: { [string]: { FRAME: { { any } }, STANCE: { [string]: CFrame } } } = {}

WarFrames.Breacher = {
	FRAME = {
		{ "LowerTorso", "", CFrame.new(0, 0, 0) },
		{ "UpperTorso", "LowerTorso", CFrame.new(0, 0.55, 0) },
		{ "Head", "UpperTorso", CFrame.new(0, 3.55, -0.45) },
		{ "RightUpperArm", "UpperTorso", CFrame.new(2.75, 2.75, 0) },
		{ "RightUpperLeg", "LowerTorso", CFrame.new(0.98, -0.26, 0) },
		{ "RightLowerLeg", "RightUpperLeg", CFrame.new(0, -2.684, 0) },
		{ "RightFoot", "RightLowerLeg", CFrame.new(0, -2.684, 0) },
		{ "LeftUpperArm", "UpperTorso", CFrame.new(-2.75, 2.75, 0) },
		{ "LeftUpperLeg", "LowerTorso", CFrame.new(-0.98, -0.26, 0) },
		{ "LeftLowerLeg", "LeftUpperLeg", CFrame.new(0, -2.684, 0) },
		{ "LeftFoot", "LeftLowerLeg", CFrame.new(0, -2.684, 0) },
		{ "RightLowerArm", "RightUpperArm", CFrame.new(0, -2.5, 0) },
		{ "Ram", "RightLowerArm", CFrame.new(0, 0, 0) },
		{ "LeftLowerArm", "LeftUpperArm", CFrame.new(0, -2.5, 0) },
		{ "Shield", "LeftLowerArm", CFrame.new(0, -1.6, -0.5) },
	},
	STANCE = {
		LowerTorso = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9976, 0.0698, 0, -0.0698, 0.9976),
		UpperTorso = CFrame.new(0, 0, 0, 0.9848, -0.0361, 0.1699, 0, 0.9781, 0.2079, -0.1736, -0.2048, 0.9633),
		Head = CFrame.new(0, 0, 0, 0.9976, -0.0121, -0.0687, 0, 0.9848, -0.1736, 0.0698, 0.1732, 0.9824),
		RightUpperArm = CFrame.new(0, 0, 0, 0.9781, -0.1724, -0.1163, 0.2079, 0.8109, 0.547, 0, -0.5592, 0.829),
		RightLowerArm = CFrame.new(0, 0, 0, 1, 0, 0, 0, -0.0349, -0.9994, 0, 0.9994, -0.0349),
		LeftUpperArm = CFrame.new(0, 0, 0, 0.9945, 0.0905, -0.0523, -0.1045, 0.8613, -0.4973, 0, 0.5, 0.866),
		LeftLowerArm = CFrame.new(0, 0, 0, 0.9976, -0.0467, 0.0518, 0.0698, 0.6675, -0.7413, 0, 0.7431, 0.6691),
		Shield = CFrame.new(0, 0, 0, 0.9903, 0.1229, -0.0653, 0, 0.4695, 0.8829, 0.1392, -0.8744, 0.4649),
		RightUpperLeg = CFrame.new(0, 0, 0, 0.9962, -0.0846, -0.0211, 0.0872, 0.9666, 0.241, 0, -0.2419, 0.9703),
		RightLowerLeg = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9703, 0.2419, 0, -0.2419, 0.9703),
		RightFoot = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.848, -0.5299, 0, 0.5299, 0.848),
		LeftUpperLeg = CFrame.new(0, 0, 0, 0.9962, 0.0723, -0.0487, -0.0872, 0.8259, -0.5571, 0, 0.5592, 0.829),
		LeftLowerLeg = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.8829, 0.4695, 0, -0.4695, 0.8829),
		LeftFoot = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9994, 0.0349, 0, -0.0349, 0.9994),
	},
}

WarFrames.Longshot = {
	FRAME = {
		{ "Hips", "", CFrame.new(0, 0, 0) },
		{ "House", "Hips", CFrame.new(0, 1.15, 0) },
		{ "Cannon", "House", CFrame.new(2.35, 1, -0.6) },
		{ "RightThigh", "Hips", CFrame.new(1.55, 0, 0) },
		{ "RightShin", "RightThigh", CFrame.new(0, -3.1, 0) },
		{ "RightHock", "RightShin", CFrame.new(0, -3.1, 0) },
		{ "RightFoot", "RightHock", CFrame.new(0, -1.95, 0) },
		{ "LeftThigh", "Hips", CFrame.new(-1.55, 0, 0) },
		{ "LeftShin", "LeftThigh", CFrame.new(0, -3.1, 0) },
		{ "LeftHock", "LeftShin", CFrame.new(0, -3.1, 0) },
		{ "LeftFoot", "LeftHock", CFrame.new(0, -1.95, 0) },
	},
	STANCE = {
		House = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9998, 0.0175, 0, -0.0175, 0.9998),
		RightThigh = CFrame.new(0, 0, 0, 0.9986, -0.0503, 0.0144, 0.0523, 0.9599, -0.2753, 0, 0.2756, 0.9613),
		RightShin = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.2079, 0.9781, 0, -0.9781, 0.2079),
		RightHock = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.4695, -0.8829, 0, 0.8829, 0.4695),
		LeftThigh = CFrame.new(0, 0, 0, 0.9986, 0.0336, -0.0401, -0.0523, 0.6419, -0.765, 0, 0.766, 0.6428),
		LeftShin = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.2079, 0.9781, 0, -0.9781, 0.2079),
		LeftHock = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.4695, -0.8829, 0, 0.8829, 0.4695),
		LeftFoot = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.829, 0.5592, 0, -0.5592, 0.829),
	},
}

WarFrames.Tracker = {
	FRAME = {
		{ "Hull", "", CFrame.new(0, 0, 0) },
		{ "RightTrack", "Hull", CFrame.new(2.05, 1.05, 0) },
		{ "RightTread", "RightTrack", CFrame.new(0, 0, 0) },
		{ "LeftTrack", "Hull", CFrame.new(-2.05, 1.05, 0) },
		{ "LeftTread", "LeftTrack", CFrame.new(0, 0, 0) },
		{ "Turret", "Hull", CFrame.new(0, 2.35, 0.35) },
		{ "RightBarrels", "Turret", CFrame.new(1.7, 0.95, -0.2) },
		{ "LeftBarrels", "Turret", CFrame.new(-1.7, 0.95, -0.2) },
		{ "Mast", "Turret", CFrame.new(0, 1.55, 0.75) },
	},
	STANCE = {
		Turret = CFrame.new(0, 0, 0, 0.9135, 0, -0.4067, 0, 1, 0, 0.4067, 0, 0.9135),
		Mast = CFrame.new(0, 0, 0, 0.9703, 0, -0.2419, 0, 1, 0, 0.2419, 0, 0.9703),
	},
}

WarFrames.Scorcher = {
	FRAME = {
		{ "LowerTorso", "", CFrame.new(0, 0, 0) },
		{ "UpperTorso", "LowerTorso", CFrame.new(0, 0.5, 0) },
		{ "Head", "UpperTorso", CFrame.new(0, 3.25, -0.35) },
		{ "RightUpperLeg", "LowerTorso", CFrame.new(0.92, -0.26, 0) },
		{ "RightLowerLeg", "RightUpperLeg", CFrame.new(0, -2.464, 0) },
		{ "RightFoot", "RightLowerLeg", CFrame.new(0, -2.464, 0) },
		{ "LeftUpperLeg", "LowerTorso", CFrame.new(-0.92, -0.26, 0) },
		{ "LeftLowerLeg", "LeftUpperLeg", CFrame.new(0, -2.464, 0) },
		{ "LeftFoot", "LeftLowerLeg", CFrame.new(0, -2.464, 0) },
		{ "RightUpperArm", "UpperTorso", CFrame.new(2.3, 2.5, 0) },
		{ "LeftUpperArm", "UpperTorso", CFrame.new(-2.3, 2.5, 0) },
		{ "RightLowerArm", "RightUpperArm", CFrame.new(0, -2.3, 0) },
		{ "LeftLowerArm", "LeftUpperArm", CFrame.new(0, -2.3, 0) },
	},
	STANCE = {
		RightUpperLeg = CFrame.new(0, 0, 0, 0.9976, -0.0671, -0.0192, 0.0698, 0.9589, 0.275, 0, -0.2756, 0.9613),
		RightLowerLeg = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9613, 0.2756, 0, -0.2756, 0.9613),
		RightFoot = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.848, -0.5299, 0, 0.5299, 0.848),
		LeftUpperLeg = CFrame.new(0, 0, 0, 0.9976, 0.0604, -0.0349, -0.0698, 0.8639, -0.4988, 0, 0.5, 0.866),
		LeftLowerLeg = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.8988, 0.4384, 0, -0.4384, 0.8988),
		LeftFoot = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9976, 0.0698, 0, -0.0698, 0.9976),
		LowerTorso = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9986, 0.0523, 0, -0.0523, 0.9986),
		UpperTorso = CFrame.new(0, 0, 0, 0.9703, 0.0337, -0.2396, 0, 0.9903, 0.1392, 0.2419, -0.135, 0.9609),
		Head = CFrame.new(0, 0, 0, 0.9848, 0.0242, 0.172, 0, 0.9903, -0.1392, -0.1736, 0.1371, 0.9752),
		RightUpperArm = CFrame.new(0, 0, 0, 0.9903, -0.1361, 0.0289, 0.1392, 0.9686, -0.2059, 0, 0.2079, 0.9781),
		RightLowerArm = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.4384, -0.8988, 0, 0.8988, 0.4384),
		LeftUpperArm = CFrame.new(0, 0, 0, 0.9848, 0.1685, -0.042, -0.1736, 0.9556, -0.2382, 0, 0.2419, 0.9703),
		LeftLowerArm = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.6947, -0.7193, 0, 0.7193, 0.6947),
	},
}

WarFrames.Volley = {
	FRAME = {
		{ "Hull", "", CFrame.new(0, 0, 0) },
		{ "RightFrontThigh", "Hull", CFrame.new(1.75, 0.1, -1.95) },
		{ "RightFrontShin", "RightFrontThigh", CFrame.new(0.1, -2.4, 0) },
		{ "RightFrontFoot", "RightFrontShin", CFrame.new(0, -2.35, 0) },
		{ "RightBackThigh", "Hull", CFrame.new(1.75, 0.1, 1.95) },
		{ "RightBackShin", "RightBackThigh", CFrame.new(0.1, -2.4, 0) },
		{ "RightBackFoot", "RightBackShin", CFrame.new(0, -2.35, 0) },
		{ "LeftFrontThigh", "Hull", CFrame.new(-1.75, 0.1, -1.95) },
		{ "LeftFrontShin", "LeftFrontThigh", CFrame.new(-0.1, -2.4, 0) },
		{ "LeftFrontFoot", "LeftFrontShin", CFrame.new(0, -2.35, 0) },
		{ "LeftBackThigh", "Hull", CFrame.new(-1.75, 0.1, 1.95) },
		{ "LeftBackShin", "LeftBackThigh", CFrame.new(-0.1, -2.4, 0) },
		{ "LeftBackFoot", "LeftBackShin", CFrame.new(0, -2.35, 0) },
		{ "Ring", "Hull", CFrame.new(0, 1.1, 0.3) },
		{ "Pods", "Ring", CFrame.new(0, 1.35, 0.3) },
	},
	STANCE = {
		Ring = CFrame.new(0, 0, 0, 0.9613, 0, -0.2756, 0, 1, 0, 0.2756, 0, 0.9613),
		Pods = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.891, -0.454, 0, 0.454, 0.891),
		RightFrontThigh = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.8988, -0.4384, 0, 0.4384, 0.8988),
		RightFrontShin = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.6947, 0.7193, 0, -0.7193, 0.6947),
		RightFrontFoot = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9397, -0.342, 0, 0.342, 0.9397),
		RightBackThigh = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.8988, 0.4384, 0, -0.4384, 0.8988),
		RightBackShin = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.6947, -0.7193, 0, 0.7193, 0.6947),
		RightBackFoot = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9397, 0.342, 0, -0.342, 0.9397),
		LeftFrontThigh = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.8988, -0.4384, 0, 0.4384, 0.8988),
		LeftFrontShin = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.6947, 0.7193, 0, -0.7193, 0.6947),
		LeftFrontFoot = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9397, -0.342, 0, 0.342, 0.9397),
		LeftBackThigh = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.8988, 0.4384, 0, -0.4384, 0.8988),
		LeftBackShin = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.6947, -0.7193, 0, 0.7193, 0.6947),
		LeftBackFoot = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9397, 0.342, 0, -0.342, 0.9397),
	},
}

WarFrames.Crusher = {
	FRAME = {
		{ "Hull", "", CFrame.new(0, 0, 0) },
		{ "RightTrack", "Hull", CFrame.new(2.75, 1.35, 0.2) },
		{ "RightTread", "RightTrack", CFrame.new(0, 0, 0) },
		{ "LeftTrack", "Hull", CFrame.new(-2.75, 1.35, 0.2) },
		{ "LeftTread", "LeftTrack", CFrame.new(0, 0, 0) },
		{ "Cab", "Hull", CFrame.new(-0.95, 3.3, -0.75) },
		{ "Blade", "Hull", CFrame.new(0, 1.5, -2.6) },
		{ "Boom", "Hull", CFrame.new(1.15, 3.6, -0.2) },
		{ "Arm", "Boom", CFrame.new(0, 4.3, 0) },
		{ "Hammer", "Arm", CFrame.new(0, 3.1, 0) },
	},
	STANCE = {
		Boom = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9945, 0.1045, 0, -0.1045, 0.9945),
		Arm = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.2419, 0.9703, 0, -0.9703, 0.2419),
		Hammer = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.5299, 0.848, 0, -0.848, 0.5299),
		Blade = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9986, -0.0523, 0, 0.0523, 0.9986),
		Cab = CFrame.new(0, 0, 0, 0.9848, 0, -0.1736, 0, 1, 0, 0.1736, 0, 0.9848),
	},
}

WarFrames.Sapper = {
	FRAME = {
		{ "Hull", "", CFrame.new(0, 0, 0) },
		{ "RightWheel1", "Hull", CFrame.new(1.75, 0.95, -2.15) },
		{ "RightWheel2", "Hull", CFrame.new(1.75, 0.95, 0) },
		{ "RightWheel3", "Hull", CFrame.new(1.75, 0.95, 2.15) },
		{ "RightRack", "Hull", CFrame.new(1.4, 2.2, 0.7) },
		{ "LeftWheel1", "Hull", CFrame.new(-1.75, 0.95, -2.15) },
		{ "LeftWheel2", "Hull", CFrame.new(-1.75, 0.95, 0) },
		{ "LeftWheel3", "Hull", CFrame.new(-1.75, 0.95, 2.15) },
		{ "LeftRack", "Hull", CFrame.new(-1.4, 2.2, 0.7) },
		{ "Turn", "Hull", CFrame.new(0, 2.2, -1.5) },
		{ "Boom", "Turn", CFrame.new(0, 1.1, 0) },
		{ "Arm", "Boom", CFrame.new(0, 2.75, 0) },
		{ "Grip", "Arm", CFrame.new(0, 2.2, 0) },
		{ "Mast", "Hull", CFrame.new(0, 2.2, 2) },
	},
	STANCE = {
		Turn = CFrame.new(0, 0, 0, 0.8988, 0, -0.4384, 0, 1, 0, 0.4384, 0, 0.8988),
		Boom = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9272, 0.3746, 0, -0.3746, 0.9272),
		Arm = CFrame.new(0, 0, 0, 1, 0, 0, 0, -0.0349, 0.9994, 0, -0.9994, -0.0349),
		Grip = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.4067, 0.9135, 0, -0.9135, 0.4067),
		Mast = CFrame.new(0, 0, 0, 0.9703, 0, -0.2419, 0, 1, 0, 0.2419, 0, 0.9703),
	},
}

WarFrames.Blackout = {
	FRAME = {
		{ "LowerTorso", "", CFrame.new(0, 0, 0) },
		{ "UpperTorso", "LowerTorso", CFrame.new(0, 0.5, 0) },
		{ "Head", "UpperTorso", CFrame.new(0, 3.75, -0.1) },
		{ "RightUpperLeg", "LowerTorso", CFrame.new(0.9, -0.26, 0) },
		{ "RightLowerLeg", "RightUpperLeg", CFrame.new(0, -2.376, 0) },
		{ "RightFoot", "RightLowerLeg", CFrame.new(0, -2.376, 0) },
		{ "LeftUpperLeg", "LowerTorso", CFrame.new(-0.9, -0.26, 0) },
		{ "LeftLowerLeg", "LeftUpperLeg", CFrame.new(0, -2.376, 0) },
		{ "LeftFoot", "LeftLowerLeg", CFrame.new(0, -2.376, 0) },
		{ "RightUpperArm", "UpperTorso", CFrame.new(2.35, 2.6, 0.25) },
		{ "LeftUpperArm", "UpperTorso", CFrame.new(-2.35, 2.6, 0.25) },
		{ "RightLowerArm", "RightUpperArm", CFrame.new(0, -2.2, 0) },
		{ "LeftLowerArm", "LeftUpperArm", CFrame.new(0, -2.2, 0) },
	},
	STANCE = {
		RightUpperLeg = CFrame.new(0, 0, 0, 0.9976, -0.0671, -0.0192, 0.0698, 0.9589, 0.275, 0, -0.2756, 0.9613),
		RightLowerLeg = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9613, 0.2756, 0, -0.2756, 0.9613),
		RightFoot = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.848, -0.5299, 0, 0.5299, 0.848),
		LeftUpperLeg = CFrame.new(0, 0, 0, 0.9976, 0.0604, -0.0349, -0.0698, 0.8639, -0.4988, 0, 0.5, 0.866),
		LeftLowerLeg = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.8988, 0.4384, 0, -0.4384, 0.8988),
		LeftFoot = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9976, 0.0698, 0, -0.0698, 0.9976),
		LowerTorso = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9994, 0.0349, 0, -0.0349, 0.9994),
		UpperTorso = CFrame.new(0, 0, 0, 0.9781, -0.0145, 0.2074, 0, 0.9976, 0.0698, -0.2079, -0.0682, 0.9758),
		Head = CFrame.new(0, 0, 0, 0.9945, -0.0073, -0.1043, 0, 0.9976, -0.0698, 0.1045, 0.0694, 0.9921),
		RightUpperArm = CFrame.new(0, 0, 0, 0.9703, -0.2382, 0.042, 0.2419, 0.9556, -0.1685, 0, 0.1736, 0.9848),
		RightLowerArm = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.2756, -0.9613, 0, 0.9613, 0.2756),
		LeftUpperArm = CFrame.new(0, 0, 0, 0.9903, 0.1378, 0.0194, -0.1392, 0.9806, 0.1378, 0, -0.1392, 0.9903),
		LeftLowerArm = CFrame.new(0, 0, 0, 1, 0, 0, 0, 0.9397, -0.342, 0, 0.342, 0.9397),
	},
}

WarFrames.Dropgun = {
	FRAME = {
		{ "Pod", "", CFrame.new(0, 0, 0) },
		{ "Door1", "Pod", CFrame.new(0, 0.95, -1.75) },
		{ "Door2", "Pod", CFrame.new(1.75, 0.95, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0) },
		{ "Door3", "Pod", CFrame.new(0, 0.95, 1.75, -1, 0, 0, 0, 1, 0, 0, 0, -1) },
		{ "Door4", "Pod", CFrame.new(-1.75, 0.95, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0) },
		{ "Column", "Pod", CFrame.new(0, 1.4, 0) },
		{ "Turret", "Column", CFrame.new(0, 2.2, 0) },
		{ "RightGun", "Turret", CFrame.new(1.8, 1.05, -0.1) },
		{ "LeftGun", "Turret", CFrame.new(-1.8, 1.05, -0.1) },
	},
	STANCE = {
		Turret = CFrame.new(0, 0, 0, 0.9272, 0, -0.3746, 0, 1, 0, 0.3746, 0, 0.9272),
		Door1 = CFrame.new(0, 0, 0, 1, 0, 0, 0, -0.1219, 0.9925, 0, -0.9925, -0.1219),
		Door2 = CFrame.new(0, 0, 0, 1, 0, 0, 0, -0.1219, 0.9925, 0, -0.9925, -0.1219),
		Door3 = CFrame.new(0, 0, 0, 1, 0, 0, 0, -0.1219, 0.9925, 0, -0.9925, -0.1219),
		Door4 = CFrame.new(0, 0, 0, 1, 0, 0, 0, -0.1219, 0.9925, 0, -0.9925, -0.1219),
	},
}

return WarFrames
