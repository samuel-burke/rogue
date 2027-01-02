--!strict
-- What comes out of a case (shared/Cases.luau): paint for the three guns and for each of the
-- vehicles, and legendary guns with a look and a sound of their own and a little more behind
-- each shot. Only data and rules. client/Paint.luau puts it on.
--
-- A skin is for one thing: one gun, or one vehicle. Samuel, Jan 1: "Instead of unlocking a
-- skin for every vehicle or every gun, maybe it should only unlock for one item."

local EpicSkins = require(script.Parent.EpicSkins)
local MoreSkins = require(script.Parent.MoreSkins)
local RealSkins = require(script.Parent.RealSkins)
local Salvage = require(script.Parent.Salvage)

local Skins = {}

-- "Sidearm", "Rifle", "Shotgun", or a vehicle by its name in Salvage.ORDER ("Packer").
-- "Vehicle" is a skin from before Jan 1, 2027, which is for all of them (Skins.OLD).
export type Slot = string
export type Rarity = "Standard" | "Rare" | "Epic" | "Legendary"
export type Sound = { name: string, speed: number?, share: number? }
export type Skin = {
	id: string,
	slot: Slot,
	name: string,
	rarity: Rarity,
	color: Color3, -- the paint
	glow: Color3?, -- its lamps
	sheet: string?, -- a surface of its own in Shared.Paints, in place of plain paint
	-- A gun of its own: the name of its pieces as server/Props.luau has them, in place of
	-- "AirSidearm", "AirRifle" or "AirShotgun". It comes with its own surface, so no paint goes
	-- on it. Its numbers are in shared/LegendaryGuns.luau (docs/LEGENDARY_GUNS.md)
	model: string?,
	boost: number?, -- how much harder it hits. Only a legendary has one, see below
	pattern: string?, accent: Color3?, -- shared/MoreSkins.luau
	old: string?, -- who has this old one has this one too
	sounds: { Sound }?, -- in place of the gun's own shot (client/Rewards.luau has the recordings)
}

Skins.GUNS = { "Sidearm", "Rifle", "Shotgun" } :: { Slot }
Skins.SLOTS = table.clone(Skins.GUNS) :: { Slot }
for _, step in Salvage.ORDER do
	table.insert(Skins.SLOTS, step.kind)
end
table.insert(Skins.SLOTS, "Vehicle")
Skins.RARITIES = { "Standard", "Rare", "Epic", "Legendary" } :: { Rarity }

local TAN, ARCTIC = Color3.fromRGB(186, 156, 108), Color3.fromRGB(214, 220, 222)
local EMBER, BRASS = Color3.fromRGB(150, 38, 26), Color3.fromRGB(170, 126, 56)
local OLIVE, NIGHT, COBALT = Color3.fromRGB(92, 100, 64), Color3.fromRGB(30, 32, 36), Color3.fromRGB(36, 74, 146)

-- Samuel: "like 5 or 10% better". The low end of it: nobody without one is left behind.
-- Every legendary has it, and nothing else does.
Skins.BOOST = 0.05

-- Samuel, Jan 1: "Legendary needs a new blender model." These three are only a surface. Now
-- that guns with a model of their own are in (MODELS_IN below) they are epic, without the
-- boost. Whoever has one keeps it. Set to false, one is legendary again.
Skins.TO_EPIC = { LastWord = true, Nightjar = true, Thunderhead = true } :: { [string]: boolean }

-- One with the slot "Vehicle" is written once here, and becomes one for each vehicle below.
local DESIGNS: { Skin } = {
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
		glow = Color3.fromRGB(255, 190, 80), sheet = "LastWord",
		sounds = { { name = "LastWord" }, { name = "LastWordRing", share = 0.8 } },
	},
	{
		id = "Nightjar", slot = "Rifle", name = "NIGHTJAR", rarity = "Legendary", color = Color3.fromRGB(38, 44, 52),
		glow = Color3.fromRGB(90, 217, 255), sheet = "Nightjar",
		sounds = { { name = "Nightjar" }, { name = "NightjarArc", share = 0.7 } },
	},
	{
		id = "Thunderhead", slot = "Shotgun", name = "THUNDERHEAD", rarity = "Legendary", color = Color3.fromRGB(58, 70, 92),
		glow = Color3.fromRGB(150, 190, 255), sheet = "Thunderhead",
		sounds = { { name = "Thunderhead" }, { name = "ThunderheadRoll", share = 0.9 } },
	},
}

-- The three that are a model of their own. One set to true can come out of a case. Without its
-- model whoever won it would hold the plain gun, so publish only with all three uploaded, or
-- set the missing one to false (docs/JAN1_ALL.md). Not all three: then no legendary is left.
Skins.MODELS_IN = { Vesper = true, Halberd = true, Breakwater = true } :: { [string]: boolean }
for _, design in
	{
		{
			id = "Vesper", slot = "Sidearm", name = "VESPER", rarity = "Legendary", color = Color3.fromRGB(44, 46, 50), model = "Vesper",
			sounds = { { name = "Vesper" }, { name = "VesperBolt", share = 0.8 } },
		},
		{
			id = "Halberd", slot = "Rifle", name = "HALBERD", rarity = "Legendary", color = Color3.fromRGB(112, 102, 86), model = "Halberd",
			sounds = { { name = "Halberd" }, { name = "HalberdPunch", share = 0.9 }, { name = "HalberdBarrel", share = 0.8 } },
		},
		{
			id = "Breakwater", slot = "Shotgun", name = "BREAKWATER", rarity = "Legendary", color = Color3.fromRGB(86, 94, 72), model = "Breakwater",
			sounds = { { name = "Breakwater" }, { name = "BreakwaterGas", share = 0.9 } },
		},
	} :: { Skin }
do
	if Skins.MODELS_IN[design.id] then
		table.insert(DESIGNS, design)
	end
end
EpicSkins.add(DESIGNS)
RealSkins.add(DESIGNS)
MoreSkins.add(DESIGNS)

-- All that can come out of a case. And the old ones, which cannot any more: whoever won one
-- keeps it, and has it on everything they drive, as before.
Skins.LIST = {} :: { Skin }
Skins.OLD = {} :: { Skin }
for _, design in DESIGNS do
	if Skins.TO_EPIC[design.id] then
		design.rarity = "Epic"
	end
	design.boost = if design.rarity == "Legendary" then Skins.BOOST else nil
	if design.slot ~= "Vehicle" then
		table.insert(Skins.LIST, design)
		continue
	end
	table.insert(Skins.OLD, design)
	for _, step in Salvage.ORDER do
		local one = table.clone(design)
		-- "VehicleTan" makes "PackerTan", "BanditTan" and so on.
		one.id, one.slot, one.old = step.kind .. string.sub(design.id, #"Vehicle" + 1), step.kind, design.id
		table.insert(Skins.LIST, one)
	end
end

local byId: { [string]: Skin } = {}
for _, list in { Skins.LIST, Skins.OLD } do
	for _, skin in list do
		byId[skin.id] = skin
	end
end

-- Nil for the plain one, and for an id from a newer version.
function Skins.get(id: unknown): Skin?
	return if type(id) == "string" then byId[id] else nil
end

-- Is it theirs? `owned` is what the save has.
function Skins.has(owned: { [string]: boolean }, skin: Skin): boolean
	return owned[skin.id] == true or (skin.old ~= nil and owned[skin.old] == true)
end

-- What they have on there, or nil. `worn` and `owned` are of the save. Who has not chosen
-- for a vehicle yet goes on with the old skin they had on for all of them.
function Skins.on(worn: { [string]: string }, owned: { [string]: boolean }, slot: string): Skin?
	local id = worn[slot]
	if id == nil and not table.find(Skins.GUNS, slot) and worn.Vehicle then
		id = slot .. string.sub(worn.Vehicle, #"Vehicle" + 1)
	end
	local skin = Skins.get(id)
	return if skin and skin.slot == slot and Skins.has(owned, skin) then skin else nil
end

-- The attribute on a player that says what they have on.
function Skins.attribute(slot: string): string
	return "Skin" .. slot
end

-- And for what they drive, whatever it is: the army truck and the town's cars only have the
-- old skins. This is what goes on a vehicle as its Paint.
function Skins.paint(player: Player, kind: string): string?
	return player:GetAttribute(Skins.attribute(if table.find(Skins.SLOTS, kind) then kind else "Vehicle")) :: string?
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
