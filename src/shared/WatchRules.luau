--!strict
-- The computer on the middle table while some of a crew are out on a strike: whoever sits
-- at it sees the country live and has three things out there to do something with. Rules
-- and numbers only, no `game`: server/Watch.luau runs them, client/Watch.luau is the
-- screen, client/WatchFx.luau is what is seen and heard out there, and
-- tests_pure/watch.spec.luau checks all of it.
--
--   HORN    a siren on something tall. It drowns everything near it: the helicopter and the
--           drones go for it. Not once the red light is on somebody
--   FLOOD   a street lamp burns out in one white flash. The camera of a helicopter that is
--           over it just then is blind, red light or not
--   GATE    a shutter at each end of the mill bridge and the tunnel. It takes a second to
--           come down and never comes down on anybody: a car on its way to it opens it
--           again. What is after the car has to wait behind it
--
-- One of each kind at a time, and then that kind has to load again.
--
-- EON is in that network as long as it has RADAR, from the second day on. Now and then
-- the screen lies: a helicopter that is not there, or the real one somewhere else. What
-- gives it away is the beam that goes round: everything real throws an echo from where it
-- really is.

local HeliRules = require("./HeliRules")
local MapPlan = require("./MapPlan")

export type Kind = "Horn" | "Flood" | "Gate"
export type Site = {
	id: string,
	kind: Kind,
	x: number,
	y: number, -- where the light and the sound of it are
	z: number,
	near: number, -- lamps of the country this close to it go with it
	foot: number?, -- a siren: its post starts this high
}
export type Desk = { ready: { [Kind]: number }, on: { [string]: number } } -- when it can be used again, and since when each is on
export type Air = { at: Vector3, isHot: boolean }
export type Liar = {
	random: Random,
	nextAt: number,
	lie: ("Ghost" | "Shift")?,
	till: number,
	at: Vector3, -- of the ghost
	vel: Vector3,
	off: Vector3, -- how far the real one is moved
}

local WatchRules = {}

-- NUMBERS ---------------------------------------------------------------------------------

WatchRules.REST = { Horn = 26, Flood = 16, Gate = 22 } :: { [Kind]: number } -- seconds to load again
WatchRules.LASTS = { Horn = 7, Flood = 1.1, Gate = 7 } :: { [Kind]: number }
WatchRules.REACH = { Horn = HeliRules.HEARS, Flood = 102, Gate = 80 } :: { [Kind]: number }
WatchRules.DRONES_HEAR = 170
WatchRules.BLIND = 4.5 -- seconds the helicopter sees nothing
WatchRules.FALL = 0.9 -- of the seconds a shutter is on, until it is down
WatchRules.LOOP = 110 -- studs before a shutter at which somebody who comes opens it
WatchRules.UNDER = 9
WatchRules.CRUSH = 6 -- a drone that close is under it

WatchRules.TURN = 4 -- seconds for the beam to go round, from the base
WatchRules.LIES_FROM = 2 -- the day
WatchRules.FIRST, WatchRules.GAP = { 9, 16 }, { 18, 34 } -- seconds until EON lies, and between two
WatchRules.LIE = 9 -- so the beam goes over it twice
WatchRules.GHOST_FROM, WatchRules.GHOST_SPEED = 330, 62
WatchRules.SHIFT = { 130, 190 }

local BRIDGE, TUNNEL = MapPlan.BRIDGES[1].lane, MapPlan.TUNNEL.lane
WatchRules.HIGH = { Mill = 14.2, Tunnel = 16.6 } -- what a shutter hangs from

local function gate(id: string, x: number, lane: MapPlan.Rect): Site
	return { id = id, kind = "Gate", x = x, y = 13, z = (lane.z0 + lane.z1) / 2, near = 0 }
end

-- Everything here stands on something MapPlan.luau and Country.luau have already.
WatchRules.SITES = {
	{ id = "HornTown", kind = "Horn", x = MapPlan.WATER_TOWER.x + 3, y = 44.4, z = MapPlan.WATER_TOWER.z, near = 6, foot = 42 },
	{ id = "HornCrossing", kind = "Horn", x = -533, y = 10, z = 88, near = 36, foot = 0 },
	{ id = "HornDish", kind = "Horn", x = -583, y = 13, z = 297, near = 5, foot = 0 },
	{ id = "HornDam", kind = "Horn", x = MapPlan.BRIDGES[2].lane.x1 + 0.7, y = 9, z = 147, near = 46, foot = 3.2 },
	{ id = "HornPlant", kind = "Horn", x = MapPlan.TOWERS[1].x - 14.4, y = MapPlan.TOWERS[1].tall + 2, z = MapPlan.TOWERS[1].z, near = 30, foot = MapPlan.TOWERS[1].tall - 1 },
	{ id = "FloodTown", kind = "Flood", x = -248, y = 13.6, z = 86, near = 7 },
	{ id = "FloodForest", kind = "Flood", x = -188, y = 13.6, z = 250, near = 7 },
	{ id = "FloodStation", kind = "Flood", x = -560, y = 13.6, z = 316, near = 7 },
	{ id = "FloodRidge", kind = "Flood", x = 196, y = 13.6, z = 316, near = 7 },
	{ id = "FloodCanal", kind = "Flood", x = 262, y = 13.6, z = 59.5, near = 7 },
	{ id = "FloodSolar", kind = "Flood", x = 524, y = 13.6, z = 212, near = 7 },
	gate("GateMillEast", BRIDGE.x1 + 1.5, BRIDGE),
	gate("GateMillWest", BRIDGE.x0 - 1.5, BRIDGE),
	gate("GateTunnelWest", TUNNEL.x0 + 2.5, TUNNEL),
	gate("GateTunnelEast", TUNNEL.x1 - 2.5, TUNNEL),
} :: { Site }
WatchRules.BY = {} :: { [string]: Site }
for _, site in WatchRules.SITES do
	WatchRules.BY[site.id] = site
end

local FLAT = Vector3.new(1, 0, 1)

local function flat(at: Vector3, site: Site): number
	return math.sqrt((at.X - site.x) ^ 2 + (at.Z - site.z) ^ 2)
end

-- How wide and how high the way through a shutter is.
function WatchRules.opening(site: Site): (number, number)
	local isMill = site.x < 0
	local lane = if isMill then BRIDGE else TUNNEL
	return lane.z1 - lane.z0, if isMill then WatchRules.HIGH.Mill else WatchRules.HIGH.Tunnel
end

-- THE DESK --------------------------------------------------------------------------------

function WatchRules.desk(): Desk
	return { ready = {}, on = {} }
end

-- Seconds until that kind has loaded.
function WatchRules.left(desk: Desk, kind: Kind, now: number): number
	return math.max(0, (desk.ready[kind] or 0) - now)
end

-- `id` comes from a client. Nil: there is none, or it is not ready.
function WatchRules.use(desk: Desk, id: unknown, now: number): Site?
	local site = if type(id) == "string" then WatchRules.BY[id] else nil
	if not site or WatchRules.left(desk, site.kind, now) > 0 then
		return nil
	end
	desk.ready[site.kind] = now + WatchRules.REST[site.kind]
	desk.on[site.id] = now
	return site
end

-- Whose time is over goes off by itself.
function WatchRules.isOn(desk: Desk, id: string, now: number): boolean
	local since = desk.on[id]
	if since and now - since >= WatchRules.LASTS[WatchRules.BY[id].kind] then
		desk.on[id] = nil
		return false
	end
	return since ~= nil
end

function WatchRules.isDown(desk: Desk, id: string, now: number): boolean
	return WatchRules.isOn(desk, id, now) and now - desk.on[id] >= WatchRules.FALL
end

-- Somebody under a shutter, or on their way to it. Behind them it stays shut.
function WatchRules.trips(site: Site, at: Vector3, vel: Vector3): boolean
	local wide = WatchRules.opening(site)
	local off = site.x - at.X
	if math.abs(at.Z - site.z) > wide / 2 + 6 or at.Y > 24 then
		return false
	elseif math.abs(off) < WatchRules.UNDER then
		return true
	end
	-- On foot they have to come up to it first.
	local pace = vel.X * (if off > 0 then 1 else -1)
	return math.abs(off) < math.min(WatchRules.LOOP, pace * 1.6)
end

-- Where a drone goes instead of after `target`, if anything out there has its ear or is in
-- its way.
function WatchRules.lead(desk: Desk, drone: Vector3, target: Vector3, now: number): Vector3?
	for id, since in desk.on do
		local site = WatchRules.BY[id]
		if site.kind == "Horn" and WatchRules.isOn(desk, id, now) and flat(drone, site) < WatchRules.DRONES_HEAR then
			-- Round it, not all in one place.
			local turn = (now - since) * 1.3 + drone.Y
			return Vector3.new(site.x + math.cos(turn) * 9, site.y + 7, site.z + math.sin(turn) * 9)
		elseif site.kind == "Gate" and WatchRules.isDown(desk, id, now) then
			local isEast, isTargetEast = drone.X > site.x, target.X > site.x
			local wide = WatchRules.opening(site)
			if isEast ~= isTargetEast and flat(drone, site) < WatchRules.REACH.Gate and math.abs(drone.Z - site.z) < wide / 2 + 14 then
				return Vector3.new(site.x + (if isEast then 11 else -11), 8, math.clamp(drone.Z, site.z - 8, site.z + 8))
			end
		end
	end
	return nil
end

function WatchRules.isUnder(site: Site, drone: Vector3): boolean
	local wide = WatchRules.opening(site)
	return math.abs(drone.X - site.x) < WatchRules.CRUSH and math.abs(drone.Z - site.z) < wide / 2 and drone.Y < 18
end

-- THE BEAM --------------------------------------------------------------------------------

-- Which way it looks, 0 to 1 round, and whether it has gone over something since then.
function WatchRules.beam(now: number): number
	return now / WatchRules.TURN % 1
end

function WatchRules.hasPassed(before: number, now: number, at: Vector3): boolean
	local bearing = math.atan2(at.Z, at.X) / (2 * math.pi) % 1
	local from = WatchRules.beam(before)
	return (bearing - from) % 1 < (now - before) / WatchRules.TURN
end

-- WHAT EON PUTS ON THE SCREEN -------------------------------------------------------------

function WatchRules.mayLie(day: number, plugs: { string }): boolean
	return day >= WatchRules.LIES_FROM and table.find(plugs, "RADAR") ~= nil
end

function WatchRules.liar(random: Random, now: number): Liar
	return {
		random = random,
		nextAt = now + random:NextNumber(WatchRules.FIRST[1], WatchRules.FIRST[2]),
		lie = nil,
		till = 0,
		at = Vector3.zero,
		vel = Vector3.zero,
		off = Vector3.zero,
	}
end

local function isOnMap(at: Vector3): boolean
	local b = MapPlan.BOUNDS
	return at.X > b.x0 and at.X < b.x1 and at.Z > b.z0 and at.Z < b.z1
end

-- That far from there, on the map if there is any such place.
local function beside(random: Random, from: Vector3, far: number): Vector3
	local way = random:NextNumber(0, math.pi * 2)
	for turn = 0, 11 do
		local angle = way + turn / 12 * math.pi * 2
		local off = Vector3.new(math.cos(angle), 0, math.sin(angle)) * far
		if isOnMap(from + off) then
			return off
		end
	end
	return Vector3.new(math.cos(way), 0, math.sin(way)) * far
end

-- One step: what the screen shows in the air besides drones. `heli` is the real one, if it
-- is up, and `target` is who is out there. Never more than two, and never which is which.
function WatchRules.air(liar: Liar, now: number, dt: number, mayLie: boolean, heli: Air?, target: Vector3?): { Air }
	if not mayLie or not target then
		if liar.lie or liar.nextAt - now < WatchRules.FIRST[1] then
			liar.lie = nil
			liar.nextAt = now + liar.random:NextNumber(WatchRules.FIRST[1], WatchRules.FIRST[2])
		end
		return if heli then { heli } else {}
	end
	if liar.lie and (now >= liar.till or (liar.lie == "Shift" and not heli)) then
		liar.lie = nil
		liar.nextAt = now + liar.random:NextNumber(WatchRules.GAP[1], WatchRules.GAP[2])
	elseif not liar.lie and now >= liar.nextAt then
		liar.till = now + WatchRules.LIE
		if heli and liar.random:NextNumber() < 0.6 then
			liar.lie = "Shift"
			liar.off = beside(liar.random, heli.at, liar.random:NextNumber(WatchRules.SHIFT[1], WatchRules.SHIFT[2]))
		else
			-- Straight at them, always as fast, over everything the real one goes round.
			liar.lie = "Ghost"
			local off = beside(liar.random, target, WatchRules.GHOST_FROM)
			liar.at = (target + off) * FLAT
			liar.vel = -off.Unit * WatchRules.GHOST_SPEED
		end
	end
	local list: { Air } = {}
	if heli then
		table.insert(list, if liar.lie == "Shift" then { at = heli.at + liar.off, isHot = heli.isHot } else heli)
	end
	if liar.lie == "Ghost" then
		liar.at += liar.vel * dt
		table.insert(list, { at = liar.at, isHot = liar.till - now < 2.5 })
	end
	-- From west to east, so their order says nothing.
	table.sort(list, function(a, b)
		return a.at.X < b.at.X
	end)
	return list
end

return WatchRules
