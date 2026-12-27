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
	world.stubs["src/server/Hazards"] = { count = function() return 0 end, pressing = function(isLate) return if world.isBurning and not isLate then 1 else 0 end }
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
	local wars = world.new("Folder", "WarModels")
	for _, kind in { "Breacher", "Longshot", "Tracker" } do
		world.new("Folder", kind).Parent = wars
	end
	wars.Parent = world.services.ReplicatedStorage
	local Horde = world.load("src/server/Horde")
	Horde.build(round, room)
	local s = { world = world, round = round, Door = Door, Smash = Smash, crew = crew, said = said, shots = shots, Horde = Horde, clock = 0 }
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
				for _ = 1, 240 do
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
		for crew = 1, 8 do
			local state, sum = Rules.new(1, 0), 0
			for _ = 1, 5000 do sum += Rules.tear(state, 0.1, 6, crew) end
			t.ok(math.abs(sum - Rules.harmMost(crew)) < 0.01, crew)
			t.ok(crew == 1 or Rules.harmMost(crew) < Rules.harmMost(1), "friends are never a disadvantage")
		end
		-- One of three leaves with more gone already than two may lose.
		local state = Rules.new(1, 0)
		state.harm = 23
		t.eq(Rules.tear(state, 0.1, 6, 2), 0)
	end)
	t.test("left alone they come, tear at the base, and are called back", function()
		local s = setup(1)
		s.crew[1].Character.HumanoidRootPart.Position = Vector3.new(0, 3, -20)
		s.world.services.Workspace:SetAttribute("HuntHorde", 1)
		local most = 0
		s.run(2)
		t.eq(s.round:GetAttribute("Horde"), 1)
		s.run(Rules.LASTS + 8, false, function() most = math.max(most, s.count()) end)
		t.eq(most, 6) -- five walkers and the first war machine
		t.ok(s.harm() > 1 and s.harm() <= Rules.harmMost(1) + 9, s.harm())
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
	t.test("the door holds them for a while, then they are in and smash what is there, until it is mended", function()
		local s = setup(1)
		local root = s.crew[1].Character:FindFirstChild("HumanoidRootPart")
		root.Position = Vector3.new(-30, 3, -28) -- inside, far from the door
		s.world.run(3, 0.1)
		t.ok(s.Door.isShut(), "shut with nobody near")
		s.world.services.Workspace:SetAttribute("HuntHorde", 1)
		local fell, held
		for second = 1, 105 do
			s.run(1)
			held = held or (if (s.round:GetAttribute("DoorLeft") or 0) < 100 then second else nil)
			if not s.Door.isShut() and s.round:GetAttribute("GarageDoor") == "Broken" then
				fell = second
				break
			end
		end
		t.ok(held and fell and fell - held >= 8 and fell - held < 45, `hit at {held}, down at {fell}`)
		root.Position = Vector3.new(0, 40, 0) -- on the roof
		for _ = 1, 90 do
			s.run(1)
		end
		t.ok(s.Smash.isDown("TABLE"), "the table is smashed")
		s.Door.reset()
		s.Smash.reset()
		s.world.run(3, 0.1)
		t.ok(s.Door.isShut() and not s.Smash.isDown("TABLE"), "whole again")
	end)
	t.test("at the door each has a place of its own, three abreast, and the others wait", function()
		local s = setup(4, 4)
		for index, player in s.crew do
			player.Character:FindFirstChild("HumanoidRootPart").Position = Vector3.new(-30 + index * 3, 3, -28)
		end
		s.world.services.Workspace:SetAttribute("HuntHorde", 3)
		local most, waits, close = 0, 0, 0
		s.run(60, false, function()
			if not s.Door.isShut() then return end
			local at = {}
			for model in s.shots do
				local body = model:FindFirstChild("Body")
				local align = body and body:FindFirstChildOfClass("AlignPosition")
				if not align then continue end -- the relay's mast
				local place = align.Position
				if model:GetAttribute("Mode") == "Pound" and place.Z > 34 and place.Z < 39 then table.insert(at, place) end
				if model:GetAttribute("Mode") == "Stand" and place.Z > 40 and place.Z < 54 then waits += 1 end
			end
			most = math.max(most, #at)
			for i = 1, #at do for j = i + 1, #at do if (at[i] - at[j]).Magnitude < 1.9 then close += 1 end end end
		end)
		t.ok(most >= 2 and most <= 3, `{most} at once`)
		t.eq(close, 0, "none stands inside another")
	end)
	t.test("runners: small, quick and soon down, and none in the first wave of the first day", function()
		for number = 1, 8 do t.ok(not Rules.isRunner(1, 1, number)) end
		local function quick(push)
			local s = setup(1)
			s.crew[1].Character.HumanoidRootPart.Position = Vector3.new(0, 3, 60)
			s.world.services.Workspace:SetAttribute("HuntHorde", push)
			local seen = {}
			s.run(30, false, function()
				for model in s.shots do
					local body = model:FindFirstChild("Body")
					local align = body and body:FindFirstChildOfClass("AlignPosition")
					if align then
						local was = seen[model] or { quick = model:GetAttribute("Quick") == true, far = 0, at = align.Position, most = 0 }
						was.most = math.max(was.most, ((align.Position - was.at) * Vector3.new(1, 0, 1)).Magnitude / 0.1)
						was.at = align.Position
						seen[model] = was
					end
				end
			end)
			local count, fast, slow = 0, 0, 0
			for _, was in seen do
				if was.quick then count += 1 fast = math.max(fast, was.most) else slow = math.max(slow, was.most) end
			end
			return count, fast, slow
		end
		t.eq((quick(1)), 0)
		local count, fast, slow = quick(2)
		t.ok(count >= 1, count)
		t.ok(fast > 24.5 and fast < 34, `{fast} and {slow}`)
		local _, later = quick(6)
		t.ok(later > 24.5 and later < 34, `a late wave: {later}`)
	end)
	t.test("every breaker has a piece of the wall within reach, and none shares it", function()
		t.eq(#Rules.WORKS, 8)
		for index, at in Rules.WORKS do
			t.ok(at.Z - 34.5 < 5 and math.abs(at.X) < 38, tostring(at))
			for other = 1, index - 1 do t.ok((Rules.WORKS[other] - at).Magnitude > 4.5) end
		end
	end)
	t.test("now and then a felled one leaves something, never the same twice running", function()
		local Drop = Pretend.new(".").load("src/shared/DropRules")
		local luck, last, count = Drop.new(), nil, 0
		for index = 1, 60 do
			local kind = Drop.roll(luck, 0.99, (index * 0.37) % 1, 0)
			if kind then
				count += 1
				t.ok(kind ~= last, kind)
				last = kind
			end
		end
		t.eq(count, 60 / Drop.SURE)
		t.eq(Drop.roll(Drop.new(), 0, 0.5, Drop.MOST), nil, "enough lying about")
	end)
	t.test("what they leave: guns hit harder, all hang limp, the door is mended", function()
		local s = setup(1)
		local Rules = s.world.load("src/shared/DropRules")
		local Drops = s.world.load("src/server/Drops")
		local root = s.crew[1].Character:FindFirstChild("HumanoidRootPart")
		local mended = 0
		s.Horde.onPatch = function(amount) mended += amount end
		s.world.services.Workspace:SetAttribute("HuntHorde", 1)
		root.Position = Vector3.new(0, 3, -20)
		s.run(16)
		t.ok(s.count() > 0, "some are here")
		s.Door.hit(50)
		local seen = {}
		for _ = 1, 200 do
			Drops.fell(Vector3.new(0, 0, -20))
			s.run(0.1)
			for _, kind in Rules.KINDS do
				if s.round:GetAttribute("DropKind") == kind and not seen[kind] then
					seen[kind] = true
					if kind == "Pulse" then
						t.ok(Drops.isOn("Pulse"))
						s.run(0.2)
						local limp = 0
						for model in s.shots do limp += if model:GetAttribute("Mode") == "Limp" then 1 else 0 end
						t.ok(limp > 0, "limp")
						s.run(Rules.SECONDS.Pulse + 0.5)
						t.ok(not Drops.isOn("Pulse"))
					elseif kind == "Charge" then
						t.ok(Drops.isOn("Charge"))
					end
				end
			end
		end
		t.ok(seen.Charge and seen.Pulse and seen.Patch, "all three")
		t.ok(mended >= Rules.MENDS)
		s.Horde.stop()
		t.ok(not Drops.isOn("Charge"))
	end)
	t.test("whoever waits behind can step up to the door from there", function()
		local Door = Pretend.new(".").load("src/shared/DoorRules")
		for number = 1, 30 do
			for _, side in { -1, 1 } do
				local waits = Door.spot(nil, number, Vector3.new(0, 0, Door.Z + side * 30))
				waits += Vector3.new(0, 0, side * 2.2) -- it may stop that much short
				t.ok(Door.claim({}, "me", waits, function() return true end) ~= nil, `{number} {side}`)
			end
		end
	end)
	t.test("one that is shot at its work goes for whoever did it, and the last ones come by themselves", function()
		local s = setup(1)
		local Raid = s.world.load("src/server/Raid")
		local root = s.crew[1].Character:FindFirstChild("HumanoidRootPart")
		root.Position = Vector3.new(0, 3, 110)
		local function after(prepare)
			local pack = Raid.pack(s.world.services.Workspace, Vector3.new(0, 0, 60), 165)
			pack.sees, pack.holds = 20, true
			pack.send(Vector3.new(0, 0, 60), 1)
			local walker = pack.list[1]
			walker.mind.temper, walker.mind.calm = "Bold", 0
			prepare(pack, walker)
			local from = walker.at
			for _ = 1, 90 do
				s.world.run(0.1, 0.1)
				pack.step(0.1, { { player = s.crew[1], root = root } })
			end
			local went = (walker.at - from).Magnitude
			pack.clear()
			return went
		end
		t.ok(after(function() end) < 2, "it has not seen anybody")
		t.ok(after(function(pack) pack.isWild = true end) > 12, "one of the last")
		local most = 0
		for _ = 1, 8 do
			most = math.max(most, after(function(_, walker) s.shots[walker.frame.model](s.crew[1], { much = 1, isWeak = false, kind = "Sidearm" }) end))
		end
		t.ok(most > 12, `shot, it went {most}`)
	end)
	t.test("the door goes up for people", function()
		local s = setup(1)
		s.crew[1].Character:FindFirstChild("HumanoidRootPart").Position = Vector3.new(0, 3, 42)
		s.world.run(1, 0.1)
		t.ok(not s.Door.isShut())
	end)
	t.test("trouble that stays does not keep EON quiet for good", function()
		local Rules = Pretend.new(".").load("src/shared/HordeRules")
		local state = Rules.new(2, 0)
		local held = 0
		for tick = 1, 2000 do
			t.ok(not Rules.wait(state, 0.1, tick * 0.1, false))
			held += if Rules.isClose(state) then 0.1 else 0
		end
		t.ok(state.isDue and not Rules.isClose(state))
		t.ok(held > 20 and held < 40, tostring(held))
		t.ok(Rules.wait(state, Rules.ASKS, 200, true), "it comes as soon as it can")
		t.eq(state.dueFor, 0)
	end)
	t.test("a fire left burning puts a wave off, and does not keep it away", function()
		local s = setup(1)
		s.world.isBurning = true
		s.run(60)
		t.eq(s.round:GetAttribute("Horde"), 0)
		s.run(45)
		t.eq(s.round:GetAttribute("Horde"), 1)
	end)
	t.test("standing behind the door does not hold it open for a gun in the yard, walking to it does", function()
		local Door = Pretend.new(".").load("src/shared/DoorRules")
		local start, still = Vector3.new(0, 3, 29), Vector3.zero -- where the crew starts the day
		t.ok(Door.isWanted(start, still, false))
		t.ok(not Door.isWanted(start, still, true))
		t.ok(not Door.isWanted(start, Vector3.new(16, 0, 0), true), "past it")
		t.ok(not Door.isWanted(start, Vector3.new(0, 0, -16), true), "away from it")
		t.ok(Door.isWanted(start, Vector3.new(0, 0, 16), true), "out")
		t.ok(Door.isWanted(Vector3.new(0, 3, 43), Vector3.new(0, 0, -16), true), "home")
		t.ok(Door.isWanted(Vector3.new(0, 3, 34), still, true), "in the way of it")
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
