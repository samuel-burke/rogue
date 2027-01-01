--!strict
-- Where EON hides its plugs at a hideout, and how a crew finds out, as rules only
-- (docs/PLUG_FIGHTS.md). Samuel, Dec 24: "Finding and getting plugs needs to be hard and
-- different each time. Not just holding e."
--
-- They are not in the machine. Steel boxes stand about the place, at other spots on
-- every trip. Some have a plug in them, the rest are traps. One of three trails gives the
-- real ones away, and which one changes too:
--
--   Cables    a cable runs from the machine to every box. A pulse of light runs OUT along
--             the ones to the real boxes. From level 3 on, false pulses run IN from traps
--   Courier   a small drone flies from one real box to the next. Shot, it is gone for a
--             while. From level 3 on it also stops at traps, with its lamp off
--   Blackout  shoot the fuse on the machine and every lamp goes out but those of the
--             real boxes, for a moment. From level 3 on the traps go out late
--
-- A light on a trail has the colour of the plug, so a crew can still choose which to
-- go for. Each plug that comes out makes EON move the others.
--
-- Getting one out of its box is PlugWays.luau. Which way it takes comes out of a bag
-- (`takeWay`): none comes twice before all have been. No `game` in here.

export type Spot = {
	x: number, -- in the machine's own space: the front is -Z, the ground 0
	z: number,
	turn: number, -- degrees. At 0 the door looks the way the machine does
	room: number, -- studs of open ground before the door
}
-- What a place is like. A hideout says nothing and gets YARD. A small one (a server
-- room, a cellar) gives its own.
export type Site = {
	spots: { Spot },
	gap: number, -- least between two boxes
	hasCar: boolean, -- it can be driven up to the boxes
	hasSky: boolean, -- guards fly there
	isQuiet: boolean, -- nobody should have to fire a shot
	from: Vector3, -- where the cables start
}
export type Box = { spot: Spot, plug: string?, isShut: boolean, isDead: boolean }
export type Event =
	{ kind: "Pulse", box: number, plug: string?, isBack: boolean, seconds: number }
	| { kind: "Fly", box: number, plug: string?, seconds: number } -- and then it stays a while
	| { kind: "Lamps" }
	| { kind: "Plain" } -- they have looked long enough: now it is easy to see
export type Hide = {
	site: Site,
	boxes: { Box },
	trail: string,
	level: number,
	random: Random,
	clock: number,
	searchedFor: number, -- since the last one was found
	isPlain: boolean,
	nextAt: number,
	turn: number, -- which real box the trail shows next
	awayTo: number, -- the courier, once it is shot
	darkFrom: number,
	darkTo: number,
	fuseAt: number, -- when the fuse is whole again
	shutTo: number, -- no box opens until then
}
export type Bag = { ways: { string }, trails: { string }, form: number, last: { [string]: string } } -- `last`: what came out last

local PlugHide = {}

-- NUMBERS -----------------------------------------------------------------------------

PlugHide.LEVELS = 5
PlugHide.TRAPS = 3 -- boxes with nothing in them, and one more from level 3 on
PlugHide.MOST = 7
PlugHide.TRAP_DAMAGE = 20 -- it was 12, and guessing cost less than looking
local STIRS = 2 -- on from this level a trap that goes off makes EON move the plugs
PlugHide.TRAP_SHUT = 3 -- seconds until the next box can be opened
PlugHide.REACH = 7 -- from a box, to open it
PlugHide.PLAIN_AFTER = 24 -- seconds of looking
local HINT = 3 -- on from here a trail has something false in it
local PULSE_GAP = { 1.5, 1.6, 1.7, 1.8, 1.9 }
PlugHide.PULSE_SECONDS = 1.5
local FLY = { 2.1, 1.9, 1.7, 1.5, 1.3 } -- from box to box
local HOVER = { 2, 1.7, 1.4, 1.2, 1 }
PlugHide.COURIER_AWAY = 8
PlugHide.DARK = { 4.5, 4, 3.5, 3, 2.6 }
PlugHide.LATE = 1.1 -- a trap's lamp goes out this much later
PlugHide.FUSE_AGAIN = 5

-- Around the ground before the machine, each door towards the middle of it. More than
-- are ever needed: where a wall or a mast stands there is none (server/PlugBoxes.luau).
PlugHide.MIDDLE = Vector3.new(0, 0, -17)
local AT = {
	{ -20, -7 }, { 21, -7 }, { -29, -16 }, { 30, -17 }, { -26, -28 }, { 27, -29 }, { -10, -31 },
	{ 10, -32 }, { -17, -40 }, { 18, -42 }, { 0, -41 }, { -34, -6 }, { 34, -5 }, { -20, 5 },
	{ -36, -26 }, { 36, -28 },
}

-- Which way to turn something there, so that it looks at `to`. In degrees.
function PlugHide.facing(x: number, z: number, to: Vector3): number
	return math.round(math.deg(math.atan2(-(to.X - x), -(to.Z - z))))
end

local yard: { Spot } = {}
for _, at in AT do
	table.insert(yard, { x = at[1], z = at[2], turn = PlugHide.facing(at[1], at[2], PlugHide.MIDDLE), room = 16 })
end
PlugHide.YARD = { spots = yard, gap = 12, hasCar = true, hasSky = true, isQuiet = false, from = Vector3.new(-8.5, 0, -3) } :: Site

-- The ground of a small place (HidePlaces.luau): round its low walls.
local small: { Spot } = {}
for _, at in { { -14, -11 }, { 14, -11 }, { 1, -30 }, { -13, -28 }, { 14, -28 }, { -13, -40 }, { 4, -42 }, { 15, -43 }, { -20, -19 }, { 21, -20 } } do
	table.insert(small, { x = at[1], z = at[2], turn = PlugHide.facing(at[1], at[2], Vector3.new(0, 0, -19)), room = 14 })
end
PlugHide.SMALL = { spots = small, gap = 11, hasCar = true, hasSky = true, isQuiet = false, from = Vector3.new(-8.5, 0, -3) } :: Site

function PlugHide.frame(spot: Spot): CFrame
	return CFrame.new(spot.x, 0, spot.z) * CFrame.Angles(0, math.rad(spot.turn), 0)
end

-- A GAME ---------------------------------------------------------------------------------

function PlugHide.newBag(): Bag
	return { ways = {}, trails = {}, form = 0, last = {} }
end

-- How good this crew is, 0 to 2. One that is quick and clean gets the next one harder.
-- One that struggles gets it easier again.
PlugHide.QUICK, PlugHide.SLOW = 22, 48
function PlugHide.judge(bag: Bag, seconds: number, hurt: number)
	local better = if seconds <= PlugHide.QUICK and hurt <= 15 then 0.6 elseif seconds >= PlugHide.SLOW or hurt >= 55 then -0.7 else 0.1
	bag.form = math.clamp(bag.form + better, 0, 2)
end

function PlugHide.levelOf(pulled: number, fury: number, form: number?): number
	return math.clamp(1 + pulled + fury + math.floor(form or 0), 1, PlugHide.LEVELS)
end

local function shuffle<T>(list: { T }, random: Random): { T }
	for index = #list, 2, -1 do
		local other = random:NextInteger(1, index)
		list[index], list[other] = list[other], list[index]
	end
	return list
end

-- The next one that `fits`. The rest keep their turn.
local function take(bag: Bag, kind: "ways" | "trails", all: { string }, random: Random, fits: (string) -> boolean): string?
	local left = bag[kind]
	local last = bag.last[kind]
	-- The last time round the one that has just been may come again: nothing else would do.
	for pass = 1, 3 do
		for index, name in left do
			if fits(name) and (name ~= last or pass == 3) then
				table.remove(left, index)
				bag.last[kind] = name
				return name
			end
		end
		if pass == 1 then
			-- None left that would do. All that do go in again.
			for _, name in shuffle(table.clone(all), random) do
				if not table.find(left, name) then
					table.insert(left, name)
				end
			end
		end
	end
	return nil
end

PlugHide.TRAILS = { "Cables", "Courier", "Blackout" }
function PlugHide.takeTrail(bag: Bag, site: Site, random: Random): string
	return take(bag, "trails", PlugHide.TRAILS, random, function(name: string): boolean
		return name ~= "Blackout" or not site.isQuiet
	end) or "Cables"
end

function PlugHide.takeWay(bag: Bag, all: { string }, random: Random, fits: (string) -> boolean): string?
	return take(bag, "ways", all, random, fits)
end

-- ONE TRIP ----------------------------------------------------------------------------------

-- A plug in as many boxes as there are plugs, but in no more than half of them.
local function fill(hide: Hide, plugs: { string })
	local shut: { Box } = {}
	for _, box in hide.boxes do
		box.plug = nil
		box.isDead = false
		if box.isShut then
			table.insert(shut, box)
		end
	end
	shuffle(shut, hide.random)
	local names = shuffle(table.clone(plugs), hide.random)
	for index = 1, math.min(#names, math.max(1, #shut // 2)) do
		if shut[index] then
			shut[index].plug = names[index]
		end
	end
	hide.searchedFor = 0
	hide.isPlain = false
	hide.turn = 0
end

-- `isFree` says whether a box can stand there now. Without one it always can.
function PlugHide.draw(plugs: { string }, site: Site, level: number, random: Random, trail: string, isFree: ((Spot) -> boolean)?): Hide
	local spots = shuffle(table.clone(site.spots), random)
	local count = math.min(PlugHide.MOST, #plugs + PlugHide.TRAPS + (if level >= 3 then 1 else 0))
	local boxes: { Box } = {}
	-- Well apart first. Then, if there are still too few, as near as they must.
	for _, gap in { site.gap, site.gap * 0.6 } do
		for _, spot in spots do
			if #boxes >= count then
				break
			end
			local isApart = true
			for _, box in boxes do
				local x, z = box.spot.x - spot.x, box.spot.z - spot.z
				isApart = isApart and x * x + z * z >= gap * gap
			end
			if isApart and (not isFree or isFree(spot)) then
				table.insert(boxes, { spot = spot, plug = nil, isShut = true, isDead = false })
			end
		end
	end
	local hide: Hide = {
		site = site,
		boxes = boxes,
		trail = trail,
		level = level,
		random = random,
		clock = 0,
		searchedFor = 0,
		isPlain = false,
		nextAt = 0.8,
		turn = 0,
		awayTo = 0,
		darkFrom = -1,
		darkTo = -1,
		fuseAt = 0,
		shutTo = 0,
	}
	fill(hide, plugs)
	return hide
end

-- One is out: the others are somewhere else now, and every trap is set again.
function PlugHide.move(hide: Hide, plugs: { string }, level: number)
	hide.level = level
	fill(hide, plugs)
	hide.nextAt = hide.clock + 0.8
end

function PlugHide.real(hide: Hide): { number }
	local list: { number } = {}
	for index, box in hide.boxes do
		if box.plug and box.isShut then
			table.insert(list, index)
		end
	end
	return list
end

local function traps(hide: Hide): { number }
	local list: { number } = {}
	for index, box in hide.boxes do
		if not box.plug and box.isShut and not box.isDead then
			table.insert(list, index)
		end
	end
	return list
end

-- Somebody opens one. The plug in it, or nil: a trap, and now it is a dead one.
function PlugHide.open(hide: Hide, index: number): string?
	local box = hide.boxes[index]
	if box.plug then
		return box.plug
	end
	box.isDead = true
	hide.shutTo = hide.clock + PlugHide.TRAP_SHUT
	if hide.level >= STIRS then
		-- What they knew of the others is worth nothing now. The dead one stays dead.
		local names: { string } = {}
		local rest: { Box } = {}
		for _, other in hide.boxes do
			if other.plug then
				table.insert(names, other.plug)
				other.plug = nil
			end
			if other.isShut and not other.isDead then
				table.insert(rest, other)
			end
		end
		shuffle(rest, hide.random)
		for at, name in names do
			rest[at].plug = name
		end
		hide.nextAt = hide.clock + PlugHide.TRAP_SHUT
	end
	return nil
end

-- Right after a trap has gone off nothing opens.
function PlugHide.isShut(hide: Hide): boolean
	return hide.clock < hide.shutTo
end

function PlugHide.shootFuse(hide: Hide): boolean
	if hide.trail ~= "Blackout" or hide.clock < hide.fuseAt then
		return false
	end
	hide.darkFrom = hide.clock
	hide.darkTo = hide.clock + PlugHide.DARK[hide.level]
	hide.fuseAt = hide.darkTo + PlugHide.FUSE_AGAIN
	return true
end

function PlugHide.shootCourier(hide: Hide): boolean
	if hide.trail ~= "Courier" or hide.clock < hide.awayTo then
		return false
	end
	hide.awayTo = hide.clock + PlugHide.COURIER_AWAY
	hide.nextAt = hide.awayTo
	return true
end

-- How the lamp on a box looks: a plug's id, "Idle" or "Off".
function PlugHide.lamp(hide: Hide, index: number): string
	local box = hide.boxes[index]
	if not box.isShut or box.isDead then
		return "Off"
	end
	if hide.clock < hide.darkTo then
		if box.plug then
			return box.plug
		end
		return if hide.level >= HINT and hide.clock < hide.darkFrom + PlugHide.LATE then "Idle" else "Off"
	elseif hide.isPlain and box.plug and hide.clock % 2 < 0.8 then
		return box.plug
	end
	return "Idle"
end

-- While they look. `level` counts for less once they have looked for long.
function PlugHide.step(hide: Hide, dt: number): { Event }
	local events: { Event } = {}
	hide.clock += dt
	hide.searchedFor += dt
	if not hide.isPlain and hide.searchedFor >= PlugHide.PLAIN_AFTER then
		hide.isPlain = true
		table.insert(events, { kind = "Plain" })
	end
	if hide.clock < hide.nextAt then
		return events
	end
	local level = if hide.isPlain then 1 else hide.level
	local real, fake = PlugHide.real(hide), traps(hide)
	if #real == 0 then
		hide.nextAt = hide.clock + 1
		return events
	end
	local isFalse = level >= HINT and #fake > 0 and hide.random:NextNumber() < (if level >= HINT + 2 then 0.45 else 0.35)
	local box
	if isFalse then
		box = fake[hide.random:NextInteger(1, #fake)]
	else
		hide.turn = hide.turn % #real + 1
		box = real[hide.turn]
	end
	if hide.trail == "Cables" then
		table.insert(events, {
			kind = "Pulse",
			box = box,
			-- A false one has the colour of a plug that is still in as well.
			plug = if isFalse then hide.boxes[real[hide.random:NextInteger(1, #real)]].plug else hide.boxes[box].plug,
			isBack = isFalse,
			seconds = PlugHide.PULSE_SECONDS,
		})
		hide.nextAt = hide.clock + PULSE_GAP[level]
	elseif hide.trail == "Courier" then
		table.insert(events, { kind = "Fly", box = box, plug = if isFalse then nil else hide.boxes[box].plug, seconds = FLY[level] })
		hide.nextAt = hide.clock + FLY[level] + HOVER[level]
	else
		hide.nextAt = hide.clock + 1
	end
	return events
end

return PlugHide
