--!nocheck
-- EON's helicopter: the brain (shared/HeliRules.luau) flown against drivers and people on
-- foot, the server's side of it on a pretend strike (server/Helicopter.luau with the real
-- Sortie.luau), and the figure and the light on a screen. What it looks and feels like is
-- for Studio (HuntHeli = true on Workspace).

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Strike = require("./support/strike")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local Color3 = roblox.Color3

local DT = 1 / 20
local FLAT = Vector3.new(1, 0, 1)
local world = Pretend.new(".")
local Rules = world.load("src/shared/HeliRules")
local MapPlan = world.load("src/shared/MapPlan")

local newRandom = require("./support/random")

-- One player and the helicopter. `drive(t, me)` moves them.
local function flight(seed, me, drive, options)
	options = options or {}
	local heli = Rules.new(newRandom(seed), me.at, options.people or 1)
	local f = { heli = heli, me = me, time = 0, locks = 0, bursts = 0, hits = 0, lost = 0, missed = 0, events = {} }
	function f.view()
		return { preys = if me.isGone then {} else { me }, isAlone = options.isAlone ~= false, isOver = f.isOver == true, place = options.place }
	end
	function f.run(seconds, each)
		for _ = 1, math.floor(seconds / DT + 0.5) do
			f.time += DT
			if drive then
				drive(f.time, me, f)
			end
			for _, event in Rules.step(heli, DT, f.view()) do
				table.insert(f.events, { at = f.time, event = event })
				f.locks += if event.kind == "Lock" then 1 else 0
				f.lost += if event.kind == "Lost" then 1 else 0
				f.bursts += if event.kind == "Burst" then 1 else 0
				f.missed += if event.kind == "Missed" then 1 else 0
				f.hits += if event.kind == "Land" then #event.hits else 0
			end
			if each then
				each(heli)
			end
		end
	end
	return f
end

local function person(at)
	return { key = "Me", at = at, vel = Vector3.zero, isCar = false, isHidden = false, isLoud = false }
end
local function car(at, vel)
	return { key = "Car", at = at, vel = vel, isCar = true, isHidden = false, isLoud = true }
end
-- Along a route of the map, over and over.
local function driver(points, speed)
	local path = MapPlan.smooth(points, 48, 4)
	return function(t, me)
		local far = (t * speed) % ((#path - 2) * 4)
		local index = math.floor(far / 4) + 1
		local a, b = path[index], path[index + 1]
		local way = Vector3.new(b.x - a.x, 0, b.z - a.z)
		me.at = Vector3.new(a.x, 3, a.z) + way * (far % 4 / 4)
		me.vel = way.Unit * speed
		me.isLoud = speed > 10
		me.isHidden = MapPlan.isCovered(me.at.X, me.at.Z)
	end
end

local OPEN = Vector3.new(-600, 3, 330) -- on the station road
local SHOT = { much = 1, isWeak = false, kind = "Sidearm" }

return function(t)
	t.test("always on the first trip, on the way home, and more often as the crew gets better", function()
		for nerve = -2, 3 do
			t.eq(Rules.chance(1, 1, nerve, false), 1)
		end
		t.ok(Rules.isFirst(1, 1) and not Rules.isFirst(1, 2) and not Rules.isFirst(2, 1))
		t.ok(Rules.chance(1, 2, 0, false) > 0.5 and Rules.chance(1, 2, 0, false) < Rules.chance(2, 1, 0, false))
		local last = 0
		for nerve = -2, 3 do
			local odds = Rules.chance(2, 1, nerve, false)
			t.ok(odds >= last and odds <= 1 and odds > 0.8, `{nerve}: {odds}`) -- nearly every drive (Samuel, Dec 25)
			last = odds
			t.ok(Rules.chance(2, 2, nerve, true) < odds, "less right after one")
		end
		t.ok(Rules.chance(2, 1, 0, false) > 0.5, "likely from day two on")
		t.eq(Rules.share(4), 2)
		t.eq(Rules.share(1), 0)
	end)

	t.test("no round without a tell: a lock first, and that long before anything lands", function()
		for seed = 1, 12 do
			for _, isAlone in { true, false } do
				local me = if seed % 2 == 0 then person(OPEN) else car(OPEN, Vector3.zero)
				me.isLoud = seed % 3 == 0
				local f = flight(seed, me, if seed % 2 == 1 then driver(MapPlan.ROUTES.FUEL[2], 30 + seed * 8) else nil, { isAlone = isAlone })
				f.run(40)
				local lockedAt, lit = nil, 0
				for _, item in f.events do
					if item.event.kind == "Lock" then
						lockedAt = item.at
					elseif item.event.kind == "Burst" then
						t.ok(lockedAt and item.at - lockedAt >= (if isAlone then Rules.TELL_ALONE else Rules.TELL) - DT * 1.5, `{seed}: {item.at} after {lockedAt}`)
						lit += 1
						lockedAt = nil
						f.firedAt = item.at
					elseif item.event.kind == "Land" then
						t.ok(item.at - f.firedAt >= Rules.LEAD - DT * 1.5)
					end
				end
				t.eq(f.bursts, lit)
			end
		end
	end)

	t.test("it finds a car on the road, and driving straight on costs something", function()
		local bursts, hits = 0, 0
		for seed = 1, 20 do
			local f = flight(seed, car(Vector3.new(-262, 3, 100), Vector3.zero), driver(MapPlan.ROUTES.FUEL[2], 100))
			f.run(14)
			bursts += f.bursts
			hits += f.hits
		end
		t.ok(bursts >= 12 and bursts <= 50, `{bursts} bursts in 20 drives`)
		t.ok(hits > 0, "nobody was hit at all")
	end)

	t.test("the driver sees it: before them for most of the chase, and when it opens fire", function()
		-- The picture of the car's camera: 19 behind and 6.5 over the car, 8 degrees down, a lens
		-- of 72, and as far up as it tips.
		local function isSeen(me, at)
			local way = me.vel.Unit
			local eye = me.at - way * 19 + Vector3.new(0, 6.5, 0)
			local pitch, half = math.rad(-8), math.rad(36)
			local to = at - eye
			local ahead = to:Dot(way)
			local side = math.abs(to:Dot(Vector3.new(-way.Z, 0, way.X)))
			local up = pitch + Rules.tipUp(eye, way, pitch, 72, at)
			return ahead > 1 and side / ahead < 1.05 and math.abs(math.atan2(to.Y, ahead) - up) < half
		end
		-- Round the town by the mill, the rail road and the depot road, and never a jump.
		local function at(x, z) return { x = x, z = z } end
		local LOOP = { at(-262, 140), at(-262, 214), at(-612, 214), at(-612, 73), at(-262, 73), at(-262, 140) }
		-- Flat out it falls behind in the bends. It was 0.19 and 0.42 at 60, and 0.03 at 100.
		for speed, least in { [60] = { 0.5, 0.9 }, [100] = { 0.2, 0.15 } } do
			local all, seen, shots, shown = 0, 0, 0, 0
			for seed = 1, 20 do
				local f = flight(seed, car(Vector3.new(-262, 3, 100), Vector3.zero), driver(LOOP, speed))
				local told = 0
				f.run(40, function(heli)
					if heli.mode == "Lock" or heli.mode == "Fire" or heli.mode == "Rest" then
						all += 1
						seen += if isSeen(f.me, heli.at) then 1 else 0
					end
					if f.bursts > told then
						told = f.bursts
						shots += 1
						shown += if isSeen(f.me, heli.at) then 1 else 0
					end
				end)
			end
			t.ok(seen / all > least[1] and shown / shots > least[2] and shots > 80, `at {speed}: {seen / all} and {shown / shots}`)
		end
	end)

	t.test("the crew's drone draws it off a car it is behind, for as long as that lasts", function()
		local with, without = 0, 0
		for seed = 1, 20 do
			for _, isDrawn in { true, false } do
				local f = flight(seed, car(Vector3.new(-262, 3, 100), Vector3.zero), driver(MapPlan.ROUTES.FUEL[2], 100))
				f.run(11)
				if isDrawn then
					t.ok(Rules.turnOn(f.heli, f.me.at + Vector3.new(0, 30, 60), 5))
					t.eq(f.heli.heat, 0)
				end
				local before = f.bursts
				f.run(5)
				if isDrawn then
					with += f.bursts - before
				else
					without += f.bursts - before
				end
			end
		end
		t.eq(with, 0)
		t.ok(without >= 5, `{without} bursts without it`)
	end)

	t.test("a burst: straight on is hit, and turning, braking or a roof is not", function()
		local from, at, vel = Vector3.new(0, 34, 40), Vector3.new(0, 3, 0), Vector3.new(110, 0, 0)
		local points = Rules.aim(from, at, vel, 0.8, newRandom(3))
		t.eq(#points, Rules.ROUNDS)
		local function count(where, reach)
			local hits = 0
			for index, point in points do
				local time = Rules.LEAD + (index - 1) * Rules.GAP
				hits += if ((where(time) - point) * FLAT).Magnitude < reach then 1 else 0
			end
			return hits
		end
		local straight = count(function(s) return at + vel * s end, Rules.HIT_CAR)
		t.ok(straight >= 2 and straight <= 3, `{straight} rounds`)
		-- 215 to the side (CarRide), up to 60 studs a second of it. A third of a second late.
		t.eq(count(function(s)
			local late = math.max(0, s - 0.35)
			return at + vel * s + Vector3.new(0, 0, math.min(60 * late, 107 * late * late))
		end, Rules.HIT_CAR), 0, "swerving")
		t.eq(count(function(s)
			local late = math.min(math.max(0, s - 0.35), 110 / 165)
			return at + vel * math.min(s, 0.35) + vel * late - Vector3.new(82 * late * late, 0, 0)
		end, Rules.HIT_CAR), 0, "braking")
		points = Rules.aim(from, at, Vector3.zero, 0.8, newRandom(4))
		t.ok(count(function() return at end, Rules.HIT_PERSON) >= 1, "standing still")
		t.eq(count(function(s) return at + Vector3.new(16 * math.max(0, s - 0.3), 0, 0) end, Rules.HIT_PERSON), 0, "walking out of its way")
	end)

	t.test("cover hides you: it loses you, looks round there, and then it goes", function()
		local me = car(OPEN, Vector3.zero)
		local f = flight(5, me, nil)
		while f.locks == 0 and f.time < 30 do
			f.run(DT)
		end
		t.eq(f.locks, 1)
		me.isHidden = true
		me.isLoud = false
		f.run(Rules.SLIPS + 0.2)
		t.eq(f.heli.mode, "Search")
		t.eq(f.lost, 1)
		local widest = 0
		f.run(12, function(heli)
			widest = math.max(widest, ((heli.spot - me.at) * FLAT).Magnitude)
		end)
		t.ok(widest > 15 and widest < 60, `looks {widest} studs round it`)
		f.run(20)
		t.eq(f.bursts, 0, "not one round")
		t.eq(f.heli.mode, "Gone")
	end)

	t.test("quiet and out of its light, nobody is found for a while", function()
		local found = 0
		for seed = 1, 20 do
			-- It heard them, and then they stopped and went forty studs to one side.
			local me = person(OPEN)
			local f = flight(seed, me, nil)
			me.at = OPEN + Vector3.new(0, 0, 44)
			f.run(9)
			found += if f.locks > 0 then 1 else 0
		end
		t.ok(found <= 8, `{found} of 20`)
	end)

	t.test("a car that brakes hard has it shoot past, but one that stays there is found", function()
		local soonest, latest, tried = math.huge, 0, 0
		for seed = 1, 20 do
			local me = car(OPEN, Vector3.new(-120, 0, 0))
			local f = flight(seed, me, function(time, who)
				local speed = if time < 3 then 120 elseif time < 3.8 then 120 * (3.8 - time) / 0.8 else 0
				who.at += Vector3.new(-speed * DT, 0, 0)
				who.vel = Vector3.new(-speed, 0, 0)
				who.isLoud = speed > 12
			end)
			f.run(3.8)
			local before = f.locks
			-- One that was too far off to hear anything has nothing to come back to.
			local hasHeard = (f.heli.heardAt - me.at * Vector3.new(1, 0, 1)).Magnitude < 60
			local found = 60
			for second = 1, 60 do
				f.run(1)
				if f.locks > before then
					found = second
					break
				end
			end
			if hasHeard then
				tried += 1
				soonest, latest = math.min(soonest, found), math.max(latest, found)
			end
		end
		t.ok(tried >= 12, `heard {tried}`)
		t.ok(soonest >= 4, `it pays to brake: {soonest} s`)
		t.ok(latest <= 15, `after {latest} s`)
	end)

	t.test("where the guards are it waits, comes when it is shot at, and leaves in the end", function()
		local place = Vector3.new(-500, 0, 398)
		local me = person(place + Vector3.new(0, 3, -30))
		local f = flight(8, me, nil, { place = place })
		f.run(12)
		t.eq(f.heli.mode, "Wait")
		t.eq(f.bursts, 0)
		Rules.hit(f.heli, "Hull", 1, me.at, {})
		t.eq(f.heli.mode, "Search")
		me.isLoud = true
		f.run(5)
		t.ok(f.locks >= 1, "it came")
		me.isLoud = false
		f.run(70)
		t.eq(f.heli.mode, "Gone")
		t.eq(f.heli.hasWaited, true, "and may be back for the way home")
	end)

	t.test("it keeps clear of hills, houses, towers, the base and the rocket", function()
		for seed = 1, 10 do
			for _, name in { "FUEL", "GUIDANCE", "KEYS" } do
				for way = 1, 2 do
					local f = flight(seed, car(Vector3.new(0, 3, 73), Vector3.zero), driver(MapPlan.ROUTES[name][way], 120))
					f.run(16, function(heli)
						local at = heli.at
						t.ok(at.Y > MapPlan.height(at.X, at.Z) + 15, `{name}{way} {seed}: {at} over {MapPlan.height(at.X, at.Z)}`)
						for _, house in MapPlan.HOUSES do
							if math.abs(at.X - house.x) < house.wide / 2 + 4 and math.abs(at.Z - house.z) < house.deep / 2 + 4 then
								t.ok(at.Y > house.tall + 3, `a house, at {at}`)
							end
						end
						for _, tower in MapPlan.TOWERS do
							t.ok(((at - Vector3.new(tower.x, 0, tower.z)) * FLAT).Magnitude > tower.wide / 2 + 2 or at.Y > tower.tall + 6, `a tower, at {at}`)
						end
						t.ok((at * FLAT - Vector3.new(0, 0, 20)).Magnitude > 78 or at.Y > 45, `the base, at {at}`)
						t.ok((at * FLAT - Vector3.new(0, 0, 340)).Magnitude > 40, `the rocket, at {at}`)
						t.ok(heli.vel.Magnitude < Rules.SPEED_CHASE + 25)
					end)
				end
			end
		end
	end)

	t.test("somebody standing about on the roof is no safer than in the yard", function()
		local roof, yard = 0, 0
		for seed = 1, 6 do
			local up = flight(seed, person(Vector3.new(-12, 30, 28)))
			up.run(60)
			roof += up.hits
			local below = flight(seed, person(Vector3.new(-12, 3, 60)))
			below.run(60)
			yard += below.hits
		end
		t.ok(roof > 6 and yard > 6, `{roof} on the roof, {yard} in the yard`)
	end)

	t.test("one player on foot can shoot it down, and it takes them a long time", function()
		-- Four hits in ten shots, five shots a second, sixteen to a clip.
		local function seconds(spot, share, people)
			local f = flight(3, person(OPEN), nil, { people = people })
			local hits, shots, time = 0, 0, 0
			while not Rules.isDown(f.heli) and time < 300 do
				shots += 1
				time += 0.21 + (if shots % 16 == 0 then 1.45 else 0)
				if shots * share - hits >= 1 then
					hits += 1
					Rules.hit(f.heli, spot, 1, nil, {})
				end
			end
			return time
		end
		local hull, engine, tail = seconds("Hull", 0.5, 1), seconds("Engine", 0.45, 1), seconds("Tail", 0.35, 1)
		t.ok(hull > 80 and hull < 150, `hull {hull}`)
		t.ok(engine > 60 and engine < hull, `engine {engine}`)
		t.ok(tail > 35 and tail < hull, `tail {tail}`)
		t.ok(seconds("Hull", 0.5, 8) < hull * 4.5, "and eight have more than twice the guns")
	end)

	t.test("somebody who stands still in the open is seen, its lamp shot out or not, and under a roof is not", function()
		for _, isBlind in { false, true } do
			for seed = 1, 6 do
				local me = person(OPEN)
				local f = flight(seed, me)
				f.heli.mode, f.heli.at, f.heli.guess = "Search", OPEN + Vector3.new(19, 43, 0), OPEN * FLAT
				if isBlind then
					f.heli.lamp = 0
				end
				f.run(11)
				t.ok(f.locks > 0, `seed {seed}, blind {isBlind}: it hangs there and does nothing`)
			end
		end
		local me = person(OPEN)
		me.isHidden = true
		local f = flight(2, me)
		f.heli.mode, f.heli.at, f.heli.guess, f.heli.lamp = "Search", OPEN + Vector3.new(19, 43, 0), OPEN * FLAT, 0
		f.run(8)
		t.eq(f.locks, 0)
	end)

	t.test("nobody stands still under it for long: the third burst is the last, alone, and the second with others", function()
		for _, case in { { isAlone = true, most = 3 }, { isAlone = false, most = 2 } } do
			for seed = 1, 6 do
				local f = flight(seed, person(OPEN), nil, { isAlone = case.isAlone })
				local each = Rules.HARM_PERSON * (if case.isAlone then Rules.ALONE else 1)
				while f.hits * each < 100 and f.time < 60 do
					f.run(DT)
				end
				t.ok(f.hits * each >= 100, "still standing")
				t.ok(f.bursts <= case.most and f.bursts > 1, `{f.bursts} bursts`)
			end
		end
	end)

	t.test("left alone it mends slowly, and no more than the fifth it is in; what broke stays broken", function()
		local me = person(OPEN)
		me.isHidden = true
		local f = flight(3, me)
		f.heli.mode, f.heli.at = "Search", OPEN + Vector3.new(30, 43, 0)
		for _ = 1, math.ceil(Rules.HULL * 0.5) do Rules.hit(f.heli, "Hull", 1, nil, {}) end
		f.heli.lamp = 0
		local before = f.heli.hull
		f.run(Rules.MEND_AFTER - 1)
		t.eq(f.heli.hull, before, "not at once")
		f.run(4)
		t.ok(f.heli.hull > before and f.heli.hull < before + Rules.HULL * 0.05, "slowly")
		for _ = 1, 60 * 60 do
			f.heli.lostFor = 0 -- it does not give up
			f.run(DT)
		end
		t.ok(Rules.health(f.heli) <= 0.6 + 1e-6 and Rules.health(f.heli) > 0.58, `{Rules.health(f.heli)}`)
		t.eq(f.heli.lamp, 0)
	end)

	t.test("six magazines from the rifle, and no cheap way round", function()
		local rifle = Pretend.new(".").load("src/shared/Gunplay").GUNS.Rifle
		local function magazines(spot)
			local f = flight(3, person(OPEN), nil, { people = 1 })
			local hits = 0
			while not Rules.isDown(f.heli) do
				-- A dead engine is no target any more.
				Rules.hit(f.heli, if spot == "Engine" and f.heli.engine <= 0 then "Hull" else spot, rifle.much, nil, {})
				hits += 1
			end
			return hits / rifle.clip
		end
		local hull, engine, tail = magazines("Hull"), magazines("Engine"), magazines("Tail")
		t.ok(hull >= 6 and hull < 6.5, `hull {hull}`)
		t.ok(engine >= 5 and engine < hull, `engine {engine}`)
		t.ok(tail >= 4 and tail < hull, `tail {tail}`)
	end)

	t.test("hurt it breaks off, well away from them, and comes back for more", function()
		local f = flight(3, person(OPEN), nil, { people = 1 })
		f.heli.mode, f.heli.at = "Search", OPEN + Vector3.new(20, 40, 0)
		f.heli.guess = OPEN * FLAT
		for _ = 1, math.ceil(Rules.HULL * Rules.DUCKS) do Rules.hit(f.heli, "Hull", 1, nil, {}) end
		t.eq(f.heli.mode, "Rest")
		t.ok(f.heli.duckTill > f.heli.clock)
		local far, isBack = 0, false
		local view = { preys = { person(OPEN) }, place = nil, isOver = false, isAlone = true }
		for _ = 1, 60 * 12 do
			Rules.step(f.heli, 1 / 60, view)
			local off = ((f.heli.at - OPEN) * FLAT).Magnitude
			far = math.max(far, off)
			isBack = isBack or (far > 90 and off < 60)
		end
		t.ok(far > 90, `only {far}`)
		t.ok(isBack, "it stays away")
		t.ok(not Rules.isDown(f.heli))
	end)

	t.test("what breaks shows: no light and it is half blind, no engine and it is slow", function()
		local f = flight(4, car(OPEN, Vector3.zero), nil)
		while f.locks == 0 and f.time < 30 do
			f.run(DT)
		end
		local broke = nil
		for _ = 1, Rules.LAMP do
			broke = Rules.hit(f.heli, "Lamp", 1, nil, {}) or broke
		end
		t.eq(broke, "Lamp")
		t.eq(f.heli.mode, "Rest", "it has let go of them")
		t.eq(Rules.wide(f.heli), Rules.BLIND_WIDE)
		f.me.isLoud = false
		f.run(Rules.EYES_TAKE)
		t.eq(f.locks, 1, "without a light it does not find what is quiet")
		f.run(14)
		t.ok(f.locks > 1, "unless that stays right under it")
		f.heli.engine = Rules.ENGINE
		broke = nil
		for _ = 1, Rules.ENGINE do
			broke = Rules.hit(f.heli, "Engine", 1, nil, {}) or broke
		end
		t.eq(broke, "Engine")
		f.isOver = true
		f.run(3)
		t.ok((f.heli.vel * FLAT).Magnitude <= Rules.SPEED_LAME + 1)
	end)

	t.test("it never comes down on a road, the base, a place, a tree or in the water", function()
		local random = newRandom(77)
		local b = MapPlan.BOUNDS
		local count = 0
		for _ = 1, 400 do
			local at = Vector3.new(random:NextNumber(b.x0, b.x1), 36, random:NextNumber(b.z0, b.z1))
			if (at * FLAT - Vector3.new(0, 0, 20)).Magnitude < 95 then
				continue -- it is never there
			end
			local vel = Vector3.new(random:NextNumber(-120, 120), 0, random:NextNumber(-120, 120))
			local heli = Rules.new(random, at, 1)
			heli.at, heli.vel = at, vel
			Rules.hit(heli, "Tail", 999, nil, { { key = 1, at = at * FLAT, vel = Vector3.zero } })
			t.eq(heli.mode, "Down")
			local lands: any = nil
			for _ = 1, 200 do
				for _, event in Rules.step(heli, DT, { preys = {}, isAlone = true, isOver = false }) do
					lands = event
				end
				local low = heli.at
				if low.Y < 14 and heli.mode == "Down" then
					t.ok((low * FLAT - Vector3.new(0, 0, 20)).Magnitude > 100, `over the base at {low}`)
				end
			end
			t.eq(heli.mode, "Wreck")
			t.eq(lands.kind, "Crash")
			local x, z = lands.at.X, lands.at.Z
			t.ok(MapPlan.toRoad(x, z) >= 18, `on a road: {x}, {z}`)
			t.ok(x * x + (z - 20) ^ 2 >= 170 ^ 2, "on the base")
			t.ok(not MapPlan.isWater(x, z) and not MapPlan.isBuilt(x, z, 14), `{x}, {z}`)
			t.ok(((lands.at - at) * FLAT).Magnitude >= 24, "on somebody")
			count += if ((lands.at - at) * FLAT).Magnitude < 260 then 1 else 0
		end
		t.ok(count > 300, `{count}: mostly where they can see it`)
	end)

	t.test("the joints and the shape are those of the model from Blender", function()
		local parts = serde.decode("json", fs.readFile("assets/helicopter/parts.json"))
		local text = fs.readFile("assets/helicopter/build_helicopter.py")
		for name, joint in Rules.JOINTS do
			if name == "Hull" then
				continue
			end
			local x, y, z = string.match(text, `"{name}", "Hull", %(([%d%.%-]+), ([%d%.%-]+), ([%d%.%-]+)%)`)
			t.ok(x, `{name} is not in FRAME`)
			t.ok((Vector3.new(tonumber(x), tonumber(y), tonumber(z)) - joint).Magnitude < 0.001, name)
		end
		local total = 0
		for name, part in parts.parts do
			t.ok(Rules.JOINTS[part.bone], name)
			t.ok(part.triangles < 10000, name)
			total += part.triangles
		end
		t.ok(total < 25000, tostring(total))
	end)

	-- ON THE SERVER --------------------------------------------------------------------------

	-- A strike on the wide map with somebody in the car. Everything with an AlignPosition is
	-- where it is told to be.
	local function strike(crew, sky)
		local s = Strike.setup(crew or 1, { isWide = true })
		local space = s.world.services.Workspace
		s.world.isStudio = true -- for HuntHeli
		s.booms, s.points = 0, {}
		s.world.services.RunService.Heartbeat:Connect(function()
			for _, item in s.folder and s.folder:GetDescendants() or {} do
				if item:IsA("AlignPosition") and not item.Parent.Anchored then
					local at = item.Parent.CFrame
					item.Parent.CFrame = CFrame.new(item.Position) * (item.Parent.AlignOrientation.CFrame.Rotation)
					for _, target in s.folder:GetDescendants() do
						if target:IsA("BasePart") and target ~= item.Parent then
							target.CFrame = item.Parent.CFrame * at:ToObjectSpace(target.CFrame)
						end
					end
				end
			end
		end)
		s.round.HeliFire.FireAllClients = function(_, points)
			table.insert(s.points, points)
		end
		local hunt = s.Sortie.hunt
		s.Sortie.hunt = function(options)
			options.sky = sky
			hunt(options)
		end
		function s.look()
			s.folder = space.Sorties:FindFirstChild("Helicopter")
			return s.folder and s.folder:FindFirstChild("HeliHull")
		end
		function s.mode()
			local hull = s.look()
			return hull and hull:GetAttribute("Mode")
		end
		-- Down the west road and round by the mill, as long as it takes.
		function s.cruise(seconds, speed)
			local path = MapPlan.smooth(MapPlan.ROUTES.FUEL[2], 48, 4)
			s.gone = s.gone or 30
			for _ = 1, math.floor(seconds * 10) do
				s.gone = math.min(#path - 1, s.gone + (speed or 80) / 40)
				local index = math.floor(s.gone)
				local a, b = path[index], path[index + 1]
				local chassis = s.car.model.PrimaryPart
				chassis.CFrame = CFrame.new(a.x, 3, a.z)
				chassis.AssemblyLinearVelocity = Vector3.new(b.x - a.x, 0, b.z - a.z).Unit * (speed or 80)
				for _, player in s.seated do
					s.at(player, chassis.CFrame)
				end
				s.world.run(0.1)
				s.look()
			end
		end
		return s
	end

	t.test("on a strike: forced it comes, one at a time, hurts the car only after its light, and goes with the strike", function()
		local s = strike(1)
		s.world.services.Workspace:SetAttribute("HuntHeli", true)
		s.hunt("FUEL")
		s.sit(s.players[1])
		s.world.run(0.3)
		local most, wasLocked = 0, false
		local modes = {}
		s.world.services.RunService.Heartbeat:Connect(function()
			local count = 0
			for _, item in s.world.services.Workspace.Sorties:GetChildren() do
				count += if item.Name == "Helicopter" then 1 else 0
			end
			most = math.max(most, count)
			local mode = s.mode()
			if mode then
				modes[mode] = true
			end
			wasLocked = wasLocked or mode == "Lock"
			if not wasLocked then
				t.eq(s.car.model:GetAttribute("Hull") or 100, 100)
			end
		end)
		s.cruise(4)
		t.ok(s.look(), "it is there")
		s.cruise(24, 60)
		t.eq(most, 1)
		t.ok(modes.Search and modes.Lock and modes.Fire, "it hunted them")
		t.ok(#s.points >= 1)
		s.Sortie.endHunt()
		s.world.run(20)
		t.eq(s.look(), nil, "nothing is left of it")
		for target in s.targets do
			t.ok(not string.find(target.Name, "Heli"), target.Name)
		end
	end)

	t.test("shot down: it lies there, it is not in the way, and it stays down that day", function()
		local key = {}
		local s = strike(1, function() return { key = key, number = 4, nerve = 3 } end)
		s.world.services.Workspace:SetAttribute("HuntHeli", true)
		s.hunt("FUEL")
		s.sit(s.players[1])
		s.world.run(0.3)
		s.cruise(6)
		local hull = s.look()
		t.ok(hull)
		t.eq(s.world.load("src/server/Helicopter").isUp(), true)
		t.eq(s.world.load("src/server/Helicopter").share(4), 2)
		s.world.services.Workspace:SetAttribute("HuntHeli", nil)
		local onTail = nil
		for target, onHit in s.targets do
			onTail = if target.Name == "HeliTail" then onHit else onTail
		end
		for _ = 1, 145 do
			onTail(s.players[1], SHOT)
		end
		t.eq(s.mode(), "Down")
		t.eq(hull:GetAttribute("TailOut"), true)
		for target in s.targets do
			t.ok(not string.find(target.Name, "Heli"), "nobody aims at it any more")
		end
		t.eq(s.world.load("src/server/Helicopter").share(4), 4)
		s.world.run(7)
		t.eq(s.mode(), "Wreck")
		local block = s.folder:FindFirstChild("HeliWreck")
		t.ok(block and MapPlan.toRoad(block.CFrame.Position.X, block.CFrame.Position.Z) > 14)
		s.world.run(Rules.WRECK + 2)
		t.eq(s.look(), nil, "and cleared away")
		-- Again and again on that day: never.
		for _ = 1, 8 do
			s.Sortie.endHunt()
			s.gone = 30
			s.hunt("FUEL")
			s.world.run(0.3)
			table.clear(s.seated)
			s.players[1].Character.Humanoid.SeatPart = nil
			s.sit(s.players[1])
			s.cruise(6)
			t.eq(s.look(), nil)
		end
		-- The next one it can be back.
		key = {}
		local came = false
		for _ = 1, 8 do
			s.Sortie.endHunt()
			s.gone = 30
			s.hunt("FUEL")
			s.world.run(0.3)
			table.clear(s.seated)
			s.players[1].Character.Humanoid.SeatPart = nil
			s.sit(s.players[1])
			s.cruise(6)
			came = came or s.look() ~= nil
		end
		t.ok(came, "another day, another one")
	end)

	t.test("strike or no strike: it comes for whoever is away from the base, and never to the base", function()
		local s = strike(2, function() return { key = "day", number = 1, nerve = 0 } end)
		local Helicopter = s.world.load("src/server/Helicopter")
		local sky = { key = "roam", number = 1, nerve = 0 }
		local function run(seconds, each)
			for _ = 1, seconds * 10 do
				if each then
					each()
				end
				Helicopter.roam(s.Sortie.roaming(), sky)
				s.world.run(0.1)
			end
		end
		-- Everybody at home: nothing comes, however long.
		for _, player in s.players do
			s.at(player, CFrame.new(0, 3, 60))
		end
		run(90)
		t.eq(s.look(), nil, "not to the base")
		-- One of them walks about far off, with no vehicle anywhere near.
		s.at(s.players[1], CFrame.new(-250, 3, 90))
		local wasThere = false
		run(80, function()
			s.players[1].Character.Humanoid.Health = 100
			wasThere = wasThere or s.look() ~= nil
		end)
		t.ok(wasThere, "after a while it comes for somebody on foot")
		-- And it gives up at once when they are home again.
		s.at(s.players[1], CFrame.new(0, 3, 60))
		run(25)
		t.eq(s.look(), nil, "home, and it is gone")
	end)

	t.test("the first trip of a first day is left in peace, whatever the dice say", function()
		for seed = 1, 6 do
			local key = {}
			local s = strike(1, function() return { key = key, number = 1, nerve = 3 } end)
			s.world.isStudio = false
			s.hunt("FUEL")
			s.sit(s.players[1])
			s.world.run(0.3)
			s.cruise(9)
			t.eq(s.look(), nil, tostring(seed))
		end
	end)

	-- ON A SCREEN ---------------------------------------------------------------------------------

	local function screen(isMesh)
		local w = Pretend.new(".")
		w.addPlayer("Me", 1)
		local space = w.services.Workspace
		rawget(space, "_").props.BulkMoveTo = function(_, parts, places)
			for index, part in parts do
				part.CFrame = places[index]
			end
		end
		space.Terrain = w.new("Terrain", "Terrain")
		space.CurrentCamera = { CFrame = CFrame.new(0, 5, 0) }
		w.stubs["src/client/Cinema"] = { shake = function() end }
		local heard = {}
		w.stubs["src/client/Foley"] = { at = function(name) heard[name] = (heard[name] or 0) + 1 return true end }
		if isMesh then
			local folder = w.new("Folder", "HelicopterModel")
			for name, part in serde.decode("json", fs.readFile("assets/helicopter/parts.json")).parts do
				local mesh = w.new("MeshPart", name)
				mesh.Size = Vector3.new(part.size[1], part.size[2], part.size[3])
				mesh.CFrame = CFrame.new(part.center[1], part.center[2], part.center[3])
				mesh.Transparency = 0
				mesh.Color = Color3.fromRGB(58, 63, 55)
				if not part.plain then
					w.new("SurfaceAppearance", "SurfaceAppearance").Parent = mesh
				end
				mesh.Parent = folder
			end
			folder.Parent = w.services.ReplicatedStorage
		end
		local round = w.new("Folder", "Round")
		w.new("RemoteEvent", "HeliFire").Parent = round
		w.load("src/client/Helicopter").start(round)
		local hull = w.new("Model", "HeliHull")
		local body = w.new("Part", "Body")
		body.Size = Rules.BOXES.Hull.size
		body.CFrame = CFrame.new(0, 36, -40)
		body.Parent = hull
		hull:SetAttribute("Mode", "Search")
		hull:SetAttribute("Spot", Vector3.new(0, 0, -70))
		hull.Parent = space
		w.tag(hull, "Helicopter")
		w.run(1)
		return w, hull, space.HelicopterFx, heard, round
	end

	t.test("its gun points at what it shoots at, also when that is behind it", function()
		local w, hull, fx, _, round = screen(false)
		-- The light is ahead of it, and who it shoots at is not.
		for _, at in { Vector3.new(60, 0, -10), Vector3.new(-50, 0, 10), Vector3.new(20, 0, 30), Vector3.new(0, 0, -90) } do
			hull:SetAttribute("Mode", "Fire")
			local points = {}
			for index = 1, Rules.ROUNDS do
				points[index] = at
			end
			round.HeliFire.OnClientEvent:Fire(points)
			w.run(Rules.LEAD + Rules.GAP * 2)
			local gun = nil
			for _, part in fx.HeliFigure:GetChildren() do
				if part.Size == Vector3.new(0.72, 0.62, 1.5) then
					gun = part.CFrame -- its housing (HeliFigure.luau, the cannon)
				end
			end
			local off = math.deg(math.acos(math.clamp(gun.LookVector:Dot((at - gun.Position).Unit), -1, 1)))
			t.ok(off < 14, `{at}: {off} degrees off`)
			w.run(2)
		end
	end)

	for _, isMesh in { false, true } do
		t.test(`on a screen, {if isMesh then "from Blender" else "out of parts"}: white while it looks, red when it has you, dark when it is out`, function()
			local w, hull, fx, heard, round = screen(isMesh)
			local figure = fx:FindFirstChild("HeliFigure")
			t.ok(figure)
			local count = #figure:GetChildren()
			t.ok(count < 210 and count > (if isMesh then 20 else 100), tostring(count))
			local nose, tail = 0, 0
			for _, part in figure:GetChildren() do
				if part.Name ~= "Disc" then
					local z = part.CFrame.Position.Z + 37 -- the hull's joint is three behind the middle that is shot at
					nose, tail = math.min(nose, z), math.max(tail, z)
				end
			end
			t.ok(nose < -8 and tail > 6, `{nose} to {tail}`)
			if isMesh then
				for _, part in figure:GetChildren() do
					if part:FindFirstChildOfClass("SurfaceAppearance") then
						t.eq(part.Color, Color3.new(1, 1, 1), `{part.Name}: nothing under its picture tints it`)
					end
				end
			end
			local pool = fx.HeliLight
			local light = pool:FindFirstChildOfClass("PointLight")
			t.eq(pool.Transparency, 1, "no disc on the ground")
			t.ok(light.Enabled and light.Color.G > 0.7, "white")
			t.ok((pool.CFrame.Position - Vector3.new(0, 0, -70)).Magnitude < 1)
			hull:SetAttribute("Mode", "Lock")
			w.run(0.2)
			t.ok(light.Color.R > 0.9 and light.Color.G < 0.3, "red")
			t.eq(heard.HeliSeen, 1)
			hull:SetAttribute("Mode", "Fire")
			local points = {}
			for index = 1, Rules.ROUNDS do
				points[index] = Vector3.new(index, 0, -70)
			end
			round.HeliFire.OnClientEvent:Fire(points)
			w.run(2)
			t.eq(heard.HeliShot, Rules.ROUNDS)
			t.eq(heard.HeliRound, Rules.ROUNDS)
			-- The dart: blue, down, a ring, and nothing left of it.
			hull:SetAttribute("Mode", "Pulse")
			w.run(0.2)
			t.ok(light.Color.B > 0.9 and light.Color.R < 0.4, "blue")
			hull:SetAttribute("Dart", Vector3.new(4, 0, -60))
			w.run(0.2)
			t.ok(fx:FindFirstChild("HeliDart"))
			w.run(Rules.DART_FLIES + 0.6)
			t.eq(fx:FindFirstChild("HeliDart"), nil)
			t.eq(fx:FindFirstChild("HeliRing"), nil)
			t.eq(heard.HeliPulse, 1)
			hull:SetAttribute("LampOut", true)
			hull:SetAttribute("Mode", "Search")
			w.run(0.2)
			t.eq(light.Enabled, false)
			-- One that is cut short stops at once.
			round.HeliFire.OnClientEvent:Fire(points)
			hull:SetAttribute("TailOut", true)
			hull:SetAttribute("Mode", "Down")
			w.run(2)
			t.eq(heard.HeliShot, Rules.ROUNDS)
			hull:SetAttribute("Mode", "Wreck")
			w.run(1)
			t.eq(heard.HeliWreck, 1)
			hull:Destroy()
			w.run(0.1)
			for _, item in fx:GetChildren() do
				t.ok(item.Name ~= "HeliFigure" and item.Name ~= "HeliLight" and item.Name ~= "HeliGround", item.Name)
			end
		end)
	end
end
