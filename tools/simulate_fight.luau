--!nocheck
-- One person against the guards at the machine, many times over, with the real
-- numbers of NestRules and Gunplay. Says how long the guards last and how often
-- the person goes down. It knows nothing of walls in the way, sound or fear: use
-- it to compare, not to believe.
--
--   lune run tools/simulate_fight
--
-- `off` is how far from the middle of the target a shot lands, in degrees, and
-- `pace` the seconds between shots. `wary` is how often the person gets off the
-- line in time once it locks, by a step or behind a wall.
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3
local Pretend = require("../tests_pure/support/roblox")
local world = Pretend.new(".")
local NestRules = world.load("src/shared/NestRules")
local Gunplay = world.load("src/shared/Gunplay")

local PEOPLE = {
	{ name = "First time", off = 6.5, pace = 0.45, turn = 0.9, weak = 0.1, wary = 0.35 },
	{ name = "Plays shooters", off = 4, pace = 0.3, turn = 0.5, weak = 0.25, wary = 0.7 },
	{ name = "Very good", off = 2.2, pace = 0.22, turn = 0.3, weak = 0.6, wary = 0.92 },
}
local BODY, WEAK = 1.6, 0.55 -- studs
local DT, RUNS = 1 / 30, 300
local dice = Random and Random.new(7) or nil
local function roll() return dice and dice:NextNumber() or math.random() end
local function bell() return math.sqrt(-2 * math.log(1 - roll())) * math.cos(2 * math.pi * roll()) end

local function fight(who, kind: string, guards: number, crew: number)
	local gun = Gunplay.GUNS[kind]
	local clip = Gunplay.newClip(gun)
	local list = {}
	for slot = 1, guards do
		table.insert(list, { slot = slot, hits = 0, aim = NestRules.newAim(NestRules.WAKE) })
	end
	local clock, aimAt, health, nextAt = 0, NestRules.WAKE, 100, NestRules.WAKE * 0.5
	local person = Vector3.new(0, 2.9, if kind == "Shotgun" then -14 else -24)
	local spoilt, shots, landed = 0, 0, 0
	while #list > 0 and clock < 60 do
		clock += DT
		Gunplay.refill(clip, clock)
		local aiming = 0
		for _, guard in list do
			if guard.aim.mood ~= "Rest" then aiming += 1 end
			if NestRules.step(guard.aim, DT, true, 0.05) == "Fire" then
				aimAt = clock + NestRules.BREATH
				if roll() > who.wary then
					health -= NestRules.DAMAGE
					if health <= 0 then return false, clock, spoilt, landed / math.max(1, shots) end
				end
			end
		end
		if clock >= aimAt and aiming < NestRules.aimers(1) then
			local ready = nil
			for _, guard in list do
				if guard.aim.mood == "Rest" and guard.aim.left <= 0 and (not ready or guard.aim.left < ready.aim.left) then ready = guard end
			end
			if ready then NestRules.follow(ready.aim) aimAt = clock + NestRules.BREATH end
		end
		if clock >= nextAt and Gunplay.shoot(clip, clock) then
			nextAt = clock + math.max(gun.gap, who.pace)
			shots += 1
			-- Whoever has a line out comes first.
			local target = list[1]
			for _, guard in list do if guard.aim.mood ~= "Rest" then target = guard end end
			if target ~= who.last then nextAt += who.turn who.last = target end
			local at = NestRules.pose(target.slot, clock, person, Vector3.new(0, 0, 1))
			local far = (at - person).Magnitude
			local tryWeak = kind == "Sidearm" and roll() < who.weak
			local x, y = bell() * who.off, bell() * who.off
			local off = math.sqrt(x * x + y * y)
			local much, isWeak = 0, false
			if kind == "Shotgun" then
				local size = math.deg(math.atan(BODY / far))
				local past = math.max(0, off - size)
				much = if past > gun.cone then 0 elseif past > gun.cone / 2 then Gunplay.blast(far) * 0.6 else Gunplay.blast(far)
			else
				local help = Gunplay.ASSIST.Mouse
				if tryWeak and off < math.deg(math.atan(WEAK / far)) + help * 0.5 then much, isWeak = Gunplay.WEAK, true
				elseif off < math.deg(math.atan(BODY / far)) + help then much = 1 end
			end
			if much > 0 then
				landed += 1
				target.hits += much
				if NestRules.flinch(target.aim, much, isWeak) then spoilt += 1 aimAt = math.max(aimAt, clock + NestRules.BREATH) end
				if target.hits >= NestRules.hits(crew) - 0.01 then table.remove(list, table.find(list, target)) end
			end
		end
	end
	return #list == 0, clock, spoilt, landed / math.max(1, shots), health
end

for _, guards in { 2, 3, 5 } do
	print(`{guards} guards, one person`)
	for _, who in PEOPLE do
		for _, kind in { "Sidearm", "Shotgun" } do
			local wins, seconds, spoilt, landed, left = 0, 0, 0, 0, 0
			for _ = 1, RUNS do
				local won, clock, more, share, health = fight(who, kind, guards, 1)
				if won then wins += 1 seconds += clock left += health end
				spoilt += more
				landed += share
			end
			print(string.format("  %-15s %-8s wins %3d%%  in %4.1f s  health left %3d  hits %2d%%  aims spoilt %.1f", who.name, kind, 100 * wins / RUNS, seconds / math.max(1, wins), left / math.max(1, wins), 100 * landed / RUNS, spoilt / RUNS))
		end
	end
end
