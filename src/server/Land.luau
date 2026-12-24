--!strict
-- The hills and the water around the base (Config.WideMap), in Roblox's own terrain.
-- How high the land is comes from MapPlan.height. The flat ground everybody drives
-- and walks on is a part (Outside.luau): the terrain is only where it rises, so a
-- car never leaves a flat surface on the road.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapPlan = require(ReplicatedStorage.Shared.MapPlan)

local CELL = 4
local CHUNK = 64 -- cells along each side of what is written at once
-- What is written, on the terrain's own grid.
local X0, X1, Z0, Z1 = -896, 832, -320, 704
local LOW, HIGH = -8, 104
-- Over the tunnel the hill starts here: the roof is under it.
local ROOF = 20
local WATER_LOW, WATER_HIGH = -12, -8

local Land = {}

local AIR = Enum.Material.Air
local GRASS, ROCK, GROUND = Enum.Material.LeafyGrass, Enum.Material.Rock, Enum.Material.Ground

local function isOverTunnel(x: number, z: number): boolean
	local lane = MapPlan.TUNNEL.lane
	return x > lane.x0 and x < lane.x1 and z > lane.z0 - 6 and z < lane.z1 + 4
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
					local bottom = if isOverTunnel(x, z) then ROOF else LOW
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
	task.spawn(writeHills, terrain)
end

return Land
