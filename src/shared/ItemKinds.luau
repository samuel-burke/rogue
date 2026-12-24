--!strict
-- What every carried thing looks like, is called and is for. The server builds
-- them in the world (server/Items.luau) and the hotbar draws the same shapes
-- (client/ItemsHud.luau).

local STEEL = Color3.fromRGB(128, 134, 142)
local DARK = Color3.fromRGB(36, 40, 48)
local PALE = Color3.fromRGB(196, 200, 204)
local OLIVE = Color3.fromRGB(78, 88, 66)

export type Piece = { size: Vector3, at: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType? }

local function piece(sx: number, sy: number, sz: number, at: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Piece
	return { size = Vector3.new(sx, sy, sz), at = at, color = color, material = material, shape = shape }
end

local METAL = Enum.Material.Metal
local ROUND = Enum.PartType.Cylinder

-- Offsets are from the point the thing rests on. The first piece carries the
-- pick-up prompt.
local KINDS: { [string]: { title: string, use: string, pieces: { Piece } } } = {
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
local EXTINGUISHER: { title: string, use: string, pieces: { Piece } } = {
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

-- The one whose model has another name (assets/gear). The others go by their kind.
local MODELS: { [string]: string } = { BlankDrive = "TrapDrive" }

return table.freeze({ Kinds = KINDS, Slots = 4, Extinguisher = EXTINGUISHER, Models = MODELS })
