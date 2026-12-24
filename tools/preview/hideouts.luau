--!nocheck
-- The three missions of the hunting day (shared/Hideouts.luau) in a pretend Roblox, for
-- rooms.py to draw: the real map, and what Sneak, HoldOut and Convoy.luau build.
--
--   lune run tools/preview/hideouts /tmp/x.json sneak|hold|convoy|stand
--   python tools/preview/rooms.py -- /tmp/x.json <out folder> <the same name>
--
-- The figures are plain stand-ins, and the beam of a lamp is drawn as thin slices.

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
local folder, sites = world.load("src/server/SortieSites").build()
local Nest = world.load("src/server/Nest")
local Props = world.load("src/server/Props")
local Plan = world.load("src/shared/MapPlan")
local Hideouts = world.load("src/shared/Hideouts")
local Sneak, HoldOut, Convoy = world.load("src/server/Sneak"), world.load("src/server/HoldOut"), world.load("src/server/Convoy")
Sneak.build(folder)
Convoy.build(folder)
for _, site in sites do
	if site.bridge then
		world.load("src/server/SortieSites").setBridge(site.bridge, false)
	end
end

local function part(name, size, at, color, material, clear)
	local p = world.new("Part", name)
	p.Size, p.CFrame, p.Color, p.Transparency = size, at, color, clear or 0
	p.Material = roblox.Enum.Material[material or "SmoothPlastic"]
	p.Parent = folder
	return p
end
local function rgb8(r, g, b)
	return Color3.fromRGB(r, g, b)
end
-- Somebody of the crew: as blocky as they are in the game. `aims` is what they point at.
local function figure(x, z, toward, aims, isLow)
	local at = CF.lookAt(V(x, -0.1, z), V(toward.X, -0.1, toward.Z))
	local down = if isLow then 1.1 else 0
	local suit, vest, skin = rgb8(62, 70, 62), rgb8(38, 42, 44), rgb8(168, 122, 92)
	for _, side in { -0.5, 0.5 } do
		part("Leg", V(0.95, 2 - down, 0.95), at * CF.new(side, 1 - down / 2, if isLow then side else 0), suit)
		part("Boot", V(1, 0.5, 1.15), at * CF.new(side, 0.25, (if isLow then side else 0) - 0.05), rgb8(26, 26, 28))
	end
	part("Torso", V(2, 2, 1), at * CF.new(0, 3 - down, 0), vest)
	part("Head", V(1.15, 1.15, 1.15), at * CF.new(0, 4.65 - down, 0), skin)
	part("Helmet", V(1.35, 0.75, 1.35), at * CF.new(0, 5.1 - down, 0), suit)
	if aims then
		for _, side in { -1, 1 } do
			local from = (at * CF.new(side * 0.9, 3.7 - down, 0)).Position
			local to = (at * CF.new(0, 3.8 - down, -2)).Position
			part("Arm", V(0.75, 0.75, 2.2), CF.lookAt((from + to) / 2, to), suit)
		end
		part("Gun", V(0.25, 0.5, 1.3), CF.lookAt((at * CF.new(0, 3.9 - down, -2.4)).Position, aims), rgb8(24, 25, 27), "Metal")
	else
		for _, side in { -1.4, 1.4 } do
			part("Arm", V(0.8, 2, 0.9), at * CF.new(side, 3 - down, 0), suit)
		end
	end
	return at
end
local function drone(at, toward, isAsleep)
	local flat = V(toward.X, at.Y, toward.Z)
	local prop = Props.place("Drone", folder, CF.lookAt(at, flat) * CF.new(0, -0.82, 0), if isAsleep then rgb8(26, 20, 20) else rgb8(255, 40, 25))
	if prop and prop:FindFirstChild("Blades") then
		prop.Blades.Transparency = 1
	end
end
local function line(from, to, wide, color, clear)
	part("Ray", V(wide, wide, (to - from).Magnitude), CF.lookAt((from + to) / 2, to), color, "Neon", clear)
end

local nest
local tells = {}
local function strike(name)
	nest = Nest.build(folder, folder, name, { "STRIKE", "RADAR", "COMMS" }, { onPull = function() end })
	return {
		folder = folder, swarm = folder, level = 0,
		car = function() return tells.car end,
		crew = function() return 2 end,
		nest = function() return nest end,
		move = function(place)
			nest = Nest.build(folder, folder, name, { "STRIKE", "RADAR", "COMMS" }, { onPull = function() end }, { x = place.x, z = place.z, degrees = place.degrees, covers = {} })
		end,
		guards = function() return 2 end, allowed = function() return 2 end, chasers = function() return 0 end,
		chase = function() end, callOff = function() end, charge = function() end, near = function() end,
		tell = function() end, say = function() end, gone = function() end,
	}
end
Nest.send, Nest.wake = function() end, function() end

-- The car, where it is on its way.
local function car(at)
	local block = part("CarRoot", V(1, 1, 1), at, rgb8(0, 0, 0), "Metal", 1)
	tells.car = block
	local made = world.load("src/server/Car")
	world.services.CollectionService.AddTag = function() end
	world.services.PhysicsService = { RegisterCollisionGroup = function() end, CollisionGroupSetCollidable = function() end }
	local ok, it = pcall(function()
		world.useModels("Car")
		return made.new(workspace, at)
	end)
	if not ok then
		print("no car:", it)
	end
end

local eye, to, lens, sky, exposure
local middle
if WHAT == "sneak" then
	local mission = Sneak.start(strike("GUIDANCE"))
	local lamps = {}
	for _, item in folder:GetDescendants() do
		if item.Name == "SearchLamp" then
			table.insert(lamps, item)
		end
	end
	local spots = { V(-484, -0.1, 370), V(-520, -0.1, 352), V(-520, -0.1, 428) }
	for index, lamp in lamps do
		local from = lamp.PrimaryPart.Position
		lamp:PivotTo(CF.lookAt(from, spots[index]))
		local glow = lamp:FindFirstChild("Glow", true)
		if glow then
			glow.Color, glow.Material = rgb8(214, 232, 255), roblox.Enum.Material.Neon
		end
		local light = world.new("SpotLight")
		light.Range, light.Brightness, light.Color = 60, 7, rgb8(214, 232, 255)
		light.Angle, light.Face = math.deg(2 * math.atan(7.5 / (spots[index] - from).Magnitude)) + 3, roblox.Enum.NormalId.Front
		light.Parent = lamp.PrimaryPart
		local pool = part("Pool", V(0.06, 15, 15), CF.new(spots[index] + V(0, 0.12, 0)) * CF.Angles(0, 0, math.rad(90)), rgb8(120, 134, 150), "Neon", 0.82)
		pool.Shape = roblox.Enum.PartType.Cylinder
		for slice = 1, 26 do
			local t = slice / 27
			local at = from:Lerp(spots[index], t)
			local s = part("Beam", V((spots[index] - from).Magnitude / 27, 2 + 13 * t, 2 + 13 * t), CF.lookAt(at, spots[index]) * CF.Angles(0, math.rad(90), 0), rgb8(214, 232, 255), "SmoothPlastic", if index == 2 then 0.99 else 0.98)
			s.Shape = roblox.Enum.PartType.Cylinder
		end
	end
	for index, at in { V(-508, 9, 380), V(-493, 9.8, 378), V(-502, 9.5, 372) } do
		drone(at, V(-500 + index, 0, 340), true)
	end
	-- Behind a wall, and one on the way to it.
	figure(-505, 357, V(-505, 0, 380), nil, true)
	figure(-501, 349, V(-486, 0, 358), nil)
	eye, to, lens, sky, exposure = V(-516, 9.5, 333), V(-494, 4.5, 390), 21, -0.42, 1.5
	middle = V(-500, 0, 390)
elseif WHAT == "hold" then
	local mission = HoldOut.start(strike("KEYS"))
	local model = folder.HoldOut
	local frame = nest.frame
	for index, lamp in { 1, 2, 3 } do
		local count = 0
		for _, item in model:GetDescendants() do
			if item.Name == "HoldLamp" then
				count += 1
				if count == index then
					item.Color, item.Material = rgb8(110, 230, 150), roblox.Enum.Material.Neon
				end
			end
		end
	end
	local a, b = frame * V(-13, 0, -25), frame * V(5, 0, -28)
	local up = { frame * V(-9, 10.5, -10), frame * V(4, 9.4, -8), frame * V(-1, 11.5, -14) }
	drone(up[1], a)
	drone(up[2], b)
	drone(up[3], b)
	drone((frame * V(11, 7.6, -9)), a)
	figure(a.X, a.Z, up[1], up[1])
	figure(b.X, b.Z, up[2], up[2])
	line(up[1] + V(0, -0.1, 0), a + V(0, 3.4, 0), 0.12, rgb8(255, 40, 25), 0.25)
	line((frame * V(11, 7, -9)), (frame * V(11, 4.2, -9)), 0.5, rgb8(255, 60, 30), 0.2)
	eye, to, lens, sky, exposure = frame * V(-9, 9.5, -45), frame * V(1.5, 5.4, 0), 24, -0.6, 1.4
	middle = V(486, 0, 26)
elseif WHAT == "convoy" or WHAT == "stand" then
	local state
	local real = Hideouts.newConvoy
	Hideouts.newConvoy = function(...)
		state = real(...)
		state.along = Hideouts.STANDS[1].along - (if WHAT == "stand" then 0.2 else 24)
		if WHAT == "stand" then
			state.stage, state.stopsAt, state.stand, state.speed = "Coasting", Hideouts.STANDS[1].along, 1, 5
		end
		return state
	end
	tells.car = part("CarRoot", V(1, 1, 1), CF.new(0, 0, 0), rgb8(0, 0, 0), "Metal", 1)
	local done = {}
	world.stubs.tween = true
	local mission = Convoy.start(strike("FUEL"))
	nest.model.Parent = nil
	if WHAT == "stand" then
		mission.step(0.1, { people = {}, riders = {}, isThere = true })
		world.run(2)
		local frame = nest.frame
		local a, b = frame * V(-13, 0, -25.5), frame * V(5.5, 0, -28)
		local up = frame * V(3, 10, -9)
		drone(up, a)
		figure(a.X, a.Z, up, up)
		figure(b.X, b.Z, frame.Position, nil, true)
		eye, to, lens, sky, exposure = frame * V(-20, 9, -41), frame * V(1, 5.4, 0), 23, -0.6, 1.45
		middle = frame.Position
	else
		local frame = Hideouts.onRoad(state, state.along)
		local side = frame * CF.new(-9, 1.6, -11.5) * CF.Angles(0, -math.pi / 2, 0)
		car(side)
		drone(frame * V(-20, 7, -16), frame * V(20, 0, -10))
		drone(frame * V(16, 9, -17), frame * V(-10, 0, -10))
		for _, info in { { -52, 3 } } do
			local mark = part("ChargeMark", V(0.15, 20, 20), frame * CF.new(info[1], 0.12, info[2]) * CF.Angles(0, 0, math.rad(90)), rgb8(255, 50, 30), "Neon", 0.45)
			mark.Shape = roblox.Enum.PartType.Cylinder
		end
		eye, to, lens, sky, exposure = frame * V(-60, 11, -27), frame * V(4, 5, -3), 26, -0.6, 1.45
		middle = frame.Position
	end
end

local function numbers(cframe)
	return { cframe:GetComponents() }
end
local function rgb(color)
	return { color.R, color.G, color.B }
end
local parts, lights = {}, {}
for _, item in workspace:GetDescendants() do
	local at = item:IsA("BasePart") and item.CFrame and item.CFrame.Position
	local isNear = at and ((at - middle) * V(1, 0, 1)).Magnitude < 330 + math.max(item.Size.X, item.Size.Z) / 2
	if isNear and (item.Transparency or 0) < 0.99 then
		table.insert(parts, {
			name = item.Name,
			class = item.ClassName,
			shape = if item.Shape then item.Shape.Name else nil,
			mesh = item.MeshId,
			size = { item.Size.X, item.Size.Y, item.Size.Z },
			at = numbers(item.CFrame),
			color = rgb(item.Color or Color3.new(0.6, 0.6, 0.6)),
			material = if item.Material then item.Material.Name else "SmoothPlastic",
			clear = item.Transparency or 0,
		})
	elseif item:IsA("Light") and item.Enabled ~= false and item.Parent and item.Parent:IsA("BasePart") and ((item.Parent.CFrame.Position - middle) * V(1, 0, 1)).Magnitude < 160 and (item.Brightness or 1) > 0 then
		table.insert(lights, {
			class = item.ClassName, face = if item.Face then item.Face.Name else nil, angle = item.Angle, range = item.Range or 8,
			brightness = item.Brightness or 1, color = rgb(item.Color or Color3.new(1, 1, 1)),
			size = { item.Parent.Size.X, item.Parent.Size.Y, item.Parent.Size.Z }, at = numbers(item.Parent.CFrame),
		})
	end
end
local STEP = 6
local land = { x0 = middle.X - 420, z0 = middle.Z - 420, step = STEP, rows = {}, lane = Plan.TUNNEL.lane }
for z = land.z0, land.z0 + 840, STEP do
	local row = {}
	for x = land.x0, land.x0 + 840, STEP do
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
