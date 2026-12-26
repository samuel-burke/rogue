--!nocheck
-- One of EON's walkers that a car goes through (shared/ThrowRules.luau).
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3 = roblox.Vector3
local Rules = Pretend.new(".").load("src/shared/ThrowRules")

return function(t)
	t.test("it goes the way of the car and to its side, up, down, and lies still", function()
		for _, pace in { 32, 60, 90, 120, 185 } do
			for _, side in { -1, 1 } do
				for _, isHeavy in { false, true } do
					local v = Rules.away(Vector3.new(0, 0, -pace), side, isHeavy)
					local air = Rules.airTime(v)
					local name = `{pace} {side} {isHeavy}`
					t.ok(air > 0.25 and air < 1.1, `{name}: {air} in the air`)
					local high, last = 0, Vector3.zero
					for at = 0, air + 1, 1 / 60 do
						local now = Rules.at(v, at)
						t.ok(now.Y >= 0 and (now - last).Magnitude < 1.6, `{name}: jumps at {at}`)
						high, last = math.max(high, now.Y), now
					end
					t.ok(last.Y == 0 and last.Z < -2 and last.X * side > 1, `{name}: {last}`)
					t.ok(high > 0.5 and high < 7, `{name}: {high} high`)
					t.ok(math.abs(last.Magnitude - Rules.reach(v)) < 0.01, name)
					t.ok(last.Magnitude < 60, `{name}: {last.Magnitude}`)
				end
			end
		end
	end)

	t.test("slow it mostly gets hold, fast hardly ever, a heavy one never", function()
		local function share(pace, isHeavy)
			local count = 0
			for roll = 0, 0.99, 0.01 do
				count += if Rules.grabs(pace, isHeavy, roll) then 1 else 0
			end
			return count / 100
		end
		t.ok(share(40, false) > 0.8)
		t.ok(share(90, false) > 0.35 and share(90, false) < 0.6)
		t.ok(share(185, false) < 0.25)
		t.eq(share(40, true), 0)
	end)

	t.test("only a heavy one throws the car, not every time and not twice in a row", function()
		t.ok(not Rules.tosses(false, 100, 0))
		t.ok(Rules.tosses(true, 100, 0.1))
		t.ok(not Rules.tosses(true, 100, 0.9))
		t.ok(not Rules.tosses(true, 5, 0.1))
	end)
end
