--!nocheck
-- Builds the base, the yard and the comms tower in a pretend Roblox and writes down
-- every part and light, for rooms.py to draw. With the models of the sets that are
-- not uploaded yet, if ROGUE_MODELS says where they are:
--
--   python3 tools/make_models.py --pretend /tmp/models
--   ROGUE_MODELS=/tmp/models lune run tools/preview/world /tmp/world.json
--   python tools/preview/rooms.py -- /tmp/world.json <out folder> [shot,shot]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")

local V = roblox.Vector3.new
local world = Pretend.new(".")
world.useModels("Props")
world.useModels("Rocket")
local config = table.clone(Pretend.new(".").load("src/shared/Config"))
config.BiggerBase = true
world.stubs["src/shared/Config"] = config
world.stubs["src/server/Hazards"] = { force = function() end }
world.stubs["src/server/Ranks"] = { cleared = function() end }
world.stubs["src/server/Upgrades"] = { has = function()
	return false
end }
local workspace = world.services.Workspace
local floor = world.new("Part", "Floor")
floor.Size, floor.CFrame, floor.Parent = V(84, 1, 68), roblox.CFrame.new(0, -0.5, 0), workspace
floor.Color, floor.Material, floor.Transparency = roblox.Color3.fromRGB(94, 95, 92), roblox.Enum.Material.Concrete, 0

local room = world.load("src/server/Room").build()
world.load("src/server/WaterRoom").build(room)
world.load("src/server/Decor").build(room)
world.load("src/server/SystemsDecor").build(room)
world.load("src/server/Outside").build()
world.load("src/server/Basement").build(room)
world.load("src/server/ControlRoom").build(room)
world.load("src/server/Crisis").build(room, world.new("Folder", "Round"))
local land = world.new("Folder", "Land")
land.Parent = workspace
world.load("src/server/CommsTower").build(land)

-- The two drones over the tower's yard, and the pistol beside the wheel, only to be
-- looked at: the game flies them itself.
local Props = world.load("src/server/Props")
local CF = roblox.CFrame
local function pose(name, at, scale)
	local model = Props.place(name, land, at)
	Props.stretch(model, at, V(1, 1, 1) * scale)
	for _, mesh in if model then model:GetChildren() else {} do
		if mesh.Name == "Blades" then
			mesh.Transparency = 1
		end
	end
end
pose("BomberDrone", CF.new(46, 11, 117) * CF.Angles(0, math.rad(-140), 0) * CF.Angles(math.rad(-10), 0, math.rad(6)), 1.7)
pose("SpyDrone", CF.new(47, 8.6, 123.4) * CF.Angles(0, math.rad(112), 0) * CF.Angles(math.rad(-6), 0, 0), 1)

local function numbers(cframe)
	return { cframe:GetComponents() }
end
local function rgb(color)
	return { color.R, color.G, color.B }
end

-- The plate by the key is bare until a mission names a satellite.
local plate = workspace:FindFirstChild("DecorNamePlate", true)
if plate then
	(plate:FindFirstChildWhichIsA("TextLabel", true) :: any).Text = "KESTREL 47"
end

local parts, lights = {}, {}
for _, item in workspace:GetDescendants() do
	if item:IsA("BasePart") and (item.Transparency or 0) < 0.99 and item.Size then
		local texts = {}
		for _, child in item:GetDescendants() do
			if child:IsA("TextLabel") and child.Text and child.Text ~= "" then
				table.insert(texts, child.Text)
			end
		end
		table.insert(parts, {
			name = item.Name,
			class = item.ClassName,
			shape = if item.Shape then item.Shape.Name else nil,
			mesh = item.MeshId,
			size = { item.Size.X, item.Size.Y, item.Size.Z },
			at = numbers(item.CFrame),
			color = rgb(item.Color or roblox.Color3.new(0.6, 0.6, 0.6)),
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
fs.writeFile(process.args[1], serde.encode("json", { parts = parts, lights = lights }))
print(#parts, "parts", #lights, "lights")
