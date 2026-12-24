--!nocheck
-- Straight through the scenery (src/shared/Breaks.luau).

local Pretend = require("./support/roblox")

return function(t)
	local world = Pretend.new(".")
	local Breaks = world.load("src/shared/Breaks")

	t.test("scenery scrapes the car but never breaks it down", function()
		local hull = 100
		for _ = 1, 200 do
			hull = Breaks.hull(hull, Breaks.KINDS.Tree)
		end
		t.eq(hull, Breaks.FLOOR)
		t.eq(Breaks.hull(10, Breaks.KINDS.Tree), 10, "and gives nothing back")
	end)

	t.test("every block has its kind, and a heavier thing costs more", function()
		for name, kind in Breaks.BLOCKS do
			t.ok(Breaks.KINDS[kind], name)
		end
		t.ok(Breaks.KINDS.Tree.keep < Breaks.KINDS.Post.keep)
		t.ok(Breaks.KINDS.Car.hull > Breaks.KINDS.Fence.hull)
		for _, kind in Breaks.KINDS do
			t.ok(kind.keep > 0.5 and kind.keep < 1)
		end
	end)
end
