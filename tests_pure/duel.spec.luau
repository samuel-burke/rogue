--!nocheck
-- One of ours and one of EON's hand to hand, and people off their feet: src/shared/DuelRules.luau,
-- the real server/Raid.luau and client/Knockdown.luau in a pretend Roblox.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local FLAT = Vector3.new(1, 0, 1)

local function setup(wins, count)
	local world = Pretend.new(".")
	local function no() end
	world.stubs["src/server/Sidearm"] = {
		track = function(model) model:SetAttribute("Health", 1) end,
		drop = no,
		firedAt = function() return -100 end,
		help = function() return nil end,
	}
	world.services.Workspace.Terrain = world.new("Terrain", "Terrain")
	rawget(world.services.Workspace, "_").props.Raycast = function() return nil end
	local Rules = world.load("src/shared/DuelRules")
	local rules = {}
	for name, value in Rules do rules[name] = value end
	if wins ~= nil then
		rules.wins = function() return wins end
		rules.knocks = function(isHeavy, isQuick, since) return Rules.knocks(isHeavy, isQuick, since, 0) end
	end
	world.stubs["src/shared/DuelRules"] = rules
	local Raid = world.load("src/server/Raid")
	local room = world.new("Folder", "Room")
	room.Parent = world.services.Workspace
	local round = world.new("Folder", "Round")
	local pushed = {}
	Raid.build(room, {
		folder = room, round = round, damage = no, burn = no,
		push = function(_, player) table.insert(pushed, player) end,
		rootOf = function(player) return player.Character and player.Character:FindFirstChild("HumanoidRootPart") end,
		isOn = function() return true end, isEasy = function() return false end, oneShot = function() return false end,
		reward = no, say = no,
	})
	local field = world.new("Folder", "Field")
	field.Parent = world.services.Workspace
	local pack = Raid.pack(field, Vector3.new(0, 0, 60), 60)
	local people = {}
	for index = 1, count or 0 do
		local player = world.addPlayer("P" .. index, index)
		table.insert(people, { player = player, root = player.Character.HumanoidRootPart })
	end
	return {
		world = world, Raid = Raid, pack = pack, people = people, pushed = pushed, Rules = rules,
		ours = function()
			local list = {}
			for _, model in room.Raid:GetChildren() do
				if model.Name == "OurWalker" then table.insert(list, model) end
			end
			return list
		end,
		theirs = function() return field:GetChildren()[1] end,
		run = function(seconds, each)
			for _ = 1, math.floor(seconds / 0.05) do
				Raid.stepEscort(0.05)
				pack.step(0.05, people)
				world.run(0.05)
				if each then each() end
			end
		end,
	}
end

local function at(model)
	return model.Body.AlignPosition and model.Body.AlignPosition.Position * FLAT or model.Body.Position * FLAT
end

return function(t)
	t.test("the shove ends where the winner wants it, and starts in the middle", function()
		local Rules = Pretend.new(".").load("src/shared/DuelRules")
		for seed = 0, 6 do
			t.ok(Rules.shove(Rules.HOLDS, seed, true) > 1.5)
			t.ok(Rules.shove(Rules.HOLDS, seed, false) < -1.5)
			for time = 0, Rules.HOLDS, 0.1 do
				t.ok(math.abs(Rules.shove(time, seed, true)) < 3)
			end
		end
		t.ok(not Rules.wins(true, false, false, 0.3) and Rules.wins(false, true, false, 0.7))
		t.eq(Rules.limp(0.5), 1)
		t.eq(Rules.limp(Rules.DOWN + Rules.RISE), 0)
	end)

	for _, wins in { true, false } do
		t.test(`they take hold of each other, and {if wins then "EON's" else "ours"} goes down`, function()
			local s = setup(wins)
			s.pack.send(Vector3.new(-9.5, 0, 47), 1)
			local ours, theirs = nil, s.theirs()
			for _, model in s.ours() do
				if at(model).X < 0 then ours = model end
			end
			local least, both, loser = math.huge, 0, if wins then theirs else ours
			local slam, thrown = false, nil
			s.run(4, function()
				if ours:GetAttribute("Mode") == "Grapple" then
					t.eq(theirs:GetAttribute("Mode"), "Grapple")
					both += 1
					least = math.min(least, (at(ours) - at(theirs)).Magnitude)
				end
				slam = slam or (if wins then ours else theirs):GetAttribute("Mode") == "Slam"
				thrown = thrown or loser:GetAttribute("Thrown")
			end)
			t.ok(both > 30, `they held each other for {both} steps`)
			t.ok(math.abs(least - s.Rules.GAP) < 0.3, least)
			t.ok(slam, "nobody slammed")
			t.ok(typeof(thrown) == "Vector3")
			t.eq(loser:GetAttribute("Mode"), "Floored")
			t.eq(loser.Body.CanCollide, false)
			s.run(2.5)
			t.ok(loser:GetAttribute("Mode") ~= "Floored", "it never got up")
			t.eq(loser:GetAttribute("Thrown"), nil)
			if wins then
				t.ok(theirs:GetAttribute("Health") < 0.8)
			end
		end)
	end

	t.test("one that is gone in the middle of it lets the other go", function()
		local s = setup(true)
		s.pack.send(Vector3.new(-9.5, 0, 47), 1)
		s.run(1.5)
		s.pack.dropOne()
		s.run(0.3)
		for _, model in s.ours() do
			t.ok(model:GetAttribute("Mode") ~= "Grapple")
		end
	end)

	t.test("a blow takes somebody off their feet, once, and not again at once", function()
		local s = setup(true, 1)
		local person = s.people[1]
		person.root.Position = Vector3.new(60, 3, 60)
		s.pack.send(Vector3.new(60, 0, 66), 1)
		local human = person.player.Character:FindFirstChildOfClass("Humanoid")
		local times, last = 0, nil
		s.run(6, function()
			human.Health = 100
			local mark = person.player.Character:GetAttribute("Knocked")
			if mark ~= last then times += 1 last = mark end
		end)
		t.eq(times, 1)
		local way = person.player.Character:GetAttribute("KnockedBy")
		t.ok(way.Z < 0 and way.Y > 0, `{way}`)
		t.ok(#s.pushed > 0, "the next blows only push")
	end)

	t.test("limp for a moment, on every screen, and then up", function()
		local w = Pretend.new(".")
		local me = w.addPlayer("Me", 1)
		w.services.Players.LocalPlayer = me
		local Knockdown = w.load("src/client/Knockdown")
		Knockdown.start()
		w.run(0.1)
		local character = me.Character
		local human, root = character:FindFirstChildOfClass("Humanoid"), character.HumanoidRootPart
		human.ChangeState = function() end
		local joint = { motor = { Transform = CFrame.new() }, base = CFrame.new() }
		t.ok(not Knockdown.pose(character, { RS = joint }))
		character:SetAttribute("KnockedBy", Vector3.new(30, 20, 0))
		character:SetAttribute("Knocked", w.services.Workspace:GetServerTimeNow())
		w.run(0.2)
		t.eq(human.PlatformStand, true)
		t.ok(Knockdown.pose(character, { RS = joint }))
		t.ok(joint.motor.Transform ~= CFrame.new())
		w.run(2)
		t.eq(human.PlatformStand, false)
		t.eq(Knockdown.since(character), nil)
	end)
end
