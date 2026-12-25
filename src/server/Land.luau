--!strict
-- The hills and the water around the base (Config.WideMap), in Roblox's own terrain.
-- How high the land is comes from MapPlan.height. The flat ground everybody drives
-- and walks on is a part (Outside.luau): the terrain is only where it rises, so a
-- car never leaves a flat surface on the road.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local River = require(ReplicatedStorage.Shared.River)

local CELL = 4
local CHUNK = 64 -- cells along each side of what is written at once
-- What is written, on the terrain's own grid.
local X0, X1, Z0, Z1 = -896, 832, -320, 704
local LOW, HIGH = -8, 104
-- Over the tunnel the hill starts here: the roof is under it.
local ROOF = 20
local MOUTH = 24 -- and at its two ends here, on top of the concrete
local WATER_LOW, WATER_HIGH = River.FLOOR, River.SURFACE -- deep enough to swim
local BANK_CLEAR = 24 -- from the middle of the road, where it breaks off

local Land = {}

local AIR = Enum.Material.Air
local GRASS, ROCK, GROUND = Enum.Material.LeafyGrass, Enum.Material.Rock, Enum.Material.Ground

-- How low the hill reaches there, for the cell of the grid with this middle. A cell that
-- only touches the end of the tunnel counts as well: it would stand in the way like a plug.
function Land.bottom(x: number, z: number): number
	local lane = MapPlan.TUNNEL.lane
	if z <= lane.z0 - 6 or z >= lane.z1 + 4 or x <= lane.x0 - CELL or x >= lane.x1 + CELL then
		return LOW
	end
	return if x > lane.x0 + CELL / 2 and x < lane.x1 - CELL / 2 then ROOF else MOUTH
end

-- The middle of the cell that this is in.
function Land.cell(x: number, z: number): (number, number)
	return (math.floor(x / CELL) + 0.5) * CELL, (math.floor(z / CELL) + 0.5) * CELL
end

local function writeHills(terrain: Terrain)
	local tall = (HIGH - LOW) / CELL
	local materials, amounts = table.create(CHUNK), table.create(CHUNK)
	for a = 1, CHUNK do
		materials[a], amounts[a] = table.create(tall), table.create(tall)
		for y = 1, tall do
			materials[a][y], amounts[a][y] = table.create(CHUNK, AIR), table.create(CHUNK, 0)
		end
	end
	for fromX = X0, X1 - 1, CHUNK * CELL do
		for fromZ = Z0, Z1 - 1, CHUNK * CELL do
			local isAny = false
			for a = 1, CHUNK do
				for c = 1, CHUNK do
					local x, z = fromX + (a - 0.5) * CELL, fromZ + (c - 0.5) * CELL
					local high = MapPlan.height(x, z)
					local bottom = Land.bottom(x, z)
					isAny = isAny or high > 0
					-- Bare rock where it is steep or high up.
					local slope = if high > 0 then math.abs(MapPlan.height(x + CELL, z) - high) + math.abs(MapPlan.height(x, z + CELL) - high) else 0
					local cover = if slope > 5.2 or high > 58 then ROCK elseif slope > 3.6 then GROUND else GRASS
					for y = 1, tall do
						local low = LOW + (y - 1) * CELL
						local amount = if high <= 0 or low < bottom then 0 else math.clamp((high - low) / CELL, 0, 1)
						amounts[a][y][c] = amount
						materials[a][y][c] = if amount <= 0 then AIR elseif low < high - CELL * 2 then ROCK else cover
					end
				end
			end
			if isAny then
				local from = Vector3.new(fromX, LOW, fromZ)
				local region = Region3.new(from, from + Vector3.new(CHUNK * CELL, HIGH - LOW, CHUNK * CELL))
				terrain:WriteVoxels(region, CELL, materials, amounts)
			end
			task.wait()
		end
	end
end

local function fillWater(terrain: Terrain)
	for _, pits in MapPlan.PITS do
		for _, r in pits do
			local size = Vector3.new(r.x1 - r.x0, WATER_HIGH - WATER_LOW, r.z1 - r.z0)
			terrain:FillBlock(CFrame.new((r.x0 + r.x1) / 2, (WATER_LOW + WATER_HIGH) / 2, (r.z0 + r.z1) / 2), size, Enum.Material.Water)
		end
	end
end

-- Loose rock down the sides of the pits, so they are river banks and no clean cut in
-- the ground. All of it is below the ground a car drives on, and there is none where
-- the road breaks off: BrokenRoad.luau has that part. And none at a ladder.
function Land.banks(): { { at: Vector3, radius: number } }
	local random = Random.new(31)
	local list = {}
	local function isPit(x: number, z: number): boolean
		for _, pits in MapPlan.PITS do
			for _, r in pits do
				if x > r.x0 and x < r.x1 and z > r.z0 and z < r.z1 then
					return true
				end
			end
		end
		return false
	end
	local function isClear(x: number, z: number): boolean
		for _, jump in MapPlan.JUMPS do
			local low, high = math.min(jump.near.x, jump.far.x), math.max(jump.near.x, jump.far.x)
			if x > low - 12 and x < high + 12 and math.abs(z - jump.near.z) < BANK_CLEAR then
				return false
			end
		end
		return true
	end
	for _, pits in MapPlan.PITS do
		for _, r in pits do
			-- Each side: where it starts, which way it runs, how long, and which way is out.
			local sides = {
				{ r.x0, r.z0, 0, 1, r.z1 - r.z0, -1, 0 },
				{ r.x1, r.z0, 0, 1, r.z1 - r.z0, 1, 0 },
				{ r.x0, r.z0, 1, 0, r.x1 - r.x0, 0, -1 },
				{ r.x0, r.z1, 1, 0, r.x1 - r.x0, 0, 1 },
			}
			for _, side in sides do
				local along = random:NextNumber(0, 5)
				while along < side[5] do
					local x, z = side[1] + side[3] * along, side[2] + side[4] * along
					-- Not where two pieces of the water meet.
					if not isPit(x + side[6], z + side[7]) and isClear(x, z) then
						local radius = random:NextNumber(4.5, 8)
						local into = radius * random:NextNumber(0.1, 0.45)
						local top = random:NextNumber(-5, -1.6)
						if not River.isAtLadder(x, z, radius + 1.5) then
							table.insert(list, { at = Vector3.new(x - side[6] * into, top - radius, z - side[7] * into), radius = radius })
						end
					end
					along += random:NextNumber(5, 9)
				end
			end
		end
	end
	return list
end

-- Takes a second or so, spread over a few frames, before anybody is out there.
function Land.build()
	local terrain = Workspace:FindFirstChildOfClass("Terrain") :: Terrain?
	if not terrain then
		return
	end
	terrain.WaterColor = Color3.fromRGB(22, 44, 58)
	terrain.WaterTransparency = 0.35
	terrain.WaterReflectance = 0.6
	terrain.WaterWaveSize = 0.08
	terrain.WaterWaveSpeed = 6
	terrain:SetMaterialColor(GRASS, Color3.fromRGB(62, 78, 58))
	terrain:SetMaterialColor(GROUND, Color3.fromRGB(84, 80, 70))
	terrain:SetMaterialColor(ROCK, Color3.fromRGB(92, 96, 100))
	fillWater(terrain)
	for index, lump in Land.banks() do
		terrain:FillBall(lump.at, lump.radius, if index % 3 == 0 then GROUND else ROCK)
	end
	task.spawn(writeHills, terrain)
end

return Land
