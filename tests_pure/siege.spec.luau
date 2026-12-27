--!nocheck
-- The siege walker: where it goes, what holds it, and the real server/Siege.luau in a pretend yard.
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function setup(count, day)
	local world = Pretend.new(".")
	local shots, said, harm = {}, {}, 0
	world.stubs["src/server/Sidearm"] = {
		track = function(model, _, onHit) shots[model] = onHit model:SetAttribute("Health", 1) end,
		drop = function(model) shots[model] = nil end,
	}
	world.stubs["src/server/Hazards"] = { pressing = function(isLate) return if world.isBurning and not isLate then 1 else 0 end }
	world.stubs["src/server/Storm"] = { thick = function() return 0 end }
	world.stubs["src/server/Credits"] = { add = function() end }
	world.stubs["src/server/HuntNews"] = { say = function(text) table.insert(said, text) end }
	local on = day or 1
	world.stubs["src/server/Raid"] = { day = function() return on end, harm = function(much) harm += much end }
	local round = world.new("Folder", "Round")
	round:SetAttribute("Blackout", 0)
	local crew, hurt = {}, {}
	for index = 1, count do
		crew[index] = world.addPlayer("P" .. index, index)
		hurt[index] = 0
		rawget(crew[index].Character:FindFirstChildOfClass("Humanoid"), "_").props.TakeDamage = function(_, much) hurt[index] += much end
	end
	local Siege = world.load("src/server/Siege")
	Siege.build(round)
	local s = { world = world, round = round, crew = crew, said = said, hurt = hurt, Siege = Siege, Rules = world.load("src/shared/SiegeRules") }
	function s.harm() return harm end
	function s.stop() on = nil end
	function s.run(seconds) world.run(seconds, 1 / 20) end
	function s.put(index, at) crew[index].Character.HumanoidRootPart.CFrame = CFrame.new(at) crew[index].Character.HumanoidRootPart.Position = at end
	function s.model() return world.services.Workspace.Sieges:FindFirstChild("Siege") end
	function s.begin()
		for _ = 1, 500 do
			if s.model() then return s.model() end
			s.run(1)
		end
	end
	function s.site(name)
		for _, part in s.model():GetChildren() do
			if part:GetAttribute("Site") == name then return part end
		end
	end
	function s.shoot(name, much, by)
		local onHit = shots[s.site(name)]
		if onHit then onHit(crew[by or 1], { much = much, isWeak = false }) end
		return onHit ~= nil
	end
	return s
end

return function(t)
	local world = Pretend.new(".")
	local Rules = world.load("src/shared/SiegeRules")

	t.test("a guard that is down or a fire that burns does not keep it away", function()
		local s = setup(1)
		s.world.isBurning = true
		local at
		for second = 1, 500 do
			s.run(1)
			if s.model() then at = second break end
		end
		t.ok(at, "it came")
	end)

	t.test("it comes over the field and ends up before the door, looking at it", function()
		local ends = Rules.place(Rules.WAY)
		t.ok((ends.Position - Vector3.new(-36, 0, 112)).Magnitude < 1)
		t.ok(ends.LookVector:Dot((Vector3.new(0, 0, 36) - ends.Position).Unit) > 0.97)
		t.ok(Rules.MARCH > 15 and Rules.MARCH < 32)
	end)

	t.test("feet never slide while they stand, two are always down, and a leg is long enough", function()
		local last, most = {}, 0
		for tick = 0, 2400 do
			local along = Rules.along(tick / 60)
			local hull, down = Rules.hull(along), 0
			for index = 1, 4 do
				local foot, air, step = Rules.foot(index, along)
				local before = last[index]
				if before and air == 0 and before.air == 0 and before.step == step then
					t.ok((foot - before.foot).Magnitude < 0.01, "slides")
				elseif before then
					t.ok((foot - before.foot).Magnitude < 2, "jumps")
				end
				down += if air == 0 then 1 else 0
				last[index] = { foot = foot, air = air, step = step }
				most = math.max(most, (hull * Rules.HIPS[index] - foot).Magnitude)
			end
			t.ok(down >= 2)
		end
		t.ok(most < Rules.THIGH + Rules.SHIN, "leg " .. most)
		for index = 1, 4 do
			t.eq(last[index].air, 0)
		end
	end)

	t.test("thigh and shin meet at the knee, and the shin ends at the foot", function()
		local hull = Rules.hull(40)
		for index = 1, 4 do
			local foot = Rules.foot(index, 40)
			local thigh, shin = Rules.leg(hull * Rules.HIPS[index], foot, hull.Position)
			t.ok((thigh * Vector3.new(0, -Rules.THIGH, 0) - shin.Position).Magnitude < 0.05)
			t.ok((shin * Vector3.new(0, -Rules.SHIN, 0) - foot).Magnitude < 0.05)
			t.ok(shin.Position.Y > (hull * Rules.HIPS[index]).Y - 3, "knees up")
		end
	end)

	t.test("three plates off and three vents burst, from two sides at least", function()
		local fight = Rules.fight(1, 1)
		local function empty(name)
			local last
			for _ = 1, 200 do
				last = Rules.hit(fight, name, 1) or last
			end
			return last
		end
		t.eq(empty("FrontLeft"), "Burst")
		t.eq(Rules.hit(fight, "FrontLeft", 5), nil)
		t.eq(empty("FrontRight"), "Burst")
		t.eq(empty("Left"), "Down")
		t.eq(Rules.hit(fight, "Right", 5), nil)
	end)

	t.test("on the first day it comes, for somebody alone too", function()
		local s = setup(1, 1)
		s.put(1, Vector3.new(0, 3, 10))
		t.ok(s.begin() ~= nil)
		t.eq(s.round:GetAttribute("Siege"), true)
		t.eq(s.Siege.isOn(), true)
	end)

	t.test("left alone it fires six times and walks off", function()
		local s = setup(1, 1)
		s.put(1, Vector3.new(0, 3, 10))
		s.begin()
		s.run(130)
		t.eq(s.harm(), Rules.SHOTS * Rules.HARM_FIRST)
		t.eq(s.model(), nil)
		t.eq(s.hurt[1], 0) -- indoors
		t.eq(s.round:GetAttribute("Siege"), false)
	end)

	t.test("hits in the open muzzle cost it the shot", function()
		local s = setup(1, 1)
		s.put(1, Vector3.new(0, 3, 10))
		s.begin()
		t.eq(s.shoot("Muzzle", 1), false)
		s.run(Rules.OPENS + 1)
		t.ok(s.shoot("Muzzle", 20))
		t.eq(s.model():GetAttribute("Charge"), 0)
		s.run(6)
		t.eq(s.harm(), 0)
		t.eq(s.model():GetAttribute("Choked"), 1)
	end)

	t.test("it goes down, and leaves something to stand behind until the day is over", function()
		local s = setup(2, 1)
		s.put(1, Vector3.new(0, 3, 10))
		s.put(2, Vector3.new(0, 3, 10))
		s.begin()
		for _, name in { "FrontLeft", "FrontRight", "Right" } do
			s.shoot(name, 500)
			t.eq(s.site(name):GetAttribute("State"), "Vent")
			s.shoot(name, 500, 2)
		end
		t.eq(s.model():GetAttribute("Mode"), "Down")
		t.eq(s.Siege.isOn(), false)
		s.run(60)
		t.eq(s.harm(), 0)
		t.ok(s.model():FindFirstChild("Wreck") ~= nil)
		s.stop()
		s.run(1)
		t.eq(s.model(), nil)
	end)

	t.test("shells find whoever stands still outside, and nobody who has moved on", function()
		local s = setup(1, 1)
		s.put(1, Vector3.new(0, 3, 60))
		s.begin()
		s.run(Rules.OPENS + 4 + Rules.FLIES + 0.3)
		t.ok(s.hurt[1] > 20, "hurt " .. s.hurt[1] .. " charge " .. tostring(s.model():GetAttribute("Charge")) .. " " .. table.concat(s.said, "|"))
		local before = s.hurt[1]
		s.run(Rules.SHELLS - Rules.FLIES - 0.2)
		s.run(1)
		s.put(1, Vector3.new(30, 3, 60))
		s.run(2)
		t.eq(s.hurt[1], before)
	end)
end
