--!nocheck
-- The car's own rules (cloud/driving: src/shared/CarRide.luau) on the wide map: how far
-- it flies over the three trenches from the run-up there is, and how long each way out
-- takes a careful driver. Needs tests_pure/support/track.luau from that branch.
--
--   lune run tools/simulate_map
local Track = require("../tests_pure/support/track")
local Plan = require("../src/shared/MapPlan")
local Vector3 = require("@lune/roblox").Vector3
for name, jump in Plan.JUMPS do
	local gap = math.abs(jump.near.x - jump.far.x)
	for _, way in { "gas", "boost" } do
		local car = Track.new(Track.jump(jump.tall, 24, gap), { z = Plan.RUN })
		local lip, landed, top = 0, nil, 0
		local isUp = false
		car.drive(9, function() end and { go = true, boost = way == "boost" }, function()
			local at = car.cframe.Position
			if at.Z > 0 then lip = car.speed() end
			top = math.max(top, at.Y - 1.6)
			isUp = isUp or (at.Z < 0 and not car.motion.isGrounded)
			if isUp and car.motion.isGrounded and not landed then landed = -at.Z - 5 end
			return landed ~= nil
		end)
		print(name, "trench", gap, way, "lip at", math.round(lip), "back wheels land", landed and math.round(landed), "to spare", landed and math.round(landed - gap), "top", math.round(top))
	end
end
local V = Vector3.new
local CFrame = require("@lune/roblox").CFrame
for name, two in Plan.ROUTES do
	for index, route in two do
		-- the bends the roads really have
		local points = Plan.smooth(route, 48, 3)
		local bends = {}
		for i = 1, #points do
			local a, b, c = points[math.max(1, i - 3)], points[i], points[math.min(#points, i + 3)]
			local u, v = V(b.x - a.x, 0, b.z - a.z), V(c.x - b.x, 0, c.z - b.z)
			local turn = if u.Magnitude > 0 and v.Magnitude > 0 then math.acos(math.clamp(u.Unit:Dot(v.Unit), -1, 1)) else 0
			bends[i] = if turn > 0.01 then v.Magnitude / turn else 1e4
		end
		local first = points[1]
		local car = Track.new(Track.flat, { cframe = CFrame.lookAt(V(first.x, 1.6, first.z), V(points[4].x, 1.6, points[4].z)) })
		local near, worst, worstAt, ended = 1, 0, nil, nil
		while car.time < 40 and not ended do
			local at, speed = car.cframe.Position, car.speed()
			local best = math.huge
			for i = near, math.min(#points, near + 30) do
				local d = (V(points[i].x, 0, points[i].z) - V(at.X, 0, at.Z)).Magnitude
				if d < best then best, near = d, i end
			end
			if best > worst then worst, worstAt = best, at end
			local ahead = points[math.min(#points, near + math.ceil((8 + speed * 0.22) / 3))]
			local to = car.cframe:PointToObjectSpace(V(ahead.x, at.Y, ahead.z))
			local steer = math.clamp(math.atan2(to.X, -to.Z) * 3.2, -1, 1)
			local want = 200
			for i = near, math.min(#points, near + 45) do
				local allowed = math.sqrt(bends[i]) * 8
				want = math.min(want, math.sqrt(allowed ^ 2 + 2 * 120 * math.max(0, (i - near) * 3 - 4)))
			end
			car.step({ go = speed < want, brake = speed > want + 12, steer = steer })
			ended = near >= #points - 3
		end
		print(name, if index == 1 then "jump " else "round", string.format("%.1f s, %.0f studs, furthest from the middle %.1f at %s", car.time, Plan.length(points), worst, tostring(worstAt)))
	end
end
