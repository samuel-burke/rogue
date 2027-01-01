--!nocheck
-- How EON hides and what gives it away (src/shared/Tricks.luau): the rules, what it looks
-- like out there (src/server/TrickSites.luau), and the whole trip, alone and with three, to
-- every small place there is.

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local newRandom = require("./support/random")
local Strike = require("./support/strike")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(t)
	local plain = Pretend.new(".")
	local Tricks = plain.load("src/shared/Tricks")
	local Search = plain.load("src/shared/Search")
	local HuntDay = plain.load("src/shared/HuntDay")
	local index = {}
	for at, site in Search.SITES do
		index[site.name] = at
	end
	local function all()
		local list = {}
		for at in Search.SITES do
			table.insert(list, at)
		end
		return list
	end

	-- THE RULES --------------------------------------------------------------------------

	t.test("every small place has one its mast can stand at, and something beside it", function()
		for at, site in Search.SITES do
			t.ok(Tricks.SEEN[Tricks.beside(at)], site.name)
			if site.small then
				t.ok(#Tricks.pairsOf(at) >= 1, `{site.name} has nowhere for its mast`)
			end
		end
		for _, pair in Tricks.PAIRS do
			t.ok(index[pair[1]] and index[pair[2]], `{pair[1]} {pair[2]}`)
		end
	end)

	t.test("each way to hide has its turn before one comes back, and only where it can be", function()
		for seed = 1, 30 do
			local random, been = newRandom(seed * 17), {}
			local count = {}
			for _ = 1, 8 do
				local trick = Tricks.hide(random, been, index.LOOKOUT, all())
				count[trick.name] = (count[trick.name] or 0) + 1
				if trick.name == "Plain" or trick.name == "Dark" then
					t.eq(trick.other, nil)
				else
					t.ok(trick.other ~= index.LOOKOUT and Search.SITES[trick.other].small, trick.name)
				end
				if trick.name == "FarMast" then
					t.ok(trick.seconds >= 10 and trick.seconds <= 26, `{trick.seconds} seconds`)
				end
			end
			for _, name in Tricks.NAMES do
				t.eq(count[name], 2, name)
			end
		end
		t.eq(Tricks.hide(newRandom(3), {}, index.DEPOT, all()).name, "Plain", "the big ones are missions")
		for seed = 1, 20 do
			-- They know where it is: nothing to mix it up with, and no use in the dark.
			local name = Tricks.hide(newRandom(seed), {}, index.PUMPS, {}).name
			t.ok(name == "Plain" or name == "FarMast", name)
		end
	end)

	t.test("what they are told is always true, and all of it together is enough", function()
		local unsure, total, one = 0, 0, 0
		for seed = 1, 25 do
			for at, site in Search.SITES do
				local random, been, clues = newRandom(seed * 53 + at), {}, {}
				local fix = nil
				for dots = 1, 4 do
					fix = Search.tighten(random, fix, at, dots)
				end
				local function left()
					local out, against, n = Search.out(fix, nil, false), Tricks.against(clues), 0
					for other in Search.SITES do
						n += if table.find(out, other) or against[other] then 0 else 1
					end
					t.ok(not table.find(out, at) and not against[at], `{site.name} is ruled out`)
					return n
				end
				for count = 1, 3 do
					local clue = Tricks.clue(random, been, at, clues)
					t.ok(clue and Tricks.fits(clue, at), site.name)
					table.insert(clues, clue)
					if count == 1 then
						one += if left() <= 2 then 1 else 0
					end
				end
				t.eq(Tricks.clue(random, been, at, clues), nil, "three is all there is")
				unsure += if left() == 1 then 0 else 1
				total += 1
			end
		end
		t.ok(unsure / total < 0.03, `{unsure} of {total} cannot be worked out`)
		t.ok(one / total > 0.9, `{one} of {total} are down to two places or one with the first thing they hear`)
	end)

	t.test("no clue says what to do, and each is one short sentence or two", function()
		for at in Search.SITES do
			for _, kind in Tricks.KINDS do
				local clue = { kind = kind, word = if kind == "Sound" then Search.SITES[at].hear else Tricks.beside(at), from = 590, to = 680 }
				local text = Tricks.says(clue)
				t.ok(#text <= 86, `{#text}: {text}`)
				t.ok(not string.find(text, "nil"), text)
			end
		end
	end)

	t.test("for trying one in Studio it hides as it is told", function()
		Tricks.wanted, Tricks.wantsHop = "FarMast", true
		for seed = 1, 6 do
			t.eq(Tricks.hide(newRandom(seed), {}, index.SLUICE, {}).name, "FarMast")
			t.ok(Tricks.hop(newRandom(seed), {}, index.PUMPS, index.FERRY))
		end
		t.eq(Tricks.hide(newRandom(1), {}, index.PLANT, {}).name, "Plain")
		Tricks.wanted, Tricks.wantsHop = nil, false
	end)

	t.test("a new game begins with what the last one did not have", function()
		local been = Tricks.carry({ [1] = 3, [4] = 1, [101] = 1, [102] = 1, [103] = 1, [104] = 1, [111] = 1 })
		t.eq(been[1], 1)
		t.eq(been[4], 1)
		t.eq(been[101], nil, "all four have had a turn")
		t.eq(been[111], 1)
		t.eq(next(Tricks.carry(nil)), nil)
	end)

	-- A DAY --------------------------------------------------------------------------------

	local function day(number, seed, place)
		local d = HuntDay.new(newRandom(seed or 7), 2, { net = true, number = number or 2, kind = "First" })
		if place then
			HuntDay.setPlace(d, place)
		end
		HuntDay.step(d, 0.1)
		return d
	end
	local function said(d)
		local list = {}
		for _, effect in HuntDay.step(d, 0.1) do
			if effect.kind == "Say" then
				table.insert(list, effect.text)
			end
		end
		return table.concat(list, " ")
	end

	t.test("the first notch tells them one thing, and a call judged right another", function()
		local d = day(2, 11, "PUMPS")
		HuntDay.setTrace(d, 4)
		t.ok(d.isFound)
		t.eq(#d.clues, 1)
		local text = said(d)
		t.ok(string.find(text, "inside the circle") or d.isKnown, text)
		if not d.isKnown then
			HuntDay.ring(d, false)
			t.ok(HuntDay.answer(d, d.order.id, true))
			t.eq(#d.clues, 2)
			t.ok(HuntDay.view(d).clues, "the wall has them")
		end
		-- It moves: none of that holds any more.
		HuntDay.setMoving(d)
		HuntDay.step(d, 0.1)
		t.ok(#d.clues <= 1)
		for _, clue in d.clues do
			t.ok(Tricks.fits(clue, d.site))
		end
	end)

	t.test("two lit: the wrong door costs them guards, once, and is crossed out", function()
		local d = day(2, 5, "TOWN HALL")
		HuntDay.setTrace(d, 4)
		d.isKnown = false
		t.ok(Tricks.force(d.random, d.trick, d.site, "Double"))
		t.eq(HuntDay.fooled(d), false, "nobody is out")
		HuntDay.leave(d)
		local guards = HuntDay.guards(d)
		t.ok(HuntDay.fooled(d))
		t.eq(HuntDay.guards(d), guards + Tricks.WARNED_GUARDS)
		t.ok(table.find(d.out, d.trick.other))
		t.eq(HuntDay.fooled(d), false)
		t.ok(string.find(said(d), "Only lamps"))
		t.ok(not d.isKnown, "and it does not say where it is")
	end)

	t.test("it moves in one go or in two, by turns, and always ends up where the circle is", function()
		local hops, plain_ = 0, 0
		for seed = 1, 20 do
			local d = day(2, seed * 91)
			HuntDay.setTrace(d, 4)
			for _ = 1, 4 do
				local from = d.site
				HuntDay.setMoving(d)
				for _, effect in HuntDay.step(d, 0.1) do
					if effect.kind == "Moved" then
						t.eq(effect.from, from)
						t.eq(effect.to, d.site)
						if effect.via then
							hops += 1
							t.ok(effect.via ~= from and effect.via ~= d.site)
						else
							plain_ += 1
						end
					end
				end
				t.ok(not d.fix or Search.isInside(d.fix, Search.SITES[d.site]))
			end
		end
		t.ok(hops > 20 and plain_ > 20, `{hops} in two, {plain_} in one`)
	end)

	t.test("it does not only go to and fro while they are after it", function()
		for at, site in Search.SITES do
			if site.small then
				local been = { [at] = 1 }
				local next_ = Search.flee(newRandom(at), at, been)
				been[next_] = 1
				t.ok(Search.flee(newRandom(at + 50), next_, been) ~= at, `{site.name}, {Search.SITES[next_].name} and back`)
			end
		end
	end)

	t.test("the wall reads only what it knows, and puts it in few words", function()
		local world = Pretend.new(".")
		local Wall = world.load("src/client/TrickWall")
		local clues = Wall.read({ { kind = "Echo", from = 590, to = 680 }, { kind = "Echo" }, { kind = "Witness", word = "CLOCK" }, { kind = "Witness", word = "<b>" }, { kind = "Sound", word = "WATER" }, 4, { kind = "Other" } })
		t.eq(#clues, 3)
		t.eq(Wall.words(clues), "ECHO: 590 TO 680 OUT   SEEN: A CLOCK THAT HAS STOPPED   HEARD: RUNNING WATER")
		t.eq(#Wall.read("x"), 0)
		t.eq(Wall.words({}), "")
		local top, pins = world.new("Frame", "Top"), world.new("Frame", "Pins")
		local draw = Wall.new(top, pins, 0, 0, 900)
		draw(clues)
		local ring = pins:FindFirstChild("Echo")
		t.ok(ring.Visible and ring:FindFirstChildOfClass("UIStroke").Thickness > 50)
		draw(nil)
		t.ok(not ring.Visible and top:FindFirstChild("Known").Text == "")
	end)

	t.test("a radio is louder the nearer it is, and quiet far off", function()
		local Fx = Pretend.new(".").load("src/client/TrickFx")
		t.eq(Tricks.crackle(Tricks.HEARS + 1), 0)
		local last = 2
		for far = 0, Tricks.HEARS, 20 do
			local now = Tricks.crackle(far)
			t.ok(now < last)
			last = now
		end
		t.eq(Fx.volume(0), 0)
		t.ok(Fx.volume(1) <= 0.8 and not Fx.isDown(0.1, 0) and Fx.isDown(1, 0.5) and not Fx.isDown(1, 0.7))
	end)

	if not Strike.IS_WIDE then
		return
	end

	-- OUT THERE -----------------------------------------------------------------------------

	local function places(at)
		local world = Pretend.new(".")
		world.services.Workspace:SetAttribute("WideMap", true)
		world.useModels("Props")
		local Sites, Show = world.load("src/server/HideSites"), world.load("src/server/TrickSites")
		Sites.build(world.services.Workspace)
		local player = world.addPlayer("Ada", 1)
		local character = world.new("Model", "Character")
		local human = world.new("Humanoid", "Humanoid")
		human.Health = 100
		human.Parent = character
		local root = world.new("Part", "HumanoidRootPart")
		root.CFrame = CFrame.new(0, 3, 300)
		root.Parent = character
		player.Character = character
		local d = { site = index[at], isKnown = false, isFound = true, stage = "Strike", trick = Tricks.plain(), out = {}, posted = 0, crew = 1, isNet = true, effects = {}, random = newRandom(9) }
		local s = { world = world, Sites = Sites, Show = Show, d = d, player = player }
		function s.go(name, ahead)
			local site = Search.SITES[index[name]]
			root.CFrame = CFrame.new(site.x, 3, site.z + (ahead or 0))
		end
		function s.trick(name)
			d.trick = Tricks.plain()
			t.ok(Tricks.force(d.random, d.trick, d.site, name), name)
		end
		function s.look(name)
			local one = Sites.of(index[name])
			local red = 0
			for _, p in one.windows do
				red += if p.Name ~= "HideGap" and p.Material.Name == "Neon" then 1 else 0
			end
			return { red = red, smoke = one.smoke.Enabled, glow = one.glow.Enabled, one = one }
		end
		Sites.show(d.site)
		return s
	end

	t.test("two lit: the same windows at both, and only one has smoke and light under its door", function()
		local s = places("LOOKOUT")
		s.trick("Double")
		local other = Search.SITES[s.d.trick.other].name
		t.ok(not s.Show.step(s.d, 0.1))
		local real, false_ = s.look("LOOKOUT"), s.look(other)
		t.ok(real.red > 0 and false_.red > 0, `{real.red} and {false_.red} red windows`)
		t.ok(real.smoke and real.glow)
		t.ok(not false_.smoke and not false_.glow)
		-- Near enough to look, and nothing is said yet.
		s.go("LOOKOUT", 100)
		t.ok(not s.Show.step(s.d, 0.1))
		s.go(other, 100)
		t.ok(not s.Show.step(s.d, 0.1) and not s.d.trick.isSprung)
		s.go(other, 50)
		s.Show.step(s.d, 0.1)
		t.ok(s.d.trick.isSprung)
		s.Show.step(s.d, 0.1)
		t.eq(s.look(other).red, 0, "its lamps are out")
		s.go("LOOKOUT", 50)
		t.ok(s.Show.step(s.d, 0.1), "and there it is")
		s.Show.stop()
		-- It goes where the false one was: that is lit by itself now.
		s.trick("Double")
		s.Show.step(s.d, 0.1)
		s.d.site, s.d.trick = s.d.trick.other, Tricks.plain()
		s.Sites.show(s.d.site)
		s.Show.step(s.d, 0.1)
		t.ok(s.look(Search.SITES[s.d.site].name).red > 0)
	end)

	t.test("a far mast: a line from roof to mast, its own on the ground, until that one is down", function()
		local s = places("TOWN HALL")
		s.trick("FarMast")
		local other = Search.SITES[s.d.trick.other]
		s.Show.step(s.d, 0.1)
		s.world.run(1.5)
		local function lines()
			local count = 0
			for _, item in s.world.services.Workspace.HidePlaces:GetDescendants() do
				count += if item.Name == "TrickLine" then 1 else 0
			end
			return count
		end
		t.eq(lines(), 2)
		t.ok(s.Sites.of(s.d.site).mast.head.Position.Y < 8, "its own lies there")
		local head = s.Sites.of(s.d.trick.other).mast.head
		t.ok(head.Position.Y > 15)
		s.go(other.name, 60)
		t.ok(s.Show.step(s.d, 0.1), "at the mast they can tell which end is which")
		s.d.isKnown = true
		s.Sites.fell(other.small, Vector3.new(1, 0, 0))
		s.world.run(1.5)
		for _ = 1, 30 do
			s.Show.step(s.d, 0.1)
		end
		t.eq(lines(), 0, "the line goes with it")
		-- They went home without the core: it has put the mast up again.
		s.d.isKnown = false
		s.Sites.mast(other.small)
		for _ = 1, 30 do
			s.Show.step(s.d, 0.1)
		end
		t.eq(lines(), 2)
		s.Show.stop()
		t.ok(s.Sites.of(s.d.trick.other).mast.head.Material.Name ~= "Neon", "nothing stays lit behind it")
	end)

	t.test("dark: nothing is lit, the radio is louder nearer by, and then all of it comes on", function()
		local s = places("TUNNEL")
		s.trick("Dark")
		s.go("TUNNEL", 300)
		t.ok(not s.Show.step(s.d, 0.1))
		local look = s.look("TUNNEL")
		t.ok(look.red == 0 and not look.smoke and not look.glow)
		s.world.run(2)
		t.ok(not look.one.light.Enabled, "and the lamp does not blink")
		local far = s.player:GetAttribute("Crackle")
		s.go("TUNNEL", 120)
		t.ok(not s.Show.step(s.d, 0.1), "driving by is not enough")
		local near = s.player:GetAttribute("Crackle")
		t.ok(far > 0 and near > far, `{far} and {near}`)
		s.go("TUNNEL", 50)
		t.ok(s.Show.step(s.d, 0.1))
		s.d.isKnown = true
		s.Show.step(s.d, 0.1)
		look = s.look("TUNNEL")
		t.ok(look.red > 0 and look.smoke and look.glow)
		t.eq(s.player:GetAttribute("Crackle"), nil)
	end)

	-- EVERY PLACE, FROM THE GARAGE AND BACK -------------------------------------------------------

	t.test("there is a road to each of them, and between each and its far mast", function()
		local Players = require("../tools/search_players")
		for _, site in Search.SITES do
			local way = Players.route(0, 60, site.x, site.z)
			t.ok(way, `no road to the {site.name}`)
			t.ok(way.off < Search.SEE_SMALL, `{way.off} studs from the road to the {site.name}: nobody would see its lights`)
			t.ok(way.far < 1700, `{way.far} studs to the {site.name}`)
		end
		for _, pair in Tricks.PAIRS do
			local a, b = Search.SITES[index[pair[1]]], Search.SITES[index[pair[2]]]
			local way = Players.route(a.x, a.z, b.x, b.z)
			t.ok(math.abs(way.far - pair[3]) < 12, `{pair[1]} to {pair[2]}: {way.far}`)
		end
	end)

	local function trip(crew, small, far)
		local s = Strike.setup(crew, { isWide = true })
		s.known = false
		local Places = s.world.load("src/shared/HidePlaces")
		local site
		for _, one in Search.SITES do
			site = if one.small == small then one else site
		end
		s.Sortie.hunt({
			part = site.part, small = small, runs = 0, far = far,
			plugs = function() return s.plugs end,
			allowed = function() return 1 end,
			guards = function() return 1 end,
			wakes = function() return 0 end,
			chasers = function() return 1 end,
			onLeave = function() return true end,
			onPull = function(plug)
				table.insert(s.log, `pull {plug}`)
				return true
			end,
			onHome = function() table.insert(s.log, "home") end,
			onLost = function() table.insert(s.log, "lost") end,
			say = function(text) table.insert(s.said, text) end,
			isKnown = function() return s.known end,
			middle = function() return { x = site.x + 40, z = site.z } end,
			onRan = function() s.hasRun = true end,
		})
		s.world.run(0.5)
		for at = 1, math.min(crew, 2) do
			s.sit(s.players[at])
		end
		local root = s.car.model.PrimaryPart
		function s.put(x, z)
			root.CFrame = CFrame.new(x, 3, z)
			for _, player in s.seated do
				player.Character:PivotTo(root.CFrame)
			end
			s.world.run(0.2)
		end
		-- At the machine of a place, or from both sides of its mast at once.
		function s.near(at, ahead)
			local place = Places.LIST[at]
			s.put(Places.spot(place.x, place.z, place.degrees, 0, ahead))
		end
		function s.ram(at)
			local mast = Places.LIST[at].mast
			s.put(mast.x + 12, mast.z)
			root.AssemblyLinearVelocity = Vector3.new(-60, 0, 0)
			s.put(mast.x - 12, mast.z)
			root.AssemblyLinearVelocity = Vector3.zero
		end
		-- The guards, one plug, the core, and home with it.
		function s.finish()
			s.near(small, 40)
			s.world.run(3)
			for _, player in table.clone(s.seated) do
				s.leaveCar(player)
			end
			s.shootAll()
			s.world.run(1)
			s.frame = s.Rules.frame(Places.LIST[small])
			t.ok(s.pull("RADAR"), `{site.name}: no plug`)
			s.world.run(0.3)
			t.ok(s.take(), `{site.name}: no core`)
			s.loadCar()
			s.sit(s.players[1])
			root.CFrame = Strike.HOME
			s.world.run(1)
			t.ok(table.find(s.log, "home"), `{site.name}: {table.concat(s.log, ", ")}`)
			t.ok(not table.find(s.log, "lost"))
		end
		return s
	end

	-- HIDE_TOUR=1 in two halves, so they can run side by side.
	local half = process.env.HIDE_TOUR
	local List = plain.load("src/shared/HidePlaces").LIST
	for small, place in List do
		if half and small % 2 ~= tonumber(half) then
			continue
		end
		for _, crew in { 1, 3 } do
			t.test(`{place.name}, {crew} of them: there, the mast, one plug, and home`, function()
				local s = trip(crew, small)
				s.near(small, 220)
				t.ok(s.data().hasLeft and s.data().isLost)
				s.near(small, 60)
				s.known = true
				t.eq(s.data().mission.step, "Sends")
				s.ram(small)
				t.eq(s.data().mission.step, "Stuck")
				s.finish()
			end)
		end
	end

	t.test("a far mast: down with it first, and the machine has nowhere to go", function()
		local PUMPS, DATA = 2, 8
		local s = trip(1, PUMPS, { index = DATA, seconds = 15 })
		s.near(DATA, 60)
		s.known = true
		local data = s.data()
		t.eq(data.mission.step, "Waits")
		t.eq(data.mission.at, nil, "nothing points at it")
		s.ram(DATA)
		t.eq(s.data().mission.step, "Stuck")
		s.world.run(5)
		t.ok(not s.hasRun)
		s.finish()
	end)

	t.test("a far mast: at the machine first, and there is time to get over there", function()
		local PUMPS, DATA = 2, 8
		local s = trip(1, PUMPS, { index = DATA, seconds = 15 })
		s.near(PUMPS, 60)
		s.known = true
		t.eq(s.data().mission.step, "Sends")
		t.ok(s.data().mission.n >= 18, `{s.data().mission.n} seconds`)
		s.ram(PUMPS)
		t.eq(s.data().mission.step, "Sends", "its own mast is not what it uses")
		s.world.run(8)
		s.ram(DATA)
		t.eq(s.data().mission.step, "Stuck")
		s.finish()
		-- And nobody goes.
		s = trip(1, PUMPS, { index = DATA, seconds = 15 })
		s.near(PUMPS, 60)
		s.known = true
		s.data()
		s.world.run(24, 0.1)
		t.ok(s.hasRun, "it got out")
	end)
end
