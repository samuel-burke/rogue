--!nocheck
-- The computer on the middle table during a strike: its rules (shared/WatchRules.luau)
-- against the helicopter's own brain, the server's side of it on a pretend strike
-- (server/Watch.luau with the real Sortie.luau and Helicopter.luau), and the screen. What
-- it looks and sounds like out there is for Studio (HuntWatch on Workspace).

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Strike = require("./support/strike")
local newRandom = require("./support/random")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local world = Pretend.new(".")
local R = world.load("src/shared/WatchRules")
local Heli = world.load("src/shared/HeliRules")
local MapPlan = world.load("src/shared/MapPlan")
local FLAT = Vector3.new(1, 0, 1)
local DT = 1 / 20

local function far(a, b)
	return ((a - b) * FLAT).Magnitude
end

-- A strike with the computer. The first of them stay at home, by the table.
local function setup(crew, out, options)
	options = options or {}
	local s = Strike.setup(crew, { isWide = true })
	local space = s.world.services.Workspace
	s.world.isStudio = options.isStudio == true
	local room = s.world.new("Model", "CommandRoom")
	local screen = s.world.new("Part", "TableScreen")
	screen.CFrame = CFrame.new(0, 7, -3.5)
	screen.Parent = room
	room.Parent = space
	s.Heli = s.world.load("src/server/Helicopter")
	s.Watch = s.world.load("src/server/Watch")
	s.Watch.build(s.round, room)
	s.prompt = screen.WatchPrompt
	s.remote = s.round.WatchDesk
	s.got = {} -- by player: the last frame, and how often each word came
	s.remote.FireClient = function(_, player, what, frame)
		local mine = s.got[player] or { count = {} }
		s.got[player] = mine
		mine.count[what] = (mine.count[what] or 0) + 1
		if what == "Frame" then
			mine.frame = frame
		elseif what == "Off" then
			mine.frame = nil
		end
	end
	function s.count(player, what)
		return s.got[player] and s.got[player].count[what] or 0
	end
	function s.use(player, id)
		s.world.run(0.2)
		s.remote.OnServerEvent:Fire(player, "Use", id)
		s.world.run(0.1)
	end
	function s.isOn(id)
		return space.WatchFixtures:FindFirstChild(id):GetAttribute("On") == true
	end
	function s.wall(id)
		return space.WatchFixtures:FindFirstChild(id).DecorShutterWall.CanCollide
	end
	local hunt = s.Sortie.hunt
	s.Sortie.hunt = function(given)
		given.sky = function()
			return { key = s, number = options.day or 1, nerve = 0 }
		end
		given.hounds = options.hounds
		hunt(given)
	end
	s.home = {}
	for index, player in s.players do
		if index > out then
			table.insert(s.home, player)
			s.at(player, CFrame.new(index - 4, 3, 2))
		end
	end
	s.hunt("FUEL")
	for index = 1, out do
		s.sit(s.players[index])
	end
	s.world.run(0.5)
	return s
end

local function away(s, to)
	s.drive(to or Vector3.new(-100, 3, 73))
	s.world.run(0.4)
end

return function(t)
	-- THE RULES ------------------------------------------------------------------------------

	t.test("one of a kind at a time, and only what is there", function()
		local desk = R.desk()
		t.ok(R.use(desk, "HornTown", 10))
		t.ok(R.isOn(desk, "HornTown", 10 + R.LASTS.Horn - 0.1))
		t.eq(R.use(desk, "HornDam", 11), nil, "that kind is loading")
		t.ok(R.use(desk, "FloodTown", 11), "another kind is not")
		t.ok(not R.isOn(desk, "HornTown", 10 + R.LASTS.Horn))
		t.eq(R.use(desk, "HornDam", 9.9 + R.REST.Horn), nil)
		t.ok(R.use(desk, "HornDam", 10 + R.REST.Horn))
		for _, bad in { "Nothing", 4, {}, true } do
			t.eq(R.use(R.desk(), bad, 0), nil)
		end
		t.eq(R.use(R.desk(), nil, 0), nil)
		for kind, rest in R.REST do
			t.ok(rest > R.LASTS[kind] * 2, `{kind} is no wall that never opens`)
		end
	end)

	t.test("everything stands on the map, and the shutters where the way through is", function()
		local seen = {}
		for _, site in R.SITES do
			t.ok(not seen[site.id], site.id)
			seen[site.id] = true
			local b = MapPlan.BOUNDS
			t.ok(site.x > b.x0 and site.x < b.x1 and site.z > b.z0 and site.z < b.z1, site.id)
			if site.kind == "Gate" then
				t.ok(MapPlan.isCovered(site.x, site.z) or math.abs(site.x + 370) < 33, site.id)
			elseif site.kind == "Flood" then
				t.ok(MapPlan.toRoad(site.x, site.z) < 12, `{site.id} is by a road`)
			end
		end
	end)

	-- A car that stands with its engine on, and a helicopter that has found it.
	local function flight(seed, lure, from, seconds)
		local at = Vector3.new(-262, 3, 73)
		local heli = Heli.new(newRandom(seed), at, 1)
		local result = { lured = 0, back = false, bursts = 0 }
		for step = 1, (from + seconds + 22) / DT do
			local time = step * DT
			local isLured = lure and time >= from and time < from + seconds and far(heli.at, lure) < Heli.HEARS
			local preys = { { key = "Car", at = at, vel = Vector3.zero, isCar = true, isHidden = false, isLoud = not isLured } }
			if isLured then
				table.insert(preys, { key = "Lure", at = lure, vel = Vector3.zero, isCar = false, isHidden = false, isLoud = true })
			end
			Heli.step(heli, DT, { preys = preys, isAlone = false, isOver = false })
			if heli.key == "Lure" then
				result.lured += DT
				result.nearest = math.min(result.nearest or math.huge, far(heli.guess, lure))
			elseif result.lured > 0 and time > from + seconds and heli.key == "Car" and heli.mode == "Lock" then
				result.back = true
			end
		end
		return result
	end

	t.test("a siren turns the helicopter away from a loud car, and it comes back", function()
		local town = R.BY.HornTown
		local at = Vector3.new(town.x, 0, town.z)
		local turned = 0
		for seed = 1, 12 do
			local f = flight(seed, at, 12, R.LASTS.Horn)
			if f.lured > 2.5 then
				turned += 1
				t.ok(f.nearest < 25, `{seed}: it takes them to be at the siren, {f.nearest}`)
				t.ok(f.back, `{seed}: and then has the car again`)
			end
		end
		t.ok(turned >= 8, `{turned} of 12`)
		t.eq(flight(1, Vector3.new(520, 0, 156), 12, 7).lured, 0, "one at the other end of the map does nothing")
	end)

	t.test("a shutter opens for whoever comes, and stays shut behind them", function()
		local gate = R.BY.GateMillEast
		local function at(dx, dz)
			return Vector3.new(gate.x + dx, 3, gate.z + (dz or 0))
		end
		t.ok(R.trips(gate, at(0), Vector3.zero), "under it")
		t.ok(R.trips(gate, at(90), Vector3.new(-120, 0, 0)), "on the way to it")
		t.ok(R.trips(gate, at(-90), Vector3.new(120, 0, 0)), "from the other side")
		t.ok(not R.trips(gate, at(-14), Vector3.new(-80, 0, 0)), "just through")
		t.ok(not R.trips(gate, at(40), Vector3.zero), "standing well before it")
		t.ok(not R.trips(gate, at(30, 60), Vector3.new(-120, 0, 0)), "beside the bridge")
		-- It is out of the way in time: nobody who goes straight at it ever gets there first.
		for _, speed in { 16, 60, 120, 185 } do
			local first = nil
			for off = 200, 0, -1 do
				if R.trips(gate, at(off), Vector3.new(-speed, 0, 0)) then
					first = off
					break
				end
			end
			t.ok(first and first >= 9, `{speed}: {first}`)
		end
	end)

	t.test("drones go for the siren, and wait behind a shutter that is down", function()
		local desk = R.desk()
		local drone, target = Vector3.new(-250, 9, 20), Vector3.new(-262, 3, 73)
		t.eq(R.lead(desk, drone, target, 0), nil)
		R.use(desk, "HornTown", 0)
		local led = R.lead(desk, drone, target, 1)
		t.ok(led and far(led, Vector3.new(R.BY.HornTown.x, 0, R.BY.HornTown.z)) < 12)
		t.eq(R.lead(desk, Vector3.new(400, 9, 20), target, 1), nil, "too far to hear it")
		t.eq(R.lead(desk, drone, target, R.LASTS.Horn + 0.1), nil, "over")

		desk = R.desk()
		R.use(desk, "GateMillEast", 0)
		local x, z = R.BY.GateMillEast.x, R.BY.GateMillEast.z
		local behind, through = Vector3.new(x + 20, 8, z), Vector3.new(x - 50, 3, z)
		t.eq(R.lead(desk, behind, through, 0.3), nil, "not down yet")
		local held = R.lead(desk, behind, through, 1.5)
		t.ok(held and held.X > x + 5, "on its side of it")
		t.eq(R.lead(desk, Vector3.new(x - 20, 8, z), through, 1.5), nil, "one that got through goes on")
		t.ok(R.isUnder(R.BY.GateMillEast, Vector3.new(x + 3, 8, z)))
		t.ok(not R.isUnder(R.BY.GateMillEast, Vector3.new(x + 12, 8, z)))
	end)

	t.test("the beam goes over every spot once a turn", function()
		for _, at in { Vector3.new(-300, 0, 70), Vector3.new(200, 0, 300), Vector3.new(10, 0, -50), Vector3.new(500, 0, 0.01) } do
			local count = 0
			for step = 1, 80 do
				count += if R.hasPassed(step * 0.125, (step + 1) * 0.125, at) then 1 else 0
			end
			t.ok(count >= 2 and count <= 3, `{at}: {count} times in 10 seconds`)
		end
	end)

	-- WHAT EON PUTS THERE ------------------------------------------------------------------------

	t.test("it lies from the second day on, and only with RADAR", function()
		t.ok(not R.mayLie(1, { "RADAR" }))
		t.ok(not R.mayLie(2, { "STRIKE", "COMMS" }))
		t.ok(R.mayLie(2, { "STRIKE", "RADAR" }))
		local liar, real = R.liar(newRandom(3), 0), { at = Vector3.new(100, 40, 100), isHot = false }
		for step = 1, 2000 do
			local air = R.air(liar, step * 0.125, 0.125, false, real, Vector3.new(-200, 0, 73))
			t.ok(#air == 1 and air[1] == real)
		end
	end)

	t.test("every lie can be told from the truth: nothing answers the beam where it is", function()
		local ghosts, shifts = 0, 0
		for seed = 1, 20 do
			local liar = R.liar(newRandom(seed), 0)
			local target = Vector3.new(-262, 0, 73)
			local last, answered, isLying = nil, true, 0
			for step = 1, 1600 do
				local now = step * 0.125
				local real = if seed % 2 == 0 then { at = Vector3.new(-230 + 30 * math.sin(now), 40, 60), isHot = false } else nil
				local air = R.air(liar, now, 0.125, true, real, target)
				if liar.lie ~= last then
					if last then
						t.ok(not answered, `{seed}: {last} had an echo under it`)
						t.ok(isLying >= R.TURN * 2 - 0.2, `{seed}: on for two turns of the beam, {isLying}`)
					end
					last, answered, isLying = liar.lie, false, 0
					ghosts += if last == "Ghost" then 1 else 0
					shifts += if last == "Shift" then 1 else 0
				end
				t.ok(#air <= 2)
				if last then
					isLying += 0.125
					local fake = if last == "Ghost" then liar.at else real.at + liar.off
					local echo = if real and R.hasPassed(now - 0.125, now, real.at) then real.at else nil
					if last == "Shift" then
						t.ok(far(fake, real.at) > 100, "far enough off to see")
						t.eq(#air, 1)
					end
					-- A ghost may cross the real one, but it is not on it twice.
					if echo and last == "Shift" and far(echo, fake) < 40 then
						answered = true
					end
				end
			end
		end
		t.ok(ghosts > 10 and shifts > 10, `{ghosts} ghosts, {shifts} moved`)
	end)

	t.test("a ghost goes dead straight and always as fast", function()
		for seed = 1, 10 do
			local liar = R.liar(newRandom(seed), 0)
			local was, way = nil, nil
			for step = 1, 800 do
				R.air(liar, step * 0.125, 0.125, true, nil, Vector3.new(0, 0, 200))
				if liar.lie == "Ghost" then
					if was then
						local move = liar.at - was
						if way then
							t.ok((move - way).Magnitude < 0.02)
						end
						way = move
						t.ok(math.abs(move.Magnitude / 0.125 - R.GHOST_SPEED) < 0.5)
					end
					was = liar.at
				else
					was, way = nil, nil
				end
			end
		end
	end)

	-- ON A STRIKE ------------------------------------------------------------------------------------

	t.test("nobody can use it before somebody is out, and one at a time after", function()
		local s = setup(3, 1)
		local a, b = s.home[1], s.home[2]
		s.world.run(0.5)
		t.eq(s.prompt.Enabled, false, "still at the base")
		s.prompt.Triggered:Fire(a)
		t.eq(s.count(a, "Open"), 0)
		away(s)
		t.eq(s.prompt.Enabled, true)
		t.ok(s.got[a].frame and s.got[b].frame, "everybody at the table sees the map")
		t.eq(s.got[s.players[1]], nil, "the one out there does not")
		s.prompt.Triggered:Fire(s.players[1])
		t.eq(s.count(s.players[1], "Open"), 0, "nor can they use it from there")
		s.prompt.Triggered:Fire(a)
		s.world.run(0.2)
		t.eq(s.count(a, "Open"), 1)
		t.eq(s.prompt.Enabled, false)
		s.prompt.Triggered:Fire(b)
		t.eq(s.count(b, "Open"), 0, "taken")
		s.use(b, "HornTown")
		t.ok(not s.isOn("HornTown"), "and only whoever has it is listened to")
		for _, bad in { "Nothing", 7 } do
			s.use(a, bad)
		end
		s.use(a, "HornTown")
		t.ok(s.isOn("HornTown"))
		s.use(a, "HornDam")
		t.ok(not s.isOn("HornDam"), "loading")
		s.world.run(R.LASTS.Horn)
		t.ok(not s.isOn("HornTown"), "it runs out by itself")
		s.at(a, CFrame.new(40, 3, 2))
		s.world.run(0.3)
		t.eq(s.count(a, "Close"), 1, "walked off")
		t.eq(s.prompt.Enabled, true)
		s.prompt.Triggered:Fire(b)
		t.eq(s.count(b, "Open"), 1)
		s.remote.OnServerEvent:Fire(b, "Leave")
		t.eq(s.count(b, "Close"), 1)
	end)

	t.test("the strike ends with the screen open: it closes, and all of it goes off", function()
		local s = setup(2, 1)
		local a = s.home[1]
		away(s)
		s.prompt.Triggered:Fire(a)
		s.use(a, "HornTown")
		t.ok(s.isOn("HornTown"))
		s.Sortie.endHunt()
		s.world.run(0.5)
		t.eq(s.count(a, "Close"), 1)
		t.eq(s.count(a, "Off"), 1)
		t.ok(not s.isOn("HornTown"))
		t.eq(s.prompt.Enabled, false)
		s.use(a, "FloodTown")
		t.ok(not s.isOn("FloodTown"))
	end)

	t.test("whoever had it drops out: the next one can", function()
		local s = setup(3, 1)
		local a, b = s.home[1], s.home[2]
		away(s)
		s.prompt.Triggered:Fire(a)
		s.world.services.Players.PlayerRemoving:Fire(a)
		a.Character = nil
		s.world.run(0.3)
		t.eq(s.prompt.Enabled, true)
		s.prompt.Triggered:Fire(b)
		t.eq(s.count(b, "Open"), 1)
	end)

	t.test("one to eight of them, whoever goes", function()
		for crew = 1, 8 do
			for _, out in { 1, crew } do
				local s = setup(crew, out)
				away(s)
				s.world.run(1)
				t.eq(s.prompt.Enabled, true, "the prompt needs nobody at home to be right")
				for _, player in s.players do
					s.prompt.Triggered:Fire(player)
				end
				local opened = 0
				for _, player in s.players do
					opened += s.count(player, "Open")
				end
				t.eq(opened, if out < crew then 1 else 0, `{crew}, {out} out`)
			end
		end
	end)

	t.test("alone it is as if it were not there", function()
		local s = setup(1, 1, { day = 3 })
		s.world.services.Workspace:SetAttribute("WatchTest", true)
		away(s)
		for _ = 1, 30 do
			s.world.run(0.5)
			s.prompt.Triggered:Fire(s.players[1])
			s.remote.OnServerEvent:Fire(s.players[1], "Use", "HornTown")
			t.eq(s.Sortie.lead(Vector3.new(-250, 9, 20), Vector3.new(-262, 3, 73)), nil)
		end
		t.eq(s.got[s.players[1]], nil, "nothing was ever sent to them")
		for _, site in R.SITES do
			t.ok(not s.isOn(site.id))
		end
	end)

	t.test("a shutter behind the car: solid once it is down, open again for whoever comes", function()
		local s = setup(2, 1)
		local a = s.home[1]
		local gate = R.BY.GateMillEast
		away(s, Vector3.new(gate.x + 40, 3, gate.z))
		s.prompt.Triggered:Fire(a)
		s.car.model.PrimaryPart.AssemblyLinearVelocity = Vector3.new(-80, 0, 0)
		s.use(a, "GateMillEast")
		t.ok(not s.isOn("GateMillEast"), "too early: it opens for the car, and that was it")
		s.world.run(R.REST.Gate)
		s.drive(Vector3.new(gate.x - 20, 3, gate.z))
		s.use(a, "GateMillEast")
		t.ok(s.isOn("GateMillEast") and not s.wall("GateMillEast"), "on its way down")
		s.world.run(1)
		t.ok(s.wall("GateMillEast"))
		s.car.model.PrimaryPart.AssemblyLinearVelocity = Vector3.new(80, 0, 0)
		s.world.run(0.2)
		t.ok(not s.wall("GateMillEast"), "they turned round")
	end)

	t.test("the real helicopter goes for the siren and is blinded by the lamp", function()
		local s = setup(2, 1, { isStudio = true })
		local a, chassis = s.home[1], s.car.model.PrimaryPart
		s.world.services.Workspace:SetAttribute("HuntHeli", true)
		away(s, Vector3.new(-250, 3, 80))
		chassis.AssemblyLinearVelocity = Vector3.new(-30, 0, 0)
		s.prompt.Triggered:Fire(a)
		for _ = 1, 100 do
			s.world.run(0.2)
			local state = s.Heli.state()
			if state and state.mode == "Search" and far(state.at, chassis.Position) < 60 then
				break
			end
		end
		t.ok(s.Heli.state(), "it is up")
		t.ok(#s.got[a].frame.air >= 3, "and on the screen")
		s.use(a, "FloodTown")
		t.eq(s.Heli.state().mode, "Rest")
		s.world.run(0.2)
		t.eq(s.got[a].frame.on.FloodTown, 2, "the desk sees that it had it")
		for _ = 1, 20 do
			s.world.run(0.2)
			t.eq(s.Heli.state().mode, "Rest", "blind for some seconds")
		end
		local health = s.health(s.players[1])
		s.use(a, "HornTown")
		local nearest = math.huge
		for _ = 1, 32 do
			s.world.run(0.2)
			nearest = math.min(nearest, far(s.Heli.state().at, Vector3.new(R.BY.HornTown.x, 0, R.BY.HornTown.z)))
		end
		t.ok(nearest < 60, `it flew to the siren: {nearest}`)
		t.eq(s.health(s.players[1]), health)
	end)

	t.test("the drones on the road go for the siren, and then come after the car again", function()
		local s = setup(2, 1, { hounds = function() return 2 end })
		local a, chassis = s.home[1], s.car.model.PrimaryPart
		away(s, Vector3.new(-262, 3, 60))
		s.prompt.Triggered:Fire(a)
		for _ = 1, 100 do
			s.world.run(0.2)
			if #s.Sortie.scene().drones > 0 then
				break
			end
		end
		t.ok(#s.Sortie.scene().drones > 0, "one has seen them")
		s.use(a, "HornTown")
		s.world.run(0.5)
		local tower = Vector3.new(R.BY.HornTown.x, 0, R.BY.HornTown.z)
		local count = 0
		for _, chaser in s.Sortie.scene().drones do
			if not chaser.model:FindFirstChild("Weld", true) then
				count += 1
				t.ok(far(chaser.at, tower) < 12, `{far(chaser.at, tower)} from the siren`)
			end
		end
		t.ok(count > 0)
		s.world.run(R.LASTS.Horn + 0.5)
		for _, chaser in s.Sortie.scene().drones do
			t.ok(far(chaser.at, chassis.Position) < 40, "back at the car")
		end
	end)

	t.test("one that is under a shutter as it lands is done for, one beside it is not", function()
		local s = setup(2, 1)
		away(s, Vector3.new(-160, 3, 73))
		s.prompt.Triggered:Fire(s.home[1])
		local gate, scene, fell = R.BY.GateTunnelWest, s.Sortie.scene, {}
		s.Sortie.scene = function()
			local now = scene()
			now.drones = { { model = "Under", at = Vector3.new(gate.x + 2, 8, gate.z) }, { model = "Behind", at = Vector3.new(gate.x + 15, 8, gate.z) } }
			return now
		end
		s.Sortie.fell = function(model)
			table.insert(fell, model)
		end
		s.use(s.home[1], "GateTunnelWest")
		s.world.run(4)
		t.eq(table.concat(fell, " "), "Under", "once")
	end)

	t.test("in Studio alone: a strike that is not there, and one of each kind set off", function()
		local s = setup(2, 0, { isStudio = true })
		local a, space = s.home[1], s.world.services.Workspace
		space:SetAttribute("HuntWatch", true)
		s.world.run(1)
		t.eq(s.prompt.Enabled, true)
		s.prompt.Triggered:Fire(a)
		local was = s.got[a].frame.car[1]
		local lies = false
		for _ = 1, 60 do
			s.world.run(1)
			local air = s.got[a].frame.air
			lies = lies or #air > 3
		end
		t.ok(s.got[a].frame.car[1] ~= was, "it drives")
		t.ok(lies, "and there are two of them at times")
		s.use(a, "HornTown")
		space:SetAttribute("HuntWatch", nil)
		s.world.run(0.5)
		t.eq(s.count(a, "Close"), 1)
		for _, kind in { "Horn", "Flood", "Gate" } do
			space:SetAttribute("HuntWatch", kind)
			local on = 0
			for _, site in R.SITES do
				on += if site.kind == kind then 1 else 0
			end
			t.ok(on > 0)
			s.world.run(0.2)
			local lit = 0
			for _, site in R.SITES do
				lit += if site.kind == kind and s.isOn(site.id) then 1 else 0
			end
			t.eq(lit, 1, kind)
		end
	end)

	t.test("what goes out never says which one is not real", function()
		local s = setup(2, 1, { day = 2 })
		local a = s.home[1]
		away(s)
		s.prompt.Triggered:Fire(a)
		local most = 0
		for _ = 1, 400 do
			s.world.run(0.125)
			local frame = s.got[a].frame
			most = math.max(most, #frame.air / 3)
			for key in frame do
				t.ok(table.find({ "car", "people", "air", "drones", "echo", "place", "beam", "ready", "on" }, key), key)
			end
		end
		t.eq(most, 1, "a helicopter, and none is up")
		t.eq(s.Heli.state(), nil)
	end)

	-- THE SCREEN ------------------------------------------------------------------------------------

	local function screen()
		local w = Pretend.new(".")
		w.services.Workspace:SetAttribute("WideMap", true)
		local me = w.addPlayer("Me", 1)
		w.services.Players.LocalPlayer = me
		local gui = me:FindFirstChild("PlayerGui") or w.new("PlayerGui", "PlayerGui")
		gui.Parent = me
		local table_ = w.new("SurfaceGui", "TableScreenGui")
		local back = w.new("Frame", "Frame")
		back.Parent = table_
		local time = w.new("TextLabel", "LaunchTime")
		time.Visible = false
		time.Parent = back
		table_.Parent = gui
		w.stubs["src/client/Sounds"] = { play = function() end }
		local round = w.new("Folder", "Round")
		local remote = w.new("RemoteEvent", "WatchDesk")
		remote.Parent = round
		local sent = {}
		remote.FireServer = function(_, ...)
			table.insert(sent, { ... })
		end
		w.load("src/client/Watch").start(round)
		w.run(0.1)
		local function tell(...)
			remote.OnClientEvent:Fire(...)
			w.run(0.1)
		end
		local frame = {
			car = { -262, 73, 180 }, people = { -200, 80 }, air = { -240, 60, 1, 100, 100, 0 }, drones = { -250, 70 },
			echo = { -240, 60 }, beam = 0.3, ready = { Horn = 0, Flood = 8, Gate = 0 }, on = {},
		}
		return w, me, gui, back, tell, sent, frame, time
	end

	t.test("the table shows the map as long as there is one, and the missiles go first", function()
		local w, _, gui, back, tell, _, frame, time = screen()
		local map = back:FindFirstChild("WatchMap")
		t.ok(map and not map.Visible)
		tell("Frame", frame)
		t.eq(map.Visible, true)
		t.eq(gui:FindFirstChild("WatchPanel"), nil, "that alone opens nothing")
		time.Visible = true
		w.run(0.1)
		t.eq(map.Visible, false)
		time.Visible = false
		tell("Off")
		t.eq(map.Visible, false)
	end)

	t.test("the panel: a click asks for that one, a loading one does not, and it goes away", function()
		local w, me, gui, _, tell, sent, frame = screen()
		tell("Open")
		local panel = gui:FindFirstChild("WatchPanel")
		t.ok(panel)
		t.eq(me:GetAttribute("InPanel"), true)
		tell("Frame", frame)
		local function find(name)
			return panel:FindFirstChild(name, true)
		end
		local words = 0
		for _, item in panel:GetDescendants() do
			if (item:IsA("TextLabel") or item:IsA("TextButton")) and item.Text ~= "" then
				words += 1
			end
		end
		t.eq(words, 1, "only the way out is in words")
		find("HornTown").Activated:Fire()
		t.eq(sent[1][1], "Use")
		t.eq(sent[1][2], "HornTown")
		find("FloodTown").Activated:Fire()
		t.eq(#sent, 1)
		local shown = 0
		for _, item in panel:GetDescendants() do
			if item.Name == "Helicopter" and item.Visible then
				shown += 1
			end
		end
		t.eq(shown, 2)
		tell("Frame", { car = { -262, 73, 180 }, people = {}, air = {}, drones = {}, echo = {}, beam = 0.4, ready = {}, on = { HornTown = 1 } })
		for _, item in panel:GetDescendants() do
			t.ok(item.Name ~= "Helicopter" or not item.Visible)
		end
		tell("Off")
		t.eq(gui:FindFirstChild("WatchPanel"), nil)
		t.eq(me:GetAttribute("InPanel"), nil)
		t.eq(#sent, 1, "it was the server's idea")
		tell("Open")
		gui:FindFirstChild("WatchPanel"):FindFirstChild("Leave", true).Activated:Fire()
		t.eq(sent[2][1], "Leave")
		t.eq(me:GetAttribute("InPanel"), nil)
		me:SetAttribute("InPanel", true)
		tell("Open")
		t.eq(gui:FindFirstChild("WatchPanel"), nil, "not over another one")
		t.eq(sent[3][1], "Leave")
		w.run(0.2)
	end)

	t.test("out there: the lamps flare and come back, a shutter comes down and goes up", function()
		local w = Pretend.new(".")
		local space = w.services.Workspace
		space:SetAttribute("WideMap", true)
		space.Terrain = w.new("Terrain", "Terrain")
		w.services.Players.LocalPlayer = w.addPlayer("Me", 1)
		local heard = {}
		w.stubs["src/client/Foley"] = { at = function(name) heard[name] = (heard[name] or 0) + 1 return true end }
		local outside, country = w.new("Model", "Outside"), w.new("Folder", "Country")
		country.Parent = outside
		outside.Parent = space
		local lights = {}
		for _, site in R.SITES do
			if site.kind ~= "Gate" then
				local lamp = w.new("Part", if site.kind == "Horn" then "TowerLight" else "RoadLamp")
				lamp.CFrame = CFrame.new(site.x, 14, site.z + 2)
				local light = w.new("PointLight")
				light.Brightness, light.Range, light.Color = 1.4, 38, roblox.Color3.new(1, 0.8, 0.6)
				light.Parent = lamp
				lamp.Parent = country
				lights[site.id] = light
			end
		end
		local fixtures = w.load("src/server/WatchFixtures").build()
		w.load("src/client/WatchFx").start()
		w.run(0.2)
		fixtures.set("FloodTown", true, false)
		w.run(0.1)
		t.ok(lights.FloodTown.Brightness > 5)
		t.eq(lights.FloodForest.Brightness, 1.4, "only that one")
		t.eq(heard.Shock, 1)
		fixtures.set("FloodTown", false, false)
		w.run(R.REST.Flood + 1)
		t.ok(math.abs(lights.FloodTown.Brightness - 1.4) < 0.01, "as it was")
		fixtures.set("HornTown", true, false)
		local most = 0
		for _ = 1, 20 do
			w.run(0.1)
			most = math.max(most, lights.HornTown.Brightness)
		end
		t.ok(most > 3)
		fixtures.set("HornTown", false, false)
		w.run(1)
		t.ok(math.abs(lights.HornTown.Brightness - 1.4) < 0.01)

		local folder = space.Outside.WatchFixtures.GateMillEast
		local function lowest()
			local low = math.huge
			for _, item in folder:GetChildren() do
				if item.Name == "WatchSlat" then
					low = math.min(low, item.Position.Y - item.Size.Y / 2)
				end
			end
			return low
		end
		local high = lowest()
		t.ok(high > 12, `up out of the way: {high}`)
		fixtures.set("GateMillEast", true, false)
		w.run(R.FALL + 0.2)
		t.ok(math.abs(lowest()) < 0.1, `down on the road: {lowest()}`)
		t.eq(heard.Slam, 1)
		fixtures.set("GateMillEast", false, false)
		w.run(1)
		t.ok(math.abs(lowest() - high) < 0.01)
	end)
end
