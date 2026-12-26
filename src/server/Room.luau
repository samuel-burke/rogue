--!strict
-- Builds the gray-block command base. Positions come from the concept scene,
-- where Z was up: (x, y, z) there is (x, z, -y) here.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Props = require(script.Parent.Props)
local WaterRoom = require(script.Parent.WaterRoom)

local WALL = Color3.fromRGB(152, 150, 143)
local DARK = Color3.fromRGB(70, 72, 71)
local DESK = Color3.fromRGB(88, 91, 89)
local BLACK = Color3.fromRGB(12, 14, 18)
-- Neutral, a little warm. Lights.luau uses the same.
local WHITE = Color3.fromRGB(255, 244, 226)
local DISH = Color3.fromRGB(204, 204, 198)
local LADDER = Color3.fromRGB(196, 158, 64)
local AMBER = Color3.fromRGB(255, 175, 70)

-- The opening in the ceiling above the ladder.
local HOLE_X = NumberRange.new(32, 40)
local HOLE_Z = NumberRange.new(16, 24)

-- The doorway to the server room, in the right wall.
local DOOR_Z = NumberRange.new(-18, -10)
local DOOR_HEIGHT = 11

local GARAGE_WIDTH = 12
local GARAGE_HEIGHT = 10

local Room = {}

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function concrete(p: Part): Part
	p.Material = Enum.Material.Concrete
	return p
end

local function disc(parent: Instance, name: string, radius: number, height: number, bottom: Vector3, color: Color3): Part
	local cframe = CFrame.new(bottom + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local p = part(parent, name, Vector3.new(height, radius * 2, radius * 2), cframe, color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function pointLight(parent: Instance, range: number, brightness: number, color: Color3): PointLight
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	light.Parent = parent
	return light
end

local function buildShell(room: Model)
	local size = Config.RoomSize
	local halfX, height, halfZ = size.X / 2, size.Y, size.Z / 2

	concrete(part(room, "BackWall", Vector3.new(size.X, height, 1), CFrame.new(0, height / 2, -halfZ), WALL))
	-- Front wall, with an open garage door behind spawn.
	for side = -1, 1, 2 do
		local width = halfX - GARAGE_WIDTH / 2
		concrete(part(room, "FrontWall", Vector3.new(width, height, 1), CFrame.new(side * (halfX - width / 2), height / 2, halfZ), WALL))
	end
	concrete(part(room, "FrontWall", Vector3.new(GARAGE_WIDTH, height - GARAGE_HEIGHT, 1), CFrame.new(0, (height + GARAGE_HEIGHT) / 2, halfZ), WALL))
	concrete(part(room, "LeftWall", Vector3.new(1, height, size.Z), CFrame.new(-halfX, height / 2, 0), WALL))

	-- Right wall, with a doorway to the server room.
	local doorZ0, doorZ1 = DOOR_Z.Min, DOOR_Z.Max
	concrete(part(room, "RightWall", Vector3.new(1, height, doorZ0 + halfZ), CFrame.new(halfX, height / 2, (doorZ0 - halfZ) / 2), WALL))
	-- And one to the water room (WaterRoom.luau), further along.
	local wetZ0, wetZ1, wetHeight = WaterRoom.DOOR_Z.Min, WaterRoom.DOOR_Z.Max, WaterRoom.DOOR_HEIGHT
	concrete(part(room, "RightWall", Vector3.new(1, height, wetZ0 - doorZ1), CFrame.new(halfX, height / 2, (doorZ1 + wetZ0) / 2), WALL))
	concrete(part(room, "RightWall", Vector3.new(1, height, halfZ - wetZ1), CFrame.new(halfX, height / 2, (wetZ1 + halfZ) / 2), WALL))
	concrete(part(room, "RightWall", Vector3.new(1, height - wetHeight, wetZ1 - wetZ0), CFrame.new(halfX, (height + wetHeight) / 2, (wetZ0 + wetZ1) / 2), WALL))
	concrete(part(room, "RightWall", Vector3.new(1, height - DOOR_HEIGHT, doorZ1 - doorZ0), CFrame.new(halfX, (height + DOOR_HEIGHT) / 2, (doorZ0 + doorZ1) / 2), WALL))

	-- Ceiling in four pieces, around the ladder opening.
	local function ceiling(x0: number, x1: number, z0: number, z1: number)
		concrete(part(room, "Ceiling", Vector3.new(x1 - x0, 1, z1 - z0), CFrame.new((x0 + x1) / 2, height + 0.5, (z0 + z1) / 2), DARK))
	end
	ceiling(-halfX, HOLE_X.Min, -halfZ, halfZ)
	ceiling(HOLE_X.Max, halfX, -halfZ, halfZ)
	ceiling(HOLE_X.Min, HOLE_X.Max, -halfZ, HOLE_Z.Min)
	ceiling(HOLE_X.Min, HOLE_X.Max, HOLE_Z.Max, halfZ)

	-- Three banks of white lights, front to back. They go out one by one.
	local lights = folder(room, "CeilingLights")
	for bank, z in { 21, 0, -21 } do
		local group = folder(lights, "Bank" .. bank)
		for _, x in { -26, 0, 26 } do
			local panel = part(group, "Panel", Vector3.new(10, 0.4, 6), CFrame.new(x, height - 0.3, z), WHITE)
			panel.Material = Enum.Material.Neon
			-- A spot, not the whole panel: that took three times as long to draw.
			local light = Instance.new("SpotLight")
			light.Face = Enum.NormalId.Bottom
			light.Angle = 140
			light.Range = 33
			light.Brightness = 0.88
			light.Color = WHITE
			-- No shadows, and no further than the floor: with both, and the dark lamps out
			-- (client/LightRooms.luau), the hall went from 52 to 59 frames a second (Dec 25).
			light.Shadows = false
			light.Parent = panel
			-- The frame around it, kept out of the bank: Lights.luau takes everything
			-- in there for a lamp. Its own lens would hide the panel, which changes
			-- colour with the attack.
			local frame = Props.place("CeilingLight", room, CFrame.new(x, height - 0.9, z))
			local lens = frame and frame:FindFirstChild("Glow")
			if lens then
				lens:Destroy()
			end
		end
	end

	-- Floor strips along both side walls. Dark until the attack is being lost.
	local strips = folder(room, "FloorStrips")
	for _, x in { -halfX + 2, halfX - 2 } do
		for _, z in { -20, 0, 20 } do
			local strip = part(strips, "Strip", Vector3.new(0.4, 0.2, 18), CFrame.new(x, 0.1, z), BLACK)
			pointLight(strip, 28, 0, Color3.fromRGB(255, 30, 20))
		end
	end

	part(room, "MapWall", Vector3.new(57.4, 16.4, 0.6), CFrame.new(0, 12.8, -halfZ + 1), BLACK)
	-- EON talks from here, behind anyone facing the map.
	part(room, "Speaker", Vector3.new(3, 2, 0.6), CFrame.new(0, 16, halfZ - 0.8), BLACK)
end

local function buildTable(room: Model)
	local center = Vector3.new(Config.TablePosition.X, 0, Config.TablePosition.Z)
	disc(room, "Platform", 12, 0.7, center, DARK).Material = Enum.Material.DiamondPlate
	disc(room, "TableBase", 3.5, 2.4, center + Vector3.new(0, 0.7, 0), DARK).Material = Enum.Material.Metal
	disc(room, "TableTop", 5, 0.5, center + Vector3.new(0, 3.1, 0), DESK).Material = Enum.Material.Metal
	part(room, "ScreenPost", Vector3.new(0.6, 2.4, 0.6), CFrame.new(center + Vector3.new(0, 4.8, -0.2)), DARK)
	part(
		room,
		"TableScreen",
		Vector3.new(7, 4, 0.3),
		CFrame.new(center + Vector3.new(0, 7, 0.5)) * CFrame.Angles(math.rad(-20), 0, 0),
		BLACK
	)
end

-- A desk with three screens facing the player.
local function buildStation(parent: Instance, info: Config.Station)
	local station = Instance.new("Model")
	station.Name = info.name
	local base = CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)
	local small = Vector3.new(3.4, 3.2, 0.3)
	part(station, "Desk", Vector3.new(11.6, 3, 4), base * CFrame.new(0, 1.5, 0), DESK)
	part(station, "LeftScreen", small, base * CFrame.new(-4.3, 5.1, -0.6) * CFrame.Angles(0, 0.42, 0), BLACK)
	part(station, "LogScreen", Vector3.new(5.1, 3.2, 0.3), base * CFrame.new(0, 5.1, -1.2), BLACK)
	part(station, "RightScreen", small, base * CFrame.new(4.3, 5.1, -0.6) * CFrame.Angles(0, -0.42, 0), BLACK)
	part(station, "Sign", Vector3.new(6.3, 1.2, 0.3), base * CFrame.new(0, 7.5, -1.2), BLACK)
	-- A plain work lamp with a hint of the station's colour, as client/Lights.luau has it.
	local glow = Color3.fromRGB(255, 226, 190):Lerp(info.color, 0.22)
	local lamp = part(station, "Lamp", Vector3.new(11.6, 0.15, 0.1), base * CFrame.new(0, 2.8, 2.05), glow)
	lamp.Material = Enum.Material.Neon
	pointLight(lamp, 14, 0.6, glow)
	station.Parent = parent
end

local function buildRoof(room: Model)
	local size = Config.RoomSize
	local halfX, halfZ = size.X / 2, size.Z / 2
	local top = size.Y + 1

	local roof = Instance.new("Model")
	roof.Name = "Roof"
	for _, z in { -halfZ, halfZ } do
		concrete(part(roof, "Edge", Vector3.new(size.X, 4, 1), CFrame.new(0, top + 2, z), WALL))
	end
	for _, x in { -halfX, halfX } do
		concrete(part(roof, "Edge", Vector3.new(1, 4, size.Z), CFrame.new(x, top + 2, 0), WALL))
	end

	-- The ladder stands at the edge of the opening, so climbing over the top
	-- puts you on the roof.
	local ladder = Instance.new("TrussPart")
	ladder.Name = "Ladder"
	ladder.Anchored = true
	ladder.Size = Vector3.new(2, top, 2)
	ladder.CFrame = CFrame.new(Config.LadderPosition + Vector3.new(0, top / 2, 0))
	ladder.Color = LADDER
	ladder.Parent = roof
	local sign = part(roof, "LadderSign", Vector3.new(5, 1.4, 0.3), CFrame.new(Config.LadderPosition + Vector3.new(-4, 9, 0)), BLACK)
	sign.CanCollide = false -- it hangs in the way of whoever climbs that side

	local panel = Config.RoofPanelPosition
	part(roof, "PanelPost", Vector3.new(1, 3, 1), CFrame.new(panel.X, top + 1.5, panel.Z), DARK)
	part(roof, "PanelScreen", Vector3.new(6, 5, 0.4), CFrame.new(panel.X, top + 5, panel.Z), BLACK)

	local mast = Vector3.new(panel.X - 14, top, panel.Z - 8)
	part(roof, "Mast", Vector3.new(1.4, 12, 1.4), CFrame.new(mast + Vector3.new(0, 6, 0)), DESK)
	local dish = part(roof, "Dish", Vector3.new(1, 11, 11), CFrame.new(mast + Vector3.new(0, 13, 0)) * CFrame.Angles(0, 0, math.rad(35)), DISH)
	dish.Shape = Enum.PartType.Cylinder

	-- The third would stand in the control room.
	for _, x in if Config.BiggerBase then { -30, panel.X } else { -30, panel.X, 30 } do
		Props.place("Bollard", roof, CFrame.new(x, top, panel.Z + 12), AMBER)
		local lamp = part(roof, "RoofLamp", Vector3.new(0.4, 0.2, 0.4), CFrame.new(x, top + 3.1, panel.Z + 12), AMBER)
		lamp.Material = Enum.Material.Neon
		-- Shadows keep the roof light from shining through the ceiling.
		pointLight(lamp, 36, 1.2, AMBER).Shadows = true
	end
	roof.Parent = room
end

-- A long red room full of servers, with the core at the far end.
local function buildServerRoom(room: Model)
	local x0, x1 = Config.RoomSize.X / 2, 84
	local z, width, height = Config.CorePanelPosition.Z, 20, 14
	local middle, length = (x0 + x1) / 2, x1 - x0
	local RED = Color3.fromRGB(255, 45, 30)

	local server = Instance.new("Model")
	server.Name = "ServerRoom"
	concrete(part(server, "Floor", Vector3.new(length, 1, width), CFrame.new(middle, -0.5, z), DARK)).MaterialVariant = "BunkerFloor"
	concrete(part(server, "Ceiling", Vector3.new(length, 1, width), CFrame.new(middle, height + 0.5, z), DARK))
	concrete(part(server, "EndWall", Vector3.new(1, height, width), CFrame.new(x1, height / 2, z), DARK))
	for side = -1, 1, 2 do
		concrete(part(server, "SideWall", Vector3.new(length, height, 1), CFrame.new(middle, height / 2, z + side * width / 2), DARK))
		local strip = part(server, "Strip", Vector3.new(length, 0.2, 0.3), CFrame.new(middle, 0.1, z + side * 5), RED)
		strip.Material = Enum.Material.Neon
		for index = 0, 5 do
			local x = x0 + 5 + index * 4.4
			local rack = part(server, "Rack", Vector3.new(4, 12, 3), CFrame.new(x, 6, z + side * 8), BLACK)
			rack.Transparency = 1
			rack.CastShadow = false
			Props.place("ServerRack", server, CFrame.new(x, 0, z + side * 8) * CFrame.Angles(0, if side < 0 then math.pi else 0, 0), RED)
		end
	end
	for _, x in { x0 + 10, x0 + 26 } do
		pointLight(part(server, "Lamp", Vector3.new(4, 0.3, 2), CFrame.new(x, height - 0.2, z), RED), 28, 1.5, RED).Shadows = Config.BiggerBase -- the stairs are next door
	end

	local core = disc(server, "Core", 2.5, 12, Vector3.new(77, 0.5, z), Color3.fromRGB(255, 225, 215))
	core.Transparency = 1
	core.CastShadow = false
	pointLight(core, 30, 2, RED)
	Props.place("ServerCore", server, CFrame.new(77, 0, z) * CFrame.Angles(0, math.rad(90), 0), RED)
	local facing = CFrame.Angles(0, math.rad(-90), 0)
	part(server, "CoreScreen", Vector3.new(9, 6, 0.4), CFrame.new(Config.CorePanelPosition + Vector3.new(2.5, 2.6, 0)) * facing, BLACK)
	Props.place("ScreenFrame", server, CFrame.new(Config.CorePanelPosition + Vector3.new(2.5, -3, 0)) * CFrame.Angles(0, math.rad(90), 0), RED)

	local door = part(server, "Door", Vector3.new(1.4, DOOR_HEIGHT, DOOR_Z.Max - DOOR_Z.Min), CFrame.new(x0, DOOR_HEIGHT / 2, z), BLACK)
	door:SetAttribute("Height", DOOR_HEIGHT)
	door.Transparency = 1
	door.CastShadow = false
	Props.fit("ServerDoor", door, CFrame.new(0, -DOOR_HEIGHT / 2, 0) * CFrame.Angles(0, math.rad(90), 0), RED)
	part(server, "DoorSign", Vector3.new(8, 1.4, 0.3), CFrame.new(x0 - 0.8, DOOR_HEIGHT + 1.2, z) * facing, BLACK)
	server.Parent = room
end

function Room.build(): Model
	local room = Instance.new("Model")
	room.Name = "CommandRoom"
	buildShell(room)
	buildTable(room)
	local stations = folder(room, "Stations")
	for _, info in Config.Stations do
		buildStation(stations, info)
	end
	buildRoof(room)
	buildServerRoom(room)
	room.Parent = Workspace
	return room
end

return Room
