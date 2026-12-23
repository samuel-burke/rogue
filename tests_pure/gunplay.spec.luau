--!nocheck
-- The sidearm's feel and the server's checks on it (src/shared/Gunplay.luau).

local Vector3 = require("@lune/roblox").Vector3
local Pretend = require("./support/roblox")

return function(t)
	local Gun = Pretend.new(".").load("src/shared/Gunplay")

	local function burst(shots, fps)
		local r = Gun.newRecoil()
		local pitch, yaw, most, wait = 0, 0, 0, 0
		local spreads = {}
		local dt = 1 / fps
		for _ = 1, math.ceil((shots * Gun.GAP + 1.5) * fps) do
			wait -= dt
			if wait <= 1e-9 and #spreads < shots then
				table.insert(spreads, Gun.kick(r))
				wait += Gun.GAP
			end
			local up, side = Gun.settle(r, dt)
			pitch += up
			yaw += side
			most = math.max(most, pitch)
		end
		return pitch, yaw, most, spreads
	end

	t.test("one shot jumps at once, a little, and comes all the way back", function()
		local r = Gun.newRecoil()
		Gun.kick(r)
		local first = Gun.settle(r, 1 / 60)
		t.ok(first > 0.15, `the first frame moves {first}`)
		local pitch, yaw, most = burst(1, 60)
		t.ok(most > 0.5 and most < 1.5, `peak {most}`)
		t.ok(math.abs(pitch) < 0.02 and math.abs(yaw) < 0.02, `left at {pitch}, {yaw}`)
	end)

	t.test("a whole clip climbs, but never runs away", function()
		local pitch, yaw, most = burst(Gun.CLIP, 60)
		t.ok(most < 3, `peak {most}`)
		t.ok(math.abs(pitch) < 0.02 and math.abs(yaw) < 0.02)
	end)

	t.test("a slow phone gets the same kick as a fast computer", function()
		local _, _, slow = burst(6, 25)
		local _, _, fast = burst(6, 144)
		t.ok(math.abs(slow - fast) < 0.45, `{slow} and {fast}`)
	end)

	t.test("the first shot is dead on, a burst opens up, a pause closes it", function()
		local _, _, _, spreads = burst(10, 60)
		t.eq(spreads[1], 0)
		t.ok(spreads[10] >= 0 and spreads[10] <= 2)
		local r = Gun.newRecoil()
		Gun.kick(r)
		Gun.settle(r, 0.1)
		Gun.settle(r, 0.3)
		t.eq(Gun.kick(r), 0)
	end)

	t.test("spread stays inside its angle", function()
		for _, way in { Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(-2, 3, 1) } do
			for turn = 0, 1, 0.1 do
				local out = Gun.spread(way, 2, turn, 1)
				local off = math.deg(math.acos(math.clamp(out:Dot(way.Unit), -1, 1)))
				t.ok(off <= 2.01, off)
			end
			t.ok((Gun.spread(way, 0, 0.3, 1) - way.Unit).Magnitude < 1e-5)
		end
	end)

	t.test("thumbs get more help than a mouse", function()
		local eye, look = Vector3.new(0, 5, 0), Vector3.new(0, 0, -1)
		-- About 5 degrees off, 60 studs out.
		local list = { { at = Vector3.new(5.6, 5, -60), radius = 0.5 } }
		t.eq(Gun.choose(eye, look, list, "Touch"), 1)
		t.eq(Gun.choose(eye, look, list, "Mouse"), nil)
		t.eq(Gun.choose(eye, look, { { at = Vector3.new(0, 5, 60), radius = 1 } }, "Touch"), nil, "behind")
		t.eq(Gun.choose(eye, look, { { at = Vector3.new(0, 5, -400), radius = 1 } }, "Touch"), nil, "too far")
	end)

	t.test("it takes the one in the middle, and does not flutter", function()
		local eye, look = Vector3.zero, Vector3.new(0, 0, -1)
		local list = { { at = Vector3.new(-3, 0, -50), radius = 0.5 }, { at = Vector3.new(2, 0, -50), radius = 0.5 } }
		t.eq(Gun.choose(eye, look, list, "Touch"), 2)
		t.eq(Gun.choose(eye, look, list, "Touch", 1), 1, "the one it was on")
	end)

	t.test("an empty clip reloads by itself", function()
		local clip, clock, shots = Gun.newClip(), 0, 0
		while clock < Gun.CLIP * Gun.GAP + Gun.RELOAD_SECONDS + 0.5 do
			Gun.refill(clip, clock)
			if Gun.shoot(clip, clock) then
				shots += 1
			end
			clock += 1 / 60
		end
		t.ok(shots > Gun.CLIP and shots <= Gun.CLIP + 5, shots)
		t.ok(not Gun.reload(Gun.newClip(), 0), "a full one does not")
	end)

	t.test("the server lets every honest shot through", function()
		local rate = Gun.newRate(0)
		for index = 1, 200 do
			-- Bunched up by the network now and then.
			local arrives = index * Gun.GAP + (if index % 7 < 3 then 0.2 else 0)
			t.ok(Gun.allow(rate, math.max(arrives, rate.at)), `shot {index}`)
		end
	end)

	t.test("and nobody fires ten times as fast", function()
		local rate, count = Gun.newRate(0), 0
		for index = 1, 1000 do
			count += if Gun.allow(rate, index * 0.015) then 1 else 0
		end
		t.ok(count < 15 / Gun.GAP * 1.08 + 6, count)
	end)

	t.test("a helped shot counts, a wild one or a made up one does not", function()
		local body, eye = Vector3.new(0, 3, 44), Vector3.new(2, 6, 52)
		local at = Vector3.new(27, 40, 100)
		local way = at - eye
		t.ok(Gun.isHit(body, eye, way, at, 1.5, 0, 0.1))
		t.ok(Gun.isHit(body, eye, Gun.spread(way, 6, 0.2, 1), at, 1.5, 0, 0.1), "7 degrees of help")
		t.ok(not Gun.isHit(body, eye, Gun.spread(way, 20, 0.2, 1), at, 1.5, 0, 0.1), "20 off")
		t.ok(not Gun.isHit(body, eye, -way, at, 1.5, 0, 0.1), "the other way")
		t.ok(not Gun.isHit(body, eye + Vector3.new(60, 0, 0), way, at, 1.5, 0, 0.1), "from somewhere else")
		t.ok(not Gun.isHit(body, eye, way * 0, at, 1.5, 0, 0.1), "no direction")
		local nan = 0 / 0
		t.ok(not Gun.isHit(body, eye, Vector3.new(nan, 0, 0), at, 1.5, 0, 0.1), "not a number")
		t.ok(not Gun.isHit(body, Vector3.new(nan, 0, 0), way, at, 1.5, 0, 0.1), "not a place")
	end)

	t.test("a passenger's camera is further back, and behind the car", function()
		local body = Vector3.new(0, 4, 100)
		local eye = Vector3.new(0, 12, 126)
		local at = Vector3.new(10, 20, 40)
		t.ok(not Gun.isHit(body, eye, at - eye, at, 1.5, 0, 0.1), "nobody on foot has it there")
		t.ok(Gun.isHit(body, eye, at - eye, at, 1.5, 0, 0.1, 0), "a truck standing still")
		local late = eye + Vector3.new(0, 0, 17)
		t.ok(Gun.isHit(body, late, at - late, at, 1.5, 115, 0.2, 115), "the car at full speed")
	end)

	t.test("walls stop a shot, desks and pipes do not", function()
		t.ok(Gun.isWall(Vector3.new(36, 26, 1), 0))
		t.ok(Gun.isWall(Vector3.new(84, 1, 68), 0))
		t.ok(not Gun.isWall(Vector3.new(6, 3, 3), 0), "a desk")
		t.ok(not Gun.isWall(Vector3.new(84, 1.1, 1.1), 0), "a pipe")
		t.ok(not Gun.isWall(Vector3.new(80, 9, 0.4), 1), "the fence nobody sees")
	end)

	t.test("hits climb", function()
		t.eq(Gun.pitch(1), 1)
		t.ok(Gun.pitch(0.25) > Gun.pitch(0.5))
	end)
end
