--!nocheck
-- Whole drives with EON's helicopter behind them: the car's own rules (CarRide.luau) steered
-- along the real roads (MapPlan.luau), and the helicopter's own brain (HeliRules.luau). For
-- tools/simulate_chase.luau and pursuit.spec.luau.
--
--   Pursuit.drive({ seed, points, driver, hasHeli, habit })
--
-- The drivers:
--   "Throttle"  holds the gas and the boost, brakes only for bends, and never looks up
--   "Same"      looks, and gets out of its way to the same side every time
--   "Looks"     looks, and does something else each time: a side, the brake, the boost

local roblox = require("@lune/roblox")
local Pretend = require("./roblox")
local Track = require("./track")
local newRandom = require("./random")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local FLAT = Vector3.new(1, 0, 1)
local DT = 1 / 30
local world = Pretend.new(".")
local Rules = world.load("src/shared/HeliRules")
local Plan = world.load("src/shared/MapPlan")
local Hurt = world.load("src/shared/CarHurt")
local REACTS = 0.35 -- seconds from the first muzzle flash
local STEP = 3

local Pursuit = { world = world, Rules = Rules, Plan = Plan, Hurt = Hurt }

function Pursuit.back(points)
	local list = {}
	for index = #points, 1, -1 do
		table.insert(list, points[index])
	end
	return list
end

local function bendsOf(points)
	local bends = {}
	for i = 1, #points do
		local a, b, c = points[math.max(1, i - 3)], points[i], points[math.min(#points, i + 3)]
		local u, v = Vector3.new(b.x - a.x, 0, b.z - a.z), Vector3.new(c.x - b.x, 0, c.z - b.z)
		local turn = if u.Magnitude > 0 and v.Magnitude > 0 then math.acos(math.clamp(u.Unit:Dot(v.Unit), -1, 1)) else 0
		bends[i] = if turn > 0.01 then v.Magnitude / turn else 1e4
	end
	return bends
end

function Pursuit.drive(o)
	local random = newRandom(o.seed)
	local points = Plan.smooth(o.points, 48, STEP)
	local bends = bendsOf(points)
	local first = points[1]
	local car = Track.new(Track.flat, { world = world, cframe = CFrame.lookAt(Vector3.new(first.x, 1.6, first.z), Vector3.new(points[4].x, 1.6, points[4].z)) })
	local run = { time = 0, locks = 0, bursts = 0, hits = 0, hurt = 0, darts = 0, jams = 0, slips = 0, overshoots = 0, close = 0, boosted = 0, stage = 0, isOut = false, log = {} }
	local heli = nil
	-- On the way out it is sent once they are on the road. On the way home it is about already.
	local comesAt = if o.isHome then 0.3 else random:NextNumber(Rules.AFTER[1], Rules.AFTER[2])
	local near, jammedUntil, closeAt, rear = 1, 0, -1, 0
	local firedAt, dodge, count = nil, nil, 0
	while car.time < 60 and near < #points - 3 do
		local at, speed = car.cframe.Position, car.speed()
		local best = math.huge
		for i = near, math.min(#points, near + 30) do
			local d = (Vector3.new(points[i].x, 0, points[i].z) - at * FLAT).Magnitude
			if d < best then
				best, near = d, i
			end
		end
		local ahead = points[math.min(#points, near + math.ceil((8 + speed * 0.22) / STEP))]
		local goal = Vector3.new(ahead.x, at.Y, ahead.z)
		local want = 200
		for i = near, math.min(#points, near + 45) do
			local allowed = math.sqrt(bends[i]) * 8
			want = math.min(want, math.sqrt(allowed ^ 2 + 2 * 120 * math.max(0, (i - near) * STEP - 4)))
		end
		local boost, brake = o.driver == "Throttle", speed > want + 12
		if o.driver ~= "Throttle" and firedAt and car.time > firedAt + REACTS and car.time < firedAt + 1.7 then
			local side = car.cframe.RightVector * FLAT
			if dodge == "Right" then
				goal += side * 11
			elseif dodge == "Left" then
				goal -= side * 11
			elseif dodge == "Brake" then
				brake = car.time < firedAt + 1
			else
				boost = true
			end
		end
		local to = car.cframe:PointToObjectSpace(goal)
		local steer = math.clamp(math.atan2(to.X, -to.Z) * 3.2, -1, 1)
		boost = boost and not run.isOut and car.time >= jammedUntil and speed < want
		car.step({ go = speed < want and not brake, brake = brake, boost = boost, steer = steer }, DT)
		run.boosted += if car.motion.isBoosting then DT else 0
		if not heli and o.hasHeli ~= false and car.time >= comesAt then
			heli = Rules.new(random, car.cframe.Position, 1, o.habit, car.velocity)
		end
		if heli then
			local me = {
				key = "Car",
				at = car.cframe.Position,
				vel = car.velocity,
				isCar = true,
				isHidden = Plan.isCovered(car.cframe.Position.X, car.cframe.Position.Z),
				isLoud = car.speed() > 10,
				isBoosting = car.motion.isBoosting,
			}
			for _, event in Rules.step(heli, DT, { preys = { me }, isAlone = true, isOver = false }) do
				table.insert(run.log, { at = car.time, event = event })
				if event.kind == "Lock" then
					run.locks += 1
				elseif event.kind == "Burst" then
					run.bursts += 1
					run.near = run.near or {}
					run.points = event.points
					run.shot = 0
					firedAt = car.time
					count += 1
					dodge = if o.driver == "Same" then "Right" else ({ "Right", "Brake", "Left", "Boost" })[(count + o.seed) % 4 + 1]
				elseif event.kind == "Land" then
					run.shot += 1
					run.near[run.bursts] = math.min(run.near[run.bursts] or 99, ((car.cframe.Position - event.at) * FLAT).Magnitude)
					for _ in event.hits do
						run.hits += 1
						run.hurt += Rules.HARM_CAR * Hurt.ALONE
						if Hurt.isRear(car.cframe:PointToObjectSpace(event.at).Z) then
							rear += Rules.HARM_CAR * Hurt.ALONE
						end
						run.isOut = run.isOut or rear >= Hurt.REAR_HOLDS or 100 - run.hurt < Hurt.OUT_BELOW
					end
				elseif event.kind == "Missed" or (event.kind == "Jam" and #event.hits == 0) then
					if car.speed() > 55 and car.time - closeAt > 0.8 then
						closeAt = car.time
						run.close += 1
						car.motion.gas = math.min(car.Ride.GAS_FULL, car.motion.gas + car.Ride.CLOSE_GAS)
					end
				elseif event.kind == "Dart" then
					run.darts += 1
				elseif event.kind == "Jam" then
					run.jams += 1
					jammedUntil = car.time + Rules.JAM_SECONDS
				elseif event.kind == "Slipped" then
					run.slips += 1
				elseif event.kind == "Overshot" then
					run.overshoots += 1
				end
			end
			run.stage = math.max(run.stage, Rules.stage(heli))
			if o.each then
				o.each(heli, car, run)
			end
		end
		run.time = car.time
	end
	run.finished = near >= #points - 3
	return run
end

-- Everything of many drives, for each drive.
function Pursuit.many(driver, seeds, hasHeli)
	local sum, n = {}, 0
	local list = {}
	for _, name in { "FUEL", "GUIDANCE", "KEYS" } do
		for way = 1, 2 do
			for _, isHome in { false, true } do
				for seed = 1, seeds do
					local points = Plan.ROUTES[name][way]
					local run = Pursuit.drive({ seed = seed * 13 + way, points = if isHome then Pursuit.back(points) else points, driver = driver, hasHeli = hasHeli, isHome = isHome })
					run.isHome = isHome
					run.name = `{name}{way}{if isHome then " home" else ""}`
					table.insert(list, run)
					n += 1
					for key, value in run do
						if type(value) == "number" then
							sum[key] = (sum[key] or 0) + value
						end
					end
				end
			end
		end
	end
	for key, value in sum do
		sum[key] = value / n
	end
	return sum, list
end

return Pursuit
