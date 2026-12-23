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
	local forced = {}
	world.stubs["src/server/Hazards"] = {
		force = function(kind)
			table.insert(forced, kind)
		end,
		hurry = function()
			return 0
		end,
	}
	world.stubs["src/server/Props"] = {
		place = function()
			return false
		end,
	}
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
	local s = { world = world, round = round, crew = crew, Crisis = Crisis, forced = forced, failed = {}, cleared = {}, drained = 0 }
	function s.read(name)
		return serde.decode("json", round:GetAttribute(name))
	end
	function s.start()
		Crisis.start({
			level = 3,
			gap = 1e6,
			atOnce = 0,
			onFail = function(kind)
				table.insert(s.failed, kind)
			end,
			onClear = function(kind, player)
				table.insert(s.cleared, { kind = kind, player = player })
			end,
			onDrain = function(amount)
				s.drained += amount
			end,
			onAllTaken = function()
				s.isLost = true
			end,
		}, 1e6)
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
	t.test("Ghost flights for two: lock, fire, all down, both thanked", function()
		local s = setup(2)
		local item = s.Crisis.force("RadarTwo", 3)
		t.eq(item.kind, "RadarTwo")
		t.eq(item.site.name, "AVIATION", "at the radar")
		t.ok(item.partner, "a second console")
		s.man(item)
		t.eq(s.duo(item).manned[1], true, "spotter in")
		t.eq(s.duo(item).manned[2], true, "gunner in")
		for index in item.duo.puzzle.flights do
			if Radar.isGhost(item.duo.puzzle, index) then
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
		t.eq(#s.cleared, 2, "both thanked")
		t.eq(s.round:GetAttribute("Owned"), "[]")
	end)

	t.test("shooting at a real plane takes time off the clock", function()
		local s = setup(2)
		local item = s.Crisis.force("RadarTwo", 3)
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
		t.eq(s.duo(item).news.kind, "Abort")
		t.ok(math.abs(before - item.endsAt - 6) < 0.01, `took {before - item.endsAt}`)
		t.eq(s.read("Crises")[1].endsAt, item.endsAt, "told to the panels")
	end)

	t.test("nobody can say they won a two-player game, or play it from afar", function()
		local s = setup(2)
		local item = s.Crisis.force("RadarTwo", 1)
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
		local item = s.Crisis.force("RadarTwo", 3)
		s.run(70)
		t.eq(s.failed[1], "RadarTwo")
		t.eq(s.read("Owned")[1], "AVIATION")
		t.eq(s.forced[1], "Drones")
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
		t.ok(item.id ~= back.id)
	end)

	t.test("grounding the flights works from the two-player game", function()
		local s = setup(2)
		local item = s.Crisis.force("RadarTwo", 3)
		s.man(item)
		s.ask(s.crew[1], "Dump", item.id)
		t.eq(s.Crisis.count(), 0)
		t.ok(s.round:GetAttribute("Grounded") > s.world.clock)
		t.eq(s.round:GetAttribute("Owned"), "[]")
	end)

	t.test("Worm for two: both cut the same gap", function()
		local s = setup(2)
		local item = s.Crisis.force("IsolateTwo", 5)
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
		t.eq(#s.cleared, 2)
	end)

	t.test("Worm for two: a breach costs time and starts over", function()
		local s = setup(2)
		local item = s.Crisis.force("IsolateTwo", 3)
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
		local item = s.Crisis.force("IsolateTwo", 5)
		s.man(item)
		s.ask(s.crew[2], "Close", item.id)
		s.run(0.3)
		t.eq(s.duo(item).manned[2], false)
		for _, index in gateLinks(item.duo) do
			s.ask(s.crew[1], "Link", item.id, index)
		end
		t.ok(not s.Crisis.isLive(item.id))
	end)

	t.test("a lone player is never sent a two-player game", function()
		local s = setup(1)
		for _ = 1, 40 do
			s.Crisis.surge(3, 3, 0)
			for _, item in s.Crisis.peek() do
				t.ok(not item.partner, item.kind)
			end
			s.Crisis.stop()
			s.start()
		end
	end)

	t.test("with two players, AVIATION is a two-player game", function()
		local s = setup(2)
		local seen = {}
		for _ = 1, 80 do
			s.Crisis.surge(3, 2, 0)
			for _, item in s.Crisis.peek() do
				seen[item.kind] = (seen[item.kind] or 0) + 1
			end
			s.Crisis.stop()
			s.start()
		end
		t.ok((seen.RadarTwo or 0) > 0, "never came up")
		t.ok((seen.IsolateTwo or 0) > 0, "worm for two never came up")
	end)

	t.test("what EON holds when a round ends comes back scarred, with less time", function()
		local s = setup(2)
		s.round:SetAttribute("TakeoverStage", 3)
		local plain = s.Crisis.force("Breakers", 3).seconds
		s.Crisis.stop()
		s.start()
		s.Crisis.seize()
		local held = s.read("Owned")[1]
		s.Crisis.stop()
		t.eq(s.round:GetAttribute("Owned"), "[]")
		t.eq(s.read("Scarred")[1], held)
		-- The next round of the same game keeps it, however long that takes.
		s.start()
		s.run(300)
		t.eq(s.read("Scarred")[1], held, "forgotten")
		s.Crisis.stop()
		s.start()
		if held == "POWER" then
			t.ok(math.abs(s.Crisis.force("Breakers", 3).seconds - plain * 0.85) < 0.01, "same time")
		end
	end)

	t.test("the pressure at WATER takes two when there are two, and one when there is one", function()
		local s = setup(2)
		local item = s.Crisis.force("ValvesTwo", 3)
		t.eq(item.site.name, "WATER")
		t.ok(item.partner)
		s.man(item)
		s.ask(s.crew[1], "Wind", item.id, 0.1)
		s.run(0.3)
		t.ok(s.duo(item).wheels[1].turned > 0, "nothing turned")
		s.ask(s.crew[1], "Dump", item.id)
		t.ok(s.round:GetAttribute("Heat") > s.world.clock, "not given up")
		t.eq(s.Crisis.count(), 0)
		-- Lost, it is EON's, and one player takes it back with the old game.
		s.Crisis.force("ValvesTwo", 3)
		s.run(70)
		t.eq(s.read("Owned")[1], "WATER")
		t.eq(s.Crisis.peek()[1].kind, "Valves")
		local alone = setup(1)
		t.eq(alone.Crisis.force("ValvesTwo", 3).partner ~= nil, true, "forced in Studio, it still has a second end")
	end)

	t.test("override, code lock and ransomware for two run on the server from start to end", function()
		local s = setup(2)
		local item = s.Crisis.force("OverrideTwo", 1)
		s.man(item)
		s.run(0.6)
		local Override = require("../src/shared/Cyber/OverrideDuo")
		for round = 1, 3 do
			local side = 3 - Override.watcher(round)
			for _, key in Override.code(item.seed, 1, round) do
				s.ask(s.crew[side], "Key", item.id, key)
			end
			s.run(1.8)
		end
		t.eq(s.Crisis.count(), 0, "override")
		t.eq(#s.cleared, 2, "both thanked")

		item = s.Crisis.force("BackupTwo", 3)
		s.man(item)
		for round = 1, 2 do
			for side = 1, 2 do
				s.ask(s.crew[side], "Sign", item.id, item.duo.servers[round].answer)
			end
			s.run(1.3)
		end
		t.eq(s.Crisis.count(), 0, "ransomware")

		item = s.Crisis.force("DecryptTwo", 3)
		s.man(item)
		local before = item.endsAt
		s.ask(s.crew[1], "Stop", item.id, 301)
		t.eq(item.endsAt, before, "the partner's wheel")
		s.run(1)
		t.eq(#s.duo(item).stopped, 4)
	end)

	t.test("a callout reaches the partner: only words from the list, not too fast, gone with the strike", function()
		local s = setup(2)
		local item = s.Crisis.force("OverrideTwo", 1)
		local marker = s.world.services.HttpService and item.site.part
		s.ask(s.crew[1], "Call", item.id, "7")
		t.eq(marker:GetAttribute("Call1"), nil, "before opening the panel")
		s.man(item)
		s.ask(s.crew[1], "Call", item.id, "7")
		local said = serde.decode("json", marker:GetAttribute("Call1"))
		t.eq(said.word, "7")
		t.eq(said.id, item.id)
		s.ask(s.crew[1], "Call", item.id, "8")
		t.eq(serde.decode("json", marker:GetAttribute("Call1")).word, "7", "too fast")
		s.run(1)
		for _, bad in { 0, 3, "10", "hello", "", {} } do
			s.ask(s.crew[2], "Call", item.id, bad)
		end
		t.eq(marker:GetAttribute("Call2"), nil, "something that is not a word")
		s.ask(s.crew[2], "Call", item.id, "3")
		t.eq(serde.decode("json", marker:GetAttribute("Call2")).word, "3")
		s.Crisis.stop()
		t.eq(marker:GetAttribute("Call1"), nil)
		-- A game for one has nobody to call.
		s.start()
		local one = s.Crisis.force("Splice", 1)
		s.goTo(s.crew[1], one.site.name)
		s.ask(s.crew[1], "Open", one.id)
		s.run(1)
		s.ask(s.crew[1], "Call", one.id, "1")
		t.eq(one.site.part:GetAttribute("Call1"), nil)
	end)

	t.test("a callout that is no longer true is dropped, never swapped for another", function()
		local s = setup(2)
		local item = s.Crisis.force("DecryptTwo", 3)
		s.man(item)
		s.run(1)
		local Callouts = require("../src/shared/Callouts")
		local Decrypt = require("../src/shared/Cyber/DecryptDuo")
		local before = Callouts.words("DecryptTwo", 1, Decrypt.share(item.duo))
		local wheel = item.duo.wheels[3]
		wheel.target = wheel.target % #wheel.letters + 1
		local after = Callouts.words("DecryptTwo", 1, Decrypt.share(item.duo))
		t.ok(before[1] ~= after[1])
		s.ask(s.crew[1], "Call", item.id, before[1])
		t.eq(item.site.part:GetAttribute("Call1"), nil, "an old letter")
		s.ask(s.crew[1], "Call", item.id, after[1])
		t.eq(serde.decode("json", item.site.part:GetAttribute("Call1")).word, after[1])
	end)

	t.test("a dead player works nothing, and nobody waits for them", function()
		local s = setup(2)
		local item = s.Crisis.force("RadarTwo", 3)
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
		local keys = s.Crisis.force("Keys", 3)
		s.man(keys)
		s.crew[2].Character.Humanoid.Health = 0
		s.ask(s.crew[2], "Hold", keys.id)
		t.eq(keys.held[keys.partner.name], nil, "a dead hand held a key")
	end)

	t.test("the second console asks for a partner only when there can be one", function()
		local s = setup(2)
		local item = s.Crisis.force("RadarTwo", 3)
		s.run(0.2)
		t.eq(item.partner.prompt.ActionText, "Man the launcher")
		s.crew[2].Character.Humanoid.Health = 0
		s.run(0.2)
		t.eq(item.partner.prompt.ActionText, item.site.prompt.ActionText, "alone, both ends are the same")
		s.crew[2].Character.Humanoid.Health = 100
		s.run(0.2)
		t.eq(item.partner.prompt.ActionText, "Man the launcher")
	end)

	t.test("a new game starts whole", function()
		local s = setup(2)
		s.Crisis.seize()
		s.Crisis.stop()
		t.ok(next(s.read("Scarred")) ~= nil)
		s.round:SetAttribute("Wins", 0)
		s.start()
		t.eq(next(s.read("Scarred")), nil)
	end)
end
