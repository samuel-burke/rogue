--!nocheck
-- What goes on in a walker: four kinds, that stop, listen, step aside and come round the side.
local Pretend = require("./support/roblox")
local newRandom = require("./support/random")
return function(t)
	local Rules = Pretend.new(".").load("src/shared/MindRules")
	local V = require("@lune/roblox").Vector3.new
	local function looks(temper, heard)
		local random, mind, count = newRandom(4), nil, 0
		for _ = 1, 200 do
			mind = Rules.new(random, temper)
			local act = Rules.step(mind, random, 0.1, V(0, 0, 0), V(0, 0, -20), heard)
			if act then count += 1 end
		end
		return count
	end
	t.test("the curious look round at a shot, the bold hardly ever", function()
		t.ok(looks("Curious", V(30, 0, 0)) > 160)
		t.ok(looks("Bold", V(30, 0, 0)) < 60)
	end)
	t.test("no look keeps one from its work for long", function()
		for _, temper in Rules.TEMPERS do
			local random, mind, busy = newRandom(8), nil, 0
			mind = Rules.new(random, temper)
			for _ = 1, 6000 do
				if Rules.step(mind, random, 0.1, V(0, 0, 0), V(0, 0, -20), V(30, 0, 0)) then busy += 1 end
			end
			t.ok(busy < 6000 * 0.35, `{temper} {busy}`)
			t.ok(busy > 100, `{temper} {busy}`)
		end
	end)
	t.test("the bold never step aside, the wary mostly do, and square to the shot", function()
		local random, count = newRandom(2), 0
		for _ = 1, 100 do
			local bold, wary = Rules.new(random, "Bold"), Rules.new(random, "Wary")
			Rules.hit(bold, random, V(0, 0, 0), V(0, 0, 30))
			Rules.hit(wary, random, V(0, 0, 0), V(0, 0, 30))
			t.ok(bold.act == nil or bold.act.kind == "Look")
			if wary.act.kind == "Dodge" then
				count += 1
				t.ok(math.abs(wary.act.at.Z) < 0.01 and math.abs(wary.act.at.X) > 0.99)
			end
		end
		t.ok(count > 50 and count < 95, count)
	end)
	t.test("the sly come round the side, and everybody straight from close by", function()
		local mind = Rules.new(newRandom(1), "Sly")
		t.ok(math.abs(Rules.goal(mind, V(0, 0, 0), V(0, 0, 50)).X) > 10)
		t.eq(Rules.goal(mind, V(0, 0, 0), V(0, 0, 10)), V(0, 0, 10))
	end)
end
