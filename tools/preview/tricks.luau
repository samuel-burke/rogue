--!nocheck
-- How EON hides (shared/Tricks.luau) in a pretend Roblox, for rooms.py to draw: the real map
-- and what TrickSites.luau makes of it.
--
--   lune run tools/preview/tricks /tmp/x.json real|lamps|mast|dark|lit|hop
--   python tools/preview/rooms.py -- /tmp/x.json <out folder> <the same name>
--
-- Smoke and the lines in the sky are particles and beams in the game. Here they are balls
-- and bars.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")
local V, CF, Color3 = roblox.Vector3.new, roblox.CFrame, roblox.Color3
local OUT, WHAT = process.args[1], process.args[2]

local world = Pretend.new(".")
local workspace = world.services.Workspace
workspace:SetAttribute("WideMap", true)
world.useModels("Props")
world.useModels("Rocket")
world.stubs["src/server/Hazards"] = {}
world.stubs["src/server/Sidearm"] = { track = function() end, drop = function() end, firedAt = function() return 0 end }
world.stubs["src/server/Credits"] = {}
world.stubs["src/server/Ranks"] = { cleared = function() end }
world.stubs["src/server/Upgrades"] = { has = function() return false end }
world.load("src/server/Outside").build()
world.load("src/server/PowerPlant").build()
world.load("src/server/LaunchSite").build()
world.load("src/server/SortieSites").build()
local Sites, Show = world.load("src/server/HideSites"), world.load("src/server/TrickSites")
local Search, Tricks, Plan = world.load("src/shared/Search"), world.load("src/shared/Tricks"), world.load("src/shared/MapPlan")
local Places = world.load("src/shared/HidePlaces")
Sites.build(workspace)
local folder = world.new("Folder", "Drawn")
folder.Parent = workspace

local function part(name, size, at, color, material, clear)
	local p = world.new("Part", name)
	p.Size, p.CFrame, p.Color, p.Transparency = size, at, color, clear or 0
	p.Material = roblox.Enum.Material[material or "SmoothPlastic"]
	p.Parent = folder
	return p
end
local RED = Color3.fromRGB(255, 40, 25)
local function site(name)
	for index, one in Search.SITES do
		if one.name == name then
			return index, one
		end
	end
end
local function line(a, b, wide)
	part("Ray", V(wide, wide, (b - a).Magnitude), CF.lookAt((a + b) / 2, b), RED, "Neon", 0)
end
-- What a lamp on its blink looks like, and the smoke over the roof.
local function lamp(index)
	local one = Sites.of(index)
	one.lamp.Color, one.lamp.Material = RED, roblox.Enum.Material.Neon
	one.light.Enabled = true
end
local function smoke(index)
	local one = Sites.of(index)
	local at = one.smoke.Parent.CFrame.Position
	for puff = 1, 26 do
		local t = puff / 26
		local p = part("Smoke", V(1, 1, 1) * (4 + 12 * t), CF.new(at + V(6 * t * t * 3 + math.sin(puff * 2.1) * 1.6, 1 + 46 * t, 3 * t + math.cos(puff * 1.7) * 1.6)), Color3.fromRGB(150, 74, 66), "SmoothPlastic", 0.86 + 0.07 * t)
		p.Shape = roblox.Enum.PartType.Ball
	end
end
local function view(name, right, high, ahead, toRight, toHigh, toAhead)
	local _, one = site(name)
	local place = Places.LIST[one.small]
	local x, z = Places.spot(place.x, place.z, place.degrees, right, ahead)
	local a, b = Places.spot(place.x, place.z, place.degrees, toRight or 0, toAhead or 0)
	return V(x, high, z), V(a, toHigh or 9, b)
end

local day = { site = 0, isKnown = false, isFound = true, stage = "Strike", trick = Tricks.plain(), out = {}, posted = 0, crew = 1, isNet = true, effects = {}, random = Random and Random.new(1) or { NextInteger = function(_, a) return a end, NextNumber = function(_, a) return a or 0 end } }
local eye, to, lens, sky, exposure = nil, nil, 24, -0.45, 1.35
if WHAT == "real" or WHAT == "lamps" then
	-- Two at once: the one it is in, and the one that is only lamps. Both from the road.
	local real, false_ = site("TOWN HALL"), site("LOOKOUT")
	day.site = real
	day.trick.name, day.trick.other = "Double", false_
	Sites.show(real)
	Show.step(day, 0.1)
	lamp(real)
	lamp(false_)
	smoke(real)
	if WHAT == "real" then
		eye, to, lens = nil, nil, 20
		eye, to = view("TOWN HALL", 5, 7, 46, 1, 14, 0)
	else
		eye, to = view("LOOKOUT", -7, 7.5, 50, 2, 17, 0)
	end
elseif WHAT == "mast" then
	local machine, mast = site("PUMPS"), site("DATA CENTER")
	day.site = machine
	day.trick.name, day.trick.other, day.trick.seconds = "FarMast", mast, 14
	Sites.show(machine)
	Show.step(day, 0.1)
	lamp(machine)
	smoke(machine)
	local head = Sites.of(mast).mast.head
	head.Color, head.Material = RED, roblox.Enum.Material.Neon
	line(Sites.of(machine).top + V(0, 1, 0), head.CFrame.Position, 0.7)
	local foot = head.CFrame.Position
	eye, to, lens = V(foot.X + 34, 11, foot.Z + 16), V(foot.X - 60, 17, foot.Z + 22), 22
elseif WHAT == "dark" or WHAT == "lit" then
	local index = site("TUNNEL")
	day.site = index
	Sites.show(index)
	if WHAT == "dark" then
		day.trick.name = "Dark"
		Show.step(day, 0.1)
	else
		lamp(index)
		smoke(index)
	end
	eye, to = view("TUNNEL", 20, 7, 62, -7, 10, 0)
elseif WHAT == "hop" then
	local a, b, c = Sites.of(site("TOWN HALL")), Sites.of(site("CROSSING")), Sites.of(site("LOOKOUT"))
	line(a.top, b.top, 2.4)
	line(b.top, c.top, 2.4)
	eye, to, lens = V(-30, 74, 70), V(-330, 24, 165), 24
end

local function numbers(cframe)
	return { cframe:GetComponents() }
end
local function rgb(color)
	return { color.R, color.G, color.B }
end
local middle = V(to.X, 0, to.Z)
local REACH = if WHAT == "hop" then 620 else 260
local parts, lights = {}, {}
for _, item in workspace:GetDescendants() do
	local at = item:IsA("BasePart") and item.CFrame and item.CFrame.Position
	local isNear = at and ((at - middle) * V(1, 0, 1)).Magnitude < REACH + math.max(item.Size.X, item.Size.Z) / 2
	if isNear and (item.Transparency or 0) < 0.99 then
		table.insert(parts, {
			name = item.Name, class = item.ClassName, shape = if item.Shape then item.Shape.Name else nil, mesh = item.MeshId,
			size = { item.Size.X, item.Size.Y, item.Size.Z }, at = numbers(item.CFrame), color = rgb(item.Color or Color3.new(0.6, 0.6, 0.6)),
			material = if item.Material then item.Material.Name else "SmoothPlastic", clear = item.Transparency or 0,
			text = if item.Name == "HideSign" then { item:FindFirstChild("TextLabel", true).Text } else nil,
		})
	elseif item:IsA("Light") and item.Enabled ~= false and item.Parent and item.Parent:IsA("BasePart") and ((item.Parent.CFrame.Position - middle) * V(1, 0, 1)).Magnitude < 160 and (item.Brightness or 1) > 0 then
		table.insert(lights, {
			class = item.ClassName, face = if item.Face then item.Face.Name else nil, angle = item.Angle, range = item.Range or 8,
			brightness = item.Brightness or 1, color = rgb(item.Color or Color3.new(1, 1, 1)),
			size = { item.Parent.Size.X, item.Parent.Size.Y, item.Parent.Size.Z }, at = numbers(item.Parent.CFrame),
		})
	end
end
local STEP, WIDE = if WHAT == "hop" then 10 else 6, if WHAT == "hop" then 1100 else 420
local land = { x0 = middle.X - WIDE, z0 = middle.Z - WIDE, step = STEP, rows = {}, lane = Plan.TUNNEL.lane }
for z = land.z0, land.z0 + 2 * WIDE, STEP do
	local row = {}
	for x = land.x0, land.x0 + 2 * WIDE, STEP do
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
fs.writeFile(OUT, serde.encode("json", { parts = parts, lights = lights, land = land, water = water, shots = { [WHAT] = { { eye.X, eye.Y, eye.Z }, { to.X, to.Y, to.Z }, lens, sky, exposure } } }))
print(WHAT, #parts, "parts", #lights, "lights")
