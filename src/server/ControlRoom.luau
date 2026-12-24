--!strict
-- The control room: a closed glass room on the roof, around the ladder's
-- opening, with the yard and the comms tower in the windows. Its size, the way
-- out to the roof, the ladder and the pole all come from Base.luau.
--
-- Only the shell and what stands around. The two consoles in here are made by
-- Crisis.luau: AVIATION low under the south window, RELAY against the steel in
-- the middle of the north wall. The floor is the hall's ceiling slab, which
-- Room.luau pours, and whoever builds the pole cuts its hole there.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Base = require(ReplicatedStorage.Shared.Base)
local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)

local STEEL = Color3.fromRGB(74, 79, 84)
local FRAME = Color3.fromRGB(48, 52, 57)
local DECK = Color3.fromRGB(66, 70, 74)
local GLASS = Color3.fromRGB(128, 156, 166)
local WHITE = Color3.fromRGB(255, 244, 226) -- as the hall's lamps
local BEACON = Color3.fromRGB(255, 70, 55)
local AMBER = Color3.fromRGB(255, 190, 120)

local WALL = 0.5 -- as thick as the gap the list leaves around the room
local SILL = 3
-- The roof's own low wall stands right outside the south and east windows, and
-- is this high.
local EDGE = 4
local HEAD = 9.6 -- the top of the windows
local ROOF = 0.7
-- Just over the painted walkway that RoofDecor.luau lays from the ladder.
local LIFT = 0.08
local RAIL = 3.4

local ControlRoom = {}

type Hole = { x0: number, x1: number, z0: number, z1: number }

local room = (function(): Base.Box
	for _, item in Base.Rooms do
		if item.place == "CONTROL" then
			return item.box
		end
	end
	error("Base.Rooms has no CONTROL")
end)()

local function doorOf(name: string): Base.Door
	for _, door in Base.Doors do
		if door.name == name then
			return door
		end
	end
	error(`Base.Doors has no {name}`)
end

-- From corner to corner, with heights above this floor.
local function block(parent: Instance, name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3): Part
	local floor = room.y0
	return Kit.box(parent, name, (x0 + x1) / 2, floor + (y0 + y1) / 2, (z0 + z1) / 2, x1 - x0, y1 - y0, z1 - z0, color)
end

-- WALLS ------------------------------------------------------------------------

-- One wall along x or z. `line` is where its middle runs, `bays` the places of
-- its posts, and a bay is glass unless it is named in `shut`.
type Wall = { isAlongX: boolean, line: number, sill: number, posts: { number }, shut: { [number]: boolean }?, open: number? }

local function buildWall(parent: Instance, wall: Wall)
	local top = room.y1 - room.y0
	local half = WALL / 2
	local function piece(name: string, a: number, b: number, y0: number, y1: number, thick: number, color: Color3): Part
		if wall.isAlongX then
			return block(parent, name, a, b, y0, y1, wall.line - thick, wall.line + thick, color)
		end
		return block(parent, name, wall.line - thick, wall.line + thick, y0, y1, a, b, color)
	end
	local posts = wall.posts
	for index = 1, #posts - 1 do
		local a, b = posts[index], posts[index + 1]
		if index == wall.open then
			-- The way out: only a lintel over it.
			local over = doorOf("RoofDoor").hole
			Kit.metal(Kit.solid(piece("Wall", a, b, over.y1 - over.y0, top, half, STEEL)))
		elseif wall.shut and wall.shut[index] then
			Kit.metal(Kit.solid(piece("Wall", a, b, 0, top, half, STEEL)))
		else
			Kit.metal(Kit.solid(piece("Wall", a, b, 0, wall.sill, half, STEEL)))
			Kit.metal(Kit.solid(piece("Wall", a, b, HEAD, top, half, STEEL)))
			local pane = Kit.solid(piece("Pane", a, b, wall.sill, HEAD, 0.08, GLASS))
			pane.Material = Enum.Material.Glass
			pane.Transparency = 0.82
			pane.CastShadow = false
			-- Slim frames, a little proud of the wall.
			Kit.metal(piece("Frame", a, b, wall.sill - 0.12, wall.sill + 0.12, half + 0.08, FRAME))
			Kit.metal(piece("Frame", a, b, HEAD - 0.12, HEAD + 0.12, half + 0.08, FRAME))
		end
	end
	for index, at in posts do
		-- The posts beside the doorway stay out of it.
		local before, after = 0.16, 0.16
		if wall.open then
			before = if index == wall.open + 1 then 0 else before
			after = if index == wall.open then 0 else after
		end
		Kit.metal(piece("Post", at - before, at + after, 0, top, half + 0.06, FRAME))
	end
end

local function buildWalls(parent: Instance)
	local way = doorOf("RoofDoor").hole
	local out = WALL / 2
	-- The long way round for the north and south walls. The others fit between.
	local x0, x1, z0, z1 = room.x0 - WALL, room.x1 + WALL, room.z0, room.z1
	-- Behind the relay's rack it is steel.
	local relay = Base.Consoles.RELAY.base.X
	buildWall(parent, { isAlongX = true, line = room.z0 - out, sill = SILL, posts = { x0, relay - 3.5, relay + 3.5, x1 }, shut = { [2] = true } })
	-- One wide pane over the desk, so nothing stands in front of the tower.
	local desk = Base.Consoles.AVIATION.base.X
	buildWall(parent, { isAlongX = true, line = room.z1 + out, sill = EDGE, posts = { x0, desk - 5.6, desk + 5.6, x1 } })
	buildWall(parent, { isAlongX = false, line = room.x0 - out, sill = SILL, posts = { z0, (z0 + way.z0) / 2, way.z0, way.z1, (way.z1 + z1) / 2, z1 }, open = 3 })
	buildWall(parent, { isAlongX = false, line = room.x1 + out, sill = EDGE, posts = { z0, z0 + 6.4, z0 + 12.8, z0 + 19.2, z1 } })

	-- The door stands open against the outside of the wall.
	local tall = way.y1 - way.y0
	local leaf = Kit.metal(Kit.solid(block(parent, "Door", room.x0 - WALL - 0.32, room.x0 - WALL - 0.08, 0.1, tall - 0.1, way.z1 + 0.1, way.z1 + 3.6, STEEL)))
	leaf.CastShadow = false
	local bar = block(parent, "DoorBar", room.x0 - WALL - 0.5, room.x0 - WALL - 0.32, 3.4, 3.7, way.z1 + 0.5, way.z1 + 3.2, Kit.METAL)
	Props.stand("ControlDoor", parent, CFrame.new(room.x0 - WALL - 0.2, room.y0 + 0.1, way.z1 + 1.85) * CFrame.Angles(0, math.pi / 2, 0), { leaf, bar })
	Kit.neon(block(parent, "DoorLamp", room.x0 - WALL - 0.12, room.x0 - WALL, tall + 0.4, tall + 0.6, way.z0 + 0.5, way.z1 - 0.5, AMBER))
end

-- ROOF AND FLOOR -------------------------------------------------------------------

local function buildRoof(parent: Instance)
	local top = room.y1 - room.y0
	local x0, x1, z0, z1 = room.x0 - 1.1, room.x1 + 1.1, room.z0 - 1.1, room.z1 + 1.1
	Kit.metal(Kit.solid(block(parent, "Roof", x0, x1, top, top + ROOF, z0, z1, STEEL)))
	for _, z in { z0, z1 } do
		Kit.metal(block(parent, "RoofTrim", x0 - 0.1, x1 + 0.1, top - 0.1, top + ROOF + 0.15, z - 0.12, z + 0.12, FRAME))
	end
	for _, x in { x0, x1 } do
		Kit.metal(block(parent, "RoofTrim", x - 0.12, x + 0.12, top - 0.1, top + ROOF + 0.15, z0, z1, FRAME))
	end
	-- Two ribs under it, clear of the lamps.
	for _, z in { 12.2, 24.6 } do
		Kit.metal(block(parent, "Rib", room.x0, room.x1, top - 0.6, top, z - 0.25, z + 0.25, FRAME))
	end

	-- The relay's rack is taller than the room. Its pipes end in this housing,
	-- under two whip aerials.
	local relay = Base.Consoles.RELAY.base.Position
	local housing = { Kit.metal(Kit.solid(block(parent, "Housing", relay.X - 3.4, relay.X + 3.4, top + ROOF, top + 2.2, room.z0 - 0.4, relay.Z + 2, STEEL))) }
	for _, dx in { -2.4, 2.4 } do
		local foot = Vector3.new(relay.X + dx, room.y1 + 2.2, relay.Z)
		table.insert(housing, Kit.rod(parent, "Whip", foot, foot + Vector3.new(0, 7, 0), 0.16, Kit.METAL))
		table.insert(housing, Kit.neon(Kit.box(parent, "WhipLamp", foot.X, foot.Y + 7.1, foot.Z, 0.35, 0.35, 0.35, BEACON)))
	end
	Props.stand("RelayHousing", parent, CFrame.new(relay.X, room.y1 + ROOF, (room.z0 - 0.4 + relay.Z + 2) / 2), housing, BEACON)
end

-- The rest of a rectangle when some holes are taken out: strips from the north to
-- the south, each cut where a hole crosses it.
local function around(holes: { Hole }, each: (x0: number, x1: number, z0: number, z1: number) -> ())
	local cuts = { room.z0, room.z1 }
	for _, hole in holes do
		table.insert(cuts, hole.z0)
		table.insert(cuts, hole.z1)
	end
	table.sort(cuts)
	for index = 1, #cuts - 1 do
		local z0, z1 = cuts[index], cuts[index + 1]
		if z1 - z0 < 0.01 then
			continue
		end
		local x = room.x0
		local crossing: { Hole } = {}
		for _, hole in holes do
			if hole.z0 < z1 - 0.01 and hole.z1 > z0 + 0.01 then
				table.insert(crossing, hole)
			end
		end
		table.sort(crossing, function(a, b)
			return a.x0 < b.x0
		end)
		for _, hole in crossing do
			each(x, hole.x0, z0, z1)
			x = hole.x1
		end
		each(x, room.x1, z0, z1)
	end
end

-- A steel rail with a kick plate, from post to post.
local function rail(parent: Instance, from: Vector3, to: Vector3)
	local up = Vector3.yAxis
	for _, foot in { from, to } do
		Kit.metal(Kit.rod(parent, "RailPost", foot, foot + up * RAIL, 0.24, FRAME))
	end
	for index, height in { RAIL, RAIL / 2 } do
		Kit.metal(Kit.rod(parent, "Rail", from + up * height, to + up * height, 0.2, if index == 1 then Kit.PAINT else FRAME))
	end
	local along = to - from
	local middle = (from + to) / 2
	local lying = CFrame.lookAt(middle, to)
	Kit.metal(Kit.part(parent, "Kick", Vector3.new(0.1, 0.5, along.Magnitude), lying * CFrame.new(0, 0.33, 0), FRAME))
	-- One unseen board to bump into.
	local board = Kit.solid(Kit.part(parent, "RailBoard", Vector3.new(0.3, RAIL, along.Magnitude), lying * CFrame.new(0, RAIL / 2, 0), FRAME))
	board.Transparency = 1
	board.CanQuery = false
	board.CastShadow = false
end

local function buildFloor(parent: Instance)
	local ladder, pole = doorOf("Ladder").hole, doorOf("PoleTop").hole
	around({ ladder, pole }, function(x0, x1, z0, z1)
		Kit.metal(block(parent, "Deck", x0, x1, 0, LIFT, z0, z1, DECK))
	end)
	local function at(x: number, z: number): Vector3
		return Vector3.new(x, room.y0, z)
	end

	-- Around the ladder on three sides. You step off it to the west, so that side
	-- only has a short piece at each corner.
	local off = 0.3
	local x0, x1, z0, z1 = ladder.x0, ladder.x1 + off, ladder.z0 - off, ladder.z1 + off
	rail(parent, at(x0, z0), at(x1, z0))
	rail(parent, at(x0, z1), at(x1, z1))
	rail(parent, at(x1, z0), at(x1, z1))
	rail(parent, at(x0 - off, z0), at(x0 - off, z0 + 1.6))
	rail(parent, at(x0 - off, z1 - 1.6), at(x0 - off, z1))

	-- Around the pole, open to the north, where you take hold of it.
	local px0, px1, pz1 = pole.x0 - 0.2, pole.x1 + 0.2, pole.z1 + 0.2
	rail(parent, at(px0, pole.z0), at(px0, pz1))
	rail(parent, at(px1, pole.z0), at(px1, pz1))
	rail(parent, at(px0, pz1), at(px1, pz1))
	block(parent, "PoleLine", pole.x0, pole.x1, LIFT, LIFT + 0.02, pole.z0 - 0.5, pole.z0 - 0.1, Kit.PAINT)
	-- What holds its top end.
	local head = Vector3.new(Base.Pole.x, Base.Pole.top, Base.Pole.z)
	Kit.metal(Kit.rod(parent, "PoleHanger", Vector3.new(head.X, room.y1, head.Z), head, 0.9, FRAME))
end

-- WHAT IS IN IT ----------------------------------------------------------------------

local function buildLamps(parent: Instance)
	local top = room.y1 - room.y0
	-- Only two. They cast shadows, so the floor keeps them out of the hall.
	for _, z in { 14.2, 28.4 } do
		local tray = Kit.metal(block(parent, "LampTray", 27.5, 34.5, top - 0.35, top, z - 0.8, z + 0.8, FRAME))
		local lamp: BasePart = Kit.neon(block(parent, "Lamp", 27.8, 34.2, top - 0.45, top - 0.35, z - 0.45, z + 0.45, WHITE))
		lamp = Props.layer(Props.stand("FlushLamp", parent, CFrame.new(31, room.y1, z), { tray, lamp }, WHITE), "Glow") or lamp
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 120
		light.Range = 24
		-- Dimmer by the window, so the night outside stays readable.
		light.Brightness = if z > 20 then 2 else 2.8
		light.Color = WHITE
		light.Shadows = true
		light.Parent = lamp
		lamp:SetAttribute("RoomLamp", true) -- goes out with the power (client/Lights.luau)
	end
end

-- A low steel cupboard under a window.
local function cupboard(parent: Instance, x0: number, x1: number, z0: number, z1: number)
	local tall = 2.7
	local blocks = {
		Kit.metal(Kit.solid(block(parent, "Cupboard", x0, x1, LIFT, tall, z0, z1, STEEL))),
		block(parent, "CupboardTop", x0 - 0.06, x1 + 0.06, tall, tall + 0.12, z0 - 0.06, z1 + 0.06, FRAME),
	}
	-- Doors on the long side that looks into the room.
	local isWest = x0 < (room.x0 + room.x1) / 2
	local face = if isWest then x1 else x0
	local count = math.max(1, math.floor((z1 - z0) / 2))
	local wide = (z1 - z0) / count
	if Props.has("Cupboard") then
		Props.hide(blocks)
		for index = 1, count do
			local at = CFrame.new((x0 + x1) / 2, room.y0, z0 + (index - 0.5) * wide) * CFrame.Angles(0, if isWest then -math.pi / 2 else math.pi / 2, 0)
			Props.stretch(Props.place("Cupboard", parent, at), at, Vector3.new(wide / 2.4, 1, 1))
		end
		return
	end
	for index = 1, count do
		local z = z0 + (index - 0.5) * wide
		block(parent, "CupboardDoor", face - 0.05, face + 0.05, 0.4, tall - 0.25, z - wide / 2 + 0.1, z + wide / 2 - 0.1, Kit.DARK)
		block(parent, "CupboardGrip", face - 0.12, face + 0.12, tall - 0.75, tall - 0.6, z - 0.35, z + 0.35, Kit.METAL)
	end
end

local function dress(parent: Instance)
	-- Under the windows, clear of the two consoles and every way through.
	cupboard(parent, room.x0 + 0.1, room.x0 + 1.9, 9.4, 16.4)
	cupboard(parent, room.x1 - 1.9, room.x1 - 0.1, 9.4, 14.4)
	local top = 2.82
	-- A field radio and a rolled map. The mug beside them is one to drink from
	-- (Comforts.luau), and so do the radio and the chair work.
	Props.stand("FieldRadio", parent, CFrame.new(room.x0 + 1, room.y0 + top, 11.05) * CFrame.Angles(0, -math.pi / 2, 0), {
		block(parent, "Radio", room.x0 + 0.5, room.x0 + 1.5, top, top + 0.9, 10.2, 11.9, Kit.BLACK),
		Kit.neon(block(parent, "RadioLamp", room.x0 + 1.5, room.x0 + 1.54, top + 0.55, top + 0.65, 10.5, 10.7, AMBER)),
		Kit.rod(parent, "RadioAerial", Vector3.new(room.x0 + 0.7, room.y0 + top + 0.9, 10.4), Vector3.new(room.x0 + 0.7, room.y0 + top + 3, 10.4), 0.07, Kit.METAL),
	}, AMBER)
	Props.stand("MapRoll", parent, CFrame.new(room.x0 + 1.15, room.y0 + top + 0.012, 14.2) * CFrame.Angles(0, math.rad(7), 0), {
		Kit.rod(parent, "Map", Vector3.new(room.x0 + 0.9, room.y0 + top + 0.17, 13), Vector3.new(room.x0 + 1.2, room.y0 + top + 0.17, 15.4), 0.34, Kit.PALE),
	})
	Props.place("SupplyCrateSmall", parent, CFrame.new(room.x1 - 1, room.y0 + top, 10.9) * CFrame.Angles(0, math.rad(84), 0))
	-- Pushed back from the desk into the corner.
	Props.place("Chair", parent, CFrame.new(39.5, room.y0 + LIFT, 25.9) * CFrame.Angles(0, math.rad(140), 0))

	-- A cable run from the relay's rack along the top of the north wall.
	local relay = Base.Consoles.RELAY.base.Position
	for index = 0, 2 do
		local y = room.y0 + HEAD + 0.55 + index * 0.24
		Kit.rod(parent, "Cable", Vector3.new(relay.X + 3, y, room.z0 + 0.15), Vector3.new(room.x1, y, room.z0 + 0.15), 0.18, if index == 1 then Kit.CABLE else Kit.BLACK)
	end

	-- Says what the big window is for. Turned to whoever stands at the desk.
	local x = Base.Consoles.AVIATION.base.X
	local sign = block(parent, "WindowSign", x - 3, x + 3, HEAD + 0.25, room.y1 - room.y0 - 0.2, room.z1 - 0.12, room.z1 - 0.02, FRAME)
	Kit.lettering(Kit.face(sign, Enum.NormalId.Front, 40, 0.4), "COMMS TOWER", 0.1, 0.8, Kit.PALE)
end

-- Where whoever works the desk stands.
function ControlRoom.desk(): Vector3
	return Base.standAt(Base.Consoles.AVIATION)
end

-- What works in here (Comforts.luau): the chair and the radio as dress() places them,
-- and where the mug stands on the other cupboard.
function ControlRoom.comforts(): { chair: CFrame, radio: CFrame, mug: CFrame }
	local top = room.y0 + 2.82
	return {
		chair = CFrame.new(39.5, room.y0 + LIFT, 25.9) * CFrame.Angles(0, math.rad(140), 0),
		radio = CFrame.new(room.x0 + 1, top, 11.05) * CFrame.Angles(0, -math.pi / 2, 0),
		mug = CFrame.new(room.x1 - 1.2, top, 13.4) * CFrame.Angles(0, math.rad(35), 0),
	}
end

function ControlRoom.build(parent: Model)
	local model = Instance.new("Model")
	model.Name = "ControlRoom"
	buildWalls(model)
	buildRoof(model)
	buildFloor(model)
	buildLamps(model)
	dress(model)
	model.Parent = parent
end

return ControlRoom
