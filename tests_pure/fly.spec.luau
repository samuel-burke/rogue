--!nocheck
-- How each drone flies (shared/FlyRules.luau).
local Pretend = require("./support/roblox")
local newRandom = require("./support/random")

return function(t)
	local Rules = Pretend.new(".").load("src/shared/FlyRules")
	t.test("it weaves, never far and never with a jump", function()
		local random = newRandom(3)
		for _, temper in Rules.TEMPERS do
			local mind = Rules.new(random, temper)
			local last, far = Rules.sway(mind, 100), 0
			for step = 1, 2000 do
				local at = Rules.sway(mind, 100 + step / 20)
				t.ok((at - last).Magnitude < 1.2, `{temper} jumps`)
				far = math.max(far, at.Magnitude)
				last = at
			end
			t.ok(far > 1 and far < 7, `{temper} {far}`)
		end
	end)
	t.test("never two feints in a row, and the cunning do it most", function()
		local random, count = newRandom(5), {}
		for _, temper in Rules.TEMPERS do
			local mind, was = Rules.new(random, temper), false
			count[temper] = 0
			for _ = 1, 400 do
				local is = Rules.feints(mind, random)
				t.ok(not (is and was))
				count[temper] += if is then 1 else 0
				was = is
			end
		end
		t.ok(count.Cunning > count.Nervous and count.Nervous > 0 and count.Cunning < 220)
	end)
	t.test("the nervous one jumps aside and hangs back, and then comes again", function()
		local mind = Rules.new(newRandom(1), "Nervous")
		local calm = Rules.sway(mind, 10)
		t.ok(Rules.struck(mind, 10, newRandom(1)))
		t.ok((Rules.sway(mind, 10) - calm).Magnitude > 8)
		local later = Rules.sway(mind, 11)
		t.ok(later.Magnitude < 7)
	end)
	t.test("they wait about as long as before, all in all", function()
		local random, sum, n = newRandom(9), 0, 0
		for _ = 1, 600 do
			sum += Rules.wait(Rules.new(random), 2, random)
			n += 1
		end
		t.ok(math.abs(sum / n - 2) < 0.25, sum / n)
	end)
end
