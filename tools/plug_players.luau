--!nocheck
-- Pretend players for the ways to get a plug out of its box (src/shared/PlugWays.luau).
-- The rules are the game's own. The players run, jump and shoot at the game's own speeds.
-- How quickly they react and what they get wrong is a guess, so read what comes out for
-- its shape. tools/simulate_plugs.luau prints it, tools/simulate_hunt.luau goes by it and
-- tests_pure/plug_ways.spec.luau asks that every way can be won.
--
--   Players.play(way, level, crew, who, seed, room, isCheat)
--
-- `isCheat`: they do not play. They press and shoot everything there is as fast as they
-- can, or stand still and wait. That should not pay.

local roblox = require("@lune/roblox")
local Pretend = require("../tests_pure/support/roblox")
local world = Pretend.new(".")
local Ways = world.load("src/shared/PlugWays")
local CrewScale = world.load("src/shared/CrewScale")
local NestRules = world.load("src/shared/NestRules")
local V = roblox.Vector3.new
local FLAT = V(1, 0, 1)
local FRAME = 1 / 20
local RUN = 21 -- walking is 13, running 24
local GUARD_SHOT = 3.4 -- seconds between two shots of one guard
local GUARD_DAMAGE = NestRules.DAMAGE

local Players = { Ways = Ways }

-- `react` seconds to see something, `miss` how often they do not, `hits` a second on
-- something the size of a guard, `aim` seconds from one small target to the next, `mind`
-- how often they get it right when they have to watch, read or work something out, `dodge`
-- a guard's shot, `drive` how well they drive.
Players.WHO = {
	{ name = "new", react = 0.45, miss = 0.24, hits = 4.5, aim = 0.95, mind = 0.55, dodge = 0.45, drive = 0.6 },
	{ name = "used to it", react = 0.32, miss = 0.1, hits = 7, aim = 0.62, mind = 0.82, dodge = 0.75, drive = 0.85 },
	{ name = "good", react = 0.23, miss = 0.04, hits = 9, aim = 0.42, mind = 0.95, dodge = 0.9, drive = 1 },
}

local function newRandom(seed)
	local random, state = {}, seed % 2147483646 + 1
	function random:NextNumber(low, high)
		state = state * 48271 % 2147483647
		return (low or 0) + state / 2147483647 * ((high or 1) - (low or 0))
	end
	function random:NextInteger(low, high)
		return low + math.min(high - low, math.floor(random:NextNumber() * (high - low + 1)))
	end
	return random
end
Players.newRandom = newRandom

local function flat(a, b)
	return ((a - b) * FLAT).Magnitude
end

-- HOW EACH WAY IS PLAYED. `s` is the whole of it: fight, people, random, clock, who.
-- Each gets a person who is free, and says where they go and what they do there.
local PLAY = {}
Players.PLAY = PLAY

local function goTo(s, one, at)
	one.goal = V(at.X, 3, at.Z)
end
local function isAt(one, at, reach)
	return flat(one.at, at) <= reach
end
local function chance(s, p)
	return s.random:NextNumber() < p
end
Players.goTo, Players.isAt, Players.chance, Players.flat = goTo, isAt, chance, flat

function PLAY.Bolts(s, one)
	if one.id ~= 1 and #s.guards > 0 then
		return
	end
	local fight = s.fight
	goTo(s, one, V(-3 + one.id * 2, 0, -9))
	if one.id ~= 1 then
		return
	end
	if fight.phase == "Show" and s.shownAt ~= fight.from then
		s.shownAt = fight.from
		-- More eyes see more of it.
		local each = s.who.mind - 0.05 * (#fight.order - 3)
		local p = 1 - (1 - each) ^ math.min(s.crew, 2)
		s.knows = if s.isCheat then false else chance(s, p)
		s.slip = s.random:NextInteger(1, math.max(1, #fight.order - 1))
		one.nextAt = 0
	elseif fight.phase == "Shoot" and s.clock >= (one.nextAt or 0) and not one.isBusy then
		if one.gotWas ~= fight.got and (one.nextAt or 0) > 0 then
			one.gotWas = fight.got
		end
		local pick = fight.order[fight.got + 1]
		if s.isCheat then
			pick = s.random:NextInteger(1, #fight.order)
		elseif not s.knows and fight.got + 1 == s.slip then
			pick = fight.order[#fight.order]
		end
		s.shoot(one, `Bolt{pick}`, 1)
		one.nextAt = s.clock + (if s.isCheat then 0.15 else s.who.aim * s.random:NextNumber(0.8, 1.4))
	end
end

function PLAY.Tow(s, one)
	local fight, car = s.fight, s.car
	if one.id ~= 1 then
		goTo(s, one, V(-4 + one.id * 3, 0, -12))
		return
	end
	if fight.isHooked then
		if not one.isIn then
			goTo(s, one, car.at)
			if isAt(one, car.at, 7) then
				one.isIn = s.clock + 1.2
			end
			return
		end
		if s.clock < one.isIn then
			return
		end
		one.isSeated = true
		one.at = car.at
		-- Back up for slack once it was not enough, or at once if they know.
		if not s.tries then
			s.tries = 0
			s.backTo = if chance(s, s.who.mind) then 9 else nil
		end
		if s.backTo then
			car.speed = V(0, 0, 1) * 18
			if flat(car.at, V(0, 0, 0)) <= s.backTo then
				s.backTo = nil
				car.speed = V(0, 0, 0)
			end
		elseif fight.isTight then
			s.tries += 1
			car.speed = V(0, 0, 0)
			s.backTo = if chance(s, s.who.drive) then 9 else 16
		else
			car.speed -= V(0, 0, 1) * 42 * s.who.drive * FRAME
		end
		local away = flat(car.at + car.speed * FRAME, V(0, 0, 0))
		if away > fight.rope then
			car.at = V(0, 2, -fight.rope)
		else
			car.at += car.speed * FRAME
		end
		return
	end
	if fight.holder == one.id then
		goTo(s, one, car.at)
	else
		one.isIn, one.isSeated = nil, false
		goTo(s, one, V(0, 0, -5))
		if isAt(one, V(0, 0, -2), 6) then
			s.press(one, "Hook")
		end
	end
end

function PLAY.Crossfire(s, one)
	-- The first stands there. The others leave that one alone and wait.
	goTo(s, one, if one.id == 1 then V(0, 0, -6) else V(-10, 0, -10))
end

function PLAY.Liar(s, one)
	local fight = s.fight
	if one.id > 2 then
		goTo(s, one, V(-6 + one.id * 3, 0, -10))
		return
	end
	if one.id == 2 then
		goTo(s, one, V(0, 0, -11)) -- reads the lamps
		return
	end
	if s.isCheat then
		for index, state in fight.cables do
			if state ~= "Cut" then
				local at = Ways.CABLE_AT[index]
				goTo(s, one, at + V(0, 0, -2))
				if isAt(one, at, 4) then
					s.press(one, `Cable{index}`)
				end
				return
			end
		end
		return
	end
	local live = Ways.liveCable(fight)
	if s.live ~= live or s.doneWas ~= fight.done or s.shutWas ~= fight.shutTo then
		s.live, s.doneWas, s.shutWas = live, fight.done, fight.shutTo
		s.pick, s.heardAt = nil, nil
	end
	if not s.pick then
		goTo(s, one, V(0, 0, -7))
		if fight.talksTo > fight.clock and s.heardAt ~= fight.talksTo then
			s.heardAt = fight.talksTo
			s.looks = (s.looks or 0) + 1
			local p = s.who.mind * (if fight.level >= 2 then 0.6 else 0.85)
			p = 1 - (1 - p) ^ math.min(2, s.crew)
			if chance(s, p) then
				s.pick = live
			elseif chance(s, 0.3 * (1 - s.who.mind)) then
				local list = {}
				for index, state in fight.cables do
					if state == "Dead" then
						table.insert(list, index)
					end
				end
				s.pick = list[s.random:NextInteger(1, math.max(1, #list))]
			end
			one.nextAt = s.clock + s.who.react * 2
		end
	elseif s.clock >= (one.nextAt or 0) then
		local at = Ways.CABLE_AT[s.pick]
		goTo(s, one, at + V(0, 0, -2))
		if isAt(one, at, 4) then
			s.press(one, `Cable{s.pick}`)
			s.pick = nil
		end
	end
end

function PLAY.Arms(s, one)
	local fight = s.fight
	local home = V(-3 + one.id * 2.5, 0, -6.5)
	if not one.stepTo or s.clock > one.stepTo then
		goTo(s, one, home)
	end
	for _, arm in fight.arms do
		local key = arm.name .. arm.mood .. arm.from
		if arm.mood == "Tell" and arm.name == "High" and arm.isSet and arm.target == one.id and one.saw ~= key and s.fight.clock > arm.from + (arm.ends - arm.from) * 0.22 + s.who.react then
			one.saw = key
			if not chance(s, s.who.miss) then
				one.stepTo = s.clock + 0.9
				goTo(s, one, one.at + V(if chance(s, 0.5) then 5 else -5, 0, -1))
			end
		elseif arm.mood == "Swing" and arm.name == "Low" and one.saw ~= key then
			one.saw = key
			if not chance(s, s.who.miss) then
				local pass = (arm.ends - arm.from) * Ways.passes(one.at)
				one.jumpAt = s.clock + math.max(0.02, pass - 0.24 + s.random:NextNumber(-1, 1) * (0.05 + s.who.react * 0.25))
			end
		end
	end
	if one.isBusy then
		return
	end
	for _, arm in fight.arms do
		if arm.mood == "Tell" or arm.mood == "Swing" then
			if fight.clock > arm.from + s.who.react then
				-- A hub is about as big as a guard, and it is near.
				s.stream(one, arm.name)
			end
			break
		end
	end
end

function PLAY.Light(s, one)
	local fight = s.fight
	local light = fight.light
	-- The next switch that nobody else has picked.
	local taken = {}
	for _, other in s.people do
		if other ~= one and other.switch then
			taken[other.switch] = true
		end
	end
	if one.switch and fight.pressed[one.switch] then
		one.switch = nil
	end
	if not one.switch then
		local best, least = nil, math.huge
		for index, at in fight.switches do
			if not fight.pressed[index] and not taken[index] and flat(one.at, at) < least then
				best, least = index, flat(one.at, at)
			end
		end
		one.switch = best
	end
	local at = if one.switch then fight.switches[one.switch] else nil
	-- Whoever does not care about the light stands there and waits for the power.
	local goal = if at then at * 1.06 else one.at
	if not s.isCheat and light.mood ~= "Blind" then
		if one.lightWas ~= light.from then
			one.lightWas = light.from
			one.isBlind = chance(s, s.who.miss * 0.8)
		end
		if not one.isBlind then
			-- Would it come over here, or over there, before they are done?
			local function isHot(spot, from, seconds)
				for step = 0, 6 do
					local t = from + (seconds - from) * step / 6
					local where = if light.mood == "Look" then light.b else Ways.lightAt(light, fight.clock + t)
					if flat(where, spot) < light.radius + 1.6 then
						return true
					end
				end
				return false
			end
			local way = if at then flat(one.at, at) / RUN else 0
			if not at or fight.isSettling or isHot(at, math.max(0, way - 0.2), way + 0.25) then
				-- A few steps outside of where it goes.
				goal = if at then at + (at * FLAT).Unit * 7.5 else one.at
			end
			if isHot(one.at, 0, 0.6) then
				local off = (one.at - Ways.lightAt(light, fight.clock)) * FLAT
				local along = (light.b - light.a) * FLAT
				local side = if along.Magnitude > 1 then V(-along.Z, 0, along.X).Unit else V(0, 0, -1)
				goal = one.at + (if off:Dot(side) >= 0 then side else -side) * 8
			end
		end
	end
	goTo(s, one, goal)
	if at and isAt(one, at, 5) then
		s.press(one, `Switch{one.switch}`)
	end
end

function PLAY.Battery(s, one)
	local fight = s.fight
	if fight.holder == one.id then
		goTo(s, one, V(0, 0, -4))
		return
	end
	if fight.held then
		goTo(s, one, V(-4 + one.id * 2, 0, -8))
		return
	end
	s.checked = s.checked or {}
	local known, unknown
	for index, item in fight.batteries do
		if not item.isGone then
			if s.checked[index] == true then
				known = index
			elseif s.checked[index] == nil and (not unknown or flat(one.at, item.at) < flat(one.at, fight.batteries[unknown].at)) then
				local isTaken = false
				for _, other in s.people do
					isTaken = isTaken or (other ~= one and other.looksAt == index)
				end
				unknown = if isTaken then unknown else index
			end
		end
	end
	local pick = known or unknown
	if not pick then
		table.clear(s.checked)
		return
	end
	one.looksAt = pick
	local at = fight.batteries[pick].at
	goTo(s, one, at)
	if isAt(one, at, 4) then
		if s.checked[pick] == true or s.isCheat then
			s.press(one, `Battery{pick}`)
		elseif not one.readTo or one.readTo[1] ~= pick then
			one.readTo = { pick, s.clock + s.who.react * 2 }
		elseif s.clock >= one.readTo[2] then
			one.looksAt, one.readTo = nil, nil
			-- New ones do not always look at the gauge.
			s.checked[pick] = if chance(s, s.who.mind) then fight.batteries[pick].isFull else true
		end
	end
end

-- THE THREE OF PlugMore.luau (and none of them, for an older game without)
local _, More = pcall(world.load, "src/shared/PlugMore")
Players.More = More

function PLAY.Breakers(s, one)
	local fight, more = s.fight, s.fight.more
	local round = fight.done * 1000 + math.floor(fight.shutTo * 10)
	if s.roundWas ~= round then
		-- A new one: read what they say, read the meter, add it up. More heads are quicker.
		s.roundWas = round
		local slow = (1.5 + #more.amps * 0.5) * (1.9 - s.who.mind) / (1 + 0.25 * math.min(3, s.crew - 1))
		s.readyAt = math.max(fight.shutTo, s.clock) + (if s.isCheat then 0 else slow * s.random:NextNumber(0.7, 1.4))
		s.plan = nil
	end
	if s.isCheat then
		if one.id == 1 and s.clock > (one.nextAt or 0) then
			local index = s.random:NextInteger(1, #more.amps)
			one.nextAt = s.clock + 0.35
			s.press(one, `Breaker{index}`)
		end
		return
	end
	if s.clock < s.readyAt or s.clock < fight.shutTo then
		goTo(s, one, V(-3 + one.id * 1.5, 0, -6))
		return
	end
	if not s.plan then
		s.plan = {}
		for mask = 1, 2 ^ #more.amps - 1 do
			local sum, list = 0, {}
			for index, amp in more.amps do
				list[index] = bit32.btest(mask, 2 ^ (index - 1))
				sum += if list[index] then amp else 0
			end
			if sum == more.target then
				s.plan = list
				break
			end
		end
		if not chance(s, 1 - (1 - s.who.mind) * 0.6) then
			local index = s.random:NextInteger(1, #more.amps)
			s.plan[index] = not s.plan[index]
			s.fixAt = s.clock + 4
		end
	elseif s.fixAt and s.clock > s.fixAt then
		s.fixAt, s.roundWas = nil, nil -- that was not it: once more
	end
	local pick, least = nil, math.huge
	for index, isDown in more.on do
		if isDown ~= s.plan[index] then
			local at = More.BREAKER_AT[index]
			local isTaken = false
			for _, other in s.people do
				isTaken = isTaken or (other ~= one and other.takes == index)
			end
			if not isTaken and flat(one.at, at) < least then
				pick, least = index, flat(one.at, at)
			end
		end
	end
	one.takes = pick
	if pick then
		local at = More.BREAKER_AT[pick]
		goTo(s, one, V(at.X, 0, -5))
		if isAt(one, at, 4) and s.clock >= (one.nextAt or 0) then
			s.press(one, `Breaker{pick}`)
			one.nextAt = s.clock + 0.35 + s.who.react * 0.5
		end
	end
end

function PLAY.Mirrors(s, one)
	local fight, more = s.fight, s.fight.more
	if more.phase ~= "Dark" then
		-- Out of its way, for those who have worked out where it goes, or look at it.
		if one.duckWas ~= more.from0 and more.phase == "Charge" then
			one.duckWas = more.from0
			one.goesOut = chance(s, 1 - (1 - s.who.mind) * 0.7)
			if one.goesOut then
				local path = More.trace(more)
				local best, most = one.at, -1
				for turn = 0, 11 do
					for _, far in { 4, 8 } do
						local at = one.at + V(math.cos(turn * math.pi / 6), 0, math.sin(turn * math.pi / 6)) * far
						local least = math.huge
						for index = 2, #path do
							local way, to = (path[index] - path[index - 1]) * FLAT, (at - path[index - 1]) * FLAT
							local share = math.clamp(to:Dot(way) / math.max(0.01, way:Dot(way)), 0, 1)
							least = math.min(least, (to - way * share).Magnitude)
						end
						if at.Z < -2.5 and math.min(least, 3) - far * 0.05 > most then
							best, most = at, math.min(least, 3) - far * 0.05
						end
					end
				end
				goTo(s, one, best)
			end
		end
		return
	end
	if s.darkWas ~= more.from0 then
		s.darkWas = more.from0
		s.todo = {}
		if s.isCheat then
			for index in more.posts do
				s.todo[index] = chance(s, 0.5)
			end
		else
			-- The ways that do it, and the one that asks for the least.
			local goal, least = nil, math.huge
			for mask = 0, 2 ^ #more.posts - 1 do
				local turned, unlike = {}, 0
				for index in more.posts do
					turned[index] = bit32.btest(mask, 2 ^ (index - 1))
					unlike += if turned[index] ~= more.turned[index] then 1 else 0
				end
				local _, isIn = More.trace(more, turned)
				if isIn and unlike < least then
					goal, least = turned, unlike
				end
			end
			local knows = chance(s, 1 - (1 - s.who.mind) ^ (if s.crew > 1 then 1.6 else 1))
			for index in more.posts do
				-- Without the whole of it they get some of it right.
				s.todo[index] = (goal[index] ~= more.turned[index]) ~= (not knows and chance(s, 0.35))
			end
		end
		s.readyAt = s.clock + (if s.isCheat then 0 else math.min(2.2, (0.5 + 0.25 * #more.posts) * (1.9 - s.who.mind)))
	end
	if s.clock < s.readyAt then
		return
	end
	local pick, least = nil, math.huge
	for index, post in more.posts do
		if s.todo[index] then
			local isTaken = false
			for _, other in s.people do
				isTaken = isTaken or (other ~= one and other.takes == index and s.todo[index])
			end
			local at = More.cellAt(more, post.x, post.z)
			if not isTaken and flat(one.at, at) < least then
				pick, least = index, flat(one.at, at)
			end
		end
	end
	one.takes = pick
	if pick then
		local post = more.posts[pick]
		local at = More.cellAt(more, post.x, post.z)
		goTo(s, one, at + V(1.6, 0, -1.6))
		if isAt(one, at, 4) and s.clock >= (one.nextAt or 0) and s.press(one, `Mirror{pick}`) then
			s.todo[pick] = false
			one.nextAt = s.clock + 0.3 + s.who.react * 0.5
		end
	end
end

function PLAY.Shutters(s, one)
	local fight, more = s.fight, s.fight.more
	local first = More.slitAt(more.slits[1], fight.clock + 0.25)
	local way = first
	if more.slits[2] then
		local second = More.slitAt(more.slits[2], fight.clock + 0.25)
		way = (first + second) / 2
	end
	-- The first follows the slit, the others spread out and wait for it.
	if s.isCheat then
		way = 0
	elseif one.id > 1 then
		way = -50 + 100 * (one.id - 1) / s.crew
	end
	if more.tell and one.tellWas ~= more.tell then
		one.tellWas = more.tell
		one.hides = not s.isCheat and not chance(s, s.who.miss * 1.6)
	end
	if more.tell and one.hides and More.isOpen(more, more.tell, one.at) then
		way += if way > 0 then -70 else 70
	end
	goTo(s, one, V(math.sin(math.rad(way)), 0, -math.cos(math.rad(way))) * 9)
	local isOpen = More.isOpen(more, fight.clock, one.at)
	if isOpen ~= one.sawOpen then
		one.sawOpen = isOpen
		one.sawAt = s.clock + s.who.react
	end
	-- They stop a moment too late as well.
	local isFiring = if s.clock >= (one.sawAt or 0) then isOpen else not isOpen
	if (isFiring or s.isCheat) and not (more.tell and one.hides) then
		one.shotFor = (one.shotFor or 0) + FRAME
		Ways.shoot(fight, "Core", s.who.hits * FRAME, {}, s.events, one.at, one.id)
	end
end

-- ONE GO --------------------------------------------------------------------------------------

function Players.play(way, level, crew, who, seed, room, isCheat)
	local random = newRandom(seed)
	local fight = Ways.new(way, level, crew, room or 16, random)
	local s = { fight = fight, random = random, crew = crew, who = who, clock = 0, guards = {}, isCheat = isCheat, calls = 0, hurt = 0 }
	s.people = {}
	for index = 1, crew do
		s.people[index] = { id = index, at = V(-3 + index * 1.5 % 6, 3, -5), health = 100 }
	end
	s.car = { at = V(0, 2, -30), speed = V(0, 0, 0) }
	local events = {}
	s.events = events
	local function bodies()
		local list = {}
		for _, one in s.people do
			if one.health > 0 and not one.isSeated then
				table.insert(list, { id = one.id, at = one.at, lag = 0.06, isHidden = false })
			end
		end
		return list
	end
	function s.press(one, key)
		return Ways.press(fight, one.id, key, events)
	end
	function s.shoot(one, key, much)
		one.shotAt = s.clock
		return Ways.shoot(fight, key, much, bodies(), events)
	end
	-- The trigger held down on something.
	function s.stream(one, key)
		Ways.shoot(fight, key, who.hits * FRAME, bodies(), events)
	end
	local function take(one, damage)
		one.health -= damage
		s.hurt += damage
	end
	local most = NestRules.hits(crew)
	while s.clock < 200 and not fight.isFree do
		s.clock += FRAME
		local up = 0
		for _, one in s.people do
			up += if one.health > 0 then 1 else 0
		end
		if up == 0 then
			return { isOut = false, isDead = true, seconds = s.clock, hurt = s.hurt, calls = s.calls, down = crew }
		end
		-- The guards shoot, and somebody has to shoot them.
		for _, guard in s.guards do
			if s.clock >= guard.nextAt then
				guard.nextAt = s.clock + GUARD_SHOT * random:NextNumber(0.8, 1.2)
				local prey = s.people[random:NextInteger(1, crew)]
				if way == "Crossfire" and random:NextNumber() < 0.6 then
					prey = s.people[1]
				end
				if prey.health > 0 then
					if not prey.isSeated and not (random:NextNumber() < who.dodge) then
						take(prey, GUARD_DAMAGE)
					end
					if way == "Crossfire" and prey.id == 1 and isAt(prey, V(0, 0, -6), 3) and random:NextNumber() < 0.7 then
						Ways.guardShot(fight, V(random:NextNumber(-8, 8), 10, -24), prey.at, events)
					end
				end
			end
		end
		for _, one in s.people do
			one.isBusy = false
			if one.health <= 0 or one.isSeated or #s.guards == 0 or isCheat then
				continue
			end
			-- Alone the guards come first. In a crew the first goes on, and the others shoot.
			local isMine = if crew == 1 then way ~= "Crossfire" or #s.guards > 1 else one.id ~= 1 and (way ~= "Crossfire" or #s.guards > 1)
			if isMine and fight.holder ~= one.id then
				local guard = s.guards[1]
				if s.clock > guard.cameAt + 1.2 then
					one.isBusy = true
					guard.hits += who.hits * FRAME
					if guard.hits >= most then
						table.remove(s.guards, 1)
					end
				end
			end
		end
		for _, one in s.people do
			if one.health > 0 and not (one.isBusy and way ~= "Arms") then
				PLAY[way](s, one)
			end
			if one.health > 0 and one.goal and not one.isSeated then
				local to = (one.goal - one.at) * FLAT
				local pace = RUN * (if fight.holder == one.id then (if way == "Tow" then 0.85 else 0.62) else 1)
				local step = math.min(to.Magnitude, pace * FRAME)
				local y = 3
				if one.jumpAt and s.clock >= one.jumpAt then
					local t = s.clock - one.jumpAt
					y = 3 + math.max(0, 50 * t - 98.1 * t * t)
					if t > 0.52 then
						one.jumpAt = nil
					end
				end
				one.at = V(one.at.X, 3, one.at.Z) + (if to.Magnitude > 0.05 then to.Unit * step else V(0, 0, 0))
				one.at = V(one.at.X, y, one.at.Z)
			end
		end
		for _, event in Ways.step(fight, FRAME, { bodies = bodies(), car = s.car, guards = #s.guards }) do
			table.insert(events, event)
		end
		for _, event in events do
			if event.kind == "Hit" then
				for _, one in s.people do
					if one.id == event.id then
						take(one, event.damage)
					end
				end
			elseif event.kind == "Call" then
				for _ = 1, event.count do
					if #s.guards < 1 + crew then
						s.calls += 1
						table.insert(s.guards, { hits = 0, cameAt = s.clock + 0.6, nextAt = s.clock + 2.6 + random:NextNumber(0, 1.5) })
					end
				end
			end
		end
		table.clear(events)
	end
	local down = 0
	for _, one in s.people do
		down += if one.health <= 0 then 1 else 0
	end
	return { isOut = fight.isFree, isBurnt = (fight.tried or fight.clock) >= Ways.BURNS_OUT or fight.clock >= (Ways.BURNS_OUT_IDLE or 1000), seconds = s.clock, hurt = s.hurt, calls = s.calls, down = down }
end

-- Many goes: how often it came out, seconds (the middle one and the slow end), and what it cost.
function Players.many(way, level, crew, who, runs, room, isCheat)
	local won, burnt, hurt, calls, down, list = 0, 0, 0, 0, 0, {}
	for run = 1, runs do
		local r = Players.play(way, level, crew, who, run * 7907 + level * 131 + crew, room, isCheat)
		won += if r.isOut and not r.isBurnt then 1 else 0
		burnt += if r.isBurnt then 1 else 0
		hurt += r.hurt
		calls += r.calls
		down += r.down
		if r.isOut then
			table.insert(list, r.seconds)
		end
	end
	table.sort(list)
	return {
		won = won / runs,
		burnt = burnt / runs,
		middle = list[math.max(1, math.floor(#list * 0.5))] or 0,
		slow = list[math.max(1, math.floor(#list * 0.9))] or 0,
		hurt = hurt / runs / crew,
		calls = calls / runs,
		down = down / runs,
	}
end

return Players
