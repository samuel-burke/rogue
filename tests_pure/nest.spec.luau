--!nocheck
-- The machine EON runs from and its guards (src/shared/NestRules.luau): the fight
-- is fair to a thumb, and nothing stands in anything else at any of the places.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local WALK = 16
local ROOT = 2.9 -- a body's middle over the ground
local FRAME = 1 / 60

-- The real sites, with nothing on top of the props.
local function sites()
	local world = Pretend.new(".")
	world.stubs["src/server/Props"] = { place = function() end, fit = function() end, has = function() return false end }
	local folder, list = world.load("src/server/SortieSites").build()
	return folder, list
end

-- Two boxes on the ground, from above. `room` is how much air they need.
local function overlap(a, b, room)
	local function corners(box)
		local x, z = box.size.X / 2 + room / 2, box.size.Z / 2 + room / 2
		local made = {}
		for _, c in { { x, z }, { x, -z }, { -x, z }, { -x, -z } } do
			local at = box.at * Vector3.new(c[1], 0, c[2])
			table.insert(made, Vector3.new(at.X, 0, at.Z))
		end
		return made
	end
	local ca, cb = corners(a), corners(b)
	for _, box in { a, b } do
		for _, axis in { box.at.RightVector, box.at.LookVector } do
			local a0, a1, b0, b1 = math.huge, -math.huge, math.huge, -math.huge
			for i = 1, 4 do
				local pa, pb = ca[i]:Dot(axis), cb[i]:Dot(axis)
				a0, a1 = math.min(a0, pa), math.max(a1, pa)
				b0, b1 = math.min(b0, pb), math.max(b1, pb)
			end
			if a1 <= b0 or b1 <= a0 then
				return false
			end
		end
	end
	return true
end

local function isBlocked(from, to, box)
	local a, b = box.at:PointToObjectSpace(from), box.at:PointToObjectSpace(to)
	local way = b - a
	local t0, t1 = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local half = box.size[axis] / 2
		if math.abs(way[axis]) < 1e-6 then
			if math.abs(a[axis]) > half then
				return false
			end
		else
			local u, v = (-half - a[axis]) / way[axis], (half - a[axis]) / way[axis]
			t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
		end
	end
	return t0 < t1
end

return function(t)
	local Rules = Pretend.new(".").load("src/shared/NestRules")
	if require("@lune/process").env.ROGUE_WIDE == "1" then
		Rules.PLACES = Pretend.new(".").load("src/shared/MapPlan").PLACES
	end

	-- One guard and one body, until it fires. `move` says how fast the body goes
	-- in each mood. True if it was hit.
	local function duel(from, start, move, ping)
		local aim, at, spot = Rules.newAim(0), start, start
		Rules.follow(aim)
		for _ = 1, 600 do
			local what = Rules.step(aim, FRAME, true, ping or 0)
			if what == "Fire" then
				return Rules.isOnLine(at, from, spot)
			end
			at += move(aim) * FRAME
			if aim.mood == "Follow" then
				spot = Rules.chase(spot, at, FRAME)
			end
		end
		error("it never fired")
	end

	local GUARDS = { Vector3.new(0, 12, -20), Vector3.new(25, 9, 10), Vector3.new(-40, 13, 5), Vector3.new(4, 11, 4) }
	local BODY = Vector3.new(0, ROOT, 0)

	t.test("standing still is a hit, a sidestep once it locks is not", function()
		for _, from in GUARDS do
			t.ok(duel(from, BODY, function()
				return Vector3.zero
			end), `{from} misses somebody who stands`)
			local flat = ((BODY - from) * Vector3.new(1, 0, 1)).Unit
			local side = Vector3.new(-flat.Z, 0, flat.X)
			for _, way in { side, -side } do
				t.ok(not duel(from, BODY, function(aim)
					return if aim.mood == "Lock" then way * WALK else Vector3.zero
				end), `{from} hits a sidestep`)
				-- And with half of the lock gone before they see it.
				t.ok(not duel(from, BODY, function(aim)
					return if aim.mood == "Lock" and aim.left < Rules.LOCK / 2 then way * WALK else Vector3.zero
				end), `{from} hits a late sidestep`)
			end
		end
	end)

	t.test("somebody who keeps running sideways is never hit", function()
		for _, from in GUARDS do
			local flat = ((BODY - from) * Vector3.new(1, 0, 1)).Unit
			t.ok(not duel(from, BODY, function()
				return Vector3.new(-flat.Z, 0, flat.X) * WALK
			end))
		end
	end)

	t.test("with the core in their arms they can still dodge", function()
		for _, from in GUARDS do
			local flat = ((BODY - from) * Vector3.new(1, 0, 1)).Unit
			t.ok(not duel(from, BODY, function(aim)
				return if aim.mood == "Lock" then Vector3.new(-flat.Z, 0, flat.X) * WALK * 0.62 else Vector3.zero
			end))
		end
	end)

	t.test("the line follows, stands still, fires, and rests", function()
		local aim = Rules.newAim(0)
		Rules.follow(aim)
		local seen, clock = {}, 0
		while #seen < 2 do
			clock += FRAME
			local what = Rules.step(aim, FRAME, true, 0)
			if what then
				table.insert(seen, { what, clock })
			end
		end
		t.eq(seen[1][1], "Lock")
		t.eq(seen[2][1], "Fire")
		t.ok(math.abs(seen[1][2] - 1.1) < 0.05 and math.abs(seen[2][2] - 1.55) < 0.06)
		t.eq(aim.mood, "Rest")
		t.ok(math.abs(aim.left - Rules.REST) < 0.05)
		-- A slow phone gets its delay back, up to a point.
		t.ok(math.abs(Rules.lockSeconds(0.1) - 0.55) < 1e-6)
		t.ok(math.abs(Rules.lockSeconds(3) - 0.65) < 1e-6)
	end)

	t.test("out of sight long enough and it gives up", function()
		local aim = Rules.newAim(0)
		Rules.follow(aim)
		local what = nil
		for _ = 1, 30 do
			what = what or Rules.step(aim, FRAME, false, 0)
		end
		t.eq(what, "Lost")
		t.eq(aim.mood, "Rest")
	end)

	t.test("alone there is one line at a time", function()
		t.eq(Rules.aimers(1), 1)
		t.eq(Rules.aimers(2), 1)
		t.eq(Rules.aimers(3), 2)
		t.eq(Rules.aimers(8), 4)
		t.eq(Rules.hits(1), 18)
		t.eq(Rules.hits(3), 24)
		-- Four shots to go down (Samuel, Dec 26: they have to be dangerous).
		t.ok(Rules.DAMAGE * 3 < 100)
	end)

	-- Where people stand in a fight: all over the ground before the machine, and at
	-- its plugs. In its own space.
	local PEOPLE = {}
	for x = -18, 18, 6 do
		for z = -34, -3, 4 do
			table.insert(PEOPLE, Vector3.new(x, 3, z))
		end
	end

	t.test("they swing about, not too fast for a thumb", function()
		for slot = 1, Rules.MOST do
			for _, person in { Vector3.new(0, 3, -4), Vector3.new(8, 3, -30), Vector3.new(0, 3, -15) } do
				local last, far, fast = nil, 0, 0
				local side = Rules.side(person, Vector3.new(0, 0, 1))
				for clock = 0, 60, 0.05 do
					local at = Rules.pose(slot, clock, person, side)
					t.ok(at.Z <= Rules.FACE - 3, `guard {slot} is in the machine`)
					if last then
						far += (at - last).Magnitude
						fast = math.max(fast, (at - last).Magnitude / 0.05)
					end
					last = at
				end
				t.ok(far / 60 > 2.5, `guard {slot} hangs still`)
				t.ok(fast < 14, `guard {slot} is too fast for a thumb: {fast}`)
			end
		end
	end)

	t.test("they are never overhead: low enough to aim at, and a good way off", function()
		local close, all = 0, 0
		for _, person in PEOPLE do
			local side = Rules.side(person, Vector3.new(0, 0, 1))
			for slot = 1, Rules.MOST do
				for clock = 0, 30, 0.5 do
					local way = Rules.pose(slot, clock, person, side) - (person + Vector3.new(0, 2, 0))
					local flat = Vector3.new(way.X, 0, way.Z).Magnitude
					local up = math.deg(math.atan2(way.Y, flat))
					t.ok(up < 45, `guard {slot} is {up} degrees over somebody at {person}`)
					all += 1
					close += if flat < 11 then 1 else 0
				end
			end
		end
		t.ok(close / all < 0.12, `{math.round(close / all * 100)}% of the time too close`)
	end)

	t.test("they turn round somebody who walks through, and never jump", function()
		local side, last = Rules.side(Vector3.new(0, 3, -34), Vector3.new(0, 0, 1)), nil
		for frame = 0, 600 do
			-- From behind the walls to the plugs, at a walk.
			local person = Vector3.new(1, 3, -34 + math.min(frame / 60 * 5, 30))
			side = Rules.turn(side, Rules.side(person, side), 1 / 60)
			t.ok(math.abs(side.Magnitude - 1) < 1e-3)
			if last then
				t.ok(side:Dot(last) > 0.999)
			end
			last = side
		end
		t.ok(last.Z < -0.9, "in front of whoever stands at the plugs")
	end)

	t.test("the eye or a blast spoils an aim, any other hit holds it up", function()
		local function after(mood, much, isWeak)
			local aim = Rules.newAim(0)
			aim.mood = mood
			local isSpoilt = Rules.flinch(aim, much, isWeak)
			return isSpoilt, aim.mood
		end
		t.eq(after("Follow", 1, false), false)
		t.eq(after("Follow", 2, true), true)
		t.eq(after("Follow", 3.5, false), true)
		t.eq(after("Lock", 1, false), false)
		t.eq(after("Lock", 2, true), true)
		t.eq(after("Lock", 3.5, false), true)
		t.eq(after("Rest", 4, false), false)
		t.eq(select(2, after("Follow", 2, true)), "Rest")
		-- A body hit buys time, and never more than a whole new line would take.
		local aim = Rules.newAim(0)
		Rules.follow(aim)
		aim.left = 0.2
		Rules.flinch(aim, 1, false)
		t.eq(aim.mood, "Follow")
		t.ok(math.abs(aim.left - 0.2 - Rules.JOLT) < 1e-6)
		-- Samuel, Dec 26: "Bots are too weak". Whoever keeps the trigger down is shot at.
		for _ = 1, 9 do
			Rules.flinch(aim, 1, false)
		end
		t.ok(math.abs(aim.left - 0.2 - Rules.JOLT_MOST) < 1e-6)
		-- Nor can its aim be spoilt over and over.
		t.eq(Rules.flinch(aim, 2, true), true)
		Rules.follow(aim)
		t.eq(Rules.flinch(aim, 2, true), false)
		t.eq(aim.mood, "Follow")
		for _ = 1, 50 do
			Rules.step(aim, 0.1, true, 0)
		end
		Rules.follow(aim)
		t.eq(Rules.flinch(aim, 2, true), true, "a while later it can")
	end)

	local folder, list = sites()
	for _, site in list do
		local place = Rules.PLACES[site.part]
		local boxes = Rules.boxes(place)
		local others = {}
		for _, item in folder:GetChildren() do
			if item.Name == "Block" then
				table.insert(others, { name = `block at {item.Position}`, at = item.CFrame, size = item.Size })
			end
		end

		t.test(`{site.part}: the core stands where the case does`, function()
			local core = Rules.frame(place) * Rules.CORE
			t.ok((core - site.case).Magnitude < 0.05, `{core} for {site.case}`)
		end)

		t.test(`{site.part}: nothing stands in anything else`, function()
			for index, box in boxes do
				for _, other in others do
					t.ok(not overlap(box, other, 1), `{box.name} is in the {other.name}`)
				end
				for later = index + 1, #boxes do
					local isRow = index <= 3 and later <= 3 -- the racks touch
					t.ok(not overlap(box, boxes[later], if isRow then 0 else 0.8), `{box.name} is in {boxes[later].name}`)
				end
				-- On the ground past the trench.
				for _, corner in { Vector3.new(1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(-1, 0, -1) } do
					local module = box.at * (box.size / 2 * corner)
					local isIn = false
					for _, r in site.island do
						isIn = isIn or (module.X > r.x0 and module.X < r.x1 and module.Z > r.z0 and module.Z < r.z1)
					end
					t.ok(isIn, `{box.name} hangs over`)
				end
			end
		end)

		t.test(`{site.part}: the landing and the run-up are clear`, function()
			local ramp = site.farRamp
			local from, to = ramp.spot, site.far.Position
			local middle = (from + to) / 2
			local lane = {
				at = CFrame.lookAt(Vector3.new(middle.X, 0, middle.Z), Vector3.new(to.X, 0, to.Z)),
				size = Vector3.new(ramp.wedge.Size.X, 10, (from - to).Magnitude + 10),
			}
			for _, box in boxes do
				t.ok(not overlap(box, lane, 4), `{box.name} is in the way of the car`)
			end
		end)

		t.test(`{site.part}: there is a way between the walls to every plug`, function()
			-- Room to walk on all sides of a wall, and in front of the racks.
			local frame = Rules.frame(place)
			local front = { at = frame * CFrame.new(-2, 0, -5), size = Vector3.new(18, 5, 6) }
			for index = 5, #boxes do
				t.ok(not overlap(boxes[index], front, 0), `{boxes[index].name} blocks the plugs`)
			end
			for _, other in others do
				t.ok(not overlap(other, front, 0), `the {other.name} blocks the plugs`)
			end
		end)

		t.test(`{site.part}: the guards stay over the site and out of everything`, function()
			local frame = Rules.frame(place)
			-- Each time somebody else, somewhere else.
			for slot = 1, Rules.MOST do
				for step = 0, 600 do
					local clock = step / 10
					local person = PEOPLE[(step * 7 + slot) % (#PEOPLE + 1)]
					local at = frame * Rules.pose(slot, clock, person, Rules.side(person, Vector3.new(0, 0, 1)))
					local isIn = false
					for _, r in site.island do
						isIn = isIn or (at.X > r.x0 and at.X < r.x1 and at.Z > r.z0 and at.Z < r.z1)
					end
					t.ok(isIn, `guard {slot} leaves at {at}`)
					t.ok(at.Y > 5.5)
					for _, group in { others, boxes } do
						for _, box in group do
							local own = box.at:PointToObjectSpace(at)
							local half = box.size / 2
							local isIn = math.abs(own.X) < half.X + 1.5 and math.abs(own.Y) < half.Y + 0.7 and math.abs(own.Z) < half.Z + 1.5
							t.ok(not isIn, `guard {slot} is in {box.name} at {at}`)
						end
					end
				end
			end
		end)

		t.test(`{site.part}: a body close behind a wall cannot be seen`, function()
			local frame = Rules.frame(place)
			local heart = frame * Vector3.new(0, 0, -9.5)
			for index, cover in place.covers do
				local box = boxes[4 + index]
				local away = (box.at.Position - heart) * Vector3.new(1, 0, 1)
				local out = if away:Dot(box.at.LookVector) > 0 then box.at.LookVector else -box.at.LookVector
				local body = Vector3.new(box.at.X, Rules.TOP + 3, box.at.Z) + out * (cover.deep / 2 + 1.1)
				-- In reach of a guard's line all the same, so it matters.
				t.ok((body - heart).Magnitude < Rules.RANGE)
				local own = frame:PointToObjectSpace(body)
				local side = Rules.side(own, Vector3.new(0, 0, 1))
				local hidden, all = 0, 0
				for slot = 1, 4 do
					for clock = 0, 40, 0.25 do
						all += 1
						hidden += if isBlocked(frame * Rules.pose(slot, clock, own, side), body, box) then 1 else 0
					end
				end
				t.ok(hidden / all > 0.95, `wall {index} hides only {math.round(hidden / all * 100)}%`)
				-- Three steps out from behind it the machine's guards are in sight.
				local open = body + box.at.RightVector * (cover.wide / 2 + 3)
				local there = frame:PointToObjectSpace(open)
				local seen = 0
				for clock = 0, 40, 0.25 do
					for slot = 1, 3 do
						if not isBlocked(frame * Rules.pose(slot, clock, there, Rules.side(there, side)), open, box) then
							seen += 1
							break
						end
					end
				end
				t.ok(seen > 80, `wall {index} is too wide: {seen}`)
				-- And a head that looks over the top can be seen, as it can see them.
				local over = 0
				for clock = 0, 40, 0.25 do
					over += if isBlocked(frame * Rules.pose(1, clock, own, side), body + Vector3.new(0, Rules.HEAD, 0), box) then 0 else 1
				end
				t.ok(over > 140, `wall {index} hides a head too: {over}`)
			end
		end)
	end

	t.test("a new guard comes from another side each time, high up", function()
		for turn = 1, 6 do
			local a, b = Rules.from(turn), Rules.from(turn + 1)
			t.ok((a - b).Magnitude > 25)
			t.ok(a.Y > 20)
		end
	end)

	-- WHERE THE MARKER GOES ---------------------------------------------------------------

	local function where(changes)
		local look = {
			hasLeft = true, stage = "Fetch", isLoose = false, guards = 0, pulled = 0, allowed = 2,
			hasJump = false, isCarrier = false, isRiding = false, isSeated = false, isOut = true, isByDoor = true,
		}
		for key, value in changes do
			look[key] = value
		end
		return Rules.where(look)
	end

	t.test("the marker goes through the strike in order", function()
		local function is(changes, wanted)
			local got = table.pack(where(changes))
			t.eq(got[1], wanted)
			t.ok(got.n <= 1, "a place, and not a word about it")
		end
		is({ hasLeft = false, isOut = false }, "Car")
		is({ hasLeft = false, isOut = false, isByDoor = false }, nil)
		is({ hasLeft = false, isRiding = true, hasJump = true }, "Jump")
		is({ isRiding = true, hasJump = true }, "Jump")
		is({ guards = 3 }, "Machine")
		is({}, "Machine")
		is({ isClose = true }, nil)
		is({ pulled = 1 }, "Machine")
		is({ pulled = 2 }, "Machine")
		is({ pulled = 1, guards = 2 }, "Machine")
		is({ pulled = 1, guards = 2, isLoose = true }, "Machine")
		is({ stage = "Carry", isCarrier = true }, "Car")
		is({ stage = "Carry" }, "Car")
		is({ stage = "Home" }, "Car")
		is({ stage = "Home", isRiding = true, hasJump = true }, "Jump")
		is({ stage = "Home", isRiding = true }, "Home")
		-- Whoever stayed at home is left alone.
		for _, stage in { "Fetch", "Carry", "Home" } do
			is({ stage = stage, isOut = false }, nil)
		end
	end)
end
