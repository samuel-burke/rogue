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

return WarFrames
