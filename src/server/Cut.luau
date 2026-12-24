--!strict
-- Takes a box-shaped hole out of a plain block, by putting smaller blocks in its
-- place. For the openings that came after the walls: a doorway, the pole's way
-- through the floors, the ground over the basement. What is painted on the top
-- or the back of the block stays where it was.
--
--   Cut.box(part, hole)        gives back what is left, or the part if they miss
--   Cut.all(parent, hole)      the same for every block that lies right inside

local Base = require(game:GetService("ReplicatedStorage").Shared.Base)

type Box = Base.Box

local LEAST = 0.02 -- thinner than this is nothing

local Cut = {}

-- Square to the world, so its size is its size.
local function isSquare(part: Part): boolean
	return (part.Shape == nil or part.Shape == Enum.PartType.Block) and part.CFrame.UpVector.Y > 0.999 and part.CFrame.LookVector.Z < -0.999
end

-- A picture on a piece: the same picture, moved so it lines up.
local function moveFaces(piece: Part, right: number, topDown: number, southDown: number)
	for _, gui in piece:GetChildren() do
		if not gui:IsA("SurfaceGui") then
			continue
		end
		local down = if gui.Face == Enum.NormalId.Top then southDown elseif gui.Face == Enum.NormalId.Back then topDown else nil
		if not down then
			continue
		end
		gui.ClipsDescendants = true
		for _, item in gui:GetChildren() do
			if item:IsA("GuiObject") then
				item.Position -= UDim2.fromOffset(right * gui.PixelsPerStud, down * gui.PixelsPerStud)
			end
		end
	end
end

function Cut.box(part: Part, hole: Box): { Part }
	local at, half = part.Position, part.Size / 2
	local x0, x1 = at.X - half.X, at.X + half.X
	local y0, y1 = at.Y - half.Y, at.Y + half.Y
	local z0, z1 = at.Z - half.Z, at.Z + half.Z
	if not isSquare(part) or hole.x0 >= x1 or hole.x1 <= x0 or hole.y0 >= y1 or hole.y1 <= y0 or hole.z0 >= z1 or hole.z1 <= z0 then
		return { part }
	end
	local left = {}
	local function keep(a0: number, a1: number, b0: number, b1: number, c0: number, c1: number)
		if a1 - a0 < LEAST or b1 - b0 < LEAST or c1 - c0 < LEAST then
			return
		end
		local piece = part:Clone()
		piece.Size = Vector3.new(a1 - a0, b1 - b0, c1 - c0)
		piece.CFrame = CFrame.new((a0 + a1) / 2, (b0 + b1) / 2, (c0 + c1) / 2)
		moveFaces(piece, a0 - x0, y1 - b1, c0 - z0)
		piece.Parent = part.Parent
		table.insert(left, piece)
	end
	local ix0, ix1 = math.max(x0, hole.x0), math.min(x1, hole.x1)
	local iy0, iy1 = math.max(y0, hole.y0), math.min(y1, hole.y1)
	keep(x0, hole.x0, y0, y1, z0, z1)
	keep(hole.x1, x1, y0, y1, z0, z1)
	keep(ix0, ix1, y0, hole.y0, z0, z1)
	keep(ix0, ix1, hole.y1, y1, z0, z1)
	keep(ix0, ix1, iy0, iy1, z0, hole.z0)
	keep(ix0, ix1, iy0, iy1, hole.z1, z1)
	part:Destroy()
	return left
end

function Cut.all(parent: Instance, hole: Box)
	for _, item in parent:GetDescendants() do
		if item:IsA("Part") then
			Cut.box(item, hole)
		end
	end
end

return Cut
