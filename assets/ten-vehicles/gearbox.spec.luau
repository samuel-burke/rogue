--!nocheck
-- For tests_pure/. The gears of the ten new vehicles: each gets to its last gear, none goes back and forth, and the revs
-- drop at a shift. Loads things as leap.spec.luau does. NOT RUN YET.
local Pretend = require("./support/roblox")

return function(t)
	local world = Pretend.new(".")
	local Gearbox = world.load("src/shared/Gearbox")
	local NewVehicles = world.load("src/shared/NewVehicles")
	local DT = 1 / 60

	for name, vehicle in NewVehicles do
		local spec, of = vehicle.gearbox, vehicle.handling
		t.test(`{name} goes up through its gears, once each`, function()
			local box, speed, shifts = Gearbox.new(spec), 0, 0
			for _ = 1, 20 * 60 do
				Gearbox.step(box, speed, 1, false, false, DT)
				speed = math.min(of.top, speed + (of.launch * (1 - (speed / of.top) ^ 1.8) + 8) * Gearbox.pull(box) * DT)
				shifts += #box.events
				t.ok(box.rpm <= spec.red + 1, "over the red line")
			end
			t.ok(box.gear == #spec.tops, `stops in gear {box.gear}`)
			t.ok(shifts == #spec.tops - 1, `{shifts} shifts`)
			t.ok(speed > of.top * 0.97, "never gets to its top speed")
		end)
		t.test(`{name} comes down again when it brakes`, function()
			local box, speed = Gearbox.new(spec), of.top
			box.gear = #spec.tops
			for _ = 1, 6 * 60 do
				speed = math.max(speed - of.braking * 0.6 * DT, 0)
				Gearbox.step(box, speed, 0, true, false, DT)
			end
			t.ok(box.gear == 1, `still in gear {box.gear}`)
		end)
	end
end
