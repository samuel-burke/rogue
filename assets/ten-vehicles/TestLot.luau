--!strict
-- A small car park by the base with one of every vehicle in the game, to test them.
-- FOR TESTING ONLY. All of it is this file, one folder (Workspace.TestLot) and `Config.TestLot`. To take it out: set that
-- to false, or delete the file and its line in init.server.luau. NOT RUN YET: written away from Studio.
--
--   TestLot.build(parent, TOP, add)    once, before the country is built.  TOP is the height of the ground
--   add(name, at) -> boolean           parks one: TownCars.addKind for the town's and the ten, own calls for the others

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local TestLot = {}

-- From MapPlan's numbers, east of the gate road and south of the lane. LOOK AT IT IN STUDIO FIRST: no tree, pole, robot's
-- way in or horde spawn may be in it.
local WEST, EAST, NORTH, SOUTH = 18, 138, 88, 160
local SLOT = 15 -- wide enough for the Goliath with both doors open
local ROWS = { { z = 100, turn = 180 }, { z = 148, turn = 0 } } -- both face the lane in the middle
local ORDER = {
	"Packer", "Ridgeback", "Outrider", "Bandit", "Drover", "Anvil", "Unit07", "Goliath",
	"Bulwark", "Longhaul", "Interceptor", "Scout", "Carrier", "Warden", "Truck", "Roadster",
}
local TARMAC, LINE = Color3.fromRGB(52, 54, 57), Color3.fromRGB(196, 190, 170)

local function slab(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3)
	local part = Instance.new("Part")
	part.Name, part.Size, part.CFrame, part.Color = name, size, at, color
	part.Anchored, part.CastShadow = true, false
	part.Material = Enum.Material.Asphalt
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function TestLot.build(parent: Instance, top: number, add: (string, CFrame) -> boolean)
	if not Config.TestLot then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "TestLot"
	folder.Parent = parent
	local x, z = (WEST + EAST) / 2, (NORTH + SOUTH) / 2
	slab(folder, "Tarmac", Vector3.new(EAST - WEST, 0.2, SOUTH - NORTH), CFrame.new(x, top - 0.05, z), TARMAC)
	slab(folder, "Entrance", Vector3.new(WEST - 6, 0.2, 24), CFrame.new((WEST + 6) / 2, top - 0.05, 124), TARMAC)
	for index, name in ORDER do
		local row = ROWS[(index - 1) // 8 + 1]
		local at = CFrame.new(WEST + SLOT * ((index - 1) % 8 + 0.5), top + 0.05, row.z) * CFrame.Angles(0, math.rad(row.turn), 0)
		slab(folder, "Line", Vector3.new(0.4, 0.04, 23), CFrame.new(at.X - SLOT / 2, top + 0.07, row.z), LINE).CanCollide = false
		if not add(name, at) then
			warn(`TestLot: no {name}`)
		end
		task.wait() -- one a frame: they are big models
	end
end

return TestLot
