--!strict
-- Twelve epic skins for the guns, finished the way real ones are. Picked by Samuel on Jan 2,
-- 2027, by the numbers on the pictures (docs/REAL_SKINS.md): "All nine plus my three".
-- No boost, and no sound of their own: they fire with the gun's plain one.
--
-- On the plain guns a pistol has a tenth of a picture that many things share, so from up close
-- it is soft. These have a whole picture for one gun. So the gun has to be laid out on it in
-- another way: the same shape as another mesh, "FineSidearm", "FineRifle" and "FineShotgun"
-- (assets/fineguns). client/Paint.luau puts that mesh on together with the picture and takes
-- both off together. One without the other would be a scrambled gun, so where one is missing
-- the skin is plain paint in its main color.
--
--   RealSkins.IN                            what is in the game
--   RealSkins.add(list)                     Skins.luau puts them in with its own
--   RealSkins.isOurs(skin.sheet)            is it one of these?
--   RealSkins.mesh(skin.sheet, part, model, sheets, hand)   the mesh for client/Paint.luau
--
-- Taking a number out later is safe. Whoever has won it keeps it in the save, sees the plain
-- one, and has it back when the number is.

local RealSkins = {}

-- THE PICK ----------------------------------------------------------------------------
RealSkins.IN = { 39, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51 } :: { number }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- `id` is the name of its pictures in assets/paints_real too. `color` is for the menu, and for
-- a gun whose picture or mesh is not uploaded.
type Design = { number: number, id: string, name: string, slot: string, color: Color3 }

RealSkins.DESIGNS = {
	{ number = 39, id = "Armature", name = "ARMATURE", slot = "Rifle", color = rgb(38, 58, 48) },
	{ number = 41, id = "FirstWall", name = "FIRST WALL", slot = "Shotgun", color = rgb(158, 84, 42) },
	{ number = 42, id = "Breakthrough", name = "BREAKTHROUGH", slot = "Shotgun", color = rgb(44, 104, 116) },
	{ number = 43, id = "Retention", name = "RETENTION", slot = "Sidearm", color = rgb(42, 46, 52) },
	{ number = 44, id = "Billet", name = "BILLET", slot = "Sidearm", color = rgb(118, 122, 126) },
	{ number = 45, id = "SlowBurn", name = "SLOW BURN", slot = "Sidearm", color = rgb(128, 78, 50) },
	{ number = 46, id = "FieldIssue", name = "FIELD ISSUE", slot = "Sidearm", color = rgb(98, 104, 80) },
	{ number = 47, id = "Treeline", name = "TREELINE", slot = "Rifle", color = rgb(150, 134, 102) },
	{ number = 48, id = "LayoutBlue", name = "LAYOUT BLUE", slot = "Rifle", color = rgb(62, 80, 146) },
	{ number = 49, id = "Oxblood", name = "OXBLOOD", slot = "Rifle", color = rgb(98, 18, 26) },
	{ number = 50, id = "LadderNine", name = "LADDER 9", slot = "Shotgun", color = rgb(142, 26, 34) },
	{ number = 51, id = "Deckhand", name = "DECKHAND", slot = "Shotgun", color = rgb(146, 150, 154) },
} :: { Design }

local slotOf: { [string]: string } = {}
for _, design in RealSkins.DESIGNS do
	slotOf[design.id] = design.slot
end

-- The designs that are in, as the skins they are.
function RealSkins.add(list: { any })
	for _, design in RealSkins.DESIGNS do
		if table.find(RealSkins.IN, design.number) then
			table.insert(list, { id = design.id, slot = design.slot, name = design.name, rarity = "Epic", color = design.color, sheet = design.id })
		end
	end
end

function RealSkins.isOurs(sheet: string?): boolean
	return sheet ~= nil and slotOf[sheet] ~= nil
end

-- The mesh that goes with the picture, for this part of the plain gun. Nil if the picture or
-- the mesh is not there, and for a gun that is another model ("VesperProp", or the older
-- "SidearmProp"). `hand` is ReplicatedStorage.HandModels (server/Props.luau).
function RealSkins.mesh(sheet: string?, part: Instance, model: Instance, sheets: Instance?, hand: Instance?): MeshPart?
	local slot = sheet and slotOf[sheet]
	if not slot or not sheets or not hand or not part:IsA("MeshPart") or not sheets:FindFirstChild(sheet :: string) then
		return nil
	end
	local at: Instance? = part.Parent
	while at do
		if at.Name == `Air{slot}Prop` then
			local fine = hand:FindFirstChild(`Fine{slot}Prop`)
			local mesh = fine and fine:FindFirstChild(part.Name)
			return if mesh and mesh:IsA("MeshPart") then mesh else nil
		elseif at == model then
			break
		end
		at = at.Parent
	end
	return nil
end

return RealSkins
