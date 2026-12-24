--!nocheck
-- The pretend players of the three missions (src/shared/Hideouts.luau), on the real
-- rules and the real map numbers. tools/simulate_hideouts.luau prints how they do, and
-- tools/simulate_hunt.luau sends them out from a whole day.

local roblox = require("@lune/roblox")
local Pretend = require("../tests_pure/support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local world = Pretend.new(".")
world.services.Workspace:SetAttribute("WideMap", true)
local Hideouts = world.load("src/shared/Hideouts")
local MapPlan = world.load("src/shared/MapPlan")
local NestRules = world.load("src/shared/NestRules")

local Sim = {}

local function newRandom(seed)
	local state = (seed * 7919 + 13) % 2147483647
	return function(a, b)
		state = state * 48271 % 2147483647
		local x = state / 2147483647
		return if a then a + (b - a) * x else x
	end
end

-- `look` how far ahead they judge a light, `slip` how much they misjudge it. `guard`
-- seconds for one drone, `hurt` the health one costs them. `ram` how often a try at the
-- convoy lands, `try` seconds between two.
Sim.PLAYERS = {
	{ name = "new", look = 1.0, slip = 6, run = 17, guard = 6.5, hurt = 13, ram = 0.4, try = 8.5, react = 1 },
	{ name = "used to it", look = 1.8, slip = 3, run = 20, guard = 4.5, hurt = 7, ram = 0.6, try = 6.5, react = 0.6 },
	{ name = "good", look = 2.6, slip = 1, run = 23, guard = 3, hurt = 3.5, ram = 0.8, try = 5, react = 0.3 },
}

-- What stands in the way of a light at the station.
local place = MapPlan.PLACES.GUIDANCE
local frame = NestRules.frame(place)
local boxes = {}
for _, box in NestRules.boxes(place) do
	table.insert(boxes, { at = box.at:Inverse(), half = box.size / 2 })
end
local house = MapPlan.STATION_HOUSE
table.insert(boxes, { at = CFrame.new(house.x, house.tall / 2, house.z):Inverse(), half = Vector3.new(house.wide, house.tall, house.deep) / 2 })
function Sim.clear(from, to)
	for _, box in boxes do
		local a, b = box.at * from, box.at * to
		local step, t0, t1 = b - a, 0, 1
		for _, axis in { "X", "Y", "Z" } do
			local d = if math.abs(step[axis]) < 1e-6 then 1e-6 else step[axis]
			local u, v = (-box.half[axis] - a[axis]) / d, (box.half[axis] - a[axis]) / d
			t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
		end
		if t0 < t1 then
			return false
		end
	end
	return true
end
local clear = Sim.clear

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- SNEAK: from wall to wall, and wait there while a light is in the way ----------------

local function behind(index)
	local c = place.covers[index]
	local at = NestRules.coverFrame(c)
	-- On the far side from the machine.
	return flat((at * CFrame.new(0, 0, if (at * Vector3.new(0, 0, 2) - frame.Position).Magnitude > (at * Vector3.new(0, 0, -2) - frame.Position).Magnitude then 2.2 else -2.2)).Position)
end
local FRONT = flat(frame * Vector3.new(0, 0, -5))
Sim.WAYS = {
	jump = { start = Vector3.new(-489, 0, 330), steps = { behind(4), behind(2), FRONT } },
	round = { start = Vector3.new(-546, 0, 440), steps = { Vector3.new(-531, 0, 414), Vector3.new(-514, 0, 400), FRONT } },
}

-- Whether the light would be on somebody who runs from a to b now, as far as they can
-- tell: each lamp goes on round for `look` seconds, seen with an error.
local function looksFree(watch, a, b, who, random)
	local way = b - a
	local long = way.Magnitude
	for index, lamp in watch.lamps do
		local copy = table.clone(lamp)
		local slip = random(-who.slip, who.slip)
		local trial = { lamps = { copy }, alert = 0, stays = 0, isAlarm = true, pulled = watch.pulled, level = watch.level }
		for t = 0, math.min(long / who.run, who.look + 0.8), 0.2 do
			local at = a + (if long > 0.1 then way.Unit * math.min(long, t * who.run) else Vector3.zero)
			if (flat(copy.spot) - at).Magnitude < Hideouts.SNEAK.WIDE + 2 + slip and clear(copy.from, at + Vector3.new(0, 3, 0)) then
				return false
			end
			Hideouts.stepWatch(trial, 0.2, {}, clear)
		end
	end
	return true
end

-- How often a fight makes the machine shout for guards, and what it costs in health, by
-- how hard it is (tools/simulate_plugs.luau).
Sim.CALLS = { new = { 0.6, 0.85, 1, 1.5 }, ["used to it"] = { 0.15, 0.15, 0.2, 0.3 }, good = { 0.05, 0.05, 0.05, 0.1 } }
Sim.HURTS = { new = { 14, 19, 21, 25 }, ["used to it"] = { 3, 4, 5, 7 }, good = { 1, 1, 1, 3 } }

local function pullOf(fighter, index, fury, crew)
	local level = math.clamp(index + fury, 1, 4)
	return if fighter then fighter.pull[level] * (if crew > 1 then 0.75 else 1) else 2.5, level
end

-- `fighter` is that player in simulate_hunt.luau, with what a fight takes them.
function Sim.sneak(seed, who, way, plugs, level, fighter, fury, crew)
	local random = newRandom(seed)
	local watch = Hideouts.newWatch(level)
	for _ = 1, math.floor(random(0, 40) / 0.1) do
		Hideouts.stepWatch(watch, 0.1, {}, clear)
	end
	local route = Sim.WAYS[way]
	if way == "jump" then
		Hideouts.noise(watch, random(0.25, 0.5)) -- the landing, and the brakes
	end
	local at, clock, step, wait, goal, pulled, holdFor = route.start, 0, 1, random(0.5, 1.5), nil, 0, 0
	local DT = 0.1
	while clock < 150 do
		clock += DT
		if Hideouts.stepWatch(watch, DT, { at + Vector3.new(0, 3, 0) }, clear) == "Alarm" or watch.isAlarm then
			return { isSeen = true, seconds = clock, pulled = pulled }
		end
		local lit = nil
		for _, lamp in watch.lamps do
			if lamp.isWatching and Hideouts.isLit(lamp, at) and clear(lamp.from, at + Vector3.new(0, 3, 0)) then
				lit = lamp
			end
		end
		if goal then
			local left = goal - at
			at = if left.Magnitude <= who.run * DT then goal else at + left.Unit * who.run * DT
			if at == goal then
				goal, wait = nil, random(0.2, 0.8) * who.react
				step += 1
			end
		elseif lit then
			-- Out of it, away from its middle, after a moment.
			wait -= DT
			if wait <= -who.react * 0.5 then
				local out = at - flat(lit.spot)
				out = if out.Magnitude < 0.5 then Vector3.new(1, 0, 0) else out.Unit
				at += out * who.run * DT
			end
		elseif step > #route.steps then
			-- At the machine: a plug takes a while, and the light comes by.
			if (at - FRONT).Magnitude > 1 then
				if looksFree(watch, at, FRONT, who, random) then
					goal, step = FRONT, #route.steps
				end
				continue
			end
			holdFor += DT
			-- Half asleep, so a level easier.
			local need, hard = pullOf(fighter, pulled + 1, (fury or 0) - 1, crew or 1)
			if random() < Sim.CALLS[who.name][hard] / need * DT and Hideouts.noise(watch, Hideouts.SNEAK.CALL, Hideouts.SNEAK.CALL_STAYS) then
				return { isSeen = true, seconds = clock, pulled = pulled }
			end
			if holdFor >= need + 0.5 then
				holdFor = 0
				pulled += 1
				watch.pulled = pulled
				if Hideouts.noise(watch, Hideouts.SNEAK.PLUG, Hideouts.SNEAK.PLUG_STAYS) then
					return { isSeen = true, seconds = clock, pulled = pulled }
				elseif pulled >= plugs then
					return { isSeen = false, seconds = clock + 3, pulled = pulled }
				end
			elseif not looksFree(watch, at, at, who, random) and holdFor < need - 0.8 then
				-- Back behind the racks' corner until it has passed. What is loose stays so.
				holdFor *= 0.9
				goal, step = behind(2), #route.steps - 1
			end
		else
			wait -= DT
			if wait <= 0 then
				if looksFree(watch, at, route.steps[step], who, random) then
					goal = route.steps[step]
				else
					wait = 0.3 * who.react
				end
			end
		end
	end
	return { isSeen = false, isLate = true, seconds = clock, pulled = pulled }
end

-- HOLD: shoot what comes, the ones on the breaker first ---------------------------------

function Sim.hold(seed, who, plugs, guards, crew, fighter, fury)
	local random = newRandom(seed)
	local hold = Hideouts.newHold(plugs)
	Hideouts.throwBreaker(hold)
	local here = math.max(1, math.min(crew, 2)) -- a car holds two
	local health, up, jams, pulled, clock, pulling = 100 * here, 0, 0, 0, 0, 0
	local shotFor = 0
	local DT = 0.1
	while clock < 240 do
		clock += DT
		for _, event in Hideouts.stepHold(hold, DT, { inside = 1, up = up, jams = jams, pulled = pulled, guards = guards, crew = crew, isBusy = pulling > 0 }) do
			if event.kind == "Wave" then
				up = math.min(NestRules.MOST, up + event.size)
				jams += if event.jams then 1 else 0
			end
		end
		if up + jams > 0 then
			shotFor += DT * here * random(0.6, 1.4)
			local needed = who.guard * (if jams > 0 then 0.6 else 1)
			if shotFor >= needed then
				shotFor = 0
				if jams > 0 then
					jams -= 1
				else
					up -= 1
				end
			end
			if up > 0 then
				-- A few of their lines land. More of them do not aim at once alone.
				if random() < who.hurt / 18 / who.guard * DT * math.min(1.6, 0.7 + 0.2 * up) then
					health -= 18
				end
				if health <= 0 then
					return { isLost = true, seconds = clock, pulled = pulled }
				end
			end
		else
			health = math.min(100 * here, health + DT) -- the body mends itself
		end
		if hold.open > pulled and (up + jams == 0 or pulling > 0) then
			pulling += DT
			local need, hard = pullOf(fighter, pulled + 1, fury or 0, here)
			health -= (if fighter then Sim.HURTS[who.name][hard] else 0) / need * DT * random(0, 2)
			if random() < Sim.CALLS[who.name][hard] / need * DT then
				up = math.min(up + 1, 1 + here)
			end
			if health <= 0 then
				return { isLost = true, seconds = clock, pulled = pulled }
			elseif pulling >= need then
				pulling = 0
				pulled += 1
				if pulled >= plugs then
					return { isLost = false, seconds = clock + 3, pulled = pulled }
				end
			end
		end
	end
	return { isLost = true, seconds = clock, pulled = pulled }
end

-- CONVOY: catch up, ram, fall back, again -----------------------------------------------

function Sim.convoy(seed, who, crew, level)
	local random = newRandom(seed)
	local convoy = Hideouts.newConvoy(crew, level)
	Hideouts.hear(convoy)
	local clock, tryAt, hits = 0, 4 + who.try * random(0.6, 1.2), 0
	local DT = 0.1
	while true do
		clock += DT
		local event = Hideouts.stepConvoy(convoy, DT)
		if event == "Gone" then
			return { isGone = true, seconds = clock }
		elseif event == "Stops" then
			return { isGone = false, seconds = clock + 2 }
		end
		if convoy.stage == "Rolling" and clock >= tryAt then
			tryAt = clock + who.try * random(0.7, 1.4)
			if random() < who.ram then
				Hideouts.breakWheel(convoy)
			end
		end
		-- And from the other seat.
		if crew > 1 and convoy.stage == "Rolling" and random() < DT * 0.55 / who.guard then
			hits += Hideouts.CONVOY.HITS / 2
			if hits >= Hideouts.CONVOY.HITS then
				hits = 0
				Hideouts.breakWheel(convoy)
			end
		end
	end
end

return Sim
