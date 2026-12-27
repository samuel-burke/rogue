--!nocheck
-- The rules of a hunting day and the calls that lie (src/shared/HuntDay.luau,
-- src/shared/HuntOrder.luau). How long a day runs is in tools/simulate_hunt.luau.

local HuntDay = require("../src/shared/HuntDay")
local HuntOrder = require("../src/shared/HuntOrder")
local Pretend = require("./support/random")

return function(t)
	local function newDay(crew, seed)
		return HuntDay.new(Pretend(seed or 7), crew or 1)
	end
	-- Runs the clock and gives back every effect, by kind.
	local function run(day, seconds, onEffect)
		local seen = {}
		for _ = 1, math.ceil(seconds / 0.1) do
			for _, e in HuntDay.step(day, 0.1) do
				seen[e.kind] = seen[e.kind] or {}
				table.insert(seen[e.kind], e)
				if onEffect then
					onEffect(e)
				end
			end
		end
		return seen
	end
	local function liveSite(day)
		return (next(day.live))
	end
	-- Beats alarms at once until the trace has this many dots.
	local function traceTo(day, dots)
		for _ = 1, 4000 do
			if day.trace >= dots then
				return
			end
			run(day, 0.1)
			local site = liveSite(day)
			if site then
				HuntDay.cleared(day, site, 0.2)
			end
			if day.hasBomber then
				HuntDay.bomberOver(day, true)
			end
			if day.trouble then
				HuntDay.noTrouble(day)
			end
		end
		error("the trace never got there")
	end
	local N = HuntDay.DOTS

	t.test("every alarm beaten is a dot, a quick one two, a lost one takes one away", function()
		local day = newDay()
		run(day, 11)
		HuntDay.cleared(day, liveSite(day), 0.2)
		t.eq(day.trace, 1)
		run(day, 40)
		t.ok(liveSite(day), "there is a next one")
		HuntDay.cleared(day, liveSite(day), 0.9)
		t.eq(day.trace, 3)
		local base = day.base
		day.raids = 9 -- its walkers have been there
		day.nextAt = day.clock
		HuntDay.answer(day, day.order and day.order.id or 0, false)
		local before = day.trace
		run(day, 40)
		HuntDay.failed(day, liveSite(day))
		t.eq(day.trace, before - 1)
		t.ok(day.base < base, "and it hurts")
	end)

	t.test("one dot crosses out a wrong place, a notch finds it, and found stays found", function()
		for seed = 1, 60 do
			local day = newDay(1, seed)
			traceTo(day, 1)
			t.eq(#day.out, 1)
			t.ok(day.out[1] ~= day.site, "never the right one")
			traceTo(day, N)
			t.ok(day.isFound, "found")
			t.eq(#day.out, 2)
			t.eq(HuntDay.ready(day), 1)
			for _ = 1, 3 do
				day.live = { POWER = 1 }
				HuntDay.failed(day, "POWER")
			end
			t.eq(HuntDay.ready(day), 1, "it does not get lost again")
		end
	end)

	t.test("holding out is a bet: a miss takes the second plug out of reach", function()
		local day = newDay()
		traceTo(day, 2 * N)
		t.eq(day.trace, 2 * N, "just in reach")
		t.eq(HuntDay.ready(day), 2)
		day.live = { POWER = 1 }
		HuntDay.failed(day, "POWER")
		t.eq(HuntDay.ready(day), 1)
	end)

	t.test("EON gets harder with every notch", function()
		local day = newDay()
		local last = HuntDay.level(day)
		for notch = 1, 3 do
			traceTo(day, notch * N)
			day.streak = 0
			t.ok(HuntDay.level(day) > last, `notch {notch}`)
			last = HuntDay.level(day)
		end
	end)

	t.test("the clocks press: each game its own, longer alone and on the first day", function()
		for _, info in HuntDay.GAMES do
			t.eq(#info.seconds, 5, info.site)
			for level = 1, 5 do
				local crew = HuntDay.seconds(info, level, 2, false, 2)
				local alone = HuntDay.seconds(info, level, 1, false, 2)
				t.ok(alone > crew and alone <= 33, `{info.site} {level}: {alone} alone`)
				t.ok(crew >= 19, `{info.site} {level}: {crew}, with the way there`)
				t.ok(HuntDay.seconds(info, level, 2, false, 1) >= crew, "never less on the first day")
			end
			t.ok(HuntDay.seconds(info, 1, 1, false, 1) >= HuntDay.seconds(info, 1, 1, false, 2) + 4, "time to find the console")
		end
	end)

	t.test("EON reads the crew: it hurries the quick and gives the slow a breath", function()
		t.eq(HuntDay.pace(0), 1)
		t.eq(HuntDay.pace(2), 1)
		for streak = -9, 12 do
			t.ok(HuntDay.pace(streak) >= HuntDay.pace(streak + 1), tostring(streak))
			t.ok(HuntDay.pace(streak) >= 0.7 and HuntDay.pace(streak) <= 1.5, tostring(streak))
		end
		local day = newDay()
		for _ = 1, 3 do
			day.live = { POWER = 3 }
			HuntDay.failed(day, "POWER")
		end
		t.eq(day.streak, -3)
		local isLate = false
		for _, e in run(day, 60).Alarm or {} do
			for _, info in HuntDay.GAMES do
				isLate = isLate or info.site == e.site and e.seconds > HuntDay.seconds(info, e.level, 1, false, 1)
			end
		end
		t.ok(isLate, "more time")
		day.live = { WATER = 1 }
		HuntDay.cleared(day, "WATER", 0.1)
		t.eq(day.streak, -2, "a slow win is a step back to the middle")
		day.live = { WATER = 1 }
		HuntDay.cleared(day, "WATER", 0.9)
		t.eq(day.streak, 1, "a quick one is a new start")
	end)

	t.test("games for two: only for two, from the second day on, and one at a time", function()
		for crew = 1, 4 do
			for number = 1, 3 do
				local count = 0
				for seed = 1, 25 do
					local day = HuntDay.new(Pretend(seed), crew, { number = number })
					run(day, 90, function(e)
						if e.kind == "Alarm" then
							count += if e.isDuo then 1 else 0
							local pairs_ = 0
							for _ in day.duos do
								pairs_ += 1
							end
							t.ok(pairs_ <= 1, "two at once")
							HuntDay.cleared(day, e.site, 0.5)
						elseif e.kind == "Bomber" then
							HuntDay.bomberOver(day, true)
						end
					end)
				end
				t.eq(count > 0, crew >= 2 and number >= 2, `{crew} on day {number}: {count}`)
			end
		end
	end)

	t.test("the core's cut-off: once a day, everything on is over, and it is paid for", function()
		local day = newDay(3, 5)
		t.eq(HuntDay.mayCut(day), false, "with nothing on it does nothing")
		t.eq(HuntDay.cut(day), nil)
		traceTo(day, HuntDay.DOTS + 2)
		while not liveSite(day) do
			HuntDay.step(day, 0.1)
		end
		day.hasBomber, day.trouble = false, nil
		local site, dots, base, plain = liveSite(day), day.trace, day.base, HuntDay.waveSize(day)
		t.ok(HuntDay.mayCut(day))
		local sites = HuntDay.cut(day)
		t.ok(table.find(sites, site), site)
		t.eq(next(day.live), nil)
		t.eq(day.second, nil)
		t.eq(day.base, base, "nothing was lost")
		t.eq(day.trace, dots - 1)
		t.eq(HuntDay.waveSize(day), plain + 1, "it comes back with more")
		t.ok(day.nextAt < math.huge and day.nextAt > day.clock, "after a breath")
		HuntDay.failed(day, site)
		t.eq(day.base, base, "too late to lose it")
		day.live.POWER = 1
		t.eq(HuntDay.mayCut(day), false, "once")
	end)

	t.test("the core's cut-off does not stop the missiles", function()
		local day = newDay(2, 5)
		HuntDay.setSilo(day, "Count")
		t.eq(HuntDay.mayCut(day), false)
		day.live.WATER = 1
		local sites = HuntDay.cut(day)
		t.eq(table.concat(sites, " "), "WATER")
		t.ok(day.live.SERVERS, "the count goes on")
	end)

	t.test("a strike: only what was in reach, it counts at home, and EON moves", function()
		for seed = 1, 40 do
			local day = newDay(1, seed)
			t.eq(HuntDay.leave(day), false, "nowhere to go yet")
			traceTo(day, 2 * N)
			local was = day.site
			t.ok(HuntDay.leave(day))
			t.eq(HuntDay.leave(day), false, "once")
			t.ok(HuntDay.pull(day, "RADAR"))
			t.eq(HuntDay.pull(day, "RADAR"), false, "it is out")
			t.ok(HuntDay.pull(day, "STRIKE"))
			t.eq(HuntDay.pull(day, "COMMS"), false, "only two in reach")
			t.eq(#day.plugs, 3, "not before it is home")
			day.base = 50
			local shift = day.board.shift
			HuntDay.home(day)
			t.eq(#day.plugs, 1)
			t.eq(day.plugs[1], "COMMS")
			t.ok(day.base > 50, "the base breathes")
			t.eq(day.trace, 0)
			t.ok(day.site ~= was, "it hides somewhere else")
			t.eq(day.isFound, false)
			t.eq(day.board.shift, shift + 1, "a new shift")
			t.eq(day.stage, "Hold")
		end
	end)

	t.test("all three plugs home is the day", function()
		local day = newDay()
		traceTo(day, 3 * N)
		HuntDay.leave(day)
		for _, plug in { "STRIKE", "RADAR", "COMMS" } do
			t.ok(HuntDay.pull(day, plug))
		end
		HuntDay.home(day)
		local seen = run(day, 0.1)
		t.eq(seen.Over[1].isWin, true)
		t.eq(seen.Hurt[1].plugs[3], "COMMS")
	end)

	t.test("a lost core costs the trace, not the day. Home with nothing costs nothing", function()
		local day = newDay()
		traceTo(day, N)
		HuntDay.leave(day)
		HuntDay.home(day)
		t.eq(day.stage, "Hold")
		t.ok(day.isFound and HuntDay.ready(day) == 1, "still there")
		HuntDay.leave(day)
		HuntDay.pull(day, "STRIKE")
		HuntDay.coreLost(day)
		t.eq(#day.plugs, 3)
		t.eq(day.isFound, false)
		t.ok(day.trace < N)
	end)

	t.test("alone, nothing happens at home while they are out", function()
		local day = newDay()
		traceTo(day, N)
		HuntDay.leave(day)
		local seen = run(day, 90)
		t.eq(seen.Alarm, nil)
		t.eq(seen.Bomber, nil)
		t.eq(seen.Order, nil)
	end)

	t.test("with more, the ones at home help the ones outside, or do not", function()
		local day = newDay(3)
		traceTo(day, N)
		HuntDay.leave(day)
		local seen = run(day, 15)
		t.ok(seen.Alarm, "home is still hit")
		HuntDay.cleared(day, liveSite(day), 0.9)
		t.ok(run(day, 0.1).Help, "one drone less")
		run(day, 30)
		HuntDay.failed(day, liveSite(day))
		t.ok(run(day, 0.1).Wake, "one drone more")
	end)

	t.test("each plug takes its own trick away", function()
		-- HANDS: alone, never two at once again.
		for seed = 1, 30 do
			local day = newDay(1, seed)
			day.plugs = { "RADAR", "COMMS" }
			day.isFound, day.trace = true, 2 * N
			for wave = 1, 12 do
				day.waves = wave
				t.eq(HuntDay.waveSize(day), 1)
			end
			-- EYES: no bombers, one guard less.
			day.plugs = { "STRIKE", "RADAR", "COMMS" }
			day.allowed = 2
			local guards = HuntDay.guards(day)
			day.plugs = { "STRIKE", "COMMS" }
			t.eq(HuntDay.guards(day), guards - 1)
			local seen = run(day, 150, function(e)
				if e.kind == "Alarm" then
					HuntDay.cleared(day, e.site, 0.1)
				end
			end)
			t.eq(seen.Bomber, nil)
		end
		-- VOICE: every call is true.
		for seed = 1, 60 do
			local day = newDay(1, seed)
			day.plugs = { "STRIKE", "RADAR" }
			local seen = run(day, 200, function(e)
				if e.kind == "Alarm" then
					HuntDay.cleared(day, e.site, 0.1)
				elseif e.kind == "Bomber" then
					HuntDay.bomberOver(day, true)
				elseif e.kind == "Order" then
					HuntDay.answer(day, e.order.id, true)
				end
			end)
			for _, e in seen.Order or {} do
				t.eq(e.order.isFake, false)
			end
			t.eq(day.stats.fooled, 0)
		end
	end)

	t.test("a call never comes on top of an alarm, and holds the next wave back", function()
		for seed = 1, 60 do
			for _, crew in { 1, 2, 4 } do
				local day = newDay(crew, seed)
				run(day, 240, function(e)
					if e.kind == "Order" then
						t.eq(liveSite(day), nil, "quiet when it rings")
					elseif e.kind == "Alarm" then
						t.eq(day.order, nil, "and nothing until it is over")
						HuntDay.cleared(day, e.site, 0.1)
					elseif e.kind == "Bomber" then
						HuntDay.bomberOver(day, true)
					end
				end)
			end
		end
	end)

	t.test("a call nobody takes ends on time, with machines in the yard as well", function()
		for _, isPushed in { false, true } do
			local day = newDay()
			HuntDay.ring(day, false)
			day.isPushed = isPushed
			local left = day.orderEnds - day.clock
			run(day, left - 1)
			t.ok(day.order, "it still rings")
			run(day, 2)
			t.eq(day.order, nil, tostring(isPushed))
		end
	end)

	t.test("right is worth the same for a true call and a lie. Wrong costs", function()
		for _, isFake in { true, false } do
			for _, isTrusted in { true, false } do
				local day = newDay()
				traceTo(day, 2)
				day.order = nil
				local before, base = day.trace, day.base
				HuntDay.ring(day, isFake)
				t.eq(HuntDay.answer(day, day.order.id + 1, isTrusted), false, "another call")
				t.ok(HuntDay.answer(day, day.order.id, isTrusted))
				if isFake ~= isTrusted then
					t.ok(day.trace > before)
				elseif isFake then
					t.ok(day.trace < before and day.base < base)
				else
					t.eq(day.trace, before)
				end
			end
		end
	end)

	t.test("a call can always be judged with the book and the wall", function()
		local lies, onPage = {}, 0
		for seed = 1, 3000 do
			local random = Pretend(seed)
			local board = HuntOrder.board(random, nil)
			local out = if seed % 3 == 0 then {} elseif seed % 3 == 1 then { "DEPOT" } else { "DEPOT", "PLANT" }
			local left = if seed % 3 == 0 then { "DEPOT", "STATION", "PLANT" } elseif seed % 3 == 1 then { "STATION", "PLANT" } else { "STATION" }
			local isFake = seed % 2 == 0
			local hour = 5.2 + seed % 100 / 100 * 16.4
			local order = HuntOrder.new(random, 1, board, isFake, seed % 5 == 0, out, left, hour)
			t.eq(HuntOrder.check(order, board, out), not isFake, `seed {seed}`)
			if isFake then
				lies[order.lie] = (lies[order.lie] or 0) + 1
				local right = HuntOrder.word(board, order.line, order.hour)
				local wrong = (if order.word ~= right then 1 else 0) + (if table.find(board.names, order.name) then 0 else 1) + (if order.place and not table.find(out, order.place) then 1 else 0)
				t.eq(wrong, 1, "one thing, and only one")
				if order.lie == "Word" then
					for _, row in board.book do
						onPage += if table.find(row, order.word) then 1 else 0
					end
				end
			end
		end
		t.ok(lies.Word > 100 and lies.Name > 100 and lies.Place > 100, "all three kinds")
		t.ok(lies.Word > lies.Name * 1.5, "mostly it is about the book")
		t.ok(onPage > lies.Word * 0.8, "a word that is on the page is no proof")
	end)

	t.test("the code book: every word once, and no square keeps its word when the page turns", function()
		for seed = 1, 300 do
			local random = Pretend(seed)
			local board = HuntOrder.board(random, nil)
			for _ = 1, 4 do
				local new = HuntOrder.board(random, board)
				local seen = {}
				for watch, row in new.book do
					t.eq(#row, HuntOrder.LINES)
					for line, word in row do
						t.ok(not seen[word], word)
						seen[word] = true
						t.ok(word ~= board.book[watch][line], `seed {seed}: {word} stayed`)
					end
				end
				t.eq(#new.book, #HuntOrder.WATCHES)
				t.eq(new.shift, board.shift + 1)
				board = new
			end
		end
		t.eq(HuntOrder.time(9.25), "09:15")
		t.eq(HuntOrder.watch(5.2) .. HuntOrder.watch(8.99) .. HuntOrder.watch(9) .. HuntOrder.watch(21.6), "1124")
		t.eq(HuntOrder.span(2) .. ", " .. HuntOrder.span(4), "09:00 to 13:00, 17:00 to 24:00")
	end)

	t.test("no word or name on the lists is its own look-alike, or another one's", function()
		for _, list in { HuntOrder.WORDS, HuntOrder.NAMES } do
			local seen = {}
			for _, pair in list do
				for _, word in pair do
					t.ok(not seen[word], word)
					seen[word] = true
				end
			end
		end
	end)

	t.test("its walkers come on the first day, and twice on any other", function()
		for number, most in { 1, 2, 2 } do
			local seen = 0
			for seed = 1, 6 do
				local day = HuntDay.new(Pretend(seed), 2, { number = number })
				local raids = 0
				run(day, HuntDay.SECONDS, function(e)
					if e.kind == "Alarm" then
						HuntDay.cleared(day, e.site, 0.5)
					elseif e.kind == "Bomber" then
						HuntDay.bomberOver(day, true)
					elseif e.kind == "Trouble" then
						raids += if e.trouble == "Raid" then 1 else 0
						HuntDay.troubleOver(day, true)
					end
				end)
				t.ok(raids >= 1 and (day.kind == "Siege" or raids <= most), `day {number}, seed {seed}: {raids}`)
				seen = math.max(seen, raids)
			end
			t.ok(seen >= most, `day {number}: {seen} at the most`)
		end
	end)

	t.test("the day always ends, whatever the crew does", function()
		for crew = 1, 8 do
			for seed = 1, 15 do
				local day = newDay(crew, seed)
				local over = 0
				local pretend = Pretend(seed * 31)
				run(day, HuntDay.SECONDS + HuntDay.OVERTIME + 5, function(e)
					if e.kind == "Over" then
						over += 1
					elseif e.kind == "Alarm" then
						if pretend:NextNumber() < 0.7 then
							HuntDay.cleared(day, e.site, pretend:NextNumber())
						else
							HuntDay.failed(day, e.site)
						end
					elseif e.kind == "Bomber" then
						HuntDay.bomberOver(day, pretend:NextNumber() < 0.5)
					elseif e.kind == "Trouble" then
						HuntDay.troubleOver(day, pretend:NextNumber() < 0.5)
					end
				end)
				t.eq(over, 1, `crew {crew}, seed {seed}`)
			end
		end
	end)

	t.test("nobody waits long for the next thing, and there is a breath after each wave", function()
		for seed = 1, 30 do
			local day = newDay(1, seed)
			local last, isWithBomber = 0, false
			run(day, 200, function(e)
				if e.kind == "Alarm" then
					t.ok(day.clock - last < 32, `{day.clock - last} seconds of nothing`)
					t.ok(day.waves <= 1 or isWithBomber or day.clock - last > 4, "no breath")
					last, isWithBomber = day.clock, false
					HuntDay.cleared(day, e.site, 0.1)
				elseif e.kind == "Order" or e.kind == "Bomber" then
					last, isWithBomber = day.clock, e.kind == "Bomber"
					if e.kind == "Bomber" then
						HuntDay.bomberOver(day, true)
					end
				end
			end)
		end
	end)
end
