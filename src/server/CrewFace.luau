--!strict
-- The face of somebody in the People clothes: level eyes under a heavy lid, flat
-- brows and a straight mouth. It is worn in place of that set's own eyes, brows
-- and mouth, which are big, round and smiling. Plain blocks, so nothing has to be
-- uploaded. The Staff set (assets/boxy2) has faces of its own and needs none.
--
-- Places are from the centre of the head, which looks towards -Z.

export type Piece = { name: string, size: Vector3, at: CFrame, tone: "Skin" | "Shade" | "Hair" | "Line" | "White" | "Iris" | "Pupil" }

local CrewFace = {}

-- The meshes of the People set that this replaces.
CrewFace.REPLACES = { Brow = true, Eyes = true, Iris = true, Pupil = true }

CrewFace.WHITE = Color3.fromRGB(176, 172, 164)
CrewFace.LINE = Color3.fromRGB(30, 20, 17)
CrewFace.PUPIL = Color3.fromRGB(14, 12, 12)

local FRONT = -0.562 -- where the skin is
local EYE_X, EYE_Y = 0.205, 0.045

-- By slot: how thick the brows are, how far they slope down to the nose in
-- degrees, how wide the mouth is and how many lines the forehead has.
local LOOKS = {
	{ brow = 0.062, slope = 7, mouth = 0.25, lines = 1 },
	{ brow = 0.05, slope = 10, mouth = 0.23, lines = 0 },
	{ brow = 0.036, slope = 5, mouth = 0.21, lines = 0 },
	{ brow = 0.07, slope = 9, mouth = 0.27, lines = 2 },
	{ brow = 0.04, slope = 8, mouth = 0.22, lines = 0 },
	{ brow = 0.058, slope = 4, mouth = 0.25, lines = 2 },
}

function CrewFace.pieces(slot: number): { Piece }
	local look = LOOKS[(slot - 1) % #LOOKS + 1]
	local list: { Piece } = {}
	-- `out` is how far it stands off the skin. Each piece starts inside the head.
	local function add(name: string, tone: any, x: number, y: number, wide: number, tall: number, out: number, turn: number?)
		local deep = out + 0.03
		table.insert(list, {
			name = name,
			tone = tone,
			size = Vector3.new(wide, tall, deep),
			at = CFrame.new(x, y, FRONT - out + deep / 2) * CFrame.Angles(0, 0, math.rad(turn or 0)),
		})
	end
	for _, side in { -1, 1 } do
		add("Eye", "White", side * EYE_X, EYE_Y, 0.17, 0.075, 0.004)
		add("Iris", "Iris", side * (EYE_X - 0.006), EYE_Y, 0.07, 0.075, 0.008)
		add("Pupil", "Pupil", side * (EYE_X - 0.006), EYE_Y, 0.03, 0.036, 0.011)
		add("Lid", "Skin", side * EYE_X, EYE_Y + 0.056, 0.2, 0.05, 0.03, side * 2)
		add("Lash", "Line", side * EYE_X, EYE_Y + 0.031, 0.19, 0.016, 0.024, side * 2)
		add("Bag", "Shade", side * EYE_X, EYE_Y - 0.062, 0.15, 0.014, 0.006, side * -3)
		add("Brow", "Hair", side * (EYE_X + 0.005), EYE_Y + 0.128, 0.23, look.brow, 0.034, side * look.slope)
		add("Cheek", "Shade", side * 0.17, -0.2, 0.014, 0.1, 0.005, side * 24)
	end
	add("Nose", "Skin", 0, -0.075, 0.1, 0.15, 0.055)
	add("NoseShade", "Shade", 0, -0.155, 0.1, 0.014, 0.045)
	add("Mouth", "Line", 0, -0.285, look.mouth, 0.02, 0.008)
	add("Lip", "Shade", 0, -0.335, look.mouth * 0.5, 0.016, 0.006)
	for index = 1, look.lines do
		add("Forehead", "Shade", 0, 0.225 + index * 0.05, 0.3 - index * 0.05, 0.012, 0.005)
	end
	return list
end

local IRIS = {
	Color3.fromRGB(84, 60, 42), Color3.fromRGB(48, 32, 24), Color3.fromRGB(84, 98, 74),
	Color3.fromRGB(44, 28, 20), Color3.fromRGB(58, 40, 30), Color3.fromRGB(92, 108, 118),
}

function CrewFace.color(tone: string, slot: number, skin: Color3, hair: Color3): Color3
	if tone == "Skin" then
		return skin
	elseif tone == "Shade" then
		return skin:Lerp(Color3.fromRGB(70, 30, 22), 0.3)
	elseif tone == "Hair" then
		return hair
	elseif tone == "Iris" then
		return IRIS[(slot - 1) % #IRIS + 1]
	end
	return if tone == "White" then CrewFace.WHITE elseif tone == "Pupil" then CrewFace.PUPIL else CrewFace.LINE
end

return CrewFace
