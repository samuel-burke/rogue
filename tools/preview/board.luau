--!nocheck
-- The hall in the middle of a hunt with everything its screens show, drawn from
-- the game's own code in a pretend Roblox. board.py paints the screens and
-- rooms.py puts them in the room:
--
--   lune run tools/preview/board /tmp/b/found.json [start, found, learned, strike or later, or for
--   how far EON has the world: war, worse, open, count, gone or night]
--   python3 tools/preview/board.py /tmp/b/found.json
--   python tools/preview/rooms.py -- /tmp/b/found.json /tmp/b/found [shot,shot] plain
--
-- With ROGUE_WIDE=1 for the new map, as the joined version has it.

local BOOK = { { "HARBOR", "WINTER", "COPPER" }, { "CANYON", "MARBLE", "SILVER" }, { "FALCON", "GARNET", "TIMBER" }, { "ANCHOR", "SUMMIT", "BARREL" } }
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")

local V, CF, Enum = roblox.Vector3.new, roblox.CFrame, roblox.Enum
local out, moment = process.args[1], process.args[2] or "found"
local world = Pretend.new(".")

world.stubs["src/server/Hazards"] = { force = function() end }
world.stubs["src/server/Ranks"] = { cleared = function() end }
world.stubs["src/server/Upgrades"] = { has = function()
	return false
end }
local workspace = world.services.Workspace
local floor = world.new("Part", "Floor")
floor.Size, floor.CFrame, floor.Parent = V(84, 1, 68), CF.new(0, -0.5, 0), workspace
floor.Color, floor.Material, floor.Transparency = roblox.Color3.fromRGB(94, 95, 92), Enum.Material.Concrete, 0

world.useModels("Props")
local room = world.load("src/server/Room").build()
world.load("src/server/WaterRoom").build(room)
world.load("src/server/Decor").build(room)
world.load("src/server/SystemsDecor").build(room)
world.load("src/server/StationDecor").build(room)
local round = world.new("Folder", "Round")
round.Parent = world.services.ReplicatedStorage
world.load("src/server/Crisis").build(room, round)

-- THE ROUND ------------------------------------------------------------------

local me = world.addPlayer("Me", 1)
world.localPlayer = me
rawget(world.services.Players, "_").props.LocalPlayer = me
local camera = world.new("Camera", "Camera")
camera.CFrame = CF.new(0, 9, 24)
camera.ViewportSize = roblox.Vector2.new(1440, 810)
rawget(workspace, "_").props.CurrentCamera = camera
for _, name in { "RequestBlock", "RequestAntenna", "RequestCut", "RequestStall", "HuntAnswer" } do
	world.new("RemoteEvent", name).Parent = round
end
local HUNTS = {
	-- While they look for it: the circle, the ring of an echo, and what was heard.
	clues = { stage = "Hold", trace = 5, most = 12, ready = 1, net = true, fix = { x = 430, z = 150, r = 300 }, heard = "HUM", clues = { { kind = "Echo", from = 598, to = 688 }, { kind = "Sound", word = "HUM" } },
		out = { "DEPOT", "STATION", "TOWN HALL", "LOOKOUT", "CROSSING", "FERRY", "RANGER POST", "BEACON", "FREIGHT", "SLUICE" }, plugs = { "STRIKE", "RADAR", "COMMS" }, pulled = {} },
	start = { stage = "Hold", trace = 2, most = 12, ready = 0, out = {}, plugs = { "STRIKE", "RADAR", "COMMS" }, pulled = {} },
	found = { stage = "Hold", trace = 9, most = 12, ready = 2, place = "DEPOT", out = { "STATION", "PLANT" }, plugs = { "STRIKE", "RADAR", "COMMS" }, pulled = {} },
	strike = { stage = "Strike", trace = 9, most = 12, ready = 2, place = "STATION", out = { "DEPOT" }, plugs = { "STRIKE", "RADAR", "COMMS" }, pulled = { "RADAR" } },
	learned = { stage = "Hold", trace = 9, most = 12, ready = 2, place = "DEPOT", out = { "STATION", "PLANT" }, plugs = { "STRIKE", "RADAR", "COMMS" }, pulled = {}, prep = { shut = "JUMP", count = 3, how = "Sealed", locked = "STRIKE" } },
	later = { stage = "Hold", trace = 5, most = 8, ready = 1, place = "PLANT", out = { "DEPOT" }, plugs = { "STRIKE", "COMMS" }, pulled = {} },
}
local set = {
	State = "Assault", Phase = 2, EndsAt = world.clock + 402, Integrity = 87, Station = "BASE", Brief = "", Screens = "{}", Answer = "",
	Broken = "[]", WrongBlocks = 0, Choices = "[]", Blocked = "[]", Directory = "[]", OrderResult = "", OrderTarget = "", OrderLine = "", Cut = "[]",
	Outcome = "", Solution = "", EonLine = "", EonLive = false, LastGame = "", Wins = 0, Losses = 0, LastWave = false, Owned = "[]", Crises = "[]",
	Hunt = serde.encode("json", HUNTS[moment] or HUNTS.found),
	HuntBoard = serde.encode("json", { book = BOOK, names = { "REYES", "HOLT" }, shift = 1 }),
}
-- How far EON has the world, for the table and the wall.
local function alarm(id, site, left, seconds)
	return { id = id, seed = id * 77, kind = "Fuses", title = "", site = site, level = 1, endsAt = world.clock + 3 + left, seconds = seconds, users = {} }
end
local function silo(stage, left)
	return serde.encode("json", { stage = stage, try = 1, launchAt = if left then world.clock + 3 + left else nil })
end
local WARS = {
	war = { Crises = serde.encode("json", { alarm(1, "POWER", 14, 32), alarm(2, "WATER", 24, 30) }) },
	worse = {
		Day = 3, Wins = 1, Losses = 1, Integrity = 52, EndsAt = world.clock + 180, Owned = '["WATER"]',
		Crises = serde.encode("json", { alarm(5, "FOOD", 6, 32), alarm(9, "AVIATION", 14, 26), alarm(7, "SILOS", 27, 38) }),
		HuntOrder = serde.encode("json", { id = 1, line = 3, hour = 2, seconds = 20, endsAt = world.clock + 20 }),
	},
	open = { Day = 2, Wins = 1, Owned = '["POWER","WATER"]', Silo = silo("Open"), Crises = serde.encode("json", { alarm(4, "FOOD", 10, 32) }) },
	count = { Day = 2, Wins = 1, Owned = '["POWER","WATER"]', Silo = silo("Count", 31), HuntOrder = "" },
	gone = { Day = 2, Wins = 1, Owned = '["POWER","WATER"]', Silo = silo("Gone") },
	night = { State = "Launch", Day = 4, Wins = 3, Losses = 1, Hunt = "", HuntBoard = "", Crises = serde.encode("json", { alarm(5, "WATER", 6, 32), alarm(9, "POWER", 16, 26) }) },
}
WARS.nightcount = table.clone(WARS.night)
WARS.nightcount.Silo = silo("Count", 58)
for name, value in WARS[moment] or {} do
	set[name] = value
end
-- Any attribute, by name: the pretend one only has them one at a time.
rawget(round, "_").props.AttributeChanged = { Connect = function() end }
for name, value in set do
	round:SetAttribute(name, value)
end

local gui = me.PlayerGui
world.stubs["src/client/Sounds"] = { play = function() end }
world.stubs["src/client/PhaseHud"] = {
	follow = function() end,
	reserve = function() end,
	row = function()
		return 0, 1, false
	end,
	origin = function()
		return roblox.Vector2.new(0, 0)
	end,
	rect = function() end,
}
local ui = rawget(world.services.UserInputService, "_").props
ui.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
world.load("src/client/Screens").start(room, round)
local StarterGui = world.new("StarterGui", "StarterGui")
rawget(StarterGui, "_").props.SetCoreGuiEnabled = function() end
world.services.StarterGui = StarterGui
world.load("src/server/HuntTable").setup(room, round)
world.load("src/client/HuntHud").start(round)
world.run(3)

-- WHAT IS SEEN ------------------------------------------------------------------

local all = gui:GetChildren()
-- And what the server painted straight onto a part.
for _, item in workspace:GetDescendants() do
	if item.ClassName == "SurfaceGui" then
		table.insert(all, item)
	end
end
local guis = require("./painted")(all)

local function rgb(color)
	return { color.R, color.G, color.B }
end
local parts, lights = {}, {}
for _, item in workspace:GetDescendants() do
	if item:IsA("BasePart") and (item.Transparency or 0) < 0.99 and item.Size then
		table.insert(parts, {
			name = item.Name, class = item.ClassName, shape = if item.Shape then item.Shape.Name else nil, mesh = item.MeshId,
			size = { item.Size.X, item.Size.Y, item.Size.Z }, at = { item.CFrame:GetComponents() }, color = rgb(item.Color or roblox.Color3.new(0.6, 0.6, 0.6)),
			material = if item.Material then item.Material.Name else "SmoothPlastic", clear = item.Transparency or 0,
		})
	elseif item:IsA("Light") and item.Enabled ~= false and item.Parent and item.Parent:IsA("BasePart") then
		table.insert(lights, {
			class = item.ClassName, face = if item.Face then item.Face.Name else nil, angle = item.Angle, range = item.Range or 8, brightness = item.Brightness or 1,
			color = rgb(item.Color or roblox.Color3.new(1, 1, 1)), size = { item.Parent.Size.X, item.Parent.Size.Y, item.Parent.Size.Z }, at = { item.Parent.CFrame:GetComponents() },
		})
	end
end
-- Eye height, from where people stand: at the door, at the table, at a console.
local shots = {
	power = { { -17, 7, 21 }, { -20, 4.6, 5 }, 21, 0.35, 0.7 },
	water = { { -22, 7, 4 }, { -29, 4.6, -11 }, 21, 0.35, 0.7 },
	food = { { 17, 7, 21 }, { 20, 4.6, 5 }, 21, 0.35, 0.7 },
	aviation = { { 15, 7, 3 }, { 21, 4.6, -13 }, 21, 0.35, 0.7 },
	silos = { { 4, 6.6, -10 }, { 0, 5, -27 }, 22, 0.35, 0.7 },
	door = { { 3, 7, 26 }, { 0, 8.6, -10 }, 19, 0.35, 0.7 },
	fuses = { { 34, 6.5, 12 }, { 2, 8.5, -14 }, 20, 0.35, 0.7 },
	near = { { 0, 10.5, -6.5 }, { 0, 11.5, -33 }, 17, 0.35, 0.7 },
	table = { { 0, 9, 11 }, { 0, 6, -6 }, 20, 0.35, 0.7 },
}
fs.writeFile(out, serde.encode("json", { parts = parts, lights = lights, guis = guis, shots = shots }))
print(#parts, "parts", #lights, "lights", #guis, "screens")
