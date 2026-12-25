--!nocheck
-- The walkers at the rocket on the last night: the numbers (src/shared/PadRules.luau), the
-- real server/PadWalkers.luau and server/Raid.luau on the real ground of the launch site,
-- and a whole last night with them in it.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local LastNight = require("../src/shared/LastNight")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local FLAT = Vector3.new(1, 0, 1)
local ONE = { much = 1, isWeak = false, kind = "Sidearm", from = Vector3.new(0, 3, 60) }
local START = Vector3.new(0, 3, 112) -- the far edge of the yard

-- What is really built out there, as boxes.
local function site(world)
	world.useModels("Props")
	world.useModels("Rocket")
	world.services.Workspace:SetAttribute("WideMap", true)
	world.stubs["src/server/Hazards"] = { force = function() end, start = function() end, step = function() end, stop = function() end, hurry = function() return 0 end }
	world.stubs["src/server/Ranks"] = { cleared = function() end }
	world.stubs["src/server/Upgrades"] = { has = function() return false end }
	world.load("src/server/Outside").build()
	world.load("src/server/LaunchSite").build()
	world.load("src/server/Country").build()
	world.load("src/server/Rocket").new(world.services.Workspace, world.load("src/server/LaunchSite").Pad, world.load("src/server/LaunchSite").Landing)
	local solid = {}
	for _, p in world.services.Workspace:GetDescendants() do
		if p:IsA("BasePart") and p.CanCollide ~= false and p.Name ~= "Ground" and p.Name ~= "Hill" then
			local at = p.CFrame.Position
			if math.abs(at.X) < 190 and at.Z > 100 and at.Z < 430 and at.Y - p.Size.Magnitude / 2 < 9 then
				table.insert(solid, p)
			end
		end
	end
	return solid
end

local function holds(p, at)
	local own = p.CFrame:PointToObjectSpace(at)
	return math.abs(own.X) <= p.Size.X / 2 and math.abs(own.Y) <= p.Size.Y / 2 and math.abs(own.Z) <= p.Size.Z / 2
end

-- The nearest of them on a line, or the ground.
local function cast(solid, from, way)
	local best, least = nil, 1
	for _, p in solid do
		if (p.CFrame.Position - from).Magnitude < p.Size.Magnitude / 2 + way.Magnitude + 1 then
			local a, b = p.CFrame:PointToObjectSpace(from), p.CFrame:PointToObjectSpace(from + way)
			local half, step, t0, t1 = p.Size / 2, b - a, 0, 1
			for _, axis in { "X", "Y", "Z" } do
				local d = if math.abs(step[axis]) < 1e-6 then 1e-6 else step[axis]
				local u, v = (-half[axis] - a[axis]) / d, (half[axis] - a[axis]) / d
				t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
			end
			if t0 < t1 and t0 < least then
				best, least = p, t0
			end
		end
	end
	if from.Y > -0.1 and from.Y + way.Y * least < -0.1 then
		return { Position = from + way * ((-0.1 - from.Y) / way.Y), Instance = best }
	end
	return if best then { Position = from + way * least, Instance = best } else nil
end

local function setup(count)
	local world = Pretend.new(".")
	local solid = site(world)
	local s = { world = world, shots = {}, crew = {}, news = {}, seated = {}, phase = "Idle", solid = solid }
	world.stubs["src/server/Sidearm"] = {
		track = function(model, _, onHit) s.shots[model] = onHit end,
		drop = function(model) s.shots[model] = nil end,
		firedAt = function() return -100 end,
	}
	rawget(world.services.Workspace, "_").props.Raycast = function(_, from, way)
		return cast(solid, from, way)
	end
	world.services.Workspace.Terrain = world.new("Terrain", "Terrain")
	for index = 1, count do
		local player = world.addPlayer("P" .. index, index)
		local human = player.Character:FindFirstChildOfClass("Humanoid")
		rawget(human, "_").props.TakeDamage = function(_, amount)
			human.Health = math.max(0, human.Health - amount)
		end
		player.Character.HumanoidRootPart.Position = Vector3.new(index * 3, 3, 0)
		s.crew[index] = player
	end
	local round = world.new("Folder", "Round")
	s.round = round
	world.load("src/server/HuntNews").setup(round)
	local function no() end
	world.load("src/server/Raid").build(world.new("Model", "Room"), {
		folder = world.new("Folder", "Hazards"), round = round,
		push = no, damage = no, burn = no, reward = no, say = no, rootOf = no,
		isOn = function() return true end, isEasy = function() return false end, oneShot = function() return false end,
	})
	s.Rules, s.Raid = world.load("src/shared/PadRules"), world.load("src/shared/RaidRules")
	s.clock = 0
	s.pad = world.load("src/server/PadWalkers").start()
	function s.models()
		local list = {}
		local folder = world.services.Workspace:FindFirstChild("PadWalkers")
		for _, model in if folder then folder:GetChildren() else {} do
			if model:GetAttribute("Mode") ~= "Down" then
				table.insert(list, model)
			end
		end
		return list
	end
	function s.at(model)
		return model.Body:FindFirstChildOfClass("AlignPosition").Position - Vector3.new(0, s.Raid.MIDDLE, 0)
	end
	function s.human(index)
		return s.crew[index or 1].Character:FindFirstChildOfClass("Humanoid")
	end
	function s.put(index, at)
		s.crew[index].Character.HumanoidRootPart.Position = at
	end
	-- The walkers alone, on the night's clock.
	function s.run(seconds, each)
		for _ = 1, math.ceil(seconds * 10 - 0.01) do
			world.run(0.1)
			s.clock += 0.1
			if each then
				each(0.1)
			end
			s.pad.step(0.1, s.clock, LastNight.COUNT - s.clock, count)
			for _, model in s.models() do
				assert(not s.Rules.isByLift(s.at(model)), "one is by the lift")
			end
		end
	end
	-- Somebody straight to the button of the lift, looking at nothing. How long it took.
	function s.dash(index, speed)
		local goal = s.Rules.LIFT + Vector3.new(0, 3, 0)
		local at = START
		local took = 0
		while (goal - at).Magnitude > 8 and took < 40 do
			at += (goal - at).Unit * speed * 0.1
			s.put(index, at)
			took += 0.1
			s.run(0.1)
		end
		return took
	end
	return s
end

return function(t)
	local world = Pretend.new(".")
	local solid = site(world)
	local Rules, Raid = world.load("src/shared/PadRules"), world.load("src/shared/RaidRules")

	-- As wide as its shoulders, and as tall.
	local function check(at, what, wide)
		for _, p in solid do
			if (p.CFrame.Position - at).Magnitude < p.Size.Magnitude / 2 + 12 then
				for _, y in { 1.5, 4, 6.5, 8.5 } do
					for _, x in { -wide, 0, wide } do
						for _, z in { -wide, 0, wide } do
							t.ok(not holds(p, at + Vector3.new(x, y, z)), `{what}: {p.Parent and p.Parent.Name}.{p.Name} at {at}`)
						end
					end
				end
			end
		end
	end

	t.test("the lift is where the rocket has it, and nobody who can press it can be hit", function()
		local prompt = world.services.Workspace:FindFirstChild("LiftUpPrompt", true)
		t.ok(prompt, "no lift")
		local at = prompt.Parent.CFrame.Position
		t.ok(((at - Rules.LIFT) * FLAT).Magnitude < 0.5, `the lift is at {at}`)
		t.ok(Rules.KEEP_OFF >= prompt.MaxActivationDistance + Raid.REACH + 1, "it can reach somebody at the button")
		for _, spot in Rules.SPOTS do
			t.ok(not Rules.isByLift(spot.at), "one works by the lift")
			t.ok(Rules.isOnField(spot.at))
			local isLeg = false
			for _, p in solid do
				isLeg = isLeg or (p.Name == "MountLeg" and ((p.CFrame.Position - spot.leg) * FLAT).Magnitude < 0.1)
			end
			t.ok(isLeg, "no leg there to pry at")
		end
	end)

	t.test("nothing real stands in their way, from either side to every place", function()
		for _, from in Rules.FROM do
			for index, spot in Rules.SPOTS do
				local at = from
				for _, to in Rules.route(from, spot) do
					local isThere = false
					while not isThere do
						at, isThere = Raid.walk(at, to, 1)
						check(at, `to place {index}`, 1.4)
						t.ok(not Rules.isByLift(at), `by the lift at {at}`)
					end
				end
				t.ok((at - spot.at).Magnitude < 0.1)
			end
		end
	end)

	t.test("from anywhere on the field there is a way back that keeps off the lift", function()
		for x = -62, 62, 4 do
			for z = 256, 380, 4 do
				local from = Vector3.new(x, 0, z)
				if Rules.isOnField(from) and not Rules.isByLift(from) then
					for _, spot in Rules.SPOTS do
						local at = from
						for _, to in Rules.route(from, spot) do
							for _ = 1, 400 do
								local isThere
								at, isThere = Raid.walk(at, to, 1)
								t.ok(not Rules.isByLift(at) or (at - from).Magnitude < 1.5, `from {from}: by the lift at {at}`)
								if isThere then
									break
								end
							end
						end
						t.ok((at - spot.at).Magnitude < 0.1, `from {from} it never gets back`)
					end
				end
			end
		end
	end)

	t.test("two places are never too near one another, and there is one for each", function()
		for a, one in Rules.SPOTS do
			for b, other in Rules.SPOTS do
				t.ok(a == b or (one.at - other.at).Magnitude >= Raid.APART)
			end
		end
		t.eq(Rules.count(1), 2)
		for crew = 2, 8 do
			t.ok(Rules.count(crew) <= #Rules.SPOTS and Rules.count(crew) <= crew + 1)
		end
	end)

	t.test("left alone they come, stand at the legs and pry, and burn when it leaves", function()
		local s = setup(4)
		s.run(7)
		t.eq(#s.models(), 0, "not yet")
		s.run(45)
		t.eq(#s.models(), 4)
		for _, model in s.models() do
			t.eq(model:GetAttribute("Mode"), "Work")
		end
		s.pad.burn()
		t.eq(#s.models(), 0)
		s.pad.stop()
		s.world.run(10, 0.1)
		t.eq(s.world.services.Workspace:FindFirstChild("PadWalkers"), nil)
	end)

	for count = 1, 4 do
		t.test(`whoever only runs for the lift gets there alive, whenever they go, with {count} of them`, function()
			for leave = 6, 78, 9 do
				local s = setup(count)
				s.run(leave)
				local took = s.dash(1, 24)
				t.ok(took < 11, `{took} seconds`)
				local health = s.human().Health
				t.ok(health >= 100 - 2 * s.Raid.BLOW, `left at {leave}: {health}`)
				-- And there it is safe for as long as they like.
				s.run(8)
				t.eq(s.human().Health, health, `left at {leave}, at the button`)
			end
		end)
	end

	t.test("they do come for whoever is on the field, and hit whoever stands there", function()
		local s = setup(1)
		s.run(45)
		s.put(1, Vector3.new(-5, 3, 275))
		local least = math.huge
		s.run(8, function()
			for _, model in s.models() do
				least = math.min(least, ((s.at(model) - Vector3.new(-5, 0, 275)) * FLAT).Magnitude)
			end
		end)
		t.ok(least < s.Raid.REACH + 1, `never nearer than {least}`)
		t.ok(s.human().Health < 100)
		-- Off the field it lets them be, and goes back to work.
		s.put(1, Vector3.new(0, 3, 20))
		s.run(16)
		t.eq(s.models()[1]:GetAttribute("Mode"), "Work")
	end)

	t.test("shot down, none comes back", function()
		local s = setup(1)
		s.run(40)
		local model = s.models()[1]
		for _ = 1, s.Raid.hits(1) do
			s.shots[model](s.crew[1], ONE)
		end
		s.run(35)
		t.eq(#s.models(), 1, "the other one")
		t.ok(s.models()[1] ~= model)
	end)

	t.test("in the last seconds they go for nobody", function()
		local s = setup(2)
		s.run(LastNight.COUNT - s.Rules.CALM + 1.5)
		s.put(1, s.at(s.models()[1]) + Vector3.new(-3, 3, 0))
		s.run(15)
		t.eq(s.human().Health, 100)
	end)

	t.test("a whole last night: they come, the crew hears it once, and nothing is left of them", function()
		local s = setup(1)
		s.pad.stop()
		s.world.run(9, 0.1)
		local Night = s.world.load("src/server/LastNight")
		local room = s.world.new("Model", "CommandRoom")
		s.world.stubs["src/server/WaterRoom"] = { CONSOLE = CFrame.new(-60, 0, 20) }
		s.world.load("src/server/Crisis").build(room, s.round)
		local isAboard, result = false, nil
		Night.build(room, s.round, {
			launch = function() return true end,
			getSeated = function() return if isAboard then { s.crew[1] } else {} end,
			getPhase = function() return "Idle" end,
			getConsolePosition = function() return Vector3.new(0, 1000, 0) end,
			comeHome = function() return true end,
		})
		local said, last = 0, nil
		s.world.services.Workspace:SetAttribute("HuntSilo", "Shut") -- silo.spec.luau
		s.world.spawn(function()
			result = Night.run(function() return 1 end, nil, function() end)
		end)
		local most = 0
		for second = 1, 104 do
			s.world.run(1, 0.1)
			most = math.max(most, #s.models())
			local text = s.round:GetAttribute("HuntSay")
			if text ~= last and string.find(text, "walking out", 1, true) then
				said += 1
			end
			last = text
			if second == 50 then
				isAboard = true
				s.put(1, Vector3.new(0, 169, 340))
			end
		end
		t.eq(most, 2)
		t.eq(said, 1)
		t.eq(#s.models(), 0, "it burned")
		t.eq(s.round:GetAttribute("Missed"), false)
		s.world.services.Workspace:SetAttribute("HuntSkip", "Copy")
		s.world.run(14, 0.1)
		t.ok(result, "the night is over")
		t.eq(s.world.services.Workspace:FindFirstChild("PadWalkers"), nil)
	end)
end
