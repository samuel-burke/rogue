--!nocheck
-- shared/Aim.luau: the line out of a barrel goes through what it aims at.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(t)
	local world = Pretend.new(".")
	local Aim = world.load("src/shared/Aim")
	t.test("a gun that hangs beside its joint, on a body that leans, is on its target", function()
		for index = 1, 40 do
			local pivot = CFrame.new(index, 6, -index) * CFrame.Angles(index * 0.1, index, 0.2)
			local turn = CFrame.Angles(0.2, -0.1, 0)
			local rest = CFrame.new(0.3, -0.4, 0.1)
			local muzzle, way = Vector3.new(0.4, -5.6, -0.13), Vector3.new(0, -1, 0)
			local gun = pivot * turn * rest
			-- Up to 0.6 beside where it points.
			local target = gun * (muzzle + Vector3.new(math.sin(index) * 0.6, -1, math.cos(index) * 0.6) * (10 + index * 3))
			local new = Aim.turn(pivot, turn, rest, muzzle, way, target, 2)
			t.ok(Aim.off(pivot * new * rest, muzzle, way, target) < 0.002, index)
		end
	end)
	t.test("no further than it can turn", function()
		local new = Aim.turn(CFrame.new(), CFrame.new(), CFrame.new(), Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), Vector3.new(60, 0, 0), 0.5)
		t.ok(math.abs(new.LookVector:Dot(Vector3.new(0, 0, -1)) - math.cos(0.5)) < 1e-4)
	end)
	t.test("somebody nearer than the end of the barrel is still where it points", function()
		local muzzle, way = Vector3.new(0.4, 0, -6), Vector3.new(0, 0, -1)
		local target = Vector3.new(2, 1, -3)
		local new = Aim.turn(CFrame.new(), CFrame.new(), CFrame.new(), muzzle, way, target, 2)
		local out, line = new * muzzle, new:VectorToWorldSpace(way)
		t.ok((target - out - line * (target - out):Dot(line)).Magnitude < 1e-3)
	end)
end
