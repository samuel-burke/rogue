--!nocheck
-- Plays thousands of hunting days with pretend players, to see how long a day
-- runs and whether going early and holding out are both worth it.
--
--   lune run tools/simulate_hunt          alone
--   lune run tools/simulate_hunt 3        a crew of three
--
-- It runs the real rules (src/shared/HuntDay.luau). The players are a guess: how
-- fast they are at a console, how often they shoot a bomber or see through a
-- call, how often a strike goes wrong. So read it for the shape, not the number.

local process = require("@lune/process")
local HuntDay = require("../src/shared/HuntDay")

local function newRandom(seed)
	local self, state = {}, seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	function self:NextNumber(a, b)
		state = state * 48271 % 2147483647
		local x = state / 2147483647
		return if a then a + (b - a) * x else x
	end
	function self:NextInteger(a, b)
		return a + math.floor(self:NextNumber() * (b - a + 1))
	end
	function self:Shuffle(list)
		for index = #list, 2, -1 do
			local other = self:NextInteger(1, index)
			list[index], list[other] = list[other], list[index]
		end
	end
	return self
end

-- `game` seconds at a console at level 1, and more for each level. `call` how
-- often a call is judged right. `loss` how often a strike fails, and more for
-- each plug it goes for.
local PLAYERS = {
	{ name = "new", game = 15, more = 2.1, walk = 5.5, bomber = 0.5, call = 0.65, guard = 6.5, loss = 0.08, risk = 0.09 },
	{ name = "used to it", game = 10.5, more = 1.6, walk = 4.5, bomber = 0.8, call = 0.85, guard = 4.5, loss = 0.03, risk = 0.05 },
	{ name = "good", game = 7.5, more = 1.2, walk = 4, bomber = 0.93, call = 0.95, guard = 3, loss = 0.01, risk = 0.025 },
}

local STEP = 0.25
local function play(seed, crew, who, goal)
	local random = newRandom(seed)
	local day = HuntDay.new(random, crew)
	local alarms, hands = {}, {}
	for index = 1, crew do
		hands[index] = { freeAt = 0 }
	end
	local out = nil -- a strike: when it is back
	local jobs = {} -- { at, fn }
	local result, firstStrike, gaps, lastEvent = nil, nil, 0, 0
	local isCalm = 0
	local function later(seconds, fn)
		table.insert(jobs, { at = day.clock + seconds, fn = fn })
	end
	while result == nil do
		for _, e in HuntDay.step(day, STEP) do
			if e.kind == "Alarm" then
				table.insert(alarms, { site = e.site, level = e.level, seconds = e.seconds, endsAt = day.clock + e.seconds })
			elseif e.kind == "Bomber" then
				table.insert(alarms, { isBomber = true, endsAt = day.clock + 17 })
			elseif e.kind == "Order" then
				local order = e.order
				later(random:NextNumber(5, 11), function()
					HuntDay.answer(day, order.id, (random:NextNumber() < who.call) ~= order.isFake)
				end)
			elseif e.kind == "Over" then
				result = e.isWin
			end
		end
		if result ~= nil then
			break
		end
		if #alarms == 0 then
			isCalm += STEP
		end
		-- Alone and away, every clock stands still.
		if out and crew == 1 then
			for _, item in alarms do
				item.endsAt += STEP
			end
		end
		for index = #jobs, 1, -1 do
			if day.clock >= jobs[index].at then
				local job = table.remove(jobs, index)
				job.fn()
			end
		end
		table.sort(alarms, function(a, b)
			return a.endsAt < b.endsAt
		end)
		for index = #alarms, 1, -1 do
			local item = alarms[index]
			if day.clock >= item.endsAt and not item.isDone then
				table.remove(alarms, index)
				if item.hand then
					item.hand.freeAt = math.min(item.hand.freeAt, day.clock + 1)
				end
				if item.isBomber then
					HuntDay.bomberOver(day, false)
				else
					HuntDay.failed(day, item.site)
				end
			end
		end
		-- Go?
		local ready = HuntDay.ready(day)
		local wanted = math.min(goal, #day.plugs)
		if not out and #alarms == 0 and ready >= 1 and (ready >= wanted or day.base <= 30 or day.endsAt - day.clock < 85) and hands[1].freeAt <= day.clock then
			HuntDay.leave(day)
			firstStrike = firstStrike or day.clock
			local plugs = {}
			for index = 1, day.allowed do
				table.insert(plugs, day.plugs[index])
			end
			-- On the wide map (ROGUE_WIDE=1) the road is longer, out and back.
			local seconds = (if process.env.ROGUE_WIDE == "1" then 8 else 0) + 10 + 13 + HuntDay.guards(day) * who.guard + #plugs * 2.5 + (#plugs - 1) * HuntDay.wakes(day) * who.guard + 7 + 15
			out = day.clock + seconds * random:NextNumber(0.85, 1.25)
			local isLost = random:NextNumber() < who.loss + who.risk * #plugs
			hands[1].freeAt = out
			local size = #plugs
			later(out - day.clock, function()
				out = nil
				if isLost then
					HuntDay.coreLost(day)
				else
					for index = 1, size do
						HuntDay.pull(day, plugs[index])
					end
					HuntDay.home(day)
				end
			end)
		end
		for _, hand in hands do
			if hand.freeAt <= day.clock and not (out and hand == hands[1]) then
				for _, item in alarms do
					if not item.hand then
						item.hand = hand
						local seconds
						if item.isBomber then
							seconds = 9
							local isHit = random:NextNumber() < who.bomber
							later(seconds, function()
								if table.find(alarms, item) and isHit then
									item.isDone = true
									table.remove(alarms, table.find(alarms, item))
									HuntDay.bomberOver(day, true)
								end
							end)
						else
							seconds = 1.2 + who.walk * random:NextNumber(0.6, 1.5) + (who.game + who.more * (item.level - 1)) * random:NextNumber(0.7, 1.45)
							later(seconds, function()
								local at = table.find(alarms, item)
								if at then
									table.remove(alarms, at)
									local start = item.endsAt - item.seconds
									HuntDay.cleared(day, item.site, (item.endsAt - day.clock) / item.seconds)
								end
							end)
						end
						hand.freeAt = day.clock + seconds
						break
					end
				end
			end
		end
	end
	return { isWin = result, seconds = day.clock, base = day.base, left = #day.plugs, grade = HuntDay.grade(day, result), first = firstStrike or day.clock, stats = day.stats, calm = isCalm / day.clock }
end

local crew = tonumber(process.args[1] or "1") or 1
local RUNS = 800
print(`A crew of {crew}, {RUNS} days each`)
print(string.format("%-11s %-8s %5s %7s %7s %6s %6s %6s %6s %7s %7s", "player", "goes at", "win", "length", "won in", "base", "plugs", "lost", "calls", "strikes", "first"))
for _, who in PLAYERS do
	for goal = 1, 3 do
		local wins, seconds, won, base, plugs, lost, calls, strikes, first, grades = 0, 0, 0, 0, 0, 0, 0, 0, 0, {}
		for run = 1, RUNS do
			local r = play(run * 7919 + goal, crew, who, goal)
			wins += if r.isWin then 1 else 0
			won += if r.isWin then r.seconds else 0
			seconds += r.seconds
			base += r.base
			plugs += 3 - r.left
			lost += r.stats.lost
			calls += r.stats.lies + r.stats.fooled
			strikes += r.stats.strikes
			first += r.first
			grades[r.grade] = (grades[r.grade] or 0) + 1
		end
		print(string.format("%-11s %-8s %4.0f%% %6.0fs %6.0fs %6.0f %6.2f %6.1f %6.1f %7.1f %6.0fs  S%d A%d B%d", who.name, `{goal}`, wins / RUNS * 100, seconds / RUNS, won / math.max(1, wins), base / RUNS, plugs / RUNS, lost / RUNS, calls / RUNS, strikes / RUNS, first / RUNS,
			(grades.S or 0) * 100 // RUNS, (grades.A or 0) * 100 // RUNS, (grades.B or 0) * 100 // RUNS))
	end
end
