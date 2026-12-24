--!nocheck
-- Pictures of the three plug fights, for rooms.py to draw. The machine, the arms, the
-- light and the lamps are the game's own (server/PlugFights.luau, client/PlugFx.luau),
-- stopped at a moment that is set below. The people are the crew's meshes in a pose.
--
--   lune run tools/preview/plugs /tmp/plugs.json HANDS|EYES|VOICE
--   python tools/preview/rooms.py -- /tmp/plugs.json <out folder> <the same name>

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")
local Puller = require("../../tests_pure/support/puller")
local V, CF = roblox.Vector3.new, roblox.CFrame
local OUT, WHAT = process.args[1], process.args[2]

local world = Pretend.new(".")
local workspace = world.services.Workspace
workspace:SetAttribute("WideMap", true)
world.useModels("Props")
world.useModels("Rocket")
world.stubs["src/server/Hazards"] = {}
world.stubs["src/server/Ranks"] = { cleared = function() end }
world.stubs["src/server/Upgrades"] = { has = function() return false end }
world.stubs["src/server/Sidearm"] = { track = function() end, drop = function() end, firedAt = function() return -math.huge end }
world.stubs["src/server/HuntNews"] = { say = function() end }
world.stubs["src/client/Foley"] = { at = function() return true end }
world.stubs["src/client/EonVoice"] = { prepare = function() end, say = function() end, stop = function() end }
world.load("src/server/Outside").build()
world.load("src/server/LaunchSite").build()
local folder = world.load("src/server/SortieSites").build()
workspace.Raycast = function() return nil end

local player = world.addPlayer("P1", 1)
player.GetNetworkPing = function() return 0 end
player.Character.HumanoidRootPart.Position = nil
player.Character.Humanoid.TakeDamage = function() end
world.services.Players.LocalPlayer = player
local Nest = world.load("src/server/Nest")
local nest = Nest.build(folder, folder, "FUEL", { "STRIKE", "RADAR", "COMMS" }, { onPull = function() end, onShot = function() end })
local frame, model = nest.frame, nest.model
workspace.CurrentCamera = { CFrame = frame * CF.new(0, 6, -20), ViewportSize = roblox.Vector2.new(1600, 900) }
local round = world.new("Folder", "Round")
world.new("RemoteEvent", "SortieAction").Parent = round
world.load("src/client/PlugFx").start(round)
world.tag(model, "Nest")
Nest.offer(nest, true)
local isOn = true
local person = { { player = player, root = player.Character.HumanoidRootPart, humanoid = player.Character.Humanoid } }
world.services.RunService.Heartbeat:Connect(function(dt)
	if isOn then
		Nest.step(nest, dt, person, 1)
	end
end)
local AT = { STRIKE = V(4.1, 3, -5), RADAR = V(0, 3, -5), COMMS = V(-4.1, 3, -5) }
person[1].root.CFrame = frame * CF.new(AT[WHAT])
world.run(0.2)
Puller.promptOf(model, WHAT).PromptButtonHoldBegan:Fire(player)
world.run(if WHAT == "COMMS" then 1.6 else 0.9)
isOn = false

local function set(name, value)
	model:SetAttribute(name, serde.encode("json", value))
end
-- A body faces -Z in its own space, and the machine is to +Z of whoever pulls.
local function stand(x, z, y, degrees, slot, pose)
	return { at = { (frame * CF.new(x, y or 0, z) * CF.Angles(0, math.rad(degrees), 0)):GetComponents() }, slot = slot, pose = pose }
end
local PULL = { RS = { 82, 0, 0 }, RE = { 14, 0, 0 }, LS = { 82, 0, 0 }, LE = { 14, 0, 0 }, W = { 10, 0, 0 }, RH = { 14, 0, 0 }, RK = { -44, 0, 0 }, LH = { 46, 0, 0 }, LK = { -30, 0, 0 } }
local LEAP = { RS = { 74, 0, 0 }, RE = { 24, 0, 0 }, LS = { 74, 0, 0 }, LE = { 24, 0, 0 }, W = { -14, 0, 0 }, RH = { 78, 0, 0 }, RK = { -96, 0, 0 }, LH = { 58, 0, 0 }, LK = { -84, 0, 0 } }
local AIM = { RS = { 92, 0, -8 }, RE = { 6, 0, 0 }, LS = { 84, 0, 34 }, LE = { 20, 0, 0 }, W = { 0, 0, 0 }, RH = { -10, 0, 0 }, RK = { -8, 0, 0 }, LH = { 18, 0, 0 }, LK = { -14, 0, 0 } }
local CUT = { RS = { 56, 0, 0 }, RE = { 30, 0, 0 }, LS = { 56, 0, 0 }, LE = { 30, 0, 0 }, W = { -24, 0, 0 }, RH = { 30, 0, 0 }, RK = { -50, 0, 0 }, LH = { 40, 0, 0 }, LK = { -40, 0, 0 } }

local now = world.clock
local people, eye, to, lens = {}, nil, nil, 24
if WHAT == "STRIKE" then
	model:SetAttribute("Work", 0.55)
	set("LowArm", { mood = "Swing", from = now - 0.05, ends = now + 0.95, x = 0, z = 0, isSet = true })
	set("HighArm", { mood = "Tell", from = now, ends = now + 0.72, x = -1.2, z = -8.4, isSet = true })
	world.run(0.62)
	people = { stand(4.1, -4.6, 3.1, 180, 3, LEAP), stand(-1.2, -8.6, 0, 200, 6, AIM) }
	eye, to, lens = V(12.5, 6.2, -20.5), V(2.8, 5.6, -3.5), 23
elseif WHAT == "RADAR" then
	model:SetAttribute("Work", 0.4)
	set("Light", { mood = "Sweep", from = now, ends = now + 2, ax = 15, az = -5, bx = -15, bz = -6.4, radius = 3.6 })
	world.run(0.55)
	people = { stand(-0.4, -9.4, 0, 184, 2, PULL), stand(-9.8, -10.5, 0, 236, 5, AIM) }
	eye, to, lens = V(-11.5, 6.4, -20), V(1.6, 6.2, -4), 21
else
	model:SetAttribute("Work", 1)
	set("Voice", { n = 9, text = "Cable two. Pull it.", from = now, ends = now + 3 })
	local how = { "Voice", "Steady", "Steady", "Cut" }
	for _, item in model:GetChildren() do
		if item.Name == "CablePost" then
			item:SetAttribute("Cable", how[item:GetAttribute("Number")])
		end
	end
	world.run(0.3)
	for _, item in model:GetChildren() do
		if item.Name == "CableLamp" and (frame:PointToObjectSpace(item.CFrame.Position) - V(4.5, 2, -15)).Magnitude < 2 then
			item.Color, item.Material = roblox.Color3.fromRGB(255, 158, 58), roblox.Enum.Material.Neon -- a flicker, caught while it is on
		end
	end
	people = { stand(4.1, -17, 0, 196, 4, CUT), stand(-13.4, -11, 0, 175, 1, AIM) }
	eye, to, lens = V(-2.6, 9.4, -27.5), V(-2.6, 2.9, -8.5), 21
end

local function rgb(color)
	return { color.R, color.G, color.B }
end
local parts, lights, beams = {}, {}, {}
for _, item in workspace:GetDescendants() do
	if item:IsA("BasePart") and item.Size and (item.Transparency or 0) < 0.99 and (item.CFrame.Position - frame.Position).Magnitude < 420 then
		local texts = {}
		for _, child in item:GetDescendants() do
			if child:IsA("TextLabel") and child.Text and child.Text ~= "" then
				table.insert(texts, child.Text)
			end
		end
		table.insert(parts, {
			name = if item.Name == "CablePost" then "CableSign" elseif #texts > 0 and item.Name == "Name" then "NameSign" else item.Name,
			class = item.ClassName, shape = if item.Shape then item.Shape.Name else nil, mesh = item.MeshId,
			size = { item.Size.X, item.Size.Y, item.Size.Z }, at = { item.CFrame:GetComponents() },
			color = rgb(item.Color or roblox.Color3.new(0.6, 0.6, 0.6)), material = if item.Material then item.Material.Name else "SmoothPlastic",
			clear = item.Transparency or 0, text = if #texts > 0 then { texts[1] } else nil,
		})
	elseif item:IsA("Light") and item.Enabled ~= false and item.Parent and item.Parent:IsA("BasePart") and (item.Parent.CFrame.Position - frame.Position).Magnitude < 160 then
		table.insert(lights, {
			class = item.ClassName, face = if item.Face then item.Face.Name else nil, angle = item.Angle, range = item.Range or 8, brightness = item.Brightness or 1,
			color = rgb(item.Color or roblox.Color3.new(1, 1, 1)), size = { item.Parent.Size.X, item.Parent.Size.Y, item.Parent.Size.Z }, at = { item.Parent.CFrame:GetComponents() },
		})
	elseif item.ClassName == "Beam" and item.Enabled then
		local a, b = item.Attachment0.Parent.CFrame.Position, item.Attachment1.Parent.CFrame.Position
		table.insert(beams, { a = { a.X, a.Y, a.Z }, b = { b.X, b.Y, b.Z }, w0 = item.Width0, w1 = item.Width1, color = rgb(roblox.Color3.fromRGB(226, 238, 255)) })
	end
end
local e, f = frame * eye, frame * to
fs.writeFile(OUT, serde.encode("json", { parts = parts, lights = lights, beams = beams, people = people, shots = { [WHAT] = { { e.X, e.Y, e.Z }, { f.X, f.Y, f.Z }, lens, -0.8, 1.1 } } }))
print(#parts, "parts", #lights, "lights", #beams, "beams")
