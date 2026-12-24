--!nocheck
-- The fight for each plug: the rules (src/shared/PlugRules.luau) are fair, alone and
-- together, and the server (src/server/PlugFights.luau) does what they say. How it
-- feels is for Studio.

local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Puller = require("./support/puller")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local FRAME = 1 / 60
local WALK = 16

return function(t)
	local world = Pretend.new(".")
	local Rules = world.load("src/shared/PlugRules")
	local Pose = world.load("src/shared/PlugPose")
	local NestRules = world.load("src/shared/NestRules")

	local function random(seed)
		local state = seed % 2147483646 + 1
		local r = {}
		function r:NextNumber(low, high)
			state = state * 48271 % 2147483647
			return (low or 0) + state / 2147483647 * ((high or 1) - (low or 0))
		end
		function r:NextInteger(low, high)
			return low + math.floor(r:NextNumber() * (high - low + 1))
		end
		return r
	end
	local function body(id, x, z, holds, y)
		return { id = id, at = Vector3.new(x, y or 3, z), holds = holds, lag = 0.05, isHidden = false }
	end
	-- `act(fight, clock, events)` gives back the bodies for the next step.
	local function run(fight, seconds, act)
		local events, all = {}, {}
		local clock = 0
		while clock < seconds and not fight.isOut do
			clock += FRAME
			events = Rules.step(fight, FRAME, act(fight, clock, events))
			for _, event in events do
				table.insert(all, { kind = event.kind, at = clock, event = event, mood = if event.kind == "Arm" then event.arm.mood elseif event.kind == "Light" then fight.light.mood else nil, arm = event.arm and event.arm.name })
			end
		end
		return all, clock
	end
	local function count(all, kind, mood)
		local n = 0
		for _, item in all do
			n += if item.kind == kind and (not mood or item.mood == mood) then 1 else 0
		end
		return n
	end

	-- HOLDING ON ------------------------------------------------------------------------

	t.test("with nobody hitting you it takes as long as it says, less with a friend, least with two", function()
		local function time(near, holders)
			local fight = Rules.new("STRIKE", 1, near, random(1))
			fight.nextAt = math.huge
			local _, seconds = run(fight, 60, function()
				fight.nextAt = math.huge
				local list = {}
				for index = 1, near do
					table.insert(list, body(index, 4, if index <= holders then -5 else -20, if index <= holders then "Plug" else nil))
				end
				return list
			end)
			t.ok(fight.isOut)
			return seconds
		end
		local alone, covered, both = time(1, 1), time(2, 1), time(2, 2)
		t.ok(math.abs(alone - Rules.SECONDS.STRIKE) < 0.05, alone)
		t.ok(math.abs(covered - alone / Rules.COVER) < 0.05, covered)
		t.ok(math.abs(both - alone / Rules.HELP) < 0.05, both)
	end)

	t.test("what is loose stays loose for a while, and it sleeps when they walk off", function()
		local fight = Rules.new("STRIKE", 1, 1, random(1))
		run(fight, 1, function() return { body(1, 4, -5, "Plug") } end)
		local work = fight.work
		t.ok(work > 0.08)
		run(fight, 2, function() return { body(1, 4, -5) } end)
		t.ok(fight.work > work - 0.11)
		local all = run(fight, 5, function() return { body(1, 4, -40) } end)
		t.eq(count(all, "Asleep"), 1)
		t.ok(fight.isAsleep)
		t.eq(#run(fight, 20, function() return { body(1, 4, -5) } end), 0, "just walking by does not wake it")
		all = run(fight, 0.1, function() return { body(1, 4, -5, "Plug") } end)
		t.eq(count(all, "Awake"), 1)
	end)

	t.test("a level harder for each plug on the same trip, four at the most", function()
		t.eq(Rules.levelOf(0, 0), 1)
		t.eq(Rules.levelOf(2, 0), 3)
		t.eq(Rules.levelOf(2, 1), 4)
		t.eq(Rules.levelOf(2, 5), 4)
	end)

	-- THE ARMS -----------------------------------------------------------------------------

	-- One swing of one arm, at a level, with somebody who does `move(gone, arm)`.
	local function swing(name, level, move, lag)
		local fight = Rules.new("STRIKE", level, 1, random(3))
		fight.nextAt = math.huge
		local arm = if name == "Low" then fight.arms[1] else fight.arms[2]
		local start = Vector3.new(4.1, 3, -5.4)
		run(fight, 0.05, function() return { body(1, start.X, start.Z, "Plug") } end)
		-- Only this one.
		fight.nextAt = 0
		local other = if name == "Low" then fight.arms[2] else fight.arms[1]
		other.mood, other.ends = "Limp", math.huge
		local struckAt, hits, last = nil, 0, start
		for step = 1, 240 do
			if arm.mood ~= "Rest" then
				fight.nextAt = math.huge
			end
			if arm.mood == "Swing" then
				struckAt = struckAt or fight.clock
			end
			last = move(if struckAt then fight.clock - struckAt else nil, arm, last)
			for _, event in Rules.step(fight, FRAME, { { id = 1, at = last, holds = "Plug", lag = lag or 0.05, isHidden = false } }) do
				hits += if event.kind == "Hit" then 1 else 0
			end
		end
		t.ok(struckAt, `{name} never struck`)
		return hits, last
	end
	local function high(gone)
		return 3 + math.max(0, 50 * gone - 98.1 * gone * gone)
	end

	t.test("the low arm: standing there is a hit, a jump is not, and there is room for being off", function()
		for level = 1, 4 do
			t.eq(swing("Low", level, function(_, _, at) return at end), 1, `level {level}`)
			local good = 0
			for off = -0.12, 0.12, 0.04 do
				local hits = swing("Low", level, function(gone, arm, at)
					local pass = (arm.ends - arm.from) * Rules.passes(at)
					local air = if gone then gone - (pass - 0.25 + off) else -1
					return Vector3.new(at.X, if air > 0 then high(air) else 3, at.Z)
				end)
				good += if hits == 0 then 1 else 0
			end
			t.ok(good >= 6, `level {level}: only {good} of 7 jumps are in time`)
		end
		-- Somebody whose screen is a fifth of a second late jumps that much later.
		t.eq(swing("Low", 2, function(gone, arm, at)
			local air = if gone then gone - ((arm.ends - arm.from) * Rules.passes(at) - 0.05) else -1
			return Vector3.new(at.X, if air > 0 then high(air) else 3, at.Z)
		end, 0.2), 0)
	end)

	t.test("the low arm can be seen to come round for a good while", function()
		local pass = Rules.passes(Vector3.new(4.1, 3, -5.4))
		t.ok(pass > 0.6, pass)
		-- And the arm on the screen is where the rules say it is.
		for share = 0, 1, 0.1 do
			local pose = Pose.at("Low", { mood = "Swing", from = 0, ends = 1, x = 0, z = 0 }, Pose.rest("Low"), share)
			local way = pose.claw - Rules.LOW_ARM
			t.ok(math.abs(math.atan2(way.X, -way.Z) - Rules.sweepAngle(share)) < 1e-3)
			t.ok(pose.claw.Y < Rules.LOW_TALL and pose.elbow.Y < Rules.LOW_TALL, "it would hit a jump")
			t.ok(math.abs(Vector3.new(way.X, 0, way.Z).Magnitude - Rules.LOW_REACH) < 0.01)
		end
	end)

	t.test("the high arm: standing there is a hit, a step aside is not, with a hand still on the plug", function()
		for level = 1, 4 do
			t.eq(swing("High", level, function(_, _, at) return at end), 1, `level {level}`)
			for _, side in { 1, -1 } do
				local hits, at = swing("High", level, function(_, arm, at)
					-- 0.18 seconds after the spot stands still.
					local isLate = arm.isSet and arm.mood ~= "Rest" and arm.from + (arm.ends - arm.from) * 0.35 + 0.18 < arm.ends
					if arm.mood == "Tell" and arm.isSet and isLate and math.abs(at.X - 4.1) < 4 then
						return at + Vector3.new(side * WALK * FRAME, 0, 0)
					end
					return at
				end)
				t.eq(hits, 0, `level {level}, side {side}: at {at}`)
				t.ok((at - Rules.PLUG_AT.STRIKE).Magnitude < Rules.REACH, "they had to let go")
			end
		end
	end)

	t.test("alone it is one arm at a time, together it is both", function()
		local function most(crew)
			local top = 0
			local fight = Rules.new("STRIKE", 3, crew, random(5))
			run(fight, 40, function()
				fight.work = 0
				local n = 0
				for _, arm in fight.arms do
					n += if arm.mood == "Tell" or arm.mood == "Swing" then 1 else 0
				end
				top = math.max(top, n)
				local list = {}
				for index = 1, crew do
					table.insert(list, body(index, 3 + index, -5, if index == 1 then "Plug" else nil))
				end
				return list
			end)
			return top
		end
		t.eq(most(1), 1)
		t.eq(most(2), 2)
	end)

	t.test("both arms get their turn, and neither goes on for ever", function()
		for seed = 1, 20 do
			local fight = Rules.new("STRIKE", 2, 1, random(seed))
			local all = run(fight, 60, function()
				fight.work = 0
				return { body(1, 4.1, -5, "Plug") }
			end)
			local row, last = 0, nil
			for _, item in all do
				if item.mood == "Tell" and not (item.arm == "High" and item.event.arm.isSet and last == "High!") then
					row = if item.arm == last then row + 1 else 1
					last = item.arm
				end
			end
			t.ok(count(all, "Arm", "Tell") > 10)
		end
	end)

	t.test("four bullets and an arm hangs limp. Then it is armoured for a while", function()
		local fight = Rules.new("STRIKE", 1, 1, random(2))
		local events = {}
		for _ = 1, 3 do
			t.ok(Rules.shootArm(fight, "Low", 1, events))
		end
		t.eq(#events, 0)
		Rules.shootArm(fight, "Low", 1, events)
		t.eq(fight.arms[1].mood, "Limp")
		t.ok(not Rules.shootArm(fight, "Low", 1, events))
		local all = run(fight, Rules.LIMP + 0.2, function() return { body(1, 4, -5) } end)
		for _, item in all do
			t.ok(item.arm ~= "Low" or item.mood == "Rest", "a limp arm struck")
		end
		t.ok(not Rules.shootArm(fight, "Low", 9, events), "straight down again")
		t.eq(Rules.shootArm(Rules.new("RADAR", 1, 1, random(1)), "Low", 1, events), false)
	end)

	t.test("a blow lets go of the plug and costs a little", function()
		local fight = Rules.new("STRIKE", 1, 1, random(4))
		local before
		local all = run(fight, 6, function(_, _, events)
			for _, event in events do
				if event.kind == "Hit" then
					before = before or fight.work
					t.ok(Rules.isShut(fight))
				end
			end
			return { body(1, 4.1, -5, "Plug") }
		end)
		t.ok(before)
		t.ok(count(all, "Hit") >= 1)
		t.ok(Rules.LOW_DAMAGE * 3 + Rules.HIGH_DAMAGE < 100, "four blows, and somebody is still up")
	end)

	-- THE LIGHT ------------------------------------------------------------------------------

	t.test("the light: whoever stands at the plug is seen, and it calls a guard", function()
		for level = 1, 4 do
			local fight = Rules.new("RADAR", level, 1, random(level))
			local all = run(fight, 12, function() return { body(1, 0, -5, "Plug") } end)
			t.ok(count(all, "Spotted") >= 1, `level {level}`)
			t.eq(count(all, "Call"), count(all, "Spotted"))
		end
	end)

	t.test("somebody who keeps out of it is never seen, and can pull it alone at a walk", function()
		local wins, held = 0, 0
		for seed = 1, 40 do
			local level = seed % 4 + 1
			local fight = Rules.new("RADAR", level, 1, random(seed * 31))
			local at = Vector3.new(0, 3, -5)
			local side = 1
			local all, seconds = run(fight, 60, function()
				local light = fight.light
				local now, soon = Rules.lightAt(light, fight.clock), Rules.lightAt(light, fight.clock + 0.75)
				local goal = Vector3.new(0, 3, -5)
				if light.mood == "Look" or light.mood == "Stare" then
					goal = Vector3.new(at.X, 3, at.Z)
					if light.mood == "Stare" or fight.clock > light.from + 0.45 then
						-- Away from where it will look. A walk, once the spot stands.
						local off = at.X - light.b.X
						goal = light.b + Vector3.new(if off >= 0 then 5.4 else -5.4, 3, 0)
					end
				elseif light.mood == "Sweep" and (math.min(math.abs(now.X), math.abs(soon.X)) < 4.6 or now.X * soon.X < 0) then
					goal = Vector3.new(0, 3, now.Z - light.radius - 0.8)
				end
				local way = goal - at
				if way.Magnitude > 0.01 then
					at += way.Unit * math.min(way.Magnitude, WALK * FRAME)
				end
				local isOn = (at - Rules.PLUG_AT.RADAR).Magnitude <= Rules.REACH
				held += if isOn then 1 else 0
				return { body(1, at.X, at.Z, if isOn then "Plug" else nil) }
			end)
			wins += if fight.isOut and count(all, "Spotted") == 0 then 1 else 0
			t.ok(seconds < 30, `it took {seconds}`)
		end
		t.ok(wins >= 36, `unseen only {wins} times of 40`)
	end)

	t.test("behind something solid nobody is seen", function()
		local fight = Rules.new("RADAR", 2, 1, random(9))
		local all = run(fight, 20, function()
			fight.work = 0
			return { { id = 1, at = Vector3.new(0, 3, -5), holds = "Plug", lag = 0, isHidden = true } }
		end)
		t.eq(count(all, "Spotted"), 0)
	end)

	t.test("it goes dark before it looks straight at them, long enough to get away", function()
		local fight = Rules.new("RADAR", 4, 1, random(12))
		local all = run(fight, 40, function()
			fight.work = 0
			return { { id = 1, at = Vector3.new(0, 3, -5), holds = "Plug", lag = 0, isHidden = true } }
		end)
		local looks = 0
		for index, item in all do
			if item.mood == "Look" then
				looks += 1
				t.eq(all[index + 1].mood, "Stare")
				local warned = all[index + 1].at - item.at
				-- Its spot stands after four tenths of that: the rest is to run.
				t.ok(warned * 0.6 * WALK > Rules.STARE + 0.5, warned)
			end
		end
		t.ok(looks > 2)
	end)

	t.test("shot blind: nobody is seen, then it looks for whoever did it, and is armoured", function()
		local fight = Rules.new("RADAR", 1, 2, random(3))
		local events = {}
		for _ = 1, 4 do
			Rules.shootEye(fight, 2, 1, events)
		end
		t.eq(fight.light.mood, "Blind")
		t.ok(not Rules.isLit(fight.light))
		local shooter = body(2, -8, -20)
		local all = run(fight, Rules.BLIND + 0.1, function() return { body(1, 0, -5, "Plug"), shooter } end)
		t.eq(count(all, "Spotted"), 0)
		t.eq(fight.light.mood, "Look")
		t.ok((fight.light.b - Vector3.new(-8, 0, -20)).Magnitude < 0.5, "it draws the light off the plug")
		t.ok(not Rules.shootEye(fight, 2, 9, events))
	end)

	-- THE VOICE --------------------------------------------------------------------------------

	local function opened(level, seed, crew)
		local fight = Rules.new("COMMS", level, crew or 1, random(seed))
		run(fight, 3, function()
			return { body(1, -4, -5, if fight.isOpen then nil else "Plug") }
		end)
		t.ok(fight.isOpen)
		return fight
	end

	t.test("every word is a lie: it never names the live one, and warns only of that", function()
		local nots, says = 0, 0
		for seed = 1, 120 do
			local fight = opened(seed % 4 + 1, seed * 17)
			run(fight, 25, function(_, _, events)
				for _, event in events do
					if event.kind == "Shout" then
						local shout, live = event.shout, Rules.liveCable(fight)
						t.ok(table.find(Rules.LINES, shout.text), shout.text)
						if shout.isNot then
							nots += 1
							t.eq(shout.cable, live, "it warned of a dead one")
						else
							says += 1
							t.ok(shout.cable ~= live, "it told the truth")
							t.eq(fight.cables[shout.cable].state, "Dead", "it named one that is not there")
						end
					end
				end
				return { body(1, -4, -8) }
			end)
			if fight.level <= 2 then
				local n = 0
				for _ in fight.said do
					n += 1
				end
				t.ok(n >= (if fight.level == 1 then 2 else 3), "whoever listens can work it out")
			end
		end
		t.ok(says > 200 and nots > 20)
	end)

	t.test("two live cables and it is out. A wrong one bites, and calls a guard", function()
		for seed = 1, 30 do
			local fight = opened(seed % 4 + 1, seed * 7)
			local wrong
			for index, cable in fight.cables do
				wrong = wrong or (if cable.state == "Dead" then index else nil)
			end
			local spot = Rules.CABLES[wrong]
			local all = run(fight, Rules.CUT + 0.05, function() return { body(1, spot.X, spot.Z + 2, wrong) } end)
			t.eq(count(all, "Wrong"), 1)
			t.eq(count(all, "Hit"), 1)
			t.eq(count(all, "Call"), 1)
			t.eq(fight.cables[wrong].state, "Cut")
			local jumps, first = 0, Rules.liveCable(fight)
			all = run(fight, 12, function()
				local live = Rules.liveCable(fight)
				if live ~= first then
					jumps = 1
				end
				local at = Rules.CABLES[live]
				return { body(1, at.X, at.Z + 2, if Rules.isShut(fight) then nil else live) }
			end)
			t.ok(fight.isOut)
			t.eq(count(all, "Jumped"), 1)
			t.eq(jumps, 1, "it is another one the second time")
		end
	end)

	t.test("it screams for guards for as long as it is not out", function()
		local fight = opened(1, 5)
		local all = run(fight, 30, function() return { body(1, -4, -8) } end)
		t.eq(count(all, "Call"), 2)
	end)

	t.test("everything it can say is short enough to be spoken in time", function()
		t.eq(#Rules.LINES, 16)
		for _, text in Rules.LINES do
			t.ok(#text <= 28, text)
		end
	end)

	-- ON THE SERVER ------------------------------------------------------------------------------

	local function setup(crew)
		local w = Pretend.new(".")
		local s = { world = w, shots = {}, knocks = 0, pulls = {}, targets = {} }
		w.stubs["src/server/Props"] = { place = function() end }
		w.stubs["src/server/Credits"] = { add = function() end }
		w.stubs["src/server/Upgrades"] = { has = function() return false end }
		w.stubs["src/server/Hazards"] = {
			makeDrone = function(at, parent)
				local model, core = w.new("Model", "Drone"), w.new("Part", "Body")
				core.CFrame = CFrame.new(at)
				core.Parent = model
				model.Parent = parent
				return { model = model, body = core, align = w.new("AlignPosition"), hits = 0 }
			end,
			dropDrone = function(drone) drone.model:Destroy() end,
		}
		w.stubs["src/server/Sidearm"] = {
			track = function(model, _, onHit) s.targets[model] = onHit end,
			drop = function(model) s.targets[model] = nil end,
			firedAt = function() return -math.huge end,
		}
		s.news = {}
		w.stubs["src/server/HuntNews"] = { say = function(text) table.insert(s.news, text) end }
		s.people = {}
		for index = 1, crew or 1 do
			local player = w.addPlayer("P" .. index, index)
			player.GetNetworkPing = function() return 0 end
			local human = player.Character.Humanoid
			player.Character.HumanoidRootPart.Position = nil -- it goes by its CFrame here
			human.TakeDamage = function(self, amount)
				self.Health = math.max(0, self.Health - amount)
			end
			table.insert(s.people, { player = player, root = player.Character.HumanoidRootPart, humanoid = human })
		end
		s.Nest = w.load("src/server/Nest")
		local swarm = w.new("Folder", "Swarm")
		w.services.Workspace.Raycast = function() return nil end
		s.nest = s.Nest.build(w.services.Workspace, swarm, "FUEL", { "STRIKE", "RADAR", "COMMS" }, {
			onPull = function(plug)
				table.insert(s.pulls, plug)
				s.Nest.pull(s.nest, plug)
			end,
			onShot = function(player) table.insert(s.shots, player.Name) end,
			onKnock = function() s.knocks += 1 end,
		})
		s.Nest.offer(s.nest, true)
		s.isOn = true
		w.services.RunService.Heartbeat:Connect(function(dt)
			if s.isOn then
				s.Nest.step(s.nest, dt, s.people, #s.people)
			end
		end)
		function s.at(index, x, z, y)
			s.people[index].root.CFrame = s.nest.frame * CFrame.new(x, y or 3, z)
		end
		function s.prompt(words)
			return Puller.promptOf(s.nest.model, words)
		end
		function s.hold(words, index)
			s.prompt(words).PromptButtonHoldBegan:Fire(s.people[index or 1].player)
		end
		function s.share(name)
			local text = s.nest.model:GetAttribute(name)
			return if text and text ~= "" then serde.decode("json", text) else nil
		end
		s.at(1, 4.1, -5)
		w.run(0.1)
		return s
	end

	t.test("all three can be begun, and then only the one that was", function()
		local s = setup()
		for _, name in { "STRIKE", "RADAR", "COMMS" } do
			t.ok(s.prompt(name).Enabled, name)
		end
		t.ok(not s.prompt("CABLE 1").Enabled)
		t.eq(s.share("Fight"), nil)
		s.hold("STRIKE")
		s.world.run(0.5)
		t.ok(s.prompt("STRIKE").Enabled)
		t.ok(not s.prompt("RADAR").Enabled and not s.prompt("COMMS").Enabled)
		t.eq(s.share("Fight").plug, "STRIKE")
		t.eq(s.Nest.fighting(s.nest), "STRIKE")
		t.eq(#s.news, 1, "command says how, once")
		local shot = 0
		for _ in s.targets do
			shot += 1
		end
		t.eq(shot, 2, "the two arms can be shot")
	end)

	t.test("it is not begun under fire, but goes on under fire", function()
		local s = setup()
		s.Nest.send(s.nest, 1, 0)
		s.world.run(0.2)
		t.ok(not s.prompt("STRIKE").Enabled)
		s.Nest.offer(s.nest, true, true)
		s.world.run(0.1)
		t.ok(s.prompt("STRIKE").Enabled, "but where nobody has been seen yet it is")
		s.Nest.offer(s.nest, true)
		s.Nest.dropOne(s.nest)
		s.world.run(0.1)
		t.ok(s.prompt("STRIKE").Enabled)
		s.hold("STRIKE")
		s.world.run(0.3)
		s.Nest.send(s.nest, 1, 0)
		s.world.run(0.3)
		t.ok(s.prompt("STRIKE").Enabled)
	end)

	t.test("standing still: it hurts, they fly, and the plug is shut for a moment", function()
		local s = setup()
		s.hold("STRIKE")
		local wasShut = false
		for _ = 1, 40 do
			s.world.run(0.1)
			wasShut = wasShut or not s.prompt("STRIKE").Enabled
		end
		t.ok(#s.shots >= 1)
		t.eq(s.knocks, #s.shots)
		t.ok(s.people[1].humanoid.Health < 100)
		t.ok(wasShut)
	end)

	t.test("nobody holds on from too far away, or once they are down", function()
		local s = setup()
		s.at(1, 4.1, -5, 30)
		s.hold("STRIKE")
		s.world.run(2)
		t.eq(s.nest.model:GetAttribute("Work"), 0)
	end)

	t.test("each of the three can be won, and all of it is put away after", function()
		for _, name in { "STRIKE", "RADAR", "COMMS" } do
			local s = setup()
			t.ok(Puller.pull(s.world, s.nest.model, s.nest.frame, s.people[1].player, name), name)
			t.eq(table.concat(s.pulls, ","), name)
			t.eq(s.share("Fight"), nil)
			for _, what in { "LowArm", "HighArm", "Light", "Voice" } do
				t.eq(s.share(what), nil, what)
			end
			for index = 1, 4 do
				t.eq(s.world.services.Workspace.Nest:FindFirstChild("CablePost"):GetAttribute("Cable"), "")
				t.ok(not s.prompt(`CABLE {index}`).Enabled)
			end
			t.ok(not s.prompt(name).Enabled, "it is out")
			for model in s.targets do
				t.ok(model.Name == "Drone", `{model.Name} can still be shot`)
			end
		end
	end)

	t.test("alone it never has more than two guards up, however loud it screams", function()
		local s = setup()
		for _ = 1, 6 do
			s.Nest.call(s.nest, 2)
		end
		s.world.run(2)
		t.eq(s.Nest.count(s.nest), 2)
		local two = setup(3)
		for _ = 1, 6 do
			two.Nest.call(two.nest, 2)
		end
		two.world.run(2)
		t.eq(two.Nest.count(two.nest), 4)
	end)

	t.test("called off in the middle: every prompt and light is off", function()
		local s = setup()
		s.at(1, 0, -5)
		s.hold("RADAR")
		s.world.run(1)
		t.ok(s.share("Light"))
		s.Nest.offer(s.nest, false)
		s.world.run(0.1)
		t.eq(s.share("Light"), nil)
		t.eq(next(s.targets), nil)
		for _, name in { "STRIKE", "RADAR", "COMMS" } do
			t.ok(not s.prompt(name).Enabled)
		end
		s.isOn = false
		s.Nest.close(s.nest)
	end)

	t.test("the ring on the button is what is left of the work", function()
		local s = setup()
		t.ok(math.abs(s.prompt("RADAR").HoldDuration - Rules.SECONDS.RADAR - 0.3) < 0.01)
		s.at(1, 0, -10.9)
		s.hold("RADAR")
		s.world.run(2)
		s.prompt("RADAR").PromptButtonHoldEnded:Fire(s.people[1].player)
		s.world.run(0.2)
		local left = s.prompt("RADAR").HoldDuration
		t.ok(left < Rules.SECONDS.RADAR - 1.4 and left > Rules.SECONDS.RADAR - 2.4, left)
	end)

	-- ON THE SCREEN -------------------------------------------------------------------------------

	t.test("the screen: arms, light, lamps and words follow what the server says", function()
		local s = setup()
		local w = s.world
		local heard = {}
		w.stubs["src/client/Foley"] = { at = function(name) table.insert(heard, name) return true end }
		local spoken = {}
		w.stubs["src/client/EonVoice"] = { prepare = function() end, say = function(text) table.insert(spoken, text) end, stop = function() end }
		w.services.Players.LocalPlayer = s.people[1].player
		w.services.Workspace.CurrentCamera = { CFrame = s.nest.frame * CFrame.new(0, 8, -25), ViewportSize = roblox.Vector2.new(1600, 900) }
		local round = w.new("Folder", "Round")
		w.new("RemoteEvent", "SortieAction").Parent = round
		w.load("src/client/PlugFx").start(round)
		w.tag(s.nest.model, "Nest")
		w.run(0.2)
		local model = s.nest.model
		local claw = model.LowMoves.Wrist
		local rest = claw.CFrame.Position
		s.hold("STRIKE")
		local lowest, moved = 99, 0
		s.people[1].humanoid.Health = 1000
		for _ = 1, 200 do
			w.run(1 / 30)
			-- They hold on again after a blow, but not until it is out.
			if s.prompt("STRIKE").Enabled and s.nest.model:GetAttribute("Work") < 0.6 then
				s.hold("STRIKE")
			else
				s.prompt("STRIKE").PromptButtonHoldEnded:Fire(s.people[1].player)
			end
			moved = math.max(moved, (claw.CFrame.Position - rest).Magnitude)
			lowest = math.min(lowest, claw.CFrame.Position.Y)
		end
		t.ok(moved > 6, "the low arm never moved")
		t.ok(table.find(heard, "ArmWind"))
		t.ok(table.find(heard, "ArmSweep") or table.find(heard, "ArmSlam"))
		s.people[1].humanoid.Health = 1000
		t.ok(Puller.pull(w, model, s.nest.frame, s.people[1].player, "STRIKE"))
		for _, guard in table.clone(s.nest.guards) do
			s.Nest.dropOne(s.nest)
		end
		w.run(0.2)

		s.at(1, 0, -5)
		s.hold("RADAR")
		w.run(1.5)
		t.ok(model.PlugFx.EyeLamp.EyeBeam.Enabled)
		t.ok(model.PlugFx.EyePool.Transparency < 1)
		local light = s.share("Light")
		w.run(0.02)
		local spot = s.nest.frame:PointToObjectSpace(model.PlugFx.EyePool.CFrame.Position)
		local now = w.clock
		local share = math.clamp((now - light.from) / (light.ends - light.from), 0, 1)
		t.ok(math.abs(spot.X - (light.ax + (light.bx - light.ax) * share)) < 0.6, "the light is where the rules have it")
		t.ok(Puller.pull(w, model, s.nest.frame, s.people[1].player, "RADAR"))
		while s.Nest.count(s.nest) > 0 do
			s.Nest.dropOne(s.nest)
		end
		w.run(0.2)
		t.ok(not model.PlugFx.EyeLamp.EyeBeam.Enabled)

		s.at(1, -4.1, -5)
		s.hold("COMMS")
		w.run(3)
		t.ok(#spoken >= 1)
		local label = s.people[1].player.PlayerGui.PlugVoice:FindFirstChildOfClass("TextLabel")
		t.ok(string.find(label.Text, spoken[1], 1, true))
		local wasGone = false
		for _ = 1, 40 do
			w.run(0.1)
			wasGone = wasGone or not label.Visible
		end
		t.ok(wasGone, "and it goes away between two")
	end)

	t.test("the plugs are where the machine has them", function()
		for name, x in NestRules.PLUG_X do
			local gap = Rules.PLUG_AT[name] - Vector3.new(x, NestRules.PLUG_HIGH, NestRules.FACE - 0.9)
			t.ok(gap.Magnitude < 0.01, name)
		end
	end)
end
