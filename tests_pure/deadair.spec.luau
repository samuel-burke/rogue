--!nocheck
-- Dead air, the tower mission: the rules (shared/DeadAir.luau), the server that
-- checks who stands where (server/DeadAir.luau) with a pretend tower, and the
-- screens (client/DeadAirHud.luau) as far as what they ask for and what they say.
-- How the screens look needs Studio.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local DeadAir = require("../src/shared/DeadAir")

local V = roblox.Vector3.new
local R = DeadAir.RULES
local SEEDS = 150
local TICK = 0.1

local PAIR = { crew = 2, desk = true, tower = true }
local ALONE = { crew = 1, desk = false, tower = true }

local function each(run)
	for seed = 1, SEEDS do
		run(seed * 7919, `seed {seed}`)
	end
end

local function begin(seed, crew)
	local s = { game = DeadAir.new(seed, crew or 2, 100), clock = 100, who = if crew == 1 then ALONE else PAIR, wants = {} }
	if crew and crew > 2 then
		s.who = { crew = crew, desk = true, tower = true }
	end
	function s.step()
		s.clock += TICK
		DeadAir.step(s.game, s.clock, s.who)
		for _, kind in s.game.wants do
			table.insert(s.wants, kind)
		end
		s.game.wants = {}
	end
	function s.run(seconds)
		for _ = 1, math.round(seconds / TICK) do
			s.step()
		end
	end
	function s.act(side, action, extra)
		return DeadAir.act(s.game, side, action, extra, s.clock)
	end
	function s.see(side)
		return DeadAir.picture(s.game, side, s.clock)
	end
	-- Straight to a step, the way a crew gets there.
	function s.to(step)
		s.step()
		if step ~= "Power" then
			s.act("Tower", "Breaker")
		end
		if step == "Name" or step == "Send" then
			for _ = 1, 600 do
				if s.game.step == "Name" then
					break
				end
				-- Straight from the rules: how a real pair does it has its own test.
				if s.game.linedAt == 0 then
					s.game.turn, s.game.tilt = s.game.wantTurn, s.game.wantTilt
				end
				if s.game.isFed then
					DeadAir.feed(s.game, s.clock)
				end
				s.step()
			end
		end
		if step == "Send" then
			s.act("Desk", "Pick", s.game.answer)
		end
		assert(s.game.step == step, `stuck at {s.game.step}`)
	end
	return s
end

-- Every value in a picture, wherever it is, written out.
local function text(picture)
	return serde.encode("json", picture)
end

-- A desk that says what it sees and a tower that does what it hears `late` seconds
-- after, for as long as it takes. Neither looks at anything but its own picture.
local function play(s, late, limit)
	local desk = if s.who.crew == 1 then "Tower" else "Desk"
	local said = {} -- { at, turn, tilt }
	local heard = { turn = 0, tilt = 0 }
	local from = s.clock
	while s.game.result == "" and s.clock - from < limit do
		local here, there = s.see(desk), s.see("Tower")
		if s.game.step == "Power" then
			s.act("Tower", "Breaker")
		elseif s.game.step == "LineUp" then
			table.insert(said, { at = s.clock, turn = here.way.turn, tilt = here.way.tilt })
			while said[1] and s.clock - said[1].at >= late do
				heard = table.remove(said, 1)
			end
			s.act("Tower", "Turn", heard.turn)
			s.act("Tower", "Tilt", heard.tilt)
		elseif s.game.step == "Name" then
			s.act(desk, "Pick", table.find(here.channels, there.plate))
		elseif s.game.step == "Send" then
			s.act("Tower", "Hold", true)
			s.act("Desk", "Hold", true)
		end
		s.step()
	end
	return s.clock - from
end

return function(t)
	-- THE RULES ---------------------------------------------------------------
	t.test("dead air: a pair that talks wins, also when they are slow to answer", function()
		each(function(seed, tag)
			for _, late in { 0.2, 0.9 } do
				local s = begin(seed)
				local took = play(s, late, 200)
				t.eq(s.game.result, "Win", `{tag} late {late}`)
				t.ok(took > 10 and took < 75, `{tag} late {late}: {took} s of talking and turning`)
				t.eq(s.game.knocks, 1, `{tag}: EON knocks it off once`)
			end
		end)
	end)

	t.test("dead air: one player wins with the handset and one key", function()
		each(function(seed, tag)
			local s = begin(seed, 1)
			play(s, 0.3, 200)
			t.eq(s.game.result, "Win", tag)
			t.eq(table.concat(s.wants, ","), "Spy", "only a spy, and one")
		end)
	end)

	t.test("dead air: the dish starts well off, and stays on after every knock", function()
		each(function(seed, tag)
			local g = DeadAir.new(seed, 2, 0)
			t.ok(math.abs(g.turn - g.wantTurn) > 30 and math.abs(g.tilt - g.wantTilt) > 12, tag)
			t.ok(g.turn >= R.TURN_LEAST and g.turn <= R.TURN_MOST and g.tilt >= R.TILT_LEAST and g.tilt <= R.TILT_MOST, tag)
			local s = begin(seed)
			s.to("LineUp")
			s.game.turn, s.game.tilt = s.game.wantTurn, s.game.wantTilt
			s.run(R.KNOCK_AFTER + 0.3)
			t.eq(s.game.knocks, 1, tag)
			t.eq(s.see("Desk").linedAt, 0, tag)
			local way = s.see("Desk").way
			t.ok(way.turn ~= 0 and way.tilt ~= 0, `{tag}: both wheels again`)
			-- The second time it stays.
			s.game.turn, s.game.tilt = s.game.wantTurn, s.game.wantTilt
			s.run(R.LINED_SECONDS + 0.3)
			t.eq(s.game.step, "Name", tag)
			t.eq(s.game.knocks, 1, tag)
		end)
	end)

	t.test("dead air: the list of channels alone says nothing about which is real", function()
		local wasAt, fakes = { 0, 0, 0, 0 }, 0
		each(function(seed, tag)
			local g = DeadAir.new(seed, 2, 0)
			t.eq(#g.channels, DeadAir.CHANNELS, tag)
			local count = {}
			for _, name in g.channels do
				for _, half in string.split(name, " ") do
					count[half] = (count[half] or 0) + 1
				end
			end
			for half, times in count do
				t.eq(times, 2, `{tag}: {half}`)
			end
			t.ok(g.fake ~= g.answer and g.channels[g.fake], `{tag}: EON's mark is never on the real one`)
			wasAt[g.answer] += 1
			fakes += g.fake
		end)
		for place, times in wasAt do
			t.ok(times > SEEDS / 4 * 0.5, `place {place} came {times} times`)
		end
	end)

	t.test("dead air: the desk never sees the plate before the name is earned", function()
		each(function(seed, tag)
			local s = begin(seed)
			local name = DeadAir.plate(s.game)
			for _, step in { "There", "Power", "LineUp" } do
				if step ~= "There" then
					s = begin(seed)
					s.to(step)
				end
				t.ok(not string.find(text(s.see("Desk")), name, 1, true), `{tag} at {step}`)
				t.ok(not string.find(text(s.see("")), name, 1, true), `{tag} at {step}, elsewhere`)
			end
			s = begin(seed)
			s.to("Name")
			local desk = s.see("Desk")
			t.eq(desk.plate, nil, tag)
			t.eq(desk.name, "", tag)
			t.eq(desk.answer, nil, tag)
			t.eq(desk.turn, nil, tag)
			-- It is one of the four and nothing else gives it away.
			desk.channels = nil
			t.ok(not string.find(text(desk), name, 1, true), tag)
			t.ok(not string.find(text(s.see("")), name, 1, true), `{tag}, elsewhere`)
			s.act("Desk", "Pick", s.game.answer)
			t.eq(s.see("Desk").name, name, `{tag}: earned`)
		end)
	end)

	t.test("dead air: the tower never sees what only the desk does", function()
		each(function(seed, tag)
			for _, step in { "LineUp", "Name", "Send" } do
				local s = begin(seed)
				s.to(step)
				local tower, elsewhere = s.see("Tower"), s.see("")
				for _, key in { "signal", "way", "linedAt", "channels", "fake", "tried", "desk", "tower" } do
					t.eq(tower[key], nil, `{tag} at {step}: {key}`)
					t.eq(elsewhere[key], nil, `{tag} at {step}: {key}, elsewhere`)
				end
				t.eq(elsewhere.turn, nil, tag)
				t.eq(elsewhere.plate, nil, tag)
				-- Nor where the signal is, from anything in it.
				t.ok(not string.find(text(tower), "want", 1, true), tag)
			end
		end)
	end)

	t.test("dead air: each side can only do its own", function()
		local s = begin(3)
		s.to("Power")
		t.ok(not s.act("Desk", "Breaker"))
		s.act("Tower", "Breaker")
		t.ok(not s.act("Desk", "Turn", 1))
		t.ok(not s.act("Tower", "Pick", 1), "too early")
		s = begin(3)
		s.to("Name")
		t.ok(not s.act("Tower", "Pick", s.game.answer), "the tower has no list")
		t.ok(not s.act("Tower", "Turn", 1), "that is done")
		s = begin(3)
		s.to("Send")
		for _ = 1, 60 do
			s.act("Tower", "Hold", true)
			s.step()
		end
		t.eq(s.game.result, "", "one key is not enough for two")
		t.eq(s.game.sendingAt, 0)
	end)

	t.test("dead air: nonsense is refused", function()
		for _, step in { "Power", "LineUp", "Name", "Send" } do
			local s = begin(9)
			s.to(step)
			local before = text(DeadAir.share(s.game, s.clock))
			for _, side in { "Desk", "Tower" } do
				for _, bad in { 0 / 0, 1 / 0, 0.5, 7, -3, "x", {} } do
					for _, action in { "Turn", "Tilt", "Pick", "Say", "Win", "" } do
						t.ok(not s.act(side, action, bad), `{step} {side} {action} took {bad}`)
					end
				end
			end
			t.eq(text(DeadAir.share(s.game, s.clock)), before, step)
		end
	end)

	t.test("dead air: random presses do not win quickly", function()
		local wins, quick = 0, 0
		for seed = 1, SEEDS do
			local s = begin(seed * 7919)
			local random = seed
			local function roll(most)
				random = (random * 48271) % 2147483647
				return random % most + 1
			end
			local ways = { 0, 0 }
			for tick = 1, 1500 do
				if s.game.result ~= "" then
					break
				end
				-- Hands that change their mind once a second, and keep both keys down.
				if tick % 10 == 0 then
					ways = { roll(3) - 2, roll(3) - 2 }
				end
				s.act("Tower", "Breaker")
				s.act("Tower", "Turn", ways[1])
				s.act("Tower", "Tilt", ways[2])
				s.act("Desk", "Pick", roll(4))
				s.act("Tower", "Hold", true)
				s.act("Desk", "Hold", true)
				s.step()
			end
			if s.game.result == "Win" then
				wins += 1
				quick += if s.clock - 100 < 60 then 1 else 0
			end
		end
		t.ok(quick <= SEEDS * 0.02, `{quick} of {SEEDS} won inside a minute`)
		t.ok(wins <= SEEDS * 0.1, `{wins} of {SEEDS} won at all`)
	end)

	t.test("dead air: a wrong channel costs once, is crossed out, and EON's is named", function()
		local s = begin(12)
		s.to("Name")
		local ends = s.game.endsAt
		t.ok(s.act("Desk", "Pick", s.game.fake))
		t.eq(s.game.endsAt, ends - R.WRONG_COST)
		t.eq(s.game.news.kind, "Fake")
		for index = 1, 4 do
			t.ok(not s.act("Desk", "Pick", index), "a second press right after")
		end
		s.run(R.WRONG_REST + 0.2)
		t.ok(not s.act("Desk", "Pick", s.game.fake), "the same one again")
		t.eq(s.game.endsAt, ends - R.WRONG_COST)
		t.ok(s.act("Desk", "Pick", s.game.answer))
		t.eq(s.game.step, "Send")
	end)

	t.test("dead air: letting go starts the sending again, and time running out loses", function()
		local s = begin(12)
		s.to("Send")
		local function both(seconds)
			for _ = 1, math.round(seconds / TICK) do
				s.act("Tower", "Hold", true)
				s.act("Desk", "Hold", true)
				s.step()
			end
		end
		both(R.SEND_SECONDS - 0.5)
		s.act("Desk", "Hold", false)
		s.step()
		t.eq(s.game.sendingAt, 0)
		both(R.SEND_SECONDS - 0.5)
		t.eq(s.game.result, "")
		both(1)
		t.eq(s.game.result, "Win")

		s = begin(12)
		s.run(R.SECONDS + 0.3)
		t.eq(s.game.result, "Lose")
		t.ok(not s.act("Tower", "Breaker"), "over is over")
	end)

	t.test("dead air: whoever is sending as the clock runs out may finish", function()
		local s = begin(12)
		s.to("Send")
		s.game.endsAt = s.clock + 1
		for _ = 1, 40 do
			s.act("Tower", "Hold", true)
			s.act("Desk", "Hold", true)
			s.step()
		end
		t.eq(s.game.result, "Win")
	end)

	t.test("dead air: a partner who leaves at any step leaves a handset, and it can still be won", function()
		for _, step in { "There", "Power", "LineUp", "Name", "Send" } do
			for _, crew in { 2, 4 } do
				local s = begin(31, crew)
				if step ~= "There" then
					s.to(step)
				end
				s.who = ALONE
				s.step()
				t.ok(s.see("Tower").handset, step)
				play(s, 0.3, 200)
				t.eq(s.game.result, "Win", `{step}, was {crew}`)
			end
		end
	end)

	t.test("dead air: somebody who joins in the middle takes nothing away", function()
		for _, step in { "There", "Power", "LineUp", "Name", "Send" } do
			local s = begin(31, 1)
			if step ~= "There" then
				s.to("Power")
				s.act("Tower", if step == "Power" then "" else "Breaker")
			end
			-- They wander past the desk, and six more come.
			for _, who in { { crew = 2, desk = false, tower = true }, { crew = 2, desk = true, tower = true }, { crew = 8, desk = false, tower = true } } do
				s.who = who
				s.step()
				t.ok(s.see("Tower").handset and s.see("Tower").way, step)
				t.eq(s.game.emptyAt, 0, "nobody has to feed it now")
			end
			s.who = ALONE
			play(s, 0.3, 200)
			t.eq(s.game.result, "Win", step)
		end
	end)

	t.test("dead air: a death only stops the clock for nobody", function()
		-- The dead are still in the crew: no handset, and everything waits as it was.
		local s = begin(31)
		s.to("LineUp")
		s.act("Tower", "Turn", 1)
		s.who = { crew = 2, desk = true, tower = false }
		s.run(R.HOLD_BEAT + 0.2)
		local turn = s.game.turn
		s.run(3)
		t.eq(s.game.turn, turn, "a wheel nobody holds stands still")
		t.eq(s.game.isHandset, false)
		s.who = PAIR
		play(s, 0.3, 200)
		t.eq(s.game.result, "Win")
	end)

	t.test("dead air: four feed the antenna. Dark, nothing works. With three it stops", function()
		local s = begin(8, 4)
		s.to("LineUp")
		s.run(R.FEED_SECONDS + 0.2)
		t.ok(s.see("Desk").isDark)
		t.eq(s.see("Desk").signal, 0)
		t.ok(not s.act("Tower", "Turn", 1))
		t.ok(DeadAir.feed(s.game, s.clock))
		t.ok(not s.see("Desk").isDark)
		t.ok(s.act("Tower", "Turn", 1))
		s.run(R.FEED_SECONDS + 0.2)
		t.ok(s.see("Tower").isDark)
		s.who = { crew = 3, desk = true, tower = true }
		s.step()
		t.ok(not s.see("Tower").isDark, "nobody left to feed it")
		t.ok(not DeadAir.feed(s.game, s.clock))
		for crew = 1, 3 do
			t.eq(DeadAir.new(1, crew, 0).isFed, false)
		end
	end)

	t.test("dead air: the drones that come, by the size of the crew", function()
		for crew, wanted in { "Spy", "Bomber", "Bomber,Spy,Bomber", "Bomber,Spy,Bomber" } do
			local s = begin(8, crew)
			s.to("Name")
			s.act(if crew == 1 then "Tower" else "Desk", "Pick", s.game.answer)
			s.step()
			t.eq(table.concat(s.wants, ","), wanted, `{crew} players`)
		end
		local s = begin(8)
		s.to("Send")
		s.run(R.BOMBER_EVERY + 0.2)
		t.eq(table.concat(s.wants, ","), "Bomber,Bomber", "another one if they take that long")
	end)

	t.test("dead air: a bomb costs time and the sending, never twice at once, never for one alone", function()
		local s = begin(8)
		t.ok(not DeadAir.bomb(s.game, s.clock), "nothing to hit yet")
		s.to("Send")
		s.act("Tower", "Hold", true)
		s.act("Desk", "Hold", true)
		s.step()
		local ends = s.game.endsAt
		t.ok(DeadAir.bomb(s.game, s.clock))
		t.ok(not DeadAir.bomb(s.game, s.clock + 0.5))
		t.eq(s.game.endsAt, ends - R.BOMB_COST)
		t.eq(s.game.sendingAt, 0)
		local alone = begin(8, 1)
		alone.to("LineUp")
		t.ok(not DeadAir.bomb(alone.game, alone.clock))
	end)

	t.test("dead air: words are from the list in front of them, and saying the plate is telling", function()
		local s = begin(8)
		s.to("Name")
		local name = DeadAir.plate(s.game)
		t.ok(not s.act("Desk", "Say", name), "the desk cannot say what it does not see")
		t.ok(not s.act("Tower", "Say", "hello"))
		t.ok(s.act("Tower", "Say", name))
		t.eq(s.see("Desk").said.word, name)
		for _, step in DeadAir.STEPS do
			for _, side in { "", "Desk", "Tower" } do
				for _, handset in { true, false } do
					local picture = { step = step, handset = handset, result = "", plate = "X" }
					local goal = DeadAir.goal(picture, side)
					t.ok(#goal > 0 and #goal <= 60, `{step} {side}: {goal}`)
					for _, order in { "Go", "Hold", "Turn", "Tell", "Ask", "Read", "Pick", "Feed", "Cover" } do
						t.ok(goal:match("^%a+") ~= order and not goal:find(`%. {order} `), `an order: {goal}`)
					end
					t.ok(#DeadAir.words(picture, side) <= 5)
				end
			end
		end
	end)

	-- THE SERVER ----------------------------------------------------------------
	local DESK = V(33, 30, 26)
	local TOWER = V(80, 3, 135)

	local function control(world, at)
		local c = { at = at, prompt = world.new("ProximityPrompt"), log = {} }
		c.prompt.Enabled = false
		function c.set(value)
			table.insert(c.log, value)
		end
		return c
	end

	local function server(count, extra)
		local world = Pretend.new(".")
		local s = { world = world, crew = {}, drones = {}, strikes = 0, ends = {}, knocks = 0, lamps = {} }
		for index = 1, count do
			s.crew[index] = world.addPlayer("P" .. index, index)
		end
		s.round = world.new("Folder", "Round")
		s.works = {
			standAt = TOWER,
			reach = 14,
			breaker = control(world, TOWER + V(-4, 0, 0)),
			turn = control(world, TOWER + V(4, 0, 3)),
			tilt = control(world, TOWER + V(4, 0, -3)),
			key = control(world, TOWER + V(0, 0, 6)),
			plate = { at = TOWER + V(0, 2, -6), set = function(name)
				s.plate = name
			end },
			knock = function()
				s.knocks += 1
			end,
			setPower = function(isOn)
				table.insert(s.lamps, isOn)
			end,
		}
		s.server = world.load("src/server/DeadAir")
		s.server.setup(s.round)
		s.rules = {
			works = s.works,
			desk = DESK,
			seed = 77,
			drone = function(kind, at)
				table.insert(s.drones, kind)
				s.droneAt = at
			end,
			strike = function()
				s.strikes += 1
			end,
			onEnd = function(isWin)
				table.insert(s.ends, isWin)
			end,
		}
		for key, value in extra or {} do
			s.rules[key] = value
		end
		function s.read()
			local text_ = s.round:GetAttribute("Tower")
			return if text_ == "" then nil else serde.decode("json", text_)
		end
		function s.run(seconds, also)
			for _ = 1, math.round(seconds / TICK) do
				world.run(TICK, TICK)
				if also then
					also()
				end
				s.server.step()
			end
		end
		function s.goTo(index, at)
			s.crew[index].Character.HumanoidRootPart.Position = at
		end
		function s.ask(index, action, value)
			s.round.DeadAirAction.OnServerEvent:Fire(s.crew[index], action, value)
		end
		-- Player 1 is the desk, 2 the tower. Alone, 1 is the tower.
		function s.play(limit)
			local tower, desk = if s.crew[2] then 2 else 1, 1
			s.run(limit, function()
				local picture = s.read()
				if not picture or picture.result ~= "" then
					return
				end
				local both = picture.desk
				if picture.step == "Power" then
					s.works.breaker.prompt.Triggered:Fire(s.crew[tower])
				elseif picture.step == "LineUp" then
					s.ask(tower, "Turn", both.way.turn)
					s.ask(tower, "Tilt", both.way.tilt)
				elseif picture.step == "Name" then
					s.ask(desk, "Pick", table.find(both.channels, picture.tower.plate))
				elseif picture.step == "Send" then
					s.ask(tower, "Hold", true)
					s.ask(desk, "Hold", true)
				end
			end)
		end
		return s
	end

	t.test("dead air server: two players from start to end, and the tower follows", function()
		local s = server(2)
		t.eq(s.round:GetAttribute("Tower"), "", "nothing until it starts")
		s.server.start(s.rules)
		t.eq(s.read().step, "There")
		t.ok(#s.plate > 4)
		t.ok(not s.works.turn.prompt.Enabled and not s.works.breaker.prompt.Enabled)
		s.goTo(1, DESK)
		s.run(0.3)
		t.eq(s.read().step, "There", "one of the two is not enough")
		t.eq(s.read().crew.desk[1], 1)
		s.goTo(2, TOWER)
		s.run(0.2)
		t.eq(s.read().step, "Power")
		t.ok(s.works.breaker.prompt.Enabled)
		t.eq(s.works.breaker.prompt.HoldDuration, R.BREAKER_HOLD)
		for _, name in { "turn", "tilt", "key" } do
			t.eq(s.works[name].prompt.HoldDuration, 0, `{name}: one press opens the panel`)
		end
		s.play(60)
		t.eq(s.server.result(), "Win")
		t.eq(#s.ends, 1, "told once")
		t.eq(s.ends[1], true)
		t.eq(s.knocks, 1)
		t.eq(table.concat(s.drones, ","), "Bomber")
		t.eq(s.droneAt, TOWER)
		t.eq(s.strikes, 0, "both are away from the base")
		t.ok(#s.works.turn.log > 10 and #s.works.tilt.log > 5, "the wheels moved")
		t.eq(s.works.key.log[#s.works.key.log], true)
		t.ok(not s.server.isRunning())
		s.server.stop()
		t.eq(s.round:GetAttribute("Tower"), "")
		t.eq(s.lamps[#s.lamps], true, "won, it stays lit")
		for _, name in { "breaker", "turn", "tilt", "key" } do
			t.ok(not s.works[name].prompt.Enabled, name)
		end
		t.eq(s.world.services.Workspace:FindFirstChild("DeadAirDesk"), nil)
	end)

	t.test("dead air server: one player, start to end", function()
		local s = server(1)
		s.server.start(s.rules)
		s.goTo(1, TOWER)
		s.play(60)
		t.eq(s.server.result(), "Win")
		t.eq(table.concat(s.drones, ","), "Spy")
	end)

	t.test("dead air server: far away, dead or at the wrong end counts for nothing", function()
		local s = server(3)
		s.server.start(s.rules)
		s.goTo(1, DESK)
		s.goTo(2, TOWER)
		s.run(0.2)
		s.works.breaker.prompt.Triggered:Fire(s.crew[3])
		s.run(0.2)
		t.eq(s.read().step, "Power", "from the hall")
		s.works.breaker.prompt.Triggered:Fire(s.crew[2])
		s.run(0.2)
		t.eq(s.read().step, "LineUp")
		local was = s.read().tower.turn
		s.ask(3, "Turn", 1)
		s.ask(1, "Turn", 1)
		s.run(0.4)
		t.eq(s.read().tower.turn, was, "from the desk and from the hall")
		s.crew[2].Character.Humanoid.Health = 0
		s.ask(2, "Turn", 1)
		s.run(0.4)
		t.eq(s.read().tower.turn, was, "from the floor")
		t.eq(s.read().manned.tower, false)
		s.crew[2].Character.Humanoid.Health = 100
		-- However often it is asked, it turns no faster.
		local way = if was > 0 then -1 else 1
		s.run(1, function()
			for _ = 1, 20 do
				s.ask(2, "Turn", way)
			end
		end)
		t.ok(math.abs(s.read().tower.turn - was) <= R.TURN_SPEED + 2, "too fast")
		-- Letting go is heard at once, even right after.
		s.ask(2, "Turn", way)
		s.ask(2, "Turn", 0)
		local at = s.read().tower.turn
		s.run(0.5)
		t.eq(s.read().tower.turn, at)
		for _, bad in { false, {}, "Open", 5 } do
			s.ask(2, bad, bad)
		end
	end)

	t.test("dead air server: a partner who leaves, one who has no body, and one who joins", function()
		local s = server(2)
		s.server.start(s.rules)
		s.goTo(1, DESK)
		s.goTo(2, TOWER)
		s.run(0.2)
		s.works.breaker.prompt.Triggered:Fire(s.crew[2])
		s.run(0.2)
		s.crew[1].Character = nil
		s.run(0.3)
		t.eq(s.read().handset, false, "waiting to come back")
		table.remove(s.world.players, 1)
		s.run(0.2)
		t.ok(s.read().handset)
		local joined = s.world.addPlayer("Late", 9)
		joined.Character = nil
		s.run(0.3)
		table.remove(s.crew, 1)
		s.play(60)
		t.eq(s.server.result(), "Win")
	end)

	t.test("dead air server: four feed it from the power house, five get strikes at the base", function()
		local s = server(5)
		s.server.start(s.rules)
		local feed = s.world.services.Workspace:FindFirstChild("DeadAirFeed").ProximityPrompt
		local Base = s.world.load("src/shared/Base")
		s.goTo(1, DESK)
		s.goTo(2, TOWER)
		s.goTo(4, Base.standAt(Base.Consoles.POWER))
		s.run(0.2)
		t.ok(not feed.Enabled, "nothing to feed yet")
		s.works.breaker.prompt.Triggered:Fire(s.crew[2])
		s.run(0.2)
		t.ok(feed.Enabled)
		s.run(R.FEED_SECONDS + 0.5)
		t.ok(s.read().isDark)
		t.eq(s.lamps[#s.lamps], false)
		feed.Triggered:Fire(s.crew[5])
		s.run(0.2)
		t.ok(s.read().isDark, "from the hall")
		feed.Triggered:Fire(s.crew[4])
		s.run(0.2)
		t.ok(not s.read().isDark)
		t.eq(s.lamps[#s.lamps], true)
		t.eq(s.strikes, 1)
		s.run(R.STRIKE_GAP)
		t.eq(s.strikes, 2)
		s.server.bombed()
		s.run(0.1)
		t.eq(s.read().news.kind, "Bomb")
	end)

	t.test("dead air server: nothing but the tower is needed, and time running out loses", function()
		local s = server(2)
		s.server.start({ works = s.works, desk = DESK })
		s.run(R.SECONDS + 0.5)
		t.eq(s.server.result(), "Lose")
		s.server.stop()
		t.eq(s.lamps[#s.lamps], false)
		-- Once more in the same server.
		s.server.start(s.rules)
		t.eq(s.read().id, 2)
		t.eq(s.read().step, "There")
		s.server.stop()
		s.server.step()
		s.ask(1, "Turn", 1)
		s.server.bombed()
		t.eq(s.server.result(), "")
	end)

	t.test("dead air server: the prompts open the screen of the one who pressed", function()
		local s = server(2)
		s.server.start(s.rules)
		s.goTo(1, DESK)
		s.goTo(2, TOWER)
		s.run(0.2)
		s.works.breaker.prompt.Triggered:Fire(s.crew[2])
		s.run(0.2)
		s.works.turn.prompt.Triggered:Fire(s.crew[2])
		s.world.services.Workspace:FindFirstChild("DeadAirDesk").ProximityPrompt.Triggered:Fire(s.crew[1])
		local sent = s.world.toClients
		t.eq(#sent, 2)
		t.eq(sent[1].player, s.crew[2])
		t.eq(sent[1].args[2], "Tower")
		t.eq(sent[2].player, s.crew[1])
		t.eq(sent[2].args[2], "Desk")
	end)

	-- THE SCREENS ----------------------------------------------------------------
	local Key = roblox.Enum.KeyCode
	local PLACE = { x = 80, y = 3, z = 135 }
	local PLACES = { desk = { x = 33, y = 30, z = 26 }, power = PLACE }
	for _, name in { "tower", "breaker", "turn", "tilt", "key", "plate" } do
		PLACES[name] = PLACE
	end

	local function screens(side, seed, crew, isOff)
		local world = Pretend.new(".")
		world.stubs["src/shared/Config"] = { BiggerBase = not isOff }
		world.stubs["src/client/DutyHud"] = { place = function(way)
			return way
		end }
		local s = { world = world, heard = {}, sent = {}, base = begin(seed, crew) }
		world.stubs["src/client/Sounds"] = { play = function(name)
			s.heard[name] = (s.heard[name] or 0) + 1
		end }
		local me = world.addPlayer("Me", 1)
		s.me = me
		world.services.Players.LocalPlayer = me
		me.Character.HumanoidRootPart.Position = if side == "Desk" then DESK else TOWER
		local camera = world.new("Camera")
		camera.ViewportSize = roblox.Vector2.new(1280, 720)
		camera.WorldToViewportPoint = function()
			return V(400, 300, 10)
		end
		world.services.Workspace.CurrentCamera = camera
		s.round = world.new("Folder", "Round")
		s.round:SetAttribute("Tower", "")
		local remote = world.new("RemoteEvent", "DeadAirAction")
		remote.Parent = s.round
		remote.OnServerEvent:Connect(function(_, action, extra)
			table.insert(s.sent, { action = action, extra = extra })
			DeadAir.act(s.base.game, side, action, extra, s.base.clock)
			s.share()
		end)
		function s.share()
			local g = s.base.game
			local picture = DeadAir.share(g, s.base.clock)
			picture.id = 1
			picture.crew = { desk = if side == "Desk" then { 1 } else {}, tower = if side == "Tower" then { 1 } else {} }
			picture.places = PLACES
			s.round:SetAttribute("Tower", world.services.HttpService:JSONEncode(picture))
		end
		-- The rules' clock and the pretend world's go together.
		function s.run(seconds)
			for _ = 1, math.round(seconds / TICK) do
				world.run(TICK, 0.05)
				s.base.step()
				s.share()
			end
		end
		function s.sync()
			local by = world.clock - s.base.clock
			local g = s.base.game
			s.base.clock += by
			g.endsAt += by
			g.at += by
			g.bomberAt += by
		end
		function s.gui(name)
			return me.PlayerGui:FindFirstChild(name)
		end
		function s.find(name, root)
			for _, inst in (root or s.gui("DeadAirPanel")):GetDescendants() do
				if inst.Name == name then
					return inst
				end
			end
			return nil
		end
		function s.words(root)
			local list = {}
			for _, inst in root:GetDescendants() do
				if (inst.ClassName == "TextLabel" or inst.ClassName == "TextButton") and inst.Text ~= "" then
					table.insert(list, inst.Text)
				end
			end
			return table.concat(list, "|")
		end
		function s.open()
			remote.OnClientEvent:Fire("Open", side)
		end
		function s.down(name)
			s.finger = { UserInputType = roblox.Enum.UserInputType.Touch }
			s.find(name).InputBegan:Fire(s.finger)
		end
		function s.up()
			world.services.UserInputService.InputEnded:Fire(s.finger)
		end
		function s.key(code, isUp)
			world.services.UserInputService[if isUp then "InputEnded" else "InputBegan"]:Fire({ KeyCode = code })
		end
		world.load("src/client/DeadAirHud").start(s.round)
		return s
	end

	t.test("dead air screens: without the bigger base there is nothing", function()
		local s = screens("Desk", 5, 2, true)
		s.share()
		s.run(0.2)
		t.eq(s.gui("DeadAirHud"), nil)
	end)

	t.test("dead air screens: the strip says how it stands, and goes away with the mission", function()
		local s = screens("Tower", 5)
		s.world.run(0.1)
		t.ok(not s.gui("DeadAirHud").Enabled)
		s.base.to("Power")
		s.sync()
		s.share()
		s.run(0.2)
		t.ok(s.gui("DeadAirHud").Enabled)
		t.eq(s.find("Goal", s.gui("DeadAirHud")).Text, "The breaker will not stay on by itself.")
		t.ok(s.find("Marker1", s.gui("DeadAirMarkers")).Visible)
		t.eq(s.find("Note", s.gui("DeadAirMarkers")).Text, "BREAKER")
		s.round:SetAttribute("Tower", "")
		s.world.run(0.1)
		t.ok(not s.gui("DeadAirHud").Enabled)
		t.ok(not s.find("Marker1", s.gui("DeadAirMarkers")).Visible)
	end)

	t.test("dead air screens: a held wheel asks until it is let go, by finger and by key", function()
		local s = screens("Tower", 5)
		s.base.to("LineUp")
		s.sync()
		s.share()
		s.open()
		t.eq(s.me:GetAttribute("InPanel"), true)
		s.down("LEFT")
		s.run(1)
		local count = #s.sent
		t.ok(count >= 5, `{count} beats`)
		t.eq(s.sent[count].action, "Turn")
		t.eq(s.sent[count].extra, -1)
		s.up()
		t.eq(s.sent[#s.sent].extra, 0)
		count = #s.sent
		s.run(0.5)
		t.eq(#s.sent, count, "still asking")
		s.key(Key.W)
		t.eq(s.sent[#s.sent].action, "Tilt")
		t.eq(s.sent[#s.sent].extra, 1)
		-- Dying with a hand on it lets go too, and gives the walking back.
		s.me.Character.Humanoid.Died:Fire()
		t.eq(s.gui("DeadAirPanel"), nil)
		t.eq(s.sent[#s.sent].extra, 0)
		t.eq(s.me:GetAttribute("InPanel"), nil)
	end)

	t.test("dead air screens: the desk says which way and has no wheel, the tower the other way round", function()
		for _, step in { "LineUp", "Name", "Send" } do
			for _, side in { "Desk", "Tower" } do
				local s = screens(side, 5)
				s.base.to(step)
				s.sync()
				s.share()
				s.open()
				s.run(0.2)
				local isDesk = side == "Desk"
				t.eq(s.find("Signal") ~= nil, isDesk, `{step} {side}: signal`)
				t.eq(s.find("Channel1") ~= nil, isDesk, `{step} {side}: channels`)
				t.eq(s.find("Plate") ~= nil, not isDesk, `{step} {side}: plate`)
				for _, name in { "LineUp", "Name", "Send" } do
					t.eq(s.find(name).Visible, name == step, `{step} {side}: {name}`)
				end
				if step == "LineUp" and isDesk then
					local way = s.base.see("Desk").way
					t.eq(s.find("Wayturn").Text, ({ [-1] = "LEFT", [0] = "GOOD", [1] = "RIGHT" })[way.turn])
					t.eq(s.find("Waytilt").Text, ({ [-1] = "DOWN", [0] = "GOOD", [1] = "UP" })[way.tilt])
				elseif step == "Name" and not isDesk then
					t.eq(s.find("Plate").Text, DeadAir.plate(s.base.game))
				end
			end
		end
	end)

	t.test("dead air screens: a channel takes two presses, and EON's mark is shown as if it were true", function()
		local s = screens("Desk", 5)
		s.base.to("Name")
		s.sync()
		s.share()
		s.open()
		local g = s.base.game
		t.ok(string.find(s.words(s.find("Channel" .. g.fake)), "VERIFIED"), "the mark")
		s.find("Use").Activated:Fire()
		t.eq(#s.sent, 0, "nothing marked yet")
		s.find("Channel" .. g.fake).Activated:Fire()
		t.eq(#s.sent, 0, "only marked")
		s.find("Use").Activated:Fire()
		t.eq(s.sent[1].extra, g.fake)
		t.ok(string.find(s.words(s.find("Channel" .. g.fake)), "NOT IT"), "crossed out")
		t.eq(s.heard.Bad, 1)
		s.run(R.WRONG_REST + 0.2)
		s.find("Channel" .. g.answer).Activated:Fire()
		s.find("Use").Activated:Fire()
		t.eq(g.step, "Send")
		t.ok(s.find("Send").Visible)
	end)

	t.test("dead air screens: the handset has both halves, and wins alone to the card", function()
		local s = screens("Tower", 5, 1)
		s.base.to("LineUp")
		s.sync()
		s.share()
		s.open()
		t.ok(s.find("Signal") and s.find("LEFT") and s.find("Channel1"))
		s.base.to("Name")
		s.share()
		t.ok(string.find(s.words(s.find("Name")), DeadAir.plate(s.base.game), 1, true))
		s.find("Channel" .. s.base.game.answer).Activated:Fire()
		s.key(Key.Space)
		s.key(Key.Space, true)
		t.eq(s.base.game.step, "Send")
		s.key(Key.Space)
		s.run(R.SEND_SECONDS + 0.4)
		t.eq(s.base.game.result, "Win")
		t.ok(s.gui("DeadAirCard").Enabled)
		t.eq(s.find("CardTitle", s.gui("DeadAirCard")).Text, "COMMS ARE BACK")
		s.world.run(1.2)
		t.eq(s.gui("DeadAirPanel"), nil, "it closes by itself")
		s.world.run(4)
		t.ok(not s.gui("DeadAirCard").Enabled)
	end)

	t.test("dead air screens: the partner leaves with the panel open, and it becomes the handset", function()
		local s = screens("Tower", 5)
		s.base.to("LineUp")
		s.sync()
		s.share()
		s.open()
		t.eq(s.find("Signal"), nil)
		s.base.who = ALONE
		s.run(0.2)
		t.ok(s.find("Signal") and s.find("LEFT"))
		t.eq(s.me:GetAttribute("InPanel"), true)
	end)

	t.test("dead air screens: a word goes out with one press and is big at the other end", function()
		local s = screens("Tower", 5)
		s.base.to("Name")
		s.sync()
		s.share()
		s.open()
		s.find("Word1").Activated:Fire()
		t.eq(s.sent[1].action, "Say")
		t.eq(s.sent[1].extra, DeadAir.plate(s.base.game))
		t.eq(s.find("Heard"), nil, "their own word")
		s.base.act("Desk", "Say", "AGAIN")
		s.share()
		t.eq(s.words(s.find("Heard")), "AGAIN")
		s.world.run(3)
		t.eq(s.find("Heard"), nil)
	end)
end
