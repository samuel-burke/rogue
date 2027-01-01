--!nocheck
-- What stands where, for a pretend Roblox that has no walls of its own: then the plug boxes
-- and what goes round them find their places as they do in the game.
--
--   Clear.use(workspace, groundHeight, middle, reach)     once the world is built
--
-- Close enough, not exact: it looks at points all through the room that is asked for.

local roblox = require("@lune/roblox")
local V = roblox.Vector3.new
local Clear = {}

function Clear.use(workspace, ground, middle, reach)
	local solids = {}
	for _, item in workspace:GetDescendants() do
		if item:IsA("BasePart") and item.CanCollide and item.Size and item.CFrame then
			local size = item.Size
			if middle and ((item.CFrame.Position - middle) * V(1, 0, 1)).Magnitude > reach + size.Magnitude / 2 then
				continue
			end
			if item.CFrame.Position.Y + math.max(size.X, size.Y, size.Z) / 2 > ground + 0.6 then
				table.insert(solids, { part = item, at = item.CFrame, half = size / 2, far = size.Magnitude / 2 })
			end
		end
	end
	function workspace.GetPartBoundsInBox(_, at, size, over)
		local found, reach = {}, size.Magnitude / 2
		for _, one in solids do
			if (one.at.Position - at.Position).Magnitude > one.far + reach then
				continue
			end
			local isIn = false
			for a = -1, 1, 0.5 do
				for b = -1, 1, 0.5 do
					for c = -1, 1, 0.5 do
						local p = one.at:PointToObjectSpace(at * (V(a, b, c) * size / 2))
						isIn = isIn or (math.abs(p.X) <= one.half.X and math.abs(p.Y) <= one.half.Y and math.abs(p.Z) <= one.half.Z)
					end
				end
			end
			for _, other in if over then over.FilterDescendantsInstances or {} else {} do
				isIn = isIn and not one.part:IsDescendantOf(other)
			end
			if isIn then
				table.insert(found, one.part)
				break
			end
		end
		return found
	end
	function workspace.Raycast(_, from, way)
		return if way.Y < 0 and math.abs(way.X) + math.abs(way.Z) < 0.01 then { Position = V(from.X, ground, from.Z), Normal = V(0, 1, 0) } else nil
	end
	return #solids
end

return Clear
