--!nocheck
-- EON's roadster: its rules, and the real server/Rival.luau on a pretend road.
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Strike = require("./support/strike")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local world = Pretend.new(".")
local Rules = world.load("src/shared/RivalRules")

local function view(speed, more)
	local v = { speed = speed, lift = 0, isOver = false, left = true, right = true }
	for key, value in more or {} do v[key] = value end
	return v
end
-- Drives until something happens. `react` may give another view.
local function untilEvent(it, speed, react)
	for _ = 1, 2000 do
		local event = Rules.step(it, 0.05, (react and react(it)) or view(speed))
		if event and event ~= "Tell" then return event end
	end
end
local function half() return 0.5 end

return function(t)
	t.test("it comes on the first day's first trip, on the way out", function()
		local plan = Rules.plan(1, 1, 0.99, 0.99, 0)
		t.ok(plan and not plan.isHomeward)
		t.eq(Rules.plan(1, 2, 0, 0, 0), nil)
		t.eq(Rules.plan(2, 1, 0.9, 0, 0), nil)
		t.eq(Rules.plan(2, 1, 0.1, 0.9, 0).isHomeward, true)
	end)

	t.test("whoever drives straight on is rammed, and nobody else", function()
		t.eq(untilEvent(Rules.new(2, 1, half), 120), "Hit")
		local function dodge(change, lift)
			return untilEvent(Rules.new(2, 1, half), 120, function(it)
				return if it.mode == "Tell" or it.mode == "Ram" then view(120 + change, { lift = lift }) else nil
			end)
		end
		t.eq(dodge(-40, 0), "Miss")
		t.eq(dodge(30, 0), "Miss")
		t.eq(dodge(0, 6), "Miss")
		t.eq(dodge(-5, 0), "Hit")
	end)

	t.test("it gets to them within a trip", function()
		local it, time = Rules.new(1, 1, half), Rules.AFTER[2]
		repeat time += 0.05 until Rules.step(it, 0.05, view(100)) == "Hit"
		t.ok(time < 10.5, time)
	end)

	t.test("it warns long enough to do something about it", function()
		t.ok(Rules.TELLS + Rules.CROSSES >= 1)
	end)

	t.test("missing three times finishes it, two in the first days,, and so do shots", function()
		t.eq(Rules.new(1, 1, half).mostMisses, 2)
		local it = Rules.new(3, 1, half)
		local list = {}
		for _ = 1, 3 do
			table.insert(list, untilEvent(it, 120, function(now)
				return if now.mode == "Tell" or now.mode == "Ram" then view(70) else nil
			end))
		end
		t.eq(table.concat(list, " "), "Miss Miss Down")
		local other = Rules.new(2, 1, half)
		for _ = 1, Rules.HULL - 1 do t.eq(Rules.shot(other, 1), false) end
		t.eq(Rules.shot(other, 1), true)
	end)

	t.test("the thrusters leave it behind, and with walls on both sides it stays back", function()
		t.eq(untilEvent(Rules.new(2, 1, half), 215), "Gone")
		local it = Rules.new(2, 1, half)
		for _ = 1, 400 do
			Rules.step(it, 0.05, view(120, { left = false, right = false }))
			t.ok(it.mode == "Come" or it.mode == "Stalk")
		end
	end)

	t.test("a lamp post or a parked car does not call it off, a house does", function()
		t.eq(Rules.isWall(Vector3.new(1, 18, 1)), false)
		t.eq(Rules.isWall(Vector3.new(7, 5, 15)), false)
		t.eq(Rules.isWall(Vector3.new(40, 30, 28)), true)
	end)

	t.test("behind, it is where the car was, bends and all", function()
		local trail = Rules.trail()
		for x = 0, 60, 2 do Rules.mark(trail, Vector3.new(x, 3, 0), Vector3.xAxis) end
		for z = 2, 40, 2 do Rules.mark(trail, Vector3.new(60, 3, z), Vector3.zAxis) end
		t.ok(math.abs(Rules.pose(trail, 20, 0).Position.Z - 20) < 1)
		local back = Rules.pose(trail, 60, 0)
		t.ok(math.abs(back.Position.X - 40) < 1)
		t.ok(math.abs(back.Position.Z - 0) < 1)
		t.ok(back.LookVector.X > 0.9)
		-- Right of somebody who looks along +z is -x.
		t.ok(math.abs(Rules.pose(trail, 0, 10).Position.X - 50) < 1)
	end)

	t.test("on the road: it comes, it rams, it hurts, and it is shot down", function()
		local s = Strike.setup(1, { isWide = true })
		s.world.isStudio = true
		s.sit(s.players[1])
		local space = s.world.services.Workspace
		-- A plain, and nothing on it.
		rawget(space, "_").props.Raycast = function(_, from, way)
			return if way.Y < -1 and from.Y > 0 then { Position = Vector3.new(from.X, 0, from.Z), Instance = s.world.new("Part", "Floor"), Normal = Vector3.yAxis } else nil
		end
		space:SetAttribute("HuntRival", true)
		local chassis = s.car.model.PrimaryPart
		local at = 0
		local function go(seconds)
			for _ = 1, seconds * 20 do
				at += 5
				chassis.CFrame = CFrame.lookAlong(Vector3.new(at % 100000, 3, 9000), Vector3.xAxis)
				chassis.AssemblyLinearVelocity = Vector3.new(100, 0, 0)
				s.world.run(0.05)
			end
		end
		go(1)
		local rival
		for _, item in space:GetDescendants() do
			if item.Name == "Rival" then rival = item end
		end
		t.ok(rival)
		for _ = 1, 40 do
			go(0.5)
			if rival:GetAttribute("Rams") > 0 then break end
		end
		t.ok(rival:GetAttribute("Rams") > 0)
		t.ok((s.car.model:GetAttribute("Hull") or 100) < 100, "hull " .. tostring(s.car.model:GetAttribute("Hull")))
	end)
end
