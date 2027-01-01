--!nocheck
-- What the grind looks like (src/client/Rewards.luau, Paint.luau) in a pretend Roblox: the
-- words, what is pressed, when it is there, the paint on a gun and a vehicle, the sound of a
-- legendary one, and the handle of a locked door.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Color3 = roblox.Color3

local function setup(own)
	local world = Pretend.new(".")
	local player = world.addPlayer("P1", 1)
	world.localPlayer = player
	world.services.Players.LocalPlayer = player
	local s = { world = world, player = player, asked = {}, heard = {} }
	world.stubs["src/client/GunSound"] = {
		SOUNDS = {},
		play = function(name, share, speed)
			table.insert(s.heard, name)
			s.last = { share = share, speed = speed }
		end,
	}
	s.GunSound = world.stubs["src/client/GunSound"]
	local round = world.new("Folder", "Round")
	world.new("RemoteEvent", "RewardAsk").Parent = round
	round.RewardAsk.OnServerEvent:Connect(function(_, ...)
		table.insert(s.asked, table.concat({ ... }, " "))
	end)
	s.gui = player.PlayerGui
	function s.give(new)
		player:SetAttribute("DriveTier", new.tier)
		player:SetAttribute("Rewards", serde.encode("json", new))
	end
	s.menu = world.new("ScreenGui", "MainMenu")
	s.menu.Enabled = true
	s.menu.Parent = s.gui
	if own then
		s.give(own)
	end
	s.Rewards = world.load("src/client/Rewards")
	s.Rewards.start(round)
	world.run(0.5)
	function s.find(gui, name)
		return s.gui:FindFirstChild(gui):FindFirstChild(name, true)
	end
	-- All that can be read on a screen now.
	function s.reading(name)
		local words = {}
		local function walk(root)
			for _, item in root:GetChildren() do
				if item.Visible ~= false then
					if (item.ClassName == "TextLabel" or item.ClassName == "TextButton") and item.Text ~= "" then
						table.insert(words, item.Text)
					end
					walk(item)
				end
			end
		end
		local gui = s.gui:FindFirstChild(name)
		if gui and gui.Enabled then
			walk(gui)
		end
		return table.concat(words, " | ")
	end
	function s.press(name)
		s.find("RewardsMenu", name).Activated:Fire()
		world.run(0.1)
	end
	return s
end
local NONE = { Sidearm = "", Rifle = "", Shotgun = "", Vehicle = "" }

return function(t)
	t.test("the menu shows one line, and all of it when that is pressed", function()
		local s = setup({ tier = 2, got = 90, need = 300, cases = 0, owned = {}, worn = NONE })
		t.eq(s.reading("RewardsMenu"), "NEXT: DROVER | 90 / 300")
		s.press("Garage")
		local all = s.reading("RewardsMenu")
		for _, step in s.world.load("src/shared/Salvage").ORDER do
			t.ok(string.find(all, step.title, 1, true), step.title)
		end
		t.ok(not string.find(all, "SIDEARM", 1, true))
		s.press("Garage")
		t.eq(s.reading("RewardsMenu"), "NEXT: DROVER | 90 / 300")
	end)

	t.test("it makes room for the menu's own drawers, and is gone in a game", function()
		local s = setup({ tier = 1, got = 0, need = 150, cases = 1, owned = {}, worn = NONE })
		s.player:SetAttribute("MenuDrawer", "Looks")
		s.world.run(0.3)
		t.eq(s.reading("RewardsMenu"), "")
		s.player:SetAttribute("MenuDrawer", "")
		s.world.run(0.3)
		t.ok(string.find(s.reading("RewardsMenu"), "OPEN YOUR CASE", 1, true))
		s.menu:Destroy()
		s.world.run(0.3)
		t.eq(s.reading("RewardsMenu"), "")
		t.eq(s.reading("RewardsNews"), "")
	end)

	t.test("nothing is there until the save is", function()
		local s = setup(nil)
		t.eq(s.reading("RewardsMenu"), "")
		s.give({ tier = 11, got = 0, need = 0, cases = 0, owned = {}, worn = NONE })
		s.world.run(0.3)
		t.eq(s.reading("RewardsMenu"), "EVERY VEHICLE IS YOURS")
	end)

	t.test("a case: one press, the names go by, and then what it was", function()
		local s = setup({ tier = 1, got = 0, need = 150, cases = 2, owned = {}, worn = NONE })
		t.ok(string.find(s.reading("RewardsMenu"), "OPEN A CASE  (2)", 1, true))
		s.press("OpenCase")
		t.eq(s.asked[1], "Open")
		s.give({ tier = 1, got = 0, need = 150, cases = 1, owned = { "Halberd" }, worn = NONE })
		s.player:SetAttribute("CaseNews", serde.encode("json", { number = 1, id = "Halberd", rarity = "Legendary", salvage = 0 }))
		s.world.run(0.5)
		t.ok(not string.find(s.reading("RewardsMenu"), "PUT IT ON", 1, true), "not yet")
		t.ok(not string.find(s.reading("RewardsMenu"), "OPEN", 1, true), "one at a time")
		s.world.run(3)
		local all = s.reading("RewardsMenu")
		t.ok(string.find(all, "LEGENDARY RIFLE | HALBERD", 1, true), all)
		for _, item in s.find("RewardsMenu", "Case"):GetChildren() do
			if item.Text == "PUT IT ON" then
				item.Activated:Fire()
			end
		end
		t.eq(s.asked[2], "Wear Rifle Halberd")
		s.world.run(0.3)
		t.ok(string.find(s.reading("RewardsMenu"), "OPEN YOUR CASE", 1, true), "and the next one waits")
	end)

	t.test("nothing new left of that kind: it says so, and what it pays", function()
		local s = setup({ tier = 1, got = 0, need = 150, cases = 0, owned = { "RifleTan" }, worn = NONE })
		s.player:SetAttribute("CaseNews", serde.encode("json", { number = 2, id = "", rarity = "Rare", salvage = 80 }))
		s.world.run(4)
		local all = s.reading("RewardsMenu")
		t.ok(string.find(all, "NO NEW RARE SKIN FOR NOW | +80 SALVAGE", 1, true), all)
		t.ok(not string.find(all, "PUT IT ON", 1, true))
	end)

	t.test("the case names the one vehicle it is for, and the page goes to it", function()
		local s = setup({ tier = 3, got = 0, need = 450, cases = 0, owned = { "BanditEmber" }, worn = NONE })
		s.player:SetAttribute("CaseNews", serde.encode("json", { number = 1, id = "BanditEmber", rarity = "Rare", salvage = 0 }))
		s.world.run(4)
		t.ok(string.find(s.reading("RewardsMenu"), "RARE BANDIT PAINT | EMBER", 1, true), s.reading("RewardsMenu"))
		for _, item in s.find("RewardsMenu", "Case"):GetChildren() do
			if item.Text == "PUT IT ON" then
				item.Activated:Fire()
			end
		end
		t.eq(s.asked[1], "Wear Bandit BanditEmber")
		s.press("Garage")
		s.press("Skins")
		t.ok(string.find(s.reading("RewardsMenu"), "BANDIT PAINT", 1, true), s.reading("RewardsMenu"))
	end)

	t.test("every name fits its line, and epic has a color of its own", function()
		local s = setup({ tier = 1, got = 0, need = 150, cases = 0, owned = {}, worn = NONE })
		local Skins = s.world.load("src/shared/Skins")
		for _, skin in Skins.LIST do
			local over, name = s.Rewards.news({ id = skin.id, rarity = skin.rarity, salvage = 0 })
			t.ok(#over <= 32 and #name <= 16, `{over}: {name}`)
		end
		t.eq(s.Rewards.news({ id = "AirGap", rarity = "Epic", salvage = 0 }), "EPIC SIDEARM")
		t.eq(s.Rewards.news({ id = "Tusk", rarity = "Epic", salvage = 0 }), "EPIC PACKER PAINT", "not as if it were the vehicle")
		local seen = {}
		for _, rarity in Skins.RARITIES do
			local tint = s.Rewards.TINT[rarity]
			t.ok(tint and not seen[tostring(tint)], rarity)
			seen[tostring(tint)] = true
		end
	end)

	local function arrows(s)
		local list = {}
		for _, item in s.gui.RewardsMenu:GetDescendants() do
			if item.Text == ">" and item.Visible then
				table.insert(list, item)
			end
		end
		return list
	end

	t.test("skins go round through what they have, the plain one too", function()
		local owned = { "RifleTan", "Nightjar", "PackerOlive" }
		local s = setup({ tier = 1, got = 0, need = 150, cases = 0, owned = owned, worn = NONE })
		t.eq(table.concat(s.Rewards.choices({ owned = owned }, "Rifle"), ","), ",RifleTan,Nightjar")
		s.press("Garage")
		s.press("Skins")
		local list = arrows(s)
		t.eq(#list, 2, "no arrows where there is nothing to choose")
		list[1].Activated:Fire()
		t.eq(s.asked[1], "Wear Rifle RifleTan")
		list[2].Activated:Fire()
		t.eq(s.asked[2], "Wear Packer PackerOlive")
		s.give({ tier = 1, got = 0, need = 150, cases = 0, owned = owned, worn = { Rifle = "Nightjar" } })
		s.world.run(0.1)
		list[1].Activated:Fire()
		t.eq(s.asked[3], "Wear Rifle ", "round to the plain one")
	end)

	t.test("one vehicle after the other, and the cars of the town for who has an old skin", function()
		local owned = { "PackerOlive", "VehicleTan", "PackerTan", "BanditTan", "DroverTan" }
		local own = { tier = 3, got = 0, need = 450, cases = 0, owned = owned, worn = { Packer = "PackerOlive" } }
		local s = setup(own)
		t.eq(table.concat(s.Rewards.vehicles(own), " "), "Packer Bandit Drover Vehicle")
		t.eq(table.concat(s.Rewards.vehicles({ tier = 2, owned = {} }), " "), "Packer Bandit")
		s.press("Garage")
		s.press("Skins")
		t.ok(string.find(s.reading("RewardsMenu"), "DROVER PAINT", 1, true), "the newest one first")
		local seen = {}
		for _ = 1, 4 do
			arrows(s)[1].Activated:Fire() -- no gun has any, so this is the vehicle
			s.world.run(0.1)
			for _, name in { "PACKER", "BANDIT", "DROVER", "OTHER CARS" } do
				if string.find(s.reading("RewardsMenu"), name .. " PAINT", 1, true) then
					table.insert(seen, name)
				end
			end
		end
		t.eq(table.concat(seen, ","), "OTHER CARS,PACKER,BANDIT,DROVER")
		t.eq(#s.asked, 0, "looking changes nothing")
	end)

	t.test("all the skins there are, for somebody who has every one: the same five lines", function()
		local owned = {}
		local s = setup(nil)
		local Skins = s.world.load("src/shared/Skins")
		for _, skin in Skins.LIST do
			table.insert(owned, skin.id)
		end
		s.give({ tier = 11, got = 0, need = 0, cases = 0, owned = owned, worn = NONE })
		s.world.run(0.3)
		s.press("Garage")
		s.press("Skins")
		t.eq(#arrows(s), 5)
		local most = 0
		for _, slot in Skins.SLOTS do
			most = math.max(most, #s.Rewards.choices({ owned = owned }, slot))
		end
		t.ok(most <= 20, `{most} at most in one line`)
	end)

	t.test("between two days it is under the card, with what the day brought", function()
		local s = setup({ tier = 1, got = 78, need = 150, cases = 0, owned = {}, worn = NONE })
		s.menu:Destroy()
		local rest = s.world.new("ScreenGui", "Break")
		rest.Enabled = true
		local card = s.world.new("Frame", "Frame")
		card.Size = roblox.UDim2.fromOffset(330, 168)
		card.Parent = rest
		rest.Parent = s.gui
		s.player:SetAttribute("RewardNews", serde.encode("json", { number = 1, gained = 78, got = 78, need = 150, next = "BANDIT", opened = {}, case = false }))
		s.world.run(0.3)
		t.eq(s.reading("RewardsNews"), "NEXT: BANDIT | 78 / 150 | +78 SALVAGE")
		s.give({ tier = 2, got = 9, need = 300, cases = 1, owned = {}, worn = NONE })
		s.player:SetAttribute("RewardNews", serde.encode("json", { number = 2, gained = 181, got = 9, need = 300, next = "DROVER", opened = { "BANDIT" }, case = true }))
		s.world.run(0.3)
		t.eq(s.reading("RewardsNews"), "BANDIT UNLOCKED | 9 / 300 | +181 SALVAGE   A CASE ON THE MENU")
		rest.Enabled = false
		s.world.run(0.3)
		t.eq(s.reading("RewardsNews"), "")
	end)

	t.test("a legendary gun sounds like itself, and nothing else does", function()
		local s = setup({ tier = 1, got = 0, need = 150, cases = 0, owned = {}, worn = NONE })
		s.GunSound.play("Rifle")
		s.player:SetAttribute("SkinRifle", "RifleTan")
		s.GunSound.play("Rifle")
		s.player:SetAttribute("SkinRifle", "Nightjar")
		s.player:SetAttribute("SkinSidearm", "LastWord")
		s.GunSound.play("Rifle")
		s.GunSound.play("Shotgun")
		s.GunSound.play("MagIn", 0.5, 2)
		t.eq(s.last.speed, 2)
		s.GunSound.play("Sidearm", 0.8, 0.82) -- the kite's
		t.eq(table.concat(s.heard, " "), "NightjarArc MagIn Sidearm", "the guns have files of their own (LegendaryShots)")
		local levels = s.world.load("src/shared/SoundLevels").LEVELS
		for _, skin in s.world.load("src/shared/Skins").LIST do
			for _, sound in skin.sounds or {} do
				local entry = s.GunSound.SOUNDS[sound.name]
				t.ok(entry, sound.name)
				for _, id in entry.ids do
					t.ok(levels[id], `{id} was measured`)
				end
			end
		end
	end)

	-- PAINT
	local function mesh(s, parent, name, color)
		local part = s.world.new("MeshPart", name)
		part.Color, part.Transparency, part.Material = color or Color3.new(1, 1, 1), 0, roblox.Enum.Material.SmoothPlastic
		local surface = s.world.new("SurfaceAppearance", "SurfaceAppearance")
		surface.Color = Color3.new(1, 1, 1)
		surface.Parent = part
		part.Parent = parent
		return part, surface
	end
	local function sheets(s, names)
		local folder = s.world.new("Folder", "Paints")
		for _, name in names do
			s.world.new("SurfaceAppearance", name).Parent = folder
		end
		s.world.files["src/shared/Paints"] = folder
	end

	t.test("a gun puts its paint on in the hand, and takes it off again", function()
		local s = setup({ tier = 1, got = 0, need = 150, cases = 0, owned = {}, worn = NONE })
		sheets(s, { "AirRifle", "AirSidearm", "Nightjar" })
		s.player:SetAttribute("SkinRifle", "RifleTan")
		local gun = s.world.new("Model", "Rifle")
		gun:SetAttribute("Gun", "Rifle")
		local prop = s.world.new("Model", "AirRifleProp")
		prop.Parent = gun
		local body, own = mesh(s, prop, "Body")
		local glow = s.world.new("MeshPart", "Glow")
		glow.Color, glow.Material, glow.Transparency = Color3.new(1, 0, 0), roblox.Enum.Material.Neon, 0
		glow.Parent = prop
		gun.Parent = s.player.Character
		s.player.Character.ChildAdded:Fire(gun)
		local Skins = s.world.load("src/shared/Skins")
		t.eq(body.Color, Skins.get("RifleTan").color)
		t.eq(own.Parent, nil)
		t.eq(#body:GetChildren(), 1)
		t.eq(glow.Color, Color3.new(1, 0, 0), "plain paint leaves the lamps")
		s.player:SetAttribute("SkinRifle", "Nightjar")
		t.eq(body.Color, Skins.get("Nightjar").color)
		t.eq(glow.Color, Skins.get("Nightjar").glow)
		t.eq(#body:GetChildren(), 1, "one surface, not two")
		s.player:SetAttribute("SkinRifle", nil)
		t.eq(body.Color, Color3.new(1, 1, 1))
		t.eq(own.Parent, body)
		t.eq(#body:GetChildren(), 1)
		t.eq(glow.Color, Color3.new(1, 0, 0))
	end)

	t.test("a gun that comes with a model of its own keeps its own surface", function()
		local s = setup({ tier = 1, got = 0, need = 150, cases = 0, owned = {}, worn = NONE })
		sheets(s, { "AirRifle", "Nightjar" })
		s.world.load("src/shared/Skins").get("Nightjar").model = "AirRifleTwo"
		s.player:SetAttribute("SkinRifle", "Nightjar")
		local gun = s.world.new("Model", "Rifle")
		gun:SetAttribute("Gun", "Rifle")
		local body, own = mesh(s, gun, "Body")
		gun.Parent = s.player.Character
		s.player.Character.ChildAdded:Fire(gun)
		t.eq(own.Parent, body)
		t.eq(body.Color, Color3.new(1, 1, 1))
		t.eq(s.Rewards.news({ id = "Halberd", rarity = "Legendary", salvage = 0 }), "LEGENDARY RIFLE")
		t.eq(s.Rewards.news({ id = "Nightjar", rarity = "Epic", salvage = 0 }), "EPIC RIFLE", "epic since the new ones are in")
	end)

	t.test("a vehicle: the outside only, the dented one too, and a tint while nothing is uploaded", function()
		local s = setup({ tier = 1, got = 0, need = 150, cases = 0, owned = {}, worn = NONE })
		local Skins = s.world.load("src/shared/Skins")
		local car = s.world.new("Model", "Packer")
		car:SetAttribute("Kind", "Packer")
		sheets(s, {})
		local function prop(name)
			local model = s.world.new("Model", name .. "Prop")
			model.Parent = car
			return model
		end
		local body, own = mesh(s, prop("PackerBody"), "Body")
		local cabin = mesh(s, car.PackerBodyProp, "Cabin")
		local deck = mesh(s, car.PackerBodyProp, "Deck")
		local wheel = mesh(s, prop("PackerWheel"), "Body")
		local steer = mesh(s, prop("PackerSteer"), "Body")
		s.world.tag(car, "TownCar")
		local cobalt = Skins.get("VehicleCobalt").color
		car:SetAttribute("Paint", "VehicleCobalt")
		t.eq(own.Parent, body, "nothing uploaded: its own surface stays")
		t.ok(own.Color ~= Color3.new(1, 1, 1) and own.Color.B > own.Color.R)
		car:SetAttribute("Paint", nil)
		t.eq(own.Color, Color3.new(1, 1, 1))
		sheets(s, { "Packer", "PackerDented" })
		car:SetAttribute("Paint", "VehicleCobalt")
		t.eq(body.Color, cobalt)
		for _, bare in { cabin, deck, wheel, steer } do
			t.eq(bare.Color, Color3.new(1, 1, 1))
		end
		local dented = mesh(s, prop("PackerDentedBody"), "Body")
		car.DescendantAdded:Fire(dented)
		s.world.run(0.1)
		t.eq(dented.Color, cobalt)
		t.eq(s.world.load("src/client/Paint").sheetOf(dented, car), "PackerDented")
		t.eq(s.world.load("src/client/Paint").sheetOf(body, car), "Packer")
		car:SetAttribute("Paint", "Nightjar")
		t.eq(body.Color, Color3.new(1, 1, 1), "a rifle's skin is none for a car")
	end)

	t.test("the handle of a locked one says so, and how far it is", function()
		local s = setup({ tier = 1, got = 90, need = 150, cases = 0, owned = {}, worn = NONE })
		local function car(kind)
			local model = s.world.new("Model", kind)
			model:SetAttribute("Kind", kind)
			local list = {}
			for _, action in { "Drive", "Ride" } do
				local prompt = s.world.new("ProximityPrompt", "ProximityPrompt")
				prompt.ActionText, prompt.ObjectText = action, kind
				prompt.Parent = model
				list[action] = prompt
			end
			model.Parent = s.world.services.Workspace
			s.world.tag(model, "TownCar")
			return list
		end
		local packer, bandit, goliath, scout = car("Packer"), car("Bandit"), car("Goliath"), car("Scout")
		s.world.run(1.5)
		t.eq(packer.Drive.ActionText, "Drive")
		t.eq(scout.Drive.ActionText, "Drive")
		t.eq(bandit.Drive.ActionText, "Locked  90 of 150")
		t.eq(goliath.Drive.ActionText, "Locked")
		t.eq(goliath.Ride.ActionText, "Ride")
		s.give({ tier = 2, got = 0, need = 300, cases = 0, owned = {}, worn = NONE })
		s.world.run(0.1)
		t.eq(bandit.Drive.ActionText, "Drive")
	end)

	t.test("no how to and no exclamation marks on the screen", function()
		local text = fs.readFile("src/client/Rewards.luau")
		for line in string.gmatch(text, "[^\n]+") do
			if string.find(line, "%.Text =") then
				t.ok(not string.find(line, "!", 1, true), line)
			end
		end
	end)
end
