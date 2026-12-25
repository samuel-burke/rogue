--!nocheck
-- The strike server itself, with two pretend players, in a pretend Roblox
-- (support/roblox.luau): the two-player games from start to end, who may do
-- what, and the scars a system keeps.

local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Radar = require("../src/shared/Cyber/RadarPuzzle")

local function setup(count: number)
	local world = Pretend.new(".")
	world.stubs["src/server/Ranks"] = { cleared = function() end }
	world.stubs["src/server/Upgrades"] = {
		has = function()
			return false
		end,
	}
	world.stubs["src/server/WaterRoom"] = { CONSOLE = roblox.CFrame.new(-60, 0, 20) }
	local crew = {}
	for index = 1, count do
		crew[index] = world.addPlayer("P" .. index, index)
	end
	local round = world.new("Folder", "Round")
	round:SetAttribute("Wins", 1)
	round:SetAttribute("Losses", 0)
	local room = world.new("Model", "CommandRoom")
	local Crisis = world.load("src/server/Crisis")
	Crisis.build(room, round)
	local s = { world = world, round = round, crew = crew, Crisis = Crisis, failed = {}, cleared = {}, dropped = {}, retaken = {} }
	function s.read(name)
		return serde.decode("json", round:GetAttribute(name))
	end
	-- One alarm, with plenty of time.
	function s.strike(site, kind, level, seconds)
		local id = Crisis.strikeAt(site, kind, level or 3, seconds or 60, 0.5)
		for _, item in Crisis.peek() do
			if item.id == id then
				return item
			end
		end
		return nil
	end
	function s.start(held)
		Crisis.start({
			onFail = function(kind, site)
				table.insert(s.failed, { kind = kind, site = site })
			end,
			onClear = function(kind, players, site, left)
				table.insert(s.cleared, { kind = kind, players = players, site = site, left = left })
			end,
			onDrop = function(site)
				table.insert(s.dropped, site)
			end,
			onRetake = function(site, player)
				table.insert(s.retaken, { site = site, player = player })
			end,
		}, held)
	end
	function s.run(seconds)
		for _ = 1, math.ceil(seconds / 0.1) do
			world.run(0.1, 0.1)
			Crisis.step()
		end
	end
	function s.ask(player, action, id, extra)
		round.RequestCrisis.OnServerEvent:Fire(player, action, id, extra)
	end
	function s.goTo(player, site)
		local marker = room.Consoles:FindFirstChild(site)
		player.Character.HumanoidRootPart.Position = marker.Position + roblox.Vector3.new(0, 0, 2)
	end
	function s.duo(item)
		local text = room.Consoles:FindFirstChild(item.site.name):GetAttribute("Duo")
		return if text then serde.decode("json", text) else nil
	end
	-- Both players walk to their ends and open the panel.
	function s.man(item)
		s.goTo(crew[1], item.site.name)
		s.ask(crew[1], "Open", item.id)
		if crew[2] and item.partner then
			s.goTo(crew[2], item.partner.name)
			s.ask(crew[2], "Open", item.id)
		end
		s.run(0.3)
	end
	s.start()
	return s
end

local function gateLinks(game): { number }
	local list = {}
	for index, link in game.net.links do
		if link.gap == game.net.gate then
			table.insert(list, index)
		end
	end
	return list
end

return function(t)
	t.test("Hidden drones for two: lock, fire, all down, both thanked", function()
		local s = setup(2)
		local item = s.strike("AVIATION", "RadarTwo", 3)
		t.eq(item.kind, "RadarTwo")
		t.eq(item.site.name, "AVIATION", "at the radar")
		t.ok(item.partner, "a second console")
		s.man(item)
		t.eq(s.duo(item).manned[1], true, "spotter in")
		t.eq(s.duo(item).manned[2], true, "gunner in")
		for turn = 1, 12 do
			local index = (turn - 1) % #item.duo.puzzle.flights + 1
			if s.Crisis.count() > 0 and Radar.isGhost(item.duo.puzzle, index) and not item.duo.down[index] then
				-- The wrong way round does nothing.
				s.ask(s.crew[2], "Lock", item.id, index)
				t.eq(s.duo(item).lock, 0, "the gunner cannot lock")
				s.ask(s.crew[1], "Lock", item.id, index)
				t.eq(s.duo(item).lock, index, "locked")
				s.ask(s.crew[2], "Fire", item.id, index)
				t.eq(#s.duo(item).shots, 1, "in the air")
				s.run(4)
			end
		end
		t.eq(s.Crisis.count(), 0, "over")
		t.eq(#s.cleared, 1)
		t.eq(#s.cleared[1].players, 2, "both thanked")
		t.eq(s.cleared[1].site, "AVIATION")
		t.ok(s.cleared[1].left > 0 and s.cleared[1].left < 1, "the share of its time that was left")
		t.eq(s.round:GetAttribute("Owned"), "[]")
	end)

	t.test("shooting at a real plane takes time off the clock", function()
		local s = setup(2)
		local item = s.strike("AVIATION", "RadarTwo", 3)
		s.man(item)
		local before = item.endsAt
		for index in item.duo.puzzle.flights do
			if not Radar.isGhost(item.duo.puzzle, index) then
				s.ask(s.crew[1], "Lock", item.id, index)
				s.ask(s.crew[2], "Fire", item.id, index)
				break
			end
		end
		s.run(2)
		t.eq(s.duo(item).news.kind, "Mayday")
		t.ok(math.abs(before - item.endsAt - 8) < 0.01, `took {before - item.endsAt}`)
		t.eq(s.read("Crises")[1].endsAt, item.endsAt, "told to the panels")
	end)

	t.test("nobody can say they won a two-player game, or play it from afar", function()
		local s = setup(2)
		local item = s.strike("AVIATION", "RadarTwo", 1)
		s.man(item)
		s.run(5)
		s.ask(s.crew[1], "Win", item.id)
		s.ask(s.crew[1], "Slip", item.id)
		t.ok(s.Crisis.isLive(item.id), "a claim won it")
		s.crew[1].Character.HumanoidRootPart.Position = roblox.Vector3.new(500, 0, 0)
		s.ask(s.crew[1], "Lock", item.id, 1)
		t.eq(s.duo(item).lock, 0)
	end)

	t.test("lost, AVIATION falls, and one player can take it back, scarred", function()
		local s = setup(2)
		local item = s.strike("AVIATION", "RadarTwo", 3)
		s.run(70)
		t.eq(s.failed[1].kind, "RadarTwo")
		t.eq(s.failed[1].site, "AVIATION")
		t.eq(s.read("Owned")[1], "AVIATION")
		local back = s.Crisis.peek()[1]
		t.eq(back.kind, "Radar", "the one-player game")
		t.ok(back.isRetake and not back.partner, "alone")
		t.eq(next(s.read("Scarred")), nil, "not scarred while EON has it")
		s.goTo(s.crew[1], "AVIATION")
		s.ask(s.crew[1], "Open", back.id)
		s.run(3)
		s.ask(s.crew[1], "Win", back.id)
		t.eq(s.round:GetAttribute("Owned"), "[]")
		t.eq(s.read("Scarred")[1], "AVIATION", "scarred")
		t.eq(s.retaken[1].site, "AVIATION")
		t.eq(s.retaken[1].player, s.crew[1])
		t.eq(#s.cleared, 0, "a system won back is no beaten alarm")
		t.ok(item.id ~= back.id)
	end)

	t.test("Worm for two: both cut the same gap", function()
		local s = setup(2)
		local item = s.strike("RELAY", "IsolateTwo", 5)
		t.ok(item.partner, "a second console")
		s.man(item)
		local gate = gateLinks(item.duo)
		t.eq(#gate, 2)
		s.ask(s.crew[1], "Link", item.id, gate[2]) -- the other half's: refused
		t.eq(#s.duo(item).cut, 0)
		s.ask(s.crew[1], "Link", item.id, gate[1])
		t.eq(#s.duo(item).cut, 1)
		t.ok(s.Crisis.isLive(item.id))
		s.ask(s.crew[2], "Link", item.id, gate[2])
		t.ok(not s.Crisis.isLive(item.id), "contained")
		t.eq(#s.cleared[1].players, 2)
	end)

	t.test("Worm for two: a breach costs time and starts over", function()
		local s = setup(2)
		local item = s.strike("RELAY", "IsolateTwo", 3)
		item.endsAt += 100
		local before = item.endsAt
		s.man(item)
		local waited = 0
		while s.duo(item).breaches == 0 and waited < 60 do
			s.run(0.5)
			waited += 0.5
		end
		t.eq(s.duo(item).breaches, 1)
		t.ok(math.abs(before - item.endsAt - 7) < 0.01, `took {before - item.endsAt}`)
		t.eq(#s.duo(item).infected, 1)
	end)

	t.test("the partner leaves: the one who stays can finish it", function()
		local s = setup(2)
		local item = s.strike("RELAY", "IsolateTwo", 5)
		s.man(item)
		s.ask(s.crew[2], "Close", item.id)
		s.run(0.3)
		t.eq(s.duo(item).manned[2], false)
		for _, index in gateLinks(item.duo) do
			s.ask(s.crew[1], "Link", item.id, index)
		end
		t.ok(not s.Crisis.isLive(item.id))
	end)

	t.test("the pressure at WATER takes two, and one can win it back", function()
		local s = setup(2)
		local item = s.strike("WATER", "ValvesTwo", 3)
		t.eq(item.site.name, "WATER")
		t.ok(item.partner)
		s.man(item)
		s.ask(s.crew[1], "Wind", item.id, 0.1)
		s.run(0.3)
		t.ok(s.duo(item).wheels[1].turned ~= 0, "nothing turned")
		s.Crisis.stop()
		s.start()
		-- Lost, it is EON's, and one player takes it back with the game for one.
		s.strike("WATER", "ValvesTwo", 3)
		s.run(70)
		t.eq(s.read("Owned")[1], "WATER")
		t.eq(s.Crisis.peek()[1].kind, "Valves")
	end)

	t.test("one for two is not sent where there is no second console, or to a busy one", function()
		local s = setup(2)
		t.ok(s.strike("POWER", "Breakers"))
		t.eq(s.strike("POWER", "Breakers"), nil, "one at a time")
		for _, name in { "WATER", "FOOD", "AVIATION", "SILOS", "FUSES", "COOLANT", "AIR", "RELAY", "DOORS" } do
			t.ok(s.strike(name, "Firewall"), name)
		end
		s.Crisis.stop()
		s.start()
		local item = s.strike("SILOS", "Keys")
		t.eq(s.strike(item.partner.name, "Firewall"), nil, "the second key's console is taken")
	end)

	t.test("two keys: held together, and dropped when one of the two leaves the game", function()
		local s = setup(2)
		local item = s.strike("SILOS", "Keys")
		s.man(item)
		for _ = 1, 16 do
			s.ask(s.crew[1], "Hold", item.id)
			s.ask(s.crew[2], "Hold", item.id)
			s.run(0.2)
		end
		t.ok(not s.Crisis.isLive(item.id), "turned")
		t.eq(s.cleared[1].kind, "Keys")
		item = s.strike("SILOS", "Keys")
		local Players = s.world.services.Players
		local both = Players.GetPlayers
		Players.GetPlayers = function()
			return { s.crew[1] }
		end
		s.run(0.3)
		Players.GetPlayers = both
		t.ok(not s.Crisis.isLive(item.id))
		t.eq(s.dropped[1], "SILOS")
		t.eq(#s.failed, 0, "nobody is blamed")
	end)

	t.test("what EON has already is there from the start of the day", function()
		local s = setup(2)
		s.Crisis.stop()
		s.start({ "WATER", "SILOS" })
		t.eq(s.round:GetAttribute("Owned"), '["SILOS","WATER"]')
		t.eq(s.Crisis.count(), 0, "not alarms")
		t.eq(#s.Crisis.peek(), 2)
		s.run(300)
		t.eq(#s.failed, 0, "they wait")
	end)

	t.test("a slip costs time, and a pause gives it back", function()
		local s = setup(1)
		local item = s.strike("POWER", "Breakers")
		s.goTo(s.crew[1], "POWER")
		s.ask(s.crew[1], "Open", item.id)
		s.run(0.5)
		local before = item.endsAt
		s.ask(s.crew[1], "Slip", item.id)
		s.ask(s.crew[1], "Slip", item.id)
		t.ok(math.abs(before - item.endsAt - 2) < 0.01, "once, however often it is said")
		s.Crisis.stall(5)
		t.ok(math.abs(item.endsAt - before - 3) < 0.01)
		s.ask(s.crew[1], "Win", item.id)
		t.ok(s.Crisis.isLive(item.id), "nobody is that fast")
		s.run(1)
		s.ask(s.crew[1], "Win", item.id)
		t.ok(s.Crisis.wasCleared(item.id))
	end)

	t.test("a callout reaches the partner: only words from the list, not too fast, gone with the strike", function()
		local s = setup(2)
		local item = s.strike("AVIATION", "RadarTwo", 1)
		local marker = s.world.services.HttpService and item.site.part
		s.ask(s.crew[1], "Call", item.id, "FIRE")
		t.eq(marker:GetAttribute("Call1"), nil, "before opening the panel")
		s.man(item)
		s.ask(s.crew[1], "Call", item.id, "FIRE")
		local said = serde.decode("json", marker:GetAttribute("Call1"))
		t.eq(said.word, "FIRE")
		t.eq(said.id, item.id)
		s.ask(s.crew[1], "Call", item.id, "WAIT")
		t.eq(serde.decode("json", marker:GetAttribute("Call1")).word, "FIRE", "too fast")
		s.run(1)
		for _, bad in { 0, 3, "FIRE", "hello", "", {} } do
			s.ask(s.crew[2], "Call", item.id, bad)
		end
		t.eq(marker:GetAttribute("Call2"), nil, "something that is not a word")
		s.ask(s.crew[2], "Call", item.id, "LOCK ONE")
		t.eq(serde.decode("json", marker:GetAttribute("Call2")).word, "LOCK ONE")
		s.Crisis.stop()
		t.eq(marker:GetAttribute("Call1"), nil)
		-- A game for one has nobody to call.
		s.start()
		local one = s.strike("POWER", "Breakers", 1)
		s.goTo(s.crew[1], one.site.name)
		s.ask(s.crew[1], "Open", one.id)
		s.run(1)
		s.ask(s.crew[1], "Call", one.id, "FIRE")
		t.eq(one.site.part:GetAttribute("Call1"), nil)
	end)

	t.test("a dead player works nothing, and nobody waits for them", function()
		local s = setup(2)
		local item = s.strike("AVIATION", "RadarTwo", 3)
		s.man(item)
		local ghost
		for index in item.duo.puzzle.flights do
			ghost = if Radar.isGhost(item.duo.puzzle, index) then index else ghost
		end
		-- The body stays right there at the console, and no word comes from it.
		s.crew[1].Character.Humanoid.Health = 0
		s.run(0.3)
		t.eq(s.duo(item).manned[1], false, "a body on the floor is at the radar")
		t.eq(s.duo(item).manned[2], true)
		s.ask(s.crew[1], "Lock", item.id, ghost)
		t.eq(s.duo(item).lock, 0, "it locked one")
		s.ask(s.crew[1], "Open", item.id)
		s.run(0.6)
		t.eq(#s.read("Crises")[1].users, 1, "still on the list")
		-- Back on their feet, they can take it up again.
		s.crew[1].Character.Humanoid.Health = 100
		s.run(1)
		s.ask(s.crew[1], "Open", item.id)
		s.run(0.3)
		t.eq(s.duo(item).manned[1], true)

		-- The same for the older games for two: a dead hand turns no key.
		s.Crisis.stop()
		s.start()
		local keys = s.strike("SILOS", "Keys", 3)
		s.man(keys)
		s.crew[2].Character.Humanoid.Health = 0
		s.ask(s.crew[2], "Hold", keys.id)
		t.eq(keys.held[keys.partner.name], nil, "a dead hand held a key")
	end)

	t.test("the second console asks for a partner only when there can be one", function()
		local s = setup(2)
		local item = s.strike("AVIATION", "RadarTwo", 3)
		s.run(0.2)
		t.eq(item.partner.prompt.ActionText, "Man the launcher")
		s.crew[2].Character.Humanoid.Health = 0
		s.run(0.2)
		t.eq(item.partner.prompt.ActionText, item.site.prompt.ActionText, "alone, both ends are the same")
		s.crew[2].Character.Humanoid.Health = 100
		s.run(0.2)
		t.eq(item.partner.prompt.ActionText, "Man the launcher")
	end)
end
