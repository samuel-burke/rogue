--!nocheck
-- The days as the server runs them (src/server/DayFilms.luau) and the sky that
-- goes with them (src/client/DaySky.luau).

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")

local function setup(players)
	local world = Pretend.new(".")
	for slot = 1, players do
		world.addPlayer(`P{slot}`, slot)
	end
	local round = world.new("Folder", "Round")
	local remote = world.new("RemoteEvent", "SkipScene")
	remote.Parent = round
	local films = world.load("src/server/DayFilms")
	films.setup(round)
	local s = { world = world, round = round, films = films, remote = remote }
	function s.film()
		local shared = round:GetAttribute("DayFilm")
		return if shared == "" then nil else world.services.HttpService:JSONDecode(shared)
	end
	-- Runs one of the waits, and says when it was over.
	function s.wait(which)
		local result = {}
		world.spawn(function()
			result.took = films[which]()
			result.at = world.clock
		end)
		return result
	end
	return s
end

return function(t)
	t.test("a night and a morning play one after the other, and the day goes up", function()
		local s = setup(1)
		s.films.newGame()
		t.eq(s.round:GetAttribute("Day"), 1)
		s.films.finish({ isWin = false, wins = 0, losses = 1, stage = 1, dead = { "FOOD" } })
		local night = s.wait("night")
		local film = s.film()
		t.eq(film.kind, "Night")
		t.eq(film.shots[1].words, "FOOD is dead. The other four are yours.")
		t.eq(film.dead[1], "FOOD")
		t.eq(film.startsAt, s.world.clock)
		s.world.run(7)
		t.eq(night.at, nil, "eight seconds")
		s.world.run(1.5)
		t.ok(night.took ~= nil)
		t.eq(s.film(), nil)
		t.eq(s.round:GetAttribute("Day"), 1, "still the same day in the break")
		local morning = s.wait("morning")
		film = s.film()
		t.eq(s.round:GetAttribute("Day"), 2)
		t.eq(film.shots[1].title, "DAY 2")
		t.eq(film.shots[2].picture, "News1", "stage 1 was reached on day 1")
		s.world.run(8)
		t.ok(morning.took ~= nil)
		-- Asked again, there is nothing.
		t.ok(s.wait("night").took == 0 and s.wait("morning").took == 0)
		t.eq(s.round:GetAttribute("Day"), 2)
	end)

	t.test("it ends as soon as everybody has skipped it, and not before", function()
		local s = setup(2)
		s.films.newGame()
		s.films.finish({ isWin = true, wins = 1, losses = 0, stage = 0, dead = {} })
		local night = s.wait("night")
		local id = s.film().id
		s.world.run(1)
		s.remote.OnServerEvent:Fire(s.world.players[1], id)
		s.remote.OnServerEvent:Fire(s.world.players[2], 1) -- an old story scene
		s.world.run(1)
		t.eq(night.at, nil)
		s.remote.OnServerEvent:Fire(s.world.players[2], id)
		s.world.run(0.5)
		t.ok(night.took ~= nil and night.took < 3)
	end)

	t.test("no film before the finale or an ending, and a new game starts clean", function()
		for _, last in { { wins = 4, losses = 0, stage = 2 }, { wins = 1, losses = 3, stage = 2 }, { wins = 1, losses = 1, stage = 6 } } do
			local s = setup(1)
			s.films.newGame()
			s.films.finish({ isWin = true, wins = last.wins, losses = last.losses, stage = last.stage, dead = {} })
			t.eq(s.wait("night").took, 0)
			t.eq(s.wait("morning").took, 0)
			s.films.stop()
			t.eq(s.round:GetAttribute("Day"), 0)
		end
		local s = setup(1)
		local seen = {}
		for _ = 1, 2 do
			s.films.newGame()
			s.films.finish({ isWin = true, wins = 1, losses = 0, stage = 0, dead = {} })
			s.wait("night")
			table.insert(seen, s.film().shots[2].picture)
			s.world.run(9)
			s.wait("morning")
			table.insert(seen, s.film().shots[2].picture)
			s.world.run(9)
		end
		t.eq(table.concat(seen, " "), "Held1 Calm1 Held1 Calm1")
	end)

	t.test("what EON takes in a break is news the morning after the next day", function()
		local s = setup(1)
		s.films.newGame()
		s.films.finish({ isWin = true, wins = 1, losses = 0, stage = 1, dead = {} })
		s.films.finish({ isWin = true, wins = 2, losses = 0, stage = 2, dead = {} })
		s.wait("morning")
		t.eq(s.film().shots[2].picture, "News2")
	end)

	t.test("the night, then the card with READY, then the morning, with nothing in between", function()
		local s = setup(2)
		local round, world = s.round, s.world
		local Break = world.load("src/server/Break")
		Break.start(round)
		s.films.newGame()
		s.films.finish({ isWin = true, wins = 1, losses = 0, stage = 0, dead = {} })
		-- As the loop in init.server.luau has it.
		local isOver = false
		world.spawn(function()
			s.films.night()
			Break.run({ number = 1, isWin = true, wins = 1, losses = 0, need = 4, allowed = 3 }, 15)
			s.films.morning()
			isOver = true
		end)
		t.eq(s.film().kind, "Night")
		t.eq(round:GetAttribute("Break"), "", "the card waits for the night")
		world.run(9)
		t.eq(s.film(), nil)
		t.eq(world.services.HttpService:JSONDecode(round:GetAttribute("Break")).number, 1)
		t.eq(round:GetAttribute("Day"), 1)
		for _, player in world.players do
			round.BreakReady.OnServerEvent:Fire(player)
		end
		world.run(1)
		t.eq(round:GetAttribute("Break"), "")
		t.eq(s.film().shots[1].title, "DAY 2")
		t.eq(round:GetAttribute("Day"), 2)
		for _, player in world.players do
			s.remote.OnServerEvent:Fire(player, s.film().id)
		end
		world.run(0.5)
		t.ok(isOver, "the next round as soon as both have skipped")

		-- The loop itself cannot run here, so at least its order is held.
		local loop = fs.readFile("src/server/init.server.luau")
		local at = 1
		for _, call in { "DayFilms.newGame()", "DayFilms.night()", "Break.run({", "DayFilms.morning()", "DayFilms.finish({", "DayFilms.stop()" } do
			local found = string.find(loop, call, at, true)
			t.ok(found ~= nil, `{call} is not where it was`)
			at = found
		end
	end)

	-- THE SKY ------------------------------------------------------------------------

	local function sky(attributes)
		local world = Pretend.new(".")
		local lighting = world.new("Lighting", "Lighting")
		world.services.Lighting = lighting
		lighting.ClockTime, lighting.Brightness = 2.2, 4
		local haze = world.new("Atmosphere", "Haze")
		haze.Color, haze.Decay = roblox.Color3.new(0.3, 0.4, 0.6), roblox.Color3.new(0.1, 0.2, 0.3)
		haze.Parent = lighting
		local round = world.new("Folder", "Round")
		for key, value in attributes do
			round:SetAttribute(key, value)
		end
		local module = world.load("src/client/DaySky")
		module.start(round)
		return { world = world, round = round, lighting = lighting, haze = haze, module = module }
	end

	t.test("a day goes from first light to dark while the fight lasts, and never back", function()
		local s = sky({ Day = 1, State = "Quiet", Scene = "", DayFilm = "" })
		s.world.run(4)
		t.ok(math.abs(s.lighting.ClockTime - 5.2) < 0.01, "the first day starts before the sun")
		s.round:SetAttribute("State", "Assault")
		s.round:SetAttribute("EndsAt", s.world.clock + 150)
		local last = s.lighting.ClockTime
		for step = 1, 10 do
			s.world.run(15)
			t.ok(s.lighting.ClockTime >= last, `later at {step}`)
			last = s.lighting.ClockTime
			if step == 4 then
				-- The clock was put back a little: more time to fight in.
				s.round:SetAttribute("EndsAt", s.round:GetAttribute("EndsAt") + 5)
			end
		end
		t.ok(last > 20 and last < 21.7, `dark at the end: {last}`)
		s.round:SetAttribute("State", "Result")
		s.world.run(3)
		t.ok(math.abs(s.lighting.ClockTime - 21.6) < 0.01)
		s.round:SetAttribute("State", "Quiet")
		s.world.run(6)
		t.ok(math.abs(s.lighting.ClockTime - 2.2) < 0.01, "the night in between")
		t.eq(s.lighting.Brightness, 4)
		t.eq(s.haze.Color, roblox.Color3.new(0.3, 0.4, 0.6), "the haze the place has")
		s.round:SetAttribute("DayFilm", "{}")
		s.round:SetAttribute("Day", 2)
		s.world.run(0.5)
		t.ok(math.abs(s.lighting.ClockTime - 6.4) < 0.01, "morning, behind the film")
	end)

	t.test("no days, a story scene and the finale are the night the game always had", function()
		for _, how in { { Day = 0, State = "Quiet" }, { State = "Quiet" }, { Day = 4, State = "Finale" }, { Day = 1, State = "Quiet", Scene = "{}" } } do
			local s = sky(how)
			s.world.run(5)
			t.eq(s.lighting.ClockTime, 2.2)
		end
		-- The result of the finale too.
		local s = sky({ Day = 4, State = "Finale" })
		s.world.run(1)
		s.round:SetAttribute("State", "Result")
		s.world.run(2)
		t.eq(s.lighting.ClockTime, 2.2)
	end)

	t.test("somebody who joins half way sees about half a day", function()
		local s = sky({ Day = 3, State = "Assault" })
		s.round:SetAttribute("EndsAt", s.world.clock + 75)
		s.world.run(20)
		t.ok(s.lighting.ClockTime > 13 and s.lighting.ClockTime < 17, tostring(s.lighting.ClockTime))
	end)

	t.test("the sky has no jump in it", function()
		local world = Pretend.new(".")
		world.services.Lighting = world.new("Lighting", "Lighting")
		local module = world.load("src/client/DaySky")
		local before = module.at(0)
		for hour = 0.1, 24, 0.1 do
			local now = module.at(hour)
			t.ok(math.abs(now.bright - before.bright) < 0.2 and math.abs(now.exposure - before.exposure) < 0.05, `at {hour}`)
			before = now
		end
	end)
end
