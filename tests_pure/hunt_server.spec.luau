--!nocheck
-- One whole hunting day on the server (src/server/Hunt.luau), with the real strike
-- server and a pretend player who does what a player would. The way out is
-- pretended here; hunt_sortie.spec.luau has the real one.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")

local function setup(count)
	local world = Pretend.new(".")
	local s = { world = world, forced = {}, ranked = 0, ways = 0, help = 0, wake = 0 }
	local hazardRules
	world.stubs["src/server/Hazards"] = {
		start = function(rules) hazardRules = rules end,
		step = function() end,
		stop = function() hazardRules = nil end,
		hurry = function() return 0 end,
		force = function(kind) table.insert(s.forced, kind) end,
	}
	world.stubs["src/server/Sortie"] = {
		hunt = function(options) s.way, s.ways = options, s.ways + 1 end,
		endHunt = function() s.way = nil end,
		ease = function() return 1 end,
		isOutAlone = function() return s.isEmpty == true end,
		help = function() s.help += 1 end,
		wake = function() s.wake += 1 end,
	}
	world.stubs["src/server/Props"] = { place = function() return false end }
	world.stubs["src/server/Ranks"] = { cleared = function() s.ranked += 1 end }
	world.stubs["src/server/Upgrades"] = { has = function() return false end }
	world.stubs["src/server/WaterRoom"] = { CONSOLE = roblox.CFrame.new(-60, 0, 20) }
	s.crew = {}
	for index = 1, count do
		s.crew[index] = world.addPlayer("P" .. index, index)
	end
	local round = world.new("Folder", "Round")
	round:SetAttribute("Wins", 0)
	round:SetAttribute("Losses", 0)
	round:SetAttribute("NextTarget", "")
	local room = world.new("Model", "CommandRoom")
	local Crisis = world.load("src/server/Crisis")
	Crisis.build(room, round)
	local Hunt = world.load("src/server/Hunt")
	Hunt.setup(round, room)
	s.round, s.Hunt, s.Crisis = round, Hunt, Crisis
	function s.read(name)
		local text = round:GetAttribute(name)
		return if text and text ~= "" then serde.decode("json", text) else nil
	end
	function s.ask(player, action, id)
		round.RequestCrisis.OnServerEvent:Fire(player, action, id)
	end
	function s.go()
		world.spawn(function()
			s.isWin = Hunt.run(function() return count end)
			s.isOver = true
		end)
	end
	-- Opens a live alarm, plays it for some seconds and wins it.
	function s.beat(player, item, seconds)
		local marker = room.Consoles:FindFirstChild(item.site)
		player.Character.HumanoidRootPart.Position = marker.Position + roblox.Vector3.new(0, 0, 2)
		s.ask(player, "Open", item.id)
		world.run(seconds, 0.1)
		s.ask(player, "Win", item.id)
		world.run(0.2, 0.1)
	end
	function s.shootBomber()
		if s.forced[1] then
			table.clear(s.forced)
			hazardRules.onClear("Bomber")
		end
	end
	-- It gets through: first what it breaks, then it is over (Drones.luau).
	function s.missBomber()
		table.clear(s.forced)
		hazardRules.onDamage(12, "Bomb")
		hazardRules.onClear("Bomber")
	end
	function s.board()
		return s.read("HuntBoard")
	end
	-- What somebody who looks at the board answers.
	function s.judge()
		local order = s.read("HuntOrder")
		if order then
			local board, hunt = s.board(), s.read("Hunt")
			local isTrue = order.word == board.word
				and table.find(board.names, order.name) ~= nil
				and (order.place == nil or table.find(hunt.out, order.place) ~= nil)
			round.HuntAnswer.OnServerEvent:Fire(s.crew[1], order.id, isTrue)
		end
	end
	return s
end

return function(t)
	for _, wanted in { 1, 2, 3 } do
		t.test(`a whole day alone, going at {wanted}`, function()
			local s = setup(1)
			s.go()
			local guard = 0
			while not s.isOver and guard < 3000 do
				guard += 1
				s.world.run(0.5, 0.1)
				s.shootBomber()
				s.judge()
				s.sawDawn = s.sawDawn or s.round:GetAttribute("Dawn")
				local list, hunt = s.read("Crises"), s.read("Hunt")
				if list and list[1] then
					local item = list[1]
					t.ok(item.hunt == true and item.quickAt < item.endsAt, "marked as a hunt alarm")
					s.beat(s.crew[1], item, 6)
				elseif hunt and hunt.stage == "Hold" and hunt.ready >= math.min(wanted, #hunt.plugs) and s.way then
					local way = s.way
					t.ok(way.onLeave(), "off")
					t.ok(way.guards() >= 1 and way.chasers() >= 1)
					s.world.run(30, 0.1)
					local allowed = way.allowed()
					for index = 1, allowed do
						t.ok(way.onPull(way.plugs()[index], s.crew[1]), "it comes out")
					end
					s.world.run(20, 0.1)
					way.onHome()
				end
			end
			t.ok(s.isOver, "it ends")
			t.eq(s.isWin, true)
			t.eq(s.sawDawn, true, "the sun came up first")
			t.eq(s.round:GetAttribute("Dawn"), nil, "and the night can come again")
			local ending = s.read("HuntEnd")
			t.eq(ending.left, 0)
			t.eq(ending.stats.fooled, 0, "whoever looks is never fooled")
			t.ok(ending.stats.right == ending.stats.lies or ending.stats.right > ending.stats.lies)
			t.eq(s.ranked, 0, "nothing of this counts for ranks")
			t.eq(s.round:GetAttribute("State"), "Quiet")
			t.eq(s.round:GetAttribute("Hunt"), "")
			t.eq(s.round:GetAttribute("Owned"), "[]")
			t.eq(s.way, nil, "the way is shut")
			-- And straight into another one, with the last time to beat.
			s.isOver = false
			s.Hunt.clear()
			t.eq(s.round:GetAttribute("HuntEnd"), "")
			s.go()
			s.world.run(1, 0.1)
			t.eq(s.read("Hunt").trace, 0)
			t.eq(#s.read("Hunt").plugs, 3)
		end)
	end

	t.test("somebody who does nothing loses the base", function()
		local s = setup(1)
		s.go()
		s.world.run(500, 0.1)
		t.ok(s.isOver)
		t.eq(s.isWin, false)
		local ending = s.read("HuntEnd")
		t.eq(ending.base, 0)
		t.eq(ending.grade, "F")
		t.eq(s.round:GetAttribute("Owned"), "[]", "no console is taken on this day")
	end)

	t.test("a bomber that gets through costs the base and gives no dot", function()
		local s = setup(1)
		s.go()
		s.world.run(1, 0.1)
		s.world.services.Workspace:SetAttribute("HuntTrace", 5)
		s.world.run(1, 0.1)
		for _ = 1, 400 do
			if #s.forced > 0 then
				break
			end
			s.world.run(0.5, 0.1)
			for _, item in s.read("Crises") or {} do
				s.beat(s.crew[1], item, 2.6)
				break
			end
		end
		t.ok(#s.forced > 0, "one comes")
		local trace, base = s.read("Hunt").trace, s.round:GetAttribute("Integrity")
		s.missBomber()
		s.world.run(0.3, 0.1)
		t.eq(s.read("Hunt").trace, trace)
		t.eq(s.round:GetAttribute("Integrity"), base - 10)
	end)

	t.test("two who both go leave nothing at home to be hit", function()
		for _, isEmpty in { true, false } do
			local s = setup(2)
			s.go()
			s.world.run(1, 0.1)
			s.world.services.Workspace:SetAttribute("HuntTrace", 4)
			s.world.run(0.5, 0.1)
			t.ok(s.way, "the way is open")
			s.way.onLeave()
			s.isEmpty = isEmpty
			s.world.run(40, 0.1)
			t.eq(#s.read("Crises") == 0 and s.round:GetAttribute("Integrity") == 100, isEmpty)
		end
	end)

	t.test("what was wrong about a call is said together with what it cost", function()
		local s = setup(1)
		s.go()
		s.world.run(1, 0.1)
		s.world.services.Workspace:SetAttribute("HuntTrace", 8)
		s.world.run(0.3, 0.1)
		s.world.services.Workspace:SetAttribute("HuntCall", "Fake")
		s.world.run(0.3, 0.1)
		s.round.HuntAnswer.OnServerEvent:Fire(s.crew[1], s.read("HuntOrder").id, true)
		s.world.run(0.3, 0.1)
		local text = s.read("HuntSay").text
		t.ok(string.find(text, "That was EON") and string.find(text, "slipped"), text)
		t.eq(s.read("HuntSay").tone, "Bad")
	end)

	t.test("no two alarms at one console, and only the six games", function()
		local s = setup(4)
		s.go()
		local games = {}
		for _ = 1, 400 do
			s.world.run(0.5, 0.1)
			s.shootBomber()
			local seen = {}
			for _, item in s.read("Crises") or {} do
				t.ok(not seen[item.site], item.site)
				seen[item.site] = true
				games[item.site] = games[item.site] or item.kind
				t.eq(item.kind, games[item.site], "the same game at the same place")
				if s.world.clock % 3 < 1 then
					s.beat(s.crew[1], item, 2.6)
				end
			end
			if s.isOver then
				break
			end
		end
		local count = 0
		for _ in games do
			count += 1
		end
		t.ok(count >= 4 and count <= 6, `{count} places`)
	end)

	t.test("what goes out about a call never says if it is a lie", function()
		local s = setup(1)
		s.go()
		s.world.run(2, 0.1)
		for _, kind in { "Fake", "True" } do
			s.world.services.Workspace:SetAttribute("HuntCall", kind)
			s.world.run(0.5, 0.1)
			local text = s.round:GetAttribute("HuntOrder")
			t.ok(text ~= "", kind)
			local lower = string.lower(text)
			t.ok(not string.find(lower, "fake") and not string.find(lower, "lie"), text)
			local order = s.read("HuntOrder")
			s.round.HuntAnswer.OnServerEvent:Fire(s.crew[1], order.id, "yes")
			s.world.run(0.2, 0.1)
			t.ok(s.read("HuntOrder"), "nonsense is no answer")
			s.round.HuntAnswer.OnServerEvent:Fire(s.crew[1], order.id, true)
			s.world.run(0.5, 0.1)
			t.eq(s.read("HuntOrder"), nil)
		end
	end)
end
