--!nocheck
-- The missiles (src/shared/Silo.luau): the rules, a hunting day, the last night, and
-- what every screen is told.

local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local seeded = require("./support/random")
local HuntDay = require("../src/shared/HuntDay")
local LastNight = require("../src/shared/LastNight")
local Silo = require("../src/shared/Silo")

return function(t)
	t.test("not before EON has most of the rest, and sooner on a later day", function()
		local silo = Silo.new()
		Silo.waited(silo)
		t.eq(Silo.isNext(silo, 3, 1), false)
		t.eq(Silo.isNext(silo, 4, 1), true)
		t.eq(Silo.isNext(silo, 1, 2), false)
		t.eq(Silo.isNext(silo, 1, 3), true)
		t.eq(Silo.isNext(silo, 0, 3), false)
		t.eq(Silo.isNext(silo, 0, 9), true)
	end)

	t.test("the doors, then the code, then the count, and each try is harder and shorter", function()
		local silo = Silo.new()
		t.eq(Silo.lost(silo), "Open")
		t.eq(Silo.isNext(silo, 4, 4), false) -- one wave of something else between
		Silo.waited(silo)
		t.eq(Silo.isNext(silo, 0, 1), true) -- and now it does not matter what it holds
		t.eq(Silo.lost(silo), "Count")
		local last
		for try = 1, #Silo.TRIES do
			local now = Silo.attempt(silo, 1, 3)
			t.eq(silo.try, try)
			if last then
				t.ok(now.level > last.level and now.seconds < last.seconds)
			end
			last = now
			t.eq(Silo.lost(silo), if try < #Silo.TRIES then "Count" else "Gone")
		end
		t.ok(string.find(last.game, "Abort"))
		t.eq(last.site, Silo.CORE)
		t.eq(Silo.won(silo), false) -- too late
	end)

	t.test("the doors are fought at the desk, the count in the server room, alone too", function()
		local silo = Silo.new(true)
		Silo.lost(silo)
		silo.try = #Silo.TRIES
		t.eq(Silo.attempt(silo, 5, 1).game, "Abort")
		t.eq(Silo.attempt(silo, 5, 1).site, "SERVERS")
		for _, isOpen in { false, true } do
			local desk = Silo.attempt(Silo.new(isOpen), 2, 3)
			t.eq(desk.game .. desk.site, "LockoutSILOS")
		end
	end)

	t.test("stopped in the count it is over for the day, stopped before it comes back", function()
		local silo = Silo.new(true)
		t.eq(Silo.won(silo), false)
		for _ = 1, Silo.REST do
			Silo.waited(silo)
		end
		t.eq(Silo.isNext(silo, 4, 4), true)
		silo = Silo.new(true)
		Silo.lost(silo)
		t.eq(Silo.won(silo), true)
		for _ = 1, 9 do
			Silo.waited(silo)
		end
		t.eq(Silo.isNext(silo, 4, 4), false)
	end)

	t.test("the worm at the core is not the missiles, unless they count", function()
		local silo = Silo.new(true)
		t.eq(Silo.isAt(silo, Silo.SITE), true)
		t.eq(Silo.isAt(silo, Silo.CORE), false)
		Silo.lost(silo)
		t.eq(Silo.isAt(silo, Silo.CORE), true)
		local night = LastNight.new(seeded(4), 2)
		night.live[Silo.CORE], night.nextAt = 2, math.huge
		for _ = 1, 400 do
			LastNight.step(night, 0.1, { home = 2, aboard = 0, pad = 0 })
		end
		t.eq(LastNight.isCounting(night), false, "it waits for the worm")
		LastNight.cleared(night, Silo.CORE, 0.5)
		LastNight.step(night, 0.1, { home = 2, aboard = 0, pad = 0 })
		t.eq(LastNight.isCounting(night), true)
	end)

	-- A HUNTING DAY --------------------------------------------------------------------

	-- Beats everything else, and does with the missiles what `onSilo` says.
	local function play(day, seconds, onSilo)
		local result
		for _ = 1, seconds * 10 do
			for _, e in HuntDay.step(day, 0.1) do
				if e.kind == "Alarm" and (e.site == "SILOS" or string.find(e.game, "Abort")) then
					onSilo(e)
				elseif e.kind == "Alarm" then
					HuntDay.cleared(day, e.site, 0.1)
				elseif e.kind == "Bomber" then
					HuntDay.bomberOver(day, true)
				elseif e.kind == "Trouble" then
					HuntDay.troubleOver(day, true)
				elseif e.kind == "Over" then
					result = e.isWin
				end
			end
			if result ~= nil then
				break
			end
		end
		return result
	end

	t.test("a day at which nobody stops it ends with the launch, whatever is left of the base", function()
		local day = HuntDay.new(seeded(3), 3, { number = 4, held = { "POWER", "WATER" } })
		local games = {}
		local result = play(day, 400, function(e)
			t.eq(e.isDuo, false)
			table.insert(games, e.game)
			HuntDay.failed(day, if day.live.SERVERS then "SERVERS" else "SILOS")
		end)
		t.eq(result, false)
		t.eq(day.isLaunched, true)
		t.ok(day.base > 0)
		t.eq(table.concat(games, " "), "Lockout Lockout AbortTwo AbortTwo AbortTwo")
		t.eq(table.find(HuntDay.heldList(day), "SILOS"), nil)
	end)

	t.test("while it counts nothing else comes, and the evening waits", function()
		local day = HuntDay.new(seeded(5), 3, { number = 4 })
		HuntDay.setSilo(day, "Count")
		day.clock = day.endsAt - 1
		for _ = 1, 100 do
			for _, e in HuntDay.step(day, 0.1) do
				t.ok(e.kind ~= "Over" and e.kind ~= "Order" and e.kind ~= "Bomber", e.kind)
				t.ok(e.kind ~= "Alarm" or (e.site == "SILOS" or string.find(e.game, "Abort")), e.site)
			end
		end
		HuntDay.cleared(day, if day.live.SERVERS then "SERVERS" else "SILOS", 0.1)
		t.eq(day.silo.stage, "Shut")
		t.eq(play(day, 3, function() end), false) -- and then it is dark
		t.eq(day.isLaunched, false)
	end)

	t.test("SILOS is never one of the usual alarms", function()
		for seed = 1, 12 do
			local day = HuntDay.new(seeded(seed), 4, { number = 1 })
			play(day, 200, function()
				error("not on a first day that goes well")
			end)
		end
	end)

	-- THE LAST NIGHT -------------------------------------------------------------------

	local function night(crew, onSilo)
		local it = LastNight.new(seeded(4), crew)
		local result, seconds, lit = nil, 0, nil
		while not result and seconds < 500 do
			seconds += 0.1
			for _, e in LastNight.step(it, 0.1, { home = crew, aboard = 0 }) do
				if e.kind == "Alarm" and (e.site == "SILOS" or string.find(e.game, "Abort")) then
					onSilo(it)
				elseif e.kind == "Alarm" then
					LastNight.cleared(it, e.site, 0.1)
				elseif e.kind == "Ignite" then
					lit = seconds
				elseif e.kind == "Over" then
					result = e.result
				end
			end
		end
		return result, lit, it
	end

	t.test("the last night begins with the doors open, and it can end with the launch", function()
		local result, lit = night(2, function(it)
			LastNight.failed(it, "SERVERS")
		end)
		t.eq(result, "Launched")
		t.eq(lit, nil)
	end)

	t.test("beaten once it does not come again that night, and the rocket leaves", function()
		local count = 0
		local result, lit = night(2, function(it)
			count += 1
			LastNight.cleared(it, "SERVERS", 0.1)
		end)
		t.eq(count, 1)
		t.ok(lit)
		t.ok(result ~= "Launched")
	end)

	t.test("the rocket waits for as long as they count", function()
		local it = LastNight.new(seeded(4), 2)
		it.silo.stage, it.silo.try = "Count", 1
		local left = it.endsAt - it.clock
		for _ = 1, 100 do
			LastNight.step(it, 0.1, { home = 2, aboard = 0 })
		end
		t.ok(math.abs(it.endsAt - it.clock - left) < 0.01)
	end)

	-- WHAT THE SCREENS ARE TOLD ----------------------------------------------------------

	t.test("the time of the launch stays the same from one try to the next, and no clock waits", function()
		local world = Pretend.new(".")
		local endsAt, isFirm = nil, nil
		world.stubs["src/server/Crisis"] = {
			endsAt = function() return endsAt end,
			setFirm = function(is) isFirm = is end,
		}
		local News = world.load("src/server/SiloNews")
		local round = world.new("Folder", "Round")
		local silo = Silo.new(true)
		local function told()
			News.tell(round, silo, 2)
			return serde.decode("json", round:GetAttribute("Silo"))
		end
		t.eq(told().stage, "Open")
		t.eq(told().launchAt, nil)
		t.eq(isFirm, false)
		Silo.lost(silo)
		endsAt = 1000 + Silo.TRIES[1]
		local at = told().launchAt
		t.ok(math.abs(at - 1000 - Silo.TRIES[1] - Silo.TRIES[2] - Silo.TRIES[3]) < 0.11)
		t.eq(isFirm, true)
		endsAt = nil
		Silo.lost(silo)
		t.eq(told().launchAt, at)
		endsAt = 1000 + Silo.TRIES[1] + Silo.TRIES[2] + 0.1
		t.eq(told().launchAt, at)
		News.tell(round, nil)
		t.eq(round:GetAttribute("Silo"), "")
		t.eq(isFirm, false)
	end)
end
