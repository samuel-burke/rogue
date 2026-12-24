--!nocheck
-- What the thruster car can do, in numbers: lune run tools/simulate_car
-- For docs/DRIVING.md, and for whoever lays out roads and jumps.

local Track = require("../tests_pure/support/track")

local function line(...)
	print(string.format(...))
end
local Vector3 = require("@lune/roblox").Vector3
local FLAT = Vector3.new(1, 0, 1)
local GO, BOOST = { go = true }, { go = true, boost = true }

line("RUN-UP (studs, seconds)")
for _, way in { { "gas", GO }, { "boost", BOOST } } do
	local car = Track.new(Track.flat)
	local seen = {}
	car.drive(6, way[2], function()
		for _, speed in { 40, 60, 80, 100, 110, 118, 150, 175 } do
			if car.speed() >= speed and not seen[speed] then
				seen[speed] = true
				line("  %-6s to %3d: %4.0f studs, %.2f s", way[1], speed, -car.cframe.Position.Z, car.time)
			end
		end
	end)
	line("  %-6s after 6 s: %.0f a second, gas left %.0f", way[1], car.speed(), car.motion.gas)
end

line("STOPPING")
for _, speed in { 60, 120, 185 } do
	local car = Track.new(Track.flat, { speed = speed })
	car.drive(4, { brake = true }, function()
		return car.speed() < 3
	end)
	line("  from %3d: %.0f studs, %.2f s", speed, -car.cframe.Position.Z, car.time)
end

line("TURNING (the width of a half turn is twice the radius)")
for _, speed in { 30, 60, 90, 120, 180 } do
	local car = Track.new(Track.flat, { speed = speed })
	car.motion.steer = 1
	local turned, slip = 0, 0
	car.drive(1.2, { go = speed <= 120, boost = speed > 120, steer = 1 }, function()
		turned += math.abs(car.spin.Y) / 60
		slip = math.max(slip, math.abs(car.motion.slip))
	end)
	line("  in at %3d: %3.0f degrees in 1.2 s, radius about %3.0f, slides %2.0f degrees, out at %3.0f", speed, math.deg(turned), car.speed() / math.max(math.abs(car.spin.Y), 0.01), math.deg(slip), car.speed())
end
for _, speed in { 70, 110 } do
	local car = Track.new(Track.flat, { speed = speed })
	car.drive(0.15, { go = true, steer = 1 })
	car.drive(0.15, { brake = true, steer = 1 })
	local from = car.cframe.LookVector
	car.drive(1, { go = true, steer = 1 })
	line("  drift at %3d: %3.0f degrees in the next second, slides %2.0f, out at %3.0f, gas up %.0f", speed, math.deg(math.acos(math.clamp(from:Dot(car.cframe.LookVector), -1, 1))), math.deg(math.abs(car.motion.slip)), car.speed(), car.motion.gas)
end

line("JUMPS, at a steady speed: from the lip to where the back wheels touch, how high, and the hardest the chassis hits")
for _, ramp in { { 3, 24 }, { 4, 24 }, { 6, 24 }, { 6, 32 }, { 8, 32 }, { 10, 40 }, { 12, 40 } } do
	local text = string.format("  %2d high, %2d long:", ramp[1], ramp[2])
	for _, speed in { 60, 80, 100, 120, 150, 185 } do
		local car = Track.new(Track.jump(ramp[1], ramp[2], 0), { z = ramp[2] + 30, speed = speed })
		local isUp, landed, top, bump, touch = false, nil, 0, 0, 0
		car.drive(5, { boost = speed > 120, go = speed == 120 }, function()
			local at = car.cframe.Position
			if at.Z > -2 and speed < 185 then
				-- Held at this speed all the way up.
				local flat = car.velocity * FLAT
				car.velocity = flat.Unit * speed + Vector3.new(0, car.velocity.Y, 0)
				car.motion.last = car.velocity
				bump = car.deepest
			end
			top = math.max(top, at.Y - 1.6)
			isUp = isUp or (at.Z < 0 and not car.motion.isGrounded)
			if isUp and car.motion.isGrounded and not landed then
				landed = -at.Z - 5
				touch = car.deepest
			end
			return landed and -at.Z > landed + 40
		end)
		text ..= string.format("  %d: %.0f (%.0f up, %.1f)", speed, landed or -1, top, math.max(bump, car.deepest))
	end
	print(text)
end

line("A HOP")
for _, speed in { 0, 60, 120 } do
	local car = Track.new(Track.flat, { speed = speed })
	car.step({ go = speed > 0, hop = true })
	local top = 0
	car.drive(3, { go = speed > 0 }, function()
		top = math.max(top, car.cframe.Position.Y - 1.6)
		return car.motion.isGrounded
	end)
	line("  at %3d: %.0f up, %.0f along, %.2f s", speed, top, -car.cframe.Position.Z, car.time)
end
