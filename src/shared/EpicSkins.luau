--!strict
-- Eighteen more epic skins, all picked by Samuel on Jan 1, 2027, by the numbers on the pictures
-- he picked them from (docs/EPIC_SKINS.md). Twelve for the guns, six for one vehicle each. The
-- whole surface is drawn for that one thing, so none fits another. No boost, and no sound of
-- their own: they fire with the gun's plain one.
--
--   EpicSkins.IN                            what is in the game
--   EpicSkins.add(list)                     Skins.luau puts them in with its own
--   EpicSkins.sheet(skin.sheet, part, model, folder)   the surface for client/Paint.luau
--
-- Taking a number out later is safe. Whoever has won it keeps it in the save, sees the plain
-- one, and has it back when the number is.

local EpicSkins = {}

-- THE PICK ----------------------------------------------------------------------------
EpicSkins.IN = { 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33 } :: { number }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- `id` is the name of its pictures in assets/paints_epic too. `color` is what it is mostly:
-- for the menu, and for a vehicle whose hurt picture is not uploaded.
type Design = { number: number, id: string, name: string, slot: string, color: Color3 }

EpicSkins.DESIGNS = {
	{ number = 16, id = "Marquee", name = "MARQUEE", slot = "Sidearm", color = rgb(176, 132, 62) },
	{ number = 17, id = "DryCreek", name = "DRY CREEK", slot = "Sidearm", color = rgb(160, 130, 94) },
	{ number = 18, id = "NightTide", name = "NIGHT TIDE", slot = "Sidearm", color = rgb(36, 68, 112) },
	{ number = 19, id = "Geode", name = "GEODE", slot = "Sidearm", color = rgb(112, 78, 152) },
	{ number = 20, id = "Lure", name = "LURE", slot = "Rifle", color = rgb(24, 92, 104) },
	{ number = 21, id = "Handbill", name = "HANDBILL", slot = "Rifle", color = rgb(214, 130, 50) },
	{ number = 22, id = "Strata", name = "STRATA", slot = "Rifle", color = rgb(134, 92, 58) },
	{ number = 23, id = "ThinIce", name = "THIN ICE", slot = "Rifle", color = rgb(60, 116, 134) },
	{ number = 24, id = "Sunken", name = "SUNKEN", slot = "Shotgun", color = rgb(166, 90, 52) },
	{ number = 25, id = "Embers", name = "EMBERS", slot = "Shotgun", color = rgb(70, 60, 56) },
	{ number = 26, id = "Lamellar", name = "LAMELLAR", slot = "Shotgun", color = rgb(118, 34, 36) },
	{ number = 27, id = "Payload", name = "PAYLOAD", slot = "Shotgun", color = rgb(204, 158, 60) },
	{ number = 28, id = "Hedgerow", name = "HEDGEROW", slot = "Bulwark", color = rgb(104, 100, 62) },
	{ number = 29, id = "Whitewash", name = "WHITEWASH", slot = "Goliath", color = rgb(190, 192, 186) },
	{ number = 30, id = "Tusk", name = "TUSK", slot = "Packer", color = rgb(176, 146, 100) },
	{ number = 31, id = "Razzle", name = "RAZZLE", slot = "Longhaul", color = rgb(150, 160, 166) },
	{ number = 32, id = "Sol", name = "SOL 900", slot = "Unit07", color = rgb(206, 196, 184) },
	{ number = 33, id = "NearMiss", name = "NEAR MISS", slot = "Anvil", color = rgb(140, 144, 142) },
} :: { Design }

local isOurs: { [string]: boolean } = {}
for _, design in EpicSkins.DESIGNS do
	isOurs[design.id] = true
end

-- The designs that are in, as the skins they are.
function EpicSkins.add(list: { any })
	for _, design in EpicSkins.DESIGNS do
		if table.find(EpicSkins.IN, design.number) then
			table.insert(list, { id = design.id, slot = design.slot, name = design.name, rarity = "Epic", color = design.color, sheet = design.id })
		end
	end
end

-- A dented or smashed vehicle has other pieces, laid out on the picture in another way:
-- "PackerDentedBodyProp". Each has to have the picture of its own state.
function EpicSkins.state(part: Instance, model: Instance): string
	local at: Instance? = part
	while at do
		if at == model then
			break
		end
		for _, state in { "Dented", "Smashed" } do
			if string.find(at.Name, state, 1, true) then
				return state
			end
		end
		at = at.Parent
	end
	return ""
end

-- The surface for a part that wears `sheet`, or nil where there is none: then it is plain
-- paint in the skin's main color. Skins that are not of this file are only looked up.
function EpicSkins.sheet(sheet: string?, part: Instance, model: Instance, folder: Instance?): string?
	if not sheet or not folder then
		return nil
	end
	local name = if isOurs[sheet] then sheet .. EpicSkins.state(part, model) else sheet
	return if folder:FindFirstChild(name) then name else nil
end

return EpicSkins
