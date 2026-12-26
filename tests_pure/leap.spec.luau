--!nocheck
-- Over the river in the truck and the town's vehicles (src/shared/Leap.luau).

local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3
local Pretend = require("./support/roblox")

return function(t)
	local world = Pretend.new(".")
	local Leap = world.load("src/shared/Leap")
	local CarRide = world.load("src/shared/CarRide")
	local MapPlan = world.load("src/shared/MapPlan")
	local V = Vector3.new
	t.test("every one of them lands past the far edge of every jump, from both sides", function()
		for kind, of in CarRide.HANDLING do
			for name, jump in MapPlan.JUMPS do
				for _, ends in { { jump.near, jump.far }, { jump.far, jump.near } } do
					local from, to = V(ends[1].x, 0, ends[1].z), V(ends[2].x, 0, ends[2].z)
					local way = (to - from).Unit
					for _, pace in { 26, of.top } do
						local at = from + V(0, jump.tall + of.ride, 0)
						local v = Leap.over(at, way * pace, of.most, CarRide.GRAVITY)
						t.ok(v, `{kind} over {name}`)
						local high = at.Y
						while at.Y > of.ride do
							v -= V(0, CarRide.GRAVITY / 60, 0)
							at += v / 60
							high = math.max(high, at.Y)
						end
						local past = (at - to):Dot(way)
						t.ok(past > 8 and past < 70, `{kind} over {name} at {pace}: {past} past it`)
						t.ok(high < 45, `{kind} over {name}: {high} high`)
					end
				end
			end
		end
	end)
	t.test("not when crawling, turned away or elsewhere", function()
		local jump = MapPlan.JUMPS.FUEL
		local from = V(jump.near.x, 6, jump.near.z)
		local way = (V(jump.far.x, 6, jump.far.z) - from).Unit
		t.eq(Leap.over(from, way * 15, 80, 100), nil)
		t.eq(Leap.over(from, way * -60, 80, 100), nil)
		t.eq(Leap.over(from - way * 40, way * 60, 80, 100), nil)
	end)
end
