--!strict
-- What comes out of a case (shared/Cases.luau): paint for the three guns and for whatever
-- its owner drives, and three legendary guns with a look and a sound of their own and a
-- little more behind each shot. Only data and rules. client/Paint.luau puts it on.

local MoreSkins = require(script.Parent.MoreSkins)

local Skins = {}

export type Slot = "Sidearm" | "Rifle" | "Shotgun" | "Vehicle"
export type Rarity = "Standard" | "Rare" | "Legendary"
export type Sound = { name: string, speed: number?, share: number? }
export type Skin = {
	id: string,
	slot: Slot,
	name: string,
	rarity: Rarity,
	color: Color3, -- the paint
	glow: Color3?, -- its lamps
	sheet: string?, -- a surface of its own in Shared.Paints, in place of plain paint
	boost: number?, -- how much harder it hits
	pattern: string?, accent: Color3?, -- shared/MoreSkins.luau
	sounds: { Sound }?, -- in place of the gun's own shot (client/Rewards.luau has the recordings)
}

Skins.SLOTS = { "Sidearm", "Rifle", "Shotgun", "Vehicle" } :: { Slot }
Skins.RARITIES = { "Standard", "Rare", "Legendary" } :: { Rarity }

local TAN, ARCTIC = Color3.fromRGB(186, 156, 108), Color3.fromRGB(214, 220, 222)
local EMBER, BRASS = Color3.fromRGB(150, 38, 26), Color3.fromRGB(170, 126, 56)
local OLIVE, NIGHT, COBALT = Color3.fromRGB(92, 100, 64), Color3.fromRGB(30, 32, 36), Color3.fromRGB(36, 74, 146)

-- Samuel: "like 5 or 10% better". The low end of it: nobody without one is left behind.
Skins.BOOST = 0.05

local LIST: { Skin } = {
	{ id = "SidearmTan", slot = "Sidearm", name = "DESERT TAN", rarity = "Standard", color = TAN },
	{ id = "RifleTan", slot = "Rifle", name = "DESERT TAN", rarity = "Standard", color = TAN },
	{ id = "ShotgunTan", slot = "Shotgun", name = "DESERT TAN", rarity = "Standard", color = TAN },
	{ id = "SidearmArctic", slot = "Sidearm", name = "ARCTIC", rarity = "Standard", color = ARCTIC },
	{ id = "RifleArctic", slot = "Rifle", name = "ARCTIC", rarity = "Standard", color = ARCTIC },
	{ id = "ShotgunArctic", slot = "Shotgun", name = "ARCTIC", rarity = "Standard", color = ARCTIC },
	{ id = "VehicleTan", slot = "Vehicle", name = "DESERT TAN", rarity = "Standard", color = TAN },
	{ id = "VehicleOlive", slot = "Vehicle", name = "OLIVE DRAB", rarity = "Standard", color = OLIVE },
	{ id = "VehicleNight", slot = "Vehicle", name = "NIGHT", rarity = "Standard", color = NIGHT },

	{ id = "SidearmEmber", slot = "Sidearm", name = "EMBER", rarity = "Rare", color = EMBER },
	{ id = "RifleEmber", slot = "Rifle", name = "EMBER", rarity = "Rare", color = EMBER },
	{ id = "ShotgunEmber", slot = "Shotgun", name = "EMBER", rarity = "Rare", color = EMBER },
	{ id = "SidearmBrass", slot = "Sidearm", name = "BRASS", rarity = "Rare", color = BRASS },
	{ id = "RifleBrass", slot = "Rifle", name = "BRASS", rarity = "Rare", color = BRASS },
	{ id = "ShotgunBrass", slot = "Shotgun", name = "BRASS", rarity = "Rare", color = BRASS },
	{ id = "VehicleArctic", slot = "Vehicle", name = "ARCTIC", rarity = "Rare", color = ARCTIC },
	{ id = "VehicleEmber", slot = "Vehicle", name = "EMBER", rarity = "Rare", color = EMBER },
	{ id = "VehicleCobalt", slot = "Vehicle", name = "COBALT", rarity = "Rare", color = COBALT },

	{
		id = "LastWord", slot = "Sidearm", name = "LAST WORD", rarity = "Legendary", color = Color3.fromRGB(184, 138, 58),
		glow = Color3.fromRGB(255, 190, 80), sheet = "LastWord", boost = Skins.BOOST,
		sounds = { { name = "LastWord" }, { name = "LastWordRing", share = 0.8 } },
	},
	{
		id = "Nightjar", slot = "Rifle", name = "NIGHTJAR", rarity = "Legendary", color = Color3.fromRGB(38, 44, 52),
		glow = Color3.fromRGB(90, 217, 255), sheet = "Nightjar", boost = Skins.BOOST,
		sounds = { { name = "Nightjar" }, { name = "NightjarArc", share = 0.7 } },
	},
	{
		id = "Thunderhead", slot = "Shotgun", name = "THUNDERHEAD", rarity = "Legendary", color = Color3.fromRGB(58, 70, 92),
		glow = Color3.fromRGB(150, 190, 255), sheet = "Thunderhead", boost = Skins.BOOST,
		sounds = { { name = "Thunderhead" }, { name = "ThunderheadRoll", share = 0.9 } },
	},
}
MoreSkins.add(LIST, Skins.BOOST)
Skins.LIST = LIST

local byId: { [string]: Skin } = {}
for _, skin in LIST do
	byId[skin.id] = skin
end

-- Nil for the plain one, and for an id from a newer version.
function Skins.get(id: unknown): Skin?
	return if type(id) == "string" then byId[id] else nil
end

-- The attribute on a player that says what they have on.
function Skins.attribute(slot: string): string
	return "Skin" .. slot
end

-- How hard a shot hits with a boost. What takes blows in whole numbers only (a drone goes
-- down after so many) cannot feel one twentieth, so that is saved up: `carry` is what is
-- saved already, and every twentieth hit counts for two. Gives back the blow and the carry.
function Skins.hit(much: number, boost: number, takesBlow: boolean, carry: number): (number, number)
	if boost <= 0 then
		return much, carry
	elseif takesBlow then
		return much * (1 + boost), carry
	end
	local whole = math.max(1, math.floor(much + 0.5))
	local saved = carry + whole * boost
	if saved >= 1 - 1e-9 then
		return whole + 1, saved - 1
	end
	return much, saved
end

return Skins
