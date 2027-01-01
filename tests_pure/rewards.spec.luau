--!nocheck
-- The server's side of the grind (src/server/Rewards.luau, RewardStore.luau, Legendary.luau)
-- with a pretend data store: what a day and a game pay, what is saved, and what no client
-- can talk it into. Then a whole game on the whole server, and the two wheels.

local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Server = require("./support/server")

-- A store that is shared by every server of one test, as the real one is.
local function newCloud()
	local cloud = { data = {}, isDown = false, writes = 0 }
	local function copy(value)
		return if type(value) == "table" then serde.decode("json", serde.encode("json", value)) else value
	end
	cloud.service = {
		GetDataStore = function(_, name)
			cloud.name = name
			return {
				GetAsync = function(_, key)
					assert(not cloud.isDown, "502")
					return copy(cloud.data[key])
				end,
				UpdateAsync = function(_, key, change)
					assert(not cloud.isDown, "502")
					local new = change(copy(cloud.data[key]))
					if new == nil then
						return nil
					end
					cloud.writes += 1
					cloud.data[key] = copy(new)
					return copy(new)
				end,
			}
		end,
	}
	return cloud
end

local function setup(count, cloud, friends)
	local world = Pretend.new(".")
	world.isStudio = false
	world.services.DataStoreService = (cloud or newCloud()).service
	local ended = {}
	world.stubs["src/server/Ranks"] = { ending = function(id) table.insert(ended, id) end }
	world.stubs["src/server/Credits"] = { add = function() end }
	local round = world.new("Folder", "Round")
	round:SetAttribute("State", "Quiet")
	local s = { world = world, round = round, crew = {}, ended = ended }
	for index = 1, count or 1 do
		local player = world.addPlayer("P" .. index, index)
		player:SetAttribute("GamesPlayed", 5)
		player.IsFriendsWithAsync = function(_, other)
			return friends ~= nil and table.find(friends, index) ~= nil and table.find(friends, other) ~= nil
		end
		s.crew[index] = player
	end
	local Rewards = world.load("src/server/Rewards")
	s.Ranks, s.Credits = world.stubs["src/server/Ranks"], world.stubs["src/server/Credits"]
	s.Store = world.load("src/server/RewardStore")
	Rewards.start(round)
	world.run(0.5)
	function s.read(name, player)
		local text = (player or s.crew[1]):GetAttribute(name)
		return if text then serde.decode("json", text) else nil
	end
	function s.salvage(index)
		return s.Store.total(s.Store.get(index or 1)).salvage
	end
	local function hunt(plugs)
		round:SetAttribute("Hunt", serde.encode("json", { plugs = plugs }))
	end
	-- One day: how many plugs came home, and how it ended.
	function s.day(plugs, isHeld, during)
		hunt({ "STRIKE", "RADAR", "COMMS" })
		round:SetAttribute("State", "Assault")
		world.run(0.2)
		if during then
			during()
		end
		for index = 1, plugs do
			local left = {}
			for other = index + 1, 3 do
				table.insert(left, `Plug{other}`)
			end
			if #left > 0 then
				hunt(left)
			else
				round:SetAttribute("Hunt", '{"plugs":[]}')
			end
			world.run(0.1)
		end
		round:SetAttribute("Outcome", if isHeld then "Win" else "Lose")
		round:SetAttribute("State", "Result")
		world.run(1)
		round:SetAttribute("Hunt", "")
		round:SetAttribute("State", "Quiet")
		world.run(0.5)
	end
	function s.ask(player, ...)
		round.RewardAsk.OnServerEvent:Fire(player, ...)
		world.run(0.3)
	end
	return s
end

return function(t)
	t.test("a lost day pays too, and a held one more", function()
		local s = setup()
		t.eq(s.crew[1]:GetAttribute("DriveTier"), 1)
		s.day(1, false, function()
			for _ = 1, 6 do
				s.Credits.add(s.crew[1], "Swat", 1)
			end
		end)
		t.eq(s.salvage(), 50 + 10 + 12 + 6, "the first of the date, the day, a plug and the work")
		local news = s.read("RewardNews")
		t.eq(news.gained, 78)
		t.eq(news.got, 78)
		t.eq(news.next, "BANDIT")
		s.day(3, true)
		t.eq(s.salvage(), 78 + 10 + 25 + 36)
		t.eq(s.read("RewardNews").gained, 71)
		t.eq(s.crew[1]:GetAttribute("DriveTier"), 1, "149 of 150")
		s.day(0, false)
		t.eq(s.crew[1]:GetAttribute("DriveTier"), 2)
		t.eq(s.read("RewardNews").opened[1], "BANDIT")
		t.eq(s.read("RewardNews").got, 9, "what was over goes on to the next")
		s.day(0, false)
		t.eq(#s.read("RewardNews").opened, 0, "said once")
	end)

	t.test("revives pay at once, five a day, and whoever leaves in the middle keeps them", function()
		local cloud = newCloud()
		local s = setup(1, cloud)
		s.round:SetAttribute("State", "Assault")
		s.world.run(0.2)
		for _ = 1, 9 do
			s.Credits.add(s.crew[1], "Revive", 1)
		end
		t.eq(s.salvage(), 15)
		s.world.services.Players.PlayerRemoving:Fire(s.crew[1])
		s.world.run(1)
		t.eq(cloud.data.Player_1.salvage, 15)
		t.eq(cloud.name, "Rewards")
	end)

	t.test("nothing outside of a day pays", function()
		local s = setup()
		s.Credits.add(s.crew[1], "Revive", 1)
		s.Credits.add(s.crew[1], "Swat", 20)
		s.round:SetAttribute("State", "Result")
		s.world.run(1)
		t.eq(s.salvage(), 0)
	end)

	t.test("the day's orders once each, and the first day once a date", function()
		local s = setup()
		s.round:SetAttribute("CrewRecord", serde.encode("json", { orders = { { count = 5, need = 5 }, { count = 1, need = 2 }, { count = 9, need = 3 } } }))
		s.day(0, false)
		t.eq(s.salvage(), 50 + 10 + 30)
		s.day(0, false)
		t.eq(s.salvage(), 100)
	end)

	t.test("a friend is worth a fifth more, a newcomer fifty", function()
		local s = setup(3, nil, { 1, 2 })
		s.crew[3]:SetAttribute("GamesPlayed", 0)
		s.day(0, false)
		t.eq(s.salvage(1), 72)
		t.eq(s.salvage(2), 72)
		t.eq(s.salvage(3), 60)
		s.Ranks.ending("Overrun", false)
		s.world.run(2)
		t.eq(s.salvage(1), 72 + 60)
		t.eq(s.salvage(3), 60, "nobody else here is new")
		t.eq(#s.ended, 1, "and Ranks hears of it as before")
	end)

	t.test("a case for a win and none for a loss. It is opened once", function()
		local cloud = newCloud()
		local s = setup(1, cloud)
		s.day(3, true)
		s.Ranks.ending("Overrun", false)
		s.world.run(2)
		t.eq(s.read("Rewards").cases, 0)
		t.eq(s.read("RewardNews").case, false)
		s.ask(s.crew[1], "Open")
		t.eq(s.crew[1]:GetAttribute("CaseNews"), nil)
		s.day(3, true)
		local before = s.salvage()
		s.Ranks.ending("ShutDown", true)
		s.world.run(2)
		t.eq(s.salvage(), before + 100)
		t.eq(s.read("Rewards").cases, 1)
		t.eq(s.read("RewardNews").case, true)
		for _ = 1, 5 do
			s.ask(s.crew[1], "Open")
		end
		local news = s.read("CaseNews")
		t.eq(s.read("Rewards").cases, 0)
		t.eq(s.read("Rewards").owned[1], news.id)
		t.eq(#s.read("Rewards").owned, 1)
		t.eq(cloud.data.Player_1.opened, 1)
		-- The next day on another server it is all there.
		local later = setup(1, cloud)
		t.eq(later.read("Rewards").owned[1], news.id)
		t.eq(later.salvage(), before + 100)
		t.eq(later.read("Rewards").cases, 0)
	end)

	t.test("only what they own goes on, and only where it belongs", function()
		local cloud = newCloud()
		cloud.data.Player_1 = { v = 1, salvage = 500, skins = { Nightjar = true, VehicleTan = true }, worn = { Rifle = "Nightjar" }, won = 2, opened = 2 }
		local s = setup(1, cloud)
		local player = s.crew[1]
		t.eq(player:GetAttribute("SkinRifle"), "Nightjar")
		t.eq(player:GetAttribute("DriveTier"), 3)
		s.ask(player, "Wear", "Sidearm", "LastWord")
		t.eq(player:GetAttribute("SkinSidearm"), nil, "not theirs")
		s.ask(player, "Wear", "Sidearm", "Nightjar")
		t.eq(player:GetAttribute("SkinSidearm"), nil, "a rifle's")
		s.ask(player, "Wear", "Hat", "VehicleTan")
		s.ask(player, "Wear", 5, {})
		s.ask(player, "Wear")
		s.ask(player, { 1 })
		s.ask(player, "Wear", "Vehicle", "VehicleTan")
		t.eq(player:GetAttribute("SkinVehicle"), "VehicleTan")
		s.ask(player, "Wear", "Rifle", "")
		t.eq(player:GetAttribute("SkinRifle"), nil)
		s.world.run(61)
		t.eq(cloud.data.Player_1.worn.Rifle, "")
		t.eq(cloud.data.Player_1.salvage, 500)
	end)

	t.test("a skin for one vehicle goes on that one, and an old one still goes on all", function()
		local cloud = newCloud()
		cloud.data.Player_1 = { v = 1, salvage = 500, skins = { PackerEmber = true, VehicleTan = true }, worn = { Vehicle = "VehicleTan" }, won = 2, opened = 2 }
		local s = setup(1, cloud)
		local player = s.crew[1]
		local owned = s.read("Rewards").owned
		for _, id in { "PackerEmber", "VehicleTan", "PackerTan", "BanditTan", "RoadsterTan" } do
			t.ok(table.find(owned, id), id)
		end
		t.ok(not table.find(owned, "BanditEmber"))
		t.eq(player:GetAttribute("SkinPacker"), "PackerTan", "as they left it before the update")
		t.eq(player:GetAttribute("SkinVehicle"), "VehicleTan")
		s.ask(player, "Wear", "Bandit", "PackerEmber")
		t.eq(player:GetAttribute("SkinBandit"), "BanditTan", "a Packer's")
		s.ask(player, "Wear", "Bandit", "BanditEmber")
		t.eq(player:GetAttribute("SkinBandit"), "BanditTan", "not theirs")
		s.ask(player, "Wear", "Packer", "PackerEmber")
		t.eq(player:GetAttribute("SkinPacker"), "PackerEmber")
		t.eq(player:GetAttribute("SkinBandit"), "BanditTan", "and nothing else changes")
		s.ask(player, "Wear", "Packer", "")
		t.eq(player:GetAttribute("SkinPacker"), nil)
		s.world.run(61)
		t.eq(cloud.data.Player_1.skins.VehicleTan, true, "nothing is taken out of a save")
		t.eq(cloud.data.Player_1.v, 1, "so the servers before this one can still read it")
	end)

	t.test("with everything they can have, a case is salvage, and is gone like any other", function()
		local cloud = newCloud()
		local Skins = Pretend.new(".").load("src/shared/Skins")
		local all = {}
		for _, skin in Skins.LIST do
			all[skin.id] = true
		end
		cloud.data.Player_1 = { v = 1, salvage = 500, skins = all, worn = {}, won = 1, opened = 0 }
		local s = setup(1, cloud)
		local before = s.salvage()
		s.ask(s.crew[1], "Open")
		local news = s.read("CaseNews")
		t.eq(news.id, "")
		t.ok(news.salvage > 0 and table.find(Skins.RARITIES, news.rarity))
		t.eq(s.salvage(), before + news.salvage)
		t.eq(s.read("Rewards").cases, 0)
	end)

	t.test("two servers add up, and neither wipes the other", function()
		local cloud = newCloud()
		local a, b = setup(1, cloud), setup(1, cloud)
		a.day(0, false)
		b.day(0, true)
		a.world.run(61)
		b.world.run(61)
		t.eq(cloud.data.Player_1.salvage, 60 + 85)
		a.day(0, false)
		a.world.run(61)
		t.eq(a.salvage(), 155, "and it has read what the other one did")
	end)

	t.test("a save from a newer version is left alone", function()
		local cloud = newCloud()
		cloud.data.Player_1 = { v = 99, salvage = 7000, pets = 3 }
		local s = setup(1, cloud)
		s.day(0, false)
		s.world.run(200)
		t.eq(cloud.data.Player_1.salvage, 7000)
		t.eq(cloud.data.Player_1.pets, 3)
		t.eq(cloud.writes, 0)
		t.eq(s.crew[1]:GetAttribute("DriveTier"), nil, "so nothing is shut for them")
	end)

	t.test("a store that is down loses nothing", function()
		local cloud = newCloud()
		cloud.data.Player_1 = { v = 1, salvage = 200 }
		cloud.isDown = true
		local s = setup(1, cloud)
		s.day(0, false)
		t.eq(s.crew[1]:GetAttribute("DriveTier"), nil)
		cloud.isDown = false
		s.world.run(200)
		t.eq(s.crew[1]:GetAttribute("DriveTier"), 2)
		t.eq(cloud.data.Player_1.salvage, 210, "without the fifty of the date, which nobody could look up")
	end)

	t.test("what is broken in a save does no harm", function()
		local world = Pretend.new(".")
		world.services.DataStoreService = newCloud().service
		local Store = world.load("src/server/RewardStore")
		local save = Store.clean({ v = 1, salvage = -5, tier = "x", won = 0 / 0, skins = { [1] = true, A = 1, B = true }, worn = "no", orders = 4 })
		t.eq(save.salvage, 0)
		t.eq(save.tier, 0)
		t.eq(save.won, 0)
		t.eq(save.skins.A, nil)
		t.eq(save.skins.B, true)
		t.eq(Store.clean("text"), nil)
		t.eq(Store.clean(nil).salvage, 0)
	end)

	t.test("whoever takes the wheel brings their paint", function()
		local s = setup(2)
		local car = s.world.new("Model", "Bandit")
		local seat = s.world.new("VehicleSeat", "DriverSeat")
		seat.Parent = car
		s.world.tag(car, "TownCar")
		car:SetAttribute("Kind", "Bandit")
		s.crew[1]:SetAttribute("SkinBandit", "BanditCobalt")
		s.crew[1]:SetAttribute("SkinPacker", "PackerEmber")
		seat.Occupant = s.crew[1].Character.Humanoid
		t.eq(car:GetAttribute("Paint"), "BanditCobalt")
		seat.Occupant = nil
		t.eq(car:GetAttribute("Paint"), "BanditCobalt", "it stands there as they left it")
		seat.Occupant = s.crew[2].Character.Humanoid
		t.eq(car:GetAttribute("Paint"), nil)
		-- One that no salvage opens has the old skins only.
		car:SetAttribute("Kind", "Truck")
		s.crew[1]:SetAttribute("SkinVehicle", "VehicleTan")
		seat.Occupant = nil
		seat.Occupant = s.crew[1].Character.Humanoid
		t.eq(car:GetAttribute("Paint"), "VehicleTan")
	end)

	t.test("a legendary gun hits a twentieth harder, and a turret does not", function()
		local world = Pretend.new(".")
		local Legendary = world.load("src/server/Legendary")
		local GUNS = world.load("src/shared/Gunplay").GUNS
		local player = world.addPlayer("P1", 1)
		t.eq(Legendary.hit(player, GUNS.Rifle, 1.15, true), 1.15)
		player:SetAttribute("SkinRifle", "RifleTan")
		t.eq(Legendary.hit(player, GUNS.Rifle, 1.15, true), 1.15, "paint is only paint")
		player:SetAttribute("SkinRifle", "Halberd")
		t.ok(math.abs(Legendary.hit(player, GUNS.Rifle, 1.15, true) - 1.2075) < 1e-9)
		player:SetAttribute("SkinRifle", "Reentry")
		t.eq(Legendary.hit(player, GUNS.Rifle, 1.15, true), 1.15, "nor does an epic one")
		player:SetAttribute("SkinRifle", "Nightjar")
		t.eq(Legendary.hit(player, GUNS.Rifle, 1.15, true), 1.15, "nor one that is epic since Jan 1")
		t.eq(Legendary.hit(player, GUNS.Sidearm, 1, true), 1, "only that gun")
		player:SetAttribute("SkinSidearm", "Vesper")
		t.eq(Legendary.hit(player, world.load("src/shared/TurretRules").GUN or { kind = "Sidearm" }, 3, true), 3)
	end)

	t.test("a whole won game on the whole server: paid, a case, and the screens know", function()
		local s = Server(2)
		local days, isDay, isNight = 0, false, false
		local done = s.until_(1500, function()
			local state = s.round:GetAttribute("State")
			if state == "Assault" and not isDay then
				isDay = true
				days += 1
				s.services.Workspace:SetAttribute("HuntSkip", if days == 1 then "Lose" else "Win")
			elseif state ~= "Assault" then
				isDay = false
			end
			if state == "Launch" and not isNight then
				isNight = true
				s.services.Workspace:SetAttribute("HuntSkip", "Copy")
			end
			return (s.round:GetAttribute("GameEnd") or "") ~= ""
		end)
		t.ok(done)
		s.run(2)
		for _, player in s.crew do
			local own = serde.decode("json", player:GetAttribute("Rewards"))
			t.eq(own.cases, 1)
			local Store = s.world.load("src/server/RewardStore")
			local all = Store.total(Store.get(player.UserId)).salvage
			-- One lost, three held, the last night, the game, the first of the date, and both are new.
			local least = 10 + 3 * 35 + 30 + 100 + 50
			t.ok(all >= least and all <= least + 4 * 15 + 9 * 12 + 45, `{all}, at least {least}`)
			t.ok(player:GetAttribute("DriveTier") >= 2)
		end
	end)

	t.test("the wheel of a locked one stays shut, the seat beside it does not", function()
		local s = Server(3)
		local Workspace = s.services.Workspace
		local function find(name)
			for _, item in Workspace:GetDescendants() do
				if item.Name == name then
					return item
				end
			end
		end
		local function sits(player)
			local seat = player.Character.Humanoid.SeatPart
			return if seat then seat.Name else nil
		end
		local function up(player)
			local seat = player.Character.Humanoid.SeatPart
			if seat then
				seat.Occupant = nil
				player.Character.Humanoid.SeatPart = nil
			end
			s.run(1)
		end
		local wayIn = find("WayIn")
		t.ok(wayIn, "the roadster stands there")
		for _, player in s.crew do
			player:SetAttribute("DriveTier", 1)
			player.Character.Parent = Workspace
		end
		wayIn.Drive.Triggered:Fire(s.crew[1])
		s.run(1)
		t.eq(sits(s.crew[1]), "PassengerSeat", "it takes them along")
		wayIn.Ride.Triggered:Fire(s.crew[2])
		s.run(1)
		t.eq(sits(s.crew[2]), nil, "and nobody slips behind the wheel because the other seat is taken")
		s.crew[3]:SetAttribute("DriveTier", 11)
		wayIn.Drive.Triggered:Fire(s.crew[3])
		s.run(1)
		t.eq(sits(s.crew[3]), "DriverSeat")
		up(s.crew[1])
		up(s.crew[3])

		-- One of Truck.luau's. Its kinds here are older than the order, so the order is told.
		local Salvage = s.world.load("src/shared/Salvage")
		local asked = {}
		Salvage.mayDrive = function(tier, kind)
			table.insert(asked, `{kind} {tier}`)
			return tier > 1
		end
		local handle = find("DoorLHandle")
		local door = handle:FindFirstChildOfClass("ProximityPrompt")
		local function near(player)
			player.Character:PivotTo(roblox.CFrame.new(handle.Position))
			player.Character.HumanoidRootPart.Position = handle.Position
		end
		near(s.crew[1])
		door.Triggered:Fire(s.crew[1])
		s.run(3)
		t.eq(sits(s.crew[1]), nil)
		t.eq(#asked, 1)
		s.crew[1]:SetAttribute("DriveTier", 2)
		near(s.crew[1])
		door.Triggered:Fire(s.crew[1])
		s.run(3)
		t.eq(sits(s.crew[1]), "DriverSeat")
	end)
end
