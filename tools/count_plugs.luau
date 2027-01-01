--!nocheck
-- Where the plug boxes stand in every place that EON hides in, how much room there is before
-- each, and which ways to free a plug fit there. So a way that hardly ever comes up, or a
-- place that always asks for the same, is seen before anybody plays it.
--
--   ROGUE_WIDE=1 lune run tools/count_plugs [draws]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Pretend = require("../tests_pure/support/roblox")
local Puller = require("../tests_pure/support/puller")
local Clear = require("./preview/clear")
local newRandom = require("./plug_players").newRandom
local V, CF = roblox.Vector3.new, roblox.CFrame
local DRAWS = tonumber(process.args[1]) or 4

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
world.load("src/server/Outside").build()
world.load("src/server/LaunchSite").build()
local folder = world.load("src/server/SortieSites").build()
local okay = pcall(function()
	world.load("src/server/HideSites").build(folder)
end)
Puller.watch(world)
local Nest = world.load("src/server/Nest")
local Ways, More = world.load("src/shared/PlugWays"), world.load("src/shared/PlugMore")
local Hide = world.load("src/shared/PlugHide")
local HidePlaces = world.load("src/shared/HidePlaces")
local swarm = world.new("Folder", "Swarm")

local all = {}
local function look(name, part, place, site)
	local rooms, ways, boxes, back = {}, {}, 0, 0
	for draw = 1, DRAWS do
		local nest = Nest.build(folder, swarm, part, { "STRIKE", "RADAR", "COMMS" }, { onPull = function() end, onShot = function() end, onKnock = function() end, car = function() return nil end }, place, site)
		Clear.use(workspace, nest.frame.Position.Y, nest.frame.Position, 75)
		Nest.offer(nest, true)
		Nest.step(nest, 0.1, {}, 1)
		local mine = Puller.boxes(world)
		for index, stand in mine.stands do
			boxes += 1
			rooms[stand.room] = (rooms[stand.room] or 0) + 1
			local spot = { hasCar = mine.hide.site.hasCar, hasSky = mine.hide.site.hasSky, isQuiet = mine.hide.site.isQuiet }
			for _, way in Ways.ALL do
				if Ways.fits(way, stand.room, spot) then
					ways[way] = (ways[way] or 0) + 1
				end
			end
			if stand.room >= Ways.NEEDS.Mirrors.room then
				local fight = Ways.new("Mirrors", 3, 1, stand.room, newRandom(draw * 1000 + index * 77), function(at)
					for other, one in mine.stands do
						if other ~= index and (one.frame:PointToObjectSpace(stand.frame * at) * V(1, 0, 1)).Magnitude < 4.1 then
							return false
						end
					end
					return world.load("src/server/PlugBoxes").isClear(mine, stand.frame * CF.new(at + V(0, 2.2, 0)), V(2.2, 3.2, 2.2))
				end)
				back += if fight.way ~= "Mirrors" then 1 else 0
			end
		end
		Nest.close(nest)
		nest.model:Destroy()
	end
	local text = {}
	for room = 6, 16 do
		if rooms[room] then
			table.insert(text, `{room}:{rooms[room]}`)
		end
	end
	local fits = {}
	for _, way in Ways.ALL do
		table.insert(fits, string.format("%3d%%", (ways[way] or 0) / math.max(1, boxes) * 100))
		all[way] = (all[way] or 0) + (ways[way] or 0)
	end
	all.boxes = (all.boxes or 0) + boxes
	print(string.format("%-12s %3d  %-34s %s  mirrors: no room %d", name, boxes, table.concat(text, " "), table.concat(fits, " "), back))
end
print("small places built:", okay)
print("place       boxes  studs before the door              " .. table.concat(Ways.ALL, " "))
for _, part in { "FUEL", "GUIDANCE", "KEYS" } do
	look(part, part)
end
for _, place in HidePlaces.LIST do
	look(place.name, "FUEL", { x = place.x, z = place.z, degrees = place.degrees, covers = {} }, Hide.SMALL)
end
for _, way in Ways.ALL do
	print(string.format("%-10s fits %3d%% of them", way, all[way] / all.boxes * 100))
end
