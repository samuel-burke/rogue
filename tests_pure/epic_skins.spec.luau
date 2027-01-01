--!nocheck
-- The eighteen epic skins of src/shared/EpicSkins.luau: each is whole, for one gun or one
-- vehicle, and each part of a hurt vehicle wears the picture of its own state.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local WHITE = roblox.Color3.new(1, 1, 1)
local VEHICLES = { Hedgerow = "Bulwark", Whitewash = "Goliath", Tusk = "Packer", Razzle = "Longhaul", Sol = "Unit07", NearMiss = "Anvil" }

local function setup(numbers)
	local world = Pretend.new(".")
	local Epic = world.load("src/shared/EpicSkins")
	Epic.IN = numbers or Epic.IN
	return world, world.load("src/shared/Skins"), Epic
end

return function(t)
	t.test("eighteen, by the numbers on the pictures, and all are in", function()
		local _, Skins, Epic = setup()
		t.eq(#Epic.DESIGNS, 18)
		t.eq(#Epic.IN, 18)
		local per, names = {}, {}
		for _, skin in Skins.LIST do
			names[skin.name] = (names[skin.name] or 0) + 1
		end
		for index, design in Epic.DESIGNS do
			t.eq(design.number, 15 + index)
			t.eq(Epic.IN[index], design.number)
			t.ok(#design.name <= 14, `{design.name} fits the menu`)
			t.eq(names[design.name], 1, `{design.name} is no other skin's name`)
			local skin = Skins.get(design.id)
			t.ok(skin and table.find(Skins.LIST, skin))
			t.eq(skin.rarity, "Epic")
			t.eq(skin.slot, design.slot)
			t.eq(skin.sheet, design.id)
			t.eq(skin.boost, nil, "only a legendary hits harder")
			t.eq(skin.sounds, nil, "it fires with the gun's own sound")
			t.ok(table.find(Skins.SLOTS, skin.slot))
			per[design.slot] = (per[design.slot] or 0) + 1
			if not table.find(Skins.GUNS, design.slot) then
				t.eq(VEHICLES[design.id], design.slot)
			end
		end
		for _, gun in Skins.GUNS do
			t.eq(per[gun], 4)
		end
	end)

	t.test("one that is taken out is not there, and the others stay", function()
		local _, whole = setup()
		local _, Skins = setup({ 16, 30 })
		t.eq(#Skins.LIST, #whole.LIST - 16)
		t.ok(Skins.get("Marquee") and Skins.get("Tusk"))
		t.eq(Skins.get("Geode"), nil)
		t.eq(Skins.on({ Sidearm = "Geode" }, { Geode = true }, "Sidearm"), nil, "a plain gun")
	end)

	t.test("each picture is there, hurt ones too", function()
		local _, _, Epic = setup()
		for _, design in Epic.DESIGNS do
			for _, state in if VEHICLES[design.id] then { "", "Dented", "Smashed" } else { "" } do
				for _, map in { "", "_Normal", "_Roughness", "_Metalness" } do
					local path = `assets/paints_epic/{design.id}{state}{map}.png`
					t.ok(fs.isFile(path), path)
				end
			end
		end
		t.ok(fs.isFile("assets/paints_epic/Lure_Glow.png") and fs.isFile("assets/paints_epic/Embers_Glow.png"))
	end)

	t.test("they come out of a case, the vehicle ones only for what may be driven", function()
		local world, _, Epic = setup()
		local Cases = world.load("src/shared/Cases")
		local Salvage = world.load("src/shared/Salvage")
		for tier = 1, #Salvage.ORDER do
			local there = {}
			for _, skin in Cases.pool("Epic", {}, tier) do
				there[skin.id] = true
			end
			for _, design in Epic.DESIGNS do
				t.eq(there[design.id] == true, VEHICLES[design.id] == nil or Salvage.mayDrive(tier, design.slot), `{design.id} with {tier}`)
			end
		end
	end)

	-- PAINT
	local function paint(sheets, numbers)
		local world, Skins = setup(numbers)
		local folder = world.new("Folder", "Paints")
		for _, name in sheets do
			local sheet = world.new("SurfaceAppearance", name)
			sheet:SetAttribute("Mark", name)
			sheet.Parent = folder
		end
		world.files["src/shared/Paints"] = folder
		return world, Skins, world.load("src/client/Paint")
	end
	local function mesh(world, parent, prop, name)
		local model = world.new("Model", prop .. "Prop")
		model.Parent = parent
		local part = world.new("MeshPart", name or "Body")
		part.Color, part.Transparency, part.Material = WHITE, 0, roblox.Enum.Material.SmoothPlastic
		local surface = world.new("SurfaceAppearance", "Own")
		surface.Color = WHITE
		surface.Parent = part
		part.Parent = model
		return part
	end
	local function wears(part)
		local painted = part:FindFirstChild("Painted")
		return painted and painted:GetAttribute("Mark")
	end

	t.test("whole, dented and smashed pieces each wear their own picture, wheels and cabin none", function()
		local world, Skins, Paint = paint({ "Packer", "PackerDented", "PackerSmashed", "Tusk", "TuskDented", "TuskSmashed" })
		local car = world.new("Model", "Packer")
		local body, door = mesh(world, car, "PackerBody"), mesh(world, car, "PackerDoorL")
		local dented, smashed = mesh(world, car, "PackerDentedBody"), mesh(world, car, "PackerSmashedDoorR")
		local wheel, cabin = mesh(world, car, "PackerWheel"), mesh(world, car, "PackerBody", "Cabin")
		Paint.put(car, Skins.get("Tusk"))
		t.eq(wears(body), "Tusk")
		t.eq(wears(door), "Tusk")
		t.eq(wears(dented), "TuskDented")
		t.eq(wears(smashed), "TuskSmashed")
		t.eq(wears(wheel), nil)
		t.eq(wears(cabin), nil)
		Paint.put(car, nil)
		for _, part in { body, door, dented, smashed } do
			t.ok(part:FindFirstChild("Own") and not wears(part) and part.Color == WHITE, "and off again")
		end
	end)

	t.test("not uploaded: plain paint in its main color, never the picture of another state", function()
		local world, Skins, Paint = paint({ "Packer", "PackerDented", "Tusk" })
		local car = world.new("Model", "Packer")
		local body, dented = mesh(world, car, "PackerBody"), mesh(world, car, "PackerDentedBody")
		Paint.put(car, Skins.get("Tusk"))
		t.eq(wears(body), "Tusk")
		t.eq(wears(dented), "PackerDented")
		t.eq(dented.Color, Skins.get("Tusk").color)
		-- Without any surface at all it is tinted, and nothing breaks.
		local bare, more, Brush = paint({})
		local gun = bare.new("Model", "Rifle")
		gun:SetAttribute("Gun", "Rifle")
		local part = mesh(bare, gun, "AirRifle")
		Brush.put(gun, more.get("Lure"))
		t.eq(wears(part), nil)
		t.ok(part.Own.Color ~= WHITE)
	end)

	t.test("the guns, and the other skins with a surface of their own, are as before", function()
		local world, Skins, Paint = paint({ "AirSidearm", "AirRifle", "Geode", "Nightjar", "ZeroDay" })
		local sidearm, rifle = world.new("Model", "Sidearm"), world.new("Model", "Rifle")
		local slide, body = mesh(world, sidearm, "AirSidearm", "Slide"), mesh(world, rifle, "AirRifle")
		Paint.put(sidearm, Skins.get("Geode"))
		t.eq(wears(slide), "Geode")
		for _, name in { "Nightjar", "ZeroDay" } do
			Paint.put(rifle, Skins.get(name))
			t.eq(wears(body), name)
		end
	end)
end
