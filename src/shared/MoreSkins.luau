--!strict
-- More for the cases: the twelve designs Samuel picked on Jan 1, by the numbers on the
-- pictures he picked them from (docs/MORE_SKINS.md). Only what is in `IN` is in the game. A
-- number that is not there is as if it had never been written: it is in no case, no sound of
-- it is loaded, and no picture of it has to be uploaded.
--
--   MoreSkins.IN                    what is in the game
--   MoreSkins.add(list, boost)      Skins.luau puts them in with its own
--   MoreSkins.sheet(...), .color(...)   for client/Paint.luau
--
-- Taking a number out later is safe. Whoever has won it keeps it in the save, sees the plain
-- one, and has it back when the number is.

local MoreSkins = {}

-- THE PICK ----------------------------------------------------------------------------
MoreSkins.IN = { 1, 3, 4, 7, 8, 9, 10, 11, 12, 13, 14, 15 } :: { number }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

type Design = {
	number: number,
	id: string,
	name: string,
	rarity: "Standard" | "Rare" | "Legendary",
	slots: { string },
	color: Color3, -- with a surface of its own: what it is mostly, for the menu, and while nothing is uploaded
	glow: Color3?,
	accent: Color3?, -- the doors of a vehicle
	isPattern: boolean?, -- drawn over the whole of it (assets/paints_more)
	sounds: { { name: string, speed: number?, share: number? } }?, -- client/MoreShots.luau has the recordings
}

local GUNS = { "Sidearm", "Rifle", "Shotgun" }
local CAR = { "Vehicle" }
local ALL = { "Sidearm", "Rifle", "Shotgun", "Vehicle" }

MoreSkins.DESIGNS = {
	-- Legendary guns. They share the odds of the three there are: more of them makes each one
	-- rarer, and no more of them come.
	{
		number = 1, id = "AirGap", name = "AIR GAP", rarity = "Legendary", slots = { "Sidearm" }, color = rgb(222, 224, 222), glow = rgb(98, 244, 222),
		sounds = { { name = "AirGap" }, { name = "AirGapSeal", share = 0.9 } },
	},
	{
		number = 3, id = "Reentry", name = "REENTRY", rarity = "Legendary", slots = { "Rifle" }, color = rgb(168, 172, 178), glow = rgb(255, 150, 80),
		sounds = { { name = "Reentry" }, { name = "ReentryBurn", share = 0.9 } },
	},
	{
		number = 4, id = "ZeroDay", name = "ZERO DAY", rarity = "Legendary", slots = { "Rifle" }, color = rgb(40, 16, 18), glow = rgb(255, 60, 36),
		sounds = { { name = "ZeroDay" }, { name = "ZeroDayShort", share = 0.8 } },
	},
	-- Patterns
	{ number = 7, id = "Splinter", name = "SPLINTER", rarity = "Rare", slots = ALL, color = rgb(112, 117, 118), isPattern = true },
	{ number = 8, id = "Contour", name = "CONTOUR", rarity = "Rare", slots = ALL, color = rgb(50, 66, 54), isPattern = true },
	{ number = 9, id = "Scrapyard", name = "SCRAPYARD", rarity = "Rare", slots = ALL, color = rgb(96, 128, 124), isPattern = true },
	{ number = 10, id = "Carbon", name = "CARBON", rarity = "Rare", slots = GUNS, color = rgb(38, 40, 43), isPattern = true },
	-- Two paints on one vehicle. Nothing to upload
	{ number = 11, id = "Patrol", name = "PATROL", rarity = "Rare", slots = CAR, color = rgb(26, 28, 32), accent = rgb(222, 224, 222) },
	{ number = 12, id = "Rescue", name = "RESCUE", rarity = "Rare", slots = CAR, color = rgb(222, 222, 214), accent = rgb(190, 52, 26) },
	-- One paint. Nothing to upload
	{ number = 13, id = "Sage", name = "SAGE", rarity = "Standard", slots = ALL, color = rgb(126, 138, 116) },
	{ number = 14, id = "Slate", name = "SLATE BLUE", rarity = "Standard", slots = ALL, color = rgb(74, 94, 116) },
	{ number = 15, id = "Signal", name = "SIGNAL ORANGE", rarity = "Standard", slots = ALL, color = rgb(204, 92, 28) },
} :: { Design }

-- The designs that are in, as the skins they are.
function MoreSkins.add(list: { any }, boost: number)
	for _, design in MoreSkins.DESIGNS do
		if not table.find(MoreSkins.IN, design.number) then
			continue
		end
		local isLegend = design.rarity == "Legendary"
		for _, slot in design.slots do
			table.insert(list, {
				id = if isLegend then design.id else slot .. design.id,
				slot = slot,
				name = design.name,
				rarity = design.rarity,
				color = design.color,
				glow = design.glow,
				sheet = if isLegend then design.id else nil,
				boost = if isLegend then boost else nil,
				sounds = design.sounds,
				accent = design.accent,
				pattern = if design.isPattern then design.id else nil,
			})
		end
	end
end

-- The surface for a part that would wear `name` ("Packer", "AirRifle"). Without the
-- pattern's own picture it is that one, in the pattern's main color.
function MoreSkins.sheet(pattern: string?, name: string?, folder: Instance?): string?
	return if pattern and name and folder and folder:FindFirstChild(pattern .. name) then pattern .. name else name
end

-- The paint for a part. Each door is a thing of its own: "PackerDoorLProp" with a "Body" in
-- it, or "DoorL_Body" on the Roadster.
function MoreSkins.color(color: Color3, accent: Color3?, part: Instance): Color3
	local thing = part.Parent
	return if accent and (string.find(part.Name, "Door") or thing and string.find(thing.Name, "Door")) then accent else color
end

return MoreSkins
