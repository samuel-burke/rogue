--!nocheck
-- EON spreads out (server/Crisis.luau with Config.BiggerBase on), in a pretend
-- Roblox (support/roblox.luau): the consoles stand where shared/Base.luau says,
-- strikes stay in the live areas and under each room's limit, clocks have the run
-- in them, and nothing stalls. With the switch off, nothing of it is there.

local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")

local V = roblox.Vector3.new
local Base = Pretend.new(".").load("src/shared/Base")
local RealConfig = Pretend.new(".").load("src/shared/Config")
local APART = 26
local RUN_MOST = 7

local function setup(count: number, isOn: boolean, seed: number?)
	local world = Pretend.new(".")
	world.seed = seed
	local config = table.clone(RealConfig)
	config.BiggerBase = isOn
	world.stubs["src/shared/Config"] = config
	world.stubs["src/server/Hazards"] = { force = function() end, hurry = function()
		return 0
	end }
	world.stubs["src/server/Props"] = { place = function()
		return false
	end }
	world.stubs["src/server/Ranks"] = { cleared = function() end }
	world.stubs["src/server/Upgrades"] = { has = function()
		return false
	end }
	world.stubs["src/server/WaterRoom"] = { CONSOLE = roblox.CFrame.new(61.6, 0, 9) * roblox.CFrame.Angles(0, math.rad(90), 0) }
	local crew = {}
	for index = 1, count do
		crew[index] = world.addPlayer("P" .. index, index)
	end
	local round = world.new("Folder", "Round")
	round:SetAttribute("Wins", 1)
	round:SetAttribute("Losses", 0)
	round:SetAttribute("Phase", 0)
	round:SetAttribute("Hazards", "[]")
	local room = world.new("Model", "CommandRoom")
	local Crisis = world.load("src/server/Crisis")
	Crisis.build(room, round)
	local s = { world = world, round = round, crew = crew, Crisis = Crisis, room = room, isLost = false }
	function s.start(gap, atOnce, first, level)
		s.isLost = false
		Crisis.start({
			level = level or 3,
			gap = gap or 1e6,
			atOnce = atOnce or 0,
			onFail = function() end,
			onClear = function() end,
			onDrain = function() end,
			onAllTaken = function()
				s.isLost = true
			end,
		}, first or 1e6)
	end
	function s.run(seconds, dt)
		dt = dt or 0.25
		for _ = 1, math.ceil(seconds / dt) do
			world.run(dt, dt)
			Crisis.step()
		end
	end
	function s.read(name)
		return serde.decode("json", round:GetAttribute(name))
	end
	function s.ask(player, action, id)
		round.RequestCrisis.OnServerEvent:Fire(player, action, id)
	end
	function s.put(player, at)
		player.Character.HumanoidRootPart.Position = at
	end
	function s.goTo(player, site)
		s.put(player, Base.standAt(Base.Consoles[site]))
	end
	-- Accidents, as Hazards.luau shares them.
	function s.accidents(spots)
		local list = {}
		for index, at in spots do
			table.insert(list, { id = index, kind = "Fire", x = at.X, y = at.Y, z = at.Z })
		end
		round:SetAttribute("Hazards", if #list == 0 then "[]" else serde.encode("json", list))
	end
	return s
end

-- Somewhere on the floor of an area, where an accident could be.
local FLOOR = {}
for _, burn in Base.Burns do
	FLOOR[burn.area] = burn.at
end
FLOOR.WATER = V(30, Base.DOWN, -19)

local function troubleIn(s)
	local trouble = {}
	local function add(area)
		trouble[area] = (trouble[area] or 0) + 1
	end
	for _, item in s.Crisis.peek() do
		if not item.isRetake then
			add(item.site.area)
			if item.partner then
				add(item.partner.area)
			end
		end
	end
	for _, item in s.read("Hazards") do
		local area = Base.areaOf(V(item.x, item.y, item.z))
		if area then
			add(area)
		end
	end
	return trouble
end

-- The clock each kind has today, with nothing held and nothing weak.
local usual = {}
local function usualFor(kind, count, level)
	local key = `{kind} {math.min(count, 2)} {level}`
	if not usual[key] then
		local s = setup(math.min(count, 2), false)
		s.start()
		usual[key] = s.Crisis.force(kind, level).seconds
	end
	return usual[key]
end

local function checkPair(t, item)
	if item.partner then
		local distance = (item.site.part.Position - item.partner.part.Position).Magnitude
		t.ok(item.partner.area ~= item.site.area, `{item.kind}: both ends in {item.site.area}`)
		t.ok(distance > APART, `{item.kind}: {distance} apart`)
	end
end

local function living(s): number
	local count = 0
	for _, player in s.crew do
		count += if player.Character.Humanoid.Health > 0 then 1 else 0
	end
	return count
end

-- By crew size, from init.server.luau's ASSAULT: the gaps, and how many at once.
local PACE = {
	[1] = { from = 24, to = 17, first = 1, last = 1 },
	[2] = { from = 15, to = 10, first = 1, last = 2 },
	[4] = { from = 9, to = 6, first = 2, last = 4 },
	[7] = { from = 6.6, to = 4.1, first = 4, last = 6 },
}

-- One whole assault with people who run, win some, lose some, die and come back,
-- and accidents where the rules allow them. Everything is checked at each step.
local function assault(t, s, dice, count: number, length: number, seen)
	local dt = 0.5
	local pace = PACE[count]
	local skill = dice:NextNumber(0.01, 0.12) -- how soon somebody goes for something
	local extra = dice:NextInteger(0, 1)
	s.round:SetAttribute("Phase", 0)
	s.start(pace.from, pace.first, 11)
	local known: { [number]: boolean } = {}
	local jobs = {}
	local deadUntil = {}
	local accidents = {}
	local idle, lastLeft = 0, 0
	local ran = 0
	while ran < length and not s.isLost do
		ran += dt
		local done = ran / length
		local phase = if done < 0.28 then 1 elseif done < 0.6 then 2 elseif done < 0.88 then 3 else 4
		s.round:SetAttribute("Phase", phase)
		local atOnce = (if done > 0.4 then pace.last else pace.first) + extra
		s.Crisis.setPace(if done > 0.6 then 4 else 3, pace.from + (pace.to - pace.from) * done, atOnce)

		-- The crew.
		for index, player in s.crew do
			local human = player.Character.Humanoid
			if deadUntil[index] then
				if ran >= deadUntil[index] then
					deadUntil[index] = nil
					human.Health = 100
					s.put(player, V(0, 3, 7))
				end
				continue
			elseif dice:NextNumber() < 0.002 then
				human.Health = 0
				deadUntil[index] = ran + 5
				jobs[index] = nil
				continue
			end
			local job = jobs[index]
			if job and ran >= job.at then
				jobs[index] = nil
				if s.Crisis.isLive(job.item.id) then
					local isDuo = job.item.partner ~= nil
					s.ask(player, if isDuo then "Dump" else "Win", job.item.id)
					s.ask(player, "Close", job.item.id)
				end
			elseif not job and dice:NextNumber() < skill then
				local live = s.Crisis.peek()
				local item = live[dice:NextInteger(1, math.max(#live, 1))]
				-- Not every system is worth taking back.
				if item and (not item.isRetake or dice:NextNumber() < 0.2) then
					s.goTo(player, item.site.name)
					s.ask(player, "Open", item.id)
					jobs[index] = { item = item, at = ran + dice:NextNumber(4, 16) }
				end
			end
		end

		-- Accidents, in live areas only and never one too many.
		for index = #accidents, 1, -1 do
			if ran >= accidents[index].ends then
				table.remove(accidents, index)
			end
		end
		if #accidents < 2 and dice:NextNumber() < 0.04 then
			local fronts = s.read("Fronts")
			local area = fronts[dice:NextInteger(1, math.max(#fronts, 1))]
			if area and (troubleIn(s)[area] or 0) < Base.mostIn(area, living(s)) then
				table.insert(accidents, { at = FLOOR[area], ends = ran + dice:NextNumber(8, 30) })
			end
		end
		local spots = {}
		for _, accident in accidents do
			table.insert(spots, accident.at)
		end
		s.accidents(spots)

		local before = troubleIn(s)
		local alive = living(s)
		s.world.run(dt, dt)
		s.Crisis.step()
		-- Strikes that run out go first in a step, so a new one already pays for them.
		local isPowerHeld = s.round:GetAttribute("Owned"):find("POWER") ~= nil
		local scarred = s.round:GetAttribute("Scarred")

		local fronts = s.read("Fronts")
		t.ok(#fronts > 0, "nowhere to go")
		local target = s.round:GetAttribute("NextTarget")
		t.ok(target == "" or table.find(fronts, Base.Consoles[target].area), `says {target}, and is not there`)
		local after = troubleIn(s)
		local isFresh = false
		for _, item in s.Crisis.peek() do
			if known[item.id] then
				continue
			end
			known[item.id] = true
			isFresh = isFresh or not (item.isRetake or item.isGhost)
			if item.isRetake then
				continue
			end
			seen.strikes += 1
			for _, site in { item.site, item.partner } do
				seen[site.name] = (seen[site.name] or 0) + 1
				t.ok(table.find(fronts, site.area), `{item.kind} at {site.name}, not a live area`)
				t.ok(after[site.area] <= Base.mostIn(site.area, alive), `{after[site.area]} in {site.area}`)
			end
			checkPair(t, item)
			seen.pairs += if item.partner then 1 else 0
			seen.ghosts += if item.isGhost then 1 else 0
			if not item.isGhost then
				local clock = usualFor(item.kind, alive, item.level)
					* (if isPowerHeld then 0.8 else 1)
					* (if scarred:find(item.site.name) then 0.85 else 1)
				t.ok(item.seconds >= clock - 0.001, `{item.kind} at {item.site.name}: {item.seconds}, usually {clock}`)
				t.ok(item.seconds <= clock + RUN_MOST + 0.001, `{item.kind} at {item.site.name}: {item.seconds}, usually {clock}`)
			end
		end
		-- A room is over its limit only if it was before, when people died.
		for area, much in after do
			t.ok(much <= Base.mostIn(area, alive) or much <= (before[area] or 0), `{much} in {area}`)
		end
		-- It never leaves them long with nothing to do.
		idle = if isFresh or s.Crisis.count() > 0 then 0 else idle + dt
		lastLeft = math.max(lastLeft, idle)
	end
	t.ok(lastLeft < pace.from * 1.2 + 15, `quiet for {lastLeft} seconds`)

	-- The last wave always comes, one each, whatever else is going on.
	if not s.isLost and living(s) > 0 then
		local wanted = math.max(2, count)
		local had = s.Crisis.count()
		local busy = #s.Crisis.peek()
		s.Crisis.setPace(3, math.huge, 0)
		s.Crisis.surge(3, wanted, 5)
		local fresh = 0
		for _, item in s.Crisis.peek() do
			if not known[item.id] then
				checkPair(t, item)
				fresh += if item.partner and wanted >= 5 then 2 else 1
			end
		end
		t.ok(fresh >= math.min(wanted, 10 - busy * 2), `{fresh} of {wanted}, {had} live before`)
		t.eq(s.round:GetAttribute("NextTarget"), "")
		seen.waves += 1
	end
	s.Crisis.stop()
	t.eq(s.round:GetAttribute("Fronts"), "[]", "over")
	t.eq(s.round:GetAttribute("NextTarget"), "")
	for _, player in s.crew do
		player.Character.Humanoid.Health = 100
	end
	s.accidents({})
end

return function(t)
	t.test("after Dead air is won, two targets are shown and they come true", function()
		local total = 0
		for seed = 1, 12 do
			local s = setup(2, true, seed)
			s.start(6, 2, 6)
			t.eq(s.round:GetAttribute("LaterTarget"), "")
			s.Crisis.foresee()
			local right, seen = 0, 0
			for _ = 1, 6 do
				local wanted = s.round:GetAttribute("LaterTarget")
				-- None, when only one console is free.
				t.ok(wanted == "" or wanted ~= s.round:GetAttribute("NextTarget"))
				local before = s.round:GetAttribute("NextTarget")
				for _ = 1, 400 do
					s.run(0.25)
					if s.round:GetAttribute("NextTarget") ~= before then
						break
					end
				end
				seen += 1
				right += if s.round:GetAttribute("NextTarget") == wanted then 1 else 0
			end
			total += right
			s.Crisis.stop()
			t.eq(s.round:GetAttribute("LaterTarget"), "")
		end
		t.ok(total >= 40, `{total} of 72 came true`)
	end)

	t.test("each console stands where Base says, and can be worked from where people stand", function()
		local s = setup(1, true)
		s.start()
		local folder = s.room.Consoles
		local count = 0
		for name, console in Base.Consoles do
			count += 1
			local marker = folder:FindFirstChild(name)
			t.ok((marker.Position - Base.markerOf(console).Position).Magnitude < 0.01, name)
			t.ok(marker:FindFirstChild("CrisisPrompt"), name)
			local reach = (Base.standAt(console) - marker.Position).Magnitude
			t.ok(reach < marker.CrisisPrompt.MaxActivationDistance, `{name}: {reach}`)
			t.eq(folder:FindFirstChild(name .. "Console") ~= nil, name ~= "SILOS", `{name}: something to stand at`)
		end
		t.eq(count, 10)
	end)

	t.test("the radar's desk is inside the control room, clear of the ladder, and low", function()
		local s = setup(1, true)
		local desk = s.room.Consoles:FindFirstChild("AVIATIONConsole")
		local box
		for _, room in Base.Rooms do
			box = if room.place == "CONTROL" then room.box else box
		end
		for _, p in desk:GetChildren() do
			for x = -1, 1, 2 do
				for y = -1, 1, 2 do
					for z = -1, 1, 2 do
						local corner = p.CFrame * V(p.Size.X / 2 * x, p.Size.Y / 2 * y, p.Size.Z / 2 * z)
						t.ok(corner.X > box.x0 and corner.X < box.x1 and corner.Z < box.z1, `{p.Name} is in the wall`)
						t.ok(corner.Z > 27.6, `{p.Name} is in the way`)
						t.ok(corner.Y >= Base.UP - 0.01 and corner.Y < Base.UP + 4.8, `{p.Name} is {corner.Y - Base.UP} up`)
					end
				end
			end
		end
	end)

	for _, count in { 1, 2, 4, 7 } do
		t.test(`whole assaults with a crew of {count}: live areas, room limits, partners, clocks`, function()
			local seen = { strikes = 0, pairs = 0, ghosts = 0, waves = 0 }
			for seed = 1, 30 do
				local s = setup(count, true, seed * 7919)
				local dice = {
					state = seed * 104729,
					NextNumber = function(self, low, high)
						self.state = (self.state * 48271) % 2147483647
						return (low or 0) + (self.state / 2147483647) * ((high or 1) - (low or 0))
					end,
				}
				function dice:NextInteger(low, high)
					return low + math.floor(self:NextNumber() * (high - low + 1))
				end
				-- Two in one game, so there are weak systems and areas to move on from.
				for _ = 1, 2 do
					assault(t, s, dice, count, 150, seen)
				end
			end
			t.ok(seen.strikes > 200, `only {seen.strikes} strikes`)
			t.ok(seen.waves > 5, `only {seen.waves} last waves`)
			t.ok(seen.ghosts > 0, "no false alarms")
			t.eq(seen.pairs > 0, count > 1, `{seen.pairs} for two`)
			for name in Base.Consoles do
				t.ok((seen[name] or 0) > 0, `never at {name}`)
			end
		end)
	end

	t.test("EON moves on with each phase, not at the first one", function()
		for seed = 1, 20 do
			local s = setup(2, true, seed)
			t.eq(s.round:GetAttribute("Fronts"), "[]")
			s.start()
			local first = s.round:GetAttribute("Fronts")
			t.eq(#s.read("Fronts"), 3)
			s.round:SetAttribute("Phase", 1)
			s.run(1)
			t.eq(s.round:GetAttribute("Fronts"), first, "moved as the fight began")
			for phase = 2, 4 do
				local before = s.round:GetAttribute("Fronts")
				s.round:SetAttribute("Phase", phase)
				s.run(0.25)
				t.ok(s.round:GetAttribute("Fronts") ~= before, `phase {phase}`)
				before = s.round:GetAttribute("Fronts")
				s.run(30)
				t.eq(s.round:GetAttribute("Fronts"), before, "moved by itself")
			end
			local last = s.round:GetAttribute("Fronts")
			s.Crisis.stop()
			s.round:SetAttribute("Phase", 0)
			s.start()
			t.ok(s.round:GetAttribute("Fronts") ~= last, "the next fight starts in the same place")
		end
	end)

	t.test("more or fewer people change the areas, a death does not", function()
		local s = setup(2, true)
		s.start()
		local before = s.round:GetAttribute("Fronts")
		s.crew[2].Character.Humanoid.Health = 0
		s.run(5)
		s.crew[2].Character.Humanoid.Health = 100
		s.run(20)
		t.eq(s.round:GetAttribute("Fronts"), before, "moved for a death")
		for index = 3, 5 do
			s.world.addPlayer("P" .. index, index)
		end
		s.run(10)
		t.eq(#s.read("Fronts"), 6, "a crew of five")
		while #s.world.players > 1 do
			table.remove(s.world.players)
		end
		s.run(10)
		t.eq(#s.read("Fronts"), 2, "left alone")
	end)

	t.test("the clock has the run in it", function()
		local s = setup(2, true)
		s.start()
		local plain = usualFor("Lockout", 2, 3)
		s.goTo(s.crew[1], "AIR")
		s.goTo(s.crew[2], "SILOS")
		local item = s.Crisis.force("Lockout", 3)
		t.ok(math.abs(item.seconds - plain) < 0.01, `standing at it: {item.seconds - plain}`)
		-- The one who is there is busy, so the other has to run.
		s.ask(s.crew[2], "Open", item.id)
		local other = s.Crisis.force("Breakers", 3)
		local run = Base.seconds(Base.standAt(Base.Consoles.AIR), Base.standAt(Base.Consoles.POWER))
		t.ok(math.abs(other.seconds - usualFor("Breakers", 2, 3) - run) < 0.01, `{other.seconds}, a run of {run}`)
		-- Nobody is near.
		s.Crisis.stop()
		s.start()
		for _, player in s.crew do
			s.put(player, V(0, 3, 900))
		end
		t.ok(math.abs(s.Crisis.force("Lockout", 3).seconds - plain - RUN_MOST) < 0.01, "at most seven")
	end)

	t.test("a game for two waits for the one who runs further", function()
		local s = setup(2, true)
		s.start()
		for _, player in s.crew do
			s.goTo(player, "AVIATION")
		end
		local item = s.Crisis.force("RadarTwo", 3)
		t.eq(item.site.name, "AVIATION")
		local run = Base.seconds(Base.standAt(Base.Consoles.AVIATION), Base.standAt(Base.Consoles[item.partner.name]))
		t.ok(math.abs(item.seconds - usualFor("RadarTwo", 2, 3) - math.min(run, RUN_MOST)) < 0.01, `a run of {run}`)
	end)

	t.test("alone: six seconds and the run, never less than today", function()
		for name in Base.Consoles do
			local s = setup(1, true)
			s.start()
			s.goTo(s.crew[1], name)
			local run = Base.seconds(Base.standAt(Base.Consoles[name]), Base.standAt(Base.Consoles.FOOD))
			local more = s.Crisis.force("Manifest", 3).seconds - usualFor("Manifest", 1, 3)
			t.ok(math.abs(more - math.max(0, math.min(run, RUN_MOST) - 2)) < 0.01, `{name}: {more} more, a run of {run}`)
		end
	end)

	t.test("a full room is left alone, until the last wave", function()
		local s = setup(1, true)
		s.start(5, 1, 0)
		local fronts = s.read("Fronts")
		local spots = {}
		for _, area in fronts do
			table.insert(spots, FLOOR[area])
			table.insert(spots, FLOOR[area] + V(1, 0, 0))
		end
		s.accidents(spots)
		s.run(40)
		t.eq(s.Crisis.count(), 0, "struck a full room")
		s.accidents({})
		s.run(2)
		t.eq(s.Crisis.count(), 1, "still waiting")
		s.accidents(spots)
		s.Crisis.surge(3, 2, 0)
		t.eq(s.Crisis.count(), 3, "the last wave")
	end)

	t.test("the last wave and a test strike find a console when no live area has one", function()
		for seed = 1, 20 do
			local s = setup(1, true, seed)
			s.start()
			s.Crisis.surge(3, 9, 0)
			t.eq(s.Crisis.count(), 9)
		end
		-- With no fight on at all, as the first easy console of a game.
		local s = setup(1, true)
		s.start(math.huge, 0, math.huge)
		t.eq(s.round:GetAttribute("Fronts"), "[]", "no fight yet")
		t.eq(s.round:GetAttribute("NextTarget"), "")
		for kind, name in { Lockout = "SILOS", Breakers = "POWER", Valves = "WATER", Manifest = "FOOD", Radar = "AVIATION" } do
			t.eq(s.Crisis.force(kind, 1).site.name, name)
		end
		s.run(5)
		t.eq(s.round:GetAttribute("Fronts"), "[]")
	end)

	t.test("every forced game for two gets its second console, in another room", function()
		for seed = 1, 20 do
			local s = setup(2, true, seed)
			s.start()
			for _, kind in { "Keys", "Disarm", "Faces", "Pump", "Shaft", "RadarTwo", "IsolateTwo", "OverrideTwo", "DecryptTwo", "BackupTwo", "ValvesTwo" } do
				local item = s.Crisis.force(kind, 3)
				t.eq(item.kind, kind)
				t.ok(item.partner, `{kind} alone`)
				checkPair(t, item)
				s.Crisis.stop()
				s.start()
			end
		end
	end)

	t.test("lost, held, taken back and scarred, on whatever level, live area or not", function()
		for kind, name in { Lockout = "SILOS", Breakers = "POWER", Valves = "WATER", Manifest = "FOOD", Radar = "AVIATION" } do
			local s = setup(2, true)
			s.start()
			local item = s.Crisis.force(kind, 3)
			s.run(item.seconds + 1)
			t.eq(s.read("Owned")[1], name)
			-- EON goes elsewhere. The crew may still come for this one.
			local tries = 0
			while table.find(s.read("Fronts"), Base.Consoles[name].area) and tries < 40 do
				tries += 1
				s.round:SetAttribute("Phase", 1 + tries % 4)
				s.run(0.25)
			end
			t.ok(tries < 40)
			local back = nil
			for _, other in s.Crisis.peek() do
				back = if other.isRetake then other else back
			end
			t.ok(back.site.prompt.Enabled, name)
			s.goTo(s.crew[1], name)
			s.ask(s.crew[1], "Open", back.id)
			s.run(3)
			s.ask(s.crew[1], "Win", back.id)
			t.eq(s.round:GetAttribute("Owned"), "[]", name)
			t.eq(s.read("Scarred")[1], name)
		end
	end)

	t.test("EON is shut out where it came in, whatever area is live", function()
		for name in Base.Consoles do
			local s = setup(2, true)
			s.start()
			local id = s.Crisis.order(name, 2, 45)
			local item = s.Crisis.peek()[1]
			t.eq(item.site.name, name)
			t.eq(item.seconds, 45)
			s.goTo(s.crew[1], name)
			s.ask(s.crew[1], "Open", id)
			s.run(3)
			s.ask(s.crew[1], "Win", id)
			t.ok(s.Crisis.wasCleared(id), name)
		end
	end)

	t.test("switched off: the old places, the old clocks, no areas", function()
		local OLD = {
			POWER = V(-15.779, 4.4, 8.882), WATER = V(61.4, 5.6, 9), FOOD = V(15.779, 4.4, 8.882),
			AVIATION = V(24.52, 4.4, -9.685), SILOS = V(0, 4.4, -23.6), COOLANT = V(-40.4, 5.6, -4),
			FUSES = V(40.4, 5.6, 14), RELAY = V(40.4, 5.6, -4), AIR = V(-27, 5.6, 32.4), DOORS = V(27, 5.6, 32.4),
		}
		local s = setup(2, false)
		for name, at in OLD do
			local marker = s.room.Consoles:FindFirstChild(name)
			t.ok((marker.Position - at).Magnitude < 0.02, `{name}: {marker.Position}`)
		end
		t.eq(s.room.Consoles:FindFirstChild("AVIATIONConsole"), nil, "a second desk")
		s.start(6, 6, 0)
		local spots = {}
		for _, at in FLOOR do
			for _ = 1, 3 do
				table.insert(spots, at)
			end
		end
		s.accidents(spots)
		for _, player in s.crew do
			s.put(player, V(0, 3, 900))
		end
		s.run(60)
		t.ok(s.Crisis.count() >= 3, "held back by a full room")
		t.eq(s.round:GetAttribute("Fronts"), "[]")
		-- 40 seconds, 6% off for level 3.
		s = setup(2, false)
		s.start()
		s.put(s.crew[1], V(0, 3, 900))
		t.ok(math.abs(s.Crisis.force("Lockout", 3).seconds - 40 * 0.94) < 0.01, "a run in the clock")
	end)
end
