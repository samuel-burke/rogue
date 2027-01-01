--!nocheck
-- The designs of src/shared/MoreSkins.luau: each that is picked is whole, in the cases, on the
-- guns and vehicles, and heard. One that is not picked is not there at all.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Color3 = roblox.Color3
local WHITE = Color3.new(1, 1, 1)

-- The game's own modules, with these numbers picked.
local function setup(numbers)
	local world = Pretend.new(".")
	local More = world.load("src/shared/MoreSkins")
	More.IN = numbers or {}
	return world, world.load("src/shared/Skins"), More
end

local ALL = { 1, 3, 4, 7, 8, 9, 10, 11, 12, 13, 14, 15 } -- what Samuel picked

return function(t)
	local _, plain = setup({})
	local before = #plain.LIST
	-- How many skins a design is: one for each gun, and one for each vehicle there is.
	local function count_(Skins, design)
		local count = 0
		for _, slot in design.slots do
			count += if slot == "Vehicle" then #Skins.SLOTS - 4 else 1
		end
		return count
	end

	t.test("what is not picked is not there", function()
		local world, Skins, More = setup({})
		t.eq(#Skins.LIST, before)
		for _, design in More.DESIGNS do
			t.eq(Skins.get(design.id), nil)
			for _, slot in design.slots do
				t.eq(Skins.get(slot .. design.id), nil)
			end
		end
		local sounds = {}
		world.stubs["src/client/GunSound"] = { SOUNDS = sounds }
		world.load("src/client/MoreShots").add(sounds)
		t.eq(next(sounds), nil, "and no sound is loaded")
	end)

	t.test("the numbers are those on the pictures, each once, and all he picked are in", function()
		local More = Pretend.new(".").load("src/shared/MoreSkins")
		t.eq(table.concat(More.IN, " "), table.concat(ALL, " "))
		t.eq(#More.DESIGNS, #ALL)
		for index, design in More.DESIGNS do
			t.eq(design.number, ALL[index])
			t.ok(#design.name <= 14, `{design.name} fits the menu`)
			t.ok(not string.find(design.name, "!", 1, true))
		end
	end)

	t.test("each one alone brings itself and nothing else", function()
		for index, number in ALL do
			local world, Skins, More = setup({ number })
			local design = More.DESIGNS[index]
			t.eq(#Skins.LIST, before + count_(Skins, design), design.name)
			for at = before + 1, #Skins.LIST do
				local skin = Skins.LIST[at]
				t.eq(skin.name, design.name)
				t.eq(Skins.get(skin.id), skin)
			end
			local sounds = {}
			world.load("src/client/MoreShots").add(sounds)
			local count = 0
			for _ in sounds do
				count += 1
			end
			t.eq(count, if design.rarity == "Epic" then 2 else 0, design.name)
		end
	end)

	t.test("all of them: every skin is whole, and its name is its own", function()
		local _, Skins, More = setup(ALL)
		local seen, more = {}, 0
		for _, design in More.DESIGNS do
			more += count_(Skins, design)
		end
		for index, skin in Skins.LIST do
			t.ok(not seen[skin.id], skin.id)
			seen[skin.id] = true
			t.ok(table.find(Skins.SLOTS, skin.slot))
			if index <= before then
				continue
			elseif skin.rarity == "Epic" then
				t.ok(skin.sheet == skin.id and skin.glow and #skin.sounds == 2, skin.id)
				t.ok(table.find(Skins.GUNS, skin.slot))
			else
				t.ok(skin.rarity ~= "Legendary", "those need a model of their own")
				t.ok(not skin.sounds and not skin.sheet, "paint is only paint")
			end
			t.eq(skin.boost, nil, "only a legendary hits harder")
			t.ok(not skin.accent or not table.find(Skins.GUNS, skin.slot))
		end
		t.eq(#Skins.LIST, before + more)
	end)

	t.test("more skins do not move the odds, and each of them can come", function()
		for _, numbers in { {}, ALL } do
			local world, Skins = setup(numbers)
			local Cases = world.load("src/shared/Cases")
			local state = 7
			local random = { NextNumber = function()
				state = (state * 48271) % 2147483647
				return (state - 1) / 2147483646
			end }
			function random:NextInteger(low, high)
				return low + math.floor(self.NextNumber() * (high - low + 1))
			end
			local count, each = 0, {}
			for _ = 1, 30000 do
				local result = Cases.roll(random, {}, 11)
				count += if result.rarity == "Legendary" then 1 else 0
				if result.skin then
					each[result.skin.id] = true
				end
			end
			t.ok(math.abs(count / 300 - Cases.ODDS.Legendary) < 0.5, `{count / 300} in a hundred`)
			for _, skin in Skins.LIST do
				t.ok(each[skin.id], `{skin.id} can come`)
			end
		end
	end)

	t.test("the sounds: all measured, none too quiet, none too loud, and each gun has its own", function()
		local world = setup(ALL)
		local Levels = world.load("src/shared/SoundLevels")
		local sounds = {}
		world.load("src/client/MoreShots").add(sounds)
		local pairs_ = {}
		for name, entry in sounds do
			for _, id in entry.ids do
				t.ok(Levels.LEVELS[id], `{name}: {id} was never measured`)
				local peak = Levels.LEVELS[id].peak * Levels.volume(entry.volume, entry.ids, id)
				t.ok(peak >= 0.045 and peak <= 1.05, `{name}: {peak}`)
			end
			t.ok(entry.cut > 0.1)
			local key = `{entry.ids[1]} {entry.speed}`
			t.ok(not pairs_[key], `{name} sounds like {pairs_[key]}`)
			pairs_[key] = name
		end
		-- The second one is under the shot, never over it.
		local function peak(name)
			local entry = sounds[name]
			return Levels.LEVELS[entry.ids[1]].peak * entry.volume
		end
		for _, skin in world.load("src/shared/Skins").LIST do
			if skin.sounds and sounds[skin.sounds[1].name] then
				t.ok(peak(skin.sounds[1].name) > 1.8 * peak(skin.sounds[2].name), skin.id)
			end
		end
	end)

	-- PAINT
	local function paint(numbers, sheets)
		local world, Skins = setup(numbers)
		local folder = world.new("Folder", "Paints")
		for _, name in sheets do
			world.new("SurfaceAppearance", name).Parent = folder
		end
		world.files["src/shared/Paints"] = folder
		return world, Skins, world.load("src/client/Paint")
	end
	local function mesh(world, parent, name)
		local part = world.new("MeshPart", name)
		part.Color, part.Transparency, part.Material = WHITE, 0, roblox.Enum.Material.SmoothPlastic
		local surface = world.new("SurfaceAppearance", "Own")
		surface.Color = WHITE
		surface.Parent = part
		part.Parent = parent
		return part, surface
	end
	-- Which of the sheets it wears. The copy has lost its name, so it is known by a mark.
	local function wears(world, part)
		local painted = part:FindFirstChild("Painted")
		return painted and painted:GetAttribute("Mark")
	end
	local function mark(world)
		for _, sheet in world.files["src/shared/Paints"]:GetChildren() do
			sheet:SetAttribute("Mark", sheet.Name)
		end
	end
	local function prop(world, parent, name)
		local model = world.new("Model", name .. "Prop")
		model.Parent = parent
		return model
	end

	t.test("a pattern has a picture for each thing, and plain paint where it has none", function()
		local world, Skins, Paint = paint(ALL, { "Packer", "PackerDented", "AirRifle", "SplinterPacker", "SplinterAirRifle", "AirGap", "AirSidearm" })
		mark(world)
		local car = world.new("Model", "Packer")
		local body = mesh(world, prop(world, car, "PackerBody"), "Body")
		local dented = mesh(world, prop(world, car, "PackerDentedBody"), "Body")
		local wheel = mesh(world, prop(world, car, "PackerWheel"), "Body")
		Paint.put(car, Skins.get("VehicleSplinter"))
		t.eq(wears(world, body), "SplinterPacker")
		t.eq(wears(world, dented), "PackerDented", "not uploaded: the plain one")
		t.eq(dented.Color, Skins.get("VehicleSplinter").color)
		t.eq(wheel:FindFirstChild("Painted"), nil)
		Paint.put(car, Skins.get("VehicleContour"))
		t.eq(wears(world, body), "Packer", "nothing of this pattern is uploaded")
		Paint.put(car, nil)
		t.eq(body:FindFirstChild("Painted"), nil)
		t.ok(body:FindFirstChild("Own") and body.Color == WHITE, "and off again")
		local gun = world.new("Model", "Rifle")
		local part = mesh(world, prop(world, gun, "AirRifle"), "Body")
		Paint.put(gun, Skins.get("RifleSplinter"))
		t.eq(wears(world, part), "SplinterAirRifle")
		local sidearm = world.new("Model", "Sidearm")
		local slide = mesh(world, prop(world, sidearm, "AirSidearm"), "Slide")
		Paint.put(sidearm, Skins.get("AirGap"))
		t.eq(wears(world, slide), "AirGap")
	end)

	t.test("two paints: the doors have the other one, on every vehicle and dented too", function()
		for _, sheets in { { "Packer", "PackerDented", "Car" }, {} } do
			local world, Skins, Paint = paint({ 11 }, sheets)
			local patrol = Skins.get("VehiclePatrol")
			local car = world.new("Model", "Packer")
			local parts = {}
			for _, name in { "PackerBody", "PackerDoorL", "PackerDentedBody", "PackerDentedDoorR" } do
				parts[name] = mesh(world, prop(world, car, name), "Body")
			end
			Paint.put(car, patrol)
			if #sheets > 0 then
				t.eq(parts.PackerBody.Color, patrol.color)
				t.eq(parts.PackerDentedBody.Color, patrol.color)
				t.eq(parts.PackerDoorL.Color, patrol.accent)
				t.eq(parts.PackerDentedDoorR.Color, patrol.accent)
			else
				t.ok(parts.PackerDoorL.Own.Color.R > parts.PackerBody.Own.Color.R + 0.2, "tinted only, and still two")
			end
			local roadster = world.new("Model", "Roadster")
			roadster:AddTag("ThrusterCar")
			local shell, door = mesh(world, roadster, "Body"), mesh(world, roadster, "DoorL_Body")
			Paint.put(roadster, patrol)
			if #sheets > 0 then
				t.eq(shell.Color, patrol.color)
				t.eq(door.Color, patrol.accent)
			end
		end
	end)

	t.test("one that is taken out again leaves a plain gun, and no error", function()
		local world, _, Paint = paint({}, { "AirSidearm" })
		local player = world.addPlayer("Me", 1)
		world.services.Players.LocalPlayer = player
		player:SetAttribute("SkinSidearm", "AirGap")
		local gun = world.new("Model", "Sidearm")
		gun:SetAttribute("Gun", "Sidearm")
		local slide = mesh(world, prop(world, gun, "AirSidearm"), "Slide")
		gun.Parent = player.Character
		Paint.start(function() end)
		t.eq(slide.Color, WHITE)
		t.eq(slide:FindFirstChild("Painted"), nil)
	end)
end
