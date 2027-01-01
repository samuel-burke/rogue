--!nocheck
-- EON's three plugs: where they are hidden (src/shared/PlugHide.luau), the seven ways to
-- get one out (src/shared/PlugWays.luau), and the server that does what they say
-- (src/server/PlugBoxes.luau). How it feels is for Studio.

local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Puller = require("./support/puller")
local PropsLook = require("./support/props")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local FRAME = 1 / 60
local PLUGS = { "STRIKE", "RADAR", "COMMS" }

return function(t)
	local world = Pretend.new(".")
	local Hide = world.load("src/shared/PlugHide")
	local Ways = world.load("src/shared/PlugWays")
	local Names = world.load("src/shared/PlugNames")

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
	local function body(id, x, z, y)
		return { id = id, at = Vector3.new(x, y or 3, z), lag = 0.05, isHidden = false }
	end
	local function count(events, kind)
		local n = 0
		for _, event in events do
			n += if event.kind == kind then 1 else 0
		end
		return n
	end
	-- `see` gives who stands where, each frame, and may press or shoot.
	local function run(fight, seconds, see, guards, car)
		local all = {}
		local ends = fight.clock + seconds
		while fight.clock < ends and not fight.isFree do
			for _, event in Ways.step(fight, FRAME, { bodies = see and see(all) or {}, guards = guards or 0, car = car and car() }) do
				table.insert(all, event)
			end
		end
		return all
	end

	-- WHERE THEY ARE -------------------------------------------------------------------------------

	t.test("three plugs among traps, well apart, and elsewhere each time", function()
		local seen = {}
		for seed = 1, 40 do
			local hide = Hide.draw(PLUGS, Hide.YARD, 1, random(seed * 77), "Cables")
			t.eq(#hide.boxes, 6)
			t.eq(#Hide.real(hide), 3)
			for a, one in hide.boxes do
				for b = a + 1, #hide.boxes do
					local x, z = one.spot.x - hide.boxes[b].spot.x, one.spot.z - hide.boxes[b].spot.z
					t.ok(math.sqrt(x * x + z * z) >= Hide.YARD.gap * 0.6)
				end
			end
			local key = ""
			for _, index in Hide.real(hide) do
				key ..= `{hide.boxes[index].spot.x},{hide.boxes[index].spot.z};`
			end
			seen[key] = true
		end
		local kinds = 0
		for _ in seen do
			kinds += 1
		end
		t.ok(kinds >= 38, kinds)
	end)

	t.test("no trail and no way comes twice before all have been", function()
		local bag, r = Hide.newBag(), random(5)
		local site = { hasCar = true, hasSky = true, isQuiet = false }
		for _ = 1, 3 do
			local trails, ways = {}, {}
			for _ = 1, #Hide.TRAILS do
				trails[Hide.takeTrail(bag, Hide.YARD, r)] = true
			end
			for _ = 1, #Ways.ALL do
				ways[Hide.takeWay(bag, Ways.ALL, r, function(way) return Ways.fits(way, 16, site) end)] = true
			end
			for _, name in Hide.TRAILS do
				t.ok(trails[name], name)
			end
			for _, name in Ways.ALL do
				t.ok(ways[name], name)
			end
		end
	end)

	t.test("where nobody may fire a shot, none is asked for", function()
		local bag, r = Hide.newBag(), random(9)
		local quiet = table.clone(Hide.YARD)
		quiet.isQuiet = true
		for _ = 1, 30 do
			t.ok(Hide.takeTrail(bag, quiet, r) ~= "Blackout")
			local way = Hide.takeWay(bag, Ways.ALL, r, function(name) return Ways.fits(name, 16, quiet) end)
			t.ok(Ways.NEEDS[way].isQuiet and way ~= "Shutters" and way ~= "Bolts", way)
		end
	end)

	t.test("the first two levels tell no lies on the trail, and later ones do", function()
		for _, trail in { "Cables", "Courier" } do
			for level = 1, 5 do
				local hide = Hide.draw(PLUGS, Hide.YARD, level, random(level * 13), trail)
				local lies, all = 0, 0
				while hide.clock < Hide.PLAIN_AFTER - 1 do
					for _, event in Hide.step(hide, 0.1) do
						if event.box then
							all += 1
							lies += if hide.boxes[event.box].plug then 0 else 1
							if event.kind == "Pulse" then
								t.eq(event.isBack, hide.boxes[event.box].plug == nil, "a false pulse runs the other way")
							end
						end
					end
				end
				t.ok(all >= 5, all)
				t.ok(if level < 3 then lies == 0 else lies >= 1, `{trail} {level}: {lies}`)
			end
		end
	end)

	t.test("with the fuse shot only the real ones stay lit", function()
		local hide = Hide.draw(PLUGS, Hide.YARD, 1, random(3), "Blackout")
		Hide.step(hide, 1)
		t.ok(Hide.shootFuse(hide))
		t.ok(not Hide.shootFuse(hide), "it has to be whole again first")
		Hide.step(hide, 0.1)
		for index, box in hide.boxes do
			t.eq(Hide.lamp(hide, index), box.plug or "Off")
		end
		Hide.step(hide, 20)
		t.ok(Hide.shootFuse(hide))
	end)

	t.test("whoever looks for long is shown", function()
		local hide = Hide.draw(PLUGS, Hide.YARD, 5, random(3), "Courier")
		local plain = 0
		for _ = 1, 300 do
			plain += count(Hide.step(hide, 0.1), "Plain")
		end
		t.eq(plain, 1)
		t.ok(hide.isPlain)
	end)

	t.test("a trap dies, and once a plug is out the others are elsewhere", function()
		local hide = Hide.draw(PLUGS, Hide.YARD, 1, random(8), "Cables")
		local trap
		for index, box in hide.boxes do
			trap = if box.plug then trap else index
		end
		t.eq(Hide.open(hide, trap), nil)
		t.eq(Hide.lamp(hide, trap), "Off")
		local first = Hide.real(hide)[1]
		local plug = Hide.open(hide, first)
		t.ok(plug)
		hide.boxes[first].isShut = false
		local left = {}
		for _, name in PLUGS do
			if name ~= plug then
				table.insert(left, name)
			end
		end
		Hide.move(hide, left, 2)
		t.eq(#Hide.real(hide), 2)
		t.ok(not hide.boxes[trap].isDead)
	end)

	t.test("the last ones do not run out of boxes", function()
		for seed = 1, 20 do
			local hide = Hide.draw(PLUGS, Hide.YARD, 1, random(seed), "Cables")
			local left = table.clone(PLUGS)
			while #left > 0 do
				t.ok(#Hide.real(hide) >= 1)
				local index = Hide.real(hide)[1]
				table.remove(left, table.find(left, hide.boxes[index].plug))
				hide.boxes[index].isShut = false
				Hide.move(hide, left, 3)
			end
		end
	end)

	t.test("quick crews get it harder, and slow ones easier again", function()
		local bag = Hide.newBag()
		for _ = 1, 4 do
			Hide.judge(bag, 12, 0)
		end
		t.eq(Hide.levelOf(0, 0, bag.form), 3)
		for _ = 1, 4 do
			Hide.judge(bag, 60, 80)
		end
		t.eq(Hide.levelOf(0, 0, bag.form), 1)
		t.eq(Hide.levelOf(2, 9, 2), Hide.LEVELS)
	end)

	-- THE SEVEN WAYS ----------------------------------------------------------------------------------

	local function new(way, level, crew, seed)
		return Ways.new(way, level or 1, crew or 1, 16, random(seed or 4))
	end
	local people = { body(1, 0, -6) }

	t.test("nothing is held down, and nobody is stuck: every lock gives up in the end", function()
		for _, way in Ways.ALL do
			for level = 1, 5 do
				local fight = new(way, level)
				t.ok(Ways.NEEDS[way], way)
				run(fight, Ways.BURNS_OUT_IDLE + 5)
				t.ok(fight.isFree, way)
			end
		end
	end)

	t.test("bolts: in the order they lit up, and the wrong one shuts them all", function()
		for level = 1, 5 do
			local fight = new("Bolts", level)
			local function shootAll(wrong)
				while fight.phase ~= "Shoot" do
					run(fight, FRAME)
				end
				local order = table.clone(fight.order)
				local events = {}
				if wrong then
					t.ok(Ways.shoot(fight, `Bolt{order[2]}`, 1, people, events))
					return events
				end
				for _, index in order do
					t.ok(Ways.shoot(fight, `Bolt{index}`, 1, people, events))
				end
				return events
			end
			t.ok(not Ways.shoot(fight, "Bolt1", 1, people, {}), "not before they have been shown")
			t.eq(count(shootAll(true), "Hit"), 1)
			t.eq(fight.got, 0)
			for _ = 1, fight.need do
				shootAll()
			end
			t.ok(fight.isFree, level)
		end
	end)

	t.test("tow: the hook to the car, and only a hard pull counts", function()
		local fight = new("Tow", 1)
		local car = { at = Vector3.new(0, 2, -20), speed = Vector3.zero }
		local see = function() return { body(1, 0, car.at.Z + 6) } end
		t.ok(Ways.press(fight, 1, "Hook", {}))
		t.ok(not Ways.isOn(fight, "Hook"))
		run(fight, 0.1, see, 0, function() return car end)
		t.ok(fight.isHooked)
		local function pull(speed)
			car.at, car.speed = Vector3.new(0, 2, -20), Vector3.zero
			run(fight, 0.5, see, 0, function() return car end)
			car.at, car.speed = Vector3.new(0, 2, -fight.rope), Vector3.new(0, 0, -speed)
			run(fight, 0.1, see, 0, function() return car end)
		end
		pull(Ways.YANK[1] - 5)
		t.ok(not fight.isFree)
		pull(Ways.YANK[1] + 5)
		t.ok(fight.isFree)
	end)

	t.test("crossfire: only a shot of theirs that goes on into the door", function()
		local fight = new("Crossfire", 1)
		t.ok(count(run(fight, 2, function() return people end), "Call") >= 1, "it sends one to do it")
		t.ok(not Ways.guardShot(fight, Vector3.new(0, 14, -30), Vector3.new(12, 2, -6), {}))
		t.ok(not Ways.guardShot(fight, Vector3.new(0, 14, 30), Vector3.new(0, 2, 6), {}), "from behind")
		t.ok(not Ways.shoot(fight, "Door", 1, people, {}))
		t.ok(Ways.guardShot(fight, Vector3.new(0, 14, -30), Vector3.new(0, 3, -6), {}))
		t.ok(fight.isFree)
	end)

	t.test("the liar: it never tells anybody to cut the live one", function()
		local spoken = {}
		for _, text in Ways.SPOKEN do
			spoken[text] = true
		end
		local words = { "one", "two", "three", "four", "five" }
		for level = 1, 5 do
			local fight = new("Liar", level, 2, level * 3)
			for _, event in run(fight, 60) do
				if event.kind == "Voice" then
					t.ok(spoken[event.text], event.text)
					local isLive = string.find(event.text, words[Ways.liveCable(fight)], 1, true) ~= nil
					t.eq(isLive, string.find(event.text, "Not", 1, true) ~= nil, event.text)
				end
			end
		end
		local fight = new("Liar", 1)
		local dead = table.find(fight.cables, "Dead")
		local events = {}
		Ways.press(fight, 1, `Cable{dead}`, events)
		t.eq(count(events, "Hit"), 1)
		for _ = 1, 5 do
			run(fight, 3)
			if not fight.isFree then
				Ways.press(fight, 1, `Cable{Ways.liveCable(fight)}`, {})
			end
		end
		t.ok(fight.isFree)
	end)

	t.test("arms: folded up they are steel, and both have to hang at once", function()
		for level = 1, 5 do
			local fight = new("Arms", level)
			t.ok(not Ways.shoot(fight, "Low", 5, people, {}))
			local events = run(fight, 60, function()
				for _, arm in fight.arms do
					if arm.mood == "Tell" then
						Ways.shoot(fight, arm.name, 0.2, people, {})
					end
				end
				return people
			end)
			t.ok(fight.isFree and fight.clock < 60, level)
			t.ok(level > 1 or count(events, "Hit") <= 3)
		end
	end)

	t.test("arms: a jump clears the low one and a step the high one", function()
		local fight = new("Arms", 1)
		local events = run(fight, 30, function()
			for _, arm in fight.arms do
				if arm.name == "Low" and arm.mood == "Swing" then
					return { body(1, 0, -6, 6) }
				elseif arm.name == "High" and arm.isSet and arm.mood ~= "Rest" then
					return { body(1, 0, -10.5) }
				end
			end
			return people
		end)
		t.eq(count(events, "Hit"), 0)
		t.ok(count(run(new("Arms", 1), 30, function() return people end), "Hit") >= 4, "and whoever stands still is hit")
	end)

	t.test("light: every switch unseen, and whoever is seen loses the last one", function()
		for level = 1, 5 do
			local fight = new("Light", level)
			for index = 1, fight.need do
				t.ok(Ways.press(fight, 1, `Switch{index}`, {}))
				if index < fight.need then
					t.ok(not Ways.isOn(fight, `Switch{index + 1}`), "no power until it has looked")
					for _ = 1, 20 do
						if not Ways.isOn(fight, `Switch{index + 1}`) then
							run(fight, 1, function() return { body(1, 0, 20) } end)
						end
					end
				end
			end
			t.ok(fight.isFree)
		end
		local fight = new("Light", 1)
		Ways.press(fight, 1, "Switch1", {})
		local events = run(fight, 6, function()
			local at = Ways.lightAt(fight.light, fight.clock)
			return { body(1, at.X, at.Z) }
		end)
		t.ok(count(events, "Call") >= 1)
		t.eq(fight.pressed[1], nil, "it has popped out again")
		local hidden = new("Light", 1)
		t.eq(count(run(hidden, 20, function()
			local at = Ways.lightAt(hidden.light, hidden.clock)
			return { { id = 1, at = Vector3.new(at.X, 3, at.Z), lag = 0, isHidden = true } }
		end), "Call"), 0, "nobody is seen behind a wall")
	end)

	t.test("battery: a full one opens it, a flat one bites", function()
		for level = 1, 5 do
			local fight = new("Battery", level)
			local hits = 0
			for _, wants in { false, true } do
				for index, one in fight.batteries do
					if one.isFull == wants and not fight.isFree and (wants or hits == 0) then
						t.ok(Ways.press(fight, 1, `Battery{index}`, {}))
						t.ok(not Ways.isOn(fight, "Battery1") and not Ways.isOn(fight, "Battery2"), "one at a time")
						hits += count(run(fight, if wants then 3 else 0.1, function() return { body(1, 0, -4) } end), "Hit")
					end
				end
			end
			t.eq(hits, 1)
			t.ok(fight.isFree, level)
		end
	end)

	-- ON THE SERVER ------------------------------------------------------------------------------

	local function setup(crew)
		local w = Pretend.new(".")
		local s = { world = w, shots = {}, knocks = 0, pulls = {}, targets = {} }
		PropsLook.use(w)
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
			w.new("Part", "UpperTorso").Parent = player.Character
			player.Character.HumanoidRootPart.Position = nil -- it goes by its CFrame here
			human.TakeDamage = function(self, amount)
				self.Health = math.max(0, self.Health - amount)
			end
			table.insert(s.people, { player = player, root = player.Character.HumanoidRootPart, humanoid = human })
		end
		Puller.watch(w)
		s.Nest = w.load("src/server/Nest")
		local swarm = w.new("Folder", "Swarm")
		-- No walls, but there is ground.
		w.services.Workspace.Raycast = function(_, from, way)
			local isDown = way.Y < 0 and math.abs(way.X) + math.abs(way.Z) < 0.01
			return if isDown and s.nest then { Position = Vector3.new(from.X, s.nest.frame.Position.Y, from.Z) } else nil
		end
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
		s.boxes = function() return Puller.boxes(w) end
		-- In front of the box, with nothing in its lock yet, and it is opened.
		function s.open(plug, way)
			w.services.Workspace:SetAttribute("PlugWay", way)
			local index = Puller.find(w, plug)
			local stand = s.boxes().stands[index]
			s.people[1].root.CFrame = stand.frame * CFrame.new(0, 3, -6)
			w.run(0.05)
			t.ok(Puller.press(stand.prompt, s.people[1].player), way)
			w.run(0.05)
			return stand, s.boxes().fight
		end
		function s.share(name)
			local text = s.nest.model:GetAttribute(name)
			return if text and text ~= "" then serde.decode("json", text) else nil
		end
		w.services.Workspace.GetPartBoundsInBox = function() return {} end
		s.nest.isAwake = true
		w.run(0.1)
		return s
	end

	t.test("the boxes are there before anybody comes, dark, and wake with the machine", function()
		local s = setup()
		s.Nest.offer(s.nest, false)
		s.Nest.offer(s.nest, false, false, true)
		s.world.run(0.1)
		local boxes = s.boxes()
		t.eq(#boxes.stands, 6)
		for _, stand in boxes.stands do
			t.ok(not stand.prompt.Enabled)
			t.eq(stand.look, "Off")
		end
		s.Nest.offer(s.nest, true)
		s.world.run(0.1)
		t.eq(#boxes.stands, 6)
		for _, stand in boxes.stands do
			t.ok(stand.prompt.Enabled)
			t.eq(stand.prompt.HoldDuration or 0, 0, "one press")
		end
	end)

	t.test("nothing is opened under fire, but where nobody has been seen it is", function()
		local s = setup()
		local stand = s.boxes().stands[1]
		s.Nest.send(s.nest, 1, 0)
		s.world.run(0.2)
		t.ok(not stand.prompt.Enabled)
		s.Nest.offer(s.nest, true, true)
		s.world.run(0.1)
		t.ok(stand.prompt.Enabled)
	end)

	t.test("a trap hurts, and stays dark", function()
		local s = setup()
		local hide = s.boxes().hide
		for index, box in hide.boxes do
			if not box.plug then
				local stand = s.boxes().stands[index]
				s.people[1].root.CFrame = stand.frame * CFrame.new(0, 3, -5)
				t.ok(Puller.press(stand.prompt, s.people[1].player))
				break
			end
		end
		s.world.run(0.1)
		t.eq(s.people[1].humanoid.Health, 100 - Hide.TRAP_DAMAGE)
		t.eq(s.boxes().fight, nil)
	end)

	t.test("the plug that is locked is in no box until another one is out", function()
		local s = setup()
		s.Nest.close(s.nest)
		s.nest = s.Nest.build(s.world.services.Workspace, s.nest.swarm, "FUEL", PLUGS, s.nest.hooks)
		s.nest.model:SetAttribute("Locked", "RADAR")
		s.Nest.offer(s.nest, true)
		s.world.run(0.1)
		local found = 0
		for _, box in s.boxes().hide.boxes do
			t.ok(box.plug ~= "RADAR")
			found += if box.plug then 1 else 0
		end
		t.eq(found, 2)
		s.nest.model:SetAttribute("Locked", nil)
		t.ok(Puller.pull(s.world, s.nest.model, s.nest.frame, s.people[1].player, "STRIKE"))
		local isThere = false
		for _, box in s.boxes().hide.boxes do
			isThere = isThere or box.plug == "RADAR"
		end
		t.ok(isThere)
	end)

	t.test("every way can be built, given up and put away", function()
		for _, way in Ways.ALL do
			local s = setup()
			local stand, fight = s.open("RADAR", way)
			t.eq(fight.way, way)
			t.eq(s.share("Lock").way, way)
			t.eq((s.Nest.fighting(s.nest)), "RADAR")
			s.people[1].humanoid.Health = 100000
			s.world.run(3)
			for _, other in s.boxes().stands do
				t.ok(not other.prompt.Enabled, "one at a time")
			end
			s.Nest.offer(s.nest, false)
			s.world.run(0.1)
			t.eq(s.boxes().fight, nil)
			t.eq(next(s.boxes().pieces), nil)
			t.eq(stand.model:GetAttribute("Door"), "Shut")
			for target in s.targets do
				t.ok(target.Name == "Drone" or target.Name == "Fuse", `{target.Name} can still be shot`)
			end
		end
	end)

	t.test("all three can be had, one after the other", function()
		local s = setup()
		for index, name in PLUGS do
			while s.Nest.count(s.nest) > 0 do
				s.Nest.dropOne(s.nest)
			end
			s.world.run(0.1)
			t.ok(Puller.pull(s.world, s.nest.model, s.nest.frame, s.people[1].player, name), name)
			t.eq(#s.pulls, index)
		end
	end)

	t.test("a full battery is carried over by hand", function()
		local s = setup()
		local stand, fight = s.open("COMMS", "Battery")
		for index, one in fight.batteries do
			if one.isFull then
				t.ok(Puller.press(s.boxes().pieces[`Battery{index}`].prompt, s.people[1].player))
				break
			end
		end
		t.ok(s.people[1].player:GetAttribute("Burden") < 1)
		s.people[1].root.CFrame = stand.frame * CFrame.new(0, 3, -4)
		s.world.run(0.2)
		t.ok(fight.isFree)
		t.eq(s.people[1].player:GetAttribute("Burden"), nil)
		t.ok(stand.take.Enabled)
	end)

	t.test("breakers are thrown by hand, and the lock lets go at just that much", function()
		local s = setup()
		local stand, fight = s.open("RADAR", "Breakers")
		local more = fight.more
		for _ = 1, fight.need do
			for mask = 1, 2 ^ #more.amps - 1 do
				local sum = 0
				for index, amp in more.amps do
					sum += if bit32.btest(mask, 2 ^ (index - 1)) then amp else 0
				end
				if sum == more.target then
					for index in more.amps do
						if bit32.btest(mask, 2 ^ (index - 1)) then
							t.ok(Puller.press(s.boxes().pieces[`Breaker{index}`].prompt, s.people[1].player), index)
						end
					end
					break
				end
			end
			t.eq(s.share("Lock").view.load, s.share("Lock").view.target)
			s.world.run(1.7)
		end
		t.ok(fight.isFree)
		t.eq(s.people[1].humanoid.Health, 100)
		s.world.run(0.1)
		t.ok(stand.take.Enabled)
	end)

	t.test("the core takes rounds only from whoever can see it, and gives the others back", function()
		local s = setup()
		local stand, fight = s.open("COMMS", "Shutters")
		local target = s.boxes().pieces.Core.model
		s.people[1].humanoid.Health = 100000
		local function fire(x, z)
			s.targets[target](s.people[1].player, { much = 1, from = stand.frame * Vector3.new(x, 3, z) })
		end
		for _ = 1, 20 do
			fire(0, 12) -- from behind the box
		end
		t.eq(fight.done, 0)
		t.ok(s.people[1].humanoid.Health < 100000)
		for _ = 1, 3000 do
			if fight.isFree then
				break
			end
			fire(0, -12)
			s.world.run(0.05)
		end
		t.ok(fight.isFree)
		t.eq(s.targets[target], nil, "nobody shoots at it any more")
	end)

	t.test("mirrors have their prompts only in the dark", function()
		local s = setup()
		local _, fight = s.open("RADAR", "Mirrors")
		t.eq(fight.way, "Mirrors")
		local prompt = s.boxes().pieces.Mirror1.prompt
		s.people[1].humanoid.Health = 100000
		for _ = 1, 400 do
			s.world.run(0.05)
			if fight.isFree then
				break
			end
			t.eq(prompt.Enabled, fight.more.phase == "Dark")
			t.eq(s.share("Lock").view.path ~= nil, fight.more.phase == "Lit")
		end
	end)

	t.test("alone it never has more than two guards up, however loud it screams", function()
		local s = setup()
		for _ = 1, 6 do
			s.Nest.call(s.nest, 2)
		end
		s.world.run(2)
		t.eq(s.Nest.count(s.nest), 2)
	end)

	t.test("the screen follows every way without an error", function()
		for _, way in Ways.ALL do
			local s = setup()
			local w = s.world
			w.stubs["src/client/Foley"] = { at = function() return true end }
			w.stubs["src/client/EonVoice"] = { prepare = function() end, say = function() end, stop = function() end }
			w.services.Players.LocalPlayer = s.people[1].player
			w.services.Workspace.CurrentCamera = { CFrame = s.nest.frame * CFrame.new(0, 8, -25), ViewportSize = roblox.Vector2.new(1600, 900) }
			local round = w.new("Folder", "Round")
			w.new("RemoteEvent", "SortieAction").Parent = round
			w.load("src/client/PlugFx").start(round)
			w.tag(s.nest.model, "Nest")
			w.run(2)
			s.people[1].humanoid.Health = 100000
			s.open("STRIKE", way)
			w.run(6)
			t.ok(Puller.boxes(w).fight, way)
			Puller.boxes(w).fight.clock = 1000
			w.run(0.5)
			t.ok(Puller.press(s.boxes().stands[s.boxes().open].take, s.people[1].player), way)
			w.run(1)
			t.eq(table.concat(s.pulls), "STRIKE")
		end
	end)

	t.test("every name, tip and line is there", function()
		for _, way in Ways.ALL do
			t.ok(Names.WAY_TIPS[way], way)
		end
		for _, trail in Hide.TRAILS do
			t.ok(Names.TRAIL_TIPS[trail], trail)
		end
		for _, plug in PLUGS do
			t.ok(Names.BY[plug], plug)
		end
	end)
end
