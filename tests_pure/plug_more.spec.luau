--!nocheck
-- The three ways of src/shared/PlugMore.luau, and that every way of all of them can be won
-- by people and not by luck (tools/plug_players.luau). How they feel is for Studio.

local roblox = require("@lune/roblox")
local Players = require("../tools/plug_players")
local Ways, More = Players.Ways, Players.More
local Vector3 = roblox.Vector3
local FRAME = 1 / 60

return function(t)
	local function body(id, x, z)
		return { id = id, at = Vector3.new(x, 3, z), lag = 0.05, isHidden = false }
	end
	local function count(events, kind)
		local n = 0
		for _, event in events do
			n += if event.kind == kind then 1 else 0
		end
		return n
	end
	local function new(way, level, crew, seed, room, isClear)
		return Ways.new(way, level or 1, crew or 1, room or 16, Players.newRandom((seed or 4) * 7919), isClear)
	end
	local function run(fight, seconds, bodies, each)
		local all, ends = {}, fight.clock + seconds
		while fight.clock < ends and not fight.isFree do
			if each then
				each()
			end
			for _, event in Ways.step(fight, FRAME, { bodies = bodies or {}, guards = 0 }) do
				table.insert(all, event)
			end
		end
		return all
	end
	-- All the ways to set so many switches that `isRight` likes.
	local function sets(size, isRight)
		local list = {}
		for mask = 0, 2 ^ size - 1 do
			local set = {}
			for index = 1, size do
				set[index] = bit32.btest(mask, 2 ^ (index - 1))
			end
			if isRight(set) then
				table.insert(list, set)
			end
		end
		return list
	end

	-- BREAKERS --------------------------------------------------------------------------------

	local function sums(more)
		return sets(#more.amps, function(set)
			local sum = 0
			for index, amp in more.amps do
				sum += if set[index] then amp else 0
			end
			return sum == more.target
		end)
	end

	t.test("breakers: there is always a way to make that much, and never with one alone", function()
		for level = 1, 5 do
			for seed = 1, 40 do
				local more = new("Breakers", level, 1, seed).more
				t.ok(#sums(more) >= 1, `{level} {seed}`)
				t.ok(not table.find(more.amps, more.target), `{level} {seed}`)
				local seen = {}
				for _, amp in more.amps do
					t.ok(not seen[amp], "no two alike")
					seen[amp] = true
				end
			end
		end
	end)

	t.test("breakers: exactly that much, for a moment, opens it", function()
		for level = 1, 5 do
			local fight = new("Breakers", level, 1, level)
			for _ = 1, fight.need do
				t.ok(not fight.isFree)
				for index, isOn in sums(fight.more)[1] do
					if isOn then
						t.ok(Ways.press(fight, 1, `Breaker{index}`, {}))
					end
				end
				t.eq(count(run(fight, 1.6, { body(1, 0, -5) }), "Hit"), 0)
			end
			t.ok(fight.isFree, level)
		end
	end)

	t.test("breakers: too much trips all of them, bites and calls", function()
		local fight = new("Breakers", 2)
		local events = {}
		for index in fight.more.amps do
			Ways.press(fight, 1, `Breaker{index}`, events)
		end
		t.eq(count(events, "Call"), 1)
		t.eq(More.load(fight.more), 0)
		t.ok(not Ways.isOn(fight, "Breaker1"), "dead for a moment")
		t.eq(count(run(fight, 0.1, { body(1, 0, -5), body(2, 0, -30) }), "Hit"), 1, "only who is near")
		run(fight, 2, {})
		t.ok(Ways.isOn(fight, "Breaker1"))
	end)

	-- MIRRORS --------------------------------------------------------------------------------------

	local function goals(more)
		return sets(#more.posts, function(set)
			local _, isIn = More.trace(more, set)
			return isIn
		end)
	end

	t.test("mirrors: there is a way into the door, and it is never set already", function()
		for level = 1, 5 do
			for seed = 1, 25 do
				for _, room in { 9, 16 } do
					local more = new("Mirrors", level, 1, seed, room).more
					t.ok(#goals(more) >= 1, `{level} {seed} {room}`)
					local _, isIn = More.trace(more)
					t.ok(not isIn, `{level} {seed} {room}`)
				end
			end
		end
	end)

	t.test("mirrors: it does not go through a wall, and its way in goes round", function()
		for seed = 1, 20 do
			-- A wall along one side, from the box out.
			local function isClear(at) return math.abs(at.X - 6.6) > 1.2 or at.Z < -12 end
			local more = new("Mirrors", 3, 1, seed, 16, isClear).more
			local all = goals(more)
			t.ok(#all >= 1, seed)
			for mask = 0, 2 ^ #more.posts - 1 do
				local set = {}
				for index in more.posts do
					set[index] = bit32.btest(mask, 2 ^ (index - 1))
				end
				local path = More.trace(more, set)
				for index = 2, #path do
					local a, b = path[index - 1], path[index]
					if a.Z > -11 and math.abs(a.Z - b.Z) < 0.1 then
						t.ok((a.X - 6.6) * (b.X - 6.6) >= -0.6, `{seed}: through the wall`)
					end
				end
			end
		end
	end)

	t.test("mirrors: where hardly anything can stand there is still a way, or another lock", function()
		for seed = 1, 20 do
			local fight = new("Mirrors", 5, 1, seed, 9, function(at) return at.X > -1.5 end)
			t.ok(fight.way == "Breakers" or #goals(fight.more) >= 1, seed)
			fight = new("Mirrors", 5, 1, seed, 9, function() return false end)
			t.eq(fight.way, "Breakers", "no room at all: another one")
			t.eq(#Ways.gear(fight), 6)
		end
	end)

	t.test("mirrors: they turn only in the dark, and the pulse goes where they send it", function()
		local fight = new("Mirrors", 1)
		local more = fight.more
		local goal = goals(more)[1]
		for index, isTurned in goal do
			if more.turned[index] ~= isTurned then
				t.ok(Ways.press(fight, 1, `Mirror{index}`, {}))
			end
		end
		run(fight, 20, {}, function()
			if more.phase ~= "Dark" then
				t.ok(not Ways.isOn(fight, "Mirror1"))
			end
		end)
		t.ok(fight.isFree)
		t.ok(fight.clock < More.DARK[1] + 5)
	end)

	t.test("mirrors: whoever stands in its way is burnt, once for each pulse", function()
		local fight = new("Mirrors", 1)
		local path = More.trace(fight.more)
		local at = path[1]:Lerp(path[2], 0.5)
		local events = run(fight, 9, { body(1, at.X, at.Z), body(2, at.X + 40, at.Z) })
		t.eq(count(events, "Hit"), 1)
	end)

	-- SHUTTERS ------------------------------------------------------------------------------------

	t.test("shutters: only through the slits, from where they are open", function()
		for level = 1, 5 do
			local fight = new("Shutters", level, 1, level)
			local open, shut = 0, 0
			run(fight, 90, {}, function()
				for _, x in { -9, -4, 0, 4, 9 } do
					local at = Vector3.new(x, 3, -8)
					local isOpen = More.isOpen(fight.more, fight.clock, at)
					local did = not fight.isFree and Ways.shoot(fight, "Core", 0.05, {}, {}, at, nil)
					if did then
						open += 1
						t.ok(isOpen)
					else
						shut += 1
					end
				end
			end)
			t.ok(fight.isFree, level)
			t.ok(open > 0 and shut > open, `{level}: {open} {shut}`)
		end
	end)

	t.test("shutters: rounds on the steel come back, and it looks out of its own slit", function()
		local fight = new("Shutters", 1)
		local events = {}
		for _ = 1, 20 do
			Ways.shoot(fight, "Core", 1, {}, events, Vector3.new(0, 3, 9), 1) -- from behind
		end
		t.ok(count(events, "Hit") >= 1)
		t.eq(fight.more.hits, 0)
		local seen, unseen = body(1, 0, -8), body(2, 0, 9)
		local hits = 0
		for _, event in run(fight, 40, { seen, unseen }, function()
			local way = math.rad(More.slitAt(fight.more.slits[1], fight.clock))
			seen.at = Vector3.new(math.sin(way) * 8, 3, -math.cos(way) * 8)
		end) do
			if event.kind == "Hit" then
				t.eq(event.id, 1)
				hits += 1
			end
		end
		t.ok(hits >= 3, hits)
	end)

	-- ALL OF THEM, PLAYED ------------------------------------------------------------------------------

	t.test("every way can be won, alone and in a crew, on the first evening and by the best", function()
		for _, way in Ways.ALL do
			for _, crew in { 1, 4 } do
				local r = Players.many(way, 1, crew, Players.WHO[1], 12)
				t.ok(r.won >= 0.75, `{way} {crew} new: {r.won}`)
				r = Players.many(way, 5, crew, Players.WHO[3], 8)
				t.ok(r.won >= 0.75, `{way} {crew} good: {r.won}`)
				t.ok(r.middle >= 3.5, `{way} {crew} good: over in {r.middle} s`)
			end
		end
	end)

	t.test("even the hardest step is no wall for somebody new and alone", function()
		-- It was for the arms: there was no time to step aside.
		for _, way in Ways.ALL do
			local r = Players.many(way, 5, 1, Players.WHO[1], 24)
			t.ok(r.won >= 0.25, `{way}: {r.won}`)
		end
	end)

	t.test("nobody gets in by pressing everything", function()
		for _, way in { "Bolts", "Liar", "Breakers", "Mirrors" } do
			local r = Players.many(way, 4, 1, Players.WHO[3], 16, 16, true)
			t.ok(r.won <= 0.5, `{way}: {r.won}`)
		end
	end)

	t.test("standing by does not open a lock any sooner", function()
		for _, way in Ways.ALL do
			local fight = new(way, 2)
			run(fight, Ways.BURNS_OUT + 30, { body(1, 0, -12) })
			t.ok(not fight.isFree, way)
		end
	end)
end
