--!nocheck
-- Pictures of the ways to get a plug out of its box, for rooms.py to draw. The box and all
-- round it are the game's own (server/PlugBoxes.luau, client/PlugFx.luau), played up to a
-- moment that is set below. The people are the crew's meshes in a pose.
--
--   lune run tools/preview/plugs /tmp/plugs.json Breakers|Mirrors|Shutters
--   python tools/preview/rooms.py -- /tmp/plugs.json <out folder> <the same name>

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")
local Puller = require("../../tests_pure/support/puller")
local Clear = require("./clear")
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
world.stubs["src/server/Credits"] = { add = function() end }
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
Puller.watch(world)
local Nest = world.load("src/server/Nest")
local Ways, More = world.load("src/shared/PlugWays"), world.load("src/shared/PlugMore")
local swarm = world.new("Folder", "Swarm")
local nest = Nest.build(folder, swarm, "FUEL", { "STRIKE", "RADAR", "COMMS" }, { onPull = function() end, onShot = function() end, onKnock = function() end })
local model = nest.model
print(Clear.use(workspace, nest.frame.Position.Y), "solid parts")
workspace.CurrentCamera = { CFrame = nest.frame * CF.new(0, 6, -20), ViewportSize = roblox.Vector2.new(1600, 900) }
local round = world.new("Folder", "Round")
world.new("RemoteEvent", "SortieAction").Parent = round
world.load("src/client/PlugFx").start(round)
local LEVEL = { Breakers = 3, Mirrors = 3, Shutters = 3 }
local PLUG = { Breakers = "STRIKE", Mirrors = "RADAR", Shutters = "COMMS" }
nest.model:SetAttribute("PlugLevel", LEVEL[WHAT])
workspace:SetAttribute("PlugLevel", LEVEL[WHAT])
workspace:SetAttribute("PlugWay", WHAT)
Nest.offer(nest, true)
local isOn = true
local person = { { player = player, root = player.Character.HumanoidRootPart, humanoid = player.Character.Humanoid } }
world.services.RunService.Heartbeat:Connect(function(dt)
	if isOn then
		Nest.step(nest, dt, person, 1)
	end
end)
world.run(0.3)
world.tag(model, "Nest") -- now that the boxes stand there
world.run(0.1)
local boxes = Puller.boxes(world)
-- The box that stands most by itself, so that there is something to see. SEED=3 for another go.
for _ = 1, tonumber(process.env.SEED) or 0 do
	boxes.random:NextNumber()
end
local index, most = 1, -1
for number, one in boxes.stands do
	local least = math.huge
	for other, two in boxes.stands do
		if other ~= number then
			-- What stands before it is in the way, what stands behind it is not.
			local at = one.frame:PointToObjectSpace(two.frame.Position)
			least = math.min(least, at.Magnitude + (if at.Z > 2 then 25 else 0))
		end
	end
	if one.room >= 16 and least > most then
		index, most = number, least
	end
end
for number, box in boxes.hide.boxes do
	if box.plug == PLUG[WHAT] then
		box.plug, boxes.hide.boxes[index].plug = boxes.hide.boxes[index].plug, box.plug
		break
	end
end
local frame = boxes.stands[index].frame
person[1].root.CFrame = frame * CF.new(0, 3, -6)
world.run(0.1)
assert(Puller.press(boxes.stands[index].prompt, player), "it did not open")
world.run(0.1)
local fight = boxes.fight
print(WHAT, fight.way, "level", fight.level, "need", fight.need)

-- A body faces -Z in its own space, and the box is to +Z of whoever stands before it.
local function stand(x, z, y, degrees, slot, pose)
	return { at = { (frame * CF.new(x, y or 0, z) * CF.Angles(0, math.rad(degrees), 0)):GetComponents() }, slot = slot, pose = pose }
end
-- A rifle in both hands, looking up.
local Props = world.load("src/server/Props")
local function armed(x, z, degrees, slot, pose, up)
	local one = stand(x, z, 0, degrees, slot, pose)
	local at = frame * CF.new(x, 0, z) * CF.Angles(0, math.rad(degrees), 0)
	Props.place("AirRifle", workspace, at * CF.new(0.2, 4.1, -1.5) * CF.Angles(math.rad(up), 0, 0))
	return one
end
local REACH = { RS = { 82, 0, 0 }, RE = { 14, 0, 0 }, LS = { 8, 0, -8 }, LE = { 14, 0, 0 }, W = { -4, 0, 0 }, RH = { 8, 0, 0 }, RK = { -10, 0, 0 }, LH = { -8, 0, 0 }, LK = { -8, 0, 0 } }
local LOOK = { RS = { 20, 0, 8 }, RE = { 60, 0, 0 }, LS = { 20, 0, -8 }, LE = { 60, 0, 0 }, N = { 24, 0, 0 }, W = { 0, 0, 0 }, RH = { 4, 0, 0 }, LH = { -4, 0, 0 } }
local RUN = { RS = { -50, 0, 0 }, RE = { 70, 0, 0 }, LS = { 60, 0, 0 }, LE = { 70, 0, 0 }, W = { -14, 0, 0 }, RH = { 52, 0, 0 }, RK = { -60, 0, 0 }, LH = { -30, 0, 0 }, LK = { -50, 0, 0 } }
local AIM = { RS = { 104, 0, -8 }, RE = { 6, 0, 0 }, LS = { 96, 0, 34 }, LE = { 20, 0, 0 }, N = { 14, 0, 0 }, W = { 4, 0, 0 }, RH = { -10, 0, 0 }, RK = { -8, 0, 0 }, LH = { 18, 0, 0 }, LK = { -14, 0, 0 } }
local function press(key)
	local piece = boxes.pieces[key]
	assert(piece.prompt.Enabled, key)
	piece.prompt.Triggered:Fire(player)
	world.run(0.05)
end

local people, eye, to, lens, sky, light = {}, nil, nil, 24, -0.8, 1.1
if WHAT == "Breakers" then
	-- Some of it is in, and it is short of the line by one.
	local more = fight.more
	local best
	for mask = 1, 2 ^ #more.amps - 1 do
		local sum, list = 0, {}
		for place, amp in more.amps do
			if bit32.btest(mask, 2 ^ (place - 1)) then
				sum += amp
				table.insert(list, place)
			end
		end
		best = if sum == more.target then list else best
	end
	for place = 1, #best - 1 do
		press(`Breaker{best[place]}`)
	end
	print("rated", more.target, "amps", table.concat(more.amps, " "), "goes", table.concat(best, " "))
	world.run(0.8)
	local at = More.BREAKER_AT[best[#best]]
	people = { stand(at.X - math.sign(at.X) * 0.2, -4.2, 0, if at.X > 0 then 196 else 164, 4, REACH) }
	eye, to, lens = V(-5.5, 6.6, -18.5), V(0.2, 5.3, -1.6), 29
elseif WHAT == "Mirrors" then
	-- It goes where it should, for once.
	local more = fight.more
	local goal
	for mask = 0, 2 ^ #more.posts - 1 do
		local turned = {}
		for place in more.posts do
			turned[place] = bit32.btest(mask, 2 ^ (place - 1))
		end
		local _, isIn, met = More.trace(more, turned)
		if isIn and (not goal or #met > goal.met) then
			goal = { turned = turned, met = #met }
		end
	end
	for place, isTurned in goal.turned do
		if more.turned[place] ~= isTurned then
			press(`Mirror{place}`)
		end
	end
	while more.phase ~= "Lit" do
		world.run(0.05)
	end
	world.run(0.15)
	print("met", goal.met, "of", #more.posts)
	people = { stand(13, -6.5, 0, 110, 2, LOOK), stand(-12.6, -10.5, 0, 75, 5, RUN) }
	eye, to, lens, sky = V(6.5, 16.5, -29), V(0, 1.6, -8), 27, -0.9
else
	-- The slits meet, and it is about to look out.
	local more = fight.more
	more.glareAt = math.huge
	for _ = 1, 4000 do
		world.run(1 / 60)
		local a, b = More.slitAt(more.slits[1], fight.clock), More.slitAt(more.slits[2], fight.clock)
		if math.abs(a - b) < 8 and math.abs(a - 14) < 10 then
			break
		end
	end
	print("slits", More.slitAt(more.slits[1], fight.clock), More.slitAt(more.slits[2], fight.clock))
	people = { armed(3.6, -9.5, 160, 6, AIM, 24), armed(-6, -7.5, 218, 3, AIM, 24) }
	eye, to, lens = V(-3.2, 4.4, -19.5), V(0.3, 6.4, -1), 25
end
isOn = false

local function rgb(color)
	return { color.R, color.G, color.B }
end
local parts, lights, beams = {}, {}, {}
for _, item in workspace:GetDescendants() do
	-- The hills are not here, and a tree on one would hang in the air.
	if item.Parent and string.find(item.Parent.Name, "Pine") or item.Parent and string.find(item.Parent.Name, "Tree") then
		continue
	end
	if item:IsA("BasePart") and item.Size and (item.Transparency or 0) < 0.99 and (item.CFrame.Position - frame.Position).Magnitude < 420 then
		local texts, ink, glow = {}, nil, nil
		for _, child in item:GetDescendants() do
			if child:IsA("TextLabel") and child.Text and child.Text ~= "" then
				table.insert(texts, child.Text)
				ink = rgb(child.TextColor3)
				glow = if (child.Parent.LightInfluence or 1) < 0.3 then 2.5 else 0
			end
		end
		local isNear = (item.CFrame.Position - frame.Position).Magnitude < 20
		table.insert(parts, {
			name = item.Name,
			class = item.ClassName, shape = if item.Shape then item.Shape.Name else nil, mesh = item.MeshId,
			size = { item.Size.X, item.Size.Y, item.Size.Z }, at = { item.CFrame:GetComponents() },
			color = rgb(item.Color or roblox.Color3.new(0.6, 0.6, 0.6)), material = if item.Material then item.Material.Name else "SmoothPlastic",
			clear = item.Transparency or 0, text = if #texts > 0 then { texts[1] } else nil,
			ink = if isNear then ink else nil, glow = glow,
		})
	elseif item:IsA("Light") and item.Enabled ~= false and item.Parent and item.Parent:IsA("BasePart") and (item.Parent.CFrame.Position - frame.Position).Magnitude < 160 then
		table.insert(lights, {
			class = item.ClassName, face = if item.Face then item.Face.Name else nil, angle = item.Angle, range = item.Range or 8, brightness = item.Brightness or 1,
			color = rgb(item.Color or roblox.Color3.new(1, 1, 1)), size = { item.Parent.Size.X, item.Parent.Size.Y, item.Parent.Size.Z }, at = { item.Parent.CFrame:GetComponents() },
		})
	end
end
local e, f = frame * eye, frame * to
fs.writeFile(OUT, serde.encode("json", { parts = parts, lights = lights, beams = beams, people = people, shots = { [WHAT] = { { e.X, e.Y, e.Z }, { f.X, f.Y, f.Z }, lens, sky, light } } }))
print(#parts, "parts", #lights, "lights")
