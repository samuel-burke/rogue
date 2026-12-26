--!nocheck
-- Drones stay outside, can be shot in time, and only see what they could see
-- (src/shared/DroneRules.luau).

local Vector3 = require("@lune/roblox").Vector3
local Pretend = require("./support/roblox")

-- The building: the hall with its walls and roof edge.
local function isInside(at)
	return (math.abs(at.X) < 42.5 and math.abs(at.Z) < 34.5 and at.Y < 31)
		-- The water room and the server room.
		or (at.X > 42 and at.X < 85 and at.Z > -25 and at.Z < 24 and at.Y < 19)
end

return function(t)
	local Rules = Pretend.new(".").load("src/shared/DroneRules")

	t.test("a bomber never flies through the building", function()
		for _, target in Rules.TARGETS do
			for _, from in Rules.FROM do
				for crew = 1, 8 do
					local aim = Rules.aimSeconds(crew)
					for clock = 0, Rules.hitsAfter(aim), 0.03 do
						local at = Rules.bomberAt(target, from, clock, aim, crew * 1.7)
						t.ok(not isInside(at), `{target.name} at {clock}: {at}`)
						t.ok(at.Y > 3, `{target.name} is in the ground`)
					end
				end
			end
		end
	end)

	t.test("it ends on its target, and moves without a jump", function()
		for _, target in Rules.TARGETS do
			local aim = Rules.aimSeconds(2)
			local last = nil
			for clock = 0, Rules.hitsAfter(aim), 1 / 60 do
				local at = Rules.bomberAt(target, Rules.FROM[1], clock, aim, 2)
				-- 260 studs a second at the very most, on its way down.
				t.ok(not last or (at - last).Magnitude < 260 / 60, `{target.name} jumps at {clock}`)
				last = at
			end
			t.ok((Rules.bomberAt(target, Rules.FROM[1], Rules.hitsAfter(aim), aim, 2) - target.at).Magnitude < 0.1, target.name)
		end
	end)

	t.test("what a mission sends one at is in front of the door", function()
		for _, target in Rules.TARGETS do
			t.ok(target.hold.Z > 45, target.name)
			-- In range of somebody standing just outside the door.
			t.ok((target.hold - Vector3.new(0, 3, 44)).Magnitude < 60, target.name)
		end
	end)

	t.test("in Dead air one goes for the tower, in sight and range of its board", function()
		local target, board = Rules.TOWER, Vector3.new(70, 3, 135)
		t.ok((target.hold - board).Magnitude < 60)
		-- It hits over their heads, too far up to throw them.
		t.eq(Rules.push((target.at - board).Magnitude), 0)
		for clock = 0, Rules.hitsAfter(12), 0.03 do
			local at = Rules.bomberAt(target, Rules.FROM[3], clock, 12, 1)
			t.ok(at.Y > 15 and not isInside(at), `{clock}: {at}`)
		end
	end)

	t.test("the convoy never waits, stays over the roof, and passes over the base", function()
		for crew = 1, 8 do
			for _, roll in { 0, 0.3, 0.5, 1 } do
				local aim, way = Rules.aimSeconds(crew), Rules.way(roll)
				for index = 1, Rules.bombers(crew) do
					local last, nearest = nil, math.huge
					for clock = 0, Rules.dropsAt(index, aim) + 8, 0.1 do
						local at = Rules.convoyAt(index, way, clock, aim)
						t.ok(at.Y > 43, `{at}`)
						local speed = last and (at - last).Magnitude / 0.1
						t.ok(not speed or (speed > 20 and speed < 34), `{speed}`)
						nearest = math.min(nearest, ((at - Rules.MIDDLE) * Vector3.new(1, 0, 1)).Magnitude)
						last = at
					end
					t.ok(nearest < 9, `{index} {nearest}`)
					t.ok(Rules.isPast(index, Rules.dropsAt(index, aim) + 8, aim))
				end
			end
		end
	end)

	t.test("they come one behind the other and never touch", function()
		local aim, way = Rules.aimSeconds(6), Rules.way(0.2)
		for clock = 0, 30, 0.5 do
			for index = 2, Rules.bombers(6) do
				t.ok((Rules.convoyAt(index, way, clock, aim) - Rules.convoyAt(index - 1, way, clock, aim)).Magnitude > 40)
			end
		end
	end)

	t.test("there is time to run out and shoot enough of them", function()
		local RIFLE = require("./support/roblox").new(".").load("src/shared/Gunplay").GUNS.Rifle
		for crew = 1, 8 do
			t.ok(Rules.enough(crew) < Rules.bombers(crew))
			-- In reach of a gun this long before the last one it has to be lets go.
			local reach = 120 / Rules.SPEED + (Rules.bombers(crew) - 1) * Rules.GAP
			-- With the rifle, one round in three hits, and it has to be loaded in between.
			local rounds = Rules.enough(crew) * math.ceil(Rules.BOMBER_SHOTS / RIFLE.much) * 3 / crew
			local needs = rounds * RIFLE.heldGap + (math.ceil(rounds / RIFLE.clip) - 1) * RIFLE.reload + Rules.enough(crew)
			t.ok(reach > needs, `crew of {crew}: {reach} for {needs}`)
			t.ok(Rules.aimSeconds(crew) + Rules.IN_SECONDS > 12)
			t.ok(Rules.aimSeconds(crew, true) > Rules.aimSeconds(crew))
		end
		t.ok(Rules.ALL_DAMAGE <= 20)
	end)

	t.test("two at once go for two things", function()
		local used = {}
		for _ = 1, 3 do
			local target = Rules.pickTarget(0.99, used)
			t.ok(not used[target.name])
			used[target.name] = true
		end
		t.ok(Rules.pickTarget(0, used) ~= nil)
	end)

	t.test("it blinks faster and faster", function()
		local aim, last = 10, 0
		for clock = 0, Rules.hitsAfter(aim) - 0.01, 0.1 do
			local rate = Rules.blink(clock, aim)
			t.ok(rate >= last)
			last = rate
		end
	end)

	t.test("the blast throws who is near, harder the nearer", function()
		t.eq(Rules.push(Rules.BLAST_REACH), 0)
		t.ok(Rules.push(1) > Rules.push(10) and Rules.push(10) > 0)
		-- The hall behind the door is out of reach of the garage bomb's worst.
		t.eq(Rules.push((Vector3.new(0, 3, 10) - Rules.TARGETS[3].at).Magnitude), 0)
	end)

	t.test("a spy is never in the building, wherever it follows somebody", function()
		for x = -70, 100, 10 do
			for z = -50, 100, 10 do
				local player = Vector3.new(x, 3, z)
				if isInside(player) then
					continue
				end
				local here = Vector3.new(0, 8, 54)
				for clock = 0, 60, 0.5 do
					local goal = Rules.spyAt(player, here, clock, 1)
					t.ok(Rules.isOutside(goal) and not isInside(goal), `{player} puts it at {goal}`)
					here = Rules.keepOut(here:Lerp(goal, 0.3))
				end
			end
		end
		for clock = 0, 60, 0.25 do
			for index = 1, 2 do
				t.ok(Rules.isOutside(Rules.spyAt(nil, Vector3.zero, clock, index)))
			end
		end
	end)

	t.test("it goes over the building to somebody behind it, and gets there", function()
		for _, goal in { Vector3.new(20, 15, -50), Vector3.new(-60, 15, -20), Vector3.new(100, 15, 0), Vector3.new(0, 8, 60) } do
			for _, from in { Vector3.new(0, 8, 54), Vector3.new(60, 14, 10), Vector3.new(0, 14, -50) } do
				local at = from
				for _ = 1, 200 do
					at = Rules.spyStep(at, goal, 1.5)
					t.ok(not isInside(at), `{from} to {goal}: {at}`)
				end
				t.ok((at - goal).Magnitude < 0.1, `{from} to {goal} ends at {at}`)
			end
		end
	end)

	t.test("it sees ahead of it, not behind, not far", function()
		local eye = Vector3.new(0, 8, 54)
		local look = Vector3.new(0, 0, -1)
		t.ok(Rules.isInCone(eye, look, Vector3.new(0, 3, 10)))
		t.ok(not Rules.isInCone(eye, look, Vector3.new(0, 3, 90)))
		t.ok(not Rules.isInCone(eye, look, Vector3.new(40, 3, 40)))
		t.ok(not Rules.isInCone(eye, look, Vector3.new(0, 3, -40)))
	end)

	t.test("running past the door is safe, standing in it is not", function()
		local watch = Rules.newWatch()
		for _ = 1, 8 do
			t.ok(not Rules.stepWatch(watch, 0.1, true))
		end
		for _ = 1, 30 do
			Rules.stepWatch(watch, 0.1, false)
		end
		t.eq(watch.level, 0)
		for _ = 1, 16 do
			Rules.stepWatch(watch, 0.1, true)
		end
		t.ok(watch.isOn)
		-- It does not flicker off behind a post.
		t.ok(Rules.stepWatch(watch, 0.3, false))
		for _ = 1, 25 do
			Rules.stepWatch(watch, 0.1, false)
		end
		t.ok(not watch.isOn)
	end)

	t.test("being watched brings the next strike sooner, and only then", function()
		t.eq(Rules.hurry(0.1, false), 0)
		local gap, waited = 24, 0
		while gap > 0 do
			gap -= 0.1 + Rules.hurry(0.1, true)
			waited += 0.1
		end
		t.ok(math.abs(waited - 24 / Rules.HURRY) < 0.3, waited)
		-- Even somebody watched all the while is not swamped.
		t.ok(Rules.HURRY <= 2)
	end)
end
