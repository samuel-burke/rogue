--!strict
-- Set dressing for the command base, built from plain Parts after Room.build.
-- Nothing here changes how the game plays. Every name starts with "Decor" so
-- it cannot shadow a part that is looked up by name.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)
local RoofDecor = require(script.Parent.RoofDecor)

local TRIM, DARK, BLACK, METAL = Kit.TRIM, Kit.DARK, Kit.BLACK, Kit.METAL
local GLOW, RED_GLOW, CABLE, HAZARD = Kit.GLOW, Kit.RED_GLOW, Kit.CABLE, Kit.HAZARD
local part, box, solid, neon, metal = Kit.part, Kit.box, Kit.solid, Kit.neon, Kit.metal
local rod, ring = Kit.rod, Kit.ring

local CEILING = Color3.fromRGB(104, 118, 140)

local Decor = {}

-- Rows of keys painted on the top of a keyboard.
local function drawKeys(keyboard: BasePart)
	local gui = Kit.face(keyboard, Enum.NormalId.Top, 50, 1)
	local key = Color3.fromRGB(140, 154, 174)
	for row = 0, 2 do
		for column = 0, 10 do
			Kit.rect(gui, 5 + column * 12, 4 + row * 11, 10, 9, key)
		end
	end
	Kit.rect(gui, 40, 37, 60, 8, key)
end

local function dressStation(parent: Instance, info: Config.Station)
	local base = CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)

	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		return part(parent, name, size, base * offset, color)
	end

	-- A slim desk: a thin top on end panels, open underneath. The room's lamp
	-- is the glowing front edge, and these two legs carry the colour down.
	piece("Desktop", Vector3.new(11.9, 0.3, 4.1), CFrame.new(0, 3, 0), DARK)
	for _, x in { -5.6, 5.6 } do
		piece("DeskEnd", Vector3.new(0.3, 2.85, 3.6), CFrame.new(x, 1.425, -0.1), TRIM)
		local leg = neon(piece("DeskLeg", Vector3.new(0.14, 2.7, 0.1), CFrame.new(x, 1.35, 1.75), info.color:Lerp(BLACK, 0.3)))
		leg:SetAttribute("Station", info.name)
	end
	piece("DeskBack", Vector3.new(10.9, 1.5, 0.2), CFrame.new(0, 2.1, -1.7), TRIM)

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
	ring(parent, "PlatformEdge", center + Vector3.new(0, 0.76, 0), 11.7, 20, 0.16, 0.7, GLOW)
	ring(parent, "PlatformInlay", center + Vector3.new(0, 0.73, 0), 7.5, 12, 0.06, 0.15, GLOW)
	ring(parent, "TableRim", center + Vector3.new(0, 3.72, 0), 4.7, 8, 0.24, 0.4, METAL)
	for index = 1, 8 do
		local angle = (index - 0.5) / 8 * math.pi * 2
		local cframe = CFrame.new(center + Vector3.new(0, 1.9, 0)) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, 3.55)
		part(parent, "TableFin", Vector3.new(0.45, 2.4, 0.5), cframe, TRIM)
	end
end

local function dressFloor(parent: Instance)
	local halfX, halfZ = Config.RoomSize.X / 2, Config.RoomSize.Z / 2
	for index = -4, 4 do
		box(parent, "Seam", index * 8, 0.01, 0, 0.08, 0.02, halfZ * 2 - 1, BLACK)
	end
	for index = -3, 3 do
		box(parent, "Seam", 0, 0.01, index * 8, halfX * 2 - 1, 0.02, 0.08, BLACK)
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
			solid(box(parent, "Rib", side * (halfX - 1), height / 2, z, 1, height, 1.4, TRIM))
			neon(box(parent, "RibLine", side * (halfX - 1.55), 10, z, 0.12, 16, 0.3, GLOW))
		end
		local bays = if side < 0 then { -23.75, -14.25, -4.75, 4.75 } else { -23.75, -4.75, 4.75, 14.25, 23.75 }
		for _, z in bays do
			box(parent, "WallPanel", side * (halfX - 0.65), 5.5, z, 0.3, 8, 6.6, DARK)
			box(parent, "WallPanel", side * (halfX - 0.65), 14.5, z, 0.3, 7, 6.6, DARK)
		end
		-- A cable tray high up, with two runs of cable. The right one stops
		-- short of the ladder opening.
		local front = if side < 0 then 33 else 15
		local x = side * (halfX - 2.2)
		metal(box(parent, "Tray", x, 21.5, (front - 33) / 2, 2.2, 0.2, front + 33, METAL))
		rod(parent, "Cable", Vector3.new(x - 0.4, 21.85, -33), Vector3.new(x - 0.4, 21.85, front), 0.45, BLACK)
		rod(parent, "Cable", Vector3.new(x + 0.4, 21.85, -33), Vector3.new(x + 0.4, 21.85, front), 0.45, CABLE)
	end

	-- A frame around the server room doorway. The door slides up behind it.
	for _, z in { -18.55, -9.45 } do
		box(parent, "DoorFrame", halfX - 1, 5.75, z, 1, 11.5, 0.9, METAL)
	end
	box(parent, "DoorFrame", halfX - 1.25, 11.2, -14, 0.5, 0.35, 8.2, METAL)
	-- Heavy posts either side, a lit line on each jamb and a plate behind the
	-- sign. The door's face stays in front of the plate as it slides up.
	for _, z in { -19.6, -8.4 } do
		box(parent, "DoorPost", halfX - 0.9, 6.6, z, 0.8, 13.2, 1.1, TRIM)
	end
	for _, z in { -18.55, -9.45 } do
		neon(box(parent, "MapTrim", halfX - 1.55, 5.4, z, 0.12, 10, 0.25, GLOW))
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

local function dressEndWalls(parent: Instance)
	local halfX, halfZ = Config.RoomSize.X / 2, Config.RoomSize.Z / 2
	local height = Config.RoomSize.Y

	-- Back wall: a lit frame around the map, slatted panels at both sides and
	-- pillars with upright light lines.
	for _, y in { 3.8, 21.8 } do
		neon(box(parent, "MapTrim", 0, y, -halfZ + 0.8, 59, 0.25, 0.3, GLOW))
	end
	for side = -1, 1, 2 do
		box(parent, "MapPost", side * 29.9, height / 2, -halfZ + 0.9, 1.4, height, 0.8, TRIM)
		neon(box(parent, "MapTrim", side * 29.9, 11.5, -halfZ + 1.35, 0.3, 17, 0.12, GLOW))
		box(parent, "BackPanel", side * 35.5, 12.3, -halfZ + 0.8, 7, 18.6, 0.6, DARK)
		for index = 0, 5 do
			local y = 5 + index * 2.9
			if index % 2 == 0 then
				box(parent, "Slat", side * 35.5, y, -halfZ + 1.2, 5.6, 0.2, 0.2, METAL)
			else
				neon(box(parent, "Slat", side * 35.5, y, -halfZ + 1.2, 5.6, 0.18, 0.2, GLOW))
			end
		end
		box(parent, "Rib", side * (halfX - 1.4), height / 2, -halfZ + 1.1, 1.8, height, 1.2, TRIM)
		neon(box(parent, "MapTrim", side * (halfX - 1.4), 10, -halfZ + 1.75, 0.3, 16, 0.12, GLOW))
	end

	-- Front wall, behind spawn: pillars, slatted panels and a long light line
	-- each side of the garage. Only a flat plate goes behind the speaker.
	for _, x in { -35, -21, 21, 35 } do
		box(parent, "Rib", x, height / 2, halfZ - 1, 1.4, height, 1, TRIM)
		neon(box(parent, "MapTrim", x, 10, halfZ - 1.55, 0.3, 16, 0.12, GLOW))
	end
	for _, x in { -28, -14, 14, 28 } do
		box(parent, "WallPanel", x, 10, halfZ - 0.65, 10, 14, 0.3, DARK)
		for _, y in { 6.5, 13.5 } do
			box(parent, "Slat", x, y, halfZ - 0.9, 8, 0.2, 0.2, METAL)
		end
	end
	for side = -1, 1, 2 do
		neon(box(parent, "MapTrim", side * 24.5, 19.5, halfZ - 0.7, 33, 0.25, 0.3, GLOW))
	end
	box(parent, "SpeakerPlate", 0, 16, halfZ - 0.6, 8, 5, 0.2, DARK)
	dressGarage(parent)
end

local function dressCeiling(parent: Instance)
	local halfX, halfZ = Config.RoomSize.X / 2, Config.RoomSize.Z / 2
	local height = Config.RoomSize.Y

	-- Deep steel beams between the three banks of lights, missing the ladder
	-- hole, and one along the top of each side wall.
	for _, z in { -28.5, -13.5, -7, 7, 13.5, 28.5 } do
		box(parent, "Beam", 0, height - 1, z, 83, 2, 1.5, TRIM)
	end
	-- Thin lines under the inner beams keep the ceiling from reading as a void,
	-- and turn red with the other trim.
	for _, z in { -13.5, -7, 7, 13.5 } do
		neon(box(parent, "MapTrim", 0, height - 2.05, z, 60, 0.1, 0.35, GLOW))
	end
	for side = -1, 1, 2 do
		box(parent, "Beam", side * (halfX - 1), height - 1.2, 0, 1.6, 2.4, halfZ * 2 - 1, TRIM)
	end
	for _, x in { -17.5, 17.5 } do
		rod(parent, "Pipe", Vector3.new(x, 22.4, -halfZ + 0.5), Vector3.new(x, 22.4, halfZ - 0.5), 2.2, METAL)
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
		-- More blinking-light rows on the six racks each side.
		for index = 0, 5 do
			local x = x0 + 5 + index * 4.4
			local face = z + side * 6.45
			neon(box(parent, "Led", x - 0.8, 3.05 + (index % 3) * 2.1, face, 0.9, 0.18, 0.1, RED_GLOW))
			neon(box(parent, "Led", x + 0.7, 7.25 + (index % 2) * 2.1, face, 0.5, 0.18, 0.1, Color3.fromRGB(90, 160, 125)))
		end
	end

	-- The housing around the core, all behind its screen.
	local core = Vector3.new(77, 0, z)
	for _, y in { 0.75, 3.2, 10.8 } do
		local radius = if y < 1 then 4.4 else 3.5
		local cframe = CFrame.new(core + Vector3.new(0, y, 0)) * CFrame.Angles(0, 0, math.rad(90))
		local collar = part(parent, "CoreCollar", Vector3.new(0.5, radius * 2, radius * 2), cframe, DARK)
		collar.Shape = Enum.PartType.Cylinder
	end
	for index = 1, 8 do
		local angle = (index - 0.5) / 8 * math.pi * 2
		local cframe = CFrame.new(core + Vector3.new(0, 7, 0)) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, 3.15)
		part(parent, "CorePillar", Vector3.new(0.6, 13, 0.6), cframe, BLACK)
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
	-- The room's own ceiling, which is also the roof's floor, is too dark to see.
	for _, item in room:GetChildren() do
		if item.Name == "Ceiling" and item:IsA("BasePart") then
			item.Color = CEILING
		end
	end
	dressTable(decor)
	dressFloor(decor)
	dressSideWalls(decor)
	dressEndWalls(decor)
	dressCeiling(decor)
	RoofDecor.build(decor, room)
	dressServerRoom(decor)
	decor.Parent = room
end

return Decor
