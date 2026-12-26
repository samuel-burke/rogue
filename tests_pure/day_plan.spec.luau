--!nocheck
-- No two days alike: how one begins, and in what order the big things come.
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
return function(t)
	local world = Pretend.new(".")
	local DayPlan = world.load("src/shared/DayPlan")
	local HuntDay = world.load("src/shared/HuntDay")
	local Drones = world.load("src/shared/DroneRules")
	local newRandom = require("./support/random")
	t.test("each of the three comes first sometimes", function()
		local first = {}
		for seed = 1, 60 do
			local plan = DayPlan.new(newRandom(seed))
			for name, span in plan do
				if span == DayPlan.SPANS[1] then first[name] = true end
			end
		end
		t.ok(first.Storm and first.Dark and first.Siege)
	end)
	t.test("never the same beginning twice in a row", function()
		local random, last, seen = newRandom(3), nil, {}
		for _ = 1, 100 do
			local new = DayPlan.opening(random, last)
			t.ok(new ~= last)
			last, seen[new] = new, true
		end
		for _, name in DayPlan.OPENINGS do t.ok(seen[name], name) end
	end)
	local function begin(opening, crew)
		local day = HuntDay.new(newRandom(5), crew, { opening = opening, number = 1, kind = "First" })
		local list = {}
		for _ = 1, 400 do
			for _, e in HuntDay.step(day, 0.1) do
				if e.kind == "Alarm" or e.kind == "Trouble" or e.kind == "Bomber" or e.kind == "Order" then
					table.insert(list, { kind = e.kind, at = day.clock })
				end
			end
			if #list > 0 and day.clock > list[1].at + 0.5 then break end
		end
		return list
	end
	t.test("walkers, a bomber, the phone, or two at once: they begin differently", function()
		for crew = 1, 3 do
			local road, air = begin("Road", crew), begin("Air", crew)
			local function has(list, kind) for _, e in list do if e.kind == kind then return true end end return false end
			t.ok(has(road, "Trouble"), "road") t.ok(has(air, "Bomber"), "air")
			t.eq(begin("Phone", crew)[1].kind, "Order")
			t.ok(begin("Hush", crew)[1].at > 20)
			t.ok(begin("Rush", crew)[1].at < 6)
		end
	end)
	t.test("a bomber never hangs in one place, never jumps, and ends where it dives from", function()
		for _, target in Drones.TARGETS do
			for seed = 0, 6 do
				local aim, last, still = 15, nil, 0
				for tick = 0, math.floor(aim * 30) do
					local clock = Drones.IN_SECONDS + tick / 30
					local at = Drones.bomberAt(target, Drones.FROM[1], clock, aim, seed)
					t.ok(at.Y > 12, "low " .. at.Y) t.ok(at.Z > 45, "into the wall " .. at.Z)
					if last then
						local speed = (at - last).Magnitude * 30
						t.ok(speed < 95, "too quick " .. speed)
						still = if speed < 8 then still + 1 / 30 else 0
						t.ok(still < 1.3, "hangs")
					end
					last = at
				end
				t.ok((last - target.hold).Magnitude < 2)
			end
		end
	end)
end
