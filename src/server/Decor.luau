--!strict
-- Set dressing for the command base, built from plain Parts after Room.build.
-- Nothing here changes how the game plays. Every name starts with "Decor" so
-- it cannot shadow a part that is looked up by name.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)
local RoofDecor = require(script.Parent.RoofDecor)
local BaseDecor = require(script.Parent.BaseDecor)

local TRIM, DARK, BLACK, METAL = Kit.TRIM, Kit.DARK, Kit.BLACK, Kit.METAL
local GLOW, RED_GLOW, HAZARD = Kit.GLOW, Kit.RED_GLOW, Kit.HAZARD
local part, box, solid, neon, metal = Kit.part, Kit.box, Kit.solid, Kit.neon, Kit.metal
local rod, ring = Kit.rod, Kit.ring

local PRINT = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
local CEILING = Color3.fromRGB(132, 131, 125)
-- Dull insulation. The bright orange belongs to POWER.
local WIRE = Color3.fromRGB(116, 98, 74)

local Decor = {}

-- Rows of keys painted on the top of a keyboard.
local function drawKeys(keyboard: BasePart)
	local gui = Kit.face(keyboard, Enum.NormalId.Top, 50, 1)
	local key = Color3.fromRGB(160, 160, 152)
	for row = 0, 2 do
		for column = 0, 10 do
			Kit.rect(gui, 5 + column * 12, 4 + row * 11, 10, 9, key)
		end
	end
	Kit.rect(gui, 40, 37, 60, 8, key)
end

-- A real layout for the console's own keyboard, which is black on black: a thin
-- plate over its caps with keys that can be read.
local KEY_ROWS = {
	{ { "ESC", 1, true }, { "1" }, { "2" }, { "3" }, { "4" }, { "5" }, { "6" }, { "7" }, { "8" }, { "9" }, { "0" }, { "-" }, { "DEL" } },
	{ { "TAB", 1.5 }, { "Q" }, { "W" }, { "E" }, { "R" }, { "T" }, { "Y" }, { "U" }, { "I" }, { "O" }, { "P" }, { "/", 1.5 } },
	{ { "CAPS", 1.75 }, { "A" }, { "S" }, { "D" }, { "F" }, { "G" }, { "H" }, { "J" }, { "K" }, { "L" }, { "ENTER", 2.25, true } },
	{ { "SHIFT", 2.25 }, { "Z" }, { "X" }, { "C" }, { "V" }, { "B" }, { "N" }, { "M" }, { "," }, { "." }, { "SHIFT", 1.75 } },
	{ { "CTRL", 1.5 }, { "ALT", 1.5 }, { "", 7 }, { "ALT", 1.5 }, { "CTRL", 1.5 } },
} :: { { { any } } }
local KEY = Color3.fromRGB(74, 80, 84)
local KEY_ACCENT = Color3.fromRGB(176, 120, 48)
local KEY_WORD = Color3.fromRGB(226, 230, 232)
local function readableKeys(parent: Instance, base: CFrame)
	local tilt = math.atan(0.14 / 1.08)
	local plate = part(parent, "KeyPlate", Vector3.new(1.1, 0.05, 3.24), base * CFrame.new(0, 3.175, 0.86) * CFrame.Angles(tilt, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), Color3.fromRGB(20, 22, 24))
	local gui = Kit.face(plate, Enum.NormalId.Top, 100, 0.8)
	gui.MaxDistance = 40
	local unit, left, tall = 23.2, 6, 20.6
	for row, keys in KEY_ROWS do
		local x = left
		for _, info in keys do
			local wide = (info[2] or 1) * unit
			local key = Instance.new("TextLabel")
			key.Position = UDim2.fromOffset(x + 1, 4 + (row - 1) * tall)
			key.Size = UDim2.fromOffset(wide - 2, tall - 2)
			key.BackgroundColor3 = if info[3] then KEY_ACCENT else KEY
			key.BorderSizePixel = 0
			key.FontFace = PRINT
			key.Text = info[1]
			key.TextSize = if #(info[1] :: string) > 1 then 8 else 12
			key.TextColor3 = KEY_WORD
			key.Parent = gui
			x += wide
		end
	end
end

local function dressStation(parent: Instance, info: Config.Station)
	local base = CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)

	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		return part(parent, name, size, base * offset, color)
	end

	local console = Props.place("StationConsole", parent, base * CFrame.Angles(0, math.pi, 0), info.color:Lerp(BLACK, 0.62))
	if console then
		-- Its lights go by the same name as the plain desk's, so they are worked
		-- the same way (client/Lights.luau).
		local glow = console:FindFirstChild("Glow")
		if glow then
			glow.Name = "DecorDeskLeg"
			glow:SetAttribute("Station", info.name)
		end
		readableKeys(parent, base)
		Props.place("Chair", parent, base * CFrame.new(4.2, 0, 4.1) * CFrame.Angles(0, -0.5, 0))
		return
	end

	-- A slim desk: a thin top on end panels, open underneath. The room's lamp
	-- is the glowing front edge, and these two legs carry the colour down.
	metal(piece("Desktop", Vector3.new(11.9, 0.3, 4.1), CFrame.new(0, 3, 0), DARK))
	for _, x in { -5.6, 5.6 } do
		metal(piece("DeskEnd", Vector3.new(0.3, 2.85, 3.6), CFrame.new(x, 1.425, -0.1), TRIM))
		local leg = neon(piece("DeskLeg", Vector3.new(0.14, 2.7, 0.1), CFrame.new(x, 1.35, 1.75), info.color:Lerp(BLACK, 0.3)))
		leg:SetAttribute("Station", info.name)
	end
	metal(piece("DeskBack", Vector3.new(10.9, 1.5, 0.2), CFrame.new(0, 2.1, -1.7), TRIM))

	-- A rim and a foot for each of the three screens. The sides match the
	-- room's screen positions.
	local function stand(screen: CFrame, width: number)
		piece("Bezel", Vector3.new(width + 0.16, 3.36, 0.1), screen * CFrame.new(0, 0, -0.2), BLACK)
		metal(piece("StandFoot", Vector3.new(1.5, 0.08, 0.9), screen * CFrame.new(0, -1.91, -0.2), METAL))
	end
	stand(CFrame.new(0, 5.1, -1.2), 5.1)
	for side = -1, 1, 2 do
		local screen = CFrame.new(side * 4.3, 5.1, -0.6) * CFrame.Angles(0, -side * 0.42, 0)
		stand(screen, 3.4)
		metal(piece("StandNeck", Vector3.new(0.3, 1.5, 0.2), screen * CFrame.new(0, -1.2, -0.37), METAL))
	end
	-- The middle stand runs on up to hold the sign.
	metal(piece("SignPost", Vector3.new(0.3, 4, 0.2), CFrame.new(0, 5.1, -1.45), METAL))

	drawKeys(piece("Keyboard", Vector3.new(2.8, 0.14, 0.95), CFrame.new(-0.3, 3.22, 0.95), BLACK))
	piece("Mouse", Vector3.new(0.36, 0.16, 0.56), CFrame.new(1.6, 3.23, 1), METAL)
	local mug = piece("Mug", Vector3.new(0.65, 0.5, 0.5), CFrame.new(2.9, 3.475, 0.9) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(185, 185, 175))
	mug.Shape = Enum.PartType.Cylinder
	piece("Paper", Vector3.new(1.1, 0.05, 0.85), CFrame.new(-3.5, 3.175, 0.9) * CFrame.Angles(0, 0.25, 0), Color3.fromRGB(180, 176, 164))

	-- An office chair, pushed to one side so it never hides a screen.
	local chair = CFrame.new(4.2, 0, 4.1) * CFrame.Angles(0, -0.5, 0)
	local foot = piece("ChairFoot", Vector3.new(0.18, 1.9, 1.9), chair * CFrame.new(0, 0.14, 0) * CFrame.Angles(0, 0, math.rad(90)), BLACK)
	foot.Shape = Enum.PartType.Cylinder
	metal(piece("ChairStem", Vector3.new(0.3, 1.4, 0.3), chair * CFrame.new(0, 0.9, 0), METAL))
	piece("ChairSeat", Vector3.new(1.9, 0.3, 1.8), chair * CFrame.new(0, 1.7, 0), BLACK)
	metal(piece("ChairSpine", Vector3.new(0.3, 1, 0.15), chair * CFrame.new(0, 2.2, 0.95), METAL))
	piece("ChairBack", Vector3.new(1.8, 2, 0.25), chair * CFrame.new(0, 3.2, 1.05) * CFrame.Angles(math.rad(8), 0, 0), BLACK)
	for _, x in { -1.05, 1.05 } do
		piece("ChairArm", Vector3.new(0.22, 0.18, 1.2), chair * CFrame.new(x, 2.4, 0.1), DARK)
	end
end

local function dressTable(parent: Instance)
	local center = Vector3.new(Config.TablePosition.X, 0, Config.TablePosition.Z)
	-- Around the edge of the platform and of the table top.
	ring(parent, "PlatformLip", center + Vector3.new(0, 0.76, 0), 11.7, 20, 0.16, 0.7, Kit.PAINT)
	-- Small step lamps, which also turn red in an attack.
	for index = 1, 10 do
		local cframe = CFrame.new(center + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, index / 10 * math.pi * 2, 0) * CFrame.new(0, 0, 12.05)
		neon(part(parent, "PlatformEdge", Vector3.new(1.2, 0.2, 0.2), cframe, GLOW))
	end
	if Props.has("CommandTable") then
		Props.place("CommandTable", parent, CFrame.new(center + Vector3.new(0, 0.7, 0)) * CFrame.Angles(0, math.pi, 0), GLOW)
		return
	end
	ring(parent, "TableRim", center + Vector3.new(0, 3.72, 0), 4.7, 8, 0.24, 0.4, METAL)
	for index = 1, 8 do
		local angle = (index - 0.5) / 8 * math.pi * 2
		local cframe = CFrame.new(center + Vector3.new(0, 1.9, 0)) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, 3.55)
		metal(part(parent, "TableFin", Vector3.new(0.45, 2.4, 0.5), cframe, TRIM))
	end
end

local function dressSideWalls(parent: Instance)
	local halfX = Config.RoomSize.X / 2
	local height = Config.RoomSize.Y

	for side = -1, 1, 2 do
		-- The left wall leaves the directory clear. The right wall leaves the
		-- server room doorway and its sign clear.
		local ribs = if side < 0 then { -28.5, -19, -9.5, 0, 9.5, 28.5 } else { -28.5, 0, 9.5, 19, 28.5 }
		for _, z in ribs do
			metal(solid(box(parent, "Rib", side * (halfX - 1), height / 2, z, 1, height, 1.4, TRIM)))
			BaseDecor.strip(parent, "RibLine", Vector3.new(side * (halfX - 1.5), 11.5, z), Vector3.new(-side, 0, 0))
		end
		-- A cable tray high up, with two runs of cable. The right one stops
		-- short of the ladder opening.
		local front = if side < 0 then 33 else 15
		local x = side * (halfX - 2.2)
		metal(box(parent, "Tray", x, 21.5, (front - 33) / 2, 2.2, 0.2, front + 33, METAL))
		rod(parent, "Cable", Vector3.new(x - 0.4, 21.85, -33), Vector3.new(x - 0.4, 21.85, front), 0.45, BLACK)
		rod(parent, "Cable", Vector3.new(x + 0.4, 21.85, -33), Vector3.new(x + 0.4, 21.85, front), 0.45, WIRE)
	end

	-- A frame around the server room doorway. The door slides up behind it.
	for _, z in { -18.55, -9.45 } do
		metal(box(parent, "DoorFrame", halfX - 1, 5.75, z, 1, 11.5, 0.9, METAL))
	end
	box(parent, "DoorFrame", halfX - 1.25, 11.2, -14, 0.5, 0.35, 8.2, METAL)
	-- Heavy posts either side, a painted line on each jamb and a plate behind the
	-- sign. The door's face stays in front of the plate as it slides up.
	for _, z in { -19.6, -8.4 } do
		metal(box(parent, "DoorPost", halfX - 0.9, 6.6, z, 0.8, 13.2, 1.1, TRIM))
	end
	for _, z in { -18.55, -9.45 } do
		box(parent, "JambPaint", halfX - 1.55, 5.4, z, 0.12, 10, 0.25, Kit.PAINT)
	end
	box(parent, "DoorHeader", halfX - 0.58, 12.4, -14, 0.1, 2.6, 10, DARK)
end

-- Yellow and black bands painted on the face towards the room.
local function hazard(target: BasePart)
	local gui = Kit.face(target, Enum.NormalId.Front, 20, 1)
	local width, height = target.Size.X * 20, target.Size.Y * 20
	local upright = height > width
	local length = if upright then height else width
	for at = 0, length - 1, 36 do
		local run = math.min(18, length - at)
		if upright then
			Kit.rect(gui, 0, at, width, run, BLACK)
		else
			Kit.rect(gui, at, 0, run, height, BLACK)
		end
	end
end

-- The frame and rolled-up shutter around the garage opening, which is twelve
-- studs wide and ten high.
local function dressGarage(parent: Instance)
	local halfZ = Config.RoomSize.Z / 2
	for side = -1, 1, 2 do
		hazard(box(parent, "GarageJamb", side * 6.75, 5.3, halfZ - 1.1, 1.4, 10.6, 1.2, HAZARD))
		box(parent, "ShutterBracket", side * 7.3, 12.5, halfZ - 1.3, 0.5, 2.2, 1.6, TRIM)
	end
	hazard(box(parent, "GarageHeader", 0, 11, halfZ - 1.1, 14.9, 1, 1.2, HAZARD))
	metal(box(parent, "ShutterLip", 0, 10.25, halfZ - 0.75, 12, 0.5, 0.3, METAL))
	metal(rod(parent, "ShutterRoll", Vector3.new(-7.1, 12.5, halfZ - 1.3), Vector3.new(7.1, 12.5, halfZ - 1.3), 1.7, METAL))
end

local function dressEndWalls(parent: Instance, room: Instance)
	local halfX, halfZ = Config.RoomSize.X / 2, Config.RoomSize.Z / 2
	local height = Config.RoomSize.Y

	-- Back wall: a steel frame around the map, armour plate at both sides and
	-- pillars, two of them with strip lights.
	for _, y in { 3.8, 21.8 } do
		metal(box(parent, "MapFrame", 0, y, -halfZ + 0.8, 59, 0.35, 0.3, TRIM))
	end
	for side = -1, 1, 2 do
		metal(box(parent, "MapPost", side * 29.9, height / 2, -halfZ + 0.9, 1.4, height, 0.8, TRIM))
		BaseDecor.strip(parent, "MapTrim", Vector3.new(side * 29.9, 11.5, -halfZ + 1.3), Vector3.zAxis)
		local plate = metal(box(parent, "BackPanel", side * 35.5, 12.3, -halfZ + 0.8, 7, 18.6, 0.6, DARK))
		BaseDecor.armour(plate, Enum.NormalId.Back)
		metal(box(parent, "Rib", side * (halfX - 1.4), height / 2, -halfZ + 1.1, 1.8, height, 1.2, TRIM))
	end

	-- Front wall, behind spawn: pillars with strip lights. Only a flat plate
	-- goes behind the speaker.
	for _, x in { -35, -21, 21, 35 } do
		metal(box(parent, "Rib", x, height / 2, halfZ - 1, 1.4, height, 1, TRIM))
		BaseDecor.strip(parent, "MapTrim", Vector3.new(x, 11.5, halfZ - 1.5), -Vector3.zAxis)
	end
	local plate = metal(box(parent, "SpeakerPlate", 0, 16, halfZ - 0.6, 8, 5, 0.2, DARK))
	if Props.stand("Loudspeaker", parent, CFrame.new(0, 16, halfZ - 0.5), { plate }) then
		-- EON's voice still comes out of the plain one (client/EonVoice.luau).
		local speaker = room:FindFirstChild("Speaker")
		if speaker and speaker:IsA("BasePart") then
			speaker.Transparency = 1
			speaker.CastShadow = false
		end
	end
	dressGarage(parent)
end

local function dressCeiling(parent: Instance)
	local halfX, halfZ = Config.RoomSize.X / 2, Config.RoomSize.Z / 2
	local height = Config.RoomSize.Y

	-- Deep steel beams between the three banks of lights, missing the ladder
	-- hole, and one along the top of each side wall.
	for _, z in { -28.5, -13.5, -7, 7, 13.5, 28.5 } do
		metal(box(parent, "Beam", 0, height - 1, z, 83, 2, 1.5, TRIM))
	end
	-- Short strips under two beams keep the ceiling from reading as a void, and
	-- turn red with the others.
	for _, z in { -13.5, 13.5 } do
		for _, x in { -26, -9, 9, 26 } do
			metal(box(parent, "StripTray", x, height - 2.1, z, 8, 0.2, 1, DARK))
			neon(box(parent, "MapTrim", x, height - 2.22, z, 7.4, 0.1, 0.3, GLOW))
		end
	end
	for side = -1, 1, 2 do
		metal(box(parent, "Beam", side * (halfX - 1), height - 1.2, 0, 1.6, 2.4, halfZ * 2 - 1, TRIM))
	end
	for _, x in { -17.5, 17.5 } do
		metal(rod(parent, "Pipe", Vector3.new(x, 22.4, -halfZ + 0.5), Vector3.new(x, 22.4, halfZ - 0.5), 2.2, METAL))
		for _, z in { -13.5, 13.5 } do
			box(parent, "Hanger", x, 23.5, z, 0.3, 1, 0.5, DARK)
		end
		for _, z in { -21, 21 } do
			rod(parent, "PipeCollar", Vector3.new(x, 22.4, z - 0.35), Vector3.new(x, 22.4, z + 0.35), 2.6, DARK)
		end
	end
end

local function dressServerRoom(parent: Instance)
	local x0 = Config.RoomSize.X / 2
	local z = Config.CorePanelPosition.Z

	for _, x in { 47.5, 56, 64, 74 } do
		box(parent, "ServerBeam", x, 13.55, z, 0.9, 0.9, 19, BLACK)
	end
	for side = -1, 1, 2 do
		metal(rod(parent, "ServerPipe", Vector3.new(x0 + 1, 12.7, z + side * 5.5), Vector3.new(83, 12.7, z + side * 5.5), 0.7, TRIM))
	end
end

function Decor.build(room: Model)
	local decor = Instance.new("Model")
	decor.Name = "Decor"
	for _, info in Config.Stations do
		dressStation(decor, info)
	end
	-- The room's solid desk blocks stay for bumping into, but the slim desks
	-- built here are what shows.
	local stations = room:FindFirstChild("Stations")
	if stations then
		for _, info in Config.Stations do
			local station = stations:FindFirstChild(info.name)
			local desk = station and station:FindFirstChild("Desk")
			if desk and desk:IsA("BasePart") then
				desk.Transparency = 1
				desk.CastShadow = false
			end
		end
	end
	-- The same for what the modelled console and table stand in for.
	local function unseen(owner: Instance?, name: string)
		local old = owner and owner:FindFirstChild(name)
		if old and old:IsA("BasePart") then
			old.Transparency = 1
			old.CastShadow = false
		end
	end
	if Props.has("StationConsole") and stations then
		for _, info in Config.Stations do
			unseen(stations:FindFirstChild(info.name), "Lamp")
		end
	end
	if Props.has("CommandTable") then
		for _, name in { "TableBase", "TableTop", "ScreenPost" } do
			unseen(room, name)
		end
	end
	-- The room's own ceiling, which is also the roof's floor, is too dark to see.
	for _, item in room:GetChildren() do
		if item.Name == "Ceiling" and item:IsA("BasePart") then
			item.Color = CEILING
		end
	end
	BaseDecor.build(decor, room)
	dressTable(decor)
	dressSideWalls(decor)
	dressEndWalls(decor, room)
	dressCeiling(decor)
	RoofDecor.build(decor, room)
	dressServerRoom(decor)
	decor.Parent = room
end

return Decor
