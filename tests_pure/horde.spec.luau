--!nocheck
-- The pushes: their rules, and the real server/Horde.luau and Raid.luau on a pretend field.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local newRandom = require("./support/random")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local s_blows = 0
local function setup(count, day)
	local world = Pretend.new(".")
	local function no() end
	local shots, said, harm = {}, {}, 0
	world.stubs["src/server/Sidearm"] = {
		track = function(model, _, onHit) shots[model] = onHit model:SetAttribute("Health", 1) end,
		drop = function(model) shots[model] = nil end,
		firedAt = function() return -100 end,
	}
	world.stubs["src/server/Hazards"] = { count = function() return 0 end }
	world.stubs["src/server/Storm"] = { thick = function() return 0 end }
	world.stubs["src/server/Credits"] = { add = no }
	world.stubs["src/server/HuntNews"] = { say = function(text) table.insert(said, text) end }
	local space = rawget(world.services.Workspace, "_").props
	space.Raycast = function(_, from, way)
		local to = from + way
		if from.Y > 0 and to.Y < 0 then
			return { Position = from + way * (from.Y / (from.Y - to.Y)), Instance = world.new("Part", "Floor") }
		end
		return nil
	end
	local room = world.new("Folder", "CommandRoom")
	room.Parent = world.services.Workspace
	local switch = world.new("Model", "MainSwitch")
	switch.Parent = room
	local hub = world.new("Part", "DecorHub")
	hub.Parent = switch
	local round = world.new("Folder", "Round")
	round:SetAttribute("Day", day or 1)
	round:SetAttribute("Blackout", 0)
	world.services.Workspace.Terrain = world.new("Terrain", "Terrain")
	local isOn = true
	local crew = {}
	for index = 1, count do
		crew[index] = world.addPlayer("P" .. index, index)
		local human = crew[index].Character:FindFirstChildOfClass("Humanoid")
		rawget(human, "_").props.TakeDamage = function() s_blows += 1 end
	end
	local Raid = world.load("src/server/Raid")
	Raid.build(room, {
		round = round,
		folder = room,
		isOn = function() return isOn end,
		rootOf = function(player) return player.Character and player.Character:FindFirstChild("HumanoidRootPart") end,
		damage = function(amount) harm += amount end,
		push = no, reward = no, oneShot = function() return false end,
		say = no, isEasy = function() return false end, burn = no,
	})
	local Horde = world.load("src/server/Horde")
	Horde.build(round, room)
	local s = { world = world, round = round, crew = crew, said = said, shots = shots, Horde = Horde, clock = 0 }
	function s.harm() return harm end
	function s.run(seconds, isAway, each)
		local last
		for _ = 1, math.ceil(seconds * 10) do
			world.run(0.1, 0.1)
			s.clock += 0.1
			last = Horde.step(0.1, s.clock, isAway == true) or last
			if each then each() end
		end
		return last
	end
	function s.shootAll()
		for model, hit in table.clone(shots) do
			if model.Name ~= "ControlMast" then
				for _ = 1, 40 do
					if shots[model] then hit(crew[1], { much = 1, isWeak = true, kind = "Sidearm" }) end
				end
			end
		end
	end
	function s.count()
		local n = 0
		for model in shots do n += if model.Name ~= "ControlMast" then 1 else 0 end
		return n
	end
	return s
end

return function(t)
	local Rules = Pretend.new(".").load("src/shared/HordeRules")
	t.test("each push is harder than the last, for any crew and day", function()
		local function total(counts) return counts.Breaker + counts.Hunter + counts.Guard end
		for crew = 1, 8 do
			for day = 1, 5 do
				local last = 0
				for push = 1, 6 do
					local new = total(Rules.counts(push, crew, day))
					t.ok(new > last, `{crew} {day} {push}: {new}`)
					last = new
				end
			end
			t.ok(total(Rules.counts(1, crew, 1)) >= 3)
		end
		t.eq(total(Rules.counts(1, 1, 1)), 5)
	end)
	t.test("the first comes within the first minute or so, and there is quiet after it", function()
		local state = Rules.new(1, 0.5)
		local clock, began = 0, nil
		for _ = 1, 4000 do
			clock += 0.1
			if Rules.wait(state, 0.1, clock, true) then began = clock break end
		end
		t.ok(began < 70)
		Rules.over(state, 0)
		t.ok(state.left >= 30)
	end)
	t.test("tearing at the front has an end", function()
		local state, sum = Rules.new(1, 0), 0
		for _ = 1, 5000 do sum += Rules.tear(state, 0.1, 6) end
		t.ok(math.abs(sum - Rules.HARM_MOST) < 0.01)
	end)
	t.test("left alone they come, tear at the base, and are called back", function()
		local s = setup(1)
		s.crew[1].Character.HumanoidRootPart.Position = Vector3.new(0, 3, -20)
		s.world.services.Workspace:SetAttribute("HuntHorde", 1)
		local most = 0
		s.run(2)
		t.eq(s.round:GetAttribute("Horde"), 1)
		s.run(Rules.LASTS + 8, false, function() most = math.max(most, s.count()) end)
		t.eq(most, 5)
		t.ok(s.harm() > 1 and s.harm() <= Rules.HARM_MOST, s.harm())
		t.eq(s.round:GetAttribute("Horde"), 0)
		t.eq(s.count(), 0)
	end)
	t.test("all of them shot down, and it is beaten", function()
		local s = setup(1)
		s.world.services.Workspace:SetAttribute("HuntHorde", 1)
		local got
		for _ = 1, 45 do got = s.run(1) or got s.shootAll() end
		t.eq(got, "Beaten")
		t.eq(s.round:GetAttribute("Horde"), 0)
	end)
	t.test("the white guards at the garage shoot back", function()
		local s = setup(1)
		s.crew[1].Character.HumanoidRootPart.Position = Vector3.new(0, 3, -20)
		s.world.services.Workspace:SetAttribute("HuntHorde", 2)
		s.run(50)
		local shots = 0
		for _, thing in s.world.services.Workspace:GetDescendants() do
			if thing.Name ~= "Turret" then shots += thing:GetAttribute("Shots") or 0 end
		end
		t.ok(shots >= 4, shots)
	end)
	t.test("the relay smashed, no more of them come", function()
		local s = setup(1)
		s.world.services.Workspace:SetAttribute("HuntHorde", 4)
		s.run(9)
		local mast
		for model in s.shots do mast = if model.Name == "ControlMast" then model else mast end
		t.ok(mast, "a relay")
		s.crew[1].Character.HumanoidRootPart.Position = Vector3.new(0, 3, 60)
		local before = s.count()
		for _ = 1, Rules.RELAY_HITS do s.shots[mast](s.crew[1], { much = 1, isWeak = false, kind = "Sidearm" }) end
		t.eq(s.shots[mast], nil)
		local most = 0
		s.run(20, false, function() most = math.max(most, s.count()) end)
		t.ok(most <= before, `{most} {before}`)
		s.shootAll()
		s.run(1)
		t.eq(s.round:GetAttribute("Horde"), 0)
	end)
	t.test("never more than may stand at once, and nothing is left when the day ends", function()
		local s = setup(4, 4)
		s.world.services.Workspace:SetAttribute("HuntHorde", 6)
		s.run(60, false, function() t.ok(s.count() <= Rules.MOST) end)
		s.Horde.stop()
		t.eq(s.count(), 0)
		t.eq(next(s.shots), nil)
	end)
	t.test("with everybody gone they lose interest", function()
		local s = setup(1)
		s.world.services.Workspace:SetAttribute("HuntHorde", 2)
		s.run(15)
		s.run(1, true)
		t.eq(s.count(), 0)
		t.eq(s.round:GetAttribute("Horde"), 0)
	end)
end
