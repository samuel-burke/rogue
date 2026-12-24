--!nocheck
-- What a player opens, wears, carries and drives, close up: the car and truck, the
-- locked doors, the hall's signs, the gun rack, the control room and the crew.
--
--   lune run tools/preview/gear /tmp/g.json
--   python tools/preview/board.py /tmp/g.json
--   python tools/preview/rooms.py -- /tmp/g.json <out folder> [shot,shot] plain

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Collect = require("./collect")
local Pretend = require("../../tests_pure/support/roblox")

local V, CF, Enum = roblox.Vector3.new, roblox.CFrame, roblox.Enum
local world = Pretend.new(".")
for _, name in { "Hazards", "Ranks", "Upgrades" } do
	world.stubs["src/server/" .. name] = { force = function() end, cleared = function() end, dress = function() end, has = function()
		return false
	end }
end
local workspace = world.services.Workspace
local floor = world.new("Part", "Floor")
floor.Size, floor.CFrame, floor.Parent = V(84, 1, 68), CF.new(0, -0.5, 0), workspace
floor.Color, floor.Material, floor.Transparency = roblox.Color3.fromRGB(94, 95, 92), Enum.Material.Concrete, 0
for _, name in { "Props", "Car", "Staff", "Crew" } do
	world.useModels(name)
end
local room = world.load("src/server/Room").build()
world.load("src/server/WaterRoom").build(room)
world.load("src/server/Decor").build(room)
world.load("src/server/SystemsDecor").build(room)
world.load("src/server/StationDecor").build(room)
local round = world.new("Folder", "Round")
round.Parent = world.services.ReplicatedStorage
world.load("src/server/Outside").build()
world.load("src/server/Basement").build(room)
world.load("src/server/ControlRoom").build(room)
local Items = world.load("src/server/Items")
Items.build()
local GunRack = world.load("src/server/GunRack")
GunRack.build(room)
world.load("src/server/Doors").build(room)
world.load("src/server/Crisis").build(room, round)
pcall(GunRack.stock)

-- Each as it stands when the game starts (server/init.server.luau).
local car = world.load("src/server/Car").new(workspace, CF.new(20, 0, 75) * CF.Angles(0, math.rad(-90), 0))
world.services.PhysicsService = { RegisterCollisionGroup = function() end, CollisionGroupSetCollidable = function() end }
world.load("src/server/Truck").start()

local function of(at, eye, to, lens)
	local a, b = at * V(table.unpack(eye)), at * V(table.unpack(to))
	return { { a.X, a.Y, a.Z }, { b.X, b.Y, b.Z }, lens, 0.6, 0.7 }
end
local carAt = car.model.PrimaryPart.CFrame
local truck = workspace.Truck.PrimaryPart.CFrame
local shots = {
	carBack = of(carAt, { 0, 6.4, 17 }, { 0, 1.6, -7 }, 24),
	carTail = of(carAt, { 3, 3.2, 12.5 }, { 0, 0.6, 6 }, 30),
	carSide = of(carAt, { -11, 3.4, 4 }, { -2, 0.8, 0 }, 26),
	carDash = of(carAt, { -1.35, 1.95, 0.7 }, { -0.7, 0.9, -4 }, 18),
	truckBack = of(truck, { 3, 5.4, 22 }, { 0, 0.6, 6 }, 30),
	truckSide = of(truck, { -15, 3.4, -10 }, { 0, 0.8, -3 }, 28),
	truckCab = of(truck, { -1.6, 3.4, -4.3 }, { -1.2, 1.9, -9 }, 18),
	garage = { { 4, 6, 14 }, { 0, 6, 34 }, 22, 0.35, 0.7 },
	rack = { { 12.6, 5.2, 25.5 }, { 13.9, 3.6, 33 }, 26, 0.35, 0.7 },
	frontLeft = { { -24, 6, 20 }, { -30, 5, 34 }, 22, 0.35, 0.7 },
	server = { { 27, 6, -8 }, { 42, 6.5, -14.5 }, 22, 0.35, 0.7 },
	ladder = { { 29, 6, 10 }, { 40, 6.5, 24 }, 22, 0.35, 0.7 },
	locker = { { 32, 5.6, 21 }, { 41, 4, 23.6 }, 26, 0.35, 0.7 },
	reader = { { 37.6, 5, 20.6 }, { 41, 4.6, 20.5 }, 26, 0.35, 0.7 },
	storage = { { -50, 5.4, 20 }, { -45.6, 4, 12 }, 26, 0.6, 0.7 },
	comms = { { -50, 5.4, -5.5 }, { -45.6, 4, -14 }, 26, 0.6, 0.7 },
	hut = { { 82, 5.4, 27 }, { 92, 4, 31 }, 26, 0.6, 0.7 },
	west = { { -30, 6, 10 }, { -42, 6, 0 }, 20, 0.35, 0.7 },
	control = { { 39.8, 31.4, 31.6 }, { 26, 28.4, 11 }, 19, 0.5, 0.7 },
	controlNorth = { { 34, 31, 22 }, { 34, 29, 6 }, 19, 0.5, 0.7 },
}
local found = Collect.all(workspace, {}, function(part)
	local model = part:FindFirstAncestorWhichIsA("Model")
	return false and model
end)
found.shots = shots
fs.writeFile(process.args[1], serde.encode("json", found))
print(#found.parts, "parts", #found.lights, "lights", #found.guis, "screens")
