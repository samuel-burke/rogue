--!nocheck
-- How the two guns feel and the server's checks on them (src/shared/Gunplay.luau).

local Vector3 = require("@lune/roblox").Vector3
local Pretend = require("./support/roblox")

return function(t)
	local Gun = Pretend.new(".").load("src/shared/Gunplay")
	local PISTOL, SHOTGUN = Gun.GUNS.Sidearm, Gun.GUNS.Shotgun

	local function burst(shots, fps, gun, aim)
		gun = gun or PISTOL
		local r = Gun.newRecoil()
		local pitch, yaw, most, wait = 0, 0, 0, 0
		local spreads = {}
		local dt = 1 / fps
		for _ = 1, math.ceil((shots * gun.gap + 1.5) * fps) do
			wait -= dt
			if wait <= 1e-9 and #spreads < shots then
				table.insert(spreads, Gun.kick(r, gun, aim))
				wait += gun.gap
			end
			local up, side = Gun.settle(r, gun, dt)
			pitch += up
			yaw += side
			most = math.max(most, pitch)
		end
		return pitch, yaw, most, spreads
	end

	t.test("one shot jumps at once, a little, and comes all the way back", function()
		local r = Gun.newRecoil()
		Gun.kick(r, PISTOL)
		local first = Gun.settle(r, PISTOL, 1 / 60)
		t.ok(first > 0.15, `the first frame moves {first}`)
		local pitch, yaw, most = burst(1, 60)
		t.ok(most > 0.5 and most < 1.5, `peak {most}`)
		t.ok(math.abs(pitch) < 0.02 and math.abs(yaw) < 0.02, `left at {pitch}, {yaw}`)
	end)

	t.test("a whole clip climbs, but never runs away", function()
		local pitch, yaw, most = burst(PISTOL.clip, 60)
		t.ok(most < 3.5, `peak {most}`)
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
		Gun.kick(r, PISTOL)
		Gun.settle(r, PISTOL, 0.1)
		Gun.settle(r, PISTOL, 0.3)
		t.eq(Gun.kick(r, PISTOL), 0)
	end)

	t.test("aiming closes the spread and calms the kick", function()
		local _, _, high, wide = burst(12, 60)
		local _, _, low, close = burst(12, 60, PISTOL, 1)
		t.ok(low < high * 0.9, `{low} and {high}`)
		t.ok(close[12] < wide[12] * 0.6 and close[12] >= 0, `{close[12]} and {wide[12]}`)
	end)

	t.test("the shotgun kicks far harder, and is still home before the next shot", function()
		local pitch, _, most = burst(1, 60, SHOTGUN)
		local _, _, small = burst(1, 60)
		t.ok(most > small * 2.5 and most < 5, `peak {most}`)
		t.ok(math.abs(pitch) < 0.05)
		local r = Gun.newRecoil()
		Gun.kick(r, SHOTGUN)
		local up = 0
		for _ = 1, math.floor(SHOTGUN.gap * 60) do
			up += (Gun.settle(r, SHOTGUN, 1 / 60))
		end
		t.ok(math.abs(up) < 0.15, up)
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

	t.test("no help for anybody: beside it is a miss, and the nearest in the way is hit", function()
		local eye, look = Vector3.new(0, 5, 0), Vector3.new(0, 0, -1)
		t.eq(Gun.choose(eye, look, { { at = Vector3.new(0.45, 5, -60), radius = 0.5 } }), 1)
		t.eq(Gun.choose(eye, look, { { at = Vector3.new(0.6, 5, -60), radius = 0.5 } }), nil, "a hand beside it")
		t.eq(Gun.choose(eye, look, { { at = Vector3.new(0, 5, 60), radius = 1 } }), nil, "behind")
		t.eq(Gun.choose(eye, look, { { at = Vector3.new(0, 5, -400), radius = 1 } }), nil, "too far")
		t.eq(Gun.choose(eye, look, { { at = Vector3.new(0, 5, -60), radius = 1 }, { at = Vector3.new(0.4, 5, -30), radius = 1 } }), 2, "the one in front")
		-- One with a shape is hit where it is, not in the ball around it.
		local function shape(from, way)
			local at = from + way * 60
			return if at.X > 2 then 60 else nil
		end
		t.eq(Gun.choose(eye, look, { { at = Vector3.new(0, 5, -60), radius = 4, shape = shape } }), nil)
		t.eq(Gun.choose(Vector3.new(3, 5, 0), look, { { at = Vector3.new(0, 5, -60), radius = 4, shape = shape } }), 1)
	end)

	t.test("a clip with only so much left", function()
		local clip = Gun.newClip(PISTOL)
		Gun.leave(clip, PISTOL.clip + 5)
		t.eq(clip.left, PISTOL.clip)
		t.eq(clip.spare, 5)
		Gun.leave(clip, 3)
		t.eq(clip.left, 3)
		t.eq(clip.spare, 0)
	end)

	t.test("an empty clip reloads by itself", function()
		local clip, clock, shots = Gun.newClip(PISTOL), 0, 0
		while clock < PISTOL.clip * PISTOL.heldGap + PISTOL.emptyReload + 0.5 do
			Gun.refill(clip, clock)
			if Gun.shoot(clip, clock, true) then
				shots += 1
			end
			clock += 1 / 60
		end
		t.ok(shots > PISTOL.clip and shots <= PISTOL.clip + 5, shots)
		t.ok(not Gun.reload(Gun.newClip(PISTOL), 0), "a full one does not")
	end)

	t.test("a finger that taps is quicker than one that holds", function()
		local function count(isHeld)
			local clip, shots = Gun.newClip(PISTOL), 0
			for frame = 0, 60 do
				shots += if Gun.shoot(clip, frame / 60, isHeld) then 1 else 0
			end
			return shots
		end
		t.ok(count(false) >= count(true) + 2, `{count(false)} and {count(true)}`)
	end)

	t.test("a reload with some left is quicker, and can be put off", function()
		local clip = Gun.newClip(PISTOL)
		for index = 1, 5 do
			t.ok(Gun.shoot(clip, index))
		end
		t.ok(Gun.reload(clip, 6))
		t.eq(Gun.refill(clip, 6 + PISTOL.reload - 0.01), nil)
		t.ok(not Gun.shoot(clip, 6.5), "both hands are busy")
		t.eq(Gun.refill(clip, 6 + PISTOL.reload), "Full")
		t.eq(clip.left, PISTOL.clip)
		t.eq(Gun.reloaded(clip, 9), 1)
	end)

	t.test("shells go in one at a time, and a shot stops it", function()
		local clip = Gun.newClip(SHOTGUN)
		local clock = 0
		for _ = 1, 4 do
			t.ok(Gun.shoot(clip, clock))
			t.ok(not Gun.shoot(clip, clock + 0.3), "it has to be pumped")
			clock += 1
		end
		t.eq(clip.left, 2)
		t.ok(Gun.reload(clip, clock))
		local seen = {}
		for frame = 1, 60 do
			local what = Gun.refill(clip, clock + frame / 60)
			if what then
				table.insert(seen, what)
			end
		end
		t.eq(#seen, 2)
		t.eq(clip.left, 4)
		t.ok(Gun.shoot(clip, clock + 1), "with one on its way in")
		t.eq(clip.isReloading, false)
		t.eq(clip.left, 3)
		-- Left alone it fills up and says so once.
		Gun.reload(clip, clock + 3)
		local full = 0
		for frame = 1, 300 do
			full += if Gun.refill(clip, clock + 3 + frame / 60) == "Full" then 1 else 0
		end
		t.eq(full, 1)
		t.eq(clip.left, SHOTGUN.clip)
	end)

	t.test("the server lets every honest shot through", function()
		for _, gun in { PISTOL, SHOTGUN } do
			local rate = Gun.newRate(gun, 0)
			for index = 1, 200 do
				-- Bunched up by the network now and then.
				local arrives = index * gun.gap + (if index % 7 < 3 then 0.2 else 0)
				t.ok(Gun.allow(rate, gun, math.max(arrives, rate.at)), `{gun.kind} shot {index}`)
			end
		end
	end)

	t.test("and nobody fires ten times as fast", function()
		for _, gun in { PISTOL, SHOTGUN } do
			local rate, count = Gun.newRate(gun, 0), 0
			for index = 1, 1000 do
				count += if Gun.allow(rate, gun, index * 0.015) then 1 else 0
			end
			t.ok(count < 15 / gun.gap * 1.08 + 6, count)
		end
	end)

	t.test("the eye is hit by a shot at the eye, from the side it is on", function()
		local eye = Vector3.new(0, 5, 20)
		local drone = { at = Vector3.new(0, 8, 0), radius = 1.36, weak = Vector3.new(0, 7.9, 0.9), weakRadius = 0.5 }
		t.eq(Gun.land(eye, drone.weak - eye, drone), "Weak")
		t.eq(Gun.land(eye, Vector3.new(1.2, 8, 0) - eye, drone), "Body")
		t.eq(Gun.land(eye, Vector3.new(4, 8, 0) - eye, drone), nil)
		t.eq(Gun.land(eye, Vector3.new(0, 0, 1), drone), nil, "behind")
		local back = Vector3.new(0, 8, -20)
		t.eq(Gun.land(back, drone.weak - back, drone), "Body", "from behind there is no eye")
	end)

	t.test("one blast is enough up close, and only scratches far off", function()
		t.eq(Gun.blast(10), Gun.BLAST)
		t.ok(Gun.blast(17) >= 3.7, "where the guards hang")
		t.ok(Gun.blast(45) < 1.6)
		t.eq(Gun.blast(70), 0)
		for far = 1, 61 do
			t.ok(Gun.blast(far) >= Gun.blast(far + 1), far)
		end
	end)

	t.test("a blast takes all in its cone, less at the edge", function()
		local eye, way = Vector3.zero, Vector3.new(0, 0, -1)
		local function at(degrees)
			local a = math.rad(degrees)
			return { at = Vector3.new(math.sin(a), 0, -math.cos(a)) * 17, radius = 1.3 }
		end
		t.ok(Gun.spray(eye, way, at(0)) > 3.5)
		local edge = Gun.spray(eye, way, at(7))
		t.ok(edge > 0 and edge < Gun.spray(eye, way, at(0)))
		t.eq(Gun.spray(eye, way, at(15)), 0)
		for index = 1, Gun.PELLETS do
			for roll = 0, 1, 0.25 do
				local off = math.deg(math.acos(math.clamp(Gun.pellet(way, index, roll):Dot(way), -1, 1)))
				t.ok(off <= SHOTGUN.cone + 0.01, off)
			end
		end
	end)

	t.test("a good shot counts, a wild one or a made up one does not", function()
		local body, eye = Vector3.new(0, 3, 44), Vector3.new(2, 6, 52)
		local at = Vector3.new(27, 40, 100)
		local way = at - eye
		t.ok(Gun.isHit(body, eye, way, at, 1.5, 0, 0.1))
		t.ok(Gun.isHit(body, eye, Gun.spread(way, 3, 0.2, 1), at, 1.5, 0, 0.1), "the lag")
		t.ok(not Gun.isHit(body, eye, Gun.spread(way, 9, 0.2, 1), at, 1.5, 0, 0.1), "9 off")
		t.ok(Gun.isHit(body, eye, Gun.spread(way, 9, 0.2, 1), at, 1.5, 0, 0.1, nil, 8), "9 off, with the shotgun")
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
	t.test("what is carried runs out, and the armory fills it", function()
		local Gunplay = require("./support/roblox").new(".").load("src/shared/Gunplay")
		for _, kind in { "Rifle", "Sidearm", "Shotgun" } do
			local clip = Gunplay.newClip(Gunplay.GUNS[kind])
			local all, shots, now = Gunplay.carries(clip.gun), 0, 0
			for _ = 1, 20000 do
				now += 0.05
				Gunplay.refill(clip, now)
				if clip.left == 0 then
					Gunplay.reload(clip, now)
				elseif not clip.isReloading then
					clip.left -= 1
					shots += 1
				end
			end
			t.eq(shots, all, kind)
			t.eq(clip.spare, 0)
			t.eq(Gunplay.reload(clip, now) == true, false, "nothing to load")
			Gunplay.fill(clip)
			t.eq(clip.left + clip.spare, all)
		end
	end)

end
