--!strict
-- Three more ways to get a plug out of its box, on top of the seven in PlugWays.luau. Each
-- asks for something none of those does:
--
--   Breakers   to add up. Breakers with their load painted on, and a meter with a red line.
--              The lock lets go at exactly that much. One amp more and it trips
--   Mirrors    to think ahead. EON's own laser, and mirrors that turn only while it is
--              dark. The next pulse goes wherever they send it: into the door, or into them
--   Shutters   to pick the moment. The core on the roof is open where the slits of its
--              shutters meet, and it looks out of there as well
--
-- All can be done alone, and each goes better with somebody to share it. Breakers and
-- Mirrors need no shot. They share the fight of PlugWays.luau: what is theirs
-- is in `fight.more`. Places are in the box's own space, as there. No `game` in here.

local CrewScale = require(script.Parent.CrewScale)

local PlugMore = {}

PlugMore.ALL = { "Breakers", "Mirrors", "Shutters" }

-- As in PlugWays.NEEDS.
PlugMore.NEEDS = {
	Breakers = { room = 5, isQuiet = true },
	Mirrors = { room = 9, isQuiet = true },
	Shutters = { room = 6 },
} :: { [string]: { room: number, hasCar: boolean?, hasSky: boolean?, isQuiet: boolean? } }

-- What PlugWays.luau does for all of them.
export type Kit = {
	level: (fight: any) -> number,
	put: (fight: any, at: Vector3, isClear: ((Vector3) -> boolean)?) -> Vector3,
	free: (fight: any, events: { any }) -> (),
	call: (fight: any, events: { any }) -> (),
	more: (crew: number, first: number, second: number) -> number,
}
type Body = { id: number, at: Vector3, lag: number, isHidden: boolean }

local FRONT = -1.6 -- of the box
local FLAT = Vector3.new(1, 0, 1)

-- NUMBERS. By level, from 1 to 5 -------------------------------------------------------------

PlugMore.BREAKERS = { 4, 5, 5, 6, 6 }
PlugMore.ROUNDS = { 1, 2, 2, 3, 3 }
local PARTS = { { 2, 2 }, { 2, 3 }, { 2, 3 }, { 3, 4 }, { 3, 4 } } -- of how many a target is made
local AMPS = { 5, 10, 15, 20, 25, 30, 35, 40, 45, 55, 60, 70 }
PlugMore.STEADY = 0.8 -- seconds at exactly that much
PlugMore.TRIP, PlugMore.TRIP_REACH = 16, 10
local TRIPPED = 1.8
local THROWS = { math.huge, math.huge, 8, 7, 6 } -- seconds, and it throws one of them out again
-- Two panels, one on each side of the door.
PlugMore.BREAKER_AT = { Vector3.new(-3.7, 3.2, -2), Vector3.new(3.7, 3.2, -2), Vector3.new(-5.4, 3.2, -2), Vector3.new(5.4, 3.2, -2), Vector3.new(-7.1, 3.2, -2), Vector3.new(7.1, 3.2, -2) }
PlugMore.METER_AT = Vector3.new(0, 9.7, FRONT + 0.5) -- on the roof, over the door

PlugMore.NEEDLE, PlugMore.NEEDLE_LONG = 58, 1.15 -- degrees to each side, and studs

PlugMore.POSTS = { 3, 4, 5, 5, 6 }
local BOUNCES = { 2, 3, 3, 4, 4 } -- the least there are on the way into the door
PlugMore.PULSES = { 1, 1, 2, 2, 3 } -- into the door
PlugMore.DARK = { 5.5, 5, 4.6, 4.2, 3.9 }
local HASTE = { 1, 0.9, 0.86, 0.84, 0.82, 0.8, 0.8, 0.79, 0.78, 0.77, 0.76, 0.75 } -- times that, for more of them
PlugMore.CHARGE, PlugMore.LIT = 0.9, 1.1
PlugMore.BURN, PlugMore.BURN_WIDE = 20, 1.5
PlugMore.BEAM_HIGH = 3
local MISSES = 2 -- that often, and it sends for a guard
local LATTICE = { X = 2, Z = 3 }

PlugMore.LAYERS = { 2, 2, 2, 3, 3 }
PlugMore.CORE_HITS = { 12, 12, 13, 11, 12 } -- for each of them, by somebody alone
PlugMore.CORE_TOUGH = { 1, 1.3, 1.6, 1.9, 2.3, 2.7, 3.1, 3.5, 3.9, 4.3, 4.6, 5 }
PlugMore.SLITS = { 1, 2, 2, 2, 2 } -- shutters, one inside the other
PlugMore.SLIT = { 58, 72, 68, 65, 62 } -- degrees
PlugMore.SWING = 62 -- how far to each side they go
local SWINGS = { 5.6, 5, 4.5, 4, 3.6 } -- seconds there and back
PlugMore.CORE_AT = Vector3.new(0, 10.2, 0)
PlugMore.GLARE, PlugMore.GLARE_REACH = 14, 30
local GLARES = { 7, 6, 5.2, 4.6, 4.2 } -- seconds between two
PlugMore.GLARE_TELL = 0.85
local BOUNCED, BOUNCE = 8, 6 -- so many rounds on steel, and one comes back

local CALLS = { 17, 15, 13, 12, 11 } -- seconds between two guards, where nothing else brings them

-- SMALL HELP -------------------------------------------------------------------------------

local function mix<T>(random: Random, list: { T }): { T }
	for index = #list, 2, -1 do
		local other = random:NextInteger(1, index)
		list[index], list[other] = list[other], list[index]
	end
	return list
end

local function numberOf(key: string): number
	return tonumber(string.match(key, "%d+")) or 0
end

local function hundredth(value: number): number
	return math.round(value * 100) / 100
end

local function spot(at: Vector3): { number }
	return { hundredth(at.X), hundredth(at.Y), hundredth(at.Z) }
end

type Rules = {
	new: (fight: any, kit: Kit, isClear: ((Vector3) -> boolean)?) -> any, -- nil where there is no room for it
	gear: (fight: any) -> { any },
	isOn: (fight: any, key: string) -> boolean,
	view: (fight: any) -> { [string]: any },
	press: ((fight: any, kit: Kit, id: number, key: string, events: { any }) -> ())?,
	shoot: ((fight: any, kit: Kit, much: number, from: Vector3?, id: number?, events: { any }) -> boolean)?,
	step: (fight: any, kit: Kit, dt: number, bodies: { Body }, events: { any }) -> (),
}
local RULES: { [string]: Rules } = {}

local function callNow(fight: any, kit: Kit, events: { any })
	if fight.clock >= fight.callAt then
		fight.callAt = fight.clock + CALLS[kit.level(fight)]
		kit.call(fight, events)
	end
end

-- THE BREAKERS ---------------------------------------------------------------------------------

function PlugMore.load(more: any): number
	local sum = 0
	for index, isDown in more.on do
		sum += if isDown then more.amps[index] else 0
	end
	return sum
end

-- As much as some of them make together, and no single one does it.
local function newTarget(fight: any, more: any)
	local random: Random, count = fight.random, PARTS[fight.level]
	local last = more.target
	for try = 1, 30 do
		local list = {}
		for index in more.amps do
			list[index] = index
		end
		mix(random, list)
		local sum = 0
		for index = 1, math.min(#list - 1, random:NextInteger(count[1], count[2])) do
			sum += more.amps[list[index]]
		end
		more.target = sum
		if sum ~= last and not table.find(more.amps, sum) then
			return
		end
	end
end

local function allOut(more: any)
	for index in more.amps do
		more.on[index] = false
	end
end

RULES.Breakers = {
	new = function(fight, kit)
		local level, random = fight.level, fight.random
		local amps: { number } = {}
		for _, amp in mix(random, table.clone(AMPS)) do
			if #amps < PlugMore.BREAKERS[level] then
				table.insert(amps, amp)
			end
		end
		local more = { amps = amps, on = {}, target = 0, steadyFrom = nil :: number?, throwAt = THROWS[level], shocked = 0 }
		allOut(more)
		newTarget(fight, more)
		fight.need = PlugMore.ROUNDS[level] + kit.more(fight.crew, 4, 8)
		fight.callAt = CALLS[level]
		return more
	end,
	gear = function(fight)
		local list = {}
		for index in fight.more.amps do
			table.insert(list, { key = `Breaker{index}`, kind = "Press", at = PlugMore.BREAKER_AT[index], words = "Switch it" })
		end
		return list
	end,
	isOn = function(fight, key)
		return fight.more.amps[numberOf(key)] ~= nil
	end,
	view = function(fight)
		local more = fight.more
		return { amps = more.amps, on = more.on, load = PlugMore.load(more), target = more.target, done = fight.done, need = fight.need, isTripped = fight.clock < fight.shutTo }
	end,
	press = function(fight, kit, _, key, events)
		local more, index = fight.more, numberOf(key)
		more.on[index] = not more.on[index]
		more.throwAt = fight.clock + THROWS[kit.level(fight)]
		table.insert(events, { kind = "Sound", name = "BreakerClack", at = PlugMore.BREAKER_AT[index] })
		local load = PlugMore.load(more)
		more.steadyFrom = if load == more.target then fight.clock else nil
		if load > more.target then
			more.shocked = fight.clock + 0.01 -- who stands there is asked in the next step
			allOut(more)
			fight.shutTo = fight.clock + TRIPPED
			table.insert(events, { kind = "Sound", name = "BreakerTrip", at = PlugMore.METER_AT })
			kit.call(fight, events)
		end
		table.insert(events, { kind = "Show" })
	end,
	step = function(fight, kit, _, bodies, events)
		local more = fight.more
		callNow(fight, kit, events)
		if more.shocked > 0 then
			more.shocked = 0
			for _, body in bodies do
				if (body.at * FLAT).Magnitude <= PlugMore.TRIP_REACH then
					table.insert(events, { kind = "Hit", id = body.id, damage = PlugMore.TRIP, way = Vector3.new(body.at.X * 0.2, 0, -1) })
				end
			end
			more.wasTripped = true
		end
		if more.wasTripped and fight.clock >= fight.shutTo then
			more.wasTripped = nil
			table.insert(events, { kind = "Show" })
		end
		if more.steadyFrom and fight.clock >= more.steadyFrom + PlugMore.STEADY then
			more.steadyFrom = nil
			fight.done += 1
			table.insert(events, { kind = "Sound", name = "BoltOff", at = PlugMore.METER_AT })
			if fight.done >= fight.need then
				kit.free(fight, events)
				return
			end
			allOut(more)
			newTarget(fight, more)
			fight.shutTo = fight.clock + 0.6
			more.wasTripped = true
			table.insert(events, { kind = "Show" })
		elseif fight.clock >= more.throwAt and not more.steadyFrom then
			-- It pulls one of theirs out again. It can be heard.
			more.throwAt = fight.clock + THROWS[kit.level(fight)]
			local down: { number } = {}
			for index, isDown in more.on do
				if isDown then
					table.insert(down, index)
				end
			end
			if #down > 0 then
				local index = down[fight.random:NextInteger(1, #down)]
				more.on[index] = false
				table.insert(events, { kind = "Sound", name = "BreakerClack", at = PlugMore.BREAKER_AT[index] })
				table.insert(events, { kind = "Show" })
			end
		end
	end,
}

-- THE MIRRORS ------------------------------------------------------------------------------------

-- They stand on a lattice, two rows or three of five. The beam goes along its lines, so a
-- mirror has two ways to stand: "/" or "\" as seen from above.
function PlugMore.cellAt(more: any, x: number, z: number): Vector3
	return Vector3.new(x * more.gap, PlugMore.BEAM_HIGH, FRONT - 1.9 - z * more.gap)
end

-- Between two places of the lattice, or on the way out of the box, something may stand.
local function wallKey(x: number, z: number, dx: number, dz: number): string
	return `{x + dx * 0.5},{z + dz * 0.5}`
end
function PlugMore.isWalled(more: any, x: number, z: number, dx: number, dz: number): boolean
	return more.walls[wallKey(x, z, dx, dz)] == true
end

-- Where it goes now: the corners of its way, and whether that ends in the door.
function PlugMore.trace(more: any, turned: { boolean }?): ({ Vector3 }, boolean, { number })
	local isTurned = turned or more.turned
	local x, z = more.from, 0
	local dx, dz = 0, 1 -- rows count away from the box
	local path, met = { PlugMore.cellAt(more, x, 0) * Vector3.new(1, 1, 0) + Vector3.new(0, 0, FRONT) }, {}
	for _ = 1, 40 do
		if PlugMore.isWalled(more, x, z, dx, dz) then
			-- Something solid stands there, and that is as far as it goes.
			table.insert(path, Vector3.new((x + dx * 0.5) * more.gap, PlugMore.BEAM_HIGH, FRONT - 1.9 - (z + dz * 0.5) * more.gap))
			return path, false, met
		end
		x += dx
		z += dz
		if z <= 0 and dz < 0 then
			table.insert(path, Vector3.new(x * more.gap, PlugMore.BEAM_HIGH, FRONT - 0.1))
			return path, x == 0, met
		elseif math.abs(x) > LATTICE.X or z > LATTICE.Z then
			-- Off into the yard, as far as there is nothing in its way.
			local from, way, long = PlugMore.cellAt(more, x - dx, z - dz), Vector3.new(dx, 0, -dz), 12
			for far = 2, 12, 2 do
				if more.isClear and not more.isClear((from + way * far) * FLAT) then
					long = far - 1
					break
				end
			end
			table.insert(path, from + way * long)
			return path, false, met
		end
		for index, post in more.posts do
			if post.x == x and post.z == z then
				table.insert(path, PlugMore.cellAt(more, x, z))
				table.insert(met, index)
				if isTurned[index] then
					dx, dz = dz, dx
				else
					dx, dz = -dz, -dx
				end
				break
			end
		end
	end
	return path, false, met
end

local function maskOf(count: number, mask: number): { boolean }
	local turned = {}
	for index = 1, count do
		turned[index] = bit32.btest(mask, bit32.lshift(1, index - 1))
	end
	return turned
end

local function unlike(a: { boolean }, b: { boolean }): number
	local count = 0
	for index, value in a do
		count += if value ~= b[index] then 1 else 0
	end
	return count
end

-- Each stands some way that is wrong, by at least two of them where that can be.
local function scramble(fight: any, more: any)
	local goals, best, most = {}, 0, -1
	local all = bit32.lshift(1, #more.posts) - 1
	for mask = 0, all do
		local turned = maskOf(#more.posts, mask)
		local _, isIn = PlugMore.trace(more, turned)
		if isIn then
			table.insert(goals, turned)
		end
	end
	for _ = 1, 12 do
		local mask = fight.random:NextInteger(0, all)
		local turned, least = maskOf(#more.posts, mask), math.huge
		for _, goal in goals do
			least = math.min(least, unlike(turned, goal))
		end
		if least > most then
			best, most = mask, least
		end
	end
	more.turned = maskOf(#more.posts, best)
end

local function turnBeam(fight: any, phase: string, seconds: number, events: { any })
	local more = fight.more
	more.phase, more.from0, more.ends = phase, fight.clock, fight.clock + seconds
	table.insert(events, { kind = "Show" })
end

local function segment(at: Vector3, a: Vector3, b: Vector3): number
	local way, to = (b - a) * FLAT, (at - a) * FLAT
	local long = way.Magnitude
	local share = if long < 0.01 then 0 else math.clamp(to:Dot(way) / (long * long), 0, 1)
	return (to - way * share).Magnitude
end

RULES.Mirrors = {
	new = function(fight, kit, isClear)
		local level, random: Random = fight.level, fight.random
		local rows = if fight.room >= 13 then LATTICE.Z else 2
		local more: any = {
			gap = math.clamp((fight.room - 1.9) / rows, 3.4, 4.4),
			from = if random:NextNumber() < 0.5 then 1 else -1,
			posts = {},
			turned = {},
			phase = "Dark",
			from0 = 0,
			ends = PlugMore.DARK[level] + 1.5, -- to look at it first
			burnt = {},
			misses = 0,
			walls = {},
			isClear = isClear,
		}
		if isClear then
			for x = -LATTICE.X, LATTICE.X do
				for z = 0, rows do
					for _, way in { { 1, 0 }, { 0, 1 } } do
						local a, b = PlugMore.cellAt(more, x, z), PlugMore.cellAt(more, x + way[1], z + way[2])
						if (z > 0 or way[2] == 1) and not (isClear(a:Lerp(b, 0.35) * FLAT) and isClear(a:Lerp(b, 0.65) * FLAT)) then
							more.walls[wallKey(x, z, way[1], way[2])] = true
						end
					end
				end
			end
		end
		local cells: { any } = {}
		for x = -LATTICE.X, LATTICE.X do
			for z = 1, rows do
				if not isClear or isClear(PlugMore.cellAt(more, x, z) * FLAT) then
					table.insert(cells, { x = x, z = z })
				end
			end
		end
		local count = math.min(#cells, PlugMore.POSTS[level])
		-- Until there is a way in, over as many of them as it takes.
		for try = 1, 240 do
			mix(random, cells)
			local posts = {}
			for index = 1, count do
				posts[index] = cells[index]
			end
			more.posts = posts
			local most = 0
			for mask = 0, bit32.lshift(1, count) - 1 do
				local _, isIn, met = PlugMore.trace(more, maskOf(count, mask))
				if isIn then
					most = math.max(most, #met)
				end
			end
			if most >= math.max(2, BOUNCES[level] - try // 80) then
				break
			elseif try == 240 then
				return nil -- nowhere to put them
			elseif try == 120 and most < 2 then
				more.from = -more.from -- there may be more room on the other side
			end
		end
		scramble(fight, more)
		fight.need = PlugMore.PULSES[level] + kit.more(fight.crew, 5, 9)
		return more
	end,
	gear = function(fight)
		local list = {}
		for index, post in fight.more.posts do
			table.insert(list, { key = `Mirror{index}`, kind = "Press", at = PlugMore.cellAt(fight.more, post.x, post.z) * FLAT, words = "Turn it" })
		end
		return list
	end,
	isOn = function(fight)
		return fight.more.phase == "Dark"
	end,
	view = function(fight)
		local more = fight.more
		local path
		if more.phase == "Lit" then
			path = {}
			for index, at in more.path do
				path[index] = spot(at)
			end
		end
		return { turned = more.turned, phase = more.phase, from = hundredth(more.from0), ends = hundredth(more.ends), path = path, isIn = more.isIn, done = fight.done, need = fight.need }
	end,
	press = function(fight, _, _, key, events)
		local more, index = fight.more, numberOf(key)
		more.turned[index] = not more.turned[index]
		local post = more.posts[index]
		table.insert(events, { kind = "Sound", name = "MirrorTurn", at = PlugMore.cellAt(more, post.x, post.z) })
		table.insert(events, { kind = "Show" })
	end,
	step = function(fight, kit, _, bodies, events)
		local more = fight.more
		if more.phase == "Lit" then
			for _, body in bodies do
				if more.burnt[body.id] then
					continue
				end
				for index = 2, #more.path do
					if segment(body.at, more.path[index - 1], more.path[index]) < PlugMore.BURN_WIDE and fight.clock > more.from0 + body.lag then
						more.burnt[body.id] = true
						table.insert(events, { kind = "Hit", id = body.id, damage = PlugMore.BURN, way = Vector3.new(0, 0, -1) })
						break
					end
				end
			end
		end
		if fight.clock < more.ends then
			return
		elseif more.phase == "Dark" then
			table.insert(events, { kind = "Sound", name = "BeamCharge", at = PlugMore.cellAt(more, more.from, 0) })
			turnBeam(fight, "Charge", PlugMore.CHARGE, events)
		elseif more.phase == "Charge" then
			table.clear(more.burnt)
			more.path, more.isIn = PlugMore.trace(more)
			turnBeam(fight, "Lit", PlugMore.LIT, events)
			table.insert(events, { kind = "Sound", name = "BeamFire", at = PlugMore.cellAt(more, more.from, 0) })
			if more.isIn then
				fight.done += 1
				table.insert(events, { kind = "Sound", name = if fight.done >= fight.need then "DoorTear" else "DoorBend", at = Vector3.new(0, PlugMore.BEAM_HIGH, FRONT) })
			end
		else
			if more.isIn and fight.done >= fight.need then
				kit.free(fight, events)
				return
			elseif more.isIn then
				more.isIn = false
				scramble(fight, more)
			else
				more.misses += 1
				if more.misses % MISSES == 0 then
					kit.call(fight, events)
				end
			end
			turnBeam(fight, "Dark", PlugMore.DARK[kit.level(fight)] * CrewScale.pick(HASTE, fight.crew), events)
		end
	end,
}

-- THE SHUTTERS ------------------------------------------------------------------------------------

-- Which way a slit looks at that moment, in degrees from straight ahead, to +X.
function PlugMore.slitAt(slit: { number }, clock: number): number
	return PlugMore.SWING * math.sin((clock / slit[1] + slit[2]) * math.pi * 2)
end

function PlugMore.bearing(at: Vector3): number
	return math.deg(math.atan2(at.X, -at.Z))
end

-- Whether the core can be seen from there.
function PlugMore.isOpen(more: any, clock: number, at: Vector3): boolean
	local way = PlugMore.bearing(at)
	for _, slit in more.slits do
		if math.abs(way - PlugMore.slitAt(slit, clock)) > more.wide / 2 then
			return false
		end
	end
	return true
end

local function newSlits(fight: any, kit: Kit, more: any)
	local level, random: Random = kit.level(fight), fight.random
	more.slits = {}
	more.wide = PlugMore.SLIT[level]
	for index = 1, PlugMore.SLITS[level] do
		-- The second one is a good deal slower, so they meet somewhere else each time.
		more.slits[index] = { hundredth(SWINGS[level] * (if index == 1 then 1 else 1.55) * random:NextNumber(0.92, 1.08)), hundredth(random:NextNumber(0, 1)) }
	end
end

RULES.Shutters = {
	new = function(fight, kit)
		local more: any = { hits = 0, most = PlugMore.CORE_HITS[fight.level] * CrewScale.pick(PlugMore.CORE_TOUGH, fight.crew), shut = 0, shownAt = 0, glareAt = GLARES[fight.level] * 0.8, tell = nil :: number?, bounced = {} }
		newSlits(fight, kit, more)
		fight.need = PlugMore.LAYERS[fight.level]
		return more
	end,
	gear = function()
		return { { key = "Core", kind = "Shoot", at = PlugMore.CORE_AT } }
	end,
	isOn = function()
		return true
	end,
	view = function(fight)
		local more = fight.more
		return { slits = more.slits, wide = more.wide, shut = hundredth(more.shut), tell = more.tell and hundredth(more.tell), hurt = hundredth(math.min(1, more.hits / more.most)), done = fight.done, need = fight.need }
	end,
	shoot = function(fight, kit, much, from, id, events)
		local more = fight.more
		if fight.clock >= more.shut and from and PlugMore.isOpen(more, fight.clock, from) then
			more.hits += much
			more.hitAt = fight.clock
			if more.hits >= more.most - 0.01 then
				more.hits = 0
				fight.done += 1
				table.insert(events, { kind = "Sound", name = "CoreCrack", at = PlugMore.CORE_AT })
				if fight.done >= fight.need then
					kit.free(fight, events)
					return true
				end
				more.shut = fight.clock + 1.2
				newSlits(fight, kit, more)
				kit.call(fight, events)
				table.insert(events, { kind = "Show" })
			elseif fight.clock >= more.shownAt then
				more.shownAt = fight.clock + 0.15 -- a crew hits it more often than a screen has to know
				table.insert(events, { kind = "Show" })
			end
			return true
		end
		-- On the steel. Whoever keeps at it gets one back.
		if id then
			more.bounced[id] = (more.bounced[id] or 0) + much
			if more.bounced[id] >= BOUNCED then
				more.bounced[id] = 0
				table.insert(events, { kind = "Sound", name = "ShutterRing", at = PlugMore.CORE_AT })
				table.insert(events, { kind = "Hit", id = id, damage = BOUNCE, way = if from then from * FLAT else Vector3.new(0, 0, -1) })
			end
		end
		return false
	end,
	step = function(fight, kit, _, bodies, events)
		local more = fight.more
		more.most = PlugMore.CORE_HITS[kit.level(fight)] * CrewScale.pick(PlugMore.CORE_TOUGH, fight.crew)
		if more.tell then
			if fight.clock >= more.tell then
				-- It looks out of the same slit.
				more.tell = nil
				more.glareAt = fight.clock + GLARES[kit.level(fight)]
				table.insert(events, { kind = "Sound", name = "CoreGlare", at = PlugMore.CORE_AT })
				for _, body in bodies do
					if (body.at * FLAT).Magnitude <= PlugMore.GLARE_REACH and not body.isHidden and PlugMore.isOpen(more, fight.clock - body.lag, body.at) and PlugMore.isOpen(more, fight.clock, body.at) then
						table.insert(events, { kind = "Hit", id = body.id, damage = PlugMore.GLARE, way = body.at * FLAT })
					end
				end
				table.insert(events, { kind = "Show" })
			end
		elseif fight.clock >= more.glareAt then
			more.tell = fight.clock + PlugMore.GLARE_TELL
			table.insert(events, { kind = "Sound", name = "CoreWind", at = PlugMore.CORE_AT })
			table.insert(events, { kind = "Show" })
		end
	end,
}

-- FOR PlugWays.luau -------------------------------------------------------------------------------------

function PlugMore.of(way: string): Rules?
	return RULES[way]
end

return PlugMore
