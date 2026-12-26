--!strict
-- What every carried thing looks like, is called and is for. The server builds
-- them in the world (server/Items.luau) and the hotbar draws the same shapes
-- (client/ItemsHud.luau).

local STEEL = Color3.fromRGB(128, 134, 142)
local DARK = Color3.fromRGB(36, 40, 48)
local PALE = Color3.fromRGB(196, 200, 204)
local OLIVE = Color3.fromRGB(78, 88, 66)

export type Piece = { size: Vector3, at: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?, name: string? }
-- What a gun has besides. It is measured from the middle of its grip and points
-- along -Z, so `rest` is how it lies on the ground, on its left side.
export type Gun = {
	tip: Vector3, -- the end of the barrel
	sight: number, -- how high its sights are over the grip
	port: Vector3, -- where the empty ones come out
	support: Vector3, -- where the other hand holds it
	slides: { string }, -- the pieces that run back and home again
	run: number, -- and how far
	rest: CFrame,
}
export type Kind = { title: string, use: string, pieces: { Piece }, gun: Gun? }

local function piece(sx: number, sy: number, sz: number, at: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Piece
	return { size = Vector3.new(sx, sy, sz), at = at, color = color, material = material, shape = shape }
end

-- The same with a name, for a piece that moves or is lit.
local function named(name: string, sx: number, sy: number, sz: number, at: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Piece
	local made = piece(sx, sy, sz, at, color, material, shape)
	made.name = name
	return made
end

local METAL = Enum.Material.Metal
local ROUND = Enum.PartType.Cylinder

-- Offsets are from the point the thing rests on. The first piece carries the
-- pick-up prompt.
local BLACK = Color3.fromRGB(24, 26, 29)
local GUNMETAL = Color3.fromRGB(70, 74, 80)
local SLATE = Color3.fromRGB(44, 47, 52)
local LENS = Color3.fromRGB(10, 22, 24)
local ALONG = CFrame.Angles(0, math.rad(90), 0) -- a cylinder along the barrel
local function side(high: number): CFrame
	return CFrame.fromMatrix(Vector3.new(0, high, 0), Vector3.yAxis, -Vector3.zAxis, -Vector3.xAxis)
end

local KINDS: { [string]: Kind } = {
	-- Everybody has one of these too, on the right hip (server/Sidearm.luau). Its
	-- first piece is where the hand holds it. `Counter` shows what is left in it.
	Sidearm = {
		title = "SIDEARM",
		use = "Exact, and it reaches. Aim for the red eye.",
		gun = {
			tip = Vector3.new(0, 0.47, -1.18), sight = 0.655, port = Vector3.new(0.14, 0.52, -0.3), support = Vector3.new(-0.1, -0.2, -0.12),
			slides = { "Slide", "Sight", "Counter" }, run = 0.24, rest = side(0.13),
		},
		pieces = {
			named("Grip", 0.2, 0.62, 0.34, CFrame.new(), BLACK),
			named("Slide", 0.24, 0.27, 1.32, CFrame.new(0, 0.45, -0.38), GUNMETAL, METAL),
			named("SlideCuts", 0.25, 0.17, 0.2, CFrame.new(0, 0.46, 0.14), SLATE, METAL),
			named("SlidePort", 0.02, 0.12, 0.27, CFrame.new(0.115, 0.52, -0.3), BLACK, METAL),
			piece(0.22, 0.14, 1.05, CFrame.new(0, 0.26, -0.33), BLACK),
			piece(0.08, 0.06, 0.36, CFrame.new(0, 0.02, -0.35), BLACK),
			piece(0.08, 0.2, 0.06, CFrame.new(0, 0.1, -0.52), BLACK),
			piece(0.23, 0.08, 0.4, CFrame.new(0, -0.34, -0.02), GUNMETAL, METAL),
			piece(0.14, 0.13, 0.3, CFrame.new(0, 0.12, -0.72), GUNMETAL, METAL),
			named("Sight", 0.05, 0.07, 0.07, CFrame.new(0, 0.62, -0.98), Color3.fromRGB(110, 255, 150), Enum.Material.Neon),
			piece(0.16, 0.13, 0.13, CFrame.new(0, 0.47, -1.08) * ALONG, BLACK, METAL, ROUND),
			named("Counter", 0.17, 0.13, 0.02, CFrame.new(0, 0.44, 0.29), LENS),
		},
	},
	-- And one of these, across the back. The magazine is ahead of the grip, and what is left
	-- in it stands under the sight.
	Rifle = {
		title = "RIFLE",
		use = "Hold it down. Short bursts reach further.",
		gun = {
			tip = Vector3.new(0, 0.56, -2.25), sight = 0.89, port = Vector3.new(0.14, 0.535, -0.25), support = Vector3.new(-0.02, 0.41, -1.08),
			slides = { "Bolt" }, run = 0.24, rest = side(0.16),
		},
		pieces = {
			named("Grip", 0.2, 0.6, 0.3, CFrame.new(0, -0.02, 0.03) * CFrame.Angles(math.rad(-18), 0, 0), BLACK),
			piece(0.23, 0.25, 1.02, CFrame.new(0, 0.54, -0.2), GUNMETAL, METAL),
			piece(0.2, 0.24, 0.98, CFrame.new(0, 0.31, -0.22), BLACK),
			named("Bolt", 0.06, 0.09, 0.32, CFrame.new(0.09, 0.535, -0.25), STEEL, METAL),
			piece(0.24, 0.24, 0.98, CFrame.new(0, 0.545, -1.2), SLATE, METAL),
			piece(0.6, 0.12, 0.12, CFrame.new(0, 0.56, -1.95) * ALONG, BLACK, METAL, ROUND),
			piece(0.16, 0.56, 0.27, CFrame.new(0, -0.06, -0.6) * CFrame.Angles(math.rad(10), 0, 0), BLACK),
			piece(0.1, 0.04, 1.86, CFrame.new(0, 0.69, -0.74), BLACK, METAL),
			piece(0.02, 0.27, 0.28, CFrame.new(-0.088, 0.87, -0.15), BLACK, METAL),
			piece(0.02, 0.27, 0.28, CFrame.new(0.088, 0.87, -0.15), BLACK, METAL),
			piece(0.19, 0.02, 0.24, CFrame.new(0, 1.01, -0.17), BLACK, METAL),
			piece(0.1, 0.12, 0.4, CFrame.new(0, 0.5, 0.45), GUNMETAL, METAL),
			piece(0.15, 0.55, 0.22, CFrame.new(0, 0.33, 0.7), BLACK),
			named("Counter", 0.12, 0.075, 0.06, CFrame.new(0, 0.747, -0.03), Color3.fromRGB(16, 16, 17), METAL),
		},
	},
	-- Two of them stand in the rack by the garage (server/GunRack.luau).
	Shotgun = {
		title = "SHOTGUN",
		use = "One blast up close. Knocks a guard off its aim.",
		gun = {
			tip = Vector3.new(0, 0.58, -2.12), sight = 0.775, port = Vector3.new(0.15, 0.54, -0.35), support = Vector3.new(-0.02, 0.24, -1.02),
			slides = { "Pump" }, run = 0.32, rest = side(0.16),
		},
		pieces = {
			named("Grip", 0.2, 0.62, 0.32, CFrame.new(0, 0, 0.02) * CFrame.Angles(math.rad(-14), 0, 0), BLACK),
			piece(0.26, 0.42, 0.92, CFrame.new(0, 0.47, -0.2), GUNMETAL, METAL),
			piece(0.2, 0.08, 0.78, CFrame.new(0, 0.71, -0.22), BLACK, METAL),
			piece(0.02, 0.15, 0.34, CFrame.new(0.13, 0.54, -0.33), BLACK, METAL),
			piece(1.44, 0.16, 0.16, CFrame.new(0, 0.58, -1.36) * ALONG, SLATE, METAL, ROUND),
			piece(0.14, 0.21, 0.21, CFrame.new(0, 0.58, -2.05) * ALONG, BLACK, METAL, ROUND),
			piece(1.1, 0.17, 0.17, CFrame.new(0, 0.39, -1.2) * ALONG, BLACK, METAL, ROUND),
			piece(0.18, 0.4, 0.09, CFrame.new(0, 0.49, -1.68), BLACK, METAL),
			named("Pump", 0.29, 0.27, 0.56, CFrame.new(0, 0.38, -1.02), BLACK),
			named("PumpRib", 0.31, 0.2, 0.05, CFrame.new(0, 0.37, -1.18), SLATE),
			named("PumpRib", 0.31, 0.2, 0.05, CFrame.new(0, 0.37, -1.02), SLATE),
			named("PumpRib", 0.31, 0.2, 0.05, CFrame.new(0, 0.37, -0.86), SLATE),
			piece(0.08, 0.06, 0.36, CFrame.new(0, 0.1, -0.32), BLACK),
			piece(0.08, 0.2, 0.06, CFrame.new(0, 0.18, -0.49), BLACK),
			piece(0.15, 0.24, 0.3, CFrame.new(0, 0.42, 0.36) * CFrame.Angles(math.rad(7), 0, 0), BLACK),
			piece(0.17, 0.42, 0.16, CFrame.new(0, 0.31, 0.52), BLACK),
			piece(0.18, 0.46, 0.07, CFrame.new(0, 0.3, 0.63), SLATE),
			piece(0.3, 0.1, 0.1, CFrame.new(-0.18, 0.47, 0.1) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(150, 44, 30), nil, ROUND),
			piece(0.3, 0.1, 0.1, CFrame.new(-0.18, 0.47, -0.03) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(150, 44, 30), nil, ROUND),
			piece(0.3, 0.1, 0.1, CFrame.new(-0.18, 0.47, -0.16) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(150, 44, 30), nil, ROUND),
			piece(0.3, 0.1, 0.1, CFrame.new(-0.18, 0.47, -0.29) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(150, 44, 30), nil, ROUND),
			piece(0.03, 0.14, 0.05, CFrame.new(0.075, 0.79, 0.1), BLACK, METAL),
			piece(0.03, 0.14, 0.05, CFrame.new(-0.075, 0.79, 0.1), BLACK, METAL),
			piece(0.04, 0.1, 0.06, CFrame.new(0, 0.7, -1.98), BLACK, METAL),
			piece(0.045, 0.045, 0.065, CFrame.new(0, 0.77, -1.98), Color3.fromRGB(110, 255, 150), Enum.Material.Neon),
			named("Counter", 0.17, 0.13, 0.02, CFrame.new(0, 0.6, 0.27), LENS),
		},
	},
	-- Everybody has one from the start (Items.issue). Lit while it is in the hand
	-- (client/View.luau).
	Flashlight = {
		title = "FLASHLIGHT",
		use = "Lit while you hold it.",
		pieces = {
			piece(0.9, 0.24, 0.24, CFrame.new(-0.1, 0.16, 0), DARK, METAL, ROUND),
			piece(0.26, 0.34, 0.34, CFrame.new(0.46, 0.16, 0), DARK, METAL, ROUND),
			piece(0.04, 0.27, 0.27, CFrame.new(0.6, 0.16, 0), Color3.fromRGB(255, 246, 214), Enum.Material.Neon, ROUND),
			piece(0.16, 0.05, 0.1, CFrame.new(0.06, 0.29, 0), Color3.fromRGB(176, 132, 44)),
		},
	},
	Crowbar = {
		title = "CROWBAR",
		use = "Forces a locked store. Loud.",
		pieces = {
			piece(2.8, 0.18, 0.18, CFrame.new(0, 0.09, 0), Color3.fromRGB(112, 46, 40), METAL),
			piece(0.5, 0.18, 0.18, CFrame.new(1.52, 0.09, 0.14) * CFrame.Angles(0, math.rad(-45), 0), Color3.fromRGB(112, 46, 40), METAL),
			piece(0.34, 0.14, 0.18, CFrame.new(1.55, 0.09, 0.38) * CFrame.Angles(0, math.rad(-115), 0), STEEL, METAL),
			piece(0.36, 0.08, 0.22, CFrame.new(-1.54, 0.05, 0), STEEL, METAL),
		},
	},
	Screwdriver = {
		title = "SCREWDRIVER",
		use = "Opens a locked store quietly.",
		pieces = {
			piece(0.7, 0.3, 0.3, CFrame.new(-0.4, 0.16, 0), Color3.fromRGB(176, 132, 44), nil, ROUND),
			piece(0.1, 0.32, 0.32, CFrame.new(0, 0.16, 0), DARK, nil, ROUND),
			piece(0.8, 0.1, 0.1, CFrame.new(0.45, 0.16, 0), STEEL, METAL, ROUND),
			piece(0.14, 0.05, 0.14, CFrame.new(0.9, 0.16, 0), STEEL, METAL),
		},
	},
	KeyCard = {
		title = "KEY CARD",
		use = "Opens the locked stores.",
		pieces = {
			piece(0.9, 0.05, 0.6, CFrame.new(0, 0.025, 0), PALE),
			piece(0.9, 0.01, 0.12, CFrame.new(0, 0.055, -0.17), DARK),
			piece(0.24, 0.01, 0.26, CFrame.new(-0.26, 0.055, 0.1), Color3.fromRGB(88, 120, 150)),
		},
	},
	RepairKit = {
		title = "REPAIR KIT",
		use = "Mends the base. Fit it at the table.",
		pieces = {
			piece(1.5, 0.8, 0.8, CFrame.new(0, 0.4, 0), OLIVE),
			piece(1.56, 0.1, 0.86, CFrame.new(0, 0.55, 0), DARK),
			piece(0.7, 0.12, 0.16, CFrame.new(0, 0.95, 0), DARK),
			piece(0.12, 0.14, 0.16, CFrame.new(-0.32, 0.86, 0), STEEL, METAL),
			piece(0.12, 0.14, 0.16, CFrame.new(0.32, 0.86, 0), STEEL, METAL),
			piece(0.2, 0.26, 0.06, CFrame.new(-0.45, 0.52, 0.42), STEEL, METAL),
			piece(0.2, 0.26, 0.06, CFrame.new(0.45, 0.52, 0.42), STEEL, METAL),
			piece(0.34, 0.1, 0.03, CFrame.new(0, 0.28, 0.41), Color3.fromRGB(96, 214, 130), Enum.Material.Neon),
			piece(0.1, 0.34, 0.03, CFrame.new(0, 0.28, 0.41), Color3.fromRGB(96, 214, 130), Enum.Material.Neon),
		},
	},
	BlankDrive = {
		title = "TRAP DRIVE",
		use = "Catches EON at the end. Keep it.",
		pieces = {
			piece(0.62, 0.18, 0.32, CFrame.new(-0.1, 0.09, 0), DARK),
			piece(0.26, 0.11, 0.22, CFrame.new(0.34, 0.09, 0), STEEL, METAL),
			piece(0.06, 0.2, 0.34, CFrame.new(0.18, 0.1, 0), STEEL, METAL),
			piece(0.34, 0.02, 0.2, CFrame.new(-0.18, 0.19, 0), PALE),
		},
	},
}

-- Not found or kept like the rest: it comes off the wall (server/Hazards.luau).
-- Here only for its picture beside the slots.
local EXTINGUISHER: Kind = {
	title = "EXTINGUISHER",
	use = "Puts out fires. There is always one on the wall.",
	pieces = {
		piece(1.7, 0.75, 0.75, CFrame.new(0, 0.85, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(170, 30, 24), nil, ROUND),
		piece(0.25, 0.35, 0.35, CFrame.new(0, 1.8, 0) * CFrame.Angles(0, 0, math.rad(90)), STEEL, METAL, ROUND),
		piece(0.7, 0.14, 0.16, CFrame.new(0.1, 1.97, 0), DARK),
		piece(0.14, 1.1, 0.14, CFrame.new(0.45, 1.3, 0), DARK),
		piece(0.5, 0.4, 0.78, CFrame.new(0, 0.95, 0), PALE),
	},
}

-- Those whose model has another name (assets/gear, and assets/air for the guns). The
-- others go by their kind, and so do these until that model is there.
local MODELS: { [string]: string } = { BlankDrive = "TrapDrive", Sidearm = "AirSidearm", Shotgun = "AirShotgun", Rifle = "AirRifle" }

-- A gun's grip in a hand of this size, from the hand. Straight on from the arm.
local function hold(hand: Vector3): CFrame
	return CFrame.new(0, -hand.Y * 0.35, -0.12) * CFrame.Angles(math.rad(-90), 0, 0)
end

return table.freeze({ hold = hold, Kinds = KINDS, Slots = 6, Extinguisher = EXTINGUISHER, Models = MODELS })
