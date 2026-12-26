--!strict
-- The pieces that the world is drawn with, on the command table's computer (Screens.luau)
-- and on the big wall (MapWall.luau). What they show is worked out in shared/WorldWar.luau.
--
--   land      every region in squares: blue is free, amber is contested, red is EON's.
--             Red comes in from the side that EON comes from, a square at a time
--   attacks   a line for each alarm, from the city it comes out of to the base
--   missiles  from the silo to the big cities
--
-- Everything is made once. After that squares change colour, dots move, and a line gets a
-- new end a few dozen times on its whole way.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WorldWar = require(ReplicatedStorage.Shared.WorldWar)
local Kit = require(script.Parent.ScreenKit)

local FREE = Color3.fromRGB(22, 96, 128)
local CONTESTED = Color3.fromRGB(196, 126, 36)
local EON = Color3.fromRGB(186, 30, 22)
local HEAD = Color3.fromRGB(255, 226, 214)
local FAINT = Color3.fromRGB(110, 30, 24)

local STEPS = 40
local MOST = 6 -- attacks at once
local LAND_SECONDS, RING_SECONDS = 1.6, 1.2

-- From the map wall's pixels to where it is drawn: x = left + x * scale.
export type Place = { left: number, top: number, scale: number }
export type Land = { paint: (world: WorldWar.World) -> () }
export type Attacks = { move: (attacks: { WorldWar.Attack }, now: number) -> () }
-- landed: seconds since they left, once they have.
export type Missiles = { move: (share: number, landed: number?) -> (), hide: () -> () }

local WarMap = {}
WarMap.EON = EON

local function round(target: Instance)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = target
end

local function disc(parent: Instance, radius: number, color: Color3, clear: number?): Frame
	local f = Kit.frame(parent, -radius, -radius, radius * 2, radius * 2, color, clear)
	round(f)
	return f
end

local function put(f: GuiObject, x: number, y: number)
	f.Position = UDim2.fromOffset(x - f.Size.X.Offset / 2, y - f.Size.Y.Offset / 2)
end

-- WHAT THE ROUND SAYS ------------------------------------------------------------------

-- As it was before EON had any of it, for the first pictures of the opening
-- (Scenes/Opening.luau). Samuel, Dec 26: "It should be all blue -> sweep over to all red".
local function calmWorld(): WorldWar.World
	local regions = {}
	for _, name in WorldWar.ORDER do
		regions[name] = { state = "Free" :: any, hold = 0 }
	end
	return { regions = regions, held = 0, attacks = {} }
end

-- Reads the round into what WorldWar.luau needs. What is written as JSON is only read
-- again when it has changed.
function WarMap.reader(round_: Instance): () -> (WorldWar.World, any)
	local texts: { [string]: any }, tables: { [string]: any } = {}, {}
	local function read(name: string): any
		local text = round_:GetAttribute(name)
		if texts[name] ~= text then
			texts[name] = text
			local ok, value = pcall(function()
				return HttpService:JSONDecode(text)
			end)
			tables[name] = if ok and type(value) == "table" then value else nil
		end
		return tables[name]
	end
	local function number(name: string, otherwise: number): number
		local value = round_:GetAttribute(name)
		return if type(value) == "number" then value else otherwise
	end
	local known: { [string]: WorldWar.City } = {}

	return function()
		if Players.LocalPlayer:GetAttribute("WallCalm") then
			return calmWorld(), nil
		end
		local state = round_:GetAttribute("State")
		local owned: { [string]: boolean } = {}
		for _, name in read("Owned") or {} do
			owned[name] = true
		end
		local alarms: { WorldWar.Alarm } = {}
		for _, item in read("Crises") or {} do
			if type(item) == "table" and type(item.site) == "string" then
				table.insert(alarms, {
					id = `{item.id} {item.seed}`,
					site = item.site,
					endsAt = tonumber(item.endsAt) or 0,
					seconds = tonumber(item.seconds) or 30,
					isRetake = item.retake == true,
					isTried = type(item.users) == "table" and #item.users > 0,
				})
			end
		end
		local hunt = read("Hunt")
		-- What is left of the last game's missiles is not this one's.
		local silo = if state ~= "Quiet" then read("Silo") else nil
		local wins, losses = number("Wins", 0), number("Losses", 0)
		local isBetween = state == "Quiet" and wins + losses == 0 and round_:GetAttribute("OnShift") ~= true
		local last = if isBetween then round_:GetAttribute("LastGame") else nil
		return WorldWar.read({
			state = if type(state) == "string" then state else "Quiet",
			day = number("Day", 1),
			wins = wins,
			losses = losses,
			integrity = number("Integrity", 100),
			owned = owned,
			pulled = if hunt and type(hunt.pulled) == "table" then #hunt.pulled else 0,
			silo = if silo then silo.stage else nil,
			endsAt = number("EndsAt", 0),
			now = Workspace:GetServerTimeNow(),
			alarms = alarms,
			last = last,
		}, known), silo
	end
end

-- THE LAND -------------------------------------------------------------------------------

function WarMap.land(parent: Instance, place: Place, pitch: number, gap: number): Land
	local regions: { [string]: { squares: { Frame }, eon: number, state: string } } = {}
	for name, list in WorldWar.squares(pitch) do
		local squares = table.create(#list)
		for index, at in list do
			local size = pitch * place.scale - gap
			squares[index] = Kit.frame(parent, place.left + at[1] * place.scale, place.top + at[2] * place.scale, size, size, FREE)
		end
		regions[name] = { squares = squares, eon = 0, state = "Free" }
	end
	return {
		paint = function(world: WorldWar.World)
			for name, one in regions do
				local now = world.regions[name]
				local eon = if now.state == "Eon" then #one.squares else math.floor(#one.squares * now.hold)
				if eon == one.eon and now.state == one.state then
					continue
				end
				one.eon, one.state = eon, now.state
				for index, square in one.squares do
					local color = if index <= eon then EON elseif now.state == "Contested" then CONTESTED else FREE
					if square.BackgroundColor3 ~= color then
						square.BackgroundColor3 = color
					end
				end
			end
		end,
	}
end

-- LINES ----------------------------------------------------------------------------------

type Arc = { set: (x1: number, y1: number, x2: number, y2: number, lift: number) -> (), show: (share: number) -> (), layer: Frame }

-- The whole way faintly, how far it has come brightly, and a dot at the front of it.
local function newArc(parent: Instance, thickness: number, radius: number): Arc
	local layer = Kit.frame(parent, 0, 0, 0, 0, Kit.BACK, 1)
	layer.Visible = false
	-- A script cannot make a Path2D see-through (Studio, Dec 24), so this one is a dark red.
	local way = Kit.path(layer, { 0, 0, 0, 0 }, FAINT, thickness * 0.6)
	local trail = Kit.path(layer, { 0, 0, 0, 0 }, Kit.RED, thickness)
	local head = disc(layer, radius, HEAD)
	head.ZIndex = 2
	Kit.stroke(head, Kit.RED, 0, radius * 0.6)
	local points: { number } = {}
	local controls: { Path2DControlPoint } = {}
	local shown = -1
	return {
		layer = layer,
		set = function(x1: number, y1: number, x2: number, y2: number, lift: number)
			points = WorldWar.arc(x1, y1, x2, y2, lift, STEPS)
			controls = table.create(STEPS + 1)
			for index = 1, #points, 2 do
				table.insert(controls, Path2DControlPoint.new(UDim2.fromOffset(points[index], points[index + 1])))
			end
			way:SetControlPoints(controls)
			shown = -1
		end,
		show = function(share: number)
			local at = math.clamp(share, 0, 1) * STEPS
			local step = math.min(math.floor(at), STEPS - 1)
			local rest, index = at - step, step * 2
			put(head, points[index + 1] + (points[index + 3] - points[index + 1]) * rest, points[index + 2] + (points[index + 4] - points[index + 2]) * rest)
			local reached = if share >= 1 then STEPS else step
			if reached ~= shown then
				shown = reached
				trail.Visible = reached > 0
				if reached > 0 then
					trail:SetControlPoints(table.move(controls, 1, reached + 1, 1, {}))
				end
			end
		end,
	}
end

-- `size` is that of the names. right is the edge of the screen.
function WarMap.attacks(parent: Instance, place: Place, size: number, right: number): Attacks
	type Slot = { id: string?, attack: WorldWar.Attack?, arc: Arc, ring: Frame, tag: Frame, name: TextLabel, x: number, y: number }
	local slots: { Slot } = {}
	for index = 1, MOST do
		local arc = newArc(parent, size / 7, size / 6)
		local ring = disc(arc.layer, size / 3, Kit.BACK, 1)
		Kit.stroke(ring, HEAD, 0, size / 10)
		local tag = Kit.frame(arc.layer, 0, 0, 10, size * 1.15, Kit.INK, 0.15)
		tag.ZIndex = 3
		local name = Kit.centered(tag, 0, 0, 10, size * 1.15, size, Kit.WHITE)
		name.TextWrapped = false
		slots[index] = { id = nil, attack = nil, arc = arc, ring = ring, tag = tag, name = name, x = 0, y = 0 }
	end

	local function start(slot: Slot, attack: WorldWar.Attack)
		slot.id = attack.id
		local x, y = place.left + attack.city.x * place.scale, place.top + attack.city.y * place.scale
		slot.arc.set(x, y, place.left + WorldWar.BASE.x * place.scale, place.top + WorldWar.BASE.y * place.scale, 0.16)
		put(slot.ring, x, y)
		slot.name.Text = attack.site
		local wide, tall = #attack.site * size * 0.55 + size * 0.5, size * 1.15
		slot.tag.Size, slot.name.Size = UDim2.fromOffset(wide, tall), UDim2.fromOffset(wide, tall)
		-- Beside its city, where no other name and no other city is in the way. The first
		-- of these is off the line, which goes up and to the left.
		local near, high = size * 0.6, size * 0.35
		local tx, ty = math.min(x + near, right - wide), y + high
		for _, spot in { { x + near, y + high }, { x - near - wide, y + high }, { x + near, y - high - tall }, { x + near, y + high + tall } } do
			local isClear = spot[1] + wide <= right
			for _, other in slots do
				if other ~= slot and other.id then
					local cx, cy = place.left + (other.attack :: WorldWar.Attack).city.x * place.scale, place.top + (other.attack :: WorldWar.Attack).city.y * place.scale
					local isOnName = math.abs(other.y - spot[2]) < tall and spot[1] < other.x + other.tag.Size.X.Offset and other.x < spot[1] + wide
					local isOnCity = cx > spot[1] - near and cx < spot[1] + wide + near and cy > spot[2] - near and cy < spot[2] + tall + near
					isClear = isClear and not isOnName and not isOnCity
				end
			end
			if isClear then
				tx, ty = spot[1], spot[2]
				break
			end
		end
		slot.x, slot.y = tx, ty
		slot.tag.Position = UDim2.fromOffset(tx, ty)
	end

	return {
		move = function(attacks: { WorldWar.Attack }, now: number)
			for _, slot in slots do
				slot.attack = nil
			end
			for _, attack in attacks do
				for _, slot in slots do
					if slot.id == attack.id then
						slot.attack = attack
					end
				end
			end
			for _, slot in slots do
				if not slot.attack then
					slot.id = nil
				end
			end
			for _, attack in attacks do
				local free: Slot? = nil
				local isShown = false
				for _, slot in slots do
					isShown = isShown or slot.id == attack.id
					free = free or (if not slot.id then slot else nil)
				end
				if not isShown and free then
					start(free, attack)
					free.attack = attack
				end
			end
			for _, slot in slots do
				local attack = slot.attack
				slot.arc.layer.Visible = attack ~= nil
				if attack then
					slot.arc.show(WorldWar.along(attack, now))
				end
			end
		end,
	}
end

function WarMap.missiles(parent: Instance, place: Place, thickness: number): Missiles
	local layer = Kit.frame(parent, 0, 0, 0, 0, Kit.BACK, 1)
	layer.Name = "Missiles"
	layer.Visible = false
	type Way = { arc: Arc, ring: Frame, x: number, y: number }
	local ways: { Way } = {}
	for index, name in WorldWar.TARGETS do
		local city = WorldWar.city(name)
		local x, y = place.left + city.x * place.scale, place.top + city.y * place.scale
		local arc = newArc(layer, thickness, thickness * 1.3)
		-- What goes far south goes less high, so the lines do not all lie on each other.
		arc.set(place.left + WorldWar.BASE.x * place.scale, place.top + WorldWar.BASE.y * place.scale, x, y, if city.y > 240 then 0.1 else 0.2)
		arc.layer.Visible = true
		local ring = disc(layer, thickness * 3, EON, 0.7)
		Kit.stroke(ring, HEAD, 0, thickness * 0.7)
		put(ring, x, y)
		ways[index] = { arc = arc, ring = ring, x = x, y = y }
	end
	return {
		move = function(share: number, landed: number?)
			layer.Visible = true
			local at = if landed then share + (1 - share) * math.clamp(landed / LAND_SECONDS, 0, 1) else share
			local burst = if landed then math.clamp((landed - LAND_SECONDS) / RING_SECONDS, 0, 1) else 0
			local radius = thickness * (3 + 9 * burst)
			for _, way in ways do
				way.arc.show(at)
				if way.ring.Size.X.Offset ~= radius * 2 then
					way.ring.Size = UDim2.fromOffset(radius * 2, radius * 2)
					put(way.ring, way.x, way.y)
				end
			end
		end,
		hide = function()
			layer.Visible = false
		end,
	}
end

return WarMap
