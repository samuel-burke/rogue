--!nocheck
-- The country around the base (Config.WideMap) in a pretend Roblox, for rooms.py to
-- draw: every part and light, the hills as a grid, the water, and where to look from.
--
--   ROGUE_MODELS=/tmp/models lune run tools/preview/country /tmp/country.json
--   python tools/preview/rooms.py -- /tmp/country.json <out folder> [shot,shot]
--
-- With ROGUE_BLOCK=1 EON has blocked the depot's jump and both bridges
-- (server/EonReady.luau), and there is a car: shots shut, shutfork and shutbridge.
-- The third plug at the depot has its clamp: shot clamp.
-- With ROGUE_SILO=1 the missile field stands open: shots silos, silofar and siloroad.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")

local world = Pretend.new(".")
local workspace = world.services.Workspace
workspace:SetAttribute("WideMap", true)
world.useModels("Props")
world.useModels("Rocket")
world.stubs["src/server/Hazards"] = {}
world.stubs["src/server/Ranks"] = { cleared = function() end }
world.stubs["src/server/Upgrades"] = { has = function()
	return false
end }
local room = world.load("src/server/Room").build()
world.load("src/server/Outside").build()
world.load("src/server/PowerPlant").build()
world.load("src/server/LaunchSite").build()
local Silos = world.load("src/server/SiloField")
local field = Silos.build()
if process.env.ROGUE_SILO then
	for _, silo in field:GetChildren() do
		if string.match(silo.Name, "^Silo%d") then
			for name, off in { LeafNorth = { 0, 0, -Silos.SLIDE }, LeafSouth = { 0, 0, Silos.SLIDE }, Missile = { 0, Silos.LIFT, 0 } } do
				silo[name]:PivotTo(roblox.CFrame.new(off[1], off[2], off[3]) * silo[name]:GetPivot())
			end
			for _, lamp in silo.Lamps:GetChildren() do
				lamp.Material, lamp.Color = roblox.Enum.Material.Neon, roblox.Color3.fromRGB(255, 160, 60)
			end
			local light = world.new("PointLight")
			light.Range, light.Brightness, light.Color = 44, 3.5, roblox.Color3.fromRGB(255, 196, 124)
			light.Parent = silo.Floor
		end
	end
end
local Sites = world.load("src/server/SortieSites")
local folder, sites = Sites.build()
local Nest = world.load("src/server/Nest")
for _, site in sites do
	Nest.build(folder, folder, site.part, { "STRIKE", "RADAR", "COMMS" }, { onPull = function() end })
	Sites.setRamp(site.nearRamp, true)
	if site.bridge then
		Sites.setBridge(site.bridge, false)
	end
end
local Plan = world.load("src/shared/MapPlan")
if process.env.ROGUE_BLOCK then
	world.useModels("Car")
	local EonReady = world.load("src/server/EonReady")
	local Spots = world.load("src/shared/RoadBlocks").SPOTS
	for _, spot in { Spots.FUEL.JUMP, Spots.FUEL.ROUND, Spots.KEYS.ROUND } do
		EonReady.build(folder, spot)
	end
	Sites.setRamp(sites[1].nearRamp, false)
	local Rules = world.load("src/shared/NestRules")
	EonReady.clamp(folder, Rules.frame(Plan.PLACES.FUEL), "STRIKE")
	local at = roblox.Vector3.new(-284, 0, 75)
	world.load("src/server/Car").new(workspace, roblox.CFrame.lookAt(at, at - roblox.Vector3.new(50, 0, 1)))
end

local function numbers(cframe)
	return { cframe:GetComponents() }
end
local function rgb(color)
	return { color.R, color.G, color.B }
end

-- Air: far things go toward the colour of the sky, roughly as the game's haze does.
local Vector3 = roblox.Vector3
local AIR = { 0.30, 0.38, 0.52 }
local function haze(color, position)
	local far = math.max(Vector3.new(position.X + 30, 0, position.Z - 205).Magnitude - 250, 0)
	local much = 1 - math.exp(-far / 900)
	return { color.R + (AIR[1] - color.R) * much, color.G + (AIR[2] - color.G) * much, color.B + (AIR[3] - color.B) * much }
end

local parts, lights = {}, {}
for _, item in workspace:GetDescendants() do
	if item:IsA("BasePart") and (item.Transparency or 0) < 0.99 and item.Size then
		local texts = {}
		for _, child in item:GetDescendants() do
			if child:IsA("TextLabel") and child.Text and child.Text ~= "" then
				table.insert(texts, (string.gsub(child.Text, "<[^>]+>", "")))
			end
		end
		table.insert(parts, {
			name = item.Name,
			class = item.ClassName,
			shape = if item:FindFirstChildOfClass("SpecialMesh") then "Ball" elseif item.Shape then item.Shape.Name else nil,
			mesh = item.MeshId,
			size = { item.Size.X, item.Size.Y, item.Size.Z },
			at = numbers(item.CFrame),
			color = if item.Material == roblox.Enum.Material.Neon then rgb(item.Color) else haze(item.Color or roblox.Color3.new(0.6, 0.6, 0.6), item.Position),
			material = if item.Material then item.Material.Name else "SmoothPlastic",
			clear = item.Transparency or 0,
			text = if #texts > 0 then texts else nil,
		})
	elseif item:IsA("Light") and item.Enabled ~= false and item.Parent and item.Parent:IsA("BasePart") then
		table.insert(lights, {
			class = item.ClassName,
			face = if item.Face then item.Face.Name else nil,
			angle = item.Angle,
			range = item.Range or 8,
			brightness = item.Brightness or 1,
			color = rgb(item.Color or roblox.Color3.new(1, 1, 1)),
			size = { item.Parent.Size.X, item.Parent.Size.Y, item.Parent.Size.Z },
			at = numbers(item.Parent.CFrame),
		})
	end
end
local STEP = 4
local land = { x0 = -900, z0 = -320, step = STEP, rows = {}, lane = Plan.TUNNEL.lane }
for z = land.z0, 700, STEP do
	local row = {}
	for x = land.x0, 840, STEP do
		table.insert(row, math.floor(Plan.height(x, z) * 10) / 10)
	end
	table.insert(land.rows, row)
end
local water = {}
for _, pits in Plan.PITS do
	for _, r in pits do
		table.insert(water, r)
	end
end
-- eye, what it looks at, lens in mm, how bright the sky is (a minus is dusk), exposure
for _, lump in world.load("src/server/Land").banks() do
	table.insert(parts, { name = "Rock", class = "Part", shape = "Ball", material = "Slate", color = { 0.3, 0.32, 0.33 }, clear = 0, size = { lump.radius * 2, lump.radius * 2, lump.radius * 2 }, at = { lump.at.X, lump.at.Y, lump.at.Z, 1, 0, 0, 0, 1, 0, 0, 0, 1 } })
end

local shots = {
	gap = { { -322, 9, 81 }, { -376, 1, 70 }, 20, -0.8, 1.1 },
	gapSide = { { -352, 8, 104 }, { -372, -4, 70 }, 20, -0.8, 1.1 },
	blown = { { 124, 9, 82 }, { 178, 0, 70 }, 20, -0.8, 1.1 },
	above = { { -40, 620, 760 }, { -40, 0, 190 }, 24, 0.9, 0.3 },
	skyline = { { -240, 6, 73 }, { -420, 14, 74 }, 24, -0.8, 1.1 },
	overHills = { { -318, 40, 222 }, { -372, 40, 100 }, 18, -0.8, 1.1 },
	launch = { { -120, 7, 205 }, { -112, 2, 250 }, 20, -0.8, 1.1 },
	town = { { -92, 11, 78 }, { -250, 8, 66 }, 22, -0.8, 1.1 },
	depot = { { -402, 10, 80 }, { -500, 5, 28 }, 19, -0.8, 1.1 },
	train = { { -524, 18, 57 }, { -482, 4, 2 }, 19, -0.8, 1.1 },
	bridge = { { -318, 9, 222 }, { -372, 4, 213 }, 20, -0.8, 1.1 },
	forest = { { -196, 7, 186 }, { -222, 6, 262 }, 22, -0.8, 1.2 },
	station = { { -420, 15, 318 }, { -520, 12, 392 }, 20, -0.8, 1.1 },
	tunnel = { { 214, 8, 304 }, { 280, 9, 300 }, 20, -0.8, 1.1 },
	solar = { { 470, 26, 330 }, { 520, 0, 150 }, 20, -0.8, 1.1 },
	plant = { { 420, 9, 70 }, { 484, 6, 18 }, 20, -0.8, 1.1 },
	shut = { { -262, 7.4, 80.5 }, { -331, 8.5, 72 }, 26, -0.8, 1.1 },
	shutfork = { { -236, 11, 84 }, { -340, 8, 70 }, 28, -0.8, 1.1 },
	shutbridge = { { -290, 8, 221 }, { -334, 8.5, 212 }, 24, -0.8, 1.1 },
	clamp = { { -474, 6, 19 }, { -467, 4.4, 6 }, 26, -0.8, 1.1 },
	silos = { { 14, 9, 176 }, { 62, 4, 212 }, 22, -0.8, 1.1 },
	silofar = { { 2, 6, 40 }, { 66, 9, 211 }, 34, -0.8, 1.1 },
	siloroad = { { 95, 24, 160 }, { 66, 3, 212 }, 22, -0.8, 1.1 },
	yard = { { 520, 17, 62 }, { 462, 5, 22 }, 20, -0.8, 1.1 },
}
fs.writeFile(process.args[1], serde.encode("json", { parts = parts, lights = lights, land = land, water = water, shots = shots }))
print(#parts, "parts", #lights, "lights")
