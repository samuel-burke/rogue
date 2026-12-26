--!nocheck
-- The dust storm: its rules, when the server sends it, and that it hides somebody from a lamp.

local Pretend = require("./support/roblox")
local newRandom = require("./support/random")

return function(t)
	local world = Pretend.new(".")
	local Rules = world.load("src/shared/StormRules")

	t.test("the first day always has one, later days most of the time", function()
		local later = 0
		for seed = 1, 200 do
			local plan = Rules.plan(newRandom(seed), 1)
			t.ok(plan and plan.at >= 125 and plan.at <= 185 and plan.seconds >= 70)
			later += if Rules.plan(newRandom(seed), 2) then 1 else 0
		end
		t.ok(later > 120 and later < 180, `{later}`)
	end)

	t.test("it comes, is thick, and goes", function()
		local storm = { at = 100, ends = 180 }
		t.eq(Rules.thick(nil, 100), 0)
		t.eq(Rules.thick(storm, 99), 0)
		t.eq(Rules.thick(storm, 140), 1)
		t.eq(Rules.thick(storm, 181), 0)
		t.ok(Rules.thick(storm, 103) < Rules.thick(storm, 105))
		t.eq(Rules.front(storm, 70), nil)
		t.ok(Rules.front(storm, 80) > Rules.front(storm, 95))
		t.eq(Rules.front(storm, 100), 0)
		t.eq(Rules.sight(1), 0.5)
		t.eq(Rules.sight(0), 1)
	end)

	t.test("the server tells of it in turn, and sends walkers only from day 2", function()
		for day = 1, 2 do
			local w = Pretend.new(".")
			local Storm = w.load("src/server/Storm")
			local round = w.new("Folder", "Round")
			local flat = { NextNumber = function(_, a, b) return if a then (a + b) / 2 else 0 end }
			Storm.begin(round, day, flat)
			t.eq(round:GetAttribute("StormAt"), 0)
			local events, sawThick = {}, false
			for tick = 1, 1000 do
				w.run(0.5)
				local event = Storm.step(tick * 0.5)
				if event then
					table.insert(events, event)
				end
				sawThick = sawThick or Storm.isGrounding()
			end
			t.eq(table.concat(events, " "), if day == 1 then "Seen Here Gone" else "Seen Here Walkers Gone")
			t.ok(sawThick)
			t.eq(Storm.thick(), 0)
			t.eq(round:GetAttribute("StormAt"), 0)
		end
	end)
end
