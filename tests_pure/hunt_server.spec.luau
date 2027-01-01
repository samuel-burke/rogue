--!nocheck
-- One whole hunting day on the server (src/server/Hunt.luau), with the real strike
-- server and a pretend player who does what a player would. The way out is
-- pretended here; hunt_sortie.spec.luau has the real one.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")

local IS_WIDE = require("@lune/process").env.ROGUE_WIDE == "1"

local function setup(count, seed)
	local world = Pretend.new(".")
	world.seed = seed
	local s = { world = world, forced = {}, answered = {}, ways = 0, help = 0, wake = 0, credits = {} }
	local hazardRules
	world.stubs["src/server/Hazards"] = {
		start = function(rules) hazardRules = rules end,
		step = function() end,
		stop = function() hazardRules = nil end,
		hurry = function() return 0 end,
		count = function() return 0 end,
		force = function(kind)
			if s.isRefused then
				return false
			end
			table.insert(s.forced, kind)
			return true
		end,
	}
	world.stubs["src/server/Sortie"] = {
		hunt = function(options) s.way, s.ways = options, s.ways + 1 end,
		follow = function(options) s.way, s.follows = options, (s.follows or 0) + 1 end,
		endHunt = function() s.way = nil end,
		ease = function() return 1 end,
		roaming = function() return nil end,
		prowl = function() end,
		isOutAlone = function() return s.isEmpty == true end,
		help = function() s.help += 1 end,
		wake = function() s.wake += 1 end,
		mark = function() return nil end,
		fell = function() return nil end,
	}
	-- The pushes have tests of their own (horde.spec.luau). Here one is on when s.isPushed.
	world.stubs["src/server/Horde"] = {
		isOn = function() return s.isPushed == true end,
		isDue = function() return s.isDue == true end,
		step = function() local said = s.pushSays s.pushSays = nil return said end,
		stop = function() s.isPushed = false end,
	}
	world.stubs["src/server/Outposts"] = {
		step = function() local fell = s.mastFell == true s.mastFell = nil return if fell then 1 else nil end,
		stop = function() end,
	}
	world.stubs["src/server/Props"] = { has = function() return false end, place = function() return false end }
	world.stubs["src/server/Ranks"] = {
		cleared = function() end,
		answered = function(player, isFake, isTrusted) table.insert(s.answered, { player = player, isFake = isFake, isTrusted = isTrusted }) end,
	}
	world.stubs["src/server/Upgrades"] = { has = function() return false end }
	world.stubs["src/server/Credits"] = { add = function(player, name) s.credits[name] = (s.credits[name] or 0) + 1 end }
	world.stubs["src/server/Drones"] = { goFor = function() end, mark = function() return nil end, fell = function() return nil end, wasTurned = function() return s.isTurned == true end }
	-- The way without the tower. deadair.spec.luau has the other one.
	local config = table.clone(world.load("src/shared/Config"))
	config.BiggerBase = false
	world.stubs["src/shared/Config"] = config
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
	s.round, s.Hunt, s.Crisis, s.room = round, Hunt, Crisis, room
	function s.read(name)
		local text = round:GetAttribute(name)
		return if text and text ~= "" then serde.decode("json", text) else nil
	end
	function s.ask(player, action, id)
		round.RequestCrisis.OnServerEvent:Fire(player, action, id)
	end
	function s.go(options)
		world.spawn(function()
			s.result = Hunt.run(function() return count end, options)
			s.isWin = s.result.isWin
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
		s.isTurned = true
		if s.forced[1] == "Bomber" then
			table.clear(s.forced)
			hazardRules.onClear("Bomber")
		end
	end
	-- It gets through: first what it breaks, then it is over (Drones.luau).
	function s.missBomber()
		s.isTurned = false
		table.clear(s.forced)
		hazardRules.onDamage(12, "Bomb")
		hazardRules.onClear("Bomber")
	end
	-- What went wrong with the building has done this much, and is over.
	function s.trouble(amount)
		local kind = table.remove(s.forced)
		if amount > 0 then
			hazardRules.onDamage(amount, kind)
		end
		hazardRules.onClear(kind)
		return kind
	end
	function s.board()
		return s.read("HuntBoard")
	end
	-- What somebody who looks at the board answers.
	function s.judge()
		local order = s.read("HuntOrder")
		if order then
			local board, hunt = s.board(), s.read("Hunt")
			local isTrue = order.word == s.world.load("src/shared/HuntOrder").word(board, order.line, order.hour)
				and table.find(board.names, order.name) ~= nil
				and (order.place == nil or table.find(hunt.out, order.place) ~= nil)
			round.HuntAnswer.OnServerEvent:Fire(s.crew[1], order.id, isTrue)
		end
	end
	return s
end

return function(t)
	t.test("the cut-off behind the core: the alarms are gone from the screens, and the lights with them", function()
		local s = setup(2)
		local CoreLever = s.world.load("src/server/CoreLever")
		CoreLever.build(s.room)
		local prompt = s.room:FindFirstChild("CutPrompt", true)
		t.eq(prompt.Enabled, false)
		s.go()
		for _ = 1, 60 do
			s.world.run(0.5, 0.1)
			if #(s.read("Crises") or {}) > 0 then
				break
			end
		end
		s.world.run(0.3, 0.1)
		t.eq(prompt.Enabled, true)
		local base = s.round:GetAttribute("Integrity")
		prompt.Triggered:Fire(s.crew[1])
		s.world.run(0.3, 0.1)
		t.eq(#s.read("Crises"), 0)
		t.eq(prompt.Enabled, false)
		t.eq(s.round:GetAttribute("Integrity"), base)
		t.ok(s.round:GetAttribute("Blackout") > 0)
		t.eq(s.credits.Alarm, 1)
		prompt.Triggered:Fire(s.crew[2])
		t.eq(s.credits.Alarm, 1, "not twice")
	end)

	for _, wanted in { 1, 2, 3 } do
		t.test(`a whole day alone, going at {wanted}`, function()
			local s = setup(1)
			s.go()
			local guard = 0
			while not s.isOver and guard < 3000 do
				guard += 1
				s.world.run(0.5, 0.1)
				s.shootBomber()
				if s.forced[1] == "Raid" then
					s.trouble(0)
				end
				s.judge()
				local list, hunt = s.read("Crises"), s.read("Hunt")
				if list and list[1] then
					local item = list[1]
					t.ok(item.quickAt < item.endsAt, "it can be beaten quickly")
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
			local ending = s.result
			t.eq(ending.left, 0)
			t.eq(#ending.held, 0)
			t.ok(ending.base > 0 and ending.seconds > 60, "how it went")
			t.eq(ending.stats.fooled, 0, "whoever looks is never fooled")
			t.eq(#s.answered, ending.stats.right, "each answer is told, for the ranks")
			t.ok(s.credits.Alarm >= 2)
			s.Hunt.clear()
			t.eq(s.round:GetAttribute("Hunt"), "")
			t.eq(s.round:GetAttribute("Owned"), "[]")
			t.eq(s.way, nil, "the way is shut")
			-- And straight into another one, with the last time to beat.
			s.isOver = false
			s.go()
			s.world.run(1, 0.1)
			t.eq(s.read("Hunt").trace, 0)
			t.eq(#s.read("Hunt").plugs, 3)
		end)
	end

	t.test("somebody who does nothing loses the base", function()
		local s = setup(1)
		s.go()
		for _ = 1, 1000 do
			if s.isOver then
				break
			end
			s.world.run(0.5, 0.1)
			if s.forced[1] == "Raid" then
				s.trouble(10)
			end
			for _, name in s.read("Owned") or {} do
				s.taken = name
			end
		end
		t.ok(s.isOver)
		t.eq(s.isWin, false)
		local ending = s.result
		t.eq(ending.base, 0)
		t.eq(ending.grade, "F")
		t.ok(s.taken, "EON takes systems on the way")
		t.ok(#ending.held > 0, "and keeps them for the next day")
		t.eq(s.round:GetAttribute("Owned"), "[]", "the screens are clear once it is over")
	end)

	t.test("while machines are coming no console rings, and after it there is a breath", function()
		local s = setup(1)
		s.isPushed = true
		s.go()
		s.world.run(60, 0.1)
		t.eq(#(s.read("Crises") or {}), 0)
		local before = s.read("Hunt").trace
		s.pushSays, s.isPushed = "Beaten", false
		s.world.run(10, 0.1)
		t.eq(s.read("Hunt").trace, before + 1)
		t.eq(#(s.read("Crises") or {}), 0)
		local isRung = false
		for _ = 1, 60 do
			s.world.run(1, 0.1)
			isRung = isRung or #(s.read("Crises") or {}) > 0 or #s.forced > 0
		end
		t.ok(isRung, "and then it goes on")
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
		t.eq(s.round:GetAttribute("Integrity"), base - 12)
	end)

	t.test("AVIATION: won, the gun on the roof fires. Lost, a bomber comes, and it counts", function()
		for _, isWon in { true, false } do
			local isDone = false
			for seed = 1, 12 do
				if isDone then
					break
				end
				local s = setup(1, seed * 31)
				s.go()
				for _ = 1, 160 do
					s.world.run(0.5, 0.1)
					local list = s.read("Crises")
					local item = list and list[1]
					if not item or s.isOver then
						continue
					elseif item.site ~= "AVIATION" then
						s.beat(s.crew[1], item, 6)
						t.eq(s.round:GetAttribute("AirShot"), "", "only for AVIATION")
						continue
					end
					isDone = true
					s.shootBomber()
					table.clear(s.forced)
					if isWon then
						s.beat(s.crew[1], item, 6)
						t.eq(s.read("AirShot").what, "Far")
						t.eq(#s.forced, 0)
					else
						s.world.run(item.endsAt - s.world.clock + 0.3, 0.1)
						t.eq(s.round:GetAttribute("AirShot"), "")
						t.eq(s.forced[1], "Bomber")
						local before = s.read("Hunt").base or s.round:GetAttribute("Integrity")
						s.missBomber()
						s.world.run(0.3, 0.1)
						t.ok((s.read("Hunt").base or s.round:GetAttribute("Integrity")) < before, "a bomb that costs nothing")
					end
					break
				end
			end
			t.ok(isDone, "no alarm at AVIATION")
		end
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

	t.test("no two alarms at one console, and always the same one there", function()
		local s = setup(4)
		s.go()
		local games = {}
		for _ = 1, 400 do
			s.world.run(0.5, 0.1)
			s.shootBomber()
			-- And the walkers, that can come first now.
			if s.forced[1] == "Raid" then
				s.trouble(0)
			end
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

	t.test("the day the line is cut: nothing is traced until both boxes are held", function()
		for crew = 1, 2 do
			local s = setup(crew)
			s.go({ kind = "Silence", number = 2 })
			s.world.run(3, 0.1)
			t.eq(s.read("Hunt").silent, true)
			local job = s.read("LineJob")
			t.ok(job and job.places.Roof and job.places.Yard, "two places to go to")
			local boxes = s.room.LineBoxes
			local function hold(player, name, seconds)
				local at = job.places[name]
				local prompt = boxes:FindFirstChild(name):FindFirstChildWhichIsA("ProximityPrompt", true)
				t.ok(prompt.Enabled, name)
				player.Character.HumanoidRootPart.Position = roblox.Vector3.new(at.x, at.y, at.z)
				prompt.PromptButtonHoldBegan:Fire(player)
				if seconds then
					s.world.run(seconds, 0.1)
					prompt.PromptButtonHoldEnded:Fire(player)
				end
			end
			-- An alarm beaten now gives nothing.
			for _, item in s.read("Crises") or {} do
				s.beat(s.crew[1], item, 2)
			end
			t.eq(s.read("Hunt").trace, 0)
			if crew == 1 then
				hold(s.crew[1], "Roof", 7)
				s.world.run(12, 0.1)
				hold(s.crew[1], "Yard", 7)
			else
				hold(s.crew[1], "Roof", 7)
				s.world.run(5, 0.1)
				hold(s.crew[2], "Yard", 7)
				t.eq(s.read("Hunt").silent, true, "with two it takes both at once")
				hold(s.crew[1], "Roof")
				hold(s.crew[2], "Yard", 7)
			end
			s.world.run(0.5, 0.1)
			t.ok(not s.read("Hunt").silent, `mended with {crew}`)
			t.eq(s.round:GetAttribute("LineJob"), "")
			t.ok(s.read("Hunt").trace >= 2, "and there is something on it at once")
		end
	end)

	t.test("the line left alone comes back by itself, later, and it costs the base", function()
		local s = setup(1)
		s.go({ kind = "Silence", number = 2 })
		for _ = 1, 260 do
			s.world.run(0.5, 0.1)
			for _, item in s.read("Crises") or {} do
				s.beat(s.crew[1], item, 2)
			end
			if s.round:GetAttribute("LineJob") == "" and s.world.clock > 20 then
				break
			end
		end
		s.world.run(0.5, 0.1)
		t.ok(not s.read("Hunt").silent)
		t.ok(s.round:GetAttribute("Integrity") < 100)
	end)

	t.test("the day it moves: it says when, and the way shuts behind it", function()
		local s = setup(1)
		s.go({ kind = "Runner", number = 2 })
		s.world.run(1, 0.1)
		s.world.services.Workspace:SetAttribute("HuntTrace", 4)
		s.world.run(0.5, 0.1)
		local hunt = s.read("Hunt")
		t.ok(s.way, "found")
		t.ok(hunt.movesAt and hunt.movesAt > s.world.services.Workspace:GetServerTimeNow() + 30, "told when")
		local way, ways = s.way, s.ways
		local place = way.part
		for _ = 1, 240 do
			s.world.run(0.5, 0.1)
			if s.way ~= way then
				break
			end
		end
		if IS_WIDE then
			-- The trail is still warm, and there is a way to the new one at once.
			t.ok(s.way ~= way and s.ways > ways, "somewhere else")
			t.ok(s.way.small ~= way.small or s.way.part ~= place)
			t.ok(s.read("Hunt").fix or s.read("Hunt").place, "a circle again")
			return
		end
		t.eq(s.way, nil, "gone")
		s.world.services.Workspace:SetAttribute("HuntTrace", 4)
		s.world.run(0.5, 0.1)
		t.ok(s.way.part ~= place, "and somewhere else")
	end)

	t.test("what EON has learned: it says so as it is found, and hands it to the way out", function()
		local s = setup(1)
		local mind = {}
		s.world.services.Workspace:SetAttribute("HuntHabits", "2 2 COMMS")
		s.go({ mind = mind, number = 2 })
		s.world.run(1, 0.1)
		t.eq(mind.count.times, 2, "the game's own list")
		s.world.services.Workspace:SetAttribute("HuntTrace", 4)
		s.world.run(0.3, 0.1)
		t.eq(s.way.locked, "COMMS")
		t.eq(s.round:GetAttribute("EonLine"), "You will not have my comms first this time.")
		-- With only a circle to go by nothing is said about the roads.
		t.ok(s.read("Hunt").place == nil and s.read("Hunt").prep == nil or s.read("Hunt").prep.count == 2)
		s.world.services.Workspace:SetAttribute("HuntTrace", 8)
		s.world.run(0.3, 0.1)
		t.ok(string.find(s.round:GetAttribute("EonLine"), "Always two", 1, true))
		t.eq(s.way.onLeave(), false, "it runs as they leave")
		s.world.run(0.3, 0.1)
		t.eq(s.way, nil)
		t.eq(s.read("Hunt").stage, "Hold")
	end)

	t.test("the wide map: it runs before they can stop it, and they go straight on after it", function()
		if not IS_WIDE then
			return
		end
		local s = setup(1)
		s.world.services.Workspace:SetAttribute("HuntPlace", "TUNNEL")
		s.go({})
		s.world.run(1, 0.1)
		s.world.services.Workspace:SetAttribute("HuntTrace", 4)
		s.world.run(0.5, 0.1)
		t.ok(s.way and s.way.small and s.way.part == "NEAR", "a small place on this side")
		t.eq(s.read("Hunt").place, nil, "but they do not know which")
		t.ok(s.read("Hunt").fix, "only a circle")
		t.eq(s.way.isKnown(), false)
		t.ok(s.way.onLeave())
		s.crew[1].Character.HumanoidRootPart.Position = roblox.Vector3.new(190, 3, 232)
		s.world.run(0.5, 0.1)
		t.eq(s.read("Hunt").place, "TUNNEL", "its red lights")
		t.eq(s.way.allowed(), 1)
		s.way.onRan()
		s.world.run(0.5, 0.1)
		t.eq(s.follows, 1)
		t.ok(s.way.small and s.way.part == "NEAR" and s.way.runs == 1)
		t.ok(s.read("Hunt").place ~= "TUNNEL" and s.read("Hunt").place, "they saw where to")
		t.ok(s.way.onPull("RADAR"))
		t.ok(not s.way.onPull("COMMS"), "one is all there is")
		s.way.onHome()
		s.world.run(0.5, 0.1)
		t.eq(#s.read("Hunt").plugs, 2)
	end)

	t.test("the wide map: its mast is somewhere else, or nothing is lit, and the strike knows", function()
		if not IS_WIDE then
			return
		end
		for _, trick in { "FarMast", "Dark", "Double" } do
			local s = setup(2)
			local workspace = s.world.services.Workspace
			workspace:SetAttribute("WideMap", true)
			local props = s.world.stubs["src/server/Props"]
			props.place, props.stand = function() end, function() end
			props.swap, props.hide, props.stretch, props.layer = function(_, part) return part end, function() end, function() end, function() end
			s.world.load("src/server/HideSites").build(workspace)
			workspace:SetAttribute("HuntPlace", "TUNNEL")
			workspace:SetAttribute("HuntTrick", trick)
			local said = {}
			s.round:GetAttributeChangedSignal("HuntSay"):Connect(function()
				table.insert(said, s.read("HuntSay").text)
			end)
			s.go({ number = 2, kind = "First" })
			s.world.run(1, 0.1)
			workspace:SetAttribute("HuntTrace", 4)
			s.world.run(0.5, 0.1)
			t.ok(s.way and s.way.small, "the way is open")
			t.eq(s.way.far ~= nil, trick == "FarMast", trick)
			t.ok(s.read("Hunt").clues, "and the wall has something to go by")
			t.ok(s.way.onLeave())
			s.world.run(0.3, 0.1)
			t.ok(string.find(said[#said], s.world.load("src/shared/Tricks").SAYS[trick], 1, true), said[#said])
			-- Somebody is at its door.
			local site = s.world.load("src/shared/HidePlaces").LIST[s.way.small]
			local root = s.crew[1].Character.HumanoidRootPart
			root.Position = roblox.Vector3.new(site.x, 3, site.z + 250)
			s.world.run(0.3, 0.1)
			t.eq(s.crew[1]:GetAttribute("Crackle") ~= nil, trick == "Dark", "the radio")
			root.Position = roblox.Vector3.new(site.x, 3, site.z + 20)
			s.world.run(0.3, 0.1)
			t.eq(s.read("Hunt").place, "TUNNEL", trick)
			t.eq(s.crew[1]:GetAttribute("Crackle"), nil)
		end
	end)

	t.test("the day it comes to you: what is held shows where it is, what is not costs the base", function()
		for _, isHeld in { true, false } do
			local s = setup(2)
			s.go({ kind = "Siege", number = 2 })
			local before
			for _ = 1, 400 do
				s.world.run(0.25, 0.1)
				local kind = s.forced[#s.forced]
				if kind and kind ~= "Bomber" and kind ~= "Spy" then
					break
				end
				table.clear(s.forced)
				for _, item in s.read("Crises") or {} do
					s.beat(s.crew[1], item, 2)
				end
			end
			t.ok(#s.forced > 0, "something goes wrong with the building")
			before = { trace = s.read("Hunt").trace, base = s.round:GetAttribute("Integrity") }
			s.trouble(if isHeld then 0 else 25)
			s.world.run(0.3, 0.1)
			t.eq(s.read("Hunt").trace > before.trace, isHeld)
			t.eq(s.round:GetAttribute("Integrity") < before.base, not isHeld)
		end
	end)

	t.test("trouble that cannot come now does not hold up the day", function()
		local s = setup(1)
		s.isRefused = true
		s.go({ kind = "Siege", number = 2 })
		local seen = {}
		for _ = 1, 360 do -- nobody answers the phone, which rings for 28 seconds
			s.world.run(0.5, 0.1)
			for _, item in s.read("Crises") or {} do
				seen[item.id] = true
				s.beat(s.crew[1], item, 2)
			end
		end
		local count = 0
		for _ in seen do
			count += 1
		end
		t.ok(count >= 5, `only {count} alarms`)
	end)

	t.test("in Studio a day can be ended at once", function()
		for _, how in { "Win", "Lose" } do
			local s = setup(1)
			s.go()
			s.world.run(1, 0.1)
			s.world.services.Workspace:SetAttribute("HuntSkip", how)
			s.world.run(8, 0.1)
			t.ok(s.isOver, how)
			t.eq(s.isWin, how == "Win")
		end
	end)
end
