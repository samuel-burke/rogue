--!nocheck
-- Plays the three plug fights (src/shared/PlugRules.luau) hundreds of times with
-- pretend players: how long does one take, and how much does it hurt?
--
--   lune run tools/simulate_plugs            all three
--   lune run tools/simulate_plugs EYES       only that one
--
-- The rules are the real ones, and the players run, jump and step aside at Roblox's
-- own speeds. How quickly they react and what they get wrong is a guess, so read it
-- for the shape. What it feels like is for Studio.

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Pretend = require("../tests_pure/support/roblox")
local world = Pretend.new(".")
local Rules = world.load("src/shared/PlugRules")
local V = roblox.Vector3.new
local FRAME = 1 / 30
local WALK = 16

-- `react` seconds to see something, `miss` how often they do not, `off` how far a jump
-- is out, `bold` whether they hold on while they dodge, `clever` how often they know
-- that it lies and how the live cable looks, `guard` seconds to shoot one down, `graze`
-- how often it hits them first.
local PLAYERS = {
	{ name = "new", react = 0.42, miss = 0.24, off = 0.16, bold = 0.25, clever = 0.3, guard = 6.5, graze = 0.6 },
	{ name = "used to it", react = 0.3, miss = 0.1, off = 0.09, bold = 0.7, clever = 0.85, guard = 4.5, graze = 0.3 },
	{ name = "good", react = 0.22, miss = 0.03, off = 0.05, bold = 1, clever = 1, guard = 3, graze = 0.12 },
}

local function newRandom(seed)
	local random, state = {}, seed % 2147483646 + 1
	function random:NextNumber(low, high)
		state = state * 48271 % 2147483647
		return (low or 0) + state / 2147483647 * ((high or 1) - (low or 0))
	end
	function random:NextInteger(low, high)
		return low + math.floor(random:NextNumber() * (high - low + 1))
	end
	return random
end

local HOME = { STRIKE = V(4.1, 3, -5.4), RADAR = V(0, 3, -5.4), COMMS = V(-4.1, 3, -5.4) }

local function play(plug, level, crew, who, seed)
	local random = newRandom(seed)
	local fight = Rules.new(plug, level, crew, random)
	local home = HOME[plug]
	local people = {}
	for index = 1, crew do
		-- The first pulls. The others stand further out, shoot the guards, and now and
		-- then an arm or the eye.
		people[index] = { id = index, at = if index == 1 then home + V(0, 0, -8) else V(-6 + index * 4, 3, -19), jumpAt = nil, goal = nil, health = 100, busyTo = 0, freeAt = 0, heard = 0 }
	end
	local me = people[1]
	me.goal = home
	local clock, hurt, calls = 0, 0, 0
	local plan = {} -- { at, fn }
	local function later(seconds, fn)
		table.insert(plan, { at = clock + seconds, fn = fn })
	end
	local cable = nil
	local letGoTo = 0
	while clock < 120 do
		clock += FRAME
		for index = #plan, 1, -1 do
			if clock >= plan[index].at then
				table.remove(plan, index).fn()
			end
		end
		-- The light: out of its way, and back.
		if plug == "RADAR" then
			local light = fight.light
			local at = Rules.lightAt(light, fight.clock)
			local isIn = Rules.isLit(light) and light.mood ~= "Red"
			if isIn and light.mood == "Sweep" and not me.isBlindTo then
				local ahead = Rules.lightAt(light, fight.clock + who.react + 0.45)
				local isNear = math.min(math.abs(at.X - home.X), math.abs(ahead.X - home.X)) < light.radius + 0.8 or (at.X - home.X) * (ahead.X - home.X) < 0
				if isNear then
					local z = at.Z - light.radius - (if who.bold > 0.5 then 0.7 else 2.5)
					me.goal = V(home.X, 3, math.min(home.Z, z))
				else
					me.goal = home
				end
			elseif light.mood == "Turn" or light.mood == "Blind" or light.mood == "Red" then
				me.goal = if light.mood == "Red" and me.goal ~= home then me.goal else home
			end
		end
		local bodies = {}
		for _, one in people do
			if one.health > 0 then
				if one.goal then
					local way = (one.goal - one.at) * V(1, 0, 1)
					local far = math.min(way.Magnitude, WALK * FRAME)
					if way.Magnitude > 0.05 then
						one.at += way.Unit * far
					end
				end
				local y = 3
				if one.jumpAt then
					local t = clock - one.jumpAt
					y = 3 + math.max(0, 50 * t - 98.1 * t * t)
					if t > 0.52 then
						one.jumpAt = nil
					end
				end
				one.at = V(one.at.X, y, one.at.Z)
				local holds = nil
				if one == me and clock >= me.busyTo and clock >= letGoTo and not Rules.isShut(fight) then
					if not fight.isOpen then
						holds = if (one.at - Rules.PLUG_AT[plug]).Magnitude <= Rules.REACH then "Plug" else nil
					elseif cable and (one.at - Rules.CABLES[cable] - V(0, 2, 0)).Magnitude <= Rules.CABLE_REACH then
						holds = cable
					end
				end
				table.insert(bodies, { id = one.id, at = one.at, holds = holds, lag = 0.05, isHidden = false })
			end
		end
		local events = Rules.step(fight, FRAME, bodies)
		local index = 1
		while index <= #events do
			local e = events[index]
			index += 1
			if e.kind == "Out" then
				return { isOut = true, seconds = clock, hurt = hurt, calls = calls }
			elseif e.kind == "Hit" then
				if e.id == 1 then
					hurt += e.damage
				end
			elseif e.kind == "Call" then
				calls += e.count
				for _ = 1, e.count do
					if crew == 1 then
						me.busyTo = math.max(me.busyTo, clock + 1) + who.guard
						hurt += if random:NextNumber() < who.graze then 18 else 0
					elseif random:NextNumber() < who.graze * 0.35 then
						hurt += 18
					end
				end
			elseif e.kind == "Arm" and e.arm.mood == "Tell" and e.arm.isSet and e.arm.target == 1 and e.arm.name == "High" then
				if random:NextNumber() > who.miss then
					later(who.react + 0.12, function()
						if random:NextNumber() > who.bold then
							letGoTo = clock + 1.3
						end
						local side = if random:NextNumber() < 0.5 then 1 else -1
						me.goal = V(math.clamp(me.at.X + side * 4.6, -1.5, 9), 3, me.at.Z - 1)
						later(1.3, function()
							me.goal = home
						end)
					end)
				end
			elseif e.kind == "Arm" and e.arm.mood == "Swing" and e.arm.name == "Low" then
				if random:NextNumber() > who.miss then
					local arm = e.arm
					local pass = (arm.ends - arm.from) * Rules.passes(me.at)
					later(math.max(0.05, pass - 0.24 + random:NextNumber(-1, 1) * who.off * 1.6), function()
						me.jumpAt = me.jumpAt or clock
					end)
				end
			elseif e.kind == "Light" and fight.light.mood == "Look" then
				if random:NextNumber() > who.miss then
					later(who.react + 0.2, function()
						if random:NextNumber() > who.bold then
							letGoTo = clock + 1.6
						end
						me.goal = V(me.at.X + (if random:NextNumber() < 0.5 then 5.6 else -5.6), 3, me.at.Z)
					end)
				end
			elseif e.kind == "Light" and fight.light.mood == "Sweep" then
				me.isBlindTo = random:NextNumber() < who.miss
			elseif e.kind == "Open" then
				me.goal = V(-4.1, 3, -9)
			elseif e.kind == "Shout" and not (cable and fight.cables[cable].state == "Live") then
				local live = Rules.liveCable(fight)
				me.heard += 1
				me.isClever = if me.isClever == nil then random:NextNumber() < who.clever else me.isClever
				local wait = who.react * 3 + (if level >= 2 then 0.8 else 0.3)
				later(wait, function()
					if me.isClever then
						cable = live
					elseif me.heard == 1 and random:NextNumber() < 0.35 then
						cable = e.shout.cable -- does what it is told
					else
						-- One that it has not named, once they know better.
						local list = {}
						for number, one in fight.cables do
							if (one.state == "Dead" or one.state == "Live") and not fight.said[number] then
								table.insert(list, number)
							end
						end
						cable = if #list > 0 and #list <= 2 then list[random:NextInteger(1, #list)] else nil
					end
					if cable then
						me.goal = Rules.CABLES[cable] + V(0, 3, 2.4)
					end
				end)
			elseif e.kind == "Jumped" then
				cable, me.heard = nil, 0
			elseif e.kind == "Wrong" then
				cable = nil
				me.isClever = me.isClever or random:NextNumber() < 0.5
			end
			-- A friend with a gun.
			if crew > 1 and (e.kind == "Arm" and e.arm.mood == "Tell" and not (e.arm.name == "High" and e.arm.isSet) or e.kind == "Light" and fight.light.mood == "Sweep") and random:NextNumber() < 0.5 then
				later(who.react + 1, function()
					local more = {}
					if plug == "STRIKE" then
						Rules.shootArm(fight, e.arm.name, 4, more)
					else
						Rules.shootEye(fight, 2, 4, more)
					end
				end)
			end
		end
	end
	return { isOut = false, seconds = clock, hurt = hurt, calls = calls }
end

local RUNS = 150
print(string.format("%-11s %-5s %-6s %5s %8s %6s %6s %6s", "player", "crew", "plug", "level", "seconds", "slow", "hurt", "calls"))
for _, who in PLAYERS do
	for _, crew in { 1, 2 } do
		for _, plug in if process.args[1] then { process.args[1] } else { "STRIKE", "RADAR", "COMMS" } do
			for level = 1, 4 do
				local seconds, hurt, calls, list = 0, 0, 0, {}
				for run = 1, RUNS do
					local r = play(plug, level, crew, who, run * 7907 + level)
					seconds += r.seconds
					hurt += r.hurt
					calls += r.calls
					table.insert(list, r.seconds)
				end
				table.sort(list)
				print(string.format("%-11s %-5d %-6s %5d %8.1f %6.1f %6.0f %6.1f", who.name, crew, plug, level, seconds / RUNS, list[math.floor(RUNS * 0.9)], hurt / RUNS, calls / RUNS))
			end
		end
	end
end
