--!nocheck
-- The rules of the grind: src/shared/Salvage.luau, Skins.luau and Cases.luau.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local Pretend = require("./support/roblox")

-- A Random that is the same each time.
local function newRandom(state)
	local random = { NextNumber = function()
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end }
	function random:NextInteger(low, high)
		return low + math.floor(self.NextNumber() * (high - low + 1))
	end
	return random
end

return function(t)
	local world = Pretend.new(".")
	local Salvage = world.load("src/shared/Salvage")
	local Skins = world.load("src/shared/Skins")
	local Cases = world.load("src/shared/Cases")

	t.test("everybody has the default one, those with a gun come late and the Roadster last", function()
		local order = Salvage.ORDER
		t.eq(#order, 11)
		t.eq(order[1].kind, Salvage.DEFAULT)
		t.eq(order[1].cost, 0)
		t.eq(order[#order].kind, "Roadster")
		for index, step in order do
			t.ok(index == 1 or step.cost > order[index - 1].cost, `{step.kind} costs more than the one before`)
			t.ok(not step.gun or index >= 8, `{step.kind} is near the end`)
		end
		-- One line changes the default, whatever it is changed to.
		for _, step in order do
			local other = Salvage.arrange(step.kind)
			t.eq(other[1].kind, step.kind)
			t.eq(other[1].cost, 0)
			t.eq(#other, #order)
			for index = 2, #other do
				t.ok(other[index].cost > 0)
			end
		end
	end)

	t.test("salvage fills the next one and runs on into the one after", function()
		local function at(earned, best)
			local s = Salvage.standing(earned, best)
			return `{s.tier} {if s.next then s.next.kind else "-"} {s.got}/{s.need}`
		end
		t.eq(at(0), "1 Bandit 0/150")
		t.eq(at(149), "1 Bandit 149/150")
		t.eq(at(150), "2 Drover 0/300")
		t.eq(at(460), "3 Outrider 10/450")
		t.eq(at(11999), "10 Roadster 2999/3000")
		t.eq(at(12000), "11 - 0/0")
		t.eq(at(99999), "11 - 0/0")
		t.eq(at(0, 4), "4 Unit07 0/650", "a change of the costs takes nothing away")
		t.eq(at(460, 2), "3 Outrider 10/450")
	end)

	t.test("who may take a wheel", function()
		t.ok(Salvage.mayDrive(1, "Packer"))
		t.ok(not Salvage.mayDrive(1, "Bandit"))
		t.ok(Salvage.mayDrive(2, "Bandit"))
		t.ok(not Salvage.mayDrive(10, "Roadster"))
		t.ok(Salvage.mayDrive(11, "Roadster"))
		for _, kind in { "Truck", "Interceptor", "Scout", "Carrier", "Warden" } do
			t.ok(Salvage.mayDrive(1, kind), `{kind} is for everybody, as it always was`)
		end
		t.ok(Salvage.mayDrive(nil, "Roadster"), "without the save nothing is shut")
	end)

	t.test("what was done counts, but one thing all day long does not pay", function()
		t.eq(Salvage.work({}), 0)
		t.eq(Salvage.work({ Swat = 4, Alarm = 2 }), 8)
		t.eq(Salvage.work({ Swat = 500 }), Salvage.WORK_MOST)
		t.eq(Salvage.work({ Dancing = 9 }), 0)
		t.eq(Salvage.withFriend(10, true), 12)
		t.eq(Salvage.withFriend(10, false), 10)
	end)

	t.test("the first one comes within an evening, all of them take weeks", function()
		local pay = Salvage.PAY
		local lostDay = pay.day + pay.plug + 12
		local lostGame = 2 * lostDay
		local evening = 2 * lostGame + pay.today + 2 * pay.order
		t.ok(evening >= Salvage.ORDER[2].cost, `{evening}`)
		local all = 0
		for _, step in Salvage.ORDER do
			all += step.cost
		end
		local evenings = all / evening
		t.ok(evenings > 35 and evenings < 75, `{evenings} evenings of two lost games`)
		local wonGame = 3 * (pay.day + pay.held + 3 * pay.plug + 12) + pay.night + pay.won
		t.ok(wonGame > 4 * lostGame, "winning is worth far more")
	end)

	t.test("every skin is whole, for one gun or one vehicle, and its name is its own", function()
		local seen, legends, per = {}, {}, {}
		for _, list in { Skins.LIST, Skins.OLD } do
			for _, skin in list do
				t.ok(not seen[skin.id], skin.id)
				seen[skin.id] = true
				t.ok(table.find(Skins.SLOTS, skin.slot))
				t.ok(Cases.ODDS[skin.rarity])
				t.eq(Skins.get(skin.id), skin)
				t.eq(skin.boost ~= nil, skin.rarity == "Legendary", "only a legendary hits harder")
				if skin.rarity == "Legendary" then
					legends[skin.slot] = skin
					t.ok(skin.model or skin.sheet and skin.glow)
					t.ok(#skin.sounds >= 2, "two at once or three")
					t.ok(skin.boost >= 0.05 and skin.boost <= 0.1, "5 to 10 percent, as Samuel said")
				elseif skin.rarity ~= "Epic" then
					t.eq(skin.sounds, nil)
				end
			end
		end
		for _, skin in Skins.LIST do
			t.ok(skin.slot ~= "Vehicle", "none for every vehicle at once")
			if skin.rarity ~= "Epic" then
				per[skin.slot] = (per[skin.slot] or 0) + 1
			end
		end
		for _, step in Salvage.ORDER do
			t.eq(per[step.kind], per.Packer, `{step.kind} has as many as any other, but for the epic ones`)
			t.ok(not legends[step.kind])
		end
		t.ok(legends.Sidearm and legends.Rifle and legends.Shotgun)
		t.eq(Skins.get("Nothing"), nil)
		t.eq(Skins.get(nil), nil)
	end)

	t.test("the old legendaries are epic, one setting each, and nobody loses one", function()
		for _, name in { "LastWord", "Nightjar", "Thunderhead" } do
			t.eq(Skins.TO_EPIC[name], true, "the new models are in")
			t.eq(Skins.get(name).rarity, "Epic")
			t.eq(Skins.get(name).boost, nil)
			t.ok(Skins.get(name).sheet and #Skins.get(name).sounds == 2, "its look and its sound stay")
		end
		local text, changed = string.gsub(fs.readFile("src/shared/Skins.luau"), "Nightjar = true", "Nightjar = false")
		t.eq(changed, 1)
		local Moved = luau.load(text, { environment = {
			script = { Parent = { Salvage = Salvage, MoreSkins = world.load("src/shared/MoreSkins"), EpicSkins = world.load("src/shared/EpicSkins"), RealSkins = world.load("src/shared/RealSkins") } },
			require = function(module)
				return module
			end,
			Color3 = require("@lune/roblox").Color3,
		} })()
		local skin = Moved.get("Nightjar")
		t.eq(skin.rarity, "Legendary")
		t.eq(skin.boost, Skins.BOOST)
		t.eq(Moved.get("LastWord").rarity, "Epic")
		t.eq(#Moved.LIST, #Skins.LIST)
		local owned, worn = { Nightjar = true }, { Rifle = "Nightjar" }
		for _, each in { Skins, Moved } do
			t.ok(each.has(owned, each.get("Nightjar")))
			t.eq(each.on(worn, owned, "Rifle"), each.get("Nightjar"))
		end
	end)

	t.test("a twentieth more, also against what only counts whole hits", function()
		t.eq(Skins.hit(1, 0, true, 0), 1)
		t.ok(math.abs(Skins.hit(1.15, 0.05, true, 0) - 1.2075) < 1e-9)
		for _, much in { 1, 1.15, 3 } do
			local carry, sum = 0, 0
			for _ = 1, 2000 do
				local now
				now, carry = Skins.hit(much, 0.05, false, carry)
				sum += math.max(1, math.floor(now + 0.5))
			end
			local plain = 2000 * math.max(1, math.floor(much + 0.5))
			t.ok(math.abs(sum / plain - 1.05) < 0.001, `{much}: {sum / plain}`)
		end
	end)

	t.test("the odds are what they say, and add up", function()
		local sum = 0
		for _, rarity in Skins.RARITIES do
			sum += Cases.ODDS[rarity]
		end
		t.eq(sum, 100)
		t.eq(Cases.rarity(0), "Standard")
		t.eq(Cases.rarity(0.5999), "Standard")
		t.eq(Cases.rarity(0.6001), "Rare")
		t.eq(Cases.rarity(0.8699), "Rare")
		t.eq(Cases.rarity(0.8701), "Epic")
		t.eq(Cases.rarity(0.9699), "Epic")
		t.eq(Cases.rarity(0.9701), "Legendary")
		t.eq(Cases.rarity(0.99999), "Legendary")
		local count, each, random = {}, {}, newRandom(77)
		for _ = 1, 40000 do
			local result = Cases.roll(random, {}, #Salvage.ORDER)
			t.ok(result.skin and result.skin.rarity == result.rarity and result.salvage == 0)
			count[result.rarity] = (count[result.rarity] or 0) + 1
			each[result.skin.id] = true
		end
		for rarity, odds in Cases.ODDS do
			t.ok(math.abs(count[rarity] / 400 - odds) < 1, `{rarity} {count[rarity] / 400}`)
		end
		for _, skin in Skins.LIST do
			t.ok(each[skin.id], `{skin.id} can come`)
		end
	end)

	t.test("nothing comes twice, whatever they have the odds stay, and an empty one pays", function()
		local owned, random, count, all = {}, newRandom(5), {}, 0
		for _ = 1, 20000 do
			local result = Cases.roll(random, owned, #Salvage.ORDER)
			count[result.rarity] = (count[result.rarity] or 0) + 1
			if result.skin then
				t.ok(not owned[result.skin.id], `{result.skin.id} twice`)
				t.eq(result.salvage, 0)
				owned[result.skin.id] = true
				all += 1
			else
				t.eq(#Cases.pool(result.rarity, owned, #Salvage.ORDER), 0, "only when there is nothing left")
				t.eq(result.salvage, Cases.AGAIN[result.rarity])
				t.ok(result.salvage > 0)
			end
		end
		t.eq(all, #Skins.LIST, "every one of them came, once")
		for rarity, odds in Cases.ODDS do
			t.ok(math.abs(count[rarity] / 200 - odds) < 1.2, `{rarity} {count[rarity] / 200}`)
		end
	end)

	t.test("only for vehicles they may drive, and the next one brings its own", function()
		for tier, step in Salvage.ORDER do
			local slots = {}
			for _, rarity in Skins.RARITIES do
				for _, skin in Cases.pool(rarity, {}, tier) do
					slots[skin.slot] = true
				end
			end
			for index, other in Salvage.ORDER do
				t.eq(slots[other.kind] == true, index <= tier, `{other.kind} with {step.kind}`)
			end
			for _, gun in Skins.GUNS do
				t.ok(slots[gun], "guns for everybody")
			end
		end
	end)

	t.test("an old skin for every vehicle stays on every vehicle, and none of those comes again", function()
		local owned, worn = { VehicleTan = true }, { Vehicle = "VehicleTan" }
		for _, step in Salvage.ORDER do
			local skin = Skins.get(step.kind .. "Tan")
			t.ok(Skins.has(owned, skin))
			t.eq(Skins.on(worn, owned, step.kind), skin)
			t.eq(Skins.on({ Vehicle = "VehicleTan", [step.kind] = "" }, owned, step.kind), nil, "the plain one, if they want it")
		end
		for _, skin in Cases.pool("Standard", owned, #Salvage.ORDER) do
			t.ok(skin.old ~= "VehicleTan", skin.id)
		end
		t.eq(Skins.on({ Packer = "BanditTan" }, { BanditTan = true }, "Packer"), nil, "one skin, one vehicle")
		t.ok(not Skins.has({ PackerTan = true }, Skins.get("BanditTan")))
	end)

	t.test("nobody can buy any of it", function()
		for _, path in { "src/shared/Salvage", "src/shared/Skins", "src/shared/Cases", "src/server/Rewards", "src/server/RewardStore", "src/client/Rewards" } do
			local text = fs.readFile(`{path}.luau`)
			t.ok(not string.find(text, "MarketplaceService"), path)
		end
	end)
end
