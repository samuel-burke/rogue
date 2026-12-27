--!nocheck
-- EON's masts in the open country (shared/OutpostRules.luau, server/Outposts.luau), with the
-- real Raid.luau on a pretend field.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local newRandom = require("./support/random")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local s_blows = 0
local function setup(count, day)
	local world = Pretend.new(".")
	local config = table.clone(world.load("src/shared/Config"))
	config.WideMap = true
	world.stubs["src/shared/Config"] = config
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
	world.stubs["src/server/Props"] = { fit = no, has = function() return false end, place = no, stand = no, hide = no, swap = function(_, p) return p end, wear = no, stretch = no }
	world.stubs["src/server/Upgrades"] = { has = function() return false end }
	world.stubs["src/server/CarDamage"] = { isBroken = function() return false end, hit = no }
	local Door = world.load("src/server/GarageDoor")
	Door.build(round, room)
	local Smash = world.load("src/server/Smash")
	local screen = world.new("Part", "TableScreen")
	screen.Size = Vector3.new(7, 4, 0.3)
	screen.CFrame = CFrame.new(0, 7, -3.5)
	screen.Parent = room
	Smash.build(room)
	world.isStudio = true
	local Outposts = world.load("src/server/Outposts")
	Outposts.build()
	local s = { world = world, crew = crew, said = said, shots = shots, Outposts = Outposts, clock = 0, day = day or 1 }
	function s.blows() local n = s_blows s_blows = 0 return n end
	function s.at(index, at) crew[index].Character.HumanoidRootPart.Position = at end
	-- How many masts fell meanwhile.
	function s.run(seconds, each)
		local fell = 0
		for _ = 1, math.ceil(seconds * 10) do
			world.run(0.1, 0.1)
			s.clock += 0.1
			fell += if Outposts.step(0.1, s.clock, s.day) then 1 else 0
			if each then each() end
		end
		return fell
	end
	function s.masts()
		local list = {}
		for model, onHit in shots do if model.Name == "ControlMast" then table.insert(list, { model = model, hit = onHit }) end end
		return list
	end
	function s.guards()
		local list = {}
		for model, onHit in shots do if model.Name ~= "ControlMast" then table.insert(list, { model = model, hit = onHit }) end end
		return list
	end
	function s.fell(guard)
		for _ = 1, 600 do if shots[guard.model] then guard.hit(crew[1], { much = 1, isWeak = true, kind = "Rifle" }) end end
	end
	function s.post(index)
		world.services.Workspace:SetAttribute("HuntPost", index)
		s.run(0.2)
	end
	return s
end

return function(t)
	local Rules = Pretend.new(".").load("src/shared/OutpostRules")
	local Plan = Pretend.new(".").load("src/shared/MapPlan")
	local Hides = Pretend.new(".").load("src/shared/HidePlaces")

	t.test("every place is flat, dry and open, beside a road and away from the hideouts", function()
		local trees = Plan.trees()
		for _, site in Rules.SITES do
			local far = Plan.toRoad(site.at.X, site.at.Z)
			t.ok(far > 12 and far < 34, `{site.name}: {far} from a road`)
			for turn = 0, 345, 15 do
				for off = 0, 18, 6 do
					local x, z = site.at.X + math.cos(math.rad(turn)) * off, site.at.Z + math.sin(math.rad(turn)) * off
					t.ok(not Plan.isWater(x, z) and Plan.height(x, z) < 0.3 and not Plan.isBuilt(x, z, 2), `{site.name}: {x}, {z}`)
				end
			end
			for _, tree in trees do
				t.ok((tree.x - site.at.X) ^ 2 + (tree.z - site.at.Z) ^ 2 > 64, `{site.name}: a tree`)
			end
			for name, place in Hides.LIST do
				t.ok((place.x - site.at.X) ^ 2 + (place.z - site.at.Z) ^ 2 > 110 ^ 2, `{site.name}: {name}`)
			end
		end
	end)

	t.test("two a day, well apart, and other ones the next day", function()
		local random = newRandom(5)
		local last = {}
		for _ = 1, 200 do
			local plan = Rules.plan(function() return random:NextNumber() end, last)
			t.eq(#plan.sites, 2)
			t.ok((Rules.SITES[plan.sites[1]].at - Rules.SITES[plan.sites[2]].at).Magnitude >= Rules.APART)
			t.ok(not (table.find(last, plan.sites[1]) and table.find(last, plan.sites[2])))
			t.ok(plan.dueAt[1] <= 40, "one early on")
			last = plan.sites
		end
	end)

	t.test("they go up by themselves, and nobody stands there while nobody is near", function()
		local s = setup(1)
		s.run(45)
		t.eq(#s.masts(), 1)
		s.run(150)
		t.eq(#s.masts(), 2)
		t.eq(#s.guards(), 0)
		s.Outposts.stop()
		t.eq(#s.masts(), 0)
	end)

	t.test("guards wait at their places, and shots at the mast bring all of them", function()
		local s = setup(1)
		s.post(1)
		local at = Rules.SITES[1].at
		s.at(1, at + Vector3.new(0, 3, 85))
		s.run(4)
		t.eq(#s.guards(), Rules.guards(1, 1))
		t.eq(s.blows(), 0)
		s.masts()[1].hit(s.crew[1])
		s.run(14)
		t.ok(s.blows() > 0, "they came")
	end)

	t.test("too far off a shot does nothing; near by it falls once, and calls two more", function()
		local s = setup(1)
		s.post(1)
		local at = Rules.SITES[1].at
		s.at(1, at + Vector3.new(0, 3, Rules.FROM + 20))
		s.run(1)
		local mast = s.masts()[1]
		for _ = 1, 100 do mast.hit(s.crew[1]) end
		t.eq(s.run(0.3), 0)
		s.at(1, at + Vector3.new(0, 3, 60))
		local before = #s.guards()
		for _ = 1, 30 do mast.hit(s.crew[1]) end
		t.eq(s.run(0.3), 0)
		t.eq(#s.guards(), before + Rules.CALLS)
		local fell = 0
		for _ = 1, 30 do mast.hit(s.crew[1]) end
		fell += s.run(1)
		t.eq(fell, 1)
		t.eq(#s.masts(), 0)
	end)

	t.test("those that are down stay down when somebody comes back, the heavy one too", function()
		local s = setup(1, 2)
		s.post(1)
		local at = Rules.SITES[1].at
		s.at(1, at + Vector3.new(0, 3, 80))
		s.run(0.5)
		local all = #s.guards()
		t.eq(all, Rules.guards(2, 1))
		for _, guard in s.guards() do
			if guard.model:GetAttribute("Heavy") then s.fell(guard) end
		end
		s.at(1, Vector3.new(0, 3, 0))
		s.run(1)
		t.eq(#s.guards(), 0, "nobody near")
		s.at(1, at + Vector3.new(0, 3, 80))
		s.run(0.5)
		t.eq(#s.guards(), all - 1)
		for _, guard in s.guards() do t.ok(not guard.model:GetAttribute("Heavy")) end
	end)

	t.test("one of them has a gun, and it reaches further than anybody can shoot at the mast from", function()
		t.ok(Rules.REACH > Rules.FROM)
		local s = setup(1)
		s.post(1)
		s.at(1, Rules.SITES[1].at + Vector3.new(0, 3, 85))
		s.run(4)
		local armed = 0
		for _, guard in s.guards() do armed += if guard.model:GetAttribute("Turret") then 1 else 0 end
		t.eq(armed, Rules.gunners(1))
		t.eq(s.blows(), 0, "it leaves people be who have done nothing")
		s.masts()[1].hit(s.crew[1])
		local first
		for tick = 1, 60 do
			s.run(0.1)
			if s.blows() > 0 then first = first or tick / 10 end
		end
		t.ok(first and first > 1.4 and first < 4, `the first shot after {first}`)
	end)

	t.test("a war machine stands guard: it waits, wakes, keeps to its ground and pays double", function()
		t.ok(not Rules.hasWar(1, 1) and Rules.hasWar(1, 2) and Rules.hasWar(2, 1))
		local War = Pretend.new(".").load("src/shared/WarRules")
		local at = Rules.SITES[1].at
		for _, kind in War.GUARDS do
			local s = setup(1, 2)
			s.world.services.Workspace:SetAttribute("HuntPostWar", kind)
			s.post(1)
			s.blows() -- those of the test before
			local function machine()
				for model, onHit in s.shots do if model.Name == "WarMachine" then return model, onHit end end
				return nil
			end
			s.at(1, at + Vector3.new(0, 3, 110))
			s.run(4)
			local model, onHit = machine()
			t.ok(model, kind)
			t.eq(model:GetAttribute("War"), kind)
			t.eq(model:GetAttribute("Mode"), "Stand", kind .. " waits")
			t.eq(#s.guards(), Rules.guards(2, 1), "in place of one of the others")
			t.eq(s.blows(), 0)
			-- Hurt, left alone, and just as hurt when they come back.
			local from = at + Vector3.new(0, 3, 110)
			for _ = 1, 40 do onHit(s.crew[1], { much = 1, isWeak = false, kind = "Rifle", from = from, eye = from, way = at - from }) end
			local left = model:GetAttribute("Health")
			t.ok(left < 1 and left > 0, kind .. " is hard to take down")
			local most = 0
			local others = 0 -- how far the ones without a gun get from the mast
			s.run(20, function()
				for other in s.shots do
					if other.Name == "Walker" and not other:GetAttribute("Turret") then
						others = math.max(others, ((other.PrimaryPart.AlignPosition.Position - at) * Vector3.new(1, 0, 1)).Magnitude)
					end
				end
				most = math.max(most, ((model.PrimaryPart.AlignPosition.Position - at) * Vector3.new(1, 0, 1)).Magnitude)
			end)
			t.ok(others > Rules.STANDS + 20, `{kind}: the others come too: {others}`)
			t.ok(most > Rules.WAR_STANDS + 4 or kind == "Longshot", `{kind} comes: {most}`)
			t.ok(most <= War.POST_KEEPS + 35, `{kind} stays about: {most}`)
			left = model:GetAttribute("Health")
			s.at(1, Vector3.new(0, 3, 0))
			s.run(1)
			t.eq(machine(), nil, "nobody near")
			s.at(1, at + Vector3.new(0, 3, 110))
			s.run(0.5)
			model, onHit = machine()
			t.ok(math.abs(model:GetAttribute("Health") - left) < 0.06, kind)
			for _ = 1, 2000 do if machine() then onHit(s.crew[1], { much = 1, isWeak = false, kind = "Rifle", from = from, eye = from, way = at - from }) end end
			t.eq(machine(), nil)
			s.at(1, Vector3.new(0, 3, 0))
			s.run(1)
			s.at(1, at + Vector3.new(0, 3, 60))
			s.run(0.5)
			t.eq(machine(), nil, "it stays down")
			local mast = s.masts()[1]
			for _ = 1, 60 do mast.hit(s.crew[1]) end
			t.eq(s.Outposts.step(0.1, s.clock, 1), Rules.WAR_DOTS)
			s.Outposts.stop()
			t.eq(#s.guards(), 0)
		end
	end)

	t.test("its line goes where a car will be: whoever keeps on is hit, whoever brakes is not", function()
		local Nest = Pretend.new(".").load("src/shared/NestRules")
		local seconds = Nest.LOCK + Nest.RIDE_LOCK
		for _, spin in { 0, 0.8, -0.8 } do
			local speed = Vector3.new(0, 0, -90)
			local at = Vector3.new(60, 3, 0)
			local function drive(turn, brake)
				local here, v = at, speed
				for _ = 1, 100 do
					local dt = seconds / 100
					local a = turn * dt
					v = Vector3.new(v.X * math.cos(a) + v.Z * math.sin(a), 0, v.Z * math.cos(a) - v.X * math.sin(a))
					if v.Magnitude > 1 then v -= v.Unit * brake * dt end
					here += v * dt
				end
				return here
			end
			local spot = Nest.lead(at, speed, spin, seconds)
			t.ok((spot - drive(spin, 0)).Magnitude < 0.6, "the same curve")
			local from = Vector3.new(0, 4, -40)
			t.ok(Nest.isOnLine(drive(spin, 0), from, spot, Nest.RIDE_WIDTH))
			t.ok(not Nest.isOnLine(drive(spin, 60), from, spot, Nest.RIDE_WIDTH), "braking")
		end
	end)
end
