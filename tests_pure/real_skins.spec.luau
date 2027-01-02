--!nocheck
-- The twelve epic skins of src/shared/RealSkins.luau: each is whole, for one gun, and its
-- picture goes on only together with the mesh that is laid out for it. Both come off again.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local WHITE = roblox.Color3.new(1, 1, 1)
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local PARTS = { Sidearm = { "Body", "Slide" }, Rifle = { "Body", "Bolt" }, Shotgun = { "Body", "Pump" } }

local function setup(numbers)
	local world = Pretend.new(".")
	local Real = world.load("src/shared/RealSkins")
	Real.IN = numbers or Real.IN
	return world, world.load("src/shared/Skins"), Real
end

-- How big a PNG is, from its first bytes.
local function sizeOf(path)
	local head = buffer.fromstring(string.sub(fs.readFile(path), 1, 24))
	local function big(at)
		return buffer.readu8(head, at) * 16777216 + buffer.readu8(head, at + 1) * 65536 + buffer.readu8(head, at + 2) * 256 + buffer.readu8(head, at + 3)
	end
	return big(16), big(20)
end

return function(t)
	t.test("twelve, by the numbers on the pictures, four for each gun, and all are in", function()
		local _, Skins, Real = setup()
		t.eq(#Real.DESIGNS, 12)
		t.eq(#Real.IN, 12)
		local per, names, ids = {}, {}, {}
		for _, skin in Skins.LIST do
			names[skin.name] = (names[skin.name] or 0) + 1
			ids[skin.id] = (ids[skin.id] or 0) + 1
		end
		for index, design in Real.DESIGNS do
			t.eq(Real.IN[index], design.number)
			t.ok(design.number == 39 or design.number >= 41 and design.number <= 51, "the ones he picked, and no other")
			t.ok(#design.name <= 14, `{design.name} fits the menu`)
			t.eq(names[design.name], 1, `{design.name} is no other skin's name`)
			t.eq(ids[design.id], 1)
			local skin = Skins.get(design.id)
			t.eq(skin.rarity, "Epic")
			t.eq(skin.slot, design.slot)
			t.eq(skin.sheet, design.id)
			t.eq(skin.boost, nil, "only a legendary hits harder")
			t.eq(skin.sounds, nil, "it fires with the gun's own sound")
			t.eq(skin.model, nil)
			per[design.slot] = (per[design.slot] or 0) + 1
		end
		for _, gun in Skins.GUNS do
			t.eq(per[gun], 4)
		end
	end)

	t.test("one that is taken out is not there, and the others stay", function()
		local _, whole = setup()
		local _, Skins = setup({ 43, 47 })
		t.eq(#Skins.LIST, #whole.LIST - 10)
		t.ok(Skins.get("Retention") and Skins.get("Treeline"))
		t.eq(Skins.get("Billet"), nil)
		t.eq(Skins.on({ Sidearm = "Billet" }, { Billet = true }, "Sidearm"), nil, "a plain gun")
	end)

	t.test("each comes out of a case at every step of the ladder, and only once", function()
		local world, _, Real = setup()
		local Cases = world.load("src/shared/Cases")
		for tier = 1, #world.load("src/shared/Salvage").ORDER do
			local there = {}
			for _, skin in Cases.pool("Epic", { Oxblood = true }, tier) do
				there[skin.id] = true
			end
			for _, design in Real.DESIGNS do
				t.eq(there[design.id] == true, design.id ~= "Oxblood", design.id)
			end
		end
	end)

	t.test("each picture is there, and as big as it should be", function()
		local _, _, Real = setup()
		for _, design in Real.DESIGNS do
			for map, size in { [""] = 4096, _Normal = 4096, _Roughness = 2048, _Metalness = 2048 } do
				local path = `assets/paints_real/{design.id}{map}.png`
				t.ok(fs.isFile(path), path)
				local wide, high = sizeOf(path)
				t.eq(wide, size, path)
				t.eq(high, size, path)
			end
			t.ok(fs.isFile(`assets/paints_real/icons/{design.id}.png`), `the small picture of {design.id}`)
		end
	end)

	t.test("the new meshes are the plain guns again: same pieces, same size, same place", function()
		local function props(name)
			return serde.decode("json", fs.readFile(`assets/{name}/parts.json`)).props
		end
		local fine, air, rifle = props("fineguns"), props("air"), props("rifle")
		for gun, pieces in PARTS do
			local old, new = (air["Air" .. gun] or rifle["Air" .. gun]).meshes, fine["Fine" .. gun].meshes
			local count = 0
			for _ in new do
				count += 1
			end
			t.eq(count, #pieces)
			for _, piece in pieces do
				local a, b = old[`Air{gun}_{piece}`], new[`Fine{gun}_{piece}`]
				t.ok(a and b, piece)
				for axis = 1, 3 do
					t.eq(a.size[axis], b.size[axis])
					t.eq(a.center[axis], b.center[axis])
				end
			end
		end
	end)

	t.test("the server shares the three meshes, and the tool knows their set", function()
		local items, tool = fs.readFile("src/server/Items.luau"), fs.readFile("tools/make_models.py")
		for gun in PARTS do
			t.ok(string.find(items, `"Fine{gun}"`, 1, true))
		end
		t.ok(string.find(tool, `"RogueFineGuns": "fineguns"`, 1, true))
	end)

	-- PAINT
	-- `fine` has the guns whose new mesh is uploaded. ApplyMesh is as in Roblox: it takes the
	-- other one's shape and, with it, a size that the code must not keep.
	local function paint(sheets, fine, isBroken)
		local world, Skins, Real = setup()
		local folder, hand = world.new("Folder", "Paints"), world.new("Folder", "HandModels")
		for _, name in sheets do
			local sheet = world.new("SurfaceAppearance", name)
			sheet:SetAttribute("Mark", name)
			sheet.Parent = folder
		end
		world.files["src/shared/Paints"] = folder
		local function mesh(parent, prop, name, id)
			local model = parent:FindFirstChild(prop .. "Prop") or world.new("Model", prop .. "Prop")
			model.Parent = parent
			local part = world.new("MeshPart", name)
			part.Color, part.Transparency, part.Material = WHITE, 0, roblox.Enum.Material.SmoothPlastic
			part.Size, part.MeshId, part.CFrame = Vector3.new(1, 2, 3), id, CFrame.new(1, 2, 3)
			part.Parent = model
			return part
		end
		for _, gun in fine do
			for _, piece in PARTS[gun] do
				mesh(hand, "Fine" .. gun, piece, `fine {gun} {piece}`)
			end
		end
		hand.Parent = world.services.ReplicatedStorage
		function world.methods:ApplyMesh(other)
			if isBroken then
				error("no")
			end
			self.MeshId, self.Size = other.MeshId, Vector3.new(9, 9, 9)
		end
		local function gun(kind, prop)
			local model, parts = world.new("Model", kind), {}
			model:SetAttribute("Gun", kind)
			for _, piece in PARTS[kind] do
				local part = mesh(model, prop or "Air" .. kind, piece, `plain {piece}`)
				local surface = world.new("SurfaceAppearance", "Own")
				surface.Color = WHITE
				surface.Parent = part
				parts[piece] = part
			end
			return model, parts
		end
		return world, Skins, world.load("src/client/Paint"), gun, Real
	end
	local function wears(part)
		local painted = part:FindFirstChild("Painted")
		return painted and painted:GetAttribute("Mark")
	end
	local AIR = { "AirSidearm", "AirRifle", "AirShotgun" }
	local ALL = { "Sidearm", "Rifle", "Shotgun" }

	t.test("each puts on its picture and its mesh, piece by piece, and takes both off again", function()
		local sheets = table.clone(AIR)
		for _, design in select(3, setup()).DESIGNS do
			table.insert(sheets, design.id)
		end
		local _, Skins, Paint, gun, Real = paint(sheets, ALL)
		for _, design in Real.DESIGNS do
			local model, parts = gun(design.slot)
			Paint.put(model, Skins.get(design.id))
			for piece, part in parts do
				t.eq(wears(part), design.id)
				t.eq(part.MeshId, `fine {design.slot} {piece}`)
				t.eq(part.Size, Vector3.new(1, 2, 3), "as big as before")
				t.eq(part.CFrame, CFrame.new(1, 2, 3))
			end
			Paint.put(model, nil)
			for piece, part in parts do
				t.ok(part:FindFirstChild("Own") and not wears(part) and part.Color == WHITE)
				t.eq(part.MeshId, `plain {piece}`)
				t.eq(part.Size, Vector3.new(1, 2, 3))
			end
		end
	end)

	t.test("from one skin to another: never the old mesh with the new picture, or the other way round", function()
		local _, Skins, Paint, gun = paint({ "AirSidearm", "Retention", "Billet", "Geode" }, ALL)
		local model, parts = gun("Sidearm")
		for _, step in { "Retention", "Billet", "Geode", "Billet", "SidearmTan", "Retention", "Retention" } do
			Paint.put(model, Skins.get(step))
			local isReal = step == "Retention" or step == "Billet"
			for piece, part in parts do
				t.eq(wears(part), if step == "SidearmTan" then "AirSidearm" else step)
				t.eq(part.MeshId, if isReal then `fine Sidearm {piece}` else `plain {piece}`, step)
			end
		end
		Paint.put(model, nil)
		t.eq(parts.Slide.MeshId, "plain Slide")
		t.ok(parts.Slide:FindFirstChild("Own"))
	end)

	t.test("a mesh or a picture that is not uploaded, or an older game: plain paint in its color", function()
		for _, case in { { { "AirRifle", "Treeline" }, {} }, { { "AirRifle" }, ALL }, { { "AirRifle", "Treeline" }, ALL, true } } do
			local _, Skins, Paint, gun = paint(table.unpack(case))
			local model, parts = gun("Rifle")
			Paint.put(model, Skins.get("Treeline"))
			for piece, part in parts do
				t.eq(wears(part), "AirRifle")
				t.eq(part.Color, Skins.get("Treeline").color)
				t.eq(part.MeshId, `plain {piece}`)
				t.eq(part.Size, Vector3.new(1, 2, 3))
			end
			Paint.put(model, nil)
			t.ok(parts.Body:FindFirstChild("Own") and parts.Body.Color == WHITE)
		end
	end)

	t.test("a gun that is another model keeps its shape", function()
		local _, Skins, Paint, gun = paint({ "AirSidearm", "Retention" }, ALL)
		for _, prop in { "Vesper", "Sidearm" } do
			local model, parts = gun("Sidearm", prop)
			Paint.put(model, Skins.get("Retention"))
			for piece, part in parts do
				t.ok(wears(part) ~= "Retention")
				t.eq(part.MeshId, `plain {piece}`)
			end
		end
	end)
end
