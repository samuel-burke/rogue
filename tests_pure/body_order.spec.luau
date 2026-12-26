--!nocheck
-- Who writes the joints last (src/client/BodyOrder.luau): the gun, whoever started first.

local fs = require("@lune/fs")
local Pretend = require("./support/roblox")

return function(t)
	t.test("the walk, the seat, the gun, in whatever order they were started", function()
		local world = Pretend.new(".")
		local Order = world.load("src/client/BodyOrder")
		local done = {}
		Order.add(Order.GUN, function() table.insert(done, "gun") end)
		Order.add(Order.MOVES, function() table.insert(done, "moves") end)
		Order.add(Order.SEAT, function() table.insert(done, "seat") end)
		world.services.RunService.PreSimulation:Fire(1 / 60)
		t.eq(table.concat(done, " "), "moves seat gun")
	end)

	t.test("nobody who writes joints has a connection of their own", function()
		for _, name in { "Moves", "SeatFit", "Sidearm" } do
			local source = fs.readFile(`src/client/{name}.luau`)
			t.eq(string.find(source, "PreSimulation:Connect", 1, true), nil, name)
			t.ok(string.find(source, "BodyOrder.add(", 1, true), name)
		end
	end)
end
