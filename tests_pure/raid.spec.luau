--!nocheck
-- EON's walkers: the rules (src/shared/RaidRules.luau) and the real server/Hazards.luau
-- and server/Raid.luau in a pretend Roblox.

local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local ONE = { much = 1, isWeak = false, kind = "Sidearm", from = Vector3.new(0, 3, 60) }
local WEAK = { much = 2, isWeak = true, kind = "Sidearm", from = Vector3.new(0, 3, 60) }

local function setup(count, isEasy)
	local world = Pretend.new(".")
	local function no() end
	local shots, weak = {}, {}
	world.stubs["src/server/Sidearm"] = {
		track = function(model, _, onHit, how)
			shots[model] = onHit
			weak[model] = how and how.weak
			model:SetAttribute("Health", 1)
		end,
		drop = function(model)
			shots[model] = nil
		end,
		firedAt = function()
			return -100
		end,
	}
	world.stubs["src/server/MoreHazards"] = { build = no, begin = function() return false end, clash = function() return false end }
	world.stubs["src/server/Credits"] = { add = no }
	world.stubs["src/server/Moves"] = { hit = no }
	world.stubs["src/server/Hands"] = { take = function() return true end, free = no, load = no }
	world.stubs["src/server/Props"] = { has = function() return false end, place = no, fit = no, wear = no }
	world.stubs["src/server/Upgrades"] = { has = function() return false end }
	world.stubs["src/server/WaterRoom"] = { works = no }
	local said = {}
	world.stubs["src/server/HuntNews"] = { say = function(text)
		table.insert(said, text)
	end }
	local space = rawget(world.services.Workspace, "_").props
	space.Raycast = function(_, from, way)
		-- The front wall, open only at the garage.
		local to = from + way
		if (from.Z - 34) * (to.Z - 34) < 0 then
			local at = from + way * ((34 - from.Z) / way.Z)
			if math.abs(at.X) > 6 or at.Y > 10 then
				return { Position = at, Instance = world.new("Part", "Wall") }
			end
		end
		return nil
	end
	world.services.Workspace.Terrain = world.new("Terrain", "Terrain")
	local crew = {}
	for index = 1, count do
		local player = world.addPlayer("P" .. index, index)
		rawget(player, "_").props.GetNetworkPing = function()
			return 0.05
		end
		local human = player.Character:FindFirstChildOfClass("Humanoid")
		rawget(human, "_").props.TakeDamage = function(_, amount)
			human.Health = math.max(0, human.Health - amount)
		end
		crew[index] = player
	end
	local round, room = world.new("Folder", "Round"), world.new("Model", "CommandRoom")
	world.new("Folder", "Consoles").Parent = room
	local Hazards = world.load("src/server/Hazards")
	Hazards.build(room, round)
	local s = {
		world = world, round = round, crew = crew, Hazards = Hazards, Rules = world.load("src/shared/RaidRules"),
		shots = shots, weak = weak, hurt = {}, folder = room.Hazards, raid = room.Raid, cleared = {}, said = said,
	}
	Hazards.start({
		crew = count,
		isEasy = isEasy,
		onDamage = function(amount, kind)
			s.hurt[kind] = (s.hurt[kind] or 0) + amount
		end,
		onClear = function(kind)
			table.insert(s.cleared, kind)
		end,
	})
	function s.run(seconds, each)
		for _ = 1, math.ceil(seconds * 10) do
			world.run(0.1)
			if each then
				each()
			end
			Hazards.step()
		end
	end
	function s.put(player, x, z, y)
		player.Character.HumanoidRootPart.Position = Vector3.new(x, y or 3, z)
	end
	function s.walkers()
		local list = {}
		for _, child in s.folder:GetChildren() do
			if child.Name == "Walker" and child:GetAttribute("Mode") ~= "Down" then
				table.insert(list, child)
			end
		end
		return list
	end
	function s.at(model)
		return model.Body:FindFirstChildOfClass("AlignPosition").Position
	end
	function s.mast()
		return s.folder:FindFirstChild("ControlMast")
	end
	function s.isOn()
		for _, item in serde.decode("json", round:GetAttribute("Hazards")) do
			if item.kind == "Raid" then
				return item
			end
		end
		return nil
	end
	-- Ours out of the way, for what is about the others.
	function s.disarm()
		for _, model in s.raid:GetChildren() do
			if model.Name == "OurWalker" then
				model.Name = "Gone"
			end
		end
		s.Rules.OUR_RANGE = 0
	end
	-- Everybody where nothing can see them.
	for index, player in crew do
		s.put(player, -30 + index, -20)
	end
	return s
end

return function(t)
	local Rules = Pretend.new(".").load("src/shared/RaidRules")

	t.test("their way goes through the garage and never through a wall", function()
		for _, from in Rules.FROM do
			for name, job in Rules.JOBS do
				for slot = 1, 3 do
					local side = if from.X < 0 then -1 else 1
					local list = Rules.route(job, true, slot)
					if name == "DOORS" then
						for index, point in Rules.JOBS[if side < 0 then "WEST" else "EAST"].way do
							table.insert(list, index, point)
						end
					elseif math.sign(job.stand.X) ~= side then
						continue
					end
					local leave = Rules.leave(list[#list], side)
					table.move(leave, 1, #leave, #list + 1, list)
					local at = from
					for _, to in list do
						local isThere = false
						for _ = 1, 400 do
							at, isThere = Rules.walk(at, to, 0.9)
							local isInWall = math.abs(at.Z - 34) < 2.2 and math.abs(at.X) > 3.8 and math.abs(at.X) < 44
							t.ok(not isInWall, `{name} {slot} at {at}`)
							if isThere then
								break
							end
						end
						t.ok(isThere, `{name} never gets to {to}`)
					end
				end
			end
		end
	end)

	t.test("no two at one job stand in one another, six at the motor and three at a box", function()
		for name, job in Rules.JOBS do
			local many = if name == "DOORS" then 6 else 3
			for one = 1, many do
				for other = one + 1, many do
					local a, b = Rules.route(job, false, one), Rules.route(job, false, other)
					t.ok((a[#a] - b[#b]).Magnitude >= Rules.APART - 0.01, `{name} {one} {other}`)
				end
			end
		end
	end)

	t.test("the turret on its shoulder can be hit from every side, near and far, with a mouse", function()
		local Gunplay = Pretend.new(".").load("src/shared/Gunplay")
		local middle = CFrame.new(0, Rules.MIDDLE, 0)
		-- As client/Sidearm.luau makes one of it.
		local function target(place, isRound)
			return { at = middle.Position, radius = 3.2, weak = (middle * place).Position, weakRadius = 0.6, isWeakRound = isRound }
		end
		local turret, eye = target(Rules.TURRET, true), target(Rules.EYE, false)
		for turn = 0, 330, 30 do
			for _, far in { 12, 22, 40, 60 } do
				local from = CFrame.Angles(0, math.rad(turn), 0) * Vector3.new(0, 6, -far)
				local way = turret.weak - from
				t.eq(Gunplay.choose(from, way, { turret }, "Mouse"), 1, `{turn} degrees, {far} studs`)
				t.eq(Gunplay.land(from, way, turret), "Weak", `{turn} degrees, {far} studs`)
			end
		end
		t.ok(Gunplay.land(Vector3.new(0, 6, 22), eye.weak - Vector3.new(0, 6, 22), eye) ~= "Weak", "the eye only from the front")
	end)

	t.test("the mast is low enough for the wall round the roof, and moves", function()
		for roll = 0, 0.99, 0.09 do
			local last = nil
			for turn = 1, 6 do
				local at = Rules.mastAt(turn, roll)
				t.ok(at ~= last, "a new place")
				t.ok(at.Y + Rules.MAST_TALL < 31, "seen from the yard")
				t.ok(math.abs(at.X) < 40 and math.abs(at.Z) < 32, "on the roof")
				-- Not on the room up there.
				t.ok(not (at.X > 18 and at.Z > 6), tostring(at))
				last = at
			end
		end
	end)

	t.test("left alone it mends itself, and a second ram soon enough is still the end", function()
		local Throw = Pretend.new(".").load("src/shared/ThrowRules")
		local function rams(pause)
			local hull = Rules.newHull(1)
			Rules.hit(hull, math.ceil(hull.most * Throw.COSTS), false, false)
			for _ = 1, pause * 60 do
				Rules.mend(hull, 1 / 60)
			end
			return (Rules.hit(hull, math.ceil(hull.most * Throw.COSTS), false, false)), hull
		end
		t.ok(rams(0) and rams(8), "twice in a row")
		t.ok(not rams(20), "it has had time")
		local hull = Rules.newHull(1)
		for _ = 1, Rules.TURRET_HITS do
			Rules.hit(hull, 1, true, false)
		end
		for _ = 1, 60 * 60 do
			Rules.mend(hull, 1 / 60)
		end
		t.eq(hull.left, hull.most)
		t.ok(hull.turret <= 0, "its gun stays off")
		Rules.hit(hull, 999, false, false)
		t.eq(Rules.mend(hull, 60), false)
		t.eq(hull.left, 0, "down is down")
	end)

	t.test("the turret goes with eight shots or three blasts", function()
		local hull = Rules.newHull(1)
		local _, isOff = Rules.hit(hull, 1, false, false)
		t.eq(isOff, false)
		for _ = 1, Rules.TURRET_HITS - 1 do
			_, isOff = Rules.hit(hull, 1, true, false)
			t.eq(isOff, false)
		end
		_, isOff = Rules.hit(hull, 2, true, false)
		t.eq(isOff, true)
		_, isOff = Rules.hit(hull, 1, true, false)
		t.eq(isOff, false, "only once")
		hull = Rules.newHull(1)
		for blast = 1, 3 do
			_, isOff = Rules.hit(hull, 4, false, false)
			t.eq(isOff, blast == 3)
		end
		t.eq(Rules.hit(hull, 9, false, true), true, "limp, everything counts twice")
	end)

	t.test("more of them from the second day on, and never more than can stand at the motor", function()
		t.eq(Rules.count(1), 3)
		t.eq(Rules.heavies(1), 0, "the first time alone")
		for crew = 1, 8 do
			for day = 1, 4 do
				local count, heavies = Rules.count(crew, false, day), Rules.heavies(crew, false, day)
				t.ok(count <= Rules.MOST and count - heavies <= Rules.INSIDE, `{crew} on day {day}: {count}, {heavies} heavy`)
				t.ok(count >= Rules.count(math.max(1, crew - 1), false, day))
				t.ok(day == 1 or heavies >= 1)
				t.ok(Rules.hits(crew, day) >= Rules.hits(crew, 1))
			end
			t.eq(Rules.heavies(crew, true, 1), 1, "one on the first day")
		end
	end)

	t.test("the plates of a heavy one turn more than half of a shot, but not in the turret, limp or in a blast", function()
		local function left(much, isWeak, isLimp)
			local hull = Rules.newHull(1, 2, true)
			Rules.hit(hull, much, isWeak, isLimp)
			return hull.most - hull.left
		end
		t.ok(math.abs(left(1, false, false) - Rules.HEAVY.PLATES) < 1e-6)
		t.eq(left(2, true, false), 2)
		t.eq(left(1, false, true), 2)
		t.eq(left(4, false, false), 4)
		t.ok(Rules.hits(1, 2, true) > 1.5 * Rules.hits(1, 2))
	end)

	t.test("its armor takes half of a shot, its joints nothing, and a heavy one's joints neither", function()
		local ahead = Vector3.new(0, 0, 1)
		local function zone(x, y, isHeavy)
			return (Rules.zone(Vector3.new(x, y, -30), ahead, isHeavy))
		end
		t.eq(zone(0, 7), "Armor", "its chest")
		t.eq(zone(0, 5.7), "Soft", "its waist")
		t.eq(zone(0.75, 2.9), "Soft", "a knee")
		t.eq(zone(1.95, 5.9), "Soft", "an elbow")
		t.eq(zone(0, 5.7 * 1.4, true), "Soft", "a large one's waist is higher")
		t.eq((Rules.zone(Vector3.new(0, 5.7, 30), ahead)), "Armor", "not what is behind you")
		local function left(isHeavy, much, isWeak, isLimp, where)
			local hull = Rules.newHull(1, 1, isHeavy)
			Rules.hit(hull, much, isWeak, isLimp, where)
			return hull.most - hull.left
		end
		t.eq(left(false, 1, false, false, "Armor"), Rules.ARMOR)
		t.eq(left(false, 1, false, false, "Soft"), 1)
		t.eq(left(false, 1, false, false), 1, "a car or one of ours")
		t.eq(left(false, 1, true, false, "Armor"), 1, "its gun")
		t.eq(left(false, 1, false, true, "Armor"), 2, "limp")
		t.eq(left(false, 4, false, false, "Armor"), 4, "a blast")
		t.eq(left(true, 1, false, false, "Soft"), 1)
		t.ok(math.abs(left(true, 1, false, false, "Armor") - Rules.HEAVY.PLATES) < 1e-6)
	end)

	t.test("a heavy one comes last, stays out of the garage and fires twice in a row", function()
		local s = setup(1)
		s.disarm()
		s.round:SetAttribute("Day", 2)
		s.Hazards.force("Raid")
		s.run(14)
		local list = s.walkers()
		t.eq(#list, 4)
		local heavy = list[4]
		for index, model in list do
			t.eq(model:GetAttribute("Heavy"), index == 4)
		end
		-- Its muzzle and what can be hit are as high as what is drawn.
		t.ok(heavy.Body.Size.Y > list[1].Body.Size.Y)
		for index = 1, 3 do
			for _ = 1, 40 do
				if s.shots[list[index]] then
					s.shots[list[index]](s.crew[1], ONE)
				end
			end
		end
		t.eq(#s.walkers(), 1)
		s.put(s.crew[1], 0, 60)
		local how, least = {}, math.huge
		heavy:GetAttributeChangedSignal("Aim"):Connect(function()
			table.insert(how, heavy:GetAttribute("Aim") or "Off")
		end)
		s.run(60, function()
			s.crew[1].Character:FindFirstChildOfClass("Humanoid").Health = 100
			least = math.min(least, s.at(heavy).Z)
		end)
		local all = table.concat(how, " ")
		t.ok(string.find(all, "Fire Follow Lock Fire Off", 1, true), all)
		t.ok(not string.find(all, "Fire Follow Lock Fire Follow Lock Fire Follow", 1, true), "never three")
		t.ok(least > 37, `it went in as far as {least}`)
	end)

	t.test("left alone they break the boxes, come in and set fire to the motor, then go", function()
		local s = setup(1)
		s.disarm()
		t.ok(s.Hazards.force("Raid"))
		s.run(4)
		t.eq(#s.walkers(), 2)
		local isInside = false
		s.run(70, function()
			for _, model in s.walkers() do
				isInside = isInside or s.at(model).Z < 33
			end
		end)
		t.ok(isInside, "nobody went in")
		t.eq(s.hurt.Raid, 7 + 7 + 9)
		t.ok(s.hurt.Burn, "and it burns")
		s.run(35)
		t.eq(s.isOn(), nil)
		t.eq(#s.walkers(), 0)
		t.eq(s.cleared[1], "Raid")
		t.eq(s.round:GetAttribute("RaidMast"), nil)
	end)

	t.test("shot in time they cost nothing", function()
		local s = setup(2)
		s.Hazards.force("Raid")
		s.run(38, function()
			for _, model in s.walkers() do
				if s.shots[model] and s.at(model).Z < 60 then
					s.shots[model](s.crew[1], if model:GetAttribute("Heavy") then WEAK else ONE)
				end
			end
		end)
		s.run(8)
		t.eq(s.hurt.Raid, nil)
		t.eq(#s.walkers(), 0)
		t.eq(s.isOn(), nil)
		t.eq(next(s.shots), nil, "nothing left to shoot")
	end)

	t.test("one with a turret shoots whoever is in the open, after its line has stood still", function()
		local s = setup(1)
		s.disarm()
		s.Hazards.force("Raid")
		s.run(12)
		s.put(s.crew[1], 0, 60)
		local human = s.crew[1].Character:FindFirstChildOfClass("Humanoid")
		local how = {}
		for _, model in s.walkers() do
			model:GetAttributeChangedSignal("Aim"):Connect(function()
				table.insert(how, model:GetAttribute("Aim") or "Off")
			end)
		end
		s.run(5)
		t.ok(string.find(table.concat(how, " "), "Follow Lock Fire", 1, true), table.concat(how, " "))
		t.ok(human.Health < 100 and human.Health > 40, `{human.Health}`)
	end)

	t.test("alone there is never more than one line", function()
		local s = setup(1)
		s.Hazards.force("Raid")
		s.run(12)
		s.put(s.crew[1], 0, 60)
		s.run(8, function()
			s.crew[1].Character:FindFirstChildOfClass("Humanoid").Health = 100
			local lines = 0
			for _, model in s.walkers() do
				local how = model:GetAttribute("Aim")
				lines += if how == "Follow" or how == "Lock" then 1 else 0
			end
			t.ok(lines <= 1, `{lines} lines`)
		end)
	end)

	t.test("without its turret it comes after them, and lifts its arms before it hits", function()
		local s = setup(1, true)
		s.disarm()
		s.Hazards.force("Raid")
		s.run(12)
		for _, model in s.walkers() do
			-- A heavy one's takes more.
			for _ = 1, 24 do
				if model:GetAttribute("Turret") ~= false then
					s.shots[model](s.crew[1], WEAK)
				end
			end
			t.eq(model:GetAttribute("Turret"), false)
			t.eq(s.weak[model], "Eye")
		end
		local one = s.walkers()[1]
		local at = s.at(one)
		s.put(s.crew[1], at.X, 70)
		local human = s.crew[1].Character:FindFirstChildOfClass("Humanoid")
		local swungAt, hitAt
		s.run(9, function()
			if not swungAt and one:GetAttribute("Swing") > 0 then
				swungAt = s.world.clock
			end
			if not hitAt and human.Health < 100 then
				hitAt = s.world.clock
			end
			for _, model in s.walkers() do
				t.eq(model:GetAttribute("Aim"), nil, "it has nothing to shoot with")
			end
		end)
		t.ok(swungAt and hitAt and hitAt - swungAt >= 0.55, "time to step back")
	end)

	t.test("one of them needs about five seconds for somebody who stands still", function()
		local s = setup(1, true)
		s.disarm()
		s.Hazards.force("Raid")
		s.run(12)
		local one = s.walkers()[1]
		for _, model in s.walkers() do
			for _ = 1, if model == one then 12 else 80 do
				if model:GetAttribute("Turret") ~= false or (model ~= one and model:GetAttribute("Mode") ~= "Down" and s.shots[model]) then
					s.shots[model](s.crew[1], WEAK)
				end
			end
		end
		local at = s.at(one)
		s.put(s.crew[1], at.X, 70)
		local human = s.crew[1].Character:FindFirstChildOfClass("Humanoid")
		local swungAt, deadAt
		s.run(20, function()
			local count = 0
			for _, model in s.walkers() do
				count += if model:GetAttribute("Swing") > 0 then 1 else 0
			end
			if not swungAt and count > 0 then
				swungAt = s.world.clock
			end
			if not deadAt and human.Health <= 0 then
				deadAt = s.world.clock
				t.ok(count == 1, `{count} at it`)
			end
		end)
		t.ok(deadAt and deadAt - swungAt > 4.4 and deadAt - swungAt < 5.6, `{deadAt and deadAt - swungAt}`)
	end)

	t.test("the mast smashed, they hang for a while, and then it is somewhere else", function()
		local s = setup(1)
		s.disarm()
		s.Hazards.force("Raid")
		s.run(11)
		local mast = s.mast()
		t.ok(mast, "one on the roof")
		t.eq(s.round:GetAttribute("RaidMast"), 1)
		local at = mast.Body.CFrame.Position
		s.put(s.crew[1], 0, 60)
		s.shots[mast](s.crew[1], ONE)
		t.eq(mast:GetAttribute("Health"), 1, "not from the yard")
		s.put(s.crew[1], at.X + 3, at.Z, 30)
		local prompt = mast.Body:FindFirstChildOfClass("ProximityPrompt")
		for _ = 1, 5 do
			prompt.Triggered:Fire(s.crew[1])
			s.run(0.4)
		end
		t.eq(mast:GetAttribute("Hits"), 2)
		local held = {}
		for _, model in s.walkers() do
			t.eq(model:GetAttribute("Mode"), "Limp")
			held[model] = s.at(model)
		end
		s.run(10)
		for model, was in held do
			t.eq(s.at(model), was, "it moved")
		end
		s.run(5)
		for model in held do
			t.ok(model:GetAttribute("Mode") ~= "Limp")
		end
		s.run(12)
		t.ok(s.mast() and (s.mast().Body.CFrame.Position - at).Magnitude > 5, "another place")
	end)

	t.test("the two at the motor do not stand in one another", function()
		local s = setup(1)
		s.disarm()
		s.Hazards.force("Raid")
		local both = 0
		s.run(80, function()
			local list = {}
			for _, model in s.walkers() do
				if model:GetAttribute("Mode") == "Work" and s.at(model).Z < 33 then
					table.insert(list, s.at(model))
				end
			end
			if #list == 2 then
				both += 1
				t.ok((list[1] - list[2]).Magnitude >= 4.9, `{list[1]} {list[2]}`)
			end
		end)
		t.ok(both > 0, "never both")
	end)

	t.test("arms do not reach through a wall", function()
		local s = setup(1, true)
		s.disarm()
		s.Hazards.force("Raid")
		s.run(21)
		local one = s.walkers()[1]
		t.eq(one:GetAttribute("Mode"), "Work")
		local at = s.at(one)
		for _ = 1, Rules.TURRET_HITS do
			s.shots[one](s.crew[1], WEAK)
		end
		-- In front of it until it lifts them, and then behind the wall.
		s.put(s.crew[1], at.X, at.Z - 3)
		local human = s.crew[1].Character:FindFirstChildOfClass("Humanoid")
		for _ = 1, 20 do
			if one:GetAttribute("Swing") > 0 then
				break
			end
			s.run(0.1)
		end
		t.ok(one:GetAttribute("Swing") > 0, "it never swung")
		s.put(s.crew[1], at.X, 33)
		t.ok(at.Z - 33 < Rules.REACH + 1, "near enough, but for the wall")
		human.Health = 100
		s.run(1)
		t.eq(human.Health, 100)
	end)

	t.test("the mast counts a press only from beside it", function()
		local s = setup(1)
		s.disarm()
		s.Hazards.force("Raid")
		s.run(11)
		local mast = s.mast()
		s.put(s.crew[1], 0, 60)
		mast.Body:FindFirstChildOfClass("ProximityPrompt").Triggered:Fire(s.crew[1])
		t.eq(mast:GetAttribute("Health"), 1)
	end)

	t.test("ours shoot at them, are shot down, and get up again when it is over", function()
		local s = setup(1)
		s.Hazards.force("Raid")
		local isDown, shots = false, 0
		s.run(70, function()
			for _, model in s.raid:GetChildren() do
				if model.Name == "OurWalker" then
					isDown = isDown or model:GetAttribute("Mode") == "Down"
					shots += if model:GetAttribute("Shots") then 1 else 0
				end
			end
		end)
		t.ok(shots > 0, "they never fired")
		t.ok(isDown, "nobody shot at them")
		s.run(60)
		for _, model in s.raid:GetChildren() do
			if model.Name == "OurWalker" then
				t.eq(model:GetAttribute("Mode"), "Stand")
			end
		end
	end)

	t.test("a car at speed floors one, it gets up, and the second time it is down", function()
		local s = setup(1)
		s.disarm()
		s.Hazards.force("Raid")
		s.run(8)
		local one = s.walkers()[1]
		local car = s.world.new("Model", "Car")
		local chassis = s.world.new("Part", "Chassis")
		chassis.Position = s.at(one)
		chassis.CFrame = CFrame.new(s.at(one))
		chassis.AssemblyLinearVelocity = Vector3.new(10, 0, 0)
		chassis.Parent = car
		car.Parent = s.world.services.Workspace
		s.run(0.2)
		t.eq(one:GetAttribute("Hits") == 2, false, "slowly it does not")
		chassis.CFrame = CFrame.new(s.at(one))
		chassis.Position = s.at(one)
		chassis.AssemblyLinearVelocity = Vector3.new(50, 0, 0)
		s.run(0.2)
		-- The first time costs it half. It lies there, and gets up.
		t.ok(math.abs(one:GetAttribute("Hits") - 0.55) < 0.03)
		t.eq(one:GetAttribute("Mode"), "Floored")
		chassis.CFrame, chassis.Position = CFrame.new(900, 3, 900), Vector3.new(900, 3, 900)
		local seen = {}
		for _ = 1, 100 do
			s.run(0.05)
			seen[one:GetAttribute("Mode")] = true
		end
		t.ok(seen.Rise, "it gets up")
		t.ok(one:GetAttribute("Mode") ~= "Floored" and one:GetAttribute("Mode") ~= "Rise", one:GetAttribute("Mode"))
		t.eq(one:GetAttribute("Thrown"), nil)
		t.ok(math.abs(one:GetAttribute("Hits") - 0.55) < 0.03)
		-- The second time it stays down.
		chassis.CFrame = CFrame.new(s.at(one))
		chassis.Position = s.at(one)
		s.run(0.2)
		t.eq(one:GetAttribute("Hits"), 2)
		t.eq(one:GetAttribute("Mode"), "Down")
	end)

	t.test("what people drive in the town floors one too, and tells its driver", function()
		local s = setup(1)
		s.disarm()
		s.Hazards.force("Raid")
		s.run(8)
		local one = s.walkers()[1]
		local car, chassis = s.world.new("Model", "Scout"), s.world.new("Part", "Chassis")
		chassis.CFrame, chassis.Position = CFrame.new(s.at(one)), s.at(one)
		chassis.AssemblyLinearVelocity = Vector3.new(50, 0, 0)
		chassis.Parent = car
		car.Parent = s.world.services.Workspace
		local tagged = s.world.services.CollectionService.GetTagged
		s.world.services.CollectionService.GetTagged = function(self, tag)
			return if tag == "TownCar" then { car } else tagged(self, tag)
		end
		s.run(0.2)
		t.eq(one:GetAttribute("Mode"), "Floored")
		t.ok(math.abs(one:GetAttribute("Hits") - 0.55) < 0.03)
		t.ok(car:GetAttribute("Slam") ~= nil)
	end)

	t.test("not with the door shut, and the end of the round clears it", function()
		local s = setup(1)
		s.Hazards.force("Siege")
		t.eq(s.Hazards.force("Raid"), false)
		s = setup(1)
		s.Hazards.force("Raid")
		t.eq(s.Hazards.force("Siege"), false)
		s.run(12)
		s.Hazards.stop()
		t.eq(#s.walkers(), 0)
		t.eq(s.mast(), nil)
		t.eq(next(s.shots), nil)
	end)

	t.test("nothing real stands in their way, and the boxes and posts are where there is room", function()
		local world = Pretend.new(".")
		world.useModels("Props")
		world.useModels("Rocket")
		world.stubs["src/server/Hazards"] = { force = function() end }
		world.stubs["src/server/Ranks"] = { cleared = function() end }
		world.stubs["src/server/Upgrades"] = { has = function() return false end }
		local workspace = world.services.Workspace
		local room = world.load("src/server/Room").build()
		world.load("src/server/WaterRoom").build(room)
		world.load("src/server/Decor").build(room)
		world.load("src/server/SystemsDecor").build(room)
		world.load("src/server/StationDecor").build(room)
		world.load("src/server/Outside").build()
		world.load("src/server/Basement").build(room)
		world.load("src/server/ControlRoom").build(room)
		local solid = {}
		for _, p in workspace:GetDescendants() do
			-- What is drawn, or what stops somebody. Nothing flat on the ground, and no roof.
			if p:IsA("BasePart") and p.Name ~= "Hill" and p.Size.Magnitude < 60 and (p.CanCollide ~= false or (p.Transparency or 0) < 0.9) then
				local at = p.CFrame.Position
				if math.abs(at.X) < 130 and at.Z > 20 and at.Z < 90 then
					table.insert(solid, p)
				end
			end
		end
		local function holds(p, at)
			local own = p.CFrame:PointToObjectSpace(at)
			return math.abs(own.X) <= p.Size.X / 2 and math.abs(own.Y) <= p.Size.Y / 2 and math.abs(own.Z) <= p.Size.Z / 2
		end
		-- As wide as its shoulders.
		local function check(at, what, wide)
			for _, p in solid do
				if (p.CFrame.Position - at).Magnitude < p.Size.Magnitude / 2 + 12 then
					for _, y in { 1.5, 4, 6.5, 8.5 } do
						for _, x in { -wide, 0, wide } do
							for _, z in { -1, 0, 1 } do
								t.ok(not holds(p, at + Vector3.new(x, y, z)), `{what}: {p.Parent and p.Parent.Name}.{p.Name} at {at}`)
							end
						end
					end
				end
			end
		end
		for index, from in Rules.FROM do
			local side = if index == 1 then -1 else 1
			for slot = 1, 6 do
				local list = Rules.route(Rules.JOBS[if side < 0 then "WEST" else "EAST"], true, (slot + 1) // 2)
				table.move(Rules.route(Rules.JOBS.DOORS, false, slot), 1, 9, #list + 1, list)
				table.move(Rules.leave(list[#list], side), 1, 9, #list + 1, list)
				local at = from
				for _, to in list do
					local isThere = false
					while not isThere do
						at, isThere = Rules.walk(at, to, 1)
						check(at, `the way from {index}`, 1.6)
					end
				end
			end
		end
		for _, at in Rules.POSTS do
			check(at, "a post", 2)
		end
		-- The masts, with room for somebody beside each.
		solid = {}
		for _, p in workspace:GetDescendants() do
			if p:IsA("BasePart") and p.CFrame.Position.Y > 20 and p.CFrame.Position.Y < 45 and p.Size.Magnitude < 60 and (p.CanCollide ~= false or (p.Transparency or 0) < 0.9) then
				table.insert(solid, p)
			end
		end
		for _, at in Rules.MASTS do
			check(at + Vector3.new(0, 0.2, 0), "a mast", 1.6)
		end
		for name, job in Rules.JOBS do
			for x = -1.4, 1.4, 0.7 do
				for y = -1.8, 1.8, 0.6 do
					local at = job.at + Vector3.new(x, y, if job.stand.Z > job.at.Z then 0.5 else -0.5)
					for _, p in solid do
						t.ok(not holds(p, at), `the box {name}: {p.Parent and p.Parent.Name}.{p.Name}`)
					end
				end
			end
		end
	end)

	t.test("what is drawn stands where the shots count, and keeps on its feet in everything it does", function()
		local world = Pretend.new(".")
		rawget(world.services.Workspace, "_").props.BulkMoveTo = function(_, parts, places)
			for index, part in parts do
				part.CFrame = places[index]
			end
		end
		world.addPlayer("Me", 1)
		world.useMachine()
		local Figures = world.load("src/client/Scenes/Figures")
		for _, kind in { "Theirs", "Ours", "Heavy" } do
			local isHeavy = kind == "Heavy"
			local figure = Figures.machine({ folder = world.new("Folder", "F") }, { isOurs = kind == "Ours", isArmed = true, tall = if isHeavy then Rules.HEAVY.TALL else nil })
			t.ok(#figure.parts <= 85, `{#figure.parts} parts`)
			Figures.put(figure, CFrame.new(), Figures.stand(0))
			local middle = CFrame.new(0, Rules.MIDDLE, 0)
			local gun = Figures.spot(figure, "Turret").Position
			t.ok((gun - (middle * Rules.onBody(Rules.TURRET, isHeavy)).Position).Magnitude < 0.5, `the turret is at {gun}`)
			for _, part in figure.parts do
				if part.Name == "Slit" then
					t.ok((part.CFrame.Position - (middle * Rules.onBody(Rules.EYE, isHeavy)).Position).Magnitude < 0.5, `the eye is at {part.CFrame.Position}`)
				end
			end
			local function low()
				local least = math.huge
				for _, part in figure.parts do
					local c, h = part.CFrame, part.Size / 2
					least = math.min(least, c.Position.Y - math.abs(c.RightVector.Y) * h.X - math.abs(c.UpVector.Y) * h.Y - math.abs(c.LookVector.Y) * h.Z)
				end
				return least
			end
			for time = 0, 4, 0.13 do
				for name, pose in { pry = Figures.pry(time), hang = Figures.hang(time, 1), blow = Figures.blow(math.min(time, 1), math.clamp(time - 1, 0, 1)), slump = Figures.slump(), walk = Figures.walk(time, 1, 0.34) } do
					Figures.put(figure, CFrame.new(), pose)
					local y = low()
					t.ok(y > -0.7 * (if isHeavy then Rules.HEAVY.TALL / 1.2 else 1) and y < 0.4, `{name} at {time}: its lowest is {y}`)
				end
			end
		end
	end)

	t.test("its hands are at the box it breaks, and its arm goes past the turret and not through it", function()
		local world = Pretend.new(".")
		rawget(world.services.Workspace, "_").props.BulkMoveTo = function(_, parts, places)
			for index, part in parts do
				part.CFrame = places[index]
			end
		end
		world.addPlayer("Me", 1)
		world.useMachine()
		local Figures = world.load("src/client/Scenes/Figures")
		local figure = Figures.machine({ folder = world.new("Folder", "F") }, { isOurs = false, isArmed = true })
		local job = Rules.JOBS.WEST
		local box = CFrame.lookAt(job.stand, job.stand + (job.at - job.stand) * Vector3.new(1, 0, 1)):PointToObjectSpace(job.at)
		for time = 0, 1.7, 0.1 do
			Figures.put(figure, CFrame.new(), Figures.pry(time))
			for _, name in { "LeftLowerArm", "RightLowerArm" } do
				local tip = Figures.spot(figure, name) * CFrame.new(0, -2.85, 0)
				local off = tip.Position - box
				-- The case is 3 by 3.8 and its front 0.3 before the middle of the job.
				t.ok(math.abs(off.X) < 1.7 and math.abs(off.Y) < 1.9 and off.Z > -0.4 and off.Z < 1.2, `{name} at {time}: {off} from the box`)
			end
		end
		for share = 0, 1, 0.05 do
			Figures.put(figure, CFrame.new(), Figures.blow(1, share))
			local gun = Figures.spot(figure, "Turret")
			local arm, elbow = Figures.spot(figure, "RightUpperArm"), Figures.spot(figure, "RightLowerArm")
			for along = 0.9, 2, 0.1 do
				local p = gun:PointToObjectSpace((arm * CFrame.new(0, -along, 0)).Position)
				t.ok(math.abs(p.X) > 0.46 or math.abs(p.Y) > 0.3 or math.abs(p.Z) > 0.6, `the upper arm is in the turret at {share}`)
			end
			for along = 0, 2.8, 0.1 do
				local p = gun:PointToObjectSpace((elbow * CFrame.new(0, -along, 0)).Position)
				t.ok(math.abs(p.X) > 0.46 or math.abs(p.Y) > 0.3 or math.abs(p.Z) > 0.6, `the forearm is in the turret at {share}`)
			end
		end
		-- Down on its back, the way Walkers.luau lays it: on the ground, not in it or over it.
		for seed = 0, 1 do
			Figures.put(figure, CFrame.new(0, 1.2, 0) * CFrame.Angles(math.rad(86), 0, 0), Figures.sprawl(seed))
			local least = math.huge
			for _, part in figure.parts do
				local c, h = part.CFrame, part.Size / 2
				least = math.min(least, c.Position.Y - math.abs(c.RightVector.Y) * h.X - math.abs(c.UpVector.Y) * h.Y - math.abs(c.LookVector.Y) * h.Z)
			end
			t.ok(least > -0.7 and least < 0.3, `on its back its lowest is {least}`)
		end
	end)
end
